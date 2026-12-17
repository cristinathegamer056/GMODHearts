-- Tests for Magnet (magic 2 task 2): core/magnet.lua and the magnet object of core/spells.lua.
local check = require("lib.check")
local Magnet = require("kh2sora.core.magnet")
local Spells = require("kh2sora.core.spells")
local Magic = require("kh2sora.core.magic")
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
local function V(x, y, z) return { x = x, y = y, z = z } end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

run("test_magnet_volume: full size from the shot to the end of the pull, then none", function()
	for lv, w in ipairs({ { 167, 183, 250 }, { 190, 206, 500 }, { 213, 229, 800 } }) do
		local o = Spells.spawn("magnet", lv, false, { pos = V(0, 180, 0), yaw = 0 })
		for g = 0, w[2] - 1 do
			check.eq(o.done, false, "lv " .. lv .. " gfr " .. g)
			local vols = Spells.step(o, 1, {})
			check.eq(#vols, g < w[1] and 1 or 0, "lv " .. lv .. " gfr " .. g)
			check.eq(o.pull, g < w[1], "pull, lv " .. lv .. " gfr " .. g)
			if vols[1] then
				check.eq(vols[1].r, w[3]) check.eq(vols[1].h, w[3], "a sphere") check.eq(vols[1].atkp, 658)
				check.eq(vols[1].tier, lv * 2 - 2) check.eq(vols[1].c.y, 180)
			end
		end
		check.eq(o.done, true) check.eq(o.why, "done")
	end
end)

run("magnet: one hit per target, in steps of 2 GFR too", function()
	local o = Spells.spawn("magnet", 1, false, { pos = V(0, 180, 0), yaw = 0 })
	local st, hits, pulled = {}, 0, 0
	for _ = 1, 200 do
		for _, v in ipairs(Spells.step(o, 2, {})) do
			pulled = pulled + 1
			local row = Spells.take(o, 1, st, v, v.g, false)
			if row then
				hits = hits + 1
				check.eq(row.power, 100) check.eq(row.react, 5)
			end
		end
	end
	check.eq(hits, 1) check.eq(pulled, 167)
end)

run("magnet_scale: the effect grows after the lead, stays, shrinks", function()
	local SpellDraw = require("kh2sora.core.spelldraw")
	local function s(g) return SpellDraw.scale(nil, Spells.Magic.row("magnet", 1, false), g) end
	check.eq(s(0), 0) check.eq(s(15), 0) check.near(s(16), 0, 1e-9) check.near(s(24), 0.5, 1e-9) check.near(s(32), 1, 1e-9)
	check.near(s(166), 1, 1e-9) check.near(s(175), 0.5 * (1 + math.sin((0.5 - 0.5) * math.pi)), 1e-9) check.near(s(183), 0, 1e-9)
	check.near(s(400), 0, 1e-9)
end)

run("test_magnet_centre", function()
	local function floor(y) return function(p, up) check.eq(up, 180) return y end end
	check.eq(Spells.magnet_point(V(0, 0, 0), 0, false, V(50, 10, 60), 1, floor(0)).y, 180, "a target over the floor")
	check.eq(Spells.magnet_point(V(0, 0, 0), 0, false, V(50, 10, 60), 1, floor(0)).x, 50)
	check.eq(Spells.magnet_point(V(0, 0, 0), 0, false, V(50, 50, 60), 1, floor(nil)).y, 50, "no floor")
	check.eq(Spells.magnet_point(V(0, 0, 0), 0, false, V(50, 500, 60), 1, floor(0)).y, 500, "the floor is farther than the height: the target itself")
	check.eq(Spells.magnet_point(V(7, 0, 9), 0, false, nil, 1, floor(0)).y, Params.magnetFrom.value[1][2], "no target: the raised Keyblade's tip, 180 does not reach the floor")
	check.eq(Spells.magnet_point(V(7, 0, 9), 0, false, nil, 2, function() return 0 end).y, 270, "level 2: it does")
	check.eq(Spells.magnet_point(V(7, 0, 9), 0, false, nil, 1, floor(0)).z, 9 + Params.magnetFrom.value[1][3])
	check.near(Spells.magnet_point(V(7, 0, 9), math.pi / 2, false, nil, 1, floor(0)).x, 7 + Params.magnetFrom.value[1][3], 1e-9, "along his facing")
	check.eq(Spells.magnet_point(V(7, 1000, 9), 0, true, nil, 1, floor(0)).y, 1000 + Params.magnetFrom.value[2][2], "in the air: the effect's own point")
end)

run("test_magnet_pullable", function()
	local function p(t) return Magnet.pullable(t) end
	check.eq(p({ kind = "npc", walks = true, size = 72 }), "pull", "zombie")
	check.eq(p({ kind = "npc", walks = true, size = 80 }), "pull") check.eq(p({ kind = "npc", walks = true, size = 80.1 }), "hit")
	check.eq(p({ kind = "npc", walks = true, size = 72, friendly = true }), nil, "a friendly citizen")
	check.eq(p({ kind = "npc", walks = true, size = 72, held = true }), "hit", "on the physgun / parented")
	check.eq(p({ kind = "npc", walks = false, size = 40 }), "hit", "manhack, turret")
	check.eq(p({ kind = "npc", walks = true, size = 120 }), "hit", "antlion guard")
	check.eq(p({ kind = "player", walks = true, size = 72 }), "hit") check.eq(p({ kind = "sora", walks = true, size = 72 }), "hit")
	check.eq(p({ kind = "nextbot", walks = true, size = 72 }), "hit") check.eq(p({ kind = "prop", size = 20 }), "hit")
end)

run("test_magnet_release / two owners", function()
	local b, A, B, s = Magnet.book_new(), {}, {}, { mt = 3 }
	check.eq(Magnet.catch(b, "z", A, s), true)
	check.eq(Magnet.puller(b, "z"), A)
	local r = Magnet.release_owner(b, A)
	check.eq(#r, 1) check.eq(r[1].id, "z") check.eq(r[1].state, s)
	check.eq(#Magnet.release_owner(b, A), 0, "once") check.eq(Magnet.puller(b, "z"), nil)

	Magnet.catch(b, "z", A, s)
	check.eq(Magnet.catch(b, "z", B, { mt = 0 }), false, "'held' is never kept as the normal state")
	check.eq(Magnet.puller(b, "z"), B, "the newest pulls")
	check.eq(Magnet.release(b, "z", A), nil)
	check.eq(Magnet.release(b, "z", A), nil, "twice")
	check.eq(Magnet.release(b, "z", B), s)
	check.eq(Magnet.release(b, "z", B), nil)

	Magnet.catch(b, "z", A, s) Magnet.catch(b, "z", B, {}) Magnet.catch(b, "y", A, { mt = 5 })
	check.eq(Magnet.release(b, "z", B), nil) check.eq(Magnet.puller(b, "z"), A, "back to the older one")
	Magnet.catch(b, "z", B, {})
	check.eq(Magnet.forget(b, "z"), s, "removed or dead: whoever holds it") check.eq(Magnet.puller(b, "z"), nil)
	check.eq(#Magnet.release_owner(b, A), 1) check.eq(next(b), nil)
end)

run("hold_new: one roll per seed, in the row's range", function()
	local seen = {}
	for seed = 1, 60 do
		local h = Magnet.hold_new(seed, 40, 120).hold
		check.eq(h >= 40 and h <= 120, true, "seed " .. seed)
		check.eq(Magnet.hold_new(seed, 40, 120).hold, h)
		seen[math.floor((h - 40) / 20)] = true
	end
	check.eq(seen[0] and seen[1] and seen[2] and seen[3], true, "spread over the range")
end)

run("test_magnet_pos", function()
	local c, h = V(0, 0, 0), { hold = 100 }
	local function along(d, lv) local p = Magnet.pos(h, V(0, 0, d), c, lv or 1) return d - p.z, math.abs(p.x) end
	local a, side = along(500) check.near(a, 20, 1e-9) check.near(side, 3, 1e-9)
	a = along(200) check.near(a, 10, 1e-9)
	a = along(60) check.near(a, -4, 1e-9, "inside its radius: pushed out")
	_, side = along(500, 3) check.near(side, 12, 1e-9)
	-- the side: (dz, -dx), as React.catch_vel (EXE); d = centre - target
	local s = Magnet.pos(h, V(0, 0, 500), c, 1) check.near(s.x, -3, 1e-9) s = Magnet.pos(h, V(500, 0, 0), c, 1) check.near(s.z, 3, 1e-9)
	for lv = 1, 3 do
		local p, q = V(150, -180, 90), V(150, -180, 90)
		for _ = 1, 120 do p = Magnet.pos(h, p, c, lv) q = Magnet.pos(h, q, c, lv) end
		check.eq(p.x, q.x, "the same path each time")
		check.eq(math.abs(dist(p, c) - h.hold) < 10, true, "lv " .. lv .. " ends near its radius: " .. dist(p, c))
	end
	local p = Magnet.pos(h, V(0, 0, 0), c, 3)
	check.eq(p.x == p.x and p.y == p.y, true, "at the centre: a number")
	p = Magnet.pos(h, V(0, -200, 0), c, 3)
	check.eq(p.x, 0) check.eq(p.z, 0) check.near(p.y, -190, 1e-9)
end)

run("test_magic_spells_gate: without the feature stage 1 as it was", function()
	check.eq(#Magic.spells(false), 4) check.eq(#Magic.spells(nil), 4) check.eq(#Magic.spells(true), 6)
	check.eq(Magic.shortcuts("magnet,fire,reflect,cure")[1], nil) check.eq(Magic.shortcuts("magnet,fire,reflect,cure")[2], "fire")
	local l = Magic.shortcuts("magnet,fire,reflect,cure", true)
	check.eq(l[1], "magnet") check.eq(l[3], "reflect")
	check.eq(Magic.shortcuts("magnet")[1], "fire", "only an unknown name: the default") check.eq(Magic.shortcuts("magnet", true)[1], "magnet")
	check.eq(Magic.latch(249), 0) check.eq(Magic.latch(249, true), 9) check.eq(Magic.latch(250, true), 10) check.eq(Magic.latch(251, true), 0)
	check.eq(Magic.cast_slot(nil, 9), nil) check.eq(Magic.cast_slot(nil, 9, true), "magnet") check.eq(Magic.cast_slot(nil, 10, true), "reflect")
	check.eq(Magic.direct("reflect"), nil) check.eq(Magic.direct("reflect", true), 10) check.eq(Magic.direct("cure", true), 8)
	check.eq(Magic.name("magnet", 3), "Magnega") check.eq(Magic.name("reflect", 2), "Reflera")
	check.eq(Magic.cost("magnet"), 30) check.eq(Magic.cost("reflect"), 10)
	check.eq(Magic.pick("magnet", false, true).motion, "m068", "no finisher") check.eq(Magic.pick("magnet", true, false).motion, "m070")
	local f = Magic.pick("reflect", false, true)
	check.eq(f.motion, "m072") check.eq(f.voice, 25) check.eq(Magic.pick("reflect", true, true).motion, "m073")
	check.eq(Magic.is_air("m070"), true) check.eq(Magic.is_air("m073"), true) check.eq(Magic.is_air("m072"), false)
	check.eq(Magic.window("m071", 34), true) check.eq(Magic.window("m071", 46), false)
end)
