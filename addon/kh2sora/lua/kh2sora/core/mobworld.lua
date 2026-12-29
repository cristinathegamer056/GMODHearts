-- The world as one enemy meets it: core/ring.lua's (line, hit, floor, space) without a ring, with floor, walls and roof of its own, and a step's edge. Pure.
-- Under GMod: include("kh2sora/core/mobworld.lua"); LuaJIT: require.
--   MobWorld.new(origin, trace[, shut, things, row]) -> world, ring       origin = { x, y, z } (u): the middle of the enemy's own space, where it was put; trace = sv_ring.lua's
--       RingLine | nil (a flat floor: tests). ring = that space for core/ring.lua (Ring.to_gmod, Ring.put)
--       shut() -> { x, y, z, r } | nil (u): the round place it may not enter now (a boss's ring, its own body counted in): it slides along the edge. Who is inside goes free
--       things | nil = what players have put there, props and doors (decided, 2026-12-26: they stop an enemy; sv_mobworld.lua has them, in u):
--           things.line(ax, ay, az, bx, by, bz) -> as trace, the map and the things together, without the things it starts in
--           upright bars, z0 to z1 high, swept along (-> hit, x, y, nx, ny, nz: where its middle is then, the face it met):
--           things.near(ax, ay, z0, z1, bx, by) -> is there one round it at all
--           things.box(..)     as wide as a player: where he does not get through, it does not either. Without those it stands in already; then a seventh answer: true
--           things.close(..)   its middle, against those that this last box left out; without the ones its middle is in
--           things.gap(..)     as wide, against the map alone: a doorway half shut by a prop. No hit if it stands in the map's own
--       One in which it stands, for it was put or dropped there, does not count until it is out of it: so nothing ever holds it. The others do
--       row | nil = what its kind is (core/mobrows.lua): fly = true: it flies for good, so no drop holds it as long as there is a floor of the map under it, however deep
--           (D-MOB-222), and "stuck" is no reason to give up (world.fly: core/bossobj.lua); wall = { r, up } cm: how near a wall comes to its middle, and with up the height
--           of that middle: a roof stops it at up + r. nil = WALL, HEAD below (D-MOB-223). waits = true: range 21 holds its act (world.waits)
--   world.thing                                              the last way ended at a thing (core/bossobj.lua: no reason to give up)
--   world.mob = true                                         by it core/bossobj.lua knows that this is an ordinary enemy and no boss
--   world.move(o, dx, dy, dz) -> x, y, z, floor | nil        floor = its height under that place, as far as Ring.GROUND_DOWN below
--   world.ground(x, y, z) -> floor | nil                     from STEP over that place down
--   world.step(o, v, dist, up, down) -> 0..3, edge           what lies on o's way along v (its height left out), dist cm on: EXE. 0 level, 1 higher, 2 lower,
--       3 something in the way (edge false) or nothing below (edge true)
-- Movement (EXE): on the ground the way goes along the floor it stands on, as long as asked. KH2 moves a ball of 90 cm, its middle 115 up, through its map
-- (DATA: the collision row type 0 of all four); a map of Garry's Mod has doors narrower than that and steps higher than its 25 cm. Ours (D-MOB-11, 12): lines for a body as
-- wide as its push row, and Source's step. Few lines: one to the floor, one ahead; near a wall one or two more. Between the things of players it is as wide as a player (D-MOB-19)
local Ring, Units
if include then Ring, Units = include("kh2sora/core/ring.lua"), include("kh2sora/core/units.lua")
else Ring, Units = require("kh2sora.core.ring"), require("kh2sora.core.units") end
local MobWorld = {}

MobWorld.R = 65536 -- u: wider than any map (ours): nothing holds it in
local PH, BALL = 115, 90 -- cm: DATA obj/M_EX020, M_EX990, M_EX010, M_EX420.mdlx, collision row type 0 (EXE -> obj+0x73C, +0x6F0)
MobWorld.STEP = 0.4 * PH -- cm: 46. EXE x obj+0x73C: what check_step calls level. Ours: also how high it steps up and how far down it stays on the floor
                         -- (KH2: 25 and 24): 18 u = 45.7 cm is the highest step of Garry's Mod's maps
MobWorld.HEAD = PH + BALL -- cm over its feet: what a roof stops
MobWorld.DEEP = 100000 -- cm: so far down KH2 looks for a floor (EXE); here only for one that flies for good
MobWorld.AHEAD = 0.2 * BALL -- cm: how far over its step it feels for an edge. EXE x obj+0x6F0
MobWorld.WALL = 45 -- cm: the widest of their push rows (DATA; 40 to 45): how near a wall comes to its middle
MobWorld.LOW = 15 -- cm: the same for what is lower than two steps, so that stairs are none (ours, GUESS)
MobWorld.STEEP = 0.7 -- a face whose normal is flatter than this is a wall (Source's own: 45.6 degrees)
MobWorld.STILL = 5 -- frames: standing where it stood it asks for its floor again only then (ours: a lift may rise 200 u a second and not pass it)

local U = Units.u_to_khcm(1) -- cm
local TALL = 71 * U -- cm: where their bars end: a player stands 72 u high, a doorway of that height is one
local HELD = 60 -- frames
local PACE, PACES = 4, 6 -- u: so it feels for steps of theirs ahead, up to a player's half width on the slant
local TOUCH = 0.05 -- cm

local function len(x, z) return math.sqrt(x * x + z * z) end

function MobWorld.new(origin, trace, shut, things, row)
	local ring = { x = origin.x, y = origin.y, z = origin.z, r = MobWorld.R }
	local w = Ring.world(ring, trace)
	w.mob, w.SNAP, w.AHEAD = true, MobWorld.STEP, MobWorld.AHEAD
	w.fly, w.waits = row and row.fly or nil, row and row.waits or nil
	local size = row and row.wall or {}
	local WALL, middle = size.r or size[1] or MobWorld.WALL, size.up or size[2]
	local HEAD = middle and middle + WALL or MobWorld.HEAD
	local DOWN = w.fly and MobWorld.DEEP or Ring.GROUND_DOWN
	local both = things and Ring.world(ring, things.line).line
	local function any(a, b) -- the map and the things
		if both then
			local hit, p, n, solid = both(a, b)
			if not solid then return hit, p, n, false end
		end
		return w.line(a, b)
	end

	local kx, ky, kz, kg, kn, age = nil, nil, nil, nil, nil, 0 -- the last answer: place, floor, its normal
	function w.ground(x, y, z)
		if x == kx and y == ky and z == kz and age < MobWorld.STILL then return kg end
		local hit, p, n, solid = any({ x = x, y = y - MobWorld.STEP, z = z }, { x = x, y = y + DOWN, z = z })
		kx, ky, kz, age = x, y, z, 0
		if solid then kg, kn = y, nil -- (in something solid, a door shut on it: it stays as high as it is and can get out)
		else kg, kn = hit and p.y or nil, hit and n or nil end
		return kg
	end

	-- a face before p on the way (dx, dz), up cm over its feet -> its normal (flat, toward p), how far p's middle is from it | nil; solid
	local function face(p, dx, dz, up)
		local l, y = len(dx, dz), p.y - up
		local k = (l + 2 * WALL) / l
		local hit, h, n, solid = w.line({ x = p.x, y = y, z = p.z }, { x = p.x + dx * k, y = y, z = p.z + dz * k })
		if solid then return nil, nil, nil, true end
		local f = hit and len(n.x, n.z) or 0
		if f <= MobWorld.STEEP then return nil end
		local nx, nz = n.x / f, n.z / f
		return nx, nz, (p.x - h.x) * nx + (p.z - h.z) * nz
	end
	local was = {} -- the last face near it, and the one over it
	local function high(p, dx, dz, nx, nz, s)
		local d = p.x * nx + p.z * nz - s
		if was.nx and math.abs(nx - was.nx) + math.abs(nz - was.nz) < 1e-3 and math.abs(d - was.d) < 0.1 and math.abs(p.y - was.y) < 1 then
			if not was.hx then return nil end
			return was.hx, was.hz, p.x * was.hx + p.z * was.hz - was.hd
		end
		local hx, hz, hs = face(p, dx, dz, 2 * MobWorld.STEP + 1)
		was.nx, was.nz, was.d, was.y = nx, nz, d, p.y
		was.hx, was.hz, was.hd = hx, hz, hx and p.x * hx + p.z * hz - hs
		return hx, hz, hs
	end
	-- a bar of things.<which>, lo to hi cm over its feet, along (dx, dz) and more cm on -> the face's normal, how far its middle may still go toward it | nil
	local function bar(which, p, dx, dz, lo, hi, more)
		local l = len(dx, dz)
		local k = (l + more) / l
		local ax, ay, z0 = Ring.to_gmod(ring, p.x, p.y - lo, p.z)
		local bx, by, z1 = Ring.to_gmod(ring, p.x + dx * k, p.y - hi, p.z + dz * k)
		local hit, hx, hy, nx, ny, _, beside = things[which](ax, ay, z0, z1, bx, by)
		if which == "near" then return hit end
		local f = hit and len(nx, ny) or 0
		if f <= MobWorld.STEEP then return nil, nil, nil, beside end
		local x, _, z = Ring.from_gmod(ring, hx, hy, ring.z)
		local ux, uz = -ny / f, nx / f -- (boss space: x = -y, z = x)
		return ux, uz, (p.x - x) * ux + (p.z - z) * uz, beside
	end
	-- how high its middle would climb on this way, step by step (cm)
	local function climb(p, dx, dz)
		local l, up = len(dx, dz), 0
		local d = U * PACE / l
		for k = 1, PACES do
			local x, z = p.x + dx * d * k, p.z + dz * d * k
			local hit, h, _, solid = any({ x = x, y = p.y - up - MobWorld.STEP, z = z }, { x = x, y = p.y - up + 1, z = z })
			if solid then break end
			if hit then up = math.max(up, p.y - h.y) end
		end
		return up
	end
	local LO = MobWorld.STEP + 1 -- cm: a bar begins so high over its feet. In the air a little under what it still lands on (w.ground), so that nothing is between the two
	-- the wall of theirs (which = "gap": of the map) on this way; no step -> as bar, and how near it may come | nil
	local function wall(which, p, dx, dz)
		local more = which == "close" and 2 * MobWorld.WALL or 1
		local function met(lo)
			local nx, nz, s = bar(which, p, dx, dz, lo, math.max(TALL, lo + LO), more)
			if not nx then return nil end
			local r = which == "close" and math.min(s, MobWorld.WALL) or TOUCH -- (it stands beside that one already: no nearer, not pushed out)
			if r - (s + dx * nx + dz * nz) > 1e-3 then return nx, nz, s, r end
		end
		local nx, nz, s, r = met(LO)
		if not nx or met(2 * MobWorld.STEP + 1) then return nx, nz, s, r end
		local up = climb(p, dx, dz)
		if up < 1 then return nx, nz, s, r end
		return met(up + LO)
	end
	local seen = nil -- is one round it: asked once a frame
	-- what holds it back most there -> normal, how near it may come, how near it is, how much ; does something hold that it stands beside | nil
	local function theirs(p, dx, dz)
		if seen == nil then seen = bar("near", p, dx, dz, LO, TALL, 0) end
		if not seen then w.loose = nil return nil end
		local bx, bz, br, bs, most = nil, nil, nil, nil, 0
		local function hold(nx, nz, s, r)
			local over = nx and r - (s + dx * nx + dz * nz) or 0
			if over > most then bx, bz, br, bs, most = nx, nz, r, s, over end
		end
		local _, _, _, beside = bar("box", p, dx, dz, LO, TALL, 1)
		if not beside then w.loose = nil
		elseif not w.loose then hold(wall("close", p, dx, dz)) end
		local close = bx ~= nil
		hold(wall("box", p, dx, dz))
		hold(wall("gap", p, dx, dz))
		return bx, bz, br, bs, most, close
	end
	-- in a hole between things that it stands beside, on all four sides: they let it go until it is out of them (nothing holds it for good)
	local function hole(p)
		bar("box", p, 1, 0, LO, TALL, 1)
		for k = 0, 3 do
			local a = k * math.pi / 2
			if not bar("close", p, math.cos(a), math.sin(a), LO, TALL, MobWorld.WALL) then return false end
		end
		return true
	end
	local held = 0 -- frames in a row it got nowhere beside a thing
	local function none(p, beside)
		held = beside and held + 1 or 0
		if held >= HELD then held, w.loose = 0, hole(p) or nil end
		return 0, 0
	end
	-- the way without what goes into a wall
	local function walls(p, dx, dz, up)
		local first, beside
		LO = MobWorld.STEP + (up and -1 or 1)
		seen = nil
		for _ = 1, 2 do
			if len(dx, dz) < 1e-6 then return none(p, beside) end
			local nx, nz, s, solid = face(p, dx, dz, MobWorld.STEP + 1)
			if solid then return dx, dz end
			local r, over = MobWorld.LOW, 0
			if nx then
				if s + dx * nx + dz * nz < WALL then
					local hx, hz, hs = high(p, dx, dz, nx, nz, s)
					if hx and hs + dx * hx + dz * hz < WALL then nx, nz, s, r = hx, hz, hs, WALL end
				end
				r = math.max(0, math.min(r, s)) -- (nearer already: no farther in, and not pushed out)
				over = r - (s + dx * nx + dz * nz)
			end
			if w.fly and up and middle then -- what is beside its middle, over those two lines: a wall over a low passage (D-MOB-223). In it already: it gets out
				local mx, mz, ms = face(p, dx, dz, middle)
				local mr = mx and math.max(0, math.min(WALL, ms)) or 0
				local more = mx and mr - (ms + dx * mx + dz * mz) or 0
				if more > over then nx, nz, s, r, over = mx, mz, ms, mr, more end
			end
			if things then -- one of the two holds it back more
				local tx, tz, tr, ts, more, close = theirs(p, dx, dz)
				beside = beside or close
				if tx and more > over then nx, nz, s, r, over, w.thing = tx, tz, ts, tr, more, true end
			end
			if over <= 0 then held = 0 return dx, dz end
			dx, dz = dx + nx * over, dz + nz * over
			if first and dx * first[1] + dz * first[2] < first[3] - 1e-3 then return none(p, beside) end -- (a corner)
			first = { nx, nz, r - s }
		end
		if w.thing and len(dx, dz) > 1e-6 and theirs(p, dx, dz) then return none(p, beside) end -- (a third one)
		held = 0
		return dx, dz
	end

	local had, under = true, nil -- there was a floor under it; that floor's normal
	local function move(o, dx, dy, dz)
		local p = o.pos
		local free = o.flags and (o.flags[0] or 0) % 2 == 1 -- its flag 0: no map collision (EXE)
		local up = o.air or o.root_air or o.float or o.flying
		age = age + 1
		if not up and not free and under and -under.y > MobWorld.STEEP then -- along the floor, as long as asked (EXE)
			local l, dot = math.sqrt(dx * dx + dy * dy + dz * dz), dx * under.x + dy * under.y + dz * under.z
			local x, y, z = dx - under.x * dot, dy - under.y * dot, dz - under.z * dot
			local q = math.sqrt(x * x + y * y + z * z)
			if q > 1e-6 then dx, dz = x / q * l, z / q * l else dx, dz = 0, 0 end
		end
		w.thing = nil
		if not free then dx, dz = walls(p, dx, dz, up) end
		local x, y, z = p.x + dx, p.y + dy, p.z + dz
		if y < p.y and up and not free then
			local over, h, _, solid = any({ x = x, y = p.y - Ring.CHEST, z = z }, { x = x, y = y - HEAD, z = z })
			if solid then x, y, z = p.x, p.y, p.z
			elseif over then y = math.min(p.y, math.max(y, h.y + HEAD)) end
			if x == p.x and z == p.z then return x, y, z end
		end
		local g = w.ground(x, p.y, z)
		if not g and had and not free and (x ~= p.x or z ~= p.z) then -- nothing below: it does not go there, whatever carries it (ours: it would fall for ever)
			x, z = p.x, p.z
			g = w.ground(x, p.y, z)
		end
		if g and g < p.y - 0.1 and kn and -kn.y <= MobWorld.STEEP and not up and not free then -- too steep to go up: along it, else not at all
			local f = len(kn.x, kn.z)
			local nx, nz = kn.x / f, kn.z / f
			local into = math.min(0, (x - p.x) * nx + (z - p.z) * nz)
			x, z = x - nx * into, z - nz * into
			g = w.ground(x, p.y, z)
			if not g or g < p.y - 0.1 and kn and -kn.y <= MobWorld.STEEP then x, z = p.x, p.z; g = w.ground(x, p.y, z) end
		end
		had, under = g ~= nil, kn
		if not up then
			if free then y = g and math.min(y, g) or y
			else y = g and g - p.y <= MobWorld.STEP and g or p.y end -- (lower than that: it leaves the floor, core/bossobj.lua)
		elseif g then y = math.min(y, g) end -- (in the air too its feet are never in the floor: over a lip it rises onto it)
		return x, y, z, g
	end

	function w.move(o, dx, dy, dz)
		local p = o.pos
		local x0, z0 = p.x, p.z
		local x, y, z, g = move(o, dx, dy, dz)
		local c = shut and shut()
		if not c then return x, y, z, g end
		local gx, gy, gz = Ring.to_gmod(ring, x, y, z)
		local d = math.sqrt((gx - c.x) ^ 2 + (gy - c.y) ^ 2)
		if d >= c.r or math.abs(gz - c.z) > Ring.BAND then return x, y, z, g end
		local fx, fy = Ring.to_gmod(ring, x0, y, z0)
		if (fx - c.x) ^ 2 + (fy - c.y) ^ 2 < (c.r - 1) ^ 2 then return x, y, z, g end
		if d < 1e-3 then return x0, y, z0, g end
		x, y, z = Ring.from_gmod(ring, c.x + (gx - c.x) / d * c.r, c.y + (gy - c.y) / d * c.r, gz)
		g = w.ground(x, y, z)
		if not (o.air or o.root_air or o.float or o.flying) then y = g and g - y <= MobWorld.STEP and g or y end
		return x, y, z, g
	end

	function w.step(o, v, dist, up, down)
		local p = o.pos
		if not p then return 0, false end
		local l = len(v[1], v[3])
		local k = l > 0 and dist / l or 0
		local a = { x = p.x, y = p.y - up, z = p.z }
		local b = { x = p.x + v[1] * k, y = a.y, z = p.z + v[3] * k }
		if k ~= 0 and any(a, b) then return 3, false end
		local hit, q = any(b, { x = b.x, y = b.y + up + down, z = b.z })
		if not hit then return 3, true end
		if q.y < p.y - MobWorld.STEP then return 1, false end
		if q.y > p.y + MobWorld.STEP then return 2, false end
		return 0, false
	end
	return w, ring
end

return MobWorld
