-- Tests for core/trail.lua (FX plan task 4): the Keyblade ribbon (KH2's pppRyjDrawShipolyBone). Made-up poses only.
local check = require("lib.check")
local Trail = require("kh2sora.core.trail")
local Units = require("kh2sora.core.units")

local INNER, OUTER = Units.khcm_to_u(13.7), Units.khcm_to_u(78.1)
local W = { { 13, 23 } }
local DT = 1 / 60

local function v(x, y, z) return { x = x, y = y, z = z } end
local B0 = v(10, 20, 30)
-- a swing: the blade turns about +z at w rad/s
local function axis_at(t, w) return v(math.cos((w or 6) * t), math.sin((w or 6) * t), 0) end

local function same(a, b, eps, msg)
	check.near(a.x, b.x, eps, msg .. " x")
	check.near(a.y, b.y, eps, msg .. " y")
	check.near(a.z, b.z, eps, msg .. " z")
end

local function edge(base, axis, d) return v(base.x + axis.x * d, base.y + axis.y * d, base.z + axis.z * d) end

-- user 2026-12-16: no trail on Final Form's Keyblades in a jump: KH2's open window (stop -1 = to the motion's end) was never inside
check.run("trail_open_window", function()
	local r = Trail.new()
	for i = 0, 40 do
		Trail.update(r, "jump#1", i, B0, axis_at(i * DT), i * DT, { { 1, -1 } })
		check.eq(r.active, i >= 1, "frame " .. i)
	end
	check.eq(#Trail.strip(r, 16) > 10, true)
end)

-- updates every 1/60 s from gfr g0, n updates; returns the ribbon
local function run60(n, window, g0)
	local r = Trail.new()
	for i = 0, n - 1 do
		Trail.update(r, "a300#1", (g0 or 13) + i, B0, axis_at(i * DT), i * DT, window or W)
	end
	return r
end

check.run("trail_window_only", function()
	local r = Trail.new()
	Trail.update(r, "a300#1", 12, B0, axis_at(0), 0, W)
	check.eq(#Trail.strip(r, 8), 0, "before the window")
	check.eq(#Trail.samples(r), 0)
	Trail.update(r, "a300#1", 24, B0, axis_at(0.1), 0.2, W)
	check.eq(#Trail.strip(r, 8), 0, "after the window")
	-- KH2 runs a range while start <= frame < end (EXE): the start is in, the end is out
	local q = Trail.new()
	Trail.update(q, "a300#1", 13, B0, axis_at(0), 0, W)
	check.eq(#Trail.samples(q), 1, "13 is in")
	local p = Trail.new()
	Trail.update(p, "a300#1", 23, B0, axis_at(0), 0, W)
	check.eq(#Trail.samples(p), 0, "23 is out")
	-- the window is tested on the whole motion frame: 22.9 is still frame 22, 23.0 is past it
	local h = Trail.new()
	Trail.update(h, "a300#1", 22.9, B0, axis_at(0), 0, W)
	check.eq(#Trail.samples(h), 1, "22.9 is in")
	Trail.update(h, "a300#1", 23.0, B0, axis_at(0), 0.1 / 60, W)
	check.eq(#Trail.samples(h), 0, "23.0 is out")
	local g = Trail.new()
	Trail.update(g, "a300#1", 12.9, B0, axis_at(0), 0, W)
	check.eq(#Trail.samples(g), 0, "12.9 is out")
	-- no window list = no trail
	local e = Trail.new()
	Trail.update(e, "a300#1", 15, B0, axis_at(0), 0, nil)
	check.eq(#Trail.samples(e), 0, "nil window")
end)

check.run("trail_grows_from_nothing", function()
	local r = run60(1)
	check.eq(#Trail.samples(r), 1, "first update: the pre-filled ring trims to one sample")
	check.eq(#Trail.strip(r, 8), 0, "first update: zero-length strip")
	r = run60(2)
	check.eq(#Trail.samples(r), 2, "after 2 game frames of motion")
	check.eq(#Trail.strip(r, 8), 9, "segs + 1 points")
	-- a still blade stays at nothing through the first fill
	local s = Trail.new()
	for i = 0, 9 do Trail.update(s, "k", 13 + i, B0, v(1, 0, 0), i * DT, W) end
	check.eq(#Trail.samples(s), 1, "still blade")
	check.eq(#Trail.strip(s, 8), 0, "still blade strip")
end)

check.run("trail_commit_30hz", function()
	local r = Trail.new()
	for i = 0, 9 do
		local ax = axis_at(i * DT)
		Trail.update(r, "a300#1", 13 + i, B0, ax, i * DT, W)
		check.eq(r.commits, math.floor(i / 2), "commits after update " .. i)
		local st = Trail.strip(r, 4)
		if i > 0 then
			same(st[1].inner, edge(B0, ax, INNER), 1e-9, "newest inner " .. i)
			same(st[1].outer, edge(B0, ax, OUTER), 1e-9, "newest outer " .. i)
		end
		-- a commit holds the pose of the step frame (game frame 1, 3, 5, ...)
		if i >= 2 then
			local sm = Trail.samples(r)
			local last = 2 * math.floor(i / 2) - 1 -- newest committed step frame
			same(sm[2].outer, edge(B0, axis_at(last * DT), OUTER), 1e-9, "committed " .. i)
		end
	end
end)

check.run("trail_eight_samples", function()
	local r = Trail.new()
	local most = 0
	for i = 0, 60 do
		Trail.update(r, "k", i, B0, axis_at(i * DT, 3), i * DT, { { 0, 60 } })
		local n = #Trail.samples(r)
		if n > most then most = n end
		check.eq(n <= 8, true, "update " .. i .. " has " .. n)
	end
	check.eq(most, 8, "fills to 8")
end)

check.run("trail_alpha_by_position", function()
	local r = run60(9)
	local st = Trail.strip(r, 16)
	check.eq(#st, 17)
	check.eq(st[1].alpha, 1)
	check.eq(st[17].alpha, 0)
	check.eq(st[1].u, 0)
	check.eq(st[17].u, 1)
	for i = 2, 17 do
		check.eq(st[i].alpha < st[i - 1].alpha, true, "alpha falls at " .. i)
		check.eq(st[i].u > st[i - 1].u, true, "u grows at " .. i)
	end
	-- no width taper: on a rigid blade (base fixed, axis turning slowly) every cross-section keeps the blade's span
	local q = Trail.new()
	for i = 0, 8 do Trail.update(q, "k", 13 + i, B0, axis_at(i * DT, 0.5), i * DT, W) end
	local sq = Trail.strip(q, 16)
	for i = 1, 17 do
		local a, b = sq[i].inner, sq[i].outer
		local d = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
		check.near(d, OUTER - INNER, 0.01, "width at " .. i)
	end
	-- the oldest point is the oldest sample (spline ends on the samples)
	local sm = Trail.samples(r)
	same(st[17].outer, sm[#sm].outer, 1e-9, "oldest end")
end)

check.run("trail_gone_after_window", function()
	local r = run60(10) -- gfr 13..22
	check.eq(#Trail.strip(r, 8) > 0, true, "alive at the window's last frame")
	Trail.update(r, "a300#1", 22.5, B0, axis_at(9.5 * DT), 9.5 * DT, W)
	check.eq(#Trail.strip(r, 8) > 0, true, "still there within frame 22")
	Trail.update(r, "a300#1", 23, B0, axis_at(10 * DT), 10 * DT, W)
	check.eq(#Trail.strip(r, 8), 0, "gone past the end")
	-- a second window in the same motion is a new trail (grows from nothing again)
	local q = run60(10, { { 13, 23 }, { 23, 30 } })
	Trail.update(q, "a300#1", 23, B0, axis_at(1), 10 * DT, { { 13, 23 }, { 23, 30 } })
	check.eq(#Trail.samples(q), 1, "second window starts fresh, also right at the first one's end")
end)

check.run("trail_reset_on_new_motion", function()
	local r = run60(8)
	check.eq(#Trail.samples(r) > 1, true)
	Trail.update(r, "a300#2", 20, B0, axis_at(0.5), 8 * DT, W)
	check.eq(#Trail.samples(r), 1, "a new key starts from nothing")
	check.eq(#Trail.strip(r, 8), 0)
	check.eq(r.commits, 0)
end)

-- committed samples (ring slots 2..) of the same swing drawn at `rate` updates/s, recorded at the times j / per
local function committed_at(rate, per, w)
	local win = { { 0, 60 } }
	local r, got = Trail.new(), {}
	for i = 0, rate - 1 do
		local t = i / rate
		Trail.update(r, "k", t * 60, B0, axis_at(t, w), t, win)
		if (i * per) % rate == 0 then
			local sm, copy = Trail.samples(r), {}
			for j = 2, #sm do copy[j] = sm[j] end -- committed samples only (1 is the live head)
			copy.n = #sm
			got[i * per / rate] = copy
		end
	end
	return got
end

check.run("trail_frame_independent", function()
	-- an A300-speed swing (19 rad/s); 60 / 144 / 300 share the times j/12, 60 / 75 / 300 share j/15
	for _, set in ipairs({ { per = 12, rates = { 60, 144, 300 } }, { per = 15, rates = { 60, 75, 300 } } }) do
		local ref = committed_at(60, set.per, 19)
		for _, rate in ipairs(set.rates) do
			local got = committed_at(rate, set.per, 19)
			for j = 0, set.per - 1 do
				local a, b = ref[j], got[j]
				check.eq(b.n, a.n, rate .. " Hz count at " .. j)
				for k = 2, a.n do
					same(b[k].inner, a[k].inner, 0.5, rate .. " Hz inner " .. j .. "/" .. k)
					same(b[k].outer, a[k].outer, 0.5, rate .. " Hz outer " .. j .. "/" .. k)
				end
			end
		end
	end
end)

check.run("trail_gap_restarts", function()
	-- same key and window, then no update for 5 s: the trail grows from nothing again, no stale streak
	local win = { { 0, 1000 } }
	local r = Trail.new()
	for i = 0, 9 do Trail.update(r, "k", i, B0, axis_at(i * DT), i * DT, win) end
	check.eq(#Trail.samples(r) > 2, true)
	Trail.update(r, "k", 310, B0, axis_at(5), 5 + 10 * DT, win)
	check.eq(#Trail.samples(r), 1, "after a 5 s gap")
	check.eq(#Trail.strip(r, 8), 0, "no streak")
	check.eq(r.commits, 0)
	-- a 0.2 s hitch (12 game frames) is not a gap: the trail keeps its commits
	local h = Trail.new()
	for i = 0, 5 do Trail.update(h, "k", i, B0, axis_at(i * DT), i * DT, win) end
	local before = h.commits
	Trail.update(h, "k", 17, B0, axis_at(17 * DT), 17 * DT, win)
	check.eq(h.commits > before, true, "0.2 s hitch keeps the trail")
	-- 20 fps through the A300 window still draws a ribbon
	local l = Trail.new()
	local seen = false
	for i = 0, 3 do
		Trail.update(l, "a300#1", 13 + 3 * i, B0, axis_at(i / 20), i / 20, W)
		if #Trail.strip(l, 8) > 0 then seen = true end
	end
	check.eq(seen, true, "20 fps shows the trail")
	check.eq(#Trail.strip(l, 8) > 0, true, "20 fps: non-empty at gfr 22")
	-- a 2-frame step (30 fps) is not a gap
	local q = Trail.new()
	for i = 0, 6 do Trail.update(q, "k", 2 * i, B0, axis_at(2 * i * DT), 2 * i * DT, win) end
	check.eq(q.commits, 6, "30 fps keeps committing")
	check.eq(#Trail.samples(q), 8)
end)

check.run("trail_edges", function()
	local r = Trail.new()
	local ax = v(0, 0.6, 0.8)
	Trail.update(r, "k", 13, B0, ax, 0, W)
	local sm = Trail.samples(r)
	same(sm[1].inner, v(10, 20 + 0.6 * 13.7 / 2.54, 30 + 0.8 * 13.7 / 2.54), 1e-9, "inner")
	same(sm[1].outer, v(10, 20 + 0.6 * 78.1 / 2.54, 30 + 0.8 * 78.1 / 2.54), 1e-9, "outer")
	Trail.update(r, "k", 14, B0, v(1, 0, 0), DT, W)
	local st = Trail.strip(r, 2)
	same(st[1].inner, v(10 + INNER, 20, 30), 1e-9, "strip inner")
	same(st[1].outer, v(10 + OUTER, 20, 30), 1e-9, "strip outer")
end)

check.run("trail_params", function()
	local Params = require("kh2sora.core.params")
	check.eq(Params.trailSamples.value, 8)
	check.eq(Params.trailInner.value, 13.7)
	check.eq(Params.trailOuter.value, 78.1)
	for _, k in ipairs({ "trailSamples", "trailInner", "trailOuter" }) do
		check.eq(Params[k].src:match("^EXE") ~= nil or Params[k].src:match("^DATA") ~= nil, true, k .. " src")
	end
end)

-- keyblades task 8 (Review Focus 1): another Keyblade's span restarts the ribbon, its samples cap the ring
check.run("test_trail_span_change", function()
	local KK = { inner = 13.7, outer = 78.1, samples = 8 }
	local M0 = { inner = 27.4, outer = 133.2, samples = 6 }
	local r = Trail.new(KK)
	for i = 0, 9 do
		Trail.set_span(r, KK)
		Trail.update(r, "a300#1", 13 + i, B0, axis_at(i * DT), i * DT, { { 13, 60 } })
	end
	check.eq(#Trail.samples(r) > 4, true)
	Trail.set_span(r, M0)
	check.eq(r.active, false, "reset"); check.eq(#Trail.samples(r), 0)
	for i = 10, 40 do
		Trail.set_span(r, M0)
		Trail.update(r, "a300#1", 13 + i, B0, axis_at(i * DT), i * DT, { { 13, 60 } })
		local s = Trail.samples(r)
		if i == 10 then check.eq(#s, 1, "one new sample: no ribbon from the old blade") end
		check.eq(#s <= 6, true, "samples cap")
	end
	local s = Trail.samples(r)
	check.eq(#s, 6)
	same(s[1].inner, edge(B0, axis_at(40 * DT), Units.khcm_to_u(27.4)), 1e-9, "inner")
	same(s[1].outer, edge(B0, axis_at(40 * DT), Units.khcm_to_u(133.2)), 1e-9, "outer")
	Trail.set_span(r, { inner = 27.4, outer = 133.2, samples = 6 })
	check.eq(r.active, true, "an equal span: nothing")
	Trail.set_span(r, nil)
	check.eq(r.active, false)
end)

check.run("test_trail_default_span", function()
	local a, b = Trail.new(), Trail.new({ inner = 13.7, outer = 78.1, samples = 8 })
	for i = 0, 30 do
		Trail.set_span(a, nil)
		for _, r in ipairs({ a, b }) do Trail.update(r, "x", 13 + i, B0, axis_at(i * DT), i * DT, { { 13, 60 } }) end
	end
	local x, y = Trail.samples(a), Trail.samples(b)
	check.eq(#x, 8); check.eq(#y, 8)
	for i = 1, 8 do same(x[i].outer, y[i].outer, 0, "outer " .. i); same(x[i].inner, y[i].inner, 0, "inner " .. i) end
	same(x[1].outer, edge(B0, axis_at(30 * DT), OUTER), 1e-9, "Params")
end)

check.run("the window closes: KH2's trail plays out on the blade (EXE), its look step by step (2 GFR)", function()
	local W = { { 0, 11 } } -- its last frame is 10
	local function run(tail, upto, window2)
		local r = Trail.new()
		for g = 0, upto do Trail.update(r, g > 14 and "next" or "a", g, { x = g, y = 0, z = 0 }, { x = 0, y = 0, z = 1 }, g / 60, g > 14 and window2 or W, tail) end
		return r
	end
	local T = { { 9, 9, 9, 171 }, { 8, 8, 8, 102 }, { 7, 7, 7, 44 } }
	check.eq(run(nil, 11).active, false, "no tail known: gone at once, as before"); check.eq(run(T, 10).ended, nil)
	check.eq(Trail.look(run(T, 11), "loop", T), "loop", "its first frame after the end is still the loop's (as core/bossfxplay.lua ribbon_look)")
	for g, want in pairs({ [12] = 1, [13] = 1, [14] = 2, [15] = 2, [16] = 3, [17] = 3 }) do
		local r = run(T, g); check.eq(r.active, true, "GFR " .. g); check.eq(Trail.look(r, "loop", T), T[want], "GFR " .. g)
	end
	check.eq(run(T, 18).active, false)
	check.eq(Trail.look(run(T, 10), "loop", T), "loop")
	local a, b = run(T, 13), run(T, 14)
	check.eq(Trail.samples(b)[1].inner.x - Trail.samples(a)[1].inner.x > 0, true, "it still follows the blade")
	local n = run(T, 16, { { 15, 20 } }); check.eq(n.ended, nil, "a new window: a new ribbon"); check.eq(n.key, "next")
end)
