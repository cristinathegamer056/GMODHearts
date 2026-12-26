-- Twilight Town's rules: which areas there are, whether a table of ground is whole, the ground cut into pieces, rays through it, places to stand
-- (plan 2026-12-24, Task 5). Pure: no GMod globals (tests/test_town.lua). Server and client work from their OWN table (gen/town_<key>.lua, made
-- from the player's KH2, never sent) and must come to the same pieces, so nothing in here depends on the realm.
-- A table's fields: builder/town/bake.py. Lengths in GMod units, places in the area's own axes. A face = { kind, x, y, z, .. }, 3 or 4 corners,
-- counterclockwise from its open side; kinds g ground, w wall, s stair step, x closes an exit, l low thing (D-TOWN-1). A camera face has its flags in
-- place of the kind, a light face the number of its colour (a build of before 2026-12-24: flags and group).
--   Town.find(name[, rows]) -> n | nil     the row of Town.AREAS a developer means: its id, its name, KH2's number of it, or a beginning that only one has
--   Town.DOORS                             doors of ours, opened by a button
--   Town.rel(key) -> "kh2sora/gen/town_<key>.lua"
--   Town.check(t, key) -> true | nil, why     key: the ground asked for (without: any)
--   Town.pieces(t, most) -> { { at = {x, y, z}, lo, hi, faces }, .. }     the body faces, at most `most` to a piece; at = whole units, all else from there
--   Town.triangles(faces) -> { { x, y, z }, .. }                          three to a triangle, for PhysicsFromMesh
--   Town.soup(t, set) -> soup         set "body" | "attack" | "camera" | "light"
--   Town.grid(soup, size) -> soup     the same one, with its triangles sorted into upright squares: a ray then asks only those it crosses. Same answers
--   Town.ray(soup, x, y, z, dx, dy, dz, front) -> t 0..1, kind, nx, ny, nz | nil      the first face on the way, from either side. front: only faces met
--                                     from their open side, as KH2's own line (EXE)
--   Town.box(t) -> lo, hi             of the body faces
--   Town.spots(t, n) -> { { x, y, z, yaw }, .. }      n places: KH2's entries, one of each way in first, then places beside them where a body has room.
--                                     Fewer than n: they repeat. None at all: the entries as they are
--   Town.pick(spots, taken, from, free) -> spot | nil, is it free    the first (with from: the nearest) that nobody of taken stands on; free(spot) = false: not that one.
--                                     All taken: the one farthest from everybody
--   Town.reaches(f, lo, hi) -> bool   does a body face reach into that box
--   Town.fell(lo, hi, x, y, z) -> bool                 under the area or far beside it
--   Town.tool(name, button, picked) -> bool          may a tool of Garry's Mod be used with the ground under its beam. button 1 left, 2 right, 3 reload; picked = how
--                                     many things it has already picked. As on a map's own ground: things may be placed on it and tied to it; what would move,
--                                     remove, copy, colour or change the ground itself may not
--   Town.sweeps(name, button) -> bool                 does this click take away all that is tied to the thing under the beam (the remover's right click), so
--                                     also ground of ours, which GMod does not leave out as it does a map's own
--   Town.tag(key, hash) -> "<key>:<hash>"            one ground
--   Town.word({ [key] = hash }) -> his word           what a player's PC says it has (his ConVar kh2sora_town_has; such a one holds about 255 letters, 32 tags would be 445): the Sandlot's
--                                     days as tags, a space between, then "+" and six letters for each other ground: its number and 20 bits of its hash. "none"
--   Town.plain(his, servers) -> bool                  does he stand on the map's plain floor: his list has not the server's ground (another version, none, no word
--                                     from him yet), or the server has none itself (servers = nil)
--   Town.no_day(day, o) -> why | nil                 may that day be chosen now: o = { here = this map, on = the switch, days = "0 1": those the server's
--                                     build has (KH2Sora.TownArea's row counts them from 0), fight }. The same words in the menu and in the chat
--   Town.whole(t, part, rest) -> t | nil, why        a picture's table (gen/town_<key>_pic.lua) that comes in parts (builder/gmod/towndata.py PART), made whole: part(i) -> the
--                                     table of the file town_<key>_pic_<i>.lua | nil ; rest() after each: reading a large file at once is a hitch. In one piece: as it is
--   Town.film(list) -> its length | nil                a picture with frames, {{material, GFR}, ..}: how long one round takes; nil: the list is broken
--   Town.frame(list, long, gfr) -> i                   which of them is there at that moment: each stays its time, then the first again (EXE)
--   Town.no_ground(dedicated) -> line                 for the owner: this build has no ground
local Town = {}

Town.MAP = "gm_twilight_town"
Town.HOME = 1 -- the row that always stands, and where everybody begins; the others: core/townload.lua, kh2sora_feature_townareas
Town.FLOOR = -4 -- u: top of the map's own plain floor (map/gm_twilight_town.vmf); the area's height 0 stands over it
Town.MOST = 107 -- faces to a piece: the trial's; not measured yet beside 50 and 25 (Task 1, speed)
Town.FAR = 8192 -- u from its middle: no area's face lies farther (the builder's own limit, builder/town/ground.py)
Town.SEEN = 32768 -- u: its picture goes on far behind its walls; no map is wider
-- a new area = a new row (and one in builder/town/areas.py); at = where its middle stands on the map, whole units
-- by = in its place: the id of a row above, with which it shares a passage; the place comes from the player's own tables. part = KH2's doors lead only between rows of the same part
Town.AREAS = {
	{ id = "sandlot", name = "Sandlot", at = { 0, 0, 0 }, days = { "tt04", "tt05" } },
	-- Beside the map's plain floor, no two in each other, each so high that its lowest face lies over height 0: whoever falls out is caught (UNDER) long before the map's bottom at -512.
	-- All numbers ours. Between them KH2's fade (core/townload.lua); one with `by` is walked into (core/townpass.lua). On the player's own tables: tools/town/walkdoors.py
	{ id = "alley", name = "Back Alley", at = { 0, 8000, 500 }, days = { "tt03" } },
	{ id = "usual", name = "Usual Spot", by = "alley", days = { "tt02" } },
	{ id = "common", name = "Tram Common", at = { -9000, 1000, 800 }, days = { "tt07" } },
	{ id = "woods", name = "Woods", by = "common", days = { "tt13" } },
	{ id = "mansion", name = "Old Mansion", at = { -9000, -8000, 300 }, days = { "tt14" } },
	{ id = "heights", name = "Station Heights", at = { -9000, 9000, 600 }, days = { "tt06" } },
	{ id = "plaza", name = "Station Plaza", by = "heights", days = { "tt08" } },
	{ id = "central", name = "Central Station", at = { 7000, 9000, 600 }, days = { "tt09" } },
	{ id = "concourse", name = "Underground Concourse", at = { 0, -8000, 300 }, days = { "tt37" } },
	{ id = "tunnelway", name = "Tunnelway", at = { 9000, -8000, 100 }, days = { "tt36" } },
	{ id = "terrace", name = "Sunset Terrace", at = { 9000, -1000, 100 }, days = { "tt10" } },
	{ id = "sunset", name = "Sunset Station", by = "terrace", days = { "tt11" } },
	{ id = "hill", name = "Sunset Hill", by = "terrace", days = { "tt12" } },
	-- the Old Mansion's rooms, a row along the map's south wall
	{ id = "foyer", name = "Mansion Foyer", at = { -12250, -14000, 100 }, days = { "tt15" } },
	{ id = "dining", name = "Mansion Dining Room", at = { -8750, -14000, 100 }, days = { "tt16" } },
	{ id = "library", name = "Mansion Library", at = { -5250, -14000, 200 }, days = { "tt17" } },
	{ id = "white", name = "White Room", at = { -1750, -14000, 100 }, days = { "tt18" } },
	{ id = "computer", name = "Mansion Computer Room", at = { 1750, -14000, 100 }, days = { "tt21" } },
	{ id = "basement", name = "Mansion Basement Hall", at = { 5250, -14000, 100 }, days = { "tt19" } },
	{ id = "corridor", name = "Mansion Basement Corridor", at = { 8750, -14000, 100 }, days = { "tt22" } },
	{ id = "pod", name = "Mansion Pod Room", at = { 12250, -14000, 100 }, days = { "tt23" } },
	-- the Mysterious Tower, from its foot to its top, along the north wall. music: a pair of its own (core/music.lua)
	{ id = "tower", name = "Tower", at = { -13800, 14000, 300 }, days = { "tt25" }, music = "mt" },
	{ id = "entryway", name = "Tower Entryway", at = { -10800, 14000, 100 }, days = { "tt26" }, music = "mt" },
	{ id = "stairs1", name = "Tower Wayward Stairs, first flight", at = { -7400, 14000, 500 }, days = { "tt31" }, music = "mt" },
	{ id = "star", name = "Tower Star Chamber", at = { -4000, 14000, 100 }, days = { "tt29" }, music = "mt" },
	{ id = "stairs2", name = "Tower Wayward Stairs, second flight", at = { -600, 14000, 500 }, days = { "tt38" }, music = "mt" },
	{ id = "moon", name = "Tower Moon Chamber", at = { 3000, 14000, 100 }, days = { "tt30" }, music = "mt" },
	{ id = "stairs3", name = "Tower Wayward Stairs, third flight", at = { 6600, 14000, 500 }, days = { "tt39" }, music = "mt" },
	{ id = "loft", name = "Tower Sorcerer's Loft", at = { 10000, 14000, 100 }, days = { "tt27" }, music = "mt" },
	{ id = "wardrobe", name = "Tower Wardrobe", at = { 12800, 14000, 100 }, days = { "tt28" }, music = "mt" },
	-- KH2 has it for scenes alone, and its file has it 2,000 u beside its own middle: the room itself stands at 14600, -14000, the last of the south wall. Its door in the town: Town.DOORS
	{ id = "roxas", name = "Roxas's Room", at = { 13200, -12560, 100 }, days = { "tt01" } },
}
-- Doors of ours, where KH2 has none (decided, 2026-12-25: a door to Roxas's room; D-TOWN-26). One goes through with the reaction button (or Use), nobody by walking past. from, to = KH2's numbers of the
-- areas ; text = the word on it ; box = as an exit's in a ground table, for his feet: its middle, yaw, half across, half along the way, half up ; come = where one steps out behind it and the way one looks,
-- outside of the other box. All in each area's own axes
Town.DOORS = {
	-- Station Heights: the plank door with the letter box, in the sun (our choice of three)
	{ from = 6, to = 1, text = "Enter", box = { 167, 560, 52, 90, 22, 18, 36 }, come = { 1414, -1409, 0, 232 } },
	{ from = 1, to = 6, text = "Leave", box = { 1430, -1388, 36, 322, 22, 18, 36 }, come = { 130, 560, 15.75, 180 } },
}

local HALF, TALL = 16, 72 -- u: a Garry's Mod player's body
local BESIDE = 48 -- u from one place to the next
local CLOSE = 36 -- u: the same in a room so small that there are not enough of them (Roxas's)
local STAIRS = 28 -- u: in an area without room enough on the flat (the Tower's third flight is stairs from end to end) as uneven as a slope one can stand on
local LEVEL = 8 -- u: a place's ground is not more uneven than that under one body (ours: no edges, no stairs)
local UNDER, OUT = 300, 1000 -- u: under the lowest ground, beside the box

local function bare(s) return (tostring(s or ""):lower():gsub("%s", "")) end
function Town.find(name, rows)
	rows, name = rows or Town.AREAS, bare(name)
	if name == "" then return nil end
	for n, a in ipairs(rows) do if a.id == name then return n end end
	local num, from, more = tonumber(name:match("^t?t?(%d+)$")), nil, false
	for n, a in ipairs(rows) do
		if bare(a.name) == name then return n end
		for _, key in ipairs(a.days) do if num and tonumber(key:match("%d+$")) == num then return n end end
		if a.id:sub(1, #name) == name or bare(a.name):sub(1, #name) == name then from, more = n, from ~= nil end
	end
	return not more and from or nil
end

function Town.rel(key) return "kh2sora/gen/town_" .. key .. ".lua" end

-- ---------------------------------------------------------------- the table
local KINDS = { g = true, w = true, s = true, x = true, l = true }
local function first(set, f) return set == "light" and #f % 3 == 2 and 2 or 1 end -- values ahead of the corners (two: an older light face)

local function number(v) return type(v) == "number" and v == v and v >= -Town.FAR and v <= Town.FAR end
local function sound(v) return type(v) == "number" and v == v and v > -math.huge and v < math.huge end
local function numbers(f, from, to)
	for i = from, to do
		if not number(f[i]) then return false end
	end
	return true
end

function Town.check(t, key)
	if type(t) ~= "table" then return nil, "not a table" end
	if t.v ~= 1 then return nil, "another version (" .. tostring(t.v) .. ")" end
	if type(t.key) ~= "string" then return nil, "no key" end
	if key and t.key ~= key then return nil, "the ground of " .. t.key end
	if type(t.body) ~= "table" or #t.body == 0 then return nil, "no ground" end
	for _, set in ipairs({ "body", "attack", "camera", "light" }) do
		local list = t[set]
		if list == nil then list = {} end
		if type(list) ~= "table" then return nil, set .. " is no list" end
		for i, f in ipairs(list) do
			local n = type(f) == "table" and first(set, f)
			local c = n and #f - n
			if not (c == 9 or c == 12) or not numbers(f, n + 1, #f) then return nil, set .. " " .. i .. " is not whole or lies too far out" end
			if (set == "body" or set == "attack") and not KINDS[f[1]] then return nil, set .. " " .. i .. " is of an unknown kind" end
			if (set == "camera" or set == "light") and not (sound(f[1]) and sound(f[n])) then return nil, set .. " " .. i .. " has no number ahead of its corners" end
		end
	end
	if type(t.entries) ~= "table" or #t.entries == 0 then return nil, "no entries" end
	for i, e in ipairs(t.entries) do
		if type(e) ~= "table" or not numbers(e, 1, 5) then return nil, "entries " .. i .. " is not whole" end
	end
	if t.exits ~= nil and type(t.exits) ~= "table" then return nil, "exits is no list" end
	for i, e in ipairs(t.exits or {}) do
		if type(e) ~= "table" or not numbers(e, 1, 8) or e[9] ~= nil and not number(e[9]) then return nil, "exits " .. i .. " is not whole" end
	end
	return true
end

local function bounds(faces, ahead)
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, f in ipairs(faces) do
		for k = ahead + 1, #f do
			local a = (k - ahead - 1) % 3 + 1
			lo[a], hi[a] = math.min(lo[a], f[k]), math.max(hi[a], f[k])
		end
	end
	return lo, hi
end
function Town.box(t) return bounds(t.body, 1) end

-- Neighbours stay together: the faces are halved across the longest way their middles reach, until each part is small enough. Equal places are kept
-- in the table's order, so both sides cut alike
function Town.pieces(t, most)
	local out, mid = {}, {}
	for i, f in ipairs(t.body) do
		local lo, hi = bounds({ f }, 1)
		mid[i] = { (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2 }
	end
	local function cut(list)
		local parts = math.ceil(#list / most)
		if parts > 1 then
			local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
			for _, i in ipairs(list) do
				for a = 1, 3 do lo[a], hi[a] = math.min(lo[a], mid[i][a]), math.max(hi[a], mid[i][a]) end
			end
			local axis = 1
			for a = 2, 3 do if hi[a] - lo[a] > hi[axis] - lo[axis] then axis = a end end
			table.sort(list, function(a, b)
				local x, y = mid[a][axis], mid[b][axis]
				if x ~= y then return x < y end
				return a < b
			end)
			local half = math.floor(parts / 2)
			local n = math.ceil(#list * half / parts)
			local l, r = {}, {}
			for k, i in ipairs(list) do
				if k <= n then l[#l + 1] = i else r[#r + 1] = i end
			end
			cut(l)
			cut(r)
			return
		end
		table.sort(list)
		local faces = {}
		for k, i in ipairs(list) do faces[k] = t.body[i] end
		local lo, hi = bounds(faces, 1)
		local at = {}
		for a = 1, 3 do at[a] = math.floor((lo[a] + hi[a]) / 2 + 0.5) end
		local p = { at = at, faces = {} }
		for k, f in ipairs(faces) do
			local g = { f[1] }
			for j = 2, #f do g[j] = f[j] - at[(j - 2) % 3 + 1] end
			p.faces[k] = g
		end
		p.lo, p.hi = bounds(p.faces, 1)
		out[#out + 1] = p
	end
	local all = {}
	for i = 1, #t.body do all[i] = i end
	cut(all)
	return out
end

-- the triangles of a face, each as nine numbers and its normal; one without a size is left out
local function each(f, n, fn)
	local ax, ay, az = f[n + 1], f[n + 2], f[n + 3]
	for i = 2, (#f - n) / 3 - 1 do
		local b, c = n + 3 * i - 3, n + 3 * i
		local bx, by, bz, cx, cy, cz = f[b + 1], f[b + 2], f[b + 3], f[c + 1], f[c + 2], f[c + 3]
		local ux, uy, uz, vx, vy, vz = bx - ax, by - ay, bz - az, cx - ax, cy - ay, cz - az
		local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
		local l = math.sqrt(nx * nx + ny * ny + nz * nz)
		if l > 1e-6 then fn(ax, ay, az, ux, uy, uz, vx, vy, vz, nx / l, ny / l, nz / l, b, c) end
	end
end

function Town.triangles(faces)
	local out = {}
	for _, f in ipairs(faces) do
		each(f, 1, function(ax, ay, az, _, _, _, _, _, _, _, _, _, b, c)
			local k = #out
			out[k + 1], out[k + 2], out[k + 3] = { ax, ay, az }, { f[b + 1], f[b + 2], f[b + 3] }, { f[c + 1], f[c + 2], f[c + 3] }
		end)
	end
	return out
end

-- ---------------------------------------------------------------- rays
-- twelve numbers a triangle in one flat list: a corner, two edges, the normal
function Town.soup(t, set)
	local s = { n = 0, kind = {} }
	for _, f in ipairs(t[set] or {}) do
		each(f, first(set, f), function(...)
			local k = 12 * s.n
			s[k + 1], s[k + 2], s[k + 3], s[k + 4], s[k + 5], s[k + 6], s[k + 7], s[k + 8], s[k + 9], s[k + 10], s[k + 11], s[k + 12] = ...
			s.n = s.n + 1
			s.kind[s.n] = f[1]
		end)
	end
	return s
end

local PAD = 0.1 -- u: a triangle also belongs to a square it only touches, or a line between two could miss it
local ROW = 65536
function Town.grid(s, size)
	local grid, count = {}, {}
	local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
	for i = 1, s.n do
		local k = 12 * (i - 1)
		local x, y, ux, uy, vx, vy = s[k + 1], s[k + 2], s[k + 4], s[k + 5], s[k + 7], s[k + 8]
		local ax, bx = math.floor((x + math.min(0, ux, vx) - PAD) / size), math.floor((x + math.max(0, ux, vx) + PAD) / size)
		local ay, by = math.floor((y + math.min(0, uy, vy) - PAD) / size), math.floor((y + math.max(0, uy, vy) + PAD) / size)
		x0, x1, y0, y1 = math.min(x0, ax), math.max(x1, bx), math.min(y0, ay), math.max(y1, by)
		for ix = ax, bx do
			for iy = ay, by do
				local key = ix * ROW + iy
				local n = (count[key] or 0) + 1
				if n == 1 then grid[key] = {} end
				grid[key][n], count[key] = i, n
			end
		end
	end
	s.size, s.grid, s.count, s.x0, s.x1, s.y0, s.y1 = size, grid, count, x0, x1, y0, y1
	return s
end

local EPS = 1e-6 -- a line between two triangles belongs to both
-- the triangles of `list` (nil: 1 .. n) against what is known so far: best = the nearest hit and at its triangle (of two as near the first in the
-- table, so the grid does not change the answer)
local function meet(s, list, n, x, y, z, dx, dy, dz, front, best, at)
	for q = 1, n do
		local i = list and list[q] or q
		local k = 12 * (i - 1)
		local ux, uy, uz, vx, vy, vz = s[k + 4], s[k + 5], s[k + 6], s[k + 7], s[k + 8], s[k + 9]
		local hx, hy, hz = dy * vz - dz * vy, dz * vx - dx * vz, dx * vy - dy * vx
		local det = ux * hx + uy * hy + uz * hz -- (over 0: against the normal, so from the open side)
		if det > 1e-9 or det < -1e-9 and not front then
			local sx, sy, sz = x - s[k + 1], y - s[k + 2], z - s[k + 3]
			local u = (sx * hx + sy * hy + sz * hz) / det
			if u >= -EPS and u <= 1 + EPS then
				local qx, qy, qz = sy * uz - sz * uy, sz * ux - sx * uz, sx * uy - sy * ux
				local v = (dx * qx + dy * qy + dz * qz) / det
				if v >= -EPS and u + v <= 1 + EPS then
					local t = (vx * qx + vy * qy + vz * qz) / det
					if t >= 0 and t <= 1 and (not best or t < best or t == best and i < at) then best, at = t, i end
				end
			end
		end
	end
	return best, at
end

-- square after square along the way, until the nearest hit lies before the next one
local function walk(s, x, y, z, dx, dy, dz, front)
	local size, best, at = s.size, nil, nil
	local ix, iy = math.floor(x / size), math.floor(y / size)
	local sx, sy = dx > 0 and 1 or dx < 0 and -1 or 0, dy > 0 and 1 or dy < 0 and -1 or 0
	local tx = sx ~= 0 and ((ix + (sx > 0 and 1 or 0)) * size - x) / dx or math.huge -- where it leaves this square
	local ty = sy ~= 0 and ((iy + (sy > 0 and 1 or 0)) * size - y) / dy or math.huge
	local wx, wy = sx ~= 0 and size / math.abs(dx) or 0, sy ~= 0 and size / math.abs(dy) or 0
	while not (ix < s.x0 and sx <= 0 or ix > s.x1 and sx >= 0 or iy < s.y0 and sy <= 0 or iy > s.y1 and sy >= 0) do
		local key = ix * ROW + iy
		local n = ix >= s.x0 and ix <= s.x1 and iy >= s.y0 and iy <= s.y1 and s.count[key]
		if n then best, at = meet(s, s.grid[key], n, x, y, z, dx, dy, dz, front, best, at) end
		local out = math.min(tx, ty)
		if best and best <= out or not (out < 1) then break end
		if tx <= ty then ix, tx = ix + sx, tx + wx else iy, ty = iy + sy, ty + wy end
	end
	return best, at
end

function Town.ray(s, x, y, z, dx, dy, dz, front)
	local best, at
	if s.grid then
		best, at = walk(s, x, y, z, dx, dy, dz, front)
	else
		best, at = meet(s, nil, s.n, x, y, z, dx, dy, dz, front)
	end
	if not best then return nil end
	local k = 12 * (at - 1)
	return best, s.kind[at], s[k + 10], s[k + 11], s[k + 12]
end

-- ---------------------------------------------------------------- places to stand
-- does a face reach into the box? The polygon is cut at the box's six sides; what is left lies inside
function Town.reaches(f, lo, hi)
	local flo, fhi = bounds({ f }, 1)
	for a = 1, 3 do if fhi[a] <= lo[a] or flo[a] >= hi[a] then return false end end
	local p = {}
	for k = 2, #f, 3 do p[#p + 1] = { f[k], f[k + 1], f[k + 2] } end
	for a = 1, 3 do
		for side = -1, 1, 2 do
			local edge = side < 0 and lo[a] or -hi[a] -- inside: -side * v > edge
			local q = {}
			for i, v in ipairs(p) do
				local w = p[i % #p + 1]
				local dv, dw = -side * v[a] - edge, -side * w[a] - edge
				if dv > 0 then q[#q + 1] = v end
				if (dv > 0) ~= (dw > 0) then
					local r = dv / (dv - dw)
					q[#q + 1] = { v[1] + (w[1] - v[1]) * r, v[2] + (w[2] - v[2]) * r, v[3] + (w[3] - v[3]) * r }
				end
			end
			p = q
			if #p == 0 then return false end
		end
	end
	return true
end

local CORNERS = { { 0, 0 }, { HALF, HALF }, { -HALF, HALF }, { HALF, -HALF }, { -HALF, -HALF } }
-- the ground's height for a body at x, y near height z, or nil: no ground, an edge, something in the way
local function room(t, soup, x, y, z, level)
	local low, top = math.huge, -math.huge
	for _, c in ipairs(CORNERS) do
		local d, _, _, _, nz = Town.ray(soup, x + c[1], y + c[2], z + TALL / 2, 0, 0, -TALL)
		if not d or nz < 0.7 then return nil end -- (0.7: what Garry's Mod counts as ground)
		local h = z + TALL / 2 - d * TALL
		low, top = math.min(low, h), math.max(top, h)
	end
	if top - low > level then return nil end
	local lo, hi = { x - HALF, y - HALF, top + 0.5 }, { x + HALF, y + HALF, top + TALL + 1 }
	for _, f in ipairs(t.body) do
		if Town.reaches(f, lo, hi) then return nil end
	end
	return top
end

local WAYS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }
function Town.spots(t, n)
	local soup, out, level, far = Town.soup(t, "body"), {}, LEVEL, BESIDE
	-- one entry of each way in, then each one's second ..
	local turn, seeds = {}, {}
	for i, e in ipairs(t.entries) do
		turn[e[1]] = (turn[e[1]] or 0) + 1
		seeds[i] = { e = e, turn = turn[e[1]], i = i }
	end
	table.sort(seeds, function(a, b)
		if a.turn ~= b.turn then return a.turn < b.turn end
		if a.e[1] ~= b.e[1] then return a.e[1] < b.e[1] end
		return a.i < b.i
	end)
	local function put(x, y, z, yaw)
		for _, o in ipairs(out) do
			if math.abs(o.x - x) < 2 * HALF + 1 and math.abs(o.y - y) < 2 * HALF + 1 then return nil end
		end
		local h = room(t, soup, x, y, z, level)
		if not h then return nil end
		out[#out + 1] = { x = x, y = y, z = h, yaw = yaw }
		return out[#out]
	end
	local queue = {}
	for i, s in ipairs(seeds) do
		local e = s.e
		if #out >= n then break end
		queue[i] = put(e[2], e[3], e[4], e[5]) or { x = e[2], y = e[3], z = e[4], yaw = e[5] } -- (one without room still leads to places beside it)
	end
	local at = 1
	while queue[at] and #out < n do
		local q = queue[at]
		for _, w in ipairs(WAYS) do
			if #out >= n then break end
			local x, y = q.x + w[1] * far, q.y + w[2] * far
			if not Town.ray(soup, q.x, q.y, q.z + TALL / 2, x - q.x, y - q.y, 0) then -- (never to the other side of a wall)
				queue[#queue + 1] = put(x, y, q.z, q.yaw)
			end
		end
		at = at + 1
		if not queue[at] and level == LEVEL then -- (nowhere to go on the flat: the same places once more, now with the slopes beside them)
			at, level = 1, STAIRS
		elseif not queue[at] and far == BESIDE then
			at, level, far = 1, LEVEL, CLOSE
		end
	end
	if #out == 0 then
		for i, s in ipairs(seeds) do out[i] = { x = s.e[2], y = s.e[3], z = s.e[4], yaw = s.e[5] } end
	end
	local have = #out
	for i = have + 1, n do out[i] = out[(i - 1) % have + 1] end
	for i = #out, n + 1, -1 do out[i] = nil end
	return out
end

function Town.pick(spots, taken, from, free)
	local best, near, wide, room_there = nil, nil, nil, -1
	for _, s in ipairs(spots) do
		local gap = math.huge -- to the next body
		for _, p in ipairs(taken) do
			if math.abs(p.z - s.z) < TALL then gap = math.min(gap, math.max(math.abs(p.x - s.x), math.abs(p.y - s.y))) end
		end
		if gap > room_there then wide, room_there = s, gap end
		if gap >= 2 * HALF then
			local d = from and (from.x - s.x) ^ 2 + (from.y - s.y) ^ 2 + (from.z - s.z) ^ 2 or 0
			if (not best or d < near) and not (free and free(s) == false) then
				best, near = s, d
				if not from then return best, true end
			end
		end
	end
	return best or wide, best ~= nil
end

-- (only beside and under: whoever flies high over the town comes down by himself)
function Town.fell(lo, hi, x, y, z)
	return z < lo[3] - UNDER or x < lo[1] - OUT or x > hi[1] + OUT or y < lo[2] - OUT or y > hi[2] + OUT
end

-- the tools of Garry's Mod's sandbox by their names, those of other addons by what their names say (ours)
local CHANGES = { "remove", "delete", "colou?r", "material", "nocollide", "no_collide", "physprop", "trail", "weight", "parent", "resiz", "scale", "stack", "inflat", "editent" }
local MOVES = { "^axis$", "^motor$", "^weld$", "^ballsocket", "precision", "align", "move" } -- they move what is picked first to what is picked second
local COPIES = { "dupl", "dupe", "copy" } -- left puts something down, right takes a copy
local function named(name, list)
	for _, p in ipairs(list) do if name:find(p) then return true end end
	return false
end
function Town.tool(name, button, picked)
	name = string.lower(tostring(name or ""))
	if button == 3 or named(name, CHANGES) then return false end -- (reload: takes off what is tied to it, takes its colour ..)
	if named(name, COPIES) and button == 2 then return false end
	return not (named(name, MOVES) and (picked or 0) == 0)
end

function Town.sweeps(name, button)
	name = string.lower(tostring(name or ""))
	return button ~= 1 and button ~= 3 and (name:find("remove", 1, true) or name:find("delete", 1, true)) ~= nil
end

function Town.tag(key, hash) return key .. ":" .. hash end
local LETTERS = "0123456789abcdefghijklmnopqrstuv"
local function brief(tag) -- "tt07:0a1b2c3d" -> six letters | nil: a key of another make
	local n, hash = tag:match("^tt(%d%d):(%x%x%x%x%x%x%x%x)$")
	if not n then return nil end
	local v = tonumber(hash, 16) % 2 ^ 20
	for i = 15, 0, -5 do
		local k = math.floor(v / 2 ^ i) % 32 + 1
		n = n .. LETTERS:sub(k, k)
	end
	return n
end
function Town.word(has)
	local keys, home, full, short = {}, {}, {}, {}
	for k in pairs(has) do keys[#keys + 1] = k end
	table.sort(keys)
	for _, k in ipairs(Town.AREAS[Town.HOME].days) do home[k] = true end
	for _, k in ipairs(keys) do
		local tag = Town.tag(k, has[k])
		local s = not home[k] and brief(tag)
		if s then short[#short + 1] = s else full[#full + 1] = tag end
	end
	if #short > 0 then full[#full + 1] = "+" .. table.concat(short) end
	return full[1] and table.concat(full, " ") or "none"
end
function Town.plain(his, servers)
	if not servers or type(his) ~= "string" then return true end
	if (" " .. his .. " "):find(" " .. servers .. " ", 1, true) then return false end
	local short, rest = brief(servers), his:match("%+(%w*)$")
	for i = 1, short and rest and #rest or 0, 6 do if rest:sub(i, i + 5) == short then return false end end
	return true
end

function Town.no_day(day, o)
	if not o.here then return "Only on the Twilight Town map." end
	if not o.on then return "Twilight Town is switched off on this server." end
	if not (" " .. o.days .. " "):find(" " .. day .. " ", 1, true) then return "Not in the server's build. Run Setup again." end
	return o.fight and "Not during a fight." or nil
end

function Town.no_ground(dedicated)
	local where = dedicated and "this server" or "this PC"
	return "The GMODHearts build on " .. where .. " has no Twilight Town (or not a whole one), so everybody stands on the map's plain floor. "
		.. "The build is from an older version, or was not finished: run Setup again" .. (dedicated and " and restart the server." or ", then restart Garry's Mod.")
end

-- ---------------------------------------------------------------- the picture's table
local PARTS = 200 -- more = a broken head
local function each(t, fn) -- every list of numbers that can lie in a part
	for _, set in ipairs({ t.layers, t.sky }) do for _, l in ipairs(set) do fn(l) end end
	for _, m in ipairs(t.objects and t.objects.models or {}) do for _, l in ipairs(m.lists) do fn(l) end end
	for _, l in ipairs(t.glow and t.glow.lists or {}) do fn(l) end
	if t.fx and t.fx.sun then fn(t.fx.sun.core) end
	for _, set in ipairs({ t.fx and t.fx.loops or {}, t.fx and t.fx.faces or {} }) do for _, l in ipairs(set) do fn(l) end end
end
local function join(t, part, rest)
	local n, got = t.parts, {}
	if type(n) ~= "number" or not (n >= 1 and n <= PARTS) or n % 1 ~= 0 then error("the number of its parts is broken", 0) end
	for i = 1, n do
		local p = part(i)
		if type(p) ~= "table" or p.v ~= t.v or p.key ~= t.key or p.sum ~= t.sum or p.part ~= i or type(p.tris) ~= "table" then error(("part %d of %d is not there, or of another build"):format(i, n), 0) end
		for _, e in ipairs(p.tris) do
			if type(e) ~= "table" or type(e[1]) ~= "number" or type(e[2]) ~= "table" then error(("part %d of %d is broken"):format(i, n), 0) end
			local all = got[e[1]]
			if all then
				local at = #all
				for k, v in ipairs(e[2]) do all[at + k] = v end
			else got[e[1]] = e[2] end
		end
		rest()
	end
	each(t, function(l)
		if type(l.tris) ~= "number" or not got[l.tris] then error("list " .. tostring(l.tris) .. " is in none of its parts", 0) end
		l.tris = got[l.tris]
	end)
end
function Town.whole(t, part, rest)
	if type(t) ~= "table" or t.parts == nil then return t end
	local ok, why = pcall(join, t, part, rest)
	if not ok then return nil, tostring(why) end
	return t
end

function Town.film(list)
	if type(list) ~= "table" then return nil end
	local long = 0
	for _, f in ipairs(list) do
		if type(f) ~= "table" or type(f[1]) ~= "string" or not sound(f[2]) or f[2] <= 0 then return nil end
		long = long + f[2]
	end
	return long > 0 and long or nil
end
function Town.frame(list, long, gfr)
	local t = gfr % long
	for i, f in ipairs(list) do
		if t < f[2] then return i end
		t = t - f[2]
	end
	return #list -- (rounding)
end

return Town
