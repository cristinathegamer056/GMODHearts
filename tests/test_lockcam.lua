-- Tests for core/lockcam.lua: KH2's lock-on camera (camera mode 2) (phase 3 task 11).
--
-- Port of every case of Dusklight Hearts tests\test_kh2lockcam.cpp (read-only), same values, in GMODHearts' KH
-- frame (core/movemath.lua: y up, yaw = atan2(x, z), +x = the RIGHT of +z). Dusklight's frame is TP's (right-handed, y
-- up: +x = the LEFT of +z), the mirror of ours, so the left / right cases are mirrored here (x -> -x, yaw -> -yaw); the
-- behaviour on screen is the same (see core/lockcam.lua "Frame"). Units: KH cm, radians, one frame = 1 GFR (1/60 s).
local check = require("lib.check")
local LockCam = require("kh2sora.core.lockcam")
local Params = require("kh2sora.core.params")

local PI = math.pi
local DEG = PI / 180
local V = LockCam.v3
local F = LockCam.FLAG

local function near(a, b, e)
	return math.abs(a - b) <= (e or 1e-3)
end

local p = LockCam.params()
local eye0, look0 = V(0, 155, -380), V(0, 170, 0)

-- a lock: Sora at the origin facing +z, target 600 ahead, the camera behind (-z) at the lock default
local function locked(target, frames)
	local c = LockCam.new()
	LockCam.start(c, eye0, look0, V(0, 0, 0), p)
	local inp = { feet = V(0, 0, 0), target = target or V(0, 80, 600) }
	for _ = 1, frames or 0 do LockCam.frame(c, inp, p) end
	return c, inp
end

check.run("test_lockcam_params", function()
	check.eq(p.frac, Params.lockcamFraction.value, "frac row")
	check.eq(p.frac, 0.3, "frac 0.3 (EXE)")
	check.eq(p.chestUp, 170, "chest 170 (EXE)")
	check.eq(p.bodyUp, 100, "body 100 (EXE)")
	check.near(p.overshoot, 20 * DEG, 1e-9, "nudge 20 deg (EXE)")
	check.eq(p.farLen, 300, "near 300 (EXE)")
	check.eq(p.zoomInStep, 2, "dist step 2 (EXE)")
	check.eq(p.distDef, 380, "lock default 380 (preset 0 +8)")
	check.eq(p.distMin, 250, "min")
	check.eq(p.distMax, 500, "max")
	check.eq(p.heightK, 0.008, "hk")
	check.near(p.yawRate, 10 * DEG, 1e-9, "orbit 10 deg / GFR")
	check.near(p.stickRate, 3 * DEG, 1e-9, "stick 3 deg / GFR")
	check.eq(p.zoomRate, 8, "zoom 8 cm / GFR")
	check.eq(p.distStep, 1, "relax step 1 (EXE)")
	check.eq(p.steepDown, 0.5, "steep 0.5 (EXE)")
end)

check.run("test_lockcam_spring", function()
	local o = LockCam.spring(V(10, 0, 0), V(0, 0, 0), V(0, 0, 0), 0.035, p)
	check.near(o.x, 10 - 9 * 2.5 * 0.035, 1e-6, "still target, 10 away")
	check.near(o.y, 0, 1e-9, "y")
	local same = LockCam.spring(V(0, 0, 0), V(0, 0, 0), V(0, 0, 0), 0.035, p)
	check.eq(same.x, 0, "at the target")
end)

check.run("test_lockcam_screen_flags", function()
	-- camera at z = +500 looking at the origin (-z), 60 deg fovy, 16:9. Looking along -z, screen right is -x here
	local eye, look = V(0, 0, 500), V(0, 0, 0)
	local function fl(pt) return LockCam.screen_flags(pt, eye, look, 60, 16 / 9, p) end
	check.eq(fl(V(0, 0, 0)), 0, "centre")
	check.eq(fl(V(-2000, 0, 0)), F.RIGHT, "-x = screen right looking -z")
	check.eq(fl(V(2000, 0, 0)), F.LEFT, "+x = screen left looking -z")
	check.eq(fl(V(0, 1000, 0)), F.TOP, "top")
	check.eq(fl(V(0, -1000, 0)), F.BOTTOM, "bottom")
	check.eq(fl(V(0, 0, 800)), F.BEHIND, "behind")
	-- looking along +z: +x is screen right (the yaw +pi/2 direction is Sora's right, core/movemath.lua)
	check.eq(LockCam.screen_flags(V(2000, 0, 500), V(0, 0, -500), V(0, 0, 0), 60, 16 / 9, p), F.RIGHT, "+x right looking +z")
end)

check.run("test_lockcam_frame", function()
	local c, inp = locked(V(0, 80, 600))
	check.eq(c.active, true, "active")
	check.near(c.dist, 380, 0.5, "keeps the field distance (clamped)")
	check.near(math.abs(c.yaw), PI, 1e-3, "keeps the field yaw (behind)")
	local o = LockCam.frame(c, inp, p)
	check.eq(o.framing, true, "near branch")
	check.eq(o.flagsT, 0, "target on screen")
	-- the look point: chest + 0.3 x (target - chest)
	check.near(c.lookT.z, 180, 0.01, "look z = 0.3 x 600")
	check.near(c.lookT.y, 170 + 0.3 * (80 - 170), 0.01, "look y")
	-- eye target height: chest - 150 + (dist - 250)^2 x 0.008
	check.near(c.eyeT.y, 170 - 150 + 130 * 130 * 0.008, 0.01, "eye height")
	for _ = 1, 300 do LockCam.frame(c, inp, p) end
	check.near(c.eye.z, -380, 3.0, "eye settles behind")
	check.near(c.look.z, 180, 1.5, "look settles on the 0.3 point")
	-- the distance steps 1 per frame toward the lock default
	c.dist = 450
	LockCam.frame(c, inp, p)
	check.near(c.dist, 449, 1e-6, "relax 1 / frame")
end)

check.run("test_lockcam_far_high", function()
	-- a far target high above: KH2 just looks at Sora's chest
	-- v = body - cand: cand.y = 170 + 0.3 x 1830 = 719, |v| = |(0, -619, -360)| = 716 > 300, down = 619 / 716 > 0.5
	local c, inp = locked(V(0, 2000, 1200))
	local o = LockCam.frame(c, inp, p)
	check.eq(o.framing, false, "not framing")
	check.near(c.lookT.y, 170, 1e-6, "look = chest y")
	check.near(c.lookT.z, 0, 1e-6, "look = chest z")
end)

check.run("test_lockcam_offscreen_nudge", function()
	for _, side in ipairs({ -1, 1 }) do -- -1 = the target runs off the LEFT (-x, Sora faces +z), +1 = right
		local c, inp = locked(V(0, 80, 600), 200)
		inp.target = V(side * 1400, 80, 500)
		local before = LockCam.screen_flags(inp.target, c.eye, c.look, p.fovyDeg, p.aspect, p)
		local want = side < 0 and F.LEFT or F.RIGHT
		check.eq(before, want, "off screen on that side")
		local yaw0 = c.yaw
		local o = LockCam.frame(c, inp, p)
		check.eq(o.flagsT, want, "flags")
		check.eq(o.yawSet, true, "yawT set")
		-- KH2: off left -> the eye swings to Sora's right (view pans left): yaw - 20 deg in this frame
		check.near(c.yawT, LockCam.wrap(LockCam.yaw_of(c.prevLookT, inp.feet) + side * 20 * DEG), 1e-3, "yawT = base +- 20")
		check.eq(math.abs(LockCam.wrap(c.yaw - yaw0)) <= 10 * DEG + 1e-4, true, "orbit at most 10 deg")
		for _ = 1, 400 do LockCam.frame(c, inp, p) end
		check.eq(LockCam.screen_flags(inp.target, c.eye, c.look, p.fovyDeg, p.aspect, p), 0, "back on screen")
		-- the 20 deg is an OVERSHOOT (Dusklight's name): the view pans past the target, which settles a few degrees on
		-- the OTHER side of the centre (the opposite sign would leave it short, on its own side)
		local fx, fz = c.look.x - c.eye.x, c.look.z - c.eye.z
		local qx, qz = inp.target.x - c.eye.x, inp.target.z - c.eye.z
		local rel = LockCam.wrap(math.atan2(qx, qz) - math.atan2(fx, fz)) -- + = right of the view centre
		check.eq(rel * side < 0 and math.abs(rel) > 2 * DEG and math.abs(rel) < 15 * DEG, true,
			"settles past the centre (rel " .. string.format("%.1f", rel / DEG) .. " deg)")
	end
end)

check.run("test_lockcam_stick_wins", function()
	local c, inp = locked(V(0, 80, 600), 300)
	c.dist = 380
	-- right stick x: 3 deg a frame at full tilt, the auto rule does not pull it back while the target is on screen
	local y0 = c.yaw
	inp.stickX = 1
	LockCam.frame(c, inp, p)
	check.near(LockCam.wrap(c.yaw - y0), 3 * DEG, 1e-6, "+3 deg")
	inp.stickX = 0
	LockCam.frame(c, inp, p)
	check.near(LockCam.wrap(c.yaw - y0), 3 * DEG, 1e-6, "stays")
	-- the target off screen AND the stick held: the stick wins (yawT = yaw + stick, not the nudge)
	local d, j = locked(V(0, 80, 600), 200)
	j.target = V(-1400, 80, 500)
	j.stickX = -1
	local yb = d.yaw
	local o = LockCam.frame(d, j, p)
	check.eq(o.yawSet, true, "the nudge ran")
	check.near(LockCam.wrap(d.yaw - yb), -3 * DEG, 1e-6, "the stick's turn, not the nudge's 10 deg")
	check.near(d.yawT, d.yaw, 1e-9, "yawT = yaw")
	-- no stick while not controllable
	local e, k = locked(V(0, 80, 600), 300)
	k.stickX, k.stickOk = 1, false
	local ye = e.yaw
	LockCam.frame(e, k, p)
	check.near(LockCam.wrap(e.yaw - ye), 0, 1e-6, "stickOk false: no turn")
	-- stick y: 8 a frame, clamped [250, 500]
	inp.stickY = 1
	for _ = 1, 40 do LockCam.frame(c, inp, p) end
	check.near(c.dist, 500, 1e-6, "max")
	inp.stickY = -1
	for _ = 1, 60 do LockCam.frame(c, inp, p) end
	check.near(c.dist, 250, 1e-6, "min")
	inp.stickY = 0
	-- reset: the lock default distance
	inp.reset = true
	LockCam.frame(c, inp, p)
	check.near(c.dist, 380, 1e-6, "reset dist")
end)

check.run("test_lockcam_run_gain", function()
	-- follow gain uses run speed: run 16 -> k = 0.5 x (0.07 + 8 x 0.0006)
	local c = LockCam.new()
	local inp = { feet = V(0, 0, 0), target = V(0, 80, 600), run = 16 }
	LockCam.start(c, V(0, 20, -1000), look0, inp.feet, p)
	local e0 = V(c.eye.x, c.eye.y, c.eye.z)
	LockCam.frame(c, inp, p)
	local k = 0.5 * (0.07 + 8 * 0.0006)
	local vx, vy, vz = e0.x - c.eyeT.x, e0.y - c.eyeT.y, e0.z - c.eyeT.z
	local l = math.sqrt(vx * vx + vy * vy + vz * vz)
	local ux, uy, uz = (c.prevEyeT.x - c.eyeT.x) * k, (c.prevEyeT.y - c.eyeT.y) * k, (c.prevEyeT.z - c.eyeT.z) * k
	local s = (((vx * ux + vy * uy + vz * uz) / l) * 0.5 + (1 - l) * 2.5) * k
	check.near(c.eye.z, e0.z + vz * s / l, 0.01, "eye z")
	check.near(c.eye.y, e0.y + vy * s / l, 0.01, "eye y")
end)

check.run("test_lockcam_handdist", function()
	-- handDist = dist without the zoom-in steps taken while collision squeezed the eye (field camera hand-over)
	local lowEye, upLook = V(0, 170, -400), V(0, 900, 600) -- pitched up: Sora's body below the bottom
	local d = LockCam.new()
	local j = { feet = V(0, 0, 0), target = V(0, 80, 600), squeezed = true }
	LockCam.start(d, lowEye, upLook, j.feet, p)
	local d0 = d.dist
	check.near(d.handDist, d0, 1e-6, "start")
	local o = LockCam.frame(d, j, p)
	check.eq(bit.band(o.flagsS, 3), F.BOTTOM, "body below the bottom")
	check.eq(d.dist < d0 - 1.5, true, "KH2 zooms in")
	check.near(d.handDist, d0, 1e-6, "hand-over distance does not")
	local e = LockCam.new()
	local k = { feet = V(0, 0, 0), target = V(0, 80, 600) }
	LockCam.start(e, lowEye, upLook, k.feet, p)
	LockCam.frame(e, k, p)
	check.near(e.dist, d.dist, 1e-6, "same zoom")
	check.near(e.handDist, e.dist, 1e-6, "not squeezed: both zoom in")
	j.reset = true
	LockCam.frame(d, j, p)
	check.near(d.dist, p.distDef, 1e-6, "reset dist")
	check.near(d.handDist, p.distDef, 1e-6, "reset handDist")
end)

check.run("test_lockcam_warp: there at once (EXE whatever the mode)", function()
	local p = LockCam.params()
	local c, i = LockCam.new(), { feet = V(0, 0, 0), target = V(0, 100, 600) }
	LockCam.start(c, V(0, 300, -420), V(0, 170, 0), i.feet, p)
	for _ = 1, 120 do LockCam.frame(c, i, p) end
	i.feet, i.target = V(3000, 0, 0), V(3000, 100, 600)
	local far = LockCam.frame(c, i, p) and math.abs(c.eye.x - c.eyeT.x)
	check.eq(far > 500, true, "without: it follows")
	i.warp = true; LockCam.frame(c, i, p)
	check.near(c.eye.x, c.eyeT.x, 1e-6) check.near(c.look.x, c.lookT.x, 1e-6)
end)

check.run("test_lockcam_collide", function()
	-- the chest -> eye line (EXE): a hit moves the shown eye and marks the next frame squeezed
	local c, inp = locked(V(0, 80, 600), 100)
	local function wall(from, to) -- a wall plane z = -200 behind Sora
		if to.z < -200 then
			local t = (-200 - from.z) / (to.z - from.z)
			return true, V(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t, -200)
		end
		return false
	end
	local o = LockCam.frame(c, inp, p, wall)
	check.eq(o.eyeHit, true, "hit")
	check.near(c.eye.z, -200, 1e-6, "eye on the wall")
	check.eq(c.squeezed, true, "squeezed for the next frame")
	local h0 = c.handDist
	LockCam.frame(c, inp, p, wall)
	check.eq(c.handDist >= h0 - 1e-6, true, "no hand-over zoom while squeezed")
end)

check.run("test_lockcam_step", function()
	-- the glue's call: LockCam.step(cam, feet, target, stick, flags, opts) -> cam (with .view = {pos, look, ang})
	local c = LockCam.new()
	LockCam.start(c, eye0, look0, V(0, 0, 0), p)
	local r = LockCam.step(c, V(0, 0, 0), V(0, 80, 600), { x = 0, y = 0 }, nil, { p = p })
	check.eq(r, c, "returns the cam")
	check.near(c.view.look.z, c.look.z, 1e-9, "view look")
	check.near(c.view.ang.yaw, math.atan2(c.look.x - c.eye.x, c.look.z - c.eye.z), 1e-9, "view yaw")
	-- flags given by the caller (the real screen) replace the core's own test
	local d = LockCam.new()
	LockCam.start(d, eye0, look0, V(0, 0, 0), p)
	for _ = 1, 50 do LockCam.step(d, V(0, 0, 0), V(0, 80, 600), nil, nil, { p = p }) end
	LockCam.step(d, V(0, 0, 0), V(0, 80, 600), nil, { t = F.LEFT, s = 0 }, { p = p })
	check.eq(d.out.flagsT, F.LEFT, "caller flags")
	check.eq(d.out.yawSet, true, "nudge from the caller's flags")
	check.near(d.yawT, LockCam.wrap(LockCam.yaw_of(d.prevLookT, V(0, 0, 0)) - 20 * DEG), 1e-3, "left -> -20 deg")
	-- mouse turn (GUESS as the field camera): rad of yaw, sticks like the stick
	local y0 = d.yaw
	LockCam.step(d, V(0, 0, 0), V(0, 80, 600), { mouse_dx = 0.1 }, { t = 0, s = 0 }, { p = p })
	check.near(LockCam.wrap(d.yaw - y0), 0.1, 1e-6, "mouse turn")
end)

-- one struct for both cameras: the lock only switches the mode (+0x48 = 2) and keeps the distance and yaw FIELDS (+0x58, +0x5C), wherever
-- the eye is shown at that moment (a wall, an ease from an event's camera): EXE
check.run("the lock starts from the field camera's own distance and yaw, not from where its eye is shown", function()
	local FieldCam = require("kh2sora.core.fieldcam")
	local p = LockCam.params(FieldCam.preset(0))
	local c = LockCam.new()
	LockCam.start(c, V(300, 100, -40), V(0, 170, 0), V(0, 0, 0), p, math.pi, 420)
	check.eq(c.dist, 420); check.eq(c.handDist, 420); check.eq(c.yaw, math.pi); check.eq(c.yawT, math.pi)
	check.eq(c.eye.x, 300, "the picture goes on from where it is")
	LockCam.start(c, V(300, 100, -40), V(0, 170, 0), V(0, 0, 0), p, 1, 420, -1); check.eq(c.yaw, 1); check.eq(c.yawT, -1, "still turning there (+0x60)")
	LockCam.start(c, V(300, 100, -40), V(0, 170, 0), V(0, 0, 0), p)
	check.near(c.dist, math.sqrt(300 ^ 2 + 40 ^ 2), 1e-9, "not told: as it is shown")
end)

-- Data Axel plan Task 7: camera_watch = KH2's camera mode 3 (EXE): the lock-on camera's own framing, but it looks at the target itself
check.run("the watch camera: params(preset, true) differs in the look point alone, which is the target", function()
	local w, n = LockCam.params(nil, true), 0
	for k, v in pairs(p) do if w[k] ~= v then n = n + 1; check.eq(k, "frac") end end
	check.eq(n, 1); check.eq(w.fromLook, true); check.eq(w.frac, 1, "EXE")
	local c = LockCam.new()
	LockCam.start(c, eye0, look0, V(0, 0, 0), w)
	for _ = 1, 300 do LockCam.frame(c, { feet = V(0, 0, 0), target = V(0, 250, 500) }, w) end
	check.near(c.look.x, 0, 1); check.near(c.look.y, 250, 1); check.near(c.look.z, 500, 1)
	check.eq(c.eye.z < 0, true, "from behind Sora")
end)

-- EXE case 3 (Xaldin's Jump: Sora high over a wall, the camera behind it)
check.run("the watch camera's wall test starts at its look point, the lock-on camera's at Sora's chest", function()
	local from
	local function wall(a) from = a end
	for _, watch in ipairs({ true, false }) do
		local w, c = LockCam.params(nil, watch), LockCam.new()
		LockCam.start(c, eye0, look0, V(0, 0, 0), w)
		for _ = 1, 300 do LockCam.frame(c, { feet = V(0, 300, 0), target = V(0, 100, 500) }, w, wall) end
		check.near(from.y, watch and 100 or 470, 1); check.near(from.z, watch and 500 or 0, 1)
	end
end)

-- D-BOSS-505. EXE (lock-on) and EXE (the watch camera) end with EXE: the line from Sora's chest to where the eye WANTS to be, before it follows
check.run("the first wall test: the eye's goal ends at the wall too, so it follows to there and not past it", function()
	for _, watch in ipairs({ false, true }) do
		local w, c, from = LockCam.params(nil, watch), LockCam.new(), nil
		local function first(a, b)
			from = a
			if b.z < -200 then return true, V(b.x, 163, -200) end
			return false
		end
		LockCam.start(c, eye0, look0, V(0, 0, 0), w)
		for _ = 1, 300 do LockCam.frame(c, { feet = V(0, 0, 0), target = V(0, 100, 500) }, w, nil, first) end
		check.near(from.y, 170, 1e-6, "from his chest, in both"); check.near(from.z, 0, 1e-6)
		check.near(c.eyeT.z, -200, 1e-6); check.near(c.eye.z, -200, 1); check.near(c.eye.y, 163, 1)
		local before = LockCam.new()
		LockCam.start(before, eye0, look0, V(0, 0, 0), w)
		for _ = 1, 300 do LockCam.frame(before, { feet = V(0, 0, 0), target = V(0, 100, 500) }, w) end
		check.eq(before.eye.z < -250, true, "without it: as before")
	end
end)
