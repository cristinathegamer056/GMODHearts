-- Aimed-gun pose math (weapons task 2), pure: no GMod globals. Under GMod: local GP = include("kh2sora/core/gunpose.lua").
-- Proven visually by a throwaway look test. All numbers are GUESS (look-tuned).
-- Matrices are row-major 3x3 (core/mat3.lua), vectors {x, y, z}, angles in rad unless named *_deg.
--   copy_local(M, H, K)  bone-local post-multiply L = M^T H K: the bone's world rotation M L becomes H K
--   calib(M, H)          K = H^T M: the constant that makes copy_local the identity at the calibration pose
--   ik2(s, e, w, goal[, pole])   two-bone IK (shoulder s, elbow e, wrist w) -> E, T, miss; pole = bend direction (else the elbow's plane)
--   clamp(fore, hand, max_deg)   world rotation that brings hand within max_deg of fore, nil if already within
--   twist(eye_yaw, face_yaw, max_deg)  wrapped difference clamped to the limit (default TWIST_MAX_DEG)
--   twist_split(twist_deg, hip)  { root, legs, b065, b066, b067 } in deg (legs = -root)
--   head(H0, twist_deg, M)       neck rotation keeping the motion's world look, turned by the twist: yaw(twist) H0 M^T
--   weight(age_s, on)            blend 0..1 over BLEND
-- Weapons task 7 (cl_gunpose.lua's frame; a manipulation m is bone-local, post-multiplied: world = P m):
--   set_world(mOld, M, W)        new manipulation giving world rotation W (M = current world, made with mOld)
--   turn_world(mOld, M, Q)       new manipulation turning the bone by the world rotation Q
--   helper_act(acts, mode)       WK.acts entry for a Loco mode: walk / run, else idle (G10: air, roll... = idle)
--   pull_goal(w, aim_yaw_deg, u) right wrist goal u back along the aim yaw (smg1 / ar2 pull, G13)
--   lowest(points, dz)           goal = the world-lowest point minus dz in z, and that point; nil when none
--   fg_axis(near, far, hb, fwd)  unit long axis near -> far and the cut station hb . ax + fwd (foregrip)
--   blend_C(C0, C, w)            hold rotation w of the way from the frozen C0 to C (draw blend)
--   gesture_cycle(t0, now, dur)  gesture cycle 0..1, nil when done
--   gesture_cut(prev, mode)      a jump / roll start cuts a gesture
--   leave_why(f)                 why the pose stops (feature, dormant, inactive, dead, change, engine), nil = keep it
--   rest_text(name, K)           one Lua table line for GP.REST (kh2sora_dbg_wp_calib)
--   hand_frame(along, across)    finger frame (x along the hand, z across the knuckles), nil when degenerate
--   hand_world(Fg, Fs_local)     hand rotation putting Sora's local finger frame on GMod's world one = Fg Fs^T
--   fist_ofs(fistS, C, fistG)    weapon R_Hand offset (hand frame) putting GMod's fist point on Sora's fist centre
--   HAND_K[b172 | b080]          hand rest corrections from the finger bones (replace REST for the hands)
--   joint_angle(a, b, c)         angle at b (deg, 180 = straight)
-- Fix round 1 (the whole arm solve in Lua: one bone set-up per frame instead of ~13-30, review 3):
--   fk_new(list)                 rig from the plain frame: list of { id, parent = id | nil, R, p }, parents first; a
--                                bone's world = P L m, its origin = parent origin + P o (L, o from the plain frame)
--   fk_R / fk_p(rig, id)         world rotation / origin now; fk_manip(rig, id) its manipulation (nil = untouched)
--   fk_turn(rig, id, Q) / fk_set(rig, id, W)   as turn_world / set_world on the rig; fk_touched(rig) -> ids
--   fk_ik(rig, sh, el, wr, goal[, pole]) two-bone IK on the rig -> miss
--   arm_align(rig, sh, el, wr, goal, W, aloc, max_deg) right arm: the forearm within max_deg of the hand's line
--                                (W aloc), the wrist as near goal as that allows, hand world rotation W -> shift, bend
--   reach_shift(S, goal, L, frac) move of a goal toward S so it is within frac L of S (zero when it already is)
--   cup_goal(fist, aim_yaw_deg, down, left)  the left fist's point under / left of the right fist (pistol cup)
--   kick(dt, size), kick_size(class, ht)  recoil: wrist offset back along the aim (u) dt s after a shot
--   lod_interval(dist, is_local, moving) pose update interval (s) by distance; nil = no update (beyond the limit);
--                                fix round 4: a moving Sora (not idle) within LOD_MOVING_FULL is posed every frame
--   budget_interval(iv, rank, cap) final review m4: iv, except that a remote Sora ranked past cap by distance (1 =
--                                nearest) drops from every frame to the near LOD rate (1/30 s); rank nil = local
--   remote_ranks(dists, full) -> {key = rank}  dists = {key = distance}: rank 1 = nearest (ties by key order are
--                                stable); re-review m4: full = optional set {key = true} of the Soras due for an
--                                every-frame pose (full_due), only those are ranked (nil = all)
--   full_due(dist, moving, lod_off) -> bool  a remote Sora's lod_interval is 0 (or the LOD is switched off)
--   err_backoff(n) -> s          re-review m10: after the n-th pose error in a row (same player and weapon) no pose
--                                is tried for this long (no state, so no helper re-made every frame)
-- Follow-up (wish: the smg left hand not on the grip):
--   tri_nearest(p, tris)         distance from p to the nearest point of the triangles, and that point; nil when none
--   cup_frame(aim_yaw_deg, aim_pitch_deg)  pistol cup (wish: "fingers over the right fingers"): unit finger line a
--                                (across to the right, a little up / forward), palm normal n (back and up, against the
--                                right fingers), aim forward f (pitch + = down)
--   palm_local(knuckles, fist, gap)  palm centre in the hand bone's axes (wrist = origin): halfway to the knuckle
--                                mid-point, gap u toward the curled fingers; and that unit direction (the palm's normal)
-- T11 arm follow-ups (wish: "Arms forward, elbow down", "as natural as possible"): cup_pole, cup_measures, arm_pole,
--   iso_goal, reach_of, square_yaw, hand_about_grip, hinge_local, roll_hinge, roll_split (fore_twists), arm_nat,
--   arms_apart, nat_fails (NAT_LIM), pole_penalty, arm_to_chest / arm_from_chest, orthonormal (fk_new / fk_turn /
--   fk_set keep rotations orthonormal: raw bone matrices made repeated IK turns blow up); each documented where it is
--   pole_cands / arm_warm (fix round 2, cost: the elbow-pole search seeded by the last frame's choice)
--   arm_shape / arm_twists / split_twist, pole_pick / pole_blend (fix round 3: cheaper search cost, no pole pops)
-- Twist limit: one constant, Params.gunTwistMax (the facing, task 4, clamps to it; "twist, then turn").
local M3, Params
if include then
	M3 = include("kh2sora/core/mat3.lua")
	Params = include("kh2sora/core/params.lua")
	assert(M3 and Params, "kh2sora: mat3.lua / params.lua failed to load")
else
	M3 = require("kh2sora.core.mat3")
	Params = require("kh2sora.core.params")
end

local GP = {}

GP.TWIST_MAX_DEG = Params.gunTwistMax.value -- GUESS
GP.HIP = 0.2 -- GUESS: share of the twist on the root (legs counter-rotate)
GP.SPINE = { 0.3, 0.3, 0.4 } -- GUESS: split of the rest over b065 / b066 / b067
GP.WRIST_MAX_DEG = 25 -- GUESS
GP.BLEND = 0.2 -- GUESS, s
-- bone name -> 3x3 rest K; nil = identity (W11). GUESS (measured, calib smg idle): weapons task 7, g2, kh2sora_dbg_wp_calib
-- on weapon_smg1 idle (twist 0): K = H^T M of the direction-solved frame (each Sora bone turned by the smallest rotation
-- onto the helper's bone direction, the look test's round 1 solve), so the rotation copy reproduces that frame at the
-- calibration pose and follows GMod's own bone roll elsewhere.
GP.REST = {
	b067 = { { 0.01969, 0.99932, -0.03119 }, { -0.42735, 0.03661, 0.90334 }, { 0.90387, -0.00445, 0.42778 } },
	b170 = { { 0.00001, 1.00000, 0.00001 }, { -0.27483, -0.00000, 0.96149 }, { 0.96149, -0.00001, 0.27483 } },
	b078 = { { 0.00002, 1.00000, -0.00001 }, { -0.17591, 0.00002, 0.98441 }, { 0.98441, -0.00001, 0.17591 } },
	b171 = { { -0.00000, 1.00000, -0.00001 }, { -0.18041, 0.00001, 0.98359 }, { 0.98359, 0.00001, 0.18041 } },
	b079 = { { -0.00002, 1.00000, 0.00002 }, { -0.14947, -0.00002, 0.98877 }, { 0.98877, 0.00002, 0.14948 } },
	b172 = { { 0.16601, 0.97667, 0.13622 }, { -0.86765, 0.07902, 0.49086 }, { 0.46864, -0.19968, 0.86053 } },
	b080 = { { -0.22840, 0.97168, -0.06055 }, { 0.61577, 0.19235, 0.76408 }, { 0.75409, 0.13723, -0.64227 } },
}

function GP.copy_local(M, H, K)
	return M3.mul(M3.mul(M3.tr(M), H), K)
end

function GP.calib(M, H)
	return M3.mul(M3.tr(H), M)
end

local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function len(a) return math.sqrt(dot(a, a)) end
local function scl(a, f) return { a[1] * f, a[2] * f, a[3] * f } end
local function add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end

function GP.ik2(s, e, w, goal, pole)
	local l1, l2 = len(sub(e, s)), len(sub(w, e))
	local v = sub(goal, s)
	local vl = len(v)
	local d = math.max(math.abs(l1 - l2) + 0.05, math.min(vl, l1 + l2 - 0.05)) -- 0.05 u margin: GUESS (the look test's)
	local u = vl > 1e-9 and scl(v, 1 / vl) or { 0, 0, 1 }
	local a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
	local hh = math.sqrt(math.max(l1 * l1 - a * a, 0))
	-- weapons T11 arm follow-up: an optional pole direction picks the bend plane (the elbow points that way); else the
	-- current elbow's plane is kept
	local p = sub(pole or sub(e, s), scl(u, dot(pole or sub(e, s), u)))
	if len(p) < 1e-3 then -- GUESS: elbow (almost) on the shoulder-goal line: bend plane undefined
		-- perpendicular part of straight down (0, 0, -1) = (0, 0, -1) + u * u.z; of +x when u is (almost) vertical
		p = { u[1] * u[3], u[2] * u[3], -1 + u[3] * u[3] }
		if len(p) < 1e-3 then
			p = { 1 - u[1] * u[1], -u[1] * u[2], -u[1] * u[3] }
		end
	end
	p = scl(p, 1 / len(p))
	local E = add(add(s, scl(u, a)), scl(p, hh))
	local T = add(s, scl(u, d))
	return E, T, math.max(0, vl - (l1 + l2))
end

function GP.clamp(fore_dir, hand_dir, max_deg)
	local fl, hl = len(fore_dir), len(hand_dir)
	if fl < 1e-9 or hl < 1e-9 then
		return nil
	end
	local c = math.max(-1, math.min(1, dot(fore_dir, hand_dir) / (fl * hl)))
	local ang = math.deg(math.acos(c))
	if ang <= max_deg then
		return nil
	end
	local ax = { hand_dir[2] * fore_dir[3] - hand_dir[3] * fore_dir[2], hand_dir[3] * fore_dir[1] - hand_dir[1] * fore_dir[3], hand_dir[1] * fore_dir[2] - hand_dir[2] * fore_dir[1] }
	local al = len(ax)
	if al < 1e-9 then -- antiparallel (the angle is > max_deg, so it is not "within"): any perpendicular axis
		ax = { 0, -hand_dir[3], hand_dir[2] }
		if len(ax) < 1e-9 * hl then
			ax = { -hand_dir[2], hand_dir[1], 0 }
		end
		al = len(ax)
	end
	return M3.axis_angle(scl(ax, 1 / al), math.rad(ang - max_deg))
end

function GP.twist(eye_yaw_deg, face_yaw_deg, max_deg)
	max_deg = max_deg or GP.TWIST_MAX_DEG
	local d = (eye_yaw_deg - face_yaw_deg + 180) % 360 - 180
	return math.max(-max_deg, math.min(max_deg, d))
end

function GP.twist_split(twist_deg, hip)
	hip = hip or GP.HIP
	local rest = 1 - hip
	local root = twist_deg * hip
	return {
		root = root,
		legs = -root,
		b065 = twist_deg * rest * GP.SPINE[1],
		b066 = twist_deg * rest * GP.SPINE[2],
		b067 = twist_deg * rest * GP.SPINE[3],
	}
end

function GP.head(H0, twist_deg, M)
	return M3.mul(M3.mul(M3.yaw(math.rad(twist_deg)), H0), M3.tr(M))
end

function GP.weight(age_s, on)
	local w = math.max(0, math.min(1, age_s / GP.BLEND))
	if on == false then
		return 1 - w
	end
	return w
end

function GP.set_world(mOld, M, W)
	return M3.mul(M3.mul(mOld, M3.tr(M)), W)
end

function GP.turn_world(mOld, M, Q)
	return M3.mul(M3.mul(M3.mul(mOld, M3.tr(M)), Q), M)
end

function GP.helper_act(acts, mode)
	if not acts then return nil end
	if mode == "walk" then return acts.walk end
	if mode == "run" then return acts.run end
	return acts.idle
end

function GP.pull_goal(w, aim_yaw_deg, u)
	local a = math.rad(aim_yaw_deg)
	return { w[1] - math.cos(a) * u, w[2] - math.sin(a) * u, w[3] }
end

function GP.lowest(points, dz)
	local best
	for _, p in ipairs(points) do
		if not best or p[3] < best[3] then best = p end
	end
	if not best then return nil end
	return { best[1], best[2], best[3] - dz }, best
end

function GP.fg_axis(near, far, hb, fwd)
	local d = sub(far, near)
	local l = len(d)
	if l < 1e-9 then return nil end
	local ax = scl(d, 1 / l)
	return ax, dot(hb, ax) + fwd
end

function GP.blend_C(C0, C, w)
	if w >= 1 then return C end
	return M3.mul(C0, M3.scale(M3.mul(M3.tr(C0), C), math.max(0, w)))
end

function GP.gesture_cycle(t0, now, dur)
	if not t0 or not dur or dur <= 0 then return nil end
	local c = (now - t0) / dur
	if c < 0 or c >= 1 then return nil end
	return c
end

local CUT = { jump = true, roll = true }
function GP.gesture_cut(prev, mode)
	return CUT[mode] == true and prev ~= mode and prev ~= nil
end

function GP.leave_why(f)
	if not f.feature then return "feature" end
	if f.dormant then return "dormant" end -- left the PVS: EntityRemoved does not fire, the helper must go (review 4)
	if not f.active then return "inactive" end
	if not f.alive then return "dead" end
	if f.kind ~= "gun" then return "change" end
	if f.engine then return "engine" end
	return nil
end

-- hand frame (columns x, y, z): x = along (hand bone -> middle-finger base), z = across (index -> pinky base) made
-- orthogonal to x, y = z x x; nil when degenerate
function GP.hand_frame(along, across)
	local al = len(along)
	if al < 1e-9 then return nil end
	local x = scl(along, 1 / al)
	local z = sub(across, scl(x, dot(across, x)))
	local zl = len(z)
	if zl < 1e-9 * math.max(1, len(across)) then return nil end
	z = scl(z, 1 / zl)
	local y = { z[2] * x[3] - z[3] * x[2], z[3] * x[1] - z[1] * x[3], z[1] * x[2] - z[2] * x[1] }
	return { { x[1], y[1], z[1] }, { x[2], y[2], z[2] }, { x[3], y[3], z[3] } }
end

-- Sora's hand world rotation that puts his local finger frame Fs_local (in his hand bone's axes) on GMod's Fg (world)
function GP.hand_world(Fg, Fs_local)
	return M3.mul(Fg, M3.tr(Fs_local))
end

-- weapon R_Hand offset in Sora's hand frame so that GMod's fist point (fistG, GMod R_Hand frame) lands on Sora's
-- (fistS, his hand frame), with the weapon rotated C in his hand frame
function GP.fist_ofs(fistS, C, fistG)
	return sub(fistS, M3.apply(C, fistG))
end

-- Hand rest corrections from the finger bones (task 7, our feedback "the handle must sit in his fist"): measured with
-- kh2sora_dbg_wp_handdump (g2, smg1 idle), finger knuckles in each hand bone's axes:
--   Sora right b172: knuckles at +y 4.2..4.6 (along = +y), index base z -1.43 .. pinky z +2.09 (across = +z), the
--     fingers curl to +x;  Sora left b080: along +y, index z -1.91 .. pinky +1.41 (across +z), curl to -x
--   GMod right R_Hand: knuckles at +x 3.88 (along +x), index Finger1 z -1.31 .. Finger2 z -0.41 (across +z), curl -y;
--     GMod left L_Hand: along +x, index z +1.31 .. Finger2 +0.41 (across -z), curl -y
-- Both pairs have the same handedness (right: palm = along x across on both; left: mirrored on both), so the hand that
-- matches GMod's knuckles and finger line is world = H x HAND_K, HAND_K = Fg Fs^T (GUESS measured).
GP.HAND_FRAMES = {
	b172 = { sora = { { 0, 1, 0 }, { 0, 0, 1 } }, gmod = { { 1, 0, 0 }, { 0, 0, 1 } } },
	b080 = { sora = { { 0, 1, 0 }, { 0, 0, 1 } }, gmod = { { 1, 0, 0 }, { 0, 0, -1 } } },
}
GP.HAND_K = {}
for b, f in pairs(GP.HAND_FRAMES) do
	GP.HAND_K[b] = GP.hand_world(GP.hand_frame(f.gmod[1], f.gmod[2]), GP.hand_frame(f.sora[1], f.sora[2]))
end

-- angle at a joint (deg, 180 = straight) between the bone into it (a -> b) and the bone out of it (b -> c)
function GP.joint_angle(a, b, c)
	local u, v = sub(a, b), sub(c, b)
	local lu, lv = len(u), len(v)
	if lu < 1e-9 or lv < 1e-9 then return 180 end
	return math.deg(math.acos(math.max(-1, math.min(1, dot(u, v) / (lu * lv)))))
end

function GP.rest_text(name, K)
	local r = {}
	for i = 1, 3 do
		r[i] = string.format("{ %.5f, %.5f, %.5f }", K[i][1], K[i][2], K[i][3])
	end
	return string.format("%s = { %s, %s, %s },", name, r[1], r[2], r[3])
end

-- ---------- FK rig ----------
-- lazy: a change marks the bone and its descendants dirty; a query recomputes only the dirty bones on its own path
local function get(b)
	if not b.dirty then return b end
	local par = b.par and get(b.par) or nil
	local L = b.m and M3.mul(b.L, b.m) or b.L
	if par then
		b.R = M3.mul(par.R, L)
		b.p = add(par.p, M3.apply(par.R, b.o))
	else
		b.R, b.p = L, b.p0
	end
	b.dirty = false
	return b
end

local function mark(b)
	b.dirty = true
	for _, k in ipairs(b.kids) do mark(k) end
end

local function unit(v)
	local l = len(v)
	return l > 1e-9 and scl(v, 1 / l) or nil
end
-- nearest-ish rotation (Gram-Schmidt on the columns): an engine bone matrix can carry a little scale / shear, and the
-- turn / set below use M^T as the inverse (follow-up 2: repeated IK turns on a raw matrix grew the forearm 8 u -> 1e9)
function GP.orthonormal(R)
	local x = unit({ R[1][1], R[2][1], R[3][1] }) or { 1, 0, 0 }
	local y0 = { R[1][2], R[2][2], R[3][2] }
	local y = unit(sub(y0, scl(x, dot(y0, x)))) or { 0, 1, 0 }
	local z = { x[2] * y[3] - x[3] * y[2], x[3] * y[1] - x[1] * y[3], x[1] * y[2] - x[2] * y[1] }
	return { { x[1], y[1], z[1] }, { x[2], y[2], z[2] }, { x[3], y[3], z[3] } }
end

function GP.fk_new(list)
	local rig = { list = {}, by = {} }
	for i, e0 in ipairs(list) do
		local e = { id = e0.id, parent = e0.parent, p = e0.p, R = GP.orthonormal(e0.R) }
		local par = e.parent and rig.by[e.parent] or nil
		local b = { id = e.id, par = par, p0 = e.p, kids = {}, R = e.R, p = e.p, dirty = false }
		if par then
			local Pt = M3.tr(par.R)
			b.L, b.o = M3.mul(Pt, e.R), M3.apply(Pt, sub(e.p, par.p))
			par.kids[#par.kids + 1] = b
		else
			b.L = e.R
		end
		rig.list[i], rig.by[e.id] = b, b
	end
	return rig
end

function GP.fk_R(rig, id)
	local b = rig.by[id]
	return b and get(b).R
end

function GP.fk_p(rig, id)
	local b = rig.by[id]
	return b and get(b).p
end

function GP.fk_manip(rig, id)
	local b = rig.by[id]
	return b and b.m
end

function GP.fk_touched(rig)
	local t = {}
	for _, b in ipairs(rig.list) do
		if b.m then t[#t + 1] = b.id end
	end
	return t
end

function GP.fk_turn(rig, id, Q)
	local b = rig.by[id]
	if not b then return end
	get(b)
	b.m = GP.orthonormal(GP.turn_world(b.m or M3.I(), b.R, Q)) -- follow-up 2: no round-off growth
	mark(b)
end

function GP.fk_set(rig, id, W)
	local b = rig.by[id]
	if not b then return end
	get(b)
	b.m = GP.orthonormal(GP.set_world(b.m or M3.I(), b.R, W))
	mark(b)
end

GP.ik_count = 0 -- fix round 3: IK solves (cl_gunpose's profile)
function GP.fk_ik(rig, sh, el, wr, goal, pole)
	GP.ik_count = GP.ik_count + 1
	local ps, pe, pw = GP.fk_p(rig, sh), GP.fk_p(rig, el), GP.fk_p(rig, wr)
	if not (ps and pe and pw) then return 0 end
	local E, T, miss = GP.ik2(ps, pe, pw, goal, pole)
	GP.fk_turn(rig, sh, M3.from_to(sub(pe, ps), sub(E, ps)))
	pe, pw = GP.fk_p(rig, el), GP.fk_p(rig, wr)
	GP.fk_turn(rig, el, M3.from_to(sub(pw, pe), sub(T, pe)))
	return miss
end

local function angle_deg(a, b)
	local la, lb = len(a), len(b)
	if la < 1e-9 or lb < 1e-9 then return 0 end
	return math.deg(math.acos(math.max(-1, math.min(1, dot(a, b) / (la * lb)))))
end

-- turn unit vector d toward unit vector t by at most max_deg (great circle)
local function toward(d, t, max_deg)
	local a = angle_deg(d, t)
	if a <= max_deg then return t end
	local ax = unit({ d[2] * t[3] - d[3] * t[2], d[3] * t[1] - d[1] * t[3], d[1] * t[2] - d[2] * t[1] })
	if not ax then return d end
	return M3.apply(M3.axis_angle(ax, math.rad(max_deg)), d)
end

function GP.arm_align(rig, sh, el, wr, goal, W, aloc, max_deg)
	local S, pe, pw = GP.fk_p(rig, sh), GP.fk_p(rig, el), GP.fk_p(rig, wr)
	if not (S and pe and pw) then return 0, 0 end
	local Lu, Lf = len(sub(pe, S)), len(sub(pw, pe))
	local d = unit(M3.apply(W, aloc)) or { 1, 0, 0 }
	-- the plain IK's forearm, then the forearm turned from the hand's line toward it by at most max_deg; the elbow on the
	-- shoulder's sphere nearest the point that puts the wrist on the goal along that forearm (2 rounds)
	local E, T = GP.ik2(S, pe, pw, goal)
	local f = toward(d, unit(sub(T, E)) or d, max_deg)
	local Ew, Ww
	for _ = 1, 2 do
		Ew = add(S, scl(unit(sub(sub(goal, scl(f, Lf)), S)) or unit(sub(pe, S)), Lu))
		Ww = add(Ew, scl(f, Lf))
		local f2 = unit(sub(goal, Ew))
		if f2 then f = toward(d, f2, max_deg) end
	end
	Ww = add(Ew, scl(f, Lf))
	GP.fk_turn(rig, sh, M3.from_to(sub(pe, S), sub(Ew, S)))
	local pe2, pw2 = GP.fk_p(rig, el), GP.fk_p(rig, wr)
	GP.fk_turn(rig, el, M3.from_to(sub(pw2, pe2), sub(Ww, pe2)))
	GP.fk_set(rig, wr, W)
	local pe3, pw3 = GP.fk_p(rig, el), GP.fk_p(rig, wr)
	return len(sub(pw3, goal)), angle_deg(sub(pw3, pe3), d)
end

function GP.reach_shift(S, goal, L, frac)
	local v = sub(S, goal)
	local over = len(v) - frac * L
	if over <= 0 then return { 0, 0, 0 } end
	return scl(v, over / len(v))
end

function GP.cup_goal(fist, aim_yaw_deg, down, left)
	local a = math.rad(aim_yaw_deg)
	return { fist[1] - math.sin(a) * left, fist[2] + math.cos(a) * left, fist[3] - down }
end

-- ---------- recoil (decided, fix round 1: "add a small kick") ----------
GP.KICK_RISE = 0.02 -- GUESS, s
GP.KICK_DECAY = 0.11 -- GUESS, s (wish: ~0.1-0.15 s in all)
GP.KICK_HT = { pistol = 1.2, revolver = 2.0, smg = 0.8, ar2 = 1.2, shotgun = 2.5, crossbow = 1.5, rpg = 2.5 } -- GUESS, u
GP.KICK_CLASS = { weapon_pistol = 1.2, weapon_357 = 2.5, gmod_tool = 0.6, weapon_physgun = 0 } -- GUESS, u

function GP.kick_size(class, ht)
	local c = GP.KICK_CLASS[class]
	if c then return c end
	return GP.KICK_HT[ht] or 0
end

function GP.kick(dt, size)
	if dt < 0 then return 0 end
	if dt < GP.KICK_RISE then return size * dt / GP.KICK_RISE end
	local u = (dt - GP.KICK_RISE) / GP.KICK_DECAY
	if u >= 1 then return 0 end
	return size * (1 - u) * (1 - u)
end

-- ---------- distance LOD (review 3) ----------
-- GUESS: up to u -> update interval s; beyond the last: none. Fix round 3 (re-review 2 I-2): other players near at 30 Hz
-- (was every frame); the local player every frame (lod_interval's is_local)
GP.LOD = { { 800, 1 / 30 }, { 2000, 0.05 }, { 4000, 0.1 } }
-- fix round 4 (re-review 3 I-3), measured on g2 at ~110 fps (WPN gripdrift, 4 bots running): on a frame the 30 Hz rate
-- skips, the old bone-local manipulations ride on this frame's run cycle: left wrist off its spot on the gun 2.3-3.0 u
-- mean, 9-15.6 u max, gun hand off its spot against the chest 1.3-1.6 u mean, 6.5-9.8 u max (posed frames 0.1-0.2 u /
-- 0.5-0.8 u); an idle Sora 0.03-0.05 u (max 0.17), walking 0.4-0.5 u (max 2). So a moving Sora (any Loco mode but
-- idle) nearer than this is posed every frame; idle ones and those beyond keep GP.LOD. GUESS: the distance (the review's
-- ~300 u, where a 2-3 u wobble is a few pixels)
GP.LOD_MOVING_FULL = 300

-- final review m4: at most this many OTHER Soras are posed every frame (GUESS: ~0.85 ms a pose, so ~3.4 ms); the
-- rest, nearest first kept, fall back to the 30 Hz rate. The local player is always posed every frame.
GP.POSE_FULL_MAX = 4

function GP.budget_interval(iv, rank, cap)
	if iv == 0 and rank ~= nil and rank > (cap or GP.POSE_FULL_MAX) then return GP.LOD[1][2] end
	return iv
end

function GP.remote_ranks(dists, full)
	local keys = {}
	for k in pairs(dists) do
		if full == nil or full[k] then keys[#keys + 1] = k end
	end
	table.sort(keys, function(a, b)
		if dists[a] ~= dists[b] then return dists[a] < dists[b] end
		return tostring(a) < tostring(b)
	end)
	local r = {}
	for i, k in ipairs(keys) do r[k] = i end
	return r
end

-- re-review m10, GUESS: 0.5 s after the first error, doubling, at most 10 s (the error log's own rate limit)
GP.ERR_BACKOFF_BASE, GP.ERR_BACKOFF_MAX = 0.5, 10
function GP.err_backoff(n)
	n = math.max(1, n or 1)
	return math.min(GP.ERR_BACKOFF_MAX, GP.ERR_BACKOFF_BASE * 2 ^ (n - 1))
end

function GP.full_due(dist, moving, lod_off)
	return lod_off == true or GP.lod_interval(dist, false, moving) == 0
end

function GP.lod_interval(dist, is_local, moving)
	if is_local then return 0 end
	if moving and dist <= GP.LOD_MOVING_FULL then return 0 end
	for _, r in ipairs(GP.LOD) do
		if dist <= r[1] then return r[2] end
	end
	return nil
end

-- ---------- palm (follow-up) ----------
local function closest_tri(p, a, b, c) -- Ericson, Real-Time Collision Detection 5.1.5
	local ab, ac, ap = sub(b, a), sub(c, a), sub(p, a)
	local d1, d2 = dot(ab, ap), dot(ac, ap)
	if d1 <= 0 and d2 <= 0 then return a end
	local bp = sub(p, b)
	local d3, d4 = dot(ab, bp), dot(ac, bp)
	if d3 >= 0 and d4 <= d3 then return b end
	local vc = d1 * d4 - d3 * d2
	if vc <= 0 and d1 >= 0 and d3 <= 0 then return add(a, scl(ab, d1 / (d1 - d3))) end
	local cp = sub(p, c)
	local d5, d6 = dot(ab, cp), dot(ac, cp)
	if d6 >= 0 and d5 <= d6 then return c end
	local vb = d5 * d2 - d1 * d6
	if vb <= 0 and d2 >= 0 and d6 <= 0 then return add(a, scl(ac, d2 / (d2 - d6))) end
	local va = d3 * d6 - d5 * d4
	if va <= 0 and (d4 - d3) >= 0 and (d5 - d6) >= 0 then
		return add(b, scl(sub(c, b), (d4 - d3) / ((d4 - d3) + (d5 - d6))))
	end
	local den = va + vb + vc
	if math.abs(den) < 1e-12 then return a end
	return add(a, add(scl(ab, vb / den), scl(ac, vc / den)))
end

function GP.tri_nearest(p, tris)
	local best, bq
	for _, t in ipairs(tris) do
		local q = closest_tri(p, t[1], t[2], t[3])
		local d = len(sub(p, q))
		if not best or d < best then best, bq = d, q end
	end
	return best, bq
end

function GP.palm_local(knuckles, fist, gap)
	local kl = len(knuckles)
	local u = kl > 1e-9 and scl(knuckles, 1 / kl) or { 0, 1, 0 }
	local f = sub(fist, scl(u, dot(fist, u)))
	local fl = len(f)
	local n = fl > 1e-9 and scl(f, 1 / fl) or { 1, 0, 0 }
	return add(scl(knuckles, 0.5), scl(n, gap)), n
end

local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
GP.CUP_ALONG = { right = 0.8, up = 0.35, fwd = 0.2 } -- GUESS (shots)
GP.CUP_NORMAL = { back = 0.55, up = 0.85 } -- GUESS (shots)
-- follow-up 2 (isosceles, wish "support hand wrapping the front of the grip hand"): the left palm on the left of the
-- right fist facing right, fingers forward and down round its front; the left wrist then sits behind / left of the
-- fist, inside the short left arm's reach (the palm-in-front cup above put the left wrist ahead of the fist)
GP.CUP_ALONG_ISO = { right = 0.35, up = -0.45, fwd = 0.8 } -- GUESS (shots)
GP.CUP_NORMAL_ISO = { back = 0, up = 0.35, right = 0.95 } -- GUESS (shots)
function GP.cup_frame(aim_yaw_deg, aim_pitch_deg, A, N)
	local ya, pa = math.rad(aim_yaw_deg), math.rad(aim_pitch_deg)
	local f = { math.cos(pa) * math.cos(ya), math.cos(pa) * math.sin(ya), -math.sin(pa) }
	local up = sub({ 0, 0, 1 }, scl(f, f[3]))
	up = scl(up, 1 / len(up))
	local right = cross(f, up)
	A, N = A or GP.CUP_ALONG, N or GP.CUP_NORMAL
	local a = add(add(scl(right, A.right), scl(up, A.up)), scl(f, A.fwd))
	a = scl(a, 1 / len(a))
	local n = add(add(scl(f, -N.back), scl(up, N.up)), scl(right, N.right or 0))
	n = sub(n, scl(a, dot(n, a)))
	n = scl(n, 1 / len(n))
	return a, n, f
end

-- unit aim direction (yaw / pitch in degrees, pitch + = down as in GMod)
function GP.aim_dir(yaw_deg, pitch_deg)
	local ya, pa = math.rad(yaw_deg), math.rad(pitch_deg)
	return { math.cos(pa) * math.cos(ya), math.cos(pa) * math.sin(ya), -math.sin(pa) }
end

-- weapons T7 round 2: how much of the right fingers the left fingers cover as seen from the front (along -f). R / L =
-- finger points in their hand frames, placed by (pR, MR) / (pL, ML). A right point is covered when some left point is
-- in front of it (larger along f) within r across f. -> covered fraction 0..1, or -1 without points
function GP.cover(R, pR, MR, L, pL, ML, f, r)
	if not R or not L or #R == 0 or #L == 0 then return -1 end
	local lw = {}
	for i, q in ipairs(L) do lw[i] = add(pL, M3.apply(ML, q)) end
	local n = 0
	for _, q in ipairs(R) do
		local w = add(pR, M3.apply(MR, q))
		for _, v in ipairs(lw) do
			local d = sub(v, w)
			local a = dot(d, f)
			if a > 0 and dot(d, d) - a * a <= r * r then n = n + 1; break end
		end
	end
	return n / #R
end

-- ---------- handgun cup arms (weapons T11 follow-up, decided s6 "Arms forward, elbow down") ----------
-- The left arm bends with its elbow pointing down and slightly in (toward the body's centre line), so the left forearm
-- rises forward to the right fist instead of lying across the chest (the "chicken wing" the user saw); follow-up 2
-- searches about this direction (cl_gunpose's leftPole). (The first follow-up's fixed forward push, CUP_FWD, became
-- GP.iso_goal.)
GP.CUP_POLE_IN = 0.35 -- GUESS (shots): inward share of the left elbow's bend direction (down = 1)
GP.CUP_POLE_FWD = 0.15 -- GUESS: forward share (the elbow slightly ahead of straight down)

-- the left elbow's bend direction for the cup (world, unit): down + in (toward +right of the aim) + a little forward
function GP.cup_pole(aim_yaw_deg)
	local a = math.rad(aim_yaw_deg)
	local f, r = { math.cos(a), math.sin(a), 0 }, { math.sin(a), -math.cos(a), 0 }
	local p = add(add({ 0, 0, -1 }, scl(r, GP.CUP_POLE_IN)), scl(f, GP.CUP_POLE_FWD))
	return scl(p, 1 / len(p))
end

-- the arm numbers the user's targets are measured with (all world points, aim yaw in degrees):
--   gfwd = right fist ahead of the chest along the horizontal aim (u); lez = left wrist height above the left elbow (u,
--   > 0: the elbow is below the wrist); lout = left elbow outside the left shoulder, away from the centre line (u, <= a
--   few: not out past the shoulder; < 0: inside); lfp = left forearm pitch, elbow -> wrist (deg, > 0: rising)
function GP.cup_measures(chest, lsh, lel, lwr, fistR, aim_yaw_deg)
	local a = math.rad(aim_yaw_deg)
	local f, r = { math.cos(a), math.sin(a), 0 }, { math.sin(a), -math.cos(a), 0 }
	local fa = sub(lwr, lel)
	local fl = len(fa)
	return {
		gfwd = dot(sub(fistR, chest), f),
		lez = lwr[3] - lel[3],
		lout = -dot(sub(lel, lsh), r),
		lfp = fl > 1e-9 and math.deg(math.asin(math.max(-1, math.min(1, fa[3] / fl)))) or 0,
	}
end

-- ---------- natural arms (T11 arm follow-up 2, user: "as natural as possible holding the gun") ----------
-- Per arm, now against Sora's plain KH2 frame (rest: the joints' own hinge and roll), all world:
--   arm_nat(now, rest, aim_yaw_deg, side) -> { bend, ez, out, twist, uhinge, fhinge, lift, clr }
--     now / rest = { sh, el, wr (points), Ru, Rf, Rh (upper arm / forearm / hand rotations), chest, Rc (chest bone),
--     spine, neck (torso axis points) }; side = 1 right arm, -1 left.
--     bend = elbow bend (deg, 0 = straight); ez = elbow below the shoulder -> wrist line (u, > 0: it points down); out = elbow
--     outside its shoulder, away from the centre line across the aim (u); twist = the hand rolled about the forearm from
--     its rest roll (deg); uhinge / fhinge = the bend's axis against the upper arm's / forearm's own hinge axis (deg, 0 =
--     the elbow bends the way the joint does; nil = rest or now too straight to tell); lift = shoulder moved in the
--     chest's frame (u); clr: see below
--   arms_apart(nowL, nowR) -> least distance (u) between the arms (upper arms and the forearms' elbow 75 %)
--   nat_fails(R, L, apart, wristR, wristL, lim) -> list of "R.bend=72>60" strings (empty = natural)
--   roll_hinge(rig, sh, el, wr, n0loc, W) roll the upper arm about its own axis so its rest hinge axis (n0loc, in its
--     axes) is the bend's axis; the elbow and wrist stay, hand world rotation W
--   roll_fore(rig, sh, el, wr, n0loc, W, k) roll the forearm about its own axis k of the way to its rest hinge (n0loc);
--     the wrist stays, hand world rotation W
--   iso_goal(rsh, lsh, aim_yaw_deg, aim_pitch_deg, l1, l2, bend_deg, drop, inset, hand) hand-gun fist point (isosceles): on
--     the aim line from between the shoulders (drop u lower, inset share of the way from the right shoulder to the
--     middle), as far out as puts the right shoulder bend_deg of elbow bend away (hand = wrist -> fist centre, u)
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function perp(v, ax) -- v without its part along unit ax
	return sub(v, scl(ax, dot(v, ax)))
end
-- signed angle a -> b about unit ax (deg), both taken perpendicular to ax; nil when either is (almost) along ax
local function about(a, b, ax)
	local pa, pb = perp(a, ax), perp(b, ax)
	local la, lb = len(pa), len(pb)
	if la < 1e-6 or lb < 1e-6 then return nil end
	pa, pb = scl(pa, 1 / la), scl(pb, 1 / lb)
	return math.deg(math.atan2(dot(cross(pa, pb), ax), math.max(-1, math.min(1, dot(pa, pb)))))
end
GP.about = about
local function seg_pt(p, a, b)
	local ab = sub(b, a)
	local l2 = dot(ab, ab)
	local t = l2 > 1e-12 and math.max(0, math.min(1, dot(sub(p, a), ab) / l2)) or 0
	return len(sub(p, add(a, scl(ab, t))))
end
local function seg_seg(a, b, c, d) -- sampled (11 x 11 is plenty at arm scale)
	local best = math.huge
	for i = 0, 10 do
		best = math.min(best, seg_pt(add(a, scl(sub(b, a), i / 10)), c, d))
	end
	for i = 0, 10 do
		best = math.min(best, seg_pt(add(c, scl(sub(d, c), i / 10)), a, b))
	end
	return best
end
GP.ISO_BEND = 35 -- GUESS (wish: handgun elbows bent 15-60 deg): the right elbow's bend at the isosceles fist point
GP.ISO_BEND_L = 20 -- GUESS: the left elbow's bend the fist comes back for (the cup's reach)
GP.ISO_BACK_MAX = 14 -- GUESS: most the isosceles fist comes back along the aim for the left hand (u)
GP.ISO_DROP = 1.5 -- GUESS: u the fist point sits below the shoulder line
GP.ISO_INSET = 1 -- GUESS: share of the way from the right shoulder to the middle (1 = centred under the chin)
GP.FORE_ROLL = 0.5 -- GUESS: share of the forearm's hinge error rolled out (the rest stays as wrist roll)
GP.ARM_R = 1.2 -- GUESS: Sora's upper arm radius (u)
GP.TORSO_DEPTH = 0.55 -- GUESS (close-ups: left upper arms at 0.6-0.8 of a 0.75 ellipse showed no clipping): chest depth / width
GP.NAT_STRAIGHT = 8 -- GUESS: under this bend (deg) the bend plane is too ill-defined to give a hinge axis
function GP.hinge_local(sh, el, wr, Rbone) -- bend axis in a bone's axes, nil when (almost) straight
	local n = cross(sub(el, sh), sub(wr, el))
	local u = unit(sub(el, sh))
	local f = unit(sub(wr, el))
	if not (u and f) or angle_deg(u, f) < GP.NAT_STRAIGHT then return nil end
	return M3.apply(M3.tr(Rbone), unit(n))
end
local function twist_of(D, ax) -- D's rotation about unit ax (deg): D with its swing (ax -> D ax) taken off
	local S = M3.from_to(ax, M3.apply(D, ax))
	local T = M3.mul(M3.tr(S), D)
	local v = math.abs(ax[1]) < 0.9 and { 1, 0, 0 } or { 0, 1, 0 }
	return about(v, M3.apply(T, v), ax) or 0
end
-- fix round 3 (re-review 2 I-2, cost): arm_nat in parts. GP.arm_shape: joint positions only (bend, ez, out, clr: the
-- elbow searches' cost); GP.arm_twists: the forearm roll (twist, fhinge: GP.roll_split). GP.arm_nat = both + the hinges
-- and the lift (the logged measures), unchanged.
function GP.arm_shape(now, rest, aim_yaw_deg, side)
	local a = math.rad(aim_yaw_deg)
	local r = { math.sin(a), -math.cos(a), 0 }
	local m = {}
	m.bend = 180 - GP.joint_angle(now.sh, now.el, now.wr)
	-- ez: the elbow below the shoulder -> wrist line (the elbow points down; plain "below the wrist" cannot hold aiming
	-- down 30 deg with straight-ish arms)
	local sw = unit(sub(now.wr, now.sh))
	local off = sw and sub(sub(now.el, now.sh), scl(sw, dot(sub(now.el, now.sh), sw))) or { 0, 0, 0 }
	m.ez = -off[3]
	m.out = side * dot(sub(now.el, now.sh), r)
	-- clearance: the torso an elliptic cylinder about the spine -> neck axis, as wide (across the aim) as his hanging arm
	-- is from it at rest minus ARM_R, TORSO_DEPTH of that deep; clr = the elbow's / mid upper arm's least ellipse radius
	-- (1 = on the surface, < 1 inside)
	local f = { math.cos(a), math.sin(a), 0 }
	local function lat(P, q) -- q's offset from the torso axis (nearest point), across / along the aim
		local ab = sub(P.neck, P.spine)
		local t = math.max(0, math.min(1, dot(sub(q, P.spine), ab) / math.max(dot(ab, ab), 1e-12)))
		local o = sub(q, add(P.spine, scl(ab, t)))
		return math.abs(dot(o, r)), dot(o, f)
	end
	local mid0 = scl(add(rest.sh, rest.el), 0.5)
	local wide = math.max(math.min((lat(rest, rest.el)), (lat(rest, mid0))) - GP.ARM_R, 1)
	local function ell(q)
		local x, y = lat(now, q)
		return math.sqrt((x / wide) ^ 2 + (y / (wide * GP.TORSO_DEPTH)) ^ 2)
	end
	m.clr = math.min(ell(now.el), ell(scl(add(now.sh, now.el), 0.5)))
	return m
end
-- -> twist (hand in the forearm's axes now against at rest, about the forearm), fhinge (the forearm's roll off its
-- hinge, nil when the arm is nearly straight)
function GP.arm_twists(now, rest)
	local Qn, Q0 = M3.mul(M3.tr(now.Rf), now.Rh), M3.mul(M3.tr(rest.Rf), rest.Rh)
	local af = unit(M3.apply(M3.tr(now.Rf), sub(now.wr, now.el))) or { 0, 1, 0 }
	local twist = twist_of(M3.mul(Qn, M3.tr(Q0)), af)
	local fh = GP.hinge_local(rest.sh, rest.el, rest.wr, rest.Rf)
	local bent = 180 - GP.joint_angle(now.sh, now.el, now.wr) >= GP.NAT_STRAIGHT
	local n = cross(sub(now.el, now.sh), sub(now.wr, now.el))
	return twist, (fh and bent) and about(M3.apply(now.Rf, fh), n, unit(sub(now.wr, now.el))) or nil
end
function GP.arm_nat(now, rest, aim_yaw_deg, side)
	local m = GP.arm_shape(now, rest, aim_yaw_deg, side)
	m.twist, m.fhinge = GP.arm_twists(now, rest)
	local n = cross(sub(now.el, now.sh), sub(now.wr, now.el))
	local uh = GP.hinge_local(rest.sh, rest.el, rest.wr, rest.Ru)
	m.uhinge = (uh and m.bend >= GP.NAT_STRAIGHT) and about(M3.apply(now.Ru, uh), n, unit(sub(now.el, now.sh))) or nil
	local lr = rest.lift or rest -- rest.lift: the frame the shoulder lift is measured against (default the rest)
	m.lift = len(sub(M3.apply(M3.tr(now.Rc), sub(now.sh, now.chest)), M3.apply(M3.tr(lr.Rc), sub(lr.sh, lr.chest))))
	return m
end
function GP.arms_apart(L, R)
	local function f75(P) return add(P.el, scl(sub(P.wr, P.el), 0.75)) end
	return math.min(seg_seg(L.sh, L.el, R.sh, R.el), seg_seg(L.sh, L.el, R.el, f75(R)), seg_seg(L.el, f75(L), R.sh, R.el),
		seg_seg(L.el, f75(L), R.el, f75(R)))
end
-- the user's natural-joint limits (twist: also the forearm's share at the elbow, GP.roll_split spreads the roll; handguns given; long guns GUESS from shots: the trigger arm folds more under a stock)
GP.NAT_LIM = {
	handgun = { bendR = { 15, 60 }, bendL = { 15, 60 }, outR = 3, outL = 3, twist = 60, hinge = 30, clr = 1, apart = 2,
		lift = 1, wristR = 15, wristL = 25 },
	long = { bendR = { 15, 120 }, bendL = { 15, 100 }, outR = 8, outL = 3, twist = 60, hinge = 30, clr = 1, apart = 2,
		lift = 1, wristR = 15, wristL = 25 },
}
-- fix round 2 (re-review m3): GUESS, the wrist clamp's own round-off (a wrist clamped to 15 reads 15.0-15.3 after the
-- re-solve); not a loosening of the user's limits beyond that
GP.NAT_WRIST_EPS = 0.5
function GP.nat_fails(R, L, apart, wristR, wristL, lim)
	local f = {}
	local function chk(ok, s) if not ok then f[#f + 1] = s end end
	for _, sd in ipairs({ { "R", R, wristR }, { "L", L, wristL } }) do
		local k, m, wr = sd[1], sd[2], sd[3]
		if m then
			local b = lim["bend" .. k]
			chk(m.bend >= b[1] and m.bend <= b[2], string.format("%s.bend=%.0f", k, m.bend))
			chk(m.ez > 0, string.format("%s.ez=%.1f", k, m.ez))
			chk(m.out <= lim["out" .. k], string.format("%s.out=%.1f", k, m.out))
			chk(math.abs(m.twist) <= lim.twist, string.format("%s.twist=%.0f", k, m.twist))
			chk(not m.uhinge or math.abs(m.uhinge) <= lim.hinge, string.format("%s.uhinge=%.0f", k, m.uhinge or 0))
			chk(not m.fhinge or math.abs(m.fhinge) <= lim.twist, string.format("%s.fhinge=%.0f", k, m.fhinge or 0))
			chk(m.lift <= lim.lift, string.format("%s.lift=%.1f", k, m.lift))
			chk(m.clr >= lim.clr, string.format("%s.clr=%.2f", k, m.clr))
			chk(not wr or wr <= lim["wrist" .. k] + GP.NAT_WRIST_EPS, string.format("%s.wrist=%.0f", k, wr or 0))
		end
	end
	chk(not apart or apart >= lim.apart, string.format("apart=%.1f", apart or 0))
	return f
end
function GP.roll_hinge(rig, sh, el, wr, n0loc, W)
	local S, E, P = GP.fk_p(rig, sh), GP.fk_p(rig, el), GP.fk_p(rig, wr)
	local u = unit(sub(E, S))
	local n = cross(sub(E, S), sub(P, E))
	if not (u and n0loc) or len(n) < 1e-6 then return 0 end
	local ang = about(M3.apply(GP.fk_R(rig, sh), n0loc), n, u)
	if not ang then return 0 end
	GP.fk_turn(rig, sh, M3.axis_angle(u, math.rad(ang)))
	local E2, P2 = GP.fk_p(rig, el), GP.fk_p(rig, wr)
	GP.fk_turn(rig, el, M3.from_to(sub(P2, E2), sub(P, E2)))
	if W then GP.fk_set(rig, wr, W) end
	return ang
end
function GP.roll_fore(rig, sh, el, wr, n0loc, W, k)
	local S, E, P = GP.fk_p(rig, sh), GP.fk_p(rig, el), GP.fk_p(rig, wr)
	local f = unit(sub(P, E))
	local n = cross(sub(E, S), sub(P, E))
	if not (f and n0loc) or len(n) < 1e-6 then return 0 end
	local ang = about(M3.apply(GP.fk_R(rig, el), n0loc), n, f)
	if not ang then return 0 end
	GP.fk_turn(rig, el, M3.axis_angle(f, math.rad(ang * (k or 1))))
	if W then GP.fk_set(rig, wr, W) end
	return ang * (k or 1)
end
-- shoulder -> wrist distance of a two-bone arm bent bend_deg (0 = straight)
function GP.reach_of(l1, l2, bend_deg)
	return math.sqrt(l1 * l1 + l2 * l2 + 2 * l1 * l2 * math.cos(math.rad(bend_deg)))
end
GP.LONG_SLIDE_MAX = 8 -- GUESS: most a long gun's support hand slides back along the gun for Sora's short left arm (u)
GP.LONG_BEND_MAX = 115 -- GUESS (wish: natural joints; a rifle's trigger elbow is bent ~110-120 deg on a person)
function GP.iso_goal(rsh, lsh, aim_yaw_deg, aim_pitch_deg, l1, l2, bend_deg, drop, inset, hand)
	local u = GP.aim_dir(aim_yaw_deg, aim_pitch_deg)
	local mid = scl(add(rsh, lsh), 0.5)
	local C = add(add(rsh, scl(sub(mid, rsh), inset)), { 0, 0, -drop })
	local ia = math.rad(180 - bend_deg) -- interior angle at the elbow
	local d = math.sqrt(l1 * l1 + l2 * l2 - 2 * l1 * l2 * math.cos(ia)) + (hand or 0)
	-- |C + t u - rsh| = d, t > 0: t^2 + 2 t (u . w) + |w|^2 - d^2 = 0, w = C - rsh
	local w = sub(C, rsh)
	local b, c = dot(u, w), dot(w, w) - d * d
	local disc = b * b - c
	local t = disc > 0 and (-b + math.sqrt(disc)) or 0
	return add(C, scl(u, t)), t
end

-- The hand turned about its grip axis (the line across the knuckles, W across, through the fist centre) so its along
-- axis (W aloc) comes as near the wanted forearm direction t as that turn allows, at most max_deg (follow-up 2: GMod's
-- own wrist is cocked 30-55 deg in its hand-gun holds, measured "WPN natdbg helperwristR"; copying the hand and keeping
-- Sora's wrist straight folded his elbow to 130-170 deg of bend). The handle still runs through the fist the same way
-- (the fingers turn round it); the weapon keeps its world rotation (cl_gunpose's C takes the difference).
-- -> W', the turn (deg)
function GP.hand_about_grip(W, aloc, across, t, max_deg)
	local g = unit(M3.apply(W, across))
	local tt = unit(t)
	if not (g and tt) then return W, 0 end
	local a = about(M3.apply(W, aloc), tt, g)
	if not a then return W, 0 end
	a = math.max(-max_deg, math.min(max_deg, a))
	return M3.mul(M3.axis_angle(g, math.rad(a)), W), a
end
-- the elbow's bend direction (world, unit) for an arm on side (1 right, -1 left): down, out by OUT, forward by FWD
function GP.arm_pole(aim_yaw_deg, side, out, fwd)
	local a = math.rad(aim_yaw_deg)
	local f, r = { math.cos(a), math.sin(a), 0 }, { math.sin(a), -math.cos(a), 0 }
	local p = add(add({ 0, 0, -1 }, scl(r, side * (out or 0))), scl(f, fwd or 0))
	return scl(p, 1 / len(p))
end
GP.GRIP_TURN_MAX = 60 -- GUESS: most the right hand turns about the handle (deg)
GP.ISO_POLE_SPREAD = 60 -- GUESS: the right elbow's bend direction is searched this far either side of down-and-out (deg)
GP.ISO_POLE_STEP = 15 -- GUESS (deg)
GP.ISO_POLE_COST = 0.1 -- GUESS: wrist deg one degree of turn away from down-and-out is worth
GP.LEFT_TWIST_FREE = 30 -- GUESS: left wrist / elbow roll share (deg) the left elbow search does not count
GP.ISO_POLE_OUT = 0.15 -- GUESS: the right elbow bends down and this much out (isosceles: elbows down, a touch out)
-- fix round 2 (re-review I-A, cost): the elbow-pole search is incremental. A full search (every GP.ISO_POLE_STEP within
-- GP.ISO_POLE_SPREAD) only when the last frame's choice is unknown (first pose, hold / weapon change, the new / old
-- switch) or the aim jumped more than GP.ARM_WARM_JUMP deg; otherwise the last angle and one step either side.
GP.ARM_WARM_JUMP = 15 -- GUESS (deg of aim yaw or pitch between two poses)
-- fix round 3 (re-review 2 I-1, stability): a new pole angle only on a clear gain over the last one, the applied angle
-- blended toward the chosen one, a full search per player about once a second (staggered)
GP.POLE_SWITCH_GAIN = 2 -- GUESS (cost units: wrist deg; 1 let the run cycle flip -60 <-> -45, g2)
GP.POLE_DWELL = 1 -- GUESS (s): after a switch the target is kept (no search) this long (0.5: -60 <-> -45 flips, g2)
GP.POLE_BLEND_DPS = 240 -- GUESS (deg/s: a 15 deg step in ~60 ms)
GP.POLE_FULL_EVERY = 1 -- GUESS (s)
-- cands / costs (same order), seed = the last frame's choice (nil = none) -> the angle chosen
function GP.pole_pick(cands, costs, seed, gain)
	local bi
	for i = 1, #cands do
		if not bi or costs[i] < costs[bi] then bi = i end
	end
	if not bi then return seed end
	if seed ~= nil and cands[bi] ~= seed then
		for i = 1, #cands do
			if cands[i] == seed and costs[i] - costs[bi] < (gain or GP.POLE_SWITCH_GAIN) then return seed end
		end
	end
	return cands[bi]
end
-- applied angle (nil = none yet) toward target over dt s at GP.POLE_BLEND_DPS
function GP.pole_blend(applied, target, dt)
	if applied == nil then return target end
	local step = GP.POLE_BLEND_DPS * math.max(dt or 0, 0)
	local d = target - applied
	if math.abs(d) <= step then return target end
	return applied + (d > 0 and step or -step)
end
function GP.pole_cands(prev)
	local out = {}
	if prev == nil then
		for a = -GP.ISO_POLE_SPREAD, GP.ISO_POLE_SPREAD, GP.ISO_POLE_STEP do out[#out + 1] = a end
		return out
	end
	for _, a in ipairs({ prev - GP.ISO_POLE_STEP, prev, prev + GP.ISO_POLE_STEP }) do
		if a >= -GP.ISO_POLE_SPREAD - 1e-9 and a <= GP.ISO_POLE_SPREAD + 1e-9 then out[#out + 1] = a end
	end
	return out
end
-- w = the last frame's { key, yaw, pitch } (or nil) -> true when the last choices can seed this frame's search
function GP.arm_warm(w, key, yaw, pitch)
	if not w or w.key ~= key then return false end
	local dy = math.abs(((yaw - w.yaw) + 180) % 360 - 180)
	return dy <= GP.ARM_WARM_JUMP and math.abs(pitch - w.pitch) <= GP.ARM_WARM_JUMP
end

-- the world yaw (deg) that turns the right -> left shoulder line sl square across the aim (onto its left, +90 deg)
function GP.square_yaw(sl, aim_yaw_deg)
	if sl[1] * sl[1] + sl[2] * sl[2] < 1e-9 then return 0 end
	local d = math.deg(math.atan2(sl[2], sl[1])) - (aim_yaw_deg + 90)
	return -((d + 180) % 360 - 180)
end
GP.ISO_BLADE = 15 -- GUESS: the hand-gun chest's shoulder line this far off square, left shoulder forward (deg)

-- the hand's roll about the forearm (from its rest roll) and the forearm's hinge error, for the rig's arm now (deg)
function GP.fore_twists(rig, sh, el, wr, rest)
	local now = { sh = GP.fk_p(rig, sh), el = GP.fk_p(rig, el), wr = GP.fk_p(rig, wr), Ru = GP.fk_R(rig, sh),
		Rf = GP.fk_R(rig, el), Rh = GP.fk_R(rig, wr), chest = rest.chest, Rc = rest.Rc, spine = rest.spine, neck = rest.neck }
	return GP.arm_twists(now, rest)
end
-- fix round 3 (cost): the wrist / elbow roll GP.roll_split would leave, without doing it: the split makes twist =
-- -fhinge and keeps their difference (the arm's whole roll), so each is half of it (the elbow searches' cost)
function GP.split_twist(rig, sh, el, wr, rest)
	local t, f = GP.fore_twists(rig, sh, el, wr, rest)
	if not f then return t end
	return (t - f) / 2
end
-- roll the forearm about itself so the wrist's roll (hand vs forearm) and the elbow's (forearm vs its hinge) come out
-- equal: forearm pronation is spread along it, a KH2 arm has no twist bone (follow-up 2). Wrist and hand stay.
-- -> the roll (deg)
-- slope (fix round 3, cost): d(twist + fhinge) / d(roll) from an earlier call (it depends on the rig's axis conventions
-- only, not the pose); nil = measure it with a 10 deg probe. -> the roll (deg), the slope
function GP.roll_split(rig, sh, el, wr, rest, W, slope)
	local t0, f0 = GP.fore_twists(rig, sh, el, wr, rest)
	if not f0 then return 0, slope end
	local E, P = GP.fk_p(rig, el), GP.fk_p(rig, wr)
	local f = unit(sub(P, E))
	if not f then return 0, slope end
	local function turn(x)
		GP.fk_turn(rig, el, M3.axis_angle(f, math.rad(x)))
		if W then GP.fk_set(rig, wr, W) end
	end
	if not slope then
		-- one 10 deg probe measures how the roll moves the two, then the split
		turn(10)
		local t1, f1 = GP.fore_twists(rig, sh, el, wr, rest)
		slope = ((t1 - t0) + ((f1 or f0) - f0)) / 10
		turn(-10)
	end
	-- both move the same way under the roll (their difference is the arm's whole roll): equal shares = t + fh -> 0
	if math.abs(slope) < 1e-6 then return 0, nil end
	local x = -(t0 + f0) / slope
	x = math.max(-90, math.min(90, x))
	turn(x)
	return x, slope
end

-- an arm_nat point set in its chest bone's frame and back (the idle reference kept from frame to frame)
local ARM_PTS, ARM_RS = { "sh", "el", "wr", "spine", "neck" }, { "Ru", "Rf", "Rh" }
function GP.arm_to_chest(P)
	local T = M3.tr(P.Rc)
	local o = {}
	for _, k in ipairs(ARM_PTS) do o[k] = M3.apply(T, sub(P[k], P.chest)) end
	for _, k in ipairs(ARM_RS) do o[k] = M3.mul(T, P[k]) end
	return o
end
function GP.arm_from_chest(L, chest, Rc)
	local o = { chest = chest, Rc = Rc }
	for _, k in ipairs(ARM_PTS) do o[k] = add(chest, M3.apply(Rc, L[k])) end
	for _, k in ipairs(ARM_RS) do o[k] = M3.mul(Rc, L[k]) end
	return o
end

-- the elbow search's penalty (wrist-deg units) for an arm_nat result: inside the torso, flared past out_max, tucked in
-- past 3 u, elbow above the shoulder -> wrist line (GUESS weights)
function GP.pole_penalty(m, out_max)
	return 50 * math.max(0, 1 - m.clr) + 5 * math.max(0, m.out - out_max) + 2 * math.max(0, -3 - m.out)
		+ 2 * math.max(0, -m.ez)
end

return GP
