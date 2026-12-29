-- core/bossribbon.lua (plan 5 Task 5, ribbons): a boss's Keyblade ribbon between two points of his live bones, over
-- core/trail.lua. Made-up numbers.
local check = require("lib.check")
local R = require("kh2sora.core.bossribbon")
local Play = require("kh2sora.core.bossfxplay")
local K = require("kh2sora.core.units").KHCM_PER_UNIT

local ROW = { samples = 4, segs = 8, a = { bone = 96, x = -K, y = 0, z = 0 }, b = { bone = 96, x = -5 * K, y = 2 * K, z = 3 * K } }
local BASIS = { x = { x = 0, y = 1, z = 0 }, y = { x = 0, y = 0, z = 1 }, z = { x = 1, y = 0, z = 0 } }
local function P(x, y, z) return { x = x, y = y, z = z } end
local function row(v, i) local o = (i - 1) * 9 return v[o + 1], v[o + 2], v[o + 3], v[o + 4], v[o + 5], v[o + 6], v[o + 7], v[o + 8], v[o + 9] end

check.run("a point of a row in the bone's own axes, not turned over (EXE)", function()
	local a = R.point(ROW.b, P(100, 0, 0), BASIS)
	check.near(a.x, 103, 1e-9); check.near(a.y, -5, 1e-9); check.near(a.z, 2, 1e-9)
	a = R.point(ROW.b, P(0, 0, 0), { x = P(1, 2, 3), y = P(10, 20, 30), z = P(100, 200, 300) }) -- (every part of it counts)
	check.near(a.x, 315, 1e-9); check.near(a.y, 630, 1e-9); check.near(a.z, 945, 1e-9)
end)

check.run("it grows from nothing behind the blade: its newest end is on the two points every frame", function()
	local rb = R.new(ROW)
	R.step(rb, 1, P(0, 0, 0), P(0, 0, 10), 0)
	check.eq(#R.quads(rb, { 1, 2, 3 }, 1), 0, "one pose: nothing yet")
	for g = 2, 12 do R.step(rb, g, P(g, 0, 0), P(g, 0, 10), 0) end
	local v = R.quads(rb, { 1, 2, 3 }, 1)
	check.eq(#v, 8 * 4 * 9, "8 segments")
	local x, y, z, u, tv, r, g, b, a = row(v, 1)
	check.near(x, 12, 1e-6); check.near(z, 0, 1e-6); check.near(u, 16 / 4096, 1e-9); check.near(tv, 4080 / 4096, 1e-9, "inner edge (EXE)")
	check.eq(r, 1); check.eq(g, 2); check.eq(b, 3); check.eq(a, 255); check.eq(y, 0)
	x, y, z, u, tv = row(v, 2); check.near(z, 10, 1e-6); check.near(tv, 16 / 4096, 1e-9, "the tip's edge")
	x, y, z, u, tv, r, g, b, a = row(v, 8 * 4); check.eq(a, 0, "the old end"); check.eq(x < 12 and x >= 12 - 8, true, "4 samples of 2 GFR")
	v = R.quads(rb, { 1, 2, 3 }, 0.5); local _, _, _, _, _, _, _, _, half = row(v, 1); check.eq(half, 128)
end)

check.run("a cut (warp, snap) starts it again: no quad spans the jump", function()
	local rb = R.new(ROW)
	for g = 1, 12 do R.step(rb, g, P(g, 0, 0), P(g, 0, 10), 0) end
	for g = 13, 20 do
		R.step(rb, g, P(1000 + g, 0, 0), P(1000 + g, 0, 10), 55)
		local v = R.quads(rb, { 1, 1, 1 }, 1)
		for i = 1, #v, 9 do check.eq(v[i] >= 1012, true, "GFR " .. g .. " x " .. v[i]) end
	end
	check.eq(#R.quads(rb, { 1, 1, 1 }, 1) > 0, true, "and grows there")
end)

check.run("its clock is the effect's age: in the freeze nothing moves on, in the slow part a tenth", function()
	local rb = R.new(ROW)
	for g = 1, 12 do R.step(rb, g, P(g, 0, 0), P(g, 0, 10), 0) end
	local before = {}
	for i, x in ipairs(R.quads(rb, { 1, 1, 1 }, 1)) do before[i] = x end -- (its table is filled again)
	for _ = 1, 200 do R.step(rb, 12, P(12, 0, 0), P(12, 0, 10), 0) end
	local after = R.quads(rb, { 1, 1, 1 }, 1)
	R.step(rb, 11.9999, P(12, 0, 0), P(12, 0, 10), 0); check.eq(#R.quads(rb, { 1, 1, 1 }, 1), #before, "a hair back in time is no restart")
	check.eq(#after, #before); for i = 1, #after do check.near(after[i], before[i], 1e-9) end
end)

-- one element, several ribbons one after the other (row.on, row.look)
local PIECES = { samples = 4, segs = 8, on = { { 5, 12 }, { 21, 30 } }, look = { { 5, 10, 20, 30, 254 }, { 9, 40, 50, 60, 127 }, { 21, 10, 20, 30, 254 } } }
check.run("pieces: nothing outside a window, and each one grows from nothing, also when the time between was not drawn", function()
	local rb = R.new(PIECES)
	local function at(g) R.step(rb, g, P(g, 0, 0), P(g, 0, 10), 0) return R.quads(rb, { 1, 1, 1 }, 1) end
	for g = 1, 5 do check.eq(#at(g), 0, "GFR " .. g) end
	check.eq(#at(6) > 0, true); for g = 7, 12 do at(g) end
	check.eq(#at(12.9) > 0, true, "the last frame to its end"); check.eq(#at(13), 0)
	for g = 14, 21 do check.eq(#at(g), 0, "GFR " .. g) end
	local v = at(22); check.eq(#v > 0, true)
	for i = 1, #v, 9 do check.eq(v[i] >= 21, true, "nothing of the first piece") end
	rb = R.new(PIECES)
	for g = 5, 12 do at(g) end
	check.eq(#at(21), 0, "a new piece starts anew")
end)

check.run("pieces: the colour and the strength of the frame, times the effect's own", function()
	local rb = R.new(PIECES)
	local inst = { t0 = 0, row = { total = 100 } }
	local function head(g, alpha) R.step(rb, g, P(g, 0, 0), P(g, 0, 10), 0) local c, s = Play.ribbon_look(inst, g / 60, nil, PIECES) local v = R.quads(rb, c, s * alpha) return { select(6, row(v, 1)) } end
	head(5, 1)
	local function is(t, r, g, b, a) check.eq(t[1], r); check.eq(t[2], g); check.eq(t[3], b); check.eq(t[4], a) end
	is(head(7, 1), 10, 20, 30, 254); is(head(8.9, 0.5), 10, 20, 30, 127); is(head(9, 1), 40, 50, 60, 127); is(head(12, 1), 40, 50, 60, 127)
end)

check.run("a strength over full is cut at the corner, not before the ribbon's own fade: the first half of it is full", function()
	local rb = R.new({ samples = 9, segs = 8 })
	for g = 1, 40 do R.step(rb, g, P(g, 0, 0), P(g, 0, 10), 0) end
	local v, a = R.quads(rb, { 1, 2, 3 }, 2), {}
	for i = 1, #v / 36 do a[i] = select(9, row(v, 4 * i - 3)) end
	for i, want in ipairs({ 255, 255, 255, 255, 255, 191, 128, 64 }) do check.eq(a[i], want, "part " .. i) end
end)

check.run("a ribbon that is there for a part of its effect only (row.on, GFR): none before and after, it starts new each time", function()
	local R = BossRibbon or require("kh2sora.core.bossribbon")
	local row = { samples = 8, segs = 16, color = { 1, 1, 1 }, on = { { 10, 20 }, { 30, 99999 } } }
	local rb = R.new(row)
	local function at(i) R.step(rb, i, { x = 10 * i, y = 0, z = 0 }, { x = 10 * i, y = 0, z = 10 }, 0) return R.quads(rb, row.color, 1) end
	local function far(v) local m = math.huge for i = 1, #v, 9 do m = math.min(m, v[i]) end return m end
	for i = 0, 9 do check.eq(#at(i), 0, "before " .. i) end
	for i = 10, 13 do at(i) end
	check.eq(#at(14) > 0, true); check.eq(far(at(14)) >= 100, true, "not from where the effect began")
	for i = 15, 20 do at(i) end
	check.eq(#at(20) > 0, true); check.eq(#at(21), 0)
	for i = 22, 33 do at(i) end
	check.eq(#at(34) > 0, true); check.eq(far(at(34)) >= 300, true)
end)

-- the freezes in the Roxas fight: a ribbon made about 90 KB of new tables every drawn frame
check.run("a drawn ribbon makes next to no garbage, and is the same as one made from new tables", function()
	local Trail = require("kh2sora.core.trail")
	local FxPick = require("kh2sora.core.fxpick")
	local R = BossRibbon or require("kh2sora.core.bossribbon")
	local row = { samples = 8, segs = 64, color = { 254, 240, 200 } }
	local rb = R.new(row)
	local function at(i) return { x = math.sin(i / 9) * 60, y = math.cos(i / 9) * 60, z = i % 50 }, { x = math.sin(i / 9) * 90, y = math.cos(i / 9) * 90, z = 20 + i % 50 } end
	for i = 0, 40 do local a, b = at(i) R.step(rb, i, a, b, 0) end
	local v = R.quads(rb, row.color, 0.7)
	check.eq(#v, 64 * 4 * 9)
	-- by hand, out of fresh tables
	local st, k = Trail.strip(rb.trail, 64), 0
	for i = 1, 64 do
		for _, c in ipairs({ { st[i], "inner", 4080 }, { st[i], "outer", 16 }, { st[i + 1], "outer", 16 }, { st[i + 1], "inner", 4080 } }) do
			local p = c[1][c[2]]
			local want = { p.x, p.y, p.z, 16 / 4096 + c[1].u * (4064 / 4096), c[3] / 4096, 254, 240, 200, math.floor(c[1].alpha * 0.7 * 255 + 0.5) }
			for j = 1, 9 do check.eq(v[k + j], want[j]) end
			k = k + 9
		end
	end
	local pq, buf = FxPick.trail_quads(Trail.strip(rb.trail, 64), row.color), {}
	local pr = FxPick.trail_quads(Trail.strip(rb.trail, 64, {}), row.color, buf)
	check.eq(pr, buf); check.eq(#pr, #pq); for i = 1, #pq do check.eq(pr[i], pq[i]) end
	check.eq(#FxPick.trail_quads(Trail.strip(rb.trail, 5, {}), row.color, buf), 5 * 36, "a shorter one after a longer one")
	collectgarbage() collectgarbage("stop")
	local n = collectgarbage("count")
	for _ = 1, 100 do R.quads(rb, row.color, 1) end
	n = collectgarbage("count") - n
	collectgarbage("restart")
	check.eq(n < 400, true, ("%.1f KB a frame"):format(n / 100))
end)
