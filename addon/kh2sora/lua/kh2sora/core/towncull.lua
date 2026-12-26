-- Twilight Town: which of the picture's lists cannot be on the screen in this pass (cl_town.lua leaves them out). Pure, no GMod globals.
-- Each list has a box, made once when the picture is built; the lists of one of KH2's groups hang in the group's own box, so most are answered together.
-- Rather one too many than one too few: the sides are set WIDER, a box counts by its whole extent, and in a pass whose view is not known for sure
-- (cl_town.lua asks the engine) only whole groups behind the eye are left out, as before this file.
--   Cull.box() -> b ; Cull.grow(b, x, y, z)     b.lo, b.hi = its corners ; b.seen = the answer
--   Cull.group() -> g ; Cull.add(g, b) ; Cull.finish(groups)     once all corners are in
--   Cull.sides(s, eye, ang) -> h, v | "all" | nil     s = render.GetViewSetup(true); eye, ang = where this pass looks from. h, v = tan of half the angle across and up ; "all" = there is no
--       point it looks from (an orthographic picture): nothing may be left out ; nil = s speaks of another pass, or of a part of a picture
--   Cull.mark(groups, h, v, x, y, z, f, r, u) -> groups seen, lists seen     x, y, z = the eye in the area's own places; f, r, u = ahead, right, up
--   Cull.behind(groups, x, y, z, f) -> the same     only what lies behind the eye, a group at a time
--   Cull.all(groups) -> the same     everything
local abs, max, min, huge = math.abs, math.max, math.min, math.huge
local Cull = {}
Cull.WIDER = 1.03 -- as core/fxlean.lua
Cull.PAD = 1 -- u round each box

function Cull.box() return { lo = { huge, huge, huge }, hi = { -huge, -huge, -huge }, seen = false } end
function Cull.grow(b, x, y, z)
	local lo, hi = b.lo, b.hi
	lo[1], lo[2], lo[3] = min(lo[1], x), min(lo[2], y), min(lo[3], z)
	hi[1], hi[2], hi[3] = max(hi[1], x), max(hi[2], y), max(hi[3], z)
end
function Cull.group()
	local g = Cull.box()
	g.boxes = {}
	return g
end
function Cull.add(g, b) g.boxes[#g.boxes + 1] = b end
local function middle(b)
	local lo, hi, p = b.lo, b.hi, Cull.PAD
	b.x, b.y, b.z = (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2
	b.a, b.b, b.c = (hi[1] - lo[1]) / 2 + p, (hi[2] - lo[2]) / 2 + p, (hi[3] - lo[3]) / 2 + p
end
function Cull.finish(groups)
	for _, g in ipairs(groups) do
		for _, b in ipairs(g.boxes) do
			Cull.grow(g, b.lo[1], b.lo[2], b.lo[3])
			Cull.grow(g, b.hi[1], b.hi[2], b.hi[3])
			middle(b)
		end
		middle(g)
	end
end

local function turned(a, b) return abs((a - b + 180) % 360 - 180) end
local NEAR, TURN = 0.1, 0.01 -- u, degrees: the same place, the same way
function Cull.sides(s, eye, ang)
	if not s or not s.origin or not s.angles then return nil end
	local o, a = s.origin, s.angles
	if not (abs(o.x - eye.x) < NEAR and abs(o.y - eye.y) < NEAR and turned(a.y, ang.y) < TURN) then return nil end
	local same = abs(o.z - eye.z) < NEAR and turned(a.p, ang.p) < TURN and turned(a.r, ang.r) < TURN
	-- (the picture for water: from as far below it, up instead of down, all else as in the view it belongs to)
	if not same and not (eye.z < o.z and turned(a.p, -ang.p) < TURN and turned(a.r, -ang.r) < TURN) then return nil end
	if s.ortho then return "all" end
	if s.offcenter then return nil end
	local fov, wide = tonumber(s.fov), tonumber(s.aspect)
	if wide == 0 then wide = (tonumber(s.width) or 0) / max(tonumber(s.height) or 0, 1) end
	if not (fov and wide and fov > 1 and fov < 175 and wide > 0.1 and wide < 20) then return nil end
	local h = math.tan(math.rad(fov / 2))
	return h, h / wide
end

local P, Q = {}, {} -- the five sides of the view, all through the eye: { x, y, z } each ; without their signs
local function side(k, x, y, z)
	P[k], P[k + 1], P[k + 2] = x, y, z
	Q[k], Q[k + 1], Q[k + 2] = abs(x), abs(y), abs(z)
end
-- -> how far it reaches into the view past the side it is farthest out of (< 0: outside), how far all of it is past every side (>= 0: all inside). No way out in the middle: with one the
-- compiler made a way of its own for each box and gave up now and then (seen: 300 us for 138 boxes, this way 5)
local function test(b, ex, ey, ez)
	local x, y, z, a, d, c = b.x - ex, b.y - ey, b.z - ez, b.a, b.b, b.c
	local m1, w1 = P[1] * x + P[2] * y + P[3] * z, Q[1] * a + Q[2] * d + Q[3] * c
	local m2, w2 = P[4] * x + P[5] * y + P[6] * z, Q[4] * a + Q[5] * d + Q[6] * c
	local m3, w3 = P[7] * x + P[8] * y + P[9] * z, Q[7] * a + Q[8] * d + Q[9] * c
	local m4, w4 = P[10] * x + P[11] * y + P[12] * z, Q[10] * a + Q[11] * d + Q[12] * c
	local m5, w5 = P[13] * x + P[14] * y + P[15] * z, Q[13] * a + Q[14] * d + Q[15] * c
	return min(m1 + w1, m2 + w2, m3 + w3, m4 + w4, m5 + w5), min(m1 - w1, m2 - w2, m3 - w3, m4 - w4, m5 - w5)
end
local function put(boxes, seen)
	for i = 1, #boxes do boxes[i].seen = seen end
	return seen and #boxes or 0
end
function Cull.mark(groups, h, v, ex, ey, ez, f, r, u)
	h, v = h * Cull.WIDER, v * Cull.WIDER
	side(1, f.x * h + r.x, f.y * h + r.y, f.z * h + r.z)
	side(4, f.x * h - r.x, f.y * h - r.y, f.z * h - r.z)
	side(7, f.x, f.y, f.z)
	side(10, f.x * v + u.x, f.y * v + u.y, f.z * v + u.z)
	side(13, f.x * v - u.x, f.y * v - u.y, f.z * v - u.z)
	local cells, lists = 0, 0
	for i = 1, #groups do
		local g = groups[i]
		local boxes = g.boxes
		local reach, past = test(g, ex, ey, ez)
		local whole = past >= 0
		if reach < 0 or whole then
			lists = lists + put(boxes, whole)
			g.seen = whole
		else
			local n = 0
			for k = 1, #boxes do
				local b = boxes[k]
				local seen = test(b, ex, ey, ez) >= 0
				b.seen = seen
				if seen then n = n + 1 end
			end
			g.seen, lists = n > 0, lists + n
		end
		if g.seen then cells = cells + 1 end
	end
	return cells, lists
end

function Cull.behind(groups, ex, ey, ez, d)
	local cells, lists = 0, 0
	for _, g in ipairs(groups) do
		local lo, hi = g.lo, g.hi
		g.seen = max(d.x * (lo[1] - ex), d.x * (hi[1] - ex)) + max(d.y * (lo[2] - ey), d.y * (hi[2] - ey)) + max(d.z * (lo[3] - ez), d.z * (hi[3] - ez)) >= 0
		if g.seen then cells = cells + 1 end
		lists = lists + put(g.boxes, g.seen)
	end
	return cells, lists
end
function Cull.all(groups)
	local lists = 0
	for _, g in ipairs(groups) do
		g.seen = true
		lists = lists + put(g.boxes, true)
	end
	return #groups, lists
end
return Cull
