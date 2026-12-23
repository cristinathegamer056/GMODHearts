-- core/bossintro.lua: the fight's intro camera (D-BOSS-32): one shot of our own on the boss while his script waits. Pure.
local check = require("lib.check")
local I = require("kh2sora.core.bossintro")

local function inp(now, o)
	local r = { now = now, t0 = 100, want = true, ok = true, boss = true, busy = false, press = false, tap = false, hp = 100, bosshp = 1000 }
	for k, v in pairs(o or {}) do r[k] = v end
	return r
end
local frames = {} -- each player's own drawn frames: every step = his next one
local function step(st, i)
	frames[st] = (frames[st] or 0) + 1
	i.frame = frames[st]
	return I.step(st, i)
end
-- steps from `from` to `to` at 60 fps; returns the last weight
local function run(st, from, to, o)
	local w
	for k = 0, math.floor((to - from) * 60 + 0.5) do w = step(st, inp(from + k / 60, o)) end
	return w
end

check.run("the length is the script's wait: 230 frames", function() check.near(I.LEN, 230 / 60, 1e-9) end)

check.run("eases in, holds, eases out to exactly nothing at the wait's end", function()
	local st = I.new()
	check.near(step(st, inp(100)), 0, 1e-9, "starts from the normal camera")
	local last = 0
	for k = 1, 30 do
		local w = step(st, inp(100 + k / 60))
		check.eq(w >= last and w - last < 0.1, true, "smooth in"); last = w
	end
	check.near(run(st, 100.5, 102), 1, 1e-9, "full")
	check.eq(run(st, 102, 100 + I.LEN - 0.1) < 0.2, true, "nearly back")
	check.near(run(st, 100 + I.LEN - 0.1, 100 + I.LEN + 0.02), 0, 1e-9)
	check.eq(st.state, "done")
end)

check.run("server time: two players with different frame rates have the same weight at the same moment", function()
	local a, b = I.new(), I.new()
	run(a, 100, 103.5)
	for k = 0, 35 do step(b, inp(100 + k / 10)) end
	check.near(step(a, inp(103.5)), step(b, inp(103.5)), 1e-9)
end)

check.run("no start time (a watcher), switched off, or too late: never", function()
	check.eq(step(I.new(), inp(101, { t0 = 0 })), 0)
	local st = I.new()
	check.eq(run(st, 100, 101, { want = false }), 0)
	check.eq(run(I.new(), 100 + I.LEN - I.MIN + 0.1, 100 + I.LEN), 0)
	check.eq(run(I.new(), 500, 501), 0)
end)

check.run("each hard end is at once and for good; a new fight plays again", function()
	for _, o in ipairs({ { ok = false }, { boss = false }, { busy = true }, { want = false } }) do
		local st = I.new()
		check.near(run(st, 100, 102), 1, 1e-9)
		check.eq(step(st, inp(102.02, o)), 0, "at once")
		check.eq(step(st, inp(102.04)), 0, "not again")
		check.eq(step(st, inp(200, { t0 = 200 })), 0)
		check.eq(run(st, 200, 202, { t0 = 200 }) > 0.99, true, "the next fight")
	end
end)

check.run("the spawn menu still open at the start only delays it", function()
	local st = I.new()
	check.eq(run(st, 100, 100.5, { busy = true }), 0)
	check.eq(run(st, 100.5, 102), 1)
end)

check.run("a press skips for that player only, quickly but without a jump; a button held from before does not", function()
	local a, b = I.new(), I.new()
	run(a, 100, 102, { press = true })
	check.near(step(a, inp(102, { press = true })), 1, 1e-9, "held since before the start")
	step(a, inp(102.01)); step(b, inp(100)); run(b, 100, 102.01)
	local w = step(a, inp(102.02, { press = true }))
	check.eq(w > 0.8, true, "no jump")
	check.near(run(a, 102.03, 102.02 + I.SKIP + 0.02), 0, 1e-9, "gone")
	check.near(step(b, inp(102.4)), 1, 1e-9, "the other fighter keeps it")
end)

check.run("a hit on this fighter or on the boss (he may attack early) gives the view back", function()
	for _, o in ipairs({ { hp = 90 }, { bosshp = 900 } }) do
		local st = I.new()
		run(st, 100, 102)
		check.near(run(st, 102, 102 + I.SKIP + 0.05, o), 0, 1e-9)
	end
end)

check.run("the shot: in front of his face, off to one side, moving in, looking at his chest", function()
	local b = { x = 50, y = -20, z = 10, yaw = 90 }
	local d0
	for _, f in ipairs({ 0, 0.5, 1 }) do
		local e, l = I.shot(f, b)
		check.near(l.x, 50, 1e-9); check.near(l.y, -20, 1e-9); check.eq(l.z > 40, true)
		check.eq(e.y > -20 + 60, true, "in front (he faces +y)")
		check.eq(math.abs(e.x - 50) > 20, true, "not on his line: the fighter he faces is not in the way")
		check.eq(e.z > 10 + 20, true, "above the floor")
		local d = math.sqrt((e.x - l.x) ^ 2 + (e.y - l.y) ^ 2)
		if d0 then check.eq(d < d0, true, "moves in") end
		d0 = d
	end
end)

check.run("room: a wall pulls the eye in, never under MIN_DIST: then no intro", function()
	check.near(I.room(200, nil), 200, 1e-9)
	check.near(I.room(200, 0.5), 100 - I.WALL, 1e-9)
	check.eq(I.room(200, 0.2), nil)
end)

check.run("I1: the KH2 camera was away for some frames (vehicle, gun view, capture): the shot does not come back", function()
	local st = I.new()
	run(st, 100, 101.5)
	frames[st] = frames[st] + 10
	check.eq(step(st, inp(101.7)), 0, "not at full weight again")
	check.eq(run(st, 101.7, 103), 0, "for good")
	st = I.new()
	run(st, 100, 101.5)
	check.near(step(st, inp(101.9)), 1, 1e-9, "one long frame (a loading hitch) is no absence")
end)

check.run("I2: a tap (a menu row, a spell, a roll ..) skips like a press; one from before the start does not", function()
	local st = I.new()
	step(st, inp(100, { tap = true }))
	check.near(run(st, 100.02, 102), 1, 1e-9, "the start frame's tap")
	step(st, inp(102.02, { tap = true }))
	check.near(run(st, 102.03, 102.02 + I.SKIP + 0.02), 0, 1e-9)
end)

check.run("I2: which buttons are a tap: a fresh action button, not one held, not L1 / R2 / the sticks' clicks / moving", function()
	local A = 1 + 2 + 2048
	local st = {}
	check.eq(I.tap(st, 1, 0, 0, A), false, "held at the first look")
	check.eq(I.tap(st, 1, 0, 0, A), false)
	check.eq(I.tap(st, 0, 0, 0, A), false)
	check.eq(I.tap(st, 2048, 0, 0, A), true); check.eq(I.tap(st, 2048, 0, 0, A), false, "once")
	check.eq(I.tap(st, 8, 0, 0, A), false, "a move key")
	for _, b in ipairs({ 0x1, 0x2, 0x4, 0x8, 0x20, 0x1000, 0x2000, 0x4000, 0x8000 }) do
		check.eq(I.tap(st, 0, b, 0, A), true, "pad " .. b); I.tap(st, 0, 0, 0, A)
	end
	for _, b in ipairs({ 0x10, 0x40, 0x80, 0x100, 0x20000 }) do
		check.eq(I.tap(st, 0, b, 0, A), false, "no action: " .. b); I.tap(st, 0, 0, 0, A)
	end
	check.eq(I.tap(st, 0, 0, 0x8, A), true, "a short live press")
end)

check.run("M1: HP set by the spawn itself (down) in the first 0.3 s is no hit; HP going up never is", function()
	local st = I.new()
	step(st, inp(100)); step(st, inp(100.1, { hp = 60, bosshp = 500 }))
	check.near(run(st, 100.12, 102, { hp = 60, bosshp = 500 }), 1, 1e-9)
	check.near(run(st, 102, 102.5, { hp = 90, bosshp = 900 }), 1, 1e-9, "up")
	check.near(run(st, 102.5, 102.5 + I.SKIP + 0.05, { hp = 80, bosshp = 900 }), 0, 1e-9, "a real hit after it")
end)

check.run("M2: a new fight's start: a button held then is not fresh", function()
	local st = I.new()
	step(st, inp(50, { t0 = 0 }))
	check.near(run(st, 100, 102, { press = true }), 1, 1e-9)
end)
