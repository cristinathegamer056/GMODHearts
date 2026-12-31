-- support_a task 4: the support abilities' glue under small GMod stubs (no game): sv_hurt.lua's EntityTakeDamage and
-- HandlePlayerArmorReduction hooks (Damage Control, Second Chance, Once More), run in the engine's order for a player (server.dll
-- read by the review, 2026-12-15): EntityTakeDamage, `skill` scale (an NPC's hits only, and not crush / fall / drown / poison / sniper), god mode, HandlePlayerArmorReduction, then the health: a whole
-- number at once, the fractions add up and take 1 more when they reach 1; and sv_combat.lua's FinishMove sweep (Combo Boost / Air Combo Boost, Defender).
local check = require("lib.check")
local Abil = require("kh2sora.core.abil")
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

-- abilities_b task 6: Explosion / Vicinity Break: body windows (gen/bodyvol.lua) and the Keyblade's own rows (DATA)
local BV = require("fixtures.bodyvol_ref")
for id, row in pairs(BV.atkp) do ref.atkp[id] = ref.atkp[id] or row end
for _, n in ipairs({ "a315", "a319" }) do
	local seg = {}
	for f = 0, 90 do seg[f] = { 0, 100, 0, 0, 100, 100 } end
	blade[n] = { win = require("fixtures.blade_ref")[n].win, seg = seg }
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
_G.SysTime = os.clock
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
	-- sh_abil.lua's reader: the set of THIS player, gated by the feature
	AbilSet = function(p)
		local set = {}
		for k, v in pairs(p.abil or {}) do set[k] = v end
		return Abil.gate_support(set, (cv.kh2sora_feature_support or 0) ~= 0)
	end,
}
_G.KH2Sora.GenLoad = { read = function(_, rel) return rel == "kh2sora/gen/blade.lua" and blade or rel == "kh2sora/gen/bodyvol.lua" and BV.gen or nil end }
reset()
assert(pcall(dofile, "addon/kh2sora/lua/kh2sora/sv_hurt.lua"))
local okc, errc = pcall(dofile, "addon/kh2sora/lua/kh2sora/sv_combat.lua")
assert(okc, errc)
local take = hooks["EntityTakeDamage/kh2sora_hurt"]
local armorHook = hooks["HandlePlayerArmorReduction/kh2sora_support"]
assert(armorHook, "no armor hook")
local cmd = hooks["SetupMove/kh2sora_support"]
assert(cmd, "no command hook")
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
			armorHook(s, d)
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
	s.IsBot = function() return false end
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

-- ---------------------------------------------------------------- the victim side (sv_hurt.lua)
check.run("D-BOSS-80: the last question before his health goes is asked after Second Chance, with the abilities off too; his own death asks nobody", function()
	for _, on in ipairs({ 1, 0 }) do
		reset()
		cv.kh2sora_feature_support = on
		local s, z, asked = sora("idle", { hp = 30, abil = { secondchance = 1 } }), zombie(), {}
		KH2Sora.DownTake = function(p, d) asked[#asked + 1] = d:GetDamage(); return p == s and true or nil end
		local d = DamageInfo(); d:SetAttacker(z); d:SetInflictor(z); d:SetDamageType(CLUB); d:SetDamage(50)
		hooks["EntityTakeDamage/kh2sora_hurt"](s, d)
		check.eq(armorHook(s, d), true, "the armour was asked in there"); check.eq(#asked, 1)
		check.eq(asked[1], on == 1 and 29 or 50, "what Second Chance has left of it")
		s.kh2sora_dying = true
		check.eq(hooks["EntityTakeDamage/kh2sora_hurt"](s, d), nil); check.eq(armorHook(s, d), nil); check.eq(#asked, 1)
		KH2Sora.DownTake = nil
	end
end)

check.run("hook_dmgctl", function()
	reset()
	local s = sora("idle", { hp = 25, abil = { damagecontrol = 1 } })
	hit(s, 10, CLUB, zombie())
	check.eq(s.hp, 20, "half at 25 of 100")
	check.eq(select(2, lines("^SUPPORT")), "SUPPORT dmgctl ply=" .. s.id .. " hp=25 max=100 in=10 out=5")
	s = sora("idle", { hp = 26, abil = { damagecontrol = 1 } })
	logs = {}
	hit(s, 10.5, CLUB, zombie())
	check.eq(s.hp, 16, "full above"); check.eq(lines("^SUPPORT"), 0); check.eq(s.acc, 0, "a whole number handed over")
	hit(s, 0.5, CLUB, zombie())
	check.eq(s.hp, 15, "the fractions add up, as the engine's do")
	s = sora("idle", { hp = 10, max = 30, abil = { damagecontrol = 1 } })
	hit(s, 4, CLUB, zombie())
	check.eq(s.hp, 6, "his own maximum (30): 10 is over a quarter")
	hit(s, 4, CLUB, zombie())
	check.eq(s.hp, 4, "6 is not")
end)
check.run("hook_second_chance", function()
	reset()
	local s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
	hit(s, 50, CLUB, zombie())
	check.eq(s.hp, 1, "1 HP left")
	check.eq(select(2, lines("^SUPPORT")), "SUPPORT survive ply=" .. s.id .. " what=second hp=5 dmg=4")
	hit(s, 1, CLUB, zombie())
	check.eq(s.hp, 0, "at 1 HP he dies")
	s = sora("idle", { hp = 3, abil = { secondchance = 1 } })
	hit(s, 40, FALL, nil)
	check.eq(s.hp, 1, "a hit with no source too")
	s = sora("idle", { hp = 20, abil = { secondchance = 1 } })
	logs = {}
	hit(s, 19.9, CLUB, zombie())
	check.eq(s.hp, 1, "19.9: 19 and 0.9 kept: not deadly"); check.eq(lines("^SUPPORT"), 0)
end)
-- Data Axel plan Task 10, fix round 1: sv_boss.lua BossOneHp = the health the burning floor leaves (KH2's 1 HP x kh2sora_hp_scale); only its fighters have one
check.run("a fight with a burning floor: at KH2's 1 HP its smallest hit beats him, whatever he wears; Once More in a combo does not let it; above it, and everybody else, as ever", function()
	local Floor, Damage = require("kh2sora.core.bossfloor"), require("kh2sora.core.damage")
	for _, scale in ipairs({ 0.5, 1, 1.5, 2, 3, 5 }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			reset(); cv.kh2sora_hp_scale = scale
			local one, small = Floor.take(1000, 10000, scale, 0), Damage.to_gmod(1, scale)
			local inside = {}
			KH2Sora.BossOneHp = function(p) return inside[p] and one or nil end
			for i = 1, n do
				local w = ("scale %g, fighter %d of %d"):format(scale, i, n)
				for _, abil in ipairs({ {}, { secondchance = 1 }, { damagecontrol = 1 }, { damagecontrol = 2, secondchance = 1, oncemore = 1 }, { oncemore = 1 } }) do
					local s = sora("idle", { hp = one, max = 120 * scale, abil = abil }); inside[s] = true
					hit(s, small, CLUB, zombie()); check.eq(s.hp <= 0, true, w .. ": " .. s.hp .. " left")
				end
				local s = sora("flinch", { hp = one, max = 120 * scale, abil = { oncemore = 1, damagecontrol = 1 } }); inside[s] = true
				hit(s, 10 * small, CLUB, zombie()); check.eq(s.hp, one, w .. ": Once More, in a combo")
				for _, isIn in ipairs({ true, false }) do -- above it
					s = sora("idle", { hp = 20 * one, max = 80 * one, abil = { secondchance = 1 } }); inside[s] = isIn
					hit(s, 50 * one, CLUB, zombie()); check.eq(s.hp, 1, w .. ": Second Chance")
					s = sora("idle", { hp = 20 * one, max = 80 * one, abil = { damagecontrol = 1 } }); inside[s] = isIn
					hit(s, 10 * one, CLUB, zombie()); check.eq(s.hp, 15 * one, w .. ": Damage Control")
					s = sora("flinch", { hp = 20 * one, max = 80 * one, abil = { oncemore = 1 } }); inside[s] = isIn
					hit(s, 50 * one, CLUB, zombie()); check.eq(s.hp, 1, w .. ": Once More")
				end
				if one > 1 then -- no fighter of such a fight (a Roxas fight, no fight at all): today's rule
					s = sora("idle", { hp = one, max = 120 * scale, abil = { secondchance = 1 } }); hit(s, small, CLUB, zombie()); check.eq(s.hp, 1, w .. ": not in it")
				end
			end
			KH2Sora.BossOneHp = nil
		end
	end
end)
check.run("hook_once_more_mode", function()
	reset()
	local s = sora("flinch", { hp = 1, abil = { oncemore = 1 } })
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp, 1, "still reeling: lives"); check.eq(select(2, lines("^SUPPORT")), "SUPPORT survive ply=" .. s.id .. " what=once hp=1 dmg=0")
	s = sora("idle", { hp = 1, abil = { oncemore = 1 } })
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp <= 0, true, "his own reaction (queued by this very hit) does not count")
end)
check.run("hook_once_more_same_tick", function()
	reset()
	local s = sora("idle", { hp = 10, abil = { oncemore = 1 } })
	hit(s, 9, CLUB, zombie()); hit(s, 9, CLUB, zombie())
	check.eq(s.hp, 1, "the first hit's flinch waits for the move step: the second counts as in a combo")
	s = sora("idle", { hp = 4, abil = { oncemore = 1 } })
	hit(s, 3, BULLET, zombie()); hit(s, 3, BULLET, zombie())
	check.eq(s.hp <= 0, true, "a light bullet only pushes (no damage motion)")
	s = sora("idle", { hp = 10, abil = { oncemore = 1 } })
	hit(s, 8, CLUB, zombie()); hit(s, 1, BULLET, zombie()); hit(s, 9, CLUB, zombie())
	check.eq(s.hp, 1, "a bullet between them does not clear the waiting flinch")
	s = sora("idle", { hp = 10, abil = { oncemore = 1 } })
	hit(s, 9, CLUB, zombie()); s.hdone = s.hseq
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp <= 0, true, "taken by the move step, and he is idle again")
end)
check.run("hook_blocked_stays_blocked", function()
	reset()
	local s = sora("guard", { hp = 1, gfr = 10, abil = { secondchance = 1, oncemore = 1, damagecontrol = 2 } })
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp, 1, "blocked"); check.eq(#s.took, 0, "no damage at all"); check.eq(lines("^SUPPORT"), 0)
	s = sora("roll", { hp = 1, abil = { secondchance = 1, oncemore = 1 } })
	s.iframes = 5
	hit(s, 9, CLUB, zombie())
	check.eq(#s.took, 0, "roll"); check.eq(lines("^SUPPORT"), 0)
end)
check.run("hook_feature_off", function()
	reset()
	cv.kh2sora_feature_support = 0
	local s = sora("flinch", { hp = 5, abil = { secondchance = 1, oncemore = 1, damagecontrol = 2 } })
	local d = hit(s, 9, CLUB, zombie())
	check.eq(s.hp, -4, "dies"); check.eq(d.set, nil, "damage not touched"); check.eq(lines("^SUPPORT"), 0)
end)
check.run("hook_toggle_between_hits", function()
	reset()
	local s = sora("flinch", { hp = 1, abil = { oncemore = 1 } })
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp, 1)
	s.abil.oncemore = 0
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp <= 0, true, "no state left over")
end)
check.run("hook_other_players", function() -- a set belongs to its player; nobody but a Sora is touched
	reset()
	local a, b = sora("idle", { hp = 5, abil = { secondchance = 1 } }), sora("idle", { hp = 5, abil = {} })
	local z = zombie()
	z.hp, z.abil = 5, { secondchance = 1 }
	hit(a, 9, CLUB, z); hit(b, 9, CLUB, z); hit(z, 9, CLUB, a)
	check.eq(a.hp, 1); check.eq(b.hp <= 0, true); check.eq(z.hp <= 0, true)
end)

-- ---------------------------------------------------------------- review fixes (C1, I1, I4) and the user's two rules
local function world() local w = ent({}); w.IsWorld = function() return true end; return w end
local function trigger() return ent({ class = "trigger_hurt" }) end
check.run("hook_skill_scale", function() -- the rules read the damage that really comes
	reset()
	for sk, left in pairs({ 1, 1, 1 }) do
		cv.skill = sk
		local s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
		hit(s, 50, CLUB, zombie())
		check.eq(s.hp, left, "skill " .. sk .. ": 1 HP left")
	end
	cv.skill = 1
	local s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
	hit(s, 8, CLUB, zombie())
	check.eq(s.hp, 1, "8 comes as 4"); check.eq(select(2, lines("what=second")):find("dmg=4", 1, true) ~= nil, true)
	logs = {}
	s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp, 1); check.eq(lines("^SUPPORT"), 0, "4.5 is not deadly at 5")
	cv.skill = 3
	s = sora("idle", { hp = 25, abil = { damagecontrol = 1 } })
	hit(s, 10, CLUB, zombie())
	check.eq(s.hp, 17, "15 -> 8")
end)
check.run("hook_fractions", function()
	reset()
	local s = sora("idle", { hp = 2, abil = { secondchance = 1 } })
	for _ = 1, 3 do hit(s, 0.75, CLUB, zombie()) end
	check.eq(s.hp, 0, "0.75 x 3 = 2 whole ones, as in the engine: 2 HP, then 1 HP, where Second Chance does not help")
	s = sora("idle", { hp = 1, abil = { secondchance = 1 } })
	s.acc = 0.9 -- left over in the engine from before the ability
	hit(s, 0.5, CLUB, zombie())
	check.eq(s.hp, 1, "under 1 at 1 HP: nothing is handed over yet")
	hit(s, 0.5, CLUB, zombie())
	check.eq(s.hp, 0, "two halves are 1: he dies, small damage does not make him unkillable")
	s = sora("flinch", { hp = 9, abil = { oncemore = 1 } })
	s.acc = 0.9
	hit(s, 20.5, CLUB, zombie())
	check.eq(s.hp, 1, "no fraction may take the last one")
	s = sora("idle", { hp = 5, armor = 50, abil = { secondchance = 1 } })
	s.acc = 0.9
	hit(s, 50, CLUB, zombie())
	check.eq(s.hp >= 1, true, "armor works on what is left of the hit")
end)
check.run("hook_refused_hit_leaves_nothing", function()
	reset()
	local s = sora("flinch", { hp = 1, god = true, abil = { oncemore = 1 } })
	local z = zombie()
	hit(s, 9, CLUB, z)
	check.eq(s.hp, 1, "god mode")
	s.god, s.mode, s.hdone, tick = nil, "idle", s.hseq, tick + 1
	hit(s, 9, CLUB, z)
	check.eq(s.hp <= 0, true, "the refused hit's `in a combo` is not used for the next hit")
	s = sora("flinch", { hp = 1, god = true, abil = { oncemore = 1 } })
	hit(s, 9, CLUB, z)
	s.god, s.mode, s.hdone, tick = nil, "idle", s.hseq, tick + 1
	local d = DamageInfo() -- another addon's EntityTakeDamage hook answered before ours: only the armor hook runs
	d:SetAttacker(z); d:SetInflictor(z); d:SetDamageType(CLUB); d:SetDamage(9); d.set = nil
	armorHook(s, d)
	check.eq(d.n, 9, "nor in a hit that skipped our first hook")
	s.mode = "flinch"
	armorHook(s, d)
	check.eq(d.n, 0, "his state is read then")
end)
check.run("hook_state_of_its_own_hit", function() -- the first hit's own flinch never counts for that hit
	reset()
	local z, real = zombie(), armorHook
	local s = sora("idle", { hp = 5, abil = { oncemore = 1 } })
	armorHook = function(p, d) d:SetInflictor(ent({ class = "other" })); real(p, d) end -- another addon swaps the inflictor
	hit(s, 9, CLUB, z)
	check.eq(s.hp <= 0, true, "swapped inflictor, first hit: he dies")
	s = sora("flinch", { hp = 5, abil = { oncemore = 1 } })
	hit(s, 9, CLUB, z)
	check.eq(s.hp, 1, "swapped inflictor, he was reeling: Once More")
	local inner -- damage inside the damage call, after our first hook
	armorHook = function(p, d)
		if not inner then inner = true; hit(p, 1, CLUB, zombie()) end
		real(p, d)
	end
	s = sora("idle", { hp = 10, abil = { oncemore = 1 } })
	hit(s, 20, CLUB, z)
	check.eq(s.hp <= 0, true, "a hit inside it does not make the outer one a second hit")
	armorHook = real
end)
check.run("hook_heal_between_hits", function()
	reset()
	local z = zombie()
	local s = sora("idle", { hp = 1, armor = 50, abil = { secondchance = 1 } })
	hit(s, 4, CLUB, z)
	check.eq(s.hp, 1, "armor took it (0.8 left)")
	s.hp, s.armor = 50, 0
	hit(s, 60, CLUB, z)
	check.eq(s.hp, 1, "healed to 50 in between: Second Chance")
end)
check.run("hook_one_blast_one_hit", function()
	reset()
	local a, b, n = zombie(), zombie(), 0
	local s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
	for _ = 1, 3 do hit(s, 3, BULLET, a) end
	check.eq(s.hp, 1, "5 HP, pellets of 3 (split by the engine): one blast")
	s = sora("idle", { hp = 10, abil = { secondchance = 1 } })
	hit(s, 9, BULLET, a); hit(s, 5, BULLET, a)
	check.eq(s.hp, 1, "he had more than 1 HP before the blast")
	hit(s, 5, BULLET, b)
	check.eq(s.hp <= 0, true, "another shooter in the same tick kills")
	s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
	hit(s, 9, BULLET, a); hit(s, 9, BULLET, b)
	check.eq(s.hp <= 0, true, "the second shooter's first pellet: he had 1 HP")
	s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
	hit(s, 9, BULLET, a); tick = tick + 1; hit(s, 9, BULLET, a)
	check.eq(s.hp <= 0, true, "a later tick is a new hit")
	s = sora("idle", { hp = 1, abil = { secondchance = 1 } })
	hit(s, 3, BULLET, a); hit(s, 3, BULLET, a)
	check.eq(s.hp <= 0, true, "1 HP before the blast")
	s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
	for i = 1, 2 do
		local d = DamageInfo()
		d:SetAttacker(a); d:SetInflictor(ent({ class = "npc_grenade_frag" })); d:SetDamageType(64); d:SetDamage(30)
		s:TakeDamageInfo(d); n = i
	end
	check.eq(s.hp <= 0, true, "two grenades of one thrower are two hits")
	s = sora("idle", { hp = 5, abil = { secondchance = 1 } })
	for _ = 1, 2 do hit(s, 3, FALL, world()) end
	check.eq(s.hp <= 0 or s.hp == 1, true)
	s = sora("idle", { hp = 2, abil = { secondchance = 1 } })
	local t = trigger()
	hit(s, 9, CLUB, t); hit(s, 9, CLUB, t)
	check.eq(s.hp <= 0, true, "map damage has no blast")
end)
check.run("hook_map_damage", function()
	reset()
	local all = { secondchance = 1, oncemore = 1, damagecontrol = 2 }
	local door = ent({ class = "func_door" })
	for name, att in pairs({ trigger = trigger(), door = door, world = world(), prop = ent({ class = "prop_physics" }) }) do
		local s = sora("flinch", { hp = 5, abil = all })
		hit(s, 50, CLUB, att)
		check.eq(s.hp, 1, name .. ": the first hit leaves 1")
		tick = tick + 30
		hit(s, 50, CLUB, att)
		check.eq(s.hp <= 0, true, name .. ": the next one kills, reeling or not")
		s = sora("flinch", { hp = 100, abil = all })
		hit(s, 100, CLUB, att)
		check.eq(s.hp <= 0, true, name .. ": his whole maximum in one hit kills at once")
		s = sora("flinch", { hp = 60, abil = all })
		hit(s, 99, CLUB, att)
		check.eq(s.hp, 1, name .. ": one under it does not")
		cv.skill = 1
		s = sora("idle", { hp = 60, abil = all })
		hit(s, 100, CLUB, att)
		check.eq(s.hp <= 0, true, name .. ": `skill` does not touch map damage")
		cv.skill = 2
	end
	local s = sora("flinch", { hp = 5, abil = { oncemore = 1 } })
	hit(s, 50, CLUB, door)
	check.eq(s.hp, 1, "Once More with more than 1 HP: as built")
	for _, who in ipairs({ zombie(), sora("idle"), ent({ nb = true }) }) do
		who.IsNextBot = function(e) return e.nb == true end
		s = sora("flinch", { hp = 1, abil = all })
		hit(s, 999, CLUB, who)
		check.eq(s.hp, 1, "an NPC, player or NextBot: KH2's Once More, however hard")
	end
	do -- a boss: a scripted entity, no NPC (sv_boss.lua brackets his hit)
		local V3 = function(x, y, z) return V(x, y, z) end
		local boss = require("lib.boss_stub").new(V3, { pos = V(30, 0, 0) })
		s = sora("flinch", { hp = 1, abil = all })
		hit(s, 999, CLUB, boss)
		check.eq(s.hp, 1, "a boss is no map damage: Once More / Second Chance work against him")
	end
	-- a barrel: the engine names the one who set it off, or nobody
	local barrel = ent({ class = "prop_physics" })
	local function boom(v, att)
		local d = DamageInfo()
		d:SetAttacker(att); d:SetInflictor(barrel); d:SetDamageType(64); d:SetDamage(100)
		v:TakeDamageInfo(d)
	end
	s = sora("flinch", { hp = 1, abil = all }); boom(s, zombie()); check.eq(s.hp, 1, "set off by an NPC")
	s = sora("flinch", { hp = 1, abil = all }); boom(s, barrel); check.eq(s.hp <= 0, true, "by nobody: map damage")
	s = sora("flinch", { hp = 1, abil = all }); boom(s, nil); check.eq(s.hp <= 0, true, "no attacker at all")
	s = sora("flinch", { hp = 1, abil = all })
	local d = DamageInfo()
	d:SetAttacker(zombie()); d:SetInflictor(trigger()); d:SetDamageType(CLUB); d:SetDamage(9)
	s:TakeDamageInfo(d)
	check.eq(s.hp <= 0, true, "a trigger_hurt is map damage, whoever is named")
end)
check.run("hook_stalled_client", function() -- his commands stop: the reaction ends by server ticks
	reset()
	local s = sora("flinch", { hp = 1, abil = { oncemore = 1 } })
	cmd(s)
	tick = tick + 40
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp, 1, "40 ticks (40 frames) without a command: still reeling")
	s.hdone = s.hseq
	tick = tick + 20
	hit(s, 9, CLUB, zombie())
	check.eq(s.hp <= 0, true, "60: over")
	s = sora("flinch", { hp = 1, abil = { oncemore = 1 } })
	for _ = 1, 5 do tick = tick + 40; cmd(s); hit(s, 9, CLUB, zombie()) end
	check.eq(s.hp, 1, "with commands his Loco state decides, however long")
	s = sora("idle", { hp = 10, abil = { oncemore = 1 } })
	cmd(s)
	local n = 0
	hit(s, 9, CLUB, zombie())
	while s.hp > 0 and n < 20 do tick = tick + 10; n = n + 1; hit(s, 9, CLUB, zombie()) end
	check.eq(s.hp <= 0, true, "a waiting flinch ends too"); check.eq(n, 6, "more hits do not renew it")
end)
check.run("hook_many_attackers", function()
	reset()
	local s = sora("idle", { hp = 50, abil = { secondchance = 1, oncemore = 1 } })
	for _ = 1, 5 do hit(s, 30, CLUB, zombie()) end
	check.eq(s.hp, 1, "each is a hit of its own; the waiting flinch is a combo")
	s = sora("idle", { hp = 50, abil = { secondchance = 1 } })
	for _ = 1, 3 do hit(s, 30, CLUB, zombie()) end
	check.eq(s.hp <= 0, true, "Second Chance alone: the third kills")
end)
check.run("real_abil_set", function() -- the real sh_abil.lua: every name, behind the feature
	reset()
	local stub = KH2Sora.AbilSet
	assert(pcall(dofile, "addon/kh2sora/lua/kh2sora/sh_abil.lua"))
	local real = KH2Sora.AbilSet
	KH2Sora.AbilSet = stub
	for i, n in ipairs(Abil.SUPPORT_A) do cv["kh2sora_ability_" .. n] = i end
	local set = real(nil)
	for i, n in ipairs(Abil.SUPPORT_A) do check.eq(set[n], i, n) end
	check.eq(#Abil.SUPPORT_A, 6)
	cv.kh2sora_feature_support = 0
	set = real(nil)
	for _, n in ipairs(Abil.SUPPORT_A) do check.eq(set[n], 0, n .. " with the feature off") end
end)

-- ---------------------------------------------------------------- the attacker side (sv_combat.lua)
-- one whole swing `atk` from GFR 0: the first hit on `target`
local function swing(ply, atk, d74, target, form)
	near, logs = target.valid and { target } or target, {}
	ply.swing = ply.swing + 1
	ply.mode = "attack"
	KH2Sora.CombatStep(ply, { atk = nil, swing = ply.swing - 1, gfr = 0 },
		{ atk = atk, swing = ply.swing, gfr = 60, d74 = d74, d75 = 0, yaw = 0, pos = V(0, 0, 0), form = form or 0 })
	finish(ply)
	return select(2, lines("^HIT swing"))
end
local function dmgOf(line) return line and line:match("gmod=([%d%.]+)") end

check.run("hook_boost_finisher", function()
	reset()
	local s = sora("idle", { abil = { comboboost = 1 } })
	local l = swing(s, "a304", 3, zombie())
	check.eq(dmgOf(l), "65.0", "Power 200: 10 -> 13, x 5")
	check.eq(select(2, lines("^SUPPORT")), "SUPPORT boost swing=a304 d74=3 pct=30 in=10 out=13")
	for _, n in ipairs({ "a300", "a301", "a302", "a330", "a331" }) do
		swing(s, n, 3, zombie())
		check.eq(lines("^HIT swing") > 0, true, n .. " hits"); check.eq(lines("^SUPPORT"), 0, n .. ": not a finisher")
	end
	swing(s, "a332", 3, zombie())
	check.eq(lines("^SUPPORT"), 0, "an air finisher needs Air Combo Boost")
	s.abil = { aircomboboost = 2 }
	swing(s, "a332", 2, zombie())
	check.eq(select(2, lines("^SUPPORT")), "SUPPORT boost swing=a332 d74=2 pct=40 in=10 out=14")
end)
check.run("hook_boost_off", function()
	reset()
	cv.kh2sora_feature_support = 0
	local s = sora("idle", { abil = { comboboost = 3 } })
	check.eq(dmgOf(swing(s, "a304", 3, zombie())), "50.0", "feature 0"); check.eq(lines("^SUPPORT"), 0)
end)
check.run("boost_missing_field", function() -- a build made before support_a task 2
	reset()
	local row = ref.atkp[129]
	local keep = row.boost
	row.boost = nil
	local s = sora("idle", { abil = { comboboost = 3 } })
	local l = swing(s, "a304", 3, zombie())
	row.boost = keep
	check.eq(dmgOf(l), "50.0", "no boost, no error"); check.eq(lines("^SUPPORT"), 0)
end)
check.run("hook_defender", function()
	reset()
	local s = sora("idle")
	local v = sora("idle", { hp = 25, abil = { defender = 1 }, duel = true })
	local l = swing(s, "a304", 3, v)
	check.eq(dmgOf(l), "10.0", "Str 5 - (2 + 3) = the floor 1: Power 200 -> 2, x 5")
	check.eq(select(2, lines("^SUPPORT")), "SUPPORT defender ply=" .. v.id .. " hp=25 def=5")
	v = sora("idle", { hp = 26, abil = { defender = 1 }, duel = true })
	check.eq(dmgOf(swing(s, "a304", 3, v)), "30.0", "above a quarter"); check.eq(lines("^SUPPORT"), 0)
	v = sora("idle", { hp = 25, abil = { defender = 1 } })
	swing(s, "a304", 3, v)
	check.eq(#v.took, 0, "no duel: never hit"); check.eq(lines("^SUPPORT"), 0)
	v = sora("idle", { hp = 25, abil = { defender = 1 } })
	hit(v, 10, CLUB, zombie())
	check.eq(v.hp, 15, "an NPC's hit: no Defender")
end)
check.run("hook_blocked_no_lines", function()
	reset()
	local s = sora("idle", { abil = { comboboost = 1 } })
	local v = sora("guard", { hp = 10, gfr = 10, pos = V(30, 0, 0), abil = { defender = 1, secondchance = 1 }, duel = true })
	v.GetYaw = function() return 180 end
	local l = swing(s, "a304", 3, v)
	check.eq(l:find("blocked=", 1, true) ~= nil, true, l); check.eq(lines("^SUPPORT"), 0)
end)
check.run("hook_both_live", function() -- two Soras with Second Chance trade deadly hits in one tick
	reset()
	local a, b = sora("idle", { hp = 5, abil = { secondchance = 1 }, duel = true }), sora("idle", { hp = 5, abil = { secondchance = 1 }, duel = true })
	swing(a, "a304", 3, b); swing(b, "a304", 3, a)
	check.eq(a.hp, 1); check.eq(b.hp, 1)
end)
-- The merge with master2 work gives Strike.damage a 4th argument `attack`: (row, is_sora, scale, attack, sup). A caller that still
-- passes sup 4th must fail here: the real applyHit, the real Strike.damage, the feature on, a Keyblade hit on each kind of target.
check.run("hook_strike_caller", function()
	reset()
	local Strike = require("kh2sora.core.strike")
	local s = sora("idle", { abil = {} })
	check.eq(dmgOf(swing(s, "a300", 1, zombie())), "25.0", "an NPC, nothing equipped: the plain KH2 damage")
	check.eq(dmgOf(swing(s, "a300", 1, sora("idle", { duel = true }))), "15.0", "a Sora")
	cv.kh2sora_pvp = 1
	check.eq(dmgOf(swing(s, "a300", 1, ent({ player = true, hp = 100, duel = true }))), "25.0", "a plain player")
	s.abil = { comboboost = 1 }
	local v = sora("idle", { hp = 25, abil = { defender = 1 }, duel = true })
	local real, seen = Strike.damage, nil
	Strike.damage = function(...) -- the info comes back only when sup reached its own place
		local kh2, gmod, info = real(...)
		seen = info
		return kh2, gmod, info
	end
	local ok, l = pcall(swing, s, "a304", 3, v)
	Strike.damage = real
	check.eq(ok, true, tostring(l))
	check.eq(seen and seen.pct, 30, "Combo Boost read from sup"); check.eq(seen and seen.def, 5, "Defender read from sup")
	check.eq(lines("^SUPPORT boost"), 1); check.eq(lines("^SUPPORT defender"), 1)
end)
check.run("hook_boost_airfinish", function() -- kh2sora_feature_airfinish 1: the repeat-hit path carries the combo count too
	reset()
	cv.kh2sora_feature_airfinish = 1
	local s = sora("idle", { abil = { aircomboboost = 1, comboboost = 1 } })
	swing(s, "a332", 3, zombie())
	check.eq(select(2, lines("^SUPPORT")), "SUPPORT boost swing=a332 d74=3 pct=30 in=10 out=13")
	swing(s, "a304", 2, zombie())
	check.eq(select(2, lines("^SUPPORT")), "SUPPORT boost swing=a304 d74=2 pct=20 in=10 out=12")
end)
check.run("hook_boost_form", function() -- in Valor the form's limits and rows
	reset()
	cv.kh2sora_feature_aircombo = 0
	KH2Sora.FormGen = { { atkp = { [129] = { power = 200, react = 7, ks1 = 3, ks2 = 45, flags = 0x20, boost = 1 } } } }
	local s = sora("idle", { abil = { comboboost = 1, comboplus = 2 } })
	swing(s, "a304", 5, zombie(), 1)
	local pct = require("kh2sora.core.forms").limits(1, s.abil).comboGround * 10
	check.eq(pct > 30, true, "the form's limit is not base Sora's 3")
	check.eq(select(2, lines("^SUPPORT")), "SUPPORT boost swing=a304 d74=5 pct=" .. math.min(pct, 50) .. " in=10 out=" .. 10 + math.min(pct, 50) / 10)
	KH2Sora.FormGen = nil
end)
check.run("hook_boost_melee_weapon", function()
	reset()
	_G.util = { IsValidModel = function() return false end }
	KH2Sora.WeaponKind, KH2Sora.WeaponInfo = function() return "melee" end, function() return { hit_damage = 10 } end
	local w = ent({ class = "weapon_crowbar" })
	w.OBBMins, w.OBBMaxs = function() return V() end, function() return V(30, 0, 0) end
	w.GetModel, w.GetModelBounds = function() return "x" end, function() return V(), V(30, 0, 0) end
	w.EmitSound = function() end
	local z = zombie()
	z.EmitSound = function() end
	local s = sora("idle", { wep = w, abil = { comboboost = 3 } })
	swing(s, "a304", 3, z)
	check.eq(lines("^HIT swing") > 0, true, "hits"); check.eq(lines("^SUPPORT"), 0, "no KH2 row of its own")
	KH2Sora.WeaponKind, KH2Sora.WeaponInfo = nil, nil
end)
check.run("strike_defender_sora_only", function()
	local Strike = require("kh2sora.core.strike")
	local sup = { lim = Abil.limits({}), d74 = 0, defUp = 3, hp = 1, max = 100 }
	local k, _, i = Strike.damage({ power = 200 }, false, 1, nil, sup)
	check.eq(k, 10, "not a Sora"); check.eq(i.def, nil)
end)

-- ---------------------------------------------------------------- abilities_b task 6: body volumes in the real sweep
local function bv() return (lines("^HIT swing.* bvol=")) end
local function dummy(t)
	t = t or {}
	t.npc, t.pos, t.hp = true, t.pos or V(60, 0, 0), t.hp or 1e6
	return ent(t)
end
local function atkps()
	local o = {}
	for _, l in ipairs(logs) do o[#o + 1] = l:match("^HIT swing=%d+ win=%d+ atkp=(%d+)") end
	return table.concat(o, " ")
end
check.run("bvol_explosion", function()
	for _, af in ipairs({ 0, 1 }) do
		reset()
		cv.kh2sora_feature_support, cv.kh2sora_feature_abilities_b, cv.kh2sora_feature_airfinish = 0, 1, af
		local s = sora("idle")
		local a, b, c = dummy(), dummy{ pos = V(-60, 0, 0) }, dummy{ pos = V(0, 60, 0) }
		local l = swing(s, "a315", 3, { a, b, c })
		check.eq(bv(), 18, "6 each (912 twice: core/rehit.lua twins), af " .. af); check.eq(lines("^HIT swing"), 18, "nothing from the Keyblade's path")
		check.eq(#a.took, 6); check.eq(#b.took, 6); check.eq(#c.took, 6)
		check.eq(l:find("win=202 atkp=912", 1, true) ~= nil, true, l); check.eq(l:find(" g=5[78] bvol=19$") ~= nil, true, l)
		check.eq(lines("^BVOL data"), af == 0 and 1 or 0, "once")
	end
end)
check.run("bvol_cost", function() -- debug only: what one command's sweep and its hits took
	reset()
	cv.kh2sora_feature_support, cv.kh2sora_feature_abilities_b = 0, 1
	local t = 0
	_G.SysTime = function() t = t + 0.001; return t end
	swing(sora("idle"), "a315", 3, { dummy(), dummy() })
	local n, l = lines("^BVOL cost")
	check.eq(n > 0, true); check.eq(l:find("^BVOL cost sweep=1%.00 hits=1%.00 ms n=%d") ~= nil, true, l)
	reset()
	cv.kh2sora_feature_support, cv.kh2sora_feature_abilities_b = 0, 1
	swing(sora("idle"), "a300", 1, dummy())
	_G.SysTime = os.clock
	check.eq(lines("^BVOL cost"), 0, "body sweeps only")
end)
check.run("bvol_rehit_clock", function() -- master3 work's Rehit frees a target's timer slots only by the shared clock
	reset()
	cv.kh2sora_feature_support, cv.kh2sora_feature_abilities_b = 0, 1
	local Rehit = require("kh2sora.core.rehit")
	local real, seen = Rehit.land, {}
	Rehit.land = function(book, key, g, interval, now) seen[#seen + 1] = now or false; return real(book, key, g, interval) end
	swing(sora("idle"), "a315", 3, dummy())
	Rehit.land = real
	check.eq(#seen, 6)
	for i, n in ipairs(seen) do check.eq(type(n), "number", "hit " .. i) end
end)
check.run("bvol_killed", function()
	reset()
	cv.kh2sora_feature_support, cv.kh2sora_feature_abilities_b = 0, 1
	swing(sora("idle"), "a315", 3, dummy{ hp = 1 })
	check.eq(bv(), 1, "dead after the first hit")
end)
check.run("bvol_vicinity", function() -- its Power-0 Keyblade window lands nothing with B alone
	reset()
	cv.kh2sora_feature_abilities_b = 1
	swing(sora("idle"), "a319", 1, dummy())
	check.eq(atkps(), "1869")
end)
check.run("bvol_off", function()
	reset()
	swing(sora("idle"), "a315", 3, dummy())
	check.eq(atkps(), ""); check.eq(lines("^BVOL"), 0)
	swing(sora("idle"), "a319", 1, dummy())
	check.eq(atkps(), "162", "feature 0 = main's sweep")
end)
check.run("bvol_other_swings", function() -- B on: every other swing as before, Power-0 windows and all
	reset()
	blade.a303 = { win = { { 10, 20, 162, 2, 0 } }, seg = blade.a300.seg }
	require("kh2sora.core.blade").set_data(blade)
	local seen = {}
	for _, on in ipairs({ 0, 1 }) do
		cv.kh2sora_feature_abilities_b = on
		for _, n in ipairs({ "a300", "a303", "a304", "a332" }) do
			local s = sora("idle")
			swing(s, n, 2, dummy())
			local t = atkps()
			seen[n] = seen[n] or t
			check.eq(t ~= "", true, n); check.eq(t, seen[n], n); check.eq(bv(), 0)
		end
	end
end)
check.run("bvol_form", function() -- the body shapes are base Sora's
	reset()
	cv.kh2sora_feature_abilities_b = 1
	swing(sora("idle"), "a315", 3, dummy(), 1)
	check.eq(bv(), 0)
end)
check.run("bvol_friends", function() -- pvp 0: a Sora who is no duel opponent is never hit, the opponent is
	reset()
	cv.kh2sora_feature_support, cv.kh2sora_feature_abilities_b = 0, 1
	local v, d = sora("idle", { hp = 1e6 }), sora("idle", { hp = 1e6, duel = true })
	local s = sora("idle", { pos = V(0, 0, 0) })
	swing(s, "a315", 3, { v, d, s })
	check.eq(#v.took, 0); check.eq(#d.took, 5); check.eq(#s.took, 0)
end)
check.run("bvol_nodata", function()
	reset()
	cv.kh2sora_feature_abilities_b = 1
	local BodyVol = require("kh2sora.core.bodyvol")
	BodyVol.set_data(nil)
	swing(sora("idle"), "a315", 3, dummy())
	BodyVol.set_data(BV.gen, ref.atkp)
	check.eq(atkps(), "", "no hit, no error"); check.eq(lines("ERROR"), 0)
end)
check.run("bvol_boost", function() -- Combo Boost reaches Explosion (DATA: 911 / 912 carry boost bit 1)
	reset()
	cv.kh2sora_feature_abilities_b = 1
	swing(sora("idle", { abil = { comboboost = 1 } }), "a315", 3, dummy())
	check.eq(lines("^SUPPORT boost swing=a315 d74=3 pct=30"), 6)
end)

check.run("bvol_reach", function() -- KH cm -> units, and the query sphere holds the whole shape
	reset()
	cv.kh2sora_feature_support, cv.kh2sora_feature_abilities_b = 0, 1
	local function thin(x, z) -- a 2 u box
		local e = dummy{ pos = V(x, 0, z) }
		e.WorldSpaceAABB = function(s) return s.pos + V(-1, -1, 0), s.pos + V(1, 1, 2) end
		return e
	end
	local real = ents.FindInSphere
	ents.FindInSphere = function(c, r) -- only what the query reaches
		local o = {}
		for _, e in ipairs(near) do if (e.pos - c):Length() <= r then o[#o + 1] = e end end
		return o
	end
	local ok, err = pcall(function()
		for _, t in ipairs({ { 138, 40, 6 }, { 140, 40, 0 }, { 20, 117, 6 }, { 20, 119, 0 } }) do -- r 350 cm = 137.8 u, top 300 cm = 118.1 u
			local e = thin(t[1], t[2])
			swing(sora("idle"), "a315", 3, e)
			check.eq(#e.took, t[3], t[1] .. "," .. t[2])
		end
	end)
	ents.FindInSphere = real
	check.eq(ok, true, tostring(err))
end)
check.run("bvol_swing_number_again", function() -- a Loco reset restarts the swing counter: the same number is a new attack
	reset()
	cv.kh2sora_feature_support, cv.kh2sora_feature_abilities_b = 0, 1
	local s, t = sora("idle"), dummy()
	swing(s, "a315", 3, t)
	s.swing = s.swing - 1
	swing(s, "a315", 3, t)
	check.eq(#t.took, 12)
end)

-- ---------------------------------------------------------------- bossboost work: the boss path
-- KH2 runs one damage function for every victim (EXE), so Sora's own damage abilities reach a boss too: Berserk
-- Charge on the Strength, then (after the boss's resistance) the element Boost, then Combo Boost / Air Combo Boost. sv_combat.lua
-- hands the boss path the row with Berserk's Strength and a closure with the other two; four fighters, each his own abilities.
check.run("boss_boosts_per_fighter", function()
	for _, supOn in ipairs({ 1, 0 }) do
		reset()
		cv.kh2sora_feature_support, cv.kh2sora_feature_mpabil = supOn, 1
		local keepMPOf = KH2Sora.MPOf
		KH2Sora.MPOf = function(p) return p.mp end
		assert(pcall(dofile, "addon/kh2sora/lua/kh2sora/sv_mpabil.lua"))
		local got = {}
		KH2Sora.BossCanHit = function() return true end
		KH2Sora.BossTakeHit = function(_, p, row, _, _, boost) got[#got + 1] = { id = p.id, row = row, boost = boost } end
		local row = ref.atkp[129]
		local keepEl = row.element
		row.element = 1 -- a fire finisher (made up): Fire Boost counts
		local keepFl = row.flags
		row.flags = 33
		local f = {
			sora("idle", { abil = { comboboost = 1 }, mp = { charge = 0 } }),
			sora("idle", { abil = { aircomboboost = 2 }, mp = { charge = 0 } }),
			sora("idle", { abil = { fireboost = 1, comboboost = 1 }, mp = { charge = 0 } }),
			sora("idle", { abil = { berserkcharge = 1 }, mp = { charge = 1 } }), -- MP Charge runs
		}
		local ok, err = pcall(function()
			for _, s in ipairs(f) do swing(s, "a304", 3, ent({ kh2sora_boss = true, hp = 1e6, pos = V(60, 0, 0) })) end
		end)
		-- the closures run after all four hits: each keeps its own fighter's abilities
		local want = supOn == 1 and { 15, 11, 19, 11 } or { 11, 11, 14, 11 }
		local ok2, err2 = pcall(function()
			check.eq(ok, true, tostring(err))
			check.eq(#got, 4, "one boss hit each")
			for i, g in ipairs(got) do
				check.eq(g.id, f[i].id)
				check.eq(g.boost ~= nil, true, "fighter " .. i .. ": a boost closure")
				check.eq(g.boost and (g.boost(11)), want[i], "support " .. supOn .. ", fighter " .. i)
				check.eq(g.row.str_add, i == 4 and 2 or nil, "fighter " .. i .. ": Berserk Charge only on his own row")
				check.eq(g.row.power, 200, "the hit's own row")
				check.eq(g.row.flags, 33, "and its Flags, Berserk or not: may it take his last HP (D-BOSS-60)")
			end
		end)
		row.element, row.flags = keepEl, keepFl
		KH2Sora.BossCanHit, KH2Sora.BossTakeHit, KH2Sora.MPOf = nil, nil, keepMPOf
		KH2Sora.MpBoost, KH2Sora.MpRow, KH2Sora.MpRate, KH2Sora.MpDriveRate, KH2Sora.MpCharge = nil, nil, nil, nil, nil
		KH2Sora.LeafStart, KH2Sora.LeafOn = nil, nil
		assert(ok2, err2)
	end
end)

-- only the BOSS hit line (sv_boss.lua) gives a boss hit's numbers; an immune hit makes no hit sound / spark (EXE,
-- EXE: record flag 4) but still connects (+0x120 bit 25)
check.run("boss_hit_lines_and_immune_sound", function()
	reset()
	cv.kh2sora_feature_mpabil = 1
	local keep, calls, snd, conn, immune, dark = KH2Sora.MPOf, 0, 0, 0, nil, nil
	KH2Sora.MPOf = function() return { charge = 0 } end
	KH2Sora.MpBoost = function(_, k, g) calls = calls + 1; return k, g end
	KH2Sora.SoundSrv = { hit = function(_, _, _, _, _, _, nospark) snd, dark = snd + 1, nospark end }
	KH2Sora.BossCanHit = function() return true end
	KH2Sora.BossTakeHit = function(_, _, _, _, _, boost) boost(11); return immune end
	local ok, err = pcall(function()
		for _, supOn in ipairs({ 1, 0 }) do
			cv.kh2sora_feature_support = supOn
			for _, im in ipairs({ false, true, "safe" }) do -- "safe": he is in range 27 of his motion: the attack's sound, no light of it (EXE)
				immune, calls, snd, conn, dark = im or nil, 0, 0, 0, nil
				local s = sora("idle", { abil = { comboboost = 1 } })
				s.SetKS_connected = function() conn = conn + 1 end
				local l = swing(s, "a304", 3, ent({ kh2sora_boss = true, hp = 1e6, pos = V(60, 0, 0) }))
				check.eq(calls, 1, "the element Boost once, in the boss's own sum")
				check.eq(lines("^SUPPORT boost"), 0)
				check.eq(l:find("kh2=boss gmod=boss", 1, true) ~= nil, true, l)
				check.eq(snd, im == true and 0 or 1, "hit sound / spark"); check.eq(dark or false, im == "safe", "the light"); check.eq(conn, 1, "the swing connected")
			end
		end
		calls = 0
		check.eq(swing(sora("idle", { abil = {} }), "a304", 3, zombie()):find("kh2=10 gmod=50.0", 1, true) ~= nil, true, "an NPC's line as before")
		check.eq(calls, 1)
	end)
	KH2Sora.MPOf, KH2Sora.MpBoost, KH2Sora.SoundSrv, KH2Sora.BossCanHit, KH2Sora.BossTakeHit = keep, nil, nil, nil, nil
	assert(ok, err)
end)

check.run("a boss with balls on his bones is hit on those, not on his box: swings and body volumes; the ball's number goes with the hit", function()
	reset()
	local keep, hits, l, snd, asked = KH2Sora.IsDead, 0, nil, nil, nil
	KH2Sora.IsDead = function() return false end
	KH2Sora.BossCanHit = function() return true end
	local took
	KH2Sora.BossTakeHit = function(_, _, _, _, _, _, ball) hits, took = hits + 1, ball end
	KH2Sora.BossBalls = function(_, p, tc) asked = { p, tc }; return l end
	KH2Sora.SoundSrv = { hit = function(pos, _, _, _, _, at, _, yaw, rel, ball) snd = { pos = pos, at = at, yaw = yaw, rel = rel, ball = ball } end }
	local ok, err = pcall(function()
		local s = sora("idle", { abil = {} })
		s.GetCurrentCommand = function() return { TickCount = function() return 77 end } end
		local b = ent({ kh2sora_boss = true, pos = V(20, 0, 0) }) -- (its box: 200 u each way)
		b.OBBMins, b.OBBMaxs, b.HULL_MIN, b.HULL_MAX = function() return V(-16, -16, 0) end, function() return V(16, 16, 72) end, V(-16, -16, 0), V(16, 16, 72)
		-- the still blade: from (0, 0, 39.4) to (39.4, 0, 39.4) u
		l = { { x = 20, y = 90, z = 40, r = 10 }, { x = 30, y = 12, z = 40, r = 10 }, { x = 30, y = 8, z = 40, r = 10 }, place = V(20, 0, 0) }
		swing(s, "a300", 0, b)
		check.eq(hits, 1); check.eq(asked[1], s); check.eq(asked[2], 77, "as he saw him")
		check.eq(took, 2); check.eq(snd.ball, 2, "the first in the file's order that the blade meets, not the nearest")
		check.near(math.sqrt((snd.at.x - 30) ^ 2 + (snd.at.y - 12) ^ 2 + (snd.at.z - 40) ^ 2), 10, 1e-6, "the spark on that ball")
		check.near(snd.rel.x, snd.pos.x - 20, 1e-6, "the blade's ball from his place"); check.eq(snd.yaw, 180, "turned as ever: from me (30, 0) to him")
		l = { { x = 20, y = 90, z = 40, r = 10 }, place = V(20, 0, 0) }
		swing(s, "a300", 0, b); check.eq(hits, 1, "his box is met, his body is not")
		cv.kh2sora_feature_abilities_b = 1
		swing(s, "a315", 0, b); check.eq(hits > 1, true, "Explosion's volume reaches the far ball")
		local n = hits
		l = { { x = 20, y = 900, z = 40, r = 10 }, place = V(20, 0, 0) }
		swing(s, "a315", 0, b); check.eq(hits, n, "but not this far")
		l = nil
		swing(s, "a300", 0, b); check.eq(hits, n + 1, "no balls (an old build): his box"); check.eq(snd.ball, 0)
		swing(s, "a300", 0, zombie()); check.eq(hits, n + 1); check.eq(snd.rel, nil, "anybody else as before"); check.eq(snd.ball, nil)
	end)
	KH2Sora.IsDead, KH2Sora.BossCanHit, KH2Sora.BossTakeHit, KH2Sora.BossBalls, KH2Sora.SoundSrv = keep, nil, nil, nil, nil
	assert(ok, err)
end)

check.run("a boss is hit where the attacker saw him (sv_boss.lua BossSeen), also when he has run on out of reach since", function()
	reset()
	local keep, hits, at = KH2Sora.IsDead, 0, nil
	KH2Sora.IsDead = function() return false end
	KH2Sora.BossCanHit = function() return true end
	KH2Sora.BossTakeHit = function() hits = hits + 1 end
	KH2Sora.BossSeen = function(_, _, tc) check.eq(tc, 77, "the command's tick"); return at end
	KH2Sora.BossNear = function(_, l) l[#l + 1] = near.boss; return l end
	local ok, err = pcall(function()
		local s = sora("idle", {})
		s.GetCurrentCommand = function() return { TickCount = function() return 77 end } end
		local b = ent({ kh2sora_boss = true, pos = V(0, 0, 0) })
		at = V(900, 0, 0)
		swing(s, "a300", 0, b)
		check.eq(hits, 0, "beside him on the server, but drawn far off")
		b.pos, at = V(900, 0, 0), V(-900, 0, 0)
		local l = { valid = false, boss = b }
		swing(s, "a300", 0, l)
		check.eq(hits, 1, "the search around the blade does not find him any more: asked for by name")
		b.pos, at = V(0, 0, 0), nil
		swing(s, "a300", 0, b)
		check.eq(hits, 2, "no time to go by: his place now")
	end)
	KH2Sora.IsDead, KH2Sora.BossCanHit, KH2Sora.BossTakeHit, KH2Sora.BossSeen, KH2Sora.BossNear = keep, nil, nil, nil, nil
	assert(ok, err)
end)
