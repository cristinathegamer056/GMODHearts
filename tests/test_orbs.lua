-- Tests for core/orbs.lua (drive task 8): Drive orb drop tiers, pickup reach, one taker, points.
local check = require("lib.check")
local Orbs = require("kh2sora.core.orbs")
local Drive = require("kh2sora.core.drive")

check.run("test_orbs_drop_tiers", function()
	local s, b = Orbs.drop(40, false)
	check.eq(s, 2, "40 small"); check.eq(b, 0, "40 big")
	s, b = Orbs.drop(99, false)
	check.eq(s, 2, "99 small (edge)"); check.eq(b, 0, "99 big (edge)")
	s, b = Orbs.drop(100, false)
	check.eq(s, 0, "100 small"); check.eq(b, 2, "100 big")
	s, b = Orbs.drop(499, false)
	check.eq(s, 0, "499 small (edge)"); check.eq(b, 2, "499 big (edge)")
	s, b = Orbs.drop(500, false)
	check.eq(s, 0, "500 small"); check.eq(b, 4, "500 big")
	s, b = Orbs.drop(5000, true)
	check.eq(s, 2, "player small"); check.eq(b, 0, "player big")
	s, b = Orbs.drop(nil, false)
	check.eq(s, 2, "no max hp: tier 1"); check.eq(b, 0, "no max hp big")
end)

check.run("test_orbs_reach", function()
	check.eq(Orbs.in_reach(120, 0, 0), true, "120 horizontal")
	check.eq(Orbs.in_reach(0, 0, 120), true, "120 along z")
	check.eq(Orbs.in_reach(0, 30, 0), true, "dy 30")
	check.eq(Orbs.in_reach(0, -30, 0), true, "dy -30")
	check.eq(Orbs.in_reach(121, 0, 0), false, "121 outside")
	check.eq(Orbs.in_reach(90, 0, 90), false, "127 diagonal outside")
	check.eq(Orbs.in_reach(0, 31, 0), false, "dy 31 outside")
	check.eq(Orbs.in_reach(0, -31, 0), false, "dy -31 outside")
end)

check.run("test_orbs_orb_one_taker", function()
	local orb = { x = 0, y = 0, z = 0 }
	local soras = { { x = 50, y = 0, z = 0 }, { x = -50, y = 0, z = 0 } }
	local first = Orbs.taker(orb, soras)
	check.eq(first, 1, "tie -> lowest index")
	for _ = 1, 10 do check.eq(Orbs.taker(orb, soras), first, "same every call") end
	check.eq(Orbs.taker(orb, { { x = 0, y = 0, z = 50 }, { x = 30, y = 0, z = 0 } }), 2, "nearest wins")
	check.eq(Orbs.taker(orb, { { x = 200, y = 0, z = 0 }, { x = 0, y = 40, z = 0 } }), nil, "none in reach")
	check.eq(Orbs.taker(orb, {}), nil, "no Soras")
end)

check.run("test_orbs_points", function()
	local g = Drive.new(9)
	check.eq(Drive.gain(g, Orbs.points(false), false), 1, "small +1")
	check.eq(g.pts, 1, "pts 1")
	local h = Drive.new(9)
	check.eq(Drive.gain(h, Orbs.points(true), false), 3, "big +3")
	check.eq(h.pts, 3, "pts 3")
	local f = Drive.new(9); f.pts = 900
	check.eq(Drive.gain(f, Orbs.points(true), false), 0, "full gauge: taken, no gain")
	local v = Drive.new(9); Drive.enter(v, 1, 1)
	check.eq(Drive.gain(v, Orbs.points(false), false), 0, "in a form: taken, no gain")
end)

check.run("test_orbs_room", function() -- KH2's list is full at 256: what is too much never comes, the old ones stay (EXE)
	check.eq(Orbs.room(0, 4), 4); check.eq(Orbs.room(252, 4), 4); check.eq(Orbs.room(254, 4), 2); check.eq(Orbs.room(256, 4), 0); check.eq(Orbs.room(300, 1), 0)
end)

-- KH2's flight (EXE). y = up here, lengths cm, one step = 1/60 s
local function near(a, b, eps, what) check.eq(math.abs(a - b) <= eps, true, (what or "") .. " " .. a .. " ~ " .. b) end
local function floorAt(h, wall) -- an endless floor, and a wall at x = wall
	return function(x, y, z, dx, dy, dz)
		local nx, ny, nz, floor = x + dx, y + dy, z + dz, false
		if ny <= h then ny, floor = h, true end
		if wall and nx > wall then nx = wall end
		return nx, ny, nz, floor
	end
end
local function mid() return 0.5 end

check.run("test_orbs_thrown_up", function()
	local lo, hi = Orbs.new(0, 0, 0, function() return 0 end), Orbs.new(0, 0, 0, function() return 1 end)
	check.eq(lo.vx, -20); check.eq(lo.vz, -20); check.eq(hi.vx, 20); check.eq(hi.vz, 20) -- cm in 1/30 s
	check.eq(hi.vy, 20); check.eq(lo.vy, 40)
	check.eq(lo.left, 900, "15 s")
end)

check.run("test_orbs_falls_bounces_rests", function()
	local o, sweep = Orbs.new(0, 100, 0, mid), floorAt(0)
	o.vx = 10
	local top, open, sounds, n = 0, nil, 0, 0
	while o.state == "fall" and n < 900 do
		if Orbs.step(o, sweep) == "land" then sounds = sounds + 1 end
		n = n + 1
		top = math.max(top, o.y)
		if Orbs.open(o) and not open then open = o.y end
	end
	-- 30 up, 1.5 slower every step, each step half of it: 30 / 2 + 28.5 / 2 .. = 157.5 cm
	near(top, 257.5, 0.01, "highest point"); near(open, top, 0.01, "it can be taken from there on, not on the way up")
	check.eq(sounds, 2, "only the first two landings are heard")
	check.eq(o.state, "rest"); check.eq(o.y, 0); check.eq(n > 60 and n < 300, true, "at rest after " .. n)
	check.eq(o.x > 60 and o.x < 175.7, true, "slowed on its way out, x " .. o.x)
	local x = o.x
	for _ = 1, 100 do check.eq(Orbs.step(o, sweep), nil) end
	check.eq(o.x, x); check.eq(o.y, 0)
end)

check.run("test_orbs_bounce_height_and_cap", function()
	local o = Orbs.new(0, 0, 0, mid)
	o.vy = -20
	Orbs.step(o, floorAt(-1))
	near(o.vy, 16 - 1.5, 1e-9, "x 0.8 the other way, then it falls on")
	o = Orbs.new(0, 0, 0, mid)
	o.vy = -5
	Orbs.step(o, floorAt(-1))
	check.eq(o.state, "rest", "5 and less: it stays")
	o = Orbs.new(0, 0, 0, mid)
	for _ = 1, 200 do Orbs.step(o, floorAt(-1e9)) end
	check.eq(o.vy, -50, "no faster than 50")
end)

check.run("test_orbs_wall", function()
	local o = Orbs.new(0, 1000, 0, mid)
	o.vx, o.vz = 20, 6
	Orbs.step(o, floorAt(0, 4))
	check.eq(o.x, 4); check.eq(o.vx < -19, true, "back from the wall"); check.eq(o.vz > 5.7, true, "along it as before")
end)

check.run("test_orbs_free_way", function() -- between two touches its way follows from place and speed alone: that is what goes over the net
	local o, g = Orbs.new(3, 900, -2, mid), nil
	o.vx, o.vz = 17, -9
	for _ = 1, 7 do Orbs.step(o, floorAt(0)) end
	check.eq(o.turns, 0)
	g = Orbs.glide(o.x, o.y, o.z, o.vx, o.vy, o.vz)
	local ax, ay, az = Orbs.ahead(o, 6)
	local x0, y0, z0 = o.x, o.y, o.z
	for i = 1, 20 do
		Orbs.step(o, floorAt(0))
		if i == 6 then near(ax, o.x - x0, 1e-9); near(ay, o.y - y0, 1e-9); near(az, o.z - z0, 1e-9) end
		local x, y, z = Orbs.glided(g, i)
		near(x, o.x, 1e-9); near(y, o.y, 1e-9); near(z, o.z, 1e-9)
	end
	local a, b, c = select(2, Orbs.glided(g, 21)), select(2, Orbs.glided(g, 21.5)), select(2, Orbs.glided(g, 22))
	near(b, (a + c) / 2, 1e-9, "between two steps")
	near(select(2, Orbs.glided(g, 7)), select(2, Orbs.glided(Orbs.glide(x0, y0, z0, 17 * 0.97153 ^ 7, 30 - 7 * 1.5, 0), 7)), 1e-6, "also back in time")
	near(select(1, Orbs.glided(g, 0)), x0, 1e-9); near(select(1, Orbs.glided(g, -5)), x0, 1e-9)
end)

check.run("test_orbs_turns", function() -- whatever it touches counts, heard or not
	local o = Orbs.new(0, 50, 0, mid)
	o.vx = 0
	local n, was = 0, 0
	while o.state == "fall" do
		local vy = o.vy
		Orbs.step(o, floorAt(0))
		if o.turns ~= was then n, was = n + 1, o.turns; check.eq(vy < 0, true) end
	end
	check.eq(n > 4 and n < 15, true, n .. " touches till it rests")
	o = Orbs.new(0, 1000, 0, mid); o.vx = 20
	Orbs.step(o, floorAt(0, 4)); check.eq(o.turns, 1, "a wall")
end)

check.run("test_orbs_floor_taken_away", function()
	local o = Orbs.new(0, 0, 0, mid)
	o.vy = -1
	Orbs.step(o, floorAt(-0.1))
	check.eq(o.state, "rest")
	local n = 0
	while o.state == "rest" and n < 100 do Orbs.step(o, floorAt(-500)); n = n + 1 end
	check.eq(n, 30, "it looks twice a second"); check.eq(o.state, "fall")
end)

check.run("test_orbs_end", function()
	local o = Orbs.new(0, 0, 0, mid)
	o.vy = -1
	for _ = 1, 888 do Orbs.step(o, floorAt(0)) end
	check.eq(Orbs.open(o), true, "12 left"); check.eq(Orbs.alpha(o.left), 1)
	Orbs.step(o, floorAt(0))
	check.eq(Orbs.open(o), false, "it fades: too late"); near(Orbs.alpha(o.left), 11 / 12, 1e-9)
	for _ = 1, 10 do check.eq(Orbs.step(o, floorAt(0)), nil) end
	check.eq(Orbs.step(o, floorAt(0)), "gone")
	check.eq(Orbs.alpha(0), 0); check.eq(Orbs.alpha(-3), 0)
end)

check.run("test_orbs_flies_in", function()
	local f = Orbs.fly(100, 0, 0) -- 1 m to the side of him
	local x, y, z, a = Orbs.flown(f, 0)
	near(x, 100, 1e-9); near(y, 0, 1e-9); near(z, 0, 1e-9); near(a, 1, 1e-9)
	x, y, z, a = Orbs.flown(f, 1)
	near(math.sqrt(x * x + z * z), 97.5, 1e-9, "a 40th nearer"); near(a, 0.975, 1e-9)
	near(math.atan2(math.abs(z), x), 30 / 97.5, 1e-9, "30 cm round him")
	check.eq(z < 0, true, "clockwise, seen from above (z = to the left when x is ahead)")
	x, y, z = Orbs.flown(f, 20)
	near(math.sqrt(x * x + z * z), 50, 1e-9, "half way")
	near(select(1, Orbs.flown(f, 20.5)) + select(1, Orbs.flown(f, 19.5)), 2 * select(1, Orbs.flown(f, 20)), 8, "between two steps")
	check.eq(Orbs.flown(f, 40), nil, "there"); check.eq(Orbs.flown(f, 500), nil)
	near(select(2, Orbs.flown(Orbs.fly(3, -80, 4), 10)), -60, 1e-9, "its height goes down in a line")
	x, y, z = Orbs.flown(Orbs.fly(0, 0, 0), 3)
	check.eq(x == x and y == y and z == z, true, "in his very middle: no nan")
end)

check.run("test_orbs_picture", function() -- 24 pictures, 30 a second = 48 frames of the element
	check.eq(Orbs.frame(0, 0, 48), 0); check.eq(Orbs.frame(1 / 30 + 1e-6, 0, 48), 2); check.eq(Orbs.frame(0.8 + 1e-6, 0, 48), 0)
	local seen = {}
	for i = 1, 40 do local f = Orbs.frame(0, i, 48); check.eq(f % 2, 0); seen[f] = true end
	local n = 0
	for _ in pairs(seen) do n = n + 1 end
	check.eq(n > 15, true, "not all alike")
end)

check.run("test_orbs_glow", function() -- on him: 30 for a small one, 60 for a big one, the longer one counts (EXE)
	local g = {}
	check.eq(Orbs.glow(g, 100, false), "orbglow"); check.eq(Orbs.glow(g, 100.1, false), nil, "it goes on")
	check.eq(Orbs.glow_next(g, 100.4), nil)
	check.eq(Orbs.glow_next(g, 100.51), "orbglow", "the second one ends later: once more")
	check.eq(Orbs.glow_next(g, 100.7), nil); check.eq(Orbs.glow_next(g, 101.1), nil, "over")
	check.eq(Orbs.glow(g, 200, true), "orbglow_big"); check.eq(Orbs.glow(g, 200, false), nil); check.eq(Orbs.glow_next(g, 200.9), nil)
	check.eq(Orbs.glow_next(g, 201.01), nil)
	check.eq(Orbs.glow(g, 50, false), "orbglow", "the clock went back (another map)")
end)

check.run("test_orbs_target", function() check.eq(Orbs.up(0), 85); check.eq(Orbs.up(6), 65, "Anti Form crouches") end)

-- drive task 8 fix 1: the g3 kill (orbs landed at the death spot; Sora's 2nd / 3rd swings carried his feet 240 cm past it):
-- out of reach on the floor = no taker that tick, and the same orb is taken once he walks back within 120 cm
check.run("test_orbs_walk_onto_after_combo", function()
	local orb = { x = -912.9 * 2.54, y = -145.9 * 2.54, z = -556.2 * 2.54 } -- ORB land ent=153 (KH: y up)
	local after = { x = -900.0 * 2.54, y = -143.7 * 2.54, z = -462.7 * 2.54 } -- his feet when it landed (h 240 cm)
	check.eq(Orbs.taker(orb, { after }), nil, "240 cm away: stays on the floor")
	local back = { x = -900.0 * 2.54, y = -143.7 * 2.54, z = -520.0 * 2.54 } -- walked back to ~94 cm
	check.eq(Orbs.taker(orb, { after, back }), 2, "walked back: taken")
	local stood = { x = -900.0 * 2.54, y = -143.7 * 2.54, z = -600.0 * 2.54 } -- stood still at the tp spot (~114 cm)
	check.eq(Orbs.taker(orb, { stood }), 1, "a Sora standing at the kill spot takes it")
end)

-- KH2's other orbs (mobs T6): kinds, what each gives, the rows of a build's gen/prize.lua. Made-up rows
check.run("test_orbs_kinds", function()
	check.eq(Orbs.points(false), 1); check.eq(Orbs.points(true, Orbs.DRIVE), 3)
	check.eq(Orbs.points(false, Orbs.HP), 1); check.eq(Orbs.points(true, Orbs.HP), 5)
	check.eq(Orbs.points(false, Orbs.MP), 1); check.eq(Orbs.points(true, Orbs.MP), 3)
	check.eq(Orbs.radius(false), 14.4); check.eq(Orbs.radius(true, Orbs.DRIVE), 27.2)
	check.eq(Orbs.radius(false, Orbs.HP), 12.6); check.eq(Orbs.radius(true, Orbs.HP), 27)
	check.eq(Orbs.radius(false, Orbs.MP), 16); check.eq(Orbs.radius(true, Orbs.MP), 28.8)
	local seen = {}
	for _, k in ipairs({ Orbs.DRIVE, Orbs.HP, Orbs.MP }) do
		local r = Orbs.SORTS[k]
		for _, n in ipairs({ r.elem, r.land, r.get }) do check.eq(seen[n], nil, n .. " twice"); seen[n] = true end
	end
end)

check.run("test_orbs_prizes_of_a_row", function()
	local rows = { [7] = { 1, 2, 0, 3, 4, 0 }, [9] = { 0, 0, 0, 0, 0, 0 }, [72] = { 0, 0, 5, 0, 0, 0 } }
	local out = {}
	for _, l in ipairs(Orbs.prizes(rows, 7)) do out[#out + 1] = ("%d%s%d"):format(l.sort, l.big and "b" or "s", l.n) end
	check.eq(table.concat(out, " "), ("%ds1 %db2 %db3 %ds4"):format(Orbs.HP, Orbs.HP, Orbs.MP, Orbs.DRIVE), "KH2's order, nothing for a 0")
	check.eq(#Orbs.prizes(rows, 9), 0, "a row with nothing")
	check.eq(Orbs.prizes(rows, 8)[1].n, 5, "a row it does not know: KH2 takes 72")
	check.eq(#Orbs.prizes({}, 8), 0)
end)

check.run("test_orbs_who_takes_hp", function() -- Anti Form's Sora walks over HP orbs (EXE): the next one gets it
	local anti, ok = { x = 10, y = 0, z = 0, nohp = true }, { x = 60, y = 0, z = 0 }
	local at = { x = 0, y = 0, z = 0 }
	at.sort = Orbs.HP
	check.eq(Orbs.taker(at, { anti }), nil); check.eq(Orbs.taker(at, { anti, ok }), 2)
	at.sort = Orbs.MP; check.eq(Orbs.taker(at, { anti, ok }), 1)
	at.sort = nil; check.eq(Orbs.taker(at, { anti, ok }), 1, "Drive")
end)

check.run("test_orbs_eight_round_one", function()
	local soras = {}
	for i = 1, 8 do local a = i * math.pi / 4; soras[i] = { x = math.cos(a) * (40 + i), y = 0, z = math.sin(a) * (40 + i) } end
	check.eq(Orbs.taker({ x = 0, y = 0, z = 0, sort = Orbs.HP }, soras), 1, "the nearest")
	for i = 1, 4 do soras[i].nohp = true end
	check.eq(Orbs.taker({ x = 0, y = 0, z = 0, sort = Orbs.HP }, soras), 5)
end)

-- master task 7: Draw (item 405) adds 125 cm of horizontal reach per copy (EXE via Kairi); Master carries two
check.run("test_orbs_draw_reach", function()
	check.eq(Orbs.in_reach(120, 0, 0, 0), true); check.eq(Orbs.in_reach(121, 0, 0, 0), false)
	check.eq(Orbs.in_reach(370, 0, 0, 2), true, "120 + 2 x 125"); check.eq(Orbs.in_reach(371, 0, 0, 2), false)
	check.eq(Orbs.in_reach(370, 31, 0, 2), false, "the height reach is unchanged")
	local orb = { x = 0, y = 0, z = 0 }
	check.eq(Orbs.taker(orb, { { x = 300, y = 0, z = 0, draw = 2 } }), 1, "a Master in his own reach")
	check.eq(Orbs.taker(orb, { { x = 200, y = 0, z = 0 }, { x = 300, y = 0, z = 0, draw = 2 } }), 2, "the nearer one is out of his")
	check.eq(Orbs.taker(orb, { { x = 100, y = 0, z = 0 }, { x = 300, y = 0, z = 0, draw = 2 } }), 1, "nearest in its own reach")
end)
