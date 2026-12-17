-- Tells a player once per map, when he is Sora, that his OWN build is missing, incomplete or not the server's
-- (core/nobuild.lua NoBuild.mine): one chat line, also logged as "kh2sora: BUILD own=missing|nomodel|half|differ". Only the tables
-- the server predicts with count, and only switches that are on; nothing when the server itself lacks them
-- (sv_nobuild.lua tells him that). Looks once a second until it has told him: a switch can be turned on later.
local NoBuild = include("kh2sora/core/nobuild.lua")
local Forms = include("kh2sora/core/forms.lua")

local function isOn(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end

timer.Create("kh2sora_buildtell", 1, 0, function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not KH2Sora.IsSora(ply) or KH2Sora.GenLoad:waiting() > 0 then return end
	local mine = NoBuild.mine(NoBuild.needs(Forms.DEFS, isOn), KH2Sora.GenLoad:known(), file.Exists(NoBuild.MODEL, "GAME"))
	if not mine then return end
	timer.Remove("kh2sora_buildtell")
	chat.AddText(Color(255, 200, 80), "[GMODHearts] ", color_white, NoBuild.mine_chat(mine))
	KH2Sora.Log("BUILD own=%s", mine)
end)
