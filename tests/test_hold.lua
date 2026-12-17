-- Tests for core/hold.lua: weapon hold placement (weapons plan task 5). Pure; the rule was proven visually by the
-- s6 look tests (our notes rounds 2-4); the synthetic Keyblade numbers mirror the measured ones
-- (blade 33.5 u, pommel 3.9 u behind b178).
local check = require("lib.check")
local M3 = require("kh2sora.core.mat3")
local Hold = require("kh2sora.core.hold")

local function near_v(a, b, eps, msg)
	for i = 1, 3 do check.near(a[i], b[i], eps, (msg or "v") .. "[" .. i .. "]") end
end
local function near_m(A, B, eps, msg)
	for i = 1, 3 do
		for j = 1, 3 do check.near(A[i][j], B[i][j], eps, (msg or "m") .. "[" .. i .. "][" .. j .. "]") end
	end
end
local function add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function place(R, t, p) return add(M3.apply(R, p), t) end

-- deterministic pseudo-random (no math.random state shared with other tests)
local seed = 12345
local function rnd()
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end
local function rnd_rot()
	local k = { rnd() - 0.5, rnd() - 0.5, rnd() - 0.5 }
	local l = math.sqrt(k[1] ^ 2 + k[2] ^ 2 + k[3] ^ 2)
	return M3.axis_angle({ k[1] / l, k[2] / l, k[3] / l }, (rnd() * 2 - 1) * math.pi)
end
local function rnd_vec(s) return { (rnd() - 0.5) * s, (rnd() - 0.5) * s, (rnd() - 0.5) * s } end

-- synthetic Keyblade in b178's frame: shaft along +y to 33.5, a guard ring at y = 0 radius 4, a pommel at y = -3.9
local function stick()
	local pts = {}
	for i = 0, 67 do pts[#pts + 1] = { 0, i * 0.5, 0 } end
	for i = 0, 15 do
		local a = i * math.pi / 8
		pts[#pts + 1] = { 4 * math.cos(a), 0, 4 * math.sin(a) }
	end
	pts[#pts + 1] = { 0, -3.9, 0 }
	return pts
end

check.run("kb_line: synthetic stick -> dir +y, len 33.5, pommel -3.9 (the guard ring ignored)", function()
	local kb = Hold.kb_line(stick())
	near_v(kb.dir, { 0, 1, 0 }, 1e-9, "dir")
	check.near(kb.len, 33.5, 1e-9, "len")
	check.near(kb.pommel, -3.9, 1e-9, "pommel")
end)

check.run("kb_line: a ring point 1.4 u off the line counts, 1.6 u does not", function()
	local pts = stick()
	pts[#pts + 1] = { 1.6, -6, 0 }
	check.near(Hold.kb_line(pts).pommel, -3.9, 1e-9, "1.6 u off: ignored")
	pts[#pts + 1] = { 1.4, -5, 0 }
	check.near(Hold.kb_line(pts).pommel, -5, 1e-9, "1.4 u off: counted")
end)

check.run("long_axis: longest OBB axis, near end = the one nearer the hand bone", function()
	local key, nr, fr = Hold.long_axis({ -18, -1, -2 }, { 18, 1, 2 }, { -17, 0, 0 })
	check.eq(key, 1)
	near_v(nr, { -18, 0, 0 }, 1e-12, "near")
	near_v(fr, { 18, 0, 0 }, 1e-12, "far")
	key, nr, fr = Hold.long_axis({ -1, -2, -5 }, { 1, 2, 20 }, { 0, 0, 15 })
	check.eq(key, 3)
	near_v(nr, { 0, 0, 20 }, 1e-12, "near z")
	near_v(fr, { 0, 0, -5 }, 1e-12, "far z")
end)

-- weapon along +x, handle at x = -17 (the crowbar-like case)
local MN, MX, HB = { -18, -1, -3 }, { 18, 1, 3 }, { -17, 0, 0 }

check.run("melee: near end at the pommel point (0, -3.9, 0), far end along +y", function()
	local kb = Hold.kb_line(stick())
	local R, t = Hold.melee(kb, MN, MX, HB, 0, 0)
	near_v(place(R, t, { -18, 0, 0 }), { 0, -3.9, 0 }, 1e-9, "near")
	near_v(place(R, t, { 18, 0, 0 }), { 0, 32.1, 0 }, 1e-9, "far")
	near_v(place(R, t, HB), { 0, -2.9, 0 }, 1e-9, "handle 1 u up the line")
end)

check.run("melee: adj slides along the line (+ toward the tip)", function()
	local kb = Hold.kb_line(stick())
	local R, t = Hold.melee(kb, MN, MX, HB, 2, 0)
	near_v(place(R, t, { -18, 0, 0 }), { 0, -1.9, 0 }, 1e-9)
end)

check.run("melee: roll 90 turns a side marker about +y, the axis stays", function()
	local kb = Hold.kb_line(stick())
	local R0, t0 = Hold.melee(kb, MN, MX, HB, 0, 0)
	local R9, t9 = Hold.melee(kb, MN, MX, HB, 0, 90)
	local side = { -18, 0, 3 } -- on the near end, 3 u to the side
	local p0 = place(R0, t0, side)
	local p9 = place(R9, t9, side)
	near_v(place(R9, t9, { -18, 0, 0 }), { 0, -3.9, 0 }, 1e-9, "near end unchanged")
	near_v(place(R9, t9, { 18, 0, 0 }), { 0, 32.1, 0 }, 1e-9, "far end unchanged")
	-- side offset (p - near end) turned by +90 deg about +y
	local d0 = { p0[1], p0[2] + 3.9, p0[3] }
	local d9 = { p9[1], p9[2] + 3.9, p9[3] }
	near_v(d9, M3.apply(M3.axis_angle({ 0, 1, 0 }, math.pi / 2), d0), 1e-9, "turned")
	check.near(math.abs(d0[1]) + math.abs(d0[3]), 3, 1e-9, "marker is 3 u off the axis")
end)

check.run("gun: returns C, ofs unchanged", function()
	local C = rnd_rot()
	local R, t = Hold.gun(C, { -1.5, 0, 0 })
	near_m(R, C, 0)
	near_v(t, { -1.5, 0, 0 }, 0)
end)

check.run("compose / inv: A (A^-1 p) = p", function()
	local A = { R = rnd_rot(), t = rnd_vec(50) }
	local p = rnd_vec(20)
	local I = Hold.compose(A, Hold.inv(A))
	near_m(I.R, M3.I(), 1e-12, "R")
	near_v(I.t, { 0, 0, 0 }, 1e-12, "t")
	near_v(Hold.apply(A, Hold.apply(Hold.inv(A), p)), p, 1e-12, "point")
end)

check.run("bone_local round trip: H172 x bone_local(H172, H172 x L) = L, random H", function()
	for _ = 1, 20 do
		local H = { R = rnd_rot(), t = rnd_vec(400) }
		local L = { R = rnd_rot(), t = rnd_vec(10) }
		local W = Hold.compose(H, L)
		local R, t = Hold.bone_local(H, W)
		near_m(R, L.R, 1e-9, "R")
		near_v(t, L.t, 1e-9, "t")
		local back = Hold.compose(H, { R = R, t = t })
		near_m(back.R, W.R, 1e-9, "W.R")
		near_v(back.t, W.t, 1e-9, "W.t")
	end
end)

check.run("W9 melee glue: the bonemerged weapon's near end lands on b178's pommel point in the world", function()
	local kb = Hold.kb_line(stick())
	local R, t = Hold.melee(kb, MN, MX, HB, 0, 0)
	for _ = 1, 10 do
		local B172 = { R = rnd_rot(), t = rnd_vec(400) }
		local B178 = Hold.compose(B172, { R = rnd_rot(), t = rnd_vec(4) }) -- b178 somewhere in the hand
		local restRH = { R = rnd_rot(), t = HB } -- the weapon's own rest R_Hand bone in its model space
		local W = Hold.melee_world(B178, R, t, restRH)
		local mR, mt = Hold.bone_local(B172, W)
		-- what the engine draws: R_Hand world = b172 x manip; the model origin = R_Hand world x restRH^-1
		local model = Hold.compose(Hold.compose(B172, { R = mR, t = mt }), Hold.inv(restRH))
		near_v(Hold.apply(model, { -18, 0, 0 }), Hold.apply(B178, { 0, -3.9, 0 }), 1e-8, "near end")
		near_v(Hold.apply(model, { 18, 0, 0 }), Hold.apply(B178, { 0, 32.1, 0 }), 1e-8, "far end")
	end
end)

check.run("W9 gun glue: the weapon's R_Hand bone lands at b172 x (C, ofs)", function()
	for _ = 1, 10 do
		local B172 = { R = rnd_rot(), t = rnd_vec(400) }
		local C, ofs = rnd_rot(), { -1.5, 0, 0 }
		local R, t = Hold.gun(C, ofs)
		local W = Hold.gun_world(B172, R, t)
		local mR, mt = Hold.bone_local(B172, W)
		near_m(mR, C, 1e-9, "manip R = C")
		near_v(mt, ofs, 1e-9, "manip t = ofs")
		local hand = Hold.compose(B172, { R = mR, t = mt })
		near_v(hand.t, Hold.apply(B172, ofs), 1e-8, "bone origin")
	end
end)

-- unit cube [0, 1]^3, 12 triangles
local function cube()
	local v = {}
	for i = 0, 7 do v[i] = { i % 2, math.floor(i / 2) % 2, math.floor(i / 4) } end
	local quads = { { 0, 1, 3, 2 }, { 4, 5, 7, 6 }, { 0, 1, 5, 4 }, { 2, 3, 7, 6 }, { 0, 2, 6, 4 }, { 1, 3, 7, 5 } }
	local tris = {}
	for _, q in ipairs(quads) do
		tris[#tris + 1] = { v[q[1]], v[q[2]], v[q[3]] }
		tris[#tris + 1] = { v[q[1]], v[q[3]], v[q[4]] }
	end
	return tris
end

check.run("section: unit cube cut at x = 0.5 -> 8 points, all x = 0.5", function()
	local pts = Hold.section(cube(), { 1, 0, 0 }, 0.5)
	check.eq(#pts, 8, "count")
	local lowest = math.huge
	for _, p in ipairs(pts) do
		check.near(p[1], 0.5, 1e-12, "x")
		lowest = math.min(lowest, p[3])
	end
	check.near(lowest, 0, 1e-12, "the section reaches the bottom face")
end)

check.run("section: a plane that misses gives no points; a tilted axis stays on its plane", function()
	check.eq(#Hold.section(cube(), { 1, 0, 0 }, 2), 0)
	local s = 1 / math.sqrt(2)
	local ax = { s, s, 0 }
	local pts = Hold.section(cube(), ax, 0.7)
	check.eq(#pts > 0, true, "some points")
	for _, p in ipairs(pts) do check.near(p[1] * s + p[2] * s, 0.7, 1e-12, "on plane") end
end)
