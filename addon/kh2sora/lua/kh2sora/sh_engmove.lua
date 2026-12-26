-- Garry's Mod's own movement for Sora on ladders and in deep water: the glue of core/engmove.lua. Shared and predicted: both realms ask the same map in the Move
-- hook (sh_move.lua includes this file) and keep the answer in his NetworkVars Engine (it has him) and EngineWet (.. in water).
--   EM.moves(ply) -> bool        (KH2Sora.EngineMoves) the engine moves him: dead, a seat, noclip, a prop under "Drive", a ladder, deep water. As the last command left it
--   EM.way(ply) -> "ladder" | "water" | "dry" | nil     (KH2Sora.EngineWay)
--   KH2Sora.EngineDeep(ply) -> bool      for one in water: false = he stands, his head out
--   EM.step(ply, mv, free) -> bool    the same for the command that runs now; free = he may go for a ladder (his mode); turns him with his way
-- What this means for him: as the engine's other states always did (sh_move.lua): the swing, glide or fall ends, no combo, spell, item, lock-on or Drive, a hit takes
-- health but plays no reaction. Damage, Second Chance and drowning are as everywhere. His Drive Form goes on (EM.left: this command is the first of his own again).
local EM = {}
local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local EngMove = need("kh2sora/core/engmove.lua")
local NV = need("kh2sora/core/netvars.lua").accessors(FindMetaTable and FindMetaTable("Entity"))
local WET, LADDER = 0x30, 0x20000000 -- CONTENTS_WATER + CONTENTS_SLIME; CONTENTS_LADDER (Source's bspflags.h)
local WAIST = 36 -- u: half a player's 72 (the engine's water level 2)
local EYES = 64 -- u: a standing player's
local AHEAD = 24 -- u from his middle: 16 is his own half width
local WALL = 32 -- u: how far a ladder's wall may be from his middle

-- ------------------------------------------------------------------ the question
local at, to, OUT = Vector(0, 0, 0), Vector(0, 0, 0), {}
local function nobody(e) return not e:IsPlayer() end
local ASK = { start = at, endpos = to, filter = nobody, output = OUT }
local function line(o, dx, dy, far, mask) -- from his waist
	at.x, at.y, at.z = o.x, o.y, o.z + WAIST
	to.x, to.y, to.z = o.x + dx * far, o.y + dy * far, o.z + WAIST
	ASK.mask = mask
	return util.TraceLine(ASK) or OUT
end
local NONE = {}
-- does he go for a ladder: the stick toward one close to him, or Use beside a usable one
local function wants(mv, o)
	local ladders = KH2Sora.Ladders or NONE -- (sh_ladders.lua)
	local f, s = mv:GetForwardSpeed(), mv:GetSideSpeed()
	local l = math.sqrt(f * f + s * s)
	if l > 0 then
		local a = math.rad(mv:GetMoveAngles().y)
		local c, n = math.cos(a), math.sin(a)
		local dx, dy = (f * c + s * n) / l, (f * n - s * c) / l
		if #ladders > 0 and EngMove.near(ladders, o.x, o.y, o.z, dx, dy) then return true end
		if line(o, dx, dy, AHEAD, LADDER).Hit then return true end -- (a ladder made of brushes)
	end
	return #ladders > 0 and mv:KeyPressed(IN_USE) and EngMove.near(ladders, o.x, o.y, o.z) ~= nil
end

local function other(ply) -- the engine's states that nobody has to look for
	local mt = ply:GetMoveType()
	return not ply:Alive() or mt ~= MOVETYPE_WALK and mt ~= MOVETYPE_LADDER or ply:InVehicle() or ply:IsDrivingEntity() -- (GMod's "Drive": the prop's place is in the move then)
end
function EM.moves(ply)
	return other(ply) or ply:GetMoveType() == MOVETYPE_LADDER or ply:WaterLevel() >= 2 or ply.GetEngine ~= nil and NV.GetEngine(ply)
end

local function water(o, up) -- is there water so far over his feet
	at.x, at.y, at.z = o.x, o.y, o.z + up
	return bit.band(util.PointContents(at), WET) ~= 0
end
-- in water: is he in the deep, or does he stand with his head out (he wades: sh_anim.lua)
function KH2Sora.EngineDeep(ply) return not ply:OnGround() or water(ply:GetPos(), EYES) end

-- which of the two things of this file he is in: "ladder" | "water" | "dry" (on his way to a ladder, or in the air after either) | nil
function EM.way(ply)
	if other(ply) then return nil end
	if ply:GetMoveType() == MOVETYPE_LADDER then return "ladder" end
	return ply.GetEngine ~= nil and NV.GetEngine(ply) and (NV.GetEngineWet(ply) and "water" or "dry") or nil
end

local function face(ply, want)
	local y = EngMove.turn(NV.GetYaw(ply), want, EngMove.TURN * engine.TickInterval())
	NV.SetYaw(ply, y)
	NV.SetYawPrev(ply, y)
end
-- on a ladder he looks at its wall: the one before him, else the nearest around him; none (it stands free): as he came
local function faceWall(ply, o)
	local best, bx, by
	for i = -1, 7 do
		local a = math.rad(i < 0 and NV.GetYaw(ply) or i * 45)
		local tr = line(o, math.cos(a), math.sin(a), WALL, MASK_PLAYERSOLID + LADDER)
		if tr.Hit and not tr.StartSolid and math.abs(tr.HitNormal.z) < 0.7 and tr.Fraction < (best or 1) then
			best, bx, by = tr.Fraction, -tr.HitNormal.x, -tr.HitNormal.y
			if i < 0 then break end
		end
	end
	if best then face(ply, math.deg(math.atan2(by, bx))) end
end

function EM.step(ply, mv, free)
	local has, wet, had = false, false, NV.GetEngine(ply)
	local o = mv:GetOrigin()
	local out = other(ply)
	if not out then
		if ply:GetMoveType() == MOVETYPE_LADDER then
			has = true
			faceWall(ply, o)
		else
			local waist, level = water(o, WAIST), ply:WaterLevel()
			has = EngMove.takes(had, waist, had and (waist or water(o, WAIST - EngMove.LOWER)), level, not had or ply:OnGround(), had and mv:GetVelocity().z or 0, not waist and free and wants(mv, o))
			if has then
				local v = mv:GetVelocity()
				wet = waist or level >= 1
				if v.x * v.x + v.y * v.y > EngMove.SWIMS ^ 2 then face(ply, math.deg(math.atan2(v.y, v.x))) end
			end
		end
	end
	NV.SetEngine(ply, has)
	NV.SetEngineWet(ply, wet)
	EM.left = had and not has and not out
	return out or has
end

return EM
