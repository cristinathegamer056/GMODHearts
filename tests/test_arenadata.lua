-- core/arenadata.lua against tests/fixtures/arena_ref.lua: the gen/arena.lua of a made-up room (builder/tests/test_arena.py --regen), no KH2 data.
-- KH2SORA_ARENA_GEN=<a real gen/arena.lua> runs the same checks on a local, git-ignored build.
local check = require("lib.check")
local A = require("kh2sora.core.arenadata")
local function truthy(v, m) check.eq(not not v, true, m) end
local function ref() return dofile("tests/fixtures/arena_ref.lua") end

local function whole(t)
	local e, why = A.entry(t, "roxas")
	check.eq(why, nil)
	check.eq(e.glass, "kh2sora/arena/kh2_roxas_glass")
	check.eq(e.glow.strength, 0.55)
	truthy(e.glow.r > e.r)
	truthy(e.clouds[1].solid and not e.clouds[1].add, "the closed dome first")
	truthy(#e.wall > 0, "the wall below")
	for _, l in ipairs(e.wall) do
		check.eq(#l.tris, l.n * 21); truthy(l.solid and l.u == 0 and l.v == 0)
		for k = 2, #l.tris, 7 do truthy(l.tris[k] <= 0, "nothing of it above the floor") end
	end
	for i, l in ipairs(e.clouds) do
		check.eq(#l.tris, l.n * 21)
		if i > 1 then check.eq(l.solid, false) end
		for k = 1, #l.tris, 7 do truthy(l.tris[k + 5] >= 0 and l.tris[k + 5] <= 255 and l.tris[k + 6] >= 0 and l.tris[k + 6] <= 255) end
	end
	return e
end

check.run("the builder's table reads whole", function()
	local e = whole(ref())
	check.eq(#e.clouds, 3); check.eq(e.clouds[1].n, 2); check.eq(e.clouds[3].add, true); check.eq(e.source, "ps2")
end)

check.run("no build, another version, another boss: nil and one plain line", function()
	for _, c in ipairs({ { nil, "roxas" }, { { v = 2 }, "roxas" }, { ref(), "axel" }, { { v = 1, roxas = { glass = 5, r = 1 } }, "roxas" }, { { v = 1, roxas = { glass = "x", r = 0 } }, "roxas" } }) do
		local e, why = A.entry(c[1], c[2])
		check.eq(e, nil); truthy(type(why) == "string" and why:find("stays on the map", 1, true) and not why:find("\n"))
	end
end)

check.run("a broken sky or glow costs only itself", function()
	local t = ref(); t.roxas.clouds[2].tris[8] = nil; t.roxas.clouds[2].tris = { 1, 2, 3 }
	check.eq(#A.entry(t, "roxas").clouds, 0)
	t = ref(); t.roxas.glow.r = 5
	local e = A.entry(t, "roxas"); check.eq(e.glow, nil); check.eq(#e.clouds, 3); check.eq(#e.wall, 1)
	t = ref(); t.roxas.wall = nil; e = A.entry(t, "roxas"); check.eq(#e.wall, 0, "a build from before the wall"); check.eq(#e.clouds, 3)
	t = ref(); t.roxas.wall[1].tris = { 1 }; e = A.entry(t, "roxas"); check.eq(#e.wall, 0); check.eq(#e.clouds, 3)
end)

check.run("a layer with a value that is no plain number costs only itself, the floor stands", function()
	for _, bad in ipairs({ "5", 0 / 0, math.huge, -math.huge, 1e9, false }) do
		local t = ref(); t.roxas.clouds[2].tris[9] = bad
		local e = A.entry(t, "roxas"); check.eq(#e.clouds, 0, tostring(bad)); check.eq(#e.wall, 1)
		t = ref(); t.roxas.wall[1].tris[#t.roxas.wall[1].tris] = bad
		e = A.entry(t, "roxas"); check.eq(#e.wall, 0, tostring(bad)); check.eq(#e.clouds, 3)
	end
	for _, k in ipairs({ 6, 7 }) do for _, bad in ipairs({ -1, 256 }) do -- light, alpha
		local t = ref(); t.roxas.clouds[1].tris[k] = bad; check.eq(#A.entry(t, "roxas").clouds, 0)
	end end
	local t = ref(); t.roxas.r = 0 / 0; local e = A.entry(t, "roxas"); check.eq(e, nil, "the floor itself: the normal map")
end)

check.run("places: Roxas' side is down the picture, the rim lies past the ring, the picture's left is GMod's left (not mirrored)", function()
	local e = { r = 1250 }
	local u, v = A.uv(e, 0, 170); check.eq(u, 0.5); truthy(v > 0.5)
	u, v = A.uv(e, -1250, -1250); check.eq(u, 0); check.eq(v, 0)
	check.near(A.scale(e, 500) * 1250, 510, 1e-9)
	local x, y, z = A.gmod(1, 0, 0); check.eq(x, 0); check.eq(y, 1, "x = left = GMod's +y"); check.eq(z, 0)
	x, y, z = A.gmod(1, 2, 3); check.eq(x, 3); check.eq(y, 1); check.eq(z, 2)
	-- the fight's own x is RIGHT (core/ring.lua): the same place told both ways must meet
	local Ring = require("kh2sora.core.ring")
	local gx, gy, gz = Ring.to_gmod({ x = 0, y = 0, z = 0, r = 500 }, -254, -508, 762)
	x, y, z = A.gmod(254, 508, 762)
	check.near(x / 2.54, gx, 1e-6); check.near(y / 2.54, gy, 1e-6); check.near(z / 2.54, gz, 1e-6)
	-- and seen from above, looking from Sora to Roxas (+x), what is right in the picture (u > 0.5: the Keyblade) is left of the fighter
	u = A.uv(e, 500, 0); check.eq(u > 0.5 and select(2, A.gmod(500, 0, 0)) > 0, true)
end)

check.run("the clouds go round", function()
	local du, dv = A.shift({ u = 0.001, v = 0 }, 1500); check.near(du, 0.5, 1e-9); check.eq(dv, 0)
end)

-- Data Axel's room: layers, no glass (builder/arena/roombake.py)
local function room()
	local function tri(up) return { -400, up, -400, 0, 0, 128, 64, 32, 255, 400, up, -400, 1, 0, 144, 144, 144, 255, -400, up, 400, 0, 1, 32, 64, 128, 255 } end
	return { v = 1, axel = { back = { 17, 27, 54 }, r = 830, source = "pc", layers = { { mat = "floor", solid = true, add = false, u = 0, v = 0.005, tris = tri(0) },
		{ mat = "top", solid = true, add = false, u = 0, v = 0, tris = tri(1000) }, { mat = "light", solid = false, add = true, u = 0, v = 0, tris = tri(0.2) } } } }
end

check.run("a room of layers reads without a glass, in its order", function()
	local e, why = A.entry(room(), "axel")
	check.eq(why, nil); check.eq(e.glass, nil); check.eq(e.r, 830); check.eq(e.source, "pc"); check.eq(table.concat(e.back, " "), "17 27 54")
	check.eq(#e.layers, 3); check.eq(e.layers[1].n, 1); check.eq(e.layers[1].v, 0.005); check.eq(e.layers[3].add, true)
	check.eq(e.layers[1].low, 0); check.eq(e.layers[2].low, 1000)
	check.eq(table.concat(A.mats(e), " "), "floor top light")
	local t = ref(); t.axel = room().axel; check.eq(#A.entry(t, "axel").layers, 3); whole(t)
	check.eq(A.mats(A.entry(ref(), "roxas"))[1], "kh2sora/arena/kh2_roxas_glass"); check.eq(#A.mats(A.entry(ref(), "roxas")), 6)
end)

check.run("a room is KH2's size, whatever the ring is", function()
	local e = A.entry(room(), "axel")
	for _, r in ipairs({ 100, 276, 900 }) do check.near(A.scale(e, r), 1 / 2.54, 1e-12) end
end)

check.run("one bad number costs the room: nil and one plain line, never an error", function()
	local function bad(f, m) local t = room(); f(t.axel); local e, why = A.entry(t, "axel"); check.eq(e, nil, m); truthy(why:find("stays on the map", 1, true) and not why:find("\n")) end
	for _, x in ipairs({ "5", 0 / 0, math.huge, 1e9, false }) do
		for _, k in ipairs({ 1, 2, 4, 6, 9, 27 }) do bad(function(a) a.layers[2].tris[k] = x end, tostring(x) .. " at " .. k) end
		bad(function(a) a.back[2] = x end, "back"); bad(function(a) a.r = x end, "r"); bad(function(a) a.layers[1].v = x end, "v")
	end
	for _, k in ipairs({ 6, 7, 8, 9 }) do for _, x in ipairs({ -1, 256 }) do bad(function(a) a.layers[1].tris[k] = x end, "colour " .. k) end end
	bad(function(a) a.layers = {} end); bad(function(a) a.layers = 5 end); bad(function(a) a.back = nil end); bad(function(a) a.layers[1].mat = nil end)
	bad(function(a) table.remove(a.layers[3].tris) end); bad(function(a) a.layers[2] = 7 end)
	local t = room(); t.roxas = ref().roxas; t.axel.r = 0; whole(t)
end)

check.run("the fans of a room: read whole; one bad number costs only them", function()
	local function with(f)
		local t = room(); local tris = t.axel.layers[1].tris
		t.axel.fans = { mat = "fan", tris = tris, at = { { 0, 1039, 1 }, { 600, 1039, 1 } }, turn = 0.026 }
		if f then f(t.axel.fans) end
		local e, why = A.entry(t, "axel"); check.eq(why, nil); check.eq(#e.layers, 3)
		return e
	end
	local e = with(); check.eq(#e.fans.at, 2); check.eq(e.fans.at[2][1], 600); check.eq(e.fans.turn, 0.026); check.eq(e.fans.n, 1)
	check.eq(table.concat(A.mats(e), " "), "floor top light fan")
	for _, x in ipairs({ "5", 0 / 0, math.huge, false }) do
		check.eq(with(function(f) f.turn = x end).fans, nil); check.eq(with(function(f) f.at[2][3] = x end).fans, nil)
		check.eq(with(function(f) local t = { unpack(f.tris) }; t[4] = x; f.tris = t end).fans, nil)
	end
	check.eq(with(function(f) f.at = {} end).fans, nil); check.eq(with(function(f) f.at[1] = 7 end).fans, nil); check.eq(with(function(f) f.mat = nil end).fans, nil)
	check.eq(A.entry(room(), "axel").fans, nil)
	check.eq(with().fansWhy, nil); check.eq(A.entry(room(), "axel").fansWhy, nil, "a build without them: nothing to say")
	local why = with(function(f) f.turn = "5" end).fansWhy; truthy(why:find("fans", 1, true) and not why:find("\n"))
end)

-- Sephiroth's room (builder/arena/depthsbake.py): rock, sky, cogs, the colours of who stands in it
local function depths(f)
	local tris = room().axel.layers[1].tris
	local function l(mat, part, solid) return { mat = mat, part = part, solid = solid ~= false, add = false, shade = part == "floor", u = 0, v = 0, tris = tris } end
	local light = { { 90, 107, 128, 40 }, { 67, 77, 97, 30 } }
	local t = { v = 1, sephiroth = { r = 1522, back = { 0, 0, 0 }, source = "pc", edge = {}, layers = { l("dome", "sky"), l("cloud", "sky", false), l("castle", "far"), l("floor", "floor"), l("rock", "near") },
		cogs = { mat = "cog", tris = tris, at = { { at = { 1, 2, 3 }, size = 0.5, turn = -0.0035 } } }, light = { colours = light, faces = { { 1, 0, -2700, 0, 100, -2700, 0, 0, -2700, 100 } } } } }
	if f then f(t.sephiroth) end
	return A.entry(t, "sephiroth")
end
check.run("a land with a sky: its parts, the cogs, the colours; the pictures in one list", function()
	local e, why = depths(); check.eq(why, nil)
	local p = {} for i, l in ipairs(e.layers) do p[i] = l.part .. (l.shade and "+" or "") .. (l.solid and "" or "?") end
	check.eq(table.concat(p, " "), "sky sky? far floor+ near"); check.eq(e.land, true); check.eq(A.entry(room(), "axel").land, nil); check.eq(A.entry(room(), "axel").layers[1].part, nil)
	check.eq(table.concat(A.mats(e), " "), "dome cloud castle floor rock cog"); check.near(A.scale(e, 600), 1 / 2.54, 1e-12)
	check.eq(e.cogs.at[1].size, 0.5); check.eq(#e.lacks, 0)
	check.eq(#e.light.colours, 2); check.eq(table.concat(e.light.faces[1], " "), "1 0 0 -2700 0 100 -2700 100 0 -2700", "GMod's axes: ahead, left, up; still cm")
	check.eq(depths(function(s) s.layers[2].part = "moon" end), nil, "an unknown part"); check.eq(depths(function(s) s.layers[2].part = nil end), nil, "half a land")
end)
check.run("a land: one bad number in its cogs or its colours costs only them, one plain line", function()
	for _, x in ipairs({ "5", 0 / 0, math.huge, false }) do
		for n, f in pairs({ cogs = { function(s) s.cogs.at[1].turn = x end, function(s) s.cogs.at[1].at[2] = x end, function(s) s.cogs.at[1].size = x end, function(s) s.cogs.at = x end },
			light = { function(s) s.light.colours[2][4] = x end, function(s) s.light.faces[1][5] = x end, function(s) s.light.faces[1][1] = x end, function(s) s.light.colours = x end } }) do
			for i, g in ipairs(f) do
				local e = depths(g); check.eq(#e.layers, 5); check.eq(e[n], nil, n .. i .. tostring(x)); check.eq(#e.lacks, 1)
				truthy(not e.lacks[1]:find("\n"))
			end
		end
	end
	check.eq(depths(function(s) s.light.faces[1][1] = 2 end).light, nil, "a colour that is not there")
	local e = depths(function(s) s.cogs, s.light = nil, nil end); check.eq(#e.lacks, 0, "a build without: nothing to say")
end)

check.run("the things KH2 lets one see through: their places come along; damaged ones: the layer as ever, without them", function()
	local function with(x) return depths(function(s) s.layers[5].spots = x end).layers[5].spots end
	local got = with({ { 636, -636, 0, 600 }, { -636, 636, 0, 600 } }); check.eq(#got, 2); check.eq(table.concat(got[1], " "), "636 -636 0 600")
	check.eq(depths().layers[5].spots, nil)
	for _, x in ipairs({ 5, {}, { 5 }, { { 1, 2, 3 } }, { { 1, 2, 3, 0 / 0 } }, { { 1, 2, 9, 3 } } }) do check.eq(with(x), nil) end
end)

local real = os.getenv("KH2SORA_ARENA_GEN")
if real and real ~= "" then
	check.run("a real build's table", function()
		local e = whole(dofile(real)); check.near(e.r, 1250, 1); check.eq(#e.clouds, 6)
	end)
	check.run("a real build's room of Axel", function()
		local e, why = A.entry(dofile(real), "axel"); check.eq(why, nil); check.eq(e.r, 830)
		local n, floor, top = { 0, 0 }, 0, 0
		for i, l in ipairs(e.layers) do if i < #e.layers then
			if l.low <= 1 then floor, n[1] = floor + 1, n[1] + l.n else top, n[2] = top + 1, n[2] + l.n end
		end end
		check.eq(floor, 8); check.eq(n[1], 812); check.eq(top, 4); check.eq(n[2], 276); check.eq(e.layers[#e.layers].add, true)
		check.eq(#e.fans.at, 3); check.near(e.fans.turn * 120, math.pi, 1e-4)
		for _, p in ipairs(e.fans.at) do check.near(p[2], 1039.2, 0.1) end
	end)
	check.run("a real build's Dark Depths", function()
		local e, why = A.entry(dofile((real:gsub("arena%.lua$", "arena_sephiroth.lua"))), "sephiroth"); check.eq(why, nil); check.eq(#e.lacks, 0); check.eq(#e.cogs.at, 3); check.eq(#e.light.faces, 8)
		local n = 0; for _, l in ipairs(e.layers) do n = n + l.n end; check.eq(n, 8982)
	end)
end

-- the rooms of Saix, Xaldin, Xigbar and Larxene (builder/arena/<boss>room.py): lands too, each in a file of its own
check.run("each of the four has a file of his own", function()
	for _, b in ipairs({ "sephiroth", "saix", "xaldin", "xigbar", "larxene" }) do check.eq(A.file(b), "kh2sora/gen/arena_" .. b .. ".lua") end
	check.eq(A.file("roxas"), "kh2sora/gen/arena.lua"); check.eq(A.file("axel"), "kh2sora/gen/arena.lua")
end)
local function shaped(f)
	local tris = room().axel.layers[1].tris
	local function l(mat, part, solid) return { mat = mat, part = part, solid = solid ~= false, add = false, shade = part == "floor", u = 0, v = 0, tris = tris } end
	local t = { v = 1, xigbar = { r = 1788, back = { 0, 0, 0 }, source = "pc", layers = { l("dome", "sky"), l("hall", "near") }, scope = { rifle = { 0, 0, 550 }, ledge = { 0, 800, 1900 } }, moon = { 1, 2, 0 / 0 },
		shapes = { { n = 0, name = "plain", layers = { l("wood", "floor"), l("side", "near") } }, { n = 3, name = "strip", layers = { l("lane", "floor") } } } } }
	if f then f(t.xigbar) end
	return A.entry(t, "xigbar")
end
check.run("a room with shapes: by their numbers; its other numbers come along when they are whole", function()
	local e, why = shaped(); check.eq(why, nil); check.eq(#e.lacks, 0); check.eq(#e.layers, 2)
	check.eq(e.shapes[0].name, "plain"); check.eq(#e.shapes[0].layers, 2); check.eq(e.shapes[3].layers[1].mat, "lane"); check.eq(e.shapes[1], nil); check.eq(depths().shapes, nil)
	check.eq(table.concat(A.mats(e), " "), "dome hall wood side lane"); check.eq(e.scope.ledge[3], 1900); check.eq(e.moon, nil, "not a number")
end)
check.run("D-BOSS-683: the bridges of his scenes; damaged: one line, all else stays", function()
	local function with(...) local parts = { ... } return shaped(function(x) x.story = {} for i, p in ipairs(parts) do x.story[i] = { mat = "bridge" .. i, part = p, solid = true, add = false, u = 0, v = 0, tris = x.layers[1].tris } end end) end
	check.eq(shaped().story, nil); local e = with("near", "near"); check.eq(#e.lacks, 0); check.eq(#e.story, 2); check.eq(table.concat(A.mats(e), " "), "dome hall wood side lane bridge1 bridge2")
	e = with("near", "sky"); check.eq(e.story, nil); check.eq(#e.lacks, 1); check.eq(#e.layers, 2); check.eq(e.shapes[3] ~= nil, true)
end)
check.run("a damaged shape costs only itself and one line; the plain floor the room", function()
	for _, f in ipairs({ function(s) s.layers[1].tris = 5 end, function(s) s.layers = {} end, function(s) s.layers[1].part = "sky" end, function(s) s.layers[1].part = nil end, function(s) s.n = "x" end }) do
		local e = shaped(function(x) f(x.shapes[2]) end); check.eq(e.shapes[0] ~= nil, true); check.eq(e.shapes[3], nil); check.eq(#e.lacks, 1); truthy(not e.lacks[1]:find("\n"))
		local none, why = shaped(function(x) f(x.shapes[1]) end); check.eq(none, nil); truthy(why:find("stays on the map", 1, true))
	end
	check.eq(shaped(function(x) x.shapes = 5 end), nil); check.eq(shaped(function(x) x.shapes = {} end), nil)
end)
if real and real ~= "" then
	check.run("a real build's rooms of the four: whole, their lines read, the texts fit", function()
		local Ring = require("kh2sora.core.ring")
		for b, want in pairs({ saix = { 26028, 36 }, xaldin = { 19480, 18 }, xigbar = { 14107, 0 }, larxene = { 5480, 0 } }) do
			local t = dofile((real:gsub("arena%.lua$", "arena_" .. b .. ".lua")))
			local e, why = A.entry(t, b); check.eq(why, nil, b); check.eq(#e.lacks, 0)
			local n = 0; for _, l in ipairs(e.layers) do n = n + l.n end
			for _, s in pairs(e.shapes or {}) do for _, l in ipairs(s.layers) do n = n + l.n end end
			local plans, texts, longest = Ring.plans(t[b]), 0, 0
			for k, p in pairs(plans) do
				local s = Ring.plan_text(90, p); check.eq(p.bad, false, b); check.eq(s ~= nil and #s <= 511, true, b .. k)
				local got = Ring.room({ GetRingEdge = function() return s end }); check.eq(got ~= nil and got.cam ~= nil, true, b .. k)
				if want[2] > 0 then check.eq(got.edge.n, want[2]) check.eq(got.cam.over ~= nil, true) end
				texts, longest = texts + 1, math.max(longest, #s)
			end
			check.eq(texts, b == "xigbar" and 5 or 1)
			print(b, "triangles", n, "longest text", longest, "rock", #plans[0].rock, "edge", plans[0].edge ~= nil)
		end
	end)
end

check.run("what glows (D-BOSS-478): a layer's word, and Roxas' for his whole glass; anything else is none", function()
	local function with(x) return depths(function(s) s.layers[5].shine = x end).layers[5].shine end
	check.eq(with(true), true) check.eq(with(nil), nil) check.eq(with("yes"), nil)
end)
