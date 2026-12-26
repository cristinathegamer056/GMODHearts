-- core/towntram.lua: where the tram is, when it stops and goes, whom it takes along, whom it puts aside. A made-up way (a ring); the speeds and circles are the script's, in the
-- file under test, and are asked for here by their names or by what they do.
local check = require("lib.check")
local Tram = require("kh2sora.core.towntram")
local CM, R, N = 1 / 2.54, 1000, 360

local function ring(z) -- against the clock, a row a degree
	local t = { step = 2 * math.pi * R / N, way = {}, lo = { -230, -50, -4 }, hi = { 70, 50, 156 } }
	for i = 0, N - 1 do
		local a = math.rad(i)
		for _, v in ipairs({ R * math.cos(a), R * math.sin(a), z or 6, (i + 90 + 180) % 360 - 180 }) do t.way[#t.way + 1] = v end
	end
	return t
end
local T = ring()
local ROUND = N * T.step
local function pose(deg) return Tram.pose(T, deg * T.step) end
local function at(p, ahead, left, up) return { p[1] + p.c * ahead - p.s * left, p[2] + p.s * ahead + p.c * left, p[3] + T.lo[3] + (up or 0) } end -- a place beside it, over its ground
local function empty() return { people = {}, others = {}, ridden = false, unseen = false } end

check.run("the place on the way: between two rows, over the seam, any number of rounds", function()
	local p = pose(90.5)
	check.near(p[1], R * math.cos(math.rad(90.5)), 0.05) check.near(p[2], R, 0.1) check.near(p.yaw, -179.5, 1e-6)
	local a, b = pose(359.5), Tram.pose(T, -0.5 * T.step + 3 * ROUND)
	for i = 1, 3 do check.near(a[i], b[i], 1e-6) end
	check.near(a.yaw, 89.5, 1e-6) check.near(b.yaw, 89.5, 1e-6)
	check.near(a.c, math.cos(math.rad(89.5)), 1e-9)
end)

check.run("a stretch: a new speed is reached softly, as KH2 adds it up step by step; then it drives on evenly", function()
	local g = { t0 = 10, s0 = 500, v0 = 0, v1 = Tram.SLOW }
	local v, way = 0, 0
	for k = 1, 60 do
		v = v * Tram.EASE + Tram.SLOW * (1 - Tram.EASE)
		way = way + v * Tram.EVERY
		local s = Tram.at(T, g, 10 + k * Tram.EVERY / 60)
		check.near(s, 500 + way, 1e-6, "step " .. k)
	end
	local s1, v1 = Tram.at(T, g, 20) local s2 = Tram.at(T, g, 21)
	check.near(s2 - s1, Tram.SLOW * 60, 1e-3) check.near(v1, Tram.SLOW, 1e-9)
	local last = 0
	for i = 1, 200 do local s = Tram.at(T, g, 10 + i / 200) check.eq(s >= last, true) last = s end
end)

check.run("before a stretch counts the one before it holds; without one it had come at v0", function()
	local was = { t0 = 0, s0 = 0, v0 = 1, v1 = 1 }
	local g = { t0 = 10, s0 = 600, v0 = 0, v1 = 0 }
	check.near((Tram.at(T, g, 9, was)), 540, 1e-9) check.eq((Tram.at(T, g, 9)), 600) check.eq((Tram.at(T, g, 12, was)), 600)
	check.near((Tram.at(T, { t0 = 10, s0 = 600, v0 = 2, v1 = 1 }, 9)), 480, 1e-9)
end)

-- the server's side, a tick at a time ; sees(time, pose) -> what is there
local function run(seconds, lead, sees, g, b)
	g, b = g or { t0 = 0, s0 = 0, v0 = Tram.SLOW, v1 = Tram.SLOW }, b or Tram.brain()
	local said, was, t0 = {}, nil, b.now or 0
	for k = 1, math.floor(seconds * 64 + 0.5) do
		local now = t0 + k / 64
		b.now = now
		local new = Tram.think(T, b, g, now, lead, sees(now, Tram.pose(T, (Tram.at(T, g, now, was)))))
		if new then
			check.near(new.t0, now + lead, 1e-9)
			local s, v = Tram.at(T, g, new.t0, was)
			check.near((new.s0 - s + ROUND / 2) % ROUND - ROUND / 2, 0, 1e-6, "no jump") -- (a new stretch goes on where the old one is)
			check.near(new.v0, v, 1e-9)
			said[#said + 1], was, g = new, g, new
		end
	end
	return said, g, b
end

check.run("nobody near: nothing is ever said, it drives round", function()
	local said = run(100, 0.2, empty)
	check.eq(#said, 0)
end)

check.run("somebody before it: it stops at once, waits as long as he stands there and 20 GFR more, then goes on softly", function()
	for _, lead in ipairs({ 0, 0.2 }) do
		local spot, left = at(pose(60), 0, 0), nil
		local function sees(now)
			local s = empty()
			if not left or now < left then s.people[1] = spot end
			return s
		end
		local said, g, b = run(20, lead, sees)
		check.eq(#said, 1) check.eq(said[1].v1, 0)
		check.near((Tram.at(T, said[1], said[1].t0 - 0.1)), said[1].s0 - 6 * Tram.SLOW, 1e-6, "who did not hear the word before: it had come at its speed") check.eq((Tram.at(T, said[1], said[1].t0 + 9)), said[1].s0, "dead at once")
		local far = 60 * T.step - said[1].s0
		check.eq(far > 380 * CM and far < 640 * CM, true, "it stops " .. far .. " u before him: its nose is 212 cm ahead of its place")
		left = 25
		local more = run(10, lead, sees, g, b)
		check.eq(#more, 1) check.eq(more[1].v0, 0) check.eq(more[1].v1, Tram.SLOW)
		check.near(more[1].t0 - lead - 25, Tram.AFTER / 60, 3 / 64)
	end
end)

check.run("who it does not stop for: beside it, behind it, on its roof, far over or under it", function()
	for name, q in pairs({ beside = { 0, 100 }, behind = { -300, 0 }, roof = { 100, 0, 158 }, under = { 150, 0, -60 }, ahead = { 260, 0 } }) do
		local said = run(0.1, 0, function(_, p) local s = empty() s.people[1] = at(p, q[1], q[2], q[3]) return s end)
		check.eq(#said, 0, name)
	end
	for name, q in pairs({ near = { 120, 0 }, side = { 120, 80 }, far = { 240, 0 }, jumping = { 120, 0, 100 } }) do
		local said = run(0.1, 0, function(_, p) local s = empty() s.people[1] = at(p, q[1], q[2], q[3]) return s end)
		check.eq(#said, 1, name)
	end
end)

check.run("others: only right before it, on the ground", function()
	local function one(q) return #run(0.1, 0, function(_, p) local s = empty() s.others[1] = at(p, q[1], q[2], q[3]) return s end) end
	check.eq(one({ 120, 0 }), 1) check.eq(one({ 120, 0, 40 }), 0) check.eq(one({ 100, 70 }), 0) check.eq(one({ 230, 0 }), 0)
end)

check.run("somebody rides, or nobody sees it: it hurries, and slows down again", function()
	for _, k in ipairs({ "ridden", "unseen" }) do
		local on = true
		local function sees() local s = empty() s[k] = on return s end
		local said, g, b = run(5, 0.2, sees)
		check.eq(#said, 1) check.eq(said[1].v1, Tram.FAST) check.near(said[1].v0, Tram.SLOW, 1e-9)
		on = false
		said = run(5, 0.2, sees, g, b)
		check.eq(#said, 1) check.eq(said[1].v1, Tram.SLOW) check.near(said[1].v0, Tram.FAST, 1e-3)
	end
end)

check.run("the engine keeps the numbers of a stretch in 32 bits: no new word because of that", function()
	local ffi = require("ffi")
	local function small(v) return tonumber(ffi.new("float", v)) end
	local said = run(5, 0.2, function() local s = empty() s.unseen = true return s end, { t0 = 0, s0 = 0, v0 = small(Tram.FAST), v1 = small(Tram.FAST) })
	check.eq(#said, 0)
end)

check.run("who jumps off ahead of it stops it, also from high over its nose", function()
	local function off(left) return #run(0.1, 0, function(_, p) local s = empty() s.people[1] = at(p, 100, 0, 150) s.people[1].left = left return s end) end
	check.eq(off(true), 1) check.eq(off(false), 0)
end)

check.run("who jumps off ahead of it in the moment before the last word counts stops it all the same, as soon as it can", function()
	local when, last = 0, nil
	local function sees(now, p)
		local s = empty()
		when = when + 1
		s.ridden = when <= 5
		if when == 6 then s.people[1] = at(p, 100, 0, 150) s.people[1].left = true end
		return s
	end
	local said = run(1, 0.2, sees)
	check.eq(said[1].v1, Tram.FAST, "he rode: it was to hurry")
	check.eq(said[2] and said[2].v1, 0) check.near(said[2].t0 - said[1].t0, 0.2, 2 / 64)
end)

check.run("carried: he stays on his place of its roof and turns with it, round and round", function()
	local q = at(pose(10), -80, 20, 160)
	local x, y, z, turned = q[1], q[2], q[3], 0
	for i = 1, 400 do
		local a, b, turn = pose(9.5 + i * 0.5), pose(10 + i * 0.5), nil
		x, y, z, turn = Tram.carry(a, b, x, y, z)
		turned = turned + turn
	end
	local p = pose(210)
	local w = at(p, -80, 20, 160)
	check.near(x, w[1], 0.01) check.near(y, w[2], 0.01) check.near(z, w[3], 0.01) check.near(turned, 200, 1e-6)
	check.eq(Tram.above(T, p, x, y, z, 10), true)
	check.eq(Tram.above(T, p, x, y, z + 60, 10), false)
	local o = at(p, 100, 0, 160)
	check.eq(Tram.above(T, p, o[1], o[2], o[3], 10), false)
end)

check.run("in its way: out to the nearest side, by no more than it needs; on the roof and beside it nothing", function()
	for deg = 0, 350, 7 do
		local p = pose(deg)
		for _, c in ipairs({ { -80, 45, 0, 1 }, { -80, -30, 0, -1 }, { 65, 5, 1, 0 }, { -225, 0, -1, 0 } }) do
			local q = at(p, c[1], c[2], 0)
			local dx, dy = Tram.out(T, p, q[1], q[2], q[3], 16, 72)
			local ahead, left = p.c * dx + p.s * dy, p.c * dy - p.s * dx
			check.eq(c[3] == 0 and math.abs(ahead) < 1e-6 or ahead * c[3] > 0, true) check.eq(c[4] == 0 and math.abs(left) < 1e-6 or left * c[4] > 0, true)
			check.eq(Tram.out(T, p, q[1] + dx, q[2] + dy, q[3], 16, 72), nil)
			check.eq(math.sqrt(dx * dx + dy * dy) < 60, true)
		end
		local roof, side = at(p, 0, 0, 160), at(p, 0, 80, 0)
		check.eq(Tram.out(T, p, roof[1], roof[2], roof[3], 16, 72), nil) check.eq(Tram.out(T, p, side[1], side[2], side[3], 16, 72), nil)
	end
end)

check.run("seen: before one's eyes and close by, not behind one's back", function()
	local p = pose(0)
	check.eq(Tram.seen(p, p[1] - 1500, p[2], 70, 1, 0, 0), true) check.eq(Tram.seen(p, p[1] - 1500, p[2], 70, -1, 0, 0), false)
	check.eq(Tram.seen(p, p[1] - 300, p[2], 70, -1, 0, 0), true) check.eq(Tram.seen(p, p[1] - 1500, p[2], 70, 0.7, 0.71, 0), true)
end)

check.run("a table that is not whole is told", function()
	check.eq(Tram.check(T), true)
	local function bad(f) local t = ring() f(t) return Tram.check(t) end
	for _, f in ipairs({ function(t) t.way = nil end, function(t) t.way[7] = 0 / 0 end, function(t) t.way[7] = "1" end, function(t) t.way[#t.way] = nil end, function(t) t.step = 0 end, function(t) t.hi = { 1, 2 } end,
		function(t) t.hi[3] = t.lo[3] end, function(t) t.lo = nil end, function(t) t.way = { 1, 2, 3, 4 } end }) do check.eq((bad(f)), nil) end
	check.eq((Tram.check(nil)), nil)
end)
