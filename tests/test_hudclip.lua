-- Tests for core/hudclip.lua (HUD H1 task 7): convex polygon clipping with u / v, for KH2's ring path clip and the
-- Drive SECTOR_MASK (GMod's surface has no per-pixel clip).
local check = require("lib.check")
local HudClip = require("kh2sora.core.hudclip")

local function near(a, b, msg) check.near(a, b, 1e-6, msg or tostring(b)) end
local function sq(x0, y0, x1, y1) return HudClip.rect(x0, y0, x1, y1, 0, 0, 1, 1) end
local function sum(polys)
	local a = 0
	for _, p in ipairs(polys) do a = a + HudClip.area(p) end
	return a
end

check.run("test_hudclip_rect_and_area", function()
	local p = sq(0, 0, 2, 1)
	check.eq(#p, 4, "4 corners"); near(HudClip.area(p), 2)
	near(HudClip.area(sq(2, 1, 0, 0)), 2, "a mirrored rect has the same area")
end)

check.run("test_hudclip_half", function()
	local p = HudClip.half(sq(0, 0, 1, 1), 1, 0, -0.5) -- keep x >= 0.5
	near(HudClip.area(p), 0.5)
	local umin = 1
	for _, v in ipairs(p) do umin = math.min(umin, v.u) end
	near(umin, 0.5, "u interpolated on the cut")
	check.eq(#HudClip.half(sq(0, 0, 1, 1), 1, 0, -2), 0, "all gone")
	near(HudClip.area(HudClip.half(sq(0, 0, 1, 1), 1, 0, 5)), 1, "all kept")
end)

check.run("test_hudclip_wedge", function()
	near(HudClip.area(HudClip.wedge(sq(0, 0, 1, 1), 0, math.pi / 4)), 0.5, "half the unit square")
	near(HudClip.area(HudClip.wedge(sq(-1, -1, 0, 0), math.pi, 1.5 * math.pi)), 1, "the whole TL quadrant")
end)

check.run("test_hudclip_ring_part", function() -- path from 9 o'clock (angle pi) clockwise on a y-down screen
	local tl = sq(-1, -1, 0, 0)
	near(HudClip.area(HudClip.ring_part(tl, 0.25 * math.pi)), 0.5, "first eighth of the turn: half of TL")
	check.eq(HudClip.ring_part(sq(0, -1, 1, 0), 0.25 * math.pi), nil, "TR not reached yet")
	near(HudClip.area(HudClip.ring_part(sq(0, 0, 1, 1), 1.5 * math.pi)), 1, "full ring: BR whole")
	check.eq(HudClip.ring_part(sq(-1, 0, 0, 1), 1.5 * math.pi), nil, "BL is the bar's corner, never ring")
end)

check.run("test_hudclip_outside_rect", function()
	near(sum(HudClip.outside_rect(sq(-2, -2, 2, 2), 0, 0, 0, -1, 1, -1, 1)), 12, "square minus the middle")
	near(sum(HudClip.outside_rect(sq(-2, -2, 2, 2), 0, 0, 0, 3, 4, 3, 4)), 16, "rect away: all kept")
	near(sum(HudClip.outside_rect(sq(-1, -1, 1, 1), 0, 0, 0, -2, 2, -2, 2)), 0, "rect covers it")
	-- turned 90 degrees about (0, 0): the rect [-50, 0] x [-120, 0] (KH2's mask) covers a different part
	local a0 = sum(HudClip.outside_rect(sq(0, -10, 10, 10), 0, 0, 0, -50, 0, -120, 0))
	local a1 = sum(HudClip.outside_rect(sq(0, -10, 10, 10), 0, 0, math.pi / 2, -50, 0, -120, 0))
	near(a0, 200, "unturned: the rect is left of x 0")
	check.eq(a1 < 200, true, "turned: it covers part of the square")
end)

check.run("test_hudclip_pool_steady", function() -- rereview residual: a steady drain re-clips with no new tables
	local pool = HudClip.pool()
	local src = sq(-10, -10, 10, 10)
	local function frame(k) -- one rebuild: the ring cut + the SECTOR_MASK cut, lengths changing every frame
		HudClip.reset(pool)
		local r = HudClip.ring_part(HudClip.rect(-45, -45, 0, 0, 0, 0, 1, 1, pool), 0.5 + k * 0.01, pool)
		local m = HudClip.outside_rect(src, 2, 3, 0.3 + k * 0.01, -5, 0, -6, 0, pool)
		return r, m
	end
	local r1, m1 = frame(0)
	local nv, nl = pool.nv, pool.nl
	local r2, m2 = frame(1)
	check.eq(pool.nv, nv, "same vertex count used")
	check.eq(pool.nl, nl, "same list count used")
	check.eq(rawequal(r1, r2), true, "ring piece reuses its table")
	check.eq(rawequal(m1, m2), true, "mask result reuses its table")
	local made = #pool.v + #pool.l
	for k = 2, 60 do frame(k) end
	check.eq(#pool.v + #pool.l, made, "60 drain frames: no new tables")
	-- pooled = unpooled
	local u = HudClip.outside_rect(src, 2, 3, 0.3 + 60 * 0.01, -5, 0, -6, 0)
	local _, m = frame(60)
	near(sum(m), sum(u), "same area as the plain clip")
	check.eq(#m, #u, "same pieces")
end)
