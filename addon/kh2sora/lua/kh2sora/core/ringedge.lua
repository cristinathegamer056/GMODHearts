-- A boss's room that is not round (Sephiroth's cliffs; core/ring.lua): its edge as 72 distances from its middle, every 5 degrees, the first straight ahead (from Sora's place
-- at the start to his), then turning to the left; straight walls between them. Pure: no GMod globals (tests/test_ring_edge.lua). Lengths: any, all the same.
--   Edge.shape(t, k) -> S | nil           t = the 72 numbers, times k (default 1). S = { n, r = {..}, x, y = its corners (x ahead, y left), least, most }
-- In the room's own directions, from its middle (x ahead, y left):
--   Edge.reach(S, x, y) -> d              how far the edge is in the direction of x, y
--   Edge.near(S, x, y) -> d, qx, qy, i    the way to the nearest wall, + inside, - outside; that place of the wall; which wall
--   Edge.pull(S, x, y, inset) -> x, y | nil     the place at least inset inside the walls that is nearest: straight out of each wall it is in, as KH2 pushes a ball out of a face, so who walks along
--                                         a wall keeps his way along it. nil = it is that already
--   Edge.cross(S, ax, ay, bx, by) -> t, nx, ny | nil   where the way from a to b first goes out through a wall (0 .. 1), and that wall's normal, inwards
--   Edge.text(inset, a[, b]) -> string | nil, Edge.read(string) -> { inset, a, b | nil } | nil     one or two such lists in whole cm, two letters each (a NetworkVar holds 511)
--   Edge.rock(list, k) -> R | nil         what stops attacks there: faces of three or four corners { left, up, ahead, .. }, times k, counterclockwise from their open side
--   Edge.strike(R, ax, ay, az, bx, by, bz) -> t, nx, ny, nz | nil     where the way from a to b (x ahead, y left, z up) first meets one from its open side, and its normal
local Edge = {}
local N = 72
local STEP = 2 * math.pi / N
local COS, SIN = {}, {}
for k = 0, N - 1 do COS[k + 1], SIN[k + 1] = math.cos(k * STEP), math.sin(k * STEP) end
local ROUNDS = 6 -- a corner has two walls, a niche three or four

local function good(t, lo, hi)
	if type(t) ~= "table" or #t ~= N then return false end
	for i = 1, N do
		local v = t[i]
		if type(v) ~= "number" or not (v >= lo and v <= hi) then return false end -- (nan fails too)
	end
	return true
end

function Edge.shape(t, k)
	if not good(t, 1e-3, 1e6) then return nil end
	k = k or 1
	local S = { n = N, r = {}, x = {}, y = {}, least = math.huge, most = 0 }
	for i = 1, N do
		local r = t[i] * k
		S.r[i], S.x[i], S.y[i] = r, r * COS[i], r * SIN[i]
		S.most = math.max(S.most, r)
	end
	for i = 1, N do -- (a straight wall comes nearer between two corners than they are)
		local j = i % N + 1
		local dx, dy = S.x[j] - S.x[i], S.y[j] - S.y[i]
		local f = math.max(0, math.min(1, -(S.x[i] * dx + S.y[i] * dy) / (dx * dx + dy * dy)))
		S.least = math.min(S.least, math.sqrt((S.x[i] + dx * f) ^ 2 + (S.y[i] + dy * f) ^ 2))
	end
	return S
end

function Edge.reach(S, x, y)
	if x == 0 and y == 0 then return S.r[1] end
	local i = math.floor(math.atan2(y, x) / STEP) % N + 1
	local j = i % N + 1
	local dx, dy = S.x[j] - S.x[i], S.y[j] - S.y[i]
	local l = math.sqrt(x * x + y * y)
	return (S.x[i] * dy - S.y[i] * dx) / ((x * dy - y * dx) / l)
end

function Edge.near(S, x, y)
	local best, bx, by, at = math.huge, 0, 0, 1
	local X, Y = S.x, S.y
	local ax, ay = X[N], Y[N]
	for i = 1, N do
		local cx, cy = X[i], Y[i]
		local dx, dy = cx - ax, cy - ay
		local f = ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)
		if f < 0 then f = 0 elseif f > 1 then f = 1 end
		local qx, qy = ax + dx * f, ay + dy * f
		local d = (x - qx) * (x - qx) + (y - qy) * (y - qy)
		if d < best then best, bx, by, at = d, qx, qy, i end
		ax, ay = cx, cy
	end
	best = math.sqrt(best)
	if x * x + y * y > Edge.reach(S, x, y) ^ 2 then best = -best end
	return best, bx, by, at
end

local function normal(S, i) -- of the wall that ends in corner i, inwards (the corners go round to the left)
	local j = i > 1 and i - 1 or N
	local dx, dy = S.x[i] - S.x[j], S.y[i] - S.y[j]
	local l = math.sqrt(dx * dx + dy * dy)
	return -dy / l, dx / l
end

local TINY = 1e-6
function Edge.pull(S, x, y, inset)
	local r = math.sqrt(x * x + y * y)
	if r <= S.least - inset then return nil end
	local d, qx, qy, i = Edge.near(S, x, y)
	if d >= inset - TINY then return nil end
	local x0, y0 = x, y
	for _ = 1, ROUNDS do
		if math.abs(d) > TINY then
			local k = inset / d
			x, y = qx + (x - qx) * k, qy + (y - qy) * k
		else
			local nx, ny = normal(S, i)
			x, y = qx + nx * inset, qy + ny * inset
		end
		d, qx, qy, i = Edge.near(S, x, y)
		if d >= inset - TINY then return x, y end
	end
	if d >= inset * 0.999 - 0.01 then return x, y end
	-- a niche too narrow for him: straight toward the middle until he fits
	local lo, hi = 0, 1
	for _ = 1, 16 do
		local m = (lo + hi) / 2
		if Edge.near(S, x0 * m, y0 * m) >= inset then lo = m else hi = m end
	end
	return x0 * lo, y0 * lo
end

function Edge.cross(S, ax, ay, bx, by)
	if math.max(ax * ax + ay * ay, bx * bx + by * by) < S.least * S.least then return nil end
	local ux, uy = bx - ax, by - ay
	local best, at
	for i = 1, N do
		local j = i > 1 and i - 1 or N
		local px, py = S.x[j], S.y[j]
		local dx, dy = S.x[i] - px, S.y[i] - py
		local c = ux * dy - uy * dx -- > 0: outwards
		if c > 0 then
			local t = ((px - ax) * dy - (py - ay) * dx) / c
			local f = ((px - ax) * uy - (py - ay) * ux) / c
			if t >= 0 and t <= 1 and f >= 0 and f <= 1 and (not best or t < best) then best, at = t, i end
		end
	end
	if not best then return nil end
	return best, normal(S, at)
end

function Edge.rock(list, k)
	if type(list) ~= "table" or #list == 0 then return nil end
	local R = { least = math.huge }
	for i, f in ipairs(list) do
		if type(f) ~= "table" or #f ~= 9 and #f ~= 12 then return nil end
		for c = 1, #f do if type(f[c]) ~= "number" or not (math.abs(f[c]) < 1e6) then return nil end end
		local p = { n = #f / 3 }
		for c = 1, p.n do p[3 * c - 2], p[3 * c - 1], p[3 * c] = f[3 * c] * k, f[3 * c - 2] * k, f[3 * c - 1] * k end
		local ex, ey, ez, gx, gy, gz = p[4] - p[1], p[5] - p[2], p[6] - p[3], p[7] - p[1], p[8] - p[2], p[9] - p[3]
		local nx, ny, nz = ey * gz - ez * gy, ez * gx - ex * gz, ex * gy - ey * gx
		local l = math.sqrt(nx * nx + ny * ny + nz * nz)
		if l < 1e-6 then return nil end
		p.x, p.y, p.z = nx / l, ny / l, nz / l
		R[i] = p
		for c = 1, p.n do -- how near it comes to the middle, from above
			local j = c % p.n + 1
			local ax, ay = p[3 * c - 2], p[3 * c - 1]
			local dx, dy = p[3 * j - 2] - ax, p[3 * j - 1] - ay
			local s = math.max(0, math.min(1, -(ax * dx + ay * dy) / math.max(dx * dx + dy * dy, 1e-9)))
			R.least = math.min(R.least, math.sqrt((ax + dx * s) ^ 2 + (ay + dy * s) ^ 2))
		end
	end
	return R
end

function Edge.strike(R, ax, ay, az, bx, by, bz)
	local ux, uy, uz = bx - ax, by - ay, bz - az
	local best, hit
	for i = 1, #R do
		local p = R[i]
		local v = ux * p.x + uy * p.y + uz * p.z
		if v < 0 then
			local t = ((p[1] - ax) * p.x + (p[2] - ay) * p.y + (p[3] - az) * p.z) / v
			if t >= 0 and t <= (best or 1) then
				local x, y, z, inside = ax + ux * t, ay + uy * t, az + uz * t, true
				for c = 1, p.n do
					local j = c % p.n + 1
					local qx, qy, qz = p[3 * c - 2], p[3 * c - 1], p[3 * c]
					local dx, dy, dz = p[3 * j - 2] - qx, p[3 * j - 1] - qy, p[3 * j] - qz
					local wx, wy, wz = x - qx, y - qy, z - qz
					if (dy * wz - dz * wy) * p.x + (dz * wx - dx * wz) * p.y + (dx * wy - dy * wx) * p.z < -1e-6 then inside = false break end
				end
				if inside then best, hit = t, p end
			end
		end
	end
	if hit then return best, hit.x, hit.y, hit.z end
end

-- two letters of 64, from "0" on: 0 .. 4095
local FROM, BASE, LEAST = 48, 64, 100
local function put(out, v) v = math.floor(v + 0.5) out[#out + 1] = string.char(FROM + math.floor(v / BASE), FROM + v % BASE) end
function Edge.text(inset, a, b)
	if not good(a, LEAST, BASE * BASE - 1) or not (inset >= 0 and inset < LEAST * 10) then return nil end
	local out = {}
	put(out, inset)
	for _, t in ipairs({ a, good(b, LEAST, BASE * BASE - 1) and b or nil }) do for i = 1, N do put(out, t[i]) end end
	return table.concat(out)
end
function Edge.read(s)
	if type(s) ~= "string" or (#s ~= 2 * (N + 1) and #s ~= 2 * (2 * N + 1)) then return nil end
	local v = {}
	for i = 1, #s, 2 do
		local a, b = s:byte(i, i + 1)
		a, b = a - FROM, b - FROM
		if a < 0 or a >= BASE or b < 0 or b >= BASE then return nil end
		v[#v + 1] = a * BASE + b
	end
	local out = { inset = v[1], a = {}, b = #v > N + 1 and {} or nil }
	for i = 1, N do
		out.a[i] = v[1 + i]
		if out.b then out.b[i] = v[1 + N + i] end
	end
	if not good(out.a, LEAST, 1e6) or out.b and not good(out.b, LEAST, 1e6) then return nil end
	return out
end

return Edge
