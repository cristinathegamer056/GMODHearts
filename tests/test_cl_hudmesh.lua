-- cl_hudmesh.lua with cl_hud.lua's HudDraw.keep / batch / seq / part: the polygons of before, in few draws, kept per animation step.
local check = require("lib.check")
local Stub = require("lib.hud_stub")

local GROUPS = { { 5, { rect = { 0, -3, 10, 3 }, col4 = { 0x80000080, 0x80000080, 0x8040c0ff, 0x8040c0ff }, f1 = 99, flags = 0x7033, tx = 4, ty = 7 } },
	{ 6, { rect = { 2, 2, 8, 8 }, c0 = 0x80ffffff, f1 = 2000 } } }
local function rig(o)
	o = o or {}
	o.groups = GROUPS
	local S = Stub.new(o)
	S.think()
	S.D = S.K.HudDraw
	-- one drawing, its polygons as sorted lines
	function S.shape(fn)
		S.polys, S.draws, S.built = {}, 0, 0
		fn(S.D)
		local t = {}
		for i, p in ipairs(S.polys) do
			local s = string.format("%s %d %d %d %d %d", p.mat, p.blend, p.r, p.g, p.b, math.floor(p.a))
			for k = 1, #p do s = s .. string.format(" %.4f %.4f %.5f %.5f", p[k][1], p[k][2], p[k][3], p[k][4]) end
			t[i] = s
		end
		table.sort(t)
		return table.concat(t, "\n"), #t
	end
	return S
end

local function quad(x) return { { x = x, y = 0, u = 1, v = 1 }, { x = x + 1, y = 0, u = 2, v = 1 }, { x = x + 1, y = 1, u = 2, v = 2 }, { x = x, y = 1, u = 1, v = 2 } } end

check.run("test_mesh_same_picture", function()
	local want, old = {}, rig({ nomesh = true })
	local scenes = {
		part = function(D) D.part("gauge", 5, 3, 100, 200, 2, 0.4, -7, 1) end,
		part_alpha = function(D) D.part("gauge", 5, 3, 100, 200, 2, 1, 0, 0.5) end,
		seq = function(D) D.seq("gauge", 5, 3, 100, 200, 2, 1) end,
		seq_alpha = function(D) D.seq("gauge", 5, 3, 100, 200, 2, 0.3) end,
		seq_page = function(D) D.ux = 3; D.seq("gauge", 5, 3, 100, 200, 2, 1); D.seq("gauge", 5, 3, 100, 200, 2, 0.5); D.ux = nil end,
		long = function(D) D.seq("gauge", 6, 3, 100, 200, 2, 1) end,
	}
	for name, fn in pairs(scenes) do
		local n
		want[name], n = old.shape(fn)
		check.eq(n > 0, true, name)
	end
	local new = rig() -- the globals are its own now
	for name, fn in pairs(scenes) do
		for i = 1, 3 do check.eq(new.shape(fn), want[name], name .. " time " .. i) end
	end
end)

check.run("test_mesh_kept", function()
	local S = rig()
	local function at(x, f, sx) return function(D) local an = D.part("gauge", 5, f, x, 50, 2, sx, 0, 1); check.eq(an.x, 4); check.eq(an.y, 7) end end
	local _, n = S.shape(at(10, 3))
	check.eq(S.built > 0, true); check.eq(S.draws < n, true, "few draws: " .. S.draws .. " / " .. n)
	local alive = S.alive
	S.shape(at(10, 3)); check.eq(S.built, 0, "the same step: nothing built")
	S.shape(at(400, 3, 0.5)); check.eq(S.built, 0, "nor at another place, or stretched")
	check.eq(S.alive, alive)
	local x0 = S.box(); check.near(x0, 400 + 4 * 2 * 0.5, 1e-6)
	S.shape(at(10, 4)); check.eq(S.built > 0, true, "the next step")
	local two = S.alive
	S.shape(function(D) D.seq("gauge", 5, 3, 0, 0, 1, 1) end); check.eq(S.built, 0, "seq draws the same step")
	S.cv.kh2sora_test_hudbright = 0; S.shape(at(10, 3)); check.eq(S.built > 0, true, "clamped is another picture"); S.cv.kh2sora_test_hudbright = 1
	S.shape(at(10, 3)); check.eq(S.built, 0)
	check.eq(S.alive > two, true)
	S.sora = false; S.think(); check.eq(S.alive, 0, "HUD off: all freed")
	S.sora = true; S.think(); S.shape(at(10, 3)); check.eq(S.built > 0, true)
	S.K.HudLook("kh2"); check.eq(S.alive, 0, "another look")
end)

check.run("test_mesh_big_loop", function() -- a loop whose steps would push everything else out is gathered, not kept
	local S = rig({ edit = function(T) -- 1000 frames of 85 quads (f1 = 999)
		Stub.add_ag(T, 7, { rect = { 0, 0, 5, 5 }, f1 = 999 })
		local g = T.seqs.gauge
		local sg = g.sgroups[g.anims[g.agroups[7][1]][2]]
		local row = g.parts[sg[1]]
		sg[1] = #g.parts + 1
		for _ = 1, 85 do g.parts[#g.parts + 1] = { unpack(row) } end
		sg[2] = 85
	end })
	for f = 0, 9 do S.shape(function(D) D.seq("gauge", 7, f, 0, 0, 1, 1) end); check.eq(#S.polys, 85) end
	check.eq(select(1, S.D.mesh.kept()), 1, "the first step told"); check.eq(S.built, 340)
end)

check.run("test_mesh_limit", function()
	local S = rig()
	local M, D, mat, sheet = S.D.mesh, S.D, S.K.Hud.mats.gauge, S.K.Hud.data.sheets.gauge
	local o, p = {}, quad(0)
	local function fn(ox, oy, unit) for _ = 1, 7000 do D.poly(mat, sheet, p, ox, oy, unit, { 1, 1, 1, 1 }, 0) end end
	for i = 1, 22 do D.keep(o, "k", i, 0, 0, 1, fn) end
	check.eq(select(2, M.kept()), 154000)
	D.keep(o, "k", 1, 0, 0, 1, fn) -- drawn again: the newest
	D.keep(o, "k", 23, 0, 0, 1, fn)
	check.eq(select(1, M.kept()), 22, "the oldest gone")
	S.built = 0; D.keep(o, "k", 1, 0, 0, 1, fn); check.eq(S.built, 0, "1 was used"); D.keep(o, "k", 2, 0, 0, 1, fn); check.eq(S.built, 28000, "2 was the one")
	check.eq(S.alive, 44, "freed as well: 7000 quads are two meshes")
	M.drop(); check.eq(select(2, M.kept()), 0); check.eq(S.alive, 0)
	local b = {}
	local function tiny(ox, oy, unit) for i = 0, 99 do D.poly(mat, sheet, p, ox, oy, unit, { 1, 1, 1, 1 }, i % 2) end end -- 100 meshes of a quad
	for i = 1, 241 do D.keep(b, "k", i, 0, 0, 1, tiny) end
	local n, quads, objects = M.kept()
	check.eq(n, 240, "many small ones: the count of meshes ends it"); check.eq(quads, 24000); check.eq(objects, 24000); check.eq(S.alive, 24000)
	M.drop(); check.eq(select(3, M.kept()), 0); check.eq(S.alive, 0)
end)

check.run("test_mesh_keep_text", function() -- as a menu text: passes of glyphs, its own owner table and colour
	local S = rig()
	local D, mat, sheet = S.D, S.K.Hud.mats.gauge, S.K.Hud.data.sheets.gauge
	local text, white, grey = { quad(0), quad(2), quad(4) }, { { 1, 1, 1, 1 }, { 0.5, 0.5, 0.5, 1 }, { 0.5, 0.5, 0.5, 1 } }, { { 0.5, 0.5, 0.5, 1 } }
	local function glyphs(ox, oy, unit, t, c)
		for pass = 1, #c do for i = 1, #t do D.poly(mat, sheet, t[i], ox, oy, unit, c[pass], pass == 1 and 0 or 1) end end
	end
	local a = S.shape(function() glyphs(30, 40, 2, text, white) end)
	check.eq(S.draws, 9)
	check.eq(S.shape(function() D.keep(text, white, 1, 30, 40, 2, glyphs) end), a); check.eq(S.draws, 2)
	S.shape(function() D.keep(text, white, 1, 90, 40, 2, glyphs) end); check.eq(S.built, 0)
	S.shape(function() D.keep(text, grey, 1, 90, 40, 2, glyphs) end); check.eq(S.built, 12)
	S.cv.kh2sora_test_hudpoly = 1
	check.eq(S.shape(function() D.keep(text, white, 1, 30, 40, 2, glyphs) end), a, "without meshes"); check.eq(S.draws, 9)
end)

check.run("test_mesh_open", function()
	local S = rig()
	local D, mat, sheet = S.D, S.K.Hud.mats.gauge, S.K.Hud.data.sheets.gauge
	local function one(x, b) D.poly(mat, sheet, quad(x), 0, 0, 1, { 1, 1, 1, 1 }, b or 0) end
	S.polys, S.draws = {}, 0
	D.batch(true); one(1); one(2); check.eq(#S.polys, 0, "waits")
	D.part("gauge", 5, 3, 0, 0, 1) -- a kept piece between them
	local n = #S.polys
	check.eq(S.polys[1][1][1], 1, "what came before lies under it"); check.eq(n > 3, true)
	one(7); D.part("gauge", 5, 4, 0, 0, 1, 1, 0, 0.5); check.eq(S.polys[n + 1][1][1], 7, "before a gathered piece too")
	n = #S.polys; one(8); one(9); D.batch(false)
	check.eq(#S.polys, n + 2); check.eq(S.polys[n + 1][1][1], 8)
	one(5); check.eq(#S.polys, n + 3, "closed: at once"); check.eq(S.D.mesh.on, false)
	D.batch(true); check.eq(D.batch(true), false, "one at a time"); D.batch(false); D.batch(false)
	-- an error inside: the next frame is whole
	D.batch(true)
	check.eq(pcall(D.keep, {}, 1, 1, 0, 0, 1, function() error("x") end), false)
	S.think(); S.polys = {}; one(3); check.eq(#S.polys, 1); check.eq(D.ux, nil)
	S.shape(function() D.part("gauge", 5, 3, 0, 0, 1) end); check.eq(S.built, 0, "what was kept still is")
end)

check.run("test_mesh_sizes", function() -- review: a second view at another size must not rebuild everything
	local S = rig({ w = 1920, h = 1080, cv = { kh2sora_feature_drive = 1 } })
	S.me.pts = 450; for _ = 1, 3 do S.paint() end
	local w, h = ScrW, ScrH
	local made = 0
	local Mesh0 = _G.Mesh; _G.Mesh = function(...) made = made + 1; return Mesh0(...) end
	local x1 = S.box()
	S.dt = 0
	S.paint(); made = 0
	for _ = 1, 4 do
		_G.ScrW, _G.ScrH = function() return 640 end, function() return 360 end; S.polys = {}; S.paint()
		check.eq(S.box() < x1, true, "laid out for that view")
		_G.ScrW, _G.ScrH = w, h; S.paint()
	end
	check.eq(made, 0, "no mesh made")
	check.eq(S.alive > 0, true); S.hooks["OnScreenSizeChanged/kh2sora_hud"](); check.eq(S.alive, 0, "the screen itself changed")
	S.paint(); check.eq(S.alive > 0, true); S.hooks["ShutDown/kh2sora_hud"](); check.eq(S.alive, 0, "the game ends")
	S.paint(); check.eq(S.alive > 0, true)
	dofile("addon/kh2sora/lua/kh2sora/cl_hud.lua"); check.eq(S.alive, 0, "the file loaded again")
end)

check.run("test_mesh_abort", function() -- review: an error in the middle of a draw leaves nothing set
	local S = rig()
	local D = S.D
	local draw = function() D.part("gauge", 5, 3, 10, 10, 2) end
	draw()
	local set = render.SetMaterial
	render.SetMaterial = function() if S.blend() ~= 0 then error("x") end end
	check.eq(pcall(draw), false); render.SetMaterial = set
	check.eq(S.matrix, true); check.eq(S.blend() ~= 0, true)
	S.think(); check.eq(S.matrix, false, "the matrix"); check.eq(S.blend(), 0, "the blend")
	local n = S.switches or 0; S.think(); check.eq(S.switches or 0, n, "nothing to do: nothing called")
	S.shape(draw); check.eq(S.built, 0)
	S.cv.kh2sora_test_hudpoly = 1
	local dp = surface.DrawPoly
	surface.DrawPoly = function() if S.blend() ~= 0 then error("x") end end
	check.eq(pcall(draw), false); surface.DrawPoly = dp
	S.think(); check.eq(S.blend(), 0, "polygons too"); check.eq(D.batch(true), true, "not held"); D.batch(false)
end)

check.run("test_mesh_none_left", function() -- review: Mesh() may give nothing
	local old = rig({ nomesh = true })
	local fn = function(D) D.part("gauge", 5, 3, 10, 10, 2); D.seq("gauge", 5, 4, 10, 10, 2, 1); D.keep({}, 1, 1, 10, 10, 2, function(x, y, u) D.part("gauge", 5, 6, x, y, u) end) end
	local inBatch = function(D) D.batch(true); D.poly(KH2Sora.Hud.mats.gauge, KH2Sora.Hud.data.sheets.gauge, quad(0), 1, 1, 2, { 1, 1, 1, 1 }, 0); D.part("gauge", 5, 3, 10, 10, 2); D.batch(false) end
	local want, wantB = old.shape(fn), old.shape(inBatch)
	local S = rig()
	S.nomem = true
	check.eq(S.shape(fn), want, "polygons"); check.eq(S.D.mesh.ready(), false); check.eq(S.alive, 0)
	S.nomem = false; S.shape(fn); check.eq(S.built, 0, "for good"); check.eq(S.seen("HUD meshes"), 1, "said once")
	package.loaded["kh2sora.cl_hudmesh"] = nil -- it had given up for good
	S = rig(); S.nomem = true
	check.eq(S.shape(inBatch), wantB, "in an open batch: what it held is drawn once"); check.eq(S.alive, 0)
end)

check.run("test_mesh_no_garbage", function()
	local S = rig({ paint = { "t" } })
	local f = 0
	S.hooks["HUDPaint/t"] = function()
		f = (f + 1) % 100
		S.D.batch(true); S.D.part("gauge", 5, f, 5, 5, 2, 0.5, 1, 1); S.D.batch(false)
		S.D.part("gauge", 5, f, 5, 5, 2, 1, 0, 0.5)
		S.D.seq("gauge", 6, 1000 + f, 5, 5, 2, 1)
	end
	S.cost(); S.cost()
	check.eq(math.min(S.cost(), S.cost(), S.cost()) < 0.1, true, "KB a frame: " .. S.cost())
end)
