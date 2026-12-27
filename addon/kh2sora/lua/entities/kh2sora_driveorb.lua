-- KH2 Drive orb (drive task 8; since 2026-12-25 with KH2's own flight and look), and its HP and MP orbs (NetworkVar Sort; mobs T6): a shared scripted entity.
-- Spawned only by sv_drive.lua (KH2Sora.OrbDrop: a kill by a Sora with kh2sora_feature_drive 1, or kh2sora_dbg_orb_drop; KH2Sora.OrbSpawn: sv_prize.lua); anything else that creates one (ent_create) removes it at once.
-- Server: no engine physics. core/orbs.lua Orbs.step is KH2's own step (thrown up, falls, bounces, rests, fades), run 60 times a second whatever the
--   server's tick is; ENT:Sweep is the way through the map. 256 can fly at once: so one trace asks for orbAhead steps, and only near something every step
--   asks for itself. At rest it asks twice a second. Sent is its place and speed at the throw and whenever it touched something (ENT:Tell): between
--   those a client works out the way itself. While it can be taken (Orbs.open), the nearest Sora in KH2's
--   reach gets it (Orbs.taker: one taker): KH2Sora.OrbTake (HP, MP: KH2Sora.PrizeTake) at once, as in KH2; its flight into him is a picture only, worked out by each client.
--   It is removed after that flight, after orbLife (KH2Sora.OrbExpired: "ORB expire"), when the feature goes 0 and at map cleanup.
--   Its place is the orb's lowest point (what lies on the floor; KH2 measures the reach from there too); the entity's own GetPos is that of the last turn.
-- Client: cl_orbs.lua (the look from the player's own build, the flight into him, the sounds, the glow on him). A build without the look: the yellow glow
--   sprite of before, at the same place.
-- NW: Start (server time of the throw, sent once); From (u), Speed (KH2's: cm per 1/30 s, y up), Step (Int: that many steps after Start), Lies (Bool) = the last
--   turn. A turn is told by its step and never by a time: a time is a 32-bit number, after days of running two turns would have the same one. Big (Bool), Sort (Int: Orbs.DRIVE 0, HP 1, MP 2), Taker (Entity) + TookAt (server time), Ends (server time its life is over), Landed (Int: how many landings were heard).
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
	self:NetworkVar("Entity", 0, "Taker")
	self:NetworkVar("Float", 0, "TookAt")
	self:NetworkVar("Float", 1, "Ends")
	self:NetworkVar("Int", 0, "Landed")
	self:NetworkVar("Vector", 0, "From")
	self:NetworkVar("Vector", 1, "Speed")
	self:NetworkVar("Float", 2, "Start")
	self:NetworkVar("Bool", 1, "Lies")
	self:NetworkVar("Int", 1, "Step")
	self:NetworkVar("Int", 2, "Sort")
end
local function sortOf(e) return e.GetSort and e:GetSort() or Orbs.DRIVE end

if CLIENT then
	local mat = Material("sprites/light_glow02_add")
	local COLOUR = { [Orbs.DRIVE] = { 255, 210, 40 }, [Orbs.HP] = { 90, 255, 90 }, [Orbs.MP] = { 90, 150, 255 } } -- ours

	function ENT:Initialize()
		self:SetRenderBounds(Vector(-240, -240, -240), Vector(240, 240, 240)) -- (it is drawn on its way from the last turn, or to him)
		if KH2Sora and KH2Sora.OrbAdd then KH2Sora.OrbAdd(self) end
	end

	function ENT:Think()
		if KH2Sora and KH2Sora.OrbThink then KH2Sora.OrbThink(self) end
	end

	function ENT:Draw()
		if not (KH2Sora and KH2Sora.OrbPlace) or KH2Sora.OrbLook(sortOf(self)) then return end -- KH2's look: cl_orbs.lua draws them all at once
		if KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(self, self.Draw, self) then return end
		local pos, alpha = KH2Sora.OrbPlace(self, CurTime())
		if not pos then return end
		local s = self:GetBig() and 22 or 13 -- u
		local c = COLOUR[sortOf(self)] or COLOUR[Orbs.DRIVE]
		render.SetMaterial(mat)
		render.DrawSprite(pos, s, s, Color(c[1], c[2], c[3], 255 * alpha)) -- ours: only for a build older than KH2's own look
		render.DrawSprite(pos, s * 0.45, s * 0.45, Color(255, 255, 255, 255 * alpha))
	end
	ENT.DrawTranslucent = ENT.Draw
	return
end

local cvDrive = GetConVar("kh2sora_feature_drive")
local cvTools = GetConVar("kh2sora_debug_tools")
local function on(e) -- each sort's own switch (sv_drive.lua OrbOn)
	if e.sort ~= Orbs.DRIVE then return KH2Sora.OrbOn(e.sort) end
	return cvDrive ~= nil and cvDrive:GetBool()
end
local function dbg() return cvTools ~= nil and cvTools:GetBool() end

-- GMod (x, y, z up, u) -> KH (x, y up, z, cm), for core/orbs.lua
local function kh(v)
	return { x = Units.u_to_khcm(v.x), y = Units.u_to_khcm(v.z), z = Units.u_to_khcm(v.y) }
end
local function gm(x, y, z) return Vector(Units.khcm_to_u(x), Units.khcm_to_u(z), Units.khcm_to_u(y)) end

local Actor = include("kh2sora/core/actor.lua")
local function solidFor(e)
	return not (Actor.is(e) or e:GetClass() == "kh2sora_driveorb")
end

function ENT:Initialize()
	if not self.kh2sora_drop then -- spawned by sv_drive.lua only
		self:Remove()
		return
	end
	self:SetModel("models/props_junk/PopCan01a.mdl") -- never drawn; gives the entity bounds
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_NONE)
	self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	self:DrawShadow(false)
	self.sort = sortOf(self)
	local p = kh(self:GetPos())
	p.y = p.y - Orbs.radius(self:GetBig(), self.sort)
	self.orb = Orbs.new(p.x, p.y, p.z, math.random)
	self.orb.sort = self.sort
	self.part, self.steps, self.heard = 0, 0, 0
	self:SetStart(CurTime())
	self.told, self.clear, self.close = 0, 0, 0
	self.first = self:EntIndex() % P("orbAhead") + 1 -- so that the orbs of one kill do not ask in the same tick later on
	self.news = {}
	self:Note()
	self:Tell()
	self:SetEnds(CurTime() + P("orbLife") / 60)
	local e = self
	self.sweep = function(...) return e:Way(...) end
end

function ENT:Where() return gm(self.orb.x, self.orb.y, self.orb.z) end

-- everything a client needs until it touches something again, kept in the very step of the turn (a slow server makes several steps a tick) ..
function ENT:Note()
	local o = self.orb
	self.told = o.turns
	self.news[#self.news + 1] = { from = self:Where(), speed = Vector(o.vx, o.vy, o.vz), step = self.steps, lies = o.state == "rest", landed = self.heard }
end
-- .. and told one a tick: of two in one tick a client would only get the last. (orbLag has room for that)
function ENT:Tell()
	local t = table.remove(self.news, 1)
	if not t then return end
	self:SetPos(t.from)
	self:SetFrom(t.from)
	self:SetSpeed(t.speed)
	self:SetStep(t.step)
	self:SetLies(t.lies)
	self:SetLanded(t.landed)
end

-- moved with what it lay on, or its floor is another one now (sv_town.lua: Twilight Town's other day). It is told with its next step (Think: Note), so that turn has a step of its own
function ENT:Shift(by)
	local o = self.orb
	o.x, o.y, o.z = o.x + Units.u_to_khcm(by.x), o.y + Units.u_to_khcm(by.z), o.z + Units.u_to_khcm(by.y)
end
function ENT:Loose()
	local o = self.orb
	if not o or self.taken then return end
	if o.state == "rest" then o.state = "fall" end
	o.turns = o.turns + 1
	self.clear, self.close = 0, 0 -- (what it knew about its way)
end

-- Sweep, with one trace for several steps where nothing is near: self.clear steps are known to be free, self.close ones ask one by one
function ENT:Way(x, y, z, dx, dy, dz)
	if self.orb.state == "rest" then return self:Sweep(x, y, z, dx, dy, dz) end
	if self.clear > 0 then
		self.clear = self.clear - 1
		return x + dx, y + dy, z + dz, false
	end
	if self.close > 0 then
		self.close = self.close - 1
	else
		local n, from = self.first or P("orbAhead"), gm(x, y, z)
		self.first = nil
		local tr = util.TraceLine({ start = from, endpos = from + gm(Orbs.ahead(self.orb, n)), mask = MASK_SOLID, filter = solidFor })
		if not tr.Hit and not tr.StartSolid then
			self.clear = n - 1
			return x + dx, y + dy, z + dz, false
		end
		self.close = n - 1
	end
	local nx, ny, nz, floor, hit = self:Sweep(x, y, z, dx, dy, dz)
	if hit then self.close = 0 end
	return nx, ny, nz, floor
end

-- the way (dx, dy, dz) from (x, y, z), KH cm: where it ends, whether on a floor, whether it met anything. What it meets is slid along (KH2's own sweep, EXE, does so)
local SKIN = 0.05 -- u, off what it met
function ENT:Sweep(x, y, z, dx, dy, dz)
	local from, way, floor, hit = gm(x, y, z), gm(dx, dy, dz), false, false
	for _ = 1, 2 do
		local tr = util.TraceLine({ start = from, endpos = from + way, mask = MASK_SOLID, filter = solidFor })
		if tr.StartSolid then return x, y, z, true, true end -- inside something (a door that closed over it): it stays
		if not tr.Hit then
			if not hit then return x + dx, y + dy, z + dz, false, false end -- (as it is: through a Vector's 32 bits it would look like a turn)
			from = from + way
			break
		end
		local n = tr.HitNormal
		hit = true
		if n.z > 0.7 then floor = true end
		from = tr.HitPos + n * SKIN
		way = way * (1 - tr.Fraction)
		way = way - n * way:Dot(n)
	end
	return Units.u_to_khcm(from.x), Units.u_to_khcm(from.z), Units.u_to_khcm(from.y), floor, hit
end

local ANTI = 6 -- Forms.ID.anti
local list, pos, asked = {}, {}, nil -- the Soras who could take one, looked up once a tick for all orbs
local function soraList()
	if asked == engine.TickCount() then return list, pos end
	asked, list, pos = engine.TickCount(), {}, {}
	for _, p in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(p) and p:Alive() then
			list[#list + 1] = p
			pos[#pos + 1] = kh(p:GetPos())
			pos[#pos].draw = KH2Sora.OrbDraw and KH2Sora.OrbDraw(p) or 0 -- master task 7: Draw reaches farther
			pos[#pos].nohp = p.GetKS_form and p:GetKS_form() == ANTI or KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0 or nil -- (beaten by a boss, he lies there: no healing, D-BOSS-80)
		end
	end
	return list, pos
end

-- debug (kh2sora_debug_tools 1; fix 1): where the orb came to rest / expired, the nearest living Sora's feet, KH cm, and
-- Orbs.in_reach ("ORB land|expire ent=.. h=<horizontal cm> dy=<cm> reach=0|1")
function ENT:LogLand(tag)
	local o, bp, bd = self.orb and self:Where() or self:GetPos(), nil, math.huge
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
	self.goneAt = CurTime() + P("orbFly") / 60 + 0.25 -- (a client hears of it a little later)
	self:SetTookAt(CurTime())
	self:SetTaker(ply)
	if self.sort ~= Orbs.DRIVE then KH2Sora.PrizeTake(ply, self.sort, self:GetBig()) elseif KH2Sora.OrbTake then KH2Sora.OrbTake(ply, self:GetBig()) end
end

function ENT:Think()
	if self.goneAt then
		if CurTime() >= self.goneAt or not on(self) then return self:Remove() end
		self:NextThink(CurTime())
		return true
	end
	if self.taken or not self.orb then return end
	if not on(self) then
		self:Remove()
		return
	end
	local o = self.orb
	self.part = self.part + engine.TickInterval() * 60 -- KH2 runs 60 GFR a second
	while self.part >= 1 do
		self.part = self.part - 1
		self.steps = self.steps + 1
		local before = o.state
		local what = Orbs.step(o, self.sweep)
		if what == "gone" then
			self.taken = true
			if dbg() then self:LogLand("expire") end
			if KH2Sora.OrbExpired then KH2Sora.OrbExpired(1) end
			self:Remove()
			return
		elseif what == "land" then
			self.heard = self.heard + 1
		end
		if before ~= o.state and o.state == "rest" and dbg() then self:LogLand("land") end
		if o.turns ~= self.told then self:Note() end
	end
	self:Tell()
	if Orbs.open(o) then
		local who, at = soraList()
		local i = Orbs.taker(o, at)
		if i then
			self:Take(who[i])
			self:NextThink(CurTime())
			return true
		end
	end
	-- fix 1: kh2sora_debug_tools 1 -> "ORB floor .." every 30 ticks on the floor (the reach check's inputs)
	if o.state == "rest" and dbg() then
		self.floorN = (self.floorN or 0) + 1
		if self.floorN % 30 == 0 then self:LogLand("floor") end
	end
	self:NextThink(CurTime())
	return true
end
