-- The boss ring (plan 2 Task 6; spec our notes section 4.3): KH2 fights
-- Roxas in a room (eh21: the round stained glass platform in the dark, for Story and Data, DATA map/eh21.map and the footage;
-- the street by Memory's Skyscraper is only the scene before it, our notes D-BOSS-11); GMod has no such room, so the fight gets an invisible ring on flat open ground
-- (our notes: ring instead of a room). Pure: no GMod globals. Under GMod: include("kh2sora/core/ring.lua");
-- LuaJIT: require("kh2sora.core.ring"). sv_ring.lua fills the GMod side (traces, the ConVar, the chat line).
--
-- A ring is { x, y, z, r[, stop] } in GMod units (z up): its centre on the floor, its radius, and where KH2's room stops a body before that (BossGen.STOP;
-- Axel's room, map/tt20: a ring of its own size, BossGen.RING). r = who is in the fight, the boss's places; stop = how far a fighter, or the boss himself, walks.
--   Ring.find(center, probe[, radius[, clear]]) -> ring | nil, why    on spawn. probe(x, y) -> ground_z | nil, blocked:
--       the floor under (x, y) and whether something (a wall, props) stands between the centre and that spot.
--       clear(a, b) -> blocked: the same test between two probe spots {x, y, z} (the chords between neighbouring spokes
--       on each circle, so a pillar or a prop between two spokes is seen too). Flat open = every probe has ground
--       within FLAT (40 cm) of the centre's floor and nothing is blocked. why = "no_ground" (none under the centre) |
--       "uneven" (a step or a drop) | "blocked". radius: the host's kh2sora_boss_ring (default RADIUS).
--   Ring.search(center, try, radius, fits, dir) -> ring | nil, why, moved      the place asked for, else the nearest good one: circles of LOOK_DIRS places
--       round it (LOOK x radius away; the first in direction dir, rad: toward the spawner). try(c) -> ring | nil, why (Ring.find there);
--       fits(c) -> bool: may the ring lie there (the spawner in it, ..): asked first, not for the place itself. why = the place's own reason
--   Ring.reach(pos, me, far, at) -> pos            the place asked for, when it is no farther than far from me (seen from above); else at from me on the way to it
--   Ring.refuse_line(why[, r]) -> the one chat line for a refusal; r = a smaller circle that would fit (Ring.smaller)
--   Ring.smaller(radius, fits) -> r | nil   the biggest circle under radius, in the slider's steps, that fits(r) says yes to
--   Ring.inside(ring, pos) -> bool                 within the radius seen from above AND within BAND of the ring's floor
--       height (pos.z; a pos without z: the radius only)
--   Ring.clamp(ring, from, to) -> pos              the wall for fighters and the boss: a step out ends on the edge
--   Ring.hold(ring, from, to) -> x, y | nil         .. in a fighter's own mover, once a step of 1/30 s (sh_move.lua): he ends at ring.stop, else on the edge
--   Ring.eye(ring, r, from x y z, eye x y z) -> x, y, z | nil   the camera's wall
--   Ring.push_out(ring, pos[, tests[, toward]]) -> pos | nil  everybody else: just outside (PUSH past the edge), straight out;
--       tests = test(p) -> bool | the place to take, or a list of them, the best first (the glue's: a clear way and a floor; a
--       floor): the first spot of Ring.push_spots that passes the first test that any passes; nil = none (stay)
--   Ring.push_spots(ring, pos[, toward]) -> {pos...}  the spots tried: PUSH, 2, 3, 4 x PUSH past the edge straight out (or in the
--       direction of toward), then the same in PUSH_DIRS directions, the nearest first, the opposite side last
--   Ring.vars(ent, first), Ring.put(ent, ring), Ring.of(ent) -> x, y, z, r | nil    a boss's (or his weapon's) ring on his entity: NetworkVars RingX, RingY,
--       RingZ, RingR (Float, from slot first), so they come with him, always. NW2 lost them on a listen host's own client from the second fight on
--   Ring.to_gmod(ring, x, y, z) / Ring.from_gmod(ring, gx, gy, gz)   boss space <-> GMod
--   Ring.world(ring, trace) -> the world adapter of the boss's engine calls (core/bdxcall/obj.lua, world.lua); its move holds the boss at ring.stop on
--       his own steps, but not while his script has set his flag 0
--
-- Boss space: KH2's own (cm, y DOWN, yaw = atan2(x, z); core/bossobj.lua), its origin at the ring's centre on the
-- floor: GMod x = KH2 z, GMod y = -KH2 x, GMod z = -KH2 y (core/movemath.lua's mapping with KH2's y turned down).
-- Lengths go through core/units.lua.
local Units
if include then Units = include("kh2sora/core/units.lua") else Units = require("kh2sora.core.units") end

local Ring = {}

Ring.RADIUS = 500 -- u: kh2sora_boss_ring's default = 1270 cm, DATA map/eh21.map collision (type-6 entry, COCT): a flat
-- floor at y 0 walled in by a 64-face circle whose inner edge is 1270 cm from the centre (outer 1320); his script's
-- longest distance is 1200 cm (research). Both Story and Data (the files put both in eh21: one default for both)
Ring.FLAT = Units.khcm_to_u(40) -- u: flat = within 40 cm of the centre's floor (plan 2 Task 6; ours)
Ring.SPOKES = 16 -- probe directions. GUESS (ours): enough to catch a wall or a step inside the ring
Ring.BANDS = 4 -- probe circles at r/4, r/2, 3r/4, r. GUESS (ours)
Ring.PUSH = 16 -- u past the edge for a pushed-out player. GUESS (ours): half GMod's player hull width (32 u)
Ring.EDGE = 0.01 -- u inside the edge where a clamped step ends (ours: so `inside` stays true)
Ring.BAND = 200 -- u above / below the ring's floor that still count as inside (fighters, pushes). GUESS (ours): a
-- player on a balcony or in a room below is not in the fight; ~3 player heights (72 u) covers jumps and glides

local WHY = { -- chat lines for the player who spawned (plain words, as core/nobuild.lua's)
	no_ground = "The boss needs ground to stand on. Spawn him on a flat, open floor.",
	uneven = "Not enough flat ground here. Try a more open place.",
	blocked = "Walls or props are in the way here. Try a more open place.",
	props = "This floor is not the map's own (props, for example): the boss would fall through it. Spawn him on the map's ground.", -- (sv_ring.lua onMap)
}
local STEP, LEAST = 50, 200 -- u: the slider "Size of the boss ring" (core/setmenu.lua) and the ConVar's least
function Ring.smaller(radius, fits)
	local hi = math.ceil(radius / STEP) - 1
	local lo = LEAST / STEP
	if hi < lo or not fits(LEAST) then return nil end
	while lo < hi do -- (what is big enough for one is so for each smaller one)
		local mid = math.ceil((lo + hi) / 2)
		if fits(mid * STEP) then lo = mid else hi = mid - 1 end
	end
	return lo * STEP
end
function Ring.refuse_line(why, r)
	if r and WHY[why] then return WHY[why]:gsub("Try a more open place%.", ('A smaller circle (%d) would fit: page Gameplay, "Size of the boss ring" (the host\'s).'):format(r)), nil end
	return WHY[why] or ("The boss cannot be spawned here (" .. tostring(why) .. ").")
end

function Ring.find(center, probe, radius, clear)
	radius = radius or Ring.RADIUS
	local cx, cy = center.x, center.y
	local gz, blocked = probe(cx, cy)
	if not gz then return nil, "no_ground" end
	if blocked then return nil, "blocked" end
	local spots = {}
	for n = 0, Ring.BANDS - 1 do
		local band = n == 0 and Ring.BANDS or n -- the edge first: most bad places fail there
		local r = radius * band / Ring.BANDS
		local row = {}
		for k = 0, Ring.SPOKES - 1 do
			local a = 2 * math.pi * k / Ring.SPOKES
			local x, y = cx + r * math.cos(a), cy + r * math.sin(a)
			local z, bl = probe(x, y)
			if bl then return nil, "blocked" end
			if not z or math.abs(z - gz) > Ring.FLAT then return nil, "uneven" end
			row[#row + 1] = { x = x, y = y, z = z }
		end
		spots[band] = row
	end
	if clear then
		for band = 1, Ring.BANDS do
			local row = spots[band]
			for k = 1, #row do
				if clear(row[k], row[k % #row + 1]) then return nil, "blocked" end
			end
		end
	end
	return { x = cx, y = cy, z = gz, r = radius }
end

Ring.LOOK = {} -- ours: how far, in radii; past 1 for one who looks at a wall some way in front of him (fits keeps it round him)
for i = 1, 14 do Ring.LOOK[i] = i / 8 end
Ring.LOOK_DIRS = 16
function Ring.search(center, try, radius, fits, dir)
	radius = radius or Ring.RADIUS
	local ring, why = try(center)
	if ring then return ring, nil, 0 end
	for _, k in ipairs(Ring.LOOK) do
		for i = 0, Ring.LOOK_DIRS - 1 do
			local a = (dir or 0) + 2 * math.pi * i / Ring.LOOK_DIRS
			local c = { x = center.x + radius * k * math.cos(a), y = center.y + radius * k * math.sin(a), z = center.z, r = radius }
			if fits(c) then
				ring = try(c)
				if ring then return ring, nil, radius * k end
			end
		end
	end
	return nil, why
end

local function flat_dist(ring, p)
	local dx, dy = p.x - ring.x, p.y - ring.y
	return math.sqrt(dx * dx + dy * dy), dx, dy
end

function Ring.reach(pos, me, far, at)
	local d, dx, dy = flat_dist(me, pos)
	if d <= far then return pos end
	local k = at / d
	return { x = me.x + dx * k, y = me.y + dy * k, z = me.z }
end

function Ring.inside(ring, pos)
	if pos.z and math.abs(pos.z - ring.z) > Ring.BAND then return false end
	return flat_dist(ring, pos) <= ring.r
end

-- the wall: a step that ends outside is pulled back onto the edge, straight toward the centre (so a step along the
-- wall keeps its sideways part); its height stays the mover's own. `from` is where the step started (unused by the
-- straight pull; kept for the glue, which passes it, and for a later swept version)
function Ring.clamp(ring, from, to)
	local d, dx, dy = flat_dist(ring, to)
	if d <= ring.r then return { x = to.x, y = to.y, z = to.z } end
	local k = (ring.r - Ring.EDGE) / d
	return { x = ring.x + dx * k, y = ring.y + dy * k, z = to.z }
end

-- a mover's step that began inside: where it must end, x, y | nil = where it is (always the same circle, so whoever is pressed
-- against the edge stands still there). A start up to NEAR outside counts as inside: the mover ignores a SetPos shorter than that, so the
-- server's pull back onto the edge may not have reached him
-- ring.stop (u | nil): his fighters stop there already (BossGen.STOP). One who stands between it and the edge (he joined there) comes in by IN a call
Ring.NEAR = 4 -- u (sh_move.lua's own limit)
Ring.IN = 4 -- u per 1/30 s, the mover's step, whatever the tick (ours: KH2 would put him there at once)
function Ring.hold(ring, from, to)
	local was = flat_dist(ring, from)
	if was > ring.r + Ring.NEAR then return nil end -- he was outside before: sv_boss.lua's to judge
	local r = ring.r - Ring.EDGE
	if ring.stop then r = math.max(math.min(ring.stop, ring.r) - Ring.EDGE, was - Ring.IN) end
	local d, dx, dy = flat_dist(ring, to)
	if d <= r then return nil end
	return ring.x + dx * r / d, ring.y + dy * r / d
end

-- the camera's wall (BossGen.CAMERA): an upright circle of radius r round the ring's middle. The way from inside to the eye -> where it meets the wall,
-- x, y, z | nil: it does not. It begins outside already (a boss beaten at the rim): the eye comes straight in to the wall (ours)
function Ring.eye(ring, r, fx, fy, fz, tx, ty, tz)
	local ax, ay, bx, by = fx - ring.x, fy - ring.y, tx - ring.x, ty - ring.y
	local far = bx * bx + by * by
	if far <= r * r then return nil end
	if ax * ax + ay * ay >= r * r then
		local k = r / math.sqrt(far)
		return ring.x + bx * k, ring.y + by * k, tz
	end
	local dx, dy = bx - ax, by - ay
	local a, b, c = dx * dx + dy * dy, ax * dx + ay * dy, ax * ax + ay * ay - r * r
	local t = (math.sqrt(b * b - a * c) - b) / a
	return fx + dx * t, fy + dy * t, fz + (tz - fz) * t
end

Ring.PUSH_DIRS = 16 -- (ours)
function Ring.push_spots(ring, pos, toward)
	local d, dx, dy = flat_dist(ring, toward or pos)
	if d < 1e-6 then dx, dy, d = 1, 0, 1 end -- on the centre: out along +x (ours)
	local ux, uy = dx / d, dy / d
	local out = {}
	for i = 0, Ring.PUSH_DIRS - 1 do -- 0, 1, -1, 2, -2, ..
		local a = 2 * math.pi / Ring.PUSH_DIRS * math.ceil(i / 2) * (i % 2 == 1 and 1 or -1)
		local c, s = math.cos(a), math.sin(a)
		for n = 1, 4 do
			local k = ring.r + n * Ring.PUSH
			out[#out + 1] = { x = ring.x + (ux * c - uy * s) * k, y = ring.y + (uy * c + ux * s) * k, z = pos.z }
		end
	end
	return out
end

function Ring.push_out(ring, pos, tests, toward)
	local d = flat_dist(ring, pos)
	if d >= ring.r + Ring.PUSH then return { x = pos.x, y = pos.y, z = pos.z } end
	local spots = Ring.push_spots(ring, pos, toward)
	if not tests then return spots[1] end
	for _, test in ipairs(type(tests) == "table" and tests or { tests }) do
		for _, p in ipairs(spots) do
			local ok = test(p)
			if ok then return ok == true and p or ok end
		end
	end
	return nil
end

function Ring.vars(ent, first)
	for i, n in ipairs({ "RingX", "RingY", "RingZ", "RingR" }) do ent:NetworkVar("Float", first + i - 1, n) end
end
function Ring.put(ent, ring)
	ent:SetRingX(ring.x); ent:SetRingY(ring.y); ent:SetRingZ(ring.z); ent:SetRingR(ring.r)
end
function Ring.of(ent)
	local r = ent.GetRingR and ent:GetRingR() or 0
	if r <= 0 then return nil end -- (not here yet)
	return ent:GetRingX(), ent:GetRingY(), ent:GetRingZ(), r
end

function Ring.to_gmod(ring, x, y, z)
	return ring.x + Units.khcm_to_u(z), ring.y - Units.khcm_to_u(x), ring.z - Units.khcm_to_u(y)
end
function Ring.from_gmod(ring, gx, gy, gz)
	return -Units.u_to_khcm(gy - ring.y), -Units.u_to_khcm(gz - ring.z), Units.u_to_khcm(gx - ring.x)
end
local function dir_from_gmod(nx, ny, nz) return { x = -ny, y = -nz, z = nx } end -- a direction (no origin, no scale)

-- the floor probe of a spot: from 200 cm above to 1200 cm below (EXE's floor test, -200 at EXE,
-- 1200 at EXE); GUESS: KH2's own step-to-ground (EXE) was not read, so obj_step_pos and the boss's
-- feet use the same span
Ring.GROUND_UP, Ring.GROUND_DOWN = 200, 1200
Ring.HEAD = 170 -- cm over his feet: what a ceiling stops. GUESS (as BossRun.BODY_H; KH2 pushes his collision record, not read)
Ring.CHEST = 60 -- cm over his feet: where the traces up (a ceiling) and the test of a new spot in the air start (ours:
-- over a slope's rise in one step, under any ceiling he can stand below)
Ring.LIFT = 2 -- cm over his feet: where the floor probe starts in the air (ours: a start on the face itself may count as solid)
-- world.floor (plan 5 Task 2 fix 2; ours: a map's floor may rise inside the ring, KH2's arena is flat): how far over a buried
-- start the ground may be = twice FLAT (one end 40 cm under the centre's floor, the other 40 cm over it), searched in steps
Ring.RISE, Ring.RISE_STEP = 2 * Units.u_to_khcm(Ring.FLAT), 20

-- The world adapter in boss space. trace(ax, ay, az, bx, by, bz, world) -> hit, hx, hy, hz, nx, ny, nz, solid (GMod units; the
-- glue's line, sv_ring.lua; world = true: the map alone, no entity; solid = it started inside something). Without a trace: a flat floor at the centre's height and nothing in the way.
--   line(a, b) -> hit, pos, normal, solid
--   floor(a, b) -> hit, pos, normal      a line straight down for a script's floor test. A start under rising ground (solid, or
--       a miss: one-sided ground is not seen from below) looks again, the map alone: a solid start from the first free spot
--       over it, in RISE_STEP steps, so the ground it is buried in and nothing higher; a free start only when nothing is over
--       it (else it stands under a ceiling with no floor: a miss). Ground more than RISE over the start is no floor (a wall).
--       A floor more than RISE under the start is looked at again too: hollow ground (one-sided, solid far below it) up to RISE over
--       the start is the floor, if nothing stands between; a pit, a ledge, a room under a slab keep the first answer
--   ground(x, y, z[, air]) -> y | nil       move(o, dx, dy, dz) -> x, y, z
function Ring.world(ring, trace)
	local w = {}
	function w.line(a, b, world)
		if not trace then
			-- the flat floor at y 0; a line down from the floor itself hits it, one up from it does not (as a GMod trace)
			if (a.y <= 0 and b.y >= 0 and a.y < b.y) or (a.y > 0 and b.y <= 0) then
				local t = a.y / (a.y - b.y)
				return true, { x = a.x + (b.x - a.x) * t, y = 0, z = a.z + (b.z - a.z) * t }, { x = 0, y = -1, z = 0 }
			end
			return false
		end
		local ax, ay, az = Ring.to_gmod(ring, a.x, a.y, a.z)
		local bx, by, bz = Ring.to_gmod(ring, b.x, b.y, b.z)
		local hit, hx, hy, hz, nx, ny, nz, solid = trace(ax, ay, az, bx, by, bz, world)
		if not hit then return false, nil, nil, solid end
		local x, y, z = Ring.from_gmod(ring, hx, hy, hz)
		return true, { x = x, y = y, z = z }, dir_from_gmod(nx or 0, ny or 0, nz or 0), solid
	end
	function w.floor(a, b)
		local hit, p, n, solid = w.line(a, b)
		if not trace or (hit and not solid and p.y - a.y <= Ring.RISE) then return hit, p, n end
		local low, lown = hit and not solid and p, n
		local function from(up) return w.line({ x = a.x, y = a.y - up, z = a.z }, b, true) end
		local top = Ring.RISE + Ring.RISE_STEP
		local function covered() -- something over the start
			local over, _, _, inside = w.line(a, { x = a.x, y = a.y - top, z = a.z }, true)
			return over or inside
		end
		if low then
			if covered() then return true, low, lown end
			hit, p, n, solid = from(top)
			if hit and not solid and p.y < low.y and a.y - p.y <= Ring.RISE + 1e-3 then return true, p, n end
			return true, low, lown
		end
		hit, p, n, solid = from(0)
		if solid then
			for up = Ring.RISE_STEP, top, Ring.RISE_STEP do
				hit, p, n, solid = from(up)
				if not solid then break end
			end
		elseif not hit then
			if covered() then return false end
			hit, p, n, solid = from(top)
		end
		if not hit or solid or a.y - p.y > Ring.RISE + 1e-3 then return false end
		return true, p, n
	end
	-- the floor under feet at (x, y, z). On the ground: from GROUND_UP over them, but below a ceiling lower than that. air
	-- (fix round 1, I1): in the air from his own height (w.floor: a buried start finds the ground it is in, nothing higher), so
	-- never the top of what is over him. A start inside something solid is no floor
	function w.ground(x, y, z, air)
		if trace and air then
			local hit, p = w.floor({ x = x, y = y - Ring.LIFT, z = z }, { x = x, y = y + Ring.GROUND_DOWN, z = z })
			return hit and p.y or nil
		end
		local top = y - Ring.GROUND_UP
		if trace then
			local over, c, _, inside = w.line({ x = x, y = y - Ring.CHEST, z = z }, { x = x, y = top, z = z })
			if over and not inside then top = c.y + 1 end
		end
		local hit, p, _, solid = w.line({ x = x, y = top, z = z }, { x = x, y = y + Ring.GROUND_DOWN, z = z })
		return hit and not solid and p.y or nil
	end
	-- the boss's step: through the ring's wall (Ring.clamp), then onto the floor unless he is in the air (a jump, or a
	-- motion whose root track lifts him).
	-- GUESS (D-BOSS-6): KH2 moves him through its own collision (walls, steps); ours has only the ring and the floor
	-- ring.leap (BossGen.LEAP): with his flag 0 he may go so far, past the ring's edge. ring.stop (BossGen.STOP): the room's faces hold his body earlier, but not while his flag 0 is set (EXE: no map collision). Farther out than
	-- that without the flag (his script put him there) he comes in as he walks, not out (ours: KH2 may push him in at once, not traced)
	local inner = {}
	local function wall(o, fx, fy)
		local fl = o.flags and o.flags[0] or 0
		if fl % 2 == 1 and ring.leap then
			inner.x, inner.y, inner.r = ring.x, ring.y, math.max(ring.r, ring.leap)
			return inner
		end
		if not ring.stop or ring.stop >= ring.r or fl % 2 == 1 then return ring end
		inner.x, inner.y, inner.r = ring.x, ring.y, math.min(ring.r, math.max(ring.stop, math.sqrt((fx - ring.x) ^ 2 + (fy - ring.y) ^ 2)))
		return inner
	end
	function w.move(o, dx, dy, dz)
		local p = o.pos
		local x, y, z = p.x + dx, p.y + dy, p.z + dz
		local gx, gy, gz = Ring.to_gmod(ring, x, y, z)
		local fx, fy, fz = Ring.to_gmod(ring, p.x, p.y, p.z)
		local c = Ring.clamp(wall(o, fx, fy), { x = fx, y = fy, z = fz }, { x = gx, y = gy, z = gz })
		x, y, z = Ring.from_gmod(ring, c.x, c.y, c.z)
		-- fix round 1 (I1): what is over him stops him: his head (HEAD) stays under it; and in the air he does not go sideways
		-- into something solid (KH2's collision EXE pushes his body out of both; ours: lines, GUESS-light)
		local up = o.air or o.root_air or o.float or o.flying
		if trace and (up or y < p.y) then
			local over, hp, _, inside = w.line({ x = x, y = p.y - Ring.CHEST, z = z }, { x = x, y = math.min(y, p.y) - Ring.HEAD, z = z })
			if inside then
				x, z = p.x, p.z
				over, hp, _, inside = w.line({ x = x, y = p.y - Ring.CHEST, z = z }, { x = x, y = math.min(y, p.y) - Ring.HEAD, z = z })
			end
			if y < p.y and (over or inside) then y = inside and p.y or math.min(p.y, math.max(y, hp.y + Ring.HEAD)) end
		end
		-- root_air: a lifting root track; float: a range 3 / 24 / 30 holds him; flying: the fly action 5 (flags 0x102: bit 1
		-- -> EXE skips the floor) (plan 4 Task 4, core/bossobj.lua)
		if not up then
			-- his flag 0: no map collision (EXE), so no floor pulls him down: his script puts him 350 cm up behind the wall for the high dive and lets
			-- him wait there. He does not go under it either (ours: a map's ground is not flat)
			local g, free = w.ground(x, p.y, z), o.flags and (o.flags[0] or 0) % 2 == 1
			if g and (not free or y > g) then y = g end
		elseif o.flying or o.float then
			-- final fix wave: the fly / a float skips the snap but never sinks under the floor (KH2 y down). GUESS-light
			-- (D-BOSS-6): KH2's collision (EXE) runs for every action; flags 0x102 only gate takeoff / landing
			local g = w.ground(x, p.y, z, true)
			if g and y > g then y = g end
		end
		return x, y, z
	end
	-- plan 4 Task 7b: obj_move_to_space (EXE: a body sphere grown up to r, pushed out of the collision).
	-- GUESS-light (KH2's collision is not ours): r clear of the ring's wall (straight toward the centre; a ring narrower
	-- than r: the centre) and of the map's walls (SPACE_DIRS flat lines r long, SPACE_UP over his feet: each one that
	-- hits pushes him back by the rest, summed, once), then onto the floor
	function w.space(o, r)
		local p = o.pos
		local x, y, z = p.x, p.y, p.z
		if trace then
			local up = y - Ring.SPACE_UP
			local px, pz = 0, 0
			for i = 0, Ring.SPACE_DIRS - 1 do
				local a = 2 * math.pi * i / Ring.SPACE_DIRS
				local dx, dz = math.sin(a), math.cos(a)
				local hit, hp = w.line({ x = x, y = up, z = z }, { x = x + dx * r, y = up, z = z + dz * r })
				if hit then
					local d = math.sqrt((hp.x - x) ^ 2 + (hp.z - z) ^ 2)
					px, pz = px - dx * (r - d), pz - dz * (r - d)
				end
			end
			x, z = x + px, z + pz
		end
		local R = Units.u_to_khcm(ring.r - Ring.EDGE)
		local d = math.sqrt(x * x + z * z)
		if d > R - r and d > 0 then
			local k = math.max(R - r, 0) / d
			x, z = x * k, z * k
		end
		y = w.ground(x, y, z) or y
		return x, y, z
	end
	return w
end
Ring.SPACE_UP = 100 -- cm over his feet (GUESS, ours)
Ring.SPACE_DIRS = 8 -- (GUESS, ours)

return Ring
