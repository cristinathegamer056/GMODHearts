-- iframehit: a Keyblade hit on a Sora who cannot be hit (roll / Aerial Recovery i-frames), under small GMod stubs (no game):
-- sv_hurt.lua's EntityTakeDamage hook and sv_combat.lua's FinishMove sweep. KH2 (EXE,
-- EXE): the attacker still connects (combo bit, hit SE, Drive gauge), the victim gets no damage, no reaction and no hit spark.
local check = require("lib.check")
local Pack = require("kh2sora.core.loco_pack")
local ref = require("fixtures.combat_ref")
-- a SYNTHETIC blade: one window per base swing (GFR 10..20, the swing's own atkp row) on a still blade at chest height
local blade = {}
for name, w in pairs({ a300 = { 126, 1 }, a301 = { 127, 1 }, a302 = { 128, 1 }, a304 = { 129, 2 }, a330 = { 131, 1 }, a331 = { 132, 1 },
	a332 = { 133, 2 } }) do
	local seg = {}
	for f = 0, 60 do seg[f] = { 0, 100, 0, 0, 100, 100 } end
	blade[name] = { win = { { 10, 20, w[1], w[2], 0 } }, seg = seg }
end

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return V(a.x * b, a.y * b, a.z * b)
end
function VM:LengthSqr() return self.x * self.x + self.y * self.y + self.z * self.z end
function VM:Length() return math.sqrt(self:LengthSqr()) end
function VM:IsZero() return self:LengthSqr() == 0 end
function VM:Normalize() local l = self:Length(); self.x, self.y, self.z = self.x / l, self.y / l, self.z / l end

local hooks, logs, near = {}, {}, {}
local cv = {}
local tick = 1
local SKILL = { 0.5, 1, 1.5 } -- sk_dmg_take_scale1..3
local function reset()
	for k in pairs(cv) do cv[k] = nil end
	cv.kh2sora_feature_hurt, cv.kh2sora_feature_guard, cv.kh2sora_feature_combat = 1, 1, 1
	cv.kh2sora_feature_aircombo, cv.kh2sora_hp_scale, cv.kh2sora_debug_combat, cv.kh2sora_feature_support = 1, 5, 1, 1
	cv.skill = 2
	logs, near, tick = {}, {}, tick + 100
end
local function convar(n)
	return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetFloat = function() return cv[n] or 0 end,
		GetInt = function() return cv[n] or 0 end, GetString = function() return tostring(cv[n] or "") end }
end
_G.SERVER, _G.CLIENT = true, false
_G.Vector = V
_G.FCVAR_NONE, _G.DMG_CLUB, _G.MOVETYPE_VPHYSICS = 0, 128, 6
_G.GetConVar, _G.CreateConVar = convar, function(n) return convar(n) end
_G.cvars = { AddChangeCallback = function() end }
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false and e.valid ~= false end
_G.engine = { TickCount = function() return tick end, TickInterval = function() return 1 / 60 end }
_G.CurTime = function() return tick / 60 end -- master2 work's FinishMove reads it
_G.ents = { FindInSphere = function() return near end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.DamageInfo = function()
	local d = { f = V(), p = V(), t = 0, n = 0 }
	for _, k in ipairs({ { "Attacker", "a" }, { "Inflictor", "i" }, { "DamageType", "t" }, { "Damage", "n" }, { "DamageForce", "f" },
		{ "DamagePosition", "p" } }) do
		d["Get" .. k[1]] = function(s) return s[k[2]] end
		d["Set" .. k[1]] = function(s, v) s[k[2]] = v; if k[1] == "Damage" then s.set = true end end
	end
	return d
end
_G.KH2Sora = {
	IsSora = function(e) return e.sora == true end,
	IsDead = function(e) return e.hp ~= nil and e.hp <= 0 end,
	IsFriendly = function() return false end,
	DuelCanHit = function(_, e) return e.duel == true end,
	DuelHitBegin = function() end, DuelHitEnd = function() end,
	ReactStart = function() return "push" end,
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	CombatGen = ref,
	AbilSet = function() return {} end, AbilBOn = function() return false end, AbilCOn = function() return false end,
}
_G.KH2Sora.GenLoad = { read = function(_, rel) return rel == "kh2sora/gen/blade.lua" and blade or nil end }
reset()
assert(pcall(dofile, "addon/kh2sora/lua/kh2sora/sv_hurt.lua"))
local okc, errc = pcall(dofile, "addon/kh2sora/lua/kh2sora/sv_combat.lua")
assert(okc, errc)
local take = hooks["EntityTakeDamage/kh2sora_hurt"]
local finish = hooks["FinishMove/kh2sora_combat"]

local uid = 0
local function ent(t)
	uid = uid + 1
	t.valid, t.id, t.took = true, uid, {}
	t.pos = t.pos or V(30, 0, 0)
	t.GetClass = function(s) return s.class or (s.player and "player" or "npc_citizen") end
	t.EntIndex = function(s) return s.id end
	t.UserID = function(s) return s.id end
	t.GetOwner, t.GetParent, t.GetPhysicsObject = function() end, function() end, function() end
	t.IsWorld = function() return false end
	t.IsPlayer = function(s) return s.player == true end
	t.IsNPC = function(s) return s.npc == true end
	t.IsNextBot = function() return false end
	t.IsWeapon = function() return false end
	t.GetMoveType = function() return 3 end
	t.SetLagCompensated = function() end
	t.Alive = function(s) return (s.hp or 1) > 0 end
	t.Health = function(s) return s.hp end
	t.GetMaxHealth = function(s) return s.max or 100 end
	t.GetPos = function(s) return s.pos end
	t.GetVelocity = function() return V() end
	t.WorldSpaceCenter = function(s) return s.pos + V(0, 0, 36) end
	t.WorldSpaceAABB = function(s) return s.pos + V(-200, -200, -200), s.pos + V(200, 200, 200) end
	t.SetSchedule = function() end
	t.TakeDamageInfo = function(s, d)
		if take(s, d) then return end
		if s.player then
			if IsValid(d.a) and d.a:IsNPC() and bit.band(d.t, 0x40024021) == 0 then d.n = d.n * SKILL[cv.skill] end
			if s.god then return end
			local ar = s.armor or 0
			if ar > 0 then -- GM:HandlePlayerArmorReduction
				local new = d.n * 0.2
				local use = d.n - new
				if use > ar then use, new = ar, d.n - ar end
				s.armor, d.n = ar - use, new
			end
		end
		local n = math.floor(d.n)
		s.acc = (s.acc or 0) + d.n - n
		if s.acc >= 1 then s.acc, n = s.acc - 1, n + 1 end
		s.took[#s.took + 1] = n
		s.hp = (s.hp or 100) - n
	end
	return t
end
local function sora(mode, t)
	local s = ent(t or {})
	s.sora, s.player, s.mode, s.hseq, s.hdone, s.hp = true, true, mode or "idle", 0, 0, s.hp or 100
	s.swing, s.gfr, s.inv = 1, s.gfr or 0, 0
	s.GetMode = function(e) return Pack.mode_id(e.mode) end
	s.GetModeGFR = function(e) return e.gfr end
	s.GetYaw = function() return 0 end
	s.GetKS_guard_inv = function(e) return e.inv end
	s.GetKS_block_done = function(e) return e.bdone or 0 end
	s.GetBlockSeq = function(e) return e.bseq or 0 end
	s.SetBlockSeq = function(e, v) e.bseq = v end
	s.SetBlockDir = function() end
	s.GetKS_iframes = function(e) return e.iframes or 0 end
	s.GetHitSeq, s.SetHitSeq = function(e) return e.hseq end, function(e, v) e.hseq = v end
	s.GetHitDone = function(e) return e.hdone end
	s.GetHitReact, s.SetHitReact = function(e) return e.hreact end, function(e, v) e.hreact = v end
	s.SetHitKs1, s.SetHitKs2, s.SetHitDir = function() end, function() end, function() end
	s.GetKS_swing = function(e) return e.swing end
	s.SetKS_connected = function() end
	s.GetActiveWeapon = function(e) return e.wep or { GetClass = function() return "weapon_kh2_keyblade" end } end
	s.GetWeapon = function() return nil end
	s.LagCompensation = function() end
	return s
end
local CLUB, BULLET, FALL = 128, 2, 32
local function hit(s, amount, dtype, att)
	local d = DamageInfo()
	d:SetAttacker(att); d:SetInflictor(att); d:SetDamageType(dtype or CLUB); d:SetDamage(amount); d.set = nil
	s:TakeDamageInfo(d)
	return d
end
local function lines(pat)
	local n, last = 0, nil
	for _, l in ipairs(logs) do if l:find(pat) then n, last = n + 1, l end end
	return n, last
end
local function zombie() return ent({ npc = true, pos = V(60, 0, 0) }) end

-- one whole swing `atk` from GFR 0: the first hit on `target`
local function swing(ply, atk, d74, target, form)
	near, logs = { target }, {}
	ply.swing = ply.swing + 1
	ply.mode = "attack"
	KH2Sora.CombatStep(ply, { atk = nil, swing = ply.swing - 1, gfr = 0 },
		{ atk = atk, swing = ply.swing, gfr = 60, d74 = d74, d75 = 0, yaw = 0, pos = V(0, 0, 0), form = form or 0 })
	finish(ply)
	return select(2, lines("^HIT swing"))
end
local function dmgOf(line) return line and line:match("gmod=([%d%.]+)") end

local function count(s)
	local n = { react = 0, drive = 0, con = 0, snd = {} }
	KH2Sora.ReactStart = function() n.react = n.react + 1; return "push" end
	KH2Sora.DriveHit = function() n.drive = n.drive + 1 end
	KH2Sora.SoundSrv = { hit = function(...) n.snd[#n.snd + 1] = { ... } end }
	s.SetKS_connected = function() n.con = n.con + 1 end
	return n
end
check.run("refused_by_iframes", function()
	reset()
	local s = sora("idle")
	local v = sora("roll", { hp = 100, duel = true, iframes = 2 })
	local n = count(s)
	local l = swing(s, "a300", 1, v)
	check.eq(v.hp, 100, "no damage"); check.eq(n.react, 0, "no reaction queued"); check.eq(v.hseq, 0)
	check.eq(n.con, 1, "the attacker's combo goes on"); check.eq(n.drive, 1, "and his gauge")
	check.eq(#n.snd, 1, "the hit SE"); check.eq(n.snd[1][7], true, "without the spark")
	check.eq(l:find("react=refused", 1, true) ~= nil, true, l)
end)
check.run("server_message", function() -- sv_sound.lua: kind 4 for a refused hit, and only when the sound feature is on
	local sent
	_G.util = { AddNetworkString = function() end }
	_G.isvector = function(v) return type(v) == "table" end
	_G.RecipientFilter = function() return { AddPAS = function() end } end
	_G.net = { Start = function() sent = {} end, WriteUInt = function(v) sent[#sent + 1] = v end, WriteEntity = function() end,
		WriteVector = function(v) sent.pos = v end, Send = function() end }
	KH2Sora.SoundSrv = nil
	dofile("addon/kh2sora/lua/kh2sora/sv_sound.lua")
	local S = KH2Sora.SoundSrv
	local me = sora("idle")
	local function go(snd, fx, refused)
		reset()
		cv.kh2sora_feature_sound, cv.kh2sora_feature_fx, sent = snd, fx, nil
		S.hit(V(1, 0, 0), { sound = 500004 }, true, me, 911, V(2, 0, 0), refused)
		return sent and sent[1], sent and sent[2], sent and sent.pos.x
	end
	local k, n = go(1, 1, true)
	check.eq(k, 4); check.eq(n, 4)
	check.eq(go(0, 1, true), nil, "fx only: nothing to send, no spark")
	k = go(1, 0, true); check.eq(k, 4)
	k, n = go(1, 1, nil); check.eq(k, 1); check.eq(n, 4)
	k = go(0, 1, nil); check.eq(k, 1)
end)
check.run("normal_hit_as_before", function()
	reset()
	local s = sora("idle")
	for _, v in ipairs({ sora("idle", { hp = 100, duel = true }), zombie() }) do
		local n = count(s)
		local l = swing(s, "a300", 1, v)
		check.eq(#v.took > 0, true); check.eq(n.react, 1); check.eq(n.con, 1); check.eq(n.drive, 1)
		check.eq(n.snd[1][7], nil); check.eq(l:find("react=push", 1, true) ~= nil, true, l)
	end
end)
check.run("guard_block_as_before", function()
	reset()
	local s = sora("idle")
	local v = sora("guard", { hp = 100, gfr = 10, duel = true })
	v.GetYaw = function() return 180 end
	local n = count(s)
	local l = swing(s, "a300", 1, v)
	check.eq(l:find("blocked=", 1, true) ~= nil, true, l); check.eq(n.con, 0); check.eq(n.react, 0); check.eq(#n.snd, 0)
end)
check.run("guard_80_frames", function() -- +0xD70 after a block (kind invuln): KH2's same invulnerable test (EXE)
	for _, g in ipairs({ 1, 0 }) do -- the Guard feature on / off with frames left
		reset()
		cv.kh2sora_feature_guard = g
		local s = sora("idle")
		local v = sora("idle", { hp = 100, duel = true }); v.inv = 40
		local n = count(s)
		local l = swing(s, "a300", 1, v)
		check.eq(v.hp, 100); check.eq(v.hseq, 0); check.eq(n.react, 0)
		check.eq(n.con, 1, "the combo goes on"); check.eq(n.drive, 1); check.eq(#n.snd, 1); check.eq(n.snd[1][7], true)
		check.eq(l:find("react=refused", 1, true) ~= nil, true, l)
	end
end)
check.run("gun_into_iframes", function() -- no combo bracket: nothing to mark, no error
	reset()
	local v = sora("roll", { hp = 100, iframes = 2 })
	hit(v, 10, BULLET, zombie())
	check.eq(v.hp, 100); check.eq(v.hseq, 0)
end)
check.run("hurt_off", function() -- kh2sora_feature_hurt 0: GMod damage as it is, nothing refused
	reset()
	cv.kh2sora_feature_hurt = 0
	local s = sora("idle")
	local v = sora("roll", { hp = 100, duel = true, iframes = 2 })
	local n = count(s)
	swing(s, "a300", 1, v)
	check.eq(#v.took, 1); check.eq(n.react, 1)
end)
