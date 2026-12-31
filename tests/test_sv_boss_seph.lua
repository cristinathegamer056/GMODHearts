-- sv_boss.lua under the stubs of tests/lib/svboss_stub.lua, fourth part: what Sephiroth's script asks of the glue (Sephiroth plan Tasks 4, 7, 8). Made-up scripts, no KH2 data.
setfenv(1, require("lib.svboss_stub"))
local BossGen, Units = require("kh2sora.core.bossgen"), require("kh2sora.core.units")
local HIS = BossGen.PULL.sephiroth

cv.kh2sora_feature_bosses, cv.kh2sora_debug_boss, cv.kh2sora_boss_visit = "1", "1", "0"
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()

local function wait(n, l) return { "push", n }, { "pop.sp", 12 }, l, { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", l } end
local made_n = 0
-- main = the assembler's lines; edit(def); n fighters -> his entity, the fighters
local function fight(main, edit, n)
	local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local def = BossTest.def()
	made_n = made_n + 1
	def.name, def.label = "sephtest" .. made_n, "Test"
	local code = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main" }
	for _, c in ipairs(main) do code[#code + 1] = c end
	for _, c in ipairs({ "idle", { "halt" }, { "b", "idle" } }) do code[#code + 1] = c end
	def.bdx = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 512, stack = 512 })
	def.target_height = 100
	def.motions = { [0] = { len = 200, loop_top = 0 }, [HIS.slot] = { len = 52, loop_top = 36 } }
	if edit then edit(def) end
	KH2Sora.BossRegister(def.name, def)
	players = {}
	for i = 1, n or 1 do players[i] = i == 1 and p1 or i == 2 and p2 or mkply(40 + i, 0, 0) end
	for i, p in ipairs(players) do local a = 2 * math.pi * i / #players; p.pos, p.alive, p.hp, p.nw2 = Vector(150 * math.cos(a), 150 * math.sin(a), 0), true, 100, {} end
	logs, sent = {}, {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { def.name, "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	return b, players
end
local function over(b) hooks["EntityRemoved/kh2sora_boss"](b); b.removed = true end

local function pillars(cut) -- the motion before the pull after 5 frames, the pull itself for 30 frames (cut: never, he does something else)
	local l = {}
	local function add(...) for _, c in ipairs({ ... }) do l[#l + 1] = c end end
	add(wait(5, "a")); add({ "push.d.wp", 4 }, { "push", HIS.slot }, { "push.s", 0 }, { "syscall", 1, 11 })
	add(wait(cut and 10 or HIS.at, "c"))
	if not cut then add({ "push.d.wp", 4 }, { "pop.wp", 36 }, { "push.wp", 32 }, { "syscall", 1, 147 }, { "push.s", 6 }, { "syscall", 2, 77 }, { "pop.wp", 20 }); add(wait(30, "d")); add({ "push.d.wp", 20 }, { "syscall", 2, 78 }) end
	add({ "push.d.wp", 4 }, { "push", 0 }, { "push.s", 0 }, { "syscall", 1, 11 })
	return l
end

check.run("the pull is told before it begins, with the moment it will, once; its end when the script ends it", function()
	local b = fight(pillars(), function(d) d.pull = HIS end)
	check.eq(b.nw.PullT0 or 0, 0)
	run(b, 8)
	local t0 = b.nw.PullT0; check.eq(t0 > now + 0.4, true, "told ahead")
	local at; for _ = 1, 60 do run(b, 1); if not at and now >= t0 then at = true; check.near(b.nw.PullT0, t0, 1e-9) end end
	local p = b.pos; check.near(b.nw.PullPos.x, p.x, 0.01); check.near(b.nw.PullPos.y, p.y, 0.01)
	check.eq(b.sets.PullT0, 1 + (b.born and b.born.PullT0 and 1 or 0), "one word")
	run(b, 30); check.eq(b.nw.PullT0, 0); check.eq(count("ERROR"), 0, has("ERROR"))
	over(b)
end)

check.run("cut off before it began, or the fight ends in it: no pull", function()
	local b = fight(pillars(true), function(d) d.pull = HIS end)
	run(b, 8); check.eq(b.nw.PullT0 > 0, true); run(b, 12); check.eq(b.nw.PullT0, 0); over(b)
	b = fight(pillars(), function(d) d.pull = HIS end)
	run(b, 60); check.eq(b.nw.PullT0 > 0, true); falls(p1); run(b, 2); check.eq(b.nw.PullT0, 0)
	run(b, 600)
end)

-- ---------------------------------------------------------------- Heartless Angel: the glue takes the HP and starts MP Charge
local function human(p, hp, max)
	p.hp, p.max, p.god = hp, max or 100, false
	function p:Health() return self.hp end
	function p:GetMaxHealth() return self.max end
	function p:SetHealth(h) self.hp = h end
	function p:SetMaxHealth(m) self.max = m end
	function p:HasGodMode() return self.god end
	p.kh2sora_mp = { mp = 80, max = 100, charge = 0 }
end
local MP = require("kh2sora.core.mp")
KH2Sora.MPOf = function(p) return p.kh2sora_mp end
KH2Sora.MPFill = function(p) MP.fill(p.kh2sora_mp) end
KH2Sora.MPSpend = function(p, cost) if MP.charging(p.kh2sora_mp) then return nil, "charge" end return MP.spend(p.kh2sora_mp, cost) end
-- after 10 frames, for "the player": all his HP but 1 (his sheet's), then MP Charge
local function angel(l)
	local function add(...) for _, c in ipairs({ ... }) do l[#l + 1] = c end end
	add(wait(10, "a"))
	add({ "syscall", 1, 3 }, { "pop.wp", 36 }, { "push.wp", 32 }, { "syscall", 1, 84 }, { "push", 0 }, { "syscall", 1, 228 }, { "push", 1 }, { "sub" }, { "pop.wp", 20 })
	add({ "push.wp", 32 }, { "push", 0 }, { "push.d.wp", 20 }, { "sub" }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 155 }, { "drop" }, { "push.wp", 32 }, { "push.s", 1 }, { "syscall", 1, 353 })
	return l
end
local function hisHp(d) d.fighter_hp = true end

check.run("the Angel: HP to KH2's 1, MP 0 and MP Charge from the beginning, also while one ran; no hit of GMod's", function()
	for _, c in ipairs({ { 100, 100, "1", 1 }, { 7, 100, "1", 1 }, { 1, 100, "1", 1 }, { 1, 1, "1", 1 }, { 200, 200, "2", 2 }, { 100, 100, "0.5", 1 }, { 37, 150, "1.5", 1 } }) do
		cv.kh2sora_hp_scale = c[3]
		local b, l = fight(angel({}), hisHp); human(l[1], c[1], c[2])
		for _, charge in ipairs({ 0, 150 }) do l[1].kh2sora_mp.charge = charge end
		run(b, 12)
		check.eq(l[1].hp, c[4], table.concat({ c[1], c[2], c[3] }, " ")); check.eq(#l[1].hurt, 0)
		check.eq(l[1].kh2sora_mp.mp, 0); check.near(l[1].kh2sora_mp.charge, require("kh2sora.core.params").mpChargeTime.value, 1e-9)
		check.eq(count("ERROR"), 0, has("ERROR")); over(b)
	end
	cv.kh2sora_hp_scale = "1"
end)

check.run("who may not be hurt (god mode) keeps HP and MP; MP switched off: only the HP", function()
	local b, l = fight(angel({}), hisHp); human(l[1], 100); l[1].god = true
	run(b, 12); check.eq(l[1].hp, 100); check.eq(l[1].kh2sora_mp.mp, 80); over(b)
	b, l = fight(angel({}), hisHp); human(l[1], 100); l[1].kh2sora_mp = nil
	run(b, 12); check.eq(l[1].hp, 1); check.eq(count("ERROR"), 0, has("ERROR")); over(b)
end)

-- ---------------------------------------------------------------- the orbs
-- one orb body at (300, -100, 0), boss space; work word 40 = its handle, 44 = its unit argument 1
local function orb()
	local l = { { "push", 2322 }, { "syscall", 1, 0 }, { "pop.wp", 36 }, { "push.d.wp", 36 }, { "pop.wp", 40 }, { "push.s", 300 }, { "pop.wp", 48 }, { "push.s", -100 }, { "pop.wp", 52 }, { "push.s", 0 }, { "pop.wp", 56 },
		{ "push.wp", 32 }, { "push.wp", 48 }, { "syscall", 1, 148 }, "look", { "push.wp", 32 }, { "push", 1 }, { "syscall", 1, 39 }, { "beqz", "no" }, { "push.d.wp", 4 }, { "push", HIS.slot }, { "push.s", 0 }, { "syscall", 1, 11 }, "no", { "halt" }, { "b", "look" } }
	return l
end
local orbs -- the bodies made (entities/kh2sora_bossorb.lua)
local plain = _G.ents.Create
_G.ents.Create = function(class)
	if class ~= "kh2sora_bossorb" then return plain(class) end
	local e = { n = {}, spawned = false, kh2sora_orb = true, id = 300 + #orbs }
	function e:SetBoss(b) self.boss = b end
	function e:GetBoss() return self.boss end
	function e:SetFx(n) self.fx = n; self.fxs = (self.fxs or 0) + 1 end
	function e:SetPos(v) self.pos = v end
	function e:GetPos() return self.pos end
	function e:EntIndex() return self.id end
	function e:Spawn() check.eq(self.kh2sora_setup, true); self.spawned = true end
	function e:Remove() self.removed = true end
	orbs[#orbs + 1] = e
	return e
end
local function here() local l = {}; for _, e in ipairs(orbs) do if not e.removed then l[#l + 1] = e end end return l end

check.run("an entity where the orb is, told whose it is and once which light is his; hit by a fighter: it goes, and the script knows; a watcher's hit is none", function()
	orbs = {}
	local b, l = fight(orb(), nil, 2)
	run(b, 3)
	local o = here(); check.eq(#o, 1); check.eq(o[1].spawned, true); check.eq(o[1].boss, b); check.eq(o[1].fxs, 1)
	check.near(o[1].pos.x, b.nw.RingX, 1e-3); check.near(o[1].pos.y, b.nw.RingY - Units.khcm_to_u(300), 1e-3); check.near(o[1].pos.z, b.nw.RingZ + Units.khcm_to_u(100), 1e-3)
	local near = KH2Sora.BossNear(l[2], {}); local n = 0; for _, e in ipairs(near) do if e == o[1] then n = n + 1 end end check.eq(n, 1, "in reach of every sweep")
	near = KH2Sora.BossNear(l[2], { o[1] }); n = 0; for _, e in ipairs(near) do if e == o[1] then n = n + 1 end end check.eq(n, 1, "once")
	check.eq(KH2Sora.BossOrbHit(mkply(77, 0, 0), o[1]), false); players[#players] = nil
	check.eq(KH2Sora.BossOrbHit(l[2], o[1]), true); check.eq(o[1].kh2sora_gone, true); check.eq(KH2Sora.BossOrbHit(l[1], o[1]), false)
	run(b, 3); check.eq(#here(), 0); check.eq(count("motion slot=" .. HIS.slot) > 0, true, "his script has seen it"); check.eq(count("ERROR"), 0, has("ERROR"))
	over(b)
end)

check.run("the fight ends, or the map is cleaned: no orb stays; one that somebody removed comes again", function()
	for _, how in ipairs({ "removed", "lost" }) do
		orbs = {}
		local b, l = fight(orb()); run(b, 3); check.eq(#here(), 1)
		here()[1]:Remove(); run(b, 1); check.eq(#here(), 1, "again")
		if how == "removed" then over(b) else falls(l[1]); run(b, 2) end
		check.eq(#here(), 0, how); check.eq(count("ERROR"), 0, has("ERROR"))
		run(b, 600)
	end
end)

check.run("something that removes an orb again and again is let have its way: made anew once, not every tick", function()
	orbs = {}
	local b = fight(orb()); run(b, 3)
	for _ = 1, 50 do for _, e in ipairs(here()) do e:Remove() end run(b, 1) end
	check.eq(#orbs, 2); check.eq(count("ERROR"), 0, has("ERROR")); over(b)
end)

check.run("where a player with a delay saw it: from its place now back to the one at the moment of his command, never farther than his line explains", function()
	orbs = {}
	-- the orb goes 20 cm a frame to KH2 +x
	local s = orb(); s[#s - 1] = { "push.d.wp", 48 }; s[#s] = { "push.s", 20 }
	for _, c in ipairs({ { "add.s" }, { "pop.wp", 48 }, { "push.wp", 32 }, { "push.wp", 48 }, { "syscall", 1, 148 }, { "halt" }, { "b", "look" } }) do s[#s + 1] = c end
	local b, l = fight(s, nil, 2)
	_G.engine = _G.engine or {}
	local T, C = _G.engine.TickInterval, _G.engine.TickCount
	_G.engine.TickInterval, _G.engine.TickCount = function() return 1 / 60 end, function() return math.floor(now * 60 + 0.5) end
	local ok, err = pcall(function()
		run(b, 40)
		local e, tick = here()[1], engine.TickCount()
		l[1].IsListenServerHost = function() return false end
		l[1].ping = 100
		local d0, d6 = KH2Sora.BossOrbSeen(l[1], e, tick), KH2Sora.BossOrbSeen(l[1], e, tick - 6)
		check.eq(d0 ~= nil and d6 ~= nil, true)
		check.near((d6 - d0).y, 6 * Units.khcm_to_u(20), 0.5, "six frames back")
		check.eq(KH2Sora.BossOrbSeen(l[1], e, tick - 60), nil, "too long ago for his line: where it is now")
		check.eq(KH2Sora.BossOrbSeen(l[1], { removed = false }, tick), nil)
	end)
	_G.engine.TickInterval, _G.engine.TickCount = T, C
	if not ok then error(err, 0) end
	over(b)
end)

check.run("a thrown one is that fighter's hit on him, and shows on him; none while his script has him out of reach", function()
	local function script(flag)
		orbs = {}
		local l = { { "push", 2322 }, { "syscall", 1, 0 }, { "drop" }, { "syscall", 1, 3 }, { "pop.wp", 36 } }
		local function add(...) for _, c in ipairs({ ... }) do l[#l + 1] = c end end
		if flag then add({ "push.wp", 0 }, { "push", 3 }, { "syscall", 1, 70 }) end
		add(wait(5, "a")); add({ "push.wp", 32 }, { "push", 1636 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 40 }, { "push.d.wp", 40 }, { "push.s", 50 }, { "push.s", 0 }, { "syscall", 2, 11 },
			{ "push.wp", 0 }, { "syscall", 1, 88 }, { "memcpy.wp", 16, 48 }, { "push.d.wp", 40 }, { "push.wp", 48 }, { "syscall", 2, 12 },
			{ "push.d.wp", 40 }, { "push.wp", 0 }, { "syscall", 2, 22 }) -- (DATA N_HB630.bdx: attack_set_obj_pax with himself)
		return l
	end
	for _, flag in ipairs({ false, true }) do
		local b = fight(script(flag), function(d) d.tables.atkp[1636] = { power = 100, react = 3, flags = 0, refself = 2, type = 1, effect = 1, sound = -1, revenge = 10, sub = 0, subs = {} } end)
		run(b, 12); check.eq(count("^BOSS hit by=1 "), flag and 0 or 1, table.concat(logs, " | ")); check.eq(count("ERROR"), 0, has("ERROR"))
		local N, shown = require("kh2sora.core.bossfxnet"), 0
		for _, m in ipairs(sent) do
			if m.name == "kh2sora_boss_fx" then
				local at = 0
				local function nxt() at = at + 1; return m.w[at] end
				local _, recs = N.read({ UInt = nxt, Float = nxt, Bool = nxt })
				for _, r in ipairs(recs) do if r.op == N.OP.hit and r.id == 1 and r.ent == b:EntIndex() then shown = shown + 1 end end
			end
		end
		check.eq(shown, flag and 0 or 1, "shown on him")
		-- .. and a swing of his own meets him as little
		local n = count("^BOSS hit by=1 "); local im = KH2Sora.BossTakeHit(b, p1, { power = 50, react = 0 }, 0, 10); check.eq(count("^BOSS hit by=1 ") - n, flag and 0 or 1); check.eq(im == true, flag)
		over(b)
	end
end)

-- ---------------------------------------------------------------- the Flash
local function theirFlash(n, ping)
	local d = require("lib.seph_flash").def(265) -- (after the start scene, in which nothing hurts anybody)
	d.label = "Test"; made_n = made_n + 1; d.name = "sephflash" .. made_n
	KH2Sora.BossRegister(d.name, d)
	players = { p1, p2 }
	for i = 3, n do mkply(50 + i, 0, 0) end
	for i, p in ipairs(players) do human(p, 100); p.hurt, p.nw2, p.alive, p.ping = {}, {}, true, i == 1 and ping or 0; local a = 2 * math.pi * i / n; local r = i == 1 and 80 or 130 + i; p.pos = Vector(r * math.cos(a), r * math.sin(a), 0) end
	logs, sent = {}, {}; now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { d.name, "story" })
	local b = made[#made]; check.eq(b.removed, false, table.concat(logs, " | "))
	return b, players
end
local function press(p) inmsg = { 664, 0 }; recv.kh2sora_boss_cmd(nil, p) end

check.run("Block over the net: each for himself; who blocked takes no damage and stands in 253, who did not is hurt once and held in 254; white on each one's own screen", function()
	for _, c in ipairs({ { true, true, false }, { true, false, true }, { false, true, true } }) do
		local b, l = theirFlash(3)
		run(b, 300); for i, p in ipairs(l) do if c[i] then press(p); end end
		check.eq(count("^BOSS rc "), 2, table.concat(logs, " | "))
		run(b, 23)
		for i, p in ipairs(l) do
			check.eq(p:GetNW2Int("kh2sora_cap", 0), c[i] and 253 or 254, "fighter " .. i ); check.eq(#p.hurt, c[i] and 0 or 1)
			check.eq(p:GetNW2Float("kh2sora_capwo", 0) > 0, true); check.eq(p:GetNW2Float("kh2sora_capwi", 0) > p:GetNW2Float("kh2sora_capwo", 0), true)
			check.eq(p:GetNW2Float("kh2sora_watch", 0) > 0, true)
		end
		check.eq(count("ERROR"), 0, has("ERROR")); over(b)
	end
end)

check.run("a line of 150 ms: his blow waits for a press that may be on its way; none comes: he is held all the same", function()
	for _, late in ipairs({ true, false }) do
		local b, l = theirFlash(2, 150)
		run(b, 318); check.eq(#l[1].hurt, 0, "it waits"); check.eq(#l[2].hurt, 0, "and so does the friend's: he aims at the first")
		if late then press(l[1]) end
		run(b, 12); check.eq(l[1]:GetNW2Int("kh2sora_cap", 0), late and 253 or 254); check.eq(#l[1].hurt, late and 0 or 1); check.eq(l[2]:GetNW2Int("kh2sora_cap", 0), 254)
		check.eq(count("ERROR"), 0, has("ERROR")); over(b)
	end
end)

check.run("he visits who hides: only with the host's switch, read while the fight runs; not a boss without the row", function()
	local Made = require("lib.seph_visit")
	local function hide(none)
		local b, l = fight({}, function(d) local m = Made.def({ none = none }); d.bdx, d.visit = m.bdx, m.visit end, 4)
		l[3].pos = Vector(700, 0, 0)
		return b
	end
	cv.kh2sora_boss_visit = "0"; local b = hide(); run(b, 1500); check.eq(count("BOSS visit"), 0, "off")
	cv.kh2sora_boss_visit = "1"; run(b, 590); check.eq(count("BOSS visit"), 0, "his ten seconds begin now"); run(b, 80); check.eq(count("BOSS visit"), 1, table.concat(logs, " | "))
	check.eq(count("ERROR"), 0, has("ERROR")); over(b)
	b = hide(true); run(b, 1500); check.eq(count("BOSS visit"), 0); over(b)
	cv.kh2sora_boss_visit = "0"
end)

-- org4 B3 (these two hang on fight() above)
check.run("range 27 of his motion: a hit is spent on him and does nothing (no HP, no line of a hit) but its karma; after it, it counts", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local start = { { "push.d.wp", 4 }, { "push", 5 }, { "push.s", 0 }, { "syscall", 1, 11 } }
		local b, ps = fight(start, function(d) d.motions[5] = { len = 200, loop_top = 200, rg = { { 27, 5, 30, {} } } } end, n)
		run(b, 12)
		local hp = b.nw.BossHp
		for _, p in ipairs(ps) do check.eq(KH2Sora.BossTakeHit(b, p, { power = 500, revenge = 9, react = 4 }, nil, 0), "safe", "heard, no spark") end
		check.eq(has("^BOSS refused by=" .. ps[n].id .. " range 27 karma=" .. 9 * n) ~= nil, true, "each blow's karma (EXE)")
		run(b, 1); check.eq(b.nw.BossHp, hp); check.eq(has("^BOSS hit"), nil)
		run(b, 80)
		KH2Sora.BossTakeHit(b, ps[n], { power = 500, revenge = 9, react = 0 }, nil, 0); run(b, 1)
		check.eq(b.nw.BossHp < hp, true); check.eq(has("^BOSS ERROR"), nil); over(b)
	end
end)

check.run("a command in Attack's row goes to his client with its number, to him alone; its press runs; cleared as the others", function()
	local say = { "again", { "push", 0 }, { "push", 647 }, { "push.wp", 0 }, { "push", 3 }, { "syscall", 1, 165 }, { "halt" }, { "b", "again" } }
	local b = fight(say, nil, 4)
	run(b, 3)
	local to = {}
	for _, m in ipairs(sent) do if m.name == "kh2sora_boss_offer" then to[#to + 1] = m.to.id .. "=" .. table.concat(m.u, ",") .. " " .. tostring(m.w[6]) .. tostring(m.w[7]) end end
	check.eq(#to, 1, "once, one fighter: " .. table.concat(to, " | "))
	local id = tonumber(to[1]:match("^(%d+)=")); check.eq(to[1], id .. "=0,0,0,0,0,647,3 falsetrue")
	inmsg = { 647, 5 }; recv.kh2sora_boss_cmd(nil, Player(id)); check.eq(has("^BOSS rc " .. id .. " cmd=647 slot=5") ~= nil, true, table.concat(logs, " | "))
	inmsg = { 647, 5 }; recv.kh2sora_boss_cmd(nil, Player(id == 1 and 2 or 1)); check.eq(has("^BOSS press refused .* cmd=647 slot=5 why=none") ~= nil, true)
	run(b, 2); sent = {}; cmds.kh2sora_dbg_boss_press_as(nil, nil, { "offered", "5" }); check.eq(has("^BOSS dbg press " .. id .. " slot=5 cmd=647") ~= nil, true, table.concat(logs, " | "))
	run(b, 2); sent = {}; cmds.kh2sora_dbg_boss_end(nil)
	local last; for _, m in ipairs(sent) do if m.name == "kh2sora_boss_offer" then last = m end end
	check.eq(last.to.id .. "=" .. table.concat(last.u, ",") .. tostring(last.w[7]), id .. "=0,0,0,0,0false")
end)
