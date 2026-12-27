-- Tests for core/combo.lua (phase 3 task 3): the KH2 combo limits, the hit-gated gate (no buffer) and the ptya pick.
-- Ref = KH2 notes 7.1 / 7.2 / 28.4 / 28.5 / 29. Data = tests/fixtures/combat_ref.lua (Ref numbers only).
local check = require("lib.check")
local Combo = require("kh2sora.core.combo")
local fixture = require("fixtures.combat_ref")

Combo.set_data(fixture)

local function ctx(t)
	t.targets = t.targets or {}
	return t
end

check.run("test_motion_info", function()
	local i = Combo.motion_info("A300", 22)
	check.eq(i.allow_combo, false); check.eq(i.free, false)
	check.eq(Combo.motion_info("A300", 23).allow_combo, true)
	-- range ends are exclusive (EXE: start <= f < end); the data holds the raw EndFrame (Ref 29 "0-12")
	check.eq(Combo.motion_info("A300", 11).turn_deg, 15)
	check.eq(Combo.motion_info("A300", 12).turn_deg, nil)
	check.eq(Combo.motion_info("A300", 48).free, true, "free once it ends (no free_from)")
	check.eq(Combo.motion_info("A304", 34).allow_finisher, false)
	check.eq(Combo.motion_info("A304", 35).allow_finisher, true)
	check.eq(Combo.motion_info("A304", 63).allow_finisher, true)
	check.eq(Combo.motion_info("A304", 64).allow_finisher, false, "raw 35..64: 64 is out (EXE)")
	check.eq(Combo.motion_info("A304", 38).no_fall_off, true)
	check.eq(Combo.motion_info("A304", 39).no_fall_off, false, "raw 0..39: 39 is out (EXE)")
	-- an end at the motion's last frame = to the end (the bake writes -1 / 0xFFFF as frames - 1)
	Combo.set_data({ motion = { x = { frames = 10, nofall = { 0, 9 }, turn = { { 2, 5, 15 } } } } })
	check.eq(Combo.motion_info("x", 9).no_fall_off, true, "end 9 = frames - 1: to the end")
	check.eq(Combo.motion_info("x", 4).turn_deg, 15)
	check.eq(Combo.motion_info("x", 5).turn_deg, nil)
	Combo.set_data(fixture)
	check.eq(Combo.motion_info("A302", 40).turn_deg, 15)
	check.eq(Combo.motion_info(nil, 0).free, true, "nothing playing = free")
	check.eq(Combo.motion_info("unknown_motion", 99).free, false, "a motion missing from the data is not free")
end)

check.run("test_untargeted_ground", function()
	local cs = Combo.new()
	local e = Combo.press(cs, ctx{ air = false, motion = nil, gfr = 0, connected = false })
	check.eq(e.name, "A300"); check.eq(e.idx, 21); check.eq(e.air, false); check.eq(cs.d74, 1)
	e = Combo.press(cs, ctx{ air = false, motion = "A300", gfr = 23, connected = true })
	check.eq(e.name, "A302", "A300 repeats -> its Sub A302"); check.eq(cs.d74, 2)
	e = Combo.press(cs, ctx{ air = false, motion = "A302", gfr = 44, connected = true })
	check.eq(e.name, "A304"); check.eq(e.finisher, true); check.eq(cs.d74, 3); check.eq(cs.d75, 1)
end)

check.run("test_untargeted_air", function()
	local cs = Combo.new()
	local e = Combo.press(cs, ctx{ air = true, gfr = 0, connected = false })
	check.eq(e.name, "A330"); check.eq(e.air, true)
	e = Combo.press(cs, ctx{ air = true, motion = "A330", gfr = 22, connected = true })
	check.eq(e.name, "A331")
	e = Combo.press(cs, ctx{ air = true, motion = "A331", gfr = 20, connected = true })
	check.eq(e.name, "A332"); check.eq(e.finisher, true)
end)

check.run("test_enemy_side", function()
	local cs = Combo.new()
	local en = { dist = 150, dy = -10, cos = 0.5, h = 80, locked = false }
	local e = Combo.press(cs, ctx{ air = false, gfr = 0, connected = false, targets = { en } })
	check.eq(e.name, "A301")
	e = Combo.press(cs, ctx{ air = false, motion = "A301", gfr = 30, connected = true, targets = { en } })
	check.eq(e.name, "A300", "A301 would repeat (Sub -1): the next marked entry")
	e = Combo.press(cs, ctx{ air = false, motion = "A300", gfr = 23, connected = true, targets = { en } })
	check.eq(e.name, "A303", "the enemy-box finisher comes before A304"); check.eq(e.finisher, true)
end)

check.run("test_enemy_ahead_is_untargeted", function()
	local cs = Combo.new()
	local en = { dist = 100, dy = -10, cos = 0.996, h = 80, locked = false }
	check.eq(Combo.press(cs, ctx{ gfr = 0, connected = false, targets = { en } }).name, "A300")
end)

check.run("test_lock_far", function()
	local cs = Combo.new()
	local lk = { dist = 250, dy = -10, cos = 1, h = 80, locked = true }
	local e = Combo.press(cs, ctx{ air = false, gfr = 0, connected = false, targets = { lk }, lock = 1 })
	check.eq(e.name, "A302"); check.eq(e.idx, 13)
end)

check.run("test_gate_whiff", function()
	local cs = Combo.new()
	Combo.press(cs, ctx{ gfr = 0, connected = false })
	local e, why = Combo.press(cs, ctx{ motion = "A300", gfr = 23, connected = false })
	check.eq(e, nil); check.eq(why, "refused"); check.eq(cs.d74, 1)
	e = Combo.press(cs, ctx{ motion = nil, gfr = 0, connected = false }) -- the motion ended: the caller passes nil
	check.eq(e.name, "A300"); check.eq(cs.d74, 1); check.eq(cs.d75, 1)
end)

check.run("test_gate_finisher_refused", function()
	local cs = { d74 = 3, d75 = 1 }
	local e, why = Combo.press(cs, ctx{ motion = "A304", gfr = 40, connected = true })
	check.eq(e, nil); check.eq(why, "refused"); check.eq(cs.d74, 3)
end)

check.run("test_gate_second_finisher_with_count_2", function()
	local Params = require("kh2sora.core.params")
	local old = Params.finisherCount.value
	Params.finisherCount.value = 2
	local cs = { d74 = 3, d75 = 1 }
	local e = Combo.press(cs, ctx{ motion = "A304", gfr = 40, connected = true })
	Params.finisherCount.value = old
	check.eq(cs.d75, 2); check.eq(cs.d74, 4)
	check.eq(e ~= nil, true)
end)

check.run("test_air_after_finisher", function()
	local cs = { d74 = 3, d75 = 1 }
	local e = Combo.press(cs, ctx{ air = true, motion = "fall", gfr = 0, connected = false })
	check.eq(e.name, "A330"); check.eq(cs.d74, 1); check.eq(cs.d75, 1)
end)

check.run("test_edge_entry", function()
	local cs = Combo.new()
	local e = Combo.press(cs, ctx{ air = false, gfr = 0, connected = false, edge_ahead = true })
	check.eq(e.name, "A330"); check.eq(e.air, true); check.eq(e.jump, 21); check.eq(cs.d74, 1)
	cs = Combo.new()
	check.eq(Combo.press(cs, ctx{ air = true, gfr = 0, connected = false, edge_ahead = true }).name, "A330")
	check.eq(Combo.press(Combo.new(), ctx{ gfr = 0, connected = false, edge_ahead = false }).name, "A300")
end)

check.run("test_jump_up_lock", function()
	local cs = { d74 = 5, d75 = 1 }
	local lk = { dist = 150, dy = -200, cos = 1, h = 80, locked = true }
	local e = Combo.press(cs, ctx{ air = false, gfr = 0, connected = false, targets = { lk }, lock = 1 })
	check.eq(e.idx, 2); check.eq(e.name, "A331"); check.eq(e.air, true)
	check.eq(e.jmax, 67); check.eq(e.distadj, 85)
	check.eq(cs.d74, 1, "a ground -> air entry restarts the count"); check.eq(cs.d75, 1)
end)

check.run("test_normal_refused_at_max_after_second_finisher", function()
	-- Ref 7.1: a normal is refused only when (d74 >= max or range 50) and d75 > 1
	local cs = { d74 = 3, d75 = 2 }
	local e = Combo.press(cs, ctx{ motion = "A300", gfr = 23, connected = true })
	check.eq(e ~= nil and e.finisher or false, true, "the finisher wins")
end)

check.run("test_land_and_jump_free_frames", function()
	local cs = Combo.new()
	local e, why = Combo.press(cs, ctx{ motion = "land", gfr = 11, connected = false })
	check.eq(e, nil); check.eq(why, "refused")
	check.eq(Combo.press(cs, ctx{ motion = "land", gfr = 12, connected = false }).name, "A300")
	cs = Combo.new()
	check.eq(Combo.press(cs, ctx{ air = true, motion = "jump", gfr = 7, connected = false }), nil)
	check.eq(Combo.press(cs, ctx{ air = true, motion = "jump", gfr = 8, connected = false }).name, "A330")
	check.eq(Combo.press(Combo.new(), ctx{ motion = "roll", gfr = 35, connected = false }), nil)
	check.eq(Combo.press(Combo.new(), ctx{ motion = "roll", gfr = 36, connected = false }).name, "A300")
end)

check.run("test_lock_plus_enemy_cos_from_lock", function()
	-- the pick dir points at the lock: an enemy's cos is measured from it. Enemy at cos 0.5 (inside A301's cone) next to a
	-- lock 250 cm away: both A301 (idx 15) and the lock's A302 (idx 13) are marked; table order picks A302
	local cs = Combo.new()
	local lk = { dist = 250, dy = -10, cos = 1, h = 80, locked = true }
	local en = { dist = 100, dy = -10, cos = 0.5, h = 80, locked = false }
	check.eq(Combo.press(cs, ctx{ gfr = 0, connected = false, targets = { lk, en }, lock = 1 }).name, "A302")
	-- same enemy, lock out of range (400 cm: no Type 1 row): the enemy cos 0.5 gives A301; with cos 0.99 (outside the cone) A300
	cs = Combo.new()
	lk.dist = 400
	check.eq(Combo.press(cs, ctx{ gfr = 0, connected = false, targets = { lk, en }, lock = 1 }).name, "A301")
	cs = Combo.new()
	en.cos = 0.99
	check.eq(Combo.press(cs, ctx{ gfr = 0, connected = false, targets = { lk, en }, lock = 1 }).name, "A300")
end)

-- ---------------------------------------------------------------- aircombo1 task 2: ctx.limits (core/abil.lua) + Combo Master
local Abil = require("kh2sora.core.abil")
local function L(t) return Abil.limits(t) end

check.run("acp1_air_chain", function()
	-- Air Combo Plus x1: air max 4 (EXE): A330 A331 A330 A332
	local lim = L{ aircomboplus = 1 }
	local cs = Combo.new()
	local e = Combo.press(cs, ctx{ air = true, motion = nil, gfr = 0, connected = true, limits = lim })
	check.eq(e.name, "A330"); check.eq(cs.d74, 1)
	e = Combo.press(cs, ctx{ air = true, motion = "A330", gfr = 22, connected = true, limits = lim })
	check.eq(e.name, "A331"); check.eq(cs.d74, 2)
	e = Combo.press(cs, ctx{ air = true, motion = "A331", gfr = 20, connected = true, limits = lim })
	check.eq(e.name, "A330", "d74 3 < max 4: no finisher yet"); check.eq(cs.d74, 3)
	e = Combo.press(cs, ctx{ air = true, motion = "A330", gfr = 22, connected = true, limits = lim })
	check.eq(e.name, "A332"); check.eq(e.finisher, true); check.eq(cs.d74, 4)
end)

check.run("neg1_air", function()
	local lim = L{ negativecombo = 1 }
	local cs = Combo.new()
	check.eq(Combo.press(cs, ctx{ air = true, gfr = 0, connected = true, limits = lim }).name, "A330")
	local e = Combo.press(cs, ctx{ air = true, motion = "A330", gfr = 22, connected = true, limits = lim })
	check.eq(e.name, "A332"); check.eq(e.finisher, true); check.eq(cs.d74, 2)
end)

check.run("neg1_ground", function()
	local lim = L{ negativecombo = 1 }
	local cs = Combo.new()
	check.eq(Combo.press(cs, ctx{ air = false, gfr = 0, connected = true, limits = lim }).name, "A300")
	local e = Combo.press(cs, ctx{ air = false, motion = "A300", gfr = 23, connected = true, limits = lim })
	check.eq(e.name, "A304"); check.eq(e.finisher, true); check.eq(cs.d74, 2)
end)

check.run("neg2_first_is_finisher", function()
	-- Review Focus 1: max 1 / 0 -> the first press is the finisher (d74 1 >= max), never nil
	for _, n in ipairs({ 2, 3 }) do
		local lim = L{ negativecombo = n }
		local e = Combo.press(Combo.new(), ctx{ air = true, gfr = 0, connected = false, limits = lim })
		check.eq(e ~= nil, true, "air neg " .. n)
		check.eq(e.name, "A332", "air neg " .. n); check.eq(e.finisher, true)
		e = Combo.press(Combo.new(), ctx{ air = false, gfr = 0, connected = false, limits = lim })
		check.eq(e ~= nil, true, "ground neg " .. n)
		check.eq(e.name, "A304", "ground neg " .. n); check.eq(e.finisher, true)
	end
end)

check.run("finplus_air", function()
	-- Finishing Plus x1: finishers 2. A332's range 50 is raw 21..50, run 21 <= gfr < 50 (EXE, our notes
	-- row 18): a second finisher there -> A332 repeats -> its Sub 7 = A333
	local lim = L{ finishingplus = 1 }
	local function at(gfr, connected, l)
		local cs = { d74 = 3, d75 = 1 }
		local e, why = Combo.press(cs, ctx{ air = true, motion = "A332", gfr = gfr, connected = connected, limits = l })
		return e, why, cs
	end
	local e, why = at(20, true, lim)
	check.eq(e, nil); check.eq(why, "refused")
	local cs
	e, why, cs = at(21, true, lim)
	check.eq(e.name, "A333"); check.eq(e.finisher, true); check.eq(why, "sub")
	check.eq(cs.d75, 2); check.eq(cs.d74, 4)
	check.eq(at(49, true, lim).name, "A333")
	for _, g in ipairs({ 50, 51 }) do
		e, why = at(g, true, lim)
		check.eq(e, nil, "gfr " .. g); check.eq(why, "refused")
	end
	e, why = at(30, false, lim)
	check.eq(e, nil, "unconnected"); check.eq(why, "refused")
	e, why = at(30, true, nil)
	check.eq(e, nil, "no limits: finisherCount 1"); check.eq(why, "refused")
end)

check.run("finplus_ground", function()
	local cs = { d74 = 3, d75 = 1 }
	local e = Combo.press(cs, ctx{ air = false, motion = "A304", gfr = 40, connected = true, limits = L{ finishingplus = 1 } })
	check.eq(e.name, "A303", "A304 repeats -> its Sub 2 = A303"); check.eq(e.finisher, true)
	check.eq(cs.d74, 4); check.eq(cs.d75, 2)
end)

check.run("combomaster", function()
	-- Combo Master: cont = connected OR status +0x1e4 bit 13 (EXE)
	local lim = L{ combomaster = 1 }
	local cs = Combo.new()
	Combo.press(cs, ctx{ air = true, gfr = 0, connected = false, limits = lim })
	local e = Combo.press(cs, ctx{ air = true, motion = "A330", gfr = 22, connected = false, limits = lim })
	check.eq(e.name, "A331"); check.eq(cs.d74, 2)
	cs = Combo.new()
	Combo.press(cs, ctx{ air = false, gfr = 0, connected = false, limits = lim })
	e = Combo.press(cs, ctx{ air = false, motion = "A300", gfr = 23, connected = false, limits = lim })
	check.eq(e.name, "A302"); check.eq(cs.d74, 2)
	-- without limits: the same presses are refused (today's gate)
	cs = Combo.new()
	Combo.press(cs, ctx{ air = true, gfr = 0, connected = false })
	local why
	e, why = Combo.press(cs, ctx{ air = true, motion = "A330", gfr = 22, connected = false })
	check.eq(e, nil); check.eq(why, "refused")
	cs = Combo.new()
	Combo.press(cs, ctx{ air = false, gfr = 0, connected = false })
	e, why = Combo.press(cs, ctx{ air = false, motion = "A300", gfr = 23, connected = false })
	check.eq(e, nil); check.eq(why, "refused")
end)

check.run("snap_info", function()
	check.eq(Combo.motion_info("A332", 0).snap, 360)
	check.eq(Combo.motion_info("A330", 0).snap, nil)
end)

-- ---------------------------------------------------------------- aircombo2 task 2: the ptya ability gate (ctx.stats)
-- ctx.stats = Abil.limits(set).stats = { [stat] = true }; a row is eligible by Ability == 0 or ctx.stats[Ability]
-- (EXE, status +0x5c0 -> +0x1d0). Fixture rows 0 / 1 / 22 / 24 / 27 / 28 (DATA 00battle ptya, NOT Ref).
local function S(t) return Abil.limits(t).stats end
local function LK(dist, dy) return { dist = dist, dy = dy, cos = 1, h = 0, locked = true } end
local function gpress(lk, stats, limits)
	local cs = Combo.new()
	local e = Combo.press(cs, ctx{ air = false, gfr = 0, connected = false, targets = { lk }, lock = 1, stats = stats,
		limits = limits })
	return e, cs
end

check.run("gate_off_by_default", function()
	local e = gpress(LK(150, -200), nil)
	check.eq(e.idx, 2); check.eq(e.name, "A331")
	e = gpress(LK(150, -200), {})
	check.eq(e.idx, 2, "empty stats"); check.eq(e.name, "A331")
end)

check.run("sweep_wins", function()
	local e, cs = gpress(LK(150, -200), S{ aerialsweep = 1 })
	check.eq(e.idx, 0); check.eq(e.name, "A340"); check.eq(e.air, true)
	check.eq(cs.d74, 1); check.eq(cs.d75, 1)
	-- outside -435 < dy <= -110 (A331 idx 2 has the same box): neither
	for _, dy in ipairs({ -100, -440 }) do
		e = gpress(LK(150, dy), S{ aerialsweep = 1 })
		check.eq(e.idx ~= 0 and e.idx ~= 2, true, "dy " .. dy .. " got idx " .. e.idx)
	end
end)

check.run("dive_far", function()
	local e = gpress(LK(400, -200), S{ aerialsweep = 1, aerialdive = 1 })
	check.eq(e.idx, 1); check.eq(e.name, "A345"); check.eq(e.air, true)
	e = gpress(LK(150, -200), S{ aerialdive = 1 })
	check.eq(e.idx, 1, "no Sweep: Dive takes 0..260 too")
	e = gpress(LK(660, -200), S{ aerialsweep = 1, aerialdive = 1 })
	check.eq(e.idx ~= 1, true, "660: past Dive's far 650")
end)

check.run("spiral_first_air", function()
	for _, dy in ipairs({ -300, 300 }) do
		local e = Combo.press(Combo.new(), ctx{ air = true, gfr = 0, connected = false, targets = { LK(500, dy) }, lock = 1,
			stats = S{ aerialspiral = 1 } })
		check.eq(e.idx, 27, "dy " .. dy); check.eq(e.name, "A341"); check.eq(e.air, true)
	end
	local function t2(dist, cos)
		return Combo.press(Combo.new(), ctx{ air = true, gfr = 0, connected = false,
			targets = { { dist = dist, dy = 0, cos = cos, h = 0, locked = false } }, stats = S{ aerialspiral = 1 } })
	end
	local e = t2(400, 0.97)
	check.eq(e.idx, 28); check.eq(e.name, "A341")
	for _, c in ipairs({ { 400, 0.96 }, { 290, 0.97 }, { 660, 0.97 } }) do
		e = t2(c[1], c[2])
		check.eq(e.name, "A330", c[1] .. " / " .. c[2])
	end
end)

-- an air chain: the first press fresh, then a press at each motion's ALLOW_COMBO frame
local FROM = { A330 = 22, A331 = 20, A341 = 30 }
local function air_chain(n, stats, limits, connected)
	local cs, seq, e = Combo.new(), {}, nil
	for k = 1, n do
		local motion = e and e.name or nil
		e = Combo.press(cs, ctx{ air = true, motion = motion, gfr = motion and FROM[motion] or 0, connected = connected,
			targets = { LK(500, 0) }, lock = 1, stats = stats, limits = limits })
		if not e then
			seq[#seq + 1] = "nil"
			break
		end
		seq[#seq + 1] = e.name
	end
	return table.concat(seq, " "), cs, e
end

check.run("spiral_chain_base", function()
	local seq, cs, e = air_chain(3, S{ aerialspiral = 1 }, nil, true)
	check.eq(seq, "A341 A330 A332")
	check.eq(e.finisher, true); check.eq(cs.d74, 3)
end)

check.run("spiral_chain_plus", function()
	local seq, cs, e = air_chain(4, S{ aerialspiral = 1 }, L{ aircomboplus = 1 }, true)
	check.eq(seq, "A341 A330 A341 A332")
	check.eq(e.finisher, true); check.eq(cs.d74, 4)
	seq, cs, e = air_chain(2, S{ aerialspiral = 1 }, L{ negativecombo = 1 }, true)
	check.eq(seq, "A341 A332")
	check.eq(e.finisher, true); check.eq(cs.d74, 2)
end)

local SIDE = function() return { dist = 180, dy = 0, cos = 0.5, h = 0, locked = false } end

check.run("finish_replaces_a332", function()
	local function fin(targets, stats)
		local cs = { d74 = 2, d75 = 1 }
		local e = Combo.press(cs, ctx{ air = true, motion = "A331", gfr = 20, connected = true, targets = targets,
			stats = stats })
		return e, cs
	end
	local e, cs = fin({}, S{ aerialfinish = 1 })
	check.eq(e.idx, 24); check.eq(e.name, "A343"); check.eq(e.finisher, true); check.eq(cs.d74, 3)
	e = fin({ SIDE() }, S{ aerialfinish = 1 })
	check.eq(e.idx, 23); check.eq(e.name, "A333")
	-- Magnet Burst idx 22 (stat 179) is never picked: its stat is no DEF's, even with every air ability on
	local all = S{ aerialsweep = 1, aerialspiral = 1, aerialfinish = 1, aerialdive = 1 }
	check.eq(all[179], nil)
	e = fin({ SIDE() }, all)
	check.eq(e.idx, 23)
	e = fin({ { dist = 400, dy = 0, cos = 0.5, h = 0, locked = false } }, all)
	check.eq(e.idx, 24, "a target only in Magnet Burst's box: Aerial Finish")
end)

check.run("finplus_after_finish", function()
	local st, lim = S{ aerialfinish = 1 }, L{ finishingplus = 1 }
	local function at(motion, gfr, targets)
		local cs = { d74 = 3, d75 = 1 }
		local e, why = Combo.press(cs, ctx{ air = true, motion = motion, gfr = gfr, connected = true, targets = targets,
			stats = st, limits = lim })
		return e, why, cs
	end
	local e, why = at("A343", 88, {})
	check.eq(e, nil, "88"); check.eq(why, "refused")
	local cs
	e, why, cs = at("A343", 89, {})
	check.eq(e.name, "A332", "89 no side target: A343 repeats, Sub -1 -> the next mark"); check.eq(e.finisher, true)
	check.eq(cs.d74, 4); check.eq(cs.d75, 2)
	check.eq(at("A343", 89, { SIDE() }).name, "A333")
	check.eq(at("A343", 107, {}).name, "A332", "107 accepted")
	e, why = at("A343", 108, {})
	check.eq(e, nil, "108: range end exclusive (EXE)"); check.eq(why, "refused")
	for _, g in ipairs({ 23, 51 }) do
		check.eq(at("A333", g, {}).name, "A343", "A333 @ " .. g)
		check.eq(at("A333", g, { SIDE() }).name, "A343", "A333 @ " .. g .. " side target (A333 repeats)")
	end
	e, why = at("A333", 52, {})
	check.eq(e, nil, "A333 @ 52"); check.eq(why, "refused")
	-- after that second finisher (d75 2): every press refused until Fall
	e, why, cs = at("A333", 23, {})
	check.eq(e.name, "A343"); check.eq(cs.d75, 2)
	for g = 0, 115 do
		local e2, why2 = Combo.press(cs, ctx{ air = true, motion = "A343", gfr = g, connected = true, targets = {},
			stats = st, limits = lim })
		check.eq(e2, nil, "A343 @ " .. g); check.eq(why2, "refused")
	end
	e = Combo.press(cs, ctx{ air = true, motion = "fall", gfr = 0, connected = false, targets = {}, stats = st, limits = lim })
	check.eq(e.name, "A330"); check.eq(cs.d74, 1); check.eq(cs.d75, 1)
end)

check.run("combomaster_runs_spiral", function()
	local seq, cs = air_chain(3, S{ aerialspiral = 1 }, L{ combomaster = 1 }, false)
	check.eq(seq, "A341 A330 A332"); check.eq(cs.d74, 3)
	seq = air_chain(2, S{ aerialspiral = 1 }, nil, false)
	check.eq(seq, "A341 nil", "no Combo Master, unconnected: refused")
end)

check.run("nograv_info", function()
	-- aircombo2 task 3: range 3 NO_GRAVITY (DATA bake: A343 16..100), start <= gfr < end (EXE)
	check.eq(Combo.motion_info("A343", 15).no_gravity, false)
	check.eq(Combo.motion_info("A343", 16).no_gravity, true)
	check.eq(Combo.motion_info("A343", 99).no_gravity, true)
	check.eq(Combo.motion_info("A343", 100).no_gravity, false)
	for g = 0, 60 do
		check.eq(Combo.motion_info("A340", g).no_gravity, false, "A340 has no range 3")
	end
end)

-- ---------------------------------------------------------------- drive task 6: a form's data (Combo.set_data(d, form))
check.run("form_data_switch", function()
	Combo.set_data(fixture)
	Combo.set_data(fixture.valor, 1)
	check.eq(Combo.has_form(1), true); check.eq(Combo.has_form(0), true); check.eq(Combo.has_form(2), false)
	-- motion ranges: Valor's A300 combo_from 38 (DATA P_EX100_BTLF.mset), base 23 (Ref 29)
	check.eq(Combo.motion_info("A300", 30, 1).allow_combo, false, "valor a300 @30")
	check.eq(Combo.motion_info("A300", 38, 1).allow_combo, true, "valor a300 @38")
	check.eq(Combo.motion_info("A300", 30).allow_combo, true, "base a300 @30 (no form)")
	check.eq(Combo.motion_info("A300", 30, 0).allow_combo, true, "base a300 @30 (form 0)")
	check.eq(Combo.motion_info("A300", 48, 1).free, false, "valor a300 is 64 GFR")
	check.eq(Combo.motion_info("A300", 30, 2).allow_combo, true, "no data for form 2: base")
	-- the pick: an untargeted free press, form 1 -> Valor's row 6 (Id 5, A300); form 0 -> the base row 21
	local e = Combo.press(Combo.new(), ctx{ air = false, gfr = 0, form = 1 })
	check.eq(e.idx, 6); check.eq(e.name, "A300"); check.eq(e.slot, 604)
	e = Combo.press(Combo.new(), ctx{ air = false, gfr = 0, form = 0 })
	check.eq(e.idx, 21); check.eq(e.name, "A300")
	e = Combo.press(Combo.new(), ctx{ air = false, gfr = 0 })
	check.eq(e.idx, 21, "no ctx.form = base")
	e = Combo.press(Combo.new(), ctx{ air = false, gfr = 0, form = 2 })
	check.eq(e.idx, 21, "missing form data: base")
	-- a re-set of the base data keeps the form's
	Combo.set_data(fixture)
	check.eq(Combo.has_form(1), true)
	check.eq(Combo.motion_info("A300", 30, 1).allow_combo, false)
end)

-- R7: start a ptya row by its Id (Valor's Square = Id 11, B330, DATA 00battle ptya pointer 2)
check.run("form_entry_by_id", function()
	Combo.set_data(fixture)
	Combo.set_data(fixture.valor, 1)
	local e = Combo.entry(11, 1)
	check.eq(e.name, "A330"); check.eq(e.idx, 14); check.eq(e.id, 11)
	check.eq(e.air, true, "Jump 90 > 0: an air launch"); check.eq(e.jump, 90); check.eq(e.jmin, 90); check.eq(e.jmax, 90)
	check.eq(e.smin, 16); check.eq(e.smax, 24); check.eq(e.finisher, false)
	check.eq(Combo.entry(11, 0), nil, "the base fixture has no Id 11 row")
	check.eq(Combo.entry(99, 1), nil)
	check.eq(Combo.entry(5, 1).name, "A300")
	check.eq(Combo.entry(5).idx, 21, "no form = base")
end)

-- ---------------------------------------------------------------- master task 5: Master Form's table (ptya pointer 5)
local Forms = require("kh2sora.core.forms")
local MLIM = Forms.limits(4, {})
local function mpress(cs, t)
	t.form, t.limits, t.jumpHeight = 4, MLIM, 285
	return Combo.press(cs, ctx(t))
end

check.run("master_ground_default", function()
	Combo.set_data(fixture); Combo.set_data(fixture.master, 4)
	local e = mpress(Combo.new(), { air = false, gfr = 0 })
	check.eq(e.id, 5); check.eq(e.name, "A334", "D332 = motion 185"); check.eq(e.air, true, "every Master ground row floats")
	check.eq(e.jump, 41); check.eq(e.finisher, false); check.eq(e.slot, 740)
end)

check.run("master_ground_low_lock", function()
	-- "low" = the lock above Sora's reach box: Id 0 (flag 8: low - h), dy <= -110 - h in KH2's down axis
	local t = { dist = 100, dy = -300, cos = 1, h = 0, locked = true }
	local e = mpress(Combo.new(), { air = false, gfr = 0, targets = { t }, lock = 1 })
	check.eq(e.id, 0); check.eq(e.name, "A331", "D331 = motion 182")
end)

local function mchain(targets)
	-- presses at each swing's combo_from, connected; the first from the ground
	local cs, e, seq = Combo.new(), nil, {}
	e = mpress(cs, { air = false, gfr = 0 })
	for _ = 1, 8 do
		seq[#seq + 1] = e.name
		if e.finisher then return table.concat(seq, " "), cs, e end
		e = mpress(cs, { air = true, motion = e.name, gfr = fixture.master.motion[string.lower(e.name)].combo_from,
			connected = true, targets = targets })
	end
end

check.run("master_air_chain", function()
	-- comboAir 3 + 2 x Air Combo Plus = 5: the finisher is the 5th swing (d74 5), as base's is the 3rd
	local seq, cs, e = mchain({})
	check.eq(seq, "A334 A330 A334 A330 A332", "no enemy: Id 8 = D333"); check.eq(e.id, 8); check.eq(cs.d74, 5)
	local e2, why = mpress(cs, { air = true, motion = "A332", gfr = 90, connected = true })
	check.eq(e2, nil, "one finisher"); check.eq(why, "refused")
	seq, cs, e = mchain({ { dist = 150, dy = 0, cos = 0.5, h = 0, locked = false } })
	check.eq(seq, "A334 A330 A334 A330 A333", "an enemy in reach: Id 7 = D334, the spin"); check.eq(e.id, 7)
end)

check.run("master_no_ground_finisher", function()
	local cs = { d74 = 3, d75 = 1 }
	local e = mpress(cs, { air = false, gfr = 0 })
	check.eq(e.name, "A334"); check.eq(e.finisher, false)
	check.eq(Combo.entry(11, 4), nil, "no Square row")
	Combo.set_data(nil, 4)
end)

-- ---------------------------------------------------------------- abilities_a task 2: ground ability rows (stage A)
-- Fixture rows 4..20 (DATA bake body_sora.json ptya). Ground stats = Abil.ground_stats(Abil.limits(set).stats). Targets
-- with h = 0 and dy -50 (inside every row's Low -20 / High -110 box); lock = index 1 (its cos is taken as 1).
local function GS(t) return Abil.ground_stats(Abil.limits(t).stats) end
local GALL = function() return GS{ slapshot = 1, dodgeslash = 1, slidedash = 1, flashstep = 1 } end
local function GLK(dist) return { dist = dist, dy = -50, cos = 1, h = 0, locked = true } end
local function GT(dist, degs) return { dist = dist, dy = -50, cos = math.cos(math.rad(degs)), h = 0, locked = false } end
local function glock(dist, stats, form)
	return Combo.press(Combo.new(), ctx{ air = false, gfr = 0, connected = false, targets = { GLK(dist) }, lock = 1,
		stats = stats, form = form })
end
local function gside(targets, stats)
	return Combo.press(Combo.new(), ctx{ air = false, gfr = 0, connected = false, targets = targets, stats = stats })
end
local function gfin(targets, stats)
	local cs = { d74 = 2, d75 = 1 }
	return Combo.press(cs, ctx{ air = false, motion = "A302", gfr = 44, connected = true, targets = targets, stats = stats })
end

check.run("ga_off", function()
	Combo.set_data(fixture)
	local want = { [100] = "A300", [150] = "A300", [200] = "A302", [250] = "A302", [500] = "A300" }
	for d, name in pairs(want) do
		check.eq(glock(d, nil).name, name, "lock " .. d)
		check.eq(glock(d, {}).name, name, "lock " .. d .. " empty stats")
	end
	check.eq(gfin({}, nil).name, "A304", "finisher")
	check.eq(gside({ GT(100, 30) }, nil).name, "A301", "side 30 deg")
end)

check.run("ga_lock_rows", function()
	-- in_box: near <= dist < far (EXE), the first marked row in table order wins (EXE)
	local cases = { { 0, 16, "A311" }, { 60, 16, "A311" },
		{ 120, 17, "A318" }, -- 120 = Slapshot's far (exclusive): Flash Step row 17 (120..400)
		{ 121, 17, "A318" }, { 150, 17, "A318" },
		{ 180, 10, "A318" }, -- 180 = row 10's near (inclusive), row 10 comes before 17
		{ 181, 10, "A318" }, { 300, 10, "A318" },
		{ 400, 12, "A313" }, -- 400 = Flash Step's far (exclusive): Slide Dash row 12
		{ 401, 12, "A313" }, { 649, 12, "A313" },
		{ 650, 21, "A300" }, -- 650 = Slide Dash's far (exclusive): the default
		{ 651, 21, "A300" } }
	for _, c in ipairs(cases) do
		local e = glock(c[1], GALL())
		check.eq(e.idx, c[2], "lock " .. c[1] .. " idx"); check.eq(e.name, c[3], "lock " .. c[1] .. " name")
	end
end)

check.run("ga_lock_no_flash", function()
	local st = GS{ slapshot = 1, dodgeslash = 1, slidedash = 1 }
	local cases = { { 150, 18, "A312" }, { 200, 11, "A312" }, { 241, 12, "A313" }, { 649, 12, "A313" }, { 650, 21, "A300" } }
	for _, c in ipairs(cases) do
		local e = glock(c[1], st)
		check.eq(e.idx, c[2], "lock " .. c[1] .. " idx"); check.eq(e.name, c[3], "lock " .. c[1] .. " name")
	end
	st = GS{ slapshot = 1, dodgeslash = 1 }
	local e = glock(241, st)
	check.eq(e.idx, 13, "no slidedash 241"); check.eq(e.name, "A302")
	check.eq(glock(301, st).idx, 21, "no slidedash 301: default")
end)

check.run("ga_nolock_rows", function()
	local st = GALL()
	local e = gside({ GT(100, 45) }, st)
	check.eq(e.idx, 14, "45 deg at 100"); check.eq(e.name, "A312")
	e = gside({ GT(100, 85) }, st)
	check.eq(e.idx, 15, "85 deg at 100"); check.eq(e.name, "A301")
	e = gside({ GT(300, 10) }, st)
	check.eq(e.idx, 19, "10 deg at 300"); check.eq(e.name, "A318")
	e = gside({ GT(500, 10) }, st)
	check.eq(e.idx, 20, "10 deg at 500"); check.eq(e.name, "A313")
	e = gside({ GT(300, 20) }, st)
	check.eq(e.idx ~= 19 and e.idx ~= 20, true, "20 deg at 300: not 19 / 20 (got " .. e.idx .. ")")
	-- Vicinity Break (idx 9, stat 180) and Explosion (idx 4 / 7, stat 94) are never set by stage A
	e = gside({ GT(100, 150) }, st)
	check.eq(e.idx ~= 9, true, "behind: no Vicinity Break")
	local all = GS{ slapshot = 1, dodgeslash = 1, slidedash = 1, flashstep = 1, guardbreak = 1 }
	check.eq(all[94], nil, "no Explosion stat"); check.eq(all[180], nil, "no Vicinity stat")
	e = gfin({ GT(100, 60) }, all)
	check.eq(e.idx ~= 4 and e.idx ~= 7, true, "finisher: no Explosion")
end)

check.run("ga_finisher", function()
	local st = GS{ guardbreak = 1 }
	local e = gfin({}, st)
	check.eq(e.idx, 6, "no side target"); check.eq(e.name, "A314"); check.eq(e.finisher, true)
	e = gfin({ GT(100, 60) }, st)
	check.eq(e.idx, 5, "side target: A303 first"); check.eq(e.name, "A303")
	e = gfin({}, GS{})
	check.eq(e.name, "A304", "guardbreak 0")
end)

check.run("ga_repeat_falls_through", function()
	-- Sub -1 (EXE): a mark that repeats the playing motion is skipped, no fallback
	local cs = { d74 = 1, d75 = 1 }
	local e = Combo.press(cs, ctx{ air = false, motion = "A311", gfr = 15, connected = true, targets = { GLK(60) }, lock = 1,
		stats = GALL() })
	check.eq(e.name, "A300", "a311 playing, lock 60: the default"); check.eq(e.idx, 21)
	cs = { d74 = 1, d75 = 1 }
	e = Combo.press(cs, ctx{ air = false, motion = "A318", gfr = 30, connected = true, targets = { GLK(300) }, lock = 1,
		stats = GALL() })
	check.eq(e.idx, 12, "a318 playing, lock 300: Slide Dash"); check.eq(e.name, "A313")
end)

check.run("ga_valor_none", function()
	Combo.set_data(fixture)
	Combo.set_data(fixture.valor, 1)
	local all = GS{ slapshot = 1, dodgeslash = 1, slidedash = 1, flashstep = 1, guardbreak = 1 }
	for _, d in ipairs({ 0, 60, 150, 200, 300, 500, 650 }) do
		local a, b = glock(d, all, 1), glock(d, nil, 1)
		check.eq(a.idx, b.idx, "valor lock " .. d); check.eq(a.name, b.name, "valor lock " .. d .. " name")
	end
end)

check.run("ga_comboplus_chain", function()
	Combo.set_data(fixture)
	local function chain(lim)
		local cs, n, motion, gfr = Combo.new(), 0, nil, 0
		for _ = 1, 8 do
			local e = Combo.press(cs, ctx{ air = false, motion = motion, gfr = gfr, connected = true, limits = lim })
			if e.finisher then return n end
			n = n + 1
			motion = e.name
			gfr = Combo.motion_info(e.name, 0) and fixture.motion[string.lower(e.name)].combo_from
		end
		return -1
	end
	local base, plus = chain(Abil.limits{}), chain(Abil.limits{ comboplus = 1 })
	check.eq(base, 2, "base: two swings before the finisher")
	check.eq(plus, base + 1, "Combo Plus: one more")
end)

-- abilities_a task 3: frame trigger 21 after GFR 0 (DATA P_EX100.mset: A314 @28 = 30 deg)
check.run("lockturn_info", function()
	Combo.set_data(fixture)
	local lt = Combo.motion_info("A314", 0).lockturn
	check.eq(lt ~= nil and lt[1][1], 28, "frame"); check.eq(lt and lt[1][2], 30, "deg")
	check.eq(Combo.motion_info("A311", 0).lockturn, nil, "a311 none")
	check.eq(Combo.motion_info("A314", 50).lockturn[1][1], 28, "any gfr: the whole list")
	-- abila review: the table-free lookup Loco uses each locked attack step
	check.eq(Combo.lockturn("A314") == Combo.motion_info("A314", 0).lockturn, true, "same rows, no new table")
	check.eq(Combo.lockturn("a314")[1][2], 30, "any case")
	check.eq(Combo.lockturn("A311"), nil); check.eq(Combo.lockturn(nil), nil); check.eq(Combo.lockturn("nope"), nil)
end)

-- magic 2 task 6: Berserk Charge while MP Charge runs (EXE)
local NEXT = { A300 = 23, A302 = 44, A330 = 22, A331 = 20 }
check.run("test_combo_nofinish", function()
	for _, air in ipairs({ false, true }) do
		local cs, name = Combo.new(), nil
		for i = 1, 6 do
			local e = Combo.press(cs, ctx{ air = air, motion = name, gfr = name and NEXT[name] or 0, connected = true, nofinish = true })
			check.eq(e ~= nil and not e.finisher, true, "press " .. i); check.eq(cs.d74, i, "KH2's count goes on"); check.eq(cs.d75, i == 1 and cs.d75 or cs.d75)
			name = e.name
		end
	end
end)

check.run("test_combo_nofinish_ends", function()
	local cs, name = Combo.new(), nil
	for i = 1, 4 do
		local e = Combo.press(cs, ctx{ air = false, motion = name, gfr = name and NEXT[name] or 0, connected = true, nofinish = i < 4 or nil })
		check.eq(e.finisher and true or false, i == 4, "press " .. i)
		name = e.name
	end
end)

-- ---------------------------------------------------------------- abilities_b task 2: Explosion / Vicinity Break (ptya rows 4 / 7 / 9)
local function BS(t)
	local st = Abil.limits(t).stats
	local o = Abil.ground_stats(st)
	for id in pairs(Abil.b_stats(st)) do o[id] = true end
	return o
end
local function GTY(dist, degs, dy) -- a side target dy cm off (KH y down: above Sora = negative)
	local t = GT(dist, degs)
	t.dy = dy
	return t
end
check.run("gb_off", function()
	Combo.set_data(fixture)
	check.eq(gfin({}, nil).name, "A304"); check.eq(gfin({ GT(100, 60) }, nil).name, "A303")
	check.eq(gside({ GT(200, 180) }, nil).name, "A300", "behind at 200")
end)
check.run("ex_finisher", function()
	local st = BS{ explosion = 1 }
	local e = gfin({}, st)
	check.eq(e.idx, 7); check.eq(e.name, "A315"); check.eq(e.finisher, true); check.eq(e.slot, 664)
	for _, c in ipairs({ { 100, 4 }, { 290, 4 }, { 299.9, 4 }, { 300, 7 }, { 310, 7 } }) do -- far 300 exclusive (EXE)
		e = gfin({ GT(c[1], 60) }, st)
		check.eq(e.idx, c[2], "side 60 deg at " .. c[1]); check.eq(e.name, "A315")
	end
	check.eq(gfin({ GT(100, 10) }, st).idx, 7, "ahead (cos > 0.924) is no side target")
end)
check.run("ex_box_height", function()
	local st = BS{ explosion = 1 }
	check.eq(gfin({ GTY(100, 60, -150) }, st).idx, 4, "150 above"); check.eq(gfin({ GTY(100, 60, -170) }, st).idx, 7, "170 above")
	check.eq(gfin({ GTY(100, 60, 29) }, st).idx, 4, "29 below"); check.eq(gfin({ GTY(100, 60, 31) }, st).idx, 7, "31 below")
	check.eq(gfin({ GTY(100, 60, -150) }, {}).name, "A304", "A303's box ends at 110")
end)
check.run("ex_and_gb", function()
	local st = BS{ explosion = 1, guardbreak = 1 }
	local e = gfin({}, st)
	check.eq(e.idx, 6); check.eq(e.name, "A314", "Guard Break first with nobody at the side")
	e = gfin({ GT(100, 60) }, st)
	check.eq(e.idx, 4); check.eq(e.name, "A315")
end)
check.run("ex_repeat_falls_through", function() -- Finishing Plus: the second finisher (Sub -1, EXE)
	local lim = Abil.limits{ finishingplus = 1 }
	local function again(targets, stats)
		return Combo.press({ d74 = 3, d75 = 1 }, ctx{ air = false, motion = "A315", gfr = 60, connected = true, targets = targets,
			stats = stats, limits = lim })
	end
	local e = again({}, BS{ explosion = 1 })
	check.eq(e.idx, 8); check.eq(e.name, "A304")
	check.eq(again({}, BS{ explosion = 1, guardbreak = 1 }).name, "A314")
	check.eq(again({ GT(100, 60) }, BS{ explosion = 1 }).name, "A303", "row 4 repeats too: A303 row 5")
end)
check.run("vb_behind", function()
	local st = BS{ vicinitybreak = 1 }
	local function at(dist, d) return gside({ GT(dist, d) }, st) end
	local e = at(200, 179)
	check.eq(e.idx, 9); check.eq(e.name, "A319"); check.eq(e.finisher, false)
	check.eq(at(200, 180).name, "A300", "exactly behind: cos -1 is not above the row's -1 (EXE's open end)")
	check.eq(at(0, 179).idx, 9, "0"); check.eq(at(299.9, 179).idx, 9); check.eq(at(300, 179).name, "A300", "far 300 is out")
	check.eq(at(200, 101).idx, 9, "101 deg: cos -0.191"); check.eq(at(200, 99).name, "A300", "99 deg: cos -0.156 is out")
	check.eq(at(150, 95).idx, 15, "95 deg at 150: A301"); check.eq(at(150, 95).name, "A301")
	check.eq(at(150, 120).idx, 9, "120 deg at 150: both boxes, row 9 first")
end)
check.run("vb_lock_behind", function()
	local st = BS{ vicinitybreak = 1 }
	local function press(stats)
		return Combo.press(Combo.new(), ctx{ air = false, gfr = 0, connected = false, targets = { GLK(250), GT(200, 179) }, lock = 1,
			stats = stats })
	end
	check.eq(press(st).idx, 9, "an enemy behind the lock direction beats A302")
	check.eq(press(nil).name, "A302")
	check.eq(press(BS{ vicinitybreak = 1, flashstep = 1 }).idx, 9, "before Flash Step's row 10")
end)
check.run("vb_repeat", function()
	local function again(stats)
		return Combo.press({ d74 = 1, d75 = 1 }, ctx{ air = false, motion = "A319", gfr = 32, connected = true,
			targets = { GT(150, 120) }, stats = stats })
	end
	check.eq(again(BS{ vicinitybreak = 1 }).idx, 15, "a319 playing: row 9 is skipped, A301")
end)
check.run("gb_valor_none", function()
	Combo.set_data(fixture.valor, 1)
	local st = BS{ explosion = 1, vicinitybreak = 1 }
	for _, d in ipairs({ 0, 150, 250 }) do
		local function p(stats)
			return Combo.press(Combo.new(), ctx{ air = false, gfr = 0, connected = false, targets = { GT(d, 179) }, stats = stats, form = 1 })
		end
		check.eq(p(st).idx, p(nil).idx, "valor behind " .. d)
	end
end)

check.run("nohit_info", function() -- abilities_b task 3: range 27 NO_HIT (DATA P_EX100.mset: A315 32..64)
	Combo.set_data(fixture)
	for g, want in pairs({ [0] = false, [31] = false, [32] = true, [63] = true, [64] = false, [87] = false }) do
		check.eq(Combo.motion_info("a315", g).nohit, want, "a315 at " .. g) -- end out, as every range (EXE)
	end
	check.eq(Combo.motion_info("a300", 20).nohit, false); check.eq(Combo.motion_info("nope", 1).nohit, false)
	check.eq(Combo.motion_info(nil, 0).nohit, false)
end)

-- ---------------------------------------------------------------- abilities_c task 2: the condition moves (rows 32..36, 22 / 25)
local function CS(t) return Abil.c_stats(Abil.limits(t).stats) end
local C_ALL = { upperslash = 1, finishingleap = 1, horizontalslash = 1, counterguard = 1, retaliatingslash = 1 }
local function sq(cs, motion, gfr, st, t)
	local c = ctx{ air = false, motion = motion, gfr = gfr, connected = true, stats = CS(st) }
	for k, v in pairs(t or {}) do c[k] = v end
	return Combo.square(cs, c)
end
local function same(cs, a, b, why) check.eq(cs.d74, a, why .. ": d74"); check.eq(cs.d75, b, why .. ": d75") end
check.run("sq_upper", function()
	Combo.set_data(fixture)
	local cs = { d74 = 1, d75 = 1 }
	local e, via = sq(cs, "A300", 30, { upperslash = 1 })
	check.eq(e.name, "A310"); check.eq(e.idx, 32); check.eq(e.slot, 644); check.eq(via, "square"); check.eq(e.air, false); same(cs, 2, 1, "counted")
end)
check.run("sq_upper_at_max", function() -- EXE asks EXE besides EXE: a plain row is refused wherever a finisher is due
	local cs = { d74 = 3, d75 = 2 }
	local e, why = sq(cs, "A302", 50, { upperslash = 1 })
	check.eq(e, nil); check.eq(why, "noeligible"); same(cs, 3, 2, "lost")
	cs = { d74 = 3, d75 = 1 }
	e, why = sq(cs, "A302", 50, { upperslash = 1 }); check.eq(e, nil, "d75 1 too"); check.eq(why, "noeligible"); same(cs, 3, 1, "lost")
	cs = { d74 = 3, d75 = 1 }
	check.eq(sq(cs, "A302", 50, { upperslash = 1 }, { limits = Abil.limits{ comboplus = 1 } }).name, "A310", "Combo Plus: the 3rd swing is not the last"); same(cs, 4, 1, "counted")
	e, why = sq({ d74 = 2, d75 = 1 }, "A303", 40, { upperslash = 1 }); check.eq(e, nil, "in a finisher's window"); check.eq(why, "noeligible")
	check.eq(sq({ d74 = 3, d75 = 1 }, "A302", 50, { upperslash = 1, finishingleap = 1 }).name, "A316", "Finishing Leap is a finisher: its place")
	e, why = sq({ d74 = 3, d75 = 1 }, "A330", 30, { horizontalslash = 1 }, { air = true }); check.eq(e, nil, "Horizontal Slash the same"); check.eq(why, "noeligible")
	check.eq(sq({ d74 = 3, d75 = 1 }, "A302", 50, { upperslash = 1 }, { nofinish = true }).name, "A310", "no finishers now (Berserk Charge): no limit")
end)
check.run("sq_finleap_finisher_step", function()
	local both = { finishingleap = 1, upperslash = 1 }
	local cs = { d74 = 2, d75 = 1 }
	local e = sq(cs, "A301", 35, both)
	check.eq(e.name, "A316", "d74 2 + offset 1 >= 3"); check.eq(e.idx, 33); check.eq(e.finisher, true); same(cs, 3, 1, "counted")
	cs = { d74 = 1, d75 = 1 }
	check.eq(sq(cs, "A300", 30, both).name, "A310", "too early for the finisher: Upper Slash")
	cs = { d74 = 3, d75 = 1 }
	check.eq(sq(cs, "A303", 40, both, { limits = Abil.limits{ finishingplus = 1 } }).name, "A316", "in the finisher window"); same(cs, 4, 2, "a finisher")
	cs = { d74 = 3, d75 = 1 }
	local none, why = sq(cs, "A303", 40, both)
	check.eq(none, nil); check.eq(why, "refused", "one finisher per combo without Finishing Plus"); same(cs, 3, 1, "lost")
end)
check.run("sq_horizontal_air", function()
	local cs = { d74 = 1, d75 = 1 }
	local e = sq(cs, "A330", 30, { horizontalslash = 1 }, { air = true })
	check.eq(e.name, "A342"); check.eq(e.idx, 34); check.eq(e.air, true); check.eq(e.jump, 14); same(cs, 2, 1, "counted")
	local g, why = sq({ d74 = 1, d75 = 1 }, "A300", 30, { horizontalslash = 1 })
	check.eq(g, nil); check.eq(why, "noeligible", "not on the ground")
	g, why = sq({ d74 = 1, d75 = 1 }, "A330", 30, { upperslash = 1, finishingleap = 1 }, { air = true })
	check.eq(g, nil); check.eq(why, "noeligible", "nor the ground ones in the air")
end)
check.run("sq_connected", function()
	local cs = { d74 = 1, d75 = 1 }
	local e, why = sq(cs, "A300", 30, { upperslash = 1 }, { connected = false })
	check.eq(e, nil); check.eq(why, "refused"); same(cs, 1, 1, "lost")
	for _, st in ipairs({ { upperslash = 1 }, { finishingleap = 1 } }) do -- EXE gives EXE the hit alone; Combo Master (+0x1E4 bit 13) is asked in EXE, for Attack
		cs = { d74 = 2, d75 = 1 }
		e, why = sq(cs, "A300", 30, st, { connected = false, limits = Abil.limits{ combomaster = 1 } })
		check.eq(e, nil, "Combo Master is not asked here"); check.eq(why, "refused"); same(cs, 2, 1, "lost")
	end
end)
check.run("sq_windows", function()
	local e, why = sq({ d74 = 1, d75 = 1 }, "A300", 10, { upperslash = 1 }); check.eq(e, nil); check.eq(why, "nowindow")
	e, why = sq({ d74 = 1, d75 = 1 }, "idle", 10, { upperslash = 1 }); check.eq(e, nil); check.eq(why, "free", "Guard / roll as always")
	e, why = sq({ d74 = 1, d75 = 1 }, nil, 0, { upperslash = 1 }); check.eq(e, nil); check.eq(why, "free")
	local cs = { d74 = 1, d75 = 1 }
	e, why = sq(cs, "A300", 30, {}); check.eq(e, nil); check.eq(why, "noeligible"); same(cs, 1, 1, "lost")
end)
check.run("sq_no_motion", function() -- a build from before its motions
	local m = fixture.motion.a310; fixture.motion.a310 = nil; Combo.set_data(fixture)
	local e, why = sq({ d74 = 1, d75 = 1 }, "A300", 30, { upperslash = 1 }); check.eq(e, nil); check.eq(why, "noeligible")
	fixture.motion.a310 = m; Combo.set_data(fixture)
end)
local function cg(gfr, t)
	local cs = { d74 = 3, d75 = 2 }
	local c = ctx{ air = false, motion = "reflect", gfr = gfr, connected = false, stats = CS{ counterguard = 1 }, reflect = true }
	for k, v in pairs(t or {}) do c[k] = v end
	local e, via = Combo.press(cs, c)
	return e, via, cs
end
check.run("cg_window", function()
	local e, why = cg(39); check.eq(e, nil); check.eq(why, "refused")
	for _, g in ipairs({ 40, 69 }) do
		local via, cs
		e, via, cs = cg(g); check.eq(e.name, "A320", "GFR " .. g); check.eq(e.idx, 35); check.eq(via, "reflect"); same(cs, 1, 1, "a new combo")
	end
end)
check.run("cg_others", function()
	check.eq(cg(45, { stats = CS{} }).name, "A300", "not equipped: a normal combo")
	check.eq(cg(45, { stats = false }).name, "A300"); check.eq(cg(45, { reflect = false }).name, "A300", "the feature off")
	check.eq(cg(45, { air = true }).name, "A330", "a ground row")
	check.eq(cg(0, { motion = "idle", reflect = false }).name, "A300", "Reflect is over")
end)
check.run("ret_entry", function()
	local cs = { d74 = 3, d75 = 2 }
	local e, via = Combo.retaliate(cs, { stats = CS{ retaliatingslash = 1 } })
	check.eq(e.name, "A321"); check.eq(e.idx, 36); check.eq(e.air, true); check.eq(e.jump, 21); check.eq(e.jmax, 121); check.eq(via, "blow"); same(cs, 1, 1, "a new combo")
	cs = { d74 = 3, d75 = 2 }
	e = Combo.retaliate(cs, { stats = CS{ upperslash = 1 } }); check.eq(e, nil); same(cs, 3, 2, "untouched")
end)
check.run("c_rows_not_picked", function() -- Type 0: never by a normal press
	for _, air in ipairs({ false, true }) do
		for d74 = 1, 3 do
			for _, m in ipairs(air and { "A330", "A331" } or { "A300", "A302" }) do
				local a = Combo.press({ d74 = d74, d75 = 1 }, ctx{ air = air, motion = m, gfr = 50, connected = true, stats = CS(C_ALL), targets = { GT(100, 30) } })
				local b = Combo.press({ d74 = d74, d75 = 1 }, ctx{ air = air, motion = m, gfr = 50, connected = true, targets = { GT(100, 30) } })
				check.eq(a.idx, b.idx, m .. " " .. d74)
			end
		end
	end
end)
check.run("combo_runs", function()
	for g, want in pairs({ [21] = false, [22] = true, [35] = true, [36] = false, [40] = false, [44] = true, [71] = true }) do
		check.eq(Combo.motion_info("A321", g).allow_combo, want, "GFR " .. g)
	end
end)
check.run("mb_pick", function() -- Magnet Burst: an air finisher (rows 22 / 25), before the plain ones
	local st = CS{ magnetburst = 1 }
	local function fin(targets, lock, s) return Combo.press({ d74 = 2, d75 = 1 }, ctx{ air = true, motion = "A331", gfr = 30, connected = true, targets = targets, lock = lock, stats = s }) end
	local e = fin({ GT(100, 60) }, nil, st); check.eq(e.name, "A346", "someone at his side"); check.eq(e.idx, 22); check.eq(e.finisher, true); check.eq(e.slot, 788)
	check.eq(fin({ GT(100, 10) }, nil, st).name, "A332", "only straight ahead: the plain one")
	check.eq(fin({ GLK(400) }, 1, st).idx, 25, "his lock-on target far ahead"); check.eq(fin({ GLK(200) }, 1, st).name, "A332", "near: the plain one")
	check.eq(fin({ GT(100, 60) }, nil, nil).name ~= "A346", true, "not equipped")
end)
