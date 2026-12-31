-- Tests for core/attack.lua and Loco's attack / airattack modes (phase 3 task 4).
-- Ref = Dusklight Hearts KH2 notes 7.1 / 7.2 / 8.6 / 14 / 18.1 / 19 / 29.
-- Data: tests/fixtures/combat_ref.lua (ptya / motion ranges, Ref only) and tests/fixtures/root_ref.lua (root tracks from
-- the Ref's printed points only). One Loco.step = one KH2 physics step = 2 GFR.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Attack = require("kh2sora.core.attack")
local Combo = require("kh2sora.core.combo")
local Stick = require("kh2sora.core.stick")
local Params = require("kh2sora.core.params")

Combo.set_data(require("fixtures.combat_ref"))
Loco.set_root(require("fixtures.root_ref"))

local PI = math.pi
local function angdiff(a, b) -- a - b wrapped to (-pi, pi]
	local d = (a - b) % (2 * PI)
	if d > PI then d = d - 2 * PI end
	return d
end
local sqrt, atan2, deg = math.sqrt, math.atan2, math.deg
local G = Params.gravity.value

-- ---------------------------------------------------------------- toy world
-- Flat floor at y = 0 for backZ <= z <= edgeZ (none past it, a drop to -1000). The mover runs the request's edge probe (Ref 16.5:
-- the move lengthened by req.edge; no floor there = the move is cancelled and Loco.edge_stop called).
local function mover(s, B, req, W)
	local m = req.move
	local floor_at = function(z) -- abilities_a task 2: W.backZ = a ledge behind (none for z < backZ)
		return ((W.edgeZ and z > W.edgeZ) or (W.backZ and z < W.backZ)) and -1000 or 0
	end
	if req.edge and not req.air then
		local len = sqrt(m.x * m.x + m.z * m.z)
		local pz = B.z + m.z + (len > 0 and m.z / len * req.edge or 0)
		if floor_at(pz) < -50 then
			Loco.edge_stop(s)
			return { on_ground = true, got_dz = 0, req_dz = 0 }
		end
	end
	B.x, B.z = B.x + m.x, B.z + m.z
	local f, y0 = floor_at(B.z), B.y
	local y, gnd = y0, false
	if req.air then
		y = y0 + m.y
		if y <= f then y, gnd = f, true end
	elseif y0 - f <= 50 then
		y, gnd = f, true
	end
	B.y = y
	return { on_ground = gnd, got_dz = y - y0, req_dz = req.air and m.y or 0 }
end

local function sora(yaw)
	return Loco.new(yaw or 0), { x = 0, y = 0, z = 0, w = nil }, {}
end

-- one step: input table (or nil), world W; returns the request
local function step(s, B, W, input)
	local req = Loco.step(s, input or {}, B.w)
	B.w = mover(s, B, req, W)
	return req
end

local function press(t)
	t = t or {}
	t.attack_pressed = true
	t.combo_ctx = t.combo_ctx or { targets = {} }
	return t
end

-- ---------------------------------------------------------------- pure parts
check.run("test_attack_ids", function()
	check.eq(Attack.motion_id("a300"), 151)
	check.eq(Attack.motion_id("A304"), 155)
	check.eq(Attack.motion_id("a330"), 181)
	check.eq(Attack.motion_id(nil), 0)
	check.eq(Attack.motion_name(151), "a300")
	check.eq(Attack.motion_name(184), "a333")
	check.eq(Attack.motion_name(0), nil)
end)

-- magic task 4: the cast motions' ids in KS_atk; the swings' names as before
check.run("m_names", function()
	check.eq(Attack.motion_id("m056"), 56)
	check.eq(Attack.motion_id("m067"), 67)
	check.eq(Attack.motion_name(56), "m056")
	check.eq(Attack.motion_name(73), "m073")
	for id = 151, 200 do check.eq(Attack.motion_id(Attack.motion_name(id)), id, "swing " .. id) end
	check.eq(Attack.motion_name(150), "a299", "ids outside both: as before")
	check.eq(Attack.motion_id("m300"), 0)
	check.eq(Attack.motion_id("m74"), 0)
end)

check.run("test_turn_rule", function()
	-- range 22 / 28: deg x turnStepMul (2) x pi/180 per GFR (Step 0: EXE is called per frame
	-- by the range handler EXE), none within turnNear 50 cm (EXE)
	local s = Loco.new(0)
	local y, turned = Attack.turn(s, 15, PI / 2, 300)
	check.near(deg(y), 30, 1e-9, "30 deg in one GFR")
	check.eq(turned, true)
	y = Attack.turn(s, 15, math.rad(10), 300)
	check.near(deg(y), 10, 1e-9, "reaches the target yaw exactly")
	y, turned = Attack.turn(s, 15, PI / 2, 40)
	check.eq(y, 0, "40 cm: no turn")
	check.eq(turned, false)
end)

check.run("test_air_target_above", function()
	-- Ref 7.2 / 19 (EXE): h = clamp(dy, JumpMin, JumpMax), v = clamp((dist - radii + DistAdjust) / T(h))
	local e = { name = "a330", air = true, jump = 21, jmax = 71, jmin = 21, smin = -8, smax = 8, distadj = 85 }
	local s = Loco.new(0)
	local h, v = Attack.start_air(s, e, { dx = 0, dz = 200, dist = 200, dy = 60, radius = 30 })
	check.eq(h, 60, "h = the target height")
	check.near(s.arc.h, 60, 1e-9)
	check.near(s.arc.apex, Loco.apex_gfr(60), 1e-9, "apex as Loco's")
	check.eq(v, 8, "(200 - 85 + 85) / T(60) = 16.5 -> SpeedMax 8")
	check.near(s.vel.z, 8, 1e-9); check.near(s.vel.x, 0, 1e-9)
	check.eq(s.mode, "airattack")
	-- too close: pulled back (SpeedMin -8, Ref 19); too high: JumpMax
	s = Loco.new(0)
	h, v = Attack.start_air(s, e, { dx = 100, dz = 0, dist = 100, dy = 300, radius = 30 })
	check.eq(h, 71)
	check.near(v, (100 - 85 + 85) / Loco.apex_gfr(71), 1e-9, "in range: the formula")
	s = Loco.new(0)
	h, v = Attack.start_air(s, e, { dx = 0, dz = -10, dist = 10, dy = -50, radius = 200 })
	check.eq(h, 21, "below: JumpMin")
	check.eq(v, -8, "pulled back")
	check.near(s.vel.z, 8, 1e-9, "-8 toward a target behind = +8 along z")
	-- no target: h = Jump, v = SpeedMax along the facing
	s = Loco.new(PI / 2)
	h, v = Attack.start_air(s, e, nil)
	check.eq(h, 21); check.eq(v, 8)
	check.near(s.vel.x, 8, 1e-9); check.near(s.vel.z, 0, 1e-9)
end)

check.run("test_step_root_spin_sense_a304", function()
	-- DATA (gen/rootmotion a304; landing-visual.md result 2, probe f60_w2): the root yaw runs 0 -> -352.4 deg (-2 pi at
	-- the end) over the leap, and KH2's screen shows Sora turning to his RIGHT (clockwise from above, footage sheet0).
	-- Loco yaw + = clockwise, so the facing must run start -> start + 352.4 deg, and the translation stays along the
	-- start facing whatever the spin (the lunge end position is the DATA one)
	local yaw = { [0] = 0 }
	local z = { [0] = 0 }
	local dataDeg = { -4.4, -55.5, -111.0, -166.6, -199.7, -273.9, -352.4 }
	for i, d in ipairs(dataDeg) do
		yaw[2 * i - 1], yaw[2 * i] = math.rad(d), math.rad(d)
		z[2 * i - 1], z[2 * i] = 10 * i, 10 * i
	end
	local s = Loco.new(0)
	local px, pz = 0, 0
	for g = 0, 2 * #dataDeg - 2, 2 do
		local dx, dz = Attack.step_root(s, { z = z, yaw = yaw }, g, g + 2)
		px, pz = px + dx, pz + dz
		-- signed: a left turn of the same size would give -want, which this rejects (review-spin M3)
		check.near(angdiff(s.yaw, -yaw[g + 2]), 0, 1e-9, "facing turns clockwise (right) like KH2 at GFR " .. (g + 2))
		check.eq(angdiff(s.yaw, yaw[g + 2]) ~= 0 or yaw[g + 2] == 0 or math.abs(yaw[g + 2]) == PI, true)
	end
	check.near(math.deg(-yaw[2 * #dataDeg]), 352.4, 1e-9)
	check.near(px, 0, 1e-9, "the move stays along the start facing (no sideways drift from the spin)")
	check.near(pz, z[2 * #dataDeg], 1e-9, "the full root z, as DATA")
	-- backwards (the rewind in Loco: step_root from a later GFR to an earlier one) undoes the turn exactly
	Attack.step_root(s, { z = z, yaw = yaw }, 2 * #dataDeg, 2)
	check.near(angdiff(s.yaw, -yaw[2]), 0, 1e-9, "rewind undoes the spin back to GFR 2's facing")
	check.near(angdiff(s.yaw, math.rad(4.4)), 0, 1e-9, "= 4.4 deg clockwise of the start")
end)

check.run("test_step_root_a303_tail", function()
	-- A303's root yaw is not monotonic (gen/rootmotion: 0 -> -6.71 rad, then back to -6.28 = -2 pi at its end, per the
	-- spin review). The facing follows it both ways: past the full right turn by 0.43 rad, then back left onto it
	local yaw = { [0] = 0, -3.0, -6.0, -6.71, -6.5, -2 * PI }
	local s = Loco.new(0.3)
	Attack.step_root(s, { yaw = yaw }, 0, 3)
	check.near(angdiff(s.yaw, 0.3 + 6.71), 0, 1e-9, "turned right past 360 deg")
	Attack.step_root(s, { yaw = yaw }, 3, 5)
	check.near(angdiff(s.yaw, 0.3 + 2 * PI), 0, 1e-9, "back left onto start + 2 pi")
	check.near(angdiff(s.yaw, 0.3), 0, 1e-9, "= the start facing")
end)

check.run("test_step_root_x_side", function()
	-- review-spin M1: the root x is in the model frame too (+x = Sora's LEFT); Loco +x = yaw + pi/2 = his RIGHT. Every
	-- x track is 0 today, so this pins the latent path: +10 model x at yaw 0 moves him 10 to his left (Loco -x)
	local s = Loco.new(0)
	local dx, dz = Attack.step_root(s, { x = { [0] = 0, 5, 10 } }, 0, 2)
	check.near(dx, -10, 1e-9, "model +x = his left = Loco -x at yaw 0")
	check.near(dz, 0, 1e-9)
	-- facing +x (yaw pi/2): his left is Loco +z
	local s2 = Loco.new(PI / 2)
	dx, dz = Attack.step_root(s2, { x = { [0] = 0, 5, 10 } }, 0, 2)
	check.near(dx, 0, 1e-9)
	check.near(dz, 10, 1e-9, "facing +x, his left is +z")
end)

check.run("test_step_root", function()
	-- Ref 18.1 (EXE: body yaw + pi - the motion's root yaw): the root delta is applied in the body's start yaw;
	-- the root yaw is in KH2's model frame (+ = toward model +x = Sora's left), so it is SUBTRACTED from the facing
	-- (Loco yaw, + = clockwise seen from above = his right). landing-visual.md result 2: a sign bug had it added
	local s = Loco.new(PI / 2)
	s.gfr = 0
	local root = { z = { [0] = 0, 10, 20, 30 }, yaw = { [0] = 0, 0.1, 0.2, 0.3 } }
	local dx, dz = Attack.step_root(s, root)
	check.near(dx, 20 * math.sin(PI / 2), 1e-9, "z delta 20 along the start facing")
	check.near(dz, 0, 1e-9)
	check.near(s.yaw, PI / 2 - 0.2, 1e-9, "root yaw subtracted (model frame -> Loco yaw)")
	check.near(s.want_yaw, PI / 2 - 0.2, 1e-9, "and from the wanted yaw")
	s.gfr = 2
	dx = Attack.step_root(s, root) -- clamped at the table end: z[3] - z[2]
	check.near(dx, 10, 1e-9)
	check.eq(select(1, Attack.step_root(s, nil)), 0, "no track = no move")
end)

-- ---------------------------------------------------------------- Loco: ground swings
check.run("test_a300_root", function()
	local s, B, W = sora(0)
	step(s, B, W, press())
	check.eq(s.mode, "attack"); check.eq(s.atk, "a300"); check.eq(s.ev.swing_start, true); check.eq(s.swing, 1)
	check.eq(s.mseq, 1, "a swing start moves the mode start counter (sound fix wave M5)")
	check.eq(s.d74, 1); check.eq(s.d75, 1)
	for _ = 2, 14 do step(s, B, W) end
	check.near(B.z, 94.3, 0.1, "Ref 7.1: 94.3 cm at GFR 28")
	check.near(B.x, 0, 1e-9)
	for _ = 15, 24 do step(s, B, W) end
	check.eq(s.mode, "attack")
	check.near(B.z, 150.0, 0.1, "150.0 at 48")
	local req = step(s, B, W)
	check.eq(s.mode, "idle", "the motion ended at GFR 48")
	check.eq(s.ev.swing_end, true)
	check.eq(s.atk, nil)
	check.near(B.z, 150.0, 1e-9, "no move after the end")
	check.eq(req.anim, "idle")
end)

check.run("test_swing_curves", function()
	-- Ref 7.1: no snap; the intent is zeroed, the body keeps turning to the last stick yaw at 15 deg/GFR and the root
	-- (applied in the body yaw) curves toward it
	local s, B, W = sora(0)
	step(s, B, W, { stick = Stick.read(0, 0) })
	step(s, B, W, press({ stick = Stick.read(1, 0) })) -- stick 90 deg right + the press on the same step
	check.eq(s.mode, "attack")
	check.near(deg(s.want_yaw), 90, 1e-3, "wanted yaw = the stick")
	-- the press step: the stick is read before the dispatch zeroes the intent, so the body turned 30 there (turnSpeed
	-- 0.261799 rad = 15 deg to 1e-5: the tolerance)
	check.near(deg(s.yaw), 30, 1e-3, "15 deg/GFR")
	step(s, B, W)
	check.near(deg(s.yaw), 60, 1e-3)
	step(s, B, W)
	check.near(deg(s.yaw), 90, 1e-3)
	step(s, B, W, { stick = Stick.read(-1, 0) }) -- the stick is ignored in the swing
	check.near(deg(s.yaw), 90, 1e-3)
	check.eq(B.x > 0 and B.z > 0, true, "the root bent")
	local straight = sqrt(B.x * B.x + B.z * B.z)
	check.eq(B.x < straight, true)
end)

check.run("test_turn_window", function()
	local aim45 = { dx = 300 * math.sin(PI / 4), dz = 300 * math.cos(PI / 4), dist = 300, dy = 0, radius = 30 }
	local s, B, W = sora(0)
	step(s, B, W, press({ combo_ctx = { targets = {}, aim = aim45 } }))
	check.near(deg(s.yaw), 45, 1e-6, "range 28 with a target: 30 deg/GFR, there in 2 GFR")
	check.near(deg(s.want_yaw), 45, 1e-6, "the window writes wanted = body")
	-- the target moves to 90 deg: still in the window (GFR 2..12) -> follows
	local aim90 = { dx = 300, dz = 0, dist = 300, dy = 0, radius = 30 }
	local yaws = {}
	for i = 1, 10 do
		step(s, B, W, { combo_ctx = { targets = {}, aim = aim90 } })
		yaws[i] = { gfr = s.gfr, yaw = deg(s.yaw) }
	end
	check.near(yaws[1].yaw, 90, 1e-6, "GFR 2: turned on")
	-- now move the target to 180 deg at GFR 14+: outside the window, no turn
	local aim180 = { dx = 0, dz = -300, dist = 300, dy = 0, radius = 30 }
	local s2, B2 = sora(0)
	step(s2, B2, W, press())
	for _ = 1, 6 do step(s2, B2, W) end -- gfr 12
	check.eq(s2.gfr, 12)
	step(s2, B2, W, { combo_ctx = { targets = {}, aim = aim180 } })
	check.eq(s2.gfr, 14)
	check.near(deg(s2.yaw), 0, 1e-6, "GFR 14..15: outside the window, no turn")
	local s3, B3 = sora(0)
	step(s3, B3, W, press())
	for _ = 1, 4 do step(s3, B3, W) end -- gfr 8
	step(s3, B3, W, { combo_ctx = { targets = {}, aim = aim180 } })
	check.eq(s3.gfr, 10)
	-- raw window 0..12 runs for GFR 0..11 (EXE: start <= f < end): GFR 10 and 11 both turn
	check.near(math.abs(deg(s3.yaw)), 60, 1e-6, "GFR 10 + 11: two 30 deg turns")
	local s5, B5 = sora(0)
	step(s5, B5, W, press())
	for _ = 1, 5 do step(s5, B5, W) end -- gfr 10
	step(s5, B5, W, { combo_ctx = { targets = {}, aim = aim180 } })
	check.eq(s5.gfr, 12)
	check.near(deg(s5.yaw), 0, 1e-6, "GFR 12 = the raw end: out of the window (EXE)")
	-- a target 40 cm away: no turn (turnNear 50)
	local s4, B4 = sora(0)
	step(s4, B4, W, press({ combo_ctx = { targets = {}, aim = { dx = 40, dz = 0, dist = 40, dy = 0, radius = 30 } } }))
	step(s4, B4, W, { combo_ctx = { targets = {}, aim = { dx = 40, dz = 0, dist = 40, dy = 0, radius = 30 } } })
	check.near(deg(s4.yaw), 0, 1e-9, "40 cm: no turn")
end)

local function a304(s, B, W)
	step(s, B, W, press({ connected = true }))
	check.eq(s.atk, "a300")
	for _ = 1, 11 do step(s, B, W, { connected = true }) end -- gfr 22: not yet
	check.eq(s.atk, "a300")
	step(s, B, W, press({ connected = true })) -- gfr 24 >= 23, connected -> d74 2: A300 repeats -> Sub = A302
	check.eq(s.atk, "a302"); check.eq(s.d74, 2)
	for _ = 1, 21 do step(s, B, W, { connected = true }) end -- gfr 42
	step(s, B, W, press({ connected = true })) -- gfr 44: d74 3 -> the finisher
	check.eq(s.atk, "a304"); check.eq(s.d74, 3)
	check.eq(s.connected, false, "a new swing has not connected")
end

check.run("test_loco_a304_spins_right", function()
	-- review-spin M3: A304 through Loco.step (the move glue's path), with a root yaw like DATA's (0 -> -2 pi over GFR
	-- 9..38, synthetic here: gen/ is never read by tests). No target: no turn window. The facing must go clockwise
	-- (right) and the lunge stay on the start facing's line
	local ref = require("fixtures.root_ref")
	local yaw = {}
	for g = 0, 80 do yaw[g] = g <= 9 and 0 or (g >= 38 and -2 * PI or -2 * PI * (g - 9) / 29) end
	Loco.set_root({ a300 = ref.a300, a302 = ref.a302, a304 = { z = ref.a304.z, yaw = yaw } })
	local ok, err = pcall(function()
		local s, B, W = sora(0)
		a304(s, B, {})
		local x0, z0 = B.x, B.z
		local quarter = false
		while s.mode == "attack" and s.gfr < 30 do
			step(s, B, W)
			local want = -yaw[math.min(s.gfr, 80)]
			if s.gfr >= 16 and s.gfr <= 18 then
				-- about a quarter turn in: the right turn has him facing Loco +x (sin > 0); a left turn would give < 0
				check.eq(math.sin(s.yaw) > 0.5, true, "facing his right (Loco +x) at GFR " .. s.gfr)
				quarter = true
			end
			-- the step's root runs to its span end (up to 2 GFR ahead of s.gfr): clockwise of -root(gfr) by 0..one step
			local d = angdiff(s.yaw, want)
			check.eq(d > -1e-6 and d < 0.45, true, "at or just clockwise of -root yaw at GFR " .. s.gfr .. " (" .. d .. ")")
		end
		check.eq(quarter, true)
		check.near(B.x, x0, 1e-6, "the lunge stays on the start facing's line (no drift from the spin)")
		check.eq(B.z > z0 + 50, true, "and moves forward")
	end)
	Loco.set_root(ref)
	if not ok then error(err, 0) end
end)

check.run("test_finisher_no_fall_off", function()
	-- Ref 7.1 / 16.5: A304 range 29 GFR 0..39: the edge probe (EXE in range 29) stops him at the ledge
	local s, B, W = sora(0)
	a304(s, B, { })
	local z0 = B.z
	W.edgeZ = z0 + 30 -- the ledge: about GFR 10 of A304's root (127 cm by GFR 36)
	local reached = false
	while s.mode == "attack" and s.gfr < 38 do -- raw range 29 0..39 = GFR 0..38 (EXE)
		local req = step(s, B, W)
		check.eq(req.edge, Params.edgeProbe.value, "range 29: the ledge probe")
		check.eq(s.mode, "attack", "no walk-off at gfr " .. s.gfr)
		check.eq(B.y, 0, "still on the floor")
		check.eq(B.z <= W.edgeZ, true, "not past the ledge")
		if s.ev.edge_stop then reached = true end
	end
	check.eq(reached, true, "the probe stopped a move")
	check.eq(B.z > z0, true, "it moved up to the edge")
	-- even a world that says "no floor" does not start a fall in range 29
	local s2 = Loco.new(0)
	local B2 = { x = 0, y = 0, z = 0 }
	a304(s2, B2, {})
	Loco.step(s2, {}, { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(s2.mode, "attack")
	check.eq(s2.ev.walkoff, nil)
end)

check.run("test_a300_walks_off_without_range_29", function()
	local s, B, W = sora(0)
	W.edgeZ = 40
	step(s, B, W, press())
	local fell = false
	for _ = 1, 20 do
		local req = step(s, B, W)
		check.eq(req.edge, nil)
		if s.mode == "fall" then fell = true; break end
	end
	check.eq(fell, true)
	check.eq(s.atk, nil)
end)

check.run("test_no_cancel", function()
	-- Ref 7.1 / 15.7: no free range in a swing: jump / roll are ignored
	local s, B, W = sora(0)
	step(s, B, W, press())
	for _ = 1, 5 do step(s, B, W) end
	check.eq(s.gfr, 10)
	step(s, B, W, { jump_pressed = true, jump_down = true, roll_pressed = true, roll_level = 1, stick = Stick.read(0, 1) })
	check.eq(s.mode, "attack"); check.eq(s.ev.jump_start, nil); check.eq(s.ev.roll_start, nil)
	check.eq(s.gfr, 12)
	-- a second attack press without a hit, before the end: refused, the press is lost
	step(s, B, W, press())
	check.eq(s.atk, "a300"); check.eq(s.gfr, 14); check.eq(s.swing, 1)
end)

check.run("test_cmd_lock", function()
	-- A300 unchained: frame trigger 16 @48 = 8 (DATA) -> +0xb94: attack refused 8 GFR, jump / roll not (Ref 14 #3, 15.7)
	local s, B, W = sora(0)
	step(s, B, W, press())
	for _ = 1, 23 do step(s, B, W) end
	check.eq(s.gfr, 46)
	local refused = 0
	for _ = 1, 10 do
		step(s, B, W, press())
		if s.mode == "attack" then break end
		refused = refused + 1
	end
	check.eq(refused, 4, "4 steps = 8 GFR refused")
	check.eq(s.atk, "a300"); check.eq(s.d74, 1)
	-- jump accepted under the lock
	local s2, B2 = sora(0)
	step(s2, B2, W, press())
	for _ = 1, 24 do step(s2, B2, W) end
	check.eq(s2.mode, "idle")
	check.eq(s2.cmd_lock > 0, true)
	step(s2, B2, W, { jump_pressed = true, jump_down = true })
	check.eq(s2.mode, "jump")
	-- a chained swing sets no lock
	local s3, B3 = sora(0)
	a304(s3, B3, W)
	for _ = 1, 40 do step(s3, B3, W) end
	check.eq(s3.mode, "idle")
	check.eq(s3.cmd_lock, 0, "the finisher has no trigger 16")
end)

check.run("test_hit_cancels_swing", function()
	-- Ref 8.6: attacking = interrupted, the reaction replaces the swing
	local s, B, W = sora(0)
	step(s, B, W, press())
	step(s, B, W)
	step(s, B, W, { hit = { react = 3, ks1 = 125, ks2 = 0, dir = { x = 0, z = -1 } } })
	check.eq(s.hit_result, "flinch")
	check.eq(s.mode, "flinch")
	check.eq(s.atk, nil)
	check.eq(s.ev.swing_end, true)
end)

check.run("test_no_swing_during_blow_past_its_motion_length", function()
	-- Ref 8.4: the blow has no free range before its Land; Loco holds it until landing (~31 steps for a far blow), past
	-- the blow motion's 28 frames. An attack press there must not start a swing (final review Important 1).
	local s, B, W = sora(0)
	Loco.hit(s, { react = 4, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = -1 }, low = false })
	check.eq(s.mode, "blow"); check.eq(s.anim, "blow_f")
	while s.mode == "blow" and s.gfr < 30 do step(s, B, W) end
	check.eq(s.mode, "blow", "still in the air past GFR 28")
	step(s, B, W, press({ connected = true }))
	check.eq(s.mode, "blow", "no swing during the blow")
	check.eq(s.atk, nil)
	-- the flinch keeps its free range: GFR 50 (flinch_f free_from 50)
	local f, FB = sora(0)
	Loco.hit(f, { react = 3, ks1 = 125, ks2 = 0, dir = { x = 0, z = -1 }, low = false })
	check.eq(f.mode, "flinch")
	step(f, FB, W, press())
	check.eq(f.mode, "flinch", "no swing at the flinch start")
	while f.mode == "flinch" and f.gfr < 48 do step(f, FB, W) end
	step(f, FB, W, press())
	check.eq(f.mode, "attack", "a swing once the flinch is free")
end)

-- ---------------------------------------------------------------- Loco: air swings
local function jump_to_air(s, B, W)
	step(s, B, W, { jump_pressed = true, jump_down = true })
	for _ = 1, 4 do step(s, B, W, { jump_down = true }) end -- gfr 8: A003 free from 8
	check.eq(s.mode, "jump"); check.eq(s.gfr, 8)
end

check.run("test_air_untargeted", function()
	-- Ref 19: v = SpeedMax 8 along the facing, x 0.95 per step: 8 x 2 x (1 - 0.95^11) / 0.05 = 138.0 over 11 steps
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	local z0 = B.z
	step(s, B, W, press({ connected = true }))
	check.eq(s.mode, "airattack"); check.eq(s.atk, "a330")
	check.eq(s.ev.swing_start, true)
	for _ = 1, 10 do step(s, B, W, { connected = true }) end
	check.eq(s.gfr, 20)
	check.near(B.z - z0, 8 * 2 * (1 - 0.95 ^ 11) / 0.05, 1e-6, "the formula")
	check.near(B.z - z0, 138.0, 0.5, "Ref 19: 138 cm")
	step(s, B, W, press({ connected = true })) -- A330 GFR 22: range 11 from 22 -> A331
	check.eq(s.atk, "a331")
	check.eq(s.d74, 2)
end)

check.run("test_air_hover", function()
	-- Ref 19: chained at the earliest, each swing nets about +21 - 0.5 G 12^2 = -8 cm
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	step(s, B, W, press({ connected = true }))
	local y0 = B.y - (B.w.got_dz) -- the height the arc started from
	check.near(s.arc.base, y0, 1e-9)
	for _ = 1, 10 do step(s, B, W, { connected = true }) end
	local y1 = B.y
	check.near(y1 - y0, Loco.arc_at({ h = 21, apex = Loco.apex_gfr(21), base = 0 }, 22), 1e-6)
	check.near(y1 - y0, -8, 2, "net -8 per swing")
	step(s, B, W, press({ connected = true }))
	check.eq(s.atk, "a331")
	check.near(s.arc.h, 17, 1e-9, "A331 Jump 17 (ptya)")
	check.near(s.arc.base, y1, 1e-9, "the arc restarts at the current height")
end)

check.run("test_air_swing_land_cut", function()
	-- Ref 7.2: none of A330-A333 has range 49: Land cuts the swing
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	step(s, B, W, press({ connected = true }))
	for _ = 1, 10 do step(s, B, W, { connected = true }) end
	step(s, B, W, press({ connected = true }))
	check.eq(s.atk, "a331")
	local landed = false
	for _ = 1, 60 do
		step(s, B, W)
		if s.mode == "land" then landed = true; break end
		check.eq(s.mode == "airattack" or s.mode == "fall", true, s.mode)
	end
	check.eq(landed, true)
	check.eq(s.atk, nil)
	check.eq(s.ev.swing_end, true)
end)

check.run("test_air_finisher_ends_in_fall", function()
	-- A330 -> A331 -> A332 (Ref 7.2), then NextMotion Fall at 66; a new air combo is free in Fall (Ref 7.2)
	local s, B, W = sora(0)
	B.y, B.w = 2000, { on_ground = false, got_dz = 0, req_dz = 0 } -- high up: no landing
	s.y = 2000
	s.mode = "fall"
	for _ = 1, 2 do step(s, B, W) end
	step(s, B, W, press({ connected = true }))
	for _ = 1, 10 do step(s, B, W, { connected = true }) end
	step(s, B, W, press({ connected = true }))
	for _ = 1, 9 do step(s, B, W, { connected = true }) end
	step(s, B, W, press({ connected = true }))
	check.eq(s.atk, "a332"); check.eq(s.d74, 3)
	for _ = 1, 32 do step(s, B, W) end
	check.eq(s.mode, "airattack")
	step(s, B, W)
	check.eq(s.mode, "fall"); check.eq(s.ev.swing_end, true)
	step(s, B, W, press())
	check.eq(s.atk, "a330"); check.eq(s.d74, 1)
end)

check.run("D-BOSS-548: ptya flag bit 1: at one of the four new bosses (aim.leap) the highest launch is JumpMax + his jump height (EXE); at everybody else JumpMax, as before", function()
	local function go(aim, more) -- Attack on the floor at one high above (the rows of flag 10 are the ground's own: A331, straight into the air)
		local s, B, W = sora(0)
		local inp = { combo_ctx = { targets = { { dist = 100, dy = -aim.dy, cos = 1, h = 100, locked = true } }, lock = 1, aim = aim } } -- (dy of a pick row counts downward)
		for k, v in pairs(more or {}) do inp[k] = v end
		step(s, B, W, press(inp))
		return s.arc.h, s.atk
	end
	local function aim(dy, leap) return { dx = 0, dz = 150, dist = 150, dy = dy, radius = 40, leap = leap } end
	for _, c in ipairs({ { 211, 211 }, { 252, 252 }, { 253, 252 }, { 534, 252 } }) do -- (its box: 110 + h to 250 + 185 + h over his middle)
		local h, atk = go(aim(c[1])); check.eq(atk, "a331"); check.near(h, 67, 1e-6, "as before, dy " .. c[1])
		h, atk = go(aim(c[1], true)); check.eq(atk, "a331"); check.near(h, c[2], 1e-6, "a new boss, dy " .. c[1])
	end
	for _, dy in ipairs({ 0, 209, 536 }) do local _, atk = go(aim(dy, true)); check.eq(atk ~= "a331", true, "outside the box, dy " .. dy) end
	-- in the air his swings come from rows without the bit (Id 10, flag 9): JumpMax, KH2 too
	local s, B, W = sora(0)
	jump_to_air(s, B, W); B.y, s.y = 2000, 2000; B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	step(s, B, W, press({ combo_ctx = { targets = { { dist = 100, dy = -300, cos = 1, h = 100, locked = true } }, lock = 1, aim = aim(300, true) } }))
	check.eq(s.arc.h <= 71, true, "in the air: " .. s.arc.h)
	-- a row without the bit keeps its JumpMax; without a target: Jump
	s = Loco.new(0)
	check.eq((Attack.start_air(s, { name = "a330", air = true, jump = 21, jmax = 71, jmin = 21, smin = -8, smax = 8, distadj = 85 }, aim(300, true), 185)), 71)
	check.eq((Attack.start_air(s, { name = "a331", air = true, jump = 17, jmax = 67, jmin = 17, smin = -8, smax = 8, distadj = 85, leap = true }, nil, 185)), 17)
	-- High Jump raises it with his jump
	check.eq((Attack.start_air(s, { name = "a331", air = true, jump = 17, jmax = 67, jmin = 17, smin = -8, smax = 8, distadj = 85, leap = true }, aim(900, true), 535)), 602)
	local h = go(aim(500, true), { drive_on = true, form_lv = { [5] = 7 } }) -- (High Jump grown with Final Form; whatever it is, his own jump of now)
	check.eq(h >= 252 and h <= 500, true, "grown: " .. h)
end)

check.run("test_ground_to_air_entry", function()
	-- the edge entry (Id 1 -> A330, Jump 21) from the ground: the arc starts there, mode airattack (Ref 7.2)
	local s, B, W = sora(0)
	step(s, B, W, press({ combo_ctx = { targets = {}, edge_ahead = true } }))
	check.eq(s.mode, "airattack"); check.eq(s.atk, "a330")
	check.eq(B.y > 0, true, "rises at once")
	check.eq(s.d74, 1)
end)

check.run("test_air_press_stick_no_leak", function()
	-- review fix 1: a stick held on the air press step (backward / sideways) writes the wanted yaw only; the launch v
	-- (Attack.start_air) is not blended toward it by the air control, and the Ref 19 travel stays 138 cm
	for _, st in ipairs({ { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
		local s, B, W = sora(0)
		jump_to_air(s, B, W)
		local x0, z0 = B.x, B.z
		step(s, B, W, press({ connected = true, stick = Stick.read(st[1], st[2]) }))
		check.eq(s.mode, "airattack")
		check.near(B.z - z0, 16, 1e-9, "the start step moves the full launch v x 2 along the facing")
		check.near(B.x - x0, 0, 1e-9, "no sideways leak")
		for _ = 1, 10 do step(s, B, W, { connected = true, stick = Stick.read(st[1], st[2]) }) end
		check.near(B.z - z0, 8 * 2 * (1 - 0.95 ^ 11) / 0.05, 1e-6, "Ref 19: 138 cm")
		check.near(B.x - x0, 0, 1e-9)
	end
end)

-- ---------------------------------------------------------------- aircombo1 task 2: Loco passes the ability limits
local Abil = require("kh2sora.core.abil")
local function L(t) return Abil.limits(t) end

-- jump, then high up (no landing in the chain); presses at each air combo window (A330 GFR 22, A331 GFR 20)
local function air_chain(on, lim, presses)
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	B.y, s.y = 2000, 2000
	B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local function inp(t)
		t = t or {}
		t.connected, t.aircombo, t.limits = true, on, lim
		return t
	end
	local seq = {}
	step(s, B, W, press(inp()))
	seq[#seq + 1] = s.atk
	for k = 2, presses do
		local from = (s.atk == "a331") and 20 or 22
		while s.gfr + 2 < from do step(s, B, W, inp()) end
		step(s, B, W, press(inp()))
		if seq[#seq] ~= s.atk or s.ev.swing_start then seq[#seq + 1] = s.atk end
	end
	return s, B, W, seq, inp
end

check.run("loco_limits_air_acp1", function()
	local _, _, _, seq = air_chain(true, L{ aircomboplus = 1 }, 4)
	check.eq(table.concat(seq, " "), "a330 a331 a330 a332")
end)

check.run("loco_feature_off_ignores_limits", function()
	local s, B, W, seq, inp = air_chain(false, L{ aircomboplus = 1 }, 4)
	check.eq(table.concat(seq, " "), "a330 a331 a332", "the 4th press is refused in A332 (finisherCount 1)")
	for _ = 1, 40 do
		step(s, B, W, inp())
		if s.mode ~= "airattack" then break end
	end
	check.eq(s.mode, "fall")
end)

check.run("loco_neg_ground", function()
	local s, B, W = sora(0)
	local lim = L{ negativecombo = 1 }
	local function inp(t)
		t = t or {}
		t.connected, t.aircombo, t.limits = true, true, lim
		return t
	end
	step(s, B, W, press(inp()))
	check.eq(s.atk, "a300")
	for _ = 1, 11 do step(s, B, W, inp()) end
	step(s, B, W, press(inp())) -- gfr 24: d74 2 >= max 2 -> the finisher
	check.eq(s.atk, "a304"); check.eq(s.d74, 2)
end)

-- ---------------------------------------------------------------- aircombo1 task 3: A332 snaps to the lock (trigger 21 @ 0)
-- chain A330 -> A331 (no aim: yaw stays 0), then the third press with ctx3 at the A331 window
local function snap_chain(on, ctx3, atk3)
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	B.y, s.y = 2000, 2000
	B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local function inp(t)
		t = t or {}
		t.connected, t.aircombo, t.limits = true, on, L{}
		return t
	end
	step(s, B, W, press(inp()))
	while s.gfr + 2 < 22 do step(s, B, W, inp()) end
	step(s, B, W, press(inp()))
	check.eq(s.atk, "a331")
	while s.gfr + 2 < 20 do step(s, B, W, inp()) end
	step(s, B, W, press(inp({ combo_ctx = ctx3 })))
	check.eq(s.atk, atk3 or "a332")
	return s
end
local LOCKCTX = function() return { lock = 1, targets = {}, aim = { dx = 100, dz = 0, dist = 100, dy = 0, radius = 30 } } end

check.run("snap_to_lock_90", function()
	local s = snap_chain(true, LOCKCTX())
	check.near(s.yaw, PI / 2, 1e-6)
	check.near(s.want_yaw, PI / 2, 1e-6)
	check.eq(s.ev.snap ~= nil, true)
	check.near(s.ev.snap.from, 0, 1e-6)
	check.near(s.ev.snap.to, PI / 2, 1e-6)
end)

check.run("snap_no_lock", function()
	local c = LOCKCTX(); c.lock = nil
	local s = snap_chain(true, c)
	check.eq(s.ev.snap, nil)
	check.near(s.yaw, 0, 1e-6)
end)

check.run("snap_lock_no_aim", function()
	local s = snap_chain(true, { lock = 1, targets = {} })
	check.eq(s.ev.snap, nil)
	check.near(s.yaw, 0, 1e-6)
end)

check.run("snap_feature_off", function()
	local s = snap_chain(false, LOCKCTX())
	check.eq(s.ev.snap, nil)
	check.near(s.yaw, 0, 1e-6)
end)

check.run("snap_a330_none", function()
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	step(s, B, W, press({ connected = true, aircombo = true, limits = L{}, combo_ctx = LOCKCTX() }))
	check.eq(s.atk, "a330")
	check.eq(s.ev.snap, nil)
end)

check.run("test_attack_snap_pure", function()
	local s = { yaw = 0 }
	check.near(Attack.snap(s, 360, PI / 2), PI / 2, 1e-9)
	check.near(Attack.snap(s, 30, PI / 2), 30 * PI / 180, 1e-9)
	check.near(Attack.snap(s, 360, -3 * PI / 2), PI / 2, 1e-9)
	check.near(Attack.snap(s, 360, nil), 0, 1e-9)
end)

-- ---------------------------------------------------------------- aircombo1 task 4: A332 / A333 / Guard root yaw (SPIN)
-- toy numbers, not KH2: a332 turns -2 pi over its 66 GFR (yaw[g] = -2 pi g / 66), guard a small -pi/6 over 60 GFR.
-- The real rows come from the bake (gen/rootmotion.lua, yaw-only); Loco reads a332 / a333 only with input.aircombo and
-- never the guard row (fix round 1, project decision: vanilla's Guard does not spin).
local function toy_row(n, total)
	local z, yaw = { [0] = 0 }, { [0] = 0 }
	for g = 1, n do z[g] = 0; yaw[g] = total * g / n end
	return { z = z, x = z, y = z, yaw = yaw }
end
local TOY332, TOYG = toy_row(66, -2 * PI), toy_row(60, -PI / 6)
local function spin_root()
	local t = {}
	for k, v in pairs(require("fixtures.root_ref")) do t[k] = v end
	t.a332, t.guard = TOY332, TOYG
	Loco.set_root(t)
end

-- A330 -> A331 -> A332 high in the air, no stick / aim; on(gfr, atk) = input.aircombo of each step.
-- -> s, B, W, inp, yaw0 (the yaw on A332's start), moves (per A332 step {x, z} of the body)
local function spin_chain(on)
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	B.y, s.y = 2000, 2000
	B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local function inp(t)
		t = t or {}
		t.connected, t.aircombo, t.limits = true, on(s.gfr, s.atk), L{}
		return t
	end
	step(s, B, W, press(inp()))
	while s.gfr + 2 < 22 do step(s, B, W, inp()) end
	step(s, B, W, press(inp()))
	while s.gfr + 2 < 20 do step(s, B, W, inp()) end
	local yaw0 = s.yaw
	local x0, z0 = B.x, B.z
	step(s, B, W, press(inp()))
	check.eq(s.atk, "a332")
	local log = { { gfr = s.gfr, yaw = s.yaw, dx = B.x - x0, dz = B.z - z0 } }
	for _ = 1, 40 do
		if s.mode ~= "airattack" then break end
		x0, z0 = B.x, B.z
		step(s, B, W, inp())
		log[#log + 1] = { gfr = s.gfr, yaw = s.yaw, dx = B.x - x0, dz = B.z - z0, mode = s.mode }
	end
	return s, yaw0, log
end

check.run("spin_a332_on", function()
	spin_root()
	local s, yaw0, on = spin_chain(function() return true end)
	local _, _, off = spin_chain(function() return false end)
	Loco.set_root(require("fixtures.root_ref"))
	check.eq(s.mode, "fall")
	local turned = 0
	for i, e in ipairs(on) do
		if e.mode == "fall" then break end
		-- the s8 sign: the yaw minus the root yaw, cumulative from A332's GFR 0. The step's root runs over
		-- [s.gfr, Loco.span_end] (= gfr + 2 here, no kh2clock), so after a step the yaw is at the track's gfr + 2
		check.near(angdiff(e.yaw, yaw0 - TOY332.yaw[math.min(e.gfr + 2, 66)]), 0, 1e-6, "gfr " .. e.gfr)
		check.near(e.dx, off[i].dx, 1e-9, "x move = launch / brake alone, gfr " .. e.gfr)
		check.near(e.dz, off[i].dz, 1e-9, "z move = launch / brake alone, gfr " .. e.gfr)
		turned = math.max(turned, math.abs(angdiff(e.yaw, yaw0)))
	end
	check.eq(turned > 1, true, "it spins")
end)

check.run("spin_a332_off", function()
	spin_root()
	local _, yaw0, off = spin_chain(function() return false end)
	Loco.set_root(require("fixtures.root_ref"))
	for _, e in ipairs(off) do
		check.near(angdiff(e.yaw, yaw0), 0, 1e-9, "no root yaw, gfr " .. e.gfr)
	end
end)

check.run("spin_toggle_mid", function()
	-- Review Focus 3: the feature turned off mid-swing (A332 GFR 20): the yaw holds from that step, the swing ends in fall.
	-- Final review fix 4: the flip is a cut of the spin term (EXE): the yaw goes back to the body yaw, not frozen
	-- at the partial turn
	spin_root()
	local s, yaw0, log = spin_chain(function(g, atk) return atk ~= "a332" or g < 20 end)
	Loco.set_root(require("fixtures.root_ref"))
	check.eq(s.mode, "fall")
	local frozen
	for _, e in ipairs(log) do
		if e.gfr > 20 and e.mode ~= "fall" then
			frozen = frozen or e.yaw
			check.near(angdiff(e.yaw, frozen), 0, 1e-9, "frozen, gfr " .. e.gfr)
		end
	end
	check.eq(frozen ~= nil, true)
	check.near(angdiff(frozen, yaw0), 0, 1e-9, "back on the body yaw (the applied root yaw given back)")
	check.eq(s.spin_yaw, 0)
end)

check.run("guard_no_spin", function()
	local N = Stick.read(0, 0)
	local function guard_run(on, block_at)
		spin_root()
		local s, B, W = sora(0)
		step(s, B, W, { stick = N })
		step(s, B, W, { stick = N, roll_pressed = true, roll_level = 1, guard_on = true, aircombo = on })
		check.eq(s.mode, "guard")
		local log = { { gfr = s.gfr, yaw = s.yaw } }
		while s.mode == "guard" and s.gfr < 50 do
			if block_at and s.gfr >= block_at then
				step(s, B, W, { stick = N, aircombo = on, block = { seq = 1, dir = { x = 1, y = 0 } } })
				break
			end
			step(s, B, W, { stick = N, aircombo = on })
			if s.mode == "guard" then log[#log + 1] = { gfr = s.gfr, yaw = s.yaw } end
		end
		Loco.set_root(require("fixtures.root_ref"))
		return s, log
	end
	-- the guard row is in the table, the feature is on: still no root yaw (project decision)
	local _, on = guard_run(true)
	check.eq(#on > 10, true)
	for _, e in ipairs(on) do
		check.near(e.yaw, 0, 1e-12, "guard on, gfr " .. e.gfr)
	end
	local _, off = guard_run(false)
	for _, e in ipairs(off) do
		check.near(e.yaw, 0, 1e-12, "guard off, gfr " .. e.gfr)
	end
	local r = guard_run(true, 10)
	check.eq(r.mode, "reflect")
	check.near(r.yaw, math.atan2(-1, 0), 1e-9, "the Reflect cut-in still faces -dir")
end)

-- ---------------------------------------------------------------- final review fix 4: a cut SPIN swing rewinds its root yaw
-- EXE: the drawn yaw = body yaw + pi - the PLAYING motion's root yaw at its frame. When Land / a hit / a new
-- swing / the feature going off ends A332 / A333 early, that term is gone: Sora faces his body yaw again. The run-out to
-- Fall keeps its yaw (unchanged). Toy numbers, not KH2: a333 turns +2 pi over 68 GFR (the subtracted sign turns s.yaw
-- down, as the live -201 deg at GFR 25); a332q a quarter turn (-pi/2 over 66) so a run-out is told apart from a rewind.
local Pack = require("kh2sora.core.loco_pack")
local TOY333 = toy_row(68, 2 * PI)
local TOY332Q = toy_row(66, -PI / 2)
local function spin_root2(a332)
	local t = {}
	for k, v in pairs(require("fixtures.root_ref")) do t[k] = v end
	t.a332, t.a333 = a332 or TOY332, TOY333
	Loco.set_root(t)
end

-- A330 -> A331 -> A332 -> A333 (Finishing Plus x1, A333 pressed at A332 GFR 24) high up; then A333 runs until its
-- GFR reaches cut_at and a landing world is fed (nil = run it out); feature off: A332 plays on and is cut instead. repack = pack / unpack between every step.
-- -> s, yaw0 (the yaw on A332's start = the body yaw), log of A333 steps {gfr, yaw}, yaw_before (the step before the land)
local function chain333(on, cut_at, repack)
	spin_root2()
	local s, B, W = sora(PI / 2)
	jump_to_air(s, B, W)
	B.y, s.y = 2000, 2000
	B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local lim = L{ finishingplus = 1 }
	local function inp(t)
		t = t or {}
		t.connected, t.aircombo, t.limits = true, on, lim
		return t
	end
	local function st(input, world)
		local req = Loco.step(s, input, world or B.w)
		B.w = mover(s, B, req, W)
		if repack then s = Pack.unpack(Pack.pack(s)) end
	end
	st(press(inp()))
	while s.gfr + 2 < 22 do st(inp()) end
	st(press(inp()))
	while s.gfr + 2 < 20 do st(inp()) end
	local yaw0 = s.yaw
	st(press(inp()))
	check.eq(s.atk, "a332")
	while s.gfr + 2 < 24 do st(inp()) end
	st(press(inp()))
	check.eq(s.atk, on and "a333" or "a332", "feature off: no Finishing Plus, A332 plays on (cut at its GFR instead)")
	local log = { { gfr = s.gfr, yaw = s.yaw, want = s.want_yaw } }
	local before
	for _ = 1, 40 do
		if s.mode ~= "airattack" then break end
		if cut_at and s.gfr + 2 >= cut_at then
			before = s.yaw
			st(inp(), { on_ground = true, got_dz = 0, req_dz = 0 })
			break
		end
		st(inp())
		log[#log + 1] = { gfr = s.gfr, yaw = s.yaw, want = s.want_yaw, mode = s.mode }
	end
	Loco.set_root(require("fixtures.root_ref"))
	return s, yaw0, log, before
end

check.run("spin_a333_land_cut_rewinds", function()
	local s, yaw0, log, before = chain333(true, 25)
	-- the new swing cut A332 at its GFR 24: A333 starts on the body yaw (A332's partial turn rewound)
	check.near(angdiff(log[1].yaw, yaw0 - TOY333.yaw[2]), 0, 1e-9, "A333 GFR 0: body yaw - its own first step")
	check.eq(math.abs(angdiff(before, yaw0)) > 1, true, "it spun before the land")
	check.eq(s.mode, "land")
	check.near(angdiff(s.yaw, yaw0), 0, 1e-9, "Land: back to the body yaw")
	check.near(angdiff(s.want_yaw, yaw0), 0, 1e-9, "want_yaw too")
	check.eq(s.spin_yaw, 0)
end)

check.run("spin_a332_runout_unchanged", function()
	-- run-out to Fall keeps the applied yaw (a quarter-turn toy: a rewind would show)
	spin_root2(TOY332Q)
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	B.y, s.y = 2000, 2000
	B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local function inp(t)
		t = t or {}
		t.connected, t.aircombo, t.limits = true, true, L{}
		return t
	end
	step(s, B, W, press(inp()))
	while s.gfr + 2 < 22 do step(s, B, W, inp()) end
	step(s, B, W, press(inp()))
	while s.gfr + 2 < 20 do step(s, B, W, inp()) end
	local yaw0 = s.yaw
	step(s, B, W, press(inp()))
	check.eq(s.atk, "a332")
	for _ = 1, 40 do
		if s.mode ~= "airattack" then break end
		step(s, B, W, inp())
	end
	Loco.set_root(require("fixtures.root_ref"))
	check.eq(s.mode, "fall")
	check.near(angdiff(s.yaw, yaw0 + PI / 2), 0, 1e-6, "the whole quarter turn stays")
	check.eq(s.spin_yaw, 0)
end)

check.run("spin_a333_land_cut_feature_off", function()
	local s, yaw0, log, before = chain333(false, 25)
	check.eq(s.mode, "land")
	for _, e in ipairs(log) do check.near(angdiff(e.yaw, yaw0), 0, 1e-12, "no root yaw, gfr " .. e.gfr) end
	check.near(angdiff(before, yaw0), 0, 1e-12)
	check.near(angdiff(s.yaw, yaw0), 0, 1e-12)
	check.eq(s.spin_yaw or 0, 0)
end)

check.run("spin_a333_pack_midspin", function()
	local a, _, la = chain333(true, 25, false)
	local b, _, lb = chain333(true, 25, true)
	check.eq(#la, #lb)
	for i, e in ipairs(la) do
		check.eq(lb[i].yaw, e.yaw, "gfr " .. e.gfr)
	end
	check.eq(b.mode, a.mode)
	check.eq(b.yaw, a.yaw)
	check.eq(b.want_yaw, a.want_yaw)
	-- the applied amount rides in the packed state (appended Float)
	local f = Pack.pack({ spin_yaw = 1.25, vel = { x = 0, y = 0, z = 0 }, arc = { h = 0, apex = 0, base = 0 },
		hvel = { x = 0, z = 0 }, carry = { x = 0, z = 0 }, push = { v = 0 }, pdir = { x = 0, z = 0 },
		blow = { vxz = 0, vy = 0, minxz = 0 }, bdir = { x = 0, z = 0 }, yaw = 0, want_yaw = 0, y = 0, air = 0,
		takeoff = 0, no_steer = 0, land_age = -1, last_drop = 0, iframes = 0, gfr = 0, mode = "idle" })
	check.eq(f.spin_yaw, 1.25)
	check.eq(Pack.unpack(f).spin_yaw, 1.25)
	-- appended after the aircombo1 fields (drive task 6 appended four more after it: form, drive_done, hjump, drive_to)
	check.eq(Pack.FIELDS[46][1], "spin_yaw", "appended: index 46, the last before drive task 6")
end)

-- ---------------------------------------------------------------- aircombo2 task 2: the ptya ability gate in Loco (stats)
-- Loco passes stats = input.airfinish and input.limits and input.limits.stats or nil to both Combo.press calls; ev.pick =
-- the picked ptya index at every swing start.
local SWEEPCTX = function(dx, dz)
	return { targets = { { dist = 150, dy = -200, cos = 1, h = 0, locked = true } }, lock = 1,
		aim = { dx = dx or 0, dz = dz or 150, dist = 150, dy = -200, radius = 30 } }
end

check.run("loco_stats_off", function()
	local s, B, W = sora(0)
	step(s, B, W, press({ airfinish = false, limits = L{ aerialsweep = 1 }, combo_ctx = SWEEPCTX() }))
	check.eq(s.atk, "a331"); check.eq(s.ev.pick, 2)
end)

check.run("loco_sweep_on", function()
	local s, B, W = sora(0)
	step(s, B, W, press({ airfinish = true, limits = L{ aerialsweep = 1 }, combo_ctx = SWEEPCTX() }))
	check.eq(s.atk, "a340"); check.eq(s.mode, "airattack"); check.eq(s.ev.pick, 0)
	check.eq(s.ev.swing_start, true)
	-- a lock aim 90 deg off the facing: trigger 21 @ 0 = 360 snaps to it on the start step, with aircombo off
	s, B, W = sora(0)
	step(s, B, W, press({ airfinish = true, aircombo = false, limits = L{ aerialsweep = 1 }, combo_ctx = SWEEPCTX(150, 0) }))
	check.eq(s.atk, "a340")
	check.near(s.yaw, PI / 2, 1e-6); check.near(s.want_yaw, PI / 2, 1e-6)
	check.eq(s.ev.snap ~= nil, true)
end)

check.run("loco_airfinish_alone", function()
	local s, B, W = sora(0)
	jump_to_air(s, B, W)
	B.y, s.y = 2000, 2000
	B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local lim = L{ aerialspiral = 1, aircomboplus = 1 }
	local function inp(t)
		t = t or {}
		t.connected, t.airfinish, t.aircombo, t.limits = true, true, false, lim
		t.combo_ctx = { targets = { { dist = 500, dy = 0, cos = 1, h = 0, locked = true } }, lock = 1,
			aim = { dx = 0, dz = 500, dist = 500, dy = 0, radius = 30 } }
		return t
	end
	local FROM = { a330 = 22, a331 = 20, a341 = 30 }
	local seq, picks = {}, {}
	step(s, B, W, press(inp()))
	seq[1], picks[1] = s.atk, s.ev.pick
	for _ = 2, 4 do
		local from = FROM[s.atk] or 0
		while s.mode == "airattack" and s.gfr + 2 < from do step(s, B, W, inp()) end
		step(s, B, W, press(inp()))
		if s.ev.swing_start then seq[#seq + 1], picks[#picks + 1] = s.atk, s.ev.pick end
	end
	check.eq(table.concat(seq, " "), "a341 a330 a332", "Plus ignored with aircombo off: base max 3, the 4th refused")
	check.eq(table.concat(picks, " "), "27 30 26")
end)

check.run("c4_air_entry", function()
	-- Review Focus 1: a ground press read on the frame between steps (C4, attack_sub 1) that picks an air entry
	local function run(af)
		local s, B, W = sora(0)
		for _ = 1, 3 do step(s, B, W, { kh2clock = true }) end
		check.eq(s.mode, "idle"); check.eq(s.gfr, 7)
		step(s, B, W, press({ kh2clock = true, attack_sub = 1, airfinish = af, limits = L{ aerialsweep = 1 },
			combo_ctx = SWEEPCTX() }))
		return s
	end
	local s = run(true)
	check.eq(s.atk, "a340", "airfinish 1: the air swing starts on that step"); check.eq(s.mode, "airattack")
	check.eq(s.d74, 1); check.eq(s.d75, 1); check.eq(s.ev.swing_start, true); check.eq(s.ev.pick, 0)
	check.eq(s.swing, 1)
	-- airfinish 0: exactly the pre-task-2 result (recorded from the code before the change): A331 (an air entry) is
	-- picked, the C4 block starts no air swing and the press is used; Combo.press already set d74 / d75 = 1
	s = run(false)
	check.eq(s.mode, "idle"); check.eq(s.atk, nil); check.eq(s.d74, 1); check.eq(s.d75, 1); check.eq(s.gfr, 9)
	check.eq(s.ev.swing_start, nil); check.eq(s.ev.pick, nil); check.eq(s.swing, 0); check.eq(s.cmd_lock, 0)
	check.eq(s.y, 0)
end)

-- ---------------------------------------------------------------- aircombo2 task 3: range 3 hold, the air trigger 16 lock
-- Range 3 NO_GRAVITY (EXE range test; the arc clock still adds the step, EXE @ EXE):
-- dy = 0 while it runs, the FallMax cap gives the drop after it. Trigger 16 at an air swing's end (EXE case
-- 0x10) -> cmd_lock, counted down in free frames (EXE). Only with input.airfinish.
-- Toy world "sky": no floor, got_dz = the asked move (except land_cuts_hold: the flat floor at the start height).
local function sky(B, req)
	local m = req.move
	B.x, B.y, B.z = B.x + m.x, B.y + m.y, B.z + m.z
	return { on_ground = false, got_dz = m.y, req_dz = m.y }
end
local function sstep(s, B, input)
	local req = Loco.step(s, input or {}, B.w)
	B.w = sky(B, req)
	return req
end
local LF, LD, LS, LP = L{ aerialfinish = 1 }, L{ aerialdive = 1 }, L{ aerialsweep = 1 }, L{ aerialspiral = 1 }
-- t GFR of a fall from rest: what the end of range 3 starts (EXE)
local function rest_fall(t) return -0.5 * Params.gravity.value * t * t end

-- the input maker of one test: connected, airfinish = on, the limits, a ctx (nil = no target)
local function afin_inp(on, lim, ctxf)
	return function(t)
		t = t or {}
		t.connected, t.airfinish, t.limits = true, on, lim
		t.combo_ctx = ctxf and ctxf() or { targets = {} }
		return t
	end
end

-- A330 -> A331 -> A343 (Aerial Finish, ptya row 24, Type 3 finisher at d74 3), no target; the press steps run with
-- airfinish 1 (the row needs stat 100), `on` is the play-out's airfinish
local function finish_start()
	local s, B = Loco.new(0), { x = 0, y = 2000, z = 0 }
	s.y, s.mode = 2000, "fall"
	B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local inp = afin_inp(true, LF)
	for _ = 1, 2 do sstep(s, B, inp()) end
	sstep(s, B, press(inp()))
	check.eq(s.atk, "a330")
	for _ = 1, 10 do sstep(s, B, inp()) end
	sstep(s, B, press(inp()))
	check.eq(s.atk, "a331")
	for _ = 1, 9 do sstep(s, B, inp()) end
	sstep(s, B, press(inp()))
	check.eq(s.atk, "a343"); check.eq(s.ev.pick, 24); check.eq(s.gfr, 0)
	return s, B
end

-- Aerial Dive (row 1, a ground -> air entry, Type 1 lock): the box target lies 200 above (ctx dy is KH y DOWN), the aim
-- is the tgt given (aim.dy sets the height: clamp(dy, JumpMin 41, JumpMax 117))
local function dive_ctx(dx, aimdy)
	return function()
		return { targets = { { dist = dx - 20, dy = -200, cos = 1, h = 0, locked = true } }, lock = 1,
			aim = { dx = dx, dz = 0, dist = dx, dy = aimdy, radius = 20 } }
	end
end
local function dive_start(on)
	local s, B = Loco.new(0), { x = 0, y = 0, z = 0 }
	local req = Loco.step(s, press(afin_inp(true, LD, dive_ctx(500, 200))()), nil)
	B.w = sky(B, req)
	check.eq(s.atk, "a345"); check.eq(s.ev.pick, 1); check.near(s.arc.h, 117, 1e-9)
	return s, B, afin_inp(on, LD, dive_ctx(500, 200))
end
local function sweep_start(on)
	local s, B = Loco.new(0), { x = 0, y = 0, z = 0 }
	local req = Loco.step(s, press(afin_inp(true, LS, SWEEPCTX)()), nil)
	B.w = sky(B, req)
	check.eq(s.atk, "a340"); check.eq(s.ev.pick, 0)
	return s, B, afin_inp(on, LS, SWEEPCTX)
end
local function spiral_ctx()
	return { targets = { { dist = 500, dy = 0, cos = 1, h = 0, locked = true } }, lock = 1,
		aim = { dx = 0, dz = 500, dist = 500, dy = 0, radius = 30 } }
end
local function spiral_start(on)
	local s, B = Loco.new(0), { x = 0, y = 2000, z = 0 }
	s.y, s.mode = 2000, "fall"
	B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	local inp = afin_inp(true, LP, spiral_ctx)
	for _ = 1, 2 do sstep(s, B, inp()) end
	sstep(s, B, press(inp()))
	check.eq(s.atk, "a341"); check.eq(s.ev.pick, 27)
	return s, B, afin_inp(on, LP, spiral_ctx)
end

check.run("nograv_finish_trace", function()
	local s, B = finish_start()
	check.near(s.arc.h, 14, 1e-9, "no target: h = Jump 14")
	check.near(sqrt(s.vel.x * s.vel.x + s.vel.z * s.vel.z), 18, 1e-9, "no target: v = SpeedMax 18")
	local y0 = s.arc.base
	local inp = afin_inp(true, LF)
	local yh, seen100, seen114, nheld = nil, false, false, 0
	for _ = 1, 80 do
		local req = sstep(s, B, inp())
		if s.mode ~= "airattack" then break end
		local g = s.gfr
		if g >= 16 and g < 100 then
			nheld = nheld + 1
			check.eq(req.move.y, 0, "held at gfr " .. g); check.eq(s.ev.hold, true, "ev.hold at gfr " .. g)
			if g == 16 then
				yh = B.y
				check.near(yh - y0, Loco.arc_at({ h = 14, apex = Loco.apex_gfr(14), base = 0 }, 16), 1e-6)
				check.near(yh - y0, 1.84, 0.01)
			end
			check.near(B.y, yh, 1e-9)
		else
			check.eq(s.ev.hold, nil, "no hold at gfr " .. g)
		end
		if g == 100 then seen100 = true; check.near(req.move.y, rest_fall(2), 1e-9, "the range ends: a fall from rest, not FallMax") end
		if g >= 100 then check.near(B.y - yh, rest_fall(g - 98), 1e-6, "gfr " .. g) end
		if g == 114 then seen114 = true; check.near(B.y, yh - 52.2, 0.1) end
	end
	check.eq(nheld, 42); check.eq(seen100, true); check.eq(seen114, true)
	check.eq(s.mode, "fall"); check.near(B.y - yh, rest_fall(18), 1e-6, "the fall goes on over the swing's end")
	for t = 20, 38, 2 do sstep(s, B, inp()); check.near(B.y - yh, rest_fall(t), 1e-6, "fall, t " .. t) end
	for _ = 1, 5 do sstep(s, B, inp()) end
	check.near(-s.vel.y, Params.fallMax.value, 1e-9, "FallMax caps it in the end")
end)

check.run("nograv_dive_trace", function()
	local s, B, inp = dive_start(true)
	local seen = {}
	for _ = 1, 40 do
		local req = sstep(s, B, inp())
		if s.mode ~= "airattack" then break end
		local g = s.gfr
		seen[g] = true
		if g >= 46 and g <= 52 then
			check.eq(req.move.y, 0, "held at gfr " .. g); check.eq(s.ev.hold, true)
		else
			check.eq(s.ev.hold, nil, "no hold at gfr " .. g)
		end
		if g >= 54 then check.near(req.move.y, rest_fall(g - 52) - rest_fall(g - 54), 1e-9, "a fall from rest, gfr " .. g) end
	end
	check.eq(seen[46] and seen[52] and seen[54], true)
end)

check.run("nograv_spiral_trace", function()
	local s, B, inp = spiral_start(true)
	local held, n = nil, 0
	for _ = 1, 40 do
		sstep(s, B, inp())
		if s.mode ~= "airattack" then break end
		local g = s.gfr
		if g >= 16 and g < 24 then
			held = held or B.y; check.eq(B.y, held, "held at gfr " .. g)
		elseif g >= 24 then
			n = n + 1
			local y = held
			for t = 2, g - 22, 2 do y = y + math.max(rest_fall(t) - rest_fall(t - 2), -32) end
			check.near(B.y, y, 1e-6, "a fall from rest, gfr " .. g)
		end
	end
	check.eq(n > 20, true)
end)

check.run("nograv_off", function()
	local s, B = finish_start()
	local inp = afin_inp(false, LF)
	for _ = 1, 80 do
		local req = sstep(s, B, inp())
		if s.mode ~= "airattack" then break end
		if s.gfr >= 16 then
			check.eq(req.move.y ~= 0, true, "the plain arc at gfr " .. s.gfr)
			check.eq(s.ev.hold, nil)
		end
	end
	check.eq(s.mode, "fall"); check.eq(s.cmd_lock, 0); check.eq(s.ev.air_cmdlock, nil)
end)

check.run("nograv_toggle_mid", function()
	-- Review Focus 2: the feature goes 1 -> 0 during Aerial Finish's hold: the normal arc from that step, no lock at the end
	local s, B = finish_start()
	local on, off = afin_inp(true, LF), afin_inp(false, LF)
	while s.gfr < 40 do
		local req = sstep(s, B, on())
		if s.gfr >= 16 then check.eq(req.move.y, 0) end
	end
	check.eq(s.gfr, 40); check.eq(s.ev.hold, true)
	local req = sstep(s, B, off())
	check.eq(s.gfr, 42); check.near(req.move.y, rest_fall(2), 1e-9, "a fall from rest from that step"); check.eq(s.ev.hold, nil)
	local ok, err = pcall(function()
		for _ = 1, 60 do
			sstep(s, B, off())
			if s.mode ~= "airattack" then break end
		end
	end)
	check.eq(ok, true, tostring(err))
	check.eq(s.mode, "fall"); check.eq(s.ev.swing_end, true)
	check.eq(s.cmd_lock, 0); check.eq(s.ev.air_cmdlock, nil)
end)

check.run("cmdlock_air_end", function()
	local function finish(on)
		local s, B = finish_start()
		return s, B, afin_inp(on, LF)
	end
	local CASES = {
		{ "a343", finish, 24 }, { "a345", dive_start, 8 }, { "a340", sweep_start, 24 }, { "a341", spiral_start, 0 },
	}
	for _, c in ipairs(CASES) do
		local name, start, lock = c[1], c[2], c[3]
		local s, B, inp = start(true)
		check.eq(s.atk, name)
		for _ = 1, 80 do
			sstep(s, B, inp())
			if s.mode ~= "airattack" then break end
		end
		check.eq(s.mode, "fall", name); check.eq(s.ev.swing_end, true, name)
		check.eq(s.cmd_lock, math.max(0, lock - Params.physStep.value), name .. " cmd_lock on the end step")
		if lock > 0 then
			check.eq(s.ev.air_cmdlock and s.ev.air_cmdlock.lock, lock, name)
			check.eq(s.ev.air_cmdlock.swing, name)
		else
			check.eq(s.ev.air_cmdlock, nil, name)
		end
		local accepted = false
		for _ = 1, 20 do
			local before = s.cmd_lock
			sstep(s, B, press(inp()))
			if before > 0 then
				check.eq(s.ev.swing_start, nil, name .. ": refused under the lock"); check.eq(s.mode, "fall")
			else
				check.eq(s.ev.swing_start, true, name .. ": accepted once the lock is 0")
				accepted = true
				break
			end
		end
		check.eq(accepted, true, name)
		-- airfinish 0 for the play-out: main (no air lock)
		s, B, inp = start(false)
		for _ = 1, 80 do
			sstep(s, B, inp())
			if s.mode ~= "airattack" then break end
		end
		check.eq(s.mode, "fall", name); check.eq(s.cmd_lock, 0, name .. " off: no lock"); check.eq(s.ev.air_cmdlock, nil)
	end
end)

check.run("land_cuts_hold", function()
	-- Review Focus 5: Aerial Dive at JumpMin 41 (a level aim) from the floor comes back to its start height near GFR 28,
	-- before its range 3 (46): Land cuts it, no hold, no trigger 16 lock (the lock is the motion END's trigger)
	local s, B, W = sora(0)
	local inp = afin_inp(true, LD, dive_ctx(300, 0))
	step(s, B, W, press(inp()))
	check.eq(s.atk, "a345"); check.near(s.arc.h, 41, 1e-9)
	local landed = false
	for _ = 1, 40 do
		local g_was = s.gfr
		step(s, B, W, inp())
		check.eq(s.ev.hold, nil, "no hold")
		if s.mode == "land" then
			landed = true
			check.eq(g_was < 46, true, "Land before GFR 46")
			break
		end
		check.eq(s.mode, "airattack")
	end
	check.eq(landed, true)
	check.eq(s.cmd_lock, 0); check.eq(s.ev.air_cmdlock, nil); check.eq(s.ev.swing_end, true)
	-- Sweep from the ground: the start step rises (no Land on it)
	s, B, W = sora(0)
	step(s, B, W, press(afin_inp(true, LS, SWEEPCTX)()))
	check.eq(s.atk, "a340"); check.eq(s.mode, "airattack")
	check.eq(B.y > 0, true, "rises at once"); check.eq(s.ev.landed, nil)
end)

-- ---------------------------------------------------------------- drive task 6: Valor Form in Loco's swings
local Forms = require("kh2sora.core.forms")
local fixture = require("fixtures.combat_ref")
Combo.set_data(fixture.valor, 1)

local function valor(t)
	t = t or {}
	t.drive_on, t.form_lv = true, { [1] = 1 }
	return t
end

check.run("valor_square_slash", function()
	-- stick at rest, Square in Valor: ptya Id 11 (B330) through the swing start; its Jump 90 = an air launch
	local s, B, W = sora(0)
	s.form = 1
	step(s, B, W, valor({ roll_pressed = true, roll_level = 1, guard_on = true }))
	check.eq(s.atk, "a330"); check.eq(s.mode, "airattack")
	check.eq(s.ev.swing_start, true); check.eq(s.ev.pick, 14)
	check.near(s.arc.h, 90, 1e-9, "Jump 90 (no aim)")
	check.near(s.vel.z, 24, 1e-9, "SpeedMax 24 along the facing (no aim); the start step moves the full launch v")
	check.eq(s.d74, 1); check.eq(s.d75, 1)
	-- base Sora: the same press = the Guard, as main
	local b, BB = sora(0)
	step(b, BB, W, { roll_pressed = true, roll_level = 1, guard_on = true })
	check.eq(b.mode, "guard"); check.eq(b.atk, nil)
	local c, BC = sora(0)
	step(c, BC, W, valor({ roll_pressed = true, roll_level = 1, guard_on = true }))
	check.eq(c.mode, "guard", "form 0 with the feature on: the Guard")
	-- in a swing (no free range) the Square does nothing
	local d, BD = sora(0)
	d.form = 1
	step(d, BD, W, valor(press()))
	check.eq(d.atk, "a300")
	step(d, BD, W, valor({ roll_pressed = true }))
	check.eq(d.atk, "a300", "no Square slash inside a swing")
end)

-- presses at each combo window, connected; -> the swings started, in order
local function ground_chain(inp, form)
	local s, B, W = sora(0)
	s.form = form or 0
	local seq = {}
	local last = 0
	for _ = 1, 400 do
		local t = inp()
		t.connected = true
		local info = Combo.motion_info(s.atk, s.gfr + 2, t.drive_on and s.form or 0)
		if s.mode == "idle" and #seq == 0 or (s.mode == "attack" and info.allow_combo or info.allow_finisher) then
			press(t)
		end
		step(s, B, W, t)
		if s.ev.swing_start then
			seq[#seq + 1] = s.atk
			last = s.d74
		end
		if s.mode ~= "attack" and #seq > 0 then break end
	end
	return table.concat(seq, " "), last
end

check.run("valor_ground_chain", function()
	-- Valor: comboGround 3 + Combo Plus = 4, one finisher (DATA plrp 162 / 163; R6: with kh2sora_feature_aircombo 0 too)
	local lim = { [1] = Forms.limits(1, {}) }
	local seq, d74 = ground_chain(function()
		local t = valor({ form_limits = lim })
		return t
	end, 1)
	-- (fixture ptya: Id 5 A300 -> its Sub 6 A302 -> A300 -> the finisher Id 3 at d74 4)
	check.eq(seq, "a300 a302 a300 a304", "valor, aircombo off"); check.eq(d74, 4)
	seq = ground_chain(function() return valor({ form_limits = lim, aircombo = true, limits = { comboGround = 3, comboAir = 3,
		finisherCount = 1 } }) end, 1)
	check.eq(seq, "a300 a302 a300 a304", "valor, aircombo on: the form's limits")
	-- base: the same presses = 3 swings (main)
	local b = ground_chain(function() return {} end)
	check.eq(b, "a300 a302 a304", "base")
end)

check.run("jump_high_box", function()
	-- Valor ptya row 0 (Id 0, FL_JUMP_HIGH | FL_LOW_MINUS, lock, B331): the box top is High - the jump height (EXE /
	-- EXE). A lock 500 cm above (dy -500): outside with 185 (top -385), inside with High Jump LV4's 585 (top -785)
	local tgt = { { dist = 100, dy = -500, cos = 1, h = 0, locked = true } }
	local function pick(jh)
		return Combo.press(Combo.new(), { air = false, gfr = 0, targets = tgt, lock = 1, form = 1, jumpHeight = jh })
	end
	check.eq(pick(nil).name, "A300", "no jumpHeight = Params 185")
	check.eq(pick(185).name, "A300")
	check.eq(pick(585).name, "A331", "the box top moved up by the High Jump")
	check.eq(pick(300).name, "A300", "top -500: dy <= top is out")
	check.eq(pick(301).name, "A331", "top -501 < -500: in")
end)

-- ---------------------------------------------------------------- master task 5: Master Form
Combo.set_data(fixture.master, 4)
local function master(t)
	t = t or {}
	t.drive_on, t.adodge_on, t.form_lv = true, true, { [4] = 7 }
	t.form_limits = { [4] = Forms.limits(4, {}) }
	return t
end

check.run("master_square_nothing", function()
	-- no ptya Id 11, no slot 838: stick at rest = nothing (no swing, no Guard), stick active = roll_refused
	local s, B, W = sora(0)
	s.form = 4
	step(s, B, W, master({ roll_pressed = true, roll_level = 2, guard_on = true }))
	check.eq(s.mode, "idle"); check.eq(s.atk, nil); check.eq(s.ev.swing_start, nil); check.eq(s.ev.guard_start, nil)
	step(s, B, W, master({ roll_pressed = true, roll_level = 2, guard_on = true, stick = Stick.read(0, 1) }))
	check.eq(s.ev.roll_refused, "form"); check.eq(s.mode ~= "roll" and s.mode ~= "guard", true)
end)

check.run("master_ground_swing_floats_then_dodge", function()
	-- the ground press launches him (Jump 41) with the NO_GRAVITY hold; the airtime began on the ground = a dodge is left
	-- (over a ledge: on flat ground the drop after the hold, GFR 44.., lands him before the swing ends)
	local s, B = sora(0)
	local W = { edgeZ = 1 }
	s.form = 4
	step(s, B, W, master(press({ airfinish = true })))
	check.eq(s.mode, "airattack"); check.eq(s.atk, "a334"); check.eq(s.adodge_ok, true)
	local held = false
	for _ = 1, 40 do
		step(s, B, W, master({ airfinish = true }))
		held = held or s.ev.hold
		if s.mode ~= "airattack" then break end
	end
	check.eq(held, true, "range 3 16..44"); check.eq(s.mode, "fall")
	step(s, B, W, master({ airfinish = true, jump_pressed = true }))
	check.eq(s.ev.adodge, 4); check.eq(s.mode, "adodge")
end)

-- ---------------------------------------------------------------- master task 6: D334's body hits (Review Focus 5)
check.run("body_interval_count", function()
	-- DATA: windows 20..210 atkp 1100 (Interval 20) and 210..218 atkp 1101 (Interval 0), sphere r 400; the server's loop
	-- (sv_combat.lua): spheres in g order per 2-GFR step, per window the first g the target's timer allows
	local Blade, Rehit = require("kh2sora.core.blade"), require("kh2sora.core.rehit")
	local seg = {}
	for g = 0, 254 do seg[g] = { 0, 113, 0, 0, 113, 0 } end
	Blade.set_data({ a333 = { win = { { 20, 210, 1100, 3, 10, r = 400 }, { 210, 218, 1101, 3, 150, r = 400 } }, seg = seg } }, "master_r")
	local INT = { [1100] = 20, [1101] = 0 }
	local function run(inside)
		local book, out = Rehit.new(), {}
		for f = 0, 252, 2 do
			local landed = {}
			for _, sp in ipairs(Blade.step("a333", f, f + 2, { x = 0, y = 0, z = 0 }, 0, 1, true, { key = "master_r" })) do
				local at = inside(sp.g) and 350 or 450 -- the target's box, cm ahead
				if not landed[sp.win.index] and Blade.sphere_box(sp.c, sp.r, { x = -10, y = 0, z = at }, { x = 10, y = 170, z = at + 20 }) then
					local key = Rehit.key(1, 1, sp.win.index)
					if Rehit.can(book, key, sp.g) then
						landed[sp.win.index] = true
						Rehit.land(book, key, sp.g, INT[sp.win.atkp])
						out[#out + 1] = sp.win.atkp .. "@" .. sp.g
					end
				end
			end
		end
		return out
	end
	local all = run(function() return true end)
	check.eq(table.concat(all, " "), "1100@20 1100@40 1100@60 1100@80 1100@100 1100@120 1100@140 1100@160 1100@180 1100@200 1101@210")
	-- leaving the sphere and coming back does not reset the timer
	local gap = run(function(g) return g < 50 or g >= 55 end)
	check.eq(table.concat(gap, " "), table.concat(all, " "))
	Blade.set_data(nil, "master_r")
end)

-- ---------------------------------------------------------------- abilities_a task 2: ground stats in Loco (input.abil_a)
-- stats_of: ground stats (Abil.ground_stats) reach Combo only with input.abil_a; the air ones follow input.airfinish.
local GLOCK = function(dist) -- a lock straight ahead (facing +z), dy -50 inside the rows' Low -20 / High -110 box
	return { targets = { { dist = dist, dy = -50, cos = 1, h = 0, locked = true } }, lock = 1,
		aim = { dx = 0, dz = dist, dist = dist, dy = -50, radius = 30 } }
end
local function ga_inp(on, lim, ctx, t)
	t = t or {}
	t.abil_a, t.limits, t.combo_ctx = on, lim, ctx
	return t
end
-- a connected ground chain pressed at every combo / finisher window until the finisher starts (bounded)
-- returns the position before the finisher's start step (its root starts there)
local function gb_chain(s, B, W, inp)
	step(s, B, W, press(inp()))
	for _ = 1, 200 do
		if s.mode ~= "attack" then return end
		local info = Combo.motion_info(s.atk, s.gfr + 2)
		local z = B.z
		step(s, B, W, (info.allow_combo or info.allow_finisher) and press(inp()) or inp())
		if s.ev.swing_start and s.atk ~= "a300" and s.atk ~= "a302" then return z end
	end
end
-- run the playing swing to its end; returns the number of steps
local function play_out(s, B, W, mk)
	local n = 0
	while s.mode == "attack" and n < 200 do
		step(s, B, W, mk and mk(s) or nil)
		n = n + 1
	end
	return n
end

check.run("loco_ga_off", function()
	for _, af in ipairs({ false, true }) do
		local s, B, W = sora(0)
		step(s, B, W, press(ga_inp(false, L{ slapshot = 1 }, GLOCK(60), { airfinish = af })))
		check.eq(s.atk, "a300", "abil_a off, airfinish " .. tostring(af))
	end
end)

check.run("loco_ga_on", function()
	local s, B, W = sora(0)
	step(s, B, W, press(ga_inp(true, L{ slapshot = 1 }, GLOCK(60), { airfinish = false })))
	check.eq(s.atk, "a311"); check.eq(s.ev.pick, 16); check.eq(s.ev.swing_start, true)
	play_out(s, B, W)
	check.eq(s.mode, "idle"); check.eq(s.ev.swing_end, true)
	check.eq(s.cmd_lock, 8 - Params.physStep.value, "trigger 16 = 8 on the end step")
end)

check.run("loco_ga_root", function()
	local s, B, W = sora(0)
	-- the step that ends at s.gfr = g has moved the root to GFR g + 2 (the start step runs GFR 0..2: the motion clock)
	step(s, B, W, press(ga_inp(true, L{ slidedash = 1 }, GLOCK(500))))
	check.eq(s.atk, "a313")
	while s.gfr < 14 do step(s, B, W) end
	check.near(B.z, 310, 1, "Slide Dash: 310 cm at GFR 16")
	while s.gfr < 46 do step(s, B, W) end
	check.near(B.z, 700, 1, "Slide Dash: 700 cm by GFR 48"); check.near(B.x, 0, 1e-6)
	-- Guard Break: the finisher of a connected chain
	s, B, W = sora(0)
	local function inp() return ga_inp(true, L{ guardbreak = 1 }, nil, { connected = true }) end
	local z0 = gb_chain(s, B, W, inp)
	check.eq(s.atk, "a314", "the finisher is Guard Break")
	check.eq(s.ev.pick, 6)
	while s.gfr < 22 do step(s, B, W) end
	check.near(B.z - z0, -123, 1, "Guard Break: -123 at GFR 24")
	while s.gfr < 62 do step(s, B, W) end
	check.near(B.z - z0, 260, 1, "Guard Break: +260 at GFR 64")
end)

check.run("ga_toggle_mid", function()
	local s, B, W = sora(0)
	step(s, B, W, press(ga_inp(true, L{ slidedash = 1, slapshot = 1 }, GLOCK(500))))
	check.eq(s.atk, "a313")
	while s.gfr < 20 do step(s, B, W, ga_inp(true, L{ slidedash = 1, slapshot = 1 })) end
	local steps = play_out(s, B, W, function() return ga_inp(false, L{ slidedash = 1, slapshot = 1 }) end)
	check.eq(s.mode, "idle"); check.eq(steps, (56 - 20) / 2, "ends at 56")
	check.near(B.z, 700, 1, "the full root")
	for _ = 1, 10 do step(s, B, W) end -- past the command lock
	step(s, B, W, press(ga_inp(false, L{ slidedash = 1, slapshot = 1 }, GLOCK(60))))
	check.eq(s.atk, "a300", "the next press with the feature off")
end)

check.run("ga_ledge_slide", function()
	local s, B, W = sora(0)
	W.edgeZ = 200
	step(s, B, W, press(ga_inp(true, L{ slidedash = 1 }, GLOCK(500))))
	check.eq(s.atk, "a313")
	local fell = false
	for _ = 1, 30 do
		local req = step(s, B, W)
		check.eq(req.edge, nil, "no range 29 in a313")
		if s.mode == "fall" then fell = true; break end
	end
	check.eq(fell, true, "a313 runs off the ledge into Fall"); check.eq(s.atk, nil)
end)

check.run("ga_ledge_guardbreak", function()
	local s, B, W = sora(0)
	local function inp() return ga_inp(true, L{ guardbreak = 1 }, nil, { connected = true }) end
	local z0 = gb_chain(s, B, W, inp)
	check.eq(s.atk, "a314", "the finisher is Guard Break")
	W.backZ = z0 - 100
	local stopped = false
	while s.mode == "attack" and s.gfr < 40 do
		step(s, B, W)
		check.eq(B.y, 0, "on the floor at gfr " .. s.gfr)
		check.eq(B.z >= W.backZ, true, "not past the ledge behind")
		if s.ev.edge_stop then stopped = true end
	end
	check.eq(stopped, true, "the back step stopped at the edge")
	play_out(s, B, W)
	check.eq(s.mode, "idle", "no fall: the swing ends in idle")
end)

-- ---------------------------------------------------------------- abilities_a task 3: trigger 21 after GFR 0 (Guard Break @28)
-- Guard Break started with no aim (so its turn range 0..4 does nothing); from GFR 6 a lock 90 deg right (ctx(s) per step)
local function gb_turn_run(mk)
	local s, B, W = sora(0)
	local function inp() return ga_inp(true, L{ guardbreak = 1 }, nil, { connected = true }) end
	gb_chain(s, B, W, inp)
	check.eq(s.atk, "a314")
	local turns, at28, ends = {}, nil, nil
	for _ = 1, 60 do
		local y0 = s.yaw
		step(s, B, W, mk(s))
		if s.mode ~= "attack" then ends = true; break end
		if math.abs(angdiff(s.yaw, y0)) > 1e-9 then turns[#turns + 1] = s.gfr end
		if s.ev.lockturn then at28 = { s.gfr, s.ev.lockturn, y0, s.yaw } end
	end
	return s, turns, at28, ends
end
local LOCK90 = function() return { lock = 1, targets = {}, aim = { dx = 300, dz = 0, dist = 300, dy = 0, radius = 30 } } end

check.run("gb_turn", function()
	local s, turns, at28 = gb_turn_run(function(st)
		return ga_inp(true, L{ guardbreak = 1 }, st.gfr >= 6 and LOCK90() or nil)
	end)
	check.eq(at28 ~= nil, true, "ev.lockturn")
	check.eq(at28[2].gfr, 28, "ev.lockturn.gfr"); check.eq(at28[2].swing, "a314")
	check.near(deg(angdiff(at28[4], at28[3])), 30, 1e-6, "30 deg toward the lock")
	check.near(at28[2].from, at28[3], 1e-9); check.near(at28[2].to, at28[4], 1e-9)
	check.eq(#turns, 1, "only the step covering GFR 28 turns (got " .. table.concat(turns, ",") .. ")")
	check.eq(s.mode, "idle")
end)

check.run("gb_turn_off", function()
	local _, turns, at28 = gb_turn_run(function(st)
		return ga_inp(false, L{ guardbreak = 1 }, st.gfr >= 6 and LOCK90() or nil)
	end)
	check.eq(at28, nil, "no lockturn with abil_a off"); check.eq(#turns, 0, "no turn")
end)

check.run("gb_turn_nolock", function()
	local s, turns, at28, ends = gb_turn_run(function(st)
		return ga_inp(true, L{ guardbreak = 1 }, (st.gfr >= 6 and st.gfr < 20) and LOCK90() or nil)
	end)
	check.eq(at28, nil, "lock dropped at 20: no turn at 28"); check.eq(#turns, 0)
	check.eq(ends, true, "the swing ends"); check.eq(s.mode, "idle")
end)

-- ---------------------------------------------------------------- abilities_b task 2: Explosion / Vicinity Break in Loco (input.abil_b)
local function gbx(on, lim, ctx, t)
	t = t or {}
	t.abil_b, t.limits, t.combo_ctx = on, lim, ctx
	return t
end
local BEHIND = function() return { targets = { { dist = 200, dy = -50, cos = -0.9998, h = 0, locked = false } } } end

check.run("loco_b_off", function()
	for _, af in ipairs({ false, true }) do -- airfinish's stats pass-through must not leak a stage B stat
		for _, aa in ipairs({ false, true }) do
			local s, B, W = sora(0)
			gb_chain(s, B, W, function() return gbx(false, L{ explosion = 1 }, nil, { connected = true, airfinish = af, abil_a = aa }) end)
			check.eq(s.atk, "a304", "airfinish " .. tostring(af) .. " abil_a " .. tostring(aa))
			s, B, W = sora(0)
			step(s, B, W, press(gbx(false, L{ vicinitybreak = 1 }, BEHIND(), { airfinish = af, abil_a = aa })))
			check.eq(s.atk, "a300")
		end
	end
end)
check.run("loco_b_only_b", function() -- stage B alone never opens a stage A or an air row
	local s, B, W = sora(0)
	step(s, B, W, press(gbx(true, L{ slapshot = 1 }, GLOCK(60), { airfinish = false })))
	check.eq(s.atk, "a300")
end)
check.run("loco_b_on", function()
	local s, B, W = sora(0)
	local z0 = gb_chain(s, B, W, function() return gbx(true, L{ explosion = 1 }, nil, { connected = true }) end)
	check.eq(s.atk, "a315"); check.eq(s.ev.pick, 7)
	while s.gfr < 62 do step(s, B, W) end -- the step that ends at 62 has moved the root to GFR 64
	check.near(B.z - z0, 0, 1e-6, "no root before GFR 64")
	play_out(s, B, W)
	check.eq(s.mode, "idle"); check.near(B.z - z0, -100, 1, "100 cm backwards"); check.near(B.x, 0, 1e-6)
	check.eq(s.cmd_lock, 0, "no trigger 16")
end)
check.run("loco_vb_on", function()
	local s, B, W = sora(0)
	step(s, B, W, press(gbx(true, L{ vicinitybreak = 1 }, BEHIND())))
	check.eq(s.atk, "a319"); check.eq(s.ev.pick, 9)
	play_out(s, B, W)
	check.near(B.z, 0, 0.1, "no root"); check.eq(s.cmd_lock, 8 - Params.physStep.value, "trigger 16 = 8 on the end step")
end)
check.run("b_toggle_mid", function() -- Review Focus 5
	local s, B, W = sora(0)
	local z0 = gb_chain(s, B, W, function() return gbx(true, L{ explosion = 1 }, nil, { connected = true }) end)
	while s.gfr < 40 do step(s, B, W, gbx(true, L{ explosion = 1 })) end
	local n = play_out(s, B, W, function() return gbx(false, L{ explosion = 1 }) end)
	check.eq(n, (88 - 40) / 2, "ends at 88"); check.near(B.z - z0, -100, 1, "the full root")
	for _ = 1, 10 do step(s, B, W) end
	gb_chain(s, B, W, function() return gbx(false, L{ explosion = 1 }, nil, { connected = true }) end)
	check.eq(s.atk, "a304")
end)

-- ---------------------------------------------------------------- abilities_b task 3: range 27 NO_HIT as i-frames
check.run("ex_iframes", function()
	local s, B, W = sora(0)
	local on = function() return gbx(true, L{ explosion = 1 }) end
	gb_chain(s, B, W, function() return gbx(true, L{ explosion = 1 }, nil, { connected = true }) end)
	check.eq(s.atk, "a315")
	local seen = 0
	while s.mode == "attack" do
		step(s, B, W, on())
		local inside = s.mode == "attack" and s.gfr >= 32 and s.gfr < 64
		check.eq(s.iframes > 0, inside, "iframes at " .. s.gfr)
		if inside then
			seen = seen + 1
			check.eq(Loco.hit(s, { react = 3, ks1 = 100, ks2 = 0, dir = { x = 0, y = 1 } }), false, "refused at " .. s.gfr)
		end
	end
	check.eq(seen, 16, "32 GFR")
end)
check.run("b_iframes_off", function() -- Review Focus 5
	local s, B, W = sora(0)
	gb_chain(s, B, W, function() return gbx(true, L{ explosion = 1 }, nil, { connected = true }) end)
	while s.gfr < 40 do step(s, B, W, gbx(true, L{ explosion = 1 })) end
	check.eq(s.iframes > 0, true)
	step(s, B, W, gbx(false, L{ explosion = 1 }))
	check.eq(s.iframes, 0); check.eq(s.atk, "a315", "the swing goes on")
end)
check.run("ex_iframes_cut", function() -- a swing cut inside the range (a Land, a Reflect ...) keeps nothing
	local s, B, W = sora(0)
	gb_chain(s, B, W, function() return gbx(true, L{ explosion = 1 }, nil, { connected = true }) end)
	while s.gfr < 40 do step(s, B, W, gbx(true, L{ explosion = 1 })) end
	s.mode, s.gfr, s.atk = "idle", 0, nil
	step(s, B, W, gbx(true, L{ explosion = 1 }))
	check.eq(s.iframes, 0)
end)
check.run("nohit_other_motions", function()
	local s, B, W = sora(0)
	step(s, B, W, press(gbx(true, L{ explosion = 1 }, GLOCK(60))))
	check.eq(s.atk, "a300")
	while s.mode == "attack" do
		check.eq(s.iframes, 0)
		step(s, B, W, gbx(true, L{ explosion = 1 }))
	end
end)

-- limit task 7
check.run("limit_k_names", function()
	for id, n in pairs({ [211] = "k400", [212] = "k401", [213] = "k402", [221] = "k410", [227] = "k416", [231] = "k420", [234] = "k423", [241] = "k430",
		[248] = "k437" }) do
		check.eq(Attack.motion_name(id), n); check.eq(Attack.motion_id(n), id)
	end
	check.eq(Attack.motion_id("a303"), 154); check.eq(Attack.motion_name(183), "a332"); check.eq(Attack.motion_id("k403"), 0)
end)

-- ---------------------------------------------------------------- abilities_c task 3: the condition moves in Loco (input.abil_c)
local function gcx(lim, t, off)
	t = t or {}
	t.abil_c, t.limits, t.combo_ctx = not off, lim, t.combo_ctx or { targets = {} }
	if t.connected == nil then t.connected = true end
	return t
end
local function square(lim, t, off) t = gcx(lim, t, off); t.roll_pressed = true; return t end
-- A300, then steps to GFR g of it
local function in_a300(lim, g)
	local s, B, W = sora(0)
	step(s, B, W, press(gcx(lim)))
	check.eq(s.atk, "a300")
	while s.gfr < g do step(s, B, W, gcx(lim)) end
	return s, B, W
end
local function to_window(s, B, W, lim) -- to the step before his combo window
	for _ = 1, 100 do
		if Combo.motion_info(s.atk, s.gfr + 2).allow_combo then return end
		step(s, B, W, gcx(lim))
	end
	error("no combo window in " .. tostring(s.atk))
end
check.run("loco_sq_upper", function()
	local lim = L{ upperslash = 1 }
	local s, B, W = in_a300(lim, 26)
	local z0 = B.z
	step(s, B, W, square(lim))
	check.eq(s.atk, "a310"); check.eq(s.ev.cabil.via, "square"); check.eq(s.ev.pick, 32); check.eq(s.d74, 2); check.eq(s.mode, "attack")
	while s.gfr < 62 do step(s, B, W, gcx(lim)) end
	check.near(B.z - z0, 150, 1, "the root's 150 cm"); play_out(s, B, W, function() return gcx(lim) end)
	check.eq(s.mode, "idle"); check.eq(s.cmd_lock, 8 - Params.physStep.value, "trigger 16 = 8")
end)
-- the wall rebound (motion 41, DATA range 11 from GFR 16, free from 40): it says "has hit" and takes one swing back (EXE), then Square's own way
local function wall(d74, gfr, atk)
	local d = require("fixtures.combat_ref")
	d.motion.wall = { combo_from = 16, frames = 60, free_from = 40 }; d.motion.airwall = { frames = 40, cmdlock = 20 }
	Combo.set_data(d)
	local s, B, W = in_a300(L{ upperslash = 1 }, 12)
	s.connected, s.d74 = false, d74
	if atk then B.y, s.y, s.mode, s.atk, s.arc, s.air = 400, 400, "airattack", atk, { h = 60, apex = 10, base = 400 }, 1; B.w = { on_ground = false, got_dz = 0, req_dz = 0 } end
	check.eq(Loco.wall(s), true)
	local lim = L{ upperslash = 1, finishingleap = 1, horizontalslash = 1 }
	local function none() return gcx(lim, { connected = false }) end
	step(s, B, W, (function() local c = none(); c.connected = nil; return c end)())
	while s.gfr < gfr - 2 do local c = none(); c.connected = nil; step(s, B, W, c) end
	return s, B, W, lim
end
local function wsquare(lim, t) local c = square(lim, t); c.connected = nil; return c end
check.run("loco_sq_wall", function()
	local s, B, W, lim = wall(2, 14); step(s, B, W, wsquare(lim)); check.eq(s.mode, "wall", "GFR 14: not yet")
	s, B, W, lim = wall(2, 16); step(s, B, W, wsquare(lim)); check.eq(s.mode, "attack"); check.eq(s.atk, "a310", "the 2nd swing met the wall: 1 left, no finisher near"); check.eq(s.d74, 2); check.eq(s.ev.cabil.via, "square")
	s, B, W, lim = wall(3, 30); step(s, B, W, wsquare(lim)); check.eq(s.atk, "a316", "the 3rd: 2 left, Finishing Leap's place"); check.eq(s.d74, 3)
	s, B, W, lim = wall(3, 30); step(s, B, W, wsquare(L{ upperslash = 1 })); check.eq(s.atk, "a310", "without it Upper Slash: one swing was taken back")
	s, B, W, lim = wall(3, 44); step(s, B, W, wsquare(lim)); check.eq(s.atk, "a310", "from GFR 40 the free range counts anew first (EXE)"); check.eq(s.d74, 2)
	s, B, W, lim = wall(2, 44); step(s, B, W, wsquare(L{ counterguard = 1 }, { guard_on = true })); check.eq(s.mode, "guard", "none of them on: the Guard, as before")
	s, B, W, lim = wall(2, 20); step(s, B, W, square(lim, nil, true)); check.eq(s.mode, "wall", "the feature off")
end)
check.run("loco_sq_airwall", function() -- motion 43 has no such window
	local s, B, W, lim = wall(2, 20, "a330"); check.eq(s.mode, "airwall"); step(s, B, W, wsquare(lim)); check.eq(s.mode, "airwall")
end)
check.run("loco_sq_off", function()
	local lim = L{ upperslash = 1, finishingleap = 1 }
	local s, B, W = in_a300(lim, 26)
	step(s, B, W, square(lim, { roll_level = 1 }, true)); check.eq(s.atk, "a300", "the feature off: nothing"); check.eq(s.ev.cabil_refused, nil)
	s, B, W = in_a300(L{}, 26)
	step(s, B, W, square(L{}, { roll_level = 1 })); check.eq(s.atk, "a300", "none equipped"); check.eq(s.ev.cabil_refused, nil, "nor a word")
end)
check.run("loco_sq_windows", function()
	local lim = L{ upperslash = 1 }
	local s, B, W = in_a300(lim, 10)
	step(s, B, W, square(lim)); check.eq(s.atk, "a300"); check.eq(s.ev.cabil_refused.why, "nowindow")
	while s.gfr < 26 do step(s, B, W, gcx(lim)) end
	check.eq(s.atk, "a300", "not kept for later")
	step(s, B, W, square(lim, { connected = false })); check.eq(s.atk, "a310", "connected stays for the swing")
	s, B, W = sora(0)
	step(s, B, W, square(lim, { guard_on = true })); check.eq(s.mode, "guard", "standing: the Guard as always"); check.eq(s.ev.cabil_refused, nil)
end)
check.run("loco_sq_form", function() -- his own rows Id 12 / 38 / 40 are not stage C's
	local lim = L{ upperslash = 1 }
	local s, B, W = in_a300(lim, 26)
	s.form = 1
	step(s, B, W, square(lim, { drive_on = true, form_lv = {}, form_limits = { [1] = lim } }))
	check.eq(s.atk ~= "a310", true); check.eq(s.ev.cabil, nil)
end)
local FL = L{ finishingleap = 1, upperslash = 1 }
-- A300, A300's follow-up, then Square at d74 2 = the finisher step
local function leap(t)
	local s, B, W = in_a300(FL, 26)
	step(s, B, W, press(gcx(FL)))
	check.eq(s.d74, 2)
	to_window(s, B, W, FL)
	local z0 = B.z
	step(s, B, W, square(FL, t))
	check.eq(s.atk, "a316"); check.eq(s.ev.pick, 33); check.eq(s.d74, 3)
	return s, B, W, z0
end
check.run("fl_root_y", function()
	local s, B, W, z0 = leap()
	local at, yt, z1 = { [24] = 66.2, [32] = 0, [40] = 38, [64] = 150 }, {}, nil
	while s.mode == "attack" do
		local e = s.ev.rooty
		if e and at[e.gfr] then yt[e.gfr] = B.y; check.near(e.y, at[e.gfr], 0.1, "ev at " .. e.gfr) end
		z1 = B.z
		step(s, B, W, gcx(FL))
	end
	for g, y in pairs(at) do check.near(yt[g] or -1, y, 0.5, "height at " .. g) end
	check.near(z1 - z0, 250, 1, "forward"); check.eq(s.mode, "fall", "150 cm up: Fall"); check.eq(s.gfr < 4, true)
	for _ = 1, 60 do step(s, B, W, gcx(FL)) end
	check.near(B.y, 0, 1e-6, "lands"); check.eq(s.mode, "idle")
end)
check.run("fl_off_mid", function() -- the feature goes off while he is up: an ordinary fall
	local s, B, W = leap()
	while s.gfr < 50 do step(s, B, W, gcx(FL)) end
	step(s, B, W, gcx(FL, nil, true)); step(s, B, W, gcx(FL, nil, true)); check.eq(s.mode, "fall")
end)
check.run("fl_ledge", function()
	local s, B, W = leap()
	W.edgeZ = B.z + 60
	while s.mode == "attack" and s.gfr < 62 do step(s, B, W, gcx(FL)) end
	check.eq(s.mode, "attack", "nothing under him, range 3 holds"); check.eq(B.z > W.edgeZ, true); check.near(B.y, 150, 0.5)
	for _ = 1, 4 do step(s, B, W, gcx(FL)) end
	check.eq(s.mode, "fall")
end)
check.run("fl_ceiling", function()
	local s, B, W = leap()
	local top, hit = 0, false
	while s.mode == "attack" do
		local req = Loco.step(s, gcx(FL), B.w)
		B.w = mover(s, B, req, W)
		if B.y > 40 then B.w.got_dz = B.w.got_dz - (B.y - 40); B.y = 40 end
		hit, top = hit or s.ev.rooty_blocked or false, math.max(top, B.y)
	end
	check.eq(hit, true, "told"); check.eq(top, 40); check.eq(s.mode == "fall" or s.mode == "idle", true)
end)
check.run("fl_iframes", function()
	local s, B, W = leap()
	while s.mode == "attack" do
		check.eq(s.iframes > 0, s.gfr >= 24 and s.gfr < 38, "at " .. s.gfr)
		step(s, B, W, gcx(FL))
	end
end)
check.run("fl_lockturn", function()
	local s, B, W = leap()
	local t
	while s.mode == "attack" do
		step(s, B, W, gcx(FL, { combo_ctx = s.gfr >= 20 and LOCK90() or nil }))
		t = t or s.ev.lockturn
	end
	check.eq(t.gfr, 30); check.near(math.abs(deg(angdiff(t.to, t.from))), 1, 1e-3, "trigger 21 @30 = 1 degree")
end)
local HZ = L{ horizontalslash = 1 }
check.run("loco_sq_horizontal", function() -- airfinish off: its own range 3 / trigger 16 count all the same
	local s, B, W = sora(0)
	jump_to_air(s, B, W); B.y, s.y = 2000, 2000; B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	step(s, B, W, press(gcx(HZ))); check.eq(s.mode, "airattack")
	to_window(s, B, W, HZ)
	step(s, B, W, square(HZ)); check.eq(s.atk, "a342"); check.eq(s.ev.cabil.via, "square"); check.eq(s.mode, "airattack")
	local y16, y42
	while s.mode == "airattack" do
		step(s, B, W, gcx(HZ))
		if s.gfr == 16 then y16 = B.y elseif s.gfr == 42 then y42 = B.y end
	end
	check.near(y42, y16, 0.01, "range 3: 16..44"); check.eq(s.mode, "fall"); check.eq(s.cmd_lock > 0, true, "trigger 16 = 24")
end)
-- the user's wish (D-GC-12): the target stays in the blade's way for both hits; a target already there leaves KH2's own way as it is
check.run("hslash_follow", function()
	local function fly(o)
		local s, B, W = sora(0)
		jump_to_air(s, B, W); B.y, s.y = 2000, 2000; B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
		step(s, B, W, press(gcx(HZ))); to_window(s, B, W, HZ)
		local tz, ty = B.z + (o.d or 90), B.y + (o.up or 70) -- its middle
		local function ctx()
			if o.none then return { targets = {} } end
			local dx, dz = -B.x, tz - B.z
			return { targets = {}, aim = { dx = dx, dz = dz, dist = sqrt(dx * dx + dz * dz), dy = ty - (B.y + 70), radius = 30 } }
		end
		step(s, B, W, square(HZ, { combo_ctx = ctx() })); check.eq(s.atk, "a342")
		local at = {}
		while s.mode == "airattack" do
			ty = ty - (o.fall or 0); tz = tz + (o.walk or 0)
			step(s, B, W, gcx(HZ, { combo_ctx = ctx() }))
			at[s.gfr] = { mid = ty - B.y, d = tz - B.z, y = B.y, z = B.z }
		end
		return at, s
	end
	for why, o in pairs({ falling = { fall = 8 }, below = { up = -150 }, above = { up = 260 }, away = { walk = 8 } }) do
		local at = fly(o)
		for _, g in ipairs({ 20, 40 }) do
			check.eq(at[g].mid > 0 and at[g].mid < 170, true, why .. " @" .. g .. ": height " .. at[g].mid)
			check.eq(at[g].d < 160, true, why .. " @" .. g .. ": distance " .. at[g].d)
		end
	end
	local a, b = fly({}), fly({ up = 900 }) -- in the blade's way / out of reach: the same as each other but for the launch
	check.near(a[42].y, a[16].y, 0.01, "there already: he hangs as in KH2"); check.near(b[42].y, b[16].y, 0.01, "out of reach: left as KH2 has it")
	fly({ none = true })
	-- down to a low one on the floor: the floor does not end the slash before the second hit; with nobody there he lands as in KH2
	local function low(aim)
		local s, B, W = sora(0)
		jump_to_air(s, B, W); B.y, s.y = 60, 60; B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
		s.mode, s.atk, s.gfr, s.arc, s.air = "airattack", "a342", 0, { h = 14, apex = 10, base = 60 }, 0
		local last = 0
		for _ = 1, 40 do
			local a = aim and { dx = 0, dz = 60 - B.z, dist = math.abs(60 - B.z), dy = 5 - (B.y + 70), radius = 30 } or nil
			step(s, B, W, gcx(HZ, { combo_ctx = { targets = {}, aim = a } }))
			if s.mode ~= "airattack" then break end
			last = s.gfr
		end
		return last
	end
	check.eq(low(true) >= 42, true, "the floor waits for the second hit"); low(false)
end)
local CG = L{ counterguard = 1 }
local function blocked(gfr, t) -- the Guard, a block, then the attack at Reflect GFR gfr
	local s, B, W = sora(0)
	step(s, B, W, square(CG, { guard_on = true })); check.eq(s.mode, "guard")
	for _ = 1, 4 do step(s, B, W, gcx(CG)) end
	step(s, B, W, gcx(CG, { block = { seq = 1, dir = { x = 0, y = -1 } } })); check.eq(s.mode, "reflect")
	while s.gfr + 2 < gfr do step(s, B, W, gcx(CG)) end
	local z0 = B.z
	step(s, B, W, press(t or gcx(CG)))
	return s, B, W, z0
end
check.run("loco_cg", function()
	local s, B, W = blocked(38); check.eq(s.mode, "reflect", "38: dropped")
	local z0
	s, B, W, z0 = blocked(40); check.eq(s.atk, "a320"); check.eq(s.ev.cabil.via, "reflect"); check.eq(s.ev.pick, 35)
	while s.mode == "attack" do
		check.eq(s.iframes > 0, s.gfr < 20, "NO_HIT 0..20 at " .. s.gfr)
		step(s, B, W, gcx(CG))
	end
	check.near(B.z - z0, 120, 1, "its root")
	s = blocked(68); check.eq(s.atk, "a320", "late in the Reflect")
	s = blocked(45, gcx(CG, nil, true)); check.eq(s.atk, "a300", "the feature off"); check.eq(blocked(45, gcx(L{})).atk, "a300", "not equipped")
end)
check.run("loco_cg_hold", function() -- no block, no Counterguard
	local s, B, W = sora(0)
	step(s, B, W, square(CG, { guard_on = true }))
	for _ = 1, 40 do step(s, B, W, press(gcx(CG))) if s.atk then break end end
	check.eq(s.atk, "a300")
end)
check.run("loco_cg_flashstep", function() -- a hit blocked late in Flash Step cuts it into Reflect (stage A)
	local lim = L{ counterguard = 1, flashstep = 1 }
	local s, B, W = sora(0)
	step(s, B, W, press(gcx(lim, { abil_a = true, combo_ctx = GLOCK(200) }))); check.eq(s.atk, "a318")
	while s.gfr < 24 do step(s, B, W, gcx(lim, { abil_a = true })) end
	step(s, B, W, gcx(lim, { abil_a = true, block = { seq = 1, dir = { x = 0, y = -1 } } })); check.eq(s.mode, "reflect")
	while s.gfr < 40 do step(s, B, W, gcx(lim, { abil_a = true })) end
	step(s, B, W, press(gcx(lim, { abil_a = true }))); check.eq(s.atk, "a320")
end)
local RT = L{ retaliatingslash = 1 }
local function blow(gfr)
	local s, B, W = sora(0)
	B.y, s.y = 0, 0
	step(s, B, W, gcx(RT, { hit = { react = 11, ks1 = 20, ks2 = 60, dir = { x = 0, z = -1 } } })); check.eq(s.mode, "blow")
	while s.gfr + 2 < gfr do step(s, B, W, gcx(RT)) end
	return s, B, W
end
check.run("loco_ret", function()
	local s, B, W = blow(14); step(s, B, W, square(RT)); check.eq(s.mode, "blow"); check.eq(s.ev.cabil_refused.why, "early")
	s, B, W = blow(18); step(s, B, W, square(RT, { combo_ctx = LOCK90() }))
	check.eq(s.atk, "a321"); check.eq(s.mode, "airattack"); check.eq(s.ev.cabil.via, "blow"); check.eq(s.d74, 1); check.eq(s.adodge_ok, false)
	check.near(math.abs(deg(angdiff(s.yaw, atan2(LOCK90().aim.dx, LOCK90().aim.dz)))), 0, 1e-3, "trigger 21 @0 = 360: faces the lock")
	local y20, y34
	while s.mode == "airattack" and s.gfr < 40 do
		step(s, B, W, gcx(RT))
		if s.gfr == 20 then y20 = B.y elseif s.gfr == 34 then y34 = B.y end
	end
	check.near(y34, y20, 0.01, "range 3: 20..36")
	s, B, W = blow(18); step(s, B, W, square(RT, nil, true)); check.eq(s.mode, "blow", "the feature off")
	local x = square(RT); x.combo_ctx = nil
	s, B, W = blow(18); step(s, B, W, x); check.eq(s.mode, "blow", "no Keyblade out")
end)
-- the user's wish (D-GC-11): from wherever a throw left him, he is at his target for the spin and the slam
check.run("ret_carry", function()
	local function fly(tx, ty, o)
		o = o or {}
		local s, B, W = blow(18)
		local x0 = B.x
		local function ctx()
			local dx, dz = x0 + tx - B.x, (o.tz or 0) - B.z
			if o.walk then dx = dx + o.walk * s.gfr end
			return { targets = {}, aim = not o.none and { dx = dx, dz = dz, dist = math.sqrt(dx * dx + dz * dz), dy = ty - (B.y + 70), radius = 50 } or nil }
		end
		local first = ctx(); step(s, B, W, square(RT, { combo_ctx = first })); check.eq(s.atk, "a321")
		local at, fast, want = {}, 0, not o.none and atan2(first.aim.dx, first.aim.dz)
		while s.mode == "airattack" and s.gfr < 60 do
			local x, y = B.x, B.y
			step(s, B, W, gcx(RT, { combo_ctx = ctx() }))
			fast = math.max(fast, math.sqrt((B.x - x) ^ 2 + (B.y - y) ^ 2))
			at[s.gfr] = { math.abs(ctx().aim and ctx().aim.dx or 0), ty - B.y, s.yaw }
		end
		return at, fast, s, want
	end
	for _, c in ipairs({ { 200, 91 }, { 500, 91 }, { -300, 91 }, { 250, 400 }, { -400, 250 } }) do
		local at, fast, _, want = fly(c[1], c[2])
		local why = c[1] .. " / " .. c[2]
		check.eq(at[10][1] < 200, true, why .. ": near at GFR 10"); check.eq(at[16][1] < 150, true, why .. ": near for the second turn")
		check.eq(math.abs(at[16][2] - 100) < 40 or c[2] == 91, true, why .. ": his height in the spin " .. at[16][2])
		check.eq(at[40] ~= nil and at[40][1] < 150, true, why .. ": there for the slam")
		check.near(math.abs(deg(angdiff(at[2][3], want))), 0, 1, why .. ": faces it, no lock needed")
		check.eq(fast <= 121 * 1.5, true, why .. ": never faster than the step " .. fast)
	end
	local at = fly(200, 91, { walk = 4 }); check.eq(at[40][1] < 170, true, "goes with a target that is pushed away")
	at = fly(900, 91); check.eq(at[16][1] > 400, true, "out of reach: left as KH2 has it")
	fly(0, 91, { none = true }) -- nobody there: no error
	for _, g in ipairs({ 6, 10 }) do -- gone in the middle (Sephiroth's warp): he stays where he is, no slide
		local s, B, W = blow(18)
		local function to() return { targets = {}, aim = { dx = 500 - B.x, dz = -B.z, dist = math.sqrt((500 - B.x) ^ 2 + B.z ^ 2), dy = 21 - B.y, radius = 50 } } end
		step(s, B, W, square(RT, { combo_ctx = to() }))
		while s.gfr < g do step(s, B, W, gcx(RT, { combo_ctx = to() })) end
		local x = B.x
		while s.mode == "airattack" and s.gfr < 48 do step(s, B, W, gcx(RT)) end
		check.eq(math.abs(B.x - x) < 125, true, "gone at GFR " .. g .. ": slides " .. (B.x - x))
	end
end)
check.run("ret_both_pressed", function()
	local s, B, W = blow(20)
	step(s, B, W, square(RT, { aerialrec = true, jump_pressed = true })); check.eq(s.mode, "airrecover"); check.eq(s.ev.cabil, nil)
end)
check.run("loco_mb", function() -- Magnet Burst: the air finisher, held over 16..82, trigger 16 = 32
	local lim = L{ magnetburst = 1 }
	local side = function() return { targets = { { dist = 100, dy = 0, cos = 0.5, h = 0, locked = false } } } end
	local s, B, W = sora(0)
	jump_to_air(s, B, W); B.y, s.y = 2000, 2000; B.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	for i = 1, 3 do
		step(s, B, W, press(gcx(lim, { combo_ctx = side() })))
		if i < 3 then to_window(s, B, W, lim) end
	end
	check.eq(s.atk, "a346"); check.eq(s.ev.cabil.via, "pick"); check.eq(s.ev.pick, 22)
	local y16, y80, n = nil, nil, 0
	while s.mode == "airattack" do
		step(s, B, W, gcx(lim)); n = n + 1
		if s.gfr == 16 then y16 = B.y elseif s.gfr == 80 then y80 = B.y end
	end
	check.near(y80, y16, 0.01, "hangs in the air"); check.eq(n, 45, "90 GFR"); check.eq(s.mode, "fall"); check.eq(s.cmd_lock > 20, true)
end)
