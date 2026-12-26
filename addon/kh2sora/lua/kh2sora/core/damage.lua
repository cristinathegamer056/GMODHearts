-- KH2 damage of a hit and its scale to GMod HP (phase 3 task 6), pure.
-- Under GMod: local Damage = include("kh2sora/core/damage.lua").
--   Damage.kh2(power, str, def[, res_a, res_b, lo, hi]) -> int   Power x (Str - Def) / 100, rounded UP (EXE); res_a /
--     res_b (task 10 fix 3): the victim's element bytes in % (nil = 100): ceil(res_a x res_b x Power x stat / 1e6);
--     lo / hi: the victim's own floor and cap of Str - Def (a boss: BossFight.bounds); nil = 1 / none
--   Damage.stat(str, def, lo, hi) -> int   that Str - Def, held between them
--   Damage.sora_str(attack) -> int       Sora's Str + his Keyblades' Attack (nil = the main Kingdom Key: 2 + 3 = 5; a form
--     with its own Keyblade adds that one's: Forms.attack, 8 with Star Seeker; EXE)
--   Damage.sora_mag(mag, own) -> int     Sora's Magic + his Keyblade's (nil = the Kingdom Key's: 6 + 1 = 7), for a row with stat 1 (CriticalAdjust 1);
--     own = the Magic of his level in a boss fight (nil = level 1's 6)
--   Damage.sora_max(kh2, hp_max, scale) -> Sora's full GMod HP: KH2's x scale x the host's kh2sora_hp_max / 100 (100 = KH2's)
--   Damage.keep_share(hp, old_max, new_max) -> his HP after the maximum changed: the same share of it, never dead by it
--   Damage.to_gmod(kh2, scale) -> number GMod HP lost: KH2 damage x kh2sora_hp_scale (tuning, Task 9's ConVar)
--
-- Step 0 (Ghidra, read-only, EXE): the general case computes
--   (resistA x resistB x Power x stat + 999999) / 1000000 with both resist bytes 100 (= no resistance): that is
--   ceil(Power x stat / 100), EXE. stat = Str - Def, first cut to the smaller cap of the two (attacker +0x198, victim +0x1A0),
--   then raised to the bigger floor (attacker +0x19C, victim +0x1A4). Sora's sheet has 99999 and 1 in both pairs (EXE;
--   EXE, which fills it, writes neither): so 1 for everybody without a floor of his own. An enemy's: EXE. Power 0 deals 0.
--   Not modelled (no source row yet): the elemental / difficulty / combo-count scalings after the base damage.
local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end

local Damage = {}

local STAT_FLOOR = 1 -- EXE: Sora's own +0x19C

function Damage.sora_str(attack)
	return Params.soraStr.value + (attack or Params.keyAttack.value)
end

function Damage.sora_mag(mag, own)
	return (own or Params.soraMag.value) + (mag or Params.keyMag.value)
end

function Damage.stat(str, def, lo, hi)
	local stat = str - (def or 0)
	if hi then stat = math.min(stat, hi) end
	return math.max(stat, lo or STAT_FLOOR, STAT_FLOOR)
end

function Damage.kh2(power, str, def, res_a, res_b, lo, hi)
	if power <= 0 then
		return 0
	end
	local stat = Damage.stat(str, def, lo, hi)
	if res_a or res_b then -- task 10 fix 3: EXE's general case, both resist bytes
		return math.floor(((res_a or 100) * (res_b or 100) * power * stat + 999999) / 1000000)
	end
	return math.floor((power * stat + 99) / 100) -- integer ceil, EXE
end

function Damage.sora_max(kh2, hp_max, scale)
	return math.max(1, math.floor(kh2 * (tonumber(scale) or 1) * (tonumber(hp_max) or 100) / 100 + 0.5))
end

function Damage.keep_share(hp, old_max, new_max)
	if hp <= 0 or old_max <= 0 then return hp end
	return math.max(1, math.floor(hp / old_max * new_max + 0.5))
end

function Damage.to_gmod(kh2, scale)
	if kh2 <= 0 then
		return 0
	end
	return math.max(kh2 * scale, 1)
end

return Damage
