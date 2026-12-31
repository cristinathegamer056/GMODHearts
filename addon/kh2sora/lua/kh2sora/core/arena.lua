-- The glass platform of a boss fight: when it is seen, how it comes, its mesh (D-BOSS-97). Pure: no GMod globals (tests/test_arena.lua).
-- Drawn by cl_arena.lua, each player for his own screen; the pictures: core/arenadata.lua.
--   Arena.want(o) -> bool         o = { setting, ring = its place is known, fighter = in a fight now, scene = in his end scene (he won), down = beaten,
--                                 GMod's death not yet, or others still fight (D-BOSS-657) }. Everybody else, always: the map
--   Arena.fade(now, t0) -> black, glass   0..1 each: the map goes black, then the glass lights up; t0 = the fight's start (0 = not known: all there)
--   Arena.mesh(r, rGlow, height) -> glass, glow, low, flat   triangle lists { x, y, z, u, v } round the ring's middle, GMod's axes before the turn (x = from
--                                 Sora to Roxas, y = left); height(x, y) = the ground there against the ring's own | nil.
--                                 low = where the tower's top goes (<= 0): its rim goes with the ground, so a black band closes what is between. flat = the ground is even (EVEN)
--   Arena.lay(tris, k, height, piece, ring) -> list, flat   a room's layer (arenadata.lua ROOM_VERT, cm) as { x, y, z, u, v, r, g, b, a }, in units (k = units per cm), the
--                                 same axes; height(x, y) = the ground there against the ring's own | nil: the layer goes with it, FOLLOW at most, all
--                                 layers on one and the same surface (cut along a grid, so that no line sinks into the floor). height nil = as it is
--                                 (the ceiling). piece() is called now and then. ring = its radius: past it the ground at its edge counts (outside is anything)
--                                 height may be a surface, made before
--   Arena.raise(tris, k, S) -> list               what stands by the floor (rock): the same corners, each as much higher as the ground S under it; past the net as at its edge
--   Arena.surface(height, reach, ring[, edge]) -> S       that ground as far as reach: S.z(x, y) = its height, S.flat. edge = the room's walls as lines (core/ringedge.lua): past them the ground at
--                                 the nearest place of the wall counts, not at the circle's edge (a long bridge has much of the circle beside it, where the map may be anything)
--   Arena.patch(S, x, y, half, put)               a square of the floor round (x, y): put(x, y, z, u, v) for each corner of its triangles, u, v = 0 .. 1 as it
--                                 is seen from above with the arena's forward (x) up and its left (y) left. Uneven: the floor's own triangles that the
--                                 square touches, uncut (each frame: no tables), so u, v go up to GRID past the square: the picture must be empty round it
--   Arena.patchSize(S, x, y, half) -> triangles   how many those are
--   Arena.fan(at, turn, k, yaw, gfr) -> x, y, z, deg   where a fan is against the ring's middle, in the world's directions, and its yaw there now
--                                 (at in cm, turn = rad a GFR, yaw = the room's)
--   Arena.gain(x) -> $color2      so that the picture comes out x times as bright
--   Arena.near(ex, ey, ez, cx, cy, cz) -> tx, ty, tz, s   the clouds (round c) drawn at s of their size round the eye e: the same picture, but
--                                 inside every map's far clipping (KH2's are 9,000 u away)
--   Arena.split(tris, spots) -> { tris, .. }      a layer of several pillars (arenadata.lua spots) as one list each: every triangle goes to the nearest
--   Arena.spotUp(z, low, high) -> z               the height at which such a thing is compared with Sora: his own, or its middle when he is higher or lower than it
--   Arena.spot(x1, y1, x2, y2, w, h) -> x, y, rx, ry | nil      the see-through spot in it, in pixels of a screen of w x h: his feet and the place SPOT_UP over them on that screen
--   Arena.SPOT = { { part of the radius, how much of what is behind it shines through }, .. }
local Units
if include then Units = include("kh2sora/core/units.lua") else Units = require("kh2sora.core.units") end
local ArenaData
if include then ArenaData = include("kh2sora/core/arenadata.lua") else ArenaData = require("kh2sora.core.arenadata") end
local Edge
if include then Edge = include("kh2sora/core/ringedge.lua") else Edge = require("kh2sora.core.ringedge") end

local Arena = {}
Arena.BLACK, Arena.FULL = 0.75, 1.5 -- s (ours: KH2 loads the room under a black screen)
Arena.OFF = 40 * 0.3 -- u: as far as the glass goes with the ground (40 cm; the ring takes no steeper place)
Arena.NEAR = 0.1
Arena.LIFT = 0.3 -- u: the glow over the glass
Arena.FOLLOW = Units.khcm_to_u(40) -- u: as far as a room's floor goes with the ground: what the ring takes (core/ring.lua FLAT)
Arena.GRID = 32 -- u: how finely (ours: a player's width)
Arena.EVEN = 0.05 -- u: ground more even than this = one flat floor, nothing is cut (ours: less than anybody sees)
local RINGS, SIDES = 12, 72

function Arena.want(o)
	return (o.setting and o.ring and (o.fighter or o.scene or o.down)) and true or false
end

local function part(t, a, b) return math.max(0, math.min(1, (t - a) / (b - a))) end
function Arena.fade(now, t0)
	if not t0 or t0 <= 0 then return 1, 1 end
	return part(now - t0, 0, Arena.BLACK), part(now - t0, Arena.BLACK, Arena.FULL)
end

function Arena.mesh(r, rGlow, height)
	local at = {}
	for i = 0, RINGS do
		at[i] = {}
		for k = 0, SIDES - 1 do
			local a, d = k * 2 * math.pi / SIDES, r * i / RINGS
			local x, y = math.cos(a) * d, math.sin(a) * d
			at[i][k] = i == 0 and k > 0 and at[0][0] or { x, y, math.max(-Arena.OFF, math.min(Arena.OFF, height(x, y) or 0)) }
		end
		at[i][SIDES] = at[i][0]
	end
	local out, low = {}, 0
	local least, most = math.huge, -math.huge
	for i = 0, RINGS do for k = 0, SIDES - 1 do least, most = math.min(least, at[i][k][3]), math.max(most, at[i][k][3]) end end
	for k = 0, SIDES do
		local p = at[RINGS][k]
		low = math.min(low, p[3])
		out[k] = { p[1] * rGlow / r, p[2] * rGlow / r, p[3] }
	end
	local function lay(R, n, up)
		local t = {}
		local function put(p) t[#t + 1] = { x = p[1], y = p[2], z = p[3] + up, u = 0.5 + p[2] / (2 * R), v = 0.5 + p[1] / (2 * R) } end
		for i = 0, n - 1 do
			local p, q = at[i], at[i + 1] or out
			for k = 0, SIDES - 1 do
				put(p[k]) put(q[k + 1]) put(q[k])
				if i > 0 then put(p[k]) put(p[k + 1]) put(q[k + 1]) end
			end
		end
		return t
	end
	local glass = lay(r, RINGS, 0)
	for k = 0, SIDES - 1 do -- the band: the picture's own black edge
		local p, q = at[RINGS][k], at[RINGS][k + 1]
		local function put(c, z) glass[#glass + 1] = { x = c[1], y = c[2], z = z, u = 0.5 + c[2] / (2 * r), v = 0.5 + c[1] / (2 * r) } end
		put(p, p[3]) put(q, q[3]) put(q, low - 1)
		put(p, p[3]) put(q, low - 1) put(p, low - 1)
	end
	return glass, lay(rGlow, RINGS + 1, Arena.LIFT), low, most - least < Arena.EVEN
end

-- p: corners { x, y, u, v, .. }; what of them has a x + b y <= c (keep = 1) or >= c (-1)
local function cut(p, a, b, c, keep)
	local out, n = {}, #p
	for i = 1, n do
		local q, r = p[i], p[i % n + 1]
		local dq, dr = (a * q[1] + b * q[2] - c) * keep, (a * r[1] + b * r[2] - c) * keep
		if dq <= 0 then out[#out + 1] = q end
		if dq < 0 and dr > 0 or dq > 0 and dr < 0 then
			local s, m = dq / (dq - dr), {}
			for k = 1, #q do m[k] = q[k] + (r[k] - q[k]) * s end
			out[#out + 1] = m
		end
	end
	return out
end

function Arena.surface(height, reach, ring, edge)
	local S = Arena.GRID
	local at, lo, hi, N = {}, math.huge, -math.huge, math.ceil(reach / S)
	for i = -N, N do
		at[i] = {}
		for j = -N, N do
			local x, y = i * S, j * S
			local d = math.sqrt(x * x + y * y)
			if edge then
				if not Edge.within(edge, x, y) then local _, qx, qy = Edge.near(edge, x, y) x, y = qx, qy end
			elseif ring and d > ring then x, y = x * ring / d, y * ring / d end
			local h = math.max(-Arena.FOLLOW, math.min(Arena.FOLLOW, height(x, y) or 0))
			at[i][j], lo, hi = h, math.min(lo, h), math.max(hi, h)
		end
	end
	local g = { at = at, N = N, flat = hi - lo < Arena.EVEN, level = hi }
	function g.z(x, y)
		if g.flat then return hi end
		x, y = math.max(-N * S, math.min(N * S, x)), math.max(-N * S, math.min(N * S, y))
		local i, j = math.min(math.floor(x / S), N - 1), math.min(math.floor(y / S), N - 1)
		local fx, fy = x / S - i, y / S - j
		local h00, h10, h01, h11 = at[i][j], at[i + 1][j], at[i][j + 1], at[i + 1][j + 1]
		if fx + fy > 1 then return h11 + (h01 - h11) * (1 - fx) + (h10 - h11) * (1 - fy) end
		return h00 + (h10 - h00) * fx + (h01 - h00) * fy
	end
	return g
end

local drape
-- the squares of the net from x - half to x + half: the first, the last
local function reach(g, x, half)
	local S = Arena.GRID
	return math.max(-g.N, math.floor((x - half) / S)), math.min(g.N, math.ceil((x + half) / S)) - 1
end
function Arena.patchSize(g, x, y, half)
	if g.flat then return 2 end
	local i0, i1 = reach(g, x, half)
	local j0, j1 = reach(g, y, half)
	return 2 * math.max(0, i1 - i0 + 1) * math.max(0, j1 - j0 + 1)
end
function Arena.patch(g, x, y, half, put)
	if g.flat then
		local z, x0, x1, y0, y1 = g.level, x - half, x + half, y - half, y + half
		put(x0, y0, z, 1, 1) put(x1, y0, z, 1, 0) put(x1, y1, z, 0, 0)
		put(x0, y0, z, 1, 1) put(x1, y1, z, 0, 0) put(x0, y1, z, 0, 1)
		return
	end
	local S, at, k = Arena.GRID, g.at, 1 / (2 * half)
	local i0, i1 = reach(g, x, half)
	local j0, j1 = reach(g, y, half)
	for i = i0, i1 do
		local a, b = at[i], at[i + 1]
		local x0, x1 = i * S, (i + 1) * S
		local v0, v1 = 0.5 - (x0 - x) * k, 0.5 - (x1 - x) * k
		for j = j0, j1 do
			local y0, y1 = j * S, (j + 1) * S
			local u0, u1 = 0.5 - (y0 - y) * k, 0.5 - (y1 - y) * k
			put(x0, y0, a[j], u0, v0) put(x1, y0, b[j], u0, v1) put(x0, y1, a[j + 1], u1, v0)
			put(x1, y0, b[j], u0, v1) put(x1, y1, b[j + 1], u1, v1) put(x0, y1, a[j + 1], u1, v0)
		end
	end
end

function Arena.lay(tris, k, height, piece, ring)
	local out, w = {}, ArenaData.ROOM_VERT
	local function put(q, z) out[#out + 1] = { x = q[1], y = q[2], z = z, u = q[4], v = q[5], r = q[6], g = q[7], b = q[8], a = q[9] } end
	local all, reach = {}, 0
	for i = 1, #tris, w do
		local x, y, z = ArenaData.gmod(tris[i], tris[i + 1], tris[i + 2])
		local q = { x * k, y * k, z * k }
		for c = 4, w do q[c] = tris[i + c - 1] end
		all[#all + 1] = q
		reach = math.max(reach, math.abs(q[1]), math.abs(q[2]))
	end
	if not height then
		for _, q in ipairs(all) do put(q, q[3]) end
		return out, true
	end
	local g = type(height) == "table" and height or Arena.surface(height, reach, ring)
	drape(all, g, put, piece)
	return out, g.flat
end

function Arena.raise(tris, k, S)
	local out = Arena.lay(tris, k)
	for _, q in ipairs(out) do q.z = q.z + S.z(q.x, q.y) end
	return out
end

-- triangles (corners in threes) laid on the ground g; put(corner, its height)
function drape(all, g, put, piece)
	local at, N, S = g.at, g.N, Arena.GRID
	if g.flat then
		for _, q in ipairs(all) do put(q, q[3] + g.level) end
		return
	end
	local function fan(p, i, j, far) -- inside one half of a square the ground is one plane
		if #p < 3 then return end
		local h00, h10, h01, h11 = at[i][j], at[i + 1][j], at[i][j + 1], at[i + 1][j + 1]
		local function z(q)
			local fx, fy = q[1] / S - i, q[2] / S - j
			if far then return q[3] + h11 + (h01 - h11) * (1 - fx) + (h10 - h11) * (1 - fy) end
			return q[3] + h00 + (h10 - h00) * fx + (h01 - h00) * fy
		end
		for c = 2, #p - 1 do put(p[1], z(p[1])) put(p[c], z(p[c])) put(p[c + 1], z(p[c + 1])) end
	end
	for t = 1, #all, 3 do
		local p = { all[t], all[t + 1], all[t + 2] }
		local function span(c)
			local a, b = math.min(p[1][c], p[2][c], p[3][c]), math.max(p[1][c], p[2][c], p[3][c])
			return math.max(-N, math.floor(a / S)), math.min(N, math.max(math.ceil(b / S), math.floor(a / S) + 1)) - 1
		end
		local i0, i1 = span(1)
		local j0, j1 = span(2)
		for i = i0, i1 do
			local col = cut(cut(p, 1, 0, i * S, -1), 1, 0, (i + 1) * S, 1)
			for j = j0, j1 do
				local box = #col > 2 and cut(cut(col, 0, 1, j * S, -1), 0, 1, (j + 1) * S, 1) or col
				if #box > 2 then
					fan(cut(box, 1, 1, (i + j + 1) * S, 1), i, j, false)
					fan(cut(box, 1, 1, (i + j + 1) * S, -1), i, j, true)
				end
			end
		end
		if piece and t % 30 == 1 then piece("ground") end
	end
end

function Arena.fan(at, turn, k, yaw, gfr)
	local x, y, z = ArenaData.gmod(at[1], at[2], at[3])
	local c, s = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
	return (x * c - y * s) * k, (x * s + y * c) * k, z * k, (yaw + math.deg(turn) * gfr) % 360
end

-- KH2's "SpotBlend" (D-BOSS-388): what stands before Sora and has the bit for it (DATA map/hb33.map part "out": Larxene's pillars) is drawn after the effects, with a round soft spot
-- EXE: s = 1.6 times what 200 cm over his feet are in lines; its left edge = his x - s / 2, its upper edge = the x (not the y) of the upper place - s / 4: how high it lies comes
-- from where he is across the screen. FOOTAGE says the same (cr 1.20 to 1.33 fitted, five times better than with his y; ap 239.4: he is hidden, the spot lies under him)
-- The screen is 512 x 416, x and y from 1792, 1840 (EXE); on a wide one that is the 4:3 of its middle (FOOTAGE, the same fit)
-- The rim: DATA dk_mask.tm2, 64 x 64, the mean of the pixels so far from its middle, 128 = the pillar alone
Arena.SPOT_UP = 200
Arena.SPOT = {}
for i, p in ipairs({ { 0, 64 }, { 8, 66 }, { 12, 71 }, { 16, 80 }, { 20, 94 }, { 24, 109 }, { 28, 120 }, { 32, 126 }, { 33, 128 } }) do Arena.SPOT[i] = { p[1] / 32, 1 - p[2] / 128 } end
function Arena.spotUp(z, low, high) return z >= low and z <= high and z or (low + high) / 2 end
function Arena.spot(x1, y1, x2, y2, w, h)
	local ux, uy = h * 4 / 3 / 512, h / 416
	local s = (y1 - y2) / uy * 1.6
	if not (s >= 1 and s < 1e5 and x1 == x1 and x2 == x2) then return nil end
	return x1, ((x2 - w / 2) / ux + 256 - s / 4 + 1792 - 1840 + s / 2) * uy, s / 2 * ux, s / 2 * uy
end
function Arena.split(tris, spots)
	local out, w = {}, ArenaData.ROOM_VERT
	for i = 1, #spots do out[i] = {} end
	for a = 1, #tris, 3 * w do
		local l, f = (tris[a] + tris[a + w] + tris[a + 2 * w]) / 3, (tris[a + 2] + tris[a + w + 2] + tris[a + 2 * w + 2]) / 3
		local best, far = 1, math.huge
		for i, s in ipairs(spots) do
			local d = (s[1] - l) ^ 2 + (s[2] - f) ^ 2
			if d < far then best, far = i, d end
		end
		local t = out[best]
		for k = a, a + 3 * w - 1 do t[#t + 1] = tris[k] end
	end
	return out
end

function Arena.gain(x) return x < 1 and math.max(x, 0) ^ (1 / 2.2) or x end -- (cl_fx.lua shine: the engine makes ^2.2 of a $color2 up to 1, a larger one stays)

function Arena.near(ex, ey, ez, cx, cy, cz)
	local s = Arena.NEAR
	return ex + (cx - ex) * s, ey + (cy - ey) * s, ez + (cz - ez) * s, s
end

return Arena
