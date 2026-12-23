-- Tests for core/actorclock.lua (summon plan task 2; plan 3 Task 3 adds a speed and a start frame for the boss): an
-- actor's frame from server time, and the sync probe's sampling.
local check = require("lib.check")
local Clock = require("kh2sora.core.actorclock")

check.run("test_actorclock_once", function()
	check.near(Clock.frame(11, 10, 120), 60, 1e-9, "+1 s")
	check.eq(Clock.frame(15, 10, 120), 120, "+5 s: held at the end")
end)

check.run("test_actorclock_loop", function()
	check.near(Clock.frame(10 + 100 / 60, 10, 80, 20), 40, 1e-6, "GFR 100: 80 -> 20, then 20 on")
	check.near(Clock.frame(10 + 50 / 60, 10, 80, 20), 50, 1e-6, "first pass")
	check.near(Clock.frame(10 + 290 / 60, 10, 80, 20), 50, 1e-6, "many loops: 80 + 3 x 60 + 30")
	check.near(Clock.frame(10 + 130 / 60, 10, 120, 0), 10, 1e-6, "a whole loop")
end)

check.run("test_actorclock_before_start", function()
	check.eq(Clock.frame(9, 10, 120), 0)
	check.eq(Clock.frame(9, 10, 80, 20), 0)
end)

check.run("test_actorclock_bad_loop_holds", function()
	check.eq(Clock.frame(100, 10, 80, 80), 80, "a loop of no length is no loop")
end)

check.run("test_actorclock_pick", function()
	local old, new = { slot = 0, start = 5 }, { slot = 161, start = 10 }
	check.eq(Clock.pick(new, old, 9.95), old, "still the old motion")
	check.eq(Clock.pick(new, old, 10), new, "from its start on")
	check.eq(Clock.pick(new, nil, 9.95), new, "a late client has no old one")
end)

check.run("test_actorclock_mark", function()
	check.eq(Clock.mark(10.49, 10.51, 0.5), 10.5, "crossed")
	check.eq(Clock.mark(10.49, 10.5, 0.5), 10.5, "reached exactly")
	check.eq(Clock.mark(10.5, 10.52, 0.5), nil, "logged by the frame before")
	check.eq(Clock.mark(10.51, 10.53, 0.5), nil, "none")
	check.eq(Clock.mark(10.4, 11.6, 0.5), nil, "a hitch over two marks: no sample")
end)

check.run("test_actorclock_mix", function()
	check.near(Clock.mix(100, 103, 10.49, 10.52, 10.5), 101, 1e-6)
	check.eq(Clock.mix(7, 9, 10, 10, 10), 9, "no time between")
end)

-- the drawn frame at the mark, from the frame on screen dt seconds later
check.run("test_actorclock_back", function()
	check.near(Clock.back(30, 1 / 60, 80, 20), 29, 1e-9)
	check.near(Clock.back(20.4, 1 / 60, 80, 20, 100), 79.4, 1e-6, "over the loop seam")
	check.near(Clock.back(20.4, 1 / 60, 80, 20, 20.4), 19.4, 1e-6, "first pass: no seam")
	check.near(Clock.back(0.4, 1 / 60, 80, 20, 0.4), 0, 1e-6, "not before the start")
end)

-- plan 3 Task 3: the boss's motion runs at the script's speed (motion_speed) from the frame the server had at t_start
check.run("test_actorclock_speed_and_start_frame", function()
	check.near(Clock.frame(11, 10, 120, 0, 0.5), 30, 1e-9, "half speed: 1 s = 30 GFR")
	check.near(Clock.frame(11, 10, 120, 0, 1, 40), 100, 1e-9, "from frame 40")
	check.near(Clock.frame(11, 10, 80, 20, 1, 40), 40, 1e-6, "from 40 + 60 = 100 -> 80 -> 20 + 20")
	check.eq(Clock.frame(20, 10, 120, 0, 0, 37), 37, "speed 0 holds the frame")
	check.eq(Clock.frame(9, 10, 120, 0, 1, 37), 37, "before the start: the start frame")
	check.eq(Clock.frame(20, 10, 58, 58, 1, 50), 58, "no loop (loop_top = len): held at the end")
end)

-- plan 3 Task 3 fix round 1: a list of records, oldest first
check.run("test_actorclock_pick_list", function()
	local a, b, c = { start = 5 }, { start = 10 }, { start = 10 + 1 / 60 }
	check.eq(Clock.pick_list({ a, b, c }, 9.9), a, "before both new starts: the old one")
	check.eq(Clock.pick_list({ a, b, c }, 10.01), b)
	check.eq(Clock.pick_list({ a, b, c }, 10.5), c)
	check.eq(Clock.pick_list({ b, c }, 9), b, "a late client: the oldest it has")
end)
