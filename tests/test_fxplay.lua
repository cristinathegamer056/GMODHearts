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
	-- additive: colour and alpha scaled (the colour is what adds); alpha blend: alpha only
	check.eq(b[1].verts[6], 100); check.eq(b[1].verts[7], 50); check.eq(b[1].verts[8], 25); check.eq(b[1].verts[9], 64)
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
