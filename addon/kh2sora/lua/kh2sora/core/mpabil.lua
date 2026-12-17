-- The support abilities of Magic as pure sums (magic 2 tasks 5 and 7; feature kh2sora_feature_mpabil, gated in core/abil.lua gate_mp). `set` =
-- KH2Sora.AbilSet's { [name] = copies }; nil = none. Under GMod: local MpAbil = include("kh2sora/core/mpabil.lua").
--   MpAbil.lost(dmg, before, after) -> HP really lost    before = the HP before the hit (nil = not known: the damage itself)
--   MpAbil.rage(d, hpmax, copies) -> MP      MP Rage: floor(d / max HP x 75 x copies) (EXE); not while MP Charge
--       runs (the caller: MP.gain)
--   MpAbil.rate(set) -> 1 ..                 MP Haste / Hastera / Hastega: MP Charge's speed, all added (EXE)
--   MpAbil.berserk(set, charging) -> Str to add    Berserk Charge (DATA sstm DriveBerserkAttack 2, EXE); > 0 also means
--       "no finisher" (EXE)
--   MpAbil.with_str(row, add) -> row         the atkp row with .str_add (Strike.damage reads it); the gen row itself is never changed
--   MpAbil.drive_rate(on, charging) -> bool  the Drive gauge fills twice as fast while MP Charge runs (MpDriveRate, EXE):
--       Drive.gain's third argument. No ability: it comes with the feature
--   MpAbil.boost(set, element) -> percent    Fire / Blizzard / Thunder Boost: 100 + 20 x copies, no cap (EXE)
--   MpAbil.boosted(kh2, gmod, percent, scale) -> kh2, gmod   the LAST step of a hit's damage: floor((damage x percent + 99) / 100)
--       (EXE)
local Params, Damage
if include then
	Params = include("kh2sora/core/params.lua")
	Damage = include("kh2sora/core/damage.lua")
	assert(Params and Damage, "kh2sora: mpabil.lua deps failed to load")
else
	Params = require("kh2sora.core.params")
	Damage = require("kh2sora.core.damage")
end
local floor = math.floor

local MpAbil = {}

local function copies(set, name) return set and set[name] or 0 end

function MpAbil.lost(dmg, before, after)
	local d = before and before - math.max(0, after) or dmg
	return math.max(0, d)
end

function MpAbil.rage(d, hpmax, n)
	if d <= 0 or hpmax <= 0 or (n or 0) <= 0 then return 0 end
	return floor(d * Params.mpRage.value * n / hpmax + 1e-9)
end

function MpAbil.rate(set)
	local h = Params.mpHaste.value
	return Params.mpChargeRate.value + h[1] * copies(set, "mphaste") + h[2] * copies(set, "mphastera") + h[3] * copies(set, "mphastega")
end

function MpAbil.berserk(set, charging)
	return charging and copies(set, "berserkcharge") * Params.berserkStr.value or 0
end

function MpAbil.with_str(row, add)
	if add == 0 then return row end
	return setmetatable({ str_add = add }, { __index = row })
end

function MpAbil.drive_rate(on, charging) return on and charging and true or false end

MpAbil.BOOST = { [1] = "fireboost", [2] = "blizzardboost", [3] = "thunderboost" } -- DATA atkp Element

function MpAbil.boost(set, element)
	local name = element and MpAbil.BOOST[element]
	return 100 + (name and copies(set, name) * Params.elementUp.value or 0)
end

function MpAbil.boosted(kh2, gmod, percent, scale)
	if percent == 100 then return kh2, gmod end
	local v = floor((kh2 * percent + 99) / 100)
	return v, Damage.to_gmod(v, scale)
end

return MpAbil
