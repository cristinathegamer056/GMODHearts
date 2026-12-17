-- Tests for core/bodyvol.lua (abilities_b task 5 / 6): the body attack volumes of Explosion A315 / Vicinity Break A319 (and the bone
-- track stage C uses). Data: tests/fixtures/bodyvol_ref.lua.
local check = require("lib.check")
local BodyVol = require("kh2sora.core.bodyvol")
local Blade = require("kh2sora.core.blade")
local Rehit = require("kh2sora.core.rehit")
local ref = require("fixtures.bodyvol_ref")
BodyVol.set_data(ref.gen, ref.atkp)

local O = { x = 0, y = 0, z = 0 }
local function at(name, g, pos, yaw) return BodyVol.step(name, g - 1, g, pos or O, yaw or 0) end
local function ids(t)
	local o = {}
	for i, s in ipairs(t) do o[i] = s.win.atkp end
	return table.concat(o, ",")
end
local function box(x0, x1, z0, z1, y0, y1) -- GMod space (z up)
	return { x = x0, y = y0 or -10, z = z0 }, { x = x1, y = y1 or 10, z = z1 }
end

check.run("bv_window_edges", function()
	for g, want in pairs({ [0] = "", [31] = "", [32] = "911", [56] = "911", [57] = "912", [58] = "912", [63] = "912", [64] = "", [65] = "" }) do
		check.eq(ids(at("a315", g)), want, "a315 " .. g) -- start <= g < end (EXE); the Power-0 124 never
	end
	for g, want in pairs({ [14] = "", [19] = "", [20] = "1869", [29] = "1869", [30] = "", [31] = "", [32] = "" }) do
		check.eq(ids(at("a319", g)), want, "a319 " .. g) -- the Power-0 406 (14..32) never
	end
	local s = at("a315", 57)
	check.eq(#s, 1); check.eq(s[1].wi, 202); check.eq(s[1].group, 19); check.eq(s[1].g, 57); check.eq(s[1].win.power, 150)
	check.eq(at("a315", 56)[1].win.index, 201, "the HIT line's win=")
	check.eq(BodyVol.has("a315"), true); check.eq(BodyVol.has("a300"), false); check.eq(BodyVol.has(nil), false)
	check.eq(#at("a300", 20), 0)
end)
check.run("bv_open_end", function()
	BodyVol.set_data({ motion = { x = { win = { { 5, -1, 911, 19 } } } }, shape = ref.gen.shape }, ref.atkp)
	check.eq(#at("x", 4), 0); check.eq(#at("x", 5), 1); check.eq(#at("x", 500), 1)
	BodyVol.set_data(ref.gen, ref.atkp)
end)
check.run("bv_centre", function()
	local s = at("a315", 40)[1]
	check.eq(s.kind, "ellipsoid"); check.eq(s.r, 350); check.eq(s.h, 180)
	check.near(s.c.x, 0, 1e-9); check.near(s.c.y, 120, 1e-9); check.near(s.c.z, 0, 1e-9)
	s = at("a319", 25, { x = 10, y = 5, z = 20 }, 1)[1]
	check.near(s.c.x, 10, 1e-9); check.near(s.c.y, 65, 1e-9); check.near(s.c.z, 20, 1e-9)
	check.eq(s.r, 450); check.eq(s.h, 150)
end)
check.run("bv_track", function()
	local s = at("a320", 20)[1]
	check.eq(s.kind, "sphere"); check.eq(s.r, 400); check.eq(s.h, 400)
	check.near(s.c.y, 113, 1e-9); check.near(s.c.z, 30, 1e-9)
	for _, yaw in ipairs({ math.pi / 2, 2.5 }) do
		local w = Blade.world_point({ x = 0, y = 113, z = 30 }, { x = 7, y = 8, z = 9 }, yaw)
		s = at("a320", 27, { x = 7, y = 8, z = 9 }, yaw)[1]
		check.near(s.c.x, w.x, 1e-9); check.near(s.c.y, w.y, 1e-9); check.near(s.c.z, w.z, 1e-9)
	end
	check.eq(#at("a320", 28), 0)
	BodyVol.set_data({ motion = ref.gen.motion, shape = ref.gen.shape }, ref.atkp) -- a build without the track: no centre, no hit
	check.eq(#at("a320", 20), 0); check.eq(#at("a315", 40), 1)
	BodyVol.set_data(ref.gen, ref.atkp)
end)
check.run("bv_ellipsoid_edges", function() -- Review Focus 1; EXE: (dxz / r)^2 + (dy / h)^2 against 1, no cylinder (that is shape 1)
	local s = { kind = "ellipsoid", c = { x = 0, y = 0, z = 120 }, r = 350, h = 180 }
	local function t(...) return BodyVol.touch(s, box(...)) end
	check.eq(t(340, 360, 0, 130), true); check.eq(t(350, 370, 0, 130), true, "exactly r away at its middle"); check.eq(t(351, 371, 0, 130), false)
	check.eq(t(-10, 10, 301, 400), false); check.eq(t(-10, 10, 300, 400), true, "feet on the top")
	check.eq(t(-10, 10, -100, -61), false); check.eq(t(-10, 10, -100, -60), true)
	check.eq(t(-10, 10, 100, 140), true, "inside"); check.eq(t(-900, 900, -900, 900, -900, 900), true, "around it")
	check.eq(BodyVol.touch(s, box(250, 260, 0, 130, 250, 260)), false, "round, not square: 353 cm off")
	check.eq(t(340, 360, 295, 400), false, "no rim"); check.eq(t(200, 220, 210, 400), true, "90 up: 303 cm wide there")
	check.eq(t(304, 320, 210, 400), false); check.eq(t(302, 320, 210, 400), true)
	check.eq(BodyVol.bound(s), 350)
end)
check.run("bv_sphere_touch", function()
	local s = { kind = "sphere", c = { x = 0, y = 0, z = 0 }, r = 400, h = 400 }
	for _, b in ipairs({ { 390, 410, 0, 72 }, { 401, 410, 0, 72 }, { 300, 310, 300, 310 } }) do
		local mn, mx = box(unpack(b))
		check.eq(BodyVol.touch(s, mn, mx), Blade.sphere_box(s.c, s.r, mn, mx), b[1])
	end
	check.eq(BodyVol.bound(s), 400)
end)
check.run("bv_nodata", function() -- Review Focus 4
	BodyVol.set_data(nil, ref.atkp)
	check.eq(BodyVol.has("a315"), false); check.eq(#BodyVol.step("a315", 30, 60, O, 0), 0)
	BodyVol.set_data(ref.gen, nil)
	check.eq(#at("a315", 40), 0, "no atkp table: no power known, no hit")
	BodyVol.set_data(ref.gen, ref.atkp)
end)
check.run("bv_step_order", function()
	local t = BodyVol.step("a315", 30, 34, O, 0)
	check.eq(#t, 3); check.eq(t[1].g, 32); check.eq(t[2].g, 33); check.eq(t[3].g, 34)
	BodyVol.set_data({ motion = ref.gen.motion, shape = { [19] = { { row = 1, shape = 7, bone = 16384, pos = { 0, 0, 0 }, ph = 0, r = 1, h = 1 } } } }, ref.atkp)
	check.eq(#at("a315", 40), 0, "an unknown shape id is skipped")
	BodyVol.set_data(ref.gen, ref.atkp)
end)

-- ---------------------------------------------------------------- abilities_b task 6: landed hits, as sv_combat.lua's loop does (2 GFR a step)
local function run(name, last, from, mn, mx, book, odd)
	local got = {}
	book = book or Rehit.new()
	for f0 = odd and 1 or 0, last - 1, 2 do
		for _, s in ipairs(f0 + 2 >= from and BodyVol.step(name, f0, f0 + 2, O, 0) or {}) do
			if s.g > from - 1 and BodyVol.touch(s, mn, mx) then
				local row, n = BodyVol.land(book, Rehit.key(1, 1, s.wi), s.g, ref.atkp[s.win.atkp])
				if row then got[#got + 1] = s.win.atkp .. "@" .. s.g .. "#" .. n end
			end
		end
	end
	return table.concat(got, " ")
end
check.run("bv_explosion_five", function() -- Review Focus 2
	local mn, mx = { x = 50, y = -10, z = 0 }, { x = 70, y = 10, z = 72 }
	local want = "911@32#0 911@40#1 911@48#2 911@56#3 912@57#0"
	check.eq(run("a315", 88, 0, mn, mx), want)
	check.eq(run("a315", 88, 0, mn, mx, nil, true), want, "the other step parity")
end)
check.run("bv_explosion_late", function()
	local mn, mx = { x = 50, y = -10, z = 0 }, { x = 70, y = 10, z = 72 }
	check.eq(run("a315", 88, 50, mn, mx), "911@50#0 912@57#0", "50 + 8 = 58 is past the end")
	check.eq(run("a315", 88, 49, mn, mx), "911@49#0 912@57#0", "57 is the next window's")
	check.eq(run("a315", 88, 48, mn, mx), "911@48#0 911@56#1 912@57#0")
	check.eq(run("a315", 88, 65, mn, mx), "")
end)
check.run("bv_vb_once", function()
	check.eq(run("a319", 62, 0, { x = 50, y = -10, z = 0 }, { x = 70, y = 10, z = 72 }), "1869@20#0", "Interval 0")
end)
check.run("bv_once_per_window_c", function()
	check.eq(run("a320", 56, 0, { x = 50, y = -10, z = 0 }, { x = 70, y = 10, z = 72 }), "1581@20#0")
end)
check.run("bv_two_targets", function()
	local a, b = Rehit.new(), Rehit.new()
	local one = run("a315", 88, 0, { x = 50, y = 0, z = 0 }, { x = 70, y = 1, z = 72 }, a)
	check.eq(run("a315", 88, 0, { x = -90, y = 0, z = 0 }, { x = -70, y = 1, z = 72 }, b), one)
	check.eq(select(2, one:gsub("@", "")), 5)
end)
check.run("bv_land_clock", function() -- master3 work's Rehit.land takes the shared clock 5th
	local real, seen = Rehit.land, nil
	Rehit.land = function(...) seen = select(5, ...); return real(...) end
	BodyVol.land(Rehit.new(), "k", 32, ref.atkp[911], 1234)
	Rehit.land = real
	check.eq(seen, 1234)
end)

-- ---------------------------------------------------------------- abilities_c: Finishing Leap, Counterguard, Magnet Burst
local React = require("kh2sora.core.react")
local near, beside = { x = 50, y = -10, z = 0 }, { x = 70, y = 10, z = 72 }
local function far(x) return { x = x, y = -10, z = 0 }, { x = x + 20, y = 10, z = 72 } end

check.run("bv_c_cylinder", function() -- A316's ellipsoid on Sora himself: r 350 cm = 137.8 u
	check.eq(run("a316", 64, 0, near, beside), "854@34#0")
	check.eq(run("a316", 64, 0, near, beside, nil, true), "854@34#0", "the other step parity")
	check.eq(run("a316", 64, 38, near, beside), "", "38 is out")
end)
check.run("bv_c_parry", function()
	for g, want in pairs({ [0] = false, [23] = false, [24] = 80, [37] = 80, [38] = false }) do
		check.eq(BodyVol.parry("a316", g) or false, want, "a316 " .. g)
	end
	check.eq(BodyVol.parry("a320", 0), 80); check.eq(BodyVol.parry("a320", 19), 80); check.eq(BodyVol.parry("a320", 20), nil)
	check.eq(BodyVol.parry("a300", 5), nil); check.eq(BodyVol.parry(nil, 5), nil); check.eq(BodyVol.parry("a346", 30), nil, "406 is Type 2")
end)
check.run("bv_c_deflect", function()
	check.eq(BodyVol.deflect("a346", 19), nil)
	check.eq(BodyVol.deflect("a346", 20)[1].atkp, 406)
	check.eq(BodyVol.deflect("a346", 70), nil)
end)
check.run("bv_c_magnet_near", function() -- the pull, then the inner hit, then the burst: each once
	check.eq(run("a346", 90, 0, near, beside), "1900@16#0 1901@20#0 1903@64#0")
	check.eq(run("a346", 90, 0, near, beside, nil, true), "1900@16#0 1901@20#0 1903@64#0", "the other step parity")
end)
check.run("bv_c_magnet_far", function() -- 750 cm: only the pull reaches; the burst's sphere is 400 cm
	local s = at("a346", 16)[1]
	check.eq(s.win.atkp, 1900); check.eq(s.r, 750); check.eq(s.h, 450); check.eq(s.win.power, 0)
	check.eq(run("a346", 90, 0, far(600)), "1900@16#0")
	check.eq(run("a346", 90, 0, far(760)), "")
end)
check.run("bv_c_pull_plan", function()
	local p = React.plan(ref.atkp[1900])
	check.eq(p.kind, "catch"); check.eq(p.lo, 0); check.eq(p.hi, 0); check.eq(p.swirl, 20)
	check.eq(React.plan(ref.atkp[1901]).kind, "blow"); check.eq(React.plan(ref.atkp[1903]).kind, "blow")
end)
