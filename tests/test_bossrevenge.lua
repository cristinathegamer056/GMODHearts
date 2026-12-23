-- Boss fix wave A4: the break-out (karma) check runs at motion frame trigger 0x1C, as KH2 does (EXE, the
-- motion trigger switch: case 0x1C, obj+0x6C8 bit 4 and karma (obj+0xD48) >= limit (obj+0xD4C) -> the act "revenge",
-- EXE), not after every hit. Made-up script and motion rows (core/bdxasm.lua), no KH2 data; 4 fighters.
local check = require("lib.check")
local BossObj = require("kh2sora.core.bossobj")
local BossFight = require("kh2sora.core.bossfight")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
local BossRun = require("kh2sora.core.bossrun")
local BossTest = require("kh2sora.core.bosstest")
local Ring = require("kh2sora.core.ring")
local A = require("lib.bdxasm")

check.run("BossObj: frame trigger 0x1C sets motion.revenge for the one frame the motion passes it", function()
	local o = BossObj.new({ motions = { [5] = { len = 30, loop_top = 0, ft = { { 0x1C, 12, {} } } } } })
	BossObj.motion_start(o, 5, 0)
	local at = {}
	for _ = 1, 65 do
		BossObj.tick(o, 1)
		if o.motion.revenge then at[#at + 1] = math.floor(o.motion.t) % 30 end
	end
	check.eq(#at, 2, "once per pass (two loops of 30 in 65 frames)"); check.eq(at[1], 12); check.eq(at[2], 12)
	check.eq(o.motion.trigger, 0, "0x1C is not one of check_trigger's bits (9..12)")
end)

-- his script: OBJ_INIT keeps his handle, sets sheet 1, starts motion 5 (a 30-GFR loop with 0x1C at GFR 10)
local function def5()
	local def = BossTest.def()
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 5 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.motions = { [5] = { len = 30, loop_top = 0, ft = { { 0x1C, 10, {} } } } }
	return def
end
local AT = { { 400, 0, 0 }, { 150, 0, 0 }, { 0, 0, 500 }, { -600, 0, 0 } }
local function run4()
	local def = def5()
	local run = BossRun.new({ bytes = def.bdx, def = def, mode = "story", level = 49, fighters = { 1, 2, 3, 4 }, rng = 7,
		pos = function(id) local p = AT[id]; if p then return p[1], p[2], p[3] end end,
		registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 2000 }) })
	run.boss.acts = run.boss.acts or {}
	run.boss.acts[BossFight.REVENGE] = run.boss.acts[BossFight.REVENGE] or { entry = 0 }
	return run
end
local function counting(fn)
	local orig, n = BossFight.revenge_check, { calls = 0, fired = 0 }
	BossFight.revenge_check = function(f) n.calls = n.calls + 1; local r = orig(f); if r then n.fired = n.fired + 1 end; return r end
	local ok, err = pcall(fn, n)
	BossFight.revenge_check = orig
	if not ok then error(err, 0) end
end

check.run("4 fighters fill the meter far past the limit: no check per hit, one per 0x1C pass (no restart loop)", function()
	local run = run4()
	check.eq(run.boss.motion.slot, 5, "his motion runs")
	counting(function(n)
		for id = 1, 4 do for _ = 1, 5 do BossRun.hit_boss(run, id, 1, 30) end end -- karma 600, limit 100
		check.eq(n.calls, 0, "hits alone never check")
		check.eq(run.fight.karma >= 600, true)
		for _ = 1, 8 do BossRun.frame(run) end
		check.eq(n.calls, 0, "before GFR 10: nothing")
		local per = {}
		for f = 1, 60 do
			local c = n.calls
			BossRun.frame(run)
			for id = 1, 4 do BossRun.hit_boss(run, id, 1, 30) end -- 4 hits every frame
			if n.calls > c then per[#per + 1] = f end
		end
		-- 60 frames of a 30-GFR loop (the act it starts may restart his motion): 2..3 passes of GFR 10, a loop apart
		local s = table.concat(per, ",")
		check.eq(#per >= 2 and #per <= 3, true, "one check per pass of GFR 10, not per hit (240) or per frame (60): " .. s)
		for i = 2, #per do check.eq(per[i] - per[i - 1] >= 28, true, "a loop apart: " .. s) end
		check.eq(n.fired, #per, "over the limit: the break-out each time")
	end)
end)

check.run("under the limit the 0x1C pass checks and nothing starts; dead = no check", function()
	local run = run4()
	counting(function(n)
		BossRun.hit_boss(run, 1, 1, 20)
		for _ = 1, 31 do BossRun.frame(run) end
		check.eq(n.calls, 1); check.eq(n.fired, 0, "20 < 100")
		BossRun.hit_boss(run, 2, 1000000, 500) -- HP 0: "dead"
		check.eq(run.dead, true)
		for _ = 1, 60 do BossRun.frame(run) end
		check.eq(n.calls, 1, "a beaten boss checks nothing")
	end)
end)
