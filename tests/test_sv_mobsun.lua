-- Rising Sun (Armored Knight): a hold in which its script flies Sora from enemy to enemy (core/bossobj.lua held_move, sv_boss.lua flyStep, sv_mob.lua ghost). On the real server
-- files with a hand-made script; no KH2 data. KH2's own script: tests/test_mobs2sun.lua.
setfenv(1, require("lib.svboss_stub"))
cv.kh2sora_feature_enemies, cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "1", "1", "500", "-1", "1"
cv.kh2sora_debug_boss = "0"
local World = require("lib.flyworld")
World.install(Vector)
gone = {}
_G.hook.Run = function(ev, ...) if ev == "PlayerShouldTakeDamage" then return true end gone[#gone + 1] = { ev, ... } end
for i = 3, 8 do mkply(i, 0, 0) end
local all = {}
for i, p in ipairs(players) do all[i] = World.human(p) end
KH2Sora.InAir = function(p) return p.pos.z > 1 end
World.ents()
include("kh2sora/sv_ring.lua")
for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobrc" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
local CM = 0.75 / 1.905 -- u in a KH cm, near enough for the bounds below
CM = require("kh2sora.core.units").khcm_to_u(1)

-- 300: 20 frames up at 5; then 12 at 60 ahead (its z = GMod x) and down; then 60 of rising slowly, in which 427 goes on with the next one ahead
local RISE, DIVE, LAST = 20, 12, 60
local function kind(name, captures)
	local def, row = BossTest.mob()
	local function vec(at, x, y, z) return { "push.s", x }, { "pop.wp", at }, { "push.s", y }, { "pop.wp", at + 4 }, { "push.s", z }, { "pop.wp", at + 8 }, { "push.s", 0 }, { "pop.wp", at + 12 } end
	local s = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 },
		{ "push", 0x64616564 }, { "pop.wp", 0x80 }, { "push", 0 }, { "pop.wp", 0x84 }, { "push.wp", 0x90 }, { "syscall", 1, 5 },
		{ "push.wp", 0x90 }, { "push.wp", 0x80 }, { "push", 196908 }, { "push", "dead" },
		{ "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 6 },
		{ "push.wp", 0 }, { "push.wp", 0x90 }, { "syscall", 1, 7 } }
	local function add(...) for _, v in ipairs({ ... }) do s[#s + 1] = v end end
	add(vec(0x20, 0, -1, 0)); add(vec(0x30, 0, 0.3, 1)); add(vec(0x40, 0, -1, -0.2))
	add({ "ret" }, "main", { "halt" }, { "b", "main" },
		"react", { "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 }, { "push.d.wp", 0x64 }, { "push", 1 }, { "add" }, { "pop.wp", 0x64 }, { "push.d.sp", 8 }, { "push.d.sp", 4 }, { "push", 427 }, { "sub" }, { "beqz", "next" },
		{ "push", "rise" }, { "push", 0 }, { "syscall", 1, 112 }, { "ret" }, "next", { "push", "dive" }, { "push", 0 }, { "syscall", 1, 112 }, { "ret" })
	local function part(slot, n, ...)
		add({ "push.wp", 0 }, { "push.d.sp", 0 }, { "push", slot }, { "push.s", 0 }, { "syscall", 1, 29 }, { "drop" })
		local l = "l" .. slot
		add({ "push", n }, { "pop.wp", 0x60 }, l, ...)
		-- (KH2's loops end when another motion is on him: here, when a press has begun the next one)
		add({ "halt" }, { "push.d.sp", 4 }, { "push.d.wp", 0x64 }, { "sub" }, { "bnez", "over" }, { "push.d.wp", 0x60 }, { "push", 1 }, { "sub" }, { "pop.wp", 0x60 }, { "push.d.wp", 0x60 }, { "bnez", l })
	end
	add("rise", { "pop.sp", 0 }, { "push.d.wp", 0x64 }, { "pop.sp", 4 })
	part(252, RISE, { "push.d.sp", 0 }, { "push.wp", 0x20 }, { "push.s", 5 }, { "syscall", 1, 89 })
	add({ "b", "go" }, "dive", { "pop.sp", 0 }, { "push.d.wp", 0x64 }, { "pop.sp", 4 }, "go")
	part(253, DIVE, { "push.d.sp", 0 }, { "push.wp", 0x30 }, { "push.s", 60 }, { "syscall", 1, 111 })
	part(254, LAST - 1, { "push.d.sp", 0 }, { "push.wp", 0x40 }, { "push.s", 2 }, { "syscall", 1, 89 }, { "push", 1 }, { "push", 427 }, { "push.wp", 0 }, { "push", 1 }, { "syscall", 1, 165 })
	add("over", { "ret" }, "dead", { "drop" })
	for _ = 1, 10 do add({ "halt" }) end
	add({ "push.wp", 0 }, { "syscall", 1, 28 }, { "ret" })
	def.bdx = A.asm(s, { triggers = { [0] = "init", [1] = "main", [11] = "react" }, work = 0x400 })
	def.motions = { [201] = { len = 3000, loop_top = 3000, rg = { { 4, 0, -1, { 5 } } } } }
	local full = { [252] = { len = 32, loop_top = 32, rg = { { 3, 0, -1, {} }, { 27, 0, -1, {} } } },
		[253] = { len = 20, loop_top = 0, rg = { { 3, 0, -1, {} }, { 27, 0, -1, {} } }, blade = { { atkp = 644, start = 0, stop = -1, n = 0, shapes = { { kind = 1, r = 60, at = { 0, 90, 0 } } } } } },
		[254] = { len = LAST, loop_top = LAST, rg = { { 3, 0, 50, {} }, { 26, 30, 50, { 300 } } } } }
	def.captures = {}
	for k, v in pairs(full) do if not captures or captures[k] then def.captures[k] = v end end
	def.reactions = { { bone = 16384, cmd = 300, group = 5, shape = 0, r = 250, h = 100, ph = 0, x = 0, y = 0, z = 0 } }
	def.tables.cmd = { [300] = { flags = 2 }, [427] = { flags = 64, require = 300 } }
	def.tables.atkp = { [644] = { power = 1000, react = 3, ks1 = 15, ks2 = 0, type = 1, refself = 2, interval = 0 } }
	for k, v in pairs(require("kh2sora.core.mobgen").ROWS.knight) do if row[k] == nil or k == "cmds" then row[k] = v end end
	KH2Sora.MobRegister(name, def, row)
end
kind("sun")

local function cap(p) return p.nw2.kh2sora_cap or 0 end
local offer = {}
local function tick(n, each)
	for _ = 1, n or 1 do
		now = now + 1 / 60
		hooks["Think/kh2sora_mob"](); hooks["Think/kh2sora_mobrc"]()
		for _, m in ipairs(sent) do if m.name == "kh2sora_boss_offer" and m.to then offer[m.to] = m.u[1] end end
		sent = {}
		for _, p in ipairs(players) do check.eq(World.inside(p), nil, "never in something solid") end
		if each then each() end
	end
end
local function press(p, cmd) inmsg = { cmd, 0 }; recv.kh2sora_boss_cmd(nil, p) end
local function start(n, solids)
	cbs.kh2sora_feature_enemies(nil, nil, "0"); now = now + 1
	World.solids = solids or {}
	while players[1] do table.remove(players) end
	for i = 1, n do
		local p = all[i]
		p.nw2, p.alive, p.sora, p.pos, p.yaw, p.lock, p.removed = {}, true, true, Vector(40, 500 * (i - 1), 0), 0, nil, nil
		players[i] = p
	end
	sent, logs, offer, gone = {}, {}, {}, {}
end
local function put(x, y, name) local e, why = KH2Sora.MobSpawn(name or "sun", Vector(x, y, 0), 0, all[1]); assert(e, why); return e end
local function left() local n = 0; for _ in pairs(KH2Sora.MobShare.mobs) do n = n + 1 end; return n end
local function hp(e) return KH2Sora.BossShare.load().MobRun.hp(KH2Sora.MobOf(e)) end
local function kill(e, p) KH2Sora.BossTakeHit(e, p, { power = 1e6, react = 3, ks1 = 100, ks2 = 0, type = 0, refself = 1 }, nil, nil, nil, 1, 1) end
local function clean() for _, l in ipairs(logs) do if l:find("ERROR") or l:find("UNKNOWN") then return l end end end
local function till(p, slot, max) for _ = 1, max do if cap(p) == slot then return true end tick() end return cap(p) == slot end

for _, n in ipairs({ 1, 4, 8 }) do
	check.run(n .. " players: up, along at the next one, up again; 427 goes on in the same hold; let go in the air", function()
		start(n)
		local e = {}
		for i = 1, n do e[i] = put(0, 500 * (i - 1)) end
		tick(3)
		for i = 1, n do check.eq(offer[all[i]], 300); press(all[i], 300) end
		tick(2)
		for i = 1, n do check.eq(cap(all[i]), 252); check.eq(all[i].nw2.kh2sora_mob, e[i]) end
		tick(RISE - 3)
		for i = 1, n do check.near(all[i].pos.z, RISE * 5 * CM, 8 * CM, "up"); check.near(all[i].pos.x, 40, 1) end
		tick(DIVE + 2)
		local x = {}
		for i = 1, n do
			local p = all[i]
			x[i] = p.pos.x
			check.near(p.pos.x - 40, 60 * CM * DIVE / math.sqrt(1.09), 90 * CM, "as far as its speed takes him")
			check.eq(p.pos.z > -1e-6, true); check.eq(cap(p), 254); check.eq(offer[p], 0, "not before frame 30")
		end
		tick(33)
		for i = 1, n do check.eq(offer[all[i]], 427, "from 30 on"); check.eq(KH2Sora.BossHolding(all[i]), true); press(all[i], 427) end
		tick(3)
		for i = 1, n do check.eq(cap(all[i]), 253) end
		tick(DIVE + 53)
		for i = 1, n do
			check.eq(cap(all[i]), 254); check.eq(all[i].pos.x - x[i] > 60 * CM * (DIVE - 3), true, "again as far")
			check.eq(offer[all[i]], 0, "not after 50")
		end
		tick(20)
		for i = 1, n do
			local p = all[i]
			check.eq(cap(p), 0); check.eq(KH2Sora.BossHolding(p), false); check.eq(p.pos.z > 5, true, "he falls by himself from where it ends: " .. p.pos.z)
		end
		check.eq(left(), n); check.eq(clean(), nil)
	end)
end

check.run("a press that comes late over the net: 427 counts for a moment after its frames are over, also when the one it began with has died meanwhile; without that delay it does not", function()
	for _, ping in ipairs({ 0, 200 }) do
		start(1); p1.ping = ping
		local e = put(0, 0); put(400, 0); tick(3); press(p1, 300)
		check.eq(till(p1, 254, 60), true); tick(48)
		check.eq(offer[p1], 427); kill(e, p1)
		tick(9)
		check.eq(offer[p1], 0, "gone from his menu"); check.eq(cap(p1), 254)
		local m = KH2Sora.MobShare.mobs[e].run.boss.motion; m.n = (m.n or 0) + 1 -- (it begins another motion, as KH2's script does when it dies)
		press(p1, 427); tick(3)
		check.eq(cap(p1) == 253, ping > 0, "ping " .. ping); check.eq(clean(), nil)
	end
	p1.ping = nil
end)

check.run("from frame 50 of the last part nothing carries him: he sinks as anybody falls", function()
	start(1); put(0, 0); tick(3); press(p1, 300)
	check.eq(till(p1, 254, 60), true); tick(49); local z = p1.pos.z; tick(9)
	check.eq(p1.pos.z < z, true, z .. " " .. p1.pos.z); check.eq(p1.pos.z > z - 40 * CM, true); check.eq(clean(), nil)
end)

check.run("a wall, a prop and a roof on his way: he goes along them, never through", function()
	for _, box in ipairs({ { 200, -400, 0, 210, 400, 400 }, { 200, -400, 0, 210, 400, 400, ent = "prop" } }) do
		start(1, { box }); put(0, 0); tick(3); press(p1, 300); tick(RISE + DIVE + 4)
		check.near(p1.pos.x, 200 - 16, 1); check.eq(cap(p1), 254)
		tick(80); check.eq(cap(p1), 0); check.eq(p1.pos.x < 200, true); check.eq(clean(), nil)
	end
	start(1, { { -400, -400, 90, 4000, 400, 100 } }); put(0, 0); tick(3); press(p1, 300); tick(RISE)
	check.near(p1.pos.z, 90 - 72, 1); tick(DIVE + 4); check.eq(p1.pos.x > 250, true, "on under it")
	-- a slanting way along a wall: the part along it stays
	start(1, { { 100, 20, 0, 4000, 60, 400 } }); put(0, 0); tick(3); press(p1, 300); tick(RISE + DIVE + 4); check.eq(p1.pos.x > 250, true)
end)

check.run("other players and enemies do not stop him", function()
	start(2); all[2].pos = Vector(200, 0, 0); put(0, 0); put(260, 0); tick(3); press(p1, 300); tick(RISE + DIVE + 4)
	check.eq(p1.pos.x > 280, true); check.near(all[2].pos.x, 200, 60, "nobody is carried off with him"); check.eq(#all[2].hurt, 0)
end)

check.run("over a drop he flies on, and falls from there", function()
	start(1, { { 100, -400, -2000, 5000, 400, 0, hole = true } }); put(0, 0); tick(3); press(p1, 300); tick(RISE + DIVE + 4)
	check.eq(p1.pos.x > 280, true); check.eq(till(p1, 0, 90), true); check.eq(p1.pos.z > -200, true, "not put down there"); check.eq(clean(), nil)
end)

check.run("his blade beats who is on the way, not a player; it counts as his", function()
	start(1); put(0, 0); local b = put(250, 0); tick(3); press(p1, 300)
	local full = hp(b); tick(RISE); check.eq(hp(b), full); tick(DIVE + 30)
	check.eq(hp(b) < full, true); check.eq(KH2Sora.MobShare.mobs[b].run.fight.last_hitter, p1:UserID()); check.eq(clean(), nil)
end)

for _, others in ipairs({ 0, 1 }) do
	check.run("the one it began with dies on the way, " .. others .. " others there: the hold goes on, also with 427; it is told once that it is gone, and nothing stays", function()
		start(1); local e = put(0, 0); if others > 0 then put(3000, 300) end
		tick(3); press(p1, 300); tick(8); kill(e, p1); tick(20)
		check.eq(cap(p1) ~= 0, true); check.eq(IsValid(e), true, "his client finds the hold and the command by it")
		check.eq(#gone, 1); check.eq(gone[1][2], e); check.eq(gone[1][4], p1); check.eq(KH2Sora.Mobs()[e], nil, "no enemy any more"); check.eq(KH2Sora.MobUp(e), false)
		check.eq(till(p1, 254, 40), true); tick(33); check.eq(offer[p1], 427); press(p1, 427)
		local x = p1.pos.x; tick(DIVE + 3); check.eq(p1.pos.x - x > 200, true)
		check.eq(till(p1, 0, 90), true); tick(3)
		check.eq(IsValid(e), false); check.eq(left(), others); check.eq(#gone, 1); check.eq(clean(), nil); check.eq(KH2Sora.BossHolding(p1), false)
	end)
end

check.run("farther from it than an enemy sees: still held; the lock does not matter", function()
	start(1); local e = put(0, 0); tick(3); press(p1, 300); tick(10)
	p1.pos = Vector(6000, 0, 100); KH2Sora.BossShare.load().BossRun.holds(KH2Sora.MobShare.mobs[e].run)
	local p = KH2Sora.MobShare.mobs[e].run.proxies; for _, q in pairs(p) do q.pos.z = 6000 / CM end
	tick(5); check.eq(cap(p1), 252); check.eq(clean(), nil)
end)

check.run("he dies, leaves, is no Sora any more, or it is taken away in the air: free at once, nothing is left over", function()
	for _, how in ipairs({ "dies", "leaves", "changes", "removed", "off", "dies after it" }) do
		start(1); local e = put(0, 0); tick(3); press(p1, 300); tick(RISE + 4); check.eq(cap(p1), 253)
		if how == "dies" then p1.alive = false; hooks["PlayerDeath/kh2sora_mobrc"](p1)
		elseif how == "leaves" then hooks["PlayerDisconnected/kh2sora_mobrc"](p1); p1.removed = true; table.remove(players)
		elseif how == "changes" then p1.sora = false
		elseif how == "removed" then KH2Sora.MobRemove(e, "now")
		elseif how == "off" then cbs.kh2sora_feature_enemies(nil, nil, "0")
		else kill(e, p1); tick(14); p1.alive = false; hooks["PlayerDeath/kh2sora_mobrc"](p1) end
		tick(2); check.eq(KH2Sora.BossHolding(p1), false, how)
		if how ~= "leaves" then check.eq(cap(p1), 0, how) end
		if how == "changes" then check.eq(p1.pos.z > 5, true, "in the air, where he was") end
		tick(3); check.eq(left(), (how == "removed" or how == "off" or how == "dies after it") and 0 or 1, how); check.eq(clean(), nil)
	end
end)

do -- (its own callback of the switch would take the place of sv_mob.lua's in the stub)
	local was = cbs.kh2sora_feature_enemies
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mobcall.lua"))(); cbs.kh2sora_feature_enemies = was
end
check.run("\"Remove all\" in the air: free at once, also when the one it began with is dead already; a guest frees only whom his own enemy holds", function()
	local clear = cmds.kh2sora_enemy_clear
	for _, dead in ipairs({ false, true }) do
		for _, who in ipairs({ "host", "caller", "stranger", "console" }) do
			local what = who .. (dead and ", dead" or ", alive")
			start(3); local e = put(0, 0); put(3000, 300)
			local host = {}
			for i = 1, 3 do host[i] = players[i].IsListenServerHost; players[i].IsListenServerHost = function() return i == 3 end; players[i].admin = false end
			tick(3); press(p1, 300); tick(8); if dead then kill(e, p1) end tick(16)
			check.eq(cap(p1), 253, what); check.eq(KH2Sora.Mobs()[e] == nil, dead, what); now = now + 5
			clear(who == "host" and players[3] or who == "caller" and players[1] or who == "stranger" and players[2] or NULL, nil, {})
			for i = 1, 3 do players[i].IsListenServerHost = host[i] end
			tick(2); check.eq(KH2Sora.BossHolding(p1) and true or false, who == "stranger", what); check.eq(cap(p1) == 0, who ~= "stranger", what)
			if who ~= "stranger" then check.eq(p1.pos.z > 5, true, "in the air, where he was: " .. what); tick(60); check.eq(left(), 0, what) end
			check.eq(#gone, who == "stranger" and (dead and 1 or 0) or 2, "each told once: " .. what); check.eq(clean(), nil)
		end
	end
end)

check.run("a boss's fight on his way: he stops at its ring", function()
	start(1); put(0, 0); local was = KH2Sora.BossShare.ring
	KH2Sora.BossShare.ring = function() return { x = 400, y = 0, z = 0, r = 200 } end
	tick(3); press(p1, 300)
	tick(RISE + DIVE + 40, function() check.eq((p1.pos.x - 400) ^ 2 + p1.pos.y ^ 2 >= 199.9 ^ 2, true) end)
	check.eq(p1.pos.x > 150, true)
	-- from over it: he does not come down into it
	local M = KH2Sora.BossShare.load()
	local band = M.Ring.BAND
	start(1); KH2Sora.BossShare.ring = was; local e = put(0, 0); tick(3); press(p1, 300); tick(5)
	KH2Sora.BossShare.ring = function() return { x = 300, y = 0, z = 0, r = 250 } end
	for _, q in pairs(KH2Sora.MobShare.mobs[e].run.proxies) do if q.capture then q.pos.x, q.pos.z, q.pos.y = 0, 300 / CM, -(band + 5) / CM end end
	e.pos = Vector(-2000, 0, 0)
	tick(RISE + DIVE, function() if cap(p1) ~= 0 and p1.pos.x > 100 and p1.pos.x < 500 then check.eq(p1.pos.z >= band, true, p1.pos.z) end end)
	KH2Sora.BossShare.ring = was
	check.eq(p1.pos.x > 300, true); check.eq(clean(), nil)
end)

check.run("a build without one of its three motions: no offer", function()
	for _, miss in ipairs({ 252, 253, 254 }) do
		local c = { [252] = true, [253] = true, [254] = true }; c[miss] = nil
		kind("lame", c); start(1); put(0, 0, "lame"); tick(5); check.eq((offer[p1] or 0), 0, "without " .. miss)
	end
end)
