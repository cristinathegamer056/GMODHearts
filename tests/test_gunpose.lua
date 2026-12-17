-- Tests for core/mat3.lua + core/gunpose.lua: the aimed-gun pose math (weapons task 2). Pure; numbers are GUESS
-- (core/gunpose.lua), the look was proven by a throwaway look test.
local check = require("lib.check")
local M3 = require("kh2sora.core.mat3")
local GP = require("kh2sora.core.gunpose")
local Params = require("kh2sora.core.params")

local function near_m(A, B, eps, msg)
	for i = 1, 3 do
		for j = 1, 3 do
			check.near(A[i][j], B[i][j], eps, (msg or "m") .. "[" .. i .. "][" .. j .. "]")
		end
	end
end
local function len(v) return math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2) end
local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local X, Z = { 1, 0, 0 }, { 0, 0, 1 }

check.run("copy_local: child world rotation becomes H K", function()
	local P = M3.axis_angle(Z, math.rad(30))
	local Lrest = M3.axis_angle(X, math.rad(90))
	local M = M3.mul(P, Lrest) -- child's current world rotation
	local H = M3.axis_angle({ 0, 1, 0 }, 0.7)
	local K = M3.axis_angle({ 0.6, 0.8, 0 }, 0.4)
	local L = GP.copy_local(M, H, K)
	near_m(M3.mul(M, L), M3.mul(H, K), 1e-9, "world")
end)

check.run("calib roundtrip: copy_local(M, H, calib(M, H)) = identity", function()
	local M = M3.axis_angle({ 0, 0.6, 0.8 }, 1.1)
	local H = M3.axis_angle({ 0.6, 0.8, 0 }, -0.5)
	near_m(GP.copy_local(M, H, GP.calib(M, H)), M3.I(), 1e-9)
end)

check.run("ik2 reach: goal 15 u away is reached, bone 1 keeps l1", function()
	local s, e, w = { 0, 0, 0 }, { 9, 0, 0 }, { 9, 8.7, 0 } -- l1 9, l2 8.7
	local goal = { 0, 15, 0 }
	local E, T, miss = GP.ik2(s, e, w, goal)
	check.near(len(sub(T, goal)), 0, 1e-6)
	check.near(miss, 0, 1e-12)
	check.near(len(sub(E, s)), 9, 1e-9)
	check.near(len(sub(E, T)), 8.7, 1e-9, "forearm length too")
	local _, _, miss2 = GP.ik2(s, e, w, { 20.3, 0, 0 })
	check.near(miss2, 2.6, 0.01)
end)

check.run("ik2 keeps the elbow's bend plane", function()
	local s, e, w = { 0, 0, 0 }, { 5, 0, -6 }, { 9, 8, 0 }
	local E = GP.ik2(s, e, w, { 0, 14, 0 })
	-- plane normal of s, e, w must not flip: E stays on the same side as e relative to the s->goal line
	check.eq(E[3] < 0, true, "elbow stays below")
end)

check.run("ik2 collinear elbow (pole): bone lengths hold for any goal direction", function()
	local l1, l2 = 9, 8.7
	local dirs = { { 0.6, 0.0, 0.8 }, { 0.3, -0.4, -0.866025403784 }, { 0, 0, 1 }, { 0, 0, -1 }, { 0, 0.001, 0.9999995 } }
	for _, u in ipairs(dirs) do
		local n = len(u)
		u = { u[1] / n, u[2] / n, u[3] / n }
		local s = { 1, 2, 3 }
		local e = { s[1] + u[1] * l1, s[2] + u[2] * l1, s[3] + u[3] * l1 } -- straight arm along u: elbow on the line
		local w = { e[1] + u[1] * l2, e[2] + u[2] * l2, e[3] + u[3] * l2 }
		local goal = { s[1] + u[1] * 14, s[2] + u[2] * 14, s[3] + u[3] * 14 }
		local E, T = GP.ik2(s, e, w, goal)
		check.near(len(sub(E, s)), l1, 1e-6, "|E-s|")
		check.near(len(sub(T, E)), l2, 1e-6, "|T-E|")
		check.near(len(sub(T, goal)), 0, 1e-6, "reaches")
	end
end)

check.run("clamp: 180 deg is not 'within'; zero vectors give nil, no NaN", function()
	local Q = GP.clamp({ 1, 0, 0 }, { -1, 0, 0 }, 25)
	check.eq(Q ~= nil, true)
	local h = M3.apply(Q, { -1, 0, 0 })
	check.near(math.deg(math.acos(dot({ 1, 0, 0 }, h))), 25, 1e-6)
	check.eq(GP.clamp({ 0, 0, 0 }, { 1, 0, 0 }, 25), nil)
	check.eq(GP.clamp({ 1, 0, 0 }, { 0, 0, 0 }, 25), nil)
	near_m(M3.from_to({ 0, 0, 0 }, { 1, 0, 0 }), M3.I(), 0, "from_to zero")
	near_m(M3.from_to({ 1, 0, 0 }, { 0, 0, 0 }), M3.I(), 0, "from_to zero 2")
end)

check.run("clamp: 59 deg -> 25, 20 deg -> nil", function()
	local fore = { 1, 0, 0 }
	local hand = { math.cos(math.rad(59)), math.sin(math.rad(59)), 0 }
	local Q = GP.clamp(fore, hand, 25)
	local h2 = M3.apply(Q, hand)
	check.near(math.deg(math.acos(dot(fore, h2))), 25, 1e-6)
	check.eq(GP.clamp(fore, { math.cos(math.rad(20)), math.sin(math.rad(20)), 0 }, 25), nil)
end)

check.run("twist: wrapped difference clamped", function()
	check.near(GP.twist(170, -170, 65), -20, 1e-9)
	check.near(GP.twist(100, 0, 65), 65, 1e-9)
	check.near(GP.twist(-100, 0, 65), -65, 1e-9)
	check.near(GP.twist(10, 0), 10, 1e-9, "max defaults to TWIST_MAX_DEG")
end)

check.run("twist limit is the one params constant", function()
	check.eq(GP.TWIST_MAX_DEG, Params.gunTwistMax.value)
	check.eq(GP.TWIST_MAX_DEG, 65)
end)

check.run("twist_split: 65 -> root 13, legs -13, 15.6 / 15.6 / 20.8", function()
	local t = GP.twist_split(65, GP.HIP)
	check.near(t.root, 13, 1e-9)
	check.near(t.legs, -13, 1e-9)
	check.near(t.b065, 15.6, 1e-9)
	check.near(t.b066, 15.6, 1e-9)
	check.near(t.b067, 20.8, 1e-9)
	local z = GP.twist_split(-30)
	check.near(z.root + z.b065 + z.b066 + z.b067, -30, 1e-9, "shares sum to the twist")
end)

check.run("weight: 0 / 0.1 / 0.2 / 0.3 s, fade-out mirrors", function()
	check.near(GP.weight(0, true), 0, 1e-9)
	check.near(GP.weight(0.1, true), 0.5, 1e-9)
	check.near(GP.weight(0.2, true), 1, 1e-9)
	check.near(GP.weight(0.3, true), 1, 1e-9)
	check.near(GP.weight(0, false), 1, 1e-9)
	check.near(GP.weight(0.1, false), 0.5, 1e-9)
	check.near(GP.weight(0.3, false), 0, 1e-9)
end)

check.run("scale: angle x w about the same axis", function()
	local k = { 0.6, 0, 0.8 }
	near_m(M3.scale(M3.axis_angle(k, 1), 0.5), M3.axis_angle(k, 0.5), 1e-9)
	near_m(M3.scale(M3.I(), 0.5), M3.I(), 1e-12)
end)

check.run("mat3 basics: from_to, to_axis_angle, yaw, tr", function()
	local R = M3.from_to({ 1, 0, 0 }, { 0, 1, 0 })
	local v = M3.apply(R, { 1, 0, 0 })
	check.near(v[2], 1, 1e-9)
	near_m(M3.from_to({ 0, 0, 1 }, { 0, 0, 2 }), M3.I(), 1e-12, "parallel")
	local k, a = M3.to_axis_angle(M3.axis_angle({ 0, 0.6, 0.8 }, 0.9))
	check.near(a, 0.9, 1e-9)
	check.near(k[3], 0.8, 1e-9)
	near_m(M3.yaw(0.5), M3.axis_angle(Z, 0.5), 1e-12)
	near_m(M3.mul(M3.yaw(0.5), M3.tr(M3.yaw(0.5))), M3.I(), 1e-12)
end)

check.run("head: yaw(twist) H0 M^T", function()
	local H0 = M3.axis_angle({ 0, 1, 0 }, 0.3)
	local M = M3.axis_angle({ 1, 0, 0 }, 0.2)
	local Q = GP.head(H0, 40, M)
	near_m(M3.mul(Q, M), M3.mul(M3.yaw(math.rad(40)), H0), 1e-9)
end)

check.run("REST: the 7 chain bones (task 7 calibration), each a rotation (K K^T = I, det +1)", function()
	local n = 0
	for name, K in pairs(GP.REST) do
		n = n + 1
		near_m(M3.mul(K, M3.tr(K)), M3.I(), 1e-3, name)
		local det = K[1][1] * (K[2][2] * K[3][3] - K[2][3] * K[3][2]) - K[1][2] * (K[2][1] * K[3][3] - K[2][3] * K[3][1])
			+ K[1][3] * (K[2][1] * K[3][2] - K[2][2] * K[3][1])
		check.near(det, 1, 1e-3, name .. " det")
	end
	check.eq(n, 7)
	for _, b in ipairs({ "b067", "b170", "b171", "b172", "b078", "b079", "b080" }) do check.eq(GP.REST[b] ~= nil, true, b) end
end)

-- ---------- weapons task 7: frame helpers (cl_gunpose.lua) ----------
check.run("set_world: manipulation that gives world rotation W", function()
	local P = M3.axis_angle(Z, 0.4)                       -- parent x anim local (unmanipulated world)
	local mOld = M3.axis_angle(X, 0.3)                    -- current manipulation
	local M = M3.mul(P, mOld)                             -- current world
	local W = M3.axis_angle({ 0, 0.6, 0.8 }, 1.2)
	local mNew = GP.set_world(mOld, M, W)
	near_m(M3.mul(P, mNew), W, 1e-9)
end)

check.run("turn_world: world delta Q on top of the current world rotation", function()
	local P = M3.axis_angle(Z, -0.7)
	local mOld = M3.axis_angle({ 0, 1, 0 }, 0.5)
	local M = M3.mul(P, mOld)
	local Q = M3.yaw(math.rad(20))
	near_m(M3.mul(P, GP.turn_world(mOld, M, Q)), M3.mul(Q, M), 1e-9)
end)

check.run("helper_act: walk / run by Loco mode, else idle; no acts = nil", function()
	local a = { idle = "I", walk = "W", run = "R" }
	check.eq(GP.helper_act(a, "walk"), "W")
	check.eq(GP.helper_act(a, "run"), "R")
	check.eq(GP.helper_act(a, "jump"), "I")
	check.eq(GP.helper_act(a, nil), "I")
	check.eq(GP.helper_act(nil, "run"), nil)
end)

check.run("pull_goal: pull u back along the aim yaw", function()
	local g = GP.pull_goal({ 10, 20, 30 }, 90, 4)       -- aim +y: back = -y
	check.near(g[1], 10, 1e-9) check.near(g[2], 16, 1e-9) check.near(g[3], 30, 1e-9)
	g = GP.pull_goal({ 0, 0, 0 }, 0, 6)
	check.near(g[1], -6, 1e-9) check.near(g[2], 0, 1e-9)
end)

check.run("lowest: world-lowest point minus dz; none = nil", function()
	local g, p = GP.lowest({ { 1, 1, 5 }, { 2, 2, -3 }, { 3, 3, 0 } }, 0.5)
	check.near(g[1], 2, 1e-9) check.near(g[3], -3.5, 1e-9) check.near(p[3], -3, 1e-9)
	check.eq(GP.lowest({}, 0.5), nil)
end)

check.run("fg_axis: unit axis near -> far, station = hb . ax + fwd", function()
	local ax, st = GP.fg_axis({ 0, 0, 5 }, { 0, 0, -20 }, { 1, 2, 3 }, 10)
	check.near(ax[3], -1, 1e-9) check.near(st, -3 + 10, 1e-9)
end)

check.run("blend_C: w 0 = frozen, w 1 = full, half way between", function()
	local C0 = M3.axis_angle(X, 0.2)
	local C = M3.mul(C0, M3.axis_angle(Z, 1.0))
	near_m(GP.blend_C(C0, C, 0), C0, 1e-9)
	near_m(GP.blend_C(C0, C, 1), C, 1e-9)
	near_m(GP.blend_C(C0, C, 0.5), M3.mul(C0, M3.axis_angle(Z, 0.5)), 1e-9)
end)

check.run("gesture_cycle: 0..1 over the duration, nil once done or bad", function()
	check.near(GP.gesture_cycle(10, 10.5, 2), 0.25, 1e-9)
	check.eq(GP.gesture_cycle(10, 12.01, 2), nil)
	check.eq(GP.gesture_cycle(10, 10.5, 0), nil)
	check.eq(GP.gesture_cycle(nil, 10.5, 2), nil)
end)

check.run("gesture_cut: a jump or roll start cuts, staying in it does not", function()
	check.eq(GP.gesture_cut("idle", "jump"), true)
	check.eq(GP.gesture_cut("run", "roll"), true)
	check.eq(GP.gesture_cut("jump", "jump"), false)
	check.eq(GP.gesture_cut("idle", "run"), false)
	check.eq(GP.gesture_cut(nil, "fall"), false)
end)

check.run("leave_why: first failing reason, nil = keep posing", function()
	local ok = { feature = true, active = true, alive = true, kind = "gun", engine = false }
	check.eq(GP.leave_why(ok), nil)
	local function w(k, v) local t = {} for a, b in pairs(ok) do t[a] = b end t[k] = v return GP.leave_why(t) end
	check.eq(w("feature", false), "feature")
	check.eq(w("active", false), "inactive")
	check.eq(w("alive", false), "dead")
	check.eq(w("kind", "melee"), "change")
	check.eq(w("kind", nil), "change")
	check.eq(w("engine", true), "engine")
end)

check.run("rest_text: one Lua line per bone, round trips", function()
	local K = M3.axis_angle({ 0, 0.6, 0.8 }, 0.9)
	local s = GP.rest_text("b170", K)
	check.eq(s:sub(1, 8), "b170 = {")
	local t = (loadstring or load)("return {" .. s .. "}")()
	near_m(t.b170, K, 1e-5)
end)

check.run("hand_frame: x along, z across made orthogonal, right-handed", function()
	local F = GP.hand_frame({ 2, 0, 0 }, { 0.5, 0, 3 })
	near_m(F, M3.I(), 1e-9)
	local G = GP.hand_frame({ 0, 1, 0 }, { 0, 0, 1 })
	check.near(G[2][1], 1, 1e-9) check.near(G[3][3], 1, 1e-9) check.near(G[1][2], -1, 1e-9)
	check.eq(GP.hand_frame({ 0, 0, 0 }, { 0, 0, 1 }), nil)
	check.eq(GP.hand_frame({ 1, 0, 0 }, { 2, 0, 0 }), nil)
end)

check.run("hand_world: Sora's local finger frame lands on GMod's world finger frame", function()
	local Fs = GP.hand_frame({ 0, 1, 0.2 }, { 0.1, 0, 1 })      -- Sora's frame in his hand bone's axes
	local Fg = GP.hand_frame({ 1, 1, 0 }, { 0, 0, -1 })         -- GMod's, world
	local W = GP.hand_world(Fg, Fs)
	near_m(M3.mul(W, Fs), Fg, 1e-9)
end)

check.run("fist_ofs: GMod's fist point lands on Sora's fist", function()
	local C = M3.axis_angle({ 0, 0.6, 0.8 }, 0.7)
	local fistS, fistG = { 1, 2, 3 }, { -4, 0.5, 2 }
	local ofs = GP.fist_ofs(fistS, C, fistG)
	local p = M3.apply(C, fistG)
	check.near(p[1] + ofs[1], 1, 1e-9) check.near(p[2] + ofs[2], 2, 1e-9) check.near(p[3] + ofs[3], 3, 1e-9)
end)

check.run("HAND_K: Sora's finger line (+y) and knuckle line (+z) land on GMod's (+x, +z right / -z left)", function()
	local function ap(K, v) return M3.apply(K, v) end
	local a = ap(GP.HAND_K.b172, { 0, 1, 0 })
	check.near(a[1], 1, 1e-9)
	local c = ap(GP.HAND_K.b172, { 0, 0, 1 })
	check.near(c[3], 1, 1e-9)
	local l = ap(GP.HAND_K.b080, { 0, 0, 1 })
	check.near(l[3], -1, 1e-9)
	near_m(M3.mul(GP.HAND_K.b080, M3.tr(GP.HAND_K.b080)), M3.I(), 1e-9)
end)

check.run("joint_angle: straight 180, right angle 90", function()
	check.near(GP.joint_angle({ 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }), 180, 1e-9)
	check.near(GP.joint_angle({ 0, 0, 0 }, { 1, 0, 0 }, { 1, 1, 0 }), 90, 1e-9)
end)

-- ---------- fix round 1: FK rig, arm alignment, reach, cup, kick, LOD, dormant ----------
local function ok_(c, msg) check.eq(c, true, msg) end
-- a small chain: root (fixed) -> sh -> el -> wr, plus a sibling of sh
local function rig3()
	local Rz = M3.axis_angle(Z, math.rad(20))
	return GP.fk_new({
		{ id = 1, R = Rz, p = { 0, 0, 50 } },
		{ id = 2, parent = 1, R = Rz, p = { 0, -5, 50 } },             -- shoulder
		{ id = 3, parent = 2, R = M3.mul(Rz, M3.axis_angle(X, 0.3)), p = { 0, -5, 40 } }, -- elbow, upper 10
		{ id = 4, parent = 3, R = Rz, p = { 0, -5, 31 } },            -- wrist, forearm 9
		{ id = 5, parent = 1, R = Rz, p = { 0, 5, 50 } },
	})
end

check.run("fk: unchanged rig reproduces the plain frame", function()
	local r = rig3()
	near_m(GP.fk_R(r, 3), M3.mul(M3.axis_angle(Z, math.rad(20)), M3.axis_angle(X, 0.3)), 1e-9)
	check.near(len(sub(GP.fk_p(r, 4), { 0, -5, 31 })), 0, 1e-9)
end)

check.run("fk: turn_world on a parent carries the children (world = P L m, child p = pp + P o)", function()
	local r = rig3()
	local Q = M3.axis_angle(X, math.rad(90))
	GP.fk_turn(r, 2, Q)
	-- shoulder turned 90 about world x at (0,-5,50): offsets (0,0,-10) -> (0,10,0), (0,0,-19) -> (0,19,0)
	check.near(len(sub(GP.fk_p(r, 3), { 0, 5, 50 })), 0, 1e-9)
	check.near(len(sub(GP.fk_p(r, 4), { 0, 14, 50 })), 0, 1e-9)
	near_m(GP.fk_R(r, 4), M3.mul(Q, M3.axis_angle(Z, math.rad(20))), 1e-9)
	-- the sibling is untouched
	check.near(len(sub(GP.fk_p(r, 5), { 0, 5, 50 })), 0, 1e-9)
	-- the manipulation is the bone-local one GP.turn_world gives
	near_m(GP.fk_manip(r, 2), GP.turn_world(M3.I(), M3.axis_angle(Z, math.rad(20)), Q), 1e-9)
	check.eq(GP.fk_manip(r, 3), nil)
end)

check.run("fk: set world rotation, then a parent turn keeps it relative", function()
	local r = rig3()
	local W = M3.axis_angle({ 0, 0.6, 0.8 }, 1.0)
	GP.fk_set(r, 4, W)
	near_m(GP.fk_R(r, 4), W, 1e-9)
	local Q = M3.axis_angle(Z, 0.5)
	GP.fk_turn(r, 2, Q)
	near_m(GP.fk_R(r, 4), M3.mul(Q, W), 1e-9)
end)

check.run("fk_ik: wrist reaches a goal in range, bone lengths kept", function()
	local r = rig3()
	local miss = GP.fk_ik(r, 2, 3, 4, { 8, -5, 40 })
	check.near(miss, 0, 1e-9)
	check.near(len(sub(GP.fk_p(r, 4), { 8, -5, 40 })), 0, 1e-6)
	check.near(len(sub(GP.fk_p(r, 3), GP.fk_p(r, 2))), 10, 1e-6)
	check.near(len(sub(GP.fk_p(r, 4), GP.fk_p(r, 3))), 9, 1e-6)
end)

check.run("arm_align: forearm within max of the hand line, wrist as near the goal as the arm allows", function()
	local r = rig3()
	local W = M3.I() -- hand along (aloc {1,0,0}) = world +x: forward
	local d = { 1, 0, 0 }
	local goal = { 12, -5, 45 }
	local shift, bend = GP.arm_align(r, 2, 3, 4, goal, W, { 1, 0, 0 }, 15)
	ok_(bend <= 15 + 1e-6, "bend " .. bend)
	local f = sub(GP.fk_p(r, 4), GP.fk_p(r, 3))
	ok_(math.deg(math.acos(dot(f, d) / len(f))) <= 15 + 1e-6)
	check.near(len(sub(GP.fk_p(r, 3), GP.fk_p(r, 2))), 10, 1e-6)
	check.near(shift, len(sub(GP.fk_p(r, 4), goal)), 1e-6)
	near_m(GP.fk_R(r, 4), W, 1e-9)
	-- a goal the straight IK already reaches with a small bend: reached exactly
	local r2 = rig3()
	local s2, b2 = GP.arm_align(r2, 2, 3, 4, { 8, -5, 40 }, W, { 1, 0, 0 }, 90)
	check.near(s2, 0, 1e-6)
	ok_(b2 <= 90)
end)

check.run("reach_shift: moves the goal toward the shoulder just enough", function()
	local v = GP.reach_shift({ 0, 0, 0 }, { 30, 0, 0 }, 20, 0.9)
	check.near(v[1], -12, 1e-9)
	local z = GP.reach_shift({ 0, 0, 0 }, { 10, 0, 0 }, 20, 0.9)
	check.near(len(z), 0, 1e-12)
end)

check.run("cup_goal: under and left of the right fist (aim yaw 0: left = +y)", function()
	local g = GP.cup_goal({ 10, 0, 40 }, 0, 2, 1)
	check.near(g[1], 10, 1e-9) check.near(g[2], 1, 1e-9) check.near(g[3], 38, 1e-9)
	local g2 = GP.cup_goal({ 0, 0, 0 }, 90, 0, 1) -- aim +y: left = -x
	check.near(g2[1], -1, 1e-9) check.near(g2[2], 0, 1e-9)
end)

check.run("kick: rises fast, decays to 0 by RISE + DECAY, never negative", function()
	check.near(GP.kick(0, 2), 0, 1e-9)
	check.near(GP.kick(GP.KICK_RISE, 2), 2, 1e-9)
	ok_(GP.kick(GP.KICK_RISE + GP.KICK_DECAY / 2, 2) < 2)
	check.near(GP.kick(GP.KICK_RISE + GP.KICK_DECAY, 2), 0, 1e-9)
	check.eq(GP.kick(5, 2), 0)
	check.eq(GP.kick(-1, 2), 0)
	ok_(GP.KICK_RISE + GP.KICK_DECAY >= 0.1 and GP.KICK_RISE + GP.KICK_DECAY <= 0.15)
end)

check.run("kick_size: per hold type, class overrides, physgun 0", function()
	ok_(GP.kick_size("weapon_pistol", "pistol") > 0)
	ok_(GP.kick_size("weapon_shotgun", "shotgun") > GP.kick_size("weapon_smg1", "smg"))
	check.eq(GP.kick_size("weapon_physgun", "physgun"), 0)
	check.eq(GP.kick_size("x", "nope"), 0)
end)

check.run("lod_interval: local every frame, others near 30 Hz, far slower, beyond the limit none", function()
	check.eq(GP.lod_interval(5000, true), 0)
	check.near(GP.lod_interval(100, false), 1 / 30, 1e-12, "fix round 3: others near at 30 Hz")
	local a, b = GP.lod_interval(1500, false), GP.lod_interval(3500, false)
	ok_(a > 0 and b > a)
	check.eq(GP.lod_interval(1e6, false), nil)
end)

check.run("lod_interval: fix round 4: a moving Sora within LOD_MOVING_FULL (GUESS 300 u) every frame; idle / beyond 30 Hz", function()
	check.eq(GP.LOD_MOVING_FULL, 300)
	check.eq(GP.lod_interval(100, false, true), 0, "running near")
	check.eq(GP.lod_interval(300, false, true), 0, "at the limit")
	check.near(GP.lod_interval(301, false, true), 1 / 30, 1e-12, "running beyond")
	check.near(GP.lod_interval(100, false, false), 1 / 30, 1e-12, "idle near")
	check.near(GP.lod_interval(1500, false, true), GP.lod_interval(1500, false, false), 1e-12, "far: by distance only")
end)

check.run("budget (final review m4): at most POSE_FULL_MAX (GUESS 4) others every frame, nearest first; local always", function()
	check.eq(GP.POSE_FULL_MAX, 4)
	local r = GP.remote_ranks({ a = 300, b = 50, c = 120, d = 50.5, e = 900, f = 200 })
	check.eq(r.b, 1) check.eq(r.d, 2) check.eq(r.c, 3) check.eq(r.f, 4) check.eq(r.a, 5) check.eq(r.e, 6)
	check.eq(GP.budget_interval(0, 4, 4), 0, "4th nearest: every frame")
	check.near(GP.budget_interval(0, 5, 4), 1 / 30, 1e-12, "5th: 30 Hz")
	check.eq(GP.budget_interval(0, nil, 4), 0, "local player")
	check.near(GP.budget_interval(1 / 30, 9, 4), 1 / 30, 1e-12, "already slower: unchanged")
	check.eq(GP.budget_interval(nil, 9, 4), nil, "beyond the LOD limit: unchanged")
end)

check.run("budget (re-review m4): only Soras due for an every-frame pose take cap slots", function()
	-- 4 idle Soras at 50 u (30 Hz anyway) and a runner at 100 u: the runner is rank 1, not 5
	local d = { i1 = 50, i2 = 50.1, i3 = 50.2, i4 = 50.3, run = 100 }
	local full = { run = true }
	local r = GP.remote_ranks(d, full)
	check.eq(r.run, 1)
	check.eq(r.i1, nil) check.eq(r.i4, nil)
	check.eq(GP.budget_interval(0, r.run, 4), 0, "the runner stays every frame")
	-- no set given: everyone ranked (the old behaviour; kh2sora_dbg_wp_lodoff)
	r = GP.remote_ranks(d)
	check.eq(r.run, 5)
	-- full_due: the same rule as lod_interval == 0 for a remote Sora
	check.eq(GP.full_due(100, true), true)
	check.eq(GP.full_due(100, false), false, "idle near: 30 Hz")
	check.eq(GP.full_due(301, true), false, "running beyond LOD_MOVING_FULL")
	check.eq(GP.full_due(5000, false, true), true, "LOD off: everyone every frame")
end)

check.run("err_backoff (re-review m10): a repeating pose error waits longer each time, capped", function()
	check.eq(GP.err_backoff(1), 0.5)
	check.eq(GP.err_backoff(2), 1)
	check.eq(GP.err_backoff(3), 2)
	check.eq(GP.err_backoff(6), 10, "capped at ERR_BACKOFF_MAX")
	check.eq(GP.err_backoff(50), 10)
	check.eq(GP.err_backoff(0), 0.5, "0 / nil count as the first")
	check.eq(GP.err_backoff(nil), 0.5)
end)

check.run("leave_why: dormant (left the PVS) stops the pose", function()
	local f = { feature = true, active = true, alive = true, kind = "gun", engine = false, dormant = true }
	check.eq(GP.leave_why(f), "dormant")
	f.dormant = false
	check.eq(GP.leave_why(f), nil)
end)

-- ---------- follow-up (wish: smg left hand): palm centre, palm-to-mesh distance ----------
check.run("tri_nearest: face, edge and corner regions; nearest of several", function()
	local T = { { { 0, 0, 0 }, { 4, 0, 0 }, { 0, 4, 0 } } }
	local d, q = GP.tri_nearest({ 1, 1, 3 }, T)
	check.near(d, 3, 1e-9) check.near(q[1], 1, 1e-9) check.near(q[2], 1, 1e-9) check.near(q[3], 0, 1e-9)
	d = GP.tri_nearest({ 2, -2, 0 }, T) -- below the x edge
	check.near(d, 2, 1e-9)
	d = GP.tri_nearest({ -3, -4, 0 }, T) -- past the corner at the origin
	check.near(d, 5, 1e-9)
	d = GP.tri_nearest({ 3, 3, 0 }, T) -- past the hypotenuse
	check.near(d, math.sqrt(2), 1e-9)
	T[2] = { { 0, 0, 1 }, { 4, 0, 1 }, { 0, 4, 1 } }
	d = GP.tri_nearest({ 1, 1, 3 }, T)
	check.near(d, 2, 1e-9)
	check.eq(GP.tri_nearest({ 0, 0, 0 }, {}), nil)
end)

check.run("palm_local: halfway to the knuckles, gap toward the curled fingers", function()
	-- hand along +y, knuckles at y 4, the fist (curled fingers) toward +x
	local p, n = GP.palm_local({ 0, 4, 0 }, { 1.5, 3.5, 0 }, 0.5)
	check.near(p[1], 0.5, 1e-9) check.near(p[2], 2, 1e-9) check.near(p[3], 0, 1e-9)
	check.near(n[1], 1, 1e-9)
end)

check.run("cup_frame: fingers across to the right and up, palm facing back and up; follows the aim pitch", function()
	local a, n, f = GP.cup_frame(0, 0) -- aim +x, level
	check.near(f[1], 1, 1e-9)
	ok_(a[2] < -0.5, "fingers point right (-y)") ok_(a[3] > 0, "and up")
	ok_(n[1] < 0 and n[3] > 0, "palm faces back and up")
	check.near(dot(a, n), 0, 1e-9) check.near(len(a), 1, 1e-9) check.near(len(n), 1, 1e-9)
	local _, _, f2 = GP.cup_frame(90, 30) -- aim +y, 30 deg down
	check.near(f2[2], math.cos(math.rad(30)), 1e-9) check.near(f2[3], -0.5, 1e-9)
end)

check.run("aim_dir: matches cup_frame's forward", function()
	local _, _, f = GP.cup_frame(90, 30)
	local g = GP.aim_dir(90, 30)
	for i = 1, 3 do check.near(g[i], f[i], 1e-12) end
end)

check.run("cover (round 2): right points covered only by left points in front of them, within r across the aim", function()
	local I = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
	local f = { 1, 0, 0 }
	local R = { { 0, 0, 0 }, { 0, 2, 0 } }
	check.eq(GP.cover(R, { 0, 0, 0 }, I, { { 1, 0.5, 0 } }, { 0, 0, 0 }, I, f, 1), 0.5) -- in front, 0.5 across: 1 of 2
	check.eq(GP.cover(R, { 0, 0, 0 }, I, { { -1, 0, 0 } }, { 0, 0, 0 }, I, f, 1), 0) -- behind: none
	check.eq(GP.cover(R, { 0, 0, 0 }, I, { { 1, 1, 0 } }, { 0, 0, 0 }, I, f, 1), 1) -- between both, 1 across each
	check.eq(GP.cover(R, { 0, 0, 0 }, I, { { 0, 0, 0 } }, { 2, 0, 0 }, I, f, 1), 0.5) -- placed by pL
	check.eq(GP.cover({}, { 0, 0, 0 }, I, { { 1, 0, 0 } }, { 0, 0, 0 }, I, f, 1), -1)
	check.eq(GP.cover(nil, { 0, 0, 0 }, I, nil, { 0, 0, 0 }, I, f, 1), -1)
end)

-- weapons T11 arm follow-up (wish "Arms forward, elbow down")
check.run("ik2 pole: the elbow bends toward the pole, the wrist still reaches", function()
	local s, e, w = { 0, 0, 0 }, { 5, 0, 5 }, { 10, 0, 0 } -- elbow currently up
	local goal = { 12, 0, 0 }
	local E, T, miss = GP.ik2(s, e, w, goal, { 0, 0, -1 })
	check.eq(E[3] < -1, true, "elbow down with a down pole")
	check.near(len(sub(E, s)), len(sub(e, s)), 1e-9, "upper arm length kept")
	check.near(len(sub(T, goal)), 0, 1e-6, "wrist on the goal")
	check.eq(miss, 0)
	local E2 = GP.ik2(s, e, w, goal) -- no pole: keeps the current (up) plane
	check.eq(E2[3] > 1, true, "elbow up without a pole")
end)

check.run("cup_pole: unit, down, inward (aim right side) and a little forward", function()
	local p = GP.cup_pole(90) -- aim +y: right = +x
	check.near(len(p), 1, 1e-9)
	check.eq(p[3] < -0.8, true, "mostly down")
	check.eq(p[1] > 0.2, true, "inward = toward the aim's right for the left arm")
	check.eq(p[2] > 0, true, "slightly forward")
end)

check.run("cup_measures: forward, elbow below wrist, outward, forearm pitch", function()
	-- aim +x (yaw 0): forward = +x, right = -y, left = +y
	local m = GP.cup_measures({ 0, 0, 0 }, { 0, 6, 0 }, { 4, 7, -8 }, { 12, 2, -2 }, { 14, 0, 0 }, 0)
	check.near(m.gfwd, 14, 1e-9)
	check.near(m.lez, 6, 1e-9) -- wrist 6 u above the elbow
	check.near(m.lout, 1, 1e-9) -- elbow 1 u further left than the shoulder
	check.near(m.lfp, math.deg(math.asin(6 / math.sqrt(64 + 25 + 36))), 1e-9)
end)

-- weapons T11 arm follow-up 2 (wish: "as natural as possible holding the gun")
local function arm_rig(sh, el, wr, Rsh, Rel, Rwr)
	return GP.fk_new({ { id = 1, R = Rsh, p = sh }, { id = 2, parent = 1, R = Rel, p = el },
		{ id = 3, parent = 2, R = Rwr, p = wr } })
end
local function nat_pts(rig, chest)
	return { sh = GP.fk_p(rig, 1), el = GP.fk_p(rig, 2), wr = GP.fk_p(rig, 3), Ru = GP.fk_R(rig, 1), Rf = GP.fk_R(rig, 2),
		Rh = GP.fk_R(rig, 3), chest = chest or { 0, 0, 0 }, Rc = M3.I(), spine = { 0, 6, -20 }, neck = { 0, 6, 0 } }
end

check.run("about: signed angle about an axis", function()
	check.near(GP.about({ 1, 0, 0 }, { 0, 1, 0 }, Z), 90, 1e-9)
	check.near(GP.about({ 1, 0, 0 }, { 0, -1, 0 }, Z), -90, 1e-9)
	check.near(GP.about({ 1, 0, 5 }, { 1, 0, -3 }, Z), 0, 1e-9) -- parts along the axis ignored
	-- axis_angle turns the same way
	local v = M3.apply(M3.axis_angle(Z, math.rad(40)), { 1, 0, 0 })
	check.near(GP.about({ 1, 0, 0 }, v, Z), 40, 1e-9)
end)

check.run("arm_nat: rest = now gives no twist / hinge error / lift; bend, ez, out, clr", function()
	-- aim yaw 0 (+x forward, right = -y); a right arm (side 1) at y = 0, the torso axis at y = 6
	local rig = arm_rig({ 0, 0, 0 }, { 2, -1, -8 }, { 10, -1, -6 }, M3.I(), M3.I(), M3.I())
	local P = nat_pts(rig)
	local m = GP.arm_nat(P, P, 0, 1)
	check.near(m.twist, 0, 1e-6, "twist")
	check.near(m.uhinge, 0, 1e-6, "uhinge")
	check.near(m.fhinge, 0, 1e-6, "fhinge")
	check.near(m.lift, 0, 1e-9, "lift")
	check.eq(m.clr > 1, true, "his own hanging arm is outside the torso")
	check.eq(m.ez > 3, true, "elbow well below the shoulder -> wrist line")
	check.near(m.out, 1, 1e-9, "elbow 1 u right of the shoulder = outward for the right arm")
	check.near(m.bend, 180 - GP.joint_angle(P.sh, P.el, P.wr), 1e-9)
	local mL = GP.arm_nat(P, P, 0, -1)
	check.near(mL.out, -1, 1e-9, "the same point is inward for a left arm")
end)

check.run("arm_nat: a hand rolled about the forearm shows as twist; a rolled upper arm as uhinge", function()
	local rig = arm_rig({ 0, 0, 0 }, { 2, -1, -8 }, { 10, -1, -6 }, M3.I(), M3.I(), M3.I())
	local P0 = nat_pts(rig)
	local f = sub(P0.wr, P0.el)
	f = { f[1] / len(f), f[2] / len(f), f[3] / len(f) }
	GP.fk_turn(rig, 3, M3.axis_angle(f, math.rad(50)))
	local m = GP.arm_nat(nat_pts(rig), P0, 0, 1)
	check.near(m.twist, 50, 1e-6, "hand roll 50")
	-- roll the upper arm 40 deg about itself, then put the wrist back by the forearm: the bend plane is the same, the
	-- bone's hinge axis is not
	local rig2 = arm_rig({ 0, 0, 0 }, { 2, -1, -8 }, { 10, -1, -6 }, M3.I(), M3.I(), M3.I())
	local u = P0.el
	u = { u[1] / len(u), u[2] / len(u), u[3] / len(u) }
	GP.fk_turn(rig2, 1, M3.axis_angle(u, math.rad(40)))
	local E2, W2 = GP.fk_p(rig2, 2), GP.fk_p(rig2, 3)
	GP.fk_turn(rig2, 2, M3.from_to(sub(W2, E2), sub(P0.wr, E2)))
	local m2 = GP.arm_nat(nat_pts(rig2), P0, 0, 1)
	check.near(m2.uhinge, -40, 1e-6, "upper arm rolled 40: hinge 40 off")
	-- roll_hinge puts it back, the elbow and wrist stay
	local ang = GP.roll_hinge(rig2, 1, 2, 3, GP.hinge_local(P0.sh, P0.el, P0.wr, P0.Ru), M3.I())
	check.near(ang, -40, 1e-6)
	local P3 = nat_pts(rig2)
	check.near(len(sub(P3.wr, P0.wr)), 0, 1e-6, "wrist kept")
	check.near(len(sub(P3.el, P0.el)), 0, 1e-6, "elbow kept")
	local m3 = GP.arm_nat(P3, P0, 0, 1)
	check.near(m3.uhinge, 0, 1e-6, "hinge back")
	check.near(m3.twist, 0, 1e-6, "hand world kept (I): no twist")
end)

check.run("roll_fore: the forearm turns about itself toward its hinge, the wrist stays", function()
	local rig = arm_rig({ 0, 0, 0 }, { 2, -1, -8 }, { 10, -1, -6 }, M3.I(), M3.I(), M3.I())
	local P0 = nat_pts(rig)
	local f = sub(P0.wr, P0.el)
	f = { f[1] / len(f), f[2] / len(f), f[3] / len(f) }
	GP.fk_turn(rig, 2, M3.axis_angle(f, math.rad(-60)))
	GP.fk_set(rig, 3, M3.I())
	check.near(GP.arm_nat(nat_pts(rig), P0, 0, 1).fhinge, 60, 1e-6, "forearm rolled -60")
	local a = GP.roll_fore(rig, 1, 2, 3, GP.hinge_local(P0.sh, P0.el, P0.wr, P0.Rf), M3.I(), 0.5)
	check.near(a, 30, 1e-6, "half of it")
	local P1 = nat_pts(rig)
	check.near(len(sub(P1.wr, P0.wr)), 0, 1e-6, "wrist kept")
	check.near(GP.arm_nat(P1, P0, 0, 1).fhinge, 30, 1e-6)
end)

check.run("arms_apart / clr: crossing arms are close; an elbow inside the torso is clr < 1", function()
	local L = { sh = { 0, 10, 0 }, el = { 4, 4, -6 }, wr = { 10, -4, -2 } }
	local R = { sh = { 0, 0, 0 }, el = { 4, 6, -6 }, wr = { 10, 14, -2 } }
	check.eq(GP.arms_apart(L, R) < 1, true, "crossed")
	local R2 = { sh = { 0, 0, 0 }, el = { 4, -2, -6 }, wr = { 10, 2, -2 } }
	local L2 = { sh = { 0, 12, 0 }, el = { 4, 14, -6 }, wr = { 10, 10, -2 } }
	check.near(GP.arms_apart(L2, R2), 10, 1e-6, "the forearms at 75 %: y 1 and 11")
	local rig = arm_rig({ 0, 0, 0 }, { 2, -1, -8 }, { 10, -1, -6 }, M3.I(), M3.I(), M3.I())
	local P0 = nat_pts(rig)
	local P1 = nat_pts(rig)
	P1.el = { 2, 4, -8 } -- elbow and upper arm 5 u nearer the torso axis (y 6)
	P1.sh = { 0, 5, 0 }
	check.eq(GP.arm_nat(P1, P0, 0, 1).clr < 1, true, "into the torso")
end)

check.run("nat_fails: the user's handgun limits", function()
	local good = { bend = 35, ez = 2, out = 0, twist = 10, uhinge = 5, fhinge = -5, lift = 0, clr = 1.5 }
	check.eq(#GP.nat_fails(good, good, 5, 10, 20, GP.NAT_LIM.handgun), 0, "natural")
	local bad = { bend = 80, ez = -1, out = 6, twist = 70, uhinge = 50, fhinge = nil, lift = 2, clr = 0.6 }
	local f = GP.nat_fails(bad, good, 1, 20, 30, GP.NAT_LIM.handgun)
	check.eq(table.concat(f, " "), "R.bend=80 R.ez=-1.0 R.out=6.0 R.twist=70 R.uhinge=50 R.lift=2.0 R.clr=0.60 R.wrist=20 L.wrist=30 apart=1.0")
end)

check.run("iso_goal: on the aim line from between the shoulders, the right arm bent bend_deg", function()
	local rsh, lsh = { 0, -5, 0 }, { 0, 5, 0 }
	local g, t = GP.iso_goal(rsh, lsh, 0, 0, 8, 7, 30, 2, 1)
	check.near(g[2], 0, 1e-9, "centred (inset 1)")
	check.near(g[3], -2, 1e-9, "drop")
	check.eq(t > 0, true)
	local d = math.sqrt(64 + 49 - 2 * 56 * math.cos(math.rad(150)))
	check.near(len(sub(g, rsh)), d, 1e-9, "right shoulder distance for a 30 deg bend")
end)

check.run("hand_about_grip: the along axis turns toward t about the grip axis only, clamped", function()
	-- W = I: along y, grip axis z; t = x: a -90 deg turn about z
	local W2, a = GP.hand_about_grip(M3.I(), { 0, 1, 0 }, { 0, 0, 1 }, { 1, 0, 0 }, 90)
	check.near(a, -90, 1e-9)
	local y = M3.apply(W2, { 0, 1, 0 })
	check.near(y[1], 1, 1e-9, "along now x")
	local z = M3.apply(W2, { 0, 0, 1 })
	check.near(z[3], 1, 1e-9, "grip axis kept")
	local _, a2 = GP.hand_about_grip(M3.I(), { 0, 1, 0 }, { 0, 0, 1 }, { 1, 0, 0 }, 30)
	check.near(a2, -30, 1e-9, "clamped")
	-- t partly along the grip axis: only its perpendicular part is reached
	local W3 = GP.hand_about_grip(M3.I(), { 0, 1, 0 }, { 0, 0, 1 }, { 1, 0, 1 }, 90)
	check.near(M3.apply(W3, { 0, 1, 0 })[1], 1, 1e-9)
end)

check.run("arm_pole: down, out to the arm's side, forward", function()
	local p = GP.arm_pole(90, 1, 0.2, 0.1) -- aim +y: right = +x
	check.near(len(p), 1, 1e-9)
	check.eq(p[3] < -0.9 and p[1] > 0.1 and p[2] > 0, true)
	check.eq(GP.arm_pole(90, -1, 0.2, 0)[1] < -0.1, true, "left arm: out = -x")
end)

check.run("orthonormal / fk_new: a scaled bone matrix is made a rotation (repeated turns keep the bone lengths)", function()
	local R = M3.axis_angle({ 0, 0.6, 0.8 }, 0.9)
	local S = {}
	for i = 1, 3 do S[i] = { R[i][1] * 1.02, R[i][2] * 0.99, R[i][3] * 1.01 } end
	local O = GP.orthonormal(S)
	near_m(M3.mul(O, M3.tr(O)), M3.I(), 1e-12, "O O^T")
	local rig = GP.fk_new({ { id = 1, R = S, p = { 0, 0, 0 } }, { id = 2, parent = 1, R = S, p = { 0, 0, -9 } },
		{ id = 3, parent = 2, R = S, p = { 8, 0, -9 } } })
	for i = 1, 50 do
		GP.fk_ik(rig, 1, 2, 3, { 6 + i % 5, 3, -8 }, { 0, 0, -1 })
		GP.fk_set(rig, 3, S)
	end
	check.near(len(sub(GP.fk_p(rig, 3), GP.fk_p(rig, 2))), 8, 1e-6, "forearm length")
	check.near(len(sub(GP.fk_p(rig, 2), GP.fk_p(rig, 1))), 9, 1e-6, "upper arm length")
end)

check.run("square_yaw: the shoulder line turned square across the aim", function()
	check.near(GP.square_yaw({ 0, 1, 0 }, 0), 0, 1e-9, "already square: left = +y for aim +x")
	check.near(GP.square_yaw({ -1, 1, 0 }, 0), -45, 1e-9, "bladed: left shoulder back 45 deg -> turn -45")
	check.near(GP.square_yaw({ -1, -1, 0 }, 90), -45, 1e-9, "aim +y: left = -x; the line at -135 deg turns -45 across the wrap")
end)

check.run("roll_split: a 60 deg hand roll is shared 30 / 30 by the wrist and the elbow, the wrist stays", function()
	local rig = arm_rig({ 0, 0, 0 }, { 2, -1, -8 }, { 10, -1, -6 }, M3.I(), M3.I(), M3.I())
	local P0 = nat_pts(rig)
	local f = sub(P0.wr, P0.el)
	f = { f[1] / len(f), f[2] / len(f), f[3] / len(f) }
	local W = M3.axis_angle(f, math.rad(60))
	GP.fk_set(rig, 3, W)
	local t0, f0 = GP.fore_twists(rig, 1, 2, 3, P0)
	check.near(t0, 60, 1e-6)
	check.near(f0, 0, 1e-6)
	local x = GP.roll_split(rig, 1, 2, 3, P0, W)
	local t1, f1 = GP.fore_twists(rig, 1, 2, 3, P0)
	check.near(math.abs(x), 30, 1e-6)
	check.near(math.abs(t1), 30, 1e-6, "wrist half")
	check.near(math.abs(f1), 30, 1e-6, "elbow half")
	check.near(len(sub(GP.fk_p(rig, 3), P0.wr)), 0, 1e-9, "wrist kept")
	-- fix round 3: the slope from this call reused on a fresh 40 deg roll gives the same split as a probe
	local _, sl = GP.roll_split(rig, 1, 2, 3, P0, W)
	local rig2 = arm_rig({ 0, 0, 0 }, { 2, -1, -8 }, { 10, -1, -6 }, M3.I(), M3.I(), M3.I())
	local W2 = M3.axis_angle(f, math.rad(40))
	GP.fk_set(rig2, 3, W2)
	local x2 = GP.roll_split(rig2, 1, 2, 3, P0, W2, sl)
	check.near(math.abs(x2), 20, 1e-6, "cached slope")
	check.near(math.abs(GP.fore_twists(rig2, 1, 2, 3, P0)), 20, 1e-6)
end)

check.run("split_twist: the wrist roll roll_split would leave, without the split (fix round 3)", function()
	local rig = arm_rig({ 0, 0, 0 }, { 2, -1, -8 }, { 10, -1, -6 }, M3.I(), M3.I(), M3.I())
	local P0 = nat_pts(rig)
	local f = sub(P0.wr, P0.el)
	f = { f[1] / len(f), f[2] / len(f), f[3] / len(f) }
	local W = M3.axis_angle(f, math.rad(50))
	GP.fk_set(rig, 3, W)
	local est = GP.split_twist(rig, 1, 2, 3, P0)
	GP.roll_split(rig, 1, 2, 3, P0, W)
	local t1 = GP.fore_twists(rig, 1, 2, 3, P0)
	check.near(math.abs(est), math.abs(t1), 1e-6)
	check.near(math.abs(est), 25, 1e-6)
end)

check.run("reach_of: straight = l1 + l2, 90 deg = hypotenuse", function()
	check.near(GP.reach_of(3, 4, 0), 7, 1e-9)
	check.near(GP.reach_of(3, 4, 90), 5, 1e-9)
end)

check.run("arm_to_chest / arm_from_chest: round trip, and it follows a turned chest", function()
	local Rc = M3.axis_angle({ 0, 0, 1 }, 0.5)
	local P = { sh = { 1, 2, 3 }, el = { 2, 2, -5 }, wr = { 9, 1, -3 }, spine = { 0, 0, -20 }, neck = { 0, 0, 0 },
		Ru = M3.axis_angle({ 1, 0, 0 }, 0.3), Rf = M3.I(), Rh = M3.axis_angle({ 0, 1, 0 }, 0.2), chest = { 0, 0, -5 }, Rc = Rc }
	local B = GP.arm_from_chest(GP.arm_to_chest(P), P.chest, P.Rc)
	check.near(len(sub(B.wr, P.wr)), 0, 1e-9)
	near_m(B.Ru, P.Ru, 1e-9, "Ru")
	local Q = M3.axis_angle({ 0, 0, 1 }, 0.4)
	local C = GP.arm_from_chest(GP.arm_to_chest(P), { 5, 0, -5 }, M3.mul(Q, Rc))
	check.near(len(sub(C.el, C.sh)), len(sub(P.el, P.sh)), 1e-9, "rigid")
	check.near(len(sub(C.chest, { 5, 0, -5 })), 0, 1e-9)
end)

check.run("pole_penalty: zero for a natural arm, grows into the torso / flared / tucked / elbow up", function()
	check.near(GP.pole_penalty({ clr = 1.2, out = 0, ez = 1 }, 3), 0, 1e-9)
	check.near(GP.pole_penalty({ clr = 0.8, out = 5, ez = -1 }, 3), 10 + 10 + 2, 1e-9)
	check.near(GP.pole_penalty({ clr = 1, out = -5, ez = 0 }, 3), 4, 1e-9)
end)

-- fix round 2 (re-review I-A): incremental elbow-pole search
check.run("pole_cands: full range cold, last angle +- one step warm, clamped", function()
	local full = GP.pole_cands(nil)
	check.eq(#full, 9, "-60..60 step 15")
	check.eq(full[1], -60); check.eq(full[9], 60)
	local w = GP.pole_cands(15)
	check.eq(#w, 3); check.eq(w[1], 0); check.eq(w[2], 15); check.eq(w[3], 30)
	local e = GP.pole_cands(60)
	check.eq(#e, 2, "edge: 45, 60"); check.eq(e[1], 45); check.eq(e[2], 60)
end)
check.run("arm_warm: same key and a small aim change only", function()
	local w = { key = "a", yaw = 170, pitch = 0 }
	check.eq(GP.arm_warm(nil, "a", 170, 0), false)
	check.eq(GP.arm_warm(w, "b", 170, 0), false, "hold / weapon change")
	check.eq(GP.arm_warm(w, "a", -175, 5), true, "15 deg across the wrap")
	check.eq(GP.arm_warm(w, "a", 150, 0), false, "aim jump")
	check.eq(GP.arm_warm(w, "a", 170, 20), false, "pitch jump")
end)

-- fix round 3 (re-review 2 I-1): pole hysteresis and blend
check.run("pole_pick: lowest cost, but the seed kept unless the gain is clear", function()
	check.eq(GP.pole_pick({ -15, 0, 15 }, { 5, 4, 6 }, nil), 0)
	check.eq(GP.pole_pick({ 0, 15 }, { 4.0, 3.5 }, 0, 1), 0, "0.5 better: keep")
	check.eq(GP.pole_pick({ 0, 15 }, { 4.0, 2.5 }, 0), 0, "default gain GP.POLE_SWITCH_GAIN 2: 1.5 better keeps")
	check.eq(GP.pole_pick({ 0, 15 }, { 4.0, 2.5 }, 0, 1), 15, "1.5 better: switch")
	check.eq(GP.pole_pick({ -60, -45, 0 }, { 1, 9, 9 }, 0, 1), -60, "a full search's clear gain")
end)
check.run("pole_blend: at most POLE_BLEND_DPS x dt, none yet = the target", function()
	check.eq(GP.pole_blend(nil, 30, 0.016), 30)
	local a = GP.pole_blend(0, 120, 1 / 60)
	check.near(a, GP.POLE_BLEND_DPS / 60, 1e-9)
	check.eq(GP.pole_blend(10, 12, 1 / 60), 12)
	check.near(GP.pole_blend(0, -120, 0.1), -GP.POLE_BLEND_DPS * 0.1, 1e-9)
end)
