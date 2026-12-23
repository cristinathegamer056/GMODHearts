-- core/fxlean.lua: the same picture with fewer vertices handed to the engine. What is drawn is compared as triangles: their corners may
-- come in another order (no face is culled, $nocull), their numbers and the order of the triangles may not change.
local check = require("lib.check")
local Lean = require("kh2sora.core.fxlean")

-- corners { x, y, z, u, v, r, g, b, a } -> the flat buffer of core/fxplay.lua
local function flat(l) local t = {} for _, c in ipairs(l) do for k = 1, 9 do t[#t + 1] = c[k] or 0 end end return t, #l end
local function P(x, y, z, u) return { x, y, z, u or 0, 0, 10, 20, 30, 40 } end
-- the triangles an emission makes, each as its corners' offsets in order of size; those without a face left out
local function tris(idx, prims, per)
	local out = {}
	local function add(a, b, c) if a ~= b and b ~= c and a ~= c then local t = { a, b, c } table.sort(t) out[#out + 1] = table.concat(t, ",") end end
	for i = 0, prims - 1 do
		local o = i * per
		add(idx[o + 1], idx[o + 2], idx[o + 3])
		if per == 4 then add(idx[o + 1], idx[o + 3], idx[o + 4]) end -- (Source: 0 1 2, 0 2 3)
	end
	return table.concat(out, " ")
end
local A, B, C, D, E = P(10, 0, 0), P(10, 5, 0), P(10, 0, 5), P(10, 5, 5), P(10, 9, 9)

check.run("two triangles with an edge in common are one quad, whichever corners it is, cut along the same edge", function()
	local n = 0
	for a = 0, 2 do for b = 0, 2 do for _, turn in ipairs({ false, true }) do
		local s, t = turn and C or B, turn and B or C -- the shared edge B C
		local one, two = { B, C }, { s, t }
		table.insert(one, a + 1, A); table.insert(two, b + 1, D)
		local buf, m = flat({ one[1], one[2], one[3], two[1], two[2], two[3] })
		local idx = {}
		local prims, per = Lean.pick(buf, m, nil, idx)
		check.eq(prims, 1); check.eq(per, 4)
		-- the corners by value
		local function at(i) return buf[idx[i] + 1] .. "/" .. buf[idx[i] + 2] .. "/" .. buf[idx[i] + 3] end
		local edge = { [at(1)] = true, [at(3)] = true }
		check.eq(edge["10/5/0"] and edge["10/0/5"], true, "the diagonal is the shared edge")
		local rest = { [at(2)] = true, [at(4)] = true }
		check.eq(rest["10/0/0"] and rest["10/5/5"], true)
		n = n + 1
	end end end
	check.eq(n, 18)
end)

check.run("an edge that differs in one number (place, uv or colour) is no edge in common", function()
	for k = 1, 9 do
		local B2 = { unpack(B) } B2[k] = B2[k] + 1
		local buf, m = flat({ A, B, C, C, B2, D })
		local prims, per = Lean.pick(buf, m, nil, {})
		check.eq(prims, 2, "number " .. k); check.eq(per, 3)
	end
end)

check.run("a mixed batch keeps its order: a lone triangle is a quad with its last corner twice; mostly lone ones stay triangles", function()
	local F, G, H = P(11, 0, 0), P(11, 1, 0), P(11, 0, 1)
	local buf, m = flat({ A, B, C, C, B, D, F, G, H, A, B, C, C, B, D })
	local idx = {}
	local prims, per = Lean.pick(buf, m, nil, idx)
	check.eq(prims, 3); check.eq(per, 4)
	check.eq(tris(idx, prims, per), "0,9,18 9,18,45 54,63,72 81,90,99 90,99,126")
	check.eq(idx[7], idx[8]) -- the second quad's last corner twice
	buf, m = flat({ F, G, H, A, B, C, C, B, D, F, G, H, F, H, E })
	idx = {}
	prims, per = Lean.pick(buf, m, nil, idx)
	check.eq(per, 4); check.eq(prims, 3, "F G H + F H E are a quad too")
	buf, m = flat({ F, G, H, A, B, C, C, B, D, P(1, 1, 1), P(2, 2, 2), P(3, 3, 4), P(5, 5, 5), P(6, 6, 6), P(7, 7, 8) })
	idx = {}
	prims, per = Lean.pick(buf, m, nil, idx)
	check.eq(per, 3); check.eq(prims, 5); check.eq(tris(idx, prims, per), "0,9,18 27,36,45 36,45,72 81,90,99 108,117,126")
	buf, m = flat({ A, B, C, C, B }) -- not whole triangles: the rest is dropped, as ever
	prims, per = Lean.pick(buf, m, nil, {}); check.eq(prims, 1)
	check.eq((Lean.pick({}, 0, nil, {})), 0)
end)

local X, Y, Z = { x = 1, y = 0, z = 0 }, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 } -- looking along x; right = -y
local EYE = { x = 100, y = 0, z = 50 }
-- where a point is on a screen w wide and t high that shows `half` to the side for each unit ahead; o changes it
local function cam(o)
	o = o or {}
	local w, t, half, eye = o.w or 1000, o.t or 1000, o.half or 1, o.eye or EYE
	return function(x, y, z)
		local d, r, u = x - eye.x, -(y - eye.y), z - eye.z
		if o.mirror then u = -u end
		if o.roll then r, u = r * 0.9 + u * 0.4, u * 0.9 - r * 0.4 end
		if o.back then d = -d end
		return w / 2 + r / d * w / 2 / half * (o.wide or 1), t / 2 - u / d * w / 2 / half
	end, w
end

check.run("what lies outside one side of the view is left out, what may reach in is not", function()
	local V = Lean.view(EYE, X, Y, Z, cam())
	local function seen(...) local buf, n = flat({ ... }) return (Lean.pick(buf, n, V, {})) end
	check.eq(seen(P(200, 0, 50), P(200, 5, 50), P(200, 0, 55)), 1, "ahead")
	check.eq(seen(P(50, 0, 50), P(50, 5, 50), P(50, 0, 55)), 0, "behind")
	check.eq(seen(P(200, 150, 50), P(200, 160, 50), P(200, 150, 55)), 0, "left"); check.eq(seen(P(200, -150, 50), P(200, -160, 50), P(200, -150, 55)), 0, "right")
	check.eq(seen(P(200, 0, 200), P(200, 5, 200), P(200, 0, 210)), 0, "over"); check.eq(seen(P(200, 0, -90), P(200, 5, -90), P(200, 0, -80)), 0, "under")
	check.eq(seen(P(200, 150, 50), P(200, 90, 50), P(200, 150, 55)), 1, "one corner in")
	check.eq(seen(P(200, 500, 50), P(200, -500, 50), P(200, 0, 900)), 1, "larger than the view: no corner in")
	check.eq(seen(P(50, 0, 50), P(300, 5, 50), P(50, 0, 55)), 1, "through the camera's plane")
	check.eq(seen(P(200, 150, 50), P(200, 160, 50), P(200, 150, 55), P(200, 150, 55), P(200, 160, 50), P(200, 20, 50)), 1, "a quad one of whose corners is in: whole")
	check.eq(seen(P(0 / 0, 150, 50), P(0 / 0, 160, 50), P(0 / 0, 150, 55)), 1, "no number: left to the engine")
end)

check.run("the view is never taken smaller than it is; one that is not straight ahead of the eye leaves nothing out", function()
	local function edge(o, up) -- how far to the side (up) something 100 ahead is still drawn
		local V = Lean.view(EYE, X, Y, Z, cam(o))
		if not V then return nil end
		for y = 1, 2000 do
			local buf, n
			if up then buf, n = flat({ P(200, 0, 50 + y), P(200, 1, 50 + y), P(200, 0, 51 + y) }) else buf, n = flat({ P(200, y, 50), P(200, y + 1, 50), P(200, y, 51) }) end
			if Lean.pick(buf, n, V, {}) == 0 then return y end
		end
	end
	check.eq(edge() >= 100 and edge() <= 105, true, tostring(edge()))
	local wide = { w = 1920, t = 1080, half = 1.235 }
	check.eq(edge(wide) >= 123 and edge(wide) <= 129, true); check.eq(edge(wide, true) >= 69 and edge(wide, true) <= 73, true, tostring(edge(wide, true)))
	for what, o in pairs({ mirror = { mirror = true }, roll = { roll = true }, back = { back = true }, elsewhere = { eye = { x = 100, y = 40, z = 50 } }, below = { eye = { x = 0, y = 0, z = -300 } }, stretched = { wide = 1.4 },
		narrow = { half = 100 } }) do
		check.eq(Lean.view(EYE, X, Y, Z, cam(o)), nil, what)
	end
	check.eq(Lean.view(EYE, X, Y, Z, function() end, 1000), nil); check.eq(Lean.view(EYE, X, Y, Z, function() return 0 / 0, 0 / 0 end, 1000), nil)
end)

-- a packed batch: two triangles, place and colour strings
local function batch(p, c, o) local b = { p = string.rep(p, 60), c = string.rep(c, 48), n = 600, flags = 0, blend = 0, q = { 1, 1, 1 } } for k, v in pairs(o or {}) do b[k] = v end return b end
local AT = { x = 1, y = 2, z = 3 }
local BASIS = { x = { x = 1, y = 0, z = 0 }, y = { x = 0, y = 1, z = 0 }, z = { x = 0, y = 0, z = 1 } }

check.run("a batch that stays the same for a while is a steady one: later or earlier in the recording, by its place in the frame", function()
	local s, m, x = batch("a", "b"), batch("c", "d"), batch("a", "e")
	local fr = {}
	for i = 1, 40 do fr[i] = { batches = { s, i % 2 == 0 and m or x } } end
	check.eq(Lean.steady(fr, 0, 1, s), true); check.eq(Lean.steady(fr, 39, 1, s), true, "at the end: as before")
	fr[9 + 1].batches[1] = x
	check.eq(Lean.steady(fr, 0 + 1, 1, s), false, "the colours change")
	fr[3] = { batches = {} }; check.eq(Lean.steady({ fr[3] }, 0, 1, s), false)
	check.eq(Lean.steady(fr, 20, 1, batch("a", "b", { n = 12 })), false, "too small to be worth it")
	check.eq(Lean.steady(fr, 20, 1, batch("a", "b", { tk = "xx" })), false, "it runs to the next step"); check.eq(Lean.steady(fr, 20, 1, batch("a", "b", { push = -20 })), false, "nearer to whoever looks"); check.eq(Lean.steady(fr, 20, 1, batch("a", "b", { f = "x" })), false); check.eq(Lean.steady(fr, 20, 1, batch("a", "b", { tk = 0 })), true)
	-- the batches of gen/fx.lua have verts and no n, p, c, q (builder/gmod/combatdata.py): Sora's sparks, items, Keyblade
	local plain = { tex = "fx4", blend = 0, flags = 1, verts = { 37.47, 156.61, 24.172, 0, 0, 1.68604, 1.73438, 159, 159, 159, 72 } }
	check.eq(Lean.steady({ { batches = { plain } } }, 0, 1, plain), false)
	for i = 1, 40 do fr[i] = { batches = { plain } } end
	check.eq(Lean.steady(fr, 20, 1, plain), false); check.eq(Lean.steady(fr, 20, 1, s), false, "a packed one beside them")
end)

check.run("a steady batch is kept as a mesh once it was drawn in the same place for some frames, one for all who draw it there", function()
	local S, b = Lean.store(), batch("\0", "b")
	local made = 0
	local function draw(frame, o)
		o = o or {}
		local e = Lean.keep(S, o.b or b, o.mat or "m", o.at or AT, o.yaw or 0, o.scale or 1, o.alpha or 1, o.basis, frame)
		if e and e.want then made = made + 1; e.mesh, e.want = "mesh" .. made, nil end
		return e and e.mesh
	end
	local n = 0
	for f = 1, 10 do if draw(f) then n = n + 1 end draw(f) end -- two instances
	check.eq(made, 1); check.eq(n >= 6, true, "after a few frames: " .. n)
	-- anything of it another: not that mesh
	for k, o in pairs({ at = { at = { x = 1, y = 2, z = 4 } }, yaw = { yaw = 1 }, scale = { scale = 2 }, alpha = { alpha = 0.5 }, basis = { basis = BASIS }, mat = { mat = "n" }, c = { b = batch("\0", "x") },
		q1 = { b = batch("\0", "b", { q = { 2, 1, 1 } }) }, q2 = { b = batch("\0", "b", { q = { 1, 2, 1 } }) }, q3 = { b = batch("\0", "b", { q = { 1, 1, 2 } }) }, flags = { b = batch("\0", "b", { flags = 4 }) } }) do
		check.eq(draw(11, o), nil, k)
	end
	check.eq(draw(11), "mesh1"); check.eq(draw(11, { b = batch("\0", "b", { q = { 1, 1, 1 } }) }), "mesh1", "the numbers count, not the table")
	-- the axes are compared by their numbers: the table is filled again every frame
	for f = 12, 20 do draw(f, { basis = BASIS }) end
	check.eq(draw(21, { basis = { x = { x = 1, y = 0, z = 0 }, y = { x = 0, y = 1, z = 0 }, z = { x = 0, y = 0, z = 1 } } }) ~= nil, true)
	check.eq(draw(21, { basis = { x = { x = 1, y = 0, z = 0 }, y = { x = 0, y = 1, z = 0 }, z = { x = 0, y = 0.5, z = 1 } } }), nil)
end)

check.run("one that moves never becomes a mesh and makes no garbage; corners that turn with the camera neither", function()
	local S, b = Lean.store(), batch("\0", "b")
	local at = { x = 0, y = 0, z = 0 }
	for f = 1, 50 do at.x = f; local e = Lean.keep(S, b, "m", at, 0, 1, 1, nil, f); check.eq(e == nil or not e.want and not e.mesh, true) end
	local n = 0 for _ in pairs(S.list) do n = n + 1 end
	check.eq(n <= 4, true, "entries used again: " .. n)
	S = Lean.store()
	local q = { q = { 1, 1, 1 }, n = 600, flags = 1, blend = 0, c = string.rep("b", 8 * 600), p = string.rep("\1\0\1\0\1\0\0\0\0\0", 600) }
	for f = 1, 10 do Lean.keep(S, q, "m", AT, 0, 1, 1, nil, f) end
	check.eq(Lean.keep(S, q, "m", AT, 0, 1, 1, nil, 11).want, true, "the flag alone, without an offset: it stands still")
	S = Lean.store()
	q = { q = { 1, 1, 1 }, n = 600, flags = 1, blend = 0, c = q.c, p = string.rep("\1\0\1\0\1\0\0\0\0\0", 599) .. "\1\0\1\0\1\0\0\0\1\0" }
	for f = 1, 12 do local e = Lean.keep(S, q, "m", AT, 0, 1, 1, nil, f) check.eq(e and e.want, nil) end
end)

check.run("what is not drawn any more is freed; never more than the limit is kept", function()
	local S, freed = Lean.store(), {}
	local function free(m) freed[#freed + 1] = m end
	local b, c = batch("\0", "b"), batch("\0", "c")
	for f = 1, 6 do for _, x in ipairs({ b, c }) do local e = Lean.keep(S, x, "m", AT, 0, 1, 1, nil, f, 100) if e and e.want then e.want, e.mesh = nil, x.c:sub(1, 1) end end end
	Lean.sweep(S, 100 + Lean.KEEP - 0.1, free); check.eq(#freed, 0)
	Lean.keep(S, b, "m", AT, 0, 1, 1, nil, 7, 102)
	Lean.sweep(S, 100 + Lean.KEEP + 0.1, free); check.eq(table.concat(freed), "c")
	check.eq(Lean.keep(S, b, "m", AT, 0, 1, 1, nil, 8, 102).mesh, "b")
	Lean.clear(S, free); check.eq(table.concat(freed), "cb"); check.eq(next(S.list), nil); check.eq(S.v, 0)
	-- the limit: vertices
	S = Lean.store()
	local big = Lean.MAX / 2 - 300
	for i = 1, 3 do
		local x = { p = "\0" .. i, c = "c", q = { 1, 1, 1 }, n = big, flags = 0, blend = 0 }
		local e
		for f = 1, 8 do e = Lean.keep(S, x, "m", AT, 0, 1, 1, nil, f, 0) if e and e.want then e.want, e.mesh = nil, "x" end end
		check.eq(e ~= nil and e.mesh ~= nil, i < 3, "number " .. i)
	end
end)

check.run("a ribbon's quads: only those outside one side of the view are left out, in their order", function()
	local buf = {}
	local function quad(x, y)
		for _, c in ipairs({ { 0, 0 }, { 0, 1 }, { 1, 1 }, { 1, 0 } }) do
			for _, n in ipairs({ x, y + c[1], c[2], 0, 0, 255, 255, 255, 255 }) do buf[#buf + 1] = n end
		end
	end
	quad(10, 0); quad(10, 900); quad(-10, 0); quad(10, 5)
	local w = { 1, 0, 0, 0, 1, 1, 0, 0, 1, -1, 0, 0, 1, 0, 1, 0, 1, 0, -1, 0 } -- an eye at 0 along x, 90 degrees
	local idx = {}
	check.eq(Lean.quads(buf, 16, w, idx), 2)
	check.eq(table.concat(idx, " ", 1, 8), "0 9 18 27 108 117 126 135")
	check.eq(Lean.quads(buf, 3, w, idx), 0, "not a whole one")
end)
