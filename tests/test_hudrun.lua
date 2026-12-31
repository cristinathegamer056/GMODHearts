-- What scrolls in KH2's command menus (smoke, flames, running signs): it runs on with the animation's own clock (D-BOSS-521). EXE to EXE:
-- scroll x clock x the sheet's width (height), cut to 1/16 px, repeated within the sprite's own rectangle; the clock counts from the animation's start and does not
-- go back when the animation loops (EXE). Made-up rows (tests/lib/hud_stub.lua).
local check = require("lib.check")
local Stub = require("lib.hud_stub")
local HudSeq = require("kh2sora.core.hudseq")

local U = 0.001
-- group 8: a still piece, the smoke (sprite u 8..15, v 0..7; runs up; its colour runs from top to bottom), a still piece over it. Group 9: nothing scrolls. 10: across, one colour, 200 frames
local function edit(T)
	local q = T.seqs.gauge
	local function add(ag, o) Stub.add_ag(T, ag, o) return q.sprites[#q.sprites], #q.anims end
	add(8, { rect = { -4, 0, 20, 4 }, f1 = 9 })
	local s, second = add(80, { rect = { 0, 0, 16, 32 }, f1 = 9, col4 = { 0x00808080, 0x00808080, 0x80808080, 0x80808080 } })
	s[1], s[2], s[3], s[4], s[5], s[6] = 8, 0, 15, 7, 0, 100 * U
	add(81, { rect = { 2, 2, 6, 6 }, f1 = 9 })
	q.agroups[8] = { second - 1, 3, 0, 0, 2, 0, 0, 0, 0, 0, 0 } -- frames 0 to 9, comes round to 2
	add(9, { rect = { 0, 0, 16, 32 }, f1 = 9 })
	s = add(10, { rect = { 0, 0, 14, 8 }, f1 = 199 })
	s[1], s[2], s[3], s[4], s[5], s[6] = 0, 8, 7, 15, -50 * U, 0
end
local function rig(o)
	o = o or {}
	o.made, o.edit = true, edit
	local S = Stub.new(o)
	S.think()
	S.D = S.K.HudDraw
	function S.shape(fn)
		S.polys, S.draws, S.built = {}, 0, 0
		fn(S.D)
		local t = {}
		for i, p in ipairs(S.polys) do
			local s = ("%s %d %d %d %d %d"):format(p.mat, p.blend, p.r, p.g, p.b, math.floor(p.a))
			for k = 1, #p do s = s .. (" %.4f %.4f %.5f %.5f"):format(p[k][1], p[k][2], p[k][3], p[k][4]) end
			t[i] = s
		end
		table.sort(t)
		return table.concat(t, "\n"), #t
	end
	return S
end
local function sheet(S) return S.bake.sheets[S.bake.seqs.gauge.sheet] end

check.run("how far: scroll x clock x the sheet's size in 1/16 px, within the sprite's own rectangle", function()
	local S = rig()
	local d, sh = S.bake, sheet(S)
	local W, H = sh.ps2w or sh.tw / sh.scale, sh.ps2h or sh.th / sh.scale
	local function smoke(ag) for _, q in ipairs((HudSeq.quads(d, "gauge", ag, 0))) do local s = d.seqs.gauge.sprites[q.sprite]; if s[5] ~= 0 or s[6] ~= 0 then return s end end end
	local du, dv, pu, pv = HudSeq.shift(sh, smoke(8), 3)
	check.eq(du, 0) check.eq(pu, 8) check.eq(pv, 8) check.near(dv, math.floor(0.1 * 3 * H * 16) / 16 % 8, 1e-9)
	du = HudSeq.shift(sh, smoke(10), 7) check.near(du, -math.floor(0.05 * 7 * W * 16) / 16 % 8, 1e-9, "the other way: cut towards 0, comes round")
	check.eq((HudSeq.shift(sh, smoke(10), 0)), 0)
	local half = { 8.5, 0.5, 14.5, 6.5, 0, U } -- the disc's picture: half a texel inside
	du, dv, pu, pv = HudSeq.shift(sh, half, 0) check.eq(pu, 8) check.eq(pv, 8)
	check.eq(HudSeq.runs(d, "gauge", 8), true) check.eq(HudSeq.runs(d, "gauge", 10), true) check.eq(HudSeq.runs(d, "gauge", 9), false)
end)

-- the smoke's pieces of a picture: { x0, y0, x1, y1, v at the top, v at the bottom } in sheet px
local function pieces(S, ag)
	local sh, out = sheet(S), {}
	for _, p in ipairs(S.polys) do
		local x0, y0, x1, y1, u0, v0, u1, v1 = 1e9, 1e9, -1e9, -1e9, 1e9, 1e9, -1e9, -1e9
		for i = 1, #p do
			x0, y0, x1, y1 = math.min(x0, p[i][1]), math.min(y0, p[i][2]), math.max(x1, p[i][1]), math.max(y1, p[i][2])
			local u, v = p[i][3] * sh.tw / sh.scale, p[i][4] * sh.th / sh.scale
			u0, v0, u1, v1 = math.min(u0, u), math.min(v0, v), math.max(u1, u), math.max(v1, v)
		end
		if ag == 10 or math.abs(x1 - x0 - 32) < 1e-3 then out[#out + 1] = { x0 = x0, y0 = y0, x1 = x1, y1 = y1, u0 = u0, v0 = v0, u1 = u1, v1 = v1 } end
	end
	return out
end

check.run("at clock 0 the picture of before; then the smoke alone moves, whole, inside its own rectangle, and does not jump where the loop goes round", function()
	for _, o in ipairs({ {}, { nomesh = true } }) do
		local S = rig(o)
		local sh = sheet(S)
		local H = sh.ps2h or sh.th / sh.scale
		check.eq(S.shape(function(D) D.run("gauge", 8, 0, 0, 100, 50, 2, 1) end), S.shape(function(D) D.seq("gauge", 8, 0, 100, 50, 2, 1) end), "clock 0")
		for clock, f in pairs({ [3] = 3, [9] = 9, [10] = 2, [11] = 3, [2500] = 4 }) do
			S.shape(function(D) D.run("gauge", 8, f, clock + 0.4, 100, 50, 2, 1) end)
			local area, want = 0, math.floor(0.1 * clock * H * 16) / 16
			for _, p in ipairs(pieces(S, 8)) do
				area = area + (p.y1 - p.y0)
				check.eq(p.u0 >= 8 - 1e-6 and p.u1 <= 15 + 1e-6 and p.v0 >= -1e-6 and p.v1 <= 8 + 1e-6, true, ("inside: %.2f to %.2f"):format(p.v0, p.v1))
				local mid = ((p.y0 + p.y1) / 2 - 50) / 64 * 7 + want -- where the picture's middle comes from
				if p.v1 - p.v0 > 0.6 then check.near((mid - (p.v0 + p.v1) / 2 + 4) % 8 - 4, 0, 0.26, "clock " .. clock) end
			end
			check.near(area, 64, 1e-3, "no gap, nothing twice")
		end
	end
end)

check.run("across: the same", function()
	local S = rig()
	S.shape(function(D) D.run("gauge", 10, 7, 7, 100, 50, 2, 1) end)
	local p, wide = pieces(S, 10), 0
	check.eq(#p >= 2, true, "cut where it comes round")
	for _, r in ipairs(p) do wide = wide + r.x1 - r.x0 check.eq(r.u0 >= -1e-6 and r.u1 <= 8 + 1e-6, true) end
	check.near(wide, 28, 1e-3)
end)

check.run("meshes and polygon by polygon: one picture; faded, dark and inside another's meshes too", function()
	local want, new = {}, nil
	local scenes = {
		plain = function(D) D.run("gauge", 8, 4, 77, 100, 50, 2, 1) end,
		faded = function(D) D.run("gauge", 8, 4, 77, 100, 50, 2, 0.5) end,
		dark = function(D) D.shade = 0.5 D.run("gauge", 8, 4, 77, 100, 50, 2, 1) D.shade = nil end,
		wide = function(D) D.ux = 3 D.run("gauge", 8, 4, 77, 100, 50, 2, 1) D.ux = nil end,
		batch = function(D) D.batch(true) D.run("gauge", 8, 4, 77, 100, 50, 2, 1) D.batch(false) end,
		still = function(D) D.run("gauge", 9, 4, 77, 100, 50, 2, 1) end,
	}
	local old = rig({ nomesh = true })
	for k, fn in pairs(scenes) do want[k] = old.shape(fn) end
	new = rig()
	for k, fn in pairs(scenes) do for _ = 1, 2 do check.eq(new.shape(fn), want[k], k) end end
end)

check.run("what stands still stays kept: only the smoke is sent, and its anchor is the group's", function()
	local S = rig()
	local function at(f, clock) return function(D) S.an = D.run("gauge", 8, f, clock, 100, 50, 2, 1) end end
	local before = S.D.mesh.made -- (the gauges, built ahead)
	for f = 0, 9 do S.shape(at(f, f)) end
	local made, alive = S.D.mesh.made, S.alive
	for i = 10, 200 do S.shape(at(2 + (i - 10) % 8, i)) end
	check.eq(S.D.mesh.made, made, "no mesh is made any more") check.eq(S.alive, alive)
	check.eq(made - before, 2, "the still pieces look the same in all ten frames: kept once")
	S.shape(at(3, 201)) check.eq(S.built > 0 and S.built <= 4 * 16 * 3, true, "the smoke's corners: " .. S.built)
	S.shape(function(D) S.want = D.seq("gauge", 8, 3, 100, 50, 2, 1) end) check.eq(S.an and S.an.x, S.want and S.want.x)
end)

check.run("no tables a picture once it is warm", function()
	local S = rig()
	local i, paint = 0, S.paint
	S.hooks["HUDPaint/kh2sora_hud"] = function() i = i + 1 S.D.run("gauge", 8, 2 + i % 8, i, 100, 50, 2, 1) S.D.run("gauge", 10, i % 200, i, 100, 50, 2, 1) end
	check.eq(S.cost() < 0.1, true, "KB a picture: " .. S.cost()) check.eq(paint, S.paint)
end)

check.run("no meshes left: drawn all the same", function()
	local S, N = rig(), rig({ nomesh = true })
	local fn = function(D) D.run("gauge", 8, 4, 77, 100, 50, 2, 1) end
	local want = N.shape(fn)
	S = rig() S.nomem = true
	for _ = 1, 2 do check.eq(S.shape(fn), want) end
end)
