-- Tests for core/roll.lua and Loco's `roll` mode (phase 2 task 3). Ref = KH2 notes 6.2.
-- The root table is a FIXTURE with the Ref values (z[1] 23.06, z[24] 438.42, z[52] 435.37); the real one is gen/.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Roll = require("kh2sora.core.roll")
local Stick = require("kh2sora.core.stick")
local Params = require("kh2sora.core.params")

local function fixture()
	local z = { [0] = 0, 23.0648 }
	for g = 2, 24 do z[g] = 23.0648 + (438.42 - 23.0648) * (g - 1) / 23 end
	for g = 25, 52 do z[g] = 438.42 + (435.37 - 438.42) * (g - 24) / 28 end
	local zero = {}
	for g = 0, 52 do zero[g] = 0 end
	return { roll = { z = z, x = zero, y = zero } }
end
Loco.set_root(fixture())

-- flat floor at 0; `edge_from_gfr`: from the step whose roll gfr >= this, the floor is gone (air requests fall)
local function new_body() return { x = 0, y = 0, z = 0 } end
local function mover(B, req, nofloor)
	local m = req.move
	local y0 = B.y
	local y, gnd = y0, false
	if req.air then
		y = y0 + m.y
		if nofloor then gnd = false elseif y <= 0 then y, gnd = 0, true end
	else
		if nofloor then y, gnd = y0, false else y, gnd = 0, true end
	end
	B.x, B.z, B.y = B.x + m.x, B.z + m.z, y
	return { on_ground = gnd, got_dz = y - y0, req_dz = req.air and m.y or 0 }
end

local FWD = Stick.read(0, 1)
local NEUTRAL = Stick.read(0, 0)

-- a roll started from a running Sora; returns state, body, last world
local function start_roll(level, stick)
	local s = Loco.new(0)
	local B, w = new_body(), nil
	local req = Loco.step(s, { stick = stick or FWD, roll_pressed = true, roll_level = level or 1, cam_yaw = 0 }, w)
	w = mover(B, req)
	return s, B, w
end

local function run(s, B, w, n, input, nofloor_from)
	for i = 1, n do
		local req = Loco.step(s, input, w)
		w = mover(B, req, nofloor_from and s.gfr >= nofloor_from)
	end
	return w
end

check.run("test_roll_distance: flat, level 1: 12 steps 438.42, 26 steps 435.37", function()
	local s, B, w = start_roll(1)
	check.eq(s.mode, "roll")
	w = run(s, B, w, 11, { roll_level = 1 })
	check.near(B.z, 438.42, 0.01)
	check.near(B.x, 0, 1e-9)
	w = run(s, B, w, 14, { roll_level = 1 })
	check.near(B.z, 435.37, 0.01)
	check.eq(s.mode, "roll")
	run(s, B, w, 1, { roll_level = 1 })
	check.eq(s.mode, "idle")
	check.near(B.z, 435.37, 0.01)
end)

check.run("test_roll_no_steer: stick turned mid-roll leaves the yaw", function()
	local s, B, w = start_roll(1, Stick.read(1, 0)) -- +x = yaw +pi/2
	local y0 = s.yaw
	check.near(y0, math.pi / 2, 1e-6)
	w = run(s, B, w, 8, { stick = Stick.read(-1, 0), roll_level = 1 })
	check.eq(s.yaw, y0)
	check.eq(s.mode, "roll")
	check.near(B.z, 0, 1e-6)
	check.eq(B.x > 100, true)
end)

check.run("test_roll_free_at_36: jump at GFR 34 ignored, at 36 jumps", function()
	local s, B, w = start_roll(1)
	w = run(s, B, w, 16, { roll_level = 1 }) -- gfr 32
	check.eq(s.gfr, 32)
	w = run(s, B, w, 1, { jump_pressed = true, jump_down = true, roll_level = 1 }) -- gfr 34
	check.eq(s.gfr, 34)
	check.eq(s.mode, "roll")
	run(s, B, w, 1, { jump_pressed = true, jump_down = true, roll_level = 1 }) -- gfr 36
	check.eq(s.mode, "jump")
	check.eq(s.ev.jump_start, true)
end)

check.run("test_roll_free_at_36: stick and roll press also leave at 36, not before", function()
	local s, B, w = start_roll(1)
	w = run(s, B, w, 17, { stick = FWD, roll_level = 1 }) -- gfr 34, stick held: still rolling
	check.eq(s.mode, "roll")
	w = run(s, B, w, 1, { stick = FWD, roll_level = 1 })
	check.eq(s.mode, "run")
	local s2, B2, w2 = start_roll(1)
	w2 = run(s2, B2, w2, 17, { stick = FWD, roll_pressed = true, roll_level = 1 })
	check.eq(s2.gfr, 34)
	check.eq(s2.ev.roll_start, nil)
	run(s2, B2, w2, 1, { stick = FWD, roll_pressed = true, roll_level = 1 })
	check.eq(s2.mode, "roll")
	check.eq(s2.gfr, 0)
	check.eq(s2.ev.roll_start, true)
end)

check.run("test_roll_level0: no roll", function()
	local s = Loco.new(0)
	Loco.step(s, { stick = FWD, roll_pressed = true, roll_level = 0 }, nil)
	check.eq(s.mode, "run")
	check.eq(s.iframes, 0)
	local s2 = Loco.new(0)
	Loco.step(s2, { stick = FWD, roll_pressed = true }, nil)
	check.eq(s2.mode, "run")
end)

check.run("test_roll_iframes: level 1 10 -> 0 after 5 steps; level 3: 24; counts in every mode", function()
	local s, B, w = start_roll(1)
	check.eq(s.iframes, 8) -- the start step is one step
	w = run(s, B, w, 4, { roll_level = 1 })
	check.eq(s.iframes, 0)
	local s3 = Loco.new(0)
	Roll.start(s3, { stick = FWD, cam_yaw = 0 }, 3)
	check.eq(s3.iframes, 24)
	check.eq(Roll.can_start(Loco.new(0), { stick = FWD }, 4), true)
	-- counts down outside the roll too
	local s5 = Loco.new(0)
	s5.iframes = 5
	Loco.step(s5, {}, nil)
	check.eq(s5.iframes, 3)
	Loco.step(s5, {}, nil)
	Loco.step(s5, {}, nil)
	check.eq(s5.iframes, 0)
end)

check.run("test_roll_over_edge: floor gone at GFR 6: stays roll, forward + falling y; GFR 34 -> fall", function()
	local s, B, w = start_roll(1)
	local zprev
	for i = 1, 40 do
		zprev = B.z
		local req = Loco.step(s, { roll_level = 1 }, w)
		w = mover(B, req, s.gfr >= 6 or s.mode == "fall")
		if s.mode == "roll" and s.gfr >= 10 and s.gfr < 22 then
			check.eq(req.air, true, "air request gfr " .. s.gfr)
			check.eq(req.move.y < 0, true, "falling y gfr " .. s.gfr)
			check.eq(req.move.z > 0, true, "forward gfr " .. s.gfr)
		end
		if s.gfr == 34 and s.mode == "roll" then error("roll at gfr 34 airborne") end
		if s.mode == "fall" then break end
	end
	check.eq(s.mode, "fall")
	check.eq(B.y < 0, true)
end)

check.run("test_roll_over_edge: landing inside 0..34 is no Land, roll goes on", function()
	local s, B, w = start_roll(1)
	for i = 1, 8 do
		local req = Loco.step(s, { roll_level = 1 }, w)
		w = mover(B, req, s.gfr == 6) -- one step without a floor, then it is back
		check.eq(s.mode, "roll", "step " .. i)
	end
	check.eq(s.ev.landed, nil)
end)

check.run("test_roll_neutral_stick: no roll", function()
	local s = Loco.new(0)
	Loco.step(s, { stick = NEUTRAL, roll_pressed = true, roll_level = 1 }, nil)
	check.eq(s.mode, "idle")
	check.eq(Roll.can_start(Loco.new(0), { stick = Stick.read(0.15, 0.1) }, 1), false) -- drift
	check.eq(Roll.can_start(Loco.new(0), { stick = FWD }, 1), true)
	check.eq(Roll.can_start(Loco.new(0), {}, 1), false)
end)

check.run("test_roll_from_land: land GFR 10 refused, GFR 12 allowed; air refused", function()
	local s = Loco.new(0)
	s.mode, s.gfr = "land", 10
	check.eq(Roll.can_start(s, { stick = FWD }, 1), false)
	s.gfr = 12
	check.eq(Roll.can_start(s, { stick = FWD }, 1), true)
	s.mode = "fall"
	check.eq(Roll.can_start(s, { stick = FWD }, 1), false)
	s.mode, s.gfr = "jump", 0
	check.eq(Roll.can_start(s, { stick = FWD }, 1), false)
	s.mode, s.gfr = "roll", 34
	check.eq(Roll.can_start(s, { stick = FWD }, 1), false)
	s.gfr = 36
	check.eq(Roll.can_start(s, { stick = FWD }, 1), true)
	-- through a real step: land step 5 (GFR 10) refuses, step 6 (GFR 12) rolls
	local L = Loco.new(0)
	L.mode, L.gfr, L.land_age = "land", 0, 0
	for i = 1, 5 do
		Loco.step(L, { stick = FWD, roll_pressed = true, roll_level = 1 }, { on_ground = true, got_dz = 0, req_dz = 0 })
		check.eq(L.mode, "land", "step " .. i)
	end
	Loco.step(L, { stick = FWD, roll_pressed = true, roll_level = 1 }, { on_ground = true, got_dz = 0, req_dz = 0 })
	check.eq(L.mode, "roll")
end)

check.run("Roll.step_move: clamped at the table end", function()
	local r = fixture().roll
	check.near(Roll.step_move(0, r), r.z[2], 1e-9)
	check.near(Roll.step_move(50, r), r.z[52] - r.z[50], 1e-9)
	check.eq(Roll.step_move(52, r), 0)
	check.eq(Roll.step_move(60, r), 0)
end)

check.run("roll state packs: pack / unpack between every step = the same roll (mode id 7, iframes, roll_air)", function()
	local Pack = require("kh2sora.core.loco_pack")
	check.eq(Pack.mode_id("roll"), 7)
	local function go(packed)
		local s, B, w = start_roll(2)
		local out = {}
		for i = 1, 30 do
			if packed then s = Pack.unpack(Pack.pack(s)) end
			local req = Loco.step(s, { roll_level = 2 }, w)
			w = mover(B, req, s.gfr >= 6 and s.gfr < 20)
			out[i] = { B.x, B.y, B.z, s.mode, s.gfr, s.iframes, s.roll_air }
		end
		return out
	end
	local a, b = go(false), go(true)
	for i = 1, #a do
		for j = 1, 7 do check.eq(b[i][j], a[i][j], "step " .. i .. " col " .. j) end
	end
end)

check.run("test_roll_edge_carry: air roll move = root + capped carry (8 cm/GFR, airBrake); the Fall goes on forward", function()
	local r = fixture().roll
	local s, B, w = start_roll(1)
	local brake = Params.airBrake.value
	local carry, started = 0, false
	local zprev = B.z
	for i = 1, 40 do
		local gfr_before = s.gfr
		local was_air = s.roll_air
		local req = Loco.step(s, { roll_level = 1 }, w)
		if s.roll_air and s.mode == "roll" then
			if not started then
				started = true
				carry = 8 -- last ground step (about 40 cm/GFR) capped at walkoffCarryMax
			end
			carry = carry * brake
			check.near(req.move.z, Roll.step_move(s.gfr, r) + carry * 2, 1e-6, "z gfr " .. s.gfr)
			check.near(req.move.x, 0, 1e-9)
		end
		w = mover(B, req, s.gfr >= 6 or s.mode == "fall")
		if s.mode == "fall" then
			-- first Fall step: horizontal move is forward (the carry), not the root curve's backward drift
			local req2 = Loco.step(s, { roll_level = 1 }, w)
			check.eq(req2.move.z > 0, true, "fall forward")
			check.near(req2.move.z, carry * brake * brake * 2, 1e-6, "fall carries the capped carry")
			break
		end
	end
	check.eq(started, true)
	check.eq(s.mode, "fall")
end)

-- ---------------------------------------------------------------- phase 2 minors
local Hit3 = { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false }

check.run("test_roll_hit: iframes ignore a hit; after them a ground roll flinches, an air roll air-flinches", function()
	local s, B, w = start_roll(1)
	check.eq(Loco.hit(s, Hit3), false)
	check.eq(s.mode, "roll")
	-- iframes 10 GFR: gone after 5 steps; the floor goes at GFR 12
	local s2, B2, w2 = start_roll(1)
	w2 = run(s2, B2, w2, 5, { roll_level = 1 })
	check.eq(s2.iframes, 0)
	check.eq(s2.mode, "roll")
	check.eq(Loco.hit(s2, Hit3), "flinch")
	check.eq(s2.mode, "flinch")
	local s3, B3, w3 = start_roll(1)
	w3 = run(s3, B3, w3, 8, { roll_level = 1 }, 12)
	check.eq(s3.roll_air, true)
	check.eq(s3.iframes, 0)
	check.eq(Loco.hit(s3, Hit3), "airflinch")
	check.eq(s3.mode, "airflinch")
end)

check.run("test_roll_walkoff_drop: a grounded roll step's drop feeds the walk-off after GFR 34", function()
	local s = start_roll(1)
	local flat = { on_ground = true, got_dz = 0, req_dz = 0 }
	for _ = 1, 16 do Loco.step(s, { roll_level = 1 }, flat) end
	check.eq(s.gfr, 32)
	Loco.step(s, { roll_level = 1 }, { on_ground = true, got_dz = -3, req_dz = 0 }) -- GFR 34 step, a 3 cm step-down
	Loco.step(s, { roll_level = 1 }, { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(s.mode, "fall")
	check.eq(s.ev.walkoff, true)
	check.near(s.air, 3 / Params.physStep.value / Params.gravity.value + Params.physStep.value, 1e-9) -- continues the 3 cm drop, + this step
end)

check.run("test_roll_stepup_clears_air: on_ground with got > 0 ends the roll's air state", function()
	local s, B, w = start_roll(1)
	local req = Loco.step(s, { roll_level = 1 }, w)
	w = mover(B, req)
	req = Loco.step(s, { roll_level = 1 }, w)
	mover(B, req)
	Loco.step(s, { roll_level = 1 }, { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(s.roll_air, true)
	Loco.step(s, { roll_level = 1 }, { on_ground = true, got_dz = 2, req_dz = 0 }) -- a step-up
	check.eq(s.roll_air, false)
	check.eq(s.mode, "roll")
	check.eq(s.ev.landed, nil)
end)

check.run("test_roll_from_hurt_free: roll accepted on the same step as jump (flinch 50, blowland 40)", function()
	local function at(mode, gfr, press)
		local s = Loco.new(0)
		Loco.hit(s, { react = 4, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false })
		s.mode, s.gfr, s.anim = mode, gfr, nil
		s.blow = { vxz = 0, vy = -1, minxz = 0, x = 0, y = 0, frames = 30 }
		Loco.step(s, { stick = FWD, cam_yaw = 0, roll_level = 1, roll_pressed = press == "roll",
			jump_pressed = press == "jump", jump_down = true }, { on_ground = true, got_dz = 0, req_dz = 0 })
		return s
	end
	for _, c in ipairs({ { "flinch", 48 }, { "blowland", 38 } }) do
		check.eq(at(c[1], c[2], "jump").mode, "jump", c[1] .. " jump")
		check.eq(at(c[1], c[2], "roll").mode, "roll", c[1] .. " roll")
		check.eq(at(c[1], c[2] - 2, "roll").mode, c[1], c[1] .. " roll one step early refused")
	end
end)

-- sound plan fix wave (final review M5): every mode start moves s.mseq, also a restart of the same mode at GFR 0..2
-- that ModeGFR alone cannot show to a client (cl_sound.lua keys motion instances on KS_mseq)
check.run("test_mode_seq: a mode change, a re-hit flinch and a new roll each move mseq; packed and unpacked", function()
	local s = Loco.new(0)
	check.eq(s.mseq, 0)
	check.eq(Loco.hit(s, Hit3), "flinch")
	local a = s.mseq
	check.eq(a, 1)
	check.eq(Loco.hit(s, Hit3), "flinch") -- re-hit at flinch GFR 0: same mode, new instance
	check.eq(s.mode, "flinch")
	check.eq(s.gfr, 0)
	check.eq(s.mseq, a + 1)
	local r = Loco.new(0)
	Roll.start(r, { stick = FWD, cam_yaw = 0 }, 1)
	Roll.start(r, { stick = FWD, cam_yaw = 0 }, 1)
	check.eq(r.mseq, 2)
	check.eq(Loco.next_seq({ mseq = 65535 }), 0)
	check.eq(Loco.next_seq({}), 1)
	local Pack = require("kh2sora.core.loco_pack")
	check.eq(Pack.unpack(Pack.pack(s)).mseq, a + 1)
end)

-- s8: the roll level ConVar (default 3) -> level; level 3 = KH2 Dodge Roll LV3 (24 i-frames); level 0 refuses
check.run("test_roll_level3: clamp_level 0..4; level 3 starts a roll with 24 i-frames; level 0 / nil refuse", function()
	check.eq(Roll.clamp_level(3), 3)
	check.eq(Roll.clamp_level(-2), 0)
	check.eq(Roll.clamp_level(9), 4)
	check.eq(Roll.clamp_level(2.7), 2)
	check.eq(Roll.clamp_level(nil), 0)
	check.eq(Roll.clamp_level("x"), 0)
	check.eq(Roll.clamp_level(0 / 0), 0)
	local s = start_roll(3)
	check.eq(s.mode, "roll")
	check.eq(s.iframes, 22) -- 24 less the start step's 2 GFR
	local r = Loco.new(0)
	Roll.start(r, { stick = FWD, cam_yaw = 0 }, 3)
	check.eq(r.iframes, 24)
	local t = Loco.new(0)
	local B, w = new_body(), nil
	Loco.step(t, { stick = FWD, roll_pressed = true, roll_level = 0, cam_yaw = 0 }, w)
	check.eq(t.mode == "roll", false)
	Loco.step(t, { stick = FWD, roll_pressed = true, cam_yaw = 0 }, w)
	check.eq(t.mode == "roll", false)
end)
