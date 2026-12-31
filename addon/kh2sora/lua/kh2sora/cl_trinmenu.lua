-- The Limit list of the command menu's second page (Trinity plan T5): KH2's place for Trinity Limit. The row: core/trinmenu.lua ; the page: cl_cmenu.lua.
-- The rules and what the Limit does are other files'. Each may be missing: then, and with kh2sora_feature_trinity 0, there is no Limit row, and nothing here fails.
--   core/trinity.lua              Trinity.can(s) -> true | nil, why
--   KH2Sora.TrinityState(ply) -> s     the s of Trinity.can (all but `duel`, which is asked here too), and s.below = less MP than it costs (KH2 lets him: orange)
--   KH2Sora.TrinityAsk()          he wants it now ; missing: nothing happens, the menu's one line "CMENU pick trinity ok=0 why=noask"
--   KH2Sora.TrinityRows(fresh) -> rows | nil, why     fresh (a press): his state is read now, else every AGE
--   KH2Sora.TrinityWhy() -> nil | key of TrinMenu.WHY ; KH2Sora.TrinityTell(why): that line in our box ; KH2Sora.TrinityChoose(src) -> ok, why
-- Command: kh2sora_limit (opens / closes the list). No key by itself.
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local TrinMenu = include("kh2sora/core/trinmenu.lua")
assert(TrinMenu, "kh2sora: core/trinmenu.lua did not load")

local Trinity = file.Exists("kh2sora/core/trinity.lua", "LUA") and include("kh2sora/core/trinity.lua") or nil
local AGE = 0.1 -- s, ours (as cl_cmenu.lua ROWS_AGE)
local cvOn
local view, rows, rowsWhy, rowsAt = TrinMenu.new(), nil, nil, -1

local function ask() -- -> why he cannot | nil, s
	cvOn = cvOn or GetConVar("kh2sora_feature_trinity")
	if not (cvOn and cvOn:GetBool()) then return "off" end
	if not (Trinity and Trinity.can and KH2Sora.TrinityState) then return "nodata" end
	local ply = LocalPlayer()
	if not IsValid(ply) or not KH2Sora.IsSora(ply) then return "sora" end
	local s = KH2Sora.TrinityState(ply)
	if not s then return "busy" end
	local ok, why = Trinity.can(s)
	if ok and KH2Sora.DuelOpp and KH2Sora.DuelOpp(ply) ~= nil then ok, why = nil, "duel" end -- (off in duels: the user, 2026-12-29)
	return not ok and (why or "busy") or nil, s
end
function KH2Sora.TrinityWhy() return (ask()) end

function KH2Sora.TrinityRows(fresh)
	local t = RealTime()
	if fresh or t - rowsAt >= AGE or t < rowsAt then
		local why, s = ask()
		rows, rowsWhy = TrinMenu.fill(view, why, s ~= nil and s.below == true)
		rowsAt = t
	end
	return rows, rowsWhy
end

function KH2Sora.TrinityTell(why)
	if KH2Sora.OwnLine then KH2Sora.OwnLine(TrinMenu.line(why), "trinity") end
end

function KH2Sora.TrinityChoose()
	local why = ask()
	if why then
		KH2Sora.TrinityTell(why)
		return false, why
	end
	if not KH2Sora.TrinityAsk then return false, "noask" end
	KH2Sora.TrinityAsk()
	return true
end

concommand.Add("kh2sora_limit", function()
	local why = ask()
	if why == "off" or why == "nodata" then return KH2Sora.TrinityTell(why) end
	if KH2Sora.CMenuLimits and KH2Sora.CMenuLimits("cmd") then return end
	if KH2Sora.OwnLine then KH2Sora.OwnLine("The Limits are in the command menu, with the Keyblade in your hand.", "trinity") end -- (KH2's screen is off, or he holds another weapon)
end, nil, "GMODHearts: open / close the list of Limits in KH2's command menu (kh2sora_feature_trinity 1; bind it to a key)")
