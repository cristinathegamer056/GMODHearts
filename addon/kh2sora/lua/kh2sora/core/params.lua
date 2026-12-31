-- KH2 base Sora's numbers. Pure: no GMod globals. Under GMod: local Params = include("kh2sora/core/params.lua").
--
-- Format: every entry is  name = { value = <number>, unit = '<unit>', src = '<tag>' }
--   value  the number as KH2 holds it (KH units: KH cm, GFR = KH2 frames at 60/s, rad). Never converted here: GMod
--          units only through core/units.lua.
--   unit   what the number is in ('cm/GFR', 'rad/GFR', 'raw', ...).
--   src    where it comes from, one of:
--            'EXE re:0x<addr> ...'  read from the KH2 PC exe at that function
--            'DATA <file> ...'      read from KH2's own data files
--            'PUBLIC <url>'         a public write-up
--            'GUESS'                not measured (Dusklight / Kairi code is NOT a KH2 source: it is a GUESS here)
-- Values copied from Dusklight Hearts core\kh2phys_params.cpp and checked against
-- Dusklight Hearts KH2 notes (section and line in each comment). Disagreements:
-- our notes. Later tasks add rows.
local Params = {
	-- Stick (ref 1.1 / 15.1, lines 97-109, 1072-1083). Each axis = byte - 127.5 (EXE).
	stickCenter = { value = 127.5, unit = "raw", src = "EXE axis = byte - 127.5" },
	-- Dead zone per axis, in raw units of 127.5 (EXE at pad init). Ref lines 101, 1075, 1422.
	stickDeadZone = { value = 60, unit = "raw", src = "EXE, applied per axis EXE" },
	-- PC pad layer round-to-square map (core/stick.lua Stick.square): a stick whose length is within this is left
	-- unscaled (EXE = -+0.015748031 = 2/127; Epic EXE).
	stickSquareKeep = { value = 0.015748031, unit = "mag", src = "EXE (Epic EXE) EXE" },
	-- Rescaled magnitude >= this = run, else walk (EXE). Ref lines 109, 1080-1083, 910.
	runStick = { value = 0.8, unit = "mag", src = "EXE" },

	-- Ground speeds and turn: base Sora's prty record (pointer 1). Ref 28.1, lines 1598-1601; 12.1 lines 908-912.
	walkSpeed = { value = 2, unit = "cm/GFR", src = "DATA 03system.bin pref/prty[1] WalkSpeed" },
	runSpeed = { value = 8, unit = "cm/GFR", src = "DATA 03system.bin pref/prty[1] RunSpeed" },
	turnSpeed = { value = 0.261799, unit = "rad/GFR", src = "DATA 03system.bin pref/prty[1] TurnSpeed" },

	-- ---- Task 10: locomotion (core/loco.lua). Ref section 12.1 (lines 904-930) lists every row below. ----
	-- One ACTION physics step = 2 GFR (ref 2.4 line 253; kh2phys_params.hpp:19).
	physStep = { value = 2, unit = "GFR", src = "EXE" },
	-- D4 (combofix): the motion clock's first-frame quirk: f_new = f + dt x speed; f == 0 and f_new == 1 -> 2.0, so a new
	-- motion shows GFR 0 for one frame, then 2, 3, 4 (GFR 1 is never shown; every later frame is 1 GFR further on).
	firstFrameSkip = { value = 1, unit = "GFR", src = "EXE" },
	-- Jump (ref 2.1 lines 177-196, 2.2 lines 198-235, 2.3 lines 237-248; 12.1 lines 918-922).
	jumpHeight = { value = 185, unit = "cm", src = "DATA 03system.bin pref/prty[1] JumpHeight" },
	-- A003 frame trigger 0 @ GFR 4: the arc base is taken there (ref 2.1 line 186, 12.1 line 920).
	takeoffGfr = { value = 4, unit = "GFR", src = "DATA P_EX100.mset A003 frame trigger 0 @4 (EXE)" },
	-- A003 has no range 0/1/2 before GFR 8: intent zeroed GFR 0..7 = the take-off brake (ref 2.1 lines 188-194,
	-- 12.1 line 921).
	takeoffNoIntent = { value = 8, unit = "GFR", src = "DATA P_EX100.mset A003 range 1 from 8 (EXE)" },
	-- Release window 6 < t < T - 5 (ref 2.3 line 240, 12.1 line 922).
	hopMin = { value = 6, unit = "GFR", src = "EXE" },
	apexEarly = { value = 5, unit = "GFR", src = "EXE" },
	-- G * 0.5 * 5 * 5 = 5.102 cm, built at static init (ref 2.3 lines 241-243, 12.1 line 927).
	shortHop = { value = 0.40816328 * 0.5 * 5 * 5, unit = "cm", src = "EXE static init G*0.5*5*5" },
	-- Fall (ref 2.2 line 202, 3 lines 328-332; 12.1 lines 923-925).
	gravity = { value = 0.40816328, unit = "cm/GFR^2", src = "EXE" },
	fallMax = { value = 16, unit = "cm/GFR", src = "DATA 03system.bin pref/sstm FallMax" },
	ceilingStop = { value = 0.49, unit = "ratio", src = "DATA 03system.bin pref/sstm CeilingStop (EXE)" },
	-- Air control per step (ref 2.4 lines 250-255, 12.1 line 928).
	airKeep = { value = 0.9, unit = "per step", src = "EXE" },
	airBrake = { value = 0.95, unit = "per step", src = "EXE" },
	-- Walk-off carry cap; a 3D length in KH2, horizontal here (ref 1.4 line 163; 12.1 line 915 "KAIRI -> EXE").
	walkoffCarryMax = { value = 8, unit = "cm/GFR", src = "EXE" },
	-- Land A005: 26 GFR, range 2 BLEND_TO_IDLE from 12; GFR 0..11 have no free range = a dead stop (ref 5 lines
	-- 363-386, 12.1 line 930). The jump is accepted from GFR 0 (EXE, ref line 379): a rule, not a row.
	landFrames = { value = 26, unit = "GFR", src = "DATA P_EX100.mset A005 length" },
	landFree = { value = 12, unit = "GFR", src = "DATA P_EX100.mset A005 range 2 from 12 (EXE)" },

	-- ---- Task 13: animation (core/animpick.lua). Motion lengths / loop frames: ref §29 (lines 1675-1716). ----
	-- A motion of L GFR has L + 1 baked poses (builder/gmod/skrp.py); Source cycle 0..1 = frame 0..L.
	animIdleLen = { value = 180, unit = "GFR", src = "DATA P_EX100.mset A000 (slot 2) length, loops whole" },
	animWalkLen = { value = 64, unit = "GFR", src = "DATA P_EX100.mset A001 (slot 7) length, loops whole" },
	animRunLen = { value = 40, unit = "GFR", src = "DATA P_EX100.mset A002 (slot 11) length, loops whole" },
	animNWalkLen = { value = 64, unit = "GFR", src = "DATA P_EX100.mset A001 (slot 6, no Keyblade in hand) length, loops whole" },
	animNRunLen = { value = 40, unit = "GFR", src = "DATA P_EX100.mset A002 (slot 10, no Keyblade in hand) length, loops whole" },
	animJumpLen = { value = 26, unit = "GFR", src = "DATA P_EX100.mset A003 (slot 14) length" },
	animJumpLoop = { value = 8, unit = "GFR", src = "DATA P_EX100.mset A003 loop from 8 (sora_motion.bin SKRM loop)" },
	animFallLen = { value = 32, unit = "GFR", src = "DATA P_EX100.mset A004 (slot 18) length" },
	animFallLoop = { value = 12, unit = "GFR", src = "DATA P_EX100.mset A004 loop from 12 (sora_motion.bin SKRM loop)" },
	-- Land A005 (slot 22) = landFrames above, a one-shot.
	-- s7 combo-smooth: the BATTLE variants of idle / walk / run (mset slot = motion x 4 + 0), played in KH2's battle mode
	-- (core/bstance.lua). Every ground swing A300-A304 starts and ends on bidle's frame 0 (pose bake: mean 0.0-0.5 cm),
	-- 28 cm (mean over the body bones, max 72) away from the field idle's.
	animBIdleLen = { value = 300, unit = "GFR", src = "DATA P_EX100.mset A000 (slot 0, battle) length, loops whole" },
	animBWalkLen = { value = 72, unit = "GFR", src = "DATA P_EX100.mset A001 (slot 4, battle) length, loops whole" },
	animBRunLen = { value = 32, unit = "GFR", src = "DATA P_EX100.mset A002 (slot 8, battle) length, loops whole" },
	-- recovery work (kh2sora_feature_recovery): KH2's stance-switch motion A010 (motion 6), played before the idle when
	-- the playing slot's variant class differs from the idle's (EXE). Lengths re-measured from our pose bake
	-- (27 / 71 poses = GFR + 1); 24 starts on field idle 2 f0 (0.04 cm mean) and ends on battle idle 0 (0.15), 27 starts
	-- on 0 / the swings' last pose (0.24-0.25) and ends on 2 (0.25). Once through, no root motion.
	animA010InLen = { value = 26, unit = "GFR", src = "DATA P_EX100.mset A010 (slot 24, field -> battle) length" },
	animA010OutLen = { value = 70, unit = "GFR", src = "DATA P_EX100.mset A010 (slot 27, battle -> field) length" },
	-- KH2's battle mode (EXE; Dusklight core/bstance.hpp, read in the exe by its helper stance 2026-12-04):
	-- battle wanted = an enemy (team 2) within this on the ground plane; switch after the enter / leave frames of a
	-- steady wish; after an area load every change is immediate for the grace frames.
	bstanceRange = { value = 1200, unit = "cm", src = "EXE" },
	bstanceEnter = { value = 45, unit = "GFR", src = "EXE" },
	bstanceLeave = { value = 120, unit = "GFR", src = "EXE" },
	bstanceGrace = { value = 30, unit = "GFR", src = "EXE" },
	-- Cross-fades (ref 1.1 line 113, 1.4 line 166; Dusklight docs/DUSKLIGHT_PHYSICS_IMPLEMENTATION.md §P, kh2blend.cpp).
	blendCut = { value = 2, unit = "GFR", src = "EXE: a blend <= this is a cut" },
	blendLoop = { value = 8, unit = "GFR", src = "EXE" },
	blendLong = { value = 16, unit = "GFR", src = "EXE" },
	-- A change no exe path was read for (jump / fall straight to idle: only on a reset here). Dusklight keeps its own
	-- fade there (kh2blend.cpp's "GUESS" returns); a cut here. Not measured: GUESS.
	blendUnread = { value = 0, unit = "GFR", src = "GUESS" },

	-- ---- Task 14: KH2's field camera, mode 0 (core/fieldcam.lua). The reference doc has no camera section (ref 14.2
	-- #15 "out of scope"); these come from the exe read-out in the headers of Dusklight Hearts core\
	-- kh2fieldcam.hpp and core\kh2lockcam.hpp (jobs kh2cam / lockcam, recon/2026-12-05), each with its address.
	-- Preset 0 of the table EXE (6 floats: fov, default, lock default, min, max, hk), read by EXE.
	-- Presets 1..3 are in FieldCam.preset (same source).
	camFovH = { value = 1.5, unit = "rad", src = "EXE preset table EXE +0 (horizontal fov)" },
	camFrameW = { value = 640, unit = "px", src = "EXE projection 512 / 0.8 (horizontal)" },
	camFrameH = { value = 480, unit = "px", src = "EXE projection 416 / 0.8667 (vertical)" },
	camDistDef = { value = 420, unit = "cm", src = "EXE preset table EXE +4 default distance" },
	camDistLock = { value = 380, unit = "cm", src = "EXE preset table EXE +8 lock default" },
	camDistMin = { value = 250, unit = "cm", src = "EXE preset table EXE +0xc min distance" },
	camDistMax = { value = 500, unit = "cm", src = "EXE preset table EXE +0x10 max distance" },
	camHeightK = { value = 0.008, unit = "1/cm", src = "EXE preset table EXE +0x14 hk" },
	-- look target EXE end, orbit EXE
	camLookUp = { value = 170, unit = "cm", src = "EXE look = feet + 170 up" },
	camEyeDrop = { value = 150, unit = "cm", src = "EXE eyeT.y = look.y - 150 + ..." },
	camYawRate = { value = 10 * math.pi / 180, unit = "rad/GFR", src = "EXE 10 deg" },
	-- turn = hspeed x right-stick length (pad +0x2c) x frame scale EXE (= 1.0); no speed option in the path
	-- (EXE is KH2 PC's mouse feed into the right-stick bytes, not an option)
	camStickRate = { value = 3 * math.pi / 180, unit = "rad/GFR", src = "EXE hspeed EXE 3 deg x EXE 1.0" },
	camZoomRate = { value = 8, unit = "cm/GFR", src = "EXE" },
	camZoomScale = { value = 1, unit = "ratio", src = "EXE vscale +0x04 = 1" },
	-- auto turn behind Sora, EXE tail
	camAutoK0 = { value = 0.25 * math.pi / 180, unit = "rad/GFR", src = "EXE 0.25 deg" },
	camAutoKRun = { value = 0.01 * math.pi / 180, unit = "rad/GFR per cm/GFR", src = "EXE 0.01 deg" },
	camAutoYMax = { value = 0.9, unit = "axis", src = "EXE (left y < 0.9)" },
	camRelaxStep = { value = 0.5, unit = "cm/GFR", src = "EXE" },
	camRelaxMin = { value = 1.0, unit = "cm", src = "EXE tail (relax when 1 or more away; no address in read-out)" },
	-- follow EXE, spring EXE: k = kHalf * (k0 + (run - RunSpeed 8) * kRun)
	camK0 = { value = 0.07, unit = "ratio", src = "EXE" },
	camKRun = { value = 0.0006, unit = "per cm/GFR", src = "EXE" },
	camKHalf = { value = 0.5, unit = "ratio", src = "EXE halved at 60 fps (EXE < 2)" },
	camLookExtra = { value = 0.03, unit = "ratio", src = "EXE look k + 0.03" },
	camFovRest = { value = 0.001, unit = "rad", src = "EXE fov spring rest" },
	camSpringVel = { value = 0.5, unit = "ratio", src = "EXE" },
	camSpringGain = { value = 2.5, unit = "ratio", src = "EXE" },
	camSpringRest = { value = 1.0, unit = "cm", src = "EXE rest length 1.0 (no address in read-out)" },
	camWallMargin = { value = 5, unit = "cm", src = "EXE push-off" },
	-- not KH2. Dusklight's DistanceRig height average (TP glue only; ported with its test, unused in GMod):
	camRigAvg = { value = 0.05, unit = "per GFR", src = "GUESS" },
	-- KH2 PC's mouse camera is not traced: mouse y -> zoom, one stick frame of turn (3 deg) = one zoom step (8 cm):
	camMouseZoomPerRad = { value = 8 / (3 * math.pi / 180), unit = "cm/rad", src = "GUESS" },
	-- GMod glue (cl_camera.lua), not KH2: half-size of the hull for the target pass (KH2 traces a line; the hull keeps
	-- GMod's near plane out of walls). 4 GMod units = 10.16 KH cm.
	camGap = { value = 101.6, unit = "cm", src = "GUESS" }, -- 40 u: a hole in a wall narrower than this is closed for the camera (Sora is 32 u wide, a door 48 and more)
	camHull = { value = 10.16, unit = "cm", src = "GUESS" },
	-- R2 counts as "held" (KH2 pad bit 32, no auto turn) above this trigger value. The DualSense R2 is analog.
	camR2Held = { value = 0.5, unit = "trigger", src = "GUESS" },

	-- ---- Collision (decision 0003, project decision). KH2's own numbers, documented and NOT used: the mover keeps Source's
	-- step-up 18 u, snap 20 u and hull 32 x 72 u (GMod maps' stairs are 16-18 u; KH2's 25 cm = 9.8 u would block
	-- them). Ref = Dusklight Hearts KH2 notes.
	-- Step-up about 25 cm = PH - R (ref 1.4 line 172; 16.5; table line 1433, computed GUESS-light).
	kh2StepUp = { value = 25, unit = "cm", src = "EXE step-up PH - R (ref 1.4 line 172)" },
	-- Snap-down 24 cm plus the frame's own drop = PH - H - 1 (ref 1.4 line 172; table line 1434).
	kh2SnapDown = { value = 24, unit = "cm", src = "EXE snap-down PH - H - 1, + the frame's drop (ref 1.4 line 172)" },
	-- BG (background collision) body radius (ref table line 1430; size GUESS-light).
	kh2BgRadius = { value = 90, unit = "cm", src = "DATA P_EX100 row 0 + EXE BG radius (ref line 1430)" },
	-- P2 (kh2sora_feature_actorpush): KH2's actor push-out (EXE from the move solve EXE, before the
	-- map). Sora's push body = P_EX100.mdlx collision row 1 (type 1 push, shape 0 = ellipsoid; Ref 28.6): r across,
	-- h = half-height, centred ph above the feet.
	pushSoraR = { value = 35, unit = "cm", src = "DATA P_EX100.mdlx collision row 1 r (shape 0)" },
	pushSoraH = { value = 55, unit = "cm", src = "DATA P_EX100.mdlx collision row 1 h (shape 0)" },
	pushSoraPh = { value = 85, unit = "cm", src = "DATA P_EX100.mdlx collision row 1 ph" },
	-- the push depth is (r sum + this) / r sum of the overlap (EXE)
	pushMargin = { value = 5, unit = "cm", src = "EXE = 5.0" },
	-- the share: the other actor moves pen x wSora / (wSora + wOther), Sora the rest (EXE)
	pushSoraWeight = { value = 100, unit = "weight", src = "DATA 00objentry P_EX100 +0x50 (field name Weight: PUBLIC OpenKH)" },
	-- a GMod NPC / NextBot has no objentry: a human-size one weighs as most Heartless (79 of the 150 M_EX entries are
	-- 100, DATA 00objentry +0x50); bigger hulls weigh more by volume (GUESS)
	pushNpcWeight = { value = 100, unit = "weight", src = "GUESS" },

	-- ---- Mover glue (sh_move.lua / core/movemath.lua), not KH2. GMod units (u) where marked: host-side numbers of
	-- the Source-style mover (decision 0001 / 0003), never KH2 values, so they are not converted through units.lua.
	-- Walkable floor: a hit normal with z >= this (Source's 0.7).
	moveFloorNz = { value = 0.7, unit = "normal z", src = "GUESS" },
	-- An air step's end within this many u over a floor counts as landed.
	moveLandProbe = { value = 0.25, unit = "u", src = "GUESS" },
	-- The floor under a standing player (the slope normal / a fresh state): probe this many u down.
	moveGroundProbe = { value = 2, unit = "u", src = "GUESS" },
	-- Ground snap reach = ply:GetStepSize() + this many u (Source 18 + 2 = 20 u).
	moveSnapExtra = { value = 2, unit = "u", src = "GUESS" },
	-- The keyboard's walk key (+walk) = this stick tilt: past the 60/127.5 dead zone, below the 0.8 run line (no KH2
	-- PC keyboard mapping traced).
	walkTilt = { value = 0.5, unit = "mag", src = "GUESS" },

	-- ---- Phase 2 Task 2: Dodge Roll (core/roll.lua) and hurt (core/hurt.lua). Ref 6.1 / 6.2 / 8.1-8.9. ----
	-- Dodge Roll A180: 52 GFR; KEEP_MOTION (range 49) 0..34; BLEND_TO_IDLE from 36; ALLOW_RC from 8 (Ref 6.2 lines 426-429).
	rollFrames = { value = 52, unit = "GFR", src = "DATA P_EX100.mset A180 (slot 838) length" },
	rollKeepEnd = { value = 34, unit = "GFR", src = "DATA P_EX100.mset A180 range 49 KEEP_MOTION 0..34" },
	rollFreeFrom = { value = 36, unit = "GFR", src = "DATA P_EX100.mset A180 range BLEND_TO_IDLE from 36 (EXE)" },
	rollRcFrom = { value = 8, unit = "GFR", src = "DATA P_EX100.mset A180 range ALLOW_RC from 8" },
	-- Invulnerable frames by Dodge Roll level 1..4 (LV1, LV2, LV3, MAX); counted down 1 per KH frame (Ref 6.2 lines 439-444).
	-- (Ref 6.2's table has a 5th value, 36: not carried, the level is clamped 1..4.)
	rollIframes = { value = { 10, 16, 24, 32 }, unit = "GFR by level", src = "DATA 03system.bin fmab +0x40 DodgeRollInvulnerableFrame (EXE)" },
	-- Land GFR 0..11 has no free range: no roll / guard out of it (Ref 6.1 line 412).
	landNoActionEnd = { value = 11, unit = "GFR", src = "EXE free range 0/1/2 needed (DATA P_EX100.mset A005 free from 12)" },

	-- Hurt: push (class 3; Ref 8.2 lines 670-677).
	hitBackSmall = { value = 200, unit = "power", src = "DATA 03system.bin pref/sstm HitBackSmall (EXE)" },
	pushFactor = { value = 0.1, unit = "cm/GFR per power", src = "EXE push speed = P * 0.1" },
	pushDecay = { value = 0.9, unit = "per GFR", src = "EXE speed *= 0.9 each KH frame" },
	pushStop = { value = 1.0, unit = "cm/GFR", src = "EXE stops below 1 cm/frame" },
	-- Ledge edge probe while a push is active (Ref 16.5 / 21.3): the grounded move lengthened by 0.2 x R; no floor
	-- there = the move is cancelled and the push zeroed (flinch pushes never knock Sora off a ledge).
	edgeProbe = { value = 18, unit = "cm", src = "EXE 0.2 x BG R 90 (ref 16.5 line 1242)" },
	-- Air flinch hop (Ref 8.3 lines 690-693).
	airFlinchUp = { value = 50, unit = "cm", src = "EXE" },
	hitBackToJump = { value = 0.048, unit = "per power", src = "DATA 03system.bin pref/sstm HitBackToJump (EXE)" },
	-- Blow (class 4; Ref 8.4 lines 697-710).
	blowUp = { value = 24, unit = "cm/GFR", src = "DATA 03system.bin pref/sstm BlowUp (EXE case 4)" },
	blowSpeed = { value = 40, unit = "cm/GFR", src = "DATA 03system.bin pref/sstm BlowSpeed (EXE case 4)" },
	blowMinXZ = { value = 0.1, unit = "ratio", src = "DATA 03system.bin pref/sstm BlowMinXZ (EXE)" },
	blowBrakeXZ = { value = 0.8, unit = "per step", src = "DATA 03system.bin pref/sstm BlowBrakeXZ (EXE)" },
	blowBrakeUp = { value = 0.8, unit = "per step", src = "DATA 03system.bin pref/sstm BlowBrakeUp (EXE)" },
	-- Reaction motions (Ref 8.2 lines 679-681, 8.3 line 689, 8.4 lines 721-723).
	flinchFrames = { value = 70, unit = "GFR", src = "DATA P_EX100.mset A200-A203 length" },
	flinchFreeFrom = { value = 50, unit = "GFR", src = "DATA P_EX100.mset A200-A203 BLEND_TO_IDLE from 50" },
	airFlinchFrames = { value = 36, unit = "GFR", src = "DATA P_EX100.mset A204/A205 length, no free range" },
	blowLandFreeFrom = { value = 40, unit = "GFR", src = "DATA P_EX100.mset A211/A214 free from 40" },
	-- Blow motion lengths and air-loop starts (Ref 8.4 lines 721-723; animpick / loco read these).
	blowFFrames = { value = 28, unit = "GFR", src = "DATA P_EX100.mset A210 (blow front) length" },
	blowBFrames = { value = 26, unit = "GFR", src = "DATA P_EX100.mset A213 (blow back) length" },
	blowFLandFrames = { value = 50, unit = "GFR", src = "DATA P_EX100.mset A211 (blow front land) length" },
	blowBLandFrames = { value = 52, unit = "GFR", src = "DATA P_EX100.mset A214 (blow back land) length" },
	blowFLoop = { value = 8, unit = "GFR", src = "DATA P_EX100.mset A210 loops from GFR 8" },
	blowBLoop = { value = 6, unit = "GFR", src = "DATA P_EX100.mset A213 loops from GFR 6" },
	-- Aerial Recovery (aerialrec plan; research our notes; EXE).
	-- Our params bake has no plyr table: the three plyr rows keep the research tag (Dusklight DATA_AUDIT, not re-measured).
	aerialRecH = { value = 100, unit = "cm", src = "DATA 03system plyr BlowRecoveryH, base record (Dusklight DATA_AUDIT, not re-measured)" },
	aerialRecV = { value = 10, unit = "cm/GFR", src = "DATA 03system plyr BlowRecoveryV (Dusklight DATA_AUDIT, not re-measured)" },
	aerialRecAfter = { value = 16, unit = "GFR", src = "DATA 03system plyr BlowRecoveryTime; EXE +0x110 >= (Dusklight DATA_AUDIT, not re-measured)" },
	aerialRecFrames = { value = 30, unit = "GFR", src = "DATA P_EX100.mset slot 162 (A212) length (re-measured: combatdata.build_combat frames 30)" },
	aerialRecNoHitEnd = { value = 16, unit = "GFR", src = "DATA P_EX100.mset slot 162 range 27 NO_HIT 0..16" },
	aerialRecAirFrom = { value = 24, unit = "GFR", src = "DATA P_EX100.mset slot 162 range 1 (re-measured free_from 24)" },
	aerialRecParryEnd = { value = 16, unit = "GFR", src = "DATA P_EX100.mset slot 162 range 10 0..16 (atkp 124, group 6)" },
	aerialRecParryR = { value = 80, unit = "cm", src = "DATA P_EX100.mdlx collision row 18: group 6, type 6, sphere, bone 2, r 80" },
	aerialRecParryY = { value = 102.62, unit = "cm", src = "DATA skel.txt bone 2 bind height; GUESS-light: A212's own hip height not used" },
	-- atkp KnockbackStrength1/2 = 32767 means "use the system default" (Ref 8.1 line 656).
	ksDefault = { value = 32767, unit = "raw", src = "EXE atkp KnockbackStrength 32767 = sstm default" },
	-- GMod damage -> KH2 hit mapping (core/hitmap.lua). GMod has no KH2 attack params (atkp), so all of it is GUESS.
	-- GUESS reasons: GMod has no atkp (react / KnockbackStrength), so a damage force this long (big physics hit) = a blow;
	-- react 3 (flinch + push) is the plain hit; react 4 (blow) for explosions and huge force.
	-- master review I2: class 5, KH2's TORNADO catch (core/react.lua catch_vel; research guesses2-ghidra 2)
	catchPull = { value = 0.1, unit = "1/GFR", src = "EXE (distance - hold radius) x 0.1" },
	catchMax = { value = 20, unit = "cm/GFR", src = "EXE clamp -20 .. 20" },
	catchMargin = { value = 0.25, unit = "s", src = "GUESS (ours, not KH2; review round 3 F1): how late an attacker's commands may be before a catch lets go" },
	catchPop = { value = 20, unit = "cm/GFR", src = "EXE (ACTION_TORNADO let go: random 0 .. 20 up, then Fall)" },
	hitPushHalf = { value = 0.5, unit = "x power", src = "EXE push power x 0.5 for react 0x0C / 0x0D (Ref 8.2)" },
	hitForceBlow = { value = 20000, unit = "force length", src = "GUESS" },
	hitReactFlinch = { value = 3, unit = "react", src = "GUESS" },
	hitReactBlow = { value = 4, unit = "react", src = "GUESS" },
	-- our rule A (s5, auto-fire): a bullet (DMG_BULLET / DMG_BUCKSHOT) below hitBulletHeavy damage pushes only, at half
	-- power (react 0x0C: class 1, P x hitPushHalf = about 90 cm; our choice s5), so an SMG cannot stun-lock Sora;
	-- heavier rounds (.357, ~40) flinch (react 3).
	-- GUESS reasons: HL2 SMG / AR2 / pistol rounds deal 3-12, the .357 40+; the split is ours, not KH2's.
	hitReactBullet = { value = 0x0C, unit = "react", src = "GUESS" },
	hitBulletHeavy = { value = 25, unit = "GMod damage", src = "GUESS" },

	-- ---- Phase 3 Task 2: combat (later pure-Lua cores read these). Rows from the phase 3 brief (task-2-brief.md).
	-- Combo and finisher counts (attack sequences, EXE dword 0x01010303 at EXE).
	comboGround = { value = 3, unit = "hits", src = "EXE dword 0x01010303" },
	comboAir = { value = 3, unit = "hits", src = "EXE dword 0x01010303" },
	finisherCount = { value = 1, unit = "hits", src = "EXE dword 0x01010303" },
	-- Combo abilities (aircombo1): per-copy deltas on the base counts above; the exe sums signed bytes.
	abilComboPlusGround = { value = 1, unit = "per copy", src = "EXE (Combo Plus +1 ground)" }, -- drive task 5
	abilAirPlusAir = { value = 1, unit = "per copy", src = "EXE" },
	abilFinishPlusFin = { value = 1, unit = "per copy", src = "EXE" },
	abilNegGround = { value = -1, unit = "per copy", src = "EXE" },
	abilNegAir = { value = -1, unit = "per copy", src = "EXE" },
	-- support_a task 3 (core/support.lua): the damage support abilities, per copy
	comboDamageUp = { value = 10, unit = "% per combo hit per copy", src = "DATA 03system sstm ComboDamageUp; EXE (item 390)" },
	airComboDamageUp = { value = 10, unit = "% per combo hit per copy", src = "EXE (item 391 adds the same sstm field ComboDamageUp)" },
	defenseMaster = { value = 0.25, unit = "of max HP per copy", src = "DATA 03system sstm DefenseMaster; EXE" },
	defenseMasterRatio = { value = 50, unit = "% of the damage", src = "DATA 03system sstm DefenseMasterRatio; EXE" },
	defenderUp = { value = 3, unit = "Def per copy", src = "DATA 03system sstm Defender; EXE" },
	onceMoreLo = { value = 10, unit = "KH2 motion id", src = "EXE" },
	onceMoreHi = { value = 39, unit = "KH2 motion id", src = "EXE" },
	-- a player whose commands stop (lag, a frozen client) stays in his damage motion on the server: after this long it counts as over
	onceMoreStall = { value = 50, unit = "GFR", src = "GUESS (GMod only): the flinch's length, flinchFreeFrom" },
	abilPlusMaxCopies = { value = 3, unit = "copies", src = "GUESS: the exe has no cap (EXE signed sums); KH2's item count decides" },
	-- Command lock after the last swing: P_EX100.mset A300-A302 trigger 16 at the last frame. Whether it survives into
	-- the next input is GUESS-light (ref 14).
	cmdLockAfterSwing = { value = 8, unit = "GFR", src = "DATA P_EX100.mset A300-A302 trigger 16 @ last frame (survival GUESS-light, ref 14)" },
	-- Turn near a target, and the turn step multiplier (see Task 4 Step 0 for the per-GFR vs per-step reading).
	slashReach = { value = 550, unit = "cm", src = "GUESS (ours, D-GC-11, user): Retaliating Slash's carry (Attack.carry): how far to the side" },
	slashReachUp = { value = 600, unit = "cm", src = "GUESS (ours, D-GC-11): the same up and down (Sephiroth's highest throw: 573)" },
	slashGap = { value = 40, unit = "cm", src = "GUESS (ours, D-GC-11): the carry stops this far from the target's edge" },
	slashSpinUp = { value = 100, unit = "cm", src = "GUESS (ours, D-GC-11): the target's middle over his soles in the spin" },
	slashSlamUp = { value = 65, unit = "cm", src = "GUESS (ours, D-GC-11): the same in the slam" },
	slashMakeUp = { value = 35, unit = "GFR", src = "GUESS (ours, D-GC-11): the spin's window stays open to here (DATA: 22) for a hit that is missing" },
	slashSlam = { value = 24, unit = "GFR", src = "GUESS (ours, D-GC-11): from here on he goes to the slam's height" },
	slashCarryEnd = { value = 50, unit = "GFR", src = "DATA P_EX100.mset slot 688: the slam's window ends" },
	slashEase = { value = 0.45, unit = "", src = "GUESS (ours, D-GC-11): the share of the way left that he goes in 2 GFR" },
	hslashEnd = { value = 44, unit = "GFR", src = "DATA P_EX100.mset slot 772: the second window ends" },
	hslashReach = { value = 300, unit = "cm", src = "GUESS (ours, D-GC-12, user): Horizontal Slash follows a target that is this much out of the blade's way" },
	hslashSlack = { value = 30, unit = "cm", src = "GUESS (ours, D-GC-12): farther off than slashGap by more than this = he follows" },
	hslashLow = { value = 18, unit = "cm", src = "GUESS (ours, D-GC-12): the target's middle over his soles, at least (lower would put him on the floor beside a small one)" },
	hslashHigh = { value = 130, unit = "cm", src = "GUESS (ours, D-GC-12): the same, at most" },
	slashStep = { value = 120, unit = "cm", src = "GUESS (ours, D-GC-11): at most this far in 2 GFR" },
	turnNear = { value = 50, unit = "cm", src = "EXE" },
	-- Task 4 Step 0: the 2 (EXE = 2.0f) multiplies the window's deg x pi/180 ONCE PER GFR: EXE is reached from the
	-- motion clock's range handler (EXE case 22 / 28 -> EXE),
	-- which runs every frame. So A300's 15 deg window turns 30 deg / GFR = 60 deg per 2-GFR Loco step (our notes).
	turnStepMul = { value = 2, unit = "x per GFR", src = "EXE = 2.0, per GFR via EXE" },
	-- Sora's collision parts: up and radius (P_EX100.mdlx collision row 3).
	soraPartUp = { value = 70, unit = "cm", src = "DATA P_EX100.mdlx collision row 3 (EXE)" },
	soraMiddleUp = { value = 105, unit = "cm", src = "EXE bone word 0x4009 = DATA P_EX100.mdlx collision row type 9: root, 105 up" },
	soraPartR = { value = 55, unit = "cm", src = "DATA P_EX100.mdlx collision row 3 (EXE)" },
	-- Attack edge-entry probe (phase 3). Separate from the phase-2 push probe edgeProbe (18 cm, unchanged above).
	atkEdgeProbe = { value = 85, unit = "cm", src = "EXE: plyr AttackJFront -5 + BG R 90" },
	-- Ledge drop probe (EXE, ref 16.5). No existing edgeDrop row: added as the brief says.
	edgeDrop = { value = 24, unit = "cm", src = "EXE (ref 16.5)" },
	-- Sweep scale.
	sweepK = { value = 1.5, unit = "ratio", src = "EXE" },
	-- Blade hitboxes (kh2hitbox.hpp 6-8): R = radius, D = the offsets along the blade (flat rows: a number list).
	bladeG1R = { value = 40, unit = "cm", src = "DATA W_EX010.mdlx type-6 rows (kh2hitbox.hpp 6-8)" },
	bladeG1D = { value = { 0, -34, -40, -68 }, unit = "cm", src = "DATA W_EX010.mdlx type-6 rows (kh2hitbox.hpp 6-8)" },
	bladeG2R = { value = 60, unit = "cm", src = "DATA W_EX010.mdlx type-6 rows (kh2hitbox.hpp 6-8)" },
	bladeG2D = { value = { 0, -34, -68 }, unit = "cm", src = "DATA W_EX010.mdlx type-6 rows (kh2hitbox.hpp 6-8)" },
	-- aircombo2 task 4: group 6 (Aerial Finish's windows); core/blade.lua gives its spheres only with kh2sora_feature_airfinish 1
	bladeG6R = { value = 120, unit = "cm", src = "DATA W_EX010.mdlx collision type-6 row 15" },
	bladeG6D = { value = { -80 }, unit = "cm", src = "DATA W_EX010.mdlx collision type-6 row 15" },
	-- group 7 (Trinity Limit's ten hits): for a host with kh2sora_feature_keyblades 0; else gen/kbreach.lua's rows, the same for every Keyblade
	bladeG7R = { value = 130, unit = "cm", src = "DATA W_EX010.mdlx collision type-6 rows, group 7" },
	bladeG7D = { value = { -42 }, unit = "cm", src = "DATA W_EX010.mdlx collision type-6 rows, group 7" },
	-- abilities_a task 4: group 5 (Guard Break's 28..42 window); core/blade.lua gives its spheres only with ga
	-- (kh2sora_feature_abilities_a 1). Two spheres with their own radii: R is a list, sphere i gets R[i].
	bladeG5D = { value = { -80, -190 }, unit = "cm", src = "DATA W_EX010.mdlx collision type-6 rows, group 5 (two spheres; read 2026-12-14 with builder/gmod/kbreach.spheres: (5, 80, 120), (5, 190, 80))" },
	bladeG5R = { value = { 120, 80 }, unit = "cm", src = "DATA W_EX010.mdlx collision type-6 rows, group 5 (two spheres; read 2026-12-14 with builder/gmod/kbreach.spheres: (5, 80, 120), (5, 190, 80))" },
	-- aircombo2 task 4: KH2's per-target hit timers (core/rehit.lua); a full table stores nothing: that attack never hits that target again (EXE)
	rehitSlots = { value = 4, unit = "slots",
		src = "EXE (4 hit-timer slots per target; Dusklight abilair 8.1)" },
	-- Stats: Sora's strength and defence (lvup char 1 row 0), the key blade attack (item 41 -> stat 80 Attack), HP.
	soraStr = { value = 2, unit = "stat", src = "DATA 00battle lvup char 1 row 0" },
	soraDef = { value = 2, unit = "stat", src = "DATA 00battle lvup char 1 row 0" },
	keyAttack = { value = 3, unit = "stat", src = "DATA 03system item 41 -> stat 80 Attack" },
	soraHp = { value = 20, unit = "HP", src = "DATA 00battle plrp char 1 Hp" },
	-- Lock-on ranges (sstm LockOnRange / ReleaseRange).
	lockRange = { value = 1200, unit = "cm", src = "DATA sstm LockOnRange" },
	lockRelease = { value = 1500, unit = "cm", src = "DATA sstm ReleaseRange" },
	-- Auto-target (plyr record 1, +0x5C..0x70).
	autoRange = { value = 300, unit = "cm", src = "DATA plyr record 1 +0x5C" },
	-- a form's autoDown (the record's AutoLockonMaxHeight) is used once formroot work's Target.auto argument is in
	autoUp = { value = 435, unit = "cm", src = "DATA plyr record 1 +0x60" },
	autoDown = { value = 50, unit = "cm", src = "DATA plyr record 1 +0x64" },
	autoHAdj = { value = 0.4, unit = "ratio", src = "DATA plyr record 1 +0x68" },
	autoInner = { value = 0.25, unit = "ratio", src = "DATA plyr record 1 +0x6C" },
	autoTime = { value = 60, unit = "GFR", src = "DATA plyr record 1 +0x70" },
	-- Target box when a GMod entity has no KH2 parts (only used when the OBB is degenerate).
	tgtUp = { value = 80, unit = "cm", src = "GUESS" },
	tgtR = { value = 50, unit = "cm", src = "GUESS" },
	-- Stick flick thresholds (Kairi's values, not measured).
	flickOn = { value = 0.6, unit = "stick mag", src = "GUESS" },
	flickOff = { value = 0.3, unit = "stick mag", src = "GUESS" },
	-- Lock camera (kh2lockcam.hpp). Units are part of the contract: fraction, cm, cm, deg, cm, cm.
	lockcamFraction = { value = 0.3, unit = "fraction", src = "EXE" },
	watchcamFraction = { value = 1, unit = "fraction", src = "EXE" }, -- the same for camera_watch (mode 3, EXE)
	lockcamChest = { value = 170, unit = "cm", src = "EXE" },
	lockcamBody = { value = 100, unit = "cm", src = "EXE" },
	lockcamYawNudge = { value = 20, unit = "deg", src = "EXE" },
	lockcamNear = { value = 300, unit = "cm", src = "EXE" },
	lockcamDistStep = { value = 2, unit = "cm", src = "EXE" },
	-- (task 11) the rest of kh2lockcam.hpp's framing rule
	lockcamRelaxStep = { value = 1, unit = "cm/GFR", src = "EXE dist steps 1 toward the lock default" },
	lockcamSteepDown = { value = 0.5, unit = "ratio", src = "EXE down-component limit" },
	lockcamRectX = { value = 224 / 256, unit = "half-width", src = "EXE rect EXE x 32..480 of 512" },
	lockcamRectY = { value = 200 / 208, unit = "half-height", src = "EXE rect EXE y 8..408 of 416" },

	-- (weapons task 2) upper-body twist limit of the aimed-gun pose (core/gunpose.lua reads it). Not measured.
	gunTwistMax = { value = 65, unit = "deg", src = "GUESS" },
	-- weapons task 4 fix 1: a stick intent within this of straight behind the aim keeps gun_face's clamp side (hysteresis)
	gunBackBand = { value = 10, unit = "deg", src = "GUESS" },

	-- ---- Phase 4: Guard (core/guard.lua). Dusklight core/guard.hpp measured 2026-12-04 from KH2; not re-measured from our
	-- own bake (build\kh2 does not expose slot lengths / range bits), so the tag is the Dusklight one.
	-- Guard = P_EX100 mset slot 692 (A322): 60 GFR, window GFR 6..37, ALLOW_RC from 8, free (BLEND_TO_IDLE) from 52.
	guardFrames = { value = 60, unit = "GFR", src = "DATA P_EX100.mset slot 692 (Dusklight guard.hpp, measured 2026-12-04)" },
	guardWinFrom = { value = 6, unit = "GFR", src = "DATA sora_hits atkp 161 window (Dusklight guard.hpp, measured 2026-12-04)" },
	guardWinTo = { value = 37, unit = "GFR", src = "DATA sora_hits atkp 161 window (Dusklight guard.hpp, measured 2026-12-04)" },
	guardRcFrom = { value = 8, unit = "GFR", src = "DATA P_EX100.mset slot 692 range ALLOW_RC (Dusklight guard.hpp, measured 2026-12-04)" },
	guardFreeFrom = { value = 52, unit = "GFR", src = "DATA P_EX100.mset slot 692 range BLEND_TO_IDLE (Dusklight guard.hpp, measured 2026-12-04)" },
	-- frame trigger 21 at GFR 0, param 360: he faces the lock object's target at once (EXE case 0x15 -> EXE ->
	-- EXE, none within turnNear, -> EXE); Limit's K322 (P_EX100_KH1F.mset slot 692) has the same
	guardTurnDeg = { value = 360, unit = "deg", src = "DATA P_EX100.mset slot 692 frame trigger 21 @0" },
	-- Reflect = slot 168 (A321, motion 42 AUTO_GUARD): 70 GFR, window GFR 0..40 (atkp 162), free from 40.
	reflectFrames = { value = 70, unit = "GFR", src = "DATA P_EX100.mset slot 168 (Dusklight guard.hpp, measured 2026-12-04)" },
	reflectWinTo = { value = 40, unit = "GFR", src = "DATA sora_hits atkp 162 window (Dusklight guard.hpp, measured 2026-12-04)" },
	reflectFreeFrom = { value = 40, unit = "GFR", src = "DATA P_EX100.mset slot 168 range BLEND_TO_IDLE (Dusklight guard.hpp, measured 2026-12-04)" },
	-- Invulnerable after a block: EXE writes +0xD70 = 80.0f, ticked down by the frame step (EXE).
	guardInvuln = { value = 80, unit = "GFR", src = "EXE +0xD70 = 80.0f (Dusklight guard.hpp, measured 2026-12-04)" },
	-- Reflect slide: 20 cm/GFR, x 0.9^dt (EXE power 200 x 0.1; decay EXE 0.9^dt).
	reflectSlide = { value = 20, unit = "cm/GFR", src = "EXE power 200 x 0.1 (Dusklight guard.hpp, measured 2026-12-04)" },
	reflectSlideDecay = { value = 0.9, unit = "ratio/GFR", src = "EXE 0.9^dt (Dusklight guard.hpp, measured 2026-12-04)" },
	-- The cone of a block = the window's own atkp Range, degrees to EACH side of Sora's facing (EXE; guesses2-ghidra
	-- 10): row 161 (the Guard's window, Flash Step 22..30) 120; row 162 (A321's own window, Guard Break 5..42, Flash Step 17..22)
	-- 180 = all round.
	guardFrontDeg = { value = 120, unit = "deg", src = "DATA 00battle atkp 161 Range (EXE)" },
	deflectFrontDeg = { value = 180, unit = "deg", src = "DATA 00battle atkp 162 Range (EXE)" },
	-- (guard task 4, decided s7) A blocked melee hit repels the attacker: a light KH2 push (react 0x0C: class 1 push at
	-- hitPushHalf power, ks default). KH2's RefactOther repel of an enemy is per enemy (not traced): GUESS.
	guardRepelReact = { value = 0x0C, unit = "react", src = "GUESS" },
	-- (fx plan task 6) A swing that touches the world (atkp Flags bit 0 "BG Hit": ids 126 / 128 / 131) rebounds Sora:
	-- EXE (once per swing): grounded motion 41 = A320 (slot 164), the push along -facing at power
	-- 50 (EXE: the same push as a hit's, pushFactor / pushDecay / pushStop above), next motion idle; airborne motion
	-- 43 = A350 (slot 172), next Fall, the air hop-back EXE (airFlinchUp 50 cm, power x hitBackToJump).
	wallPush = { value = 50, unit = "power", src = "EXE" },
	wallFrames = { value = 60, unit = "GFR", src = "DATA P_EX100.mset slot 164 (A320) length (Dusklight DATA_AUDIT)" },
	wallFreeFrom = { value = 40, unit = "GFR", src = "DATA P_EX100.mset slot 164 (A320) range 2 from 40 (Dusklight DATA_AUDIT)" },
	airWallCmdLock = { value = 20, unit = "GFR", src = "DATA P_EX100.mset slot 172 (A350) frame trigger 16 @40 = DISABLE_COMMAND_TIME 20 (gen/combat.lua motion airwall cmdlock, re-measured)" },
	airWallFrames = { value = 40, unit = "GFR", src = "DATA P_EX100.mset slot 172 (A350) length (Dusklight DATA_AUDIT)" },
	-- (sound task 5) EmitSound level per sound class (cl_sound.lua). Not KH2 numbers: the user's "like GMod's player
	-- sounds" (75 dB: full volume to ~200 u, gone by ~1250 u; spec goal 7), one row per class so each can be tuned (decided s6).
	snd_level_step = { value = 75, unit = "dB", src = "GUESS" },
	snd_level_swing = { value = 75, unit = "dB", src = "GUESS" },
	snd_level_voice = { value = 75, unit = "dB", src = "GUESS" },
	snd_level_hit = { value = 75, unit = "dB", src = "GUESS" },
	-- (FX plan task 3) Spark instances alive at once (core/fxplay.lua); the oldest is recycled past it. Kairi's count.
	fxSlots = { value = 32, unit = "count", src = "GUESS" },
	-- (FX plan task 4) The Keyblade ribbon (core/trail.lua; research B section 1, our notes). Ring size = command
	-- byte +0xE of element 10's pppRyjDrawShipolyBone. Edges = 0.65 x / 3.70 x bone 2's length 21.107 along its -X.
	trailSamples = { value = 8, unit = "count", src = "DATA W_EX010.a.us element 10 pppRyjDrawShipolyBone +0xE (EXE)" },
	trailInner = { value = 13.7, unit = "cm", src = "EXE, DATA W_EX010.a.us element 10 +0x44 x W_EX010.mdlx bone 2 +0x1C" },
	trailOuter = { value = 78.1, unit = "cm", src = "EXE, DATA W_EX010.a.us element 10 +0x48 x W_EX010.mdlx bone 2 +0x1C" },
	-- (drive task 4) KH2 Drive gauge + form gauge (core/drive.lua). Points: 100 per bar.
	driveBarPoints = { value = 100, unit = "points", src = "EXE (via Kairi sora_drive.h:114)" },
	driveMaxCap = { value = 9, unit = "bars", src = "EXE (via Kairi sora_drive.h:10)" },
	driveMaxMin = { value = 3, unit = "bars", src = "GUESS: KH2 new game, PHH START_DRIVE_MAX via Kairi sora_drive.h:36" },
	driveEnemy = { value = 0.75, unit = "ratio", src = "DATA 03system sstm DriveEnemy" },
	formHitCost = { value = 15, unit = "GFR/DriveDrain", src = "DATA sstm ChangeTimeSubRate; EXE (state 2: in a form)" },
	formHitEnemy = { value = 0.2, unit = "ratio", src = "DATA sstm ChangeTimeEnemy; EXE (a ZAKO = ordinary enemy; a BOSS pays 1)" },
	formOrbTime = { value = 12, unit = "GFR/point", src = "DATA sstm ChangeTimeAddRate; EXE (state 2: in a form)" },
	mpDriveRate = { value = 2.0, unit = "ratio", src = "DATA sstm MpDriveRate" },
	driveTime = { value = 600, unit = "GFR", src = "DATA sstm DriveTime (GFR per bar)" },
	driveTimeRelax = { value = 0.5, unit = "ratio", src = "DATA sstm DriveTimeRelax" },
	formBaseBars = { value = 3, unit = "bars", src = "EXE (via Kairi src/runtime/sora_form.h:462): LV - 1 + 3" },
	driveStart = { value = 0, unit = "points", src = "GUESS" },
	-- anti task 3: Anti Form's roll and rules (core/anti.lua, core/drive.lua; pinned by builder/tests/test_anti_data.py)
	antiFormDriveCount = { value = 5, unit = "count", src = "DATA 03system sstm AntiFormDriveCount; EXE: form gauge bars = this - 2 + 3" },
	antiFormSubCount = { value = 6, unit = "points", src = "DATA 03system sstm AntiFormSubCount; EXE: Anti points an Anti Form costs" },
	antiFormDamageRate = { value = 1.5, unit = "ratio", src = "DATA 03system sstm AntiFormDamageRate; EXE: damage taken in Anti" },
	antiChance = { value = { { pts = 10, pct = 25 }, { pts = 5, pct = 10 } }, unit = "points / percent",
		src = "DATA 00battle fmlv form 6 (Exp = points needed, Growth = percent); EXE: the first row reached" },
	antiLcgMul = { value = 0x10DCD, unit = "-", src = "EXE (KH2's random numbers: seed x this, 32 bits)" },
	antiLcgDiv = { value = 0x28F5C29, unit = "-", src = "EXE (seed / this = 0..99)" },
	-- drive task 5: High Jump arc height per ability level 1..4 (core/forms.lua Forms.jump; level 0 = the prty jump).
	highJumpHeight = { value = { 235, 310, 385, 585 }, unit = "cm", src = "DATA 03system pref fmab HighJumpHeight rows 0..3" },
	-- master task 4: Aerial Dodge (growth 2; core/loco.lua header "Aerial Dodge") per level 1..4 (row 5 = KH2's forced level)
	airDodgeHeight = { value = { 145, 155, 200, 300, 1700 }, unit = "cm", src = "DATA 03system pref fmab rows 0..4 AirDodgeHeight" },
	airDodgeSpeed = { value = { 18, 24, 30, 36, 36 }, unit = "cm/GFR", src = "DATA 03system pref fmab rows 0..4 AirDodgeSpeed" },
	airDodgeFree = { value = 4, unit = "GFR", src = "DATA P_EX100_TRIF.mset slot 810 (A160) range 1 from 4 (base P_EX100.mset the same)" },
	airDodgeFrames = { value = 12, unit = "GFR", src = "DATA P_EX100_TRIF.mset slot 810 length (base the same)" },
	airDodgeLoop = { value = 4, unit = "GFR", src = "DATA P_EX100_TRIF.mset slot 810 SKRM loop (base the same)" },
	-- wisdom task 4: KH2's momentum, for a motion with range 42 (EXE via PHYS_REF 1.2), per 2-GFR step:
	-- stick v = a v + (1 - a) target, no stick v = b v. Base (and Valor / Master): 0 = the speed is reached / lost at once
	prtyAccel = { value = 0, unit = "ratio/step", src = "DATA 03system pref prty row 1 Accel" },
	prtyBrake = { value = 0, unit = "ratio/step", src = "DATA 03system pref prty row 1 Brake" },
	-- wisdom task 4: Quick Run (growth 3, KH2's air slide: core/qrun.lua) per level 1..4; brakes per 2-GFR step
	qrunTime = { value = { 14, 18, 40, 40 }, unit = "GFR", src = "DATA 03system pref fmab rows 0..3 AirSlideTime" },
	qrunSpeed = { value = { 30, 34, 38, 38 }, unit = "cm/GFR", src = "DATA 03system pref fmab rows 0..3 AirSlideSpeed" },
	qrunBrake = { value = { 0.94, 0.95, 0.96, 0.98 }, unit = "ratio/step", src = "DATA 03system pref fmab rows 0..3 AirSlideBrake (EXE)" },
	qrunStopBrake = { value = 0.93, unit = "ratio/step", src = "DATA 03system pref fmab AirSlideStopBrake (EXE)" },
	qrunIframes = { value = { 0, 8, 12, 16 }, unit = "GFR", src = "DATA 03system pref fmab rows 0..3 AirSlideInvulnerableFrames" },
	-- ledge grab (core/ledge.lua)
	hangHeight = { value = 150, unit = "cm", src = "DATA 03system prty base +0x10 HangHeight: hands over the feet (EXE)" },
	hangMargin = { value = 210, unit = "cm", src = "DATA 03system prty base +0x14 HangMargin: the floor this far under the edge" },
	hangRangeH = { value = 30, unit = "cm", src = "DATA 03system sstm +0x8 HangRangeH: the edge up to this over the hands (the side read: EXE)" },
	hangRangeL = { value = 60, unit = "cm", src = "DATA 03system sstm +0xC HangRangeL: the edge down to this under the hands" },
	hangRangeXZ = { value = 20, unit = "cm", src = "DATA 03system sstm +0x10 HangRangeXZ: past the body radius (kh2BgRadius)" },
	hangApexPlus = { value = 6, unit = "GFR", src = "EXE airtime > apex + 6" },
	hangFlatAir = { value = 15, unit = "GFR", src = "EXE airtime > 15 with apex 0" },
	hangDropGfr = { value = 16, unit = "GFR", src = "DATA P_EX100.mset slot 30 range 1 AIR from 16" },
	hangFrames = { value = 190, unit = "GFR", src = "DATA P_EX100.mset slot 30 (A100) length" },
	hangLoop = { value = 110, unit = "GFR", src = "DATA P_EX100.mset slot 30 loop start" },
	leapFrames = { value = 26, unit = "GFR", src = "DATA F_TT000.mset slot 252 (AX70, entry 0010) length" },
	leapLoop = { value = 8, unit = "GFR", src = "DATA F_TT000.mset slot 252 loop start" },
	leapOnFrames = { value = 24, unit = "GFR", src = "DATA F_TT000.mset slot 253 (AX71, entry 0010) length" },
	leapOnLoop = { value = 12, unit = "GFR", src = "DATA F_TT000.mset slot 253 loop start" },
	climbFrames = { value = 30, unit = "GFR", src = "DATA P_EX100.mset slot 34 (A101) length" },
	qrunFrames = { value = 60, unit = "GFR", src = "DATA P_EX100.mset slot 814 (A150) length, loops whole" },
	qrunEndFrames = { value = 36, unit = "GFR", src = "DATA P_EX100.mset slot 818 (A151) length" },
	qrunHoldEnd = { value = 28, unit = "GFR", src = "DATA P_EX100.mset slot 818 range 3 NO_GRAVITY 0..28 (slot 814: all of it)" },
	qrunFromRoll = { value = 10, unit = "GFR", src = "DATA P_EX100.mset slot 838 frame trigger 34 @10 (EXE case 0x22 via PHYS_REF 6.3)" },
	-- wisdom task 4: Wisdom's bullets (core/shots.lua): the script of KH2's object `wisd`, read 2026-12-15 (its offsets)
	shotSpeed0 = { value = 20, unit = "cm/GFR", src = "DATA P_EX100_MAGF.mdlx `wisd` script 049e" },
	shotAccel = { value = 2, unit = "cm/GFR^2", src = "DATA P_EX100_MAGF.mdlx `wisd` script 05ce" },
	shotSpeedMax = { value = 80, unit = "cm/GFR", src = "DATA P_EX100_MAGF.mdlx `wisd` script 05da" },
	shotTurn = { value = 0.031416, unit = "rad/GFR", src = "DATA P_EX100_MAGF.mdlx `wisd` script 04a8 (1.8 deg)" },
	shotNear = { value = 100, unit = "cm", src = "DATA P_EX100_MAGF.mdlx `wisd` script 0570: no more homing once nearer than this" },
	shotLife = { value = 24, unit = "GFR", src = "DATA P_EX100_MAGF.mdlx `wisd` script 04ea" },
	shotFade = { value = 8, unit = "GFR", src = "DATA P_EX100_MAGF.mdlx `wisd` script 068c: the effect fades, its attack stays on" },
	shotRadius = { value = 50, unit = "cm", src = "DATA P_EX100_MAGF.mdlx `wisd` script 048e" },
	shotMaxLive = { value = 256, unit = "count", src = "GUESS: ours, a safety cap on the server's live bullets (KH2 has none)" },
	-- his Magic stat, for an attack row with CriticalAdjust 1 (core/damage.lua sora_mag; the same rows as magic1 work)
	soraMag = { value = 6, unit = "stat", src = "DATA 00battle lvup char 1 row 0" },
	keyMag = { value = 1, unit = "stat", src = "DATA 03system item stat 80 (Kingdom Key)" },
	-- final task 4: Glide (growth 3; core/glide.lua) per level 1..4 (row 5 = KH2's forced level, reached by none)
	glideSpeed = { value = { 16, 20, 24, 32, 64 }, unit = "cm/GFR", src = "DATA 03system pref fmab rows 0..4 GlideSpeed" },
	glideAccel = { value = { 0.91, 0.93, 0.95, 0.97, 0.98 }, unit = "ratio/step", src = "DATA 03system pref fmab rows 0..4 GlideAcceleration" },
	glideFallRatio = { value = { 0.015, 0.015, 0.015, 0.01, 0 }, unit = "1/GFR", src = "DATA 03system pref fmab rows 0..4 GlideFallRatio" },
	glideFallHeight = { value = { 0, 30, 30, 30, 30 }, unit = "cm", src = "DATA 03system pref fmab rows 0..4 GlideFallHeight" },
	glideFallMax = { value = { 3, 2.5, 2, 1, 0 }, unit = "cm/GFR", src = "DATA 03system pref fmab rows 0..4 GlideFallMax" },
	glideStartHeight = { value = { 60, 60, 60, 60, 20 }, unit = "cm", src = "DATA 03system pref fmab rows 0..4 GlideStartHeight" },
	glideEndHeight = { value = 10, unit = "cm", src = "DATA 03system pref fmab rows 0..4 GlideEndHeight (all the same)" },
	glideTurn = { value = 0.05235988, unit = "rad/GFR", src = "DATA 03system pref fmab rows 0..4 GlideTurnSpeed (all the same); EXE" },
	glideHoverBrake = { value = 0.9, unit = "ratio/step", src = "EXE via Kairi sora.c:366" },
	glideBankCos = { value = 0.98, unit = "cos", src = "EXE via Kairi C-movement audit" },
	glideBlend = { value = 16, unit = "GFR", src = "EXE via Kairi (motions 205..208 blend 16)" },
	glideFrames = { value = 60, unit = "GFR", src = "DATA P_EX100.mset slots 822 / 826 / 830 length, loops whole (P_EX100_ULTF.mset 820 / 824 / 828 the same)" },
	glideHoverFrames = { value = 100, unit = "GFR", src = "DATA P_EX100.mset slot 834 length, loops whole (P_EX100_ULTF.mset 832 the same)" },
	glideProbe = { value = 80000, unit = "cm", src = "GUESS (ours): how far down the floor is looked for (a whole GMod map); none = height 0, as KH2" },
	-- drive task 6: the drive-in (A120, base slot 210) swaps the body at this GFR, then the form's entry (slot 215) plays
	driveSwap = { value = 40, unit = "GFR", src = "GUESS: A120 return 40 (Kairi sora_form.h:8)" },
	-- drive task 6: the drive motions' lengths / loops for core/animpick.lua (base rows; a form's own rows come from
	-- gen/forms.lua through AnimPick.set_form). Measured with builder skrm_slots on build\kh2-drive 2026-12-14.
	animHJumpLen = { value = 64, unit = "GFR", src = "DATA P_EX100.mset slot 806 length (drive task 1 pin)" },
	animHJumpLoop = { value = 34, unit = "GFR", src = "DATA P_EX100.mset slot 806 SKRM loop (sora_motion.bin, measured 2026-12-14)" },
	animDriveInLen = { value = 160, unit = "GFR", src = "DATA P_EX100.mset slot 210 A120 length (drive task 1 pin)" },
	animDriveInLoop = { value = 40, unit = "GFR", src = "DATA P_EX100.mset slot 210 SKRM loop (sora_motion.bin, measured 2026-12-14)" },
	animEntryLen = { value = 6, unit = "GFR", src = "DATA P_EX100_BTLF.mset slot 215 A121 length (drive task 1 pin; base has no 215, R17)" },
	-- drive task 8: Drive orbs (core/orbs.lua, entities/kh2sora_driveorb.lua). Points per orb (KH2 prize).
	orbSmall = { value = 1, unit = "points", src = "EXE, table EXE row 7" },
	orbBig = { value = 3, unit = "points", src = "EXE, table EXE row 8" },
	orbRadius = { value = { 14.4, 27.2 }, unit = "cm, small / big: how far its middle is over the floor", src = "EXE rows 7 / 8" },
	-- pickup reach: horizontal radius / vertical half height around Sora's feet
	orbReach = { value = 120, unit = "cm", src = "EXE (via Kairi sora_abil_use2.h:10-12)" },
	-- master task 7: Draw (item 405): + this much horizontal reach per copy (Master Form carries two)
	drawReach = { value = 125, unit = "cm", src = "EXE via Kairi (research 2026-12-14-master R10 item 8)" },
	orbReachH = { value = 30, unit = "cm", src = "EXE (via Kairi sora_abil_use2.h:10-12)" },
	-- how it flies (our notes). KH2 keeps its speeds in cm per 1/30 s, also at 60 pictures a second
	orbLife = { value = 900, unit = "GFR", src = "EXE: +0x3C = 900" },
	orbFade = { value = 12, unit = "GFR", src = "EXE: the last 12 it fades (no blinking) and cannot be taken" },
	orbMax = { value = 256, unit = "count", src = "EXE: a list of 0x100; full = no new ones (EXE)" },
	orbThrowSide = { value = 20, unit = "cm per 1/30 s", src = "EXE: rand x 40 - 20 along x and along z" },
	orbThrowUp = { value = { 20, 40 }, unit = "cm per 1/30 s", src = "EXE: rand x 20 - 40, y down" },
	orbGravity = { value = 1.5, unit = "cm per 1/30 s, each GFR", src = "EXE (3.0 a step at 30 pictures a second)" },
	orbFallMax = { value = 50, unit = "cm per 1/30 s", src = "EXE" },
	orbDrag = { value = 0.97153, unit = "x a GFR, along the floor", src = "EXE: EXE(0.95)" },
	orbBounce = { value = 0.8, unit = "x the speed it lands with", src = "EXE = -0.8" },
	orbRest = { value = 5, unit = "cm per 1/30 s", src = "EXE: landing no faster than this it stays" },
	orbLandSounds = { value = 2, unit = "landings heard", src = "EXE: +0x40 < 2" },
	orbLook = { value = 30, unit = "GFR", src = "EXE: +0x41 = 0x1E, at rest it asks for its floor that often" },
	orbAhead = { value = 6, unit = "GFR", src = "GUESS: ours, no KH2 number: one trace asks for so many steps at once (the way bends 4 cm at most from its line)" },
	orbLag = { value = 0.1, unit = "s", src = "GUESS: ours, no KH2 number: a client shows it that far behind, as GMod shows every moving thing (cl_interp 0.1): so its next turn is known in time; at least 2.5 ticks (cl_orbs.lua)" },
	-- .. and into the Sora who took it: its way to him turns while it gets shorter
	orbFly = { value = 40, unit = "GFR", src = "EXE +0x3C = 40, EXE" },
	orbFlyArc = { value = 30, unit = "cm of a circle round him a GFR", src = "EXE" },
	orbFlyTurn = { value = 0.5934119, unit = "rad a GFR at most", src = "EXE (34 deg)" },
	orbUp = { value = 85, unit = "cm", src = "EXE: his first collision row of type 1; DATA P_EX100.mdlx and the forms: root, 85 up" },
	orbUpAnti = { value = 65, unit = "cm", src = "DATA P_EX100_HTLF.mdlx collision row type 1 (Anti Form)" },
	orbGlow = { value = { 30, 60 }, unit = "GFR", src = "EXE rows 7 / 8 -> EXE: the glow on him after a small / big one" },
	-- the orbs a kill drops, by the victim's GetMaxHealth() (GMod HP): the first row with max_hp <= maxHp. A killed
	-- player = row 1.
	orbTiers = { value = { { maxHp = 99, small = 2, big = 0 }, { maxHp = 499, small = 0, big = 2 }, { maxHp = math.huge, small = 0, big = 4 } },
		unit = "orbs", src = "GUESS: Kairi sora_orbs.h:151 tiers 2 / 6 / 12 points; GMod has no przt id; thresholds on the victim's GetMaxHealth() in GMod HP, GUESS" },
	-- HUD plan H1 task 4 (core/hpgauge.lua): KH2's HP gauge from GMod health. Units = KH2 HUD frame units (core/hudlayout.lua).
	hudHpDeg = { value = 4.5, unit = "deg of ring per KH2 HP", src = "EXE, constant EXE" },
	hudHpRing = { value = 60, unit = "KH2 HP", src = "EXE: the full 270 deg ring; more HP goes into the bar" },
	hudHpPx = { value = 3.0, unit = "HUD units of bar per KH2 HP above hudHpRing", src = "EXE, constant EXE" },
	hudHpCapKh2 = { value = 120, unit = "KH2 HP", src = "GUESS: ours (KH2 has no cap); the gauge stops growing past this" },
	hudLowDiv = { value = 4, unit = "low = KH2 HP <= floor(max / this)", src = "EXE" },
	hudFaceAg = { value = { { normal = 3, low = 0, ko = 2, hurt = 1 } }, unit = "anim group ids of the actor's 'face' SEQD",
		src = "EXE (state 0 -> ag 3, low -> 0, KO -> 2) / EXE (ag 1 once, then the state's); DATA P_EX100.a.us 'face'" },
	hudHpAg = { value = { { back = 122, back_bar = 125, cap = 123, ghost = 126, ghost_bar = 127, frame = 137, frame_low = 132 } }, unit = "anim group ids of es0field 'gaug'",
		src = "DATA es0field 'gaug' (back / back_bar / frame_low = the low HP loops)" },
	-- HUD plan H1 task 5 (core/drivegauge.lua): KH2's Drive plate. The form gauge's GFR per bar = driveTime (stage 1's row).
	hudDriveRad = { value = 0.004014257, unit = "rad per point", src = "EXE (PHH SECTOR_MASK) via Kairi sora_hud.c:72; the game reads the bake's pieces.drive.rad_per_point (one source), this row = the fallback for the offline tests" },
	-- magic task 1 = limit task 6: the MP pool (core/mp.lua), shared by Magic and Limit.
	mpStart = { value = 100, unit = "MP", src = "DATA 00battle plrp Character 1 Id 0 (a new game's max MP)" },
	mpChargeTime = { value = 3000, unit = "GFR", src = "DATA 03system prty MpChargeTime; unit GFR: EXE" },
	-- magic task 5
	magicJump = { value = 40, unit = "cm", src = "DATA 03system pref sstm MagicJump (an air cast's hop, EXE)" },
	-- magic task 6: Thunder without a target: 300 cm ahead, 80 up (the script takes 80 off KH2's downward y); the floor is traced
	-- from thunderProbe above that point, from thunderProbeTarget above a target
	thunderAhead = { value = 300, unit = "cm", src = "DATA magic/THUNDER_n.mag script" },
	thunderUp = { value = 80, unit = "cm", src = "DATA magic/THUNDER_n.mag script" },
	thunderProbe = { value = 330, unit = "cm", src = "DATA magic/THUNDER_n.mag script" },
	thunderProbeTarget = { value = 100, unit = "cm", src = "DATA magic/THUNDER_n.mag script" },
	spellPlayerImmune = { value = 30, unit = "GFR", src = "EXE (a hit player: no hit of another attack group)" },
	-- magic 2 tasks 2 / 3: Magnet and Reflect. Sizes and times of a level: gen/magic.lua magi rows m[16]..m[31]
	magnetSwirl = { value = { 3, 6, 12 }, unit = "cm a GFR, sideways, by level", src = "DATA 00battle atkp 658; EXE" },
	magnetLead = { value = 16, unit = "GFR", src = "DATA magic/MAGNET_n.mag script (from the shot to the sphere's effect)" },
	magnetFrom = { value = { { -1.5, 249.7, 11.4 }, { -3.8, 256.1, 19.9 } }, unit = "cm, { left, up, ahead } of his root: m068 (ground), m070 (air)",
		src = "DATA the Keyblade's tip (element 1's bone word 0x4003) in m068 GFR 34 / m070 GFR 30, as blizzardFrom; the pose without KH2's own motion data (GUESS-light)" },
	magnetFxUp = { value = 1, unit = "cm", src = "DATA magic/MAGNET_n.mag script (elements 3 and 4 over the centre)" },
	magnetPropNear = { value = 160, unit = "u", src = "GUESS: ours; a pulled prop this near to a player is slow (one prop step at full speed is 47 u)" },
	magnetPropSlow = { value = 100, unit = "u/s", src = "GUESS: ours; under GMod's own crush damage speeds" },
	magnetPropSafe = { value = 3, unit = "s", src = "GUESS: ours; so long after the last pull a prop still hurts nobody the caster may not hurt" },
	magnetMaxHull = { value = 80, unit = "u", src = "GUESS: ours (up to about human size; a player is 72 u); KH2 has no size rule" },
	reflectLife = { value = 55, unit = "GFR", src = "DATA magic/REFLECT_n.mag: script + length of elements 0 / 2 (guesses2-ghidra 1)" },
	reflectUp = { value = { 85, 91.9, 85 }, unit = "cm, by level", src = "DATA REFLECT_1..3.mag elements 0 / 4 / 5 / 6 (bone word 0x4000 = his root + the element's own offset, as fireUp)" },
	reflectTier = { value = { 5, 10 }, unit = "blocked hits for burst 2 / 3", src = "DATA 03system pref magi m[26] / m[29] (integers)" },
	reflectBurstAdd = { value = 20, unit = "cm, radius and height of the second burst hit", src = "DATA magic/REFLECT_n.mag script" },
	reflectFlash = { value = 17, unit = "GFR", src = "DATA length of elements 1 / 3 (one flash at a time: the script)" },
	-- magic 2 tasks 5 / 7 (core/mpabil.lua)
	mpRage = { value = 75, unit = "MP for a whole max HP lost, a copy", src = "DATA 03system sstm DamageAspir; EXE" },
	mpHaste = { value = { 0.25, 0.5, 0.75 }, unit = "added to the MP Charge rate, a copy of Haste / Hastera / Hastega",
		src = "DATA 03system sstm MpHaste / MpHastera / MpHastega; EXE" },
	berserkStr = { value = 2, unit = "Str while MP Charge runs", src = "DATA 03system sstm DriveBerserkAttack; EXE" },
	elementUp = { value = 20, unit = "percent a copy", src = "DATA 03system sstm ElementUp; EXE" },
	leafInv = { value = 60, unit = "GFR", src = "DATA magic/CURE_n.mag script (obj_star 60)" },
	-- where a spell's parts sit. Blizzard: the shard starts where element 1 is (DATA BLIZZARD_n.mag: trap_effect_pos), bound to bone word
	-- 0x4003 and frozen at its start = the Keyblade's tip at the cast frame (EXE: W_EX010.mdlx collision row
	-- type 15, bone 2, x -78). { left, up, ahead } of his root: m059 (ground), m060
	-- (finisher), m061 (air)
	blizzardFrom = { value = { { 0.1, 102.9, 116.3 }, { 0.5, 94.5, 131.4 }, { -3.7, 144.4, 166.2 } }, unit = "cm",
		src = "DATA that tip in A360 GFR 16 / A361 GFR 40 / A370 GFR 36, KH2's own pose (2026-12-15); other Keyblades: the Kingdom Key's (GUESS-light)" },
	-- Fire: the attack sits where the ring element is (trap_effect_pos): bone word 0x4000 = his root, plus the element's own offset
	fireTime = { value = { 44, 42 }, unit = "GFR, the script's time, then what KH2 uses at 60 steps a second",
		src = "EXE: script `fire`, word 309, only when it is 44 (EXE) and the step is under 2 (EXE): - 2" },
	fireUp = { value = { 92.88, 86.33, 72 }, unit = "cm", src = "DATA FIRE_1..3.mag element 2 (ground), EXE" },
	fireUpAir = { value = { 116.2, 115.89, 95.74 }, unit = "cm", src = "DATA FIRE_1..3.mag element 5 (in the air)" },
	-- formmagic: the Drive Forms' elements, the same way
	fireUpOuter = { value = { 216.26, 217.2, 218.07 }, unit = "cm", src = "DATA FIRE_1..3.mag element 10 (Final's second ring)" },
	reflectUpForm = { value = { 90, 100, 68.31 }, unit = "cm", src = "DATA REFLECT_1..3.mag elements 12 / 14 / 15 / 16" },
	cureRingUp = { value = 85, unit = "cm", src = "EXE bone word 0x4001 = DATA P_EX100.mdlx collision row type 1: root, 85 up" },
	fireIgniteS = { value = 5, unit = "s", src = "GUESS (ours: GMod props burn)" },
	mpChargeRate = { value = 1.0, unit = "ratio", src = "EXE: base rate, no MP Haste" },
	-- limit task 5: the Limit commands (core/limit.lua) and their projectiles (core/limitshot.lua)
	limitRaves = { value = 5, unit = "presses", src = "DATA P_EX100_KH1F limi script W36 (after the automatic first Rave)" },
	limitRaids = { value = 3, unit = "presses", src = "DATA P_EX100_KH1F limi script W36 (after the automatic first throw)" },
	-- where they start: { left, up, ahead } of his root, KH2's own pose of the trigger's GFR
	raidFrom = { value = { -30, 168.7, -47.5 }, unit = "cm", src = "DATA the held Keyblade (W_EX010 bone 2) in K421 GFR 8, KH2's own pose (P_EX100_KH1F.mset slot 928)" },
	judgmentFrom = { value = { -27.9, 198.9, 9.1 }, unit = "cm", src = "DATA the same in K422 GFR 27 (slot 932)" },
	lshotFrom = { value = { { 4.7, 98.4, 123 }, { 8.2, 105.4, 116.1 } }, unit = "cm", src = "DATA bone word 0x4003 = the tip (W_EX010.mdlx collision row type 15, bone 2, x -78) in K436 / K437 GFR 2 (slots 988 / 992)" },
	raidSpeed = { value = 30, unit = "cm/GFR", src = "DATA P_EX100_KH1F limi script" },
	raidTurn = { value = 0.087266, unit = "rad/GFR", src = "DATA P_EX100_KH1F limi script" },
	raidStraight = { value = 120, unit = "cm", src = "DATA P_EX100_KH1F limi script" },
	raidRadius = { value = 160, unit = "cm", src = "DATA P_EX100_KH1F limi script" },
	raidHeight = { value = 120, unit = "cm over the ground", src = "DATA P_EX100_KH1F limi script" },
	raidProbeUp = { value = 100, unit = "cm over the blade (the floor search's start)", src = "DATA P_EX100_KH1F limi script L4495 / L3496" },
	raidKeep = { value = 0.8, unit = "share of the old way a GFR", src = "DATA P_EX100_KH1F limi script L4555 / L3556" },
	raidBank = { value = 0.03, unit = "share a GFR from upright to the blade's own up", src = "DATA P_EX100_KH1F limi script L4555" },
	raidSpinGfr = { value = 15, unit = "GFR a turn, end over end round the grip, from 45 degrees", src = "DATA W_EX010_KH1F.mset slot 940: bone 2 z -45 .. 675 degrees in 30 GFR" },
	judgmentRadius = { value = 190, unit = "cm", src = "DATA P_EX100_KH1F limi script" },
	judgmentHeight = { value = 150, unit = "cm over the ground", src = "DATA P_EX100_KH1F limi script" },
	judgmentWobble = { value = 30, unit = "cm along the blade's up (30 sin - 15)", src = "DATA P_EX100_KH1F limi script" },
	judgmentWobbleGfr = { value = 20, unit = "GFR", src = "DATA P_EX100_KH1F limi script" },
	lshotSpeed = { value = 16, unit = "cm/GFR", src = "DATA P_EX100_KH1F limi script" },
	lshotTurn = { value = 0.087266, unit = "rad/GFR", src = "DATA P_EX100_KH1F limi script" },
	lshotRadius = { value = 80, unit = "cm", src = "DATA P_EX100_KH1F limi script" },
	lshotRange = { value = 1000, unit = "cm", src = "DATA P_EX100_KH1F limi script" },
	lshotLetGo = { value = 64, unit = "cm", src = "DATA P_EX100_KH1F limi script" },
	lshotBend = { value = { 0.2, 0.8 }, unit = "share of the aim x way normal, new each GFR", src = "DATA P_EX100_KH1F limi script L659 (EXE)" },
	lshotLocked = { value = 3, unit = "shots of a ring for the action target", src = "DATA P_EX100_KH1F limi script L47" },
	lshotPick = { value = 10, unit = "nearest targets one is drawn from", src = "DATA P_EX100_KH1F limi script L426 (EXE)" },
	lshotAir = { value = 100, unit = "cm level and up from his middle (no target)", src = "DATA P_EX100_KH1F limi script L619; EXE" },
	lshotWait = { value = 6, unit = "GFR", src = "DATA P_EX100_KH1F limi script" },
	lshotLife = { value = 150, unit = "GFR", src = "DATA P_EX100_KH1F limi script" },
	lshotLifeRand = { value = 30, unit = "GFR", src = "DATA P_EX100_KH1F limi script" },
	raidAtkp = { value = 1866, unit = "atkp id", src = "DATA 00battle atkp + P_EX100_KH1F limi script" },
	judgmentAtkp = { value = 1867, unit = "atkp id", src = "DATA 00battle atkp + P_EX100_KH1F limi script" },
	lshotAtkp = { value = 1862, unit = "atkp id", src = "DATA 00battle atkp + P_EX100_KH1F limi script" },
	hudDriveFullPts = { value = 200, unit = "points", src = "GUESS-light: Kairi sora_hud.c:1864 (the sweep when the gauge is full)" },
	-- music plan task 3 (core/music.lua): KH2's field / battle music switch. KH2 counts 240 = 1 s; every fade is a straight line
	-- in amplitude (EXE: curve 0)
	musVol = { value = 0.75, unit = "ratio", src = "EXE (0x3000 of 0x4000)" },
	musFieldOut = { value = 2, unit = "s", src = "EXE (0x1E0 / 240; then paused)" },
	musFieldIn = { value = 2, unit = "s", src = "EXE (0x1E0 / 240; goes on from the pause)" },
	musBattleIn = { value = 1, unit = "s", src = "EXE (0xF0 / 240; from the start of the track)" },
	musBattleOut = { value = 3, unit = "s", src = "EXE (0x2D0 / 240; then stopped)" },
	musAreaBattleOut = { value = 1, unit = "s", src = "EXE (0xF0 / 240: the battle track at an area start)" },
	musAreaFieldIn = { value = 20 / 240, unit = "s", src = "EXE (0x14 / 240: a paused field track at an area start)" },
	musLeave = { value = 1, unit = "s", src = "GUESS: no longer Sora fades as a track change does (EXE 0xF0)" },
	musFlip = { value = 0.1, unit = "s", src = "GUESS: ours, KH2 has no network: a battle mode gone for less than this was a correction of GMod's prediction, the battle track goes on" },
	musDeathOut = { value = 4, unit = "s", src = "EXE (0x3C0 / 240, both tracks, at the death itself)" },
	-- HUD plan H2 tasks 10 / 12 (core/cmenu.lua, cl_cmenu.lua): KH2's command menu. Where its pieces sit = the bake's
	-- pieces.cmenu / rcslot (builder/hud/pieces.py, one source); here only what the bake does not carry.
	cmenuIcons = { value = { 37, 41, 39, 44 }, unit = "comw anim groups",
		src = "DATA CmdIcon 0x25 0x29 0x27 0x2C via Kairi sora_hud.c menu_draw ICON[], in row order (Attack Magic Items Drive); Revert keeps Drive's (GUESS)" },
	-- the Drive page's own groups (sel = the open row with its icon, last = the bottom row's cap)
	cmenuForms = { value = { { title = 77, sel = 74, mid = 76, last = 75 } }, unit = "comw anim groups",
		src = "DATA comw: ag 77 is the FORMS title, 74-76 its wide rows (the Drive icon), laid out as Magic's 60 / 57-59; read off the sheet" },
	-- magic task 9: the Magic page and the shortcut page (its rows carry the button: Triangle, Square, Cross, Circle)
	cmenuMagic = { value = { { title = 60, sel = 57, mid = 59, last = 58 } }, unit = "comw anim groups",
		src = "DATA comw via Kairi sora_hud.c menu_draw" },
	cmenuShort = { value = { 65, 67, 69, 68, 66 }, unit = "comw anim groups", src = "DATA comw via Kairi sora_hud.c menu_draw (title, the 4 rows)" },
	-- HUD H4 (the ability screen): groups of the bake's "camp1" sequence the builder's pieces.abil does not name.
	-- row 1: the page (_l = the looping group after the opening one); rows 2-4: the Equip popup of Action, Growth, Support
	campAbil = { value = { { title = 75, title_l = 76, window = 230, window_l = 231, empty = 236, name_on = 123, name_off = 119,
			cost = 251, help = 124, cursor = 25, spark = 27, spark_l = 28, row_step = 26, rows = 9,
			ap_fill = 270, ap_up = 269, ap_down = 271 },
			{ window = 153, window_l = 154, title = 161, row = 157 }, { window = 171, window_l = 172, title = 179, row = 175 },
			{ window = 180, window_l = 181, title = 188, row = 184 } }, unit = "camp anim groups",
		src = "EXE via Kairi sora_camp_abil.h; the AP bar's groups: read here, EXE (PC Epic build)" },
	campRepeat = { value = { 18, 6 }, unit = "60 Hz frames", src = "GUESS: Kairi sora_camp_page.h CP_REPEAT_FIRST / _NEXT" },
	cmenuFont = { value = 21, unit = "HUD units", src = "GUESS: Kairi sora_hud.c P.menu_font (text cell height, set there against a vanilla screenshot)" },
	-- items plan (core/items.lua, core/loco.lua mode item = A110, sv_items.lua)
	itemSlots = { value = 8, unit = "slots", src = "DATA 00battle bons: 3 at the start + 5 from bonuses" },
	itemFrames = { value = 50, unit = "GFR", src = "DATA P_EX100.mset slot 38 A110 length" },
	itemFreeFrom = { value = 36, unit = "GFR", src = "DATA P_EX100.mset slot 38 range 2 from 36 (the stick, jump, roll, attack, the next item)" },
	itemFreeFinal = { value = 50, unit = "GFR", src = "DATA P_EX100_ULTF.mset slot 36 E110: no range 2, so Final is free at its end" },
	itemUse = { value = 18, unit = "GFR", src = "DATA P_EX100.mset slot 38 frame trigger 6: the item is spent" },
	itemDelay = { value = 30, unit = "GFR", src = "EXE (the item task's timer): the heal after itemUse" },
	itemUp = { value = 50, unit = "percent per Item Boost", src = "DATA sstm ItemUp; EXE" },
	itemMpGfr = { value = 12, unit = "GFR of MP Charge per MP", src = "DATA sstm MpToMpDrive; EXE" },
	itemFxHand = { value = 10, unit = "cm along the left palm bone (85), KH2's +x", src = "DATA P_EX100.mdlx collision row type 8; EXE: element 0 starts there" },
	itemFxUp = { value = 105, unit = "cm above the origin", src = "DATA P_EX100.mdlx collision row type 9; EXE bind 0x4009: elements 1..4 hang there" },
	itemFxUpAnti = { value = 70, unit = "cm above the origin", src = "DATA P_EX100_HTLF.mdlx collision row type 9 (Anti Form)" },
	itemFxOther = { value = 0.6667, unit = "of the height of a player / NPC who is no Sora", src = "GUESS: KH2's own actors have a row each" },
	itemSeWait = { value = 6, unit = "GFR", src = "DATA 00effect.bar system 1..4 (the sound 0.1 s after the effect; system 0: at once)" },
	cmenuItems = { value = { { title = 51, sel = 48, mid = 50, last = 49 } }, unit = "comw anim groups",
		src = "DATA comw: ag 51 is the ITEMS title, 48 the open row with the bottle, 49 / 50 its wide rows; read off the sheet" },
	-- limit task 11: the Limit page (cmd 707: SubMenu 12, CmdIcon 7)
	cmenuLimit = { value = { { title = 52, sel = 53, mid = 55, last = 54 } }, unit = "comw anim groups",
		src = "DATA 03system cmd 707, comw ag 52 = the LIMIT title; EXE (Epic build) page table EXE, read by EXE: row 12 = 52 / 53 / 55 / 54" },
	cmenuLimitIcon = { value = 40, unit = "comw anim group", src = "DATA 03system cmd 707 CmdIcon 7; EXE (Epic build) EXE: 7 -> group 40" },
	-- the second page (Trinity plan T5): its rows' pictures by the row's id, the title while the page turns, the Limit list
	cmenuSecondIcons = { value = { { gestures = 38, limits = 40 } }, unit = "comw anim groups",
		src = "EXE: CmdIcon 6 -> 38, 7 -> 40; DATA 03system cmd 73 (Party, whose place Gestures has) CmdIcon 6, cmd 81 CmdIcon 7" },
	cmenuTurn = { value = 19, unit = "comw anim group", src = "EXE (table EXE): the title from page 0 to 6 or back, once; then the usual one" },
	cmenuLimits = { value = { { title = 56, sel = 53, mid = 55, last = 54 } }, unit = "comw anim groups",
		src = "DATA 03system cmd 81 SubMenu 9; EXE, table EXE row 9 = 56 / 53 / 55 / 54; FOOTAGE: its title reads COMBINATION" },
	-- HUD plan H3 task 19 (core/ehud.lua, cl_ehud.lua): KH2's enemy HP bar for the locked target
	ehudBarHp = { value = 200, unit = "health per bar", src = "EXE (KH2 HP); read as GMod health 1 to 1: user 2026-12-15" },
	ehudFull = { value = 200, unit = "HUD units", src = "EXE; DATA es0field 'gaug' ag 42 (sg 69)" },
	ehudPipMax = { value = 16, unit = "pips", src = "EXE" },
	ehudRate = { value = 10, unit = "messages a second per player", src = "GUESS: ours (KH2 has no network)" },
	hudEnemyAg = { value = { { frame = 38, back = 39, cap = 40, ghost = 41, second = 42, fill = 43, pip = 44, pip_off = 45, pip_lost = 46 } },
		unit = "anim group ids of es0field 'gaug'", src = "EXE; DATA es0field 'gaug' ag 38-46" },
	hudMarkAg = { value = { { auto = 5, auto_off = 4, lock = 27, lock_off = 26 } }, unit = "anim group ids of tt0field 'fiel'",
		src = "EXE (by Kairi's audit B); DATA tt0field 'fiel' ag 4, 5, 26, 27: show, then a loop; the _off ones once" },
	-- the form gauge (cl_hud.lua drawDrive, core/drivegauge.lua view fg): plate intro / idle, fill, digits 0-9 from digit0,
	-- the bursts at the orb on entering and on the plate on leaving a form. One look for every form.
	hudFormAg = { value = { { intro = 50, idle = 51, fill = 49, digit0 = 54, enter = 130, leave = 53 } }, unit = "anim group ids of es0field 'gaug'",
		src = "EXE (gauge state 2) / EXE; DATA es0field 'gaug' ag 49-63, 130" },
	-- MP bar plan task 1 (core/mpgauge.lua, cl_hudmp.lua): KH2's MP bar: the normal look, MP Charge's (+ the Drive plate and the sparks)
	hudMpCap = { value = 200, unit = "MP", src = "GUESS (ours, KH2 has no cap; decided by the user 2026-12-15); a longer bar would reach the command menu at 4:3" },
	hudMpAg = { value = { { intro = 116, label = 117, back = 119, fill = 115, cap = 120 }, { intro = 110, label = 111, back = 113, fill = 109, cap = 114,
		plate = 26, sparks = 27 } }, unit = "anim group ids of es0field 'gaug'", src = "EXE; DATA es0field 'gaug'" },
}

return Params
