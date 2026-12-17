-- Anti task 3: core/anti.lua, KH2's form roll and Anti's pure rules (EXE; our notes 1).
local check = require("lib.check")
local Anti = require("kh2sora.core.anti")
local Forms = require("kh2sora.core.forms")
local Params = require("kh2sora.core.params")

local READY = { has_anti = true }
local function roll(pts, chosen, battle, seed, opt)
	local st, rng = { pts = pts }, Anti.rng(seed)
	local form, log = Anti.roll(st, chosen, battle, rng, opt or READY)
	return form, st.pts, log, rng
end
-- a DEFS row for the test only (the other forms are merged one by one: the roll must work with any of them missing)
local function withRow(id, row, fn)
	local was = Forms.DEFS[id]
	Forms.DEFS[id] = row
	local ok, err = pcall(fn)
	Forms.DEFS[id] = was
	if not ok then error(err, 0) end
end

check.run("anti_lcg", function()
	local r = Anti.rng(1)
	for i, w in ipairs({ { 69069, 0 }, { 475559465, 11 }, { 2801775573, 65 }, { 1790562961, 41 }, { 3104832285, 72 } }) do
		check.eq(Anti.rand100(r), w[2], "roll " .. i); check.eq(r.seed, w[1], "seed " .. i)
	end
	r = Anti.rng(12345)
	for i, w in ipairs({ 19, 89, 12, 60, 20 }) do check.eq(Anti.rand100(r), w, "12345 roll " .. i) end
end)

check.run("anti_lcg_range_and_dead_seed", function()
	local r = Anti.rng(0)
	check.eq(r.seed, 1, "0 would stay 0 for ever")
	check.eq(Anti.rng(2 ^ 32).seed, 1, "0 after the cut to 32 bits")
	check.eq(Anti.rng(2 ^ 32 + 7.9).seed, 7, "a whole 32-bit number")
	local n = 0
	for _ = 1, 100000 do
		local v = Anti.rand100(r)
		if v < 0 or v > 99 or v ~= math.floor(v) then error("out of range: " .. v) end
		if v < 25 then n = n + 1 end
	end
	check.eq(n > 24000 and n < 26000, true, "about 25 % under 25: " .. n)
end)

check.run("anti_roll_table", function()
	for p, w in pairs({ [0] = 0, [4] = 0, [5] = 10, [9] = 10, [10] = 25, [30] = 25 }) do check.eq(Anti.chance(p), w, "points " .. p) end
end)

check.run("anti_old_points", function()
	local f, p, l = roll(4, 1, true, 1)
	check.eq(f, 1, "4 points: chance 0, even on a roll of 0"); check.eq(p, 5); check.eq(l.chance, 0); check.eq(l.r, 0)
	f, p, l = roll(9, 1, true, 1)
	check.eq(f, 6, "9 points: 10 % from the old points"); check.eq(p, 4, "9 + 1 - 6"); check.eq(l.chance, 10)
	check.eq(l.chosen, 1); check.eq(l.form, 6); check.eq(l.pts0, 9); check.eq(l.pts1, 4); check.eq(l.nodata, false)
end)

check.run("anti_seed_12345", function()
	local f, p = roll(10, 4, true, 12345)
	check.eq(f, 6, "19 < 25"); check.eq(p, 5)
	f, p = roll(5, 4, true, 12345)
	check.eq(f, 4, "19 >= 10"); check.eq(p, 6)
end)

check.run("anti_points_floor", function()
	local f, p = roll(3, 1, true, 12345, { force = true, has_anti = true })
	check.eq(f, 6); check.eq(p, 0, "3 + 1 - 6 -> 0")
end)

check.run("anti_final_minus10", function()
	withRow(5, { key = "final", cost = 5, prty = {}, items = {}, growth = {}, anti = { sub = 10 } }, function()
		for p, w in pairs({ [7] = 0, [15] = 5 }) do
			local f, left, l, rng = roll(p, 5, true, 12345, { force = true, has_anti = true })
			check.eq(f, 5, "Final never turns into Anti"); check.eq(left, w); check.eq(l.r, -1, "no roll"); check.eq(rng.seed, 12345)
		end
	end)
end)

check.run("anti_no_battle_no_anti", function()
	local f, p, l, rng = roll(10, 1, false, 1, { force = true, has_anti = true })
	check.eq(f, 1); check.eq(p, 11, "the point counts"); check.eq(l.battle, false); check.eq(rng.seed, 69069, "the roll was made")
end)

-- Review Focus 2: no Anti body / tables on the server -> never into a form that cannot be drawn or moved
check.run("anti_nodata_fallback", function()
	for _, opt in ipairs({ { force = true, has_anti = false }, { force = true } }) do
		local f, p, l = roll(10, 1, true, 1, opt)
		check.eq(f, 1, "the chosen form"); check.eq(p, 11, "+1 only"); check.eq(l.nodata, true); check.eq(l.form, 1)
	end
end)

check.run("anti_no_row", function()
	withRow(9, { key = "fake", cost = 3, prty = {}, items = {}, growth = {} }, function()
		local f, p, l, rng = roll(10, 9, true, 1, { force = true, has_anti = true })
		check.eq(f, 9); check.eq(p, 10); check.eq(l, nil, "nothing to log"); check.eq(rng.seed, 1)
	end)
	local f, p = roll(10, 8, true, 1)
	check.eq(f, 8, "no row at all"); check.eq(p, 10)
end)

-- any subset of the forms: each row that is there rolls by its own `anti`, none needs another
check.run("anti_any_forms_present", function()
	for id = 1, 4 do
		withRow(id, Forms.DEFS[id] or { key = "f" .. id, cost = 3, prty = {}, items = {}, growth = {}, anti = { add = 1 } }, function()
			local f, p = roll(9, id, true, 1)
			check.eq(f, 6, "form " .. id); check.eq(p, 4)
		end)
	end
end)

check.run("anti_damage", function()
	for d, w in pairs({ [0] = 0, [1] = 1, [3] = 4, [10] = 15, [7.9] = 11, [0.5] = 0.75 }) do check.eq(Anti.damage(d), w, "GMod " .. d) end
	-- a Keyblade hit: KH2 cuts in KH2 points (7 -> 10), 5 GMod HP each
	check.eq(Anti.damage(35, 5), 50); check.eq(Anti.damage(50, 5), 75); check.eq(Anti.damage(5, 5), 5)
	check.near(Anti.damage(2.1, 0.3), 3, 1e-9, "7 points of 0.3: no float loss")
	check.eq(Anti.damage(10, 0), 15, "a broken scale = no unit")
	check.eq(Anti.damage(-3), -3, "never a heal made bigger")
end)

check.run("heal_clamp_rules", function()
	local b, back = Anti.heal_clamp(50, 80)
	check.eq(b, 50); check.eq(back, 50)
	b, back = Anti.heal_clamp(50, 40)
	check.eq(b, 40); check.eq(back, nil)
	b, back = Anti.heal_clamp(b, 60)
	check.eq(b, 40); check.eq(back, 40)
	b, back = Anti.heal_clamp(40, 40)
	check.eq(b, 40); check.eq(back, nil)
	b, back = Anti.heal_clamp(nil, 70)
	check.eq(b, 70, "no baseline yet: this is it"); check.eq(back, nil)
end)

check.run("weapon_back_rules", function()
	local function owns(c) return c == "weapon_pistol" end
	check.eq(Anti.weapon_back("weapon_pistol", owns), "weapon_pistol")
	check.eq(Anti.weapon_back("weapon_smg1", owns), nil, "dropped or taken: not given again")
	check.eq(Anti.weapon_back(nil, owns), nil)
end)

check.run("anti_params_tagged", function()
	for n, v in pairs({ antiFormDriveCount = 5, antiFormSubCount = 6, antiFormDamageRate = 1.5, antiLcgMul = 0x10DCD, antiLcgDiv = 0x28F5C29 }) do
		check.eq(Params[n].value, v, n)
		check.eq(Params[n].src:match(check.EXE) ~= nil or Params[n].src:match("^DATA ") ~= nil, true, n .. " src")
	end
	check.eq(Params.antiChance.src:match("^DATA ") ~= nil, true)
end)
