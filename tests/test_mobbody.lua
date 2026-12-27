-- core/bossbody.lua with shapes that are no balls: Dusk is hit on upright ellipsoids too (plan 2026-12-26 heartless-nobodies, T3). Made-up numbers.
-- KH2SORA_MOB_GEN = a folder of gen tables (boss_dusk.lua ..): the real rows too
local check = require("lib.check")
local BossBody = require("kh2sora.core.bossbody")
local Units = require("kh2sora.core.units")
local U = Units.khcm_to_u

local ROWS = { { bone = "b001", r = 20, shape = 0, h = 50, arg = 1 }, { bone = "b002", r = 20, arg = 0 } }
local function placed() return BossBody.place(BossBody.new(ROWS), { 0, 100, 0, 300, 100, 0 }, 0, 0, 0, 0) end
local function at(l, side, up) return { x = l.x + U(side), y = l.y, z = l.z + U(up) } end

check.run("a made-up ellipsoid is hit at its top, not beside it (EXE)", function()
	local l = placed()
	check.near(l[1].h, U(50), 1e-9); check.eq(l[2].h, nil, "a ball stays as it was")
	check.eq(BossBody.touch(l, at(l[1], 0, 54), U(5)), 1, "54 over its middle: under 50 + 5")
	check.eq(BossBody.touch(l, at(l[1], 0, -54), U(5)), 1)
	check.eq(BossBody.touch(l, at(l[1], 0, 56), U(5)), nil)
	check.eq(BossBody.touch(l, at(l[1], 24, 0), U(5)), 1, "24 beside it: under 20 + 5")
	check.eq(BossBody.touch(l, at(l[1], 26, 0), U(5)), nil, "as tall as it is, it is no wider")
	check.eq(BossBody.touch(l, at(l[1], 24, 54), U(5)), nil, "not a box: past its shoulder there is nothing")
end)

check.run("the ball beside it: as before", function()
	local l = placed()
	check.eq(BossBody.touch(l, at(l[2], 0, 24), U(5)), 2); check.eq(BossBody.touch(l, at(l[2], 0, 26), U(5)), nil)
end)

check.run("an attack that is an ellipsoid too: the radii added, the half heights added", function()
	local l = placed()
	check.eq(BossBody.touch(l, at(l[1], 0, 79), U(5), U(30)), 1); check.eq(BossBody.touch(l, at(l[1], 0, 81), U(5), U(30)), nil)
	check.eq(BossBody.touch(l, at(l[1], 24, 0), U(5), U(30)), 1); check.eq(BossBody.touch(l, at(l[1], 26, 0), U(5), U(30)), nil)
end)

check.run("nearest: on its own surface, never outside it; inside it, the place itself", function()
	local l = placed()
	local p = BossBody.nearest(l[1], at(l[1], 0, 200)); check.near(p.z - l[1].z, U(50), 1e-9)
	p = BossBody.nearest(l[1], at(l[1], 200, 0)); check.near(p.x - l[1].x, U(20), 1e-9)
	p = BossBody.nearest(l[1], at(l[1], 60, 90))
	local x, z = (p.x - l[1].x) / U(20), (p.z - l[1].z) / U(50); check.near(x * x + z * z, 1, 1e-9)
	local c = at(l[1], 3, 40); p = BossBody.nearest(l[1], c); check.eq(p.x, c.x); check.eq(p.z, c.z)
	p = BossBody.nearest(l[2], at(l[2], 0, 200)); check.near(p.z - l[2].z, U(20), 1e-9)
end)

check.run("box: as high as it is, as wide as it is", function()
	local l = placed()
	local mn, mx = BossBody.box({ l[1] })
	check.near(mx.z - l[1].z, U(50), 1e-9); check.near(l[1].z - mn.z, U(50), 1e-9); check.near(mx.x - l[1].x, U(20), 1e-9); check.near(l[1].y - mn.y, U(20), 1e-9)
end)

check.run("the clients' rows: a radius for all, a bone and a place along it for each", function()
	for n, row in pairs(require("kh2sora.core.mobrows").ROWS) do
		local h = row.hurt
		check.eq(type(h) == "table" and #h > 0 and h.r > 0, true, n)
		for _, b in ipairs(h or {}) do check.eq(b.bone:match("^b%d%d%d$") ~= nil and type(b.x) == "number", true, n) end
	end
end)

local dir = os.getenv("KH2SORA_MOB_GEN")
if not dir then print("SKIP test_mobbody real rows: no KH2SORA_MOB_GEN") return end
check.run("the real rows: every kind has some, an ellipsoid says how high it is", function()
	for _, n in ipairs(require("kh2sora.core.mobrows").LIST) do
		local f = loadfile(dir .. "/boss_" .. n .. ".lua")
		if not f then print("SKIP " .. n .. ": no gen table") else
			local t, tall = f(), 0
			check.eq(BossBody.new(t.hurt) ~= nil, true, n)
			local own, aim, up, c = require("kh2sora.core.mobrows").ROWS[n], t.motions[0].aim, 0, 0
			check.eq(#own.hurt, #t.hurt, n .. ": the clients' rows are the server's")
			for i, r in ipairs(t.hurt) do check.eq(own.hurt[i].bone, r.bone, n .. " " .. i); check.eq(own.hurt[i].r or own.hurt.r, r.r, n .. " " .. i) end
			for i = 1, #aim, 3 do up, c = up + aim[i], c + 1 end
			check.near(own.target.up, up / c, 1, n .. ": core/mobrows.lua target.up = the mean of its lock-on part while it stands")
			for _, r in ipairs(t.hurt) do
				check.eq((r.shape == 0) == (r.h ~= nil), true, n)
				if r.h then tall = tall + 1; check.eq(r.h ~= r.r, true, n) end
			end
			if n == "dusk" then check.eq(tall, 4, "DATA M_EX990.mdlx: four of eight") end
		end
	end
end)
