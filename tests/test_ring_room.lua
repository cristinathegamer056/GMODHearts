-- Rooms whose walls are lines, not 72 distances (core/ringedge.lua Edge.line; Xaldin's bridge, Xigbar's shapes with holes). Made-up rooms, no KH2 numbers.
local check = require("lib.check")
local Ring = require("kh2sora.core.ring")
local Edge = require("kh2sora.core.ringedge")
local Units = require("kh2sora.core.units")
local U, CM = Units.khcm_to_u, Units.u_to_khcm

local HALL = { { 500, 2000 }, { 500, -2000 }, { -500, -2000 }, { -500, 2000 } } -- { left, ahead }: 10 m wide, 40 m long
local HOLE = { { 100, 300 }, { 300, 300 }, { 300, 100 }, { 100, 100 } } -- 2 x 2 m, ahead on the left
local function ring(line, holes, o)
	o = o or {}
	local r = { x = o.x or 0, y = o.y or 0, z = o.z or 0, r = U(2100) }
	return Ring.dress(r, Ring.line(line, holes), o.yaw or 0, o.inset and U(o.inset) or nil)
end
local function at(r, left, ahead, z) -- cm in the room -> GMod
	local x, y = U(ahead), U(left)
	return { x = r.x + x * r.c - y * r.s, y = r.y + x * r.s + y * r.c, z = r.z + U(z or 0) }
end
local function back(r, x, y) -- GMod -> left, ahead, cm
	local dx, dy = x - r.x, y - r.y
	return CM(dy * r.c - dx * r.s), CM(dx * r.c + dy * r.s)
end

check.run("a line: its corners are kept, whichever way round and in whichever form they are given", function()
	for _, line in ipairs({ HALL, { HALL[4], HALL[3], HALL[2], HALL[1] }, { 500, 2000, 500, -2000, -500, -2000, -500, 2000 } }) do
		local r = ring(line, nil, { x = 30, y = -70, yaw = 33 })
		check.near(CM(r.edge.least), 500, 1e-6); check.near(CM(r.edge.most), math.sqrt(500 ^ 2 + 2000 ^ 2), 1e-6)
		for _, q in ipairs({ { 499, 1999, true }, { -499, -1999, true }, { 501, 0, false }, { 0, 2001, false }, { 0, 0, true } }) do
			check.eq(Ring.inside(r, at(r, q[1], q[2])), q[3], q[1] .. " " .. q[2])
		end
		check.near(CM(Ring.depth(r, at(r, 450, 1900).x, at(r, 450, 1900).y)), 50, 1e-6)
		check.near(CM(Ring.reach_at(r, at(r, 100, 0).x, at(r, 100, 0).y)), 500, 1e-6); check.near(CM(Ring.reach_at(r, at(r, 0, -1).x, at(r, 0, -1).y)), 2000, 1e-6)
	end
end)

check.run("hold along the hall: he slides, into the corner too; clamp from anywhere", function()
	local r = ring(HALL, nil, { yaw = 70, inset = 90 })
	local a, b = at(r, 408, 500), at(r, 420, 512)
	local l, h = back(r, Ring.hold(r, a, b))
	check.near(l, 410, 0.05); check.near(h, 512, 0.05)
	l, h = back(r, Ring.hold(r, at(r, 405, 1905), at(r, 425, 1925))); check.near(l, 410, 0.1); check.near(h, 1910, 0.1)
	for i = 1, 100 do
		local p = Ring.clamp(r, nil, at(r, 900 * math.sin(i), 2600 * math.cos(i * 1.7)))
		check.eq(Ring.inside(r, p), true, i); check.eq(CM(Ring.depth(r, p.x, p.y)) > 89.5, true, i)
	end
end)

check.run("a hole: a place in it is in the ring, but nobody walks into it, over it or out of the hall; one who is in it comes out", function()
	local r = ring(HALL, { HOLE }, { yaw = 200, x = 5, inset = 20 })
	check.eq(Ring.inside(r, at(r, 200, 200)), true, "a fighter there is still in the fight")
	check.near(CM(Ring.depth(r, at(r, 210, 200).x, at(r, 210, 200).y)), -90, 1e-6); check.near(CM(Ring.depth(r, at(r, 60, 200).x, at(r, 60, 200).y)), 40, 1e-6)
	local l, h = back(r, Ring.hold(r, at(r, 75, 200), at(r, 95, 210))); check.near(l, 80, 0.05); check.near(h, 210, 0.05)
	l, h = back(r, Ring.hold(r, at(r, 75, 200), at(r, 330, 230))) -- a step longer than the hole is wide
	check.near(l, 80, 0.05); check.near(h, 230, 0.05, "along its wall he keeps his way")
	local x, y = at(r, 210, 200).x, at(r, 210, 200).y
	for _ = 1, 60 do local nx, ny = Ring.hold(r, { x = x, y = y }, { x = x, y = y }); if not nx then break end x, y = nx, ny end
	check.eq(CM(Ring.depth(r, x, y)) > 19.5, true, "out by himself")
	l, h = back(r, x, y); check.near(l, 320, 0.5, "by the nearest side")
end)

check.run("walks round holes: never in one, never out, never a jump", function()
	local U_ = { 170, 390, 390, 390, 390, -390, -390, -390, -390, 390, -170, 390, -170, -170, 170, -170 } -- one hole like a U round the middle
	local FOUR = { { 200, 200, 200, 400, 400, 400, 400, 200 }, { -200, 200, -400, 200, -400, 400, -200, 400 }, { 200, -200, 400, -200, 400, -400, 200, -400 }, { -200, -200, -200, -400, -400, -400, -400, -200 } }
	for n, holes in ipairs({ { U_ }, FOUR }) do
		for seed = 1, 4 do
			math.randomseed(seed)
			local r = ring({ 740, 780, 740, -780, -740, -780, -740, 780 }, holes, { x = 300, y = -200, yaw = 37 * seed, inset = 60 })
			local STEP = U(16)
			local x, y, a, held = r.x, r.y, seed, 0
			for i = 1, 4000 do
				if i % 40 == 0 then a = math.random() * 2 * math.pi end
				local tx, ty = x + math.cos(a) * STEP, y + math.sin(a) * STEP
				local hx, hy = Ring.hold(r, { x = x, y = y }, { x = tx, y = ty })
				if hx then held = held + 1 else hx, hy = tx, ty end
				if math.sqrt((hx - x) ^ 2 + (hy - y) ^ 2) > STEP * 1.05 + 0.05 then error(("holes %d seed %d step %d: a jump"):format(n, seed, i)) end
				x, y = hx, hy
				local d = CM(Ring.depth(r, x, y))
				if d < 59 then error(("holes %d seed %d step %d: %.1f cm"):format(n, seed, i, d)) end
			end
			check.eq(held > 100, true)
		end
	end
end)

check.run("a step as long as the room: never through a wall, whatever lies on its way", function()
	local FOUR = { { 200, 200, 200, 400, 400, 400, 400, 200 }, { -200, 200, -400, 200, -400, 400, -200, 400 }, { 200, -200, 400, -200, 400, -400, 200, -400 }, { -200, -200, -200, -400, -400, -400, -400, -200 } }
	local S, n = Edge.line({ 740, 780, 740, -780, -740, -780, -740, 780 }, FOUR), 0
	math.randomseed(5)
	for i = 1, 20000 do
		local ax, ay, a = math.random(-780, 780), math.random(-740, 740), math.random() * 2 * math.pi
		if Edge.near(S, ax, ay) >= 90 then
			n = n + 1
			local bx, by = ax + math.cos(a) * 900, ay + math.sin(a) * 900
			local x, y = Edge.step(S, ax, ay, bx, by, 90)
			if not x then x, y = bx, by end
			if Edge.cross(S, ax, ay, x, y) then error(("%d %d -> %.0f %.0f: ends at %.0f %.0f"):format(ax, ay, bx, by, x, y)) end
			if Edge.near(S, x, y) < 89 then error(("%d %d: %.1f before a wall"):format(ax, ay, Edge.near(S, x, y))) end
		end
	end
	check.eq(n > 5000, true)
end)

check.run("a place too narrow for him: the nearest one where he fits, not the middle, which may be in a hole", function()
	local r = ring(HALL, { { 0, -50, 0, 50, 400, 50, 400, -50 } }, { inset = 60 }) -- 1 m free between the hole and the wall on the left; the middle on its edge
	local p = Ring.clamp(r, nil, at(r, 450, 0))
	check.eq(CM(Ring.depth(r, p.x, p.y)) > 59, true)
	local l, h = back(r, p.x, p.y); check.eq(math.abs(l - 440) < 1 and math.abs(h) < 120, true, l .. " " .. h)
end)

check.run("his lines and his body: the hole's walls count as the hall's, up to their height", function()
	local r = ring(HALL, { HOLE }, { yaw = 0 })
	local w = Ring.world(r)
	local hit, p = w.line({ x = -200, y = -100, z = 0 }, { x = -200, y = -100, z = 900 }) -- (boss space: x right, z ahead)
	check.eq(hit, true); check.near(p.z, 100, 1e-3)
	check.eq((w.line({ x = 200, y = -100, z = 0 }, { x = 200, y = -100, z = 900 })), false)
	check.eq((w.line({ x = -200, y = -1100, z = 0 }, { x = -200, y = -1100, z = 900 })), true)
	check.eq((w.line({ x = -200, y = -100, z = 200 }, { x = -200, y = -100, z = 900 })), false, "KH2's walls are faces: from in the hole out nothing stops it")
	r.wall = 1000 check.eq((w.line({ x = -200, y = -1100, z = 0 }, { x = -200, y = -1100, z = 900 })), false, "over it")
	r.self = U(90)
	local x, _, z = w.move({ pos = { x = -200, y = 0, z = 0 }, flags = {} }, 0, 0, 60); check.near(z, 10, 0.1); check.near(x, -200, 0.1)
end)

local PLAN = { walls = HALL, edge = {}, camera = { low = { { 480, 1980 }, { 480, -1980 }, { -480, -1980 }, { -480, 1980 } }, high = { { 1400, 1980 }, { 1400, -1500 }, { -1400, -1500 }, { -1400, 1980 } }, from = 160 } }
for i = 1, 72 do PLAN.edge[i] = 1000 end

check.run("the lines travel with the boss as one short text, to a tenth of a cm", function()
	local plans = Ring.plans(PLAN)
	local s = Ring.plan_text(90, plans[0])
	check.eq(#s <= 500, true, "a NetworkVar holds 511"); check.eq(s:find("[%c\128-\255]"), nil)
	local ent = { GetRingEdge = function() return s end, GetRingYaw = function() return 0 end, GetRingZ = function() return 40 end }
	local r = Ring.wear({ x = 0, y = 0, z = 0, r = 900, ent = ent })
	check.near(r.inset, U(90), 1e-9); check.eq(r.edge.n, 4); check.near(CM(r.edge.least), 500, 0.1); check.eq(r.shape, 0)
	check.eq(Ring.wear({ x = 0, y = 0, r = 900, ent = ent }).z, 40, "who does not say his floor's height gets it")
	for i = 1, #s - 1, 7 do check.eq(Ring.room({ GetRingEdge = function() return s:sub(1, i) end }), nil, i) end
	check.eq(Ring.room({ GetRingEdge = function() return s .. "0" end }), nil)
	check.eq(Ring.plan_text(90, nil), nil); check.eq(Ring.plan_text(90, {}), nil)
end)

check.run("a corner that was there before is only named again: a room of many corners and its camera's two lines fit in one text", function()
	local line, low, high = {}, {}, {}
	for i = 1, 36 do local w = i * math.pi / 18; line[i] = { math.floor(18000 * math.sin(w) + 0.5) / 10, math.floor(12000 * math.cos(w) + 0.5) / 10 } end
	for i = 1, 40 do
		low[i] = i <= 20 and line[i] or { line[36][1] - i, -1300.1 - 7 * i }
		high[i] = i % 5 == 0 and { low[i][1] - 0.1, low[i][2] - 900 } or low[i]
	end
	local e = { edge = PLAN.edge, walls = line, camera = { low = low, high = high, from = 130 } }
	local s = Ring.plan_text(90, Ring.plans(e)[0])
	check.eq(#s, 11 + 36 * 6 + 20 * 2 + 20 * 6 + 32 * 2 + 8 * 6); check.eq(#s <= 500, true, #s); check.eq(s:find("[%c\128-\255]"), nil)
	local got = Edge.read(s)
	for _, p in ipairs({ { got.line, line }, { got.camera.low, low }, { got.camera.high, high } }) do
		check.eq(#p[1], 2 * #p[2])
		for i, q in ipairs(p[2]) do check.near(p[1][2 * i - 1], q[1], 1e-6, i); check.near(p[1][2 * i], q[2], 1e-6, i) end
	end
	for i = 1, #s - 1 do check.eq(Edge.read(s:sub(1, i)), nil, i) end
	check.eq(Edge.read((s:gsub("^(......)......", "%105"))), nil, "a corner that has not been there")
	line[3] = { -12300, 0 } check.eq(Edge.lines_text(90, { line = line }), nil, "farther than the text can say")
end)

check.run("shapes: a list, each with its number; holes and the shape's number come along; the largest text fits", function()
	local cam = {} for i = 1, 72 do cam[i] = 2000 end
	local function box(l, a, s) return { l - s, a - s, l - s, a + s, l + s, a + s, l + s, a - s } end
	local e = { cam = cam, rock = { { 0, 0, 900, -9, 0, 900, 0, 9, 900 } }, shapes = {
		{ n = 0, name = "plain", line = { 1620, 780, 1620, -780, -1620, -780, -1620, 780 }, holes = {}, high = 1000, rock = {} },
		{ n = 1, name = "holes", line = { 740, 780, 740, -780, -740, -780, -740, 780 }, holes = { box(280, 280, 100), box(-280, 280, 100), box(280, -280, 100), box(-280, -280, 100) }, high = 1000,
			rock = { { 0, 0, 500, -9, 0, 500, 0, 9, 500 } } },
		{ n = 4, name = "square", line = { 450, 450, 450, -450, -450, -450, -450, 450 }, holes = {} } } }
	local plans = Ring.plans(e)
	check.eq(plans[0] ~= nil and plans[1] ~= nil and plans[4] ~= nil, true); check.eq(plans[2], nil)
	check.eq(#plans[0].rock, 1); check.eq(#plans[1].rock, 2, "the room's and the shape's own"); check.eq(plans[1].high, 1000)
	for n, holes in pairs({ [0] = 0, [1] = 4, [4] = 0 }) do
		local s = Ring.plan_text(50, plans[n]); check.eq(#s <= 500, true, #s)
		local got = Ring.room({ GetRingEdge = function() return s end })
		check.eq(got.shape, n); check.eq(got.edge.n, 4 + 4 * holes); check.near(CM(got.cam.most), 2000, 1)
		local open = Ring.room({ GetRingEdge = function() return Ring.plan_text(50, plans[n], true) end }); check.eq(open.edge.n, 4, "on a normal map: the size alone"); check.eq(open.shape, n)
	end
end)

check.run("an old entry with 72 distances: the same text as ever", function()
	local t, c = {}, {} for i = 1, 72 do t[i], c[i] = 1200 + i, 2000 end
	local p = Ring.plans({ edge = t, cam = c, rock = { { 0, 0, 900, -9, 0, 900, 0, 9, 900 } } })[0]
	check.eq(Ring.plan_text(90, p), Ring.edge_text(90, t, c)); check.eq(Ring.plan_text(90, Ring.plans({ edge = t })[0]), Ring.edge_text(90, t)); check.eq(#p.rock, 1); check.eq(p.bad, false)
	for _, rock in ipairs({ 5, { 5 } }) do local q = Ring.plans({ edge = t, rock = rock })[0]; check.eq(q.rock, nil); check.eq(q.bad, true) end
	check.eq(Ring.plans({ edge = t, rock = {} })[0].bad, false)
end)

check.run("damaged numbers: no plan, never an error; a room whose corners do not read has its 72 distances", function()
	for _, x in ipairs({ 0 / 0, math.huge, "5", false, 1e7 }) do
		check.eq(Ring.line({ { 500, 2000 }, { x, -2000 }, { -500, -2000 } }), nil); check.eq(Ring.line({ 500, 2000, x, -2000, -500, -2000 }), nil)
		check.eq(Ring.line(HALL, { { 1, 2, 3, x, 5, 6 } }), nil)
	end
	for _, bad in ipairs({ 5, {}, { { 1, 2 } }, { { 1, 2 }, { 3, 4 } }, { 1, 2, 3 }, { 0, 0, 5, 5, 9, 9 } }) do check.eq(Ring.line(bad), nil) end
	check.eq(Ring.line({ 100, 100, 100, 200, 200, 200, 200, 100 }), nil, "not round the middle")
	local e = { walls = { { 1, 2 } }, edge = {} } for i = 1, 72 do e.edge[i] = 1000 end
	check.eq(Ring.plan_text(90, Ring.plans(e)[0]), Ring.edge_text(90, e.edge))
	check.eq(Ring.plan_text(90, Ring.plans({ shapes = { { n = 0, line = { 1 } } } })[0]), nil); check.eq(next(Ring.plans(7)), nil); check.eq(next(Ring.plans({ shapes = { 5, {} } })), nil)
end)

check.run("the camera of the bridge: low beside its own walls, higher up out over them", function()
	local ent = { GetRingEdge = function() return Ring.plan_text(90, Ring.plans(PLAN)[0]) end, GetRingYaw = function() return 0 end }
	local r = Ring.wear({ x = 0, y = 0, z = 100, r = 900, ent = ent })
	local function eye(z0, left, ahead, z1, from) -- cm; -> left, ahead, up | nil
		local a, b = at(r, from and from[1] or 0, from and from[2] or 0, z0), at(r, left, ahead, z1)
		local x, y, z = Ring.eye_in(r, r.cams, 1, a.x, a.y, a.z, b.x, b.y, b.z)
		if not x then return nil end
		local l, h = back(r, x, y) return l, h, CM(z - r.z)
	end
	local l, h, z = eye(100, 960, 0, 100); check.near(l, 475, 0.1, "low: 5 cm before the bridge's own"); check.near(z, 100, 1e-3)
	check.eq(eye(200, 960, 0, 200), nil, "over it: free"); check.eq(eye(100, 470, 0, 900), nil)
	l = eye(200, 2000, 0, 200); check.near(l, 1395, 0.1)
	l, h, z = eye(400, 960, 0, 0); check.near(z, 160 + 5, 0.1, "out there it does not go down beside the bridge"); check.near(l, 960 * 240 / 400, 1)
	l = eye(100, 1000, 0, 200) check.near(l, 475, 0.1, "at the wall it is still low")
	l, h = eye(300, 0, -1950, 300); check.eq(l, nil, "inside the low line, though the high one ends before: free")
	l, h = eye(300, 0, -3000, 300); check.near(h, -1975, 0.1)
	check.near(Ring.eye_scale(r, r.cams, at(r, 2800, 0).x, at(r, 2800, 0).y), 2, 1e-3); check.eq(Ring.eye_scale(r, r.cams, at(r, 600, 0).x, at(r, 600, 0).y), 1)
	-- from anywhere to anywhere: the eye never ends beyond both lines, nor low beyond the bridge's
	math.randomseed(3)
	for i = 1, 3000 do
		local f, t = { math.random(-460, 460), math.random(-1900, 1900) }, { math.random(-3000, 3000), math.random(-3000, 3000) }
		local z1 = math.random(0, 900)
		l, h, z = eye(math.random(20, 400), t[1], t[2], z1, f)
		if not l then l, h, z = t[1], t[2], z1 end
		local low, high = math.abs(l) <= 480.01 and math.abs(h) <= 1980.01, math.abs(l) <= 1400.01 and h <= 1980.01 and h >= -1500.01
		if not (low or high and z >= 159.9) then error(("%d: %.0f %.0f %.0f"):format(i, l, h, z)) end
	end
end)

check.run("where the low and the high line are the same slanted wall: it holds the eye, over the low one's height too", function()
	local low = { { 480, 1980 }, { 480, -1880 }, { 385, -1983 }, { -385, -1983 }, { -480, -1880 }, { -480, 1980 } }
	local high = { { 1400, 1980 }, { 1400, -1500 }, { 480, -1700 }, { 480, -1880 }, { 385, -1983 }, { -385, -1983 }, { -480, -1880 }, { -480, -1700 }, { -1400, -1500 }, { -1400, 1980 } }
	local p = Ring.plans({ walls = HALL, edge = {}, camera = { low = low, high = high, from = 160 } })[0]
	local r = Ring.wear({ x = 0, y = 0, z = 0, r = 900, ent = { GetRingEdge = function() return Ring.plan_text(90, p) end, GetRingYaw = function() return 0 end } })
	local S, H = Ring.line(low), Ring.line(high)
	math.randomseed(9)
	for i = 1, 20000 do
		local fl, fa = math.random(-370, 370), math.random(-1870, -1000)
		local tl, ta, z0, z1 = fl + math.random(-300, 300), -1880 - math.random(0, 400), math.random(170, 500), math.random(0, 900)
		local x, y, z = Ring.eye_in(r, r.cams, 1, U(fa), U(fl), U(z0), U(ta), U(tl), U(z1))
		x, y, z = x or U(ta), y or U(tl), z or U(z1)
		if not (Edge.near(S, x, y) > -0.1 or Edge.near(H, x, y) > -0.1 and CM(z) >= 159.9) then error(("%d: %d %d %d -> %d %d %d: the eye at %.0f %.0f %.0f"):format(i, fl, fa, z0, tl, ta, z1, CM(y), CM(x), CM(z))) end
	end
end)
