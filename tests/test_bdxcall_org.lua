-- The small engine calls of Data Saix, Xaldin, Xigbar and Larxene (core/bdxcall/org.lua and what obj.lua, world.lua, battle.lua have more for them).
-- Made-up scripts and numbers (tests/lib/seph_fix.lua), no KH2 data.
local check = require("lib.check")
local F = require("lib.seph_fix")
local Org = require("kh2sora.core.bdxcall.org")
local Battle = require("kh2sora.core.bdxcall.battle")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
local BossRun, BossFight, BossObj = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj")
local W, f2b, b2f = F.W, BdxVM.f2b, BdxVM.b2f
local V, V2, REC, OUT = W + 300, W + 316, W + 400, W + 332
local function circle(n) local at = {}; for i = 1, n do at[i] = { 300 * math.cos(i), 300 * math.sin(i) } end return at end
local function last(t) return t.boss.events[#t.boss.events] end
local function none(t, kind) for _, e in ipairs(t.boss.events) do if e[1] == kind then return false end end return true end

check.run("each of the calls is there, with where it comes from; the ones of the later tasks are not", function()
	for _, c in ipairs({ { 0, 8 }, { 0, 26 }, { 0, 49 }, { 0, 67 }, { 1, 1 }, { 1, 42 }, { 1, 43 }, { 1, 52 }, { 1, 73 }, { 1, 122 }, { 1, 135 }, { 1, 137 }, { 1, 193 }, { 1, 217 }, { 1, 218 },
		{ 1, 272 }, { 1, 319 }, { 1, 348 }, { 2, 91 }, { 2, 92 }, { 4, 8 }, { 4, 9 }, { 4, 12 }, { 6, 0 }, { 6, 69 }, { 10, 22 }, { 10, 56 },
		{ 1, 114 }, { 1, 222 }, { 1, 292 }, { 1, 323 }, { 2, 95 } }) do -- (the last five: several bodies, tests/test_bosskin.lua)
		local r = BdxCall.get(c[1], c[2])
		check.eq(r ~= nil, true, c[1] .. "," .. c[2])
		check.eq(r.tag:find(check.EXE) ~= nil, true, c[1] .. "," .. c[2] .. " " .. r.tag)
	end
	for _, c in ipairs({ { 1, 32 }, { 1, 33 }, { 1, 48 }, { 1, 145 }, { 1, 170 }, { 4, 0 }, { 4, 1 } }) do check.eq((BdxCall.get(c[1], c[2]) or {}).tag, "GUESS", c[1] .. "," .. c[2]) end
	for _, c in ipairs({ { 1, 36 }, { 1, 37 }, { 2, 51 }, { 1, 281 } }) do check.eq(BdxCall.get(c[1], c[2]), nil, c[1] .. "," .. c[2]) end
end)

------------------------------------------------------------------ the gauge
local function gauge(o) return F.run({}, { at = circle(o and o.n or 1), edit = function(d) d.tables.gauge = o and o.g or { max = 100, value = 100 } end }) end
local function ratio(t) return b2f(F.call(t, 4, 12, { 0 })) end

check.run("the gauge: set, clamped at 0 and at its most, the ratio 0 to 1; an event when it changes and only then", function()
	local t = gauge()
	check.eq(ratio(t), 1, "as the mission starts it")
	F.call(t, 4, 8, { f2b(30), 0 })
	check.eq(t.fight.gauge.value, 30); check.eq(t.fight.gauge.max, 100); check.near(ratio(t), 0.3, 1e-6)
	local e = last(t); check.eq(e[1], "gauge"); check.eq(e[2], 30); check.eq(e[3], 100)
	local n = #t.boss.events
	F.call(t, 4, 8, { f2b(30), 0 }); check.eq(#t.boss.events, n, "the same value: no event")
	F.call(t, 4, 8, { f2b(-7), 0 }); check.eq(t.fight.gauge.value, 0); check.eq(ratio(t), 0); check.eq(last(t)[2], 0)
	F.call(t, 4, 8, { f2b(250), 0 }); check.eq(t.fight.gauge.value, 100); check.eq(ratio(t), 1)
	F.call(t, 4, 8, { f2b(0 / 0), 0 }); check.eq(t.fight.gauge.value, 0, "not a number: 0")
end)

check.run("what is added counts half from -5 up while a step is one frame of 60; what costs more counts whole", function()
	local t = gauge()
	F.call(t, 4, 8, { f2b(50), 0 })
	F.call(t, 4, 9, { f2b(4), 0 }); check.near(t.fight.gauge.value, 52, 1e-5)
	F.call(t, 4, 9, { f2b(-5), 0 }); check.near(t.fight.gauge.value, 49.5, 1e-5, "-5 itself still half")
	F.call(t, 4, 9, { f2b(-5.5), 0 }); check.near(t.fight.gauge.value, 44, 1e-5)
	F.call(t, 4, 9, { f2b(-300), 0 }); check.eq(t.fight.gauge.value, 0)
	F.call(t, 4, 9, { f2b(900), 0 }); check.eq(t.fight.gauge.value, 100)
	t.fight.frametime = 2
	F.call(t, 4, 9, { f2b(-4), 0 }); check.near(t.fight.gauge.value, 96, 1e-5, "steps of 2 (30 a second): whole")
	t = gauge({ g = { max = 80, value = 0, halve = false } })
	F.call(t, 4, 9, { f2b(8), 0 }); check.near(t.fight.gauge.value, 8, 1e-5, "a mission without that rule"); check.near(ratio(t), 0.1, 1e-6)
end)

check.run("a fight without a gauge, or another number than 0: nothing, and 0; as fast for 1, 4 and 8 fighters", function()
	local t = F.run({}, {})
	F.call(t, 4, 8, { f2b(30), 0 }); F.call(t, 4, 9, { f2b(30), 0 })
	check.eq(t.fight.gauge, nil); check.eq(ratio(t), 0); check.eq(none(t, "gauge"), true)
	t = gauge()
	F.call(t, 4, 8, { f2b(30), 1 }); check.eq(ratio(t), 1); check.eq(b2f(F.call(t, 4, 12, { 1 })), 0)
	for _, n in ipairs({ 1, 4, 8 }) do
		t = gauge({ n = n }); F.call(t, 4, 8, { 0, 0 })
		for _ = 1, 10 do F.call(t, 4, 9, { f2b(1), 0 }) end
		check.near(t.fight.gauge.value, 5, 1e-5)
	end
	local a, c = { max = 100, value = 100 }, nil
	t = gauge({ g = a }); F.call(t, 4, 8, { 0, 0 }); c = gauge({ g = a })
	check.eq(ratio(c), 1, "each fight has its own")
end)

------------------------------------------------------------------ the object
check.run("a unit argument written is the one read; the words stay as they are", function()
	local t = F.run({}, {})
	F.rec(t, REC, t.boss.handle)
	F.call(t, 1, 218, { REC, 1, 20 }); check.eq(F.call(t, 1, 39, { REC, 1 }), 20)
	F.call(t, 1, 218, { REC, 1, 30 }); check.eq(F.call(t, 1, 39, { REC, 1 }), 30); check.eq(F.call(t, 1, 39, { REC, 2 }), 0, "the others alone")
	F.rec(t, REC, 0); F.call(t, 1, 218, { REC, 1, 30 })
end)

check.run("obj_set_rot turns him; a place given at once is his place and no way in between", function()
	local t = F.run({}, { at = circle(2) })
	F.rec(t, REC, t.boss.handle)
	F.call(t, 1, 1, { REC, f2b(1.25) }); check.near(t.boss.dir, 1.25, 1e-6); check.near(t.boss.wish_dir, 1.25, 1e-6)
	F.call(t, 1, 217, { REC, F.vec(t, V, 10, -20, 0 / 0) })
	check.eq(t.boss.pos.x, 10); check.eq(t.boss.pos.y, -20); check.eq(t.boss.pos.z, 0); check.eq(t.boss.warped, true)
	local h = t.h(2); F.rec(t, REC, h)
	F.call(t, 1, 217, { REC, F.vec(t, V, 1, 2, 3) })
	local p = t.run.world.obj(h); check.eq(p.pos.x, 1); check.eq(p.pos.z, 3); check.eq(p.pinned, true, "a fighter keeps it to the frame's end")
end)

check.run("a collision group switched on by the script counts over the motion's; reset gives it back", function()
	local t = F.run({}, {})
	F.rec(t, REC, t.boss.handle)
	check.eq(BossObj.group_on(t.boss, 5), false)
	F.call(t, 1, 52, { REC, 5 }); check.eq(BossObj.group_on(t.boss, 5), true)
	F.call(t, 1, 54, { REC, 5 }); check.eq(BossObj.group_on(t.boss, 5), false)
end)

check.run("obj_hover: off along v at v.w, steered by k, and it is no flight", function()
	local t = F.run({}, { at = circle(4) })
	local h = t.h(3); F.rec(t, REC, h)
	F.call(t, 1, 58, { REC, F.vec(t, V, 0, 0, 0, 0), 0 })
	F.call(t, 1, 73, { REC, F.vec(t, V, 0, 0, 0, 1), f2b(0.7) })
	local p = t.run.world.obj(h)
	check.near(p.hover.k, 0.7, 1e-6); check.eq(p.flying, nil); check.eq(p.vel[1], 0); check.eq(p.vel[2], 0)
	check.eq(F.call(t, 1, 60, { REC }), 0, "action 6 has neither the air bit nor the fly bit")
	F.call(t, 1, 73, { REC, F.vec(t, V, 3, 0, 4, 10), f2b(0.5) })
	check.near(p.vel[1], 6, 1e-5); check.near(p.vel[2], 8, 1e-5)
	F.call(t, 1, 74, { REC }); check.eq(p.hover, nil, "any other action ends it")
end)

check.run("sysobj_is_sora: every fighter; obj_is_dead: one who is out, for 1, 4 and 8, also the last one", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = F.run({}, { at = circle(n) })
		for id = 1, n do
			F.rec(t, REC, t.h(id))
			check.eq(F.call(t, 1, 319, { t.h(id) }), 1); check.eq(F.call(t, 1, 272, { REC }), 0)
		end
		BossRun.out(t.run, n, "dead"); F.rec(t, REC, t.h(n))
		check.eq(F.call(t, 1, 272, { REC }), 1)
		if n > 1 then F.rec(t, REC, t.h(1)); check.eq(F.call(t, 1, 272, { REC }), 0) end
		check.eq(F.call(t, 1, 319, { t.boss.handle }), 0); check.eq(F.call(t, 1, 319, { 0 }), 0)
		F.rec(t, REC, t.boss.handle); check.eq(F.call(t, 1, 272, { REC }), 0)
		t.fight.hp_zero = true; check.eq(F.call(t, 1, 272, { REC }), 1, "the boss himself")
	end
end)

check.run("sysobj_is_blow: thrown, on the ground or out of the air", function()
	local t = F.run({}, {})
	local h = t.boss.handle
	check.eq(F.call(t, 10, 22, { h }), 0)
	BossObj.blow(t.boss, 1, 0, 10, 10); check.eq(F.call(t, 10, 22, { h }), 1)
	BossObj.idle(t.boss); check.eq(F.call(t, 10, 22, { h }), 0)
	BossObj.fly(t.boss, 0, 0, 1, 5, 0); check.eq(F.call(t, 10, 22, { h }), 0, "flying is not thrown")
	t.boss.flying.stop = 1; check.eq(F.call(t, 10, 22, { h }), 1); check.eq(F.call(t, 10, 22, { 0 }), 0)
end)

check.run("larxene_dead: every other body of her kind is hidden, she herself is not", function()
	local t = F.run({}, {})
	F.rec(t, REC, t.boss.handle)
	F.call(t, 6, 69, { REC }); check.eq(t.boss.hidden, nil, "alone")
	local a, b, seen = BossObj.new({ handle = 0x7D000000 }), BossObj.new({ handle = 0x7D000010 }), nil
	t.run.ctx.same_part = function(o) seen = o; return { a, t.boss, b } end
	F.call(t, 6, 69, { REC })
	check.eq(seen, t.boss); check.eq(a.hidden, true); check.eq(b.hidden, true); check.eq(t.boss.hidden, nil)
end)

------------------------------------------------------------------ the sheet and the hit
check.run("more knock-back for the one whose sheet it is, until 0; nobody else's, and none for one who is out", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = F.run({}, { at = circle(n), hp = function() return 60 end, edit = function(d) d.fighter_hp = true end })
		for id = 1, n do
			F.rec(t, REC, t.h(id))
			F.call(t, 1, 348, { F.call(t, 1, 84, { REC }), f2b(100 + id) })
		end
		for id = 1, n do
			check.eq(Battle.hitback(t.fight, id), 100 + id)
			F.rec(t, REC, t.h(id)); check.eq(F.call(t, 1, 228, { F.call(t, 1, 84, { REC }), 0 }), 60, "his HP is as it was")
		end
		F.rec(t, REC, t.h(n)); F.call(t, 1, 348, { F.call(t, 1, 84, { REC }), 0 }); check.eq(Battle.hitback(t.fight, n), 0)
		F.call(t, 1, 348, { F.call(t, 1, 84, { REC }), f2b(200) }); BossRun.out(t.run, n, "left"); check.eq(Battle.hitback(t.fight, n), 0)
		F.call(t, 1, 348, { 0, f2b(5) }) -- (a fighter without a sheet)
		F.call(t, 1, 348, { t.fight.sheet_addr, f2b(70) })
		check.eq(b2f(BdxVM.peek(t.vm, t.fight.sheet_addr + 0x1C8)), 70, "his own: the word in his sheet")
	end
end)

check.run("a hit's kind: grouped as the exe does, and which ones throw off", function()
	local t = F.run({}, {})
	for k, g in pairs({ [0] = 0, [1] = 1, [2] = 2, [3] = 3, [4] = 4, [5] = 5, [6] = 3, [7] = 4, [8] = 3, [9] = 4, [10] = 3, [11] = 4, [12] = 1, [13] = 3, [14] = 14, [15] = 4, [16] = 3, [17] = 4, [18] = 3 }) do
		check.eq(F.call(t, 2, 91, { k }), g, "kind " .. k)
	end
	for k = 0, 18 do
		local rec = Battle.damage_rec(t.vm, k, nil, nil)
		check.eq(F.call(t, 2, 92, { rec }), (k == 6 or k == 7 or k == 10 or k == 11) and 1 or 0, "kind " .. k)
	end
	check.eq(F.call(t, 2, 92, { (Battle.damage_rec(t.vm, 11, nil, nil, true)) }), 1, "its own kind (+0x27), also when he is immune (+0x26 = 0)")
	check.eq(F.call(t, 2, 92, { 0 }), 0)
end)

------------------------------------------------------------------ effects, map, camera
check.run("effect_is_alive until it is gone; effect_set_color is told and kept", function()
	local t = F.run({}, {})
	F.rec(t, REC, t.boss.handle)
	local h = F.call(t, 1, 21, { REC, 2, 1, 0 })
	check.eq(F.call(t, 0, 49, { h }), 1)
	F.call(t, 0, 67, { h, F.vec(t, V, 1, 0.5, 0 / 0, 0.25) })
	local e = last(t)
	check.eq(e[1], "fx_set_color"); check.eq(e.handle, h); check.eq(e.id, 2); check.eq(e[3], 1); check.eq(e[4], 0.5); check.eq(e[5], 0); check.eq(e[6], 0.25)
	check.eq(t.boss.fx[h].color[2], 0.5)
	F.call(t, 0, 44, { h }); check.eq(F.call(t, 0, 49, { h }), 1, "its end still plays")
	F.call(t, 0, 51, { h }); check.eq(F.call(t, 0, 49, { h }), 0); check.eq(F.call(t, 0, 49, { 0 }), 0)
	local n = #t.boss.events; F.call(t, 0, 67, { h, V }); check.eq(#t.boss.events, n)
end)

check.run("a line against the map: the place, the face, and that face's normal, also later", function()
	local t = F.run({}, { world = { line = function(a, b)
		if a.x < 500 and b.x >= 500 then return true, { x = 500, y = a.y, z = a.z }, { x = -1, y = 0, z = 0 } end
		if a.z < 500 and b.z >= 500 then return true, { x = a.x, y = a.y, z = 500 }, { x = 0, y = 0, z = -1 } end
		return false
	end } })
	F.vec(t, OUT, 7, 7, 7)
	local f = F.call(t, 1, 135, { F.vec(t, V, 0, -50, 9), F.vec(t, V2, 400, -50, 9), OUT, 4 })
	check.eq(f, -1); check.eq((F.get(t, OUT)), 7, "nothing met: out stays")
	local f1 = F.call(t, 1, 135, { V, F.vec(t, V2, 900, -50, 9), OUT, 4 })
	check.eq(f1 >= 0 and f1 < 0x8000, true); local x, y, z = F.get(t, OUT); check.eq(x, 500); check.eq(y, -50); check.eq(z, 9)
	local f2 = F.call(t, 1, 135, { V, F.vec(t, V2, 0, -50, 900), OUT, 4 })
	x, y, z = F.get(t, F.call(t, 1, 137, { f1 })); check.eq(x, -1); check.eq(z, 0)
	x, y, z = F.get(t, F.call(t, 1, 137, { f2 })); check.eq(x, 0); check.eq(z, -1)
	x, y, z = F.get(t, F.call(t, 1, 137, { 0x7FFF })); check.eq(x == 0 and y == 0 and z == 0, true)
	for _ = 1, 5000 do F.call(t, 1, 135, { V, V2, OUT, 4 }) end
	local n = 0; for _ in pairs(t.vm.bdx_faces) do n = n + 1 end; check.eq(n < 400, true, "it does not grow without end")
end)

check.run("the camera's cut and shake: told with whose screen it is", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = F.run({}, { at = circle(n) })
		F.call(t, 1, 193, {}, { hook_on = t.h(n) })
		local e = last(t); check.eq(e[1], "camera_warp"); check.eq(e[2], t.h(n), "the one his hook runs on")
		F.call(t, 1, 193, {}, { fighter = n }); check.eq(last(t)[2], t.h(n), "a fighter's own thread")
		F.call(t, 6, 0, { f2b(90), f2b(6), f2b(4), f2b(10), f2b(12), f2b(-0.5), f2b(-0.25) }, { hook_on = t.boss.handle })
		e = last(t)
		check.eq(e[1], "camera_shake"); check.eq(e[2], 90); check.eq(e[3], 6); check.eq(e[4], 4); check.eq(e[5], 10); check.eq(e[6], 12); check.eq(e[7], -0.5); check.eq(e[8], -0.25)
		check.eq(e[9], BossFight.player(t.fight, t.run.ctx, nil), "nobody's thread: whom he aims at")
	end
end)

check.run("a kind of object stands still until it is let go", function()
	local t = F.run({}, {})
	F.call(t, 1, 42, { 0 }); F.call(t, 1, 42, { 1 })
	check.eq(t.fight.control_off[0], true); check.eq(t.fight.control_off[1], true)
	local e = last(t); check.eq(e[1], "obj_control"); check.eq(e[2], 1); check.eq(e[3], false)
	local n = #t.boss.events; F.call(t, 1, 42, { 0 }); check.eq(#t.boss.events, n, "already so: not told again")
	F.call(t, 1, 43, { 0 }); check.eq(t.fight.control_off[0], nil); check.eq(t.fight.control_off[1], true); check.eq(last(t)[3], true)
end)

------------------------------------------------------------------ what does nothing
check.run("the empty ones run in a script without an error, and those we only guess say so once", function()
	local function twice(l) local o = {}; for _ = 1, 2 do for _, c in ipairs(l) do o[#o + 1] = c end end return o end
	local main = twice({ { "push", 0 }, { "push", 0 }, { "syscall", 0, 8 }, { "push", 0 }, { "syscall", 0, 26 }, { "push", 0 }, { "syscall", 1, 122 }, { "push", 0 }, { "push", 0 }, { "syscall", 10, 56 },
		{ "push", 0 }, { "syscall", 4, 0 }, { "syscall", 4, 1 } })
	local t = F.run(main, {})
	t.step(2)
	check.eq(#t.log, 0, table.concat(t.log, "; "))
	local n = 0
	for _, l in ipairs(t.all) do if l:find("BDX guess trap_event_control") then n = n + 1 end end
	check.eq(n, 2, "one line each")
	local m = F.call(t, 1, 32, { 1, 2 })
	check.eq(F.call(t, 1, 48, { m }), 1, "no message here: it is over at once, nobody waits for it"); F.call(t, 1, 33, { m })
	F.rec(t, REC, t.boss.handle); check.eq(F.call(t, 1, 145, { REC }), 0); check.eq(F.call(t, 1, 170, { REC }), 0)
end)
