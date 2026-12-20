-- Sora or Roxas (core/character.lua): each player's own kh2sora_character (userinfo); the server passes it on as NW2String kh2sora_character, so
-- everybody sees him as he chose. A PC whose build has no Roxas draws Sora (one line).
--   KH2Sora.CharacterOf(ply) -> "sora" | "roxas"      client: what this PC draws
--   KH2Sora.HideBody(ent, on)      client: his Sora body is not drawn, but still moves: Roxas' parts hang on it (cl_parts.lua)
-- Log: "kh2sora: CHARACTER ply=%d is=%s"
KH2Sora = KH2Sora or {}
local Character = include("kh2sora/core/character.lua")
assert(Character, "kh2sora: character.lua failed to load")
local NW = "kh2sora_character"

if SERVER then
	timer.Create("kh2sora_character", 0.5, 0, function()
		for _, ply in ipairs(player.GetAll()) do
			local is = Character.clean(ply:GetInfo(NW)) -- a bot has no setting: Sora
			if ply:GetNW2String(NW, "sora") ~= is then
				ply:SetNW2String(NW, is)
				KH2Sora.Log("CHARACTER ply=%d is=%s", ply:EntIndex(), is)
			end
		end
	end)
	return
end

CreateClientConVar(NW, "sora", true, true, "who you play as: sora or roxas (the look and the voice)")
local has = {}
function KH2Sora.HasFile(path) -- this PC's build; it stays as it is while the game runs
	if has[path] == nil then has[path] = file.Exists(path, "GAME") end
	return has[path]
end
local said = false
function KH2Sora.CharacterOf(ply)
	local want = ply:GetNW2String(NW, "sora")
	local is = Character.shown(want, KH2Sora.HasFile)
	if is ~= Character.clean(want) and not said then
		said = true
		KH2Sora.Log("CHARACTER no Roxas in this PC's build: drawn as Sora (run Setup again)")
	end
	return is
end

CreateMaterial("kh2sora_nobody", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$no_draw"] = "1" })
local NOBODY = "!kh2sora_nobody"
local hidden = setmetatable({}, { __mode = "k" }) -- ent -> { model, how many materials }
function KH2Sora.HideBody(ent, on)
	local h = hidden[ent]
	if not IsValid(ent) or not on and not h then return end
	if on and (not h or h[1] ~= ent:GetModel()) then
		h = { ent:GetModel(), math.max(#ent:GetMaterials(), h and h[2] or 0) }
		hidden[ent] = h
	end
	for i = 0, h[2] - 1 do ent:SetSubMaterial(i, on and NOBODY or nil) end -- on: every frame, the crown and the face set theirs too
	if not on then hidden[ent] = nil end
end
function KH2Sora.PlainMaterial(ent) return hidden[ent] and NOBODY or nil end -- what a slot of this model goes back to (cl_face.lua)
