-- The body of one Shadow Flare orb of Sephiroth's: KH2's object 2322 `B_EX360`, without a picture, there to be locked on to and hit (core/bossorb.lua). Only sv_bossorb.lua makes one, where the
-- orb's light is; one spawned any other way removes itself. Not solid, takes no GMod damage, drawn by nobody: the light is an effect of his (Fx = its handle, cl_bossfx.lua).
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Shadow Flare orb"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.kh2sora_orb = true -- (from its class on, before Initialize)

local R = Vector(15.75, 15.75, 15.75) -- u: 40 cm, the ball it is hit on (BossOrb.R; DATA B_EX360.mdlx row 1)

function ENT:SetupDataTables()
	self:NetworkVar("Entity", 0, "Boss")
	self:NetworkVar("Int", 0, "Fx")
end

function ENT:Initialize()
	if SERVER then
		if not self.kh2sora_setup then return self:Remove() end
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_NONE)
		self:DrawShadow(false)
	end
	self:SetCollisionBounds(-R, R)
	if KH2Sora and KH2Sora.Orbs then KH2Sora.Orbs[self] = true end
end

-- (no OnRemove: a client's full update runs it for an entity that stays, and that client would forget the orb. KH2Sora.Orbs lets go of what is gone by itself, and who reads it asks IsValid)
function ENT:OnTakeDamage() end
if SERVER then
	function ENT:UpdateTransmitState() return TRANSMIT_ALWAYS end -- (a target from anywhere in his ring)
else
	function ENT:Draw() end
end
