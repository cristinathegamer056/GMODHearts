-- An Organization XIII boss in the world (plan 2 Task 7). Only sv_boss.lua makes one (kh2sora_boss_spawn); one spawned
-- any other way (ent_create, a dupe) removes itself. The fight itself runs in sv_boss.lua / core/bossrun.lua: this
-- entity's Think hands its tick over (KH2Sora.BossThink: the KH2 frames due, 60 Hz from core/clock.lua, at most
-- BossRun.MAX_FRAMES), and the boss's position and facing come back onto it. Fighters' Keyblade hits reach it through
-- sv_combat.lua (React kind "boss"), not GMod damage: it takes none.
-- Its body: the boss's def.model (core/bosstest.lua: a stock GMod model for the test boss; plan 3: Roxas from the
-- player's build). Plan 3 Task 3: the motion the clients draw is networked here, always (not only with debug): the
-- record core/bossdraw.lua makes, set by sv_boss.lua only when it changes (slot, set, speed, or the clock drifting):
--   BossName (the boss's name: the client reads ITS OWN build's gen/boss_<name>.lua), MSlot, MSet (1 = set 1, else the
--   hooked set: sequence p<slot>_<set>), MStart (server CurTime of the record's frame), MF0 (that frame, GFR), MSpeed,
--   MBlend (plan 4 Task 3: the start's blend, GFR; > 2 draws the _b8 / _b16 fade-in variant).
-- His place and facing go to the clients frame by frame (core/bossclock.lua: PN, PT, PP0 .., PA0 ..), each KH2 frame with its own server
-- time; cl_boss.lua draws him from those, not from the entity's own origin, which the engine shows 0.12 s late (D-BOSS-25). SetPos / SetAngles
-- stay for the server (his box) and for what else asks the engine. The client draws in cl_boss.lua (KH2Sora.BossDraw): his model posed from
-- the actor clock, or a stand-in when this PC has no model.
AddCSLuaFile()
AddCSLuaFile("kh2sora/core/bossfxnet.lua") -- plan 5 Task 4: read by the receiver below
AddCSLuaFile("kh2sora/core/bossclock.lua")
AddCSLuaFile("kh2sora/core/ring.lua")
local KEEP = include("kh2sora/core/bossclock.lua").KEEP
local Ring = include("kh2sora/core/ring.lua")

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Organization XIII boss"
ENT.Spawnable = false
ENT.AdminSpawnable = false

local HULL_MIN, HULL_MAX = Vector(-16, -16, 0), Vector(16, 16, 72) -- u: a player's hull (ours, until plan 3's body size)
ENT.HULL_MIN, ENT.HULL_MAX = HULL_MIN, HULL_MAX -- sv_boss.lua moves this box with his drawn body (plan 3 Task 4)

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "BossName")
	self:NetworkVar("Int", 0, "MSlot")
	self:NetworkVar("Int", 1, "MSet")
	self:NetworkVar("Float", 0, "MStart")
	self:NetworkVar("Float", 1, "MF0")
	self:NetworkVar("Float", 2, "MSpeed")
	-- plan 3 Task 5: his group HP (rule 6) for his fighters' bar (cl_bosshud.lua); sv_boss.lua sets them each tick
	self:NetworkVar("Int", 2, "BossHp")
	self:NetworkVar("Int", 3, "BossHpMax")
	-- plan 4 Task 3: the record's blend (the motion start's KH2 blend in GFR, 0 = a cut): cl_boss.lua draws the fade-in
	-- variant p<slot>_b8 / _b16 (core/bossdraw.lua BossDraw.seq, D-BOSS-17)
	self:NetworkVar("Int", 4, "MBlend")
	-- 1 while his script hides his Keyblades (Sora has them; core/bossdraw.lua, D-BOSS-56)
	self:NetworkVar("Int", 7 + KEEP, "MHide")
	self:NetworkVar("Int", 9 + KEEP, "PStep") -- how often an ordinary enemy's places are sent (core/bossclock.lua); a boss's: 0, every frame
	-- what may be done with him now (core/actor.lua's bits, sv_boss.lua): lock-on, auto target, body, immovable; the predicted move asks them
	self:NetworkVar("Int", 5, "BodyBits")
	-- his places, one per KH2 frame (core/bossclock.lua: sv_boss.lua sendPlace -> cl_boss.lua)
	self:NetworkVar("Int", 6, "PN")
	self:NetworkVar("Float", 3, "PT")
	-- his fight's ring, which way the glass lies in it (deg: from the one who called him to him; cl_arena.lua), and since when he goes slowly (server time,
	-- 0 = he does not: D-BOSS-83). Never NW2: on a Lua entity it gets lost (core/ring.lua; tests/test_sv_boss_axel.lua)
	Ring.vars(self, 4)
	self:NetworkVar("Float", 8, "RingYaw")
	self:NetworkVar("Float", 9, "Slow")
	-- Data Axel plan Task 10: since when his floor burns: the server time of the KH2 frame its disc began in, 0 = it does not (cl_bossfx.lua, also for who comes later)
	self:NetworkVar("Float", 10, "FloorT0")
	-- how much of him is seen: his last fade (core/bossdraw.lua BossDraw.alpha)
	self:NetworkVar("Float", 11, "FadeT")
	self:NetworkVar("Int", 8 + KEEP, "Fade")
	-- the pull of his pillars (core/pull.lua, sh_move.lua): since when (server time, told before it begins; 0 = none), and its middle
	self:NetworkVar("Float", 12, "PullT0")
	self:NetworkVar("Vector", KEEP, "PullPos")
	-- a boss of several bodies (sv_bosskin.lua): 0 = the one who leads, "the boss" for bar, room and song; 1, 2, .. = another of them
	self:NetworkVar("Int", 10 + KEEP, "BodyNo")
	-- the mission's gauge (core/bdxcall/org.lua; Saix), in hundredths; GaugeMax 0 = the fight has none
	self:NetworkVar("Int", 11 + KEEP, "Gauge")
	self:NetworkVar("Int", 12 + KEEP, "GaugeMax")
	for i = 0, KEEP - 1 do
		self:NetworkVar("Vector", i, "PP" .. i)
		self:NetworkVar("Int", 7 + i, "PA" .. i)
	end
end

function ENT:Initialize()
	if SERVER then
		if not self.kh2sora_setup then
			self.kh2sora_done = true
			self:Remove()
			return
		end
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_BBOX)
		self:SetCollisionBounds(HULL_MIN, HULL_MAX)
		-- KH2's bodies push each other apart, they are no walls (sh_move.lua actorPush does it for Sora). This group is solid to
		-- traces and shots but not to a player's movement, so nobody sticks in him, whoever moves that player (the engine does
		-- in water, in noclip or without the KH2 body)
		self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
		self:SetUseType(SIMPLE_USE)
	end
	self.kh2sora_boss = true
	if CLIENT and KH2Sora and KH2Sora.BossAdd then KH2Sora.BossAdd(self) end
end

function ENT:OnTakeDamage() end -- GMod damage does nothing: the fight's own numbers do (sv_boss.lua)

if SERVER then
	function ENT:Think()
		if KH2Sora and KH2Sora.BossThink then KH2Sora.BossThink(self) end
		self:NextThink(CurTime())
		return true
	end
end

if CLIENT then
	function ENT:Draw()
		if KH2Sora and KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(self, self.Draw, self) then return end -- on the glass platform: a little later (cl_arena.lua)
		if KH2Sora and KH2Sora.BossDraw then KH2Sora.BossDraw(self) else self:DrawModel() end
	end
	function ENT:OnRemove()
		if KH2Sora and KH2Sora.BossDrawGone then KH2Sora.BossDrawGone(self) end
	end
	if net and net.Receive then
		-- plan 5 Task 4: his effect and sound events (core/bossfxnet.lua: the message and the records; each with the server
		-- time of its KH2 frame) -> KH2Sora.BossFxEvents(ent, recs). Nothing happens when this client has no such function
		-- or does not have the entity (yet)
		local BossFxNet = include("kh2sora/core/bossfxnet.lua")
		local reader = { UInt = net.ReadUInt, Float = net.ReadFloat, Bool = net.ReadBool }
		local function take(late) return function()
			if not (KH2Sora and KH2Sora.BossFxEvents) then return end
			local idx, recs = BossFxNet.read(reader)
			if KH2Sora.BossFxEarly and KH2Sora.BossFxEarly(idx, recs, late) then return end
			local ent = Entity(idx)
			if IsValid(ent) and (ent:GetClass() == "kh2sora_boss" or ent:GetClass() == "kh2sora_bossally" or ent.kh2sora_mob) then KH2Sora.BossFxEvents(ent, recs, late) end
		end end
		net.Receive("kh2sora_boss_fx", take())
		net.Receive("kh2sora_boss_fxnow", take(true)) -- what ran already when this client asked (KH2Sora.BossFxAsk)
		-- all the boss's events as text (sv_boss.lua sends them with kh2sora_debug_boss 1 only)
		net.Receive("kh2sora_boss_ev", function()
			local n = net.ReadUInt(8)
			for _ = 1, n do
				local l = net.ReadString()
				if KH2Sora and KH2Sora.Log then KH2Sora.Log("%s (client)", l) end
			end
		end)
	end
end
