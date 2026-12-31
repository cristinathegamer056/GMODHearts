-- core/boss_saix.lua: Data Saix's own rows and functions (his script itself: tests/test_saix_fight.lua). Bytes of our own, no KH2 data.
local check = require("lib.check")
local BossOwn, BossGen, Actor = require("kh2sora.core.bossown"), require("kh2sora.core.bossgen"), require("kh2sora.core.actor")
local Own, BdxVM = BossOwn.of("saix"), require("kh2sora.core.bdxvm")
local function gen() return { v = 1, ai = "x", motions = { [0] = { len = 10, loop_top = 0 } }, fx = { el = {} }, sheets = {}, kin = { claymore = { id = 2556, ai = "y", motions = {} } } } end
local function f32(v) local b = BdxVM.f2b(v); if b < 0 then b = b + 2 ^ 32 end return string.char(b % 256, math.floor(b / 256) % 256, math.floor(b / 65536) % 256, math.floor(b / 16777216)) end
local P = "\16\0"
local function pushes(x, y, z) return P .. f32(x) .. P .. f32(y) .. P .. f32(z) end

check.run("his room: KH2's size where the map has it, else up to its nearest wall; whoever fights keeps their radius from the wall", function()
	local d = assert(BossGen.def("saix", gen()))
	check.eq(BossGen.RING.saix, 1875); check.eq(BossGen.STOP.saix, 1006); check.eq(d.ring_less, 1096)
	check.eq(d.ring_less < BossGen.RING.saix, true); check.eq(d.ring_less - BossGen.STOP.saix, 90, "a fighter's own r")
end)

check.run("the moon lies where it does in KH2 as the fight does: turned about the middle of the room, never nearer or farther (KH2: the middle at 0, 400)", function()
	local x, y, z = Own.moon(math.pi) -- (KH2: who called him stands at z -350 of the middle)
	check.near(x, -35000, 1e-3); check.near(y, 0, 1e-9); check.near(z, 49600, 1e-3)
	local len = math.sqrt(35000 ^ 2 + 49600 ^ 2)
	local a0
	for i = 0, 7 do
		local d = i * math.pi / 4
		local x, _, z = Own.moon(d)
		check.near(math.sqrt(x * x + z * z), len, 1e-3)
		local a = math.atan2(x, z) - d
		a = (a + math.pi) % (2 * math.pi) - math.pi
		a0 = a0 or a; check.near(a, a0, 1e-6, "turned with the ring")
	end
end)

check.run("his script with it: those three numbers alone, the same length; another script stays as it is", function()
	local want = pushes(-35000, 0, 50000)
	local s = "head\1\2" .. want .. "tail\3"
	local out = assert(Own.prog(s, math.pi / 2))
	check.eq(#out, #s); check.eq(out:sub(1, 6), s:sub(1, 6)); check.eq(out:sub(-5), s:sub(-5))
	local x, y, z = Own.moon(math.pi / 2)
	check.eq(out:sub(7, 6 + #want), pushes(x, y, z), "as the script machine reads them")
	check.eq(Own.prog("nothing of it", 0), nil)
	check.eq(Own.prog(s .. s, 0), nil, "twice: not the script we know")
	check.eq(Own.prog(pushes(-35000, 0, 50001), 0), nil)
	check.eq(BossGen.def("saix", gen()).prog, Own.prog); check.eq(BossGen.def("saix", gen()).hit_dir, true); check.eq(BossGen.def("saix", gen()).walled, true); check.eq(BossGen.def("axel", gen()).hit_dir, nil)
end)

check.run("Berserk: every fighter near it may take it, one claymore one hand", function()
	local d = BossGen.def("saix", gen())
	check.eq(BossGen.RC_ALL.saix[493], true); check.eq(BossGen.RC_ALL.saix[658], nil, "Eclipse is his who has it")
	check.eq(d.refuse({ boss = { attach = nil } }, 1, 493), nil); check.eq(d.refuse({ boss = { attach = { 5 } } }, 1, 493), "taken")
	check.eq(d.refuse({ boss = { attach = { 5 } } }, 1, 658), nil); check.eq(d.refuse({ boss = { attach = { 5 } } }, 1, 659), nil)
end)

check.run("his body and his claymore's (Actor), and the bone his script asks for", function()
	local ph, r, h, w = Actor.body("saix", 0)
	check.eq(ph .. " " .. r .. " " .. h .. " " .. w, "120 60 90 1000")
	ph, r, h, w = Actor.body("saix_claymore", 0); check.eq(r .. " " .. w, "50 10000")
	check.eq(Actor.target_up("saix"), 128); check.eq(Actor.target_up("saix_claymore"), 72)
	local pts = BossGen.def("saix", gen()).points[379]
	for _, slot in ipairs({ 206, 213, 214 }) do
		check.eq(pts[slot] ~= nil, true, slot)
		for i, p in ipairs(pts[slot]) do check.eq(p[4] > 100, true, "ahead of him"); if i > 1 then check.eq(p[1] > pts[slot][i - 1][1], true, "in order") end end
	end
end)
