-- KH2's lock-on camera (R1 lock, camera mode 2). Pure: no GMod globals (tests/test_lockcam.lua).
-- Under GMod: local LockCam = include("kh2sora/core/lockcam.lua").
--
-- Port of Dusklight Hearts core\kh2lockcam.{hpp,cpp} (read-only; exe read-out recon/2026-12-05/HELPER_lockcam.md
-- there). Every number is a core/params.lua row (EXE-tagged). KH2 (re: = rva in "KINGDOM HEARTS II FINAL MIX.exe"):
--   frame start (EXE): prevLookT = lookT, prevEyeT = eyeT.
--   framing (EXE, from the mode-2 body EXE, fraction 0.3 EXE):
--     chest = feet + 170 up (EXE), body = feet + 100 up (EXE); cand = chest + 0.3 (target - chest);
--     screen test (EXE, rect EXE): flags TOP 1, BOTTOM 2, LEFT 4, RIGHT 8, BEHIND 0x10 for the target
--     and for the body; each one below the bottom: dist -= 2 (EXE), clamped [min, max];
--     v = body - cand: |v| <= 300 (EXE) or v's down-component <= 0.5 (EXE):
--       nobody below the bottom: dist steps 1 toward the lock default (EXE);
--       target off screen (else Sora's body off screen): yawT = yaw(prevLookT -> feet) +- 20 deg (EXE);
--       lookT = cand.  else (far and Sora steeply below the look point): lookT = chest.
--   right stick (EXE), only while controllable: x: yaw = yawT = yaw + 3 deg x stick (the stick wins
--     over the nudge); y: dist += 8 x stick, clamped; reset bit: yawT = yaw(prevLookT -> feet), dist = default.
--   orbit (EXE): yaw steps toward yawT at most 10 deg; eyeT = chest + (sin yaw, 0, cos yaw) x dist,
--     eyeT.y = chest.y - 150 + (dist - min)^2 x hk.
--   follow (EXE -> spring EXE): the field camera's spring and gains (core/fieldcam.lua).
--   collision (EXE): the chest -> eye line; the host's geometry (the glue's collide()), fed back into the eye.
--   preset 0 (EXE): lock default 380, min 250, max 500, hk 0.008 (core/fieldcam.lua preset).
--
-- Frame. Units and axes as core/loco.lua / core/movemath.lua: KH cm, rad, one frame() = 1 GFR, {x, y, z} y up,
-- yaw = atan2(x, z), +x = the RIGHT of +z (KH2's clockwise yaw). Dusklight works in TP's frame, where +x is the LEFT of
-- +z: ours is its mirror. The screen test here therefore uses this frame's right (looking along +z, +x is screen right),
-- and the nudge keeps KH2's sense ON SCREEN: a target off the screen's LEFT turns yawT by -20 deg here (Dusklight's
-- +20 in the mirrored frame): the eye swings to Sora's right, so the view pans left toward the target.
--
-- API
--   LockCam.v3(x, y, z), LockCam.FLAG = { TOP, BOTTOM, LEFT, RIGHT, BEHIND }
--   LockCam.params([fieldPreset[, watch]]) -> p   (plain numbers; fieldPreset = core/fieldcam.lua FieldCam.preset(0) by default)
--     watch = true: a boss's camera_watch, KH2's camera mode 3 (EXE): the same framing, stick, orbit and follow with the fraction 1, so it
--     looks at the target itself. Its wall test is the field camera's: look point -> eye (EXE case 3): over a wall with Sora high in
--     the air (Xaldin's Jump) the line from his chest met nothing
--   LockCam.screen_flags(pt, eye, look, fovyDeg, aspect, p) -> flags
--   LockCam.new() -> cam; LockCam.start(cam, eye, look, feet, p[, yaw, dist, yawT])  (KH2 keeps the field camera's yaw and distance)
--   LockCam.frame(cam, in, p[, collide[, first]]) -> out          one KH2 frame
--     in  = { feet, target (KH cm), stickX (+ = yaw up = view right), stickY (+ = farther), stickOk = true, reset,
--             run = 8, fovyDeg, aspect, flagsT, flagsS (given: the caller's own screen test replaces the core's),
--             squeezed (default: the last frame's collide() hit) }
--     collide(from, to) -> hit, newTo     (the chest -> followed-eye line, EXE)
--     first(from, to) -> hit, newTo       (the line before it: chest -> where the eye wants to be, at the end of the mode's own part: EXE, for the
--       watch camera EXE, both by EXE. KH2 always does it; here only where the caller asks: D-BOSS-505)
--     out = { flagsT, flagsS, framing, yawSet, eyeHit }
--   LockCam.step(cam, feet, target, stick, flags, opts) -> cam    the glue's call: one frame; cam.out = the frame's out,
--     cam.view = { pos = eye, look, ang = { pitch (+ = down), yaw (view, atan2(x, z)) } }
--     stick = { x, y, ok, reset, mouse_dx (rad of turn, GUESS: as the field camera) } or nil; flags = { t, s } or nil;
--     opts = { p, run, fovyDeg, aspect, collide, first }
--   LockCam.wrap, approach, yaw_of, spring, pitch_deg
local Params, FieldCam
if include then
	Params = include("kh2sora/core/params.lua")
	FieldCam = include("kh2sora/core/fieldcam.lua")
	assert(Params and FieldCam, "kh2sora: lockcam.lua needs params.lua and fieldcam.lua")
else
	Params = require("kh2sora.core.params")
	FieldCam = require("kh2sora.core.fieldcam")
end

local LockCam = {}

local PI = math.pi
local DEG = PI / 180
local abs, sqrt, sin, cos, tan, min, max = math.abs, math.sqrt, math.sin, math.cos, math.tan, math.min, math.max
local band = bit.band

local V = FieldCam.v3
LockCam.v3 = V
LockCam.wrap = FieldCam.wrap
LockCam.approach = FieldCam.approach
LockCam.yaw_of = FieldCam.yaw_of
local wrap, approach, yaw_of = FieldCam.wrap, FieldCam.approach, FieldCam.yaw_of

local FLAG = { TOP = 1, BOTTOM = 2, LEFT = 4, RIGHT = 8, BEHIND = 0x10 }
LockCam.FLAG = FLAG

local function sub(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
local function add(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
local function mul(a, s) return V(a.x * s, a.y * s, a.z * s) end
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function len(a) return sqrt(dot(a, a)) end
local function copy(a) return V(a.x, a.y, a.z) end

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

function LockCam.spring(cur, tgt, prevTgt, k, p)
	return FieldCam.spring(cur, tgt, prevTgt, k, p.springRest)
end
local spring = LockCam.spring

function LockCam.params(fp, watch)
	fp = fp or FieldCam.preset(0)
	local P = function(k) return Params[k].value end
	return {
		fromLook = watch or nil,
		chestUp = P("lockcamChest"), bodyUp = P("lockcamBody"), frac = P(watch and "watchcamFraction" or "lockcamFraction"),
		distDef = fp.distLock, distMin = fp.distMin, distMax = fp.distMax, heightK = fp.heightK, eyeDrop = fp.eyeDrop,
		zoomInStep = P("lockcamDistStep"), distStep = P("lockcamRelaxStep"), zoomRate = fp.zoomRate,
		farLen = P("lockcamNear"), steepDown = P("lockcamSteepDown"),
		overshoot = P("lockcamYawNudge") * DEG, yawRate = fp.yawRate, stickRate = fp.stickRate,
		k0 = fp.k0, kRun = fp.kRun, runRef = fp.runRef, kHalf = fp.kHalf, lookExtra = fp.lookExtra,
		springRest = fp.springRest,
		rectX = P("lockcamRectX"), rectY = P("lockcamRectY"),
		fovyDeg = FieldCam.fovy_deg(fp), aspect = 16 / 9, -- the glue passes the real screen's aspect
	}
end

-- the screen test (EXE) on a pinhole view eye -> look, in this frame (looking along +z, +x is screen right)
function LockCam.screen_flags(pt, eye, look, fovyDeg, aspect, p)
	local f = sub(look, eye)
	local fl = len(f)
	if fl <= 0 then return 0 end
	f = mul(f, 1 / fl)
	local r = V(f.z, 0, -f.x) -- screen right
	local rl = len(r)
	if rl <= 1e-6 then return 0 end
	r = mul(r, 1 / rl)
	local u = V(f.y * r.z - f.z * r.y, f.z * r.x - f.x * r.z, f.x * r.y - f.y * r.x) -- f x r: screen up
	local q = sub(pt, eye)
	local z = dot(q, f)
	if z < 1 then return FLAG.BEHIND end
	local t = tan(fovyDeg * DEG * 0.5)
	local nx, ny = dot(q, r) / (z * t * aspect), dot(q, u) / (z * t)
	local o = 0
	if nx < -p.rectX then o = o + FLAG.LEFT end
	if nx > p.rectX then o = o + FLAG.RIGHT end
	if ny > p.rectY then o = o + FLAG.TOP end
	if ny < -p.rectY then o = o + FLAG.BOTTOM end
	return o
end

function LockCam.new()
	return {
		active = false, yaw = 0, yawT = 0, dist = 0, handDist = 0, squeezed = false, frames = 0,
		lookT = V(), eyeT = V(), prevLookT = V(), prevEyeT = V(), look = V(), eye = V(),
	}
end

-- the lock begins: KH2 keeps the normal camera's yaw and distance (EXE only switches the mode: yaw, dist, yawT = its own,
-- which the eye need not have reached yet; nil = as the eye stands)
function LockCam.start(c, curEye, curLook, feet, p, yaw, dist, yawT)
	local chest = V(feet.x, feet.y + p.chestUp, feet.z)
	c.active, c.frames, c.squeezed = true, 0, false
	c.yaw = yaw or yaw_of(chest, curEye)
	c.yawT = yawT or c.yaw -- (where it is still turning to: R3 just before)
	local dx, dz = curEye.x - chest.x, curEye.z - chest.z
	c.dist = clamp(dist or sqrt(dx * dx + dz * dz), p.distMin, p.distMax)
	c.handDist = c.dist
	c.eye, c.eyeT, c.prevEyeT = copy(curEye), copy(curEye), copy(curEye)
	c.look, c.lookT, c.prevLookT = copy(curLook), copy(curLook), copy(curLook)
end

function LockCam.pitch_deg(c) -- + = looking down
	local d = sub(c.look, c.eye)
	return math.atan2(-d.y, sqrt(d.x * d.x + d.z * d.z)) / DEG
end

function LockCam.frame(c, inp, p, collide, first)
	local o = { flagsT = 0, flagsS = 0, framing = false, yawSet = false, eyeHit = false }
	c.frames = c.frames + 1
	c.prevLookT, c.prevEyeT = c.lookT, c.eyeT -- EXE
	local feet = inp.feet or V()
	local chest = V(feet.x, feet.y + p.chestUp, feet.z)
	local body = V(feet.x, feet.y + p.bodyUp, feet.z)
	local target = inp.target or chest
	local fovy, aspect = inp.fovyDeg or p.fovyDeg, inp.aspect or p.aspect
	-- framing (EXE)
	local cand = add(chest, mul(sub(target, chest), p.frac))
	o.flagsT = inp.flagsT or LockCam.screen_flags(target, c.eye, c.look, fovy, aspect, p)
	o.flagsS = inp.flagsS or LockCam.screen_flags(body, c.eye, c.look, fovy, aspect, p)
	local lowT = band(o.flagsT, 3) == FLAG.BOTTOM
	local lowS = band(o.flagsS, 3) == FLAG.BOTTOM
	local nLow = (lowT and 1 or 0) + (lowS and 1 or 0)
	c.dist = clamp(c.dist - p.zoomInStep * nLow, p.distMin, p.distMax)
	-- dist without the zoom-in steps taken while the eye was squeezed by collision (Dusklight job lockfix: the field
	-- camera inherits it at the lock's end; a wall squeeze is host geometry, not a choice)
	local squeezed = inp.squeezed
	if squeezed == nil then squeezed = c.squeezed end
	if not squeezed then c.handDist = clamp(c.handDist - p.zoomInStep * nLow, p.distMin, p.distMax) end
	local v = sub(body, cand)
	local vl = len(v)
	local down = vl > 0 and (cand.y - body.y) / vl or 0 -- KH2's +y (down) component of the unit vector
	local baseYaw = yaw_of(c.prevLookT, feet) -- EXE (+0x84 still holds last frame's look target)
	if vl <= p.farLen or down <= p.steepDown then
		o.framing = true
		local function relax(d) -- EXE
			if abs(d - p.distDef) < p.distStep then return d end
			if d <= p.distDef then return min(d + p.distStep, p.distMax) end
			return max(d - p.distStep, p.distMin)
		end
		if nLow == 0 then c.dist, c.handDist = relax(c.dist), relax(c.handDist) end
		local fl = o.flagsT ~= 0 and o.flagsT or o.flagsS
		if fl ~= 0 then
			-- KH2's sense on screen (see "Frame" above): off the left -> -20 deg in this frame, off the right -> +20
			local off = 0
			if band(fl, FLAG.LEFT) ~= 0 then off = -p.overshoot elseif band(fl, FLAG.RIGHT) ~= 0 then off = p.overshoot end
			c.yawT = wrap(baseYaw + off)
			o.yawSet = true
		end
		c.lookT = cand
	else
		c.lookT = chest
	end
	-- right stick + reset (EXE)
	local stickOk = inp.stickOk
	if stickOk == nil then stickOk = true end
	if stickOk then
		local sx, sy = inp.stickX or 0, inp.stickY or 0
		if sx ~= 0 then
			c.yaw = wrap(c.yaw + p.stickRate * sx)
			c.yawT = c.yaw
		end
		if sy ~= 0 then
			c.dist = clamp(c.dist + p.zoomRate * sy, p.distMin, p.distMax)
			c.handDist = clamp(c.handDist + p.zoomRate * sy, p.distMin, p.distMax)
		end
		if inp.reset then
			c.yawT = baseYaw
			c.dist, c.handDist = p.distDef, p.distDef
		end
	end
	-- orbit (EXE)
	c.yaw = approach(c.yaw, c.yawT, p.yawRate)
	local dd = c.dist - p.distMin
	c.eyeT = V(chest.x + sin(c.yaw) * c.dist, chest.y - p.eyeDrop + dd * dd * p.heightK, chest.z + cos(c.yaw) * c.dist)
	if first then
		local hit, to = first(chest, c.eyeT)
		if hit and to then c.eyeT = to end
	end
	if inp.warp then c.eye, c.prevEyeT, c.look, c.prevLookT = copy(c.eyeT), copy(c.eyeT), copy(c.lookT), copy(c.lookT) end -- camera_warp: whatever the mode (EXE)
	-- follow (EXE)
	local k = (p.k0 + ((inp.run or p.runRef) - p.runRef) * p.kRun) * p.kHalf
	c.look = spring(c.look, c.lookT, c.prevLookT, k + p.lookExtra, p)
	c.eye = spring(c.eye, c.eyeT, c.prevEyeT, k, p)
	-- collision (EXE): the chest -> eye line; the collided eye is fed back into the follow
	c.squeezed = false
	if collide then
		local hit, to = collide(p.fromLook and c.look or chest, c.eye)
		if hit and to then
			c.eye = to
			c.squeezed, o.eyeHit = true, true
		end
	end
	return o
end

function LockCam.step(c, feet, target, stick, flags, opts)
	opts = opts or {}
	local p = opts.p or c.p or LockCam.params()
	c.p = p
	stick = stick or {}
	local ok = stick.ok
	if ok == nil then ok = true end
	local mdx = stick.mouse_dx or 0
	if mdx ~= 0 and ok and not stick.reset then -- the mouse (GUESS, KH2 PC's mouse camera not traced): the stick's turn
		c.yaw = wrap(c.yaw + mdx)
		c.yawT = c.yaw
	end
	local inp = {
		feet = feet, target = target, stickX = stick.x, stickY = stick.y, stickOk = ok, reset = stick.reset,
		warp = opts.warp, run = opts.run, fovyDeg = opts.fovyDeg, aspect = opts.aspect,
		flagsT = flags and flags.t or nil, flagsS = flags and flags.s or nil,
	}
	c.out = LockCam.frame(c, inp, p, opts.collide, opts.first)
	local d = sub(c.look, c.eye)
	c.view = {
		pos = copy(c.eye), look = copy(c.look),
		ang = { pitch = math.atan2(-d.y, sqrt(d.x * d.x + d.z * d.z)), yaw = math.atan2(d.x, d.z) },
	}
	return c
end

return LockCam
