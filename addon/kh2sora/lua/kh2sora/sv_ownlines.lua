if not SERVER then return end
KH2Sora = KH2Sora or {}
-- KH2Sora.Say(ply, line[, about, mark])     THE way for a message of the mod's own to one player: his cl_ownlines.lua shows it in our box above the command menu, or in his chat
-- where that cannot be seen (D-HUD-63). His game has to say first that it has the box (the same net message, empty, once he is there): a bot, a game still
-- loading or one with an older GMODHearts gets the line as chat. Never both. about, mark: core/ownlines.lua.
local NetEnd = include("kh2sora/core/netend.lua")
util.AddNetworkString("kh2sora_line")
net.Receive("kh2sora_line", function(_, ply) if IsValid(ply) then ply.kh2sora_box = true end end)

function KH2Sora.Say(ply, line, about, mark)
	if not IsValid(ply) or not line then return end
	if not ply.kh2sora_box then return ply:ChatPrint(line) end
	net.Start("kh2sora_line")
	net.WriteString(line)
	net.WriteString(about or "")
	net.WriteUInt(mark or 0, 2)
	NetEnd.to(ply)
end
