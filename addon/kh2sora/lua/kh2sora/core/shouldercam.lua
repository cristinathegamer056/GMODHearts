-- Over-the-shoulder camera while Sora holds a gun (weapons plan task 9, spec 6.5, G11). Pure: no GMod globals.
-- Under GMod: local SC = include("kh2sora/core/shouldercam.lua"); tests: tests/test_shouldercam.lua.
-- Not a KH2 camera (KH2 has no guns): every number here is a GMod-side GUESS, in GMod units / degrees, GMod axes
-- (x forward at yaw 0, y left, z up; pitch + = looking down).
--   SC.eye(pos, yaw, pitch) -> {x, y, z}   the camera eye for feet pos {x, y, z}: a pivot UP above the feet and RIGHT
--                                          to the right of them (level, by yaw only), the eye BACK behind the pivot
--                                          along the full view direction (so pitch orbits the pivot: looking down
--                                          lifts the eye). yaw 0 pitch 0 = pos + (-85, -22, 50).
--   SC.blend(w, on, dt) -> w                0..1, moves 1 / BLEND per second toward on (1) / off (0), clamped
--   SC.wanted(s) -> bool                    s = { feature, kind, alive, vehicle, engine, lock }: the weapons feature on,
--                                          kind "gun", alive, not in a vehicle, not in the EngineMoves states (noclip,
--                                          ladder, water: W8), no lock (the lock camera wins)
--   SC.mix(a, b, w) -> view                 view = { pos = {3}, ang = {p, y, r}, fov }: lerp a -> b by w, angles the
--                                          short way round
--   SC.crosshair(w) -> bool                 GMod's own crosshair is drawn only at w = 1
--   SC.frag_landing(hit_char, normal_z, ground_z, z, h, gap) -> "stop" | "drop" | "fall"  a locked frag's first
--                                          impact (task 11 fix round 1): floor contact (or within gap of the ground
--                                          without a normal) stops, a wall / body drops it onto the ground below, no
--                                          ground = plain physics
-- Fix round 1 (project decision: "aim at the crosshair", "right stick aims"):
--   SC.step(w, on, dt, cut) -> w            SC.blend, but 0 at once when cut (dead / in a vehicle: no blend tail)
--   SC.aim_dir(src, pt, fwd) -> {3}|nil     unit direction from the shoot pos src to the crosshair point pt; nil (keep
--                                          the eye line fwd) when pt is less than NEAR ahead along fwd (closer than the
--                                          muzzle, or behind) or more than MAXDEV deg off fwd. Fix round 4 / 5 (T11
--                                          re-reviews 3 I-4, 4 I-5): every point at least NEAR ahead and at most MAXDEV
--                                          off gets exactly the line to it (as before round 4); past MAXDEV the eye line
--                                          is turned only part way toward it, SC.aim_weight falling from 1 at MAXDEV to
--                                          0 at MAXDEV + DEV_BLEND (a point sliding off the view no longer jumps up to
--                                          MAXDEV deg); a hard cut at NEAR (behind the muzzle: no shot reaches it).
--                                          Second value: that weight (1 = the exact line)
--   SC.aim_weight(along, dev) -> 0..1      that weight: 0 nearer than NEAR, 1 up to MAXDEV deg off, smoothstep to 0 at
--                                          MAXDEV + DEV_BLEND
--   SC.ease(prev, target, dt) -> value     fix round 4: prev moved toward target with time constant AIM_EASE (s); the
--                                          drawn gun pose eases the crosshair's offset from the eye line with it (the
--                                          eye line itself is not delayed), so a crosshair that flickers between a near
--                                          body and the wall behind it does not swing the arms frame to frame
--   SC.pad_turn(p, y, rx, ry, dt) -> p, y   right stick on the view angles: rx + = right (yaw down), ry + = up (pitch
--                                          down), PAD_YAW / PAD_PITCH deg/s at full tilt, pitch clamped to +-89
-- Follow-up (all aims):
--   SC.rotate(v, from, to) -> {3}           v turned by the rotation that takes unit from onto unit to (Rodrigues); a
--                                          projectile's launch velocity keeps its speed and its arc relative to the
--                                          aim; from == -to (never within MAXDEV) returns v unchanged
-- Fix round (all aims):
--   SC.cam_angles(eye, steered_from) -> ang  the angles the camera (and so the crosshair point) uses: the command's
--                                          original angles when the server turned the eye angles (physgun / rpg)
--   SC.lob(src, pt, v, g) -> dir, deg, in_range | nil   wish "lob onto the crosshair": launch direction for speed v
--                                          (u/s) under gravity g (u/s^2, +z down) so the vacuum arc lands on pt; the
--                                          lower of the two arcs. Out of range: the max-range angle (45 deg level,
--                                          atan(v / sqrt(v^2 - 2 g h)) for a target h above). nil = pt straight above /
--                                          below. g <= 0: straight at pt.
--   SC.lob_drag(src, pt, v, g, k) -> dir, deg, in_range | nil   the same with quadratic air drag a = -k |v| v (per u),
--                                          integrated at a server tick (LOB_DT): the lowest angle whose arc passes
--                                          through pt (its height at pt's distance, rising or falling: task 10, a target
--                                          above whose arc apex lies past it; T10 fix 1: found by a 0.5 deg scan of
--                                          the height at pt's distance from -80 to 89 deg, so steep targets above
--                                          too, then bisection); out of range (no angle gets that high there) the angle that
--                                          reaches furthest (scanned, 1 deg then refined). k <= 0 = SC.lob.
local SC = {}

SC.BACK = 85 -- GUESS: eye behind the shoulder pivot (u); closer than KH2's field camera (spec 6.5)
SC.RIGHT = 22 -- GUESS: pivot right of the feet (right shoulder, u)
SC.UP = 50 -- GUESS: pivot above the feet (u)
SC.FOV = 70 -- GUESS: GMod fov (deg)
SC.BLEND = 0.25 -- GUESS (spec 6.5): seconds for a full blend in / out
SC.RANGE = 8192 -- GUESS: crosshair trace length (u)
SC.NEAR = 24 -- GUESS: about the muzzle's distance ahead of the shoot pos (u); nearer points keep the eye line
SC.MAXDEV = 30 -- GUESS: deg; a crosshair point further off the view keeps the eye line
SC.DEV_BLEND = 10 -- GUESS (fix round 4 / 5): deg PAST MAXDEV over which the eye line takes over from the point
SC.AIM_EASE = 0.08 -- GUESS (fix round 4): s, the drawn pose's ease of the crosshair offset (63 % after this time)
SC.PAD_YAW = 180 -- GUESS: deg/s at full right stick (KH2's field camera turn, 3 deg/GFR, borrowed)
SC.PAD_PITCH = 120 -- GUESS: deg/s
-- measured on g2 (fix round, WPN aim track lines): npc_grenade_frag (VPhysics) loses speed as k |v|^2 with k between
-- 3.6e-4 and 7.1e-4 per u over its first second (the spin changes it); grenade_ar2 has none (vh 999.7 constant, g 400)
SC.FRAG_DRAG = 5e-4
SC.LOB_DT = 1 / 66 -- one server tick (GMod's default tick rate)

local rad, sin, cos = math.rad, math.sin, math.cos

function SC.eye(pos, yaw, pitch)
	local y, p = rad(yaw), rad(pitch)
	local fx, fy, fz = cos(p) * cos(y), cos(p) * sin(y), -sin(p)
	local rx, ry = sin(y), -cos(y) -- GMod's right vector at this yaw (level)
	return {
		pos[1] + rx * SC.RIGHT - fx * SC.BACK,
		pos[2] + ry * SC.RIGHT - fy * SC.BACK,
		pos[3] + SC.UP - fz * SC.BACK,
	}
end

function SC.blend(w, on, dt)
	local d = (dt or 0) / SC.BLEND
	if on then
		w = w + d
		if w > 1 then w = 1 end
	else
		w = w - d
		if w < 0 then w = 0 end
	end
	return w
end

function SC.wanted(s)
	return s.feature == true and s.kind == "gun" and s.alive == true and not s.vehicle and not s.engine and not s.lock
end

local function wrap180(a)
	return (a + 180) % 360 - 180
end

function SC.mix(a, b, w)
	local pos, ang = {}, {}
	for i = 1, 3 do
		pos[i] = a.pos[i] + (b.pos[i] - a.pos[i]) * w
		ang[i] = a.ang[i] + wrap180(b.ang[i] - a.ang[i]) * w
	end
	return { pos = pos, ang = ang, fov = a.fov + (b.fov - a.fov) * w }
end

function SC.crosshair(w)
	return w >= 1
end

function SC.step(w, on, dt, cut)
	if cut then return 0 end
	return SC.blend(w, on, dt)
end

local function smooth01(x)
	if x <= 0 then return 0 end
	if x >= 1 then return 1 end
	return x * x * (3 - 2 * x)
end

function SC.aim_weight(along, dev)
	if along < SC.NEAR then return 0 end
	if dev <= SC.MAXDEV then return 1 end
	return smooth01((SC.MAXDEV + SC.DEV_BLEND - dev) / SC.DEV_BLEND)
end

function SC.aim_dir(src, pt, fwd)
	local v = { pt[1] - src[1], pt[2] - src[2], pt[3] - src[3] }
	local along = v[1] * fwd[1] + v[2] * fwd[2] + v[3] * fwd[3]
	if along < SC.NEAR then return nil end
	local len = math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
	local c = along / len
	if c > 1 then c = 1 end
	local w = SC.aim_weight(along, math.deg(math.acos(c)))
	if w <= 0 then return nil end
	local d = { v[1] / len, v[2] / len, v[3] / len }
	if w >= 1 then return d, 1 end
	-- along > 0, so d and fwd are less than 90 deg apart: the mix never vanishes
	local m = { fwd[1] + (d[1] - fwd[1]) * w, fwd[2] + (d[2] - fwd[2]) * w, fwd[3] + (d[3] - fwd[3]) * w }
	local l = math.sqrt(m[1] * m[1] + m[2] * m[2] + m[3] * m[3])
	return { m[1] / l, m[2] / l, m[3] / l }, w
end

function SC.ease(prev, target, dt)
	if not dt or dt <= 0 then return prev end
	return prev + (target - prev) * (1 - math.exp(-dt / SC.AIM_EASE))
end

function SC.rotate(v, from, to)
	local kx = from[2] * to[3] - from[3] * to[2]
	local ky = from[3] * to[1] - from[1] * to[3]
	local kz = from[1] * to[2] - from[2] * to[1]
	local c = from[1] * to[1] + from[2] * to[2] + from[3] * to[3]
	local sn = math.sqrt(kx * kx + ky * ky + kz * kz)
	if sn < 1e-9 then return { v[1], v[2], v[3] } end -- same or opposite direction
	kx, ky, kz = kx / sn, ky / sn, kz / sn
	local kv = kx * v[1] + ky * v[2] + kz * v[3]
	local cx = ky * v[3] - kz * v[2]
	local cy = kz * v[1] - kx * v[3]
	local cz = kx * v[2] - ky * v[1]
	return {
		v[1] * c + cx * sn + kx * kv * (1 - c),
		v[2] * c + cy * sn + ky * kv * (1 - c),
		v[3] * c + cz * sn + kz * kv * (1 - c),
	}
end

function SC.cam_angles(eye, steered_from)
	return steered_from or eye
end

function SC.lob(src, pt, v, g)
	local dx, dy, h = pt[1] - src[1], pt[2] - src[2], pt[3] - src[3]
	local d = math.sqrt(dx * dx + dy * dy)
	if d < 1e-6 then return nil end
	local ux, uy = dx / d, dy / d
	if not g or g <= 0 then
		local l = math.sqrt(d * d + h * h)
		return { dx / l, dy / l, h / l }, math.deg(math.atan2(h, d)), true
	end
	local v2 = v * v
	local disc = v2 * v2 - g * (g * d * d + 2 * h * v2)
	local th, inr
	if disc >= 0 then
		th, inr = math.atan((v2 - math.sqrt(disc)) / (g * d)), true
	else
		local q = v2 - 2 * g * h
		th, inr = q > 0 and math.atan(v / math.sqrt(q)) or rad(45), false
	end
	return { cos(th) * ux, cos(th) * uy, sin(th) }, math.deg(th), inr
end

-- horizontal distance where the dragged arc at angle th comes down through height h; nil if it never does
local function dragReach(v, th, g, k, h)
	local x, z, vx, vz = 0, 0, v * cos(th), v * sin(th)
	local dt = SC.LOB_DT
	for _ = 1, 2000 do
		local s = math.sqrt(vx * vx + vz * vz)
		local nx, nz = vx - k * s * vx * dt, vz - (g + k * s * vz) * dt
		local px, pz = x + nx * dt, z + nz * dt
		if nz < 0 and pz <= h and z > h then return x + (px - x) * (z - h) / (z - pz) end
		if nz < 0 and z < h then return nil end -- falling and below h: it never comes back up through h (T9 minor)
		x, z, vx, vz = px, pz, nx, nz
	end
	return nil
end

-- the dragged arc's height at horizontal distance d (angle th); below h and falling = it stays below (returned as is);
-- nil if it never gets that far
local function dragHeightAt(v, th, g, k, d, h)
	local x, z, vx, vz = 0, 0, v * cos(th), v * sin(th)
	local dt = SC.LOB_DT
	for _ = 1, 2000 do
		local s = math.sqrt(vx * vx + vz * vz)
		local nx, nz = vx - k * s * vx * dt, vz - (g + k * s * vz) * dt
		local px, pz = x + nx * dt, z + nz * dt
		if px >= d then return z + (pz - z) * (d - x) / (px - x) end
		if nz < 0 and pz < h then return pz end
		x, z, vx, vz = px, pz, nx, nz
	end
	return nil
end

function SC.lob_drag(src, pt, v, g, k)
	if not k or k <= 0 or not g or g <= 0 then return SC.lob(src, pt, v, g) end
	local dx, dy, h = pt[1] - src[1], pt[2] - src[2], pt[3] - src[3]
	local d = math.sqrt(dx * dx + dy * dy)
	if d < 1e-6 then return nil end
	local ux, uy = dx / d, dy / d
	-- in range (fix round 1, review: steep targets above): the lowest angle whose arc is at or above pt at pt's
	-- distance (0.5 deg scan from -80 up to 89), then bisected down to the angle that passes through pt. The arc's
	-- height at a fixed distance rises with the angle up to its peak, so the first hit of the scan is the lower arc.
	local prev = rad(-80)
	for a = -80, 89, 0.5 do
		local z = dragHeightAt(v, rad(a), g, k, d, h)
		if z and z >= h then
			local lo, hi = prev, rad(a)
			for _ = 1, 50 do
				local mid = (lo + hi) / 2
				local zm = dragHeightAt(v, mid, g, k, d, h)
				if zm and zm >= h then hi = mid else lo = mid end
			end
			return { cos(hi) * ux, cos(hi) * uy, sin(hi) }, math.deg(hi), true
		end
		prev = rad(a)
	end
	-- out of range: the angle that reaches furthest: 1 deg scan, then 0.1 deg around it
	local best, bestR = nil, -1
	for a = -30, 80 do
		local r = dragReach(v, rad(a), g, k, h)
		if r and r > bestR then best, bestR = a, r end
	end
	if not best then return nil end
	for a = best - 1, best + 1, 0.1 do
		local r = dragReach(v, rad(a), g, k, h)
		if r and r > bestR then best, bestR = a, r end
	end
	local th = rad(best)
	return { cos(th) * ux, cos(th) * uy, sin(th) }, math.deg(th), false
end

-- Task 11 fix round 1 (review M2 / M3 / M8): what a locked frag does at its first impact.
--   hit_char = it hit a player / NPC / NextBot; normal_z = the physics contact normal's z (frag -> surface, nil on the
--   damage path); ground_z = the ground straight below (nil = none found); z = its origin z, h = origin above its
--   bottom, gap = GROUND_GAP. -> "stop" (freeze where it is: a floor or prop top), "drop" (fall straight down onto
--   ground_z, then freeze), "fall" (no ground below: plain physics, never frozen mid-air)
SC.FLOOR_NZ = 0.7 -- GUESS: a contact whose normal points this much down (frag -> surface) is a floor, not a wall
function SC.frag_landing(hit_char, normal_z, ground_z, z, h, gap)
	if not hit_char then
		if normal_z then
			if -normal_z > SC.FLOOR_NZ then return "stop" end
		elseif ground_z and z - (ground_z + h) <= gap then
			return "stop"
		end
	end
	return ground_z and "drop" or "fall"
end

function SC.pad_turn(p, y, rx, ry, dt)
	p = p - (ry or 0) * SC.PAD_PITCH * dt
	if p > 89 then p = 89 elseif p < -89 then p = -89 end
	return p, y - (rx or 0) * SC.PAD_YAW * dt
end

return SC
