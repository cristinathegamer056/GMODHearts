-- Tests for core/mpabil.lua (magic 2 tasks 5 and 7): the MP abilities' sums and the three element Boosts; their rows in core/abil.lua.
local check = require("lib.check")
local MpAbil = require("kh2sora.core.mpabil")
local Abil = require("kh2sora.core.abil")
local MP = require("kh2sora.core.mp")
local Strike = require("kh2sora.core.strike")
local Params = require("kh2sora.core.params")
local run = check.run

run("test_mprage_edges", function()
	check.eq(MpAbil.rage(20, 100, 1), 15) check.eq(MpAbil.rage(20, 100, 2), 30)
	check.eq(MpAbil.rage(0, 100, 1), 0) check.eq(MpAbil.rage(-5, 100, 1), 0, "a heal is no hit")
	check.eq(MpAbil.rage(20, 100, 0), 0) check.eq(MpAbil.rage(20, 100, nil), 0) check.eq(MpAbil.rage(20, 0, 1), 0)
	check.eq(MpAbil.rage(1, 100, 1), 0, "floor(0.75)") check.eq(MpAbil.rage(4, 100, 1), 3, "exactly 3")
	check.eq(MpAbil.lost(500, 30, -470), 30, "never more than he had") check.eq(MpAbil.rage(MpAbil.lost(500, 30, -470), 100, 1), 22)
	check.eq(MpAbil.lost(20, 100, 80), 20) check.eq(MpAbil.lost(20, 100, 95), 5, "the armour took the rest")
	check.eq(MpAbil.lost(20, 100, 100), 0) check.eq(MpAbil.lost(20, nil, 60), 20, "HP before unknown: the damage") check.eq(MpAbil.lost(-3, nil, 60), 0)
end)

run("mp_gain: never past the max, nothing while charging", function()
	local m = MP.new(100)
	MP.spend(m, 50)
	check.eq(MP.gain(m, 15), 15) check.eq(m.mp, 65) check.eq(MP.gain(m, 500), 35) check.eq(m.mp, 100) check.eq(MP.gain(m, 5), 0)
	MP.spend(m, MP.ALL)
	check.eq(MP.gain(m, 15), 0) check.eq(m.mp, 0) check.eq(MP.charging(m), true)
end)

run("test_haste_sum", function()
	check.eq(MpAbil.rate({}), 1) check.eq(MpAbil.rate(nil), 1)
	check.near(MpAbil.rate({ mphaste = 1 }), 1.25, 1e-9) check.near(MpAbil.rate({ mphastera = 1 }), 1.5, 1e-9)
	check.near(MpAbil.rate({ mphastega = 1 }), 1.75, 1e-9) check.near(MpAbil.rate({ mphaste = 2, mphastega = 1 }), 2.25, 1e-9)
	local m, n = MP.new(100), 0
	MP.spend(m, MP.ALL)
	while MP.charging(m) do MP.tick(m, 1, nil, MpAbil.rate({ mphastega = 1 })) n = n + 1 end
	check.eq(n, 1715, "3000 / 1.75 GFR")
end)

run("test_berserk", function()
	check.eq(MpAbil.berserk({ berserkcharge = 1 }, true), 2) check.eq(MpAbil.berserk({ berserkcharge = 1 }, false), 0)
	check.eq(MpAbil.berserk({}, true), 0) check.eq(MpAbil.berserk(nil, true), 0)
	check.eq(MpAbil.berserk({ berserkcharge = 2 }, true), 4, "added per copy (EXE: a byte sum)")
	local row = { power = 100, stat = 0 }
	local base = Strike.damage(row, false, 1)
	check.eq(MpAbil.with_str(row, 0), row, "nothing to add: the same row")
	check.eq((Strike.damage(MpAbil.with_str(row, 2), false, 1)), base + 2)
	check.eq(row.str_add, nil, "the gen row is never written")
	check.eq((Strike.damage(MpAbil.with_str({ power = 100, stat = 1 }, 2), false, 1)), (Strike.damage({ power = 100, stat = 1 }, false, 1)), "a spell uses Magic")
end)

run("test_mpabil_drive_rate", function()
	check.eq(MpAbil.drive_rate(true, true), true) check.eq(MpAbil.drive_rate(true, false), false) check.eq(MpAbil.drive_rate(false, true), false)
end)

run("test_mpabil_defs / test_boost_defs", function()
	for name, w in pairs({ mprage = { 412, 124, 3 }, mphaste = { 413, 125, 3 }, mphastera = { 421, 135, 4 }, mphastega = { 422, 136, 5 },
		leafbracer = { 402, 114, 1 }, berserkcharge = { 395, 107, 5 }, fireboost = { 408, 120, 3 }, blizzardboost = { 409, 121, 4 },
		thunderboost = { 410, 122, 5 } }) do
		local d = Abil.DEFS[name]
		check.eq(d.item, w[1], name) check.eq(d.stat, w[2], name) check.eq(d.ap, w[3], name)
	end
	check.eq(#Abil.STAGE_MP, 9)
end)

run("test_gate_mp", function()
	local set = { comboplus = 1 }
	for _, n in ipairs(Abil.STAGE_MP) do set[n] = 2 end
	check.eq(Abil.gate_mp(set, true), set) check.eq(set.mprage, 2)
	Abil.gate_mp(set, false)
	for _, n in ipairs(Abil.STAGE_MP) do check.eq(set[n], 0, n) end
	check.eq(set.comboplus, 1)
end)

run("test_boost_element / copies", function()
	local b = MpAbil.boost
	check.eq(b({ fireboost = 1 }, 1), 120)
	for _, e in ipairs({ 2, 3, 0, 4, 5 }) do check.eq(b({ fireboost = 1 }, e), 100, "element " .. e) end
	check.eq(b({ fireboost = 1 }, nil), 100) check.eq(b(nil, 1), 100) check.eq(b({}, 1), 100)
	check.eq(b({ blizzardboost = 1 }, 2), 120) check.eq(b({ blizzardboost = 1 }, 1), 100)
	check.eq(b({ thunderboost = 1 }, 3), 120) check.eq(b({ thunderboost = 1 }, 2), 100)
	check.eq(b({ fireboost = 2 }, 1), 140) check.eq(b({ fireboost = 3 }, 1), 160)
	check.eq(Params.elementUp.value, 20)
end)

run("test_boost_strike: the last step, rounded up", function()
	local function k(dmg, pct) return (MpAbil.boosted(dmg, dmg * 2, pct, 2)) end
	check.eq(k(10, 120), 12) check.eq(k(11, 120), 14, "13.2 rounded up") check.eq(k(10, 140), 14) check.eq(k(0, 120), 0) check.eq(k(15, 120), 18, "after Anti's x1.5")
	local kh2, gmod = MpAbil.boosted(10, 20, 120, 2)
	check.eq(kh2, 12) check.eq(gmod, 24, "the HP scale as before")
	kh2, gmod = MpAbil.boosted(10, 3.5, 100, 2)
	check.eq(kh2, 10) check.eq(gmod, 3.5, "100 %: the numbers as they are")
end)
