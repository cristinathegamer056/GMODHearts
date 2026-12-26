-- Roxas's own clothes for each Drive Form (decided, 2026-12-26; KH2 has none, D-ROX-5): Setup draws them on each PC (builder/gmod/roxasforms); they are skins
-- of his models (core/character.lua). Each player's own kh2sora_form_clothes (userinfo, on from the start) says whether his Roxas wears them; the server
-- passes it on as NW2Bool kh2sora_plainforms, as sh_crown.lua does the crown, so everybody sees him as he chose. A PC whose build has none draws his
-- normal clothes (one line). kh2sora_feature_formclothes 0: normal clothes for everybody.
--   KH2Sora.FormClothes(ply, form key | nil) -> 0 | skin      client: what this PC draws on him in that form (cl_parts.lua, cl_face.lua)
--   KH2Sora.FormClothesBuilt() -> bool                        client: this PC's build has them (the menu)
-- Logs: "kh2sora: FORMCLOTHES ply=%d on=0|1"; "kh2sora: FORMCLOTHES none in this PC's build: .."
KH2Sora = KH2Sora or {}
local Character = include("kh2sora/core/character.lua")
assert(Character, "kh2sora: character.lua failed to load")
local NW, CV = "kh2sora_plainforms", "kh2sora_form_clothes"
local cvOn = GetConVar("kh2sora_feature_formclothes")
local function on() return cvOn ~= nil and cvOn:GetBool() end

if SERVER then
	local function tell(ply) -- "on" is said once, too (why: sh_character.lua)
		if not on() or not KH2Sora.Arrived(ply) then return end
		local plain, was = ply:GetInfo(CV) == "0", ply:GetNW2Var(NW) -- a bot has no setting: on
		if was == plain then return end
		ply:SetNW2Bool(NW, plain)
		if plain ~= (was or false) then KH2Sora.Log("FORMCLOTHES ply=%d on=%d", ply:EntIndex(), plain and 0 or 1) end
	end
	timer.Create("kh2sora_formclothes", 0.5, 0, function()
		for _, ply in ipairs(player.GetAll()) do tell(ply) end
	end)
	return
end

CreateClientConVar(CV, "1", true, true, "1 = your Roxas has clothes of his own in each Drive Form, 0 = his normal ones in all of them", 0, 1)
local there, said = nil, false -- there = this PC's build has them: asked once (HasFile)
function KH2Sora.FormClothesBuilt()
	if there == nil then there = Character.outfits(KH2Sora.HasFile) end
	return there
end
local skins = {} -- form key -> its skin | 0: the build stays as it is while the game runs
function KH2Sora.FormClothes(ply, form)
	if not form or not on() or ply:GetNW2Bool(NW, false) or KH2Sora.CharacterOf(ply) ~= "roxas" then return 0 end
	if not skins[form] then
		skins[form] = Character.outfit(form, KH2Sora.HasFile)
		if not said and not KH2Sora.FormClothesBuilt() then
			said = true
			KH2Sora.Log("FORMCLOTHES none in this PC's build: Roxas's normal clothes in every form (run Setup again)")
		end
	end
	return skins[form]
end
