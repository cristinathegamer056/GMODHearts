-- plan 3 Task 4 carry 1: a boss motion's root track moves the object, as KH2 does (EXE: the motion's root
-- at its time t minus the last one, kept at motion+0xEC, delta at +0xFC; EXE at the loop seam adds the end's
-- part and the new part; EXE turns the delta by the object's yaw and adds the yaw delta; EXE sums it
-- with the requests). Fake tracks here (no KH2 data). The track: gen motions[slot].root = {x, y, z, yaw}, 0-based by
-- GFR (builder/gmod/bossdata.py from the bake's motion.bin: KH cm, +x left, +y up, +z forward of the motion).
local check = require("lib.check")
local BossObj = require("kh2sora.core.bossobj")
local Ring = require("kh2sora.core.ring")

local EPS = 1e-6
local function zero(n, f)
	local t = {}
	for g = 0, n do t[g] = f and f(g) or 0 end
	return t
end
-- a straight track: `per` cm per GFR along one axis over n GFR
local function track(n, axis, per)
	local r = { x = zero(n), y = zero(n), z = zero(n), yaw = zero(n) }
	r[axis] = zero(n, function(g) return g * per end)
	return r
end
local function run(o, n) for _ = 1, n do BossObj.tick(o, 1) end end

check.run("root z: the object goes forward along its yaw by the track's whole length", function()
	local o = BossObj.new({ motions = { [201] = { len = 10, loop_top = 10, root = track(10, "z", 10) } } })
	BossObj.motion_start(o, 201, 0)
	BossObj.tick(o, 1) -- 0 -> 2
	check.near(o.pos.z, 20, EPS, "the first step lands on GFR 2")
	run(o, 8) -- to the end (10): no loop (loop_top = len): it holds there
	check.near(o.pos.z, 100, EPS, "the whole track")
	run(o, 5)
	check.near(o.pos.z, 100, EPS, "held at the end: no more movement")
	check.near(o.pos.x, 0, EPS)
end)

check.run("root turned by the yaw: yaw pi/2 = forward is +x; +x of the track (left) is -x at yaw 0", function()
	local o = BossObj.new({ dir = math.pi / 2, motions = { [1] = { len = 10, loop_top = 10, root = track(10, "z", 10) } } })
	BossObj.motion_start(o, 1, 0)
	run(o, 11)
	check.near(o.pos.x, 100, 1e-4); check.near(o.pos.z, 0, 1e-4)
	local l = BossObj.new({ motions = { [1] = { len = 10, loop_top = 10, root = track(10, "x", 5) } } })
	BossObj.motion_start(l, 1, 0)
	run(l, 11)
	-- GMod left of forward +x is +y = KH2 -x (core/ring.lua: GMod y = -KH2 x)
	check.near(l.pos.x, -50, 1e-4); check.near(l.pos.z, 0, 1e-4)
end)

-- EXE (-atan2), EXE; the same call turns Sora's A303 / A304 (footage: to his right with -2 pi, our notes) and his capture 254
check.run("the root's yaw: + turns him to his left; the way stays along his facing at the motion's start; one after it goes from the new facing", function()
	local n = 20
	local r = track(n, "z", -10)
	r.yaw = zero(n, function(g) return g < 5 and 0 or (g - 5) / 15 * math.rad(420) end)
	local o = BossObj.new({ dir = 0, motions = { [241] = { len = n, loop_top = n, root = r }, [1] = { len = 10, loop_top = 10, root = track(10, "z", 10) } } })
	BossObj.motion_start(o, 241, 0)
	run(o, n + 2)
	check.near(o.pos.z, -200, 1e-4, "straight back"); check.near(o.pos.x, 0, 1e-4)
	check.near(o.dir, -math.rad(60), 1e-6, "a round and 60 degrees to his left (GMod yaw +60)")
	check.near(require("kh2sora.core.bossrun").gmod_yaw(o.dir), 60, 1e-4)
	BossObj.motion_start(o, 1, 0)
	run(o, 12)
	check.near(o.pos.x, -100 * math.sin(math.rad(60)), 1e-4); check.near(o.pos.z, -200 + 100 * math.cos(math.rad(60)), 1e-4)
end)

check.run("a looping track goes on across the seam (the end's part + the new part), never back", function()
	local o = BossObj.new({ motions = { [2] = { len = 10, loop_top = 0, root = track(10, "z", 1) } } })
	BossObj.motion_start(o, 2, 0)
	local last, back = 0, false
	for _ = 1, 40 do
		BossObj.tick(o, 1)
		if o.pos.z < last - EPS then back = true end
		last = o.pos.z
	end
	check.eq(back, false, "never moves back at the seam")
	-- frames: start (0), 0->2, 3..10 (seam: +R(10) - R(9), t = 0), 0->2 again ...: 3 full loops and a bit
	check.eq(o.pos.z > 30, true, "about one track per loop: " .. o.pos.z)
end)

check.run("a blend: no root movement while it blends, then from the start frame", function()
	local o = BossObj.new({ motions = { [5] = { len = 20, loop_top = 20, root = track(20, "z", 1) } } })
	BossObj.motion_start(o, 5, 8, 0) -- blend 8: t runs 2 -> 8 first (EXE reads no root while +0x48 > 0)
	run(o, 6)
	check.near(o.pos.z, 0, EPS, "blending")
	run(o, 30)
	check.near(o.pos.z, 20, EPS, "then the whole track from GFR 0")
end)

check.run("root up: the object rises (KH2 y down) and the floor does not pull it back while that motion plays", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) -- no trace: a flat floor at y 0
	local o = BossObj.new({ motions = { [242] = { len = 10, loop_top = 10, root = track(10, "y", 10) },
		[0] = { len = 30, loop_top = 0 } } })
	BossObj.motion_start(o, 242, 0)
	for _ = 1, 11 do BossObj.tick(o, 1, w) end
	check.near(o.pos.y, -100, EPS, "100 cm up")
	BossObj.motion_start(o, 0, 0)
	BossObj.tick(o, 1, w)
	check.near(o.pos.y, 0, EPS, "a motion without a lift: back on the floor (GUESS: KH2's fall not modelled)")
end)

check.run("root and the script's move request add up (EXE sums them), one frame each", function()
	local o = BossObj.new({ motions = { [1] = { len = 10, loop_top = 10, root = track(10, "z", 10) } } })
	BossObj.motion_start(o, 1, 0)
	o.move_req = { x = 1, y = 0, z = 0, speed = 3 }
	BossObj.tick(o, 1)
	check.near(o.pos.z, 20, EPS); check.near(o.pos.x, 3, EPS)
	BossObj.tick(o, 1)
	check.near(o.pos.x, 3, EPS, "the request lasted one frame")
	check.near(o.pos.z, 30, EPS)
end)

check.run("the hooked set's own track is the one used; a slot without a track does not move", function()
	local o = BossObj.new({ motions = { [1] = { len = 10, loop_top = 10, root = track(10, "z", 10) }, [3] = { len = 10 } },
		motion_sets = { [161] = { [1] = { len = 10, loop_top = 10, root = track(10, "z", 2) } } } })
	o.motion.hook = 161
	BossObj.motion_start(o, 1, 0)
	run(o, 11)
	check.near(o.pos.z, 20, EPS, "set 161's track")
	BossObj.motion_start(o, 3, 0)
	run(o, 11)
	check.near(o.pos.z, 20, EPS, "no track: no move")
end)

check.run("a pushed motion: the old one's last part, then the new one from its start (no jump)", function()
	local o = BossObj.new({ motions = { [1] = { len = 4, loop_top = 4, root = track(4, "z", 10) },
		[2] = { len = 10, loop_top = 10, root = track(10, "z", 1) } } })
	BossObj.motion_start(o, 1, 0)
	BossObj.motion_push(o, 2, 0)
	run(o, 3) -- 0->2, 3, 4 = end: slot 2 starts inside the tick
	check.eq(o.motion.slot, 2)
	check.near(o.pos.z, 40, EPS, "slot 1's whole track")
	BossObj.tick(o, 1) -- slot 2: 0 -> 2
	check.near(o.pos.z, 42, EPS)
end)

check.run("speed 0 and a missing slot (m.none) do not move", function()
	local o = BossObj.new({ motions = { [1] = { len = 10, loop_top = 10, root = track(10, "z", 10) } }, motions_exact = true })
	BossObj.motion_start(o, 1, 0)
	o.motion.speed = 0
	run(o, 5)
	check.near(o.pos.z, 0, EPS)
	o.motion.speed = 1
	run(o, 3)
	local z = o.pos.z
	BossObj.motion_start(o, 44, 0) -- not in the def: no motion (EXE)
	run(o, 5)
	check.near(o.pos.z, z, EPS)
end)

-- carry 1, the other half: bone 0 moving INSIDE a pose (p242: up to 27 m, DATA pose.bin) is not the object's movement in
-- KH2 (EXE reads only the motion's root curve): KH2 draws the body there, away from the object, and so do we. The
-- body's offset (gen motions[slot].body = bone 0 minus its rest, 0-based by GFR, the motion's frame) lets the server put
-- his hurtbox where his body is drawn (GUESS-light: KH2's body collision hangs on his bones; its data not read).
check.run("body offset: the motion's bone-0 offset at its time, turned by the yaw; none without a track", function()
	local body = { x = zero(10), y = zero(10, function(g) return 100 * g end), z = zero(10, function(g) return 10 * g end) }
	local o = BossObj.new({ dir = math.pi / 2, motions = { [242] = { len = 10, loop_top = 10, body = body }, [0] = { len = 10 } } })
	BossObj.motion_start(o, 242, 0)
	local x, y, z = BossObj.body_off(o)
	check.near(x, 0, EPS); check.near(y, 0, EPS); check.near(z, 0, EPS)
	run(o, 5) -- 0->2, 3, 4, 5, 6
	x, y, z = BossObj.body_off(o)
	check.near(y, -600, 1e-4, "up (KH2 y down)")
	check.near(x, 60, 1e-4, "its forward (+z of the motion) at yaw pi/2 = +x")
	check.near(z, 0, 1e-4)
	BossObj.motion_start(o, 0, 0)
	x, y, z = BossObj.body_off(o)
	check.eq(x == 0 and y == 0 and z == 0, true, "a motion without a body track: at the object")
end)

check.run("body offset in GMod units (core/bossrun.lua): KH2 boss space -> GMod axes and scale", function()
	local BossRun = require("kh2sora.core.bossrun")
	local Units = require("kh2sora.core.units")
	local gx, gy, gz = BossRun.body_gmod(0, -254, 254) -- KH2: 254 cm up, 254 cm along +z
	check.near(gx, Units.khcm_to_u(254), 1e-6, "GMod x = KH2 z")
	check.near(gy, 0, 1e-6)
	check.near(gz, Units.khcm_to_u(254), 1e-6, "GMod z = -KH2 y")
	gx, gy = BossRun.body_gmod(100, 0, 0)
	check.near(gy, -Units.khcm_to_u(100), 1e-6, "GMod y = -KH2 x")
end)

-- plan 4 Task 4 (movement.md R4): his fall after a lifting motion, as KH2. Fake tracks and ranges (no KH2 data).
-- KH2: range type 3 (EXE -> obj+0x18c bit 5) holds him where he is (no takeoff, EXE; the fall
-- step's y 0, EXE); obj_sysjump(obj, 0) (EXE -> action +0x20 EXE + action 1)
-- starts the fall curve y = y0 + 0.5 g t^2 (g = EXE = 0.40816), the step every 2 GFR; landing (EXE)
-- starts motion 5 and pushes 0, action 0, flag 27.
local function lift(n, top) return track(n, "y", top / n) end
local function fall_def()
	return { motions = {
		[206] = { len = 10, loop_top = 10, root = lift(10, 358.5), rg = { { 3, 0, -1 } } },
		[216] = { len = 30, loop_top = 30, rg = { { 3, 0, -1 } } }, -- no root, held in the air
		[4] = { len = 38, loop_top = 14 }, [5] = { len = 36, loop_top = 36 }, [0] = { len = 60, loop_top = 0 } } }
end

check.run("range 3 holds him in the air after a lifting motion (no snap to the floor)", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 })
	local o = BossObj.new(fall_def())
	BossObj.motion_start(o, 206, 0)
	for _ = 1, 11 do BossObj.tick(o, 1, w) end
	check.near(o.pos.y, -358.5, 1e-3, "358.5 cm up")
	BossObj.motion_start(o, 216, 0)
	for _ = 1, 20 do BossObj.tick(o, 1, w) end
	check.near(o.pos.y, -358.5, 1e-3, "216 (range 3, no root): still up")
end)

check.run("obj_sysjump(obj, 0) from 358.5 cm: the KH2 fall reaches the floor in about 42 GFR, no step > 20 cm", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 })
	local o = BossObj.new(fall_def())
	o.pos.y = -358.5
	BossObj.motion_start(o, 216, 0)
	BossObj.tick(o, 1, w)
	BossObj.sysjump(o, 0)
	BossObj.motion_change(o, 4, 0) -- his script: motion 4, obj_exec_fall
	check.eq(o.air, true, "in the air (obj_is_air)")
	local n, big, last = 0, 0, o.pos.y
	while o.air and n < 200 do
		BossObj.tick(o, 1, w)
		n = n + 1
		big = math.max(big, math.abs(o.pos.y - last))
		last = o.pos.y
	end
	check.near(o.pos.y, 0, 1e-6, "on the floor")
	check.eq(n >= 41 and n <= 45, true, "about 42 GFR: " .. n)
	check.eq(big <= 20, true, "no one-frame step over 20 cm: " .. big)
	check.eq(o.motion.slot, 5, "landing: motion 5 (EXE, obj+0x11C = 5)")
	check.eq(#o.motion.push, 1, "and 0 pushed")
	check.eq(BossObj.check_flag(o, 27), true, "flag 27 (obj+0x120 bit 27)")
	for _ = 1, 3 do BossObj.tick(o, 1, w) end
	check.near(o.pos.y, 0, 1e-6, "stays on the floor")
end)

check.run("the fall curve itself: y = y0 + 0.5 g t^2, taken every 2 GFR (EXE)", function()
	local o = BossObj.new(fall_def())
	o.pos.y = -1000
	BossObj.motion_start(o, 4, 0)
	BossObj.sysjump(o, 0)
	for _ = 1, 10 do BossObj.tick(o, 1) end -- no world: no floor
	check.near(o.pos.y, -1000 + 0.5 * 0.40816327929496765 * 100, 1e-3, "t = 10")
end)

check.run("left above the floor in a ground action: the script's fall trigger (key 13) runs once", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 })
	local d = fall_def()
	d.motions[242] = { len = 10, loop_top = 10, root = lift(10, 600) } -- lifts, no range 3
	local o = BossObj.new(d)
	local calls = 0
	o.on_fall = function(ob) calls = calls + 1; BossObj.sysjump(ob, 0); BossObj.motion_start(ob, 4, 8) end
	BossObj.motion_start(o, 242, 0)
	for _ = 1, 11 do BossObj.tick(o, 1, w) end
	check.eq(calls, 0, "not while the lifting track plays")
	BossObj.motion_start(o, 0, 0)
	BossObj.tick(o, 1, w)
	check.eq(calls, 1, "the frame after: OBJ_FALL")
	check.eq(o.pos.y < -590, true, "no snap: " .. o.pos.y)
	for _ = 1, 80 do BossObj.tick(o, 1, w) end
	check.eq(calls, 1, "once")
	check.near(o.pos.y, 0, 1e-6, "landed")
end)

check.run("BossRun: a script with trigger 13 gets it when he is left above the floor; obj_sysjump (1,128) falls him", function()
	local A = require("lib.bdxasm")
	local BdxCall = require("kh2sora.core.bdxcall")
	require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
	require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
	local BossRun = require("kh2sora.core.bossrun")
	local BossTest = require("kh2sora.core.bosstest")
	local BdxVM = require("kh2sora.core.bdxvm")
	local W = BdxVM.WORK
	-- as Roxas' OBJ_FALL (our own bytes): obj_sysjump(obj, 0), motion 4 blend 8, obj_exec_fall; W+8 counts the runs
	local bytes = A.asm({
		"init", { "pop.wp", 4 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"fall", { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 },
		{ "push.d.wp", 4 }, { "push.s", 0 }, { "syscall", 1, 128 },
		{ "push.d.wp", 4 }, { "push", 4 }, { "push.s", 8 }, { "syscall", 1, 11 },
		{ "push.d.wp", 4 }, { "syscall", 1, 65 }, { "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [13] = "fall" }, work = 64 })
	local def = BossTest.def()
	def.bdx, def.motions = bytes, fall_def().motions
	local run = BossRun.new({ bytes = bytes, def = def, mode = "story", level = 49, fighters = { 1 }, rng = 7,
		pos = function() return 500, 0, 0 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
	local o = run.boss
	check.eq(type(o.on_fall), "function", "wired (BossRun.KEY_FALL)")
	BossObj.motion_start(o, 0, 0)
	BossRun.frame(run)
	o.pos.y = -300 -- left 3 m up (as at the end of a lifting motion)
	BossRun.frame(run)
	check.eq(BdxVM.peek(run.vm, W + 8), 1, "trigger 13 ran once")
	check.eq(o.air and o.fall ~= nil, true, "falling (action 1)")
	check.eq(o.motion.slot, 4)
	check.eq(BossObj.check_flag(o, 26), true, "obj_exec_fall")
	local n = 0
	while o.air and n < 100 do BossRun.frame(run); n = n + 1 end
	check.near(o.pos.y, 0, 1e-6, "landed after " .. n)
	check.eq(BdxVM.peek(run.vm, W + 8), 1, "once")
	check.eq(o.motion.slot, 5, "landing motion")
end)

-- plan 4 Task 4 fix round 1
local function slope_world(k, no_floor)
	local w = {}
	function w.ground(x, y, z) if no_floor then return nil end return k * x end -- KH2 y down: the floor drops as x grows
	function w.move(o, dx, dy, dz)
		local p = o.pos; local x, y, z = p.x + dx, p.y + dy, p.z + dz
		if not (o.air or o.root_air or o.float) then y = w.ground(x, p.y, z) or y end
		return x, y, z
	end
	return w
end

check.run("fix 1: walking down a slope (0-20 deg, 5 cm/GFR) never fires OBJ_FALL; a 1 m ledge does", function()
	for _, deg in ipairs({ 0, 3, 6, 10, 20 }) do
		local w = slope_world(math.tan(math.rad(deg)))
		local o = BossObj.new(fall_def())
		BossObj.motion_start(o, 0, 0)
		local falls = 0
		o.on_fall = function(ob) falls = falls + 1; BossObj.sysjump(ob, 0); BossObj.motion_start(ob, 4, 8) end
		for _ = 1, 120 do o.move_req = { x = 1, y = 0, z = 0, speed = 5 }; BossObj.tick(o, 1, w) end
		check.eq(falls, 0, deg .. " deg")
	end
	local w = { ground = function(x) return x > 50 and 100 or 0 end }
	function w.move(o, dx, dy, dz)
		local p = o.pos; local x, y, z = p.x + dx, p.y + dy, p.z + dz
		if not (o.air or o.root_air or o.float) and p.x + dx <= 50 then y = w.ground(x) end
		return x, y, z
	end
	local o = BossObj.new(fall_def())
	BossObj.motion_start(o, 0, 0)
	local falls = 0
	local v0
	o.on_fall = function(ob) falls = falls + 1; v0 = ob.vel[1]; BossObj.sysjump(ob, 0) end
	for _ = 1, 20 do o.move_req = { x = 1, y = 0, z = 0, speed = 5 }; BossObj.tick(o, 1, w) end
	check.eq(falls, 1, "off a 1 m ledge")
	check.near(v0, 5, 1e-6, "takeoff: obj+0x20 = the move (EXE), under 8 per GFR")
end)

check.run("fix 1: dying in the air: obj_fly (action 5) keeps the death motion, no fall landing, no OBJ_FALL", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 })
	local d = fall_def()
	d.motions[132] = { len = 60, loop_top = 60 }
	local o = BossObj.new(d)
	local falls = 0
	o.on_fall = function() falls = falls + 1 end
	o.pos.y = -358.5
	BossObj.motion_start(o, 4, 0)
	BossObj.sysjump(o, 0)
	for _ = 1, 5 do BossObj.tick(o, 1, w) end
	BossObj.motion_start(o, 132, 0) -- his "dead" act: 132 in the air, then obj_fly(0 vector, k 0)
	BossObj.fly(o, 0, 0, 0, 1, 0)
	local y = o.pos.y
	for _ = 1, 80 do BossObj.tick(o, 1, w) end
	check.eq(o.motion.slot, 132, "death motion kept")
	check.eq(o.fall, nil, "the fall action left")
	check.eq(falls, 0)
	check.near(o.pos.y, y, 1e-6, "the fly step (EXE, k 0, no wish): he stays")
end)

check.run("fix 1: attached (obj+0x6A0, EXE) or flag 0: no takeoff and no landing", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 })
	local o = BossObj.new(fall_def())
	local falls = 0
	o.on_fall = function() falls = falls + 1 end
	BossObj.motion_start(o, 0, 0)
	o.attach = { 1 }
	o.pos.y = -300
	BossObj.tick(o, 1, w)
	check.eq(falls, 0, "attached: no OBJ_FALL")
	o.attach = nil
	BossObj.set_flag(o, 0)
	o.pos.y = -300
	BossObj.tick(o, 1, w)
	check.eq(falls, 0, "flag 0: no OBJ_FALL")
	BossObj.reset_flag(o, 0)
	o.pos.y = -50
	BossObj.sysjump(o, 0)
	o.attach = { 1 }
	for _ = 1, 40 do BossObj.tick(o, 1, w) end
	check.eq(o.fall ~= nil, true, "attached: no landing")
end)

check.run("fix 1: only range 3 blocks the landing (EXE bit 5); 24 / 30 hold the y but not the landing", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 })
	local d = fall_def()
	d.motions[30] = { len = 60, loop_top = 60, rg = { { 24, 0, -1 } } }
	local o = BossObj.new(d)
	o.pos.y = -20
	BossObj.motion_start(o, 4, 0)
	BossObj.sysjump(o, 0)
	for _ = 1, 15 do BossObj.tick(o, 1, w) end
	check.eq(o.fall, nil, "landed")
	o.pos.y = 5 -- just under the floor (pushed in): range 24 holds the y, the landing still happens
	BossObj.sysjump(o, 0)
	BossObj.motion_start(o, 30, 0)
	BossObj.tick(o, 1, w); BossObj.tick(o, 1, w)
	check.eq(o.fall, nil, "range 24: landed")
	o.pos.y = 5
	BossObj.sysjump(o, 0)
	BossObj.motion_start(o, 216, 0) -- range 3
	for _ = 1, 5 do BossObj.tick(o, 1, w) end
	check.eq(o.fall ~= nil, true, "range 3: no landing")
end)

check.run("fix 1: no floor under him: the fall lands on the last floor he stood on (GUESS guard)", function()
	local o = BossObj.new(fall_def())
	local w = slope_world(0)
	BossObj.motion_start(o, 0, 0)
	BossObj.tick(o, 1, w)
	o.pos.y = -200
	w = slope_world(0, true)
	BossObj.sysjump(o, 0)
	for _ = 1, 60 do BossObj.tick(o, 1, w) end
	check.near(o.pos.y, 0, 1e-6)
	check.eq(o.fall, nil)
end)

check.run("fix 1: a jump's air time running out mid-fall keeps obj_is_air true", function()
	local o = BossObj.new(fall_def())
	o.pos.y = -2000
	BossObj.sysjump(o, 0)
	o.air, o.air_t, o.jump = true, 3, { x = 0, z = 0 }
	for _ = 1, 5 do BossObj.tick(o, 1) end
	check.eq(o.air, true)
end)

check.run("fix 1: attach (EXE) ends when the other's capture motion has no range 13 (EXE, attach arg 4 bit 0)", function()
	local other = BossObj.new({ motions = { [253] = { len = 20, loop_top = 20, rg = { { 13, 0, 10 } } } } })
	BossObj.capture(other, 253, 0, 1)
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 })
	w.obj = function(h) if h == 77 then return other end end
	local o = BossObj.new(fall_def())
	BossObj.motion_start(o, 0, 0)
	o.attach = { 77, 16386, 1, 0, 0 }
	for _ = 1, 5 do BossObj.capture_tick(other); BossObj.tick(o, 1, w) end
	check.eq(o.attach ~= nil, true, "range 13 on: attached")
	for _ = 1, 10 do BossObj.capture_tick(other); BossObj.tick(o, 1, w) end
	check.eq(o.attach, nil, "range 13 over: detached")
	o.attach = { 77, 16386, 0, 0, 0 }
	BossObj.tick(o, 1, w)
	check.eq(o.attach ~= nil, true, "arg 4 bit 0 clear: no auto detach")
end)

-- plan 4 Task 4 fix round 2
check.run("fix 2: dying during the range-3 hang (ground state, 131) + obj_fly: he stays up (action 5 flags 0x102: no floor)", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 900 })
	local d = fall_def()
	d.motions[131] = { len = 60, loop_top = 60 }
	local o = BossObj.new(d)
	local falls = 0
	o.on_fall = function() falls = falls + 1 end
	BossObj.motion_start(o, 206, 0)
	for _ = 1, 11 do BossObj.tick(o, 1, w) end
	BossObj.motion_start(o, 216, 0)
	BossObj.tick(o, 1, w)
	check.eq(o.air, false, "the hang is a ground state")
	BossObj.motion_start(o, 131, 0)
	BossObj.fly(o, 0, 0, 0, 1, 0)
	for _ = 1, 30 do BossObj.tick(o, 1, w) end
	check.near(o.pos.y, -358.5, 1e-3, "stays up")
	check.eq(o.motion.slot, 131)
	check.eq(falls, 0)
end)

