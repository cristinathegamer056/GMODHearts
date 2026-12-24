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

check.run("a hold's camera, two keys one frame of his file apart: KH2's one picture on the way, for 1/60 s, however many pictures a second; an empty `on` in the build or none", function()
	for _, on in ipairs({ false, {} }) do -- (every build since D-BOSS-70 has on = {})
		local c = cam({ ex = { { 0, 2, 0, 0, 0 }, { 409, 2, 10, 0, 0 }, { 426, 2, 900, 0, 0 }, { 1000, 2, 900, 0, 0 } } }) -- (GFR 47.93 to 49.92, as his "80")
		c.on = on or nil
		local kh2 = EvCam.at(c, 49, true)[1]
		check.eq(kh2 > 400 and kh2 < 600, true, "KH2's GFR 49: " .. kh2); check.near(kh2, EvCam.at(c, 49)[1], 1e-9)
		for _, fps in ipairs({ 30, 60, 75, 120, 144, 240, 1000 }) do
			for _, off in ipairs({ 0, 0.3, 0.7 }) do
				local n, other = 0, 0
				for i = 0, fps * 2 do
					local v = EvCam.at(c, (i + off) * 60 / fps, true)[1]
					if v > 15 and v < 895 then n = n + 1; if math.abs(v - kh2) > 1e-6 then other = other + 1 end end
				end
				check.eq(other, 0, fps .. ": another picture on the way"); check.eq(n / fps <= 1 / 60 + 1 / fps - 1e-9 or n <= 1, true, fps .. " a second: " .. n .. " pictures")
			end
		end
		for g = 0, 100 do check.near(EvCam.at(c, g, true)[1], EvCam.at(c, g)[1], 1e-9, "a whole GFR is KH2's, GFR " .. g) end
		check.near(EvCam.at(c, 20.5, true)[1], EvCam.at(c, 20.5)[1], 1e-9, "keys farther apart: smooth as before")
	end
end)

check.run("the cameras of his defeat say their cuts themselves (curve 0): two close keys are the shake, a line between them as KH2 (D-BOSS-70); so for the start scene", function()
	local c = cam({ ex = { { 0, 0, 5, 0, 0 }, { 17, 1, 100, 0, 0 }, { 34, 1, 200, 0, 0 } } })
	check.near(EvCam.at(c, 25.5 * 60 / 512)[1], 150, 1e-6, "whatever `on` says")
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
