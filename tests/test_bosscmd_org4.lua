-- Commands, prompts and "cannot be hit" for the bosses' scripts (four members, task B3): core/bosscmd.lua's Attack row, core/bossrun.lua cmd_boss, prompt_at,
-- shielded, core/bdxcall/mob.lua 1,165. Made-up scripts and numbers (no KH2 data). Boss space: KH cm, y down.
local check = require("lib.check")
local A = require("lib.bdxasm")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
local BossObj, BossFight = require("kh2sora.core.bossobj"), require("kh2sora.core.bossfight")
local BossRun, BossCmd = require("kh2sora.core.bossrun"), require("kh2sora.core.bosscmd")
local Ring = require("kh2sora.core.ring")
for _, g in ipairs({ "math", "obj", "battle", "world", "seph", "mob" }) do require("kh2sora.core.bdxcall." .. g) end
local W = BdxVM.WORK
local STOCK, LEARN, TAKE = 647, 649, 658 -- the commands' ids (EXE's second value); everything about them here is the test's own
local ATK = BossCmd.ATTACK

-- every frame command_override(W20, W24, him, W28) once W40 is set. Trigger 11: W12 = how often, W16 = the command, W32 = whose. Trigger 6 (a hit): W36 + 1
local function script()
	return A.asm({
		"init", { "pop.wp", 4 }, { "ret" },
		"main",
		{ "push.d.wp", 40 }, { "beqz", "wait" },
		{ "push.d.wp", 20 }, { "push.d.wp", 24 }, { "push.wp", 0 }, { "push.d.wp", 28 }, { "syscall", 1, 165 },
		"wait", { "halt" }, { "b", "main" },
		"react",
		{ "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 },
		{ "push.d.sp", 4 }, { "pop.wp", 16 }, { "push.d.sp", 8 }, { "push.d.pop", 4 }, { "pop.wp", 32 },
		{ "push.d.wp", 12 }, { "push", 1 }, { "add" }, { "pop.wp", 12 }, { "ret" },
		"hit", { "drop" }, { "push.d.wp", 36 }, { "push", 1 }, { "add" }, { "pop.wp", 36 }, { "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [6] = "hit", [11] = "react" }, work = 128 })
end
local function make(def, at, n)
	local ids = {}
	for i = 1, n or #at do ids[i] = i end
	def = def or {}
	def.tables = def.tables or {}
	return BossRun.new({ bytes = script(), def = def, mode = "data", level = 99, fighters = ids, rng = 7,
		pos = function(id) local p = at[id]; if p then return p[1], p[2], p[3] end end,
		registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 5000 }) })
end
-- (whom he attacks: his script asks for "the player", here the test does)
local function step(run, n) for _ = 1, n or 1 do BossFight.pick_target(run.fight, run.fight.now); BossRun.frame(run); BossRun.end_frame(run) end end
local function says(run, slot, cmd, count) for i, v in pairs({ [20] = slot, [24] = cmd, [28] = count, [40] = 1 }) do BdxVM.poke(run.vm, W + i, v) end end
local function word(run, w) return BdxVM.peek(run.vm, W + w) end
local function atk(run, id) local c, n = BossCmd.attack(run.fight, id); return c .. "x" .. n end
local function crowd(n) local t = {}; for i = 1, n do t[i] = { 100 + 50 * i, 0, 0 } end return t end

-- ---------------------------------------------------------------- the calls
check.run("slot 0: Attack's row with its count, for the one he attacks; 0 leaves Attack; the other slots stay free", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run = make({}, crowd(n))
		says(run, 0, STOCK, 9); step(run, 2)
		check.eq(atk(run, 1), "647x9", n .. " fighters")
		for id = 2, n do check.eq(atk(run, id), "0x0", "not for " .. id) end
		check.eq(table.concat({ BossCmd.view(run.fight, 1) }, ","), "0,0,0,0,0", "neither the reaction row nor the menu's four")
		check.eq(BossCmd.key(run.fight, 1), "0,0,0,0,0,647x9")
		says(run, 0, STOCK, 4); step(run); check.eq(atk(run, 1), "647x4", "one row, its newest count")
		says(run, 0, STOCK, 0); step(run, 2); check.eq(atk(run, 1), "0x0"); check.eq(BossCmd.key(run.fight, 1), "0,0,0,0,0")
	end
end)

check.run("slot 1: the reaction row, without a hold and without the gate a row on his body has; slot 2 and 7: nothing", function()
	local run = make({ tables = { cmd = { [TAKE] = { flags = 0x40, require = 493 } } } }, crowd(4))
	says(run, 1, TAKE, 1); step(run, 2)
	check.eq((BossCmd.view(run.fight, 1)), TAKE); check.eq(atk(run, 1), "0x0")
	for id = 2, 4 do check.eq((BossCmd.view(run.fight, id)), 0) end
	for _, slot in ipairs({ 2, 7 }) do says(run, slot, TAKE, 1); step(run, 3); check.eq(BossCmd.key(run.fight, 1), "0,0,0,0,0", "slot " .. slot) end
end)

check.run("slots 3 to 6: the menu's four rows, as a hold's", function()
	local run = make({}, crowd(1))
	for s = 3, 6 do run.ctx.cmd(s, 600 + s, 1, BossFight.handle(run.fight, 1)) end
	check.eq(BossCmd.key(run.fight, 1), "0,603,604,605,606")
end)

check.run("two fighters, two counts: each his own; a press is his alone and leaves the other's", function()
	for _, n in ipairs({ 4, 8 }) do
		local run = make({}, crowd(n))
		local h = function(id) return BossFight.handle(run.fight, id) end
		local function both() run.ctx.cmd(0, STOCK, 9, h(2)); run.ctx.cmd(0, STOCK, 2, h(4)) end
		both(); step(run)
		check.eq(atk(run, 1), "0x0"); check.eq(atk(run, 2), "647x9"); check.eq(atk(run, 4), "647x2")
		check.eq(select(2, BossRun.press(run, 1, STOCK, ATK)), "none")
		both(); check.eq(BossRun.press(run, 4, STOCK, ATK), true)
		check.eq(word(run, 16), STOCK); check.eq(word(run, 32), h(4), "whose"); check.eq(word(run, 12), 1)
		check.eq(atk(run, 4), "0x0", "used"); check.eq(atk(run, 2), "647x9")
		check.eq(select(2, BossRun.press(run, 4, STOCK, ATK, 42)), "none", "one press, one Jump: no late second one")
		BossRun.out(run, 2, "dead"); step(run); check.eq(atk(run, 2), "0x0", "out: his stock is off the screen")
		run.ctx.cmd(0, STOCK, 9, h(2)); check.eq(atk(run, 2), "0x0", "and nothing new")
	end
end)

check.run("Learn while Jumps are in stock: its press leaves Attack's row alone, a Jump leaves Learn; gone when the script stops saying it", function()
	local run = make({}, crowd(1))
	local h = BossFight.handle(run.fight, 1)
	run.ctx.cmd(0, STOCK, 3, h); run.ctx.cmd(1, LEARN, 1, h)
	check.eq(BossRun.press(run, 1, LEARN, BossCmd.RC), true); check.eq(atk(run, 1), "647x3"); check.eq((BossCmd.view(run.fight, 1)), 0)
	run.ctx.cmd(1, LEARN, 1, h); check.eq(BossRun.press(run, 1, STOCK, ATK), true); check.eq((BossCmd.view(run.fight, 1)), LEARN)
	run.ctx.cmd(0, STOCK, 3, h); step(run); check.eq(atk(run, 1), "647x3"); step(run); check.eq(atk(run, 1), "0x0")
	check.eq(select(2, BossRun.press(run, 1, STOCK, ATK, 42)), "none", "the stock is lost (another form): a late press does not bring it back")
end)

check.run("a hook on the boss himself: KH2 has one player, so it is for the one he attacks", function()
	local run = make({}, crowd(4))
	run.ctx.cmd(1, TAKE, 1, run.boss.handle, {}); check.eq((BossCmd.view(run.fight, 1)), TAKE)
	run.ctx.cmd(1, TAKE, 1, run.boss.handle, { fighter = 3 }); check.eq((BossCmd.view(run.fight, 3)), TAKE, "a thread that is one fighter's: his")
end)

check.run("nobody presses anything: the script goes on", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run = make({}, crowd(n)); says(run, 0, STOCK, 9); step(run, 600)
		check.eq(atk(run, 1), "647x9"); check.eq(BossRun.state(run), "on"); check.eq(word(run, 12), 0)
	end
end)

-- ---------------------------------------------------------------- prompts
-- a motion of 40 frames whose bone goes 10 cm a frame ahead, 100 cm to his left and 50 up
local function track(len) local t = {}; for f = 0, len do t[3 * f], t[3 * f + 1], t[3 * f + 2] = 100, 50, 10 * f end return t end
local BODY = { group = 1, cmd = TAKE, shape = 0, bone = 16384, x = 10, y = 20, z = -30, ph = 120, r = 100, h = 60 }
local LANCE = { group = 0, cmd = LEARN, shape = 0, bone = 317, x = 0, y = 0, z = 0, ph = 0, r = 150, h = 100 }
local function def(all)
	return { motions = { [5] = { len = 40, loop_top = 40, rc = { [2] = track(40) } }, [6] = { len = 40, loop_top = 40 } }, motions_exact = true, reactions = { BODY, LANCE }, groups0 = 1,
		rc_all = all and { [LEARN] = true } or nil }
end
local function at_eq(run, offer, x, y, z, why)
	local a, b, c = BossRun.prompt_at(run, offer)
	check.near(a, x, 1e-6, why); check.near(b, y, 1e-6, why); check.near(c, z, 1e-6, why)
end

check.run("prompt_at: a row on his body, turned with him; one on a bone, by its motion; none known: nil and one line", function()
	local lines = {}
	local run = make(def(), crowd(1)); run.log = function(l) lines[#lines + 1] = l end
	local o = run.boss
	o.pos.x, o.pos.y, o.pos.z = 1000, 0, 0
	BossObj.set_yaw(o, 0); at_eq(run, BODY, 990, -100, 30, "left = -x, ahead = +z")
	BossObj.motion_start(o, 5, 0); at_eq(run, LANCE, 900, -50, 0)
	o.motion.t = 12.7; at_eq(run, LANCE, 900, -50, 120, "it moves with the bone")
	BossObj.set_yaw(o, math.pi / 2); at_eq(run, LANCE, 1120, -50, 100, "and with him")
	o.motion.t = 99; at_eq(run, LANCE, 1400, -50, 100, "the last frame holds")
	check.eq(#lines, 0)
	BossObj.motion_start(o, 6, 0); check.eq(BossRun.prompt_at(run, LANCE), nil); check.eq(BossRun.prompt_at(run, LANCE), nil)
	check.eq(#lines, 1, "one line"); check.eq(lines[1]:find("^kh2sora: BOSS reaction row on bone 317 not placed") ~= nil, true)
end)

check.run("prompt_at: a ball, where it is now, with its own offset; before it has a place and once it is gone: nil", function()
	local run = make({}, crowd(1))
	local r = { handle = 1, flags = 0, shape = { pos = { 1, -2, 3 } } }
	at_eq(run, { atk = r }, 1, -2, 3); r.shape.pos = { 50, -2, 3 }; at_eq(run, { atk = r }, 50, -2, 3)
	at_eq(run, { atk = r, off = { 1, 2, 3 } }, 51, 0, 6)
	r.shape.pos = nil; check.eq(BossRun.prompt_at(run, { atk = r }), nil)
	r.shape.pos = { 1, 1, 1 }; r.flags = 0x800; check.eq(BossRun.prompt_at(run, { atk = r }), nil, "freed")
end)

check.run("the offer goes with the bone: each fighter as it passes him (rc_all), else only the one he attacks", function()
	for _, all in ipairs({ true, false }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			-- 1 stands at the bone's beginning, 2 at its end (nearest first: 1 is the one he attacks), the rest far away
			local at = { { -100, 0, -60 }, { -100, 0, 460 } }
			for i = 3, n do at[i] = { 2000, 0, 100 * i } end
			if n == 1 then at[2] = nil end
			local run = make(def(all), at)
			BossObj.set_yaw(run.boss, 0); BossObj.motion_start(run.boss, 5, 0)
			local got = {}
			for _ = 1, 38 do
				step(run)
				for id = 1, n do if BossCmd.view(run.fight, id) == LEARN then local g = got[id] or { math.floor(run.boss.motion.t) }; g[2] = math.floor(run.boss.motion.t); got[id] = g end end
			end
			local w = ("%d fighters, all %s"):format(n, tostring(all))
			check.eq(got[1] ~= nil and got[1][1] <= 2 and got[1][2] <= 14, true, w .. ": the first while it is near him")
			if n > 1 then check.eq(got[2] ~= nil and got[2][1] >= 26, all, w .. ": the second when it has come") end
			for id = 3, n do check.eq(got[id], nil, w) end
		end
	end
end)

check.run("a command on a ball that flies (attack.rc): offered while it is in reach; pressed, his; freed: gone", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run = make({}, crowd(n)) -- 1 at x 150
		local r = { handle = 0x100, atkp_row = 1, flags = 0, shape = { pos = { 150, -50, 1000 }, r = 10 }, rc = { cmd = 597, r = 120, h = 120 } }
		run.fight.attacks[r.handle] = r
		step(run); check.eq((BossCmd.view(run.fight, 1)), 0, "far")
		r.shape.pos = { 150, -50, 100 }; step(run); check.eq((BossCmd.view(run.fight, 1)), 597)
		for id = 2, n do check.eq((BossCmd.view(run.fight, id)), 0, "only for the one he attacks") end
		check.eq(BossRun.press(run, 1, 597, BossCmd.RC), true); check.eq(word(run, 16), 597)
		r.flags = 0x800; step(run, 2); check.eq((BossCmd.view(run.fight, 1)), 0)
	end
end)

check.run("two balls: the nearer one's command; one behind the gate: only while his motion names it", function()
	local run = make({ tables = { cmd = { [598] = { flags = 0x40, require = 5 } } } }, crowd(1))
	local function ball(h, z, cmd) local r = { handle = h, atkp_row = 1, flags = 0, shape = { pos = { 150, -50, z }, r = 10 }, rc = { cmd = cmd, r = 500 } }; run.fight.attacks[h] = r; return r end
	local a, b = ball(0x100, 200, 597), ball(0x110, 100, 492)
	step(run); check.eq((BossCmd.view(run.fight, 1)), 492); b.shape.pos[3] = 300; step(run); check.eq((BossCmd.view(run.fight, 1)), 597)
	a.rc, b.rc = nil, { cmd = 598, r = 500 }; step(run, 2); check.eq((BossCmd.view(run.fight, 1)), 0)
end)

-- ---------------------------------------------------------------- range 27 on the boss: nothing hits him
check.run("range 27 of his motion: no damage, no flinch, no word to his script, but the blow's karma (EXE); before and after it all of them", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local SAFE = { len = 60, loop_top = 60, rg = { { 27, 10, 20, {} } } }
		local run = make({ motions = { [5] = SAFE, [10] = { len = 20, loop_top = 20 } } }, crowd(n))
		local vm, o, fight = run.vm, run.boss, run.fight
		local sheet = BdxVM.SCRATCH + 0x3000
		fight.sheet_addr, fight.vm = sheet, vm; BdxVM.poke(vm, sheet, 1000); BdxVM.poke(vm, sheet + 4, 1000)
		o.btl_bits = 2
		local function hit(id) return BossRun.hit_boss(run, id, 50, 7, 1, { ks1 = 5, ks2 = 5 }) end
		BossObj.motion_start(o, 5, 0); step(run, 12)
		check.eq(BossRun.shielded(run), true); check.eq(BossRun.shielded(run, o), true)
		for id = 1, n do check.eq(hit(id), false) end
		check.eq(BdxVM.peek(vm, sheet), 1000, "HP"); check.eq(fight.karma, 7 * n, "karma"); check.eq(o.motion.slot, 5, "no flinch"); check.eq(word(run, 36), 0, "his script hears nothing")
		check.eq(fight.last_hitter, nil)
		step(run, 12); check.eq(BossRun.shielded(run), false, "over")
		check.eq(hit(n), true); check.eq(BdxVM.peek(vm, sheet), 950); check.eq(fight.karma, 7 * n + 7); check.eq(word(run, 36), 1)
	end
end)

check.run("only his own ranges count, not those of the fighter he holds; an ordinary enemy's hits are as they were", function()
	local run = make({ captures = { [253] = { len = 60, loop_top = 60, rg = { { 27, 0, -1, {} } } } } }, crowd(2))
	local p = run.world.obj(BossFight.handle(run.fight, 1))
	BossObj.capture(p, 253); step(run)
	check.eq(BossRun.untouchable(run, 1), true); check.eq(BossRun.shielded(run), false)
	run.boss.motion.on[27] = true; check.eq(BossRun.shielded(run), true); run.mob = true; check.eq(BossRun.shielded(run), false)
end)
