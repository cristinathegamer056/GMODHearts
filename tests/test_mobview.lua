-- core/mobview.lua: many Heartless and Nobodies on one screen: whose effects are drawn, how often a far one's place is sent (with core/bossclock.lua as the
-- server and a client use it), who has a shadow. Made-up places.
local check = require("lib.check")
local garbage = require("lib.garbage")
local MobView, BC = require("kh2sora.core.mobview"), require("kh2sora.core.bossclock")

local function row(id, x, y, keep) return { id = id, x = x, y = y, z = 0, keep = keep } end
local EYE, FWD = { x = 0, y = 0, z = 0 }, { x = 1, y = 0, z = 0 }
local function ids(l) local t = {}; for i, r in ipairs(l) do t[i] = r.id end; table.sort(t); return table.concat(t, ",") end

check.run("rate: to 15 m every KH2 frame, to 30 m every second, farther every fourth", function()
	check.eq(MobView.rate(0), 1); check.eq(MobView.rate(1500), 1); check.eq(MobView.rate(1501), 2); check.eq(MobView.rate(3000), 2)
	check.eq(MobView.rate(3001), 4); check.eq(MobView.rate(math.huge), 4)
end)

check.run("pick: those in front come first, the nearest first, n at most", function()
	local rows = { row(1, 900, 0), row(2, -300, 0), row(3, 500, 0), row(4, 700, 100), row(5, -200, 0) }
	check.eq(ids(MobView.pick(rows, EYE, FWD, 2)), "3,4")
	check.eq(ids(MobView.pick(rows, EYE, FWD, 4)), "1,3,4,5", "then those behind, the nearest first")
	check.eq(ids(MobView.pick(rows, EYE, FWD, 9)), "1,2,3,4,5"); check.eq(#MobView.pick(rows, EYE, FWD, 0), 0)
end)

check.run("pick: one that is hit now, or holds somebody, is never left out", function()
	local rows = { row(1, 100, 0), row(2, 200, 0), row(3, -900, 0, true), row(4, 4000, 0, true) }
	check.eq(ids(MobView.pick(rows, EYE, FWD, 3)), "1,3,4"); check.eq(ids(MobView.pick(rows, EYE, FWD, 1)), "3,4", "even over the limit")
end)

check.run("pick: two that are about as far do not take turns", function()
	local a, b = row(1, 500, 0), row(2, 510, 0)
	check.eq(ids(MobView.pick({ a, b }, EYE, FWD, 1)), "1")
	a.x = 520; check.eq(ids(MobView.pick({ a, b }, EYE, FWD, 1)), "1", "a little farther now: it stays")
	a.x = 800; check.eq(ids(MobView.pick({ a, b }, EYE, FWD, 1)), "2")
end)

check.run("pick: 60 rows without garbage", function()
	local rows, out = {}, {}
	for i = 1, 60 do rows[i] = row(i, 900 * math.cos(i), 900 * math.sin(i * 7), i % 20 == 0) end
	local k = 0
	local kb = garbage(function()
		k = k + 1
		for i = 1, 60 do rows[i].x = 900 * math.cos(i + k) end
		MobView.pick(rows, EYE, FWD, 24, out)
	end)
	check.eq(#out, 24); check.eq(kb < 0.05, true, kb .. " KB a picture")
end)

check.run("shadows: KH2 gives the Shadow and the Neoshadow none, Dusk and Soldier have one", function()
	check.eq(MobView.shadow("shadow"), false); check.eq(MobView.shadow("neoshadow"), false)
	check.eq(MobView.shadow("dusk"), true); check.eq(MobView.shadow("soldier"), true); check.eq(MobView.shadow("roxas"), true); check.eq(MobView.shadow(""), true)
end)

-- ---------------------------------------------------------------- places at mixed rates
-- One enemy on the server, one client. walk(g) -> x; dist(g) -> its nearest player (cm). naive = the step just set. -> the farthest it was ever drawn back, the
-- steps it had, the client's clock
local RATE = 1 / 30 -- a snapshot
local function play(frames, walk, dist, naive, lost)
	local s, v, h, c = BC.sender(), MobView.track(), BC.history(), BC.clock()
	local ring, wire, back, last, steps, lag, snap = {}, nil, 0, nil, {}, 0, 0
	for g = 1, frames do
		local t, x = 10 + g / 60, walk(g)
		MobView.placed(v, x, 0, 0, 0)
		s.step = naive and MobView.rate(dist(g)) or MobView.step(v, MobView.rate(dist(g)))
		steps[s.step] = (steps[s.step] or 0) + 1
		if BC.due(s, false) then
			local n, i = BC.put(s, t)
			ring[i] = { x, BC.pack(0, false, false) }
			wire = { n = n, t0 = s.t0, ps = BC.pstep(s) or 0 }
		end
		if t >= snap then
			snap = t + RATE - 1e-6
			if not (lost and lost(g)) then
				lag = BC.lag(wire.ps % 8)
				BC.take(h, wire.n, wire.t0, function(i) return ring[i][1], 0, 0, ring[i][2] end, wire.ps % 8, math.floor(wire.ps / 8))
			end
		end
		for sub = 0, 1 do -- 120 pictures a second
			local now = t + sub / 120
			local r = BC.step(c, now, h[#h] and h[#h].t, BC.base(1 / 60, 30, false), 1 / 60)
			local at = BC.at(h, r - lag)
			if at then
				if last then back = math.max(back, last - at) end
				last = at
			end
		end
	end
	return back, steps, c
end
-- away to 45 m and back, resting now and then as an enemy does
local function trip(frames)
	local x, xs, d = 0, {}, {}
	for g = 1, frames do
		if g % 240 > 60 then x = x + 4 end
		xs[g], d[g] = x, 1000 + 3500 * math.sin(math.pi * g / frames)
	end
	return function(g) return xs[g] end, function(g) return d[g] end
end

check.run("places at mixed rates never run backwards; a step changed in the middle of a walk does", function()
	local walk, dist = trip(2400)
	local back, steps = play(2400, walk, dist)
	check.eq(back < 1e-6, true, "drawn back by " .. back)
	check.eq((steps[2] or 0) > 200 and (steps[4] or 0) > 400, true, "it was sent less often: " .. (steps[2] or 0) .. " / " .. (steps[4] or 0))
	local bad = play(2400, walk, function(g) return g % 240 > 120 and 4000 or 1000 end, true)
	check.eq(bad > 3, true, "the test sees it: " .. bad)
	back = play(2400, walk, dist, false, function(g) return g % 7 < 3 end)
	check.eq(back < 1e-6, true, "snapshots lost: " .. back)
end)

check.run("nearer: at once when it must be, else step by step", function()
	local v = MobView.track()
	check.eq(MobView.step(v, 4), 4, "nobody has seen it yet")
	check.eq(MobView.step(v, 1, true), 1, "hit")
	v = MobView.track(); MobView.step(v, 4)
	check.eq(MobView.step(v, 1), 4)
	local seen = {}
	for g = 1, 40 do MobView.placed(v, g, 0, 0, 0); seen[g] = MobView.step(v, 1) end
	check.eq(seen[1], 4); check.eq(seen[MobView.STILL], 2); check.eq(seen[2 * MobView.STILL], 1)
	for g = 1, 100 do MobView.placed(v, g * 3, 0, 0, 0); check.eq(MobView.step(v, 4), 1, "it walks: not now") end
	for g = 1, 100 do MobView.placed(v, 300, 0, 0, g * 3); check.eq(MobView.step(v, 4), 1, "it turns: not now") end
	for _ = 1, MobView.STILL + 1 do MobView.placed(v, 300, 0, 0, 300) end
	check.eq(MobView.step(v, 4), 4)
end)

check.run("every fourth place alone is a slow line for the client's clock; one that comes in every frame keeps it", function()
	local function run(keeper)
		local far, near, c = { s = BC.sender(), step = 4 }, { s = BC.sender(), step = 1 }, BC.clock()
		local got, sent, snap
		for g = 1, 600 do
			local t = 10 + g / 60
			for _, m in ipairs(keeper and { far, near } or { far }) do
				m.s.step = m.step
				if BC.due(m.s, false) then sent = t end
			end
			if g % 2 == 0 then got = sent end
			BC.step(c, t, got, BC.base(1 / 60, 30, false), 1 / 60)
		end
		return c.delay
	end
	local base = BC.base(1 / 60, 30, false)
	check.near(run(true), base, 1e-3); check.eq(run(false) > base + 0.03, true, "without: " .. run(false))
end)
