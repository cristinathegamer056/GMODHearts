-- How a name tag looks: the four looks the user chose from pictures (2026-12-24), drawn with plain shapes (core/nametag.lua). No picture is shipped and
-- nothing is KH2's, so the PC and the PS2 build have the same ones. Who gets a tag, and where: cl_nametag.lua.
--   KH2Sora.TagLooks[key](tag, x, y, s, a)      x, y = the middle of its foot, px; s = px per px of a 1080 screen; a = alpha 0..1
--     tag = { name (cut to length), form (key | nil), roxas, share (0..1 | nil = no bar), tone, kind, text, field (NameTag.colour), size = "full" | "small" }
--   KH2Sora.TagSize(key, tag, s) -> w, h        what it covers; KH2Sora.TagFont(key, size, s, name) -> font name, the most px a name may be wide
-- Small (from afar, and in a boss fight) is a name over a slim bar in all four. Fonts are Garry's Mod's own, but the glass look's: resource/fonts/gmodhearts_cinzel.ttf
-- (our logo's Cinzel, OFL, cut at weight 800 under a name of its own, so that nobody's other Cinzel is taken):
-- a PC without it draws a standard one. No tables are made in a picture.
-- Shapes are what costs (31 names: 1.4 of the glass look's 1.9 ms a picture, live 2026-12-24; kept, all of a look costs 0.44 to 0.55 ms, for tags at rest:
-- while health moves or a tag fades it is nearer to the old cost): each polygon is read corner by corner. So a tag's shapes are
-- kept as meshes about its foot (tag.kept) until something in them changes; the first picture after a change, a tag that fades, and a GMod without meshes
-- have them drawn as polygons, which look the same. Every pen is in two: SHAPES[key], then WORDS[key] on top.
--   KH2Sora.TagRoom(tag) -> 0 | 1                a line for a form's name is under the plate (normal Sora has none); tag.room = how much of it is there now: it slides
--   KH2Sora.TagsDraw(key, list, n, s)           all of a picture, n .. 1 (each with x, y = its left upper corner, w, h, a): none covers another (NameTag.apart),
--     so all shapes come first, then all dark rims, then all letters: far fewer changes of font and colour
--   KH2Sora.TagDrop([tag])                      lets go of that tag's meshes (his player is gone), or of all (the screen was made anew)
local NameTag = include("kh2sora/core/nametag.lua")
local Forms = include("kh2sora/core/forms.lua")
local Rt = include("kh2sora/cl_rtback.lua")
assert(NameTag and Forms and Rt, "kh2sora: a core file of cl_nametaglooks.lua did not load")
local surface, floor, max, min = surface, math.floor, math.max, math.min

local TONE = { green = { 92, 220, 60 }, yellow = { 255, 205, 50 }, red = { 255, 70, 60 } }
local LIT = { green = { 152, 255, 120 }, yellow = { 255, 255, 110 }, red = { 255, 130, 120 } }
local FORM = { valor = { 255, 96, 80 }, wisdom = { 96, 170, 255 }, limit = { 255, 170, 60 }, master = { 255, 220, 80 }, final = { 225, 235, 255 }, anti = { 170, 150, 200 } }
local WHITE, INK, ALARM, PALE = { 255, 255, 255 }, { 6, 8, 24 }, { 255, 130, 115 }, { 228, 234, 246 }

-- ---------------------------------------------------------------- the pen
local alpha = 1
local rec, cr, cg, cb, ca = nil, 0, 0, 0, 0 -- while shapes are kept instead of drawn: its runs { mat, n, x, y, u, v, r, g, b, a .. of each corner }; the colour
local white
local function tint(r, g, b, a)
	if rec then cr, cg, cb, ca = floor(r), floor(g), floor(b), floor(a) else surface.SetDrawColor(r, g, b, a) end
end
local function ink(c, a) tint(c[1], c[2], c[3], (a or 255) * alpha) end
local function use(m) -- the picture on the shapes that follow; nil = none
	if not rec then if m then surface.SetMaterial(m) else draw.NoTexture() end return end
	white = white or CreateMaterial("kh2sora_tagflat", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1", ["$translucent"] = "1", ["$ignorez"] = "1", ["$nocull"] = "1" })
	m = m or white
	if not rec[#rec] or rec[#rec].mat ~= m then rec[#rec + 1] = { mat = m, n = 0 } end
end
local function shape(b)
	if not rec then return surface.DrawPoly(b) end
	local r = rec[#rec]
	for i = 3, #b do -- convex: a fan from its first corner
		for k = 1, 3 do
			local q, n = b[k == 1 and 1 or i - 3 + k], r.n * 8
			r[n + 1], r[n + 2], r[n + 3], r[n + 4], r[n + 5], r[n + 6], r[n + 7], r[n + 8] = q.x, q.y, q.u, q.v, cr, cg, cb, ca
			r.n = r.n + 1
		end
	end
end
local buf = {} -- corners to draw with, used again and again: buf[how many]
local function corners(n)
	local b = buf[n]
	if not b then
		b = {}
		for i = 1, n do b[i] = { x = 0, y = 0, u = 0, v = 0 } end
		buf[n] = b
	end
	return b
end
local function slab(x, y, w, h, lean) -- lean: px the top stands to the right of the foot
	local b = corners(4)
	b[1].x, b[1].y, b[2].x, b[2].y = x + lean, y, x + w + lean, y
	b[3].x, b[3].y, b[4].x, b[4].y = x + w, y + h, x, y + h
	shape(b)
end
local function sign(form, x, y, r)
	for _, p in ipairs(NameTag.SIGNS[form or "none"] or NameTag.SIGNS.none) do
		local n = #p / 2
		local b = corners(n)
		for i = 1, n do b[i].x, b[i].y = x + p[i * 2 - 1] * r, y + p[i * 2] * r end
		shape(b)
	end
end
local ROUND, RX, RY = 32, {}, {} -- from the top, clockwise
for i = 0, ROUND do local t = math.rad(-90 + i * 360 / ROUND); RX[i], RY[i] = math.cos(t), math.sin(t) end
local function disc(x, y, r)
	local b = corners(ROUND)
	for i = 1, ROUND do b[i].x, b[i].y = x + RX[i - 1] * r, y + RY[i - 1] * r end
	shape(b)
end
local function slice(x, y, r, from, to) -- shares of the round, at most half of it
	local i0, i1 = floor(from * ROUND) + 1, math.ceil(to * ROUND) - 1
	local n = max(0, i1 - i0 + 1) + 3
	local b = corners(n)
	b[1].x, b[1].y = x, y
	for k = 2, n do
		local px, py
		if k > 2 and k < n then px, py = RX[i0 + k - 3], RY[i0 + k - 3]
		else local t = math.rad(-90 + (k == 2 and from or to) * 360); px, py = math.cos(t), math.sin(t) end
		b[k].x, b[k].y = x + px * r, y + py * r
	end
	shape(b)
end

local fonts = {}
local FACE = { letters = { "Roboto", 700 }, sub = { "Roboto", 500 }, plate = { "Roboto Cn", 700 }, ring = { "Coolvetica", 500 }, glass = { "GMODHearts Cinzel", 500 } }
local function font(face, px)
	px = max(9, floor(px + .5))
	local f = fonts[face]
	if not f then f = {}; fonts[face] = f end
	if not f[px] then
		f[px] = "kh2sora_tag_" .. face .. px
		surface.CreateFont(f[px], { font = FACE[face][1], size = px, weight = FACE[face][2], antialias = true, extended = true })
	end
	return f[px]
end
local function sized(tag, i, t, fnt) -- the tag's i-th writing: measured again only when it, or its font, is another
	local l = tag[i]
	if not l then l = {}; tag[i] = l end
	if l.t ~= t or l.fnt ~= fnt then
		surface.SetFont(fnt)
		l.t, l.fnt = t, fnt
		l.w, l.h = surface.GetTextSize(t)
	end
	return l.w, l.h
end
local lines, wait = {}, 0 -- what is to be written: kept tables, used again
local function write(tag, i, t, x, y, fnt, c, edge) -- x = its middle (or edge < 0: its left end), y = its middle; a dark rim of |edge| px. Drawn by flush()
	local w, h = sized(tag, i, t, fnt)
	x, y = floor(edge < 0 and x or x - w / 2), floor(y - h / 2)
	edge = math.abs(edge)
	wait = wait + 1
	local l = lines[wait]
	if not l then l = {}; lines[wait] = l end
	l.t, l.x, l.y, l.fnt, l.c, l.a, l.edge = t, x, y, fnt, c, alpha, edge > 0 and max(1, floor(edge + .5)) or 0
end
local function flush()
	local fnt, a, c
	for i = 1, wait do
		local l = lines[i]
		local d = l.edge
		if d > 0 then
			if l.fnt ~= fnt then fnt = l.fnt; surface.SetFont(fnt) end
			if l.a ~= a then a = l.a; surface.SetTextColor(INK[1], INK[2], INK[3], 235 * a) end
			local t, x, y = l.t, l.x, l.y
			surface.SetTextPos(x - d, y - d); surface.DrawText(t)
			surface.SetTextPos(x + d, y - d); surface.DrawText(t)
			surface.SetTextPos(x - d, y + d); surface.DrawText(t)
			surface.SetTextPos(x + d, y + d); surface.DrawText(t)
		end
	end
	a = nil
	for i = 1, wait do
		local l = lines[i]
		if l.fnt ~= fnt then fnt = l.fnt; surface.SetFont(fnt) end
		if l.a ~= a or l.c ~= c then a, c = l.a, l.c; surface.SetTextColor(c[1], c[2], c[3], 255 * a) end
		surface.SetTextPos(l.x, l.y); surface.DrawText(l.t)
	end
	wait = 0
end
local function bar(tag, x, y, w, h, lean, rim)
	if not tag.share then return end
	ink(INK, 235); slab(x - rim, y - rim, w + 2 * rim, h + 2 * rim, lean)
	tint(44, 16, 30, 255 * alpha); slab(x, y, w, h, lean)
	local on = w * tag.share
	if on < 1 then return end
	ink(TONE[tag.tone]); slab(x, y, on, h, lean)
	ink(LIT[tag.tone]); slab(x + lean * .62, y, on, h * .38, lean * .38)
end
local function subline(tag) -- the form; the plain letters say Roxas too, whose sign is Sora's
	local d = tag.form and Forms.DEFS[Forms.id_of(tag.form)]
	return d and d.label or nil
end

-- ---------------------------------------------------------------- sizes at 1080
local PX = { -- the name's letters full / small, the most a name may be wide full / small
	letters = { 30, 21, 300, 190 }, plate = { 29, 20, 250, 180 }, ring = { 29, 20, 280, 180 }, glass = { 31, 19, 300, 190 } }
-- GMod's Coolvetica has 359 EMPTY letters (all of Cyrillic and Greek, Polish, Turkish .., most signs), which are drawn as nothing: such a name is
-- written in the plain look's letters. Fine in it: ASCII and U+00C0 .. U+00FF but for six
local function lacks(name) return name ~= nil and (name:find("[\194\196-\255]") or name:find("\195[\144\151\158\176\183\190]")) ~= nil end
function KH2Sora.TagFont(key, size, s, name)
	local p, i = PX[key], size == "full" and 1 or 2
	return font(key == "ring" and lacks(name) and "letters" or key, p[i] * s), p[i + 2] * s
end
local function nameWide(key, tag, s) return (sized(tag, 1, tag.name, (KH2Sora.TagFont(key, tag.size, s, tag.name)))) end
local SMALL_W, SMALL_H = 92, 36
local ROOM = 22 -- px of the plate's line for a form's name
function KH2Sora.TagRoom(tag) return subline(tag) and 1 or 0 end
function KH2Sora.TagSize(key, tag, s)
	local w = nameWide(key, tag, s)
	if tag.size ~= "full" then return max(w, (SMALL_W + 14) * s), SMALL_H * s end
	if key == "plate" then return max(w, 112 * s) + 90 * s, (56 + ROOM * (tag.room or KH2Sora.TagRoom(tag))) * s end
	if key == "ring" then return max(w, 62 * s), 96 * s end
	if key == "glass" then return max(w + 112 * s, 220 * s) + 8 * s, (tag.form and 82 or 64) * s end
	return max(w, 116 * s), ((subline(tag) or tag.roxas) and 74 or 50) * s
end

-- shapes: SHAPES[key](tag, x, y, s); writing: WORDS[key]. Afar all four are one but for their bar and mark
local SHAPES, WORDS = {}, {}
local function smallBar(tag, x, y, s, lean)
	local w = SMALL_W * s
	bar(tag, x - w / 2, y - 11 * s, w, 8 * s, lean, 2 * s)
end
local function smallName(key, tag, x, y, s, name)
	write(tag, 1, tag.name, x, y - 25 * s, (KH2Sora.TagFont(key, "small", s, tag.name)), tag.tone == "red" and ALARM or name, 1.6 * s)
end

function SHAPES.letters(tag, x, y, s)
	use()
	if tag.size ~= "full" then return smallBar(tag, x, y, s, 0) end
	bar(tag, x - 56 * s, y - 9 * s, 112 * s, 7 * s, 0, 2 * s)
end
function WORDS.letters(tag, x, y, s)
	if tag.size ~= "full" then return smallName("letters", tag, x, y, s, tag.text) end
	y = y - 17 * s
	local sub = subline(tag) or tag.roxas and "Roxas"
	if sub then write(tag, 2, sub, x, y - 9 * s, font("sub", 19 * s), PALE, 1.4 * s); y = y - 24 * s end
	write(tag, 1, tag.name, x, y - 13 * s, (KH2Sora.TagFont("letters", "full", s)), tag.text, 2 * s)
end

local function plateAt(tag, x, y, s) -- its width, its left end, its foot
	local W = max(nameWide("plate", tag, s), 112 * s) + 66 * s
	return W, x - W / 2 - 8 * s, y - 3 * s
end
function SHAPES.plate(tag, x, y, s)
	use()
	if tag.size ~= "full" then
		ink(tag.field); slab(x - (SMALL_W / 2 + 11) * s, y - 13 * s, 7 * s, 12 * s, 4 * s)
		return smallBar(tag, x, y, s, 3 * s)
	end
	local H, W, left = 50 * s
	W, left, y = plateAt(tag, x, y, s)
	tint(4, 6, 26, 235 * alpha); slab(left - 4 * s, y - H - 3 * s, W + 7 * s, H + 6 * s, 18 * s)
	tint(14, 24, 84, 255 * alpha); slab(left, y - H, W, H, 16 * s)
	tint(30, 48, 132, 255 * alpha); slab(left + 8 * s, y - H, W, H / 2, 8 * s)
	ink(tag.field); slab(left, y - H, 38 * s, H, 16 * s)
	if tag.form == "anti" then ink(INK) else ink(WHITE) end
	sign(tag.form, left + 27 * s, y - H / 2, 15 * s)
	bar(tag, left + 48 * s, y - 15 * s, W - 60 * s, 9.5 * s, 3.3 * s, 2.5 * s)
	local sub = subline(tag)
	if sub then
		tint(4, 6, 26, 215 * alpha)
		slab(left + 42 * s, y + 4 * s, sized(tag, 2, string.upper(sub), font("plate", 17 * s)) + 18 * s, 18 * s, 6 * s)
	end
end
function WORDS.plate(tag, x, y, s)
	if tag.size ~= "full" then return smallName("plate", tag, x, y, s, WHITE) end
	local _, left, foot = plateAt(tag, x, y, s)
	write(tag, 1, tag.name, left + 56 * s, foot - 33 * s, (KH2Sora.TagFont("plate", "full", s)), WHITE, -1.2 * s)
	local sub = subline(tag)
	if sub then
		sub = string.upper(sub)
		local fnt = font("plate", 17 * s)
		write(tag, 2, sub, left + 54 * s + sized(tag, 2, sub, fnt) / 2, foot + 13 * s, fnt, FORM[tag.form] or PALE, 0)
	end
end

function SHAPES.ring(tag, x, y, s)
	use()
	if tag.size ~= "full" then
		ink(INK); disc(x - (SMALL_W / 2 + 7) * s, y - 7 * s, 7 * s)
		ink(tag.field); disc(x - (SMALL_W / 2 + 7) * s, y - 7 * s, 5 * s)
		return smallBar(tag, x, y, s, 0)
	end
	local R, cy = 29 * s, y - 63 * s
	ink(INK, 245); disc(x, cy, R + 2 * s)
	tint(66, 24, 34, 255 * alpha); disc(x, cy, R)
	if tag.share and tag.share > 0 then
		ink(TONE[tag.tone])
		if tag.share >= 1 then disc(x, cy, R) else
			slice(x, cy, R, 0, min(tag.share, .5))
			if tag.share > .5 then slice(x, cy, R, .5, tag.share) end
		end
	end
	ink(INK); disc(x, cy, R * .77)
	ink(tag.field); disc(x, cy, R * .73)
	if tag.form == "anti" then ink(INK) else ink(WHITE) end
	sign(tag.form, x, cy, R * .52)
end
function WORDS.ring(tag, x, y, s)
	if tag.size ~= "full" then return smallName("ring", tag, x, y, s, WHITE) end
	write(tag, 1, tag.name, x, y - 15 * s, (KH2Sora.TagFont("ring", "full", s, tag.name)), WHITE, 2 * s)
end

-- the glass: painted grey, coloured when it is drawn; painted again a few times a second while it is seen (it may be lost: cl_rtback.lua)
KH2Sora.TagLooks = {}

local GW, GH, glass = 512, 128, nil
local panes -- the pieces of the glass, worked out once
local wanted, seen, mine = false, false, {} -- seen = it was drawn since the last picture
local function pane() -- nil in the first picture it is asked for: painted before the next one, never in the middle of a drawing (the settings' list clips
	if glass == nil then wanted = true end -- all that is drawn meanwhile, a painting too: a black glass, live 2026-12-24)
	return glass
end
hook.Add("PreRender", "kh2sora_nametag", function()
	local due = wanted and glass == nil or seen and glass and Rt.due(mine)
	wanted, seen = false, false
	if not due then return end
	panes = panes or NameTag.panes(GW, GH)
	local rt = GetRenderTargetEx("kh2sora_tagglass", GW, GH, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 4 + 8 + 256, 0, IMAGE_FORMAT_BGRA8888)
	render.PushRenderTarget(rt, 0, 0, GW, GH)
	render.Clear(22, 17, 40, 255, true, true)
	cam.Start2D()
	local ok, err = pcall(function()
		draw.NoTexture()
		for _, p in ipairs(panes) do
			local n, v = (#p - 1) / 2, min(255, 178 * p[1])
			local b = corners(n)
			for i = 1, n do b[i].x, b[i].y = p[i * 2], p[i * 2 + 1] end
			surface.SetDrawColor(v, v, v, 255); surface.DrawPoly(b)
		end
	end)
	cam.End2D()
	render.PopRenderTarget()
	Rt.done(mine)
	if glass then return end
	glass = ok and CreateMaterial("kh2sora_tagglass", "UnlitGeneric", { ["$basetexture"] = rt:GetName(), ["$vertexcolor"] = "1", ["$vertexalpha"] = "1", ["$translucent"] = "1" }) or false
	if not ok then KH2Sora.Log("NAMETAG glass: %s", tostring(err)) end
end)

local LENS_N = 20
local LENS = NameTag.lens(LENS_N)
local function lens(x, y, w, h) -- all of it
	local n = LENS_N * 2
	local b = corners(n)
	for i = 1, n do b[i].x, b[i].y = x + LENS[i * 2 - 1] * w, y + LENS[i * 2] * h end
	shape(b)
end
local function lensPart(x, y, w, h, from, to) -- between two shares of its length, with the glass on it
	local i0, i1 = floor(from * LENS_N) + 1, math.ceil(to * LENS_N) - 1
	local inner = max(0, i1 - i0 + 1)
	local n = 2 * (inner + 2)
	if to - from < .004 then return end
	local b = corners(n)
	for k = 0, inner + 1 do
		local f = k == 0 and from or k == inner + 1 and to or (i0 + k - 1) / LENS_N
		local at = f * LENS_N
		local i = min(LENS_N - 1, floor(at))
		local up = LENS[i * 2 + 2] + (LENS[i * 2 + 4] - LENS[i * 2 + 2]) * (at - i) -- (the upper edge; the lower one mirrors it)
		local p, q = b[k + 1], b[n - k]
		p.x, p.y, p.u, p.v = x + (f - .5) * w, y + up * h, f, .5 + up
		q.x, q.y, q.u, q.v = p.x, y - up * h, f, .5 - up
	end
	shape(b)
end
local GLASS = { fight = { 74, 172, 255 }, duel = { 255, 83, 83 }, other = { 229, 126, 255 } } -- times the panes' grey
function SHAPES.glass(tag, x, y, s)
	use()
	if tag.size ~= "full" then
		if tag.share then tint(240, 200, 105, 255 * alpha); slab(x - (SMALL_W / 2 + 4) * s, y - 15 * s, (SMALL_W + 8) * s, 15 * s, 0) end
		return smallBar(tag, x, y, s, 0)
	end
	local W, H, cy = max(nameWide("glass", tag, s) + 112 * s, 220 * s), 56 * s, y - 32 * s
	tint(20, 12, 30, 255 * alpha); lens(x, cy, W + 8 * s, H + 8 * s)
	tint(150, 98, 26, 255 * alpha); lens(x, cy, W + 4 * s, H + 4 * s)
	tint(250, 212, 120, 255 * alpha); lens(x, cy, W + 1 * s, H + 1 * s)
	tint(20, 12, 30, 255 * alpha); lens(x, cy, W - 2.4 * s, H - 2.4 * s)
	use(pane() or nil)
	local w, h, cut = W - 3 * s, H - 3 * s, tag.share and (tag.share >= 1 and 1 or tag.share <= 0 and 0 or .06 + .88 * tag.share) or 1
	local c = GLASS[tag.kind] or GLASS.other
	tint(c[1], c[2], c[3], 255 * alpha); lensPart(x, cy, w, h, 0, cut)
	tint(62, 58, 84, 255 * alpha); lensPart(x, cy, w, h, cut, 1)
	use()
	if tag.form then
		local gy, r = cy - H / 2 - 3 * s, 20 * s
		for i = 1, 3 do
			local b = corners(4)
			b[1].x, b[1].y, b[2].x, b[2].y, b[3].x, b[3].y, b[4].x, b[4].y = x, gy - r, x + r, gy, x, gy + r, x - r, gy
			local f = FORM[tag.form] or PALE
			if i == 1 then tint(20, 12, 30, 255 * alpha) elseif i == 2 then tint(240, 200, 105, 255 * alpha)
			else tint(f[1] * .55, f[2] * .55, f[3] * .55, 255 * alpha) end
			shape(b)
			r = r - (i == 1 and 2 or 3) * s
		end
		if tag.form == "anti" then ink(INK) else ink(WHITE) end
		sign(tag.form, x, gy, 8.5 * s)
	end
end
function WORDS.glass(tag, x, y, s)
	if tag.size ~= "full" then return smallName("glass", tag, x, y, s, WHITE) end
	write(tag, 1, tag.name, x, y - 32 * s, (KH2Sora.TagFont("glass", "full", s)), WHITE, 2.4 * s)
end

-- ---------------------------------------------------------------- the kept shapes
local BUILDS = 3 -- a picture at most (ours): 31 names that come at once are not built in one
local owners, none, frame, left = {}, false, -1, 0
local VP, mtx
local function free(k)
	for i = 1, #k do k[i].obj:Destroy(); k[i] = nil end
	k.ready = false
end
function KH2Sora.TagDrop(tag)
	if tag then if owners[tag] then free(tag.kept); owners[tag] = nil end return end
	for t in pairs(owners) do free(t.kept); owners[t] = nil end
end
local function drop() KH2Sora.TagDrop(); glass = nil end
hook.Add("OnScreenSizeChanged", "kh2sora_nametag", drop)
-- A tag that was not drawn for a while gives its meshes back: he left, or he is another object since a full update (nobody says so)
local IDLE, sweep = 10, 0 -- s (GUESS, ours)
hook.Add("Think", "kh2sora_nametag", function()
	local t = RealTime()
	if t < sweep then return end
	sweep = t + 1
	for tag in pairs(owners) do if t - tag.kept.used > IDLE then KH2Sora.TagDrop(tag) end end
end)
hook.Add("ShutDown", "kh2sora_nametag", drop)

local function build(key, tag, s, k)
	rec = {}
	local ok, err = pcall(SHAPES[key], tag, 0, 0, s)
	local runs = rec
	rec = nil
	if not ok then none = true; KH2Sora.Log("NAMETAG meshes: %s", tostring(err)) return end
	VP = VP or Vector(0, 0, 0)
	for _, r in ipairs(runs) do
		if r.n > 0 then
			local obj = Mesh(r.mat)
			if not obj then none = true; free(k); KH2Sora.Log("NAMETAG meshes: Mesh() gave nothing, shape by shape from now on") return end
			mesh.Begin(obj, MATERIAL_TRIANGLES, r.n / 3)
			for i = 1, r.n * 8, 8 do
				VP:SetUnpacked(r[i], r[i + 1], 0)
				mesh.Position(VP); mesh.TexCoord(0, r[i + 2], r[i + 3]); mesh.Color(r[i + 4], r[i + 5], r[i + 6], r[i + 7]); mesh.AdvanceVertex()
			end
			mesh.End()
			k[#k + 1] = { mat = r.mat, obj = obj }
		end
	end
	k.ready, owners[tag] = true, true
end
local cvPoly = GetConVar("kh2sora_test_hudpoly") -- TEST ONLY 1 = shape by shape, as in the HUD
local function kept(key, tag, s) -- his meshes, if nothing in them has changed since the last picture
	if none or Mesh == nil or mesh == nil or cvPoly and cvPoly:GetBool() then return nil end
	local k = tag.kept
	if not k then k = {}; tag.kept = k end
	if k.key ~= key or k.s ~= s or k.size ~= tag.size or k.name ~= tag.name or k.form ~= tag.form or k.share ~= tag.share or k.tone ~= tag.tone or k.kind ~= tag.kind then
		k.key, k.s, k.size, k.name, k.form, k.share, k.tone, k.kind = key, s, tag.size, tag.name, tag.form, tag.share, tag.tone, tag.kind
		if k.ready then free(k) end
		return nil
	end
	if not k.ready then
		if key == "glass" and tag.size == "full" and pane() == nil then return nil end
		if FrameNumber() ~= frame then frame, left = FrameNumber(), BUILDS end
		if left <= 0 then return nil end
		left = left - 1
		build(key, tag, s, k)
	end
	if k.ready then k.used = RealTime() return k end
end

local bound -- the material the last mesh was drawn with
local function foot(key, tag, y, s) -- (outside the kept shapes: they need not be made anew while it slides)
	return key == "plate" and tag.size == "full" and y - ROOM * (tag.room or KH2Sora.TagRoom(tag)) * s or y
end
local function under(key, tag, x, y, s, a)
	y = foot(key, tag, y, s)
	if key == "glass" and tag.size == "full" then seen = true end
	alpha = 1
	local k = a >= 1 and kept(key, tag, s)
	if k then
		mtx = mtx or Matrix()
		mtx:SetField(1, 4, x); mtx:SetField(2, 4, y)
		cam.PushModelMatrix(mtx, true)
		for i = 1, #k do
			local m = k[i]
			if m.mat ~= bound then bound = m.mat; render.SetMaterial(bound) end
			m.obj:Draw()
		end
		cam.PopModelMatrix()
	else
		alpha, bound = a, nil
		SHAPES[key](tag, x, y, s)
	end
end
function KH2Sora.TagsDraw(key, list, n, s)
	bound, wait = nil, 0
	for i = n, 1, -1 do local t = list[i]; under(key, t, t.x + t.w / 2, t.y + t.h, s, t.a) end
	local words = WORDS[key]
	for i = n, 1, -1 do local t = list[i]; alpha = t.a; words(t, t.x + t.w / 2, foot(key, t, t.y + t.h, s), s) end
	flush()
end
for _, l in ipairs(NameTag.LOOKS) do
	local key = l[1]
	KH2Sora.TagLooks[key] = function(tag, x, y, s, a)
		bound, wait = nil, 0
		under(key, tag, x, y, s, a)
		alpha = a
		WORDS[key](tag, x, foot(key, tag, y, s), s)
		flush()
	end
end
