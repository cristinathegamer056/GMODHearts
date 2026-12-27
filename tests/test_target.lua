-- Tests for core/target.lua: KH2 auto target, R1 lock pick / keep / switch, combo context (phase 3 task 7).
-- Ported from Dusklight Hearts tests\test_lockon.cpp and core\autoface.hpp (read-only). KH2 wins.
-- Candidate: { id, x, y, z (centre, KH cm, y up), r, h (half height), alive, kind }. Sora = { x, y, z } (feet).
-- Yaw = atan2(x, z): facing 0 looks along +z.
local check = require("lib.check")
local Target = require("kh2sora.core.target")

local PI = math.pi
local function cand(id, x, z, y, extra)
	local c = { id = id, x = x, y = y or 70, z = z, r = 50, h = 80, alive = true, kind = "enemy" }
	for k, v in pairs(extra or {}) do c[k] = v end
	return c
end
local SORA = { x = 0, y = 0, z = 0 }
-- a candidate whose horizontal SURFACE distance is `s` at yaw `yaw` (centre = s + r)
local function at(id, s, yaw, y, extra)
	local d = s + 50
	return cand(id, d * math.sin(yaw), d * math.cos(yaw), y, extra)
end

check.run("test_auto_score", function()
	local ahead, behind = at(1, 250, 0), at(2, 100, PI)
	check.eq((Target.auto({ behind, ahead }, SORA, 0)), 1, "ahead 250 beats behind 100")
	check.eq((Target.auto({ behind }, SORA, 0)), 2, "alone it is still picked")
	check.eq((Target.auto({ behind, ahead }, SORA, PI)), 2, "facing the other way flips it")
end)

check.run("test_auto_range", function()
	check.eq((Target.auto({ at(1, 310, 0) }, SORA, 0)), nil, "310 surface: none")
	check.eq((Target.auto({ at(1, 299, 0) }, SORA, 0)), 1, "299: in")
end)

check.run("test_auto_height", function()
	check.eq((Target.auto({ at(1, 100, 0, 600) }, SORA, 0)), nil, "600 above (> 435 + half height 80): none")
	check.eq((Target.auto({ at(1, 100, 0, 435 + 80 - 1) }, SORA, 0)), 1, "inside 435 + half height")
	check.eq((Target.auto({ at(1, 100, 0, -(50 + 80) - 1) }, SORA, 0)), nil, "too far below")
end)

check.run("test_auto_hold", function()
	local a, b = at(1, 200, 0), at(2, 100, 0)
	local id, hold = Target.auto({ a, b }, SORA, 0, nil, 0)
	check.eq(id, 2, "nearer first")
	-- a turn window ran: the hold fills to autoTime 60 GFR, then counts down 2 per call; the old target is kept
	id, hold = Target.auto({ a, b }, SORA, 0, 1, 0, true)
	check.eq(id, 1, "kept while the hold runs")
	check.eq(hold, 58, "60 - 2")
	id = Target.auto({ a, b }, SORA, 0, 1, 0, false)
	check.eq(id, 2, "no hold and no window: the search runs again")
	id = Target.auto({ b }, SORA, 0, 1, 40)
	check.eq(id, 2, "a gone target is dropped even with a hold")
end)

check.run("test_lock_toggle", function()
	local st = {}
	local cs = { at(1, 100, 0), at(2, 50, 0) }
	check.eq(Target.lock_toggle(st, cs, 1, SORA), 1, "R1 locks the auto target first")
	check.eq(st.id, 1, "state holds it")
	check.eq(Target.lock_toggle(st, cs, 1, SORA), nil, "R1 again releases (toggle)")
	check.eq(st.id, nil, "state cleared")
end)

check.run("test_lock_nearest", function()
	local st = {}
	local cs = { at(1, 900, 0), at(2, 600, PI), at(3, 1300, 0) }
	check.eq(Target.lock_toggle(st, cs, nil, SORA), 2, "no auto: nearest surface in lockRange 1200")
	st = {}
	check.eq(Target.lock_toggle(st, { at(3, 1300, 0) }, nil, SORA), nil, "nothing in range: nothing")
	st = {}
	-- surface is 3D from Sora's point (feet + 70)
	check.near(Target.surface(cand(1, 0, 300, 70 + 400), SORA), 450, 1e-6, "3D surface")
	check.eq(Target.lock_toggle(st, { at(1, 100, 0, nil, { kind = "prop" }) }, nil, SORA), nil, "prop")
end)

check.run("test_lock_release_1500", function()
	local st = { id = 1 }
	check.eq(Target.keep(st, { at(1, 1499, 0) }, SORA), true, "inside 1500")
	check.eq(Target.keep(st, { at(1, 1501, 0) }, SORA), false, "past 1500 surface")
	check.eq(Target.keep(st, { at(1, 1300, 0) }, SORA), true, "past lockRange but inside release: kept")
end)

check.run("test_lock_target_gone", function()
	local st = { id = 1 }
	check.eq(Target.keep(st, {}, SORA), false, "gone")
	check.eq(Target.keep(st, { at(1, 100, 0, nil, { alive = false }) }, SORA), false, "dead")
	check.eq(Target.keep(st, { at(1, 100, 0, nil, { ent = { IsValid = function() return false end } }) }, SORA), false, "NULL entity")
	check.eq(Target.keep(st, { false, at(1, 100, 0) }, SORA), true, "junk rows are skipped")
	check.eq(Target.keep({}, { at(1, 100, 0) }, SORA), false, "no lock: nothing to keep")
	check.eq((Target.auto({ at(1, 100, 0, nil, { alive = false }) }, SORA, 0)), nil, "dead is not auto")
	check.eq(Target.switch({ at(1, 100, 0, nil, { alive = false }) }, 1, 1, SORA), nil, "switch from a dead one")
end)

check.run("test_switch_right_left", function()
	-- right = INcreasing yaw in GMODHearts' KH frame (core/movemath.lua: +x is the right of +z; task 11 measured it live:
	-- with the Dusklight sign a flick right picked the target on the screen's left), left = decreasing
	local cs = { at(1, 300, 0), at(2, 300, 0.3), at(3, 300, 0.8), at(4, 300, -0.5), at(5, 300, -0.2) }
	check.eq(Target.switch(cs, 1, 1, SORA), 2, "right: smallest positive angle")
	check.eq(Target.switch(cs, 1, -1, SORA), 5, "left: smallest positive angle")
	check.eq(Target.switch(cs, 3, 1, SORA), nil, "nothing further right (no wrap past 180 deg)")
	check.eq(Target.switch({ at(1, 300, 0) }, 1, 1, SORA), nil, "no other")
	check.eq(Target.switch({ at(1, 300, 0), at(2, 1300, 0.3) }, 1, 1, SORA), nil, "out of lockRange")
	check.eq(Target.switch(cs, 99, 1, SORA), nil, "bad current")
end)

check.run("test_no_props", function()
	local prop = at(1, 50, 0, nil, { kind = "prop" })
	check.eq((Target.auto({ prop }, SORA, 0)), nil, "auto skips props")
	check.eq(Target.lock_toggle({}, { prop }, 1, SORA), nil, "lock refuses a prop, even as auto id")
	check.eq(Target.keep({ id = 1 }, { prop }, SORA), false, "keep")
	check.eq(Target.switch({ at(1, 100, 0), at(2, 100, 0.2, nil, { kind = "prop" }) }, 1, 1, SORA), nil, "switch")
	check.eq(#Target.combo_ctx({ prop, at(2, 100, 0) }, SORA, 0, nil).targets, 1, "combo ctx")
end)

check.run("test_combo_ctx_facing", function()
	local cs = { at(1, 100, 0), at(2, 200, PI / 2, 70 - 30) }
	local ctx = Target.combo_ctx(cs, SORA, 0, nil)
	check.eq(ctx.lock, nil, "no lock")
	check.eq(#ctx.targets, 2, "two")
	check.near(ctx.targets[1].dist, 100, 1e-6, "dist = |d.xz| - r")
	check.near(ctx.targets[1].cos, 1, 1e-6, "ahead")
	check.near(ctx.targets[2].cos, 0, 1e-6, "side")
	check.near(ctx.targets[2].dy, 70 - 40, 1e-6, "dy = Sora part centre - centre (down positive)")
	check.near(ctx.targets[1].dy, 0, 1e-6, "level")
	check.eq(ctx.targets[1].h, 80, "h")
	check.eq(ctx.targets[1].locked, false, "unlocked")
	check.eq(Target.combo_ctx({ at(1, 10, 0, nil, { r = 80, x = 20, z = 0 }) }, SORA, 0, nil).targets[1].dist, 0, "dist clamps at 0")
end)

check.run("test_combo_ctx_lock_cos", function()
	-- facing +z; the lock is to the +x side (yaw 90), a second target is straight ahead of the FACING
	local cs = { at(1, 100, 0), at(2, 200, PI / 2), at(3, 150, PI / 2 + 0.1) }
	local ctx = Target.combo_ctx(cs, SORA, 0, 2)
	check.eq(ctx.lock, 2, "ctx.lock is the lock's index in the list")
	check.eq(ctx.targets[2].locked, true, "locked flag")
	check.eq(ctx.targets[1].locked, false, "others unlocked")
	check.near(ctx.targets[2].cos, 1, 1e-9, "the lock's own cos is 1")
	check.near(ctx.targets[1].cos, 0, 1e-6, "ahead of the facing = 90 deg off the lock direction")
	check.near(ctx.targets[3].cos, math.cos(0.1), 1e-6, "close to the lock direction")
	-- a lock id that is not a candidate: falls back to the facing
	local c2 = Target.combo_ctx(cs, SORA, 0, 99)
	check.eq(c2.lock, nil, "unknown lock id")
	check.near(c2.targets[1].cos, 1, 1e-6, "facing based")
	-- a prop in the list keeps the index in the FILTERED list
	local c3 = Target.combo_ctx({ at(9, 50, 0, nil, { kind = "prop" }), at(2, 200, PI / 2) }, SORA, 0, 2)
	check.eq(c3.lock, 1, "index after filtering")
end)

-- master task 7: the auto target's range is the form's plyr row when it has one (Master 500)
check.run("test_auto_range_form", function()
	check.eq((Target.auto({ at(1, 450, 0) }, SORA, 0, nil, 0, false, 2)), nil, "base 300")
	check.eq((Target.auto({ at(1, 450, 0) }, SORA, 0, nil, 0, false, 2, 500)), 1, "Master 500")
	check.eq((Target.auto({ at(1, 510, 0) }, SORA, 0, nil, 0, false, 2, 500)), nil)
end)

-- formroot: a form's own downward limit (Master 300 cm), and Wisdom's hold time before it (wisdom task 5)
check.run("auto_down_and_time_form", function()
	local low = { at(1, 100, 0, -300) } -- h 80: 50 + 80 < 300 <= 300 + 80
	check.eq(Target.auto(low, SORA, 0, nil, 0, false, 2), nil)
	check.eq(Target.auto(low, SORA, 0, nil, 0, false, 2, 500, nil, 300), 1)
	local _, hold = Target.auto(low, SORA, 0, 1, 0, true, 2, 500, 8, 300)
	check.eq(hold, 6)
end)

-- D-GC-11: whom Retaliating Slash goes to when a high throw left the auto target's height
check.run("near", function()
	local t = { cand(3, 400, 0), cand(2, 0, 200), cand(1, 0, -200), cand(4, 50, 0, nil, { alive = false }), cand(5, 60, 0, nil, { noauto = true }) }
	check.eq(Target.near(t, { x = 0, y = 70, z = 0 }).id, 1, "the nearest living one; equal: the lower id")
	check.eq(Target.near({}, SORA), nil)
end)
