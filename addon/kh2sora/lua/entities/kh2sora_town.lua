-- One piece of Twilight Town's ground (sv_town.lua makes them). The server and every client build the same solid from their OWN table (sh_town.lua; never
-- sent): the client needs it for its own prediction and for the camera. A client whose table is not the server's builds nothing.
-- MOVETYPE_NONE and no motion: with MOVETYPE_VPHYSICS such an entity crashed under the physgun (PUBLIC, garrysmod-issues 3722), and a client's own physics
-- object falls by itself (5060). Never PhysObj:SetMaterial (props go through, 4101). Never a model: with a brush model every hull falls through (trial 2026-12-24).
-- Not solid for a player who has not this ground (sh_town.lua TownCollide): he stands on the map's plain floor, on both sides.
-- Piece 1 also draws the town: KH2Sora.TownDraw("solid" | "alpha", area), cl_town.lua, in cl_townorder.lua's order. Several areas: each has a piece 1; only the Sandlot's speaks for the player.
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Twilight Town"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.DisableDuplicator = true
ENT.DoNotDuplicate = true
ENT.PhysgunDisabled = true
ENT.RenderGroup = RENDERGROUP_BOTH
ENT.kh2sora_townground = true -- (what TownCollide and the filters look at)

local AGAIN = 0.25 -- s, after a try GMod refused
local EDGE = 10 -- u round the piece's box (as in the trial: a flat floor has no height of its own)

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "Area") -- row of Town.AREAS
	self:NetworkVar("Int", 1, "Piece")
	self:NetworkVar("String", 0, "Key")
	self:NetworkVar("String", 1, "Hash")
	self:NetworkVar("Vector", 0, "Origin") -- where the area's middle is
end

-- Sandbox asks these on both sides (sv_town.lua refuses in every other gamemode)
function ENT:CanTool(_, _, name, tool, button) return KH2Sora.TownTool(name, tool, button) end
function ENT:CanProperty() return false end
function ENT:CanDrive() return false end
function ENT:GravGunPunt() return false end
function ENT:GravGunPickupAllowed() return false end

local function changed() -- (cl_townload.lua: which areas stand here)
	if CLIENT and KH2Sora.TownChanged then KH2Sora.TownChanged() end
end

local told = {}
local function off(why, key, here, server)
	local id = why .. key .. server
	if told[id] then return end
	told[id] = true
	KH2Sora.Log("TOWN off why=%s side=%s key=%s here=%s server=%s", why, SERVER and "sv" or "cl", key, here, server)
end

-- (after every solid too: that makes the box a small one again)
function ENT:SeenFrom()
	if SERVER or self:GetPiece() ~= 1 then return end
	local far = KH2Sora.Town.SEEN -- piece 1 draws the whole town
	self:SetRenderBounds(Vector(-far, -far, -far), Vector(far, far, far))
end

-- one try: false = ask again (the server's hash is not here yet)
function ENT:Build()
	local key = self:GetKey()
	local t, hash = KH2Sora.TownTable(key)
	if not t and hash == "pending" then return false end
	self.tried = true
	self:SeenFrom()
	if not t then return off(hash, key, "-", self:GetHash()) end
	if hash ~= self:GetHash() then return off("differ", key, hash, self:GetHash()) end
	local piece = KH2Sora.TownPieces(key)[self:GetPiece()]
	if not piece then return off("no piece " .. self:GetPiece(), key, hash, self:GetHash()) end
	local t0, list = SysTime(), KH2Sora.Town.triangles(piece.faces)
	-- a piece stands on whole units (other places are rounded on their way to a client); what its area's place has more goes into the solid
	local at, pos, o = piece.at, self:GetPos(), self:GetOrigin()
	local dx, dy, dz = o.x + at[1] - pos.x, o.y + at[2] - pos.y, o.z + at[3] - pos.z
	for i, p in ipairs(list) do list[i] = Vector(p[1] + dx, p[2] + dy, p[3] + dz) end
	local ok = self:PhysicsFromMesh(list, "concrete")
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetCollisionGroup(COLLISION_GROUP_NONE)
	self:EnableCustomCollisions(true)
	local lo, hi = piece.lo, piece.hi
	self:SetCollisionBounds(Vector(lo[1] + dx - EDGE, lo[2] + dy - EDGE, lo[3] + dz - EDGE), Vector(hi[1] + dx + EDGE, hi[2] + dy + EDGE, hi[3] + dz + EDGE))
	self:SeenFrom()
	local phys = self:GetPhysicsObject()
	if ok == false or not IsValid(phys) then -- tried again, less and less often (the server: sv_town.lua restore; a client: retry below)
		self.fails = (self.fails or 0) + 1
		self.again = CurTime() + math.min(AGAIN * 2 ^ (self.fails - 1), 4)
		if CLIENT and self.fails == 2 then KH2Sora.TownSay(self, true) end -- (else he would fall on his own screen again and again)
		return off("no physics", key, hash, self:GetHash())
	end
	phys:EnableMotion(false)
	phys:Sleep()
	self.built, self.again = true, nil
	if CLIENT and (self.fails or 0) > 1 then KH2Sora.TownSay(self, false) end
	self.fails = nil
	changed()
	KH2Sora.MapGround(self) -- (sh_mapask.lua: from here on it is a part of the map for our own traces)
	if CLIENT and KH2Sora.TownExits then KH2Sora.TownExits(true) end -- (cl_townexit.lua)
	if CLIENT and KH2Sora.TownNames then KH2Sora.TownNames(true) end -- (cl_townname.lua)
	KH2Sora.Log("TOWN built side=%s piece=%d faces=%d ms=%.1f", SERVER and "sv" or "cl", self:GetPiece(), #piece.faces, (SysTime() - t0) * 1000)
end

function ENT:Initialize()
	self:DrawShadow(false)
	self:SetCustomCollisionCheck(true)
	if SERVER and self:GetPiece() == 0 then return self:Remove() end -- (ent_create, a save game: only sv_town.lua makes them)
	KH2Sora.TownEnts[self] = true
	if self:GetPiece() > 0 and self:GetKey() ~= "" then self:Build() end
	changed()
end

if SERVER then
	function ENT:UpdateTransmitState() return TRANSMIT_ALWAYS end -- a client without it would fall
	return
end

-- A client loses the physics of all pieces at once now and then (seen live 2026-12-24, in play and after a teleport: the entities stay, no Initialize).
-- He would fall on his own PC, so it is asked every frame and before every movement step (prediction runs before Think), and built again at once: what is round him. The other
-- areas' pieces, some 140 with the whole town, would hold that picture up: a few a frame, or as soon as he comes near
local FEW, ROUND = 4, 512 -- pieces a frame ; u round an area's box (ours)
local frame, left = nil, 0
local function near(e)
	local w, me = KH2Sora.TownWorld, LocalPlayer()
	local a = w and w[e:GetArea()]
	if not a or not IsValid(me) then return true end
	local p, lo, hi = me:GetPos(), a.lo, a.hi
	return p.x > lo[1] - ROUND and p.x < hi[1] + ROUND and p.y > lo[2] - ROUND and p.y < hi[2] + ROUND and p.z > lo[3] - ROUND and p.z < hi[3] + ROUND
end
function ENT:Hold()
	if not self.built or IsValid(self:GetPhysicsObject()) then return end
	if not near(self) then
		if frame ~= FrameNumber() then frame, left = FrameNumber(), FEW end
		if left <= 0 then return end
		left = left - 1
	end
	self.built, self.tried = nil, nil
	self:Build()
	KH2Sora.Log("TOWN lost side=cl piece=%d again=%s", self:GetPiece(), tostring(self.built == true))
end
local function ready(self) return self:GetPiece() > 0 and self:GetKey() ~= "" end
local function retry(self)
	if self.again and CurTime() >= self.again then self.again, self.tried = nil, nil end
	if not self.tried and ready(self) then self:Build() end
end
local held = false
local function hold(on)
	if held == on then return end
	held = on
	if not on then return hook.Remove("SetupMove", "kh2sora_town_hold") end
	hook.Add("SetupMove", "kh2sora_town_hold", function()
		for e in pairs(KH2Sora.TownEnts) do
			if IsValid(e) then if e.built then e:Hold() else retry(e) end end
		end
	end)
end

function ENT:Think()
	KH2Sora.TownEnts[self] = true
	if self.built then self:Hold() else retry(self) end
	if self.built then
		hold(true)
		local phys = self:GetPhysicsObject()
		if IsValid(phys) and phys:GetPos():DistToSqr(self:GetPos()) > 0.01 then phys:SetPos(self:GetPos()) end
	end
	local first = self:GetPiece() == 1
	if first then
		if self:GetArea() == KH2Sora.Town.HOME then KH2Sora.TownEach(true, self.built, self:GetKey(), self:GetHash()) else KH2Sora.TownFollow(self:GetKey(), self:GetHash()) end
	end
	self:SetNextClientThink(CurTime() + (self.tried and not self.built and not first and AGAIN or 0)) -- (a build with another ground has nothing to look after)
	return true
end

-- (a tick later: also a full update calls this, and then the entity is still there)
function ENT:OnRemove()
	timer.Simple(0, function()
		changed()
		local _, key = KH2Sora.TownArea()
		if key then return KH2Sora.TownOnly(key) end -- (another day: the old one's table goes)
		hold(false)
		KH2Sora.TownEach(false)
		if KH2Sora.TownExits then KH2Sora.TownExits(false) end
		if KH2Sora.TownNames then KH2Sora.TownNames(false) end
	end)
end

function ENT:Draw()
	if self:GetPiece() ~= 1 or not KH2Sora.TownDraw then return end
	KH2Sora.TownDraw("solid", self:GetArea())
	if KH2Sora.TownOrder then KH2Sora.TownOrder.solid(self:GetArea()) end
end
function ENT:DrawTranslucent()
	if self:GetPiece() ~= 1 or not KH2Sora.TownDraw then return end
	if KH2Sora.TownOrder then KH2Sora.TownOrder.alpha(self:GetArea()) else KH2Sora.TownDraw("alpha", self:GetArea()) end -- (mostly it is there already: cl_townorder.lua)
end
