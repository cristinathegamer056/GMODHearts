-- core/fxflow.lua: KH2's effect steps matched triangle by triangle, and core/fxplay.lua's drawing between them. A made-up element
-- with known particles: which one is born, dies, moves and changes its picture is known here, the matcher must find it.
local check = require("lib.check")
local Flow = require("kh2sora.core.fxflow")
local FX = require("kh2sora.core.fxplay")

local function u16(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
local Q = { 1, 1, 1 / 1024 } -- 1 cm, 1 cm, 1 / 1024 texture
-- quads = { { x, y, z, size, u, v, alpha } ... } -> a batch of 2 triangles each
local function batch(quads, o)
	o = o or {}
	local p, c = {}, {}
	for _, q in ipairs(quads) do
		local C = { { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }
		for _, k in ipairs(C) do
			local s = q[4] or 10
			if o.mesh then
				p[#p + 1] = u16(q[1] + k[1] * s) .. u16(q[2] + k[2] * s) .. u16(q[3]) .. u16(0) .. u16(0)
			else
				p[#p + 1] = u16(q[1]) .. u16(q[2]) .. u16(q[3]) .. u16(k[1] * s) .. u16(k[2] * s)
			end
			c[#c + 1] = u16((q[5] or 0) + (k[1] + 1) * 32) .. u16((q[6] or 0) + (k[2] + 1) * 32) .. string.char(200, 100, 50, q[7] or 255)
		end
	end
	return { tex = o.tex or "fx1", blend = o.blend or 0, flags = o.flags or (o.mesh and 0 or 1), n = #quads * 6, p = table.concat(p),
		c = table.concat(c), q = Q }
end
-- KH2's recording: the step list, every step two frames long, the first one only one frame (the packs' frame 0)
local function element(steps)
	local fr = {}
	for i, s in ipairs(steps) do
		for _ = 1, i == 1 and 1 or 2 do
			local bs = {}
			for j, b in ipairs(s) do bs[j] = { tex = b.tex, blend = b.blend, flags = b.flags, n = b.n, p = b.p, c = b.c, q = b.q } end
			fr[#fr + 1] = { batches = bs }
		end
	end
	return { bone = 1, frames = fr }
end
local function key(b, t) return type(b.tk) == "number" and b.tk or b.tk and b.tk:byte(t) or 0 end
local O, R, U = { x = 0, y = 0, z = 0 }, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }
local K = 1 / require("kh2sora.core.units").KHCM_PER_UNIT
-- the drawn KH x of quad i (the mean of its corners), its alpha, size and u at frame f + u
local function drawn(E, f, u, i)
	local buf, b = {}, E.frames[f + 1].batches[1]
	if b.tk then FX.build_between(buf, b, O, 0, R, U, false, 1, u) else FX.build_batch(buf, b, O, 0, R, U, false, 1) end
	local x, o = 0, (i - 1) * 54
	for v = 0, 5 do x = x + buf[o + v * 9 + 2] / K / 6 end -- the bake's +x (his left) = GMod +y at yaw 0
	return x, buf[o + 9], math.abs(buf[o + 11] - buf[o + 2]), buf[o + 4]
end

check.run("flow_moves_and_is_never_late", function()
	local s = {}
	for k = 0, 5 do s[#s + 1] = { batch({ { 100 * k, 0, 0, 10, 0, 0, 50 + 20 * k }, { 100 * k, 500, 0 } }) } end
	local E = element(s)
	local st = Flow.build(E)
	check.eq(st.paired, 40, "every triangle of the frames that have a next one")
	-- frames 1, 3, 5 .. show step 1, 2, 3 exactly, as KH2; between them the straight way to the next one
	for f = 1, 7, 2 do
		local k = (f + 1) / 2
		check.near(drawn(E, f, 0, 1), 100 * k, 0.01, "on KH2's step: KH2's place")
		check.near(drawn(E, f, 0.5, 1), 100 * k + 25, 0.01)
		check.near(drawn(E, f + 1, 0, 1), 100 * k + 50, 0.01)
		check.near(drawn(E, f + 1, 0.999, 1), 100 * k + 99.95, 0.1)
		local _, a = drawn(E, f + 1, 0, 1)
		check.near(a, 50 + 20 * k + 10, 0.51, "alpha too")
	end
	check.near(drawn(E, 0, 0.5, 1), 50, 0.01, "a step of one frame")
	check.near(drawn(E, 10, 0.9, 1), 500, 0.01, "the last step stays")
	local b = E.frames[2].batches[1]
	check.eq(b.n2p, E.frames[4].batches[1].p, "the other frame's own string: no memory"); check.eq(b.j2, 0); check.eq(b.n1p, nil)
	check.eq(st.bytes <= 40, true, "a byte a triangle where they differ: " .. st.bytes)
end)

check.run("flow_birth_and_death_step", function()
	-- b dies while d is born in the same step: the count stays, the numbers do not
	local E = element({
		{ batch({ { 0, 0, 0 }, { 0, 1000, 0 }, { 0, 2000, 0 } }) },
		{ batch({ { 40, 0, 0 }, { 40, 1000, 0 }, { 40, 2000, 0 } }) },
		{ batch({ { 80, 0, 0 }, { 80, 2000, 0 }, { 80, 3000, 0 } }) },
		{ batch({ { 120, 0, 0 }, { 120, 2000, 0 }, { 120, 3000, 0 } }) } })
	Flow.build(E)
	check.near(drawn(E, 2, 0, 1), 60, 0.01)
	check.near(drawn(E, 2, 0, 2), 40, 0.01, "the dying one stays on its last step")
	check.near(drawn(E, 2, 0, 3), 60, 0.01, "the third becomes the second")
	check.near(drawn(E, 3, 0, 3), 80, 0.01, "the new one starts on KH2's place")
	check.near(drawn(E, 3, 0.5, 3), 90, 0.01)
end)

check.run("flow_each_value_has_its_own_step", function()
	-- the place changes on the odd frames, the size on the even ones (sora.1's dots)
	local fr = {}
	for f = 0, 9 do
		local pos, size = math.floor((f + 1) / 2), math.floor(f / 2)
		fr[f + 1] = { batches = { batch({ { pos * 60, 0, 0, 20 + size * 4 } }) } }
	end
	local E = { frames = fr }
	Flow.build(E)
	check.eq(E.frames[4].batches[1].tk % 16, 1 + 4 * 2, "frame 3: the place begins its step, the size is half through")
	for f = 2, 6 do
		local x, _, s = drawn(E, f, 0.5, 1)
		check.near(x, (f + 0.5 + 1) / 2 * 60, 0.6, "a straight run, frame " .. f)
		check.near(s, (20 + (f + 0.5) / 2 * 4) * 2 * K, 0.1)
	end
end)

check.run("flow_pictures_and_jumps_stay_steps", function()
	local function run(list)
		local s = {}
		for _, q in ipairs(list) do s[#s + 1] = { batch({ q }) } end
		local E = element(s)
		Flow.build(E)
		return E
	end
	local E = run({ { 0, 0, 0, 10, 0 }, { 10, 0, 0, 10, 128 }, { 20, 0, 0, 10, 256 }, { 30, 0, 0, 10, 384 } }) -- 1 / 8 a step
	check.eq(math.floor(key(E.frames[4].batches[1], 1) / 64), 0, "a flipbook")
	check.eq(key(E.frames[4].batches[1], 1) % 4, 1, "while it moves")
	E = run({ { 0, 0, 0, 10, 0 }, { 0, 0, 0, 10, 40 }, { 0, 0, 0, 10, 80 }, { 0, 0, 0, 10, 120 } }) -- a scroll
	check.eq(math.floor(key(E.frames[4].batches[1], 1) / 64), 1, "a scroll")
	local _, _, _, u = drawn(E, 4, 0, 1)
	check.near(u, 100 / 1024, 1e-6)
	E = run({ { 0, 0, 0, 10, 900 }, { 0, 0, 0, 10, 940 }, { 0, 0, 0, 10, 980 - 1024 }, { 0, 0, 0, 10, 1020 - 1024 } })
	_, _, _, u = drawn(E, 2, 0, 1)
	check.near(u, 960 / 1024, 1e-6, "over the texture's edge the short way")
	E = run({ { 0, 0, 0, 10 }, { 0, 0, 0, 45 }, { 0, 0, 0, 12 }, { 0, 0, 0, 14 } })
	check.eq(math.floor(key(E.frames[2].batches[1], 1) / 4) % 4, 0, "a twinkle (more than twice the size)")
	check.eq(math.floor(key(E.frames[4].batches[1], 1) / 4) % 4, 1)
	E = run({ { 0, 0, 0, 10 }, { 900, 0, 0, 10 } })
	check.eq(E.frames[1].batches[1].tk, nil, "too far in one step")
end)

check.run("flow_billboard_flag_cut", function()
	-- one list of triangles the recording cuts at another place each step
	local function q(x, i) return { x, i * 300, 0 } end
	local m = { mesh = true, tex = "fx4" }
	local m1 = { mesh = true, tex = "fx4", flags = 1 }
	local E = element({ { batch({ q(0, 1), q(0, 2), q(0, 3) }, m) }, { batch({ q(30, 1), q(30, 2) }, m), batch({ q(30, 3) }, m1) },
		{ batch({ q(60, 1) }, m1), batch({ q(60, 2), q(60, 3) }, m) } })
	local st = Flow.build(E)
	check.eq(st.paired, 6 * 4)
	local A = E.frames[2].batches
	check.eq(A[1].tk, 1); check.eq(A[2].tk, 1)
	check.eq(#A[1].n2p, 180, "in two batches of that step: the list of both"); check.eq(A[1].j2, 0); check.eq(A[2].n2p, E.frames[4].batches[2].p); check.eq(A[2].j2, 2)
	local buf = {}
	FX.build_between(buf, A[2], O, 0, R, U, false, 1, 1)
	check.near(buf[2] / K, 45 - 10, 0.01)
end)

check.run("flow_keeps_the_push", function() -- two batches alike but for how near they are drawn are no one group, and the packed twin has it
	local v = {}
	for i = 0, 2 do for k = 1, 11 do v[i * 11 + k] = i + k end end
	local e = { frames = {} }
	for f = 1, 6 do e.frames[f] = { batches = { { tex = "a", blend = 0, flags = 1, verts = v }, { tex = "a", blend = 0, flags = 1, verts = v, push = -80 } } } end
	local E = Flow.packed(e)
	check.eq(E.frames[1].batches[2].push, -80); check.eq(E.frames[1].batches[1].push, nil)
	check.eq(Flow.build(E) ~= nil, true); check.eq(E.frames[3].batches[2].push, -80); check.eq(#E.frames[3].batches, 2)
end)

check.run("between_is_build_batch_on_the_step", function()
	local E = element({ { batch({ { 3, 5, 7 }, { -9, 80, 4 } }) }, { batch({ { 30, 5, 7 }, { -9, 99, 4 } }) }, { batch({ { 60, 5, 7 }, { -9, 120, 4 } }) } })
	Flow.build(E)
	for _, bound in ipairs({ false, true }) do
		for _, alpha in ipairs({ 1, 0.4 }) do
			local a, b, bt = {}, {}, E.frames[2].batches[1]
			local P, RR = { x = 10, y = 20, z = 30 }, { x = 0.6, y = -0.8, z = 0 }
			check.eq(FX.build_batch(a, bt, P, 33, RR, U, bound, alpha), FX.build_between(b, bt, P, 33, RR, U, bound, alpha, 0))
			check.eq(#a, #b)
			for i = 1, #a do check.near(b[i], a[i], 1e-9, "value " .. i) end
		end
	end
end)

check.run("flow_slices_and_survives_odd_input", function()
	local n = 0
	local s = {}
	for k = 1, 6 do
		local l = {}
		for i = 1, 300 do l[i] = { k * 10, i * 50, 0 } end
		s[k] = { batch(l) }
	end
	local E = element(s)
	Flow.build(E, function() n = n + 1 end)
	check.eq(n > 50, true, "pauses: " .. n)
	for _, e in ipairs({ { frames = {} }, { frames = { { batches = {} } } }, { frames = { { batches = {} }, { batches = { batch({}) } }, { batches = {} } } } }) do
		Flow.build(e)
		check.eq(e.flow, true)
	end
end)

check.run("flow_plain_elements", function()
	-- gen/fx.lua's sparks: plain numbers; packed() makes the packed twin once
	local function fr(x) return { batches = { { tex = "fx3", blend = 0, flags = 1, verts = { x, 0, 0, -1.5, 1, 0, 0, 255, 0, 0, 255, x, 0, 0, 1.5, 1, 0.25, 0, 255, 0, 0, 255, x, 0, 0, 0, -1, 0, 0.25, 255, 0, 0, 128 } } } } end
	local e = { bound = true, frames = { fr(0), fr(1), fr(1), fr(2), fr(2), fr(3) } }
	local E = Flow.packed(e)
	check.eq(E.bound, true); check.eq(#E.frames, 6)
	local a, b = {}, {}
	FX.build_batch(a, e.frames[4].batches[1], O, 0, R, U, true, 1)
	FX.build_batch(b, E.frames[4].batches[1], O, 0, R, U, true, 1)
	for i = 1, #a do check.near(b[i], a[i], 1e-3, "value " .. i) end
	Flow.build(E)
	check.eq(E.frames[2].batches[1].tk, 1)
end)

-- our notes (decided, 2026-12-21): "FX smooth failed: core/fxflow.lua:71: attempt to index local 'frame' (a nil value)": the boss's
-- loader (core/bossfxload.lua trim) takes the late frames of a large element away while its smoothing is still at work
check.run("the boss's loader takes frames away while an element is smoothed: it stops, no error, and what is left is drawable", function()
	local Load = require("kh2sora.core.bossfxload")
	local steps = {}
	for i = 0, 29 do steps[#steps + 1] = { batch({ { i * 4, 0, 0 }, { 0, i * 4, 50 } }) } end
	local ms, made = 0, 0
	local function clock() return ms end
	local function load(_, pause)
		made = made + 1
		local E, all = { bone = 1, frames = {}, count = 59, bytes = 0 }, element(steps).frames
		for i, f in ipairs(all) do
			E.frames[i] = f
			E.bytes = E.bytes + 10000
			pause(E)
		end
		return E
	end
	for _, at in ipairs({ 1, 5, 20, 40, 50 }) do -- pauses into the smoothing
		local L = Load.new({ small = 1, prefix = 10, lead = 5, soon = 20, limit = 1e9, keep = 1 })
		Load.add(L, "big")
		Load.use(L, "big", 58, 0)
		Load.pump(L, load, function() return 1e6 end, clock, 1e9)
		local E = Load.get(L, "big")
		check.eq(#E.frames, 59); check.eq(E.flow, nil, "whole: it may be smoothed")
		local n = 0
		local co = coroutine.create(function() return Flow.build(E, function() n = n + 1 if n == at then coroutine.yield() end end) end)
		check.eq(coroutine.resume(co), true); check.eq(coroutine.status(co), "suspended", "pause " .. at)
		L.limit = 150000
		Load.trim(L, 9)
		check.eq(#E.frames, 10, "its late frames are gone")
		local ok, st, why = coroutine.resume(co)
		check.eq(ok, true, "no error: " .. tostring(st))
		check.eq(st, false); check.eq(why, "cut")
		check.eq(E.flow, true, "not asked for again: this copy is not whole")
		local out = {}
		for f = 1, #E.frames do -- the ones it keeps draw, smoothed or in KH2's steps
			local b = E.frames[f].batches[1]
			if b.tk then FX.build_between(out, b, { x = 0, y = 0, z = 0 }, 0, { x = 1, y = 0, z = 0 }, { x = 0, y = 0, z = 1 }, false, 1, 0.5, 1) end
		end
		-- it plays again: decoded anew, and that copy is smoothed to its end
		L.limit = 1e9
		Load.use(L, "big", 58, 10)
		Load.pump(L, load, function() return 1e6 end, clock, 1e9)
		local E2 = Load.get(L, "big")
		check.eq(#E2.frames, 59); check.eq(E2.flow, nil)
		check.eq(Flow.build(E2).tris > 0, true); check.eq(E2.flow, true)
	end
	check.eq(made, 10)
end)

check.run("an element the loader has already cut when its turn comes is left alone", function()
	local E = element({ { batch({ { 0, 0, 0 } }) }, { batch({ { 8, 0, 0 } }) }, { batch({ { 16, 0, 0 } }) } })
	E.flow, E.frames[4], E.frames[5] = true, nil, nil
	local st, why = Flow.build(E)
	check.eq(st, false); check.eq(why, "cut"); check.eq(E.frames[1].batches[1].tk, nil)
end)

-- the Drive's ball (sora.1): a mesh that faces the camera, every corner in the offset and the way forward, turned by 45 degrees a step
local function meshBall(turn, r)
	local function i16(v) v = math.floor(v + 0.5) % 65536 return string.char(v % 256, math.floor(v / 256)) end
	local p, c, f = {}, {}, {}
	local function corner(i, j)
		local t, a = i * math.pi / 6, j * math.pi / 6
		local x, y, z = math.sin(t) * math.cos(a), math.sin(t) * math.sin(a), math.cos(t)
		x, y = x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn)
		p[#p + 1] = i16(0) .. i16(112) .. i16(0) .. i16(x * r) .. i16(y * r)
		c[#c + 1] = i16(0) .. i16(0) .. string.char(255, 255, 255, 255)
		f[#f + 1] = i16(z * r)
	end
	for i = 0, 5 do for j = 0, 11 do
		corner(i, j) corner(i + 1, j) corner(i, j + 1)
		corner(i, j + 1) corner(i + 1, j) corner(i + 1, j + 1)
	end end
	return { tex = nil, blend = 0, flags = 1, n = #p, p = table.concat(p), c = table.concat(c), f = table.concat(f), q = { 1, 1, 1 / 1024 } }
end
local function ballAt(step, u) -- every corner's distance from the middle while the mesh turns by `step` a KH2 step (two frames each)
	local E = { frames = {} }
	for k = 0, 7 do E.frames[k + 1] = { batches = { meshBall(math.floor(k / 2) * step, 160) } } end
	Flow.build(E)
	local b, buf, out = E.frames[3].batches[1], {}, {}
	FX.draw_batch(buf, b, { pos = O, yaw = 0, alpha = 1, u = u, inst = { e = E } }, R, U, true)
	local K = require("kh2sora.core.units").KHCM_PER_UNIT
	for v = 0, b.n - 1 do
		local x, y, z = buf[v * 9 + 1] * K, buf[v * 9 + 2] * K, buf[v * 9 + 3] * K - 112
		out[v + 1] = { x, y, z, math.sqrt(x * x + y * y + z * z) }
	end
	return out, b
end
check.run("fxflow_ball: a mesh that turns fast steps as one piece, no triangle torn out of it; a slow one runs as one piece", function()
	local at0 = ballAt(math.pi / 4, 0)
	for _, u in ipairs({ 0.3, 0.8 }) do
		for v, w in ipairs((ballAt(math.pi / 4, u))) do for k = 1, 3 do check.near(w[k], at0[v][k], 1e-3) end end
	end
	local a, b = ballAt(0.1, 0), ballAt(0.1, 0.9)
	local most = 0
	for v, w in ipairs(b) do
		check.near(w[4], 160, 1.5, "still round")
		most = math.max(most, math.abs(w[1] - a[v][1]) + math.abs(w[2] - a[v][2]) + math.abs(w[3] - a[v][3]))
	end
	check.eq(most > 3, true, "it runs")
	-- one that turns towards the camera: the way forward runs with it
	local E, K = { frames = {} }, require("kh2sora.core.units").KHCM_PER_UNIT
	for k = 0, 7 do
		local m, s = meshBall(0, 160), {}
		for i = 1, m.n do s[i] = m.f:sub(i * 2 - 1, i * 2) end
		m.f = meshBall(0, 160 - 8 * math.floor(k / 2)).f; m.p = meshBall(0, 160 - 8 * math.floor(k / 2)).p
		E.frames[k + 1] = { batches = { m } }
	end
	Flow.build(E)
	local buf, m = {}, E.frames[3].batches[1]
	FX.draw_batch(buf, m, { pos = O, yaw = 0, alpha = 1, u = 0, inst = { e = E } }, R, U, true)
	local r0 = math.sqrt((buf[1] * K) ^ 2 + (buf[2] * K) ^ 2 + (buf[3] * K - 112) ^ 2)
	FX.draw_batch(buf, E.frames[4].batches[1], { pos = O, yaw = 0, alpha = 1, u = 0, inst = { e = E } }, R, U, true)
	local r1 = math.sqrt((buf[1] * K) ^ 2 + (buf[2] * K) ^ 2 + (buf[3] * K - 112) ^ 2)
	check.near(r0, 152, 0.1); check.near(r1, 148, 0.1, "half a step on, at the pole too, which has nothing but the way forward")
end)

-- a light of four quarters (KH2 mirrors one quarter of the picture four ways: his defeat, the pillars' flash): { x, y, size, alpha }
local function lights(list)
	local p, c = {}, {}
	for _, l in ipairs(list) do
		for _, m in ipairs({ { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, -1 } }) do
			for _, k in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 0 }, { 1, 1 }, { 0, 1 } }) do
				p[#p + 1] = u16(l[1]) .. u16(l[2]) .. u16(0) .. u16(m[1] * k[1] * l[3]) .. u16(m[2] * k[2] * l[3])
				c[#c + 1] = u16(k[1] * 512) .. u16(k[2] * 512) .. string.char(255, 255, 255, l[4] or 255)
			end
		end
	end
	return { tex = "fx1", blend = 0, flags = 1, n = #p, p = table.concat(p), c = table.concat(c), q = Q }
end
-- the four quarters of light i at frame f + u: do they still meet in its middle, are they of one size and one brightness?
local function quarters(E, f, u, i)
	local buf, b, mid, ends = {}, E.frames[f + 1].batches[1], {}, {}
	FX.draw_batch(buf, b, { pos = O, yaw = 0, alpha = 1, u = u, inst = { e = E } }, R, U, true)
	for m = 0, 3 do
		local o = ((i - 1) * 24 + m * 6) * 9
		mid[m + 1] = { buf[o + 2] / K, buf[o + 3] / K, buf[o + 9] }
		ends[m + 1] = math.abs(buf[o + 11] - buf[o + 2]) / K
	end
	for m = 2, 4 do
		for k = 1, 3 do check.near(mid[m][k], mid[1][k], 1e-6, ("frame %d + %.1f, light %d, quarter %d, %d"):format(f, u, i, m, k)) end
		check.near(ends[m], ends[1], 1e-6, ("size, frame %d + %.1f, light %d, quarter %d"):format(f, u, i, m))
	end
	return ends[1], mid[1][3]
end
check.run("flow_quarters: a light of four quarters runs, grows and fades as one, also when others are born and die beside it", function()
	local s = {}
	for k = 0, 6 do
		local l = {}
		for j = k, k + 2 do l[#l + 1] = { 40 * (j % 3), 30 * (j % 2), 20 + 25 * (j - k) + 10 * (j % 2), 250 - 90 * (j - k) } end -- a new small one behind, the first one gone
		l[#l + 1] = { 300, 0, 40 + 8 * k, 200 - 10 * k } -- one that lives on
		s[#s + 1] = { lights(l) }
	end
	local E = element(s)
	Flow.build(E)
	for f = 1, 9 do for _, u in ipairs({ 0.3, 0.8 }) do for i = 1, 4 do quarters(E, f, u, i) end end end
	local a, b = quarters(E, 3, 0, 4), quarters(E, 3, 0.8, 4)
	check.eq(b > a + 1, true, "the living one is still smooth")
	-- one that grows more than twice in a step, askew: all of it steps
	s = {}
	for k = 0, 4 do s[#s + 1] = { lights({ { 10 * k, 0, math.floor(10 * 2.2 ^ k) } }) } end
	E = element(s); Flow.build(E)
	for f = 1, 6 do quarters(E, f, 0.6, 1) end
end)

-- D-FX-24: his defeat's lightning (B_EX390 0, frames 93 to 101): one strip that faces the camera and takes another shape each step; where it falls far
-- the strip's parts turn more than the limit of a sprite
local function bolt(h)
	local p, c = {}, {}
	local function put(i, w) -- column i, above / on / under the line
		p[#p + 1] = u16(0) .. u16(0) .. u16(0) .. u16(-60 + 10 * i) .. u16(h[i + 1] + 40 * w)
		c[#c + 1] = u16(64 * i) .. u16(256 + 256 * w) .. string.char(200, 200, 90, w == 0 and 250 or 0)
	end
	for i = 0, #h - 2 do
		for _, k in ipairs({ { 1, 1 }, { 1, 0 }, { 0, 1 }, { 0, 1 }, { 1, 0 }, { 0, 0 }, { 1, 0 }, { 1, -1 }, { 0, 0 }, { 0, 0 }, { 1, -1 }, { 0, -1 } }) do put(i + k[1], k[2]) end
	end
	return { tex = "fx1", blend = 0, flags = 1, n = #p, p = table.concat(p), c = table.concat(c), q = Q }
end
check.run("flow_bolt: a strip that changes its shape stays one strip between two steps", function()
	local shapes = { { 0, 5, 20, 40, 60, 90, 100, 70, 40, 20, 5, 0 }, { 0, 10, 30, 55, 80, 60, 10, -20, -30, -10, 0, 0 }, { 0, 8, 25, 50, 70, 80, 40, 0, -10, 0, 0, 0 },
		{ 0, 0, 10, 20, 50, 100, 110, 90, 60, 20, 0, 0 } }
	local s = {}
	for k = 1, 4 do s[k] = { bolt(shapes[k]) } end
	local E = element(s)
	Flow.build(E)
	for f = 1, 5 do for _, u in ipairs({ 0.4, 0.8 }) do
		local buf, b, seen = {}, E.frames[f + 1].batches[1], {}
		FX.draw_batch(buf, b, { pos = O, yaw = 0, alpha = 1, u = u, inst = { e = E } }, R, U, true)
		for v = 0, b.n - 1 do
			local key, o = b.p:sub(v * 10 + 1, v * 10 + 10), v * 9
			if seen[key] then for k = 1, 3 do check.near(buf[o + k], seen[key][k], 1e-6, ("frame %d + %.1f corner %d"):format(f, u, v)) end end
			seen[key] = { buf[o + 1], buf[o + 2], buf[o + 3] }
		end
	end end
end)
