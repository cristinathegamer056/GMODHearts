-- The boss ring, server glue (plan 2 Task 6): fills core/ring.lua's probes and the boss's world adapter from GMod
-- traces. Everything that can be tested lives in core/ring.lua; this file only asks the map. Loaded by sv_boss.lua
-- (plan 2 Task 7) on the first boss spawn, behind kh2sora_feature_bosses.
--   KH2Sora.RingRadius() -> u                     the host's kh2sora_boss_ring (default Ring.RADIUS, GUESS)
--   KH2Sora.RingFind(pos, ply[, r[, quiet[, host]]]) -> ring | nil, why      (quiet: the caller of this says it to him; host: a smaller setting would make r smaller, so the refusal may name one) on spawn: a flat open area around pos (a Vector), else the nearest one that still has the
--       spawner in it (log: moved=<u>; gm_flatgrass: its spawn platform ends 448 u from the spawn points), else nil and ONE
--       chat line to ply (the spawner) + a log line "kh2sora: BOSS ring refused <why> pos=x,y,z r=<u>". A floor of props is refused ("props").
--       r = the boss's own radius (u; none: the setting). A spawner who will fight gets the ring nearer, on his own floor: a boss's own never
--       farther than NEAR from him (it is small, and those who stand round him are to be in it), the setting's when he would stand outside
--   KH2Sora.RingWorld(ring) -> world              the boss's world adapter (boss space, core/ring.lua Ring.world) with
--       the map's own line (world brushes only: KH2's background has no props either)
--   KH2Sora.RingClamp(ring, from, to) -> Vector   the wall for a fighter's step (from, to: Vectors)
--   KH2Sora.RingPushOut(ring, ent[, toward]) -> bool   anybody else inside is put just outside (true = moved): the first spot of
--       Ring.push_spots where his own hull fits, with a floor as high as the ring's (Ring.FLAT) and a clear way from where he is; is
--       there none (walls all round), one with such a floor; none -> he stays and a log line "kh2sora: BOSS ring push stuck <ent>"
--       (once per entity and ring; tried again every STUCK s). toward (a place): on that side, a duel's two stay together
--   KH2Sora.RingRoom(ring, ent, name[, n[, open]]) -> room | nil    a boss whose room is not round (BossGen.EDGE): his ring gets the edge of this server's own gen/arena_<boss>.lua, his entity (RingYaw set) the
--       text of it for every client; room = the same ring for a held fighter's steps, a body's width before the edge. nil = a circle, as ever. Log: "BOSS ring edge=<least>..<most>" | "no edge"
--       ring.rock = what stops his attacks there; it stays here, and counts while a fighter of his sees KH2's arena (his own kh2sora_boss_arena, or the town's hidden arena; not when his build could not show it: kh2sora_boss_room 0):
--       on the normal map nothing bursts in the open air
--       n = the shape of a room that has several (Xigbar; default 0, the plain floor): asked again in the fight it changes walls, rock and, by the same text, every client's picture (cl_arena.lua),
--       camera and own steps in one go; the new room is the return value, ring is changed itself. open = its size alone, no holes. A shape that is not in this build: nil, nothing is changed
--       ring.clip (cm, the caller's) = the ring is smaller than his room: of each shape as much as lies in a circle so big
--   KH2Sora.RingPlan(name[, n]) -> P | nil      what this build knows of that shape of his room (core/ring.lua Ring.plans). The first question for a boss reads his file
--   KH2Sora.RingStand(ring, ent, x, y) -> Vector | nil   where that body stands on the ring's floor at x, y (u): inside it, a floor as high as its own
--       (Ring.FLAT), his whole hull free of map and props (players, NPCs and the boss are none: they move or he goes through them)
if not SERVER then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Ring = need("kh2sora/core/ring.lua")
local Units, BossGen = need("kh2sora/core/units.lua"), need("kh2sora/core/bossgen.lua")
local ArenaData = need("kh2sora/core/arenadata.lua")
local Actor = need("kh2sora/core/actor.lua") -- who is a person or a boss (one question for all)

-- kh2sora_boss_ring (default Ring.RADIUS = 500, DATA eh21, 200..3000) is made with the other boss ConVars in autorun/kh2sora_init.lua
-- (replicated: the clients' settings slider reads it)
local cvRing = GetConVar("kh2sora_boss_ring")

local LOOK_UP = 64 -- u above the spawn point where a ground probe starts (ours: a low ceiling there = blocked)
local LOOK_DOWN = 256 -- u below the spawn point a ground probe reaches (ours: deeper = a drop = uneven)
local BODY = 36 -- u above the floor where the clear-path test runs (ours: half the 72 u player hull)
local HULL = Vector(8, 8, 8) -- the clear-path test's box (ours: a prop or wall gap narrower than 16 u still blocks)

function KH2Sora.RingRadius() return cvRing and cvRing:GetFloat() or Ring.RADIUS end

-- players never block a ring (they become its fighters or are pushed out); props, NPCs and the map do
local function solid(ent) return not ent:IsPlayer() end

local IN = 48 -- u inside the edge the spawner stands at least when the ring is moved for him (ours)
local NEAR = 100 -- u from the spawner to the middle of a boss's own ring, at most (ours: eight in a loose group round him are all in Axel's 275.6)

local function hull(a, b) -- a clear way for a body between two spots on the floor?
	local h = util.TraceHull({ start = Vector(a.x, a.y, a.z + BODY), endpos = Vector(b.x, b.y, b.z + BODY), mins = -HULL, maxs = HULL, mask = MASK_PLAYERSOLID, filter = solid })
	return not (h.Hit or h.StartSolid)
end
-- Is the floor found there the map's own (Twilight Town's ground is, sh_mapask.lua)? The boss's lines ask the map alone (map_line): on a floor of props he would drop through. Refused, and not
-- held up by them: a prop may be moved, unfrozen or removed in the middle of a fight, and everything of his (feet, jumps, the arena on each
-- screen) goes by the map. Plates lying on the ground (no more than FLAT over it) are good
local function onMap(pos, spots)
	for _, s in ipairs(spots) do
		if not KH2Sora.MapLine({ start = Vector(s.x, s.y, pos.z + LOOK_UP), endpos = Vector(s.x, s.y, s.z - Ring.FLAT) }).Hit then return false end
	end
	return true
end
local function tryAt(pos, r)
	local base -- the centre's floor, set by the first probe (the centre itself)
	local spots = {}
	local function probe(x, y)
		local tr = util.TraceLine({ start = Vector(x, y, pos.z + LOOK_UP), endpos = Vector(x, y, pos.z - LOOK_DOWN),
			mask = MASK_PLAYERSOLID, filter = solid })
		if tr.StartSolid then return nil, true end
		if not tr.Hit then return nil, false end
		local gz = tr.HitPos.z
		spots[#spots + 1] = { x = x, y = y, z = gz }
		if not base then base = gz; return gz, false end
		return gz, not hull({ x = pos.x, y = pos.y, z = base }, { x = x, y = y, z = gz })
	end
	local ring, why = Ring.find(pos, probe, r, function(a, b) return not hull(a, b) end) -- (the chords between two probe spots too)
	if ring and not onMap(pos, spots) then return nil, "props" end
	return ring, why
end

function KH2Sora.RingFind(pos, ply, r, quiet, host)
	local own = r ~= nil
	r = r or KH2Sora.RingRadius()
	-- a Sora who spawns him will fight him: a ring that is moved has him in it, with a clear way to its centre. Anybody else (a host): a clear way
	-- from the place he chose
	local me = IsValid(ply) and ply:IsPlayer() and ply:Alive() and KH2Sora.IsSora(ply) and ply:GetPos() or nil
	local asked = pos
	local function seek(r)
		local pos = me and Ring.reach(asked, me, own and NEAR or r, own and NEAR or r - IN) or asked
		local from = me or pos
		local ring, why, moved = Ring.search(pos, function(c)
			local got, no = tryAt(c, r)
			if got and c ~= pos and not (hull(got, { x = from.x, y = from.y, z = me and from.z or got.z }) and (not me or Ring.inside(got, me))) then return nil, "blocked" end
			return got, no
		end, r, function(c)
			return (c.x - from.x) ^ 2 + (c.y - from.y) ^ 2 <= math.max(0, r - IN) ^ 2
		end, me and math.atan2(me.y - pos.y, me.x - pos.x) or 0)
		return ring, why, moved, pos
	end
	local ring, why, moved, pos = seek(r)
	if ring then
		KH2Sora.Log("BOSS ring at %.0f,%.0f,%.0f r=%.0f%s", ring.x, ring.y, ring.z, ring.r, moved > 0 and string.format(" moved=%.0f", moved) or "")
		return ring
	end
	local less = (not own or host) and not quiet and Ring.smaller(r, function(n) return seek(n) ~= nil end) or nil -- (the way out: the host's setting)
	KH2Sora.Log("BOSS ring refused %s pos=%.0f,%.0f,%.0f r=%.0f%s", why, pos.x, pos.y, pos.z, r, less and " fits=" .. less or "")
	if not quiet and IsValid(ply) and ply:IsPlayer() then
		KH2Sora.Say(ply, Ring.refuse_line(why, less)) -- (sv_ownlines.lua)
	end
	return nil, why
end

local function no_entity() return false end
-- One request and one answer for all of them, read at once; and what was asked in this tick already is not traced again: half of his lines are the
-- same twice in one frame (his floor before and after a step that went nowhere). Nothing of the map moves within a tick. Every trace makes
-- four Vectors, and the dead ones make the collector's stop longer (our notes)
local ASK, OUT = { start = Vector(0, 0, 0), endpos = Vector(0, 0, 0) }, {}
ASK.output = OUT
local KNOWN = 16
local known, nKnown, knownAt = {}, 0, nil
-- world: the map alone (Ring.world floor), else as before
local function map_line(ax, ay, az, bx, by, bz, world)
	world = world and true or false
	local now = CurTime()
	if now ~= knownAt then knownAt, nKnown = now, 0 end
	for i = 1, nKnown do
		local k = known[i]
		if k[1] == ax and k[2] == ay and k[3] == az and k[4] == bx and k[5] == by and k[6] == bz and k[7] == world then
			return k[8], k[9], k[10], k[11], k[12], k[13], k[14], k[15]
		end
	end
	local s, e = ASK.start, ASK.endpos
	s.x, s.y, s.z, e.x, e.y, e.z = ax, ay, az, bx, by, bz
	ASK.filter = world and no_entity or nil
	local tr = KH2Sora.MapLine(ASK) or OUT
	local hit, solid, hx, hy, hz, nx, ny, nz = tr.Hit and true or false, tr.StartSolid, nil, nil, nil, nil, nil, nil
	if hit then
		local p, n = tr.HitPos, tr.HitNormal
		hx, hy, hz, nx, ny, nz = p.x, p.y, p.z, n.x, n.y, n.z
	end
	if nKnown < KNOWN then
		nKnown = nKnown + 1
		local k = known[nKnown] or {}
		known[nKnown] = k
		k[1], k[2], k[3], k[4], k[5], k[6], k[7] = ax, ay, az, bx, by, bz, world
		k[8], k[9], k[10], k[11], k[12], k[13], k[14], k[15] = hit, hx, hy, hz, nx, ny, nz, solid
	end
	return hit, hx, hy, hz, nx, ny, nz, solid
end
KH2Sora.RingLine = map_line -- (tests)

function KH2Sora.RingWorld(ring) return Ring.world(ring, map_line) end

function KH2Sora.RingClamp(ring, from, to)
	local p = Ring.clamp(ring, from, to)
	return Vector(p.x, p.y, p.z)
end

local function seen(ent) -- does a fighter of his see the room? Asked once a tick
	local at, yes
	return function()
		local now = CurTime()
		if at == now then return yes end
		at, yes = now, false
		for _, p in ipairs(player.GetAll()) do
			if p:GetNW2Entity("kh2sora_boss") == ent and not p:IsBot() and p:GetInfoNum("kh2sora_boss_room", 1) ~= 0 and (p:GetInfoNum("kh2sora_boss_arena", 1) ~= 0 or KH2Sora.TownArenaUp ~= nil and KH2Sora.TownArenaUp(p)) then
				yes = true
				break
			end
		end
		return yes
	end
end
local plans = {} -- boss -> Ring.plans
function KH2Sora.RingPlan(name, n)
	if plans[name] == nil then
		local t = KH2Sora.GenLoad and KH2Sora.GenLoad:read(ArenaData.file(name), { once = true })
		plans[name] = Ring.plans(type(t) == "table" and t.v == 1 and t[name])
	end
	return plans[name][n or 0]
end
function KH2Sora.RingRoom(ring, ent, name, n, open)
	local body = BossGen.EDGE[name]
	if not body then return nil end
	local p = KH2Sora.RingPlan(name, n)
	local text = Ring.plan_text(body.fighter, p, open, ring.clip)
	if not text then
		KH2Sora.Log("BOSS ring no edge for %s in this build (run Setup again): %s", name, (n or 0) == 0 and "a circle" or "shape " .. n .. " is not there")
		return nil
	end
	ent:SetRingEdge(text)
	local at, yaw = Ring.room(ent), ent:GetRingYaw()
	Ring.dress(ring, at.edge, yaw)
	ring.rock, ring.rocky, ring.wall, ring.lid = p.rock, seen(ent), p.high, p.high -- (its walls have a lid: core/ring.lua)
	if p.bad then KH2Sora.Log("BOSS ring the rock of %s's room does not read: his attacks fly through it", name) end
	ring.self, ring.stop = Units.khcm_to_u(body.self), nil
	KH2Sora.Log("BOSS ring edge=%.0f..%.0f cm", Units.u_to_khcm(at.edge.least), Units.u_to_khcm(at.edge.most))
	return Ring.dress({ x = ring.x, y = ring.y, z = ring.z, r = ring.r }, at.edge, yaw, at.inset)
end

local STUCK = 0.5 -- s (ours)
local STEP = 18 -- u: from there down onto the floor, so that a slope under his hull is no wall (GMod's step height)
local function wall(e) return not Actor.is(e) end -- what a way out does not go through: the map, props (a player, an NPC, a boss: no wall)
function KH2Sora.RingPushOut(ring, ent, toward)
	if not IsValid(ent) then return false end
	local q = ent:GetPos()
	if not Ring.inside(ring, q) then return false end
	ring.stuck = ring.stuck or {}
	if CurTime() < (ring.stuck[ent] or 0) then return false end
	local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
	local function floor(c) -- -> where he stands there | nil
		local tr = util.TraceLine({ start = Vector(c.x, c.y, ring.z + LOOK_UP), endpos = Vector(c.x, c.y, ring.z - LOOK_DOWN), mask = MASK_PLAYERSOLID, filter = wall })
		if tr.StartSolid or not tr.Hit or math.abs(tr.HitPos.z - ring.z) > Ring.FLAT then return nil end
		local z = tr.HitPos.z
		if z > c.z then c = { x = c.x, y = c.y, z = z + 1 } end -- (else his own height: he may be in a jump)
		local v = Vector(c.x, c.y, c.z)
		if util.TraceHull({ start = v, endpos = v, mins = mins, maxs = maxs, filter = ent, mask = MASK_PLAYERSOLID }).StartSolid then return nil end
		return c
	end
	local function open(c)
		c = floor(c)
		if not c then return nil end
		local h = util.TraceHull({ start = Vector(q.x, q.y, q.z + BODY), endpos = Vector(c.x, c.y, c.z + BODY), mins = -HULL, maxs = HULL, mask = MASK_PLAYERSOLID, filter = wall })
		return not (h.Hit or h.StartSolid) and c or nil
	end
	local p = Ring.push_out(ring, q, { open, floor }, toward)
	if not p then
		local first = not ring.stuck[ent]
		ring.stuck[ent] = CurTime() + STUCK
		if first then KH2Sora.Log("BOSS ring push stuck %s", tostring(ent)) end
		return false
	end
	ent:SetPos(Vector(p.x, p.y, p.z))
	return true
end

function KH2Sora.RingStand(ring, ent, x, y)
	local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
	if not Ring.inside(ring, { x = x, y = y }) then return nil end
	local tr = util.TraceLine({ start = Vector(x, y, ring.z + LOOK_UP), endpos = Vector(x, y, ring.z - LOOK_DOWN), mask = MASK_PLAYERSOLID, filter = wall })
	if tr.StartSolid or not tr.Hit or math.abs(tr.HitPos.z - ring.z) > Ring.FLAT then return nil end
	local z = tr.HitPos.z
	local h = util.TraceHull({ start = Vector(x, y, z + STEP), endpos = Vector(x, y, z - 1), mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, filter = wall })
	if h.StartSolid then return nil end
	return h.Hit and h.HitPos or Vector(x, y, z)
end
