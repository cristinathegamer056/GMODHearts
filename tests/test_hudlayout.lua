-- Tests for core/hudlayout.lua (HUD H1 task 2): KH2's 512 x 416 HUD frame -> screen pixels. Tolerance 0.05 px.
-- Points: orb (455, 355) DATA es0field via Kairi, command bg (28, 322) EXE COMMAND_DRAW via Kairi, enemy (498, 31)
-- DATA ag 38 via Kairi.
local check = require("lib.check")
local HudLayout = require("kh2sora.core.hudlayout")

local function near(a, b, msg) check.near(a, b, 0.05, msg or tostring(b)) end

-- KH2's places, FOOTAGE (private, 1920 x 1080 px, measured to the pixel): PS4 longplay, Story and Data Roxas; two Twitch streams of another player at
-- 720p agree within a pixel. The enemy bar's black end is 36 px from the right edge, its top 68 px down; the command menu starts 56 px from the left.
-- KH2 stretches its HUD by 13 / 12 across; ours is round (decided, 2026-12-22: "it looks a little stretched like that"), each group at KH2's
-- distance from its own edge of the screen
check.run("test_hudlayout_169", function()
	local L = HudLayout.frame(1920, 1080)
	near(L.unit, 2.596154); near(L.ux, L.unit, "round"); near(L.top, 0); near(L.shift, 85)
	local x, y = HudLayout.px(L, 500, 31, "right"); near(1920 - x, 1920 - 1885.31, "KH2's distance from the right"); near(y, 80.48)
	local x2, y2 = HudLayout.px(L, 455, 355, "right"); near(x - x2, 45 * L.unit, "within the group: round"); near(y2, 921.63)
	x = HudLayout.px(L, 20, 322, "left"); near(x, 57.19, "KH2's distance from the left"); x2 = HudLayout.px(L, 120, 0, "left"); near(x2 - x, 100 * L.unit)
	x = HudLayout.px(L, 256, 0, "centre"); near(x, 960)
	near(HudLayout.size(L, 10), 25.96154)
	local S = HudLayout.frame(1280, 720)
	for _, p in ipairs({ { 500, "right" }, { 455, "right" }, { 28, "left" }, { 100, "centre" } }) do near((HudLayout.px(S, p[1], 0, p[2])) * 1.5, (HudLayout.px(L, p[1], 0, p[2]))) end
end)

check.run("test_hudlayout_43", function()
	local L = HudLayout.frame(1024, 768)
	near(L.unit, 1.846154); near(L.shift, 0); near(L.top, 0)
	near((HudLayout.px(L, 500, 0, "right")), 1000, "KH2's place: 500 of 512"); near((HudLayout.px(L, 20, 0, "left")), 40)
end)

check.run("test_hudlayout_1610_219", function()
	local L = HudLayout.frame(1920, 1200)
	near(L.shift, 51.2); near(1920 - (HudLayout.px(L, 500, 0, "right")), 12 * 3.125); near((HudLayout.px(L, 20, 0, "left")), 20 * 3.125)
	for _, s in ipairs({ { 2560, 1080 }, { 3440, 1440 }, { 3840, 1080 } }) do -- wider: as far from the middle as on 16:9 (ours, as before)
		L = HudLayout.frame(s[1], s[2]); near(L.shift, 85)
		near((HudLayout.px(L, 500, 0, "right")) - s[1] / 2, (1885.31 - 960) * s[2] / 1080)
	end
end)

check.run("test_hudlayout_narrow", function() -- narrower than 4:3: smaller, on the screen's bottom
	for _, s in ipairs({ { 1280, 1024 }, { 500, 1000 } }) do
		local L = HudLayout.frame(s[1], s[2])
		check.eq(L.shift, 0, "no shift"); check.eq((HudLayout.px(L, 7, 0, "left")) >= 0, true); check.eq((HudLayout.px(L, 505, 0, "right")) <= s[1], true)
		near(select(2, HudLayout.px(L, 0, 416)), s[2], "its bottom")
	end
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
