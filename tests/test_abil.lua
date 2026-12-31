-- Tests for core/abil.lua (aircombo1 task 1).
local check = require("lib.check")
local Abil = require("kh2sora.core.abil")

check.run("test_abil_fresh", function()
	local l = Abil.limits({})
	check.eq(l.comboGround, 3, "ground"); check.eq(l.comboAir, 3, "air")
	check.eq(l.finisherCount, 1, "fin"); check.eq(l.comboMaster, false, "master")
end)
check.run("test_abil_aircomboplus", function()
	local l = Abil.limits({ aircomboplus = 1 })
	check.eq(l.comboAir, 4, "1 copy")
	check.eq(Abil.limits({ aircomboplus = 2 }).comboAir, 5, "2 copies")
	check.eq(l.comboGround, 3, "ground stays")
end)
check.run("test_abil_negative", function()
	local l = Abil.limits({ negativecombo = 1 })
	check.eq(l.comboGround, 2, "g1"); check.eq(l.comboAir, 2, "a1")
	l = Abil.limits({ negativecombo = 3 })
	check.eq(l.comboGround, 0, "g3"); check.eq(l.comboAir, 0, "a3")
end)
check.run("test_abil_plus_negative_cancel", function()
	local l = Abil.limits({ aircomboplus = 1, negativecombo = 1 })
	check.eq(l.comboAir, 3, "air"); check.eq(l.comboGround, 2, "ground")
end)
check.run("test_abil_finishingplus", function()
	check.eq(Abil.limits({ finishingplus = 1 }).finisherCount, 2, "1")
	check.eq(Abil.limits({ finishingplus = 3 }).finisherCount, 4, "3")
end)
check.run("test_abil_combomaster", function()
	check.eq(Abil.limits({ combomaster = 1 }).comboMaster, true, "1")
	check.eq(Abil.limits({ combomaster = 0 }).comboMaster, false, "0")
end)
check.run("test_abil_has_items", function()
	check.eq(Abil.limits({ aircomboplus = 1 }).has[0xA3], true, "0xA3")
	check.eq(Abil.limits({}).has[0xA3], nil, "none")
	check.eq(Abil.limits({ aerialrecovery = 1 }).has[158], true, "aerialrecovery 158")
end)
check.run("test_abil_aerialrecovery_has", function()
	check.eq(Abil.has({ aerialrecovery = 1 }, "aerialrecovery"), true, "1")
	check.eq(Abil.has({ aerialrecovery = 0 }, "aerialrecovery"), false, "0")
	check.eq(Abil.has({}, "aerialrecovery"), false, "empty")
end)

-- aircombo2 task 1
check.run("test_abil_stage2_defs", function()
	local want = { aerialsweep = { 269, 97, 2 }, aerialspiral = { 270, 98, 2 }, aerialfinish = { 272, 100, 3 }, aerialdive = { 560, 178, 2 } }
	for name, w in pairs(want) do
		local d = Abil.DEFS[name]
		check.eq(d.item, w[1], name .. " item"); check.eq(d.stat, w[2], name .. " stat"); check.eq(d.ap, w[3], name .. " ap")
	end
	check.eq(Abil.DEFS.aircomboplus.stat, nil, "stage 1 has no stat")
end)
check.run("test_abil_stats_each", function()
	local ids = { aerialsweep = 97, aerialspiral = 98, aerialfinish = 100, aerialdive = 178 }
	for name, id in pairs(ids) do
		local st = Abil.limits({ [name] = 1 }).stats
		for _, o in pairs(ids) do check.eq(st[o], (o == id) and true or nil, name .. " stat " .. o) end
		check.eq(next(Abil.limits({ [name] = 0 }).stats), nil, name .. " at 0")
	end
end)
check.run("test_abil_stats_all", function()
	local st = Abil.limits({ aerialsweep = 1, aerialspiral = 1, aerialfinish = 1, aerialdive = 1 }).stats
	local n = 0
	for _ in pairs(st) do n = n + 1 end
	check.eq(n, 4, "count"); check.eq(st[97] and st[98] and st[100] and st[178], true, "ids")
end)
check.run("test_abil_stats_leave_limits", function()
	local l = Abil.limits({ aerialfinish = 1 })
	check.eq(l.comboGround, 3, "g"); check.eq(l.comboAir, 3, "a"); check.eq(l.finisherCount, 1, "f")
	check.eq(l.comboMaster, false, "cm"); check.eq(l.has[272], true, "has 272")
end)

-- drive task 5: Combo Plus (item 162) adds one ground hit per copy.
check.run("test_abil_comboplus_ground", function()
	check.eq(Abil.DEFS.comboplus.item, 162, "item 162")
	local l = Abil.limits({ comboplus = 1 })
	check.eq(l.comboGround, 4, "ground +1")
	check.eq(l.comboAir, 3, "air unchanged"); check.eq(l.finisherCount, 1, "fin unchanged")
	check.eq(l.has[162], true, "has 162")
	check.eq(Abil.limits({ comboplus = 1, negativecombo = 1 }).comboGround, 3, "cancels negative")
end)

-- abilities_a task 1: ground abilities stage A (Slapshot / Dodge Slash / Slide Dash / Guard Break / Flash Step + Combo Plus)
check.run("ga_defs", function()
	local want = { slapshot = { 262, 90, 2, "a311" }, dodgeslash = { 263, 91, 2, "a312" }, slidedash = { 264, 92, 2, "a313" },
		guardbreak = { 265, 93, 3, "a314" }, flashstep = { 559, 177, 2, "a318" } }
	for name, w in pairs(want) do
		local d = Abil.DEFS[name]
		check.eq(d.item, w[1], name .. " item"); check.eq(d.stat, w[2], name .. " stat")
		check.eq(d.ap, w[3], name .. " ap"); check.eq(d.motion, w[4], name .. " motion")
		check.eq(type(d.src), "string", name .. " src")
	end
	check.eq(Abil.DEFS.comboplus.ap, 1, "comboplus ap")
	check.eq(#Abil.STAGE_A, 6, "STAGE_A size")
end)
check.run("ga_stats_each", function()
	local ids = { slapshot = 90, dodgeslash = 91, slidedash = 92, guardbreak = 93, flashstep = 177 }
	for name, id in pairs(ids) do
		local st = Abil.limits({ [name] = 1 }).stats
		local n = 0
		for _ in pairs(st) do n = n + 1 end
		check.eq(n, 1, name .. " one stat"); check.eq(st[id], true, name .. " stat " .. id)
	end
end)
check.run("ga_gate_off", function()
	local set = { slapshot = 1, comboplus = 2, aerialsweep = 1 }
	local g = Abil.gate_a(set, false)
	check.eq(g.slapshot, 0, "slapshot"); check.eq(g.comboplus, 0, "comboplus"); check.eq(g.aerialsweep, 1, "aerialsweep kept")
	check.eq(g == set, true, "in place (abila review: no per-tick copy; AbilSet builds a fresh set)")
	check.eq(Abil.limits(g).comboGround, 3, "comboGround base")
end)
check.run("ga_gate_on", function()
	local set = { slapshot = 1, comboplus = 2, aerialsweep = 1 }
	local g = Abil.gate_a(set, true)
	check.eq(g.slapshot, 1, "slapshot"); check.eq(g.comboplus, 2, "comboplus"); check.eq(g.aerialsweep, 1, "aerialsweep")
	check.eq(Abil.limits(g).comboGround, 5, "comboGround +2")
end)
check.run("ga_ground_stats", function()
	local g = Abil.ground_stats({ [90] = true, [97] = true, [177] = true })
	check.eq(g[90], true, "90"); check.eq(g[177], true, "177"); check.eq(g[97], nil, "97 is air")
	local n = 0
	for _ in pairs(g) do n = n + 1 end
	check.eq(n, 2, "count")
	check.eq(next(Abil.ground_stats(nil)), nil, "nil -> empty")
end)
check.run("ga_move_of", function()
	check.eq(Abil.move_of("a318"), "flashstep", "a318")
	check.eq(Abil.move_of("a314"), "guardbreak", "a314")
	check.eq(Abil.move_of("a300"), nil, "a300")
	check.eq(Abil.move_of(nil), nil, "nil")
end)

-- support_a task 3: the support abilities stage A (Second Chance, Once More, Damage Control, Combo / Air Combo Boost, Defender)
local SUP = { secondchance = { 415, 127, 4 }, oncemore = { 416, 128, 4 }, damagecontrol = { 542, 176, 5 },
	comboboost = { 390, 102, 5 }, aircomboboost = { 391, 103, 4 }, defender = { 414, 126, 3 } }
check.run("sup_defs", function()
	for name, w in pairs(SUP) do
		local d = Abil.DEFS[name]
		check.eq(d.item, w[1], name .. " item"); check.eq(d.stat, w[2], name .. " stat"); check.eq(d.ap, w[3], name .. " ap")
		check.eq(d.src:find("DATA 03system", 1, true) ~= nil, true, name .. " src")
	end
	check.eq(#Abil.SUPPORT_A, 6, "SUPPORT_A size")
	for _, name in ipairs(Abil.SUPPORT_A) do check.eq(SUP[name] ~= nil, true, name) end
end)
check.run("gate_support_off", function()
	local set = { slapshot = 1, comboplus = 2, aerialsweep = 1 }
	for name in pairs(SUP) do set[name] = 1 end
	local g = Abil.gate_support(set, false)
	check.eq(g == set, true, "in place, as gate_a")
	for name in pairs(SUP) do check.eq(g[name], 0, name) end
	check.eq(g.slapshot, 1, "ground abilities untouched"); check.eq(g.comboplus, 2); check.eq(g.aerialsweep, 1)
	local l = Abil.limits(g)
	check.eq(l.ddc, 0); check.eq(l.comboUp, 0); check.eq(l.airComboUp, 0); check.eq(l.defUp, 0)
end)
check.run("gate_support_on", function()
	local g = Abil.gate_support({ oncemore = 1, damagecontrol = 2 }, true)
	check.eq(g.oncemore, 1); check.eq(g.damagecontrol, 2)
end)
check.run("sup_limits", function()
	local l = Abil.limits({ damagecontrol = 2, comboboost = 3, aircomboboost = 2, defender = 1 })
	check.eq(l.ddc, 0.5, "0.25 per copy"); check.eq(l.comboUp, 30); check.eq(l.airComboUp, 20); check.eq(l.defUp, 3)
	check.eq(l.comboGround, 3, "combo limits unchanged"); check.eq(l.comboAir, 3); check.eq(l.finisherCount, 1)
	l = Abil.limits({})
	check.eq(l.ddc, 0, "none"); check.eq(l.comboUp, 0); check.eq(l.airComboUp, 0); check.eq(l.defUp, 0)
end)
check.run("sup_no_pick", function() -- no ptya row asks for one of their stats, so no swing pick changes
	local ref = require("fixtures.combat_ref")
	local ids = {}
	for _, w in pairs(SUP) do ids[w[2]] = true end
	local n = 0
	for _, e in pairs(ref.ptya) do
		n = n + 1
		check.eq(ids[e.ability or 0], nil, "ptya id " .. tostring(e.id))
	end
	check.eq(n > 0, true, "rows read")
	local all = {}
	for name in pairs(SUP) do all[name] = 1 end
	check.eq(next(Abil.ground_stats(Abil.limits(all).stats)), nil, "none is a ground swing stat")
end)

-- merge with HUD H4: without .cat the ability screen has no row and AbilMenu.decode drops the name (silently off with the HUD on)
check.run("sup_screen_rows", function()
	local AbilMenu = require("kh2sora.core.abilmenu")
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local init = f:read("*a")
	f:close()
	local all = {}
	for _, name in ipairs(Abil.SUPPORT_A) do
		local d = Abil.DEFS[name]
		local max = tonumber(init:match('CreateConVar%("kh2sora_ability_' .. name .. '",[^\r\n]-(%d+)%)[^%d\r\n]*[\r\n]'))
		check.eq(d.cat, "support", name .. " cat"); check.eq(d.feature, "support", name .. " feature")
		check.eq(max ~= nil, true, name .. " ConVar"); check.eq(d.max or 1, max, name .. " max = its ConVar's")
		all[name] = max
	end
	local set = AbilMenu.decode(AbilMenu.encode(AbilMenu.new_loadout(all)))
	for _, name in ipairs(Abil.SUPPORT_A) do check.eq(set[name], all[name], name .. " encode / decode") end
end)

-- ---------------------------------------------------------------- HUD H4 task 14: the ability screen's rows
check.run("test_abil_menu_names", function()
	local has = {}
	for _, n in ipairs(Abil.menu_names()) do has[n] = true end
	for _, n in ipairs({ "aircomboplus", "finishingplus", "negativecombo", "combomaster", "aerialrecovery", "aerialsweep",
		"aerialspiral", "aerialfinish", "aerialdive", "slapshot", "dodgeslash", "slidedash", "guardbreak", "flashstep",
		"comboplus", "dodgeroll", "highjump", "aerialdodge", "quickrun" }) do check.eq(has[n], true, n) end
	check.eq(table.concat(Abil.menu_names(), ","), table.concat(Abil.menu_names(), ","), "one order")
end)
check.run("test_abil_cats", function()
	local cats = {}
	for _, c in ipairs(Abil.MENU_ORDER) do cats[c] = true end
	for _, n in ipairs(Abil.menu_names()) do
		local d = Abil.DEFS[n]
		check.eq(cats[d.cat], true, n .. " cat"); check.eq((d.max or 1) >= 1, true, n .. " max")
	end
	for _, n in ipairs({ "aircomboplus", "finishingplus", "negativecombo", "comboplus" }) do check.eq(Abil.DEFS[n].max, 3, n) end
	check.eq(Abil.DEFS.aerialrecovery.cat, "support", "DATA 03system +6, not Action")
	for _, n in ipairs(Abil.STAGE_A) do check.eq(Abil.DEFS[n].feature, "abilities_a", n .. " needs its feature") end
	for _, n in ipairs(Abil.STAGE_MP) do -- every switchable ability is a row, else nobody can equip it with the HUD on
		check.eq(Abil.DEFS[n].cat, "support", n .. ": DATA 03system +6 = 0"); check.eq(Abil.DEFS[n].feature, "mpabil", n .. " needs its feature")
	end
end)
check.run("test_abil_growth_items", function()
	check.eq(#Abil.DEFS.dodgeroll.items, 4, "roll"); check.eq(#Abil.DEFS.highjump.items, 4, "jump")
	check.eq(Abil.item("dodgeroll", 3), 566, "the level's own item"); check.eq(Abil.item("dodgeroll", 0), 564, "level 0: the first")
	check.eq(table.concat(Abil.DEFS.aerialdodge.items, ","), "102,103,104,105", "Aerial Dodge LV1..3, MAX (EXE)")
	check.eq(Abil.by_item(104), "aerialdodge", "a level's item is the same row"); check.eq(Abil.DEFS.aerialdodge.feature, "aerialdodge", "its own switch, not Drive's")
	check.eq(table.concat(Abil.DEFS.quickrun.items, ","), "98,99,100,101", "Quick Run LV1..3, MAX"); check.eq(Abil.by_item(100), "quickrun")
	check.eq(Abil.item("aerialdive", 1), 560, "others have one")
	check.eq(Abil.by_item(564), "dodgeroll", "id back to the name"); check.eq(Abil.by_item(163), "aircomboplus", "name")
	check.eq(Abil.by_item(9999), nil, "unknown")
	check.eq(Abil.limits({ dodgeroll = 1 }).has[564], nil, "growth changes no combo limit")
end)

-- abilities_b task 1: ground abilities stage B (Explosion, Vicinity Break)
check.run("gb_defs", function()
	local want = { explosion = { 266, 94, 3, "a315" }, vicinitybreak = { 562, 180, 2, "a319" } }
	for name, w in pairs(want) do
		local d = Abil.DEFS[name]
		check.eq(d.item, w[1], name .. " item"); check.eq(d.stat, w[2], name .. " stat")
		check.eq(d.ap, w[3], name .. " ap"); check.eq(d.motion, w[4], name .. " motion")
		check.eq(type(d.src), "string", name .. " src")
		check.eq(d.cat, "action", name .. " cat"); check.eq(d.feature, "abilities_b", name .. " feature (ability screen row)")
		check.eq(Abil.B_MOTIONS[w[4]], true, name .. " B_MOTIONS")
	end
	check.eq(#Abil.STAGE_B, 2, "STAGE_B size")
	check.eq(Abil.B_MOTIONS.a314, nil, "a314 is stage A")
end)
check.run("gb_stats_each", function()
	for name, id in pairs({ explosion = 94, vicinitybreak = 180 }) do
		local st = Abil.limits({ [name] = 1 }).stats
		check.eq(st[id], true, name); check.eq(next(st, next(st)), nil, name .. ": one stat")
	end
end)
check.run("gb_gate_off", function()
	local set = { explosion = 1, vicinitybreak = 1, slapshot = 1 }
	local g = Abil.gate_b(set, false)
	check.eq(g == set, true, "in place, as gate_a")
	check.eq(g.explosion, 0); check.eq(g.vicinitybreak, 0); check.eq(g.slapshot, 1, "stage A kept")
	g = Abil.gate_a({ explosion = 1, slapshot = 1 }, false)
	check.eq(g.explosion, 1, "gate_a leaves stage B"); check.eq(g.slapshot, 0)
end)
check.run("gb_gate_on", function()
	local g = Abil.gate_b({ explosion = 1, vicinitybreak = 1 }, true)
	check.eq(g.explosion, 1); check.eq(g.vicinitybreak, 1)
end)
check.run("gb_b_stats", function()
	local b = Abil.b_stats({ [90] = true, [94] = true, [177] = true, [180] = true })
	check.eq(b[94], true); check.eq(b[180], true); check.eq(b[90], nil); check.eq(b[177], nil)
	check.eq(next(Abil.b_stats(nil)), nil, "nil -> empty")
	check.eq(next(Abil.ground_stats({ [94] = true, [180] = true })), nil, "not stage A's")
end)
check.run("gb_move_of", function()
	check.eq(Abil.move_of("a315"), "explosion"); check.eq(Abil.move_of("a319"), "vicinitybreak")
end)

-- abilities_c task 1: the six condition moves (Upper Slash, Finishing Leap, Horizontal Slash, Counterguard, Retaliating Slash, Magnet Burst)
local GC = { upperslash = { 137, 18, 4, "a310" }, finishingleap = { 267, 95, 5, "a316" }, horizontalslash = { 271, 99, 2, "a342" },
	counterguard = { 268, 96, 4, "a320" }, retaliatingslash = { 273, 101, 3, "a321" }, magnetburst = { 561, 179, 3, "a346" } }
check.run("gc_defs", function()
	for name, w in pairs(GC) do
		local d = Abil.DEFS[name]
		check.eq(d.item, w[1], name .. " item"); check.eq(d.stat, w[2], name .. " stat")
		check.eq(d.ap, w[3], name .. " ap"); check.eq(d.motion, w[4], name .. " motion")
		check.eq(d.cat, "action", name .. " cat"); check.eq(d.feature, "abilities_c", name .. " feature (ability screen row)")
		check.eq(Abil.C_MOTIONS[w[4]], true, name .. " C_MOTIONS"); check.eq(Abil.C_STATS[w[2]], true, name .. " C_STATS")
		check.eq(Abil.by_item(w[1]), name, name .. " by_item")
	end
	check.eq(#Abil.STAGE_C, 6, "STAGE_C size")
end)
check.run("gc_stats_each", function()
	for name, w in pairs(GC) do
		local st = Abil.limits({ [name] = 1 }).stats
		check.eq(st[w[2]], true, name); check.eq(next(st, next(st)), nil, name .. ": one stat")
	end
end)
check.run("gc_gate_off", function()
	local g = Abil.gate_c({ upperslash = 1, counterguard = 1, magnetburst = 1, slapshot = 1, explosion = 1 }, false)
	check.eq(g.upperslash, 0); check.eq(g.counterguard, 0); check.eq(g.magnetburst, 0)
	check.eq(g.slapshot, 1, "stage A kept"); check.eq(g.explosion, 1, "stage B kept")
end)
check.run("gc_gate_on", function()
	local g = Abil.gate_c({ upperslash = 1, counterguard = 1 }, true)
	check.eq(g.upperslash, 1); check.eq(g.counterguard, 1)
end)
check.run("gc_c_stats", function()
	local c = Abil.c_stats({ [18] = true, [90] = true, [96] = true, [97] = true, [94] = true })
	check.eq(c[18], true); check.eq(c[96], true); check.eq(c[90], nil); check.eq(c[97], nil); check.eq(c[94], nil)
	check.eq(next(Abil.c_stats(nil)), nil, "nil -> empty")
end)
check.run("gc_move_of", function()
	for name, w in pairs(GC) do check.eq(Abil.move_of(w[4]), name) end
	check.eq(Abil.move_of("a300"), nil)
end)

-- Trinity Limit alone (plan 2026-12-29-trinity.md T2)
check.run("trinity_defs", function()
	for name, w in pairs({ trinitylimit = { 198, 5, "action" }, combinationboost = { 400, 4, "support" } }) do
		local d = Abil.DEFS[name]
		check.eq(d.item, w[1], name); check.eq(d.ap, w[2], name); check.eq(d.cat, w[3], name); check.eq(d.feature, "trinity", name .. ": only with the switch"); check.eq(d.max or 1, 1, name)
		check.eq(Abil.by_item(w[1]), name)
	end
	check.eq(Abil.by_item(390), "comboboost", "Combo Boost is another one")
	local a, b = Abil.limits({}), Abil.limits({ trinitylimit = 1, combinationboost = 1 })
	for k, v in pairs(a) do if type(v) ~= "table" then check.eq(b[k], v, "no combo changes: " .. k) end end
	check.eq(next(b.stats), nil)
end)
check.run("trinity_rows_only_with_the_switch", function()
	local AbilMenu = require("kh2sora.core.abilmenu")
	local on
	local ctx = { ap_max = 100, cost = function(n) return Abil.DEFS[n].ap end, level = function(n) return (Abil.DEFS[n].feature ~= "trinity" or on) and 1 or 0 end }
	local function rows() local out = {}; for _, r in ipairs(AbilMenu.rows(AbilMenu.new_loadout({}), ctx, function() return 0 end)) do out[r.name] = r.cat end return out end
	local r = rows(); check.eq(r.trinitylimit, nil); check.eq(r.combinationboost, nil); check.eq(r.comboboost, "support")
	check.eq(select(2, AbilMenu.request(AbilMenu.new_loadout({}), { name = "trinitylimit", on = true }, ctx)), "off")
	on = true; r = rows(); check.eq(r.trinitylimit, "action"); check.eq(r.combinationboost, "support")
end)
