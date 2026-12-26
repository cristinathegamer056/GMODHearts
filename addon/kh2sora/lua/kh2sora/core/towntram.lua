-- The tram of Tram Common: where it is at a time, when it stops and goes, what it does with who stands on it or in its way. Pure: no GMod globals (tests/test_towntram.lua).
-- Used by sh_towntram.lua, sv_towntram.lua, cl_towntram.lua. Table: gen/town_<key>.lua `tram` (builder/town/tram.py, which has KH2's sources for the way):
-- { step = u, way = { x, y, z, yaw, .. } a row for each step, closed, lo, hi = its solid }. Units and axes are Garry's Mod's, from the area's middle; lo, hi from its place, x ahead.
--   Tram.check(t) -> true | nil, why
--   Tram.pose(t, s, out) -> out          its place `s` u on along the way: { x, y, z, yaw (degrees), c, s (cosine, sine) }
-- A stretch g = { t0, s0, v0, v1 }: from the time t0 (s, CurTime) on, at s0, from the speed v0 to v1 (u a GFR). The server says a new one only when something changes, so
-- all PCs and the server have it at the same place at the same time and nothing is sent while it drives. v1 = 0: it stands from t0 on, at once; v0 is what it came with, for who
-- has not heard the stretch before (he joins in that moment):
--   Tram.at(t, g, time, was) -> s, v     was = the stretch before it, for times before t0 (none: it had driven at v0)
--   Tram.brain() -> b ; Tram.think(t, b, g, now, lead, sees) -> a new stretch | nil      the server, each tick. lead = s until it counts, so that it is on every PC before then. sees =
--        { people = { { x, y, z }, .. } players, others = { {x, y, z}, .. } other living ones, ridden = somebody stands on it, unseen = nobody sees it }
--        places are feet, in the area. people[i].left = he stood on it until now
-- KH2 (its script, DATA F_TT000.mdlx, L = its labels; lengths in cm, times in GFR of 1/60 s, EXE):
--   it stops at once when the player's feet are in one of two circles ahead of it, or somebody else who stands on the ground is right before it (L3459, L3652, L3894); it goes on
--   when that has been over for 20 GFR, the circles a little wider while it waits (L4317). Also when the player jumps off ahead of it (L655)
--   it drives 2.5 x 2 a GFR, and 6 x 2 while the player stands on it or it is out of the picture (L1052, L3459), and it starts softly (L1948 trap_obj_hover 0.85)
--   Ours with more than one player (D-TOWN-20): anybody's feet count, one rider is enough, out of the picture = out of everybody's
--   Tram.seen(p, ex, ey, ez, dx, dy, dz) -> bool        may somebody with his eyes there see it. A server knows no camera: rather yes than no
--   Tram.carry(a, b, x, y, z) -> x, y, z, turn           who stood there when it was at a, is there when it is at b (EXE: with its matrix, he turns with it)
--   Tram.above(t, p, x, y, z, up) -> bool                 over its roof, his feet from a little under it to `up` over it
--   Tram.out(t, p, x, y, z, half, tall) -> dx, dy | nil   a body of 2 x half, tall high, feet there, stands in it: the shortest way out to a side
local Tram = {}

local CM = 1 / 2.54 -- core/units.lua
local GFR = 60
Tram.SLOW, Tram.FAST = 5 * CM, 12 * CM -- u a GFR
Tram.EASE, Tram.EVERY = 0.85, 2 -- what stays of the old speed; GFR (EXE)
Tram.AFTER = 20 -- GFR
local AHEAD, GO, WAIT = { 300 * CM, 400 * CM }, 220 * CM, 280 * CM -- the circles
local OTHER_GO, OTHER_WAIT, SIDE, LEVEL = 200 * CM, 280 * CM, 150 * CM, 30 * CM
local UP, DOWN = 350 * CM, 50 * CM -- feet over and under the ground it drives on
local NOSE = 384.9 * CM -- from its middle
local MANY, ROW = 20000, 4

local floor, sqrt, abs, max, min = math.floor, math.sqrt, math.abs, math.max, math.min

-- ---------------------------------------------------------------- the table
local function number(v, most) return type(v) == "number" and v == v and abs(v) <= most end
function Tram.check(t)
	if type(t) ~= "table" or not number(t.step, 1000) or t.step <= 0 then return nil, "no table" end
	local w = t.way
	if type(w) ~= "table" or #w % ROW ~= 0 or #w < 3 * ROW or #w > MANY * ROW then return nil, "its way" end
	for i = 1, #w do if not number(w[i], 8192) then return nil, "its way" end end
	for _, k in ipairs({ "lo", "hi" }) do
		if type(t[k]) ~= "table" or #t[k] ~= 3 then return nil, "its solid" end
		for i = 1, 3 do if not number(t[k][i], 1024) then return nil, "its solid" end end
	end
	for i = 1, 3 do if t.hi[i] - t.lo[i] < 1 then return nil, "its solid" end end
	return true
end

-- ---------------------------------------------------------------- where it is
function Tram.pose(t, s, out)
	out = out or {}
	local w = t.way
	local n = #w / ROW
	local k = s / t.step % n
	local i = floor(k)
	if i >= n then i, k = 0, 0 end -- (rounding)
	local f, a, b = k - i, i * ROW, (i + 1) % n * ROW
	for c = 1, 3 do out[c] = w[a + c] + (w[b + c] - w[a + c]) * f end
	local yaw = w[a + 4] + ((w[b + 4] - w[a + 4] + 180) % 360 - 180) * f
	out.yaw = (yaw + 180) % 360 - 180
	out.c, out.s = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
	return out
end

-- KH2 has a new speed every 2 GFR; between two of them it drives on evenly
local function drive(v0, v1, gfr)
	if v0 == v1 then return v1 * gfr, v1 end
	local n = floor(gfr / Tram.EVERY)
	local left = (v0 - v1) * Tram.EASE ^ n -- of the difference, after n of them
	local way = Tram.EVERY * (n * v1 + ((v0 - v1) - left) * Tram.EASE / (1 - Tram.EASE))
	local v = v1 + left * Tram.EASE
	return way + (gfr - n * Tram.EVERY) * v, v
end
function Tram.at(t, g, time, was)
	local gfr = (time - g.t0) * GFR
	if gfr < 0 then
		if was then return Tram.at(t, was, time) end
		return g.s0 + g.v0 * gfr, g.v0
	end
	if g.v1 == 0 then return g.s0, 0 end
	local way, v = drive(g.v0, g.v1, gfr)
	return g.s0 + way, v
end

-- ---------------------------------------------------------------- when it stops
local function own(p, x, y) -- a place of the area in its axes
	local dx, dy = x - p[1], y - p[2]
	return p.c * dx + p.s * dy, p.c * dy - p.s * dx
end
local function fled(t, p, sees) -- somebody has jumped off ahead of it
	local mid = (t.lo[1] + t.hi[1]) / 2
	for _, q in ipairs(sees.people) do
		if q.left then
			local x, y = own(p, q[1], q[2])
			if x - mid > NOSE and abs(y) < SIDE then return true end
		end
	end
	return false
end
local function barred(t, p, sees, waits)
	local ground = p[3] + t.lo[3]
	for _, q in ipairs(sees.people) do
		local x, y = own(p, q[1], q[2])
		local h, r = q[3] - ground, waits and WAIT or GO
		if h > -DOWN and h < UP then
			for _, a in ipairs(AHEAD) do if (x - a) * (x - a) + y * y < r * r then return true end end
		end
	end
	local r = waits and OTHER_WAIT or OTHER_GO
	for _, q in ipairs(sees.others) do
		local x, y = own(p, q[1], q[2])
		if abs(q[3] - ground) < LEVEL and abs(y) < SIDE and (x - AHEAD[1]) ^ 2 + y * y < r * r then return true end
	end
	return false
end

function Tram.brain() return { pose = {} } end
function Tram.think(t, b, g, now, lead, sees)
	local gone = (now - (b.last or now)) * GFR
	b.last = now
	local p = Tram.pose(t, Tram.at(t, g, now), b.pose)
	b.fled = b.fled or fled(t, p, sees) -- (one tick only says so: not lost when the last word does not count yet)
	if g.t0 > now then return nil end
	local round = #t.way / ROW * t.step
	local function say(v1)
		local at = now + lead
		local s, v = Tram.at(t, g, at)
		return { t0 = at, s0 = s % round, v0 = v, v1 = v1 }
	end
	local want = (sees.ridden or sees.unseen) and Tram.FAST or Tram.SLOW
	local no = b.fled or barred(t, p, sees, b.waits ~= nil)
	b.fled = false
	if b.waits then
		b.waits = no and Tram.AFTER or b.waits - gone
		if b.waits > 0 then return nil end
		b.waits = nil
		return say(want)
	end
	if no then
		b.waits = Tram.AFTER
		return say(0)
	end
	if abs(want - g.v1) > 1e-3 then return say(want) end -- (the engine keeps the stretch in small numbers)
	return nil
end

local BEHIND, CLOSE, WIDE = 200, 400, 0.42 -- u, u, cosine: his camera may stand so far behind his eyes; nearer it is always seen; half of what he sees, and more (ours)
function Tram.seen(p, ex, ey, ez, dx, dy, dz)
	local x, y, z = p[1] - ex, p[2] - ey, p[3] + 80 - ez
	if x * x + y * y + z * z < CLOSE * CLOSE then return true end
	x, y, z = x + dx * BEHIND, y + dy * BEHIND, z + dz * BEHIND
	return x * dx + y * dy + z * dz > WIDE * sqrt(x * x + y * y + z * z)
end

-- ---------------------------------------------------------------- who stands on it, who stands in it
function Tram.carry(a, b, x, y, z)
	local lx, ly = own(a, x, y)
	return b[1] + b.c * lx - b.s * ly, b[2] + b.s * lx + b.c * ly, z + b[3] - a[3], (b.yaw - a.yaw + 180) % 360 - 180
end

function Tram.above(t, p, x, y, z, up)
	local lx, ly = own(p, x, y)
	local h = z - p[3] - t.hi[3]
	return h > -4 and h < up and lx > t.lo[1] and lx < t.hi[1] and ly > t.lo[2] and ly < t.hi[2]
end

local EPS, SOLE = 0.05, 2 -- u: past its side; feet so little under its roof stand on it
function Tram.out(t, p, x, y, z, half, tall)
	if z >= p[3] + t.hi[3] - SOLE or z + tall <= p[3] + t.lo[3] then return nil end
	local lx, ly = own(p, x, y)
	local e = half * (abs(p.c) + abs(p.s)) -- (a player's box does not turn)
	local a, b, c, d = t.hi[1] + e - lx, lx - t.lo[1] + e, t.hi[2] + e - ly, ly - t.lo[2] + e
	local m = min(a, b, c, d)
	if m <= 0 then return nil end
	m = m + EPS
	local ox, oy = 0, 0
	if m - EPS == a then ox = m elseif m - EPS == b then ox = -m elseif m - EPS == c then oy = m else oy = -m end
	return p.c * ox - p.s * oy, p.s * ox + p.c * oy
end

return Tram
