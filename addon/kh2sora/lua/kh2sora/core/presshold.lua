-- A press that lives in one user command is lost when the server drops that command (ping, loss, a burst). So a press goes out in
-- HOLD commands and counts once. Pure; shared by cl_input.lua (sends) and sh_move.lua's predicted Move (counts, in both realms).
--   Each press flips a phase bit that goes with it, so two presses close together are told apart without an empty command between
--   them (that one can be lost too). The first command is the press's own: no lag. The receiver remembers the press it counted
--   (value and phase) until a command without one: a press lost whole does not take the next one with it.
--   The engine runs a lagging player's LAST command again (PUBLIC, wiki CUserCmd:IsForced): same phase, not counted again.
--   PH.new() -> h                              one sender per kind of press
--   PH.send(h, val, num, busy) -> val, phase   once per REAL command, num = its CommandNumber. val ~= 0 / nil = a new press; 0 =
--     this command carries none. A gap in num (he was in noclip, a menu had the input) ends the hold: going on after it would count
--     twice. busy = this command has no room (somebody else's impulse): the hold goes on, a new press starts one command later.
--   PH.press(mem, val, phase) -> val | 0, mem  once per Move; val > 0, 0 = none in this command, nil = busy (memory stays). mem 0 at first.
-- The lock-on keys, in the command's buttons (the same for every weapon; GMod's values, PUBLIC wiki Enums/IN):
--   LOCK = IN_ALT1 (the toggle), RIGHT / LEFT = IN_WEAPON1 / IN_WEAPON2 (the switch), LOCK_ODD = IN_RUN, SW_ODD = IN_CANCEL (the
--   phase bits; nothing in GMod's own Lua reads any of the five). Never IN_ATTACK2: if the server has already taken the Keyblade
--   away, the next weapon would fire its secondary.
--   PH.lock_sender() -> h ; PH.put(h, buttons, lock, sw, num) -> buttons   raw bits of the five are replaced; sw -1 / 0 / +1
--   PH.read(mv, mem) -> lock (bool), sw, mem       mem 0..23
--   PH.pack(sw, mem) -> Int ; PH.unpack(v) -> sw, mem     the switch latch and the memory in one netvar (KS_sw_latch); 0 = nothing
-- Presses in the command's impulse: spells 241..250 (core/magic.lua Magic.impulse) and items 231..238 (core/items.lua), one sender
-- and one memory for both: numbers 231..250 with phase 0, the same - 20 with phase 1 (the engine's own impulses end at 203).
-- Gestures (core/gesture.lua): 239 and 240, and 301..311 = the impulses 204..210 and 252..255.
-- 312 = the impulse 251 (free since the numbers above are 231..250): the row of a Limit in the command menu (sh_trinity.lua): it begins, or it is "Stop".
-- The memory lives in KS_cast_latch = the waiting spell id + 16 x mem (mem up to 624) + 16384 x the waiting gesture (0..14, sh_gesture.lua) + 262144 x the waiting Limit row.
--   PH.impulse(n, phase) -> impulse ; PH.from_impulse(impulse) -> n | 0 (no impulse) | nil (somebody else's: busy), phase
local PH = {}

PH.HOLD = 12 -- commands (ours): 0.18 s at 66 per second

function PH.new() return { phase = 0, left = 0, val = 0 } end

function PH.send(h, val, num, busy)
	if h.num and num ~= h.num and num ~= h.num + 1 then h.left, h.wait = 0, nil end
	h.num = num
	if val and val ~= 0 then h.wait = val end
	if busy then return 0, 0 end
	if h.wait then h.phase, h.val, h.left, h.wait = 1 - h.phase, h.wait, PH.HOLD, nil end
	if h.left <= 0 then return 0, 0 end
	h.left = h.left - 1
	return h.val, h.phase
end

function PH.press(mem, val, phase)
	if val == nil then return 0, mem end
	if val == 0 then return 0, 0 end
	local m = 2 * val + phase
	if m == mem then return 0, mem end
	return val, m
end

PH.LOCK, PH.RIGHT, PH.LEFT, PH.LOCK_ODD, PH.SW_ODD = 16384, 1048576, 2097152, 4096, 64
PH.MASK = PH.LOCK + PH.RIGHT + PH.LEFT + PH.LOCK_ODD + PH.SW_ODD

function PH.lock_sender() return { lock = PH.new(), sw = PH.new() } end

function PH.put(h, b, lock, sw, num)
	b = bit.band(b, bit.bnot(PH.MASK))
	local v, p = PH.send(h.lock, lock and 1 or 0, num)
	if v ~= 0 then b = b + PH.LOCK + p * PH.LOCK_ODD end
	v, p = PH.send(h.sw, sw, num)
	if v ~= 0 then b = b + (v > 0 and PH.RIGHT or PH.LEFT) + p * PH.SW_ODD end
	return b
end

function PH.read(mv, mem)
	local ml = mem % 4
	local ms = (mem - ml) / 4
	local l, s
	l, ml = PH.press(ml, mv:KeyDown(PH.LOCK) and 1 or 0, mv:KeyDown(PH.LOCK_ODD) and 1 or 0)
	s, ms = PH.press(ms, mv:KeyDown(PH.RIGHT) and 1 or mv:KeyDown(PH.LEFT) and 2 or 0, mv:KeyDown(PH.SW_ODD) and 1 or 0)
	return l ~= 0, s == 2 and -1 or s, ml + 4 * ms
end

function PH.pack(sw, mem) return sw % 3 + 3 * mem end
function PH.unpack(v)
	v = math.floor((v or 0) + 0.5)
	local s = v % 3
	return s == 2 and -1 or s, (v - s) / 3
end

local IMP, ODD = 231, 20
-- a gesture (core/gesture.lua Gesture.press) 301 .. 311: one free number each, without a phase
local ONE, OF = { 204, 205, 206, 207, 208, 209, 210, 252, 253, 254, 255, 251 }, {}
for i, v in ipairs(ONE) do OF[v] = 300 + i end
PH.TRINITY = 312
function PH.impulse(n, phase) return n > 300 and ONE[n - 300] or n - phase * ODD end
function PH.from_impulse(i)
	i = i or 0
	if i == 0 then return 0, 0 end
	if i >= IMP and i < IMP + ODD then return i, 0 end
	if i >= IMP - ODD and i < IMP then return i + ODD, 1 end
	return OF[i], 0
end

return PH
