-- Tests for core/magic.lua (magic task 5): a spell's camp state, the shortcut list, KH2's command gate with hit = 1, the cast
-- motion pick. Numbers: tests/fixtures/magic_ref.lua (our notes).
local check = require("lib.check")
local Magic = require("kh2sora.core.magic")
local Combo = require("kh2sora.core.combo")
local MP = require("kh2sora.core.mp")
local ref = require("fixtures.magic_ref")
local cref = require("fixtures.combat_ref")

local function data()
	local motion = {}
	for k, v in pairs(cref.motion) do motion[k] = v end
	for k, v in pairs(ref.combat) do motion[k] = v end
	Combo.set_data({ ptya = cref.ptya, motion = motion })
	Magic.set_data(ref)
end
local function undo()
	Combo.set_data(nil)
	Magic.set_data(nil)
end
local function run(name, fn)
	check.run(name, function()
		data()
		local ok, err = pcall(fn)
		undo()
		if not ok then error(err, 0) end
	end)
end

run("has_data", function()
	check.eq(Magic.has_data(), true)
	check.eq(Magic.cost("fire"), 12)
	check.eq(Magic.cost("cure"), MP.ALL)
	check.eq(Magic.cost("magnet"), nil, "stage 2")
	Magic.set_data(nil)
	check.eq(Magic.has_data(), false)
	check.eq(Magic.cost("fire"), nil)
	Magic.set_data({ v = 99, spells = {} })
	check.eq(Magic.has_data(), false, "an unknown version is no data")
end)

run("entry_state", function()
	check.eq(Magic.entry_state(100, false, "fire"), 0, "ok")
	check.eq(Magic.entry_state(100, true, "fire"), 5, "charging")
	check.eq(Magic.entry_state(0, true, "cure"), 5, "charging: Cure too")
	check.eq(Magic.entry_state(5, false, "fire"), 2, "below the cost")
	check.eq(Magic.entry_state(12, false, "fire"), 0, "just enough")
	check.eq(Magic.entry_state(0, false, "fire"), 2, "0 MP")
	check.eq(Magic.entry_state(1, false, "cure"), 0, "Cure takes what there is")
	check.eq(Magic.entry_state(0, false, "cure"), 0)
end)

run("shortcuts_parse", function()
	local function eq(s, a, b, c, d, what)
		local t = Magic.shortcuts(s)
		check.eq(t[1], a, what .. " 1") check.eq(t[2], b, what .. " 2")
		check.eq(t[3], c, what .. " 3") check.eq(t[4], d, what .. " 4")
	end
	eq("fire,blizzard,thunder,cure", "fire", "blizzard", "thunder", "cure", "default")
	eq("cure,cure,fire,", "cure", "cure", "fire", nil, "empty slot")
	eq("Cure, none ,magnet,FIRE,thunder", "cure", nil, nil, "fire", "case, spaces, none, unknown, a fifth")
	eq("xx;yy", "fire", "blizzard", "thunder", "cure", "junk")
	eq("", "fire", "blizzard", "thunder", "cure", "empty string")
	eq(nil, "fire", "blizzard", "thunder", "cure", "nil")
	eq("none,none,none,none", nil, nil, nil, nil, "all off")
	check.eq(Magic.cast_slot({ "fire", nil, "cure" }, 3), "cure")
	check.eq(Magic.cast_slot({ "fire" }, 2), nil)
	check.eq(Magic.cast_slot({ "fire" }, 0), nil)
end)

run("gate_free", function()
	local cs = Combo.new()
	local ok, fin = Magic.gate(cs, { motion = "idle", gfr = 0 })
	check.eq(ok, true)
	check.eq(fin, false)
	check.eq(cs.d74, 1) check.eq(cs.d75, 1)
end)

run("gate_after_whiff: EXE Execute 2 asks the gate with hit = 1, so a missed swing's window opens too", function()
	local cs = { d74 = 1, d75 = 1 }
	local from = cref.motion.a300.combo_from
	check.eq(Combo.press({ d74 = 1, d75 = 1 }, { motion = "a300", gfr = from, connected = false }), nil, "a swing: no")
	check.eq(Magic.gate(cs, { motion = "a300", gfr = from }), true)
	check.eq(cs.d74, 2)
	local ok, why = Magic.gate(cs, { motion = "a300", gfr = from - 1 })
	check.eq(ok, false, "before the window")
	check.eq(why, "gate")
	check.eq(cs.d74, 2, "a refused press counts nothing")
end)

run("gate_finisher: EXE", function()
	local from = cref.motion.a301.combo_from
	local function cast(limits, o)
		local cs = { d74 = 2, d75 = 1 }
		local ctx = { motion = "a301", gfr = from, limits = limits }
		for k, v in pairs(o or {}) do ctx[k] = v end
		local ok, fin = Magic.gate(cs, ctx)
		check.eq(ok, true)
		return fin, cs.d74
	end
	local fin, n = cast(nil)
	check.eq(fin, true) check.eq(n, 3)
	check.eq((cast({ comboGround = 4, comboAir = 3, finisherCount = 1 })), false, "Combo Plus")
	-- gate_berserk_hook: no finisher while MP Charge runs with Berserk Charge (a later stage's ability)
	check.eq((cast(nil, { berserk_charge = true })), false)
end)

run("gate_fin_window: a press inside a finisher's range 50 is a finisher whatever the count (Finishing Plus)", function()
	local cs = { d74 = 3, d75 = 1 }
	local ok, fin = Magic.gate(cs, { motion = "m057", gfr = 54, limits = { comboGround = 9, comboAir = 3, finisherCount = 2 } })
	check.eq(ok, true) check.eq(fin, true) check.eq(cs.d75, 2)
	check.eq(Magic.gate({ d74 = 3, d75 = 1 }, { motion = "m057", gfr = 54 }), false, "finisherCount 1: refused")
end)

run("gate_air: the finisher flag says nothing in the air's pick (pick_air)", function()
	local cs = { d74 = 2, d75 = 1 }
	local ok, fin = Magic.gate(cs, { air = true, motion = "a330", gfr = cref.motion.a330.combo_from })
	check.eq(ok, true)
	check.eq(Magic.pick("fire", true, fin, false).index_add, 0)
end)

-- range 35 (EXE case 0x23: its param is compared with the PLAYING motion): Fire's window from 60, Thunder's from 42.
-- Not "the same spell again": any press, swings with a landed hit too.
run("gate_window35", function()
	check.eq(Magic.gate({ d74 = 1, d75 = 1 }, { motion = "m056", gfr = 59 }), false)
	check.eq(Magic.gate({ d74 = 1, d75 = 1 }, { motion = "m056", gfr = 60 }), true)
	check.eq(Magic.gate({ d74 = 1, d75 = 1 }, { motion = "m062", gfr = 42 }), true)
	check.eq(Magic.gate({ d74 = 1, d75 = 1 }, { motion = "m065", gfr = 60 }), false, "Cure shares Thunder's clip, not its window")
	check.eq(Magic.gate({ d74 = 1, d75 = 1 }, { motion = "m059", gfr = 36 }), true, "Blizzard: range 11")
	check.eq(Magic.window("m056", 80), true, "to the motion's end")
	check.eq(Magic.window("a300", 40), false)
	check.eq(Magic.window(nil, 40), false)
	local e = Combo.press({ d74 = 1, d75 = 1 }, { motion = "m056", gfr = 60, connected = true, window35 = Magic.window("m056", 60) })
	check.eq(e ~= nil, true, "a swing after a Fire that hit")
	check.eq(Combo.press({ d74 = 1, d75 = 1 }, { motion = "m056", gfr = 60, connected = false, window35 = true }), nil, "no hit")
	check.eq(Combo.press({ d74 = 1, d75 = 1 }, { motion = "m056", gfr = 60, connected = true }), nil, "nil: as before")
end)

run("pick", function()
	local p = Magic.pick("fire", false, false, false)
	check.eq(p.motion, "m056") check.eq(p.index_add, 0) check.eq(p.voice, 7) check.eq(p.fin, false)
	p = Magic.pick("fire", false, true, false)
	check.eq(p.motion, "m057", "pick_finisher") check.eq(p.index_add, 1) check.eq(p.voice, 11) check.eq(p.fin, true)
	p = Magic.pick("cure", false, true, true)
	check.eq(p.motion, "m065", "pick_finisher_cure") check.eq(p.index_add, 0) check.eq(p.voice, 23) check.eq(p.fin, false)
	check.eq(Magic.pick("cure", false, false, false).voice, 22, "another target")
	p = Magic.pick("fire", true, true, false)
	check.eq(p.motion, "m058", "pick_air") check.eq(p.index_add, 0) check.eq(p.voice, 7)
	check.eq(Magic.pick("magnet", false, false, false), nil)
end)

run("index_levels", function()
	for lv, want in ipairs({ 0, 2, 4 }) do
		check.eq(Magic.index(lv, false), want)
		check.eq(Magic.index(lv, true), want + 1)
	end
	check.eq(Magic.index(9, false), 4, "clamped")
	check.eq(Magic.index(nil, false), 0)
end)

run("motion_rows", function()
	check.eq(Magic.cast_frame("m056"), 22)
	check.eq(Magic.cast_frame("a300"), nil)
	check.eq(Magic.spell_of("m060"), "blizzard")
	check.eq(Magic.spell_of("m067"), "cure")
	check.eq(Magic.spell_of("a300"), nil)
	check.eq(Magic.turn_target("m062", 0), 15)
	check.eq(Magic.turn_target("m062", 15), 15)
	check.eq(Magic.turn_target("m062", 16), nil, "end exclusive (EXE)")
	check.eq(Magic.turn_target("m056", 0), nil)
	check.eq(Magic.row("fire", 2, true)[1], 220, "magi row by level and finisher")
end)

run("refuse_order", function()
	local function ctx(o)
		local t = { on = true, form = 0, charging = false, spell = "fire", busy = false }
		for k, v in pairs(o) do t[k] = v end
		return t
	end
	check.eq(Magic.refuse(ctx({})), nil)
	check.eq(Magic.refuse(ctx({ busy = true })), "busy")
	local t = ctx({ busy = true })
	t.spell = nil
	check.eq(Magic.refuse(t), "noslot")
	t.spell = "magnet"
	check.eq(Magic.refuse(t), "noslot", "stage 2")
	t.charging = true
	check.eq(Magic.refuse(t), "charge")
	t.form = 1
	check.eq(Magic.refuse(t), "form")
	Magic.set_data(nil)
	check.eq(Magic.refuse(t), "nodata")
	t.on = false
	check.eq(Magic.refuse(t), "off")
end)

-- review I2: a spell that could hang or never fire is refused
run("castable", function()
	local function copy(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
	local function with(m, row) -- the data with motion m's magic row replaced
		local d = copy(ref)
		d.motions = copy(ref.motions)
		d.motions[m] = row
		Magic.set_data(d)
	end
	for _, s in ipairs(Magic.SPELLS) do check.eq(Magic.castable(s), true, s) end
	check.eq(Magic.castable("magnet"), false) check.eq(Magic.castable(nil), false)
	for _, m in ipairs({ "m056", "m057", "m058" }) do
		with(m, nil)
		check.eq(Magic.refuse({ on = true, spell = "fire" }), "nodata", m .. " without a magic row")
		check.eq(Magic.refuse({ on = true, spell = "thunder" }), nil)
		with(m, { len = 80 })
		check.eq(Magic.castable("fire"), false, m .. " without a cast frame")
		with(m, { len = 20, cast = 22 })
		check.eq(Magic.castable("fire"), false, m .. " ends before it")
	end
	Magic.set_data(ref)
	local motion = copy(ref.combat)
	motion.m058 = nil
	Combo.set_data({ ptya = cref.ptya, motion = motion })
	check.eq(Magic.castable("fire"), false, "m058 without a combat row")
	check.eq(Magic.castable("cure"), true)
	check.eq(Magic.over("m056", 79), false) check.eq(Magic.over("m056", 80), true)
	with("m056", nil)
	check.eq(Magic.over("m056", 500), false, "Combo's row ends it")
	with("m058", nil)
	check.eq(Magic.over("m058", 0), true, "no row at all")
end)

run("turn_target_cure: range 22 turns to the command's target, himself", function()
	check.eq(ref.motions.m065.turn_target ~= nil, true)
	check.eq(Magic.turn_target("m065", 4), nil)
end)

run("press ids: the impulse, shortcut slots and the Magic page's spells", function()
	for id = 1, 8 do check.eq(Magic.latch(Magic.impulse(id)), id) end
	for _, v in ipairs({ 0, 1, 100, 240, 249, 255, 241.5, -1 }) do check.eq(Magic.latch(v), 0, "impulse " .. v) end
	check.eq(Magic.latch(nil), 0)
	local list = { "cure", nil, "fire" }
	check.eq(Magic.cast_slot(list, 1), "cure") check.eq(Magic.cast_slot(list, 2), nil) check.eq(Magic.cast_slot(nil, 1), nil)
	check.eq(Magic.cast_slot(list, nil), nil)
	for i, s in ipairs(Magic.SPELLS) do
		check.eq(Magic.direct(s), 4 + i) check.eq(Magic.cast_slot(list, 4 + i), s)
	end
	check.eq(Magic.direct("none"), nil) check.eq(Magic.cast_slot(list, 9), nil)
end)

check.run("press ids 9, 10 (Magnet and Reflect picked in the command menu) with kh2sora_feature_magic2 only", function()
	for id = 9, 10 do check.eq(Magic.latch(Magic.impulse(id), true), id); check.eq(Magic.latch(Magic.impulse(id)), 0, "without it: nothing") end
end)
