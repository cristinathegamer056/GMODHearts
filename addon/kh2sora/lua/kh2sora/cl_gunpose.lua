-- Client: GMod's gun pose on Sora's upper body (weapons plan task 7; spec 6.4, 6.8-6.10; look tests in
-- our notes). One hidden helper model (male_07, ValveBiped rig) per drawn Sora with a "gun" kind plays
-- the hold type's HL2MP activity; each frame Sora's chest and arms take the helper's bone rotations.
--   KH2Sora.GunPoseFrame(ply, wep, ht) -> C, ofs | nil   called by cl_weapons.lua (kind gun) once per frame in
--       PrePlayerDraw; poses the body and returns C = (Sora b172)^T x (helper R_Hand in Sora's frame), the weapon's R_Hand
--       rotation in b172's frame, and ofs = its offset in b172's frame that puts the handle in his fist (nil: grip.ofs).
--       nil (no pose, manipulations cleared, cl_weapons keeps its frozen C) while KH2Sora.EngineMoves.
--   KH2Sora.WeaponGesture(ply, event, data)         sh_anim.lua's DoAnimationEvent (every client, every player): a shot
--                                                   starts the recoil kick (GP.kick_size by class / hold type); reload:
--                                                   nothing (G9: a clientside helper has no gesture layer)
--   KH2Sora.GunPoseCalib()                          next local frame: direction solve + log K per chain bone (sh_debug's
--                                                   client command kh2sora_dbg_wp_calib)
--   kh2sora_dbg_wp_handdump (client)                logs the finger bones of both rigs in their hand frames
-- Frame (fix round 1: Sora's bones are set up ONCE, all solving is Lua math on a GP.fk rig of the touched bones and
-- their ancestors, the manipulations are written at the end; a manipulation is bone-local post-multiplied):
--   1. our manipulations reset, bones set up: the plain KH2 frame -> rig (neck H0 kept for the head fix)
--   2. helper: activity WK.acts(ht) by Loco mode (walk / run / else idle, G10), cycle on CurTime, aim_pitch = view pitch
--      (or toward the lock target), aim_yaw 0; helper frame turned into Sora's by yaw(face + twist)
--   3. twist = GP.twist(aim yaw, drawn yaw) split by GP.twist_split (root b000 with its other children turned back,
--      b065 / b066 / b067), all world yaws
--   4. chain: b067 = Spine2, b170 / b171 = right arm, b078 / b079 = left: world = H x GP.REST[bone] (calibrated);
--      hands b172 / b080: H x GP.HAND_K. kh2sora_debug_wp_solve dir = the direction solve (calibration), ident = K I,
--      rest = the calibrated K for the hands too
--   5. right arm (GP.arm_align): hand = GMod's rotation (aim); forearm within RIGHT_BEND_DEG of the hand's line, wrist
--      as near GMod's spot minus the pull (grip.pull, smg1 / ar2, G13) and the recoil kick (back along the aim)
--   6. left hand (WK.two_handed): fist point = pistol / toolgun: the cup under Sora's own right fist (CUP_*), every
--      other gun: GMod's left fist relative to the weapon (smg1 front of the magazine, ar2 behind the energy cell, pump,
--      front grip, front handle); beyond the reach fraction (CUP_FRAC / REACH_FRAC) the gun moves toward the left
--      shoulder (GP.reach_shift, right arm re-solved, REACH_SHIFT_MAX); IK, hand = GMod's rotation, left wrist clamp
--      GP.WRIST_MAX_DEG, IK again; pdist = left palm centre to the weapon mesh (logged); pistol / toolgun cup also
--      cdist (left palm to right fist centre), cwrap (left fingertips past the right fist centre along the left palm
--      normal) and cover (share of right finger bones with a left one in front of them, GP.cover)
--   7. head: neck b137 = yaw(twist) x H0 (level, faces the aim)
--   8. manipulations written; 9. C and the fist offset; draw / holster blend GP.weight (0.2 s): every manipulation
--      scaled about its axis, C and ofs blended from the frozen hold
-- T11 arm follow-ups (decided s6: "Arms forward, elbow down", then "as natural as possible holding the gun"; the
-- before / after switch is kh2sora_debug_wp_arms_old 1, test only):
--   fix round 2: the physgun keeps the old solve; the elbow-pole searches are seeded by the last frame's angles (GP.arm_warm /
--      GP.pole_cands: the right the last angle + one neighbour, the left that every other frame, the left-reach probes
--      keep the frame's pole), full search on a hold / weapon change or an aim jump; kh2sora_debug_wp_arms_full 1 = the
--      full search every frame (test only, the cost comparison)
--   fix round 3: a new pole only on a clear gain (GP.pole_pick) and not within GP.POLE_DWELL of the last switch, the
--      applied angle blended (GP.pole_blend), a Loco mode change or an aim jump = the full candidate list (hysteresis
--      kept), a staggered full candidate list about once a second; the forearm roll split's slope cached per arm; 1 IK pass per warm candidate / reach
--      probe (the first pass's forearm = last frame's), the reach bisection bracketed around last frame's shift, the
--      searches' cost from GP.arm_shape / GP.split_twist; other players near at 30 Hz (GP.LOD). "WPN armprof" = the
--      profile split, "WPN pole" = a target change
--   hand guns (CUP_HT): chest turned to GP.ISO_BLADE off square, left shoulder forward (GMod's revolver hold is bladed
--      45 deg the other way); right fist on GP.iso_goal (aim line from between the shoulders, right elbow GP.ISO_BEND),
--      the hand turned about the handle toward the forearm (GP.hand_about_grip: GMod's own wrist is cocked 30-55 deg,
--      "WPN natdbg helperwristR"), the elbow's bend direction searched for the straightest wrist with no torso / flare
--      / tuck (GP.pole_penalty); the cup is the support palm on the left of the right fist (GP.CUP_*_ISO); the fist
--      comes back along the aim (bisection) until the left elbow bends at least GP.ISO_BEND_L
--   long guns: the gun goes forward until the trigger elbow is within GP.LONG_BEND_MAX, then the same hand turn /
--      elbow search with the fist kept; the support hand slides back along the gun (at most GP.LONG_SLIDE_MAX) before
--      the gun is shifted for the reach
--   both arms (two-handed): the left elbow's bend direction searched about GP.cup_pole; each upper arm rolled onto its
--      own hinge (GP.roll_hinge) and each forearm's roll shared with the wrist (GP.roll_split), against his KH2 idle
--      frame (kept in the chest's axes)
--   log "WPN nat ply= class= ht= act= old= iso= gd= err= pd= pole= lpole= push= slide= grip= rest= lens= R bend= ez=
--      out= wrist= twist= uh= fh= lift= clr= | L ... | apart= fails=N <list>" with the pose line (GP.arm_nat /
--      GP.nat_fails against GP.NAT_LIM), and "WPN natdbg restwristR= restwristL= helperwristR="
-- Distance LOD (GP.lod_interval): the local player every frame, others near at 30 Hz (fix round 3), farther at 20 / 10 Hz, beyond the limit the
-- last pose is kept; blends, kicks and a weapon change always pose. Final review m4: at most GP.POSE_FULL_MAX other
-- Soras (nearest first) are posed every frame; the rest drop to 30 Hz ("WPN cost .. capped/frame="). Fix round 4: a moving Sora (Loco mode not idle)
-- within GP.LOD_MOVING_FULL is posed every frame (a skipped frame left his left hand up to 15 u off the gun while he
-- ran). Test only: kh2sora_debug_wp_lod_off 1 poses every Sora every frame, kh2sora_debug_wp_gripdrift 1 logs "WPN
-- gripdrift" (the drawn left wrist against the gun hand, the gun hand against the chest, posed vs skipped frames).
-- Lifecycle: helper created on demand, removed on kind change, leave, dormant (out of the PVS), death, feature off,
-- engine moves and at file load (registry KH2SoraWpEnts, log "WPN leftovers removed=%d"); kept from gun to gun. On a
-- change to another kind the pose fades out over 0.2 s.
-- Logs (kh2sora_debug_weapons 1): "WPN pose ply=%d ht=%s act=%s twist face eye w rbend gunmove lerr lbend lelbow xshift
-- kick cup" (local player every 2 s, any player every 0.03 s during a kick; rbend = right forearm vs hand line (deg),
-- gunmove = wrist moved from GMod's spot (u), lerr = left wrist to its goal (u), lbend = left wrist bend, lelbow = left
-- elbow (180 = straight), xshift = gun moved for the reach), "WPN fist class=%s err=..." and "WPN fk check class=%s
-- err=%.3fu" (once per class), "WPN cost posed_players= frames= ms/frame= max_ms= poses/frame= skipped/frame=
-- setups/pose=" (every 2 s), "WPN kick ply= class= ht= u=", "WPN reload ply=", "WPN helper create|remove ply=%d
-- why=%s", "WPN calib <bone> = {...}", "WPN acts missing=%d".
KH2Sora = KH2Sora or {}

local M3 = include("kh2sora/core/mat3.lua")
local GP = include("kh2sora/core/gunpose.lua")
local Hold = include("kh2sora/core/hold.lua")
assert(M3 and GP and Hold, "kh2sora: mat3 / gunpose / hold failed to load")
local WK = KH2Sora.WK or include("kh2sora/core/weaponkind.lua")
local SC = include("kh2sora/core/shouldercam.lua")

local HELPER_MODEL = "models/player/group01/male_07.mdl"
-- G12: the frozen hold (cl_weapons.lua's FROZEN_C_ANG), start of the draw blend
local FROZEN_ANG = Angle(-5.7, 80.5, 29.3)
-- { Sora bone, its tip, helper bone, helper tip }; pass = set-up order (a pass only needs its parents' passes done)
local CHAIN = {
	{ "b067", "b136", "ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Neck1", pass = 1 },
	{ "b170", "b171", "ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Forearm", pass = 2 },
	{ "b078", "b079", "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_L_Forearm", pass = 2 },
	{ "b171", "b172", "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_Hand", pass = 3 },
	{ "b079", "b080", "ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand", pass = 3 },
	{ "b172", "b178", "ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_R_Finger2", pass = 4 },
	{ "b080", "b086", "ValveBiped.Bip01_L_Hand", "ValveBiped.Bip01_L_Finger2", pass = 4 },
}
local CHAIN_BY = {}
for _, c in ipairs(CHAIN) do CHAIN_BY[c[1]] = c end

-- Hands (our feedback on task 6: the handle must sit in his fist; the arms must line up with the handle). Each hand's
-- world rotation = the helper's hand x GP.HAND_K (core/gunpose.lua: Sora's finger line / knuckle line put on GMod's,
-- measured with kh2sora_dbg_wp_handdump), not the calibrated K (kh2sora_debug_wp_solve rest = the calibrated K).
-- Fist centre = centroid of the middle + ring finger joints (Sora: finger part b189-b196 right, b097-b104 left, with the
-- grip curl; helper male_07 has Finger0 / 1 / 2 only: Finger2 / 21 / 22, its "other fingers"). The weapon's R_Hand
-- offset in b172's frame puts GMod's fist centre (the point its fingers wrap, helper's R_Hand frame) on Sora's:
-- ofs = fistS - C x fistG ("WPN fist" logs the check once per class).
-- Finger bones: plan Global (measured s6): right thumb b179-b184, index b185-, middle b189-, ring b193-, pinky b197-b200;
-- left thumb b087-b092, index b093-, middle b097-, ring b101-, pinky b105-b108 (children of b178 / b086).
local function gfingers(side)
	local t = {}
	for _, f in ipairs({ "2", "21", "22" }) do
		t[#t + 1] = "ValveBiped.Bip01_" .. side .. "_Finger" .. f
	end
	return t
end
-- across (T11 arm follow-up, re-review m4): GUESS from the same bind-pose look as aloc, the hand bone's z axis taken as
-- its knuckle line (the handle axis in a closed fist); GP.hand_about_grip turns the hand about it
local HAND = {
	R = { hand = "b172", fist = { 189, 196 }, gh = "ValveBiped.Bip01_R_Hand", gfist = gfingers("R"), aloc = { 0, 1, 0 },
		across = { 0, 0, 1 } },
	L = { hand = "b080", fist = { 97, 104 }, gh = "ValveBiped.Bip01_L_Hand", gfist = gfingers("L"), aloc = { 0, 1, 0 },
		across = { 0, 0, 1 } },
}

local cvKickSlow = CreateClientConVar("kh2sora_debug_wp_kick_slow", "1", false, false,
	"test only: the recoil kick runs this many times slower (contact-sheet stills of a 0.13 s kick)", 1, 50)
local cvSolve = CreateClientConVar("kh2sora_debug_wp_solve", "", false, false,
	"gun pose solve: \"\" = rotation copy with GP.REST, dir = direction solve (calibration), ident = copy with K = I")

local cvArmsFull = CreateClientConVar("kh2sora_debug_wp_arms_full", "0", false, false,
	"test only: 1 = the full elbow-pole search every frame (fix round 2's cost comparison; 0 = seeded by the last frame)", 0, 1)
-- fix round 3 (test only): "<pitch amp deg> <yaw deg/s> <period s>" turns the local player's view (SetEyeAngles every
-- frame): the pitch swept +-amp over the period, the yaw turning; anything else ("", "0") = off (the pole stability log with him aiming)
local cvAimSweep = CreateClientConVar("kh2sora_debug_wp_aimsweep", "", false, false,
	"test only (needs kh2sora_debug_tools 1): \"amp yawdps period\" sweeps the local player's aim pitch and turns his yaw; empty = off")
local sweep
hook.Add("Think", "kh2sora_gunpose_aimsweep", function()
	local v = cvAimSweep:GetString()
	local lp = LocalPlayer()
	if v == "" or not IsValid(lp) then sweep = nil return end
	local tools = GetConVar("kh2sora_debug_tools") -- fix round 4 (m-c): test only, gated like the dbg commands
	if not (tools and tools:GetBool()) then sweep = nil return end
	local a, y, per = v:match("^(%S+)%s+(%S+)%s+(%S+)$")
	a, y, per = tonumber(a), tonumber(y), tonumber(per)
	if not (a and y and per and per > 0) then sweep = nil return end
	if not sweep or sweep.v ~= v then sweep = { v = v, t0 = RealTime(), yaw = lp:EyeAngles().y } end
	local t = RealTime() - sweep.t0
	lp:SetEyeAngles(Angle(a * math.sin(2 * math.pi * t / per), sweep.yaw + y * t, 0))
end)
local cvArmsOld = CreateClientConVar("kh2sora_debug_wp_arms_old", "0", false, false,
	"test only: 1 = the arms before the T11 arm follow-ups (no isosceles handgun reach, no elbow pole, no joint rolls)", 0, 1)

local function dbg() return KH2Sora.WeaponDebug and KH2Sora.WeaponDebug() end
-- fix round 4 (re-review 3 I-3), test only
local cvGripDrift = CreateClientConVar("kh2sora_debug_wp_gripdrift", "0", false, false,
	"test only: 1 = log the left hand / gun hand drift on posed and LOD-skipped frames (WPN gripdrift, every 2 s)", 0, 1)
local cvLodOff = CreateClientConVar("kh2sora_debug_wp_lod_off", "0", false, false,
	"test only: 1 = pose every drawn Sora every frame (no distance LOD; the gripdrift baseline)", 0, 1)
-- pre-flip m10, test only (needs kh2sora_debug_tools 1): every pose raises a Lua error (the back-off live check)
local cvPoseErr = CreateClientConVar("kh2sora_debug_wp_poseerr", "0", false, false,
	"test only (needs kh2sora_debug_tools 1): 1 = every gun pose raises a test Lua error (WPN pose error back-off)", 0, 1)

-- ---------- matrix glue ----------
local function rot3(m)
	local R = { {}, {}, {} }
	for j = 1, 3 do
		local x, y, z = m:GetField(1, j), m:GetField(2, j), m:GetField(3, j)
		local l = math.sqrt(x * x + y * y + z * z)
		if l < 1e-9 then l = 1 end
		R[1][j], R[2][j], R[3][j] = x / l, y / l, z / l
	end
	return R
end
local function toMatrix(R)
	local m = Matrix()
	for i = 1, 3 do
		for j = 1, 3 do m:SetField(i, j, R[i][j]) end
	end
	return m
end
local function angR(a)
	local m = Matrix()
	m:SetAngles(a)
	return rot3(m)
end
local function v3(v) return { v.x, v.y, v.z } end
local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function dist(a, b)
	local d = sub(a, b)
	return math.sqrt(d[1] * d[1] + d[2] * d[2] + d[3] * d[3])
end
local FROZEN_C = angR(FROZEN_ANG)

-- ---------- registries (survive a Lua refresh: the previous load's helpers and manipulations are undone) ----------
KH2SoraWpEnts = KH2SoraWpEnts or {}
KH2SoraWpPose = KH2SoraWpPose or {}
local ents_ = KH2SoraWpEnts
local st = KH2SoraWpPose
local boneMoved = KH2Sora.BoneMoved or function() end -- cl_bonemover.lua

local function clearManip(ply, s)
	if IsValid(ply) then
		for id in pairs(s.applied or {}) do ply:ManipulateBoneAngles(id, angle_zero) end
		ply:InvalidateBoneCache()
	end
	s.applied, s.manip = {}, {}
end

do
	local n = 0
	for e in pairs(ents_) do
		if IsValid(e) then
			e:Remove()
			n = n + 1
		end
		ents_[e] = nil
	end
	for ply, s in pairs(st) do
		clearManip(ply, s)
		st[ply] = nil
	end
	KH2Sora.Log("WPN leftovers removed=%d", n)
end

-- ---------- bones per Sora model ----------
local boneCache = {} -- model -> { ids = name -> id, rootKids = { id... } }
local function bones(ply)
	local mdl = ply:GetModel() or ""
	local b = boneCache[mdl]
	if b then return b end
	b = { ids = {}, rootKids = {} }
	for i = 0, ply:GetBoneCount() - 1 do
		local n = ply:GetBoneName(i)
		if n then b.ids[n] = i end
	end
	local root, spine = b.ids.b000, b.ids.b064
	if root then
		for i = 0, ply:GetBoneCount() - 1 do
			if ply:GetBoneParent(i) == root and i ~= spine then b.rootKids[#b.rootKids + 1] = i end
		end
	end
	-- the FK rig (fix round 1): every bone the pose reads or turns, with all its ancestors, parents first
	local want = {}
	for _, n in ipairs({ "b000", "b065", "b066", "b067", "b136", "b137", "b170", "b171", "b172", "b178", "b078", "b079",
		"b080", "b086" }) do
		if b.ids[n] then want[b.ids[n]] = true end
	end
	for _, k in ipairs(b.rootKids) do want[k] = true end
	local depth = {}
	for id in pairs(want) do
		local p = ply:GetBoneParent(id)
		while p and p >= 0 and not want[p] do
			want[p] = true
			p = ply:GetBoneParent(p)
		end
	end
	b.rig, b.par = {}, {}
	for id in pairs(want) do
		local d, p = 0, ply:GetBoneParent(id)
		while p and p >= 0 do d, p = d + 1, ply:GetBoneParent(p) end
		depth[id] = d
		b.rig[#b.rig + 1] = id
		local pp = ply:GetBoneParent(id)
		if pp and pp >= 0 and want[pp] then b.par[id] = pp end
	end
	table.sort(b.rig, function(x, y) return depth[x] < depth[y] or (depth[x] == depth[y] and x < y) end)
	boneCache[mdl] = b
	return b
end

-- ---------- helper ----------
local helperCount = { made = 0, removed = 0 } -- final review I1: totals, logged with each create / remove
local function helperRemove(ply, s, why)
	if IsValid(s.helper) then
		s.helper:Remove()
		helperCount.removed = helperCount.removed + 1
		if dbg() then
			KH2Sora.Log("WPN helper remove ply=%s why=%s made=%d removed=%d", IsValid(ply) and ply:EntIndex() or "?", why,
				helperCount.made, helperCount.removed)
		end
	end
	ents_[s.helper or false] = nil
	s.helper = nil
end

local function helperGet(ply, s)
	if IsValid(s.helper) then return s.helper end
	local h = ClientsideModel(HELPER_MODEL, RENDERGROUP_OTHER)
	if not IsValid(h) then return nil end
	h:SetNoDraw(true)
	h:SetPos(Vector(0, 0, -10000))
	h:SetAngles(angle_zero)
	ents_[h] = true
	s.helper = h
	helperCount.made = helperCount.made + 1
	if dbg() then
		KH2Sora.Log("WPN helper create ply=%d why=%s made=%d removed=%d", ply:EntIndex(), tostring(s.ht), helperCount.made,
			helperCount.removed)
	end
	return h
end

-- ---------- recoil kick (decided, fix round 1: "add a small kick"; G9: no gesture layer on a clientside helper) ----------
-- sh_anim.lua's DoAnimationEvent runs on every client for every player (the server sends a remote player's events), so
-- other players see the kick. Reload: nothing (the hold stays still).
function KH2Sora.WeaponGesture(ply, event, data, src)
	local s = st[ply]
	if not s then return end
	-- a remote shot can come twice (the engine's own event and the server's net forward): one kick
	if s.kick and UnPredictedCurTime() - s.kick.t0 < 0.03 * cvKickSlow:GetFloat() then return end
	if ply == LocalPlayer() and not IsFirstTimePredicted() then return end
	if event == PLAYERANIMEVENT_ATTACK_PRIMARY or event == PLAYERANIMEVENT_ATTACK_SECONDARY then
		local wep = ply:GetActiveWeapon()
		local cls = IsValid(wep) and wep:GetClass() or ""
		local u = GP.kick_size(cls, s.ht)
		if u > 0 then s.kick = { t0 = UnPredictedCurTime(), u = u } end
		if dbg() then
			KH2Sora.Log("WPN kick ply=%d class=%s ht=%s u=%.1f src=%s", ply:EntIndex(), cls, tostring(s.ht), u, tostring(src))
		end
	elseif event == PLAYERANIMEVENT_RELOAD and dbg() then
		KH2Sora.Log("WPN reload ply=%d (hold stays still)", ply:EntIndex())
	end
end

-- ---------- leaving ----------
local outs = {} -- ply -> { manip = id -> R, t0 } (fade-out after a change to another kind)

local function leave(ply, why)
	local s = st[ply]
	if not s then return end
	st[ply] = nil
	helperRemove(ply, s, why)
	if why == "change" and IsValid(ply) and next(s.manip) then
		outs[ply] = { manip = s.manip, applied = s.applied, t0 = CurTime() }
	else
		clearManip(ply, s)
	end
end

-- ---------- per frame ----------
local calibPending = false
function KH2Sora.GunPoseCalib()
	calibPending = true
	KH2Sora.Log("WPN calib armed: next local gun frame (kh2sora_debug_wp_solve dir is used for that frame)")
end

local function setManip(ply, s, id, R)
	s.manip[id], s.applied[id] = R, true
	boneMoved(ply)
	ply:ManipulateBoneAngles(id, toMatrix(R):GetAngles())
end
-- cost meter (review 3): pose time and bone set-ups, logged every 2 s by Think ("WPN cost ...")
local cost = { frames = 0, ms = 0, poses = 0, setups = 0, skipped = 0, capped = 0, fms = 0, maxms = 0, t = 0 }
local prof = {} -- fix round 3: ms per pose section (pose() marks), IK solves
local function setup(ply)
	ply:InvalidateBoneCache()
	ply:SetupBones()
	cost.setups = cost.setups + 1
end
local function worldRot(ply, id)
	local m = ply:GetBoneMatrix(id)
	return m and rot3(m) or nil
end
local function worldPos(ply, id)
	local m = ply:GetBoneMatrix(id)
	return m and v3(m:GetTranslation()) or nil
end
local Actor = include("kh2sora/core/actor.lua")
local aimEase = setmetatable({}, { __mode = "k" }) -- fix round 4: per player { y, p offset (deg), t }
local function aimOf(ply)
	local lock = ply.GetLockTarget and ply:GetLockTarget()
	if IsValid(lock) then
		local a = (Actor.point_drawn(lock) - ply:EyePos()):Angle()
		return a.y, math.NormalizeAngle(a.p)
	end
	-- task 9 fix 1 ("aim at the crosshair"): with the shoulder camera on, toward the crosshair point (the same point
	-- and line the bullets take, sh_weapons.lua KH2Sora.ShoulderAim), for this client and for every drawn Sora
	-- physgun / rpg: the server already turned that player's eye angles onto the point (sh_shoulderaim.lua), so another
	-- player's networked eye angles are the aim itself; the local player's own view angles are the camera's
	local _, dir = nil, nil
	local w = ply:GetActiveWeapon()
	local physRemote = ply ~= LocalPlayer() and IsValid(w) and KH2Sora.ShoulderViewSteered ~= nil and
		KH2Sora.ShoulderViewSteered(w:GetClass())
	if KH2Sora.ShoulderAim and not physRemote then _, dir = KH2Sora.ShoulderAim(ply) end
	-- fix round 4 (T11 re-review 3 I-4): the drawn pose follows the eye line at once and eases the crosshair's offset
	-- from it (SC.ease): the point can flicker between a near body and the wall behind it from frame to frame
	local e = ply:EyeAngles()
	local ey, ep = e.y, math.NormalizeAngle(e.p)
	local oy, op = 0, 0
	if dir then
		local a = dir:Angle()
		oy, op = math.AngleDifference(a.y, ey), math.AngleDifference(math.NormalizeAngle(a.p), ep)
	end
	local now, s = RealTime(), aimEase[ply]
	if not s then
		s = { y = oy, p = op, t = now }
		aimEase[ply] = s
	end
	s.y, s.p, s.t = SC.ease(s.y, oy, now - s.t), SC.ease(s.p, op, now - s.t), now
	return ey + s.y, ep + s.p
end

-- ---------- hands: finger frames and fist centres ----------
local function entPos(e, name)
	local id = e:LookupBone(name)
	local m = id and e:GetBoneMatrix(id)
	return m and v3(m:GetTranslation()) or nil
end
local function entRot(e, name)
	local id = e:LookupBone(name)
	local m = id and e:GetBoneMatrix(id)
	return m and rot3(m) or nil
end
local function local3(Mh, ph, p) return M3.apply(M3.tr(Mh), sub(p, ph)) end

-- Sora's fist centre in his hand bone's axes (finger part, with the grip curl as it is now)
local function soraFist(part, side)
	local H = HAND[side]
	local Mh, ph = entRot(part, H.hand), entPos(part, H.hand)
	if not (Mh and ph) then return nil end
	local c, n = { 0, 0, 0 }, 0
	for i = H.fist[1], H.fist[2] do
		local p = entPos(part, string.format("b%03d", i))
		if p then
			c, n = { c[1] + p[1], c[2] + p[2], c[3] + p[3] }, n + 1
		end
	end
	if n == 0 then return nil end
	return local3(Mh, ph, { c[1] / n, c[2] / n, c[3] / n })
end

-- GMod's fist centre in the helper's hand frame
local function gmodFist(h, side)
	local H = HAND[side]
	local Mh, ph = entRot(h, H.gh), entPos(h, H.gh)
	if not (Mh and ph) then return nil end
	local c, n = { 0, 0, 0 }, 0
	for _, b in ipairs(H.gfist) do
		local p = entPos(h, b)
		if p then
			c, n = { c[1] + p[1], c[2] + p[2], c[3] + p[3] }, n + 1
		end
	end
	if n == 0 then return nil end
	return local3(Mh, ph, { c[1] / n, c[2] / n, c[3] / n })
end

-- GMod's fist centre of one hand in another bone's frame (helper): left fist in the right hand's frame = in the weapon's
local function gmodFistIn(h, side, frameBone)
	local H = HAND[side]
	local Mf, pf = entRot(h, frameBone), entPos(h, frameBone)
	if not (Mf and pf) then return nil end
	local c, n = { 0, 0, 0 }, 0
	for _, b in ipairs(H.gfist) do
		local p = entPos(h, b)
		if p then
			c, n = { c[1] + p[1], c[2] + p[2], c[3] + p[3] }, n + 1
		end
	end
	if n == 0 then return nil end
	return local3(Mf, pf, { c[1] / n, c[2] / n, c[3] / n })
end

local RIGHT_BEND_DEG = 15 -- GUESS (review 2 project decision): the right forearm within 15 deg of the hand's line (the safety clamp
-- GP.WRIST_MAX_DEG stays for the left hand)
local REACH_SHIFT_MAX = 12 -- GUESS: most the gun is moved (u) so the left hand reaches its grip
local REACH_FRAC = 0.95 -- GUESS: the left grip within 95 % of the left arm's length (elbow ~145 deg, not locked)
local CUP_FRAC = 0.92 -- GUESS (decided, fix round 1: "bent elbows"; follow-up: 0.85 pulled the gun 13 u in): cup within 92 %
local CUP_DOWN, CUP_LEFT = 2.0, 0.5 -- GUESS (shots): fallback (no palm data): left fist under / left of the right one
local COVER_R = 1.0 -- GUESS: a left finger bone this close across the aim line covers a right one (u)
local CUP_GAP = 1.6 -- GUESS (shots, round 2 sweep on g2: 1.2-2.0 with GP.CUP_NORMAL / CUP_ALONG varied, best cover 0.75
-- here): left palm centre this far from the right fist centre, against the palm normal (u). KH2's left fist is closed
-- (tips ~0.6 u off the palm), so it lies over the front of the right fingers rather than around them (cwrap < 0)
local CUP_HT = { pistol = true, revolver = true }
local AIM_PITCH_SIGN = 1 -- GUESS (shots: -30 = gun up): GMod's aim_pitch = the eye pitch (+ = down)
local FIST_REFRESH = 0.5 -- s: Sora's fist centres (finger part set-up) are re-read this often (every frame in a blend)
local logAt = {}
local fistLogged, fkLogged = {}, {}
local DEFAULT_FIST = { 0, 3.5, 0 }
local PALM_GAP = 0.6 -- GUESS: palm surface from the hand's centre line toward the curled fingers (u)
local dumpPending = false
-- test: the next local gun frame writes data/kh2sora/lhdump_<class>_<idle|run>.txt: the weapon's triangles and Sora's
-- left hand (palm, wrist, finger bones, goal, GMod's left fist) in the weapon's model space (offline plots)
local DUMP_TIMEOUT = 5 -- GUESS: an armed lhdump that finds no gun frame in this many seconds disarms (s)
local dumpUntil = 0
local function debugTools(cmd) -- round 2: the dumps are gated like kh2sora_dbg_wp_calib (sh_debug.lua)
	local cv = GetConVar("kh2sora_debug_tools")
	if cv and cv:GetBool() then return true end
	KH2Sora.Log("debug: ERROR %s refused: kh2sora_debug_tools is 0", cmd)
	return false
end
concommand.Add("kh2sora_dbg_wp_lhdump", function()
	if not debugTools("kh2sora_dbg_wp_lhdump") then return end
	dumpPending, dumpUntil = true, RealTime() + DUMP_TIMEOUT
	timer.Create("kh2sora_wp_lhdump", DUMP_TIMEOUT, 1, function()
		if dumpPending and RealTime() >= dumpUntil then
			dumpPending = false
			KH2Sora.Log("WPN lhdump: no local gun frame in %ds, disarmed", DUMP_TIMEOUT)
		end
	end)
end)

local function add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function scl3(a, f) return { a[1] * f, a[2] * f, a[3] * f } end
local function len(a) return math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3]) end
local function angDeg(a, b)
	local la, lb = len(a), len(b)
	if la < 1e-9 or lb < 1e-9 then return 0 end
	return math.deg(math.acos(math.max(-1, math.min(1, (a[1] * b[1] + a[2] * b[2] + a[3] * b[3]) / (la * lb)))))
end

local function pose(ply, wep, ht, s)
	if not WK.acts(ht) then return nil end -- final review I1: no GMod activity for this hold type: no helper, no setup
	local B = bones(ply)
	local ids = B.ids
	local solve = cvSolve:GetString()
	local calib = calibPending and ply == LocalPlayer()
	if calib then solve = "dir" end
	local w = GP.weight(CurTime() - s.t0, true)

	-- fix round 3 (re-review 2 I-2): the profile split, logged with WPN cost ("WPN armprof ...")
	local pt = SysTime()
	local function mark(k)
		local t = SysTime()
		prof[k] = (prof[k] or 0) + (t - pt)
		pt = t
	end
	local ik0 = GP.ik_count or 0
	-- 1. plain KH2 frame (the one bone set-up of Sora per pose) -> FK rig: every later step is Lua math on the rig
	for id in pairs(s.applied) do ply:ManipulateBoneAngles(id, angle_zero) end
	s.applied, s.manip = {}, {}
	setup(ply)
	local list = {}
	for _, id in ipairs(B.rig) do
		local m = ply:GetBoneMatrix(id)
		if not m then return nil end
		list[#list + 1] = { id = id, parent = B.par[id], R = rot3(m), p = v3(m:GetTranslation()) }
	end
	local rig = GP.fk_new(list)
	local function Rw(id) return id and GP.fk_R(rig, id) or nil end
	local function Pw(id) return id and GP.fk_p(rig, id) or nil end
	local neck = ids.b137
	local H0 = Rw(neck)
	-- T11 arm follow-up 2: the plain frame's arms (each joint's own hinge and roll) for GP.arm_nat / the rolls
	local function armPts(sh, el, wr)
		if not (sh and el and wr and ids.b067 and ids.b065 and neck) then return nil end
		return { sh = Pw(sh), el = Pw(el), wr = Pw(wr), Ru = Rw(sh), Rf = Rw(el), Rh = Rw(wr), chest = Pw(ids.b067),
			Rc = Rw(ids.b067), spine = Pw(ids.b065), neck = Pw(neck) }
	end
	local rest = { R = armPts(ids.b170, ids.b171, ids.b172), L = armPts(ids.b078, ids.b079, ids.b080) }
	-- the reference is his KH2 IDLE frame (a run frame's own wrist roll / elbow plane made the run's numbers relative to
	-- a twisted arm): kept in the chest's frame from the last idle frame, put back on this frame's chest
	local mode0 = KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(ply:GetMode()) or nil
	if rest.R and rest.L then
		if mode0 == "idle" or not s.restIdle then s.restIdle = { R = GP.arm_to_chest(rest.R), L = GP.arm_to_chest(rest.L) } end
		local cR, cL = rest.R, rest.L
		rest = { R = GP.arm_from_chest(s.restIdle.R, cR.chest, cR.Rc), L = GP.arm_from_chest(s.restIdle.L, cL.chest, cL.Rc) }
		rest.R.lift, rest.L.lift = cR, cL -- the shoulder lift is against THIS frame (his run moves his shoulders itself)
	end
	-- fix round 2 (re-review m2): the physgun keeps the solve from before the T11 arm follow-ups: GMod's hip carry got
	-- worse under the new one (idle 2 -> 3 limit fails, running 2 -> 4: right elbow up and out, wrist 27)
	local armsNew = not cvArmsOld:GetBool() and ht ~= "physgun"

	-- 2. helper
	local h = helperGet(ply, s)
	if cvPoseErr:GetBool() then -- pre-flip m10 test: fail after the helper is made (as a real error inside the pose)
		local tools = GetConVar("kh2sora_debug_tools")
		if tools and tools:GetBool() then error("kh2sora test pose error (kh2sora_debug_wp_poseerr 1)") end
	end
	if not h then return nil end
	local mode = KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(ply:GetMode()) or nil
	local actName = GP.helper_act(WK.acts(ht), mode)
	local act = actName and _G[actName]
	local seq = act and h:SelectWeightedSequence(act) or -1
	if seq < 0 then
		local idle = WK.acts(ht) and _G[WK.acts(ht).idle]
		seq = idle and h:SelectWeightedSequence(idle) or -1
	end
	if seq < 0 then return nil end
	if h:GetSequence() ~= seq then h:ResetSequence(seq) end
	h:SetCycle((CurTime() / math.max(h:SequenceDuration(seq), 0.1)) % 1)
	local moving = mode == "run" or mode == "walk"
	local aimYaw, aimPitch = aimOf(ply)
	h:SetPoseParameter("move_x", moving and 1 or 0)
	h:SetPoseParameter("move_y", 0)
	h:SetPoseParameter("aim_pitch", math.Clamp(aimPitch * AIM_PITCH_SIGN, -89, 89))
	h:SetPoseParameter("aim_yaw", 0)
	h:InvalidateBoneCache()
	h:SetupBones()
	cost.setups = cost.setups + 1

	-- 3. twist (world yaws commute: all from the plain frame)
	local face = ply:GetRenderAngles().y
	local twist = GP.twist(aimYaw, face)
	local sp = GP.twist_split(twist)
	local function yawQ(deg) return M3.yaw(math.rad(deg)) end
	if ids.b000 and sp.root ~= 0 then
		GP.fk_turn(rig, ids.b000, yawQ(sp.root))
		for _, k in ipairs(B.rootKids) do GP.fk_turn(rig, k, yawQ(sp.legs)) end
	end
	for _, n in ipairs({ "b065", "b066", "b067" }) do
		if ids[n] and sp[n] ~= 0 then GP.fk_turn(rig, ids[n], yawQ(sp[n])) end
	end

	-- 4. chain (hands: GP.HAND_K)
	local R = M3.yaw(math.rad(face + twist))
	local now = RealTime()
	if not s.fist or now >= s.fist.t + FIST_REFRESH or w < 1 or (dumpPending and ply == LocalPlayer()) then
		local part = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "fingers")
		s.fist = { t = now }
		if IsValid(part) then
			part:InvalidateBoneCache()
			part:SetupBones()
			cost.setups = cost.setups + 1
			s.fist.R, s.fist.L = soraFist(part, "R"), soraFist(part, "L")
			-- left palm centre (follow-up): halfway to the knuckle mid-point (finger roots b093 / b097 / b101 / b105),
			-- PALM_GAP toward the curled fingers
			local Mh, ph = entRot(part, "b080"), entPos(part, "b080")
			if Mh and ph and s.fist.L then
				local kn, n = { 0, 0, 0 }, 0
				for _, b in ipairs({ "b093", "b097", "b101", "b105" }) do
					local q = entPos(part, b)
					if q then
						local l = local3(Mh, ph, q)
						kn, n = { kn[1] + l[1], kn[2] + l[2], kn[3] + l[3] }, n + 1
					end
				end
				if n > 0 then
					s.fist.palmL, s.fist.palmN = GP.palm_local({ kn[1] / n, kn[2] / n, kn[3] / n }, s.fist.L, PALM_GAP)
				end
				-- round 2: the four left fingertips' mean (last bone of each finger), for the cup's wrap measure
				local tp, tn = { 0, 0, 0 }, 0
				for _, b in ipairs({ "b096", "b100", "b104", "b108" }) do
					local q = entPos(part, b)
					if q then
						local l = local3(Mh, ph, q)
						tp, tn = { tp[1] + l[1], tp[2] + l[2], tp[3] + l[3] }, tn + 1
					end
				end
				if tn > 0 then s.fist.tipL = { tp[1] / tn, tp[2] / tn, tp[3] / tn } end
				-- round 2: both hands' finger bones (left b093-b108 in b080's axes, right b185-b200 in b172's), for the
				-- cup's cover measure
				local MR, pR = entRot(part, "b172"), entPos(part, "b172")
				s.fist.fingL, s.fist.fingR = {}, {}
				for i = 93, 108 do
					local q = entPos(part, string.format("b%03d", i))
					if q then s.fist.fingL[#s.fist.fingL + 1] = local3(Mh, ph, q) end
					local r = MR and pR and entPos(part, string.format("b%03d", i + 92))
					if r then s.fist.fingR[#s.fist.fingR + 1] = local3(MR, pR, r) end
				end
				if dumpPending and ply == LocalPlayer() then
					s.fist.partL = {}
					for i = 80, 108 do
						local nm = string.format("b%03d", i)
						local q = entPos(part, nm)
						if q then s.fist.partL[nm] = local3(Mh, ph, q) end
					end
				end
			end
		end
	end
	local fistS = s.fist
	local fistG = gmodFist(h, "R")
	local Hs = {}
	for _, c in ipairs(CHAIN) do
		local hb = h:LookupBone(c[3])
		local m = hb and h:GetBoneMatrix(hb)
		if m then Hs[c[1]] = M3.mul(R, rot3(m)) end
	end
	local function helperPos(name)
		local hb = h:LookupBone(name)
		local m = hb and h:GetBoneMatrix(hb)
		return m and M3.apply(R, v3(m:GetTranslation())) or nil
	end
	local function Kof(name)
		return (solve ~= "ident" and solve ~= "rest" and GP.HAND_K[name]) or (solve ~= "ident" and GP.REST[name]) or M3.I()
	end
	local function copyBone(name)
		local id, c, H = ids[name], CHAIN_BY[name], Hs[name]
		if not id or not H then return end
		if solve == "dir" then
			local a, b = Pw(id), Pw(ids[c[2]])
			local ha, hb = helperPos(c[3]), helperPos(c[4])
			if a and b and ha and hb then GP.fk_turn(rig, id, M3.from_to(sub(b, a), sub(hb, ha))) end
			return
		end
		GP.fk_set(rig, id, M3.mul(H, Kof(name)))
	end
	for pass = 1, 4 do
		for _, c in ipairs(CHAIN) do
			if c.pass == pass then copyBone(c[1]) end
		end
	end
	if calib then
		calibPending = false
		for _, c in ipairs(CHAIN) do
			local M, H = Rw(ids[c[1]]), Hs[c[1]]
			if M and H then KH2Sora.Log("WPN calib %s", GP.rest_text(c[1], GP.calib(M, H))) end
		end
		KH2Sora.Log("WPN calib done ht=%s act=%s twist=%.1f", tostring(ht), tostring(actName), twist)
	end

	-- follow-up 2 (modified Weaver): the hand-gun cup group turns the chest to GP.ISO_BLADE deg off square, the left
	-- shoulder forward (GMod's revolver hold is bladed ~45 deg the other way, the left shoulder 3.4 u back: the cup was
	-- out of Sora's short left arm's reach and the right elbow folded)
	local chestSq = 0
	if CUP_HT[ht] == true and armsNew and ids.b067 and ids.b170 and ids.b078 and solve ~= "dir" then
		local sl = sub(Pw(ids.b078), Pw(ids.b170))
		chestSq = GP.square_yaw(sl, aimYaw - GP.ISO_BLADE)
		if math.abs(chestSq) > 0.01 then GP.fk_turn(rig, ids.b067, yawQ(chestSq)) end
	end

	mark("pre")
	-- 5. right arm (review 2): the hand keeps GMod's rotation (the gun's aim); the arm is solved so the forearm lies
	-- within RIGHT_BEND_DEG of the hand's line, the wrist as near GMod's spot (minus the smg1 / ar2 pull and the shot
	-- kick, both back along the aim) as that allows
	local grip = WK.grip(wep:GetClass(), ht)
	local rsh, rel, rwr = ids.b170, ids.b171, ids.b172
	local lsh0 = ids.b078
	local HsRH = Hs.b172
	local WR = HsRH and M3.mul(HsRH, Kof("b172"))
	local kick = 0
	if s.kick then
		local dt = (UnPredictedCurTime() - s.kick.t0) / cvKickSlow:GetFloat()
		kick = GP.kick(dt, s.kick.u)
		if dt > GP.KICK_RISE + GP.KICK_DECAY then s.kick = nil end
	end
	local arms = solve ~= "dir" and rsh and rel and rwr and WR and Pw(rwr)
	-- T11 arm follow-ups (wish "Arms forward, elbow down", then "as natural as possible"): the cup group's right fist
	-- goes on the isosceles point (GP.iso_goal: aim line from between the shoulders, right elbow bent GP.ISO_BEND)
	local cupNew = CUP_HT[ht] == true and armsNew
	local gmodWrist = arms and Pw(rwr)
	local isoT, gripTurn, isoP, isoDbg, isoPole, longPush, leftSlide, lpoleA = -1, 0, nil, "-", 0, 0, 0, 0
	local W0 = WR
	-- fix round 2 / 3 (re-reviews I-A, I-1, I-2): the elbow-pole searches start from the last frame. "cold" (first pose,
	-- class / hold / new-old change): the full search, no seed, 3 IK passes; "changed" (the Loco mode or an aim jump >
	-- GP.ARM_WARM_JUMP): the full list and 3 passes, the last target kept unless beaten (hysteresis). Warm: the right tries the last target and one neighbour (side alternating), the left that every other
	-- frame, 1 IK pass per candidate (the first pass's forearm = last frame's, aim-yaw relative), 2 for the applied
	-- solve. About once a second per player (staggered) the full candidate list without going cold. A candidate
	-- replaces the last target only when it is GP.POLE_SWITCH_GAIN better (GP.pole_pick), and the applied angle moves
	-- toward the target at GP.POLE_BLEND_DPS (GP.pole_blend): no pops. Logged on a target change: "WPN pole ply= arm=
	-- from= to= why=cold|changed|full|warm" (the frame's final target, R / L); after a switch the target is kept
	-- GP.POLE_DWELL s without a search.
	local pw = s.armWarm
	local now = RealTime()
	local warmKey = tostring(wep:GetClass()) .. "|" .. tostring(ht) .. "|" .. (armsNew and "n" or "o")
	-- cold: no last choice that applies (first pose, class / hold / new-old change, the test switch): no seed, 3 passes
	local cold = cvArmsFull:GetBool() or not pw or pw.key ~= warmKey
	-- changed: the Loco mode or an aim jump (GP.arm_warm): the full candidate list, 3 passes, the seed kept (hysteresis)
	local changed = not cold and (pw.mode ~= mode or not GP.arm_warm(pw, warmKey, aimYaw, aimPitch))
	local fullNow = cold or changed or now >= (pw.tfull or 0)
	local pdt = pw and pw.t and math.min(now - pw.t, 0.1) or 0
	s.armWarm = { key = warmKey, mode = mode, yaw = aimYaw, pitch = aimPitch, t = now,
		r = not cold and pw.r or nil, l = not cold and pw.l or nil, tR = pw and pw.tR, tL = pw and pw.tL,
		ra = pw and pw.ra, la = pw and pw.la, dp = not cold and pw.dp or nil, x = not cold and pw.x or nil,
		fore = not (cold or changed) and pw.fore or nil, side = pw and pw.side, odd = not (pw and pw.odd or false),
		tfull = (fullNow or not pw) and now + GP.POLE_FULL_EVERY + ((pw and 0) or (ply:EntIndex() * 0.37) % 1)
			or pw.tfull }
	local aw = s.armWarm
	if aw.odd or aw.r == nil then aw.side = -(aw.side or 1) end
	local seedR, seedL = aw.r, aw.l
	-- GP.POLE_DWELL after a switch: the target is kept, no search (not when cold or changed)
	local dwellR = seedR ~= nil and not changed and aw.tR and now - aw.tR < GP.POLE_DWELL
	local dwellL = seedL ~= nil and not changed and aw.tL and now - aw.tL < GP.POLE_DWELL
	prof.cold = (prof.cold or 0) + (cold and 1 or 0)
	prof.chg = (prof.chg or 0) + (changed and 1 or 0)
	prof.full = (prof.full or 0) + (fullNow and 1 or 0)
	prof.dwell = (prof.dwell or 0) + (dwellR and 1 or 0)
	local candP = (cold or changed) and 3 or 1 -- IK passes per candidate / reach probe
	local finP = (cold or changed) and 3 or 2 -- for the applied solve
	local function warmCands(seed)
		if fullNow or seed == nil then return GP.pole_cands(nil) end
		local c = GP.pole_cands(seed)
		if #c < 3 then return c end
		return { seed, seed + aw.side * GP.ISO_POLE_STEP }
	end
	local foreSeed = aw.fore and M3.apply(M3.yaw(math.rad(aimYaw)), aw.fore) or nil
	local function solveIso(P, cands, passes) -- the right fist on P: hand turned about the handle toward the forearm, elbow down
		-- cands: pole angles to try (nil = keep isoPole, applied earlier this frame); passes: IK passes for that solve
		local function run(pole, n)
			for i = 1, n do
				local t = i == 1 and (foreSeed or sub(P, Pw(rsh))) or sub(Pw(rwr), Pw(rel))
				WR, gripTurn = GP.hand_about_grip(W0, HAND.R.aloc, HAND.R.across, t, GP.GRIP_TURN_MAX)
				local goal = sub(P, M3.apply(WR, fistS.R or DEFAULT_FIST))
				GP.fk_ik(rig, rsh, rel, rwr, goal, pole)
				GP.fk_set(rig, rwr, WR)
				isoDbg = string.format("gd=%.1f err=%.2f pd=%.1f", dist(goal, Pw(rsh)), dist(goal, Pw(rwr)), dist(P, Pw(rsh)))
			end
			return angDeg(sub(Pw(rwr), Pw(rel)), M3.apply(WR, HAND.R.aloc))
		end
		-- the elbow's bend direction turned about the shoulder -> fist line within GP.ISO_POLE_SPREAD of down-and-out,
		-- the one with the straightest wrist (the forearm across the handle), GP.ISO_POLE_STEP apart
		local base = GP.arm_pole(aimYaw, 1, GP.ISO_POLE_OUT, 0)
		local ax = sub(P, Pw(rsh))
		local axl = len(ax)
		ax = axl > 1e-6 and { ax[1] / axl, ax[2] / axl, ax[3] / axl } or { 0, 0, 1 }
		if not cands then
			run(M3.apply(M3.axis_angle(ax, math.rad(isoPole)), base), passes or finP)
			return
		end
		-- fix round 3 (cost): during GP.POLE_DWELL, and on odd warm frames (as the left), the last target only
		if dwellR or (not fullNow and seedR ~= nil and aw.odd) then cands = { seedR } end
		local costs = {}
		for k, a in ipairs(cands) do
			local wb = run(M3.apply(M3.axis_angle(ax, math.rad(a)), base), candP) + math.abs(a) * GP.ISO_POLE_COST
			if rest.R then -- not into the torso, not flared, not tucked across (the user's joint checks)
				local m = GP.arm_shape(armPts(rsh, rel, rwr), rest.R, aimYaw, 1)
				wb = wb + GP.pole_penalty(m, GP.NAT_LIM[CUP_HT[ht] == true and "handgun" or "long"].outR)
			end
			costs[k] = wb
		end
		local target = #cands == 1 and cands[1] or GP.pole_pick(cands, costs, seedR)
		aw.r = target
		local applied = GP.pole_blend(pw and pw.ra, target, pdt)
		prof.step = math.max(prof.step or 0, math.abs(applied - (pw and pw.ra or applied)))
		aw.ra, isoPole = applied, applied
		run(M3.apply(M3.axis_angle(ax, math.rad(applied)), base), passes or finP)
		aw.fore = M3.apply(M3.yaw(math.rad(-aimYaw)), sub(Pw(rwr), Pw(rel)))
	end
	if arms then
		local pull = (grip.pull or 0) + kick
		local goal = gmodWrist
		if cupNew and ids.b067 then
			local l1, l2 = dist(Pw(rel), Pw(rsh)), dist(Pw(rwr), Pw(rel))
			local P
			P, isoT = GP.iso_goal(Pw(rsh), Pw(lsh0), aimYaw, aimPitch * AIM_PITCH_SIGN, l1, l2, GP.ISO_BEND, GP.ISO_DROP,
				GP.ISO_INSET, len(fistS.R or DEFAULT_FIST))
			-- follow-up 2: the hand turns about the handle so its line follows the forearm (GP.hand_about_grip), the elbow
			-- bends down (GP.arm_pole); twice: the first wanted forearm is the shoulder -> fist line
			isoP = GP.pull_goal(P, aimYaw, pull)
			local f = GP.aim_dir(aimYaw, aimPitch)
			-- fix round 2 (cost): start from the last frame's along-aim correction (warm), so the passes below mostly stop
			local dp = aw.dp or 0
			if dp ~= 0 then isoP = add(isoP, scl3(f, dp)) end
			solveIso(isoP, warmCands(seedR))
			-- the hand's turn about the handle changes how far the wrist sits behind the fist: twice more along the aim
			-- so the right elbow keeps GP.ISO_BEND (the kick and the left's reach still move it after)
			local dW = GP.reach_of(l1, l2, GP.ISO_BEND)
			local moved = 0
			for _ = 1, 2 do
				local dc = dist(Pw(rwr), Pw(rsh))
				if math.abs(dc - dW) < 0.1 then break end
				isoP = add(isoP, scl3(f, dW - dc))
				dp, moved = dp + (dW - dc), moved + math.abs(dW - dc)
				solveIso(isoP)
			end
			aw.dp = dp
			-- the pole searched again around its choice only when the fist moved (fix round 2: was every frame)
			if moved > 0.5 then solveIso(isoP, warmCands(aw.r)) end
		else
			GP.arm_align(rig, rsh, rel, rwr, GP.pull_goal(goal, aimYaw, pull), WR, HAND.R.aloc, RIGHT_BEND_DEG)
			-- follow-up 2: Sora's short arms folded the trigger arm 125-145 deg under a long gun at GMod's spot: the gun
			-- goes forward along the aim (twice) until the right elbow is within GP.LONG_BEND_MAX
			if armsNew then
				local l1, l2 = dist(Pw(rel), Pw(rsh)), dist(Pw(rwr), Pw(rel))
				local dW = GP.reach_of(l1, l2, GP.LONG_BEND_MAX)
				local f = GP.aim_dir(aimYaw, aimPitch)
				for _ = 1, 2 do
					local dc = dist(Pw(rwr), Pw(rsh))
					if dc >= dW - 0.1 then break end
					longPush = longPush + (dW - dc)
					GP.arm_align(rig, rsh, rel, rwr, add(Pw(rwr), scl3(f, dW - dc)), WR, HAND.R.aloc, RIGHT_BEND_DEG)
				end
				-- the same hand turn about the handle and elbow search as the hand guns, the fist kept where it is: the
				-- trigger elbow down instead of wherever the hand's line put it (rpg: 9 u out)
				solveIso(add(Pw(rwr), M3.apply(WR, fistS.R or DEFAULT_FIST)), warmCands(seedR))
			end
		end
	end

	-- 6. left hand. Fist point: pistol / toolgun = the cup under Sora's own right fist (wish: "bent elbows"); every other
	-- gun = GMod's left fist relative to the weapon (follow-up, measured on the meshes: smg1 front half of the magazine,
	-- ar2 right behind the energy cell, shotgun pump, crossbow / rpg front grip, physgun front handle; the old smg1 / ar2
	-- foregrip cut put the wrist under the receiver, the palm off the gun). When it is beyond the reach
	-- fraction of the left arm the gun (right arm re-solved, aim kept) moves toward the left shoulder, at most
	-- REACH_SHIFT_MAX u; then IK, hand = GMod's rotation, left wrist clamp (GP.WRIST_MAX_DEG), IK again.
	local lerr, lbend, lelbow, xshift, pdist, cdist, cwrap, cover = -1, -1, -1, 0, -1, -1, 0, -1
	local cm = { gfwd = -99, lez = -99, lout = -99, lfp = -99 } -- T11 follow-up: GP.cup_measures (logged)
	local lsh, lel, lwr = ids.b078, ids.b079, ids.b080
	local WL = Hs.b080 and M3.mul(Hs.b080, Kof("b080"))
	local cup = CUP_HT[ht] == true
	-- round 2: cupN is set BEFORE leftGoal (it was declared after it, so leftGoal read a nil global)
	local cupN
	if arms and cup and WL and fistS.palmN then
		local ca, cn = GP.cup_frame(aimYaw, aimPitch, armsNew and GP.CUP_ALONG_ISO or nil, armsNew and GP.CUP_NORMAL_ISO or nil)
		WL = GP.hand_world(GP.hand_frame(ca, cn), GP.hand_frame(HAND.L.aloc, fistS.palmN))
		cupN = cn
	end
	local function weaponPlace()
		local Mh, ph = Rw(rwr), Pw(rwr)
		local C0 = M3.mul(M3.tr(Mh), HsRH)
		local ofs = (fistS.R and fistG) and GP.fist_ofs(fistS.R, C0, fistG) or grip.ofs or { 0, 0, 0 }
		return { R = HsRH, t = Hold.apply({ R = Mh, t = ph }, ofs) }
	end
	local function leftGoal(RL) -- -> wrist goal for the left hand rotation RL
		local fl = M3.apply(RL, fistS.L or DEFAULT_FIST)
		if cup then
			local fr = add(Pw(rwr), M3.apply(Rw(rwr), fistS.R or DEFAULT_FIST))
			if cupN and fistS.palmL then
				-- follow-up: the left PALM against the right fist from the front / below (palm normal cupN), so the
				-- curled left fingers close over the right fingers
				local pg = { fr[1] - cupN[1] * CUP_GAP, fr[2] - cupN[2] * CUP_GAP, fr[3] - cupN[3] * CUP_GAP }
				return sub(pg, M3.apply(RL, fistS.palmL))
			end
			return sub(GP.cup_goal(fr, aimYaw, CUP_DOWN, CUP_LEFT), fl)
		end
		local W = weaponPlace()
		local gq = gmodFistIn(h, "L", HAND.R.gh)
		if gq then
			local q = sub(Hold.apply(W, gq), fl)
			if leftSlide > 0 then q = sub(q, scl3(GP.aim_dir(aimYaw, aimPitch), leftSlide)) end
			return q
		end
	end
	if arms and WK.two_handed(ht) and lsh and lel and lwr and WL then
		mark("right")
		local frac = cup and CUP_FRAC or REACH_FRAC
		local Ll = dist(Pw(lel), Pw(lsh)) + dist(Pw(lwr), Pw(lel))
		if isoP then
			-- follow-up 2: the isosceles fist stays centred and comes back along the aim (bisection) until the left
			-- wrist goal is within the reach that bends the left elbow GP.ISO_BEND_L
			local la, lb = dist(Pw(lel), Pw(lsh)), dist(Pw(lwr), Pw(lel))
			local ia = math.rad(180 - GP.ISO_BEND_L)
			local dT = math.sqrt(la * la + lb * lb - 2 * la * lb * math.cos(ia))
			local f = GP.aim_dir(aimYaw, aimPitch)
			local P0 = isoP
			local function at(sb)
				isoP = sub(P0, { f[1] * sb, f[2] * sb, f[3] * sb })
				solveIso(isoP, nil, candP)
				local g = leftGoal(WL)
				return g and dist(g, Pw(lsh)) or 0
			end
			-- fix round 3 (cost): warm = bracket last frame's shift +-0.5 u first (1-3 probes when it has not moved)
			local lo, hi = 0, 0
			local px = aw.x
			if px == nil then
				if at(0) > dT then
					hi = GP.ISO_BACK_MAX
					if at(hi) > dT then lo = hi end
				end
			else
				lo, hi = math.max(0, px - 0.5), math.min(GP.ISO_BACK_MAX, px + 0.5)
				if lo <= 0 and at(0) <= dT then
					lo, hi = 0, 0
				elseif at(hi) > dT then
					lo, hi = hi, GP.ISO_BACK_MAX
					if lo < hi and at(hi) > dT then lo = hi end
				elseif lo > 0 and at(lo) <= dT then
					lo, hi = 0, lo
				end
			end
			for _ = 1, 8 do
				if hi - lo <= 0.06 then break end
				local mid = (lo + hi) / 2
				if at(mid) > dT then lo = mid else hi = mid end
			end
			isoP = sub(P0, { f[1] * hi, f[2] * hi, f[3] * hi })
			if hi > 0 then solveIso(isoP, warmCands(aw.r)) else solveIso(isoP) end
			xshift, aw.x = hi, hi
		end
		if armsNew and not cup then
			-- follow-up 2: a long gun's support hand slides back along the gun (toward the receiver) until it is within the
			-- reach fraction of Sora's short left arm, at most GP.LONG_SLIDE_MAX u, before the gun is moved toward the
			-- left shoulder (that shift folded the trigger arm 130-145 deg)
			for _ = 1, 40 do
				local g = leftGoal(WL)
				if not g or dist(g, Pw(lsh)) <= frac * Ll or leftSlide >= GP.LONG_SLIDE_MAX then break end
				leftSlide = math.min(leftSlide + 0.5, GP.LONG_SLIDE_MAX)
			end
		end
		for _ = 1, isoP and 0 or 4 do
			local g = leftGoal(WL)
			if not g then break end
			local v = GP.reach_shift(Pw(lsh), g, Ll, frac)
			local vl = len(v)
			if vl < 0.05 or xshift >= REACH_SHIFT_MAX - 1e-6 then break end
			if xshift + vl > REACH_SHIFT_MAX then
				v = { v[1] * (REACH_SHIFT_MAX - xshift) / vl, v[2] * (REACH_SHIFT_MAX - xshift) / vl,
					v[3] * (REACH_SHIFT_MAX - xshift) / vl }
				vl = REACH_SHIFT_MAX - xshift
			end
			xshift = xshift + vl
			if isoP then
				-- follow-up 2: the isosceles fist stays centred: it comes back along the aim, both elbows bend more
				local f = GP.aim_dir(aimYaw, aimPitch)
				isoP = sub(isoP, { f[1] * vl, f[2] * vl, f[3] * vl })
				solveIso(isoP)
			else
				GP.arm_align(rig, rsh, rel, rwr, add(Pw(rwr), v), WR, HAND.R.aloc, RIGHT_BEND_DEG)
			end
		end
		mark("reach")
		local RL = WL
		local g
		-- follow-up 2: the left elbow's bend direction searched about the shoulder -> wrist-goal line within
		-- GP.ISO_POLE_SPREAD of GP.cup_pole (down and in): the least wrist / elbow roll (GP.roll_split's share) and no
		-- torso / flare / tuck / elbow-up penalty (GP.pole_penalty); once per frame
		local lpole
		local function leftPole(gl)
			if not armsNew then return nil end
			if lpole then return lpole end
			local base = GP.cup_pole(aimYaw)
			if not rest.L then lpole = base return lpole end
			local ax = sub(gl, Pw(lsh))
			local axl = len(ax)
			if axl < 1e-6 then lpole = base return lpole end
			ax = scl3(ax, 1 / axl)
			local lim = GP.NAT_LIM[cup and "handgun" or "long"]
			-- fix round 2 / 3: warm = the last target, and every other frame ONE neighbour (side alternating), the full list
			-- when cold / about once a second; the candidate's cost from positions (GP.arm_shape) and the roll the split
			-- would leave (GP.split_twist: no split done per candidate)
			local target = seedL
			if not dwellL and (fullNow or seedL == nil or not aw.odd) then
				local lc = warmCands(seedL)
				local costs = {}
				local nl = GP.hinge_local(rest.L.sh, rest.L.el, rest.L.wr, rest.L.Ru)
				for k, a in ipairs(lc) do
					GP.fk_ik(rig, lsh, lel, lwr, gl, M3.apply(M3.axis_angle(ax, math.rad(a)), base))
					GP.fk_set(rig, lwr, RL)
					GP.roll_hinge(rig, lsh, lel, lwr, nl, RL)
					local tw = GP.split_twist(rig, lsh, lel, lwr, rest.L)
					local m = GP.arm_shape(armPts(lsh, lel, lwr), rest.L, aimYaw, -1)
					costs[k] = math.max(0, math.abs(tw) - GP.LEFT_TWIST_FREE) + GP.pole_penalty(m, lim.outL)
						+ math.abs(a) * GP.ISO_POLE_COST
				end
				target = GP.pole_pick(lc, costs, seedL)
			end
			aw.l = target
			local applied = GP.pole_blend(pw and pw.la, target, pdt)
			prof.step = math.max(prof.step or 0, math.abs(applied - (pw and pw.la or applied)))
			aw.la = applied
			lpole, lpoleA = M3.apply(M3.axis_angle(ax, math.rad(applied)), base), applied
			return lpole
		end
		for _ = 1, (armsNew and not (cold or changed)) and 2 or 3 do -- fix round 3 (cost): 2 passes on warm frames
			g = leftGoal(RL)
			if not g then break end
			GP.fk_ik(rig, lsh, lel, lwr, g, leftPole(g)) -- T11 follow-up: elbow down and in
			GP.fk_set(rig, lwr, RL)
			local Q = GP.clamp(sub(Pw(lwr), Pw(lel)), M3.apply(RL, HAND.L.aloc), GP.WRIST_MAX_DEG)
			if not Q then break end
			RL = M3.mul(Q, RL)
			GP.fk_set(rig, lwr, RL)
			g = leftGoal(RL)
		end
		if g then
			lerr = dist(Pw(lwr), g)
			lbend = angDeg(sub(Pw(lwr), Pw(lel)), M3.apply(RL, HAND.L.aloc))
			lelbow = GP.joint_angle(Pw(lsh), Pw(lel), Pw(lwr))
			if ids.b067 then
				local frW = add(Pw(rwr), M3.apply(Rw(rwr), fistS.R or DEFAULT_FIST))
				cm = GP.cup_measures(Pw(ids.b067), Pw(lsh), Pw(lel), Pw(lwr), frW, aimYaw)
			end
		end
		-- follow-up: left palm centre to the nearest point of the weapon's mesh (u), measured when it is logged
		local d = KH2Sora.WeaponModelData and KH2Sora.WeaponModelData(wep:GetModel() or "")
		local wantLog = dbg() and (ply == LocalPlayer() and RealTime() >= (logAt[ply:EntIndex()] or 0))
		local wantDump = dumpPending and ply == LocalPlayer()
		if (wantLog or wantDump) and d and d.restRH and fistS.palmL then
			local Oinv = Hold.inv(Hold.compose(weaponPlace(), Hold.inv(d.restRH)))
			local function toModel(q) return Hold.apply(Oinv, q) end
			local palmW = add(Pw(lwr), M3.apply(RL, fistS.palmL))
			local tris = KH2Sora.WeaponModelTris and KH2Sora.WeaponModelTris(d.path)
			if tris then pdist = GP.tri_nearest(toModel(palmW), tris) or -1 end
			if cup then
				-- round 2: cdist = left palm centre to the right fist centre; cwrap = the left fingertips' mean past the
				-- right fist centre along the cup normal (> 0: the left fingers close over the far side of the right fist)
				local fr = add(Pw(rwr), M3.apply(Rw(rwr), fistS.R or DEFAULT_FIST))
				cdist = dist(palmW, fr)
				local nW = M3.apply(RL, fistS.palmN)
				if fistS.tipL then
					local tw = sub(add(Pw(lwr), M3.apply(RL, fistS.tipL)), fr)
					cwrap = tw[1] * nW[1] + tw[2] * nW[2] + tw[3] * nW[3]
				end
				cover = GP.cover(fistS.fingR, Pw(rwr), Rw(rwr), fistS.fingL, Pw(lwr), RL, GP.aim_dir(aimYaw, aimPitch),
					COVER_R)
			end
			if wantDump then
				dumpPending = false
				local out = { string.format("# class=%s ht=%s act=%s pdist=%.3f", wep:GetClass(), tostring(ht),
					tostring(actName), pdist) }
				local function put(tag, q)
					local m = toModel(q)
					out[#out + 1] = string.format("%s %.3f %.3f %.3f", tag, m[1], m[2], m[3])
				end
				put("P palm", palmW)
				put("P wrist", Pw(lwr))
				put("P elbow", Pw(lel))
				put("P rwrist", Pw(rwr))
				put("P rfist", add(Pw(rwr), M3.apply(Rw(rwr), fistS.R or DEFAULT_FIST)))
				local gl = leftGoal(RL)
				if gl then put("P goalwrist", gl) end
				local gq = gmodFistIn(h, "L", HAND.R.gh)
				if gq then put("P gmodlfist", Hold.apply(weaponPlace(), gq)) end
				put("P palmdir", add(palmW, M3.apply(RL, fistS.palmN)))
				for nm, l in pairs(fistS.partL or {}) do put("B " .. nm, add(Pw(lwr), M3.apply(RL, l))) end
				for _, t in ipairs(tris or {}) do
					out[#out + 1] = string.format("T %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f", t[1][1], t[1][2], t[1][3],
						t[2][1], t[2][2], t[2][3], t[3][1], t[3][2], t[3][3])
				end
				file.CreateDir("kh2sora")
				local fn = string.format("kh2sora/lhdump_%s_%s.txt", wep:GetClass(), moving and "run" or "idle")
				file.Write(fn, table.concat(out, "\n"))
				KH2Sora.Log("WPN lhdump %s lines=%d", fn, #out)
			end
		end
	end
	-- T11 arm follow-up 2: each upper arm rolled about itself so the elbow bends about its own hinge (GP.roll_hinge),
	-- each forearm GP.FORE_ROLL of the way to its hinge (GP.roll_fore); joints and hands stay where they are
	-- the frame's final targets: switch times (GP.POLE_DWELL) and the log
	for _, k in ipairs({ { "R", "r", "tR" }, { "L", "l", "tL" } }) do
		local was = pw and pw[k[2]]
		if aw[k[2]] ~= nil and was ~= nil and aw[k[2]] ~= was then
			aw[k[3]] = now
			if dbg() then
				KH2Sora.Log("WPN pole ply=%d arm=%s from=%d to=%d why=%s", ply:EntIndex(), k[1], was, aw[k[2]],
					cold and "cold" or (changed and "changed" or (fullNow and "full" or "warm")))
			end
		end
	end
	mark("left")
	local twoH = arms and WK.two_handed(ht) and lsh and lel and lwr
	if arms and armsNew then
		for _, a in ipairs({ { rsh, rel, rwr, rest.R }, twoH and { lsh, lel, lwr, rest.L } or false }) do
			if a and a[4] then
				local Wh = Rw(a[3])
				GP.roll_hinge(rig, a[1], a[2], a[3], GP.hinge_local(a[4].sh, a[4].el, a[4].wr, a[4].Ru), Wh)
				-- fix round 3 (cost): the split's slope measured once per arm and hold, then reused (GP.roll_split)
				s.rollSlope = s.rollSlope or {}
				local sk = (a[1] == rsh and "R" or "L") .. tostring(ht)
				local _, sl = GP.roll_split(rig, a[1], a[2], a[3], a[4], Wh, s.rollSlope[sk])
				s.rollSlope[sk] = sl
			end
		end
	end
	local rbend = arms and angDeg(sub(Pw(rwr), Pw(rel)), M3.apply(WR, HAND.R.aloc)) or -1
	local gunMove = arms and dist(Pw(rwr), gmodWrist) or 0

	mark("rolls")
	-- 7. head
	if neck and H0 then GP.fk_turn(rig, neck, GP.head(H0, twist, Rw(neck))) end

	-- 8. the rig's manipulations onto the model (the draw sets the bones up)
	for _, id in ipairs(GP.fk_touched(rig)) do setManip(ply, s, id, GP.fk_manip(rig, id)) end
	ply:InvalidateBoneCache()
	local cls = wep:GetClass()
	if dbg() and not fkLogged[cls] and w >= 1 then
		-- check of the rig against the engine: the arm bones as set up with these manipulations
		fkLogged[cls] = true
		setup(ply)
		local e, worst = 0, "-"
		for _, id in ipairs({ ids.b000, ids.b067, rsh, rel, rwr, lsh, lel, lwr, neck }) do
			local p, q = worldPos(ply, id), Pw(id)
			if p and q and dist(p, q) > e then e, worst = dist(p, q), ply:GetBoneName(id) end
		end
		KH2Sora.Log("WPN fk check class=%s err=%.3fu worst=%s bones=%d", cls, e, worst, #B.rig)
	end

	-- 9. C and the fist offset, then the blend
	local C, ofs
	local Mh = Rw(rwr)
	if Mh and HsRH then
		C = M3.mul(M3.tr(Mh), HsRH)
		if fistS.R and fistG then ofs = GP.fist_ofs(fistS.R, C, fistG) end
	end
	if ofs and dbg() and not fistLogged[cls] and w >= 1 then
		fistLogged[cls] = true
		-- the check: GMod's fist point through the placed weapon vs Sora's fist (both in b172's axes), ~0 by construction
		local p = M3.apply(C, fistG)
		local e = dist({ p[1] + ofs[1], p[2] + ofs[2], p[3] + ofs[3] }, fistS.R)
		KH2Sora.Log("WPN fist class=%s err=%.3fu ofs=%.2f,%.2f,%.2f fistS=%.2f,%.2f,%.2f fistG=%.2f,%.2f,%.2f", cls, e,
			ofs[1], ofs[2], ofs[3], fistS.R[1], fistS.R[2], fistS.R[3], fistG[1], fistG[2], fistG[3])
	end
	if w < 1 then
		KH2Sora.BoneMoved(ply) -- (no upvalue: this function has as many as LuaJIT allows)
		for id, Rm in pairs(s.manip) do
			ply:ManipulateBoneAngles(id, toMatrix(M3.scale(Rm, w)):GetAngles())
		end
		if C then C = GP.blend_C(FROZEN_C, C, w) end
		if ofs then
			local g = grip.ofs or { 0, 0, 0 }
			ofs = { g[1] + (ofs[1] - g[1]) * w, g[2] + (ofs[2] - g[2]) * w, g[3] + (ofs[3] - g[3]) * w }
		end
	end

	local idx = ply:EntIndex()
	local kicking = kick > 0 or (s.kick ~= nil)
	if dbg() and ((ply == LocalPlayer() and RealTime() >= (logAt[idx] or 0)) or kicking) then
		if not kicking then logAt[idx] = RealTime() + 2 end
		KH2Sora.Log("WPN pose ply=%d ht=%s act=%s twist=%.1f face=%.1f eye=%.1f w=%.2f rbend=%.1f gunmove=%.1f lerr=%.2f pdist=%.2f lbend=%.1f lelbow=%.1f xshift=%.1f kick=%.2f cup=%d cdist=%.2f cwrap=%.2f cover=%.2f gfwd=%.1f lez=%.1f lout=%.1f lfp=%.1f old=%d",
			idx, tostring(ht), tostring(actName), twist, face, ply:EyeAngles().y, w, rbend, gunMove, lerr, pdist, lbend, lelbow,
			xshift, kick, cup and 1 or 0, cdist, cwrap, cover, cm.gfwd, cm.lez, cm.lout, cm.lfp, armsNew and 0 or 1)
		if arms and rest.R then
			local nR, nL = armPts(rsh, rel, rwr), twoH and rest.L and armPts(lsh, lel, lwr) or nil
			local mR = GP.arm_nat(nR, rest.R, aimYaw, 1)
			local mL = nL and GP.arm_nat(nL, rest.L, aimYaw, -1) or nil
			local apart = nL and GP.arms_apart(nL, nR) or nil
			local fails = GP.nat_fails(mR, mL, apart, rbend, mL and lbend or nil, GP.NAT_LIM[cup and "handgun" or "long"])
			local function arm(k, m, wr)
				if not m then return k .. " -" end
				return string.format("%s bend=%.1f ez=%.1f out=%.1f wrist=%.1f twist=%.1f uh=%s fh=%s lift=%.2f clr=%.1f", k,
					m.bend, m.ez, m.out, wr, m.twist, m.uhinge and string.format("%.1f", m.uhinge) or "-",
					m.fhinge and string.format("%.1f", m.fhinge) or "-", m.lift, m.clr)
			end
			local rR = rest.R
			-- the hand's along axis against the forearm: in Sora's own frame (rest) and the helper's forearm against
			-- the hand rotation he is given (W aloc)
			local hf = helperPos("ValveBiped.Bip01_R_Hand") and sub(helperPos("ValveBiped.Bip01_R_Hand"),
				helperPos("ValveBiped.Bip01_R_Forearm"))
			KH2Sora.Log("WPN natdbg restwristR=%.1f restwristL=%.1f helperwristR=%.1f",
				angDeg(sub(rR.wr, rR.el), M3.apply(rR.Rh, HAND.R.aloc)),
				rest.L and angDeg(sub(rest.L.wr, rest.L.el), M3.apply(rest.L.Rh, HAND.L.aloc)) or -1,
				hf and angDeg(hf, M3.apply(WR, HAND.R.aloc)) or -1)
			KH2Sora.Log("WPN nat ply=%d class=%s ht=%s act=%s old=%d iso=%.1f %s pole=%.0f lpole=%.0f push=%.1f slide=%.1f grip=%.1f rest=%.1f lens=%.1f,%.1f %s | %s | apart=%s fails=%d %s",
				idx, wep:GetClass(), tostring(ht), tostring(actName), armsNew and 0 or 1, isoT, isoDbg, isoPole, lpoleA, longPush, leftSlide, gripTurn,
				180 - GP.joint_angle(rR.sh, rR.el, rR.wr), dist(rR.el, rR.sh), dist(rR.wr, rR.el), arm("R", mR, rbend),
				arm("L", mL, lbend), apart and string.format("%.1f", apart) or "-", #fails, table.concat(fails, ","))
		end
	end
	mark("out")
	prof.n, prof.ik = (prof.n or 0) + 1, (prof.ik or 0) + (GP.ik_count or 0) - ik0
	return C, ofs
end

-- final review m4: the other posed Soras ranked by distance from the view, once per frame; re-review m4: only those
-- due for an every-frame pose (GP.full_due: moving and near) take the GP.POSE_FULL_MAX slots, so near idle Soras
-- (30 Hz anyway) do not push a runner down to 30 Hz
local rankCache = { frame = -1, r = {} }
local poseErr = { t = 0 }
local poseFail = setmetatable({}, { __mode = "k" }) -- re-review m10: ply -> { wep, n, untilT } (GP.err_backoff)
local function poseMode(p)
	return KH2Sora.AnimPick and p.GetMode and KH2Sora.AnimPick.mode_name(p:GetMode()) or nil
end
local function remoteRank(ply)
	local f = FrameNumber()
	if rankCache.frame ~= f then
		local eye, lp, d, full = EyePos(), LocalPlayer(), {}, {}
		local lodOff = cvLodOff:GetBool()
		for p in pairs(st) do
			if IsValid(p) and p ~= lp then
				d[p] = eye:Distance(p:GetPos())
				full[p] = GP.full_due(d[p], poseMode(p) ~= "idle", lodOff)
			end
		end
		rankCache.frame, rankCache.r = f, GP.remote_ranks(d, full)
	end
	return rankCache.r[ply]
end

function KH2Sora.GunPoseFrame(ply, wep, ht)
	if not IsValid(ply) or not IsValid(wep) then return nil end
	if not WK.acts(ht) then return nil end -- final review I1: nothing to pose (no state, so no leave every frame)
	if KH2Sora.EngineMoves and KH2Sora.EngineMoves(ply) then
		if st[ply] then leave(ply, "engine") end
		return nil
	end
	-- re-review m10: after a pose error, no pose (no state, no helper) for GP.err_backoff(n); another weapon retries
	local pf = poseFail[ply]
	if pf then
		if pf.wep ~= wep then poseFail[ply] = nil
		elseif RealTime() < pf.untilT then return nil end
	end
	local o = outs[ply]
	if o then
		outs[ply] = nil
		clearManip(ply, o)
	end
	local s = st[ply]
	if not s then
		s = { t0 = CurTime(), applied = {}, manip = {}, ht = ht }
		st[ply] = s
	end
	-- fix round 4 (re-review 3 m-a): another weapon (same hold type too) poses this frame, not up to 1/30 s later
	if s.ht ~= ht or s.wep ~= wep then s.posedAt = nil end
	s.ht, s.wep = ht, wep
	-- distance LOD (review 3): near (and the local player) every frame, far at a lower rate, beyond the limit the last
	-- pose is kept (its manipulations stay on the model); a blend, a kick or a hold-type change always poses
	local now = RealTime()
	if s.posedAt and GP.weight(CurTime() - s.t0, true) >= 1 and not s.kick then
		-- fix round 4 (re-review 3 I-3): a moving Sora near is posed every frame (GP.LOD_MOVING_FULL)
		local iv = GP.lod_interval(EyePos():Distance(ply:GetPos()), ply == LocalPlayer(), poseMode(ply) ~= "idle")
		if cvLodOff:GetBool() then iv = 0 end
		if ply ~= LocalPlayer() and iv == 0 then -- final review m4: a per-frame budget of full remote poses
			local iv2 = GP.budget_interval(iv, remoteRank(ply), GP.POSE_FULL_MAX)
			if iv2 ~= iv then cost.capped = cost.capped + 1 end
			iv = iv2
		end
		if iv == nil or now - s.posedAt < iv then
			cost.skipped = cost.skipped + 1
			return s.C, s.ofs
		end
	end
	local t0 = SysTime()
	local ok, C, ofs = pcall(pose, ply, wep, ht, s)
	local ms = (SysTime() - t0) * 1000
	cost.ms, cost.fms, cost.poses = cost.ms + ms, cost.fms + ms, cost.poses + 1
	if not ok then
		-- re-review m10: back off (the next tries wait GP.err_backoff(n)); same weapon = n + 1
		local n = (pf and pf.wep == wep) and pf.n + 1 or 1
		local wait = GP.err_backoff(n)
		poseFail[ply] = { wep = wep, n = n, untilT = RealTime() + wait }
		-- final review m10: the same error at most once per 10 s
		local msg = tostring(C)
		if poseErr.msg ~= msg or RealTime() > poseErr.t then
			poseErr.msg, poseErr.t = msg, RealTime() + 10
			ErrorNoHalt("kh2sora: WPN pose error: " .. msg .. "\n")
		end
		if dbg() then KH2Sora.Log("WPN pose backoff ply=%d n=%d wait=%.1f", ply:EntIndex(), n, wait) end
		leave(ply, "error")
		return nil
	end
	poseFail[ply] = nil
	s.posedAt, s.C, s.ofs, s.posedFrame = now, C, ofs, FrameNumber()
	return C, ofs
end

-- fix round 4 (re-review 3 I-3, test only): how far the drawn left wrist (b080) is from where the last pose put it
-- against the gun hand (b172's frame: the weapon is rigid on b172), and the gun hand (b172) against the chest (b067),
-- on posed frames (the change since the previous pose) and on skipped frames (the drift the bone-local
-- manipulations take from this frame's animation). Every 2 s per player: "WPN gripdrift ply= dist= mode= posed=n
-- lmean= lmax= gmean= gmax= skipped=n lmean= lmax= gmean= gmax= near_moving_skipped=n" (u; the last = skipped frames
-- while he moved within GP.LOD_MOVING_FULL, 0 by design)
local drift = {}
local function relIn(ply, a, b)
	local ma, mb = ply:GetBoneMatrix(a), ply:GetBoneMatrix(b)
	if not (ma and mb) then return nil end
	return M3.apply(M3.tr(rot3(ma)), sub(v3(mb:GetTranslation()), v3(ma:GetTranslation())))
end
hook.Add("PostPlayerDraw", "kh2sora_gunpose_drift", function(ply)
	if not cvGripDrift:GetBool() then return end
	local s = st[ply]
	if not s or not s.posedFrame then return end
	local r, l, c = ply:LookupBone("b172"), ply:LookupBone("b080"), ply:LookupBone("b067")
	if not (r and l and c) then return end
	local lr, gr = relIn(ply, r, l), relIn(ply, c, r)
	if not (lr and gr) then return end
	local posed = s.posedFrame == FrameNumber()
	local d = drift[ply]
	if not d then
		d = { p = { n = 0, l = 0, lm = 0, g = 0, gm = 0 }, k = { n = 0, l = 0, lm = 0, g = 0, gm = 0 } }
		drift[ply] = d
	end
	if d.ref and d.frame ~= FrameNumber() then
		local b = posed and d.p or d.k
		local el, eg = dist(lr, d.ref.lr), dist(gr, d.ref.gr)
		b.n, b.l, b.g = b.n + 1, b.l + el, b.g + eg
		b.lm, b.gm = math.max(b.lm, el), math.max(b.gm, eg)
		if not posed and EyePos():Distance(ply:GetPos()) <= GP.LOD_MOVING_FULL then
			local mode = KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(ply:GetMode()) or "?"
			if mode ~= "idle" then d.knm = (d.knm or 0) + 1 end -- a near moving Sora skipped: should stay 0
		end
	end
	d.frame = FrameNumber()
	if posed then d.ref = { lr = lr, gr = gr } end
end)
local function driftLog()
	for ply, d in pairs(drift) do
		if IsValid(ply) and (d.p.n + d.k.n) > 0 then
			local mode = KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(ply:GetMode()) or "?"
			local function f(b) return string.format("%d lmean=%.2f lmax=%.2f gmean=%.2f gmax=%.2f", b.n,
				b.n > 0 and b.l / b.n or 0, b.lm, b.n > 0 and b.g / b.n or 0, b.gm) end
			KH2Sora.Log("WPN gripdrift ply=%d dist=%.0f mode=%s posed=%s skipped=%s near_moving_skipped=%d", ply:EntIndex(),
				EyePos():Distance(ply:GetPos()), tostring(mode), f(d.p), f(d.k), d.knm or 0)
			d.knm = 0
			d.p = { n = 0, l = 0, lm = 0, g = 0, gm = 0 }
			d.k = { n = 0, l = 0, lm = 0, g = 0, gm = 0 }
		end
	end
	for ply in pairs(drift) do if not IsValid(ply) or not st[ply] then drift[ply] = nil end end
end

-- fade-outs after a change to another kind (applied in PrePlayerDraw: the bones are set up for the draw after it)
hook.Add("PrePlayerDraw", "kh2sora_gunpose_out", function(ply)
	if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
	local o = outs[ply]
	if not o then return end
	local w = GP.weight(CurTime() - o.t0, false)
	if w <= 0 or not ply:Alive() then
		outs[ply] = nil
		clearManip(ply, o)
		return
	end
	boneMoved(ply)
	for id, Rm in pairs(o.manip) do
		ply:ManipulateBoneAngles(id, toMatrix(M3.scale(Rm, w)):GetAngles())
	end
	ply:InvalidateBoneCache()
end)

hook.Add("Think", "kh2sora_gunpose", function()
	-- cost meter: one Think per client frame
	cost.frames = cost.frames + 1
	cost.maxms = math.max(cost.maxms, cost.fms)
	cost.fms = 0
	if RealTime() >= cost.t then
		if dbg() and cost.frames > 0 and (cost.poses > 0 or cost.skipped > 0) then
			local n = 0
			for _ in pairs(st) do n = n + 1 end
			KH2Sora.Log("WPN cost posed_players=%d frames=%d ms/frame=%.3f max_ms=%.3f poses/frame=%.2f skipped/frame=%.2f setups/pose=%.2f capped/frame=%.2f",
				n, cost.frames, cost.ms / cost.frames, cost.maxms, cost.poses / cost.frames, cost.skipped / cost.frames,
				cost.poses > 0 and cost.setups / cost.poses or 0, cost.capped / cost.frames)
		end
		if dbg() and (prof.n or 0) > 0 then
			local n = prof.n
			local function f(k) return (prof[k] or 0) * 1000 / n end
			KH2Sora.Log("WPN armprof poses=%d pre=%.3f right=%.3f reach=%.3f left=%.3f rolls=%.3f out=%.3f ms/pose ik/pose=%.1f step_max=%.1f cold=%d changed=%d full=%d dwellR=%d",
				n, f("pre"), f("right"), f("reach"), f("left"), f("rolls"), f("out"), (prof.ik or 0) / n, prof.step or 0,
				prof.cold or 0, prof.chg or 0, prof.full or 0, prof.dwell or 0)
		end
		if cvGripDrift:GetBool() then driftLog() end
		prof = {}
		cost.frames, cost.ms, cost.poses, cost.setups, cost.skipped, cost.maxms, cost.capped = 0, 0, 0, 0, 0, 0, 0
		cost.t = RealTime() + 2
	end
	for ply in pairs(st) do
		local why
		if not IsValid(ply) then
			why = "gone"
		else
			why = GP.leave_why({
				feature = KH2Sora.WeaponsOn(), dormant = ply:IsDormant(), active = KH2Sora.AnimActive(ply), alive = ply:Alive(),
				kind = KH2Sora.WeaponKind(ply), engine = KH2Sora.EngineMoves and KH2Sora.EngineMoves(ply),
			})
		end
		if why then leave(ply, why) end
	end
	for ply, o in pairs(outs) do
		if not IsValid(ply) then outs[ply] = nil
		elseif not KH2Sora.WeaponsOn() or not ply:Alive() then
			outs[ply] = nil
			clearManip(ply, o)
		end
	end
end)

hook.Add("EntityRemoved", "kh2sora_gunpose", function(ent)
	if st[ent] then leave(ent, "gone") end
	outs[ent] = nil
end)

-- deferred from weapons task 3: do the ACT names of every hold type resolve in this GMod?
do
	local miss = {}
	for _, ht in ipairs({ "pistol", "revolver", "smg", "ar2", "shotgun", "rpg", "crossbow", "physgun", "camera", "grenade",
		"slam", "duel", "melee", "melee2", "knife", "fist" }) do
		for k, n in pairs(WK.acts(ht) or {}) do
			if _G[n] == nil then miss[#miss + 1] = n end
		end
	end
	table.sort(miss)
	KH2Sora.Log("WPN acts missing=%d %s", #miss, table.concat(miss, " "))
end

-- test: dump the finger-part hand bones and the helper's finger bones in their hand frames (finger frame check)
concommand.Add("kh2sora_dbg_wp_handdump", function()
	if not debugTools("kh2sora_dbg_wp_handdump") then return end
	local ply = LocalPlayer()
	local part = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "fingers")
	local s = st[ply]
	if IsValid(part) then
		part:SetupBones()
		for _, side in ipairs({ { "b172", 172, 200 }, { "b080", 80, 108 } }) do
			local Mh, ph = entRot(part, side[1]), entPos(part, side[1])
			for i = side[2], side[3] do
				local n = string.format("b%03d", i)
				local id = part:LookupBone(n)
				local p = id and entPos(part, n)
				if p and Mh then
					local l = local3(Mh, ph, p)
					KH2Sora.Log("WPN handdump sora %s parent=%s local=%.2f,%.2f,%.2f", n,
						tostring(part:GetBoneName(part:GetBoneParent(id))), l[1], l[2], l[3])
				end
			end
		end
	end
	local h = s and s.helper
	if IsValid(h) then
		for _, side in ipairs({ "R", "L" }) do
			local hn = "ValveBiped.Bip01_" .. side .. "_Hand"
			local Mh, ph = entRot(h, hn), entPos(h, hn)
			for _, f in ipairs({ "0", "01", "02", "1", "11", "12", "2", "21", "22", "3", "31", "32", "4", "41", "42" }) do
				local n = "ValveBiped.Bip01_" .. side .. "_Finger" .. f
				local p = entPos(h, n)
				if p and Mh then
					local l = local3(Mh, ph, p)
					KH2Sora.Log("WPN handdump gmod %s local=%.2f,%.2f,%.2f", n, l[1], l[2], l[3])
				end
			end
		end
	end
end)
