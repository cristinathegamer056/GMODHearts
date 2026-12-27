-- The boss ring (core/ring.lua): the flat-area test on spawn, the wall for fighters and the boss, the push-out for
-- everybody else, and the boss-space world adapter. GMod units, z up; boss space = KH2 cm, y down, origin = the ring's
-- centre on its floor. Made-up grounds, no GMod.
local check = require("lib.check")
local Ring = require("kh2sora.core.ring")
local Units = require("kh2sora.core.units")

local EPS = 1e-6
local function flat(z) return function(x, y) return z, false end end

check.run("no flat open area refuses", function()
	local c = { x = 100, y = -50, z = 10 }
	-- a step 60 cm (23.6 u) high somewhere in the ring: uneven
	local r, why = Ring.find(c, function(x, y) if x > 400 then return 10 + Units.khcm_to_u(60), false end return 10, false end)
	check.eq(r, nil, "a step refuses"); check.eq(why, "uneven")
	-- a wall (or a crowd of props) between the centre and a spot: blocked
	r, why = Ring.find(c, function(x, y) return 10, y > 300 end)
	check.eq(r, nil, "a wall refuses"); check.eq(why, "blocked")
	-- a drop (no ground under a spot) inside the ring: uneven
	r, why = Ring.find(c, function(x, y) if y < -600 then return nil, false end return 10, false end, 900) -- a 900 u ring
	check.eq(r, nil, "a hole refuses"); check.eq(why, "uneven")
	-- no ground under the spawn point at all
	r, why = Ring.find(c, function() return nil, false end)
	check.eq(r, nil); check.eq(why, "no_ground")
	-- each refusal has one chat line
	for _, w in ipairs({ "uneven", "blocked", "no_ground" }) do
		local line = Ring.refuse_line(w)
		check.eq(type(line), "string", w); check.eq(line:find("\n"), nil, "one line")
	end
end)

check.run("a flat open area makes a ring (default radius, centre on its floor)", function()
	local r = assert(Ring.find({ x = 100, y = -50, z = 30 }, flat(12)))
	check.eq(r.r, Ring.RADIUS); check.eq(Ring.RADIUS, 500, "DATA eh21 collision: the wall circle at 1270 cm (fix wave A2)")
	check.eq(r.x, 100); check.eq(r.y, -50); check.eq(r.z, 12)
	-- 39 cm up and down is still flat (within 40 cm of the centre's height)
	local d = Units.khcm_to_u(39)
	r = Ring.find({ x = 0, y = 0, z = 0 }, function(x, y)
		if x > 1e-6 then return d, false elseif x < -1e-6 then return -d, false end
		return 0, false
	end)
	check.eq(r ~= nil, true, "within 40 cm")
	-- the host's radius
	r = Ring.find({ x = 0, y = 0, z = 0 }, flat(0), 300)
	check.eq(r.r, 300)
	-- every probe is inside the radius
	local far = 0
	Ring.find({ x = 0, y = 0, z = 0 }, function(x, y) far = math.max(far, math.sqrt(x * x + y * y)); return 0, false end, 300)
	check.near(far, 300, 1e-6, "the edge is probed")
end)

check.run("clamp stops at the edge for a fighter walking out", function()
	local ring = { x = 0, y = 0, z = 0, r = 100 }
	local p = Ring.clamp(ring, { x = 90, y = 0, z = 5 }, { x = 120, y = 0, z = 6 })
	check.near(p.x, 100, 0.05, "stopped at the edge"); check.near(p.y, 0, EPS); check.eq(p.z, 6, "height is his own")
	check.eq(Ring.inside(ring, p), true, "still inside")
	-- along the wall: the sideways part stays
	p = Ring.clamp(ring, { x = 0, y = 99, z = 0 }, { x = 20, y = 110, z = 0 })
	check.near(math.sqrt(p.x * p.x + p.y * p.y), 100, 0.05); check.eq(p.x > 0, true, "slides along")
	-- inside stays where it is
	p = Ring.clamp(ring, { x = 0, y = 0, z = 0 }, { x = 30, y = -40, z = 1 })
	check.eq(p.x, 30); check.eq(p.y, -40)
	check.eq(Ring.inside(ring, { x = 70, y = 70, z = 0 }), true)
	check.eq(Ring.inside(ring, { x = 80, y = 80, z = 0 }), false)
end)

check.run("push_out moves a non-fighter just outside", function()
	local ring = { x = 10, y = 20, z = 0, r = 100 }
	local p = Ring.push_out(ring, { x = 40, y = 20, z = 7 })
	local d = math.sqrt((p.x - 10) ^ 2 + (p.y - 20) ^ 2)
	check.eq(d > 100, true, "outside"); check.eq(d <= 100 + 2 * Ring.PUSH, true, "just outside")
	check.near(p.y, 20, EPS, "straight out from the centre"); check.eq(p.x > 40, true); check.eq(p.z, 7)
	check.eq(Ring.inside(ring, p), false)
	-- standing on the centre still goes out
	p = Ring.push_out(ring, { x = 10, y = 20, z = 0 })
	check.eq(Ring.inside(ring, p), false, "from the centre")
	-- somebody far away stays
	p = Ring.push_out(ring, { x = 500, y = 20, z = 0 })
	check.eq(p.x, 500)
end)

check.run("boss space: KH2 cm, y down, around the ring centre", function()
	local ring = { x = 1000, y = 2000, z = 50, r = 900 }
	local gx, gy, gz = Ring.to_gmod(ring, 0, -254, 254)
	check.near(gx, 1100, 1e-6, "KH2 z = GMod x"); check.near(gy, 2000, 1e-6); check.near(gz, 150, 1e-6, "y down: -254 cm is 100 u up")
	gx, gy = Ring.to_gmod(ring, 254, 0, 0)
	check.near(gy, 1900, 1e-6, "KH2 x = GMod -y")
	local x, y, z = Ring.from_gmod(ring, 1100, 1900, 150)
	check.near(x, 254, 1e-6); check.near(y, -254, 1e-6); check.near(z, 254, 1e-6)
end)

check.run("the world adapter: line, ground, move clamps the boss at the wall", function()
	local ring = { x = 0, y = 0, z = 0, r = 100 } -- 254 cm
	-- GMod: a floor at z 0 everywhere
	local function trace(ax, ay, az, bx, by, bz)
		if (az > 0) == (bz > 0) and az ~= 0 and bz ~= 0 then return false end
		local t = az / (az - bz)
		return true, ax + (bx - ax) * t, ay + (by - ay) * t, 0, 0, 0, 1
	end
	local w = Ring.world(ring, trace)
	local hit, pos, n = w.line({ x = 0, y = -100, z = 0 }, { x = 0, y = 100, z = 0 })
	check.eq(hit, true); check.near(pos.y, 0, 1e-6); check.near(n.y, -1, 1e-6, "GMod up = KH2 -y")
	check.near(w.ground(50, -30, 20), 0, 1e-6, "the floor under a spot")
	local o = { pos = { x = 0, y = 0, z = 200 }, air = false }
	local x, y, z = w.move(o, 0, 0, 100) -- would walk 46 cm past the edge
	check.near(z, 254, 0.05, "stopped at the edge"); check.near(y, 0, 1e-6, "on the floor")
	o = { pos = { x = 0, y = -50, z = 0 }, air = true }
	x, y, z = w.move(o, 10, -5, 0)
	check.near(y, -55, 1e-6, "in the air: no floor snap"); check.near(x, 10, 1e-6)
	-- no trace: a flat floor at the centre's height, nothing in the way
	w = Ring.world(ring, nil)
	check.eq((w.line({ x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 100 })), false)
end)

check.run("a pillar between two spokes refuses (the chords are checked)", function()
	local c = { x = 0, y = 0, z = 0 }
	-- a pillar (radius 10 u) halfway between spoke 0 and spoke 1 on the outer circle: no probe point and no
	-- centre-to-spot line touches it
	local a1 = 2 * math.pi / Ring.SPOKES
	local px, py = 900 * (1 + math.cos(a1)) / 2, 900 * math.sin(a1) / 2
	local function seg_dist(a, b)
		local dx, dy = b.x - a.x, b.y - a.y
		local t = math.max(0, math.min(1, ((px - a.x) * dx + (py - a.y) * dy) / (dx * dx + dy * dy)))
		return math.sqrt((a.x + dx * t - px) ^ 2 + (a.y + dy * t - py) ^ 2)
	end
	local probe = function(x, y) return 0, seg_dist({ x = 0, y = 0 }, { x = x, y = y }) < 10 end
	local clear = function(a, b) return seg_dist(a, b) < 10 end
	check.eq(Ring.find(c, probe, 900) ~= nil, true, "the spokes alone miss it") -- a 900 u ring (the pillar at its edge)
	local r, why = Ring.find(c, probe, 900, clear)
	check.eq(r, nil); check.eq(why, "blocked")
	check.eq(Ring.find(c, probe, 900, function() return false end) ~= nil, true, "open chords pass")
end)

check.run("push_out never puts anybody into something solid", function()
	local ring = { x = 0, y = 0, z = 0, r = 100 }
	-- solid just outside on +x (up to 140 u): the first free spot further out
	local p = Ring.push_out(ring, { x = 50, y = 0, z = 0 }, function(q) return not (q.x > 0 and q.x < 140) end)
	check.eq(p.x >= 140, true, "further out"); check.eq(Ring.inside(ring, p), false)
	-- the whole +x side is solid: the opposite side
	p = Ring.push_out(ring, { x = 50, y = 0, z = 0 }, function(q) return q.x < 0 end)
	check.eq(p.x < 0, true, "the nearest side with room")
	-- nothing free: nil (the glue leaves him and logs)
	check.eq(Ring.push_out(ring, { x = 50, y = 0, z = 0 }, function() return false end), nil)
	local l = Ring.push_spots(ring, { x = 50, y = 0, z = 0 })
	check.eq(#l, 64, "16 directions, 4 distances"); check.eq(l[1].x, 116); check.eq(l[4].x, 164); check.near(l[61].x, -116, EPS, "the opposite side last")
	check.near(math.deg(math.atan2(l[5].y, l[5].x)), 22.5, EPS); check.near(math.deg(math.atan2(l[9].y, l[9].x)), -22.5, EPS)
end)

check.run("push_out: the tests in their order, each over all spots; toward another place than his own", function()
	local ring = { x = 0, y = 0, z = 0, r = 100 }
	local me = { x = 50, y = 0, z = 0 }
	local function left(q) return q.y > 100 and { x = q.x, y = q.y, z = 9 } end
	local function any() return true end
	local p = Ring.push_out(ring, me, { left, any }); check.eq(p.y > 100, true, "the better one, though farther"); check.eq(p.z, 9, "the test's own place")
	p = Ring.push_out(ring, me, { function() return false end, any }); check.eq(p.x, 116)
	p = Ring.push_out(ring, me, any, { x = 0, y = -700 }); check.near(p.y, -116, EPS); check.near(p.x, 0, EPS)
end)

-- Task 0 item 5 (plan 3): the ring is a cylinder, not a column to the sky: a player on a balcony above it (or in a
-- room below) is neither a fighter nor pushed
check.run("inside has a height band around the ring's floor", function()
	local ring = { x = 0, y = 0, z = 100, r = 500 }
	check.eq(Ring.BAND >= 100, true)
	check.eq(Ring.inside(ring, { x = 10, y = 0, z = 100 }), true, "on the floor")
	check.eq(Ring.inside(ring, { x = 10, y = 0, z = 100 + Ring.BAND }), true, "at the band's top")
	check.eq(Ring.inside(ring, { x = 10, y = 0, z = 100 + Ring.BAND + 1 }), false, "a balcony above")
	check.eq(Ring.inside(ring, { x = 10, y = 0, z = 100 - Ring.BAND - 1 }), false, "a room below")
	check.eq(Ring.inside(ring, { x = 10, y = 0 }), true, "no height given: seen from above (as before)")
end)

-- final fix wave item 1: the fly action 5 (and a float) skips the floor snap, but never sinks under the floor
-- (GUESS-light: KH2's collision EXE runs for every action; flags 0x102 only gate the takeoff and the landing)
check.run("flying or floating never goes under the floor; above it, no snap", function()
	local ring = { x = 0, y = 0, z = 0, r = 100 }
	local function trace(ax, ay, az, bx, by, bz)
		if (az > 0) == (bz > 0) and az ~= 0 and bz ~= 0 then return false end
		local t = az / (az - bz)
		return true, ax + (bx - ax) * t, ay + (by - ay) * t, 0, 0, 0, 1
	end
	for _, w in ipairs({ Ring.world(ring, trace), Ring.world(ring, nil) }) do
		for _, k in ipairs({ "flying", "float" }) do
			local o = { pos = { x = 0, y = 0, z = 0 }, air = false }
			o[k] = (k == "flying") and { k = 1, vy = 0 } or true
			local x, y = w.move(o, 5, 3, 0) -- a downward wish on the floor (KH2 y points down)
			check.eq(y <= 1e-6, true, k .. ": kept on the floor, y " .. tostring(y))
			check.near(x, 5, 1e-6, k .. ": the flat step kept")
			o.pos = { x = 0, y = -40, z = 0 }
			local _, y2 = w.move(o, 0, -6, 0)
			check.near(y2, -46, 1e-6, k .. ": above the floor, rising: no snap")
			_, y2 = w.move(o, 0, 6, 0)
			check.near(y2, -34, 1e-6, k .. ": above the floor, sinking toward it: no snap")
		end
	end
end)

-- plan 5 Task 2 fix 2: a straight trace down from a spot that may be under the map's floor. `solids(x, y)` = the solid spans
-- { lo, hi, prop } at a spot (GMod units, z up); a start inside one reports start-in-solid and a hit at the far end, as GMod
-- may; shell = true: one-sided ground, only seen from above (a displacement)
local function map_of(solids)
	return function(ax, ay, az, bx, by, bz, world)
		local best, solid
		for _, s in ipairs(solids(ax, ay)) do
			if not (world and s.prop) then
				if not s.shell and az > s[1] and az < s[2] then solid = true end
				if bz < az and az >= s[2] and bz < s[2] and (not best or s[2] > best) then best = s[2] end
				if bz > az and not s.shell and az <= s[1] and bz > s[1] and (not best or s[1] < best) then best = s[1] end
			end
		end
		if solid then return true, bx, by, bz, 0, 0, 1, true end
		if not best then return false end
		return true, ax, ay, best, 0, 0, 1, false
	end
end
local cm = Units.khcm_to_u
local function floor_at(solids, y)
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 500 }, map_of(solids))
	local hit, p = w.floor({ x = 0, y = y, z = 0 }, { x = 0, y = y + 10000, z = 0 })
	return hit and p.y or nil
end

check.run("a floor trace that starts under rising ground finds that ground, not the far end 100 m down", function()
	for _, d in ipairs({ 0, 1, 19, 20, 45, 79 }) do
		check.near(floor_at(function() return { { -5000, cm(d) } } end, 0) or 1e9, -d, 1e-3, "buried " .. d .. " cm")
		check.near(floor_at(function() return { { cm(d) - 1, cm(d), shell = true } } end, 0) or 1e9, -d, 1e-3, "one-sided, " .. d .. " cm")
	end
	check.near(floor_at(function() return { { -5000, cm(-30) } } end, 0), 30, 1e-3, "a floor below: the plain trace")
end)

check.run("a floor trace never climbs onto what is above the start", function()
	local ground = { -5000, cm(30) }
	-- a crate or a ceiling over the buried start: still the ground between
	check.near(floor_at(function() return { ground, { cm(30), cm(90), prop = true } } end, 0), -30, 1e-3, "a prop on the ground there")
	check.near(floor_at(function() return { ground, { cm(180), cm(195) } } end, 0), -30, 1e-3, "a ceiling 1.5 m over the ground")
	-- a start inside a prop on level ground
	check.near(floor_at(function() return { { -5000, 0 }, { 0, cm(60), prop = true } } end, -10), 0, 1e-3)
	-- no floor below and a ceiling over it: no floor
	check.eq(floor_at(function() return { { cm(50), cm(70) } } end, 0), nil, "a hole under a slab")
	-- solid more than twice the ring's 40 cm over the start (a wall): no floor
	check.eq(floor_at(function() return { { -5000, cm(150) } } end, 0), nil, "inside a wall")
	check.eq(floor_at(function() return { { -5000, cm(90) } } end, 0), nil, "90 cm: no ring has that")
end)

check.run("hollow ground under a displacement: the ground, not the solid far below it; pits, ledges and slabs stay as they are", function()
	local low = { -5000, cm(-300) }
	for _, d in ipairs({ 0.1, 5, 45, 79 }) do
		check.near(floor_at(function() return { low, { cm(d) - 1, cm(d), shell = true } } end, 0) or 1e9, -d, 1e-3, d .. " cm under it")
	end
	check.near(floor_at(function() return { low } end, 0), 300, 1e-3, "a pit, a step off a ledge")
	check.near(floor_at(function() return { low, { cm(-300), cm(-200), prop = true } } end, 0), 200, 1e-3, "a crate in the pit")
	check.near(floor_at(function() return { low, { cm(-60), cm(40), prop = true } } end, 50), 300, 1e-3, "under a prop: not onto it")
	check.near(floor_at(function() return { low, { cm(30), cm(60) } } end, 0), 300, 1e-3, "a slab over the start: a room below")
	check.near(floor_at(function() return { low, { cm(30), cm(500) } } end, 0), 300, 1e-3, "under a thick one")
	check.near(floor_at(function() return { low, { cm(95), cm(96), shell = true } } end, 0), 300, 1e-3, "95 cm over it: no ring has that")
	check.near(floor_at(function() return { { -5000, cm(-79) }, { cm(10), cm(11), shell = true } } end, 0), 79, 1e-3, "a floor within reach: the plain trace")
end)

check.run("the flat floor without a trace: a line down from the floor itself hits it, one up from it does not", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 500 }, nil)
	local function hit(ay, by) return (w.line({ x = 0, y = ay, z = 0 }, { x = 10, y = by, z = 0 })) end
	check.eq(hit(0, 10000), true); check.eq(hit(-5, 5), true); check.eq(hit(-5, 0), true); check.eq(hit(5, -5), true)
	check.eq(hit(0, -100), false); check.eq(hit(5, 10), false); check.eq(hit(-5, -1), false); check.eq(hit(0, 0), false)
	local ok, p = w.floor({ x = 7, y = 0, z = 9 }, { x = 7, y = 10000, z = 9 })
	check.eq(ok, true); check.eq(p.y, 0); check.eq(p.x, 7); check.eq(p.z, 9)
end)

check.run("a light column moving up a 3 % slope keeps its ground every frame (bghit_check_line, bg_ground_pos)", function()
	local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
	for _, m in ipairs({ "math", "obj", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m) end
	local world = Ring.world({ x = 0, y = 0, z = 0, r = 500 }, map_of(function(x) return { { -5000, 0.03 * x } } end))
	local vm = BdxVM.new(BdxVM.load(string.rep("\0", 64)), {})
	local REC, P, Q, OUT = BdxVM.WORK + 0x100, BdxVM.WORK + 0x140, BdxVM.WORK + 0x150, BdxVM.WORK + 0x160
	local function put(a, x, y, z) for i, v in ipairs({ x, y, z, 1 }) do BdxVM.poke(vm, a + 4 * i - 4, BdxVM.f2b(v)) end end
	local function get(a) return BdxVM.b2f(BdxVM.peek(vm, a)) end
	local ctx = { world = world }
	local y, y2 = 0, 0
	for z = 0, 1200, 58 do -- KH2 cm along his z = GMod x: 1.74 cm higher each frame
		put(P, 0, y, z); put(Q, 0, y + 10000, z)
		check.eq(BdxCall.get(6, 51).fn(vm, { REC, P, Q, 0x10004 }, ctx)[1], 1, "floor at " .. z)
		y = get(REC + 4)
		check.near(y, -0.03 * z, 0.01)
		put(P, 0, y2, z)
		check.eq(BdxCall.get(1, 141).fn(vm, { P, OUT, BdxVM.f2b(10000) }, ctx)[1], 1)
		y2 = get(OUT + 4)
		check.near(y2, -0.03 * z, 0.01)
	end
end)

check.run("the wall for a fighter's step: a start up to 4 u outside is inside (the mover ignores a SetPos under 4 u); farther is not its business", function()
	local ring = { x = 0, y = 0, z = 0, r = 300 }
	check.eq(Ring.hold(ring, { x = 290, y = 0 }, { x = 295, y = 0 }), nil)
	check.near((Ring.hold(ring, { x = 290, y = 0 }, { x = 320, y = 0 })), 300, 0.02)
	check.near((Ring.hold(ring, { x = 303.9, y = 0 }, { x = 310, y = 0 })), 300, 0.02); check.near((Ring.hold(ring, { x = 303.9, y = 0 }, { x = 303.9, y = 0 })), 300, 0.02)
	check.eq(Ring.hold(ring, { x = 304.1, y = 0 }, { x = 310, y = 0 }), nil)
end)

check.run("a room whose fighters stop before its edge: who stands farther out comes in, a little each step; nobody else's business changes", function()
	local ring = { x = 10, y = 0, z = 0, r = 300, stop = 240 }
	local function hold(a, b) return (Ring.hold(ring, { x = 10 + a, y = 0 }, { x = 10 + b, y = 0 })) end
	check.eq(hold(200, 239), nil); check.near(hold(200, 280), 250, 0.02); check.near(hold(239.99, 260), 250, 0.02)
	check.near(hold(290, 290), 10 + 290 - Ring.IN, 0.02, "he stands still: in he comes"); check.near(hold(290, 299), 10 + 290 - Ring.IN, 0.02, "or runs outward")
	check.eq(hold(290, 280), nil, "faster inward by himself"); check.near(hold(303.9, 303.9), 10 + 303.9 - Ring.IN, 0.02); check.eq(hold(304.1, 310), nil)
	local d, n = 299, 0
	while hold(d, d) do d, n = hold(d, d) - 10, n + 1 end
	check.near(d, 240, 0.02); check.eq(n <= 21, true, n .. " steps")
	check.eq(Ring.inside(ring, { x = 300, y = 0, z = 0 }), true, "in the ring all the same: he may join"); check.near(Ring.clamp(ring, nil, { x = 900, y = 0, z = 0 }).x, 310, 0.02, "the boss goes to the edge")
end)

check.run("the boss's own steps in such a room: he stops there too, unless his script has taken him out of the map's collision (flag 0); farther out he only comes in", function()
	local K = Units.KHCM_PER_UNIT
	local ring = { x = 0, y = 0, z = 0, r = 700 / K, stop = 607 / K }
	local w = Ring.world(ring)
	local function step(x, z, dx, dz, flag, o)
		o = o or {}
		o.pos, o.flags = { x = x, y = 0, z = z }, { [0] = flag or 0 }
		local nx, ny, nz = w.move(o, dx, 0, dz)
		check.near(ny, 0, 1e-6)
		return math.sqrt(nx * nx + nz * nz), nx, nz
	end
	check.near(step(600, 0, 5, 0), 605, 1e-6); check.near(step(600, 0, 50, 0), 607, 0.05, "walks into it"); check.near(step(0, 600, 0, 500), 607, 0.05, "is pushed into it")
	local _, _, z = step(606.9, 0, 5, 30)
	check.near(z, 30, 0.3, "along it he keeps moving")
	check.near(step(600, 0, 50, 0, 1), 650, 1e-6, "flag 0: out he goes"); check.near(step(650, 0, 500, 0, 1), 700, 0.05, "to the ring's edge, as ever")
	check.near(step(600, 0, 50, 0, 2 + 8 + 32), 607, 0.05, "the other flags do not matter")
	-- put at 700 by his script, the flag gone: he walks in from there, no jump; not out again
	check.near(step(699, 0, -8, 0), 691, 0.05); check.near(step(660, 0, 20, 0), 660, 0.05); check.near(step(660, 0, 0, 0), 660, 0.05)
	check.near(step(600, 0, 50, 0, 0, { air = true }), 607, 0.05, "in the air as on the ground")
	-- through his flames and on (BossGen.LEAP), flag 0 only; when it goes he is inside again at once
	ring.leap = 1100 / K
	check.near(step(650, 0, 100, 0, 1), 750, 1e-6); check.near(step(1000, 0, 500, 0, 1), 1100, 0.05, "not into nowhere")
	check.near(step(650, 0, 100, 0, 0), 650, 0.05, "without it as ever"); check.near(step(1004, 0, 0, 0, 0), 700, 0.05)
	ring.leap = nil
	ring.stop = nil
	check.near(step(600, 0, 500, 0), 700, 0.05, "a room without: to the edge")
end)

check.run("the camera's wall: the way from inside to the eye ends on it; the height on the way", function()
	local ring = { x = 100, y = 0, z = 0 }
	check.eq(Ring.eye(ring, 200, 150, 0, 60, 290, 0, 80), nil, "inside")
	local x, y, z = Ring.eye(ring, 200, 200, 0, 60, 400, 0, 100)
	check.near(x, 300, 1e-6); check.near(y, 0, 1e-6); check.near(z, 80, 1e-6)
	x, y = Ring.eye(ring, 200, 100, 150, 0, 300, 150, 0)
	check.near((x - 100) ^ 2 + y ^ 2, 200 ^ 2, 1e-3); check.near(y, 150, 1e-6); check.eq(x > 100, true)
	-- (a boss beaten at the rim) the look point itself outside: the eye comes straight in, never past the wall
	x, y, z = Ring.eye(ring, 200, 320, 0, 0, 400, 0, 7); check.near(x, 300, 1e-9); check.near(y, 0, 1e-9); check.eq(z, 7)
	x, y = Ring.eye(ring, 200, 310, 0, 0, 310, 300, 0); check.near((x - 100) ^ 2 + y ^ 2, 200 ^ 2, 1e-6); check.near(y / (x - 100), 300 / 210, 1e-9)
	check.eq(Ring.eye(ring, 200, 320, 0, 0, 150, 0, 0), nil, "the eye inside: as it is")
end)

check.run("the nearest good place when the one asked for is not: gm_flatgrass, a platform of 2048 u with a drop of 512 round it (read from the map)", function()
	local EDGE = 1024
	local function try(c)
		return Ring.find(c, function(x, y) if math.abs(x) <= EDGE and math.abs(y) <= EDGE then return -12288, false end return nil, false end)
	end
	for _, at in ipairs({ { 11, -576 }, { -512, 576 }, { 700, 700 } }) do
		local c = { x = at[1], y = at[2], z = -12287 }
		if math.abs(at[2]) > 524 then check.eq((try(c)), nil, "as asked: refused") end
		local ring, why, moved = Ring.search(c, try, 500, function(p) return (p.x - at[1]) ^ 2 + (p.y - at[2]) ^ 2 < 452 ^ 2 end, 0)
		check.eq(ring ~= nil, true, tostring(why)); check.eq(math.abs(ring.x) <= 524 and math.abs(ring.y) <= 524, true)
		check.near(math.sqrt((ring.x - at[1]) ^ 2 + (ring.y - at[2]) ^ 2), moved, 1e-6); check.eq(Ring.inside(ring, { x = at[1], y = at[2], z = -12287 }), true)
		if at[1] == 11 then check.near(moved, 62.5, 1e-6, "the first circle") end
	end
end)

check.run("the search: the place itself when it is good, nothing else asked; the first in the spawner's direction; only where it may lie; its own reason when there is none", function()
	local asked = {}
	local function count(ok) return function(c) asked[#asked + 1] = c; if ok(c) then return { x = c.x, y = c.y, z = 0, r = 100 } end return nil, "uneven" end end
	local yes = function() return true end
	local ring, _, moved = Ring.search({ x = 1, y = 2, z = 0 }, count(yes), 100, function() error("not asked") end)
	check.eq(ring.x, 1); check.eq(moved, 0); check.eq(#asked, 1)
	asked = {}
	ring = Ring.search({ x = 0, y = 0, z = 0 }, count(function(c) return c.x ~= 0 or c.y ~= 0 end), 100, yes, math.pi / 2)
	check.near(ring.x, 0, 1e-6); check.near(ring.y, 12.5, 1e-6); check.eq(#asked, 2)
	asked = {}
	ring = Ring.search({ x = 0, y = 0, z = 0 }, count(function(c) return c.x ~= 0 or c.y ~= 0 end), 100, function(c) return c.x < -40 end)
	check.eq(ring.x < -40, true); for i = 2, #asked do check.eq(asked[i].x < -40, true) end
	asked = {}
	local none, why = Ring.search({ x = 0, y = 0, z = 0 }, count(function() return false end), 100, yes)
	check.eq(none, nil); check.eq(why, "uneven"); check.eq(#asked, 1 + 14 * 16)
	check.eq(Ring.refuse_line("uneven"), "Not enough flat ground here. Try a more open place.")
end)

-- Data Axel's high dive (Task 15, the comparison): his script puts him 350 cm up behind the wall, unseen, waits there, and only then starts the motion. KH2: flag 0 = no map
-- collision (EXE)
check.run("the boss's step with his flag 0 set: the floor does not pull him down, nor does he sink under it; without the flag as ever", function()
	local w = Ring.world({ x = 100, y = 200, z = 10, r = 500 })
	local o = { pos = { x = 0, y = -350, z = 200 }, flags = { [0] = 1 } }
	local x, y, z = w.move(o, 0, 0, 0); check.near(y, -350, 1e-6, "he waits up there"); check.near(z, 200, 1e-6)
	_, y = w.move(o, 5, -20, 0); check.near(y, -370, 1e-6)
	o.pos.y = -10; _, y = w.move(o, 0, 30, 0); check.near(y, 0, 1e-6, "not under the floor")
	o.pos.y = 0; _, y = w.move(o, 10, 0, 0); check.near(y, 0, 1e-6)
	o.flags[0] = 2; o.pos.y = -350; _, y = w.move(o, 0, 0, 0); check.near(y, 0, 1e-6, "another flag: down to the floor")
	o.flags = nil; _, y = w.move(o, 0, 0, 0); check.near(y, 0, 1e-6)
end)

check.run("flag 0 on a map's ground that rises and falls: up to 40 cm over the ring's middle and under it he is never below it, and the wait keeps its height", function()
	local ring = { x = 0, y = 0, z = 0, r = 276 }
	local function hill(x) return x / 276 * 40 / Units.KHCM_PER_UNIT end
	local function trace(ax, ay, az, bx, by, bz) -- a slope along x, solid under it
		local da, db = az - hill(ax), bz - hill(bx)
		if da < 0 then return true, ax, ay, az, 0, 0, 1, true end
		if db >= 0 then return false end
		local t = da / (da - db)
		return true, ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t, 0, 0, 1
	end
	local w = Ring.world(ring, trace)
	local o = { pos = { x = 0, y = 0, z = 0 }, flags = { [0] = 1 } }
	for _ = 1, 80 do local x, y, z = w.move(o, 0, 0, 8); o.pos = { x = x, y = y, z = z }; local gx, _, gz = Ring.to_gmod(ring, x, y, z); check.eq(gz >= hill(gx) - 0.01, true, "not below: " .. gz .. " at " .. gx) end
	o.pos.y = -350; for _ = 1, 30 do local x, y, z = w.move(o, 0, 0, 0); o.pos = { x = x, y = y, z = z } end check.near(o.pos.y, -350, 1e-6)
end)

-- Sephiroth after a Heartless Angel on a fighter 13 m up (a long combo in the air with Valor Form): 1893 cm over the floor. It was no floor for him (GROUND_DOWN):
-- he stood on the air and fought there until his next warp
check.run("ground_from_high_up", function()
	local ring = { x = 5100, y = -2000, z = -12800, r = 600 }
	local function trace(ax, ay, az, bx, by, bz)
		if az < ring.z then return true, ax, ay, az, 0, 0, 1, true end
		if bz >= ring.z then return false end
		return true, ax, ay, ring.z, 0, 0, 1
	end
	local w = Ring.world(ring, trace)
	for _, up in ipairs({ 0, 400, 1190, 1210, 1893, 5000 }) do
		check.near(w.ground(100, -up, 50, true) or 999, 0, 1e-6, "in the air at " .. up)
		check.near(w.ground(100, -up, 50) or 999, 0, 1e-6, "his feet at " .. up)
	end
	-- a pit: as far under the ring's floor as ever, no further
	local pit = Ring.world(ring, function(ax, ay, az, bx, by, bz)
		local z = Ring.to_gmod(ring, 0, 0, 0) and select(3, Ring.to_gmod(ring, 0, 1300, 0))
		if bz >= z then return false end
		return true, ax, ay, z, 0, 0, 1
	end)
	check.eq(pit.ground(0, 0, 0, true), nil); check.eq(pit.ground(0, -1893, 0, true), nil)
end)
