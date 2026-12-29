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
local function kind(name, power, react, ks1, ks2, seb)
	local def, row = BossTest.mob()
	def.motions, def.motions_exact, def.btl_bits = {}, true, 2
	for _, s in ipairs({ 0, 1, 4, 5, 10, 12, 14, 15, 16, 18, 20, 21 }) do def.motions[s] = { len = 40, loop_top = s == 0 and 0 or 40 } end
	def.patn, def.patn_order = { [5] = { [4] = 0 } }, { 5 } -- (a pattern that makes a light hit nothing)
	def.tables.atkp = { [1] = { power = power, react = react, ks1 = ks1, ks2 = ks2 } }
	def.seb = seb
	KH2Sora.MobRegister(name, def, row)
end
kind("loud", 10, 3, 100, 0, 777); kind("test", 10, 3, 100, 0); kind("blow", 10, 4, 150, 60); kind("soft", 10, 0, 0, 0)
local function tick(n) for _ = 1, n do now = now + 1 / 60; hooks["Tick/kh2sora_mobhit"](); hooks["Tick/kh2sora_mobattack"](); hooks["Think/kh2sora_mob"]() end end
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

check.run("a whirl's hit when its attack is over already: caught all the same, and free with the hop at the next step (a Neoshadow in its floating 205 hung in the air)", function()
	fresh()
	local a = put(0, 0)
	KH2Sora.BossTakeHit(a, p1, { power = 1, react = 5 }, nil, 0, nil, 0, 1)
	KH2Sora.MobCatch(a, { ks1 = 40, ks2 = 120 }, 3, function() return nil end)
	local f = KH2Sora.MobFight(a)
	check.eq(f.caught ~= nil, true, "caught"); check.eq(f.run.boss.motion.slot, 20)
	tick(1); check.eq(f.caught, nil, "free"); check.eq(f.run.boss.motion.slot, 4)
	tick(120); check.eq(f.run.boss.air, false, "down again"); check.eq(a.removed, false)
end)

-- ------------------------------------------------------------------ its own guard (core/mobguard.lua), a stand-in for core/bossobj.lua guards: 80 cm before it, 100 up
local Units = require("kh2sora.core.units")
local function u(cm) return Units.khcm_to_u(cm) end
local function guarded(f)
	local O = KH2Sora.BossShare.load().BossObj
	O.guards = function(o) return { { x = o.pos.x + math.sin(o.dir) * 40, y = o.pos.y - 100, z = o.pos.z + math.cos(o.dir) * 40, r = 60, h = 60, group = 7 } } end
	local ok, err = pcall(f)
	O.guards = nil
	if not ok then error(err, 0) end
end
local function gun(from, to, kind)
	local d = shot(p1, 50)
	d.GetDamageType = function() return kind or 2 end
	p1.GetShootPos = function() return from end
	d.GetDamagePosition = function() return to end
	return d
end
check.run("a guard on its body and a gun: from the front at the belly nothing; at the head, from the side, from behind, or an explosion: hit", function()
	guarded(function()
		fresh()
		p1.pos = Vector(45, 0, 0)
		local e = put(0, 0); tick(60) -- (it has turned to him)
		local z = u(100)
		local n = hp(e)
		local function at(from, to, k) local was = hp(e); e:OnTakeDamage(gun(from, to, k)); return was - hp(e) end
		check.eq(at(Vector(300, 0, z), Vector(16, 0, z)), 0, "the belly"); check.eq(at(Vector(300, 0, z), Vector(16, 0, z), 536870912), 0, "a shotgun")
		check.eq(at(Vector(300, 0, z), Vector(16, 0, z), 128), 0, "a crowbar"); check.eq(at(Vector(300, 0, u(175)), Vector(16, 0, u(175))), 50, "the head")
		check.eq(at(Vector(0, 300, z), Vector(0, 16, z)), 50, "from the side"); check.eq(at(Vector(-300, 0, z), Vector(-16, 0, z)), 50, "from behind")
		check.eq(at(Vector(300, 0, z), Vector(16, 0, z), 64), 50, "an explosion"); check.eq(at(Vector(300, 0, z), Vector(16, 0, z), 8), 50, "fire")
		check.eq(hp(e), n - 250)
	end)
	local e = put(500, 0); tick(5); check.eq(KH2Sora.MobGuards(e), nil, "the others have none")
end)

check.run("who is struck cries out with its own bank: 0 and 1 in turn, 2 and 3 for a blow that throws it; nothing for an attack without a reaction, an immune one, a prop", function()
	fresh()
	local e = put(300, 0, "loud"); p1.pos = Vector(100, 0, 0); tick(40)
	local S, heard = KH2Sora.BossShare, {}
	local real = S.queueFx
	S.queueFx = function(ent, run, evs, t) for _, v in ipairs(evs) do if v[1] == "se" and ent == e then heard[#heard + 1] = v[2] end end return real(ent, run, evs, t) end
	local function by(react) tick(2); return KH2Sora.MobTakeHit(e, p1, { power = 1, react = react }, 10) end
	for _, r in ipairs({ 1, 3, 5, 12, 0 }) do by(r) end
	check.eq(table.concat(heard, " "), "777000 777001 777000 777001")
	by(4); by(3); by(4)
	check.eq(table.concat(heard, " ", 5), "777002 777001 777002", "one count for both")
	e:OnTakeDamage(shot(prop, 1)); check.eq(#heard, 7)
	tick(40); e:OnTakeDamage(shot(p1, 1)); check.eq(heard[8], 777001, "a gun that makes it flinch")
	local run, peek8 = KH2Sora.MobOf(e).run, KH2Sora.BossShare.load().BossFight.peek8
	KH2Sora.BossShare.load().BossFight.peek8 = function(vm, at) return at == run.fight.sheet_addr + 0x1AE and 0 or peek8(vm, at) end
	by(3); check.eq(#heard, 8, "immune"); KH2Sora.BossShare.load().BossFight.peek8 = peek8
	KH2Sora.MobTakeHit(e, p1, { power = 1e6, react = 3 }, 10); check.eq(heard[9], 777000, "the last hit too")
	KH2Sora.MobTakeHit(e, p1, { power = 1, react = 3 }, 10); check.eq(#heard, 9, "it is beaten")
	S.queueFx = real
end)

check.run("who swings meets the guard that he saw: the entry of the history that his balls come from; without it the newest one where he saw it", function()
	guarded(function()
		fresh()
		p1.pos = Vector(45, 0, 0)
		local e = put(0, 0); tick(60)
		local f = KH2Sora.MobFight(e)
		local now = KH2Sora.MobGuards(e)
		check.near(now[1].z, u(100), 0.01); check.near(now[1].x, u(40), 0.2); check.near(now.face.x, 1, 0.01); check.near(now[1].r, u(60), 1e-6)
		local moved = KH2Sora.MobGuards(e, { place = Vector(50, 7, 0) })
		check.near(moved[1].x - now[1].x, 50, 1e-6); check.near(moved.at.y, 7, 1e-6)
		local old = f.hist[1]
		local seen = KH2Sora.MobGuards(e, { place = Vector(old.x, old.y, old.z), yaw = 90, seen = old })
		check.near(seen.face.y, 1, 1e-6)
		old.guards = nil
		check.eq(KH2Sora.MobGuards(e, { place = Vector(0, 0, 0), yaw = 0, seen = old }), nil, "it was down then")
	end)
end)

check.run("an attack that its script makes for a player: every enemy in reach once, by its row; not one above, not one too far, not its guard's front; an unknown row does nothing", function()
	kind("duel", 10, 3, 100, 0)
	KH2Sora.BossShare.load()
	fresh()
	p1.pos = Vector(120, 0, 0)
	local a, b, c, d = put(0, 0, "duel"), put(60, 40), put(u(700), 0), put(-60, 40)
	tick(3)
	local f = KH2Sora.MobFight(a)
	f.def.tables.atkp[619] = { power = 1000, react = 4, ks1 = 20, ks2 = 0, type = 0, refself = 2 }
	local o = f.run.boss
	KH2Sora.MobFight(d).run.boss.pos.y = -400; tick(1); d.pos = Vector(-60, 40, u(400))
	local was = { hp(a), hp(b), hp(c), hp(d) }
	KH2Sora.MobScriptAttack(f, p1, { "pattack", 619, 450, o.pos.x, o.pos.y - 100, o.pos.z })
	check.eq(hp(a) < was[1], true); check.eq(hp(b), hp(a), "the same blow"); check.eq(hp(c), was[3], "too far"); check.eq(hp(d), was[4], "above")
	check.eq(count("MOB hit"), 2)
	KH2Sora.MobScriptAttack(f, p1, { "pattack", 5, 450, o.pos.x, o.pos.y, o.pos.z }); check.eq(count("MOB hit"), 2); check.eq(count("no attack row"), 1)
	KH2Sora.MobScriptAttack(f, NULL, { "pattack", 619, 450, o.pos.x, o.pos.y, o.pos.z }); check.eq(count("MOB hit"), 2)
	guarded(function()
		tick(2)
		KH2Sora.MobScriptAttack(f, p1, { "pattack", 619, 450, o.pos.x, o.pos.y - 100, o.pos.z })
		check.eq(count("MOB hit"), 2, "a blow of Type 0 stops at the guard of one that faces him")
	end)
end)

check.run("whom such an attack meets, the maker's script hears of: its hit callback for each, with the middle of its body (the flash of the duel's blow, M_EX910.bdx 1494)", function()
	kind("duel", 10, 3, 100, 0)
	local M = KH2Sora.BossShare.load()
	fresh()
	p1.pos = Vector(120, 0, 0)
	local a, b = put(0, 0, "duel"), put(60, 40)
	tick(3)
	local f, got, real = KH2Sora.MobFight(a), {}, M.BossRun.struck
	f.def.tables.atkp[619] = { power = 1, react = 0, type = 1, refself = 2 }
	local o, r = f.run.boss, { handle = 777, flags = 0x100 }
	f.run.fight.attacks[777] = r
	M.BossRun.struck = function(run, at, own, x, y, z) got[#got + 1] = { run, at, own, x, y, z } end
	KH2Sora.MobScriptAttack(f, p1, { "pattack", 619, 450, o.pos.x, o.pos.y - 100, o.pos.z, handle = 777 })
	KH2Sora.MobScriptAttack(f, p1, { "pattack", 619, 450, o.pos.x, o.pos.y - 100, o.pos.z }) -- (without its attack: nobody to tell)
	M.BossRun.struck = real
	check.eq(#got, 2, "each enemy once")
	if got[2][3] then got[1], got[2] = got[2], got[1] end
	check.eq(got[1][1], f.run); check.eq(got[1][2], r); check.eq(got[1][3], true, "itself"); check.eq(got[2][3], false, "the other")
	check.near(got[1][4], o.pos.x, 1); check.near(got[1][5], o.pos.y - (f.def.mob.ph or 0), 1, "its middle")
	check.eq(math.abs(got[2][4] - got[1][4]) + math.abs(got[2][6] - got[1][6]) > 20, true, "where the other one stands")
end)

check.run("such an attack that grows: from its first size to its last in its frames, as KH2's does; each enemy once, when it reaches it; also after its maker is gone", function()
	kind("duel", 10, 3, 100, 0)
	KH2Sora.BossShare.load()
	fresh()
	p1.pos = Vector(120, 0, 0)
	local a, b, c = put(0, 0, "duel"), put(u(300), 0), put(0, u(700))
	tick(3)
	local f = KH2Sora.MobFight(a)
	f.def.tables.atkp[619] = { power = 1, react = 0, type = 1, refself = 2 }
	local o = f.run.boss
	local wa, wb, wc = hp(a), hp(b), hp(c)
	KH2Sora.MobScriptAttack(f, p1, { "pattack", 619, 450, o.pos.x, o.pos.y - 100, o.pos.z, 50, frames = 36, r0 = 10, h0 = 50 })
	tick(1); check.eq(hp(a) < wa, true, "it stands in the middle"); check.eq(hp(b), wb, "not there yet")
	local got = hp(a)
	KH2Sora.MobRemove(a, "now"); tick(6); check.eq(hp(b), wb)
	tick(28); check.eq(hp(b), wb - (wa - got)); local n = count("MOB hit")
	tick(20); check.eq(count("MOB hit"), n, "once"); check.eq(hp(c), wc, "too far")
end)
check.run("a Keyblade that guards in a hold (DATA atkp of Type 2: 122, 162) strikes no enemy; the Soldier's Cyclone is left as it was", function()
	local M = KH2Sora.BossShare.load()
	fresh()
	local a, b = put(0, 0), put(60, 0); p1.pos = Vector(120, 0, 0); tick(3)
	local f = KH2Sora.MobFight(a)
	f.def.tables.atkp[162] = { power = 0, react = 0, type = 2, refself = 2 }
	local held, hits, name = M.BossRun.blade_held, M.BossRun.capture_hits, f.def.name
	M.BossRun.blade_held = function() return true end
	M.BossRun.capture_hits = function() return { { id = p1:UserID(), row = 162, sub = 0, pos = { 0, 0, 0 }, ball = 0 } } end
	f.ply[p1:UserID()] = p1
	local n = count("MOB hit")
	KH2Sora.MobBlades(f); check.eq(count("MOB hit"), n)
	f.def.name = "soldier"; KH2Sora.MobBlades(f); check.eq(count("MOB hit") > n, true)
	f.def.name, M.BossRun.blade_held, M.BossRun.capture_hits = name, held, hits
end)

check.run("what a held player hits with: his Keyblade shows its own spark, an enemy that he swings (Bat Cry) what its own file has, on the struck one", function()
	local M, S = KH2Sora.BossShare.load(), KH2Sora.BossShare
	fresh()
	local a, b = put(0, 0), put(60, 0); p1.pos = Vector(120, 0, 0); tick(3)
	local f = KH2Sora.MobFight(a)
	f.def.tables.atkp[377] = { power = 1, react = 0, type = 1, refself = 2, effect = 2, flags = 32, sound = -1 }
	local held, hits, srv, real, own = M.BossRun.blade_held, M.BossRun.capture_hits, KH2Sora.SoundSrv, S.queueFx, nil
	local key, seen = 0, {}
	KH2Sora.SoundSrv = { hit = function(_, row) if row.effect == 2 then key = key + 1 end end }
	S.queueFx = function(ent, run, evs, t, x) for _, v in ipairs(evs) do if v[1] == "hit" then seen[#seen + 1] = { ent, v[2], M.BossFxNet.record(v, t, 0, function(h) return h == run.boss.handle and ent:EntIndex() or h:EntIndex() end) } end end end
	M.BossRun.blade_held = function() return true end
	M.BossRun.capture_hits = function(_, _, who) return who == b and { { id = p1:UserID(), row = 377, sub = 0, pos = { 0, 0, 0 }, ball = 1, own = own } } or {} end
	f.ply[p1:UserID()] = p1
	KH2Sora.MobBlades(f); check.eq(key, 1, "the Keyblade's"); check.eq(#seen, 0)
	own = true
	KH2Sora.MobBlades(f); check.eq(key, 1, "not the Keyblade's"); check.eq(#seen, 1)
	if seen[1] then check.eq(seen[1][1], a, "the file of the one he swings"); check.eq(seen[1][2], 2); check.eq(seen[1][3].ent, b:EntIndex(), "on the struck one") end
	M.BossRun.blade_held, M.BossRun.capture_hits, KH2Sora.SoundSrv, S.queueFx = held, hits, srv, real
end)

check.run("its act hears that an attack of its own struck somebody, once a hit; not one that was blocked", function()
	fresh()
	p1.pos = Vector(100, 0, 0)
	local e = put(0, 0); tick(2)
	local O, n, who = KH2Sora.BossShare.load().BossObj, 0, nil
	O.struck = function(o, by) n = n + 1; who = by; check.eq(o, KH2Sora.MobOf(e).run.boss) end
	KH2Sora.MobAttack(KH2Sora.MobFight(e), hit(1))
	check.eq(n, 1); check.eq(who ~= nil, true)
	p1.TakeDamageInfo, KH2Sora.wasT = function(s) KH2Sora.BossAtk.blocked = "window" end, p1.TakeDamageInfo
	KH2Sora.MobAttack(KH2Sora.MobFight(e), hit(1)); check.eq(n, 1)
	p1.TakeDamageInfo, KH2Sora.wasT, O.struck = KH2Sora.wasT, nil, nil
end)

check.run("its weight changes no knock-back: a light one and a heavy one get the same push from the same hit", function()
	fresh()
	local got = {}
	for i, w in ipairs({ 10, 500 }) do
		kind("w" .. w, 10, 3, 100, 0)
		p1.pos = Vector(1000 * i + 100, 0, 0)
		local e = put(1000 * i, 0, "w" .. w); tick(2)
		KH2Sora.MobFight(e).def.mob.w = w
		KH2Sora.BossTakeHit(e, p1, { power = 1, react = 3, ks1 = 100, ks2 = 0 }, nil, 0, nil, 0, 1)
		local o = KH2Sora.MobOf(e).run.boss
		got[i] = o.knock or 0
	end
	check.eq(got[1] > 0, true); check.eq(got[1], got[2])
end)

check.run("one that flies and strikes a barrier (Reflect) or a Guard staggers in its reflected motion and stays in the air", function()
	kind("bat", 10, 3, 100, 0)
	for _, how in ipairs({ "barrier", "window" }) do
		fresh()
		p1.pos = Vector(60, 0, u(200)) -- (its script flies to him)
		local e = put(0, 0, "bat")
		local f = KH2Sora.MobFight(e)
		f.def.motions[140] = { len = 30, loop_top = 30 }
		f.def.tables.atkp[21] = { power = 100, react = 3, ks1 = 0, ks2 = 0, type = 0, refself = 0, refmotion = 140 }
		local o = f.run.boss
		o.pos.y = -200; KH2Sora.BossShare.load().BossObj.fly(o, 0, 0, 0, 0, 0.9); tick(2)
		p1.TakeDamageInfo, KH2Sora.wasT = function() KH2Sora.BossAtk.blocked = how end, p1.TakeDamageInfo
		KH2Sora.MobAttack(f, { id = 1, row = 21, r = { handle = 1, atkp_row = 21, sub = 0, flags = 0, reflecter = 0, motion = true, mn = o.motion.n, key = "m1:w1", g = 0 } })
		p1.TakeDamageInfo, KH2Sora.wasT = KH2Sora.wasT, nil
		check.eq(o.motion.slot, 140, how); check.eq(o.flying ~= nil, true)
		tick(60)
		check.eq(o.flying ~= nil, true); check.eq(o.pos.y < -150, true, "it did not fall: " .. o.pos.y); check.eq(o.motion.slot ~= 140, true)
	end
end)
