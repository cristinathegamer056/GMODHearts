-- Hits both ways between players and Heartless or Nobodies (sv_mobhit.lua; plan 2026-12-26 heartless-nobodies, T4): guns, who beat it, who is hit and pushed, who is near.
-- Sora's own swings, spells, shots and Limits on it: tests/test_mob_swing.lua. Hand-made enemy, no KH2 data.
setfenv(1, require("lib.svboss_stub"))
cv.kh2sora_feature_enemies, cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "1", "1", "480", "-1", "1"
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.bit = require("bit")
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
gone = {}
_G.hook.Run = function(ev, ...) if ev == "PlayerShouldTakeDamage" then return true end gone[#gone + 1] = { ev, ... } end
local function human(p)
	p.health, p.armor = 100, 0
	p.IsFlagSet, p.GetObserverMode, p.InVehicle = function() return false end, function() return 0 end, function() return false end
	p.Health, p.Armor = function(s) return s.health end, function(s) return s.armor end
	p.SetVelocity = function(s, v) s.vel = v end
	local take = p.TakeDamageInfo
	p.TakeDamageInfo = function(s, d) take(s, d); if not s.god then s.health = s.health - d.dmg; if s.health <= 0 then s.alive = false end end end
	return p
end
human(p1); human(p2)
local create = _G.ents.Create
_G.ents.Create = function(c)
	local e = create(c)
	e.SetHealth, e.SetMaxHealth, e.SetNoDraw = function() end, function() end, function() end
	return e
end
include("kh2sora/sv_ring.lua")
for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobrc" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
local BossTest = require("kh2sora.core.bosstest")
local function kind(name, power, react, ks1, ks2)
	local def, row = BossTest.mob()
	def.motions, def.motions_exact, def.btl_bits = {}, true, 2
	for _, s in ipairs({ 0, 1, 4, 5, 10, 12, 14, 15, 16, 18, 20, 21 }) do def.motions[s] = { len = 40, loop_top = s == 0 and 0 or 40 } end
	def.patn, def.patn_order = { [5] = { [4] = 0 } }, { 5 } -- (a pattern that makes a light hit nothing)
	def.tables.atkp = { [1] = { power = power, react = react, ks1 = ks1, ks2 = ks2 } }
	KH2Sora.MobRegister(name, def, row)
end
kind("test", 10, 3, 100, 0); kind("blow", 10, 4, 150, 60); kind("soft", 10, 0, 0, 0)
local function tick(n) for _ = 1, n do now = now + 1 / 60; hooks["Tick/kh2sora_mobhit"](); hooks["Think/kh2sora_mob"]() end end
local function put(x, y, k) local e, why = KH2Sora.MobSpawn(k or "test", Vector(x, y, 0), 0, p1); assert(e, why); return e end
local function fresh()
	cbs.kh2sora_feature_enemies(nil, nil, "0"); gone, logs = {}, {}
	cv.kh2sora_hp_scale, cv.kh2sora_enemy_difficulty = "1", "1"
	for _, p in ipairs(players) do p.hurt, p.health, p.alive, p.vel, p.sora, p.god = {}, 100, true, nil, true, nil end
	tick(40)
end
local function hp(e) return (KH2Sora.BossShare.load().MobRun.hp(KH2Sora.MobOf(e))) end
local function shot(by, n, inf) return { GetAttacker = function() return by end, GetInflictor = function() return inf or by end, GetDamage = function() return n end, GetDamageType = function() return 2 end } end
local function hit(id) return { id = id, row = 1, r = { handle = 1, atkp_row = 1, sub = 0, flags = 0, reflecter = 0 } } end
local prop = { IsPlayer = function() return false end }

check.run("a rocket, a bullet, a car, a thrown crate, a fire: HP by the health scale, at least 1, on every difficulty the same; who is behind it beat it", function()
	fresh()
	local car = { IsPlayer = prop.IsPlayer, IsVehicle = function() return true end, GetDriver = function() return p2 end }
	local crate = { IsPlayer = prop.IsPlayer, IsVehicle = function() return false end, GetPhysicsAttacker = function() return p2 end }
	for _, d in ipairs({ "0", "1", "3" }) do
		cv.kh2sora_enemy_difficulty = d
		local e = put(0, 0)
		e:OnTakeDamage(shot(p1, 150)); check.eq(hp(e), 850, "a rocket")
		cv.kh2sora_hp_scale = "5"
		e:OnTakeDamage(shot(p1, 12)); check.eq(hp(e), 848); e:OnTakeDamage(shot(p1, 0.4)); check.eq(hp(e), 847, "at least 1")
		e:OnTakeDamage(shot(prop, 50)); check.eq(hp(e), 837, "nobody's"); e:OnTakeDamage(shot(NULL, 5)); check.eq(hp(e), 836)
		cv.kh2sora_hp_scale = "1"
	end
	for i, by in ipairs({ p2, car, crate }) do
		local e = put(500, 0); e:OnTakeDamage(shot(by, 5000))
		check.eq(KH2Sora.MobFight(e).killer, p2, "way " .. i); gone = {}; tick(45); check.eq(gone[1][4], p2)
	end
	local e = put(500, 0); e:OnTakeDamage(shot(prop, 5000)); check.eq(KH2Sora.MobFight(e).killer, nil); tick(45); check.eq(e.removed, true)
end)

check.run("a shotgun: the pellets after the deadly one hit nobody; the first who killed it stays the one", function()
	fresh()
	local e = put(0, 0)
	for _ = 1, 4 do e:OnTakeDamage(shot(p1, 990)) end
	e:OnTakeDamage(shot(p2, 990))
	check.eq(KH2Sora.MobFight(e).killer, p1); check.eq(count("MOB beaten"), 1); check.eq(hp(e), 0)
end)

check.run("a gun makes it flinch, at most every 30 frames, without a push; a script's proof against light hits holds; a fire's ticks do not", function()
	fresh()
	local e = put(300, 0, "soft"); p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	tick(2)
	local o = KH2Sora.MobOf(e).run.boss
	for _ = 1, 25 do e:OnTakeDamage(shot(p1, 1)); tick(1) end
	check.eq(count("BOSS hurt slot=1"), 1); check.eq(o.knock or 0, 0)
	tick(6); e:OnTakeDamage(shot(p2, 1)); check.eq(count("BOSS hurt slot=1"), 2, "whoever it is")
	tick(40); e:OnTakeDamage(shot(prop, 1)); check.eq(count("BOSS hurt slot=1"), 2)
	o.patterns = 32; e:OnTakeDamage(shot(p1, 1)); check.eq(count("BOSS hurt slot=1"), 2, "proof")
end)

check.run("reaction command's blow that a player owns: it beat it by his hand", function()
	fresh()
	local e = put(0, 0)
	KH2Sora.MobFight(e).def.tables.atkp[7] = { power = 1e6, react = 0 }
	KH2Sora.MobOwnStrike(KH2Sora.MobFight(e), { id = 99, row = 7 })
	check.eq(KH2Sora.MobFight(e).killer, nil, "whom it does not know")
	KH2Sora.MobOwnStrike(KH2Sora.MobFight(e), { id = 1, row = 7 })
	check.eq(KH2Sora.MobFight(e).killer, p1)
end)

check.run("a player who is not Sora: plain damage and the push of the row, away from it; a blow lifts him; nobody whom nothing can hurt; no such push for Sora", function()
	fresh()
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	local e, b = put(60, 0), put(60, 0, "blow")
	p1.sora = false
	KH2Sora.MobFight(e).ply[1], KH2Sora.MobFight(e).ply[2], KH2Sora.MobFight(b).ply[1] = p1, p2, p1
	KH2Sora.MobAttack(KH2Sora.MobFight(e), hit(1))
	check.eq(p1.health < 100, true); check.eq(p1.vel.x > 0, true); check.eq(p1.vel.y, 0); check.eq(p1.vel.z, 0)
	KH2Sora.MobAttack(KH2Sora.MobFight(b), hit(1)); check.eq(p1.vel.z > 0, true)
	p1.vel, p1.god = nil, true
	KH2Sora.MobAttack(KH2Sora.MobFight(e), hit(1)); check.eq(p1.vel, nil, "god mode")
	KH2Sora.MobAttack(KH2Sora.MobFight(e), hit(2)); check.eq(p2.health < 100, true); check.eq(p2.vel, nil)
end)

check.run("who went into a boss's fight, fell or died since the tick began is not hit any more", function()
	fresh()
	local e = put(60, 0)
	local f = KH2Sora.MobFight(e); f.ply[1] = p1
	local was = KH2Sora.BossFighter
	KH2Sora.BossFighter = function(p) return p == p1 and "roxas" or nil end
	KH2Sora.MobAttack(f, hit(1)); e:OnTakeDamage(shot(p1, 10))
	KH2Sora.BossFighter = was
	check.eq(#p1.hurt, 0); check.eq(hp(e), 1000)
	p1.nw2.kh2sora_down = 5; KH2Sora.MobAttack(f, hit(1)); p1.nw2.kh2sora_down = nil
	p1.alive = false; KH2Sora.MobAttack(f, hit(1)); p1.alive = true
	check.eq(#p1.hurt, 0)
	KH2Sora.MobAttack(f, hit(1)); check.eq(#p1.hurt, 1)
end)

check.run("two in a duel are both attacked; so are one, four and eight", function()
	KH2Sora.DuelOpp, KH2Sora.DuelCanHit = function(p) return p == p1 and p2 or p == p2 and p1 or nil end, function() return true end
	for _, n in ipairs({ 1, 2, 4, 8 }) do
		while players[n + 1] do table.remove(players) end
		while #players < n do human(mkply(#players + 1, 0, 0)) end
		for i, p in ipairs(players) do p.pos = Vector(90 * math.cos(i * 0.8), 90 * math.sin(i * 0.8), 0) end
		if not players[2] and n > 1 then error("no second") end
		fresh()
		for i = 1, n do put(players[i].pos.x + 5, players[i].pos.y) end
		tick(260)
		for i, p in ipairs(players) do check.eq(#p.hurt > 0, true, n .. " players, player " .. i) end
	end
	KH2Sora.DuelOpp, KH2Sora.DuelCanHit = nil, nil
	while players[1] do table.remove(players) end
	players[1], players[2] = p1, p2
end)

check.run("MobNear: only those whose body is off their place, near him, and still there; the list's own ones once", function()
	fresh()
	p1.pos = Vector(100, 0, 0)
	local a, b, c, d, x = put(0, 0), put(50, 0), put(9000, 0), put(20, 50), put(-20, 50)
	tick(1)
	for _, e in ipairs({ b, c, d, x }) do KH2Sora.MobFight(e).body = { 0, 120, 0 } end
	KH2Sora.BossTakeHit(d, p1, { power = 1e6 }, nil, 0, nil, 0, 1)
	local l = KH2Sora.MobNear(p1, { prop, x })
	check.eq(#l, 3); check.eq(l[1], prop); check.eq(l[2], x); check.eq(l[3], b)
	local e = {}; KH2Sora.MobFight(b).body, KH2Sora.MobFight(x).body = nil, { 3, 0, 0 }
	check.eq(KH2Sora.MobNear(p1, e), e); check.eq(#e, 0)
	KH2Sora.MobFight(b).body = { 0, 120, 0 }; check.eq(#KH2Sora.BossNear(p1, {}), 1, "the swings ask through the bosses' door")
end)

check.run("a whirl whose attack's place breaks takes only that enemy; one immune to the element is not whirled", function()
	fresh()
	local a, b = put(0, 0), put(200, 0)
	KH2Sora.BossTakeHit(a, p1, { power = 1, react = 5 }, nil, 0, nil, 0, 1)
	local bad = false
	KH2Sora.MobCatch(a, { ks1 = 40, ks2 = 120 }, 3, function() if bad then error("no") end return Vector(0, 0, 80) end)
	tick(20); check.eq(a.pos.z > 0, true); check.eq(KH2Sora.MobFight(a).caught ~= nil, true)
	bad = true; tick(1); check.eq(a.removed, true); check.eq(b.removed, false); check.eq(count("MOB ERROR"), 1)
	local M = KH2Sora.BossShare.load()
	local run = KH2Sora.MobOf(b).run
	M.BossFight.poke8(run.vm, run.fight.sheet_addr + 0x1A8 + 5, 0)
	check.eq(KH2Sora.BossTakeHit(b, p1, { power = 100, react = 5, element = 5 }, nil, 0, nil, 0, 1), true); check.eq(hp(b), 1000)
	KH2Sora.MobCatch(b, { ks1 = 40, ks2 = 120 }, 3, function() return Vector(0, 0, 80) end)
	check.eq(KH2Sora.MobFight(b).caught, nil)
end)
