-- His feet on stairs and slopes (docs D-FEET-1; user, 2026-12-26). Pure: no GMod globals, plain numbers, no garbage. Glue: cl_feet.lua. Units: Source's.
-- KH2 (EXE; DATA P_EX100.mdlx and P_EX110.mdlx, collision rows of type 10): on the ground, in every motion, a line goes straight down from
-- a thigh's length and a sole's height over each ankle to its sole; where it meets the ground before that, the ankle goes that high and the leg bends. A foot is only ever raised.
-- He himself stands on one line under his middle (EXE). Garry's Mod carries him on the highest point under a box 32 u wide, so first he comes down (ours).
--   st = Feet.new()                          one a player
--   Feet.down(st, x, y, z, line, ctx, dt, on) -> u    once a picture: how much lower he is drawn. x, y, z = where the box has him; on = he stands on the ground.
--       line(ctx, x, y, top, bottom) -> height, the height of its normal | nil: the ground there
--   rig = Feet.rig(n, name(i), parent(i)) | nil       { legs = { leg, .. }, hands = { .. } } (Anti Form's, on all fours); leg = { hip, knee, ankle, toes | nil, sole, up = { bones }, mid, low }
--   Feet.reach(B, leg) -> u                  how far over his ankle the line begins, without the sole
--   Feet.raise(ankle, ground | nil, sole, reach) -> u   KH2's rule
--   Feet.soft(st, i, h, dt, soft) -> h       the ground under foot i (against his own height), eased where it steps (ours); soft = false: KH2, at once
--   Feet.lean(st, i, t, dt) -> t              how steep the ground lies along his shoe (rise by way), eased
--   Feet.tilt(B, leg, t)                     the shoe turned about the ankle so that it lies so (ours: KH2 leaves it level)
--   Feet.lift(B, leg, u)                     the ankle u higher. B[bone] = its matrix (twelve numbers by rows), changed in place
local Feet = {}

local CM = 1 / 2.54
Feet.SOLE = 15 -- cm. DATA: P_EX100 bones 12, 41, P_EX110 bone 8 (its other one 16)
local PALM = 4 -- cm. DATA: P_EX100_HTLF bones 79, 171
Feet.TIP = 1.5 -- the tip of his shoe, from the ankle: so many times as far as the toes' joint (P_EX100's shape)
local LEGS = { { "b011", "b012", "b013", Feet.SOLE, "b017" }, { "b040", "b041", "b042", Feet.SOLE, "b046" } }
local HANDS = { { "b078", "b079", "b080", PALM }, { "b170", "b171", "b172", PALM } }

-- ---- down onto the ground
local UP, SINK = 10, 40   -- u: looked for from so far over the box's foot to so far under it (stairs of 45 degrees: the lowest under the box lies 32 under the highest)
local STEEP = 0.7         -- a floor's normal: steeper is a wall (Source's own)
local RING, WIDE = 8, 15  -- places round his middle, u from it: just inside the box
local FALL = 18           -- u: deeper he cannot step down but falls (Garry's Mod's own)
local JUMP = 24           -- u: more in one picture is no step: he was put there
local EVEN = 0.5          -- u: less is flat
local ROUGH = 0.5         -- s: so long after a step he is looked round at in every picture
local STILL = 0.25        -- s: standing still, asked again after so long
local FADE = 10           -- 1/s: on and off the ground
local CALM = 10           -- 1/s: a jump that is left is taken so
local PX, PY = {}, {}
for i = 1, RING do
	local a = (i - 1) * 2 * math.pi / RING + 0.13 -- (turned a little: no two of them pass a straight edge at once)
	PX[i], PY[i] = math.cos(a) * WIDE, math.sin(a) * WIDE
end

local HALVES = RING / 2 * WIDE * WIDE -- (the sum of their squares along any way)

function Feet.new() return { w = 0, low = 0, off = 0, rough = 0, turn = 0, age = 0, h = {}, t = {} } end

-- the height he is to stand at | nil: nothing under his middle; true = a slope (its height goes with him: no step). On stairs st.gx, st.gy = how steep they are
local function ground(st, x, y, z, line, ctx)
	st.gx, st.gy = 0, 0 -- (first: with no answer too)
	local h, nz = line(ctx, x, y, z + UP, z - SINK)
	if not h or nz < STEEP then return nil end
	h = math.min(h, z)
	if nz < 0.999 then return h, true end
	if z - h > EVEN then st.rough = ROUGH end
	local sum, n, top, all = h, 1, h, st.rough > 0
	local sx, sy, between = 0, 0, z - h <= FALL
	local low, mid = h, false -- the lowest round him; something half way down to it (stairs, not an edge)
	for i = 1, all and RING or 2 do
		local k = all and i or (st.turn + (i - 1) * RING / 2) % RING + 1
		local g, gz = line(ctx, x + PX[k], y + PY[k], z + UP, z - SINK)
		if g and gz >= STEEP and g <= z + EVEN then
			sum, n, top = sum + g, n + 1, math.max(top, g)
			sx, sy = sx + PX[k] * (g - h), sy + PY[k] * (g - h)
			if math.abs(g - h) > EVEN then st.rough = ROUGH end
			between = between or g > h + 2 and g < z - 2
			mid = mid or g < h - 2 and g > h - FALL
			low = math.min(low, g)
		end
	end
	st.turn = (st.turn + 1) % RING
	if not all then return h end
	if not between then return nil end -- the edge of a crate, not stairs: he will fall from it, and is not on the ground before
	-- the ramp through the stairs: the mean of what lies under him. Lower than his own step only by as much as others stand higher (a platform's edge has none)
	if n == RING + 1 and (h - low <= FALL or mid) then st.gx, st.gy = sx / HALVES, sy / HALVES end
	return math.max(sum / n, h - (top - h))
end

function Feet.down(st, x, y, z, line, ctx, dt, on)
	if on then
		if st.z and math.abs(z - st.z) > JUMP then st.want, st.off = nil, 0 end
		local dx = st.x and math.sqrt((x - st.x) ^ 2 + (y - st.y) ^ 2) or 0
		st.age = st.age + dt
		if st.on and st.want and dx < 0.01 and math.abs(z - st.z) < 0.01 and st.age < STILL and st.rough <= 0 then
			-- (nothing new to ask)
		else
			local h, ramp = ground(st, x, y, z, line, ctx)
			h = h or z
			-- what goes beyond the stairs' own climb is a jump: taken softly
			if st.on and st.want and not (ramp and st.ramp) and dx < 40 then -- (from the flat onto a ramp too: there the ramp ahead had lifted him a little)
				local rest = h - st.want - st.gx * (x - st.x) - st.gy * (y - st.y)
				if math.abs(rest) < JUMP then st.off = st.off + rest end
			end
			st.want, st.age, st.ramp = h, 0, ramp
		end
		st.rough = math.max(st.rough - dt, 0)
		st.off = st.off * math.exp(-CALM * dt)
		if math.abs(st.off) < 0.01 then st.off = 0 end
		st.w = math.min(st.w + FADE * dt, 1)
		st.full = math.max(z - st.want + st.off, 0)
		st.x, st.y, st.z = x, y, z
	else
		st.w, st.want, st.x, st.off, st.rough = math.max(st.w - FADE * dt, 0), nil, nil, 0, 0
	end
	st.on = on
	st.low = st.w > 0 and (st.full or 0) * st.w or 0
	return st.low
end

-- ---- the legs
local function chain(def, id, n, parent)
	local hip, knee, ankle = id[def[1]], id[def[2]], id[def[3]]
	if not (hip and knee and ankle) then return nil end
	local leg = { hip = hip, knee = knee, ankle = ankle, toes = def[5] and id[def[5]], sole = def[4] * CM, up = {}, mid = {}, low = {} }
	for i = 0, n - 1 do
		local b, to = i, nil
		while b and b >= 0 and not to do
			to = b == ankle and leg.low or b == knee and leg.mid or b == hip and leg.up or nil
			b = parent(b)
		end
		if to then to[#to + 1] = i end
	end
	return leg
end
function Feet.rig(n, name, parent)
	local id = {}
	for i = 0, n - 1 do id[name(i)] = i end
	local rig = { legs = {}, hands = {} }
	for _, d in ipairs(LEGS) do rig.legs[#rig.legs + 1] = chain(d, id, n, parent) end
	for _, d in ipairs(HANDS) do rig.hands[#rig.hands + 1] = chain(d, id, n, parent) end
	return (rig.legs[1] or rig.hands[1]) and rig or nil
end

function Feet.reach(B, leg)
	local h, k = B[leg.hip], B[leg.knee]
	return math.sqrt((h[4] - k[4]) ^ 2 + (h[8] - k[8]) ^ 2 + (h[12] - k[12]) ^ 2)
end
function Feet.raise(ankle, g, sole, reach)
	if not g then return 0 end
	local up = g + sole - ankle
	return up > 0 and up <= reach + 2 * sole and up or 0
end

local EASE = 22 -- 1/s: two thirds of a step in about three pictures of 60 (GUESS, ours)
function Feet.soft(st, i, h, dt, soft)
	local was = st.h[i]
	if soft and was then h = was + (h - was) * (1 - math.exp(-EASE * dt)) end
	st.h[i] = h
	return h
end

-- m turned about the place c so that the way a comes to lie on the way b (both of length 1), then its place put to p + (what it was from c)
local function swing(B, list, cx, cy, cz, px, py, pz, ax, ay, az, bx, by, bz)
	local vx, vy, vz, c = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx, ax * bx + ay * by + az * bz
	local k = 1 / math.max(1 + c, 1e-6)
	local r1, r2, r3 = c + vx * vx * k, vx * vy * k - vz, vx * vz * k + vy
	local r4, r5, r6 = vx * vy * k + vz, c + vy * vy * k, vy * vz * k - vx
	local r7, r8, r9 = vx * vz * k - vy, vy * vz * k + vx, c + vz * vz * k
	for i = 1, #list do
		local m = B[list[i]]
		local a1, a2, a3, a5, a6, a7, a9, a10, a11 = m[1], m[2], m[3], m[5], m[6], m[7], m[9], m[10], m[11]
		m[1], m[2], m[3] = r1 * a1 + r2 * a5 + r3 * a9, r1 * a2 + r2 * a6 + r3 * a10, r1 * a3 + r2 * a7 + r3 * a11
		m[5], m[6], m[7] = r4 * a1 + r5 * a5 + r6 * a9, r4 * a2 + r5 * a6 + r6 * a10, r4 * a3 + r5 * a7 + r6 * a11
		m[9], m[10], m[11] = r7 * a1 + r8 * a5 + r9 * a9, r7 * a2 + r8 * a6 + r9 * a10, r7 * a3 + r8 * a7 + r9 * a11
		local x, y, z = m[4] - cx, m[8] - cy, m[12] - cz
		m[4], m[8], m[12] = px + r1 * x + r2 * y + r3 * z, py + r4 * x + r5 * y + r6 * z, pz + r7 * x + r8 * y + r9 * z
	end
end

function Feet.lift(B, leg, u)
	local h, k, a = B[leg.hip], B[leg.knee], B[leg.ankle]
	local hx, hy, hz, kx, ky, kz, ax, ay, az = h[4], h[8], h[12], k[4], k[8], k[12], a[4], a[8], a[12]
	local tx, ty, tz = kx - hx, ky - hy, kz - hz
	local sx, sy, sz = ax - kx, ay - ky, az - kz
	local L1, L2 = math.sqrt(tx * tx + ty * ty + tz * tz), math.sqrt(sx * sx + sy * sy + sz * sz)
	local dx, dy, dz = ax - hx, ay - hy, az + u - hz
	local D = math.sqrt(dx * dx + dy * dy + dz * dz)
	if L1 < 1e-3 or L2 < 1e-3 or D < 1e-3 then return end
	dx, dy, dz = dx / D, dy / D, dz / D
	D = math.max(math.min(D, L1 + L2 - 1e-3), math.abs(L1 - L2) + 1e-3)
	-- the knee stays on the side it is on (KH2: a constraint of the motion says where it points)
	local along = tx * dx + ty * dy + tz * dz
	local ox, oy, oz = tx - along * dx, ty - along * dy, tz - along * dz
	local l = math.sqrt(ox * ox + oy * oy + oz * oz)
	if l < 1e-3 then -- a straight leg: forwards for a foot, by the ankle's own toes
		local t = leg.low[2] and B[leg.low[2]]
		ox, oy, oz = t and t[4] - ax or 1, t and t[8] - ay or 0, 0
		along = ox * dx + oy * dy
		ox, oy, oz = ox - along * dx, oy - along * dy, -along * dz
		l = math.max(math.sqrt(ox * ox + oy * oy + oz * oz), 1e-6)
	end
	local x = (L1 * L1 - L2 * L2 + D * D) / (2 * D)
	local y = math.sqrt(math.max(L1 * L1 - x * x, 0)) / l
	local nx, ny, nz = dx * x + ox * y, dy * x + oy * y, dz * x + oz * y -- the knee, from the hip
	local ex, ey, ez = hx + dx * D, hy + dy * D, hz + dz * D             -- the ankle
	local qx, qy, qz = ex - hx - nx, ey - hy - ny, ez - hz - nz
	swing(B, leg.up, hx, hy, hz, hx, hy, hz, tx / L1, ty / L1, tz / L1, nx / L1, ny / L1, nz / L1)
	swing(B, leg.mid, kx, ky, kz, hx + nx, hy + ny, hz + nz, sx / L2, sy / L2, sz / L2, qx / L2, qy / L2, qz / L2)
	for i = 1, #leg.low do
		local m = B[leg.low[i]]
		m[4], m[8], m[12] = m[4] + ex - ax, m[8] + ey - ay, m[12] + ez - az
	end
end

local STEEPEST = math.tan(math.rad(35))
function Feet.lean(st, i, t, dt)
	local was = st.t[i] or 0
	t = was + (math.max(math.min(t, STEEPEST), -STEEPEST) - was) * (1 - math.exp(-14 * dt))
	if math.abs(t) < 0.005 then t = 0 end
	st.t[i] = t
	return t
end
function Feet.tilt(B, leg, t)
	local a, e = B[leg.ankle], B[leg.toes]
	local x, y, z = a[4], a[8], a[12]
	local dx, dy = e[4] - x, e[8] - y
	local d = math.sqrt(dx * dx + dy * dy)
	if d < 1 then return end -- (he stands on its tip)
	dx, dy = dx / d, dy / d
	local c = 1 / math.sqrt(1 + t * t)
	swing(B, leg.low, x, y, z, x, y, z, dx, dy, 0, dx * c, dy * c, t * c)
end

return Feet
