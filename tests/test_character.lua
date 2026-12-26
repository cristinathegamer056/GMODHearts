local check = require("lib.check")
local C = require("kh2sora.core.character")
local function all() return true end
local function none() return false end
check.run("test_character_clean", function()
	check.eq(C.clean("Roxas"), "roxas"); check.eq(C.clean("sora"), "sora"); check.eq(C.clean("kairi"), "sora"); check.eq(C.clean(nil), "sora")
end)
check.run("test_character_shown", function()
	check.eq(C.shown("roxas", all), "roxas"); check.eq(C.shown("roxas", none), "sora", "not in this PC's build")
	check.eq(C.shown("roxas", function(p) return not p:find("sora_own") end), "sora", "half of him is none of him"); check.eq(C.has(all), true); check.eq(C.shown("sora", all), "sora")
end)
check.run("test_character_models", function()
	check.eq(C.models("sora", "sora", all), nil); check.eq(C.models("roxas", "valor", none), nil)
	local m = C.models("roxas", "valor", all)
	check.eq(#m, 3); check.eq(m[1][1], "body"); check.eq(m[3][2], "models/kh2sora/roxas/valor_own.mdl")
	check.eq(C.models("roxas", "valor", function(p) return not p:find("_own") end), nil, "never half of him")
end)
check.run("test_character_moves", function()
	check.eq(C.moves("roxas", all), "models/kh2sora/roxas/sora_moves.mdl"); check.eq(C.moves("roxas", none), nil); check.eq(C.moves("sora", all), nil)
	check.eq(C.has(function(p) return not p:find("sora_moves") end), true, "an older build still has him")
end)
check.run("test_character_voice", function()
	local function row(...) return { pri = 1, choices = { ... } } end
	local sora = { [4] = row({ key = "a" }), [11] = row({ key = "fire" }), [22] = row({ key = false }) }
	local his = { [4] = row({ key = "r" }), [7] = row({ key = "shout" }) }
	check.eq(C.voice_row(4, sora[4], his), 4); check.eq(C.voice_row(11, sora[11], his), 7, "the spell's name: his shout")
	check.eq(C.voice_row(22, sora[22], his), nil, "Sora is silent"); check.eq(C.voice_row(9, nil, his), nil); check.eq(C.voice_row(11, sora[11], {}), nil)
end)

check.run("the air moves KH2 never gave Roxas: whose jacket he has there", function()
	for _, n in ipairs({ "hover", "glide", "glide_l", "glide_r" }) do -- user, 2026-12-24: the fall's front panel hung down as a long tongue in Final's hover
		for _, form in ipairs({ false, true }) do
			local move, hair, at = C.air(n, form)
			check.eq(move, "brun", n); check.eq(hair, false, "the hair swings"); check.eq(at.mid, n:find("^hover") and 17 or 20, "the hover: from frame 21 on the panel is pressed into him"); check.eq(at.sway, 3)
			check.eq(C.air(n .. "_b16", form), "brun_b16", "with the body's own blend")
		end
	end
	for _, n in ipairs({ "a160", "a160_b8" }) do
		local move, hair, at = C.air(n); check.eq(move, (n:gsub("a160", "fall")), "KH2's own"); check.eq(hair, true); check.eq(at, nil, "it plays")
	end
	check.eq(C.air("fall_b8"), nil, "his own already"); check.eq(C.air("fall_b8", true), "fall_b8", "a form's fall: only physics else"); check.eq(select(2, C.air("fall", true)), true)
	for _, n in ipairs({ "roll", "idle_b8", "a300", "m050", "hoverx" }) do check.eq(C.air(n), nil, n); check.eq(C.air(n, true), nil, n) end
end)

check.run("Roxas's own clothes in the forms: which skin of his models, only what this PC's build has", function()
	local F = require("kh2sora.core.forms")
	for id = 1, 6 do check.eq(C.outfit(F.name(id), all), id) end
	check.eq(C.outfit(nil, all), 0, "in no form: his normal clothes"); check.eq(C.outfit("valor", none), 0)
	local asked
	check.eq(C.outfit("wisdom", function(p) asked = p return true end), 2); check.eq(asked, "materials/models/kh2sora/roxas_wisdom_t0.vmt")
	check.eq(C.outfits(none), false); check.eq(C.outfits(function(p) return p:find("roxas_limit_") ~= nil end), true)
end)
