-- formroot (kh2sora_feature_formroot; input.formroot): a form's own root tracks, turn windows, finisher windows and range 41.
-- The tracks and ranges here are made up after the numbers the docs print (our notes D-FR rows); no game file is read.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Combo = require("kh2sora.core.combo")
local Stick = require("kh2sora.core.stick")
local fixture = require("fixtures.combat_ref")

local PI = math.pi
local function track(n, points, key)
	local t = { z = {}, x = {}, y = {}, yaw = {} }
	for g = 0, n do t.z[g], t.x[g], t.y[g], t.yaw[g] = 0, 0, 0, 0 end
	for k, pts in pairs(points) do
		for g = 0, n do
			local v = pts[#pts][2]
			for i = 1, #pts - 1 do
				local a, b = pts[i], pts[i + 1]
				if g >= a[1] and g <= b[1] then v = a[2] + (b[2] - a[2]) * (g - a[1]) / (b[1] - a[1]) break end
			end
			t[k][g] = v
		end
	end
	return t
end
-- base Sora's: A300 150 cm; A302 none; A304 a spin. Valor's: A300 320 cm and one turn over GFR 26..36; A303 125 cm up
local BASE = { a300 = track(48, { z = { { 0, 0 }, { 48, 150 } } }), a333 = track(68, { yaw = { { 0, 0 }, { 68, -2 * PI } } }) }
local VALOR = { a300 = track(64, { z = { { 0, 0 }, { 64, 320 } }, yaw = { { 0, 0 }, { 26, 0 }, { 36, -2 * PI }, { 64, -2 * PI } } }),
	a303 = track(120, { z = { { 0, 0 }, { 60, 380 }, { 120, 380 } }, y = { { 0, 0 }, { 64, 0 }, { 100, 114 }, { 120, 125 } } }) }
local motion = {}
for k, v in pairs(fixture.valor.motion) do motion[k] = v end
motion.a300 = { frames = 64, turn = { { 0, 8, 22 }, { 22, 30, 22 } }, combo_from = 38, cmdlock = 8 }
motion.a302 = { frames = 74, turn = { { 0, 66, 6 } }, turnx = { { 0, 8, 6 }, { 8, 19, 15 }, { 19, 66, 15 } }, cmdlock = 8 }
motion.a303 = { frames = 120, fin = { 73, 85 }, fins = { { 73, 85 }, { 97, 119 } }, nofall = { 0, 63 }, nograv = { 63, 119 }, cmdlock = 20 }
motion.a332 = { frames = 90 }
local master = {}
for k, v in pairs(fixture.master.motion) do master[k] = v end
master.a333 = { frames = 254, nograv = { 0, 226 }, move = { 0, 200 }, turn = { { 210, 216, 30 } } }

local function setup()
	Combo.set_data(fixture)
	Combo.set_data({ ptya = fixture.valor.ptya, motion = motion }, 1)
	Combo.set_data({ ptya = fixture.master.ptya, motion = master }, 4)
	Loco.set_root(BASE); Loco.set_root(VALOR, 1); Loco.set_root({}, 4)
end

-- a floor at 0; a swing begun by hand
local function new(form, on, mode, atk, y)
	local s = Loco.new(0)
	s.form, s.mode, s.atk, s.gfr, s.swing = form, mode, atk, 0, 1
	local D = { s = s, p = { x = 0, y = y or 0, z = 0 }, w = { on_ground = (y or 0) <= 0, got_dz = 0, req_dz = 0 } }
	s.y = D.p.y
	if mode == "airattack" then s.arc = { h = 0, apex = 0, base = s.y } end
	D.base = { drive_on = true, form_lv = { [1] = 1, [4] = 1 }, formroot = on, kh2clock = false }
	function D.step(t)
		local inp = {}
		for k, v in pairs(D.base) do inp[k] = v end
		for k, v in pairs(t or {}) do inp[k] = v end
		local req = Loco.step(s, inp, D.w)
		local m, y0 = req.move, D.p.y
		D.p.x, D.p.z = D.p.x + m.x, D.p.z + m.z
		local yy, gnd = req.air and y0 + m.y or y0, false
		if yy <= 0 or (not req.air and y0 <= 20) then yy, gnd = 0, true end
		D.p.y = yy
		D.w = { on_ground = gnd, got_dz = yy - y0, req_dz = req.air and m.y or 0 }
		return req
	end
	return D
end

check.run("own_track_only_with_the_switch", function()
	setup()
	for _, c in ipairs({ { false, 150 }, { true, 320 } }) do
		local D = new(1, c[1], "attack", "a300")
		D.s.gfr = -2
		for _ = 1, 32 do D.step() end
		check.near(D.p.z, c[2], 1e-6, "switch " .. tostring(c[1])); check.near(D.p.x, 0, 1e-6)
	end
end)

check.run("no_own_track_is_no_root", function()
	setup()
	local D = new(1, true, "airattack", "a333", 300)
	D.base.aircombo = true
	for _ = 1, 10 do D.step() end
	check.eq(D.s.yaw, 0, "base Sora's spin is not his"); check.eq(D.s.spin_yaw or 0, 0)
end)

check.run("a_build_without_root_is_as_before", function()
	setup()
	Loco.set_root(nil, 1)
	local D = new(1, true, "attack", "a300")
	D.s.gfr = -2
	for _ = 1, 32 do D.step() end
	check.near(D.p.z, 150, 1e-6); check.eq(Loco.own_form(1, true), false)
	setup()
	check.eq(Loco.own_form(1, true), true); check.eq(Loco.own_form(1, false), false); check.eq(Loco.own_form(0, true), false)
end)

-- the turn inside the spin, per frame: turn(f), then the root of f. A plain copy of KH2's loop gives the number
check.run("turn_window_inside_the_spin", function()
	setup()
	local aim = { dx = 300, dz = 0, dist = 300 }
	local yaw, rate, yt = 0, 22 * PI / 180 * require("kh2sora.core.params").turnStepMul.value, VALOR.a300.yaw
	for f = 0, 63 do
		if f >= 1 then yaw = yaw - ((yt[f - 1]) - (f >= 2 and yt[f - 2] or 0)) end -- the root of the frame before
		if f < 8 or (f >= 22 and f < 30) then
			local d = Loco.wrap(PI / 2 - yaw)
			yaw = yaw + math.max(-rate, math.min(rate, d))
		end
	end
	yaw = Loco.wrap(yaw - (yt[63] - yt[62]))
	local D = new(1, true, "attack", "a300")
	D.s.gfr = -2
	for _ = 1, 32 do D.step({ combo_ctx = { targets = {}, aim = aim } }) end
	check.near(Loco.wrap(D.s.yaw - yaw), 0, 1e-6)
end)

check.run("exact_turn_windows", function()
	setup()
	local function turned(on)
		local D = new(1, on, "attack", "a302")
		D.s.gfr = -2
		for _ = 1, 5 do D.step() end -- GFR 8
		local y = D.s.yaw
		D.step({ combo_ctx = { targets = {}, aim = { dx = -300, dz = 0.001, dist = 300 } } })
		return math.abs(Loco.wrap(D.s.yaw - y))
	end
	check.near(turned(true) / turned(false), 15 / 6, 1e-6)
end)

check.run("second_finisher_window", function()
	setup()
	check.eq(Combo.motion_info("a303", 100, 1).allow_finisher, false); check.eq(Combo.motion_info("a303", 100, 1, true).allow_finisher, true)
	check.eq(Combo.motion_info("a303", 90, 1, true).allow_finisher, false); check.eq(Combo.motion_info("a303", 75, 1, true).allow_finisher, true)
end)

check.run("a303_rises_and_falls_after_it", function()
	setup()
	for _, on in ipairs({ false, true }) do
		local D = new(1, on, "attack", "a303")
		D.s.gfr = -2
		local top, fell = 0, nil
		for i = 1, 60 do
			D.step()
			check.eq(D.s.mode, "attack", "step " .. i)
			top = math.max(top, D.p.y)
		end
		check.near(top, on and 125 or 0, 1e-6)
		D.step()
		check.eq(D.s.mode, on and "fall" or "idle"); check.eq(D.s.cmd_lock > 0, true)
		for i = 1, 60 do if D.s.mode == "fall" then D.step() fell = i end end
		check.eq(fell ~= nil, on); check.near(D.p.y, 0, 1e-6)
		check.eq(D.s.mode == "idle" or D.s.mode == "land", true)
	end
end)

check.run("a_hit_high_up_is_an_air_flinch", function()
	setup()
	local D = new(1, true, "attack", "a303")
	D.s.gfr = 98; D.p.y = 110; D.w = { on_ground = false, got_dz = 0, req_dz = 0 }; D.s.y = 110
	D.step({ hit = { react = 3, ks1 = 75, ks2 = 0, dir = { x = 0, z = -1 } } })
	check.eq(D.s.mode, "airflinch")
end)

-- Master's D334 (our a333): the stick moves him over GFR 0..200, the height holds without kh2sora_feature_airfinish
check.run("master_walks_in_d334", function()
	setup()
	for _, on in ipairs({ false, true }) do
		local D = new(4, on, "airattack", "a333", 300)
		D.base.airfinish = not on -- (the hold without the switch is that feature's)
		local y0
		for i = 1, 60 do D.step({ stick = Stick.read(0, 1), cam_yaw = 0 }) if i == 2 then y0 = D.p.y end end
		if on then
			check.eq(D.p.z > 500, true, "he walks " .. D.p.z); check.near(D.p.y, y0, 1e-6)
		else
			check.near(D.p.z, 0, 1e-6)
		end
	end
end)

-- prediction: the same inputs from the same packed state give the same step on every realm, whatever other Soras did between
check.run("no_leak_between_players", function()
	setup()
	local A, B, C = new(1, true, "attack", "a300"), new(1, true, "attack", "a300"), new(0, true, "attack", "a300")
	local M = new(4, true, "airattack", "a333", 300)
	A.s.gfr, B.s.gfr, C.s.gfr = -2, -2, -2
	for _ = 1, 30 do
		A.step()
		C.step(); M.step({ stick = Stick.read(1, 0) }); B.step()
		check.eq(A.p.z, B.p.z); check.eq(A.s.yaw, B.s.yaw)
	end
	check.near(C.p.z, 150, 1e-6, "base Sora keeps his own")
end)

-- Valor's own plyr row: his Aerial Recovery goes twice as high and half again as fast
check.run("aerial_recovery_by_the_form", function()
	setup()
	for _, on in ipairs({ false, true }) do
		local D = new(1, on, "blow", nil, 400)
		D.base.aerialrec = true
		D.s.gfr, D.s.blow_air, D.s.blow, D.s.bdir = 20, true, require("kh2sora.core.hurt").blow_start(0, 0), { x = 0, z = 1 }
		D.w = { on_ground = false, got_dz = 0, req_dz = 0 }
		D.step({ jump_pressed = true, stick = Stick.read(0, 1), cam_yaw = 0 })
		check.eq(D.s.mode, "airrecover"); check.eq(D.s.arc.h, on and 200 or 100); check.near(D.s.vel.z, on and 15 or 10, 1e-9)
	end
end)

-- a swing's wall rebound with the form's own length, free range and lock (gen/<form>_combat.lua motion wall / airwall)
motion.wall = { frames = 52, free_from = 40, combo_from = 16 }
motion.airwall = { frames = 48, cmdlock = 12 }
master.a300 = master.a300 or { frames = 40 } -- (a swing without a length is refused: Combo.can_end)
master.wall = { frames = 40, cmdlock = 12, nograv = { 0, 32 } }
master.airwall = { frames = 40, cmdlock = 12, nograv = { 0, 32 } }
local function rebound(form, on, air, t)
	local D = new(form, on, air and "airattack" or "attack", air and "a330" or "a300", air and 2000 or 0)
	D.step()
	Loco.wall(D.s)
	local mode, y32, y0, held = D.s.mode, nil, D.p.y, true
	for _ = 1, 60 do
		D.step(t)
		if D.s.mode ~= mode then return D.s, D.s.last_gfr, held end
		D.s.last_gfr = D.s.gfr
		if D.s.gfr > 0 and D.s.gfr < 32 and D.p.y ~= y0 then held = false end
	end
end

check.run("wall_rebound_by_the_forms_own_rows", function()
	setup()
	-- form, switch, air -> last GFR of the rebound, lock after it (20 / 12 less the step that sets it, as at a swing's end: test_attack.lua)
	for _, c in ipairs({ { 1, false, false, 58, 0 }, { 1, true, false, 50, 0 }, { 4, false, false, 58, 0 }, { 4, true, false, 38, 10 },
		{ 1, false, true, 38, 18 }, { 1, true, true, 46, 10 }, { 4, false, true, 38, 18 }, { 4, true, true, 38, 10 } }) do
		local s, last = rebound(c[1], c[2], c[3])
		local at = string.format("form %d switch %s air %s", c[1], tostring(c[2]), tostring(c[3]))
		check.eq(last, c[4], at); check.eq(s.cmd_lock, c[5], at .. " lock")
	end
end)

check.run("wall_rebound_free_range_and_hold", function()
	setup()
	local stick = { stick = Stick.read(0, 1, 1), cam_yaw = 0 }
	local _, last = rebound(1, true, false, stick)
	check.eq(last, 38, "Valor: the stick leaves at 40")
	_, last = rebound(4, true, false, stick)
	check.eq(last, 38, "Master: no free range, his motion is over at 40")
	local s = Loco.new(0)
	s.form, s.mode, s.gfr = 4, "wall", 39
	check.eq(require("kh2sora.core.roll").free(s), false)
	local _, _, held = rebound(4, true, true)
	check.eq(held, true, "Master hangs to GFR 32"); _, _, held = rebound(1, true, true)
	check.eq(held, false, "Valor hops")
end)

-- a Revert: KH2 makes a new Sora where he is (EXE): standing out of a ground move, falling out of an air
-- one, the swing over; standing, the floor test puts him down from at most 24 cm (EXE), else he falls from rest
check.run("revert_ends_the_swing_and_keeps_the_height", function()
	setup()
	for _, c in ipairs({ { 66, "idle" }, { 74, "fall" }, { 100, "fall" } }) do -- the test track: 125 cm from GFR 64 to 120, 114 at 100
		local D = new(1, true, "attack", "a303")
		D.s.gfr = -2
		while D.s.gfr < c[1] do D.step() end
		local y = D.p.y
		check.eq(y > 0, true)
		D.step({ drive = { seq = 1, form = 0 } })
		check.eq(D.s.form, 0); check.eq(D.s.mode, c[2], "GFR " .. c[1] .. " y " .. y); check.eq(D.s.atk, nil)
		if c[2] == "fall" then
			check.eq(y - D.p.y < 4, true, "no snap: from rest, " .. (y - D.p.y))
			local x, z = D.p.x, D.p.z
			for _ = 1, 60 do if D.s.mode == "fall" then D.step() end end
			check.near(D.p.y, 0, 1e-6); check.near(D.p.x, x, 1e-6); check.near(D.p.z, z, 1e-6)
		end
	end
	local D = new(1, true, "attack", "a300")
	D.s.gfr = 40
	D.step({ drive = { seq = 1, form = 0 } })
	check.eq(D.s.mode, "idle", "a swing base Sora has too ends as well")
	D = new(1, false, "attack", "a300")
	D.s.gfr = 40
	D.step({ drive = { seq = 1, form = 0 } })
	check.eq(D.s.mode, "attack", "switch 0: as before (D-DF-17)")
	D = new(4, true, "airattack", "a333", 300)
	D.s.gfr = 20
	D.step({ drive = { seq = 1, form = 0 } })
	check.eq(D.s.mode, "fall"); check.eq(D.p.y > 295, true, "out of a range 3 hold: from rest")
end)

check.run("revert_in_the_second_finisher_window", function()
	setup()
	local function cmd(gfr, on)
		local D = new(1, on, "attack", "a303")
		D.step() -- the step that sets the switch
		D.s.mode, D.s.atk, D.s.gfr = "attack", "a303", gfr
		return Loco.drive_state(D.s).cmd
	end
	check.eq(cmd(75, true), true); check.eq(cmd(90, true), false); check.eq(cmd(100, true), true); check.eq(cmd(100, false), false)
end)

check.run("an_older_build_keeps_the_old_numbers", function()
	setup()
	local function up(on)
		return Loco.own_param(1, "aerialRecH", on), Loco.own_param(1, "autoRange", on)
	end
	local h, r = up(true)
	check.eq(h, 200); check.eq(r, 500)
	Loco.set_root(nil, 1)
	h, r = up(true)
	check.eq(h, nil); check.eq(r, nil)
	setup()
end)
