-- How KH2 smears the picture. Pure. Under GMod: include("kh2sora/core/smear.lua"). cl_smear.lua is the glue (the local player's own screen).
-- (1) The Drive into a form (EXE, forms 1 to 6): 30 GFR after its beginning each new picture keeps 0x70 of 0x80 of the old one
--     (EXE), until 2 GFR after the drive-in motion, then over 20 GFR to nothing (EXE).
--       S.drive() -> d ; S.step(d, driving, gfr, dt) -> strength 0..1   driving = the drive-in runs now, gfr = its frame, dt = GFR passed
--       S.KEEP = the share of the old picture ; S.STEP = s between two pictures (GUESS by the FOOTAGE data_crit 56.2 .. 56.7 s: 30 a second)
-- (2) Screen passes of effects (PPP 160 pppKeShpDtt, 238 pppSnoMdlDttNorm; EXE): the picture as it is, drawn
--     again a little shifted. Build data (builder/gmod/fxsmear.py): e = { n = steps, d = { [step] = { x, y, z, right, up, radius, alpha, .. } },
--     b = { [step] = { x, y, z, radius, push, alpha } }, p = as d, right = up = 0 }, steps of 1/30 s from 0, cm.
--     p = the afterimage (PPP 145, EXE; D-BOSS-270): its discs show the picture of the KH2 step before, in its own place
--     m, f = pieces of glass (PPP 238, EXE; D-BOSS-433): see S.piece
--       S.at(e, gfr) -> discs | nil, balls | nil, afterimages | nil, pieces | nil ; S.over(e, gfr) -> bool ; S.round(e, gfr) -> gfr
--       S.disc(buf, pos, R, U, right, up, r, a[, from]) -> n   n points of 7 numbers (behind the `from` that are there): place, where to take the
--         picture from, strength. pos .. r in units. POINTS a disc: the middle, eight on the rim; QUADS = which of them each corner of its quads is
--       S.ball(buf, pos, r, push, a, R, U, F) -> n   (EXE) a corner with the outward way n (camera axes) shows the picture at itself +
--         push x (nx nz, ny nz, nz)
--       S.piece(buf, pos, m, f, cm, R, U, F) -> n   three corners a triangle. m = { model, x, y, z, colour, alpha, push, lean, points[, normals] }: a corner shows
--         the picture at itself + push x its normal (none: its way from the piece's middle, 1 long); lean 1: what goes across the picture x what goes into it
--         m[11] = a moved piece (D-BOSS-509; builder/gmod/fxsmear.py): f has its points once (v, w = their normals) and m[9] is the step's turn, 3 x 3. S.LIES: along
--         its owner's axes X, Y, Z (a cm each; S.piece(.., F, X, Y, Z)), else the camera's; S.ACROSS: moved across the picture only. n = its points: f.i says which a corner is.
--         S.NOW: it shows the picture as it is now; S.OVER: nothing hides it. e.s = 1: only such pieces, 2: and all of them NOW
local S = {}
S.LIES, S.NOW, S.OVER, S.ACROSS = 1, 2, 4, 8
local floor, sin, cos, pi, max, min, sqrt = math.floor, math.sin, math.cos, math.pi, math.max, math.min, math.sqrt
function S.has(m, bit) return m[11] ~= nil and floor(m[11] / bit) % 2 == 1 end

S.KEEP = 0x70 / 0x80
S.STEP = 1 / 30
S.ON, S.AFTER, S.FADE = 30, 2, 20 -- GFR (EXE)

function S.drive() return { w = 0, on = false, left = nil } end
function S.step(d, driving, gfr, dt)
	if driving then
		d.left = S.AFTER
		if gfr >= S.ON then d.w = 1 end
	elseif d.w > 0 then
		local t = dt
		if d.left and d.left > 0 then
			local k = min(d.left, t)
			d.left, t = d.left - k, t - k
		end
		d.w = max(0, d.w - t / S.FADE)
		if d.w < 1e-9 then d.w = 0 end
	end
	return d.w
end

function S.at(e, gfr)
	local i = floor(gfr / 2 + 1e-6) + 1
	if gfr < 0 or i > e.n then return nil end
	return e.d and e.d[i], e.b and e.b[i], e.p and e.p[i], e.m and e.m[i]
end
-- one that goes on: the frame of its recording at gfr; the first third is its beginning
function S.round(e, gfr)
	local all, first = e.n * 2, floor(e.n / 3) * 2
	if gfr < all - 1e-3 then return gfr end
	return first + (gfr - all + 1e-3) % (all - first)
end
function S.over(e, gfr) return gfr >= e.n * 2 end

local RIM = {}
for i = 0, 7 do RIM[i] = { cos(i * pi / 4), sin(i * pi / 4) } end
local function put(buf, o, x, y, z, sx, sy, sz, a)
	buf[o + 1], buf[o + 2], buf[o + 3], buf[o + 4], buf[o + 5], buf[o + 6], buf[o + 7] = x, y, z, sx, sy, sz, a
	return o + 7
end
function S.disc(buf, pos, R, U, right, up, r, a, from)
	local dx, dy, dz = R.x * right + U.x * up, R.y * right + U.y * up, R.z * right + U.z * up
	from = from or 0
	local o = put(buf, from * 7, pos.x, pos.y, pos.z, pos.x + dx, pos.y + dy, pos.z + dz, a)
	for k = 0, 7 do
		local c, s = RIM[k][1] * r, RIM[k][2] * r
		local x, y, z = pos.x + R.x * c + U.x * s, pos.y + R.y * c + U.y * s, pos.z + R.z * c + U.z * s
		o = put(buf, o, x, y, z, x + dx, y + dy, z + dz, 0)
	end
	return from + S.POINTS
end
S.POINTS = 9
S.QUADS = { 1, 2, 3, 4, 1, 4, 5, 6, 1, 6, 7, 8, 1, 8, 9, 2 } -- its eight triangles, two a quad (Source cuts 0 1 2, 0 2 3)

local ROWS, COLS = 8, 14 -- KH2's model: 224 triangles
function S.ball(buf, pos, r, push, a, R, U, F)
	local o, n = 0, 0
	local function at(i, j)
		local t, f = i * pi / ROWS, j * 2 * pi / COLS
		local x, y, z = sin(t) * cos(f), sin(t) * sin(f), cos(t)
		local nz = x * F.x + y * F.y + z * F.z
		local k, kf = push * nz, push * nz * (1 - nz) -- k x (n's part across the picture) + push x nz into it
		local px, py, pz = pos.x + x * r, pos.y + y * r, pos.z + z * r
		o = put(buf, o, px, py, pz, px + x * k + F.x * kf, py + y * k + F.y * kf, pz + z * k + F.z * kf, a)
		n = n + 1
	end
	for i = 0, ROWS - 1 do
		for j = 0, COLS - 1 do
			if i > 0 then at(i, j) at(i + 1, j) at(i, j + 1) end
			if i < ROWS - 1 then at(i, j + 1) at(i + 1, j) at(i + 1, j + 1) end
		end
	end
	return n
end

local at, shift = {}, {}
-- right, down, into the picture -> the world
local function turn(out, o, x, y, z, R, U, F)
	out[o + 1], out[o + 2], out[o + 3] = R.x * x - U.x * y + F.x * z, R.y * x - U.y * y + F.y * z, R.z * x - U.z * y + F.z * z
end
local function moved(buf, pos, m, f, cm, R, U, F, X, Y, Z)
	local t, v, w = m[9], f.v, f.w or f.v
	local push, lean, flat = m[7] * cm, m[8] == 1, S.has(m, S.ACROSS)
	local xx, xy, xz, yx, yy, yz, zx, zy, zz
	if S.has(m, S.LIES) then xx, xy, xz, yx, yy, yz, zx, zy, zz = X.x, X.y, X.z, Y.x, Y.y, Y.z, Z.x, Z.y, Z.z
	else xx, xy, xz, yx, yy, yz, zx, zy, zz = R.x * cm, R.y * cm, R.z * cm, -U.x * cm, -U.y * cm, -U.z * cm, F.x * cm, F.y * cm, F.z * cm end
	-- the turn and the axes in one
	local a, b, c = xx * t[1] + yx * t[4] + zx * t[7], xx * t[2] + yx * t[5] + zx * t[8], xx * t[3] + yx * t[6] + zx * t[9]
	local d, e, g = xy * t[1] + yy * t[4] + zy * t[7], xy * t[2] + yy * t[5] + zy * t[8], xy * t[3] + yy * t[6] + zy * t[9]
	local h, j, k = xz * t[1] + yz * t[4] + zz * t[7], xz * t[2] + yz * t[5] + zz * t[8], xz * t[3] + yz * t[6] + zz * t[9]
	local o, n = 0, #f.a
	for i = 1, n do
		local q = i * 3
		local x, y, z = v[q - 2], v[q - 1], v[q]
		x, y, z = pos.x + a * x + b * y + c * z, pos.y + d * x + e * y + g * z, pos.z + h * x + j * y + k * z
		local p, r, s = w[q - 2], w[q - 1], w[q]
		p, r, s = a * p + b * r + c * s, d * p + e * r + g * s, h * p + j * r + k * s
		local l = sqrt(p * p + r * r + s * s)
		if l > 0 then p, r, s = p / l, r / l, s / l end
		local into = p * F.x + r * F.y + s * F.z
		local across, on = push, 0 -- across x (p, r, s) + on x F: its two parts across the picture, and the one into it
		if lean then across = push * into end
		on = ((flat and 0 or push) - across) * into
		o = put(buf, o, x, y, z, x + across * p + on * F.x, y + across * r + on * F.y, z + across * s + on * F.z, m[6] * f.a[i])
	end
	return n
end
function S.piece(buf, pos, m, f, cm, R, U, F, X, Y, Z)
	if m[11] then return moved(buf, pos, m, f, cm, R, U, F, X, Y, Z) end
	local v, push, ways = m[9], m[7] * cm, m[10] or m[9]
	for i = 0, #v - 1, 3 do turn(at, i, v[i + 1] * cm, v[i + 2] * cm, v[i + 3] * cm, R, U, F) end
	for i = 0, #ways - 1, 3 do
		local x, y, z = ways[i + 1], ways[i + 2], ways[i + 3]
		local l = sqrt(x * x + y * y + z * z)
		if l > 0 then x, y, z = x / l, y / l, z / l end
		if m[8] == 1 then x, y = x * z, y * z end
		turn(shift, i, x * push, y * push, z * push, R, U, F)
	end
	local o, by = 0, m[10] and f.n or f.i
	for n = 1, #f.i do
		local p, q = (f.i[n] - 1) * 3, (by[n] - 1) * 3
		local x, y, z = pos.x + at[p + 1], pos.y + at[p + 2], pos.z + at[p + 3]
		o = put(buf, o, x, y, z, x + shift[q + 1], y + shift[q + 2], z + shift[q + 3], m[6] * f.a[n])
	end
	return #f.i
end

return S
