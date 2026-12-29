-- Everything of Sora's meets a Heartless or a Nobody (plan 2026-12-26 heartless-nobodies, T4), end to end: the real mover, swings, spells, Magnet, shots and Limits
-- (tests/lib/move_harness.lua) against real enemies (sv_boss.lua's ground, sv_mob.lua, sv_mobhit.lua) with the hand-made script. Data: tests/fixtures, made-up enemies.
local check = require("lib.check")
local H = require("lib.move_harness")
local Limit = require("kh2sora.core.limit")
local V = H.Vector
local IN = H.IN
local ref, magic, root, lim = require("fixtures.combat_ref"), require("fixtures.magic2_ref"), require("fixtures.root_ref"), require("fixtures.limit_ref")
local BossTest = require("kh2sora.core.bosstest")
local CM = require("kh2sora.core.units").khcm_to_u(1)
local MAGNET, REFLECT, FIRE, THUNDER = 1, 2, 3, 4

local function merged(a, b) local t = {}; for k, v in pairs(a) do t[k] = v end; for k, v in pairs(b) do t[k] = v end; return t end
-- a straight blade ahead of him, 2 m long and thick enough by its sphere; two windows in the first ground swing, the second hits again every 4 GFR
local seg = {}
for g = 0, 80 do seg[g] = { 0, 90, 0, 0, 90, 200 } end
local function blade(win) return { win = win, seg = seg } end
local LIMSEG = {}
for g = 0, 54 do LIMSEG[g] = { 0, 80, 20, 0, 80, 120 } end
local ATKP = { [1] = { power = 100, react = 3, ks1 = 100, ks2 = 0, drive = 10, type = 0, effect = 1, sound = 1 },
	[2] = { power = 40, react = 1, ks1 = 0, ks2 = 0, drive = 10, interval = 4, type = 0 }, [3] = { power = 0, react = 5, ks1 = 40, ks2 = 120, swirl = 3 } }
local function shotAtk(power, drain) return { power = power, drain = drain, react = 3, ks1 = 100, ks2 = 0, stat = 0, drive = 1, type = 1 } end
local LIM = { ptya = lim.combat.ptya, motion = lim.combat.motion, atkp = { [162] = { power = 0, react = 0, type = 2 }, [1862] = shotAtk(65), [1866] = shotAtk(200, 8),
	[1867] = shotAtk(500, 8), [1878] = shotAtk(100) } }
local seq = {}
for k in pairs(LIM.motion) do seq[k] = k end
local function gens(win)
	local bl = {}
	for name in pairs(ref.motion) do bl[name] = blade(win or { { 5, 8, 1, 1, 100 }, { 10, 22, 2, 1, 40 } }) end
	return { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = merged(ref.motion, magic.combat), atkp = ATKP }, ["kh2sora/gen/blade.lua"] = bl,
		["kh2sora/gen/magic.lua"] = magic, ["kh2sora/gen/rootmotion.lua"] = root,
		["kh2sora/gen/forms.lua"] = { limit = { seq = seq }, wisdom = { seq = { entry = { 6, 0 } } } },
		["kh2sora/gen/limit_combat.lua"] = LIM, ["kh2sora/gen/limit_rootmotion.lua"] = lim.root,
		["kh2sora/gen/limit_blade.lua"] = { r = { k401 = { win = { { 4, 27, 162, 1, 0 }, { 4, 27, 1878, 1, 100 } }, seg = LIMSEG } } },
		["kh2sora/gen/wisdom_combat.lua"] = { atkp = {}, ptya = ref.wisdom.ptya, motion = ref.wisdom.motion, shot = ref.wisdom.shot }, ["kh2sora/gen/wisdom_blade.lua"] = { r = {}, l = {} } }
end

-- an entity of ents.Create, with the NetworkVars its own file asks for
local function maker(r, classes)
	return function(class)
		local e = { valid = true, pos = V(), index = 200 + #r.made, class = class, health = 0, maxhealth = 0, gmod = 0, nv = {} }
		for k, f in pairs(classes[class]) do e[k] = f end
		local no = function() return false end
		for k, f in pairs({ IsNPC = no, IsNextBot = no, IsPlayer = no, IsWorld = no, IsVehicle = no, IsWeapon = no, IsOnFire = no, GetOwner = function() end, GetParent = function() end,
			GetPhysicsObject = function() end, GetMoveType = function() return 0 end, GetClass = function(s) return s.class end, EntIndex = function(s) return s.index end,
			SetPos = function(s, v) s.pos = v end, GetPos = function(s) return s.pos end, SetAngles = function(s, a) s.ang = a end, SetModel = function() end, GetSolid = function() return 2 end,
			IsSolid = function(s) return not s.notsolid end, SetNotSolid = function(s, b) s.notsolid = b end, SetNoDraw = function(s, b) s.nodraw = b end,
			SetCollisionBounds = function(s, a, b) s.mn, s.mx = a, b end, OBBMins = function(s) return s.mn end, OBBMaxs = function(s) return s.mx end,
			WorldSpaceAABB = function(s) return s.pos + s.mn, s.pos + s.mx end, WorldSpaceCenter = function(s) return s.pos + (s.mn + s.mx) * 0.5 end, BoundingRadius = function() return 45 end,
			Health = function(s) return s.health end, SetHealth = function(s, v) s.health = v end, GetMaxHealth = function(s) return s.maxhealth end, SetMaxHealth = function(s, v) s.maxhealth = v end,
			TakeDamageInfo = function(s, d) s.gmod = s.gmod + 1; s:OnTakeDamage(d) end, Remove = function(s) s.valid = false; for i, x in ipairs(r.near) do if x == s then table.remove(r.near, i) break end end end,
			Spawn = function(s) s:Initialize(); r.near[#r.near + 1] = s; r.hooks["OnEntityCreated/kh2sora_bodies"](s) end, SetLagCompensated = no, EmitSound = no }) do e[k] = f end
		for _, n in ipairs({ "SetMoveType", "SetSolid", "SetCollisionGroup", "SetUseType", "NextThink" }) do e[n] = function() end end
		function e:NetworkVar(ty, _, n)
			self["Set" .. n] = function(s, v) s.nv[n] = v end
			self["Get" .. n] = function(s) local v = s.nv[n]; if v == nil then return ty == "String" and "" or ty == "Vector" and V() or 0 end; return v end
		end
		e:SetupDataTables()
		r.made[#r.made + 1] = e
		return e
	end
end

-- o = { players, cv, win = the ground swing's windows, def = what the enemy's def has beside }; r.mob(x, y, hp) -> an enemy that stands still
local function world(o)
	o = o or {}
	local r = H.realm({ server = true, gen = gens(o.win), cvars = merged({ kh2sora_feature_magic = 1, kh2sora_feature_magic2 = 1, kh2sora_magic_level = 1, kh2sora_feature_combat = 1,
		kh2sora_feature_airfinish = 1, kh2sora_feature_drive = 1, kh2sora_feature_limit = 1, kh2sora_feature_wisdom = 1, kh2sora_wisdom_level = 1, kh2sora_limit_level = 1, kh2sora_feature_lockon = 1,
		kh2sora_feature_hurt = 1, kh2sora_feature_guard = 1, kh2sora_feature_roll = 1, kh2sora_mp_max = 100, kh2sora_drive_max = 9, kh2sora_hp_scale = 1, kh2sora_pvp = 0, kh2sora_debug_combat = 1,
		kh2sora_feature_enemies = 1, kh2sora_enemy_level = 1, kh2sora_enemy_limit = 480, kh2sora_enemy_admins = -1, kh2sora_enemy_difficulty = 1, kh2sora_debug_boss = 1, kh2sora_stance_range = 12, kh2sora_feature_battlestance = 1,
		kh2sora_boss_ring = 900 }, o.cv or {}) })
	local K, env = r.env.KH2Sora, r.env
	r.K, r.near, r.all, r.players, r.made = K, {}, {}, {}, {}
	env.Vector = function(x, y, z) return V(x or 0, y or 0, z or 0) end
	env.MASK_NPCSOLID_BRUSHONLY, env.MASK_NPCSOLID, env.MASK_SOLID, env.SCHED_FLINCH_PHYSICS, env.NPC_STATE_SCRIPT = 3, 4, 5, 99, 4
	env.FL_NOTARGET, env.COLLISION_GROUP_WEAPON, env.COLLISION_GROUP_NPC, env.SOLID_BBOX, env.SIMPLE_USE, env.DMG_SLASH, env.DMG_BLAST = 65536, 11, 9, 2, 3, 4, 64
	env.FrameTime, env.SysTime, env.AddCSLuaFile = function() return r.tick end, function() return 0 end, function() end
	env.timer = { Simple = function() end, Create = function() end, Remove = function() end }
	env.game.IsDedicated = function() return false end
	env.Player = function(id) for _, p in ipairs(r.players) do if p.index == id then return p end end return env.NULL end
	env.hook.Run = function(ev, ...) if ev == "PlayerShouldTakeDamage" then return true end; r.told = r.told or {}; r.told[#r.told + 1] = { ev, ... } end
	env.ents.FindInBox = function() return {} end
	env.ents.GetAll, env.ents.FindByClass = function() return r.near end, function() return {} end
	K.DuelCanHit, K.DuelHitBegin, K.DuelHitEnd, K.DuelOpp = function() return false end, function() end, function() end, function() end
	K.Say = function() end
	r.abil = {}
	K.AbilSet = function(p) return r.abil[p] or {} end
	local keep = { HasKeyblade = K.HasKeyblade, EdgeAhead = K.EdgeAhead }
	env.include("kh2sora/sh_target.lua")
	for k, v in pairs(keep) do K[k] = v end
	K.AnimPick = r.loco.AnimPick
	env.include("kh2sora/sh_limit.lua")
	for _, f in ipairs({ "sv_boss", "sv_mob", "sv_mobhit", "sv_hurt", "sv_mp", "sv_mpabil", "sv_drive", "sv_magic", "sv_magnet", "sv_limit", "sv_combat", "sv_shots", "sv_react" }) do env.include("kh2sora/" .. f .. ".lua") end
	local classes = {}
	for _, c in ipairs({ "kh2sora_boss", "kh2sora_mob" }) do
		env.ENT = {}
		for k, v in pairs(classes.kh2sora_boss or {}) do env.ENT[k] = v end
		env.include("entities/" .. c .. ".lua")
		classes[c] = env.ENT
	end
	env.ents.Create = maker(r, classes)
	-- the enemy: it stands where it is put; reactions as KH2's four have them
	BossTest.NEAR = 1e6 -- (its script never walks)
	local def, row = BossTest.mob()
	def.motions, def.motions_exact, def.btl_bits = {}, true, 2
	for _, s in ipairs({ 0, 1, 4, 5, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21 }) do def.motions[s] = { len = 40, loop_top = (s == 0 or s == 4 or s >= 20) and 0 or 40 } end
	def.tables.atkp = { [1] = { power = 0, react = 0 } }
	for l = 1, 99 do def.tables.lv[l] = { 100, 0, 0, 999, 1 } end
	for k, v in pairs(o.def or {}) do def[k] = v end
	row.ph = 40
	r.def, r.row = def, row
	K.MobRegister("test", def, row)
	for i = 1, o.players or 1 do
		local p = H.player(env, "p" .. i)
		p.index, p.pos, p.info.kh2sora_magic_shortcuts, p.realm = i, V(0, (i - 1) * 4000, 0), "magnet,reflect,fire,thunder", r
		p.GetYaw, p.IsVehicle, p.BoundingRadius = p.GetYaw, function() return false end, function() return 40 end
		p.IsAdmin, p.IsListenServerHost, p.GetNW2Entity, p.SetNW2Entity = function() return true end, function() return i == 1 end, function(s, k) return s.nw2[k] end, function(s, k, v) s.nw2[k] = v end
		p.IsFlagSet = function() return false end
		p.GetCurrentCommand = function(s) return { CommandNumber = function() return s.cmdn or 0 end, TickCount = function() return r.n end } end
		p.IsBot = function() return true end
		r.players[i], r.all[i], r.near[#r.near + 1] = p, p, p
	end
	function r.mob(x, y, hp)
		local e, why = K.MobSpawn("test", V(x, y, 0), 180, r.players[1])
		assert(e, why)
		r.cores = r.cores or K.BossShare.load()
		local f = K.MobFight(e)
		f.run.boss.pos.y = 0
		if hp then r.cores.BdxVM.poke(f.run.vm, f.run.fight.sheet_addr, hp); e:SetBossHp(hp) end
		return e
	end
	function r.hp(e) return (r.cores.MobRun.hp(K.MobOf(e))) end
	return r
end
local function tick(r, n, c)
	for _ = 1, n or 1 do
		local at = r.n + 1
		for i, p in ipairs(r.all) do
			r.ply = p
			r:cmd({ n = at, keys = c and (c.who == nil or c.who == i) and c.keys or 0 })
			r.hooks["FinishMove/kh2sora_combat"](p)
		end
		r:frame()
		r.hooks["Think/kh2sora_mob"]()
	end
end
local function logs(r, pat)
	local out = {}
	for _, l in ipairs(r.logs) do if l:find(pat) then out[#out + 1] = l end end
	return out
end
local function clean(r) check.eq(#logs(r, "ERROR"), 0, logs(r, "ERROR")[1]) end
local function press(p, slot) p:SetKS_cast_latch(slot) end
local function hits(r, e) -- the HIT lines of one enemy (sv_combat.lua names it)
	return logs(r, "^HIT .*ent=" .. tostring(e):gsub("%p", "%%%0"))
end

local function up(n, d) return d == 3 and math.floor((n * 125 + 99) / 100) or d == 0 and math.floor((n * 150 + 99) / 100) or n end
local function into(r, p, form)
	r.K.DriveFill(p, 900)
	check.eq(r.K.DriveRequest(p, 1, form, "t"), true, "drive")
	for _ = 1, 200 do
		if p:GetKS_form() == form and p:GetMode() == r.loco.AnimPick.mode_id("idle") then break end
		tick(r)
	end
	check.eq(p:GetKS_form(), form)
end
local function atkOf(p) return require("kh2sora.core.attack").motion_name(p:GetKS_atk()) end
local function to(r, p, name, gfr)
	for _ = 1, 400 do
		if atkOf(p) == name and p:GetModeGFR() >= gfr then return true end
		tick(r)
	end
	return false
end

-- ---------------------------------------------------------------- the Keyblade
check.run("one swing, five enemies, one dies of it: each gets each hit once, KH2's repeat rule for each by itself; one, four, eight Soras", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local r = world({ players = n })
		tick(r, 5)
		local es = {}
		for i = 1, 5 do es[i] = r.mob(50 + i, 6 * (i - 3), i == 3 and 6 or nil) end
		tick(r, 1, { keys = IN.ATTACK, who = 1 }); tick(r, 60)
		for i, e in ipairs(es) do
			check.eq(#hits(r, e), i == 3 and 2 or 4, n .. " Soras, enemy " .. i) -- (100 % once, then 40 % every 4 frames: three times)
			check.eq(e.gmod, 0, "KH2's numbers alone: no damage of GMod's beside them")
			if i ~= 3 then check.eq(r.hp(e), 1000 - 5 - 3 * 2) end
		end
		check.eq(r.K.MobOf(es[3]) == nil or r.cores.MobRun.state(r.K.MobOf(es[3])) ~= "on", true, "beaten")
		check.eq(r.players[1].nw2.kh2sora_drive ~= nil or r.players[1].kh2sora_drive ~= nil, true); check.eq(r.players[1].kh2sora_drive.pts > 0, true, "the gauge fills")
		check.eq(#logs(r, "MOB hit"), 18)
		clean(r)
	end
end)

check.run("killed by the first of two hits of one tick: the second meets nobody, and fills no gauge", function()
	local r = world({ win = { { 5, 6, 1, 1, 100 }, { 6, 7, 2, 1, 40 } } }) -- (both in one step of the mover)
	tick(r, 5)
	local e = r.mob(55, 0, 3)
	tick(r, 1, { keys = IN.ATTACK }); tick(r, 40)
	check.eq(#hits(r, e), 1); check.eq(#logs(r, "MOB beaten test by=1"), 1); check.eq(#logs(r, "DRIVE gain"), 1)
	clean(r)
end)

check.run("two Soras strike one enemy in the same tick, the first kills it: the second hits the air", function()
	local r = world({ players = 2 })
	r.players[2].pos = V(0, 12, 0)
	tick(r, 5)
	local e = r.mob(55, 6, 1)
	tick(r, 1, { keys = IN.ATTACK }); tick(r, 80)
	check.eq(#hits(r, e), 1); check.eq(r.told[#r.told][1], "KH2Sora.MobGone"); check.eq(r.told[#r.told][4], r.players[1])
	clean(r)
end)

check.run("a killed one is no target in the same tick, nor one that is not there yet or leaves; it is again nobody's for lock-on, shots and stance", function()
	local r = world()
	local p = r.players[1]
	tick(r, 5)
	local a = r.mob(80, 0)
	tick(r, 1)
	check.eq(r.K.IsDead(a), false); check.eq(r.K.TargetRow(p, a).kind, "boss"); check.eq(#(r.K.TargetCands(p, p.pos)), 1)
	r.K.BossTakeHit(a, p, { power = 1e6 }, nil, 0, nil, 0, 1)
	check.eq(r.K.IsDead(a), true, "before its next frame"); check.eq(r.K.TargetRow(p, a), nil); check.eq(#(r.K.TargetCands(p, p.pos, a)), 0); check.eq(r.K.HitKind(p, a), nil)
	local b = r.K.MobSpawn("test", V(80, 0, 0), 180, p, { delay = 1 })
	check.eq(r.K.IsDead(b), true, "not there yet"); check.eq(r.K.TargetRow(p, b), nil)
	local c = r.mob(80, 40); tick(r, 1); r.K.MobRemove(c, "leave"); check.eq(r.K.TargetRow(p, c), nil)
	check.eq(r.K.IsDead(c), true)
end)

check.run("a crowbar in a combo: the weapon's own damage, on every difficulty the same, with KH2's reaction", function()
	for _, d in ipairs({ 1, 3 }) do
		local r = world({ cv = { kh2sora_enemy_difficulty = d } })
		local bar = { valid = true, GetClass = function() return "weapon_crowbar" end, EmitSound = function() end, GetWeaponWorldModel = function() return "" end, GetModel = function() return "" end,
			EntIndex = function() return 90 end }
		r.players[1].GetActiveWeapon = function() return bar end
		r.K.WeaponKind, r.K.ComboWeapon, r.K.WeaponInfo = function() return "melee" end, function() return true end, function() return {} end
		tick(r, 5)
		local e = r.mob(50, 0)
		tick(r, 1, { keys = IN.ATTACK }); tick(r, 60)
		check.eq(#hits(r, e) > 0, true)
		check.eq(r.hp(e), 1000 - 10 * #hits(r, e), "10 a hit"); check.eq(#logs(r, "BOSS hurt slot=1"), 1)
		clean(r)
	end
end)

check.run("out of its script's reach (flag 3, a Shadow flat on the floor): not hit, no gauge, nothing used up; it comes up in the middle of the swing and is hit", function()
	local r = world()
	tick(r, 5)
	local e = r.mob(55, 0)
	local o = r.K.MobOf(e).run.boss
	r.cores.BossObj.set_flag(o, 3)
	tick(r, 1, { keys = IN.ATTACK }); tick(r, 8)
	check.eq(#hits(r, e), 0); check.eq(#logs(r, "DRIVE gain"), 0)
	e:TakeDamageInfo({ GetAttacker = function() return r.players[1] end, GetDamage = function() return 50 end }); check.eq(r.hp(e), 1000, "nor by a gun")
	check.eq(r.K.IsDead(e), false, "an enemy all the same")
	r.cores.BossObj.reset_flag(o, 3)
	tick(r, 40)
	check.eq(#hits(r, e) > 0, true); check.eq(r.hp(e) < 1000, true)
	clean(r)
end)

-- ---------------------------------------------------------------- spells
check.run("Fire round him and Thunder on five: KH2's Magic numbers, on Standard and on Critical", function()
	for _, d in ipairs({ 1, 3 }) do
		for _, slot in ipairs({ FIRE, THUNDER }) do
			local r = world({ cv = { kh2sora_enemy_difficulty = d } })
			tick(r, 5)
			local es = {}
			for i = 1, 5 do es[i] = slot == FIRE and r.mob(60 * math.cos(i * 1.25), 60 * math.sin(i * 1.25)) or r.mob(150 + 8 * i, 0) end
			press(r.players[1], slot)
			tick(r, 150)
			local power = slot == FIRE and 50 or 250
			for i, e in ipairs(es) do
				local l = hits(r, e)
				check.eq(#l > 0, true, (slot == FIRE and "Fire " or "Thunder ") .. i); check.eq(e.gmod, 0)
				if slot == THUNDER then check.eq(#l, 1); check.eq(r.hp(e), 1000 - up(math.ceil(power * 7 / 100), d)) end
			end
			check.eq(#logs(r, "dmg=" .. up(math.ceil(power * 7 / 100), d) .. " ") > 0, true, "difficulty " .. d)
			clean(r)
		end
	end
end)

check.run("Magnet: they whirl round its middle in KH2's own motion, off the floor; then they fall, land and go on; one, four, eight Soras", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local r = world({ players = n })
		local M = require("kh2sora.core.movemath")
		tick(r, 5)
		local es = {}
		for i = 1, 5 do es[i] = r.mob(45 * math.cos(i * 1.25), 45 * math.sin(i * 1.25)) end
		press(r.players[1], MAGNET)
		tick(r, 170)
		local o = r.K.SpellList()[1]
		check.eq(o and o.kind, "magnet", "it still pulls")
		local c = require("kh2sora.core.spells").unpack(r.players[1].nw2.kh2sora_spell1).pos
		for i, e in ipairs(es) do
			local b = r.K.MobOf(e).run.boss
			check.eq(b.motion.slot == 20 or b.motion.slot == 21, true, "KH2's motion of it: " .. b.motion.slot)
			local k = M.from_gmod(e.pos.x, e.pos.y, e.pos.z)
			local d = math.sqrt((k.x - c.x) ^ 2 + (k.y + r.row.ph - c.y) ^ 2 + (k.z - c.z) ^ 2)
			check.eq(d > 35 and d < 130, true, "at its hold radius: " .. d); check.eq(e.pos.z > 0.5, true, "off the floor: " .. e.pos.z)
			check.eq(#hits(r, e), 1); check.eq(r.hp(e), 1000 - 7)
		end
		tick(r, 75)
		check.eq(#r.K.SpellList(), 0)
		tick(r, 90)
		for _, e in ipairs(es) do
			local b = r.K.MobOf(e).run.boss
			check.near(e.pos.z, 0, 0.1, "on the floor"); check.eq(b.motion.slot, 0); check.eq(b.flying, nil); check.eq(b.air, false)
		end
		clean(r)
	end
end)

check.run("Magnet: an enemy whose pattern forbids it stays where it is; one that is out of KH2's reach too", function()
	local r = world({ def = { patn = { [18] = { [6] = 0 } }, patn_order = { 18 } } })
	tick(r, 5)
	local a, b = r.mob(80, 0), r.mob(40, 40)
	r.K.MobOf(a).run.boss.patterns = 2 ^ 18
	tick(r, 1)
	press(r.players[1], MAGNET)
	tick(r, 80)
	check.near(a.pos.x, 80, 0.01); check.eq(a.pos.z, 0); check.eq(#hits(r, a), 1, "it is hit all the same"); check.eq(r.K.MobOf(a).run.boss.motion.slot ~= 20, true)
	check.eq(b.pos.z > 5, true, "the other one is held")
	clean(r)
end)

check.run("Magnet cut short (its caster dies, leaves, the feature goes): they are let go; one killed in it goes its own way", function()
	for _, how in ipairs({ "dies", "leaves", "off", "killed", "removed" }) do
		local r = world({ players = 2 })
		local p = r.players[1]
		tick(r, 5)
		local e = r.mob(80, 0)
		press(p, MAGNET)
		tick(r, 80)
		check.eq(e.pos.z > 5, true, how .. " held")
		if how == "dies" then p.alive = false elseif how == "leaves" then p.valid = false; table.remove(r.all, 1); r.hooks["PlayerDisconnected/kh2sora_magic"](p)
		elseif how == "off" then r:set("kh2sora_feature_magic2", 0) elseif how == "removed" then r.K.MobRemove(e, "now")
		else r.K.BossTakeHit(e, r.players[2], { power = 1e6 }, nil, 0, nil, 0, 1) end
		tick(r, how == "killed" and 40 or 120)
		if how == "killed" or how == "removed" then check.eq(e.valid, false, how) else check.near(e.pos.z, 0, 0.1, how); check.eq(r.K.MobOf(e).run.boss.motion.slot, 0, how) end
		clean(r)
	end
end)

check.run("Reflect: an enemy's hit on the barrier counts, and its burst hits everyone round him", function()
	local r = world()
	local p = r.players[1]
	p.TakeDamageInfo = function(s, d) s.taken = not r.hooks["EntityTakeDamage/kh2sora_hurt"](s, d) end
	tick(r, 5)
	local a, b = r.mob(50, 0), r.mob(-50, 0)
	press(p, REFLECT); tick(r, 4)
	r.K.MobAttack(r.K.MobFight(a), { id = 1, row = 1, r = { handle = 1, atkp_row = 1, sub = 0, flags = 0, reflecter = 0 } })
	check.eq(p.taken, false, "no damage"); check.eq(#logs(r, "REFLECT block"), 1)
	tick(r, 110)
	check.eq(#logs(r, "REFLECT burst"), 1); check.eq(#hits(r, a) > 0, true); check.eq(#hits(r, b) > 0, true)
	clean(r)
end)

-- ---------------------------------------------------------------- Master Form's whirl, Wisdom's shots, the Limits
check.run("a swing's catch (reaction 5: Master Form, Magnet Burst) holds it round him while the attack is there", function()
	local r = world({ win = { { 5, 30, 3, 1, 0 } } })
	tick(r, 5)
	local e = r.mob(60, 0)
	tick(r, 1, { keys = IN.ATTACK }); tick(r, 20)
	local b = r.K.MobOf(e).run.boss
	check.eq(b.motion.slot == 20 or b.motion.slot == 21, true, "slot " .. b.motion.slot); check.eq(b.flying ~= nil, true); check.eq(r.hp(e), 1000, "no Power, no damage")
	tick(r, 120)
	check.eq(b.motion.slot, 0); check.near(e.pos.z, 0, 0.1); check.eq(b.flying, nil)
	clean(r)
end)

check.run("Wisdom Form's shots hit it: Magic, each once, Standard and Critical", function()
	for _, d in ipairs({ 1, 3 }) do
		local r = world({ cv = { kh2sora_enemy_difficulty = d } })
		local p = r.players[1]
		tick(r, 5); into(r, p, 2)
		local e = r.mob(p.pos.x + 200, p.pos.y)
		tick(r, 1); tick(r, 1, { keys = IN.ATTACK }); tick(r, 90)
		local l = hits(r, e)
		check.eq(#l > 0, true); check.eq(#l, #logs(r, "SHOT end .*why=hit"))
		local want = 0
		for _, x in ipairs(l) do
			local pw = r.K.FormGen[2].shot[256 * tonumber(x:match("sub=(%d+)"))].power
			want = want + up(math.ceil(pw * 7 / 100), d)
		end
		check.eq(r.hp(e), 1000 - want); check.eq(e.gmod, 0)
		clean(r)
	end
end)

check.run("Strike Raid, Judgment, Ragnarok's shots and Sonic Rave hit it; the raid gives him HP; Standard and Critical", function()
	for _, d in ipairs({ 1, 3 }) do
		local r = world({ cv = { kh2sora_enemy_difficulty = d } })
		local p = r.players[1]
		tick(r, 5); into(r, p, 3)
		local e, f = r.mob(p.pos.x + 200, p.pos.y + 10), r.mob(p.pos.x + 300, p.pos.y - 10)
		p.health = 5
		tick(r, 1)
		check.eq(r.K.DriveRequest(p, 3, Limit.id_of("strike_raid"), "t"), true)
		check.eq(to(r, p, "k423", 4), true)
		check.eq(#hits(r, e), 1); check.eq(#hits(r, f), 1); check.eq(#logs(r, "^HIT .*atkp=1866"), 2); check.eq(p.health, 21 > 20 and 20 or 21, "8 HP for each")
		local str = 5 + (require("kh2sora.core.forms").DEFS[3].str or 0)
		check.eq(#logs(r, "MOB hit test by=1 dmg=" .. up(200 * 5 / 100, d) .. " "), 2, "Strength " .. str)
		for _ = 1, 400 do -- (the finish command: Judgment)
			if atkOf(p) == "k422" then break end
			tick(r, 1, { keys = r.n % 6 == 0 and IN.GRENADE1 or 0 })
		end
		tick(r, 90)
		check.eq(#logs(r, "LSHOT spawn .*kind=judgment"), 1); check.eq(#logs(r, "^HIT .*atkp=1867") > 0, true, "Judgment")
		check.eq(#logs(r, "MOB hit test by=1 dmg=" .. up(500 * 5 / 100, d) .. " "), #logs(r, "^HIT .*atkp=1867"))
		clean(r)
	end
	local r = world()
	local p = r.players[1]
	tick(r, 5); into(r, p, 3)
	local e = r.mob(p.pos.x + 90, p.pos.y)
	tick(r, 1)
	r.K.DriveRequest(p, 3, Limit.id_of("sonic_rave"), "t"); to(r, p, "k401", 40)
	check.eq(#logs(r, "HIT .*atkp=1878"), 1)
	r = world(); p = r.players[1]
	tick(r, 5); into(r, p, 3)
	e = r.mob(p.pos.x + 200, p.pos.y)
	tick(r, 1)
	r.K.DriveRequest(p, 3, Limit.id_of("ragnarok"), "t"); p.GetAutoTarget = function() return e end
	check.eq(to(r, p, "k435", 83), true)
	p:SetKS_rc_latch(true); tick(r, 200)
	check.eq(#logs(r, "HIT .*atkp=1862") > 5, true, "the shots: " .. #logs(r, "HIT .*atkp=1862"))
	clean(r)
end)

-- ---------------------------------------------------------------- his battle stance
check.run("battle stance: an enemy near counts, also while nobody may lock on to it (KH2 counts the team); a beaten one does not", function()
	local r = world()
	local p = r.players[1]
	tick(r, 60)
	check.eq(p:GetKS_bmode(), 0)
	local e = r.mob(300, 0)
	r.cores.BossObj.set_flag(r.K.MobOf(e).run.boss, 5)
	tick(r, 60)
	check.eq(r.K.TargetRow(p, e), nil, "not to be locked on to"); check.eq(p:GetKS_bmode(), 1)
	r.K.BossTakeHit(e, p, { power = 1e6 }, nil, 0, nil, 0, 1)
	tick(r, 140)
	check.eq(p:GetKS_bmode(), 0)
	clean(r)
end)

-- ---------------------------------------------------------------- its own guard (core/mobguard.lua; Large Body's belly) and one that flies
-- up(e): a ball of 95 cm at its middle, before it (core/bossobj.lua guards, a stand-in with the plan's shape)
local function belly(r, down)
	r.cores = r.cores or r.K.BossShare.load()
	r.cores.BossObj.guards = function(o)
		if down and down(o) then return {} end
		return { { x = o.pos.x + math.sin(o.dir) * 30, y = o.pos.y - 100, z = o.pos.z + math.cos(o.dir) * 30, r = 95, h = 95, group = 7, atkp = 210 } }
	end
end
local function guardWorld(o)
	local r = world(o)
	tick(r, 5)
	belly(r)
	return r
end
local function spare(f) -- (the cores may be shared by the worlds: no guard is left behind)
	return function() local ok, err = pcall(f); require("kh2sora.core.bossobj").guards = nil; if not ok then error(err, 0) end end
end
local function done(r) r.cores.BossObj.guards = nil; clean(r) end

check.run("a swing at the front of its guard: no damage, no gauge, no hit sound; he bounces off once and that attack meets nobody else; the others beside it are hit as ever", spare(function()
	for _, af in ipairs({ 1, 0 }) do
		local r = guardWorld({ cv = { kh2sora_feature_airfinish = af } })
		local p, rang = r.players[1], 0
		r.K.SoundSrv = setmetatable({ hit = function() rang = rang + 1 end }, { __index = function() return function() end end })
		local e = r.mob(70, 0)
		local seq = p.GetHitSeq and p:GetHitSeq() or 0
		tick(r, 1, { keys = IN.ATTACK }); tick(r, 60)
		check.eq(r.hp(e), 1000); check.eq(#logs(r, "DRIVE gain"), 0); check.eq(rang, 0); check.eq(#logs(r, "MOB hit"), 0)
		check.eq(#logs(r, "guard=rebound"), 1, "airfinish " .. af .. ": " .. table.concat(logs(r, "guard="), " | "))
		check.eq(p:GetHitSeq() - seq, 1)
		done(r)
	end
end))

check.run("two of them side by side, the guard of one: the attack that bounced hits neither from then on; without a guard both are hit", spare(function()
	local r = guardWorld()
	local a, b = r.mob(70, 10), r.mob(70, -10)
	local ob = r.K.MobOf(b).run.boss
	local was = r.cores.BossObj.guards
	r.cores.BossObj.guards = function(o) return o == ob and {} or was(o) end
	tick(r, 1, { keys = IN.ATTACK }); tick(r, 60)
	check.eq(r.hp(a), 1000); check.eq(r.hp(b), 1000, table.concat(logs(r, "^HIT"), " | "))
	done(r)
	r = world(); tick(r, 5)
	a, b = r.mob(70, 10), r.mob(70, -10)
	tick(r, 1, { keys = IN.ATTACK }); tick(r, 60)
	check.eq(r.hp(a) < 1000 and r.hp(b) < 1000, true); check.eq(r.players[1].kh2sora_bounced, nil)
	clean(r)
end))

check.run("from behind, or with the guard down, or with a finisher of Type 1, it is hit; a row that goes on (RefactSelf 2) only sparks", spare(function()
	local function swing(set, atk)
		local r = guardWorld()
		if atk then
			local rows = r.K.CombatGen.atkp
			for i = 1, 2 do local w = rows[i]; rows[i] = setmetatable(atk, { __index = w }) end
		end
		local e = r.mob(70, 0)
		set(r, e)
		tick(r, 1, { keys = IN.ATTACK }); tick(r, 60)
		local hp, n, seq = r.hp(e), #logs(r, "guard="), r.players[1]:GetHitSeq()
		done(r)
		return hp, n, seq
	end
	local hp, n = swing(function(r) -- (its script turns to him all the time: so its face is turned here)
		local was = r.K.MobGuards
		r.K.MobGuards = function(...) local g = was(...); check.near(g.face.x, -1, 0.05, "it faces him"); g.face = { x = -g.face.x, y = -g.face.y }; return g end
	end)
	check.eq(hp < 1000, true, "behind"); check.eq(n, 0)
	hp, n = swing(function(r) r.cores.BossObj.guards = function() return {} end end)
	check.eq(hp < 1000, true, "down"); check.eq(n, 0)
	hp, n = swing(function() end, { type = 1 })
	check.eq(hp < 1000, true, "Type 1"); check.eq(n, 0)
	local seq
	hp, n, seq = swing(function() end, { type = 0, refself = 2 })
	check.eq(hp, 1000, "goes on"); check.eq(n > 1, true, "each window meets it"); check.eq(seq, 0)
end))

check.run("what a stopped swing shows: the guard's own element at the ball's rim toward the blade (EXE), and system.13 only beside a row that goes on", spare(function()
	for _, c in ipairs({ { 0, 0 }, { 2, 1 } }) do
		local r = guardWorld()
		local rows = r.K.CombatGen.atkp
		for i = 1, 2 do rows[i] = setmetatable({ type = 0, refself = c[1] }, { __index = rows[i] }) end
		r.def.tables.atkp[210] = { power = 0, react = 0, type = 2, effect = 4, refself = 2 }
		local e, p = r.mob(70, 0), r.players[1]
		local Net, met = r.cores.BossFxNet, {}
		local was = Net.record
		Net.record = function(ev, ...) if ev[1] == "hit" then met[#met + 1] = ev end return was(ev, ...) end
		local seq = p:GetSparkSeq()
		tick(r, 1, { keys = IN.ATTACK }); tick(r, 60)
		Net.record = was
		check.eq(#met > 0, true, "it shows"); check.eq(met[1][2], Net.MET + 4)
		check.eq(met[1][3], r.K.MobOf(e).run.boss.handle, "at him")
		local ball = V(-30 * CM, 0, 100 * CM)
		check.near(math.sqrt((met[1][4] - ball.x) ^ 2 + (met[1][5] - ball.y) ^ 2 + (met[1][6] - ball.z) ^ 2), 95 * CM, 0.01, "on the rim")
		check.eq(met[1][4] < ball.x, true, "toward Sora"); check.eq(p:GetSparkSeq() > seq, c[2] == 1, "system.13, RefactSelf " .. c[1])
		done(r)
	end
end))

check.run("spells go through it: Thunder and Fire", spare(function()
	for _, slot in ipairs({ FIRE, THUNDER }) do
		local r = guardWorld()
		local e = r.mob(slot == FIRE and 60 or 150, 0)
		press(r.players[1], slot); tick(r, 150)
		check.eq(r.hp(e) < 1000, true, slot); done(r)
	end
end))

check.run("Magnet and one that flies: let go it flies on where it is, motion 0, no hop, no fall; caught again too. One that walks falls as ever; a hit its script is done with whirls nobody", function()
	for _, fly in ipairs({ true, false }) do
		local r = world()
		r.row.fly = fly or nil
		tick(r, 5)
		local e = r.mob(45, 0)
		local o = r.K.MobOf(e).run.boss
		if fly then o.pos.y = -100; r.cores.BossObj.fly(o, 0, 0, 0, 0, 0.9) end
		local z
		for i = 1, fly and 2 or 1 do
			r.K.MPFill(r.players[1], "dbg"); press(r.players[1], MAGNET)
			local seen
			for _ = 1, 260 do tick(r, 1); local f = r.K.MobFight(e); if f.caught then seen = true elseif seen then break end end
			check.eq(seen, true, "caught, time " .. i); check.eq(r.K.MobFight(e).caught, nil)
		end
		check.eq(o.flying ~= nil, fly); check.eq(o.motion.slot, fly and 0 or 4)
		z = e.pos.z
		tick(r, 120)
		if fly then check.eq(o.flying ~= nil and o.flying.k, 0.9, "its own way of flying"); check.near(e.pos.z, z, 25); check.eq(e.pos.z > 10, true) else check.near(e.pos.z, 0, 0.1) end
		clean(r)
	end
	local r = world(); tick(r, 5)
	local e = r.mob(45, 0)
	local R = r.cores.MobRun
	local was = R.hit
	R.hit = function(mob, ...) local out = was(mob, ...); mob.run.hit_done = true; return out end -- (core/bossrun.lua hit_boss says it after each hit)
	press(r.players[1], MAGNET); tick(r, 170)
	R.hit = was
	check.eq(#hits(r, e), 1); check.eq(r.K.MobFight(e).caught, nil); check.near(e.pos.z, 0, 0.1)
	clean(r)
end)

-- (KH2's whirl of one that walks is an action without the fly bit, EXE 0xE, so EXE throws it in an arc; the join's own fly took it for a flyer and it hung there)
check.run("a finisher in Magnet's whirl: one that walks is thrown in an arc, lands and goes on; one that flies flies on in its own way", function()
	for _, react in ipairs({ 4, 7 }) do for _, fly in ipairs({ false, true }) do
		local r = world()
		local p = r.players[1]
		r.row.fly = fly or nil
		tick(r, 5)
		local e = r.mob(45, 0)
		local o, f = r.K.MobOf(e).run.boss, r.K.MobFight(e)
		if fly then o.pos.y = -100; r.cores.BossObj.fly(o, 0, 0, 0, 0, 0.9) end
		press(p, MAGNET)
		for _ = 1, 170 do tick(r, 1); if f.caught then break end end
		tick(r, 30)
		local what = react .. (fly and " flies" or " walks")
		check.eq(f.caught ~= nil, true, what .. ": held"); check.eq(e.pos.z > 5, true)
		r.K.BossTakeHit(e, p, { power = 1, react = react, ks1 = 30, ks2 = 20 }, nil, 0, nil, 0, 1)
		tick(r, 1)
		check.eq(f.caught, nil, what .. ": out of the whirl"); check.eq(o.flying ~= nil, fly, what)
		tick(r, 300)
		check.eq(o.flying ~= nil and o.flying.k or nil, fly and 0.9 or nil, what)
		if fly then check.eq(e.pos.z > 10, true) else check.near(e.pos.z, 0, 0.1, what); check.eq(o.motion.slot, 0, what) end
		clean(r)
	end end
end)

-- ---------------------------------------------------------------- KH2's own scripts: KH2SORA_MOB_GEN = a folder of the build's gen tables (boss_shadow.lua, boss_dusk.lua)
local dir = os.getenv("KH2SORA_MOB_GEN")
if not dir then print("SKIP the real enemies (KH2SORA_MOB_GEN is not set)") else
	for _, kind in ipairs({ "shadow", "dusk", "soldier", "neoshadow" }) do
		local f = loadfile(dir .. "/boss_" .. kind .. ".lua")
		if not f then print("SKIP " .. kind .. " (no table)") else
			setfenv(f, {})
			local gen = f()
			check.run("real " .. kind .. ": a swing, Magnet, the fall, a kill in the whirl; its script goes on and ends itself", function()
				local r = world()
				local p = r.players[1]
				p.TakeDamageInfo = function() end
				r.K.MobRegister(kind, assert(require("kh2sora.core.mobgen").def(kind, gen)))
				tick(r, 5)
				local function put(x) local e = assert(r.K.MobSpawn(kind, V(x, 0, 0), 180, p, { level = 99 })); r.cores = r.cores or r.K.BossShare.load(); return e end
				local a, b = put(60), put(90)
				tick(r, 60)
				local pa = r.K.MobFight(a)
				local whirled, high = false, 0
				-- (a Shadow dives into the floor now and then, also while the spell is on its way, and is out of reach there: cast again till one has it)
				for _ = 1, 8 do
					for _ = 1, 600 do if r.K.HitKind(p, a) then break end tick(r, 1) end
					r.K.MPFill(p, "dbg"); p.pos = V(pa.frame[1] - 40, pa.frame[2], 0); p:SetStepPos(p.pos); p:SetStepPrev(p.pos); p:SetDrawPos(p.pos)
					press(p, MAGNET)
					for _ = 1, 170 do
						tick(r, 1)
						local o = r.K.MobOf(a) and r.K.MobOf(a).run.boss
						if o and pa.caught then whirled = whirled or o.motion.slot; high = math.max(high, a.pos.z) end
					end
					if whirled then break end
				end
				check.eq(whirled == 20 or whirled == 21, true); check.eq(high > 1, true)
				tick(r, 200)
				check.eq(r.K.MobOf(a) ~= nil, true); check.near(a.pos.z, 0, 60)
				check.eq(pa.caught, nil)
				local n = pa.run.frames
				tick(r, 60); check.eq(pa.run.frames > n, true)
				r.K.MPFill(p, "dbg"); p.pos = V(a.pos.x - 40, a.pos.y, 0); p:SetStepPos(p.pos); p:SetStepPrev(p.pos); p:SetDrawPos(p.pos)
				press(p, MAGNET); tick(r, 70)
				for _ = 1, 600 do -- (a Shadow flat on the floor cannot be hit: wait)
					if r.K.HitKind(p, a) then break end
					tick(r, 1)
				end
				r.K.BossTakeHit(a, p, { power = 1e6 }, nil, 0, nil, 0, 1)
				tick(r, 400)
				check.eq(a.valid, false, "gone by its own act")
				clean(r)
			end)
		end
	end
end
