-- Name tags over other players (multiplayer): who gets one, which size, how faded, his health, his name cut to length, tags that overlap, and the plain
-- shapes the looks are made of. Ours, not KH2's; the user chose the looks from pictures (2026-12-24). Pure: no GMod globals (glue: cl_nametag.lua,
-- drawing: cl_nametaglooks.lua).
--   NameTag.LOOKS = { { key, label } .. }, NameTag.look(s) -> key       unknown = the default
--   NameTag.kind(e) -> "fight" | "duel" | "other" | nil                 nil = no tag. e = { me, single, alive, down (beaten in a boss fight), dormant,
--     spectating, unseen (not drawn, or cloaked), hidden (KH2Sora.ArenaHides), scene (a boss's end scene on my screen),
--     i_fight (I am in a boss fight), together (he is in it too), duel (my rival) }
--   NameTag.show(kind, metres, was) -> "full" | "small" | nil, alpha 0..1      was = his size in the last picture
--   NameTag.health(hp, max, down) -> share 0..1, "green" | "yellow" | "red"; nil = no bar
--   NameTag.colour(kind) -> { r, g, b } for letters, { r, g, b } for the sign's field
--   NameTag.top(form key, roxas) -> units                               how high he stands
--   NameTag.name(text, measure, width) -> text                          measure(text) -> px
--   NameTag.apart(list, n)       list[1..n] = { x, y (top left), w, h, far, id }: of two that overlap the further one moves up. Makes no tables
--   NameTag.pieces(points) -> { { x, y, x, y .. } .. }                  any simple shape as convex pieces, clockwise on the screen (surface.DrawPoly)
--   NameTag.SIGNS[form | "none"] -> pieces, within -1.1 .. 1.1
--   NameTag.lens(n) -> { x, y .. }                                      the glass look's frame, -0.5 .. 0.5, clockwise from its left end, 2n points
--   NameTag.panes(w, h) -> { { bright, x, y .. } .. }                   its glass: convex panes, always the same ones
local NameTag = {}
NameTag.LOOKS = { { "letters", "Plain letters" }, { "plate", "Slanted plate" }, { "ring", "Ring" }, { "glass", "Stained glass" } }
NameTag.DEFAULT = "plate" -- user 2026-12-24
NameTag.FULL, NameTag.EDGE, NameTag.FADE, NameTag.GONE = 15, 1, 35, 50 -- metres: small from, so much later when he was full, fading from, nothing past (GUESS, ours)
NameTag.GAP = 3 -- px between two tags (GUESS, ours)

local known = {}
for _, l in ipairs(NameTag.LOOKS) do known[l[1]] = true end
function NameTag.look(s)
	s = string.lower(tostring(s or ""))
	return known[s] and s or NameTag.DEFAULT
end

function NameTag.kind(e)
	if e.me or e.single or e.dormant or e.unseen or e.hidden or e.scene then return nil end
	if e.i_fight then return e.together and (e.alive or e.down) and "fight" or nil end -- (a beaten one keeps his: an empty bar)
	if not e.alive or e.spectating then return nil end
	return e.duel and "duel" or "other"
end

function NameTag.show(kind, m, was)
	if not kind then return nil, 0 end
	if kind == "fight" then return "small", 1 end
	if m <= NameTag.FULL + (was == "full" and NameTag.EDGE or 0) then return "full", 1 end
	if m >= NameTag.GONE then return nil, 0 end
	return "small", m <= NameTag.FADE and 1 or (NameTag.GONE - m) / (NameTag.GONE - NameTag.FADE)
end

function NameTag.health(hp, max, down)
	if down then return 0, "red" end
	if not max or max <= 0 then return nil end
	local s = math.max(0, math.min(1, (hp or 0) / max))
	return s, s < 0.25 and "red" or s < 0.5 and "yellow" or "green"
end

local TEXT = { fight = { 120, 200, 255 }, duel = { 255, 120, 105 }, other = { 255, 246, 220 } }
local FIELD = { fight = { 28, 96, 200 }, duel = { 180, 36, 40 }, other = { 120, 84, 170 } }
function NameTag.colour(kind) return TEXT[kind] or TEXT.other, FIELD[kind] or FIELD.other end

function NameTag.name(s, measure, width)
	-- control characters, line breaks, and the marks that turn the writing's direction round
	s = tostring(s or ""):gsub("%c", ""):gsub("\226\128[\168-\174]", ""):gsub("\226\129[\166-\169]", "")
	s = s:gsub("^%s+", ""):gsub("%s+$", "")
	-- U+200B .. 200F, U+2060, U+FEFF, the no-break space and the Hangul filler: nothing to see (between letters they may have a meaning)
	if s:gsub("\226\128[\139-\143]", ""):gsub("\226\129\160", ""):gsub("\239\187\191", ""):gsub("\194\160", ""):gsub("\227\133\164", ""):gsub(" ", "") == "" then return "?" end
	if measure(s) <= width then return s end
	while s ~= "" do
		local n = #s
		while n > 1 and s:byte(n) >= 128 and s:byte(n) < 192 do n = n - 1 end -- a whole UTF-8 letter
		s = s:sub(1, n - 1):gsub("%s+$", "")
		if measure(s .. "...") <= width then break end
	end
	return s .. "..."
end

-- how high he stands, units: the tips of his hair in his stance (measured on the converted models, 2026-12-24; a costume differs by up to 4, lower).
-- form = Forms.name's key
local TOP = { base = 68, valor = 53, wisdom = 64, limit = 56, master = 65, final = 73, anti = 35 }
local TOP_ROXAS = { base = 63, valor = 52, wisdom = 59, limit = 51, master = 60, final = 68, anti = 31 }
function NameTag.top(form, roxas)
	local t = roxas and TOP_ROXAS or TOP
	return t[form or "base"] or t.base
end

-- on the skateboard: units his hair goes over that in each motion (its highest frame, measured the same way, 2026-12-25); 0 = as he stands
local BOARD = { board_flip = 16, board_jump = 9, board_fall = 3, board_spin = 21, board_walk = 25, board_grab = 26, board_stand = 6 }
function NameTag.board(mode) return BOARD[mode] or 0 end

local function nearer(a, b) return a.far < b.far or a.far == b.far and a.id < b.id end
function NameTag.apart(list, n)
	n = n or #list
	for i = 2, n do -- nearest first
		local r, j = list[i], i - 1
		while j > 0 and nearer(r, list[j]) do list[j + 1] = list[j]; j = j - 1 end
		list[j + 1] = r
	end
	local G = NameTag.GAP
	for i = 2, n do
		local r = list[i]
		for _ = 1, i do -- each round that moves him leaves at least one of the i - 1 nearer ones below him for good
			local moved = false
			for j = 1, i - 1 do
				local q = list[j]
				if r.x < q.x + q.w + G and q.x < r.x + r.w + G and r.y < q.y + q.h + G and q.y < r.y + r.h + G then
					local y = math.floor(q.y - r.h - G) -- (whole pixels: by rounding they could go on touching at the same place, without end)
					if y < r.y then r.y, moved = y, true end
				end
			end
			if not moved then break end
		end
	end
end

-- ---------------------------------------------------------------- shapes
local function cross(ax, ay, bx, by, cx, cy) return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax) end -- > 0 = clockwise on a screen (y down)

function NameTag.pieces(p)
	local P, n, area = {}, #p / 2, 0
	for i = 1, n do P[i] = { p[i * 2 - 1], p[i * 2] } end
	for i = 1, n do local a, b = P[i], P[i % n + 1]; area = area + a[1] * b[2] - b[1] * a[2] end
	if area < 0 then for i = 1, math.floor(n / 2) do P[i], P[n + 1 - i] = P[n + 1 - i], P[i] end end
	local left, out = {}, {}
	for i = 1, n do left[i] = P[i] end
	while #left >= 3 do -- cut off one corner after the other
		local cut
		for i = 1, #left do
			local a, b, c = left[(i - 2) % #left + 1], left[i], left[i % #left + 1]
			local ok = cross(a[1], a[2], b[1], b[2], c[1], c[2]) > 1e-9
			for _, q in ipairs(ok and left or {}) do
				if q ~= a and q ~= b and q ~= c and cross(a[1], a[2], b[1], b[2], q[1], q[2]) >= 0 and cross(b[1], b[2], c[1], c[2], q[1], q[2]) >= 0
					and cross(c[1], c[2], a[1], a[2], q[1], q[2]) >= 0 then ok = false break end
			end
			if ok then cut = i; out[#out + 1] = { a, b, c }; break end
		end
		if not cut then break end -- (only a flat rest)
		table.remove(left, cut)
	end
	local function convex(t)
		for i = 1, #t do
			local a, b, c = t[i], t[i % #t + 1], t[(i + 1) % #t + 1]
			if cross(a[1], a[2], b[1], b[2], c[1], c[2]) < -1e-9 then return false end
		end
		return true
	end
	local function join(s, t) -- two pieces with one edge in common -> one piece, if it is convex
		for i = 1, #s do
			local a, b = s[i], s[i % #s + 1]
			for k = 1, #t do
				if t[k] == b and t[k % #t + 1] == a then
					local r = {}
					for m = 0, #s - 1 do r[#r + 1] = s[(i + m) % #s + 1] end -- b .. a
					for m = 2, #t - 1 do r[#r + 1] = t[(k + m - 1) % #t + 1] end
					return convex(r) and r or nil
				end
			end
		end
	end
	local i = 1
	while i <= #out do
		local k, joined = i + 1, false
		while k <= #out do
			local r = join(out[i], out[k])
			if r then out[i], joined = r, true; table.remove(out, k) else k = k + 1 end
		end
		if not joined then i = i + 1 end
	end
	for x, t in ipairs(out) do
		local f = {}
		for _, q in ipairs(t) do f[#f + 1] = q[1]; f[#f + 1] = q[2] end
		out[x] = f
	end
	return out
end

local function star(n, r, q, cx, cy)
	local o = {}
	for i = 0, 2 * n - 1 do
		local a, d = math.rad(-90 + i * 180 / n), i % 2 == 0 and r or q
		o[#o + 1] = (cx or 0) + d * math.cos(a); o[#o + 1] = (cy or 0) + d * math.sin(a)
	end
	return o
end
-- (own drawings, as in the pictures the user chose from; nothing of KH2's)
local SHIELD = { 0, -.95, .38, -.72, .78, -.66, .76, .05, .5, .6, 0, 1, -.5, .6, -.76, .05, -.78, -.66, -.38, -.72 }
NameTag.SIGNS = {
	valor = NameTag.pieces({ -.62, .25, -.5, -.3, -.18, 0, .02, -1, .42, -.42, .62, .2, .42, .72, 0, .95, -.42, .72 }),
	wisdom = NameTag.pieces({ 0, -1, .35, -.3, .6, .2, .55, .6, .25, .9, 0, .95, -.25, .9, -.55, .6, -.6, .2, -.35, -.3 }),
	limit = NameTag.pieces({ .25, -1, -.55, .15, -.08, .15, -.28, 1, .55, -.2, .08, -.2 }),
	master = NameTag.pieces(star(4, .66, .2, -.32, -.3)),
	final = NameTag.pieces(star(4, 1.05, .27)),
	none = NameTag.pieces(SHIELD),
	anti = NameTag.pieces(SHIELD), -- (drawn dark)
}
for _, p in ipairs(NameTag.pieces(star(4, .66, .2, .34, .32))) do table.insert(NameTag.SIGNS.master, p) end

function NameTag.lens(n)
	local o = {}
	for i = 0, n do o[#o + 1] = i / n - .5; o[#o + 1] = (i == 0 or i == n) and 0 or -.5 * math.sin(math.pi * i / n) ^ .72 end
	for i = n - 1, 1, -1 do o[#o + 1] = i / n - .5; o[#o + 1] = .5 * math.sin(math.pi * i / n) ^ .72 end
	return o
end

function NameTag.panes(w, h)
	local seed, g, c, out = 7, h / 3.1, {}, {}
	local function rnd() seed = (seed * 16807) % 2147483647; return seed / 2147483647 end -- (the same glass on every PC)
	for j = -1, 4 do for i = -1, math.floor(w / g) + 1 do
		c[#c + 1] = { (i + .5 * (j % 2) + (rnd() - .5) * .56) * g, (j + .4 + (rnd() - .5) * .56) * g, .7 + .7 * rnd() }
	end end
	for i, a in ipairs(c) do -- what is nearer to a than to any other one
		local p = { 0, 0, w, 0, w, h, 0, h }
		for k, b in ipairs(c) do
			if k ~= i and #p > 0 and (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 < (4 * g) ^ 2 then
				local nx, ny = b[1] - a[1], b[2] - a[2]
				local d = (nx * (a[1] + b[1]) + ny * (a[2] + b[2])) / 2 - h * .0275 * math.sqrt(nx * nx + ny * ny) -- less half the lead between them
				local q = {}
				for m = 1, #p, 2 do
					local x0, y0, x1, y1 = p[m], p[m + 1], p[m + 2] or p[1], p[m + 3] or p[2]
					local s0, s1 = nx * x0 + ny * y0 - d, nx * x1 + ny * y1 - d
					if s0 <= 0 then q[#q + 1] = x0; q[#q + 1] = y0 end
					if s0 * s1 < 0 then local f = s0 / (s0 - s1); q[#q + 1] = x0 + (x1 - x0) * f; q[#q + 1] = y0 + (y1 - y0) * f end
				end
				p = q
			end
		end
		if #p >= 6 then table.insert(p, 1, a[3]); out[#out + 1] = p end
	end
	return out
end

return NameTag
