-- Tests for core/forms.lua (drive task 5).
local check = require("lib.check")
local Forms = require("kh2sora.core.forms")

check.run("test_forms_ids", function()
	check.eq(Forms.ID.base, 0, "base"); check.eq(Forms.ID.valor, 1, "valor")
	check.eq(Forms.name(0), "base"); check.eq(Forms.name(1), "valor"); check.eq(Forms.name(9), nil, "unknown")
	local d = Forms.DEFS[1]
	check.eq(d.key, "valor"); check.eq(d.cost, 3, "cost"); check.eq(d.noMagic, true); check.eq(d.square, 11)
	check.eq(d.roll, false, "roll"); check.eq(#d.growth, 7, "growth rows")
	check.eq(type(d.src) == "table" and type(d.src.prty) == "string", true, "src tags")
end)

check.run("test_forms_valor_overlay", function()
	check.eq(Forms.param(1, "runSpeed"), 12, "valor run")
	check.eq(Forms.param(1, "walkSpeed"), 2, "valor walk")
	check.eq(Forms.param(1, "jumpHeight"), 235, "valor jump")
	check.eq(Forms.param(0, "runSpeed"), nil, "base -> nil")
	check.eq(Forms.param(nil, "runSpeed"), nil, "nil form -> nil")
	check.eq(Forms.param(1, "fallMax"), nil, "not in prty -> nil")
	check.eq(Forms.param(7, "runSpeed"), nil, "unknown form -> nil")
end)

check.run("test_forms_hj_table", function()
	-- traced rule (our notes): in Valor = fmlv Growth, base = Growth - 1
	-- (EXE), height = fmab row level - 1 (EXE)
	local valor = { 235, 235, 310, 310, 385, 385, 585 }
	for lv = 1, 7 do
		local h, seq = Forms.jump(1, lv, true)
		check.eq(h, valor[lv], "valor lv" .. lv); check.eq(seq, "hjump", "valor seq lv" .. lv)
	end
	local base = { 185, 185, 235, 235, 310, 310, 385 }
	local bseq = { "jump", "jump", "hjump", "hjump", "hjump", "hjump", "hjump" }
	for lv = 1, 7 do
		local h, seq = Forms.jump(0, lv, true)
		check.eq(h, base[lv], "base lv" .. lv); check.eq(seq, bseq[lv], "base seq lv" .. lv)
	end
	for lv = 1, 7 do
		local h, seq = Forms.jump(0, lv, false)
		check.eq(h, 185, "off base lv" .. lv); check.eq(seq, "jump", "off base seq")
		h, seq = Forms.jump(1, lv, false)
		check.eq(h, 235, "off valor lv" .. lv); check.eq(seq, "jump", "off valor seq")
	end
	check.eq(Forms.hj_level(1, 7), 4, "valor max level"); check.eq(Forms.hj_level(0, 1), 0, "base lv1")
	-- Out-of-range level clamps to 1..7 (the ConVar is 1..7; a bad value never indexes past the table).
	check.eq(Forms.hj_level(1, 99), 4, "clamp high"); check.eq(Forms.hj_level(1, 0), 1, "clamp low")
	check.eq(Forms.hj_level(1, nil), 1, "nil -> lv1")
end)

check.run("test_forms_valor_limits", function()
	local l = Forms.limits(1, {})
	check.eq(l.comboGround, 4, "ground"); check.eq(l.comboAir, 4, "air"); check.eq(l.finisherCount, 1, "fin")
	check.eq(Forms.limits(1, { aircomboplus = 1 }).comboAir, 5, "Sora's Air Combo Plus stacks")
	check.eq(Forms.limits(1, nil).comboGround, 4, "nil set")
	local b = Forms.limits(0, { aircomboplus = 1 })
	check.eq(b.comboGround, 3, "base ground"); check.eq(b.comboAir, 4, "base air")
	local set = { aircomboplus = 1 }
	Forms.limits(1, set)
	check.eq(set.comboplus, nil, "caller's set untouched"); check.eq(set.aircomboplus, 1, "caller's set untouched 2")
end)

check.run("test_forms_kb_rows", function()
	check.eq(#Forms.KEYBLADES, 24, "24 rows")
	local k1 = Forms.KEYBLADES[1]
	check.eq(k1.set, "00"); check.eq(k1.name, "Kingdom Key"); check.eq(k1.item, 0x29)
	local seen = {}
	for _, r in ipairs(Forms.KEYBLADES) do
		check.eq(r.set, r.set:lower(), "lower case " .. r.set)
		check.eq(seen[r.set], nil, "unique " .. r.set); seen[r.set] = r
	end
	check.eq(seen["30"].name, "Star Seeker"); check.eq(seen["30"].item, 0x1e0)
	check.eq(seen["r0"].name, "Winner's Proof"); check.eq(seen["r0"].item, 0x220)
	check.eq(Forms.kb_ok("00"), false, "Kingdom Key is the main slot")
	check.eq(Forms.kb_ok("00", true), true, "the main slot may hold another blade (kh2sora_feature_keyblades 1)")
	check.eq(Forms.kb_ok("zz", true), false, "unknown")
	check.eq(Forms.kb_ok("zz"), false, "unknown")
	check.eq(Forms.kb_ok(nil), false, "nil")
	check.eq(Forms.kb_ok("30"), true, "Star Seeker")
	check.eq(Forms.kb_ok("A0"), false, "upper case is not a set code (R9)")
end)

check.run("test_forms_kb_model_fallback", function()
	local no = function() return false end
	local yes = function() return true end
	check.eq(Forms.kb_model("30", no), nil, "missing model")
	check.eq(Forms.kb_model("30", yes), "models/kh2sora/kb/30_valor_l.mdl", "present")
	check.eq(Forms.kb_model("zz", yes), nil, "unknown set")
	check.eq(Forms.kb_model("00", yes), nil, "main-slot set")
	check.eq(Forms.kb_model(nil, yes), nil, "nil set")
	local asked
	Forms.kb_model("r0", function(p) asked = p; return true end)
	check.eq(asked, "models/kh2sora/kb/anim_valor_l.mdl", "has() gets the paths (the mesh, then its animation model)")
end)

-- keyblades task 10: the shared meshes, the older build's own models, the held Keyblade in the right hand
local function build(...)
	local t = {}
	for _, p in ipairs({ ... }) do t["models/kh2sora/" .. p .. ".mdl"] = true end
	return function(p) return t[p] == true end
end
check.run("kb_model_shared_path", function()
	local has = build("kb/30_valor_l", "kb/anim_valor_l", "kb/00_valor_r", "kb/anim_valor_r", "kb/m0_valor_r")
	check.eq(Forms.kb_model("30", has), "models/kh2sora/kb/30_valor_l.mdl")
	check.eq(Forms.kb_model("10", has), nil, "this build lacks it")
	check.eq(Forms.kb_model("m0", has, "valor", true, "r"), "models/kh2sora/kb/m0_valor_r.mdl")
	check.eq(Forms.kb_model("30", build("kb/30_valor_l")), nil, "no animation model")
	local old = build("valor_kb_l_30", "valor_kb_r") -- a build from before task 10
	check.eq(Forms.kb_model("30", old), "models/kh2sora/valor_kb_l_30.mdl")
	check.eq(Forms.kb_model("00", old, "valor", true, "r"), "models/kh2sora/valor_kb_r.mdl")
	check.eq(Forms.kb_model("m0", old, "valor", true, "r"), nil)
end)
check.run("draw_plan_main_right", function()
	local yes = function() return true end
	local D = "models/kh2sora/kb/"
	local p = Forms.draw_plan(1, true, "30", yes, "m0")
	check.eq(p.kb_r, D .. "m0_valor_r.mdl"); check.eq(p.set_r, "m0"); check.eq(p.kb_l, D .. "30_valor_l.mdl")
	check.eq(p.set_l, "30"); check.eq(p.why, nil)
	p = Forms.draw_plan(1, true, "m0", yes, "m0")
	check.eq(p.kb_r, D .. "m0_valor_r.mdl"); check.eq(p.kb_l, D .. "00_valor_l.mdl"); check.eq(p.set_l, "00"); check.eq(p.why, "clash")
	p = Forms.draw_plan(1, true, "00", yes, "m0")
	check.eq(p.set_l, "00", "a Kingdom Key chosen for the slot"); check.eq(p.why, nil)
	p = Forms.draw_plan(1, true, "30", yes)
	check.eq(p.kb_r, D .. "00_valor_r.mdl", "feature 0: the Kingdom Key"); check.eq(p.set_r, "00")
	p = Forms.draw_plan(1, true, "00", yes)
	check.eq(p.kb_l, nil, "feature 0: 00 is no form Keyblade"); check.eq(p.why, "noset")
	p = Forms.draw_plan(1, true, "30", build("valor_kb_l_30", "valor_kb_r"), "m0")
	check.eq(p.kb_r, "models/kh2sora/valor_kb_r.mdl", "an older build"); check.eq(p.set_r, "00"); check.eq(p.set_l, "30")
end)

-- drive task 9: what a viewer draws for a Sora in a form (Review Focus 3): the form body + its parts + the right
-- blade, the left blade when this client has the chosen set; base Sora when the form body is missing
check.run("test_forms_draw_plan", function()
	local yes = function() return true end
	local no = function() return false end
	local p = Forms.draw_plan(1, true, "30", yes)
	check.eq(p.body, true, "valor body")
	check.eq(p.kb_l, "models/kh2sora/kb/30_valor_l.mdl", "left blade")
	check.eq(p.why, nil, "no fallback")
	check.eq(p.form, "valor", "form name")
	p = Forms.draw_plan(1, true, "30", no)
	check.eq(p.body, true, "body without the left set")
	check.eq(p.kb_l, nil, "right blade only")
	check.eq(p.why, "noset")
	p = Forms.draw_plan(1, true, "zz", yes)
	check.eq(p.kb_l, nil, "unknown set"); check.eq(p.why, "noset")
	p = Forms.draw_plan(1, false, "30", yes)
	check.eq(p.body, false, "no form body -> base Sora")
	check.eq(p.kb_l, nil, "no left blade on base Sora")
	check.eq(p.why, "nomodel")
	p = Forms.draw_plan(0, true, "30", yes)
	check.eq(p, nil, "base form: nothing to plan")
	p = Forms.draw_plan(nil, true, "30", yes)
	check.eq(p, nil, "nil form")
	p = Forms.draw_plan(7, true, "30", yes)
	check.eq(p.body, false, "unknown form id -> base Sora"); check.eq(p.why, "nomodel")
end)

-- master task 1: per-form rows (the shared contract later forms reuse)
check.run("test_forms_row_fields", function()
	local d = Forms.DEFS[1]
	check.eq(d.label, "Valor Form"); check.eq(d.lvCvar, "kh2sora_valor_level")
	check.eq(d.kbCvar, "kh2sora_valor_keyblade"); check.eq(d.kbDefault, "30")
	check.eq(d.feature, nil, "valor needs only kh2sora_feature_drive"); check.eq(d.growthAbility, "highjump")
	check.eq(table.concat(Forms.ORDER, ","), "valor,wisdom,limit,master,final", "KH2 Drive menu order")
	check.eq(Forms.id_of("valor"), 1); check.eq(Forms.id_of("master"), 4); check.eq(Forms.id_of("final"), 5)
	check.eq(Forms.id_of(nil), nil); check.eq(Forms.id_of("base"), nil, "base is not a form row")
end)

check.run("test_forms_growth_level_valor", function()
	local hj = { 1, 1, 2, 2, 3, 3, 4 }
	for lv = 1, 7 do
		check.eq(Forms.growth_level("highjump", 1, { [1] = lv }, true), hj[lv], "valor lv" .. lv)
		check.eq(Forms.growth_level("highjump", 0, { [1] = lv }, true), hj[lv] - 1, "base lv" .. lv)
		check.eq(Forms.growth_level("highjump", 1, { [1] = lv }, false), 0, "off lv" .. lv)
	end
	check.eq(Forms.growth_level("highjump", 1, {}, true), 1, "missing lv = 1")
	check.eq(Forms.growth_level("highjump", 1, nil, true), 1, "nil lvs = 1")
	check.eq(Forms.growth_level("highjump", 1, { [1] = 99 }, true), 4, "clamped high")
	check.eq(Forms.growth_level("noability", 0, { [1] = 7 }, true), 0, "no owner row")
end)

check.run("test_forms_growth_level_other_form", function()
	Forms.DEFS[9] = { key = "fake", cost = 4, prty = {}, items = {}, growth = { 1, 1, 2, 2, 3, 3, 4 },
		growthAbility = "fakeability", src = {} }
	local ok, err = pcall(function()
		check.eq(Forms.growth_level("highjump", 9, { [1] = 7, [9] = 7 }, true), 0, "another form's growth: none")
		check.eq(Forms.growth_level("fakeability", 0, { [9] = 3 }, true), 1, "base = owner growth - 1")
		check.eq(Forms.growth_level("fakeability", 9, { [9] = 3 }, true), 2, "owner = its growth")
		check.eq(Forms.growth_level("fakeability", 1, { [9] = 7 }, true), 0, "in Valor: none")
		check.eq(Forms.growth_level("fakeability", 0, { [9] = 3 }, false), 0, "off")
		local h, seq = Forms.jump(9, { [1] = 7, [9] = 7 }, true)
		check.eq(seq, "jump", "no High Jump in another form"); check.eq(h, 185, "its prty / Params jump")
	end)
	Forms.DEFS[9] = nil
	assert(ok, err)
end)

check.run("test_forms_jump_lvs", function()
	local h, seq = Forms.jump(1, { [1] = 7 }, true)
	check.eq(h, 585); check.eq(seq, "hjump")
	h, seq = Forms.jump(0, { [1] = 7 }, true)
	check.eq(h, 385); check.eq(seq, "hjump")
	h, seq = Forms.jump(0, { [1] = 1 }, true)
	check.eq(h, 185); check.eq(seq, "jump")
	h, seq = Forms.jump(1, { [1] = 1 }, false)
	check.eq(h, 235); check.eq(seq, "jump")
end)

check.run("test_forms_kb_model_key", function()
	local yes = function() return true end
	check.eq(Forms.kb_model("10", yes, "master"), "models/kh2sora/kb/10_master_l.mdl")
	check.eq(Forms.kb_model("10", yes, nil), "models/kh2sora/kb/10_valor_l.mdl", "key nil = valor")
	check.eq(Forms.kb_model("00", yes, "master"), nil, "main-slot set")
end)

check.run("test_forms_enabled", function()
	local t = function() return true end
	local f = function() return false end
	check.eq(Forms.enabled(1, f), true, "valor: no feature of its own")
	check.eq(Forms.enabled(0, t), false, "base is not a form row")
	check.eq(Forms.enabled(9, t), false, "no DEFS row")
	Forms.DEFS[9] = { key = "fake", cost = 4, prty = {}, items = {}, growth = {}, feature = "kh2sora_feature_fake", src = {} }
	local asked
	local ok, err = pcall(function()
		check.eq(Forms.enabled(9, f), false, "feature off")
		check.eq(Forms.enabled(9, function(n) asked = n; return true end), true, "feature on")
		check.eq(asked, "kh2sora_feature_fake")
	end)
	Forms.DEFS[9] = nil
	assert(ok, err)
end)

-- master1 review fixes: hand count per row, Forms.enabled with one argument, a one-Keyblade form draws no fallback
check.run("test_forms_review_fixes", function()
	check.eq(Forms.DEFS[1].hands, 2, "valor sweeps two blades")
	check.eq(Forms.hands(1), 2); check.eq(Forms.hands(0), 0, "base: none"); check.eq(Forms.hands(9), 0, "no row")
	check.eq(Forms.enabled(1), true, "one argument: valor (no feature)")
	Forms.DEFS[9] = { key = "fake", cost = 4, prty = {}, items = {}, growth = {}, feature = "kh2sora_feature_fake",
		hands = 2, src = {} }
	local ok, err = pcall(function()
		check.eq(Forms.enabled(9), false, "one argument: a row with a feature reads as off")
		check.eq(Forms.hands(9), 2, "two hands without a kbCvar (Anti)")
		Forms.DEFS[9].hands = 1
		check.eq(Forms.hands(9), 1)
		local p = Forms.draw_plan(9, true, "", function() return true end)
		check.eq(p.body, true); check.eq(p.kb_l, nil); check.eq(p.why, nil, "no kbCvar: no left blade is no fallback")
		Forms.DEFS[9].hands = nil
		check.eq(Forms.hands(9), 1, "default one hand")
	end)
	Forms.DEFS[9] = nil
	assert(ok, err)
end)

-- master task 4: Master Form's row (DATA tags in core/forms.lua) and Aerial Dodge's growth
check.run("test_forms_master_row", function()
	local d = Forms.DEFS[4]
	check.eq(Forms.ID.master, 4); check.eq(Forms.name(4), "master"); check.eq(d.label, "Master Form")
	check.eq(d.cost, 4, "DATA cmd Id 11 Cost"); check.eq(d.feature, "kh2sora_feature_master")
	check.eq(d.lvCvar, "kh2sora_master_level"); check.eq(d.kbCvar, "kh2sora_master_keyblade"); check.eq(d.kbDefault, "10")
	check.eq(d.square, nil, "no ptya Id 11"); check.eq(d.roll, false); check.eq(d.noMagic, false); check.eq(Forms.hands(4), 2)
	check.eq(d.anti.add, 1)
	for _, k in ipairs({ "cost", "prty", "plyr", "items", "growth", "kbDefault", "square", "roll", "noMagic", "anti" }) do
		check.eq(type(d.src[k]), "string", "src tag " .. k)
	end
	check.eq(Forms.param(4, "walkSpeed"), 2); check.eq(Forms.param(4, "runSpeed"), 10); check.eq(Forms.param(4, "jumpHeight"), 285)
	check.near(Forms.param(4, "turnSpeed"), 0.2617994, 1e-9)
	check.eq(Forms.param(4, "aerialRecH"), 50); check.eq(Forms.param(4, "aerialRecV"), 30)
	check.eq(Forms.param(4, "aerialRecAfter"), 8); check.eq(Forms.param(4, "autoRange"), 500)
	check.eq(Forms.param(1, "aerialRecV"), nil, "Valor has no plyr overlay (unchanged)")
	-- formroot: DATA 03system pref plyr index 2 / 4 (only with the switch)
	check.eq(Forms.param(1, "aerialRecH", true), 200); check.eq(Forms.param(1, "aerialRecV", true), 15)
	check.eq(Forms.param(1, "aerialRecAfter", true), 16); check.eq(Forms.param(1, "autoRange", true), 500)
	check.eq(Forms.param(1, "runSpeed", true), 12); check.eq(Forms.param(1, "autoDown", true), nil, "50, as base")
	check.eq(Forms.param(4, "autoDown", true), 300); check.eq(Forms.param(4, "autoDown"), nil)
	check.eq(Forms.param(4, "aerialRecV", true), 30); check.eq(Forms.param(0, "autoDown", true), nil)
	local h, seq = Forms.jump(4, { [1] = 7, [4] = 7 }, true)
	check.eq(h, 285); check.eq(seq, "jump", "Master has no High Jump")
	local own = { 1, 1, 2, 2, 3, 3, 4 }
	for lv = 1, 7 do
		check.eq(Forms.growth_level("aerialdodge", 4, { [4] = lv }, true), own[lv], "master lv" .. lv)
		check.eq(Forms.growth_level("aerialdodge", 0, { [4] = lv }, true), own[lv] - 1, "base lv" .. lv)
		check.eq(Forms.growth_level("aerialdodge", 1, { [4] = lv }, true), 0, "in Valor lv" .. lv)
	end
	local l = Forms.limits(4, {})
	check.eq(l.comboGround, 3); check.eq(l.comboAir, 5, "2 x Air Combo Plus"); check.eq(l.finisherCount, 1)
	check.eq(l.has[405], true, "Draw (item 405)")
end)

-- EXE: a form with its own Keyblade slot adds that Keyblade's Attack, whichever hand hits
check.run("forms_attack_sum", function()
	check.eq(Forms.attack(0, "30"), 3, "base: the main Keyblade")
	check.eq(Forms.attack(1, "30"), 6, "Valor: Kingdom Key + Star Seeker")
	check.eq(Forms.attack(4, "10"), 6, "Master: + Oathkeeper"); check.eq(Forms.attack(4, "m0"), 10, "+ Fenrir 7")
	check.eq(Forms.attack(1, "g0"), 3, "Sweet Memories 0"); check.eq(Forms.attack(1, "zz"), 3, "no such Keyblade: none")
	check.eq(Forms.attack(1, "30", 7), 10, "another main Keyblade")
	check.eq(Forms.attack(9, "30"), 3, "no such form")
	local want = { ["00"] = 3, ["10"] = 3, ["20"] = 6, ["30"] = 3, ["40"] = 2, ["50"] = 4, ["60"] = 3, ["70"] = 3, ["80"] = 4,
		["90"] = 3, a0 = 2, b0 = 5, c0 = 5, d0 = 4, e0 = 6, f0 = 5, g0 = 0, h0 = 3, j0 = 3, k0 = 4, m0 = 7, n0 = 6, p0 = 5, r0 = 5 }
	local n = 0
	for _, r in ipairs(Forms.KEYBLADES) do check.eq(r.str, want[r.set], r.set); n = n + 1 end
	check.eq(n, 24)
end)
-- a form without a Keyblade slot (Wisdom, Limit, Anti: no kbCvar) uses the main Keyblade only
check.run("forms_attack_one_blade", function()
	local real = Forms.DEFS[2]
	Forms.DEFS[2] = { key = "wisdom" }
	check.eq(Forms.attack(2, "30"), 3)
	Forms.DEFS[2] = real
end)

check.run("attack_kingdom_key_in_slot", function()
	-- master review: "00" is the main slot's Kingdom Key, never a form slot's (kb_ok): it adds nothing
	check.eq(Forms.attack(1, "00"), 3); check.eq(Forms.attack(4, "00"), 3)
end)

-- limit task 5
check.run("test_forms_limit_overlay", function()
	check.eq(Forms.ID.limit, 3); check.eq(Forms.name(3), "limit"); check.eq(Forms.id_of("limit"), 3)
	local d = Forms.DEFS[3]
	check.eq(d.cost, 4, "bars"); check.eq(d.square, 11); check.eq(d.guard, true); check.eq(d.roll, true)
	check.eq(d.noMagic, true); check.eq(d.growthAbility, "dodgeroll"); check.eq(Forms.hands(3), 1)
	check.eq(d.lvCvar, "kh2sora_limit_level"); check.eq(d.kbCvar, nil)
	local want = { walkSpeed = 2, runSpeed = 8, jumpHeight = 285, guardWinFrom = 1, guardWinTo = 35, guardFreeFrom = 35 }
	for k, v in pairs(want) do
		check.eq(Forms.param(3, k), v, k)
		check.eq(Forms.param(0, k), nil, "base " .. k)
	end
	check.eq(Forms.param(1, "guardWinFrom"), nil, "Valor has no Guard window")
	for _, k in ipairs({ "cost", "prty", "guard", "growth", "noMagic", "square", "roll", "items" }) do
		check.eq(type(d.src[k]), "string", "src " .. k)
	end
end)

check.run("test_forms_limit_roll_iframes", function()
	local Params = require("kh2sora.core.params")
	local lv, fr = { 1, 1, 2, 2, 3, 3, 4 }, { 10, 10, 16, 16, 24, 24, 32 }
	for i = 1, 7 do
		local g = Forms.growth_level("dodgeroll", 3, { [3] = i }, true)
		check.eq(g, lv[i], "level at LV" .. i); check.eq(Params.rollIframes.value[g], fr[i], "i-frames at LV" .. i)
	end
	check.eq(Forms.growth_level("dodgeroll", 1, { [3] = 7 }, true), 0, "none in Valor")
end)

check.run("test_forms_limit_rest", function()
	local h, seq = Forms.jump(3, { [1] = 7, [3] = 7 }, true)
	check.eq(h, 285, "Sora's own High Jump does not count in a form"); check.eq(seq, "jump")
	local l = Forms.limits(3, {})
	check.eq(l.comboGround, 3); check.eq(l.comboAir, 3); check.eq(l.finisherCount, 1)
	local p = Forms.draw_plan(3, true, "30", function() return true end)
	check.eq(p.form, "limit"); check.eq(p.body, true); check.eq(p.kb_l, nil); check.eq(p.why, nil)
	check.eq(Forms.enabled(3, function() return false end), false)
	check.eq(Forms.enabled(3, function(n) return n == "kh2sora_feature_limit" end), true)
	check.eq(Forms.attack(3, "30", 3), 3, "no form slot: the main Keyblade's Attack only")
end)

-- limit: a Drive into Limit rolls for Anti Form, as Valor and Master (anti work's test_forms_anti_points checks every row)
check.run("test_forms_limit_anti", function()
	check.eq(Forms.DEFS[3].anti.add, 1)
end)

-- anti task 3: Anti's row (our notes 4 / 8; the numbers = builder/tests/test_anti_data.py)
check.run("test_forms_anti_row", function()
	local d = Forms.DEFS[6]
	check.eq(Forms.ID.anti, 6); check.eq(Forms.name(6), "anti"); check.eq(Forms.id_of("anti"), 6)
	check.eq(d.cost, 9); check.eq(Forms.param(6, "walkSpeed"), 2); check.eq(Forms.param(6, "runSpeed"), 16)
	check.near(Forms.param(6, "turnSpeed"), 0.2617994, 1e-7)
	local h, seq = Forms.jump(6, { [1] = 7 }, true)
	check.eq(h, 185, "no High Jump"); check.eq(seq, "jump")
	check.eq(Forms.hands(6), 0, "body hits only (DATA: no Keyblade window)"); check.eq(d.kbCvar, nil, "no Keyblade slot"); check.eq(d.lvCvar, nil, "no levels")
	check.eq(d.anti.is, true); check.eq(d.noMenu, true); check.eq(d.square, 11); check.eq(d.roll, false); check.eq(d.noMagic, true)
	for _, k in ipairs(Forms.ORDER) do check.eq(k ~= "anti", true, "never in the Drive menu") end
	for k in pairs(d.src) do check.eq(d.src[k]:match(check.EXE) ~= nil or d.src[k]:match("^DATA ") ~= nil, true, k .. " src") end
	local on = { kh2sora_feature_anti = false }
	local function get(n) return on[n] == true end
	check.eq(Forms.enabled(6, get), false); check.eq(Forms.enabled(6), false, "no reader = off")
	on.kh2sora_feature_anti = true
	check.eq(Forms.enabled(6, get), true)
end)

check.run("test_forms_anti_limits_own", function()
	local l = Forms.limits(6, { comboplus = 2, aircomboplus = 1, finishingplus = 1, combomaster = 1 })
	check.eq(l.comboGround, 3); check.eq(l.comboAir, 3); check.eq(l.finisherCount, 1); check.eq(l.comboMaster, false)
	check.eq(next(l.has), nil, "none of Sora's abilities"); check.eq(next(l.stats), nil)
	check.eq(Forms.limits(1, { comboplus = 2 }).comboGround, 6, "Valor keeps Sora's (3 + 2 + his 1)")
end)

check.run("test_forms_anti_points", function()
	for id = 1, 4 do -- rows are merged one by one: every one that is here adds a point
		if Forms.DEFS[id] then check.eq(Forms.DEFS[id].anti and Forms.DEFS[id].anti.add, 1, "form " .. id) end
	end
	if Forms.DEFS[5] then check.eq(Forms.DEFS[5].anti and Forms.DEFS[5].anti.sub, 10, "Final") end
end)

-- ---------------------------------------------------------------- wisdom task 4
check.run("wisdom_row", function()
	local d = Forms.DEFS[2]
	check.eq(Forms.ID.wisdom, 2); check.eq(Forms.name(2), "wisdom"); check.eq(Forms.id_of("wisdom"), 2)
	check.eq(d.cost, 3); check.eq(d.label, "Wisdom Form"); check.eq(d.lvCvar, "kh2sora_wisdom_level")
	check.eq(d.feature, "kh2sora_feature_wisdom"); check.eq(d.kbCvar, nil); check.eq(d.square, nil); check.eq(d.roll, false)
	check.eq(d.noMagic, false); check.eq(d.shoots, true); check.eq(Forms.hands(2), 1)
	for _, k in ipairs({ "cost", "prty", "plyr", "items", "growth", "growthAbility", "noMagic", "square", "roll", "anti" }) do
		check.eq(type(d.src[k]), "string", "src " .. k)
	end
	for _, id in ipairs({ 1, 4 }) do check.eq(Forms.DEFS[id].shoots, nil, "only Wisdom shoots") end
end)

check.run("wisdom_overlay", function()
	local want = { walkSpeed = 2, runSpeed = 12, jumpHeight = 185, turnSpeed = 0.1308997, prtyAccel = 0.85, prtyBrake = 0.97,
		takeoffGfr = 7, takeoffNoIntent = 11, autoRange = 800, autoTime = 8, aerialRecV = 20 }
	for k, v in pairs(want) do check.eq(Forms.param(2, k), v, k) end
	check.eq(Forms.param(1, "prtyAccel"), nil, "Valor has none"); check.eq(Forms.param(2, "aerialRecH"), nil, "base value")
end)

check.run("qrun_levels", function()
	local own, base = { 1, 1, 2, 2, 3, 3, 4 }, { 0, 0, 1, 1, 2, 2, 3 }
	for lv = 1, 7 do
		local lvs = { [2] = lv, [1] = 7, [4] = 7 }
		check.eq(Forms.growth_level("quickrun", 2, lvs, true), own[lv], "wisdom lv" .. lv)
		check.eq(Forms.growth_level("quickrun", 0, lvs, true), base[lv], "base lv" .. lv)
		check.eq(Forms.growth_level("quickrun", 1, lvs, true), 0); check.eq(Forms.growth_level("quickrun", 4, lvs, true), 0)
		check.eq(Forms.growth_level("quickrun", 2, lvs, false), 0, "off")
		check.eq(Forms.growth_level("aerialdodge", 2, lvs, true), 0, "no Aerial Dodge in Wisdom")
	end
end)

check.run("wisdom_no_hjump", function()
	local h, seq = Forms.jump(2, { [1] = 7, [2] = 7 }, true)
	check.eq(h, 185); check.eq(seq, "jump")
end)

check.run("wisdom_limits_attack_draw", function()
	local l = Forms.limits(2, {})
	check.eq(l.comboGround, 3); check.eq(l.comboAir, 3); check.eq(l.finisherCount, 1)
	check.eq(Forms.attack(2, "30"), 3, "one Keyblade: the main one only")
	local p = Forms.draw_plan(2, true, nil, function() return true end)
	check.eq(p.form, "wisdom"); check.eq(p.body, true); check.eq(p.kb_l, nil); check.eq(p.why, nil)
	check.eq(Forms.draw_plan(2, false).why, "nomodel")
end)

check.run("wisdom_enabled", function()
	local on = {}
	local get = function(n) return on[n] == true end
	check.eq(Forms.enabled(2, get), false); check.eq(Forms.enabled(2), false, "no reader = off")
	on.kh2sora_feature_master = true
	check.eq(Forms.enabled(2, get), false, "Master's ConVar is not Wisdom's")
	on.kh2sora_feature_wisdom = true
	check.eq(Forms.enabled(2, get), true)
end)

-- final task 3: Final Form's row
check.run("test_forms_final_row", function()
	local d = Forms.DEFS[5]
	check.eq(Forms.ID.final, 5); check.eq(Forms.name(5), "final"); check.eq(d.label, "Final Form"); check.eq(d.cost, 5)
	check.eq(d.feature, "kh2sora_feature_final"); check.eq(d.lvCvar, "kh2sora_final_level"); check.eq(d.kbCvar, "kh2sora_final_keyblade")
	check.eq(d.kbDefault, "30"); check.eq(d.hands, 2); check.eq(d.anti.sub, 10); check.eq(d.anti.add, nil)
	check.eq(Forms.param(5, "runSpeed"), 16); check.eq(Forms.param(5, "turnSpeed"), 0.19635); check.eq(Forms.param(5, "takeoffGfr"), 8)
	check.eq(Forms.param(5, "takeoffNoIntent"), 24); check.eq(Forms.param(5, "prtyAccel"), 0.94); check.eq(Forms.param(5, "prtyBrake"), 0.99)
	local h, seq = Forms.jump(5, { [5] = 7, [1] = 7 }, true)
	check.eq(h, 585); check.eq(seq, "jump", "no High Jump in Final")
	local l, m = Forms.limits(5, {}), Forms.limits(0, {})
	for k, v in pairs(m) do if type(v) ~= "table" then check.eq(l[k], v, "no Combo Plus items in Final: limit " .. tostring(k)) end end
	for _, a in ipairs({ "highjump", "aerialdodge" }) do check.eq(Forms.growth_level(a, 5, { [5] = 7, [1] = 7, [4] = 7 }, true), 0, a) end
	check.eq(Forms.enabled(5, function(n) return n == "kh2sora_feature_final" end), true); check.eq(Forms.enabled(5, function() return false end), false)
	for _, k in ipairs({ "cost", "prty", "plyr", "items", "growth", "kbDefault", "square", "roll", "noMagic", "anti" }) do
		check.eq(type(d.src[k]), "string", "src." .. k)
	end
end)

check.run("final_auto_target", function() -- DATA 03system plyr index 5: AutoLockonTime 16, AutoLockonMaxHeight 300
	check.eq(Forms.param(5, "autoTime"), 16); check.eq(Forms.param(5, "autoDown"), 300); check.eq(Forms.param(5, "autoRange"), 500)
end)

-- keyblades task 7 (review I4): his Keyblades' Attack. any = true with kh2sora_feature_keyblades 1
check.run("forms_attack_any", function()
	check.eq(Forms.attack(0, "m0"), 3, "no slot in the base form"); check.eq(Forms.attack(0, "m0", 7, true), 7)
	check.eq(Forms.attack(1, "30"), 6); check.eq(Forms.attack(1, "m0"), 10)
	check.eq(Forms.attack(1, "00"), 3, "any nil (feature 0): 00 is the main slot's")
	check.eq(Forms.attack(1, "00", 7, true), 10, "Fenrir + a Kingdom Key in the slot")
	check.eq(Forms.attack(1, (Forms.form_slot("m0", "m0")), 7, true), 10, "Fenrir twice: the slot shows the Kingdom Key")
	check.eq(Forms.attack(1, "zz", 7, true), 7); check.eq(Forms.attack(1, nil, 7, true), 7)
	for _, r in ipairs(Forms.KEYBLADES) do check.eq(type(r.str), "number", r.set) end
end)

check.run("only Master's and Final's Keyblades hit while they cast", function() -- finalair; DATA: Wisdom's casts have no Keyblade window
	for id, d in pairs(Forms.DEFS) do
		check.eq(d.castHits, (id == 4 or id == 5) and true or nil, d.key)
		if d.castHits then check.eq(type(d.src.castHits), "string"); check.eq(d.noMagic, false) end
	end
end)

check.run("final hits while he climbs, the other forms do not", function()
	for id, d in pairs(Forms.DEFS) do
		local m = type(d) == "table" and d.motionHits
		if m then check.eq(m.climb, true); check.eq(m.hang, nil) end
	end
end)

-- user, 2026-12-26: Anti Form in the Drive list, for whoever wants it
check.run("forms_picks: every form of the list as before; Anti Form only by the player's own wish and with the host's switch; its price is ours, the roll keeps KH2's", function()
	local on = {}
	local function get(n) return on[n] == true end
	for _, k in ipairs(Forms.ORDER) do
		local id = Forms.id_of(k)
		check.eq(Forms.picks(id, get, false), true, k); check.eq(Forms.pick_cost(id), Forms.DEFS[id].cost, k)
	end
	check.eq(Forms.picks(6, get, true), false, "the host's switch is off"); on.kh2sora_feature_antipick = true
	check.eq(Forms.picks(6, get, true), true); check.eq(Forms.picks(6, get, false), false); check.eq(Forms.picks(6, get, nil), false)
	check.eq(Forms.picks(9, get, true), false); check.eq(Forms.picks(0, get, true), false); check.eq(Forms.picks(nil, get, true), false)
	check.eq(Forms.pick_cost(6), 3); check.eq(Forms.DEFS[6].cost, 9)
end)
