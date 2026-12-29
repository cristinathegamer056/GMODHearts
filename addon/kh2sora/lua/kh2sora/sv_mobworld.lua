-- The world as an enemy meets it, on this map's traces (core/mobworld.lua). Included by sv_mob.lua.
--   KH2Sora.MobWorld(MobWorld, origin, shut, row) -> world, ring     MobWorld = the loaded core; origin = where it was put (u); shut = the place it may not enter;
--       row = its kind (core/mobrows.lua: fly, wall, waits)
-- What players have put there stops an enemy too, and it can stand on it (decided, 2026-12-26; the bosses go through as ever):
--   KH2Sora.MobBlocks(ent) -> bool      does this one: a solid with a body of its own (props, frozen or not, doors, vehicles), and an addon's thing that is only a box. Not: players, NPCs,
--       bosses, other enemies, ragdolls, debris and what a tool has made pass (its collision group), and small things (TINY)
--   KH2Sora.MobLine(ax, ay, az, bx, by, bz) -> as KH2Sora.RingLine, the map and those together; without those it starts in
--   KH2Sora.MobRound, MobBox, MobClose, MobGap: core/mobworld.lua things.near, box, close, gap
-- They are asked for by these names in each call (sh_debug.lua measures them)
if not SERVER then return end
KH2Sora = KH2Sora or {}
local Actor = include("kh2sora/core/actor.lua")

local TINY = 12 -- u: half its size at least (ours, GUESS): a can, a bottle, a brick are none, the smallest crate (17) is one
local WIDE = 16 -- u: half a player's width: where he does not get through, no enemy does
local THIN = 0.01 -- u: its middle (a bar of no width at all gets no normal from the engine: seen 2026-12-26)
local ROUND = 48 -- u: is anything of theirs so near
local MANY = 8 -- props it stands in at once, at most
-- groups that nobody is stopped by either (PUBLIC, GMod's COLLISION_GROUP): debris 1, 2, 3, a weapon 11, an open door 15, a player's no-collide 20
local PASS = { [1] = true, [2] = true, [3] = true, [11] = true, [15] = true, [20] = true }
local BOXES = { [2] = true, [3] = true, [4] = true } -- SOLID_BBOX, _OBB, _OBB_YAW
local function thing(e)
	local s = e:GetSolid()
	if s ~= SOLID_VPHYSICS and not (BOXES[s] and e:IsScripted() and e:GetClass():sub(1, 8) ~= "kh2sora_") then return false end
	return not e.kh2sora_townground and not PASS[e:GetCollisionGroup()] and e:BoundingRadius() >= TINY and not e:IsRagdoll() and not Actor.is(e)
end
KH2Sora.MobBlocks = thing
-- the map's own movers (a door is SOLID_VPHYSICS too: its model "*12" says it) and Twilight Town's ground: KH2Sora.MapLine has them as well
local function mover(e)
	if e:GetSolid() == SOLID_BSP then return true end
	local m = e:GetModel()
	return m ~= nil and m:byte(1) == 42
end
local function any(e) return e.kh2sora_townground == true or thing(e) or mover(e) end

-- the props it is in now, left out of a trace
local out, nOut = {}, 0
local function kept(e)
	for i = 1, nOut do if out[i] == e then return false end end
	return true
end
local function anyKept(e) return kept(e) and any(e) end
local function thingKept(e) return kept(e) and thing(e) end
-- ask = a trace that does not move: puts each thing it stands in on that list -> does it stand in something else as well
local function collect(trace, ask)
	for _ = 1, MANY do
		local tr = trace(ask) or ask.output
		if not tr.StartSolid then return false end
		local e = tr.Entity
		if not IsValid(e) or not kept(e) or not thing(e) then return true end
		nOut = nOut + 1
		out[nOut] = e
	end
	return true
end

local LINE = { start = Vector(0, 0, 0), endpos = Vector(0, 0, 0), mask = MASK_SOLID, filter = any, output = {} }
function KH2Sora.MobLine(ax, ay, az, bx, by, bz)
	local s, e = LINE.start, LINE.endpos
	s.x, s.y, s.z, e.x, e.y, e.z = ax, ay, az, bx, by, bz
	LINE.filter = any
	local tr = util.TraceLine(LINE) or LINE.output
	if tr.StartSolid then -- (it names the next thing on its way then, not the one it is in: asked for where it stands)
		nOut, LINE.filter = 0, anyKept
		e.x, e.y, e.z = ax, ay, az
		collect(util.TraceLine, LINE)
		e.x, e.y, e.z = bx, by, bz
		if nOut > 0 then tr = util.TraceLine(LINE) or LINE.output end
	end
	if not tr.Hit then return false, nil, nil, nil, nil, nil, nil, tr.StartSolid end
	local p, n = tr.HitPos, tr.HitNormal
	return true, p.x, p.y, p.z, n.x, n.y, n.z, tr.StartSolid
end

local BOX = { start = Vector(0, 0, 0), endpos = Vector(0, 0, 0), mins = Vector(0, 0, 0), maxs = Vector(0, 0, 0), mask = MASK_SOLID, ignoreworld = true, output = {} }
local function bar(half, filter, ax, ay, z0, z1, bx, by)
	local s, e, lo, hi = BOX.start, BOX.endpos, BOX.mins, BOX.maxs
	s.x, s.y, s.z, e.x, e.y, e.z = ax, ay, z0, bx, by, z0
	lo.x, lo.y, hi.x, hi.y, hi.z = -half, -half, half, half, z1 - z0
	BOX.filter = filter
	return util.TraceHull(BOX) or BOX.output
end
local function answer(tr)
	if not tr.Hit or tr.StartSolid then return false end
	local p, n = tr.HitPos, tr.HitNormal
	return true, p.x, p.y, n.x, n.y, n.z
end
function KH2Sora.MobRound(ax, ay, z0, z1, bx, by) return bar(ROUND, thing, ax, ay, z0, z1, bx, by).Hit == true or BOX.output.StartSolid == true end
local over, nOver = {}, 0 -- those the wide body is in
function KH2Sora.MobBox(ax, ay, z0, z1, bx, by)
	nOut, nOver = 0, 0
	local tr = bar(WIDE, thing, ax, ay, z0, z1, bx, by)
	if tr.StartSolid then
		bar(WIDE, thingKept, ax, ay, z0, z1, ax, ay)
		collect(util.TraceHull, BOX)
		tr = bar(WIDE, thingKept, ax, ay, z0, z1, bx, by)
		for i = 1, nOut do over[i] = out[i] end
		nOver = nOut
	end
	local hit, x, y, nx, ny, nz = answer(tr)
	return hit, x, y, nx, ny, nz, nOver > 0
end
local function isOver(e)
	if not kept(e) then return false end
	for i = 1, nOver do if over[i] == e then return true end end
	return false
end
function KH2Sora.MobClose(ax, ay, z0, z1, bx, by)
	if nOver == 0 then return false end
	nOut = 0
	local tr = bar(THIN, isOver, ax, ay, z0, z1, bx, by)
	if tr.StartSolid then
		bar(THIN, isOver, ax, ay, z0, z1, ax, ay)
		collect(util.TraceHull, BOX)
		tr = bar(THIN, isOver, ax, ay, z0, z1, bx, by)
	end
	return answer(tr)
end
local GAP = { start = Vector(0, 0, 0), endpos = Vector(0, 0, 0), mins = Vector(-WIDE, -WIDE, 0), maxs = Vector(WIDE, WIDE, 0) }
function KH2Sora.MobGap(ax, ay, z0, z1, bx, by)
	local s, e = GAP.start, GAP.endpos
	s.x, s.y, s.z, e.x, e.y, e.z = ax, ay, z0, bx, by, z0
	GAP.maxs.z = z1 - z0
	return answer(KH2Sora.MapHull(GAP))
end

local THINGS = {}
for name, fn in pairs({ line = "MobLine", near = "MobRound", box = "MobBox", close = "MobClose", gap = "MobGap" }) do
	THINGS[name] = function(...) return KH2Sora[fn](...) end
end
function KH2Sora.MobWorld(MobWorld, origin, shut, row) return MobWorld.new(origin, KH2Sora.RingLine, shut, THINGS, row) end
