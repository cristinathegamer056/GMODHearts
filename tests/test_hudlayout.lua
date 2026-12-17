-- Tests for core/hudlayout.lua (HUD H1 task 2): KH2's 512 x 416 HUD frame -> screen pixels. Tolerance 0.05 px.
-- Points: orb (455, 355) DATA es0field via Kairi, command bg (28, 322) EXE COMMAND_DRAW via Kairi, enemy (498, 31)
-- DATA ag 38 via Kairi.
local check = require("lib.check")
local HudLayout = require("kh2sora.core.hudlayout")

local function near(a, b, msg) check.near(a, b, 0.05, msg or tostring(b)) end

check.run("test_hudlayout_169", function()
	local L = HudLayout.frame(1920, 1080)
	near(L.unit, 2.410714); near(L.left, 142.222); near(L.shift, 85)
	local x, y = HudLayout.px(L, 455, 355, "right"); near(x, 1644.64); near(y, 932.95)
	x, y = HudLayout.px(L, 28, 322, "left"); near(x, 205.45); near(y, 853.39)
	x, y = HudLayout.px(L, 498, 31, "right"); near(x, 1748.30); near(y, 151.88)
	x = HudLayout.px(L, 256, 0, "centre"); near(x, 960)
	near(HudLayout.size(L, 10), 24.10714)
end)

check.run("test_hudlayout_43", function()
	local L = HudLayout.frame(1024, 768)
	near(L.unit, 1.714286); near(L.shift, 42.667)
	local x, y = HudLayout.px(L, 455, 355, "right"); near(x, 926.29); near(y, 663.43)
	x = HudLayout.px(L, 28, 322, "left"); near(x, 48.0) -- frame flush left, on screen
end)

check.run("test_hudlayout_219", function()
	local L = HudLayout.frame(2560, 1080); near(L.shift, 85)
	local x = HudLayout.px(L, 455, 355, "right"); check.eq(x < 2560, true, "on screen")
end)

check.run("test_hudlayout_small", function() -- a 960 x 540 copy window
	local L = HudLayout.frame(960, 540)
	local x, y = HudLayout.px(L, 455, 355, "right")
	near(x, 822.32); near(y, 466.47)
end)

check.run("test_hudlayout_narrow", function() -- narrower than 4:3: no negative shift, the frame still centred
	local L = HudLayout.frame(500, 1000)
	check.eq(L.shift, 0, "shift clamp at 0")
	check.eq(HudLayout.frame(0, 0).unit > 0, true, "no divide by zero")
end)

check.run("test_hudlayout_camp", function() -- HUD H4: KH2's pause-menu frame, centred at the screen's height
	local L = HudLayout.camp(1920, 1080)
	check.near(L.unit, 2.596154, 1e-5, "unit")
	local x, y = HudLayout.px(L, 150, 352); check.near(x, 661.875, 0.01, "help x"); check.near(y, 913.85, 0.01, "help y")
	x = HudLayout.px(HudLayout.camp(1280, 960), 256, 0); check.near(x, 640, 0.01, "4:3 centred")
	check.near((HudLayout.px(L, -85.33, 0)), 0, 0.02, "16:9 left edge"); check.near((HudLayout.px(L, 597.33, 0)), 1920, 0.02, "right edge")
	check.near(HudLayout.camp(800, 2000).ux, 800 / 512, 1e-9, "a narrow window: the whole frame still shows")
end)
