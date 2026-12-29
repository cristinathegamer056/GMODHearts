-- Tests for core/loco.lua: KH2 base Sora's ground / jump / fall / land (Task 10).
--
-- Ported from Dusklight Hearts tests (read-only):
--   test_kairiphys.cpp      section 1 (harness scenarios 286-332), section 2 (342-443), section 3 vanilla rules
--                           (573-609 Land, 621-631 turn persistence, 643-658 take-off, 659-681 walk-off, 809-826 air
--                           walls, 827-841 per-axis stick)
--   test_physics_ground.cpp 22-25 per-tick numbers, 47-50 instant start / stop, 59-68 turning
--   test_physics_jump.cpp   52-53 apex / short hop numbers, 65-97 the KH2 arc, running jump, tap / late / mid release,
--                           99-107 launch
--   test_physics_air.cpp    118-122 per-step numbers, 131-147 arc shape, 149-178 fall from rest + FallMax, 180-187
--                           walk-off carry, 189-207 air steering, 209-220 ceiling
--   test_kh2ctl.cpp         84-91 quick reversal (30 deg a tick), 100-148 jump_arc (take-off, Land lock),
--                           150-187 short_hop_and_ceiling, 189-209 walkoff
-- Dusklight's vanilla rules (kairiphys Van, feature.physics.vanilla) are the expected behaviour where Kairi and KH2
-- differ (our notes). "Ref" = Dusklight Hearts KH2 notes.
--
-- Step model: one Loco.step = one KH2 physics step = 2 GFR = one Dusklight tick. Loco reads the world result of the
-- previous move at the START of its step (Dusklight's kairiphys runs collide() at the END of a tick), so an event that
-- Dusklight reports from collide() on tick i (landed, walk-off, ceiling) shows here on step i + 1; positions after the
-- move of step i are the same. "Touchdown step" T below = the step whose move put the feet on the floor (Dusklight's
-- `land` tick); the first Loco step after it runs at Land GFR 0 (EXE: KH2 lands after the
-- frame's physics and the ACTION change resets the step timer, so the first IDLE step is the next frame).
-- Dusklight counts the touchdown as Land GFR 0 (5 still steps); KH2 plants 6 (our notes).
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Stick = require("kh2sora.core.stick")
local Params = require("kh2sora.core.params")

local PI = math.pi
local G = Params.gravity.value

-- ---------------------------------------------------------------- the toy world (as test_kairiphys.cpp 195-215)
-- Floor at floorY, none beyond x > edgeX (a drop to dropY); the head (y + 150) cannot pass ceilY; a wall at z = wallZ.
-- Air: the asked dy, clamped by the ceiling and the floor. Ground: the step-down snap reaches 50 cm, else "no floor"
-- (the body stays, on_ground false: KH2's collision sets no-floor, the walk-off runs on the next step).
local function world(o)
	o = o or {}
	return {
		floorY = o.floorY or 0,
		edgeX = o.edgeX or 1e9,
		dropY = o.dropY or -1000,
		ceilY = o.ceilY or 1e9,
		wallZ = o.wallZ or 1e9,
	}
end

local function floor_at(W, x)
	return x > W.edgeX and W.dropY or W.floorY
end

local function move_body(W, B, req)
	local m = req.move
	B.x = B.x + m.x
	B.z = math.min(B.z + m.z, W.wallZ)
	local f = floor_at(W, B.x)
	local y0 = B.y
	local y, grounded, ceil = y0, false, false
	if req.air then
		y = y0 + m.y
		if y + 150 > W.ceilY then
			y, ceil = W.ceilY - 150, true
		end
		if y <= f then
			y, grounded = f, true
		end
	elseif y0 - f <= 50 then
		y, grounded = f, true
	end
	B.y = y
	return { on_ground = grounded, got_dz = y - y0, req_dz = req.air and m.y or 0, ceiling = ceil }
end

-- pads(n): 0-based like the C++ vectors. A pad: r = stick tilt straight up (Stick.read(0, r)), yaw = camera yaw (so the
-- stick's world direction = yaw), held / pressed = the jump button.
local function pads(n, init)
	local p = {}
	for i = 0, n - 1 do
		p[i] = { r = 0, yaw = 0, held = false, pressed = false }
		if init then
			init(p[i], i)
		end
	end
	p.n = n
	return p
end

local function copy(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = v
	end
	return c
end

-- Runs the pads through Loco + the toy world. Rows (0-based): body position after the step's move, the mode / gfr /
-- yaw / arc clock after the step, the step's events and request.
local function run(W, p, opts)
	opts = opts or {}
	local s = Loco.new()
	local B = { x = 0, y = 0, z = 0 }
	local wr = { on_ground = true, got_dz = 0, req_dz = 0, ceiling = false }
	local rows = {}
	for i = 0, p.n - 1 do
		local pd = p[i]
		local stick = pd.sx and Stick.read(pd.sx, pd.sy) or Stick.read(0, pd.r)
		local req = Loco.step(s, { stick = stick, jump_down = pd.held, jump_pressed = pd.pressed, cam_yaw = pd.yaw }, wr)
		wr = move_body(W, B, req)
		rows[i] = {
			x = B.x, y = B.y, z = B.z, mode = s.mode, gfr = s.gfr, yaw = s.yaw, air = s.air,
			ev = copy(s.ev), req = req, vel = copy(s.vel), grounded = wr.on_ground,
		}
	end
	rows.n = p.n
	return rows, s
end

local function first(rows, fn, from)
	for i = from or 0, rows.n - 1 do
		if fn(rows[i], i) then
			return i
		end
	end
	return -1
end

local function peak(rows)
	local m, at = -1e9, -1
	for i = 0, rows.n - 1 do
		if rows[i].y > m then
			m, at = rows[i].y, i
		end
	end
	return m, at
end

-- touchdown step: the first step after `from` whose move ended on the floor in the air (a jump / fall's last move)
local function touchdown(rows, from)
	return first(rows, function(r)
		return r.req.air and r.grounded
	end, from)
end

local flat = world()

-- ================================================================ ground
-- test_physics_ground.cpp 22-25 / test_kh2ctl.cpp params_rows: per step run 16, walk 4, turn 30 deg.
-- Vanilla: run 8 / walk 2 cm/GFR (ref 1.1 lines 108-111, 28.1 lines 1598-1601; Params DATA prty).
check.run("ground: run 8 / walk 2 cm/GFR = 16 / 4 a step, turn 0.261799 rad/GFR", function()
	check.eq(Params.runSpeed.value, 8)
	check.eq(Params.walkSpeed.value, 2)
	check.eq(Params.physStep.value, 2)
	-- vanilla turn: DATA prty TurnSpeed 0.261799 (ref 12.1 line 912); Dusklight's kh2p rounds to 0.2618 (deviation 4)
	check.near(Params.turnSpeed.value, 0.261799, 1e-9)
	check.near(Params.turnSpeed.value * 2 * 180 / PI, 30.0, 1e-3)
end)

-- test_kairiphys.cpp 370-377 + test_kh2ctl.cpp 70-83 + test_physics_ground.cpp 47-50: instant start and stop.
-- Vanilla: IDLE physics v = intent dir x speed instantly, prty Accel / Brake 0 (ref 1.2 lines 116-117, 137).
check.run("ground: run 16 a step from the first step, dead stop on release", function()
	local p = pads(10, function(x, i)
		x.r = i < 5 and 1 or 0
	end)
	local rows = run(flat, p)
	check.near(rows[0].z, 16.0, 1e-3)
	check.near(rows[4].z - rows[3].z, 16.0, 1e-3)
	check.near(rows[5].z, rows[4].z, 1e-6) -- released: no coast
	check.near(rows[6].z, rows[5].z, 1e-6)
	check.eq(rows[0].mode, "run")
	check.eq(rows[5].mode, "idle")
	check.near(rows[0].vel.z, 8.0, 1e-6) -- vel in cm/GFR
end)

check.run("ground: walk 4 a step from the first step, inside the dead zone nothing", function()
	local p = pads(4, function(x, i)
		x.r = ({ 0.62, 0.62, 0.3, 0 })[i + 1]
	end)
	local rows = run(flat, p)
	check.near(rows[0].z, 4.0, 1e-3)
	check.eq(rows[0].mode, "walk")
	check.near(rows[1].z - rows[0].z, 4.0, 1e-3)
	check.near(rows[2].z, rows[1].z, 1e-6)
	check.eq(rows[2].mode, "idle")
end)

-- test_kh2ctl.cpp 84-91 (project decision: body turn 30 deg a tick) + test_physics_ground.cpp 59-68.
-- Vanilla: move = stick direction at once, body turns at TurnSpeed per GFR (ref 1.3 lines 141-146; 15.2).
check.run("ground: quick reversal moves the new way at once, body 30 deg a step, 180 in 6 steps", function()
	local p = pads(8, function(x)
		x.r, x.yaw = 1, PI
	end)
	local rows = run(flat, p)
	check.near(rows[0].z, -16.0, 1e-3)
	check.near(rows[0].x, 0.0, 1e-3)
	check.near(math.abs(rows[0].yaw), PI / 6, 1e-4)
	local n = first(rows, function(r)
		return math.abs(math.abs(r.yaw) - PI) < 1e-4
	end)
	check.eq(n + 1, 6)
end)

check.run("ground: step_turn takes the short way, no overshoot, across +-pi", function()
	local d30 = 0.261799 * 2
	check.near(Loco.step_turn(0, 0.1, d30), 0.1, 1e-6)
	check.near(Loco.step_turn(0, 1.0, d30), d30, 1e-6)
	check.near(Loco.step_turn(0, -1.0, d30), -d30, 1e-6)
	check.near(Loco.step_turn(3.0, -3.0, d30), Loco.wrap(3.0 + 0.2831853), 1e-5)
end)

-- test_kairiphys.cpp 621-631 (vanilla 3). Vanilla: the body turns to the last wanted yaw every frame, even with the
-- stick released (EXE; ref 1.3 lines 147-150).
check.run("ground: turn persistence, a one-step flick turns the body all the way", function()
	local p = pads(12)
	p[0].r, p[0].yaw = 1, 3.0
	local rows = run(flat, p)
	check.near(rows[0].yaw, 0.5236, 1e-3)
	check.near(rows[6].yaw, 3.0, 1e-3)
end)

-- test_kairiphys.cpp 827-841 (vanilla 13) through Loco: the per-axis dead zone snaps a full tilt 20 deg off up to up.
check.run("ground: per-axis stick, 20 deg off up at full tilt runs straight up", function()
	local p = pads(1)
	p[0].sx, p[0].sy = math.sin(0.349), math.cos(0.349)
	local rows = run(flat, p)
	check.near(rows[0].x, 0, 1e-4)
	check.near(rows[0].z, 16, 1e-3)
end)

-- ================================================================ jump
-- test_kairiphys.cpp 286-291 / 342-359, test_physics_jump.cpp 52 / 65-72, test_kh2ctl.cpp 100-131.
-- Vanilla: apex T = sqrt(2h/G) = 30.1 GFR for h = 185 (ref 2.2 lines 202-204, table line 227); take-off at A003 GFR 4
-- (ref 2.1 line 186); flat airtime 60.2 GFR (line 227).
check.run("jump: standing jump, launch at GFR 4, apex 185 cm at GFR 30.1 +-1, ~30 steps in the air", function()
	check.near(Loco.apex_gfr(185), 30.11, 0.05)
	local p = pads(80, function(x, i)
		x.held = i < 40
	end)
	p[0].pressed = true
	local rows = run(flat, p)
	check.eq(rows[0].ev.jump_start, true)
	check.eq(rows[0].mode, "jump")
	local launch = first(rows, function(r)
		return r.ev.launch
	end)
	check.eq(launch, 2) -- GFR 4
	check.eq(rows[launch].gfr, 4)
	check.near(rows[0].y + rows[1].y, 0, 1e-9) -- A003 GFR 0..3: still on the ground
	local pk, at = peak(rows)
	check.near(pk, 185.0, 0.5)
	check.near(rows[at].air, 30.1, 1.0) -- the arc clock at the highest sample
	local td = touchdown(rows, launch)
	check.eq(td - launch >= 29 and td - launch <= 31, true, "air steps " .. (td - launch))
	check.near(rows[td].x, 0, 1e-6)
	check.near(rows[td].z, 0, 1e-6)
	check.eq(rows[td + 1].ev.landed, true)
	check.eq(rows[td + 1].mode, "land")
end)

-- Vanilla: the Fall motion starts 5 GFR before the apex (EXE; ref 2.3 line 247, 3 line 333).
check.run("jump: mode jump -> fall 5 GFR before the apex", function()
	local p = pads(40, function(x)
		x.held = true
	end)
	p[0].pressed = true
	local rows = run(flat, p)
	local f = first(rows, function(r)
		return r.mode == "fall"
	end)
	check.eq(f > 0, true)
	-- the swap is decided on the step whose arc clock (before its move) has reached T - 5 = 25.1: clock 26
	check.near(rows[f].air - 2, 26, 1e-9)
	check.eq(rows[f - 1].mode, "jump")
end)

-- test_kairiphys.cpp 292-297 + test_physics_jump.cpp 73-82 + test_kh2ctl.cpp 105-130. Vanilla: launch velocity =
-- intent dir x speed (ref 2.1 lines 183-184), take-off brake x 0.95 on GFR 4..7 (ref 2.1 lines 190-194), steering
-- from GFR 8; run jump about 480 cm from the take-off point (the brake costs ~18 cm of 31 x 16; ref 2.1 line 192,
-- 2.2 line 234).
check.run("jump: running jump, no ground move in the take-off, ~480 cm, released much shorter", function()
	local p = pads(80, function(x, i)
		x.r, x.held = 1, i >= 5 and i < 40
	end)
	p[5].pressed = true
	local rows = run(flat, p)
	check.near(rows[4].z, 80, 1e-3)
	check.near(rows[5].z, 80, 1e-6) -- press step (GFR 0..1): no move
	check.near(rows[6].z, 80, 1e-6) -- GFR 2..3
	check.eq(rows[7].ev.launch, true)
	check.near(rows[7].z - rows[6].z, 8 * 0.95 * 2, 1e-3)
	local td = touchdown(rows, 7)
	local dist = rows[td].z - rows[6].z
	check.eq(dist > 465 and dist < 495, true, "run jump " .. dist)
	-- released at the launch: the 0.95 brake all the way
	local q = pads(80, function(x, i)
		x.r = i <= 5 and 1 or 0
		x.held = i >= 5 and i < 40
	end)
	q[5].pressed = true
	local r2 = run(flat, q)
	local td2 = touchdown(r2, 7)
	check.eq(r2[td2].z - r2[6].z < dist - 100, true)
end)

-- test_kairiphys.cpp 298-300 / 360-369, test_physics_jump.cpp 53 / 83-89 / 97, test_kh2ctl.cpp 150-165.
-- Vanilla: released with 6 < t < T - 5 -> the arc restarts from the curve with h = G*0.5*5*5 = 5.10 cm; earliest cut
-- at t = 8; a tap peaks at about 110 + 5 = 115 cm (ref 2.3 lines 240-245).
check.run("jump: tap = short hop cut at GFR 8, peak ~115 cm", function()
	check.near(Params.shortHop.value, 5.102, 0.01)
	local p = pads(60)
	p[3].pressed, p[3].held = true, true
	local rows = run(flat, p)
	local hop = first(rows, function(r)
		return r.ev.short_hop
	end)
	check.eq(hop, 9) -- launch at step 5; the step that sees arc clock 8
	check.eq(rows[hop].mode, "fall")
	check.near(rows[hop - 1].y, Loco.arc_at({ h = 185, apex = Loco.apex_gfr(185), base = 0 }, 8), 1e-3)
	local pk = peak(rows)
	check.near(pk, 115.1, 1.0)
	local td = touchdown(rows, 5)
	check.eq(td - 5 < 25, true)
end)

-- test_physics_jump.cpp 90-95 + test_kh2ctl.cpp 166-175. Vanilla: after t >= T - 5 the hold bits are cleared, a late
-- release does nothing (ref 2.3 line 246); a mid-window release cuts from higher up.
check.run("jump: late release = full jump, mid release = higher hop than the tap", function()
	local p = pads(40, function(x, i)
		x.held = i < 17
	end)
	p[0].pressed = true
	local pk = peak(run(flat, p))
	check.near(pk, 185, 0.5)
	local tap = pads(40)
	tap[0].pressed, tap[0].held = true, true
	local tpk = peak(run(flat, tap))
	local mid = pads(40, function(x, i)
		x.held = i < 8
	end)
	mid[0].pressed = true
	local mrows = run(flat, mid)
	local mpk = peak(mrows)
	check.eq(mpk > tpk and mpk < 185, true)
	check.eq(first(mrows, function(r)
		return r.ev.short_hop
	end) > 0, true)
end)

-- test_kairiphys.cpp 301-306: walking jump + an air turn. Vanilla air control (ref 2.4 lines 253-261).
check.run("jump: walking jump, the stick turns him in the air (0.9 blend, 30 deg a step)", function()
	local p = pads(90, function(x, i)
		x.r, x.held = 0.7, i >= 4 and i < 50
		if i >= 12 then
			x.yaw, x.r = PI / 2, 1
		end
	end)
	p[4].pressed = true
	local rows = run(flat, p)
	check.eq(rows[6].ev.launch, true)
	check.near(rows[6].z - rows[5].z, 2 * 0.95 * 2, 1e-3) -- walk launch 2 cm/GFR, braked
	check.near(rows[14].yaw, PI / 2, 1e-3) -- 3 steps of 30 deg
	local r = rows[20]
	check.eq(r.mode == "jump" or r.mode == "fall", true)
	check.eq(r.vel.x > r.vel.z, true)
end)

-- test_kairiphys.cpp 643-658 (vanilla 4) + test_kh2ctl.cpp 109-115. Vanilla take-off brake: no turn through A003
-- GFR 7, the air steps at GFR 4..7 are v x 0.95, the stick steers from GFR 8 (ref 2.1 lines 188-194; EXE,
-- EXE).
check.run("jump: take-off brake, no turn on GFR 0..7, v x 0.95 twice, steering from GFR 8", function()
	local p = pads(8, function(x, i)
		x.r, x.held = 1, true
		if i >= 1 then
			x.yaw = PI / 2
		end
	end)
	p[0].pressed = true
	local rows = run(flat, p)
	check.eq(rows[2].ev.launch, true)
	check.near(rows[3].yaw, 0.0, 1e-6)
	check.near(rows[3].z - rows[2].z, 8 * 0.95 * 0.95 * 2, 1e-2)
	check.eq(rows[4].yaw > 0.1, true)
end)

-- test_physics_jump.cpp 99-107: launch = stick dir x stick speed; neutral = straight up.
check.run("jump: launch velocity from the stick, neutral = straight up", function()
	local p = pads(4, function(x)
		x.held = true
	end)
	p[0].pressed = true
	local _, s = run(flat, p)
	check.near(s.vel.x, 0, 1e-9)
	check.near(s.vel.z, 0, 1e-9)
	local q = pads(3, function(x)
		x.held, x.r, x.yaw = true, 1, PI / 2
	end)
	q[0].pressed = true
	local _, s2 = run(flat, q)
	check.near(s2.vel.x, 8 * 0.95, 1e-4)
	check.near(s2.vel.z, 0, 1e-4)
end)

-- ================================================================ fall / air
-- test_physics_air.cpp 131-147: the arc shape. Vanilla EXE (ref 2.2 lines 199-211).
check.run("air: arc_at, sin(sin) rise to h at T, then base + h - G (t - T)^2 / 2", function()
	local a = { h = 100, apex = Loco.apex_gfr(100), base = 50 }
	check.near(Loco.arc_at(a, 0), 50, 1e-6)
	check.near(Loco.arc_at(a, a.apex), 150, 1e-6)
	check.near(Loco.arc_at(a, a.apex + 10), 150 - G * 50, 1e-6)
	local prev, mono = -1e9, true
	for t = 0, a.apex, 0.5 do
		local y = Loco.arc_at(a, t)
		mono = mono and y >= prev
		prev = y
	end
	check.eq(mono, true)
	local z = { h = 0, apex = 0, base = 10 }
	check.near(Loco.arc_at(z, 4), 10 - G * 8, 1e-9)
end)

-- A sky world for free falls: no floor, the body goes where asked.
local function sky_run(n, stick_fn, s)
	s = s or Loco.new()
	local wr = { on_ground = false, got_dz = 0, req_dz = 0, ceiling = false }
	local out = {}
	for i = 0, n - 1 do
		local stick, yaw = Stick.read(0, 0), 0
		if stick_fn then
			stick, yaw = stick_fn(i)
		end
		local req = Loco.step(s, { stick = stick, cam_yaw = yaw }, wr)
		wr = { on_ground = false, got_dz = req.move.y, req_dz = req.move.y, ceiling = false }
		out[i] = { dy = req.move.y, vel = copy(s.vel), mode = s.mode, ev = copy(s.ev) }
	end
	return out, s
end

-- test_physics_air.cpp 118-122 + 149-178: a fall from rest. Vanilla: G 0.40816 cm/GFR^2 (EXE, ref 3 line 328,
-- 2.2 line 202); FallMax 16 cm/GFR = 32 a step (DATA sstm, ref 3 line 329); terminal after 39.2 GFR (ref 3 line 332).
check.run("fall: gravity 0.40816 cm/GFR^2 from rest, FallMax 16 cm/GFR from step ~20", function()
	check.near(G, 0.40816, 1e-5)
	check.eq(Params.fallMax.value, 16)
	local f = sky_run(40)
	check.eq(f[0].ev.walkoff, true)
	check.eq(f[0].mode, "fall")
	check.near(f[0].dy, -0.5 * G * 4, 1e-6)
	check.near(f[1].dy, -0.5 * G * 16 + 0.5 * G * 4, 1e-6)
	check.near(f[5].dy - f[4].dy, -G * 4, 1e-6) -- + G per GFR^2, 2 GFR a step
	local mn, firstMax = 0, -1
	for i = 0, 39 do
		mn = math.min(mn, f[i].dy)
		if firstMax < 0 and f[i].dy <= -32 + 1e-6 then
			firstMax = i + 1
		end
	end
	check.near(mn, -32, 1e-6)
	check.near(f[39].dy, -32, 1e-6)
	check.eq(firstMax >= 19 and firstMax <= 21, true, "FallMax from step " .. firstMax)
	check.near(f[39].vel.y, -16, 1e-6)
end)

-- test_physics_air.cpp 189-207. Vanilla air control per step: held v = 0.9 v + 0.1 dir speed, released v = 0.95 v
-- (EXE; ref 2.4 lines 252-255).
check.run("air control: v = 0.9 v + 0.1 target a step, released 0.95 v", function()
	local f, s = sky_run(62, function()
		return Stick.read(0, 1), PI / 2
	end)
	check.near(f[0].vel.x, 0.8, 1e-6)
	check.near(f[1].vel.x, 0.9 * 0.8 + 0.8, 1e-6)
	for i = 1, 61 do
		check.near(f[i].vel.x, 0.9 * f[i - 1].vel.x + 0.1 * 8, 1e-6)
	end
	check.near(f[61].vel.x, 8, 0.025)
	local g = sky_run(1, nil, s)
	check.near(g[0].vel.x, f[61].vel.x * 0.95, 1e-6)
	-- reverse: 8 forward, the stick back -> -8 + 16 x 0.9
	s.vel.x = 8
	local h = sky_run(1, function()
		return Stick.read(0, 1), -PI / 2
	end, s)
	check.near(h[0].vel.x, -8 + 16 * 0.9, 1e-5)
	-- walk stick: the target is 2
	local w = sky_run(1, function()
		return Stick.read(0, 0.62), PI / 2
	end)
	check.near(w[0].vel.x, 0.2, 1e-6)
end)

-- test_kairiphys.cpp 809-826 (vanilla 11): the collision never edits the velocity, the into-wall part stays
-- (EXE; ref 2.4 line 264). Loco has no wall input at all.
check.run("air: a wall stops the body, not the velocity", function()
	local W = world({ wallZ = 100 })
	local p = pads(14, function(x, i)
		x.held = true
		x.r = i == 0 and 1 or 0
	end)
	p[0].pressed = true
	local rows = run(W, p)
	check.near(rows[13].z, 100, 1e-6)
	check.near(rows[13].vel.z, 8 * 0.95 ^ 12, 1e-4)
end)

-- test_kairiphys.cpp 318-325, test_physics_air.cpp 209-220, test_kh2ctl.cpp 176-186. Vanilla: a rising step that got
-- less than CeilingStop 0.49 of its request -> the arc restarts with h = 0 and Fall plays (EXE /
-- EXE, DATA sstm; ref 2.2 lines 213-216).
check.run("air: ceiling stops the rise, fall from there", function()
	local W = world({ ceilY = 250 })
	local p = pads(60, function(x, i)
		x.held = i >= 1
	end)
	p[1].pressed = true
	local rows = run(W, p)
	local c = first(rows, function(r)
		return r.ev.ceiling
	end)
	check.eq(c > 0, true)
	check.eq(rows[c].mode, "fall")
	check.eq(rows[c].req.move.y < 0, true)
	check.near(peak(rows), 100, 1e-6)
	local td = touchdown(rows, c)
	check.eq(td > c, true)
	check.eq(rows[td + 1].mode, "land")
	-- the step before it got 14 of 24 cm asked (0.58 >= 0.49): no ceiling there; and only one ceiling stop
	check.eq(rows[c - 1].ev.ceiling, nil)
	check.eq(first(rows, function(r)
		return r.ev.ceiling
	end, c + 1), -1)
end)

-- The ceiling's clock window hopMin < air < apex: KAIRI sora.c 9938, kept by Dusklight's vanilla mode
-- (kairiphys.cpp:407); EXE unverified (EXE, open item in our notes). A ceiling 10 cm above the
-- head: the rise is eaten from the 2nd air step on (got 0 of ~49 / ~76 cm asked at arc clock 2 -> 4 and 4 -> 6), but
-- the stop waits for the clock to pass hopMin 6 and fires on the step that reads clock 8.
check.run("air: a ceiling hit at arc clock <= 6 waits for the window (hopMin < air)", function()
	local W = world({ ceilY = 160 })
	local p = pads(40, function(x)
		x.held = true
	end)
	p[0].pressed = true
	local rows = run(W, p)
	check.eq(rows[2].ev.launch, true)
	check.near(rows[2].y, 10, 1e-6)
	for i = 3, 5 do -- got 0 of the asked rise, clock 2, 4, 6 read: no stop yet
		check.eq(rows[i].ev.ceiling, nil, "step " .. i)
		check.near(rows[i].y, 10, 1e-6)
	end
	local c = first(rows, function(r)
		return r.ev.ceiling
	end)
	check.eq(c, 6)
	check.near(rows[c - 1].air, 8, 1e-9) -- the clock this step read
	check.eq(rows[c].mode, "fall")
	check.eq(rows[c].req.move.y < 0, true)
	check.near(peak(rows), 10, 1e-6)
end)

-- ================================================================ walk-off
-- test_kairiphys.cpp 308-313 / 659-672 (vanilla 5) + test_kh2ctl.cpp 189-209. Vanilla: the collision sets no-floor,
-- the leave-ground runs on the next frame, no coyote step (EXE; ref 1.4 lines 162-167, 12.2 line 957).
check.run("walk-off: walk past the edge, Fall on the next step, never up, lands below", function()
	local W = world({ edgeX = 100, dropY = -300 })
	local p = pads(80, function(x)
		x.r, x.yaw = 0.6, PI / 2
	end)
	local rows = run(W, p)
	local lost = first(rows, function(r)
		return not r.grounded
	end)
	check.near(rows[lost].x, 104, 1e-3)
	local wo = first(rows, function(r)
		return r.ev.walkoff
	end)
	check.eq(wo, lost + 1)
	check.eq(rows[wo].mode, "fall")
	check.near(rows[wo].vel.x, 2, 1e-6) -- the walk carries on
	local maxY = -1e9
	for i = lost, rows.n - 1 do
		maxY = math.max(maxY, rows[i].y)
	end
	check.eq(maxY <= 0, true)
	local td = touchdown(rows, wo)
	check.near(rows[td].y, -300, 1e-6)
	check.eq(rows[td + 1].mode, "land")
end)

-- test_kairiphys.cpp 314-316 / 378-396 + test_physics_air.cpp 180-187. Vanilla: the carry is capped at 8 cm/GFR
-- (EXE; ref 1.4 line 163).
check.run("walk-off: run-off carries 16 a step (cap 8 cm/GFR), then released brakes 0.95", function()
	check.eq(Params.walkoffCarryMax.value, 8)
	local W = world({ edgeX = 50, dropY = -300 })
	local p = pads(40, function(x, i)
		x.r, x.yaw = i < 20 and 1 or 0, PI / 2
	end)
	local rows = run(W, p)
	local wo = first(rows, function(r)
		return r.ev.walkoff
	end)
	check.eq(wo, 4) -- x 64 after step 3 (no floor), the fall on step 4
	check.near(rows[wo].x - rows[wo - 1].x, 16, 0.5)
	check.near(rows[wo + 1].x - rows[wo].x, 16, 0.5)
	for i = 0, rows.n - 1 do
		check.eq(rows[i].y <= 0, true)
	end
	check.near(rows[21].vel.x, rows[20].vel.x * 0.95, 1e-6)
	-- the cap itself: a carry above 8 cm/GFR is cut to 8 (KH2 run never exceeds it; set by hand)
	local s = Loco.new()
	Loco.step(s, { stick = Stick.read(0, 1) }, { on_ground = true, got_dz = 0, req_dz = 0 })
	s.vel.z = 12
	Loco.step(s, { stick = Stick.read(0, 0) }, { on_ground = false, got_dz = 0, req_dz = 0 })
	check.near(s.vel.z, 8 * 0.95, 1e-6)
end)

-- test_kairiphys.cpp 673-681 (vanilla 5). Vanilla: the fall is an h = 0 arc started at airtime vy / G, inheriting the
-- last grounded frame's downward speed (+0xa3c; EXE; ref 1.4 lines 164-165).
check.run("walk-off: the fall continues the last ground step's downward speed", function()
	local s = Loco.new()
	Loco.step(s, { stick = Stick.read(0, 1) }, { on_ground = true, got_dz = 0, req_dz = 0 })
	Loco.step(s, { stick = Stick.read(0, 1) }, { on_ground = true, got_dz = -8, req_dz = 0 }) -- 4 cm/GFR down a slope
	local req = Loco.step(s, { stick = Stick.read(0, 1) }, { on_ground = false, got_dz = -8, req_dz = 0 })
	check.eq(s.ev.walkoff, true)
	check.near(s.air, 4 / G + 2, 1e-6)
	-- this step's drop: the 4 cm/GFR carried on, + G
	check.near(req.move.y, -(4 * 2 + 0.5 * G * 4), 1e-5)
end)

-- ================================================================ land
-- test_kairiphys.cpp 326-332 / 397-443 / 573-609 (vanilla 1) + test_kh2ctl.cpp 131-148. Vanilla: Land A005 GFR 0..11
-- has no free range -> intent 0 (no move, no turn), the stick drives him again from GFR 12 (range 2), with no stick
-- Land plays its 26 GFR (EXE, DATA A005; ref 5 lines 363-377 and 385-387).
local function land_run(p)
	local rows = run(flat, p)
	local td = touchdown(rows, 2)
	return rows, td
end

check.run("land: dead stop on GFR 0..11 with the stick held, run from GFR 12", function()
	check.eq(Params.landFree.value, 12)
	check.eq(Params.landFrames.value, 26)
	local p = pads(70, function(x, i)
		x.r, x.held = 1, i < 40
	end)
	p[0].pressed = true
	local rows, td = land_run(p)
	check.eq(td > 0, true)
	check.eq(rows[td + 1].ev.landed, true)
	check.eq(rows[td + 1].mode, "land")
	check.eq(rows[td + 1].gfr, 0) -- the first step after the touchdown is Land GFR 0
	for i = td + 1, td + 6 do -- GFR 0..10: 6 still steps
		check.near(rows[i].z, rows[td].z, 1e-6, "step " .. i)
		check.eq(rows[i].mode, "land")
		check.eq(rows[i].gfr, 2 * (i - td - 1), "gfr " .. i)
	end
	check.eq(rows[td + 6].ev.land_free, nil)
	check.eq(rows[td + 7].ev.land_free, true) -- GFR 12
	check.eq(rows[td + 7].mode, "run")
	check.near(rows[td + 7].z - rows[td + 6].z, 16, 1e-3)
end)

check.run("land: no turn on GFR 0..11, the body turns from GFR 12", function()
	local base = pads(70, function(x, i)
		x.r, x.held = 1, i < 40
	end)
	base[0].pressed = true
	local _, td = land_run(base)
	local p = pads(70, function(x, i)
		x.r, x.held = 1, i < 40
		if i > td then
			x.yaw = PI / 2
		end
	end)
	p[0].pressed = true
	local rows = run(flat, p)
	for i = td + 1, td + 6 do
		check.near(rows[i].yaw, 0, 1e-9, "step " .. i)
	end
	check.near(rows[td + 7].yaw, 0.261799 * 2, 1e-6)
	check.near(rows[td + 7].x - rows[td + 6].x, 16, 1e-3) -- moves the new way at once
end)

-- Vanilla: the jump is accepted while the playing motion is 5 = Land, from GFR 0, with the live stick (EXE
-- EXE; ref 5 lines 379-384, 15.7 line 1167). The first Loco step after the touchdown (Land GFR 0) is the
-- first one that can read a press.
check.run("land: the jump is accepted on the first Land step (GFR 0 rule) with the live stick", function()
	local base = pads(70, function(x, i)
		x.r, x.held = 1, i < 40
	end)
	base[0].pressed = true
	local _, td = land_run(base)
	local p = pads(70, function(x, i)
		x.r, x.held = 1, i < 40 or i == td + 1
	end)
	p[0].pressed = true
	p[td + 1].pressed = true
	local rows = run(flat, p)
	check.eq(rows[td + 1].ev.landed, true)
	check.eq(rows[td + 1].ev.jump_start, true)
	check.eq(rows[td + 1].mode, "jump")
	check.eq(rows[td + 3].ev.launch, true)
	check.near(rows[td + 3].z - rows[td + 2].z, 8 * 0.95 * 2, 1e-3)
end)

check.run("land: no stick, Land plays 26 GFR then idle", function()
	local p = pads(60, function(x, i)
		x.held = i < 40
	end)
	p[0].pressed = true
	local rows, td = land_run(p)
	local free = first(rows, function(r)
		return r.ev.land_free
	end)
	check.eq(free - td, 14) -- GFR 26 (the first step after the touchdown is GFR 0)
	check.eq(rows[free].mode, "idle")
	check.eq(rows[free - 1].mode, "land")
	check.eq(rows[free - 1].gfr, 24)
end)

-- ================================================================ interface
check.run("interface: new state, request shape, yaw convention", function()
	local s = Loco.new()
	check.eq(s.mode, "idle")
	check.eq(s.gfr, 0)
	check.eq(s.yaw, 0)
	check.eq(s.vel.x, 0)
	local req = Loco.step(s, { stick = Stick.read(1, 0) }, { on_ground = true, got_dz = 0, req_dz = 0 })
	-- stick right = +pi/2 (KH2 atan2(x, forward)): the move goes +x, the body turns toward +pi/2
	check.near(req.move.x, 16, 1e-6)
	check.near(req.move.z, 0, 1e-6)
	check.near(s.yaw, 0.261799 * 2, 1e-6)
	check.eq(req.anim, "run")
	check.eq(req.air, false)
	-- missing input / world parts are neutral
	local s2 = Loco.new()
	local r2 = Loco.step(s2, {}, nil)
	check.eq(r2.anim, "idle")
	check.eq(r2.move.x + r2.move.y + r2.move.z, 0)
end)

-- A nil world means "standing, nothing moved": allowed only on the ground. Airborne or in the take-off it would read
-- as a landing, so Loco refuses it (the Task 12 glue must always pass the mover's result).
check.run("interface: nil world while airborne is an error", function()
	local s = Loco.new()
	local w = { on_ground = true, got_dz = 0, req_dz = 0 }
	Loco.step(s, { jump_pressed = true, jump_down = true }, w)
	check.eq(s.mode, "jump")
	local ok, err = pcall(Loco.step, s, { jump_down = true }, nil) -- take-off running (A003 GFR 2)
	check.eq(ok, false)
	check.eq(tostring(err):find("kh2sora: Loco.step needs the last move's world while airborne", 1, true) ~= nil, true)
	Loco.step(s, { jump_down = true }, w)
	local req = Loco.step(s, { jump_down = true }, w)
	check.eq(s.ev.launch, true)
	check.eq(req.air, true)
	local ok2, err2 = pcall(Loco.step, s, { jump_down = true }, nil)
	check.eq(ok2, false)
	check.eq(tostring(err2):find("needs the last move's world while airborne", 1, true) ~= nil, true)
	-- a falling Sora too
	local f = Loco.new()
	Loco.step(f, {}, { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(f.mode, "fall")
	check.eq(pcall(Loco.step, f, {}, nil), false)
end)

check.run("interface: nil world while grounded = standing", function()
	local s = Loco.new()
	for _ = 1, 3 do
		local req = Loco.step(s, { stick = Stick.read(0, 1) }, nil)
		check.near(req.move.z, 16, 1e-6)
		check.eq(req.air, false)
	end
	check.eq(s.mode, "run")
end)

-- ================================================================ gun facing (weapons task 4, "twist, then turn")
-- input.aim_yaw (KH yaw) -> state.gun_face: the drawn facing with a gun. Rule G2 + project decision: it targets the
-- stick's intent direction clamped to within Params.gunTwistMax of the aim (standing still: the aim), turning at KH2
-- turnSpeed per GFR; roll / hurt modes and no aim: gun_face = yaw. Loco's own yaw / movement never read it.
local TURN = Params.turnSpeed.value * Params.physStep.value -- rad per Loco step
local TWIST = math.rad(Params.gunTwistMax.value)
local function adiff(a, b) return Loco.wrap(a - b) end
local GROUND = { on_ground = true, got_dz = 0, req_dz = 0 }

check.run("test_gun_face_movement_identical", function()
	local z = { [0] = 0, 23.0648 }
	for g = 2, 24 do z[g] = 23.0648 + (438.42 - 23.0648) * (g - 1) / 23 end
	for g = 25, 52 do z[g] = 438.42 + (435.37 - 438.42) * (g - 24) / 28 end
	local zero = {}
	for g = 0, 52 do zero[g] = 0 end
	Loco.set_root({ roll = { z = z, x = zero, y = zero } })
	local function go(aim)
		local W = world({ ceilY = 400 })
		local B = { x = 0, y = 0, z = 0 }
		local s = Loco.new(0.4)
		local w = GROUND
		local rows, seen = {}, {}
		for i = 1, 120 do
			local sx, sy = 0, 0
			if i <= 15 then sy = 1 elseif i <= 30 then sx, sy = 1, 0.3 elseif i >= 50 and i < 70 then sx = -1
			elseif i >= 85 and i < 100 then sy = -1 end
			local inp = { stick = Stick.read(sx, sy), cam_yaw = 0.2, jump_pressed = i == 20 or i == 72,
				jump_down = (i >= 20 and i < 40) or i == 72, roll_pressed = i == 62, roll_level = 1, aim_yaw = aim }
			if i == 90 then
				inp.hit = { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false }
			end
			local req = Loco.step(s, inp, w)
			w = move_body(W, B, req)
			seen[s.mode] = true
			rows[i] = { x = B.x, y = B.y, z = B.z, yaw = s.yaw, want = s.want_yaw, mode = s.mode, gfr = s.gfr,
				gface = s.gun_face }
		end
		return rows, seen
	end
	local a, seen = go(nil)
	local b = go(2.0)
	local aimed = false
	for i = 1, #a do
		for _, k in ipairs({ "x", "y", "z", "yaw", "want", "mode", "gfr" }) do
			check.eq(b[i][k], a[i][k], k .. " step " .. i)
		end
		check.eq(a[i].gface, a[i].yaw, "no aim: gun_face = yaw, step " .. i)
		if b[i].gface ~= b[i].yaw then aimed = true end
	end
	check.eq(aimed, true, "the aimed run's gun_face left the legs' yaw")
	for _, m in ipairs({ "run", "jump", "fall", "land", "roll", "flinch" }) do
		check.eq(seen[m], true, "run covers " .. m)
	end
	Loco.set_root(nil)
end)

check.run("test_gun_face_within", function()
	-- standing: turns to the aim (50 deg); then running at intent 0 (within the limit of the aim): back to the intent
	local s = Loco.new(0)
	local aim = math.rad(50)
	for _ = 1, 10 do Loco.step(s, { aim_yaw = aim }, GROUND) end
	check.near(s.gun_face, aim, 1e-9, "standing: the aim")
	check.near(s.yaw, 0, 1e-12, "legs did not turn")
	for _ = 1, 10 do Loco.step(s, { stick = Stick.read(0, 1), cam_yaw = 0, aim_yaw = aim }, GROUND) end
	check.near(s.gun_face, 0, 1e-9, "running: the intent (twist = 50 deg, the pose's job)")
	check.near(s.yaw, 0, 1e-12)
end)

check.run("test_gun_face_over", function()
	-- W1: aim forward, stick full right (90 deg): gun_face settles gunTwistMax right of the aim, turning turnSpeed / GFR;
	-- the legs (yaw) still go to the run direction, so the upper-body twist aim - gun_face stays within the limit
	local s = Loco.new(0)
	local prev = s.gun_face
	local settled = nil
	for i = 1, 20 do
		Loco.step(s, { stick = Stick.read(1, 0), cam_yaw = 0, aim_yaw = 0 }, GROUND)
		local d = adiff(s.gun_face, prev)
		if settled == nil and math.abs(adiff(s.gun_face, TWIST)) < 1e-9 then
			settled = i
			check.eq(d <= TURN + 1e-9 and d > 0, true, "last step <= turnSpeed (" .. d .. ")")
		elseif settled == nil then
			check.near(d, TURN, 1e-9, "step " .. i .. " turns exactly turnSpeed")
		else
			check.near(d, 0, 1e-12, "settled, step " .. i)
		end
		check.eq(math.abs(adiff(0, s.gun_face)) <= TWIST + 1e-9, true, "twist within the limit, step " .. i)
		prev = s.gun_face
	end
	check.eq(settled, math.ceil(TWIST / TURN), "settles on the step the turn rate reaches it")
	check.near(s.gun_face, TWIST, 1e-9, "65 deg right of the aim")
	check.near(s.yaw, PI / 2, 1e-9, "legs: the run direction")
	check.near(adiff(s.yaw, s.gun_face), PI / 2 - TWIST, 1e-9, "legs 25 deg past the gun facing")
	-- the other side, aim at 100 deg, stick forward: clamp to aim - limit
	local t = Loco.new(0)
	for _ = 1, 20 do Loco.step(t, { stick = Stick.read(0, 1), cam_yaw = 0, aim_yaw = math.rad(100) }, GROUND) end
	check.near(t.gun_face, math.rad(100) - TWIST, 1e-9, "aim 100, intent 0: 35 deg")
	check.near(t.yaw, 0, 1e-12)
end)

check.run("test_gun_face_idle", function()
	-- no stick: turns to the aim at turnSpeed per GFR, the long way never (short way through +-pi)
	local s = Loco.new(0)
	local aim = math.rad(120)
	for i = 1, 3 do
		Loco.step(s, { aim_yaw = aim }, GROUND)
		check.near(s.gun_face, i * TURN, 1e-9, "step " .. i)
	end
	for _ = 1, 10 do Loco.step(s, { aim_yaw = aim }, GROUND) end
	check.near(s.gun_face, aim, 1e-9)
	check.near(s.yaw, 0, 1e-12, "standing: the legs stay")
	local t = Loco.new(3.0)
	for _ = 1, 10 do Loco.step(t, { aim_yaw = -3.0 }, GROUND) end
	check.near(t.gun_face, -3.0, 1e-9, "through +-pi")
	-- aim gone: gun_face = yaw at once
	Loco.step(s, {}, GROUND)
	check.eq(s.gun_face, s.yaw)
end)

check.run("test_gun_face_roll_flinch", function()
	local z = { [0] = 0 }
	for g = 1, 52 do z[g] = g * 8 end
	local zero = {}
	for g = 0, 52 do zero[g] = 0 end
	Loco.set_root({ roll = { z = z, x = zero, y = zero } })
	local s = Loco.new(0)
	for _ = 1, 5 do Loco.step(s, { aim_yaw = 1.5 }, GROUND) end
	check.eq(s.gun_face ~= s.yaw, true, "aiming away first")
	Loco.step(s, { stick = Stick.read(0, 1), roll_pressed = true, roll_level = 1, aim_yaw = 1.5 }, GROUND)
	check.eq(s.mode, "roll")
	check.eq(s.gun_face, s.yaw, "roll: gun_face = yaw")
	Loco.step(s, { aim_yaw = 1.5 }, GROUND)
	check.eq(s.gun_face, s.yaw, "roll goes on")
	Loco.set_root(nil)
	local f = Loco.new(0)
	for _ = 1, 5 do Loco.step(f, { aim_yaw = -1.0 }, GROUND) end
	Loco.step(f, { aim_yaw = -1.0, hit = { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false } },
		GROUND)
	check.eq(f.mode, "flinch")
	check.eq(f.gun_face, f.yaw, "flinch: gun_face = yaw")
	check.eq(Loco.new(0.7).gun_face, 0.7, "new: gun_face = yaw")
end)

-- fix round 1: a backpedal (intent ~180 deg from the aim) must not flip the clamp side on float rounding. The aim
-- sweeps 360 deg at 0.1 deg per step with the stick straight back (keyboard S): the side gun_face is on may flip at most
-- once; sideways intents keep the plain clamp.
check.run("test_gun_face_backpedal_hysteresis", function()
	local s = Loco.new(0)
	local flips, side = 0, nil
	local back = Stick.read(0, -1)
	for i = 0, 3600 do
		local cam = Loco.wrap(math.rad(i * 0.1))
		Loco.step(s, { stick = back, cam_yaw = cam, aim_yaw = cam }, GROUND)
		if i >= 10 then
			local d = adiff(s.gun_face, cam)
			check.eq(math.abs(d) <= TWIST + 1e-6, true, "within the limit, step " .. i)
			local sd = d >= 0 and 1 or -1
			if side and sd ~= side then flips = flips + 1 end
			side = sd
		end
	end
	check.eq(flips <= 1, true, "side flips " .. flips)
	-- sideways intents: the plain clamp, whatever side gun_face was on
	for _, c in ipairs({ { 90, 65 }, { -90, -65 }, { 160, 65 }, { -160, -65 }, { 40, 40 } }) do
		local t = Loco.new(0)
		-- stick forward with the camera turned (core/stick's square dead zone snaps a diagonal stick to the axes)
		for _ = 1, 20 do Loco.step(t, { stick = Stick.read(0, 1), cam_yaw = math.rad(c[1]), aim_yaw = 0 }, GROUND) end
		check.near(t.gun_face, math.rad(c[2]), 1e-6, "intent " .. c[1])
	end
	-- in the back band: keeps its side; a clearly other-side intent switches
	local u = Loco.new(0)
	for _ = 1, 10 do Loco.step(u, { stick = Stick.read(1, 0), cam_yaw = 0, aim_yaw = 0 }, GROUND) end
	check.near(u.gun_face, TWIST, 1e-9)
	for _ = 1, 10 do Loco.step(u, { stick = back, cam_yaw = 0.05, aim_yaw = 0 }, GROUND) end
	check.near(u.gun_face, TWIST, 1e-9, "back, 3 deg on the left side: stays right")
	for _ = 1, 10 do Loco.step(u, { stick = Stick.read(-1, 0), cam_yaw = 0, aim_yaw = 0 }, GROUND) end
	check.near(u.gun_face, -TWIST, 1e-9, "left: switches")
end)

-- ---------------------------------------------------------------- Guard / Reflect (guard task 3)
-- KH2 Guard (Square / Shift with a neutral stick; the press is roll_pressed): mode guard (slot 692, 60 GFR, free from
-- 52, no move), a block (input.block = { seq, dir = {x, y} }, the way the attack pushes Sora on the KH ground plane)
-- cuts in mode reflect (slot 168, 70 GFR, free from 40), Sora faces the attack and slides along dir; guard_inv = 80 KH
-- frames, 2 per step. core/guard.lua has the numbers (Params rows, tagged).
local Guard = require("kh2sora.core.guard")
local GPack = require("kh2sora.core.loco_pack")
local GNetVars = require("kh2sora.core.netvars")
local GSTEP = Params.physStep.value
local GNEUTRAL = Stick.read(0, 0)
local GFWD = Stick.read(0, 1)

local function gpress(extra)
	local t = { stick = GNEUTRAL, roll_pressed = true, roll_level = 1, guard_on = true }
	for k, v in pairs(extra or {}) do t[k] = v end
	return t
end
local function in_guard()
	local s = Loco.new(0)
	Loco.step(s, {}, GROUND)
	Loco.step(s, gpress(), GROUND)
	return s
end
local function steps_to(s, gfr, input)
	local req
	while s.gfr < gfr do req = Loco.step(s, input or {}, GROUND) end
	return req
end
local function still(req) return req.move.x == 0 and req.move.y == 0 and req.move.z == 0 end

check.run("guard_start_neutral", function()
	local s = Loco.new(0)
	Loco.step(s, {}, GROUND)
	local req = Loco.step(s, gpress(), GROUND)
	check.eq(s.mode, "guard")
	check.eq(s.gfr, 0)
	check.eq(s.ev.guard_start, true)
	check.eq(req.anim, "guard")
	check.eq(req.air, false)
	check.eq(still(req), true, "no root move")
	-- roll level 0 (the roll is off): the Guard still starts
	local t = Loco.new(0)
	Loco.step(t, gpress({ roll_level = 0 }), GROUND)
	check.eq(t.mode, "guard", "roll level 0")
	-- from a walk with the stick let go on the press step
	local w = Loco.new(0)
	for _ = 1, 4 do Loco.step(w, { stick = GFWD }, GROUND) end
	check.eq(w.mode ~= "idle", true)
	Loco.step(w, gpress(), GROUND)
	check.eq(w.mode, "guard", "from walk / run")
end)

-- fbguard: the Guard's frame trigger 21 at GFR 0, 360 deg (DATA P_EX100.mset slot 692, P_EX100_KH1F.mset too): he faces the target at once.
-- input.guard_aim = his target from Sora, the lock or the auto target (the glue gives it only with kh2sora_feature_guardface)
check.run("guard_faces_the_lock", function()
	for _, a in ipairs({ { 0, -200, math.pi }, { 200, 0, math.pi / 2 }, { -200, 0, -math.pi / 2 }, { 0, 200, 0 } }) do
		local s = Loco.new(0)
		Loco.step(s, {}, GROUND)
		local req = Loco.step(s, gpress({ guard_aim = { dx = a[1], dz = a[2], dist = 200 } }), GROUND)
		check.eq(s.mode, "guard"); check.eq(s.gfr, 0); check.eq(still(req), true, "he turns on the spot")
		check.near(math.cos(s.yaw - a[3]), 1, 1e-9, "on the press step"); check.near(math.cos(s.want_yaw - a[3]), 1, 1e-9)
		check.near(s.ev.guard_turn.from, 0, 1e-9); check.near(math.cos(s.ev.guard_turn.to - a[3]), 1, 1e-9)
		local y = s.yaw
		for _ = 1, 10 do
			Loco.step(s, { guard_on = true, guard_aim = { dx = 100, dz = 100, dist = 141 } }, GROUND)
			check.eq(s.yaw, y, "only at its start"); check.eq(s.ev.guard_turn, nil)
		end
	end
end)
check.run("guard_faces_nothing_without_a_lock", function()
	for _, aim in ipairs({ false, { dx = 0, dz = -49, dist = 49 }, { dx = 0, dz = 0, dist = 0 } }) do -- none; KH2 turns nobody within 50 cm (EXE)
		local s = Loco.new(0.5)
		Loco.step(s, {}, GROUND)
		-- (an auto target alone, as the swings have it, turns no Guard)
		Loco.step(s, gpress({ guard_aim = aim or nil, combo_ctx = { targets = {}, aim = { dx = -200, dz = 0, dist = 200 } } }), GROUND)
		check.eq(s.mode, "guard"); check.eq(s.yaw, 0.5); check.eq(s.ev.guard_turn, nil)
	end
	local r = Loco.new(0)
	Loco.step(r, {}, GROUND)
	Loco.step(r, gpress({ guard_on = false, guard_aim = { dx = 200, dz = 0, dist = 200 } }), GROUND)
	check.eq(r.mode, "idle"); check.eq(r.yaw, 0, "no Guard, no turn")
end)

check.run("guard_off_feature", function()
	local s = Loco.new(0)
	Loco.step(s, {}, GROUND)
	local req = Loco.step(s, gpress({ guard_on = false }), GROUND)
	check.eq(s.mode, "idle")
	check.eq(s.ev.guard_start, nil)
	check.eq(still(req), true)
	Loco.step(s, { stick = GNEUTRAL, roll_pressed = true, roll_level = 1 }, GROUND)
	check.eq(s.mode, "idle", "guard_on nil = off")
end)

check.run("roll_still_rolls", function()
	local z = { [0] = 0 }
	for g = 1, 52 do z[g] = g * 8 end
	local zero = {}
	for g = 0, 52 do zero[g] = 0 end
	Loco.set_root({ roll = { z = z, x = zero, y = zero } })
	local s = Loco.new(0)
	Loco.step(s, gpress({ stick = GFWD }), GROUND)
	check.eq(s.mode, "roll", "active stick + guard_on = roll")
	-- level 0 with an active stick: no roll and no Guard (the stick is not neutral)
	local t = Loco.new(0)
	Loco.step(t, gpress({ stick = GFWD, roll_level = 0 }), GROUND)
	check.eq(t.mode ~= "roll" and t.mode ~= "guard", true, t.mode)
	Loco.set_root(nil)
end)

check.run("guard_waits_free", function()
	-- roll: free from GFR 36 (the press is read after the step's +2)
	local r = Loco.new(0)
	r.mode, r.gfr = "roll", 32
	Loco.step(r, gpress(), GROUND)
	check.eq(r.mode, "roll", "roll GFR 34")
	Loco.step(r, gpress(), GROUND)
	check.eq(r.mode, "guard", "roll GFR 36")
	-- flinch: free from 50
	local f = Loco.new(0)
	Loco.step(f, { hit = { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false } }, GROUND)
	check.eq(f.mode, "flinch")
	steps_to(f, 46)
	Loco.step(f, gpress(), GROUND)
	check.eq(f.mode, "flinch", "flinch GFR 48")
	Loco.step(f, gpress(), GROUND)
	check.eq(f.mode, "guard", "flinch GFR 50")
	-- land: GFR 0..11 refused (landNoActionEnd), 12 allowed
	local l = Loco.new(0)
	l.mode, l.gfr, l.land_age = "land", 8, 5
	Loco.step(l, gpress(), GROUND)
	check.eq(l.mode, "land", "land GFR 10")
	Loco.step(l, gpress(), GROUND)
	check.eq(l.mode, "guard", "land GFR 12")
	-- a ground swing: no free range until its end
	Loco.Combo.set_data(require("fixtures.combat_ref"))
	local a = Loco.new(0)
	a.mode, a.atk, a.gfr = "attack", "a300", 10
	Loco.step(a, gpress(), GROUND)
	check.eq(a.mode, "attack", "swing GFR 12")
	steps_to(a, 40, {})
	check.eq(a.mode, "attack")
	-- the swing's end (48) -> idle before the commands: the press on that step guards
	steps_to(a, 46, {})
	Loco.step(a, gpress(), GROUND)
	check.eq(a.mode, "guard", "after the swing's end")
	-- the Guard itself: re-press before 52 does not restart; from 52 it does
	local g = in_guard()
	steps_to(g, 48)
	Loco.step(g, gpress(), GROUND)
	check.eq(g.mode, "guard")
	check.eq(g.gfr, 50, "no restart before the free frame")
	Loco.step(g, gpress(), GROUND)
	check.eq(g.gfr, 0, "restart at 52")
	-- jump and attack are refused before the free frame too
	local j = in_guard()
	Loco.step(j, { jump_pressed = true, jump_down = true }, GROUND)
	check.eq(j.mode, "guard", "jump refused at GFR 2")
	steps_to(j, 50)
	Loco.step(j, { jump_pressed = true, jump_down = true }, GROUND)
	check.eq(j.mode, "jump", "jump at 52")
	local k = in_guard()
	Loco.step(k, { attack_pressed = true, combo_ctx = {} }, GROUND)
	check.eq(k.mode, "guard", "attack refused at GFR 2")
end)

check.run("guard_locked", function()
	local s = in_guard()
	while s.gfr < 50 do
		local req = Loco.step(s, { stick = GFWD }, GROUND)
		check.eq(s.mode, "guard", "gfr " .. s.gfr)
		check.eq(still(req), true, "no move at gfr " .. s.gfr)
	end
	local req = Loco.step(s, { stick = GFWD }, GROUND)
	check.eq(s.mode == "walk" or s.mode == "run", true, "free at 52: " .. s.mode)
	check.eq(req.move.z > 0, true, "moves on the free step")
	check.eq(s.ev.guard_end, true)
	-- no stick: plays its 60 GFR, then idle
	local t = in_guard()
	steps_to(t, 58)
	check.eq(t.mode, "guard")
	Loco.step(t, {}, GROUND)
	check.eq(t.mode, "idle", "end at 60")
	check.eq(t.ev.guard_end, true)
end)

check.run("guard_air", function()
	local s = Loco.new(0)
	s.mode = "fall"
	local AIR = { on_ground = false, got_dz = 0, req_dz = 0 }
	Loco.step(s, gpress(), AIR)
	check.eq(s.mode, "fall", "no air guard")
	-- the take-off (A003 GFR 0..3, still on the ground) is not a free range either
	local t = Loco.new(0)
	Loco.step(t, { jump_pressed = true, jump_down = true }, GROUND)
	check.eq(t.mode, "jump")
	Loco.step(t, gpress({ jump_down = true }), GROUND)
	check.eq(t.mode, "jump", "take-off")
end)

check.run("block_reflect", function()
	local s = in_guard()
	steps_to(s, 10)
	local req = Loco.step(s, { block = { seq = 1, dir = { x = 1, y = 0 } } }, GROUND)
	check.eq(s.mode, "reflect")
	check.eq(s.gfr, 0)
	check.eq(s.ev.block, true)
	check.eq(s.block_result, "window")
	check.eq(s.block_done, 1)
	check.eq(s.guard_inv, Params.guardInvuln.value)
	check.near(s.yaw, math.atan2(-1, 0), 1e-9, "faces the attack (-dir)")
	check.near(s.want_yaw, s.yaw, 1e-12)
	check.eq(req.anim, "reflect")
	check.near(req.move.x, Guard.slide_step(0), 1e-9, "slide along dir")
	check.near(req.move.z, 0, 1e-9)
	check.eq(req.edge, Params.edgeProbe.value, "ledge probe while sliding")
	-- the same seq again: consumed once
	req = Loco.step(s, { block = { seq = 1, dir = { x = 1, y = 0 } } }, GROUND)
	check.eq(s.gfr, 2)
	check.eq(s.ev.block, nil)
	check.eq(s.guard_inv, Params.guardInvuln.value - GSTEP)
	check.near(req.move.x, Guard.slide_step(2), 1e-9)
	-- the slide decays: GFR 4.. step by step = Guard.slide_step while it is above the push stop (1 cm/GFR)
	for g = 4, 24, 2 do
		req = Loco.step(s, {}, GROUND)
		check.near(req.move.x, Guard.slide_step(g), 1e-9, "slide gfr " .. g)
	end
	-- locked until 40 (stick ignored), then free
	steps_to(s, 36, { stick = GFWD })
	check.eq(s.mode, "reflect")
	Loco.step(s, { stick = GFWD }, GROUND)
	check.eq(s.mode, "reflect", "gfr 38")
	Loco.step(s, { stick = GFWD }, GROUND)
	check.eq(s.mode == "walk" or s.mode == "run", true, "free at 40")
	check.eq(s.ev.guard_end, true)
	-- with no stick it plays 70 GFR
	local t = in_guard()
	steps_to(t, 6)
	Loco.step(t, { block = { seq = 5, dir = { x = 0, y = -1 } } }, GROUND)
	check.near(t.yaw, 0, 1e-9, "dir -z: faces +z")
	steps_to(t, 68)
	check.eq(t.mode, "reflect")
	Loco.step(t, {}, GROUND)
	check.eq(t.mode, "idle", "end at 70")
end)

-- user, 2026-12-28 (Sephiroth's fast blows): "sora only blocks some of the hits". A blow every `every` GFR from in front, Square mashed: none gets through
-- (slower ones can: at 44 the second meets the new Guard before its window at 6 and the third after its end at 37. That gap is KH2's own data)
check.run("fast blows against a mashed Guard: every one is stopped", function()
	local Guard = require("kh2sora.core.guard")
	for _, every in ipairs({ 14, 20, 26, 34 }) do
		local s, seq, t, first, through, n = in_guard(), 0, 0, nil, 0, 0
		steps_to(s, 10)
		for i = 1, 300 do
			local inp = i % 4 == 0 and gpress() or {}
			if t % every == 0 then
				local r, kind = Guard.decide({ mode = s.mode, gfr = s.gfr, inv = s.guard_inv, face = s.yaw, pos = { x = 0, y = 0 } },
					{ type = Guard.DMG.SLASH, has_source = true, src = { x = math.sin(s.yaw), y = math.cos(s.yaw) } })
				n = n + 1
				if r ~= "block" then through, first = through + 1, first or t end
				if kind == "window" then seq = seq + 1; inp.block = { seq = seq, dir = { x = -math.sin(s.yaw), y = -math.cos(s.yaw) } } end
			end
			Loco.step(s, inp, GROUND)
			t = t + GSTEP
		end
		check.eq(through, 0, string.format("a blow every %d GFR: %d of %d got through, the first at %s", every, through, n, tostring(first)))
	end
end)

check.run("block_in_reflect", function()
	local s = in_guard()
	steps_to(s, 10)
	Loco.step(s, { block = { seq = 1, dir = { x = 1, y = 0 } } }, GROUND)
	steps_to(s, 10)
	local inv = s.guard_inv
	local yaw = s.yaw
	Loco.step(s, { block = { seq = 2, dir = { x = 0, y = 1 } } }, GROUND)
	check.eq(s.mode, "reflect")
	check.eq(s.gfr, 12, "no restart")
	check.eq(s.block_result, "reflect")
	check.eq(s.block_done, 2)
	check.eq(s.guard_inv, inv - GSTEP, "no new 80 frames")
	check.near(s.yaw, yaw, 1e-12, "no new facing")
	-- the 80 frames outlast the Reflect's window: a Guard pressed at its free frame blocks in full again, with 80 new ones (EXE does not look at +0xD70)
	steps_to(s, 38)
	Loco.step(s, gpress(), GROUND)
	check.eq(s.mode, "guard")
	check.eq(s.guard_inv > 0, true)
	steps_to(s, 10)
	Loco.step(s, { block = { seq = 3, dir = { x = 1, y = 0 } } }, GROUND)
	check.eq(s.mode, "reflect", "a new Reflect")
	check.eq(s.block_result, "window")
	check.eq(s.guard_inv, Params.guardInvuln.value)
	check.eq(s.block_done, 3)
	-- a hit is refused while the 80 frames run (EXE)
	check.eq(Loco.hit(s, { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false }), false)
	-- a block after the Guard was left (a hit replaced it): no reaction
	local h = in_guard()
	Loco.step(h, { hit = { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false } }, GROUND)
	check.eq(h.mode, "flinch")
	check.eq(h.ev.guard_end, true, "a hit ends the Guard")
	Loco.step(h, { block = { seq = 9, dir = { x = 1, y = 0 } } }, GROUND)
	check.eq(h.mode, "flinch")
	check.eq(h.block_result, "late")
	check.eq(h.block_done, 9)
end)

-- abila guard review I1: whatever the mode does with it (a drive-in, a flinch, the air), the step takes the block's seq, so the
-- server's "queued" protection (BlockSeq ~= KS_block_done) ends with it
check.run("block_always_taken", function()
	for _, m in ipairs({ "drive", "entry", "flinch", "fall", "idle" }) do
		local s = Loco.new(0)
		s.mode, s.gfr = m, 4
		if m == "drive" then s.drive_to = 1 elseif m == "entry" then s.form = 1 elseif m == "flinch" then s.anim = "flinch_f" end
		Loco.step(s, { drive_on = true, form_lv = { [1] = 1 }, abil_a = true, block = { seq = 7, dir = { x = 1, y = 0 } } },
			{ on_ground = m ~= "fall", got_dz = 0, req_dz = 0 })
		check.eq(s.block_done, 7, m); check.eq(s.block_result, "late", m); check.eq(s.guard_inv, 0, m)
	end
end)

-- guesses2-ghidra 10: atkp 161's window in Flash Step (a318 22..30) = the full Guard deflect: the server's block cuts the swing
check.run("block_cuts_flash_step", function()
	local function swing()
		local s = Loco.new(0)
		s.mode, s.atk, s.gfr, s.yaw, s.want_yaw = "attack", "a318", 24, 0, 0
		return s
	end
	local s = swing()
	local m = s.mseq
	local req = Loco.step(s, { abil_a = true, guard_on = true, block = { seq = 1, dir = { x = 1, y = 0 } } }, GROUND)
	check.eq(s.mode, "reflect")
	check.eq(s.gfr, 0)
	check.eq(s.atk, nil, "the swing is over")
	check.eq(s.ev.swing_end, true)
	check.eq(s.block_result, "window")
	check.eq(s.guard_inv, Params.guardInvuln.value)
	check.eq(s.mseq, Loco.next_seq({ mseq = m }), "a new motion instance")
	check.near(s.yaw, math.atan2(-1, 0), 1e-9, "faces the attack")
	check.eq(req.anim, "reflect")
	check.near(req.move.x, Guard.slide_step(0), 1e-9, "only the slide, no swing root")
	-- from here the same as a Guard's Reflect, also through the pack (what the client predicts on)
	local g = in_guard()
	steps_to(g, 10)
	Loco.step(g, { block = { seq = 1, dir = { x = 1, y = 0 } } }, GROUND)
	local u = GPack.unpack(GPack.pack(s))
	for _ = 1, 36 do
		local a, b = Loco.step(u, { abil_a = true }, GROUND), Loco.step(g, {}, GROUND)
		check.eq(u.mode, g.mode); check.eq(u.gfr, g.gfr); check.eq(u.guard_inv, g.guard_inv)
		check.near(a.move.x, b.move.x, 1e-9); check.near(u.yaw, g.yaw, 1e-9)
	end
	-- feature 0 = main: a block outside the Guard starts nothing
	local o = swing()
	Loco.step(o, { block = { seq = 1, dir = { x = 1, y = 0 } } }, GROUND)
	check.eq(o.mode, "attack")
	check.eq(o.block_result, "late")
	-- an air swing never: A321 needs the ground
	local a = Loco.new(0)
	a.mode, a.atk, a.gfr = "airattack", "a330", 10
	Loco.step(a, { abil_a = true, block = { seq = 1, dir = { x = 1, y = 0 } } }, { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(a.mode ~= "reflect", true, "air swing")
	check.eq(a.block_result, "late")
end)

check.run("inv_ticks", function()
	local s = Loco.new(0)
	s.guard_inv = 5
	Loco.step(s, {}, GROUND)
	check.eq(s.guard_inv, 3)
	Loco.step(s, { stick = GFWD }, GROUND)
	check.eq(s.guard_inv, 1)
	Loco.step(s, {}, GROUND)
	check.eq(s.guard_inv, 0)
	Loco.step(s, {}, GROUND)
	check.eq(s.guard_inv, 0, "never below 0")
	check.eq(Loco.new(0).guard_inv, 0)
	check.eq(Loco.new(0).block_done, 0)
end)

check.run("reset_clears", function()
	local byName = {}
	for _, v in ipairs(GNetVars.reset_values()) do byName[v[1]] = v[2] end
	check.eq(byName.KS_guard_inv, 0)
	check.eq(byName.KS_block_done, 0)
	local types = {}
	for _, v in ipairs(GNetVars.list()) do types[v[3]] = v[1] end
	check.eq(types.KS_guard_inv, "Int")
	check.eq(types.KS_block_done, "Int")
	check.eq(types.BlockSeq, "Int")
	check.eq(types.BlockDir, "Vector")
	for ty, n in pairs(GNetVars.count()) do check.eq(n <= GNetVars.MAX_PER_TYPE, true, ty .. " " .. n) end
end)

check.run("guard_packs", function()
	local s = in_guard()
	steps_to(s, 10)
	Loco.step(s, { block = { seq = 4, dir = { x = 0.6, y = 0.8 } } }, GROUND)
	local u = GPack.unpack(GPack.pack(s))
	check.eq(u.mode, "reflect")
	check.eq(u.guard_inv, s.guard_inv)
	check.eq(u.block_done, 4)
	check.eq(GPack.mode_name(GPack.mode_id("guard")), "guard")
	check.eq(GPack.mode_id("guard") > 13 and GPack.mode_id("reflect") > 13, true, "appended: old ids kept")
	-- the packed state runs on the same as the live one
	for _ = 1, 10 do
		local a = Loco.step(s, {}, GROUND)
		local b = Loco.step(u, {}, GROUND)
		check.near(a.move.x, b.move.x, 1e-9)
		check.near(a.move.z, b.move.z, 1e-9)
		check.eq(u.mode, s.mode)
		u = GPack.unpack(GPack.pack(u))
	end
end)

-- merge with the sound plan: every Guard / Reflect start is a new motion instance (state.mseq, cl_sound.lua's key);
-- a hit repelled in the Reflect's window and an invulnerable block start nothing
check.run("guard_mseq", function()
	local s = Loco.new(0)
	Loco.step(s, {}, GROUND)
	local m0 = s.mseq
	Loco.step(s, gpress(), GROUND)
	check.eq(s.mode, "guard")
	check.eq(s.mseq, Loco.next_seq({ mseq = m0 }), "guard start bumps")
	steps_to(s, 50)
	local m1 = s.mseq
	Loco.step(s, gpress(), GROUND)
	check.eq(s.gfr, 0)
	check.eq(s.mseq, Loco.next_seq({ mseq = m1 }), "guard restart at 52 bumps")
	steps_to(s, 10)
	local m2 = s.mseq
	Loco.step(s, { block = { seq = 1, dir = { x = 1, y = 0 } } }, GROUND)
	check.eq(s.mode, "reflect")
	check.eq(s.mseq, Loco.next_seq({ mseq = m2 }), "reflect cut in bumps")
	local m3 = s.mseq
	steps_to(s, 10)
	Loco.step(s, { block = { seq = 2, dir = { x = 1, y = 0 } } }, GROUND)
	check.eq(s.block_result, "reflect")
	check.eq(s.mseq, m3, "repelled in the window: no new instance")
	local u = GPack.unpack(GPack.pack(s))
	check.eq(u.mseq, s.mseq, "packs")
end)

-- ================================================================ drive task 6: Drive Forms in the predicted step
-- input.drive_on (kh2sora_feature_drive), input.form_lv, input.drive = { seq, form } (the server's queue head)
local Forms = require("kh2sora.core.forms")
Loco.Combo.set_data(require("fixtures.combat_ref").valor, 1) -- form 1 only: the base data stays as the tests above had it

-- one standing jump in the toy world: -> the highest body y over the start, the jump step's state
local function jump_peak(form, lv, on, hjump_off)
	local s = Loco.new(0)
	s.form = form
	local B = { x = 0, y = 0, z = 0 }
	local wr = { on_ground = true, got_dz = 0, req_dz = 0 }
	local top, seq, h = 0, nil, nil
	for i = 1, 120 do
		local req = Loco.step(s, { jump_pressed = i == 1, jump_down = true, drive_on = on, form_lv = { [1] = lv }, hjump_off = hjump_off }, wr)
		if i == 1 then seq, h = s.jump_seq, s.ev.jump_h end
		wr = move_body(flat, B, req)
		if B.y > top then top = B.y end
		if i > 5 and wr.on_ground then break end
	end
	return top, seq, h
end

check.run("hj_heights", function()
	-- KH2 fmab HighJumpHeight (DATA 03system pref) by High Jump level; base = Valor's Growth - 1 (EXE)
	local want = { [0] = { 185, 235, 310, 385 }, [1] = { 235, 310, 385, 585 } }
	for form = 0, 1 do
		for i, lv in ipairs({ 1, 3, 5, 7 }) do
			local top, _, h = jump_peak(form, lv, true)
			check.near(top, want[form][i], 0.5, "form " .. form .. " lv " .. lv)
			check.eq(h, want[form][i], "ev.jump_h form " .. form .. " lv " .. lv)
		end
	end
	for _, lv in ipairs({ 1, 3, 5, 7 }) do
		check.near((jump_peak(0, lv, false)), 185, 0.5, "feature off: 185, lv " .. lv)
		check.near((jump_peak(1, lv, false)), 185, 0.5, "feature off with a stale form: base (reverted) lv " .. lv)
	end
	-- task 11 parity: feature off = main's events exactly (main has no ev.jump_h; MOVE ev= lines must match main)
	local _, _, hoff = jump_peak(0, 7, false)
	check.eq(hoff, nil, "feature off: no ev.jump_h")
end)

check.run("test_loco_hjump_off", function() -- HUD H4: High Jump switched off on the ability screen = level 0 in the base form only
	local top, seq, h = jump_peak(0, 7, true, true)
	check.near(top, 185, 0.5, "base"); check.eq(seq, "jump", "base motion"); check.eq(h, 185, "ev.jump_h")
	top, seq, h = jump_peak(1, 7, true, true)
	check.near(top, 585, 0.5, "Valor keeps his own"); check.eq(seq, "hjump", "motion"); check.eq(h, 585, "ev.jump_h")
end)

check.run("hj_seq", function()
	for form = 0, 1 do
		for lv = 1, 7 do
			local _, seq = jump_peak(form, lv, true)
			local hjl = Forms.hj_level(form, lv)
			check.eq(seq, hjl > 0 and "hjump" or "jump", "form " .. form .. " lv " .. lv)
		end
	end
	local _, seq = jump_peak(0, 7, false)
	check.eq(seq, "jump", "feature off")
	-- the request's anim and the packed Bool
	local s = Loco.new(0)
	local req = Loco.step(s, { jump_pressed = true, jump_down = true, drive_on = true, form_lv = { [1] = 7 } }, GROUND)
	check.eq(req.anim, "hjump"); check.eq(s.hjump, true)
	s = Loco.new(0)
	req = Loco.step(s, { jump_pressed = true, jump_down = true }, GROUND)
	check.eq(req.anim, "jump"); check.eq(s.hjump, false)
end)

check.run("valor_run", function()
	local function speed(form, on)
		local s = Loco.new(0)
		s.form = form
		local req
		for _ = 1, 3 do req = Loco.step(s, { stick = GFWD, drive_on = on, form_lv = { [1] = 1 } }, GROUND) end
		return req.move.z / 2, s.mode
	end
	local v, m = speed(1, true)
	check.near(v, 12, 1e-9, "Valor run 12 cm/GFR (DATA prty moveset 2)"); check.eq(m, "run")
	check.near((speed(0, true)), 8, 1e-9, "base 8")
	check.near((speed(1, false)), 8, 1e-9, "feature off: base")
end)

local function DI(seq, form, extra)
	local t = { drive_on = true, form_lv = { [1] = 1 }, drive = { seq = seq, form = form } }
	for k, v in pairs(extra or {}) do t[k] = v end
	return t
end

check.run("queue_once", function()
	-- Review Focus 5: a seq is taken once; another while the drive-in runs is refused
	local s = Loco.new(0)
	local starts = 0
	Loco.step(s, DI(1, 1), GROUND)
	if s.ev.drive_start then starts = starts + 1 end
	check.eq(s.mode, "drive"); check.eq(s.ev.drive_start, 1); check.eq(s.drive_done, 1)
	Loco.step(s, DI(1, 1), GROUND)
	if s.ev.drive_start then starts = starts + 1 end
	check.eq(starts, 1, "the same seq twice = one drive_start")
	Loco.step(s, DI(2, 1), GROUND)
	check.eq(s.ev.drive_refused, "pending"); check.eq(s.ev.drive_start, nil)
	check.eq(s.drive_done, 2, "the refused seq is taken (DriveSeq never skips)")
	check.eq(s.mode, "drive")
	-- in the form: a Drive is refused, a Revert taken
	local f = Loco.new(0)
	f.form = 1
	Loco.step(f, DI(5, 1), GROUND)
	check.eq(f.ev.drive_refused, "form"); check.eq(f.form, 1); check.eq(f.drive_done, 5)
	Loco.step(f, DI(6, 0), GROUND)
	check.eq(f.form, 0); check.eq(f.ev.revert, "queue")
	-- a revert with no form: refused
	Loco.step(f, DI(7, 0), GROUND)
	check.eq(f.ev.drive_refused, "noform"); check.eq(f.drive_done, 7)
	-- feature off: the queue is not read (main)
	local o = Loco.new(0)
	Loco.step(o, { drive = { seq = 1, form = 1 } }, GROUND)
	check.eq(o.mode, "idle"); check.eq(o.drive_done, 0)
end)

check.run("drivein_timeline", function()
	local s = Loco.new(0)
	local log = {}
	local req = Loco.step(s, DI(1, 1, { stick = GFWD }), GROUND)
	check.eq(s.mode, "drive"); check.eq(s.gfr, 0); check.eq(s.form, 0); check.eq(req.anim, "drivein")
	check.eq(still(req), true, "intent zeroed")
	check.eq(s.iframes > 0, true)
	local entered, idle_at
	for i = 1, 40 do
		req = Loco.step(s, DI(1, 1, { stick = GFWD, jump_pressed = i == 3, attack_pressed = i == 4, roll_pressed = i == 5,
			roll_level = 2, combo_ctx = { targets = {} } }), GROUND)
		log[#log + 1] = s.mode .. "@" .. s.gfr
		if s.mode == "drive" then
			check.eq(s.form, 0, "form 0 in the drive-in, gfr " .. s.gfr)
			check.eq(s.gfr < 40, true)
			check.eq(still(req), true)
		end
		if s.ev.form_enter then
			entered = i
			check.eq(s.ev.form_enter, 1); check.eq(s.form, 1); check.eq(s.mode, "entry"); check.eq(s.gfr, 0)
			check.eq(req.anim, "entry")
		end
		if s.mode == "drive" or s.mode == "entry" then
			check.eq(s.iframes > 0, true, "iframes through " .. s.mode .. "@" .. s.gfr)
		end
		if not idle_at and entered and s.mode ~= "entry" then idle_at = i end
	end
	check.eq(entered, 20, "GFR 40 = the 20th step after the start: " .. table.concat(log, " "))
	check.eq(idle_at, 23, "entry 6 GFR (DATA slot 215) -> the 3rd step after the swap")
	check.eq(s.form, 1)
	-- a hit in the drive-in is refused (iframes)
	local h = Loco.new(0)
	Loco.step(h, DI(1, 1), GROUND)
	Loco.step(h, DI(1, 1, { hit = { react = 3, ks1 = 125, ks2 = 0, dir = { x = 0, z = 1 } } }), GROUND)
	check.eq(h.hit_result, false); check.eq(h.mode, "drive")
end)

-- D-DF-4: Drive in the air. EXE: action 0, the velocity 0, motion A120 (range 3 over all of it): he hangs; EXE: the
-- entry in the fly action with no speed (hangs too), then the fall from rest
local AIRW = { on_ground = false, got_dz = 0, req_dz = 0 }
-- the hurt motions' range 14 from GFR 8 (DATA P_EX100.mset slots 42 .. 78), which the small fixture leaves out
local function with_rc(fn)
	local ref = require("fixtures.combat_ref")
	local m = {}
	for k, v in pairs(ref.motion) do m[k] = v end
	for k, n in pairs({ blow_f = 28, airflinch_f = 36, flinch_f = 70 }) do
		local r = {}
		for a, b in pairs(m[k] or { frames = n }) do r[a] = b end
		r.rc = { { 8, n - 1 } }
		m[k] = r
	end
	m.jump = m.jump or { frames = 26, free_from = 8 }
	Loco.Combo.set_data({ ptya = ref.ptya, motion = m, atkp = ref.atkp })
	local ok, err = pcall(fn)
	Loco.Combo.set_data(ref)
	assert(ok, err)
end
local function in_air(mode, f)
	local s = Loco.new(0)
	s.mode, s.gfr, s.y = mode, 12, 300
	s.arc, s.air = { h = 200, apex = 20, base = 100 }, 10
	s.vel.x, s.vel.y, s.vel.z = 5, 4, 7
	for k, v in pairs(f or {}) do s[k] = v end
	return s
end
check.run("drive_in_the_air", function() with_rc(function()
	for _, c in ipairs({ { "fall" }, { "jump" }, { "jump", { hjump = true, jump_seq = "hjump" } }, { "adodge" }, { "glide" }, { "hover" }, { "airrecover" },
		{ "blow", { anim = "blow_f" } }, { "airflinch", { anim = "airflinch_f" } } }) do
		local s = in_air(c[1], c[2])
		local tag = c[1] .. (c[2] and c[2].hjump and " (high)" or "")
		local req = Loco.step(s, DI(1, 1, { stick = GFWD }), AIRW)
		check.eq(s.mode, "drive", tag); check.eq(s.ev.drive_start, 1, tag); check.eq(req.air, true, tag .. ": the floor below does not pull him down")
		local n, nohit = 1, 0
		while (s.mode == "drive" or s.mode == "entry") and n < 60 do
			check.eq(still(req) and req.move.y == 0, true, tag .. " hangs at " .. s.mode .. "@" .. s.gfr)
			nohit = nohit + 2
			req = Loco.step(s, DI(1, 1, { stick = GFWD, jump_pressed = true }), AIRW); n = n + 1
		end
		check.eq(s.form, 1, tag); check.eq(s.mode, "fall", tag .. ": the entry ends in a fall")
		check.eq(nohit, 46, tag .. ": 40 + 6 GFR without a hit, as on the floor"); check.eq(s.iframes, 0, tag)
		check.eq(s.adodge_ok, true, tag .. ": a new Sora: his dodge is there"); check.eq(s.hjump, false); check.eq(s.d74 or 0, 0)
		local y = 0
		for _ = 1, 5 do req = Loco.step(s, DI(1, 1), { on_ground = false, got_dz = y, req_dz = y }); y = req.move.y end
		check.eq(y < 0, true, tag .. " falls"); check.eq(y > -20, true, tag .. ": from rest, not with the speed of before: " .. y)
		Loco.step(s, DI(1, 1), { on_ground = true, got_dz = y, req_dz = y }); check.eq(s.mode, "land", tag)
	end
end) end)

check.run("drive_air_near_floor_and_moving_floor", function()
	-- a floor within 24 cm takes him (EXE), one that comes up under him too; one that leaves him leaves him hanging
	local s = in_air("fall")
	Loco.step(s, DI(1, 1), AIRW)
	local req = Loco.step(s, DI(1, 1), { on_ground = false, got_dz = 0, req_dz = 0, floor_high = false })
	check.eq(req.air, false, "24 cm: down to the floor"); check.eq(s.mode, "drive")
	req = Loco.step(s, DI(1, 1), { on_ground = true, got_dz = -5, req_dz = 0 }); check.eq(req.air, false)
	req = Loco.step(s, DI(1, 1), { on_ground = false, got_dz = 0, req_dz = 0, floor_high = true }); check.eq(req.air, true)
	for _ = 1, 30 do Loco.step(s, DI(1, 1), { on_ground = true, got_dz = 0, req_dz = 0 }) if s.mode == "idle" then break end end
	check.eq(s.mode, "idle", "a floor under him at the end: he stands")
end)

check.run("drive_refused_by_the_motion", function() with_rc(function()
	-- DATA range 14 from GFR 8 in the blow and the flinches; before it nothing (EXE); the take-off too
	for _, c in ipairs({ { "blow", "blow_f" }, { "airflinch", "airflinch_f" }, { "flinch", "flinch_f" } }) do
		local s = in_air(c[1], { anim = c[2], gfr = 2 })
		Loco.step(s, DI(1, 1), c[1] == "flinch" and GROUND or AIRW)
		check.eq(s.ev.drive_refused, "busy", c[1]); check.eq(s.mode ~= "drive", true)
	end
	local s = Loco.new(0)
	Loco.step(s, { jump_pressed = true, jump_down = true, drive_on = true }, GROUND)
	Loco.step(s, DI(1, 1), GROUND); check.eq(s.ev.drive_refused, "busy", "take-off")
end) end)

check.run("revert_in_the_air_and_out_of_a_blow", function()
	-- EXE: allowed; falling, his sideways speed kept; a plain fall goes on, a blow's starts from rest
	for _, m in ipairs({ "fall", "jump" }) do
		local s = in_air(m, { form = 1 })
		Loco.step(s, DI(1, 0), AIRW)
		check.eq(s.form, 0); check.eq(s.ev.revert, "queue", m); check.eq(s.mode == "drive", false)
	end
	local s = in_air("blow", { form = 1, anim = "blow_f" })
	local req = Loco.step(s, DI(1, 0), AIRW)
	check.eq(s.form, 0); check.eq(s.mode, "fall", "the blow is over"); check.eq(req.move.y <= 0 and req.move.y > -20, true)
	s = in_air("flinch", { form = 1, anim = "flinch_f" })
	Loco.step(s, DI(1, 0), GROUND)
	check.eq(s.form, 0); check.eq(s.mode, "idle", "a new Sora stands")
end)

check.run("revert_during_drivein", function()
	-- Review Focus 5: a Revert request before the swap: refused, the drive-in goes on and enters once
	local s = Loco.new(0)
	local starts, enters = 0, 0
	for i = 1, 30 do
		local seq, form = 1, 1
		if i >= 5 then seq, form = 2, 0 end
		Loco.step(s, DI(seq, form), GROUND)
		if s.ev.drive_start then starts = starts + 1 end
		if s.ev.form_enter then enters = enters + 1 end
		if i == 5 then check.eq(s.ev.drive_refused, "pending"); check.eq(s.ev.revert, nil) end
	end
	check.eq(starts, 1); check.eq(enters, 1)
	check.eq(s.form, 1, "the queued revert did not cancel the form"); check.eq(s.drive_done, 2)
end)

check.run("revert_on_off", function()
	-- Review Focus 2: kh2sora_feature_drive -> 0 mid-form, mid-drive-in and mid-entry: base at once, no error
	local s = Loco.new(0)
	s.form = 1
	Loco.step(s, { stick = GFWD, drive_on = true }, GROUND)
	check.eq(s.mode, "run")
	Loco.step(s, { stick = GFWD, drive_on = false }, GROUND)
	check.eq(s.form, 0); check.eq(s.ev.revert, "off"); check.eq(s.mode, "run")
	Loco.step(s, { stick = GFWD }, GROUND)
	check.eq(s.ev.revert, nil, "once")
	local d = Loco.new(0)
	Loco.step(d, DI(1, 1), GROUND)
	for _ = 1, 5 do Loco.step(d, DI(1, 1), GROUND) end
	Loco.step(d, { drive = { seq = 1, form = 1 } }, GROUND)
	check.eq(d.mode, "idle"); check.eq(d.form, 0); check.eq(d.ev.revert, "off"); check.eq(d.iframes, 0)
	for _ = 1, 30 do Loco.step(d, {}, GROUND) end
	check.eq(d.form, 0, "no swap later")
	local e = Loco.new(0)
	for _ = 1, 21 do Loco.step(e, DI(1, 1), GROUND) end
	check.eq(e.mode, "entry")
	Loco.step(e, {}, GROUND)
	check.eq(e.mode, "idle"); check.eq(e.form, 0); check.eq(e.ev.revert, "off")
	-- an air swing in the form with the feature going off: the swing is cut to Fall (base data from here)
	local a = Loco.new(0)
	a.form = 1
	Loco.step(a, { roll_pressed = true, drive_on = true }, GROUND)
	check.eq(a.mode, "airattack")
	Loco.step(a, {}, { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(a.mode, "fall"); check.eq(a.form, 0); check.eq(a.ev.revert, "off")
end)

check.run("roll_in_valor", function()
	-- slot 838 (A180 Dodge Roll) is not in P_EX100_BTLF.mset (drive task 1 pin): stick active Square = nothing
	local s = Loco.new(0)
	s.form = 1
	for _ = 1, 3 do Loco.step(s, { stick = GFWD, drive_on = true }, GROUND) end
	Loco.step(s, { stick = GFWD, drive_on = true, roll_pressed = true, roll_level = 2 }, GROUND)
	check.eq(s.mode, "run"); check.eq(s.ev.roll_refused, "form"); check.eq(s.ev.roll_start, nil)
	-- base: unchanged
	local b = Loco.new(0)
	local z, zero = {}, {}
	for g = 0, 52 do z[g], zero[g] = g * 8, 0 end -- SYNTHETIC roll track (as test_gun_face_*)
	Loco.set_root({ roll = { z = z, x = zero, y = zero } })
	for _ = 1, 3 do Loco.step(b, { stick = GFWD, drive_on = true }, GROUND) end
	Loco.step(b, { stick = GFWD, drive_on = true, roll_pressed = true, roll_level = 2 }, GROUND)
	check.eq(b.mode, "roll"); check.eq(b.ev.roll_refused, nil)
	-- Valor with the roll root present: still no roll
	local v = Loco.new(0)
	v.form = 1
	for _ = 1, 3 do Loco.step(v, { stick = GFWD, drive_on = true }, GROUND) end
	Loco.step(v, { stick = GFWD, drive_on = true, roll_pressed = true, roll_level = 2 }, GROUND)
	check.eq(v.mode, "run"); check.eq(v.ev.roll_refused, "form")
	Loco.set_root(nil)
end)

check.run("drive_refused_states", function() with_rc(function()
	-- a request the step cannot take (airborne / hurt by now): refused, the seq taken, no drive-in
	local s = Loco.new(0)
	Loco.step(s, { jump_pressed = true, jump_down = true }, GROUND)
	for _ = 1, 2 do Loco.step(s, { jump_down = true }, { on_ground = false, got_dz = 10, req_dz = 10 }) end
	Loco.step(s, DI(1, 1, { jump_down = true }), { on_ground = false, got_dz = 10, req_dz = 10 })
	check.eq(s.ev.drive_refused, "busy", "a jump before its GFR 8 (range 1)"); check.eq(s.drive_done, 1); check.eq(s.mode ~= "drive", true)
	local f = Loco.new(0)
	Loco.step(f, { hit = { react = 3, ks1 = 125, ks2 = 0, dir = { x = 0, z = 1 } } }, GROUND)
	check.eq(f.mode, "flinch")
	Loco.step(f, DI(1, 1), GROUND)
	check.eq(f.ev.drive_refused, "busy"); check.eq(f.mode, "flinch")
end) end)

check.run("drive_state", function()
	-- Drive.request_ok's st from the Loco state (Review Focus 1)
	local s = Loco.new(0)
	local st = Loco.drive_state(s)
	check.eq(st.grounded, true); check.eq(st.free, true)
	Loco.step(s, { jump_pressed = true, jump_down = true }, GROUND)
	st = Loco.drive_state(s)
	check.eq(st.grounded, false, "the take-off")
	local a = Loco.new(0)
	Loco.set_root(require("fixtures.root_ref"))
	a.mode, a.atk = "attack", "a300"
	check.eq(Loco.drive_state(a).free, false, "mid-swing")
	a.mode = "flinch"
	check.eq(Loco.drive_state(a).free, false, "hit reaction")
	a.mode = "drive"
	check.eq(Loco.drive_state(a).free, false, "drive-in")
	a.mode = "fall"
	check.eq(Loco.drive_state(a).grounded, false)
	a.mode = "land"
	check.eq(Loco.drive_state(a).free, true)
end)

check.run("drive_no_walkoff", function()
	-- A120 has range 3 NO_GRAVITY over its whole length (DATA P_EX100.mset slot 210, nograv 0..159): no walk-off
	local s = Loco.new(0)
	Loco.step(s, DI(1, 1), GROUND)
	local req = Loco.step(s, DI(1, 1), { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(s.mode, "drive"); check.eq(req.move.y == 0 and still(req), true); check.eq(s.ev.walkoff, nil)
end)

check.run("hjump_cleared_on_off", function()
	-- drive final fix (T6-M1): the feature going off mid High Jump drops the High Jump (packed hjump, anim) at once
	local s = Loco.new(0)
	local AIR = { on_ground = false, got_dz = 10, req_dz = 10 }
	local req = Loco.step(s, { jump_pressed = true, jump_down = true, drive_on = true, form_lv = { [1] = 7 } }, GROUND)
	check.eq(s.hjump, true); check.eq(req.anim, "hjump")
	req = Loco.step(s, { jump_down = true, drive_on = true, form_lv = { [1] = 7 } }, AIR)
	check.eq(s.mode, "jump"); check.eq(req.anim, "hjump")
	req = Loco.step(s, { jump_down = true, drive_on = false }, AIR)
	check.eq(s.hjump, false, "hjump off"); check.eq(s.jump_seq, "jump", "jump_seq off")
	check.eq(req.anim, "jump", "anim off")
	-- the same in Valor (the form block)
	local v = Loco.new(0)
	v.form = 1
	Loco.step(v, { jump_pressed = true, jump_down = true, drive_on = true, form_lv = { [1] = 1 } }, GROUND)
	check.eq(v.hjump, true)
	Loco.step(v, { jump_down = true, drive_on = true, form_lv = { [1] = 1 } }, AIR)
	Loco.step(v, { jump_down = true, drive_on = false }, AIR)
	check.eq(v.hjump, false); check.eq(v.jump_seq, "jump"); check.eq(v.form, 0)
end)

check.run("formP_reset_after_step", function()
	-- drive final fix (T6-M3): one Loco module steps every player; a Valor step leaves no form behind for the next
	local v = Loco.new(0)
	v.form = 1
	Loco.step(v, { stick = GFWD, drive_on = true }, GROUND)
	check.eq(Loco.step_form(), 0, "after a Valor step")
end)

-- ================================================================ master task 4: Aerial Dodge (growth 2) and Master Form
-- EXE (JUMP's jump command) / EXE (the once-per-airtime bit); DATA fmab AirDodgeHeight / AirDodgeSpeed,
-- A160 range 1 from GFR 4. The motion table here is hand set with the DATA free ranges the gate and the attack read.
local Pstep = Params.physStep.value
local MDATA = { ptya = require("fixtures.combat_ref").ptya, motion = { a160 = { frames = 12, free_from = 4 },
	fall = { frames = 32, free_from = 0 }, jump = { frames = 26, free_from = 8 }, idle = { frames = 180, free_from = 0 },
	a330 = { frames = 60, combo_from = 22 } } }

-- a stepper in the toy world: D.step(input) -> request; D.s / D.B; every input gets the dodge / form switches
local function dodger(form, lv, W, opts)
	local D = { s = Loco.new(0), B = { x = 0, y = 0, z = 0 }, W = W or flat, w = { on_ground = true, got_dz = 0, req_dz = 0 } }
	D.s.form = form
	D.base = { drive_on = true, adodge_on = true, form_lv = { [1] = 1, [4] = lv } }
	for k, v in pairs(opts or {}) do D.base[k] = v end
	function D.step(t)
		local inp = {}
		for k, v in pairs(D.base) do inp[k] = v end
		for k, v in pairs(t or {}) do inp[k] = v end
		local req = Loco.step(D.s, inp, D.w)
		D.w = move_body(D.W, D.B, req)
		return req
	end
	-- jump and rise to the apex: the step Loco is in Fall and has stopped rising
	function D.to_apex()
		D.step({ jump_pressed = true, jump_down = true })
		for _ = 1, 60 do
			local y = D.B.y
			D.step({ jump_down = true })
			if D.s.mode == "fall" and D.B.y <= y then return end
		end
		error("no apex")
	end
	return D
end
-- dodge now; -> the peak over the press height, the press step's request
local function dodge_peak(D, held)
	local y0 = D.B.y
	local req = D.step({ jump_pressed = true, jump_down = true })
	local top = D.B.y
	for _ = 1, 80 do
		D.step({ jump_down = held })
		if D.B.y > top then top = D.B.y end
		if D.s.mode == "land" then break end
	end
	return top - y0, req
end

check.run("dodge_heights", function()
	local function h(form, lv)
		local D = dodger(form, lv)
		D.to_apex()
		local top, req = dodge_peak(D, true)
		return top, req
	end
	for lv, want in pairs({ [1] = 145, [3] = 155, [5] = 200, [7] = 300 }) do
		local top, req = h(4, lv)
		check.near(top, want, 0.5, "master lv " .. lv)
		check.eq(req.anim, "a160"); check.eq(req.air, true)
	end
	for lv, want in pairs({ [3] = 145, [5] = 155, [7] = 200 }) do check.near((h(0, lv)), want, 0.5, "base lv " .. lv) end
end)

check.run("dodge_event_and_mode", function()
	local D = dodger(4, 3)
	D.to_apex()
	local seq = D.s.mseq
	D.step({ jump_pressed = true })
	check.eq(D.s.mode, "adodge"); check.eq(D.s.gfr, 0); check.eq(D.s.ev.adodge, 2, "the level"); check.eq(D.s.adodge_ok, false)
	check.eq(D.s.mseq, Loco.next_seq({ mseq = seq }), "a new motion instance")
	local last
	for _ = 1, 60 do
		if D.s.mode ~= "adodge" then break end
		last = D.s.gfr
		D.step()
	end
	check.eq(D.s.mode, "fall", "Fall 5 GFR before the apex (jump's rule)")
	check.near(last, Loco.apex_gfr(155) - Params.apexEarly.value, Pstep, "near apex - 5")
end)

check.run("dodge_no_short_hop", function()
	local a, b = dodger(4, 7), dodger(4, 7)
	a.to_apex(); b.to_apex()
	check.near((dodge_peak(a, true)), 300, 0.5); check.near((dodge_peak(b, false)), 300, 0.5, "a tap: the full height")
end)

check.run("dodge_once", function()
	local D = dodger(4, 7)
	D.to_apex()
	D.step({ jump_pressed = true })
	for _ = 1, 4 do D.step() end
	D.step({ jump_pressed = true })
	check.eq(D.s.ev.adodge, nil); check.eq(D.s.ev.adodge_refused, "used", "in A160")
	for _ = 1, 60 do if D.s.mode == "fall" then break end D.step() end
	D.step({ jump_pressed = true })
	check.eq(D.s.ev.adodge_refused, "used", "in the Fall after it"); check.eq(D.s.mode, "fall")
	for _ = 1, 200 do if D.s.mode == "idle" then break end D.step() end
	D.to_apex()
	D.step({ jump_pressed = true })
	check.eq(D.s.ev.adodge, 4, "the next airtime has its own")
end)

check.run("dodge_takeoff_gate", function()
	-- A003 range 1 from GFR 8 (DATA): no air command in GFR 0..7
	local D = dodger(4, 7)
	D.step({ jump_pressed = true, jump_down = true })
	for _ = 1, 3 do
		D.step({ jump_pressed = true, jump_down = true })
		check.eq(D.s.mode, "jump"); check.eq(D.s.ev.adodge, nil); check.eq(D.s.ev.adodge_refused, "early", "gfr " .. D.s.gfr)
	end
	D.step({ jump_pressed = true, jump_down = true })
	check.eq(D.s.ev.adodge, 4, "from GFR 8")
end)

check.run("dodge_not_after_blow", function()
	local function knocked(hit, from_air)
		local D = dodger(4, 7)
		if from_air then D.to_apex() end
		D.step({ hit = hit })
		return D
	end
	local B = knocked({ react = 7, ks1 = 5, ks2 = 45, dir = { x = 0, z = 1 } }, false)
	check.eq(B.s.mode, "blow"); check.eq(B.s.adodge_ok, false)
	local A = knocked({ react = 3, ks1 = 125, ks2 = 0, dir = { x = 0, z = 1 } }, true)
	check.eq(A.s.mode, "airflinch")
	for _ = 1, 40 do if A.s.mode == "fall" then break end A.step() end
	check.eq(A.s.mode, "fall")
	A.step({ jump_pressed = true })
	check.eq(A.s.ev.adodge_refused, "used"); check.eq(A.s.ev.adodge, nil); check.eq(A.s.mode, "fall")
	-- out of the Aerial Recovery
	local R = dodger(4, 7, world({ floorY = -4000 }), { aerialrec = true })
	R.B.y = 0
	R.s.mode, R.s.gfr, R.s.adodge_ok = "blow", 0, true
	R.s.blow = { vxz = 0, vy = 5, minxz = 0, x = 0, y = 0, frames = 0 }
	R.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	for _ = 1, 8 do R.step() end
	R.step({ jump_pressed = true })
	check.eq(R.s.mode, "airrecover"); check.eq(R.s.adodge_ok, false)
	for _ = 1, 40 do if R.s.mode == "fall" then break end R.step() end
	R.step({ jump_pressed = true })
	check.eq(R.s.ev.adodge_refused, "used")
end)

check.run("dodge_walkoff", function()
	local D = dodger(4, 7, world({ edgeX = 30 }))
	D.s.yaw = PI / 2
	for _ = 1, 10 do D.step({ stick = Stick.read(0, 1), cam_yaw = PI / 2 }) end
	check.eq(D.s.mode, "fall")
	D.step({ jump_pressed = true })
	check.eq(D.s.ev.adodge, 4)
end)

check.run("dodge_after_ground_swing", function()
	-- Attack.start_air out of a ground mode (Valor's Square here: a launch with Jump 90) = the airtime began from the ground
	local D = dodger(1, 7)
	D.step({ roll_pressed = true })
	check.eq(D.s.mode, "airattack"); check.eq(D.s.adodge_ok, true)
	-- an air swing in the air leaves the bit as it is
	Loco.Combo.set_data(MDATA, 4)
	local E = dodger(4, 7)
	E.to_apex()
	E.step({ jump_pressed = true })
	for _ = 1, 3 do E.step() end
	E.step({ attack_pressed = true, combo_ctx = { targets = {} } })
	check.eq(E.s.mode, "airattack"); check.eq(E.s.adodge_ok, false)
	Loco.Combo.set_data(nil, 4)
end)

check.run("dodge_stick", function()
	for lv, want in pairs({ [1] = 18, [3] = 24, [5] = 30, [7] = 36 }) do
		local D = dodger(4, lv)
		D.to_apex()
		D.step({ jump_pressed = true, stick = Stick.read(0, 1), cam_yaw = PI / 2 })
		check.near(D.s.hvel.x, want, 1e-6, "lv " .. lv); check.near(D.s.hvel.z, 0, 1e-6)
		check.near(D.s.vel.x, want * 0.95, 1e-6, "GFR 0: intent 0, the air brake (as the jump's launch step)")
		local x = D.B.x
		D.step({ stick = Stick.read(0, -1), cam_yaw = PI / 2 })
		check.near(D.s.vel.x, want * 0.95 * 0.95, 1e-6, "GFR 2: still no range 1")
		check.eq(D.B.x > x, true)
		D.step({ stick = Stick.read(0, -1), cam_yaw = PI / 2 })
		check.eq(D.s.vel.x < want * 0.95 * 0.95 * 0.95, true, "GFR 4: steers")
	end
	local D = dodger(4, 7)
	D.to_apex()
	D.s.vel.x = 6
	D.step({ jump_pressed = true })
	check.eq(D.s.hvel.x, 0); check.eq(D.s.vel.x, 0, "stick at rest: 0"); check.eq(D.s.vel.z, 0)
end)

check.run("dodge_free_from", function()
	Loco.Combo.set_data(MDATA, 4)
	local D = dodger(4, 7)
	D.to_apex()
	D.step({ jump_pressed = true })
	D.step({ attack_pressed = true, combo_ctx = { targets = {} } })
	check.eq(D.s.gfr, 2); check.eq(D.s.mode, "adodge", "GFR 2: refused")
	D.step({ attack_pressed = true, combo_ctx = { targets = {} } })
	check.eq(D.s.mode, "airattack", "GFR 4: accepted")
	Loco.Combo.set_data(nil, 4)
end)

check.run("dodge_level0", function()
	for _, o in ipairs({ { lv = 1, why = "level" }, { lv = 7, on = false, why = "off" }, { lv = 7, gone = true } }) do
		local D = dodger(0, o.lv)
		if o.gone then D.base.adodge_on = nil else D.base.adodge_on = o.on ~= false end
		D.to_apex()
		D.step({ jump_pressed = true })
		check.eq(D.s.mode, "fall"); check.eq(D.s.ev.adodge, nil); check.eq(D.s.ev.adodge_refused, o.why, "lv " .. o.lv)
	end
end)

check.run("dodge_revert_rearm", function()
	local D = dodger(4, 7)
	D.to_apex()
	D.step({ jump_pressed = true })
	for _ = 1, 3 do D.step() end
	check.eq(D.s.adodge_ok, false)
	D.base.drive = { seq = 1, form = 0 }
	D.step()
	check.eq(D.s.form, 0); check.eq(D.s.ev.revert, "queue"); check.eq(D.s.adodge_ok, true)
	for _ = 1, 60 do if D.s.mode == "fall" then break end D.step() end
	D.step({ jump_pressed = true })
	check.eq(D.s.ev.adodge, 3, "the base level")
end)

check.run("dodge_feature_off_mid", function()
	local D = dodger(4, 7)
	D.to_apex()
	D.step({ jump_pressed = true })
	D.base.adodge_on, D.base.drive_on = false, false
	local y0, top = D.B.y, -1e9
	for _ = 1, 120 do
		D.step()
		if D.B.y > top then top = D.B.y end
		if D.s.mode == "idle" then break end
	end
	check.eq(D.s.mode, "idle", "the arc ran on to Fall and Land"); check.eq(top - y0 > 200, true)
end)

check.run("master_no_hjump", function()
	local D = dodger(4, 7)
	D.base.form_lv[1] = 7
	D.step({ jump_pressed = true, jump_down = true })
	check.eq(D.s.ev.jump_h, 285); check.eq(D.s.jump_seq, "jump"); check.eq(D.s.hjump, false)
end)

check.run("master_run_and_recovery", function()
	local D = dodger(4, 7)
	for _ = 1, 3 do D.step({ stick = GFWD }) end
	check.near(D.s.vel.z, 10, 1e-9, "Master run (DATA prty row 3)"); check.eq(D.s.mode, "run")
	D.step({ stick = GFWD, roll_pressed = true, roll_level = 2, guard_on = true })
	check.eq(D.s.mode, "run"); check.eq(D.s.ev.roll_refused, "form")
	D.step({ roll_pressed = true, roll_level = 2, guard_on = true })
	check.eq(D.s.mode, "idle", "Square at rest: no ptya Id 11, no Guard")
end)

check.run("master_off_reverts", function()
	local D = dodger(4, 7)
	D.step()
	D.step({ drive_on = false })
	check.eq(D.s.ev.revert, "off"); check.eq(D.s.form, 0)
end)

-- master task 7: the Aerial Recovery's numbers in Master (DATA plyr [4]: after 8 GFR, 50 cm up, 30 cm/GFR out)
check.run("master_recovery_numbers", function()
	local function blown(form, at_gfr)
		local D = dodger(form, 7, world({ floorY = -4000 }), { aerialrec = true })
		D.s.mode, D.s.gfr = "blow", 0
		D.s.blow = { vxz = 0, vy = 5, minxz = 0, x = 0, y = 0, frames = 0 }
		D.w = { on_ground = false, got_dz = 0, req_dz = 0 }
		for _ = 1, at_gfr / 2 - 1 do D.step() end
		D.step({ jump_pressed = true, stick = GFWD })
		return D.s
	end
	local m = blown(4, 8)
	check.eq(m.mode, "airrecover", "Master from GFR 8"); check.eq(m.arc.h, 50)
	check.near(m.vel.z, 30, 1e-9)
	local b = blown(0, 8)
	check.eq(b.mode, "blow"); check.eq(b.ev.airrec_refused, "early", "base from 16")
	b = blown(0, 16)
	check.eq(b.mode, "airrecover"); check.eq(b.arc.h, 100); check.near(b.vel.z, 10, 1e-9)
end)

-- ---------------------------------------------------------------- master review round 2, minors
check.run("dodge_off_revert_in_air_rearms", function()
	-- the form's feature goes off in the air after the dodge: a Revert like any other, the dodge comes back
	local D = dodger(4, 7)
	D.to_apex()
	D.step({ jump_pressed = true })
	for _ = 1, 3 do D.step() end
	check.eq(D.s.adodge_ok, false)
	D.base.drive_on = false
	D.step()
	check.eq(D.s.ev.revert, "off"); check.eq(D.s.adodge_ok, true)
	-- on the ground it changes nothing
	local G = dodger(4, 7)
	G.step(); G.s.adodge_ok = false
	G.step({ drive_on = false })
	check.eq(G.s.ev.revert, "off"); check.eq(G.s.adodge_ok, false)
end)

check.run("dodge_restart_mid_dodge_from_gfr4", function()
	-- a Revert in A160 gives the dodge back while it plays: the next one waits for A160's range 1 (GFR 4), as the attack
	local D = dodger(4, 7)
	D.to_apex()
	D.step({ jump_pressed = true })
	D.base.drive = { seq = 1, form = 0 }
	D.step({ jump_pressed = true })
	check.eq(D.s.ev.revert, "queue"); check.eq(D.s.adodge_ok, true)
	check.eq(D.s.ev.adodge, nil); check.eq(D.s.ev.adodge_refused, "early", "GFR " .. D.s.gfr)
	D.step()
	D.step({ jump_pressed = true })
	check.eq(D.s.ev.adodge, 3, "from GFR 4, at the base level")
end)

check.run("dodge_no_after_reaction_walkoff", function()
	for mode, ok in pairs({ flinch = false, blowland = false, run = true, idle = true, attack = true }) do
		local D = dodger(4, 7)
		D.step()
		D.s.mode, D.s.gfr, D.s.adodge_ok = mode, 2, not ok
		if mode == "attack" then D.s.atk = "a300" end
		D.w = { on_ground = false, got_dz = 0, req_dz = 0 }
		D.step()
		check.eq(D.s.ev.walkoff, true, mode); check.eq(D.s.adodge_ok, ok, mode)
	end
end)

check.run("drive_queue_form_off", function()
	-- the form's own feature went 0 between the accepted request and this step: not taken, the server gives the points back
	local D = dodger(0, 7)
	D.step()
	D.base.drive = { seq = 1, form = 4, off = true }
	D.step()
	check.eq(D.s.mode, "idle"); check.eq(D.s.ev.drive_refused, "off"); check.eq(D.s.drive_done, 1)
	check.eq(D.s.ev.drive_start, nil)
end)

check.run("drive_state_command_gate", function()
	-- D-MF-14: KH2's Revert at an empty gauge is command 5 (EXE), allowed as Attack is (EXE: range 14
	-- ALLOW_RC, else ranges 0/1/2, 11, 50 and no command lock +0xb94)
	Loco.Combo.set_data({ ptya = {}, atkp = {}, motion = {
		idle = { frames = 96, free_from = 0 }, fall = { frames = 32, free_from = 0 }, jump = { frames = 26, free_from = 8 },
		a334 = { frames = 52, combo_from = 30 }, a332 = { frames = 132, fin = { 83, 95 } }, a160 = { frames = 12, free_from = 4 },
		a330 = { frames = 60, combo_from = 37, rc = { { 8, 59 } } }, blow_f = { frames = 28, rc = { { 8, 27 } } },
		a303 = { frames = 88, rc = { { 8, 32 }, { 64, 87 } } } } }, 4)
	local function cmd(mode, gfr, t)
		local s = Loco.new(0)
		s.form, s.mode, s.gfr = 4, mode, gfr
		for k, v in pairs(t or {}) do s[k] = v end
		return Loco.drive_state(s).cmd
	end
	check.eq(cmd("idle", 10), true); check.eq(cmd("fall", 4), true, "in the air too")
	check.eq(cmd("attack", 29, { atk = "a334" }), false, "mid-swing"); check.eq(cmd("attack", 30, { atk = "a334" }), true, "range 11")
	check.eq(cmd("airattack", 60, { atk = "a332" }), false); check.eq(cmd("airattack", 84, { atk = "a332" }), true, "range 50")
	check.eq(cmd("airattack", 100, { atk = "a332" }), false)
	check.eq(cmd("jump", 4), false); check.eq(cmd("jump", 8), true)
	check.eq(cmd("adodge", 2), false); check.eq(cmd("adodge", 4), true)
	check.eq(cmd("idle", 10, { cmd_lock = 20 }), false, "DISABLE_COMMAND_TIME")
	check.eq(cmd("drive", 60), false); check.eq(cmd("flinch", 10, { anim = "flinch_f" }), false)
	-- range 14 (DATA: GFR 8 to the end of most swings, every reaction and the Guard): Revert only, lock or not
	check.eq(cmd("airattack", 7, { atk = "a330" }), false, "the swing's first 8 GFR"); check.eq(cmd("airattack", 8, { atk = "a330" }), true)
	check.eq(cmd("airattack", 8, { atk = "a330", cmd_lock = 20 }), true)
	check.eq(cmd("attack", 31, { atk = "a303" }), true); check.eq(cmd("attack", 40, { atk = "a303" }), false, "a gap (DATA: one motion)")
	check.eq(cmd("attack", 64, { atk = "a303" }), true)
	check.eq(cmd("blow", 6, { anim = "blow_f" }), false); check.eq(cmd("blow", 60, { anim = "blow_f" }), true)
	check.eq(cmd("walk", 10), true, "a motion the data has no row for: free, so a Revert can never hang")
	Loco.Combo.set_data(nil, 4)
	check.eq(cmd("run", 10), true, "no data")
end)

check.run("revert_ends_a_swing_base_lacks", function()
	-- review F1: Master's A334 has no base row, so base data never freed it: stuck in "airattack" until the floor. For every
	-- form (later ones too) and every swing name: base has the row = the swing goes on (D-DF-17), else Fall / idle at once
	local Forms = require("kh2sora.core.forms")
	local ROW = { frames = 60, combo_from = 30 }
	local base = { a330 = ROW, a300 = ROW, fall = { frames = 32, free_from = 0 }, idle = { frames = 96, free_from = 0 } }
	local n = 0
	for form in pairs(Forms.DEFS) do
		for id = 300, 349 do
			local name = "a" .. id
			Loco.Combo.set_data({ ptya = {}, atkp = {}, motion = base })
			Loco.Combo.set_data({ ptya = {}, atkp = {}, motion = { [name] = ROW } }, form)
			local air = id >= 330
			local s = Loco.new(0)
			s.form, s.mode, s.atk, s.gfr, s.swing = form, air and "airattack" or "attack", name, 10, 1
			local w = { on_ground = not air, got_dz = 0, req_dz = 0 }
			local seq = s.mseq
			Loco.step(s, { drive_on = true, drive = { seq = 1, form = 0 } }, w)
			check.eq(s.ev.revert, "queue"); check.eq(s.form, 0)
			if base[name] and not (Forms.DEFS[form].shoots or Forms.DEFS[form].ownMotions) then -- (Wisdom and Final play their own data always: KH2 ends the swing, D-FR-11)
				check.eq(s.atk, name, "the base row goes on")
			else
				n = n + 1
				check.eq(s.mode, air and "fall" or "idle", form .. " " .. name); check.eq(s.atk, nil)
				check.eq(s.ev.swing_end, true); check.eq(s.mseq ~= seq, true, "a new motion instance")
			end
		end
	end
	check.eq(n >= 48, true)
	Loco.Combo.set_data(nil)
	for form in pairs(Forms.DEFS) do Loco.Combo.set_data(nil, form) end
end)

check.run("revert_in_a334_attack_at_once", function()
	local D = dodger(4, 7, world({ floorY = -4000 }))
	Loco.Combo.set_data(MDATA); Loco.Combo.set_data(MDATA, 4)
	local b = {} -- the base data without the form's own a334
	for k, v in pairs(MDATA.motion) do if k ~= "a334" then b[k] = v end end
	Loco.Combo.set_data({ ptya = MDATA.ptya, atkp = MDATA.atkp, motion = b })
	D.to_apex()
	D.s.mode, D.s.atk, D.s.gfr = "airattack", "a334", 20
	D.base.drive = { seq = 1, form = 0 }
	D.step()
	check.eq(D.s.mode, "fall"); check.eq(D.s.adodge_ok, true)
	D.step({ attack_pressed = true, combo_ctx = { targets = {} } })
	check.eq(D.s.mode, "airattack", "the next press swings"); check.eq(D.s.atk ~= "a334", true)
	Loco.Combo.set_data(nil); Loco.Combo.set_data(nil, 4)
end)
