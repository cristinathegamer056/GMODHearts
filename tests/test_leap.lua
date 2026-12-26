-- core/leap.lua and the modes leap / leapon of core/loco.lua: KH2's "Jump" and "Jump on" at the tram. A made-up tram; the heights, times and speeds are the script's.
local check = require("lib.check")
local Leap = require("kh2sora.core.leap")
local Loco = require("kh2sora.core.loco")
local Pack = require("kh2sora.core.loco_pack")
local AnimPick = require("kh2sora.core.animpick")
local Params = require("kh2sora.core.params")
local CM = 1 / 2.54

local T = { react = { { 1, 140, 0, 40, 50, 60 }, { 1, -300, 0, 40, 50, 60 }, { 2, 60, 0, 126, 80, 24 }, { 2, -220, 0, 126, 80, 24 } }, aim = { -80, 0 }, lo = { -230, -50, -4 }, hi = { 70, 50, 156 } }
local function pose(x, y, yaw) local a = math.rad(yaw or 0) return { x, y, 4, yaw = yaw or 0, c = math.cos(a), s = math.sin(a) } end
local function beside(p, ahead, left, up) return p[1] + p.c * ahead - p.s * left, p[2] + p.s * ahead + p.c * left, up or 0 end

check.run("where: the first at both ends on the ground, the second only from the air, the second first; whichever way the tram looks", function()
	for yaw = 0, 330, 30 do
		local p = pose(500, -200, yaw)
		local function at(...) return Leap.offer(T, p, beside(p, ...)) end
		check.eq(at(140, 0), 1) check.eq(at(-300, 0), 1) check.eq(at(140, 60), 1) check.eq(at(140, 70), nil) check.eq(at(-80, 0), nil) check.eq(at(-80, 60), nil)
		check.eq(at(100, 0, 0), 1) check.eq(at(100, 0, 80), 2) check.eq(at(60, 90, 90), 2, "beside it, out of a jump") check.eq(at(60, 0, 160), nil, "on its roof")
	end
end)

check.run("the way: to its middle; faster behind one that drives away", function()
	local p, back = pose(500, -200, 90), pose(500, -201, 90)
	local x, y = beside(p, 160, 0)
	local g = Leap.go(T, p, back, x, y, 1)
	check.near(g.x, 0, 1e-9) check.near(g.y, -1, 1e-9) check.eq(g.speed, 10) check.eq(g.kind, 1)
	x, y = beside(p, -330, 0)
	g = Leap.go(T, p, back, x, y, 1) check.near(g.y, 1, 1e-9) check.eq(g.speed, 20) check.eq(Leap.go(T, p, back, x, y, 2).speed, 20)
	check.eq(Leap.go(T, p, p, x, y, 1).speed, 10, "it stands")
	x, y = beside(p, 60, 0)
	check.near(Leap.go(T, p, back, x, y, 2).speed, 140 / CM / math.sqrt(2 * 220 / Params.gravity.value), 1e-6)
	x, y = beside(p, -80, 0) g = Leap.go(T, p, p, x, y, 2) check.near(g.x * g.x + g.y * g.y, 1, 1e-9, "right in its middle")
end)

check.run("a table of an older build, or a damaged one, offers nothing", function()
	check.eq(Leap.check(T), true) check.eq(Leap.check({}), false)
	for _, r in ipairs({ { 3, 0, 0, 0, 1, 1 }, { 1, 0, 0, 0, 0, 1 }, { 1, 0, 0 / 0, 0, 1, 1 }, { 1 }, 7 }) do check.eq(Leap.check({ react = { r }, aim = { 0, 0 } }), false) end
	check.eq(Leap.check({ react = T.react, aim = { 0 } }), false) check.eq(Leap.check({ react = {}, aim = { 0, 0 } }), false)
end)

-- ---------------------------------------------------------------- the modes. A flat floor at 0, a ceiling | nil ; packed and unpacked each step, as the game keeps the state
local function sim(o)
	o = o or {}
	local S = { s = Loco.new(o.yaw or 0), h = 0, x = 0, z = 0, w = { on_ground = true, got_dz = 0, req_dz = 0 }, log = {} }
	function S.step(input)
		input = input or {}
		S.s = Pack.unpack(Pack.pack(S.s))
		local r = Loco.step(S.s, input, S.w)
		local to = S.h + r.move.y
		if not r.air then to = 0 end
		to = math.max(0, math.min(to, o.ceiling or 1e9))
		S.w = { on_ground = to <= 0, got_dz = to - S.h, req_dz = r.move.y }
		S.h, S.x, S.z, S.req = to, S.x + r.move.x, S.z + r.move.z, r
		return S.s
	end
	return S
end
local JUMP = { kind = 1, x = 0, z = -1, speed = 10 }
local ON = { kind = 2, x = 1, z = 0, speed = 12 }
local STICK = require("kh2sora.core.stick").read(0, 1)

check.run("Jump: he turns to it while his feet are on the ground, rises from GFR 4 as every jump, 220 cm; 5 GFR before the top he falls as always and lands", function()
	for _, clock in ipairs({ false, true }) do
		local S = sim()
		S.step({ kh2clock = clock })
		local s = S.step({ leap = JUMP, kh2clock = clock })
		check.eq(s.mode, "leap") check.eq(s.ev.leap, 1) check.eq(S.req.anim, "leap") check.eq(S.h, 0)
		s = S.step({ kh2clock = clock }) check.eq(S.h, 0) check.near(math.cos(s.yaw), -1, 1e-6, "looks where he will jump")
		s = S.step({ kh2clock = clock }) check.eq(s.ev.launch, true) check.eq(S.h > 0, true)
		local top, n, fell = 0, 0, nil
		repeat
			s = S.step({ kh2clock = clock, attack_pressed = true, jump_pressed = true })
			n, top = n + 1, math.max(top, S.h)
			if s.mode ~= "leap" and not fell then fell = n check.eq(s.mode, "fall") check.eq(s.gfr, 0) end
			if fell then break end
		until n > 60
		check.near(2 + n * 2, math.sqrt(2 * 220 / Params.gravity.value) - 5, 2.5)
		repeat s = S.step({ kh2clock = clock }) n, top = n + 1, math.max(top, S.h) until s.mode == "land" or n > 90
		check.eq(s.mode, "land") check.near(top, 220, 0.6)
		local k = Params.airBrake.value
		check.near(S.x, 0, 1e-6) check.eq(-S.z > 20 * k * (1 - k ^ 16) / (1 - k), true, "the air slows him: " .. S.z) check.eq(-S.z < 10 * 66, true)
	end
end)

check.run("in it the stick works from GFR 8, nothing else does", function()
	local S, F = sim(), sim()
	S.step() F.step() S.step({ leap = JUMP }) F.step({ leap = JUMP })
	for i = 1, 3 do S.step({ stick = STICK }) F.step({}) check.near(S.z, F.z, 1e-9, "step " .. i) end
	for _ = 1, 6 do S.step({ stick = STICK }) F.step({}) end
	check.eq(S.z > F.z + 5, true) check.near(S.h, F.h, 1e-9)
end)

check.run("Jump on out of the first: from GFR 8, a new jump of 300 cm at once, no stick; it lands on what is there", function()
	local S = sim() S.step() S.step({ leap = JUMP })
	for _ = 1, 2 do check.eq(S.step({ leap = ON }).mode, "leap") end
	local s for _ = 1, 9 do s = S.step() end
	local from = S.h
	s = S.step({ leap = ON }) check.eq(s.mode, "leapon") check.eq(s.ev.leap, 2) check.eq(S.h > from, true, "at once") check.near(s.yaw, math.pi / 2, 1e-6)
	local top, n, x, was = S.h, 0, S.x, s.vel.x
	s = S.step({ stick = STICK }) check.near(s.vel.x, was * Params.airBrake.value, 1e-9) check.eq(s.vel.z, 0) x = S.x
	repeat s = S.step() n, top = n + 1, math.max(top, S.h) until s.mode ~= "leapon" or n > 60
	check.eq(s.mode, "fall")
	repeat s = S.step() n, top = n + 1, math.max(top, S.h) until s.mode == "land" or n > 120
	check.near(top - from, 300, 0.6) check.eq(S.x > x, true)
end)

check.run("Jump on out of an ordinary jump once that one is free, never twice from the ground, and not in it again", function()
	local S = sim() S.step()
	S.step({ jump_pressed = true, jump_down = true })
	check.eq(S.step({ jump_down = true, leap = JUMP }).mode, "jump")
	for _ = 1, 8 do S.step({ jump_down = true }) end
	check.eq(S.step({ leap = JUMP, jump_down = true }).mode, "jump", "the first only from the ground")
	check.eq(S.step({ leap = ON, jump_down = true }).mode, "leapon") check.eq(S.step({ leap = ON }).ev.leap, nil)
end)

check.run("who may not: hurt, in the Drive scene, his commands locked, Anti Form; a form may", function()
	local function try(f, extra)
		local S = sim() S.step() f(S.s)
		local input = extra or {} input.leap = JUMP
		return S.step(input).mode
	end
	check.eq(try(function() end), "leap")
	check.eq(try(function(s) Loco.hit(s, { react = 3, ks1 = 10, ks2 = 0, dir = { x = 0, z = 1 } }) end) ~= "leap", true)
	check.eq(try(function(s) s.cmd_lock = 20 end), "idle")
	check.eq(try(function(s) s.form = 1 end, { drive_on = true, drive = { seq = 0 } }), "leap") check.eq(try(function(s) s.form = 6 end, { drive_on = true, drive = { seq = 0 } }) ~= "leap", true)
end)

check.run("a blow ends it, on the ground and in the air; a bridge too low: he falls from there", function()
	local HIT = { react = 3, ks1 = 10, ks2 = 0, dir = { x = 0, z = 1 } }
	local S = sim() S.step() S.step({ leap = JUMP }) check.eq(S.step({ hit = HIT }).mode, "flinch")
	S = sim() S.step() S.step({ leap = JUMP }) for _ = 1, 5 do S.step() end check.eq(S.step({ hit = HIT }).mode, "airflinch")
	S = sim({ ceiling = 60 }) S.step() S.step({ leap = JUMP })
	local n, s = 0, nil
	repeat s = S.step() n = n + 1 until s.mode ~= "leap" or n > 40
	check.eq(s.mode, "fall") repeat s = S.step() n = n + 1 until s.mode == "land" or n > 60 check.eq(n < 30, true, "not held under it: " .. n)
end)

check.run("he is in the air in it, for all who ask; no Drive in it", function()
	local S = sim() S.step() S.step({ leap = JUMP }) check.eq(Loco.in_air(S.s) or false, false)
	for _ = 1, 4 do S.step() end check.eq(Loco.in_air(S.s), true) check.eq(Loco.drive_state(S.s).free or false, false) check.eq(Loco.drive_state(S.s).grounded, false)
end)

check.run("the motions: a cut in, the loops KH2's; the fall after them as after a jump; a model without them plays the jump", function()
	check.eq(AnimPick.length("leap"), 26) check.eq(AnimPick.loop("leap"), 8) check.eq(AnimPick.length("leapon"), 24) check.eq(AnimPick.loop("leapon"), 12)
	for _, m in ipairs({ "leap", "leapon" }) do
		check.eq((AnimPick.fade("run", m)), 0) check.eq((AnimPick.fade(m, "fall")), Params.blendLoop.value) check.eq(AnimPick.alias(m, function(n) return n == "jump" end), "jump")
		check.eq(Pack.mode_name(Pack.mode_id(m)), m)
	end
	check.eq((AnimPick.fade("leap", "leapon")), 0)
end)
