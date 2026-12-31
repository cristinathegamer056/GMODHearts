-- cl_hudmesh.lua with cl_hud.lua's HudDraw.keep / batch / seq / part: the polygons of before, in few draws, kept per animation step.
local check = require("lib.check")
local Stub = require("lib.hud_stub")

local GROUPS = { { 5, { rect = { 0, -3, 10, 3 }, col4 = { 0x80000080, 0x80000080, 0x8040c0ff, 0x8040c0ff }, f1 = 99, flags = 0x7033, tx = 4, ty = 7, c1 = 0x80909090 } },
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

check.run("test_mirrored_faces_front", function() -- a sprite mirrored by its part or by its animation is drawn clockwise as all others, with the picture still mirrored
	for _, o in ipairs({ {}, { nomesh = true } }) do
		o.edit = function(T)
			Stub.add_ag(T, 8, { rect = { 0, 0, 10, 4 }, c0 = 0x80808080, f1 = 9 })
			Stub.add_ag(T, 9, { rect = { 10, 0, 0, 4 }, c0 = 0x80808080, f1 = 9 })
			Stub.add_ag(T, 10, { rect = { 0, 4, 10, 0 }, c0 = 0x80808080, f1 = 9 })
		end
		local S = rig(o)
		local function one(ag)
			S.shape(function(D) D.part("gauge", ag, 0, 100, 50, 2) end)
			local p, area, at = S.polys[1], 0, {}
			for i = 1, #p do local a, b = p[i], p[i % #p + 1]; area = area + a[1] * b[2] - b[1] * a[2]; at[("%d %d"):format(a[1], a[2])] = { a[3], a[4] } end
			return area, at
		end
		local plain, a = one(8)
		local across, b = one(9)
		local down, c = one(10)
		check.eq(plain > 0, true); check.near(across, plain, 1e-6); check.near(down, plain, 1e-6)
		check.eq(b["100 50"][1], a["120 50"][1], "its left has the picture's right"); check.eq(c["100 50"][2], a["100 58"][2], "its top the picture's bottom")
	end
end)

check.run("test_light_counts_twice", function() -- HudDraw.light, a sprite that scrolls: white corners, alpha x alpha, also on the way from one side to the other
	local S = rig({ edit = function(T)
		Stub.add_ag(T, 8, { rect = { 0, 0, 10, 4 }, col4 = { 0x00808080, 0x80808080, 0x00808080, 0x80808080 }, f1 = 9 })
		Stub.add_ag(T, 9, { rect = { 0, 0, 10, 4 }, c0 = 0x40808080, f1 = 9 })
		local q = T.seqs.gauge.sprites
		q[#q][5], q[#q - 1][5] = 0.001, 0.001
	end })
	_G.CreateMaterial = function(n) return { SetTexture = function() end, GetName = function() return n end } end
	S.shape(function(D) D.light("gauge", 9, 0, 100, 50, 2) end)
	check.eq(#S.polys, 2, "cut where it comes round") check.eq(S.polys[1].blend, 1)
	for _, p in ipairs(S.polys) do check.eq(math.floor(p.a), 63, "a half: a quarter") end
	local _, n = S.shape(function(D) D.light("gauge", 8, 0, 100, 50, 2) end)
	check.eq(n, 17)
	local x0, _, x1 = S.box() check.near(x0, 100, 1e-6) check.near(x1, 120, 1e-6)
	for _, p in ipairs(S.polys) do check.eq(p.r, 255) end
end)

check.run("light: the strength counts once, of what scrolls twice; a layer of the sheet for each colour; what scrolls comes round (D-BOSS-503)", function()
	local sheet
	local S = rig({ edit = function(T)
		Stub.add_ag(T, 8, { rect = { 0, 0, 16, 4 }, col4 = { 0x40F050B4, 0x40F050B4, 0x40F050B4, 0x40F050B4 }, c0 = 0x40808080, f1 = 99 })
		Stub.add_ag(T, 9, { rect = { 0, 0, 16, 4 }, c0 = 0x40808080, f1 = 99 })
		local g = T.seqs.gauge
		sheet = T.sheets[g.sheet] -- (the one it draws with: a real build's has another size)
		local s = g.sprites[g.parts[g.sgroups[g.anims[g.agroups[9][1]][2]][1]][5]]
		s[1], s[3], s[5] = 0, 7, 0.001
	end })
	_G.CreateMaterial = function(n) return { SetTexture = function() end, GetName = function() return n end } end
	local sh = sheet
	local rows = { n = 3, at = { [0x808080] = { [0xF050B4] = 2, [0x808080] = 0 } } }
	S.shape(function(D) D.light("gauge", 8, 0, 100, 50, 2, rows) end)
	check.eq(#S.polys, 1) check.eq(math.floor(S.polys[1].a), 63, "0.5 x 0.5")
	local v2 = S.polys[1][1][4]
	S.shape(function(D) D.light("gauge", 9, 90, 100, 50, 2, { n = 2, once = true, at = { [0x808080] = { [0x808080] = 1 } } }) end) -- (the PS2's rule, D-BOSS-568)
	local ran = #S.polys
	check.eq(ran, 2, "it runs"); check.eq(math.floor(S.polys[1].a), 127, "its strength counts once")
	S.shape(function(D) D.light("gauge", 8, 0, 100, 50, 2, { n = 3, at = { [0x808080] = { [0xF050B4] = 0 } } }) end)
	check.near(v2 - S.polys[1][1][4], 2 * sh.ps2h * (sh.scale or 1) / sh.th, 1e-6)
	-- 0.001 of the sheet a step (EXE): at step 90 2.88 of its 8 columns on; past the last one the first again
	S.shape(function(D) D.light("gauge", 9, 90, 100, 50, 2, { n = 1, at = { [0x808080] = { [0x808080] = 0 } } }) end)
	local lo, hi, wide = 9, -9, 0
	for _, p in ipairs(S.polys) do
		local a, b = p[1], p[2]
		lo, hi = math.min(lo, a[3], b[3]), math.max(hi, a[3], b[3])
		check.eq(b[3] > a[3], true, "each piece runs on")
		wide = wide + (b[1] - a[1])
	end
	check.eq(#S.polys, 2) check.near(wide, 32, 1e-6)
	local px, half = (sh.scale or 1) / sh.tw, 0.5 / (sh.scale or 1) + 0.01 -- (half a texel of that sheet)
	check.eq(lo >= (half - 0.02) * px and hi <= (8 + half) * px, true, ("inside its strip: %.3f to %.3f"):format(lo / px, hi / px))
end)

check.run("Saix's glow is added on the screen's own numbers, as KH2 adds it: strength once, over white as one pass more; the published HUD's is as before (D-BOSS-630)", function()
	for _, none in ipairs({ false, true }) do
		local S = rig({ made = true, nomesh = none, edit = function(T)
			Stub.add_ag(T, 8, { rect = { 0, 0, 10, 4 }, c0 = 0x404080ff, f1 = 9 }) -- (DATA EH15_MS104 group 10: FF 80 40, strength 0x18 to 0x80)
			local g = T.seqs.gauge
			g.anims[g.agroups[8][1]][35] = 1
			Stub.add_ag(T, 9, { rect = { 0, 0, 10, 4 }, c0 = 0x804080ff, f1 = 9 }) -- (not added: the sign itself)
			T.seqs.berserk = setmetatable({}, { __index = g }) -- (a table of its own: the meshes are kept by it)
		end })
		local keys
		_G.CreateMaterial = function(n, _, kv) keys = kv return { n = n, SetTexture = function() end, GetName = function() return n end } end
		local function sum(seq, ag)
			S.shape(function(D) D.part(seq, ag, 0, 100, 50, 2) end)
			local r, own = { 0, 0, 0 }, 0
			for _, p in ipairs(S.polys) do
				if tostring(p.mat):find("kh2sora_light_berserk", 1, true) then own = own + 1 end
				r[1], r[2], r[3] = r[1] + p.r * p.a / 255, r[2] + p.g * p.a / 255, r[3] + p.b * p.a / 255
			end
			return r, own, #S.polys
		end
		local published = sum("gauge", 8)
		local r, own, n = sum("berserk", 8)
		check.eq(own, n, "all of it the picture's own numbers"); check.eq(n, 2)
		check.eq(keys["$gammacolorread"] == 1 and keys["$linearwrite"] == 1, true)
		check.near(r[1], 255 * 255 / 128 / 2, 2); check.near(r[2], 127.5, 2); check.near(r[3], 63.75, 2) -- of a texel of 128 half is seen
		local again, own2 = sum("gauge", 8)
		check.eq(own2, 0, "a published piece keeps its material"); check.eq(again[1], published[1]); check.eq(published[1] > r[1] + 50, true)
		local _, o3 = sum("berserk", 9); check.eq(o3, 0, "what is not added light is drawn as before")
	end
end)

check.run("test_mesh_kept", function()
	local S = rig({ made = true }) -- (its own group 5)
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

-- the speed job (2026-12-22): a calm HUD sends no corners at all, its HP gauge and Drive fill are kept like the rest
local function fresh() package.loaded["kh2sora.cl_hudmesh"] = nil end -- (test_mesh_none_left leaves it without meshes)
local function hudRig()
	fresh()
	local S = Stub.new({ cv = { kh2sora_debug_hud = 0, kh2sora_feature_drive = 1 }, groups = { { 122, {} }, { 125, {} }, { 126, { f1 = 90 } }, { 127, { f1 = 90 } }, { 132, { f1 = 40, c0 = 0x80000080, c1 = 0x80ffffff } } } })
	S.me.hp, S.me.max, S.me.pts = 100, 100, 350
	S.think()
	function S.sent(n) local b = 0 for _ = 1, n or 1 do S.built, S.draws = 0, 0 S.paint() b = math.max(b, S.built) end return b end
	return S
end

check.run("test_gauges_at_rest_send_nothing", function()
	local S = hudRig()
	S.sent(400)
	check.eq(S.sent(120), 0, "calm: only kept meshes")
	S.me.hp = 60; check.eq(S.sent(1) > 0, true, "a hit: the red ghost runs")
	S.sent(400); check.eq(S.sent(120), 0, "calm again at 60")
	S.me.pts = 420; check.eq(S.sent(1) > 0, true, "the Drive fill moved")
	S.sent(400); check.eq(S.sent(120), 0)
	S.me.hp = 20; S.sent(400); check.eq(S.sent(120), 0, "low HP: its 41 steps are kept")
end)

check.run("test_gauges_kept_same_picture", function() -- the kept gauge = the gathered one, corner by corner
	local function lines(S)
		local t, open = {}, {}
		for _, p in ipairs(S.polys) do
			for i = 2, #p - 1, 2 do -- (a polygon = the quads core/hudbatch.lua makes of it)
				local s = ("%s %d %d %d %d %d"):format(p.mat, p.blend, p.r, p.g, p.b, math.floor(p.a))
				local q = {}
				for k = 1, 4 do local c = p[k == 1 and 1 or math.min(#p, i + k - 2)] q[k] = { c[1], c[2], c[3], c[4] } end
				-- the kept strip ends between two pixels, the rest of its last band goes on from there (cl_hud.lua partEdge): the same quad in two pieces, so here one again
				local flat = q[1][2] == q[2][2] and q[3][2] == q[4][2] and q[1][1] == q[4][1] and q[2][1] == q[3][1]
				local function edge(a, b) return ("%s|%.3f %.3f %.3f %.4f %.4f %.4f"):format(s, a[1], a[2], b[2], a[3], a[4], b[4]) end
				local l = flat and open[edge(q[1], q[4])]
				local at = l and table.remove(l)
				if at then at.q[2], at.q[3] = q[2], q[3] else at = { s = s, q = q } t[#t + 1] = at end
				if flat and q[2][1] % 1 == 0 then -- (only a whole pixel is such a border)
					local e = edge(q[2], q[3])
					open[e] = open[e] or {}
					table.insert(open[e], at)
				end
			end
		end
		for i, at in ipairs(t) do
			for k = 1, 4 do local c = at.q[k] at.s = at.s .. (" %.3f %.3f %.4f %.4f"):format(c[1], c[2], c[3], c[4]) end
			t[i] = at.s
		end
		table.sort(t)
		return table.concat(t, "\n")
	end
	local a, b = {}, {}
	for k, o in ipairs({ a, b }) do
		local S = hudRig()
		S.cv.kh2sora_test_hudpoly = k == 2 and 1 or 0 -- 1 = polygon by polygon
		for i = 1, 900 do
			if i == 300 then S.me.hp = 73 elseif i == 500 then S.me.hp = 18 elseif i == 700 then S.me.hp, S.me.pts = 90, 510 end
			S.paint()
			if i % 37 == 0 or i == 301 or i == 701 then o[#o + 1] = lines(S) end
		end
	end
	for i = 1, #a do check.eq(a[i], b[i], "picture " .. i) end
end)

check.run("test_still_groups_one_mesh", function() -- a group that looks the same in all its frames is one mesh, not one a frame
	fresh() local S = rig({ made = true })
	local D = S.D
	Stub.add_ag(S.bake, 9, { rect = { 0, 0, 4, 4 }, f1 = 59 })
	S.shape(function() D.part("gauge", 9, 0, 0, 0, 1) end)
	local n = S.alive
	for f = 1, 59 do S.shape(function() D.part("gauge", 9, f, 0, 0, 1) end); check.eq(S.built, 0, "frame " .. f) end
	check.eq(S.alive, n)
	S.shape(function() D.part("gauge", 5, 1, 0, 0, 1) end); local m = S.alive
	S.shape(function() D.part("gauge", 5, 2, 0, 0, 1) end); check.eq(S.alive > m, true, "one that moves: a mesh each")
end)

check.run("test_added_passes_one_draw", function() -- equal added passes lie in one mesh when they are few
	fresh() local S = rig()
	S.shape(function(D) D.part("gauge", 5, 3, 0, 0, 1) end)
	local _, n = S.shape(function(D) D.part("gauge", 5, 3, 0, 0, 1) end)
	check.eq(S.draws <= 2, true, "the plain pass, the added ones: " .. S.draws .. " draws of " .. n)
end)

check.run("test_gauge_slow_healing_builds_little", function() -- low HP: the pulsing back is the same whatever HP is; a new value is the green alone
	local S = hudRig()
	S.me.hp = 10; S.sent(400)
	local M = S.K.HudDraw.mesh
	local made = M.made
	for hp = 11, 24 do S.me.hp = hp; S.sent(110) end
	check.eq(M.made - made <= 14, true, "one mesh a value, not 41: " .. M.made - made)
end)

check.run("test_still_is_asked_at_load", function() -- up to 2 ms for one group: not in the first picture that shows it
	local Seq = require("kh2sora.core.hudseq")
	fresh()
	local S = Stub.new({ cv = { kh2sora_debug_hud = 0, kh2sora_feature_drive = 1 }, groups = { { 122, {} }, { 125, {} }, { 132, {} }, { 137, {} } } })
	S.me.hp, S.me.max, S.me.pts = 100, 100, 350
	S.think()
	local built = Seq.looked()
	check.eq(built > 0, true, "at load")
	for _ = 1, 200 do S.paint() end
	S.me.hp = 20; for _ = 1, 200 do S.paint() end
	check.eq(Seq.looked(), built, "nothing left to find out while it draws")
end)

-- the second speed job (2026-12-22, the user in Drive forms): a form that runs down, blows, the burst
local function formHud(o)
	fresh()
	local function strip(ag, l, r, loop) return { ag, { rect = l, col4 = r, f1 = loop, flags = 0x7033, c0 = 0x80a0a0a0, c1 = 0x80808080 } } end
	local g = { { 122, {} }, { 125, {} }, { 126, { f1 = 90 } }, { 127, { f1 = 90 } }, { 137, { rect = { -37, -37, 37, 37 } } },
		{ 132, { rect = { -37, -37, 37, 37 }, f1 = 40, c0 = 0x80000080, c1 = 0x80ffffff } },
		{ 50, { flags = 0x7033, rect = { 0, 0, 20, 10 }, noloop = 1, f1 = 9 } }, { 51, { flags = 0x7033, rect = { 0, 0, 20, 10 } } },
		-- KH2's own fill (DATA ag 49): 49 units wide, its colour runs from left to right and pulses, over 1.0
		{ 49, { rect = { -1, -22, 48, 1 }, col4 = { 0x80c8f0f0, 0x80507878, 0x80c8f0f0, 0x80507878 }, f1 = 59, c0 = 0x80a0a0a0, c1 = 0x80808080 } },
		{ 130, { noloop = 1, f1 = 40, rect = { -50, -50, 50, 50 }, c0 = 0x80ffffff, c1 = 0x00808080 } }, { 53, { noloop = 1, f1 = 40, rect = { -9, -9, 9, 9 } } } }
	for i = 0, 9 do g[#g + 1] = { 54 + i, { rect = { 0, 0, 3, 3 } } } end
	if o and o.come then g[#g + 1] = { 136, { flags = 0x6033, tx = 200, tx1 = 0, noloop = 1, f1 = 50, rect = { -37, -37, 37, 37 } } } end
	local S = Stub.new({ cv = { kh2sora_debug_hud = 0, kh2sora_feature_drive = 1, kh2sora_test_hudpoly = o and o.poly or 0 }, groups = g, edit = function(T)
		local d = T.pieces.drive
		d.mask_dx, d.mask_dy, d.mask_w, d.mask_h, d.rad_per_point = 50, 100, 50, 120, 0.004014257 -- DATA / EXE: the bake's
		if o and o.edit then o.edit(T) end
	end })
	S.me.hp, S.me.max, S.me.pts, S.me.form, S.me.left, S.me.total = 100, 100, 350, 0, 0, 0
	S.think()
	function S.warm() for _ = 1, 3000 do S.hooks["Think/kh2sora_hud"]() end end
	function S.calls(n) local b = 0 for _ = 1, n or 1 do S.built = 0 S.paint() b = math.max(b, S.built) end return b end
	return S
end

-- what a pixel shows: every polygon over its centre in drawing order, with its colour and its place in the picture. Equal lists = equal pixels
local Batch = require("kh2sora.core.hudbatch")
local function unseen(p) return p.a < 1 or p.blend == 1 and Batch.faint(p.r, p.g, p.b, p.a, 4) end -- it moves no pixel by a step: a mesh leaves it out
local function pixel(S, x, y)
	local out, light = {}, 0 -- light = how many of the last ones are added light: they give the same in any order (core/hudbatch.lua), so they are sorted
	local function rest()
		if light > 1 then
			local t = {}
			for i = #out - light + 1, #out do t[#t + 1] = out[i] end
			table.sort(t)
			for i, l in ipairs(t) do out[#out - light + i] = l end
		end
		light = 0
	end
	for _, p in ipairs(S.polys) do
		for i = 2, unseen(p) and 0 or #p - 1 do
			local a, b, c = p[1], p[i], p[i + 1]
			local det = (b[1] - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (b[2] - a[2])
			if math.abs(det) > 1e-9 then
				local s = ((x - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (y - a[2])) / det
				local t = ((b[1] - a[1]) * (y - a[2]) - (x - a[1]) * (b[2] - a[2])) / det
				if s >= 0 and t >= 0 and s + t <= 1 then
					if p.blend ~= 1 then rest() end
					out[#out + 1] = ("%s %d %d %d %d %d %.3f %.3f"):format(p.mat, p.blend, p.r, p.g, p.b, math.floor(p.a),
						a[3] + (b[3] - a[3]) * s + (c[3] - a[3]) * t, a[4] + (b[4] - a[4]) * s + (c[4] - a[4]) * t)
					if p.blend == 1 then light = light + 1 end
					break
				end
			end
		end
	end
	rest()
	-- (a plain pass and its added ones are one colour's; the added ones of two bands never meet in one pixel)
	return table.concat(out, "|")
end

check.run("test_form_runs_down_same_picture", function()
	local shots = {}
	for k = 1, 2 do
		local S = formHud({ poly = k - 1 })
		S.calls(5)
		S.me.form, S.me.left, S.me.total = 1, 1800, 1800
		local L = {}
		shots[k] = L
		for i = 1, 1500 do -- from full to empty, with a blow now and then
			S.me.left = math.max(0, 1800 - i * 1.3)
			if i % 210 == 0 then S.me.hp = S.me.hp - 9 end
			S.paint()
			if i % 11 == 0 then
				local x0, y0, x1, y1 = S.box(function(p) return p.mat:find("gauge", 1, true) ~= nil and not unseen(p) end)
				local t = {}
				for a = 0, 40 do for b = 0, 12 do -- (off the edges two polygons share)
					t[#t + 1] = pixel(S, math.floor(x0 + (x1 - x0) * a / 40) + 0.4987, math.floor(y0 + (y1 - y0) * b / 12) + 0.5013)
				end end
				L[#L + 1] = t
			end
		end
	end
	check.eq(#shots[1] > 100, true)
	for i, t in ipairs(shots[2]) do for k = 1, #t do check.eq(shots[1][i][k], t[k], ("picture %d, pixel %d"):format(i, k)) end end
end)

local function runDown(S, from, to)
	local most, sum, n = 0, 0, 0
	for left = from, to, -1 do
		S.me.left = left
		local b = S.calls(1)
		most, sum, n = math.max(most, b), sum + b, n + 1
	end
	return sum / n, most
end

check.run("test_form_runs_down_sends_only_the_edge", function()
	local S = formHud()
	S.warm()
	S.me.form, S.me.left, S.me.total = 1, 1800, 1800
	local avg = runDown(S, 1700, 1101)
	check.eq(avg < 100, true, ("%.0f corners a picture (they were 152)"):format(avg))
	S.me.hp = 10; S.me.left = 1100; S.calls(400)
	local low = runDown(S, 1099, 501)
	check.eq(low < avg + 10, true, ("low HP pulses beside it: %.0f, %.0f without"):format(low, avg))
end)

check.run("test_burning_digit_is_kept", function() -- KH2's last bar: 301 steps of many quads, in passes; they were sent anew in every picture
	fresh()
	local S = Stub.new({ groups = { { 9, { rect = { 0, 0, 30, 30 }, col4 = { 0x80ffffff, 0x80ffffff, 0x80c0c0c0, 0x80c0c0c0 }, f1 = 300, ty = 0, c0 = 0x80ffffff, c1 = 0x80f0f0f0 } } }, edit = function(d)
		local q = d.seqs.gauge -- nine such parts, not one
		local g = q.sgroups[#q.sgroups]
		local p = q.parts[g[1]]
		for _ = 2, 9 do q.parts[#q.parts + 1] = p end
		g[2] = 9
	end })
	S.think()
	local D, M = S.K.HudDraw, S.K.HudDraw.mesh
	for f = 0, 300 do D.part("gauge", 9, f, 0, 0, 1) end
	S.built = 0
	for f = 0, 300 do D.part("gauge", 9, f, 0, 0, 1) end
	check.eq(S.built, 0, "the second round: nothing sent anew"); check.eq(M.freed, 0)
end)

check.run("test_equal_frames_one_mesh", function() -- a loop that shows its picture twice: one mesh for both
	fresh()
	local S = Stub.new({ made = true, groups = { { 9, { f0 = 0, f1 = 40 } } }, edit = function(d)
		local a = d.seqs.gauge.anims
		a[#a][3] = 5 -- frames 0 to 4: nothing there yet, equal ones
	end })
	S.think()
	local D, M = S.K.HudDraw, S.K.HudDraw.mesh
	local Seq = require("kh2sora.core.hudseq")
	check.eq(Seq.first(S.bake, "gauge", 9, 3), 0); check.eq(Seq.first(S.bake, "gauge", 9, 20), 5); check.eq(Seq.first(S.bake, "gauge", 9, 5), 5)
	local made = M.made
	for f = 5, 40 do D.part("gauge", 9, f, 0, 0, 1) end
	check.eq(M.made - made, 1)
end)

check.run("test_blows_send_only_the_ghost", function()
	local S = formHud()
	S.calls(200)
	local M = S.K.HudDraw.mesh
	if S.real then S.me.hp = 95; S.calls(200) end -- (KH2's own hurt face, a quad a step: each step is kept when it is first seen)
	S.me.hp = 90; S.calls(2)
	local made = M.made
	local b = S.calls(60)
	check.eq(b <= 40, true, "the ghost alone: " .. b); check.eq(M.made, made, "nothing built while it runs")
end)

check.run("test_burst_is_built_before", function() -- its steps are 3 to 5 ms each when they are first drawn
	local S = formHud()
	S.calls(200)
	S.warm()
	local M = S.K.HudDraw.mesh
	S.calls(70); local made = M.made
	S.me.form, S.me.total = 1, 1800
	for i = 1, 60 do S.me.left = 1800 - i; S.calls(1) end -- (a form always runs: a fill at rest is kept)
	check.eq(M.made - made <= 12, true, "only the plate's intro and the digit are new: " .. M.made - made)
	-- a new screen: all over again
	local alive = S.alive
	M.drop(); check.eq(S.alive, 0)
	S.warm()
	check.eq(S.alive > alive / 2, true, "built again: " .. S.alive .. " of " .. alive)
end)

check.run("test_built_ahead_in_small_pieces", function() -- not a step's 3 to 5 ms in one picture
	local now, real = 0, SysTime
	_G.SysTime = function() return now end
	local S = formHud(); S.calls(2)
	_G.SysTime = real
	local M, B, D = S.K.HudDraw.mesh, _G.mesh.Begin, S.K.HudDraw
	local one -- quads in this Think
	_G.mesh.Begin = function(t, k, n) now = now + (n or k) * 4e-6; one = one + 1; return B(t, k, n) end -- 4 us a quad (ours)
	local begin = M.begin
	M.begin = function(...) now = now + 0.0008 return begin(...) end -- its polygons: 0.8 ms
	local worst, sum, thinks, last = 0, 0, 0, M.made
	for i = 1, 3000 do
		one = 0
		local t = now
		S.hooks["Think/kh2sora_hud"]()
		worst, sum = math.max(worst, now - t), sum + now - t
		if now > t then thinks = i end
	end
	check.eq(M.made > last + 100, true, "built")
	check.eq(worst < 0.0013, true, ("at most a step's polygons and one mesh: %.2f ms"):format(worst * 1000))
	check.eq(sum / thinks < 0.00031, true, ("%.2f ms a picture on average"):format(sum / thinks * 1000))
	M.begin, _G.mesh.Begin = begin, B
	-- drawn while it is half built, thrown away while it is: nothing left over, nothing freed twice (the stub asserts)
	M.drop(); check.eq(S.alive, 0)
	local o = S.bake.seqs.gauge
	local function put() M.begin(); M.add({ n = "x" }, 0, quad(0), 1, 2, 3, 255, 1); M.add({ n = "y" }, 0, quad(0), 1, 2, 3, 255, 1) end
	put(); M.aside(o, 7, 1); check.eq(M.piece(), false); check.eq(S.alive, 1)
	put(); M.store(o, 7, 1); check.eq(S.alive, 3)
	check.eq(M.piece(), true); check.eq(S.alive, 2, "the half one let go")
	put(); M.aside(o, 7, 2); M.piece(); check.eq(S.alive, 3); M.drop(); check.eq(S.alive, 0); check.eq(M.piece(), true)
	put(); M.aside(o, 7, 3); M.piece(); check.eq(M.piece(), true); check.eq(M.find(o, 7, 3).n, 2)
	S.nomem = true
	put(); M.aside(o, 7, 4); check.eq(M.piece(), true); check.eq(S.alive, 0); check.eq(M.ready(), false)
	check.eq(S.calls(1) >= 0, true, "polygons from now on"); check.eq(D ~= nil, true)
end)

check.run("test_scissor_never_stays", function() -- an error while the strip is cut: the next picture is whole
	local S = formHud()
	S.me.form, S.me.left, S.me.total = 1, 1500, 1800; S.calls(200)
	local M = S.K.HudDraw.mesh
	local real = M.paint
	M.paint = function(...) if S.scissor then error("made up") end return real(...) end
	S.me.left = 1490
	pcall(S.paint); M.paint = real
	check.eq(S.scissor ~= nil, true, "it was on")
	S.K.HudDraw.abort(); check.eq(S.scissor, nil); check.eq(S.calls(1) >= 0, true)
end)

-- after KH2's start scene (cl_boss.lua): the gauge by its own group (DATA gaug 136: 200 units out, 51 GFR), the MP bar and the Drive plate by theirs, on it; one press ends all in one picture
-- (EXE). FOOTAGE Data Saix sx_ap 159.36 to 159.58: 13 pictures of 60 a second, 200 to 84 units, then menu, gauge, MP and Drive stand in the same one
local function anewHud(edit)
	local S = formHud({ come = true, edit = edit })
	S.me.nw = { kh2sora_mp = 100, kh2sora_mpmax = 100 }
	S.calls(200)
	-- the HP gauge: with KH2's own rows by its face, for the Drive plate stands farther left
	function S.left() return (S.box(S.real and function(p) return p.mat:find("face", 1, true) ~= nil end or nil)) end
	S.ux = require("kh2sora.core.hudlayout").frame(ScrW(), ScrH()).ux
	S.still, S.all = S.left(), S.box()
	S.menu = 0; S.K.CMenuAnew = function() S.menu = S.menu + 1 end
	S.ags, S.off, S.intro, S.idle = {}, 0, S.bake.pieces.drive.ag_intro, S.bake.pieces.drive.ag_idle
	local part0 = S.K.HudDraw.part
	S.K.HudDraw.part = function(seq, ag, ...) S.ags[ag] = true return part0(seq, ag, ...) end
	function S.step() S.ags = {} S.paint() S.off = (S.left() - S.still) / S.ux return S.off end
	return S
end
check.run("test_hud_anew", function()
	local S = anewHud()
	local M = S.K.HudDraw.mesh
	S.logs = {}; S.cv.kh2sora_debug_hud = 1
	local made = M.made
	S.K.HudAnew(); check.eq(S.menu, 1, "the command menu too"); check.eq(S.K.HudComes(), false, "not in its first picture")
	S.K.HudPress()
	local at = {}
	for g = 0, 51 do at[g] = S.step() if g < (S.real and 50 or 9) then check.eq(S.ags[S.intro] == true and not S.ags[S.idle], true, "the Drive plate's own coming in, GFR " .. g) end end
	check.near(at[0], 200, 0.5); check.eq(at[51], 0, "there"); check.eq(S.K.HudComes(), true, "the menu may still come")
	if S.real then
		check.near(at[5], 149, 1); check.near(at[12], 84, 1, "FOOTAGE"); check.near(at[20], 25, 1); check.near(at[35], -21, 1, "too far, and back"); check.near(at[45], -11, 1)
	end
	check.eq(S.seen("ev=intro"), 1); check.eq(M.made - made < 12, true, "nothing else is built again: " .. M.made - made)
	S.calls(200); check.eq(S.box(), S.all, "as before")
end)
check.run("the HUD that comes in stands with one press, all of it; not by what is held, without control or in the first picture", function()
	local S = anewHud()
	local K = S.K
	local function there(why) S.step() check.eq(S.off, 0, why) check.eq(S.ags[S.idle] == true and not S.ags[S.intro], true, why .. ": Drive") check.eq(K.HudCut(), true, why .. ": the menu") check.eq(K.HudComes(), false) end
	local function comes(why) S.step() check.eq(S.off > 50, true, why .. ": " .. S.off) check.eq(S.ags[S.intro], true, why) check.eq(K.HudCut(), false, why) end
	local free, holds, slot, short = true, false, nil, false
	K.BossNoControl, K.BossIntroHolds, K.ShortcutHeld, K.ReactionSlot = function() return not free end, function() return holds end, function() return short end, { top = function() return slot end }
	K.HudAnew(); K.HudPress(); slot = {}; check.eq(K.HudCut(true), false, "before its first picture"); slot = nil; comes("first"); comes("second"); K.HudPress(); there("a press"); K.HudPress(); there("another")
	K.HudAnew(); comes("again"); free = false; K.HudPress(); comes("no control"); free, holds = true, true; K.HudPress(); comes("the scene"); holds = false; K.HudPress(); there("control is back")
	K.HudAnew(); comes("again"); slot = {}; there("a command is offered"); slot = nil
	K.HudAnew(); comes("again"); short = true; there("the shortcuts"); short = false
	K.HudAnew(); comes("again"); check.eq(K.HudCut(true), true, "a page is open"); there("a page")
end)
check.run("a build without the gauge's coming: it stands at once", function()
	local S = anewHud(function(T) T.seqs.gauge.agroups[136] = nil end)
	S.K.HudAnew(); check.eq(S.step(), 0)
end)
