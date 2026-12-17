-- KH2's ledge grab (user 2026-12-16): core/ledge.lua and Loco's modes hang / climb
local check = require("lib.check")
local Ledge = require("kh2sora.core.ledge")
local Loco = require("kh2sora.core.loco")
local Stick = require("kh2sora.core.stick")
local Pack = require("kh2sora.core.loco_pack")
local AnimPick = require("kh2sora.core.animpick")
local root = {}
for k, v in pairs(require("fixtures.root_ref")) do root[k] = v end
root.climb = { y = {}, z = {} } -- made up: straight to KH2's totals, up 200 and forward 110 cm in 30 GFR
for g = 0, 30 do root.climb.y[g], root.climb.z[g] = 200 * g / 30, 110 * g / 30 end
local bare = require("fixtures.root_ref")

local UP, DOWN = Stick.read(0, 1), Stick.read(0, -1)
-- a wall at z = 100 whose top is at height top; the floor at 0. The glue's part: an edge in reach -> where he goes
local function new(top, opts)
	Loco.set_root((opts and opts.bare) and bare or root)
	local D = { s = Loco.new(0), B = { x = 0, y = 0, z = 0 }, w = nil, on = true, wall = true }
	function D.step(t)
		local inp = { ledge = D.on }
		for k, v in pairs(t or {}) do inp[k] = v end
		if D.w then
			D.w.ledge = nil
			local hanging = D.s.mode == "hang"
			local fits = Ledge.fits({ top = top - D.B.y, dist = 100 - D.B.z, floor = D.B.y })
			if D.wall and (hanging or Ledge.due(D.s) and fits) then
				D.w.ledge = { move = { x = 0, y = top - 150 - D.B.y, z = 100 - 90 - D.B.z }, yaw = 0 }
			end
		end
		local req = Loco.step(D.s, inp, D.w)
		local y0 = D.B.y
		local f = D.B.z + req.move.z >= 100 and top or 0
		local y, gnd = y0 + req.move.y, false
		D.B.x, D.B.z = D.B.x + req.move.x, D.B.z + req.move.z
		if not req.air then y, gnd = f, true elseif y <= f then y, gnd = f, true end
		D.B.y = y
		D.w = { on_ground = gnd, got_dz = y - y0, req_dz = req.air and req.move.y or 0 }
		return req
	end
	function D.run(n, t) for _ = 1, n do D.step(t) end end
	function D.till(mode, t, max)
		for i = 1, max or 200 do
			D.step(t)
			if D.s.mode == mode then return i end
		end
		error("never " .. mode .. ", is " .. D.s.mode)
	end
	D.run(3)
	return D
end
local function jump(D) D.step({ jump_pressed = true, jump_down = true }) end

check.run("ledge_fits", function()
	local function f(top, dist, floor) local ok, why = Ledge.fits({ top = top, dist = dist, floor = floor }); return ok and "ok" or why end
	check.eq(f(180, 50), "ok"); check.eq(f(181, 50), "high"); check.eq(f(90, 50), "ok"); check.eq(f(89, 50), "low")
	check.eq(f(150, 110), "ok"); check.eq(f(150, 111), "far")
	check.eq(f(150, 50, 60), "ok"); check.eq(f(150, 50, 59), "floor")
	check.eq(Ledge.up(UP), true); check.eq(Ledge.up(DOWN), false); check.eq(Ledge.up(Stick.read(1, 0)), false); check.eq(Ledge.up(nil), false)
end)

check.run("ledge_grab_and_hold", function()
	local D = new(300)
	jump(D)
	D.till("hang", { jump_down = true })
	check.eq(D.s.ev.hang_start, true)
	check.eq(D.s.air == 0, true); check.eq(D.s.yaw, 0)
	check.near(D.B.y, 150, 1e-6, "the edge at his hands"); check.near(D.B.z, 10, 1e-6, "his radius from the wall")
	D.run(200)
	check.eq(D.s.mode, "hang"); check.near(D.B.y, 150, 1e-6); check.near(D.B.z, 10, 1e-6)
	D.run(20, { attack_pressed = true, roll_pressed = true, stick = DOWN })
	check.eq(D.s.mode, "hang", "no other command, stick down holds on")
end)

check.run("ledge_after_the_apex_only", function()
	local D = new(300)
	jump(D)
	local apex
	while D.s.mode ~= "hang" do
		apex = D.s.arc.apex
		local a = D.s.air
		D.step({ jump_down = true })
		if D.s.mode == "hang" then check.eq(a > apex + 6, true, "airtime " .. a) end
	end
end)

check.run("ledge_climb", function()
	local D = new(300)
	jump(D); D.till("hang", { jump_down = true })
	D.step({ stick = UP })
	check.eq(D.s.mode, "climb"); check.eq(D.s.gfr, 0); check.eq(D.s.ev.climb_start, true)
	local n = D.till("fall", { stick = DOWN }) -- the climb goes through whatever the stick does
	check.eq(n, 15, "30 GFR")
	check.near(D.B.y, 350, 1e-6, "up 200"); check.near(D.B.z, 120, 1e-6, "forward 110")
	D.till("land")
	check.near(D.B.y, 300, 1e-6, "on top"); check.eq(D.s.hang_off or false, true)
	D.run(20)
	check.eq(D.s.hang_off or false, false, "may grab again after the floor")
end)

check.run("ledge_drop", function()
	local D = new(300)
	jump(D); D.till("hang", { jump_down = true })
	D.run(6); check.eq(D.s.gfr, 12)
	D.step({ jump_pressed = true }); check.eq(D.s.mode, "hang", "not before GFR 16")
	D.step(); D.step({ jump_pressed = true })
	check.eq(D.s.mode, "fall"); check.eq(D.s.ev.hang_end, "jump")
	local y = D.B.y
	D.step(); check.eq(D.B.y <= y and D.B.y > y - 5, true, "from rest")
	D.till("land"); check.near(D.B.y, 0, 1e-6, "no new grab on the way")
end)

check.run("ledge_gone", function()
	local D = new(300)
	jump(D); D.till("hang", { jump_down = true }); D.run(4)
	D.wall = false
	D.step(); check.eq(D.s.mode, "fall"); check.eq(D.s.ev.hang_end, "lost")
end)

check.run("ledge_hit", function()
	local D = new(300)
	jump(D); D.till("hang", { jump_down = true }); D.run(4)
	D.step({ hit = { react = 3, ks1 = 50, ks2 = 50, dir = { x = 0, z = -1 } } })
	check.eq(D.s.mode == "airflinch" or D.s.mode == "blow", true, D.s.mode)
	check.eq(D.s.ev.hang_end, "cut")
end)

check.run("ledge_off", function()
	local D = new(300); D.on = false
	jump(D); D.till("land", { jump_down = true }); check.near(D.B.y, 0, 1e-6)
	D = new(300); jump(D); D.till("hang", { jump_down = true }); D.on = false; D.step()
	check.eq(D.s.mode, "fall", "switched off on the edge")
	D = new(300, { bare = true }); jump(D); D.till("land", { jump_down = true })
	check.near(D.B.y, 0, 1e-6, "a build without the climb: never grabs")
	Loco.set_root(root)
end)

check.run("ledge_pack", function()
	check.eq(Pack.mode_id("hang"), 30, "appended"); check.eq(Pack.mode_id("climb"), 31)
	local function run(every)
		local D, out = new(300), {}
		jump(D)
		for i = 1, 110 do
			if every then D.s = Pack.unpack(Pack.pack(D.s)) end
			D.step({ jump_down = true, stick = i > 80 and UP or nil })
			out[i] = string.format("%s %d %.4f %.4f", D.s.mode, D.s.gfr, D.B.y, D.B.z)
		end
		return out
	end
	local a, b = run(false), run(true)
	for i = 1, #a do check.eq(b[i], a[i], "step " .. i) end
	check.eq(a[90]:match("^%a+"), "climb")
end)

check.run("ledge_anim", function()
	check.eq(AnimPick.length("hang"), 190); check.eq(AnimPick.length("climb"), 30)
	check.near(AnimPick.frame("hang", 195), 115, 1e-9, "loops from 110")
	local tr = AnimPick.new()
	AnimPick.track(tr, "fall", 20, 0)
	check.eq(AnimPick.track(tr, "hang", 0, 0).seq, "hang", "a cut (EXE)")
	check.eq(AnimPick.track(tr, "climb", 0, 0).seq, "climb", "a cut (EXE)")
	check.eq(AnimPick.track(tr, "fall", 0, 0).seq, "fall", "the queued Fall: blend 0")
	AnimPick.track(tr, "hang", 0, 0)
	check.eq(AnimPick.track(tr, "fall", 0, 0).seq, "fall_b16", "the drop: blend 16 (EXE)")
	check.eq(AnimPick.FALLBACK.hang, "fall")
end)
