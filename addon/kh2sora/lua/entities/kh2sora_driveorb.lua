-- KH2 Drive orb (drive task 8): a shared scripted entity. Spawned only by sv_drive.lua (KH2Sora.OrbDrop: a kill by a Sora
-- with kh2sora_feature_drive 1, or kh2sora_dbg_orb_drop); anything else that creates one (ent_create) removes it at once.
-- Server: no physics. The orb pops up (orbPopUp) and drifts outward (orbSpread), falls with Sora's gravity row (GUESS)
-- until a trace finds the floor; on the floor it waits for core/orbs.lua Orbs.taker (the nearest Sora in KH2's pickup
-- reach, one taker), then flies to that Sora's centre at orbFlySpeed and is taken within orbTake (GUESS):
-- KH2Sora.OrbTake (sv_drive.lua: Drive.gain once, a full gauge / a form takes it for 0), then removed. Removed too after
-- orbLife (KH2Sora.OrbExpired: "ORB expire"), when the feature goes 0, at map cleanup, or as the oldest past orbMax.
-- Client: a yellow glow sprite (small / big size: GUESS look; KH2's obj/PRIZE.mdlx is later work). NW: Big (Bool).
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Drive Orb"
ENT.Author = "GMODHearts"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

local Orbs = include("kh2sora/core/orbs.lua")
local Params = include("kh2sora/core/params.lua")
local Units = include("kh2sora/core/units.lua")

local function P(k) return Params[k].value end

function ENT:SetupDataTables()
	self:NetworkVar("Bool", 0, "Big")
end

if CLIENT then
	local mat = Material("sprites/light_glow02_add")
	local COL = Color(255, 210, 40) -- GUESS: KH2's Drive orbs are yellow
	local LIFT = 4 -- u above the floor point (GUESS look)

	function ENT:Initialize()
		self:SetRenderBounds(Vector(-16, -16, -16), Vector(16, 16, 24))
	end

	function ENT:Draw()
		if KH2Sora and KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(self, self.Draw, self) then return end
		local s = self:GetBig() and 22 or 13 -- u, GUESS look
		render.SetMaterial(mat)
		render.DrawSprite(self:GetPos() + Vector(0, 0, LIFT), s, s, COL)
		render.DrawSprite(self:GetPos() + Vector(0, 0, LIFT), s * 0.45, s * 0.45, color_white)
	end
	ENT.DrawTranslucent = ENT.Draw
	return
end

local cvDrive = GetConVar("kh2sora_feature_drive")
local cvTools = GetConVar("kh2sora_debug_tools")
local function on() return cvDrive ~= nil and cvDrive:GetBool() end
local function dbg() return cvTools ~= nil and cvTools:GetBool() end

-- GMod (x, y, z up, u) -> KH (x, y up, z, cm), for Orbs.taker
local function kh(v)
	return { x = Units.u_to_khcm(v.x), y = Units.u_to_khcm(v.z), z = Units.u_to_khcm(v.y) }
end

local Actor = include("kh2sora/core/actor.lua")
local function solidFor(e)
	return not (Actor.is(e) or e:GetClass() == "kh2sora_driveorb")
end

function ENT:Initialize()
	if not self.kh2sora_drop then -- spawned by sv_drive.lua only
		self:Remove()
		return
	end
	self:SetModel("models/props_junk/PopCan01a.mdl") -- never drawn (the client draws a sprite); gives the entity bounds
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_NONE)
	self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	self:DrawShadow(false)
	self.born = CurTime()
	self.state = "pop"
	self.vz = self.vz or P("orbPopUp")
	self.vx, self.vy = self.vx or 0, self.vy or 0
end

-- pop-up / fall: one tick of gfr GFR; lands on a floor the trace finds
function ENT:StepFall(gfr)
	local dz, vz = Orbs.fall(self.vz, gfr)
	self.vz = vz
	local pos = self:GetPos()
	local to = pos + Vector(Units.khcm_to_u(self.vx * gfr), Units.khcm_to_u(self.vy * gfr), Units.khcm_to_u(dz))
	local tr = util.TraceLine({ start = pos, endpos = to, mask = MASK_SOLID, filter = solidFor })
	if not tr.Hit then
		self:SetPos(to)
		return
	end
	if tr.HitNormal.z > 0.7 and dz <= 0 then
		self:SetPos(tr.HitPos)
		self.state = "floor"
		self.vx, self.vy, self.vz = 0, 0, 0
		if dbg() then self:LogLand("land") end
		return
	end
	-- a wall or a ceiling: stop the drift / the rise, keep falling
	self:SetPos(tr.HitPos + tr.HitNormal)
	self.vx, self.vy = 0, 0
	if self.vz > 0 then self.vz = 0 end
end

local function soraList()
	local list, pos = {}, {}
	for _, p in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(p) and p:Alive() then
			list[#list + 1] = p
			pos[#pos + 1] = kh(p:GetPos())
			pos[#pos].draw = KH2Sora.OrbDraw and KH2Sora.OrbDraw(p) or 0 -- master task 7: Draw reaches farther
		end
	end
	return list, pos
end

-- debug (kh2sora_debug_tools 1; fix 1): where the orb landed / expired, the nearest living Sora's feet, KH cm, and
-- Orbs.in_reach ("ORB land|expire ent=.. h=<horizontal cm> dy=<cm> reach=0|1")
function ENT:LogLand(tag)
	local o, bp, bd = self:GetPos(), nil, math.huge
	for _, p in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(p) and p:Alive() then
			local d = p:GetPos():DistToSqr(o)
			if d < bd then bp, bd = p, d end
		end
	end
	if not bp then return KH2Sora.Log("ORB %s ent=%d pos=%.1f,%.1f,%.1f sora=none", tag, self:EntIndex(), o.x, o.y, o.z) end
	local f = bp:GetPos()
	local dx, dy, dz = Units.u_to_khcm(o.x - f.x), Units.u_to_khcm(o.z - f.z), Units.u_to_khcm(o.y - f.y)
	KH2Sora.Log("ORB %s ent=%d pos=%.1f,%.1f,%.1f feet=%.1f,%.1f,%.1f ply=%d h=%.0f dy=%.0f reach=%d", tag, self:EntIndex(),
		o.x, o.y, o.z, f.x, f.y, f.z, bp:EntIndex(), math.sqrt(dx * dx + dz * dz), dy,
		Orbs.in_reach(dx, dy, dz, KH2Sora.OrbDraw and KH2Sora.OrbDraw(bp) or 0) and 1 or 0)
end

function ENT:Take(ply)
	if self.taken then return end
	self.taken = true
	if KH2Sora.OrbTake then KH2Sora.OrbTake(ply, self:GetBig()) end
	self:Remove()
end

function ENT:Think()
	if self.taken then return end
	if not on() then
		self:Remove()
		return
	end
	if CurTime() - (self.born or CurTime()) >= P("orbLife") then
		self.taken = true
		if dbg() then self:LogLand("expire") end
		if KH2Sora.OrbExpired then KH2Sora.OrbExpired(1) end
		self:Remove()
		return
	end
	local gfr = engine.TickInterval() * 60 -- KH2 runs 60 GFR a second
	if self.state == "pop" then
		self:StepFall(gfr)
	elseif self.state == "floor" then
		local list, pos = soraList()
		local i = Orbs.taker(kh(self:GetPos()), pos)
		-- fix 1: kh2sora_debug_tools 1 -> "ORB floor .." every 30 ticks on the floor (the reach check's inputs)
		self.floorN = (self.floorN or 0) + 1
		if dbg() and self.floorN % 30 == 0 then self:LogLand("floor") end
		if i then
			self.taker = list[i]
			self.state = "fly"
		end
	end
	if self.state == "fly" then
		local ply = self.taker
		if not (IsValid(ply) and KH2Sora.IsSora(ply) and ply:Alive()) then
			self.taker, self.state, self.vz = nil, "pop", 0 -- back to the floor; another Sora may take it
		else
			local dest = ply:WorldSpaceCenter()
			local d = Units.u_to_khcm(self:GetPos():Distance(dest))
			local step = P("orbFlySpeed") * gfr
			if d - step <= P("orbTake") then
				self:Take(ply)
				return
			end
			self:SetPos(self:GetPos() + (dest - self:GetPos()):GetNormalized() * Units.khcm_to_u(step))
		end
	end
	self:NextThink(CurTime())
	return true
end
