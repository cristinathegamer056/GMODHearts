-- Tests for core/wepdraw.lua: which kinds GMod's world model is drawn for (in Sora's hand), the hold route per kind,
-- the change / leave tracking that resets every manipulation, the finger grip operations per hand (weapons plan task 6),
-- and the placement error metric of the live check.
local check = require("lib.check")
local M3 = require("kh2sora.core.mat3")
local WD = require("kh2sora.core.wepdraw")

check.run("held kinds: gun / melee / melee_hold / plain draw GMod's model; keyblade and nil stay hidden", function()
	for _, k in ipairs({ "gun", "melee", "melee_hold", "plain" }) do check.eq(WD.held(k), true, k) end
	check.eq(WD.held("keyblade"), false)
	check.eq(WD.held(nil), false)
end)

check.run("hide_wanted: feature 0 (kind nil) and the Keyblade hide; a held kind shows; not animating never hides", function()
	check.eq(WD.hide_wanted(true, nil), true, "feature 0: WeaponKind is nil for any non-Keyblade weapon")
	check.eq(WD.hide_wanted(true, "keyblade"), true)
	check.eq(WD.hide_wanted(true, "gun"), false)
	check.eq(WD.hide_wanted(true, "melee"), false)
	check.eq(WD.hide_wanted(true, "melee_hold"), false)
	check.eq(WD.hide_wanted(true, "plain"), false)
	check.eq(WD.hide_wanted(false, nil), false)
	check.eq(WD.hide_wanted(false, "gun"), false)
end)

check.run("route: melee kinds on the Keyblade line, gun and plain by the gun hold, others none", function()
	check.eq(WD.route("melee"), "melee")
	check.eq(WD.route("melee_hold"), "melee")
	check.eq(WD.route("gun"), "gun")
	check.eq(WD.route("plain"), "gun")
	check.eq(WD.route("keyblade"), nil)
	check.eq(WD.route(nil), nil)
end)

check.run("key: nil unless active and held; changes with kind, class and model", function()
	check.eq(WD.key(false, "gun", "weapon_pistol", "w_pistol.mdl"), nil, "inactive")
	check.eq(WD.key(true, "keyblade", "weapon_kh2_keyblade", ""), nil, "keyblade")
	check.eq(WD.key(true, nil, "weapon_pistol", "w_pistol.mdl"), nil, "feature 0")
	local a = WD.key(true, "gun", "weapon_pistol", "w_pistol.mdl")
	check.eq(type(a), "string")
	check.eq(a == WD.key(true, "gun", "weapon_pistol", "w_pistol.mdl"), true, "stable")
	check.eq(a ~= WD.key(true, "plain", "weapon_pistol", "w_pistol.mdl"), true, "kind")
	check.eq(a ~= WD.key(true, "gun", "weapon_357", "w_pistol.mdl"), true, "class")
	check.eq(a ~= WD.key(true, "gun", "weapon_pistol", "w_357.mdl"), true, "model")
end)

check.run("step: first hold = enter, same key = nothing, other key = change, nil = leave once", function()
	local st = {}
	check.eq(WD.step(st, nil), nil, "never held")
	check.eq(WD.step(st, "a"), "enter")
	check.eq(WD.step(st, "a"), nil)
	check.eq(WD.step(st, "b"), "change")
	check.eq(WD.step(st, nil), "leave")
	check.eq(WD.step(st, nil), nil, "leave only once")
	check.eq(WD.step(st, "b"), "enter", "back again")
end)

local GUN_R = { 6, 36, 38, 40, 35, 14 }
check.run("grip_ops right: 22 bones b179..b200, thumb swing on b179 only, curl about the hand's -z", function()
	local ops, n = WD.grip_ops("R", GUN_R)
	check.eq(n, 22, "bones")
	check.eq(#ops, 23, "ops (one extra swing on the first thumb bone)")
	local byBone = {}
	for _, o in ipairs(ops) do
		byBone[o.bone] = byBone[o.bone] or {}
		table.insert(byBone[o.bone], o)
	end
	check.eq(#byBone.b179, 2)
	check.eq(byBone.b179[1].axis, "y")
	check.eq(byBone.b179[1].sign, -1, "swing about -hy (thumb sign 1)")
	check.eq(byBone.b179[1].deg, 35)
	check.eq(byBone.b179[2].axis, "z")
	check.eq(byBone.b179[2].deg, 14, "thumb curl")
	check.eq(byBone.b184[1].deg, 14)
	check.eq(byBone.b185[1].deg, 6, "index")
	check.eq(byBone.b188[1].deg, 6)
	check.eq(byBone.b189[1].deg, 36, "middle")
	check.eq(byBone.b193[1].deg, 38, "ring")
	check.eq(byBone.b200[1].deg, 40, "pinky")
	check.eq(byBone.b200[1].sign, -1, "curl about -hz (curl sign 1)")
	check.eq(byBone.b201, nil)
	check.eq(WD.HANDS.R.hand, "b172")
end)

check.run("grip_ops left: b087..b108 (zero padded), signs flipped (measured s6: curl -1, thumb -1)", function()
	local ops, n = WD.grip_ops("L", { 30, 32, 34, 36, 24, 12 })
	check.eq(n, 22)
	check.eq(ops[1].bone, "b087")
	check.eq(ops[1].axis, "y")
	check.eq(ops[1].sign, 1)
	check.eq(ops[1].deg, 24)
	local last = ops[#ops]
	check.eq(last.bone, "b108")
	check.eq(last.axis, "z")
	check.eq(last.sign, 1)
	check.eq(last.deg, 36, "pinky")
	check.eq(WD.HANDS.L.hand, "b080")
end)

check.run("grip_ops: no grip (melee: Sora's own Keyblade hand) = no ops; zero degrees skipped", function()
	local ops, n = WD.grip_ops("R", nil)
	check.eq(#ops, 0)
	check.eq(n, 0)
	ops, n = WD.grip_ops("R", { 0, 0, 0, 0, 0, 0 })
	check.eq(#ops, 0)
	check.eq(n, 0)
	ops, n = WD.grip_ops("R", { 0, 0, 0, 10, 0, 0 })
	check.eq(n, 4, "pinky only")
end)

check.run("err: distance and angle between two placements", function()
	local A = { R = M3.I(), t = { 1, 2, 3 } }
	local d, a = WD.err(A, A)
	check.near(d, 0, 1e-12)
	check.near(a, 0, 1e-9)
	local B = { R = M3.axis_angle({ 0, 0, 1 }, math.rad(30)), t = { 1, 2, 7 } }
	d, a = WD.err(A, B)
	check.near(d, 4, 1e-12)
	check.near(a, 30, 1e-9)
end)

-- fix round 1: grips are set (absolute angles from the un-gripped frames), tracked before any bone is touched, and
-- fully reset by clear_grip; the Keyblade part is hidden while another weapon is drawn in his hand.
local Hold = require("kh2sora.core.hold")
local function frames_all(R)
	return function() return R end
end

check.run("grip_angles: one absolute rotation per bone; same input = same result (idempotent, no compounding)", function()
	local f = frames_all(M3.I())
	local A = WD.grip_angles({ R = { 0, 0, 0, 10, 0, 0 } }, f)
	local n = 0
	for b, R in pairs(A) do
		n = n + 1
		local _, a = M3.to_axis_angle(R)
		check.near(math.deg(a), 10, 1e-9, b)
	end
	check.eq(n, 4, "pinky bones only")
	local B = WD.grip_angles({ R = { 0, 0, 0, 10, 0, 0 } }, f)
	for b, R in pairs(A) do
		for i = 1, 3 do for j = 1, 3 do check.near(B[b][i][j], R[i][j], 1e-12, b) end end
	end
end)

check.run("grip_angles: thumb's first bone = swing then curl composed; a missing hand frame gives nil (nothing set)", function()
	local A = WD.grip_angles({ R = { 0, 0, 0, 0, 30, 20 } }, frames_all(M3.I()))
	local expect = M3.mul(M3.axis_angle({ 0, -1, 0 }, math.rad(30)), M3.axis_angle({ 0, 0, -1 }, math.rad(20)))
	for i = 1, 3 do for j = 1, 3 do check.near(A.b179[i][j], expect[i][j], 1e-12, "b179") end end
	local noL = function(b) if b == "b080" then return nil end return M3.I() end
	check.eq(WD.grip_angles({ R = { 5, 5, 5, 5, 5, 5 }, L = { 5, 5, 5, 5, 5, 5 } }, noL), nil, "L hand frame missing")
	check.eq(next(WD.grip_angles({ R = nil, L = nil }, noL)), nil, "melee: nothing to set, no frame needed")
end)

check.run("apply_grip records every bone before setting it; clear_grip resets every recorded bone once", function()
	local set, log = {}, {}
	local tracked = {}
	local function setter(b, R)
		check.eq(tracked[b], true, "tracked before set: " .. b)
		set[b] = R
		log[#log + 1] = b
	end
	local A = WD.grip_angles({ R = { 6, 36, 38, 40, 35, 14 }, L = { 30, 32, 34, 36, 24, 12 } }, frames_all(M3.I()))
	WD.apply_grip(setter, tracked, A)
	check.eq(#log, 44, "22 + 22 bones, each set once")
	local reset = {}
	WD.clear_grip(function(b) reset[#reset + 1] = b end, tracked)
	check.eq(#reset, 44)
	check.eq(next(tracked), nil, "forgotten after the reset")
	WD.clear_grip(function() error("nothing left to reset") end, tracked)
end)

check.run("gun route shortcut: bone_local(H, gun_world(H, C, ofs)) = (C, ofs) for any H (no bone setup needed)", function()
	local H = { R = M3.axis_angle({ 0.6, 0, 0.8 }, 1.1), t = { 10, -20, 30 } }
	local C = M3.axis_angle({ 0, 1, 0 }, 0.7)
	local R, t = Hold.bone_local(H, Hold.gun_world(H, C, { -1.5, 0, 0 }))
	for i = 1, 3 do for j = 1, 3 do check.near(R[i][j], C[i][j], 1e-12) end end
	check.near(t[1], -1.5, 1e-12)
	check.near(t[2], 0, 1e-12)
	check.near(t[3], 0, 1e-12)
end)

check.run("blade_drawn: hidden while a held kind is drawn in his hand (any combat setting); combat rule otherwise", function()
	-- (combat_on, has_keyblade, held)
	check.eq(WD.blade_drawn(false, false, false), true, "combat 0, nothing held: always drawn (phase 2)")
	check.eq(WD.blade_drawn(false, false, true), false, "combat 0, weapons 1, pistol in hand: no second weapon")
	check.eq(WD.blade_drawn(true, true, false), true, "combat 1, Keyblade out")
	check.eq(WD.blade_drawn(true, false, false), false, "combat 1, other weapon (weapons 0)")
	check.eq(WD.blade_drawn(true, false, true), false)
end)

-- T11 follow-up (wish "Draw them in his hand")
check.run("free_rest: long axis forward, up on the index side, the rear third's centre on the fist point", function()
	local mn, mx = { -2, -1, 0 }, { 2, 1, 12 } -- a can: z longest
	local r = WD.free_rest(mn, mx, { 4, -1, -0.5 })
	local M3 = require("kh2sora.core.mat3")
	local fx = M3.apply(r.R, { 1, 0, 0 })
	check.near(fx[3], 1, 1e-9, "R_Hand +x = model +z (longest)")
	local mz = M3.apply(r.R, { 0, 0, -1 })
	check.near(mz[1], 1, 1e-9, "R_Hand -z = model +x when z is longest")
	local T = M3.mul(r.R, M3.tr(r.R))
	for i = 1, 3 do for j = 1, 3 do check.near(T[i][j], i == j and 1 or 0, 1e-9) end end
	local R = r.R
	local det = R[1][1] * (R[2][2] * R[3][3] - R[2][3] * R[3][2]) - R[1][2] * (R[2][1] * R[3][3] - R[2][3] * R[3][1])
		+ R[1][3] * (R[2][1] * R[3][2] - R[2][2] * R[3][1])
	check.near(det, 1, 1e-9, "a rotation (det 1)")
	local g = M3.apply(r.R, { 4, -1, -0.5 })
	check.near(r.t[1] + g[1], 0, 1e-9, "fist on the OBB centre across")
	check.near(r.t[2] + g[2], 0, 1e-9)
	check.near(r.t[3] + g[3], 2, 1e-9, "fist on the rear third's centre: 0 + 12 / 6")
	local r2 = WD.free_rest({ -10, -1, -2 }, { 20, 1, 3 }) -- x longest: identity-like, up = +z on -z of R_Hand
	check.near(M3.apply(r2.R, { 0, 0, -1 })[3], 1, 1e-9)
	check.near(M3.apply(r2.R, { 1, 0, 0 })[1], 1, 1e-9)
end)

-- fix round 2 (re-review m6): a model whose longest axis is y
check.run("free_rest: y longest -> R_Hand +x = model +y, up (+z) on the index side, a proper rotation", function()
	local M3 = require("kh2sora.core.mat3")
	local r = WD.free_rest({ -1, -3, -2 }, { 1, 21, 2 }, { 4, -1, -0.5 })
	local R = r.R
	check.near(M3.apply(R, { 1, 0, 0 })[2], 1, 1e-9, "forward = +y")
	check.near(M3.apply(R, { 0, 0, -1 })[3], 1, 1e-9, "R_Hand -z = model +z")
	local det = R[1][1] * (R[2][2] * R[3][3] - R[2][3] * R[3][2]) - R[1][2] * (R[2][1] * R[3][3] - R[2][3] * R[3][1])
		+ R[1][3] * (R[2][1] * R[3][2] - R[2][2] * R[3][1])
	check.near(det, 1, 1e-9, "det 1")
	local g = M3.apply(R, { 4, -1, -0.5 })
	check.near(r.t[1] + g[1], 0, 1e-9)
	check.near(r.t[2] + g[2], -3 + 24 / 6, 1e-9, "rear third's centre along y")
	check.near(r.t[3] + g[3], 0, 1e-9)
end)
