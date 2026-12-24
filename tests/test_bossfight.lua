-- The boss fight's group rules (core/bossfight.lua): who fights, targets, the shared karma meter, the sheet's HP,
-- the end states. Spec our notes section 2 (project decision 4-8).
-- Tables here are made up (no KH2 data).
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BossObj = require("kh2sora.core.bossobj")
local BossFight = require("kh2sora.core.bossfight")

local peek = BdxVM.peek
local EPS = 1e-6

-- a made-up enmp row (HP 1000, part HP 0) and level row (HP 100 %)
local function tables()
	local hp = {}
	for i = 1, 32 do hp[i] = 0 end
	hp[1] = 1000
	return {
		enmp = { [213] = { level = 0, hp = hp, w44 = 0, w46 = 0, elem = { 100, 100, 100, 100, 100, 100, 100 } } },
		lv = { [49] = { 100, 10, 20, 30, 40 } },
	}
end

-- fighters on the x axis at the given distances from the boss (at 0, 0, 0)
local function setup(ids, dist, opts)
	opts = opts or {}
	local o = BossObj.new({})
	local pos = {}
	for i, id in ipairs(ids) do pos[id] = { dist[i], 0, 0 } end
	local fight = BossFight.new({
		boss = o, fighters = ids, level = 49, data = false, rng = opts.rng or 12345, tables = tables(),
		pos = function(id) local p = pos[id]; if p then return p[1], p[2], p[3] end end,
	})
	local vm = BdxVM.new(BdxVM.load(string.rep("\0", 64)), {})
	return fight, o, pos, vm
end

check.run("hp_scale 2 / 4 / 8 = 1.65 / 2.95 / 5.55", function()
	check.near(BossFight.hp_scale(1), 1, EPS, "1")
	check.near(BossFight.hp_scale(2), 1.65, EPS, "2")
	check.near(BossFight.hp_scale(4), 2.95, EPS, "4")
	check.near(BossFight.hp_scale(8), 5.55, EPS, "8")
end)

check.run("set_sheet with 4 fighters gives max HP x 2.95 once", function()
	local fight, o, _, vm = setup({ 1, 2, 3, 4 }, { 100, 200, 300, 400 })
	local a = BossFight.set_sheet(fight, vm, 213)
	check.eq(peek(vm, a), 2950, "cur HP")
	check.eq(peek(vm, a + 4), 2950, "max HP")
	check.eq(o.sheet_addr, a, "the boss's sheet")
	BossFight.set_sheet(fight, vm, 213) -- the script sets it again: rebuilt, not scaled twice
	check.eq(peek(vm, a + 4), 2950, "still x 2.95")
	BossFight.out(fight, 4, "left") -- HP is set once: a fighter leaving does not lower it
	BossFight.set_sheet(fight, vm, 213)
	check.eq(peek(vm, a + 4), 2950, "players counted when the ring formed")
	check.eq(peek(vm, a + 12), 0, "part row 1 (HP 0) stays 0")
end)

check.run("fighter gone is never a target", function()
	local fight, o, pos = setup({ 1, 2, 3 }, { 100, 500, 900 })
	check.eq(BossFight.pick_target(fight, 1), 1, "nearest first")
	BossFight.hit_boss(fight, 1, 0, 0)
	BossFight.out(fight, 1, "left")
	for now = 2, 200 do
		local t = BossFight.pick_target(fight, now)
		check.eq(t ~= 1, true, "left player never picked")
		check.eq(t ~= nil, true, "someone else")
	end
	-- dead, model change, and an entity gone before `out` reached us (no position)
	BossFight.out(fight, 2, "dead")
	check.eq(BossFight.pick_target(fight, 300), 3, "only 3 left")
	pos[3] = nil
	check.eq(BossFight.pick_target(fight, 301), nil, "no position: not a target")
	pos[3] = { 900, 0, 0 }
	BossFight.out(fight, 3, "model")
	check.eq(BossFight.pick_target(fight, 302), nil, "all out: nobody")
	check.eq(BossFight.player(fight), 0, "sysobj_player answers no handle")
	check.eq(BossFight.is_in(fight, 3), false, "out of the set")
end)

check.run("the break-out target who left is dropped", function()
	local fight, o = setup({ 1, 2 }, { 100, 500 })
	BossFight.hit_boss(fight, 2, 0, 200)
	check.eq(BossFight.revenge_check(fight), true, "karma over the limit")
	o.act = "revenge"
	check.eq(BossFight.pick_target(fight, 1), 2, "turns on 2")
	BossFight.out(fight, 2, "left")
	check.eq(BossFight.pick_target(fight, 2), 1, "2 gone: the nearest one")
end)

check.run("break-out goes to the one hitting him", function()
	local fight, o = setup({ 1, 2, 3 }, { 100, 500, 900 })
	BossFight.hit_boss(fight, 1, 10, 30)
	BossFight.hit_boss(fight, 3, 10, 80)
	check.eq(BossFight.revenge_check(fight), true, "110 >= 100")
	o.act = "revenge" -- the act table's "revenge" act runs (KH2 starts it at the motion trigger)
	for now = 1, 50 do check.eq(BossFight.pick_target(fight, now), 3, "the one hitting him, not the nearest") end
	o.act = "idle"
	local near = 0
	for now = 51, 250 do
		BossFight.repick(fight) -- one attack each
		if BossFight.pick_target(fight, now) == 1 then near = near + 1 end
	end
	check.eq(near > 100, true, "after the break-out: mostly the nearest again")
end)

check.run("two fighters fill one karma meter", function()
	local fight = setup({ 1, 2 }, { 100, 500 })
	fight.karma_limit = 85 -- Data Roxas asks trap_enemy_set_karma_limit 85.0 (DATA B_EX390.bdx)
	BossFight.hit_boss(fight, 1, 5, 40)
	check.eq(BossFight.revenge_check(fight), false, "40 < 85")
	BossFight.hit_boss(fight, 2, 5, 50)
	check.near(fight.karma, 90, EPS, "one shared meter")
	check.eq(BossFight.revenge_check(fight), true, "90 >= 85")
	check.eq(fight.breakout_by, 2, "the last hitter")
end)

check.run("karma drains one per frame while an act runs", function()
	local fight, o = setup({ 1 }, { 100 })
	BossFight.hit_boss(fight, 1, 0, 10)
	BossFight.tick(fight, 1)
	check.near(fight.karma, 10, EPS, "no act: kept")
	o.act = "idle"
	for _ = 1, 4 do BossFight.tick(fight, 1) end
	check.near(fight.karma, 6, EPS, "4 frames")
	for _ = 1, 10 do BossFight.tick(fight, 1) end
	check.near(fight.karma, 0, EPS, "not below 0")
end)

check.run("pick: mostly the nearest, sometimes the last hitter (counted per re-pick)", function()
	local fight = setup({ 1, 2 }, { 100, 500 }, { rng = 99 })
	BossFight.hit_boss(fight, 2, 1, 0)
	local n2 = 0
	for i = 1, 2000 do
		BossFight.repick(fight) -- a boundary: attack_new / target_search
		if BossFight.pick_target(fight, 1) == 2 then n2 = n2 + 1 end
	end
	check.eq(fight.rolls, 2000, "one roll per re-pick")
	check.eq(n2 > 350 and n2 < 650, true, "about 25 % the last hitter (" .. n2 .. ")")
end)

check.run("the pick stays the same across frames within one act", function()
	local fight, o, pos = setup({ 1, 2, 3 }, { 100, 500, 900 }, { rng = 7 })
	BossFight.hit_boss(fight, 3, 1, 0)
	o.act_th = {} -- an act runs
	local first = BossFight.pick_target(fight, 1)
	check.eq(fight.rolls, 1, "rolled once")
	pos[2] = { 10, 0, 0 } -- someone else walks closer: no switch mid-act
	for now = 2, 300 do check.eq(BossFight.pick_target(fight, now), first, "held at frame " .. now) end
	check.eq(BossFight.player(fight), BossFight.handle(fight, first), "sysobj_player holds it too")
	check.eq(fight.rolls, 1, "no dice between boundaries")
	o.act_th = {} -- the next act starts: a re-pick
	local second = BossFight.pick_target(fight, 301)
	check.eq(fight.rolls, 2, "rolled at the act start")
	check.eq(second == 2 or second == 3, true, "the new nearest (2) or the last hitter (3)")
	BossFight.out(fight, second, "dead") -- gone: re-picked at once, inside the act
	local third = BossFight.pick_target(fight, 302)
	check.eq(third ~= second and third ~= nil, true, "another one at once")
end)

check.run("all fighters out -> state lost", function()
	local fight = setup({ 1, 2, 3 }, { 100, 200, 300 })
	check.eq(BossFight.state(fight), "on")
	BossFight.out(fight, 1, "dead")
	BossFight.out(fight, 2, "ring")
	check.eq(BossFight.state(fight), "on", "one left")
	BossFight.out(fight, 3, "left")
	check.eq(BossFight.state(fight), "lost")
end)

check.run("HP 0 -> state won", function()
	local fight, _, _, vm = setup({ 1, 2 }, { 100, 200 })
	local a = BossFight.set_sheet(fight, vm, 213)
	BossFight.hit_boss(fight, 1, 1000, 0)
	check.eq(peek(vm, a), 650, "1650 - 1000")
	check.eq(BossFight.state(fight), "on")
	BossFight.hit_boss(fight, 2, 5000, 0)
	check.eq(peek(vm, a), 0, "not below 0")
	check.eq(BossFight.state(fight), "won")
	check.eq(fight.finisher, 2, "The End goes to the finishing hit (rule 8)")
	BossFight.out(fight, 1, "dead"); BossFight.out(fight, 2, "dead")
	check.eq(BossFight.state(fight), "won", "won stays won")
end)

-- D-BOSS-60: KH2's boss class starts with pattern bit 10 (EXE); under it only an attack whose atkp row has Flags bit 0x20 may
-- take the last HP (EXE), any other leaves 1 (EXE)
check.run("D-BOSS-60: a hit that may not beat him leaves 1 HP, from high HP too and however many there are; anybody's finisher ends it", function()
	local fight, o, _, vm = setup({ 1, 2, 3, 4 }, { 100, 200, 300, 400 })
	local a = BossFight.set_sheet(fight, vm, 213)
	local ok, spared = BossFight.hit_boss(fight, 1, 900, 5, false)
	check.eq(ok, true); check.eq(spared, false, "not the last HP: as ever"); check.eq(peek(vm, a), 2050)
	ok, spared = BossFight.hit_boss(fight, 2, 99999, 5, false)
	check.eq(ok, true, "the hit counts"); check.eq(spared, true); check.eq(peek(vm, a), 1, "1 HP, not 0")
	check.eq(BossFight.state(fight), "on"); check.eq(fight.finisher, nil)
	for id = 1, 4 do for _ = 1, 3 do BossFight.hit_boss(fight, id, 50, 5, false) end end -- all in one frame
	check.eq(peek(vm, a), 1); check.eq(BossFight.state(fight), "on"); check.near(fight.karma, 70, EPS, "his break-out meter goes on")
	BossFight.hit_boss(fight, 1, 0, 0, true); check.eq(peek(vm, a), 1, "a finisher he is immune to: nothing")
	ok, spared = BossFight.hit_boss(fight, 3, 7, 5, true)
	check.eq(spared, false); check.eq(peek(vm, a), 0); check.eq(BossFight.state(fight), "won"); check.eq(fight.finisher, 3)
	check.eq(BossFight.hit_boss(fight, 1, 5, 0, false), false, "over")
	check.eq(o.patterns, BossObj.BOSS_PATTERNS)
end)

check.run("D-BOSS-60: exactly his last HP is the last HP; one less is not; a finisher needs no low HP", function()
	local fight, _, _, vm = setup({ 1 }, { 100 })
	local a = BossFight.set_sheet(fight, vm, 213)
	BossFight.hit_boss(fight, 1, 999, 0, false); check.eq(peek(vm, a), 1)
	BdxVM.poke(vm, a, 40); BossFight.hit_boss(fight, 1, 40, 0, false); check.eq(peek(vm, a), 1)
	BdxVM.poke(vm, a, 40); BossFight.hit_boss(fight, 1, 39, 0, false); check.eq(peek(vm, a), 1)
	BdxVM.poke(vm, a, 40); BossFight.hit_boss(fight, 1, 38, 0, false); check.eq(peek(vm, a), 2)
	BdxVM.poke(vm, a, 1000); BossFight.hit_boss(fight, 1, 1000, 0, true); check.eq(peek(vm, a), 0); check.eq(BossFight.state(fight), "won")
end)

check.run("D-BOSS-60: the bit is his pattern 10: his script or a motion takes it away and any hit beats him; pattern 9 = nothing does", function()
	local function one(set, kills)
		local fight, o, _, vm = setup({ 1 }, { 100 })
		local a = BossFight.set_sheet(fight, vm, 213)
		set(o); BossFight.hit_boss(fight, 1, 5000, 0, kills)
		return peek(vm, a)
	end
	check.eq(one(function() end, false), 1); check.eq(one(function() end, true), 0)
	check.eq(one(function() end, nil), 0, "a hit without a row of KH2's (a debug hit, a build without the flags): not held back")
	check.eq(one(function(o) o.patterns = 0 end, false), 0, "obj_pattern_disable(10)")
	check.eq(one(function(o) o.d18 = 1024 end, false), 0, "range 37 [10]")
	check.eq(one(function(o) o.patterns, o.d14 = 0, 1024 end, false), 1, "range 36 [10]")
	check.eq(one(function(o) o.patterns = o.patterns + 512 end, true), 1, "pattern 9 (EXE): not even a finisher")
end)

check.run("no late join: a fighter added after start is refused", function()
	local fight = setup({ 1 }, { 500 })
	local ok, why = BossFight.join(fight, 7)
	check.eq(ok, false, "refused")
	check.eq(why, "late")
	check.eq(BossFight.is_in(fight, 7), false)
	check.eq(BossFight.hit_boss(fight, 7, 10, 10), false, "an outsider's hit does nothing")
	check.near(fight.karma, 0, EPS, "karma untouched")
	check.eq(BossFight.pick_target(fight, 1), 1, "never a target")
end)

check.run("out is final: no way back in", function()
	local fight = setup({ 1, 2 }, { 100, 200 })
	BossFight.out(fight, 1, "dead")
	check.eq(BossFight.join(fight, 1), false, "refused")
	check.eq(BossFight.is_in(fight, 1), false)
end)

check.run("sysobj_player is the fight's current pick", function()
	local fight = setup({ 4, 5 }, { 900, 100 })
	check.eq(BossFight.player(fight), BossFight.handle(fight, 5), "the nearest one's handle")
	check.eq(BossFight.id_of(fight, BossFight.handle(fight, 4)), 4, "handle back to id")
end)


check.run("task 10 fix 3: peek8 reads back the sheet's element bytes", function()
	local BdxVM = require("kh2sora.core.bdxvm")
	local vm = { mem = {}, prog = { code = "" } }
	local a = 0x1000
	for i = 0, 6 do BossFight.poke8(vm, a + 0x1A8 + i, ({ 100, 25, 25, 25, 25, 25, 100 })[i + 1]) end
	check.eq(BossFight.peek8(vm, a + 0x1A8), 100)
	check.eq(BossFight.peek8(vm, a + 0x1A9), 25)
	check.eq(BossFight.peek8(vm, a + 0x1AB), 25)
	check.eq(BossFight.peek8(vm, a + 0x1AE), 100)
	check.eq(BdxVM ~= nil, true)
end)

-- the floor and the cap of what a hit on him counts (sheet +0x1A4 / +0x1A0, EXE: enmp words x max HP / 10000), from KH2's
-- max HP, not from the one our rule 6 makes for many players
check.run("bounds: 9 to 27 out of 3400 HP, the same with 1, 4 and 8 fighters; none without the words", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local ids, dist = {}, {}
		for i = 1, n do ids[i], dist[i] = i, 100 * i end
		local fight, _, _, vm = setup(ids, dist)
		check.eq(BossFight.bounds(fight), nil, "no sheet yet")
		local e = fight.tables.enmp[213]
		e.hp[1], e.w44, e.w46 = 1878, 79, 26
		fight.tables.lv[49][1] = 181
		local said = ""; fight.log = function(l) said = l end
		local a = BossFight.set_sheet(fight, vm, 213)
		check.eq(peek(vm, a + 4), math.floor(3400 * BossFight.hp_scale(n) + 0.5)); check.eq(said:find("HP " .. peek(vm, a + 4) .. " ", 1, true) ~= nil, true, said)
		local lo, hi = BossFight.bounds(fight)
		check.eq(lo, 9, n .. " fighters"); check.eq(hi, 27, n .. " fighters")
		e.w44, e.w46 = nil, nil
		BossFight.set_sheet(fight, vm, 213)
		lo, hi = BossFight.bounds(fight); check.eq(lo, nil, "a gen without them"); check.eq(hi, nil)
	end
end)
