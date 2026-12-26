-- The little crown on Sora's head, on or off (user 2026-12-16): each player's own kh2sora_crown (userinfo); the server passes it on as NW2Bool
-- kh2sora_nocrown, so everybody sees him as he chose. KH2 has it as its own mesh part with its own texture (P_EX100.mdlx part 3, texture 2; its texture
-- animation even has an empty picture: DATA), so it is the material <form>_t2_a of the body models: an invisible material in its place hides it.
-- Log: "kh2sora: CROWN ply=%d on=0|1"
KH2Sora = KH2Sora or {}
local NW = "kh2sora_nocrown"

if SERVER then
	local function tell(ply) -- a crown that is on is said once, too (why: sh_character.lua)
		if not KH2Sora.Arrived(ply) then return end
		local off, was = ply:GetInfo("kh2sora_crown") ~= "1", ply:GetNW2Var(NW) -- a bot has no setting: none
		if was == off then return end
		ply:SetNW2Bool(NW, off)
		if off ~= (was or false) then KH2Sora.Log("CROWN ply=%d on=%d", ply:EntIndex(), off and 0 or 1) end
	end
	timer.Create("kh2sora_crown", 0.5, 0, function()
		for _, ply in ipairs(player.GetAll()) do tell(ply) end
	end)
	return
end

CreateClientConVar("kh2sora_crown", "0", true, true, "1 = your Sora wears the little crown, 0 = not (as KH2 starts)", 0, 1)
CreateMaterial("kh2sora_nocrown", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$no_draw"] = "1" })
local NONE = "!kh2sora_nocrown"

local slots = {} -- model -> the crown's material index | false
local function slot(ent)
	local mdl = ent:GetModel() or ""
	if slots[mdl] == nil then
		slots[mdl] = false
		for i, m in ipairs(ent:GetMaterials()) do
			if string.match(m, "kh2sora/%a+_t2_a$") then slots[mdl] = i - 1 end
		end
	end
	return slots[mdl]
end
-- ent -> the index hidden on it. Kept here: the client's GetSubMaterial answers "" for what was set there (decided s9: it never came back)
local hidden = setmetatable({}, { __mode = "k" })
local function apply(ent, off)
	if not IsValid(ent) then return end
	local i = slot(ent)
	local was = hidden[ent]
	if was and (not off or was ~= i) then
		ent:SetSubMaterial(was, KH2Sora.PlainMaterial and KH2Sora.PlainMaterial(ent, was) or nil)
		hidden[ent] = nil
	end
	if i and off then -- every frame: GMod may have cleared it
		ent:SetSubMaterial(i, NONE)
		hidden[ent] = i
	end
end

hook.Add("Think", "kh2sora_crown", function()
	for _, ply in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(ply) then
			local off = ply:GetNW2Bool(NW, false)
			apply(ply, off)
			if KH2Sora.PartEnt then
				apply(KH2Sora.PartEnt(ply, "body"), off) -- a Drive Form's own body
				apply(KH2Sora.PartEnt(ply, "skin"), off) -- its clothes on normal Sora (a costume and Roxas have no crown)
			end
			if not ply:Alive() then
				apply(ply:GetRagdollEntity(), off)
				if KH2Sora.RagSkin then apply(KH2Sora.RagSkin(ply), off) end
			end
			local fl = not ply:Alive() and KH2Sora.FloatOf and KH2Sora.FloatOf(ply)
			if fl then apply(fl.body, off) apply(fl.skin, off) end -- D-BOSS-89
		elseif hidden[ply] then
			apply(ply, false) -- no hole in his next model
		end
	end
end)
