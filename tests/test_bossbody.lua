-- core/bossbody.lua: where a boss is hit (bossodd work round 3)
local check = require("lib.check")
local BossBody = require("kh2sora.core.bossbody")
local BossObj = require("kh2sora.core.bossobj")
local Units = require("kh2sora.core.units")
local U = Units.khcm_to_u

local ROWS = { { bone = "b001", r = 25 }, { bone = "b002", r = 10 } }
-- ball 1 at (g, 100, 0), ball 2 at (0, 50, 2 g)
local function track(n, up)
	local t = {}
	for g = 0, n do for k, v in ipairs({ g, 100 + (up or 0), 0, 0, 50 + (up or 0), 2 * g }) do t[g * 6 + k - 1] = v end end
	return t
end
local function obj() -- a motion as BossObj has it
	return BossObj.new({ motions = { [1] = { len = 20, loop_top = 20, hurt = track(20) }, [3] = { len = 20, loop_top = 20, hurt = track(20, 60) },
		[4] = { len = 20, loop_top = 20 } }, motion_sets = { [161] = { [3] = { len = 20, loop_top = 20, hurt = track(20, -10) } } } }, 0x100)
end

check.run("no rows: no balls (an old build: the hull)", function()
	check.eq(BossBody.new(nil), nil); check.eq(BossBody.new({}), nil)
end)

check.run("a pose = the balls at the motion's own time, also between two GFR and past its ends", function()
	local o, b = obj(), BossBody.new(ROWS)
	check.eq(BossBody.frame(b, o), nil, "no motion yet")
	BossObj.motion_start(o, 1, 0, 0)
	local p = BossBody.frame(b, o)
	check.eq(#p, 6); check.eq(p[1], 0); check.eq(p[2], 100); check.eq(p[5], 50)
	o.motion.t = 4.5
	p = BossBody.frame(b, o); check.near(p[1], 4.5, 1e-9); check.near(p[6], 9, 1e-9)
	o.motion.t = 99
	p = BossBody.frame(b, o); check.eq(p[1], 20)
end)

check.run("a blended start: from the last pose to the start frame's by t / b (EXE)", function()
	local o, b = obj(), BossBody.new(ROWS)
	BossObj.motion_start(o, 1, 0, 0); o.motion.t = 10
	BossBody.frame(b, o)
	BossObj.motion_start(o, 3, 8, 0) -- t = 2
	local p = BossBody.frame(b, o)
	check.near(p[1], 10 * 0.75, 1e-9); check.near(p[2], 100 + 60 * 0.25, 1e-9)
	o.motion.t = 6
	p = BossBody.frame(b, o); check.near(p[2], 100 + 60 * 0.75, 1e-9, "from the pose kept at the start, not from the last frame's")
	BossObj.motion_start(o, 1, 8, 0) -- cut short: from what was drawn last
	p = BossBody.frame(b, o); check.near(p[2], 145 * 0.75 + 100 * 0.25, 1e-9)
	BossObj.motion_start(o, 3, 0, 0)
	p = BossBody.frame(b, o); check.eq(p[2], 160, "a cut")
end)

check.run("his hooked set's own row first; a slot neither set has: the last pose; a motion without balls: none (the hull)", function()
	local o, b = obj(), BossBody.new(ROWS)
	BossObj.motion_start(o, 1, 0, 0); BossBody.frame(b, o)
	o.def.motions_exact = true
	BossObj.motion_start(o, 44, 0, 0)
	check.eq(BossBody.frame(b, o)[2], 100, "he stands as he stood")
	BossObj.motion_start(o, 4, 0, 0); check.eq(BossBody.frame(b, o), nil)
	o.motion.hook = 161
	BossObj.motion_start(o, 3, 0, 0); check.eq(BossBody.frame(b, o)[2], 90)
end)

check.run("placed: his left is GMod's left, turned with him, in units", function()
	local b = BossBody.new(ROWS)
	local l = BossBody.place(b, { 40, 100, 0, 0, 50, 30 }, 1000, 2000, 7, 0) -- yaw 0 = +x; 40 cm to his left = +y
	check.near(l[1].x, 1000, 1e-9); check.near(l[1].y, 2000 + U(40), 1e-9); check.near(l[1].z, 7 + U(100), 1e-9); check.near(l[1].r, U(25), 1e-9)
	check.near(l[2].x, 1000 + U(30), 1e-9); check.near(l[2].y, 2000, 1e-9)
	l = BossBody.place(b, { 40, 100, 0, 0, 50, 30 }, 0, 0, 0, 90)
	check.near(l[1].x, -U(40), 1e-9); check.near(l[1].y, 0, 1e-9); check.near(l[2].y, U(30), 1e-9)
end)

check.run("the same place as BossObj.body_off + BossRun.body_gmod gives his hull", function()
	local BossRun = require("kh2sora.core.bossrun")
	local o = obj()
	o.def.motions[1].body = { x = {}, y = {}, z = {} }
	for g = 0, 20 do o.def.motions[1].body.x[g], o.def.motions[1].body.y[g], o.def.motions[1].body.z[g] = 11, 22, 33 end
	BossObj.motion_start(o, 1, 0, 0)
	for _, dir in ipairs({ 0, 0.7, -2.1 }) do
		o.dir = dir
		local x, y, z = BossRun.body_gmod(BossObj.body_off(o))
		local p = BossBody.place(BossBody.new({ ROWS[1] }), { 11, 22, 33 }, 0, 0, 0, BossRun.gmod_yaw(dir))[1]
		check.near(p.x, x, 1e-9); check.near(p.y, y, 1e-9); check.near(p.z, z, 1e-9)
	end
end)

check.run("touch: the first ball in the file's order that meets the attack (EXE); an ellipsoid adds radii and half heights (EXE)", function()
	local l = { { x = 0, y = 0, z = 50, r = 10 }, { x = 12, y = 0, z = 50, r = 10 } }
	check.eq(BossBody.touch(l, { x = 12, y = 0, z = 50 }, 5), 1, "nearer to the second, but both are met")
	check.eq(BossBody.touch(l, { x = 20, y = 0, z = 50 }, 5), 2)
	check.eq(BossBody.touch(l, { x = 27.1, y = 0, z = 50 }, 5), nil)
	check.eq(BossBody.touch(l, { x = 0, y = 0, z = 75 }, 14), nil)
	check.eq(BossBody.touch(l, { x = 0, y = 0, z = 75 }, 14, 40), 1)
	check.eq(BossBody.touch(l, { x = 25, y = 0, z = 50 }, 14, 2), 2, "flat: as wide as it is")
	check.eq(BossBody.touch(l, { x = 0, y = 0, z = 63 }, 14, 2), nil)
end)

check.run("box: round all of them", function()
	local mn, mx = BossBody.box({ { x = 0, y = 0, z = 50, r = 10 }, { x = 12, y = -3, z = 80, r = 5 } })
	check.eq(mn.x, -10); check.eq(mn.y, -10); check.eq(mn.z, 40); check.eq(mx.x, 17); check.eq(mx.y, 10); check.eq(mx.z, 85)
end)

