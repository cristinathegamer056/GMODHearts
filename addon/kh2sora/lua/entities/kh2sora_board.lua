-- A skateboard that lies on the ground: KH2's parked ones of Twilight Town, and the one a player got off (sv_board.lua makes both). GetSkin() = its deck (core/board.lua Board.DECKS). Nothing can
-- touch it. A picture only: cl_board.lua draws it (KH2Sora.BoardDrawParked); the board under somebody's feet is no entity. One spawned any other way removes itself.
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Skateboard"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.DisableDuplicator = true
ENT.RenderGroup = RENDERGROUP_OPAQUE

function ENT:Initialize()
	if SERVER then
		if not self.kh2sora_setup then return self:Remove() end
		self:SetModel("models/props_junk/PopCan01a.mdl") -- never drawn; the server needs no build of KH2's
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_NONE)
		self:DrawShadow(false)
	else
		self:SetRenderBounds(Vector(-40, -40, -8), Vector(40, 40, 24))
	end
	self:SetCollisionBounds(Vector(-26, -12, 0), Vector(23, 12, 9)) -- (its model's box; not solid: how large its shadow's picture is made, cl_townshadow.lua)
	if KH2Sora and KH2Sora.BoardEnts then KH2Sora.BoardEnts[self] = true end -- (sh_board.lua: who stands beside one)
end

function ENT:OnTakeDamage() end

if SERVER then
	function ENT:Think()
		if not (KH2Sora and KH2Sora.BoardStays and KH2Sora.BoardStays(self)) then return self:Remove() end
		self:NextThink(CurTime() + 0.25)
		return true
	end
else
	function ENT:Draw()
		if KH2Sora and KH2Sora.ArenaCovers and KH2Sora.ArenaCovers() then return end -- (it lies on the map, and the boss's own arena has taken that away)
		if KH2Sora and KH2Sora.BoardDrawParked then KH2Sora.BoardDrawParked(self) end
	end
end
