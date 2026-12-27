-- Tests for core/blade.lua (phase 3 task 5): the Keyblade hit windows, blade segment, KH2's swept spheres, one hit per window.
-- Ref = Dusklight Hearts KH2 notes 7.1 / 29; port of tests/test_kh2hitbox.cpp.
-- Data: tests/fixtures/blade_ref.lua (Ref windows, SYNTHETIC segment positions: see its header).
local check = require("lib.check")
local Blade = require("kh2sora.core.blade")

Blade.set_data(require("fixtures.blade_ref"))

local function V(x, y, z) return { x = x, y = y, z = z } end

check.run("test_sweep_counts", function()
	-- EXE: from cur toward prev every r while the distance left > 1.5 r
	local c = Blade.sweep(V(0, 0, 0), V(200, 0, 0), 40)
	check.eq(#c, 4)
	for i = 1, 4 do check.near(c[i].x, 40 * i, 1e-9) end
	check.eq(#Blade.sweep(V(0, 0, 0), V(50, 0, 0), 40), 0)
	check.eq(#Blade.sweep(V(0, 0, 0), V(61, 0, 0), 40), 1)
	check.eq(#Blade.sweep(V(0, 0, 0), V(60, 0, 0), 40), 0, "exactly 1.5 r: not greater")
end)

check.run("test_group_reach", function()
	local reach = {}
	for g = 1, 2 do
		local sp = Blade.spheres(V(0, 0, 0), V(0, 0, 100), g)
		local m = -1e9
		for _, s in ipairs(sp) do m = math.max(m, s.c.z + s.r) end
		reach[g] = m
	end
	check.near(reach[1], 108, 1e-9)
	check.near(reach[2], 128, 1e-9)
	check.eq(#Blade.spheres(V(0, 0, 0), V(0, 0, 100), 1), 4)
	check.eq(#Blade.spheres(V(0, 0, 0), V(0, 0, 100), 2), 3)
	check.eq(Blade.spheres(V(0, 0, 0), V(0, 0, 100), 3), nil, "groups 3.. are not base Sora's")
	local sp = Blade.spheres(V(0, 0, 0), V(0, 0, 100), 1)
	check.near(sp[2].c.z, 34, 1e-9); check.near(sp[2].r, 40, 1e-9)
end)

check.run("test_window_gate", function()
	check.eq(Blade.window("a300", 14.9), nil)
	check.eq(Blade.window("a300", 15).atkp, 126)
	check.eq(Blade.window("a300", 22.9).group, 1)
	check.eq(Blade.window("a300", 23), nil, "the end is out: start <= f < end (EXE)")
	check.eq(Blade.window("nope", 15), nil)
	check.eq(Blade.window("a302", 20).index, 1)
	check.eq(Blade.window("a302", 40).index, 2)
	check.eq(Blade.window("a302", 40).atkp, 147)
	check.eq(Blade.window("a302", 35), nil)
	check.eq(Blade.window("a303", 30).group, 2)
end)

-- A window the KH2 file leaves open (EndFrame -1: "to the end") is baked with the motion's length as its end: it holds the
-- last GFR too. DATA Master left a303 1..54 of 54, a302 2..88 of 88.
check.run("test_window_end", function()
	local function seg(n) local s = {} for f = 0, n do s[f] = { 0, 100, 0, 0, 100, 100 } end return s end
	Blade.set_data({ open = { win = { { 1, 54, 1099, 2, 25 } }, seg = seg(54) }, next = { win = { { 2, 21, 1061, 2, 33 },
		{ 21, 37, 1063, 2, 33 } }, seg = seg(64) }, noseg = { win = { { 2, 5, 1, 1, 1 } } } }, "we")
	check.eq(Blade.window("open", 54, "we").atkp, 1099, "open: the last GFR is in")
	check.eq(Blade.window_hit("open", 54, "we").atkp, 1099); check.eq(Blade.window("open", 55, "we"), nil)
	check.eq(Blade.window("open", 1, "we").over, 55, "over = the first GFR it no longer holds")
	check.eq(Blade.window("next", 20, "we").atkp, 1061); check.eq(Blade.window("next", 21, "we").atkp, 1063, "21: the next window's")
	check.eq(Blade.window("next", 37, "we"), nil); check.eq(Blade.window_hit("next", 37, "we"), nil)
	check.eq(Blade.window("noseg", 4, "we").over, 5, "no segment: the end as it is"); check.eq(Blade.window("noseg", 5, "we"), nil)
	local by = {} for _, s in ipairs(Blade.step("next", 0, 40, V(0, 0, 0), 0, nil, nil, { key = "we" })) do by[s.g] = s.win.atkp end
	check.eq(by[20], 1061); check.eq(by[21], 1063); check.eq(by[36], 1063); check.eq(by[37], nil)
	Blade.set_data(nil, "we")
end)

check.run("test_seg_interp", function()
	local g, t = Blade.seg("a300", 10.5)
	check.near(t.x, 21, 1e-9); check.near(g.y, 100, 1e-9)
	g, t = Blade.seg("a300", 999)
	check.near(t.x, 96, 1e-9, "clamped to the table end")
	g, t = Blade.seg("a300", -3)
	check.near(t.x, 0, 1e-9)
	check.eq(Blade.seg("nope", 3), nil)
end)

check.run("test_step_two_frames", function()
	-- one Loco step = GFR f+1 and f+2: both frames' spheres (slow blade: no sweep)
	local r = Blade.step("a300", 16, 18, V(0, 0, 0), 0)
	check.eq(#r, 8)
	local n17, n18 = 0, 0
	for _, s in ipairs(r) do
		check.eq(s.win.atkp, 126)
		-- tip x = 2 f (his left); the grip sphere (d 0) sits on the grip (x 0), the d -68 sphere 68 along the blade.
		-- At yaw 0 his left is world -x (test_step_world_side)
		if s.c.z > 60 and s.c.z < 70 then -- the d -68 sphere (z = 68 * 100 / blade length)
			if math.abs(-s.c.x - 68 * 34 / math.sqrt(34 ^ 2 + 100 ^ 2)) < 1e-9 then n17 = n17 + 1 end
			if math.abs(-s.c.x - 68 * 36 / math.sqrt(36 ^ 2 + 100 ^ 2)) < 1e-9 then n18 = n18 + 1 end
		end
	end
	check.eq(n17, 1); check.eq(n18, 1)
	check.eq(#Blade.step("a300", 13, 14, V(0, 0, 0), 0), 0, "outside the window")
	check.eq(#Blade.step("a300", 14, 16, V(0, 0, 0), 0), 8, "frame 15 (first, no sweep) and 16")
end)

check.run("test_step_world_side", function()
	-- the blade data's frame has +x = Sora's LEFT (gen/blade.lua header; the Keyblade's grip sits at -x: his right
	-- hand). Loco / KH world +x is the yaw + pi/2 direction = his RIGHT (core/movemath.lua). So local +x maps to world
	-- -x at yaw 0, and to world +z facing +x (yaw pi/2). Was mirrored (kh2hitbox.cpp port; review-spin out-of-scope)
	local win = Blade.window("a303", 25)
	local grip, tip = Blade.seg("a303", 25)
	local loc = Blade.spheres(grip, tip, win.group)
	local r0 = Blade.step("a303", 24, 25, V(10, 0, 20), 0)
	local rq = Blade.step("a303", 24, 25, V(10, 0, 20), math.pi / 2)
	check.eq(#r0, #loc)
	for i = 1, #loc do
		check.near(r0[i].c.x - 10, -loc[i].c.x, 1e-9, "yaw 0: local left (+x) = world -x")
		check.near(r0[i].c.z - 20, loc[i].c.z, 1e-9, "forward = world +z")
		check.near(rq[i].c.x - 10, loc[i].c.z, 1e-9, "yaw pi/2: forward = world +x")
		check.near(rq[i].c.z - 20, loc[i].c.x, 1e-9, "yaw pi/2: local left = world +z")
	end
	local off = 0
	for i = 1, #loc do off = math.max(off, math.abs(loc[i].c.x)) end
	check.eq(off > 1, true, "fixture: a sphere is off the centre line, so the side is tested")
end)

check.run("test_step_world", function()
	-- yaw = atan2(x, z): yaw 0 faces +z. A quarter turn faces +x: the rotation between the two (the side: above)
	local r0 = Blade.step("a303", 24, 25, V(10, 0, 20), 0)
	local rq = Blade.step("a303", 24, 25, V(10, 0, 20), math.pi / 2)
	check.eq(#r0, 3)
	for i = 1, 3 do
		local lx, lz = r0[i].c.x - 10, r0[i].c.z - 20
		check.near(rq[i].c.x - 10, lz, 1e-9)
		check.near(rq[i].c.z - 20, -lx, 1e-9)
		check.near(rq[i].c.y, r0[i].c.y, 1e-9)
	end
end)

check.run("test_first_frame_no_sweep", function()
	-- "sw": window 10..20, the blade jumps 200 cm between GFR 10 and 11
	check.eq(#Blade.step("sw", 9, 10, V(0, 0, 0), 0), 4, "window's first frame: 4 spheres, no sweep")
	local r = Blade.step("sw", 10, 11, V(0, 0, 0), 0)
	check.eq(#r, 4 + 4 * 4, "frame 11 sweeps each r 40 sphere 200 cm back: 4 more each")
	check.eq(#Blade.step("sw", 11, 12, V(0, 0, 0), 0), 4, "no motion: no sweep")
end)

check.run("test_hits_once_per_window", function()
	local h = Blade.hits_new()
	check.eq(h:first(7, 1, 1), true)
	check.eq(h:first(7, 1, 1), false, "second sphere, same window, same entity")
	check.eq(h:first(8, 1, 1), true, "another entity")
	check.eq(h:first(7, 1, 2), true, "a302's second window")
	check.eq(h:first(7, 2, 1), true, "a new swing")
	check.eq(h:first(7, 2, 1), false)
end)

check.run("test_sphere_box", function()
	local mins, maxs = V(-10, 0, -10), V(10, 50, 10)
	check.eq(Blade.sphere_box(V(0, 25, 0), 1, mins, maxs), true, "inside")
	check.eq(Blade.sphere_box(V(30, 25, 0), 25, mins, maxs), true, "reaches the face")
	check.eq(Blade.sphere_box(V(30, 25, 0), 15, mins, maxs), false)
	check.eq(Blade.sphere_box(V(20, 60, 20), 17, mins, maxs), false, "corner distance 17.3")
	check.eq(Blade.sphere_box(V(20, 60, 20), 18, mins, maxs), true)
end)

check.run("test_box_nearest", function()
	-- fx task 5 fix round 1: the hit spark's contact point = the point of the target's box nearest the sphere centre
	local mins, maxs = V(-10, 0, -10), V(10, 50, 10)
	local function same(p, x, y, z, why)
		check.eq(p.x, x, why); check.eq(p.y, y, why); check.eq(p.z, z, why)
	end
	same(Blade.box_nearest(V(0, 25, 0), mins, maxs), 0, 25, 0, "inside: the centre itself")
	same(Blade.box_nearest(V(30, 25, 0), mins, maxs), 10, 25, 0, "in front of a face: on the face")
	same(Blade.box_nearest(V(20, 60, -20), mins, maxs), 10, 50, -10, "off a corner: the corner")
	local c = V(30, 25, 0)
	Blade.box_nearest(c, mins, maxs)
	same(c, 30, 25, 0, "the centre is not changed")
end)

check.run("test_blade_scale", function()
	-- weapons plan task 8 (G6): Blade.step(..., scale) scales each sphere centre's distance from the grip along the
	-- blade; radii unchanged; scale nil / 1 = the old call (every sphere, sweeps included)
	local function same(a, b)
		check.eq(#a, #b)
		for i = 1, #a do
			check.near(a[i].c.x, b[i].c.x, 1e-12); check.near(a[i].c.y, b[i].c.y, 1e-12)
			check.near(a[i].c.z, b[i].c.z, 1e-12); check.eq(a[i].r, b[i].r); check.eq(a[i].win, b[i].win)
		end
	end
	for _, c in ipairs({ { "a300", 16, 18 }, { "a302", 38, 42 }, { "a303", 24, 26 }, { "sw", 9, 12 } }) do
		local old = Blade.step(c[1], c[2], c[3], V(10, 0, 20), 0.7)
		same(Blade.step(c[1], c[2], c[3], V(10, 0, 20), 0.7, nil), old)
		same(Blade.step(c[1], c[2], c[3], V(10, 0, 20), 0.7, 1), old)
	end
	-- scale 0.5 on a slow blade (no sweep; the grip sits at (0, 100, 0) in every GFR, pos 0, yaw 0)
	local one = Blade.step("a302", 20, 26, V(0, 0, 0), 0)
	local half = Blade.step("a302", 20, 26, V(0, 0, 0), 0, 0.5)
	check.eq(#half, #one)
	check.eq(#one, 6 * 4)
	local function dist(s)
		local dx, dy, dz = s.c.x, s.c.y - 100, s.c.z
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end
	local far = 0
	for i = 1, #one do
		check.near(dist(half[i]), dist(one[i]) * 0.5, 1e-9)
		check.eq(half[i].r, one[i].r, "radius unchanged")
		far = math.max(far, dist(one[i]))
	end
	check.near(far, 68, 1e-9, "fixture's farthest group 1 sphere (d -68) is 68 from the grip")
end)

-- aircombo2 task 4: Keyblade collision group 6 (DATA W_EX010.mdlx collision type-6 row 15: one sphere r 120 at -80)
check.run("test_group6_sphere", function()
	local sp = Blade.spheres(V(0, 0, 0), V(0, 0, 100), 6)
	check.eq(#sp, 1, "one sphere")
	check.near(sp[1].r, 120, 1e-9)
	check.near(sp[1].c.z, 80, 1e-9); check.near(sp[1].c.x, 0, 1e-9); check.near(sp[1].c.y, 0, 1e-9)
end)

check.run("test_step_g6_gate", function()
	-- a group-6 window gives no spheres unless g6 (feature 0 = main: no group-6 sphere)
	check.eq(#Blade.step("g6", 17, 19, V(0, 0, 0), 0), 0, "g6 nil")
	check.eq(#Blade.step("g6", 17, 19, V(0, 0, 0), 0, nil, false), 0, "g6 false")
	local r = Blade.step("g6", 17, 19, V(0, 0, 0), 0, nil, true)
	check.eq(#r > 0, true, "g6 true: spheres")
	local seen = {}
	for _, s in ipairs(r) do
		check.eq(s.win.group, 6, "group 6")
		check.eq(s.g == 18 or s.g == 19, true, "g 18 / 19")
		seen[s.g] = true
	end
	check.eq(seen[18] and seen[19], true, "both GFR")
	check.eq(r[1].g, 18, "g order: 18 first")
end)

check.run("test_step_has_g", function()
	for _, f in ipairs({ { 14, 16 }, { 16, 18 }, { 21, 23 } }) do
		local r = Blade.step("a300", f[1], f[2], V(0, 0, 0), 0)
		check.eq(#r > 0, true, "spheres " .. f[1])
		local last = -1
		for _, s in ipairs(r) do
			check.eq(s.g >= f[1] + 1 and s.g <= f[2], true, "g in f0+1..f1")
			check.eq(s.g >= last, true, "g ascending")
			last = s.g
		end
	end
end)

-- ---------------------------------------------------------------- drive task 6: a second blade (Valor's hands)
-- SYNTHETIC data (as the fixture): a hand set "valor_l" with its own a300 window 30..33, the slow blade along +z
check.run("hand_key", function()
	local seg = {}
	for f = 0, 64 do seg[f] = { 0, 100, 0, 0, 100, 100 } end
	Blade.set_data({ a300 = { win = { { 30, 33, 77, 2, 0 } }, seg = seg } }, "valor_l")
	-- the base data is untouched
	check.eq(Blade.window("a300", 15).atkp, 126)
	check.eq(Blade.window("a300", 31), nil)
	check.eq(Blade.window("a300", 31, "valor_l").atkp, 77)
	check.eq(Blade.window("a300", 15, "valor_l"), nil)
	local hand = { key = "valor_l" }
	local r = Blade.step("a300", 30, 32, V(0, 0, 0), 0, nil, nil, hand)
	check.eq(#r, 6, "two GFR x 3 group-2 spheres")
	for _, s in ipairs(r) do check.eq(s.win.atkp, 77); check.eq(s.hand, "valor_l") end
	check.eq(#Blade.step("a300", 14, 16, V(0, 0, 0), 0, nil, nil, hand), 0, "the base window is not the hand's")
	check.eq(#Blade.step("a300", 14, 16, V(0, 0, 0), 0), 8, "no hand: base, as before")
	check.eq(#Blade.step("a300", 30, 32, V(0, 0, 0), 0, nil, nil, { key = "nope" }), 0, "unknown key: no data, no spheres")
	-- R11: the left hand's rehit / one-hit window index is folded (+100), the base and right hands keep theirs
	check.eq(Blade.hand_wi(3, hand), 103)
	check.eq(Blade.hand_wi(3, { key = "valor_r" }), 3)
	check.eq(Blade.hand_wi(3, nil), 3)
	-- a re-set of the base data keeps the hand's
	Blade.set_data(require("fixtures.blade_ref"))
	check.eq(Blade.window("a300", 31, "valor_l").atkp, 77)
end)

check.run("sph_rows", function()
	-- custom rows (gen/kbreach.lua shape, set -> group -> {d, r} in file order): they replace the Params radii / offsets
	local sph = { [1] = { { -40, 40 }, { 0, 40 }, { -67, 45 }, { -94, 40 } }, [2] = { { 0, 60 }, { -47, 60 }, { -94, 60 } } }
	local sp = Blade.spheres(V(0, 0, 0), V(0, 0, 100), 1, nil, sph)
	check.eq(#sp, 4)
	local want = { { 40, 40 }, { 0, 40 }, { 67, 45 }, { 94, 40 } }
	for i = 1, 4 do
		check.near(sp[i].c.z, want[i][1], 1e-9, "centre " .. i); check.near(sp[i].r, want[i][2], 1e-9, "r " .. i)
	end
	-- nil = Params exactly
	local a, b = Blade.spheres(V(0, 0, 0), V(0, 0, 100), 2), Blade.spheres(V(0, 0, 0), V(0, 0, 100), 2, nil, nil)
	check.eq(#a, #b)
	for i = 1, #a do check.eq(a[i].c.z, b[i].c.z); check.eq(a[i].r, b[i].r) end
	-- a group the rows lack (6): Params
	local g6 = Blade.spheres(V(0, 0, 0), V(0, 0, 100), 6, nil, sph)
	check.eq(#g6, 1); check.eq(g6[1].r, 120)
	-- scale applies to the rows too
	sp = Blade.spheres(V(0, 0, 0), V(0, 0, 100), 1, 0.5, sph)
	check.near(sp[3].c.z, 33.5, 1e-9)
	-- through Blade.step: the hand's sph
	local r = Blade.step("a303", 24, 25, V(0, 0, 0), 0, nil, nil, { sph = sph })
	check.eq(#r, 3, "group 2: the rows' 3 spheres (base data, no key)")
	local maxz = 0
	for _, s in ipairs(r) do maxz = math.max(maxz, s.c.z) end
	check.near(maxz, 94 * 100 / math.sqrt(50 ^ 2 + 100 ^ 2), 1e-6, "the d -94 sphere")
end)

-- ---------------------------------------------------------------- master task 6: body hit windows (D334, DATA P_EX100_TRIF.mdlx row 17)
local function body_set()
	local seg = {}
	for g = 0, 30 do seg[g] = { 0, 113, 10, 0, 113, 10 } end
	Blade.set_data({ a333 = { win = { { 20, 25, 1100, 3, 10, r = 400 }, { 26, 28, 1060, 1, 65 } }, seg = seg } }, "master_r")
end

check.run("body_window_sphere", function()
	body_set()
	local r = Blade.step("a333", 18, 22, { x = 5, y = 7, z = 9 }, 0, 0.5, true, { key = "master_r" })
	check.eq(#r, 3, "one sphere per GFR 20..22, no sweep fill")
	for i, s in ipairs(r) do
		check.eq(s.g, 19 + i); check.eq(s.r, 400, "the sphere's own radius, scale ignored"); check.eq(s.body, true)
		check.eq(s.win.atkp, 1100); check.eq(s.hand, "master_r")
		check.near(s.c.x, 5, 1e-6); check.near(s.c.y, 120, 1e-6); check.near(s.c.z, 19, 1e-6)
	end
	-- the facing turns the offset
	local q = Blade.step("a333", 19, 20, { x = 0, y = 0, z = 0 }, math.pi / 2, 1, true, { key = "master_r" })
	check.near(q[1].c.x, 10, 1e-6); check.near(q[1].c.z, 0, 1e-6)
	-- group 3 without kh2sora_feature_airfinish too (only group 6 is gated)
	check.eq(#Blade.step("a333", 19, 20, { x = 0, y = 0, z = 0 }, 0, 1, false, { key = "master_r" }), 1)
end)

check.run("body_window_kbreach_ignored", function()
	body_set()
	local hand = { key = "master_r", sph = { [1] = { { -30, 25 } }, [3] = { { -30, 25 }, { -60, 25 } } } }
	local r = Blade.step("a333", 19, 20, { x = 0, y = 0, z = 0 }, 0, 1, true, hand)
	check.eq(#r, 1); check.eq(r[1].r, 400)
	-- a blade window of the same motion is not a body sphere
	local b = Blade.step("a333", 25, 26, { x = 0, y = 0, z = 0 }, 0, 1, true, hand)
	check.eq(b[1].body, nil); check.eq(b[1].r, 25)
	Blade.set_data(nil, "master_r")
end)

check.run("fit_hands", function()
	-- master review I1 (live: 1256 and Valor's 197 never landed): the main slot's Kingdom Key gets the baked spheres too
	local kb = { ["00"] = { [5] = { { -80, 120 } } }, ["10"] = { [5] = { { -90, 120 } } } }
	local r, l = { key = "x_r" }, { key = "x_l" }
	Blade.fit_hands(r, l, kb, "10")
	check.eq(r.sph, kb["00"]); check.eq(l.sph, kb["10"])
	Blade.fit_hands(r, l, kb, "zz")
	check.eq(l.sph, kb["00"], "unknown set: the Kingdom Key's")
	Blade.fit_hands(r, nil, kb, "")
	check.eq(r.sph, kb["00"], "a form with one hand")
	Blade.fit_hands(r, l, nil, "10")
	check.eq(r.sph, nil); check.eq(l.sph, nil, "no file: Params spheres")
end)

-- merge kb + master3: gen/kbreach.lua has every group now. Base Sora's hand with the held Keyblade's spheres (no key) still needs
-- ga for group 5 (Guard Break), a form's hand does not
check.run("base_hand_group5_needs_ga", function()
	local seg = {}
	for g = 0, 10 do seg[g] = { 0, 100, 0, 0, 100, 78 } end
	local set = { a314 = { win = { { 2, 4, 876, 5, 250 } }, seg = seg } }
	local sph = { [5] = { { -80, 120 }, { -190, 80 } } }
	local at = { x = 0, y = 0, z = 0 }
	Blade.set_data(set); Blade.set_data(set, "x_r")
	check.eq(#Blade.step("a314", 1, 2, at, 0, 1, true, { sph = sph }, false), 0, "abilities A off: none, as with no hand")
	check.eq(#Blade.step("a314", 1, 2, at, 0, 1, true, nil, false), 0)
	check.eq(#Blade.step("a314", 1, 2, at, 0, 1, true, { sph = sph }, true) > 0, true, "abilities A on")
	check.eq(#Blade.step("a314", 1, 2, at, 0, 1, true, { key = "x_r", sph = sph }, false) > 0, true, "a form's own rows")
	Blade.set_data(require("fixtures.blade_ref")); Blade.set_data(nil, "x_r")
end)

check.run("fit_hands_main", function()
	-- keyblades task 7 (review I4): the right hand's reach = the held Keyblade's
	local kb = { ["00"] = { {} }, ["30"] = { {} }, m0 = { {} } }
	local r, l = { key = "x_r" }, { key = "x_l" }
	Blade.fit_hands(r, l, kb, "30", "m0")
	check.eq(r.sph, kb.m0); check.eq(l.sph, kb["30"])
	Blade.fit_hands(r, l, kb, "00", "zz")
	check.eq(r.sph, kb["00"], "unknown main"); check.eq(l.sph, kb["00"])
	Blade.fit_hands(r, l, kb, "30")
	check.eq(r.sph, kb["00"], "no main given")
	Blade.fit_hands(r, nil, nil, "30", "m0")
	check.eq(r.sph, nil, "no table: Params")
end)

-- ---------------------------------------------------------------- abilities_a task 4: group 5, Power-0 windows, deflect lookup
-- Fixture a314 / a318: windows DATA sora_hits.bin, segment SYNTHETIC (slow blade). atkp rows: tests/fixtures/combat_ref.lua.
local ATKP = require("fixtures.combat_ref").atkp
local O = V(0, 0, 0)
local function atkps(r)
	local by = {}
	for _, s in ipairs(r) do by[s.g] = s.win.atkp end
	return by
end

check.run("ga_group5", function()
	-- DATA W_EX010.mdlx collision type-6 rows, group 5: (5, 80, 120), (5, 190, 80)
	local sp = Blade.spheres(V(0, 0, 0), V(0, 0, 100), 5)
	check.eq(#sp, 2, "two spheres")
	check.near(sp[1].c.z, 80, 1e-9); check.near(sp[1].r, 120, 1e-9)
	check.near(sp[2].c.z, 190, 1e-9); check.near(sp[2].r, 80, 1e-9)
	check.eq(Blade.spheres(V(0, 0, 0), V(0, 0, 100), 3), nil, "group 3 still none")
end)

check.run("ga_step_a314", function()
	local on = atkps(Blade.step("a314", 5, 42, O, 0, nil, false, nil, true))
	for g = 6, 27 do check.eq(on[g], nil, "ga: no sphere at " .. g .. " (Power 0 skipped)") end
	for g = 28, 41 do check.eq(on[g], 876, "ga: group 5 at " .. g) end
	check.eq(on[42], nil, "the end is out")
	local off = Blade.step("a314", 27, 42, O, 0, nil, false, nil, false)
	check.eq(#off, 0, "ga false: group 5 off")
	-- pinned on the parent commit (old blade.lua, this fixture): 66 spheres for GFR 6..27 (22 GFR x 3 group-2 spheres)
	check.eq(#Blade.step("a314", 5, 27, O, 0, nil, false), 66, "ga nil: today's path")
	check.eq(#Blade.step("a314", 5, 27, O, 0, nil, false, nil, false), 66, "ga false: today's path")
end)

check.run("ga_power0_skip", function()
	local by = atkps(Blade.step("a318", 7, 30, O, 0, nil, true, nil, true))
	for g = 8, 16 do check.eq(by[g], 1896, "1896 at " .. g) end
	for g = 17, 18 do check.eq(by[g], nil, g .. ": only the Power-0 window") end
	for g = 19, 24 do check.eq(by[g], 1897, "1897 at " .. g) end
	for g = 25, 30 do check.eq(by[g], nil, "none at " .. g) end
	check.eq(Blade.window_hit("a318", 18), nil)
	check.eq(Blade.window_hit("a318", 20).atkp, 1897)
end)

local function ids(list) -- "162,161" of a window list, nil = nil
	if not list then return nil end
	local t = {}
	for i, w in ipairs(list) do t[i] = w.atkp end
	return table.concat(t, ",")
end

check.run("deflect_lookup", function()
	check.eq(ids(Blade.deflect("a314", 5, ATKP)), "162"); check.eq(ids(Blade.deflect("a314", 41, ATKP)), "162")
	check.eq(Blade.deflect("a314", 4, ATKP), nil); check.eq(Blade.deflect("a314", 42, ATKP), nil, "the end is out")
	check.eq(ids(Blade.deflect("a318", 17, ATKP)), "162"); check.eq(ids(Blade.deflect("a318", 21, ATKP)), "162"); check.eq(ids(Blade.deflect("a318", 22, ATKP)), "161", "162 ends on the GFR 161 starts")
	check.eq(ids(Blade.deflect("a318", 23, ATKP)), "161"); check.eq(ids(Blade.deflect("a318", 29, ATKP)), "161")
	check.eq(Blade.deflect("a318", 30, ATKP), nil)
	check.eq(Blade.deflect("a311", 10, ATKP), nil)
	check.eq(Blade.deflect("a300", 15, ATKP), nil, "a300's window has power 0 in the fixture but atkp 126 is no Type 2")
	check.eq(Blade.deflect("a314", 10, { [162] = { type = 0 } }), nil, "a Power-0 window with a Type-0 atkp row")
	check.eq(Blade.deflect("a314", 10, nil), nil, "no atkp table")
end)

-- ---------------------------------------------------------------- abila review I1: Valor's hands with the feature 1
-- Windows DATA gen/valor_blade.lua r / l rows (a303 85..97 atkp 526 g5, a304 40..65 atkp 162 g2 Power 0, a332 29..46 atkp 162,
-- a333 15..27 atkp 203 g6); segment SYNTHETIC (the slow blade along +z, as hand_key).
local function vseg()
	local s = {}
	for f = 0, 100 do s[f] = { 0, 100, 0, 0, 100, 100 } end
	return s
end
Blade.set_data({ a303 = { win = { { 85, 97, 526, 5, 100 } }, seg = vseg() }, a304 = { win = { { 40, 65, 162, 2, 0 } }, seg = vseg() },
	a332 = { win = { { 29, 46, 162, 2, 0 } }, seg = vseg() }, a333 = { win = { { 15, 27, 203, 6, 25 } }, seg = vseg() } }, "valor_r")
Blade.set_data({ a304 = { win = { { 40, 65, 162, 2, 0 } }, seg = vseg() } }, "valor_l")
local HR, HL = { key = "valor_r" }, { key = "valor_l" }

check.run("ga_valor_g5_none", function()
	check.eq(#Blade.step("a303", 85, 90, O, 0, nil, false, HR, true), 0, "ga: no Valor group-5 sphere (no Valor G5 rows baked)")
	check.eq(#Blade.step("a303", 85, 90, O, 0, nil, false, HR, false), 0, "ga off: main (none)")
	local r = Blade.step("a303", 85, 86, O, 0, nil, false, { key = "valor_r", sph = { [5] = { { -50, 30 } } } }, true)
	check.eq(#r, 1, "a hand whose own rows hold group 5: those rows")
	check.eq(r[1].r, 30)
	check.eq(#Blade.step("a314", 27, 30, O, 0, nil, false, nil, true) > 0, true, "base Sora: Params group 5 (W_EX010)")
end)

check.run("own_g5_rows_without_ga", function()
	-- merge abilities A + Master: a hand with its own group-5 rows (Master's a332, gen/kbreach.lua) hits with the feature off too
	local H = { key = "valor_r", sph = { [5] = { { -50, 30 } } } }
	check.eq(#Blade.step("a303", 85, 86, O, 0, nil, false, H, false), 1); check.eq(#Blade.step("a303", 85, 86, O, 0, nil, false, H), 1)
	check.eq(#Blade.step("a303", 85, 86, O, 0, nil, false, nil, false), 0, "base Sora: none without ga")
end)

check.run("ga_valor_g6_af", function()
	check.eq(#Blade.step("a333", 15, 20, O, 0, nil, false, HR, true), 0, "ga does not open Valor's group 6 (airfinish 0 = main)")
	check.eq(#Blade.step("a333", 15, 20, O, 0, nil, true, HR, true) > 0, true, "airfinish 1: as main")
	local by = atkps(Blade.step("a318", 18, 22, O, 0, nil, false, nil, true))
	check.eq(by[20], 1897, "base Sora with ga: group 6 (Flash Step 1897) without airfinish")
	check.eq(#Blade.step("a318", 18, 22, O, 0, nil, false, nil, false), 0, "base, ga off, airfinish 0: main")
end)

check.run("ga_held_keyblade", function()
	-- keyblades: base Sora's hand with the held Keyblade's spheres has no key: not a form's hand
	local H = { sph = { [1] = { { -50, 10 } }, [2] = { { -50, 10 } } } } -- gen/kbreach.lua: groups 1 / 2 only
	local a, b = Blade.step("a314", 27, 30, O, 0, nil, false, nil, true), Blade.step("a314", 27, 30, O, 0, nil, false, H, true)
	check.eq(#a > 0, true); check.eq(#b, #a, "Guard Break: Params' group 5"); check.eq(b[1].r, a[1].r)
	check.eq(atkps(Blade.step("a318", 18, 22, O, 0, nil, false, H, true))[20], 1897, "Flash Step's group 6 without airfinish")
	check.eq(#Blade.step("a314", 27, 30, O, 0, nil, false, H, false), 0, "ga off: none, as main")
	check.eq(#Blade.step("a318", 18, 22, O, 0, nil, false, H, false), 0)
	H.sph[5] = { { -90, 33 } }
	check.eq(Blade.step("a314", 27, 28, O, 0, nil, false, H, true)[1].r, 33, "rows with group 5: the held Keyblade's own")
end)

check.run("ga_valor_power0", function()
	check.eq(#Blade.step("a304", 40, 45, O, 0, nil, false, HR, true), 0, "ga: Valor's Power-0 162 rows deflect, never hit")
	check.eq(#Blade.step("a304", 40, 45, O, 0, nil, false, HR, false) > 0, true, "ga off: main (the rows sweep)")
end)

check.run("deflect_hands", function()
	check.eq(ids(Blade.deflect_hands("a304", 50, ATKP, { HR, HL })), "162,162", "both hands' rows")
	check.eq(Blade.deflect_hands("a304", 39, ATKP, { HR, HL }), nil, "before the window")
	check.eq(ids(Blade.deflect_hands("a332", 30, ATKP, { HR, HL })), "162", "the right hand only")
	check.eq(ids(Blade.deflect_hands("a304", 50, ATKP, { HL })), "162", "the left hand's own rows")
	check.eq(Blade.deflect_hands("a314", 10, ATKP, { HR, HL }), nil, "in a form the base rows are not read")
	check.eq(ids(Blade.deflect_hands("a314", 10, ATKP, nil)), "162", "no hands: base Sora")
end)

check.run("ga_latch", function()
	local L, on = Blade.ga_latch(nil, 7, true, true)
	check.eq(on, true)
	L, on = Blade.ga_latch(L, 7, false, false)
	check.eq(on, true, "feature flipped mid-swing: the swing keeps its start value")
	L, on = Blade.ga_latch(L, 8, true, false)
	check.eq(on, false, "the next swing: the new value")
	L, on = Blade.ga_latch(L, 8, false, true)
	check.eq(on, false, "flip back mid-swing")
	local _, on2 = Blade.ga_latch(nil, 9, false, true)
	check.eq(on2, true, "no latch (joined mid-swing): the live value")
	local L2 = Blade.ga_latch(L, 10, true, true)
	check.eq(L2 == L, true, "the latch table is reused (no per-step table)")
end)
-- limit review: Zantetsuken's shape (DATA P_EX100_KH1F.mdlx collision group 20): an upright ellipsoid round him, not the Keyblade
check.run("body_ellipsoid", function()
	Blade.set_data({ a304 = { win = { { 30, 48, 1870, 20, 200, r = 750, h = 300, up = 250 } }, seg = { [29] = { 0, 90, 0, 0, 90, 80 }, [30] = { 0, 90, 0, 0, 90, 80 }, [31] = { 0, 90, 0, 0, 90, 80 } } } }, "limit_r")
	local out = Blade.step("a304", 29, 31, { x = 10, y = 5, z = 20 }, 1, 1, true, { key = "limit_r" }, true)
	check.eq(#out, 2, "one a GFR")
	check.eq(out[1].r, 750); check.eq(out[1].h, 300); check.eq(out[1].body, true)
	check.near(out[1].c.x, 10, 1e-9); check.near(out[1].c.y, 255, 1e-9); check.near(out[1].c.z, 20, 1e-9)
	local function box(x, z) return { x = x, y = -1, z = z }, { x = x + 2, y = 1, z = z + 2 } end
	local c = { x = 0, y = 0, z = 0 }
	local function t(x, z) local a, b = box(x, z) return Blade.sphere_box(c, 750, a, b, 300) end
	check.eq(t(740, 0), true, "wide"); check.eq(t(760, 0), false)
	check.eq(t(0, 290), true, "flat"); check.eq(t(0, 310), false); check.eq(t(600, 250), false, "not a cylinder")
	local a, b = box(0, 310)
	check.eq(Blade.sphere_box(c, 750, a, b), true, "no h: a sphere, as main")
end)

-- ---------------------------------------------------------------- abilities_b task 5: the body moves on the Keyblade's path
check.run("bv_blade_no_double", function() -- Review Focus 3: gen/blade.lua also carries Explosion's body windows
	for _, g6 in ipairs({ false, true }) do
		for _, ga in ipairs({ false, true }) do
			check.eq(#Blade.step("a315", 0, 88, O, 0, nil, g6, nil, ga), 0, "a315 g6 " .. tostring(g6) .. " ga " .. tostring(ga))
		end
		check.eq(#Blade.step("a319", 0, 62, O, 0, nil, g6, nil, true), 0, "a319: its Power-0 window never hits with ga")
	end
end)
check.run("vb_deflect_lookup", function()
	local atkp = { [162] = { power = 0, type = 2 } }
	for g, want in pairs({ [13] = 0, [14] = 1, [31] = 1, [32] = 0 }) do
		local w = Blade.deflect("a319", g, atkp)
		check.eq(w and #w or 0, want, "gfr " .. g)
	end
	check.eq(Blade.deflect("a315", 40, atkp), nil, "Explosion has none")
end)

-- ---------------------------------------------------------------- mixmp: gen/hitlines.lua over the plain lines (D-HIT-1), the server's hits only
check.run("hitlines_laid_over_the_plain_lines", function()
	local function tbl()
		return { a1 = { win = { { 0, 3, 7, 1, 10 } }, seg = { [0] = { 0, 0, 0, 0, 0, 10 }, { 0, 0, 0, 0, 0, 10 }, { 0, 0, 0, 0, 0, 10 } } },
			a2 = { win = {}, seg = {} } }
	end
	local lines = { a1 = { { 0, 0, 0, 0, 0, 90 }, [9] = { 1, 1, 1, 1, 1, 1 } }, gone = { [0] = { 1, 1, 1, 1, 1, 1 } } }
	local t = tbl()
	check.eq(Blade.lay(t, lines), 1, "a GFR past the motion and an unknown motion are left out")
	Blade.set_data(t, "hl")
	local function tip(g) local _, p = Blade.seg("a1", g, "hl") return p.z end
	check.eq(tip(0), 10); check.eq(tip(1), 90); check.eq(tip(2), 10)
	check.eq(Blade.lay(tbl(), nil), 0, "no file = the plain lines"); check.eq(Blade.lay(nil, lines), 0)
	Blade.set_data(nil, "hl")
end)

-- D-BOSS-46: a boss or a Heartless hits Sora on one of the five balls of his body (DATA P_EX100*.mdlx, collision rows 4 to 8), as he hits them on theirs
check.run("a hit on Sora: on the first ball of his body that the attack meets, never at his soles", function()
	local K = require("kh2sora.core.units").KHCM_PER_UNIT
	local function V(x, y, z) return { x = x, y = y, z = z } end
	local l = Blade.body(0, V(100, 200, 50), 0)
	check.eq(#l, 5); check.eq(Blade.BODY[1].bone, 140, "the head comes first in the file")
	check.near((l[1].z - 50) * K, 117.5, 0.01); check.near((l[1].x - 100) * K, 19.5, 0.01, "ahead"); check.near((l[1].y - 200) * K, -10.3, 0.01, "to his right"); check.near(l[1].r * K, 16, 1e-6)
	local t = Blade.body(0, V(100, 200, 50), 90); check.near((t[1].y - 200) * K, 19.5, 0.01, "he looks along y"); check.near((t[1].x - 100) * K, 10.3, 0.01)
	-- a launcher's blade, its ball of 45 cm far under the ground in front of him: his legs are the nearest. The spark was at his soles, and the ground cut it
	local from = V(100 + 200 / K, 200, 50)
	local q, yaw, i = Blade.on_body(l, V(100 + 60 / K, 200, 50 - 80 / K), 45 / K, from, V(100, 200, 50))
	check.eq(i, 2, "a leg"); check.eq((q.z - 50) * K > 28, true, "at " .. (q.z - 50) * K .. " cm"); check.near(math.abs(yaw), 180, 1e-6, "from the attacker to him")
	-- a large ball that meets several: the first in the file, on its side, at its height
	q, yaw, i = Blade.on_body(l, V(100 + 100 / K, 200 - 10.3 / K, 50 + 117.5 / K), 500 / K, from, V(100, 200, 50))
	check.eq(i, 1); check.near((q.x - 100) * K, 19.5 + 16, 0.01); check.near((q.z - 50) * K, 117.5, 0.01)
	-- which ball a sent place is on: its way out of that ball stays the same on another pose
	for n = 1, 5 do
		local b = l[n]
		local k, w = Blade.on_which(l, V(b.x + b.r * 0.6, b.y, b.z - b.r * 0.8)); check.eq(k, n); check.near(w.x, b.r * 0.6, 1e-9); check.near(w.z, -b.r * 0.8, 1e-9)
	end
	-- the forms stand in their own way: Final hovers, Anti crouches
	local Forms = require("kh2sora.core.forms")
	local low, high = Blade.body(Forms.ID.anti, V(0, 0, 0), 0)[1].z * K, Blade.body(Forms.ID.final, V(0, 0, 0), 0)[1].z * K
	check.near(low, 81.4, 0.01); check.near(high, 160.6, 0.01); check.eq(#Blade.body(99, V(0, 0, 0), 0), 5, "one we do not know: as he is without a form")
end)

check.run("sv_boss.lua showHit: Sora on his body, anybody else in his box", function()
	local U = require("kh2sora.core.units")
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/sv_boss.lua", "rb")); local src = f:read("*a"):gsub("\r\n", "\n"); f:close()
	local mt = {}; mt.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, mt) end
	local function V(x, y, z) return setmetatable({ x = x, y = y, z = z }, mt) end
	local sent
	local env = setmetatable({ M = { Blade = Blade, Units = U, BossFight = { handle = function() return 7 end } }, CurTime = function() return 0 end, queueFx = function(_, _, l) sent = l[1] end,
		KH2Sora = { IsSora = function(p) return p.sora end } }, { __index = _G })
	local showHit = setfenv(assert(loadstring(src:match("(local function showHit.-\nend\n)") .. " return showHit")), env)()
	local p = { sora = true, GetPos = function() return V(0, 0, 0) end, GetYaw = function() return 0 end, OBBMins = function() return V(-16, -16, 0) end, OBBMaxs = function() return V(16, 16, 72) end }
	local fight = { ent = { GetPos = function() return V(100, 0, 0) end }, run = {} }
	local low = V(20, 0, -40)
	showHit(fight, { id = 1, rad = 45 }, p, { effect = 6 }, low); check.eq(sent[6] * U.KHCM_PER_UNIT > 28, true, "his leg"); check.near(math.abs(sent[7]), 180, 1e-6)
	p.sora = false; showHit(fight, { id = 1, rad = 45 }, p, { effect = 6 }, low); check.near(sent[6], 0, 1e-6, "a player without KH2's body: his box")
	sent = nil; showHit(fight, { id = 1 }, p, { effect = 0 }, low); check.eq(sent, nil)
end)

check.run("test_contact_kh2", function()
	-- finalfx: KH2's hit spark place (EXE): on the target's own round shape, towards the attack sphere, at its height
	local mn, mx = V(-16, -16, 0), V(16, 16, 72)
	local function at(c, x, y, z, yaw, why)
		local p, t = Blade.contact(c, mn, mx, V(-50, 0, 0))
		check.near(p.x, x, 1e-6, why); check.near(p.y, y, 1e-6, why); check.near(p.z, z, 1e-6, why)
		check.near(t, yaw, 1e-6, why)
	end
	at(V(-40, 0, 36), -16, 0, 36, 0, "outside, half way up: the front of the body")
	at(V(-4, 0, 36), -16, 0, 36, 0, "the sphere's centre is IN the body: still its front, not its inside")
	at(V(0, 9, 36), 0, 16, 36, 0, "the side the sphere is on")
	at(V(-40, 0, 36 + 18), -16 * math.sqrt(0.75), 0, 54, 0, "higher up the shape is thinner")
	at(V(-40, 0, 90), 0, 0, 72, 0, "over it: its top")
	at(V(0, 0, 36), 0, 0, 36, 0, "no side: its middle (KH2's zero vector)")
	-- the turn = from the attacker to the target (EXE), GMod degrees
	local _, t = Blade.contact(V(0, 0, 36), mn, mx, V(0, -30, 0)); check.near(t, 90, 1e-6)
	_, t = Blade.contact(V(0, 0, 36), mn, mx, V(0, 0, 0)); check.eq(t, nil, "he stands in it: no direction")
	local p = Blade.contact(V(0, 60, 10), V(-40, -8, 0), V(40, 8, 20), V(0, 99, 0)); check.near(p.y, 8, 1e-6, "a box of two widths: each its own")
end)
