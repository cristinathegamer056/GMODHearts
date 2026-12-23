-- Tests for core/react.lua (phase 3 task 6). Numbers come from Hurt (Ref 9: enemies run the same EXE).
local check = require("lib.check")
local React = require("kh2sora.core.react")

local function sum(t)
	local s = 0
	for _, v in ipairs(t) do s = s + v end
	return s
end

check.run("test_push_125: 125 -> 115.0 cm in 24 GFR; 75 -> 65.9 in 20 GFR", function()
	local p = React.push_path(125)
	check.near(sum(p), 115.0, 0.1, "cm 125")
	check.eq(#p * 2, 24, "GFR 125")
	p = React.push_path(75)
	check.near(sum(p), 65.9, 0.1, "cm 75")
	check.eq(#p * 2, 20, "GFR 75")
end)

check.run("attack_open_end_is_out", function()
	-- the attack dies on the first GFR its window no longer holds (EXE): stop = that GFR
	local function at(g) return { swing = 7, gfr = g, t = 10 } end
	check.eq(React.attack_open(at(79), 7, 80, 10), true); check.eq(React.attack_open(at(80), 7, 80, 10), false, "the end: let go")
	check.eq(React.attack_open(at(79), 8, 80, 10), false, "another swing"); check.eq(React.attack_open(nil, 7, 80, 10), false)
	check.eq(React.attack_open(at(50), 7, 80, 10 + 0.7), true, "no newer command: the rest, 0.5 s at 60 GFR/s, + catchMargin 0.25")
	check.eq(React.attack_open(at(50), 7, 80, 10 + 0.8), false)
end)

check.run("test_blow_finisher: 5/45 -> 24 GFR, peak 17.5, 339.4 cm; 3/45 -> 16, 7.5, 299.6", function()
	for _, c in ipairs({ { 5, 24, 17.5, 339.4 }, { 3, 16, 7.5, 299.6 } }) do
		local path = React.blow_path(c[1], 45)
		local x, y, peak = 0, 0, 0
		for _, st in ipairs(path) do
			x, y = x + st[1], y + st[2]
			peak = math.max(peak, y)
		end
		check.eq(#path * 2, c[2], "GFR " .. c[1])
		check.near(peak, c[3], 0.1, "peak " .. c[1])
		check.near(x, c[4], 0.5, "cm " .. c[1])
	end
end)

check.run("test_react_plan: atkp rows of the base combo", function()
	local p = React.plan({ react = 3, ks1 = 125, ks2 = 0 })
	check.eq(p.kind, "push"); check.eq(p.power, 125)
	p = React.plan({ react = 3, ks1 = 75, ks2 = 0 })
	check.eq(p.power, 75)
	p = React.plan({ react = 7, ks1 = 5, ks2 = 45 })
	check.eq(p.kind, "blow"); check.eq(p.up, 5); check.eq(p.out, 45)
	check.eq(React.plan({ react = 0 }), nil, "damage only")
	check.eq(React.plan({ react = 2 }), nil, "flinch without push")
end)

check.run("test_react_kind_duel: a duel opponent (Sora) is hit without pvp; nobody else", function()
	check.eq(React.kind({ is_player = true, is_sora = true, pvp = false, duel = true }), "sora")
	check.eq(React.kind({ is_player = true, is_sora = true, pvp = false, duel = false }), nil)
	check.eq(React.kind({ is_player = true, is_sora = true, pvp = 0 }), nil)
	-- a duel is only between Soras: a non-Sora player with the duel flag is still not hit
	check.eq(React.kind({ is_player = true, is_sora = false, pvp = false, duel = true }), nil)
	-- pvp as today, with or without the duel flag
	check.eq(React.kind({ is_player = true, is_sora = true, pvp = true, duel = false }), "sora")
	check.eq(React.kind({ is_player = true, is_sora = false, pvp = true, duel = false }), "player")
	check.eq(React.kind({ is_player = true, is_sora = true, pvp = 1, duel = true }), "sora")
	-- self / world stay nil even with the flag
	check.eq(React.kind({ is_self = true, is_player = true, is_sora = true, duel = true }), nil)
end)

check.run("test_react_kind: self / world nil; player needs pvp; prop; sora", function()
	check.eq(React.kind({ is_self = true, is_npc = true }), nil)
	check.eq(React.kind({ is_world = true }), nil)
	check.eq(React.kind({ is_player = true, pvp = false }), nil)
	check.eq(React.kind({ is_player = true, pvp = 0 }), nil)
	check.eq(React.kind({ is_player = true, pvp = 1 }), "player")
	check.eq(React.kind({ is_player = true, is_sora = true, pvp = 1 }), "sora")
	check.eq(React.kind({ is_player = true, is_sora = true, pvp = 0 }), nil)
	check.eq(React.kind({ is_npc = true }), "npc")
	check.eq(React.kind({ is_nextbot = true }), "nextbot")
	check.eq(React.kind({ phys = true }), "prop")
	check.eq(React.kind({}), nil)
end)

-- master review I2: class 5 = KH2's TORNADO catch (EXE case 5 -> EXE, pull EXE), not a push.
-- D334's spin atkp 1100 (DATA): react 5, ks 150 / 250, Unknown 30; its last hit 1101 is react 11 = a blow 50 up, 20 out.
check.run("test_react_catch_plan", function()
	local p = React.plan({ react = 5, ks1 = 150, ks2 = 250, swirl = 30 })
	check.eq(p.kind, "catch"); check.eq(p.lo, 150); check.eq(p.hi, 250); check.eq(p.swirl, 30)
	check.eq(React.plan({ react = 5, ks1 = 0, ks2 = 0 }).swirl, 0, "no Unknown = no swirl")
	check.eq(React.catch_hold(p, 0), 150); check.eq(React.catch_hold(p, 0.5), 200); check.eq(React.catch_hold(p, 1), 250)
	p = React.plan({ react = 11, ks1 = 50, ks2 = 20 })
	check.eq(p.kind, "blow"); check.eq(p.up, 50); check.eq(p.out, 20)
end)

check.run("test_react_catch_vel", function()
	-- victim -> centre 300 cm along +z, hold 200: (300 - 200) x 0.1 = 10 toward it; swirl to the right of that line (+x)
	local x, y, z = React.catch_vel(0, 0, 300, 200, 30)
	check.near(z, 10, 1e-9); check.near(x, 30, 1e-9); check.near(y, 0, 1e-9)
	-- nearer than the hold radius: pushed out to it
	x, y, z = React.catch_vel(0, 0, 100, 200, 0)
	check.near(z, -10, 1e-9)
	-- at most 20 cm per GFR either way
	x, y, z = React.catch_vel(900, 0, 0, 200, 0)
	check.near(x, 20, 1e-9)
	x, y, z = React.catch_vel(0, 0, 1, 300, 0)
	check.near(z, -20, 1e-9)
	-- 3D: the height counts in the distance and is pulled too; the swirl stays level
	x, y, z = React.catch_vel(0, 300, 400, 400, 30)
	check.near(y, 6, 1e-9); check.near(z, 8, 1e-9); check.near(x, 30, 1e-9)
	-- right on the centre: no direction, no move
	x, y, z = React.catch_vel(0, 0, 0, 200, 30)
	check.eq(x, 0); check.eq(y, 0); check.eq(z, 0)
end)

check.run("test_react_catch_orbit", function()
	-- D334: caught at 380 cm it ends up circling near the hold radius, never thrown out of the 400 cm sphere
	local px, pz = 0, -380
	for i = 1, 95 do -- GFR 20..210, 2 per step
		local x, _, z = React.catch_vel(-px, 0, -pz, 150, 30)
		px, pz = px + 2 * x, pz + 2 * z
		check.eq(math.sqrt(px * px + pz * pz) < 400, true, "inside the spin at step " .. i)
	end
end)

-- React.catch_move on small worlds: planes { n, d } (solid where n . p < d) and actors { who, x0, x1 } (solid for x in x0 .. x1).
-- sticky = a displacement floor (live s9): a sweep that starts right on the plane and does not leave it is blocked at once.
local function world(planes, actors, log)
	return function(p, q, skip)
		if log then log[#log + 1] = { p[1], p[2], p[3] } end
		for _, a in ipairs(actors or {}) do
			if not skip[a[1]] and p[1] > a[2] and p[1] < a[3] then return p[1], p[2], p[3], 0, 0, 0, 0, true, a[1] end
		end
		local f, n = 1, { 0, 0, 0 }
		for _, w in ipairs(planes) do
			local s = w[1] * p[1] + w[2] * p[2] + w[3] * p[3] - w[4]
			local e = w[1] * q[1] + w[2] * q[2] + w[3] * q[3] - w[4]
			local t
			if s < -0.01 then
				if e < 0 then return p[1], p[2], p[3], 0, 0, 0, 0, true, nil end
			elseif w.sticky and s < 0.001 and e < 0.001 then
				t = 0
			elseif e < 0 and e < s then
				t = math.max(0, (s - 0.03) / (s - e))
			end
			if t and t < f then f, n = t, w end
		end
		return p[1] + (q[1] - p[1]) * f, p[2] + (q[2] - p[2]) * f, p[3] + (q[3] - p[3]) * f, f, n[1], n[2], n[3], false, nil
	end
end
local FLOOR = { 0, 0, 1, 0, sticky = true }

check.run("test_react_catch_move_free: nothing in the way = exactly the step", function()
	local x, y, z = React.catch_move(world({}), { 1, 2, 3 }, { 10, -5, 2 })
	check.eq(x, 11); check.eq(y, -3); check.eq(z, 5)
end)

check.run("test_react_catch_move_floor: feet right on terrain never hang (live s9, OPEN point 12)", function()
	local p = { 0, 0, 0 }
	for i = 1, 20 do
		local x, y, z = React.catch_move(world({ FLOOR }), p, { 10, 4, -1 })
		check.near(x, 10 * i, 1e-6, "x at step " .. i); check.near(y, 4 * i, 1e-6)
		check.eq(z >= 0 and z <= 0.2, true, "on the floor at step " .. i)
		p = { x, y, z }
	end
	local x, _, z = React.catch_move(world({ FLOOR }), { 0, 0, 0 }, { 10, 0, 0 }) -- a level step too
	check.near(x, 10, 1e-6); check.eq(z <= 0.2, true)
end)

check.run("test_react_catch_move_wall: floor + wall = along their edge; a corner = stays, in few sweeps", function()
	local wall = { -1, 0, 0, -20 } -- solid for x > 20
	local x, y, z = React.catch_move(world({ FLOOR, wall }), { 19.9, 0, 0 }, { 10, 6, -3 })
	check.eq(x <= 20, true, "not in the wall"); check.near(y, 6, 0.1, "along it"); check.eq(z >= 0 and z <= 0.3, true)
	local log = {}
	x, y = React.catch_move(world({ FLOOR, wall, { 0, -1, 0, -5 } }, nil, log), { 19.97, 4.97, 0.03 }, { 10, 6, -3 })
	check.eq(x <= 20 and y <= 5, true); check.near(x, 19.97, 0.5); check.near(y, 4.97, 0.5)
	check.eq(#log <= 6, true, "sweeps")
end)

check.run("test_react_catch_move_solid: out of another actor, not out of the world", function()
	local x = React.catch_move(world({ FLOOR }, { { "npc", -5, 5 }, { "npc2", -3, 4 } }), { 0, 0, 1 }, { 10, 0, 0 })
	check.near(x, 10, 1e-6, "two actors at the start")
	local buried = { 0, 0, 1, 50 }
	local y, z
	x, y, z = React.catch_move(world({ buried }), { 1, 2, 3 }, { 10, 0, 0 })
	check.eq(x, 1); check.eq(y, 2); check.eq(z, 3)
	-- the engine's sweep that starts in a brush and ends outside it: solid with fraction 1 = moved
	x = React.catch_move(function(_, q) return q[1], q[2], q[3], 1, 0, 0, 0, true, nil end, { 1, 2, 3 }, { 10, 0, 0 })
	check.eq(x, 11)
end)

check.run("plan 2 Task 7: a boss entity is its own kind (the boss fight takes the hit, no push); it fills the Drive gauge", function()
	check.eq(React.kind({ is_boss = true }), "boss")
	check.eq(React.kind({ is_boss = true, phys = true }), "boss", "before prop")
	check.eq(React.kind({ is_boss = true, is_self = true }), nil)
	check.eq(require("kh2sora.core.drive").fills("boss"), true)
end)
