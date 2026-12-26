-- Sora in deep water: a motion of our own (D-EM-3; user, 2026-12-25: "it looks like he is gliding underwater"). KH2 has no swimming for this body (Atlantica's Sora is
-- another one), so his arms, legs, back and head are posed here, over whatever KH2 pose the body is in: a breaststroke while he moves, treading water on the spot.
-- All of it is one calculation on his bones' matrices, so it is the same for Sora, Roxas, every costume and every Drive Form (they share one skeleton), and nothing of it is KH2 data:
-- bones are known by name, lengths and the bones' own axes are read from the body itself. Pure: no GMod globals; cl_swim.lua is the glue.
--   st = Swim.new(seed)                      one a player; from networked values only, so everybody sees about the same
--   Swim.step(st, dt, deep, vh, vz, yaw) -> bool     deep = he swims (not: wades, stands, climbs); vh / vz = his speed level and up, u/s; yaw = where he looks (rad: he leans
--       into a turn). true: there is something to pose
--   rig = Swim.rig(n, name(i), parent(i)) | nil   bones 0 .. n - 1; nil: not this skeleton
--   Swim.pose(rig, st, B, ox, oy, oz, yaw)      B = the bones' world matrices, 12 numbers a bone (rows x, y, z: forward, left, up, place) at i * 12 + 1; changed in place.
--       ox, oy, oz = his feet, yaw = where he looks (rad)
-- Joints: worked out once from where foot and hand are to be, then kept as each joint's own turn and bend: however treading and
-- stroke are mixed, a knee bends as a knee. In the short fade from and to KH2's own pose the bones' axes are mixed instead: there it bends to its side, not exactly on its hinge.
local Swim = {}

-- a stroke's time at the speed Garry's Mod swims with (REF): MOVE s for arms and legs, GLIDE s more stretched out; faster = the glide goes first (ours)
Swim.REF = 157
Swim.TREAD, Swim.SCULL, Swim.BOB = 0.62, 0.4, 0.27 -- turns a second on the spot: the legs, the hands, the body's rise and sink
Swim.LEVEL, Swim.UPRIGHT = 80, 9 -- deg his back leans forward: swimming level, treading
Swim.TILT = 65 -- deg: how far he turns up and down with his way
Swim.BANK, Swim.BANK_PER = 24, 0.16 -- deg he leans into a turn at most; deg for each deg/s
Swim.STRAIGHT = 0.985 -- of a limb's length: as far as it is ever stretched
-- how fast each weight comes: 1/s of a critically damped spring (it starts and ends softly, also when it turns round half way); 95 % after 4.7 / this
Swim.SOFT = { into = 11, out = 15, mix = 9, tilt = 8, bank = 7, speed = 10 }
-- moving: faster than this. Who only sinks (about 50 u/s) treads water
local LEVEL_V, UP_V, DOWN_V = 20, 40, 75
function Swim.times(v) -- s of movement, s of glide
	local x = math.max(0.3, math.min(2.2, v / Swim.REF))
	return 1.12 - 0.20 * x, math.max(0.10, 0.74 - 0.29 * x)
end

local MAIN = { -- bone, the bone it points to; a parent before its children
	{ "b000" }, { "b002", "b003" }, { "b065", "b066" }, { "b066", "b067" }, { "b067", "b068" }, { "b137", "b138" }, { "b140", "b141" },
	{ "b011", "b012" }, { "b012", "b013" }, { "b015", "b017" }, { "b040", "b041" }, { "b041", "b042" }, { "b044", "b046" },
	{ "b078", "b079" }, { "b079", "b080" }, { "b080", "b086" }, { "b170", "b171" }, { "b171", "b172" }, { "b172", "b178" },
}
local ROOT, PELVIS, SPINE1, SPINE2, CHEST, NECK, HEAD, LTHIGH, LSHIN, LFOOT, RTHIGH, RSHIN, RFOOT, LARM, LFORE, LHAND, RARM, RFORE, RHAND =
	1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19

-- ------------------------------------------------------------------ the two motions
-- Places are in the chest's / the hips' own axes: up (to the head), front (his belly's side), out (away from the middle), in parts of the whole arm / leg, from the
-- shoulder / the hip. Each row: when in the stroke, then the values. A stroke: the hands press out and round, quickly - under the chest, he breathes - they reach forward
-- while the heels come up and the legs whip round and together - stretched out he glides, never quite still
local HAND = { -- hand: up, front, out; elbow's side: up, front, out; palm / fingers: up, front, out
	{ 0.00,  0.91, 0.33, -0.04,  0.0, 0.5, 1.0,   1.0, 0.10, 0.02 }, -- (under his chin, not through his face: his head is big and his arms are short)
	{ 0.10,  0.88, 0.27, 0.14,   0.1, 0.2, 1.0,   0.9, 0.25, 0.4 },
	{ 0.21,  0.68, 0.25, 0.56,   0.2, -0.1, 1.0,  0.7, 0.6, 0.4 },
	{ 0.31,  0.26, 0.44, 0.62,   0.4, -0.3, 1.0,  0.2, 1.0, 0.0 },
	{ 0.39, -0.02, 0.54, 0.30,  -0.2, -0.3, 1.0,  0.4, 0.7, -0.6 },
	{ 0.46,  0.08, 0.54, -0.02, -0.6, 0.0, 0.9,   0.9, 0.4, -0.5 },
	{ 0.56,  0.44, 0.50, -0.10, -0.5, 0.4, 0.8,   1.0, 0.1, -0.1 },
	{ 0.68,  0.79, 0.40, -0.07, -0.2, 0.5, 0.9,   1.0, 0.0, 0.0 },
	{ 0.82,  0.92, 0.32, -0.07,  0.0, 0.5, 1.0,   1.0, -0.05, 0.0 },
}
local FOOT = { -- ankle: up, front, out; knee's side: up, front, out; toes: up, front, out
	{ 0.00, -0.955, 0.02, 0.05,  0.0, 1.0, 0.25, -1.0, 0.20, 0.1 },
	{ 0.20, -0.945, 0.00, 0.06,  0.0, 1.0, 0.30, -1.0, 0.10, 0.1 },
	{ 0.36, -0.88, -0.05, 0.08,  0.0, 1.0, 0.45, -1.0, -0.10, 0.2 },
	{ 0.48, -0.62, -0.10, 0.11,  0.0, 0.9, 0.65, -0.7, -0.5, 0.5 },
	{ 0.56, -0.50, -0.07, 0.24,  0.1, 0.7, 0.9,  -0.1, -0.4, 1.0 },
	{ 0.63, -0.59, 0.03, 0.50,   0.1, 0.8, 0.8,  -0.1, 0.0, 1.0 },
	{ 0.70, -0.80, 0.05, 0.43,   0.0, 1.0, 0.5,  -0.7, 0.2, 0.8 },
	{ 0.78, -0.95, 0.03, 0.12,   0.0, 1.0, 0.25, -1.0, 0.4, 0.3 },
	{ 0.87, -0.97, 0.00, 0.045,  0.0, 1.0, 0.25, -1.0, 0.35, 0.1 },
}
local BODY = { -- his back rises with the breath (deg), the head looks up from the back (deg), the hips' height, the surge forward (both in legs), the hips' own dip (deg)
	{ 0.00,  0, 33, 0.010, 0.050,  2 }, { 0.12,  2, 35, -0.010, 0.025, 1 }, { 0.26, 9, 44, -0.020, -0.005, -4 }, { 0.41, 19, 57, 0.030, 0.000, -9 },
	{ 0.52, 13, 50, 0.040, -0.040, -5 }, { 0.64, 3, 36, 0.010, -0.045, 4 }, { 0.76, -3, 28, -0.020, 0.020, 8 }, { 0.88, -2, 29, -0.005, 0.060, 5 },
}
local SAMPLES = 128 -- the curves are worked out once, at so many moments of a stroke
local BLUR = 0.030 -- of a stroke: every curve is rounded by this (a bell), so nothing turns sharply and nothing goes past its keys
local function line(rows, k, t) -- a closed line through the rows' k-th values
	local n = #rows
	local i = n
	for j = 1, n do if rows[j][1] <= t then i = j else break end end
	local function at(j) local q = (j - 1) % n return rows[q + 1][1] + math.floor((j - 1) / n), rows[q + 1][k] end
	local t0, a = at(i - 1) local t1, b = at(i) local t2, c = at(i + 1) local t3, d = at(i + 2)
	local s0, s1, s2 = (b - a) / (t1 - t0), (c - b) / (t2 - t1), (d - c) / (t3 - t2)
	local function slope(p, q) return p * q <= 0 and 0 or 2 * p * q / (p + q) end
	local m1, m2, h = slope(s0, s1), slope(s1, s2), t2 - t1
	local u = (t - t1) / h
	local u2, u3 = u * u, u * u * u
	return b * (2 * u3 - 3 * u2 + 1) + m1 * h * (u3 - 2 * u2 + u) + c * (3 * u2 - 2 * u3) + m2 * h * (u3 - u2)
end
local BELL = {}
do
	local sum, m = 0, math.ceil(BLUR * SAMPLES * 3)
	for i = -m, m do BELL[i] = math.exp(-0.5 * (i / (BLUR * SAMPLES)) ^ 2) sum = sum + BELL[i] end
	for i = -m, m do BELL[i] = BELL[i] / sum end
	BELL.m = m
end
local function round(raw) -- raw[0 .. SAMPLES - 1] of one value -> the same, rounded
	local out = {}
	for i = 0, SAMPLES - 1 do
		local v = 0
		for j = -BELL.m, BELL.m do v = v + raw[(i + j) % SAMPLES] * BELL[j] end
		out[i] = v
	end
	return out
end
local function look(c, t) -- a rounded value at the moment t: a cubic B-spline over the samples, so speed and its change have no step either, over the seam too
	t = t % 1 * SAMPLES
	local i = math.floor(t)
	local u = t - i
	local v = 1 - u
	return (v * v * v * c[(i - 1) % SAMPLES] + (3 * u * u * u - 6 * u * u + 4) * c[i % SAMPLES] + (3 * v * v * v - 6 * v * v + 4) * c[(i + 1) % SAMPLES] + u * u * u * c[(i + 2) % SAMPLES]) / 6
end

local function norm(x, y, z)
	local l = math.sqrt(x * x + y * y + z * z)
	if l < 1e-9 then return 0, 0, 0, 0 end
	return x / l, y / l, z / l, l
end
local function cross(ax, ay, az, bx, by, bz) return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx end

-- A limb as his joints have it: the way of the upper bone, the hinge's axis, how far the joint is bent (rad), so whatever is blended with whatever, it bends as it can.
-- g = where the end is to be, p = the side the joint goes to; a = the upper bone's part of the length
local function solve(o, a, gx, gy, gz, px, py, pz)
	local b = 1 - a
	local dx, dy, dz, d = norm(gx, gy, gz)
	d = math.max(math.abs(a - b) + 0.12, math.min(Swim.STRAIGHT, d))
	local q = px * dx + py * dy + pz * dz
	px, py, pz = norm(px - q * dx, py - q * dy, pz - q * dz)
	local m = (a * a + d * d - b * b) / (2 * d)
	local h = math.sqrt(math.max(0, a * a - m * m))
	o[1], o[2], o[3] = norm(dx * m + px * h, dy * m + py * h, dz * m + pz * h)
	o[4], o[5], o[6] = cross(px, py, pz, dx, dy, dz)
	o[7] = math.pi - math.acos(math.max(-1, math.min(1, (a * a + b * b - d * d) / (2 * a * b))))
	return o
end
-- the curves for a body whose upper arm / thigh are so much of the limb: { arm = 10 curves (way 3, hinge 3, bend, hand 3), leg = the same, body = 5 }
local function curves(arm, leg)
	local T = { arm = {}, leg = {}, body = {} }
	for name, rows in pairs({ arm = HAND, leg = FOOT }) do
		local raw, o = {}, {}
		for k = 1, 10 do raw[k] = {} end
		for i = 0, SAMPLES - 1 do
			local t = i / SAMPLES
			local v = {}
			for k = 2, 10 do v[k] = line(rows, k, t) end
			solve(o, name == "arm" and arm or leg, v[2], v[3], v[4], v[5], v[6], v[7])
			for k = 1, 7 do raw[k][i] = o[k] end
			raw[8][i], raw[9][i], raw[10][i] = norm(v[8], v[9], v[10])
		end
		for k = 1, 10 do T[name][k] = round(raw[k]) end
	end
	for k = 1, 5 do
		local raw = {}
		for i = 0, SAMPLES - 1 do raw[i] = line(BODY, k + 1, i / SAMPLES) end
		T.body[k] = round(raw)
	end
	return T
end

-- treading: the legs like an egg-beater (knees up and apart, the feet round, one after the other), the hands a slow lying eight at his sides
local PI2 = 2 * math.pi
local function treadArm(o, a, t)
	local s = PI2 * t
	solve(o, a, -0.38 + 0.03 * math.cos(2 * s), 0.46 + 0.07 * math.sin(2 * s), 0.44 + 0.21 * math.sin(s), -0.2, -0.7, 0.8)
	o[8], o[9], o[10] = -0.05 - 0.2 * math.cos(s), 0.9, 0.3 + 0.3 * math.sin(s - 0.5)
end
local function treadLeg(o, a, t)
	local s = PI2 * t
	solve(o, a, -0.60 + 0.045 * math.sin(s + 0.6), 0.05 + 0.15 * math.cos(s), 0.26 + 0.14 * math.sin(s), 0.35, 1.0, 0.75)
	o[8], o[9], o[10] = -0.9 + 0.25 * math.cos(s - 0.7), 0.55 + 0.3 * math.cos(s - 0.7), 0.35 + 0.35 * math.sin(s - 0.7)
end

-- ------------------------------------------------------------------ the state
-- seed: a player's number: his strokes differ a little from each other and from the next player's
function Swim.new(seed) return { w = 0, s = 0, t = 0, n = 0, legs = 0, arms = 0, bob = 0, tilt = 0, bank = 0, v = Swim.REF, seed = seed or 0, speed = {}, first = true } end
local function spring(st, k, to, rate, dt) -- st[k] goes to `to`, softly at both ends (critically damped, exact for any dt)
	local x, v = st[k] - to, st.speed[k] or 0
	local e, q = math.exp(-rate * dt), (v + rate * x) * dt
	st[k], st.speed[k] = to + (x + q) * e, (v - rate * q) * e
end
local function dice(seed, n, k) -- -1 .. 1, always the same for the same three
	local x = math.sin(seed * 12.9898 + n * 78.233 + k * 37.719) * 43758.5453
	return (x - math.floor(x)) * 2 - 1
end
local function own(st, k) -- this stroke's own difference, going over into the next one's
	local u = st.t * st.t * st.t * (st.t * (st.t * 6 - 15) + 10)
	local a = dice(st.seed, st.n, k)
	return a + (dice(st.seed, st.n + 1, k) - a) * u
end
local function wide(t) t = (t - 0.98) % 1 if t > 0.5 then t = t - 1 end return math.abs(t) < 0.2 and (1 + math.cos(math.pi * t / 0.2)) / 0.4 or 0 end -- the glide's part of the stroke (its sum is 1)
function Swim.step(st, dt, deep, vh, vz, yaw)
	dt = math.min(math.max(dt, 0), 0.1)
	spring(st, "w", deep and 1 or 0, deep and Swim.SOFT.into or Swim.SOFT.out, dt)
	if not deep and st.w < 0.004 then st.w, st.s, st.tilt, st.bank, st.first, st.speed, st.yaw = 0, 0, 0, 0, true, {}, nil st.turn = nil return false end
	if not deep then return true end -- (on its way out: the pose it has fades)
	local v = math.sqrt(vh * vh + vz * vz)
	local moves = vh > LEVEL_V or vz > UP_V or vz < -DOWN_V
	if moves and st.s < 0.02 then st.t, st.v = 0.84, v end -- he starts stretching out: a short glide, then he pulls
	if st.first then st.first = false st.s, st.speed.s = moves and 1 or 0, 0 end -- (into the water already swimming)
	spring(st, "s", moves and 1 or 0, Swim.SOFT.mix, dt)
	if moves then spring(st, "v", v, 3, dt) end
	local move, glide = Swim.times(st.v)
	local slow = 1 + 0.05 * own(st, 1)
	local steps = math.max(1, math.ceil(dt / 0.008)) -- (the glide's slowness changes on the way)
	for _ = 1, steps do
		st.t = st.t + dt / steps / ((move + glide * (1 + 0.15 * own(st, 2)) * wide(st.t)) * slow)
		if st.t >= 1 then st.t, st.n = st.t - 1, st.n + 1 end
	end
	st.legs, st.arms, st.bob = (st.legs + dt * Swim.TREAD) % 1, (st.arms + dt * Swim.SCULL) % 1, (st.bob + dt * Swim.BOB) % 1
	local turn = 0
	if yaw and st.yaw and dt > 0 then turn = math.deg((yaw - st.yaw + math.pi) % PI2 - math.pi) / dt end
	st.yaw = yaw
	-- (his yaw may come in ticks: on a fast PC nothing for some pictures, then a jump. So evened out first, then limited)
	st.turn = (st.turn or 0) + (turn - (st.turn or 0)) * (1 - math.exp(-dt * 12))
	spring(st, "bank", moves and math.max(-Swim.BANK, math.min(Swim.BANK, st.turn * Swim.BANK_PER)) or 0, Swim.SOFT.bank, dt)
	spring(st, "tilt", moves and math.max(-Swim.TILT, math.min(Swim.TILT, math.deg(math.atan2(vz, math.max(vh, 1))))) or 0, Swim.SOFT.tilt, dt)
	return true
end

-- ------------------------------------------------------------------ the skeleton
function Swim.rig(n, name, parent)
	local at, r = {}, { n = n, main = {}, to = {}, group = {} }
	for i = 0, n - 1 do at[name(i) or ""] = i end
	for k, m in ipairs(MAIN) do
		if not at[m[1]] or m[2] and not at[m[2]] then return nil end
		r.main[k], r.to[k] = at[m[1]], m[2] and at[m[2]] or false
	end
	local own = {}
	for k, i in ipairs(r.main) do own[i] = k end
	for i = 0, n - 1 do -- what hangs on which of ours: the nearest one above it
		local p, hops = i, 0
		while p >= 0 and not own[p] and hops < n do p, hops = parent(p) or -1, hops + 1 end
		r.group[i] = own[p] or 0 -- (0: hangs on none: it stays)
	end
	r.up = {} -- for each of ours the one above it
	for k, i in ipairs(r.main) do
		local p, hops = parent(i) or -1, 0
		while p >= 0 and not own[p] and hops < n do p, hops = parent(p) or -1, hops + 1 end
		r.up[k] = own[p] or 0
	end
	r.need = {} -- without these nothing can be worked out
	for k, i in ipairs(r.main) do r.need[#r.need + 1] = i if r.to[k] then r.need[#r.need + 1] = r.to[k] end end
	r.D = {} -- the turn and the way of each of ours: 9 + old place 3 + new place 3
	for k = 1, #MAIN do r.D[k] = { 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0 } end
	return r
end

-- bone k gets its new turn: it points along d, its own x axis (KH2's hinge: to his left, the same in knees, elbows, back and head) along h as near as that goes
local function turn(rig, B, k, w, dx, dy, dz, hx, hy, hz)
	local i, D, U = rig.main[k] * 12, rig.D[k], rig.D[rig.up[k]]
	local px, py, pz = B[i + 4], B[i + 8], B[i + 12]
	local nx, ny, nz = px, py, pz
	if U then
		local x, y, z = px - U[10], py - U[11], pz - U[12]
		nx, ny, nz = U[1] * x + U[2] * y + U[3] * z + U[13], U[4] * x + U[5] * y + U[6] * z + U[14], U[7] * x + U[8] * y + U[9] * z + U[15]
	end
	D[10], D[11], D[12], D[13], D[14], D[15] = px, py, pz, nx, ny, nz
	-- its old axes: a = along it, b = its x axis square to that, c
	local j = rig.to[k] * 12
	local ax, ay, az = norm(B[j + 4] - px, B[j + 8] - py, B[j + 12] - pz)
	local bx, by, bz = B[i + 1], B[i + 5], B[i + 9]
	local q = bx * ax + by * ay + bz * az
	bx, by, bz = norm(bx - q * ax, by - q * ay, bz - q * az)
	local cx, cy, cz = cross(ax, ay, az, bx, by, bz)
	dx, dy, dz = norm(dx, dy, dz)
	q = hx * dx + hy * dy + hz * dz
	hx, hy, hz = norm(hx - q * dx, hy - q * dy, hz - q * dz)
	if w < 1 then -- from where it is: the axes in between, squared again
		dx, dy, dz = norm(ax + (dx - ax) * w, ay + (dy - ay) * w, az + (dz - az) * w)
		hx, hy, hz = bx + (hx - bx) * w, by + (hy - by) * w, bz + (hz - bz) * w
		q = hx * dx + hy * dy + hz * dz
		hx, hy, hz = norm(hx - q * dx, hy - q * dy, hz - q * dz)
	end
	local gx, gy, gz = cross(dx, dy, dz, hx, hy, hz)
	D[1], D[2], D[3] = dx * ax + hx * bx + gx * cx, dx * ay + hx * by + gx * cy, dx * az + hx * bz + gx * cz
	D[4], D[5], D[6] = dy * ax + hy * bx + gy * cx, dy * ay + hy * by + gy * cy, dy * az + hy * bz + gy * cz
	D[7], D[8], D[9] = dz * ax + hz * bx + gz * cx, dz * ay + hz * by + gz * cy, dz * az + hz * bz + gz * cz
end
-- the two bones k, k + 1 of a limb and its end k + 2, from the joints' values o (above) in the axes u, f, s (up, front, out) of what it hangs on. bend = 1: the joint goes
-- to the front (a knee), -1: to the back (an elbow)
local function limb(rig, B, k, w, o, ux, uy, uz, fx, fy, fz, sx, sy, sz, bend)
	local dx, dy, dz = norm(ux * o[1] + fx * o[2] + sx * o[3], uy * o[1] + fy * o[2] + sy * o[3], uz * o[1] + fz * o[2] + sz * o[3])
	-- the side the joint goes to, square to the bone: out of the hinge's axis, which a mirrored limb has the other way round
	local px, py, pz = ux * o[11] + fx * o[12] + sx * o[13], uy * o[11] + fy * o[12] + sy * o[13], uz * o[11] + fz * o[12] + sz * o[13]
	local q = px * dx + py * dy + pz * dz
	px, py, pz = norm(px - q * dx, py - q * dy, pz - q * dz)
	local hx, hy, hz = cross(px, py, pz, dx, dy, dz)
	hx, hy, hz = hx * bend, hy * bend, hz * bend
	local c, s = math.cos(o[7]), math.sin(o[7])
	turn(rig, B, k, w, dx, dy, dz, hx, hy, hz)
	turn(rig, B, k + 1, w, dx * c - px * s, dy * c - py * s, dz * c - pz * s, hx, hy, hz)
	turn(rig, B, k + 2, w, ux * o[8] + fx * o[9] + sx * o[10], uy * o[8] + fy * o[9] + sy * o[10], uz * o[8] + fz * o[9] + sz * o[10], hx, hy, hz)
end

local function len(rig, B, k) -- of the bones k and k + 1
	local i, j, l = rig.main[k] * 12, rig.main[k + 1] * 12, rig.to[k + 1] * 12
	local _, _, _, a = norm(B[j + 4] - B[i + 4], B[j + 8] - B[i + 8], B[j + 12] - B[i + 12])
	local _, _, _, b = norm(B[l + 4] - B[j + 4], B[l + 8] - B[j + 8], B[l + 12] - B[j + 12])
	return a, b
end

local LAG = { 0, 0, 0, 0, 0, 0, 0.014, 0.032, 0.032, 0.032 } -- of a stroke: shoulder and hip first, elbow and knee after them, then hands and feet
local V, W = {}, {}
-- one limb now: the stroke's and the treading's joints, mixed
local function joints(c, t, s, tread, a, tt)
	for k = 1, 10 do V[k] = look(c[k], t - LAG[k]) end
	-- (the hinge's axis is square to the bone; the side the joint goes to = the bone x the axis)
	tread(W, a, tt)
	for k = 1, 10 do V[k] = W[k] + (V[k] - W[k]) * s end
	V[1], V[2], V[3] = norm(V[1], V[2], V[3])
	V[11], V[12], V[13] = cross(V[1], V[2], V[3], V[4], V[5], V[6])
	return V
end

function Swim.pose(rig, st, B, ox, oy, oz, yaw)
	local w = math.min(st.w, 1)
	if w <= 0 then return end
	local s, t = math.max(0, math.min(1, st.s)), st.t
	local la, lb = len(rig, B, LTHIGH)
	local aa, ab = len(rig, B, LARM)
	local leg = la + lb
	local T = rig.curves
	if not T then T = curves(aa / (aa + ab), la / leg) rig.curves = T end
	local calm = 1 - s
	local b1, b2 = math.sin(PI2 * st.bob), math.sin(PI2 * st.bob * 2 + 1)
	local body = T.body
	-- this stroke's own: deeper or flatter, the head, a little roll and sway
	local deep = 1 + 0.10 * own(st, 3)
	local function rise(at) return look(body[1], at) * deep * s + calm * 1.2 * b2 end
	local lean = Swim.UPRIGHT + (Swim.LEVEL - Swim.UPRIGHT) * s - st.tilt * s
	local roll = st.bank * s + (2.2 * own(st, 4) + 1.5 * math.sin(PI2 * t)) * s + 1.8 * b1 * calm
	local sway = math.rad(1.6 * own(st, 5) * s + 2 * b1 * calm)
	yaw = yaw + sway
	local fx, fy, lx, ly = math.cos(yaw), math.sin(yaw), -math.sin(yaw), math.cos(yaw)
	-- axes of a part that leans p deg forward and r deg to his left: up, front, out (his left)
	local function axes(p, r)
		p, r = math.rad(p), math.rad(r)
		local a, b, c, d = math.sin(p), math.cos(p), math.cos(r), math.sin(r)
		local vx, vy, vz = fx * b, fy * b, -a
		return fx * a, fy * a, b, vx * c - lx * d, vy * c - ly * d, vz * c, lx * c + vx * d, ly * c + vy * d, vz * d
	end
	-- the hips
	local i = rig.main[ROOT] * 12
	local D = rig.D[ROOT]
	local px, py, pz = B[i + 4], B[i + 8], B[i + 12]
	local ahead = (0.12 + look(body[4], t)) * leg * s
	local high = (0.9 + (0.24 + look(body[3], t)) * s + calm * (0.022 * b1 + 0.006 * b2)) * leg
	D[1], D[2], D[3], D[4], D[5], D[6], D[7], D[8], D[9] = 1, 0, 0, 0, 1, 0, 0, 0, 1
	D[10], D[11], D[12] = px, py, pz
	D[13], D[14], D[15] = px + (ox + fx * ahead - px) * w, py + (oy + fy * ahead - py) * w, pz + (oz + high - pz) * w
	-- the back: a wave from the chest down to the hips; the neck and the head follow
	local hux, huy, huz, hvx, hvy, hvz, hsx, hsy, hsz = axes(lean + look(body[5], t - 0.03) * s, roll * 0.8)
	turn(rig, B, PELVIS, w, -hux, -huy, -huz, hsx, hsy, hsz)
	local ux, uy, uz, vx, vy, vz, sx, sy, sz = axes(lean - rise(t - 0.02) * 0.3, roll * 0.85)
	turn(rig, B, SPINE1, w, ux, uy, uz, sx, sy, sz)
	ux, uy, uz, vx, vy, vz, sx, sy, sz = axes(lean - rise(t) * 0.65, roll * 0.95)
	turn(rig, B, SPINE2, w, ux, uy, uz, sx, sy, sz)
	local chest = lean - rise(t + 0.025)
	ux, uy, uz, vx, vy, vz, sx, sy, sz = axes(chest, roll)
	turn(rig, B, CHEST, w, ux, uy, uz, sx, sy, sz)
	local gaze = look(body[2], t - 0.035) * s + (3 * b2 - 5) * calm + 3 * own(st, 6) * s
	local ax, ay, az, _, _, _, bx, by, bz = axes(chest - gaze * 0.45, roll * 0.6)
	turn(rig, B, NECK, w, ax, ay, az, bx, by, bz)
	ax, ay, az, _, _, _, bx, by, bz = axes(chest - gaze, roll * 0.3)
	turn(rig, B, HEAD, w, ax, ay, az, bx, by, bz)
	for side = 1, -1, -2 do
		-- the two sides are not quite one: a hair later, a little wider
		local off, much = side * 0.006 + side * 0.006 * own(st, 7), 1 + side * 0.03 * own(st, 8)
		local o = joints(T.arm, t + off, s, treadArm, aa / (aa + ab), st.arms + (side > 0 and 0 or 0.06))
		o[3], o[7] = o[3] * much * (1 + 0.05 * own(st, 9) * s), o[7] * (1 + 0.04 * own(st, 9 + side) * s)
		limb(rig, B, side > 0 and LARM or RARM, w, o, ux, uy, uz, vx, vy, vz, sx * side, sy * side, sz * side, -1)
		o = joints(T.leg, t - off, s, treadLeg, la / leg, st.legs + (side > 0 and 0 or 0.5))
		o[3], o[7] = o[3] * much, o[7] * (1 + 0.04 * own(st, 12 + side) * s)
		limb(rig, B, side > 0 and LTHIGH or RTHIGH, w, o, hux, huy, huz, hvx, hvy, hvz, hsx * side, hsy * side, hsz * side, 1)
	end
	-- everything goes with the one of ours it hangs on
	local G = rig.group
	for n = 0, rig.n - 1 do
		local Q = rig.D[G[n]]
		if Q then
			local o = n * 12
			for c = 1, 3 do
				local x, y, z = B[o + c], B[o + 4 + c], B[o + 8 + c]
				B[o + c], B[o + 4 + c], B[o + 8 + c] = Q[1] * x + Q[2] * y + Q[3] * z, Q[4] * x + Q[5] * y + Q[6] * z, Q[7] * x + Q[8] * y + Q[9] * z
			end
			local x, y, z = B[o + 4] - Q[10], B[o + 8] - Q[11], B[o + 12] - Q[12]
			B[o + 4], B[o + 8], B[o + 12] = Q[1] * x + Q[2] * y + Q[3] * z + Q[13], Q[4] * x + Q[5] * y + Q[6] * z + Q[14], Q[7] * x + Q[8] * y + Q[9] * z + Q[15]
		end
	end
end

return Swim
