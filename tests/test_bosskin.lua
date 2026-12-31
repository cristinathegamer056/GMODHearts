-- core/bosskin.lua: more objects of a boss's fight with a script of their own (Larxene's bodies, Saix's claymore, Xigbar's arms). Made-up scripts and numbers, no KH2 data.
local check = require("lib.check")
local F = require("lib.bosskin_fix")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
local BossKin, BossRun = require("kh2sora.core.bosskin"), require("kh2sora.core.bossrun")
local BossFight, BossObj, BossCmd = require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bosscmd")
local REC = F.W + 300 -- a record of a script's: the word at +4 is what a search has found

local function names(t) local out = {}; for i, e in ipairs(BossKin.list(t.K)) do out[i] = e.o.unit_args[1] or 0 end; table.sort(out); return table.concat(out, ",") end

check.run("five of one kind live, each with its own unit argument; its script begins in the frame after, when its maker has given it that; no sixth", function()
	local t = F.fight()
	local main, hs = t.run.boss.handle, {}
	for i = 1, 4 do hs[i] = t.add(32 + i) end
	check.eq(BossKin.obj(t.K, hs[1]).pos.x, 0); check.near(math.abs(BossKin.obj(t.K, hs[1]).dir), math.pi, 1e-6, "the middle, facing pi (EXE)")
	check.eq(t.word(hs[1], 4), 0, "not begun")
	check.eq(BossKin.appear(t.K, F.ID), nil, "five is the most"); check.eq(BossKin.appear(t.K, 1), nil, "not one of his")
	t.step(3)
	for i = 1, 4 do
		check.eq(t.word(hs[i], 4), hs[i]); check.eq(t.word(hs[i], 12), 32 + i, "read when it began"); check.eq(t.word(hs[i], 16), 3, "its own main thread")
		check.eq(t.view(hs[i]).boss.unit_args[2], 1, "Data, as his")
	end
	check.eq(t.word(main, 12), 0); check.eq(t.word(main, 16), 4, "his first slice came with the fight")
	check.eq(names(t), "0,33,34,35,36")
	for _, e in ipairs(BossKin.list(t.K)) do check.eq(e.name, "larxene"); check.eq(e.full, true) end
end)

check.run("a search finds the newest of them, never one that has left; the count too (EXE: a new object stands before the others of its kind)", function()
	local t = F.fight()
	local main = t.run.boss.handle
	local a, b = t.add(20), t.add(20)
	local function found(set, id, ...) t.call(main, set, id, REC, ...); return BdxVM.peek(t.run.vm, REC + 4) end
	check.eq(found(1, 292, 1, 20), b); check.eq(found(1, 292, 1, 99), 0); check.eq(found(1, 114, F.ID), b)
	check.eq(t.call(main, 1, 323, F.ID), 3); check.eq(t.call(b, 1, 323, F.ID), 3)
	BdxVM.poke(t.run.vm, REC + 4, a); check.eq(t.call(main, 1, 222, REC), F.ID)
	t.step(1)
	t.call(b, 1, 28, b)
	check.eq(found(1, 292, 1, 20), a, "at once"); check.eq(t.call(main, 1, 323, F.ID), 2)
	t.step(2)
	check.eq(t.call(main, 1, 94, b), 0, "gone"); check.eq(t.call(main, 1, 94, a), 1); check.eq(#BossKin.list(t.K), 2)
	local g = t.add(0, F.GEAR)
	check.eq(found(1, 210, F.PART), a, "by its part"); check.eq(found(1, 210, F.GEARPART), g); check.eq(found(1, 210, 5), 0); check.eq(found(1, 114, F.GEAR), g)
	check.eq(t.call(main, 1, 323, F.GEAR), 1)
	check.eq(#t.view(a).ctx.same_part(t.run.boss), 2, "larxene_dead asks for these"); check.eq(#t.view(a).ctx.same_part(BossKin.obj(t.K, g)), 1)
end)

check.run("HP: one sheet for all, taken once whichever body is struck; the break-out meter, the flinch and the damage trigger are its own", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at = {}
		for i = 1, n do at[i] = { 300 * math.sin(i), 300 * math.cos(i) } end
		local t = F.fight({ at = at })
		local a, b = t.add(20), t.add(30)
		t.step(2)
		local full = t.hp()
		check.eq(full, math.floor(1000 * BossFight.hp_scale(n) + 0.5), "a body more does not fill it, nor scale it again")
		check.eq(BossRun.hit_boss(t.run, 1, 30, 20, 3, { h = a }), true); check.eq(t.hp(), full - 30)
		check.eq(BossRun.hit_boss(t.run, n, 30, 60, 3, { h = b }), true); check.eq(t.hp(), full - 60)
		check.eq(BossRun.hit_boss(t.run, 1, 10, 5, 3), true, "without a body: the first"); check.eq(t.hp(), full - 70)
		check.eq(t.view(a).fight.karma, 20); check.eq(t.view(b).fight.karma, 60); check.eq(t.run.fight.karma, 5); check.eq(t.view(b).fight.karma_limit, 50)
		check.eq(t.word(a, 56), 1); check.eq(t.word(b, 56), 1); check.eq(t.word(t.run.boss.handle, 56), 1)
		check.eq(t.view(b).fight.last_hitter, n); check.eq(t.view(a).fight.last_hitter, 1)
		check.eq(t.view(a).fight.sheet_addr, t.run.fight.sheet_addr)
		for _, h in ipairs({ a, b }) do local p = t.view(h).boss.sheet_addr; check.eq(BdxVM.peek(t.view(h).vm, p), full - 70, "each script reads the same") end
	end
end)

check.run("a hit on one that has left counts nothing", function()
	local t = F.fight()
	local a = t.add(20)
	t.step(2)
	local full = t.hp()
	check.eq(BossRun.hit_boss(t.run, 1, 1, 20, 3, { h = t.add(30) }), false, "nor one whose script has not begun"); check.eq(t.hp(), full)
	BossKin.leave(t.K, a)
	check.eq(BossRun.hit_boss(t.run, 1, 30, 20, 3, { h = a }), false); check.eq(t.hp(), full)
	t.step(2)
	check.eq(BossRun.hit_boss(t.run, 1, 30, 20, 3, { h = a }), false); check.eq(t.hp(), full)
end)

check.run("the main body leaves and the fight goes on with another; the last one leaves: he is gone", function()
	local t = F.fight()
	local main, vm = t.run.boss.handle, t.run.vm
	local a, b = t.add(20), t.add(30)
	t.step(2)
	BossRun.hit_boss(t.run, 1, 100, 0, 3)
	BossKin.leave(t.K, main)
	t.step(1)
	check.eq(BossRun.state(t.run), "on"); check.eq(t.run.boss.handle, a, "the oldest of the rest"); check.eq(t.run.vm ~= vm, true); check.eq(t.run.fight.boss, t.run.boss)
	check.eq(t.hp(), 900); check.eq(#BossKin.list(t.K), 2); check.eq(BossKin.obj(t.K, main), nil)
	check.eq(BossRun.hit_boss(t.run, 1, 50, 0, 3), true); check.eq(t.hp(), 850)
	local w = t.word(a, 16); t.step(5); check.eq(t.word(a, 16), w + 5, "once a frame"); check.eq(t.word(b, 16), w + 5)
	local c = t.add(0)
	BossKin.leave(t.K, a); BossKin.leave(t.K, b); t.step(1)
	check.eq(t.run.boss.handle, c); check.eq(t.hp(), 850); check.eq(BossRun.state(t.run), "on")
	BossKin.leave(t.K, c); t.step(1); check.eq(BossRun.state(t.run), "left")
end)

check.run("what is no body of his own (Saix's claymore) never takes his place; its HP are its own", function()
	local t = F.fight()
	local g = t.add(1, F.GEAR)
	t.step(2)
	check.eq(BossKin.list(t.K)[1].full, true); check.eq(BossKin.list(t.K)[2].full, false); check.eq(BossKin.list(t.K)[2].name, "gear")
	check.eq(t.view(g).fight.sheet_addr ~= t.run.fight.sheet_addr, true)
	check.eq(t.word(g, 8), t.word(t.run.boss.handle, 8), "the block of an id is one memory")
	BdxVM.poke(t.view(g).vm, t.word(g, 8) + 4, 77); check.eq(BdxVM.peek(t.run.vm, t.word(g, 8) + 4), 77)
	check.eq(BossRun.hit_boss(t.run, 1, 5000, 0, 3, { h = g }), true)
	check.eq(BossRun.state(t.run), "on"); check.eq(t.hp(), 1000); check.eq(t.run.dead, nil); check.eq(t.view(g).dead, true)
	check.eq(BossRun.hit_boss(t.run, 1, 10, 0, 3), true); t.step(1); check.eq(t.hp(), 990)
	BossKin.leave(t.K, t.run.boss.handle); t.step(1)
	check.eq(BossRun.state(t.run), "left")
	t = F.fight(); t.add(1, F.GEAR); t.add(1, F.GEAR); check.eq(BossKin.appear(t.K, F.GEAR), nil, "two at most, beside him")
end)

check.run("a call to all (EXE): in the next frame each body's own answer runs, the caller's too, with who has called", function()
	local t = F.fight()
	local main = t.run.boss.handle
	local a = t.add(20)
	t.step(2)
	BdxVM.poke(t.run.vm, REC, 0x700000 + 0x6F68)
	local b = t.add(30)
	t.call(main, 1, 90, main, REC, 0)
	check.eq(t.word(a, 36), 0, "not at once")
	t.step(1)
	check.eq(t.word(main, 36), 1); check.eq(t.word(a, 36), 1); check.eq(t.word(b, 36), 0, "its script had not begun")
	check.eq(t.word(a, 32), main); check.eq(t.word(main, 32), main); check.eq(t.call(a, 1, 130, t.word(a, 24), t.word(a, 28)) ~= 0, true, "another"); check.eq(t.call(main, 1, 130, t.word(main, 24), t.word(main, 28)), 0, "itself")
	check.eq(t.view(a).boss.act, nil, "the act itself is not started"); t.step(2); check.eq(t.word(a, 36), 1, "once")
	for _, e in ipairs(t.evs) do check.eq(e[1] ~= "shout", true) end
end)

check.run("each body picks whom it goes for by itself, 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at = {}
		for i = 1, n do at[i] = { 300 * i, 0 } end
		local t = F.fight({ at = at })
		local a = t.add(20)
		t.step(1)
		BossKin.obj(t.K, a).pos.x = 300 * n
		BossFight.repick(t.view(a).fight); BossFight.repick(t.run.fight)
		check.eq(BossFight.id_of(t.run.fight, t.call(a, 1, 3)), n); check.eq(BossFight.id_of(t.run.fight, t.call(t.run.boss.handle, 1, 3)), 1)
	end
end)

check.run("attacks: a window of the second body's motion hits, its own script hears of it; it closes when that body leaves", function()
	local t = F.fight({ at = { { 1000, 0 } } })
	local main, a = t.run.boss.handle, t.add(20)
	t.step(1)
	local o = BossKin.obj(t.K, a)
	o.pos.x = 1000
	BossObj.motion_start(o, 3, 0, 0); BossObj.motion_start(t.run.boss, 3, 0, 0)
	BossRun.frame(t.run)
	local hs = BossRun.hits(t.run)
	check.eq(#hs, 1); check.eq(hs[1].r.owner, a); check.eq(hs[1].row, 100)
	BossRun.report_hit(t.run, hs[1].r, 1, hs[1])
	check.eq(t.word(a, 64), hs[1].r.handle); check.eq(t.word(main, 64), 0)
	check.eq(#BossFight.attacks_live(t.run.fight), 2)
	BossKin.leave(t.K, a); BossRun.end_frame(t.run); BossRun.frame(t.run)
	local live = BossFight.attacks_live(t.run.fight)
	check.eq(#live, 1); check.eq(live[1].owner, main)
end)

check.run("a command is pressed on the body that offers it", function()
	local t = F.fight({ at = { { 100, 0 }, { 2000, 0 } } })
	local main, a = t.run.boss.handle, t.add(20)
	t.step(1); BossKin.obj(t.K, a).pos.x = 2100; BossFight.repick(t.view(a).fight)
	t.call(a, 1, 3); t.call(main, 1, 3); t.step(2) -- (their scripts ask who the player is)
	check.eq((BossCmd.view(t.run.fight, 1)), 682); check.eq((BossCmd.view(t.run.fight, 2)), 682)
	check.eq((BossRun.press(t.run, 2, 682)), true)
	check.eq(t.word(a, 44), 682); check.eq(t.word(a, 48), BossFight.handle(t.run.fight, 2)); check.eq(t.word(main, 44), 0)
	check.eq((BossRun.press(t.run, 1, 682)), true); check.eq(t.word(main, 44), 682)
	t.step(1); BossKin.leave(t.K, a)
	check.eq((BossRun.press(t.run, 2, 682)), false, "it is gone")
end)

check.run("a command its script puts into the menu (command_override), in KH2's own rows, and one on a ball it has thrown: each pressed on the body it is of", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at = {}
		for i = 1, n do at[i] = { 1000 + 10 * i, 0 } end
		local t = F.fight({ at = at })
		local main, a, b = t.run.boss.handle, t.add(20), t.add(30)
		t.step(1)
		local h1 = BossFight.handle(t.run.fight, 1)
		BdxVM.poke(t.view(a).vm, REC + 4, a)
		BossFight.repick(t.view(a).fight); t.call(a, 1, 3)
		local id
		for i = 1, n do if t.call(a, 1, 3) == BossFight.handle(t.run.fight, i) then id = i end end
		t.call(a, 1, 165, 0, 647, REC, 9); t.call(a, 1, 165, 1, 658, REC, 1)
		local cmd, left = BossCmd.attack(t.run.fight, id)
		check.eq(cmd, 647); check.eq(left, 9); check.eq((BossCmd.view(t.run.fight, id)), 658, "KH2's 1 = the reaction row")
		check.eq((BossRun.press(t.run, id, 647, BossCmd.ATTACK)), true)
		check.eq(t.word(a, 44), 647); check.eq(t.word(a, 48), BossFight.handle(t.run.fight, id)); check.eq(t.word(main, 44), 0); check.eq(t.word(b, 44), 0)
		-- a ball of a's near fighter 1, whom all three go for
		for _, h in ipairs({ main, a, b }) do t.view(h).fight.pick, t.view(h).fight.pick_now = nil, nil end
		t.at[1] = { 0, 500 }
		for i = 2, n do BossRun.out(t.run, i, "dead") end
		for _, h in ipairs({ main, a, b }) do BossFight.repick(t.view(h).fight); t.call(h, 1, 3) end
		local r = { handle = 77, atkp_row = 100, sub = 0, owner = 0, pax = 0, flags = 0x100, body = a, shape = { pos = { 0, 0, 500 }, r = 10 }, shapes = {}, rc = { cmd = 492, r = 150, h = 0 } }
		t.run.fight.attacks[77] = r
		t.step(1)
		check.eq((BossCmd.view(t.run.fight, 1)), 492, n .. " fighters")
		check.eq((BossRun.press(t.run, 1, 492)), true)
		check.eq(t.word(a, 44), 492); check.eq(t.word(a, 48), h1); check.eq(t.word(main, 44), 0); check.eq(t.word(b, 44), 0)
	end
end)

check.run("the sign of a command stands on the body that offers it, at its lock-on part, or on the ball that carries it (EXE); on him who leads the client knows; 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at = { { 2000, 0 } }
		for i = 2, n do at[i] = { 100, 10 * i } end
		local t = F.fight({ at = at, edit = function(d) d.target_height = 120 end })
		local main, a = t.run.boss.handle, t.add(20)
		t.step(1); local o = BossKin.obj(t.K, a); o.pos.x = 2100
		BossFight.repick(t.view(a).fight); t.call(a, 1, 3); t.call(main, 1, 3); t.step(2)
		check.eq((BossCmd.view(t.run.fight, 1)), 682)
		local x, y, z, whose = BossRun.sign_at(t.run, 1)
		check.near(x or 0, o.pos.x, 1e-6); check.near(y or 0, -120, 1e-6); check.near(z or 1, o.pos.z, 1e-6)
		o.pos.x = 2150; check.near((BossRun.sign_at(t.run, 1)), 2150, 1e-6, "with her, frame by frame")
		if n > 1 then check.eq((BossCmd.view(t.run.fight, 2)), 682); check.eq((BossRun.sign_at(t.run, 2)), nil, "the one that leads") end
		for i = 3, n do check.eq((BossRun.sign_at(t.run, i)), nil, "nothing offered") end
		o.pos.x = -3000
		local r = { handle = 77, atkp_row = 100, sub = 0, owner = 0, pax = 0, flags = 0x100, body = a, shape = { pos = { 2000, -50, 20 }, r = 10 }, shapes = {}, rc = { cmd = 492, r = 150, h = 0, off = { 0, 40, 0 } } }
		t.run.fight.attacks[77] = r; t.step(1)
		check.eq((BossCmd.view(t.run.fight, 1)), 492)
		local bx, by, bz, ball = BossRun.sign_at(t.run, 1)
		check.eq(bx, 2000); check.eq(by, -50, "its own place, not where the command is reached"); check.eq(bz, 20); check.eq(ball ~= whose, true)
		r.shape.pos[1] = 1990; check.eq((BossRun.sign_at(t.run, 1)), 1990)
		t.run.fight.attacks[77] = nil; check.eq((BossRun.sign_at(t.run, 1)), 1990, "over: it goes where it was, not over to him")
		t.step(3); o.pos.x = 2100; t.step(1); check.eq((BossRun.sign_at(t.run, 1)), 2100)
		BossKin.leave(t.K, a); check.eq((BossRun.sign_at(t.run, 1)), 2100, "so with one that leaves"); t.step(2); check.eq((BossCmd.view(t.run.fight, 1)), 0)
	end
end)

check.run("a row on a bone of one with motions of its own: its place by that file's own track", function()
	local t = F.fight({ at = { { 0, 0 } }, edit = function(def)
		local g = def.kin[F.GEAR]
		g.reactions = { { group = 0, cmd = 658, shape = 3, bone = 5, x = 0, y = 0, z = 0, ph = 0, r = 60, h = 0 } }
		g.motions[0].rc = { [1] = { [0] = 0, 0, 300 } } -- (0-based, as the build writes it)
	end })
	local g = t.add(0, F.GEAR)
	t.step(1)
	local o = BossKin.obj(t.K, g)
	BossObj.motion_start(o, 0, 0, 0); BossObj.set_yaw(o, 0); o.pos.x, o.pos.z = 700, 0
	local x, _, z = BossRun.prompt_at(t.view(g), t.view(g).reactions[1])
	check.near(x or 0, 700, 1e-3); check.near(z or 0, 300, 1e-3)
end)

check.run("a capture by the second body, and by one with motions of its own; it leaves: he is free at once", function()
	local t = F.fight()
	local a, g = t.add(20), t.add(0, F.GEAR)
	t.step(1)
	local p = BossFight.handle(t.run.fight, 1)
	check.eq(t.call(a, 1, 29, p, p, 252, 0), 0, "a fighter holds nobody")
	check.eq(t.call(a, 1, 29, a, p, 252, 0), 1); t.step(1)
	local held = BossRun.holds(t.run)[1]
	check.eq(held.slot, 252); check.eq(held.of, a); check.eq(BossRun.holding(t.run), 1)
	check.eq(t.call(g, 1, 29, g, p, 252, 0), 0, "not a motion of its file"); check.eq(t.call(g, 1, 29, g, p, 253, 0), 3 - 1)
	t.step(1); check.eq(BossRun.holds(t.run)[1].slot, 253); check.eq(BossRun.holds(t.run)[1].of, g)
	BossKin.leave(t.K, g)
	check.eq(BossRun.holds(t.run)[1], nil); check.eq(BossRun.holding(t.run), nil); t.step(2)
	check.eq(t.call(a, 1, 29, a, p, 252, 0) > 0, true, "and again by another"); check.eq(BossRun.holds(t.run)[1].slot, 252)
end)

check.run("held by one of several bodies he carries nothing: his hold goes and ends as with every other boss (a weapon with a sheet of its own is what one carries)", function()
	local track = { x = {}, y = {}, z = {}, yaw = {} }
	for i = 0, 30 do track.x[i], track.y[i], track.z[i], track.yaw[i] = 0, 4 * i, 3 * i, 0 end -- (it lifts him)
	local t = F.fight({ edit = function(d) d.captures[252].root = track; d.kin[F.GEAR].captures[252] = d.captures[252] end })
	local a, g = t.add(20), t.add(0, F.GEAR)
	t.step(1)
	local h = BossFight.handle(t.run.fight, 1)
	check.eq(t.call(a, 1, 29, a, h, 252, 0) > 0, true); t.step(10)
	local p = t.run.proxies[h]
	local x, y, z = p.pos.x, p.pos.y, p.pos.z
	check.eq(p.carries or false, false); check.eq(t.call(a, 1, 29, a, h, 252, 0) > 0, true)
	check.near(p.pos.x, x, 1e-6); check.near(p.pos.y, y, 1e-6); check.near(p.pos.z, z, 1e-6); check.eq(p.aloft or false, false)
	check.eq(t.call(g, 1, 29, g, h, 252, 0) > 0, true); check.eq(p.carries, true, "the weapon")
	check.eq(t.call(a, 1, 29, a, h, 252, 0) > 0, true); check.eq(p.carries or false, false, "and no longer in her hold")
end)

check.run("whoever is held goes down: nothing of it stays, the fight goes on", function()
	local t = F.fight({ at = { { 300, 0 }, { 0, 300 } } })
	local a = t.add(20)
	t.step(1)
	t.call(a, 1, 29, a, BossFight.handle(t.run.fight, 1), 252, 0); t.step(1)
	BossRun.out(t.run, 1, "dead"); t.at[1] = nil
	t.step(3); check.eq(BossRun.state(t.run), "on"); check.eq(BossRun.holding(t.run), nil); check.eq(next(BossRun.holds(t.run)), nil)
	check.eq(BossFight.id_of(t.run.fight, t.call(a, 1, 3)), 2)
end)

check.run("what it has started goes on when it has left (EXE ends its own thread and act alone), and is no more when that is over", function()
	local t = F.fight()
	local a = t.add(20)
	t.step(1)
	local v = t.view(a)
	BdxVM.spawn(v.vm, F.L.late, {}, "late")
	local w = t.word(a, 16)
	BossKin.leave(t.K, a)
	check.eq(BossKin.obj(t.K, a), nil); t.step(1); check.eq(#t.K.ghosts, 1)
	t.step(6)
	check.eq(BdxVM.peek(v.vm, F.W + 68), 1); check.eq(BdxVM.peek(v.vm, F.W + 16), w, "its main thread not"); check.eq(#t.K.ghosts, 0)
	a = t.add(20); t.step(1); BdxVM.spawn(t.view(a).vm, F.L.ever, {}, "ever"); BossKin.leave(t.K, a); t.step(BossKin.GHOST + 2); check.eq(#t.K.ghosts, 0, "never for good")
end)

check.run("their events come beside his, each with whose it is", function()
	local t = F.fight()
	local a = t.add(20)
	t.step(1)
	t.call(a, 1, 21, a, 2, 0, 0); t.call(t.run.boss.handle, 1, 21, t.run.boss.handle, 2, 0, 0)
	local x = t.call(t.run.boss.handle, 1, 87, a, 2, 0, 0)
	t.step(1)
	check.eq(#t.evs, 1); check.eq(t.evs[1][1], "fx")
	check.eq(#t.K.evs, 1); check.eq(t.K.evs[1].h, a); check.eq(#t.K.evs[1].evs, 2); check.eq(t.K.evs[1].evs[1].handle ~= t.evs[1].handle, true)
	check.eq(t.call(t.run.boss.handle, 0, 50, x), 1, "his script asks about an effect of another's")
	BossKin.leave(t.K, a); t.step(1); check.eq(t.K.evs[1].h, a, "its last ones still come"); t.step(1); check.eq(#t.K.evs, 0)
end)

check.run("the fight ends: the struck body dies, everything else is gone", function()
	local t = F.fight()
	local a, b, g = t.add(20), t.add(30), t.add(1, F.GEAR)
	t.step(2)
	t.call(b, 1, 29, b, BossFight.handle(t.run.fight, 1), 252, 0)
	check.eq(BossRun.hit_boss(t.run, 1, 5000, 0, 3, { h = a, kills = true }), true)
	check.eq(BossRun.state(t.run), "won"); check.eq(t.run.dead, true); check.eq(t.run.fight.finisher, 1); check.eq(t.run.boss.handle, a, "he who is seen dying"); check.eq(t.run.boss.act, "dead")
	local l = BossKin.list(t.K)
	check.eq(#l, 1); check.eq(l[1].h, a); check.eq(#t.K.ghosts, 0); check.eq(BossKin.obj(t.K, g), nil); check.eq(#BossFight.attacks_live(t.run.fight), 0)
	check.eq(BossRun.hit_boss(t.run, 1, 10, 0, 3, { h = b }), false); t.step(2); check.eq(#BossRun.hits(t.run), 0)
end)

check.run("the last events of those that vanish with the last blow still come: the ends of their endless effects, also of the one that led", function()
	local t = F.fight()
	local main, a, b = t.run.boss.handle, t.add(20), t.add(30)
	t.step(2)
	t.call(a, 1, 21, a, 2, 0, 0); t.call(main, 1, 21, main, 2, 0, 0); t.step(1)
	check.eq(#BossKin.take(t.K), 1); check.eq(#BossKin.take(t.K), 0, "each once")
	t.call(b, 1, 21, b, 2, 0, 0) -- (begun since the last frame, not told yet)
	local gone = t.add(40); t.step(1); t.call(gone, 1, 21, gone, 2, 0, 0); BdxVM.spawn(t.view(gone).vm, F.L.ever, {}, "ever"); BossKin.leave(t.K, gone); t.step(1); BossKin.take(t.K)
	check.eq(BossRun.hit_boss(t.run, 1, 5000, 0, 3, { h = b, kills = true }), true)
	local ends = {}
	for _, e in ipairs(BossKin.take(t.K)) do for _, ev in ipairs(e.evs) do if ev[1] == "fx_loop_end_kill" then ends[e.h] = (ends[e.h] or 0) + 1 end end end
	check.eq(ends[main], 1, "who led"); check.eq(ends[a], 1); check.eq(ends[gone], 1, "one that had left before"); check.eq(ends[b], nil, "he dies: his own go on")
	t.step(3); check.eq(#BossKin.take(t.K), 0)
end)

check.run("two bodies hold a fighter each: each one's player stays whom it holds, its commands and cameras are his (2, 4 and 8 fighters)", function()
	for _, n in ipairs({ 2, 4, 8 }) do
		local at = { { 100, 0 }, { 2000, 0 } }
		for i = 3, n do at[i] = { 1000 + 10 * i, 900 } end
		local t = F.fight({ at = at })
		local main, a, f = t.run.boss.handle, t.add(20), t.run.fight
		t.step(1); BossKin.obj(t.K, a).pos.x = 2100
		BossFight.repick(t.view(a).fight); t.call(a, 1, 3); t.call(main, 1, 3); t.step(2)
		local h1, h2 = BossFight.handle(f, 1), BossFight.handle(f, 2)
		local function who(h, id) return BossFight.id_of(f, t.call(h, 1, id, 0)) end
		check.eq((BossRun.press(t.run, 1, 682)), true); t.call(main, 1, 29, main, h1, 252, 0); t.step(1)
		check.eq((BossRun.press(t.run, 2, 682)), true); t.call(a, 1, 29, a, h2, 252, 0); t.step(1)
		check.eq(BossRun.holds(t.run)[1].of, main); check.eq(BossRun.holds(t.run)[2].of, a)
		BossKin.obj(t.K, main).pos.x, BossKin.obj(t.K, a).pos.x = 1900, 200 -- each is nearer to the other's
		BossFight.repick(t.view(main).fight); BossFight.repick(t.view(a).fight)
		check.eq(who(main, 3), 1, "sysobj_player"); check.eq(who(a, 3), 2); check.eq(who(main, 93), 1, "sysobj_party"); check.eq(who(a, 93), 2)
		check.eq(BossRun.held(t.view(main)), 1); check.eq(BossRun.held(t.view(a)), 2); check.eq(BossRun.holding(t.run), 2, "of the whole fight: the last one")
		BossRun.cmd_top(t.view(main), { 104, 104, 672, 104 }); check.eq(select(4, BossCmd.view(f, 1)), 672); check.eq(select(4, BossCmd.view(f, 2)), 0)
		-- the twin takes the other's: each has one place for a hold, and he is the twin's now
		t.call(a, 1, 29, a, h1, 252, 0); t.step(1)
		check.eq(BossRun.held(t.view(main)), nil); check.eq(BossRun.held(t.view(a)), 1); check.eq(t.view(main).fight.used, nil)
		BossRun.let_go(t.run, 1); check.eq(BossRun.held(t.view(a)), nil)
	end
end)

check.run("all fighters are out: no body begins anything more", function()
	local t = F.fight()
	local a = t.add(20)
	t.step(1)
	BossRun.out(t.run, 1, "dead"); BossRun.leave(t.run, 1, 300, 0, 0)
	local w = t.word(a, 16)
	t.step(5)
	check.eq(BossRun.state(t.run), "lost"); check.eq(BossKin.obj(t.K, a).closed, true); check.eq(t.word(a, 16) <= w + 1, true); check.eq(t.run.boss.closed, true)
end)

check.run("a call with a spread is answered within so many frames, once; a landing out of a dive (motion range 30) puts her into motion 5, then 0, as every class of KH2 does (EXE)", function()
	local t = F.fight()
	local a = t.add(20)
	t.step(2)
	BdxVM.poke(t.view(a).vm, REC, 0x700000 + 0x6F68)
	t.call(a, 1, 90, a, REC, BdxVM.f2b(10)); t.step(11)
	check.eq(t.word(a, 36), 1); check.eq(t.word(t.run.boss.handle, 36), 1); check.eq(t.word(t.run.boss.handle, 32), a)
	local o = BossKin.obj(t.K, a)
	o.motions[5] = { len = 20, loop_top = -1 }; o.motions[205] = { len = 10, loop_top = 0, rg = { { 30, 0, -1, {} } }, ft = {} }
	o.pos.y = -200; BossObj.motion_start(o, 205, 0, 0)
	local n = 0
	repeat n = n + 1; o.movement = { x = 0, y = 1, z = 0, speed = 60 }; t.step(1) until not BossObj.is_air(o) or n > 30
	check.eq(n > 1 and n < 10, true, "frames " .. n); check.eq(o.pos.y, 0)
end)

check.run("a boss without def.kin: nothing of it", function()
	local t = F.fight({ edit = function(d) d.kin = nil end })
	check.eq(t.K, nil); check.eq(getmetatable(t.run), nil); check.eq(getmetatable(t.run.fight), nil)
	t.step(3); check.eq(t.hp(), 1000, "btlobj_dup_sheet: the sheet of that row")
	local h = t.run.boss.handle
	local function ask(id, ...) return (BdxCall.get(1, id).fn(t.run.vm, { ... }, t.run.ctx, {}) or {})[1] end
	check.eq(ask(0, F.ID), 0); check.eq(ask(222, h), F.ID); check.eq(ask(323, F.ID), 1); check.eq(ask(323, 5), 0)
	t.run.boss.unit_args[1] = 20
	ask(292, REC, 1, 20); check.eq(BdxVM.peek(t.run.vm, REC + 4), h); ask(114, REC, 5); check.eq(BdxVM.peek(t.run.vm, REC + 4), 0)
	local hp = t.hp(); BossRun.hit_boss(t.run, 1, 10, 0, 3)
	BdxCall.get(2, 95).fn(t.run.vm, { h, 1 }, t.run.ctx, {}); check.eq(t.hp(), hp - 10, "asked again: the same sheet, not a new one")
end)

-- Larxene's own script with all her bodies (KH2SORA_LARXENE_GEN = a build's gen/boss_larxene.lua, never in git)
local path = os.getenv("KH2SORA_LARXENE_GEN")
if not path or not BdxCall.get(1, 218) then print("SKIP her own script: KH2SORA_LARXENE_GEN not set, or no obj_set_unit_arg yet")
else
	check.run("REAL her own script: twins, helpers and five at once, one HP", function()
		local BossGen, Ring = require("kh2sora.core.bossgen"), require("kh2sora.core.ring")
		local most = 0
		for _, n in ipairs({ 1, 4, 8 }) do
			local def = BossGen.def("larxene", dofile(path))
			def.entry, def.part, def.kin, def.aim_up = 2402, 4013, def.kin or { [2402] = { name = "larxene", sheet = "shared" } }, def.aim_up or 70 -- DATA 00objentry.bin, P_EX100.mdlx row 3
			local ids, peak, roles = {}, 0, {}
			for i = 1, n do ids[i] = i end
			local run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", fighters = ids, rng = n, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 835 / 2.54 }), log = function() end,
				pos = function(id) return 300 * math.sin(id), 0, 300 * math.cos(id) end })
			for f = 1, 15000 do
				if f % 400 == 0 then
					local l = BossKin.list(run.kin)
					local hp, e = BdxVM.peek(run.vm, run.fight.sheet_addr), l[f / 400 % #l + 1]
					if hp > 20 and BossRun.hit_boss(run, f / 400 % n + 1, 10, 10, 3, { h = e.h }) then
						for _, V in ipairs(run.kin.bodies) do if V.begun then check.eq(BdxVM.peek(V.vm, V.boss.sheet_addr), hp - 10) end end
					end
				end
				BossRun.begin_tick(run); BossRun.frame(run)
				for _, h in ipairs(BossRun.hits(run)) do BossRun.report_hit(run, h.r, h.id, h) end
				BossRun.end_frame(run)
				local l = BossKin.list(run.kin)
				peak = math.max(peak, #l)
				for _, e in ipairs(l) do roles[e.o.unit_args[1] or 0] = true end
			end
			check.eq(BossRun.state(run), "on"); check.eq(peak >= 3, true, "bodies " .. peak); most = math.max(most, peak)
			for _, r in ipairs({ 0, 20, 30 }) do check.eq(roles[r], true, "role " .. r) end
			check.eq(#run.kin.ghosts <= 6, true)
		end
		check.eq(most == 5 or most == 6, true, "bodies " .. most)
	end)
end
