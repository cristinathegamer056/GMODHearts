-- Quick Run (wisdom task 6): core/qrun.lua and Loco's modes qrun / qrun_end. Numbers: our notes W6.
local check = require("lib.check")
local QRun = require("kh2sora.core.qrun")
local Loco = require("kh2sora.core.loco")
local Combo = require("kh2sora.core.combo")
local Stick = require("kh2sora.core.stick")
local Pack = require("kh2sora.core.loco_pack")
local AnimPick = require("kh2sora.core.animpick")
local fixture = require("fixtures.combat_ref")

Combo.set_data(fixture)
Combo.set_data(fixture.wisdom, 2)
local root = {}
for k, v in pairs(require("fixtures.root_ref")) do root[k] = v end
root.roll = { z = {} } -- made up: 8 cm a GFR
for g = 0, 52 do root.roll.z[g] = 8 * g end
Loco.set_root(root)

local PI = math.pi
local FWD, SIDE = Stick.read(0, 1), Stick.read(1, 0)
local function len(v) return math.sqrt(v.x * v.x + v.z * v.z) end

-- a floor at 0 for z <= edgeZ, a wall at wallZ; lv = Wisdom's LV
local function new(form, lv, opts)
	local D = { s = Loco.new(0), B = { x = 0, y = 0, z = 0 }, W = opts or {}, w = nil }
	D.s.form = form
	D.base = { drive_on = true, qrun_on = true, kh2clock = false, roll_level = 3, guard_on = true,
		form_lv = { [1] = 7, [2] = lv or 1, [4] = 7 } }
	function D.step(t)
		local inp = {}
		for k, v in pairs(D.base) do inp[k] = v end
		for k, v in pairs(t or {}) do inp[k] = v end
		if inp.attack_pressed then inp.combo_ctx = inp.combo_ctx or { targets = {} } end
		local req = Loco.step(D.s, inp, D.w)
		local m, y0 = req.move, D.B.y
		D.B.x, D.B.z = D.B.x + m.x, D.B.z + m.z
		if D.W.wallZ and D.B.z > D.W.wallZ then D.B.z = D.W.wallZ end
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
	return D
end
local PRESS = { roll_pressed = true, roll_down = true, stick = FWD }
local HOLD = { roll_down = true, stick = FWD }

-- ---------------------------------------------------------------- pure
check.run("order_wisdom", function()
	local w = { stick = true, square = false, roll_level = 3, roll_motion = false, qrun_level = 1 }
	check.eq(QRun.order(w), "qrun"); w.stick = false
	check.eq(QRun.order(w), "qrun", "a neutral stick too: no ptya Id 11, and step 7 does not test the stick")
	w.qrun_level = 0
	check.eq(QRun.order(w), nil)
end)

check.run("order_base", function()
	local function o(stick, roll, q) return QRun.order({ stick = stick, square = true, roll_level = roll, roll_motion = true, qrun_level = q }) end
	check.eq(o(true, 3, 3), "roll", "the roll is asked first"); check.eq(o(true, 0, 1), "qrun")
	check.eq(o(false, 3, 3), "square"); check.eq(o(false, 0, 1), "square"); check.eq(o(true, 0, 0), nil)
	check.eq(QRun.order({ stick = true, square = true, roll_level = 3, roll_motion = false, qrun_level = 1 }), "qrun", "no roll motion")
end)

check.run("rows_by_level", function()
	local time, speed, brake, inv = { 14, 18, 40, 40 }, { 30, 34, 38, 38 }, { 0.94, 0.95, 0.96, 0.98 }, { 0, 8, 12, 16 }
	for lv = 1, 4 do
		local r = QRun.row(lv)
		check.eq(r.time, time[lv]); check.eq(r.speed, speed[lv]); check.eq(r.brake, brake[lv]); check.eq(r.iframes, inv[lv])
		check.eq(r.stop, 0.93)
	end
	check.eq(QRun.row(9).speed, 38, "clamped"); check.eq(QRun.row(0), nil); check.eq(QRun.row(nil), nil)
end)

-- ---------------------------------------------------------------- Loco
check.run("wisdom_press_is_qrun", function()
	local D = new(2, 1)
	local req = D.step(PRESS)
	check.eq(D.s.mode, "qrun"); check.eq(req.anim, "qrun"); check.eq(D.s.ev.qrun_start, 1); check.eq(D.s.ev.roll_refused, nil)
	check.near(D.s.vel.z, 30 * 0.94, 1e-9); check.near(D.B.z, 2 * 30 * 0.94, 1e-9)
end)

check.run("qrun_neutral_heading", function()
	local D = new(2, 7)
	D.s.yaw, D.s.want_yaw = 1, 1
	D.step({ roll_pressed = true, roll_down = true, cam_yaw = -2 })
	check.eq(D.s.mode, "qrun"); check.near(D.s.yaw, 1, 1e-9)
	check.near(D.s.vel.x, math.sin(1) * 38 * 0.98, 1e-9); check.near(D.s.vel.z, math.cos(1) * 38 * 0.98, 1e-9)
end)

check.run("qrun_camera_relative_and_no_steering", function()
	local D = new(2, 5)
	D.step({ roll_pressed = true, roll_down = true, stick = FWD, cam_yaw = PI / 2 })
	check.near(D.s.yaw, PI / 2, 1e-9, "faces it at once (EXE)")
	for _ = 1, 10 do D.step({ roll_down = true, stick = SIDE }) end
	check.near(D.s.yaw, PI / 2, 1e-9); check.near(D.s.vel.z, 0, 1e-9)
end)

check.run("qrun_held_timer_and_brake", function()
	for _, clock in ipairs({ false, true }) do
		local D = new(2, 5)
		D.base.kh2clock = clock
		D.step(PRESS)
		local n = 1
		while D.s.mode == "qrun" do
			check.near(len(D.s.vel), 38 * 0.96 ^ n, 1e-9)
			D.step(HOLD); n = n + 1
		end
		check.eq(D.s.mode, "qrun_end"); check.eq(D.s.ev.qrun_end, "time")
		check.eq(n, 21, "40 GFR = 20 steps, clock " .. tostring(clock))
		check.near(len(D.s.vel), 38 * 0.96 ^ 20 * 0.93, 1e-9, "the stop brake")
		n = 0
		while D.s.mode == "qrun_end" do D.step(HOLD); n = n + 1 end
		check.eq(n == 18 or n == 17, true, "A151's 36 GFR, got " .. n)
		check.eq(D.s.mode, "run", "then the stick")
	end
end)

check.run("qrun_release", function()
	local D = new(2, 5)
	D.step(PRESS); D.step(HOLD); D.step(HOLD)
	D.step({ stick = FWD })
	check.eq(D.s.mode, "qrun_end"); check.eq(D.s.ev.qrun_end, "release")
	-- a tap shorter than a step: Square is already up on the press's own step: one step of it, then the stop
	D = new(2, 5)
	D.step({ roll_pressed = true, stick = FWD })
	check.eq(D.s.mode, "qrun"); D.step({ stick = FWD }); check.eq(D.s.mode, "qrun_end")
end)

check.run("qrun_takes_no_command", function()
	local D = new(2, 5)
	D.step(PRESS)
	for _ = 1, 30 do
		D.step({ roll_down = true, roll_pressed = true, attack_pressed = true, jump_pressed = true, stick = SIDE })
		check.eq(D.s.mode == "qrun" or D.s.mode == "qrun_end", true, D.s.mode)
		check.eq(D.s.ev.jump_start, nil); check.eq(D.s.ev.swing_start, nil); check.eq(D.s.ev.qrun_start, nil)
	end
end)

-- review I3: A151's frame trigger 16 @28 writes the command lock 24, but KH2 wipes +0xb94 on the next frame that has no range 0 / 1 / 2
-- (EXE: the countdown tests +0x18c & 0x1c, EXE), and A151 has only the ranges 3 and 14 (DATA slot 818): nothing of it is left
-- when A151 is over, so Attack works at once. (A350 / A300-A302 fire theirs on the last frame, so that one lives on.)
check.run("qrun_end_leaves_no_command_lock", function()
	local D = new(2, 5)
	D.step(PRESS); D.step({})
	while D.s.mode == "qrun_end" do D.step({}) end
	check.eq(D.s.cmd_lock, 0)
	D.step({ attack_pressed = true })
	check.eq(D.s.mode, "attack")
end)

check.run("base_roll_first", function()
	local D = new(0, 7)
	D.step(PRESS)
	check.eq(D.s.mode, "roll"); check.eq(D.s.ev.roll_start, true)
end)

check.run("base_no_roll_level", function()
	local D = new(0, 3)
	D.base.roll_level = 0
	D.step(PRESS)
	check.eq(D.s.mode, "qrun"); check.eq(D.s.ev.qrun_start, 1, "Wisdom LV3 = 2, base one less")
	D = new(0, 2)
	D.base.roll_level = 0
	D.step(PRESS)
	check.eq(D.s.mode, "run", "LV2: not learned yet")
	D = new(0, 7)
	D.step({ roll_pressed = true, roll_down = true })
	check.eq(D.s.mode, "guard", "the stick at rest: the Guard")
end)

check.run("from_roll", function()
	for _, clock in ipairs({ false, true }) do
		local D = new(0, 7)
		D.base.kh2clock = clock
		D.step({ roll_pressed = true, roll_down = true, stick = SIDE })
		local yaw = D.s.yaw
		while D.s.mode == "roll" and D.s.gfr < 20 do
			D.step({ roll_down = true, stick = FWD })
			if D.s.mode == "roll" then check.eq(D.s.gfr < 10, true, "trigger 34 @10") end
		end
		check.eq(D.s.mode, "qrun"); check.eq(D.s.ev.qrun_start, 3); check.near(D.s.yaw, yaw, 1e-9, "along the roll")
		check.near(len(D.s.vel), 38 * 0.96, 1e-9)
	end
	-- released before it / pressed again after it / not learned: the roll goes on
	for i, t in ipairs({ { 7, 8 }, { 7, 12 }, { 2, 0 } }) do
		local D = new(0, t[1])
		D.step(PRESS)
		for _ = 1, 16 do
			local g = D.s.gfr + 2
			D.step({ roll_down = (i == 1 and g < t[2]) or (i == 2 and g >= t[2]) or i == 3, stick = FWD })
		end
		check.eq(D.s.mode, "roll", "case " .. i)
	end
end)

check.run("qrun_ledge_hold", function()
	-- Review Focus 3: A150 and A151 0..28 NO_GRAVITY: over the edge he keeps his height, then falls from there
	local D = new(2, 5, { edgeZ = 100 })
	D.step(PRESS)
	local fell
	for _ = 1, 60 do
		D.step(HOLD)
		if D.s.mode == "fall" then fell = true break end
		check.near(D.B.y, 0, 1e-9, D.s.mode .. " " .. D.s.gfr)
	end
	check.eq(fell, true); check.eq(D.s.ev.walkoff, true); check.eq(D.B.z > 600, true, "far past the edge")
	local y = D.B.y
	D.step(HOLD)
	check.eq(D.B.y < y, true)
end)

check.run("qrun_wall_stop", function()
	local D = new(2, 5, { wallZ = 60 })
	D.step(PRESS)
	for _ = 1, 45 do D.step(HOLD) end
	check.near(D.B.z, 60, 1e-9); check.eq(D.s.mode, "run")
end)

check.run("qrun_off_mid", function()
	-- Review Focus 2: the feature (or the growth, on a Revert at a low LV) gone mid-run: over at once
	local D = new(2, 5)
	D.step(PRESS); D.step(HOLD)
	D.step({ qrun_on = false })
	check.eq(D.s.mode, "idle"); check.eq(D.s.ev.qrun_end, "off")
	D = new(2, 1)
	D.step(PRESS); D.step({ roll_down = true, drive = { seq = 1, form = 0 } })
	check.eq(D.s.form, 0); check.eq(D.s.mode, "idle")
	D = new(2, 7)
	D.step(PRESS); D.step({ roll_down = true, drive = { seq = 1, form = 0 } })
	check.eq(D.s.mode, "qrun", "base Sora has it too (LV3): it goes on")
end)

check.run("qrun_iframes", function()
	local D = new(2, 7)
	D.step(PRESS)
	check.eq(D.s.iframes, 14)
	for _ = 1, 7 do D.step(HOLD) end
	check.eq(D.s.iframes, 0)
	D = new(2, 1)
	D.step(PRESS)
	check.eq(D.s.iframes, 0, "QR1 has none")
end)

check.run("qrun_hit_cuts_it", function()
	local D = new(2, 1)
	D.step(PRESS); D.step(HOLD)
	D.step({ hit = { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = -1 }, low = false }, roll_down = true })
	check.eq(D.s.mode == "qrun", false); check.eq(D.s.mode == "qrun_end", false)
end)

check.run("qrun_moving_start_drops_momentum", function()
	local D = new(2, 1)
	for _ = 1, 60 do D.step({ stick = FWD }) end
	D.step({ roll_pressed = true, roll_down = true, stick = SIDE })
	check.near(D.s.vel.z, 0, 1e-9, "the velocity IS the dash"); check.near(math.abs(D.s.vel.x), 30 * 0.94, 1e-9)
end)

check.run("square_parity", function()
	-- qrun_on false / nil: Square is main's (base: roll / Guard; Valor: refused / B330; Wisdom: refused)
	Combo.set_data(fixture.valor, 1)
	for _, form in ipairs({ 0, 1 }) do
		for _, stick in ipairs({ FWD, Stick.read(0, 0) }) do
			local A, B = new(form, 7), new(form, 7)
			A.base.qrun_on, B.base.qrun_on = nil, form == 1 -- (Valor has no Quick Run with it on either)
			for i = 1, 40 do
				local t = { roll_pressed = i % 13 == 1, roll_down = true, stick = stick }
				A.step(t); B.step(t)
				check.eq(A.s.mode, B.s.mode); check.eq(A.s.atk, B.s.atk); check.near(A.B.z, B.B.z, 0)
				check.eq(A.s.mode == "qrun", false)
			end
		end
	end
	Combo.set_data(nil, 1)
	local D = new(2, 7)
	D.step({ roll_pressed = true, stick = FWD, qrun_on = false })
	check.eq(D.s.ev.roll_refused, "form")
end)

-- ---------------------------------------------------------------- pack / anim
check.run("qrun_pack", function()
	check.eq(Pack.mode_id("adodge"), 21, "appended"); check.eq(Pack.mode_id("item"), 22); check.eq(Pack.mode_id("qrun"), 24); check.eq(Pack.mode_id("qrun_end"), 25)
	local A, B = new(2, 5), new(2, 5)
	A.step(PRESS); B.step(PRESS)
	for i = 1, 45 do
		local s = Pack.unpack(Pack.pack(B.s))
		for k in pairs(s) do B.s[k] = s[k] end
		A.step(HOLD); B.step(HOLD)
		check.eq(B.s.mode, A.s.mode, "step " .. i); check.near(B.s.vel.z, A.s.vel.z, 1e-9)
	end
end)

check.run("qrun_anim", function()
	check.eq(AnimPick.length("qrun"), 60); check.eq(AnimPick.length("qrun_end"), 36)
	check.near(AnimPick.frame("qrun", 70), 10, 1e-9, "loops whole"); check.near(AnimPick.frame("qrun_end", 90) > 34 and 1 or 0, 1, 0)
	local tr = AnimPick.new()
	AnimPick.track(tr, "run", 4, 0)
	check.eq(AnimPick.track(tr, "qrun", 0, 0).seq, "qrun")
	check.eq(AnimPick.track(tr, "qrun_end", 0, 0).seq, "qrun_end_b8", "blend 8 (EXE)")
end)
