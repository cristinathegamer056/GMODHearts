-- The time gauge of Trinity Limit ("LIMIT GAUGE"), where and how long. Pure, no GMod globals. Under GMod: include("kh2sora/core/tringauge.lua") ; drawn by cl_trinity.lua.
-- FOOTAGE (four recordings of the original game): top right, over the enemy's bar ; yellow, full to the left end, it empties toward the right ; comes in from the screen's right edge in
-- GFR 4 to 8 ; after the end it goes out to the right, slow at first, and fades. The enemy's bar makes room for it: down at once, up again when the gauge is gone. Its pictures are the Limit file's own (limit/fm/trinity_zz.bar), in no build yet: drawn plainly
--   Gauge.new() -> g ; Gauge.step(g, left, gfr) -> away, alpha | nil     left = 0..1, nil = no Limit runs ; gfr = time gone. away = 0 in its place .. 1 out of the picture ; nil: not there
--   g.drop = how far the enemy's bar stands lower now, HUD units (0: in its own place) ; Gauge.busy(g) -> bool: something still moves
--   g.left = what it shows (the last one while it leaves)
local Gauge = {}
Gauge.X0, Gauge.X1, Gauge.Y0, Gauge.Y1 = 352, 482, 32, 47 -- HUD units of KH2's 512 x 416 frame, the yellow's: FOOTAGE (measured on a picture, about 1 off)
Gauge.TEXT, Gauge.TEXT_Y, Gauge.TEXT_H = "LIMIT GAUGE", 50, 14 -- FOOTAGE the words, their top ; GUESS the letters: the menu's
Gauge.COLOUR = { 205, 185, 40 } -- GUESS (by eye on FOOTAGE)
Gauge.WAIT, Gauge.SLIDE = 4, 4 -- GFR: FOOTAGE
Gauge.OUT, Gauge.OUT_FADE = 22, 10 -- GFR: gone after, fades from: FOOTAGE (the Xemnas film picture by picture, about 2 off)
Gauge.DROP, Gauge.DROP_KEEP, Gauge.DROP_BACK = 38, 0.775, 30 -- FOOTAGE (same film): 40 of 480 lines lower ; what is left of the way each GFR (0.6 a picture) ; GFR after the end it goes up

function Gauge.new() return { t = 0, left = 0, out = math.huge, drop = 0 } end
function Gauge.busy(g) return g.t > 0 or g.drop > 0 end
function Gauge.step(g, left, gfr)
	local full = Gauge.WAIT + Gauge.SLIDE
	if left then
		g.t, g.left, g.out = math.min(full, (g.out > 0 and 0 or g.t) + gfr), left, 0
	else g.out = g.out + gfr end
	local to = g.out < Gauge.DROP_BACK and Gauge.DROP or 0
	g.drop = to + (g.drop - to) * Gauge.DROP_KEEP ^ gfr
	if to == 0 and g.drop < 0.25 then g.drop = 0 end
	if left then return 1 - math.max(0, g.t - Gauge.WAIT) / Gauge.SLIDE, 1 end
	if g.t <= Gauge.WAIT or g.out >= Gauge.OUT then g.t = 0 return nil end
	return (g.out / Gauge.OUT) ^ 2, 1 - math.max(0, g.out - Gauge.OUT_FADE) / (Gauge.OUT - Gauge.OUT_FADE)
end
return Gauge
