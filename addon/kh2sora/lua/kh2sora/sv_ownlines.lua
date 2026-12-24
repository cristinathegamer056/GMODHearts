if not SERVER then return end
KH2Sora = KH2Sora or {}
-- KH2Sora.Say(ply, line) -> true     a line of the mod's own into one player's chat, and to his cl_ownlines.lua, which shows it above the command menu
-- (the chat box lies on that menu, D-HUD-63). The chat has it once, as ever.
local NetEnd = include("kh2sora/core/netend.lua")
util.AddNetworkString("kh2sora_line")

function KH2Sora.Say(ply, line)
	ply:ChatPrint(line)
	if not ply:IsBot() then
		net.Start("kh2sora_line")
		net.WriteString(line)
		NetEnd.to(ply)
	end
	return true
end
