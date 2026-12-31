-- A boss's room that is not round (Sephiroth's cliffs; core/ring.lua): its edge as 72 distances from its middle, every 5 degrees, the first straight ahead (from Sora's place
-- at the start to his), then turning to the left; straight walls between them. Pure: no GMod globals (tests/test_ring_edge.lua). Lengths: any, all the same.
--   Edge.shape(t, k) -> S | nil           t = the 72 numbers, times k (default 1). S = { n, r = {..}, x, y = its corners (x ahead, y left), prev = the corner before each, least, most }
-- .. or as the lines its walls are, exactly (Xaldin's bridge, whose corners 72 distances cut off), with walls inside it too (the holes in Xigbar's room):
--   Edge.line(corners, holes, k) -> S | nil     corners = { { left, ahead }, .. } or { left, ahead, left, ahead, .. } round the middle, either way; holes = nil | a list of the same. S.line = true,
--                                         S.outer = how many of its corners are the outer line's; least = 0 when the middle itself is in a hole
-- In the room's own directions, from its middle (x ahead, y left):
--   Edge.reach(S, x, y) -> d              how far the edge is in the direction of x, y (the outer line, the farthest place of it)
--   Edge.within(S, x, y) -> bool          inside the outer line; Edge.free(S, x, y) -> bool: and in no hole
--   Edge.near(S, x, y) -> d, qx, qy, i    the way to the nearest wall, + inside, - outside; that place of the wall; which wall
--   Edge.pull(S, x, y, inset) -> x, y | nil     the place at least inset inside the walls that is nearest: straight out of each wall it is in, as KH2 pushes a ball out of a face, so who walks along
--                                         a wall keeps his way along it. nil = it is that already
--   Edge.cross(S, ax, ay, bx, by) -> t, nx, ny | nil   where the way from a to b first goes out through a wall (0 .. 1), and that wall's normal, inwards
--   Edge.step(S, ax, ay, bx, by, inset) -> x, y | nil     a step from a to b that may be longer than a hole is wide: where it ends, at least inset inside the walls (nil: at b)
--   Edge.text(inset, a[, b]) -> string | nil, Edge.read(string) -> { inset, a, b | nil } | nil     one or two such lists in whole cm, two letters each (a NetworkVar holds 511)
--   Edge.lines_text(inset, o) -> string | nil      the same for lines: o = { shape = its number 0 .. 63, line, holes, cam = 72 distances | nil, camera = { low, high = corners, from = cm } | nil },
--                                         to 0.1 cm; read gives o back with inset, corners as { left, ahead, left, .. }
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
	local S = { n = N, r = {}, x = {}, y = {}, prev = {}, least = math.huge, most = 0 }
	for i = 1, N do
		local r = t[i] * k
		S.r[i], S.x[i], S.y[i] = r, r * COS[i], r * SIN[i]
		S.prev[i] = i > 1 and i - 1 or N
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

local FAR = 1e6
-- corners in either form -> flat { left, ahead, .. } | nil
local function flat(t)
	if type(t) ~= "table" then return nil end
	if type(t[1]) == "table" then
		local out = {}
		for i, p in ipairs(t) do
			if type(p) ~= "table" or #p ~= 2 then return nil end
			out[2 * i - 1], out[2 * i] = p[1], p[2]
		end
		t = out
	end
	if #t < 6 or #t % 2 ~= 0 then return nil end
	for i = 1, #t do if type(t[i]) ~= "number" or not (math.abs(t[i]) < FAR) then return nil end end
	return t
end

function Edge.line(corners, holes, k)
	if holes ~= nil and type(holes) ~= "table" then return nil end
	k = k or 1
	local S = { n = 0, x = {}, y = {}, prev = {}, least = math.huge, most = 0, line = true }
	local function add(list, out)
		local t = flat(list)
		if not t then return false end
		local m, size = #t / 2, 0
		for i = 1, m do
			local j = i % m + 1
			size = size + t[2 * i] * t[2 * j - 1] - t[2 * i - 1] * t[2 * j]
		end
		if math.abs(size) < 1e-6 then return false end
		local first = S.n
		for i = 1, m do -- the outer line goes round to the left, a hole to the right: who is inside has each wall on his right
			local c = (size > 0) == out and i or m + 1 - i
			S.x[first + i], S.y[first + i], S.prev[first + i] = t[2 * c] * k, t[2 * c - 1] * k, i > 1 and first + i - 1 or first + m
		end
		S.n = first + m
		return true
	end
	if not add(corners, true) then return nil end
	S.outer = S.n
	for _, h in ipairs(holes or {}) do if not add(h, false) then return nil end end
	if not Edge.within(S, 0, 0) then return nil end
	for i = 1, S.outer do S.most = math.max(S.most, math.sqrt(S.x[i] ^ 2 + S.y[i] ^ 2)) end
	S.least = math.max(0, (Edge.near(S, 0, 0)))
	return S
end

local function odd(S, x, y, n)
	local X, Y, P, yes = S.x, S.y, S.prev, false
	for i = 1, n do
		local j = P[i]
		if (Y[i] > y) ~= (Y[j] > y) and x < X[j] + (y - Y[j]) * (X[i] - X[j]) / (Y[i] - Y[j]) then yes = not yes end
	end
	return yes
end
function Edge.within(S, x, y)
	if S.line then return odd(S, x, y, S.outer) end
	return x * x + y * y <= Edge.reach(S, x, y) ^ 2
end
function Edge.free(S, x, y)
	if S.line then return odd(S, x, y, S.n) end
	return Edge.within(S, x, y)
end

local function ray(S, x, y) -- the farthest place of the outer line in that direction
	local l = math.sqrt(x * x + y * y)
	if l == 0 then x, l = 1, 1 end
	x, y = x / l, y / l
	local far = 0
	for i = 1, S.outer do
		local j = S.prev[i]
		local px, py = S.x[j], S.y[j]
		local dx, dy = S.x[i] - px, S.y[i] - py
		local c = x * dy - y * dx
		if c ~= 0 then
			local t, f = (px * dy - py * dx) / c, (px * y - py * x) / c
			if f >= -1e-9 and f <= 1 + 1e-9 and t > far then far = t end
		end
	end
	return far
end

function Edge.reach(S, x, y)
	if S.line then return ray(S, x, y) end
	if x == 0 and y == 0 then return S.r[1] end
	local i = math.floor(math.atan2(y, x) / STEP) % N + 1
	local j = i % N + 1
	local dx, dy = S.x[j] - S.x[i], S.y[j] - S.y[i]
	local l = math.sqrt(x * x + y * y)
	return (S.x[i] * dy - S.y[i] * dx) / ((x * dy - y * dx) / l)
end

function Edge.near(S, x, y)
	local best, bx, by, at = math.huge, 0, 0, 1
	local X, Y, P = S.x, S.y, S.prev
	for i = 1, S.n do
		local ax, ay = X[P[i]], Y[P[i]]
		local cx, cy = X[i], Y[i]
		local dx, dy = cx - ax, cy - ay
		local f = ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)
		if f < 0 then f = 0 elseif f > 1 then f = 1 end
		local qx, qy = ax + dx * f, ay + dy * f
		local d = (x - qx) * (x - qx) + (y - qy) * (y - qy)
		if d < best then best, bx, by, at = d, qx, qy, i end
	end
	best = math.sqrt(best)
	if not Edge.free(S, x, y) then best = -best end
	return best, bx, by, at
end

local function normal(S, i) -- of the wall that ends in corner i, inwards (the corners go round to the left)
	local j = S.prev[i]
	local dx, dy = S.x[i] - S.x[j], S.y[i] - S.y[j]
	local l = math.sqrt(dx * dx + dy * dy)
	return -dy / l, dx / l
end

local TINY = 1e-6
-- of a room of lines: the nearest place that is at least inset inside every wall. It lies inset before a wall, before two at once, or round a corner
local function nearest(S, x, y, inset)
	local nx, ny, c, best, bx, by = {}, {}, {}, math.huge, nil, nil
	local function try(px, py)
		local d = (px - x) ^ 2 + (py - y) ^ 2
		if d < best and Edge.near(S, px, py) >= inset * 0.999 - 0.01 then best, bx, by = d, px, py end
	end
	for i = 1, S.n do
		nx[i], ny[i] = normal(S, i)
		c[i] = nx[i] * S.x[i] + ny[i] * S.y[i] + inset
		local off = c[i] - nx[i] * x - ny[i] * y
		try(x + nx[i] * off, y + ny[i] * off)
		local dx, dy = x - S.x[i], y - S.y[i]
		local l = math.sqrt(dx * dx + dy * dy)
		if l > TINY then try(S.x[i] + dx * inset / l, S.y[i] + dy * inset / l) end
	end
	for i = 1, S.n do
		for j = 1, S.n do
			local det = nx[i] * ny[j] - ny[i] * nx[j]
			if j < i and math.abs(det) > TINY then try((c[i] * ny[j] - ny[i] * c[j]) / det, (nx[i] * c[j] - c[i] * nx[j]) / det) end
			-- before the wall i and round the corner j
			local h = c[i] - nx[i] * S.x[j] - ny[i] * S.y[j]
			local w = inset * inset - h * h
			if w > 0 then
				w = math.sqrt(w)
				for s = -1, 1, 2 do try(S.x[j] + nx[i] * h - ny[i] * w * s, S.y[j] + ny[i] * h + nx[i] * w * s) end
			end
		end
	end
	return bx, by
end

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
	if S.line then
		local nx, ny = nearest(S, x0, y0, inset)
		if nx then return nx, ny end
	end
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
	for i = 1, S.n do
		local j = S.prev[i]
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

function Edge.step(S, ax, ay, bx, by, inset)
	if S.n ~= S.outer and Edge.free(S, ax, ay) then
		for n = 1, 2 do -- (the second wall of a corner)
			local t, nx, ny = Edge.cross(S, ax, ay, bx, by)
			if not t then break end
			local cx, cy = ax + (bx - ax) * t, ay + (by - ay) * t
			local out = (bx - cx) * nx + (by - cy) * ny
			local x, y = Edge.pull(S, bx - nx * out, by - ny * out, inset) -- along the wall he goes on
			if not x then x, y = bx - nx * out, by - ny * out end
			if n == 2 or Edge.cross(S, ax, ay, x, y) then x, y = Edge.pull(S, cx, cy, inset) end
			if not x then x, y = cx, cy end
			if not Edge.cross(S, ax, ay, x, y) then return x, y end
			bx, by = x, y
		end
		local x, y = Edge.pull(S, bx, by, inset)
		if Edge.cross(S, ax, ay, x or bx, y or by) then -- (metres in one step, round more than one corner: he stays where he is)
			x, y = Edge.pull(S, ax, ay, inset)
			return x or ax, y or ay
		end
		return x, y
	end
	return Edge.pull(S, bx, by, inset)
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
-- lines: "~", then the shape's number, the inset, how many lines, for each its corners' number and the corners (three letters a number); then the camera: 0 none, 1 = 72 distances, 2 = from, low, high.
-- A corner that the text has already (the camera's walls are mostly the room's) is its number there from 0 on, in two letters: under 128, so its first letter is 0 or 1. No corner written out
-- begins so: that would be more than 122 m out
local LINES, HALF, NAMED = "~", BASE ^ 3 / 2, 128
function Edge.lines_text(inset, o)
	if type(o) ~= "table" or not (inset >= 0 and inset < LEAST * 10) then return nil end
	local out, ok, known, count = { LINES }, true, {}, 0
	local function one(v) if v >= 0 and v < BASE and v % 1 == 0 then out[#out + 1] = string.char(FROM + v) else ok = false end end
	local function corners(list)
		local t = flat(list)
		if not t then ok = false return end
		one(#t / 2)
		for i = 1, #t, 2 do
			local a, b = math.floor(t[i] * 10 + 0.5) + HALF, math.floor(t[i + 1] * 10 + 0.5) + HALF
			if math.min(a, b) < NAMED * BASE or math.max(a, b) >= 2 * HALF then ok = false return end
			local key = a * 2 * HALF + b
			if known[key] then put(out, known[key])
			else
				if count < NAMED then known[key] = count end
				for _, v in ipairs({ a, b }) do out[#out + 1] = string.char(FROM + math.floor(v / BASE ^ 2), FROM + math.floor(v / BASE) % BASE, FROM + v % BASE) end
			end
			count = count + 1
		end
	end
	one(o.shape or 0)
	put(out, inset)
	one(1 + #(o.holes or {}))
	corners(o.line)
	for _, h in ipairs(o.holes or {}) do corners(h) end
	if not ok then return nil end
	local c = type(o.camera) == "table" and o.camera
	if c and flat(c.low) and flat(c.high) and type(c.from) == "number" and c.from >= 0 and c.from < BASE * BASE then
		one(2) put(out, c.from) corners(c.low) corners(c.high)
	elseif good(o.cam, LEAST, BASE * BASE - 1) then
		one(1) for i = 1, N do put(out, o.cam[i]) end
	else one(0) end
	return ok and table.concat(out) or nil
end
local function lines(s)
	local at, ok, seen = 2, true, {}
	local function take(n)
		local v = 0
		for i = at, at + n - 1 do
			local b = (s:byte(i) or 0) - FROM
			if b < 0 or b >= BASE then ok = false return 0 end
			v = v * BASE + b
		end
		at = at + n
		return v
	end
	local function corners()
		local t = {}
		for _ = 1, take(1) do
			local p = seen[take(2) + 1]
			if (s:byte(at - 2) or 0) - FROM >= NAMED / BASE then
				at = at - 2
				p = { (take(3) - HALF) / 10, (take(3) - HALF) / 10 }
			end
			if not (ok and p) then ok = false return nil end
			seen[#seen + 1] = p
			t[#t + 1], t[#t + 2] = p[1], p[2]
		end
		return flat(t)
	end
	local o = { shape = take(1), inset = take(2), holes = {} }
	local n = take(1)
	o.line = corners()
	for i = 1, n - 1 do o.holes[i] = corners() if not o.holes[i] then return nil end end
	local kind = take(1)
	if kind == 1 then
		o.cam = {}
		for i = 1, N do o.cam[i] = take(2) end
		if not good(o.cam, LEAST, FAR) then return nil end
	elseif kind == 2 then
		o.camera = { from = take(2), low = corners(), high = corners() }
		if not (o.camera.low and o.camera.high) then return nil end
	elseif kind ~= 0 then return nil end
	if not ok or n < 1 or not o.line or at ~= #s + 1 then return nil end
	return o
end
function Edge.read(s)
	if type(s) == "string" and s:sub(1, 1) == LINES then return lines(s) end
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
