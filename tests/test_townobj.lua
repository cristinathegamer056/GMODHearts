-- core/townobj.lua: where a moving thing of the town is at a time (plan 2026-12-24, Task 9a). Made-up things, no KH2 numbers.
local check = require("lib.check")
local T = require("kh2sora.core.townobj")

local function near(a, b, what) check.eq(math.abs(a - b) < 1e-6, true, ("%s: %s, not %s"):format(what or "", tostring(a), tostring(b))) end
local REST = { 1, 1, 1, 0, 0, 0, 0, 0, 0 }
local function thing(o)
	local t = { model = 1, at = REST, start = 0, length = 200, bones = { { parent = 0, rest = REST, curves = {} } } }
	for k, v in pairs(o or {}) do t[k] = v end
	return t
end
local function at(o, t, x, y, z, bone) return T.point(T.bones(o, t)[bone or 1], x, y, z) end
local function is(o, t, p, want, what, bone)
	local x, y, z = at(o, t, p[1], p[2], p[3], bone)
	near(x, want[1], what .. " x") near(y, want[2], what .. " y") near(z, want[3], what .. " z")
end

check.run("a curve of each kind: held, a line, Hermite with slopes a GFR", function()
	local k = { 0, 0, 5, 9, 9, 1, 10, 7, 9, 9, 2, 20, 9, 9, 1, 2, 30, 4, 0, 0 }
	near(T.value(k, -3), 5) near(T.value(k, 0), 5) near(T.value(k, 9.9), 5)
	near(T.value(k, 10), 7) near(T.value(k, 15), 8)
	near(T.value(k, 20), 9) near(T.value(k, 30), 4) near(T.value(k, 99), 4)
	near(T.value(k, 25), 0.5 * 9 + 0.125 * 10 * 1 + 0.5 * 4) -- slope out 1, slope in 0
	near(T.value({ 2, 0, 3, 0, 0 }, 7), 3)
end)

check.run("time: from the server's clock, round and round, with its own start", function()
	local o = thing({ start = 40 })
	near(T.time(o, 0), 40) near(T.time(o, 1), 100) near(T.time(o, 200 / 60), 40) near(T.time(o, 1000 * 200 / 60 + 1), 100)
	near(T.time(thing({ length = 0, start = 9 }), 55), 0, "one that does not move")
	near(T.time(o, -1), 180, "a client's clock a little behind 0")
end)

check.run("each channel moves its own axis", function()
	local function one(ch, v) return thing({ bones = { { parent = 0, rest = REST, curves = { { ch, { 1, 0, v, 0, 0 } } } } } }) end
	local q = math.pi / 2
	is(one(1, 2), 0, { 1, 1, 1 }, { 2, 1, 1 }, "size x") is(one(2, 2), 0, { 1, 1, 1 }, { 1, 2, 1 }, "size y") is(one(3, 2), 0, { 1, 1, 1 }, { 1, 1, 2 }, "size z")
	is(one(4, q), 0, { 0, 1, 0 }, { 0, 0, 1 }, "about x") is(one(5, q), 0, { 0, 0, 1 }, { 1, 0, 0 }, "about y") is(one(6, q), 0, { 1, 0, 0 }, { 0, 1, 0 }, "about z")
	is(one(7, 3), 0, { 1, 1, 1 }, { 4, 1, 1 }, "x") is(one(8, 3), 0, { 1, 1, 1 }, { 1, 4, 1 }, "y") is(one(9, 3), 0, { 1, 1, 1 }, { 1, 1, 4 }, "z")
end)

check.run("the turns come in KH2's order: about Y, then Z, then X", function()
	local q = math.pi / 2
	is(thing({ bones = { { parent = 0, rest = { 1, 1, 1, q, q, q, 0, 0, 0 }, curves = {} } } }), 0, { 1, 0, 0 }, { 0, 1, 0 }, "x")   -- to -z, stays, to y
	is(thing({ bones = { { parent = 0, rest = { 2, 1, 1, 0, 0, q, 5, 0, 0 }, curves = {} } } }), 0, { 1, 0, 0 }, { 5, 2, 0 }, "size first, then the turn, then moved")
end)

check.run("the thing's own place, also a mirrored one", function()
	local o = thing({ at = { -1, 1, 1, 0, 0, math.pi / 2, 100, 0, -50 }, bones = { { parent = 0, rest = REST, curves = { { 7, { 1, 0, 0, 0, 0, 1, 200, 20, 0, 0 } } } } } })
	is(o, 0, { 1, 0, 0 }, { 100, -1, -50 }, "at 0")
	is(o, 100, { 1, 0, 0 }, { 100, -11, -50 }, "half way")
end)

check.run("a bone hangs on another", function()
	local o = thing({ bones = { { parent = 0, rest = REST, curves = { { 6, { 1, 0, 0, 0, 0, 1, 200, math.pi, 0, 0 } } } }, { parent = 1, rest = { 1, 1, 1, 0, 0, 0, 10, 0, 0 }, curves = {} } } })
	is(o, 0, { 1, 0, 0 }, { 11, 0, 0 }, "at 0", 2)
	is(o, 100, { 1, 0, 0 }, { 0, 11, 0 }, "a quarter round", 2)
end)

check.run("the same place at GFR 0 and after one round, for every player who has the server's time", function()
	local o = thing({ start = 30, bones = { { parent = 0, rest = REST, curves = { { 9, { 2, 0, 5, 0, 1, 2, 90, -8, .2, .2, 2, 200, 5, 0, 0 } } } } } })
	for _, s in ipairs({ 0, 0.7, 2.2 }) do
		local a, b = { at(o, T.time(o, s), 1, 2, 3) }, { at(o, T.time(o, s + 200 / 60), 1, 2, 3) }
		for i = 1, 3 do near(a[i], b[i], "s=" .. s) end
	end
end)

check.run("nothing new is made a frame", function()
	local o, out = thing(), {}
	local a = T.bones(o, 0, out)
	local first = a[1]
	check.eq(a == out and T.bones(o, 50, out)[1] == first, true)
end)

check.run("whose whole ball is behind the eye, or deep under the ground, is not drawn", function()
	local m = T.bones(thing({ at = { 1, 1, 1, 0, 0, 0, 100, 0, 0 } }), 0)[1]
	check.eq(T.seen(m, 10, 0, 0, 0, 1, 0, 0, -500), true)
	check.eq(T.seen(m, 10, 0, 0, 0, -1, 0, 0, -500), false, "behind")
	check.eq(T.seen(m, 101, 0, 0, 0, -1, 0, 0, -500), true, "he stands in it")
	check.eq(T.seen(m, 10, 0, 0, 0, 1, 0, 0, 11), false, "under the ground")
	local big = T.bones(thing({ at = { -20, 1, 1, 0, 0, 0, 100, 0, 0 } }), 0)[1]
	check.eq(T.seen(big, 10, 0, 0, 0, -1, 0, 0, -500), true, "a larger size, a larger ball")
end)

check.run("a damaged table is refused", function()
	local tri = {}
	for i = 1, 27 do tri[i] = i end
	local function set(f)
		local t = { models = { { lists = { { mat = "m", how = "solid", bone = 1, tris = tri }, { mat = "n", how = "cut", on = { 1, 1, 1 }, tris = tri } } } }, things = { thing({ bones = { { parent = 0, rest = REST, curves = { { 1, { 1, 0, 1, 0, 0 } } } } } }) } }
		if f then f(t, t.models[1].lists, t.things[1]) end
		return t
	end
	check.eq(T.check(set()), true)
	check.eq(T.check(set(function(_, l) l[1].how, l[1].bright, l[1].u, l[1].v = "alpha", true, 0, 0.5 l[2].how = "add" end)), true)
	for i, f in ipairs({ function(t) t.models = nil end, function(t) t.things = 5 end, function(t) t.models[1] = 5 end, function(_, l) l[1].tris = { 1 } end, function(_, l) l[1].tris = {} end,
		function(_, l) l[1].bone = nil end, function(_, l) l[1].bone = 2 end, function(_, l) l[2].on = { 1, 1 } end, function(_, l) l[2].on = { 1, 1, 2 } end, function(_, l) l[1].mat = 5 end,
		function(_, l) l[1].how = "sub" end, function(_, l) l[1].bright = 5 end, function(_, l) l[1].u = 1 end, function(_, l) l[1].u, l[1].v = 0 / 0, 1 end, function(_, _, o) o.model = 2 end, function(_, _, o) o.length = 0 / 0 end, function(_, _, o) o.length = -1 end, function(_, _, o) o.at = { 1 } end,
		function(_, _, o) o.bones[1].parent = 1 end, function(_, _, o) o.bones[1].rest = nil end, function(_, _, o) o.bones[1].curves = { { 10, { 1, 0, 1, 0, 0 } } } end,
		function(_, _, o) o.bones[1].curves = { { 1, { 1, 0, 1, 0 } } } end, function(_, _, o) o.bones[1].curves = { { 1, { 3, 0, 1, 0, 0 } } } end,
		function(_, _, o) o.bones[1].curves = { { 1, { 1, 5, 1, 0, 0, 1, 5, 1, 0, 0 } } } end, function(_, _, o) o.bones = {} end, function(_, _, o) o.start = "x" end,
		function(_, l) l[1].tris = { unpack(tri) } l[1].tris[4] = 0 / 0 end }) do
		local ok, why = T.check(set(f))
		check.eq(ok == nil and type(why) == "string", true, "case " .. i)
	end
	check.eq(T.check(5), nil)
end)
