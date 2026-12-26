-- What a Sora wears (core/costume.lua): each player's own kh2sora_costume (userinfo); the server passes the word on as NW2String kh2sora_costume, as
-- sh_character.lua does whom he plays as. Each PC draws it from its own build; one that lacks it, in part or whole, draws normal Sora (one line a costume).
-- kh2sora_feature_costumes 0: nothing is passed on, asked for or drawn.
-- Client, the one place that knows how somebody looks:
--   KH2Sora.CostumeOf(ply) -> "none" | key         what this PC draws on him
--   KH2Sora.LookOf(ply) -> "sora" | "roxas" | key  whom and what: the costume, else KH2Sora.CharacterOf
--   KH2Sora.LookModels(look, body) -> { { part, path } .. } | nil      the models that hang on his hidden body ("sora" | a form's key): Roxas' three, a
--     costume's four; nil = Sora's own
--   KH2Sora.CostumesBuilt() -> { [key] = bool }    what this PC's build has (the menu)
-- Logs: "kh2sora: COSTUME ply=%d is=%s"; "kh2sora: COSTUME no <key> in this PC's build: drawn as normal Sora (run Setup again)"
KH2Sora = KH2Sora or {}
local Costume = include("kh2sora/core/costume.lua")
local Character = include("kh2sora/core/character.lua")
assert(Costume and Character, "kh2sora: a core file of sh_costume.lua did not load")
local NW = "kh2sora_costume"
local cvOn = GetConVar("kh2sora_feature_costumes")
local function on() return cvOn ~= nil and cvOn:GetBool() end

if SERVER then
	local function tell(ply) -- "none" is said once, too (why: sh_character.lua)
		if not on() or not KH2Sora.Arrived(ply) then return end
		local is, was = Costume.word(ply:GetInfo(NW)), ply:GetNW2Var(NW) -- a bot has no setting: none
		if was == is then return end
		ply:SetNW2String(NW, is)
		if is ~= (was or "none") then KH2Sora.Log("COSTUME ply=%d is=%s", ply:EntIndex(), is) end
	end
	timer.Create(NW, 0.5, 0, function()
		for _, ply in ipairs(player.GetAll()) do tell(ply) end
	end)
	return
end

CreateClientConVar(NW, "none", true, true, "what your Sora wears: none, nm (Halloween Town), xm (Christmas Town), tr (Space Paranoids), wi (Timeless River)")

local whole = {} -- key -> bool: the build stays as it is while the game runs
local function built(key)
	if whole[key] == nil then whole[key] = Costume.has(key, KH2Sora.HasFile) end
	return whole[key]
end
function KH2Sora.CostumesBuilt()
	local o = {}
	for i, r in ipairs(Costume.LIST) do if i > 1 then o[r[1]] = built(r[1]) end end
	return o
end

local said = {}
local function worn(key) -- built, and said once a costume when not
	if not built(key) and not said[key] then
		said[key] = true
		KH2Sora.Log("COSTUME no %s in this PC's build: drawn as normal Sora (run Setup again)", key)
	end
	return built(key)
end
function KH2Sora.CostumeOf(ply)
	if not on() then return "none" end
	-- (whom he plays as, not whom this PC can draw: a Roxas it lacks is normal Sora, without a costume he does not wear)
	return Costume.shown(ply:GetNW2String(NW, "none"), Character.clean(ply:GetNW2String("kh2sora_character", "sora")), worn)
end

function KH2Sora.LookOf(ply)
	local c = KH2Sora.CostumeOf(ply)
	return c ~= "none" and c or KH2Sora.CharacterOf(ply)
end

local lists = {} -- look -> body -> its list | false, worked out once (HasFile). Only read, never changed by those who ask
function KH2Sora.LookModels(look, body)
	local of = lists[look]
	if not of then of = {} lists[look] = of end
	if of[body] == nil then of[body] = Character.models(look, body, KH2Sora.HasFile) or Costume.models(look, body, KH2Sora.HasFile) or false end
	return of[body] or nil
end
