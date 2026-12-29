-- Where a boss is hit: the balls on his bones (bossodd work round 3, D-BOSS-44). KH2 tests an attack on his collision rows of type 2
-- (EXE makes the list obj+0x640, EXE fills it each frame from his posed bones, EXE finds the first one an attack
-- meets), DATA <obj>.mdlx; the lock-on part (type 3) and the push body (type 1) are others (core/actor.lua). The server has no skeleton, so
-- the build gives every motion its balls' middles by GFR (builder/gmod/bossdata.py `hurt`). Pure: no GMod globals.
-- Under GMod: include("kh2sora/core/bossbody.lua"); LuaJIT: require("kh2sora.core.bossbody").
--   BossBody.new(rows[, key]) -> b | nil       key = the motion's track they are in ("hurt"; "guard": BossObj.guards); rows = the gen's hurt { { bone, r, arg[, shape = 0, h] } .. } in the file's order; none = a build without them
--       with an h: no ball but an upright ellipsoid (Dusk's arms), r to every side and h up and down, however the bone is turned (EXE)
--   BossBody.frame(b, o) -> pose | nil         once per KH2 frame of o (core/bossobj.lua): { x, y, z, x, y, z, .. } KH cm from his object, his own
--       axes (+x left, +y up, +z ahead). During a blend between the pose he had when it began and the start frame, t / b (EXE; the
--       bones' turns there, the balls' places here: GUESS-light). A slot he has not: the last pose. nil: this motion has none
--   BossBody.place(b, pose, x, y, z, yaw) -> balls   { { x, y, z, r[, h] } .. } in GMod units, his object at x, y, z, turned to yaw (GMod degrees)
--   BossBody.touch(balls, c, r[, h]) -> index | nil   the first ball that the attack at c meets: a sphere r, or an upright ellipsoid r, h
--       (EXE: the two radii added, the two half heights added)
--   BossBody.nearest(ball, c) -> { x, y, z }   the point of the ball nearest c (c itself when inside); an ellipsoid: where the line from its middle to c
--       leaves it
--   BossBody.box(balls) -> mins, maxs          the box round them all
local Units
if include then Units = include("kh2sora/core/units.lua") else Units = require("kh2sora.core.units") end

local BossBody = { khcm = Units.u_to_khcm }
local floor, min, max = math.floor, math.min, math.max

function BossBody.new(rows, key)
	if type(rows) ~= "table" or not rows[1] then return nil end
	return { rows = rows, n = #rows * 3, key = key }
end

-- the track at time t, straight between two GFR
local function at(tr, n, t)
	local last = (#tr + 1) / n - 1 -- (0-based)
	t = max(0, min(t, last))
	local a = floor(t)
	local k, i, j, p = t - a, a * n - 1, min(a + 1, last) * n - 1, {} -- (not { unpack(..) }: LuaJIT compiles that anew over and over, tests/test_mobs2speed.lua)
	for q = 1, n do p[q] = tr[i + q] + (tr[j + q] - tr[i + q]) * k end
	return p
end

function BossBody.frame(b, o)
	local m = o.motion
	if m.none then return b.last end
	if m.n ~= b.start then b.start, b.from = m.n, b.last end
	local tr, p = m[b.key or "hurt"], nil
	if tr then
		p = at(tr, b.n, m.blend > 0 and m.t0_gfr or m.t)
		if m.blend > 0 and b.from then
			local k = min(m.t / m.blend, 1)
			for q = 1, b.n do p[q] = b.from[q] + (p[q] - b.from[q]) * k end
		end
	end
	b.last = p
	return p
end

function BossBody.place(b, pose, x, y, z, yaw)
	local s, c, out = math.sin(math.rad(yaw)), math.cos(math.rad(yaw)), {}
	for i, r in ipairs(b.rows) do
		local l, u, f = Units.khcm_to_u(pose[i * 3 - 2]), Units.khcm_to_u(pose[i * 3 - 1]), Units.khcm_to_u(pose[i * 3])
		out[i] = { x = x + f * c - l * s, y = y + f * s + l * c, z = z + u, r = Units.khcm_to_u(r.r), h = r.h and Units.khcm_to_u(r.h) or nil }
	end
	return out
end

function BossBody.touch(balls, c, r, h)
	for i, b in ipairs(balls) do
		local x, y, z, w, v = c.x - b.x, c.y - b.y, c.z - b.z, r + b.r, (h or r) + (b.h or b.r)
		if (x * x + y * y) / (w * w) + z * z / (v * v) < 1 then return i end
	end
	return nil
end

function BossBody.nearest(b, c)
	local x, y, z = c.x - b.x, c.y - b.y, c.z - b.z
	local k
	if b.h then
		local d = math.sqrt((x * x + y * y) / (b.r * b.r) + z * z / (b.h * b.h))
		k = d > 1 and 1 / d or 1
	else
		local d = math.sqrt(x * x + y * y + z * z)
		k = d > b.r and b.r / d or 1
	end
	return { x = b.x + x * k, y = b.y + y * k, z = b.z + z * k }
end

function BossBody.box(balls)
	local a, b = { x = math.huge, y = math.huge, z = math.huge }, { x = -math.huge, y = -math.huge, z = -math.huge }
	for _, p in ipairs(balls) do
		for k in pairs(a) do
			local r = k == "z" and p.h or p.r
			a[k], b[k] = min(a[k], p[k] - r), max(b[k], p[k] + r)
		end
	end
	return a, b
end

return BossBody
