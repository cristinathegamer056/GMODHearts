-- KH2 HUD layout (HUD plan H1 task 2): KH2's 512 x 416 HUD frame units -> screen pixels. Pure: no GMod globals.
-- Under GMod: local HudLayout = include("kh2sora/core/hudlayout.lua"). Recomputed from ScrW() / ScrH() every frame.
--   HudLayout.frame(w, h) -> L = {
--     unit   px per HUD unit = h / 448 (GUESS-light: Kairi / Dusklight; bake pieces.frame.unit_per_screen_h)
--     left   the frame's left edge in units = (w / unit - 512) / 2 (the frame centred on the screen)
--     top    32 units = 448 - 416: the 512 x 416 frame's bottom on the screen's bottom (GUESS-light: Kairi menu_draw)
--     shift  clamp((w / unit - 512) / 2, 0, 85): KH2 PC's widescreen shift 0x55 (EXE via Dusklight
--            kh2lvpanel.hpp; research 1.1); the clamp for screens narrower than 16:9 = GUESS
--     w, h }
--   HudLayout.px(L, x, y, side) -> sx, sy   side "right" (+shift: HP / Drive gauge, enemy bar), "left" (-shift: the
--     command menu), "centre" (none): sx = (left + x +- shift) * unit, sy = (top + y) * unit
--   HudLayout.size(L, u) -> px
local HudLayout = {}

HudLayout.FRAME_W = 512 -- GUESS-light: Kairi sora_hud.c menu_draw (KH2's 512 x 416 PS2 frame)
HudLayout.FRAME_H = 416
HudLayout.SCREEN_UNITS = 448 -- GUESS-light: Kairi / Dusklight (1 unit = H / 448)
HudLayout.WIDE_SHIFT = 85 -- EXE via Dusklight kh2lvpanel.hpp (0x55)

function HudLayout.frame(w, h)
	w, h = tonumber(w) or 0, tonumber(h) or 0
	if h < 1 then h = 1 end
	if w < 1 then w = 1 end
	local unit = h / HudLayout.SCREEN_UNITS
	local left = (w / unit - HudLayout.FRAME_W) / 2
	local shift = math.max(0, math.min(left, HudLayout.WIDE_SHIFT))
	return { unit = unit, left = left, top = HudLayout.SCREEN_UNITS - HudLayout.FRAME_H, shift = shift, w = w, h = h }
end

-- KH2's pause menu (HUD H4, the ability screen): the 512 x 416 frame at the screen's full height, shown 4:3 as on the PS2, so
-- a unit is 13 / 12 as wide (ux) as tall: KH2 PC's 16:9 page spans x -85 .. 597 (Kairi sora_camp_seq.h SoraHudQuad) = 1920 px
-- only like that. Centred; a window narrower than 4:3 shows its full width (ours)
function HudLayout.camp(w, h)
	w, h = math.max(1, tonumber(w) or 1), math.max(1, tonumber(h) or 1)
	local wide = (4 / 3) / (HudLayout.FRAME_W / HudLayout.FRAME_H)
	local unit = math.min(h / HudLayout.FRAME_H, w / (HudLayout.FRAME_W * wide))
	local ux = unit * wide
	return { unit = unit, ux = ux, left = (w / ux - HudLayout.FRAME_W) / 2, top = (h / unit - HudLayout.FRAME_H) / 2, shift = 0, w = w, h = h }
end

function HudLayout.px(L, x, y, side)
	local s = 0
	if side == "right" then s = L.shift elseif side == "left" then s = -L.shift end
	return (L.left + x + s) * (L.ux or L.unit), (L.top + y) * L.unit
end

function HudLayout.size(L, u)
	return u * L.unit
end

return HudLayout
