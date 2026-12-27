-- KH2 Drive Forms: per-form data as pure logic (drive task 5). Units: KH cm, cm/GFR, rad/GFR.
-- Under GMod: local Forms = include("kh2sora/core/forms.lua").
--   Forms.ID = { base = 0, valor = 1, wisdom = 2, limit = 3, master = 4, final = 5, anti = 6 }; Forms.name(id) -> key | nil
--   Forms.DEFS[id] = { key, cost (bars), prty (overlay on Params), items (ability set), growth (the form's growth
--     ability level per form LV 1..7), noMagic, square (ptya Id on Square), roll (false = no roll), src = { [field] = tag },
--     master task 1 (per-form rows, the contract later forms reuse): label ("Valor Form"), lvCvar (form LV ConVar),
--     kbCvar (form-slot Keyblade ConVar | nil = a one-Keyblade form), kbDefault (its default set), feature (own
--     kh2sora_feature_* ConVar | nil = needs only kh2sora_feature_drive), growthAbility ("highjump" | "aerialdodge" |
--     "glide" | "quickrun" | "dodgeroll" | nil), hands (blades swept / drawn: 2 | 1 (default); master1 review: not tied to kbCvar,
--     Anti has two hands and no form Keyblade) }
--   Forms.hands(form) -> 0 (base / no row) | the row's hands (default 1)
--   Forms.can_predict(form, data, main_path) -> bool: may a client predict a swing in this form? data = { [form id] = true }
--     (the form tables this client shares with the server, KH2Sora.FormData). Without them Combo would pick from the base
--     set while the server picks from the form's. main_path true (kh2sora_feature_ownbuild 0): both sides have the same
--     files, so both fall back the same way. The base form needs only combat.lua (KH2Sora.CombatData)
--   Forms.ORDER = KH2's Drive menu keys in order (PUBLIC); Forms.id_of(key) -> id | nil (only keys with a DEFS row)
--   Forms.enabled(form, get_bool) -> bool: a DEFS row and, if it has `feature`, get_bool(feature) (get_bool nil -> a
--     row with a feature reads as off)
--     master task 4: plyr (a second overlay on Params: 03system plyr numbers such as aerialRec*, autoRange), anti = { add =
--     points a Drive into it adds } (used by the Anti stage)
--     limit task 5: guard = true (Square at rest = the Guard mode with prty's guardWinFrom / guardWinTo / guardFreeFrom; square
--     names the ptya row), roll = true (Square + stick = the Dodge Roll at the form's own growth level), growthAbility "dodgeroll" (base Sora's roll never reads
--     it: kh2sora_roll_level, project decision 5)
--     anti task 3: anti = { add = n } a Drive into this form rolls for Anti, { sub = n } it takes Anti points off (Final),
--     { is = true } it IS Anti; no `anti` = neither. noMenu = KH2 never offers it (a request is refused "nomenu"; a player who wants it in his
--     list pays pickCost, the host's switch is pickFeature: Forms.picks / Forms.pick_cost, D-AF-17), fixedBars = its form
--     gauge has no level (Drive.enter), noKeyblade = no Keyblade is drawn or swung, ownAbilities = false: Sora's own combo abilities do not count
--     squareCombo = Square in a swing's window asks the form's own rows (Combo.square): Anti's F310 (D-AF-11)
--     squareBlow = Square in a blow asks his row Id 40 (Combo.retaliate); reflectRow = Attack in the Reflect asks his row Id 39 (Combo.press ctx.reflect).
--     The three say that he has such a row, whatever his abilities (D-GC-5); a form without the word has none, or it is not built
--     anti task 6: bodyHits = the file with the shapes on its body that hit (core/bodyvol.lua), hands 0: no Keyblade window is swept
--     final task 3: moveIn = { [mode] = { a, b } } GFR (b excluded) of the take-off / Land in which the stick works (range 41; in such a take-off the
--     speed is the stick's at once: no range 42), lockTurn = { [mode] = { a, b, deg } } he turns to his target there (range 28)
--     final task 6: motionHits = { [motion] = true }: his Keyblades hit in these motions too, not only in swings (sv_combat.lua)
--     finalair: castHits = true: his Keyblades hit while he casts too (sv_combat.lua)
--     final task 6: powerOnly = true: a window with Power 0 (atkp 162) never hits, kh2sora_feature_abilities_a or not
--     ownMotions = true: its swings always use its own root tracks, windows, range 41 / 42 and NO_HIT (range 27, where its table has it: Anti), kh2sora_feature_formroot or not (Final, Anti)
--     wisdom task 4: shoots = true: its attacks are bullets (core/shots.lua), no Keyblade window is ever swept; prty may hold
--     prtyAccel / prtyBrake (momentum) and the take-off GFRs of the form's own jump motion
--   Forms.param(form, key, own) -> number | nil (nil = use base Params): prty first, then plyr; own (kh2sora_feature_formroot) =
--     also plyrOwn, the plyr numbers the form had wrong before that switch
--   Forms.growth_level(ability, form, lvs, on) -> 0..4: lvs = { [form id] = 1..7 } (missing = 1, clamped); on false -> 0;
--     the owner row (growthAbility == ability): in the owner = owner.growth[lv], base (0) = that - 1, any other form = 0
--   Forms.growth_owner(ability) -> the DEFS id whose growthAbility == ability | nil
--   Forms.hj_level(form, lv) -> 0..4 (stage 1 wrapper: lv = Valor's LV)
--   Forms.jump(form, lvs, on) -> height cm, seq ("jump" | "hjump"); lvs a table as growth_level (a number = Valor's LV,
--     stage 1 callers)
--   Forms.limits(form, set) -> Abil.limits(set + DEFS[form].items)
--   Forms.attack(form, set, main, any) -> his Keyblades' Attack: main (nil = Params.keyAttack) + the slot Keyblade `set`'s when
--     the form's row has a Keyblade slot (kbCvar: Valor, Master, Final), for either hand (EXE).
--     any as kb_ok: true = a Kingdom Key in the slot counts too
--   Forms.KEYBLADES = 24 rows { set, item, name, str (Attack) }; Forms.kb_ok(set, any) -> bool;
--   Forms.kb_row(set) -> its row | nil;  Forms.form_slot(main, slot) -> slot, clash (Keyblades.form_slot)
--   Forms.kb_mesh(set, body, hand, has) -> models/kh2sora/kb/<set>_<body>_<hand>.mdl | nil (Keyblades.mesh)
--   Forms.kb_model(set, has, key, any, hand) -> that path for a form (key nil = "valor", hand nil = "l"), else an older build's
--     models/kh2sora/<key>_kb_l_<set>.mdl / <key>_kb_r.mdl, else nil
--   Forms.draw_plan(form, body_ok, set, has, main) -> nil | { form, body, kb_l, why, kb_r, set_l, set_r } (drive task 9: a
--     viewer's draw / fallback; keyblades task 10: main = the held Keyblade, nil = feature 0)
local Params, Abil
if include then
	Params = include("kh2sora/core/params.lua")
	Abil = include("kh2sora/core/abil.lua")
else
	Params = require("kh2sora.core.params")
	Abil = require("kh2sora.core.abil")
end

local Forms = {}

Forms.ID = { base = 0, valor = 1, wisdom = 2, limit = 3, master = 4, final = 5, anti = 6 }

-- KH2's Drive menu order (PUBLIC); a row exists only for a key with a DEFS entry.
Forms.ORDER = { "valor", "wisdom", "limit", "master", "final" }

-- High Jump level by Valor LV (our notes): in Valor = the fmlv Growth byte, base Sora =
-- Growth - 1 (EXE: a form level-up whose Growth g rises puts growth item g in the form's own list and g - 1 in
-- Sora's; EXE: in a form only the form's growth item counts). Level L >= 1 jumps with fmab row L - 1 (EXE
-- EXE). Valor LV1-2 (HJ1 in Valor, none on base) inferred from the LV3 swap; the form-get path is not traced (GUESS-light).
-- Spec decision: one Valor level slider drives both.
local VALOR_GROWTH = { 1, 1, 2, 2, 3, 3, 4 }

Forms.DEFS = {
	[1] = {
		key = "valor",
		cost = 3,
		prty = { walkSpeed = 2, runSpeed = 12, jumpHeight = 235, turnSpeed = 0.2617994 },
		plyrOwn = { aerialRecH = 200, aerialRecV = 15, aerialRecAfter = 16, autoRange = 500 },
		items = { comboplus = 1, aircomboplus = 1 },
		growth = VALOR_GROWTH,
		growthAbility = "highjump",
		label = "Valor Form",
		lvCvar = "kh2sora_valor_level",
		kbCvar = "kh2sora_valor_keyblade",
		kbDefault = "30",
		hands = 2,
		noMagic = true,
		square = 11,
		squareCombo = true,
		squareBlow = true,
		roll = false,
		anti = { add = 1 },
		src = {
			anti = "EXE: +1 Anti point per Drive into forms 1..4",
			cost = "DATA 03system cmd Id 6 Cost",
			prty = "DATA 03system pref prty moveset 2 (row 1)",
			plyrOwn = "DATA 03system pref plyr index 2 (BlowRecoveryH / V / Time, AutoLockonRange)",
			items = "DATA 00battle plrp Character 0x81 Id 0 items 162 / 163",
			growthAbility = "PUBLIC khwiki Growth_Ability: Valor Form grants High Jump",
			kbDefault = "GUESS (stage 1 default: Star Seeker)",
			growth = "DATA 00battle fmlv form 1 Growth; base = Growth - 1 EXE; LV1-2 GUESS-light (form-get path not traced)",
			noMagic = "DATA 03system cmd DisableForm bit 1",
			square = "DATA 00battle ptya Id 11: B330, no Guard",
			squareCombo = "DATA 00battle ptya pointer 2 Id 12 (B304), 38 (B332), Ability 0",
			squareBlow = "DATA 00battle ptya pointer 2 Id 40 (B331), Ability 0",
			roll = "DATA P_EX100_BTLF.mset: no slot 838 (drive task 1 pin)",
		},
	},
	-- wisdom task 4
	[2] = {
		key = "wisdom",
		cost = 3,
		prty = { walkSpeed = 2, runSpeed = 12, jumpHeight = 185, turnSpeed = 0.1308997, prtyAccel = 0.85, prtyBrake = 0.97,
			takeoffGfr = 7, takeoffNoIntent = 11 },
		plyr = { aerialRecV = 20, autoRange = 800, autoTime = 8 },
		items = {},
		growth = { 1, 1, 2, 2, 3, 3, 4 },
		growthAbility = "quickrun",
		label = "Wisdom Form",
		lvCvar = "kh2sora_wisdom_level",
		feature = "kh2sora_feature_wisdom",
		hands = 1,
		shoots = true,
		noMagic = false,
		square = nil,
		squareBlow = true,
		roll = false,
		anti = { add = 1 },
		src = {
			cost = "DATA 03system cmd Id 7 Cost",
			squareBlow = "DATA 00battle ptya pointer 3 Id 40 (C330), Ability 0; no Id 12 / 38",
			prty = "DATA 03system pref prty moveset 3 (row 2); takeoffGfr / takeoffNoIntent: P_EX100_MAGF.mset slot 14 frame trigger 0 @7, range 1 from 11",
			plyr = "DATA 03system pref plyr, Wisdom's record via PHYS_REF 28.3, not re-read",
			items = "DATA 00battle plrp Character 0x82 Id 0: no 162 / 163 (combo limits 3 / 3 / 1)",
			growth = "DATA 00battle fmlv form 2 Growth; base = Growth - 1 EXE",
			growthAbility = "PUBLIC khwiki Growth_Ability: Wisdom Form grants Quick Run",
			noMagic = "DATA 03system cmd DisableForm: no magic row bars Wisdom",
			square = "DATA 00battle ptya pointer 3: no Id 11 (no Guard); Square = Quick Run",
			roll = "DATA P_EX100_MAGF.mset: no slot 838",
			anti = "EXE via Kairi sora_anti.h (not used yet: the Anti stage)",
		},
	},
	-- limit task 5
	[3] = {
		key = "limit",
		cost = 4,
		prty = { walkSpeed = 2, runSpeed = 8, jumpHeight = 285, turnSpeed = 0.2617994, guardWinFrom = 1, guardWinTo = 35,
			guardFreeFrom = 35 },
		items = {},
		growth = { 1, 1, 2, 2, 3, 3, 4 },
		growthAbility = "dodgeroll",
		label = "Limit Form",
		lvCvar = "kh2sora_limit_level",
		feature = "kh2sora_feature_limit",
		hands = 1,
		noMagic = true,
		square = 11,
		squareCombo = true,
		reflectRow = true,
		guard = true,
		roll = true,
		ownRoot = true, -- gen/limit_rootmotion.lua: his swings, Limits and Roll move by his own tracks (Loco.set_root(t, 3))
		anti = { add = 1 }, -- the Anti stage: a Drive into Limit rolls for Anti (anti work, conductor 2026-12-15)
		src = {
			cost = "DATA 03system cmd Id 673 Cost",
			prty = "DATA 03system pref prty moveset 66 (row 32)",
			guard = "DATA 00battle ptya pointer 66 Id 11 = K322; window = W_EX010_KH1F.mset K322 range 10 atkp 161 (1..35), free = "
				.. "P_EX100_KH1F.mset slot 692 range 2 from 35",
			items = "DATA 00battle plrp Character 0x83: no 162 / 163",
			growth = "DATA 00battle fmlv form 3 Growth",
			growthAbility = "PUBLIC khwiki Growth_Ability: Limit Form grants Dodge Roll",
			jump = "EXE: Sora's own High Jump does not count in a form; none of its own -> prty 285",
			noMagic = "DATA 03system cmd 2 DisableForm bit 3",
			square = "DATA 00battle ptya pointer 66 Id 11",
			squareCombo = "DATA 00battle ptya pointer 66 Id 12 (K322, the Guard), Ability 0",
			reflectRow = "DATA 00battle ptya pointer 66 Id 39 (K303), Ability 0; EXE",
			roll = "DATA P_EX100_KH1F.mset slot 838",
		},
	},
	-- master task 4
	[4] = {
		key = "master",
		cost = 4,
		prty = { walkSpeed = 2, runSpeed = 10, jumpHeight = 285, turnSpeed = 0.2617994 },
		plyr = { aerialRecH = 50, aerialRecV = 30, aerialRecAfter = 8, autoRange = 500 },
		plyrOwn = { autoDown = 300 },
		items = { aircomboplus = 2, draw = 2 },
		growth = { 1, 1, 2, 2, 3, 3, 4 },
		growthAbility = "aerialdodge",
		label = "Master Form",
		lvCvar = "kh2sora_master_level",
		kbCvar = "kh2sora_master_keyblade",
		kbDefault = "10",
		feature = "kh2sora_feature_master",
		castHits = true,
		hands = 2,
		noMagic = false,
		square = nil,
		roll = false,
		anti = { add = 1 },
		src = {
			cost = "DATA 03system cmd Id 11 Cost",
			prty = "DATA 03system pref prty row 3",
			plyr = "DATA 03system pref plyr [4] via Dusklight DATA_AUDIT 2.3; re-read 2026-12-15, equal",
			plyrOwn = "DATA 03system pref plyr index 4 AutoLockonMaxHeight",
			items = "DATA 00battle plrp Character 0x84 Id 0: item 163 x2, item 405 x2",
			growth = "DATA 00battle fmlv form 4 Growth; base = Growth - 1 EXE",
			growthAbility = "PUBLIC khwiki Growth_Ability: Master Form grants Aerial Dodge",
			kbDefault = "GUESS (Kairi sora_kb.h:200-202: Oathkeeper)",
			noMagic = "DATA 03system cmd DisableForm: no magic row bars Master",
			castHits = "DATA W_EX010_TRIF_R / _L.mset: damage windows in slots 224-292 (atkp 1096 / 1097, 1065 / 1066, 1098, 1099, 1078)",
			square = "DATA 00battle ptya pointer 5: no Id 11, Square does nothing",
			roll = "DATA P_EX100_TRIF.mset: no slot 838",
			anti = "EXE via Kairi sora_anti.h (not used yet: the Anti stage)",
		},
	},
	-- anti task 3: never picked, only rolled (core/anti.lua); not in Forms.ORDER
	[6] = {
		key = "anti",
		cost = 9,
		prty = { walkSpeed = 2, runSpeed = 16, jumpHeight = 185, turnSpeed = 0.2617994 },
		items = {},
		ownAbilities = false,
		label = "Anti Form",
		feature = "kh2sora_feature_anti",
		hands = 0,
		bodyHits = "kh2sora/gen/anti_bodyvol.lua",
		ownMotions = true,
		noKeyblade = true,
		noMagic = true,
		square = 11,
		squareCombo = true,
		roll = false,
		noMenu = true,
		pickCost = 3, -- ours (decided, 2026-12-26): the price when a player chooses it himself; KH2 has none
		pickFeature = "kh2sora_feature_antipick",
		fixedBars = true,
		anti = { is = true },
		src = {
			cost = "DATA 03system cmd Id 13 Cost",
			prty = "DATA 03system pref prty moveset 6 (row 5)",
			ownAbilities = "DATA 00battle plrp Character 0x86 Id 0: items 248, 249, 404, no 162 / 163 (limits 3 / 3 / 1)",
			hands = "DATA P_EX100_HTLF.mset: no Keyblade window, every hit is a shape on his body (bodyHits: gen/anti_bodyvol.lua)",
			ownMotions = "DATA P_EX100_HTLF.mset: own root tracks, ranges 3 / 27",
			noKeyblade = "DATA P_EX100_HTLF.mset: no weapon range",
			noMagic = "DATA 03system cmd DisableForm bit 6",
			square = "DATA 00battle ptya pointer 6 Id 11: F311, no Guard",
			squareCombo = "DATA 00battle ptya pointer 6 Id 12: F310, Ability 0; the player's rows are his body's own (00objentry +0x4E, EXE)",
			roll = "DATA P_EX100_HTLF.mset: no slot 838",
			noMenu = "EXE: only the roll gives it",
			fixedBars = "EXE: bars = AntiFormDriveCount - 2 + 3, no level",
			anti = "EXE",
		},
	},
	-- final task 3. takeoffGfr / takeoffNoIntent: his jump E003 leaves the ground later than base Sora's. anti.sub = a Drive into Final takes
	-- that many of the points a Drive adds (the Anti stage)
	[5] = {
		key = "final",
		cost = 5,
		prty = { walkSpeed = 2, runSpeed = 16, jumpHeight = 585, turnSpeed = 0.19635, prtyAccel = 0.94, prtyBrake = 0.99,
			takeoffGfr = 8, takeoffNoIntent = 24, landFrames = 32 },
		moveIn = { jump = { 0, 8 }, land = { 0, 12 } },
		lockTurn = { jump = { 0, 18, 22 }, land = { 0, 12, 22 }, airrecover = { 0, 8, 22 } },
		plyr = { aerialRecH = 100, aerialRecV = 0, aerialRecAfter = 24, autoRange = 500, autoTime = 16, autoDown = 300 },
		items = {},
		growth = { 1, 1, 2, 2, 3, 3, 4 },
		growthAbility = "glide",
		label = "Final Form",
		lvCvar = "kh2sora_final_level",
		kbCvar = "kh2sora_final_keyblade",
		kbDefault = "30",
		feature = "kh2sora_feature_final",
		hands = 2,
		noMagic = false,
		square = nil,
		roll = false,
		anti = { sub = 10 },
		ownMotions = true,
		powerOnly = true,
		castHits = true,
		motionHits = { item = true, climb = true, jump = true, fall = true, land = true, airrecover = true, glide = true, glide_l = true, glide_r = true,
			blow_f = true, blow_b = true, blow_f_land = true, blow_b_land = true },
		src = {
			cost = "DATA 03system cmd Id 12 Cost",
			prty = "DATA 03system pref prty pointer 5 (row 4); takeoffGfr / takeoffNoIntent: P_EX100_ULTF.mset E003 frame trigger 0 @8, range 1 from 24; landFrames: E005",
			moveIn = "DATA P_EX100_ULTF.mset E003 / E005 range 41 (0..8, 0..12; Land is free from 12 anyway), no range 42 on E003",
			powerOnly = "DATA 00battle atkp 162: Power 0, Type 2 (no attack)",
			ownMotions = "DATA P_EX100_ULTF.mset: own root tracks and ranges 41 / 42 / 50",
			motionHits = "DATA W_EX010_ULTF_R / _L.mset: damage windows in the climb (slot 32: 2..22 atkp 1279 / 1280), E110 (slot 36: 1..38 atkp 1284 / 1285, 38..46 atkp 1449 / 1450), E003 / E004 / E005 / E212 / E170-E172 and the blows with their landings (slots 64-76)",
			castHits = "DATA W_EX010_ULTF_R / _L.mset: damage windows in slots 224-292 (atkp 1428 / 1429; the two finishers 1607 / 1608, then 30 / 31)",
			lockTurn = "DATA P_EX100_ULTF.mset E003 / E005 / E212 range 28 (0..18 / 0..12 / 0..8, 22 deg)",
			plyr = "DATA 03system pref plyr, Final's record via PHYS_REF 28.3; AutoLockonTime / AutoLockonMaxHeight read again 2026-12-15 (autoDown: not used yet)",
			items = "DATA 00battle plrp Character 0x85: no Combo Plus items (combo limits 3 / 3 / 1)",
			growth = "DATA 00battle fmlv form 5 Growth; base = Growth - 1 EXE",
			growthAbility = "PUBLIC khwiki Growth_Ability: Final Form grants Glide",
			kbDefault = "GUESS (Kairi sora_kb.h:46: Star Seeker, the same as Valor's)",
			noMagic = "DATA 03system cmd DisableForm: no magic row bars Final",
			square = "DATA 00battle ptya pointer 5: no Id 11; on the ground nothing (GUESS), in the air Glide",
			roll = "DATA P_EX100_ULTF.mset: no slot 838",
			anti = "DATA sstm FinalFormSubCount 10; EXE via Kairi sora_anti.h:7-12 (not used yet: the Anti stage)",
		},
	},
}

function Forms.name(id)
	if id == 0 then return "base" end
	local d = id and Forms.DEFS[id]
	return d and d.key or nil
end

function Forms.id_of(key)
	if key == nil or key == "base" then return nil end
	for id, d in pairs(Forms.DEFS) do
		if d.key == key then return id end
	end
	return nil
end

function Forms.enabled(form, get_bool)
	local d = form and form ~= 0 and Forms.DEFS[form]
	if not d then return false end
	if d.feature then return get_bool ~= nil and get_bool(d.feature) == true end
	return true
end

-- may a player ask for this form in the Drive list? wants = his own kh2sora_anti_pick (only a noMenu form asks: Anti)
function Forms.picks(form, get_bool, wants)
	local d = form and form ~= 0 and Forms.DEFS[form]
	if not d then return false end
	if not d.noMenu then return true end
	return d.pickCost ~= nil and wants == true and get_bool ~= nil and get_bool(d.pickFeature) == true
end

-- the bars a form costs when it is chosen (cost = what the roll takes for Anti)
function Forms.pick_cost(form)
	local d = Forms.DEFS[form]
	return d.pickCost or d.cost
end

function Forms.can_predict(form, data, main_path)
	if form == nil or form == 0 or main_path then return true end
	return data ~= nil and data[form] == true
end

function Forms.hands(form)
	local d = form and form ~= 0 and Forms.DEFS[form]
	if not d then return 0 end
	return d.hands or 1
end

function Forms.param(form, key, own)
	local d = form and Forms.DEFS[form]
	if not d then return nil end
	return d.prty[key] or (d.plyr and d.plyr[key]) or (own and d.plyrOwn and d.plyrOwn[key]) or nil
end

local function clamp_lv(lv)
	lv = math.floor(tonumber(lv) or 1)
	return math.max(1, math.min(#VALOR_GROWTH, lv))
end

-- A growth ability's level 0..4 (out of range LV clamps to 1..7): in the owner form = its Growth, base = Growth - 1
-- (EXE; PUBLIC khwiki Growth_Ability), any other form = 0 (EXE: in a form only the form's growth
-- item counts; GUESS-light for forms other than Valor / Master / Limit).
function Forms.growth_owner(ability)
	for id, d in pairs(Forms.DEFS) do
		if d.growthAbility == ability then return id end
	end
	return nil
end

function Forms.growth_level(ability, form, lvs, on)
	if not on then return 0 end
	local oid = Forms.growth_owner(ability)
	local owner = oid and Forms.DEFS[oid]
	if not owner then return 0 end
	local g = owner.growth[clamp_lv(lvs and lvs[oid])] or 0
	if form == oid then return g end
	if (form or 0) == 0 then return math.max(0, g - 1) end
	return 0
end

local function lvs_of(lvs)
	if type(lvs) == "table" then return lvs end
	return { [Forms.ID.valor] = lvs } -- stage 1 callers pass Valor's LV
end

-- Stage 1 wrapper: the High Jump level for Valor's LV.
function Forms.hj_level(form, lv)
	return Forms.growth_level("highjump", form, lvs_of(lv), true)
end

-- Jump arc height and sequence. on = false (feature off) or High Jump level 0 -> the prty jump of the form (base:
-- Params; Master = 285 "jump", never "hjump"); level > 0 -> fmab HighJumpHeight[level] with the High Jump motion
-- (EXE).
function Forms.jump(form, lvs, on)
	local level = Forms.growth_level("highjump", form, lvs_of(lvs), on)
	if level > 0 then
		return Params.highJumpHeight.value[level], "hjump"
	end
	return Forms.param(form, "jumpHeight") or Params.jumpHeight.value, "jump"
end

-- Sora's own abilities stay equipped in the form, plus the form's (GUESS-light: CONTROLLER_REF E "Combo Plus / Air
-- Combo Plus apply"). The caller's set is not changed.
function Forms.limits(form, set)
	local sum = {}
	local d = form and Forms.DEFS[form]
	for k, v in pairs(d and d.ownAbilities == false and {} or set or {}) do
		sum[k] = v
	end
	if d then
		for k, v in pairs(d.items) do
			sum[k] = (sum[k] or 0) + v
		end
	end
	return Abil.limits(sum)
end

-- KH2 Sora's Keyblades: set code (W_EX010_<set>, lower case; "00" = W_EX010) -> item id, name.
-- DATA 03system item / went -> 00objentry (via Kairi sora_kb.h:71-95).
Forms.KEYBLADES_SRC = "DATA 03system item / went -> 00objentry (via Kairi sora_kb.h:71-95); str: DATA 03system stat Attack (keyblades research R1)"
Forms.KEYBLADES = {
	{ set = "00", item = 0x29, name = "Kingdom Key", str = 3 },
	{ set = "10", item = 0x2a, name = "Oathkeeper", str = 3 },
	{ set = "20", item = 0x2b, name = "Oblivion", str = 6 },
	{ set = "30", item = 0x1e0, name = "Star Seeker", str = 3 },
	{ set = "40", item = 0x1e1, name = "Hidden Dragon", str = 2 },
	{ set = "50", item = 0x1e4, name = "Hero's Crest", str = 4 },
	{ set = "60", item = 0x1e5, name = "Monochrome", str = 3 },
	{ set = "70", item = 0x1e6, name = "Follow the Wind", str = 3 },
	{ set = "80", item = 0x1e7, name = "Circle of Life", str = 4 },
	{ set = "90", item = 0x1e8, name = "Photon Debugger", str = 3 },
	{ set = "a0", item = 0x1e9, name = "Gull Wing", str = 2 },
	{ set = "b0", item = 0x1ea, name = "Rumbling Rose", str = 5 },
	{ set = "c0", item = 0x1eb, name = "Guardian Soul", str = 5 },
	{ set = "d0", item = 0x1ec, name = "Wishing Lamp", str = 4 },
	{ set = "e0", item = 0x1ed, name = "Decisive Pumpkin", str = 6 },
	{ set = "f0", item = 0x1ee, name = "Sleeping Lion", str = 5 },
	{ set = "g0", item = 0x1ef, name = "Sweet Memories", str = 0 },
	{ set = "h0", item = 0x1f0, name = "Mysterious Abyss", str = 3 },
	{ set = "j0", item = 0x1f1, name = "Fatal Crest", str = 3 },
	{ set = "k0", item = 0x1f2, name = "Bond of Flame", str = 4 },
	{ set = "m0", item = 0x1f3, name = "Fenrir", str = 7 },
	{ set = "n0", item = 0x1f4, name = "Ultima Weapon", str = 6 },
	{ set = "p0", item = 0x21f, name = "Two Become One", str = 5 },
	{ set = "r0", item = 0x220, name = "Winner's Proof", str = 5 },
}

local BY_SET = {}
for _, r in ipairs(Forms.KEYBLADES) do
	BY_SET[r.set] = r
end

-- The form slot takes any known set but the main slot's Kingdom Key: the two slots never hold the same Keyblade
-- (Kairi GUESS, sora_kb.h:4-5).
-- any = true (keyblades plan, kh2sora_feature_keyblades 1): the Kingdom Key too, because the main slot may hold another
-- blade then; the clash rule is Keyblades.form_slot.
function Forms.kb_ok(set, any)
	return type(set) == "string" and (any == true or set ~= "00") and BY_SET[set] ~= nil
end

function Forms.kb_row(set)
	return BY_SET[set]
end

-- The Strength is the owner's, not the blade's (damage EXE reads it from Sora): the status rebuild EXE adds
-- the main Keyblade's stat row and the form's own Keyblade's. Wisdom / Limit / Anti have no slot (no kbCvar): main only.
function Forms.attack(form, set, main, any)
	local d, n = Forms.DEFS[form or 0], main or Params.keyAttack.value
	local r = d and d.kbCvar and Forms.kb_ok(set, any) and BY_SET[set] -- any nil: "00" is the main slot's, never added twice
	return n + (r and r.str or 0)
end

-- KH2 never shows one Keyblade in both hands (GUESS, Kairi sora_kb.h:4-5); what it would show instead is not known: the
-- Kingdom Key (GUESS). Two Kingdom Keys (main "00", slot "00") stay: there is nothing else to fall back to.
function Forms.form_slot(main, slot)
	if slot == main then return "00", true end
	return slot, false
end

-- One Keyblade's mesh for a body ("sora" or a form key) and hand, when this client's build has it and the animation model it
-- $includemodel-s (builder/gmod/kbshared.py)
local KB_DIR = "models/kh2sora/kb/"
function Forms.kb_mesh(set, body, hand, has)
	if type(set) ~= "string" or not has then return nil end
	local bh = body .. "_" .. hand .. ".mdl"
	local mesh = KB_DIR .. set .. "_" .. bh
	return has(mesh) and has(KB_DIR .. "anim_" .. bh) and mesh or nil
end

-- Model path of a form's Keyblade (key nil = "valor", hand nil = "l" = its form slot), or nil (unknown set, or has(path)
-- false: the build lacks it -> the caller draws the right blade only, Review Focus 3). any as kb_ok. A build made before
-- keyblades task 10 has the form's own models (<key>_kb_l_<set>, <key>_kb_r = the Kingdom Key): still drawn.
function Forms.kb_model(set, has, key, any, hand)
	key, hand = key or "valor", hand or "l"
	if not Forms.kb_ok(set, any or hand == "r") or not has then
		return nil
	end
	local path = Forms.kb_mesh(set, key, hand, has)
	if path then return path end
	local old = hand == "l" and key .. "_kb_l_" .. set or set == "00" and key .. "_kb_r" or nil
	old = old and "models/kh2sora/" .. old .. ".mdl"
	return old and has(old) and old or nil
end

-- drive task 9: what a viewer draws for a Sora in form `form` (cl_parts.lua; Review Focus 3). body_ok = this client has
-- the form's body model; set / has as kb_model. -> nil for the base form, else
-- { form = key | nil, body = bool (false = base Sora drawn), kb_l = path | nil (nil = the right blade only),
--   why = nil | "nomodel" (no form body: base Sora) | "noset" (no left blade for that set) | "clash" (Forms.form_slot),
--   kb_r = path | nil (the right hand: main's, else the Kingdom Key's), set_r / set_l = the sets those two models show }
function Forms.draw_plan(form, body_ok, set, has, main)
	if not form or form == 0 then
		return nil
	end
	local key = Forms.name(form)
	if not key or not body_ok then
		return { form = key, body = false, kb_l = nil, why = "nomodel" }
	end
	if Forms.DEFS[form].noKeyblade then return { form = key, body = true } end -- anti task 6
	local out = { form = key, body = true, set_r = main or "00" }
	out.kb_r = Forms.kb_model(out.set_r, has, key, true, "r")
	if not out.kb_r then
		out.set_r, out.kb_r = "00", Forms.kb_model("00", has, key, true, "r")
	end
	if not Forms.DEFS[form].kbCvar then -- no form-slot Keyblade (one blade, or Anti): nothing to fall back from
		return out
	end
	local clash = false
	if main and Forms.kb_ok(set, true) then set, clash = Forms.form_slot(main, set) end
	out.kb_l = Forms.kb_model(set, has, key, main ~= nil)
	out.set_l = out.kb_l and set or nil
	out.why = out.kb_l == nil and "noset" or clash and "clash" or nil
	return out
end

return Forms
