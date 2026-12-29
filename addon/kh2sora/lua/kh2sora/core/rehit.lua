-- KH2's repeat hits (aircombo2 task 4): per-target hit timers and the SubId row of the n-th hit. Pure, no GMod globals.
-- Under GMod: local Rehit = include("kh2sora/core/rehit.lua"). Server use only (sv_combat.lua, kh2sora_feature_airfinish 1);
-- the client predicts no hit counts.
-- KH2 rule (EXE, read for guesses-ghidra 1.5 and master review I3): every landed hit
-- sets the attack's own "has hit" mark on the target, and while it is set that attack does not hit it. A row with
-- Interval > 0 also puts {attack, Interval} into the first FREE one of the target's rehitSlots (4) timers; when it ends
-- the mark and the slot are cleared. Interval 0 takes no slot (never again); no free slot = nothing stored = never again.
-- The timers run 1 per GFR of game time. The n-th consecutive hit uses SubId min(n, last).
-- An attack's own wait is counted in its swing's GFR (GUESS, aircombo2 spec: the sweep's GFR are exact, the server clock is
-- not); for everyone else's hits its slot is free once Interval GFR of the shared clock `now` are over (a cut swing's too).
-- GUESS: n is kept per attack; KH2 keeps one n per target and starts it again at another attack group's hit.
--   Rehit.new() -> book                        one target's timers (sv_combat.lua: ent.kh2sora_rehit)
--   Rehit.can(book, key, g) -> n | nil         n = hits key already landed on this target (0 = first); nil = its mark
--                                              is still set at g
--   Rehit.land(book, key, g, interval, now)    records a landed hit at swing GFR g with the used row's Interval; now = the
--                                              shared clock in GFR (nil: slots free only through their own key)
--   Rehit.row(atk, n) -> row, i                   atk.subs[min(n, #atk.subs - 1) + 1] (gen/combat.lua atkp subs, task 3),
--                                              else atk itself
--   Rehit.row(atk, n, tier) -> row | nil       a spell's rows (gen/magic.lua atkp[id], a plain list; magic task 6): KH2's own
--                                              rule (EXE; guesses-ghidra 1.5), of which the list index above is the
--                                              short form: among the rows with SubId high byte = tier, the last with low byte
--                                              <= n and Switch 0, or Switch 1 / 2 with n - low byte even / odd
--   Rehit.meet(st, group, now, is_player) -> bool   two attacks on one target (EXE): another group's hit starts the count n again; a
--                                              hit PLAYER refuses every other group for 30 GFR (false; the attack is used up all the
--                                              same). st = the target's table of core/spells.lua Spells.take, which counts the same way
--   Rehit.key(uid, serial, wi) -> key         "<attacker UserID>:<swing serial>:<window index>" (sv_combat.lua; the
--                                              serial never restarts: Review Focus 4; UserID, not EntIndex, so a player
--                                              reconnecting on the same slot is not blocked by an old record: task 4 review)
--   Rehit.twins(wins) -> { [i] = true }       the windows that KH2 makes two attacks of, the second a frame after the first: so they land twice
--                                              (Burst Frontier's last blow, Explosion, Aerial Finish: seen in KH2). wins = { start, stop, atkp,
--                                              group } or the same by name; stop -1 = to the end. EXE: an object keeps one attack for each part;
--                                              another attack row on that part ends the old one and puts the new one in its place (EXE),
--                                              but the old one, when it is freed at the end of the frame, empties that place (EXE); the
--                                              next frame finds nothing there and makes the attack again. Both live while the part hits. So: the
--                                              row changes from one frame to the next on the same part
--   Rehit.copies(win, g) -> 1 | 2             how many attacks a window with .start, .twin is at its motion's GFR g
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local Rehit = {}

local PRUNE_AGE = 3600 -- GFR (ours): a mark this old belongs to a swing long over
local PRUNE_EVERY = 64 -- hits between two clean-ups (ours)

-- book = { hit = { [key] = { n, next = GFR | nil (never again), at } }, slots = { [1..4] = { key, now = the clock GFR it frees at } | nil }, count }
function Rehit.new()
	return { hit = {}, slots = {}, count = 0 }
end

function Rehit.key(uid, serial, wi)
	return uid .. ":" .. serial .. ":" .. wi
end

function Rehit.twins(wins)
	local out = {}
	for i, w in ipairs(wins) do
		local start, stop, atkp, group = w.start or w[1], w.stop or w[2], w.atkp or w[3], w.group or w[4]
		if stop < 0 or stop - start > 1 then
			for _, o in ipairs(wins) do
				if (o.stop or o[2]) == start and (o.group or o[4]) == group and (o.atkp or o[3]) ~= atkp then out[i] = true end
			end
		end
	end
	return out
end

function Rehit.copies(win, g)
	return win.twin and g > win.start and 2 or 1
end

function Rehit.meet(st, group, now, is_player)
	if st.till and now < st.till and st.group ~= group then return false end
	st.group, st.n = group, (st.group == group and st.n or 0) + 1
	st.till = is_player and now + Params.spellPlayerImmune.value or nil
	return true
end

function Rehit.can(book, key, g)
	local h = book.hit[key]
	if not h then return 0 end
	if not h.next or g < h.next then return nil end
	return h.n
end

-- how many hits these attacks have landed on the target together (the n of a window that goes on with another one's hit group, Blade.window lead)
function Rehit.landed(book, ...)
	local n = 0
	for _, key in ipairs({ ... }) do
		local h = book.hit[key]
		n = n + (h and h.n or 0)
	end
	return n
end

local function free_slot(book, key, now)
	for i = 1, Params.rehitSlots.value do
		local t = book.slots[i]
		if not t or t.key == key or (now and t.now and now >= t.now) then return i end
	end
	return nil
end

local function prune(book, now)
	book.count = book.count + 1
	if not now or book.count % PRUNE_EVERY ~= 0 then return end
	for k, h in pairs(book.hit) do
		if h.at and now - h.at > PRUNE_AGE then book.hit[k] = nil end
	end
end

function Rehit.land(book, key, g, interval, now)
	interval = interval or 0
	local h = book.hit[key]
	if not h then
		h = { n = 0 }
		book.hit[key] = h
	end
	h.n, h.at, h.next = h.n + 1, now, nil
	if interval > 0 then
		local i = free_slot(book, key, now)
		if i then
			book.slots[i] = { key = key, now = now and now + interval }
			h.next = g + interval
		end
	end
	prune(book, now)
end

local function tier_row(list, n, tier)
	local out
	for _, r in ipairs(list or {}) do
		local low = r.sub % 256
		if r.sub - low == tier * 256 and low <= n and (r.sw == 0 or (n - low) % 2 == r.sw - 1) then out = r end
	end
	return out
end

function Rehit.row(atk, n, tier)
	if tier then return tier_row(atk, n, tier) end
	local subs = atk and atk.subs
	if type(subs) ~= "table" or #subs == 0 then return atk, 0 end
	local i = n or 0
	if i > #subs - 1 then i = #subs - 1 end
	if i < 0 then i = 0 end
	return subs[i + 1], i
end

return Rehit
