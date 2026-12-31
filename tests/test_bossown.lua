-- core/bossown.lua and the four bosses' own files (core/boss_<name>.lua): their rows reach BossGen's tables, their def and Actor's rows. No KH2 file is needed
local check = require("lib.check")
local BossOwn, BossGen, Actor = require("kh2sora.core.bossown"), require("kh2sora.core.bossgen"), require("kh2sora.core.actor")
local function gen(o)
	local t = { v = 1, ai = "x", motions = { [0] = { len = 10, loop_top = 0 } }, fx = { el = {} }, sheets = {} }
	for k, v in pairs(o or {}) do t[k] = v end
	return t
end
local init = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua")):read("*a")

check.run("the four stand behind the older three, each with a switch of his own that is on", function()
	check.eq(table.concat(BossGen.LIST, " "), "roxas axel sephiroth saix xaldin xigbar larxene")
	for _, name in ipairs(BossOwn.LIST) do
		check.eq(BossGen.FEATURE[name], "kh2sora_feature_" .. name)
		check.eq(init:match('CreateConVar%("kh2sora_feature_' .. name .. '", "(%d)", FCVAR_REPLICATED'), "1", name)
		check.eq(init:find("kh2sora/core/boss_" .. name .. ".lua", 1, true) ~= nil, true, "sent to the clients")
	end
end)

check.run("what the script machine needs of each: entry, part, landing, the aim, a fighter's HP; only the Data fight", function()
	for name, r in pairs({ saix = { 2502, 4006, "185" }, xaldin = { 2507, 4003, "185" }, xigbar = { 2501, 4004, "185" }, larxene = { 2402, 4013, "063" } }) do
		local d = assert(BossGen.def(name, gen()))
		check.eq(d.entry, r[1], name); check.eq(d.part, r[2], name); check.eq(BossGen.SONGS[name], r[3], name)
		check.eq(d.lands, true); check.eq(d.aim_up, 70); check.eq(d.fighter_hp, true); check.eq(d.modes.data, true); check.eq(d.modes.story, nil)
		check.eq(d.label:lower(), name); check.eq(d.tables.gauge ~= nil, name == "saix", name)
	end
	for _, name in ipairs({ "roxas", "axel", "sephiroth" }) do
		local d = BossGen.def(name, gen())
		check.eq(d.entry, nil); check.eq(d.lands, nil); check.eq(d.kin, nil); check.eq(d.tables.gauge, nil)
	end
	check.eq(BossGen.def("roxas", gen()).part, 4014)
end)

check.run("the gauge is this fight's own: one def for each, never the table in the file", function()
	local a, b = BossGen.def("saix", gen()), BossGen.def("saix", gen())
	check.eq(a.tables.gauge.max, 100); check.eq(a.tables.gauge.value, 100); check.eq(a.tables.gauge ~= b.tables.gauge, true)
end)

check.run("Larxene's script makes herself: every one is she, one HP for all; what the build brings (Saix's claymore) stays beside such a row", function()
	local k = BossGen.def("larxene", gen()).kin[2402]
	check.eq(k.name, "larxene"); check.eq(k.sheet, "shared"); check.eq(k.max, 5)
	check.eq(BossGen.def("saix", gen()).kin, nil, "a build without it")
	local s = BossGen.def("saix", gen({ kin = { claymore = { id = 2556, ai = "y", motions = {} } } })).kin
	check.eq(s[2556].name, "saix_claymore"); check.eq(s[2556].sheet, "own"); check.eq(s[2502], nil)
end)

check.run("his file has the last word on his def, and rows of Actor's for him and for what he makes", function()
	local own = BossOwn.of("saix")
	local def, actor = own.def, own.actor
	own.def = function(d, t) d.mark = t.v end
	check.eq(BossGen.def("saix", gen()).mark, 1); check.eq(BossGen.def("xaldin", gen()).mark, nil)
	own.def, own.actor = def, { saix_claymore = { ph = 1, r = 2, h = 3, w = 4, target = { up = 5, r = 6, h = 7 } } }
	package.loaded["kh2sora.core.actor"] = nil
	local A = require("kh2sora.core.actor")
	check.eq(A.target_up("saix_claymore"), 5); check.eq((A.body("saix_claymore", 0)), 1); check.eq(A.target_up("axel"), 121)
	own.actor, package.loaded["kh2sora.core.actor"] = actor, Actor
end)

check.run("each has a body of his own, not the stand-in for a boss without a row: push body, weight, lock-on part (DATA their .mdlx collision rows of type 1 and 3, 00objentry +0x50)", function()
	local OF = {
		saix = { 120, 60, 90, 1000, 128, 40, 80 }, xaldin = { 120, 50, 100, 1000, 196, 45, 100 },
		xigbar = { 120, 60, 90, 500, 128, 40, 100 }, larxene = { 90, 40, 60, 50, 104, 40, 100 },
	}
	for _, name in ipairs(BossOwn.LIST) do
		local w = assert(OF[name], name)
		check.eq((BossOwn.of(name).actor or {})[name] ~= nil, true, name .. ": no row of core/actor.lua")
		local ph, r, h, kg = Actor.body(name, 0)
		local t = Actor.target({ GetBossName = function() return name end })
		for i, v in ipairs({ ph, r, h, kg, t.up, t.r, t.h }) do check.eq(v, w[i], name .. " " .. i) end
		check.eq(Actor.target_up(name), t.up); check.eq(BossGen.def(name, gen()).target_height, t.up, name)
		for n, b in pairs(BossOwn.of(name).actor) do check.eq(b.r < 150, true, n .. ": narrower than CV.BOSS_R (sh_move.lua)") end
	end
end)

check.run("each has his client and server file, and both are asked for by name", function()
	local function read(p) local f = assert(io.open("addon/kh2sora/lua/" .. p, "rb")); local s = f:read("*a"); f:close(); return s end
	local init, cl, sv = read("autorun/kh2sora_init.lua"), read("kh2sora/cl_boss.lua"), read("kh2sora/sv_boss.lua")
	for _, n in ipairs(require("kh2sora.core.bossown").LIST) do
		check.eq(type(assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss_" .. n .. ".lua"))()), "function")
		assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss_" .. n .. ".lua"))
		for _, q in ipairs({ { init, 'AddCSLuaFile("kh2sora/core/boss_' }, { init, 'AddCSLuaFile("kh2sora/cl_boss_' }, { cl, 'include("kh2sora/cl_boss_' }, { sv, 'include("kh2sora/sv_boss_' } }) do
			check.eq(q[1]:find(q[2] .. n .. '.lua")', 1, true) ~= nil, true, q[2] .. n)
		end
	end
end)
check.run("D-BOSS-472: every boss stands in motion 0 before his script's first line; the small enemies are left as they are", function()
	for _, name in ipairs(BossGen.LIST) do check.eq(BossGen.def(name, gen()).stands, true, name) end
	check.eq(#BossGen.LIST, 7); check.eq(BossGen.def("shadow", gen()).stands, nil)
end)
