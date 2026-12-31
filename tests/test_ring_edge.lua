-- A boss's room that is not round (core/ring.lua, "a room's edge"; Sephiroth plan Task 6): 72 distances from the middle, from straight ahead turning to the left.
-- Made-up rooms, no KH2 numbers.
local check = require("lib.check")
local Ring = require("kh2sora.core.ring")
local Units = require("kh2sora.core.units")
local U = Units.khcm_to_u

local function shape(f) local t = {} for k = 0, 71 do t[k + 1] = f(k * math.pi / 36) end return t end
local function square(r) return shape(function(a) return r / math.max(math.abs(math.sin(a)), math.abs(math.cos(a))) end) end
-- a rock that juts in, a bay, slanted sides: as crooked as a real one
local crooked = shape(function(a) return 1300 + 120 * math.sin(3 * a) + 90 * math.sin(7 * a + 1) + (a > 1 and a < 1.3 and -150 or 0) end)
local function ring(edge, o)
	o = o or {}
	local r = { x = o.x or 0, y = o.y or 0, z = 0, r = U(1525) }
	return Ring.dress(r, Ring.shape(edge), o.yaw or 0, o.inset and U(o.inset) or nil)
end
local function dist(r, x, y) -- to the edge, inside +
	local s = Ring.depth(r, x, y)
	return Units.u_to_khcm(s)
end

check.run("reach_at: a circle as today; an edge by its direction, the ring's own way round, straight between two of the 72", function()
	check.eq(Ring.reach_at({ x = 5, y = 5, z = 0, r = 100 }, 500, 7), 100)
	local r = ring(square(1000), { x = 100, y = -40, yaw = 90 }) -- ahead = GMod +y, left = -x
	check.near(Ring.reach_at(r, 100, 500), U(1000), 1e-6); check.near(Ring.reach_at(r, 600, -40), U(1000), 1e-6)
	check.near(Ring.reach_at(r, 100 + 300, -40 + 300), U(1000) * math.sqrt(2), 1e-6, "its corner")
	local a = math.rad(2.5)
	check.near(Ring.reach_at(r, 100 + 300 * math.sin(a), -40 + 300 * math.cos(a)), U(1000) / math.cos(a), 1e-6, "a wall is straight")
	local t = shape(function() return 1000 end)
	t[19] = 500 -- 90 degrees to the left
	r = ring(t)
	check.near(Ring.reach_at(r, 0, 300), U(500), 1e-6, "left is GMod +y"); check.near(Ring.reach_at(r, 0, -300), U(1000), 1e-6)
	check.near(Ring.reach_at(r, 0, 0) > 0 and 1 or 0, 1, 0, "the middle itself")
end)

check.run("inside, the push out, the way out of it: by the edge", function()
	local r = ring(square(1000))
	local far = U(1000)
	check.eq(Ring.inside(r, { x = far - 1, y = 0, z = 0 }), true); check.eq(Ring.inside(r, { x = far + 1, y = 0, z = 0 }), false, "in the circle, over the cliff")
	check.eq(Ring.inside(r, { x = far * 0.99, y = far * 0.99, z = 0 }), true, "the corner"); check.eq(Ring.inside(r, { x = 0, y = 0, z = 201 }), false)
	local p = Ring.push_out(r, { x = 100, y = 0, z = 3 })
	check.near(p.x, far + Ring.PUSH, 1e-6); check.eq(p.z, 3); check.eq(Ring.inside(r, p), false)
	local q = Ring.push_out(r, { x = far + 20, y = 0, z = 0 }); check.near(q.x, far + 20, 1e-9, "he is out already")
	for _, s in ipairs(Ring.push_spots(r, { x = 10, y = 20, z = 0 })) do check.eq(Ring.inside(r, s), false) end
end)

check.run("hold: a body's width before the wall, along it he slides as far as he walks", function()
	local r = ring(square(1000), { inset = 90 })
	check.eq(Ring.hold(r, { x = 0, y = 0 }, { x = 5, y = 5 }), nil, "in the middle nothing")
	local stop = U(910)
	local x, y = Ring.hold(r, { x = stop - 1, y = 100 }, { x = stop + 2, y = 104 })
	check.near(x, stop, 0.02); check.near(y, 104, 0.02, "sideways he goes his whole way: not toward the middle")
	x, y = Ring.hold(r, { x = stop - 1, y = stop - 1 }, { x = stop + 3, y = stop + 3 }) -- into the corner
	check.near(x, stop, 0.05); check.near(y, stop, 0.05)
	x = Ring.hold(r, { x = U(960), y = 0 }, { x = U(960), y = 0 }) -- he stands nearer than that (he joined there): in by IN a call
	check.near(x, U(960) - Ring.IN, 0.02)
	x = Ring.hold(r, { x = U(1100), y = 0 }, { x = U(1100), y = 0 }) -- over the cliff but in the circle: in, not at once
	check.near(x, U(1100) - Ring.IN, 0.02)
	check.eq(Ring.hold(r, { x = U(1525) + 5, y = 0 }, { x = 0, y = 0 }), nil, "outside the circle: not this one's to judge")
end)

check.run("a walk along a crooked edge never jumps farther than its steps and never leaves the room", function()
	local STEP = U(16) -- KH2's 8 cm a GFR, 1/30 s
	for seed = 1, 6 do
		math.randomseed(seed)
		local r = ring(crooked, { x = 300, y = -200, yaw = 37 * seed, inset = 90 })
		local x, y, a, most, held = r.x, r.y, seed, 0, 0
		for i = 1, 6000 do
			if i % 40 == 0 then a = math.random() * 2 * math.pi end
			local tx, ty = x + math.cos(a) * STEP, y + math.sin(a) * STEP
			local hx, hy = Ring.hold(r, { x = x, y = y }, { x = tx, y = ty })
			if hx then held = held + 1 else hx, hy = tx, ty end
			most = math.max(most, math.sqrt((hx - x) ^ 2 + (hy - y) ^ 2))
			x, y = hx, hy
			local d = dist(r, x, y)
			if d < 89.5 then error(("seed %d step %d: %.2f cm from the wall"):format(seed, i, d)) end
		end
		check.eq(held > 200, true, "he was at the wall"); check.eq(most <= STEP * 1.02 + 0.02, true, "the longest step " .. most .. " of " .. STEP)
	end
end)

check.run("clamp: from anywhere onto the edge", function()
	local r = ring(crooked, { yaw = 20 })
	for i = 1, 200 do
		local a, d = i * 0.7, U(1000 + 20 * i)
		local to = { x = math.cos(a) * d, y = math.sin(a) * d, z = 4 }
		local p = Ring.clamp(r, to, to)
		check.eq(p.z, 4); check.eq(Ring.inside(r, p), true, i)
		if Ring.inside(r, to) and dist(r, to.x, to.y) > 0.1 then check.eq(p.x, to.x) end
	end
end)

check.run("the boss: 150 cm before a wall on his own steps; where his script puts him beyond it he stays (KH2: a wall is a face), as far as LEAP", function()
	local r = ring(square(1000))
	r.self = U(150)
	r.leap = U(1900)
	local w = Ring.world(r)
	local o = { pos = { x = 0, y = 0, z = 840 }, flags = {} }
	local x, y, z = w.move(o, 30, 0, 40)
	check.near(z, 850, 0.1); check.near(x, 30, 0.1, "along the wall")
	o.pos = { x = -550, y = -600, z = 1700 }; o.float = true -- the place of his meteors
	x, y, z = w.move(o, 0, 0, 0)
	check.near(x, -550, 1e-6); check.near(y, -600, 1e-6); check.near(z, 1700, 1e-6)
	o.pos = { x = 0, y = 0, z = 1800 }
	x, y, z = w.move(o, 0, 0, 500); check.near(z, 1900, 0.1)
	o.pos, o.float = { x = 0, y = 0, z = 940 }, nil -- he was put nearer to the wall than he walks: he comes in as he walks, not out
	x, y, z = w.move(o, 0, 0, 20); check.near(z, 940, 0.1); x, y, z = w.move(o, 0, 0, -30); check.near(z, 910, 0.1)
	o.pos = { x = 0, y = 0, z = 1060 }
	x, y, z = w.move(o, 0, 0, 5); check.near(z, 1000, 0.1, "he touches the wall from behind: in")
	x, y, z = w.space({ pos = { x = 0, y = 0, z = 900 } }, 250); check.near(z, 750, 0.1)
end)

check.run("the room's walls stop his lines too, from inside, up to their height: he never warps over the cliff", function()
	local r = ring(square(1000))
	local w = Ring.world(r)
	local hit, p, n = w.line({ x = 0, y = -100, z = 0 }, { x = 0, y = -100, z = 1500 })
	check.eq(hit, true); check.near(p.z, 1000, 1e-3); check.near(p.y, -100, 1e-6); check.near(n.z, -1, 1e-6); check.near(n.x, 0, 1e-6)
	check.eq((w.line({ x = 0, y = -100, z = 0 }, { x = 0, y = -100, z = 990 })), false)
	check.eq((w.line({ x = 0, y = -100, z = 1500 }, { x = 0, y = -100, z = 0 })), false, "from behind it is open")
	check.eq((w.line({ x = 0, y = -Ring.WALL - 10, z = 0 }, { x = 0, y = -Ring.WALL - 10, z = 1500 })), false, "over it")
	hit, p = w.line({ x = 0, y = -900, z = 990 }, { x = 0, y = 100, z = 995 }) -- (a meteor just before the edge: the floor)
	check.eq(hit, true); check.near(p.y, 0, 1e-6)
	check.eq((w.hit({ x = 0, y = -100, z = 0 }, { x = 0, y = -100, z = 1500 })), false, "his orbs and meteors fly over it")
	-- a map's own wall that is nearer counts first
	w = Ring.world(r, function(ax, ay, az, bx, by, bz) if bx > 100 then return true, 100, ay, az, -1, 0, 0, false end return false end)
	hit, p = w.line({ x = 0, y = -100, z = 0 }, { x = 0, y = -100, z = 1500 }); check.near(p.z, Units.u_to_khcm(100), 1e-3)
end)

check.run("D-BOSS-549: the unseen box of Xigbar's room has a lid (DATA map/eh10.map type 6: 1000 cm up in every shape): a line from inside meets it, from above and beside it none; without the walls' line a circle with the same lid", function()
	local r = ring(square(780))
	local w = Ring.world(r)
	check.eq(w.lid({ x = 0, y = -1, z = 0 }, { x = 69, y = -1389, z = 1041 }), nil, "a room without one")
	r.wall, r.lid = 1000, 1000
	local p, n = w.lid({ x = 0, y = -1, z = 0 }, { x = 69, y = -1389, z = 1041 }) -- (the shot of the tester's film: 547 u up, 411 u out)
	check.near(p.y, -1000, 1e-6); check.near(p.z, 749.25, 0.1); check.near(p.x, 49.66, 0.1, "as on KH2's own mesh"); check.near(n.y, 1, 1e-9, "it looks down")
	check.eq(w.lid({ x = 0, y = -1, z = 0 }, { x = 0, y = -900, z = 700 }), nil, "under it"); check.eq(w.lid({ x = 0, y = -1200, z = 0 }, { x = 0, y = -100, z = 0 }), nil, "from above: open")
	check.eq(w.lid({ x = 0, y = -1, z = 0 }, { x = 0, y = -1200, z = 3000 }), nil, "through the wall first: w.line's")
	local q, m = Ring.box(780, 1000, { x = 0, y = -1, z = 0 }, { x = 69, y = -1389, z = 1041 })
	check.near(q.y, -1000, 1e-6); check.near(m.y, 1, 1e-9)
	q, m = Ring.box(780, 1000, { x = 0, y = -100, z = 0 }, { x = 0, y = -300, z = 1300 })
	check.near(q.z, 780, 1e-6); check.near(q.y, -220, 1e-6); check.near(m.z, -1, 1e-9); check.eq(Ring.box(780, 1000, { x = 0, y = -100, z = 900 }, { x = 0, y = -300, z = 1300 }), nil)
end)

check.run("the camera's own walls: the way to the eye ends 5 cm before them, eased in from where the eye was", function()
	local r = ring(square(1000), { x = 10, y = 20 })
	local cam = Ring.shape(square(1500))
	local x, y, z = Ring.eye_in(r, cam, 1, 10, 20, 0, 10 + U(3000), 20, 100)
	check.near(x, 10 + U(1495), 1e-3); check.near(y, 20, 1e-6); check.near(z, 50, 1e-6, "its height is that of the wall it met")
	check.eq(Ring.eye_in(r, cam, 1, 10, 20, 0, 10 + U(1400), 20, 100), nil)
	x = Ring.eye_in(r, cam, 1.5, 10, 20, 0, 10 + U(3000), 20, 100); check.near(x, 10 + U(1500 * 1.5 - 5), 1e-3)
	x, y, z = Ring.eye_in(r, cam, 1, 10 + U(1600), 20, 0, 10 + U(1800), 20, 7) -- what it looks at is outside: straight in
	check.near(x, 10 + U(1495), 1e-3); check.eq(z, 7)
	check.eq(Ring.eye_in(r, cam, 1, 10 + U(1600), 20, 0, 10, 20, 7), nil)
	check.near(Ring.eye_scale(r, cam, 10 + U(3000), 20), 2, 1e-6); check.eq(Ring.eye_scale(r, cam, 10, 20), 1)
end)

check.run("the edge travels with the boss as one short text; a damaged one, or none: a circle", function()
	local s = Ring.edge_text(90, crooked, square(2000))
	check.eq(#s <= 500, true, "a NetworkVar holds 511"); check.eq(s:find("[%c\128-\255]"), nil)
	local ent = { GetRingEdge = function() return s end, GetRingYaw = function() return 90 end }
	local at = Ring.room(ent)
	check.near(at.inset, U(90), 1e-9); check.eq(Ring.room(ent), at, "read once")
	local r = Ring.wear({ x = 0, y = 0, z = 0, r = 600, ent = ent })
	for k = 0, 71 do
		local a = math.rad(90 + 5 * k)
		check.near(Units.u_to_khcm(Ring.reach_at(r, math.cos(a), math.sin(a))), crooked[k + 1], 0.51)
	end
	check.near(Units.u_to_khcm(at.cam.least), 2000, 1); check.eq(r.inset, at.inset)
	check.eq(Ring.room({ GetRingEdge = function() return Ring.edge_text(90, crooked) end }).cam, nil)
	for _, bad in ipairs({ "", "x", s:sub(1, 40), s .. "a", (" "):rep(#s), Ring.edge_text(90, square(50)) }) do
		local e = { GetRingEdge = function() return bad end }
		check.eq(Ring.room(e), nil, #bad); check.eq(Ring.wear({ x = 0, y = 0, z = 0, r = 600, ent = e }).edge, nil)
	end
	check.eq(Ring.room({}), nil, "an entity from before")
	check.eq(Ring.edge_text(90, { 1, 2, 3 }), nil); check.eq(Ring.edge_text(90, shape(function() return 0 / 0 end)), nil); check.eq(Ring.edge_text(90, shape(function() return 5000 end)), nil)
end)

check.run("a place of KH2's room in the fight's own space: the way the fight lies", function()
	local at = { -550, -600, 1700 }
	local x, y, z = Ring.turned(math.pi, at[1], at[2], at[3]) -- he stands ahead of the middle at dir + half a round (sv_boss.lua)
	check.near(x, -550, 1e-6); check.near(y, -600, 1e-6); check.near(z, 1700, 1e-6)
	for _, dir in ipairs({ 0, 0.7, -2 }) do
		x, y, z = Ring.turned(dir, 0, 0, 983); check.near(x, -983 * math.sin(dir), 1e-6); check.near(z, -983 * math.cos(dir), 1e-6)
		-- and the edge lies the same way: the ring's yaw is the direction from Sora to him
		local gx, gy = Ring.to_gmod({ x = 0, y = 0, z = 0 }, x, y, z)
		local t = shape(function(a) return a == 0 and 1400 or 1000 end)
		check.near(Units.u_to_khcm(Ring.reach_at(ring(t, { yaw = math.deg(math.atan2(gy, gx)) }), gx, gy)), 1400, 1e-3)
		-- KH2's right is on the right: 90 degrees back from ahead
		x, y, z = Ring.turned(dir, 1000, 0, 0); local rx, ry = Ring.to_gmod({ x = 0, y = 0, z = 0 }, x, y, z)
		check.near(gx * ry - gy * rx < 0 and 1 or 0, 1, 0)
	end
end)

check.run("his orbs and meteors fly on over the room's invisible edge (KH2's walls there do not stop attacks); the ground, a map's own wall and KH2's rock do stop them, the rock not with the arena off", function()
	local BossRun = require("kh2sora.core.bossrun")
	local room = ring(square(1000), { yaw = 90 }) -- ahead = boss space -x
	room.rock = Ring.rock({ { 500, 0, 1500, -500, 0, 1500, -500, 1000, 1500, 500, 1000, 1500 } }) -- 15 m ahead; the other sides are open
	local function meets(from, to, trace)
		local r = { atkp_row = 7, flags = 4, shape = { from = from, pos = to } }
		local run = { atkp = { [7] = { flags = 1 } }, world = Ring.world(room, trace) }
		run.def_tables = { atkp = run.atkp }
		return BossRun.attack_map(run, r), r
	end
	check.eq((Ring.world(ring(square(1000))).line({ x = 0, y = -200, z = 900 }, { x = 0, y = -180, z = 1100 })), true, "a body is stopped there")
	check.eq((meets({ 0, -200, 900 }, { 0, -180, 1100 })), false, "out over the edge"); check.eq((meets({ 0, -200, 1100 }, { 0, -180, 900 })), false, "in from beyond it")
	local hit, r = meets({ 0, -30, 900 }, { 0, 30, 1100 })
	check.eq(hit, true); check.near(r.bg[2], 0, 1e-6, "the ground"); check.near(r.bg[3], 1000, 1e-6)
	hit = meets({ 0, -200, 900 }, { 0, -180, 1100 }, function(ax, ay, az) return true, ax + 1, ay, az, -1, 0, 0, false end)
	check.eq(hit, true, "a wall of the map")
	check.eq((meets({ -900, -300, 0 }, { -1400, -300, 0 })), false, "over the edge, before the rock")
	hit, r = meets({ -1400, -300, 0 }, { -1600, -300, 0 }); check.eq(hit, true, "the rock"); check.near(r.bg[1], -1500, 1e-3); check.near(r.bg[2], -300, 1e-3)
	room.rocky = function() return false end
	check.eq((meets({ -1400, -300, 0 }, { -1600, -300, 0 })), false, "the arena is off: no rock")
	hit = meets({ -1400, -30, 0 }, { -1600, 30, 0 }); check.eq(hit, true, "the ground still")
end)

check.run("an attack meets the rock: at its height, from its open side only, the nearer of it and the map; a way near the middle asks nothing", function()
	local r = ring(square(1000), { x = 30, y = -20, yaw = 90 })
	r.yaw = nil
	local wall = { 500, 0, 1500, -500, 0, 1500, -500, 1000, 1500, 500, 1000, 1500 }
	r.rock = Ring.rock({ wall, { 500, 1000, 1500, -500, 1000, 1500, 0, 2000, 1500 } }) -- and a gable on it
	check.eq(r.rock ~= nil, true); check.near(Units.u_to_khcm(r.rock.least), 1500, 1e-3)
	-- the room lies a quarter round here: ahead = GMod +y = boss space -x
	local function go(up, from, to, side) return { x = -from, y = -up, z = side or 0 }, { x = -to, y = -up, z = side or 0 } end
	local w = Ring.world(r)
	-- boss space has its own middle at the ring's: x, z are against it
	local hit, p, n = w.hit(go(300, 1200, 1700))
	check.eq(hit, true); check.near(p.x, -1500, 1e-3); check.near(p.y, -300, 1e-3); check.near(n.x, 1, 1e-6, "back to the middle"); check.near(n.y, 0, 1e-6)
	check.eq((w.hit(go(300, 1700, 1200))), false, "from behind"); check.eq((w.hit(go(300, 1200, 1490))), false)
	check.eq((w.hit(go(1100, 1200, 1700, 0))), true, "the gable"); check.eq((w.hit(go(1100, 1200, 1700, 490))), false, "beside it"); check.eq((w.hit(go(300, 1200, 1700, 600))), false)
	check.eq((w.hit({ x = -1400, y = -1400, z = 0 }, { x = -1600, y = -100, z = 0 })), true, "falling")
	check.eq((w.line({ x = 0, y = -100, z = 0 }, { x = 0, y = -100, z = 900 })), false)
	r.rocky = function() return false end check.eq((w.hit(go(300, 1200, 1700))), false, "nobody sees it")
	r.rocky = function() error("asked") end check.eq((w.hit(go(300, 0, 1400))), false, "near the middle: no question")
	r.rocky = nil
	w = Ring.world(r, function(ax, ay, az, bx, by, bz) return true, ax + (bx - ax) * 0.1, ay + (by - ay) * 0.1, az + (bz - az) * 0.1, 0, 0, 1, false end)
	hit, p, n = w.hit(go(300, 1200, 1700)); check.near(p.x, -1250, 1e-3, "the map's is nearer"); check.near(n.y, -1, 1e-6)
	for _, bad in ipairs({ 5, {}, { 5 }, { { 1, 2 } }, { { 0, 0, 0 / 0, 1, 1, 1, 2, 2, 2 } }, { { 0, 0, 0, 0, 0, 0, 0, 0, 0 } } }) do check.eq(Ring.rock(bad), nil) end
end)

check.run("a room of lines in a ring that is smaller than it: as much of its outer line as lies in the circle, its holes as they are", function()
	local plan = { shape = 3, line = { 1600, -150, -1600, -150, -1600, 450, 1600, 450 }, holes = { { 100, 300, 300, 300, 300, 100, 100, 100 } } }
	local Edge = require("kh2sora.core.ringedge")
	local t = Edge.read(Ring.plan_text(90, plan, false, 780))
	check.eq(t.shape, 3); check.eq(#t.holes, 1)
	local S = Ring.line(t.line, t.holes)
	local far, side = 0, 0
	for i = 1, #t.line, 2 do far = math.max(far, math.sqrt(t.line[i] ^ 2 + t.line[i + 1] ^ 2)); check.eq(t.line[i + 1] >= -150.1 and t.line[i + 1] <= 450.1, true) side = math.max(side, t.line[i]) end
	check.eq(far <= 780.1 and far > 770, true, far); check.eq(side > 740, true, side); check.eq(S.n > 8, true)
	local whole = Edge.read(Ring.plan_text(90, { shape = 4, line = { 450, 450, 450, -450, -450, -450, -450, 450 } }, false, 780)); check.eq(#whole.line, 8, "all of it is in there")
	check.eq(#Edge.read(Ring.plan_text(90, plan)).line, 8, "a ring of its own size")
	check.eq(Edge.read(Ring.plan_text(90, plan, true, 780)).holes[1], nil)
end)
