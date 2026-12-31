-- A Sora who has died, floating (D-BOSS-89; sv_float.lua makes it, cl_float.lua draws it). Nothing can touch it: no body, no physics, no damage. One
-- spawned any other way removes itself. NetworkVars: Ply = whose it is; From / FromYaw = where he stood when he died; T0 = when (server time);
-- Cut = he floats at once, without the way there (beaten by a boss: that is under the full white, D-BOSS-82); Fall = but he comes down from there in so many seconds (D-BOSS-657);
-- RestBy = so much lower (u) he lies from Rest (server time, 0 = not yet) on: that boss and his arena are gone (D-BOSS-688).
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Floating Sora"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.DisableDuplicator = true
ENT.RenderGroup = RENDERGROUP_OPAQUE

function ENT:SetupDataTables()
	self:NetworkVar("Entity", 0, "Ply")
	self:NetworkVar("Vector", 0, "From")
	self:NetworkVar("Float", 0, "T0")
	self:NetworkVar("Float", 1, "FromYaw")
	self:NetworkVar("Float", 2, "Fall")
	self:NetworkVar("Float", 3, "Rest")
	self:NetworkVar("Float", 4, "RestBy")
	self:NetworkVar("Bool", 0, "Cut")
end

function ENT:Initialize()
	if SERVER then
		if not self.kh2sora_setup then return self:Remove() end
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_NONE)
		return
	end
	self:SetRenderBounds(Vector(-90, -90, -160), Vector(90, 90, 90))
	if KH2Sora and KH2Sora.FloatAdd then KH2Sora.FloatAdd(self) end
end

function ENT:OnTakeDamage() end

if SERVER then
	function ENT:Think() -- his next life takes it away at once (sv_float.lua); this is for every other way
		if not (KH2Sora and KH2Sora.FloatStays and KH2Sora.FloatStays(self)) then return self:Remove() end
		self:NextThink(CurTime())
		return true
	end
else
	function ENT:Draw(flags)
		if KH2Sora and KH2Sora.BossAlone and KH2Sora.BossAlone(self:GetPly()) then return end -- (cl_boss.lua: a scene that shows one Sora)
		if KH2Sora and KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(self, self.Draw, self, flags) then return end
		if KH2Sora and KH2Sora.FloatDraw then KH2Sora.FloatDraw(self, flags) end
	end
	function ENT:OnRemove()
		if KH2Sora and KH2Sora.FloatGone then KH2Sora.FloatGone(self) end
	end
end
