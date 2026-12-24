KH2Sora = KH2Sora or {}
-- GMod's chat box (left, 275 to 395 of 480 lines) lies on KH2's command menu and nothing in Lua can move it: chat.GetChatBoxPos only reads, the engine's
-- panel is in no tree that Lua reaches (seen live 2026-12-24), and hiding it (HUDShouldDraw "CHudChat") would take everybody's chat and break the addons
-- with a box of their own. So the chat stays as it is, and the mod's OWN lines are also drawn here, above the menu, while the KH2 HUD is shown (D-HUD-63).
--   KH2Sora.OwnLine(text)     whoever puts a line of ours into this client's chat calls it as well; the server's: net "kh2sora_line" (sv_ownlines.lua Say)
-- HUDPaint is not called while a boss's scene has the screen; the white of his hold (cl_boss.lua BossWhite), the ability page, the settings and the items' editor are left alone: the lines wait then.
-- The client's own kh2sora_chat_up 0 = only in the chat. No KH2 HUD: only in the chat too.
local OwnLines = include("kh2sora/core/ownlines.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
local cv = CreateClientConVar("kh2sora_chat_up", "1", true, false, "1 = GMODHearts' own chat messages are also shown above KH2's command menu, where the chat does not cover them (this client only)", 0, 1)
-- px at 1080 lines (ours)
local FONT, SIZE, GAP, WIDTH, PAD, TOP = "kh2sora_ownline", 22, 12, 620, 8, 40
local st = OwnLines.new()
local fontPx

function KH2Sora.OwnLine(text)
	if not cv:GetBool() then return end
	OwnLines.add(st, text, RealTime())
end
net.Receive("kh2sora_line", function() KH2Sora.OwnLine(net.ReadString()) end)

local function measure(s) return (surface.GetTextSize(s)) end

hook.Add("HUDPaint", "kh2sora_ownlines", function()
	if #st == 0 then return end
	local now = RealTime()
	if not cv:GetBool() then st = OwnLines.new() return end
	local top
	if KH2Sora.HudOn and KH2Sora.HudOn() and KH2Sora.CMenuTop and (KH2Sora.BossWhite or 0) <= 0 and not (KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen())
		and not (KH2Sora.ItemsMenuOpen and KH2Sora.ItemsMenuOpen()) then top = KH2Sora.CMenuTop() end
	if not top then return OwnLines.expire(st, now) end
	OwnLines.step(st, now, FrameTime())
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
	for _, e in ipairs(OwnLines.stack(st, low - TOP * k, height)) do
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
end)
