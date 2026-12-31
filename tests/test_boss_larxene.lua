-- Data Larxene's own things (core/boss_larxene.lua) and what the shared files do for her: several bodies about one player, Raigou's bolts for every fighter, Merge.
-- Made-up scripts and numbers, no KH2 data. Her real script: tools/boss_larxene_sim.lua, and the last part here when GMODSORA_LARXENE_GEN names a gen table of a build.
local check = require("lib.check")
local A, K = require("lib.bdxasm"), require("lib.bosskin_fix")
local BdxVM, BossGen, BossRun, BossKin = require("kh2sora.core.bdxvm"), require("kh2sora.core.bossgen"), require("kh2sora.core.bossrun"), require("kh2sora.core.bosskin")
local BossFight, BossObj, BossCmd = require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bosscmd")
local function gen(ai) return { v = 1, ai = ai or "x", motions = { [0] = { len = 10, loop_top = 0 } }, fx = { el = {} }, sheets = {} } end

check.run("her room's rows", function()
	local d = BossGen.def("larxene", gen())
	check.eq(d.ring, 850); check.eq(BossGen.stop("larxene", 850), 752); check.eq(BossGen.CAMERA.larxene, 1255); check.eq(BossGen.STOP_SELF.larxene, true)
	check.eq(BossGen.EDGE.larxene.fighter, 90); check.eq(BossGen.EDGE.larxene.self, 90); check.eq(d.leap, nil); check.eq(d.room_pos, nil)
	check.eq(d.start_at, nil, "only with the scene")
	local t = gen(); t.start = { len = 300, shots = {} }
	check.eq(BossGen.def("larxene", t).start_at[1], 195); check.eq(BossGen.def("larxene", t).start_at[2], 156)
	check.eq(d.modes.story, nil); check.eq(d.kin[2402].max, 5)
	check.eq(d.ring_less, true, "no room for all of it: the host's smaller ring")
	for r = 508, 850, 38 do check.eq(BossGen.stop("larxene", r) > 195 + 90, true, "she and Sora start inside where they may walk, r " .. r) end -- (508 = the setting's least, 200 u)
end)

check.run("Raigou's turn: 0.08 in the file, half of it at 60 steps a second (EXE); only that number, only there", function()
	local at = 16 + 2 * 16904 + 2
	local head = string.rep("\1", at)
	local F08, F04 = "\10\215\163\61", "\10\215\35\61"
	check.near(BdxVM.b2f(0x3D23D70A), 0.04, 1e-8)
	check.eq(BossGen.def("larxene", gen(head .. F08 .. F08 .. "end")).bdx, head .. F04 .. F08 .. "end")
	check.eq(BossGen.def("larxene", gen(head .. "abcdend")).bdx, head .. "abcdend", "another script: as it is")
	check.eq(BossGen.def("larxene", gen("x")).bdx, "x")
	check.eq(BossGen.def("axel", gen(head .. F08)).bdx, head .. F08)
end)

-- ------------------------------------------------------------------ whom a body is about
local FAR = { { 300, 0 }, { -300, 0 }, { 0, 300 }, { 0, -300 }, { 500, 0 }, { -500, 0 }, { 0, 500 }, { 0, -500 } }
local function some(n) local l = {}; for i = 1, n do l[i] = { FAR[i][1], FAR[i][2] } end return l end
local function pick(t, h) local V = t.view(h); return BossFight.pick_target(V.fight, V.fight.now) end
local function place(t, h, x, z) local o = t.view(h).boss; o.pos.x, o.pos.z = x, z end
local function shout(t, h) t.call(h, 1, 90, K.W, K.W + 200, 0) end -- (its own record at W0, "hop")

check.run("the two bodies choose each for herself; who answers a call goes for the caller's, until that act is over (4, 8 fighters)", function()
	for _, n in ipairs({ 4, 8 }) do
		local t = K.fight({ at = some(n), form = true })
		local a, b = t.run.boss.handle, t.add(30)
		t.step(2)
		place(t, a, 280, 0); place(t, b, -280, 0); for _, h in ipairs({ a, b }) do BossFight.repick(t.view(h).fight) end
		check.eq(pick(t, a), 1); check.eq(pick(t, b), 2, "each her own")
		shout(t, a); t.step(1)
		check.eq(t.view(b).boss.act, "form"); check.eq(pick(t, b), 1, "the caller's"); check.eq(pick(t, a), 1)
		place(t, a, -280, 0); BossFight.repick(t.view(a).fight); t.step(3)
		check.eq(pick(t, a), 1, "one for all of them to the end"); check.eq(pick(t, b), 1)
		t.step(12)
		check.eq(t.view(b).boss.act, nil); check.eq(pick(t, b), 2, "her own again"); check.eq(pick(t, a), 2)
	end
end)

check.run("the one they are about goes down: another for all of them, the same", function()
	local t = K.fight({ at = some(4), form = true })
	local a, b = t.run.boss.handle, t.add(30)
	t.step(2); place(t, a, 280, 0); place(t, b, -280, 0); BossFight.repick(t.view(a).fight)
	check.eq(pick(t, a), 1)
	shout(t, a); t.step(1)
	BossRun.out(t.run, 1, "dead")
	local one = pick(t, b)
	check.eq(one, 2, "the nearest to who asks first"); check.eq(pick(t, a), 2)
	t.step(2); check.eq(pick(t, a), 2)
end)

check.run("a hit that begins another act ends it; a body that is made is about its maker's one, until its first act is over", function()
	local t = K.fight({ at = some(4), form = true })
	local a, b = t.run.boss.handle, t.add(30)
	t.step(2); place(t, a, 280, 0); place(t, b, -280, 0); BossFight.repick(t.view(a).fight); pick(t, a)
	shout(t, a); t.step(1); check.eq(pick(t, b), 1)
	local on_hit = BossObj.on_hit
	BossRun.hit_boss(t.run, 2, 1, 0, 0, { h = b }); check.eq(pick(t, b), 1, "a hit that changes nothing")
	BossObj.on_hit = function(o, rec) BossObj.act_start(o, "hop"); return on_hit(o, rec) end
	BossRun.hit_boss(t.run, 2, 1, 0, 0, { h = b }); BossObj.on_hit = on_hit
	check.eq(pick(t, b), 2)
	place(t, a, 280, 0); BossFight.repick(t.view(a).fight); check.eq(pick(t, a), 1)
	local c = t.call(a, 1, 0, K.ID)
	check.eq(c ~= 0, true); t.step(1); place(t, c, -280, 0)
	check.eq(pick(t, c), 1)
	t = K.fight({ at = some(4) }) -- (without `with`: as any object, Saix's claymore)
	t.step(1); place(t, t.run.boss.handle, 280, 0); BossFight.repick(t.run.fight); pick(t, t.run.boss.handle)
	c = t.call(t.run.boss.handle, 1, 0, K.ID); t.step(1); place(t, c, -280, 0); BossFight.repick(t.view(c).fight); check.eq(pick(t, c), 2)
end)

-- ------------------------------------------------------------------ Raigou's bolts
check.run("a thread with `target`: one for each fighter, its record's target copy is that one; it ends when he is out (1, 4, 8 fighters)", function()
	local BossParty = require("kh2sora.core.bossparty")
	local prog, L = A.asm({ "init", { "ret" }, "main", { "halt" }, { "b", "main" },
		"bolt", { "pop.sp", 0 }, "wait", { "halt" }, { "push.d.wp", 100 }, { "beqz", "wait" }, -- (until the test says go)
		{ "push.d.sp", 0 }, { "push.d.pop", 48 }, { "syscall", 1, 120 }, { "memcpy.sp", 16, 16 },
		{ "push.d.sp", 16 }, { "cvt.s.w" }, { "push.d.sp", 24 }, { "cvt.s.w" }, { "push", 100000 }, { "mul" }, { "add" }, { "push.d.wp", 104 }, { "add" }, { "pop.wp", 104 },
		{ "push.d.wp", 108 }, { "push", 1 }, { "add" }, { "pop.wp", 108 }, { "ret" } }, { triggers = { [0] = "init", [1] = "main" }, work = 5000 })
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, gone in ipairs({ false, n > 1 or nil }) do
			local def = K.def({}); def.bdx, def.kin = prog, nil
			local at = some(n)
			local run = BossRun.new({ bytes = prog, def = def, mode = "data", fighters = (function() local l = {}; for i = 1, n do l[i] = i end return l end)(), rng = 1, registry = require("kh2sora.core.bdxcall"),
				world = require("kh2sora.core.ring").world({ x = 0, y = 0, z = 0, r = 3000 }), pos = function(id) return at[id][1], 0, at[id][2] end, log = function() end })
			local vm, bolt = run.vm, L.bolt
			run.party = BossParty.new({ [bolt] = { size = 68, target = true } })
			local function call(s, i, ...) return (require("kh2sora.core.bdxcall").get(s, i).fn(vm, { ... }, run.ctx, {}) or {})[1] end
			local rec = call(0, 47, 68)
			BdxVM.poke(vm, rec + 4, run.boss.handle); BdxVM.poke(vm, rec + 48, call(1, 131, call(2, 23, rec)))
			BdxVM.poke(vm, rec + 52, call(2, 20, bolt, rec))
			BossRun.begin_tick(run); BossRun.frame(run); BossRun.frame(run)
			if gone then BossRun.out(run, 2, "dead"); BossRun.frame(run) end
			BdxVM.poke(vm, BdxVM.WORK + 100, 1); BossRun.frame(run)
			local want = 0
			for i = 1, n do if not (gone and i == 2) then want = want + at[i][1] + at[i][2] * 100000 end end
			check.eq(BdxVM.peek(vm, BdxVM.WORK + 108), gone and n - 1 or n, "threads"); check.eq(BdxVM.peek(vm, BdxVM.WORK + 104), want, "each at his own place")
		end
	end
	check.eq(BossGen.def("larxene", gen()).each[17212].size, 68); check.eq(BossGen.def("larxene", gen()).each[17212].target, true); check.eq(BossGen.def("larxene", gen()).each[17212].own, nil)
end)

-- ------------------------------------------------------------------ waiting for the other
check.run("she waits unseen for the other one (a five-body dash, the join): of several players one can strike that one without end, so after a while no hit moves her until she has come", function()
	local frame = BossGen.def("larxene", gen()).kin_frame
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, act in ipairs({ "atk_fdash_a_start", "atk_fdash_b_start", "atk_jinrai_start" }) do
			local t = K.fight({ at = some(n), edit = function(d) d.patn, d.patn_order = { [1] = { 0, 0, 0, 0, 0 } }, { 1 } end })
			local a, b = t.view(t.run.boss.handle).boss, t.view(t.add(30)).boss
			a.unit_args[1], a.act, a.act_th = 20, act, {}
			for _ = 1, 170 do frame(t.K) end
			check.eq(b.steady, nil, "as ever for three seconds")
			for _ = 1, 20 do frame(t.K) end
			check.eq(b.steady, n > 1 or nil, n .. " " .. act); check.eq(a.steady, nil)
			check.eq(BossObj.patn_rewrite(b, 3), n > 1 and 0 or 3)
			if n == 1 then
				for _ = 1, 700 do frame(t.K) end
				check.eq(b.steady, nil, "one player: as in KH2 for 15 seconds"); for _ = 1, 20 do frame(t.K) end; check.eq(b.steady, true, "then too: nothing hurts her while she waits for the join")
			end
			b.act = "combination_start"; frame(t.K); check.eq(b.steady, nil, "she comes")
			b.act = nil; frame(t.K); check.eq(b.steady, true); a.act, a.act_th = nil, nil; frame(t.K); check.eq(b.steady, nil, "nobody waits any more")
		end
	end
	local t = K.fight({ at = some(2) })
	local a, b = t.view(t.run.boss.handle).boss, t.view(t.add(30)).boss
	a.unit_args[1], a.act, a.act_th = 20, "atk_jinrai_start", {}
	for _ = 1, 190 do frame(t.K) end
	check.eq(b.steady, true); BossRun.out(t.run, 2, "left"); frame(t.K); check.eq(b.steady, nil, "one is left: as in KH2")
end)
check.run("a helper copy made in the very frame somebody presses Merge has not begun and hears no call: it goes after a while, a third body of hers would stay for minutes", function()
	local t = K.fight({ at = some(4), edit = function(d) d.kin_frame = BossGen.def("larxene", gen()).kin_frame end })
	local twin, helper, busy = t.add(30), t.add(31), t.add(21)
	t.step(1); local o = t.view(busy).boss
	for _ = 1, 100 do o.idles = nil; t.step(1) end
	check.eq(t.view(helper) ~= nil, true)
	for _ = 1, 25 do o.act = "atk"; t.step(1); o.act = nil end
	check.eq(t.view(helper), nil); check.eq(t.view(twin) ~= nil, true); check.eq(BossKin.obj(t.K, busy) ~= nil, true)
	helper = t.add(31); t.step(1); t.add(10); t.step(5); check.eq(t.view(helper), nil, "in Merge at once")
end)

-- ------------------------------------------------------------------ Merge
local function merge(t, id) return BossRun.press(t.run, id, 682, 0) end
local function capture(t, h, id) return t.call(h, 1, 29, (function() local v = t.view(h); BdxVM.poke(v.vm, K.W + 804, h); return K.W + 800 end)(),
	(function() local v = t.view(h); BdxVM.poke(v.vm, K.W + 820, BossFight.handle(t.run.fight, id)); return K.W + 816 end)(), 252, 0) end

check.run("one Merge at a time: with both bodies struck two players could each press one, and two of her would stay alone for good (4, 8 fighters)", function()
	local own = BossGen.def("larxene", gen())
	for _, n in ipairs({ 4, 8 }) do
		local at = {}; for i = 1, n do at[i] = { 60 * math.sin(i), 60 * math.cos(i) } end
		at[1], at[2] = { 100, 0 }, { -100, 0 }
		local t = K.fight({ at = at, edit = function(d) d.refuse = own.refuse end })
		local a, b = t.run.boss.handle, t.add(30)
		t.run.boss.unit_args[1] = 20
		t.step(2); place(t, a, 90, 0); place(t, b, -90, 0); for _, h in ipairs({ a, b }) do BossFight.repick(t.view(h).fight); pick(t, h) end
		t.step(1)
		local x, y = t.view(a).fight.pick, t.view(b).fight.pick
		check.eq(x ~= y, true); check.eq(BossCmd.view(t.run.fight, x), 682); check.eq(BossCmd.view(t.run.fight, y), 682)
		check.eq(merge(t, x), true); check.eq(capture(t, a, x) > 0, true)
		local ok, why = merge(t, y)
		check.eq(ok, false); check.eq(why, "merge")
		check.eq(t.word(b, 44), 0, "her script never heard of it")
		BossRun.let_go(t.run, x); t.step(1)
		t.add(10); check.eq(select(2, merge(t, y)), "merge", "the one that is made in it is still at it")
	end
end)

check.run("the camera of a script that names herself as its target: for the one she captures then, in his frame (EXE: the last value is only what it looks at)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = K.fight({ at = some(n) })
		local b = t.add(30); t.step(2)
		local V = t.view(b)
		BdxVM.poke(V.vm, K.W + 900, 0x3030); BdxVM.poke(V.vm, K.W + 804, b)
		t.call(b, 1, 157, K.W + 800, K.W + 900, K.W + 800)
		check.eq(capture(t, b, n) > 0, true)
		t.step(1)
		local cams = BossRun.cams(t.run)
		check.eq(cams[n] ~= nil, true, "he has it"); check.eq(cams[n].name, "00"); check.eq(cams[n].at, nil, "his own place")
		for i = 1, n - 1 do check.eq(cams[i], nil) end
		check.eq(BossRun.holds(t.run)[n].cam, "00")
	end
end)

check.run("who is held in Merge goes down or leaves: nobody is held, the fight goes on, the next one may (4 fighters)", function()
	local t = K.fight({ at = some(4) })
	local b = t.add(30); t.step(2)
	check.eq(capture(t, b, 3) > 0, true); t.step(1); check.eq(BossRun.holds(t.run)[3].slot, 252)
	BossRun.out(t.run, 3, "left"); t.step(1)
	check.eq(next(BossRun.holds(t.run)), nil); check.eq(BossRun.state(t.run), "on"); check.eq(BossRun.holding(t.run), nil)
	check.eq(capture(t, b, 2) > 0, true); t.step(1); check.eq(BossRun.holds(t.run)[2].slot, 252)
end)
