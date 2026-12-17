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

check.run("test_orbs_over_max", function()
	check.eq(Orbs.over(0, 4), 0, "room")
	check.eq(Orbs.over(60, 4), 0, "exactly 64")
	check.eq(Orbs.over(63, 4), 3, "3 oldest go")
	check.eq(Orbs.over(64, 100), 100, "more than max at once: every old one, and the extra new ones")
end)

check.run("test_orbs_fall", function()
	local dy, vz = Orbs.fall(12, 1)
	check.eq(vz < 12 and vz > 11, true, "gravity slows the rise")
	check.eq(dy > 11 and dy < 12, true, "rise this GFR")
	local _, v2 = Orbs.fall(-16, 1)
	check.eq(v2, -16, "capped at fallMax")
end)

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
