-- Two areas of Twilight Town with a passage that KH2 built into both files (doors draft 2026-12-24, way 1; TRIAL). Both grounds stand, as KH2 has them; the picture is the area's in
-- which the camera is, and changes in the middle of the passage, where both look the same. Pure: tests/test_townpass.lua; the glue: sh_town.lua (TownLink, TownOpen), sv_town.lua
-- restore, sv_townload.lua (when it is open), and core/townload.lua for all that is the same for every kind of door.
-- A row of a ground table's `next` (builder/town/passage.py): { to, at = {x, y, z}: the other's middle in this area's axes, line = { x, y, z, nx, ny, wide, deep, low, high }: the
-- passage's middle, the way out, half its width and length, its height; gates = { numbers of body }: what closes it; walls = { faces }: its sides, only for bodies, only while it is open,
-- attack, camera = { numbers of those lists }: what stands across the way there }
--   Pass.check(t) -> true | nil, why       t.next is whole, or there is none
--   Pass.pieces(Town, t, most) -> list     as Town.pieces, but what closes a passage and its sides are pieces of their own at the end, with door = the row's number and
--                                          open = false (stands while the way is closed) | true (only while it is open). No passage: Town.pieces itself
--   Pass.stands(piece, open) -> bool       open = { [row's number] = true }
--   Pass.gone(t, set, open) -> { [number of t[set] ] = true } | nil     the walls across an open way: they do not stand now. set "body" | "attack" | "camera"
--   Pass.to(t, key) -> row, number | nil   the passage to that area
--   Pass.door(row, at, lo, hi) -> door     at = { x, y, z } where the first area's middle stands; lo, hi = the other's box in its own axes (Town.box)
--   Pass.beyond(door, x, y) -> bool        in the other area: behind the passage's middle and within its box
--   Pass.inside(door, x, y, z[, more]) -> bool     in the passage itself: both areas show it ; more = u farther at both ends, where its closing walls stand
--   Pass.fits(a, b) -> bool                two tables' rows about each other: do they say the same distance
--   Pass.along(door, x, y) -> u            on the way from the first area to the second: 0 = the middle, more = on the second's side
--   Pass.share(door, x, y, second) -> 0 .. 0.5     how much the haze of the area behind the passage counts, for an eye in the first area (second: in the second): 0 at the ends and
--                                          beside it, half in the middle, the same from both sides
--   Pass.one(list) -> t                    the grounds of { { t, at, open }, .. } as one table { v, key, body, entries } in the first one's axes: closed walls and sides as they stand
--   Pass.far(door, x, y, z) -> u           to the passage's middle
local Pass = {}

local abs = math.abs
local function numbers(t, n)
	if type(t) ~= "table" or #t ~= n then return false end
	for _, v in ipairs(t) do if type(v) ~= "number" or v ~= v or abs(v) > 32768 then return false end end
	return true
end

function Pass.check(t)
	if t.next == nil then return true end
	if type(t.next) ~= "table" then return nil, "next is no list" end
	for i, r in ipairs(t.next) do
		local bad = "next " .. i .. " is not whole"
		if type(r) ~= "table" or type(r.to) ~= "string" or not numbers(r.at, 3) or not numbers(r.line, 9) or type(r.gates) ~= "table" or #r.gates == 0 or type(r.walls) ~= "table" then return nil, bad end
		local seen = {}
		for _, g in ipairs(r.gates) do
			if type(g) ~= "number" or not t.body[g] or t.body[g][1] ~= "x" or seen[g] then return nil, bad end
			seen[g] = true
		end
		for _, set in ipairs({ "attack", "camera" }) do
			if type(r[set]) ~= "table" then return nil, bad end
			for _, g in ipairs(r[set]) do if type(g) ~= "number" or not (t[set] or {})[g] then return nil, bad end end
		end
		for _, f in ipairs(r.walls) do
			if type(f) ~= "table" or f[1] ~= "w" or not (#f == 10 or #f == 13) then return nil, bad end
			for k = 2, #f do if type(f[k]) ~= "number" or f[k] ~= f[k] or abs(f[k]) > 8192 then return nil, bad end end
		end
	end
	return true
end

function Pass.pieces(Town, t, most)
	if not t.next or #t.next == 0 then return Town.pieces(t, most) end
	local shut, body = {}, {}
	for _, r in ipairs(t.next) do for _, g in ipairs(r.gates) do shut[g] = true end end
	for i, f in ipairs(t.body) do if not shut[i] then body[#body + 1] = f end end
	local out = Town.pieces({ body = body }, most)
	local function add(faces, door, open)
		if #faces == 0 then return end
		for _, p in ipairs(Town.pieces({ body = faces }, most)) do
			p.door, p.open = door, open
			out[#out + 1] = p
		end
	end
	for i, r in ipairs(t.next) do
		local g = {}
		for k, n in ipairs(r.gates) do g[k] = t.body[n] end
		add(g, i, false)
		add(r.walls, i, true)
	end
	return out
end

function Pass.stands(p, open) return p.door == nil or p.open == (open ~= nil and open[p.door] == true) end

function Pass.gone(t, set, open)
	local out = nil
	for i, r in ipairs(t.next or {}) do
		if open and open[i] then
			for _, g in ipairs(r[set == "body" and "gates" or set] or {}) do
				out = out or {}
				out[g] = true
			end
		end
	end
	return out
end

function Pass.to(t, key)
	for i, r in ipairs(t.next or {}) do if r.to == key then return r, i end end
	return nil
end

function Pass.door(r, at, lo, hi)
	local l = r.line
	return { x = at[1] + l[1], y = at[2] + l[2], z = at[3] + l[3], nx = l[4], ny = l[5], wide = l[6], deep = l[7], low = l[8], high = l[9],
		x1 = at[1] + r.at[1] + lo[1], y1 = at[2] + r.at[2] + lo[2], x2 = at[1] + r.at[1] + hi[1], y2 = at[2] + r.at[2] + hi[2] }
end

function Pass.beyond(d, x, y)
	return (x - d.x) * d.nx + (y - d.y) * d.ny > 0 and x >= d.x1 and x <= d.x2 and y >= d.y1 and y <= d.y2
end

local OVER = 8 -- u under its ground: somebody who stands on it is in it
function Pass.inside(d, x, y, z, more)
	local px, py, pz = x - d.x, y - d.y, z - d.z
	return abs(px * d.nx + py * d.ny) <= d.deep + (more or 0) and abs(py * d.nx - px * d.ny) <= d.wide and pz >= d.low - OVER and pz <= d.high
end

function Pass.along(d, x, y) return (x - d.x) * d.nx + (y - d.y) * d.ny end

local SIDE = 50 -- u beside the passage until nothing of it counts any more: no jump (ours)
function Pass.share(d, x, y, second)
	local px, py = x - d.x, y - d.y
	local s = 0.5 + (px * d.nx + py * d.ny) / (2 * d.deep)
	s = math.max(0, math.min(1, s))
	if second then s = 1 - s end
	return math.min(s, 0.5) * math.max(0, math.min(1, 1 - (abs(py * d.nx - px * d.ny) - d.wide) / SIDE))
end

function Pass.fits(a, b)
	for i = 1, 3 do if abs(a.at[i] + b.at[i]) > 0.01 then return false end end
	return true
end

function Pass.one(list)
	local o, out = list[1].at, { v = 1, key = list[1].t.key, body = {}, entries = {} }
	for _, l in ipairs(list) do
		local by, gone = { l.at[1] - o[1], l.at[2] - o[2], l.at[3] - o[3] }, Pass.gone(l.t, "body", l.open) or {}
		local function add(f)
			local g = { f[1] }
			for k = 2, #f do g[k] = f[k] + by[(k - 2) % 3 + 1] end
			out.body[#out.body + 1] = g
		end
		for i, f in ipairs(l.t.body) do if not gone[i] then add(f) end end
		for i, r in ipairs(l.t.next or {}) do if l.open and l.open[i] then for _, f in ipairs(r.walls) do add(f) end end end
		for _, e in ipairs(l.t.entries) do out.entries[#out.entries + 1] = { e[1], e[2] + by[1], e[3] + by[2], e[4] + by[3], e[5] } end
	end
	return out
end

function Pass.far(d, x, y, z)
	local a, b, c = x - d.x, y - d.y, z - d.z
	return math.sqrt(a * a + b * b + c * c)
end

return Pass
