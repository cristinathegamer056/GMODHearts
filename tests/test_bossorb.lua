-- Shadow Flare's orbs (core/bossorb.lua): a target and a body each, hit or guarded away by anybody; then Heartless Angel for everybody (core/bossgen.lua EACH, the fighters' HP).
-- Made-up scripts written after the rules of his (tests/lib/seph_fix.lua); REAL: KH2SORA_SEPH_GEN, else SKIP.
local check = require("lib.check")
local F = require("lib.seph_fix")
local BdxVM = require("kh2sora.core.bdxvm")
local BossOrb = require("kh2sora.core.bossorb")
local BossRun, BossFight, BossObj, BossGen = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossgen")
local W = F.W

local code
local function add(...) for _, c in ipairs({ ... }) do code[#code + 1] = c end end
local function me(n) add({ "push.d.sp", 0 }, { "push.d.pop", n }) end
local function at(n) add({ "push.d.sp", 0 }, { "push", n }, { "add" }) end
local function attack(row, owner, keep) -- a new attack of the object record on the stack side `owner` ("me" | "s4"), kept in the record
	if owner == "me" then add({ "push.d.sp", 0 }) else add({ "push.sp", 4 }) end
	add({ "push", row }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.sp.d", keep })
	me(keep); add({ "push.s", 50 }, { "push.s", 0 }, { "syscall", 2, 11 })
end
-- n orbs of 1170, each at the place in work words 512 + 16 i, which stand there and end when they have hit; one whose object was hit (or that was thrown back) goes away from sysobj_player
-- at 20 cm a GFR as row 1636
local function script(n)
	code = {}
	for i = 0, n - 1 do
		add({ "push", 112 }, { "syscall", 0, 47 }, { "pop.sp", 0 }, { "push.d.wp", 4 }, { "pop.sp.d", 4 }, { "push.wp", 0 }, { "syscall", 2, 23 }, { "syscall", 1, 131 }, { "pop.sp.d", 48 },
			{ "push.wp", 512 + 16 * i }, { "memcpy.sp.d", 16, 32 }, { "push", "orb" }, { "push.d.sp", 0 }, { "syscall", 2, 20 }, { "pop.sp.d", 52 })
	end
	local main = code
	code = {}
	add("orb", { "pop.sp", 0 }, { "push", 0 }, { "push", "body" }, { "push", 0 }, { "push.d.sp", 0 }, { "syscall", 0, 9 }, { "drop" })
	attack(1170, "me", 68)
	add({ "push.d.sp", 0 }, { "push", 2 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 21 }, { "pop.sp.d", 64 })
	add("o1"); me(68); at(32); add({ "syscall", 2, 12 })
	me(68); add({ "syscall", 2, 39 }, { "bnez", "away" }); me(100); add({ "syscall", 1, 94 }, { "beqz", "o2" }); at(96); add({ "push", 1 }, { "syscall", 1, 39 }, { "bnez", "away" })
	add("o2"); me(68); add({ "syscall", 2, 14 }, { "bnez", "oend" }, { "halt" }, { "b", "o1" })
	add("away"); at(96); add({ "push", 3 }, { "syscall", 1, 70 }); at(96); add({ "syscall", 1, 28 }, { "syscall", 1, 3 }, { "pop.sp", 8 }) -- (the record at sp + 4: its word + 4 is the handle)
	at(32); add({ "push.sp", 4 }, { "syscall", 1, 147 }, { "syscall", 0, 5 }, { "memcpy.sp", 16, 32 }, { "push.s", 0 }, { "pop.sp", 36 })
	me(68); add({ "syscall", 2, 13 }); attack(1636, "s4", 68); me(68); add({ "push.d.sp", 0 }, { "syscall", 2, 22 })
	add({ "push", 60 }, { "pop.sp", 12 }, "a1"); me(68); add({ "syscall", 2, 14 }, { "bnez", "oend" }); at(32); add({ "push.sp", 32 }, { "push.s", 20 }, { "syscall", 0, 45 })
	me(68); at(32); add({ "syscall", 2, 12 }, { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", "a1" })
	add("oend"); me(68); add({ "syscall", 2, 13 }); me(64); add({ "syscall", 0, 51 }); me(48); add({ "syscall", 1, 132 }, { "ret" })
	add("body", { "pop.sp", 0 }, { "push", BossOrb.ID }, { "syscall", 1, 0 }, { "pop.sp.d", 100 }, "b1"); me(100); add({ "syscall", 1, 94 }, { "beqz", "bend" }); me(64); add({ "syscall", 0, 50 }, { "beqz", "b2" })
	at(96); at(32); add({ "syscall", 1, 148 }, { "halt" }, { "b", "b1" }, "b2"); at(96); add({ "syscall", 1, 28 }, "bend", { "ret" })
	return main, code
end
local ROWS = { [1170] = { power = 50, react = 3, flags = 0, refself = 0, type = 0, cgroup = 22, sub = 0, subs = {} }, [1636] = { power = 100, react = 3, flags = 0, refself = 2, type = 1, sub = 0, subs = {} } }
-- orbs at { {x, y, z} .. }
local function flare(at, orbs, o)
	local main, more = script(#orbs)
	o = o or {}
	o.at, o.more = at, more
	o.edit = function(d) d.tables.atkp = ROWS; d.each = o.each; d.max_ctx = 160 end
	o.init = {}
	for i, p in ipairs(orbs) do for k = 1, 4 do o.init[#o.init + 1] = { "push.s", p[k] or 1 }; o.init[#o.init + 1] = { "pop.wp", 512 + 16 * (i - 1) + 4 * (k - 1) } end end
	return F.run(main, o)
end
local function count(l, k, v) local n = 0; for _, e in ipairs(l) do if e[k] == v then n = n + 1 end end return n end
local BALLS = function(t) return { { x = t.boss.pos.x, y = -100, z = t.boss.pos.z, r = 40 } } end

check.run("an orb: object 2322 only, a ball of r 40 (DATA B_EX360.mdlx row 1) where its light is; another id is nobody's", function()
	local st = BossOrb.new()
	check.eq(BossOrb.appear(st, 4014), nil)
	local h = BossOrb.appear(st, 2322); local o = BossOrb.obj(st, h)
	check.eq(o.handle, h); o.pos.x, o.pos.y, o.pos.z = 1, -2, 3
	local l = BossOrb.list(st); check.eq(#l, 1); check.eq(l[1].h, h); check.eq(l[1].x, 1); check.eq(l[1].y, -2); check.eq(l[1].z, 3); check.eq(l[1].r, 40)
	check.eq(BossOrb.obj(st, h + 16), nil); check.eq(BossOrb.obj(nil, h), nil); check.eq(BossOrb.hit(st, h + 16, 1), false)
	check.eq(BossOrb.hit(st, h, 1), true); check.eq(o.unit_args[1], 1); check.eq(BossOrb.hit(st, h, 2), false, "once"); check.eq(#BossOrb.list(st), 0)
	h = BossOrb.appear(st, 2322); BossOrb.obj(st, h).left = true; check.eq(BossOrb.hit(st, h, 1), false); check.eq(#BossOrb.list(st), 0)
	BossOrb.frame(st); check.eq(BossOrb.obj(st, h), nil, "gone")
end)

check.run("13 orbs live, one hit: twelve go on, that one is gone and flies away from who hit it", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at, orbs = {}, {}
		for i = 1, n do at[i] = { 2000 + 300 * i, 0 } end
		for i = 1, 13 do orbs[i] = { 100 * i - 700, -100, 400 } end
		local t = flare(at, orbs)
		t.step(4); check.eq(#BossOrb.list(t.run.orbs), 13); check.eq(#t.log, 0, t.log[1])
		local l = BossOrb.list(t.run.orbs)
		check.eq(BossOrb.hit(t.run.orbs, l[5].h, n), true)
		t.step(2); check.eq(#BossOrb.list(t.run.orbs), 12)
		local own = {}; for _, r in pairs(t.fight.attacks) do if r.atkp_row == 1636 then own[#own + 1] = r end end
		check.eq(#own, 1); check.eq(own[1].owner_fighter, n, "his own now")
		local x = own[1].shape.pos[1]; t.step(1); check.near(own[1].shape.pos[1] - x, l[5].x < at[n][1] and -20 or 20, 1.5)
		t.step(70); check.eq(#BossOrb.list(t.run.orbs), 12); check.eq(BdxVM.live(t.vm) < 40, true); check.eq(#t.log, 0, t.log[1])
	end
end)

check.run("aimed at one, hit by another: away from the other, to his credit; it meets Sephiroth once, not in his warp, and no fighter on its way", function()
	local t = flare({ { 100, 0 }, { 0, 900 }, { 0, 500 } }, { { 0, -100, 600 } })
	t.step(4)
	local h = BossOrb.list(t.run.orbs)[1].h
	check.eq(t.fight.pick, 1); BossOrb.hit(t.run.orbs, h, 2)
	local got, f0 = {}, t.f
	BossObj.set_flag(t.boss, 3)
	local n = t.step(26, function(f)
		for _, x in ipairs(BossRun.thrown_hits(t.run, BALLS(t))) do got[#got + 1] = x end
	end)
	check.eq(#got, 0, "in his warp nothing meets him"); check.eq(count(n, "id", 3), 0, "a friend on its way")
	BossObj.reset_flag(t.boss, 3)
	t = flare({ { 100, 0 }, { 0, 900 }, { 0, 500 } }, { { 0, -100, 600 } }); t.step(4); BossOrb.hit(t.run.orbs, BossOrb.list(t.run.orbs)[1].h, 2)
	t.step(60, function() for _, x in ipairs(BossRun.thrown_hits(t.run, BALLS(t))) do got[#got + 1] = x end end)
	check.eq(#got, 1); check.eq(got[1].id, 2); check.eq(got[1].row, 1636); check.eq(got[1].ball, 1); check.eq(BossRun.thrown(t.run), false, "gone with its hit")
	t = flare({ { 100, 0 }, { 0, 900 } }, { { 0, -100, 600 } }); t.step(4); BossOrb.hit(t.run.orbs, BossOrb.list(t.run.orbs)[1].h, 2); got = {}
	t.step(60, function() for _, x in ipairs(BossRun.thrown_hits(t.run, nil)) do got[#got + 1] = x end end); check.eq(#got, 1, "a build without his balls")
end)

check.run("a Guard throws it back: the one who guarded; only its own row comes back (RefactSelf not 2, EXE)", function()
	local t = flare({ { 0, 300 }, { 3000, 0 } }, { { 330, -80, 0 } })
	t.how = function(h) return "window" end
	t.step(4); t.at[2][1] = 300; t.step(6)
	check.eq(count(t.hits, "row", 1170), 1); check.eq(t.hits[1].id, 2)
	local own; for _, r in pairs(t.fight.attacks) do if r.atkp_row == 1636 then own = r end end
	check.eq(own.owner_fighter, 2); check.eq(#BossOrb.list(t.run.orbs), 0)
end)

check.run("it meets a fighter: a hit, and its body goes with it", function()
	local t = flare({ { 330, 0 } }, { { 330, -80, 0 } })
	t.step(8); check.eq(count(t.hits, "row", 1170), 1); check.eq(#BossOrb.list(t.run.orbs), 0); check.eq(#t.log, 0, t.log[1])
end)

check.run("who hit it is out in the next moment: it hurts nobody, and all ends without a word", function()
	local t = flare({ { 0, 100 }, { 0, 900 }, { 30, 0 } }, { { 0, -100, 600 } })
	t.step(4); BossOrb.hit(t.run.orbs, BossOrb.list(t.run.orbs)[1].h, 2); BossRun.out(t.run, 2, "left")
	local l = t.step(80, function() check.eq(#BossRun.thrown_hits(t.run, BALLS(t)), 0) end)
	check.eq(#l, 0, "nobody is hurt by what is nobody's"); check.eq(#t.log, 0, t.log[1]); check.eq(BdxVM.live(t.vm) < 3, true)
end)

check.run("which light an orb's body goes with: the effect in its record (DATA his script: +64), for the mark on it; the record is his script's, asked anew", function()
	local t = flare({ { 2000, 0 } }, { { 0, -100, 400 }, { 200, -100, 400 } })
	t.step(4)
	local l, live = BossOrb.list(t.run.orbs), {}
	for h, r in pairs(t.boss.fx) do if r.id == 2 then live[h] = true end end
	for _, o in ipairs(l) do local h = BossOrb.light(t.run.orbs, o.h, t.vm); check.eq(live[h], true); live[h] = nil end
	check.eq(next(live), nil, "each its own"); check.eq(BossOrb.light(t.run.orbs, 5, t.vm), 0)
end)

check.run("a boss without orbs is never asked for thrown ones; a thread keeps who started it, not the whole line of them", function()
	local t = F.run({}, {})
	check.eq(t.run.orbs.n, 0)
	t.fight.attacks[1] = { handle = 1, atkp_row = 1636, flags = 0x101, owner_fighter = 1, shape = { pos = { 0, 0, 0 }, r = 50 } }
	check.eq(BossRun.thrown(t.run), false); BossOrb.appear(t.run.orbs, 2322); check.eq(BossRun.thrown(t.run), true)
	local BossParty, st, th = require("kh2sora.core.bossparty"), nil, {}
	st = BossParty.new(nil)
	local weak = setmetatable({}, { __mode = "k" })
	for i = 1, 200 do local n = {}; BossParty.started(st, n, 1, 0, th); weak[n] = i; th = n end
	collectgarbage(); collectgarbage()
	local n = 0; for _ in pairs(weak) do n = n + 1 end
	check.eq(n <= 2, true, n .. " kept"); check.eq(th.by ~= nil, true)
end)

-- ---------------------------------------------------------------- Heartless Angel: a thread for "the player" that asks his HP, strikes him, takes all but 1 and starts MP Charge
local function angel()
	code = {}
	add({ "push", 64 }, { "syscall", 0, 47 }, { "pop.sp", 0 }, { "push.d.wp", 4 }, { "pop.sp.d", 4 }, { "push.wp", 0 }, { "syscall", 2, 23 }, { "syscall", 1, 131 }, { "pop.sp.d", 48 },
		{ "push", "angel" }, { "push.d.sp", 0 }, { "syscall", 2, 20 }, { "pop.sp.d", 52 })
	local main = code
	code = {}
	local function player(n) add({ "syscall", 1, 3 }, { "pop.sp", n + 4 }) end
	add("angel", { "pop.sp", 0 }, { "push", 60 }, { "pop.sp", 12 }, "g1", { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", "g1" })
	player(16); add({ "push.sp", 16 }, { "syscall", 1, 84 }, { "push", 0 }, { "syscall", 1, 228 }, { "push", 1 }, { "sub" }, { "pop.sp", 32 })
	add({ "push.d.sp", 0 }, { "push", 1697 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.sp", 36 }, { "push.d.sp", 36 })
	player(16); add({ "push.sp", 16 }, { "push", 0 }, { "push", 0 }, { "syscall", 2, 17 }, { "push.d.sp", 36 }, { "syscall", 2, 13 })
	add({ "push", 0 }, { "push.d.sp", 32 }, { "sub" }, { "sltz" }, { "beqz", "gend" })
	player(16); add({ "push.sp", 16 }, { "push", 0 }, { "push.d.sp", 32 }, { "sub" }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 155 }, { "drop" })
	player(16); add({ "push.sp", 16 }, { "push.s", 1 }, { "syscall", 1, 353 }, "gend", { "ret" })
	return main, code
end
local function strike(n, hp, o)
	local main, more = angel()
	local def = F.def(main, { more = more, edit = function(d)
		d.tables.atkp[1697] = { power = 0, react = 3, flags = 0, refself = 2, type = 1, sub = 0, subs = {} }
		d.each, d.max_ctx, d.fighter_hp = {}, 160, true
	end })
	local A = require("lib.bdxasm")
	local _, labels = A.asm({ "x", { "ret" } }, { triggers = { [0] = "x" } })
	for e = 1, #def.bdx / 2 do -- (the entry of the thread: the one place that asks for row 1697 after a wait begins at `pop.sp 0, push 60`)
		if def.bdx:sub(17 + 2 * e, 17 + 2 * e + 9) == "\1\0\0\0\0\0\60\0\0\0" then def.each[e] = { size = 64, own = true } end
	end
	local at = {}; for i = 1, n do at[i] = { 300 * i, 0 } end
	return F.start(def, { at = at, hp = hp })
end

check.run("Heartless Angel takes every fighter in the same frame, each by his own HP: all but 1, then MP Charge; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = strike(n, function(id) return 40 + id end)
		t.step(80)
		local hp, mp, f = t.ev("hp"), t.ev("mpdrive"), nil
		check.eq(#hp, n); check.eq(#mp, n); check.eq(count(t.hits, "row", 1697), n)
		for _, e in ipairs(hp) do local id = BossFight.id_of(t.fight, e[2]); f = f or e.f; check.eq(e.f, f); check.eq(e[3], -(39 + id)) end
		for id = 1, n do check.eq(count(mp, 2, id), 1); check.eq(count(t.hits, "id", id), 1) end
		check.eq(BdxVM.live(t.vm), 1)
	end
end)

check.run("who has 1 HP keeps it, and his MP (DATA his script: nothing to take, nothing more is done); who is out by then stays down", function()
	local t = strike(4, function(id) return id == 2 and 1 or 60 end)
	t.step(30); BossRun.out(t.run, 3, "dead"); t.step(50)
	check.eq(#t.ev("hp"), 2); check.eq(count(t.ev("mpdrive"), 2, 2), 0); check.eq(count(t.ev("mpdrive"), 2, 3), 0); check.eq(count(t.hits, "id", 3), 0); check.eq(count(t.hits, "id", 2), 1)
	check.eq(#t.log, 0, t.log[1])
end)

check.run("the tables: his Angel's thread for each fighter; a fighter's HP is told to his script alone (Axel's floor asks and must hear 0)", function()
	local e = BossGen.EACH.sephiroth[5513]; check.eq(e.size, 64); check.eq(e.own, true); check.eq(BossGen.MAX_CTX.sephiroth, 160)
	check.eq(BossGen.FIGHTER_HP.sephiroth, true); check.eq(BossGen.FIGHTER_HP.axel, nil); check.eq(BossGen.FIGHTER_HP.roxas, nil)
	local t = F.run({}, { hp = function() return 50 end }); check.eq(F.call(t, 1, 84, { F.rec(t, W + 400, t.h(1)) }), 0)
end)

local real = F.real()
if real then
	local function act(name, n, o) -- him in that act, n fighters 5 m round him
		local at = {}; for i = 1, n do local a = 2 * math.pi * i / n; at[i] = { 500 * math.sin(a), 500 * math.cos(a) } end
		o = o or {}; o.at, o.hp = at, function() return 60 end
		local t = F.start(real, o); t.step(300); BossObj.act_engine(t.boss, name); t.evs, t.hits = {}, {}
		return t
	end
	check.run("REAL: the Angel: a flinching hit at GFR 189 of his motion stops it for all, one at 191 for nobody; one falls at 220: he stays down", function()
		for _, n in ipairs({ 1, 4, 8 }) do
			for _, c in ipairs({ { 189, 0 }, { 191, n } }) do
				local t = act("atk_hless_angel", n)
				local g = 0
				while t.boss.motion.slot ~= 205 or t.boss.motion.t < c[1] do t.step(1); g = g + 1; assert(g < 400) end
				check.eq(BossRun.hit_boss(t.run, 1, 10, 0, 3, {}), true); check.eq(BossObj.hurt_slot(t.boss.motion.slot), true, "a flinch")
				t.step(90); check.eq(#t.ev("hp"), c[2], n .. " fighters, hit at " .. c[1]); check.eq(#t.ev("mpdrive"), c[2]); check.eq(count(t.hits, "row", 1697), c[2])
				local f; for _, e in ipairs(t.ev("hp")) do f = f or e.f; check.eq(e.f, f, "the same frame") end
				check.eq(#t.log, 0, t.log[1])
			end
		end
		local t = act("atk_hless_angel", 4); local g = 0
		while t.boss.motion.slot ~= 205 or t.boss.motion.t < 220 do t.step(1); g = g + 1; assert(g < 400) end
		BossRun.out(t.run, 2, "dead"); t.step(60); check.eq(#t.ev("hp"), 3); for _, e in ipairs(t.ev("hp")) do check.eq(BossFight.id_of(t.fight, e[2]) ~= 2, true) end
	end)
	check.run("REAL: Shadow Flare: 10 orbs with a body round one; each hit one goes and is his who hit it; the last ones fly in", function()
		for _, n in ipairs({ 1, 4, 8 }) do
			local t = act("atk_shadow_flare_l", n)
			local g = 0
			while #BossOrb.list(t.run.orbs) < 10 do t.step(1); g = g + 1; assert(g < 200, #BossOrb.list(t.run.orbs)) end
			local l = BossOrb.list(t.run.orbs)
			for k = 1, 4 do BossOrb.hit(t.run.orbs, l[k].h, (k - 1) % n + 1) end
			t.step(3); check.eq(#BossOrb.list(t.run.orbs), 6)
			local own = 0; for _, r in pairs(t.fight.attacks) do if r.atkp_row == 1636 then own = own + 1; check.eq(r.owner_fighter ~= nil, true) end end
			check.eq(own, 4)
			-- each of the six meets him: a hit, or none while a blow of the sword just before keeps him safe (his hit group; with 4 fighters all six come in such a moment)
			local safe, block = 0, BossRun.report_block
			BossRun.report_block = function(run, r, id, h, how) if r.atkp_row == 1170 and how == "invuln" then safe = safe + 1 end return block(run, r, id, h, how) end
			t.step(440); BossRun.report_block = block
			check.eq(#BossOrb.list(t.run.orbs), 0); check.eq(count(t.hits, "row", 1170) + safe, 6, n .. " fighters: hits and safe"); check.eq(#t.log, 0, t.log[1])
		end
	end)
else print("SKIP REAL (KH2SORA_SEPH_GEN)") end
