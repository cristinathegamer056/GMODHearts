-- Tests for core/abilmenu.lua (HUD H4 task 15): the loadout, KH2's AP rule, trims, requests. Made-up costs.
local check = require("lib.check")
local AbilMenu = require("kh2sora.core.abilmenu")
local COST = { aerialsweep = 2, aerialfinish = 3, aircomboplus = 4, combomaster = 4, dodgeroll = 3, highjump = 2, aerialdodge = 3, quickrun = 2, slapshot = 1, aerialdive = 2 }
local LEVEL = { dodgeroll = 3, highjump = 0, aerialdodge = 0, quickrun = 0, slapshot = 0 }
local function ctxOf(max, level)
	return { cost = function(n) return COST[n] end, ap_max = max, level = level or function(n) return LEVEL[n] or 1 end }
end
local ctx = ctxOf(10)
local OFF = { dodgeroll = 0, highjump = 0, aerialdodge = 0, quickrun = 0 } -- growth off: the plain rules without its 3 AP
local function on(lo, n, c) return AbilMenu.request(lo, { name = n, on = true }, c or ctx) end
local function off(lo, n, c) return AbilMenu.request(lo, { name = n, on = false }, c or ctx) end
local ORDER = { combomaster = 1, aerialfinish = 2, aerialsweep = 3, dodgeroll = 4, aircomboplus = 5 }
local function order(n) return ORDER[n] or 99 end

check.run("test_abilmenu_rule", function()
	local lo = AbilMenu.new_loadout(OFF)
	check.eq(on(lo, "aircomboplus"), true, "4"); check.eq(on(lo, "aircomboplus"), true, "8")
	local _, why = on(lo, "aerialfinish"); check.eq(why, "ap", "8 + 3 > 10")
	check.eq(on(lo, "aerialsweep"), true, "8 + 2 = 10 fits"); check.eq(AbilMenu.used(lo, ctx), 10, "used")
	check.eq(off(lo, "aircomboplus"), true, "one copy off"); check.eq(AbilMenu.used(lo, ctx), 6, "6"); check.eq(lo.set.aircomboplus, 1, "1 left")
end)

check.run("test_abilmenu_request_refusals", function()
	local lo = AbilMenu.new_loadout({ combomaster = 1, dodgeroll = 0, highjump = 0 })
	local before = AbilMenu.encode(lo)
	local function why(r, c) return select(2, AbilMenu.request(lo, r, c or ctx)) end
	check.eq(why({ name = "nope", on = true }), "unknown", "unknown"); check.eq(why({ on = true }), "unknown", "no name")
	check.eq(why({ name = "combomaster", on = true }), "max", "max 1"); check.eq(why({ name = "aerialdive", on = false }), "none", "none on")
	check.eq(why({ name = "highjump", on = true }), "level0", "growth not learned"); check.eq(why({ name = "slapshot", on = true }), "off", "its feature is off")
	check.eq(why({ name = "aerialspiral", on = true }), "nocost", "not in the bake")
	check.eq(AbilMenu.encode(lo), before, "unchanged")
end)

check.run("test_abilmenu_start_set", function() -- from the ConVars: growth on unless said otherwise
	local lo = AbilMenu.new_loadout({ aircomboplus = 9, aerialsweep = 0, ghost = 2 })
	check.eq(lo.set.aircomboplus, 3, "no more copies than exist"); check.eq(lo.set.ghost, nil, "unknown name")
	check.eq(AbilMenu.growth_on(lo.set, "dodgeroll"), true, "growth on"); check.eq(AbilMenu.growth_on({}, "dodgeroll"), true, "missing = on")
	check.eq(AbilMenu.used(lo, ctx), 15, "3 x 4 + roll 3; High Jump level 0 costs nothing")
end)

check.run("test_abilmenu_trim_order", function()
	local lo = AbilMenu.new_loadout(OFF)
	for _, n in ipairs({ "aerialsweep", "aircomboplus", "aerialfinish" }) do on(lo, n) end
	local gone = AbilMenu.trim(lo, ctxOf(5)); check.eq(table.concat(gone, ","), "aerialfinish,aircomboplus", "from the end")
	local l2 = AbilMenu.new_loadout({}); AbilMenu.request(l2, { name = "aerialfinish", on = true }, ctxOf(99))
	local u = AbilMenu.used(l2, ctxOf(99)); local out = AbilMenu.trim(l2, ctxOf(u - 1), { dodgeroll = true })
	check.eq(table.concat(out, ","), "dodgeroll", "a row that is new comes off first"); check.eq(l2.set.aerialfinish, 1, "not the last pick")
	check.eq(#AbilMenu.trim(l2, ctxOf(0), { dodgeroll = true }) > 0 and l2.set.aerialfinish, nil, "then the rest from the end")
	check.eq(lo.set.aerialsweep, 1, "first kept"); check.eq(#AbilMenu.trim(lo, ctxOf(5)), 0, "fits now")
end)

check.run("test_abilmenu_trim_growth", function() -- a trimmed growth row = that player's level 0
	local lo = AbilMenu.new_loadout({})
	AbilMenu.trim(lo, ctxOf(0)); check.eq(AbilMenu.growth_on(lo.set, "dodgeroll"), false, "off")
	check.eq(AbilMenu.growth_on(lo.set, "highjump"), true, "not learned: costs nothing, stays")
end)

check.run("test_abilmenu_hidden_costs_nothing", function() -- an equipped ability whose feature goes off: no row, no AP, back later
	local yes = function() return 1 end
	local lo = AbilMenu.new_loadout(OFF)
	on(lo, "slapshot", ctxOf(10, yes)); on(lo, "combomaster", ctxOf(10, yes))
	check.eq(AbilMenu.used(lo, ctx), 4, "only Combo Master counts")
	for _, r in ipairs(AbilMenu.rows(lo, ctx, order)) do check.eq(r.name ~= "slapshot", true, "no row") end
	AbilMenu.trim(lo, ctxOf(0)); check.eq(lo.set.slapshot, 1, "a trim leaves what costs nothing")
	check.eq(AbilMenu.used(lo, ctxOf(10, yes)), 1, "counts again")
end)

check.run("test_abilmenu_rows_order", function()
	local lo = AbilMenu.new_loadout({ aircomboplus = 1 })
	local r = AbilMenu.rows(lo, ctx, order)
	check.eq(r[1].cat, "action", "action first"); check.eq(r[1].name, "aerialfinish", "03system's order"); check.eq(r[#r].cat, "support", "support last")
	local n, onN, growth = 0, 0, 0
	for _, row in ipairs(r) do
		if row.name == "aircomboplus" then n = n + 1; if row.on then onN = onN + 1 end; check.eq(row.copy, n, "copy") end
		if row.cat == "growth" then growth = growth + 1; check.eq(row.on, true, "roll on"); check.eq(row.cost, 3, "cost") end
		check.eq(row.grey, not row.on and 7 + row.cost > 10, row.name .. " grey = too dear")
	end
	check.eq(n, 3, "3 copy rows"); check.eq(onN, 1, "one on"); check.eq(growth, 1, "one growth row; level 0 hidden")
	check.eq(#AbilMenu.rows(AbilMenu.new_loadout({}), { cost = function() end, ap_max = 1, level = ctx.level }, order), 0, "no bake: no rows")
end)

check.run("test_abilmenu_load_partial", function()
	local lo = AbilMenu.new_loadout({ combomaster = 1 })
	local kept = AbilMenu.load(lo, { { "dodgeroll", 0 }, { "aircomboplus", 2 }, { "ghost", 1 }, { "aerialfinish", 1 }, { "aerialsweep", 1 } }, ctx)
	check.eq(kept, 3, "4 + 4, ghost skipped, 3 refused, 2 fits"); check.eq(lo.set.aerialfinish or 0, 0, "refused")
	check.eq(lo.set.combomaster or 0, 0, "the list replaces the set"); check.eq(AbilMenu.growth_on(lo.set, "dodgeroll"), false, "off stays off")
	AbilMenu.load(lo, { { "aerialsweep", 1 } }, ctx); check.eq(AbilMenu.growth_on(lo.set, "dodgeroll"), true, "not mentioned: on when it fits")
	AbilMenu.load(lo, { { "aircomboplus", 2 } }, ctx); check.eq(AbilMenu.growth_on(lo.set, "dodgeroll"), false, "8 + 3: it does not fit")
	check.eq(AbilMenu.growth_on(lo.set, "highjump"), true, "not learned yet: on for later")
	check.eq(AbilMenu.load(lo, { { "aircomboplus", 200 }, { "combomaster", -1 }, { 5 }, 7 }, ctxOf(99)), 3, "no more than exist, junk skipped")
end)

check.run("test_abilmenu_string", function()
	local lo = AbilMenu.new_loadout(OFF)
	on(lo, "combomaster"); on(lo, "aircomboplus")
	local s = AbilMenu.encode(lo); check.eq(s:find("539=1") < s:find("163=1"), true, "equip order"); check.eq(s:find("564=0") ~= nil, true, "growth off is written")
	local set, list = AbilMenu.decode(s)
	check.eq(set.aircomboplus, 1, "round trip"); check.eq(set.dodgeroll, 0, "growth off"); check.eq(#list, 6, "2 abilities, 4 growth rows")
	local b = AbilMenu.new_loadout({}); AbilMenu.load(b, list, ctx); check.eq(AbilMenu.encode(b), s, "a load gives the same string")
	check.eq(AbilMenu.decode("163=x"), nil, "bad count"); check.eq(AbilMenu.decode("=,=="), nil, "junk"); check.eq(AbilMenu.decode(""), nil, "empty")
	check.eq(AbilMenu.decode(("163=1,"):rep(500)), nil, "absurdly long"); check.eq(AbilMenu.decode("163=9").aircomboplus, 3, "copies capped")
	check.eq(AbilMenu.decode("9999=1,539=1").combomaster, 1, "unknown ids dropped")
	local all = {}; for _, n in ipairs(require("kh2sora.core.abil").menu_names()) do all[n] = 9 end
	check.eq(#AbilMenu.encode(AbilMenu.new_loadout(all)) < 350, true, "everything equipped is far from MAX_STRING (400) and NW2's limit")
	check.eq(AbilMenu.names(lo), "combomaster=1,aircomboplus=1,highjump=0,quickrun=0,aerialdodge=0,dodgeroll=0", "readable, for the logs")
end)

check.run("test_abilmenu_save", function() -- an answered pick goes into the player's saved list, not over it
	local S = AbilMenu.save
	check.eq(S("163=3,9999=2,158=1", "aircomboplus", 1, false), "163=1,9999=2,158=1", "down to what he sees"); check.eq(S("163=3,158=1", "aircomboplus", 2, true), "163=3,158=1", "up never takes copies away")
	check.eq(S("163=1", "aerialdive", 1, true), "163=1,560=1", "new at the end"); check.eq(S("163=1,560=1", "aircomboplus", 0, false), "560=1", "gone")
	check.eq(S("163=1", "dodgeroll", 0, false), "163=1,564=0", "growth says off"); check.eq(S("564=0,163=1", "dodgeroll", 1, true), "564=1,163=1", "and on")
	check.eq(S("163=3,269=1,158=1", "aerialdive", 1, true, { aircomboplus = 1, aerialrecovery = 1, aerialdive = 1 }), "158=1,560=1,163=3,269=1", "what this server cut goes behind the new pick")
	check.eq(S("163=1,9999=2,158=1", "aerialdive", 1, true, { aircomboplus = 1, aerialrecovery = 1, aerialdive = 1 }), "163=1,9999=2,158=1,560=1", "nothing cut: the order stays")
	check.eq(S("158=1,163=3,564=0", "aircomboplus", 2, true, { aircomboplus = 2, dodgeroll = 0, aerialrecovery = 1 }), "158=1,564=0,163=3", "more copies saved than it lets him have: behind the rest")
	check.eq(S("163=1,163=2", "aircomboplus", 0, false), "", "twice in the file"); check.eq(S("163=1", "ghost", 1, true), "163=1", "unknown")
end)

check.run("test_abilmenu_save_reload", function() -- the newer pick wins at the next become on the stricter server
	local ctx = { ap_max = 4, level = function() return 1 end, cost = function(n) return ({ aerialsweep = 2, aerialdive = 2, aerialspiral = 2, aerialfinish = 3 })[n] end }
	local function load(s) local lo = AbilMenu.new_loadout({}); AbilMenu.load(lo, select(2, AbilMenu.decode(s)), ctx); return lo end
	local s = "560=1,269=1,272=1,270=1" -- dive, sweep, finish, spiral: 4 AP takes the first two
	local lo = load(s); AbilMenu.request(lo, { name = "aerialdive", on = false }, ctx); s = AbilMenu.save(s, "aerialdive", 0, false, lo.set)
	AbilMenu.request(lo, { name = "aerialspiral", on = true }, ctx); s = AbilMenu.save(s, "aerialspiral", 1, true, lo.set)
	local now = load(s); check.eq(now.set.aerialspiral, 1, "his new pick"); check.eq(now.set.aerialsweep, 1, "what he kept"); check.eq(now.set.aerialfinish, nil, "the cut one waits"); check.eq(s:find("272=1", 1, true) ~= nil, true, "but is still saved")
end)

check.run("test_abilmenu_effective", function()
	local cv = { aircomboplus = 1 }
	check.eq(AbilMenu.effective(false, "163=3", cv).aircomboplus, 1, "off: the ConVars"); check.eq(AbilMenu.effective(true, "", cv).aircomboplus, 1, "no loadout yet")
	check.eq(AbilMenu.effective(true, "163=3", cv).aircomboplus, 3, "his own"); check.eq(AbilMenu.effective(true, "junk", cv).aircomboplus, 1, "broken: the ConVars")
	check.eq(AbilMenu.effective(true, "539=1", cv).aircomboplus or 0, 0, "his own has none")
	AbilMenu.effective(true, "163=3", cv).aircomboplus = 0; check.eq(AbilMenu.effective(true, "163=3", cv).aircomboplus, 3, "a caller may change its table")
end)

-- the starting set at the default limit, with KH2's own AP costs (core/abil.lua; growth: DATA 03system)
local Abil = require("kh2sora.core.abil")
local REAL = { dodgeroll = 3, highjump = 2, quickrun = 2, aerialdodge = 3, aerialrecovery = 2, aircomboplus = 1, finishingplus = 5, negativecombo = 2, combomaster = 4 }
local function realCtx(max) return { ap_max = max, level = function() return 1 end, cost = function(n) return REAL[n] or Abil.DEFS[n].ap end } end
local function every() local s = {}; for _, n in ipairs(Abil.menu_names()) do s[n] = 1 end; s.negativecombo, s.berserkcharge, s.trinitylimit, s.combinationboost = 0, 0, 0, 0; return s end
local GROWTH = { "dodgeroll", "highjump", "quickrun", "aerialdodge" }

check.run("test_abilmenu_start_fits", function()
	check.eq(AbilMenu.used(AbilMenu.new_loadout(every()), realCtx(68)), 124, "all of it")
	local lo = AbilMenu.start(every(), realCtx(68)); check.eq(AbilMenu.used(lo, realCtx(68)), 68); check.eq(#AbilMenu.trim(lo, realCtx(68)), 0, "fits")
	for _, n in ipairs({ "aerialrecovery", "leafbracer", "counterguard", "secondchance", "oncemore", "comboplus", "guardbreak", "explosion", "aerialfinish", "finishingplus" }) do check.eq(lo.set[n], 1, n) end
	for max = 0, 130 do
		local l, c = AbilMenu.start(every(), realCtx(max)), realCtx(max)
		check.eq(AbilMenu.used(l, c) <= max, true, max)
		local want = 0
		for _, n in ipairs(GROWTH) do if want + REAL[n] <= max then want = want + REAL[n]; check.eq(l.set[n], 1, n .. " at " .. max) end end
	end
	check.eq(AbilMenu.encode(AbilMenu.start(every(), realCtx(124))):find("=0", 1, true), nil, "room for all")
	local s = every(); s.dodgeroll = 0; check.eq(AbilMenu.start(s, realCtx(68)).set.dodgeroll, 0, "a set without it")
	local seen = {}; for _, n in ipairs(Abil.START) do check.eq(Abil.DEFS[n] ~= nil and Abil.DEFS[n].cat ~= nil and not seen[n], true, n); seen[n] = true end
end)

check.run("test_abilmenu_growth_last", function() -- a lower limit: his own picks from the end, what he moves with after all the rest
	local lo = AbilMenu.new_loadout({ dodgeroll = 0, highjump = 0, quickrun = 0, aerialdodge = 0 })
	for _, n in ipairs({ "guardbreak", "dodgeroll", "explosion", "highjump" }) do on(lo, n, realCtx(99)) end -- 3 3 3 2
	check.eq(table.concat(AbilMenu.trim(lo, realCtx(8)), ","), "explosion"); check.eq(table.concat(AbilMenu.trim(lo, realCtx(5)), ","), "guardbreak")
	check.eq(table.concat(AbilMenu.trim(lo, realCtx(3)), ","), "highjump"); check.eq(lo.set.dodgeroll, 1)
	-- the same for a saved list on a stricter server: the growth abilities it names keep their place, its order stays
	local l = AbilMenu.new_loadout({})
	AbilMenu.load(l, { { "guardbreak", 1 }, { "explosion", 1 }, { "dodgeroll", 1 }, { "quickrun", 0 }, { "highjump", 0 }, { "aerialdodge", 0 } }, realCtx(6))
	check.eq(table.concat(l.order, ","), "guardbreak,dodgeroll")
	AbilMenu.load(l, { { "guardbreak", 1 }, { "explosion", 1 }, { "dodgeroll", 0 }, { "quickrun", 0 }, { "highjump", 0 }, { "aerialdodge", 0 } }, realCtx(6))
	check.eq(table.concat(l.order, ","), "guardbreak,explosion", "switched off in it: no place kept")
end)

check.run("test_abilmenu_lost", function()
	local lv = function(n) return n == "slapshot" and 0 or 1 end
	check.eq(table.concat(AbilMenu.lost({ aircomboplus = 3, slapshot = 1, dodgeroll = 1, explosion = 1 }, { aircomboplus = 2, explosion = 1, dodgeroll = 0 }, lv), ","), "aircomboplus,dodgeroll")
	check.eq(#AbilMenu.lost({ dodgeroll = 0 }, { combomaster = 1 }, lv), 0)
end)
