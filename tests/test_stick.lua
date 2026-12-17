-- Tests for core/stick.lua (KH2 stick model) and the Task 9 rows of core/params.lua.
-- Port of the stick cases of Dusklight Hearts tests\test_kh2ctl.cpp (ground_moves, params_rows). Dusklight
-- feeds a stick MAGNITUDE (stickRaw 0..1); here a magnitude r on one axis is Stick.read(0, r) (stick up), which is
-- the same thing on an axis (per-axis and radial dead zones agree there). Expected values are Dusklight's per TP tick
-- (= 2 GFR = one KH2 physics step): speed per tick = Stick.speed(s) * 2.
-- The other test_kh2ctl.cpp cases (turning, slope, jump, short hop, walk-off, roll, swings, air combo, take-over) are
-- locomotion, not the stick: they belong to Task 10 (core/loco.lua).
local check = require("lib.check")
local Stick = require("kh2sora.core.stick")
local Params = require("kh2sora.core.params")

local PI = math.pi
local STEP = 2 -- GFR per KH2 physics step (= one Dusklight tick)

local function tick_speed(x, y)
	return Stick.speed(Stick.read(x, y)) * STEP
end

-- ---- ported from test_kh2ctl.cpp ground_moves ----
check.run("kh2ctl: full stick = run 16 a tick", function()
	local s = Stick.read(0, 1.0)
	check.eq(s.run, true)
	check.eq(s.walk, false)
	check.near(tick_speed(0, 1.0), 16.0, 1e-3)
end)

check.run("kh2ctl: 0.62 (below 0.8 after the dead zone) = walk 4 a tick", function()
	local s = Stick.read(0, 0.62)
	check.eq(s.walk, true)
	check.eq(s.run, false)
	check.near(tick_speed(0, 0.62), 4.0, 1e-3)
end)

check.run("kh2ctl: 0.3 inside the dead zone = nothing", function()
	local s = Stick.read(0, 0.3)
	check.eq(s.mag, 0)
	check.eq(s.walk, false)
	check.eq(s.run, false)
	check.eq(tick_speed(0, 0.3), 0)
end)

check.run("kh2ctl: release = 0 at once", function()
	check.eq(tick_speed(0, 0), 0)
	check.eq(Stick.read(0, 0).mag, 0)
end)

check.run("kh2ctl: stick reversed = dir pi (move the new way at once)", function()
	local s = Stick.read(0, -1.0)
	check.near(math.abs(s.dir), PI, 1e-6)
	check.near(tick_speed(0, -1.0), 16.0, 1e-3)
end)

-- ---- ported from test_kh2ctl.cpp params_rows (ground part) ----
check.run("kh2ctl params: run 16 / walk 4 a tick", function()
	check.eq(Params.runSpeed.value * STEP, 16.0)
	check.eq(Params.walkSpeed.value * STEP, 4.0)
end)

-- ---- explicit: dead zone 60 / 127.5 per axis (EXE) ----
check.run("dead zone: 60 raw is still dead, just above moves", function()
	check.eq(Stick.read(0, 60 / 127.5).mag, 0)
	check.eq(Stick.read(60 / 127.5, 0).mag, 0)
	check.eq(Stick.read(0, -60 / 127.5).mag, 0)
	local s = Stick.read(0, 61 / 127.5)
	check.near(s.mag, 1 / 67.5, 1e-9)
	check.eq(s.walk, true)
end)

check.run("dead zone is per axis (square): a diagonal under 60 on each axis is dead", function()
	-- (0.3, 0.3): length 0.424, squared to 0.424 per axis = 54.1 raw < 60 on each axis; a radial dead zone (Dusklight)
	-- sees 0.424 < 0.47 too, so both are dead here
	local s = Stick.read(0.3, 0.3)
	check.eq(s.mag, 0)
	check.eq(s.walk, false)
	-- (0.32, 0.32): 57.7 raw per axis after the square = still dead; one axis at the same length 0.4525 = 57.7 too
	check.eq(Stick.read(0.32, 0.32).mag, 0)
end)

-- ---- KH2 PC's pad layer: round gate -> square (EXE Steam / EXE Epic) ----
check.run("square: a round-gate point is pushed out until max(|x|, |y|) = its length", function()
	local x, y = Stick.square(math.sqrt(0.5), math.sqrt(0.5)) -- full-tilt diagonal on a round gate
	check.near(x, 1, 1e-12)
	check.near(y, 1, 1e-12)
	x, y = Stick.square(0, 0.6) -- on an axis: unchanged
	check.near(x, 0, 1e-12)
	check.near(y, 0.6, 1e-12)
	x, y = Stick.square(-0.3, 0.4) -- length 0.5, |y| larger: k = 0.5 / 0.4 = 1.25
	check.near(x, -0.375, 1e-12)
	check.near(y, 0.5, 1e-12)
	x, y = Stick.square(0.9, -0.9) -- length 1.27 -> k 1.414 -> clamped to -1..1
	check.eq(x, 1)
	check.eq(y, -1)
	x, y = Stick.square(0.01, 0.01) -- length 0.0141 <= 2/127: left as it is
	check.eq(x, 0.01)
	check.eq(y, 0.01)
	x, y = Stick.square(0 / 0, nil)
	check.eq(x, 0)
	check.eq(y, 0)
	check.near(Params.stickSquareKeep.value, 2 / 127, 1e-9)
end)

check.run("square: a full-tilt round-gate diagonal RUNS at 45 deg (no walk on round gates)", function()
	local s = Stick.read(math.sqrt(0.5), math.sqrt(0.5))
	check.eq(s.run, true)
	check.near(s.mag, 1, 1e-12)
	check.near(s.dir, PI / 4, 1e-12)
	-- keyboard digital diagonal (1, 1) and the walk key (0.5, 0.5): same direction, same class as before
	check.eq(Stick.read(1, 1).run, true)
	local w = Stick.read(0.5, 0.5)
	check.eq(w.walk, true)
	check.near(w.dir, PI / 4, 1e-12)
end)

check.run("per axis: cardinal snap at full tilt 20 deg off up", function()
	local a = math.rad(20)
	local s = Stick.read(math.sin(a), math.cos(a)) -- squared: x = tan 20 = 0.364 -> 46.4 raw < 60: contributes 0
	check.eq(s.dir, 0)
	check.eq(s.run, true)
	-- the snap edge at full tilt is atan(60 / 127.5) = 25.2 deg (the square makes the minor axis tan(a) * 127.5)
	local e = math.atan(60 / 127.5)
	check.eq(Stick.read(math.sin(e - 1e-4), math.cos(e - 1e-4)).dir, 0)
	check.eq(Stick.read(math.sin(e + 1e-3), math.cos(e + 1e-3)).dir > 0, true)
	-- 35 deg off-axis: x = tan 35 = 0.700 -> (89.3 - 60) / 67.5 = 0.434, y = 1 -> moves at atan(0.434) = 23.5 deg
	local b = math.rad(35)
	local t = Stick.read(math.sin(b), math.cos(b))
	check.near(math.deg(t.dir), math.deg(math.atan((math.tan(b) * 127.5 - 60) / 67.5)), 1e-9)
	check.near(math.deg(t.dir), 23.5, 0.1)
end)

check.run("rescale: (|v| - 60) / 67.5 per axis, length clamped to 1", function()
	check.near(Stick.read(0, 1).mag, 1, 1e-12)
	check.near(Stick.read(1, 1).mag, 1, 1e-12) -- sqrt(2) clamped
	local v = 100 / 127.5
	check.near(Stick.read(0, v).mag, 40 / 67.5, 1e-9)
	check.near(Stick.read(-v, 0).mag, 40 / 67.5, 1e-9)
end)

-- ---- explicit: run at rescaled magnitude >= 0.8 (EXE) ----
check.run("run threshold 0.8: raw 114 of 127.5 on one axis", function()
	local edge = (60 + 0.8 * 67.5) / 127.5 -- 0.894118
	local below = Stick.read(0, edge - 1e-4)
	check.eq(below.walk, true)
	check.eq(below.run, false)
	local above = Stick.read(0, edge + 1e-4)
	check.eq(above.run, true)
	check.eq(above.walk, false)
	check.eq(Stick.speed(below), Params.walkSpeed.value)
	check.eq(Stick.speed(above), Params.runSpeed.value)
end)

check.run("run threshold: mag exactly 0.8 runs (>=)", function()
	local s = Stick.classify(0.8)
	check.eq(s.run, true)
	check.eq(s.walk, false)
	local w = Stick.classify(0.7999)
	check.eq(w.walk, true)
end)

check.run("diagonal runs earlier (the two rescaled axes add in length)", function()
	check.eq(Stick.read(0, 0.78).run, false)
	check.eq(Stick.read(0.78, 0.78).run, true)
	-- round gate, length 0.8 at 45 deg: squared to 0.8 per axis -> (102 - 60) / 67.5 = 0.622 each, length 0.880 = run;
	-- the same length on one axis = 0.622 = walk
	check.eq(Stick.read(0.8 * math.sqrt(0.5), 0.8 * math.sqrt(0.5)).run, true)
	check.eq(Stick.read(0, 0.8).run, false)
end)

-- ---- direction convention: dir = atan2(x, y), 0 = stick up (camera forward), +pi/2 = right ----
check.run("dir convention", function()
	check.near(Stick.read(0, 1).dir, 0, 1e-12)
	check.near(Stick.read(1, 0).dir, PI / 2, 1e-12)
	check.near(Stick.read(-1, 0).dir, -PI / 2, 1e-12)
	check.near(Stick.read(1, 1).dir, PI / 4, 1e-12)
	check.eq(Stick.read(0, 0).dir, 0) -- no stick: 0 (KH2 keeps the facing; the caller ignores dir when mag == 0)
end)

check.run("input out of range is clamped, NaN is no stick", function()
	check.near(Stick.read(0, 2).mag, 1, 1e-12)
	check.eq(Stick.read(0 / 0, 0 / 0).mag, 0)
	check.eq(Stick.read(nil, nil).mag, 0)
end)

check.run("params entries are {value, unit, src} with a tag", function()
	local n = 0
	for k, e in pairs(Params) do
		n = n + 1
		if type(e.value) == "table" then -- by-level rows (rollIframes): every entry a number
			check.eq(#e.value > 0, true, k)
			for i, x in ipairs(e.value) do
				if type(x) == "table" then -- a row of numbers (drive task 8 orbTiers: maxHp / small / big)
					for f, y in pairs(x) do check.eq(type(y), "number", k .. "[" .. i .. "]." .. tostring(f)) end
				else
					check.eq(type(x), "number", k .. "[" .. i .. "]")
				end
			end
		else
			check.eq(type(e.value), "number", k)
		end
		check.eq(type(e.unit), "string", k)
		check.eq(type(e.src), "string", k)
		local ok = e.src:match(check.EXE) or e.src:match("^DATA ") or e.src:match("^PUBLIC ") or e.src:match("^GUESS")
		check.eq(not not ok, true, k .. " src tag " .. e.src)
	end
	check.eq(n >= 5, true)
	check.eq(Params.stickDeadZone.value, 60)
	check.eq(Params.stickCenter.value, 127.5)
	check.eq(Params.runStick.value, 0.8)
	check.eq(Params.walkSpeed.value, 2)
	check.eq(Params.runSpeed.value, 8)
	check.near(Params.turnSpeed.value, 0.261799, 1e-9)
end)
