-- The kinds of Heartless and Nobodies and their defs (core/mobrows.lua, core/mobgen.lua). A made-up gen table, no KH2 data.
local check = require("lib.check")
local MobGen = require("kh2sora.core.mobgen")
local BossGen = require("kh2sora.core.bossgen")
local Actor = require("kh2sora.core.actor")

local function gen(sheet) return { v = 1, ai = "x", motions = {}, fx = { el = {} }, sheets = { { id = sheet, level = 0, hp = { 10 } } } } end

check.run("every kind of the list has a whole row, and none is a boss", function()
	check.eq(table.concat(MobGen.LIST, " "), "shadow dusk soldier neoshadow largebody hookbat knocker thruster knight creeper samurai dancer")
	for _, n in ipairs(MobGen.LIST) do
		local r = MobGen.ROWS[n]
		check.eq(r.side == "heartless" or r.side == "nobody", true, n)
		check.eq(r.cost > 0 and r.cost == MobGen.cost(n), true, n)
		for _, k in ipairs({ "label", "sheet", "ph", "r", "h", "w", "cmds" }) do check.eq(r[k] ~= nil, true, n .. " " .. k) end
		for _, k in ipairs({ "up", "r", "h", "bone", "x" }) do check.eq(r.target[k] ~= nil, true, n .. " target " .. k) end
		for _, b in ipairs(BossGen.LIST) do check.eq(b ~= n, true) end
	end
	check.eq(MobGen.cost("roxas"), 0)
end)

check.run("who flies, how heavy, whose ball is its own; Dancer and Creeper have no command, the Aerial Knocker none for a Sora who is no lion", function()
	local fly, w, wall = {}, {}, {}
	for _, n in ipairs(MobGen.LIST) do
		local r = MobGen.ROWS[n]
		if r.fly then fly[#fly + 1] = n end
		if r.w ~= 100 then w[#w + 1] = n .. "=" .. r.w end
		if r.wall then wall[#wall + 1] = n .. "=" .. r.wall[1] .. "," .. r.wall[2] end
		for id, name in pairs(r.cmds) do check.eq(type(id) == "number" and type(name) == "string" and name ~= "", true, n) end
	end
	check.eq(table.concat(fly, " "), "hookbat knocker thruster"); check.eq(table.concat(w, " "), "largebody=500 thruster=10 knight=10 creeper=10"); check.eq(table.concat(wall), "largebody=130,150hookbat=90,115knocker=90,115thruster=90,115")
	check.eq(next(MobGen.ROWS.dancer.cmds), nil); check.eq(next(MobGen.ROWS.creeper.cmds), nil); check.eq(next(MobGen.ROWS.knocker.cmds), nil)
end)

check.run("the body and lock-on part come from the same row (core/actor.lua)", function()
	local ph, r, h, w = Actor.body("dusk", 0)
	check.eq(("%g %g %g %g"):format(ph, r, h, w), "113 40 60 100")
	check.eq(Actor.target_up("shadow"), 57)
	check.eq(Actor.body("dusk", Actor.NOBODY), nil)
	check.eq((select(4, Actor.body("roxas", 0))), 500, "a boss's as ever")
	check.eq((Actor.body("somebody", 0)), 90, "unknown: as Roxas")
end)

check.run("def: a boss's shape, made an ordinary enemy's", function()
	local d = assert(MobGen.def("dusk", gen(41)))
	check.eq(d.label, "Dusk"); check.eq(d.model, "models/kh2sora/boss/dusk.mdl")
	check.eq(d.tables.solo, true, "KH2's HP, however many players"); check.eq(d.cost, 13)
	check.eq(d.rc_all[69] and d.rc_all[24], true, "its commands are for whoever stands there")
	check.eq(d.mob.side, "nobody"); check.eq(d.target_height, 113)
	check.eq(BossGen.def("roxas", gen(1)).tables.solo, nil)
end)

check.run("def: what cannot be is refused with the reason", function()
	check.eq(select(2, MobGen.def("roxas", gen(1))), "no such kind")
	check.eq(select(2, MobGen.def("shadow", gen(33))), "no sheet 34")
	check.eq(select(2, MobGen.def("shadow", nil)), "no table")
	check.eq(select(2, MobGen.def("shadow", { v = 2 })), "version 2")
end)
