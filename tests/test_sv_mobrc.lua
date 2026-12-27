-- An ordinary enemy's reaction commands and holds on the server (sv_mobrc.lua with sv_mob.lua and sv_boss.lua). Hand-made script, no KH2 data.
setfenv(1, require("lib.svboss_stub"))
cv.kh2sora_feature_enemies, cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "1", "1", "500", "-1", "1"
cv.kh2sora_debug_boss = "0"
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.hook.Run = function(ev) if ev == "PlayerShouldTakeDamage" then return true end end
_G.bit = require("bit")
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
local function human(p)
	p.IsFlagSet = function(s) return s.hidden == true end
	p.GetObserverMode = function() return 0 end
	p.InVehicle = function() return false end
	return p
end
human(p1); human(p2)
for i = 3, 8 do human(mkply(i, 0, 0)) end
local all = {}
for i, p in ipairs(players) do all[i] = p end
KH2Sora.InAir = function(p) return p.air == true end
local create = _G.ents.Create
_G.ents.Create = function(c)
	local e = create(c)
	for _, n in ipairs({ "SetHealth", "SetMaxHealth", "SetNoDraw" }) do e[n] = function() end end
	return e
end
include("kh2sora/sv_ring.lua")
for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobrc" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end

-- stands in a motion whose group 5 offers TURN (r 250 cm = 131 u); a press: the screen goes white, a camera begins, who pressed is in its motion 253
local TURN, HOLD, DEAD, FAR = 900, 40, 30, 9000
local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
local function kind(name)
	local def, row = BossTest.mob()
	local s = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 },
		{ "push", 0x64616564 }, { "pop.wp", 0x80 }, { "push", 0 }, { "pop.wp", 0x84 }, { "push.wp", 0x90 }, { "syscall", 1, 5 }, -- its act "dead" (as core/bosstest.lua's)
		{ "push.wp", 0x90 }, { "push.wp", 0x80 }, { "push", 196908 }, { "push", "dead" },
		{ "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 6 },
		{ "push.wp", 0 }, { "push.wp", 0x90 }, { "syscall", 1, 7 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"react", { "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 },
		{ "push.s", 4 }, { "syscall", 0, 31 },
		{ "push.wp", 0 }, { "push.d.sp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "drop" },
		{ "push", 0x3038 }, { "pop.wp", 16 }, { "push.wp", 0 }, { "push.wp", 16 }, { "push.d.sp", 8 }, { "syscall", 1, 157 },
		{ "ret" }, "dead", { "drop" } }
	for _ = 1, DEAD do s[#s + 1] = { "halt" } end
	for _, v in ipairs({ { "push.wp", 0 }, { "syscall", 1, 28 }, { "ret" } }) do s[#s + 1] = v end
	def.bdx = A.asm(s, { triggers = { [0] = "init", [1] = "main", [11] = "react" }, work = 0x400 })
	def.motions = { [201] = { len = 3000, loop_top = 3000, rg = { { 4, 0, -1, { 5 } } } } }
	def.captures = { [253] = { len = HOLD, loop_top = HOLD } }
	def.reactions = { { bone = 16384, cmd = TURN, group = 5, shape = 0, r = 250, h = 100, ph = 0, x = 0, y = 0, z = 0 } }
	def.tables.cmd = { [TURN] = { flags = 2 } }
	row.cmds = { [TURN] = "Turn" }
	KH2Sora.MobRegister(name, def, row)
end
kind("turn")
local function tick(n)
	for _ = 1, n or 1 do
		now = now + 1 / 60
		hooks["Think/kh2sora_mob"]()
		hooks["Think/kh2sora_mobrc"]()
	end
end
local function put(x, y, name) local e, why = KH2Sora.MobSpawn(name or "turn", Vector(x, y or 0, 0), 0); check.eq(IsValid(e), true, why); return e end
local function press(p, cmd) inmsg = { cmd or TURN, 0 }; recv.kh2sora_boss_cmd(nil, p) end
local function told(p) for i = #sent, 1, -1 do local m = sent[i]; if m.name == "kh2sora_boss_offer" and m.to == p then return m.u[1], m.w[6] end end end
local function offers(p) local n = 0; for _, m in ipairs(sent) do if m.name == "kh2sora_boss_offer" and m.to == p then n = n + 1 end end; return n end
local function cap(p) return p.nw2.kh2sora_cap or 0 end
local function mob(p) local e = p.nw2.kh2sora_mob; return IsValid(e) and e or nil end
local function fresh(n) -- n players at the middle's side, no enemies
	cbs.kh2sora_feature_enemies(nil, nil, "0"); tick(1)
	while players[1] do table.remove(players) end
	for i, p in ipairs(all) do
		p.alive, p.sora, p.air, p.ping, p.hidden, p.nw2, p.pos = true, true, nil, nil, nil, {}, Vector(FAR, i * 300, 0)
		if i <= n then players[i] = p end
	end
	KH2Sora.BossFighter = nil; KH2Sora.BossFighter = function(p) return p.boss end
	for _, p in ipairs(all) do p.boss = nil end
	sent, logs = {}, {}
end
local function free(p, e, why) -- nothing of the hold is left on him
	check.eq(cap(p), 0, why); check.eq(p.nw2.kh2sora_capseq, "", why); check.eq(KH2Sora.BossHolding(p), false, why)
	check.eq(p.nw2.kh2sora_capwo or 0, 0, why .. ": white"); check.eq(p.nw2.kh2sora_capwon or 0, 0, why); check.eq(p.nw2.kh2sora_capwi or 0, 0, why)
	check.eq(p.nw2.kh2sora_cam or "", "", why .. ": camera"); check.eq(mob(p) ~= e or e == nil, true, why .. ": the enemy on him")
	check.eq(count("ERROR"), 0, why .. ": " .. table.concat(logs, " | "))
end

check.run("offered: the entity first, then the command; out of reach: taken back; far away: no entity", function()
	fresh(1)
	p1.pos = Vector(250, 0, 0)
	local e = put(0); tick(25)
	check.eq(mob(p1), e, "near: known before the command comes"); check.eq(told(p1), nil)
	p1.pos = Vector(100, 0, 0); tick(2)
	check.eq(told(p1), TURN); check.eq(offers(p1), 1)
	tick(40); check.eq(offers(p1), 1, "told once")
	p1.pos = Vector(250, 0, 0); tick(4)
	check.eq(told(p1), 0); check.eq(mob(p1), e)
	p1.pos = Vector(FAR, 0, 0); tick(3); check.eq(mob(p1), nil)
end)

check.run("the command and the entity in one moment: the command is said again, in case the entity came later than it", function()
	fresh(1)
	p1.pos = Vector(100, 0, 0)
	put(0); tick(4)
	check.eq(offers(p1), 1); tick(30); check.eq(offers(p1), 2); check.eq(told(p1), TURN); tick(60); check.eq(offers(p1), 2)
end)

check.run("two enemies: only one speaks to him; the nearest; in the air it is dark and cannot be used", function()
	fresh(1)
	p1.pos = Vector(100, 0, 0)
	local a, b = put(0), put(160); tick(3)
	check.eq(mob(p1), b); tick(30); local n = offers(p1); tick(30); check.eq(offers(p1), n, "no quarrel")
	p1.pos = Vector(60, 0, 0); tick(2); check.eq(mob(p1), a); check.eq(offers(p1), n, "the same command")
	p1.air = true; tick(2); check.eq(select(2, told(p1)), true, "dark"); press(p1); tick(1); check.eq(cap(p1), 0)
	p1.air = nil; press(p1); tick(1); check.eq(cap(p1), 253)
end)

check.run("a press: held with the entity on him, over by itself, free on a free place; then offered again", function()
	fresh(2)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	local e = put(0); tick(2)
	local set, order = p1.SetNW2Int, nil
	p1.SetNW2Int = function(s, k, v) if k == "kh2sora_cap" and v > 0 then order = mob(s) end; return set(s, k, v) end
	p1.pos = Vector(3, 0, 0); press(p1); tick(1)
	p1.SetNW2Int = nil; p1.SetNW2Int = set
	check.eq(order, e, "the entity before the hold"); check.eq(cap(p1), 253); check.eq(p1.nw2.kh2sora_capseq, "turn_cap253"); check.eq(KH2Sora.BossHolding(p1), true)
	check.eq((p1.nw2.kh2sora_capwon or 0) > 0, true, "white"); check.eq((p1.nw2.kh2sora_cam or "") ~= "", true, "camera"); check.eq(told(p1), 0)
	tick(1); check.eq(told(p2), 0, "the friend's is gone")
	tick(HOLD + 3)
	check.eq(cap(p1), 0); check.eq(KH2Sora.BossHolding(p1), false); check.eq(p1.pos.x ^ 2 + p1.pos.y ^ 2 > 29 ^ 2, true, "out of its body: " .. p1.pos.x)
	tick(3); check.eq(told(p1), TURN); check.eq(told(p2), TURN)
end)

check.run("Review Focus 1: two presses in one tick, either order: one has it, the other is nothing", function()
	for _, o in ipairs({ { p1, p2 }, { p2, p1 } }) do
		fresh(2)
		p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
		put(0); tick(3)
		press(o[1]); press(o[2]); tick(1)
		check.eq(cap(o[1]), 253); check.eq(cap(o[2]), 0); check.eq(KH2Sora.BossHolding(o[2]), false); check.eq((o[2].nw2.kh2sora_capwon or 0), 0)
		tick(5); check.eq(cap(o[2]), 0)
	end
end)

check.run("eight players and eight enemies: eight held at once, eight free", function()
	fresh(8)
	local es = {}
	for i, p in ipairs(players) do p.pos = Vector(i * 400, 60, 0); es[i] = put(i * 400) end
	tick(3)
	for _, p in ipairs(players) do press(p) end
	tick(1)
	for i, p in ipairs(players) do check.eq(cap(p), 253); check.eq(mob(p), es[i]) end
	tick(HOLD + 5)
	for _, p in ipairs(players) do check.eq(cap(p), 0) end
	check.eq(count("ERROR"), 0, table.concat(logs, " | "))
end)

local WAYS = {
	{ "dead", function(p) p.alive = false; hooks["PlayerDeath/kh2sora_mobrc"](p) end, 0 },
	{ "dead without a word", function(p) p.alive = false; hooks["PlayerSilentDeath/kh2sora_mobrc"](p) end, 0 },
	{ "dead, nobody told us", function(p) p.alive = false end, 1 },
	{ "spawned anew while he was held", function(p) p.pos = Vector(700, 700, 0); for k, f in pairs(hooks) do if k:find("^PlayerSpawn/") then f(p) end end; check.eq(p.pos.x, 700, "his new place stays") end, 0 },
	{ "another model", function(p) p.sora = false end, 1 },
	{ "beaten, he lies there", function(p) p.nw2.kh2sora_down = 5 end, 1 },
	{ "a boss's fight", function(p) p.boss = "roxas" end, 1 },
	{ "hidden from NPCs", function(p) p.hidden = true end, 1 },
	{ "the remover, a map cleanup", function(_, e) e:Remove() end, 0 },
	{ "taken away at once", function(_, e) KH2Sora.MobRemove(e, "now") end, 0 },
	{ "it leaves", function(_, e) KH2Sora.MobRemove(e, "leave") end, 1 },
	{ "the switch off", function() cbs.kh2sora_feature_enemies(nil, nil, "0") end, 0 },
}
for _, w in ipairs(WAYS) do
	check.run("Review Focus 2: a hold ends by: " .. w[1], function()
		fresh(2)
		p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
		local e = put(0); tick(2); press(p1); tick(3); check.eq(cap(p1), 253); check.eq((p1.nw2.kh2sora_cam or "") ~= "", true)
		w[2](p1, e); tick(w[3])
		free(p1, nil, w[1]); check.eq(mob(p1) == nil or cap(p1) == 0, true)
		tick(3); check.eq(cap(p1), 0, "and stays free"); check.eq(KH2Sora.BossHolding(p1), false)
		if not e.removed and not KH2Sora.MobFight(e).leaves then press(p2); tick(1); check.eq(cap(p2), 253, "the friend can have it now") end
	end)
end

check.run("he leaves the game while it holds him: no error, the enemy is the friend's", function()
	fresh(2)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	put(0); tick(2); press(p1); tick(3)
	hooks["PlayerDisconnected/kh2sora_mobrc"](p1); table.remove(players, 1); p1.removed = true
	tick(3); press(p2); tick(1); check.eq(cap(p2), 253); check.eq(count("ERROR"), 0, table.concat(logs, " | "))
	p1.removed = nil
end)

check.run("a boss's fight has begun: its camera on him is not ours to clear", function()
	fresh(1)
	p1.pos = Vector(100, 0, 0)
	put(0); tick(2); press(p1); tick(3)
	p1.boss = "roxas"; p1.nw2.kh2sora_cam = "his"; tick(2)
	check.eq(cap(p1), 0); check.eq(mob(p1), nil); check.eq(p1.nw2.kh2sora_cam, "his")
end)

check.run("a friend beats it in the middle: his motion runs on, at the latest until it is gone; then he is free", function()
	fresh(2)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	local e = put(0); tick(2); press(p1); tick(3); check.eq(cap(p1), 253)
	KH2Sora.BossTakeHit(e, p2, { power = 1000000, react = 0 }, 0, 1, nil, 0, 5); tick(1)
	check.eq(cap(p1), 253, "as KH2's: his own motion"); press(p2); tick(1); check.eq(cap(p2), 0, "nobody gets a beaten one")
	tick(HOLD + 2); free(p1, e, "beaten"); check.eq(e.removed, true)
end)

check.run("a script error at a press: that enemy goes, with one line, and nobody is held", function()
	fresh(2)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	local e = put(0); put(0, 600); tick(2)
	local R = KH2Sora.BossShare.load().BossRun
	local was = R.press
	R.press = function(...) was(...); error("broken") end
	press(p1); R.press = was; tick(2)
	check.eq(e.removed, true); check.eq(cap(p1), 0); check.eq(count("MOB ERROR"), 1); check.eq(mob(p1) ~= e, true)
end)

check.run("an error in letting one go: the others of it are let go all the same", function()
	fresh(1)
	p1.pos = Vector(100, 0, 0)
	local e = put(0); tick(2); press(p1); tick(3)
	local S = KH2Sora.BossShare; local was = S.holdsClear
	S.holdsClear = function(f) f.hold = {}; error("no") end
	KH2Sora.MobRemove(e, "now"); S.holdsClear = was
	check.eq(cap(p1), 0); check.eq(p1.nw2.kh2sora_capwon, 0); check.eq(mob(p1), nil); check.eq(p1.nw2.kh2sora_cam, "")
end)

check.run("late by his ping: a command of the enemy before counts; a stranger's press, a wrong number: nothing", function()
	fresh(1)
	p1.pos, p1.ping = Vector(100, 0, 0), 100
	local a, b = put(0), put(390); tick(3); check.eq(mob(p1), a)
	p1.pos = Vector(200, 0, 0); tick(5); check.eq(mob(p1), b, "it is nearer, and offers nothing there"); check.eq(told(p1), 0)
	press(p1); tick(1); check.eq(cap(p1), 253); check.eq(mob(p1), a)
	fresh(2); p1.pos = Vector(100, 0, 0); put(0); tick(3); press(p2); press(p1, 5); tick(1); check.eq(cap(p1) + cap(p2), 0)
	p1.sora = false; press(p1); tick(1); check.eq(cap(p1), 0, "no Sora, no hold")
end)

check.run("a player who is no Sora is offered nothing", function()
	fresh(1)
	p1.pos, p1.sora = Vector(100, 0, 0), false
	put(0); tick(5); check.eq(mob(p1), nil); check.eq(told(p1), nil)
end)

-- audit of 1ea68843: the winner of a boss's fight has no control in the end scene (577 KH2 frames), and is nobody's fighter any more
check.run("in the end scene after a won boss fight: no enemy aims at the winner, hits him or offers him its command; a command of before is taken back; after it as ever", function()
	fresh(2)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(60, 60, 0)
	local was = KH2Sora.BossScene
	local e = put(0); tick(25); check.eq(told(p1), TURN)
	local scene = true
	KH2Sora.BossScene = function(p) return scene and p == p1 and 12 or nil end
	tick(4); check.eq(told(p1), 0); check.eq(told(p2), TURN, "his friend's stays")
	press(p1); tick(2); check.eq(cap(p1), 0)
	local f, aims = KH2Sora.MobFight(e), {}
	for id in pairs(f.sees) do aims[id] = true end
	check.eq(aims[p1:UserID()], nil); check.eq(aims[p2:UserID()], true)
	local hurt = {}
	for _, p in ipairs({ p1, p2 }) do p.TakeDamageInfo = function(q) hurt[q] = true end end
	for _, p in ipairs({ p1, p2 }) do KH2Sora.MobAttack(f, { id = p:UserID(), row = 1, r = { handle = 1, atkp_row = 1, sub = 0, flags = 0, reflecter = 0 } }) end
	check.eq(hurt[p1], nil, "no spark, no sound, no hit"); check.eq(hurt[p2], true)
	p1.TakeDamageInfo, p2.TakeDamageInfo = nil, nil
	scene = false; tick(30); check.eq(told(p1), TURN)
	KH2Sora.BossScene = was
end)
