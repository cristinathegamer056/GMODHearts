-- Finish A (plan 3 Task 6, spec rule 10; our notes option A): KH2's boss finish scene
-- re_deadboss (DATA msn/us/<mission>.bar, the "-0a" version; one event frame = 2 GFR, EXE) shown without
-- slowing the server: his drawn body frozen, then normal, then at a tenth; the flash, the finish sound and the blur on
-- the fighters' screens only. A made-up motion row (no KH2 data).
local check = require("lib.check")
local BossFinish = require("kh2sora.core.bossfinish")

local EPS = 1e-6
local DEF = { motions = { [40] = { len = 100, loop_top = 0 } } }

check.run("Fix 1: game speed of the scene: 0 to 104 GFR, 1 to 126, then 0.1 to its end (DATA re_deadboss, re_deadboss2: D-BOSS-71)", function()
	check.eq(BossFinish.scale(0), 0); check.eq(BossFinish.scale(103), 0)
	check.eq(BossFinish.scale(104), 1); check.eq(BossFinish.scale(125), 1)
	check.near(BossFinish.scale(126), 0.1, EPS); check.near(BossFinish.scale(576), 0.1, EPS)
	local sum = 0
	for g = 0, 600 do check.near(BossFinish.game(g), sum, 1e-6, "game time at " .. g); sum = sum + BossFinish.scale(g) end
	check.eq(BossFinish.game(-5), 0)
	check.near(BossFinish.game(115.5), 11.5, EPS)
end)

check.run("screen: the flash from white over one event frame, the blur, the fade to white and back", function()
	local s = BossFinish.screen(0)
	check.near(s.flash, 1, EPS); check.eq(s.blur, false); check.eq(s.done, false)
	check.near(BossFinish.screen(1).flash, 0.5, EPS); check.near(BossFinish.screen(2).flash, 0, EPS)
	for _, n in ipairs({ "roxas", "axel", "sephiroth" }) do -- published and approved: as they were
		check.near(BossFinish.screen(0, n).flash, 1, EPS); check.near(BossFinish.screen(0.6, n).flash, 0.7, EPS); check.near(BossFinish.screen(1.9, n).flash, 0.05, EPS)
		check.near(BossFinish.screen(2, n).flash, 0, EPS)
	end
	-- KH2's fader: two full pictures, then two steps down (D-BOSS-561; FOOTAGE Larxene ap 281.0 at 60 a second: 254, 254, 181, then the picture)
	for _, n in ipairs({ "saix", "xaldin", "xigbar", "larxene" }) do
		check.near(BossFinish.screen(1, n).flash, 1, EPS); check.near(BossFinish.screen(1.99, n).flash, 1, EPS)
		check.near(BossFinish.screen(2, n).flash, 0.5, EPS); check.near(BossFinish.screen(3, n).flash, 0, EPS); check.near(BossFinish.screen(50, n).flash, 0, EPS)
	end
	check.eq(BossFinish.screen(143).blur, false); check.eq(BossFinish.screen(144).blur, true)
	check.eq(BossFinish.screen(576).blur, true); check.eq(BossFinish.screen(577).blur, false)
	-- PUBLIC, both videos, 60 pictures a second: white begins 7.0 s after the hit and is full 2.12 s later
	check.eq(BossFinish.screen(420).white, 0); check.near(BossFinish.screen(420 + 63.5).white, 0.5, EPS)
	for _, g in ipairs({ 547, 560, 577 }) do check.near(BossFinish.screen(g).white, 1, EPS) end
	check.near(BossFinish.screen(577 + 18.5).white, 0.5, EPS); check.eq(BossFinish.screen(613).done, false)
	check.eq(BossFinish.screen(614).white, 0); check.eq(BossFinish.screen(614).done, true)
	check.eq(BossFinish.screen(300).white, 0)
end)

check.run("held: a fighter's own scene from its start to the full white, by the time alone (nobody stays held when a clear is lost)", function()
	check.eq(BossFinish.held(0, 5), nil, "none"); check.eq(BossFinish.held(100, 99), nil, "a time far ahead is none")
	check.eq(BossFinish.held(100, 99.9), 0, "a moment before (his frames run one ahead)")
	check.near(BossFinish.held(100, 101), 60, 1e-6)
	check.near(BossFinish.held(100, 100 + 576 / 60), 576, 1e-3); check.eq(BossFinish.held(100, 100 + 577.01 / 60), nil)
end)

check.run("lag: how much of the last dt seconds the scene did not run", function()
	check.near(BossFinish.lag(60, 0.1), 0.1, EPS, "frozen"); check.near(BossFinish.lag(120, 0.1), 0, EPS); check.near(BossFinish.lag(200, 0.1), 0.09, EPS)
	check.near(BossFinish.lag(3, 0.1), 0.05, EPS, "it began half way"); check.near(BossFinish.lag(107, 0.1), 0.05, EPS)
end)

check.run("cam: the mission's event, then the second one (EXE); each on its own clock (PUBLIC: cuts at 51, 105, 310 GFR)", function()
	local function at(g) local i, c = BossFinish.cam(g); return i and ("%d:%.1f"):format(i, c) or "none" end
	check.eq(at(0), "1:0.0"); check.eq(at(104), "1:104.0"); check.eq(at(126), "1:126.0")
	check.eq(at(218), "1:136.0"); check.eq(at(309.999), "1:146.0", "4 of its 77 frames are left when the second begins (EXE)")
	check.eq(at(310), "2:0.0"); check.eq(at(420), "2:12.0", "its frame 6: the fade begins (DATA)")
	check.eq(at(576), "2:29.0"); check.eq(at(577), "none")
	local on = { { 0, 1 }, { 50, 2 } }
	local function who(g) return table.concat({ BossFinish.on(on, g) }, ":") end
	check.eq(who(0), "1:0"); check.eq(who(49.9), "1:0"); check.eq(who(50), "2:50"); check.eq(who(140), "2:50")
	check.eq(BossFinish.on({}, 3), nil)
end)

check.run("who: the fighters still in the fight at the finish, in order", function()
	local BossFight = require("kh2sora.core.bossfight")
	local f = BossFight.new({ fighters = { 4, 2, 9 } })
	BossFight.out(f, 2, "dead")
	check.eq(table.concat(BossFinish.who(f), ","), "4,9")
end)

-- Fix round 1 (review Important 1): at HP 0 the engine starts the boss's act "dead" (EXE ->
-- EXE: act table has "dead" (EXE) -> act_start (EXE)); the finish body runs
-- it at the scene's game speed. A hand-made script with Roxas' dead handler's shape (DATA L35294 / L35318: voice 9 5,
-- motion 131 on the ground / 132 in the air, wait 30 of its own time, motion speed 0.05); no KH2 bytes.
local A = require("lib.bdxasm")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math").install(BdxCall); require("kh2sora.core.bdxcall.obj").install(BdxCall)
require("kh2sora.core.bdxcall.battle").install(BdxCall); require("kh2sora.core.bdxcall.world").install(BdxCall)
local BossRun = require("kh2sora.core.bossrun")
local BossObj = require("kh2sora.core.bossobj")
local BossTest = require("kh2sora.core.bosstest")
local Ring = require("kh2sora.core.ring")
local function deadRun()
	local bytes = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, -- set_sheet
		{ "push", 0x64616564 }, { "pop.wp", 0x100 }, { "push", 0 }, { "pop.wp", 0x104 }, -- "dead"
		{ "push.wp", 0x200 }, { "syscall", 1, 5 }, -- act_table_init
		{ "push.wp", 0x200 }, { "push.wp", 0x100 }, { "push", 196908 }, { "push", "dead" },
		{ "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 },
		{ "syscall", 1, 6 }, -- act_table_add(T, "dead", prio 300 + flags 3, entry, 0 ...) (DATA L1715)
		{ "push.wp", 0 }, { "push.wp", 0x200 }, { "syscall", 1, 7 }, { "ret" }, -- obj_set_act_table
		"main", { "halt" }, { "b", "main" },
		"dead", { "pop.sp", 0 },
		{ "push.d.sp", 0 }, { "push", 9 }, { "push", 5 }, { "syscall", 1, 262 }, -- obj_voice 9 5
		{ "push.d.sp", 0 }, { "syscall", 1, 60 }, { "beqz", "ground" },
		{ "push.d.wp", 4 }, { "push", 132 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "b", "wait" },
		"ground", { "push.d.wp", 4 }, { "push", 131 }, { "push.s", 0 }, { "syscall", 1, 11 },
		"wait", { "push.s", 30 }, { "pop.wp", 0x40 },
		"w1", { "push.d.wp", 0x40 }, { "push.s", 0 }, { "sub.s" }, { "sgtz.s" }, { "beqz", "w2" },
		{ "push.d.wp", 0x40 }, { "syscall", 0, 3 }, { "sub.s" }, { "pop.wp", 0x40 }, { "halt" }, { "b", "w1" },
		"w2", { "push.d.sp", 0 }, { "push.s", 0.05 }, { "syscall", 1, 107 },
		"end", { "halt" }, { "b", "end" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 0x400 })
	local def = BossTest.def()
	def.bdx = bytes
	def.motions = { [131] = { len = 400, loop_top = 400 }, [132] = { len = 400, loop_top = 400 } }
	return BossRun.new({ bytes = bytes, def = def, mode = "story", level = 49, fighters = { 1 }, rng = 7,
		pos = function() return 0, 0, 300 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
end
local function kill(run) -- hits until HP 0 (from then BossRun.frame runs nothing: Task 7 1a)
	for _ = 1, 50 do
		local evs = BossRun.frame(run); BossRun.end_frame(run)
		if BossRun.state(run) ~= "on" then return evs end
		BossRun.hit_boss(run, 1, 100000, 0, 0)
	end
end

for _, air in ipairs({ false, true }) do
	local slot = air and 132 or 131
	check.run("Fix 1: at HP 0 the finish body plays act dead: slot " .. slot .. (air and " in the air" or " on the ground")
		.. ", speed 0.05 after 30 GFR of its time", function()
		local run = deadRun()
		BossRun.frame(run); BossRun.end_frame(run)
		if air then run.boss.pos.y = -500; BossObj.sysjump(run.boss, 0) end
		kill(run)
		check.eq(BossRun.state(run), "won")
		check.eq(run.boss.act, "dead", "the engine started act dead at HP 0")
		local fin = BossFinish.start(run, 10)
		check.eq(run.boss.motion.slot, slot, "its first slice ran at the kill (BossFinish.start, Task 7 1b): the motion")
		local voice = false
		for _, e in ipairs(BossObj.drain(run.boss)) do if e[1] == "voice" and e[2] == 9 and e[3] == 5 then voice = true end end
		check.eq(voice, true, "voice 9 5")
		local speeds, slowAt = {}, nil
		for _, r in ipairs(fin.recs) do speeds[#speeds + 1] = r.speed end
		for g = 1, BossFinish.END do
			local recs, done = BossFinish.advance(fin, 10 + g / 60)
			for _, r in ipairs(recs) do
				check.eq(r.slot, slot)
				if speeds[#speeds] ~= r.speed then speeds[#speeds + 1] = r.speed end
			end
			if not slowAt and math.abs(run.boss.motion.speed - 0.05) < 1e-6 then slowAt = g end
			check.eq(done, g == BossFinish.END)
		end
		-- frozen (0), normal (1), a tenth (0.1), its 0.05 at a tenth (0.005) to the end
		for i, v in ipairs(speeds) do speeds[i] = ("%.4g"):format(v) end -- 0.05 is a float32 in the VM
		check.eq(table.concat(speeds, ","), "0,1,0.1,0.005")
		-- the wait: 1 (the death frame) + 22 at speed 1 + 7 at 0.1 (70 GFR) -> about GFR 196
		check.eq(slowAt ~= nil and slowAt >= 194 and slowAt <= 198, true, "0.05 at " .. tostring(slowAt))
	end)
end

check.run("Fix 1: a boss without act dead: held in his motion; no act started", function()
	local run = deadRun()
	run.boss.acts.dead = nil
	BossRun.frame(run); BossRun.end_frame(run)
	kill(run)
	check.eq(run.boss.act, nil)
	local fin = BossFinish.start(run, 0)
	check.eq(#fin.recs <= 1, true)
end)

-- Task 7 pre-live 1b: ONE rule for the act "dead"'s first slice, whichever path took his HP to 0 (a Sora's hit through
-- KH2Sora.BossTakeHit lands between two thinks; a reaction-command strike lands inside the think's frame). Rule: the
-- slice runs at the kill, in BossFinish.start, before the scene's freeze (GUESS, D-BOSS-23); no frame of his runs after
-- HP 0 (1a). The voice once; the motion set at the kill; the same speed timeline.
local function finishFrom(path)
	local run = deadRun()
	BossRun.frame(run); BossRun.end_frame(run)
	BossRun.hit_boss(run, 1, 100000, 0, 0)
	if path == "hook" then BossRun.frame(run); BossRun.end_frame(run) end -- the next think's frame
	local evs = BossObj.drain(run.boss)
	local fin = BossFinish.start(run, 0)
	for _, e in ipairs(BossObj.drain(run.boss)) do evs[#evs + 1] = e end
	local slot0 = run.boss.motion.slot
	local slowAt
	for g = 1, BossFinish.END do
		BossFinish.advance(fin, g / 60)
		for _, e in ipairs(BossObj.drain(run.boss)) do evs[#evs + 1] = e end
		if not slowAt and math.abs(run.boss.motion.speed - 0.05) < 1e-6 then slowAt = g end
	end
	local voices = 0
	for _, e in ipairs(evs) do if e[1] == "voice" and e[2] == 9 and e[3] == 5 then voices = voices + 1 end end
	return { slot0 = slot0, voices = voices, slowAt = slowAt }
end
check.run("plan 5 Task 4 fix 1: advance tells each scene frame's g, in order, also with several frames in one call", function()
	local cores = { BossObj = { fx_start = function() end, act_update = function() end, update = function() end, tick = function() end }, BossRun = { begin_tick = function() end } }
	local run = { fight = {}, boss = { def = {} } }
	local fin = BossFinish.start(run, 0, cores)
	local gs = {}
	local function each(g) gs[#gs + 1] = g; check.eq(fin.g, g) end
	BossFinish.advance(fin, 3.5 / 60, each)
	BossFinish.advance(fin, 3.6 / 60, each)
	BossFinish.advance(fin, 5 / 60, each)
	check.eq(table.concat(gs, ","), "1,2,3,4,5")
end)
-- (boss fix wave B2: named for what it proves; "noframe" stands in for a kill inside the think's frame, as a
-- reaction-command strike's, without running such a strike)
check.run("Task 7 1b: act dead's first slice at the kill, with or without a frame of his between the kill and the finish", function()
	local a, b = finishFrom("hook"), finishFrom("noframe")
	for _, r in ipairs({ a, b }) do
		check.eq(r.slot0, 131, "motion 131 set at the kill, before the freeze")
		check.eq(r.voices, 1, "voice 9 5 once")
	end
	check.eq(a.slowAt, b.slowAt, "same timeline")
end)

-- plan 5 Task 6: his death burst. EXE: the death routine, then bind(him, 0, 1, 0, 0) with fx+8 = 3
local BURST = { loop = true, total = 240, tail = 180, bound = true, bone = 120, flags = 581, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 1, fade = 10 }
local function fxDeaths(evs)
	local out = {}
	for _, e in ipairs(evs) do if e[1] == "fx_death" then out[#out + 1] = e end end
	return out
end
check.run("plan 5 Task 6: the finish starts element 0 once, bound on bone 120, type 3, op death; it lives to the scene's end", function()
	local run = deadRun()
	run.boss.def.fx = { el = { [0] = BURST } }
	BossRun.frame(run); BossRun.end_frame(run)
	kill(run)
	check.eq(#fxDeaths(BossObj.drain(run.boss)), 0, "not at the hit")
	local fin = BossFinish.start(run, 10)
	local evs = fxDeaths(BossObj.drain(run.boss))
	check.eq(#evs, 1); check.eq(evs[1].id, 0)
	local r = run.boss.fx[evs[1].handle]
	check.eq(r.type, 3); check.eq(r.row.bone, 120); check.eq(r.tied, nil, "flags 581: no motion of his ends it")
	local N = require("kh2sora.core.bossfxnet")
	local rec = N.record(evs[1], fin.t0, BossObj.FX0)
	check.eq(rec.op, 6); check.eq(rec.id, 0); check.eq(rec.t, 10)
	local ended = 0
	for g = 1, BossFinish.END do
		BossFinish.advance(fin, 10 + g / 60)
		for _, e in ipairs(BossObj.drain(run.boss)) do
			if e[1]:sub(1, 3) == "fx_" then ended = ended + 1 end
		end
	end
	check.eq(ended, 0, "started once, nothing ends it"); check.eq(run.boss.fx[evs[1].handle], r)
end)
check.run("plan 5 Task 6: a boss without an effect table, or without element 0: no burst, no error", function()
	for _, fx in ipairs({ false, { el = {} } }) do
		local run = deadRun()
		run.boss.def.fx = fx or nil
		BossRun.frame(run); BossRun.end_frame(run)
		kill(run)
		BossFinish.start(run, 0)
		check.eq(#fxDeaths(BossObj.drain(run.boss)), 0)
	end
end)

-- Task 7 pre-live 1c: BossFinish.start takes the server's cores (sv_boss.lua's BossObj / BossRun): under GMod an include()
-- runs a file again (new module tables), so bossfinish.lua must not include them itself
check.run("Task 7 1c: start uses the cores it is given; bossfinish.lua includes no boss core of the server", function()
	local run = deadRun()
	BossRun.frame(run); BossRun.end_frame(run)
	BossRun.hit_boss(run, 1, 100000, 0, 0)
	local used = {}
	local cores = {
		BossObj = setmetatable({ update = function(...) used.update = true; return BossObj.update(...) end,
			act_update = function(...) used.act_update = true; return BossObj.act_update(...) end }, { __index = BossObj }),
		BossRun = setmetatable({ begin_tick = function(...) used.begin_tick = true; return BossRun.begin_tick(...) end },
			{ __index = BossRun }),
	}
	local fin = BossFinish.start(run, 0, cores)
	check.eq(used.begin_tick, true, "its BossRun"); check.eq(used.act_update, true, "its BossObj (the first slice)")
	BossFinish.advance(fin, 110 / 60)
	check.eq(used.update, true, "its BossObj in advance")
	local f = io.open("addon/kh2sora/lua/kh2sora/core/bossfinish.lua", "rb"); local src = f:read("*a"); f:close()
	check.eq(src:find('include%("kh2sora/core/boss[or][bu][jn]') == nil, true, "no include of bossobj / bossrun")
end)

check.run("D-BOSS-658: whom a camera goes with, by its own key's whole 1/512 s", function()
	local on = { { 0, 1 }, { 50, 2 } }
	check.eq(BossFinish.on(on, 49.91, true), 1); check.eq(BossFinish.on(on, 426 * 60 / 512, true), 2); check.eq(select(2, BossFinish.on(on, 49.95, true)), 50); check.eq(BossFinish.on(on, 49.95), 1)
end)
