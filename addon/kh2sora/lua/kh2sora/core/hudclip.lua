-- Convex polygon clipping with texture coordinates (HUD plan H1 task 7). KH2 cuts its HP ring / bar by a path length
-- and the Drive fill by a turned rectangle (SECTOR_MASK) per pixel; GMod's surface draws only polygons, so the pieces
-- are cut geometrically here and drawn with surface.DrawPoly. Pure: no GMod globals.
-- Under GMod: local HudClip = include("kh2sora/core/hudclip.lua").
--   poly = { {x, y, u, v}, ... } convex, in order.
--   HudClip.rect(x0, y0, x1, y1, u0, v0, u1, v1) -> poly (corners (x0,y0) (x1,y0) (x1,y1) (x0,y1); x0 > x1 mirrors)
--   HudClip.quad(q) -> poly of a core/hudseq.lua quad (corners TL TR BR BL)
--   HudClip.half(poly, a, b, c) -> poly kept where a x + b y + c >= 0 (Sutherland-Hodgman; u / v interpolated)
--   HudClip.wedge(poly, th0, th1) -> poly kept between the angles th0 .. th1 about (0, 0) (th1 - th0 <= pi;
--     angle = atan2(y, x) on the y-down screen: 9 o'clock = pi, 12 = 1.5 pi, 3 = 2 pi, 6 = 2.5 pi)
--   HudClip.ring_part(poly, span) -> poly | nil: a quadrant piece of KH2's 3/4 HP ring kept along the path from
--     9 o'clock clockwise for `span` radians (Kairi sora_hud.c shader mode 1's ring half, GUESS-light). The quadrant is
--     the one the piece's centre lies in; the 6 -> 9 o'clock quadrant (the bar's corner) is never ring (nil).
--   HudClip.outside_rect(poly, px, py, ang, x0, x1, y0, y1) -> { poly, ... }: what lies OUTSIDE the rectangle
--     [x0, x1] x [y0, y1] in the frame turned by ang about (px, py): lx = c dx + s dy, ly = -s dx + c dy
--     (Kairi sora_hud.c shader mode 6 = KH2's SECTOR_MASK, EXE via PHH)
--   HudClip.area(poly) -> area (absolute)
-- Pool (no per-frame garbage, hud1 rereview): every function above takes an optional last argument `pool`
-- (HudClip.pool()); with it, the vertices and lists it makes come from the pool's reused tables. HudClip.reset(pool)
-- hands them all out again: everything built from the pool before the reset is overwritten by the next build.
local HudClip = {}

function HudClip.pool() return { v = {}, nv = 0, l = {}, nl = 0 } end
function HudClip.reset(pool) pool.nv, pool.nl = 0, 0 end

local function vert(pool) -- a vertex table (fields set by the caller)
	if not pool then return {} end
	local n = pool.nv + 1
	pool.nv = n
	local t = pool.v[n]
	if not t then t = {}; pool.v[n] = t end
	return t
end

local function list(pool) -- an empty list
	if not pool then return {} end
	local n = pool.nl + 1
	pool.nl = n
	local t = pool.l[n]
	if not t then
		t = {}
		pool.l[n] = t
	else
		for i = #t, 1, -1 do t[i] = nil end
	end
	return t
end

local function setv(t, x, y, u, v, du, dv)
	t.x, t.y, t.u, t.v, t.du, t.dv = x, y, u, v, du, dv
	return t
end

function HudClip.rect(x0, y0, x1, y1, u0, v0, u1, v1, pool)
	local out = list(pool)
	out[1] = setv(vert(pool), x0, y0, u0, v0)
	out[2] = setv(vert(pool), x1, y0, u1, v0)
	out[3] = setv(vert(pool), x1, y1, u1, v1)
	out[4] = setv(vert(pool), x0, y1, u0, v1)
	return out
end

function HudClip.quad(q, pool)
	local out = list(pool)
	out[1] = setv(vert(pool), q.x[1], q.y[1], q.u0, q.v0)
	out[2] = setv(vert(pool), q.x[2], q.y[2], q.u1, q.v0)
	out[3] = setv(vert(pool), q.x[4], q.y[4], q.u1, q.v1)
	out[4] = setv(vert(pool), q.x[3], q.y[3], q.u0, q.v1)
	return out
end

local function mix(p, q, t, pool) -- du / dv (cl_hud.lua's half-texel marks) are the same on every corner: carried over
	return setv(vert(pool), p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t, p.u + (q.u - p.u) * t, p.v + (q.v - p.v) * t,
		p.du, p.dv)
end

function HudClip.half(poly, a, b, c, pool)
	local out = list(pool)
	local n = #poly
	if n == 0 then return out end
	for i = 1, n do
		local p, q = poly[i], poly[i % n + 1]
		local dp, dq = a * p.x + b * p.y + c, a * q.x + b * q.y + c
		if dp >= 0 then out[#out + 1] = p end
		if (dp >= 0) ~= (dq >= 0) then out[#out + 1] = mix(p, q, dp / (dp - dq), pool) end
	end
	if #out < 3 then
		for i = #out, 1, -1 do out[i] = nil end
	end
	return out
end

function HudClip.wedge(poly, th0, th1, pool)
	local c0, s0, c1, s1 = math.cos(th0), math.sin(th0), math.cos(th1), math.sin(th1)
	local p = HudClip.half(poly, -s0, c0, 0, pool) -- cross(d0, p) >= 0
	return HudClip.half(p, s1, -c1, 0, pool) -- cross(p, d1) >= 0
end

local HALF_PI = math.pi / 2

function HudClip.ring_part(poly, span, pool)
	local cx, cy, n = 0, 0, #poly
	if n == 0 or span <= 0 then return nil end
	for _, p in ipairs(poly) do cx, cy = cx + p.x, cy + p.y end
	local th = math.atan2(cy / n, cx / n)
	if th < HALF_PI then th = th + 2 * math.pi end -- (-pi, pi] -> [pi / 2, 5 pi / 2): TL pi.., TR 1.5 pi.., BR 2 pi..
	local qlo = math.floor(th / HALF_PI) * HALF_PI
	local lo, hi = math.max(qlo, math.pi), math.min(qlo + HALF_PI, math.pi + span)
	if qlo < math.pi or hi <= lo then return nil end
	local out = HudClip.wedge(poly, lo, hi, pool)
	return #out >= 3 and out or nil
end

function HudClip.outside_rect(poly, px, py, ang, x0, x1, y0, y1, pool)
	local c, s = math.cos(ang), math.sin(ang)
	-- lx = c x + s y + kx, ly = -s x + c y + ky
	local kx, ky = -(c * px + s * py), -(-s * px + c * py)
	local out = list(pool)
	local p = HudClip.half(poly, -c, -s, x0 - kx, pool) -- lx <= x0
	if #p >= 3 then out[#out + 1] = p end
	p = HudClip.half(poly, c, s, kx - x1, pool) -- lx >= x1
	if #p >= 3 then out[#out + 1] = p end
	local mid = HudClip.half(HudClip.half(poly, c, s, kx - x0, pool), -c, -s, x1 - kx, pool) -- x0 <= lx <= x1
	p = HudClip.half(mid, s, -c, y0 - ky, pool) -- ly <= y0
	if #p >= 3 then out[#out + 1] = p end
	p = HudClip.half(mid, -s, c, ky - y1, pool) -- ly >= y1
	if #p >= 3 then out[#out + 1] = p end
	return out
end

function HudClip.area(poly)
	local a, n = 0, #poly
	for i = 1, n do
		local p, q = poly[i], poly[i % n + 1]
		a = a + p.x * q.y - q.x * p.y
	end
	return math.abs(a) / 2
end

return HudClip
