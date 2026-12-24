-- Which of GMod's HUD pieces the KH2 HUD hides (HUD plan H1 task 7; spec G10 / decision 8, writer's call 1: armor and
-- secondary ammo go with health / ammo). Pure: no GMod globals. Under GMod: local HudHide = include("kh2sora/core/hudhide.lua").
-- Names: PUBLIC GMod wiki "HUD Element List". Everything else (chat, kill feed, scoreboard, menus, weapon selection,
-- damage indicator, pickups) stays.
--   HudHide.NAMES[name] = true; HudHide.hidden(name, on) -> true only when on and the name is listed
--   HudHide.list() -> "CHudHealth,CHudBattery,CHudAmmo,CHudSecondaryAmmo,CHudCrosshair,CHUDQuickInfo" (the HUD on log line)
local HudHide = {}

-- CHUDQuickInfo (the name in GMod's client.dll): the yellow brackets round the crosshair, health and ammo again, on with
-- hud_quickinfo 1 (Options, Crosshair, "Quick Info"). It is drawn on its own, also where the crosshair is hidden.
local ORDER = { "CHudHealth", "CHudBattery", "CHudAmmo", "CHudSecondaryAmmo", "CHudCrosshair", "CHUDQuickInfo" }

HudHide.NAMES = {}
for _, n in ipairs(ORDER) do HudHide.NAMES[n] = true end

function HudHide.hidden(name, on)
	return on == true and HudHide.NAMES[name] == true
end

function HudHide.list()
	return table.concat(ORDER, ",")
end

return HudHide
