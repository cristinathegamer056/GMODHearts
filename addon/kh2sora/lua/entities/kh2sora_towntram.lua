-- The tram of an area of Twilight Town (rules: core/towntram.lua; both sides: sh_towntram.lua; the server makes it: sv_towntram.lua; its picture and sound: cl_towntram.lua).
-- Made as the ground's pieces are (entities/kh2sora_town.lua): the server and every client build the same solid from their OWN table, a client whose table is not the server's none.
-- No client is told where it is: it has the last stretch (T0 .. V1) and the clock. What the engine sends of its place is always the same (sv_towntram.lua home()), each side puts it itself.
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Tram"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.DisableDuplicator = true
ENT.DoNotDuplicate = true
ENT.PhysgunDisabled = true
ENT.kh2sora_townground = true -- (who has not this ground goes through it: sh_town.lua TownCollide, sh_mapask.lua NotTown)
ENT.kh2sora_towntram = true

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "Area") -- row of Town.AREAS
	self:NetworkVar("String", 0, "Key")
	self:NetworkVar("String", 1, "Hash")
	self:NetworkVar("Vector", 0, "Origin") -- where the area's middle is
	for i, n in ipairs({ "T0", "S0", "V0", "V1" }) do self:NetworkVar("Float", i - 1, n) end -- (all four in one tick, so in one message)
end

function ENT:CanTool() return false end
function ENT:CanProperty() return false end
function ENT:CanDrive() return false end
function ENT:GravGunPunt() return false end
function ENT:GravGunPickupAllowed() return false end

-- false = ask again (the server's hash is not here yet, or GMod refused)
function ENT:Build()
	local Tram, Town = KH2Sora.TownTram.Tram, KH2Sora.Town
	local t, hash = KH2Sora.TownTable(self:GetKey())
	if not t and hash == "pending" or self:GetKey() == "" then return false end
	self.tried = true
	if not t or hash ~= self:GetHash() or not Tram.check(t.tram) then return end
	local lo, hi, list = t.tram.lo, t.tram.hi, {}
	for i, p in ipairs(Town.triangles(KH2Sora.TownTram.box(lo, hi))) do list[i] = Vector(p[1], p[2], p[3]) end
	local ok = self:PhysicsFromMesh(list, "metal")
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetCollisionGroup(COLLISION_GROUP_NONE)
	self:EnableCustomCollisions(true)
	self:SetCollisionBounds(Vector(lo[1], lo[2], lo[3]), Vector(hi[1], hi[2], hi[3]))
	local phys = self:GetPhysicsObject()
	if ok == false or not IsValid(phys) then
		self.tried, self.again = nil, CurTime() + 1
		return false
	end
	phys:EnableMotion(false)
	phys:Sleep()
	self.t, self.built = t.tram, true
	KH2Sora.MapGround(self)
	KH2Sora.Log("TOWN tram side=%s key=%s", SERVER and "sv" or "cl", self:GetKey())
end

function ENT:Initialize()
	self:DrawShadow(false)
	self:SetCustomCollisionCheck(true)
	if SERVER and self:GetArea() == 0 then return self:Remove() end -- (ent_create, a save game: only sv_towntram.lua makes it)
	KH2Sora.TownTram.add(self)
	self:Build()
end

if SERVER then
	function ENT:UpdateTransmitState() return TRANSMIT_ALWAYS end
	return
end

function ENT:Think()
	KH2Sora.TownTram.add(self)
	if self.built and not IsValid(self:GetPhysicsObject()) then self.built, self.tried, self.at = nil, nil, nil end -- (a client loses its solids now and then: kh2sora_town.lua Hold)
	if not self.tried and CurTime() >= (self.again or 0) then self:Build() end
	if self.built and KH2Sora.TownTramThink then KH2Sora.TownTramThink(self) end
	self:SetNextClientThink(CurTime())
	return true
end
function ENT:OnRemove() if KH2Sora.TownTramQuiet then KH2Sora.TownTramQuiet(self) end end
function ENT:Draw() end -- (cl_townobj.lua draws it with the area's other moving things)
