-- The floor of Twilight Town's hidden arena (core/townarena.lua; sv_townarena.lua makes and takes it). Made as the town's ground is (kh2sora_town.lua): the same mesh on both sides, here
-- from numbers in the code, so everybody has it, also a player whose PC has no Twilight Town. It is no ground of the town's (kh2sora_townground): it is solid for all, and the camera meets it.
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Hidden arena"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.DisableDuplicator = true
ENT.DoNotDuplicate = true
ENT.PhysgunDisabled = true
ENT.RenderGroup = RENDERGROUP_OPAQUE

function ENT:SetupDataTables() end
function ENT:CanTool() return false end
function ENT:CanProperty() return false end
function ENT:CanDrive() return false end
function ENT:GravGunPunt() return false end
function ENT:GravGunPickupAllowed() return false end

local AGAIN = 0.25 -- s after a try GMod refused
function ENT:Build()
	local Hidden, list = KH2Sora.TownArena, {}
	for i, p in ipairs(KH2Sora.Town.triangles(Hidden.faces())) do list[i] = Vector(p[1], p[2], p[3]) end
	local ok = self:PhysicsFromMesh(list, "concrete")
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetCollisionGroup(COLLISION_GROUP_NONE)
	self:EnableCustomCollisions(true)
	local H = Hidden.HALF
	self:SetCollisionBounds(Vector(-H, -H, -10), Vector(H, H, 10))
	if CLIENT then self:SetRenderBounds(Vector(-H, -H, -10), Vector(H, H, 10)) end
	local phys = self:GetPhysicsObject()
	self.built = ok ~= false and IsValid(phys)
	if not self.built then
		self.again = CurTime() + AGAIN
		return false
	end
	phys:EnableMotion(false)
	phys:Sleep()
	KH2Sora.MapGround(self)
	KH2Sora.Log("TOWN arena floor side=%s", SERVER and "sv" or "cl")
	return true
end
-- it did not become solid, or a client has lost its solids (kh2sora_town.lua Hold)
function ENT:Hold()
	if self.built and IsValid(self:GetPhysicsObject()) then return end
	if not self.built and CurTime() < (self.again or 0) then return end
	self:Build()
end

local HOOK = "kh2sora_townarena_hold"
function ENT:Initialize()
	self:DrawShadow(false)
	if SERVER and not self.kh2sora_setup then return self:Remove() end -- (ent_create, a save game)
	KH2Sora.TownArenaFloor(self)
	self:Build()
	if CLIENT then
		hook.Add("SetupMove", HOOK, function() -- (prediction runs before Think)
			local e = KH2Sora.TownArenaFloor()
			if e then e:Hold() else hook.Remove("SetupMove", HOOK) end
		end)
	end
end
function ENT:Think()
	KH2Sora.TownArenaFloor(self)
	self:Hold()
	if CLIENT then self:SetNextClientThink(CurTime()) else self:NextThink(CurTime() + AGAIN) end
	return true
end

if SERVER then
	function ENT:UpdateTransmitState() return TRANSMIT_ALWAYS end -- a client without it would fall
	return
end
function ENT:Draw() if KH2Sora.TownArenaDraw then KH2Sora.TownArenaDraw(self) end end
