-- Sora floats where he died (D-BOSS-89 to 91; user, 2026-12-22: "use sora's game over animation where he ends up floating"). Pure: no GMod
-- globals (glue: sv_float.lua, cl_float.lua, entities/kh2sora_float.lua). KH2's motion: DATA obj/GAMEOVER.mset 252 "0010" (300 GFR, a loop; Sora's own
-- 228 bones; PC and disc the same bytes), baked by builder/gmod/floating.py as the sequence SEQ of his models. He lies along his left-right axis,
-- head to his right; the motion lifts and sinks him by itself (hips 46 to 58 cm over its origin).
--   Floating.SEQ, .FADED (the same with the longest fade the models have), .LEN (GFR)
--   Floating.wanted(info) -> bool        a player's own kh2sora_float ("0" = the ragdoll; a bot has no setting: on)
--   Floating.place(o) -> { x, y, z }, yaw, floor | nil        where he floats (GMod units, the motion's origin). o = { pos = his feet, yaw = his facing (deg),
--       line(from, to) -> fraction, in_solid }. From where he died: HEIGHT over the highest floor under head, hips and feet (within REACH under
--       his feet; none: where he is), under the ceiling, turned to where head and feet have room. In something (a car): up, out of it.
--       o.reach (u, beaten by a boss while others fight on, D-BOSS-657): the floor that far under his feet is his too, and he comes down to it
--   Floating.fall(from, to) -> s         how long that way down takes (heights, u) | 0: there is none
--   Floating.ease(t[, len]) -> 0..1      the way from his last pose, t = seconds since his death; len = how long it is (nil: RISE)
--   Floating.frame(t) -> GFR             the motion's, a loop
--   Floating.view(st, i) -> pos, pitch, yaw      his own quiet view: round him at DIST, st = {} per death. i = { dt (s), centre, yaw (deg: the start's
--       without `from`), turn, tilt (deg, this frame), line = as above, from = { pos, pitch, yaw } the picture before (a short glide) | nil = a cut }
--   Floating.ground(o) -> g | nil        the floor under him for his shadow, looked at once: a net of points (STEP apart, turned as he is), g = { nx, ny,
--       [i] = { x, y, z, h } | false }, i = ix + (iy - 1) x nx; h = how far he is over it. o = { x, y, z, yaw = place()'s, line = as above,
--       wet(p) -> bool }. nil: no floor within SHADOW_FAR, or water
--   Floating.shade(g, caps) -> g.a, n    how dark each point is, 0..1 (n = how many are): round his body as it lies now, caps = { { x, y, x, y, r } .. }
--       (a line of his body from above and how thick it is); softer and lighter the higher he is
local Floating = {}

Floating.SEQ, Floating.FADED, Floating.LEN = "floating", "floating_b16", 300
Floating.ROXAS_FACE = "floating_rx" -- the row of his face there (builder/gmod/floating.py)
Floating.FALL, Floating.FALL_MOST = 150, 2 -- u/s, s, ours: KH2 has no such way
Floating.RISE = 0.5     -- s, ours: KH2 cuts to its black screen
local CM = 1 / 2.54
Floating.HEIGHT = 45 * CM -- the motion's origin over the floor: his body then hangs 50 to 120 cm over it (ours: KH2 has no floor there)
Floating.REACH = 24     -- u under his feet: a floor farther down is not his (he was killed in the air: he stays there)
Floating.HEAD, Floating.FEET = -30, 38 -- u along his left (DATA: -67 to 89 cm)
Floating.BOTTOM, Floating.TOP = 2, 31  -- u over the origin (DATA: 6 to 73 cm, and a little)
Floating.MIDDLE = 17    -- u over the origin: what his view looks at
Floating.CENTRE = 36    -- u over his feet: where the looks begin
Floating.TURNS = { 0, 180, 90, -90, 45, -45, 135, -135 }
Floating.DIST = 165     -- u: KH2's field camera, 420 cm
Floating.GLIDE = 0.6    -- s
Floating.FAR = 600      -- u: a picture from farther away is no start for a glide
Floating.PITCH, Floating.LOW, Floating.HIGH = 12, -20, 75 -- deg, + = from above

Floating.STEP, Floating.EDGE = 7, 24 -- u; EDGE: a floor that falls away by more between two points has no shadow across it
Floating.SHADOW_FAR = 130 -- u over the floor: from there on none (GMod's own end too)
Floating.SHADOW_DARK = 0.45 -- ours, by eye: GMod's own on a player

local min, max, rad, sin, cos = math.min, math.max, math.rad, math.sin, math.cos

function Floating.wanted(info) return tostring(info) ~= "0" end

local function add(p, x, y, z) return { x = p.x + x, y = p.y + y, z = p.z + z } end

function Floating.place(o)
	local base, line = o.pos, o.line
	local c = add(base, 0, 0, Floating.CENTRE)
	for up = 0, 144, 24 do -- (dead in a car, a lift ..)
		local p = add(c, 0, 0, up)
		local _, solid = line(p, add(p, 0, 0, 1))
		if not solid then c = p break end
	end
	-- where head and feet have room: the first turn with all of it, else the one with the most
	local best, yaw, lx, ly, fh, ff = -1, nil, nil, nil, nil, nil
	for _, t in ipairs(Floating.TURNS) do
		local a = rad(o.yaw + t)
		local x, y = -sin(a), cos(a) -- his left
		local h = line(c, add(c, x * Floating.HEAD, y * Floating.HEAD, 0))
		local f = line(c, add(c, x * Floating.FEET, y * Floating.FEET, 0))
		if min(h, f) > best + 1e-6 then best, yaw, lx, ly, fh, ff = min(h, f), o.yaw + t, x, y, h, f end
		if best >= 1 then break end
	end
	local floor
	local down = Floating.CENTRE + max(Floating.REACH, o.reach or 0)
	for _, s in ipairs({ 0, Floating.HEAD * fh * 0.95, Floating.FEET * ff * 0.95 }) do
		local p = add(c, lx * s, ly * s, 0)
		local f, solid = line(p, add(p, 0, 0, -down))
		if f < 1 and not solid then floor = max(floor or -math.huge, p.z - f * down) end
	end
	local z = c.z - Floating.CENTRE
	if floor then z = o.reach and floor + Floating.HEIGHT or max(z, floor + Floating.HEIGHT) end
	if z + Floating.TOP > c.z then
		local way = z + Floating.TOP - c.z
		local f, solid = line(c, add(c, 0, 0, way))
		if f < 1 and not solid then
			z = c.z + f * way - Floating.TOP
			if floor then z = max(z, floor - Floating.BOTTOM) end
		end
	end
	return { x = c.x, y = c.y, z = z }, yaw % 360, floor
end

function Floating.fall(from, to)
	local h = from - to
	return h > 1 and max(Floating.RISE, min(Floating.FALL_MOST, h / Floating.FALL)) or 0
end

function Floating.ease(t, len)
	local k = max(0, min(1, t / (len or Floating.RISE)))
	return k * k * (3 - 2 * k)
end

function Floating.frame(t) return (max(0, t) * 60) % Floating.LEN end

function Floating.ground(o)
	local a = rad(o.yaw)
	local fx, fy = cos(a), sin(a) -- ahead; his left = -fy, fx
	local s = Floating.STEP
	local l0, l1, f0, f1 = Floating.HEAD - 14, Floating.FEET + 13, -38, 25 -- (his body and the soft edge)
	local g = { nx = math.floor((l1 - l0) / s) + 1, ny = math.floor((f1 - f0) / s) + 1, a = {} }
	local mid = { x = o.x, y = o.y, z = o.z + Floating.MIDDLE }
	if o.wet(mid) then return nil end
	local some = false
	for iy = 1, g.ny do
		for ix = 1, g.nx do
			local l, f = l0 + (ix - 1) * s, f0 + (iy - 1) * s
			local p = { x = o.x - fy * l + fx * f, y = o.y + fx * l + fy * f, z = mid.z }
			local v = false
			if o.line(mid, p) >= 1 then -- (not behind a wall)
				local far = Floating.SHADOW_FAR + Floating.MIDDLE
				local t, solid = o.line(p, { x = p.x, y = p.y, z = p.z - far })
				if t < 1 and not solid then
					v = { x = p.x, y = p.y, z = p.z - t * far, h = max(0, t * far - Floating.MIDDLE) }
					if o.wet(v) then v = false else some = true end
				end
			end
			g[ix + (iy - 1) * g.nx] = v
		end
	end
	return some and g or nil
end

function Floating.shade(g, caps)
	local n = 0
	for i = 1, g.nx * g.ny do
		local v, dark = g[i], 0
		if v then
			local soft = 9 + v.h * 0.12
			for _, c in ipairs(caps) do
				local dx, dy = c[3] - c[1], c[4] - c[2]
				local l = dx * dx + dy * dy
				local k = l > 0 and max(0, min(1, ((v.x - c[1]) * dx + (v.y - c[2]) * dy) / l)) or 0
				local x, y = v.x - c[1] - dx * k, v.y - c[2] - dy * k
				local e = 1 - (math.sqrt(x * x + y * y) - c[5] * 0.5) / soft
				if e > dark then dark = e end
			end
			dark = min(1, dark)
			dark = dark * dark * (3 - 2 * dark) * max(0, 1 - v.h / Floating.SHADOW_FAR)
			if dark > 0 then n = n + 1 end
		end
		g.a[i] = dark
	end
	return g.a, n
end

local function clamp(v, a, b) return max(a, min(b, v)) end
local function short(a, b) return (b - a + 180) % 360 - 180 end
local function stop(line, a, b) -- b, or as far as it goes from a
	local f = line(a, b)
	return { x = a.x + (b.x - a.x) * f, y = a.y + (b.y - a.y) * f, z = a.z + (b.z - a.z) * f }
end

function Floating.view(st, i)
	local c = i.centre
	if not st.yaw then
		local f = i.from
		if f and (f.pos.x - c.x) ^ 2 + (f.pos.y - c.y) ^ 2 + (f.pos.z - c.z) ^ 2 > Floating.FAR ^ 2 then f = nil end
		st.from, st.t = f, 0
		st.yaw, st.pitch = f and f.yaw or i.yaw, f and clamp(f.pitch, 5, 40) or Floating.PITCH
	end
	st.t = st.t + i.dt
	st.yaw = (st.yaw + (i.turn or 0)) % 360
	st.pitch = clamp(st.pitch + (i.tilt or 0), Floating.LOW, Floating.HIGH)
	local p, y = rad(st.pitch), rad(st.yaw)
	local d = Floating.DIST
	local eye = stop(i.line, c, add(c, -cos(p) * cos(y) * d, -cos(p) * sin(y) * d, sin(p) * d))
	local pitch, yaw = st.pitch, st.yaw
	local f = st.from
	if f then
		local k = clamp(st.t / Floating.GLIDE, 0, 1)
		k = k * k * (3 - 2 * k)
		if k >= 1 then st.from = nil end
		eye = stop(i.line, c, { x = f.pos.x + (eye.x - f.pos.x) * k, y = f.pos.y + (eye.y - f.pos.y) * k, z = f.pos.z + (eye.z - f.pos.z) * k })
		pitch, yaw = f.pitch + short(f.pitch, pitch) * k, (f.yaw + short(f.yaw, yaw) * k) % 360
	end
	return eye, pitch, yaw
end

return Floating
