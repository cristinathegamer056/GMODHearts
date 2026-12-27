-- core/shots.lua (wisdom task 7): Wisdom's bullets as pure logic. KH cm / GFR / rad, {x, y, z} with y up.
local check = require("lib.check")
local Shots = require("kh2sora.core.shots")
local M = require("fixtures.combat_ref").wisdom.motion

local function V(x, y, z) return { x = x, y = y, z = z } end
local function fly(b, n, to)
	for _ = 1, n do Shots.step(b, to) end
	return b
end
local function els(list)
	local o = {}
	for _, s in ipairs(list) do o[#o + 1] = s.gfr .. ":" .. s.el end
	return table.concat(o, " ")
end

check.run("spawn_lists", function()
	check.eq(#Shots.spawns(M.a300, 0, 62), 3); check.eq(#Shots.spawns(M.a303, 0, 140), 13); check.eq(#Shots.spawns(M.a330, 0, 62), 3)
	check.eq(els(Shots.spawns(M.a300, 9, 11)), "10:25"); check.eq(els(Shots.spawns(M.a300, 8, 10)), "", "g1 is the next step's")
	check.eq(els(Shots.spawns(M.a303, 80, 84)), "80:36 82:37")
	check.eq(#Shots.spawns(nil, 0, 99), 0); check.eq(#Shots.spawns({ frames = 10 }, 0, 99), 0, "a Keyblade swing")
end)

check.run("spawns_each_once", function()
	-- the motion clock in steps (0, 2, 4 ... and KH2's 0, 3, 5, 7 ...): every shot once
	for _, first in ipairs({ 2, 3 }) do
		local n, g = 0, 0
		while g < 140 do
			local nxt = g == 0 and first or g + 2
			n = n + #Shots.spawns(M.a303, g, nxt); g = nxt
		end
		check.eq(n, 13)
	end
end)

check.run("spawns_cut", function()
	-- Review Focus 5: C300 cut at GFR 15 (a hit, a Revert), then a new one: 20 / 30 of the first never come
	local l = Shots.spawns(M.a300, 0, 15)
	check.eq(els(l), "10:25"); check.eq(els(Shots.spawns(M.a300, 0, 2)), "")
end)

check.run("speed_ramp", function()
	local b = Shots.new(V(0, 100, 0), V(0, 0, 1), 25)
	local z, v = 0, 20
	for g = 1, 32 do -- DATA `wisd` 05b0 / 05ca: it moves first, then gets faster
		Shots.step(b)
		z = z + v; v = math.min(80, v + 2)
		check.near(b.speed, v, 1e-9, "GFR " .. g); check.near(b.pos.z, z, 1e-9); check.near(b.pos.y, 100, 1e-9)
		if g == 1 then check.near(b.pos.z, 20, 1e-9, "the first GFR") end
		if g == 24 then check.near(b.pos.z, 1032, 1e-9, "its way before it fades") end
	end
end)

check.run("homing_cap", function()
	local b = Shots.new(V(0, 0, 0), V(0, 0, 1), 25)
	Shots.step(b, V(5000, 0, 0))
	check.near(math.atan2(b.dir.x, b.dir.z), 0.031416, 1e-9)
	check.near(b.dir.x ^ 2 + b.dir.y ^ 2 + b.dir.z ^ 2, 1, 1e-9, "still a unit vector")
	Shots.step(b, V(5000, 0, 0))
	check.near(math.atan2(b.dir.x, b.dir.z), 2 * 0.031416, 1e-9)
end)

check.run("home_edges", function()
	local d = Shots.home(V(0, 0, 1), V(0.001, 0, 10), 0.5)
	check.near(d.x, 0.0001, 1e-6, "never past it")
	d = Shots.home(V(0, 0, 1), V(0, 0, 0), 0.5); check.eq(d.z, 1)
	d = Shots.home(V(0, 0, 1), V(0, 0, -10), 0.5) -- straight behind: any side, but a real turn and a unit vector
	check.near(d.x ^ 2 + d.y ^ 2 + d.z ^ 2, 1, 1e-9); check.near(d.z, math.cos(0.5), 1e-9)
	d = Shots.home(V(0, 1, 0), V(0, -10, 0), 0.5); check.near(d.y, math.cos(0.5), 1e-9)
end)

check.run("homing_near_stop", function()
	local b = Shots.new(V(0, 0, 0), V(0, 0, 1), 25)
	Shots.step(b, V(99, 0, 0))
	check.eq(b.dir.z, 1)
	Shots.step(b, V(5000, 0, 0))
	check.eq(b.dir.z, 1, "once that near it never homes again (DATA `wisd` 057e)")
	b = Shots.new(V(0, 0, 0), V(0, 0, 1), 25)
	Shots.step(b, V(100, 0, 0)); check.eq(b.dir.z < 1, true, "exactly 100 cm: not near yet")
end)

check.run("shots_no_target_and_gone", function()
	local b = fly(Shots.new(V(0, 0, 0), V(1, 0, 0), 25), 5, V(0, 0, 5000))
	local dx, dz = b.dir.x, b.dir.z
	check.eq(dz > 0.1, true)
	fly(b, 10, nil)
	check.near(b.dir.x, dx, 1e-12); check.near(b.dir.z, dz, 1e-12)
end)

check.run("life_fade", function()
	local b = Shots.new(V(0, 0, 0), V(0, 0, 1), 25)
	for _ = 1, 24 do check.eq(Shots.step(b), true) end
	check.eq(Shots.alpha(b), 1); check.eq(Shots.live(b), true)
	fly(b, 4); check.near(Shots.alpha(b), 0.5, 1e-9); check.eq(Shots.live(b), true, "it still hits while it fades (DATA `wisd`: the attack goes with the effect)")
	fly(b, 3); check.eq(Shots.step(b), false, "gone at 32"); check.eq(Shots.alpha(b), 0)
	Shots.step(b); check.eq(Shots.live(b), false)
end)

check.run("element_sub_and_row", function()
	check.eq(Shots.sub(25), 0); check.eq(Shots.sub(26), 0); check.eq(Shots.sub(40), 1280); check.eq(Shots.sub(39), 0)
	for _, el in ipairs({ 27, 32, 35, 43 }) do check.eq(Shots.sub(el), 768) end
	local t = require("fixtures.combat_ref").wisdom.shot
	check.eq(Shots.row(t, 40).power, 100); check.eq(Shots.row(t, 30).power, 20); check.eq(Shots.row(nil, 30), nil)
	check.eq(Shots.row({ [0] = t[0] }, 40), nil, "a missing row: the bullet does nothing")
	check.eq(Shots.burst(1280), 24); check.eq(Shots.burst(768), 22); check.eq(Shots.burst(0), 21)
end)

check.run("hits_swept", function()
	-- 80 cm a GFR past a thin target: the way counts, not only the end
	local b = Shots.new(V(0, 100, 0), V(0, 0, 1), 25)
	b.speed = 80
	Shots.step(b)
	check.eq(Shots.hits(b, { { pos = V(54, 60, 40), r = 5, h = 80 } }), 1)
	check.eq(Shots.hits(b, { { pos = V(56, 60, 40), r = 5, h = 80 } }), nil)
	check.eq(Shots.hits(b, { { pos = V(0, 0, 40), r = 5, h = 44 } }), nil, "under it: 56 cm away")
	check.eq(Shots.hits(b, { { pos = V(0, 0, 40), r = 5, h = 46 } }), 1)
	check.eq(Shots.hits(b, { { pos = V(0, 0, 130), r = 20, h = 180 }, { pos = V(0, 0, 60), r = 20, h = 180 } }), 2, "the first on its way")
	check.eq(Shots.hits(b, {}), nil)
	-- a boss: his balls, not his box; the one it comes to first
	local function on(...) return Shots.hits(b, { { pos = V(0, 0, 40), r = 90, h = 180, balls = { ... } } }) end
	check.eq(on({ pos = V(76, 100, 40), r = 25 }), nil); check.eq((on({ pos = V(74, 100, 40), r = 25 })), 1)
	check.eq(select(2, on({ pos = V(0, 100, 130), r = 25 }, { pos = V(0, 100, 60), r = 25 })), 2)
	-- an upright ellipsoid (a Dusk's arm): 50 + its radius to the side, 50 + its half height up and down
	check.eq((on({ pos = V(0, 188, 40), r = 20, tall = 40 })), 1); check.eq(on({ pos = V(0, 192, 40), r = 20, tall = 40 }), nil)
	check.eq((on({ pos = V(0, 188, 40), r = 20 })), nil); check.eq((on({ pos = V(69, 100, 40), r = 20, tall = 40 })), 1); check.eq(on({ pos = V(71, 100, 40), r = 20, tall = 40 }), nil)
	fly(b, 25)
	check.eq(Shots.hits(b, { { pos = V(0, 0, b.pos.z), r = 20, h = 180 } }), 1, "fading")
	fly(b, 9)
	check.eq(Shots.hits(b, { { pos = V(0, 0, b.pos.z), r = 20, h = 180 } }), nil, "gone")
end)

check.run("what_stops_a_bullet", function()
	_G.SOLID_BSP, _G.SOLID_VPHYSICS = 1, 6
	local function ent(solid, ply, npc)
		return { GetSolid = function() return solid end, IsPlayer = function() return ply == true end, IsNPC = function() return npc == true end }
	end
	check.eq(Shots.stops(ent(1)), true, "a brush: map, func_door"); check.eq(Shots.stops(ent(6)), true, "prop_dynamic, prop doors, props")
	check.eq(Shots.stops(ent(6, true)), false); check.eq(Shots.stops(ent(6, false, true)), false, "those are targets")
	check.eq(Shots.stops(ent(2)), false, "a box: NPC, NextBot, trigger"); check.eq(Shots.stops(ent(0)), false)
end)

check.run("shots_many_budget", function()
	local list = {}
	for i = 1, 300 do list[i] = { id = i } end
	local gone = Shots.budget(list, 256)
	check.eq(#list, 256); check.eq(#gone, 44); check.eq(gone[1].id, 1); check.eq(list[1].id, 45); check.eq(list[256].id, 300)
	check.eq(#Shots.budget(list, 256), 0)
end)
