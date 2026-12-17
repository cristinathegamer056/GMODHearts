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
	check.eq(E.frames[2].batches[1].tp, E.frames[4].batches[1].p, "no new string: no memory")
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
	check.eq(#A[1].tp, 120); check.eq(#A[2].tp, 60); check.eq(#A[2].tc, 48)
	local buf = {}
	FX.build_between(buf, A[2], O, 0, R, U, false, 1, 1)
	check.near(buf[2] / K, 45 - 10, 0.01)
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
