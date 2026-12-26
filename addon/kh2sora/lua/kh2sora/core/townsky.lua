-- Twilight Town: a figure's colour by the ground he is over, and the haze's numbers (cl_townsky.lua). Pure: no GMod globals (tests/test_townsky.lua).
-- KH2 gives a figure one of the area's 16 colours (DATA map/tt04.map, tt05.map BAR type 14): the light face (type 15) under him names it. His picture is
-- multiplied with it, 128 = as it is (EXE).
--   Sky.faces(rows, levels) -> list    levels = one number for each row (gen/town_<key>_pic.lua shade.levels) | nil: all 0. rows = { { number, x, y, z, .. 3 or 4 corners, counterclockwise from the open side }, .. } (gen/town_<key>.lua light)
--   Sky.number(list, x, y, z) -> n | nil, level   the level of who stands there, for the shadows (core/townshadow.lua); no face: 0 (EXE). The face whose height at x, y is nearest to his feet, and he on its open side (EXE)
--   Sky.light(rows) -> bool            16 rows of four numbers
--   Sky.colour(rows, n) -> row         n from 0; no face or no such number: the first (EXE)
--   Sky.ease(c, to, gfr)               c = { r, g, b, a }, changed: at most 16 a KH2 frame and number (EXE; a = how dark his shadow is, too)
--   Sky.haze(h) -> { r, g, b, near, far, most, veil } | nil   h = gen haze. KH2: of 255 parts a thing keeps 255 x (far - d) / (far - near), d = its depth, at least
--                                      ends[1] (EXE; the vertex programs' FogParam). Source squares its share: Sky.engine fits it. most = the most it may
--                                      cover. ends[2] = the most that is kept: 255 nearly everywhere (DATA). Where it is less (some rooms of the mansion), the haze lies
--                                      evenly on all that is near, which Source's cannot: then veil = that share, laid over the picture (cl_townsky.lua TownHazeOver),
--                                      and near, most = Source's haze for what it still has to do: both together are KH2's numbers at every depth. nil = none
--   Sky.mix(a, b, k[, out]) -> haze | nil     of two areas' hazes: k = 0 a's .. 1 b's, by how fast they grow, so that at each depth there is as much as
--                                      lies between the two, in the colour of the one there is more of (ours: KH2 never shows two). nil = that one has none
--   Sky.engine(h[, seen]) -> from, to, most    h's numbers for Garry's Mod's haze. Source SQUARES its share (measured in the game 2026-12-25 at nine distances, on the town's
--                                      faces, a figure, a prop and a wall), so it gets a straight line whose square is KH2's line as nearly as it can: from near to
--                                      where h.most is reached, or to seen (u), when that is nearer, at most 0.068 x the share there off. Farther than seen: no more haze
local Sky = {}

local STEP = 16 -- of 128, a KH2 frame (EXE)
local SLACK = 1 -- u: so much he may stand under a face, KH2 0 (ours: Garry's Mod's feet are not exactly on the ground)
local EDGE = 1e-3 -- u
local WHOLE = 0.998 -- from here on all of a thing's colour is kept (DATA: 254.99999)
local HAZE = { "r", "g", "b" }

local function number(x) return type(x) == "number" and x == x and math.abs(x) < math.huge end

function Sky.faces(rows, levels)
	local out = {}
	rows = type(rows) == "table" and rows or {}
	if type(levels) ~= "table" or #levels ~= #rows then levels = {} end
	for i, f in ipairs(rows) do
		local n = type(f) == "table" and (#f - 1) / 3 or 0
		local good = n == 3 or n == 4
		for k = 1, good and #f or 0 do good = good and number(f[k]) end
		if good then
			local ax, ay, az, bx, by, bz = f[5] - f[2], f[6] - f[3], f[7] - f[4], f[8] - f[2], f[9] - f[3], f[10] - f[4]
			local nx, ny, nz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
			if math.abs(nz) > 1e-6 * math.sqrt(nx * nx + ny * ny + nz * nz) then -- a wall is under nobody
				local g = { number = f[1], level = number(levels[i]) and levels[i] or 0, side = nz > 0 and 1 or -1, n = n, px = -nx / nz, py = -ny / nz }
				g.z = f[4] - g.px * f[2] - g.py * f[3]
				for k = 1, n do
					local j = k % n + 1
					local x, y, dx, dy = f[3 * k - 1], f[3 * k], f[3 * j - 1] - f[3 * k - 1], f[3 * j] - f[3 * k]
					local l = math.max(math.sqrt(dx * dx + dy * dy), 1e-9) * g.side
					-- a line of the face from above: ex * x + ey * y + e >= 0 inside
					g[3 * k - 2], g[3 * k - 1], g[3 * k] = -dy / l, dx / l, (dy * x - dx * y) / l
				end
				out[#out + 1] = g
			end
		end
	end
	return out
end

function Sky.number(list, x, y, z)
	local best, found, level = math.huge, nil, 0
	for i = 1, #list do
		local g = list[i]
		local over = (z - g.z - g.px * x - g.py * y) * g.side
		local far = math.abs(over)
		if over >= -SLACK and far < best then
			local inside = true
			for k = 1, 3 * g.n, 3 do
				if g[k] * x + g[k + 1] * y + g[k + 2] < -EDGE then inside = false break end
			end
			if inside then best, found, level = far, g.number, g.level end
		end
	end
	return found, level
end

function Sky.light(rows)
	if type(rows) ~= "table" or #rows ~= 16 then return false end
	for _, c in ipairs(rows) do
		for i = 1, 4 do if type(c) ~= "table" or not number(c[i]) then return false end end
	end
	return true
end
function Sky.colour(rows, n) return n and rows[n + 1] or rows[1] end

function Sky.ease(c, to, gfr)
	local most = STEP * gfr
	for i = 1, #c do c[i] = c[i] + math.max(-most, math.min(most, to[i] - c[i])) end
end

function Sky.haze(h)
	if type(h) ~= "table" or type(h.ends) ~= "table" then return nil end
	for _, v in ipairs({ "r", "g", "b", "near", "far" }) do if not number(h[v]) then return nil end end
	if not (number(h.ends[1]) and number(h.ends[2])) or h.far <= h.near then return nil end
	local top = math.max(0, math.min(h.ends[2] / 255, 1))
	if top > WHOLE then top = 1 end
	local least = math.max(0, math.min(h.ends[1] / 255, top))
	if least >= 1 then return nil end
	return { r = h.r, g = h.g, b = h.b, near = top < 1 and h.near + (1 - top) * (h.far - h.near) or h.near, far = h.far, most = top > 0 and 1 - least / top or 0, veil = 1 - top }
end

local FIT = (math.sqrt(2) - 1) / (3 - math.sqrt(2)) -- of all lines a + b u: the square's largest distance from u, 0 .. 1, is least here (a^2 = 0.068)
function Sky.engine(h, seen)
	local span = h.far - h.near
	local w = math.min(h.most * span, math.max((seen or math.huge) - h.near, 0))
	if w <= 0 then return h.near, h.far, 0 end
	local root = math.sqrt(w / span)
	return h.near - FIT * (1 + FIT) * w, h.near + (1 / root - FIT) * (1 + FIT) * w, root
end

function Sky.mix(a, b, k, out)
	if k <= 0 or not (a or b) then return a end
	out = out or {}
	local p, q = a or b, b or a
	local s, t = (1 - k) / (p.far - p.near), k / (q.far - q.near)
	local all = s + t
	for i = 1, 3 do
		local v = HAZE[i]
		out[v] = (p[v] * s + q[v] * t) / all
	end
	out.near = (p.near * s + q.near * t) / all
	out.far = out.near + 1 / all
	out.most = (a and a.most or 0) * (1 - k) + (b and b.most or 0) * k
	return out
end

return Sky
