-- A boss's hit on a fighter (plan 3 Task 4): which atkp row, how much KH2 damage, what the hurt path gets. Pure: no GMod
-- globals. Under GMod: include("kh2sora/core/bosshits.lua") (sv_boss.lua); LuaJIT: require("kh2sora.core.bosshits").
--
--   BossHits.row(atkp, id, sub) -> row | nil   KH2 finds an attack's row by (Id, SubId) (EXE): the gen's
--       atkp[id].subs[sub] (builder/gmod/bossdata.py, DATA 00battle atkp); no such sub = the id's top row (SubId 0, or its
--       first). Roxas' subs differ (1971: Power 150 / 50, DATA).
--   BossHits.kills(row) -> bool | nil   may this attack take a boss's last HP: the row's Flags bit 0x20 (D-BOSS-60); nil = the row has no Flags
--   BossHits.damage(power, boss, def[, general]) -> KH2 damage   EXE (the attacker's sheet, the victim's sheet):
--       stat = the attacker's Strength (sheet +0x188; atkp CriticalAdjust 1 = +0x18A: none of Roxas' rows, DATA) - the
--       victim's Defense (+0x18C); stat = min(stat, the attacker's MaxStrength (+0x198, DATA lvpm column 4)), then
--       max(stat, its MinStrength (+0x19C, lvpm column 5)); damage = ceil(elem x rate x Power x stat / 1e6) with the
--       victim's element byte (+0x1A8 + atkp Element) and +0x1AE. boss = {str, max, min} (his sheet), def = the fighter's
--       Defense, general = his +0x1AE in % (nil = 100), both with the armour he counts as wearing (BossHits.worn). The player's own clamp words +0x1A0 / +0x1A4 are
--       99999 / 1 (EXE): they do nothing. GUESS: nor does the low-HP byte (+0x204). The element byte is 100 (Roxas' rows are all Element 0, DATA);
--       the difficulty scale after it is the caller's (sv_boss.lua, sv_mobhit.lua: core/difficulty.lua). A stat at or below 0 = no damage (KH2's own clamp then decides: the MinStrength).
--       Two branches of EXE are not taken (fix round 1): the attacker bonus (attacker obj+0x6C8 bit 2 set and
--       +0x1C0 > 0 adds the damage record's +0x56 to the stat; GUESS: never set for Roxas, not traced where it is set)
--       and the other formulas of atkp Type 5 (a % of the victim's HP) and Type 6 (no damage): Roxas has no Type 5 / 6
--       row (DATA atkp: his rows are Type 0 / 1), so damage() is the Type 0 / 1 formula only.
--   BossHits.worn(mode, def) -> Defense, general   a fighter's sheet with BossHits.ARMOUR[mode] on (D-BOSS-38): KH2 adds each item's Defense to
--       +0x18C and multiplies its general resistance into +0x1AE, item after item in slot order, each step (byte x last + 99) / 100 in
--       whole numbers (EXE, called by EXE)
--   BossHits.frail(boss, mode, stats, top) -> bool   a Sora of a lower level (SoraLevel.stats) who stands at most half as many of his blows as one of
--       the top level does, health and Defense together: sv_boss.lua tells the spawner of a Data fight (ours)
--   BossHits.armour_line(mode, def) -> text for the log | nil
--   BossHits.rehit_sub(atkp, id, n) -> SubId   the row of a fighter's n-th hit by one attack (n = hits already landed, 0 =
--       first): the last of the id's rows whose SubId high byte is 0 and low byte <= n (EXE; its Switch
--       column is not in the gen: taken as 0, GUESS-light). No subs = 0.
--   BossHits.bracket(ent, row, pos) -> KH2Sora.BossAtk   what sv_hurt.lua reads while the boss's hit is taken: react,
--       ks1, ks2 (DATA atkp EnemyReaction, KnockbackStrength1 / 2), unguardable = atkp Type 1 (DATA; KH2's table EXE
--       EXE: a Type 1 attack meets no Guard / deflect window, only Type 3 = the Reflect spell and the Aerial
--       Recovery bubble; core/guard.lua's "magic" rule), pos = where the attack is (GMod; the Guard's front test).
--       sv_hurt.lua writes back .blocked (the Guard / Reflect / Leaf kind) or .refused (invulnerable frames).
local BossHits = {}

function BossHits.row(atkp, id, sub)
	local top = atkp and atkp[id]
	if not top then return nil end
	local s = top.subs and top.subs[sub or 0]
	return s or top
end

function BossHits.kills(row)
	if not row.flags then return nil end
	return math.floor(row.flags / 32) % 2 == 1
end

function BossHits.rehit_sub(atkp, id, n)
	local top = atkp and atkp[id]
	local best = 0
	for k in pairs(top and top.subs or {}) do
		if k < 256 and k <= (n or 0) and k > best then best = k end
	end
	return best
end

function BossHits.damage(power, boss, def, general)
	power = power or 0
	if power <= 0 then return 0 end
	boss = boss or {}
	local stat = (boss.str or 0) - (def or 0)
	if boss.max then stat = math.min(stat, boss.max) end
	if boss.min then stat = math.max(stat, boss.min) end
	if stat <= 0 then return 0 end
	local ELEM = 100 -- the victim's element byte (see the header)
	return math.floor((ELEM * (general or 100) * power * stat + 999999) / 1000000) -- ceil, EXE
end

-- What Sora counts as wearing in a boss fight, in slot order (our choice, 2026-12-22). Items: DATA 03system item + stat rows
-- (Defense, general resistance in %: 100 = none). Slots: one from the start + one each from Beast (Beast's Castle, first visit), Demyx
-- (Hollow Bastion, second) and Vexen's Absent Silhouette (Agrabah, optional): DATA bons rewards 12, 28, 64; the fights of 12 and 28 DATA msn
-- (byte 0x0D: BB03_MS103, HB04_MS403), of 64 PUBLIC (khwiki Bonus Level)
--   data: all four slots. The set that gives the Data fight's video, 8 HP for a blow of 100 and 2 for 25 (it fits; that the player wore it
--     is not proven). In the last slot the Grand Ribbon makes 48 % and 9 HP; in any other 47 % and 8
--   story: the three slots every player has at Roxas. Power Band: synthesis (PUBLIC), Protect Belt: Pain & Panic Cup (PUBLIC), Gaia Belt: a
--     chest of Space Paranoids (DATA trsr). 7 HP for 100 = the Story video
BossHits.ARMOUR = {
	data = { { name = "Grand Ribbon", def = 4, general = 75, n = 1 }, { name = "Ribbon", def = 4, general = 85, n = 3 } },
	story = { { name = "Power Band", def = 4, general = 100, n = 1 }, { name = "Protect Belt", def = 3, general = 100, n = 1 },
		{ name = "Gaia Belt", def = 3, general = 100, n = 1 } },
}
function BossHits.worn(mode, def)
	def = def or 0
	local general = 100
	for _, i in ipairs(BossHits.ARMOUR[mode] or {}) do
		for _ = 1, i.n do def, general = def + i.def, math.floor((i.general * general + 99) / 100) end
	end
	return def, general
end
function BossHits.frail(boss, mode, stats, top)
	local function stands(s) return s.hp / math.max(1, BossHits.damage(100, boss, BossHits.worn(mode, s.def))) end
	return stats ~= nil and top ~= nil and stats.level < top.level and type(stats.hp) == "number" and type(top.hp) == "number" and stands(stats) * 2 <= stands(top)
end
function BossHits.armour_line(mode, def)
	if not BossHits.ARMOUR[mode] then return nil end
	local names = {}
	for _, i in ipairs(BossHits.ARMOUR[mode]) do names[#names + 1] = i.n .. " " .. i.name end
	local d, g = BossHits.worn(mode, def)
	return ("armour def=%d general=%d%% (%s)"):format(d, g, table.concat(names, ", "))
end

-- What the struck one's own bank plays (EXE, before anything else of the hit; one immune to it: nothing): cue 0 or 1 in turn, 2 more for a blow. group = the attack's own
-- reaction by BossObj.REACT_GROUP, n = how many times he was heard before -> cue | nil: an attack without a reaction
local CRY = { [1] = 0, [3] = 0, [5] = 0, [4] = 2 }
function BossHits.cry(group, n) return CRY[group] and CRY[group] + n % 2 end

function BossHits.bracket(ent, row, pos)
	row = row or {}
	return { ent = ent, react = row.react or 0, ks1 = row.ks1 or 0, ks2 = row.ks2 or 0, type = row.type or 0,
		unguardable = row.type == 1, pos = pos }
end

-- where a Guard sees the attack come from (its front test): a blow of his body or weapon (a motion window, r.motion) from him, wherever the
-- blade touches (nil = the attacker's own place; EXE YS::ATTACK +0x10 = EXE: the target's place minus its owner's); an attack of his
-- script from where it is (EXE YS::ATTACK_MAGIC +0x10 = EXE). A long blade's place lies beyond who is struck: as if from behind (decided, 2026-12-29)
function BossHits.guard_from(r, at)
	if r and r.motion then return nil end
	return at
end

return BossHits
