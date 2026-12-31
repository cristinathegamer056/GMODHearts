-- KH2 field camera glue (Task 14). Client. Drives the view with core/fieldcam.lua (KH2 camera mode 0) while
-- kh2sora_feature_camera is 1 AND KH2Sora.IsSora(LocalPlayer()).
--   CalcView:              runs FieldCam.step at 60 steps/s (core/clock.lua) and shows the eye / look interpolated
--                          between the last two steps; fov = KH2's 1.5 rad horizontal on a 4:3 frame (GMod's fov is
--                          also defined on 4:3, so the vertical angle is KH2's 69.9 deg).
--   ShouldDrawLocalPlayer: true (third person).
--   Input:  right stick from KH2Sora.Pad.Read() (x: turn 3 deg/frame x |stick|, y: zoom 8 cm/frame, KH2 axes with the
--           60/127.5 per-axis dead zone); R3 = KH2's camera reset; R2 held = no auto turn. Mouse: InputMouseApply
--           deltas (GMod's m_yaw / m_pitch / sensitivity) turn the camera and zoom (GUESS, see core/fieldcam.lua).
--           Left stick (or WASD, full tilt: GUESS) feeds KH2's auto turn behind Sora.
--   CreateMove: the player's view angles = the camera's, so GMod's own movement is camera-relative (KH2 reads the
--           stick through the live camera every frame, EXE, ref 15.3).
--   Walls:  KH2's two collision passes against GMod's world and props (KH2 only collides with the map's camera mesh,
--           which GMod maps do not have: our notes): pass 1 (EXE, on the target) with a
--           hull (Params.camHull) pulls the TARGET in and KH2's follow spring eases the eye there at KH2's rate;
--           pass 2 (EXE case 0, on the followed eye) is KH2's line check and only acts when the shown eye
--           itself is behind geometry. In both, a hole in a wall narrower than Params.camGap is closed (holeBefore).
--   Twilight Town has KH2's own camera walls (sh_town.lua): there they are asked as KH2 asks (townWall below), and the traces only meet things.
--   Substeps: the input (moved, sticks) is sampled once per rendered frame and shared by its n KH2 frames.
-- Units: core in KH cm / rad; GMod units only through core/units.lua. Axes: core/movemath.lua's mapping, the same as
-- the move glue (project decision): GMod (x, y, z) = KH (z, -x, y), KH yaw = -rad(GMod yaw) (KH2 yaw turns clockwise seen
-- from above, GMod's counter-clockwise). Camera yaw + = view turns right; mouse right = view right (GMod's convention).
-- Logs (kh2sora_debug_camera 1, replicated): "kh2sora: CAM ..." every 30 steps, "kh2sora: CAM on/off", spot changes.
-- Lock mode (phase 3 task 11): while kh2sora_feature_lockon 1 and LockTarget (sh_move.lua) is valid, the steps run
--   core/lockcam.lua (KH2 camera mode 2) instead: it starts from the field camera's eye / look, yaw and distance
--   (KH2: one struct, only the mode changes, EXE), target = the lock entity's world OBB centre (the candidate centre core/target.lua uses), the screen test
--   on GMod's real aspect (ScrW / ScrH) with KH2's 69.9 deg vertical fov, collision = the chest -> eye line (pass 2's
--   line check). Right stick x turns (3 deg / GFR), y zooms (stick up = closer, GUESS as the field camera), R3 resets;
--   R2 held (the switch chord) and mouse 2 held (the sweep switch) leave the stick / mouse to the switch (GUESS). A
--   switch keeps the camera running. At the lock's end the field camera restarts from the lock camera's eye / look
--   with its hand-over distance (handDist). Weapons task 10: any weapon can lock (sh_move.lua); the mouse-2 freeze is the
--   Keyblade's only (W6); a gun's lock turns the shoulder camera off (SC.wanted: no lock) and runs this camera.
--   Logs: "kh2sora: LCAM on ent=..", "LCAM switch ent=..", every 30 steps "LCAM t=.. yaw yawT dist hand fT fS framing
--   view tgt=x,y" (tgt = the target's screen position 0..1, last drawn frame), "LCAM off hand=..".
-- A boss's camera_watch (Data Axel plan Task 7; KH2 camera mode 3, EXE): while KH2Sora.BossWatch() (cl_boss.lua) names a place, the lock
--   camera runs with it as its target and the watch params (core/lockcam.lua), before a lock-on and before the shoulder camera; then whatever
--   would run without it goes on from its eye. camera_reset (KH2Sora.BossCamReset) = R3, on the next frame of the field camera.
-- Shoulder camera (weapons plan task 9, spec 6.5, G11): while KH2Sora.ShoulderCamOn(LocalPlayer()) (sh_weapons.lua:
--   kh2sora_feature_weapons 1 and a gun out, alive, no vehicle / noclip / ladder / water, no lock) the view blends over
--   SC.BLEND s (weight w, core/shouldercam.lua) to an over-the-shoulder eye SC.eye(feet, view yaw, view pitch), angles
--   = the player's own view angles, fov SC.FOV. Mode order lock > shoulder > field: the field (or lock) camera keeps
--   stepping underneath and the shown view is the lerp of the two by w. With kh2sora_feature_camera 0 the blend is from
--   GMod's own view. While w > 0 GMod's mouse aim drives the view angles (this file's InputMouseApply / CreateMove
--   overrides are off), so EyeAngles, the move angles (sh_move.lua aim_yaw -> KS_gun_face / DrawYaw) and the gun pose
--   (cl_gunpose.lua aimOf) all follow the crosshair, for this client and (networked eye angles, KS_gun_face) for others.
--   Walls: a hull trace (Params.camHull, the field camera's target pass) from the shoulder pivot's foot point (feet +
--   SC.UP) to the eye. GMod's CHudCrosshair is drawn only at w = 1. Entering levels the view pitch; leaving resets the
--   field camera behind Sora (KH2's R3 reset, toward KH2Sora.DrawYaw). kh2sora_debug_anim_view 1 (cl_parts.lua) wins
--   over it. With kh2sora_feature_weapons 0 nothing here runs differently from before (w stays 0).
--   Logs (kh2sora_debug_weapons 1): "kh2sora: WPN cam shoulder on|off w=..", every 0.5 s while w > 0 "WPN cam w=..
--   view=p,y eye=x,y,z wall=0|1 aim=<ent the crosshair is on> aimpt=x,y,z (task 11) bullet=<ent the shot line is on> gap=<u between them>".
-- Fix round 1: dead or in a vehicle cuts w to 0 at once (SC.step: no blend tail between the engine's raw view and a
--   vehicle-local shoulder eye). The eye is sh_weapons.lua's shared KH2Sora.ShoulderEye (the server builds the same
--   one for "aim at the crosshair": KH2Sora.ShoulderAim). wish "right stick aims": while the shoulder camera is on, the
--   right stick (pad, or kh2sora_test_rx / kh2sora_test_ry while a live input runs; KH2's dead zone) turns GMod's view
--   angles (SC.pad_turn, GUESS rates) as the mouse does; with the Keyblade it goes back to the KH2 camera.
KH2Sora = KH2Sora or {}

local FieldCam = include("kh2sora/core/fieldcam.lua")
assert(FieldCam, "kh2sora: fieldcam.lua failed to load")
local Units = include("kh2sora/core/units.lua")
assert(Units, "kh2sora: units.lua failed to load")
local Clock = include("kh2sora/core/clock.lua")
assert(Clock, "kh2sora: clock.lua failed to load")
local Params = include("kh2sora/core/params.lua")
assert(Params, "kh2sora: params.lua failed to load")
local MM = include("kh2sora/core/movemath.lua")
assert(MM, "kh2sora: movemath.lua failed to load")
local LockCam = include("kh2sora/core/lockcam.lua")
assert(LockCam, "kh2sora: lockcam.lua failed to load")
local EnginePad = include("kh2sora/core/enginepad.lua")
assert(EnginePad, "kh2sora: enginepad.lua failed to load")
local cvLockon = GetConVar("kh2sora_feature_lockon")
local SC = include("kh2sora/core/shouldercam.lua")
assert(SC, "kh2sora: shouldercam.lua failed to load")

local cvFeature = GetConVar("kh2sora_feature_camera")
local cvDebug = GetConVar("kh2sora_debug_camera")
local cvAuto = CreateClientConVar("kh2sora_camera_auto", "1", true, false,
	"KH2 option Field Camera: 1 = Auto (turns behind Sora while he runs), 0 = Manual", 0, 1)

local DEG = math.pi / 180
local MAX_STEPS = 8 -- at most this many KH2 frames per rendered frame (a hitch does not fast-forward the camera)
-- GMod-side hull for the target pass (Params.camHull, GUESS: KH2 traces a line; a hull keeps GMod's near plane out
-- of walls). The followed-eye pass is KH2's line check.
local HULL = Units.khcm_to_u(Params.camHull.value)

local function isSora(ply)
	if not (cvFeature and cvFeature:GetBool()) then return false end
	local f = KH2Sora.IsSora or function() return cvFeature:GetBool() end
	return f(ply) and true or false
end

-- KH cm <-> GMod, core/movemath.lua's mapping (the move glue's frame)
local function toG(v)
	return Vector(MM.to_gmod(v))
end
local function toKH(g)
	local k = MM.from_gmod(g.x, g.y, g.z)
	return FieldCam.v3(k.x, k.y, k.z)
end

local S = nil -- state while active
local mouseX, mouseY = 0, 0
local lastFrame = -1
local lastR3 = false

local function log(fmt, ...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end

local Actor = include("kh2sora/core/actor.lua")
local function traceFilter(ent)
	-- the camera ignores characters (players, NPCs, NextBots, a boss); the world and props block it
	return not Actor.is(ent) and not (S and (S.town or S.plain) and KH2Sora.IsTownGround(ent))
end

local HULL_MINS, HULL_MAXS = Vector(-HULL, -HULL, -HULL), Vector(HULL, HULL, HULL)
-- GMod-space wall trace (gf -> gt): the hull when asked; a line when not, or when the hull starts in solid (pass 2, or
-- the start within the hull size of a wall: Sora pressed against it). nil = the start point itself is in solid.
-- One request each and one result for all of them (read at once): the engine made a table of twenty fields for every trace, two or three a step
local hit = {}
local HULL_ASK = { mins = HULL_MINS, maxs = HULL_MAXS, mask = MASK_SOLID, filter = traceFilter, output = hit }
local LINE_ASK = { mask = MASK_SOLID, filter = traceFilter, output = hit }
local function wallTrace(gf, gt, hull)
	local tr
	if hull then
		HULL_ASK.start, HULL_ASK.endpos = gf, gt
		tr = util.TraceHull(HULL_ASK) or hit
	end
	if not tr or tr.StartSolid then
		LINE_ASK.start, LINE_ASK.endpos = gf, gt
		tr = util.TraceLine(LINE_ASK) or hit
		if tr.StartSolid then return nil end
	end
	return tr
end

-- Holes in walls (live 2026-12-22, gm_construct: a window 32 u high; the low lock-on camera stood in it, its lintel over the picture, and slid in and
-- out as Sora moved). KH2's camera meets only a mesh of its own (EXE; that it has no such holes: GUESS); here one narrower than Params.camGap counts as closed, as if the
-- wall went on across it. Found with a box as wide as that: nothing near the line = no hole (one trace, the usual case). Else with a flat one along
-- each axis (Sora beside a wall is too near it for the big one), and it is a hole only with something on both sides of it
local GAP = Units.khcm_to_u(Params.camGap.value)
local THIN = 2
local AXES = { Vector(1, 0, 0), Vector(0, 1, 0), Vector(0, 0, 1) }
local PROBES = {}
for i = 0, 3 do
	local h = Vector(i <= 1 and GAP / 2 or THIN, (i == 0 or i == 2) and GAP / 2 or THIN, (i == 0 or i == 3) and GAP / 2 or THIN)
	PROBES[i] = { mins = h * -1, maxs = h, mask = MASK_SOLID, filter = traceFilter, output = hit }
end
local function probe(i, gf, gt)
	PROBES[i].start, PROBES[i].endpos = gf, gt
	return util.TraceHull(PROBES[i]) or hit
end
local function side(from, to) -- how far to something solid; nil = nothing, or not in a hole at all but in the wall
	LINE_ASK.start, LINE_ASK.endpos = from, to
	local tr = util.TraceLine(LINE_ASK) or hit
	return not tr.StartSolid and tr.Hit and tr.Fraction * GAP or nil
end
-- the way gf -> gt is free; -> where it ends (`off` u, as the box of half size `half` keeps from walls too) before the first narrow hole | nil
local function holeBefore(gf, gt, half, off)
	local tr = probe(0, gf, gt)
	if not (tr.Hit or tr.StartSolid) then return nil end
	local way, best = gt - gf, nil
	for i = 1, 3 do
		tr = probe(i, gf, gt)
		if tr.Hit and not tr.StartSolid then
			local n, at, h = tr.HitNormal, tr.HitPos, PROBES[i].maxs
			local nx, ny, nz = i == 1 and 0 or n.x, i == 2 and 0 or n.y, i == 3 and 0 or n.z -- (a window frame may be splayed: the wall's own direction)
			local l = math.sqrt(nx * nx + ny * ny + nz * nz)
			local flat = l < 0.6 -- the floor under a step, the ceiling: not a wall with a hole
			if flat then l = 1 end
			nx, ny, nz = nx / l, ny / l, nz / l
			local ax, ay, az = math.abs(nx), math.abs(ny), math.abs(nz)
			local along = nx * way.x + ny * way.y + nz * way.z
			local reach = ax * h.x + ay * h.y + az * h.z -- from the box's middle to the wall's face
			local dist = nx * (gf.x - at.x) + ny * (gf.y - at.y) + nz * (gf.z - at.z) + reach -- gf in front of the face
			local keep = (ax + ay + az) * half + off
			local t = along < 0 and tr.Fraction - math.max(0, keep - reach) / -along or 1 -- where the box touches, or as far off as asked
			if not flat and t > 0 and t < (best or 1) then
				local c = gf + way * ((dist + 1) / -along) -- 1 u inside the hole
				local a = side(c, c + AXES[i] * GAP)
				local b = a and side(c, c - AXES[i] * GAP)
				if b and a + b < GAP then best = t end
			end
		end
	end
	return best and gf + way * best or nil
end

-- The wall for the camera in a boss's room (BossGen.CAMERA, D-BOSS-111), on the glass and on the map alike: S.room = { ring, r } this frame | nil.
-- from = where the eye was when it began to count for him (the fight's start, an eased end of a hold's): from there the wall closes
-- in (ours; KH2's camera is in the room from the start). The watch camera is tested as the others (KH2's mode 3, EXE case 3)
local ROOM_EASE = 30 -- KH2 frames
local Ring = include("kh2sora/core/ring.lua")
local stand = {} -- the list of a room's bodies -> as Ring.eye_bodies wants it (KH2's mesh for the camera has them too: Xaldin's statues, D-BOSS-496)
local function room(ply, n)
	local ring = KH2Sora.BossRing and KH2Sora.BossRing(ply) or nil
	if not (ring and ring.cam) then S.room = nil return end
	local R = S.room
	if not R or R.ent ~= ring.ent then
		local eye = S.cur and S.cur.eye or S.eased and toG(S.cam.eye)
		R = { ent = ring.ent, t = 0, from = eye and math.sqrt((eye.x - ring.x) ^ 2 + (eye.y - ring.y) ^ 2) or 0 }
		Ring.wear(ring) -- Sephiroth's room is not round: the walls for its camera are a line of their own (core/ring.lua)
		if ring.cams then R.wide = eye and Ring.eye_scale(ring, ring.cams, eye.x, eye.y) or 1 end
		S.room = R
	end
	S.eased = nil
	R.t = R.t + n
	local k = math.min(1, R.t / ROOM_EASE)
	k = 1 - k * k * (3 - 2 * k)
	R.ring, R.r = ring, ring.cam + math.max(0, R.from - ring.cam) * k
	local list = R.wide and KH2Sora.ArenaBodies and KH2Sora.ArenaBodies(ring.ent) or nil
	if list and stand.list ~= list then stand = { list = list, B = Ring.bodies(list) } end
	R.bodies = list and stand.B or nil
	R.mesh = nil
	if not R.wide then return end
	Ring.wear(ring)
	R.k = ring.cams and 1 + (R.wide - 1) * k or nil
	if R.k and R.k <= 1 and KH2Sora.ArenaMesh then R.mesh = Ring.meshes(KH2Sora.ArenaMesh(ring.ent, ring.shape)) end -- (while it closes in: the line)
end

-- KH2's own walls for the camera where the map has them (S.town: Twilight Town). EXE, for all of its cameras: a LINE from the look point to
-- the eye (EXE, no ball) through every face of the camera's mesh, met from the open side only (EXE); the eye goes to the
-- nearest hit, 5 cm along the face's normal. A face of kind 5 (flags & 15, EXE; the lid over the square) holds only its height: the eye stays
-- over its own place, and a second line to there may still meet another face. -> the eye's place | nil
local function townWall(gf, gt, margin)
	local t, flag, nx, ny, nz = KH2Sora.TownRay("camera", gf, gt)
	if not t then return nil end
	local at = gf + (gt - gf) * t
	if flag % 16 == 5 then
		at = Vector(gt.x, gt.y, at.z)
		t = KH2Sora.TownRay("camera", gf, at)
		if t then at = gf + (at - gf) * t end
	end
	return at + Vector(nx, ny, nz) * margin
end

local function mapWalls(margin)
	-- pass 1 (EXE, look target -> eye target): the hull. pass 2 (EXE case 0, look -> followed eye):
	-- KH2's line check.
	return function(from, to, pass)
		local gf, gt = toG(from), toG(to)
		S.traces = S.traces + 1
		local tr = wallTrace(gf, gt, pass == 1)
		if not tr then
			-- the look point itself is in solid: no usable hit point. Keep the last shown eye (never the look
			-- point: eye == look has no view direction)
			if S.lastEyeKH then return true, FieldCam.v3(S.lastEyeKH.x, S.lastEyeKH.y, S.lastEyeKH.z) end
			return false
		end
		local to2 = tr.Hit and tr.HitPos + tr.HitNormal * margin or nil
		local hole = holeBefore(gf, to2 or gt, pass == 1 and HULL or 0, margin)
		if hole then return true, toKH(hole) end
		if not to2 then return false end
		return true, toKH(to2)
	end
end
local function makeCollide(margin)
	local things = mapWalls(margin)
	local function walls(from, to, pass)
		S.plain = KH2Sora.TownPlain ~= nil and KH2Sora.TownPlain(LocalPlayer()) -- (he has not the server's ground: nothing of the town holds his camera)
		S.town = not S.plain and KH2Sora.TownWalls and KH2Sora.TownWalls("camera") or nil
		local hit, at = things(from, to, pass)
		if not S.town then return hit, at end
		local gf = toG(from)
		local w = townWall(gf, toG(to), margin)
		if w and not (hit and gf:Distance(toG(at)) <= gf:Distance(w)) then return true, toKH(w) end
		return hit, at
	end
	return function(from, to, pass)
		local hit, at = walls(from, to, pass)
		local R = S.room
		if not R then return hit, at end
		local gf, gt = toG(from), toG(hit and at or to)
		local x, y, z
		if R.mesh then x, y, z = Ring.eye_faces(R.ring, R.mesh, gf.x, gf.y, gf.z, gt.x, gt.y, gt.z)
		elseif R.k then x, y, z = Ring.eye_in(R.ring, R.ring.cams, R.k, gf.x, gf.y, gf.z, gt.x, gt.y, gt.z)
		else x, y, z = Ring.eye(R.ring, R.r, gf.x, gf.y, gf.z, gt.x, gt.y, gt.z) end
		if R.bodies and not R.mesh then -- (KH2's own faces have them: D-BOSS-600)
			local x2, y2, z2 = Ring.eye_bodies(R.ring, R.bodies, gf.x, gf.y, gf.z, x or gt.x, y or gt.y, z or gt.z)
			if x2 then x, y, z = x2, y2, z2 end
		end
		if not x then return hit, at end
		return true, toKH(Vector(x, y, z))
	end
end

-- ---- shoulder camera state (task 9): w = blend weight, on = KH2Sora.ShoulderCamOn last frame
local SH = { w = 0, on = false, frame = -1, logT = 0 }
local cvTestRy = CreateClientConVar("kh2sora_test_ry", "0", false, false,
	"TEST ONLY: right stick y (+ = up) while a live input runs (the shoulder camera's right-stick aim)", -1, 1)
local cvBlendSlow = CreateClientConVar("kh2sora_debug_cam_blend_slow", "1", false, false,
	"test only: the shoulder camera blend runs this many times slower (contact-sheet stills of a 0.25 s blend)", 1, 50)

local function wlog(fmt, ...)
	if KH2Sora.WeaponDebug and KH2Sora.WeaponDebug() then KH2Sora.Log(fmt, ...) end
end

-- Somebody else has given him a view: the Camera tool, a map's or an addon's camera, a prop's "Drive" (a view entity), an admin's spectating. Then
-- the picture, the mouse and the angles are theirs, not this file's. A boss's scenes go before it: a hold, the look at him, the fight's start
-- (his own cameras are cl_boss.lua's and never ask here)
local function otherView(ply)
	local e = ply:GetViewEntity()
	if ply:GetObserverMode() == OBS_MODE_NONE and (not IsValid(e) or e == ply) then return false end
	return not (KH2Sora.BossHold and KH2Sora.BossHold(ply) or KH2Sora.BossWatch and KH2Sora.BossWatch() or KH2Sora.BossIntroWants and KH2Sora.BossIntroWants(ply))
end

-- once per frame (Think, so it also runs while the debug view has the CalcView)
local joyMouse, joyBase -- the view angles without the engine's joystick turn: after the mouse of this sample / of the last picture
local function shoulderStep(ply)
	local f = FrameNumber()
	if f == SH.frame then return end
	SH.frame = f
	local other = otherView(ply)
	local on = not other and KH2Sora.ShoulderCamOn ~= nil and KH2Sora.ShoulderCamOn(ply) and not (KH2Sora.BossWatch and KH2Sora.BossWatch()) or false
	local changed = on ~= SH.on
	if changed then
		SH.on = on
		if on then
			ply:SetEyeAngles(Angle(0, ply:EyeAngles().y, 0)) -- G11: entering levels the view pitch
		elseif S then
			S.resetPending = true -- G11: leaving resets the field camera behind Sora (KH2's R3 reset)
		end
	end
	-- fix round 1: dead / in a vehicle = 0 at once (the gamemode's death / vehicle view takes over without a blend tail); another view the same
	local cut = not ply:Alive() or ply:InVehicle() or other
	if cut and SH.w > 0 then wlog("WPN cam shoulder cut w=%.2f why=%s", SH.w, not ply:Alive() and "dead" or other and "view" or "vehicle") end
	SH.w = SC.step(SH.w, on, FrameTime() / math.max(cvBlendSlow:GetFloat(), 1), cut)
	if changed then wlog("WPN cam shoulder %s w=%.2f", on and "on" or "off", SH.w) end -- w after this frame's step
	if on and SH.w > 0 then -- wish "right stick aims": the stick turns GMod's view angles, as the mouse does
		local rx, ry = 0, 0
		local cvTestRx, cvNoPad = GetConVar("kh2sora_test_rx"), GetConVar("kh2sora_debug_nopad") -- cl_input.lua (loads later)
		if KH2Sora.GetLiveInput and KH2Sora.GetLiveInput() then
			rx, ry = cvTestRx and cvTestRx:GetFloat() or 0, cvTestRy:GetFloat()
		elseif not (cvNoPad and cvNoPad:GetBool()) and KH2Sora.Pad and KH2Sora.Pad.Read then
			local pad = KH2Sora.Pad.Read()
			if pad then rx, ry = pad.rx or 0, pad.ry or 0 end
		end
		rx, ry = FieldCam.kh2_axis(rx), FieldCam.kh2_axis(ry)
		if rx ~= 0 or ry ~= 0 then
			local a = ply:EyeAngles()
			local p, y = SC.pad_turn(math.NormalizeAngle(a.p), a.y, rx, ry, FrameTime())
			ply:SetEyeAngles(Angle(p, math.NormalizeAngle(y), 0))
			if RealTime() >= (SH.padLogT or 0) then
				SH.padLogT = RealTime() + 0.5
				wlog("WPN cam pad rx=%.2f ry=%.2f view=%.1f,%.1f", rx, ry, p, math.NormalizeAngle(y))
			end
		end
	end
	if SH.w > 0 then joyBase = ply:EyeAngles() end
end

-- the shoulder view: eye from the feet and the view angles, pulled in by a hull trace from the pivot's foot point
local function shoulderView(ply)
	local a = ply:EyeAngles()
	local eye, wall = KH2Sora.ShoulderEye(ply)
	return { pos = { eye.x, eye.y, eye.z }, ang = { a.p, a.y, 0 }, fov = SC.FOV }, wall
end

local function entName(tr)
	if not tr.Hit then return "none" end
	if tr.HitWorld then return "world" end
	return IsValid(tr.Entity) and (tr.Entity:GetClass() .. "#" .. tr.Entity:EntIndex()) or "?"
end

local function begin(ply)
	S = {
		cam = FieldCam.new(), clock = Clock.new(), p = FieldCam.preset(0),
		prev = nil, cur = nil, lastFeet = nil, face = MM.cam_yaw(ply:EyeAngles().y), steps = 0, traces = 0,
		hitsT = 0, hits = 0, maxJump = 0, spot = ply:GetNW2Int("kh2sora_camspot", 0),
	}
	S.collide = makeCollide(Units.khcm_to_u(S.p.wallMargin))
	S.lp, S.wp = LockCam.params(S.p), LockCam.params(S.p, true)
	-- the lock camera's chest -> eye line (EXE): pass 2's line check
	S.lockCollide = function(from, to) return S.collide(from, to, 2) end
	log("CAM on (preset 0: dist %.0f [%.0f, %.0f] cm, fov %.2f rad, fovy %.1f deg)", S.p.distDef, S.p.distMin,
		S.p.distMax, S.p.fovH, FieldCam.fovy_deg(S.p))
end

local function stop()
	if S then log("CAM off after %d steps", S.steps) end
	S = nil
end

-- the input of one rendered frame (sampled once; every KH2 substep of this frame sees the same values)
local function sampleInput(ply, pad, mdx, mdy)
	-- combofix fix (b): the feet where Sora is drawn (kh2sora_feature_draworigin 1: our drawn origin, else the engine's)
	local feet = toKH(KH2Sora.DrawOrigin and KH2Sora.DrawOrigin(ply) or ply:GetPos())
	-- EXE: position != last position. Sampled per rendered frame, so all n substeps get the same answer
	local moved = S.lastFeet ~= nil and (feet.x ~= S.lastFeet.x or feet.z ~= S.lastFeet.z)
	S.lastFeet = feet
	-- where he FACES (EXE: his direction, +0x60 / +0x68), not the way he moves: a roll's end goes back 1 cm (DATA A180), a hit
	-- pushes him back, and the camera would begin to go round him. By his way only while Garry's Mod's movement has him (FaceYaw nil)
	-- Held by a boss (FaceYaw nil, he has no speed) it stays as it was; but Saix's claymore lets him float by his stick, and KH2 asks for his direction there too (D-BOSS-609)
	local face, vel = KH2Sora.FaceYaw and KH2Sora.FaceYaw(ply) or KH2Sora.BossFloatYaw and KH2Sora.BossFloatYaw(ply), ply:GetVelocity()
	if face then S.face = MM.cam_yaw(face)
	elseif vel:Length2DSqr() > 1 then S.face = MM.cam_yaw(math.deg(math.atan2(vel.y, vel.x))) end
	local spotYaw = ply:GetNW2Float("kh2sora_camspot_yaw", 0)
	if S.spot ~= 0 then S.face = MM.cam_yaw(spotYaw) end

	local lx, ly, rx, ry, reset, autoOn = 0, 0, 0, 0, false, cvAuto:GetBool()
	if pad then
		lx, ly = FieldCam.kh2_axis(pad.lx), -FieldCam.kh2_axis(pad.ly) -- KH2 left y: + = down
		rx, ry = FieldCam.kh2_axis(pad.rx), FieldCam.kh2_axis(pad.ry)
		local r3 = bit.band(pad.buttons or 0, KH2Sora.Pad.BTN.R3) ~= 0
		reset = r3 and not lastR3
		lastR3 = r3
		if (pad.r2 or 0) > Params.camR2Held.value then autoOn = false end -- KH2: R2 held (pad bit 32) = no auto turn
		-- task 9 re-review minor: while the shoulder camera has any weight the right stick aims (shoulderStep), so the
		-- hidden field camera does not turn or zoom with it
		if SH.w > 0 then rx, ry = 0, 0 end
	end
	if lx == 0 and ly == 0 then -- keyboard: full tilt (GUESS: KH2 PC's keyboard mapping not traced)
		if ply:KeyDown(IN_FORWARD) then ly = ly - 1 end
		if ply:KeyDown(IN_BACK) then ly = ly + 1 end
		if ply:KeyDown(IN_MOVERIGHT) then lx = lx + 1 end
		if ply:KeyDown(IN_MOVELEFT) then lx = lx - 1 end
	end
	if S.spot ~= 0 then -- test spot list (server, gated by kh2sora_test_camspots): injected right stick
		local srx, sry = ply:GetNW2Float("kh2sora_camspot_rx", 0), ply:GetNW2Float("kh2sora_camspot_ry", 0)
		if srx ~= 0 or sry ~= 0 then rx, ry = FieldCam.kh2_axis(srx), FieldCam.kh2_axis(sry) end
	end
	-- turn sign (project decision, in movemath's frame per project decision): the straight Dusklight port, yaw_in = +rx in KH2's own
	-- frame = stick right turns the view right (EXE, option Normal: see MM.cam_stick). Stick up = closer
	-- (pitch_in + = up), GUESS.
	local yawIn, pitchIn = MM.cam_stick(rx, ry)
	local r2held = pad ~= nil and (pad.r2 or 0) > Params.camR2Held.value
	return {
		r2held = r2held, feet = feet,
		target = feet, face_yaw = S.face, moved = moved, lx = lx, ly = ly, yaw_in = yawIn, pitch_in = pitchIn,
		mouse_dx = mdx, mouse_dy = mdy, reset = reset, auto_on = autoOn,
		stick_ok = ply:Alive() and not ply:InVehicle(), run = KH2Sora.BoardRun and KH2Sora.BoardRun(ply) or Params.runSpeed.value, collide = S.collide, p = S.p, -- (BoardRun: the skateboard, cl_board.lua)
	}
end

-- bookkeeping after one KH2 frame
local function afterStep(r, lockMode)
	if r.out.eyeTHit then S.hitsT = S.hitsT + 1 end
	if r.out.eyeHit then S.hits = S.hits + 1 end
	S.lastEyeKH = r.pos
	local g = { eye = toG(r.pos), look = toG(r.look), fov = r.fov, roll = r.roll or 0 }
	if S.cur then
		local j = Units.u_to_khcm(g.eye:Distance(S.cur.eye))
		if j > S.maxJump then S.maxJump = j end
	end
	S.prev, S.cur = S.cur or g, g
	S.steps = S.steps + 1
	if S.steps % 30 == 0 and not lockMode then
		local c = S.cam
		log("CAM t=%d yaw=%.1f view=%.1f dist=%.0f shown=%.1f pitch=%.1f fov=%.3f hitT=%d hit=%d maxjump=%.2fcm spot=%d",
			S.steps, c.yaw / DEG, MM.view_gmod_yaw(r.pos, r.look), c.dist, FieldCam.shown_dist(c.look, c.eye), FieldCam.pitch_deg(c), c.fov, S.hitsT,
			S.hits, S.maxJump, S.spot)
		S.hitsT, S.hits, S.maxJump = 0, 0, 0
	end
end

local function update(ply)
	local f = FrameNumber()
	if f == lastFrame then return end
	lastFrame = f
	local spot = ply:GetNW2Int("kh2sora_camspot", 0)
	if spot ~= S.spot then -- the test moved the player: restart behind him (as KH2 does at player spawn)
		S.spot = spot
		S.cam, S.prev, S.cur, S.lastFeet = FieldCam.new(), nil, nil, nil
		S.lock, S.lockEnt = nil, nil
		log("CAM spot %d yaw %.0f: camera restarted behind", spot, ply:GetNW2Float("kh2sora_camspot_yaw", 0))
	end
	if S.anew then
		S.anew, S.cam, S.prev, S.cur, S.lastFeet, S.lock, S.lockEnt = nil, FieldCam.new(), nil, nil, nil, nil, nil
		S.lastEyeKH, S.room = nil, nil
		S.face = MM.cam_yaw(KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply) or ply:EyeAngles().y)
		mouseX, mouseY = 0, 0
		log("CAM anew behind him")
	end
	if S.afterHold then
		-- a boss held him and showed his own camera; this one stood still meanwhile, far from where he is now. KH2: at the end of an event's
		-- camera the field camera starts anew behind the player, there at once (EXE), at its normal
		-- distance, whatever it had before (EXE writes +0xCC, the default 420, into +0x58)
		S.afterHold, S.cam, S.prev, S.cur, S.lastFeet, S.lock, S.lockEnt = nil, FieldCam.new(), nil, nil, nil, nil, nil
		S.lastEyeKH, S.room = nil, nil
		S.face = MM.cam_yaw(KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply) or ply:EyeAngles().y)
		FieldCam.behind(S.cam, toKH(KH2Sora.DrawOrigin and KH2Sora.DrawOrigin(ply) or ply:GetPos()), S.face, S.p)
		mouseX, mouseY = 0, 0 -- (moved while the other view was on)
		local last = KH2Sora.BossCamLast and KH2Sora.BossCamLast()
		if last and last.ease then -- it goes over from that camera's last picture: only what is shown, the aims are set (EXE)
			S.cam.eye, S.cam.look = toKH(last.eye), toKH(last.look)
			S.cam.fov, S.cam.roll = last.fov * DEG, last.roll * DEG
			S.eased = true
		end
		log("CAM behind after a hold face=%.1f dist=%.0f", S.face / DEG, S.cam.dist)
	end
	local n = Clock.advance(S.clock, FrameTime())
	if not S.cur then n = math.max(n, 1) end
	if n > MAX_STEPS then n = MAX_STEPS end
	if n == 0 then return end
	local pad = KH2Sora.Pad and KH2Sora.Pad.Read and KH2Sora.Pad.Read() or nil
	-- the mouse: GMod's own scale (m_yaw / m_pitch deg per count x sensitivity), consumed on the first step
	-- mouse right = view right (GMod's convention, project decision); mouse down = farther (GUESS)
	local mdx, mdy = MM.cam_mouse(mouseX, mouseY, GetConVarNumber("m_yaw"), GetConVarNumber("m_pitch"),
		GetConVarNumber("sensitivity"))
	mouseX, mouseY = 0, 0
	if KH2Sora.BossIntroHolds and KH2Sora.BossIntroHolds() then pad, mdx, mdy = nil, 0, 0 end -- (KH2's start scene: this camera waits behind him, unseen)
	-- one input for all n substeps (as FieldCam.run: the mouse and the R3 edge only on the first)
	local s = sampleInput(ply, pad, mdx, mdy)
	local resetBehind = S.resetPending
	S.resetPending = nil
	-- lock mode (phase 3 task 11): KH2 camera mode 2 while the lock holds
	local le = ply.GetLockTarget and ply:GetLockTarget() or NULL
	local lockOn = cvLockon and cvLockon:GetBool() and IsValid(le) and S.cur ~= nil
	local watch = S.cur ~= nil and KH2Sora.BossWatch and KH2Sora.BossWatch() or nil
	if watch then lockOn, le = true, "watch" end -- (a target of its own for what follows)
	room(ply, n)
	if KH2Sora.BossCamReset and KH2Sora.BossCamReset() then S.camReset = true end -- (KH2: only the field camera asks for it, EXE)
	if KH2Sora.BossCamWarp and KH2Sora.BossCamWarp() then S.camWarp = true; log("CAM warp by the boss") end -- (any mode, EXE)
	if lockOn and (not S.lock or S.lockEnt ~= le) then
		if not S.lock then
			S.lock = LockCam.new()
			LockCam.start(S.lock, S.cam.eye, S.cam.look, s.feet, S.lp, S.cam.yaw, S.cam.dist, S.cam.yawT)
			log("LCAM on ent=%s yaw=%.1f dist=%.0f", tostring(le), S.lock.yaw / DEG, S.lock.dist)
		else
			log("LCAM switch ent=%s", tostring(le)) -- KH2 keeps the camera running across a switch
		end
		S.lockEnt, S.lockSteps = le, 0
	elseif not lockOn and S.lock then
		-- back to the field camera: from the lock camera's eye / look and its hand-over distance
		local L = S.lock
		FieldCam.start(S.cam, L.eye, L.look, S.cam.fov > 0 and S.cam.fov or S.p.fovH, L.handDist, S.p)
		log("LCAM off hand=%.0f dist=%.0f after %d steps", L.handDist, L.dist, S.lockSteps)
		S.lock, S.lockEnt = nil, nil
	end
	if S.lock then
		local c = watch or KH2Sora.BossCenter and KH2Sora.BossCenter(le) or le:LocalToWorld(le:OBBCenter())
		local tgt = toKH(c)
		-- W6 (weapons task 10): only the Keyblade's mouse 2 is the lock sweep; another weapon's mouse 2 is
		-- its secondary and leaves the camera's mouse turn alone
		local mouse2 = KH2Sora.HasKeyblade(ply) and input.IsMouseDown(MOUSE_RIGHT)
		local stick = {
			-- R2 held = the switch chord: the flick switches, the camera does not turn (GUESS); stick up = closer (GUESS)
			x = s.r2held and 0 or s.yaw_in, y = s.r2held and 0 or -s.pitch_in,
			ok = s.stick_ok, reset = s.reset,
			mouse_dx = mouse2 and 0 or s.mouse_dx, -- mouse 2 held: a sweep is the switch (cl_input.lua)
		}
		local opts = {
			p = watch and S.wp or S.lp, run = s.run, fovyDeg = FieldCam.fovy_deg(S.p), aspect = ScrW() / math.max(ScrH(), 1),
			collide = S.lockCollide,
			-- KH2 tests twice a frame (D-BOSS-505). Ours where it shows: a room with a low wall the eye may go over (Xaldin's, Saix's), or that has KH2's own faces (Xigbar's)
			first = S.room and S.room.k and (S.room.mesh or S.room.ring.cams.over) and S.lockCollide or nil,
		}
		for i = 1, n do
			if i == 2 then stick.mouse_dx, stick.reset = 0, false end
			opts.warp, S.camWarp = S.camWarp, nil
			local L = LockCam.step(S.lock, s.feet, tgt, stick, nil, opts)
			S.cam.prevFovT = S.cam.fovT
			if opts.warp then S.cam.fov, S.cur = S.cam.fovT, nil end
			FieldCam.lens(S.cam, FieldCam.follow_k(s.run, S.p), S.p)
			afterStep({ pos = L.view.pos, look = L.view.look, fov = S.cam.fov, roll = S.cam.roll, out = { eyeHit = L.out.eyeHit } }, true)
			S.lockSteps = S.lockSteps + 1
			if S.lockSteps % 30 == 0 then
				local sc = c:ToScreen()
				log("LCAM t=%d yaw=%.1f yawT=%.1f dist=%.0f hand=%.0f fT=%d fS=%d framing=%d view=%.1f tgt=%.2f,%.2f",
					S.lockSteps, L.yaw / DEG, L.yawT / DEG, L.dist, L.handDist, L.out.flagsT, L.out.flagsS,
					L.out.framing and 1 or 0, MM.view_gmod_yaw(L.view.pos, L.view.look), sc.x / ScrW(), sc.y / ScrH())
			end
		end
		return
	end
	if resetBehind then -- task 9: the shoulder camera ended: behind Sora's drawn facing, as R3 (first step only)
		s.reset = true
		if KH2Sora.DrawYaw then
			S.face = MM.cam_yaw(KH2Sora.DrawYaw(ply))
			s.face_yaw = S.face
		end
		log("CAM reset behind (shoulder off) face=%.1f", KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply) or 0)
	end
	if S.camReset then
		S.camReset, s.reset = nil, "cut"
		if KH2Sora.DrawYaw then S.face = MM.cam_yaw(KH2Sora.DrawYaw(ply)); s.face_yaw = S.face end
		log("CAM reset by the boss")
	end
	for i = 1, n do
		local si = s
		if i == 2 then
			si = table.Copy(s)
			si.mouse_dx, si.mouse_dy, si.reset = 0, 0, false
			s = si
		end
		si.warp, S.camWarp = S.camWarp, nil
		local r = FieldCam.step(S.cam, si)
		if si.warp or si.reset == "cut" then S.cur = nil end -- (nothing is drawn between there and here)
		afterStep(r)
	end
end

local function his(ply)
	return IsValid(ply) and ply:Alive() and not ply:InVehicle() and isSora(ply)
end
local function active(ply) return his(ply) and not otherView(ply) end
local function aimPitch() -- in deep water: level, or he swims down, where this camera looks (sh_engmove.lua; up and down are keys there: cl_input.lua)
	return KH2Sora.EngineWay and KH2Sora.EngineWay(LocalPlayer()) == "water" and 0 or S.viewAng.p
end
-- he has been put somewhere far away in the dark (cl_townload.lua): it stands behind him at once, as at the beginning of an area in KH2 (EXE), and does not fly there
function KH2Sora.CameraAnew() if S then S.anew = true end end
function KH2Sora.CameraOn(ply) return his(ply) end -- the KH2 camera is his view, unless somebody else gives him one (cl_boss.lua: a boss's scenes go before that)

hook.Add("Think", "kh2sora_shouldercam", function()
	local ply = LocalPlayer()
	if IsValid(ply) then shoulderStep(ply) end
end)

local function shoulderLog(ply, eye, ang, wall)
	local now = RealTime()
	if now < SH.logT or not (KH2Sora.WeaponDebug and KH2Sora.WeaponDebug()) then return end
	SH.logT = now + 0.5
	local fwd = ang:Forward()
	local cam = util.TraceLine({ start = eye, endpos = eye + fwd * 8192, mask = MASK_SHOT, filter = ply })
	local _, dir = KH2Sora.ShoulderAim(ply) -- the shot's line (fix round 1: toward the crosshair point)
	local src = ply:GetShootPos()
	local bul = util.TraceLine({ start = src, endpos = src + (dir or ply:GetAimVector()) * 8192,
		mask = MASK_SHOT, filter = { ply, ply:GetActiveWeapon() } })
	KH2Sora.Log("WPN cam w=%.2f view=%.1f,%.1f eye=%.1f,%.1f,%.1f wall=%d aim=%s aimpt=%.1f,%.1f,%.1f bullet=%s gap=%.1f",
		SH.w, ang.p,
		ang.y, eye.x, eye.y, eye.z, wall and 1 or 0, entName(cam), cam.HitPos.x, cam.HitPos.y, cam.HitPos.z, entName(bul),
		cam.HitPos:Distance(bul.HitPos))
end

hook.Add("CalcView", "kh2sora_camera", function(ply, origin, angles, fov)
	if ply ~= LocalPlayer() then return end
	if KH2Sora.BossViewOn and KH2Sora.BossViewOn() then -- plan 3 Task 7: the boss test camera (cl_boss.lua) wins
		if S and KH2Sora.BossHoldView and KH2Sora.BossHoldView() then
			S.afterHold = true
			-- he may be free again while that camera still runs: the stick goes by the picture shown (EXE)
			S.viewAng = KH2Sora.BossHoldAngles and KH2Sora.BossHoldAngles() or S.viewAng
		end
		return
	end
	shoulderStep(ply) -- normally already run by Think this frame
	local w = SH.w
	local base
	if not active(ply) then
		if S then stop() end
		if w <= 0 then return end
	else
		if not S then begin(ply) end
		update(ply)
		if S.cur then
			local a = S.clock.frac
			local eye = LerpVector(a, S.prev.eye, S.cur.eye)
			local look = LerpVector(a, S.prev.look, S.cur.look)
			local f = Lerp(a, S.prev.fov, S.cur.fov)
			local d = look - eye
			local ang
			if d:LengthSqr() < 1e-4 and S.viewAng then
				ang = S.viewAng -- eye on the look point: no direction, keep the last good angle
			else
				ang = d:Angle()
				ang.r = Lerp(a, S.prev.roll, S.cur.roll) / DEG
				S.viewAng = ang
			end
			KH2Sora.LastEye = eye -- cl_framelog.lua (debug)
			if w <= 0 then
				if KH2Sora.BossIntroOn and KH2Sora.BossIntroOn(ply) then -- D-BOSS-32: the fight's intro shot over this view (cl_boss.lua)
					local v, iw = KH2Sora.BossIntroView(ply, { pos = { eye.x, eye.y, eye.z }, ang = { ang.p, ang.y, ang.r }, fov = f / DEG })
					if iw > 0 then
						return { origin = Vector(v.pos[1], v.pos[2], v.pos[3]), angles = Angle(v.ang[1], v.ang[2], v.ang[3]), fov = v.fov,
							drawviewer = true }
					end
				end
				return { origin = eye, angles = ang, fov = f / DEG, drawviewer = true }
			end
			base = { pos = { eye.x, eye.y, eye.z }, ang = { ang.p, ang.y, ang.r }, fov = f / DEG }
		elseif w <= 0 then
			return
		end
	end
	-- task 9: blend toward the shoulder view (lock > shoulder > field: ShoulderCamOn is false while locked)
	base = base or { pos = { origin.x, origin.y, origin.z }, ang = { angles.p, angles.y, angles.r }, fov = fov }
	local sv, wall = shoulderView(ply)
	local m = SC.mix(base, sv, w)
	local eye, ang = Vector(m.pos[1], m.pos[2], m.pos[3]), Angle(m.ang[1], m.ang[2], m.ang[3])
	KH2Sora.LastEye = eye
	shoulderLog(ply, eye, ang, wall)
	if KH2Sora.DebugViewOn and KH2Sora.DebugViewOn(ply) then return end -- G11: the debug test view wins
	return { origin = eye, angles = ang, fov = m.fov, drawviewer = true }
end)

-- cl_parts.lua's debug test view steps aside while this camera runs (not while the shoulder camera blends: G11, the
-- debug view wins over it)
function KH2Sora.CameraActive()
	return S ~= nil and active(LocalPlayer()) and SH.w <= 0
end

-- task 9: the shoulder camera's blend weight (0 = off)
function KH2Sora.ShoulderW()
	return SH.w
end

hook.Add("ShouldDrawLocalPlayer", "kh2sora_camera", function(ply)
	if S and active(ply) then return true end
	if SH.w > 0 and ply == LocalPlayer() then return true end
end)

-- s3: KH2's field view has no crosshair; GMod's centre dot stayed on screen under this camera.
-- task 9: the shoulder camera shows GMod's own crosshair once fully blended in (w = 1), hides it while blending.
hook.Add("HUDShouldDraw", "kh2sora_camera", function(name)
	if name ~= "CHudCrosshair" then return end
	if SH.w > 0 then
		if not SC.crosshair(SH.w) then return false end
		return
	end
	if S and active(LocalPlayer()) then return false end
end)

-- task 9: while the shoulder camera has any weight, GMod's own mouse aim drives the view angles
-- The pad through Garry's Mod itself (cl_pad.lua, no module): after the mouse the engine's joystick turns the view too, before CreateMove. shoulderStep
-- turns it already, at KH2's rates, so that turn is taken out again
hook.Add("InputMouseApply", "kh2sora_camera", function(cmd, x, y, ang)
	joyMouse = nil
	if SH.w > 0 and KH2Sora.EnginePadTurns and KH2Sora.EnginePadTurns() then
		local p, yaw = EnginePad.mouse_view(math.NormalizeAngle(ang.p), ang.y, x, y, GetConVarNumber("m_yaw"), GetConVarNumber("m_pitch"))
		joyMouse = Angle(p, math.NormalizeAngle(yaw), 0)
	end
	if SH.w > 0 or not (S and active(LocalPlayer())) then return end
	mouseX, mouseY = mouseX + x, mouseY + y
	if S.viewAng then cmd:SetViewAngles(Angle(aimPitch(), S.viewAng.y, 0)) end
	return true
end)

hook.Add("CreateMove", "kh2sora_camera", function(cmd)
	if SH.w > 0 and KH2Sora.EnginePadTurns and KH2Sora.EnginePadTurns() then
		local a = joyMouse or joyBase -- (no mouse in this sample: the last picture's)
		joyMouse = nil
		if a then
			joyBase = a
			cmd:SetViewAngles(a)
		end
		return
	end
	if SH.w > 0 or not (S and S.viewAng and active(LocalPlayer())) then return end
	cmd:SetViewAngles(Angle(aimPitch(), S.viewAng.y, 0))
end)
