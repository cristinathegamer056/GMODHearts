-- Tests for core/shouldercam.lua: the over-the-shoulder camera with a gun out (weapons plan task 9, spec 6.5, G11).
local check = require("lib.check")
local SC = require("kh2sora.core.shouldercam")

local function ok_(c, msg) check.eq(c, true, msg) end
local function near3(a, b, eps, msg)
	check.near(a[1], b[1], eps, (msg or "") .. " x")
	check.near(a[2], b[2], eps, (msg or "") .. " y")
	check.near(a[3], b[3], eps, (msg or "") .. " z")
end

check.run("constants (GUESS): back 85, right 22, up 50, fov 70, blend 0.25 s", function()
	check.eq(SC.BACK, 85)
	check.eq(SC.RIGHT, 22)
	check.eq(SC.UP, 50)
	check.eq(SC.FOV, 70)
	check.eq(SC.BLEND, 0.25)
end)

check.run("eye: yaw 0 pitch 0 = pos + (-85, -22, 50)", function()
	near3(SC.eye({ 10, 20, 30 }, 0, 0), { 10 - 85, 20 - 22, 30 + 50 }, 1e-9)
end)

check.run("eye: yaw 90 pitch 0 = pos + (22, -85, 50)", function()
	near3(SC.eye({ 0, 0, 0 }, 90, 0), { 22, -85, 50 }, 1e-9)
end)

check.run("eye: pitch orbits the shoulder pivot (down = above and closer, up = below), right offset level", function()
	-- GMod pitch + = looking down: the eye rises behind the pivot
	near3(SC.eye({ 0, 0, 0 }, 0, 90), { 0, -22, 50 + 85 }, 1e-9, "pitch 90")
	near3(SC.eye({ 0, 0, 0 }, 0, -90), { 0, -22, 50 - 85 }, 1e-9, "pitch -90")
	local e = SC.eye({ 0, 0, 0 }, 0, 30)
	check.near(e[1], -85 * math.cos(math.rad(30)), 1e-9)
	check.near(e[3], 50 + 85 * math.sin(math.rad(30)), 1e-9)
end)

check.run("blend: 0 -> 1 in 0.25 s of on, 1 -> 0 in 0.25 s of off, never overshoots", function()
	local w = 0
	for _ = 1, 15 do w = SC.blend(w, true, 1 / 60) end -- 0.25 s at 60 fps
	check.near(w, 1, 1e-9, "on 0.25 s")
	check.eq(SC.blend(1, true, 0.1), 1, "no overshoot past 1")
	check.near(SC.blend(0, true, 0.125), 0.5, 1e-9, "half way")
	for _ = 1, 15 do w = SC.blend(w, false, 1 / 60) end
	check.near(w, 0, 1e-9, "off 0.25 s")
	check.eq(SC.blend(0, false, 0.1), 0, "no overshoot past 0")
	check.eq(SC.blend(0.9, true, 1), 1, "big step clamps")
	check.eq(SC.blend(0.1, false, 1), 0, "big step clamps")
	check.eq(SC.blend(0.5, true, 0), 0.5, "dt 0")
end)

check.run("blend: monotonic every step, exactly 0 / 1 at the ends", function()
	local w, last = 0, 0
	for _ = 1, 40 do
		w = SC.blend(w, true, 0.013)
		assert(w >= last and w <= 1, "on step out of range: " .. w)
		last = w
	end
	check.eq(w, 1)
	for _ = 1, 40 do
		w = SC.blend(w, false, 0.013)
		assert(w <= last and w >= 0, "off step out of range: " .. w)
		last = w
	end
	check.eq(w, 0)
end)

check.run("wanted: gun, alive, not in a vehicle, not EngineMoves (W8), no lock, feature on", function()
	local base = { feature = true, kind = "gun", alive = true, vehicle = false, engine = false, lock = false }
	check.eq(SC.wanted(base), true)
	local function with(k, v)
		local t = {}
		for a, b in pairs(base) do t[a] = b end
		t[k] = v
		return SC.wanted(t)
	end
	check.eq(with("feature", false), false, "feature 0")
	for _, k in ipairs({ "keyblade", "melee", "melee_hold", "plain" }) do check.eq(with("kind", k), false, k) end
	check.eq(with("kind", nil), false, "no weapon")
	check.eq(with("alive", false), false, "dead")
	check.eq(with("vehicle", true), false, "vehicle")
	check.eq(with("engine", true), false, "noclip / ladder / water")
	check.eq(with("lock", true), false, "lock camera wins")
end)

check.run("mix: w 0 = field, w 1 = shoulder, mid lerps; yaw takes the short way round", function()
	local f = { pos = { 0, 0, 0 }, ang = { 10, 170, 0 }, fov = 80 }
	local s = { pos = { 100, -50, 20 }, ang = { -10, -170, 0 }, fov = 70 }
	local m0, m1 = SC.mix(f, s, 0), SC.mix(f, s, 1)
	near3(m0.pos, f.pos, 1e-9, "w0 pos")
	near3(m0.ang, f.ang, 1e-9, "w0 ang")
	check.eq(m0.fov, 80)
	near3(m1.pos, s.pos, 1e-9, "w1 pos")
	check.near(m1.ang[1], -10, 1e-9)
	check.near((m1.ang[2] - -170 + 540) % 360 - 180, 0, 1e-9, "w1 yaw")
	check.eq(m1.fov, 70)
	local h = SC.mix(f, s, 0.5)
	near3(h.pos, { 50, -25, 10 }, 1e-9, "half pos")
	check.near(h.ang[1], 0, 1e-9, "half pitch")
	check.near((h.ang[2] - 180 + 540) % 360 - 180, 0, 1e-9, "half yaw = 180 (short way), not 0")
	check.near(h.fov, 75, 1e-9)
end)

check.run("crosshair: GMod's crosshair only at w = 1", function()
	check.eq(SC.crosshair(1), true)
	check.eq(SC.crosshair(0.999), false)
	check.eq(SC.crosshair(0), false)
end)

-- ---- fix round 1
check.run("step: dead or in a vehicle cuts w to 0 at once (no blend tail from the death / vehicle view)", function()
	check.eq(SC.step(1, true, 1 / 60, true), 0, "cut while on")
	check.eq(SC.step(0.5, false, 1 / 60, true), 0, "cut while blending out")
	check.near(SC.step(0.5, true, 0.125, false), 1, 1e-9, "no cut = blend")
	check.near(SC.step(0.5, false, 0.125, false), 0, 1e-9)
end)

check.run("aim constants (GUESS): range 8192, near 24, max deviation 30 deg, pad 180 / 120 deg/s", function()
	check.eq(SC.RANGE, 8192)
	check.eq(SC.NEAR, 24)
	check.eq(SC.MAXDEV, 30)
	check.eq(SC.PAD_YAW, 180)
	check.eq(SC.PAD_PITCH, 120)
end)

check.run("aim_dir: from the shoot pos to the crosshair point", function()
	local d = SC.aim_dir({ 0, 0, 0 }, { 300, 0, 0 }, { 1, 0, 0 })
	near3(d, { 1, 0, 0 }, 1e-9, "straight")
	-- the earlier miss case: crosshair line 22 u right of the eye line, target 335 u ahead
	d = SC.aim_dir({ 0, 0, 0 }, { 335, -22, 0 }, { 1, 0, 0 })
	local l = math.sqrt(335 * 335 + 22 * 22)
	near3(d, { 335 / l, -22 / l, 0 }, 1e-9, "toward the point")
	check.near(d[1] * d[1] + d[2] * d[2] + d[3] * d[3], 1, 1e-9, "unit")
end)

check.run("aim_dir: nil (eye line) when the point is nearer than the muzzle, behind, or too far off the view", function()
	check.eq(SC.aim_dir({ 0, 0, 0 }, { 20, 0, 0 }, { 1, 0, 0 }), nil, "20 u ahead < NEAR")
	check.eq(SC.aim_dir({ 0, 0, 0 }, { -50, 0, 0 }, { 1, 0, 0 }), nil, "behind")
	check.eq(SC.aim_dir({ 0, 0, 0 }, { 30, -30, 0 }, { 1, 0, 0 }), nil, "45 deg off (past MAXDEV + DEV_BLEND)")
	check.eq(SC.aim_dir({ 0, 0, 0 }, { 0, 0, 0 }, { 1, 0, 0 }), nil, "on the shoot pos")
	assert(SC.aim_dir({ 0, 0, 0 }, { 100, -22, 0 }, { 1, 0, 0 }) ~= nil, "100 u target (12 deg) is steered")
end)

-- ---- T11 fix round 4 (re-review 3 I-4): no jump at NEAR / MAXDEV, the drawn offset eased
local function angBetween(a, b)
	local d = a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
	if d > 1 then d = 1 elseif d < -1 then d = -1 end
	return math.deg(math.acos(d))
end
local function aimOrEye(src, pt, fwd)
	return SC.aim_dir(src, pt, fwd) or fwd
end

check.run("aim_weight (fix round 5): 0 nearer than NEAR, 1 up to MAXDEV, 0 at MAXDEV + DEV_BLEND (GUESS 10 deg)", function()
	check.eq(SC.DEV_BLEND, 10)
	check.eq(SC.aim_weight(SC.NEAR - 0.01, 0), 0)
	check.eq(SC.aim_weight(SC.NEAR, 0), 1)
	check.eq(SC.aim_weight(500, SC.MAXDEV), 1)
	check.eq(SC.aim_weight(500, SC.MAXDEV + SC.DEV_BLEND), 0)
	check.near(SC.aim_weight(500, SC.MAXDEV + SC.DEV_BLEND / 2), 0.5, 1e-9, "half way")
end)

check.run("aim_dir (re-review 4 I-5): every point >= NEAR ahead and <= MAXDEV off gets EXACTLY the line to it", function()
	local fwd, src = { 1, 0, 0 }, { 0, 0, 0 }
	local n, worst = 0, 0
	for along = SC.NEAR, 400, 1 do
		for _, dev in ipairs({ 0, 5, 12, 20, 25, 28, 29.5, SC.MAXDEV - 1e-6 }) do
			for _, rot in ipairs({ 0, 90, 180, 270 }) do -- right, up, left, down
				local lat = along * math.tan(math.rad(dev))
				local pt = { along, -lat * math.cos(math.rad(rot)), lat * math.sin(math.rad(rot)) }
				local d, w = SC.aim_dir(src, pt, fwd)
				assert(d, "point accepted")
				local l = math.sqrt(pt[1] * pt[1] + pt[2] * pt[2] + pt[3] * pt[3])
				worst = math.max(worst, math.abs(d[1] - pt[1] / l), math.abs(d[2] - pt[2] / l), math.abs(d[3] - pt[3] / l))
				check.eq(w, 1)
				n = n + 1
			end
		end
	end
	ok_(worst < 1e-12, "exact: worst component error " .. worst .. " over " .. n .. " points")
	-- the 50 u case of the live check: crosshair line 22 u right, point 50 u ahead (23.7 deg): exact
	local d = SC.aim_dir(src, { 50, -22, 0 }, fwd)
	local l = math.sqrt(50 * 50 + 22 * 22)
	near3(d, { 50 / l, -22 / l, 0 }, 1e-12, "50 u ahead")
end)

check.run("aim_dir: continuous across MAXDEV (blend past it; the old code jumped ~30 deg); hard cut at NEAR", function()
	local fwd, src = { 1, 0, 0 }, { 0, 0, 0 }
	-- a point on the crosshair line (22 u right of the shoot pos) coming in from 300 u to 5 u: exact down to 38 u
	-- (30 deg), blended to 26.2 u (40 deg), then the eye line, before NEAR
	local prev, worst = nil, 0
	for x = 300, 5, -0.25 do
		local d = aimOrEye(src, { x, -22, 0 }, fwd)
		if prev then worst = math.max(worst, angBetween(prev, d)) end
		prev = d
	end
	ok_(worst < 1.5, "worst step " .. worst .. " deg per 0.25 u")
	prev, worst = nil, 0
	for y = 0, -80, -0.1 do -- sideways at 60 u ahead, sliding off the view
		local d = aimOrEye(src, { 60, y, 5 }, fwd)
		if prev then worst = math.max(worst, angBetween(prev, d)) end
		prev = d
	end
	ok_(worst < 0.5, "worst sideways step " .. worst .. " deg per 0.1 u")
	near3(aimOrEye(src, { 30, 0, 0 }, fwd), fwd, 1e-9, "on the eye line")
	check.eq(SC.aim_dir(src, { SC.NEAR - 0.1, 0, 0 }, fwd), nil, "nearer than NEAR: the eye line")
end)

check.run("aim_dir: in the band (MAXDEV..+DEV_BLEND) part way, unit, weight < 1", function()
	local fwd = { 1, 0, 0 }
	local d, w = SC.aim_dir({ 0, 0, 0 }, { 30, -22, 0 }, fwd) -- 36.3 deg off
	assert(d ~= nil)
	ok_(w > 0 and w < 1, "weight " .. w)
	check.near(d[1] * d[1] + d[2] * d[2] + d[3] * d[3], 1, 1e-9, "unit")
	local a = angBetween(d, fwd)
	ok_(a > 0 and a < 36.3, "between the eye line and the point: " .. a)
end)

check.run("ease: time constant AIM_EASE (GUESS 0.08 s), 0 dt keeps, converges, no overshoot", function()
	check.eq(SC.AIM_EASE, 0.08)
	check.eq(SC.ease(5, 20, 0), 5)
	check.near(SC.ease(0, 10, SC.AIM_EASE), 10 * (1 - math.exp(-1)), 1e-9)
	local v = 0
	for _ = 1, 120 do v = SC.ease(v, 18, 1 / 120) end
	check.near(v, 18, 1e-3, "settled after 1 s")
	-- a target flickering 18 <-> 0 deg every frame at 110 fps moves the eased value only a little per frame
	v = 9
	local worst = 0
	for i = 1, 200 do
		local n = SC.ease(v, (i % 2 == 0) and 18 or 0, 1 / 110)
		worst = math.max(worst, math.abs(n - v))
		v = n
	end
	ok_(worst < 1.5, "per-frame swing " .. worst .. " deg (the raw target swings 18)")
end)

check.run("pad_turn: right stick right = view right (yaw down), up = look up (pitch down), clamped", function()
	local p, y = SC.pad_turn(0, 90, 1, 0, 0.5)
	check.near(p, 0, 1e-9)
	check.near(y, 0, 1e-9, "90 - 180 * 0.5")
	p, y = SC.pad_turn(0, 90, 0, 1, 0.25)
	check.near(p, -30, 1e-9, "up 0.25 s")
	check.near(y, 90, 1e-9)
	p = SC.pad_turn(80, 0, 0, -1, 1)
	check.eq(p, 89, "clamped down")
	p = SC.pad_turn(-80, 0, 0, 1, 1)
	check.eq(p, -89, "clamped up")
	p, y = SC.pad_turn(10, 20, 0, 0, 1)
	check.eq(p, 10)
	check.eq(y, 20)
end)

-- ---- follow-up: all aims (projectiles keep their throw, turned by the eye line -> crosshair rotation)
check.run("rotate: takes from onto to, keeps length, turns a throw arc with it", function()
	local s = math.sqrt(0.5)
	near3(SC.rotate({ 1, 0, 0 }, { 1, 0, 0 }, { s, s, 0 }), { s, s, 0 }, 1e-9, "from -> to")
	near3(SC.rotate({ 1200, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 }), { 0, 1200, 0 }, 1e-9, "speed kept")
	-- a throw with an upward part, turned 90 deg left: the up part stays up
	near3(SC.rotate({ 1000, 0, 200 }, { 1, 0, 0 }, { 0, 1, 0 }), { 0, 1000, 200 }, 1e-9, "arc kept")
	near3(SC.rotate({ 3, 4, 5 }, { 0, 0, 1 }, { 0, 0, 1 }), { 3, 4, 5 }, 1e-9, "same direction = unchanged")
	near3(SC.rotate({ 3, 4, 5 }, { 1, 0, 0 }, { -1, 0, 0 }), { 3, 4, 5 }, 1e-9, "opposite: no rotation (guarded)")
end)

-- ---- fix round: double steer, lob onto the crosshair
check.run("cam_angles: a view-steered command's original angles win over the turned eye angles", function()
	local eye, orig = { 5, 60, 0 }, { 0, 90, 0 }
	check.eq(SC.cam_angles(eye, orig), orig, "steered: the camera's angles")
	check.eq(SC.cam_angles(eye, nil), eye, "not steered: the eye angles")
end)

check.run("lob: lower arc onto a level target in range (sin 2a = g d / v^2)", function()
	local d, deg, inr = SC.lob({ 0, 0, 0 }, { 335, 0, 0 }, 1000, 400)
	check.eq(inr, true)
	check.near(deg, math.deg(0.5 * math.asin(400 * 335 / 1e6)), 1e-6, "lower of the two angles")
	check.near(d[1], math.cos(math.rad(deg)), 1e-9)
	check.near(d[2], 0, 1e-9)
	check.near(d[3], math.sin(math.rad(deg)), 1e-9)
end)

check.run("lob: the arc lands on the target (simulated), target above / below, any yaw", function()
	for _, t in ipairs({ { 0, 300, 40 }, { -200, -150, -60 }, { 400, 400, 0 } }) do
		local v, g = 1200, 600
		local d, _, inr = SC.lob({ 0, 0, 0 }, t, v, g)
		check.eq(inr, true)
		local hd = math.sqrt(t[1] * t[1] + t[2] * t[2])
		local vh = v * math.sqrt(d[1] * d[1] + d[2] * d[2])
		local tt = hd / vh
		check.near(v * d[1] * tt, t[1], 1e-6, "x")
		check.near(v * d[2] * tt, t[2], 1e-6, "y")
		check.near(v * d[3] * tt - 0.5 * g * tt * tt, t[3], 1e-6, "z")
	end
end)

check.run("lob: out of range = the max-range angle (45 deg level, lower for a target below)", function()
	local _, deg, inr = SC.lob({ 0, 0, 0 }, { 5000, 0, 0 }, 1000, 400)
	check.eq(inr, false)
	check.near(deg, 45, 1e-9)
	local _, deg2 = SC.lob({ 0, 0, 0 }, { 9000, 0, -500 }, 1000, 400)
	assert(deg2 < 45, "below: flatter than 45, got " .. deg2)
	local d0 = SC.lob({ 0, 0, 0 }, { 0, 0, 100 }, 1000, 400)
	check.eq(d0, nil, "straight above: no horizontal direction")
	local dz = SC.lob({ 0, 0, 0 }, { 300, 0, 0 }, 1000, 0)
	check.near(dz[1], 1, 1e-9, "no gravity: straight at it")
end)

-- ---- lob with drag (frag: VPhysics air drag, measured on g2)
local function simLand(src, dir, v, g, k, h)
	-- the same integration as SC.lob_drag: returns the horizontal distance where the arc comes down through height h
	local x, z, vx, vz = 0, 0, v * math.sqrt(dir[1] ^ 2 + dir[2] ^ 2), v * dir[3]
	local dt = SC.LOB_DT
	for _ = 1, 2000 do
		local s = math.sqrt(vx * vx + vz * vz)
		local nx, nz = vx - k * s * vx * dt, vz - (g + k * s * vz) * dt
		local px, pz = x + nx * dt, z + nz * dt
		if nz < 0 and pz <= h and z > h then return x + (px - x) * (z - h) / (z - pz) end
		x, z, vx, vz = px, pz, nx, nz
	end
end

check.run("lob_drag: constants (frag drag measured on g2, step = a server tick)", function()
	check.near(SC.FRAG_DRAG, 5e-4, 1e-12)
	check.near(SC.LOB_DT, 1 / 66, 1e-12)
end)

check.run("lob_drag: the dragged arc lands on the target (lower arc), level and below", function()
	for _, t in ipairs({ { 0, 335, 0 }, { 300, 300, -50 }, { 0, 700, 0 } }) do
		local d, deg, inr = SC.lob_drag({ 0, 0, 0 }, t, 1200, 600, SC.FRAG_DRAG)
		check.eq(inr, true, "in range " .. t[2])
		assert(deg < 45, "lower arc, got " .. deg)
		local hd = math.sqrt(t[1] ^ 2 + t[2] ^ 2)
		check.near(simLand({ 0, 0, 0 }, d, 1200, 600, SC.FRAG_DRAG, t[3]), hd, 1.0, "lands at " .. hd)
		check.near(math.atan2(d[2], d[1]), math.atan2(t[2], t[1]), 1e-9, "yaw toward the target")
	end
	-- drag needs a steeper launch than vacuum for the same far target
	local _, dv = SC.lob({ 0, 0, 0 }, { 0, 700, 0 }, 1200, 600)
	local _, dd = SC.lob_drag({ 0, 0, 0 }, { 0, 700, 0 }, 1200, 600, SC.FRAG_DRAG)
	assert(dd > dv, "drag steeper: " .. dd .. " vs " .. dv)
end)

check.run("lob_drag: out of range = the best measured angle (below 45 with drag); k 0 = SC.lob", function()
	local d, deg, inr = SC.lob_drag({ 0, 0, 0 }, { 0, 5000, 0 }, 1200, 600, SC.FRAG_DRAG)
	check.eq(inr, false)
	assert(deg < 45 and deg > 20, "best angle with drag, got " .. deg)
	local far = simLand({ 0, 0, 0 }, d, 1200, 600, SC.FRAG_DRAG, 0)
	for _, a in ipairs({ deg - 3, deg + 3 }) do
		local r = math.rad(a)
		local o = simLand({ 0, 0, 0 }, { 0, math.cos(r), math.sin(r) }, 1200, 600, SC.FRAG_DRAG, 0)
		assert(o <= far + 0.5, "the chosen angle reaches furthest")
	end
	local a1 = select(2, SC.lob_drag({ 0, 0, 0 }, { 335, 0, 0 }, 1000, 400, 0))
	local a2 = select(2, SC.lob({ 0, 0, 0 }, { 335, 0, 0 }, 1000, 400))
	check.near(a1, a2, 1e-9, "no drag: the vacuum solution")
end)

check.run("lob_drag: a point above that no angle reaches = nil (early exit when the arc falls below it)", function()
	check.eq(SC.lob_drag({ 0, 0, 0 }, { 0, 300, 5000 }, 1200, 600, SC.FRAG_DRAG), nil)
	local d, _, inr = SC.lob_drag({ 0, 0, 0 }, { 0, 300, 100 }, 1200, 600, SC.FRAG_DRAG)
	check.eq(inr, true, "a reachable point above still solves")
	-- its apex lies past the point: the arc goes through it on the way up (the old descending-only bisection missed it
	-- by 234 u, found in task 10)
	local x, z, vx, vz = 0, 0, 1200 * math.sqrt(d[1] ^ 2 + d[2] ^ 2), 1200 * d[3]
	local k, g, dt = SC.FRAG_DRAG, 600, SC.LOB_DT
	local zh
	for _ = 1, 2000 do
		local s = math.sqrt(vx * vx + vz * vz)
		local nx, nz = vx - k * s * vx * dt, vz - (g + k * s * vz) * dt
		local px, pz = x + nx * dt, z + nz * dt
		if px >= 300 then zh = z + (pz - z) * (300 - x) / (px - x) break end
		x, z, vx, vz = px, pz, nx, nz
	end
	check.near(zh, 100, 1.0, "passes through the point")
	for _, t in ipairs({ { 0, 400, 200 }, { 0, 600, 50 } }) do
		local e, deg, ok = SC.lob_drag({ 0, 0, 0 }, t, 1200, 600, SC.FRAG_DRAG)
		check.eq(ok, true)
		assert(deg < 60, "lowest arc, got " .. deg)
		assert(e[2] > 0, "toward it")
	end
end)

-- task 10 fix round 1 (review Important): steep targets above Sora; the arc's height at the target's distance must be
-- the target's height (lob_drag said in_range at 44.4 deg with the arc 57 u below at d=100, h=150)
local function heightAt(dir, v, g, k, d)
	local x, z, vx, vz = 0, 0, v * math.sqrt(dir[1] ^ 2 + dir[2] ^ 2), v * dir[3]
	local dt = SC.LOB_DT
	for _ = 1, 20000 do
		local s = math.sqrt(vx * vx + vz * vz)
		local nx, nz = vx - k * s * vx * dt, vz - (g + k * s * vz) * dt
		local px, pz = x + nx * dt, z + nz * dt
		if px >= d then return z + (pz - z) * (d - x) / (px - x) end
		x, z, vx, vz = px, pz, nx, nz
	end
end

check.run("lob_drag: steep targets above (d=100 h=150, d=60 h=200): the arc passes through them", function()
	for _, t in ipairs({ { 100, 150 }, { 60, 200 } }) do
		local d, deg, inr = SC.lob_drag({ 0, 0, 0 }, { 0, t[1], t[2] }, 1200, 600, SC.FRAG_DRAG)
		check.eq(inr, true, "in range " .. t[1] .. "/" .. t[2])
		check.near(heightAt(d, 1200, 600, SC.FRAG_DRAG, t[1]), t[2], 1.0, "height at d, deg " .. deg)
		assert(deg > 56, "steeper than the line to it, got " .. deg)
	end
end)

check.run("lob (vacuum): steep targets above: the arc passes through them", function()
	for _, t in ipairs({ { 100, 150 }, { 60, 200 } }) do
		local d, deg, inr = SC.lob({ 0, 0, 0 }, { 0, t[1], t[2] }, 1200, 600)
		check.eq(inr, true)
		local c, s = math.sqrt(d[1] ^ 2 + d[2] ^ 2), d[3]
		local tt = t[1] / (1200 * c)
		check.near(1200 * s * tt - 300 * tt * tt, t[2], 0.01, "height at d, deg " .. deg)
	end
end)

check.run("lob_drag: too high to reach = out of range or nil, never in range", function()
	local _, _, inr = SC.lob_drag({ 0, 0, 0 }, { 0, 50, 1500 }, 1200, 600, SC.FRAG_DRAG)
	assert(inr ~= true, "1500 u up is out of reach")
end)

-- task 11 fix round 1 (review M2 / M3 / M8)
check.run("frag_landing: floor contact stops, wall / body drops, no ground falls", function()
	check.eq(SC.frag_landing(false, -0.95, 0, 30, 3, 4), "stop", "floor contact high above the trace ground (a prop top)")
	check.eq(SC.frag_landing(false, -0.2, 0, 3, 3, 4), "drop", "wall contact near the ground is still a wall")
	check.eq(SC.frag_landing(false, nil, 0, 5, 3, 4), "stop", "no normal: within the gap of the ground")
	check.eq(SC.frag_landing(false, nil, 0, 20, 3, 4), "drop", "no normal: above the gap")
	check.eq(SC.frag_landing(true, nil, 0, 3, 3, 4), "drop", "a body never stops it")
	check.eq(SC.frag_landing(true, nil, nil, 3, 3, 4), "fall", "no ground below: plain physics")
	check.eq(SC.frag_landing(false, -0.2, nil, 3, 3, 4), "fall")
end)
