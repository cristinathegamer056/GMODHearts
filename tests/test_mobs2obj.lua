-- What the eight kinds of 2026-12-28 ask of an enemy's body (core/bossobj.lua, core/bossbody.lua): thrown out of the fly action (action 8), the fades of the frame triggers
-- 23 / 24, a group a motion shuts (range 5), a command inside a hold (range 20), hanging on another (range 13), its guards, its act's callback 12. Made-up motions, no KH2 data.
local check = require("lib.check")
local O, MobWorld, BdxVM = require("kh2sora.core.bossobj"), require("kh2sora.core.mobworld"), require("kh2sora.core.bdxvm")
local function flat() return (MobWorld.new({ x = 0, y = 0, z = 0 })) end
local function boss() local w = flat(); w.mob = nil; return w end
local function row(len, top, rg, ft) return { len = len, loop_top = top, rg = rg or {}, ft = ft or {} } end
local function new(motions, y, more)
	local d = { motions_exact = true, pos = { 0, y or 0, 0 }, motions = motions, btl_bits = 2 }
	for k, v in pairs(more or {}) do d[k] = v end
	return O.new(d)
end
local MOTIONS = { [0] = row(60, 0), [10] = row(30, 30), [12] = row(30, 30), [16] = row(8, 0), [17] = row(20, 20), [18] = row(8, 0), [19] = row(20, 20) }
local function flyer(k)
	local o, w = new(MOTIONS, -200), flat()
	O.motion_start(o, 0, 0, 0)
	O.fly(o, 0, 0, 1, 10, k or 0.9)
	O.update(o, 1, w)
	return o, w
end
local HIT = { kind = 4, raw = 4, ks1 = 20, ks2 = 40, dir = { 0, 1 } } -- 20 up, 40 out

check.run("thrown out of the fly action: up x 0.3, x 0.8 each 2 frames before it moves, no gravity (EXE)", function()
	local o, w = flyer()
	check.eq(O.hurt(o, HIT, false), 18)
	check.eq(o.air, false); check.eq(O.in_air(o), false); check.eq(O.is_air(o), true)
	O.update(o, 1, w)
	check.near(o.moved[3], 40 * 0.8, 1e-6); check.near(o.moved[2], -20 * 0.3 * 0.8, 1e-6)
	O.update(o, 1, w); O.update(o, 1, w)
	check.near(o.moved[3], 40 * 0.8 ^ 2, 1e-6); check.near(o.moved[2], -6 * 0.8 ^ 2, 1e-6)
end)

check.run("thrown: when 5 % of the speed is left the next motion, idle after it, and it flies on where it is (EXE)", function()
	local o, w = flyer(0.94)
	O.hurt(o, HIT, false)
	local seen, last, n = {}, nil, nil
	for k = 1, 80 do
		O.update(o, 1, w)
		if o.motion.slot ~= last then last = o.motion.slot; seen[#seen + 1] = last end
		if last == 19 and not n then n = k; check.eq(o.moved[3], 0) end
	end
	check.eq(table.concat(seen, " "), "18 19 0")
	-- 0.8 ^ n x 0.8 < 0.05: after 13 steps of 2 frames
	check.near(n, 27, 2); check.eq(o.flying ~= nil and o.flying.stop == nil, true); check.eq(o.flying.k, 0.94, "the script's own k is kept")
	check.eq(o.pos.y < -200, true, "never to the floor: " .. o.pos.y)
end)

check.run("a flinch ends the throw: it stands in the air and flies on (EXE); a second throw begins a new one", function()
	local o, w = flyer()
	O.hurt(o, HIT, false); O.update(o, 1, w)
	check.eq(O.hurt(o, { kind = 3, raw = 3, ks1 = 0, dir = { 0, 1 } }, true), 10)
	check.eq(o.flying.stop, nil); check.eq(o.vel[2], 0); check.eq(o.flying.vy, 0); check.eq(o.flying.k, 0.9)
	O.hurt(o, HIT, false); check.eq(o.flying.stop > 0, true)
	O.update(o, 1, w); check.near(o.moved[3], 32, 1e-6)
end)

check.run("a boss that is thrown out of the fly action falls as he did; so does an enemy on its feet", function()
	local o, w = new(MOTIONS, -200), boss()
	O.motion_start(o, 0, 0, 0); O.fly(o, 0, 0, 1, 10, 0.9); O.update(o, 1, w)
	O.hurt(o, HIT, false); check.eq(o.blow ~= nil, true); check.eq(o.flying, nil)
	o = new(MOTIONS); O.motion_start(o, 0, 0, 0); O.update(o, 1, flat())
	O.hurt(o, HIT, false); check.eq(o.blow ~= nil, true); check.eq(o.flying, nil)
end)

check.run("thrown in a motion that holds it (range 24): it ends in action 0", function()
	local m = {}
	for k, v in pairs(MOTIONS) do m[k] = v end
	m[18], m[19] = row(8, 0, { { 24, 0, -1, {} } }), row(20, 20, { { 24, 0, -1, {} } })
	local o, w = new(m, -200), flat()
	O.motion_start(o, 0, 0, 0); O.fly(o, 0, 0, 1, 1, 0.9); O.update(o, 1, w)
	O.hurt(o, HIT, false)
	local last
	for _ = 1, 40 do O.update(o, 1, w); if o.motion.slot == 19 then last = o.flying; break end end
	check.eq(o.motion.slot, 19); check.eq(last, nil)
end)

check.run("frame trigger 23 fades it out, 24 in, over so many frames; up to 2 = at once (EXE)", function()
	local o, w = new({ [0] = row(60, 0), [3] = row(40, 40, {}, { { 23, 20, { 10 } } }), [4] = row(40, 40, {}, { { 24, 0, { 2 } } }) }), flat()
	O.motion_start(o, 3, 0, 0)
	local at = {}
	for k = 1, 32 do O.update(o, 1, w); at[math.floor(o.motion.t)] = o.alpha end
	check.eq(at[19], 1); check.near(at[24], 0.5, 0.11); check.eq(at[30], 0)
	O.motion_start(o, 4, 0, 0); O.update(o, 1, w)
	check.eq(o.alpha, 1)
end)

check.run("range 5 shuts a group, range 4 opens it all the same, the script has the last word (EXE)", function()
	local o = new({ [0] = row(60, 0), [1] = row(60, 0, { { 5, 10, -1, { 7 } } }), [2] = row(60, 0, { { 4, 0, -1, { 7 } }, { 5, 0, -1, { 7 } } }) }, 0, { groups0 = 129 })
	O.motion_start(o, 1, 0, 0)
	check.eq(O.group_on(o, 7), true); check.eq(O.group_on(o, 0), true); check.eq(O.group_on(o, 3), false)
	for _ = 1, 15 do O.update(o, 1, flat()) end
	check.eq(O.group_on(o, 7), false); check.eq(O.group_on(o, 0), true)
	O.motion_start(o, 2, 0, 0); check.eq(O.group_on(o, 7), true)
	o.shut[7] = true; check.eq(O.group_on(o, 7), false)
	O.motion_start(o, 1, 0, 20); o.shut[7] = false; check.eq(O.group_on(o, 7), true, "opened by the script (1,52)")
end)

check.run("range 20: a command inside a hold, only while it is on (EXE case 0x14)", function()
	local p = O.new({ motions = { [253] = row(48, 48, { { 20, 4, 30, { 36, 2 } } }), [254] = row(10, 10) } })
	check.eq(O.capture(p, 253, 0, 1), 1)
	check.eq(p.offer_in, nil)
	local first, n = nil, 0
	for k = 1, 60 do O.capture_tick(p); if p.offer_in then first = first or p.motion.t; n = n + 1; check.eq(p.offer_in[1], 36) end end
	check.near(first, 4, 1); check.near(n, 26, 1); check.eq(p.offer_in, nil)
	O.capture(p, 253, 0, 2); for _ = 1, 10 do O.capture_tick(p) end
	check.eq(p.offer_in ~= nil, true)
	p.capture = false; O.capture_tick(p); check.eq(p.offer_in, nil, "let go: no command any more")
end)

-- a dancer whose own motion has range 13, one who hangs on it
local function dance()
	local d, p = new({ [0] = row(60, 0), [203] = row(126, 126, { { 13, 0, 94, {} } }) }), O.new({ motions = {} })
	p.proxy = true
	local w = { obj = function(h) return h == d.handle and d or nil end }
	O.motion_start(d, 203, 0, 0)
	d.pos.x, d.pos.z = 100, 50
	O.set_yaw(d, math.pi / 2)
	p.attach, p.attach_local = { d.handle, 0x4002, 1, 0, 0 }, { 0, 0, 80, 0 }
	return d, p, w
end
check.run("who hangs on an enemy goes with it, and is let go when its motion has no range 13 any more (EXE)", function()
	local d, p, w = dance()
	check.eq(O.hang(p, w), true)
	check.near(p.pos.x, 180, 1e-6); check.near(p.pos.z, 50, 1e-6); check.near(p.dir, math.pi / 2, 1e-6)
	d.pos.x = 300; O.hang(p, w); check.near(p.pos.x, 380, 1e-6)
	d.motion.t = 95
	local on, x, y, z = O.hang(p, w)
	check.eq(on, false); check.eq(x, 300); check.eq(y, 0); check.eq(z, 50, "from the other's place through the map to its own")
	check.near(p.pos.x, 380, 1e-6); check.eq(p.attach, nil)
	check.eq(O.hang(p, w), nil, "hangs on nobody")
end)
check.run("it is let go when the other is gone; without flag bit 0 it holds on", function()
	local _, p, w = dance()
	O.hang(p, w)
	w.obj = function() return nil end
	check.eq((O.hang(p, w)), false); check.eq(p.attach, nil)
	local d
	d, p, w = dance()
	p.attach[3] = 0; d.motion.t = 100
	check.eq(O.hang(p, w), true)
end)
check.run("an enemy that hangs on another enemy: the other's own motion counts, a player's only while he is held", function()
	local d, p, w = dance()
	p.proxy = nil
	O.begin(p, 1, w); check.eq(p.attach ~= nil, true)
	d.proxy = true
	O.begin(p, 1, w); check.eq(p.attach, nil)
end)

check.run("its guards: the balls whose group is on now, in the fight's space; nobody else has a list of his own", function()
	local tr = {}
	for g = 0, 20 do tr[g * 3], tr[g * 3 + 1], tr[g * 3 + 2] = 10, 120, 40 + g end
	local a, b = row(20, 20), row(20, 20, { { 5, 0, -1, { 7 } } })
	a.guard, b.guard = tr, tr
	local o = new({ [0] = row(20, 20), [1] = a, [2] = b }, 0, { groups0 = 129, guards = { { bone = 31, x = 0, y = 0, z = 0, r = 95, group = 7, kind = 13 } } })
	o.pos.x, o.pos.y, o.pos.z = 1000, -5, 500
	O.set_yaw(o, math.pi / 2) -- ahead = +x, left = +z
	O.motion_start(o, 1, 0, 0); o.motion.t = 5
	local l = O.guards(o)
	check.eq(#l, 1); check.near(l[1].x, 1045, 1e-6); check.near(l[1].y, -125, 1e-6); check.near(l[1].z, 510, 1e-6)
	check.eq(l[1].r, 95); check.eq(l[1].h, nil); check.eq(l[1].group, 7)
	O.motion_start(o, 2, 0, 0)
	local none = O.guards(o)
	check.eq(#none, 0, "range 5"); check.eq(none, O.guards(O.new({})), "one list for all"); check.eq(none, O.guards(new({ [0] = row(1, 1) })))
	O.motion_start(o, 0, 0, 0); check.eq(#O.guards(o), 0, "a build whose motion has no places")
end)

-- its act's callback writes down what it is given: work +0 = how often, +4, +8 = the two attacks
local bytes, L = require("kh2sora.core.bdxasm").asm({
	"loop", { "halt" }, { "b", "loop" },
	"cb", { "pop.sp", 8 }, { "pop.sp", 4 }, { "pop.sp", 0 }, { "push.d.sp", 8 }, { "pop.wp", 8 }, { "push.d.sp", 4 }, { "pop.wp", 4 }, { "push.d.sp", 0 }, { "pop.wp", 12 },
	{ "push.d.wp", 0 }, { "push", 1 }, { "add" }, { "pop.wp", 0 }, { "ret" },
	"count", { "push.d.wp", 16 }, { "push", 1 }, { "add" }, { "pop.wp", 16 }, { "halt" }, { "b", "count" } }, { triggers = { [1] = "loop" }, work = 64 })
local function actor(flags)
	local o = new({ [0] = row(60, 0), [140] = row(20, 20) })
	local prog = BdxVM.load(bytes)
	o.vm, o.act_table, o.script_obj = BdxVM.new(prog, {}, function() end), 1, 0x7000
	o.acts = { a = { name = "a", entry = prog.triggers[1], on_end = 0, on_start = 0, prio = 100, flags = flags or 1, args = { 0, 0, 0, L.cb, 0, L.cb } } }
	O.motion_start(o, 0, 0, 0); O.act_start(o, "a")
	return o
end
local function work(o, k) return BdxVM.peek(o.vm, BdxVM.WORK + k) end

check.run("two attacks met: its act hears of it at once with both, then its script (EXE: argument 12, trigger 0x13)", function()
	local o, told = actor(), {}
	o.on_reflect = function(mine, other) told[#told + 1] = { mine, other, work(o, 0) } end
	check.eq(O.reflected(o, { mine = 0x111, other = 0x222 }), true)
	check.eq(work(o, 0), 1); check.eq(work(o, 4), 0x111); check.eq(work(o, 8), 0x222); check.eq(work(o, 12), 0x7000)
	check.eq(#told, 1); check.eq(told[1][1], 0x111); check.eq(told[1][2], 0x222); check.eq(told[1][3], 1, "after its act")
	check.eq(o.motion.slot, 0, "no stagger by that"); check.eq(o.act, "a")
	o.act_wait = true; O.reflected(o, { mine = 1, other = 2 })
	check.eq(work(o, 0), 1, "an act that waits still hears nothing"); check.eq(#told, 2, "its script does")
	check.eq(O.reflected(new({ [0] = row(1, 1) }), { mine = 1, other = 2 }), false, "nobody to hear it")
end)
check.run("the stagger stays what it was, and tells nobody", function()
	local o = actor()
	check.eq(O.reflected(o, { slot = 140, push = 50 }), true); check.eq(o.motion.slot, 140); check.eq(work(o, 0), 0)
end)
check.run("argument 9 has no caller in KH2's exe: struck does nothing", function()
	local o = actor()
	check.eq(O.struck(o, 5), false); check.eq(work(o, 0), 0)
end)

check.run("what this runtime runs has the new ones in it", function()
	for _, k in ipairs({ 5, 13, 20 }) do check.eq(O.RUNS.range[k], true, k) end
	for _, k in ipairs({ 23, 24 }) do check.eq(O.RUNS.trigger[k], true, k) end
	check.eq(O.RUNS.script[0x13], true)
end)

check.run("a kind that flies for good is not sent away when it gets nowhere; one that walks is", function()
	for _, fly in ipairs({ true, false }) do
		local o = actor()
		o.acts.leave = { name = "leave", entry = o.acts.a.entry, on_end = 0, on_start = 0, prio = 100, flags = 3, args = {} }
		local w = { mob = true, fly = fly or nil, move = function(p) return p.pos.x, 0, p.pos.z end }
		for _ = 1, 700 do o.move_req = { x = 1, y = 0, z = 0, speed = 5 }; O.update(o, 1, w) end
		check.eq(o.act == "leave", not fly)
	end
end)

check.run("range 21 holds its act still, for a kind whose row says so (EXE case 0x15, EXE); today's Dusk has the range and goes on", function()
	for _, waits in ipairs({ true, false }) do
		local o = new({ [0] = row(60, 0), [201] = row(100, 100, { { 21, 0, 60, {} } }) })
		local prog = BdxVM.load(bytes)
		o.vm, o.act_table, o.script_obj = BdxVM.new(prog, {}, function() end), 1, 0x7000
		o.acts = { a = { name = "a", entry = L.count, on_end = 0, on_start = 0, prio = 100, flags = 1, args = {} } }
		O.act_start(o, "a"); O.motion_start(o, 201, 0, 0)
		local w = flat(); w.waits = waits or nil
		for _ = 1, 50 do O.update(o, 1, w) end
		check.eq(work(o, 16) > 0, not waits)
		for _ = 1, 30 do O.update(o, 1, w) end
		check.eq(work(o, 16) > 0, true, "and goes on after it")
	end
end)

-- Armored Knight's dive (DATA M_EX760.mset 203: range 30 and the script's rise of 4 begin in the same frame, 105): the action's step comes each 2nd frame only, so in half of
-- the dives his way of that first frame is still 0. In KH2 a body that lies exactly on the floor does not touch it (EXE: more than 0.001 under it)
check.run("a take-off in range 30 is no landing, whichever of the step's two frames it begins in; coming down is one", function()
	for wait = 0, 3 do
		local o, w = new({ [0] = row(60, 0), [5] = row(20, 20), [203] = row(60, 60, { { 30, 5, -1, {} } }) }), flat()
		O.motion_start(o, 0, 0, 0)
		for _ = 1, wait do O.update(o, 1, w) end
		O.motion_start(o, 203, 0, 0)
		local up, seen = 0, {}
		for k = 1, 60 do
			local t = o.motion.slot == 203 and o.motion.t or -1
			if t >= 4 then o.movement = { x = 0, y = k < 30 and -1 or 1, z = 0, speed = 4 } end
			O.update(o, 1, w)
			seen[o.motion.slot] = k
			up = math.max(up, -o.pos.y)
			if k == 20 then check.eq(o.motion.slot, 203, "started after " .. wait) end
		end
		check.eq(up > 40, true, "it rises: " .. up .. " after " .. wait)
		check.eq(seen[5] ~= nil and seen[5] > 30, true, "it lands when it comes down")
		check.near(o.pos.y, 0, 1e-6)
	end
end)
