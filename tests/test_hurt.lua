-- Tests for core/hurt.lua and Loco's hurt modes (phase 2 task 4). Ref = KH2 notes 8.1-8.9.
local check = require("lib.check")
local Hurt = require("kh2sora.core.hurt")
local Loco = require("kh2sora.core.loco")
local Stick = require("kh2sora.core.stick")
local Params = require("kh2sora.core.params")

local G, FALLMAX = Params.gravity.value, Params.fallMax.value
local FWD = Stick.read(0, 1)
local DEF = 32767

-- ---------------------------------------------------------------- pure maths
check.run("test_push_table: P 50 / 100 / 200 / 400 -> 41 / 90 / 191 / 391 cm in 16 / 22 / 29 / 36 GFR", function()
	for _, c in ipairs({ { 50, 41, 16 }, { 100, 90, 22 }, { 200, 191, 29 }, { 400, 391, 36 } }) do
		local p = Hurt.push_start(c[1])
		local steps = 0
		while p.v ~= 0 and steps < 100 do
			Hurt.push_step(p)
			steps = steps + 1
		end
		check.near(p.total, c[2], 1, "cm P " .. c[1])
		check.near(p.frames, c[3], 1, "GFR P " .. c[1])
	end
	local p = Hurt.push_start(200)
	check.near(Hurt.push_step(p), 38, 0.01, "first step 20 + 18")
end)

local function flat(up, out)
	local b = Hurt.blow_start(up, out)
	local peak = 0
	for _ = 1, 500 do
		Hurt.blow_step(b, G, FALLMAX)
		peak = math.max(peak, b.y)
		if b.y <= 0 then break end
	end
	return b.frames, peak, b.x
end

check.run("test_blow_flat: 24/40 60 146 446; 15/60 48 81 596; 10/70 38 48 626; 4/50 20 12 357", function()
	for _, c in ipairs({ { 24, 40, 60, 146, 446 }, { 15, 60, 48, 81, 596 }, { 10, 70, 38, 48, 626 }, { 4, 50, 20, 12, 357 } }) do
		local f, peak, x = flat(c[1], c[2])
		check.eq(f, c[3], "frames " .. c[1])
		check.near(peak, c[4], 1, "peak " .. c[1])
		check.near(x, c[5], 1, "out " .. c[1])
	end
end)

check.run("hurt helpers: class table, flinch power, blow speeds, anim names", function()
	check.eq(Hurt.class(0), 0)
	check.eq(Hurt.class(1), 1)
	check.eq(Hurt.class(0x0C), 1)
	check.eq(Hurt.class(2), 2)
	for _, r in ipairs({ 3, 6, 8, 10, 0x0D, 0x10, 0x12 }) do check.eq(Hurt.class(r), 3, "r" .. r) end
	for _, r in ipairs({ 4, 7, 9, 0x0B, 0x0F, 0x11 }) do check.eq(Hurt.class(r), 4, "r" .. r) end
	check.eq(Hurt.class(5), 5)
	check.eq(Hurt.class(0x0E), 6) -- its own class (Ref 8.1: motions 23 / 24 + push); Loco treats it as 3
	check.eq(Hurt.class(99), 0)
	check.eq(Hurt.flinch_power(DEF, 3), 200)
	check.eq(Hurt.flinch_power(100, 3), 100)
	check.eq(Hurt.flinch_power(DEF, 0x0C), 100)
	check.eq(Hurt.flinch_power(DEF, 0x0D), 100)
	check.eq(Hurt.flinch_power(-50, 3), -50)
	local u, o = Hurt.blow_speeds(DEF, DEF)
	check.eq(u, 24); check.eq(o, 40)
	u, o = Hurt.blow_speeds(0, 0)
	check.eq(u, 24); check.eq(o, 40)
	u, o = Hurt.blow_speeds(15, 60)
	check.eq(u, 15); check.eq(o, 60)
	check.eq(Hurt.anim("flinch", true, true), "flinch_f_low")
	check.eq(Hurt.anim("blowland", false, false), "blow_b_land")
end)

-- ---------------------------------------------------------------- Loco hurt modes
local function mover(B, req)
	local m = req.move
	local y0 = B.y
	local y, gnd = y0, false
	if req.air then
		y = y0 + m.y
		if y <= 0 then y, gnd = 0, true end
	else
		y, gnd = 0, true
	end
	B.x, B.z, B.y = B.x + m.x, B.z + m.z, y
	return { on_ground = gnd, got_dz = y - y0, req_dz = req.air and m.y or 0 }
end

local function new_run(yaw)
	return Loco.new(yaw or 0), { x = 0, y = 0, z = 0 }, { on_ground = true, got_dz = 0, req_dz = 0 }
end

local function go(s, B, w, n, input)
	local req
	for _ = 1, n do
		req = Loco.step(s, input or {}, w)
		w = mover(B, req)
	end
	return w, req
end

local function hit(s, react, dir, extra)
	local h = { react = react, ks1 = DEF, ks2 = DEF, dir = dir or { x = 0, z = 1 }, low = false }
	for k, v in pairs(extra or {}) do h[k] = v end
	return Loco.hit(s, h)
end

check.run("test_flinch_front_back: dot(facing, dir) < 0 -> front; low variants; facing unchanged", function()
	local s = Loco.new(0)
	hit(s, 3, { x = 0, z = -1 })
	check.eq(s.mode, "flinch")
	check.eq(s.anim, "flinch_f")
	local s2 = Loco.new(0)
	hit(s2, 3, { x = 0, z = 1 })
	check.eq(s2.anim, "flinch_b")
	local s3 = Loco.new(0)
	hit(s3, 3, { x = 0, z = -1 }, { low = true })
	check.eq(s3.anim, "flinch_f_low")
	local s4 = Loco.new(0)
	hit(s4, 3, { x = 1, z = 0 }, { low = true })
	check.eq(s4.anim, "flinch_b_low") -- sideways: dot 0 is not front
	local s5, B, w = new_run(0.7)
	hit(s5, 3, { x = 0, z = -1 })
	go(s5, B, w, 5)
	check.eq(s5.yaw, 0.7)
end)

check.run("test_flinch_control: stick ignored until GFR 50, then walk/run; push 191 cm", function()
	local s, B, w = new_run(0)
	hit(s, 3, { x = 0, z = 1 })
	w = go(s, B, w, 24, { stick = FWD, cam_yaw = 0 })
	check.eq(s.gfr, 48)
	check.eq(s.mode, "flinch")
	go(s, B, w, 1, { stick = FWD, cam_yaw = 0 }) -- GFR 50: control is back (the new mode's clock restarts)
	check.eq(s.mode, "run")
	check.near(B.z, 190.6 + 16, 1, "pushed 190.6 + the first run step (8 cm/GFR x 2)")
	check.near(B.x, 0, 1e-9)
	-- the run starts only now: the last step's move is a run step, not the stick moving earlier
	local s2, B2, w2 = new_run(0)
	hit(s2, 3, { x = 0, z = 1 })
	go(s2, B2, w2, 24, { stick = FWD, cam_yaw = 0 })
	check.near(B2.z, 190.6, 1, "no run steps before 50")
end)

check.run("test_class_rules: 0 none, 1 push only, 2 flinch no push, 5 flinch no push, 0x0E = class 3", function()
	local s, B, w = new_run(0)
	check.eq(hit(s, 0), "none")
	check.eq(s.mode, "idle")
	check.eq(hit(s, 1), "push")
	check.eq(s.mode, "idle")
	go(s, B, w, 20)
	check.near(B.z, 191, 1, "class 1 pushes")
	check.eq(s.mode, "idle")
	local s2, B2, w2 = new_run(0)
	check.eq(hit(s2, 2), "flinch")
	go(s2, B2, w2, 10)
	check.eq(s2.mode, "flinch")
	check.eq(B2.z, 0)
	local s3, B3, w3 = new_run(0)
	check.eq(hit(s3, 0x0E), "flinch")
	go(s3, B3, w3, 20)
	check.near(B3.z, 191, 1, "r 0x0E")
	-- master review I2: react 5 = a catch; its ks1 / ks2 are hold radii (EXE), so Sora flinches and is not pushed
	s3, B3, w3 = new_run(0)
	check.eq(hit(s3, 5), "flinch")
	go(s3, B3, w3, 20)
	check.eq(B3.z, 0, "r5: no push")
	local s4, B4, w4 = new_run(0) -- react 0x0C halves P
	hit(s4, 0x0C)
	go(s4, B4, w4, 20)
	check.near(B4.z, 90, 1, "0x0C half")
end)

check.run("test_hurt_iframes: hit at iframes 2 ignored, at 0 applies", function()
	local s = Loco.new(0)
	s.iframes = 2
	check.eq(hit(s, 3), false)
	check.eq(s.mode, "idle")
	s.iframes = 0
	check.eq(hit(s, 3), "flinch")
	check.eq(s.mode, "flinch")
end)

-- a Sora in the air: jump from the floor and run to the fall
local function in_air()
	local s, B, w = new_run(0)
	w = go(s, B, w, 1, { jump_pressed = true, jump_down = true })
	local n = 0
	while s.mode ~= "fall" and n < 100 do
		w = go(s, B, w, 1, { jump_down = true })
		n = n + 1
	end
	return s, B, w
end

check.run("test_airflinch_peak: new 50 cm arc from the hit point, faces the attack, then fall", function()
	local s, B, w = in_air()
	local y0 = B.y
	check.eq(y0 > 100, true)
	hit(s, 3, { x = 1, z = 0 }) -- from +x push: attacker at -x; facing 0 -> back
	check.eq(s.mode, "airflinch")
	check.eq(s.anim, "airflinch_b")
	check.near(s.yaw, -math.pi / 2, 1e-9) -- faces the attacker (opposite the push)
	local peak, x0 = y0, B.x
	local fell_at
	for i = 1, 60 do
		w = go(s, B, w, 1)
		peak = math.max(peak, B.y)
		if s.mode == "fall" and not fell_at then fell_at = s.gfr end
		if s.mode == "land" then break end
	end
	check.near(peak - y0, 50, 0.5, "peak above the hit point")
	check.eq(s.mode, "land")
	check.eq(B.x - x0 > 30, true, "carried along the hit")
	check.near(B.z, 0, 1e-9)
	check.eq(fell_at ~= nil, true)
	local s2 = in_air()
	hit(s2, 3, { x = 0, z = -1 })
	check.eq(s2.anim, "airflinch_f")
	local s3, B3, w3 = in_air()
	hit(s3, 3, { x = 0, z = -1 })
	w3 = go(s3, B3, w3, 18)
	check.eq(s3.mode, "fall") -- GFR 36 reached
	local s4, B4, w4 = in_air()
	hit(s4, 3, { x = 0, z = -1 })
	go(s4, B4, w4, 17)
	check.eq(s4.gfr, 34)
	check.eq(s4.mode, "airflinch")
end)

local function blow_run(react, dir, extra)
	local s, B, w = new_run(0)
	hit(s, react, dir, extra)
	return s, B, w
end

check.run("test_blow_land_control: blow lands, free at landing GFR 40", function()
	local s, B, w = blow_run(4, { x = 0, z = 1 })
	check.eq(s.mode, "blow")
	check.eq(s.anim, "blow_b") -- pushed along the facing = hit from behind
	local peak = 0
	local n = 0
	while s.mode == "blow" and n < 100 do
		w = go(s, B, w, 1, { stick = FWD, cam_yaw = 0 })
		peak = math.max(peak, B.y)
		n = n + 1
	end
	check.eq(s.mode, "blowland")
	check.eq(s.anim, "blow_b_land")
	check.near(peak, 146, 1.5)
	check.near(B.z, 446, 1.5)
	check.eq(n, 31) -- 30 steps of flight, the landing found on the 31st
	check.eq(s.gfr, 2)
	check.eq(s.ev.landed, true)
	w = go(s, B, w, 18, { stick = FWD, cam_yaw = 0 })
	check.eq(s.gfr, 38)
	check.eq(s.mode, "blowland")
	go(s, B, w, 1, { stick = FWD, cam_yaw = 0 })
	check.eq(s.mode, "run") -- GFR 40 of the landing
	check.eq(s.ev.land_free, true)
end)

check.run("blow facing: from the front faces the attacker (blow_f); from behind along the hit (blow_b)", function()
	local s = blow_run(4, { x = 0, z = -1 })
	check.eq(s.anim, "blow_f")
	check.near(s.yaw, 0, 1e-9) -- facing +z, the attacker is at +z: already facing it
	local s2 = Loco.new(0)
	Loco.hit(s2, { react = 4, ks1 = DEF, ks2 = DEF, dir = { x = 1, z = 0 }, low = false })
	check.eq(s2.anim, "blow_b")
	check.near(s2.yaw, math.pi / 2, 1e-9) -- along the hit
	local s3 = Loco.new(0)
	Loco.hit(s3, { react = 4, ks1 = 15, ks2 = 60, dir = { x = 0, z = -1 }, low = false })
	check.eq(s3.anim, "blow_f")
	check.near(s3.yaw, 0, 1e-9)
	local s4 = Loco.new(math.pi / 2) -- facing +x, hit pushes toward -x: front, turns to face the attacker (+x)
	Loco.hit(s4, { react = 4, ks1 = DEF, ks2 = DEF, dir = { x = -1, z = 0 }, low = false })
	check.eq(s4.anim, "blow_f")
	check.near(s4.yaw, math.pi / 2, 1e-9)
end)

check.run("test_hurt_rehit: blow in blow restarts airtime; class 3 in blow = air flinch; in blow land = flinch", function()
	local s, B, w = blow_run(4, { x = 0, z = 1 })
	w = go(s, B, w, 10)
	check.eq(s.gfr, 20)
	check.eq(hit(s, 4, { x = 1, z = 0 }), "blow")
	check.eq(s.mode, "blow")
	check.eq(s.gfr, 0)
	check.eq(s.blow.frames, 0)
	check.eq(B.y > 50, true)
	w = go(s, B, w, 4)
	check.eq(hit(s, 3, { x = 0, z = 1 }), "airflinch")
	check.eq(s.mode, "airflinch")
	local s2, B2, w2 = blow_run(4, { x = 0, z = 1 })
	local n = 0
	while s2.mode ~= "blowland" and n < 100 do
		w2 = go(s2, B2, w2, 1)
		n = n + 1
	end
	check.eq(hit(s2, 3, { x = 0, z = 1 }), "flinch")
	check.eq(s2.mode, "flinch")
	check.eq(s2.gfr, 0)
	local s3, B3, w3 = blow_run(4, { x = 0, z = 1 })
	n = 0
	while s3.mode ~= "blowland" and n < 100 do
		w3 = go(s3, B3, w3, 1)
		n = n + 1
	end
	check.eq(hit(s3, 4, { x = 0, z = 1 }), "blow")
	check.eq(s3.mode, "blow")
	-- a flinch restarts on a new hit
	local s4, B4, w4 = new_run(0)
	hit(s4, 3)
	go(s4, B4, w4, 10)
	hit(s4, 3, { x = 0, z = -1 })
	check.eq(s4.gfr, 0)
	check.eq(s4.anim, "flinch_f")
end)

check.run("hurt from other states: running, jump, roll air all react; no jump out of a flinch", function()
	local s, B, w = new_run(0)
	go(s, B, w, 4, { stick = FWD, cam_yaw = 0 })
	check.eq(s.mode, "run")
	hit(s, 3)
	check.eq(s.mode, "flinch")
	go(s, B, w, 1)
	check.eq(s.vel.z > 5, true) -- the push moves him (19 cm/GFR at P 200)
	local s2, B2, w2 = new_run(0)
	hit(s2, 3)
	w2 = go(s2, B2, w2, 3, { jump_pressed = true, jump_down = true })
	check.eq(s2.mode, "flinch")
	-- CHANGED (final review item 3): the jump take-off (GFR 0..3, still on the ground) is NOT the air (Ref 8.3: airborne =
	-- the ACTION flag, the take-off is not the JUMP action): a hit there is a ground flinch with push, no 50 cm hop.
	local s3, B3, w3 = new_run(0)
	go(s3, B3, w3, 1, { jump_pressed = true, jump_down = true })
	check.eq(s3.mode, "jump"); check.eq(s3.takeoff > 0, true)
	hit(s3, 3)
	check.eq(s3.mode, "flinch")
	check.eq(s3.push.v > 0, true)
	-- ...and once the take-off is over he is in the air: air flinch
	local s4, B4, w4 = new_run(0)
	w4 = go(s4, B4, w4, 8, { jump_pressed = true, jump_down = true })
	check.eq(s4.takeoff <= 0, true)
	hit(s4, 3)
	check.eq(s4.mode, "airflinch")
end)

-- ---------------------------------------------------------------- phase 2 minors
local function blowland_state(dir)
	local s = Loco.new(0)
	Loco.hit(s, { react = 4, ks1 = DEF, ks2 = DEF, dir = dir, low = false })
	s.mode, s.gfr, s.anim = "blowland", 0, nil
	s.anim = Hurt.anim("blowland", s.hfront, s.hlow)
	return s
end

check.run("test_blowland_no_input: plays to its end (blow_f_land 50 GFR, blow_b_land 52); stick leaves at 40", function()
	local ground = { on_ground = true, got_dz = 0, req_dz = 0 }
	for _, c in ipairs({ { { x = 0, z = -1 }, "blow_f_land", 50 }, { { x = 0, z = 1 }, "blow_b_land", 52 } }) do
		local s = blowland_state(c[1])
		check.eq(s.anim, c[2])
		for _ = 1, c[3] / 2 - 1 do Loco.step(s, {}, ground) end
		check.eq(s.mode, "blowland", c[2] .. " still playing at GFR " .. s.gfr)
		check.eq(s.gfr, c[3] - 2)
		Loco.step(s, {}, ground)
		check.eq(s.mode, "idle", c[2])
		check.eq(s.ev.land_free, true)
	end
	local s = blowland_state({ x = 0, z = 1 })
	for _ = 1, 19 do Loco.step(s, { stick = FWD, cam_yaw = 0 }, ground) end
	check.eq(s.mode, "blowland") -- GFR 38
	Loco.step(s, { stick = FWD, cam_yaw = 0 }, ground)
	check.eq(s.mode, "run") -- GFR 40
	local sj = blowland_state({ x = 0, z = 1 })
	for _ = 1, 19 do Loco.step(sj, {}, ground) end
	Loco.step(sj, { jump_pressed = true, jump_down = true }, ground)
	check.eq(sj.mode, "jump")
end)

check.run("test_blow_rehit_in_air_needs_world: a nil world after a blow re-hit in the air is an error", function()
	local s, B, w = in_air()
	Loco.hit(s, { react = 4, ks1 = DEF, ks2 = DEF, dir = { x = 0, z = 1 }, low = false })
	check.eq(s.gfr, 0)
	local ok = pcall(Loco.step, s, {}, nil)
	check.eq(ok, false)
	-- a blow from the ground still takes its first step without a world
	local g = Loco.new(0)
	Loco.hit(g, { react = 4, ks1 = DEF, ks2 = DEF, dir = { x = 0, z = 1 }, low = false })
	check.eq(pcall(Loco.step, g, {}, nil), true)
end)

-- Task 6 live (g1 H3): the glue applied a hit between steps, before the next step's collide added the last move's
-- height to state.y, so an air flinch hit while rising started its 50 cm arc one move low (peak +29.5 cm over the hit
-- point, a 5 cm dip on its first step). A hit passed as input.hit is applied inside Loco.step after collide.
local function rising()
	local s, B, w = new_run(0)
	w = go(s, B, w, 1, { jump_pressed = true, jump_down = true })
	local n = 0
	while (s.mode ~= "jump" or s.takeoff > 0 or s.air < 6) and n < 100 do
		w = go(s, B, w, 1, { jump_down = true })
		n = n + 1
	end
	return s, B, w
end

check.run("test_airflinch_rising_input_hit: a hit while rising (input.hit) peaks 50 cm over the hit point, no dip", function()
	local s, B, w = rising()
	check.eq(w.got_dz > 10, true, "still rising fast")
	local y0 = B.y
	local h = { react = 3, ks1 = DEF, ks2 = DEF, dir = { x = 1, z = 0 }, low = false }
	local req = Loco.step(s, { hit = h }, w)
	check.eq(s.hit_result, "airflinch")
	check.eq(s.ev.hit, true)
	check.eq(s.mode, "airflinch")
	check.eq(req.move.y >= 0, true, "first step does not dip")
	w = mover(B, req)
	local peak = math.max(y0, B.y)
	for _ = 1, 60 do
		w = go(s, B, w, 1)
		peak = math.max(peak, B.y)
		if s.mode == "land" then break end
	end
	check.near(peak - y0, 50, 0.5, "peak above the hit point")
end)

check.run("test_input_hit_on_landing_step: a hit on the step the world says landed is a ground flinch", function()
	local s, B, w = new_run(0)
	w = go(s, B, w, 1, { jump_pressed = true, jump_down = true })
	local n = 0
	while not w.on_ground or s.mode == "jump" and s.takeoff > 0 do
		w = go(s, B, w, 1, { jump_down = true })
		n = n + 1
		if n > 200 then break end
	end
	check.eq(s.mode ~= "land", true, "landing not collided yet")
	local req = Loco.step(s, { hit = { react = 3, ks1 = DEF, ks2 = DEF, dir = { x = 0, z = 1 }, low = false } }, w)
	check.eq(s.hit_result, "flinch")
	check.eq(s.mode, "flinch")
	check.eq(req.air, false)
end)

check.run("input.hit inside iframes: result false, mode kept; no hit = hit_result nil", function()
	local s, B, w = new_run(0)
	s.iframes = 4
	Loco.step(s, { hit = { react = 3, ks1 = DEF, ks2 = DEF, dir = { x = 0, z = 1 }, low = false } }, w)
	check.eq(s.hit_result, false)
	check.eq(s.mode, "idle")
	Loco.step(s, {}, w)
	check.eq(s.hit_result, nil)
end)

-- ---------------------------------------------------------------- ledge: the push's edge probe (Ref 16.5 / 21.3)
-- KH2 EXE: while a push is active, a grounded step is probed with its move lengthened by
-- 0.2 x R = 18 cm; no floor there = the step's move is cancelled and the push zeroed. Flinch pushes never knock Sora
-- off a ledge.
local EDGE = Params.edgeProbe.value

-- the toy mover with a ledge: floor for z <= edgeZ, nothing beyond. Mirrors sh_move.lua's apply + Loco.edge_stop.
local function ledge_mover(s, B, req, edgeZ)
	local m = req.move
	if not req.air and req.edge then
		local l = math.sqrt(m.x * m.x + m.z * m.z)
		if l > 0 and B.z + m.z + m.z / l * req.edge > edgeZ then
			Loco.edge_stop(s)
			return { on_ground = true, got_dz = 0, req_dz = 0, edge_stop = true }
		end
	end
	local y0 = B.y
	B.x, B.z = B.x + m.x, B.z + m.z
	if req.air then
		B.y = B.y + m.y
		local gnd = B.z <= edgeZ and B.y <= 0
		if gnd then B.y = 0 end
		return { on_ground = gnd, got_dz = B.y - y0, req_dz = m.y }
	end
	return { on_ground = B.z <= edgeZ, got_dz = 0, req_dz = 0 }
end

check.run("test_edge_request: a grounded step asks the edge probe only while a push is active", function()
	local s = Loco.new(0)
	local req = Loco.step(s, {}, nil)
	check.eq(req.edge, nil, "no push: no probe")
	hit(s, 3, { x = 0, z = 1 })
	req = Loco.step(s, {}, { on_ground = true, got_dz = 0, req_dz = 0 })
	check.eq(req.air, false)
	check.eq(req.edge, EDGE, "flinch push: probe 18 cm")
	local s2 = Loco.new(0)
	hit(s2, 1, { x = 0, z = 1 }) -- class 1: push only, the mode stays
	req = Loco.step(s2, { stick = FWD, cam_yaw = 0 }, nil)
	check.eq(req.edge, EDGE, "push-only while running: probe")
end)

check.run("test_edge_flinch_stops_at_ledge: the push never carries him off, push zeroed, flinch plays on", function()
	local s, B = Loco.new(0), { x = 0, y = 0, z = 0 }
	local w = { on_ground = true, got_dz = 0, req_dz = 0 }
	hit(s, 3, { x = 0, z = 1 })
	local stopped = 0
	for _ = 1, 24 do -- GFR 0..48: the flinch (free at 50)
		local req = Loco.step(s, {}, w)
		w = ledge_mover(s, B, req, 60)
		if w.edge_stop then stopped = stopped + 1 end
		check.eq(w.on_ground, true)
		check.eq(s.mode, "flinch")
	end
	check.eq(B.z <= 60, true, "stayed on the ledge: z " .. B.z)
	check.near(B.z, 38, 1e-6, "first step 38 moved, the second (+30.8, probe to 86.8) cancelled")
	check.eq(stopped, 1, "one stop: the push is zeroed, later steps ask no probe")
	check.eq(s.push.v, 0)
	check.eq(s.vel.x, 0); check.eq(s.vel.z, 0)
	check.eq(s.mode, "flinch")
end)

check.run("test_edge_push_only_while_running_stops: class 1 at a ledge cancels the step, then the run goes on", function()
	local s, B = Loco.new(0), { x = 0, y = 0, z = 0 }
	local w = { on_ground = true, got_dz = 0, req_dz = 0 }
	hit(s, 1, { x = 0, z = 1 })
	local req = Loco.step(s, { stick = FWD, cam_yaw = 0 }, w)
	w = ledge_mover(s, B, req, 40)
	check.eq(w.edge_stop, true)
	check.eq(B.z, 0, "the whole move is cancelled")
	check.eq(s.mode, "run")
	req = Loco.step(s, { stick = FWD, cam_yaw = 0 }, w)
	check.eq(req.edge, nil, "push zeroed: no probe, the run walks off normally")
end)

check.run("test_edge_far_from_ledge: no stop, the full push", function()
	local s, B = Loco.new(0), { x = 0, y = 0, z = 0 }
	local w = { on_ground = true, got_dz = 0, req_dz = 0 }
	hit(s, 3, { x = 0, z = 1 })
	for _ = 1, 25 do
		local req = Loco.step(s, {}, w)
		w = ledge_mover(s, B, req, 1000)
		check.eq(w.edge_stop, nil)
	end
	check.near(B.z, 190.6, 1)
end)

check.run("test_edge_blow_has_no_probe: a blow can throw him off", function()
	local s = Loco.new(0)
	hit(s, 4, { x = 0, z = 1 })
	local req = Loco.step(s, {}, nil)
	check.eq(req.edge, nil)
end)
