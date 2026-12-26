-- cl_townobj.lua under small GMod stubs: the moving things of the town are built once, drawn where the server's clock has them, and leave nothing behind.
local check = require("lib.check")
local logs, made, dead, draws, now, mats, bad, eye, look = {}, 0, 0, {}, 0, {}, nil, { 0, 0, 0 }, { 1, 0, 0 }
local stack, failDraw, drawing = {}, false, nil
local function vec(x, y, z) return { x = x, y = y, z = z, SetUnpacked = function(s, a, b, c) s.x, s.y, s.z = a, b, c end } end
_G.Vector = vec
_G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.Matrix = function() return { SetUnpacked = function(s, ...) s.n = { ... } end } end
_G.CurTime = function() return now end
_G.EyePos = function() return vec(eye[1], eye[2], eye[3]) end
_G.EyeVector = function() return vec(look[1], look[2], look[3]) end
_G.MATERIAL_TRIANGLES = 2
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.Material = function(n) mats[#mats + 1] = n return { n = n, IsError = function() return n == bad end } end
local set
_G.render = { SetMaterial = function(m) set = m end }
_G.cam = { PushModelMatrix = function(m) stack[#stack + 1] = m end, PopModelMatrix = function() stack[#stack] = nil end }
_G.Mesh = function(m)
	made = made + 1
	local me = { alive = true }
	me.BuildFromTriangles = function(_, t) assert(#t > 0 and #t % 3 == 0) me.t = t end
	me.IsValid = function() return me.alive end
	me.Destroy = function() me.alive = false dead = dead + 1 end
	me.Draw = function()
		assert(me.alive)
		if failDraw then error("no mesh") end
		local a = stack[#stack].n
		draws[#draws + 1] = { mat = set.n, x = a[4], y = a[8], z = a[12], t = me.t, m = a }
	end
	return me
end
_G.mesh = {
	Begin = function(kind, n) assert(kind == 2 and not drawing) drawing = { mat = set.n, n = n, v = {} } end,
	Position = function(v) drawing.at = { v.x, v.y, v.z } end, TexCoord = function(s, u, v) assert(s == 0) drawing.u, drawing.w = u, v end,
	Color = function(r, g, b, a) drawing.c = { r, g, b, a } end,
	AdvanceVertex = function() drawing.v[#drawing.v + 1] = { drawing.at[1], drawing.at[2], drawing.at[3], drawing.u, drawing.w, unpack(drawing.c) } end,
	End = function() assert(#drawing.v == 3 * drawing.n) draws[#draws + 1] = drawing drawing = nil end,
}
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
dofile("addon/kh2sora/lua/kh2sora/cl_townobj.lua")
local S = _G.KH2Sora

local REST = { 1, 1, 1, 0, 0, 0, 0, 0, 0 }
local TRI = { 0, 0, 0, 0, 0, 255, 128, 64, 255, 320, 0, 0, 4096, 0, 255, 255, 255, 255, 0, 320, 0, 0, 2048, 1, 2, 3, 255 }
local function table_()
	local run = { { 7, { 1, 0, 0, 0, 0, 1, 600, 600, 0, 0 } } }
	return {
		models = { { lists = { { mat = "body", how = "solid", bone = 1, tris = TRI }, { mat = "glass", how = "cut", bone = 1, tris = TRI } } },
			{ lists = { { mat = "cloth", how = "cut", on = { 1, 1, 2 }, tris = TRI } } } },
		things = { { model = 1, at = { 1, 1, 1, 0, 0, 0, 1000, 0, 100 }, start = 0, length = 600, bones = { { parent = 0, rest = REST, curves = run } } },
			{ model = 1, at = { -1, 1, 1, 0, 0, 0, 5000, 0, 100 }, start = 0, length = 600, bones = { { parent = 0, rest = REST, curves = run } } },
			{ model = 2, at = { 1, 1, 1, 0, 0, 0, 200, 0, 0 }, start = 60, length = 120, bones = { { parent = 0, rest = REST, curves = {} }, { parent = 1, rest = { 1, 1, 1, 0, 0, 0, 0, 0, -10 }, curves = { { 8, { 1, 0, 0, 0, 0, 1, 120, 12, 0, 0 } } } } } } },
	}
end
local function fresh() logs, made, dead, draws, now, mats, bad, eye, look, failDraw = {}, 0, 0, {}, 0, {}, nil, { 0, 0, 0 }, { 1, 0, 0 }, false end
local function draw(h, pass) draws = {} S.TownObjDraw(h, pass) assert(#stack == 0 and drawing == nil, "left open") return draws end

check.run("a model is built once for all its places; pieces and meshes are told to who builds", function()
	fresh()
	local pieces, kept = 0, {}
	local h = S.TownObjBuild(table_(), { 0, 0, 0 }, function() pieces = pieces + 1 end, function(m) kept[#kept + 1] = m end)
	check.eq(made, 2) check.eq(#kept, 2) check.eq(pieces >= 3, true)
	local n = 0
	for m in pairs(h.mats) do n = n + 1 check.eq(type(m.n), "string") end
	check.eq(n, 3, "the pictures, for the town's own tint")
	check.eq(logs[1], "TOWN moving things=3 left=0")
	S.TownObjDrop(h) S.TownObjDrop(h)
	check.eq(dead, 2)
end)

check.run("each stands where the server's clock has it; the area's own place on top", function()
	fresh()
	local h = S.TownObjBuild(table_(), { 10, 20, 30 })
	now = 2 -- 120 GFR
	local d = draw(h)
	check.eq(#d, 5)
	check.eq(d[1].mat .. d[2].mat .. d[3].mat .. d[4].mat .. d[5].mat, "bodyglassbodyglasscloth")
	check.near(d[1].x, 1130, 1e-6) check.near(d[1].y, 20, 1e-6) check.near(d[1].z, 130, 1e-6)
	check.near(d[3].x, 4890, 1e-6, "a mirrored place runs the other way")
	check.eq(#d[1].m, 16) check.eq(d[1].m[13] + d[1].m[14] + d[1].m[15], 0) check.eq(d[1].m[16], 1)
	check.eq(d[1].t[2].pos.x, 10) check.eq(d[1].t[2].u, 1) check.eq(d[1].t[1].color.g, 128)
	now = 12 -- a round of ten seconds later
	local e = draw(h)
	check.near(e[1].x, 1130, 1e-6)
end)

check.run("in a view that stands in the area's own axes (cl_town.lua near) its place is left out, for models and cloth; what is seen is the same", function()
	fresh()
	local h = S.TownObjBuild(table_(), { 10, 20, 30 })
	now = 2
	local map = draw(h)
	draws = {} S.TownObjDraw(h, "solid", true) check.eq(#stack, 0) check.eq(#draws, #map)
	for i = 1, 4 do check.near(draws[i].x, map[i].x - 10, 1e-6) check.near(draws[i].y, map[i].y - 20, 1e-6) check.near(draws[i].z, map[i].z - 30, 1e-6) end
	for i = 1, 3 do for k, by in ipairs({ 10, 20, 30 }) do check.near(draws[5].v[i][k], map[5].v[i][k] - by, 1e-6) end end
end)

check.run("see-through lists come in the see-through pass, in the table's order; what is bright or moves is told", function()
	fresh()
	local t = table_()
	t.models[1].lists[2] = { mat = "shadow", how = "alpha", bone = 1, tris = TRI, bright = true, u = 0, v = 0.5 }
	t.models[1].lists[3] = { mat = "glow", how = "add", bone = 1, tris = TRI }
	local h = S.TownObjBuild(t, { 0, 0, 0 })
	local s, a = draw(h, "solid"), nil
	check.eq(s[1].mat .. s[2].mat .. s[3].mat, "bodybodycloth") check.eq(#s, 3)
	a = draw(h, "alpha")
	check.eq(a[1].mat .. a[2].mat .. a[3].mat .. a[4].mat, "shadowglowshadowglow") check.eq(#a, 4)
	local by, moves = {}, 0
	for m, k in pairs(h.mats) do by[m.n] = k end
	check.eq(by.body, 1) check.near(by.shadow, 255 / 128, 1e-9)
	for m, v in pairs(h.moves) do moves = moves + 1 check.eq(m.n, "shadow") check.eq(v.u, 0) check.eq(v.v, 0.5) end
	check.eq(moves, 1)
end)

check.run("a thing without a list of that pass is not reckoned in it", function()
	fresh()
	local t = table_()
	t.models[1].lists[2] = { mat = "shadow", how = "alpha", bone = 1, tris = TRI }
	local h = S.TownObjBuild(t, { 0, 0, 0 })
	local T = require("kh2sora.core.townobj")
	local real, n = T.bones, 0
	T.bones = function(...) n = n + 1 return real(...) end
	check.eq(#draw(h, "alpha"), 2) check.eq(n, 2, "not the cloth") n = 0
	check.eq(#draw(h, "solid"), 3) check.eq(n, 3)
	T.bones = real
end)

check.run("a cloth's corners hang on their own bones", function()
	fresh()
	local h = S.TownObjBuild(table_(), { 0, 0, 0 })
	now = 0.5 -- 30 + 60 GFR of 120: 9 u to the side
	local d = draw(h)
	local v = d[#d].v
	check.eq(d[#d].n, 1)
	check.near(v[1][1], 200, 1e-6) check.near(v[2][1], 210, 1e-6)
	check.near(v[3][1], 200, 1e-6) check.near(v[3][2], 19, 1e-6) check.near(v[3][3], -10, 1e-6)
	check.eq(v[2][4], 1) check.eq(v[3][5], 0.5) check.eq(v[3][8], 3) check.eq(v[1][9], 255)
end)

check.run("what lies behind the eye or a kilometre under the ground costs nothing", function()
	fresh()
	local t = table_()
	t.things[1].at[9] = -39000
	local h = S.TownObjBuild(t, { 0, 0, 0 })
	check.eq(#draw(h), 3)
	eye = { 3000, 0, 0 }
	check.eq(#draw(h), 2, "the cloth is behind")
	look = { -1, 0, 0 }
	check.eq(#draw(h), 1, "only the cloth")
end)

check.run("an error while they are built: none, one line, nothing left; a coroutine that builds them goes on", function()
	fresh()
	local real, n = _G.Mesh, 0
	_G.Mesh = function(m) n = n + 1 if n == 2 then error("no memory") end return real(m) end
	local h, pieces = "?", 0
	local co = coroutine.create(function() h = S.TownObjBuild(table_(), { 0, 0, 0 }, coroutine.yield) return "on" end)
	local ok, last
	repeat ok, last = coroutine.resume(co) pieces = pieces + 1 until not ok or coroutine.status(co) == "dead"
	_G.Mesh = real
	check.eq(ok, true) check.eq(last, "on") check.eq(h, nil) check.eq(made, 1) check.eq(dead, 1) check.eq(pieces > 2, true, "it still rests between two pieces")
	check.eq(#logs, 1) check.eq(logs[1]:find("TOWN no moving things: error:", 1, true), 1)
end)

check.run("nothing in this build, or a damaged table: nil, one line for the damage", function()
	fresh()
	check.eq(S.TownObjBuild(nil, { 0, 0, 0 }), nil) check.eq(#logs, 0)
	local t = table_()
	t.things[1].bones = {}
	check.eq(S.TownObjBuild(t, { 0, 0, 0 }), nil)
	check.eq(#logs, 1) check.eq(made, 0)
	check.eq(logs[1]:find("TOWN no moving things: the table is damaged", 1, true), 1)
	S.TownObjDraw(nil) S.TownObjDrop(nil)
end)

check.run("a picture that is not there leaves out what wears it", function()
	fresh()
	bad = "cloth"
	local h = S.TownObjBuild(table_(), { 0, 0, 0 })
	check.eq(#draw(h), 4)
	check.eq(logs[1], "TOWN moving things=2 left=1 (the first: cloth)")
end)

check.run("an error while drawing: one line, nothing pushed, no more of them", function()
	fresh()
	local h = S.TownObjBuild(table_(), { 0, 0, 0 })
	failDraw = true
	draw(h)
	failDraw = false
	check.eq(#draw(h), 0)
	check.eq(#logs, 2) check.eq(logs[2]:find("TOWN moving things: error: ", 1, true), 1)
end)
