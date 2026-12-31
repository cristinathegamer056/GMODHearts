-- Shared ability reader (aircombo1 task 1; aircombo2 task 1 adds aerialsweep / aerialspiral / aerialfinish / aerialdive): the equipped abilities of a Sora as a set { [name] = copies } for core/abil.lua.
-- Reads the replicated kh2sora_ability_* ConVars (same on client and server, so prediction agrees). HUD H4: per player with
-- kh2sora_feature_hud 1 (below). keyblades task 7: with kh2sora_feature_keyblades 1 his
-- Keyblade's built-in ability is one more copy (sh_keyblade.lua KbAbilCopies; the returned set is then a new table).
-- abilities_a task 1: + slapshot / dodgeslash / slidedash / guardbreak / flashstep / comboplus (kh2sora_ability_*); the set
-- goes through Abil.gate_a with kh2sora_feature_abilities_a, so with the feature 0 those six read as 0 (= exactly main).
-- support_a task 3: + secondchance / oncemore / damagecontrol / comboboost / aircomboboost / defender, gated by
-- kh2sora_feature_support (Abil.gate_support). Only server code uses those six (sv_combat.lua, sv_hurt.lua).
-- magic 2 tasks 5 / 7: + the nine support abilities of Magic (Abil.STAGE_MP), through Abil.gate_mp with kh2sora_feature_mpabil.
-- abilities_b task 1: + explosion / vicinitybreak, gated by kh2sora_feature_abilities_b (Abil.gate_b).
--   KH2Sora.AbilBOn() -> bool = that feature (a function, not one more ConVar local in sh_move.lua's Move: LuaJIT's 60 upvalues)
-- abilities_c task 1: + upperslash / finishingleap / horizontalslash / counterguard / retaliatingslash / magnetburst, gated by
--   kh2sora_feature_abilities_c (Abil.gate_c). KH2Sora.AbilCOn() -> bool = that feature
KH2Sora = KH2Sora or {}
local Abil = include("kh2sora/core/abil.lua")
local AbilMenu = include("kh2sora/core/abilmenu.lua")
local Forms = include("kh2sora/core/forms.lua")

local NAMES = { "aircomboplus", "finishingplus", "negativecombo", "combomaster", "aerialrecovery",
	"aerialsweep", "aerialspiral", "aerialfinish", "aerialdive", -- these four: aircombo2 task 1 (core/abil.lua DEFS stat ids)
	"slapshot", "dodgeslash", "slidedash", "guardbreak", "flashstep", "comboplus", -- abilities_a task 1 (Abil.STAGE_A)
	"explosion", "vicinitybreak", -- abilities_b task 1 (Abil.STAGE_B)
	"upperslash", "finishingleap", "horizontalslash", "counterguard", "retaliatingslash", "magnetburst", -- abilities_c task 1 (Abil.STAGE_C)
	"secondchance", "oncemore", "damagecontrol", "comboboost", "aircomboboost", "defender", -- support_a task 3 (Abil.SUPPORT_A)
	"itemboost", -- items plan (sv_items.lua)
	"trinitylimit", "combinationboost" } -- sh_trinity.lua (with its switch 0 nobody asks for them)
for _, name in ipairs(Abil.STAGE_MP) do NAMES[#NAMES + 1] = name end -- magic 2
local cvs = {}
local cvAbilA, cvAbilB, cvAbilC, cvSupport, cvMp

function KH2Sora.AbilBOn()
	cvAbilB = cvAbilB or GetConVar("kh2sora_feature_abilities_b")
	return cvAbilB ~= nil and cvAbilB:GetBool()
end
function KH2Sora.AbilCOn()
	cvAbilC = cvAbilC or GetConVar("kh2sora_feature_abilities_c")
	return cvAbilC ~= nil and cvAbilC:GetBool()
end

local function cvGet(name)
	local cv = cvs[name]
	if not cv then
		cv = GetConVar(name)
		cvs[name] = cv
	end
	return cv
end
local function cvOn(name)
	local cv = cvGet(name)
	return cv ~= nil and cv:GetBool()
end

-- HUD H4 task 16 -------------------------------------------------------------------------------------------------------
-- With kh2sora_feature_hud 1 a player's set is his own loadout (NW2String "kh2sora_abil", written by sv_abil.lua); without
-- one (feature 0, no bake on the server, not published yet) it is the ConVars, as before.
--   KH2Sora.AbilOn() -> bool            the feature
--   KH2Sora.AbilLevel(name) -> n        0 = the ability does nothing now (its feature is 0; growth: its level)
--   KH2Sora.GrowthOn(ply, name) -> bool "dodgeroll" | "highjump" | "aerialdodge" | "quickrun" not switched off by this player
--   KH2Sora.RollLevel(ply) -> 0..4      his Dodge Roll level
--   KH2Sora.AbilConvars() -> set        the starting set
function KH2Sora.AbilOn() return cvOn("kh2sora_feature_hud") end

function KH2Sora.AbilLevel(name)
	local d = Abil.DEFS[name]
	if not d or d.feature and not cvOn("kh2sora_feature_" .. d.feature) then return 0 end
	if d.needs and not cvOn("kh2sora_feature_" .. d.needs) then return 0 end
	if d.growth == "roll" then
		local cv = cvGet("kh2sora_roll_level")
		return cv and math.max(0, math.min(4, cv:GetInt())) or 0
	elseif d.growth == "form" then
		local id = Forms.growth_owner(name)
		local own = id and Forms.DEFS[id]
		local cv = own and cvGet(own.lvCvar)
		return Forms.growth_level(name, 0, { [id or 0] = cv and cv:GetInt() or 1 }, true)
	end
	return 1
end

local function loadoutOf(ply)
	return KH2Sora.AbilOn() and ply and ply.GetNW2String and ply:GetNW2String("kh2sora_abil", "") or ""
end
local NO_SET = {}
function KH2Sora.GrowthOn(ply, name)
	return AbilMenu.growth_on(AbilMenu.look(true, loadoutOf(ply), NO_SET), name)
end
function KH2Sora.RollLevel(ply)
	return KH2Sora.GrowthOn(ply, "dodgeroll") and KH2Sora.AbilLevel("dodgeroll") or 0
end

function KH2Sora.AbilSet(ply)
	local s = loadoutOf(ply)
	local set = s ~= "" and AbilMenu.effective(true, s, nil) or KH2Sora.AbilConvars()
	for _, name in ipairs(NAMES) do set[name] = set[name] or 0 end
	if KH2Sora.KbOn and KH2Sora.KbOn() then set = KH2Sora.KbAbilCopies(ply, set) end -- before the gate: a Keyblade's stage A ability too
	cvAbilA = cvAbilA or GetConVar("kh2sora_feature_abilities_a")
	cvSupport = cvSupport or GetConVar("kh2sora_feature_support")
	Abil.gate_b(set, KH2Sora.AbilBOn())
	Abil.gate_c(set, KH2Sora.AbilCOn())
	Abil.gate_support(set, cvSupport and cvSupport:GetBool() or false)
	cvMp = cvMp or GetConVar("kh2sora_feature_mpabil")
	Abil.gate_mp(set, cvMp and cvMp:GetBool() or false)
	return Abil.gate_a(set, cvAbilA and cvAbilA:GetBool() or false)
end

-- What the Move hook wants of them, in every tick (sh_move.lua): kept for as long as everything it is made of is the same, and that is asked every time:
-- his saved loadout (or each kh2sora_ability_* ConVar, without one), his Keyblades' own abilities (the form's too), and the five switches of the gates.
--   KH2Sora.AbilKept(ply) -> { set = KH2Sora.AbilSet(ply), limits = Abil.limits(set), forms = { [form] = Forms.limits(form, set) } }   only to be read
local kept = setmetatable({}, { __mode = "k" }) -- ply -> such a table with what it was made of
local FORMS = { __index = function(t, form) -- worked out when asked for the first time: a step reads the one form he is in
	if not Forms.DEFS[form] then return nil end
	local v = Forms.limits(form, t.of)
	rawset(t, form, v)
	return v
end }
local function sameConvars(list)
	for i = 1, #NAMES do
		local cv = cvGet("kh2sora_ability_" .. NAMES[i])
		if list[i] ~= (cv and cv:GetInt() or 0) then return false end
	end
	return true
end
function KH2Sora.AbilKept(ply)
	local s = loadoutOf(ply)
	local own = s ~= "" and AbilMenu.look(true, s, nil) ~= nil
	cvAbilA = cvAbilA or GetConVar("kh2sora_feature_abilities_a")
	cvSupport = cvSupport or GetConVar("kh2sora_feature_support")
	cvMp = cvMp or GetConVar("kh2sora_feature_mpabil")
	local a, b, c = cvAbilA and cvAbilA:GetBool() or false, KH2Sora.AbilBOn(), KH2Sora.AbilCOn()
	local sup, mp = cvSupport and cvSupport:GetBool() or false, cvMp and cvMp:GetBool() or false
	local kb1, kb2
	if KH2Sora.KbOn and KH2Sora.KbOn() then kb1, kb2 = KH2Sora.KbAbilNames(ply) end
	local k = kept[ply]
	if k and k.s == s and k.own == own and k.a == a and k.b == b and k.c == c and k.sup == sup and k.mp == mp and k.kb1 == kb1 and k.kb2 == kb2
		and (own or sameConvars(k.cvs)) then return k end
	k = { s = s, own = own, a = a, b = b, c = c, sup = sup, mp = mp, kb1 = kb1, kb2 = kb2 }
	if not own then
		k.cvs = {}
		for i, name in ipairs(NAMES) do local cv = cvGet("kh2sora_ability_" .. name); k.cvs[i] = cv and cv:GetInt() or 0 end
	end
	k.set = KH2Sora.AbilSet(ply)
	k.limits = Abil.limits(k.set)
	k.forms = setmetatable({ of = k.set }, FORMS)
	kept[ply] = k
	return k
end

function KH2Sora.AbilConvars()
	local set = {}
	for _, name in ipairs(NAMES) do
		local cv = cvGet("kh2sora_ability_" .. name)
		set[name] = cv and cv:GetInt() or 0
	end
	return set
end
