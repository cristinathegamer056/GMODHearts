-- Heartless and Nobodies on the server (sv_mob.lua, entities/kh2sora_mob.lua) with the hand-made script (core/bosstest.lua). No KH2 data.
setfenv(1, require("lib.svboss_stub"))
cv.kh2sora_feature_enemies, cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "0", "1", "50", "-1", "1"
cv.kh2sora_debug_boss = "0"
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.hook.Run = function(ev, ...) if ev == "PlayerShouldTakeDamage" then return true end gone[#gone + 1] = { ev, ... } end
_G.bit = require("bit")
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
gone = {}
local function human(p)
	p.IsFlagSet = function(s) return s.hidden == true end
	p.GetObserverMode = function(s) return s.watches and 5 or 0 end
	p.InVehicle = function() return false end
	return p
end
human(p1); human(p2)
local create = _G.ents.Create
_G.ents.Create = function(c)
	local e = create(c)
	e.SetHealth = function(s, v) s.health = v end; e.SetMaxHealth = function(s, v) s.maxhealth = v end
	e.SetNoDraw = function(s, b) s.nodraw = b end
	return e
end
include("kh2sora/sv_ring.lua")
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mob.lua"))()
for _, f in ipairs({ "sv_mobhit", "sv_prize", "sv_mobrc", "sv_mobtown" }) do local l = loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"); if l then l() end end
local def, row = require("kh2sora.core.bosstest").mob()
KH2Sora.MobRegister("test", def, row)
local function tick(n) for _ = 1, n do now = now + 1 / 60; hooks["Think/kh2sora_mob"]() end end
local function put(x, y, opt) return KH2Sora.MobSpawn("test", Vector(x, y, 0), 0, p1, opt) end
local function clear() cbs.kh2sora_feature_enemies(nil, nil, "0"); gone, logs = {}, {} end
local function n() local k = 0; for _ in pairs(KH2Sora.Mobs()) do k = k + 1 end; return k end
local HIT = { power = 100, react = 0 }

check.run("off: none can be called, and nothing of it is loaded", function()
	check.eq(select(2, put(0, 0)), "off"); check.eq(#made, 0)
	cv.kh2sora_feature_enemies = "1"
	check.eq(select(2, KH2Sora.MobSpawn("dragon", Vector(), 0)), "nobuild")
	local had = _G.file
	_G.file = { Exists = function() return false end }
	check.eq(select(2, KH2Sora.MobSpawn("shadow", Vector(), 0)), "nobuild"); check.eq(g2.kh2sora_enemy_list, "")
	_G.file = had
end)

check.run("the limit: cost 8 each, the seventh is refused", function()
	for i = 1, 6 do check.eq(IsValid((put(i * 100, 500))), true) end
	local e, why = put(700, 500)
	check.eq(e, nil); check.eq(why, "full"); check.eq(n(), 6)
	cv.kh2sora_enemy_limit = "500"
end)

check.run("something solid there: refused, and nothing is left behind", function()
	local was = _G.util.TraceHull
	_G.util.TraceHull = function() return { StartSolid = true, Hit = true } end
	local e, why = put(0, 0)
	_G.util.TraceHull = was
	check.eq(e, nil); check.eq(why, "place"); check.eq(made[#made].removed, true); check.eq(n(), 6)
end)

check.run("twenty with eight players: one hook runs them all; each finds somebody", function()
	clear(); cv.kh2sora_feature_enemies = "1"
	for i = 3, 8 do human(mkply(i, 200 * math.cos(i), 200 * math.sin(i))) end
	for i = 1, 20 do check.eq(IsValid((put(80 * math.cos(i), 80 * math.sin(i)))), true) end
	for _, p in ipairs(players) do p.hurt = {} end
	local met, attack = {}, KH2Sora.MobShare.M.BossRun.report_block -- (who struck: whom it struck, or who was safe from it)
	KH2Sora.MobShare.M.BossRun.report_block = function(run, ...) met[run] = true; return attack(run, ...) end
	local all, last, least = 0, {}, 9999
	for i = 1, 200 do
		tick(1)
		for _, p in ipairs(players) do
			if #p.hurt > (last[p] and last[p].n or 0) then
				all = all + 1
				check.eq(#p.hurt, (last[p] and last[p].n or 0) + 1, "never two in one frame")
				if last[p] then least = math.min(least, i - last[p].i) end
				last[p] = { n = #p.hurt, i = i }
			end
		end
	end
	KH2Sora.MobShare.M.BossRun.report_block = attack
	check.eq(n(), 20, table.concat(logs, " | ")); check.eq(all > 0 and least >= 29, true, ("%d hits, %d frames apart: D-MOB-271"):format(all, least))
	local k = 0
	for e in pairs(KH2Sora.Mobs()) do if KH2Sora.MobFight(e).run.fight.pick then k = k + 1 end end
	check.eq(k, 20, "each has somebody"); check.eq(next(met) ~= nil, true, "and strikes him in vain while he is safe")
	check.eq(p1.hurt[1] == nil or p1.hurt[1].bracket, true)
	for e in pairs(KH2Sora.Mobs()) do check.eq(e:GetBossHpMax(), 1000, "HP the same with eight"); check.eq(e.maxhealth, 1000) break end
end)

check.run("an error in one: one line, it goes, nineteen go on", function()
	local first = next(KH2Sora.Mobs())
	KH2Sora.MobFight(first).clock = nil
	logs = {}
	tick(3)
	check.eq(n(), 19); check.eq(first.removed, true); check.eq(count("MOB ERROR"), 1)
end)

check.run("the switch off: all gone at once, each told once", function()
	clear(); check.eq(n(), 0)
	cv.kh2sora_feature_enemies = "1"
	for _ = 1, 3 do put(0, 0) end
	cv.kh2sora_feature_enemies = "0"; tick(1)
	check.eq(n(), 0); check.eq(#gone, 3); check.eq(gone[1][1], "KH2Sora.MobGone"); check.eq(gone[1][3], "test"); check.eq(gone[1][4], nil)
	cv.kh2sora_feature_enemies = "1"
	while players[3] do table.remove(players) end
end)

check.run("who is no target: hidden from NPCs, watching, dead, in a boss's fight", function()
	clear(); cv.kh2sora_feature_enemies = "1"
	local e = put(0, 0)
	local F = KH2Sora.MobOf(e).run.fight
	local function aims() tick(1); local l = {}; for _, id in ipairs(F.ids) do if F.f[id].in_fight then l[#l + 1] = id end end; table.sort(l); return table.concat(l, ",") end
	check.eq(aims(), "1,2")
	p1.hidden = true; check.eq(aims(), "2"); p1.hidden = nil
	p2.watches = true; check.eq(aims(), "1"); p2.watches = nil
	p2.alive = false; check.eq(aims(), "1"); p2.alive = true
	local was = KH2Sora.BossFighter
	KH2Sora.BossFighter = function(p) return p == p1 and "roxas" or nil end
	check.eq(aims(), "2"); check.eq(KH2Sora.BossCanHit(p1, e), false, "nor may he hit it"); check.eq(KH2Sora.BossCanHit(p2, e), true)
	KH2Sora.BossFighter = was
	check.eq(aims(), "1,2")
end)

check.run("beaten by a player's hit through the bosses' door: dying, nobody's target, then gone, told once with who", function()
	clear(); cv.kh2sora_feature_enemies = "1"
	local e = put(0, 0)
	tick(5)
	local hp = KH2Sora.MobOf(e).run.fight and e:GetBossHp()
	KH2Sora.BossTakeHit(e, p1, HIT, 0, 1, nil, 0, 5)
	tick(1)
	check.eq(e:GetBossHp() < hp, true); check.eq(e.health, e:GetBossHp(), "the enemy bar's")
	KH2Sora.BossTakeHit(e, p2, { power = 1000000, react = 0 }, 0, 1, nil, 0, 5)
	tick(1)
	check.eq(require("kh2sora.core.mobrun").state(KH2Sora.MobOf(e)), "dying"); check.eq(KH2Sora.BossCanHit(p1, e), false); check.eq(e.notsolid, true)
	check.eq(require("kh2sora.core.actor").lockable(e), false); check.eq(#gone, 0)
	tick(40)
	check.eq(e.removed, true); check.eq(#gone, 1); check.eq(gone[1][4], p2)
end)

check.run("the difficulty: on both ways of a hit, Standard = the plain numbers", function()
	local function hits(d)
		clear(); cv.kh2sora_feature_enemies, cv.kh2sora_enemy_difficulty = "1", tostring(d)
		local e = put(60, 0)
		tick(1)
		KH2Sora.BossTakeHit(e, p1, HIT, 0, 1, nil, 0, 5)
		local mine = 1000 - (require("kh2sora.core.mobrun").hp(KH2Sora.MobOf(e)))
		p1.hurt, p2.hurt = {}, {}
		tick(130)
		return mine, (p1.hurt[1] or p2.hurt[1]).dmg
	end
	local a, b = hits(1)
	local lo, half = hits(0); local _, twice = hits(2); local more, crit = hits(3)
	check.eq(lo, math.floor((a * 150 + 99) / 100)); check.eq(more, math.floor((a * 125 + 99) / 100))
	check.eq(twice, 2 * b); check.eq(crit, 4 * b, "Critical: the user's choice, D-MOB-3"); check.eq(half, math.floor((b * 50 + 99) / 100))
	cv.kh2sora_enemy_difficulty = "1"
end)

check.run("guns: GMod's damage takes HP, a prop's too; the difficulty does not count; not another enemy's", function()
	clear(); cv.kh2sora_feature_enemies, cv.kh2sora_enemy_difficulty = "1", "3"
	local e = put(0, 0)
	tick(1)
	local function shot(by, x) return { GetAttacker = function() return by end, GetDamage = function() return x end } end
	local function hp() return (require("kh2sora.core.mobrun").hp(KH2Sora.MobOf(e))) end
	e:OnTakeDamage(shot(p1, 12)); check.eq(hp(), 988)
	e:OnTakeDamage(shot({ IsPlayer = function() return false end }, 0.2)); check.eq(hp(), 987)
	e:OnTakeDamage(shot(e, 50)); e:OnTakeDamage(shot(p1, 0)); check.eq(hp(), 987)
	e:OnTakeDamage(shot(p1, 5000)); tick(45); check.eq(e.removed, true); check.eq(gone[1][4], p1)
	cv.kh2sora_enemy_difficulty = "1"
end)

check.run("a delay: not there yet, then there; leave: it fades and goes; the remover: told once", function()
	clear(); cv.kh2sora_feature_enemies = "1"
	local e = put(0, 0, { delay = 0.5, group = "gate" })
	check.eq(e.nodraw, true); tick(20); check.eq(KH2Sora.BossCanHit(p1, e), false); check.eq(e:GetPN() == nil or e:GetPN() == 0, true, "no place sent")
	tick(15); check.eq(e.nodraw, false); check.eq(KH2Sora.BossCanHit(p1, e), true)
	KH2Sora.MobRemove(e, "leave"); tick(5); check.eq(e.removed, false); check.eq(KH2Sora.BossCanHit(p1, e), false)
	tick(40); check.eq(e.removed, true); check.eq(gone[1][5], "gate")
	gone = {}
	put(0, 0):Remove(); check.eq(#gone, 1); check.eq(n(), 0)
	local x = put(0, 0); KH2Sora.MobRemove(x, "now"); check.eq(x.removed, true); check.eq(#gone, 2)
end)

check.run("leave: by its own act where its script has one (KH2: motion, effect, fade, gone); nobody is hit meanwhile; one that never ends goes all the same", function()
	clear(); cv.kh2sora_feature_enemies = "1"
	local e, B = put(0, 0), require("kh2sora.core.bossobj")
	local o = KH2Sora.MobOf(e).run.boss
	o.acts.leave = o.acts.dead -- (the test script's: 30 frames, then obj_leave)
	KH2Sora.MobRemove(e, "leave")
	check.eq(o.act, "dead"); check.eq(o.fade, nil, "the script fades it, not we"); check.eq(KH2Sora.BossCanHit(p1, e), false)
	p1.hurt, p2.hurt = {}, {}
	tick(20); check.eq(e.removed, false); tick(30); check.eq(e.removed, true); check.eq(#p1.hurt + #p2.hurt, 0); check.eq(#gone, 1); check.eq(gone[1][4], nil)
	e = put(0, 0); o = KH2Sora.MobOf(e).run.boss; o.acts.leave = o.acts.dead
	KH2Sora.MobRemove(e, "leave"); o.act_th = nil
	tick(100); check.eq(e.removed, false); tick(300); check.eq(e.removed, true)
end)

check.run("who may call them", function()
	check.eq(g2.kh2sora_enemy_who, "all"); check.eq(KH2Sora.MobMay(p2), true)
	cv.kh2sora_enemy_admins = "1"; cbs.kh2sora_enemy_admins(nil, nil, "1")
	check.eq(g2.kh2sora_enemy_who, "admins"); check.eq(KH2Sora.MobMay(p2), false); check.eq(KH2Sora.MobMay(p1), true, "the host")
end)

-- ---- T1b
local Ring = require("kh2sora.core.ring")
local function fresh() clear(); cv.kh2sora_feature_enemies = "1"; tick(1) end

check.run("I1, I2: an enemy that holds a player by the bosses' own functions; removed in the middle: he is free, on a free place, without a white screen", function()
	fresh()
	local d = t7b_def(require("lib.bdxasm"), require("kh2sora.core.bosstest"))
	KH2Sora.MobRegister("grab", d, { label = "Grab", cost = 8, cmds = {} })
	local S = KH2Sora.BossShare
	local was = { KH2Sora.MobHoldFrame, KH2Sora.MobHoldTick }
	KH2Sora.MobHoldFrame = function(f, evs, ft)
		S.holdMarks(f, ft)
		for _, e in ipairs(evs) do if e[1] == "screen" then f.white = f.white or {}; f.white[#f.white + 1] = { e[2], ft, e[3] or 0 } end end
	end
	KH2Sora.MobHoldTick = function(f) S.holds(f) end
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(900, 0, 0)
	local e = KH2Sora.MobSpawn("grab", Vector(0, 0, 0), 0)
	tick(2)
	check.eq(count("MOB ERROR"), 0, table.concat(logs, " | "))
	check.eq(p1.nw2.kh2sora_cap, 253); check.eq(KH2Sora.BossHolding(p1), true); check.eq(KH2Sora.BossHolding(p2), false)
	check.eq((p1.nw2.kh2sora_capwon or 0) > 0, true, "the screen is white")
	local f = KH2Sora.MobFight(e)
	local x = S.heldStep(f, 1, 0, 0, 0, 10, 0, 0); check.near(x, 10, 1, "his step")
	-- D-BOSS-602: in the air too he stays 90 cm off the wall of a room that says so (Saix's Eclipse, Xaldin's Jump); elsewhere only the map's walls hold him there
	local Units, room = require("kh2sora.core.units"), f.room
	f.room = { x = f.ring.x, y = f.ring.y, z = f.ring.z, r = Units.khcm_to_u(300) }
	local function air(id) local a, b, c = S.heldStep(f, id, 0, 100, 0, 1000, 100, 0, true) return math.sqrt(a * a + c * c) end
	local was2 = f.ply[2]
	f.ply[2] = p2
	for id = 1, 2 do check.near(air(id), 1000, 2, "no such room"); f.def.walled = true; check.eq(air(id) <= 300, true, "held: " .. air(id)); f.def.walled = nil end
	f.room, f.ply[2] = room, was2
	KH2Sora.MobRemove(e, "now")
	check.eq(p1.nw2.kh2sora_cap, 0); check.eq(p1.nw2.kh2sora_capwon, 0); check.eq(p1.nw2.kh2sora_capwo, 0)
	check.eq(p1.pos:DistToSqr(Vector(0, 0, 0)) > 30 * 30, true, "out of its body"); check.eq(KH2Sora.BossHolding(p1), false)
	KH2Sora.MobHoldFrame, KH2Sora.MobHoldTick = was[1], was[2]
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
end)

check.run("I2: an error in the letting go does not keep the enemy, nor the player", function()
	fresh()
	local e, was = put(0, 0), KH2Sora.MobLetGo
	KH2Sora.MobFight(e).hold, KH2Sora.MobFight(e).ply[1] = { [1] = {} }, p1
	p1.nw2.kh2sora_cap = 253
	KH2Sora.MobLetGo = function() error("no") end
	KH2Sora.MobRemove(e, "now")
	KH2Sora.MobLetGo = was
	check.eq(e.removed, true); check.eq(p1.nw2.kh2sora_cap, 0); check.eq(count("MOB ERROR"), 1); check.eq(#gone, 1)
end)

check.run("I4: each enemy is asked about each player; two enemies, two answers", function()
	fresh()
	local a, b, was = put(0, 0), put(50, 0), KH2Sora.MobSees
	KH2Sora.MobSees = function(f, p) return (f.ent == a) == (p == p1) end
	tick(1)
	local function aims(e) local F, l = KH2Sora.MobOf(e).run.fight, {}; for _, id in ipairs(F.ids) do if F.f[id].in_fight then l[#l + 1] = id end end; return table.concat(l, ",") end
	check.eq(aims(a), "1"); check.eq(aims(b), "2")
	KH2Sora.MobSees = was; tick(1)
	check.eq(aims(a), "1,2"); table.sort(KH2Sora.MobOf(b).run.fight.ids); check.eq(aims(b), "1,2")
	KH2Sora.TownWorld, KH2Sora.TownApart = {}, function(p) return p == p2 end
	check.eq(was(KH2Sora.MobFight(a), p1), true); check.eq(was(KH2Sora.MobFight(a), p2), false, "another area of the town")
	KH2Sora.TownWorld, KH2Sora.TownApart = nil, nil
end)

check.run("I5: a shout is asked with who is near whom", function()
	fresh()
	local T, seen = KH2Sora.BossShare.load().MobTalk, {}
	local a, b, c = put(0, 0), put(500, 0), put(5000, 0)
	local due = T.due
	T.due = function(q, mobs, _, near) for i = #q, 1, -1 do q[i] = nil end
		local A = KH2Sora.MobOf(a); seen = { near(A, KH2Sora.MobOf(b)), near(A, KH2Sora.MobOf(c)), near(A, A), #mobs }; return {} end
	local R = KH2Sora.BossShare.load().MobRun
	local fr = R.frame
	R.frame = function(m) R.frame = fr; local e = fr(m); e[#e + 1] = { "shout", "all_revenge", 0 }; return e end
	tick(2); T.due = due
	check.eq(seen[1], true); check.eq(seen[2], false); check.eq(seen[3], true); check.eq(seen[4], 3)
end)

check.run("I6: the effects of an enemy go to those who were near it, a boss's to all; sent every 4th frame when told so", function()
	fresh()
	local e = put(0, 0)
	p2.pos = Vector(9000, 0, 0)
	local S, f = KH2Sora.BossShare, KH2Sora.MobFight(e)
	local function burst() sent = {}; S.queueFx(e, f.run, { { "se", 5, 0, 0, 0 } }, now); S.flushEvents(e); local m = sent[#sent]; return m and m.name == "kh2sora_boss_fx" and (m.out and "all" or #m.to) or 0 end
	check.eq(burst(), 1); check.eq(sent[#sent].to[1], p1)
	p1.pos = Vector(9000, 0, 0); check.eq(burst(), 1, "who has its effects hears of their end too")
	local far = put(-9000, 0); f, e = KH2Sora.MobFight(far), far; check.eq(burst(), 0, "nobody near")
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	local n0 = far:GetPN() or 0
	f.send.step = 4; tick(40)
	check.eq(far:GetPStep() % 8, 4); check.eq(far:GetPN() - n0 <= 11 and far:GetPN() - n0 >= 9, true, "sent " .. far:GetPN() - n0)
	check.eq(#f.hist >= 40, true, "the server's own history has every frame")
end)

check.run("who gets an enemy only later asks and is told what still runs, alone, once, and only when he is near", function()
	fresh()
	local e = put(0, 0)
	local S, f = KH2Sora.BossShare, KH2Sora.MobFight(e)
	local o = f.run.boss
	local function ask(p) inmsg = { e:EntIndex() }; recv.kh2sora_boss_fxask(nil, p) end
	local function flush() sent = {}; now = now + 1; S.flushEvents(e); return sent end
	local ents = _G.Entity
	_G.Entity = function(i) return i == e:EntIndex() and e or ents and ents(i) end
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(9000, 0, 0)
	ask(p1); check.eq(#flush(), 0, "nothing runs"); check.eq(#flush(), 0)
	local h = S.FX0 or KH2Sora.BossShare.load().BossObj.FX0
	o.fx = { [h + 16] = { id = 6, row = { loop = true, total = 40, flags = 1 }, age = 0 } }
	S.queueFx(e, f.run, { { "fx_bind", 6, handle = h + 16, id = 6 } }, now); check.eq(#flush(), 1, "those who are there")
	ask(p2); check.eq(#flush(), 0, "far away")
	p2.pos = Vector(200, 0, 0); flush()
	check.eq(#sent, 1); check.eq(sent[1].name, "kh2sora_boss_fxnow"); check.eq(#sent[1].to, 1); check.eq(sent[1].to[1], p2)
	check.eq(sent[1].u[2], 1, "one record"); check.eq(sent[1].u[5], 6)
	check.eq(#flush(), 0, "once")
	S.queueFx(e, f.run, { { "fx_loop_end", h + 16, handle = h + 16, id = 6 } }, now); flush(); check.eq(#sent[1].to, 2, "its end reaches both")
	ask(p1); check.eq(#flush(), 0, "it plays its end")
	inmsg = { 9999 }; recv.kh2sora_boss_fxask(nil, p1); ask({ removed = true }); check.eq(#flush(), 0)
	_G.Entity = ents
end)

check.run("I8: a boss's ring: none can be put in it, none walks in, those inside leave", function()
	fresh()
	local S, ring = KH2Sora.BossShare, nil
	local was = S.ring
	S.ring = function() return ring end
	local inside, outside = put(0, 0), put(900, 0)
	tick(1)
	ring = { x = 0, y = 0, z = 0, r = 500 }
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	check.eq(select(2, put(100, 0)), "ring"); check.eq(select(2, put(510, 0)), "ring", "its body would reach in"); check.eq(IsValid((put(900, 100))), true)
	tick(2); check.eq(KH2Sora.MobFight(inside).leaves ~= nil, true); check.eq(KH2Sora.MobFight(outside).leaves, nil)
	tick(900)
	check.eq(inside.removed, true); check.eq(outside.removed, false)
	check.eq(outside.pos.x ^ 2 + outside.pos.y ^ 2 >= 500 ^ 2, true, "it wants to them, and stays outside: " .. outside.pos.x); check.eq(outside.pos.x < 600, true, "it did come: " .. outside.pos.x)
	S.ring = was
end)

check.run("a listener's error stays the listener's", function()
	fresh()
	local e, was = put(0, 0), _G.hook.Run
	_G.hook.Run = function(ev) if ev:find("^KH2Sora.Mob") then error("another addon") end end
	KH2Sora.MobRemove(e, "now")
	_G.hook.Run = was
	check.eq(e.removed, true); check.eq(count("MOB ERROR"), 1); check.eq(n(), 0)
end)

check.run("for measuring: thinking, sending, effects can be switched off by themselves", function()
	fresh()
	local e = put(400, 0)
	tick(5)
	local f, O = KH2Sora.MobFight(e), KH2Sora.MobOff
	local frames, sentN = f.run.frames, e:GetPN()
	O.think = true; tick(10); check.eq(f.run.frames, frames); O.think = false
	O.send = true; tick(10); check.eq(f.run.frames >= frames + 9, true); check.eq(e:GetPN(), sentN); O.send = false
	tick(3); check.eq(e:GetPN() > sentN, true)
	local q, S = 0, KH2Sora.BossShare; local was = S.sendEvents
	S.sendEvents = function() q = q + 1 end
	O.fx = true; tick(5); check.eq(q, 0); O.fx = false; tick(5); check.eq(q >= 4, true)
	S.sendEvents = was
end)

check.run("I3: the files of the later tasks are there and are loaded or sent; their settings exist", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	local function has(l) check.eq(init:find(l, 1, true) ~= nil, true, l) end
	for _, x in ipairs({ "sv_mobhit", "sv_prize", "sv_mobrc", "sv_mobtown", "sv_mobcall" }) do
		check.eq(loadfile("addon/kh2sora/lua/kh2sora/" .. x .. ".lua") ~= nil, true, x); has('include("kh2sora/' .. x .. '.lua")')
	end
	for _, x in ipairs({ "cl_mob", "cl_mobrc" }) do
		check.eq(loadfile("addon/kh2sora/lua/kh2sora/" .. x .. ".lua") ~= nil, true, x); has('include("kh2sora/' .. x .. '.lua")'); has('AddCSLuaFile("kh2sora/' .. x .. '.lua")')
	end
	for _, x in ipairs({ "mobview", "mobpage", "mobrc", "mobstat", "mobtown" }) do
		check.eq(type(require("kh2sora.core." .. x)), "table", x); has('AddCSLuaFile("kh2sora/core/' .. x .. '.lua")')
	end
	has('CreateConVar("kh2sora_town_enemies", "0", FCVAR_REPLICATED'); has('CreateClientConVar("kh2sora_enemy_effects", "24", true, false')
end)
