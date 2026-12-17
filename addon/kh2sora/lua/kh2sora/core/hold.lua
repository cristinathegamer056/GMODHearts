-- Weapon hold placement math (weapons plan task 5), pure: no GMod globals. Under GMod:
-- local Hold = include("kh2sora/core/hold.lua"). Matrices row-major 3x3 (core/mat3.lua), vectors {x, y, z}.
-- A placement is { R = 3x3, t = {x, y, z} } and maps a local point p to R p + t.
-- Rule proven visually by the s6 look tests (our notes rounds 2-4, scratch kh2wp_scratch.lua):
--   melee: the weapon's long axis lies on the Keyblade's blade line, its handle end at the Keyblade's pommel point.
--   foregrip: plane cut of the weapon mesh (Hold.section), Task 7 takes its world-lowest point.
--
-- API
--   long_axis(mn, mx, hb) -> key, near, far   OBB's longest axis (key 1|2|3 = x|y|z); near / far = the ends of the
--                                             OBB centre line on that axis, near = the end nearer hb (the weapon's
--                                             hand bone point in model space = the handle)
--   kb_line(points) -> { dir, pommel, len }   the Keyblade's vertices in b178's frame (bind pose): dir = unit vector
--                                             from b178 to the farthest vertex, len = its distance, pommel = the lowest
--                                             projection on dir of the vertices within 1.5 u of the line (< 0 = behind b178)
--   melee(kb, mn, mx, hb, adj, roll_deg) -> R, t   the WEAPON MODEL's transform in b178's frame: long axis (near ->
--                                             far) laid on kb.dir, turned roll_deg (deg) about it, the near end at
--                                             kb.dir * (kb.pommel + adj) (adj + = toward the tip)
--   gun(C, ofs) -> R, t                       = C, ofs: the weapon's R_HAND BONE in b172's frame
--   bone_local(H172, W) -> R, t               a world placement W of the weapon's R_Hand bone as the new
--                                             ValveBiped.Bip01_R_Hand bone's manipulation relative to b172 (H172 = b172's
--                                             world placement; the new bone's rest is b172's own frame): H172^-1 W
--   section(tris, ax, station) -> points      plane cut of triangles { a, b, c } at ax . p = station (duplicates merged)
--   compose(A, B), inv(A), apply(A, p)         placement helpers
--   melee_world(B178, R, t, restRH) -> W      world placement of the weapon's R_Hand bone for the melee hold
--   gun_world(B172, R, t) -> W                world placement of the weapon's R_Hand bone for the gun hold
--
-- Glue (project decision; Task 6 follows this exactly). restRH = the weapon model's own rest R_Hand bone in its
-- model space (from the hidden ClientsideModel per path). The weapon is bonemerged, so the engine draws its model
-- origin at (R_Hand world) x restRH^-1.
--   melee / melee_hold: R, t = Hold.melee(kb, mn, mx, hb, 0, 0)        -- model placement in b178's frame
--                       W = Hold.melee_world(B178, R, t, restRH)       -- = B178 x {R, t} x restRH
--   gun / plain:        R, t = Hold.gun(C, grip.ofs)                   -- R_Hand bone placement in b172's frame
--                       W = Hold.gun_world(B172, R, t)                 -- = B172 x {R, t}
--   both:               mR, mt = Hold.bone_local(B172, W)              -- the R_Hand manipulation (rotation, position)
local M3
if include then
	M3 = include("kh2sora/core/mat3.lua")
	assert(M3, "kh2sora: mat3.lua failed to load")
else
	M3 = require("kh2sora.core.mat3")
end

local Hold = {}

Hold.KB_LINE_RADIUS = 1.5 -- u, vertices this close to the blade line count for the pommel (look test round 2e)

local sqrt, rad = math.sqrt, math.rad

local function add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function mulv(a, s) return { a[1] * s, a[2] * s, a[3] * s } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function len(a) return sqrt(dot(a, a)) end

function Hold.apply(A, p)
	return add(M3.apply(A.R, p), A.t)
end

function Hold.compose(A, B)
	return { R = M3.mul(A.R, B.R), t = add(M3.apply(A.R, B.t), A.t) }
end

function Hold.inv(A)
	local Rt = M3.tr(A.R)
	return { R = Rt, t = mulv(M3.apply(Rt, A.t), -1) }
end

function Hold.long_axis(mn, mx, hb)
	local ext = sub(mx, mn)
	local key = (ext[1] >= ext[2] and ext[1] >= ext[3]) and 1 or (ext[2] >= ext[3] and 2 or 3)
	local c = mulv(add(mn, mx), 0.5)
	local e1, e2 = { c[1], c[2], c[3] }, { c[1], c[2], c[3] }
	e1[key], e2[key] = mx[key], mn[key]
	if len(sub(e2, hb)) < len(sub(e1, hb)) then
		return key, e2, e1
	end
	return key, e1, e2
end

function Hold.kb_line(points)
	local tip, td = nil, -1
	for _, p in ipairs(points) do
		local d = len(p)
		if d > td then tip, td = p, d end
	end
	if not tip or td <= 0 then return nil end
	local dir = mulv(tip, 1 / td)
	local lo = math.huge
	for _, p in ipairs(points) do
		local s = dot(p, dir)
		if s < lo and len(sub(p, mulv(dir, s))) < Hold.KB_LINE_RADIUS then lo = s end
	end
	return { dir = dir, pommel = lo, len = td }
end

function Hold.melee(kb, mn, mx, hb, adj, roll_deg)
	local _, nearE, farE = Hold.long_axis(mn, mx, hb)
	local R = M3.mul(M3.axis_angle(kb.dir, rad(roll_deg or 0)), M3.from_to(sub(farE, nearE), kb.dir))
	local target = mulv(kb.dir, kb.pommel + (adj or 0))
	return R, sub(target, M3.apply(R, nearE))
end

function Hold.gun(C, ofs)
	return C, ofs
end

function Hold.bone_local(H172, W)
	local L = Hold.compose(Hold.inv(H172), W)
	return L.R, L.t
end

function Hold.melee_world(B178, R, t, restRH)
	return Hold.compose(Hold.compose(B178, { R = R, t = t }), restRH)
end

function Hold.gun_world(B172, R, t)
	return Hold.compose(B172, { R = R, t = t })
end

function Hold.section(tris, ax, station)
	local out, seen = {}, {}
	local function put(q)
		local k = string.format("%.5f %.5f %.5f", q[1], q[2], q[3])
		if not seen[k] then
			seen[k] = true
			out[#out + 1] = q
		end
	end
	for _, tri in ipairs(tris) do
		local P = { tri[1] or tri.a, tri[2] or tri.b, tri[3] or tri.c }
		for e = 1, 3 do
			local a, b = P[e], P[e % 3 + 1]
			local da, db = dot(a, ax) - station, dot(b, ax) - station
			if (da <= 0 and db > 0) or (da > 0 and db <= 0) then
				put(add(a, mulv(sub(b, a), da / (da - db))))
			end
		end
	end
	return out
end

return Hold
