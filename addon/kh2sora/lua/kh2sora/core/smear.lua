-- How KH2 smears the picture. Pure. Under GMod: include("kh2sora/core/smear.lua"). cl_smear.lua is the glue (the local player's own screen).
-- (1) The Drive into a form (EXE, forms 1 to 6): 30 GFR after its beginning each new picture keeps 0x70 of 0x80 of the old one
--     (EXE), until 2 GFR after the drive-in motion, then over 20 GFR to nothing (EXE).
--       S.drive() -> d ; S.step(d, driving, gfr, dt) -> strength 0..1   driving = the drive-in runs now, gfr = its frame, dt = GFR passed
--       S.KEEP = the share of the old picture ; S.STEP = s between two pictures (GUESS by the FOOTAGE data_crit 56.2 .. 56.7 s: 30 a second)
-- (2) Screen passes of effects (PPP 160 pppKeShpDtt, 238 pppSnoMdlDttNorm; EXE): the picture as it is, drawn
--     again a little shifted. Build data (builder/gmod/fxsmear.py): e = { n = steps, d = { [step] = { x, y, z, right, up, radius, alpha, .. } },
--     b = { [step] = { x, y, z, radius, push, alpha } }, p = as d, right = up = 0 }, steps of 1/30 s from 0, cm.
--     p = the afterimage (PPP 145, EXE; D-BOSS-270): its discs show the picture of the KH2 step before, in its own place
--       S.at(e, gfr) -> discs | nil, balls | nil, afterimages | nil ; S.over(e, gfr) -> bool ; S.round(e, gfr) -> gfr
--       S.disc(buf, pos, R, U, right, up, r, a[, from]) -> n   n points of 7 numbers (behind the `from` that are there): place, where to take the
--         picture from, strength. pos .. r in units. POINTS a disc: the middle, eight on the rim; QUADS = which of them each corner of its quads is
--       S.ball(buf, pos, r, push, a, R, U, F) -> n   (EXE) a corner with the outward way n (camera axes) shows the picture at itself +
--         push x (nx nz, ny nz, nz)
local S = {}
local floor, sin, cos, pi, max, min = math.floor, math.sin, math.cos, math.pi, math.max, math.min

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
	return e.d and e.d[i], e.b and e.b[i], e.p and e.p[i]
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

return S
