-- Wisdom Form in core/loco.lua, core/combo.lua, core/attack.lua, core/target.lua (wisdom task 5): KH2's momentum (range 42), moving
-- while shooting (range 41), the hover, his own jump row. Numbers: our notes W2b / W3 / W5.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Combo = require("kh2sora.core.combo")
local Stick = require("kh2sora.core.stick")
local Forms = require("kh2sora.core.forms")
local Target = require("kh2sora.core.target")
local Pack = require("kh2sora.core.loco_pack")
local fixture = require("fixtures.combat_ref")

Combo.set_data(fixture)
Combo.set_data(fixture.wisdom, 2)
Loco.set_root(require("fixtures.root_ref"))

local PI = math.pi
local FWD, SIDE, REST = Stick.read(0, 1), Stick.read(1, 0), Stick.read(0, 0)
local function len(v) return math.sqrt(v.x * v.x + v.z * v.z) end

-- flat floor at 0 (none past edgeZ), as tests/test_attack.lua
local function new(form, opts)
	local D = { s = Loco.new(0), B = { x = 0, y = 0, z = 0 }, W = opts or {}, w = nil }
	D.s.form = form
	D.base = { drive_on = true, adodge_on = true, kh2clock = false, form_lv = { [1] = 1, [2] = 1, [4] = 1 } }
	function D.step(t)
		local inp = {}
		for k, v in pairs(D.base) do inp[k] = v end
		for k, v in pairs(t or {}) do inp[k] = v end
		if inp.attack_pressed then inp.combo_ctx = inp.combo_ctx or { targets = {} } end
		local req = Loco.step(D.s, inp, D.w)
		local m, y0 = req.move, D.B.y
		D.B.x, D.B.z = D.B.x + m.x, D.B.z + m.z
		local f = (D.W.edgeZ and D.B.z > D.W.edgeZ) and -1000 or 0
		local y, gnd = y0, false
		if req.air then
			y = y0 + m.y
			if y <= f then y, gnd = f, true end
		elseif y0 - f <= 50 then
			y, gnd = f, true
		end
		D.B.y = y
		D.w = { on_ground = gnd, got_dz = y - y0, req_dz = req.air and m.y or 0 }
		return req
	end
	function D.steps(n, t) for _ = 1, n do D.step(t) end end
	return D
end

-- ---------------------------------------------------------------- momentum
check.run("momentum_ramp", function()
	local D = new(2)
	for n = 1, 20 do
		D.step({ stick = FWD })
		check.near(D.s.vel.z, 12 * (1 - 0.85 ^ n), 1e-9, "step " .. n)
		check.eq(D.s.mode, "run")
	end
	check.near(D.s.ev.carry.target, 12, 1e-9)
end)

check.run("momentum_coast", function()
	local D = new(2)
	D.steps(200, { stick = FWD })
	for n = 1, 30 do
		D.step()
		check.near(D.s.vel.z, 12 * 0.97 ^ n, 1e-6, "step " .. n); check.eq(D.s.mode, "idle", "he stands and glides")
	end
	check.near(D.s.vel.z / 12, 0.4, 0.005, "40 % left 1 s after the release (PHYS_REF 10)")
end)

check.run("momentum_turn_drifts", function()
	-- the stick to the side: the old speed fades by 0.85 a step, the new one grows (no instant change of direction)
	local D = new(2)
	D.steps(200, { stick = FWD })
	D.step({ stick = SIDE })
	check.near(D.s.vel.z, 12 * 0.85, 1e-6); check.near(math.abs(D.s.vel.x), 12 * 0.15, 1e-6)
end)

check.run("momentum_land_coast", function()
	for _, form in ipairs({ 2, 0 }) do
		local D = new(form)
		D.steps(60, { stick = FWD })
		D.step({ stick = FWD, jump_pressed = true, jump_down = true })
		for _ = 1, 80 do
			D.step({ stick = FWD, jump_down = true })
			if D.s.mode == "land" then break end
		end
		check.eq(D.s.mode, "land")
		if form == 0 then
			check.near(len(D.s.vel), 0, 1e-9, "base stops dead")
		else
			local v = len(D.s.vel)
			check.eq(v > 5, true, "Wisdom coasts")
			for _ = 1, 5 do
				D.step({ stick = FWD }) -- Land GFR 2..10: the stick does nothing yet
				check.near(len(D.s.vel), v * 0.97, 1e-9); v = len(D.s.vel)
			end
			D.step({ stick = FWD })
			check.eq(D.s.mode, "run"); check.near(len(D.s.vel), v * 0.85 + 12 * 0.15, 1e-6)
		end
	end
end)

check.run("momentum_other_forms_unchanged", function()
	for form, v in pairs({ [0] = 8, [1] = 12, [4] = 10 }) do
		local D = new(form)
		D.step({ stick = FWD })
		check.near(D.s.vel.z, v, 1e-9, "at once"); check.eq(D.s.ev.carry, nil)
		D.step()
		check.eq(D.s.vel.z, 0, "dead stop")
	end
end)

check.run("momentum_without_the_tables", function()
	-- a client without gen/wisdom_combat.lua still predicts his gliding (the loco motions carry range 42 whole: DATA)
	Combo.set_data(nil, 2)
	local D = new(2)
	D.steps(3, { stick = FWD })
	check.near(D.s.vel.z, 12 * (1 - 0.85 ^ 3), 1e-9)
	Combo.set_data(fixture.wisdom, 2)
end)

check.run("momentum_replay", function()
	-- Review Focus 4: a client that replays from the packed state gets the same speed
	local A, B = new(2), new(2)
	for i = 1, 5 do A.step({ stick = FWD }); B.step({ stick = FWD }) end
	local s = Pack.unpack(Pack.pack(B.s))
	for k in pairs(s) do B.s[k] = s[k] end
	for i = 6, 14 do
		local t = { stick = i % 3 == 0 and SIDE or (i % 3 == 1 and REST or FWD) }
		A.step(t); B.step(t)
		check.near(B.s.vel.x, A.s.vel.x, 1e-9, "x " .. i); check.near(B.s.vel.z, A.s.vel.z, 1e-9, "z " .. i)
	end
end)

check.run("momentum_revert_off", function()
	-- Review Focus 2 / 4: a Revert mid-glide = base Sora's instant speed; the form's ConVar going 0 the same
	local D = new(2)
	D.steps(60, { stick = FWD })
	D.step({ stick = FWD, drive = { seq = 1, form = 0 } })
	check.eq(D.s.form, 0)
	D.step({ stick = FWD }) -- (the Revert's own step read the stick before the queue, as Valor's)
	check.near(D.s.vel.z, 8, 1e-9)
	D = new(2)
	D.steps(60, { stick = FWD })
	D.step({ drive_on = false })
	check.eq(D.s.ev.revert, "off"); check.eq(len(D.s.vel), 0)
end)

-- ---------------------------------------------------------------- jump row
check.run("wisdom_jump_row", function()
	for _, clock in ipairs({ false, true }) do
		local D = new(2)
		D.base.kh2clock = clock
		D.step({ jump_pressed = true, jump_down = true, stick = FWD })
		local launch, top, from = nil, 0, nil
		for _ = 1, 80 do
			D.step({ jump_down = true, stick = FWD })
			if D.s.ev.launch then launch = D.s.gfr end
			if launch and not from and D.s.no_steer == 0 and D.s.gfr >= 11 then from = D.s.gfr end
			top = math.max(top, D.B.y)
			if D.s.mode == "land" then break end
		end
		check.eq(launch == 7 or launch == 8, true, "frame trigger 0 @7: the first step at or past it, got " .. tostring(launch))
		check.eq(from == 11 or from == 12, true, "the stick from GFR 11, got " .. tostring(from))
		check.near(top, 185, 1, "the same arc as base")
	end
end)

check.run("base_jump_row_unchanged", function()
	for _, clock in ipairs({ false, true }) do
		local D = new(0)
		D.base.kh2clock = clock
		D.step({ jump_pressed = true, jump_down = true })
		local n = 0
		repeat D.step({ jump_down = true }); n = n + 1 until D.s.ev.launch
		check.eq(n, 2, "base: the second step (GFR 4 / 5)")
	end
end)

-- ---------------------------------------------------------------- shooting
check.run("motion_info_move_keep", function()
	local a, b = Combo.motion_info("a300", 45, 2, true), Combo.motion_info("a300", 46, 2, true)
	check.eq(a.move, true); check.eq(b.move, false); check.eq(a.keep, true); check.eq(b.keep, true)
	local c = Combo.motion_info("a303", 9, 2, true)
	check.eq(c.move, false); check.eq(Combo.motion_info("a303", 10, 2, true).move, true)
	local base = Combo.motion_info("a300", 5)
	check.eq(base.move, false); check.eq(base.keep, false)
	check.eq(Combo.motion_info("nope", 5, 2, true).move, nil)
end)

check.run("wisdom_move_while_shooting", function()
	local D = new(2)
	D.steps(60, { stick = FWD })
	local v = D.s.vel.z
	D.step({ stick = FWD, attack_pressed = true })
	check.eq(D.s.mode, "attack"); check.eq(D.s.atk, "a300")
	check.near(D.s.vel.z, v * 0.85 + 12 * 0.15, 1e-6, "the shot keeps his speed")
	while D.s.gfr < 44 do
		local x = D.B.x
		D.step({ stick = SIDE })
		check.eq(math.abs(D.B.x - x) > 0.5, true, "he slides to the side, GFR " .. D.s.gfr)
	end
	D.step({ stick = SIDE }) -- GFR 46: range 41 is over
	v = D.s.vel.x
	D.step({ stick = SIDE })
	check.near(D.s.vel.x, v * 0.97, 1e-9, "no range 41: he only coasts")
	check.eq(D.s.mode, "attack")
end)

check.run("wisdom_no_base_root", function()
	-- base Sora's A300 root track (150 cm forward) is not Wisdom's: standing, he shoots in place
	local D = new(2)
	D.step({ attack_pressed = true })
	D.steps(20)
	check.eq(D.s.mode, "attack"); check.near(D.B.z, 0, 1e-9)
	-- his own table, when the build has one
	Loco.set_root({ a300 = { z = { [0] = 0, 0, 4, 4 } } }, 2)
	D = new(2)
	D.step({ attack_pressed = true }); D.steps(4)
	check.near(D.B.z, 4, 1e-9)
	Loco.set_root(nil, 2)
	D = new(0)
	D.step({ attack_pressed = true }); D.steps(20)
	check.eq(D.B.z > 10, true, "base keeps its own")
end)

check.run("wisdom_faces_the_target_while_sliding", function()
	-- the turn window aims him; the stick moves him but does not turn him away from the target (GUESS)
	local D = new(2)
	local aim = { dx = 0, dz = 400, dist = 400 }
	D.step({ attack_pressed = true, stick = SIDE, combo_ctx = { targets = {}, aim = aim } })
	for _ = 1, 15 do
		D.step({ stick = SIDE, combo_ctx = { targets = {}, aim = aim } })
	end
	check.near(D.s.yaw, 0, 0.02, "faces the target"); check.eq(math.abs(D.B.x) > 50, true, "and slides")
	D = new(2)
	D.step({ attack_pressed = true, stick = SIDE })
	D.steps(15, { stick = SIDE })
	check.near(math.abs(D.s.yaw), PI / 2, 1e-6, "no target: the stick turns him")
end)

check.run("wisdom_ground_chain", function()
	local function chain(connected)
		local D, seq = new(2), {}
		D.base.form_limits = { [2] = Forms.limits(2, {}) }
		D.step({ attack_pressed = true })
		seq[1] = D.s.atk
		for _ = 1, 2 do
			while D.s.gfr < 36 do D.step({ connected = connected or nil }) end
			D.step({ attack_pressed = true, connected = connected or nil })
			seq[#seq + 1] = D.s.gfr == 0 and D.s.atk or "-"
		end
		return table.concat(seq, " ")
	end
	check.eq(chain(true), "a300 a300 a303", "two shots, then the finisher")
end)

check.run("wisdom_finisher_ends_the_chain", function()
	local D = new(2)
	D.step({ attack_pressed = true })
	D.s.atk, D.s.d74, D.s.d75, D.s.gfr = "a303", 3, 1, 90
	D.s.connected = true
	for _ = 1, 10 do
		D.step({ attack_pressed = true })
		check.eq(D.s.atk, "a303"); check.eq(D.s.ev.swing_start, nil, "one finisher, no range 11")
	end
end)

check.run("wisdom_air_shot", function()
	-- C330: a hop of 14, held GFR 16..40 (also with kh2sora_feature_airfinish 0), no chain, the next Attack a new one
	local D = new(2)
	D.step({ jump_pressed = true, jump_down = true })
	D.steps(12, { jump_down = true })
	D.step({ attack_pressed = true, airfinish = false })
	check.eq(D.s.mode, "airattack"); check.eq(D.s.atk, "a330")
	while D.s.gfr < 14 do D.step() end
	local y = D.B.y
	for _ = 1, 12 do
		D.step({ attack_pressed = true, connected = true })
		check.eq(D.s.ev.hold, true, "hold GFR " .. D.s.gfr); check.near(D.B.y, y, 1e-9); check.eq(D.s.swing, 1, "no chain")
	end
	D.step()
	check.eq(D.s.ev.hold, nil); check.eq(D.B.y < y, true, "then he falls")
end)

check.run("wisdom_air_steer", function()
	local D = new(2)
	D.step({ jump_pressed = true, jump_down = true })
	D.steps(12, { jump_down = true })
	D.step({ attack_pressed = true })
	D.steps(10, { stick = FWD })
	check.eq(D.s.vel.z > 1, true, "range 41 over the whole air shot: the air rule steers him")
	D = new(0)
	D.step({ jump_pressed = true, jump_down = true })
	D.steps(12, { jump_down = true })
	D.step({ attack_pressed = true })
	local v = D.s.vel.z
	D.step({ stick = FWD })
	check.eq(D.s.vel.z <= v, true, "base: none")
end)

check.run("hover_other_forms_unchanged", function()
	-- Valor's A332 has range 3 too: with airfinish 0 it does not hold, as on main
	Combo.set_data(fixture.valor, 1)
	local D = new(1)
	D.step({ jump_pressed = true, jump_down = true })
	D.steps(12, { jump_down = true })
	D.step({ attack_pressed = true })
	D.s.atk, D.s.gfr = "a332", 20
	D.step()
	check.eq(D.s.ev.hold, nil)
	D.step({ airfinish = true })
	check.eq(D.s.ev.hold, true)
	Combo.set_data(nil, 1)
end)

-- ---------------------------------------------------------------- auto target
check.run("auto_range_and_time_form", function()
	local S = { x = 0, y = 0, z = 0 }
	local c = { { id = 1, x = 0, y = 0, z = 500, r = 30, h = 80 } }
	check.eq((Target.auto(c, S, 0)), nil, "base: 300 cm")
	check.eq((Target.auto(c, S, 0, nil, 0, false, 2, Forms.param(2, "autoRange"))), 1, "Wisdom: 800 cm")
	local id, hold = Target.auto(c, S, 0, 1, 0, true, 2, 800, Forms.param(2, "autoTime"))
	check.eq(id, 1); check.eq(hold, 6, "held 8 GFR after a turn window")
	id, hold = Target.auto(c, S, 0, 1, 0, true, 2, 800)
	check.eq(hold, 58, "nil = base's 60")
end)
