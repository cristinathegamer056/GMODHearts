KH2Sora = KH2Sora or {}
-- GMODHearts' own messages: in our box above KH2's command menu, not in the chat (decided, 2026-12-25; D-HUD-63). GMod's chat box (left, 275 to 395 of 480 lines)
-- lies on that menu and nothing in Lua can move it: chat.GetChatBoxPos only reads, the engine's panel is in no tree that Lua reaches (seen live 2026-12-24), and
-- hiding it (HUDShouldDraw "CHudChat") would take everybody's chat. Other people's messages stay there, untouched.
--   KH2Sora.OwnLine(text[, about, mark])     THE way for a message of ours on this client; the server's come by net "kh2sora_line" (sv_ownlines.lua KH2Sora.Say). No other file
--                             writes into the chat (tests/test_ownlines.lua). Every one is in the console too: "kh2sora: MESSAGE <text>"
--                             about, mark: core/ownlines.lua (a duel invite must be answered within 15 s: not kept behind a menu). KH2Sora.OwnLineOver(about[, all]): all = also one that is on the screen
--   KH2Sora.OwnCovered() -> bool     a menu or the white lies over the box and the command menu
-- Where the box cannot be seen a message goes into the chat instead, once: the client's own kh2sora_chat_up 0; no KH2 HUD (not Sora, dead, switched off, a build
-- without the menu); no HUDPaint (the Camera tool, an addon or a map that hides every HUD). In a boss's start scene the box shows what must be read now (mark SOON_MARK), the rest waits. Behind what goes by it waits: a menu, the white
-- of his hold, joining (not what must be answered at once, and not for somebody without a box). (cl_drawhud 0 does not stop HUDPaint, seen live: cl_menu.lua. The KH2 HUD and the box stay, the chat goes.)
local OwnLines = include("kh2sora/core/ownlines.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
local NetEnd = include("kh2sora/core/netend.lua")
local cv = CreateClientConVar("kh2sora_chat_up", "1", true, false, "1 = GMODHearts' own messages are shown in a box above KH2's command menu, 0 = in the chat (this client only)", 0, 1)
-- px at 1080 lines (ours)
local FONT, SIZE, GAP, WIDTH, PAD, TOP = "kh2sora_ownline", 22, 12, 620, 8, 40
-- in a boss fight the box ends under his HP bar and Saix's gauge (KH2's 416 lines; seen live: its claymore ends at 64)
local FIGHT_TOP = 72
local st = OwnLines.new()
local fontPx
local painted = false -- HUDPaint came since the last Think

local function toChat(text) chat.AddText(Color(255, 200, 80), "[GMODHearts] ", color_white, text) end

function KH2Sora.OwnLine(text, about, mark)
	text = tostring(text or "")
	if text == "" then return end
	KH2Sora.Log("MESSAGE %s", text)
	if KH2Sora.SetMenuNote then KH2Sora.SetMenuNote(text, about) end -- (it waits here as well, for when that screen is closed)
	if not cv:GetBool() then return toChat(text) end
	local over = OwnLines.add(st, text, about, mark)
	if over then toChat(over) end
end
function KH2Sora.OwnLineOver(about, all) OwnLines.drop(st, about, all) end
net.Receive("kh2sora_line", function()
	local text, about = net.ReadString(), net.ReadString()
	KH2Sora.OwnLine(text, about, net.ReadUInt(2))
end)

-- the server sends its messages only to a game that has said this; until then they are chat
local function ready()
	net.Start("kh2sora_line")
	NetEnd.server()
end
hook.Add("InitPostEntity", "kh2sora_ownlines", ready)
if IsValid(LocalPlayer()) then ready() end -- Lua refresh

-- something of ours or of GMod's lies over the place, for a while
local function covered()
	return (KH2Sora.BossWhite or 0) > 0 or KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() or KH2Sora.ItemsMenuOpen and KH2Sora.ItemsMenuOpen()
		or gui.IsGameUIVisible() or IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible()
end
function KH2Sora.OwnCovered() return covered() and true or false end
local function menuTop() return KH2Sora.HudOn and KH2Sora.HudOn() and KH2Sora.CMenuTop and KH2Sora.CMenuTop() or nil end

hook.Add("Think", "kh2sora_ownlines", function()
	local was = painted
	painted = false
	if #st == 0 then return end
	local me, how = LocalPlayer(), "none"
	if not cv:GetBool() then how = "off"
	elseif not IsValid(me) then how = "wait"
	elseif menuTop() then -- (first: who has no box waits behind no menu for it)
		if covered() then how = "wait" elseif was then how = "box" elseif KH2Sora.BossIntroWants and KH2Sora.BossIntroWants(me) then how = "wait" end
	end
	for _, text in ipairs(OwnLines.think(st, FrameTime(), how) or {}) do toChat(text) end
end)

local function measure(s) return (surface.GetTextSize(s)) end

-- scene = a boss's start scene has the screen: only what must be read now, at the place where it stands afterwards
local function box(scene)
	if #st == 0 or not cv:GetBool() or covered() then return end
	local top = menuTop()
	if not top then return end
	local L = HudLayout.frame(ScrW(), ScrH())
	local k = L.unit * HudLayout.FRAME_H / 1080
	local left = math.max(math.floor(L.at.left), 8) -- where the menu's own picture begins
	local px = math.max(12, math.floor(SIZE * k + 0.5))
	if fontPx ~= px then
		fontPx = px
		surface.CreateFont(FONT, { font = "Verdana", size = px, weight = 700, extended = true })
	end
	surface.SetFont(FONT)
	local width = math.min(WIDTH * k, ScrW() - left - 2 * PAD * k)
	local _, rowH = surface.GetTextSize("Ag")
	local pad = math.floor(PAD * k)
	local function height(l)
		if l.px ~= px or l.w ~= width then l.px, l.w, l.rows = px, width, OwnLines.wrap(l.text, width - 2 * pad, measure) end
		return #l.rows * rowH + pad + 2
	end
	local low = math.floor(top - GAP * k)
	local fight = scene or KH2Sora.BossBar and KH2Sora.BossBar()
	local room = low - (fight and FIGHT_TOP * L.unit + L.top * L.unit or TOP * k)
	OwnLines.step(st, FrameTime(), room, height, scene)
	for _, e in ipairs(OwnLines.stack(st, room, height, scene)) do
		local y, w = low + e.y, 0
		for _, r in ipairs(e.line.rows) do w = math.max(w, measure(r)) end
		surface.SetDrawColor(8, 16, 48, 190 * e.a)
		surface.DrawRect(left, y, w + 2 * pad, height(e.line) - 2)
		surface.SetDrawColor(120, 170, 255, 220 * e.a)
		surface.DrawRect(left, y, math.max(2, math.floor(3 * k)), height(e.line) - 2)
		for i, r in ipairs(e.line.rows) do
			local ty = y + math.floor(pad / 2) + (i - 1) * rowH
			surface.SetTextColor(0, 0, 0, 220 * e.a)
			surface.SetTextPos(left + pad + 1, ty + 1)
			surface.DrawText(r)
			surface.SetTextColor(255, 255, 255, 255 * e.a)
			surface.SetTextPos(left + pad, ty)
			surface.DrawText(r)
		end
	end
end

-- (Background: what stands in the world and KH2's prompts are drawn over it)
hook.Add("HUDPaintBackground", "kh2sora_ownlines", function()
	-- the names over the players' heads first: with a hook of their own they came over the box and its words (seen live; GMod does not promise the order of two hooks)
	if KH2Sora.NameTagsPaint then
		local ok, err = pcall(KH2Sora.NameTagsPaint)
		if not ok then ErrorNoHalt("kh2sora: NAMETAG " .. tostring(err) .. "\n") end
	end
	painted = true
	box(false)
end)
-- KH2's start scene takes every Lua HUD away. A line that must be read now would go into the chat, whose place is over the command menu (seen live, PC and disc build):
-- it is shown here instead. (PostDrawHUD comes all the same: cl_white.lua)
hook.Add("PostDrawHUD", "kh2sora_ownlines", function()
	if #st == 0 or not (KH2Sora.BossIntroHides and KH2Sora.BossIntroHides()) then return end
	painted = true
	cam.Start2D() -- (this hook promises no 2D space)
	local ok, err = pcall(box, true)
	cam.End2D()
	if not ok then ErrorNoHalt("kh2sora: OWNLINE " .. tostring(err) .. "\n") end
end)
