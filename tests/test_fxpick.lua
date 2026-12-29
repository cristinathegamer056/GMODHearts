-- Tests for core/fxpick.lua (FX plan task 5): which spark a hit plays, the Guard spark's place, the trail key and the
-- ribbon's quads. Made-up numbers only.
local check = require("lib.check")
local FxPick = require("kh2sora.core.fxpick")
local Units = require("kh2sora.core.units")

-- a motion like gen/blade.lua: win = { {start, stop, atkp, group, power} }
local A302 = { win = { { 20, 32, 128, 1, 65 }, { 38, 47, 147, 1, 33 } } }
local A304 = { win = { { 29, 39, 129, 2, 200 } } }
local ATKP = { [128] = { effect = 1 }, [147] = { effect = 3 }, [129] = { effect = 2 }, [126] = { effect = 0 } }

check.run("fxpick_hit_effect_map", function()
	check.eq(FxPick.effect_element(1), "hit", "EoH 1")
	check.eq(FxPick.effect_element(2), "hit_finish", "EoH 2")
	check.eq(FxPick.effect_element(0), nil, "EoH 0")
	check.eq(FxPick.effect_element(3), nil, "EoH 3")
	check.eq(FxPick.effect_element(nil), nil)
end)

check.run("fxpick_hit_window_at_frame", function()
	local e, atkp = FxPick.hit_element(A302, 25.5, ATKP)
	check.eq(e, "hit")
	check.eq(atkp, 128)
	e, atkp = FxPick.hit_element(A302, 40, ATKP)
	check.eq(e, nil, "atkp 147 EoH 3: no spark")
	check.eq(atkp, 147)
	check.eq((FxPick.hit_element(A304, 30, ATKP)), "hit_finish")
	check.eq((FxPick.hit_element(A302, 31.9, ATKP)), "hit", "the window's last frame (whole GFR)")
	check.eq((select(2, FxPick.hit_element({ win = { { 2, 21, 128 }, { 21, 37, 147 } } }, 21, ATKP))), 147, "the end is out: the next window's row")
end)

check.run("fxpick_hit_late_or_early", function()
	-- outside every window: the NEAREST window (the frame the client reads can be off the server's hit either way).
	-- Made-up EoH: atkp 147 is 3 here (the user's data has 1)
	local e, atkp = FxPick.hit_element(A302, 34, ATKP)
	check.eq(e, "hit", "2 after window 1, 4 before window 2")
	check.eq(atkp, 128)
	e, atkp = FxPick.hit_element(A302, 37, ATKP)
	check.eq(e, nil, "1 before window 2 (atkp 147, EoH 3)")
	check.eq(atkp, 147)
	check.eq((select(2, FxPick.hit_element(A302, 35, ATKP))), 147, "a tie goes to the later window (the drawn pose lags)")
	-- the distance after a window counts from its last GFR (the end itself is out): GFR 34 is 3 after 20..32 and 3 before 37..46
	check.eq((select(2, FxPick.hit_element({ win = { { 20, 32, 128 }, { 37, 46, 147 } } }, 34, ATKP))), 147, "a tie, not 2 against 3")
	check.eq((FxPick.hit_element(A304, 45, ATKP)), "hit_finish", "after the only window")
	check.eq((FxPick.hit_element(A304, 10, ATKP)), "hit_finish", "before the only window")
end)

check.run("fxpick_hit_no_data", function()
	check.eq(FxPick.hit_element(nil, 10, ATKP), nil, "no motion")
	check.eq(FxPick.hit_element({ win = {} }, 10, ATKP), nil, "no windows")
	check.eq(FxPick.hit_element(A302, 25, nil), nil, "no atkp rows")
	check.eq(FxPick.hit_element(A302, nil, ATKP), nil, "no frame")
	check.eq(FxPick.hit_element(A302, 25, { [128] = {} }), nil, "row without effect")
end)

check.run("fxpick_trail_key", function()
	check.eq(FxPick.trail_key("a300", 4, 7), "a300#4#7")
	check.eq(FxPick.trail_key("a300", nil, nil), "a300#-#-")
	check.eq(FxPick.trail_key("a300", 4, 7) ~= FxPick.trail_key("a300", 5, 7), true, "restart = new key")
end)

check.run("fxpick_guard_spot", function()
	-- BlockDir = the way the attack pushes Sora (+x): the attacker is at -x, the spark between them
	local out, up = Units.khcm_to_u(FxPick.GUARD_OUT), Units.khcm_to_u(FxPick.GUARD_UP)
	local p, yaw = FxPick.guard_spot({ x = 100, y = 50, z = 10 }, { x = 1, y = 0, z = 0 }, 90)
	check.near(p.x, 100 - out, 1e-9, "x")
	check.near(p.y, 50, 1e-9, "y")
	check.near(p.z, 10 + up, 1e-9, "z")
	check.near(yaw, 180, 1e-9, "faces the attacker")
	p, yaw = FxPick.guard_spot({ x = 0, y = 0, z = 0 }, { x = 0, y = -1, z = 0 }, 0)
	check.near(p.y, out, 1e-9)
	check.near(yaw, 90, 1e-9)
	-- no direction: in front of Sora (his facing)
	p, yaw = FxPick.guard_spot({ x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }, 90)
	check.near(p.x, 0, 1e-9)
	check.near(p.y, out, 1e-9)
	check.near(yaw, 90, 1e-9)
end)

local function pt(x, a, u)
	return { inner = { x = x, y = 0, z = 0 }, outer = { x = x, y = 0, z = 10 }, alpha = a, u = u }
end

check.run("fxpick_trail_quads", function()
	local strip = { pt(0, 1, 0), pt(5, 0.5, 0.5), pt(9, 0, 1) }
	local v = FxPick.trail_quads(strip, { 242, 222, 179 })
	check.eq(#v, 2 * 4 * 9, "2 quads x 4 verts x stride 9")
	-- quad 1: inner_1, outer_1, outer_2, inner_2
	local function vert(i) local o = (i - 1) * 9 return { v[o + 1], v[o + 2], v[o + 3], v[o + 4], v[o + 5], v[o + 6], v[o + 7], v[o + 8], v[o + 9] } end
	local a, b, c, d = vert(1), vert(2), vert(3), vert(4)
	check.eq(a[1], 0) check.eq(a[3], 0)
	check.eq(b[1], 0) check.eq(b[3], 10)
	check.eq(c[1], 5) check.eq(c[3], 10)
	check.eq(d[1], 5) check.eq(d[3], 0)
	-- u inset 1/256 .. 255/256 (KH2 4.12 0x10 .. 0xFF0), v 255/256 at the grip's edge, 1/256 at the tip (EXE: the first point has 0xFF0; element 10's first point is the grip side in all 24 files, DATA)
	check.near(a[4], 1 / 256, 1e-9, "u newest")
	check.near(c[4], 0.5, 1e-9, "u middle")
	check.near(vert(7)[4], 255 / 256, 1e-9, "u oldest")
	check.near(a[5], 255 / 256, 1e-9, "grip") check.near(b[5], 1 / 256, 1e-9, "tip")
	check.near(c[5], 1 / 256, 1e-9) check.near(d[5], 255 / 256, 1e-9)
	-- colour + alpha by position (255 = KH2's 128)
	check.eq(a[6], 242) check.eq(a[7], 222) check.eq(a[8], 179)
	check.eq(a[9], 255)
	check.eq(c[9], 128)
	check.eq(vert(7)[9], 0)
	-- a Keyblade's own strength (DATA: Star Seeker 80 of 128) and a trail that plays out: color[4], 255 = full, cut at the corner
	local w = FxPick.trail_quads(strip, { 242, 222, 179, 159 })
	check.eq(w[9], 159); check.eq(w[2 * 9 + 9], 80); check.eq(FxPick.trail_quads(strip, { 1, 2, 3, 510 })[9], 255)
	check.eq(#FxPick.trail_quads({ pt(0, 1, 0) }, { 1, 2, 3 }), 0, "one point: nothing")
	check.eq(#FxPick.trail_quads({}, { 1, 2, 3 }), 0)
end)

check.run("fxpick_mat_name", function()
	check.eq(FxPick.mat_name("fx4", 0), "kh2sora_fx_fx4_0")
	check.eq(FxPick.mat_name(nil, 1), "kh2sora_fx_white_1")
end)

check.run("fxpick_guard_step", function()
	-- fx task 5 fix round 1: a Sora coming into view (first sight / out of dormancy) must not fire an old block
	local fire, keep = FxPick.guard_step(nil, 3, false)
	check.eq(fire, false, "first sight: no spark"); check.eq(keep, 3)
	fire, keep = FxPick.guard_step(3, 4, false)
	check.eq(fire, true, "a new block"); check.eq(keep, 4)
	fire, keep = FxPick.guard_step(4, 4, false)
	check.eq(fire, false, "same block"); check.eq(keep, 4)
	fire, keep = FxPick.guard_step(4, 6, true)
	check.eq(fire, false, "dormant: no spark"); check.eq(keep, nil, "dormant: forgotten")
	fire, keep = FxPick.guard_step(keep, 6, false)
	check.eq(fire, false, "back in view: first sight again"); check.eq(keep, 6)
	fire, keep = FxPick.guard_step(6, 7, false)
	check.eq(fire, true, "the next block in view fires"); check.eq(keep, 7)
	fire, keep = FxPick.guard_step(7, 0, false)
	check.eq(fire, false, "a lower value (seq reset): no spark"); check.eq(keep, 0)
end)

check.run("fxpick_tip_gap", function()
	-- fx task 5 fix round 1: the ribbon's newest outer point vs the drawn Keyblade tip: distance, along the blade, off it
	local d, along, off = FxPick.tip_gap({ x = 0, y = 0, z = 30 }, { x = 0, y = 0, z = 33 }, { x = 0, y = 0, z = 1 })
	check.near(d, 3, 1e-9); check.near(along, 3, 1e-9); check.near(off, 0, 1e-9)
	d, along, off = FxPick.tip_gap({ x = 0, y = 0, z = 30 }, { x = 4, y = 0, z = 27 }, { x = 0, y = 0, z = 1 })
	check.near(d, 5, 1e-9); check.near(along, -3, 1e-9, "the tip short of the ribbon edge: negative")
	check.near(off, 4, 1e-9)
end)

check.run("fxpick_hit_motion_from_netvars", function()
	-- p1 hit-frame hitch: the attacker's swing motion from its networked mode / KS_atk, never from KH2Sora.Anim
	local names = { [151] = "a300", [153] = "a302", [181] = "a330" }
	local nm = function(id) return names[id] end
	check.eq(FxPick.hit_motion("attack", 153, nm), "a302", "ground swing")
	check.eq(FxPick.hit_motion("airattack", 181, nm), "a330", "air swing")
	check.eq(FxPick.hit_motion("run", 153, nm), nil, "not an attack mode: no motion")
	check.eq(FxPick.hit_motion(nil, 153, nm), nil, "no mode")
	check.eq(FxPick.hit_motion("attack", nil, nm), nil, "no KS_atk")
	check.eq(FxPick.hit_motion("attack", 0, nm), nil, "no swing id")
end)

-- fx plan task 6: the wall spark trigger and its turn
check.run("fxpick_wall_step", function()
	local fire, keep = FxPick.wall_step(nil, 5, true, false)
	check.eq(fire, false, "first sight in a rebound: no spark")
	check.eq(keep, 5)
	fire, keep = FxPick.wall_step(5, 6, true, false)
	check.eq(fire, true, "a new rebound")
	check.eq(keep, 6)
	fire, keep = FxPick.wall_step(6, 6, true, false)
	check.eq(fire, false, "the same one: once")
	fire, keep = FxPick.wall_step(6, 7, false, false)
	check.eq(fire, false, "another mode start that is no rebound")
	check.eq(keep, 7)
	fire, keep = FxPick.wall_step(7, 8, true, true)
	check.eq(fire, false, "dormant")
	check.eq(keep, nil, "dormant forgets")
	fire = FxPick.wall_step(65535, 0, true, false)
	check.eq(fire, true, "the 16-bit counter wraps")
end)

check.run("fxpick_wall_yaw", function()
	check.near(FxPick.wall_yaw({ x = 1, y = 0, z = 0 }), 0, 1e-9)
	check.near(FxPick.wall_yaw({ x = 0, y = 1, z = 0 }), 90, 1e-9)
	check.near(FxPick.wall_yaw({ x = -1, y = 0, z = 0 }), 180, 1e-9)
	check.eq(FxPick.wall_yaw({ x = 0, y = 0, z = 1 }), 0, "a floor: no turn")
	check.eq(FxPick.wall_yaw(nil), 0)
end)

-- aerialrec task 4: the Aerial Recovery spark fires once per new mseq in airrecover, never while dormant
check.run("fxpick_airrec_trigger", function()
	local fire, keep = FxPick.wall_step(nil, 3, true, false)
	check.eq(fire, false, "first sight")
	fire, keep = FxPick.wall_step(keep, 4, true, false)
	check.eq(fire, true, "new recovery")
	fire, keep = FxPick.wall_step(keep, 4, true, false)
	check.eq(fire, false, "once")
	fire, keep = FxPick.wall_step(keep, 5, false, false)
	check.eq(fire, false, "other mode")
	fire, keep = FxPick.wall_step(keep, 6, true, true)
	check.eq(fire, false, "dormant")
end)

-- drive task 9: the revert trigger (KS_form left a form), same dormancy rule as the wall step
check.run("fxpick_revert_step", function()
	local fire, keep = FxPick.revert_step(nil, 0, false)
	check.eq(fire, false, "first sight"); check.eq(keep, 0)
	fire, keep = FxPick.revert_step(nil, 1, false)
	check.eq(fire, false, "first sight in a form: no revert"); check.eq(keep, 1)
	fire, keep = FxPick.revert_step(1, 1, false)
	check.eq(fire, false, "still in the form")
	fire, keep = FxPick.revert_step(1, 0, false)
	check.eq(fire, true, "reverted"); check.eq(keep, 0)
	fire, keep = FxPick.revert_step(0, 0, false)
	check.eq(fire, false, "once")
	fire, keep = FxPick.revert_step(0, 1, false)
	check.eq(fire, false, "entering is no revert")
	fire, keep = FxPick.revert_step(1, 0, true)
	check.eq(fire, false, "dormant"); check.eq(keep, nil, "dormant forgets")
	fire, keep = FxPick.revert_step(nil, 0, false)
	check.eq(fire, false, "back in view after a revert out of view: none")
end)

-- fx hookup task 3: whose spark a hit draws (made-up index, the names as the builder gives them)
local HIDX = { bodyhit = { [1] = "sora.14", [2] = "sora.42", [3] = "sora.43" }, forms = {
	anti = { hit = { [1] = "anti.13", [2] = "anti.16", [3] = "anti.14", [4] = "anti.15" } },
	limit = { elements = { "limit.25" }, hit = { [1] = "limit.24", [2] = "limit.37", [3] = "limit.46" } }, valor = {}, master = {} } }
check.run("fx_form_hit", function()
	for form, want in pairs({ anti = { "anti.13", "anti.16", "anti.14", "anti.15" }, limit = { "limit.24", "limit.37", "limit.46" } }) do
		for i, n in ipairs(want) do check.eq(FxPick.form_hit(HIDX, form, i), n) end
	end
	check.eq(FxPick.form_hit(HIDX, "anti", 0), nil); check.eq(FxPick.form_hit(HIDX, "anti", nil), nil)
	check.eq(FxPick.form_hit(HIDX, "anti", 5), nil); check.eq(FxPick.form_hit(HIDX, "valor", 1), nil)
	check.eq(FxPick.form_hit(nil, "anti", 1), nil); check.eq(FxPick.form_hit({}, "anti", 1), nil)
end)

check.run("fx_hit_owner", function()
	check.eq(FxPick.hit_owner(0, false), "key"); check.eq(FxPick.hit_owner(32, false), "key"); check.eq(FxPick.hit_owner(nil, nil), "key")
	-- finalfx: the bit is value 2 (EXE tests `flags & 2`; DATA: Sonic Rave's finish 1879 = 34), not 4
	check.eq(FxPick.hit_owner(2, false), "body"); check.eq(FxPick.hit_owner(34, false), "body"); check.eq(FxPick.hit_owner(4, false), "key"); check.eq(FxPick.hit_owner(0, true), "body")
end)

check.run("fx_hit_spark", function()
	check.eq(FxPick.hit_spark(HIDX, nil, "body", 2), "sora.42"); check.eq(FxPick.hit_spark(HIDX, nil, "body", 4), nil)
	check.eq(FxPick.hit_spark(HIDX, nil, "key", 2), "hit_finish"); check.eq(FxPick.hit_spark(nil, nil, "key", 1), "hit")
	check.eq(FxPick.hit_spark(nil, nil, "body", 1), nil, "no index: no body spark")
	check.eq(FxPick.hit_spark(HIDX, "anti", "body", 3), "anti.14")
	check.eq(FxPick.hit_spark(HIDX, "limit", "key", 2), "hit_finish", "a Limit hit of the Keyblade")
	check.eq(FxPick.hit_spark(HIDX, "limit", "body", 2), "limit.37"); check.eq(FxPick.hit_spark(HIDX, "limit", "body", 1, true), "limit.25")
	check.eq(FxPick.hit_spark({ forms = { limit = { elements = {} } } }, "limit", "body", 1, true), nil, "not recorded")
	check.eq(FxPick.hit_spark(HIDX, "anti", "body", 1, true), "anti.13", "missed: Limit only")
	check.eq(FxPick.hit_spark(HIDX, "master", "body", 1), nil, "Master has no sparks of its own (D334)")
	-- finalfx: the finisher's burst (a303, atkp 1456 / 1737) hits with Final's own spark (DATA P_EX100_ULTF: key 1, mask 1)
	local fi = { forms = { final = { elements = { "final.40", "final.41" } } } }
	check.eq(FxPick.hit_spark(fi, "final", "body", 1), "final.41"); check.eq(FxPick.hit_spark(fi, "final", "body", 2), nil)
	check.eq(FxPick.hit_spark({ forms = { final = { elements = {} } } }, "final", "body", 1), nil, "not recorded")
end)

check.run("fx_hit_window", function()
	local rows = { [1] = { effect = 1, power = 10 }, [2] = { effect = 2, power = 10 }, [162] = { effect = 0, power = 0 } }
	local function pick(keys, body, f, skip0)
		local id, isBody, row = FxPick.hit_window(keys, body, f, rows, skip0)
		return tostring(id) .. (isBody and " body" or " key") .. (row and "" or " norow")
	end
	local R, L, B = { { 10, 20, 1 } }, { { 15, 25, 2 } }, { { 18, 40, 2 } }
	check.eq(pick({ R }, B, 19), "1 key", "both live: the Keyblade (GUESS)")
	check.eq(pick({ R }, B, 22), "2 body", "only the body window is live"); check.eq(pick({ R, L }, nil, 22), "2 key", "the left hand")
	check.eq(pick({ R, L }, nil, 17), "1 key"); check.eq(pick({ R }, { { 30, 40, 2 } }, 23), "1 key", "none live: the nearest")
	check.eq(pick({ R }, { { 31, 40, 2 } }, 25), "1 key", "a tie: the Keyblade (10..20 ends with GFR 19)"); check.eq(pick({ R }, { { 30, 40, 2 } }, 27), "2 body")
	check.eq(pick({ { { 0, 40, 1, 3, 10, r = 400 } } }, nil, 5), "1 body", "a form's body window (w.r) in a hand's list")
	local P0 = { { 5, 42, 162 }, { 30, 36, 2 } }
	check.eq(pick({ P0 }, nil, 32, false), "162 key", "as before"); check.eq(pick({ P0 }, nil, 32, true), "2 key", "a Power 0 window takes no hit")
	check.eq(pick({ P0 }, nil, 40, true), "2 key"); check.eq(pick({ { { 5, 9, 77 } } }, nil, 6), "77 key norow")
	check.eq((FxPick.hit_window({}, nil, 5, rows)), nil); check.eq((FxPick.hit_window({ R }, nil, nil, rows)), nil)
end)

-- review I1: both hands live at once (Master a332 / a330): the hit message's sound number says whose hit it was
-- abilities_b: gen/blade.lua lists Explosion's two body windows too (group 19, no Keyblade group: the server gives them no sphere)
check.run("fx_key_windows", function()
	local body = { { 32, 57, 911, 19 }, { 57, 64, 912, 19 }, { 32, 64, 124, 6 } }
	check.eq(#FxPick.key_windows({ { 32, 57, 911, 19, 25 }, { 57, 64, 912, 19, 150 } }, body), 0, "Explosion has no Keyblade window")
	local d = { 14, 32, 162, 2, 0 }
	check.eq(FxPick.key_windows({ d }, { { 20, 30, 1869, 21 }, { 14, 32, 406, 6 } })[1], d, "Vicinity Break's deflect is the Keyblade's")
	local w = { d }
	check.eq(FxPick.key_windows(w, nil), w, "no body windows: the list as it is")
	check.eq(FxPick.key_windows(nil, body), nil)
end)

check.run("fx_hit_window_by_sound", function()
	local rows = { [1252] = { effect = 2, power = 1, sound = 500003 }, [1257] = { effect = 1, power = 1, sound = 500005 },
		[7] = { effect = 1, power = 0, sound = 500005 }, [9] = { effect = 3, power = 1, sound = -1 } }
	local keys = { { { 5, 15, 1252 } }, { { 5, 23, 1257 } } }
	local function pick(f, snd, k, body, skip0)
		return (FxPick.hit_window(k or keys, body, f, rows, skip0, snd and function(r) return r ~= nil and r.sound == snd end))
	end
	check.eq(pick(10), 1252, "no number: as before, the right hand's"); check.eq(pick(10, 500005), 1257, "the left hand's hit")
	check.eq(pick(10, 500003), 1252); check.eq(pick(17, 500003), 1252, "a late message: its window is just over")
	check.eq(pick(10, 500099), 1252, "a number of no row (an older build): as before")
	check.eq(pick(10, -1, nil, { { 5, 30, 9 } }), 9, "the body's window by its number too, over a live Keyblade window")
	check.eq(pick(10, 500005, { { { 5, 15, 7 } }, { { 12, 20, 1257 } } }, nil, true), 1257, "a Power 0 window still takes no hit")
end)

-- a rebound in Twilight Town with no wall as near as the blade is long came from below: the line from his chest to under the blade's end (live 2026-12-24)
check.run("the spark of a rebound from below: on the ground, or on the front of what is as low as the stage; not on what is no mark", function()
	local function tr(z, solid) return { Hit = true, StartSolid = solid or false, HitNormal = { z = z } } end
	check.eq(FxPick.from_below(tr(1), true), "ground") check.eq(FxPick.from_below(tr(0), true), "front", "the stage's edge") check.eq(FxPick.from_below(tr(-1), true), nil, "a ceiling")
	check.eq(FxPick.from_below(tr(1), false), nil) check.eq(FxPick.from_below(tr(0, true), true), nil) check.eq(FxPick.from_below({ Hit = false }, false), nil) check.eq(FxPick.from_below(nil, nil), nil)
	check.eq(FxPick.BELOW >= 60, true, "he has bounced up again when the spark is drawn")
end)
