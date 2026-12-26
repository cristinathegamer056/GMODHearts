-- The figures' shadows on Twilight Town's ground (D-TOWN-12): which ground, whose, how often. Pure: no GMod globals (tests/test_townshadow.lua). The silhouettes
-- and how dark they are: core/arenashadow.lua; drawn by cl_townshadow.lua.
-- KH2 lays a figure's silhouette, seen from straight above, on the pieces of the street that take one and are of his level, one more or one less (builder/town/
-- picture.py shade): so who stands beside a bench or the stage has none on top of it, and who stands on the stage has none on the street beside it.
--   T.ground(faces) -> G | nil        faces = gen/town_<key>_pic.lua shade.faces; broken ones are left out, nil = none is left
--   T.floor(G, x, y, z) -> z | nil    the ground under his feet: the highest that is not more than STEP over them. nil: none that takes shadows
--   T.lay(G, x, y, half, low, high, level, q, g, out, n) -> n      the ground inside the square round (x, y) and between the two heights, cut to it, in triangles: six
--                                     numbers a corner into out, from n + 1 on: x, y, z, u, v, g. q = the picture's place { u, v, w } on its page; the way round is
--                                     core/arena.lua patch's. No table is made
--   T.lay(.., n, by)                  by = { x, y, z, nx, ny, most }: only what lies at nx x + ny y <= most, moved by x, y, z: of two areas each its part (cl_townshadow.lua)
--   T.seen(ex, ey, ez, fx, fy, fz, x, y, z, r) -> bool            can a ball of the radius r round x, y, z be on the screen; e = the eye, f = where it looks
--   T.pick(list) -> list              list = { { d = u from the eye, thing = not a figure }, .. }: figures first, the nearest first, MOST at the most (changed in place)
--   T.due(list, now) -> n             marks with .due those whose silhouette is to be made anew now (.made = when it was | nil, .still = he does not move): the
--                                     nearest each picture, the others less often, DRAWS at the most: the most overdue first, OLD places for those who wait longest. A silhouette in between goes along with him
local T = {}
T.PLACE = 32 -- builder/gmod/towndata.py
T.LIFT = 0.1 -- u over the ground: over its patches KH2 has 0.2 (DATA), so what lies under a patch gets none through it
T.STEP = 10 -- u (ours): a player without the build stands 4 u under the street (core/town.lua FLOOR)
T.CELL = 128 -- u: the squares the faces are sorted into
T.MOST, T.DRAWS, T.OLD = 32, 12, 3 -- shadows on a screen; silhouettes made in one picture; of these for the longest waiting (without them a far one waited 0.28 s beside 12 near ones, now 0.13 at the most) (ours: 0.11 ms of the processor each, measured in the arena)
T.NEAR, T.MID = 300, 500 -- u: up to here each picture, 30 times a second; farther 15 times. Who does not move: once a second
T.WIDE = math.cos(math.rad(65)) -- half of the widest screen from corner to corner (GMod's widest view is 100 degrees, on 16:9 124 from corner to corner)

local KEY = 65536
local function fine(v) return type(v) == "number" and v == v and math.abs(v) < 1e6 end

function T.ground(faces)
	local G, n = { tri = {}, at = {}, seen = {}, stamp = 0 }, 0
	for _, f in ipairs(type(faces) == "table" and faces or {}) do
		local good = type(f) == "table" and #f == 10
		for i = 1, good and 10 or 0 do good = good and fine(f[i]) end
		local t = { level = good and f[1] }
		for i = 2, good and 10 or 0 do t[i - 1] = f[i] / T.PLACE end
		local wide = good and (t[4] - t[1]) * (t[8] - t[2]) - (t[5] - t[2]) * (t[7] - t[1]) or 0
		if wide ~= 0 then
			n = n + 1
			G.tri[n], G.seen[n] = t, 0
			t.px, t.py = ((t[6] - t[3]) * (t[8] - t[2]) - (t[9] - t[3]) * (t[5] - t[2])) / wide, ((t[9] - t[3]) * (t[4] - t[1]) - (t[6] - t[3]) * (t[7] - t[1])) / wide
			t.side = wide > 0 and 1 or -1
			t.lo, t.hi = math.min(t[3], t[6], t[9]), math.max(t[3], t[6], t[9])
			local x0, x1, y0, y1 = math.min(t[1], t[4], t[7]), math.max(t[1], t[4], t[7]), math.min(t[2], t[5], t[8]), math.max(t[2], t[5], t[8])
			for i = math.floor(x0 / T.CELL), math.floor(x1 / T.CELL) do
				for j = math.floor(y0 / T.CELL), math.floor(y1 / T.CELL) do
					local k = i * KEY + j
					G.at[k] = G.at[k] or {}
					table.insert(G.at[k], n)
				end
			end
		end
	end
	return n > 0 and G or nil
end

local EDGE = 1e-3 -- u
local function inside(t, x, y)
	for a = 1, 7, 3 do
		local b = a == 7 and 1 or a + 3
		local dx, dy = t[b] - t[a], t[b + 1] - t[a + 1]
		if (dx * (y - t[a + 1]) - dy * (x - t[a])) * t.side < -EDGE * (math.abs(dx) + math.abs(dy)) then return false end
	end
	return true
end

function T.floor(G, x, y, z)
	local best
	local cell = G.at[math.floor(x / T.CELL) * KEY + math.floor(y / T.CELL)]
	for i = 1, cell and #cell or 0 do
		local t = G.tri[cell[i]]
		local h = t[3] + t.px * (x - t[1]) + t.py * (y - t[2])
		if h <= z + T.STEP and (not best or h > best) and inside(t, x, y) then best = h end
	end
	return best
end

-- what of a polygon lies on one side: k = 1 x, 2 y; way 1: over at, -1: under it. Two lists of numbers, used in turn
local A, B, C = {}, {}, {}
local function cut(p, q, n, k, way, at)
	local m = 0
	local a = 3 * n - 3
	local da = (p[a + k] - at) * way
	for i = 0, n - 1 do
		local b = 3 * i
		local db = (p[b + k] - at) * way
		if da > 0 and db < 0 or da < 0 and db > 0 then
			local s = da / (da - db)
			q[m + 1], q[m + 2], q[m + 3] = p[a + 1] + (p[b + 1] - p[a + 1]) * s, p[a + 2] + (p[b + 2] - p[a + 2]) * s, p[a + 3] + (p[b + 3] - p[a + 3]) * s
			q[m + k] = at
			m = m + 3
		end
		if db >= 0 then
			q[m + 1], q[m + 2], q[m + 3] = p[b + 1], p[b + 2], p[b + 3]
			m = m + 3
		end
		a, da = b, db
	end
	return m / 3
end

local function part(p, q, n, nx, ny, most) -- as cut, along any line seen from above
	local m = 0
	local a = 3 * n - 3
	local da = most - nx * p[a + 1] - ny * p[a + 2]
	for i = 0, n - 1 do
		local b = 3 * i
		local db = most - nx * p[b + 1] - ny * p[b + 2]
		if da > 0 and db < 0 or da < 0 and db > 0 then
			local s = da / (da - db)
			for k = 1, 3 do q[m + k] = p[a + k] + (p[b + k] - p[a + k]) * s end
			m = m + 3
		end
		if db >= 0 then
			q[m + 1], q[m + 2], q[m + 3] = p[b + 1], p[b + 2], p[b + 3]
			m = m + 3
		end
		a, da = b, db
	end
	return m / 3
end

function T.lay(G, x, y, half, low, high, level, q, g, out, n, by)
	G.stamp = G.stamp + 1
	local x0, x1, y0, y1, k = x - half, x + half, y - half, y + half, 1 / (2 * half)
	local P, bx, by_, bz = by and C or A, by and by[1] or 0, by and by[2] or 0, by and by[3] or 0
	local function put(a)
		out[n + 1], out[n + 2], out[n + 3], out[n + 6] = P[a + 1] + bx, P[a + 2] + by_, P[a + 3] + bz + T.LIFT, g
		out[n + 4], out[n + 5] = q.u + (y1 - P[a + 2]) * k * q.w, q.v + (x1 - P[a + 1]) * k * q.w
		n = n + 6
	end
	for i = math.floor(x0 / T.CELL), math.floor(x1 / T.CELL) do
		for j = math.floor(y0 / T.CELL), math.floor(y1 / T.CELL) do
			local cell = G.at[i * KEY + j]
			for c = 1, cell and #cell or 0 do
				local id = cell[c]
				local t = G.tri[id]
				if G.seen[id] ~= G.stamp then
					G.seen[id] = G.stamp
					if t.lo <= high and t.hi >= low and math.abs(t.level - level) <= 1 then
						for a = 1, 9 do A[a] = t[a] end
						local m = cut(A, B, 3, 1, 1, x0)
						if m > 0 then m = cut(B, A, m, 1, -1, x1) end
						if m > 0 then m = cut(A, B, m, 2, 1, y0) end
						if m > 0 then m = cut(B, A, m, 2, -1, y1) end
						if by and m > 0 then m = part(A, C, m, by[4], by[5], by[6]) end
						for a = 1, m - 2 do put(0) put(3 * a) put(3 * a + 3) end
					end
				end
			end
		end
	end
	return n
end

local SIN = math.sqrt(1 - T.WIDE ^ 2)
function T.seen(ex, ey, ez, fx, fy, fz, x, y, z, r)
	x, y, z = x - ex, y - ey, z - ez
	local on = x * fx + y * fy + z * fz
	local off = math.sqrt(math.max(x * x + y * y + z * z - on * on, 0))
	return off * T.WIDE - on * SIN <= r -- how far beside the cone of the screen
end

local function first(a, b)
	if a.thing ~= b.thing then return b.thing == true end
	return a.d < b.d
end
function T.pick(list)
	table.sort(list, first)
	for i = #list, T.MOST + 1, -1 do list[i] = nil end
	return list
end

local function wait(p) return p.still and 1 or p.d <= T.NEAR and 0 or p.d <= T.MID and 1 / 30 or 1 / 15 end
local queue = {}
local function later(a, b)
	if a.late ~= b.late then return a.late > b.late end
	return a.d < b.d
end
function T.due(list, now)
	local n = 0
	for _, p in ipairs(list) do
		local w = wait(p)
		local age = p.made and now - p.made or math.huge
		p.due, p.age, p.late = false, age, age / math.max(w, 1 / 240)
		if age >= w - 1 / 1000 then n = n + 1 queue[n] = p end
	end
	for i = #queue, n + 1, -1 do queue[i] = nil end
	if n <= T.DRAWS then
		for i = 1, n do queue[i].due = true end
		return n
	end
	table.sort(queue, later)
	for i = 1, T.DRAWS - T.OLD do queue[i].due = true end
	for _ = 1, T.OLD do
		local oldest
		for i = T.DRAWS - T.OLD + 1, n do
			local p = queue[i]
			if not p.due and (not oldest or p.age > oldest.age) then oldest = p end
		end
		oldest.due = true
	end
	return T.DRAWS
end

return T
