-- One of a boss's own weapons as an object in the world (D-BOSS-55: Roxas' two Keyblades, which fight for the player who won The End).
-- Only sv_bossally.lua makes one, with its boss; one spawned any other way removes itself. Nothing can touch it: its hits come from the
-- fight's own numbers (core/bossally.lua). Clients draw it as they draw the boss (cl_boss.lua, cl_bossfx.lua, cl_bosssnd.lua), by the same
-- NetworkVars; BossName = "<boss>_<hand>" (gen/boss_<boss>.lua ally.<hand>), MHide 1 = not shown, AllyOf = its player, Finish = when the
-- end scene began (server time, 0 = not), Ring* = the fight's ring (core/ring.lua).
AddCSLuaFile()
AddCSLuaFile("kh2sora/core/bossclock.lua")
AddCSLuaFile("kh2sora/core/ring.lua")
local KEEP = include("kh2sora/core/bossclock.lua").KEEP
local Ring = include("kh2sora/core/ring.lua")

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "KH2 boss weapon"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_OPAQUE

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "BossName")
	self:NetworkVar("Int", 0, "MSlot")
	self:NetworkVar("Int", 1, "MSet")
	self:NetworkVar("Float", 0, "MStart")
	self:NetworkVar("Float", 1, "MF0")
	self:NetworkVar("Float", 2, "MSpeed")
	self:NetworkVar("Int", 2, "MBlend")
	self:NetworkVar("Int", 3, "MHide")
	self:NetworkVar("Int", 4, "PN")
	self:NetworkVar("Float", 3, "PT")
	Ring.vars(self, 4)
	self:NetworkVar("Float", 8, "Finish")
	self:NetworkVar("Entity", 0, "AllyOf")
	for i = 0, KEEP - 1 do
		self:NetworkVar("Vector", i, "PP" .. i)
		self:NetworkVar("Int", 5 + i, "PA" .. i)
	end
end

function ENT:Initialize()
	if SERVER then
		if not self.kh2sora_setup then return self:Remove() end
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_NONE)
		self:DrawShadow(false)
	end
	self.kh2sora_ally = true
	if CLIENT and KH2Sora and KH2Sora.BossAdd then KH2Sora.BossAdd(self) end
end

function ENT:OnTakeDamage() end
if SERVER then
	function ENT:UpdateTransmitState() return TRANSMIT_ALWAYS end -- (it goes to its player from anywhere)
else
	function ENT:Draw()
		if KH2Sora and KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(self, self.Draw, self) then return end
		if KH2Sora and KH2Sora.BossDraw then KH2Sora.BossDraw(self) end
	end
	function ENT:OnRemove()
		if KH2Sora and KH2Sora.BossDrawGone then KH2Sora.BossDrawGone(self) end
	end
end
