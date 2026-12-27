-- Tests for core/spells.lua (magic task 6): the spell objects of Fire / Blizzard / Thunder / Cure. Rows: tests/fixtures/magic_ref.lua.
local check = require("lib.check")
local Spells = require("kh2sora.core.spells")
local Magic = require("kh2sora.core.magic")
local SpellDraw = require("kh2sora.core.spelldraw")
local Rehit = require("kh2sora.core.rehit")
local Damage = require("kh2sora.core.damage")
local ref = require("fixtures.magic_ref")
local cref = require("fixtures.combat_ref")

local function run(name, fn)
	check.run(name, function()
		Magic.set_data(ref)
		local ok, err = pcall(fn)
		Magic.set_data(nil)
		if not ok then error(err, 0) end
	end)
end

local O = { x = 0, y = 0, z = 0 }
local function V(x, y, z) return { x = x, y = y, z = z } end

-- play an object to its end, `step` GFR at a time, one still target list -> hits { id, g, sub power }
local function play(o, ctx, targets, step, from)
	local books, out, vols = {}, {}, {}
	for _ = 1, 400 do
		for _, v in ipairs(Spells.step(o, step or 2, ctx)) do
			vols[#vols + 1] = v
			for _, t in ipairs(Spells.hits({ v }, targets or {})) do
				local tg = t.target
				if v.g >= (tg.from or 0) then
					books[tg.id] = books[tg.id] or Rehit.new()
					local n = Rehit.can(books[tg.id], "k" .. v.key, v.g)
					if n then
						local row = Rehit.row(Magic.data().atkp[v.atkp], n, v.tier)
						Rehit.land(books[tg.id], "k" .. v.key, v.g, row.interval)
						out[#out + 1] = { id = tg.id, g = v.g, power = row.power, atkp = v.atkp }
						Spells.hit_taken(o)
					end
				end
			end
		end
		if o.done then break end
	end
	return out, vols
end

local function seq(hits, k)
	local t = {}
	for i, h in ipairs(hits) do t[i] = h[k] end
	return table.concat(t, " ")
end

run("rehit_tier_row: KH2's threshold rows (EXE); today's list rows as before", function()
	local a = ref.atkp[502]
	local function p(tier, n) local r = Rehit.row(a, n, tier) return r.power .. "/" .. r.interval end
	check.eq(p(0, 0), "50/18") check.eq(p(0, 1), "50/18") check.eq(p(0, 2), "150/0") check.eq(p(0, 9), "150/0")
	check.eq(p(1, 2), "275/0", "finisher")
	check.eq(p(2, 1), "50/8") check.eq(p(2, 2), "50/10") check.eq(p(2, 3), "150/0")
	check.eq(p(4, 0), "50/8", "Switch 1: an even count") check.eq(p(4, 1), "50/10", "Switch 2: odd")
	check.eq(p(4, 2), "50/8") check.eq(p(4, 3), "50/10") check.eq(p(4, 4), "175/0")
	check.eq(Rehit.row(a, 0, 7), nil, "no such tier")
	check.eq(Rehit.row(cref.atkp[909], 1), cref.atkp[909].subs[2], "a swing's list")
end)

run("fire_volume_tiers", function()
	for lv, want in ipairs({ { 200, 80 }, { 220, 130 }, { 240, 180 } }) do
		local o = Spells.spawn("fire", lv, false, { pos = O, yaw = 0 })
		local _, vols = play(o, { owner_pos = V(1, 2, 3) })
		check.eq(vols[1].r, want[1]) check.eq(vols[1].h, want[2])
		check.eq(vols[1].tier, lv * 2 - 2) check.eq(vols[1].atkp, 502)
		check.eq(#vols, 42, "the file's 44 is 42 at 60 steps a second") check.eq(vols[42].g, 41)
		check.eq(o.done, true) check.eq(o.why, "done")
	end
end)

-- EXE: only a time of exactly 44 is changed; the forms' 52 (Master) and 56 (a finisher of Wisdom / Final) stay
run("fire_time_other_rows", function()
	local row = Magic.row("fire", 1, false)
	local was = row[3]
	local ok, err = pcall(function()
		for _, t in ipairs({ 52, 56 }) do
			row[3] = t
			local o = Spells.spawn("fire", 1, false, { pos = O, yaw = 0 })
			local _, vols = play(o, { owner_pos = O })
			check.eq(#vols, t); check.eq(SpellDraw.life("fire", row), t)
		end
	end)
	row[3] = was
	if not ok then error(err, 0) end
	check.eq(was, 44, "the build keeps the file's number"); check.eq(SpellDraw.life("fire", row), 42)
end)

-- DATA FIRE_n.mag: the attack sits where element 2 (5 in the air) is: that far over his root
run("fire_height", function()
	for _, air in ipairs({ false, true }) do
		for lv, up in ipairs(air and { 116.2, 115.89, 95.74 } or { 92.88, 86.33, 72 }) do
			local o = Spells.spawn("fire", lv, lv == 1, { pos = O, yaw = 0, air = air })
			local v = Spells.step(o, 2, { owner_pos = V(1, 50, 2) })
			check.near(v[2].c.y, 50 + up, 1e-9); check.eq(v[2].c.x, 1); check.eq(o.pos.y, 50, "he himself")
		end
	end
end)

-- DATA BLIZZARD_n.mag: the shard starts at the Keyblade's tip as it is at the cast frame, and flies level along his facing
run("blizzard_point", function()
	local p = Spells.blizzard_point(V(10, 5, 20), 0, "m059")
	check.near(p.x, 9.9, 1e-6, "+x of his frame is his left = -x of the world at yaw 0"); check.near(p.y, 107.9, 1e-6); check.near(p.z, 136.3, 1e-6)
	p = Spells.blizzard_point(O, math.pi / 2, "m061")
	check.near(p.x, 166.2, 1e-6, "ahead"); check.near(p.y, 144.4, 1e-6); check.near(p.z, -3.7, 1e-6)
	check.near(Spells.blizzard_point(O, 0, "m060").y, 94.5, 1e-6)
	check.near(Spells.blizzard_point(O, 0, nil).y, 102.9, 1e-6, "no motion: the ground one")
	local a, b
	p = Spells.blizzard_point(O, 0, "m059", function(x, y) a, b = x, y return true end)
	check.eq(a.z, 0); check.near(b.z, 116.3, 1e-6)
	check.eq(p.x, 0); check.eq(p.z, 0, "a wall between him and the tip: it starts at him, so it cannot pass"); check.near(p.y, 102.9, 1e-6)
end)

run("fire_interval: 0 / 18 / 36; Lv2 0 / 18 / 26 / 36; Lv3 0 / 8 / 18 / 26 / 36", function()
	local t = { { id = 1, pos = V(100, 50, 0), r = 20, h = 50 } }
	for _, step in ipairs({ 1, 2, 3 }) do
		for lv, want in ipairs({ { "0 18 36", "50 50 150" }, { "0 18 26 36", "50 50 50 150" }, { "0 8 18 26 36", "50 50 50 50 175" } }) do
			local h = play(Spells.spawn("fire", lv, false, { pos = O, yaw = 0 }), { owner_pos = O }, t, step)
			check.eq(seq(h, "g"), want[1], "lv " .. lv) check.eq(seq(h, "power"), want[2], "lv " .. lv)
		end
	end
	t[1].from = 10
	local h = play(Spells.spawn("fire", 1, false, { pos = O, yaw = 0 }), { owner_pos = O }, t)
	check.eq(seq(h, "g"), "10 28", "entered late: the last wave never comes")
end)

run("fire_follows_owner / owner_gone", function()
	local o = Spells.spawn("fire", 1, false, { pos = O, yaw = 0 })
	check.eq(Spells.step(o, 2, { owner_pos = V(10, 0, 0) })[1].c.x, 10)
	check.eq(Spells.step(o, 2, { owner_pos = V(30, 5, 0) })[2].c.x, 30)
	check.eq(#Spells.step(o, 2, {}), 0)
	check.eq(o.done, true) check.eq(o.why, "owner")
	check.eq(#Spells.step(o, 2, { owner_pos = O }), 0, "done stays done")
end)

run("fire_finisher_last_wave", function()
	local h = play(Spells.spawn("fire", 1, true, { pos = O, yaw = 0 }), { owner_pos = O }, { { id = 1, pos = V(0, 50, 100), r = 20, h = 50 } })
	check.eq(seq(h, "power"), "50 50 275")
end)

run("bliz_path", function()
	local o = Spells.spawn("blizzard", 1, false, { pos = V(0, 100, 0), yaw = math.pi / 2 })
	local _, vols = play(o, {})
	check.eq(#vols, 30, "18 GFR of flight + the 12 GFR fade, which still moves and hits")
	check.near(vols[1].c.x, 0, 1e-9) check.near(vols[2].c.x, 40, 1e-9) check.near(vols[30].c.x, 1160, 1e-6)
	check.near(vols[30].c.z, 0, 1e-6) check.eq(vols[30].c.y, 100)
	check.eq(vols[1].r, 80) check.eq(vols[1].h, 80)
	_, vols = play(Spells.spawn("blizzard", 3, false, { pos = O, yaw = 0 }), {}, nil, 1)
	check.eq(#vols, 26) check.near(vols[2].c.z, 100, 1e-9)
end)

-- DATA BLIZZARD_n.mag script: its end-on-hit test also needs a flag that base Sora's shot does not set (Wisdom's finisher and
-- Master's shots do): base Blizzard flies through and hits everyone on the line once
run("bliz_pierces", function()
	local t = { { id = 1, pos = V(0, 0, 200), r = 20, h = 50 }, { id = 2, pos = V(0, 0, 600), r = 20, h = 50 },
		{ id = 3, pos = V(300, 0, 600), r = 20, h = 50 } }
	local o = Spells.spawn("blizzard", 1, false, { pos = O, yaw = 0 })
	local h = play(o, {}, t)
	check.eq(seq(h, "id"), "1 2", "each on the line, once")
	check.eq(h[1].power, 250)
	check.eq(o.why, "done")
	o = Spells.spawn("blizzard", 1, false, { pos = O, yaw = 0 })
	o.pierce = false
	h = play(o, {}, t, 1)
	check.eq(seq(h, "id"), "1", "a shot that ends on its first hit (stage 2)") check.eq(o.why, "hit")
end)

run("bliz_wall_ends", function()
	local o = Spells.spawn("blizzard", 1, false, { pos = O, yaw = 0 })
	local _, vols = play(o, { wall = function(a, b) return b.z > 100 end })
	check.eq(o.why, "wall") check.eq(#vols, 3, "0, 40, 80; the step to 120 meets the wall")
end)

run("bliz_no_homing", function()
	local a, b = Spells.spawn("blizzard", 1, true, { pos = O, yaw = 1 }), Spells.spawn("blizzard", 1, true, { pos = O, yaw = 1, target = V(500, 0, -500) })
	local _, va = play(a, {})
	local _, vb = play(b, {})
	for i = 1, #va do check.eq(va[i].c.x, vb[i].c.x) end
end)

run("thunder_point", function()
	local asked
	local function ground(y) return function(p, up) asked = { p.x, p.y, p.z, up } return y end end
	local p, air = Spells.thunder_point(V(0, 10, 0), math.pi / 2, nil, 1, ground(10))
	check.near(asked[1], 300, 1e-9, "300 cm ahead") check.eq(asked[2], 90, "80 up (KH2's y is down)") check.eq(asked[4], 330)
	check.eq(p.y, 10, "on the ground") check.eq(air, false)
	p, air = Spells.thunder_point(O, 0, V(5, 100, 7), 1, ground(0))
	check.eq(asked[4], 100) check.eq(p.y, 0) check.eq(p.x, 5) check.eq(air, false, "100 cm up: border 150")
	p, air = Spells.thunder_point(O, 0, V(5, 200, 7), 1, ground(0))
	check.eq(p.y, 200, "over the border: at the target") check.eq(air, true)
	p, air = Spells.thunder_point(O, 0, V(5, 170, 7), 3, ground(0))
	check.eq(air, false, "Lv3: border 180")
	p, air = Spells.thunder_point(O, 0, V(5, 100, 7), 1, ground(nil))
	check.eq(p.y, 100) check.eq(air, true, "no ground below")
end)

-- DATA THUNDER_n.mag: the effect, 6 GFR with NO attack, then the burst and the column together for 10 GFR; they are one attack
-- (trap_attack_dup keeps its serial, EXE): a target takes one of them
run("thunder_burst_and_column", function()
	local o = Spells.spawn("thunder", 1, false, { pos = V(0, 0, 0), yaw = 0, air = false })
	local _, vols = play(o, {}, nil, 1)
	check.eq(#vols, 20)
	check.eq(vols[1].g, 6) check.eq(vols[20].g, 15)
	check.eq(vols[1].atkp, 250) check.eq(vols[1].r, 170) check.eq(vols[1].h, 170) check.eq(vols[1].c.y, 0)
	check.eq(vols[2].atkp, 249) check.eq(vols[2].r, 30) check.eq(vols[2].h, 340) check.eq(vols[2].c.y, 340)
	local h = play(Spells.spawn("thunder", 1, false, { pos = O, yaw = 0 }), {}, { { id = 1, pos = V(10, 50, 0), r = 20, h = 50 } })
	check.eq(seq(h, "g"), "6", "one hit") check.eq(seq(h, "atkp"), "250")
	h = play(Spells.spawn("thunder", 1, false, { pos = O, yaw = 0 }), {}, { { id = 1, pos = V(10, 400, 0), r = 20, h = 50 } })
	check.eq(seq(h, "atkp"), "249", "high over the bolt: the column")
	h = play(Spells.spawn("thunder", 2, true, { pos = O, yaw = 0, air = true }), {}, { { id = 1, pos = V(10, 50, 0), r = 20, h = 50 } })
	check.eq(seq(h, "atkp"), "251") check.eq(h[1].power, 450)
end)

run("cure_heal", function()
	for lv, want in ipairs({ 28, 35, 42 }) do check.eq(Spells.heal(lv, Damage.sora_mag()), want) end
	local o = Spells.spawn("cure", 1, true, { pos = O, yaw = 0 })
	check.eq(#Spells.step(o, 2, {}), 0) check.eq(o.done, true)
end)

run("cure: a friend's amount in KH2 is half of his own, but the same in Master and Final (DATA atkp 709)", function()
	for lv, want in ipairs({ 14, 18, 21 }) do check.eq(Spells.heal(lv, Damage.sora_mag(), nil, true), want) end
	local D, old = Magic.data(), nil
	old = D.atkp[708]
	D.atkp[708] = { { sub = 5120, power = 3000 }, { sub = 2560, power = 800 } }
	check.eq(Spells.heal(1, 10, 4, true), Spells.heal(1, 10, 4)) check.eq(Spells.heal(1, 10, 2, true), 40)
	D.atkp[708] = old
end)

run("cure: his health after it", function()
	check.eq(Spells.cured(5, 60, 28), 33) check.eq(Spells.cured(50, 60, 28), 60) check.eq(Spells.cured(75, 60, 28), 75, "never down")
	check.eq(Spells.cured(5, 600), 600, "no amount: full") check.eq(Spells.cured(700, 600), 700) check.eq(Spells.cured(5, 60, 0.4), 5) check.eq(Spells.cured(5, 0), 5, "no maximum known")
end)

run("cure: who is in reach: level, under the row's range, the height does not count (DATA CURE_n.mag)", function()
	for lv, r in ipairs({ 280, 600, 1200 }) do
		local row = Magic.row("cure", lv, false)
		check.eq(Spells.cure_reaches(row, V(10, 0, 0), V(10, 5000, r - 1)), true) check.eq(Spells.cure_reaches(row, V(10, 0, 0), V(10, 0, r)), false)
		check.eq(Spells.cure_reaches(row, O, V(r * 0.8, 0, r * 0.8)), false, "a circle")
	end
end)

run("ellipsoid hits", function()
	local v = { shape = "ellip", c = O, r = 200, h = 80, atkp = 502, tier = 0, g = 0, key = 1 }
	local function hit(x, y, r, h) return #Spells.hits({ v }, { { id = 1, pos = V(x, y, 0), r = r, h = h } }) == 1 end
	check.eq(hit(219, 0, 20, 10), true) check.eq(hit(221, 0, 20, 10), false)
	check.eq(hit(0, 89, 20, 10), true) check.eq(hit(0, 91, 20, 10), false)
	check.eq(hit(180, 75, 10, 5), false, "the corner of a cylinder is outside")
	local out = Spells.hits({ v, v }, { { id = "a", pos = O, r = 1, h = 1 } })
	check.eq(#out, 2, "one per volume") check.eq(out[1].target.id, "a") check.eq(out[1].vol, v) check.eq(out[1].ball, nil)
	-- a boss: the balls on his bones, not his box; two round shapes meet by the sum of their radii and of their half heights (EXE)
	local function balls(...) return Spells.hits({ v }, { { pos = O, r = 500, h = 500, balls = { ... } } })[1] end
	check.eq(balls({ pos = V(226, 0, 0), r = 25 }), nil) check.eq(balls({ pos = V(224, 0, 0), r = 25 }).ball, 1)
	check.eq(balls({ pos = V(0, 106, 0), r = 25 }), nil)
	check.eq(balls({ pos = V(0, 106, 0), r = 25, tall = 30 }).ball, 1, "an upright ellipsoid") check.eq(balls({ pos = V(0, 112, 0), r = 25, tall = 30 }), nil)
	check.eq(balls({ pos = V(0, 106, 0), r = 25 }, { pos = V(0, 104, 0), r = 25 }, { pos = O, r = 25 }).ball, 2, "the first in order")
end)

run("deterministic", function()
	for _, kind in ipairs({ "fire", "blizzard", "thunder" }) do
		local function list(step)
			local _, v = play(Spells.spawn(kind, 2, true, { pos = V(1, 2, 3), yaw = 0.7 }), { owner_pos = V(4, 5, 6) }, nil, step)
			local t = {}
			for i, x in ipairs(v) do t[i] = table.concat({ x.g, x.c.x, x.c.y, x.c.z, x.r, x.h }, ",") end
			return table.concat(t, ";")
		end
		check.eq(list(2), list(2)) check.eq(list(2), list(5), kind .. ": the step size does not matter")
	end
end)

run("no data: no object", function()
	check.eq(Spells.spawn("magnet", 1, false, { pos = O, yaw = 0 }), nil)
	Magic.set_data(nil)
	check.eq(Spells.spawn("fire", 1, false, { pos = O, yaw = 0 }), nil)
end)

-- magic task 8
local function shot(kind, lv, group)
	local o = Spells.spawn(kind, lv, false, { pos = O, yaw = 0 })
	o.group = group
	return o
end

run("take: one target's hits, timers and rows", function()
	local o, st = shot("fire", 1, "1:1"), {}
	local got = {}
	for g = 0, 41 do
		local v = Spells.step(o, 1, { owner_pos = O })[1]
		local row, n = Spells.take(o, "npc", st, v, 1000 + g, false)
		if row then got[#got + 1] = g .. "/" .. n .. "/" .. row.power end
	end
	check.eq(table.concat(got, " "), "0/0/50 18/1/50 36/2/150")
end)

run("take: two casters on one target", function()
	local a, b = shot("fire", 1, "1:1"), shot("fire", 1, "2:1")
	a.serial, b.serial = 1, 1 -- each caster counts his own
	local npc, sora = {}, {}
	local na, nb, pa, pb, resets = 0, 0, 0, 0, 0
	for g = 0, 41 do
		local va, vb = Spells.step(a, 1, { owner_pos = O })[1], Spells.step(b, 1, { owner_pos = O })[1]
		if Spells.take(a, "npc", npc, va, g, false) then na = na + 1 end
		local r, n = Spells.take(b, "npc", npc, vb, g, false)
		if r then nb = nb + 1 if n == 0 then resets = resets + 1 end end
		if Spells.take(a, "sora", sora, va, g, true) then pa = pa + 1 end
		if Spells.take(b, "sora", sora, vb, g, true) then pb = pb + 1 end
	end
	check.eq(na, 3) check.eq(nb, 3, "nobody's hits are taken away")
	check.eq(resets, 3, "the other's hit sets the count back to 0 (EXE)")
	check.eq(pa, 3, "the first one's own waves go on") check.eq(pb, 0, "a player: 30 GFR after each hit of another group")
	local c = shot("blizzard", 1, "3:1")
	check.eq(Spells.take(c, "sora", sora, Spells.step(c, 1, {})[1], 36 + 29, true), nil)
	check.eq(Spells.take(c, "sora", sora, Spells.step(c, 1, {})[1], 36 + 30, true) ~= nil, true)
end)

run("reflected: a Type 3 attack met it: the shard only", function()
	local o = shot("blizzard", 1, "a")
	Spells.step(o, 2, {})
	Spells.reflected(o)
	check.eq(o.done, true) check.eq(o.why, "reflect") check.eq(#Spells.step(o, 2, {}), 0)
	o = shot("fire", 1, "a")
	Spells.reflected(o)
	check.eq(o.done, false)
end)

run("ring_two_in_tick", function()
	local ring, seen = {}, {}
	for i = 1, 6 do
		local o = shot("fire", 1, "a")
		seen[i] = Spells.ring_put(ring, o) .. ":" .. o.serial
		check.eq(ring[Spells.ring_put({ serial = i - 1 }, {})], o)
	end
	check.eq(table.concat(seen, " "), "1:1 2:2 3:3 4:4 1:5 2:6", "the oldest slot is used again")
end)

run("pack", function()
	local o = Spells.spawn("thunder", 3, true, { pos = V(-12.5, 3, 4000.25), yaw = -1.5, air = true })
	Spells.ring_put({ serial = 41 }, o)
	local s = Spells.pack(o, 123.456)
	check.eq(#s < 150, true)
	local t = Spells.unpack(s)
	check.eq(t.serial, 42) check.eq(t.kind, "thunder") check.eq(t.lv, 3) check.eq(t.fin, true) check.eq(t.air, true)
	check.eq(t.pos.x, -12.5) check.eq(t.pos.z, 4000.25) check.eq(t.yaw, -1.5) check.near(t.t, 123.456, 1e-9) check.eq(t.stop, nil)
	o = shot("blizzard", 1, "a")
	Spells.ring_put({}, o)
	Spells.step(o, 5, {})
	Spells.reflected(o)
	t = Spells.unpack(Spells.pack(o, 1))
	check.eq(t.stop, 5) check.eq(t.pos.z, 0, "where it started, not where it is")
	for _, bad in ipairs({ "", "1 fire", "x fire 1 0 0 1 2 3 4 5 -1", "1 fire 1 0 0 1 2 3 4 5 -1 9" }) do check.eq(Spells.unpack(bad), nil, bad) end
	check.eq(Spells.unpack(nil), nil)
end)

run("flammable_list", function()
	for _, m in ipairs({ "wood", "Wood_Crate", "wood_plank", "wood_furniture", "paper", "cardboard" }) do check.eq(Spells.flammable(m), true, m) end
	for _, m in ipairs({ "metal", "watermelon", "" }) do check.eq(Spells.flammable(m), false, m) end
	check.eq(Spells.flammable(nil), false)
end)
