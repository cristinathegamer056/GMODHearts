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

-- ---------------------------------------------------------------- KH2's own start scene (Data Axel plan Task 20; a made-up event: tests/lib/startcam.lua)
local scene = require("lib.startcam")
local EvCam = require("kh2sora.core.evcam")
local function kh2(now, o) o = o or {}; o.len, o.cut = 5, true; return inp(now, o) end

check.run("the length: the scene's own (300 GFR); without one, a build from before, the script's wait", function()
	check.near(I.len(scene()), 5, 1e-9); check.near(I.len(nil), 230 / 60, 1e-9)
end)

check.run("KH2's scene begins and ends with a cut and lasts its own length; a press gives the view back in 0.2 s as before", function()
	local st = I.new()
	check.eq(step(st, kh2(100)), 1, "at once"); check.eq(run(st, 100.02, 104.99, { len = 5, cut = true }), 1)
	check.eq(step(st, kh2(105)), 0); check.eq(st.state, "done")
	st = I.new(); step(st, kh2(100)); step(st, kh2(101, { press = true }))
	local w = step(st, kh2(101.1)); check.eq(w > 0 and w < 1, true); check.eq(step(st, kh2(101.21)), 0)
	st = I.new(); check.eq(step(st, kh2(103.6)), 0, "too little left")
end)

check.run("the room is still being built as KH2's scene begins: black until it is there, then out of black; at most LOAD; not after a skip, not for our own shot", function()
	local st = I.new()
	check.eq(step(st, kh2(100, { loads = true })), 1, "the scene runs under it"); check.eq(I.black(st, 100), 1)
	run(st, 100.02, 100.6, { len = 5, cut = true, loads = true }); check.eq(I.black(st, 100.6), 1)
	step(st, kh2(100.62)); check.near(I.black(st, 100.6 + 16 / 60), 0.5, 0.03); check.eq(I.black(st, 100.6 + 31.5 / 60), 0)
	st = I.new(); run(st, 100, 100 + I.LOAD + 0.6, { len = 5, cut = true, loads = true }); check.eq(I.black(st, 100 + I.LOAD + 0.6), 0, "it never comes: the map")
	st = I.new(); step(st, kh2(100, { loads = true })); step(st, kh2(100.1, { loads = true, press = true })); step(st, kh2(100.12, { loads = true })); check.eq(I.black(st, 100.12), 0, "skipped")
	st = I.new(); step(st, inp(100, { loads = true })); check.eq(I.black(st, 100), 0, "our own shot")
end)

check.run("a menu still open as KH2's scene begins: black until it closes, then the scene comes out of black wherever it is; never a hard cut", function()
	local function black(st, now) return I.black(st, now) end
	local st = I.new()
	check.eq(step(st, kh2(100, { busy = true })), 0); check.eq(black(st, 100), 1); check.eq(st.dark, true)
	run(st, 100.02, 102, { len = 5, cut = true, busy = true }); check.eq(black(st, 102), 1)
	check.eq(step(st, kh2(102.1)), 1); check.eq(st.dark, nil); check.eq(black(st, 102.1), 1, "its first picture"); check.near(black(st, 102.1 + 16 / 60), 0.5, 1e-6); check.eq(black(st, 102.1 + 31.5 / 60), 0)
	-- on time: the room's own 30 GFR, black before the first moment too
	st = I.new(); step(st, kh2(99.9)); check.eq(black(st, 99.95), 1); check.eq(black(st, 100.03), 1); check.near(black(st, 100 + 16 / 60), 0.5, 1e-6)
	-- too late for the scene: his own view comes out of black
	st = I.new(); run(st, 100, 103.4, { len = 5, cut = true, busy = true }); check.eq(black(st, 103.4), 1)
	check.eq(step(st, kh2(103.6, { busy = true })), 0); check.eq(st.state, "done"); check.eq(st.dark, nil); check.eq(black(st, 103.6), 1); check.near(black(st, 103.6 + 16 / 60), 0.5, 1e-6)
	-- not for whom nothing is to be seen; gone at once with the reason for it
	for _, o in ipairs({ { want = false }, { ok = false }, { boss = false } }) do
		o.busy = true; st = I.new(); step(st, kh2(100, o)); check.eq(black(st, 100), 0)
		st = I.new(); step(st, kh2(100, { busy = true })); check.eq(black(st, 100), 1); step(st, kh2(100.1, o)); check.eq(black(st, 100.1), 0)
	end
	st = I.new(); step(st, kh2(100, { busy = true })); step(st, inp(100.1, { t0 = 0 })); check.eq(black(st, 100.1), 0, "out")
	st = I.new(); step(st, inp(100, { busy = true })); check.eq(black(st, 100), 0, "our own shot: as before")
	for _, o in ipairs({ { press = true }, { busy = true } }) do st = I.new(); step(st, kh2(100)); step(st, kh2(100.1)); step(st, kh2(100.2, o)); check.eq(black(st, 100.2), 0, "skipped, or a menu opened") end
	step(st, kh2(200, { t0 = 200, busy = true })); check.eq(black(st, 200), 1, "the next fight")
end)

check.run("cuts are cuts: each picture belongs to one shot at any frame rate, and none of the next shot before the black", function()
	local s, seen = scene(), {}
	local CUTS = { 78, 118, 156, 200, 242 }
	for g = 0, 281.9, 0.01 do
		local n = 1
		for _, c in ipairs(CUTS) do if g >= c then n = n + 1 end end
		local c = I.clock(s, g)
		local x = EvCam.at(s, c)[1]
		local near = false
		for _, k in ipairs(CUTS) do if g >= k and g < k + 0.12 then near = true end end -- (a tick of the file late at most)
		if n > 1 and not near then check.eq(x, n * 100, "at " .. g) elseif n > 1 then check.eq(x == n * 100 or x == (n - 1) * 100, true) end
		if n == 1 then check.eq(x >= 100 and x <= 110, true) end
		seen[I.part(s, c)] = true
	end
	local k = 0; for _ in pairs(seen) do k = k + 1 end
	check.eq(k, 6, "six shots, the 17 ticks of the first one's line are none")
	check.near(EvCam.at(s, I.clock(s, (108.5 + 1) * 60 / 512))[1], 105, 1e-6, "a short line is a line")
end)

check.run("the end: from 282 on it goes over to the player's own camera, at rest at both ends (EXE)", function()
	local s = scene()
	check.eq(I.home(s, 100), 0); check.eq(I.home(s, 282), 0); check.near(I.home(s, 291), 0.5, 1e-9); check.near(I.home(s, 286.5), 0.15625, 1e-9); check.eq(I.home(s, 300), 1); check.eq(I.home(s, 310), 1)
	check.near(I.clock(s, 299), 282, 1e-9, "the event's picture stands still meanwhile")
	s.home = nil; check.eq(I.home(s, 299), 0)
end)

check.run("the screen: black for 2 GFR, white for 2, then away in 6 (EXE, FOOTAGE AP)", function()
	local s = scene()
	for _, c in ipairs({ 78, 200, 242 }) do
		check.eq((I.fade(s, c - 0.01)), 0)
		for _, g in ipairs({ 0, 1, 1.99 }) do local a, dark = I.fade(s, c + g); check.eq(a, 1); check.eq(dark, true, "black") end
		for _, g in ipairs({ 2, 3, 3.99 }) do local a, dark = I.fade(s, c + g); check.eq(a, 1); check.eq(dark, false, "white") end
		local last = 1
		for g = 4, 8 do local a, dark = I.fade(s, c + g); check.eq(a < last and a > 0, true, g); check.eq(dark, false); last = a end
		check.eq((I.fade(s, c + 9)), 0)
	end
end)

check.run("the trail: from 280 to just past the end", function()
	local s = scene()
	check.eq(I.trail(s, 279), 0); check.eq(I.trail(s, 285) > 0.3, true); check.eq(I.trail(s, 300) > 0, true); check.eq(I.trail(s, 304), 0)
	s.smear = nil; check.eq(I.trail(s, 290), 0)
	-- the effect is the same bytes in all three missions (DATA `miss`), so it lasts as long whatever scene it began in: Sephiroth's from 240, two before the end of 242 (FOOTAGE P3: gone by 259)
	s.smear, s.len = 240, 242
	check.eq(I.trail(s, 239), 0); check.near(I.trail(s, 241), 0.5, 1e-9); check.near(I.trail(s, 250), 0.5, 1e-9, "well past the scene's end"); check.eq(I.trail(s, 264), 0)
end)

check.run("the places: 350 cm from him, facing him, 72 cm apart, the caller in the middle, 1, 4 and 8 of them, wherever he looks", function()
	for _, at in ipairs({ { 165, 185 }, { 170, 180 } }) do
		for _, dir in ipairs({ 0, 1.1, -2.7, math.pi }) do
			local l = I.spots(at, dir)
			check.eq(#l >= 9, true)
			local bx, bz = -at[1] * math.sin(dir), -at[1] * math.cos(dir)
			check.near(l[1].x, at[2] * math.sin(dir), 1e-9); check.near(l[1].z, at[2] * math.cos(dir), 1e-9, "the caller: on the line through the middle")
			for i, s in ipairs(l) do
				check.near(math.sqrt((s.x - bx) ^ 2 + (s.z - bz) ^ 2), 350, 1e-9)
				local ax, az = s.x + 350 * math.sin(s.yaw), s.z + 350 * math.cos(s.yaw)
				check.near(ax, bx, 1e-6); check.near(az, bz, 1e-6, "faces him")
				local least = math.huge
				for j, o in ipairs(l) do if j ~= i then least = math.min(least, math.sqrt((s.x - o.x) ^ 2 + (s.z - o.z) ^ 2)) end end
				check.near(least, 72, 1e-6)
				if i <= 8 then check.eq(math.sqrt(s.x ^ 2 + s.z ^ 2) < 300, true, "well inside his ring") end
			end
		end
	end
end)

check.run("what a client is told in one value: the length, and where KH2's shots stand when he was moved; a value of another fight is none", function()
	local r = I.read(I.text(123.25, 5, { 10.5, -20, 3 }, 91.5), 123.25)
	check.near(r.len, 5, 1e-6); check.near(r.at[1], 10.5, 1e-3); check.near(r.at[2], -20, 1e-3); check.near(r.at[3], 3, 1e-3); check.near(r.yaw, 91.5, 1e-3)
	r = I.read(I.text(123.25, 5), 123.25); check.near(r.len, 5, 1e-6); check.eq(r.at, nil, "nobody moved him")
	for _, s in ipairs({ "", "x", I.text(80, 5, { 1, 2, 3 }, 4) }) do r = I.read(s, 123.25); check.near(r.len, 230 / 60, 1e-9); check.eq(r.at, nil) end
	check.near(I.read(nil, 0).len, 230 / 60, 1e-9)
end)

check.run("its way out of black is the footage's (AP: brightness 15 = black, 120 = the whole picture)", function()
	local st = I.new(); step(st, kh2(100))
	for g, y in pairs({ [5] = 29, [10] = 46, [17] = 72, [24] = 97 }) do check.near(1 - I.black(st, 100 + g / 60), (y - 15) / 105, 0.02, "GFR " .. g) end
end)

-- DATA HB01_MS601.bar: his start scene's second cut (162 -> 163) has curves 1 and 2 on it, not 0: a KH2 frame (9 ticks) is still no flight across the room
local function seph()
	local function one(v) return { { 0, 1, v, 0, 0 } } end
	return { len = 242, smear = 240, on = {}, fades = {}, shots = { { 0, 260, {
		{ { 0, 1, 100, 0, 0 }, { 682, 0, 100, 0, 0 }, { 691, 1, 200, 0, 0 }, { 1382, 1, 200, 400, 400 }, { 1391, 2, 1000, 0, 0 }, { 2218, 1, 1000, 0, 0 } },
		{ { 0, 1, 100, 0, 0 }, { 682, 0, 100, 0, 0 }, { 691, 1, 200, 0, 0 }, { 1382, 1, 200, 0, 0 }, { 1391, 1, 1000, 0, 0 }, { 2218, 1, 1000, 0, 0 } },
		one(100), one(0), one(100), one(0), one(0), one(41.5) } } } }
end
check.run("a cut on a line of one KH2 frame: no picture from the middle of the room at any frame rate, and the shot after it is a shot of its own", function()
	local s, parts, n = seph(), {}, 0
	for g = 0, 241.99, 0.01 do
		local c = I.clock(s, g)
		local v = EvCam.at(s, c)
		parts[I.part(s, c)] = true
		check.eq(v[1] == 100 or v[1] == 200 or v[1] > 880, true, ("%.2f: %.1f"):format(g, v[1]))
		if v[1] > 200.1 and v[1] < 999.9 then n = n + 1 end
		if g < 162.9 then check.eq(v[1] <= 200, true, g) elseif g >= 163.2 then check.near(v[1], 1000, 1e-6, g) end
	end
	check.eq(n > 0 and n < 30, true, "KH2's own picture of its frame 163, already near the new shot: " .. n)
	local k = 0; for _ in pairs(parts) do k = k + 1 end
	check.eq(k, 3, "three shots")
end)

check.run("his real start scene, when KH2SORA_SEPH_GEN names a gen/boss_sephiroth.lua: three shots, no picture between two of them", function()
	local path = os.getenv("KH2SORA_SEPH_GEN")
	if not path then print("SKIP KH2SORA_SEPH_GEN not set") return end
	local s, last, parts = dofile(path).start, nil, {}
	check.eq(s.len, 242); check.eq(s.smear, 240); check.eq(s.home, nil)
	for g = 0, 241.99, 0.05 do
		local c = I.clock(s, g); local v, p = EvCam.at(s, c), I.part(s, c)
		if last and p == last[1] then
			local d = math.sqrt((v[1] - last[2][1]) ^ 2 + (v[2] - last[2][2]) ^ 2 + (v[3] - last[2][3]) ^ 2)
			check.eq(d < 20 or g > 162.99 and g < 163.01, true, ("%.2f: %.0f cm in one shot"):format(g, d)) -- (the one picture of KH2's frame 163: nearly there)
		elseif not last or p ~= last[1] then parts[#parts + 1] = p end
		last = { p, v }
	end
	check.eq(#parts, 3)
end)
