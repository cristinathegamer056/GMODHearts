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
