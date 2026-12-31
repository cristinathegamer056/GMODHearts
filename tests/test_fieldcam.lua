-- Tests for core/fieldcam.lua: KH2's normal field camera (mode 0) (Task 14).
--
-- Port of every case of Dusklight Hearts tests\test_kh2fieldcam.cpp (read-only), same values, plus the brief's
-- FieldCam.step interface and the Task 14 rows of core/params.lua. Units: KH cm, radians, one frame = 1 GFR (1/60 s).
-- Axes as core/loco.lua: y up, yaw = atan2(x, z) (0 = +z).
local check = require("lib.check")
local FieldCam = require("kh2sora.core.fieldcam")
local Params = require("kh2sora.core.params")

local PI = math.pi
local DEG = PI / 180
local V = FieldCam.v3

local function near(a, b, e)
	return math.abs(a - b) <= (e or 1e-3)
end

-- settle a camera standing still behind Sora (he faces +z: behind = yaw pi)
local function settled(p, feet, yaw, frames)
	local c = FieldCam.new()
	FieldCam.start(c, V(feet.x + math.sin(yaw) * 600, feet.y + 400, feet.z + math.cos(yaw) * 600),
		V(feet.x, feet.y + 100, feet.z), 1.0, 420, p) -- standing never relaxes the distance
	local inp = { feet = feet, faceYaw = 0 }
	for _ = 1, frames or 600 do FieldCam.frame(c, inp, p) end
	return c
end

local wallHits = 0
local function wall_at_z(wz) -- a wall plane z = wz (from is in front of it)
	return function(from, to)
		if to.z <= wz then return false end
		local t = (wz - from.z) / (to.z - from.z)
		wallHits = wallHits + 1
		return true, V(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t, wz - 5)
	end
end

local p = FieldCam.preset(0)

check.run("fieldcam: preset table", function()
	assert(near(p.distDef, 420) and near(p.distMin, 250) and near(p.distMax, 500) and near(p.heightK, 0.008)
		and near(p.fovH, 1.5), "preset 0")
	assert(near(FieldCam.preset(1).distDef, 600) and near(FieldCam.preset(1).distMax, 700)
		and near(FieldCam.preset(2).distMax, 633) and near(FieldCam.preset(9).distDef, 420), "presets 1, 2, 9")
end)

check.run("fieldcam: fov 1.5 rad horizontal over 640 = 69.9 deg vertical over 480", function()
	check.near(FieldCam.fovy_deg(p), 69.89, 0.05)
end)

check.run("fieldcam: KH2 stick axis, dead zone 60/127.5 per axis", function()
	check.eq(FieldCam.kh2_axis(0.4), 0)
	check.near(FieldCam.kh2_axis(1.0), 1, 1e-3)
	check.near(FieldCam.kh2_axis(-1.0), -1, 1e-3)
	check.near(FieldCam.kh2_axis(0.75), (0.75 * 127.5 - 60) / 67.5, 1e-3)
end)

check.run("fieldcam: rest pose (look feet + 170, eye 420 behind, 81.2 above the look, pitch 10.9)", function()
	local feet = V(100, 50, -30)
	local c = settled(p, feet, PI)
	check.near(c.dist, 420, 1e-3)
	check.near(c.look.y, feet.y + 170, 1.5)
	check.near(c.look.x, feet.x, 1.5)
	check.near(c.eye.y - c.look.y, 81.2, 2.5) -- KH2's spring rests 1 cm short of each target
	check.near(math.sqrt((c.eye.x - c.look.x) ^ 2 + (c.eye.z - c.look.z) ^ 2), 420, 1.5)
	check.near(FieldCam.pitch_deg(c), 10.94, 0.3)
	check.near(c.eyeT.y - feet.y, 251.2, 0.01)
end)

check.run("fieldcam: follow closes k * 2.5 = 8.75 % of the gap per frame", function()
	local c = FieldCam.new()
	FieldCam.start(c, V(0, 251.2, -620), V(0, 170, 0), 1.5, 420, p) -- 200 farther than the eye target
	c.yaw, c.yawT = PI, PI
	FieldCam.frame(c, { faceYaw = 0 }, p)
	local gap = math.abs(c.eye.z - (-420))
	check.near(gap, 200 - (200 - 1) * 2.5 * 0.035, 0.5)
end)

check.run("fieldcam: right stick turn 3 deg per frame x magnitude, sticks", function()
	local c = settled(p, V(), PI)
	local inp = { rTurn = 1, rMag = 1 }
	local y0 = c.yaw
	FieldCam.frame(c, inp, p)
	check.near(FieldCam.wrap(c.yaw - y0), 3 * DEG, 1e-3)
	check.near(c.yawT, c.yaw, 1e-3)
	inp.rTurn, inp.rMag = -0.5, 0.5
	FieldCam.frame(c, inp, p)
	check.near(FieldCam.wrap(c.yaw - y0), 1.5 * DEG, 1e-3)
end)

check.run("fieldcam: zoom 8 per frame, clamped [250, 500], gate", function()
	local c = settled(p, V(), PI)
	local inp = { rZoom = 1, rMag = 1 }
	FieldCam.frame(c, inp, p)
	check.near(c.dist, 428, 1e-3)
	for _ = 1, 40 do FieldCam.frame(c, inp, p) end
	check.near(c.dist, 500, 1e-3)
	inp.rZoom = -1
	for _ = 1, 60 do FieldCam.frame(c, inp, p) end
	check.near(c.dist, 250, 1e-3)
	check.near(c.eyeT.y, 20, 0.01) -- at 250 the eye target sits 150 under the look
	inp.zoomOn = false
	FieldCam.frame(c, inp, p)
	check.near(c.dist, 250, 1e-3)
end)

check.run("fieldcam: auto turn behind Sora while he moves", function()
	local c = settled(p, V(), PI / 2) -- camera at his right side, he faces +z (behind = pi)
	local inp = { faceYaw = 0, moved = true, lx = 1, ly = 0 } -- sideways: 2 * 2 * 1 * 1 * 0.25 deg = 1 deg
	local o = FieldCam.frame(c, inp, p)
	assert(o.autoTurn, "auto turn")
	check.near(o.autoStep, 1.0 * DEG, 1e-4)
	check.near(c.yaw, PI / 2 + 1 * DEG, 1e-3)
	check.near(c.yawT, c.yaw, 1e-3)
	inp.lx, inp.ly = 0.7, -0.7 -- diagonal forward
	o = FieldCam.frame(c, inp, p)
	check.near(o.autoStep, 2 * 1.7 * 1.7 * math.sqrt(0.98) * 0.25 * DEG, 1e-4)
	inp.lx, inp.ly = 0, 1 -- straight at the camera: none (ly >= 0.9)
	check.eq(FieldCam.frame(c, inp, p).autoTurn, false, "at the camera")
	inp.ly, inp.moved = -1, false -- held but not moving (a wall): none
	check.eq(FieldCam.frame(c, inp, p).autoTurn, false, "not moved")
	inp.moved, inp.rMag = true, 0.3 -- right stick in use: none
	check.eq(FieldCam.frame(c, inp, p).autoTurn, false, "right stick")
	inp.rMag, inp.autoOn = 0, false -- Field Camera Manual / R2 held: none
	check.eq(FieldCam.frame(c, inp, p).autoTurn, false, "manual")
	inp.autoOn, inp.stickOk = true, false -- not controllable: none
	check.eq(FieldCam.frame(c, inp, p).autoTurn, false, "not controllable")
	inp.stickOk, inp.run, inp.lx, inp.ly = true, 10, 0, -1 -- run 10: + 2 * 0.01 deg
	o = FieldCam.frame(c, inp, p)
	check.near(o.autoStep, 2 * 1 * 2 * 1 * (0.25 + 0.02) * DEG, 1e-4)
	inp.run = 8
	for _ = 1, 200 do FieldCam.frame(c, inp, p) end
	check.near(math.abs(c.yaw), PI, 1e-3) -- ends exactly behind
end)

check.run("fieldcam: auto turn relaxes the distance toward 420 by 0.5 per frame (and only then)", function()
	local c = settled(p, V(), PI)
	c.dist = 300
	local inp = {}
	FieldCam.frame(c, inp, p)
	check.near(c.dist, 300, 1e-3) -- standing: stays
	inp.moved, inp.ly = true, -1
	FieldCam.frame(c, inp, p)
	check.near(c.dist, 300.5, 1e-3)
	c.dist = 420.6
	FieldCam.frame(c, inp, p)
	check.near(c.dist, 420.6, 1e-3) -- within 1: left alone
end)

check.run("fieldcam: R3 reset, smooth turn at <= 10 deg per frame without the left stick", function()
	local c = settled(p, V(), 0) -- camera in FRONT of him, he faces +z
	c.dist = 300
	local inp = { reset = true }
	local o = FieldCam.frame(c, inp, p)
	assert(o.reset and not o.snapped, "reset, no snap")
	check.near(c.dist, 420, 1e-3)
	check.near(math.abs(c.yawT), PI, 1e-3)
	check.near(math.abs(c.yaw), 10 * DEG, 1e-3)
	inp.reset = false
	for _ = 1, 17 do FieldCam.frame(c, inp, p) end
	check.near(math.abs(c.yaw), PI, 1e-3)
end)

check.run("fieldcam: R3 reset with the left stick held snaps", function()
	local c = settled(p, V(), 0)
	local o = FieldCam.frame(c, { reset = true, ly = -1 }, p)
	assert(o.snapped, "snapped")
	check.near(math.abs(c.yaw), PI, 1e-3)
	check.near(c.eye.z, -420, 0.01)
	check.near(c.eye.y, 251.2, 0.01)
	check.near(c.look.y, 170, 0.01)
end)

check.run("fieldcam: a script's camera_reset (reset = \"cut\") is there at once, without the left stick and without control too (EXE)", function()
	for _, ok in ipairs({ true, false }) do
		local c = settled(p, V(), 0)
		c.dist = 300
		local o = FieldCam.frame(c, { reset = "cut", stickOk = ok }, p)
		check.eq(o.snapped, true) check.eq(o.reset, true)
		check.near(math.abs(c.yaw), PI, 1e-3)
		check.near(c.eye.z, -420, 0.01) check.near(c.eye.y, 251.2, 0.01) check.near(c.look.y, 170, 0.01)
	end
end)

check.run("fieldcam: warp: there at once, whatever way it goes round to (EXE)", function()
	local c = settled(p, V(), 0)
	local yaw = c.yaw
	local o = FieldCam.frame(c, { warp = true, feet = V(0, 0, 3000) }, p)
	check.eq(o.snapped, false) check.near(c.yaw, yaw, 1e-6, "its side stays")
	check.near(c.eye.z, 3420, 0.01) check.near(c.look.z, 3000, 0.01)
	FieldCam.frame(c, { feet = V(0, 0, 3000) }, p)
	check.near(c.eye.z, 3420, 0.01, "nothing left to catch up")
	FieldCam.frame(c, { warp = true, reset = true, feet = V() }, p)
	check.near(math.abs(math.abs(c.yaw) - math.abs(yaw)), 10 * DEG, 1e-3, "with a reset: one step round, then as ever")
	check.near(c.eye.x, math.sin(c.yaw) * c.dist, 0.01)
end)

check.run("fieldcam: collision stops target and eye at the wall, eyeT follows the eye, dist unchanged", function()
	local d = settled(p, V(), 0) -- camera at +z, a wall at z = 200
	local o
	wallHits = 0
	local wall = wall_at_z(200)
	for _ = 1, 120 do o = FieldCam.frame(d, {}, p, wall) end
	assert(wallHits > 0 and o.eyeTHit, "hit")
	assert(d.eye.z <= 195.01 and d.eye.z >= 190, "eye at the wall: " .. d.eye.z)
	check.near(d.eyeT.z, d.eye.z, 0.01)
	check.near(d.dist, 420, 1e-3) -- collision never changes KH2's distance
end)

check.run("fieldcam: fov follows its target with KH2's spring", function()
	local c = FieldCam.new()
	FieldCam.start(c, V(0, 250, -420), V(0, 170, 0), 1.2, 420, p)
	for _ = 1, 600 do FieldCam.frame(c, {}, p) end
	check.near(c.fov, 1.5, 0.002)
end)

check.run("fieldcam: start keeps the current yaw and clamps the distance", function()
	local c = FieldCam.new()
	FieldCam.start(c, V(300, 300, 0), V(0, 170, 0), 1.5, 900, p)
	check.near(c.yaw, PI / 2, 1e-3)
	check.near(c.dist, 500, 1e-3)
end)

check.run("fieldcam: distance rig (KH2 distance / height on a host yaw)", function()
	local r = FieldCam.distance_rig()
	local look, eye
	for _ = 1, 200 do look, eye = FieldCam.rig_place(r, V(0, 120, 0), PI, V(), p) end
	check.near(look.y, 170, 0.01)
	check.near(eye.y, 251.2, 0.01)
	check.near(eye.z, -420, 0.01)
	check.near(eye.x, 0, 0.01)
	look = FieldCam.rig_place(r, V(0, 220, 0), PI, V(), p) -- the host centre jumps up 100: the look keeps its lag
	check.near(look.y, 170 + 100 * 0.95, 0.1)
end)

check.run("fieldcam: room squeeze, free eye, hysteresis, return when the wall goes", function()
	local wz = -90 -- he faces +z, the camera behind at -z: a wall plane z = -90
	local function wall_behind(from, to)
		if to.z >= wz then return false end
		local t = (wz - from.z) / (to.z - from.z)
		return true, V(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t, wz + 5)
	end
	local c = FieldCam.new()
	FieldCam.start(c, V(0, 251, -420), V(0, 170, 0), 1.5, 420, p)
	local o
	for _ = 1, 600 do o = FieldCam.frame(c, {}, p, wall_behind) end
	local shown = FieldCam.shown_dist(c.look, c.eye)
	assert(o.eyeTHit, "hit")
	check.near(shown, 85, 1.5)
	check.near(c.dist, 420, 1e-3) -- a hit never changes KH2's orbit distance
	check.near(c.eye.y - c.look.y, 85 * 81.2 / 420, 1.5) -- on the look -> eye line: head height
	local fe = FieldCam.free_eye(c)
	check.near(fe.z, c.look.z - 420, 1.5)
	check.near(fe.y - c.look.y, 81.2, 1.5)
	local sq = FieldCam.squeeze()
	check.eq(FieldCam.squeeze_update(sq, true, shown, 250, 260), true)
	check.eq(FieldCam.squeeze_update(sq, true, 255, 250, 260), true) -- hysteresis: stays until over 260
	check.eq(FieldCam.squeeze_update(sq, true, 261, 250, 260), false)
	check.eq(FieldCam.squeeze_update(sq, true, 255, 250, 260), false) -- re-enters only under 250
	check.eq(FieldCam.squeeze_update(sq, false, 100, 250, 260), false) -- no wall hit
	for _ = 1, 600 do o = FieldCam.frame(c, {}, p) end
	check.near(FieldCam.shown_dist(c.look, c.eye), 420, 2.0)
	check.near(c.eye.y - c.look.y, 81.2, 2.5)
end)

-- ---- the brief's interface: FieldCam.step(cam, {target, yaw_in, pitch_in, mouse_dx, mouse_dy}) -> {pos, ang} ----
check.run("fieldcam step: first call starts behind Sora at the default distance and settles to the rest pose", function()
	local cam = FieldCam.new()
	local feet = V(10, 0, 20)
	local r
	for _ = 1, 600 do r = FieldCam.step(cam, { target = feet, face_yaw = 0 }) end
	check.near(cam.dist, 420, 1e-3)
	check.near(math.abs(cam.yaw), PI, 1e-3)
	check.near(r.pos.z - feet.z, -420, 1.5)
	check.near(r.ang.pitch, 10.94 * DEG, 0.3 * DEG)
	check.near(math.abs(r.ang.yaw), 0, 1e-3) -- looking from behind toward +z
	check.near(r.fov, 1.5, 0.002)
end)

check.run("fieldcam step: yaw_in = KH2's right stick x (3 deg per frame), pitch_in = KH2's zoom (stick up = closer)", function()
	local cam = FieldCam.new()
	for _ = 1, 600 do FieldCam.step(cam, { target = V(), face_yaw = 0 }) end
	local y0 = cam.yaw
	FieldCam.step(cam, { target = V(), face_yaw = 0, yaw_in = 1 })
	check.near(FieldCam.wrap(cam.yaw - y0), 3 * DEG, 1e-3)
	FieldCam.step(cam, { target = V(), face_yaw = 0, pitch_in = 1 })
	check.near(cam.dist, 412, 1e-3)
	FieldCam.step(cam, { target = V(), face_yaw = 0, pitch_in = -0.5 })
	check.near(cam.dist, 416, 1e-3)
end)

check.run("fieldcam step: mouse turns like the stick, blocks the auto turn that frame (GUESS rule)", function()
	local cam = FieldCam.new()
	for _ = 1, 600 do FieldCam.step(cam, { target = V(), face_yaw = 0 }) end
	local y0 = cam.yaw
	local r = FieldCam.step(cam, { target = V(), face_yaw = 0, mouse_dx = 0.1, moved = true, ly = -1 })
	check.eq(r.out.autoTurn, false)
	check.near(FieldCam.wrap(cam.yaw - y0), 0.1, 1e-4)
	FieldCam.step(cam, { target = V(), face_yaw = 0, mouse_dy = 3 * DEG }) -- one stick frame's worth = one zoom step
	check.near(cam.dist, 428, 1e-3)
end)

check.run("fieldcam run: n substeps share one input, so the auto turn runs at full speed at 30 fps", function()
	-- the review's fix-round-1 bug: moved sampled per substep made substeps 2..n see moved = false
	local a, b = FieldCam.new(), FieldCam.new()
	local s = { target = V(), face_yaw = 0, moved = true, lx = 1, ly = 0 }
	FieldCam.step(a, s); FieldCam.step(b, s) -- both start behind (yaw pi), then put both at his right side
	a.yaw, a.yawT, b.yaw, b.yawT = PI / 2, PI / 2, PI / 2, PI / 2
	FieldCam.run(a, 2, s) -- one 30 fps render frame = 2 KH2 frames
	FieldCam.step(b, s); FieldCam.step(b, s) -- two 60 fps render frames
	check.near(a.yaw, PI / 2 + 2 * DEG, 1e-4) -- 1 deg per KH2 frame (as the auto-turn case), twice
	check.near(a.yaw, b.yaw, 1e-9)
	local last, prev = FieldCam.run(a, 3, { target = V(), face_yaw = 0, mouse_dx = 0.1 })
	assert(last and prev, "two results")
	check.near(FieldCam.wrap(a.yaw - (PI / 2 + 2 * DEG)), 0.1, 1e-4) -- the mouse counts once, not 3 times
	check.eq(FieldCam.run(a, 0, s), nil)
end)

check.run("fieldcam: collide gets the pass number (1 = targets, 2 = followed eye)", function()
	local c = settled(p, V(), PI, 10)
	local seen = {}
	FieldCam.frame(c, {}, p, function(from, to, pass) seen[#seen + 1] = pass; return false end)
	check.eq(seen[1], 1)
	check.eq(seen[2], 2)
end)

check.run("fieldcam: params rows are tagged", function()
	local names = { "camFovH", "camFrameW", "camFrameH", "camDistDef", "camDistLock", "camDistMin", "camDistMax",
		"camHeightK", "camLookUp", "camEyeDrop", "camYawRate", "camStickRate", "camZoomRate", "camZoomScale",
		"camAutoK0", "camAutoKRun", "camAutoYMax", "camRelaxStep", "camRelaxMin", "camK0", "camKRun", "camKHalf",
		"camLookExtra", "camFovRest", "camSpringVel", "camSpringGain", "camSpringRest", "camWallMargin",
		"camRigAvg", "camMouseZoomPerRad", "camHull", "camR2Held" }
	for _, n in ipairs(names) do
		local row = Params[n]
		assert(row and type(row.value) == "number" and type(row.unit) == "string", n .. " missing")
		assert(row.src:match(check.EXE) or row.src:match("^DATA ") or row.src:match("^PUBLIC ")
			or row.src == "GUESS", n .. " bad tag " .. tostring(row.src))
	end
	check.near(Params.camYawRate.value, 10 * DEG, 1e-12)
	check.near(Params.camStickRate.value, 3 * DEG, 1e-12)
	check.eq(Params.camRigAvg.src, "GUESS", "rig avg is Dusklight's")
	check.eq(Params.camMouseZoomPerRad.src, "GUESS", "mouse zoom is not KH2")
end)
