-- Is an origin that is not the mover's DrawPos the engine's physics shadow, or a teleport? (pure, no GMod globals)
-- Under GMod: local SP = include("kh2sora/core/shadowpull.lua"). Used by sh_move.lua (kh2sora_feature_actorpush).
-- In contact with an NPC / NextBot / player the engine sets Sora's origin to his physics shadow after its physics step.
-- KH2 has no such thing (EXE is its only actor contact), so that is put back; a teleport is taken.
--   SP.away(d, o, actors) -> bool   the rule since P2 (both realms): a level jump d -> o away from an actor.
--     actors = list of { x, y (box centre), px, py (its origin; default x, y), hw, hd (half widths, his hull's added),
--       touch = { x, y, age } | nil }
--   SP.pull(d, o, c) -> bool   kh2sora_feature_pushpull, server only, asked right after the engine's physics step.
--     The shadow follows him at a limited speed (measured 3.0 u a tick = 200 u/s) while in contact, so a lunge THROUGH an
--     actor is pulled back toward it: "away" refuses that. A pull always ends on the way he has just come; a teleport
--     does not (measured: tests/test_shadowpull.lua PULLS, our notes PREDERR). c = {
--       mine    the mover moves him (no noclip / ladder / vehicle / water / dead)
--       pusher  he stands on a MOVETYPE_PUSH entity (a platform moves him too)
--       touch   s since an actor touched him, nil = none
--       pre     his origin between his last command and the physics step, nil = not sampled this tick; off d = somebody
--               else had already moved him before that sample (a teleport in a Move / PostThink hook, a console command)
--       pts     his last DrawPos values, oldest first, the newest = d (SP.note) }
--     NOT told apart: a SetPos made after that sample and before the physics step (an NPC's, door's or train's Think runs
--     there) that puts him straight back along his way, 40 u or less, in contact: it looks exactly like a pull. SP.held
--     and the caller's door test (sh_move.lua shadowPull) bound it.
--   SP.held(r, now) -> bool   r = {} kept per player, asked once for every pull found: true = put it back. Pulls without a
--     gap over TOUCH_T are one run; past RUN_T of it false: somebody drags him, each further one is taken (as before).
--   SP.lag(d, o, c) -> bool   kh2sora_feature_shadowlag, server only, asked at the same moment, with NO actor touching him: a move
--     faster than the shadow can follow (Limit's Sonic Rave, Ars Arcanum, Flash Step: up to 18 u a command), worst when two or more
--     of a client's commands run in one tick. The shadow is then still on the way he came; the engine puts him there. c as for pull, and
--       tc      the engine's tick now
--       ground  he stands on something that moves by itself (MOVETYPE_PUSH, a physics prop)
--       prop()  a moving (or overlapping) door / train / physics prop at his place: it pushed him (asked last)
--     Put back: over LAG_MIN (the Move hook takes no less for a teleport), within WAY of the way of his last LAG_TICKS ticks, at that
--     way's height, not steeper than 45 deg (a fall: npchead work's rule). NOT told apart: the Think's SetPos as for pull.
--   SP.note(pts, x, y[, z, tc]), SP.clear(pts)   with tc the places of the last LAG_TICKS ticks are kept too (pull reads the last PTS).
--     Without: pts counts COMMANDS, not ticks: when a choked client's commands arrive many to a
--     tick, the last 5 may not reach back to where the pull ends: no pull then = the rule before (a teleport)
local SP = {}

SP.DZ = 4         -- u: more height than this is no shadow push (since P2)
SP.SLACK = 8      -- u (GUESS): play of the away rule's box test; also the near-touch range of sh_move's actorPush
SP.MAX = 40       -- u (GUESS: past the deepest overlap of two human-size bodies, 2 x 16 u + margin)
SP.TOUCH_T = 0.1  -- s (GUESS: the shadow follows within a few ticks; measured 1-2 ticks in push60f / push60g)
SP.WAY = 1.6      -- u: how far off his way a pull may end (measured up to 1.51 u: the contact also pushes sideways)
SP.PRE = 0.25     -- u: the pre-physics origin counts as DrawPos within this
SP.RUN_T = 0.25   -- s (GUESS: the longest measured run was 7 ticks = 0.1 s)
SP.LAG_MIN = 4    -- u: sh_move.lua's DRAW_JUMP
SP.LAG_TICKS = 3  -- ticks (measured: 296 of 390 level gaps on his way end within the last 2 ticks with a command, test setpos's 7 or 8 back)
SP.LAG_RUN = 2    -- s (GUESS: longer than any fast move, as RUN_T for the pull)
SP.LAG_PTS = 24   -- places kept at most (a burst of late commands)
SP.PTS = 5        -- places kept: this command's and the 4 before (2 commands a tick: the last 2-5 ticks)

local abs, sqrt, max, min = math.abs, math.sqrt, math.max, math.min

function SP.away(d, o, actors)
	if abs(o.z - d.z) > SP.DZ then return false end
	local jx, jy = o.x - d.x, o.y - d.y
	local jl = sqrt(jx * jx + jy * jy)
	for _, a in ipairs(actors) do
		local ox, oy = a.hw - abs(a.x - d.x), a.hd - abs(a.y - d.y)
		local away = jx * (d.x - (a.px or a.x)) + jy * (d.y - (a.py or a.y)) > 0
		-- (the actor's box is the one at this tick: a reacting NPC has moved on since the shadow solved, so the touch
		-- test has SLACK of play; measured push60f: a blown citizen 1-3 u past touching at the 4 u jump)
		if ox > -SP.SLACK and oy > -SP.SLACK and away and jl <= max(ox, oy, 0) + SP.SLACK then return true end
		-- or the actor touched his push body within TOUCH_T (actorPush) and the jump points away from where it was then:
		-- a blown NPC (sv_react, ~10 u a step) has left the box by the time the shadow's jump shows here
		local t = a.touch
		if t and t.age <= SP.TOUCH_T and jl <= SP.MAX and jx * (d.x - t.x) + jy * (d.y - t.y) > 0 then return true end
	end
	return false
end

-- distance of p from the segment a-b
local function off(p, a, b)
	local vx, vy = b.x - a.x, b.y - a.y
	local l = vx * vx + vy * vy
	local u = l > 1e-9 and max(0, min(1, ((p.x - a.x) * vx + (p.y - a.y) * vy) / l)) or 0
	local dx, dy = p.x - a.x - u * vx, p.y - a.y - u * vy
	return sqrt(dx * dx + dy * dy), u
end

function SP.pull(d, o, c)
	if not c.mine or c.pusher or not c.touch or c.touch > SP.TOUCH_T or not c.pre then return false end
	local p = c.pre
	if abs(p.x - d.x) > SP.PRE or abs(p.y - d.y) > SP.PRE or abs(p.z - d.z) > SP.PRE then return false end
	if abs(o.z - d.z) > SP.DZ then return false end
	local jx, jy = o.x - d.x, o.y - d.y
	local jl = sqrt(jx * jx + jy * jy)
	if jl > SP.MAX then return false end
	local pts, on, back = c.pts, false, false
	for i = max(1, #pts - SP.PTS + 1), #pts - 1 do
		if off(o, pts[i], pts[i + 1]) <= SP.WAY then on = true end
		local wx, wy = pts[i].x - d.x, pts[i].y - d.y
		if jx * wx + jy * wy > 0 and wx * wx + wy * wy > 0.25 then back = true end
	end
	-- (within WAY of where he stands the first test says nothing: the jump must point back along a way he did move)
	return on and back
end

function SP.lag(d, o, c)
	if not c.mine or c.ground or (c.touch and c.touch <= SP.TOUCH_T) or not c.pre then return false end
	local p = c.pre
	if abs(p.x - d.x) > SP.PRE or abs(p.y - d.y) > SP.PRE or abs(p.z - d.z) > SP.PRE then return false end
	local jx, jy, jz = o.x - d.x, o.y - d.y, o.z - d.z
	local jl = sqrt(jx * jx + jy * jy)
	if jl * jl + jz * jz <= SP.LAG_MIN * SP.LAG_MIN or abs(jz) > max(jl, SP.DZ) then return false end
	local pts, on = c.pts, false
	for i = #pts - 1, 1, -1 do
		local a, b = pts[i], pts[i + 1]
		if not b.tc or b.tc < c.tc - SP.LAG_TICKS then break end
		local dist, u = off(o, a, b)
		if dist <= SP.WAY and abs(o.z - (a.z + (b.z - a.z) * u)) <= SP.DZ then on = true break end
	end
	return on and not c.prop()
end

-- SP.kept(r): the engine's step left him where he belongs: the next lag is a new run (late commands lag every few ticks for as long as
-- the line is bad; something that drags him does it every tick)
function SP.kept(r) r.t = nil end

function SP.held(r, now, run)
	if not r.t or now - r.t > SP.TOUCH_T then r.t0 = now end
	r.t = now
	return now - r.t0 <= (run or SP.RUN_T)
end

function SP.note(pts, x, y, z, tc)
	while #pts > SP.PTS and (#pts >= SP.LAG_PTS or not tc or (pts[2].tc or 0) < tc - SP.LAG_TICKS) do table.remove(pts, 1) end
	if #pts >= SP.PTS and (#pts >= SP.LAG_PTS or not tc or (pts[2].tc or 0) < tc - SP.LAG_TICKS) then
		local t = table.remove(pts, 1)
		t.x, t.y, t.z, t.tc = x, y, z, tc
		pts[#pts + 1] = t
	else
		pts[#pts + 1] = { x = x, y = y, z = z, tc = tc }
	end
end

function SP.clear(pts)
	for i = #pts, 1, -1 do pts[i] = nil end
end

return SP
