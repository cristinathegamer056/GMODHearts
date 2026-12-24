-- The "Sora level" host setting (core/soralevel.lua; spec decision 14): KH2's own Strength / Defense / HP for a level,
-- from a gen table of the player's build (builder/gmod/soralevel.py), used both ways in boss fights. The gen table
-- here is made up (no KH2 data).
local check = require("lib.check")
local SoraLevel = require("kh2sora.core.soralevel")
local Damage = require("kh2sora.core.damage")
local Params = require("kh2sora.core.params")

local function fake()
	local lv = {}
	for l = 1, 99 do lv[l] = { str = 100 + l, mag = 200 + l, def = 300 + l } end
	return { v = 1, hp = 77, lv = lv }
end

check.run("stats(50) from a fake gen table: that level's Strength / Defense, the table's HP", function()
	SoraLevel.set(fake())
	local s = SoraLevel.stats(50)
	check.eq(s.str, 150); check.eq(s.def, 350); check.eq(s.hp, 77); check.eq(s.level, 50)
	check.eq(SoraLevel.stats(1).str, 101); check.eq(SoraLevel.stats(99).def, 399)
end)

check.run("a level outside 1..99 or not whole is clamped / rounded down; no number = the default (GUESS 50)", function()
	SoraLevel.set(fake())
	check.eq(SoraLevel.stats(0).level, 1); check.eq(SoraLevel.stats(250).level, 99); check.eq(SoraLevel.stats(12.7).level, 12)
	check.eq(SoraLevel.stats(nil).level, SoraLevel.DEFAULT); check.eq(SoraLevel.DEFAULT, 50)
end)

check.run("no build (no table, a broken one, a missing row): nil, so the fight uses the mod's normal numbers", function()
	SoraLevel.set(nil); check.eq(SoraLevel.stats(50), nil); check.eq(SoraLevel.ready(), false)
	SoraLevel.set({ v = 1, hp = 20 }); check.eq(SoraLevel.stats(50), nil, "no lv")
	local t = fake(); t.lv[50] = nil
	SoraLevel.set(t); check.eq(SoraLevel.stats(50), nil, "row missing"); check.eq(SoraLevel.stats(51).level, 51)
	SoraLevel.set(fake()); check.eq(SoraLevel.ready(), true)
end)

check.run("both ways: a fighter's hit on the boss uses the level's Strength (+ the Keyblade), the boss's on him the level's Defense", function()
	SoraLevel.set(fake())
	local s = SoraLevel.stats(50) -- str 150, def 350
	check.eq(SoraLevel.to_boss(20, s, 3, 10), Damage.kh2(20, 153, 10))
	check.eq(SoraLevel.to_boss(20, s, nil, 10), Damage.kh2(20, 150 + Params.keyAttack.value, 10), "no Keyblade: the Kingdom Key's")
	check.eq(SoraLevel.to_sora(40, 400, s), Damage.kh2(40, 400, 350))
	-- no stats: exactly the mod's numbers (Damage.sora_str, Params.soraDef)
	check.eq(SoraLevel.to_boss(20, nil, 3, 10), Damage.kh2(20, Damage.sora_str(3), 10))
	check.eq(SoraLevel.to_sora(40, 400, nil), Damage.kh2(40, 400, Params.soraDef.value))
	check.eq(SoraLevel.to_boss(0, s, 3, 10), 0, "power 0 deals 0")
end)

check.run("a spell (atkp stat 1, CriticalAdjust 1) uses the level's Magic (+ the Keyblade's Magic) instead", function()
	SoraLevel.set(fake())
	local s = SoraLevel.stats(50)
	check.eq(s.mag, 250)
	check.eq(SoraLevel.to_boss(20, s, 4, 10, true), Damage.kh2(20, 254, 10))
	check.eq(SoraLevel.to_boss(20, s, nil, 10, true), Damage.kh2(20, 250 + Params.keyMag.value, 10))
	check.eq(SoraLevel.to_boss(20, nil, 4, 10, true), Damage.kh2(20, Damage.sora_mag(4), 10))
end)

-- boss fix wave A1 (user 2026-12-21: "Bonus HP up to that point"): the gen table's hpl[L] (plrp HP + the bonus levels
-- earned by level L, builder/gmod/soralevel.py) is the level's HP; an older table without hpl keeps plrp's at every level
check.run("A1: stats(L).hp = the gen's hpl[L]; no hpl (an older build) = plrp's HP", function()
	local t = fake()
	t.v, t.hpl = 2, {}
	for l = 1, 99 do t.hpl[l] = 20 + 5 * math.floor(l / 10) end
	SoraLevel.set(t)
	-- + 10: the two bonus levels he won as Roxas (bons CharacterId 14, the same save slot), from level 2 on
	check.eq(SoraLevel.stats(1).hp, 20); check.eq(SoraLevel.stats(2).hp, 30); check.eq(SoraLevel.stats(49).hp, 50); check.eq(SoraLevel.stats(99).hp, 75)
	check.eq(SoraLevel.stats(250).hp, 75, "clamped like the rest")
	t.hpl[50] = "x"
	check.eq(SoraLevel.stats(50).hp, 77, "a bad entry: plrp's")
	SoraLevel.set(fake())
	check.eq(SoraLevel.stats(50).hp, 77)
end)

check.run("D-BOSS-13: a finished Sora has KH2's 120; in Story Roxas' fight nobody has more than the 100 he can have by then", function()
	local t = fake()
	t.v, t.hp, t.hpl = 2, 20, {}
	for l = 1, 99 do t.hpl[l] = l == 1 and 20 or l <= 49 and 90 or 110 end -- a build's own numbers at these levels
	SoraLevel.set(t)
	check.eq(SoraLevel.stats(99).hp, 120)
	for _, l in ipairs({ 49, 50, 99 }) do
		local s = SoraLevel.stats(l, SoraLevel.STORY_AT)
		check.eq(s.hp, 100, "Story, level " .. l); check.eq(s.str, 100 + l, "Strength is the level's own"); check.eq(s.level, l)
	end
	SoraLevel.set(fake())
end)

check.run("weak(): Str + Keyblade - the boss's Defense under 10 warns (Data Roxas Def 51: Str 30 + 3 yes, Str 90 no); no stats / no Def = no warning", function()
	SoraLevel.set(fake())
	check.eq(SoraLevel.weak({ str = 30 }, nil, 51), true, "30 + 3 - 51 < 10")
	check.eq(SoraLevel.weak({ str = 58 }, nil, 51), false, "58 + 3 - 51 = 10: not under")
	check.eq(SoraLevel.weak({ str = 57 }, nil, 51), true)
	check.eq(SoraLevel.weak({ str = 90 }, 3, 51), false)
	check.eq(SoraLevel.weak(nil, nil, 51), false); check.eq(SoraLevel.weak({ str = 1 }, nil, 0), false)
	check.eq(SoraLevel.DATA_DEFAULT, 99)
end)

-- Task 10 fix 3: the boss's element bytes (his sheet +0x1A8 + atkp Element and +0x1AE; DATA enmp: Data Roxas 100 physical,
-- 25 fire / blizzard / thunder, Story 50) scale the hit as KH2's formula does: ceil(resA x resB x Power x stat / 1e6),
-- EXE. nil = 100 / 100 (the old numbers)
check.run("task 10 fix 3: the boss's element resistance: ceil(resA x resB x Power x stat / 1e6)", function()
	SoraLevel.set(fake())
	local s = SoraLevel.stats(50) -- mag 250
	check.eq(SoraLevel.to_boss(20, s, 4, 10, true, 25, 100), math.floor((25 * 100 * 20 * 244 + 999999) / 1000000),
		"a fire spell on Data Roxas: a quarter")
	check.eq(SoraLevel.to_boss(20, s, 4, 10, true, 25, 100), 13)
	check.eq(SoraLevel.to_boss(20, s, 4, 10, true), Damage.kh2(20, 254, 10), "no bytes: 100 / 100")
	check.eq(SoraLevel.to_boss(100, s, 3, 150, false, 100, 100), Damage.kh2(100, 153, 150), "physical 100: unchanged")
	check.eq(SoraLevel.to_boss(1, s, 3, 150, false, 25, 100), 1, "still rounded up: 1")
	check.eq(SoraLevel.to_boss(20, s, 4, 10, true, 0, 100), 0, "0 %: no damage")
end)

-- bossboost work: Berserk Charge on a fighter's hit on the boss (EXE: the attacker's +0x56 joins his Strength while
-- MP Charge runs, before the Defense and the stat clamp; a Strength row only, param_3 + 5 == 0)
check.run("to_boss: str_add (Berserk Charge) joins the Strength before the Defense; never a Magic row", function()
	SoraLevel.set(fake())
	local s = SoraLevel.stats(50)
	check.eq(SoraLevel.to_boss(100, s, 3, 10, false, nil, nil, 2), Damage.kh2(100, 155, 10))
	check.eq(SoraLevel.to_boss(100, s, 3, 10, false, 25, 100, 2), Damage.kh2(100, 155, 10, 25, 100), "inside the resistance's ceil")
	check.eq(SoraLevel.to_boss(100, s, 4, 10, true, nil, nil, 2), Damage.kh2(100, 254, 10), "a Magic row: no Berserk")
	check.eq(SoraLevel.to_boss(100, nil, 3, 10, false, nil, nil, 2), Damage.kh2(100, Damage.sora_str(3) + 2, 10), "no level table")
	check.eq(SoraLevel.to_boss(100, s, 3, 10, false, nil, nil, nil), Damage.kh2(100, 153, 10), "nil = none")
	SoraLevel.set(nil)
end)

check.run("advice(): the level only when a higher one is there and helps, else a much stronger Keyblade, else nothing", function()
	local lv = {}
	for l = 1, 99 do lv[l] = { str = math.min(52, 4 + math.floor(l / 2)), mag = 50, def = 50 } end
	SoraLevel.set({ v = 2, hp = 20, lv = lv })
	local function a(l, att, best) return SoraLevel.advice(SoraLevel.stats(l), att, 51, best) end
	lv[98] = { str = 52, mag = 50, def = 50 }; lv[99] = lv[98]
	check.eq(a(50, 3, 7), "level"); check.eq(a(50, 7, 7), "level")
	check.eq(a(98, 7, 7), nil, "98 has 99's Strength: a level more changes nothing")
	local w, k = a(99, 3, 7); check.eq(w, "keyblade", "never the level at 99"); check.eq(k, 2, "(52 + 7 - 51) / (52 + 3 - 51)")
	check.eq(a(99, 6, 7), nil, "8 against 7"); check.eq(a(99, 7, 7), nil); check.eq(a(99, 3, nil), nil, "no choice of Keyblades")
	check.eq(a(99, 0, 7), "keyblade")
	check.eq(SoraLevel.advice(SoraLevel.stats(99), 3, 26, 7), nil, "strong enough"); check.eq(SoraLevel.advice(nil, 3, 51, 7), nil)
	SoraLevel.set(fake())
end)

-- the boss's own floor and cap (BossFight.bounds) reach both kinds of hits and the advice
check.run("to_boss: the boss's floor and cap, for Strength and Magic, after Berserk Charge", function()
	SoraLevel.set(fake())
	local s = SoraLevel.stats(50) -- str 150, mag 250
	check.eq(SoraLevel.to_boss(100, s, 3, 150, false, nil, nil, nil, 9, 27), 9)
	check.eq(SoraLevel.to_boss(100, s, 3, 150, false, nil, nil, 7, 9, 27), 10, "3 + 7")
	check.eq(SoraLevel.to_boss(100, s, 3, 10, false, nil, nil, nil, 9, 27), 27)
	check.eq(SoraLevel.to_boss(100, s, 3, 252, true, nil, nil, nil, 9, 27), 9, "a spell too")
	SoraLevel.set(nil)
end)

check.run("reaction_up(): 50 % from level 33 on, by when every Sora has it; no level = none", function()
	SoraLevel.set(fake())
	check.eq(SoraLevel.reaction_up(SoraLevel.stats(32)), 0); check.eq(SoraLevel.reaction_up(SoraLevel.stats(33)), 50)
	check.eq(SoraLevel.reaction_up(SoraLevel.stats(99)), 50); check.eq(SoraLevel.reaction_up(nil), 0)
end)

-- the host's Power Boosts: KH2's item, +1 Strength each (EXE), 100 at the most
check.run("boosted(): Strength only, whole, 0 to 100; the advice counts them at a higher level too", function()
	SoraLevel.set(fake())
	local s = SoraLevel.boosted(SoraLevel.stats(50), 7)
	check.eq(s.str, 157); check.eq(s.mag, 250); check.eq(s.def, 350); check.eq(SoraLevel.stats(50).str, 150, "the table is left alone")
	check.eq(SoraLevel.boosted(SoraLevel.stats(50), 200).str, 250); check.eq(SoraLevel.boosted(SoraLevel.stats(50), -3).str, 150)
	check.eq(SoraLevel.boosted(SoraLevel.stats(50), nil).str, 150); check.eq(SoraLevel.boosted(nil, 7), nil)
	local lv = {}
	for l = 1, 99 do lv[l] = { str = l < 99 and 50 or 52, mag = 50, def = 50 } end
	SoraLevel.set({ v = 2, hp = 20, lv = lv })
	check.eq(SoraLevel.advice(SoraLevel.stats(50), 3, 51, nil), "level", "2 against 4")
	check.eq(SoraLevel.advice(SoraLevel.boosted(SoraLevel.stats(50), 5), 3, 51, nil), nil, "7 against 9")
	SoraLevel.set(fake())
end)

check.run("advice() with the floor and the cap: only what really makes his hits stronger, and by how much", function()
	local lv = {}
	for l = 1, 99 do lv[l] = { str = math.min(52, 4 + math.floor(l / 2)), mag = 50, def = 50 } end
	SoraLevel.set({ v = 2, hp = 20, lv = lv })
	local function a(l, att, def, best, lo, hi) return SoraLevel.advice(SoraLevel.stats(l), att, def, best, lo, hi) end
	check.eq(a(99, 3, 51, 7, 9, 27), nil, "9 with every Keyblade"); check.eq(a(20, 3, 51, 7, 9, 27), nil, "9 at every level")
	check.eq(a(20, 3, 26, 7, 6, 21), "level", "6 against 21 at the most")
	local w, k = a(99, 3, 51, 23, 9, 27); check.eq(w, "keyblade"); check.near(k, 24 / 9, 1e-9, "from the floor, not from 4")
	w, k = a(99, 3, 51, 60, 9, 27); check.near(k, 3, 1e-9, "never over the cap")
	SoraLevel.set(fake())
end)
