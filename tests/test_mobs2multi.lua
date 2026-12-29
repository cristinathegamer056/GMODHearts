-- Three and more players with one enemy's command, duel and hold, on the server's real files (sv_mobrc.lua, sv_mob.lua, sv_boss.lua). Hand-made script, no KH2 data.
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
local p3 = all[3]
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

local function duel(e, p) KH2Sora.MobHoldFrame(KH2Sora.MobFight(e), { { "freeze", true, id = p:UserID() } }, now) end
local function at(p, x, y) p.pos = Vector(x, y or 0, 0) end
local function flags(...) for _, e in ipairs({ ... }) do e.SetNW2Bool = function(s, _, v) s.still = v end end end

check.run("a duel: an enemy that stands still takes its command back from a friend who walks away from it, and offers it to one who comes", function()
	fresh(3)
	at(p1, -60); at(p2, 700); at(p3, 2000)
	local a, b = put(0), put(800); flags(a, b); tick(3)
	press(p1); tick(1); check.eq(cap(p1), 253); duel(a, p1); KH2Sora.MobFight(b).run.fight.pick = 1
	tick(2); check.eq(b.still, true); check.eq(told(p2), TURN, "he is beside it")
	at(p2, 1500); tick(3); check.eq(told(p2), 0, "far from it now")
	tick(30); press(p2); tick(2); check.eq(cap(p2), 0)
	at(p3, 700); tick(3); check.eq(b.still, true); check.eq(told(p3), TURN, "he has come to it")
	press(p3); tick(1); check.eq(cap(p3), 253); tick(1); check.eq(b.still, false, "who has taken it goes on")
	check.eq(count("ERROR"), 0, table.concat(logs, " | "))
end)

check.run("who another enemy took hold of in this very tick is not free for the next one, whatever was asked before", function()
	fresh(3)
	at(p1, 100); at(p2, 3000); at(p3, 3000, 300)
	local a, b = put(0), put(160); tick(3)
	local fb = KH2Sora.MobFight(b).run
	local h = KH2Sora.MobShare.M.BossFight.handle(fb.fight, 1)
	at(p1, 60); tick(2)
	check.eq(fb.world.obj(h).taken, nil, "asked between two of its frames (a blow on it does)")
	press(p1); check.eq(cap(p1), 0, "(told in the tick)")
	local saw
	local frame = KH2Sora.MobShare.M.BdxVM.step_all
	KH2Sora.MobShare.M.BdxVM.step_all = function(vm, ...) if vm == fb.vm then saw = fb.world.obj(h).taken end return frame(vm, ...) end
	tick(1); KH2Sora.MobShare.M.BdxVM.step_all = frame
	check.eq(saw, true); check.eq(cap(p1), 253)
end)

check.run("four press one command in one tick, in any order: one has it, three are refused; he dies in the tick in which the next one presses: that one has it", function()
	for first = 1, 4 do
		fresh(4)
		for i, p in ipairs(players) do at(p, 90 * math.cos(i * 1.5), 90 * math.sin(i * 1.5)) end
		put(0); tick(3)
		for k = 0, 3 do press(players[(first + k - 1) % 4 + 1]) end
		tick(1)
		local n = 0
		for _, p in ipairs(players) do n = n + (cap(p) ~= 0 and 1 or 0) end
		check.eq(n, 1); check.eq(cap(players[first]), 253)
		tick(3)
		local p, q = players[first], players[first % 4 + 1]
		p.alive = false; hooks["PlayerDeath/kh2sora_mobrc"](p); check.eq(cap(p), 0)
		tick(2); press(q); tick(1); check.eq(cap(q), 253)
		check.eq(count("ERROR"), 0, table.concat(logs, " | "))
	end
end)

check.run("two duels at once: the end of the first leaves the second one's onlookers still", function()
	fresh(3)
	at(p1, -60); at(p2, 1060); at(p3, 2600)
	local a, b, c = put(0), put(1000), put(500); flags(a, b, c); tick(3)
	press(p1); press(p2); tick(1); check.eq(cap(p1), 253); check.eq(cap(p2), 253)
	duel(a, p1); tick(5); duel(b, p2); KH2Sora.MobFight(c).run.fight.pick = 2
	tick(2); check.eq(c.still, true); check.eq(a.still or false, false); check.eq(b.still or false, false)
	a:Remove(); tick(2); check.eq(cap(p1), 0); check.eq(cap(p2), 253); check.eq(c.still, true)
	hooks["PlayerDisconnected/kh2sora_mobrc"](p2); p2.removed = true; table.remove(players, 2); tick(2); p2.removed = nil
	check.eq(c.still, false); check.eq(count("ERROR"), 0, table.concat(logs, " | "))
end)

check.run("somebody comes in during a hold: he is offered nothing of that enemy, the hold goes on; after it the command is his too", function()
	fresh(3); at(p1, 100); at(p2, -100); at(p3, 0, 100)
	put(0); tick(2); press(p1); tick(3); check.eq(cap(p1), 253)
	local p4 = all[4]; at(p4, 0, -100); players[4] = p4
	tick(3); check.eq(cap(p1), 253); check.eq(told(p4), nil); press(p4); tick(1); check.eq(cap(p4), 0)
	tick(HOLD + 5); check.eq(cap(p1), 0); check.eq(told(p4), TURN); press(p4); tick(1); check.eq(cap(p4), 253)
	check.eq(count("ERROR"), 0, table.concat(logs, " | "))
end)

check.run("a command that ends in the very tick in which it would be said once more is taken back all the same", function()
	for k = 1, 30 do
		fresh(3)
		at(p1, 9000); at(p2, 9000, 300); at(p3, 9000, 600); put(0); tick(2)
		at(p1, 100); tick(k); local had = told(p1)
		at(p1, 9000); tick(40)
		check.eq((told(p1) or 0), 0, ("gone after %d ticks, he had %s"):format(k, tostring(had)))
	end
end)
