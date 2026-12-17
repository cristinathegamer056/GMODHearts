-- The looks of KH2's command menu a player can pick (menu looks plan task 4: our notes/
-- 2026-12-14-gmod-sora-menu-style.md; research our notes). Pure: no GMod globals.
-- Under GMod: local MenuStyle = include("kh2sora/core/menustyle.lua").
--   MenuStyle.DEFAULT = "tt0" (Twilight Town: part of gen/hud.lua, always there with the HUD bake)
--   MenuStyle.DEFS = rows in list order: key = KH2's sheet name (<key>command.2dd), label = KH2's own words, rc_dx = the
--     Reaction button's x against tt0's (HUD units)
--   MenuStyle.get(key) -> row | nil     MenuStyle.rel(key) -> "kh2sora/gen/looks/<key>.lua" | nil (tt0, unknown key)
-- Not here: es0 / di0 (unfinished copies of other looks), eh1 (= tt1). Same keys as builder/hud/pieces.py LOOKS + tt0.
local MenuStyle = { DEFAULT = "tt0" }

-- label = KH2's words (DATA sys.bar / place.bin ids, research 7; hb2, he1, nm1 = KH2's words, our choice which);
-- rc_dx = EXE (-22 by default, -21 for tt0) + 21
MenuStyle.DEFS = {
	{ key = "zz0", label = "Kingdom Hearts", rc_dx = -1 },
	{ key = "tt0", label = "Twilight Town", rc_dx = 0 },
	{ key = "tt5", label = "Mansion: Foyer", rc_dx = -1 },
	{ key = "tt4", label = "Mansion: The White Room", rc_dx = -1 },
	{ key = "tt3", label = "Mansion: Basement Hall", rc_dx = -1 },
	{ key = "tt2", label = "The Tower", rc_dx = -1 },
	{ key = "tt1", label = "Station of Awakening", rc_dx = -1 },
	{ key = "tt6", label = "Betwixt and Between", rc_dx = -1 },
	{ key = "hb0", label = "Hollow Bastion", rc_dx = -1 },
	{ key = "hb1", label = "Garden of Assemblage", rc_dx = -1 },
	{ key = "hb2", label = "Station of Remembrance", rc_dx = -1 },
	{ key = "bb0", label = "Beast's Castle", rc_dx = 1 },
	{ key = "he0", label = "Olympus Coliseum", rc_dx = -1 },
	{ key = "he1", label = "The Underworld", rc_dx = 1 },
	{ key = "al0", label = "Agrabah", rc_dx = -5 },
	{ key = "mu0", label = "The Land of Dragons", rc_dx = 1 },
	{ key = "po0", label = "100 Acre Wood", rc_dx = -1 },
	{ key = "lk0", label = "Pride Lands", rc_dx = 0 },
	{ key = "lm0", label = "Atlantica", rc_dx = 2 },
	{ key = "dc0", label = "Disney Castle", rc_dx = 1 },
	{ key = "dc1", label = "The Wilderness", rc_dx = -5 },
	{ key = "wi0", label = "Timeless River", rc_dx = -1 },
	{ key = "nm0", label = "Halloween Town", rc_dx = -1 },
	{ key = "nm1", label = "Christmas Town", rc_dx = -1 },
	{ key = "ca0", label = "Port Royal", rc_dx = 0 },
	{ key = "tr0", label = "Space Paranoids", rc_dx = -1 },
	{ key = "eh0", label = "The World That Never Was", rc_dx = 0 },
	{ key = "wm0", label = "World Map", rc_dx = -1 },
}

local byKey = {}
for _, d in ipairs(MenuStyle.DEFS) do byKey[d.key] = d end

function MenuStyle.get(key) return byKey[key] end

function MenuStyle.rel(key)
	if key == MenuStyle.DEFAULT or not byKey[key] then return nil end
	return "kh2sora/gen/looks/" .. key .. ".lua"
end

return MenuStyle
