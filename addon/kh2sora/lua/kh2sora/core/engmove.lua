-- When Garry's Mod's own movement has Sora: on ladders and in deep water. KH2's Sora has neither there, so the rule is "as in Garry's Mod": its
-- movement climbs and swims, with its own speeds (D-EM-1). The engine finds a ladder and the water level only inside that movement, which our Move
-- hook skips, so what starts it is looked for here (sh_engmove.lua asks the map). Pure: no GMod globals. Lengths in GMod units: the numbers are the engine's.
--   EngMove.takes(had, waist, low, level, ground, vz, ladder) -> bool      had = the engine moved him in the last command for one of these reasons;
--       waist = water at half his height now (the engine's level 2); low = water LOWER under that; level = the engine's own water level, as its last move left it; ground, vz as his last move
--       left them; ladder = he goes for a ladder. Once it has him it keeps him until he stands and is dry clearly under his waist (or along
--       a shore of an uneven depth the two took turns, 44 times in 10 s, and each ended his swing and his lock), or falls (a jump out of the
--       water or over a ladder's top ends on the ground there): without that the two movements took turns at the surface, 46 u/s for 157
--       (level counts only while the engine has him: his own mover leaves the old one behind)
--   The jump out of the water (D-EM-4):
--   EngMove.depth(wet[, top]) -> u | nil      how far the surface is over his feet, when he is at it: his eyes (top) out, the water no lower than NEAR; wet(u over his feet) -> bool
--   EngMove.lift(depth, ground) -> u   how much higher than his feet that jump starts: at the surface; standing (ground) no more than what is over his waist, so a step
--       deeper into the water changes nothing at once
--   EngMove.float(depth) -> u/s        who presses nothing at the surface: the up speed that holds him with the water FLOAT over his feet (never 0: the engine lets sink who has none)
--   EngMove.splash(speed, r) -> effect, scale        as the engine falls into water with that speed (u/s; r: 0 .. 1, by chance): Source's CBasePlayer::Splash
--   EngMove.leaves(mode, latch, vz) -> bool     he is on his way up in a jump of his own (latch: the press waits for the next step; vz: u/s): the water does not take him
--   EngMove.near(list, x, y, z[, dx, dy]) -> dirx, diry | nil     the usable ladder (list: { x0, y0, z0, x1, y1, z1 }, its two ends as places of a player's
--       feet) within REACH of his feet, that he walks toward (dx, dy: a unit way; none: any)
--   EngMove.turn(yaw, want, step) -> yaw          deg
--   EngMove.look(way, ground, speed, z) -> motion | nil[, frame]      what he plays then (way: sh_engmove.lua EM.way; speed: u/s, level): KH2 motions he has. Swimming: the
--       Glide; floating: the loop of the Fall. On a ladder the last third of the ledge climb (an arm up, a leg bent, then both hands before him), to its end and
--       back every RUNG u of his height: frame, so it stands still when he does (our choice of these motions is open, D-EM-2)
local EngMove = {}

EngMove.FALL = 200 -- u/s down, in the air: a real fall, not a jump's end (ours: GMod's jump leaves the ground with 200)
EngMove.LOWER = 8 -- u (ours)
EngMove.WAIST, EngMove.EYES = 36, 64 -- u over his feet: the engine's water levels 2 and 3 (half a player's 72; a standing player's eyes)
EngMove.NEAR = 20 -- u: so far out of the water he still is at its surface (ours: the engine's swimming bobs up by about 8 over his waist)
EngMove.OUT = 72 -- u: water over this takes him in his jump too (ours: his whole height)
EngMove.FLOAT = 46 -- u: so deep his feet are when he floats: to the chest (ours: 10 below where the engine lets go, 18 above his eyes going under)
EngMove.DROPS = -60 -- u/s: who comes into the water this fast from above splashes; slower he walks in (ours)
EngMove.ROOM = 16 -- u free over his head when he stands on the surface, else no jump (ours)
EngMove.REACH = 32 -- u: where the engine takes a player to a usable ladder by itself (measured live 2026-12-25)
EngMove.END = 24 -- u over / under its ends (ours)
EngMove.TURN = 540 -- deg a second (ours)
EngMove.SWIMS = 20 -- u/s: slower = he floats on the spot (ours)
EngMove.RUNG = 24 -- u up for half a turn of the climb (ours)
EngMove.CLIMB = { 20, 30 } -- GFR of A101 (30 long): before 20 he turns a somersault
-- from which of his modes a ladder takes him: walking and hanging in the air, no swing, spell, Guard, roll, hit or Drive change is cut for it. Water takes him from all
EngMove.FREE = { idle = true, walk = true, run = true, jump = true, fall = true, land = true, qrun = true, glide = true, hover = true }

-- his modes that rise in the air by his own doing (a blow, a flinch, the Glide: the water takes him)
local RISES = { fall = true, adodge = true, airattack = true, cast = true, airlimit = true, trinity = true }

function EngMove.depth(wet, top)
	top = top or EngMove.EYES
	if wet(top) or not wet(EngMove.NEAR) then return nil end
	local lo, hi = EngMove.NEAR, top
	while hi - lo > 0.1 do
		local m = (lo + hi) / 2
		if wet(m) then lo = m else hi = m end
	end
	return (lo + hi) / 2
end

function EngMove.float(depth)
	local v = math.max(-20, math.min(20, (depth - EngMove.FLOAT) * 2))
	return math.abs(v) < 0.02 and 0.02 or v
end

function EngMove.splash(speed, r)
	if speed < 300 then return "waterripple", 10 + 2 * r end
	return "watersplash", 6 + 2 * r
end

function EngMove.lift(depth, ground) return ground and math.max(0, depth - EngMove.WAIST) or depth end

function EngMove.leaves(mode, latch, vz)
	return mode == "jump" or mode == "idle" and latch or RISES[mode] == true and vz > 0
end

function EngMove.takes(had, waist, low, level, ground, vz, ladder)
	if waist or ladder or had and level >= 2 then return true end
	return had and (low or not ground and vz > -EngMove.FALL) or false
end

function EngMove.near(list, x, y, z, dx, dy)
	for i = 1, #list do
		local l = list[i]
		local lo, hi = math.min(l[3], l[6]), math.max(l[3], l[6])
		if z >= lo - EngMove.END and z <= hi + EngMove.END then
			local t = l[6] ~= l[3] and math.max(0, math.min(1, (z - l[3]) / (l[6] - l[3]))) or 0
			local ox, oy = l[1] + (l[4] - l[1]) * t - x, l[2] + (l[5] - l[2]) * t - y
			local d = math.sqrt(ox * ox + oy * oy)
			if d <= EngMove.REACH then
				if d < 4 then return dx or 0, dy or 0 end -- he stands on its line: no way to tell
				if not dx or (ox * dx + oy * dy) / d >= 0.5 then return ox / d, oy / d end
			end
		end
	end
	return nil
end

function EngMove.turn(yaw, want, step)
	local d = (want - yaw + 180) % 360 - 180
	if math.abs(d) <= step then return want end
	return yaw + (d > 0 and step or -step)
end

function EngMove.look(way, ground, speed, z)
	if way == "ladder" then
		local t = z / EngMove.RUNG % 2
		return "climb", EngMove.CLIMB[1] + (EngMove.CLIMB[2] - EngMove.CLIMB[1]) * (t <= 1 and t or 2 - t)
	end
	local moves = speed > EngMove.SWIMS
	if way == "water" then return moves and "glide" or "fall" end
	if way == "dry" then return not ground and "fall" or moves and "run" or "idle" end
	return nil
end

return EngMove
