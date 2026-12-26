-- Finds the edge for KH2's ledge grab (core/ledge.lua has the rules and the numbers, core/loco.lua the modes hang / climb). Shared: the server and the
-- predicting client run the same traces. kh2sora_feature_ledge 0 = no trace at all.
--   KH2Sora.LedgeAt(ply, pos, s) -> { move = KH cm to his place at the edge, yaw = KH facing the wall } | nil     only while he may grab, or hangs
-- KH2 looks for an edge line in a box around him (EXE). A GMod map has no such lines (GUESS, ours): from his middle 8 ways out (on the
-- edge: only the way he faces), a 2 u wide slab as high as the band his hands reach finds a wall, a ray down just behind its face its top. The nearest counts.
-- No edge: the sky, actors, what he holds no floor on (debris, weapons), a top steeper than a floor.
-- Logs (kh2sora_debug_move 1): "LEDGE grab ply= top= dist= ent=", "LEDGE climb", "LEDGE end why=", once per airtime "LEDGE no why=high|low|far|floor|room".
local Ledge = include("kh2sora/core/ledge.lua")
local Units = include("kh2sora/core/units.lua")
local M = include("kh2sora/core/movemath.lua")
local Params = include("kh2sora/core/params.lua")
local Actor = include("kh2sora/core/actor.lua")
assert(Ledge and Units and M and Params and Actor, "kh2sora: a ledge core file failed to load")
local function U(k) return Units.khcm_to_u(Params[k].value) end
local FLOOR_NZ, WALL_NZ = 0.7, 0.3 -- a floor as sh_move.lua's; a face nearer to upright than 17 deg is a wall (GUESS)
local MASK = MASK_SOLID
local IN = 2 -- u behind the face for the ray down (GUESS)
local cvOn, cvDebug = GetConVar("kh2sora_feature_ledge"), nil

local function solidFor(ply)
	return KH2Sora.NotTown(ply, function(e) return e ~= ply and not Actor.is(e) and not e.kh2sora_towntram end) -- (KH2's tram has no edge line, and would drive on without him)
end
local function hullTr(s, e, mins, maxs, filter)
	return util.TraceHull({ start = s, endpos = e, mins = mins, maxs = maxs, mask = MASK, filter = filter, collisiongroup = COLLISION_GROUP_PLAYER_MOVEMENT })
end

-- one way out from his middle -> { top z, dist u, n, ent } | nil
local function look(pos, dir, reach, lo, hi, filter)
	local tr = hullTr(pos + Vector(0, 0, lo), pos + Vector(dir.x * reach, dir.y * reach, lo), Vector(-1, -1, 0), Vector(1, 1, hi - lo), filter)
	if not tr.Hit or tr.StartSolid or tr.HitSky or math.abs(tr.HitNormal.z) > WALL_NZ then return nil end
	local n = Vector(tr.HitNormal.x, tr.HitNormal.y, 0)
	n:Normalize()
	local p = Vector(tr.HitPos.x - n.x, tr.HitPos.y - n.y, 0) -- on the face (the slab is 1 u thick to each side)
	local dist = (pos.x - p.x) * n.x + (pos.y - p.y) * n.y
	-- the foot straight in front of him first; past the end of the wall: where the slab touched it
	for _, q in ipairs({ Vector(pos.x - n.x * dist, pos.y - n.y * dist, 0), p }) do
		local x, y = q.x - n.x * IN, q.y - n.y * IN
		local d = util.TraceLine({ start = Vector(x, y, pos.z + hi + 1), endpos = Vector(x, y, pos.z + lo - 1), mask = MASK, filter = filter,
			collisiongroup = COLLISION_GROUP_PLAYER_MOVEMENT })
		if d.Hit and not d.StartSolid and not d.HitSky and d.HitNormal.z >= FLOOR_NZ then
			return { top = d.HitPos.z, dist = dist, n = n, at = q, ent = d.Entity }
		end
	end
	return nil
end

local function note(ply, why)
	if ply.kh2sora_ledgeno == why or CLIENT then return end
	ply.kh2sora_ledgeno = why
	KH2Sora.Log("LEDGE no ply=%d why=%s", ply:EntIndex(), why)
end

function KH2Sora.LedgeAt(ply, pos, s)
	cvOn = cvOn or GetConVar("kh2sora_feature_ledge")
	if not (cvOn and cvOn:GetBool()) then return nil end
	local hung = s.mode == "hang"
	if not hung and not Ledge.due(s) then return nil end
	cvDebug = cvDebug or GetConVar("kh2sora_debug_move")
	local debug = cvDebug and cvDebug:GetBool()
	local hands = U("hangHeight")
	local lo, hi = hands - U("hangRangeL"), hands + U("hangRangeH")
	local reach = Units.khcm_to_u(Ledge.reach())
	local filter = solidFor(ply)
	local face = math.rad(M.gmod_yaw(s.yaw))
	local best
	for i = 0, hung and 0 or 7 do
		local a = face + i * math.pi / 4
		local e = look(pos, { x = math.cos(a), y = math.sin(a) }, reach, lo, hi, filter)
		if e and (not best or e.dist < best.dist - 0.01) then best = e end
	end
	if not best then return nil end
	local r = Units.khcm_to_u(Ledge.radius())
	local to = Vector(best.at.x + best.n.x * r, best.at.y + best.n.y * r, best.top - hands)
	if not hung then
		local mins, maxs = ply:GetHull()
		local down = U("hangMargin") - (best.top - pos.z) -- the floor must be farther under his feet than this
		local floor
		if down > 0 then
			local f = hullTr(pos, pos - Vector(0, 0, down), mins, maxs, filter)
			if f.Hit then floor = Units.u_to_khcm(pos.z - f.HitPos.z) end
		end
		local ok, why = Ledge.fits({ top = Units.u_to_khcm(best.top - pos.z), dist = Units.u_to_khcm(best.dist), floor = floor })
		-- KH2 EXE: his body must fit at the place
		if ok and hullTr(to, to, mins, maxs, filter).StartSolid then ok, why = false, "room" end
		if not ok then
			if debug then note(ply, why) end
			return nil
		end
		if debug and (SERVER or IsFirstTimePredicted()) then
			KH2Sora.Log("LEDGE %sgrab ply=%d top=%.1f dist=%.1f ent=%s", SERVER and "" or "pred ", ply:EntIndex(), Units.u_to_khcm(best.top - pos.z),
				Units.u_to_khcm(best.dist), best.ent:IsValid() and best.ent:GetClass() or "world")
		end
	end
	local k = M.from_gmod(-best.n.x, -best.n.y, 0)
	return { move = M.from_gmod(to.x - pos.x, to.y - pos.y, to.z - pos.z), yaw = math.atan2(k.x, k.z) }
end

-- after the step (sh_move.lua): the log lines
function KH2Sora.LedgeLog(ply, s)
	if s.ev.landed or s.ev.hang_start then ply.kh2sora_ledgeno = nil end
	if CLIENT or not (s.ev.climb_start or s.ev.hang_end) then return end
	if s.ev.climb_start then return KH2Sora.Log("LEDGE climb ply=%d gfr=%d", ply:EntIndex(), s.gfr) end
	KH2Sora.Log("LEDGE end ply=%d why=%s", ply:EntIndex(), s.ev.hang_end)
end
