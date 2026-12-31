-- KH2's normal (unlocked) field camera, camera mode 0. Pure: no GMod globals.
-- Under GMod: local FieldCam = include("kh2sora/core/fieldcam.lua").
--
-- Port of Dusklight Hearts core\kh2fieldcam.{hpp,cpp} and the helpers it uses from core\kh2lockcam.cpp (wrap,
-- approach, yaw_of, spring), read-only. Every number is a core/params.lua row (Task 14 block, EXE-tagged from the exe
-- read-out in those headers; GUESS where not KH2). KH2 (re: = rva in "KINGDOM HEARTS II FINAL MIX.exe"):
--   frame start (EXE): prevLookT = lookT, prevEyeT = eyeT, prevFovT = fovT.
--   right stick, only while Sora is controllable:
--     reset bit (R3): yawT = behind Sora (EXE), dist = default; with the LEFT stick held it snaps (EXE).
--     else x: yaw = yawT = yaw + 3 deg * |stick| (the turn sticks).
--     zoom (EXE): dist += 8 * |stick| * vscale, clamped [min, max].
--   auto turn behind Sora (EXE tail): no reset, auto on, Sora moved, left stick held, right stick idle, left y
--     < 0.9 (KH2 y + = down): yaw = yawT = approach(yaw, behind, 2 (|lx| + 1)(|ly| + 1)|l| (0.25 deg + (run - 8) *
--     0.01 deg)); dist steps 0.5 toward the default when 1 or more away.
--   look target: feet + 170 up. orbit (EXE): yaw = approach(yaw, yawT, 10 deg); eyeT = lookT + (sin yaw, 0,
--     cos yaw) * dist, eyeT.y = lookT.y - 150 + (dist - min)^2 * hk.
--   collision (EXE) on lookT -> eyeT; follow (EXE, spring EXE); collision again on look -> eye
--     (case 0: a hit also becomes eyeT). A hit never changes dist.
--   fov: 1.5 rad horizontal over KH2's 640 x 480 frame = 69.9 deg vertical.
-- KH2 collides only with the map's own camera-collision mesh (EXE); a host has no such mesh, so the glue's
-- collide() uses the host's geometry (our notes).
--
-- Units and axes as core/loco.lua: KH cm, rad, one frame() = 1 GFR. Vectors {x, y, z}: y up, yaw = atan2(x, z).
-- KH2's yaw turns CLOCKWISE seen from above (x = the yaw +pi/2 direction = right of z), so the eye at
-- look + (sin yaw, 0, cos yaw) * dist swings clockwise as yaw rises: yaw + = the view turns RIGHT. That is a mirror of
-- GMod's counter-clockwise yaw: a host maps axes with core/movemath.lua (to_gmod / from_gmod / cam_yaw), the frame
-- the move glue uses (project decision); a plain rotation (KH x = GMod y) would mirror the camera against the movement.
--
-- API
--   FieldCam.v3(x, y, z) -> {x, y, z}
--   FieldCam.preset(idx) -> p (plain numbers; idx 0..3 = the table EXE, unknown = 0)
--   FieldCam.fovy_deg(p), FieldCam.kh2_axis(v -1..1) -> KH2 axis (per-axis dead zone 60/127.5, rescaled)
--   FieldCam.new() -> cam (inactive); FieldCam.start(cam, eye, look, fovH, dist, p)
--   FieldCam.frame(cam, in, p[, collide]) -> out          one KH2 frame
--     in  = { feet, faceYaw, moved, lx, ly (KH2 axes, ly + = down), rTurn (+ = yaw up), rZoom (+ = farther), rMag,
--             stickOk = true, reset (true = R3, "cut" = a script's camera_reset), autoOn = true, zoomOn = true, run = 8 }   (all optional)
--     collide(from, to, pass) -> hit, newTo   (newTo = the pushed-off point; pass 1 = EXE on the targets,
--                                              pass 2 = EXE case 0 on the followed look -> eye)
--     out = { reset, snapped, autoTurn, autoStep, eyeTHit, eyeHit }
--   FieldCam.step(cam, s) -> { pos = eye, look, ang = { pitch (+ = down), yaw (view, atan2(x, z)) }, fov, out }
--     s = { target = feet (KH cm), yaw_in, pitch_in (KH2 right stick axes, yaw_in + = yaw up, pitch_in + = stick up =
--           closer), mouse_dx (rad of turn, + = yaw up), mouse_dy (rad, + = farther), face_yaw, moved, lx, ly, reset,
--           auto_on, stick_ok, run, collide, p }
--     The first call starts the camera behind face_yaw at the default distance.
--   FieldCam.behind(cam, feet, face_yaw, p[, dist])   the same start by itself (after an event's camera: EXE)
--   FieldCam.run(cam, n, s) -> last, prev   n KH2 frames with the SAME input s (the host samples its input once per
--     rendered frame; every substep sees the same moved / sticks), mouse and reset only on the first. prev = the result before
--     last (the last of the previous call when n == 1 is the caller's to keep). n == 0 -> nil.
--   FieldCam.pitch_deg(cam), wrap, approach, yaw_of, spring, shown_dist, free_eye
--   Dusklight's TP-only helpers, ported with their tests (not used by the GMod glue):
--     squeeze() / squeeze_update(sq, hit, shown, enter, leave); distance_rig() / rig_place(r, center, yaw, feet, p)
local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end

local FieldCam = {}

local PI = math.pi
local abs, sqrt, sin, cos, min, max = math.abs, math.sqrt, math.sin, math.cos, math.min, math.max

local function V(x, y, z)
	return { x = x or 0, y = y or 0, z = z or 0 }
end
FieldCam.v3 = V

local function sub(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
local function add(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
local function mul(a, s) return V(a.x * s, a.y * s, a.z * s) end
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function copy(a) return V(a.x, a.y, a.z) end

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

local function sign(v)
	if v > 0 then return 1 elseif v < 0 then return -1 end
	return 0
end

function FieldCam.wrap(r) -- KH2 EXE
	while r > PI do r = r - 2 * PI end
	while r < -PI do r = r + 2 * PI end
	return r
end
local wrap = FieldCam.wrap

function FieldCam.approach(cur, tgt, step) -- KH2 EXE
	return wrap(cur + clamp(wrap(tgt - cur), -step, step))
end
local approach = FieldCam.approach

function FieldCam.yaw_of(from, to)
	return math.atan2(to.x - from.x, to.z - from.z)
end

-- KH2 EXE: c + n * ((dot(c - t, (p - t) * k) / |c - t|) * vel + (rest - |c - t|) * gain) * k
function FieldCam.spring(cur, tgt, prevTgt, k, rest)
	local v = sub(cur, tgt)
	local l = sqrt(dot(v, v))
	if l == 0 then return copy(cur) end
	local u = mul(sub(prevTgt, tgt), k)
	local s = ((dot(v, u) / l) * Params.camSpringVel.value + (rest - l) * Params.camSpringGain.value) * k
	return add(cur, mul(v, s / l))
end
local spring = FieldCam.spring

-- the preset table EXE (EXE): fov, default, lock default, min, max, hk
local PRESETS = {
	[1] = { 0.0, 600, 520, 400, 700, 0.005 },
	[2] = { 0.0, 600, 520, 400, 633, 0.005 },
	[3] = { 0.0, 600, 520, 400, 700, 0.005 },
}

function FieldCam.preset(idx)
	local P = Params
	local p = {
		fovH = P.camFovH.value, frameW = P.camFrameW.value, frameH = P.camFrameH.value,
		distDef = P.camDistDef.value, distLock = P.camDistLock.value, distMin = P.camDistMin.value,
		distMax = P.camDistMax.value, heightK = P.camHeightK.value,
		lookUp = P.camLookUp.value, eyeDrop = P.camEyeDrop.value,
		yawRate = P.camYawRate.value, stickRate = P.camStickRate.value, zoomRate = P.camZoomRate.value,
		zoomScale = P.camZoomScale.value,
		autoK0 = P.camAutoK0.value, autoKRun = P.camAutoKRun.value, autoYMax = P.camAutoYMax.value,
		relaxStep = P.camRelaxStep.value, relaxMin = P.camRelaxMin.value,
		k0 = P.camK0.value, kRun = P.camKRun.value, runRef = P.runSpeed.value, kHalf = P.camKHalf.value,
		lookExtra = P.camLookExtra.value, fovRest = P.camFovRest.value, springRest = P.camSpringRest.value,
		wallMargin = P.camWallMargin.value,
		mouseZoomPerRad = P.camMouseZoomPerRad.value,
	}
	local t = PRESETS[idx]
	if t then
		p.fovH, p.distDef, p.distLock, p.distMin, p.distMax, p.heightK = t[1], t[2], t[3], t[4], t[5], t[6]
	end
	return p
end

-- vertical fov (deg) of KH2's horizontal fov on its 4:3 frame. Presets 1..3 store fov 0: fall back to preset 0's
-- (Dusklight's guard, kept: GUESS, the exe read-out does not say what a 0 fov does).
function FieldCam.fovy_deg(p)
	local f = p.fovH > 0 and p.fovH or Params.camFovH.value
	return 2 * math.atan(math.tan(f * 0.5) * p.frameH / p.frameW) * 180 / PI
end

-- KH2's stick axis from -1..1 (EXE): v * 127.5, |v| <= 60 -> 0, else (|v| - 60) / 67.5, sign kept
function FieldCam.kh2_axis(v)
	if type(v) ~= "number" or v ~= v then return 0 end
	local c, dz = Params.stickCenter.value, Params.stickDeadZone.value
	local b = v * c
	if abs(b) <= dz then return 0 end
	return sign(v) * min((abs(b) - dz) / (c - dz), 1)
end

function FieldCam.new()
	return {
		active = false, yaw = 0, yawT = 0, dist = 0, roll = 0, fov = 0, fovT = 0, prevFovT = 0,
		lookT = V(), eyeT = V(), prevLookT = V(), prevEyeT = V(), look = V(), eye = V(), eyeFree = V(), frames = 0,
	}
end

-- begin from the camera as it is (KH2 keeps yaw and distance across modes: EXE only sets the mode)
function FieldCam.start(c, curEye, curLook, curFovH, startDist, p)
	c.active = true
	c.frames = 0
	c.yaw = FieldCam.yaw_of(curLook, curEye)
	c.yawT = c.yaw
	c.dist = clamp(startDist, p.distMin, p.distMax)
	c.eye, c.eyeT, c.prevEyeT = copy(curEye), copy(curEye), copy(curEye)
	c.look, c.lookT, c.prevLookT = copy(curLook), copy(curLook), copy(curLook)
	c.fov = curFovH
	c.roll = 0
	c.fovT = p.fovH > 0 and p.fovH or curFovH
	c.prevFovT = c.fovT
end

function FieldCam.pitch_deg(c) -- + = looking down
	local d = sub(c.look, c.eye)
	return math.atan2(-d.y, sqrt(d.x * d.x + d.z * d.z)) * 180 / PI
end

local function opt(v, def)
	if v == nil then return def end
	return v
end

-- the width of the view and the roll (rad; KH2 has both in one vector, EXE) toward theirs; the roll's is 0
function FieldCam.lens(c, k, p)
	local l = spring(V(c.fov, c.roll), V(c.fovT), V(c.prevFovT), k, p.fovRest)
	c.fov, c.roll = l.x, l.y
end
function FieldCam.follow_k(run, p) return (p.k0 + ((run or p.runRef) - p.runRef) * p.kRun) * p.kHalf end

function FieldCam.frame(c, inp, p, collide)
	local o = { reset = false, snapped = false, autoTurn = false, autoStep = 0, eyeTHit = false, eyeHit = false }
	c.frames = c.frames + 1
	c.prevLookT, c.prevEyeT, c.prevFovT = c.lookT, c.eyeT, c.fovT -- EXE
	if p.fovH > 0 then c.fovT = p.fovH end
	local feet = inp.feet or V()
	local lx, ly = inp.lx or 0, inp.ly or 0
	local rTurn, rZoom, rMag = inp.rTurn or 0, inp.rZoom or 0, inp.rMag or 0
	local run = inp.run or p.runRef
	local behind = wrap((inp.faceYaw or 0) + PI) -- EXE
	local lmag = min(1, sqrt(lx * lx + ly * ly))
	local snap, autoOk = false, false
	if inp.reset == "cut" then -- a script's camera_reset (EXE): always with the snap, with or without control (R3: only with the left stick held)
		c.yawT, c.dist, snap, o.reset = behind, p.distDef, true, true
	elseif opt(inp.stickOk, true) then
		if inp.reset then
			c.yawT = behind
			c.dist = p.distDef
			snap = lmag ~= 0
			o.reset = true
		elseif rTurn ~= 0 then
			c.yaw = wrap(c.yaw + p.stickRate * rTurn)
			c.yawT = c.yaw
		end
		if opt(inp.zoomOn, true) and rZoom ~= 0 then
			c.dist = clamp(c.dist + p.zoomRate * rZoom * p.zoomScale, p.distMin, p.distMax)
		end
		autoOk = opt(inp.autoOn, true)
	end
	if not snap and autoOk and inp.moved and lmag ~= 0 and rMag == 0 and ly < p.autoYMax then
		local step = 2 * (abs(lx) + 1) * (abs(ly) + 1) * lmag * (p.autoK0 + (run - p.runRef) * p.autoKRun)
		c.yaw = approach(c.yaw, behind, step)
		c.yawT = c.yaw
		o.autoTurn, o.autoStep = true, step
		if abs(c.dist - p.distDef) >= p.relaxMin then
			if c.dist <= p.distDef then
				c.dist = min(c.dist + p.relaxStep, p.distMax)
			else
				c.dist = max(c.dist - p.relaxStep, p.distMin)
			end
		end
	end
	c.lookT = V(feet.x, feet.y + p.lookUp, feet.z)
	-- orbit (EXE)
	if snap then c.yaw = c.yawT else c.yaw = approach(c.yaw, c.yawT, p.yawRate) end
	local dd = c.dist - p.distMin
	c.eyeT = V(c.lookT.x + sin(c.yaw) * c.dist, c.lookT.y - p.eyeDrop + dd * dd * p.heightK,
		c.lookT.z + cos(c.yaw) * c.dist)
	if snap then -- EXE
		c.eye, c.prevEyeT = copy(c.eyeT), copy(c.eyeT)
		c.look, c.prevLookT = copy(c.lookT), copy(c.lookT)
		c.fov, c.prevFovT = c.fovT, c.fovT
		o.snapped = true
	end
	if inp.warp then -- camera_warp (EXE sets it, EXE does it after the mode's own step): there at once, its side as it is
		c.eye, c.prevEyeT = copy(c.eyeT), copy(c.eyeT)
		c.look, c.prevLookT = copy(c.lookT), copy(c.lookT)
		c.fov, c.prevFovT = c.fovT, c.fovT
	end
	c.eyeFree = copy(c.eyeT)
	if collide then -- EXE on the targets
		local hit, to = collide(c.lookT, c.eyeT, 1)
		if hit then c.eyeT = to; o.eyeTHit = true end
	end
	-- follow (EXE)
	local k = (p.k0 + (run - p.runRef) * p.kRun) * p.kHalf
	c.look = spring(c.look, c.lookT, c.prevLookT, k + p.lookExtra, p.springRest)
	c.eye = spring(c.eye, c.eyeT, c.prevEyeT, k, p.springRest)
	FieldCam.lens(c, k, p)
	if collide then -- EXE case 0
		local hit, to = collide(c.look, c.eye, 2)
		if hit then c.eye = to; c.eyeT = copy(to); o.eyeHit = true end
	end
	return o
end

-- starts c behind him, there at once (EXE); dist nil = the default, as KH2 (EXE)
function FieldCam.behind(c, feet, face, p, dist)
	dist = clamp(dist or p.distDef, p.distMin, p.distMax)
	local look = V(feet.x, feet.y + p.lookUp, feet.z)
	local b = face + PI
	local dd = dist - p.distMin
	local eye = V(look.x + sin(b) * dist, look.y - p.eyeDrop + dd * dd * p.heightK, look.z + cos(b) * dist)
	FieldCam.start(c, eye, look, p.fovH, dist, p)
end

function FieldCam.step(c, s)
	local p = s.p or c.p or FieldCam.preset(0)
	c.p = p
	local feet = s.target or V()
	local face = s.face_yaw or 0
	if not c.active then
		FieldCam.behind(c, feet, face, p)
	end
	-- KH2 turns by the right stick's MAGNITUDE in the x direction and zooms by it in the y direction (Dusklight glue
	-- src/kh2fieldcam.cpp 264-266; zoom: stick up = closer is GUESS)
	local ax, ay = s.yaw_in or 0, s.pitch_in or 0
	local rMag = min(1, sqrt(ax * ax + ay * ay))
	local inp = {
		feet = feet, faceYaw = face, moved = s.moved, lx = s.lx, ly = s.ly,
		rTurn = sign(ax) * rMag, rZoom = -sign(ay) * rMag, rMag = rMag,
		stickOk = s.stick_ok, reset = s.reset, warp = s.warp, autoOn = s.auto_on, run = s.run,
	}
	-- mouse (GUESS, KH2 PC's mouse camera not traced): turn as the stick turn (sticks), zoom stick-equivalent; it
	-- counts as the right stick in use, so no auto turn on that frame
	local mdx, mdy = s.mouse_dx or 0, s.mouse_dy or 0
	if mdx ~= 0 or mdy ~= 0 then
		if inp.rMag == 0 then inp.rMag = 1e-6 end
		if opt(s.stick_ok, true) and not s.reset then
			c.yaw = wrap(c.yaw + mdx)
			c.yawT = c.yaw
			if mdy ~= 0 then c.dist = clamp(c.dist + mdy * p.mouseZoomPerRad, p.distMin, p.distMax) end
		end
	end
	local out = FieldCam.frame(c, inp, p, s.collide)
	local d = sub(c.look, c.eye)
	return {
		pos = copy(c.eye), look = copy(c.look), fov = c.fov, roll = c.roll, out = out,
		ang = { pitch = math.atan2(-d.y, sqrt(d.x * d.x + d.z * d.z)), yaw = math.atan2(d.x, d.z) },
	}
end

function FieldCam.run(c, n, s)
	local last, prev = nil, nil
	for i = 1, n do
		local si = s
		if i > 1 then -- the mouse and the R3 edge belong to the first substep only
			si = {}
			for k, v in pairs(s) do si[k] = v end
			si.mouse_dx, si.mouse_dy, si.reset = 0, 0, false
		end
		prev = last
		last = FieldCam.step(c, si)
	end
	return last, prev
end

-- horizontal look -> eye distance
function FieldCam.shown_dist(look, eye)
	local dx, dz = eye.x - look.x, eye.z - look.z
	return sqrt(dx * dx + dz * dz)
end

-- the current look + KH2's orbit offset (eyeFree - lookT): the uncollided eye
function FieldCam.free_eye(c)
	return add(c.look, sub(c.eyeFree, c.lookT))
end

-- Dusklight's TP room squeeze state (GUESS, not KH2; TP glue only): on while hit and shown < enter (leave once on)
function FieldCam.squeeze()
	return { on = false }
end

function FieldCam.squeeze_update(sq, hit, shown, enter, leave)
	sq.on = hit and shown < (sq.on and leave or enter)
	return sq.on
end

-- Dusklight's "distance" level for TP (GUESS, not KH2; TP glue only): a host centre + yaw, KH2's distance and height
function FieldCam.distance_rig()
	return { init = false, off = 0 }
end

function FieldCam.rig_place(r, center, yaw, feet, p, avg)
	avg = avg or Params.camRigAvg.value
	local off = center.y - feet.y
	if not r.init then r.off, r.init = off, true end
	r.off = r.off + (off - r.off) * avg
	local look = V(center.x, center.y + (p.lookUp - r.off), center.z)
	local d = p.distDef
	local dd = d - p.distMin
	local eye = V(look.x + sin(yaw) * d, look.y - p.eyeDrop + dd * dd * p.heightK, look.z + cos(yaw) * d)
	return look, eye
end

return FieldCam
