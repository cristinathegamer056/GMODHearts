-- Anti Form in the pure core (anti task 6): his row, his own root tracks, NO_HIT frames, the Square dash, no Keyblade, missing reactions
local check = require("lib.check")
local Forms = require("kh2sora.core.forms")
local Combo = require("kh2sora.core.combo")
local AnimPick = require("kh2sora.core.animpick")
local BodyVol = require("kh2sora.core.bodyvol")
local ref = require("fixtures.anti_ref")

check.run("anti_row_has_no_blade", function()
	local d = Forms.DEFS[6]
	check.eq(Forms.hands(6), 0, "no Keyblade window is ever swept"); check.eq(d.bodyHits, "kh2sora/gen/anti_bodyvol.lua"); check.eq(d.ownMotions, true)
	for id in pairs(Forms.DEFS) do
		if id ~= 6 then check.eq(Forms.DEFS[id].bodyHits, nil); check.eq(Forms.DEFS[id].ownMotions == true, id == 5, "Final too"); check.eq(Forms.hands(id) > 0, true) end
	end
end)

check.run("anti_bodyvol_is_a_known_table", function()
	local n = 0
	for _, r in ipairs(require("kh2sora.core.genload").known_rels(Forms.DEFS)) do if r == Forms.DEFS[6].bodyHits then n = n + 1 end end
	check.eq(n, 1, "the server publishes it")
end)

check.run("anti_draw_plan", function()
	local has = function() return true end
	for _, main in ipairs({ false, "30" }) do
		local p = Forms.draw_plan(6, true, nil, has, main or nil)
		check.eq(p.form, "anti"); check.eq(p.body, true)
		for _, k in ipairs({ "kb_r", "kb_l", "set_r", "set_l", "why" }) do check.eq(p[k], nil, k) end
	end
	local p = Forms.draw_plan(6, false, nil, has)
	check.eq(p.body, false); check.eq(p.why, "nomodel")
end)

check.run("anti_square_row_and_motion", function()
	Combo.set_data(ref, 6)
	local e = Combo.entry(Forms.DEFS[6].square, 6)
	check.eq(string.lower(e.name), "a322"); check.eq(e.air or false, false)
	check.eq(Combo.motion_info("a322", 7, 6).nohit, true); check.eq(Combo.motion_info("a322", 8, 6).nohit, false)
	check.eq(Combo.motion_info("a304", 11, 6).nohit, false); check.eq(Combo.motion_info("a304", 91, 6).nohit, true, "to the end")
	check.eq(Combo.motion_info("a300", 20, 6).nohit, false)
	check.eq(Combo.motion_info("nothing", 0, 6).nohit, false)
end)

check.run("anti_reaction_fallback", function()
	local own = { flinch_f = true, flinch_b = true, blow_f = true }
	local has = function(n) return own[n] == true end
	check.eq(AnimPick.alias("blow_f_large", has), "flinch_f"); check.eq(AnimPick.alias("airflinch_b", has), "flinch_f")
	check.eq(AnimPick.alias("flinch_b", has), "flinch_b"); check.eq(AnimPick.alias("blow_f", has), "blow_f")
	check.eq(AnimPick.alias("a399", has), "a399", "a swing is no reaction")
	check.eq(AnimPick.alias("blow_f", function() return false end), "blow_f", "nothing to fall back to")
end)

check.run("bodyvol_two_sets", function()
	local atk = { [1] = { power = 10 } }
	local function set(r) return { motion = { m = { win = { { 2, 5, 1, 9 } } } }, shape = { [9] = { { row = 0, shape = 3, bone = 16384, pos = { 0, 0, 0 }, ph = 50, r = r, h = r } } } } end
	BodyVol.set_data(set(10), atk); BodyVol.set_data(set(20), atk, "anti")
	local pos = { x = 0, y = 0, z = 0 }
	check.eq(BodyVol.step("m", 1, 3, pos, 0)[1].r, 10); check.eq(BodyVol.step("m", 1, 3, pos, 0, "anti")[1].r, 20)
	check.eq(#BodyVol.step("m", 1, 3, pos, 0, "other"), 0, "no data: no shape, never base Sora's")
	check.eq(BodyVol.has("m"), true); check.eq(BodyVol.has("m", "anti"), true); check.eq(BodyVol.has("m", "other"), false)
	BodyVol.set_data(nil, atk, "anti"); check.eq(BodyVol.has("m", "anti"), false); check.eq(BodyVol.has("m"), true)
	BodyVol.set_data(ref.bodyvol, ref.atkp, "anti")
	local seen = {}
	for _, s in ipairs(BodyVol.step("a332", 0, 164, pos, 0, "anti")) do seen[s.win.atkp] = (seen[s.win.atkp] or 0) + 1 end
	check.eq(seen[455], nil, "Power 0: the deflect row never hits"); check.eq(seen[454], nil); check.eq(seen[553], 132); check.eq(seen[554], 7)
end)
