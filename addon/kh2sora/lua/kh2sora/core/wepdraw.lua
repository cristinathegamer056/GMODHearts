-- Weapon in Sora's hand: pure rules for cl_weapons.lua / sh_anim.lua (weapons plan task 6; tests/test_wepdraw.lua; no
-- GMod globals). Under GMod: local WD = include("kh2sora/core/wepdraw.lua").
--   WD.held(kind) -> bool              GMod's own world model is drawn in his hand (gun / melee / melee_hold / plain)
--   WD.hide_wanted(anim_active, kind)  sh_anim's world-model hide: on while the KH2 animation runs, unless the kind is
--                                      held (kind = KH2Sora.WeaponKind: nil with kh2sora_feature_weapons 0, so feature 0
--                                      hides every weapon as before)
--   WD.route(kind) -> "melee" | "gun" | nil   melee / melee_hold on the Keyblade line; gun / plain by the gun hold
--   WD.key(active, kind, class, model) -> string|nil   what is held (nil = nothing); WD.step(st, key) -> "enter" |
--                                      "change" | "leave" | nil (every manipulation is reset on change / leave)
--   WD.grip_ops(side, g) -> ops, nbones   finger rotations for WK.grip's R / L (6 numbers: index, middle, ring, pinky,
--                                      thumb swing, thumb curl; deg per bone). op = { bone = "bNNN", axis = "y"|"z"
--                                      (the hand bone's own axis), sign = +-1 (world axis = sign x hand axis), deg }
--   WD.grip_angles(grip, frame) -> { bone = 3x3 } | nil ; WD.apply_grip(set, tracked, A) ; WD.clear_grip(reset, tracked)
--   WD.blade_drawn(combat_on, has_keyblade, held) -> bool   the Keyblade part (cl_parts.lua)
--   WD.err(A, B) -> dist, deg          placement error (A, B = { R = 3x3, t = {x, y, z} })
--   WD.free_rest(mn, mx, fistG) -> { R, t }   T11 follow-up (wish "Draw them in his hand"): a stand-in rest R_Hand for
--                                      a world model without that bone, from its OBB (model space): the longest axis
--                                      forward (R_Hand +x, the barrel side of a GMod hand), the model's up (+z, or +x
--                                      when z is longest) along R_Hand -z (the index side), the centre of the rear third
--                                      of the long axis (centred across) on GMod's fist point fistG (R_Hand frame)
--   WD.FIST_G                          GMod's fist point in R_Hand's frame (measured, "WPN fist .. fistG=")
local M3
if include then
	M3 = include("kh2sora/core/mat3.lua")
	assert(M3, "kh2sora: mat3.lua failed to load")
else
	M3 = require("kh2sora.core.mat3")
end

local WD = {}

WD.HELD = { gun = true, melee = true, melee_hold = true, plain = true }

function WD.held(kind)
	return kind ~= nil and WD.HELD[kind] == true
end

function WD.hide_wanted(anim_active, kind)
	return anim_active == true and not WD.held(kind)
end

local ROUTE = { melee = "melee", melee_hold = "melee", gun = "gun", plain = "gun" }
function WD.route(kind)
	return kind ~= nil and ROUTE[kind] or nil
end

function WD.key(active, kind, class, model)
	if not active or not WD.held(kind) then return nil end
	return kind .. "|" .. tostring(class) .. "|" .. tostring(model)
end

function WD.step(st, key)
	local prev = st.key
	if key == prev then return nil end
	st.key = key
	if key == nil then return "leave" end
	if prev == nil then return "enter" end
	return "change"
end

-- Finger bones on the finger part (measured s6 look test, scratch dump / lmap): right hand b172, thumb b179-b184,
-- index b185-b188, middle b189-b192, ring b193-b196, pinky b197-b200; left hand b080, thumb b087-b092, index
-- b093-b096, middle b097-b100, ring b101-b104, pinky b105-b108. Curl = about the hand's -z x curl sign; the thumb's
-- first bone also swings about the hand's -y x thumb sign (left: both signs -1, measured s6). GUESS (look test).
WD.HANDS = {
	R = { hand = "b172", thumb = { 179, 184 }, index = { 185, 188 }, middle = { 189, 192 }, ring = { 193, 196 },
		pinky = { 197, 200 }, curl = 1, thumb_sign = 1 },
	L = { hand = "b080", thumb = { 87, 92 }, index = { 93, 96 }, middle = { 97, 100 }, ring = { 101, 104 },
		pinky = { 105, 108 }, curl = -1, thumb_sign = -1 },
}

function WD.bone(i)
	return string.format("b%03d", i)
end

function WD.grip_ops(side, g)
	local ops, seen, n = {}, {}, 0
	local H = WD.HANDS[side]
	if not H or type(g) ~= "table" then return ops, 0 end
	local function add(i, axis, sign, deg)
		if not deg or deg == 0 then return end
		local b = WD.bone(i)
		ops[#ops + 1] = { bone = b, axis = axis, sign = sign, deg = deg }
		if not seen[b] then
			seen[b] = true
			n = n + 1
		end
	end
	local t = H.thumb
	for i = t[1], t[2] do
		if i == t[1] then add(i, "y", -H.thumb_sign, g[5]) end
		add(i, "z", -H.curl, g[6])
	end
	for f, name in ipairs({ "index", "middle", "ring", "pinky" }) do
		local r = H[name]
		for i = r[1], r[2] do add(i, "z", -H.curl, g[f]) end
	end
	return ops, n
end

-- Fix round 1: absolute finger rotations (set, never added to the current manipulation, so a retry cannot compound).
-- frame(bone) -> the bone's world rotation (3x3) WITHOUT our grip, or nil. -> { [bone] = 3x3 local rotation } with the
-- ops of each bone composed in order from identity, or nil if a hand that has ops has no frame (then nothing is set).
function WD.grip_angles(grip, frame)
	local out = {}
	for _, side in ipairs({ "R", "L" }) do
		local ops = WD.grip_ops(side, grip and grip[side])
		if #ops > 0 then
			local HR = frame(WD.HANDS[side].hand)
			if not HR then return nil end
			for _, o in ipairs(ops) do
				local Rb = frame(o.bone)
				if Rb then
					local c = o.axis == "y" and 2 or 3
					local k = M3.apply(M3.tr(Rb), { HR[1][c] * o.sign, HR[2][c] * o.sign, HR[3][c] * o.sign })
					local l = math.sqrt(k[1] * k[1] + k[2] * k[2] + k[3] * k[3])
					if l > 1e-9 then
						k = { k[1] / l, k[2] / l, k[3] / l }
						out[o.bone] = M3.mul(out[o.bone] or M3.I(), M3.axis_angle(k, math.rad(o.deg)))
					end
				end
			end
		end
	end
	return out
end

-- set(bone, R) for every bone of A; each bone is recorded in tracked BEFORE it is set, so clear_grip(reset, tracked)
-- (reset(bone) once per recorded bone, then forgotten) always undoes everything that was touched
function WD.apply_grip(set, tracked, A)
	local names = {}
	for b in pairs(A) do names[#names + 1] = b end
	table.sort(names)
	for _, b in ipairs(names) do
		tracked[b] = true
		set(b, A[b])
	end
end

function WD.clear_grip(reset, tracked)
	for b in pairs(tracked) do
		tracked[b] = nil
		reset(b)
	end
end

-- Fix round 1 (project decision): the Keyblade part is hidden whenever another weapon is drawn in his hand (held =
-- kh2sora_feature_weapons 1 and a held kind), whatever kh2sora_feature_combat is; otherwise the T12 rule (combat 0 =
-- always drawn, combat 1 = only with the Keyblade out).
function WD.blade_drawn(combat_on, has_keyblade, held)
	if held then return false end
	return not combat_on or has_keyblade == true
end

function WD.err(A, B)
	local d = { B.t[1] - A.t[1], B.t[2] - A.t[2], B.t[3] - A.t[3] }
	local _, a = M3.to_axis_angle(M3.mul(M3.tr(A.R), B.R))
	return math.sqrt(d[1] * d[1] + d[2] * d[2] + d[3] * d[3]), math.deg(a)
end

WD.FIST_G = { 4.02, -1.12, -0.59 } -- measured on g2 (pistol / 357 / toolgun "WPN fist .. fistG=")
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
function WD.free_rest(mn, mx, fistG)
	local ext = { mx[1] - mn[1], mx[2] - mn[2], mx[3] - mn[3] }
	local k = 1
	for i = 2, 3 do if ext[i] > ext[k] then k = i end end
	local x = { 0, 0, 0 }
	x[k] = 1
	local up = k == 3 and { 1, 0, 0 } or { 0, 0, 1 }
	local z = { -up[1], -up[2], -up[3] }
	local y = cross(z, x)
	local R = { { x[1], y[1], z[1] }, { x[2], y[2], z[2] }, { x[3], y[3], z[3] } } -- columns = R_Hand axes
	local g = { (mn[1] + mx[1]) / 2, (mn[2] + mx[2]) / 2, (mn[3] + mx[3]) / 2 }
	g[k] = mn[k] + ext[k] / 6
	local f = M3.apply(R, fistG or WD.FIST_G)
	return { R = R, t = { g[1] - f[1], g[2] - f[2], g[3] - f[3] } }
end

return WD
