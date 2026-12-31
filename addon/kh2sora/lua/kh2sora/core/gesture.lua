-- KH2's cutscene motions as gestures a player chooses: which there are, who may, what ends one, which frame of which sequence plays. Ours (KH2's Sora has no such
-- command); lengths, loop points and blends are KH2's, from the player's own build. Pure, no GMod globals.
-- Under GMod: local Gesture = include("kh2sora/core/gesture.lua"). Glue: sh_gesture.lua, sv_gesture.lua ; the menu: cl_gesture.lua. Times in GFR (1/60 s).
--   Gesture.LIST = { { id, name, group } .. }          in the menu's order ; Gesture.number(id) -> 1.. | nil
--   Gesture.can(s) -> true | false, why                s = what is known of him: on, build, sora, alive ; seat, held, form, duel, fight, board, tram, ladder, water, fly, air, hit, move, busy
--                                                      (true = that is so). why = "off" "nobuild" "sora" "dead" or the name of the thing (core/gesturemenu.lua has the words)
--   Gesture.start(id, t) -> g ; Gesture.leave(g, t, gen) -> g | nil      he ends it himself: its last part (gets up) | nil: it has none, it is over
--   Gesture.at(g, t, gen) -> seq, frame, over, part, blend     part = its row of gen (seq, len, loop), blend = GFR into it ; a gesture this build lacks: nil, 0, false
--     Parts play one after the other. One with a loop point stays until he ends it: what stands behind it is the way out. A loop point at the end (the convert writes len - 1): it holds its last frame
--   Gesture.variant(seq, blend) -> name                the models carry every motion as <seq> (a cut), <seq>_b8 and <seq>_b16 (builder/gmod/qc.py)
--   Gesture.check(gen) -> gen                          only the rows of the frozen form { parts = { { seq, len, loop } .. }, blend_in, blend_out }
--   Gesture.stops(s, input) -> bool                    core/loco.lua's state and input: he moves, jumps, attacks, .. or is hit
--   Gesture.step(step0, s, input, world) -> request    round Loco.step (the end of core/loco.lua). For everybody else he stands (mode "idle"), so all that ends his standing ends the
--     gesture too, in the same step. s.gest = its number | nil, s.gest_out = he is getting up ; its clock is s.gfr. Networked in KS_atk below 0 (core/loco_pack.lua): Gesture.pack / unpack
--     input.gesture = { ask = a number of Gesture.press | nil, why = he may not | nil, gen } ; s.ev.gesture_on = id, .gesture_out = id, .gesture_off = why, .gesture_refused = why
--   The press, in the command (core/presshold.lua): Gesture.press(n | "stop") -> value ; Gesture.of_press(value) -> number | Gesture.STOP | nil
local Stick
if include then
	Stick = include("kh2sora/core/stick.lua")
	assert(Stick, "kh2sora: stick.lua failed to load")
else
	Stick = require("kh2sora.core.stick")
end
local Gesture = {}

Gesture.LIST = {
	{ id = "wave", name = "Wave", group = "Greetings" },
	{ id = "hi", name = "Say hi", group = "Greetings" },
	{ id = "cheer", name = "Cheer", group = "Feelings" },
	{ id = "victory", name = "Victory", group = "Feelings" },
	{ id = "relax", name = "Relax", group = "Sit and rest" },
	{ id = "arms", name = "Cross arms", group = "Feelings" },
	{ id = "think", name = "Think", group = "Feelings" },
	{ id = "shrug", name = "Shrug", group = "Feelings" },
	{ id = "look", name = "Look far", group = "Feelings" },
	{ id = "breath", name = "Catch breath", group = "Sit and rest" },
	{ id = "crouch", name = "Crouch", group = "Sit and rest" },
	{ id = "sit", name = "Sit down", group = "Sit and rest" },
}
local LIST, NUMBER = Gesture.LIST, {}
for i, r in ipairs(LIST) do NUMBER[r.id] = i end
function Gesture.number(id) return NUMBER[id] end

Gesture.HIT = 1 -- s after a hit that he cannot (ours)
Gesture.OUT_BLEND = 8 -- GFR from anywhere in a loop into its way out (GUESS: KH2's own blend between standing motions, core/params.lua blendLoop)

-- ---------------------------------------------------------------- who may
local NOT = { "seat", "held", "form", "duel", "fight", "board", "tram", "ladder", "water", "fly", "air", "hit", "move", "busy" }
function Gesture.can(s)
	if not s.on then return false, "off" end
	if not s.sora then return false, "sora" end
	if not s.build then return false, "nobuild" end
	if not s.alive then return false, "dead" end
	for i = 1, #NOT do if s[NOT[i]] then return false, NOT[i] end end
	return true
end

-- ---------------------------------------------------------------- what plays
function Gesture.check(gen)
	local out = {}
	for _, r in ipairs(LIST) do
		local g = type(gen) == "table" and gen[r.id]
		local ok = type(g) == "table" and type(g.parts) == "table" and #g.parts > 0
		for _, p in ipairs(ok and g.parts or {}) do
			ok = ok and type(p) == "table" and type(p.seq) == "string" and type(p.len) == "number" and p.len > 0 and (not p.loop or type(p.loop) == "number" and p.loop >= 0)
		end
		if ok then out[r.id] = { parts = g.parts, blend_in = tonumber(g.blend_in) or 0, blend_out = tonumber(g.blend_out) or 0 } end
	end
	return out
end

function Gesture.start(id, t) return { id = id, t = t } end
local function way_out(row) -- the part behind the one that loops
	for i, p in ipairs(row.parts) do if p.loop then return row.parts[i + 1] and i + 1 or nil end end
end
function Gesture.leave(g, t, gen)
	local row = gen and gen[g.id]
	if g.out or not row or not way_out(row) then return nil end
	return { id = g.id, t = t, out = true }
end
function Gesture.at(g, t, gen)
	local row = gen and gen[g.id]
	if not row then return nil, 0, false end
	local parts, first = row.parts, 1
	if g.out then
		first = way_out(row)
		if not first then return nil, 0, true end
	end
	t = math.max(0, t - g.t)
	for i = first, #parts do
		local p = parts[i]
		local blend = i ~= first and 0 or g.out and Gesture.OUT_BLEND or row.blend_in
		if t < p.len then return p.seq, t, false, p, blend end
		if p.loop then return p.seq, p.len - p.loop > 1 and p.loop + (t - p.loop) % (p.len - p.loop) or p.len, false, p, blend end
		if i == #parts then return p.seq, p.len, true, p, blend end
		t = t - p.len
	end
end
function Gesture.variant(seq, blend)
	if not blend or blend <= 2 then return seq end -- (as every motion: core/params.lua blendCut)
	return seq .. (blend <= 12 and "_b8" or "_b16")
end

-- ---------------------------------------------------------------- the step
function Gesture.stops(s, input)
	local q, b = input.drive, input.block
	return input.stick ~= nil and Stick.speed(input.stick) > 0 or input.hit ~= nil or b ~= nil and b.seq ~= nil and b.seq ~= (s.block_done or 0)
		or q ~= nil and q.seq ~= nil and q.seq ~= (s.drive_done or 0)
		or (input.jump_pressed or input.attack_pressed or input.roll_pressed or input.react_pressed or input.cast_slot or input.item or input.leap or input.board) and true or false
end

Gesture.STOP, Gesture.CUT = 13, 14 -- instead of a number: he ends it himself, with its way out ; at once (another weapon's attack: sh_gesture.lua)
local HELD, STEP = { flinch = true, airflinch = true, blow = true, blowland = true }, 2 -- GFR a step (core/params.lua physStep)
local AIR = { jump = true, fall = true, airattack = true, airwall = true, airrecover = true, adodge = true, glide = true, hover = true, airlimit = true, hang = true, climb = true, leap = true, leapon = true, trinity = true }
local G = { id = nil, t = 0, out = nil } -- (what Gesture.at is asked, used again each time)
local function over(s, gen)
	G.id, G.t, G.out = LIST[s.gest].id, 0, s.gest_out
	local _, _, done = Gesture.at(G, s.gfr + STEP, gen)
	return done
end
local function fresh(s) -- the standing, or the way out, begins in this step
	s.gfr, s.mseq = -STEP, ((s.mseq or 0) + 1) % 65536
end
function Gesture.step(step0, s, input, world)
	input = input or {}
	local I = input.gesture or {}
	local ask, was, off, out = I.ask, s.gest, nil, nil
	if was then
		if I.why and I.why ~= "nobuild" then off = I.why -- (a client whose own build lacks them: the server, which has them, says when)
		elseif ask == Gesture.CUT then off = "attack"
		elseif Gesture.stops(s, input) then off = input.hit and "hit" or "input"
		elseif over(s, I.gen) then off = "end"
		elseif ask == Gesture.STOP or ask == was and not s.gest_out then
			G.id, G.t, G.out = LIST[was].id, 0, s.gest_out
			if not s.gest_out and Gesture.leave(G, 0, I.gen) then
				out = LIST[was].id
				s.gest_out = true
				fresh(s)
			elseif not s.gest_out then off = "again" end
			ask = nil
		end
		if off then
			if ask == was then ask = nil end -- (that press was to end it)
			s.gest, s.gest_out = nil, nil
			fresh(s)
		end
	end
	local req = step0(s, input, world)
	if s.gest and (s.mode ~= "idle" or s.takeoff > 0) then -- (the floor went, he was pushed over an edge, ..)
		s.gest, s.gest_out, off = nil, nil, s.mode
	end
	if ask and LIST[ask] then
		local why = I.why or not (I.gen and I.gen[LIST[ask].id]) and "nobuild" or HELD[s.mode] and "hit" or AIR[s.mode] and "air"
			or (s.mode ~= "idle" or s.takeoff > 0 or Gesture.stops(s, input)) and "busy" or nil
		if why then s.ev.gesture_refused = why
		else
			s.gest, s.gest_out, s.gfr, s.mseq = ask, nil, 0, ((s.mseq or 0) + 1) % 65536
			s.ev.gesture_on = LIST[ask].id
		end
	end
	s.ev.gesture_off, s.ev.gesture_out = off, out
	return req
end

-- ---------------------------------------------------------------- the networked number: KS_atk, which a standing Sora does not use
local OUT = 16
function Gesture.pack(n, out) return -(n + (out and OUT or 0)) end
function Gesture.unpack(v) -- -> number | nil, out | nil
	if not v or v >= 0 then return nil end
	local n = -v
	local out = n > OUT or nil
	if out then n = n - OUT end
	if not LIST[n] then return nil end
	return n, out
end

-- ---------------------------------------------------------------- the press
-- (239 and 240 have a second number for a second press in a row, the others none: nobody starts the same gesture twice without ending it, and that is another press)
function Gesture.press(n)
	if n == "stop" or n == Gesture.STOP then return 240 end
	if not LIST[n] then return 0 end
	return n <= 11 and 300 + n or 239
end
function Gesture.of_press(v)
	if v == 240 then return Gesture.STOP end
	if v == 239 then return 12 end
	local n = (v or 0) - 300
	return n >= 1 and n <= 11 and n or nil
end

return Gesture
