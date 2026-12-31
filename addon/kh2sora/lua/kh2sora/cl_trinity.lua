-- Trinity Limit on the screen (Trinity plan T4): "Break" in the Reaction slot, the time gauge. Only for who does it. Everything is read from his own networked state (KH2Sora.TrinityOf),
-- nothing is sent. The light: cl_limit.lua ; the menu's row "Stop": cl_cmenu.lua ; sounds, voice and trail: the motion's own rows of the build. No hit counter: KH2 opens none (EXE)
--   KH2Sora.TrinityDrawn() -> bool     his model has the motion (sh_trinity.lua: a build without it gets no row)
--   KH2Sora.TrinityRuns() -> bool ; KH2Sora.TrinityBreak() -> bool: "Break" is on his screen ; KH2Sora.TrinityStops() -> bool: Limit's row is "Stop" ; KH2Sora.TrinityStop(): it was chosen
-- Break's rule is its own (core/trinmove.lua brk): from GFR 215 on, through the whole next pass, until the last motion is over (FOOTAGE)
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local TrinMove = include("kh2sora/core/trinmove.lua")
local Gauge = include("kh2sora/core/tringauge.lua")
local Glyph = include("kh2sora/core/glyph.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
assert(TrinMove and Gauge and Glyph and HudLayout, "kh2sora: cl_trinity.lua: a core file did not load")

local drawnModel, drawn = nil, false
function KH2Sora.TrinityDrawn()
	local ply = LocalPlayer()
	if not IsValid(ply) then return false end
	local mdl = ply:GetModel()
	if mdl ~= drawnModel then drawnModel, drawn = mdl, (ply:LookupSequence(TrinMove.MOTION) or -1) >= 0 end
	return drawn
end

local function own()
	local ply = LocalPlayer()
	return IsValid(ply) and ply:Alive() and KH2Sora.IsSora(ply) and KH2Sora.TrinityOf and KH2Sora.TrinityOf(ply) or nil
end
function KH2Sora.TrinityRuns() return own() ~= nil end
function KH2Sora.TrinityBreak()
	local f = own()
	return f ~= nil and TrinMove.brk(f)
end
function KH2Sora.TrinityStops()
	local f = own()
	return f ~= nil and TrinMove.stops(f)
end
function KH2Sora.TrinityStop()
	if not KH2Sora.TrinityStops() then return false end
	KH2Sora.TrinityAsk()
	return true
end

local TEXT = "Break" -- DATA 03system cmd 621 MessageId 48482
local KEY = { ps = "", xbox = "Y  ", kb = "E  " } -- before the name in the plain box (as cl_limit.lua)
local shown = false
hook.Add("Think", "kh2sora_trinity", function()
	local on, RS = KH2Sora.TrinityBreak(), KH2Sora.ReactionSlot
	if not RS or not on and not shown then return end
	shown = on
	if not on then return RS.clear("trin_break") end
	local kh2 = KH2Sora.CMenuActive ~= nil and KH2Sora.CMenuActive()
	local dev = kh2 and "ps" or Glyph.device(KH2Sora.InputDevice, KH2Sora.PadName and KH2Sora.PadName())
	RS.set("trin_break", { text = KEY[dev] .. TEXT, glyph = dev == "ps" })
end)

-- ---------------------------------------------------------------- the gauge
local g = Gauge.new()
function KH2Sora.TrinityBarDrop() return g.drop end -- HUD units: the enemy's bar stands so much lower (cl_ehud.lua)
local function quad(x0, y0, x1, y1) surface.DrawRect(math.floor(x0), math.floor(y0), math.max(1, math.floor(x1) - math.floor(x0)), math.max(1, math.floor(y1) - math.floor(y0))) end
hook.Add("HUDPaint", "kh2sora_trinity", function()
	local f = own()
	if not f and not Gauge.busy(g) then return end
	local away, alpha = Gauge.step(g, f and TrinMove.left(f) or nil, FrameTime() * 60)
	if not away or away >= 1 or not KH2Sora.HudOn or not KH2Sora.HudOn() or KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then return end
	local L = HudLayout.frame(ScrW(), ScrH())
	local x0, y0 = HudLayout.px(L, Gauge.X0, Gauge.Y0, "right")
	local x1, y1 = HudLayout.px(L, Gauge.X1, Gauge.Y1, "right")
	local by = away * (L.w - x0)
	x0, x1 = x0 + by, x1 + by
	local u, c = L.unit, Gauge.COLOUR
	surface.SetAlphaMultiplier(alpha)
	draw.NoTexture()
	surface.SetDrawColor(0, 0, 0, 130)
	quad(x0, y0, x1, y1)
	if g.left > 0 then
		local x = x1 - (x1 - x0) * g.left
		surface.SetDrawColor(c[1], c[2], c[3], 255)
		quad(x, y0, x1, y1)
		surface.SetDrawColor(255, 255, 255, 45) -- the upper half lighter
		quad(x, y0, x1, (y0 + y1) / 2)
	end
	surface.SetDrawColor(235, 235, 235, 255) -- the white line under it, up at the right end, a tip at the left
	quad(x0, y1, x1 + 3 * u, y1 + 1.5 * u)
	quad(x1 + 1.5 * u, y0, x1 + 3 * u, y1)
	surface.DrawPoly({ { x = x0 - 8 * u, y = y1 + 1.5 * u }, { x = x0, y = y1 - 3 * u }, { x = x0, y = y1 + 1.5 * u } })
	local mid, top = (x0 + x1) / 2, y0 + (Gauge.TEXT_Y - Gauge.Y0) * u
	if KH2Sora.HudLine then KH2Sora.HudLine(Gauge.TEXT, Gauge.TEXT_H, mid, top, u, 1) end
	surface.SetAlphaMultiplier(1)
end)
