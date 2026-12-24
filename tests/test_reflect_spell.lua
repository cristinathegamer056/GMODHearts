-- Tests for Reflect, the spell (magic 2 task 3): the reflect object of core/spells.lua. (Sora's own Guard "Reflect": test_guard.lua.)
local check = require("lib.check")
local Spells = require("kh2sora.core.spells")
local Magic = require("kh2sora.core.magic")
local Guard = require("kh2sora.core.guard")
local Params = require("kh2sora.core.params")
local ref = require("fixtures.magic2_ref")

local function run(name, fn)
	check.run(name, function()
		Magic.set_data(ref)
		local ok, err = pcall(fn)
		Magic.set_data(nil)
		if not ok then error(err, 0) end
	end)
end
local O = { x = 0, y = 0, z = 0 }
local BULLET, CLUB, BLAST, BURN, FALL = Guard.DMG.BULLET, Guard.DMG.CLUB, Guard.DMG.BLAST, Guard.DMG.BURN, Guard.DMG.FALL
local function new(lv, fin) return Spells.spawn("reflect", lv or 1, fin, { pos = O, yaw = 0 }) end
local function hit(o, src, tick, typ) return Spells.reflect_take(o, { type = typ or BULLET, has_source = src ~= nil, src_id = src }, tick) end
local function play(o, ctx)
	local vols = {}
	for _ = 1, 300 do
		for _, v in ipairs(Spells.step(o, 2, ctx or { owner_pos = O })) do vols[#vols + 1] = v end
		if o.done then break end
	end
	return vols
end

run("test_reflect_bursts: the count picks the tier", function()
	for _, w in ipairs({ { 0, 0 }, { 1, 1 }, { 4, 1 }, { 5, 2 }, { 9, 2 }, { 10, 3 }, { 40, 3 } }) do
		check.eq(Spells.reflect_tier(w[1]), w[2], w[1] .. " blocked")
		local o = new()
		for i = 1, w[1] do check.eq(hit(o, i, i), "block") end
		check.eq(o.count, w[1])
		local vols = play(o)
		check.eq(o.burst, w[2]) check.eq(o.done, true) check.eq(o.why, "done")
		check.eq(o.gfr, w[2] == 0 and 55 or 89, w[1] .. " blocked: the end")
		check.eq(#vols, w[2] == 0 and 0 or 34)
	end
end)

run("test_reflect_bursts: sizes and times of both hits (the plan's table)", function()
	local R = { { 240, 320, 380 }, { 300, 360, 410 }, { 380, 400, 440 } }
	local H, A1, A2 = { 150, 180, 220 }, { 574, 576, 578 }, { 667, 668, 669 }
	for b, n in ipairs({ 1, 5, 10 }) do
		for lv = 1, 3 do
			for _, fin in ipairs({ false, true }) do
				local o = new(lv, fin)
				for i = 1, n do hit(o, i, 1) end
				local v = play(o)
				check.eq(v[1].g, 55) check.eq(v[28].g, 82) check.eq(v[29].g, 83) check.eq(v[34].g, 88)
				for i = 1, 28 do check.eq(v[i].atkp, A1[b]) check.eq(v[i].r, R[b][lv]) check.eq(v[i].h, H[b]) end
				for i = 29, 34 do check.eq(v[i].atkp, A2[b]) check.eq(v[i].r, R[b][lv] + 20) check.eq(v[i].h, H[b] + 20) end
				check.eq(v[1].tier, lv * 2 - 2, "the finisher uses the level's normal rows")
			end
		end
	end
end)

run("the hits of a burst on one target: the first repeats by its row, the second comes once; a player is immune to it", function()
	local function hits(lv, player)
		local o, st, out = new(lv), {}, {}
		o.group = "1:1"
		hit(o, 1, 1)
		for _ = 1, 100 do
			for _, v in ipairs(Spells.step(o, 2, { owner_pos = O })) do
				local row = Spells.take(o, 7, st, v, 1000 + v.g, player)
				if row then out[#out + 1] = v.g .. "/" .. row.power end
			end
		end
		return table.concat(out, " ")
	end
	check.eq(hits(1, false), "55/50 65/50 75/50 83/550")
	check.eq(hits(3, false), "55/50 61/50 67/50 73/50 79/50 83/550")
	check.eq(hits(1, true), "55/50 65/50 75/50", "30 GFR after a hit: no hit of another attack (EXE)")
end)

run("test_reflect_count_pellets", function()
	local o = new()
	for _ = 1, 8 do check.eq(hit(o, "a", 100), "block") end
	check.eq(o.count, 1, "one blast of one shooter")
	hit(o, "b", 100) check.eq(o.count, 2)
	hit(o, "a", 101) check.eq(o.count, 3)
	hit(o, "c", 101, CLUB) check.eq(o.count, 4, "melee too")
end)

run("test_reflect_void", function()
	local o = new()
	for _, t in ipairs({ BLAST, BURN, FALL }) do check.eq(hit(o, "a", 1, t), "void") end
	check.eq(hit(o, nil, 1), "void", "no source")
	check.eq(o.count, 0)
end)

run("test_reflect_recast", function()
	local a = new()
	for i = 1, 3 do hit(a, i, i) end
	Spells.step(a, 40, { owner_pos = O })
	local b = new()
	Spells.reflect_recast(a, b)
	check.eq(a.done, true) check.eq(a.why, "recast") check.eq(a.burst, nil) check.eq(hit(a, 9, 50), "pass")
	check.eq(b.count, 3)
	hit(b, 8, 60) hit(b, 9, 60)
	Spells.step(b, 54, { owner_pos = O })
	check.eq(b.barrier, true, "its own 55 GFR")
	play(b)
	check.eq(b.burst, 2, "3 + 2 blocked")
	local c = new()
	Spells.reflect_recast(b, c)
	check.eq(c.count, 0, "the old one is over: nothing to take")
	local d = new()
	hit(d, 1, 1)
	Spells.step(d, 60, { owner_pos = O })
	Spells.reflect_recast(d, c)
	check.eq(d.done, false, "a burst that runs goes on") check.eq(c.count, 0)
end)

run("test_reflect_owner_gone / late", function()
	local o = new()
	hit(o, 1, 1)
	Spells.step(o, 20, { owner_pos = O })
	check.eq(#Spells.step(o, 100, {}), 0) check.eq(o.why, "owner") check.eq(o.burst, nil) check.eq(hit(o, 2, 2), "pass")
	o = new()
	hit(o, 1, 1)
	Spells.step(o, 56, { owner_pos = O })
	check.eq(hit(o, 2, 2), "pass", "GFR 56") check.eq(o.count, 1)
	o = new()
	Spells.step(o, 55, { owner_pos = O })
	check.eq(hit(o, 2, 2), "pass", "GFR 55, before the next step")
end)

run("where a burst is: Sora's place when each of its two hits starts, at the element's height", function()
	local o = new()
	hit(o, 1, 1)
	local x, at = 0, {}
	for _ = 1, 89 do
		x = x + 1
		for _, v in ipairs(Spells.step(o, 1, { owner_pos = { x = x, y = 5, z = 0 } })) do at[v.g] = v.c end
	end
	check.eq(at[55].x, 56) check.eq(at[82].x, 56) check.eq(at[83].x, 84) check.eq(at[88].x, 84)
	check.eq(at[55].y, 5 + Params.reflectUp.value[1])
end)

run("pack / unpack: the count and the tier travel in the same string", function()
	local o = new(2, true)
	o.serial = 4
	local u = Spells.unpack(Spells.pack(o, 12.5))
	check.eq(u.kind, "reflect") check.eq(u.count, 0) check.eq(u.burst, nil) check.eq(u.stop, nil) check.eq(u.fin, true)
	for i = 1, 6 do hit(o, i, 1) end
	check.eq(Spells.unpack(Spells.pack(o, 12.5)).count, 6)
	Spells.step(o, 56, { owner_pos = O })
	u = Spells.unpack(Spells.pack(o, 12.5))
	check.eq(u.burst, 2) check.eq(u.t, 12.5)
	check.eq(Spells.unpack("4 reflect 2 0 0 0 0 0 0 1 -1"), nil, "half a string")
	local f = Spells.spawn("fire", 1, false, { pos = O, yaw = 0 })
	f.serial = 1
	local s = Spells.pack(f, 1)
	check.eq(select(2, s:gsub("%S+", "")), 11, "stage 1's string is unchanged") check.eq(Spells.unpack(s).count, nil)
	check.eq(Spells.unpack(s .. " 1 1"), nil)
end)

-- NW2String holds 511 characters (PUBLIC: wiki Entity:SetNW2String); a slot is one spell, so its length has a ceiling
run("pack: the longest possible slot stays far under NW2String's 511 characters", function()
	local far = -99999.99 -- (KH cm: past the edge of the biggest map)
	local o = { serial = 2 ^ 31, kind = "reflect", lv = 3, fin = true, air = true, start = { x = far, y = far, z = far }, yaw = -math.pi * 100,
		done = true, why = "owner", gfr = 99999, count = 99999, burst = 3 }
	local s = Spells.pack(o, 1e8 + 0.125) -- (a server up for three years)
	check.eq(#s <= 128, true, "length " .. #s)
	local u = Spells.unpack(s)
	check.eq(u.burst, 3) check.eq(u.count, 99999) check.eq(u.serial, 2 ^ 31) check.eq(u.pos.x, far)
	o.kind, o.count, o.burst = "blizzard", nil, nil
	check.eq(#Spells.pack(o, 1e8) <= 128, true)
end)

run("reflect_up: his barrier is there from the spell to its 55th GFR, not cut, not spent (a boss's script asks: obj_is_star)", function()
	local o = new()
	check.eq(Spells.reflect_up(o), true)
	o.gfr = Params.reflectLife.value - 1; check.eq(Spells.reflect_up(o), true); check.eq(hit(o, 1, 1), "block", "as a hit finds it")
	o.gfr = Params.reflectLife.value; check.eq(Spells.reflect_up(o), false); check.eq(hit(o, 1, 2), "pass")
	o = new(); o.barrier = false; check.eq(Spells.reflect_up(o), false)
	o = new(); o.done = true; check.eq(Spells.reflect_up(o), false)
end)
