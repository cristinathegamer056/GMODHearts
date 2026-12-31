-- plan 3 Task 5: a boss's reaction commands and command-menu overrides (core/bosscmd.lua), the capture of a fighter
-- into the boss's motion (core/bossobj.lua + core/bdxcall/obj.lua), the motion's range / frame-trigger bits, and the
-- glue of core/bossrun.lua (who gets them: spec rule 8; a press runs the script's REACTION_CALLBACK, trigger 11).
-- Hand-made scripts (core/bdxasm.lua) and made-up motion rows; no KH2 data. 3-4 fighters (servers have 3+ players).
local check = require("lib.check")
local BossCmd = require("kh2sora.core.bosscmd")
local BossFight = require("kh2sora.core.bossfight")
local BossObj = require("kh2sora.core.bossobj")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
local BossRun = require("kh2sora.core.bossrun")
local Ring = require("kh2sora.core.ring")
local A = require("lib.bdxasm")
local W = BdxVM.WORK

local function fight3()
	return BossFight.new({ fighters = { 1, 2, 3 }, pos = function() return 0, 0, 0 end })
end

-- ---------------------------------------------------------------- the pure book
check.run("an offer goes only to a fighter still in; a press needs that command in that slot", function()
	local f = fight3()
	check.eq(BossCmd.offer(f, 2, 675, 0), true)
	check.eq(select(2, BossCmd.offer(f, 9, 675, 0)), "out", "not a fighter")
	BossFight.out(f, 3, "dead")
	check.eq(select(2, BossCmd.offer(f, 3, 675, 0)), "out", "rule 5: an out fighter gets nothing")
	check.eq(BossCmd.view(f, 2), 675)
	check.eq(BossCmd.view(f, 1), 0, "fighter 1 sees nothing")
	check.eq(select(2, BossCmd.take(f, 1, 675, 0)), "none", "1 cannot press 2's command")
	check.eq(select(2, BossCmd.take(f, 2, 672, 0)), "cmd", "another command")
	check.eq(BossCmd.take(f, 2, 675, 0), true)
	check.eq(BossCmd.view(f, 2), 0, "a taken command is gone")
end)

check.run("an offer not renewed goes after STALE frames (KH2 offers / overrides every frame)", function()
	local f = fight3()
	BossCmd.offer(f, 1, 675, 0)
	BossCmd.tick(f)
	check.eq(BossCmd.view(f, 1), 675, "the frame after: still there")
	BossCmd.tick(f)
	check.eq(BossCmd.view(f, 1), 0, "not renewed: gone")
end)

check.run("an override is all four rows; a 104 row ('?', Execute 0) does nothing when pressed", function()
	local f = fight3()
	BossCmd.top(f, 2, { 104, 104, 672, 104 })
	check.eq(BossCmd.key(f, 2), "0,104,104,672,104")
	check.eq(BossCmd.key(f, 1), "0,0,0,0,0")
	check.eq(select(2, BossCmd.take(f, 2, 104, 1)), "nothing")
	check.eq(BossCmd.key(f, 2), "0,104,104,672,104", "the rows stay")
	check.eq(select(2, BossCmd.take(f, 2, 672, 1)), "cmd", "The End is in row 3, not 1")
	check.eq(BossCmd.take(f, 2, 672, 3), true)
end)

check.run("HP bar hidden for watchers", function()
	local on = { feature = true, fighter = true, in_fight = true, state = "on" }
	check.eq(BossCmd.hud_shows(on), true, "a fighter")
	check.eq(BossCmd.hud_shows({ feature = true, fighter = false, in_fight = false, state = "on" }), false, "a watcher")
	check.eq(BossCmd.hud_shows({ feature = true, fighter = true, in_fight = false, state = "on" }), false, "an out fighter watches")
	check.eq(BossCmd.hud_shows({ feature = true, fighter = true, in_fight = true, state = "won" }), false, "the fight is over")
	check.eq(BossCmd.hud_shows({ feature = false, fighter = true, in_fight = true, state = "on" }), false, "feature off")
	check.eq(BossCmd.hud_shows(nil), false)
end)

-- ---------------------------------------------------------------- the motion's bits (EXE)
check.run("range 16..19 = check_range 1..4 inside start <= f < end; range 4 [g] turns group g on", function()
	local o = BossObj.new({ motions = { [5] = { len = 30, loop_top = 30, rg = { { 19, 10, 20, {} }, { 16, 0, -1, {} },
		{ 4, 5, 8, { 14 } } } } } })
	BossObj.motion_start(o, 5, 0)
	local on4, on1, g14 = {}, 0, {}
	for _ = 1, 28 do
		BossObj.tick(o, 1)
		local f = math.floor(o.motion.t)
		if bit.band(o.motion.range, 8) ~= 0 then on4[#on4 + 1] = f end
		if bit.band(o.motion.range, 1) ~= 0 then on1 = on1 + 1 end
		if o.motion.groups[14] then g14[#g14 + 1] = f end
	end
	check.eq(on4[1], 10, "range 19 from GFR 10"); check.eq(on4[#on4], 19, "to 19 (end exclusive)")
	check.eq(on1, 28, "range 16 [0, -1) = to the motion's end")
	check.eq(g14[1], 5); check.eq(g14[#g14], 7)
end)

check.run("group_on: on by default or by the motion's range 4, never while the script has it shut (EXE)", function()
	local rg = { { 4, 0, 10, { 14 } }, { 4, 0, 10, { 21 } } }
	local function on(o) local t = {}; for g = 0, 31 do if BossObj.group_on(o, g) then t[#t + 1] = g end end return table.concat(t, " ") end
	local function new(g0) return BossObj.new({ groups0 = g0, motions = { [5] = { len = 30, loop_top = 30, rg = rg }, [6] = { len = 30, loop_top = 30 } } }) end
	local o = new(nil)
	check.eq(on(o), "0", "a gen without the word: group 0"); BossObj.motion_start(o, 5, 0); check.eq(on(o), "0 14 21")
	check.eq(on(new(0)), "", "none at all"); check.eq(on(new(-2147483648)), "31")
	o = new(2097155) -- groups 0, 1, 21
	check.eq(on(o), "0 1 21"); BossObj.motion_start(o, 5, 0); check.eq(on(o), "0 1 14 21")
	o.shut[14], o.shut[21] = true, true
	check.eq(on(o), "0 1", "the script is stronger than the motion and the default")
	BossObj.motion_start(o, 6, 0); BossObj.motion_start(o, 5, 0); check.eq(on(o), "0 1", "a motion change opens nothing the script has shut")
	o.shut[14] = nil; check.eq(on(o), "0 1 14")
end)

check.run("frame trigger 9..12 = check_trigger 1..4 for the one frame the motion passes it", function()
	local o = BossObj.new({ motions = { [5] = { len = 30, loop_top = 30, ft = { { 9, 12, {} }, { 10, 0, {} } } } } })
	BossObj.motion_start(o, 5, 0)
	local seen1, seen2 = {}, bit.band(o.motion.trigger, 2) ~= 0 and 1 or 0 -- at the start (EXE)
	for _ = 1, 28 do
		BossObj.tick(o, 1)
		if bit.band(o.motion.trigger, 1) ~= 0 then seen1[#seen1 + 1] = math.floor(o.motion.t) end
		if bit.band(o.motion.trigger, 2) ~= 0 then seen2 = seen2 + 1 end
	end
	check.eq(#seen1, 1, "once"); check.eq(seen1[1], 12, "at GFR 12")
	check.eq(seen2, 1, "a GFR 0 trigger fires once too")
end)

-- ---------------------------------------------------------------- the clash (atk_duelbaut_a's shape) and The End
-- trigger 0 keeps his handle at W4 (our record W0, as Roxas'); OBJ_MAIN: once, W8 = sysobj_player (rule 7's pick),
-- capture(W0, that fighter, 253, 0) -> W12; each frame while that fighter is captured: override_top(104, 104, 672,
-- 104) while his captured motion has range 4 on, else four 104s. Trigger 11 (REACTION_CALLBACK): W16 = the command,
-- W20 = the handle of the fighter record it got, W24 = the aim record's first word.
local function clash_bytes()
	return A.asm({
		"init", { "pop.wp", 4 }, { "ret" },
		"main",
		{ "push.d.wp", 8 }, { "bnez", "have" },
		{ "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		"have",
		{ "push.d.wp", 8 }, { "syscall", 1, 101 }, { "beqz", "wait" },
		{ "push.d.wp", 8 }, { "push", 4 }, { "syscall", 1, 150 }, { "beqz", "q" },
		{ "push", 104 }, { "push", 104 }, { "push", 672 }, { "push", 104 }, { "push.wp", 0 }, { "syscall", 1, 237 },
		{ "b", "wait" },
		"q",
		{ "push", 104 }, { "push", 104 }, { "push", 104 }, { "push", 104 }, { "push.wp", 0 }, { "syscall", 1, 237 },
		"wait", { "halt" }, { "b", "main" },
		"react",
		{ "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 },
		{ "push.d.sp", 4 }, { "pop.wp", 16 },
		{ "push.d.sp", 8 }, { "push.d.pop", 4 }, { "pop.wp", 20 },
		{ "push.d.sp", 0 }, { "push.d.pop", 0 }, { "pop.wp", 24 },
		-- as Roxas' hook after The End (DATA script L764): an attack the fighter owns strikes the boss (row 1839)
		{ "push.d.sp", 8 }, { "push", 1839 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 28 },
		{ "push.d.wp", 28 }, { "push.wp", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 2, 17 },
		{ "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [11] = "react" }, work = 64 })
end

-- fighters 1..4 at these (boss space, KH cm, y down); 2 is the nearest = rule 7's pick
local AT = { { 400, 0, 0 }, { 150, 0, 0 }, { 0, 0, 500 }, { -600, 0, 0 } }
local function new_run(bytes, def, at)
	at = at or AT
	return BossRun.new({ bytes = bytes, def = def, mode = "data", level = 99, fighters = { 1, 2, 3, 4 }, rng = 7,
		pos = function(id) local p = at[id]; if p then return p[1], p[2], p[3] end end,
		registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 2000 }) })
end

local CAPTURES = { [253] = { len = 40, loop_top = 40, rg = { { 19, 10, 20, {} } } } }

check.run("The End to the captured (attacked) fighter only, in the slot the script names", function()
	local run = new_run(clash_bytes(), { captures = CAPTURES })
	local p = run.proxies[BossFight.handle(run.fight, 2)]
	local frames, others = 0, 0
	for _ = 1, 40 do
		BossRun.frame(run)
		BossRun.end_frame(run)
		local _, t1, t2, t3, t4 = BossCmd.view(run.fight, 2)
		if t3 == 672 then
			frames = frames + 1
			check.eq(t1 + t2 + t4, 312, "the other rows are 104 ('?')")
		end
		for _, id in ipairs({ 1, 3, 4 }) do
			if BossCmd.key(run.fight, id) ~= "0,0,0,0,0" then others = others + 1 end
		end
	end
	p = run.proxies[BossFight.handle(run.fight, 2)]
	check.eq(p ~= nil and p.capture_n or 0, 1, "fighter 2 was captured once")
	check.eq(frames, 10, "The End in row 3 for the 10 frames of the captured motion's range 4 (GFR 10..19)")
	check.eq(others, 0, "fighters 1, 3, 4 never saw an override (rule 8)")
end)

check.run("a press of The End runs REACTION_CALLBACK (trigger 11) with that fighter, 672 and the aim record", function()
	local run = new_run(clash_bytes(), { captures = CAPTURES })
	local done = false
	for _ = 1, 40 do
		BossRun.frame(run)
		BossRun.end_frame(run)
		if select(4, BossCmd.view(run.fight, 2)) == 672 and not done then
			check.eq(select(2, BossRun.press(run, 1, 672, 3)), "none", "fighter 1 has no such command")
			check.eq(select(2, BossRun.press(run, 2, 672, 1)), "cmd", "row 1 is a 104")
			check.eq(BdxVM.peek(run.vm, W + 16), 0, "no callback yet")
			check.eq(BossRun.press(run, 2, 672, 3), true)
			done = true
			check.eq(BdxVM.peek(run.vm, W + 16), 672, "the command")
			check.eq(BdxVM.peek(run.vm, W + 20), BossFight.handle(run.fight, 2), "the fighter (an object: its +4 is its handle)")
			check.eq(BdxVM.peek(run.vm, W + 24), run.boss.handle, "the aim record = the boss")
			local st = BossRun.boss_strikes(run)
			check.eq(#st, 1, "one strike on the boss")
			check.eq(st[1].id .. ":" .. st[1].row, "2:1839", "by the fighter who pressed, his attack's row")
		end
	end
	check.eq(done, true, "The End was offered")
end)

-- boss fix wave B8: no press once the fight is over: HP 0 ("dead" started: run.dead) or every fighter out
check.run("B8: a press while The End is on screen is refused once he is beaten or the fight is lost", function()
	for _, how in ipairs({ "dead", "lost" }) do
		local run = new_run(clash_bytes(), { captures = CAPTURES })
		local tried = false
		for _ = 1, 40 do
			BossRun.frame(run)
			BossRun.end_frame(run)
			if not tried and select(4, BossCmd.view(run.fight, 2)) == 672 then
				tried = true
				if how == "dead" then
					run.fight.hp_zero, run.fight.finisher, run.dead = true, 1, true -- the kill (this script sets no sheet)
				else
					for id = 1, 4 do run.fight.f[id].in_fight = false end -- every fighter out (state "lost")
				end
				check.eq(select(2, BossCmd.take(run.fight, 2, 672, 3)), "over", how .. ": BossCmd.take")
				check.eq(select(2, BossRun.press(run, 2, 672, 3)), "over", how .. ": BossRun.press")
				check.eq(BdxVM.peek(run.vm, W + 16), 0, how .. ": no callback")
			end
		end
		check.eq(tried, true, "The End was offered first")
	end
end)

check.run("The End withdrawn when that fighter is out", function()
	local run = new_run(clash_bytes(), { captures = CAPTURES })
	local outAt
	for i = 1, 40 do
		BossRun.frame(run)
		BossRun.end_frame(run)
		if not outAt and select(4, BossCmd.view(run.fight, 2)) == 672 then
			BossRun.out(run, 2, "dead")
			outAt = i
			check.eq(BossCmd.key(run.fight, 2), "0,0,0,0,0", "gone at once")
			check.eq(select(2, BossRun.press(run, 2, 672, 3)), "out", "and cannot be pressed")
		elseif outAt then
			for _, id in ipairs({ 1, 2, 3, 4 }) do
				check.eq(BossCmd.key(run.fight, id), "0,0,0,0,0", "nobody gets it after " .. id)
			end
		end
	end
	check.eq(outAt ~= nil, true, "was offered first")
	check.eq(BdxVM.peek(run.vm, W + 16), 0, "no callback")
end)

check.run("Fix round 1: the override goes to the hook's fighter, else the captured one; never the pick", function()
	local run = new_run(clash_bytes(), { captures = CAPTURES })
	BossRun.frame(run); BossRun.end_frame(run) -- 2 (the pick) is captured now
	BossRun.cmd_top(run, { 104, 672, 104, 104 }, BossFight.handle(run.fight, 3))
	check.eq(BossCmd.key(run.fight, 3), "0,104,672,104,104", "a hook on fighter 3: his")
	BossRun.cmd_top(run, { 104, 104, 104, 672 }, nil)
	check.eq(BossCmd.key(run.fight, 2), "0,104,104,104,672", "no hook object: the captured one")
	BossRun.out(run, 3, "dead")
	BossRun.cmd_top(run, { 104, 672, 104, 104 }, BossFight.handle(run.fight, 3))
	check.eq(BossCmd.key(run.fight, 3), "0,0,0,0,0", "an out fighter gets nothing (rule 5)")
	run.proxies[BossFight.handle(run.fight, 2)].capture = false -- the capture over
	BossCmd.tick(run.fight); BossCmd.tick(run.fight)
	BossRun.cmd_top(run, { 104, 672, 104, 104 }, nil)
	for _, id in ipairs({ 1, 2, 3, 4 }) do check.eq(BossCmd.key(run.fight, id), "0,0,0,0,0", "nobody: " .. id) end
	check.eq(run.fight.pick ~= nil, true, "although there is a pick")
end)

-- ---------------------------------------------------------------- Reversal: his reaction ball (collision type 5)
-- OBJ_MAIN starts motion 246 once; its range 4 [14] (GFR 19..48) turns group 14 on; the def's reaction row: group 14,
-- command 675, a ball r 300 cm 115 cm over his feet (the shape of Roxas' row; numbers here are the test's own)
local function rev_bytes()
	return A.asm({
		"init", { "pop.wp", 4 }, { "ret" },
		"main",
		{ "push.d.wp", 8 }, { "bnez", "wait" },
		{ "push", 1 }, { "pop.wp", 8 },
		{ "push.d.wp", 4 }, { "push", 246 }, { "push.s", 0 }, { "syscall", 1, 11 },
		"wait", { "syscall", 1, 3 }, { "drop" }, { "halt" }, { "b", "main" },
		"react",
		{ "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 },
		{ "push.d.sp", 4 }, { "pop.wp", 16 },
		{ "push.d.sp", 8 }, { "push.d.pop", 4 }, { "pop.wp", 20 },
		{ "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [11] = "react" }, work = 64 })
end
local REV = {
	motions = { [246] = { len = 60, loop_top = 60, rg = { { 4, 19, 49, { 14 } } } } },
	reactions = { { group = 14, cmd = 675, shape = 3, bone = 16384, x = 0, y = 0, z = 0, ph = 115, r = 300, h = 300 } },
}

check.run("Reversal offered only to the attacked fighter", function()
	-- 1, 2 and 3 all stand inside his ball; 2 is the nearest = the one he attacks (rule 7's pick); 4 is far
	local at = { { 200, 0, 0 }, { 100, 0, 0 }, { 0, 0, 250 }, { 900, 0, 0 } }
	local run = new_run(rev_bytes(), REV, at)
	local on, first, last, others = 0, nil, nil, 0
	for _ = 1, 60 do
		BossRun.frame(run)
		BossRun.end_frame(run)
		if BossCmd.view(run.fight, 2) == 675 then
			on = on + 1
			local f = math.floor(run.boss.motion.t)
			first = first or f
			last = f
		end
		for _, id in ipairs({ 1, 3, 4 }) do if BossCmd.view(run.fight, id) ~= 0 then others = others + 1 end end
	end
	check.eq(others, 0, "1 and 3 stood in the ball too: nothing for them (rule 8)")
	check.eq(on, 30, "offered while group 14 is on (range 4 GFR 19..48)")
	check.eq(first, 19); check.eq(last, 48)
end)

check.run("Reversal: not offered out of the ball; a press runs trigger 11 with 675", function()
	local at = { { 600, 0, 0 }, { 400, 0, 0 }, { 0, 0, 700 }, { 900, 0, 0 } } -- 2 is the nearest, outside 300 + 30 cm
	local run = new_run(rev_bytes(), REV, at)
	local seen = 0
	for _ = 1, 60 do
		BossRun.frame(run); BossRun.end_frame(run)
		for id = 1, 4 do if BossCmd.view(run.fight, id) ~= 0 then seen = seen + 1 end end
	end
	check.eq(seen, 0, "the one he attacks is outside the ball: nobody gets it")
	at[2] = { 100, 0, 0 }
	local run2 = new_run(rev_bytes(), REV, at)
	local pressed = false
	for _ = 1, 60 do
		BossRun.frame(run2); BossRun.end_frame(run2)
		if not pressed and BossCmd.view(run2.fight, 2) == 675 then
			check.eq(BossRun.press(run2, 2, 675, 0), true)
			pressed = true
			check.eq(BdxVM.peek(run2.vm, W + 16), 675)
			check.eq(BdxVM.peek(run2.vm, W + 20), BossFight.handle(run2.fight, 2))
			check.eq(select(2, BossRun.press(run2, 2, 675, 0)), "none", "used: gone until offered again")
		end
	end
	check.eq(pressed, true)
end)

-- ---------------------------------------------------------------- plan 4 Task 7: the captured fighter is held
-- KH2 puts the player into the capture motion (DATA B_EX390.mset 252..256, EXE capture bit): ours = the held
-- fighter's model plays it and his own movement / attacks stop (sv_boss.lua NW2 vars, sh_move.lua, sh_anim.lua). The pure
-- part: BossRun.holds (who is held in what), BossCmd.hold_sync / hold_clear (what each player is told, released on every
-- exit), BossCmd.hold_frame (the drawn frame), BossCmd.hold_seq (the sequence on Sora's model).
local function holds_after(run, frames)
	for _ = 1, frames do BossRun.frame(run); BossRun.end_frame(run) end
	return BossRun.holds(run)
end

check.run("T7: the captured fighter is held in the capture slot; the others are free (4 fighters)", function()
	local run = new_run(clash_bytes(), { captures = CAPTURES })
	local h = holds_after(run, 1)
	check.eq(h[2] ~= nil and h[2].slot or 0, 253, "fighter 2 (rule 7's pick) held in 253")
	check.eq(h[2].n, 1, "his first capture")
	check.eq(h[2].len, 40, "the capture motion's length (def captures)")
	for _, id in ipairs({ 1, 3, 4 }) do check.eq(h[id], nil, "fighter " .. id .. " free") end
	h = holds_after(run, 10)
	check.eq(h[2].slot, 253, "still held 10 frames later")
	check.eq(math.floor(h[2].t), 11, "the proxy's motion time (GFR) rides along")
end)

check.run("T7: released when the capture motion ends (the take-back / clash motion's end)", function()
	local run = new_run(clash_bytes(), { captures = CAPTURES })
	local last
	for i = 1, 60 do
		BossRun.frame(run); BossRun.end_frame(run)
		if BossRun.holds(run)[2] then last = i end
	end
	check.eq(last ~= nil and last < 45, true, "held only while the 40-GFR motion plays (last held frame " .. tostring(last) .. ")")
	check.eq(BossRun.holds(run)[2], nil, "free after it")
end)

check.run("T7: released at once when he is out, the fight is won, lost or he left", function()
	for _, how in ipairs({ "out", "won", "lost", "left" }) do
		local run = new_run(clash_bytes(), { captures = CAPTURES })
		check.eq(holds_after(run, 2)[2] ~= nil, true, how .. ": held first")
		if how == "out" then BossRun.out(run, 2, "dead")
		elseif how == "won" then run.fight.hp_zero, run.fight.finisher, run.dead = true, 1, true
		elseif how == "lost" then for id = 1, 4 do BossRun.out(run, id, "dead") end
		else run.boss.left = true end
		local h = BossRun.holds(run)
		for id = 1, 4 do check.eq(h[id], nil, how .. ": fighter " .. id .. " free") end
	end
end)

check.run("T7: hold_sync tells each player only a change; hold_clear releases every held one (error / switch off)", function()
	local book = {}
	local c = BossCmd.hold_sync(book, { [2] = { slot = 253, n = 1, t = 0, len = 210 } })
	check.eq(#c, 1, "one lock"); check.eq(c[1].id .. ":" .. c[1].slot .. ":" .. c[1].n, "2:253:1")
	check.eq(#BossCmd.hold_sync(book, { [2] = { slot = 253, n = 1, t = 5, len = 210 } }), 0, "the same hold: nothing sent")
	c = BossCmd.hold_sync(book, { [2] = { slot = 256, n = 2, t = 0, len = 122 }, [3] = { slot = 252, n = 1, t = 0, len = 40 } })
	table.sort(c, function(a, b) return a.id < b.id end)
	check.eq(#c, 2, "a new capture of 2 (the take-back) and 3 held")
	check.eq(c[1].slot .. ":" .. c[2].slot, "256:252")
	c = BossCmd.hold_sync(book, { [3] = { slot = 252, n = 1, t = 3, len = 40 } })
	check.eq(#c, 1, "2 released"); check.eq(c[1].id .. ":" .. c[1].slot, "2:0")
	c = BossCmd.hold_clear(book)
	check.eq(#c, 1, "the fight ended: 3 released"); check.eq(c[1].id .. ":" .. c[1].slot, "3:0")
	check.eq(#BossCmd.hold_clear(book), 0, "nobody held any more")
	check.eq(next(book), nil, "the book is empty")
end)

check.run("T7: the drawn frame runs at 60 GFR/s and holds the last one; the sequence name", function()
	local f, c = BossCmd.hold_frame(40, 10, 10.25)
	check.near(f, 15, 1e-6, "0.25 s = 15 GFR"); check.near(c, 15 / 40, 1e-6)
	f, c = BossCmd.hold_frame(40, 10, 12)
	check.eq(f, 40, "past its end: the last frame"); check.eq(c, 1)
	f = BossCmd.hold_frame(40, 10, 9)
	check.eq(f, 0, "before its start: frame 0")
	check.eq(BossCmd.hold_seq("roxas", 253), "roxas_cap253")
end)

-- ---------------------------------------------------------------- plan 4 Task 7b: the held fighter placed, turned, framed
-- KH2's clash (DATA B_EX390 script L31323, B_EX390.txt 15633-15709): whiteout, capture(player, 253), obj_reset_pos(player,
-- v) (EXE: obj+0x670 = v, a warp), obj_set_dir(player, ...) (EXE), obj_camera_start,
-- obj_attach(HIM, player, 16386, 1, 0, 0) (EXE: his obj+0x670 / +0x680 zeroed = he sits on the
-- player's matrix 0x4002 = the player's obj+0x808, EXE), whitein. The script places the PLAYER; he follows.
-- Ours: the held fighter's proxy keeps what the script set (not refreshed from the real player while held); BossRun.holds
-- carries it as .place (boss space) for the glue (sv_boss.lua moves the real player); the attached boss follows his parent.
local CAP13 = { [253] = { len = 40, loop_top = 40, rg = { { 13, 0, -1, {} }, { 19, 10, 20, {} } } } }
-- W8 = sysobj_player; capture(W0, W8, 253, 0); reset_pos(W8, W32 = (vx, 0, vz)); set_dir(W8, W48 = (dx, 0, dz));
-- attach(W0, W8, 16386, 1, 0, 0) when `att`; once (W8 stays set)
local function place_bytes(vx, vz, dx, dz, att)
	local code = {
		"init", { "pop.wp", 4 }, { "ret" },
		"main",
		{ "push.d.wp", 8 }, { "bnez", "wait" },
		{ "push.s", vx }, { "pop.wp", 32 }, { "push.s", vz }, { "pop.wp", 40 },
		{ "push.s", dx }, { "pop.wp", 48 }, { "push.s", dz }, { "pop.wp", 56 },
		{ "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		{ "push.d.wp", 8 }, { "push.wp", 32 }, { "syscall", 1, 153 },
		{ "push.d.wp", 8 }, { "push.wp", 48 }, { "syscall", 1, 79 },
	}
	if att then
		for _, i in ipairs({ { "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 16386 }, { "push", 1 }, { "push", 0 }, { "push", 0 },
			{ "syscall", 1, 18 } }) do code[#code + 1] = i end
	end
	for _, i in ipairs({ "wait", { "halt" }, { "b", "main" } }) do code[#code + 1] = i end
	return A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
end

check.run("T7b: captured fighter is moved to the script's reset_pos and faces the script's dir (4 fighters)", function()
	local run = new_run(place_bytes(100, -50, 1, 0, false), { captures = CAP13 })
	local h = holds_after(run, 1)
	check.eq(h[2] ~= nil and h[2].place ~= nil, true, "fighter 2 (held) carries the script's place")
	local pl = h[2].place
	check.near(pl.x, 100, 1e-3, "x"); check.near(pl.y, 0, 1e-3, "y"); check.near(pl.z, -50, 1e-3, "z")
	check.near(pl.yaw, math.pi / 2, 1e-6, "yaw = atan2(1, 0) (EXE)")
	for _, id in ipairs({ 1, 3, 4 }) do check.eq(h[id], nil, "fighter " .. id .. " neither held nor placed") end
	h = holds_after(run, 10)
	check.near(h[2].place.x, 100, 1e-3, "10 frames later: kept (not overwritten from where he stood, x 150)")
	local p = run.proxies[BossFight.handle(run.fight, 2)]
	check.near(p.pos.x, 100, 1e-3, "the proxy (obj_pos for the script) is the placed spot")
	-- let go (the 40-GFR capture ends): the proxy tracks the real fighter again
	holds_after(run, 40)
	check.eq(BossRun.holds(run)[2], nil, "free")
	check.near(run.world.obj(BossFight.handle(run.fight, 2)).pos.x, 150, 1e-3, "free: his real place again")
end)

check.run("T7b: a free fighter's proxy faces where the real fighter faces (obj_dir(player)); held: the script's", function()
	local face = { 0.3, 1.1, -0.4, 2.0 }
	local run = BossRun.new({ bytes = place_bytes(100, -50, 0, -1, false), def = { captures = CAP13 }, mode = "data",
		level = 99, fighters = { 1, 2, 3, 4 }, rng = 7, registry = BdxCall,
		pos = function(id) local p = AT[id]; if p then return p[1], p[2], p[3] end end,
		face = function(id) return face[id] end, world = Ring.world({ x = 0, y = 0, z = 0, r = 2000 }) })
	holds_after(run, 1)
	check.near(run.world.obj(BossFight.handle(run.fight, 1)).dir, 0.3, 1e-6, "fighter 1: his own facing")
	check.near(run.world.obj(BossFight.handle(run.fight, 3)).dir, -0.4, 1e-6, "fighter 3: his own facing")
	check.near(BossRun.holds(run)[2].place.yaw, math.pi, 1e-6, "held 2: the script's dir (0, 0, -1)")
end)

check.run("T7b: attach keeps him at the boss's bone/offset while held (EXE): on the player's matrix 0x4002", function()
	local run = new_run(place_bytes(100, -50, 1, 0, true), { captures = CAP13 })
	holds_after(run, 1)
	local b = run.boss
	check.eq(b.attach ~= nil, true, "attached")
	check.near(b.pos.x, 100, 1e-3, "at the player's x"); check.near(b.pos.z, -50, 1e-3, "at the player's z")
	check.near(b.dir, math.pi / 2, 1e-6, "his facing = the player's (local rotation zeroed, arg 4 bit 1 clear)")
	holds_after(run, 5)
	check.near(b.pos.x, 100, 1e-3, "still on him 5 frames later")
	-- the capture ends -> range 13 gone -> the attach ends by itself (arg 4 bit 0, EXE); he stays where he was
	holds_after(run, 45)
	check.eq(b.attach, nil, "detached when the capture ended")
	check.near(b.pos.x, 100, 1.0, "left where the attach had him")
end)

check.run("T7b: an attached object's own root moves him in the parent's frame (local offset turned by the parent's yaw)", function()
	local o = BossObj.new({ handle = 0x5000, pos = { 0, 0, 0 } })
	local par = { pos = { x = 100, y = 0, z = -50 }, dir = math.pi / 2 }
	o.attach_local = { 0, 0, 0, 0 }
	local x, y, z = BossObj.follow(o, par, { 0, 0, 10, 0 })
	check.near(x, 110, 1e-6, "10 cm forward of a parent facing +x"); check.near(y, 0, 1e-6); check.near(z, -50, 1e-6)
	check.near(o.dir, math.pi / 2, 1e-6)
	x, y, z = BossObj.follow(o, par, { 0, 0, 0, 0.5 })
	check.near(o.dir, math.pi / 2 - 0.5, 1e-6, "his root yaw turns him to his left (EXE: negated)")
	-- FOOTAGE (Data Axel, 58.6 .. 60.0 s: he lies still on the floor while his motion 242 turns its root by half a turn): the attach's own rotation
	-- (obj+0x680, EXE) has no root in it; his facing has, and it is what he stands up with
	check.near(BossObj.facing(o), math.pi / 2 - 0.5, 1e-6, "not attached: his facing")
	o.attach = { 1 }
	check.near(BossObj.facing(o), math.pi / 2, 1e-6, "attached: as the other one's frame has him")
	o.motion.body = { x = { [0] = 0, 0 }, y = { [0] = 0, 0 }, z = { [0] = 100, 100 } }
	check.near((BossObj.body_off(o)), 100, 1e-6, "his body from there too")
	o.motion.body, o.attach = nil, nil
	check.near(BossObj.facing(o), math.pi / 2 - 0.5, 1e-6, "let go")
	check.near(x, 110, 1e-6, "no move: the offset kept")
	par.pos.x = 200
	x = BossObj.follow(o, par, nil)
	check.near(x, 210, 1e-6, "the parent moves: he moves with him")
end)

check.run("D-BOSS-545: hung on another enemy: on that one's frame without its root (EXE 0x4002), and obj_set_dir gives angles there (EXE): five bodies come in from five sides and meet", function()
	-- a way that begins 0 from the middle, goes 300 ahead, comes back to it
	local function root(o) o.motion.root = { x = { [0] = 0, 0, 0 }, y = { [0] = 0, 0, 40 }, z = { [0] = 0, 300, 0 }, yaw = { [0] = 0, 0, 0 } } end
	local par = BossObj.new({ handle = 0x5000, pos = { 100, -80, -50 } })
	par.dir = 0; root(par)
	local list = {}
	for k = 1, 4 do
		local o = BossObj.new({ handle = 0x5000 + k, pos = { 0, 0, 0 } }); root(o)
		o.attach, o.attach_local = { 0x5000, 16386, 4, 0, 0 }, { 0, 0, 0, 0 }
		BossObj.set_dir(o, 0, k * 1.256637, 0)
		check.near(math.cos(BossObj.facing(o) - k * 1.256637), 1, 1e-9, "turned in the frame (whole turns apart is the same)")
		list[k] = o
	end
	for t, r in ipairs({ { 300, 0 }, { -300, 40 } }) do
		local z = t == 1 and 300 or 0
		par.motion.rlast = { 0, r[2], z, 0 }
		par.pos.x, par.pos.y, par.pos.z = 100, -80 - r[2], -50 + z -- (the root's way is in his place)
		for k, o in ipairs(list) do
			local x, y, w = BossObj.follow(o, par, { 0, r[2], r[1], 0 })
			local a = k * 1.256637
			check.near(x, 100 + z * math.sin(a), 1e-3, k .. " x at " .. t); check.near(w, -50 + z * math.cos(a), 1e-3, k .. " z at " .. t); check.near(y, -80 - r[2], 1e-3)
			check.near(math.cos(BossObj.facing(o) - a), 1, 1e-6)
		end
	end
	-- a player's proxy has no root in its place: as it was
	local p = { proxy = true, pos = { x = 5, y = 0, z = 6 }, dir = 0, motion = { root = par.motion.root, rlast = { 0, 0, 300, 0 } } }
	list[1].attach_local = { 0, 0, 0, 0 }
	local x, _, z = BossObj.follow(list[1], p, nil)
	check.near(x, 5, 1e-6); check.near(z, 6, 1e-6)
end)

check.run("the white is never missed: it starts with the first frame this client can show it in", function()
	local F, st = 1 / 60, {}
	local function a(now, wo, won, wi, win) local o, i = BossCmd.white_seen(st, now, wo, wi); return BossCmd.hold_white(now, o, won, i, win) end
	-- the clash's pair is told 0.1 s after its frame was drawn
	check.eq(a(10.09, 0, 0, 0, 0), 0)
	check.eq(a(10.1, 10, 0, 10 + F, 0), 1, "told late"); check.eq(a(10.1 + 1.5 * F, 10, 0, 10 + F, 0), 1); check.eq(a(10.1 + 2.1 * F, 10, 0, 10 + F, 0), 0)
	-- told in time, but this PC draws 15 frames a second
	st = {}
	check.eq(a(19.99, 20, 0, 20 + F, 0), 0); check.eq(a(19.99 + 4 * F, 20, 0, 20 + F, 0), 1); check.eq(a(19.99 + 8 * F, 20, 0, 20 + F, 0), 0)
	-- somebody who joins long after sees none
	st = {}
	check.eq(a(25, 20, 0, 20 + F, 0), 0)
end)

check.run("T7b: the clash screen (GUESS framing, white fade) and the release spot (pure)", function()
	-- white: out over its frames from the whiteout's time, held, back over the whitein's frames
	check.eq(BossCmd.hold_white(5, 0, 2, 0, 2), 0, "none")
	local F = 1 / 60
	check.near(BossCmd.hold_white(10, 10, 4, 0, 0), 0.25, 1e-6, "the first frame is a step on the way already (EXE)")
	check.near(BossCmd.hold_white(10 + F, 10, 4, 0, 0), 0.5, 1e-6)
	check.near(BossCmd.hold_white(10.5, 10, 2, 0, 2), 1, 1e-6, "white until the whitein")
	-- back: two full frames first (mode 1: +0x104 = 1), then a step down on each
	check.eq(BossCmd.hold_white(10.5, 10, 2, 10.5, 8), 1); check.eq(BossCmd.hold_white(10.5 + 1.9 * F, 10, 2, 10.5, 8), 1)
	check.near(BossCmd.hold_white(10.5 + 2 * F, 10, 2, 10.5, 8), 7 / 8, 1e-6); check.near(BossCmd.hold_white(10.5 + 5 * F, 10, 2, 10.5, 8), 4 / 8, 1e-6)
	check.near(BossCmd.hold_white(10.5 + 9 * F, 10, 2, 10.5, 8), 0, 1e-6, "back")
	-- the clash: whiteout(1), a frame, whitein(1) = both 0 frames long (world.lua): full at once, for 3 frames
	for i, a in ipairs({ 1, 1, 1, 0, 0 }) do
		check.eq(BossCmd.hold_white(10 + (i - 1) * F + 1e-5, 10, 0, 10 + F, 0), a, "the clash, frame " .. i)
	end
	-- a whitein alone (the take-back's camera motion "80"): white from its time
	check.eq(BossCmd.hold_white(9.99, 0, 0, 10, 8), 0); check.eq(BossCmd.hold_white(10, 0, 0, 10, 8), 1)
	check.near(BossCmd.hold_white(10 + 5 * F, 0, 0, 10, 8), 4 / 8, 1e-6)
	check.eq(BossCmd.hold_white(9.99, 3, 0, 10, 8), 1, "an open whiteout stays until then")
	-- the view: looks at the midpoint, from the held fighter's side, off the line between them, away from both
	local eye, look = BossCmd.hold_view({ x = 0, y = 0, z = 0 }, { x = 100, y = 0, z = 0 }, 0)
	check.near(look.x, 50, 1e-6, "the midpoint"); check.near(look.y, 0, 1e-6)
	check.eq(eye.x < 50, true, "from his side")
	check.eq(math.abs(eye.y) > 50, true, "off the line (a side view)")
	check.eq(eye.z > look.z, true, "a little above")
	local e2 = BossCmd.hold_view({ x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }, 90)
	check.eq(e2.y < 0, true, "on one spot: behind his facing (yaw 90 = +y, so from -y)")
	-- The End (live 2026-12-21 r4, ACTOR lines): he is thrown up and away; the held fighter stays in the picture (KH2's own shot has him in the
	-- middle nearly all the time: PUBLIC footage), feet and head, 75 degrees wide on a 4:3 frame
	for _, b in ipairs({ { 0, 0, 1 }, { 0, 0, 35 }, { 0, 0, 103 }, { 0, 0, 188 }, { -9, 226, 261 } }) do
		local e, l = BossCmd.hold_view({ x = 0, y = 0, z = 0 }, { x = b[1], y = b[2], z = b[3] }, 92)
		local fx, fy, fz = l.x - e.x, l.y - e.y, l.z - e.z
		local n = math.sqrt(fx * fx + fy * fy + fz * fz)
		fx, fy, fz = fx / n, fy / n, fz / n
		local h = math.sqrt(fx * fx + fy * fy)
		for _, z in ipairs({ 0, 70 }) do
			local qx, qy, qz = -e.x, -e.y, z - e.z
			local ahead = qx * fx + qy * fy + qz * fz
			local side = (qx * fy - qy * fx) / h
			local up = -qx * fx * fz / h - qy * fy * fz / h + qz * h
			local tx = math.tan(math.rad(37.5))
			check.eq(ahead > 60 and ahead < 330, true, ("boss %d u up: %.0f u away"):format(b[3], ahead))
			check.eq(math.abs(side / ahead) < tx * 0.9 and math.abs(up / ahead) < tx * 0.75 * 0.9, true,
				("boss %d u up, %d over his feet: %.2f %.2f"):format(b[3], z, side / ahead / tx, up / ahead / tx / 0.75))
		end
	end
	-- release: out of the boss's body (flat radii), along the line from him; on one spot: back from the fighter's facing
	local x, y = BossCmd.release_spot(10, 0, 0, 0, 16, 16, 0)
	check.near(x, 34, 1e-6, "pushed to r1 + r2 + 2 from his centre"); check.near(y, 0, 1e-6)
	x, y = BossCmd.release_spot(0, 0, 0, 0, 16, 16, 90)
	check.near(x, 0, 1e-6); check.near(y, -34, 1e-6, "same spot: behind his facing")
	x, y = BossCmd.release_spot(100, 0, 0, 0, 16, 16, 0)
	check.eq(x, 100, "already clear: not moved")
end)

check.run("T7b: obj_move_to_space(player, 250, 0) (the take-back, L15323): clear of the ring's wall by r (GUESS-light), pinned", function()
	local code = {
		"init", { "pop.wp", 4 }, { "ret" },
		"main",
		{ "push.d.wp", 8 }, { "bnez", "wait" },
		{ "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		{ "push.d.wp", 8 }, { "push.s", 250 }, { "push", 0 }, { "syscall", 1, 220 },
		"wait", { "halt" }, { "b", "main" },
	}
	local run = BossRun.new({ bytes = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 }),
		def = { captures = CAP13 }, mode = "data", level = 99, fighters = { 1, 2, 3 }, rng = 7, registry = BdxCall,
		pos = function(id) local p = ({ { 420, 0, 0 }, { 450, 0, 0 }, { -480, 0, 0 } })[id]; if p then return p[1], p[2], p[3] end end,
		world = Ring.world({ x = 0, y = 0, z = 0, r = 200 }) }) -- 508 cm
	local h = holds_after(run, 1)
	local id = next(h)
	check.eq(id ~= nil and h[id].place ~= nil, true, "the held one is placed")
	local pl = h[id].place
	check.near(math.sqrt(pl.x * pl.x + pl.z * pl.z), 508 - 250, 0.1, "250 cm clear of the wall (ring 508 cm)")
end)

check.run("T7b fix round 1: free_spot pushes out of every blocker (the boss, another fighter), ours MP", function()
	local x, y = BossCmd.free_spot(0, 0, 16, { { x = 0, y = 0, r = 16 }, { x = 10, y = 0, r = 16 } }, 180)
	check.eq(math.sqrt(x * x + y * y) >= 34 - 1e-6, true, "out of the boss")
	check.eq(math.sqrt((x - 10) ^ 2 + y * y) >= 34 - 1e-6, true, "out of the other fighter")
	x, y = BossCmd.free_spot(200, 0, 16, { { x = 0, y = 0, r = 16 } }, 0)
	check.eq(x .. "," .. y, "200,0", "clear: not moved")
end)

-- D-BOSS-686. The film: Saix 1.15 m from the round wall of his pit, Sora let go 90 cm from it (KH2's distance, his body's r) and stepped out of Saix to 48 cm: the last camera ended in his body
check.run("D-BOSS-686: out of the others, but never nearer to the wall than his body: along it", function()
	local WALL = 100 -- he may come to x = 100
	local function keep(x, y) return math.min(x, WALL), y end
	local function off(x, y, b) return math.sqrt((x - b.x) ^ 2 + (y - b.y) ^ 2) end
	for _, c in ipairs({ { 100, 0, 90, 3 }, { 100, 0, 90, -3 }, { 100, 0, 90, 0 }, { 95, 5, 95, 5 }, { 100, 0, 66, 0 } }) do
		local b = { x = c[3], y = c[4], r = 16 }
		local x, y = BossCmd.free_in(c[1], c[2], 16, { b }, 0, keep)
		check.eq(x <= WALL + 1e-6, true, "not into the wall: " .. x); check.eq(off(x, y, b) >= 34 - 1e-3, true, "out of him: " .. off(x, y, b)); check.eq(math.abs(y - c[2]) <= 40, true, "the short way: " .. y)
	end
	local x, y = BossCmd.free_in(100, 0, 16, { { x = 90, y = 3, r = 16 } }, 0, keep); check.eq(y < 0, true, "to the side he is on already")
	x, y = BossCmd.free_in(50, 7, 16, { { x = 200, y = 0, r = 16 } }, 0, keep); check.eq(x .. "," .. y, "50,7", "clear: not moved")
	x, y = BossCmd.free_in(50, 0, 16, { { x = 60, y = 0, r = 16 } }, 0, keep); check.near(x, 26, 1e-6); check.near(y, 0, 1e-6, "no wall there: as free_spot")
	-- shut in on all sides: the wall is what counts
	x, y = BossCmd.free_in(100, 0, 16, { { x = 90, y = 0, r = 16 }, { x = 100, y = 40, r = 16 }, { x = 100, y = -40, r = 16 } }, 0, keep); check.eq(x <= WALL + 1e-6, true)
end)

check.run("a started camera is one text: name, place, yaw, start and cancel come together or not at all", function()
	local s = BossCmd.cam_text({ t = 4321.123456789, x = -1234.56, y = 0.25, z = 1e-5, yaw = -90.5, name = "80" })
	local c = BossCmd.cam_read(s)
	check.eq(c.name, "80"); check.near(c.x, -1234.56, 1e-3); check.near(c.y, 0.25, 1e-3); check.near(c.z, 0, 1e-3); check.near(c.yaw, -90.5, 1e-3)
	check.eq(c.cancel, 0); check.eq(c.ease, false)
	-- its time = the number an NW2Float of the same moment has (32 bits): the hold and its camera begin in the same picture
	check.eq(c.t, 4321.12353515625)
	for _, t in ipairs({ 0.1, 50, 1 / 3, 70000.0123 }) do check.eq(BossCmd.cam_read(BossCmd.cam_text({ t = t, x = 0, y = 0, z = 0, yaw = 0, name = "a" })).t, tonumber(require("ffi").new("float", t))) end
	c.cancel, c.ease = 4322, true
	local d = BossCmd.cam_read(BossCmd.cam_text(c))
	check.eq(d.t, c.t); check.eq(d.x, c.x); check.eq(d.cancel, 4322); check.eq(d.ease, true); check.eq(d.name, "80")
	for _, bad in ipairs({ "", "80", "1|2|3" }) do check.eq(BossCmd.cam_read(bad), nil) end
	check.eq(BossCmd.cam_read(nil), nil)
end)

-- Opt-in, a real build's table: KH2SORA_GEN = gen/boss_roxas.lua (never git); a build from before the cameras has no cams
local gen = os.getenv("KH2SORA_GEN")
local cams = gen and dofile(gen).cams
if cams then
	check.run("his real table: CAM_WHITE = the fade inside his camera motion, begun 1 GFR earlier (D-BOSS-41)", function()
		for name, c in pairs(cams) do
			local w, f = BossCmd.CAM_WHITE[name], c.fades or {}
			check.eq(#f, w and 1 or 0, name .. ": its fades")
			if w then check.eq(f[1][3], 5, "from white"); check.eq(f[1][2], w[2], "as long"); check.eq(f[1][1] - w[1], 1, "1 GFR apart") end
		end
		check.eq(cams["80"] ~= nil, true)
	end)
elseif gen then
	print("SKIP CAM_WHITE against the gen: it has no cams")
end

-- ---------------------------------------------------------------- a press that comes late: the player saw it in time (D-BOSS-94)
-- each player's own screen: what the server had `lag` frames ago; his press is there `lag` frames later
local function late_try(ping, press_at, o)
	o = o or {}
	local run = new_run(clash_bytes(), { captures = { [253] = { len = 90, loop_top = 90, rg = { { 19, 10, 20, {} } } } } })
	local lag = ping * 60 / 2 -- one way
	local hist, first, last, got, why = {}, nil, nil, nil, nil
	for i = 1, 70 do
		BossRun.frame(run); BossRun.end_frame(run)
		hist[i] = select(4, BossCmd.view(run.fight, 2))
		if hist[i] == 672 then first = first or i; last = i end
		local at = press_at(first, last, i) -- the frame of the window his press belongs to, once it is known
		if at and got == nil and i >= at + 2 * lag + (o.jitter or 0) then
			if o.before then o.before(run) end
			got, why = BossRun.press(run, 2, 672, 3, BossCmd.late_frames(ping))
			if o.again then o.again(run, BossCmd.late_frames(ping)) end
		end
	end
	return got, why, run
end
local function at_end(first, last, i) return last and i > last and last or nil end

-- live (tick 66, ping 116): the last presses came 9 to 15 frames after the end, or one ping later (18 to 23). A message that must arrive waits until the one before it is confirmed,
-- so the news that the command is gone can lose a ping, and the press another. jitter = these waits + 3 frames (a tick, a picture, a packet)
check.run("The End pressed in the last frame a player sees it: taken with 0, 30, 60, 120 and 200 ms alike, also when the news, the press or both had to wait a ping", function()
	for _, ping in ipairs({ 0, 0.03, 0.06, 0.12, 0.2 }) do
		for waits = 0, 2 do
			local jitter = math.ceil(waits * ping * 60) + 3
			local ok, why, run = late_try(ping, at_end, { jitter = jitter })
			check.eq(ok, true, ("ping %.2f jitter %d: %s"):format(ping, jitter, tostring(why)))
			check.eq(BdxVM.peek(run.vm, W + 16), 672, "his script hears of it")
		end
	end
end)

check.run("no longer than three times his ping and a little, never over 700 ms", function()
	check.near(BossCmd.late_frames(0), 6, 1e-9, "alone: as ever"); check.near(BossCmd.late_frames(0.03), 11.4, 1e-9); check.near(BossCmd.late_frames(0.12), 27.6, 1e-9)
	check.near(BossCmd.late_frames(0.2), 42, 1e-9); check.near(BossCmd.late_frames(5), 42, 1e-9, "however high his ping is"); check.near(BossCmd.late_frames(-1), 6, 1e-9)
	for _, ping in ipairs({ 0, 0.06, 0.12, 0.2 }) do
		local ok, why = late_try(ping, at_end, { jitter = math.ceil(2 * ping * 60) + 9 })
		check.eq(ok, false, "ping " .. ping); check.eq(why, "cmd")
	end
end)

check.run("late: only what was really offered, only once, only while nothing else has begun, not after the fight", function()
	local function wrong(run)
		check.eq(select(2, BossRun.press(run, 2, 672, 1, 18)), "cmd", "another row")
		check.eq(select(2, BossRun.press(run, 1, 672, 3, 18)), "none", "another fighter")
		check.eq(select(2, BossRun.press(run, 2, 675, 3, 18)), "cmd", "another command")
		check.eq(select(2, BossRun.press(run, 2, 672, 3)), "cmd", "no time allowed: as before")
	end
	check.eq(late_try(0.12, at_end, { before = wrong, again = function(run, late) check.eq(BossRun.press(run, 2, 672, 3, late), false, "a second press") end }), true)
	check.eq(late_try(0.12, at_end, { before = function(run) run.boss.motion.n = (run.boss.motion.n or 0) + 1 end }), false, "he does something else already")
	check.eq(late_try(0.12, at_end, { before = function(run) BossRun.let_go(run, 2) end }), false, "he is not held any more")
	check.eq(select(2, late_try(0.12, at_end, { before = function(run) run.dead = true end })), "over")
	check.eq(select(2, late_try(0.12, at_end, { before = function(run) BossRun.out(run, 2, "dead") end })), "out")
end)

check.run("Reversal, the same: in time on his screen, late here", function()
	for _, ping in ipairs({ 0, 0.06, 0.12, 0.2 }) do
		local f = fight3()
		for _ = 1, 30 do BossCmd.offer(f, 2, 675, 0, "m1"); BossCmd.tick(f) end
		for _ = 1, math.ceil(ping * 60) + 2 do BossCmd.tick(f) end
		check.eq(BossCmd.view(f, 2), 0, "gone here")
		check.eq(BossCmd.take(f, 2, 675, 0, BossCmd.late_frames(ping), "m2"), false, "his next motion")
		check.eq(BossCmd.take(f, 2, 675, 0, BossCmd.late_frames(ping), "m1"), true, "ping " .. ping)
		check.eq(BossCmd.take(f, 2, 675, 0, BossCmd.late_frames(ping), "m1"), false, "once")
	end
end)

check.run("late, with friends: his press and a friend's new offer keep their order: whoever's press is here first has it, the other is refused; 4 and 8 fighters", function()
	local late = BossCmd.late_frames(0.2)
	for _, n in ipairs({ 4, 8 }) do
		for _, first in ipairs({ 1, 2 }) do
			local f = BossFight.new({ fighters = (function() local t = {}; for i = 1, n do t[i] = i end return t end)(), tables = {}, pos = function() return 0, 0, 0 end })
			local owner -- (core/bosschain.lua: another's press is refused while a chain runs)
			local function press(id) local ok, why = BossCmd.take(f, id, 444, 0, late, "m1", function() return owner and owner ~= id and "chain" or nil end); if ok then owner = id end return ok, why end
			BossCmd.offer(f, 1, 444, 0, "m1"); BossCmd.tick(f)
			for _ = 1, 38 do BossCmd.offer(f, 2, 444, 0, "m1"); BossCmd.tick(f) end -- (he aims at the second one now; the first still had it on his screen)
			check.eq((BossCmd.view(f, 1)), 0); check.eq((BossCmd.view(f, 2)), 444)
			check.eq(press(first), true, n .. ": the first press here"); check.eq(select(2, press(3 - first)), "chain", "the second")
			check.eq(select(2, press(3)), "none", "one who never had it")
		end
	end
end)

check.run("the ? rows are never taken late", function()
	local f = fight3()
	BossCmd.top(f, 2, { 104, 672, 104, 104 }, "m1"); BossCmd.tick(f); BossCmd.top(f, 2, { 672, 104, 104, 104 }, "m1")
	check.eq(select(2, BossCmd.take(f, 2, 104, 1, 18, "m1")), "cmd"); check.eq(BossCmd.take(f, 2, 672, 2, 18, "m1"), true)
end)

check.run("Axel's three commands: KH2's names; their prompts by cmd Mark 3 / 4 / 8", function()
	check.eq(BossCmd.NAME[444], "Burst Frontier"); check.eq(BossCmd.NAME[490], "Overtaker"); check.eq(BossCmd.NAME[443], "Clear Light")
	local function m(c) local d = BossCmd.MARK[c]; return ("%d %d %s %s"):format(d.on, d.off, tostring(d.push), tostring(d.button)) end
	check.eq(m(675), "58 57 77 30"); check.eq(m(444), "54 53 nil nil"); check.eq(m(490), "56 55 nil nil"); check.eq(m(443), "64 63 80 30")
end)

check.run("the signs of Saix's, Xaldin's, Xigbar's and Larxene's commands by cmd Mark (EXE: 2 to 8 = 52 to 64; EXE: 58 to 64 with a button and PUSH! 77 to 80)", function()
	local mark = { [649] = 2, [492] = 3, [682] = 4, [493] = 5, [658] = 6, [659] = 7, [597] = 7, [598] = 7, [491] = 8 } -- DATA 03system cmd
	for cmd, n in pairs(mark) do
		local d, on = BossCmd.MARK[cmd], 48 + 2 * n
		check.eq(d and d.on, on, cmd); check.eq(d.off, on - 1); check.eq(d.push, n >= 5 and 72 + n or nil, cmd); check.eq(d.button, n >= 5 and 30 or nil); check.eq(d.curve, true); check.eq(BossCmd.NAME[cmd] ~= nil, true)
	end
end)

check.run("a sign's place between two that were heard; another body's or ball's at once; none when nothing is heard for long", function()
	local l = {}
	check.eq(BossCmd.mark_at(l, 1), nil)
	BossCmd.mark_push(l, 1, 5, 0, 0, 0); BossCmd.mark_push(l, 1.1, 5, 10, 20, 30); BossCmd.mark_push(l, 1.05, 5, 99, 99, 99)
	check.near((BossCmd.mark_at(l, 1.05)), 5, 1e-6, "one that came too late counts nothing"); check.near(select(3, BossCmd.mark_at(l, 1.05)), 15, 1e-6)
	check.eq((BossCmd.mark_at(l, 0.9)), 0); check.eq((BossCmd.mark_at(l, 1.3)), 10); check.eq(BossCmd.mark_at(l, 1.7), nil)
	BossCmd.mark_push(l, 1.2, 6, 500, 0, 0); check.eq((BossCmd.mark_at(l, 1.15)), 500); BossCmd.mark_push(l, 1.3, 6, 600, 0, 0); check.near((BossCmd.mark_at(l, 1.25)), 550, 1e-6)
	for i = 1, 100 do BossCmd.mark_push(l, 2 + i, 6, i, 0, 0) end; check.eq(#l, BossCmd.MARK_KEEP)
end)

check.run("the hint: fire at the first hit it spares him, a last blow only after ten seconds without one; each once a fight (D-BOSS-217)", function()
	local h = {}
	check.eq(BossCmd.hint(h, 0, false, true), nil, "not spared"); check.eq(BossCmd.hint(h, 1, true, true), BossCmd.HINT_FIRE); check.eq(BossCmd.hint(h, 2, true, true), nil)
	check.eq(BossCmd.hint(h, 20, true, false), nil, "a combo's first hits"); check.eq(BossCmd.hint(h, 29.9, true, false), nil)
	check.eq(BossCmd.hint(h, 30, true, false), BossCmd.HINT_LAST); check.eq(BossCmd.hint(h, 60, true, false), nil)
	h = {}
	BossCmd.hint(h, 0, true, false); BossCmd.hint(h, 5, true, true); check.eq(BossCmd.hint(h, 11, true, false), nil, "it burned meanwhile: anew")
	local l = BossCmd.hint_text(BossCmd.HINT_FIRE, "Axel", BossCmd.BUTTON.xbox)
	check.eq(l:find("press Y for Burst Frontier", 1, true) ~= nil, true, l); check.eq(#BossCmd.hint_text(BossCmd.HINT_LAST, "Roxas", "E") > 20, true); check.eq(BossCmd.hint_text(0, "Axel", "E"), nil)
end)
