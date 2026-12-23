-- KH2 HUD layout (HUD plan H1 task 2): KH2's 512 x 416 HUD frame units -> screen pixels. Pure: no GMod globals.
-- Under GMod: local HudLayout = include("kh2sora/core/hudlayout.lua"). Recomputed from ScrW() / ScrH() every frame.
--   HudLayout.frame(w, h) -> L = {
--     unit   px per HUD unit = h / 416: KH2's height, the frame fills the screen's (a screen narrower than 4:3: smaller)
--     ux     px per HUD unit across = unit: round. KH2's own is 13 / 12 of it, its 512 x 416 frame shown 4:3 as on the PS2 (decided, 2026-12-22: not so)
--     top    units over the frame: 0 (narrower than 4:3: its bottom is on the screen's)
--     shift  clamp(half of what the screen is wider than 4:3, 0, 85) in KH2's wide units: KH2 PC's widescreen shift 0x55 (EXE);
--            less between 4:3 and 16:9 = GUESS
--     at     where each side's edge of the art stands in KH2, px (FOOTAGE: PS4 and two streams, tests/test_hudlayout.lua)
--     w, h }
--   HudLayout.px(L, x, y, side) -> sx, sy   side "right" (HP / Drive gauge, enemy bar), "left" (the command menu): counted from that side's
--     edge, which is as far from the screen's as in KH2; "centre": from the middle
--   HudLayout.size(L, u) -> px
-- Whoever draws with it sets KH2Sora.HudDraw.ux = L.ux while it draws (cl_hud.lua), nil after it.
local HudLayout = {}

HudLayout.FRAME_W = 512 -- GUESS-light: Kairi sora_hud.c menu_draw (KH2's 512 x 416 PS2 frame)
HudLayout.FRAME_H = 416
HudLayout.WIDE = (4 / 3) / (HudLayout.FRAME_W / HudLayout.FRAME_H) -- KH2 shows a unit so much wider than tall: 13 / 12
HudLayout.EDGE = { left = 20, right = 500, centre = 256 } -- units: where the art of a side ends (DATA by the pictures: the menus' body, the enemy bar's and the orb's frame)
HudLayout.WIDE_SHIFT = 85 -- EXE via Dusklight kh2lvpanel.hpp (0x55)

function HudLayout.frame(w, h)
	w, h = math.max(1, tonumber(w) or 1), math.max(1, tonumber(h) or 1)
	local unit = math.min(h / HudLayout.FRAME_H, w / (HudLayout.FRAME_W * HudLayout.WIDE))
	local wide = unit * HudLayout.WIDE -- KH2's
	local left = (w / wide - HudLayout.FRAME_W) / 2
	local shift = math.max(0, math.min(left, HudLayout.WIDE_SHIFT))
	local E = HudLayout.EDGE
	return { unit = unit, ux = unit, top = h / unit - HudLayout.FRAME_H, shift = shift, w = w, h = h,
		at = { left = (left - shift + E.left) * wide, right = (left + shift + E.right) * wide, centre = w / 2 } }
end

-- KH2's pause menu (HUD H4, the ability screen): the 512 x 416 frame at the screen's full height, shown 4:3 as on the PS2, so
-- a unit is 13 / 12 as wide (ux) as tall: KH2 PC's 16:9 page spans x -85 .. 597 (Kairi sora_camp_seq.h SoraHudQuad) = 1920 px
-- only like that. Centred; a window narrower than 4:3 shows its full width (ours)
function HudLayout.camp(w, h)
	w, h = math.max(1, tonumber(w) or 1), math.max(1, tonumber(h) or 1)
	local unit = math.min(h / HudLayout.FRAME_H, w / (HudLayout.FRAME_W * HudLayout.WIDE))
	local ux = unit * HudLayout.WIDE
	return { unit = unit, ux = ux, left = (w / ux - HudLayout.FRAME_W) / 2, top = (h / unit - HudLayout.FRAME_H) / 2, shift = 0, w = w, h = h }
end

function HudLayout.px(L, x, y, side)
	if not L.at then return (L.left + x) * L.ux, (L.top + y) * L.unit end -- (camp)
	side = L.at[side] and side or "centre"
	return L.at[side] + (x - HudLayout.EDGE[side]) * L.ux, (L.top + y) * L.unit
end

function HudLayout.size(L, u)
	return u * L.unit
end

return HudLayout
