-- The "Sora level" host setting (plan 2 Task 7, spec decision 14): KH2's own Strength / Defense (and Magic, for spells) of
-- Sora at that level, used both ways in a boss fight (a fighter's hit on the boss, the boss's hit on a fighter), and his
-- HP at that level (boss fix wave A1, user 2026-12-21 "Bonus HP up to that point"; core/bosshp.lua makes it each
-- fighter's max health; D-BOSS-13). Pure: no GMod globals. Under GMod: include("kh2sora/core/soralevel.lua")
-- (sv_boss.lua owns the one instance and hands it the table); LuaJIT: require("kh2sora.core.soralevel").
--
-- Data: gen/soralevel.lua (builder/gmod/soralevel.py, from the player's own build, git-ignored) =
--   { v = 2, hp = <plrp Hp>, lv = { [L] = { str, mag, def } for L = 1..99 }, hpl = { [L] = <KH2 max HP> } }
--   lv[L] = DATA 00battle lvup character 1 (Sora), row L - 1 (99 rows; row 98 = level 99: kh2sora_ap_max's note);
--   hp = DATA 00battle plrp Character 1 Id 0 Hp; hpl[L] = hp + the HP of every bonus level (DATA 00battle bons) whose
--   fight's battle level (DATA btlv; which fight: DATA msn byte 0x0D, EXE) is under L (GUESS mapping, the
--   builder's header). A v1 table (no hpl, a build older than A1) = hp at every level.
-- No table (no build, or an old one) = stats() nil: the fight uses the mod's normal numbers (core/damage.lua) and
-- sv_boss.lua logs one "BOSS no soralevel" line.
--
--   SoraLevel.set(tbl)                    the gen table (nil = none)
--   SoraLevel.ready() -> bool
--   SoraLevel.stats(level[, at]) -> { str, mag, def, hp, level } | nil      level clamped to 1..99, rounded down; nil -> DEFAULT;
--       hp = KH2 max HP at that level: hpl + ROXAS_HP from level 2 on; at = the battle level of the story fight he is in (STORY_AT): no
--       more HP than the bonus levels before that fight give, whatever his level (KH2 ties them to fights, not to levels); nil = none
--   SoraLevel.boosted(stats, n) -> stats | nil   the same with the Strength of n Power Boosts, 0..100 (KH2's item, +1 each: EXE)
--   SoraLevel.reaction_up(stats) -> %   his Reaction Boost (one copy: +50 %, DATA 03system sstm ReactionDamageUp; which rows: Support.boost). Every
--       Sora learns it: with the sword at level 15, the shield 23, the staff 33 (DATA lvup, ability 392). Ours has no such choice, so from 33 on
--   SoraLevel.to_boss(power, stats, attack, boss_def[, magic, res_a, res_b, str_add, lo, hi]) -> KH2 damage of a fighter's hit on the boss
--       res_a / res_b (task 10 fix 3): the boss's element bytes, his sheet +0x1A8 + the row's atkp Element and +0x1AE (DATA
--       enmp; EXE), nil = 100
--       Strength = the level's + the Keyblade's Attack (attack nil = the Kingdom Key's); no stats: Damage.sora_str.
--       magic (atkp stat 1): the level's Magic + the Keyblade's Magic instead (no stats: Damage.sora_mag)
--       str_add (bossboost work): Berserk Charge's Strength while MP Charge runs (core/mpabil.lua; EXE adds the
--       attacker's +0x56 before the Defense), Strength rows only; nil = 0
--       lo / hi: the boss's own floor and cap of Strength - Defense, spells too (BossFight.bounds); nil = 1 / none
--   SoraLevel.to_sora(power, boss_str, stats) -> KH2 damage of the boss's hit on a fighter (the level's Defense; no
--       stats: Params.soraDef)
--   SoraLevel.weak(stats, attack, boss_def[, lo, hi]) -> bool
--   SoraLevel.advice(stats, attack, boss_def, best[, lo, hi]) -> "level" | "keyblade", k | nil   what a weak fighter can do about it: a higher level, when
--       there is one and it helps; else the strongest Keyblade he may choose (best = its Attack | nil), k times as much. Both count
--       what a hit really takes, the boss's floor and cap in it: the Data bosses' floor is 9, and Strength 52 + 0 to 7 - Defense 51 is under
--       it (DATA), so there every level and every Keyblade hits alike and there is nothing to say
-- Both: Damage.kh2 (Power x (Str - Def) / 100 rounded up, EXE).
local Damage, Params
if include then
	Damage, Params = include("kh2sora/core/damage.lua"), include("kh2sora/core/params.lua")
else
	Damage, Params = require("kh2sora.core.damage"), require("kh2sora.core.params")
end

local SoraLevel = {}

SoraLevel.DEFAULT = 50 -- GUESS (spec decision 14): matched to Story Roxas (level 49)
SoraLevel.LO, SoraLevel.HI = 1, 99 -- KH2's levels (DATA lvup: 99 rows)
SoraLevel.DATA_DEFAULT = 99 -- the Sora level of a Data fight (kh2sora_sora_level_data; user 2026-12-21): Data Roxas has Defense 51
SoraLevel.STORY_AT = 49 -- DATA btlv, The World That Never Was: Story Roxas is its first bonus level, his own and the later three come after
-- The bonus levels he won as Roxas (DATA bons CharacterId 14: RewardId 33 Twilight Thorn, 34 Axel, +5 each; msn TT34_MS304, TT20_MS603) are
-- Sora's: both characters are one save slot (EXE: 14 -> 1). hpl has only CharacterId 1's. 20 + 18 x 5 + 10 = KH2's 120
SoraLevel.ROXAS_HP = 10
SoraLevel.WEAK_MARGIN = 10 -- GUESS (task brief): Sora's Strength + Keyblade - the boss's Defense under this = a weak-Sora warning

SoraLevel.HELPS = 1.5 -- ours: advice() names only what makes his hits at least this many times stronger

local data -- the gen table

function SoraLevel.set(tbl)
	data = type(tbl) == "table" and type(tbl.lv) == "table" and tbl or nil
end

function SoraLevel.ready() return data ~= nil end

function SoraLevel.clamp(level)
	local n = tonumber(level) or SoraLevel.DEFAULT
	n = math.floor(n)
	if n < SoraLevel.LO then n = SoraLevel.LO end
	if n > SoraLevel.HI then n = SoraLevel.HI end
	return n
end

function SoraLevel.stats(level, at)
	if not data then return nil end
	local n = SoraLevel.clamp(level)
	local r = data.lv[n]
	if type(r) ~= "table" or type(r.str) ~= "number" or type(r.def) ~= "number" then return nil end
	local hp = type(data.hpl) == "table" and data.hpl[at and math.min(n, at) or n]
	if type(hp) ~= "number" then hp = data.hp elseif n > SoraLevel.LO then hp = hp + SoraLevel.ROXAS_HP end
	return { str = r.str, mag = r.mag, def = r.def, hp = hp, level = n }
end

SoraLevel.REACTION_LEVEL, SoraLevel.REACTION_UP = 33, 50
function SoraLevel.reaction_up(stats)
	return stats and stats.level >= SoraLevel.REACTION_LEVEL and SoraLevel.REACTION_UP or 0
end

function SoraLevel.boosted(stats, n)
	if not stats then return nil end
	n = math.max(0, math.min(100, math.floor(tonumber(n) or 0)))
	stats.str, stats.boosts = stats.str + n, n
	return stats
end

function SoraLevel.to_boss(power, stats, attack, boss_def, magic, res_a, res_b, str_add, lo, hi)
	local str
	if magic then -- a spell: Magic + the Keyblade's Magic (DATA atkp CriticalAdjust 1, as Strike.damage)
		if stats and stats.mag then str = stats.mag + (attack or Params.keyMag.value) else str = Damage.sora_mag(attack) end
	else
		if stats then str = stats.str + (attack or Params.keyAttack.value) else str = Damage.sora_str(attack) end
		str = str + (str_add or 0) -- bossboost work: Berserk Charge, a Strength row only (EXE +0x56)
	end
	return Damage.kh2(power or 0, str, boss_def or 0, res_a, res_b, lo, hi)
end

-- true when a fighter at these stats barely scratches a boss of that Defense (the Data spawn warning); no stats = false
function SoraLevel.weak(stats, attack, boss_def, lo, hi)
	if not stats or not boss_def or boss_def <= 0 then return false end
	return Damage.stat(stats.str + (attack or Params.keyAttack.value), boss_def, lo, hi) < SoraLevel.WEAK_MARGIN
end

function SoraLevel.advice(stats, attack, boss_def, best, lo, hi)
	if not SoraLevel.weak(stats, attack, boss_def, lo, hi) then return nil end
	attack = attack or Params.keyAttack.value
	local function against(str, key) return Damage.stat(str + key, boss_def, lo, hi) end
	local now, top = against(stats.str, attack), SoraLevel.boosted(SoraLevel.stats(SoraLevel.HI), stats.boosts)
	if stats.level < SoraLevel.HI and top and against(top.str, attack) >= now * SoraLevel.HELPS then return "level" end
	local k = best and against(stats.str, best) / now or 0
	if k >= SoraLevel.HELPS then return "keyblade", k end
	return nil
end

function SoraLevel.to_sora(power, boss_str, stats)
	local def = stats and stats.def or Params.soraDef.value
	return Damage.kh2(power or 0, boss_str or 0, def)
end

return SoraLevel
