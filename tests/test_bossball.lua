-- What Xigbar's scope and Warp Snipe need of the shared fight (core/bossrun.lua, bosscmd.lua, bossfight.lua, bdxcall/obj.lua): the press hands the script the attack it was offered on, one
-- command at two places is offered at the nearer, a target that stays through a whole view, the bones of a fighter, a camera with a place of its own. Scripts and numbers of our own
local check = require("lib.check")
local F = require("lib.seph_fix")
local BdxVM = require("kh2sora.core.bdxvm")
local BossRun, BossFight, BossCmd = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bosscmd")
local W, f2b = F.W, BdxVM.f2b
local REC, V = W + 400, W + 300
local function circle(n) local at = {}; for i = 1, n do at[i] = { 300 * math.cos(i), 300 * math.sin(i) } end return at end
-- his script writes what a press hands it: W+0 the command, W+4 the aim's owner, W+8 the aim's attack
local TAKE = { "take", { "pop.wp", 128 }, { "pop.wp", 132 }, { "pop.wp", 136 }, { "ret" } }
local function ball(t, x, z, cmd, r, y)
	F.rec(t, REC, t.boss.handle)
	local a = F.call(t, 2, 10, { REC, 1202, -1, 0 })
	F.call(t, 2, 12, { a, F.vec(t, V, x, y or -60, z) })
	t.fight.attacks[a].rc = { cmd = cmd, r = r }
	return a
end
local function fight(o)
	o = o or {}
	o.triggers, o.more = { [BossRun.KEY_REACTION] = "take" }, TAKE
	return F.run({}, o)
end

check.run("a press on one of his attacks: his script's aim names that attack and whose it is; a press on his body names none (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = fight({ at = circle(n) })
		t.step(1)
		local id = BossFight.pick_target(t.fight)
		local a = ball(t, t.at[id][1], t.at[id][2], 492, 150)
		t.step(1)
		check.eq((BossCmd.view(t.fight, id)), 492)
		check.eq(BdxVM.peek(t.vm, BossRun.AIM), t.boss.handle)
		check.eq(BossRun.press(t.run, id, 492), true)
		check.eq(BdxVM.peek(t.vm, BossRun.AIM), t.boss.handle); check.eq(BdxVM.peek(t.vm, BossRun.AIM + 8), a)
		t.fight.attacks[a] = nil; t.fight.used = nil
		t.step(3)
		BossCmd.offer(t.fight, id, 491, BossCmd.RC); check.eq(BossRun.press(t.run, id, 491), true); check.eq(BdxVM.peek(t.vm, BossRun.AIM + 8), 0, "his body")
	end
end)
check.run("a ball that a fighter sent: the aim's owner is who the script says, else its own", function()
	local t = fight({ at = circle(2) })
	t.step(1)
	local id = BossFight.pick_target(t.fight)
	for _, own in ipairs({ false, true }) do
		F.rec(t, REC, t.h(id))
		local a = F.call(t, 2, 10, { REC, 1320, -1, 0 })
		F.call(t, 2, 12, { a, F.vec(t, V, t.at[id][1], -60, t.at[id][2]) })
		t.fight.attacks[a].rc = { cmd = 597, r = 200, owner = own and t.boss.handle or nil }
		t.fight.pick = id; BossRun.rc_offers(t.run)
		check.eq(BossRun.press(t.run, id, 597), true); check.eq(BdxVM.peek(t.vm, BossRun.AIM), own and t.boss.handle or t.h(id))
		t.fight.attacks[a], t.fight.used = nil, nil
	end
end)
check.run("the ball is over before the press arrives: refused, his script hears nothing; still on its way: a late press counts", function()
	for _, gone in ipairs({ true, false }) do
		local t = fight({})
		t.step(1)
		BossFight.pick_target(t.fight)
		local a = ball(t, 300, 0, 492, 150)
		t.step(1); check.eq((BossCmd.view(t.fight, 1)), 492)
		if gone then t.fight.attacks[a] = nil else F.call(t, 2, 12, { a, F.vec(t, V, -900, -60, 0) }) end
		t.step(4); check.eq((BossCmd.view(t.fight, 1)), 0)
		local n = t.run.rcn or 0
		local ok, why = BossRun.press(t.run, 1, 492, nil, 20)
		check.eq(ok, not gone); check.eq((t.run.rcn or 0) - n, gone and 0 or 1); if gone then check.eq(why, "gone"); check.eq(t.fight.used, nil) end
	end
end)
check.run("the same command on a ball and on his body: the nearer one has the sign", function()
	local t = fight({ at = { { 900, 0 } }, edit = function(d) d.reactions = { { cmd = 598, group = 6, shape = 0, r = 5000, h = 5000, bone = 16384 } } end })
	t.step(1); BossFight.pick_target(t.fight)
	F.rec(t, REC, t.boss.handle); F.call(t, 1, 52, { REC, 6 })
	local on = require("kh2sora.core.bossobj").group_on(t.boss, 6)
	check.eq(on, true, "the row is open")
	ball(t, 700, 0, 598, 3000); t.step(1)
	local e = BossCmd.reaction(t.fight, 1); check.eq(e.cmd, 598); check.eq(e.ball ~= nil, true)
	t.fight.attacks = {}; ball(t, 2800, 0, 598, 3000); t.step(1)
	e = BossCmd.reaction(t.fight, 1); check.eq(e.cmd, 598); check.eq(e.ball, nil)
end)

check.run("a fixed target stays through new attacks and acts; gone: the others are picked as ever (4, 8 fighters)", function()
	for _, n in ipairs({ 4, 8 }) do
		local t = F.run({}, { at = circle(n) })
		t.step(1); t.fight.fixed = n
		for i = 1, n do t.fight.last_hitter = i; BossFight.repick(t.fight); check.eq(BossFight.pick_target(t.fight), n) end
		BossFight.out(t.fight, n, "dead"); check.eq(BossFight.pick_target(t.fight) ~= n, true)
		t.fight.fixed = nil; check.eq(BossFight.pick_target(t.fight) ~= nil, true)
	end
end)

check.run("a fighter's bones, where the boss's file knows them: a point over his feet; without, and on the boss, as ever", function()
	for _, with in ipairs({ true, false }) do
		local t = F.run({}, { at = { { 300, 40, -20 } }, edit = function(d) if with then d.fighter_bones = { [140] = 141, [0x4001] = 85 } end end })
		t.step(1); F.rec(t, REC, t.h(1))
		local x, y, z = F.get(t, F.call(t, 1, 83, { REC, 0x4001, F.vec(t, V, 0, 0, 0) }))
		check.near(x, 300, 0.01); check.near(z, 40, 0.01); check.near(y, with and -105 or -20, 0.01)
		x, y, z = F.get(t, F.call(t, 1, 83, { REC, 140, F.vec(t, V, 15, 0, 0) }))
		if with then check.near(x, 300, 0.01); check.near(z, 40, 0.01); check.near(y, -20 - 156, 0.01, "its x axis is up") else check.near(y, -20, 0.01) end
	end
end)

check.run("a camera with a place of its own: for that camera alone", function()
	local t = F.run({}, { at = circle(2) }); t.step(1)
	local p = t.run.world.obj(t.h(2)); p.cam, p.cam_n, p.cam_at = "00", 1, { n = 1, 5, 6, 7, dir = 2 }
	local c = BossRun.cams(t.run)
	check.eq(c[1], nil); check.eq(c[2].at[2], 6); check.eq(c[2].dir, 2)
	p.cam_n = 2; c = BossRun.cams(t.run); check.eq(c[2].at, nil); check.eq(c[2].dir, nil)
end)

check.run("a held fighter whose motion has ended stays held while his script's thread on him runs (def.hook_holds), and is free when it is over; without: free at the motion's end", function()
	for _, with in ipairs({ true, false }) do
		-- the thread on him waits 30 frames (W+20 counts), then it is over
		local t = F.run({}, { at = circle(2), triggers = { [99] = "hook" }, more = { "hook", { "push.d.wp", 80 }, { "push", 1 }, { "add" }, { "pop.wp", 80 }, { "halt" }, { "push.d.wp", 80 }, { "push", -30 }, { "add" }, { "sltz" }, { "bnez", "hook" }, { "ret" } },
			edit = function(d) d.captures = { [253] = { len = 4, loop_top = 4 } }; d.hook_holds = with or nil end })
		t.step(1)
		local boss = F.rec(t, W + 460, t.boss.handle); F.rec(t, REC, t.h(2))
		local id = F.call(t, 1, 29, { boss, REC, 253, 0 }); check.eq(id ~= 0, true)
		BdxVM.poke(t.vm, W + 80, 0)
		local th = BdxVM.spawn(t.vm, t.vm.prog.triggers[99], { t.h(2) }, "hook#1"); th.hook_on = t.h(2)
		t.step(12); check.eq(BossRun.holds(t.run)[2] ~= nil, with); check.eq(F.call(t, 1, 101, { REC }), with and 1 or 0)
		if with then check.eq(F.call(t, 1, 238, { REC }), id) end
		t.step(24); check.eq(BossRun.holds(t.run)[2], nil)
	end
end)

-- The other three with their own scripts (opt-in: KH2SORA_SAIX_GEN, _XALDIN_GEN, _LARXENE_GEN = a build's gen files, never in git). None of them makes a command on an attack (attack_set_rc): the
-- press must hand them what it did before those two rules: the body whose command it was, no attack, and it is never refused as "gone"
local Sim = require("lib.axel_sim")
local BossKin, BossGen, BdxCall = require("kh2sora.core.bosskin"), require("kh2sora.core.bossgen"), require("kh2sora.core.bdxcall")
for _, g in ipairs({ "seph", "org", "mob" }) do require("kh2sora.core.bdxcall." .. g) end
for name, cmds in pairs({ saix = { 493, 658, 659 }, xaldin = { 649, 647 }, larxene = { 682 } }) do
	local path = os.getenv("KH2SORA_" .. name:upper() .. "_GEN")
	if not path or path == "" then print("SKIP REAL " .. name .. " (KH2SORA_" .. name:upper() .. "_GEN)")
	else
		check.run("REAL " .. name .. ": each press names the body whose command it was and no attack (1, 4, 8 fighters)", function()
			local want = {}
			for _, c in ipairs(cmds) do want[c] = true end
			local press, n, wrong = BossRun.press, {}, nil
			BossRun.press = function(run, id, cmd, slot, late)
				local V = run.kin and BossKin.by_key(run.kin, BossCmd.key_of(run.fight, id, cmd, slot)) or run
				if BossCmd.ball_of(run.fight, id, cmd, slot) then wrong = wrong or cmd .. ": a ball" end
				local ok, why = press(run, id, cmd, slot, late)
				if ok then
					n[cmd] = (n[cmd] or 0) + 1
					if BdxVM.peek(V.vm, BossRun.AIM) ~= V.boss.handle or BdxVM.peek(V.vm, BossRun.AIM + 8) ~= 0 then wrong = wrong or cmd .. ": the aim" end
				elseif why == "gone" and V then wrong = wrong or cmd .. ": gone" end
				return ok, why
			end
			local ok, err = pcall(function()
				for _, k in ipairs({ 1, 4, 8 }) do
					local def = assert(BossGen.def(name, dofile(path)))
					if def.tables.gauge then def.tables.gauge.value = def.tables.gauge.max end
					local s = Sim.new(def, { seed = 3, n = k, mode = "data", damage = 24, press = want, hp = function() return 60 end })
					for f = 1, 9000 do
						if s:step() ~= "on" then break end
						if name == "xaldin" and f % 60 == 0 then for _, id in ipairs(s.ids) do BossRun.press(s.run, id, 647, BossCmd.ATTACK) end end
					end
				end
			end)
			BossRun.press = press
			assert(ok, err)
			check.eq(wrong, nil)
			local l = {}
			for _, c in ipairs(cmds) do l[#l + 1] = c .. "x" .. (n[c] or 0) end
			print("REAL " .. name .. " presses: " .. table.concat(l, " ")); check.eq((n[cmds[1]] or 0) > 0, true)
		end)
	end
end
