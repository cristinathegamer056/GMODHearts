-- Twilight Town's walkable rectangles for NextBots (the map file is empty, so Garry's Mod has no navmesh of it), made from the ground's table
-- (gen/town_<key>.lua, core/town.lua). Pure: no GMod globals (tests/test_townnav.lua). Lengths in GMod units, places in the area's own axes.
--   TownNav.areas(t[, rest]) -> areas, links[, why]
--       areas  { { x0, y0, x1, y1, z00, z10, z01, z11 }, .. }   z10 = the height at x1, y0
--       links  { { i, j, side }, .. }   from i one can walk to j, over i's side 0 -y, 1 +x, 2 +y, 3 -x (GMod's NavDir); j's way back is a link of its own
--       rest() is called after every little piece of work (sv_townnav.lua lets the server's tick go on there)
--       why = there are none, and that is wrong
-- How: from KH2's entries over squares of 25 u (the step of Garry's Mod's own navmesh). A square counts when a player's hull can stand on nine places of
-- it, 12.5 u apart (the hulls overlap: no wall fits between them), with no step between them that is higher than he can climb. So what nobody can walk to
-- (roofs, behind the closed exits, a ledge one has to jump up to) has none. Squares that lie on one plane are joined.
-- Every number here is ours or Garry's Mod's, none is KH2's.
local TownNav = {}

TownNav.SQUARE = 25 -- u: PUBLIC, Source's GenerationStepSize
TownNav.MOST = 60000 -- squares; more = a broken table (ours)
local GAP = TownNav.SQUARE / 2
local HALF = 15.9 -- u: half a player's width (PUBLIC, 32 u), a hair less: one may touch a wall
local TALL = 72 -- u: PUBLIC, a player's height
local CLIMB = 18.05 -- u: PUBLIC, sv_stepsize 18, and a NextBot's step
local FLOOR = 0.7 -- PUBLIC: a floor's normal
local FLAT = 3 -- u that a place may lie off its rectangle's plane (ours; a NextBot walks on the real ground)
local WIDEST = 50 -- squares: PUBLIC, nav_area_max_size
local BLOCK = 128 -- u: the triangles are sorted into such squares (ours)
local SEEK, DEEP = 4, 40 -- places round an entry, u over or under it, where its first square is looked for (ours)
local WIDTH = 65536
local DX, DY = { 0, 1, 0, -1 }, { -1, 0, 1, 0 } -- side + 1

local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt
local function nothing() end
local function id(i, j) return i * WIDTH + j end

-- ---- the triangles, by the hulls that can touch them
local function soup(body, rest)
	local blocks = {}
	for _, f in ipairs(body) do
		for c = 5, #f - 5, 3 do
			local ax, ay, az, bx, by, bz, cx, cy, cz = f[2], f[3], f[4], f[c], f[c + 1], f[c + 2], f[c + 3], f[c + 4], f[c + 5]
			local ux, uy, uz, vx, vy, vz = bx - ax, by - ay, bz - az, cx - ax, cy - ay, cz - az
			local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
			local l = sqrt(nx * nx + ny * ny + nz * nz)
			if l > 1e-6 then
				nx, ny, nz = nx / l, ny / l, nz / l
				local t = { ax, ay, az, bx, by, bz, cx, cy, cz, nx, ny, nz, floor = nz >= FLOOR, lift = 0,
					x0 = min(ax, bx, cx), y0 = min(ay, by, cy), z0 = min(az, bz, cz), x1 = max(ax, bx, cx), y1 = max(ay, by, cy), z1 = max(az, bz, cz) }
				if t.floor then t.lift = HALF * (abs(nx) + abs(ny)) / nz end -- a slope rises under the hull's edge
				for i = floor((t.x0 - 16) / BLOCK), floor((t.x1 + 16) / BLOCK) do
					for j = floor((t.y0 - 16) / BLOCK), floor((t.y1 + 16) / BLOCK) do
						local k = id(i, j)
						local b = blocks[k]
						if not b then b = {}; blocks[k] = b end
						b[#b + 1] = t
					end
					rest()
				end
			end
		end
	end
	return blocks
end

local function height(t, x, y) -- of a floor's triangle at x, y | nil
	if x < t.x0 - 0.01 or x > t.x1 + 0.01 or y < t.y0 - 0.01 or y > t.y1 + 0.01 then return nil end
	for k = 1, 7, 3 do -- counterclockwise from above
		local m = k == 7 and 1 or k + 3
		local ex, ey = t[m] - t[k], t[m + 1] - t[k + 1]
		if ex * (y - t[k + 1]) - ey * (x - t[k]) < -0.01 * (abs(ex) + abs(ey)) then return nil end
	end
	return t[3] - (t[10] * (x - t[1]) + t[11] * (y - t[2])) / t[12]
end

local function split(ax, ay, az, t, x, y, z, h, tall) -- does the axis part the triangle and the box (middle x, y, z; half h, h, tall)?
	local a = ax * (t[1] - x) + ay * (t[2] - y) + az * (t[3] - z)
	local b = ax * (t[4] - x) + ay * (t[5] - y) + az * (t[6] - z)
	local c = ax * (t[7] - x) + ay * (t[8] - y) + az * (t[9] - z)
	local r = h * (abs(ax) + abs(ay)) + tall * abs(az)
	return min(a, b, c) > r or max(a, b, c) < -r
end
local function blocked(t, x, y, z) -- is the triangle in the way of a hull that stands at x, y, z? What is no higher than a step is none
	local lo, hi = z + CLIMB + t.lift, z + TALL
	if t.z1 <= lo or t.z0 >= hi or t.x0 >= x + HALF or t.x1 <= x - HALF or t.y0 >= y + HALF or t.y1 <= y - HALF then return false end
	local mid, tall = (lo + hi) / 2, (hi - lo) / 2
	if tall <= 0 or split(t[10], t[11], t[12], t, x, y, mid, HALF, tall) then return false end
	for k = 1, 7, 3 do
		local m = k == 7 and 1 or k + 3
		local ex, ey, ez = t[m] - t[k], t[m + 1] - t[k + 1], t[m + 2] - t[k + 2]
		if split(0, -ez, ey, t, x, y, mid, HALF, tall) or split(ez, 0, -ex, t, x, y, mid, HALF, tall) or split(-ey, ex, 0, t, x, y, mid, HALF, tall) then return false end
	end
	return true
end

-- ---- where one can stand: places { i, j, z, x, y }, GAP apart; the same place is always the same table
local function places(blocks, rest)
	local known = {}
	local function look(i, j)
		local out, x, y = {}, i * GAP, j * GAP
		local tris = blocks[id(floor(x / BLOCK), floor(y / BLOCK))]
		if not tris then return out end
		local zs = {}
		for _, t in ipairs(tris) do
			local z = t.floor and height(t, x, y)
			if z then zs[#zs + 1] = z end
		end
		table.sort(zs)
		for n, z in ipairs(zs) do
			if not zs[n + 1] or zs[n + 1] - z > CLIMB then -- what lies less than a step over it is the ground
				local free = true
				for _, t in ipairs(tris) do
					if blocked(t, x, y, z) then free = false; break end
				end
				if free then out[#out + 1] = { i = i, j = j, z = z, x = x, y = y } end
			end
		end
		return out
	end
	return function(i, j)
		local k = id(i, j)
		local p = known[k]
		if not p then p = look(i, j); known[k] = p; rest() end
		return p
	end
end

-- ---- squares { [0] = the middle place, its corners a (-x -y), b (+x -y), c (-x +y), d (+x +y), the middles of its sides e[1..4], next[1..4] }
local function squares(at)
	local function step(p, di, dj)
		if not p then return nil end
		local best, how
		for _, q in ipairs(at(p.i + di, p.j + dj)) do
			local d = abs(q.z - p.z)
			if d <= CLIMB and (not how or d < how) then best, how = q, d end
		end
		return best
	end
	return function(m) -- the square round this place | nil
		if m.square ~= nil then return m.square or nil end
		m.square = false
		local e = {}
		for s = 1, 4 do
			e[s] = step(m, DX[s], DY[s])
			if not e[s] then return nil end
		end
		local a, b, c, d = step(e[1], -1, 0), step(e[1], 1, 0), step(e[3], -1, 0), step(e[3], 1, 0)
		if not (a and b and c and d) or step(e[4], 0, -1) ~= a or step(e[2], 0, -1) ~= b or step(e[4], 0, 1) ~= c or step(e[2], 0, 1) ~= d then return nil end
		m.square = { [0] = m, a = a, b = b, c = c, d = d, e = e, next = {} }
		return m.square
	end, step
end

local function reached(t, at, rest) -- every square one can walk to from the entries, the nearest first | nil, why
	local square, step = squares(at)
	local list = {}
	local function add(q)
		if not q.listed then q.listed = true; list[#list + 1] = q end
	end
	for _, e in ipairs(t.entries) do
		local i, j = floor(e[2] / TownNav.SQUARE) * 2 + 1, floor(e[3] / TownNav.SQUARE) * 2 + 1
		local best, how
		for di = -SEEK, SEEK, 2 do
			for dj = -SEEK, SEEK, 2 do
				for _, p in ipairs(at(i + di, j + dj)) do
					local d = (p.x - e[2]) ^ 2 + (p.y - e[3]) ^ 2 + (p.z - e[4]) ^ 2
					if abs(p.z - e[4]) < DEEP and (not how or d < how) and square(p) then best, how = p, d end
				end
			end
		end
		if best then add(best.square) end
	end
	local n = 1
	while list[n] do
		if #list > TownNav.MOST then return nil, "far too much ground" end
		local q = list[n]
		for s = 1, 4 do
			local p = step(q.e[s], DX[s], DY[s])
			local o = p and square(p)
			if o and o.e[(s + 1) % 4 + 1] == q.e[s] then -- they share the whole side
				local same
				if s == 1 then same = o.c == q.a and o.d == q.b elseif s == 2 then same = o.a == q.b and o.c == q.d
				elseif s == 3 then same = o.a == q.c and o.b == q.d else same = o.b == q.a and o.d == q.c end
				if same then q.next[s] = o; add(o) end
			end
		end
		n = n + 1
		rest()
	end
	return list
end

-- ---- rectangles: from each square that is left, one row at a time to all four sides
local BACK = { false, true, true, false } -- a new row's squares are put at the end of the two sides beside it (true) or at their beginning
local function grow(q, me)
	local w = TownNav.SQUARE
	local kx, ky = (q.b.z - q.a.z + q.d.z - q.c.z) / (2 * w), (q.c.z - q.a.z + q.d.z - q.b.z) / (2 * w)
	local x, y, z = q[0].x, q[0].y, (q.a.z + q.b.z + q.c.z + q.d.z) / 4
	local function flat(p) return abs(z + kx * (p.x - x) + ky * (p.y - y) - p.z) <= FLAT end
	local rim = { { q }, { q }, { q }, { q } } -- the squares along each side, in the order of x or y
	q.area = me
	local open, some = { true, true, true, true }, true
	while some do
		some = false
		for s = 1, 4 do
			local row, along = {}, s % 2 == 1 and 2 or 3 -- the row's own way: +x or +y
			open[s] = open[s] and #rim[s % 4 + 1] < WIDEST
			if open[s] then
				for n, o in ipairs(rim[s]) do
					local r = o.next[s]
					if not r or r.area or (n > 1 and row[n - 1].next[along] ~= r) or not (flat(r[0]) and flat(r.a) and flat(r.b) and flat(r.c) and flat(r.d)) then
						open[s] = false
						break
					end
					row[n] = r
				end
			end
			if open[s] then
				some = true
				for _, r in ipairs(row) do r.area = me end
				rim[s] = row
				local first, last = along == 2 and 4 or 1, along == 2 and 2 or 3
				local place = function(list) return BACK[s] and #list + 1 or 1 end
				table.insert(rim[first], place(rim[first]), row[1])
				table.insert(rim[last], place(rim[last]), row[#row])
			end
		end
	end
	local a, b, c, d = rim[1][1].a, rim[1][#rim[1]].b, rim[3][1].c, rim[3][#rim[3]].d
	return { a.x, a.y, d.x, d.y, a.z, b.z, c.z, d.z }
end

function TownNav.areas(t, rest)
	rest = rest or nothing
	local list, why = reached(t, places(soup(t.body, rest), rest), rest)
	if not list then return {}, {}, why end
	local areas, links, has = {}, {}, {}
	for _, q in ipairs(list) do
		if not q.area then
			areas[#areas + 1] = grow(q, #areas + 1)
			rest()
		end
	end
	for _, q in ipairs(list) do
		for s = 1, 4 do
			local o = q.next[s]
			local k = o and o.area ~= q.area and id(q.area, o.area)
			if k and not has[k] then
				has[k] = true
				links[#links + 1] = { q.area, o.area, s - 1 }
			end
		end
		rest()
	end
	return areas, links
end

return TownNav
