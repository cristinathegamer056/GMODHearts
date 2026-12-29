-- What an ordinary enemy's body does that a boss's never did (core/bossobj.lua; its world says it is one: core/mobworld.lua world.mob): the jump in three
-- motions (EXE case 3), the class's own fall and landing (EXE), act_clear, stuck for long. Made-up motions, no KH2 data.
local check = require("lib.check")
local O, MobWorld = require("kh2sora.core.bossobj"), require("kh2sora.core.mobworld")
local function flat() return (MobWorld.new({ x = 0, y = 0, z = 0 })) end
local function boss() local w = flat(); w.mob = nil; return w end
local function row(len, top, rg, ft, root) return { len = len, loop_top = top, set = 1, rg = rg or {}, ft = ft or {}, root = root } end
local function sink(len, cm) -- a root track that goes down by cm
	local r = { x = {}, y = {}, z = {}, yaw = {} }
	for i = 0, len do r.x[i], r.y[i], r.z[i], r.yaw[i] = 0, -cm * i / len, 0, 0 end
	return r
end
local function new(motions, y) return O.new({ motions_exact = true, pos = { 0, y or 0, 0 }, motions = motions }) end
-- the motions it goes through in n frames; each(k) after each frame
local function play(o, w, n, each)
	local seen, last = {}, nil
	for k = 1, n do
		O.update(o, 1, w)
		if o.motion.slot ~= last then last = o.motion.slot; seen[#seen + 1] = last end
		if each then each(k) end
	end
	return table.concat(seen, " ")
end
local function jumper(height, speed)
	local o = new({ [0] = row(60, 0), [155] = row(38, 30, { { 9, 0, 26, {} } }, { { 3, 26, {} } }), [156] = row(64, 8), [157] = row(40, 40) })
	O.arm(o, "flyjump", 0, height, 1, speed)
	O.motion_start(o, 155, 0, 0)
	return o
end

check.run("frame trigger 3 starts the armed jump: up on 155, hang on 156 until its loop, 157 on the floor, then 0", function()
	for _, height in ipairs({ 120, 300, 500 }) do
		local o, w = jumper(height, 10), flat()
		local top, side, z, hang = 0, 0, 0, 0
		check.eq(play(o, w, 500, function()
			if o.motion.slot == 155 then side = math.max(side, o.pos.z - z) end
			if o.motion.slot == 156 and o.pos.z > z and o.moved[2] == 0 then hang = hang + 1 end
			z, top = o.pos.z, math.min(top, o.pos.y)
		end), "155 156 157 0")
		check.near(top, -height, 2, "as high as asked")
		check.eq(side, 0, "straight up"); check.eq(o.pos.z > 50, true, "forward from the top on: " .. o.pos.z)
		check.eq(hang > 0, true, "it hangs")
		check.near(o.pos.y, 0, 1e-6); check.eq(o.air, false)
	end
end)

check.run("the step forward from the top: 0.9 of the speed each 2 frames (EXE)", function()
	local o, w, v = jumper(300, 10), flat(), {}
	play(o, w, 200, function() if o.moved[3] > 0 and (not v[1] or math.abs(v[#v] - o.moved[3]) > 1e-6) then v[#v + 1] = o.moved[3] end end)
	check.near(v[1], 9, 1e-6); check.near(v[2], 8.1, 1e-6); check.near(v[3], 7.29, 1e-6)
end)

check.run("trigger 3 without an armed jump, or with a hop: nothing", function()
	local o = new({ [0] = row(60, 0), [155] = row(38, 30, {}, { { 3, 5, {} } }) })
	O.motion_start(o, 155, 0, 0)
	play(o, flat(), 60)
	check.eq(o.air, false); check.eq(o.pos.y, 0)
	O.arm(o, "hop", 0, 100, 1, 5, 20, 1)
	play(o, flat(), 60)
	check.eq(o.air, false)
end)

check.run("a motion that floats down (range 30) ends on the floor in 5, then 0; a boss stays as he was", function()
	local m = { [0] = row(60, 0), [4] = row(16, 0, { { 30, 0, -1, {} } }, {}, sink(16, 665)), [5] = row(48, 48) }
	local o = new(m, -215)
	O.motion_start(o, 4, 0, 0)
	check.eq(play(o, flat(), 120), "4 5 0"); check.near(o.pos.y, 0, 1e-6); check.eq(O.in_air(o), false); check.eq(O.check_flag(o, 27), true)
	o = new({ [0] = m[0], [4] = m[4] }, -215) -- (it has no 5)
	O.motion_start(o, 4, 0, 0)
	check.eq(play(o, flat(), 60), "4"); check.near(o.pos.y, 0, 1e-6)
	o = new(m, -215)
	O.motion_start(o, 4, 0, 0)
	check.eq(play(o, boss(), 120), "4")
end)

check.run("a float (range 3) that ends above the floor: it falls from there and lands in 5; on the floor it lands at once", function()
	local m = { [0] = row(60, 0), [5] = row(20, 20), [9] = row(200, 0, { { 3, 0, 30, {} } }) }
	for _, y in ipairs({ -300, 0 }) do
		local o, low = new(m, y), -1e9
		O.motion_start(o, 9, 0, 0)
		local held, at = true, nil
		check.eq(play(o, flat(), 200, function(k)
			if k < 28 and o.pos.y ~= y then held = false end
			if o.motion.slot == 5 and not at then at = k end
			low = math.max(low, o.pos.y)
		end), "9 5 0")
		check.eq(held, true, "the range holds it"); check.near(low, 0, 1e-6, "on the floor, never under it"); check.eq(at < (y == 0 and 36 or 90), true, at)
	end
end)

check.run("its script's own landing (obj_exec_land: flag 27) keeps the motion", function()
	local o = new({ [0] = row(60, 0), [5] = row(20, 20), [9] = row(200, 0, { { 3, 0, 30, {} } }) }, 0)
	local n = 0
	o.on_land = function(q) n = n + 1; O.idle(q); O.set_flag(q, 27) end
	O.motion_start(o, 9, 0, 0)
	check.eq(play(o, flat(), 100), "9"); check.eq(o.air, false); check.eq(n, 1, "it landed once")
end)

check.run("the float ends in a jump: its chain's motion comes now (EXE), and it falls on from there", function()
	local o = new({ [0] = row(60, 0), [3] = row(200, 0, { { 3, 20, 40, {} } }), [4] = row(20, 0), [5] = row(20, 20) })
	O.jump(o, 0, 200, 0, 0)
	O.chain(o, 3)
	O.motion_start(o, 3, 0, 0) -- (the chain is off with it: only the float's end can start 4)
	check.eq(play(o, flat(), 200), "3 4 5 0"); check.near(o.pos.y, 0, 1e-6)
end)

check.run("flying (action 5), the frame after a range 3 ends, on the floor: it lands (EXE); above it: it flies on", function()
	local m = { [0] = row(60, 0), [5] = row(20, 20), [9] = row(200, 0, { { 3, 0, 30, {} } }) }
	local o = new(m, 0)
	O.motion_start(o, 9, 0, 0); O.fly(o, 0, 1, 1, 4, 1) -- (a little downward: lying exactly on the floor is no touch, EXE)
	check.eq(play(o, flat(), 100), "9 5 0"); check.eq(o.flying, nil)
	o = new(m, -200)
	O.motion_start(o, 9, 0, 0); O.fly(o, 0, 0, 1, 4, 1)
	check.eq(play(o, flat(), 100), "9"); check.eq(o.flying ~= nil, true); check.near(o.pos.y, -200, 1e-6)
end)

check.run("no floor under it: without a word of its script it falls all the same (EXE)", function()
	local o = new({ [0] = row(60, 0), [5] = row(20, 20) }, -400)
	O.motion_start(o, 0, 0, 0)
	check.eq(play(o, flat(), 200), "0 5 0"); check.near(o.pos.y, 0, 1e-6)
	-- its script's trigger 13 says that it falls (flag 26) and holds it: the class does nothing then
	o = new({ [0] = row(60, 0) }, -400)
	local told = 0
	o.on_fall = function(q) told = told + 1; O.set_flag(q, 26) end
	O.motion_start(o, 0, 0, 0)
	play(o, flat(), 10)
	check.eq(told, 10); check.eq(o.air, false); check.near(o.pos.y, -400, 1e-6, "nothing pulls it down meanwhile")
end)

-- a script whose acts do nothing for ever
local BdxVM = require("kh2sora.core.bdxvm")
local bytes = require("kh2sora.core.bdxasm").asm({ "loop", { "halt" }, { "b", "loop" } }, { triggers = { [1] = "loop" }, work = 64 })
local function actor(world)
	local prog = BdxVM.load(bytes)
	local o = O.new({})
	o.vm, o.act_table, o.script_obj, o.acts = BdxVM.new(prog, {}, function() end), 1, 0, {}
	for name, flags in pairs({ a = 1, b = 1, locked = 3, leave = 3 }) do
		o.acts[name] = { name = name, entry = prog.triggers[1], on_end = 0, on_start = 0, prio = 100, flags = flags }
	end
	return o
end

check.run("act_clear: the act and its queue end; not a locked one (EXE)", function()
	local o = actor()
	O.act_start(o, "a"); O.act_push(o, "b"); O.act_clear(o)
	check.eq(o.act, nil); check.eq(#o.act_queue, 0); check.eq(O.act_exec(o), false); check.eq(o.act_prio, 0)
	O.act_start(o, "locked"); O.act_clear(o)
	check.eq(o.act, "locked")
end)

check.run("10 s against something that stops it: its script's own act leave; not when it moves, not a boss, not in a locked act", function()
	for _, c in ipairs({ { "wall", 0, true }, { "way", 1, false }, { "boss", 0, false }, { "locked", 0, false } }) do
		local q, at = actor(), nil
		O.act_start(q, c[1] == "locked" and "locked" or "a")
		local w = { mob = c[1] ~= "boss" or nil, move = function(p, dx, _, dz) return p.pos.x + dx * c[2], 0, p.pos.z + dz * c[2] end }
		for k = 1, 640 do
			q.move_req = { x = 1, y = 0, z = 0, speed = 5 }
			O.update(q, 1, w)
			if q.act == "leave" and not at then at = k end
		end
		check.eq(at ~= nil, c[3], c[1]); if at then check.near(at, 600, 5) end
	end
end)
