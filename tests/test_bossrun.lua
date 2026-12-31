-- One boss fight frame by frame (core/bossrun.lua: what the boss entity's Think runs), with the hand-made test script
-- (core/bosstest.lua: walk to the nearest fighter, a fake attack every 2 s). Our own bytes and numbers, no KH2 data.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math")
require("kh2sora.core.bdxcall.obj")
require("kh2sora.core.bdxcall.battle")
require("kh2sora.core.bdxcall.world")
local BossRun = require("kh2sora.core.bossrun")
local BossTest = require("kh2sora.core.bosstest")
local BossFight = require("kh2sora.core.bossfight")
local BossObj = require("kh2sora.core.bossobj")
local Ring = require("kh2sora.core.ring")
local Clock = require("kh2sora.core.clock")

local EPS = 1e-6

-- fighters at boss-space spots (KH2 cm, y down); the boss starts at the ring's centre (0, 0, 0)
local function setup(spots, opts)
	opts = opts or {}
	local def = BossTest.def()
	local pos, ids, logs = {}, {}, {}
	for id, p in pairs(spots) do pos[id] = { p[1], p[2], p[3] }; ids[#ids + 1] = id end
	table.sort(ids)
	local run = BossRun.new({
		bytes = def.bdx, def = def, mode = opts.mode or "story", level = opts.level or 49, fighters = ids, rng = 7,
		pos = function(id) local p = pos[id]; if p then return p[1], p[2], p[3] end end,
		world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }), registry = BdxCall,
		log = function(l) logs[#logs + 1] = l end,
	})
	return run, pos, logs
end

check.run("the test script has every engine call it uses (missing=0) and is our own small program", function()
	local prog = BdxVM.load(BossTest.def().bdx)
	check.eq(#BdxCall.missing(prog), 0)
	local total = BdxCall.stats(prog)
	check.eq(total >= 8, true, "calls used: " .. total)
	check.eq(#BossTest.def().bdx < 1024, true)
end)

check.run("new: OBJ_INIT ran, the sheet is the fake one x rule 6, coverage counting is off in live play", function()
	local run = setup({ [1] = { 0, 0, 600 }, [2] = { 0, 0, -600 } })
	check.eq(run.vm.count_coverage, false)
	check.eq(BdxVM.peek(run.vm, run.fight.sheet_addr + 4), math.floor(1000 * BossFight.hp_scale(2) + 0.5))
	check.eq(run.boss.unit_args[2], 0, "Story = unit arg 2 is 0")
	check.eq(run.fight.level, 49)
	local d = setup({ [1] = { 0, 0, 600 } }, { mode = "data", level = 49 })
	check.eq(d.boss.unit_args[2], 1, "Data = unit arg 2 is 1"); check.eq(d.fight.level, 99, "Data stays 99")
end)

check.run("an attack's hit callback gets three values: its argument, the struck one's object, the attack; bone 0x4001 of the struck one is its body's middle (EXE)", function()
	local def = BossTest.def()
	local A = require("lib.bdxasm")
	local bytes, L = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"hitcb", { "pop.sp", 8 }, { "pop.sp", 4 }, { "pop.sp", 0 },
		{ "push.d.sp", 0 }, { "pop.wp", 16 }, { "push.d.sp", 8 }, { "pop.wp", 24 }, { "push.d.sp", 4 }, { "push.d.pop", 4 }, { "pop.wp", 20 }, -- (its handle)
		{ "push.d.sp", 4 }, { "push", 0x4001 }, { "push.wp", 64 }, { "syscall", 1, 83 }, { "memcpy.wp", 16, 48 }, { "ret" },
	}, { triggers = { [0] = "init" }, work = 96 })
	local run = BossRun.new({ bytes = bytes, def = def, mode = "story", level = 49, fighters = { 1, 2 }, rng = 7, pos = function(id) return 100 * id, -20, 50 end,
		world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }), registry = BdxCall, log = function() end })
	BossRun.frame(run)
	local function w(n) return BdxVM.peek(run.vm, BdxVM.WORK + n) end
	local function f(n) return BdxVM.b2f(w(n)) end
	local r = { handle = 4242, flags = 0x100, atkp_row = 7, callback = { entry = L.hitcb, arg = 77 } }
	BossRun.report_hit(run, r, 2); BossRun.frame(run)
	check.eq(w(16), 77, "its argument"); check.eq(w(20), BossFight.handle(run.fight, 2), "whom it hit"); check.eq(w(24), 4242, "the attack")
	check.near(f(48), 200, 0.01); check.near(f(52), -105, 0.01, "Sora: 85 up (DATA P_EX100 collision row type 1)"); check.near(f(56), 50, 0.01)
	-- an enemy that an attack of the player's met (core/bossrun.lua struck): this one, and another
	BossRun.struck(run, r, true, 10, -95, 30); BossRun.frame(run)
	check.eq(w(20), run.boss.handle, "itself"); check.near(f(52), -95, 0.01)
	BossRun.struck(run, r, false, 11, -96, 31); BossRun.frame(run)
	check.eq(w(20) ~= run.boss.handle and w(20) ~= 0 and BossFight.id_of(run.fight, w(20)) == nil, true, "somebody else, no player"); check.near(f(48), 11, 0.01)
	r.callback = nil; BossRun.struck(run, r, true, 0, 0, 0)
end)

check.run("the test script walks to the nearest fighter and turns to him", function()
	local run = setup({ [1] = { 0, 0, 600 }, [2] = { 0, 0, -1200 } })
	for _ = 1, 60 do BossRun.frame(run) end
	check.eq(run.boss.pos.z > 100, true, "walked toward fighter 1: z=" .. run.boss.pos.z)
	check.near(run.boss.pos.x, 0, 1e-3)
	check.near(run.boss.dir, 0, 1e-3, "faces +z")
	for _ = 1, 200 do BossRun.frame(run) end
	local d = 600 - run.boss.pos.z
	check.eq(d >= BossTest.NEAR - BossTest.SPEED - 1 and d <= BossTest.NEAR + 1, true, "stops near him: " .. d)
end)

check.run("a fake attack every 2 s (120 frames), held for a few frames then freed", function()
	local run = setup({ [1] = { 0, 0, 600 } })
	local made, live_max = 0, 0
	for _ = 1, 250 do -- swings at 120 and 240, the second freed at 250
		BossRun.frame(run)
		live_max = math.max(live_max, #BossFight.attacks_live(run.fight))
		BossRun.end_frame(run)
	end
	made = run.fight.atk_n or 0
	check.eq(made, 2, "two in 250 frames"); check.eq(live_max, 1)
	check.eq(#BossFight.attacks_live(run.fight), 0, "freed again")
end)

check.run("an attack in reach hits a fighter once; one out of reach is not hit", function()
	local run = setup({ [1] = { 0, 0, BossTest.NEAR }, [2] = { 0, 0, -2000 } })
	local hits = {}
	for _ = 1, 130 do
		BossRun.frame(run)
		for _, h in ipairs(BossRun.hits(run)) do
			hits[#hits + 1] = h.id
			check.eq(h.row, BossTest.ATKP)
			BossRun.report_hit(run, h.r, h.id)
		end
		BossRun.end_frame(run)
	end
	check.eq(table.concat(hits, ","), "1")
end)

-- Task 7 pre-live 1a: a beaten boss hurts nobody. KH2: at HP 0 the death routine EXE sets
-- obj+0x9B8 bit 2 (the battle object's hit handler skips him) and the mission event takes over his frames (re_deadboss,
-- core/bossfinish.lua). Ours: from HP 0 BossRun.hits is empty and BossRun.frame steps nothing (the hook path's hit lands
-- between two thinks: the next think's frame used to run his contexts and his attacks once more)
check.run("Task 7 1a: from HP 0 his attacks hit nobody and his frame runs nothing (EXE)", function()
	local run = setup({ [1] = { 0, 0, BossTest.NEAR } })
	local touching = false
	for _ = 1, 130 do
		BossRun.frame(run)
		if #BossRun.hits(run) > 0 then touching = true; break end
		BossRun.end_frame(run)
	end
	check.eq(touching, true, "an attack touches fighter 1")
	BossRun.hit_boss(run, 1, 1000000, 0, 0)
	check.eq(BossRun.state(run), "won")
	check.eq(#BossRun.hits(run), 0, "no hit after HP 0 (same frame)")
	local now, frames = run.fight.now, run.frames
	local evs = BossRun.frame(run)
	check.eq(run.fight.now, now, "the fight's clock stopped")
	check.eq(run.frames, frames, "no frame ran")
	check.eq(#evs, 0)
	check.eq(#BossRun.hits(run), 0, "no hit after HP 0 (next frame)")
	check.eq(#BossRun.boss_strikes(run), 0)
end)

-- Task 7 fix round 1 (review minor): the killing hit starts "dead" and no revenge after it, even with the meter full.
-- Boss fix wave A4: no hit checks at all now (KH2 checks at motion trigger 0x1C: tests/test_bossrevenge.lua)
check.run("Task 7 fix 1 / A4: no hit runs the revenge check, the killing hit neither (karma over the limit)", function()
	local run = setup({ [1] = { 0, 0, 600 } })
	local BF = require("kh2sora.core.bossfight")
	local orig, calls = BF.revenge_check, 0
	BF.revenge_check = function(f) calls = calls + 1; return orig(f) end
	run.boss.acts = run.boss.acts or {}
	run.boss.acts[BF.REVENGE] = run.boss.acts[BF.REVENGE] or { entry = 0 }
	local ok, err = pcall(function()
		BossRun.hit_boss(run, 1, 1, 50)
		check.eq(calls, 0, "a hit while alive is not checked (A4: the motion trigger is)")
		BossRun.hit_boss(run, 1, 1000000, 200)
		check.eq(BossRun.state(run), "won")
		check.eq(calls, 0, "the killing hit is not")
	end)
	BF.revenge_check = orig
	if not ok then error(err, 0) end
end)

check.run("touch: a ball or a line against a fighter's upright body (feet and head)", function()
	local ball = { pos = { 0, -50, 0 }, r = 100, line = false }
	check.eq(BossRun.touch(ball, 0, 0, 120), true, "inside reach + body radius")
	check.eq(BossRun.touch(ball, 0, 0, 400), false)
	check.eq(BossRun.touch({ pos = { 0, -300, 0 }, r = 10, line = false }, 0, 0, 0), false, "above his head")
	local line = { pos = { 0, -50, 500 }, from = { 0, -50, -500 }, r = 10, line = true }
	check.eq(BossRun.touch(line, 30, 0, 0), true); check.eq(BossRun.touch(line, 300, 0, 0), false)
end)

check.run("a fighter's hit: HP off the sheet, karma on the one meter; at 0 HP the fight is won by that fighter", function()
	local run = setup({ [1] = { 0, 0, 600 }, [2] = { 0, 0, -600 } })
	local a = run.fight.sheet_addr
	local hp0 = BdxVM.peek(run.vm, a)
	check.eq(BossRun.hit_boss(run, 1, 100, 30), true)
	check.eq(BdxVM.peek(run.vm, a), hp0 - 100); check.near(run.fight.karma, 30, EPS)
	BossRun.hit_boss(run, 2, 0, 20)
	check.near(run.fight.karma, 50, EPS, "one shared meter")
	check.eq(BossRun.hit_boss(run, 9, 100, 0), false, "not a fighter")
	BossRun.hit_boss(run, 2, hp0, 0)
	check.eq(BossRun.state(run), "won"); check.eq(run.fight.finisher, 2)
end)

check.run("out fighters are never a target; all out = lost", function()
	local run, pos = setup({ [1] = { 0, 0, 300 }, [2] = { 0, 0, -900 } })
	BossRun.frame(run)
	BossRun.out(run, 1, "dead")
	pos[1] = nil
	for _ = 1, 40 do BossRun.frame(run) end
	check.eq(run.boss.pos.z < 0, true, "now walks to fighter 2: z=" .. run.boss.pos.z)
	check.eq(BossRun.state(run), "on")
	BossRun.out(run, 2, "left")
	check.eq(BossRun.state(run), "lost")
end)

check.run("KH2 frames per server tick: from core/clock, at most MAX_FRAMES after a hitch", function()
	local c = Clock.new()
	check.eq(BossRun.due(c, 1 / 60), 1)
	check.eq(BossRun.due(c, 2 / 60), 2)
	check.eq(BossRun.due(c, 1.0), BossRun.MAX_FRAMES)
	check.eq(BossRun.due(c, 0), 0)
end)

check.run("gmod_yaw: KH2 yaw 0 faces +z = GMod +x (0 deg); +x (pi/2) = GMod -y (-90 deg)", function()
	check.near(BossRun.gmod_yaw(0), 0, EPS)
	check.near(BossRun.gmod_yaw(math.pi / 2), -90, EPS)
	local r = { x = 0, y = 0, z = 0, r = 900 }
	local gx, gy = Ring.to_gmod(r, math.sin(math.pi / 2), 0, math.cos(math.pi / 2))
	check.near(math.deg(math.atan2(gy, gx)), BossRun.gmod_yaw(math.pi / 2), 1e-3, "the same as Ring.to_gmod's axes")
end)

-- Task 0 item 2 (plan 3): the step budget is per server tick (all its KH2 frames together), refilled by begin_tick;
-- the context cap is the VM's default
check.run("begin_tick fills the VM's step budget; a spent budget waits for the next tick", function()
	local run = setup({ [1] = { 0, 0, 600 } })
	check.eq(run.vm.max_ctx, BdxVM.MAX_CTX)
	check.eq(BossRun.TICK_STEPS >= 4 * 1473, true, "headroom over the dry run's most per frame x MAX_FRAMES")
	BossRun.begin_tick(run)
	check.eq(run.vm.budget, BossRun.TICK_STEPS)
	BossRun.frame(run)
	check.eq(run.vm.budget < BossRun.TICK_STEPS, true, "the frame spent some")
	run.vm.budget = 0
	local x = run.boss.pos.z
	for _ = 1, 5 do BossRun.frame(run) end
	BossRun.begin_tick(run)
	for _ = 1, 30 do BossRun.frame(run) end
	check.eq(run.boss.pos.z > x, true, "goes on after the refill")
end)

-- Task 0 item 6a (plan 3): a fighter's hit fires the script's damage trigger, key 6 (EXE, the battle
-- object's hit handler), with the hit's damage record (its reaction kind at +0x26: the atkp row's EnemyReaction)
local A = require("lib.bdxasm")
local Battle = require("kh2sora.core.bdxcall.battle")
check.run("hit_boss fires trigger 6 with the damage record", function()
	local bytes = A.asm({
		"init", { "pop.sp", 0 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"dmg", { "pop.sp", 0 }, { "push.d.sp", 0 }, { "syscall", 2, 8 }, { "pop.wp", 0 }, { "push.d.sp", 0 },
		{ "pop.wp", 4 }, { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 }, { "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [6] = "dmg" }, work = 64 })
	local run = BossRun.new({ bytes = bytes, def = {}, mode = "story", level = 49, fighters = { 1 }, rng = 7,
		pos = function() return 0, 0, 600 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
	local W = BdxVM.WORK
	check.eq(BossRun.KEY_DAMAGE, 6)
	check.eq(BossRun.hit_boss(run, 1, 10, 0, 4), true)
	check.eq(BdxVM.peek(run.vm, W + 8), 1, "the trigger ran once")
	check.eq(BdxVM.peek(run.vm, W + 4), Battle.DMG, "its argument: the damage record")
	check.eq(BdxVM.peek(run.vm, W + 0), 1, "reaction 4 (a knock-back group) is a reaction")
	BossRun.hit_boss(run, 1, 10, 0, 0)
	check.eq(BdxVM.peek(run.vm, W + 8), 2)
	check.eq(BdxVM.peek(run.vm, W + 0), 0, "reaction 0 is not")
	check.eq(BossRun.hit_boss(run, 9, 10, 0, 4), false, "not a fighter")
	check.eq(BdxVM.peek(run.vm, W + 8), 2, "no trigger")
	-- the test boss has no trigger 6: a hit does nothing more
	local t = setup({ [1] = { 0, 0, 600 } })
	check.eq(BossRun.hit_boss(t, 1, 10, 0, 4), true)
end)

-- D-BOSS-60: held at 1 HP he is hit as before: trigger 6, his act's callback; the act "dead" only with the finisher
check.run("D-BOSS-60: at his last HP a swing still runs his damage trigger, a finisher ends the fight", function()
	local run = setup({ [1] = { 0, 0, 600 }, [2] = { 0, 0, 700 } })
	local a = run.fight.sheet_addr
	local logs = {}
	run.log = function(l) logs[#logs + 1] = l end
	local n, real = 0, BossObj.on_hit
	BossObj.on_hit = function(...) n = n + 1; return real(...) end
	for i = 1, 3 do local ok, spared = BossRun.hit_boss(run, i % 2 + 1, 1000000, 0, 3, { ks1 = 0, kills = false }); check.eq(ok, true); check.eq(spared, true) end
	BossObj.on_hit = real
	check.eq(n, 3, "each one is a hit"); check.eq(BdxVM.peek(run.vm, a), 1); check.eq(BossRun.state(run), "on"); check.eq(run.dead, nil)
	for _ = 1, 60 do BossRun.frame(run) end
	check.eq(BossRun.state(run), "on", "he fights on")
	BossRun.hit_boss(run, 1, 1000000, 0, 7, { ks1 = 0, kills = true })
	check.eq(BossRun.state(run), "won"); check.eq(run.dead, true); check.eq(run.fight.finisher, 1)
end)

-- plan 3 Task 3: the def's hooked motion sets and its exact-motions flag reach the object (BossObj.motion_len looks the
-- hooked set up first, EXE; before, BossRun.new passed only `motions`)
check.run("the def's motion sets reach the boss object", function()
	local BossObj = require("kh2sora.core.bossobj")
	local bytes = A.asm({ "init", { "pop.sp", 0 }, { "ret" }, "main", { "halt" }, { "b", "main" } },
		{ triggers = { [0] = "init", [1] = "main" }, work = 64 })
	local sets = { [161] = { [0] = { len = 78, loop_top = 18 } } }
	local run = BossRun.new({ bytes = bytes, def = { motions = { [0] = { len = 212, loop_top = 0 } }, motion_sets = sets,
		motions_exact = true }, mode = "story", level = 49, fighters = { 1 }, rng = 7,
		pos = function() return 0, 0, 600 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
	check.eq(run.boss.def.motion_sets, sets)
	check.eq(run.boss.def.motions_exact, true)
	run.boss.motion.hook = 161
	check.eq((BossObj.motion_len(run.boss, 0)), 78, "set 161's own slot 0")
end)

-- ------------------------------------------------------------------ plan 5 Task 2: trigger 16 and the ground wave
-- Our own small script with the shape of his (DATA B_EX390 listing OBJ_ANMATR_EFFECT, L120, L191, L371, L393): trigger 16
-- with element 71 starts a magic thread that reads the element's place, then places an attack 1930 at 150, 250, 450 and
-- 650 cm from it along his facing (71 is 9.18 m behind him: the wave runs up the way he came), after waits of 4, 4, 4 and 2 GFR; radius (100, 500), time (12, 100, 300).
local W = BdxVM.WORK
local WAVE = 128 -- work memory: +0 place, +16 facing, +32 step, +48 spot
local function wave_src()
	local s = {
		"init", { "pop.wp", 4 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"anm", { "pop.wp", 100 }, { "pop.wp", 104 }, { "pop.wp", 108 }, { "push.d.wp", 112 }, { "push", 1 }, { "add" }, { "pop.wp", 112 },
		{ "push.d.wp", 104 }, { "push", 71 }, { "sub" }, { "bnez", "no" },
		{ "push", "wave" }, { "push", 0 }, { "syscall", 2, 20 }, { "drop" },
		"no", { "ret" },
		"wave", { "pop.wp", 116 }, { "push.d.wp", 100 }, { "syscall", 0, 53 }, { "memcpy.wp", 16, WAVE },
	}
	for _, w in ipairs({ { 4, 150 }, { 4, 250 }, { 4, 450 }, { 2, 650 } }) do
		for _ = 1, w[1] do s[#s + 1] = { "halt" } end
		for _, i in ipairs({
			{ "push.wp", 0 }, { "syscall", 1, 201 }, { "memcpy.wp", 16, WAVE + 16 },
			{ "push.wp", WAVE + 16 }, { "push.s", w[2] }, { "syscall", 0, 36 }, { "memcpy.wp", 16, WAVE + 32 },
			{ "push.wp", WAVE }, { "push.wp", WAVE + 32 }, { "syscall", 0, 4 }, { "memcpy.wp", 16, WAVE + 48 },
			{ "push.wp", 0 }, { "push", 1930 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 120 },
			{ "push.d.wp", 120 }, { "push.s", 100 }, { "push.s", 500 }, { "syscall", 2, 11 },
			{ "push.d.wp", 120 }, { "push.wp", WAVE + 48 }, { "syscall", 2, 12 },
			{ "push.d.wp", 120 }, { "push.s", 12 }, { "push.s", 100 }, { "push.s", 300 }, { "syscall", 2, 62 },
		}) do s[#s + 1] = i end
	end
	s[#s + 1] = { "ret" }
	return s
end
local function wave_run(trig, fighters, fx)
	local bytes = A.asm(wave_src(), { triggers = trig, work = 256 })
	local pos, ids, logs = {}, {}, {}
	for id, p in pairs(fighters) do pos[id] = p; ids[#ids + 1] = id end
	table.sort(ids)
	return BossRun.new({ bytes = bytes, mode = "story", level = 49, fighters = ids, rng = 7,
		def = { motions = { [0] = { len = 60 }, [201] = { len = 266, ft = { { 1, 214, { 71 } } } } }, motions_exact = true, fx = fx,
			tables = { atkp = { [1930] = { power = 150, react = 4 } } } },
		pos = function(id) local p = pos[id]; if p then return p[1], p[2], p[3] end end,
		world = Ring.world({ x = 0, y = 0, z = 0, r = 3000 }), registry = BdxCall,
		log = function(l) logs[#logs + 1] = l end }), pos, logs
end
local FX71 = { el = { [71] = { loop = false, total = 120, bone = 0x4000, flags = 3, off = { 0, 0, 918 } } } }

check.run("trigger 16 gets (his handle, element, effect handle) in the frame the motion passes it; no trigger, no hook", function()
	local BossObj = require("kh2sora.core.bossobj")
	check.eq(BossRun.KEY_ANMATR, 16)
	local run = wave_run({ [0] = "init", [1] = "main", [16] = "anm" }, { [1] = { 0, 0, 500 } }, FX71)
	BossObj.motion_start(run.boss, 201, 0, 0)
	local at
	for _ = 1, 230 do
		BossRun.frame(run)
		if not at and BdxVM.peek(run.vm, W + 112) == 1 then at = math.floor(run.boss.motion.t) end
	end
	check.eq(at, 214)
	check.eq(BdxVM.peek(run.vm, W + 112), 1, "once")
	check.eq(BdxVM.peek(run.vm, W + 108), run.boss.handle); check.eq(BdxVM.peek(run.vm, W + 104), 71)
	check.eq(BdxVM.peek(run.vm, W + 100), BossObj.FX0 + 16)
	check.eq(wave_run({ [0] = "init", [1] = "main" }, { [1] = { 0, 0, 500 } }, FX71).boss.on_anmatr, nil)
	-- a build without the table: the script still hears of the element, with handle 0 (KH2 EXE)
	run = wave_run({ [0] = "init", [1] = "main", [16] = "anm" }, { [1] = { 0, 0, 500 } }, nil)
	BossObj.motion_start(run.boss, 201, 0, 210)
	for _ = 1, 10 do BossRun.frame(run) end
	check.eq(BdxVM.peek(run.vm, W + 112), 1); check.eq(BdxVM.peek(run.vm, W + 100), 0)
end)

check.run("ground wave, 6 fighters: attacks 1930 along his facing, one hit per attack for each fighter in its path, high ones too", function()
	local BossObj = require("kh2sora.core.bossobj")
	for _, yaw in ipairs({ 0, math.pi / 2 }) do
		local s, c = math.sin(yaw), math.cos(yaw)
		local function spot(ahead, side, up) return { s * ahead + c * side, -(up or 0), c * ahead - s * side } end
		local run, pos = wave_run({ [0] = "init", [1] = "main", [16] = "anm" }, {
			[1] = spot(-918 + 150, 0), [2] = spot(-918 + 350, 0), [3] = spot(-918 + 150, 300), [4] = spot(-918 + 350, -300),
			[5] = spot(-918 + 650, 0, 250), [6] = spot(-918 + 650, 0, 500 + BossRun.BODY_R + 10) }, FX71)
		BossObj.set_yaw(run.boss, yaw)
		BossObj.motion_start(run.boss, 201, 0, 210)
		local made, hits, n0, per = {}, { 0, 0, 0, 0, 0, 0 }, nil, {}
		for i = 1, 80 do
			BossRun.frame(run)
			local live = {}
			for _, r in ipairs(BossFight.attacks_live(run.fight)) do
				live[r.handle] = r
				local m = made[r.handle]
				if not m then
					n0 = n0 or i
					m = { at = i - n0, live = 0, r = r }
					made[#made + 1], made[r.handle] = m, m
					check.eq(r.atkp_row, 1930)
				end
				m.live = m.live + 1
			end
			for _, h in ipairs(BossRun.hits(run)) do
				hits[h.id] = hits[h.id] + 1
				local k = h.r.handle .. "|" .. h.id
				per[k] = (per[k] or 0) + 1
				BossRun.report_hit(run, h.r, h.id, h)
			end
			BossRun.end_frame(run)
			if i == 40 then pos[3] = spot(-918 + 650, 0); pos[4] = spot(-918 + 450, 0) end -- into the spots after the wave
		end
		check.eq(#made, 4)
		for i, w in ipairs({ { 0, 150 }, { 4, 250 }, { 8, 450 }, { 10, 650 } }) do
			local m, p = made[i], made[i].r.shape.pos
			local want = spot(-918 + w[2], 0)
			check.eq(m.at, w[1], "wave " .. i .. " GFR")
			check.near(p[1], want[1], 0.1); check.near(p[3], want[3], 0.1)
			check.eq(m.live, 12, "live 12 GFR (attack_set_time)")
		end
		for k, n in pairs(per) do check.eq(n, 1, k) end
		check.eq(hits[1], 1, "150 cm: the balls at 150 and 250, each a group of its own (-1): safe from the second (EXE)")
		check.eq(hits[2], 1, "350 cm: the balls at 250 and 450, the same")
		check.eq(hits[3], 0); check.eq(hits[4], 0)
		check.eq(hits[5], 1, "250 cm up over the last spot"); check.eq(hits[6], 0, "over the second radius")
	end
end)

check.run("attack_set_time: the radii go from its own pair to the set ones on a quarter sine, then it is freed", function()
	local run = wave_run({ [0] = "init", [1] = "main" }, { [1] = { 0, 0, 2000 } }, nil)
	local r = { handle = 1, flags = 0x101, atkp_row = 1930, shape = { pos = { 0, 0, 0 }, r = 100, r2 = 500, set_r = 100, set_r2 = 500, time = { frames = 12, t = 0, r_from = 40, r_to = 300 } } }
	run.fight.attacks[1] = r
	for _ = 1, 6 do BossRun.frame(run) end
	local s = math.sin(math.pi / 4)
	check.near(r.shape.r, 40 + 60 * s, 1e-3); check.near(r.shape.r2, 300 + 200 * s, 1e-3)
	for _ = 7, 12 do BossRun.frame(run) end
	check.near(r.shape.r, 100, 1e-3); check.eq(#BossFight.attacks_live(run.fight), 1)
	BossRun.frame(run)
	check.eq(#BossFight.attacks_live(run.fight), 0)
end)

check.run("a script attack's two radii: an upright ellipsoid; a ball when they are equal; a line ignores the second", function()
	local a = { pos = { 0, 0, 0 }, r = 55, r2 = 600 }
	check.eq(BossRun.touch(a, 0, -500, 0), true); check.eq(BossRun.touch(a, 0, -640, 0), false)
	check.eq(BossRun.touch(a, 80, 0, 0), true); check.eq(BossRun.touch(a, 90, 0, 0), false)
	check.eq(BossRun.touch({ pos = { 0, 0, 0 }, r = 55, r2 = 55 }, 0, -100, 0), false)
	check.eq(BossRun.touch({ pos = { 0, 0, 0 }, from = { 0, 0, 500 }, line = true, r = 50, r2 = 600 }, 0, 0, 250), true)
	check.eq(BossRun.touch({ pos = { 0, 0, 0 }, from = { 0, 0, 500 }, line = true, r = 50, r2 = 600 }, 0, -300, 250), false)
end)

check.run("D-BOSS-546: the four new bosses' blows meet KH2's five balls on Sora: over a ring 80 cm high from half a metre up (it met him up to 1.1 m); who lies, is held, or fights an older boss: as before", function()
	local BossGen = require("kh2sora.core.bossgen")
	local function gen(ai) return { v = 1, ai = ai, motions = { [0] = { len = 10, loop_top = 0 } }, fx = { el = {} }, sheets = {}, kin = {} } end
	for _, n in ipairs({ "saix", "xaldin", "xigbar", "larxene" }) do check.eq(BossGen.def(n, gen("x")).body, BossGen.BALLS, n) end
	for _, n in ipairs({ "roxas", "axel", "sephiroth" }) do check.eq(BossGen.def(n, gen("x")).body, nil, n) end
	local B = BossGen.BALLS
	local ring = { pos = { 0, 0, 0 }, r = 600, r2 = 80 }
	check.eq(BossRun.touch(ring, 100, -40, 0, B), true); check.eq(BossRun.touch(ring, 100, -60, 0, B), false)
	check.eq(BossRun.touch(ring, 100, -100, 0), true, "the older ones' body")
	check.eq(BossRun.touch({ pos = { 0, -170, 0 }, r = 10 }, 0, 0, 0, B), false, "over his head"); check.eq(BossRun.touch({ pos = { 0, -140, 0 }, r = 10 }, 0, 0, 0, B), true)
	check.eq(BossRun.touch({ pos = { 0, 0, 300 }, from = { 0, 0, -300 }, line = true, r = 20 }, 0, 0, 0, B), false, "a line on the floor, under his knees")
	-- in a fight: the same ring, his feet 90 cm up
	local function hits(body, more)
		local def = BossTest.def(); def.body = body
		local pos = { 0, -90, 200 }
		local o = { bytes = def.bdx, def = def, mode = "story", level = 49, fighters = { 1 }, rng = 7, pos = function() return pos[1], pos[2], pos[3] end,
			world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }), registry = BdxCall, log = function() end }
		for k, v in pairs(more or {}) do o[k] = v end
		local run = BossRun.new(o)
		run.fight.attacks = { { handle = 1, flags = 0x101, atkp_row = 1930, sub = 0, shape = { pos = { 0, 0, 0 }, r = 600, r2 = 80 } } }
		return #BossRun.hits(run)
	end
	check.eq(hits(nil), 1); check.eq(hits(B), 0)
	check.eq(hits(B, { lies = function() return true end }), 1, "thrown down: his balls lie on the floor")
end)

check.run("attack_set_radius while a time runs, and a second attack_set_time, aim at the radii set last (KH2 reads +0x104 live)", function()
	local run = wave_run({ [0] = "init", [1] = "main" }, { [1] = { 0, 0, 2000 } }, nil)
	local vm, f = run.vm, BdxVM.f2b
	local function call(id, a) return (BdxCall.get(2, id).fn(vm, a, run.ctx, { tag = "t" }) or {})[1] end
	local h = call(10, { run.boss.handle, 1930, -1, 0 })
	call(11, { h, f(100), f(500) })
	call(62, { h, f(12), f(40), f(300) })
	for _ = 1, 3 do BossRun.frame(run) end
	call(11, { h, f(200), f(800) })
	for _ = 4, 12 do BossRun.frame(run) end
	local sh = run.fight.attacks[h].shape
	check.near(sh.r, 200, 1e-3); check.near(sh.r2, 800, 1e-3)
	call(62, { h, f(4), f(10), f(0) }) -- r2 <= 0: the set one
	for _ = 1, 4 do BossRun.frame(run) end
	check.near(sh.r, 200, 1e-3); check.near(sh.r2, 800, 1e-3); check.eq(#BossFight.attacks_live(run.fight), 1)
	BossRun.frame(run)
	check.eq(#BossFight.attacks_live(run.fight), 0)
end)

-- Roxas' own (DATA B_EX390.bdx L38): the clash's last blow binds element 70 on whom it hit
check.run("trigger 15: his attack met somebody: whom and which attack; a stop by a Guard is none, invulnerable frames are one", function()
	local bytes = A.asm({ "init", { "pop.wp", 4 }, { "ret" }, "main", { "halt" }, { "b", "main" },
		"met", { "pop.wp", 8 }, { "pop.wp", 12 }, { "push.d.wp", 8 }, { "syscall", 2, 25 }, { "pop.wp", 16 }, { "push.d.wp", 20 }, { "push", 1 }, { "add" }, { "pop.wp", 20 }, { "ret" } },
		{ triggers = { [0] = "init", [1] = "main", [15] = "met" }, work = 64 })
	local run = BossRun.new({ bytes = bytes, def = { motions = { [0] = { len = 90, loop_top = 0 } }, motions_exact = true }, mode = "story", level = 49, fighters = { 1, 2 }, rng = 7,
		pos = function() return 0, 0, 100 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
	local r = { handle = 0x100000, atkp_row = 1836, flags = 0, shape = { r = 0 } }
	run.fight.attacks[r.handle] = r
	local function w(a) return BdxVM.peek(run.vm, BdxVM.WORK + a) end
	BossRun.report_hit(run, r, 2)
	check.eq(w(12), BossFight.handle(run.fight, 2)); check.eq(w(16), 1836); check.eq(w(20), 1)
	BossRun.report_block(run, r, 1, nil, "guard"); check.eq(w(20), 1)
	BossRun.report_block(run, r, 1, nil, "invuln"); check.eq(w(20), 2)
end)

check.run("the blow after a lost clash and after a missed Reversal: only the one he held in it; everything else hits everybody (D-BOSS-95)", function()
	local BossGen = require("kh2sora.core.bossgen")
	local rows = BossGen.CLASH_ROWS.roxas
	check.eq(rows[1836] and rows[1910], true); check.eq(BossGen.CLASH_ROWS.other, nil)
	local function hit_by(row, held, script, clash)
		local def = { motions = { [0] = { len = 90, loop_top = 0 } }, motions_exact = true, tables = { atkp = { [row] = { power = 100 } } }, clash_rows = clash }
		local run = BossRun.new({ bytes = A.asm({ "main", { "halt" }, { "b", "main" } }, { triggers = { [1] = "main" }, work = 64 }), def = def, mode = "data", level = 99,
			fighters = { 1, 2, 3, 4 }, rng = 7, pos = function(id) return id * 60, 0, 100 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
		BossRun.frame(run)
		run.fight.captured = held and BossFight.handle(run.fight, held) or nil
		local s = { pos = { 0, -100, 0 }, r = 1000 }
		run.fight.attacks[0x100000] = { handle = 0x100000, atkp_row = row, sub = 0, flags = 0x101, owner = run.boss.handle, shape = s, shapes = { s }, motion = not script or nil, key = "m1:w1", g = 0 }
		if held == 4 then BossRun.out(run, 4, "dead") end
		local ids = {}
		for _, h in ipairs(BossRun.hits(run)) do ids[#ids + 1] = h.id end
		table.sort(ids)
		return table.concat(ids, ",")
	end
	for _, script in ipairs({ false, true }) do
		for _, row in ipairs({ 1836, 1910 }) do
			check.eq(hit_by(row, 2, script, rows), "2"); check.eq(hit_by(row, 4, script, rows), "", "he is out: nobody"); check.eq(hit_by(row, nil, script, rows), "", "he held nobody")
			check.eq(hit_by(row, 2, script, nil), "1,2,3,4", "another boss's row")
		end
		check.eq(hit_by(1820, 2, script, rows), "1,2,3,4")
	end
end)

check.run("Data Axel plan Task 20: with KH2's start scene he begins behind the middle, on the line to the one who called him, facing him; without it in the middle", function()
	for _, dir in ipairs({ 0, 0.8, -2.5 }) do
		local def = BossTest.def()
		def.start_at = { 165, 185 }
		local function new() return BossRun.new({ bytes = def.bdx, def = def, mode = "story", level = 49, fighters = { 1 }, rng = 7, dir = dir, registry = BdxCall,
			pos = function() return 185 * math.sin(dir), 0, 185 * math.cos(dir) end, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) }) end
		local b = new().boss
		check.near(b.pos.x, -165 * math.sin(dir), 1e-9); check.near(b.pos.z, -165 * math.cos(dir), 1e-9); check.near(b.dir, dir, 1e-6)
		def.start_at = nil
		b = new().boss; check.eq(b.pos.x, 0); check.eq(b.pos.z, 0)
	end
end)

check.run("D-BOSS-472: he stands in motion 0 before his script's first line (EXE): moving and with the parts it hides gone, also when it starts none", function()
	local Draw = require("kh2sora.core.bossdraw")
	local function first(def, init)
		local code = { "init" }
		for _, i in ipairs(init or {}) do code[#code + 1] = i end
		for _, i in ipairs({ { "ret" }, "main", { "halt" }, { "b", "main" } }) do code[#code + 1] = i end
		local run = BossRun.new({ bytes = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 }), def = def, mode = "data", level = 99,
			fighters = { 1 }, rng = 7, pos = function() return 0, 0, 350 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
		local out = {}
		for i = 1, 100 do BossRun.frame(run); out[i] = Draw.now(run.boss) or false; BossRun.end_frame(run) end
		return out, run
	end
	local function def(stands, slot) return { motions = { [slot or 0] = { len = 240, loop_top = 0 } }, motions_exact = true, stands = stands } end
	local l, run = first(def(true))
	check.eq(l[1] and l[1].slot, 0, "from the first frame"); check.eq(l[1].blend, 0); check.eq(l[1].speed, 1)
	check.near(l[100].frame, 99, 1.01, "it runs on"); check.eq(run.boss.motion.n, 1, "started once")
	check.eq(first(def(nil))[100], false, "whoever is not named (a small enemy): as he was")
	check.eq(first(def(true, 5))[100], false, "no motion 0: none")
end)

check.run("D-BOSS-472: an event runs (1,34) as long as KH2's start scene; none without the scene, none for whoever is not named", function()
	local function ran(len, stands)
		local def = { motions = { [0] = { len = 240, loop_top = 0 } }, motions_exact = true, stands = stands, start = len and { len = len, shots = {} } or nil }
		local run = BossRun.new({ bytes = A.asm({ "main", { "halt" }, { "b", "main" } }, { triggers = { [1] = "main" }, work = 64 }), def = def, mode = "data", level = 99,
			fighters = { 1 }, rng = 7, pos = function() return 0, 0, 350 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
		local n = run.ctx.event() and 1 or 0
		for _ = 1, 400 do BossRun.frame(run); n = n + (run.ctx.event() and 1 or 0); BossRun.end_frame(run) end
		return n
	end
	check.eq(ran(300, true), 300); check.eq(ran(nil, true), 0); check.eq(ran(300, nil), 0)
end)
