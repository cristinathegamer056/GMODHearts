-- Final Form in core/loco.lua / core/combo.lua (final tasks 3, 5): momentum, the late take-off, Land, the turns to the target, the combos.
-- Numbers: our notes 2c / 3. The Glide: tests/test_glide.lua.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Combo = require("kh2sora.core.combo")
local Stick = require("kh2sora.core.stick")
local Forms = require("kh2sora.core.forms")
local fixture = require("fixtures.combat_ref")
Combo.set_data(fixture)
Combo.set_data(fixture.final, 5)
Loco.set_root(require("fixtures.root_ref"))
local PI = math.pi
local FWD, SIDE = Stick.read(0, 1), Stick.read(1, 0)

local function new(form)
	local D = { s = Loco.new(0), B = { x = 0, y = 0, z = 0 }, w = nil }
	D.s.form = form or 5
	D.base = { drive_on = true, glide_on = true, kh2clock = false, airfinish = true, form_lv = { [1] = 1, [2] = 1, [4] = 1, [5] = 1 },
		form_limits = { [5] = Forms.limits(5, {}) } }
	function D.step(t)
		local inp = {}
		for k, v in pairs(D.base) do inp[k] = v end
		for k, v in pairs(t or {}) do inp[k] = v end
		if inp.attack_pressed then inp.combo_ctx = inp.combo_ctx or { targets = {} } end
		local req = Loco.step(D.s, inp, D.w)
		local m, y0 = req.move, D.B.y
		D.B.x, D.B.z = D.B.x + m.x, D.B.z + m.z
		local y, gnd = y0, true
		if req.air then
			y = y0 + m.y
			gnd = y <= 0
			if gnd then y = 0 end
		end
		D.B.y = y
		D.w = { on_ground = gnd, got_dz = y - y0, req_dz = req.air and m.y or 0 }
		return req
	end
	function D.steps(n, t) for _ = 1, n do D.step(t) end end
	return D
end

check.run("final_momentum", function()
	local D = new()
	for n = 1, 40 do
		D.step({ stick = FWD })
		check.near(D.s.vel.z, 16 * (1 - 0.94 ^ n), 1e-9, "step " .. n)
	end
	local v = D.s.vel.z
	for n = 1, 40 do D.step(); check.near(D.s.vel.z, v * 0.99 ^ n, 1e-9) end
end)

check.run("final_jump_row", function()
	for _, clock in ipairs({ false, true }) do
		local D = new()
		D.base.kh2clock = clock
		D.step({ jump_pressed = true, jump_down = true, stick = FWD })
		check.near(D.s.vel.z, 16, 1e-9, "the take-off has range 41 and no 42: the stick's speed at once")
		check.eq(D.s.ev.jump_h, 585)
		local launch, top, from = nil, 0, nil
		for _ = 1, 160 do
			D.step({ jump_down = true, stick = FWD })
			if D.s.ev.launch then launch = D.s.gfr end
			if launch and not from and D.s.mode == "jump" and D.s.no_steer == 0 then from = D.s.gfr end
			top = math.max(top, D.B.y)
			if D.s.mode == "land" then break end
		end
		check.eq(launch == 8 or launch == 9, true, "frame trigger 0 @8, got " .. tostring(launch))
		check.eq(from >= 22 and from <= 25, true, "the stick again from GFR 24, got " .. tostring(from))
		check.near(top, 585, 2)
		check.eq(D.s.mode, "land")
		local y = D.s.vel.x
		D.step({ stick = SIDE })
		check.eq(math.abs(D.s.vel.x - y) > 0.5, true, "Land takes the stick from its first frames (range 41 + 42)")
	end
end)

check.run("base_jump_stands_in_the_take_off", function()
	local D = new(0)
	D.step({ jump_pressed = true, jump_down = true, stick = FWD })
	check.eq(D.s.vel.z, 0)
end)

check.run("final_land_length", function()
	local D = new()
	D.step({ jump_pressed = true }); for _ = 1, 160 do D.step(); if D.s.mode == "land" then break end end
	local n = 0
	while D.s.mode == "land" do D.step(); n = n + 1 end
	check.eq(n, 16, "E005: 32 GFR, then idle")
end)

check.run("final_turns_to_his_target", function()
	local aim = { targets = {}, aim = { dx = 300, dz = 0, dist = 300 } }
	local D = new()
	D.step({ jump_pressed = true, jump_down = true, stick = FWD, combo_ctx = aim })
	D.steps(6, { jump_down = true, stick = FWD, combo_ctx = aim })
	check.near(D.s.yaw, PI / 2, 0.05, "take-off GFR 0..18, though the stick points elsewhere")
	-- KH2 runs a range for a <= GFR < b: the last turn is on GFR 16..17, none at 18
	D = new()
	D.step({ jump_pressed = true, jump_down = true })
	D.s.gfr, D.s.takeoff = 16, 0
	D.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local y0 = D.s.yaw
	D.step({ jump_down = true, combo_ctx = aim })
	check.eq(D.s.gfr, 18); check.eq(D.s.yaw, y0, "GFR 18: the range is over")
	D = new(4)
	D.step({ jump_pressed = true, jump_down = true, stick = FWD, combo_ctx = aim })
	D.steps(6, { jump_down = true, stick = FWD, combo_ctx = aim })
	check.near(D.s.yaw, 0, 1e-6, "Master has no such range")
end)

local function chain(D, n, extra, stop)
	local seq = {}
	for i = 1, n do
		local t = { attack_pressed = true, connected = true }
		for k, v in pairs(extra or {}) do t[k] = v end
		D.step(t)
		seq[i] = (D.s.ev.swing_start and D.s.atk or "-") .. (D.s.mode == "airattack" and "*" or "")
		if i < n then
			local w = stop[D.s.atk] or 0
			while (D.s.mode == "attack" or D.s.mode == "airattack") and D.s.gfr < w do D.step({ connected = true }) end
		end
	end
	return table.concat(seq, " ")
end
local FROM = { a300 = 82, a301 = 54, a302 = 60, a330 = 84, a331 = 28 }

check.run("final_ground_chain", function()
	local D = new()
	check.eq(chain(D, 3, nil, FROM), "a301 a300 a302", "no enemy: the fallbacks, then E302")
	D = new()
	local near = { combo_ctx = { targets = { { dist = 150, cos = 0.5, dy = -50, h = 80 } } } }
	check.eq(chain(D, 3, near, FROM), "a301 a300 a303", "an enemy beside him (the Inner cone leaves out straight ahead, as base Sora's rows): E303")
	D = new()
	check.eq(chain(D, 1, { combo_ctx = { targets = { { dist = 300, cos = 1, dy = -50, h = 80 } }, lock = 1 } }, FROM), "a300", "a lock at 300 cm: the dash")
	D = new()
	check.eq(chain(D, 1, { combo_ctx = { targets = { { dist = 300, cos = 1, dy = -300, h = 80 } }, lock = 1,
		aim = { dx = 0, dz = 300, dist = 300, dy = -300, radius = 30 } } }, FROM), "a331*", "a high lock: the leap")
end)

check.run("final_air_chain", function()
	for enemy, want in pairs({ [true] = "a303*", [false] = "a332*" }) do
		local D = new()
		D.step({ jump_pressed = true, jump_down = true }); D.steps(30, { jump_down = true })
		local ctx = enemy and { combo_ctx = { targets = { { dist = 150, cos = 0.5, dy = -50, h = 80 } } } } or nil
		local got = chain(D, 3, ctx, FROM)
		check.eq(got, (enemy and "a330* a331* " or "a331* a330* ") .. want)
	end
end)

check.run("final_e303_holds_in_the_air", function()
	local D = new()
	D.step({ jump_pressed = true, jump_down = true }); D.steps(40, { jump_down = true })
	D.step({ attack_pressed = true })
	D.s.atk, D.s.gfr = "a303", 14
	D.step()
	local y = D.B.y
	D.steps(20)
	check.eq(D.s.ev.hold, true); check.near(D.B.y, y, 1e-9)
end)

-- E212 (DATA slot 160, range 3 from GFR 6 to its end): his Aerial Recovery stops rising at GFR 6 and then falls from rest; the others' A212 is the
-- plain arc. With or without the air finishers (kh2sora_feature_airfinish), as the glide
check.run("final_recovery_holds_its_height", function()
	local function run(form, fin)
		local D = new(form)
		D.base.airfinish = fin
		Loco.hit(D.s, { react = 4, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false })
		D.w = { on_ground = true, got_dz = 0, req_dz = 0 }
		D.steps(7)
		for _ = 1, 20 do -- each form's own first GFR for it
			D.step({ jump_pressed = true, jump_down = true, aerialrec = true })
			if D.s.mode == "airrecover" then break end
		end
		check.eq(D.s.mode, "airrecover")
		local at = { [D.s.gfr] = D.B.y }
		while D.s.mode == "airrecover" do D.step(); at[D.s.mode == "airrecover" and D.s.gfr or 30] = D.B.y end
		return at, D
	end
	for _, fin in ipairs({ true, false }) do
		local at, D = run(5, fin)
		check.eq(at[4] > at[2], true, "it rises first")
		for g = 6, 28, 2 do check.near(at[g], at[4], 1e-9, "GFR " .. g) end
		check.eq(D.s.mode, "fall")
		local y = at[28]
		local d0 = y - at[30]
		check.eq(d0 >= 0 and d0 < 2, true, "from rest, not at FallMax: " .. d0)
		for _ = 1, 4 do local b = D.B.y; D.step(); check.eq(b - D.B.y < 10, true) end
		for _, form in ipairs({ 0, 1, 4 }) do
			local o = run(form, fin)
			check.eq(math.abs(o[20] - o[8]) > 5, true, "form " .. form .. " keeps its arc")
		end
	end
end)

check.run("final_two_finisher_windows", function()
	for _, t in ipairs({ { 59, false }, { 60, true }, { 71, true }, { 72, false }, { 90, false }, { 122, true }, { 138, true } }) do
		check.eq(Combo.motion_info("a302", t[1], 5, true).allow_finisher, t[2], "E302 GFR " .. t[1])
	end
end)
