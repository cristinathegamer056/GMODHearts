-- Tests for core/support.lua (support_a task 3): KH2's damage support abilities, pure.
local check = require("lib.check")
local Support = require("kh2sora.core.support")
local Abil = require("kh2sora.core.abil")
local Forms = require("kh2sora.core.forms")

local function dc(dmg, hp, max, copies) return Support.damage_control(dmg, hp, max, 0.25 * copies) end

-- ---------------------------------------------------------------- Damage Control
check.run("dc_threshold", function()
	check.eq(dc(10, 25, 100, 1), 5, "hp 25: on"); check.eq(dc(10, 26, 100, 1), 10, "hp 26: off")
	check.eq(dc(10, 50, 100, 2), 5, "2 copies, hp 50: on"); check.eq(dc(10, 51, 100, 2), 10, "2 copies, hp 51: off")
	check.eq(dc(10, 1, 100, 0), 10, "not equipped"); check.eq(Support.damage_control(10, 1, 100, nil), 10, "nil")
end)
check.run("dc_rounding", function()
	check.eq(dc(1, 5, 100, 1), 1, "1 stays 1, never 0"); check.eq(dc(3, 5, 100, 1), 2, "3"); check.eq(dc(10, 5, 100, 1), 5, "10")
	check.eq(dc(0, 5, 100, 1), 0, "0 stays 0")
end)
check.run("dc_max_odd", function()
	check.eq(dc(10, 7, 30, 1), 5, "max 30: floor(7.5) = 7 on"); check.eq(dc(10, 8, 30, 1), 10, "8 off")
	check.eq(dc(10, 15, 30, 2), 5, "2 copies: 15 on"); check.eq(dc(10, 16, 30, 2), 10, "16 off")
end)

-- ---------------------------------------------------------------- Second Chance / Once More
local surv = Support.survive
check.run("survive_second", function()
	local d, w = surv({ dmg = 50, hp = 2, second = true })
	check.eq(d, 1, "hp 2: 1 left"); check.eq(w, "second")
	d, w = surv({ dmg = 2, hp = 2, second = true })
	check.eq(d, 1, "exactly lethal"); check.eq(w, "second")
	d, w = surv({ dmg = 1, hp = 1, second = true })
	check.eq(d, 1, "hp 1: dies"); check.eq(w, nil)
end)
check.run("survive_once", function()
	local d, w = surv({ dmg = 9, hp = 1, once = true, in_combo = true })
	check.eq(d, 0, "hp 1 in a combo: no damage"); check.eq(w, "once")
	d, w = surv({ dmg = 9, hp = 5, once = true, in_combo = true })
	check.eq(d, 4, "hp 5 in a combo: 1 left"); check.eq(w, "once")
	d, w = surv({ dmg = 9, hp = 1, once = true, in_combo = false })
	check.eq(d, 9, "not in a combo: dies"); check.eq(w, nil)
	d, w = surv({ dmg = 9, hp = 5, second = true, once = true, in_combo = true })
	check.eq(d, 4, "both"); check.eq(w, "second", "Second Chance is asked first")
	d, w = surv({ dmg = 9, hp = 1, second = true, once = true, in_combo = true })
	check.eq(d, 0, "both at hp 1"); check.eq(w, "once")
end)
check.run("survive_blast", function() -- hp0 = his HP before the first hit of this blast
	local d, w = surv({ dmg = 5, hp = 1, hp0 = 10, second = true })
	check.eq(d, 0); check.eq(w, "second")
	d, w = surv({ dmg = 5, hp = 1, hp0 = 1, second = true })
	check.eq(d, 5); check.eq(w, nil)
end)
check.run("survive_map", function()
	local d, w = surv({ dmg = 9, hp = 1, once = true, in_combo = true, map = true })
	check.eq(d, 9, "map damage at 1 HP"); check.eq(w, nil)
	d, w = surv({ dmg = 9, hp = 2, once = true, in_combo = true, map = true })
	check.eq(d, 1); check.eq(w, "once")
	d, w = Support.take({ dmg = 100, hp = 20, max = 100, ddc = 0.5, second = true, once = true, in_combo = true, map = true })
	check.eq(d >= 20, true, "all of his maximum in one map hit"); check.eq(w, nil)
	d, w = Support.take({ dmg = 100, hp = 20, max = 100, ddc = 0, second = true })
	check.eq(d, 19, "not from the map"); check.eq(w, "second")
end)
check.run("whole_damage", function()
	local n, rest = Support.whole(10.5, nil)
	check.eq(n, 10); check.eq(rest, 0.5)
	n, rest = Support.whole(0.5, rest)
	check.eq(n, 1); check.eq(rest, 0)
	n, rest = Support.whole(0.25, 0)
	check.eq(n, 0); check.eq(rest, 0.25)
end)
check.run("survive_not_lethal", function()
	local d, w = surv({ dmg = 4, hp = 5, second = true, once = true, in_combo = true })
	check.eq(d, 4, "unchanged"); check.eq(w, nil)
end)
check.run("survive_not_equipped", function()
	local d, w = surv({ dmg = 9, hp = 5, in_combo = true })
	check.eq(d, 9, "dies"); check.eq(w, nil)
end)
check.run("take_order", function()
	-- Damage Control first, then the lethal check
	local d, w, c = Support.take({ dmg = 40, hp = 20, max = 100, ddc = 0.25, second = true })
	check.eq(d, 19, "40 -> 20 -> 19"); check.eq(w, "second"); check.eq(c, 20, "after Damage Control")
	d, w, c = Support.take({ dmg = 38, hp = 20, max = 100, ddc = 0.25, second = true })
	check.eq(d, 19, "38 -> 19: no longer lethal"); check.eq(w, nil, "Second Chance not asked"); check.eq(c, 19)
	d, w, c = Support.take({ dmg = 10, hp = 80, max = 100, ddc = 0.25 })
	check.eq(d, 10, "above the threshold"); check.eq(w, nil); check.eq(c, nil, "Damage Control not at work")
	d, w, c = Support.take({ dmg = 10, hp = 5, max = 100, ddc = 0 })
	check.eq(d, 10, "nothing equipped"); check.eq(w, nil); check.eq(c, nil)
end)
check.run("one: the health that counts as KH2's 1 HP (a fight with a burning floor): no way past a hit there, but Once More in a combo; above it as ever; without it nothing changes", function()
	local take = Support.take
	for _, one in ipairs({ 1, 2, 3, 5 }) do
		for hp = 1, one do
			for _, dmg in ipairs({ one, 2 * one, 90 }) do
				local w = ("one %d, hp %d, dmg %d"):format(one, hp, dmg)
				local d, how, c = take({ dmg = dmg, hp = hp, max = 100, ddc = 0.5, second = true, once = true, one = one })
				check.eq(d >= hp, true, w); check.eq(how, nil, w); check.eq(c, nil, w)
				d, how = take({ dmg = dmg, hp = hp, max = 100, ddc = 0.5, once = true, in_combo = true, one = one })
				check.eq(d, 0, w .. ": Once More at KH2's 1 HP: no damage"); check.eq(how, "once")
				check.eq(take({ dmg = dmg, hp = hp, max = 200, ddc = 0, once = true, in_combo = true, one = one, map = true }) >= hp, true, w .. ", map damage")
			end
		end
		for _, hp in ipairs({ one + 1, 2 * one + 3, 20 }) do
			for _, c in ipairs({ { second = true }, { once = true, in_combo = true }, { ddc = 0.5 }, { ddc = 0.25, second = true }, {} }) do
				local a, b = { dmg = 30, hp = hp, max = 100 }, { dmg = 30, hp = hp, max = 100, one = one }
				for k, v in pairs(c) do a[k], b[k] = v, v end
				local d, how, dc2 = take(a)
				local e, how2, dc3 = take(b)
				check.eq(e, d, "one " .. one .. ", hp " .. hp); check.eq(how2, how); check.eq(dc3, dc2)
			end
		end
	end
	check.eq(take({ dmg = 3, hp = 5, max = 100, ddc = 0.5 }), 2, "without: as before")
end)
check.run("in_combo_rules", function()
	for _, m in ipairs({ "flinch", "airflinch", "blow", "blowland" }) do
		check.eq(Support.in_combo({ hurt_mode = m }), true, m)
	end
	for _, m in ipairs({ "airwall", "wall", "airrecover", "idle", "guard", "reflect", "attack", "airattack", "land", "roll" }) do
		check.eq(Support.in_combo({ hurt_mode = m }), false, m)
	end
	check.eq(Support.in_combo({}), false, "no Loco state")
	check.eq(Support.in_combo({ hurt_mode = "idle", queued = true }), true, "an earlier hit of this tick waits")
end)

-- ---------------------------------------------------------------- Combo Boost / Air Combo Boost
local function lim(t) return Abil.limits(t) end
check.run("boost_ground", function()
	local k, p = Support.boost(10, 1, 2, lim({ comboboost = 1 }))
	check.eq(k, 12, "10 + 20 %"); check.eq(p, 20)
	k, p = Support.boost(8, 1, 3, lim({ comboboost = 1 }))
	check.eq(k, 11, "8 + ceil(2.4)"); check.eq(p, 30)
	k, p = Support.boost(10, 1, 3, lim({ comboboost = 3 }))
	check.eq(k, 19, "3 copies"); check.eq(p, 90)
end)
check.run("boost_cap", function()
	local k, p = Support.boost(10, 1, 9, lim({ comboboost = 1 }))
	check.eq(p, 30, "the limit (3) caps the count"); check.eq(k, 13)
	k, p = Support.boost(10, 1, 9, lim({ comboboost = 1, comboplus = 1 }))
	check.eq(p, 40, "Combo Plus raises it"); check.eq(k, 14)
	k, p = Support.boost(10, 2, 9, lim({ aircomboboost = 1, aircomboplus = 2 }))
	check.eq(p, 50, "Air Combo Plus"); check.eq(k, 15)
end)
check.run("boost_air_bit", function()
	local k, p = Support.boost(10, 2, 3, lim({ comboboost = 1 }))
	check.eq(k, 10, "an air finisher, Combo Boost only"); check.eq(p, 0)
	k, p = Support.boost(10, 1, 3, lim({ aircomboboost = 1 }))
	check.eq(k, 10, "a ground finisher, Air Combo Boost only"); check.eq(p, 0)
	k, p = Support.boost(10, 2, 3, lim({ aircomboboost = 1 }))
	check.eq(k, 13, "an air finisher"); check.eq(p, 30)
end)
check.run("boost_reaction_bit", function()
	local k, p = Support.boost(10, 4, 3, lim({ comboboost = 1, aircomboboost = 1 }))
	check.eq(k, 10, "bit 2 = Reaction Boost: he has none"); check.eq(p, 0)
	local l = lim({ comboboost = 1, aircomboboost = 1 }); l.reactionUp = 50
	k, p = Support.boost(9, 4, 0, l); check.eq(k, 14, "9 + ceil(4.5), whatever the combo"); check.eq(p, 50)
	k, p = Support.boost(10, 1, 3, l); check.eq(k, 13, "a finisher's row: the Combo Boost"); check.eq(p, 30)
	k, p = Support.boost(10, 0, 3, l); check.eq(k, 10); check.eq(p, 0)
end)
check.run("boost_d74_zero", function()
	local k, p = Support.boost(10, 1, 0, lim({ comboboost = 1 }))
	check.eq(k, 10); check.eq(p, 0)
	k, p = Support.boost(10, 1, nil, lim({ comboboost = 1 }))
	check.eq(k, 10, "no count"); check.eq(p, 0)
end)
check.run("boost_nil_bits", function()
	local k, p = Support.boost(10, nil, 3, lim({ comboboost = 1, aircomboboost = 1 }))
	check.eq(k, 10, "a build without the byte"); check.eq(p, 0)
end)
check.run("boost_negative_combo", function() -- 3 Negative Combo: limit 0 -> no boost, never less damage
	local k, p = Support.boost(10, 1, 1, lim({ comboboost = 1, negativecombo = 3 }))
	check.eq(k, 10); check.eq(p, 0)
	k = Support.boost(0, 1, 3, lim({ comboboost = 1 }))
	check.eq(k, 0, "Power 0 stays 0")
end)
-- the real rows (fixture = DATA 00battle atkp): only the finishers, whatever is equipped
check.run("boost_finishers_only", function()
	local ref = require("fixtures.combat_ref")
	local all = lim({ comboboost = 1, aircomboboost = 1 })
	local rows = { a300 = { 126 }, a301 = { 127 }, a302 = { 128, 147 }, a330 = { 131 }, a331 = { 132 }, a340 = { 909 },
		a341 = { 1131 }, a345 = { 1882 } }
	for name, ids in pairs(rows) do
		for _, id in ipairs(ids) do
			check.eq(ref.atkp[id].boost, 0, name .. " carries the byte")
			check.eq(select(2, Support.boost(10, ref.atkp[id].boost, 3, all)), 0, name .. " atkp " .. id .. ": no boost")
		end
	end
	for name, id in pairs({ a303 = 130, a304 = 129, a332 = 133, a333 = 134, a343 = 927 }) do
		check.eq(select(2, Support.boost(10, ref.atkp[id].boost, 3, all)), 30, name .. ": boosted")
	end
end)
check.run("attack_limits", function()
	local set = { comboplus = 1, aircomboplus = 1, comboboost = 1 }
	local l = Support.attack_limits(set, 0, true)
	check.eq(l.comboGround, 4, "aircombo 1"); check.eq(l.comboAir, 4); check.eq(l.comboUp, 10)
	l = Support.attack_limits(set, nil, false)
	check.eq(l.comboGround, 3, "aircombo 0: the combo runs with 3 / 3"); check.eq(l.comboAir, 3); check.eq(l.comboUp, 10)
	l = Support.attack_limits(set, 1, false)
	local f = Forms.limits(1, set)
	check.eq(l.comboGround, f.comboGround, "Valor: the form's limits"); check.eq(l.comboAir, f.comboAir); check.eq(l.comboUp, 10)
end)

-- ---------------------------------------------------------------- Defender
check.run("defender_low_hp", function()
	check.eq(Support.defender_def(2, 25, 100, 3), 5, "hp 25 of 100"); check.eq(Support.defender_def(2, 26, 100, 3), 2, "26")
	check.eq(Support.defender_def(2, 7, 30, 6), 8, "max 30: 7, two copies"); check.eq(Support.defender_def(2, 8, 30, 6), 2, "8")
	check.eq(Support.defender_def(2, 1, 100, 0), 2, "not equipped")
end)
