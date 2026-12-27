-- What stops an enemy beside the map (sv_mobworld.lua): which of GMod's things, how they are asked for. The way round them: tests/test_mobworld.lua
local check = require("lib.check")
_G.SERVER, _G.CLIENT = true, false
_G.SOLID_BSP, _G.SOLID_BBOX, _G.SOLID_VPHYSICS, _G.MASK_SOLID = 1, 2, 6, 33570827
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.KH2Sora = { RingLine = function() return false end }
local line, hull
_G.IsValid = function(e) return e ~= nil end
_G.util = { TraceLine = function(t) return line(t) end, TraceHull = function(t) return hull(t) end }
dofile("addon/kh2sora/lua/kh2sora/sv_mobworld.lua")
local K = _G.KH2Sora
local function thing(o)
	o = o or {}
	local e = { kh2sora_townground = o.ground, kh2sora_boss = o.boss, kh2sora_mob = o.mob }
	function e:GetSolid() return o.solid or 6 end
	function e:GetCollisionGroup() return o.group or 0 end
	function e:IsScripted() return o.scripted == true end
	function e:GetClass() return o.class or "prop_physics" end
	function e:GetModel() return o.model end
	function e:BoundingRadius() return o.r or 34 end
	for _, n in ipairs({ "IsRagdoll", "IsPlayer", "IsNPC", "IsNextBot" }) do e[n] = function() return o[n] == true end end
	return e
end

check.run("who stops it: props, doors, vehicles; not people, enemies, ragdolls, debris, what a tool lets pass, small things", function()
	for _, n in ipairs({ 2, 3, 4 }) do check.eq(K.MobBlocks(thing({ solid = n, scripted = true, class = "sent_turret" })), true, "an addon's thing that is only a box") end
	check.eq(K.MobBlocks(thing({ solid = 2, scripted = true, class = "kh2sora_boss" })), false); check.eq(K.MobBlocks(thing({ solid = 2, scripted = true, IsNextBot = true })), false)
	check.eq(K.MobBlocks(thing()), true, "a crate"); check.eq(K.MobBlocks(thing({ r = 17 })), true, "the smallest crate")
	for name, o in pairs({ player = { IsPlayer = true }, npc = { IsNPC = true }, nextbot = { IsNextBot = true }, boss = { boss = true }, enemy = { boss = true, mob = true }, ragdoll = { IsRagdoll = true },
		debris = { group = 1 }, trigger = { group = 2 }, pushed = { group = 3 }, weapon = { group = 11 }, ["an open door"] = { group = 15 }, ["no-collide"] = { group = 20 }, can = { r = 5 },
		box = { solid = 2 }, none = { solid = 0 } }) do
		check.eq(K.MobBlocks(thing(o)), false, name)
	end
end)

check.run("a line meets the map, its movers, the town's ground and those; the sweep only those", function()
	local a, b
	line = function(t) a = t; return { Hit = true, StartSolid = false, HitPos = { x = 1, y = 2, z = 3 }, HitNormal = { x = 0, y = 0, z = 1 } } end
	hull = function(t) b = t; return { Hit = true, StartSolid = false, HitPos = { x = 4, y = 5, z = 6 }, HitNormal = { x = 1, y = 0, z = 0 } } end
	local l = { K.MobLine(0, 0, 50, 0, 0, -50) }
	check.eq(l[1], true); check.eq(l[2] .. l[3] .. l[4] .. l[5] .. l[6] .. l[7], "123001"); check.eq(l[8], false)
	check.eq(a.start.z, 50); check.eq(a.endpos.z, -50); check.eq(a.mask, MASK_SOLID); check.eq(a.ignoreworld, nil)
	-- (the last: a small door of the map, which is SOLID_VPHYSICS)
	for _, o in ipairs({ {}, { solid = 1 }, { ground = true }, { model = "*12", group = 1, r = 5 } }) do check.eq(a.filter(thing(o)), true) end
	check.eq(a.filter(thing({ IsPlayer = true })), false)
	local r = { K.MobBox(0, 0, 20, 80, 100, 0) }
	check.eq(r[1], true); check.eq(r[2], 4); check.eq(r[4], 1); check.eq(r[7], false); check.eq(b.maxs.x - b.mins.x, 32, "as wide as a player")
	check.eq(b.start.z, 20); check.eq(b.maxs.z, 60); check.eq(b.mins.z, 0); check.eq(b.ignoreworld, true)
	check.eq(b.filter(thing()), true); check.eq(b.filter(thing({ solid = 1 })), false, "the map's line has it"); check.eq(b.filter(thing({ ground = true })), false)
	line = function() return { Hit = false, StartSolid = false } end; hull = line
	check.eq((K.MobLine(0, 0, 1, 0, 0, 0)), false); check.eq((K.MobBox(0, 0, 0, 1, 1, 0)), false)
end)

check.run("asked for by their names each time, so that they can be measured; no garbage of ours in a call", function()
	local seen, args = 0, nil
	K.MobWorld({ new = function(...) args = { ... }; return 1 end }, { x = 0, y = 0, z = 0 }, nil)
	local was = K.MobLine
	K.MobLine = function(...) seen = seen + 1; return was(...) end
	args[4].line(0, 0, 1, 0, 0, 0); check.eq(seen, 1); K.MobLine = was
	local miss = { Hit = false }
	line = function() return miss end; hull = line
	local function ask() for _ = 1, 1000 do K.MobLine(0, 0, 1, 0, 0, 0); K.MobBox(0, 0, 0, 1, 1, 0) end end
	ask(); ask() -- (the compiler has its own first)
	collectgarbage(); collectgarbage("stop")
	local m = collectgarbage("count")
	ask()
	check.eq(collectgarbage("count") - m < 4, true)
	collectgarbage("restart")
end)

check.run("no two of the server's files give KH2Sora the same function's name (MobNear was two, 2026-12-26: the second took the first one's place)", function()
	local by = {}
	for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobworld", "sv_mobrc", "sv_mobcall", "sv_mobtown", "sv_boss", "sv_ring", "sv_hurt", "sh_mapask", "sh_target", "sh_move" }) do
		for line in io.lines("addon/kh2sora/lua/kh2sora/" .. f .. ".lua") do
			local n = line:match("^function KH2Sora%.(%w+)%(") or line:match("^KH2Sora%.(%w+) = ")
			if n then check.eq(by[n] == nil or by[n] == f, true, n .. ": " .. tostring(by[n]) .. ", " .. f); by[n] = f end
		end
	end
end)
