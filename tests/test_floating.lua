-- core/floating.lua (D-BOSS-89 to 91): where a dead Sora floats, his way there, the view round him. Made-up rooms of boxes, no KH2 data.
local check = require("lib.check")
local F = require("kh2sora.core.floating")

-- a room of solid boxes { x0, y0, z0, x1, y1, z1 }: line(a, b) as a Source trace (fraction to the first box, does it begin in one)
local function room(boxes)
	return function(a, b)
		local best, solid = 1, false
		for _, r in ipairs(boxes) do
			local t0, t1, inside = 0, 1, true
			local p, q = { a.x, a.y, a.z }, { b.x - a.x, b.y - a.y, b.z - a.z }
			for i = 1, 3 do
				local lo, hi = r[i], r[i + 3]
				if p[i] < lo or p[i] > hi then inside = false end
				if math.abs(q[i]) < 1e-9 then
					if p[i] < lo or p[i] > hi then t0, t1 = 1, 0 end
				else
					local u, v = (lo - p[i]) / q[i], (hi - p[i]) / q[i]
					if u > v then u, v = v, u end
					t0, t1 = math.max(t0, u), math.min(t1, v)
				end
			end
			if inside then return 0, true end
			if t0 <= t1 then best = math.min(best, t0) end
		end
		return best, solid
	end
end
local BIG = 5000
local function floor(z) return { -BIG, -BIG, z - 100, BIG, BIG, z } end
local function at(boxes, x, y, z, yaw) return F.place({ pos = { x = x, y = y, z = z }, yaw = yaw or 0, line = room(boxes) }) end

check.run("on the floor: 45 cm over it, as he stood", function()
	local p, yaw = at({ floor(0) }, 10, 20, 0, 30)
	check.eq(p.x, 10); check.eq(p.y, 20); check.near(p.z, 45 / 2.54, 1e-6); check.eq(yaw, 30)
end)

check.run("a step under his head or his feet: over the highest floor", function()
	-- yaw 0: his left is +y, so his head lies at -y and his feet at +y
	local p = at({ floor(0), { -BIG, 20, 0, BIG, BIG, 12 } }, 0, 0, 0)
	check.near(p.z, 12 + 45 / 2.54, 1e-6, "feet over a step")
	p = at({ floor(0), { -BIG, -BIG, 0, BIG, -20, 10 } }, 0, 0, 0)
	check.near(p.z, 10 + 45 / 2.54, 1e-6, "head over a step")
end)

check.run("killed in the air or over nothing: where he was", function()
	check.eq(at({ floor(0) }, 0, 0, 400).z, 400); check.eq(at({}, 0, 0, -9000).z, -9000)
	check.near(at({ floor(0) }, 0, 0, 10).z, 45 / 2.54, 1e-6, "just over the floor: as on it")
end)

check.run("a low ceiling: under it, never through the floor", function()
	local p = at({ floor(0), { -BIG, -BIG, 44, BIG, BIG, 200 } }, 0, 0, 0)
	check.near(p.z + F.TOP, 44, 1e-6)
	p = at({ floor(0), { -BIG, -BIG, 37, BIG, BIG, 200 } }, 0, 0, 0)
	check.eq(p.z >= -F.BOTTOM, true); check.eq(p.z + F.TOP <= 37 + 1e-6, true)
end)

check.run("a wall at his feet: he is turned to where he has room; none anywhere: the most there is", function()
	local wall = { -BIG, 30, 0, BIG, BIG, 300 } -- his feet would reach 38 to +y
	local p, yaw = at({ floor(0), wall }, 0, 0, 0)
	check.eq(yaw, 180, "the head fits there"); check.near(p.z, 45 / 2.54, 1e-6)
	local _, y2 = at({ floor(0), wall, { -BIG, -BIG, 0, BIG, -20, 300 } }, 0, 0, 0)
	check.eq(y2 == 90 or y2 == 270, true, "along the corridor: " .. y2)
	local q = at({ floor(0), wall, { -BIG, -BIG, 0, BIG, -20, 300 }, { 20, -BIG, 0, BIG, BIG, 300 }, { -BIG, -BIG, 0, -20, BIG, 300 } }, 0, 0, 0)
	check.near(q.z, 45 / 2.54, 1e-6, "a shaft: still a place")
end)

check.run("dead in a car: over it", function()
	local p = at({ floor(0), { -60, -60, 5, 60, 60, 70 } }, 0, 0, 10)
	check.near(p.z, 70 + 45 / 2.54, 1e-6)
end)

check.run("the way there, the loop, whose setting", function()
	check.eq(F.ease(-1), 0); check.eq(F.ease(0), 0); check.eq(F.ease(0.25), 0.5); check.eq(F.ease(0.5), 1); check.eq(F.ease(9), 1)
	check.eq(F.frame(0), 0); check.near(F.frame(1), 60, 1e-9); check.near(F.frame(5.5), 30, 1e-6); check.eq(F.frame(-3), 0)
	check.eq(F.wanted("0"), false); check.eq(F.wanted("1"), true); check.eq(F.wanted(""), true, "a bot"); check.eq(F.wanted(nil), true)
end)

local function dist(p, c) return math.sqrt((p.x - c.x) ^ 2 + (p.y - c.y) ^ 2 + (p.z - c.z) ^ 2) end
check.run("his view: KH2's distance, from behind; turned by hand; never through a wall", function()
	local c, st = { x = 0, y = 0, z = 100 }, {}
	local free = room({})
	local p, pitch, yaw = F.view(st, { dt = 0, centre = c, yaw = 90, line = free })
	check.near(dist(p, c), F.DIST, 1e-6); check.eq(yaw, 90); check.eq(pitch, F.PITCH)
	check.near(p.x, 0, 1e-6); check.eq(p.y < -150, true, "behind his facing"); check.eq(p.z > 100, true, "a little above")
	p, pitch, yaw = F.view(st, { dt = 0.01, centre = c, yaw = 90, turn = -90, tilt = 500, line = free })
	check.eq(yaw, 0); check.eq(pitch, F.HIGH); check.eq(p.x < 0, true)
	_, pitch = F.view(st, { dt = 0.01, centre = c, yaw = 90, tilt = -500, line = free }); check.eq(pitch, F.LOW)
	st = {}
	p = F.view(st, { dt = 0, centre = c, yaw = 0, line = room({ { -BIG, -BIG, -BIG, -50, BIG, BIG } }) })
	check.near(p.x, -50, 1e-6, "in front of the wall")
end)

check.run("his view glides from the last picture, turns the short way, and is there after GLIDE", function()
	local c, st, free = { x = 0, y = 0, z = 0 }, {}, room({})
	local from = { pos = { x = -100, y = 30, z = 60 }, pitch = 20, yaw = 350 }
	local p, pitch, yaw = F.view(st, { dt = 0, centre = c, yaw = 0, line = free, from = from })
	check.near(dist(p, from.pos), 0, 1e-6); check.eq(pitch, 20); check.eq(yaw, 350)
	local last, big = p, 0
	for _ = 1, 100 do
		p, pitch, yaw = F.view(st, { dt = 0.01, centre = c, yaw = 0, turn = 0.2, line = free })
		big = math.max(big, dist(p, last)); last = p
		check.eq(yaw >= 349 or yaw <= 15, true, "never round the back: " .. yaw)
	end
	check.eq(big < 8, true, "no jump: " .. big); check.near(dist(p, c), F.DIST, 1e-6); check.near(yaw, 10, 1e-6)
	p = F.view({}, { dt = 0, centre = c, yaw = 0, line = free, from = { pos = { x = 5000, y = 0, z = 0 }, pitch = 0, yaw = 0 } })
	check.near(dist(p, c), F.DIST, 1e-6, "from far away: a cut")
end)

local function grid(boxes, z, wet) return F.ground({ x = 0, y = 0, z = z, yaw = 0, line = room(boxes), wet = wet or function() return false end }) end
-- yaw 0: head at -y, feet at +y; a straight body
local CAPS = { { 0, -25, 0, 30, 12 } }
check.run("his shadow's floor: under all of him, a slope and a step too, not behind a wall, none far down or in water", function()
	local g = grid({ floor(0) }, 18)
	check.eq(g.nx * g.ny, #g); for i = 1, #g do check.near(g[i].z, 0, 1e-6); check.near(g[i].h, 18, 1e-6) end
	g = grid({ floor(0), { -BIG, 0, 0, BIG, BIG, 10 } }, 28)
	for i = 1, #g do check.near(g[i].z, g[i].y >= 0 and 10 or 0, 1e-6) end
	g = grid({ floor(0), { 15, -BIG, 0, BIG, BIG, 300 } }, 18)
	local open, shut = 0, 0
	for i = 1, g.nx * g.ny do if g[i] then open = open + 1; check.eq(g[i].x < 15, true) else shut = shut + 1 end end
	check.eq(open > 0 and shut > 0, true)
	check.eq(grid({ floor(0) }, 400), nil); check.eq(grid({}, 0), nil); check.eq(grid({ floor(0) }, 18, function() return true end), nil)
	check.eq(grid({ floor(0) }, 18, function(p) return p.z < 5 end), nil, "he over the water: no floor to draw on")
end)

check.run("his shadow: darkest under his body, gone at the net's rim, softer and lighter from higher up", function()
	local function at_of(g, a, x, y) local best, d = nil, math.huge; for i = 1, #g do local e = (g[i].x - x) ^ 2 + (g[i].y - y) ^ 2; if e < d then best, d = i, e end end return a[best] end
	local g = grid({ floor(0) }, 18)
	local a, n = F.shade(g, CAPS)
	check.eq(at_of(g, a, 0, 0) > 0.8, true); check.eq(at_of(g, a, 0, 30) > 0.6, true, "the feet"); check.eq(n > 10 and n < #g, true)
	for ix = 1, g.nx do check.eq(a[ix], 0); check.eq(a[ix + (g.ny - 1) * g.nx], 0) end
	for iy = 1, g.ny do check.eq(a[1 + (iy - 1) * g.nx], 0); check.eq(a[iy * g.nx], 0) end
	local near = at_of(g, a, 0, 0)
	local h = grid({ floor(0) }, 90); local b = F.shade(h, CAPS)
	check.eq(at_of(h, b, 0, 0) < near * 0.5, true)
	local _, none = F.shade(g, {}); check.eq(none, 0)
end)

check.run("D-BOSS-657: beaten by a boss in the air while others fight on: down to the arena's floor; nothing under him: he stays", function()
	local function low(boxes, z, reach) return (F.place({ pos = { x = 0, y = 0, z = z }, yaw = 0, line = room(boxes), reach = reach })) end
	check.near(low({ floor(0) }, 300, 364).z, F.HEIGHT, 1e-6); check.eq(low({ floor(0) }, 300).z, 300, "alone, as KH2: he hangs there")
	check.near(low({ floor(-40) }, 300, 364).z, F.HEIGHT - 40, 1e-6, "uneven ground"); check.eq(low({ floor(-900) }, 300, 364).z, 300)
	check.near(low({ floor(0) }, 0, 64).z, F.HEIGHT, 1e-6, "beaten on the floor: as ever")
	check.eq(F.fall(0, F.HEIGHT), 0); check.near(F.fall(300 + F.HEIGHT, F.HEIGHT), F.FALL_MOST, 1e-6); check.near(F.fall(150, 0), 1, 1e-6); check.eq(F.fall(20, 0), F.RISE)
	check.eq(F.ease(0, 2), 0); check.near(F.ease(1, 2), 0.5, 1e-9); check.eq(F.ease(2, 2), 1)
end)
