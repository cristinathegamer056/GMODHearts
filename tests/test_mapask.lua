-- "The map" for our own traces (core/mapask.lua, sh_mapask.lua; Twilight Town plan Task 8).
--   1. which of two answers counts; what the second question is; who is asked
--   2. every place that asks for the map: its own lines out of the real file, with made-up things round them.
--      Without our ground: exactly the calls of main 92aec802 (WAS below was printed by this same test on that version's files:
--      KH2SORA_MAPASK_PRINT=1). With our ground: a second call each, and the place sees the ground
--   3. no other file asks the map by itself
local Pick = require("kh2sora.core.fxpick")
local check = require("lib.check")
local LUA = "addon/kh2sora/lua/kh2sora/"
local function slurp(p) local f = io.open(p, "rb") if not f then return nil end local s = f:read("*a"):gsub("\r", "") f:close() return s end
local PRINT = os.getenv("KH2SORA_MAPASK_PRINT")

-- ------------------------------------------------------------------ made-up things
local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, k) return V(a.x * k, a.y * k, a.z * k) end
VM.__unm = function(a) return V(-a.x, -a.y, -a.z) end
VM.__tostring = function(a) return string.format("%g,%g,%g", a.x, a.y, a.z) end
function VM:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
function VM:Normalize() end
function VM:Rotate() end
function VM:Angle() return "angle" end

local BSP, BBOX, VPHYS = 1, 2, 6
local function thing(name, solid, class)
	return setmetatable({ name = name, valid = true, GetSolid = function() return solid end, GetClass = function() return class or name end, GetPos = function() return V(10, 20, 30) end,
		OBBMins = function() return V(-16, -16, 0) end, OBBMaxs = function() return V(16, 16, 72) end, IsPlayer = function() return false end, GetMoveType = function() return 3 end,
		SetPos = function(s, p) s.at = p end, EyeAngles = function() return { y = 0 } end, EntIndex = function() return 1 end, GetNW2String = function() return "" end,
		GetAngles = function() return { y = 0 } end }, { __tostring = function(s) return s.name end })
end
local BRUSH, PROP, DOOR = thing("brush", BSP, "worldbrush"), thing("prop", VPHYS, "prop_physics"), thing("door", BSP, "func_door")

local ME, GROUND = thing("me", BBOX), thing("g", VPHYS)

local function show(v)
	if type(v) == "function" then return string.format("fn(brush=%s prop=%s door=%s)", tostring(v(BRUSH)), tostring(v(PROP)), tostring(v(DOOR))) end
	if type(v) == "table" and getmetatable(v) == nil then
		if v[1] == nil then return "table" end
		local t = {}
		for i, x in ipairs(v) do t[i] = show(x) end
		return "{" .. table.concat(t, " ") .. "}"
	end
	return tostring(v)
end
local function ask_line(kind, a)
	local keys, out = {}, {}
	for k in pairs(a) do keys[#keys + 1] = k end
	table.sort(keys)
	for i, k in ipairs(keys) do out[i] = k .. "=" .. show(a[k]) end
	return kind .. " " .. table.concat(out, " ")
end

-- a realm: util as GMod's, the real sh_mapask.lua (none on an old version). map(ask) and ground(ask) -> a trace's fields
local MISS = function(a) return { Hit = false, Fraction = 1, StartSolid = false, HitPos = a.endpos, HitNormal = V(0, 0, 0), who = "map" } end
local function at(f, who) return function(a) return { Hit = true, Fraction = f, StartSolid = false, HitPos = a.start + (a.endpos - a.start) * f, HitNormal = V(0, 0, 1), who = who or "ground" } end end
local function realm(o)
	o = o or {}
	local r = { calls = {}, asks = {} }
	local function trace(kind)
		return function(a)
			r.calls[#r.calls + 1] = ask_line(kind, a)
			r.asks[#r.asks + 1] = a
			local t = (a.whitelist and (o.ground or at(0.25)) or o.map or MISS)(a, #r.calls)
			if a.output then
				for k, v in pairs(t) do a.output[k] = v end
				return not o.silent and a.output or nil
			end
			return t
		end
	end
	local env = setmetatable({ util = { TraceLine = trace("line"), TraceHull = trace("hull") }, Vector = V, IsValid = function(e) return e ~= nil and e.valid == true end, SOLID_BSP = BSP,
		MASK_SOLID = "SOLID", MASK_SOLID_BRUSHONLY = "BRUSH", MASK_NPCSOLID_BRUSHONLY = "NPCBRUSH", MOVETYPE_NONE = 0, KH2Sora = { Log = function() end }, SERVER = true, CLIENT = true }, { __index = _G })
	env.include = function(p) return setfenv(assert(loadfile("addon/kh2sora/lua/" .. p)), env)() end
	if slurp(LUA .. "sh_mapask.lua") then env.include("kh2sora/sh_mapask.lua") end
	r.env, r.KH = env, env.KH2Sora
	return r
end

-- ------------------------------------------------------------------ 1. the question itself
check.run("nearer: the smaller Fraction; both miss: the map's; one that starts in something before all", function()
	local near = assert(require("kh2sora.core.mapask").nearer)
	local a, b = { Fraction = 0.5 }, { Fraction = 0.2 }
	check.eq(near(a, b), b)
	check.eq(near(b, a), b)
	a, b = { Fraction = 1 }, { Fraction = 1 }
	check.eq(near(a, b), a, "both miss")
	a, b = { Fraction = 0.01 }, { Fraction = 1, StartSolid = true }
	check.eq(near(a, b), b, "starts in the ground")
	check.eq(near(b, a), b, "starts in the map")
	b = { Fraction = 0, StartSolid = true }
	a = { Fraction = 1, StartSolid = true }
	check.eq(near(a, b), a, "in both: the map's")
end)

check.run("without our ground: one call, the asker's own table, the engine's own answer", function()
	local r = realm()
	local ask = { start = V(0, 0, 0), endpos = V(0, 0, -10) }
	local own = { Fraction = 1 }
	r.env.util.TraceLine = function(a) r.n = (r.n or 0) + 1; if r.n == 1 then check.eq(a, ask); r.mask = a.mask end return own end
	check.eq(r.KH.MapLine(ask), own)
	check.eq(r.n, 1)
	check.eq(r.mask, "BRUSH", "the map's mask when none is named"); check.eq(ask.mask, nil, "nothing is left in the asker's table")
	r.KH.MapGround(thing("g", VPHYS)); r.KH.MapLine(ask); check.eq(ask.mask, nil, "with our ground too")
	r = realm()
	r.env.util.TraceLine = function() return nil end
	check.eq(r.KH.MapLine({ output = {} }), nil, "an engine that answers in output alone: the same nothing")
end)

check.run("with it: a second question that only our ground can answer, line and hull", function()
	local r = realm()
	local e1, e2 = thing("g1", VPHYS), thing("g2", VPHYS)
	r.KH.MapGround(e1); r.KH.MapGround(e2); r.KH.MapGround(e1)
	local tr = r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -100), filter = PROP })
	check.eq(#r.calls, 2)
	check.eq(r.calls[1], "line endpos=0,0,-100 filter=prop mask=BRUSH start=0,0,0")
	check.eq((r.calls[2]:gsub(" output=table", "")), "line endpos=0,0,-100 filter={g1 g2} ignoreworld=true mask=SOLID start=0,0,0 whitelist=true", "each piece once")
	check.eq(tr.who, "ground"); check.eq(tr.HitPos.z, -25)
	tr = r.KH.MapHull({ start = V(0, 0, 0), endpos = V(0, 0, -100), mins = V(-1, -1, -1), maxs = V(1, 1, 1), mask = "OWN" })
	check.eq(r.calls[3], "hull endpos=0,0,-100 mask=OWN maxs=1,1,1 mins=-1,-1,-1 start=0,0,0")
	check.eq((r.calls[4]:gsub(" output=table", "")), "hull endpos=0,0,-100 filter={g1 g2} ignoreworld=true mask=SOLID maxs=1,1,1 mins=-1,-1,-1 start=0,0,0 whitelist=true")
	check.eq(tr.who, "ground")
	r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -100) })
	check.eq(r.calls[6]:find("mins", 1, true), nil, "a line after a hull carries no box")
end)

check.run("the map before the ground: the map's answer; both miss: a miss", function()
	local r = realm({ map = at(0.1, "wall") })
	r.KH.MapGround(thing("g", VPHYS))
	check.eq(r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -100) }).who, "wall")
	r = realm({ ground = MISS })
	r.KH.MapGround(thing("g", VPHYS))
	check.eq(r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -100) }).Hit, false)
end)

check.run("starts in the ground: said so, whatever the map answers", function()
	local r = realm({ map = at(0.1, "wall"), ground = function(a) return { Hit = true, StartSolid = true, Fraction = 0, HitPos = a.start, HitNormal = V(0, 0, 0), who = "ground" } end })
	r.KH.MapGround(thing("g", VPHYS))
	check.eq(r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -100) }).StartSolid, true)
end)

check.run("output holds the right answer, all of it, and two answers do not share a table", function()
	for _, silent in ipairs({ false, true }) do
		local r = realm({ silent = silent, map = function(a) local t = MISS(a) t.HitSky = true return t end })
		r.KH.MapGround(thing("g", VPHYS))
		local out = {}
		local ask = { start = V(0, 0, 0), endpos = V(0, 0, -100), output = out }
		local tr = r.KH.MapLine(ask)
		check.eq(tr, out)
		check.eq(ask.output, out)
		check.eq(out.who, "ground"); check.eq(out.Hit, true); check.eq(out.HitPos.z, -25)
		check.eq(out.HitSky, nil, "nothing of the map's answer is left")
		local a = r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -100) })
		local b = r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -200) })
		check.eq(a.HitPos.z, -25, "an answer that is kept stays"); check.eq(b.HitPos.z, -50); check.eq(out.HitPos.z, -25)
	end
end)

check.run("a piece that is gone is not asked any more; the last one gone: one call again", function()
	local r = realm()
	local e1, e2 = thing("g1", VPHYS), thing("g2", VPHYS)
	r.KH.MapGround(e1); r.KH.MapGround(e2)
	e1.valid = false
	r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -1) })
	check.eq(r.calls[2]:find("filter={g2}", 1, true) ~= nil, true, r.calls[2])
	e2.valid = false
	r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -1) })
	check.eq(#r.calls, 3)
	r.KH.MapGround(e1)
	r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -1) })
	check.eq(#r.calls, 4, "nothing that is not there is taken")
end)

check.run("the file read again (a Lua refresh): the ground is still known", function()
	local r = realm()
	r.KH.MapGround(thing("g1", VPHYS))
	r.env.include("kh2sora/sh_mapask.lua")
	r.KH.MapLine({ start = V(0, 0, 0), endpos = V(0, 0, -1) })
	check.eq(#r.calls, 2)
end)

-- ---- walls of their own for attacks and the camera (Task 10): ask.town
-- the town's walls: a face at x = 50 (kind "w"), open to x < 50
local function walled(r, sets)
	r.KH.TownWalls = function(set) r.set = set return sets[set] end
	r.KH.TownRay = function(set, a, b)
		if r.set then check.eq(set, r.set) end
		if a.x > 50 or b.x < 50 then return nil end
		return (50 - a.x) / (b.x - a.x), "w", -1, 0, 0
	end
	r.KH.TownHides = function(a, b) return sets.attack ~= nil and a.x <= 50 and b.x >= 50 end
	r.KH.MapGround(GROUND)
	return r
end
check.run("ask.town: on other maps the same one call, the word itself is not handed on", function()
	local r = realm()
	local ask = { start = V(0, 0, 0), endpos = V(100, 0, 0), town = "attack" }
	local tr, kind = r.KH.MapLine(ask)
	check.eq(#r.calls, 1) check.eq(r.calls[1], "line endpos=100,0,0 mask=BRUSH start=0,0,0") check.eq(ask.town, "attack", "the asker's table is as it was")
	check.eq(tr.Hit, false) check.eq(kind, nil)
end)
check.run("ask.town: the walls of that name in place of the body ground, beside the map's own answer", function()
	local r = walled(realm(), { attack = true })
	local tr, kind = r.KH.MapLine({ start = V(0, 0, 0), endpos = V(100, 0, 0), town = "attack", filter = ME })
	check.eq(r.set, "attack") check.eq(#r.calls, 1, "the body ground is not asked")
	check.eq(tr.Hit, true) check.eq(tr.StartSolid, false) check.eq(tr.Fraction, 0.5) check.eq(tostring(tr.HitPos), "50,0,0") check.eq(tostring(tr.HitNormal), "-1,0,0")
	check.eq(tr.Entity, GROUND) check.eq(kind, "w")
	r = walled(realm({ map = at(0.2, "wall") }), { attack = true })
	tr, kind = r.KH.MapLine({ start = V(0, 0, 0), endpos = V(100, 0, 0), town = "attack" })
	check.eq(tr.who, "wall", "the map's own is nearer") check.eq(kind, nil)
	r = walled(realm(), {})
	tr, kind = r.KH.MapLine({ start = V(0, 0, 0), endpos = V(100, 0, 0), town = "attack" })
	check.eq(tr.who, "ground", "a build without such walls: the body ground") check.eq(kind, nil) check.eq(#r.calls, 2)
	r = walled(realm(), { attack = true })
	check.eq(r.KH.MapLine({ start = V(0, 0, 0), endpos = V(100, 0, 0) }).who, "ground", "who does not name them gets the body ground")
end)
check.run("ask.town: a trace that meets things too (bullets) does not meet the body ground by its filter; output holds the answer", function()
	for _, silent in ipairs({ false, true }) do
		local seen = nil
		local r = walled(realm({ silent = silent, map = function(a) seen = { a.filter(GROUND), a.filter(PROP), a.filter(BRUSH) } local t = MISS(a) t.HitSky = true return t end }), { attack = true })
		local mine = function(e) return e ~= BRUSH end
		local out = {}
		local ask = { start = V(0, 0, 0), endpos = V(100, 0, 0), town = "attack", mask = "SOLID", filter = mine, output = out }
		local tr = r.KH.MapLine(ask)
		check.eq(seen[1], false, "the ground") check.eq(seen[2], true, "a prop") check.eq(seen[3], false, "the asker's own filter still counts")
		check.eq(ask.filter, mine) check.eq(ask.mask, "SOLID")
		check.eq(tr, out) check.eq(out.Fraction, 0.5) check.eq(out.HitSky, nil, "nothing of the map's answer is left") check.eq(tostring(out.HitPos), "50,0,0")
	end
end)

check.run("ask.town: a line within a line (the engine works a body out in its middle, and his feet ask for the ground): the outer one keeps its own filter; review 2026-12-26", function()
	local r, depth, after
	r = walled(realm({ map = function(a)
		if not depth then
			depth = true
			check.eq(a.filter(BRUSH), false)
			r.KH.MapLine({ start = V(0, 0, 0), endpos = V(100, 0, 0), town = "attack", mask = "SOLID", filter = function() return true end })
			after = { a.filter(GROUND), a.filter(PROP), a.filter(BRUSH) }
		end
		return MISS(a)
	end }), { attack = true })
	local mine = function(e) return e ~= BRUSH end
	local ask = { start = V(0, 0, 0), endpos = V(100, 0, 0), town = "attack", mask = "SOLID", filter = mine }
	r.KH.MapLine(ask)
	check.eq(after[1], false) check.eq(after[2], true) check.eq(after[3], false, "what the asker leaves out stays left out") check.eq(ask.filter, mine)
end)

-- ------------------------------------------------------------------ 2. the places
-- cut: the lines of the file from `a` up to (without) `b`; tail = what ends them here
local function cut(r, file, a, b, tail, vars)
	local s = assert(slurp(LUA .. file))
	local i = assert(s:find(a, 1, true), file .. ": no " .. a)
	local j = assert(s:find(b, i + #a, true), file .. ": no " .. b)
	for k, v in pairs(vars or {}) do r.env[k] = v end
	return setfenv(assert(loadstring(s:sub(i, j - 1) .. "\n" .. tail, "=" .. file)), r.env)()
end
local flat = { from_gmod = function(x, y, z) return { x = x, y = y, z = z } end, to_gmod = function(p) return p.x, p.y, p.z end }
local units = { khcm_to_u = function(x) return x end }
local actor = { boss = function() return false end }

local PLACES = {
	{ "sh_move.lua the blade's line", function(r)
		local f = cut(r, "sh_move.lua", "local function wallTrace(", "\nCV.Combat = ", "return wallTrace", { M = flat, KeybladesW = {},
			Blade = { seg = function() return V(1, 0, 40), V(80, 0, 40) end, world_point = function(p, at) return V(p.x + at.x, p.y + at.y, p.z + at.z) end } })
		return f(ME, V(100, 0, 0), 0, "a300", 5).who
	end, "ground" },
	{ "sh_move.lua the blade's line, its grip in a wall", function(r)
		local f = cut(r, "sh_move.lua", "local function wallTrace(", "\nCV.Combat = ", "return wallTrace", { M = flat, KeybladesW = {},
			Blade = { seg = function() return V(1, 0, 40), V(80, 0, 40) end, world_point = function(p, at) return V(p.x + at.x, p.y + at.y, p.z + at.z) end } })
		return f(ME, V(100, 0, 0), 0, "a300", 5).who
	end, "ground", { map = function(a, n) local t = MISS(a) t.StartSolid = n == 1 return t end, ground = at(0.25) } },
	{ "sv_shots.lua the bullet's way", function(r)
		return tostring((cut(r, "sv_shots.lua", "local function wall(", "\nlocal function warn(", "return wall", { cost = { traces = 0 }, kh = function(p) return p end, gm = function(p) return p end,
			Shots = { stops = function(e) return e == PROP end } })(V(0, 0, 0), V(100, 0, 0), ME)))
	end, "25,0,0" },
	{ "cl_shots.lua the bullet's way", function(r)
		return tostring(cut(r, "cl_shots.lua", "local function wall(", "\n-- where the drawn bullet", "return wall", { kh = function(p) return p end, gm = function(p) return p end,
			Shots = { stops = function(e) return e == PROP end } })(V(0, 0, 0), V(100, 0, 0), ME))
	end, "25,0,0" },
	{ "sh_move.lua an NPC pushed aside", function(r)
		local e = thing("npc", BBOX)
		local n = cut(r, "sh_move.lua", "local function shove1(", "\nlocal function shove(", "return shove1", { Actor = actor })(e, 8, 0, ME)
		return string.format("%g to %s", n, tostring(e.at))
	end, "0.25 to 12,20,30" },
	{ "cl_fx.lua effects drawn over all", function(r)
		local f = { pos = V(50, 0, 0), inst = { e = { over = true } } }
		cut(r, "cl_fx.lua", "local OVER_UP = 16", "\n-- KH2 draws most parts", "return sight", { EyePos = function() return V(0, 0, 64) end })({ f })
		return tostring(f.inst.over)
	end, "nil" },
	{ "cl_fx.lua hidden behind the map", function(r)
		return tostring(cut(r, "cl_fx.lua", "local hidden\n", "\n-- the ground under an effect", "return hidden", { C = { eye = V(0, 0, 64), now = 1 } })({ pos = V(100, 0, 0), inst = {} }))
	end, "true" },
	{ "cl_fx.lua the ground under an effect", function(r)
		return tostring(cut(r, "cl_fx.lua", "local GROUND = {", "\nlocal function groundOf(", "return probe")(5, 6, 100))
	end, "110" },
	{ "cl_fx.lua the wall spark on the blade", function(r)
		local mat = { GetTranslation = function() return V(0, 0, 40) end, GetAngles = function() end }
		r.KH.PartEnt = function() local e = thing("kb", BBOX) e.LookupBone = function() return 0 end e.GetBoneMatrix = function() return mat end return e end
		return cut(r, "cl_fx.lua", "local function wallSpark(", "\tlocal yaw = normal", "return how end return wallSpark", { Units = units, FxPick = { BELOW = Pick.BELOW, from_below = Pick.from_below, WALL_REACH = 80, GUARD_UP = 100 }, TRAIL_BONE = "b",
			TRAIL_AXIS = "axis", Vector = function(x, y, z) return x == "axis" and V(1, 0, 0) or V(x, y, z) end, yawOf = function() return 0 end,
			Angle = function() return { Forward = function() return V(1, 0, 0) end } end, dbg = function() end })(ME, 1)
	end, "blade" },
	{ "cl_fx.lua the wall spark before him", function(r)
		return cut(r, "cl_fx.lua", "local function wallSpark(", "\tlocal yaw = normal", "return how end return wallSpark", { Units = units, FxPick = { BELOW = Pick.BELOW, from_below = Pick.from_below, WALL_REACH = 80, GUARD_UP = 100 },
			yawOf = function() return 0 end, Angle = function() return { Forward = function() return V(1, 0, 0) end } end, dbg = function() end })(ME, 1)
	end, "facing" },
	{ "sv_ring.lua the boss's line", function(r)
		local hit, _, _, z = cut(r, "sv_ring.lua", "local function no_entity()", "KH2Sora.RingLine =", "return map_line", { CurTime = function() return 1 end })(0, 0, 100, 0, 0, 0)
		return tostring(hit) .. " " .. tostring(z)
	end, "true 75" },
	{ "sv_ring.lua the boss's line, no entity", function(r)
		local hit, _, _, z = cut(r, "sv_ring.lua", "local function no_entity()", "KH2Sora.RingLine =", "return map_line", { CurTime = function() return 1 end })(0, 0, 100, 0, 0, 0, true)
		return tostring(hit) .. " " .. tostring(z)
	end, "true 75" },
	{ "cl_arena.lua the floor under the glass", function(r)
		return tostring(cut(r, "cl_arena.lua", "local function ground(p)", "\nlocal function meshOf(", "return ground")({ z = 10 })(7, 8))
	end, "15" },
	{ "cl_boss.lua the view while he holds one", function(r)
		r.KH.BossPlace = function() return V(0, 0, 0) end
		local v = cut(r, "cl_boss.lua", "local function heldView(", "\n-- the white (sv_boss.lua", "return heldView", { finView = function() end, camView = function() end, camOf = function() end, holdLogged = 0,
			BossCmd = { hold_view = function() return V(100, 0, 0), V(0, 0, 0) end }, heldBoss = function() return ME, ME, { t0 = 1 } end })(75)
		return tostring(v.origin)
	end, "25,0,4" },
	{ "cl_bossfx.lua effects drawn over all", function(r)
		return tostring(cut(r, "cl_bossfx.lua", "local OVER_UP = 16", "\n-- t = the drawn time", "return inSight", { eye = V(0, 0, 64) })(V(50, 0, 0)))
	end, "false" },
	{ "sh_limit.lua brushes only", function(r)
		return cut(r, "sh_limit.lua", "local function gm(p)", "\nlocal function ground(", "return line", { M = flat })(V(0, 0, 9), V(0, 0, 0)).who
	end, "ground" },
	{ "sv_magic.lua brushes only", function(r)
		return cut(r, "sv_magic.lua", "local function gm(p)", "\nlocal function wall(", "return line", { M = flat })(V(0, 0, 9), V(0, 0, 0)).who
	end, "ground" },
	{ "cl_float.lua the floor under the beaten", function(r)
		local st = { }
		cut(r, "cl_float.lua", "local function shadow(ent, st)", "\tlocal g = st.ground\n", "end return shadow", { Floating = { ground = function(a) return a.line({ x = 0, y = 0, z = 9 }, { x = 0, y = 0, z = 0 }) end } })(ME, st)
		return tostring(st.ground)
	end, "0.25" },
	{ "cl_float.lua the camera round the beaten", function(r)
		return tostring((cut(r, "cl_float.lua", "local HULL = Vector(6, 6, 6)", "\nlocal function stick(", "return line")(V(0, 0, 9), V(0, 0, 0))))
	end, "0.25" },
	{ "sh_debug.lua put before him", function(r)
		return tostring(cut(r, "sh_debug.lua", "local function putFront(", "\tent:SetPos(pos)\n", "return pos end return putFront")(ME, PROP, 100, 0))
	end, "110,20,14" },
	{ "sh_debug.lua put before him, up", function(r)
		return tostring(cut(r, "sh_debug.lua", "local function putFront(", "\tent:SetPos(pos)\n", "return pos end return putFront")(ME, PROP, 100, 0, 36))
	end, "110,20,41" },
	{ "sh_debug.lua how high he is", function(r)
		return cut(r, "sh_debug.lua", "\tlocal p = e:GetPos()\n\tlocal tr = ", "\tKH2Sora.Log(\"debug: ent %s", "return tr", { e = ME }).who
	end, "ground" },
}

-- made by main 92aec802 itself (see the head)
local WAS = {
	["sh_move.lua the blade's line"] = "line endpos=180,0,40 filter=me mask=BRUSH start=101,0,40",
	["sh_move.lua the blade's line, its grip in a wall"] = "line endpos=180,0,40 filter=me mask=BRUSH start=101,0,40 | line endpos=180,0,40 filter=me mask=BRUSH start=100,0,40",
	["sv_shots.lua the bullet's way"] = "line endpos=100,0,0 filter=fn(brush=false prop=true door=false) mask=SOLID start=0,0,0",
	["cl_shots.lua the bullet's way"] = "line endpos=100,0,0 filter=fn(brush=false prop=true door=false) mask=SOLID start=0,0,0",
	["sh_move.lua an NPC pushed aside"] = "hull endpos=18,20,30 filter=npc mask=NPCBRUSH maxs=16,16,72 mins=-16,-16,0 start=10,20,30",
	["cl_fx.lua effects drawn over all"] = "line endpos=50,0,16 mask=BRUSH start=0,0,64",
	["cl_fx.lua hidden behind the map"] = "line endpos=100,0,0 mask=BRUSH output=table start=0,0,64",
	["cl_fx.lua the ground under an effect"] = "line endpos=5,6,50 mask=BRUSH start=5,6,130",
	["cl_fx.lua the wall spark on the blade"] = "line endpos=80,0,40 filter=me mask=BRUSH start=0,0,40 | line endpos=250,20,40 filter=me mask=BRUSH start=10,20,40",
	["cl_fx.lua the wall spark before him"] = "line endpos=250,20,130 filter=me mask=BRUSH start=10,20,130",
	["sv_ring.lua the boss's line"] = "line endpos=0,0,0 mask=BRUSH output=table start=0,0,100",
	["sv_ring.lua the boss's line, no entity"] = "line endpos=0,0,0 filter=fn(brush=false prop=false door=false) mask=BRUSH output=table start=0,0,100",
	["cl_arena.lua the floor under the glass"] = "line endpos=7,8,-50 mask=BRUSH start=7,8,50",
	["cl_boss.lua the view while he holds one"] = "line endpos=100,0,0 mask=BRUSH start=0,0,0",
	["cl_bossfx.lua effects drawn over all"] = "line endpos=50,0,16 mask=BRUSH start=0,0,64",
	["sh_limit.lua brushes only"] = "line endpos=0,0,0 filter=fn(brush=true prop=false door=true) mask=BRUSH start=0,0,9",
	["sv_magic.lua brushes only"] = "line endpos=0,0,0 filter=fn(brush=true prop=false door=true) mask=BRUSH start=0,0,9",
	["cl_float.lua the floor under the beaten"] = "line endpos=0,0,0 filter=fn(brush=false prop=false door=true) mask=BRUSH start=0,0,9",
	["cl_float.lua the camera round the beaten"] = "hull endpos=0,0,0 mask=BRUSH maxs=6,6,6 mins=-6,-6,-6 start=0,0,9",
	["sh_debug.lua put before him"] = "line endpos=110,20,-226 filter={me prop} mask=BRUSH start=110,20,94",
	["sh_debug.lua put before him, up"] = "line endpos=110,20,-226 filter={me prop} mask=SOLID start=110,20,130",
	["sh_debug.lua how high he is"] = "line endpos=10,20,-16354 filter=me mask=BRUSH start=10,20,31",
}

check.run("other maps: every place makes exactly the calls of 92aec802", function()
	for i, p in ipairs(PLACES) do
		local r = realm(p[4] and { map = p[4].map })
		p[2](r)
		local got = table.concat(r.calls, " | ")
		if PRINT then print(string.format("\t[%q] = %q,", p[1], got)) else check.eq(got, WAS[p[1]], p[1]) end
	end
end)
if PRINT then return end

check.run("our ground: every place asks for it too, and sees it", function()
	for _, p in ipairs(PLACES) do
		local r = realm(p[4])
		local g = thing("ground", VPHYS)
		r.KH.MapGround(g)
		local got = p[2](r)
		check.eq(got, p[3], p[1])
		check.eq(#r.calls % 2, 0, p[1])
		for i = 2, #r.calls, 2 do
			local a, b = r.asks[i - 1], r.asks[i]
			check.eq(a.whitelist, nil, p[1]); check.eq(b.whitelist, true, p[1]); check.eq(b.mask, "SOLID", p[1])
			check.eq(b.mins, a.mins, p[1]); check.eq(b.maxs, a.maxs, p[1])
		end
	end
end)

-- the walls stand at x = 50 (walled): blade and bullets ask for KH2's attack walls
local function place(name) for _, p in ipairs(PLACES) do if p[1] == name then return p[2] end end error(name) end
check.run("the town's attack walls: the blade, its spark and the bullets, server and client", function()
	local function town() return walled(realm(), { attack = true }) end
	for _, n in ipairs({ "sv_shots.lua the bullet's way", "cl_shots.lua the bullet's way" }) do
		local r = town()
		check.eq(place(n)(r), "50,0,0", n) check.eq(r.set, "attack", n) check.eq(#r.calls, 1, n)
	end
	local r = town()
	check.eq(place("cl_fx.lua the wall spark on the blade")(r), "blade") check.eq(r.set, "attack")
	r = town()
	check.eq(place("cl_fx.lua the wall spark before him")(r), "facing") check.eq(r.set, "attack")
	r = town()
	r.KH.TownHides = function() return true end
	check.eq(place("cl_fx.lua the wall spark on the blade")(r), "facing", "the drawn hand behind the wall: the wall before him")
end)
check.run("a player without the server's ground who plays Sora (ME, plain): his blade, its spark and his bullets ask no attack walls and not the ground, on both sides", function()
	GROUND.kh2sora_townground, ME.kh2sora_townplain = true, true
	local ok, err = pcall(function()
		for _, sets in ipairs({ { attack = true }, {} }) do -- (with KH2's walls in the build, and without)
			local function town(map) local r = walled(realm({ map = map }), sets) r.KH.TownHides = function(_, _, who) check.eq(who, ME, "whose hand it is") return false end return r end
			for _, n in ipairs({ "sv_shots.lua the bullet's way", "cl_shots.lua the bullet's way" }) do
				local met
				local r = town(function(a) met = { a.filter(GROUND), a.filter(PROP) } return MISS(a) end)
				check.eq(place(n)(r), "nil", n) check.eq(#r.calls, 1, n) check.eq(met[1], false, n .. ": the ground") check.eq(met[2], true, n .. ": a crate")
			end
			for _, n in ipairs({ "cl_fx.lua the wall spark on the blade", "cl_fx.lua the wall spark before him" }) do
				local r = town() place(n)(r)
				for _, c in ipairs(r.calls) do check.eq(c:find("whitelist", 1, true), nil, n) end check.eq(r.set, nil, n .. ": no wall of the town is asked")
			end
			local r = town() check.eq(place("sh_move.lua the blade's line")(r), "map") check.eq(#r.calls, 1)
			local tr, kind = r.KH.MapLine({ start = V(0, 0, 0), endpos = V(100, 0, 0), town = "camera" }, ME) check.eq(tr.Hit, false) check.eq(kind, nil)
		end
	end)
	GROUND.kh2sora_townground, ME.kh2sora_townplain = nil, nil
	if not ok then error(err, 0) end
end)
check.run("the spark of a rebound from marked ground (a low air swing): on the ground before him, not in the air and not on a house three blades away", function()
	local function spark(r) -- -> how, where
		return cut(r, "cl_fx.lua", "local function wallSpark(", "\tkeySpark(", "return how, pos, yaw end return wallSpark", { Units = units, FxPick = { BELOW = Pick.BELOW, from_below = Pick.from_below, WALL_REACH = 80, GUARD_UP = 40, wall_yaw = function() return "the wall's" end },
			yawOf = function() return 0 end, Angle = function() return { Forward = function() return V(1, 0, 0) end } end, dbg = function() end })(ME, 1)
	end
	local function town(wall) -- ground at z = 30 (his feet, ME at 10,20,30, stand on it), a house at x = wall
		local r = walled(realm(), { attack = true })
		r.KH.TownRay = function(_, a, b)
			local best, n = nil, nil
			if b.x > a.x and a.x < wall and b.x >= wall then best, n = (wall - a.x) / (b.x - a.x), { "w", -1, 0, 0 } end
			local z = a.z > 30 and b.z < 30 and (a.z - 30) / (a.z - b.z)
			if z and (not best or z < best) then best, n = z, { "g", 0, 0, 1 } end
			if best then return best, unpack(n) end
		end
		return r
	end
	local how, pos, yaw = spark(town(1000))
	check.eq(how, "ground") check.eq(pos.z, 30) check.eq(pos.x > 20 and pos.x < 90, true, pos.x) check.eq(yaw, 180, "a floor has no way it looks: towards him")
	how, pos = spark(town(200)) check.eq(how, "ground", "the house is farther than his blade") check.eq(pos.z, 30)
	how, pos, yaw = spark(town(60)) check.eq(how, "facing") check.eq(pos.x, 60) check.eq(yaw, "the wall's")
	-- the stage's edge, 35 high, under his blade (live 2026-12-24: the spark hung over it)
	local e = walled(realm(), { attack = true })
	e.KH.TownRay = function(_, a, b)
		local t = b.x > a.x and a.x < 60 and b.x >= 60 and (60 - a.x) / (b.x - a.x)
		if t and a.z + (b.z - a.z) * t < 45 then return t, "w", -1, 0, 0 end
	end
	how, pos, yaw = spark(e) check.eq(how, "front") check.eq(pos.x, 60) check.eq(pos.z < 45, true) check.eq(yaw, "the wall's")
	local r = realm({ map = at(0.9, "wall") }) check.eq(spark(r), "facing", "another map: as before") check.eq(#r.calls, 1)
end)
check.run("the blade's line: the grip behind a wall (he stands nearer than KH2's Sora can): once more from his body's axis; the answer names the wall's kind", function()
	local function line(r, x) return cut(r, "sh_move.lua", "local function wallTrace(", "\nCV.Combat = ", "return wallTrace", { M = flat, KeybladesW = {},
		Blade = { seg = function() return V(20, 0, 40), V(80, 0, 40) end, world_point = function(p, at) return V(p.x + at.x, p.y + at.y, p.z + at.z) end } })(ME, V(x, 0, 0), 0, "a300", 5) end
	local r = walled(realm(), { attack = true })
	local tr, kind = line(r, 0)
	check.eq(tostring(tr.HitPos), "50,0,40") check.eq(kind, "w") check.eq(#r.calls, 1)
	r = walled(realm(), { attack = true })
	tr, kind = line(r, 35) -- the grip at 55
	check.eq(#r.calls, 2) check.eq(tr.Hit, true) check.eq(tostring(tr.HitPos), "50,0,40") check.eq(kind, "w")
	r = realm({ map = at(0.5, "wall") })
	tr, kind = line(r, 0)
	check.eq(tr.who, "wall") check.eq(kind, nil, "a map's own wall has no mark")
end)

-- ------------------------------------------------------------------ 3. nobody else
-- file -> { how many, why }: names of map masks and brush solids that do not have to know our ground
local MAY = {
	["sh_mapask.lua"] = { 2, "the one place" },
	["core/shots.lua"] = { 1, "Shots.stops: what of the things ends a bullet; the map and our walls: MapLine (town = attack)" },
	["sh_move.lua"] = { 1, "an NPC pushed aside: his own mask, given to MapHull" },
	["sv_town.lua"] = { 1, "how high the test command's area stands on another map: asked before our ground is there, and the one just taken away must not answer" },
	["sv_mobworld.lua"] = { 1, "MobLine: one line for the map, the town's ground and what players have put there (its filter says which)" },
	["sh_debug.lua"] = { 1, "liftFor: a brush's own model for the test lift, no trace" },
}
check.run("BRUSHONLY and SOLID_BSP stand nowhere else", function()
	local n, seen = 0, {}
	for _, dir in ipairs({ "", "core/", "core/bdxcall/", "../entities/", "../autorun/", "../weapons/" }) do
		local h = io.popen('dir /b "' .. (LUA .. dir):gsub("/", "\\") .. '*.lua"')
		for f in h:lines() do
			f = dir .. f:gsub("\r", "")
			local s, c = assert(slurp(LUA .. f)):gsub("%-%-[^\n]*", ""), 0
			for name in s:gmatch("[%w_]+") do if name:find("BRUSHONLY", 1, true) or name == "SOLID_BSP" then c = c + 1 end end
			check.eq(c, MAY[f] and MAY[f][1] or 0, f .. ": ask KH2Sora.MapLine / MapHull (sh_mapask.lua), or say here why not")
			n = n + 1
			seen[dir] = true
		end
		h:close()
		check.eq(seen[dir], true, "files in " .. dir)
	end
	check.eq(n > 200, true, "the scan found the addon's files: " .. n)
end)
check.run("the file is sent and read in both realms before its users", function()
	local init = slurp(LUA .. "../autorun/kh2sora_init.lua")
	for _, f in ipairs({ "core/mapask.lua", "sh_mapask.lua" }) do check.eq(init:find('AddCSLuaFile("kh2sora/' .. f .. '")', 1, true) ~= nil, true, f) end
	local at = assert(init:find('\ninclude("kh2sora/sh_mapask.lua")', 1, true))
	for _, f in ipairs({ "sh_limit.lua", "sh_move.lua", "sh_debug.lua", "sv_magic.lua", "cl_fx.lua" }) do check.eq(at < init:find('include("kh2sora/' .. f .. '")', 1, true), true, f) end
end)
