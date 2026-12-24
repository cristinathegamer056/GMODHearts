-- The boss object (core/bossobj.lua): motion time, direction, flags, movement. Values from the PC exe
-- (our notes section 5); motion lengths come from a fake def (no KH2 data).
local check = require("lib.check")
local BossObj = require("kh2sora.core.bossobj")

local PI = 3.1415927410125732
local EPS = 1e-5

check.run("motion_is_end after len GFR, for that one frame", function()
	local o = BossObj.new({ motions = { [5] = { len = 10, loop_top = 4 } } })
	BossObj.motion_start(o, 5, 0)
	local first
	for f = 1, 12 do
		BossObj.tick(o, 1)
		if o.motion.ended and not first then first = f end
	end
	check.eq(first, 9, "first end frame") -- 0 -> 2 on the first step
	BossObj.motion_start(o, 5, 0)
	for _ = 1, 9 do BossObj.tick(o, 1) end
	check.eq(o.motion.ended, true, "ended at len")
	check.near(o.motion.t, 4, EPS, "wrapped to loop_top")
	BossObj.tick(o, 1)
	check.eq(o.motion.ended, false, "only one frame")
end)

check.run("a blend above 2 runs from 2 to the blend before the motion's own time", function()
	local o = BossObj.new({ motions = { [7] = { len = 10, loop_top = 0 } } })
	BossObj.motion_start(o, 7, 8, 0)
	check.near(o.motion.t, 2, EPS, "blend counter starts at 2")
	local first
	for f = 1, 30 do
		BossObj.tick(o, 1)
		if o.motion.ended and not first then first = f end
	end
	check.eq(first, 15, "6 blend frames + 9") -- blend 2 -> 8 in 6, then 0 -> 2 .. 10 in 9
end)

check.run("a pushed motion starts when the current one ends", function()
	local o = BossObj.new({ motions = { [1] = { len = 4 }, [2] = { len = 50 } } })
	BossObj.motion_start(o, 1, 0)
	BossObj.motion_push(o, 2, 0)
	for _ = 1, 3 do BossObj.tick(o, 1) end
	check.eq(o.motion.slot, 2, "next slot")
	check.eq(o.motion.ended, true)
	check.near(o.motion.len, 50, EPS)
end)

check.run("a slot without a length gets the default (GUESS 60)", function()
	local o = BossObj.new({})
	check.eq((BossObj.motion_len(o, 33)), 60)
end)

check.run("set_dir / turn_dir clamp to the traced turn speed (rate x 2, no frametime)", function()
	local o = BossObj.new({ turn_speed = 0.1 })
	BossObj.set_dir(o, 0, 0, 1) -- facing +z: yaw 0
	check.near(o.dir, 0, EPS)
	check.eq(BossObj.turn_dir(o, 1, 0, 0), true, "still turning") -- +x = yaw pi/2
	check.near(o.dir, 0.2, EPS, "own rate 0.1 x 2")
	check.eq(BossObj.turn_dir(o, 1, 0, 0.5), true)
	check.near(o.dir, 1.2, EPS, "rate 0.5 x 2")
	check.eq(BossObj.turn_dir(o, 1, 0, 0.5), false, "reached")
	check.near(o.dir, PI / 2, EPS)
	check.eq(BossObj.turn_dir(o, -1, 0, 1), true, "the short way round") -- pi/2 -> -pi/2 by +-2
	check.near(math.abs(o.dir - PI / 2), 2, EPS)
	check.near(o.dirv[1], math.sin(o.dir), EPS, "dir vector x = sin yaw")
	check.near(o.dirv[3], math.cos(o.dir), EPS, "dir vector z = cos yaw")
end)

check.run("set_xyzrot: rotation mode, yaw = the y angle, turn_dir does nothing", function()
	local o = BossObj.new({})
	BossObj.set_xyzrot(o, 0.3, 1.0, 0.2)
	check.near(o.dir, 1.0, EPS)
	check.eq(BossObj.turn_dir(o, 1, 0, 1), false)
	check.near(o.dir, 1.0, EPS)
end)

check.run("flags: set / reset / check, bit n of word n >> 5", function()
	local o = BossObj.new({})
	BossObj.set_flag(o, 3); BossObj.set_flag(o, 40)
	check.eq(BossObj.check_flag(o, 3), true)
	check.eq(BossObj.check_flag(o, 40), true)
	check.eq(o.flags[1], 2 ^ 8, "word 1 bit 8")
	BossObj.reset_flag(o, 3)
	check.eq(BossObj.check_flag(o, 3), false)
	check.eq(BossObj.check_flag(o, 40), true)
end)

check.run("tick applies the move request through world.move, for one frame", function()
	local o = BossObj.new({ pos = { 100, 0, 0 } })
	local seen
	local world = { move = function(ob, dx, dy, dz) seen = { dx, dy, dz }; return ob.pos.x + dx, 0, math.min(ob.pos.z + dz, 5) end }
	o.move_req = { x = 0, y = 0, z = 1, speed = 8 }
	BossObj.tick(o, 1, world)
	check.near(seen[3], 8, EPS, "asked dz")
	check.near(o.pos.z, 5, EPS, "the world clamped it")
	check.near(o.moved[3], 5, EPS, "moved = what really happened")
	check.near(o.wish_move[3], 8, EPS)
	BossObj.tick(o, 1, world)
	check.near(seen[3], 0, EPS, "the request lasted one frame")
end)

check.run("fade runs over its frames", function()
	local o = BossObj.new({})
	o.fade = { from = 1, to = 0, frames = 4, t = 0 }
	BossObj.tick(o, 1); BossObj.tick(o, 1)
	check.near(o.alpha, 0.5, EPS)
	BossObj.tick(o, 1); BossObj.tick(o, 1)
	check.near(o.alpha, 0, EPS)
end)

-- plan 3 Task 3 (carry 6): a slot in neither motion set (Roxas' 44 / 45). EXE finds no motion (hooked set, then
-- the base), EXE then clears the motion pointer (+0x18) and fails, so EXE keeps the old slot (+0x28) and
-- the tick EXE returns at once: the motion stops where it was and never ends.
check.run("a slot in neither set stops the motion where it is (EXE)", function()
	local o = BossObj.new({ motions = { [0] = { len = 10, loop_top = 0 } }, motions_exact = true })
	BossObj.motion_start(o, 0, 0)
	for _ = 1, 4 do BossObj.tick(o, 1) end
	local t = o.motion.t
	BossObj.motion_start(o, 44, 0)
	check.eq(o.motion.slot, 0, "the slot stays")
	check.eq(o.motion.none, true)
	for _ = 1, 30 do BossObj.tick(o, 1) end
	check.near(o.motion.t, t, EPS, "no time")
	check.eq(o.motion.ended, false, "never ends")
	BossObj.motion_start(o, 0, 0)
	check.eq(o.motion.none, false, "a real slot plays again")
	-- a def without exact motions (the test boss) keeps the GUESS default length
	local p = BossObj.new({ motions = {} })
	BossObj.motion_start(p, 44, 0)
	check.eq(p.motion.slot, 44); check.eq(p.motion.none, false); check.eq(p.motion.len, 60)
end)

-- plan 4 Task 2 (fix round 1): KH2's action velocity (obj+0x20). set_movement (EXE) only writes the
-- steering wish (obj+0x10 dir, +0x1C speed). On the floor he is in action 0 (landing EXE, obj_idle EXE(.., 0)),
-- whose step EXE (every 2 GFR, EXE) sets v = unit(dir) x speed at once, or 0 with no wish: no easing,
-- no glide-out. The object class's vtable +0x10 (EXE, every update EXE, before the act runner and the
-- mover) zeroes obj+0x10..0x1F: the wish lasts one frame. The fall action 1 (EXE) eases with 0.9 / 0.95.
local function slide(o, n, speed, world)
	for _ = 1, n do
		o.movement = { x = 0, y = 0, z = 1, speed = speed or 30 }
		BossObj.tick(o, 1, world)
	end
end

check.run("Task 2: set_movement alone (move_req nil) moves him (the ipairs nil-stop regression)", function()
	local o = BossObj.new({})
	o.movement = { x = 0, y = 0, z = 1, speed = 30 }
	BossObj.tick(o, 1)
	check.near(o.pos.z, 30, EPS, "action 0: the wish's speed at once")
	check.near(o.moved[3], 30, EPS, "moved includes the step")
	check.near(o.wish_move[3], 30, EPS, "wish includes the step")
	check.eq(o.movement, nil, "the wish lasts one frame")
end)

check.run("Task 2: action 0: v = dir x speed at once, no easing; move_request stays direct on top", function()
	local o = BossObj.new({})
	slide(o, 20)
	check.near(o.pos.z, 600, 1e-4, "30 cm/GFR from the first frame")
	check.near(o.vel[2], 30, EPS); check.near(o.vel[1], 0, EPS)
	o.move_req = { x = 1, y = 0, z = 0, speed = 4 }
	local x0 = o.pos.x
	BossObj.tick(o, 1)
	check.near(o.pos.x - x0, 4, EPS, "move_request: no inertia")
end)

check.run("Task 2: release: the next step zeroes it (no glide-out); between steps the last step holds (2-GFR lag)", function()
	local o = BossObj.new({})
	slide(o, 20) -- steps at frames 1, 3, .. 19
	local z = o.pos.z
	BossObj.tick(o, 1) -- frame 21: a step with no wish
	check.near(o.pos.z - z, 0, EPS, "stopped at the step")
	check.near(o.vel[2], 0, EPS, "EXE: obj+0x20 = 0")
	local p = BossObj.new({})
	slide(p, 21) -- the last step (frame 21) had the wish
	z = p.pos.z
	BossObj.tick(p, 1) -- frame 22: no step, the last one holds
	check.near(p.pos.z - z, 30, EPS, "one lag frame")
	z = p.pos.z
	BossObj.tick(p, 1)
	check.near(p.pos.z - z, 0, EPS, "then stopped")
end)

check.run("Task 2: no leak: a wish sent once is gone after the mover; nothing over 2 cm/GFR after the lag frame", function()
	local o = BossObj.new({})
	slide(o, 29)
	check.eq(o.movement, nil)
	for f = 1, 200 do
		local z = o.pos.z
		BossObj.tick(o, 1)
		check.eq(f <= 1 or o.pos.z - z <= 2, true, "frame " .. f .. " after the slide")
	end
end)

check.run("Task 2: speed over 100 (EXE): the step every frame, no lag on release", function()
	local o = BossObj.new({})
	slide(o, 2, 150)
	check.near(o.pos.z, 300, 1e-4)
	local z = o.pos.z
	BossObj.tick(o, 1)
	check.near(o.pos.z - z, 0, EPS, "the forced step left the timer at 0: the next frame steps")
end)

check.run("Task 2: a slide into the ring wall: moved < 0.5 wish (his script's blocked test)", function()
	local Ring = require("kh2sora.core.ring")
	local world = Ring.world({ x = 0, y = 0, z = 0, r = 200 }) -- GMod units: 508 cm
	local o = BossObj.new({ pos = { 0, 0, 400 } })
	local blocked
	for f = 1, 60 do
		slide(o, 1, 30, world)
		if math.abs(o.moved[3]) < 0.5 * math.abs(o.wish_move[3]) then blocked = f; break end
	end
	check.eq(blocked ~= nil, true, "the wall stops him and the rule fires")
	check.eq(o.wish_move[3] > 0, true, "the wish holds the step")
end)

check.run("Task 2: the fall action 1 step (EXE, kept for Task 4): 0.9 / 0.95 easing", function()
	local o = BossObj.new({})
	o.movement = { x = 0, y = 0, z = 1, speed = 30 }
	local v = BossObj.fall_step(o)
	check.near(v[3], 3.0, EPS, "from rest: 30 x 0.1")
	for _ = 1, 9 do BossObj.fall_step(o) end
	check.near(o.vel[2], 30 * (1 - 0.9 ^ 10), 1e-4, "19.54 after 10 steps")
	o.movement = nil
	local v0 = o.vel[2]
	BossObj.fall_step(o)
	check.near(o.vel[2], v0 * 0.95, 1e-4, "no wish: x 0.95")
end)

check.run("Task 2: the hop starts the shared velocity from its start vector; landing stops it within one step", function()
	local o = BossObj.new({})
	BossObj.hop(o, 1, 50, 0, 10, 10, 0.9) -- 10 cm/GFR along +x
	check.near(o.vel[1], 10, EPS, "EXE: obj+0xE0 -> obj+0x20")
	BossObj.tick(o, 1)
	check.near(o.vel[1], 9, 1e-4, "no wish: x k2")
	local landed
	for f = 1, 40 do
		BossObj.tick(o, 1)
		if not o.hop then landed = f; break end
	end
	check.eq(landed ~= nil, true, "landed")
	check.eq(o.act_tmr, 0, "EXE(.., 0): action 0, timer obj+0xBA8 = 0")
	local x = o.pos.x
	BossObj.tick(o, 1)
	check.near(o.vel[1], 0, EPS, "action 0's first step with no wish zeroes obj+0x20")
	check.near(o.pos.x - x, 0, EPS, "stopped")
end)

check.run("a fade: both ways from the other end, one frame at least; the clients' rule gives the same at every frame; never unseen for ever", function()
	local BossDraw = require("kh2sora.core.bossdraw")
	for _, c in ipairs({ { 0, 10 }, { 1, 10 }, { 0, 30 }, { 0, 0 } }) do
		local o, q = BossObj.new({ motions = {} }), {}
		BossObj.fade(o, c[1], c[2])
		for g = 1, 35 do
			BossObj.move(o, 1)
			BossDraw.fades(q, 100, BossDraw.fade_code(c[1], o.faded.frames))
			check.near(BossDraw.alpha(q, 100 + g / 60), o.alpha, 1e-6, c[1] .. " in " .. c[2] .. " frame " .. g)
		end
		check.eq(o.alpha, c[1])
	end
	local o, n = BossObj.new({ motions = {} }), 0
	BossObj.fade(o, 0, 10)
	repeat BossObj.move(o, 1); n = n + 1 until o.alpha == 1 or n > 400
	check.eq(n, 10 + BossObj.HIDDEN_MAX + 1 + 10, "back after 5 s")
	o = BossObj.new({ motions = {} }); o.left = true; BossObj.fade(o, 0, 0)
	for _ = 1, 400 do BossObj.move(o, 1) end
	check.eq(o.alpha, 0, "gone for good is gone")
end)
