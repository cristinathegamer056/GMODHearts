-- HUD polygons gathered into few draws (HUD cost, 2026-12-15: every surface.DrawPoly is a draw of its own, 4 to 5 ms a frame
-- for KH2's burning digit). Pure: no GMod globals. Under GMod: local HudBatch = include("kh2sora/core/hudbatch.lua").
--   HudBatch.new() -> b = { n = runs, [i] = { mat, blend, times, n = quads, v = { x, y, u, v, r, g, b, a per corner } } }
--   HudBatch.reset(b [, flat]): empty, every table kept (no garbage). flat: polygons drawn `times` times are put in that often instead:
--     more corners, fewer draws (for what is built once and stays)
--   HudBatch.add(b, mat, blend, verts, r, g, bl, a [, times]): one convex polygon (verts = { {x, y, u, v} .. }), colour 0 .. 255
--     (whole numbers: what surface.SetDrawColor makes of them), drawn `times` times over (a colour over 1.0 = equal added passes).
--     More than four corners = the fan surface.DrawPoly draws, as quads; a triangle = a quad with its last corner twice.
--   HudBatch.faint(r, g, bl, a, times) -> true: added light that moves no pixel by one step (under 1/255 even on black)
-- A run = polygons that may be drawn together: the same sheet, blend and times. A polygon joins an earlier run when nothing between them
-- in KH2's order lies under it (boxes), or when all of it is added light: adding gives the same in any order.
local HudBatch = {}

local EPS = 1e-4 -- strips that only touch share no pixel
local BACK = 40 -- runs looked through
local MAX_QUADS = 5400 -- six indices a quad, Source's dynamic mesh holds 32768
HudBatch.CORNER = 8 -- numbers per corner in v

local function lin(v) return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end

function HudBatch.faint(r, g, bl, a, times)
	return lin(math.max(r, g, bl) / 255) * a / 255 * (times or 1) * 12.92 * 255 < 1 -- near black the screen's curve is 12.92 steep
end

function HudBatch.new() return { n = 0 } end

function HudBatch.reset(b, flat) b.n, b.flat = 0, flat end

local x0, y0, x1, y1 = 0, 0, 0, 0 -- the box of the polygon being added
local function bounds(verts)
	x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for i = 1, #verts do
		local p = verts[i]
		x0, y0, x1, y1 = math.min(x0, p.x), math.min(y0, p.y), math.max(x1, p.x), math.max(y1, p.y)
	end
end

local function over(r) return x0 < r.x1 - EPS and x1 > r.x0 + EPS and y0 < r.y1 - EPS and y1 > r.y0 + EPS end

local function runFor(b, mat, blend, times)
	for i = b.n, math.max(1, b.n - BACK), -1 do
		local r = b[i]
		if r.mat == mat and r.blend == blend and r.times == times and r.n < MAX_QUADS then
			r.x0, r.y0, r.x1, r.y1 = math.min(r.x0, x0), math.min(r.y0, y0), math.max(r.x1, x1), math.max(r.y1, y1)
			return r
		end
		if not (blend == 1 and r.blend == 1) and over(r) then break end -- it lies over this run: not before it
	end
	local n = b.n + 1
	local r = b[n]
	if not r then r = { v = {} }; b[n] = r end
	r.mat, r.blend, r.times, r.n, b.n = mat, blend, times, 0, n
	r.x0, r.y0, r.x1, r.y1 = x0, y0, x1, y1
	return r
end

local function put(run, verts, n, r, g, bl, a)
	local v, k = run.v, run.n * 32
	for i = 2, n - 1, 2 do
		for c = 1, 4 do
			local p = verts[c == 1 and 1 or math.min(n, i + c - 2)]
			v[k + 1], v[k + 2], v[k + 3], v[k + 4] = p.x, p.y, p.u, p.v
			v[k + 5], v[k + 6], v[k + 7], v[k + 8] = r, g, bl, a
			k = k + 8
		end
		run.n = run.n + 1
	end
end

function HudBatch.add(b, mat, blend, verts, r, g, bl, a, times)
	times = times or 1
	if a < 1 or blend ~= 0 and HudBatch.faint(r, g, bl, a, times) then return end
	local n = #verts
	if n < 3 then return end
	bounds(verts)
	if b.flat then
		for _ = 1, times do put(runFor(b, mat, blend, 1), verts, n, r, g, bl, a) end
	else
		put(runFor(b, mat, blend, times), verts, n, r, g, bl, a)
	end
end

return HudBatch
