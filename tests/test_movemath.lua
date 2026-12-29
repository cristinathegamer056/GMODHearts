-- Tests for core/movemath.lua: the pure parts of the Task 12 move glue (axes / yaw between KH2 and GMod, the slope
-- projection, the stick in the user command, the keyboard stick, the 2-GFR step counter).
local check = require("lib.check")
local M = require("kh2sora.core.movemath")
local Stick = require("kh2sora.core.stick")
local Units = require("kh2sora.core.units")

local PI = math.pi

-- KH2 world yaw of a move from the camera's GMod yaw and a stick (what Loco does: cam_yaw + stick.dir)
local function world_dir(cam_deg, sx, sy)
	local s = Stick.read(sx, sy)
	local yaw = M.cam_yaw(cam_deg) + s.dir
	local gx, gy = M.to_gmod({ x = math.sin(yaw), y = 0, z = math.cos(yaw) })
	return gx * Units.KHCM_PER_UNIT, gy * Units.KHCM_PER_UNIT -- a unit KH vector, back to length 1
end

check.run("cam_yaw: GMod yaw 0 -> KH 0, GMod +90 (left) -> KH -pi/2", function()
	check.near(M.cam_yaw(0), 0, 1e-12)
	check.near(M.cam_yaw(90), -PI / 2, 1e-12)
	check.near(M.cam_yaw(-90), PI / 2, 1e-12)
	check.near(math.abs(M.cam_yaw(180)), PI, 1e-12)
end)

check.run("gmod_yaw is the inverse of cam_yaw, in (-180, 180]", function()
	for _, d in ipairs({ 0, 30, 89.5, 179, -179, -45 }) do
		check.near(M.gmod_yaw(M.cam_yaw(d)), d, 1e-9, "deg " .. d)
	end
	check.near(M.gmod_yaw(M.cam_yaw(270)), -90, 1e-9)
	check.near(M.gmod_yaw(PI), 180, 1e-9)
end)

check.run("stick forward moves along the camera's facing", function()
	local gx, gy = world_dir(0, 0, 1)
	check.near(gx, 1, 1e-9)
	check.near(gy, 0, 1e-9)
	gx, gy = world_dir(90, 0, 1)
	check.near(gx, 0, 1e-9)
	check.near(gy, 1, 1e-9)
end)

check.run("stick right moves to the camera's right (GMod: facing +x, right = -y)", function()
	local gx, gy = world_dir(0, 1, 0)
	check.near(gx, 0, 1e-9)
	check.near(gy, -1, 1e-9)
	-- facing +y (yaw 90): right is +x
	gx, gy = world_dir(90, 1, 0)
	check.near(gx, 1, 1e-9)
	check.near(gy, 0, 1e-9)
	-- stick left, facing +x: +y
	gx, gy = world_dir(0, -1, 0)
	check.near(gx, 0, 1e-9)
	check.near(gy, 1, 1e-9)
end)

check.run("to_gmod / from_gmod: KH cm <-> units, axes, round trip", function()
	local gx, gy, gz = M.to_gmod({ x = 2.54, y = 25.4, z = 254 })
	check.near(gx, 100, 1e-9)
	check.near(gy, -1, 1e-9)
	check.near(gz, 10, 1e-9)
	local v = M.from_gmod(gx, gy, gz)
	check.near(v.x, 2.54, 1e-9)
	check.near(v.y, 25.4, 1e-9)
	check.near(v.z, 254, 1e-9)
	check.near(Units.KHCM_PER_UNIT, 2.54, 1e-12) -- the conversion is units.lua's
end)

check.run("on_floor: flat floor keeps the move", function()
	local x, y, z = M.on_floor(3, 4, 0, 0, 1)
	check.near(x, 3, 1e-12)
	check.near(y, 4, 1e-12)
	check.near(z, 0, 1e-12)
end)

check.run("on_floor: up a 30 deg slope keeps the 3D length, horizontal = len x cos", function()
	local a = math.rad(30)
	-- floor rising toward +x: normal (-sin a, 0, cos a)
	local x, y, z = M.on_floor(10, 0, -math.sin(a), 0, math.cos(a))
	check.near(math.sqrt(x * x + y * y + z * z), 10, 1e-9)
	check.near(x, 10 * math.cos(a), 1e-9)
	check.near(z, 10 * math.sin(a), 1e-9)
	check.near(y, 0, 1e-12)
	-- going down the same slope (toward -x): z < 0, same length
	x, y, z = M.on_floor(-10, 0, -math.sin(a), 0, math.cos(a))
	check.near(math.sqrt(x * x + y * y + z * z), 10, 1e-9)
	check.near(z, -10 * math.sin(a), 1e-9)
end)

check.run("on_floor: across a slope (along its contour) is level and unchanged", function()
	local a = math.rad(30)
	local x, y, z = M.on_floor(0, 7, -math.sin(a), 0, math.cos(a))
	check.near(x, 0, 1e-12)
	check.near(y, 7, 1e-12)
	check.near(z, 0, 1e-12)
end)

check.run("on_floor: zero move and bad normals give the level move", function()
	local x, y, z = M.on_floor(0, 0, 0.3, 0, 0.95)
	check.eq(x, 0)
	check.eq(y, 0)
	check.eq(z, 0)
	x, y, z = M.on_floor(5, 0, 1, 0, 0) -- a wall, not a floor
	check.eq(x, 5)
	check.eq(z, 0)
	x, y, z = M.on_floor(5, 0, 0, 0, -1) -- a ceiling
	check.eq(x, 5)
	check.eq(z, 0)
end)

check.run("encode_stick / decode_stick: -1..1 x 10000, clamped, forward = y, side = x", function()
	local f, s = M.encode_stick(0.25, -1)
	check.eq(f, -10000)
	check.eq(s, 2500)
	local x, y = M.decode_stick(f, s)
	check.near(x, 0.25, 1e-12)
	check.near(y, -1, 1e-12)
	x, y = M.decode_stick(50000, -50000) -- clamped
	check.eq(x, -1)
	check.eq(y, 1)
	x, y = M.decode_stick(nil, 0 / 0) -- garbage = 0
	check.eq(x, 0)
	check.eq(y, 0)
end)

check.run("keyboard_stick: digital axes, walk = 0.5 tilt", function()
	local x, y = M.keyboard_stick(true, false, false, false, false)
	check.eq(x, 0)
	check.eq(y, 1)
	x, y = M.keyboard_stick(true, false, false, true, false)
	check.eq(x, 1)
	check.eq(y, 1)
	x, y = M.keyboard_stick(true, true, true, true, false) -- opposite keys cancel
	check.eq(x, 0)
	check.eq(y, 0)
	x, y = M.keyboard_stick(true, false, false, false, true)
	check.eq(y, 0.5)
	local s = Stick.read(M.keyboard_stick(true, false, false, false, true))
	check.eq(s.walk, true)
	s = Stick.read(M.keyboard_stick(true, false, false, false, false))
	check.eq(s.run, true)
	s = Stick.read(M.keyboard_stick(false, true, true, false, true)) -- diagonal walk stays walk
	check.eq(s.walk, true)
end)

check.run("take_steps: one physics step per 2 GFR, odd GFR kept", function()
	local n, rest = M.take_steps(0, 1, 2)
	check.eq(n, 0)
	check.eq(rest, 1)
	n, rest = M.take_steps(rest, 1, 2)
	check.eq(n, 1)
	check.eq(rest, 0)
	n, rest = M.take_steps(1, 4, 2)
	check.eq(n, 2)
	check.eq(rest, 1)
end)

check.run("clock_split / clock_join: GFR leftover and frac share one float", function()
	local rest, frac = M.clock_split(1.25)
	check.eq(rest, 1)
	check.near(frac, 0.25, 1e-12)
	check.near(M.clock_join(1, 0.25), 1.25, 1e-12)
	rest, frac = M.clock_split(-3) -- garbage -> 0
	check.eq(rest, 0)
	check.eq(frac, 0)
	rest, frac = M.clock_split(7.5) -- clamped to below 2 GFR
	check.eq(rest, 1)
	check.near(frac, 0.5, 1e-12)
end)

check.run("collision glue numbers live in Params, unchanged (decision 0003)", function()
	local Params = require("kh2sora.core.params")
	check.eq(Params.moveFloorNz.value, 0.7)
	check.eq(Params.moveLandProbe.value, 0.25)
	check.eq(Params.moveGroundProbe.value, 2)
	check.eq(Params.moveSnapExtra.value, 2)
	check.eq(Params.walkTilt.value, 0.5)
	check.eq(M.WALK_TILT, 0.5)
	for _, n in ipairs({ "moveFloorNz", "moveLandProbe", "moveGroundProbe", "moveSnapExtra", "walkTilt" }) do
		check.eq(Params[n].src, "GUESS", n)
	end
	-- KH2's own numbers, documented, unused by the mover
	check.eq(Params.kh2StepUp.value, 25)
	check.eq(Params.kh2SnapDown.value, 24)
	check.eq(Params.kh2BgRadius.value, 90)
	check.eq(Params.kh2StepUp.src:match(check.EXE) ~= nil, true)
	check.eq(Params.kh2BgRadius.src:match("^DATA ") ~= nil, true)
end)

check.run("wrap: movemath, Loco and FieldCam agree, the -PI boundary included", function()
	local Loco = require("kh2sora.core.loco")
	local FieldCam = require("kh2sora.core.fieldcam")
	for _, a in ipairs({ 0, 1, -1, PI, -PI, 3 * PI, -3 * PI, PI + 1e-9, -PI - 1e-9, 2 * PI, -2 * PI, 7.5, -7.5 }) do
		check.eq(M.wrap(a), Loco.wrap(a), "Loco " .. a)
		check.eq(M.wrap(a), FieldCam.wrap(a), "FieldCam " .. a)
	end
	check.eq(M.wrap(-PI), -PI)
	check.eq(M.wrap(PI), PI)
	-- cam_yaw keeps working across the boundary
	check.eq(math.abs(M.cam_yaw(180)), PI)
	check.near(M.gmod_yaw(M.cam_yaw(180)), 180, 1e-9)
end)

check.run("press_frame: C4 a press at the tick's start is read on the next frame after the last step", function()
	check.eq(M.press_frame(0, 0), 1, "on the step's own time: the frame after it")
	check.eq(M.press_frame(0, 0.3), 1)
	check.eq(M.press_frame(1, 0), 1, "exactly on frame 1")
	check.eq(M.press_frame(1, 0.09), 2)
	check.eq(M.press_frame(1, 0.99), 2)
end)

check.run("overlap_skips: a hull that starts inside an actor, or (propoverlap on) a physics prop, ignores it", function()
	-- row 27 (actors) and its Reflect-fix extension to props: never the world or a plain brush entity
	check.eq(M.overlap_skips("actor", false), true)
	check.eq(M.overlap_skips("actor", true), true)
	check.eq(M.overlap_skips("physics", true), true, "a blocked thrown crate left overlapping Sora")
	check.eq(M.overlap_skips("physics", false), false, "propoverlap 0: the old rule")
	check.eq(M.overlap_skips("door", true), true, "a door that swung into him (a player's film, 2026-12-28)"); check.eq(M.overlap_skips("door", false), false)
	check.eq(M.overlap_skips("world", true), false)
	check.eq(M.overlap_skips("other", true), false)
	check.eq(M.overlap_skips(nil, true), false)
end)

check.run("prop_kind: only free physics props count (both realms: class + movetype), never doors / brushes / vehicles", function()
	-- review-reflect C1 / I1: GetPhysicsObject is NULL on a client, and on the server nearly every solid has one
	check.eq(M.prop_kind("prop_physics", true, false), "physics")
	check.eq(M.prop_kind("prop_physics_multiplayer", true, false), "physics")
	check.eq(M.prop_kind("prop_physics_override", true, false), "physics")
	check.eq(M.prop_kind("prop_physics_respawnable", true, false), "physics")
	check.eq(M.prop_kind("func_physbox", true, false), "physics")
	check.eq(M.prop_kind("func_physbox_multiplayer", true, false), "physics")
	check.eq(M.prop_kind("prop_physics", false, false), "other", "not moving by physics (e.g. parented): solid")
	check.eq(M.prop_kind("prop_vehicle_jeep", true, true), "other")
	check.eq(M.prop_kind("prop_physics", true, true), "other", "a vehicle")
	for _, c in ipairs({ "prop_dynamic", "func_door", "func_brush",
		"func_movelinear", "func_tracktrain", "func_breakable", "prop_ragdoll", "gmod_button" }) do
		check.eq(M.prop_kind(c, true, false), "other", c)
	end
	for _, c in ipairs({ "prop_door_rotating", "func_door_rotating" }) do check.eq(M.prop_kind(c, false, false), "door"); check.eq(M.prop_kind(c, true, false), "door") end
	check.eq(M.prop_kind(nil, true, false), "other")
end)

-- P2 (kh2sora_feature_actorpush): KH2's actor push-out. Two push bodies (ellipsoids: radius r across, half-height h
-- up; Sora's = P_EX100 collision row 1, shape 0) overlap when the centre distance scaled by (r sum, h sum, r sum) is
-- under 1 (EXE); the push is the horizontal part only, to the ellipse's edge at that height, times
-- (r sum + 5 cm) / r sum (EXE = 5.0).
check.run("push_pen: KH2's ellipsoid push-out (EXE overlap, EXE depth), horizontal only", function()
	check.eq(M.push_pen(31, 0, 0, 30, 40, 2), nil, "apart")
	check.eq(M.push_pen(10, 0, 40, 30, 40, 2), nil, "above: the scaled distance reaches 1")
	local px, py = M.push_pen(20, 0, 0, 30, 40, 2)
	check.near(px, (30 - 20) * 32 / 30, 1e-9, "same height: the overlap x (r sum + margin) / r sum, toward B")
	check.near(py, 0, 1e-12)
	px, py = M.push_pen(0, -20, 0, 30, 40, 2)
	check.near(px, 0, 1e-12)
	check.near(py, -(30 - 20) * 32 / 30, 1e-9, "the direction is A -> B")
	-- a height offset shrinks the ellipse at that height: edge = r sum x sqrt(1 - (dz / h sum)^2)
	px, py = M.push_pen(12, 0, 24, 30, 40, 2)
	check.near(px, (30 * 0.8 - 12) * 32 / 30, 1e-9)
	-- diagonal: the same depth along the centre line
	px, py = M.push_pen(12, 16, 0, 30, 40, 2)
	local d = (30 - 20) * 32 / 30
	check.near(px, d * 0.6, 1e-9)
	check.near(py, d * 0.8, 1e-9)
	-- the same centre: KH2 pushes along its +x (GMod -y) by the whole r sum + margin
	px, py = M.push_pen(0, 0, 5, 30, 40, 2)
	check.near(px, 0, 1e-12)
	check.near(py, -32, 1e-9)
end)

check.run("push_split: the depth is shared by weight (EXE); weight 0 = immovable", function()
	local fa, fb = M.push_split(100, 100)
	check.near(fa, 0.5, 1e-12, "Sora (100) vs a 100 Heartless: half each")
	check.near(fb, 0.5, 1e-12)
	fa, fb = M.push_split(100, 50)
	check.near(fa, 50 / 150, 1e-12, "the lighter one (Donald 50) gives more: A moves pen x wB / (wA + wB)")
	check.near(fb, 100 / 150, 1e-12)
	fa, fb = M.push_split(100, 0)
	check.eq(fa, 1, "B immovable: A takes it all")
	check.eq(fb, 0)
	fa, fb = M.push_split(0, 100)
	check.eq(fa, 0)
	check.eq(fb, 1)
	local cancel
	fa, fb, cancel = M.push_split(0, 0)
	check.eq(fa, 0)
	check.eq(fb, 0)
	check.eq(cancel, true, "both immovable: KH2 drops the push gathered so far")
end)

-- npchead work: the numbers of mp-landmain 2026-12-15: a citizen of 72 u on the floor at -148, the shadow at -75.46
check.run("shadow_rise", function()
	local S, MX = 8, 40
	local function r(feet, o, jl, ox, oy) return M.shadow_rise(o - feet, jl or 0, feet, feet + 72, -148, -76, ox or 32, oy or 32, S, MX) end
	for _, f in ipairs({ -79.8, -84.2, -88.7, -90.6, -93.2 }) do check.eq(r(f, -75.46), true, "feet " .. f) end
	check.eq(r(-88, -82), true, "part of the way"); check.eq(r(-88.7, -75.7, 0.07), true); check.eq(r(-88, -75.5, 3, 20, 5), true)
	check.eq(r(-86.3, -71.3), true, "the shadow bounces up to 4.7 u over the top (npchead_mp 2026-12-15)"); check.eq(r(-88, -60), false, "past the top: a teleport"); check.eq(r(-130, -76), true, "far, but inside its box"); check.eq(r(-130, -76, 12), false, "far and across")
	check.eq(r(-88, -75.5, 41), false, "sideways too"); check.eq(r(-70, -75), false, "above it: nothing to keep him out of")
	check.eq(r(-88, -75.5, 0, -9, 32), false, "beside it")
	-- from below: a player jumps up into somebody over him (the box -148..-76, his head at -140)
	check.eq(M.shadow_rise(-8, 0, -212, -140, -148, -76, 32, 32, S, MX), true); check.eq(M.shadow_rise(-20, 0, -212, -140, -148, -76, 32, 32, S, MX), false)
	check.eq(M.shadow_rise(0, 0, -88, -16, -148, -76, 32, 32, S, MX), false, "no height")
	-- a very big body (160 x 160 x 200 from the floor): he sinks far below its top before he is out at the side
	local function b(feet, o, jl, ox) return M.shadow_rise(o - feet, jl or 0, feet, feet + 72, -148, 52, ox or 60, 90, S, MX) end
	for _, f in ipairs({ 5, -20, -60, -110, -147 }) do check.eq(b(f, 52.5), true, "big, feet " .. f) end
	check.eq(b(-110, 52.5, 3), true, "the shadow lags a little"); check.eq(b(-110, 52.5, 20), false, "far up AND across: a teleport")
	check.eq(b(-110, 60), false, "over its top"); check.eq(b(-110, 52.5, 0, -9), false, "beside it"); check.eq(b(55, 100), false, "above it")
	check.eq(b(20, 51, 20), true, "up to 40 u the overlap rule as before")
end)
