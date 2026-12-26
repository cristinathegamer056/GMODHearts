-- sv_townnav.lua (KH2Sora.TownNav) with a made-up navmesh library: only our map, only where there is no navmesh, never saved, in pieces
local check = require("lib.check")
local R = require("lib.town_rooms")
local Nav = require("kh2sora.core.townnav")
local FILE = "addon/kh2sora/lua/kh2sora/sv_townnav.lua"
local function truthy(v, m) check.eq(not not v, true, m) end
local function room(size) return R.new():floor(0, 0, size, size, 0):ring(0, 0, size, size, 0, 200):box(size / 2, size / 2, size / 2 + 60, size / 2 + 60, 0, 40):entry(100, 100).t end

local function world(o)
	o = o or {}
	local w = { all = {}, ids = 0, now = 0, hooks = {}, logs = {}, loaded = o.loaded, tick = 0.01 }
	local Area = {}
	Area.__index = Area
	function Area:IsValid() return not self.gone end
	function Area:GetID() assert(not self.gone, "NULL area"); return self.id end
	function Area:SetCorner(k, v) assert(not self.gone); self.corner[k] = v end
	function Area:ConnectTo(b) assert(not self.gone and not b.gone); self.to[#self.to + 1] = b end
	function Area:IsConnectedAtSide(b, side) return (o.side or side) == side end
	function Area:Remove() assert(not self.gone, "removed twice"); self.gone = true; w.all[self.id] = nil end
	function w.area(a, b)
		w.ids = w.ids + 1
		local n = setmetatable({ id = w.ids, a = a, b = b, corner = {}, to = {} }, Area)
		w.all[n.id] = n
		return n
	end
	function w.list()
		local l = {}
		for i = 1, w.ids do if w.all[i] then l[#l + 1] = w.all[i] end end
		return l
	end
	local env = { SERVER = o.client == nil, KH2Sora = { Log = function(f, ...) w.logs[#w.logs + 1] = f:format(...) end }, include = function(p) return p:find("townnav") and Nav end,
		Vector = function(x, y, z) return { x = x, y = y, z = z } end,
		SysTime = function() w.now = w.now + (o.cost or 0.0001); return w.now end, -- each look at the clock: a tenth of a millisecond went by
		game = { GetMap = function() return o.map or "gm_twilight_town" end },
		hook = { Add = function(ev, id, f) w.hooks[ev .. "/" .. id] = f end, Remove = function(ev, id) w.hooks[ev .. "/" .. id] = nil end },
		navmesh = { IsLoaded = function() return w.loaded or false end, GetAllNavAreas = w.list,
			CreateNavArea = function(a, b) if o.none then return nil end; if o.bad and w.ids >= o.bad then o.bad = nil; error("engine says no") end; return w.area(a, b) end } }
	env.print = function(s) w.logs[#w.logs + 1] = s end
	w.env = setmetatable(env, { __index = _G })
	local f = assert(loadfile(FILE)); setfenv(f, w.env); f()
	w.TownNav = w.env.KH2Sora.TownNav
	function w.run(most) -- ticks until it has nothing to do
		for n = 0, most or 5000 do
			local f2 = w.hooks["Think/kh2sora_townnav"]
			if not f2 then return n end
			local t0 = w.now
			f2()
			w.longest = math.max(w.longest or 0, w.now - t0)
		end
		error("it never ends")
	end
	return w
end

check.run("our map: the areas stand after some ticks, each a small piece of work, at the area's place, joined both ways", function()
	local w = world()
	local t = room(1000)
	check.eq(w.TownNav(t, { 5000, -200, 8 }), true)
	check.eq(#w.list(), 0, "nothing in the call itself: the map start is not held up")
	local ticks = w.run()
	truthy(ticks > 10, ticks .. " ticks"); truthy(w.longest < 0.003, "longest " .. w.longest)
	local areas, links = Nav.areas(t)
	local l = w.list()
	check.eq(#l, #areas)
	local joined = 0
	for i, a in ipairs(areas) do
		check.eq(l[i].a.x, a[1] + 5000); check.eq(l[i].a.y, a[2] - 200); check.eq(l[i].a.z, a[5] + 8); check.eq(l[i].b.x, a[3] + 5000); check.eq(l[i].b.z, a[8] + 8)
		local ne, sw = l[i].corner[1], l[i].corner[3]
		check.eq(ne.x, a[3] + 5000); check.eq(ne.y, a[2] - 200); check.eq(ne.z, a[6] + 8)
		check.eq(sw.x, a[1] + 5000); check.eq(sw.y, a[4] - 200); check.eq(sw.z, a[7] + 8)
		joined = joined + #l[i].to
	end
	check.eq(joined, #links)
	check.eq(#w.logs, 1); truthy(w.logs[1]:find("TOWN nav areas=" .. #areas .. " links=" .. #links, 1, true), w.logs[1]); truthy(w.logs[1]:find("wrong=0", 1, true))
end)

check.run("another map, no table, the client: no hook, no line, nothing", function()
	local w = world({ map = "gm_construct" })
	check.eq(w.TownNav(room(400), { 0, 0, 0 }), false); check.eq(w.TownNav(nil), false)
	check.eq(next(w.hooks), nil); check.eq(#w.logs, 0)
	w = world(); check.eq(w.TownNav(nil), false); check.eq(next(w.hooks), nil)
	check.eq(world({ client = true }).TownNav, nil)
end)

check.run("a navmesh is there, of a file or made by somebody: ours stays away", function()
	local w = world(); w.loaded = true; w.area({}, {})
	w.TownNav(room(400)); w.run()
	check.eq(#w.list(), 1); truthy(w.logs[1]:find("TOWN nav none why=navmesh", 1, true), w.logs[1])
	w = world(); w.area({}, {}); w.TownNav(room(400)); w.run()
	check.eq(#w.list(), 1); check.eq(#w.logs, 1)
	w = world(); w.TownNav(room(400)); w.hooks["Think/kh2sora_townnav"](); w.area({}, {}); w.run() -- while ours is being counted out
	check.eq(#w.list(), 1)
end)

check.run("navmesh.IsLoaded() says yes since our own areas are there: another day's come all the same, and again after none", function()
	local w = world()
	local make = w.env.navmesh.CreateNavArea
	w.env.navmesh.CreateNavArea = function(a, b) w.loaded = true return make(a, b) end
	w.TownNav(room(600)); w.run()
	w.TownNav(room(1000)); w.run(); check.eq(#w.list(), #(Nav.areas(room(1000))), "another day")
	w.TownNav(nil); w.run(); check.eq(#w.list(), 0)
	w.TownNav(room(600)); w.run(); check.eq(#w.list(), #(Nav.areas(room(600))), "after none")
end)

check.run("the same ground again (clean up): nothing is done; another day: the old ones go, the new ones come; off: all go", function()
	local w = world()
	local a, b = room(600), room(1000)
	w.TownNav(a); w.run()
	local first = w.list()[1]
	check.eq(w.TownNav(a), true); check.eq(next(w.hooks), nil); check.eq(w.list()[1], first)
	w.TownNav(b); w.run()
	truthy(first.gone); check.eq(#w.list(), #(Nav.areas(b)))
	w.TownNav(a); w.hooks["Think/kh2sora_townnav"](); w.TownNav(b); w.run() -- changed his mind half way
	check.eq(#w.list(), #(Nav.areas(b)))
	w.TownNav(nil); w.run()
	check.eq(#w.list(), 0)
	w.TownNav(b); w.run(); check.eq(#w.list(), #(Nav.areas(b)))
	for _, x in ipairs(w.list()) do x:Remove() end -- navmesh.Reset by somebody
	w.TownNav(b); w.run(); check.eq(#w.list(), #(Nav.areas(b)), "made again")
	local mine = w.list()[1]
	w.area({}, {}); w.TownNav(nil); w.run(); truthy(mine.gone); check.eq(#w.list(), 1, "only ours are taken away")
end)

check.run("an error in it: one line, no half navmesh, no hook; an area the engine refuses: the others stand", function()
	local w = world({ bad = 2 })
	w.TownNav(room(1000)); w.run()
	check.eq(#w.list(), 0); check.eq(next(w.hooks), nil); check.eq(#w.logs, 1); truthy(w.logs[1]:find("engine says no", 1, true), w.logs[1])
	w = world({ none = true })
	w.TownNav(room(1000)); w.run()
	truthy(w.logs[1]:find("areas=0 links=0", 1, true), w.logs[1])
end)

check.run("a link the engine puts on another side is counted", function()
	local w = world({ side = 9 })
	w.TownNav(room(600)); w.run()
	truthy(w.logs[1]:find("wrong=" .. #select(2, Nav.areas(room(600))), 1, true), w.logs[1])
end)

check.run("never saved, never loaded, never reset; the map's name is the town's", function()
	local f = assert(io.open(FILE)); local s = f:read("*a"); f:close()
	s = s:gsub("%-%-[^\n]*", "")
	for name in s:gmatch("navmesh%.(%w+)") do truthy(name == "CreateNavArea" or name == "GetAllNavAreas", name) end
	truthy(not s:find("ConsoleCommand", 1, true))
	truthy(s:find('MAP = "' .. require("kh2sora.core.town").MAP .. '"', 1, true))
end)
