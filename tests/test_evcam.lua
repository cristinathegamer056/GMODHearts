-- core/evcam.lua: a boss's own camera motions (gen/boss_<name>.lua cams; builder/boss/evcam.py). Made-up curves, no KH2 data.
local check = require("lib.check")
local EvCam = require("kh2sora.core.evcam")
local K = require("kh2sora.core.units").KHCM_PER_UNIT
local function one(v) return { { 0, 2, v, 0, 0 } } end
local function cam(o)
	o = o or {}
	return { len = o.len or 200, ease = true, fades = {}, shots = { { 0, 200, { o.ex or one(0), o.ey or one(100), o.ez or one(-200), o.lx or one(0), o.ly or one(100),
		o.lz or one(0), o.roll or one(0), o.fov or one(41.54) } } } }
end

check.run("the curves: hold, line, Hermite (EXE), the last value after the last key", function()
	local c = cam({ ex = { { 0, 0, 5, 0, 0 }, { 512, 1, 10, 0, 0 }, { 1024, 2, 20, 0, 30 }, { 1536, 2, 40, -6, 0 } } })
	local function at(s) return EvCam.at(c, s * 60)[1] end
	check.eq(at(0), 5); check.eq(at(0.9), 5, "hold"); check.near(at(1.5), 15, 1e-9, "line")
	-- Hermite over 1 s at 0.25: h = 1 - 3u2 + 2u3 ..
	local u = 0.25
	check.near(at(2 + u), 20 * (2 * u ^ 3 - 3 * u ^ 2 + 1) + 40 * (3 * u ^ 2 - 2 * u ^ 3) + 30 * (u ^ 3 - 2 * u ^ 2 + u) - 6 * (u ^ 3 - u ^ 2), 1e-9)
	check.near(at(3), 40, 1e-9); check.near(at(3.2), 40, 1e-9)
end)

check.run("two keys one frame of his file apart are a cut: no picture on the way between two shots", function()
	local c = cam({ ex = { { 0, 2, 0, 0, 0 }, { 494, 2, 10, 0, 0 }, { 511, 2, 900, 0, 0 }, { 1000, 2, 900, 0, 0 } } })
	for g = 0, 200 do
		local v = EvCam.at(c, g / 2.4)[1] -- (144 pictures a second)
		check.eq(v <= 10.0001 or v >= 899.9999, true, v)
	end
end)

check.run("the cameras of his defeat say their cuts themselves (curve 0): two close keys are the shake, a line between them as KH2 (D-BOSS-70)", function()
	local c = cam({ ex = { { 0, 0, 5, 0, 0 }, { 17, 1, 100, 0, 0 }, { 34, 1, 200, 0, 0 } } })
	check.eq(EvCam.at(c, 25.5 * 60 / 512)[1], 100, "his own cameras: a cut")
	c.on = { { 0, 1 } }
	check.near(EvCam.at(c, 25.5 * 60 / 512)[1], 150, 1e-6); check.eq(EvCam.at(c, 1.9)[1], 5, "curve 0 holds")
end)

check.run("in the world: his left, up, ahead, turned with him; roll and the width of the view", function()
	local c = cam({ ex = one(100), ey = one(50), ez = one(-200), lx = one(0), ly = one(80), lz = one(10), roll = one(21) })
	local v = EvCam.view(c, 0, { x = 10, y = 20, z = 5 }, 90) -- he looks along +y: ahead = +y, his left = -x
	check.near(v.eye.x, 10 - 100 / K, 1e-6); check.near(v.eye.y, 20 - 200 / K, 1e-6); check.near(v.eye.z, 5 + 50 / K, 1e-6)
	check.near(v.look.x, 10, 1e-6); check.near(v.look.y, 20 + 10 / K, 1e-6); check.near(v.look.z, 5 + 80 / K, 1e-6)
	check.eq(v.roll, -21, "KH2's roll the other way round than GMod's (PUBLIC footage: the lost clash's floor falls to the right)")
	check.near(math.tan(math.rad(v.fov / 2)) * 3 / 4, math.tan(math.rad(41.54 / 2)), 1e-9, "KH2's angle is up and down, GMod's across a 4:3 picture")
end)

check.run("which shot, and its end", function()
	local c = cam({ len = 122 })
	check.eq(EvCam.over(c, 121.9), false); check.eq(EvCam.over(c, 122), true)
	c.shots[1][1], c.shots[1][2] = 0, 100
	c.shots[2] = { 100, 200, { one(7), one(0), one(0), one(0), one(0), one(5), one(0), one(41) } }
	check.eq(EvCam.at(c, 99)[1], 0); check.eq(EvCam.at(c, 101)[1], 7)
	check.eq(EvCam.at({ len = 10, shots = {} }, 0), nil); check.eq(EvCam.view({ len = 10, shots = {} }, 0, { x = 0, y = 0, z = 0 }, 0), nil)
end)
