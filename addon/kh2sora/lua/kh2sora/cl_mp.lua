-- The MP bar (magic task 1 = limit task 6), a plain stand-in: with kh2sora_feature_hud 1 and the HUD bake cl_hudmp.lua
-- draws KH2's own (KH2Sora.HudDrawsMP is true then and this bar is skipped). Drawn from sv_mp.lua's NW2 vars: kh2sora_mpmax 0 (no pool: Magic and Limit off, or not
-- Sora) = nothing drawn. Place and size GUESS: above the Drive gauge piece (cl_drive.lua). MP blue GUESS; while MP Charge
-- runs a dark red bar with a pink fill flashing every 8 frames (HUD research 1.3, Kairi: GUESS).
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local COL_BOX = Color(10, 20, 50, 200)
local COL_EDGE = Color(140, 190, 255, 255)
local COL_MP = Color(70, 150, 255, 255)
local COL_CH_BG = Color(90, 10, 25, 230)
local COL_CH = Color(255, 110, 170, 255)
local COL_CH2 = Color(255, 170, 205, 255)
local FLASH = 8 -- GFR (GUESS)

hook.Add("HUDPaint", "kh2sora_mp", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then return end
	local max = ply:GetNW2Int("kh2sora_mpmax", 0)
	if max <= 0 or not KH2Sora.IsSora(ply) then return end
	if KH2Sora.HudDrawsMP and KH2Sora.HudDrawsMP() then return end
	local charge = ply:GetNW2Float("kh2sora_mpcharge", 0)
	local frac = charge > 0 and 1 - charge or ply:GetNW2Int("kh2sora_mp", 0) / max
	frac = math.max(0, math.min(1, frac))
	local s = math.max(0.7, ScrH() / 1080)
	local w, h, edge = math.floor(345 * s), math.floor(16 * s), math.max(1, math.floor(2 * s))
	local x = ScrW() - w - math.floor(ScrW() * 0.02)
	local y = math.floor(ScrH() * 0.80) - math.floor(58 * s) - h - math.floor(6 * s)
	surface.SetDrawColor(charge > 0 and COL_CH_BG or COL_BOX)
	surface.DrawRect(x, y, w, h)
	local fill = COL_MP
	if charge > 0 then fill = math.floor(CurTime() * 60 / FLASH) % 2 == 0 and COL_CH or COL_CH2 end
	surface.SetDrawColor(fill)
	surface.DrawRect(x + edge, y + edge, math.floor((w - 2 * edge) * frac), h - 2 * edge)
	surface.SetDrawColor(COL_EDGE)
	surface.DrawOutlinedRect(x, y, w, h, edge)
end)
