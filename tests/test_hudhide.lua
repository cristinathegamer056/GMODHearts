-- Tests for core/hudhide.lua (HUD H1 task 7; spec G10, writer's call 1): which GMod HUD pieces the KH2 HUD hides.
local check = require("lib.check")
local HudHide = require("kh2sora.core.hudhide")

check.run("test_hudhide_states", function()
	local n = 0
	for name in pairs(HudHide.NAMES) do
		n = n + 1
		check.eq(HudHide.hidden(name, true), true, name)
		check.eq(HudHide.hidden(name, false), false, name)
	end
	check.eq(n, 5, "exactly the five names")
	for _, keep in ipairs({ "CHudChat", "CHudDeathNotice", "CHudWeaponSelection", "CHudDamageIndicator", "CHudHistoryResource",
		"CHudGMod", "CHudMenu", "NetGraph" }) do
		check.eq(HudHide.hidden(keep, true), false, keep)
	end
	check.eq(HudHide.list(), "CHudHealth,CHudBattery,CHudAmmo,CHudSecondaryAmmo,CHudCrosshair", "log order")
end)
