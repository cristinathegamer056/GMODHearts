-- KH2 combo abilities as pure data + sums (aircombo1 task 1). A set = { [name] = copies equipped } (missing = 0).
-- Under GMod: local Abil = include("kh2sora/core/abil.lua").
--   Abil.DEFS[name] = { item = KH2 item id | nil, stat = KH2 stat id | nil (aircombo2 task 1), ap = AP cost | nil, src = tag }
--   Abil.limits(set) -> { comboGround, comboAir, finisherCount, comboMaster = bool, has = { [item id] = true },
--     stats = { [stat id] = true } (aircombo2 task 1: every equipped DEF with a stat), ddc, comboUp, airComboUp, defUp }
--     base from Params, signed per-copy sums, no clamp (EXE sums signed bytes).
--   Abil.has(set, name) -> copies > 0
-- Ground abilities stage A (abilities_a task 1; feature kh2sora_feature_abilities_a):
--   DEFS slapshot / dodgeslash / slidedash / guardbreak / flashstep (item / stat / AP, .motion = the KH2 motion name
--   combo.lua's motion_name gives for the ptya row: motion 162 / 163 / 164 / 165 / 169, DATA ptya); comboplus .ap = 1 (PUBLIC S11).
--   Abil.STAGE_A = the six names; Abil.gate_a(set, on) -> set itself, every STAGE_A name set to 0 when `on` is false
--     (in place: abila review, no per-tick copy; KH2Sora.AbilSet builds a fresh set and applies it with the feature ConVar).
--   Abil.GROUND_STATS = { [90] [91] [92] [93] [177] }; Abil.ground_stats(stats) -> only those of `stats`.
--   Abil.move_of(motion) -> the ability key whose .motion is `motion` ("a314" -> "guardbreak"), else nil.
-- Ground abilities stage B (abilities_b task 1; feature kh2sora_feature_abilities_b): DEFS explosion / vicinitybreak
--   (motion 166 / 170, DATA ptya). Abil.STAGE_B = the two names; Abil.gate_b(set, on) as gate_a; Abil.B_STATS = { [94] [180] };
--   Abil.b_stats(stats) -> only those; Abil.B_MOTIONS = { a315, a319 } (the swings only stage B plays).
-- Ground abilities stage C (abilities_c task 1; feature kh2sora_feature_abilities_c): DEFS upperslash / finishingleap /
--   horizontalslash / counterguard / retaliatingslash / magnetburst (motion 161 / 167 / 193 / 171 / 172 / 197, DATA ptya). Abil.STAGE_C,
--   gate_c, C_STATS { 18, 95, 96, 99, 101, 179 }, c_stats, C_MOTIONS: as stage B's.
--   .cat / .feature: the ability screen's row fields (HUD H4, hud4 work), read by nothing here.
-- Support abilities stage A (support_a task 3; feature kh2sora_feature_support; rules in core/support.lua):
--   DEFS secondchance / oncemore / damagecontrol / comboboost / aircomboboost / defender; their stats pick no swing (no ptya row
--   asks for them). Abil.SUPPORT_A = the six names; Abil.gate_support(set, on) as gate_a.
--   Abil.limits also gives ddc (Damage Control: share of max HP), comboUp / airComboUp (% per combo hit), defUp (Def).
-- The ability screen's rows (HUD H4 task 14): a DEF with .cat is a row: cat "action" | "growth" | "support" (DATA 03system
--   item +6), max = copies (default 1, = its ConVar's), feature = it does something only with kh2sora_feature_<feature> 1.
--   Growth DEFs: growth, items[level 1..4]; they carry no combo sums. AP costs come from the HUD bake, never from here.
--   Abil.menu_names() -> { name .. } (by item id); Abil.item(name [, level]) -> item id; Abil.by_item(id) -> name | nil
--   Abil.STAGE_MP = the nine support abilities of Magic (magic 2 tasks 5 / 7: core/mpabil.lua); Abil.gate_mp(set, on) as gate_a, with
--     kh2sora_feature_mpabil.
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local Abil = {}

local SRC_SUP = "DATA 03system item / stat (hud.json); AP DATA 03system item +7"

local SRC2 = "Kairi sora.c PTYA_AB / DATA 03system item +4; AP Kairi sora_abil.h AB_TAB (DATA 03system stat word)"

Abil.DEFS = {
	-- drive task 5: Valor carries one (DATA 00battle plrp Character 0x81 Id 0 item 162).
	comboplus = { item = 162, ap = 1, cat = "support", feature = "abilities_a", max = 3, src = "DATA 03system item 162 Combo Plus; EXE sum; AP 1 PUBLIC S11" },
	aircomboplus = { item = 0xA3, cat = "support", feature = "aircombo", max = 3, src = "EXE (item 0xA3 Air Combo Plus)" },
	finishingplus = { item = 0x189, cat = "support", feature = "aircombo", max = 3, src = "EXE (item 0x189 Finishing Plus)" },
	negativecombo = { item = 0x18A, cat = "support", feature = "aircombo", max = 3, src = "EXE (item 0x18A Negative Combo)" },
	combomaster = { item = 539, cat = "support", feature = "aircombo", src = "Kairi src/runtime/sora.c (item 539 Combo Master)" },
	-- master task 4: Draw (Master Form carries two). Not a combo ability: Abil.limits only lists it in `has`.
	draw = { item = 405, src = "DATA 03system item 405 Draw (plrp 0x84)" },
	aerialrecovery = { item = 158, cat = "support", feature = "aerialrecovery", src = "DATA 03system (Kairi sora_abil.h:18)" },
	-- aircombo2 task 1
	aerialsweep = { item = 269, stat = 97, ap = 2, cat = "action", feature = "airfinish", src = SRC2 },
	aerialspiral = { item = 270, stat = 98, ap = 2, cat = "action", feature = "airfinish", src = SRC2 },
	aerialfinish = { item = 272, stat = 100, ap = 3, cat = "action", feature = "airfinish", src = SRC2 },
	aerialdive = { item = 560, stat = 178, ap = 2, cat = "action", feature = "airfinish", src = SRC2 },
	-- abilities_a task 1 (motion: KH2 motion 162 / 163 / 164 / 165 / 169 via combo.lua motion_name, DATA ptya)
	slapshot = { item = 262, stat = 90, ap = 2, motion = "a311", cat = "action", feature = "abilities_a", src = SRC2 },
	dodgeslash = { item = 263, stat = 91, ap = 2, motion = "a312", cat = "action", feature = "abilities_a", src = SRC2 },
	slidedash = { item = 264, stat = 92, ap = 2, motion = "a313", cat = "action", feature = "abilities_a", src = SRC2 },
	guardbreak = { item = 265, stat = 93, ap = 3, motion = "a314", cat = "action", feature = "abilities_a", src = SRC2 },
	flashstep = { item = 559, stat = 177, ap = 2, motion = "a318", cat = "action", feature = "abilities_a", src = SRC2 },
	-- abilities_b task 1 (motion 166 / 170, DATA ptya)
	explosion = { item = 266, stat = 94, ap = 3, motion = "a315", cat = "action", feature = "abilities_b", src = SRC2 },
	vicinitybreak = { item = 562, stat = 180, ap = 2, motion = "a319", cat = "action", feature = "abilities_b", src = SRC2 },
	-- abilities_c task 1 (motion 161 / 167 / 193 / 171 / 172 / 197, DATA ptya rows 32..36, 22 / 25)
	upperslash = { item = 137, stat = 18, ap = 4, motion = "a310", cat = "action", feature = "abilities_c", src = SRC2 },
	finishingleap = { item = 267, stat = 95, ap = 5, motion = "a316", cat = "action", feature = "abilities_c", src = SRC2 },
	horizontalslash = { item = 271, stat = 99, ap = 2, motion = "a342", cat = "action", feature = "abilities_c", src = SRC2 },
	counterguard = { item = 268, stat = 96, ap = 4, motion = "a320", cat = "action", feature = "abilities_c", src = SRC2 },
	retaliatingslash = { item = 273, stat = 101, ap = 3, motion = "a321", cat = "action", feature = "abilities_c", src = SRC2 },
	magnetburst = { item = 561, stat = 179, ap = 3, motion = "a346", cat = "action", feature = "abilities_c", src = SRC2 },
	-- support_a task 3
	secondchance = { item = 415, stat = 127, ap = 4, cat = "support", feature = "support", src = SRC_SUP },
	oncemore = { item = 416, stat = 128, ap = 4, cat = "support", feature = "support", src = SRC_SUP },
	damagecontrol = { item = 542, stat = 176, ap = 5, cat = "support", feature = "support", max = 2, src = SRC_SUP },
	comboboost = { item = 390, stat = 102, ap = 5, cat = "support", feature = "support", max = 3, src = SRC_SUP },
	aircomboboost = { item = 391, stat = 103, ap = 4, cat = "support", feature = "support", max = 3, src = SRC_SUP },
	defender = { item = 414, stat = 126, ap = 3, cat = "support", feature = "support", max = 3, src = SRC_SUP },
	-- items plan: no combo sum; core/items.lua amount (cat / feature / max: hud4 work's screen)
	itemboost = { item = 411, stat = 123, ap = 2, cat = "support", feature = "items", max = 3, src = "DATA 03system item 411 Item Boost; cap 3 GUESS" },
	-- magic 2 tasks 5 / 7 (DATA 03system item: id, its ability stat, its AP, cat 0 = support; max = the ConVar's)
	mprage = { item = 412, stat = 124, ap = 3, cat = "support", feature = "mpabil", max = 3, src = "DATA 03system item" },
	mphaste = { item = 413, stat = 125, ap = 3, cat = "support", feature = "mpabil", max = 3, src = "DATA 03system item" },
	mphastera = { item = 421, stat = 135, ap = 4, cat = "support", feature = "mpabil", max = 3, src = "DATA 03system item" },
	mphastega = { item = 422, stat = 136, ap = 5, cat = "support", feature = "mpabil", max = 3, src = "DATA 03system item" },
	leafbracer = { item = 402, stat = 114, ap = 1, cat = "support", feature = "mpabil", src = "DATA 03system item" },
	berserkcharge = { item = 395, stat = 107, ap = 5, cat = "support", feature = "mpabil", src = "DATA 03system item" },
	fireboost = { item = 408, stat = 120, ap = 3, cat = "support", feature = "mpabil", max = 3, src = "DATA 03system item" },
	blizzardboost = { item = 409, stat = 121, ap = 4, cat = "support", feature = "mpabil", max = 3, src = "DATA 03system item" },
	thunderboost = { item = 410, stat = 122, ap = 5, cat = "support", feature = "mpabil", max = 3, src = "DATA 03system item" },
	-- Trinity Limit alone (core/trinity.lua; plan 2026-12-29-trinity.md T2). 198's category is 1, a Limit: KH2 has it on the Action page
	-- (Kairi sora_abil.h from the exe). 400 is Combination Boost, the Limits' time; "comboboost" is Combo Boost (390)
	trinitylimit = { item = 198, ap = 5, cat = "action", feature = "trinity", src = "DATA 03system item 198" },
	combinationboost = { item = 400, ap = 4, cat = "support", feature = "trinity", src = "DATA 03system item 400; EXE (x 0.8)" },
}

-- HUD H4: growth abilities (one row, its item = the level's; on / off only: off = that player's level 0). growth = "roll":
-- kh2sora_roll_level; "form": the row's name is a form's growthAbility (core/forms.lua), its level base Sora's (growth - 1);
-- needs = a second feature it does nothing without
local SRC_G = "DATA 03system items 564-567 / 94-97 (names LV 1..3, MAX)"
Abil.DEFS.dodgeroll = { growth = "roll", items = { 564, 565, 566, 567 }, cat = "growth", feature = "roll", src = SRC_G }
Abil.DEFS.highjump = { growth = "form", items = { 94, 95, 96, 97 }, cat = "growth", feature = "drive", src = SRC_G }
Abil.DEFS.aerialdodge = { growth = "form", items = { 102, 103, 104, 105 }, cat = "growth", feature = "aerialdodge",
	src = "DATA 03system items 102-105 (names LV1..3, MAX; AP 3); EXE row 4 (Master)" }
Abil.DEFS.quickrun = { growth = "form", items = { 98, 99, 100, 101 }, cat = "growth", feature = "wisdom", needs = "drive",
	src = "DATA 03system items 98-101 (names LV1..3, MAX; AP 2)" }
Abil.MENU_ORDER = { "action", "growth", "support" } -- EXE via Kairi sora_camp_abil.h (Weapons: the Keyblade's)

Abil.STAGE_A = { "slapshot", "dodgeslash", "slidedash", "guardbreak", "flashstep", "comboplus" }
Abil.GROUND_STATS = { [90] = true, [91] = true, [92] = true, [93] = true, [177] = true }

Abil.STAGE_B = { "explosion", "vicinitybreak" }
Abil.B_STATS = { [94] = true, [180] = true }
Abil.B_MOTIONS = { a315 = true, a319 = true }

Abil.STAGE_C = { "upperslash", "finishingleap", "horizontalslash", "counterguard", "retaliatingslash", "magnetburst" }
Abil.C_STATS = { [18] = true, [95] = true, [96] = true, [99] = true, [101] = true, [179] = true }
Abil.C_MOTIONS = { a310 = true, a316 = true, a320 = true, a321 = true, a342 = true, a346 = true }

Abil.SUPPORT_A = { "secondchance", "oncemore", "damagecontrol", "comboboost", "aircomboboost", "defender" }

Abil.STAGE_MP = { "mprage", "mphaste", "mphastera", "mphastega", "leafbracer", "berserkcharge", "fireboost", "blizzardboost", "thunderboost" }

local function gate(list, set, on)
	local out = set or {}
	if not on then
		for _, name in ipairs(list) do
			out[name] = 0
		end
	end
	return out
end
function Abil.gate_a(set, on) return gate(Abil.STAGE_A, set, on) end
function Abil.gate_mp(set, on) return gate(Abil.STAGE_MP, set, on) end

function Abil.gate_b(set, on)
	return gate(Abil.STAGE_B, set, on)
end

function Abil.gate_c(set, on)
	return gate(Abil.STAGE_C, set, on)
end

function Abil.gate_support(set, on)
	return gate(Abil.SUPPORT_A, set, on)
end

local function only(stats, ids)
	local out = {}
	for id in pairs(stats or {}) do
		if ids[id] then
			out[id] = true
		end
	end
	return out
end

function Abil.ground_stats(stats)
	return only(stats, Abil.GROUND_STATS)
end

function Abil.b_stats(stats)
	return only(stats, Abil.B_STATS)
end

function Abil.c_stats(stats)
	return only(stats, Abil.C_STATS)
end

function Abil.move_of(motion)
	if motion == nil then
		return nil
	end
	for name, def in pairs(Abil.DEFS) do
		if def.motion == motion then
			return name
		end
	end
	return nil
end

-- What a player without a saved list starts with, while it fits his Ability Points (ours; KH2's Sora puts on what he has learned himself): what he
-- moves with first, then what keeps him alive, then longer combos, then the finishers. What is not named comes after, by item id
Abil.START = { "dodgeroll", "highjump", "quickrun", "aerialdodge",
	"aerialrecovery", "leafbracer", "counterguard", "secondchance", "oncemore",
	"comboplus", "aircomboplus",
	"guardbreak", "explosion", "aerialfinish", "upperslash", "aerialsweep", "aerialspiral", "horizontalslash", "slapshot", "dodgeslash", "slidedash",
	"retaliatingslash", "finishingleap", "finishingplus", "comboboost", "aircomboboost" }

local names, byItem = nil, nil
local function scan()
	names, byItem = {}, {}
	for name, d in pairs(Abil.DEFS) do
		if d.cat then
			names[#names + 1] = name
			for _, id in ipairs(d.items or { d.item }) do byItem[id] = name end
		end
	end
	table.sort(names, function(a, b) return Abil.item(a) < Abil.item(b) end)
end
function Abil.menu_names()
	if not names then scan() end
	return names
end
function Abil.by_item(id)
	if not byItem then scan() end
	return byItem[id]
end
function Abil.item(name, level)
	local d = Abil.DEFS[name]
	if not d then return nil end
	return d.items and (d.items[level] or d.items[1]) or d.item
end

local function P(k)
	return Params[k].value
end

function Abil.limits(set)
	set = set or {}
	local ap = set.aircomboplus or 0
	local cp = set.comboplus or 0
	local fp = set.finishingplus or 0
	local neg = set.negativecombo or 0
	local has, stats = {}, {}
	for name, def in pairs(Abil.DEFS) do
		if def.item and (set[name] or 0) > 0 then
			has[def.item] = true
		end
		if def.stat and (set[name] or 0) > 0 then
			stats[def.stat] = true
		end
	end
	return {
		comboGround = P("comboGround") + cp * P("abilComboPlusGround") + neg * P("abilNegGround"),
		comboAir = P("comboAir") + ap * P("abilAirPlusAir") + neg * P("abilNegAir"),
		finisherCount = P("finisherCount") + fp * P("abilFinishPlusFin"),
		comboMaster = (set.combomaster or 0) > 0,
		has = has,
		stats = stats,
		ddc = (set.damagecontrol or 0) * P("defenseMaster"),
		comboUp = (set.comboboost or 0) * P("comboDamageUp"),
		airComboUp = (set.aircomboboost or 0) * P("airComboDamageUp"),
		defUp = (set.defender or 0) * P("defenderUp"),
	}
end

function Abil.has(set, name)
	return ((set or {})[name] or 0) > 0
end

return Abil
