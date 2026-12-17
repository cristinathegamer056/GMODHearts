-- Tests for core/keyblades.lua (keyblades task 6). Names in quotes after "test_" = the plan's Review Focus.
local check = require("lib.check")
local Keyblades = require("kh2sora.core.keyblades")
local Abil = require("kh2sora.core.abil")
local Params = require("kh2sora.core.params")
local FxPick = require("kh2sora.core.fxpick")
local SndVariant = require("kh2sora.core.sndvariant")

-- rows as gen/keyblades.lua gives them (the values every KH2 wiki lists, research R1)
local ROWS = {
	{ set = "00", item = 41, name = "Kingdom Key", str = 3, mag = 1, abil_item = 542, bank = 500 },
	{ set = "30", item = 0x1e0, name = "Star Seeker", str = 3, mag = 1, abil_item = 163, bank = 507 },
	{ set = "f0", item = 0x1ee, name = "Sleeping Lion", str = 5, mag = 3, abil_item = 162, bank = 519 },
	{ set = "m0", item = 0x1f3, name = "Fenrir", str = 7, mag = 1, abil_item = 394, bank = 524 },
}
local B = Keyblades.index(ROWS)

local function pick(want_set, want_why, ...)
	local set, why = Keyblades.pick(...)
	check.eq(set, want_set); check.eq(why, want_why)
end

check.run("test_keyblades_pick_rules", function()
	pick("00", "off", B, false, false, "30", "m0")
	pick("30", "lock", B, true, true, "30", "m0")
	pick("00", "lock", B, true, true, "zz", "m0")
	pick("m0", "ok", B, true, false, "30", "m0")
	pick("00", "ok", B, true, false, "30", "00")
	pick("30", "default", B, true, false, "30", "")
	pick("30", "default", B, true, false, "30", nil)
	pick("00", "default", B, true, false, nil, nil)
	pick("30", "unknown", B, true, false, "30", "zz")
	pick("00", "unknown", B, true, false, "xx", "M0") -- set codes are lower case: the caller lowers
	pick("00", "unknown", B, true, false, 7, 7)
end)

check.run("test_keyblades_latch", function()
	local now = 133
	local function read(k) return now and now + k end
	local L, v = Keyblades.latch(nil, 7, true, read, 0)
	check.eq(v, 133)
	now = 78
	L, v = Keyblades.latch(L, 7, false, read, 0); check.eq(v, 133, "a pick in mid swing: this swing keeps its own")
	L, v = Keyblades.latch(L, 8, true, read, 0); check.eq(v, 78, "the next one has it")
	L, v = Keyblades.latch(L, 7, false, read, 0); check.eq(v, 133, "a re-prediction from before swing 8")
	L, v = Keyblades.latch(L, 8, true, read, 0); check.eq(v, 78); check.eq(L.prevValue, 133, "swing 8's start seen again: 7 is kept")
	now = nil
	L, v = Keyblades.latch(L, 9, true, read, 0); check.eq(v, nil, "the Kingdom Key (nil) is latched too")
	now = 50
	L, v = Keyblades.latch(L, 9, false, read, 0); check.eq(v, nil)
	L, v = Keyblades.latch(L, 20, false, read, 1); check.eq(v, 51, "no latch: the live value")
end)

check.run("test_keyblades_lock_roundtrip", function()
	local wants = { "m0", "30", "", "zz" }
	local function all(lock)
		local out = {}
		for i, w in ipairs(wants) do out[i] = Keyblades.pick(B, true, lock, "f0", w) end
		return table.concat(out, " ")
	end
	check.eq(all(false), "m0 30 f0 f0")
	check.eq(all(true), "f0 f0 f0 f0")
	check.eq(all(false), "m0 30 f0 f0", "each player's own pick comes back")
end)

check.run("test_keyblades_fallback", function()
	local e = Keyblades.index(nil)
	check.eq(Keyblades.row(e, "m0"), Keyblades.KK)
	check.eq(Keyblades.row(nil, "00"), Keyblades.KK)
	check.eq(Keyblades.KK.str, Params.keyAttack.value)
	pick("00", "unknown", e, true, false, "m0", "m0") -- no gen/keyblades.lua: only the Kingdom Key
	local t = Keyblades.trail(nil, "m0")
	check.eq(t.inner, 13.7); check.eq(t.outer, 78.1); check.eq(t.samples, 8)
	check.eq(Keyblades.wall_reach(nil, "m0"), FxPick.WALL_REACH)
	check.eq(Keyblades.reach(nil, "m0"), nil)
	check.eq(Keyblades.snd_key("se/se500.win32.scd#10", 527, nil), nil)
	check.eq(Keyblades.mesh("m0", "sora", "r", nil), nil)
	check.eq(Keyblades.mesh("m0", "sora", "r", function() return false end), nil)
end)

check.run("test_keyblades_row_attack_reach", function()
	check.eq(Keyblades.attack(Keyblades.row(B, "m0")), 7)
	check.eq(Keyblades.attack(Keyblades.row(B, "zz")), 3, "unknown = the Kingdom Key")
	-- one source for Attack (review I4): Forms.KEYBLADES, not what a gen table says
	local odd = { { set = "m0", item = 0x1f3, name = "Fenrir", str = 99, bank = 524 } }
	local x = Keyblades.index(odd)
	check.eq(x.m0.str, 7); check.eq(x.m0.bank, 524); check.eq(odd[1].str, 99, "the input is not changed")
	local r = { m0 = { {} } }
	check.eq(Keyblades.reach(r, "m0"), r.m0); check.eq(Keyblades.reach(r, "00"), nil)
end)

check.run("test_keyblades_trail_rows", function()
	local kt = { ["m0"] = { inner = 27.4, outer = 133.2, samples = 6 }, ["00"] = { inner = 13.7, outer = 78.1, samples = 8 } }
	local t = Keyblades.trail(kt, "m0")
	check.eq(t.inner, 27.4); check.eq(t.outer, 133.2); check.eq(t.samples, 6)
	check.eq(Keyblades.trail({ m0 = kt.m0 }, "00").outer, 78.1, "00 missing")
	check.eq(Keyblades.wall_reach(kt, "m0"), 133)
	check.eq(Keyblades.wall_reach(kt, "00"), 78, "today's trace")
end)

check.run("test_keyblades_form_slot", function()
	local s, clash = Keyblades.form_slot("30", "30")
	check.eq(s, "00"); check.eq(clash, true)
	s, clash = Keyblades.form_slot("00", "30")
	check.eq(s, "30"); check.eq(clash, false)
	s = Keyblades.form_slot("m0", "00")
	check.eq(s, "00")
end)

check.run("test_keyblades_ability_copy", function()
	local set = { aircomboplus = 1 }
	local name = Keyblades.ability(Keyblades.row(B, "30"), Abil.DEFS)
	check.eq(name, "aircomboplus")
	local out = Keyblades.add_copy(set, name)
	check.eq(out.aircomboplus, 2); check.eq(set.aircomboplus, 1, "the input is not changed")
	check.eq(Abil.limits(out).comboAir, Params.comboAir.value + 2 * Params.abilAirPlusAir.value)
	check.eq(Keyblades.ability(Keyblades.row(B, "00"), Abil.DEFS), "damagecontrol")
	out = Keyblades.add_copy(set, nil)
	check.eq(out.aircomboplus, 1); check.eq(out == set, false)
	check.eq(Keyblades.ability(Keyblades.row(B, "m0"), Abil.DEFS), "negativecombo")
	check.eq(Keyblades.add_copy(nil, "negativecombo").negativecombo, 1)
end)

check.run("test_keyblades_ability_gate", function()
	local out = Keyblades.add_copy({}, Keyblades.ability(Keyblades.row(B, "f0"), Abil.DEFS))
	check.eq(out.comboplus, 1)
	if not Abil.gate_a then return print("  (note: Abil.gate_a, ground abilities stage A, is not in this tree: gate not checked)") end
	check.eq(Abil.gate_a(out, false).comboplus or 0, 0, "kh2sora_feature_abilities_a 0: off")
end)

check.run("test_keyblades_snd_key", function()
	local ks = { ["527"] = { [10] = { file = "kh2sora/kb/se527/10.wav", vol = 0.84,
		variants = { "kh2sora/kb/se527/10_v1.wav", "kh2sora/kb/se527/10_v2.wav" } } } }
	local e = Keyblades.snd_key("se/se500.win32.scd#10", 527, ks)
	check.eq(e.file, "kh2sora/kb/se527/10.wav"); check.eq(e.vol, 0.84, "the bank's own volume")
	-- a PS2 build's random takes reach the player's pick (review I2)
	check.eq(SndVariant.pick(e, function(n) check.eq(n, 3); return 3 end), "kh2sora/kb/se527/10_v2.wav")
	check.eq(SndVariant.pick(e, function() return 1 end), "kh2sora/kb/se527/10.wav")
	check.eq(Keyblades.snd_key("se/se500.win32.scd#99", 527, ks), nil)
	check.eq(Keyblades.snd_key("se/se500.win32.scd#10", 500, ks), nil)
	check.eq(Keyblades.snd_key("se/se705.win32.scd#10", 527, ks), nil, "another bank's sound stays")
	check.eq(Keyblades.snd_key(nil, 527, ks), nil)
end)

check.run("test_keyblades_mesh", function()
	local function yes() return true end
	check.eq(Keyblades.mesh("m0", "sora", "r", yes), "models/kh2sora/kb/m0_sora_r.mdl")
	check.eq(Keyblades.mesh("30", "valor", "l", yes), "models/kh2sora/kb/30_valor_l.mdl")
	check.eq(Keyblades.mesh("m0", "sora", "r", function(p) return not p:find("anim_", 1, true) end), nil, "no animation model")
end)

check.run("test_keyblades_hand_reach", function()
	local r = { r = 133, l = 103 }
	check.eq(Keyblades.hand_reach(r, nil), 133, "base Sora"); check.eq(Keyblades.hand_reach(r, "master_r"), 133)
	check.eq(Keyblades.hand_reach(r, "master_l"), 103); check.eq(Keyblades.hand_reach({ r = 133 }, "valor_l"), nil)
	check.eq(Keyblades.hand_reach(nil, "valor_l"), nil, "feature off")
end)

check.run("test_keyblades_wall_tip", function()
	local g, t = { x = 1, y = 2, z = 3 }, { x = 1, y = 2 + 78, z = 3 }
	local p = Keyblades.wall_tip(g, t, 133)
	check.near(p.y, 135, 1e-9); check.eq(p.x, 1); check.eq(p.z, 3)
	check.eq(Keyblades.wall_tip(g, t, nil), t); check.eq(Keyblades.wall_tip(g, g, 133), g, "no direction")
end)
