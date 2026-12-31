-- Tests for core/fxplay.lua (FX plan task 3): spark playback of the baked effect recordings. Small made-up fixtures only
-- (never gen/fx.lua, which is KH2-derived and git-ignored).
local check = require("lib.check")
local FX = require("kh2sora.core.fxplay")
local Units = require("kh2sora.core.units")

local function elem(n, extra)
	local fr = {}
	for i = 1, n do fr[i] = { batches = {} } end
	for k, v in pairs(extra or {}) do fr[k] = v end
	return { frames = fr }
end

local function data(hz, n)
	return { frameHz = hz, elements = { hit = elem(n or 50), kiseki = elem(4), other = elem(3) } }
end

local P0 = { x = 0, y = 0, z = 0 }

local function frame_at(p, t)
	local l = FX.frames(p, t)
	return l[1] and l[1].frame
end

check.run("fxplay_frame_index", function()
	local p = FX.new(data(30), {})
	check.eq(FX.spawn(p, "hit", P0, 0, 0), true)
	check.eq(frame_at(p, 0.05), 1)
	check.eq(frame_at(p, 0.034), 1)
	check.eq(frame_at(p, 0.033), 0)
	check.eq(FX.frames(p, 0.05)[1].elem, "hit")
	local q = FX.new(data(60), {})
	FX.spawn(q, "hit", P0, 0, 0)
	check.eq(frame_at(q, 0.017), 1)
	check.eq(frame_at(q, 0.016), 0)
	-- spawn at a later time counts from there
	local r = FX.new(data(30), {})
	FX.spawn(r, "hit", P0, 0, 10)
	check.eq(frame_at(r, 10.05), 1)
end)

-- D-FX-19: KH2's own colours as the look before had them
check.run("fxplay_cut_full", function()
	local buf = { 1, 2, 3, 4, 5, 128, 64, 0, 200, 1, 2, 3, 4, 5, 255, 129, 1, 7, 9, 9, 9, 9, 9, 100, 100, 100, 9 }
	FX.cut_full(buf, 2)
	check.eq(table.concat(buf, " "), "1 2 3 4 5 255 128 0 200 1 2 3 4 5 255 255 2 7 9 9 9 9 9 100 100 100 9")
end)

-- D-FX-19: a solid draw shows its front only: clockwise as the eye sees it
check.run("fxplay_front", function()
	local function tri(red, ...)
		local out = {}
		for _, p in ipairs({ ... }) do for _, x in ipairs({ p[1], p[2], p[3], 0, 0, red, 0, 0, 255 }) do out[#out + 1] = x end end
		return out
	end
	local A, B, C = { 10, 0, 0 }, { 10, 0, 1 }, { 10, 1, 0 } -- seen from the origin: B is up, C to the left
	local buf = {}
	for _, t in ipairs({ tri(1, A, B, C), tri(2, A, C, B), tri(3, A, B, C), tri(4, A, C, B) }) do for _, x in ipairs(t) do buf[#buf + 1] = x end end
	local function reds(n) local r = {} for i = 1, n, 3 do r[#r + 1] = buf[(i - 1) * 9 + 6] end return table.concat(r, " ") end
	local was = { unpack(buf) }
	local n = FX.front(buf, 12, { x = 0, y = 0, z = 0 })
	check.eq(n, 6); check.eq(reds(n), "2 4")
	for i, x in ipairs(was) do buf[i] = x end
	n = FX.front(buf, 12, { x = 20, y = 0, z = 0 })
	check.eq(n, 6); check.eq(reds(n), "1 3", "from behind: the others")
	check.eq(FX.front(buf, 0, P0), 0)
end)

-- kbhit: KH2 draws a part nearer in depth and leaves the picture as it is (its vertex shader: only z comes from the shifted matrix)
check.run("fxplay_nearer", function()
	local eye, fwd = { x = 5, y = -2, z = 40 }, { x = 0.6, y = 0, z = -0.8 }
	local function depth(x, y, z) return (x - eye.x) * fwd.x + (y - eye.y) * fwd.y + (z - eye.z) * fwd.z end
	local pts = { { 100, 30, -20 }, { 80, -10, 0 }, { 60, 5, 10 } }
	local function put() local b = {} for i, p in ipairs(pts) do for k = 1, 9 do b[(i - 1) * 9 + k] = p[k] or k end end return b end
	for _, push in ipairs({ -80, -30, 50 }) do
		local b = put()
		FX.nearer(b, 3, eye, fwd, push)
		for i, p in ipairs(pts) do
			local o = (i - 1) * 9
			local d, n = depth(p[1], p[2], p[3]), depth(b[o + 1], b[o + 2], b[o + 3])
			check.near(n, math.max(d + Units.khcm_to_u(push), FX.NEAREST), 1e-6, "depth")
			for k, c in ipairs({ "x", "y", "z" }) do check.near((b[o + k] - eye[c]) / n, (p[k] - eye[c]) / d, 1e-9, "the same way from the eye") end
			for k = 4, 9 do check.eq(b[o + k], k) end
		end
	end
	local b = put()
	b[1], b[2], b[3] = eye.x + fwd.x, eye.y, eye.z + fwd.z -- at the eye already
	FX.nearer(b, 1, eye, fwd, -80); check.near(b[1], eye.x + fwd.x, 1e-9)
end)

check.run("fxplay_toward", function() -- a shift along the owner's axes, as far as the view goes along it
	local z = { 0, 0, -50 } -- back to where he looks from
	check.near(FX.toward(z, 0, nil, { x = 1, y = 0, z = 0 }), -50, 1e-9, "yaw 0 looks along +x")
	check.near(FX.toward(z, 90, nil, { x = 1, y = 0, z = 0 }), 0, 1e-9); check.near(FX.toward(z, 90, nil, { x = 0, y = -1, z = 0 }), 50, 1e-9)
	check.near(FX.toward({ 0, 30, 0 }, 77, nil, { x = 0, y = 0, z = -1 }), -30, 1e-9)
	local basis = { x = { x = 0, y = 0, z = 1 }, y = { x = 1, y = 0, z = 0 }, z = { x = 0, y = 1, z = 0 } }
	check.near(FX.toward({ 7, 30, 0 }, 77, basis, { x = 0, y = 0, z = 1 }), 7, 1e-9)
end)

check.run("fxplay_ends", function()
	for _, hz in ipairs({ 30, 60 }) do
		local p = FX.new(data(hz, 50), {})
		FX.spawn(p, "hit", P0, 0, 0)
		check.eq(#FX.frames(p, 50 / hz - 0.001), 1)
		check.eq(#FX.frames(p, 50 / hz), 0)
		check.eq(#FX.frames(p, 0.0), 0, "freed instances stay freed")
	end
end)

check.run("fxplay_frame_independent", function()
	-- drive the player every tick at 60, 144 and 300 calls/s; at the shared times j/12 s the frame must be the same
	-- at every rate (60 Hz recording: 5 frames per 1/12 s)
	local got = {}
	for _, rate in ipairs({ 60, 144, 300 }) do
		local p = FX.new(data(60, 500), {})
		FX.spawn(p, "hit", P0, 0, 0)
		got[rate] = {}
		for i = 0, rate - 1 do
			local l = FX.frames(p, i / rate)
			if (i * 12) % rate == 0 then got[rate][i * 12 / rate] = l[1].frame end
		end
	end
	for j = 0, 11 do
		check.eq(got[144][j], got[60][j], "144 vs 60 at j " .. j)
		check.eq(got[300][j], got[60][j], "300 vs 60 at j " .. j)
		check.eq(got[60][j], 5 * j, "j " .. j)
	end
end)

check.run("fxplay_zero_slots_no_hang", function()
	local p = FX.new(data(60), { slots = 0 })
	check.eq(FX.spawn(p, "hit", P0, 0, 0), false)
	check.eq(#FX.frames(p, 0), 0)
	local q = FX.new(data(60), { slots = -3 })
	check.eq(FX.spawn(q, "hit", P0, 0, 0), false)
end)

check.run("fxplay_slot_cap", function()
	local p = FX.new(data(60, 500), { slots = 32 })
	for i = 1, 33 do FX.spawn(p, "hit", { x = i, y = 0, z = 0 }, 0, i * 0.001) end
	local l = FX.frames(p, 0.04)
	check.eq(#l, 32)
	local xs = {}
	for _, e in ipairs(l) do xs[e.pos.x] = true end
	check.eq(xs[1], nil, "the oldest was recycled")
	check.eq(xs[33], true)
	check.eq(xs[2], true)
	-- default slot count is Params.fxSlots
	local d = FX.new(data(60, 500), nil)
	for i = 1, 40 do FX.spawn(d, "hit", P0, 0, 0) end
	check.eq(#FX.frames(d, 0), 32)
end)

check.run("fxplay_no_data", function()
	local p = FX.new(nil, {})
	check.eq(FX.spawn(p, "hit", P0, 0, 0), false)
	check.eq(#FX.frames(p, 0), 0)
	local q = FX.new(data(60), {})
	check.eq(FX.spawn(q, "nope", P0, 0, 0), false)
	check.eq(#FX.frames(q, 0), 0)
end)

check.run("fxplay_kiseki_is_not_a_spark", function()
	local p = FX.new(data(60), {})
	check.eq(FX.spawn(p, "kiseki", P0, 0, 0), false)
	check.eq(#FX.frames(p, 0), 0)
	check.eq(FX.spawn(p, "other", P0, 0, 0), true)
end)

local function one(verts, flags, tex)
	return { batches = { { tex = tex, blend = 0, flags = flags or 0, verts = verts } } }
end

check.run("fxplay_build_yaw", function()
	-- KH2 +z forward: GMod yaw 0 = +x, 90 = +y; 254 KH cm = 100 u
	local f = one({ 0, 0, 254, 0, 0, 0.5, 0.25, 255, 128, 64, 32 })
	local R, U = { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }
	local function at(yaw)
		local b = FX.build(f, { x = 10, y = 20, z = 30 }, yaw, R, U)[1]
		return b.verts
	end
	local v = at(0)
	check.near(v[1], 110, 1e-9); check.near(v[2], 20, 1e-9); check.near(v[3], 30, 1e-9)
	v = at(90)
	check.near(v[1], 10, 1e-9); check.near(v[2], 120, 1e-9)
	check.eq(v[4], 0.5); check.eq(v[5], 0.25)
	check.eq(v[6], 255); check.eq(v[9], 32)
	check.eq(#v, 9)
	-- +y up stays up
	local g = one({ 0, 254, 0, 0, 0, 0, 0, 1, 1, 1, 1 })
	local w = FX.build(g, P0, 33, R, U)[1].verts
	check.near(w[3], 100, 1e-9); check.near(w[1], 0, 1e-9)
end)

check.run("fxplay_build_offset", function()
	-- billboard offset (flags bit 0) along the view's right / up; GMod right here = -y, up = +z
	local f = one({ 0, 0, 0, 254, 508, 0, 0, 1, 1, 1, 1 }, 1)
	local v = FX.build(f, P0, 0, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 })[1].verts
	check.near(v[1], 0, 1e-9); check.near(v[2], -100, 1e-9); check.near(v[3], 200, 1e-9)
	-- no offset flag: ox, oy ignored
	local g = one({ 0, 0, 0, 254, 508, 0, 0, 1, 1, 1, 1 }, 0)
	local w = FX.build(g, P0, 0, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 })[1].verts
	check.near(w[2], 0, 1e-9); check.near(w[3], 0, 1e-9)
end)

check.run("fxplay_bound_element", function()
	-- a bound element's vertex is final in the bake too (builder/gmod/fxdata.py convert_batch turned it: +y up, +z forward). It was
	-- turned a second time here: all 106 elements bound to his origin stood upside down under the floor (magic2.live, Reflect)
	local d = { frameHz = 60, elements = { b = { bound = true, frames = {
		one({ 254, 254, 254, 0, 0, 0, 0, 1, 1, 1, 1 }) } } } }
	local p = FX.new(d, {})
	check.eq(FX.spawn(p, "b", P0, 0, 0), true)
	local l = FX.frames(p, 0)
	check.eq(l[1].bound, true)
	local v = FX.build(l[1].frame_data, l[1].pos, l[1].yaw, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }, l[1].bound)[1].verts
	-- (254, 254, 254) KH cm: 100 u before him, 100 u to his left (GMod +y) and 100 u over his origin
	check.near(v[1], 100, 1e-9); check.near(v[2], 100, 1e-9); check.near(v[3], 100, 1e-9)
	-- an unbound element: the same
	local u = FX.build(one({ 254, 254, 254, 0, 0, 0, 0, 1, 1, 1, 1 }), P0, 0, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 })[1].verts
	check.near(u[1], 100, 1e-9); check.near(u[2], 100, 1e-9); check.near(u[3], 100, 1e-9)
end)

check.run("fxplay_untextured_batch", function()
	local f = one({ 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1 }, 0, nil)
	local b = FX.build(f, P0, 0, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 })
	check.eq(#b, 1)
	check.eq(b[1].tex, nil)
	check.eq(b[1].blend, 0)
	local t = FX.build(one({ 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1 }, 0, "fx3"), P0, 0, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 })
	check.eq(t[1].tex, "fx3")
end)

check.run("fxplay_follow_moves", function()
	local p = FX.new(data(60), {})
	FX.spawn(p, "hit", P0, 0, 0, "p1")
	FX.spawn(p, "other", { x = 1, y = 2, z = 3 }, 5, 0, "p2")
	check.eq(FX.move(p, "p1", { x = 9, y = 8, z = 7 }, 90), 1)
	local l = FX.frames(p, 0.001)
	check.eq(l[1].pos.x, 9)
	check.eq(l[1].yaw, 90)
	check.eq(l[2].pos.x, 1, "another key unmoved")
	check.eq(FX.move(p, "none", P0, 0), 0)
end)

-- A stale or missing gen/fx.lua: cl_fx.lua then has no player (nil) or a player with old data. Never an error.
check.run("fxplay_nil_player_and_stale_data", function()
	check.eq(FX.move(nil, "p1", P0, 0), 0)
	check.eq(FX.spawn(nil, "hit", P0, 0, 0, "p1"), false)
	check.eq(#FX.frames(nil, 1), 0)
	local p = FX.new({ frameHz = 60, elements = {} }, {}) -- old build: no aerialrec element
	check.eq(FX.spawn(p, "aerialrec", P0, 0, 0, "p1"), false)
	check.eq(FX.move(p, "p1", P0, 0), 0)
	check.eq(#FX.frames(p, 1), 0)
	local q = FX.new({}, {}) -- stale table without elements
	check.eq(FX.spawn(q, "hit", P0, 0, 0), false)
	check.eq(#FX.frames(FX.new(nil, {}), 1), 0)
end)

-- fxhook: a pack element (core/fxpack.lua) is given directly, with an owner / tag for the loop cut and an alpha fade
local function packElem(n, loop)
	local e = elem(n)
	e.loop = loop or nil
	return e
end

check.run("fxplay_spawn_given_element", function()
	local p = FX.new(nil, {}) -- no gen/fx.lua: a given element still plays
	check.eq(FX.spawn(p, "valor.13", P0, 0, 0, nil, { e = packElem(10) }), true)
	local l = FX.frames(p, 0.001)
	check.eq(#l, 1)
	check.eq(l[1].elem, "valor.13")
	check.eq(l[1].alpha, 1)
	check.eq(l[1].inst ~= nil, true)
	check.eq(FX.spawn(p, "x", P0, 0, 0, nil, { e = { frames = {} } }), false, "an empty element")
	check.eq(FX.spawn(nil, "x", P0, 0, 0, nil, { e = packElem(3) }), false)
end)

check.run("fxplay_cut_loops_by_owner_and_tag", function()
	local p = FX.new(nil, {})
	FX.spawn(p, "loopA", P0, 0, 0, nil, { e = packElem(100, true), owner = "p1", tag = "entry#1" })
	FX.spawn(p, "once", P0, 0, 0, nil, { e = packElem(100), owner = "p1", tag = "entry#1" })
	FX.spawn(p, "loopB", P0, 0, 0, nil, { e = packElem(100, true), owner = "p1", tag = "a300#2" })
	FX.spawn(p, "loopC", P0, 0, 0, nil, { e = packElem(100, true), owner = "p2", tag = "entry#1" })
	check.eq(FX.cut(p, "p1", "entry#1", 0.5, 0), 1, "only p1's entry loop")
	local names = {}
	for _, f in ipairs(FX.frames(p, 0.5)) do names[#names + 1] = f.elem end
	check.eq(table.concat(names, ","), "once,loopB,loopC")
	check.eq(FX.cut(nil, "p1", "x", 0, 0), 0)
end)

check.run("fxplay_cut_fades", function()
	local p = FX.new(nil, {})
	FX.spawn(p, "loopA", P0, 0, 0, nil, { e = packElem(1000, true), owner = "p1", tag = "t" })
	check.eq(FX.cut(p, "p1", "t", 1.0, 0.5), 1)
	check.eq(FX.cut(p, "p1", "t", 1.1, 0.5), 0, "a fading instance is not cut again")
	check.near(FX.frames(p, 1.0)[1].alpha, 1, 1e-9)
	check.near(FX.frames(p, 1.25)[1].alpha, 0.5, 1e-9)
	check.eq(#FX.frames(p, 1.5), 0, "gone at the fade's end")
end)

check.run("fxplay_build_alpha", function()
	local f = { batches = {
		{ blend = 0, flags = 0, verts = { 0, 0, 0, 0, 0, 0, 0, 200, 100, 50, 128 } },
		{ blend = 1, flags = 0, verts = { 0, 0, 0, 0, 0, 0, 0, 200, 100, 50, 128 } } } }
	local R, U = { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }
	local b = FX.build(f, P0, 0, R, U, false, 0.5)
	-- the alpha only, added light too: what adds is colour x alpha (measured: kh2sora_dbg_fxcolor), both scaled would be the fade twice
	check.eq(b[1].verts[6], 200); check.eq(b[1].verts[7], 100); check.eq(b[1].verts[8], 50); check.eq(b[1].verts[9], 64)
	check.eq(b[2].verts[6], 200); check.eq(b[2].verts[9], 64)
	local c = FX.build(f, P0, 0, R, U, false) -- no alpha = 1
	check.eq(c[1].verts[6], 200); check.eq(c[1].verts[9], 128)
end)

-- review I1: a Drive's effects have their own per-owner capacity (extra.cap): they never recycle hit sparks or another
-- Sora's effects, and hit sparks never recycle them
check.run("fxplay_owner_cap", function()
	local p = FX.new(data(60), { slots = 4 })
	for i = 1, 4 do FX.spawn(p, "hit", P0, 0, 0) end
	for i = 1, 6 do FX.spawn(p, "a" .. i, P0, 0, 0, nil, { e = packElem(100), owner = "p1", cap = 5 }) end
	for i = 1, 5 do FX.spawn(p, "b" .. i, P0, 0, 0, nil, { e = packElem(100), owner = "p2", cap = 5 }) end
	local n = { hit = 0, a = 0, b = 0 }
	local firstA
	for _, f in ipairs(FX.frames(p, 0.01)) do
		local k = f.elem:sub(1, 1) == "h" and "hit" or f.elem:sub(1, 1)
		n[k] = n[k] + 1
		if k == "a" and not firstA then firstA = f.elem end
	end
	check.eq(n.hit, 4, "sparks untouched by the owners' effects")
	check.eq(n.a, 5, "p1 capped at 5")
	check.eq(firstA, "a2", "p1's oldest recycled")
	check.eq(n.b, 5, "p2 untouched by p1")
	-- a hit spark with every spark slot busy recycles the oldest SPARK, never an owner's effect
	FX.spawn(p, "other", P0, 0, 0)
	n = { hit = 0, a = 0, b = 0, o = 0 }
	for _, f in ipairs(FX.frames(p, 0.02)) do
		local c1 = f.elem:sub(1, 1)
		local k = c1 == "h" and "hit" or c1
		n[k] = n[k] + 1
	end
	check.eq(n.hit, 3); check.eq(n.o, 1); check.eq(n.a, 5); check.eq(n.b, 5)
end)

check.run("fxplay_raised_follow", function()
	-- an item's effect hangs on the body centre (KH2 bind 0x4009): `up` over the origin of the one it follows
	local p = FX.new(data(60), {})
	FX.spawn(p, "hit", { x = 1, y = 2, z = 43 }, 0, 0, "ply", { up = 40 })
	FX.spawn(p, "hit", P0, 0, 0, "ply")
	check.eq(FX.frames(p, 0)[1].pos.z, 43, "as spawned")
	check.eq(FX.move(p, "ply", { x = 5, y = 6, z = 7 }, 90), 2)
	local a, b = FX.frames(p, 0)[1], FX.frames(p, 0)[2]
	check.eq(a.pos.x, 5); check.eq(a.pos.z, 47); check.eq(a.yaw, 90); check.eq(b.pos.z, 7)
end)

check.run("fxplay_clear_owner_pool", function()
	-- review I3: feature off drops every owner-capped effect (FX.clear(p, true) keeps sparks)
	local p = FX.new(data(60), {})
	FX.spawn(p, "hit", P0, 0, 0)
	FX.spawn(p, "a", P0, 0, 0, nil, { e = packElem(100), owner = "p1", cap = 5 })
	check.eq(FX.clear(p, true), 1)
	check.eq(#FX.frames(p, 0.01), 1)
	check.eq(FX.frames(p, 0.01)[1].elem, "hit")
	check.eq(FX.clear(nil, true), 0)
end)

check.run("fxplay_packed_batch_draws_the_same", function()
	-- a packed batch (core/fxpack.lua: p / c strings) gives bit for bit what its plain vertex table gives, in a reused buffer
	local FxPack = require("kh2sora.core.fxpack")
	local n = 6
	local p, c = {}, {}
	for i = 1, 10 * n do p[i] = string.char((i * 97 + 13) % 256) end
	for i = 1, 8 * n do c[i] = string.char((i * 61 + 200) % 256) end
	local pos, right, up = { x = 12.5, y = -7.25, z = 100.1 }, { x = 0.6, y = -0.8, z = 0 }, { x = 0.1, y = 0.2, z = 0.97 }
	local buf = {}
	for i = 1, 9 * n + 9 do buf[i] = "stale" end
	for _, flags in ipairs({ 0, 1 }) do
		for _, blend in ipairs({ 0, 1 }) do
			for _, bound in ipairs({ true, false }) do
				for _, alpha in ipairs({ 1, 0.37 }) do
					local b = { tex = "t", blend = blend, flags = flags, n = n, p = table.concat(p), c = table.concat(c), q = { 1.07, 0.019, 1 / 65536 } }
					local plain = { tex = "t", blend = blend, flags = flags, verts = FxPack.verts(b) }
					local want = FX.build({ batches = { plain } }, pos, 33, right, up, bound, alpha)[1]
					check.eq(FX.build_batch(buf, b, pos, 33, right, up, bound, alpha), n)
					check.eq(#want.verts, 9 * n)
					for i = 1, 9 * n do check.eq(buf[i], want.verts[i]) end
					check.eq(buf[9 * n + 1], "stale", "nothing past the batch is touched")
					local got = FX.build({ batches = { b } }, pos, 33, right, up, bound, alpha)[1]
					check.eq(#got.verts, 9 * n); check.eq(got.tex, "t"); check.eq(got.blend, blend)
					for i = 1, 9 * n do check.eq(got.verts[i], want.verts[i]) end
				end
			end
		end
	end
end)

check.run("fxplay_hit_sparks_own_pool", function()
	local FX = require("kh2sora.core.fxplay")
	local p = FX.new({ frameHz = 60, elements = {} }, { slots = 4 })
	local e, me = { frames = { {}, {}, {} } }, {}
	for i = 1, 3 do FX.spawn(p, "aura" .. i, {}, 0, 0, nil, { e = e, owner = me, cap = 3 }) end
	for i = 1, 6 do FX.spawn(p, "hit", {}, 0, 0, nil, { e = e, owner = me, cap = 2, pool = "hit" }) end
	local t = {}
	for _, f in ipairs(FX.frames(p, 0)) do t[#t + 1] = f.elem end
	check.eq(table.concat(t, ","), "aura1,aura2,aura3,hit,hit")
	check.eq(FX.clear(p, true), 5, "dropped with the others")
end)

check.run("fxplay_between_same_place: the smooth draw puts every corner where the stepped one does, bound or not", function()
	-- both take the placement from axes(); a copy of the rule in one of them stood bound effects on their head between the steps
	local p, c = {}, {}
	for i = 1, 30 do p[i] = string.char((i * 97 + 13) % 256) end
	for i = 1, 24 do c[i] = string.char((i * 61 + 200) % 256) end
	p, c = table.concat(p), table.concat(c)
	for _, flags in ipairs({ 0, 1 }) do
		local b = { tex = "t", blend = 0, flags = flags, n = 3, p = p, c = c, tp = p, tc = c, tk = 0, q = { 1.07, 0.019, 1 / 65536 } }
		local pos, right, up = { x = 12.5, y = -7.25, z = 100 }, { x = 0.6, y = -0.8, z = 0 }, { x = 0, y = 0, z = 1 }
		for _, bound in ipairs({ true, false }) do
			for _, yaw in ipairs({ 0, 33, -120 }) do
				local step, flow = {}, {}
				check.eq(FX.build_batch(step, b, pos, yaw, right, up, bound, 1), 3)
				check.eq(FX.build_between(flow, b, pos, yaw, right, up, bound, 1, 0.4), 3)
				for i = 1, 27 do check.near(flow[i], step[i], 1e-5) end
			end
		end
	end
end)

check.run("fxplay_same_side_as_the_keyblade: a baked point lands where core/blade.lua puts it, at every yaw", function()
	-- the effects' bake and gen/blade.lua are in one frame (+x his left, +y up, +z before him); the effects were drawn with left and right
	-- changed over (Master's a330 arc lay on the other side of the swing)
	local Blade, M = require("kh2sora.core.blade"), require("kh2sora.core.movemath")
	local pos = { x = 120, y = -40, z = 64 }
	for _, yaw in ipairs({ 0, 33, 90, -120, 180 }) do
		for _, l in ipairs({ { x = 254, y = 127, z = 51 }, { x = -80, y = 10, z = -200 } }) do
			local wx, wy, wz = M.to_gmod(Blade.world_point(l, { x = 0, y = 0, z = 0 }, -math.rad(yaw)))
			for _, bound in ipairs({ true, false }) do
				local v = FX.build(one({ l.x, l.y, l.z, 0, 0, 0, 0, 1, 1, 1, 1 }), pos, yaw, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }, bound)[1].verts
				check.near(v[1], pos.x + wx, 1e-6); check.near(v[2], pos.y + wy, 1e-6); check.near(v[3], pos.z + wz, 1e-6)
			end
		end
	end
	-- his left at yaw 0 is GMod +y; a billboard's own offset is the camera's and stays (+x = the view's right)
	local b = FX.build(one({ 254, 0, 0, 254, 0, 0, 0, 1, 1, 1, 1 }, 1), { x = 0, y = 0, z = 0 }, 0, { x = 1, y = 0, z = 0 }, { x = 0, y = 0, z = 1 })[1].verts
	check.near(b[1], 100, 1e-6); check.near(b[2], 100, 1e-6)
end)

check.run("fxplay_scale: Magnet's effect grows and shrinks round its own point, packed or plain (magic 2)", function()
	local FxPack = require("kh2sora.core.fxpack")
	local p, c = {}, {}
	for i = 1, 30 do p[i] = string.char((i * 97 + 13) % 256) end
	for i = 1, 24 do c[i] = string.char((i * 61 + 200) % 256) end
	local pos, right, up = { x = 12.5, y = -7.25, z = 100 }, { x = 0.6, y = -0.8, z = 0 }, { x = 0, y = 0, z = 1 }
	local b = { tex = "t", blend = 0, flags = 1, n = 3, p = table.concat(p), c = table.concat(c), q = { 1.07, 0.019, 1 / 65536 } }
	for _, x in ipairs({ b, { tex = "t", blend = 0, flags = 1, verts = FxPack.verts(b) } }) do
		local one, half = {}, {}
		FX.build_batch(one, x, pos, 33, right, up, true, 1)
		FX.build_batch(half, x, pos, 33, right, up, true, 1, 0.5)
		for i = 0, 2 do
			for k, at in ipairs({ pos.x, pos.y, pos.z }) do check.near(half[i * 9 + k] - at, (one[i * 9 + k] - at) * 0.5, 1e-6) end
			for k = 4, 9 do check.eq(half[i * 9 + k], one[i * 9 + k]) end
		end
	end
end)

check.run("fxplay_between_scale: Magnet's scale with kh2sora_fx_smooth 1 as with 0", function()
	local FX, p, c = require("kh2sora.core.fxplay"), {}, {}
	for i = 1, 30 do p[i] = string.char((i * 97 + 13) % 256) end
	for i = 1, 24 do c[i] = string.char((i * 61 + 200) % 256) end
	p, c = table.concat(p), table.concat(c)
	local b = { tex = "t", blend = 0, flags = 1, n = 3, p = p, c = c, tp = p, tc = c, tk = 0, q = { 1.07, 0.019, 1 / 65536 } }
	local pos, right, up, step, flow = { x = 12.5, y = -7.25, z = 100 }, { x = 0.6, y = -0.8, z = 0 }, { x = 0, y = 0, z = 1 }, {}, {}
	FX.build_batch(step, b, pos, 33, right, up, true, 1, 0.5)
	FX.build_between(flow, b, pos, 33, right, up, true, 1, 0.4, 0.5)
	for i = 1, 27 do check.near(flow[i], step[i], 1e-5) end
end)

check.run("fxplay: hold: those it says yes to stand still for that time, their fade too; the others go on (D-BOSS-74)", function()
	local E = { frames = {} }
	for i = 1, 60 do E.frames[i] = { batches = {} } end
	local p = FX.new({ frameHz = 60, elements = { a = E } })
	FX.spawn(p, "a", { x = 0, y = 0, z = 0 }, 0, 10, nil, { owner = "me", cap = 4 }); FX.spawn(p, "a", { x = 0, y = 0, z = 0 }, 0, 10)
	p.live[1].fade0, p.live[1].fadeLen = 10.1, 5
	check.eq(FX.hold(p, function(i) return i.owner == "me" end, 0.25), 1)
	local f = FX.frames(p, 10.5)
	check.eq(f[1].frame, 15); check.eq(f[2].frame, 30); check.near(p.live[1].fade0, 10.35, 1e-9)
	check.eq(FX.hold(nil, function() return true end, 1), 0)
end)

check.run("fxplay: basis = the axes of a weapon's bone (the Keyblade appears); no basis = the yaw, as before", function()
	local b = { tex = "t", blend = 0, flags = 0, verts = { 10, 20, 30, 0, 0, 0, 0, 255, 255, 255, 255 } }
	local R, U, pos, k = { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }, { x = 1, y = 2, z = 3 }, Units.KHCM_PER_UNIT
	local v, w = {}, {}
	-- yaw 0: KH2 +x = GMod +y (left), +y = up, +z = forward
	FX.build_batch(v, b, pos, 0, R, U, true, 1, 1)
	FX.build_batch(w, b, pos, 0, R, U, true, 1, 1, { x = { x = 0, y = 1, z = 0 }, y = { x = 0, y = 0, z = 1 }, z = { x = 1, y = 0, z = 0 } })
	for i = 1, 3 do check.near(v[i], w[i], 1e-9) end
	-- the blade points down: KH2 -x (grip -> tip) = GMod -z
	FX.build_batch(w, b, pos, 0, R, U, true, 1, 1, { x = { x = 0, y = 0, z = 1 }, y = { x = 1, y = 0, z = 0 }, z = { x = 0, y = 1, z = 0 } })
	check.near(w[1], 1 + 20 / k, 1e-9); check.near(w[2], 2 + 30 / k, 1e-9); check.near(w[3], 3 + 10 / k, 1e-9)
end)

check.run("fxplay_between_basis: a bone's axes with kh2sora_fx_smooth 1 as with 0 (finalfx)", function()
	local p, c = {}, {}
	for i = 1, 30 do p[i] = string.char((i * 97 + 13) % 256) end
	for i = 1, 24 do c[i] = string.char((i * 61 + 200) % 256) end
	p, c = table.concat(p), table.concat(c)
	local b = { tex = "t", blend = 0, flags = 1, n = 3, p = p, c = c, tp = p, tc = c, tk = 0, q = { 1.07, 0.019, 1 / 65536 } }
	local pos, right, up, step, flow = { x = 12.5, y = -7.25, z = 100 }, { x = 0.6, y = -0.8, z = 0 }, { x = 0, y = 0, z = 1 }, {}, {}
	local basis = { x = { x = 0, y = 0.6, z = 0.8 }, y = { x = 1, y = 0, z = 0 }, z = { x = 0, y = 0.8, z = -0.6 } }
	FX.build_batch(step, b, pos, 33, right, up, true, 1, 1, basis)
	FX.build_between(flow, b, pos, 33, right, up, true, 1, 0.4, 1, basis)
	for i = 1, 27 do check.near(flow[i], step[i], 1e-5) end
end)

-- D-FX-18: parts that hang where their owner was, and ribbons turned to whoever looks
local function s16(v) v = math.floor(v + 0.5) % 65536 return string.char(v % 256, math.floor(v / 256)) end
local ONE = { 1, 1, 1 / 1024 }
-- line = { {x, y, z}, .. } KH cm, wide = the width: KH2's ribbon as builder/gmod/fxdata.py ribbon_rows writes it, two quads across
local function ribbonOf(line, wide, ages)
	local p, c, a = {}, {}, {}
	for j = 1, #line - 1 do
		for r = 0, 1 do
			for _, k in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 0, 1 }, { 1, 0 }, { 1, 1 } }) do
				local L = line[j + k[1]]
				p[#p + 1] = s16(L[1]) .. s16(L[2]) .. s16(L[3]) .. s16(wide * (1 - r - k[2])) .. s16(0)
				c[#c + 1] = s16(0) .. s16(0) .. string.char(255, 255, 255, 255)
				a[#a + 1] = string.char(ages and ages[j + k[1]] * 4 or 0)
			end
		end
	end
	return { tex = "t", blend = 0, flags = ages and 137 or 9, n = #p, p = table.concat(p), c = table.concat(c), a = ages and table.concat(a), q = ONE }
end
local UP, K = { x = 0, y = 0, z = 1 }, Units.KHCM_PER_UNIT
local function at(buf, v) return buf[v * 9 + 1] * K, buf[v * 9 + 2] * K, buf[v * 9 + 3] * K end

check.run("fxplay_ribbon_faces_every_camera: its width lies across its way on the screen", function()
	-- a way up along KH +y: seen from anywhere level it is `wide` to both sides, along that camera's right
	local b = ribbonOf({ { 0, 0, 0 }, { 0, 50, 0 }, { 0, 100, 0 } }, 10)
	for _, yaw in ipairs({ 0, 60, 150, 270 }) do
		local r = math.rad(yaw)
		local R, buf = { x = math.sin(r), y = -math.cos(r), z = 0 }, {}
		check.eq(FX.draw_batch(buf, b, { pos = { x = 0, y = 0, z = 0 }, yaw = 0, alpha = 1 }, R, UP), 24)
		for v = 0, 23 do
			local x, y, z = at(buf, v)
			local w = b.p:byte(v * 10 + 7) + b.p:byte(v * 10 + 8) * 256
			w = w > 32767 and w - 65536 or w
			check.near(math.abs(x * R.x + y * R.y), math.abs(w), 1e-3, "yaw " .. yaw .. " v" .. v)
			check.near(x * R.y - y * R.x, 0, 1e-3, "nothing towards the camera")
			check.near((z + 1) % 50, 1, 1e-3)
		end
	end
end)

check.run("fxplay_ribbon_as_recorded: at the recorder's camera its corners are the recorder's", function()
	-- fxsolve.py: corner = c + (o J), J (x, y) -> (-y, x) in the camera's right / DOWN; o = way x width. Baked +x = the left at yaw 0 (GMod +y), so
	-- from line 2 to line 1 the way goes 30 right, 40 down
	local b, buf = ribbonOf({ { 0, 0, 0 }, { 30, 40, 0 } }, 10), {}
	FX.draw_batch(buf, b, { pos = { x = 0, y = 0, z = 0 }, yaw = 0, alpha = 1 }, { x = 0, y = -1, z = 0 }, UP)
	local _, y, z = at(buf, 0)
	check.near(-y, -8, 1e-3, "right = -down of the way x 10")
	check.near(-z, 6, 1e-3, "down = right of the way x 10")
end)

check.run("fxplay_left_behind: an old point hangs where its owner stood then", function()
	local inst, R, buf = {}, { x = 0, y = -1, z = 0 }, {}
	local b = ribbonOf({ { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }, 10, { 0, 6, 12 })
	for i = 0, 60 do -- the orb flies along GMod +y, 2 u a 60th of a second, drawn at 120 a second
		local f = { pos = { x = 0, y = i, z = 7 }, yaw = 0, alpha = 1, inst = inst, t = 100 + i / 120, u = 0, hz = 60 }
		FX.trace(f)
		FX.draw_batch(buf, b, f, R, UP)
	end
	-- the way runs along the screen's x, so the width goes up and down
	for v, e in pairs({ [0] = 0, [1] = 6, [2] = 0, [13] = 12 }) do
		local _, y, z = at(buf, v)
		check.near(y / K, 60 - 2 * e, 1e-3, "line of age " .. e)
		check.near(math.abs(z - 7 * K), v == 2 and 0 or 10, 1e-3, "width at " .. v)
	end
end)

-- a ribbon: KH2 notes 30 places a second and lays a curve through them (EXE; the numbers here: builder/gmod/ppp.py spline / at)
check.run("fxplay_left_behind: a ribbon bends where its owner darts round a corner, no hard edge: a form's lasting light and every other (D-BOSS-500)", function()
	local ages, R, out = { 0, 1, 3, 4, 4.5, 5, 7, 9, 10 }, { x = 0, y = -1, z = 0 }, {}
	local line = {}
	for i in ipairs(ages) do line[i] = { 0, 0, 0 } end
	for n, turn in ipairs({ 100, false, 100 }) do -- (3: with "Smoother KH2 effects", a step with no partner)
		local inst, buf = { turn = turn or nil }, {}
		for i = 0, 10 do -- 300 u down, then 200 u to the side, 50 u a 60th of a second
			local x, y = math.max(0, math.min(200, (10 - i) * 50)), math.max(0, (6 - i) * 50)
			local f = { pos = { x = 0, y = x, z = y }, yaw = 0, alpha = 1, inst = inst, t = i / 60, u = 0, hz = 60 }
			FX.trace(f)
			local b = ribbonOf(line, 0, ages)
			if n == 3 then b.tk = 0 end
			FX.draw_batch(buf, b, f, R, UP, n == 3)
		end
		local t = {}
		for j = 0, 7 do t[j + 1] = { buf[j * 12 * 9 + 2], buf[j * 12 * 9 + 3] } end
		t[9] = { buf[(7 * 12 + 1) * 9 + 2], buf[(7 * 12 + 1) * 9 + 3] }
		out[n] = t
	end
	for j, w in ipairs({ { 0, 0 }, { 47.309, 2.691 }, { 158.074, -8.074 }, { 200, 0 }, { 207.626, 17.374 }, { 207.895, 42.105 }, { 197.847, 152.153 }, { 200.718, 249.282 }, { 200, 300 } }) do
		for n = 1, 3 do check.near(out[n][j][1], w[1], 0.02, n .. ": line " .. j); check.near(out[n][j][2], w[2], 0.02, n .. ": line " .. j) end
	end
end)

-- D-BOSS-500: Xaldin's lances turn fast and their wind is up to 2 m from the bone. A line's point went with the axes of the note BEFORE its time: a comb
check.run("fxplay_left_behind: a ribbon far out on a turning bone is one smooth curve, at every frame rate, by yaw or by axes", function()
	local R, ages, line = { x = 0, y = -1, z = 0 }, {}, {}
	for i = 0, 48 do ages[i + 1], line[i + 1] = i * 0.625, { 0, 0, 200 } end -- 16 places, 48 pieces; 200 cm out along the owner
	for _, fps in ipairs({ 30, 60, 144 }) do
		for _, smooth in ipairs({ false, true }) do
			local inst, buf, b = {}, {}, ribbonOf(line, 0, ages)
			if smooth then b.tk = 0 end
			for i = 0, fps do -- 1.2 turns a second
				local w = i / fps * 432
				local f = { pos = { x = 0, y = 0, z = 0 }, yaw = w, alpha = 1, inst = inst, t = i / fps, u = 0, hz = 60 }
				if smooth then
					local c, s = math.cos(math.rad(w)), math.sin(math.rad(w))
					f.yaw, inst.basis = 0, { x = { x = s, y = -c, z = 0 }, y = { x = 0, y = 0, z = 1 }, z = { x = c, y = s, z = 0 } }
				end
				FX.trace(f)
				FX.draw_batch(buf, b, f, R, UP, smooth)
			end
			local far, most, least, x0, y0 = 200 / K, 0, 1e9, nil, nil
			for j = 0, 47 do
				local x, y = buf[j * 12 * 9 + 1], buf[j * 12 * 9 + 2]
				check.near(math.sqrt(x * x + y * y), far, far * 0.03, fps .. " fps: line " .. j .. " as far out as it was")
				if x0 then local l = math.sqrt((x - x0) ^ 2 + (y - y0) ^ 2) most, least = math.max(most, l), math.min(least, l) end
				x0, y0 = x, y
			end
			check.eq(most < least * 1.35, true, ("%d fps: no steps in it: %.2f .. %.2f u a piece"):format(fps, least, most))
		end
	end
end)

check.run("fxplay_left_behind: a particle, the owner turned meanwhile, and no longer way back than there is", function()
	local p = (s16(100) .. s16(0) .. s16(0) .. s16(5) .. s16(-3)):rep(3)
	local b = { tex = "t", blend = 0, flags = 129, n = 3, p = p, c = (s16(0) .. s16(0) .. "\255\255\255\255"):rep(3), a = string.char(0, 24, 240), q = ONE }
	local inst, buf, R = {}, {}, { x = 0, y = -1, z = 0 }
	for i = 0, 12 do
		local f = { pos = { x = i, y = 0, z = 0 }, yaw = i < 12 and 0 or 90, alpha = 1, inst = inst, t = i / 60, u = 0, hz = 60 }
		FX.trace(f)
		FX.draw_batch(buf, b, f, R, UP)
	end
	local want = { {}, {}, {} }
	FX.build_batch(want[1], b, { x = 12, y = 0, z = 0 }, 90, R, UP, false, 1)
	FX.build_batch(want[2], b, { x = 6, y = 0, z = 0 }, 0, R, UP, false, 1)
	FX.build_batch(want[3], b, { x = 0, y = 0, z = 0 }, 0, R, UP, false, 1)
	for v = 0, 2 do for k = 1, 9 do check.near(buf[v * 9 + k], want[v + 1][v * 9 + k], 1e-3, "v" .. v .. " " .. k) end end
end)

-- D-BOSS-271: Sephiroth's smoke lives up to 96 GFR, one of a loop 117
check.run("fxplay_left_behind: ages in halves reach two seconds back, whatever the frame rate", function()
	local p = (s16(0) .. s16(0) .. s16(0) .. s16(0) .. s16(0)):rep(3)
	local b = { tex = "t", blend = 0, flags = 129, n = 3, p = p, c = (s16(0) .. s16(0) .. "\255\255\255\255"):rep(3), a = string.char(0, 120, 255), per = 2, q = ONE }
	for _, fps in ipairs({ 30, 60, 300 }) do
		local inst, buf = {}, {}
		for i = 0, 3 * fps do
			local f = { pos = { x = 60 * i / fps, y = 0, z = 0 }, yaw = 0, alpha = 1, inst = inst, t = i / fps, u = 0, hz = 60 }
			FX.trace(f)
			FX.draw_batch(buf, b, f, { x = 0, y = -1, z = 0 }, UP)
		end
		for v, e in pairs({ [0] = 0, [1] = 60, [2] = 127.5 }) do local x = at(buf, v) check.near(x / K, 180 - e, 0.05, fps .. " fps, " .. e .. " frames ago") end
	end
end)

check.run("fxplay_left_behind: a start again on another clock forgets the old way", function()
	local inst = {}
	FX.trace({ pos = { x = 500, y = 0, z = 0 }, yaw = 0, inst = inst, t = 50 })
	local f = { pos = { x = 0, y = 0, z = 0 }, yaw = 0, alpha = 1, inst = inst, t = 10, u = 0, hz = 60 }
	FX.trace(f)
	local b, buf = ribbonOf({ { 0, 0, 0 }, { 0, 10, 0 } }, 0, { 5, 9 }), {}
	FX.draw_batch(buf, b, f, { x = 0, y = -1, z = 0 }, UP)
	check.near(buf[1], 0, 1e-6)
end)

-- D-BOSS-85: an upright part (flag 4) turns about its owner's up; its oy is the way FORWARD
local function discOf(plain, h, r)
	local v = {}
	for _, c in ipairs({ { -r, -r }, { r, -r }, { r, r } }) do
		for _, n in ipairs({ 0, h, 0, c[1], c[2], 0, 0, 255, 255, 255, 255 }) do v[#v + 1] = n end
	end
	if plain then return { tex = "t", blend = 0, flags = 5, verts = v } end
	local p, c = {}, {}
	for i = 0, 2 do
		for k = 1, 5 do p[#p + 1] = s16(v[i * 11 + k]) end
		c[#c + 1] = s16(0) .. s16(0) .. string.char(255, 255, 255, 255)
	end
	p, c = table.concat(p), table.concat(c)
	return { tex = "t", blend = 0, flags = 5, n = 3, p = p, c = c, tp = p, tc = c, tk = 0, q = ONE }
end
local function lookDown(yaw, pitch) -- a camera's right, up
	local r, s = math.rad(yaw), math.rad(pitch)
	return { x = math.sin(r), y = -math.cos(r), z = 0 }, { x = math.cos(r) * math.sin(s), y = math.sin(r) * math.sin(s), z = math.cos(s) }
end
local function rowOf(e, x) x = x or {} x.e = e return { pos = { x = 0, y = 0, z = 0 }, yaw = x.yaw or 0, alpha = 1, u = 0.4, inst = x } end
local ELEM = { up = { x = 0, y = 1, z = 0 } }

check.run("fxplay_upright: the light at a pillar's foot lies flat on the floor for every camera (D-BOSS-85)", function()
	for _, b in ipairs({ discOf(true, 1, 200), discOf(false, 1, 200) }) do
		for _, pitch in ipairs({ 0, 30, 80, 90, -40 }) do
			for _, yaw in ipairs({ 0, 70, 200 }) do
				for _, smooth in ipairs({ true, false }) do
					local R, U = lookDown(yaw, pitch)
					local buf, c, s = {}, math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
					FX.draw_batch(buf, b, rowOf(ELEM), R, U, smooth)
					for i, w in ipairs({ { -200, -200 }, { 200, -200 }, { 200, 200 } }) do
						local x, y, z = at(buf, i - 1)
						check.near(z, 1, 1e-4); check.near(x, s * w[1] + c * w[2], 1e-3); check.near(y, -c * w[1] + s * w[2], 1e-3)
					end
				end
			end
		end
	end
	-- the elements of gen/fx.lua (items, blocks, the Kingdom Key) have it as a list (live error 2026-12-22: the Ether's glow was gone)
	local one, two, R0, U0 = {}, {}, lookDown(70, 30)
	FX.draw_batch(one, discOf(false, 1, 200), rowOf(ELEM), R0, U0)
	local list = { up = { 0, 1, 0 } }
	for _ = 1, 2 do FX.draw_batch(two, discOf(false, 1, 200), rowOf(list), R0, U0) end
	for i = 1, 27 do check.near(two[i], one[i], 1e-9, "number " .. i) end
	-- a pack from before: its oy is the camera's up, as it was
	local buf, R, U = {}, lookDown(0, 30)
	FX.draw_batch(buf, discOf(false, 1, 200), rowOf({}), R, U)
	local _, _, z = at(buf, 0)
	check.near(z, 1 - 200 * math.cos(math.rad(30)), 1e-3)
end)

check.run("fxplay_upright_on_its_side: the axis is its owner's, turned with him", function()
	local e, R, U = { up = { x = 1, y = 0, z = 0 } }, lookDown(0, 20)
	for _, x in ipairs({ { yaw = 90 }, { basis = { x = { x = -1, y = 0, z = 0 }, y = UP, z = { x = 0, y = 1, z = 0 } } } }) do
		local buf = {}
		FX.draw_batch(buf, discOf(false, 0, 200), rowOf(e, x), R, U)
		for v = 0, 2 do check.near(at(buf, v), 0, 1e-3) end -- KH +x at yaw 90 = GMod -x: nothing moves along it
		local x0, y0, z0 = at(buf, 0)
		local x1, y1, z1 = at(buf, 1)
		check.near(math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2 + (z1 - z0) ^ 2), 400, 1e-2)
	end
end)

-- the ground under an effect: FX.ground(pos, probe) -> { x, y, z (its up), lift } | nil; probe(x, y, z) -> the floor's height there | nil
local function slope(k) return function(x) return x * k end end
check.run("fxplay_ground: a slope, a step, rough ground, the air", function()
	local P = { x = 0, y = 0, z = 0 }
	local g = FX.ground(P, slope(0.5))
	check.near(g.x / g.z, -0.5, 1e-9); check.near(g.y, 0, 1e-9); check.near(g.lift, 0, 1e-9)
	g = FX.ground(P, slope(0)); check.eq(g.z, 1); check.eq(g.lift, 0)
	check.eq(FX.ground(P, function() end), nil, "nothing under it")
	check.eq(FX.ground({ x = 0, y = 0, z = 40 }, slope(0)), nil, "it hangs in the air")
	check.eq(FX.ground(P, slope(2)), nil, "steeper than anybody stands on")
	g = FX.ground(P, function(x, y) return x == 0 and y == 0 and 0 or nil end); check.eq(g.z, 1, "a small platform")
	g = FX.ground(P, function(x, y) return x == 0 and y == 0 and 0 or 2 end); check.eq(g.z, 1); check.near(g.lift, 2, 1e-9, "in a dip: over its rim")
	g = FX.ground(P, function(x, y) return x == 0 and y == 0 and 0 or 20 end); check.eq(g.lift, FX.LIFT, "never more than that: no light over a wall")
end)

check.run("fxplay_on_a_slope: upright parts and flat ones lie on it, all else stays upright", function()
	local g, R, U = FX.ground({ x = 0, y = 0, z = 0 }, slope(0.5)), lookDown(35, 30)
	local flat = discOf(false, 1, 0)
	local p = {}
	for _, c in ipairs({ { -200, -200 }, { 200, -200 }, { 200, 200 } }) do p[#p + 1] = s16(c[1]) .. s16(1) .. s16(c[2]) .. s16(0) .. s16(0) end
	flat.p, flat.flags = table.concat(p), 0
	flat.tp = flat.p
	check.eq(FX.flat(flat), true); check.eq(FX.flat(discOf(false, 1, 200)), false, "not one that turns")
	for _, b in ipairs({ discOf(false, 1, 200), flat }) do
		for _, smooth in ipairs({ true, false }) do
			local buf = {}
			FX.draw_batch(buf, b, rowOf(ELEM, { ground = g }), R, U, smooth)
			for v = 0, 2 do
				local x, y, z = at(buf, v)
				local over = x * g.x + y * g.y + z * g.z
				check.eq(over > 0.8 and over < 1.01, true, "over the slope: " .. over)
				check.eq(x * x + y * y + z * z > 70000, true)
			end
		end
	end
	local tall, buf = discOf(false, 300, 0), {}
	FX.draw_batch(buf, tall, rowOf(ELEM, { ground = g }), R, U)
	local x, y, z = at(buf, 0)
	check.near(x, 0, 1e-6); check.near(y, 0, 1e-6); check.near(z, 300, 1e-6, "a pillar stands")
	tall.flags = 0
	check.eq(FX.flat(tall), false)
end)

check.run("fxplay_forward: a billboard's forward part goes along the view (D-BOSS-87)", function()
	local b = discOf(false, 0, 100)
	b.flags, b.f = 1, s16(-160) .. s16(0) .. s16(159)
	for _, smooth in ipairs({ true, false }) do
		for _, pitch in ipairs({ 0, 30, -40 }) do
			local R, U = lookDown(70, pitch)
			local buf, flat = {}, {}
			local f = b.f
			FX.draw_batch(buf, b, rowOf({}), R, U, smooth)
			b.f = nil; FX.draw_batch(flat, b, rowOf({}), R, U, smooth); b.f = f
			local fx, fy, fz = U.y * R.z - U.z * R.y, U.z * R.x - U.x * R.z, U.x * R.y - U.y * R.x
			for v, z in ipairs({ -160, 0, 159 }) do
				local x, y, w = at(buf, v - 1)
				local x0, y0, w0 = at(flat, v - 1)
				check.near(x - x0, fx * z, 1e-3); check.near(y - y0, fy * z, 1e-3); check.near(w - w0, fz * z, 1e-3)
			end
			check.eq(fx * math.cos(math.rad(70)) > 0, true, "away from the camera")
		end
	end
	local buf, half, R, U = {}, {}, lookDown(0, 0)
	FX.draw_batch(buf, b, rowOf({}), R, U)
	local r = rowOf({}); r.scale = 0.5
	FX.draw_batch(half, b, r, R, U)
	for i = 1, 3 do check.near(half[i], buf[i] / 2, 1e-6) end
end)

check.run("the loop that works the smoothed corners out has no loop in it (LuaJIT gives those up)", function()
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/core/fxplay.lua", "rb"))
	local s = f:read("*a")
	f:close()
	local body = s:match("function FX.build_between(.-)\r?\nend\r?\n")
	local n = 0
	for _ in body:gmatch("\n%s*for ") do n = n + 1 end
	check.eq(n, 1)
end)

-- Data Axel plan Task 15: his burning floor is one flat picture of 7 m, and his packs keep a sprite's zero offsets in flat ones too (e.lie)
local function wide(cm, flags) local b = discOf(false, 1, 0); local p = {}
	for _, c in ipairs({ { -cm, -cm }, { cm, -cm }, { cm, cm } }) do p[#p + 1] = s16(c[1]) .. s16(1) .. s16(c[2]) .. s16(0) .. s16(0) end
	b.p = table.concat(p); b.tp, b.flags = b.p, flags or 1; return b end
check.run("fxplay_lie: a flat picture with a sprite's flag but no offset is flat only for an element that says so; a real sprite never", function()
	check.eq(FX.flat(wide(200)), false, "as it was"); check.eq(FX.flat(wide(200), true), true); check.eq(FX.flat(discOf(false, 1, 200), true), false)
	check.eq(FX.grounded({}, wide(200)), false); check.eq(FX.grounded({ lie = true }, wide(200)), true)
	local b = wide(200); FX.flat(b, true); check.near(b.reach, 200 * math.sqrt(2) / K, 1e-3, "how far it goes, units")
	local plain = { flags = 1, verts = { -100, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 100, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 1, 30, 0, 0, 0, 0, 1, 1, 1, 1 } }
	check.eq(FX.flat(plain, true), true); plain.lies = nil; plain.verts[4] = 3; check.eq(FX.flat(plain, true), false)
end)
check.run("fxplay_wide: a disc as wide as his ring lies over the whole floor: a slope of 40 cm, a hump, a dip, a kerb: 4 u at most over the ground's plane", function()
	local P, R = { x = 0, y = 0, z = 0 }, 740 / K
	local function over(floor, most)
		local g = FX.ground(P, floor, R)
		local b, buf, r, u = wide(500), {}, lookDown(20, 30)
		FX.flat(b, true)
		FX.draw_batch(buf, b, rowOf({ lie = true }, { ground = g }), r, u)
		for v = 0, 2 do
			local x, y, z = at(buf, v); x, y, z = x / K, y / K, z / K
			check.eq(z - floor(x, y) > 0.3, true, "over the ground: " .. z - floor(x, y)); check.eq(z - floor(x, y) < most, true, "not far: " .. z - floor(x, y))
		end
		return g
	end
	local g = over(function() return 0 end, 0.5); check.eq(g.z, 1); check.eq(g.lift, 0)
	g = over(function(x) return x * 15 / R end, 0.8); check.eq(g.x < 0, true)
	g = over(function(x, y) return x * x + y * y > 100 ^ 2 and 2.5 or 0 end, 3.5); check.near(g.lift, 2.5, 1e-6, "in a dip only near the middle: over its rim")
	g = FX.ground(P, function(x, y) return x * x + y * y > 100 ^ 2 and 12 or 0 end, R); check.eq(g.lift, FX.LIFT, "never more than 4 u")
	g = FX.ground(P, function(x) return x > 100 and 200 or 0 end, R); check.eq(g.z, 1); check.eq(g.lift, 0, "a wall in it is no floor")
	g = FX.ground(P, function(x) if x > 100 then return nil end return 0 end, R); check.eq(g.z, 1); check.eq(g.lift, 0, "a hole neither")
	for _, at_ in ipairs({ 0.3, 0.6, 0.8 }) do -- a hump between the middle and the rim, 60 u wide (seen on gm_construct: grass in the middle of the lava)
		local hx = at_ * R
		g = FX.ground(P, function(x, y) return (x - hx) ^ 2 + (y - 20) ^ 2 < 45 ^ 2 and 3 or 0 end, R); check.eq(g.lift > 1.5, true, "hump at " .. at_ .. ": " .. g.lift)
	end
	check.eq(FX.ground({ x = 0, y = 0, z = 40 }, function() return 0 end, R), nil, "in the air")
	-- a slope with a hole on one side of it, or a wall: the plane of what is there, exactly
	for _, k in ipairs({ { 0.04, 0 }, { 0.03, -0.02 } }) do
		local function hill(x, y) return x * k[1] + y * k[2] end
		for w, gap in pairs({ hole = function(x) return x > 90 end, corner = function(x, y) return x > 0 and y > 0 end, wall = function(_, y) return y < -60 end }) do
			g = FX.ground(P, function(x, y) if gap(x, y) then if w == "wall" then return 90 end return nil end return hill(x, y) end, R)
			check.near(-g.x / g.z, k[1], 1e-9, w); check.near(-g.y / g.z, k[2], 1e-9, w); check.near(g.lift, 0, 1e-9, w)
		end
	end
	g = FX.ground(P, function(x, y) return x == 0 and y == 0 and 0 or nil end, R); check.eq(g.z, 1); check.eq(g.lift, 0, "only the middle")
	g = FX.ground(P, slope(0.5), 20); check.near(g.x / g.z, -0.5, 1e-9, "a small one: as ever")
end)

-- Data Axel plan Task 15: his burning disc grows because KH2 lays a ring with depth only over what it has not reached yet
check.run("fxplay_mask: a plain opaque ring (black over it, then its colour, no picture) is a mask: both its draws are known, nothing else is", function()
	local function plain(blend, c, p) return { blend = blend, flags = 1, n = 3, p = p or ("\1\0\2\0\3\0\0\0\0\0"):rep(3), c = ("\0\0\0\0" .. c):rep(3) } end
	local BLACK, GREY = "\0\0\0\255", "\128\128\128\255"
	local bs = { plain(1, BLACK), plain(0, GREY), { tex = "t", blend = 1, flags = 1, n = 3, p = "", c = "" } }
	check.eq(FX.mask(bs, 1), "depth"); check.eq(FX.mask(bs, 2), "nothing"); check.eq(FX.mask(bs, 3), nil); check.eq(FX.mask(bs, 1), "depth", "asked again")
	check.eq(FX.mask({ plain(1, BLACK) }, 1), nil, "a shadow alone"); check.eq(FX.mask({ plain(1, GREY), plain(0, GREY) }, 1), nil)
	check.eq(FX.mask({ plain(1, BLACK), plain(0, GREY, ("\9\0\2\0\3\0\0\0\0\0"):rep(3)) }, 1), nil, "another shape"); check.eq(FX.mask({ plain(0, GREY) }, 1), nil)
end)

check.run("fxplay_colour: a colour of its own multiplies every corner (EXE), the ribbon's too", function()
	local R = { x = 0, y = -1, z = 0 }
	for _, wide in ipairs({ true, false }) do
		local b = ribbonOf({ { 0, 0, 0 }, { 0, 50, 0 }, { 0, 100, 0 } }, 10)
		if not wide then b.flags = 0 end
		local f, one, two = { pos = { x = 0, y = 0, z = 0 }, yaw = 0, alpha = 1, inst = {} }, {}, {}
		local n = FX.draw_batch(one, b, f, R, UP)
		f.inst.color = { 0.5, 0, 9, 0.25 }
		check.eq(FX.draw_batch(two, b, f, R, UP), n)
		for v = 0, n - 1 do
			for k = 1, 5 do check.eq(two[v * 9 + k], one[v * 9 + k]) end
			check.near(two[v * 9 + 6], one[v * 9 + 6] * 0.5, 0.51); check.eq(two[v * 9 + 7], 0)
			check.eq(two[v * 9 + 8], math.min(255, one[v * 9 + 8] * 9)); check.near(two[v * 9 + 9], one[v * 9 + 9] * 0.25, 0.51)
		end
	end
end)
