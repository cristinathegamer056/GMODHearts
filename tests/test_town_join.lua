-- All of Twilight Town together: every town file the loader names, in its order, on a server and a client (lib/town_stub.lua `all`), on a made-up room with
-- a made-up picture. Each part has tests of its own; here only what one part has to do for another, and that nothing is left when the town goes.
--   KH2SORA_TOWN_GEN=<addon>/lua/kh2sora/gen   also puts a player's own two days through the whole chain (never in git); without it that test says SKIP
local check = require("lib.check")
local Stub = require("lib.town_stub")
local Room = require("lib.town_room")
local GenLoad = require("kh2sora.core.genload")
local V = Stub.V
local GROUND, PICTURE = "kh2sora/gen/town_tt04.lua", "kh2sora/gen/town_tt04_pic.lua"

local TRI = { 0, 0, 0, 0, 0, 255, 128, 64, 255, 3200, 0, 0, 4096, 0, 255, 255, 255, 255, 0, 3200, 3200, 0, 2048, 255, 255, 255, 255 }
local REST = { 1, 1, 1, 0, 0, 0, 0, 0, 0 }
local function picture(o)
	o = o or {}
	local light = {}
	for i = 1, 16 do light[i] = { 128, 128, 128, 60 } end
	light[2] = { 64, 128, 128, 60 } -- the room's light face names number 1
	return { v = 1, key = o.key or "tt04", light = light, haze = { r = 100, g = 50, b = 20, near = 0, far = 1000, ends = { 204, 255 } },
		sky = { { mat = "sky/dome", how = "solid", u = 0, v = 0, tris = TRI } },
		layers = { { cell = "q1", mat = "town/house", how = "solid", order = 1, tris = TRI }, { cell = "q1", mat = "town/glass", how = "alpha", order = 2, tris = TRI } },
		objects = o.objects or { models = { { lists = { { mat = "town/train", how = "solid", bone = 1, tris = TRI } } }, { lists = { { mat = "town/cloth", how = "cut", on = { 1, 1, 2 }, tris = TRI } } } },
			things = { { model = 1, at = { 1, 1, 1, 0, 0, 0, 700, 0, 100 }, start = 0, length = 0, bones = { { parent = 0, rest = REST, curves = {} } } },
				{ model = 2, at = { 1, 1, 1, 0, 0, 0, 200, 0, 0 }, start = 0, length = 0, bones = { { parent = 0, rest = REST, curves = {} }, { parent = 1, rest = REST, curves = {} } } } } } }
end
local function disk(o) return { [GROUND] = Room.text(Room.room()), [PICTURE] = Room.text(picture(o)) } end

-- ---- a server and a client; the client's entities follow the server's
local function world(o)
	o = o or {}
	local W = Stub.new({ all = true, map = o.map, cv = o.cv, most = o.most, disk = o.disk or disk(), floor = o.floor })
	local C = Stub.new({ all = true, server = false, map = o.map, cv = o.cv, most = o.most, net = W.net, disk = o.his or o.disk or disk() })
	local T = { W = W, C = C, S = C.screen, copies = {} }
	C.player({ x = 0, y = 300, z = 0 })
	function T.server(n) W.use() W.tick(n or 1) W.run("Think") end
	local function follow() -- what the network does
		C.use()
		local there = {}
		for _, e in ipairs(W.pieces()) do
			there[e] = true
			if not T.copies[e] then
				local c = ents.Create("kh2sora_town")
				for k, v in pairs(e.nw) do c.nw[k] = v end
				c.pos = e.pos
				c:Spawn()
				T.copies[e] = c
			end
		end
		for e, c in pairs(T.copies) do if not there[e] then c:Remove() T.copies[e] = nil end end
	end
	function T.draw()
		C.use() T.S.clear() T.S.frame = T.S.frame + 1
		C.run("SetupWorldFog") C.run("PostDraw2DSkyBox")
		for _, e in ipairs(C.pieces()) do e:Draw() end
		C.run("PostDrawOpaqueRenderables")
		C.run("PreDrawTranslucentRenderables", false, true, false)
		for _, e in ipairs(C.pieces()) do e:DrawTranslucent() end
		C.run("HUDPaint") C.run("PostDrawHUD")
		check.eq(T.S.balanced(), true, "the engine's state is given back")
	end
	function T.frames(n)
		for _ = 1, n or 1 do
			T.server() follow() C.tick()
			for _, e in ipairs(C.pieces()) do e:Think() end
			C.run("Think") T.draw()
		end
	end
	return T
end
local function said(W, pat) local n = 0 for _, l in ipairs(W.logs) do if l:find(pat) then n = n + 1 end end return n end
local function names(S) local t = {} for i, d in ipairs(S.drawn) do t[i] = d.mat end return table.concat(t, " ") end
local function none(T, what) -- nothing is left on either side
	for side, W in pairs({ server = T.W, client = T.C }) do
		W.use()
		check.eq(W.count(), 0, what .. ": hooks, " .. side) check.eq(#W.timers, 0, what .. ": timers, " .. side) check.eq(#W.pieces(), 0, what .. ": pieces, " .. side)
		check.eq(W.KH2Sora.TownArea(), nil, what .. ": area, " .. side)
		W.asked = {} W.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }) check.eq(#W.asked, 1, what .. ": one call for the map, " .. side)
	end
	check.eq(T.S.alive, 0, what .. ": meshes") check.eq(T.S.floor.hid, false, what .. ": the map's floor") check.eq(T.S.lit, false, what .. ": light")
	check.eq(T.C.KH2Sora.TownLight, nil, what) check.eq(T.C.KH2Sora.TownUnlight, nil, what) check.eq(T.W.screen.navs(), 0, what .. ": areas for NextBots")
end
local function hooks(W) local t = {} for ev, l in pairs(W.hooks) do for id in pairs(l) do t[#t + 1] = ev .. "/" .. id end end table.sort(t) return table.concat(t, " ") end

check.run("the loader names every file of the town, each realm in a working order", function()
	check.eq(table.concat(Stub.files(true), " "), "kh2sora/sh_mapask.lua kh2sora/sh_town.lua kh2sora/sh_towntram.lua kh2sora/sv_townnav.lua kh2sora/sv_townarena.lua kh2sora/sv_townload.lua kh2sora/sv_towntram.lua kh2sora/sv_town.lua kh2sora/sv_mobtown.lua")
	check.eq(table.concat(Stub.files(false), " "), "kh2sora/sh_mapask.lua kh2sora/sh_town.lua kh2sora/sh_towntram.lua kh2sora/cl_towntram.lua kh2sora/cl_townobj.lua kh2sora/cl_town.lua kh2sora/cl_townsky.lua kh2sora/cl_townshadow.lua kh2sora/cl_townglow.lua kh2sora/cl_townfx.lua kh2sora/cl_townorder.lua kh2sora/cl_townarena.lua kh2sora/cl_townload.lua kh2sora/cl_towndoor.lua kh2sora/cl_townexit.lua kh2sora/cl_townname.lua")
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")) local src = f:read("*a") f:close()
	local h, n = io.popen('dir /s /b "addon\\kh2sora\\lua\\kh2sora\\*town*.lua"'), 0
	for p in h:lines() do
		p = p:gsub("\r", ""):gsub("\\", "/"):match("/lua/(kh2sora/.*)$")
		if not p:find("/gen/", 1, true) then
			n = n + 1
			check.eq(src:find('AddCSLuaFile("' .. p .. '")', 1, true) ~= nil, not p:find("/sv_", 1, true) and p ~= "kh2sora/core/townnav.lua" and p ~= "kh2sora/core/townday.lua", p .. " is sent, or stays on the server")
		end
	end
	h:close()
	check.eq(n, 40)
end)

check.run("the whole town: ground on both sides, houses, sky, haze, trains, cloths, figures, exits, NextBots; off: nothing is left", function()
	local T = world()
	local W, C, S = T.W, T.C, T.S
	T.frames(30)
	check.eq(#C.pieces(), #W.pieces()) for _, e in ipairs(C.pieces()) do check.eq(e.built, true) end
	check.eq(names(S), "sky/dome town/house town/train town/glass", table.concat(C.logs, "\n")) check.eq(S.drawn[1].sky, true) check.eq(S.drawn[2].sky, false) check.eq(S.cloth, 3)
	check.eq(S.fog.to, 1000) check.eq(S.floor.hid, true)
	check.eq(said(C, "^TOWN picture key=tt04 lists=2") + said(C, "^TOWN sky layers=1 haze=0.20 colours=16, faces=1$") + said(C, "^TOWN moving things=2 left=0$"), 3, table.concat(C.logs, "\n"))
	check.eq(said(W, "^TOWN nav areas=") + said(W, "wrong=0"), 2) check.eq(W.screen.navs() > 0, true)
	for _, L in ipairs({ W, C }) do L.use() L.asked = {} L.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }) check.eq(L.asked[2], #W.pieces(), "our ground is the map") end
	C.use()
	local me = C.players[1]
	me.pos = V(-300, -300, 0) check.eq(C.KH2Sora.TownLight(me), true) check.near(S.lit[1], 0.5 ^ 2.2, 1e-9, "the light face of the ground's own table") C.KH2Sora.TownUnlight()
	check.eq(#S.text, 0) me.pos = V(Room.HALF - 50, 100, 0) T.frames(10) check.eq(S.text[1], "This way is closed right now.", "at a closed way out")
	W.use() W.set("kh2sora_feature_town", "0") T.frames(120)
	none(T, "off")
	W.use() W.set("kh2sora_feature_town", "1") T.frames(30) check.eq(names(S), "sky/dome town/house town/train town/glass", "on again")
end)

check.run("another map, and our own with the switch 0: no hook, no file, no mesh, no line, one trace", function()
	for name, o in pairs({ map = { map = "gm_construct" }, off = { cv = { kh2sora_feature_town = "0" } } }) do
		local T = world(o)
		check.eq(T.W.count() + T.C.count(), 0, name)
		T.frames(20)
		none(T, name) check.eq(T.W.reads + T.C.reads, 0, name .. ": files") check.eq(#T.W.logs + #T.C.logs, 0, name) check.eq(T.S.made, 0, name) check.eq(next(T.W.net), nil, name)
	end
end)

check.run("a Limit makes the town darker once: houses and trains by themselves, the haze with them; the sky is under the dark picture, figures stay", function()
	local T = world()
	T.frames(30)
	T.C.KH2Sora.MapDim = function() return 0.5, 0.5, 0.5 end -- cl_limit.lua: it has darkened what was drawn before the first entity, so the sky
	T.draw()
	local once = 0.5 ^ (1 / 2.2)
	check.eq(T.S.drawn[1].mat, "sky/dome") check.eq(T.S.drawn[1].tint, 1)
	for i = 2, 4 do check.near(T.S.drawn[i].tint, once, 1e-9, T.S.drawn[i].mat) end
	check.near(T.S.mats["town/cloth"]["$color2"], once, 1e-9)
	check.eq(T.S.fog.r, 50) check.eq(T.S.fog.g, 25)
	T.C.players[1].pos = V(300, 300, 0) T.C.KH2Sora.TownLight(T.C.players[1]) check.eq(T.S.lit[1], 1, "a figure is no part of the map")
	T.C.KH2Sora.TownUnlight()
	T.C.KH2Sora.MapDim = function() return nil end T.draw() check.eq(T.S.drawn[2].tint, 1)
end)

check.run("the test command on another map: ground, picture, trains, light, exits all stand where the area stands; its floor is not hidden", function()
	local T = world({ map = "gm_flatgrass", floor = -12800, cv = { kh2sora_feature_town = "0", kh2sora_debug_tools = "1" } })
	local W, C, S = T.W, T.C, T.S
	local z = -12800 + 3000
	W.use() W.command("kh2sora_dbg_town", W.player({ host = true }), "1")
	S.eye = V(0, 0, z + 64)
	C.players[1].pos = V(-300, -300, z)
	T.frames(30)
	check.eq(names(S), "sky/dome town/house town/train town/glass") check.eq(S.drawn[2].z, z) check.eq(S.drawn[3].z, z + 100)
	check.eq(S.floor.hid, false, "another map's brushes")
	C.KH2Sora.TownLight(C.players[1]) check.near(S.lit[1], 0.5 ^ 2.2, 1e-9) C.KH2Sora.TownUnlight()
	C.players[1].pos = V(Room.HALF - 50, 100, 0) T.frames(10) check.eq(#S.text, 0) C.players[1].pos = V(Room.HALF - 50, 100, z) T.frames(10) check.eq(#S.text, 1)
	check.eq(W.screen.navs(), 0, "NextBots' areas only on our own map")
	W.use() W.command("kh2sora_dbg_town", W.players[1], "0") T.frames(120)
	none(T, "test command")
end)

check.run("'Clean up everything': the same town, nothing is built or counted again", function()
	local T = world()
	T.frames(30)
	local made, reads, navs = T.S.made, T.C.reads, T.W.screen.navs()
	T.W.use() T.W.cleanup() T.frames(30)
	check.eq(T.S.made, made) check.eq(T.C.reads, reads) check.eq(T.W.screen.navs(), navs) check.eq(said(T.W, "^TOWN nav areas="), 1)
	check.eq(names(T.S), "sky/dome town/house town/train town/glass") check.eq(T.S.floor.hid, true) check.eq(T.C.count("HUDPaint"), 2, "the exits' line and the places' names still work")
	for _, W in ipairs({ T.W, T.C }) do W.use() W.asked = {} W.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }) check.eq(W.asked[2], #T.W.pieces(), "only the new pieces") end
end)

check.run("another day: ground, houses, sky, haze, trains, light, exits and NextBots' areas all change with it, on both sides; the music has no gap; nothing of the old day stays", function()
	local function rename(t, day) -- the second day's picture: other names, one list more, another haze
		t.key, t.haze.far = "tt05", 2000
		t.sky[1].mat, t.layers[1].mat, t.layers[2].mat = "sky/" .. day, "town/stage", "town/flags"
		t.layers[3] = { cell = "q2", mat = "town/lamps", how = "solid", order = 3, tris = TRI }
		t.objects.models[1].lists[1].mat = "town/tram"
		return t
	end
	local d = disk()
	d["kh2sora/gen/town_tt05.lua"] = Room.text(Room.room({ key = "tt05", high = 35 }))
	d["kh2sora/gen/town_tt05_pic.lua"] = Room.text(rename(picture(), "evening"))
	local T = world({ disk = d })
	local W, C, S = T.W, T.C, T.S
	W.use() W.player({ x = 0, y = 0, z = 0, host = true })
	T.frames(30)
	check.eq(names(S), "sky/dome town/house town/train town/glass") local alive, one = S.alive, W.screen.navs()
	local function turn(day)
		W.use() W.command("kh2sora_set_town_day", W.players[1], day)
		for _ = 1, 60 do T.frames(1) C.use() check.eq(C.KH2Sora.TownArea() ~= nil, true, "the town is there in every picture") end
	end
	turn("1")
	check.eq(names(S), "sky/evening town/stage town/lamps town/tram town/flags", table.concat(C.logs, "\n")) check.eq(S.fog.to, 2000) check.eq(S.floor.hid, true) check.eq(S.alive, alive + 1)
	check.eq(#C.pieces(), #W.pieces()) for _, e in ipairs(C.pieces()) do check.eq(e.built, true) check.eq(e:GetKey(), "tt05") end
	check.eq(said(C, "^TOWN picture off why=another day"), 1) check.eq(said(W, "^TOWN nav areas="), 2) check.eq(W.screen.navs() ~= one, true, "the stage has areas of its own")
	check.eq(W.players[1].pos.z, 36) check.eq(#W.asked, 0)
	for _, L in ipairs({ W, C }) do L.use() L.asked = {} L.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }) check.eq(L.asked[2], #W.pieces(), "our traces know the new pieces only") end
	C.use() C.players[1].pos = V(Room.HALF - 50, 100, 0) T.frames(10) check.eq(#S.text, 1, "the ways out") C.players[1].pos = V(0, 300, 0)
	turn("0")
	check.eq(names(S), "sky/dome town/house town/train town/glass") check.eq(S.alive, alive) check.eq(S.fog.to, 1000) check.eq(W.screen.navs(), one)
	-- back and forth faster than it is built: the last one
	for i = 1, 7 do W.use() W.command("kh2sora_set_town_day", W.players[1], tostring(i % 2)) T.frames(i % 3) end
	T.frames(60) check.eq(names(S), "sky/evening town/stage town/lamps town/tram town/flags") check.eq(S.alive, alive + 1)
	W.use() W.set("kh2sora_feature_town", "0") T.frames(120) none(T, "off on the other day")
end)

check.run("damaged trains cost only themselves; a picture of another day: the ground in plain colours, no sky of that day", function()
	for _, bad in ipairs({ { models = {}, things = { 5 } }, { models = 1 }, { models = { { lists = { { mat = "x", how = "solid", bone = 1, tris = { 1, 2 } } } } }, things = {} } }) do
		local T = world({ disk = disk({ objects = bad }) })
		T.frames(30)
		check.eq(names(T.S), "sky/dome town/house town/glass") check.eq(said(T.C, "^TOWN no moving things"), 1) check.eq(said(T.C, "^TOWN no pictures"), 0)
	end
	local T = world({ disk = disk({ key = "tt05" }) })
	T.frames(30)
	check.eq(names(T.S), "kh2sora_town_flat") check.eq(said(T.C, "^TOWN no pictures key=tt04: it is the picture of tt05"), 1, table.concat(T.C.logs, "\n"))
	check.eq(T.C.count("PostDraw2DSkyBox") + T.C.count("SetupWorldFog") + T.C.count("PrePlayerDraw"), 0)
	T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120) none(T, "plain")
end)

check.run("a client without the build, or with another ground: no picture, no line at the exits, no hook but the one that lets him through; the others have theirs", function()
	for name, his in pairs({ none = {}, other = { [GROUND] = Room.text(Room.room({ bench = false })), [PICTURE] = Room.text(picture()) } }) do
		local T = world({ his = his })
		T.frames(30)
		check.eq(#T.S.drawn, 0, name) check.eq(T.S.floor.hid, false, name .. ": he sees the floor he stands on") check.eq(hooks(T.C), "ShouldCollide/kh2sora_town", name) check.eq(T.S.alive, 0, name)
	end
end)

check.run("another screen size, an error in the drawing: the sky goes with the picture and comes back with it", function()
	local T = world()
	T.frames(30)
	T.C.use() T.C.run("OnScreenSizeChanged") check.eq(T.S.alive, 0) check.eq(T.C.count("SetupWorldFog"), 0)
	T.frames(10) check.eq(names(T.S), "sky/dome town/house town/train town/glass") check.eq(T.S.alive, 4)
	local real = render.SetMaterial
	render.SetMaterial = function(m) if m.name == "town/house" then error("the card") end real(m) end
	T.draw() render.SetMaterial = real
	T.frames(10) check.eq(names(T.S), "kh2sora_town_flat") check.eq(T.C.count("PostDraw2DSkyBox"), 0)
end)

check.run("a player's own two days through the whole chain, and from one to the other (KH2SORA_TOWN_GEN)", function()
	local dir = os.getenv("KH2SORA_TOWN_GEN")
	if not dir then return print("SKIP no KH2SORA_TOWN_GEN") end
	local d = {}
	for _, name in ipairs({ "town_tt04.lua", "town_tt04_pic.lua", "town_tt05.lua", "town_tt05_pic.lua" }) do
		local f = assert(io.open(dir .. "/" .. name, "rb"), name) d["kh2sora/gen/" .. name] = f:read("*a") f:close()
		for i = 1, 99 do -- (a large picture comes in parts)
			local part = name:gsub("%.lua$", "_" .. i .. ".lua")
			local p = name:find("_pic", 1, true) and io.open(dir .. "/" .. part, "rb")
			if not p then break end
			d["kh2sora/gen/" .. part] = p:read("*a") p:close()
		end
	end
	for _, key in ipairs({ "tt04", "tt05" }) do for i = 1, 99 do -- (the picture's parts: builder/gmod/towndata.py PART)
		local name = ("town_%s_pic_%d.lua"):format(key, i)
		local f = io.open(dir .. "/" .. name, "rb") if not f then break end
		d["kh2sora/gen/" .. name] = f:read("*a") f:close()
	end end
	local dat = require("lib.town_dat")(dir) -- (the numbers of the pictures are packed: core/townpack.lua)
	local T = world({ disk = d, most = require("kh2sora.core.town").MOST })
	local W, C, S = T.W, T.C, T.S
	C.use() util.Decompress = dat.Decompress _G.file = { Read = dat.Read } KH2Sora.GenLoadCore = GenLoad
	W.use() local host = W.player({ x = 0, y = 0, z = 0, host = true })
	for n, key in ipairs({ "tt04", "tt05", "tt04" }) do
		if n > 1 then
			W.use()
			local t0 = os.clock() W.command("kh2sora_set_town_day", host, tostring((n + 1) % 2)) W.tick(40) -- (the ground comes Load.LEAD s later)
			print(("the change to %s: %.0f ms in 40 ticks"):format(key, (os.clock() - t0) * 1000))
		end
		T.frames(400)
		check.eq(#C.pieces(), #W.pieces()) for _, e in ipairs(C.pieces()) do check.eq(e.built, true) check.eq(e:GetKey(), key) end
		for _, L in ipairs({ W, C }) do for _, l in ipairs(L.logs) do if not l:find("^TOWN built") then print(key .. ": " .. l) end end end
		check.eq(said(C, "^TOWN picture key="), 1) check.eq(said(C, "^TOWN sky layers=%d"), 1) check.eq(said(C, "TOWN no "), 0) check.eq(said(W, "^TOWN nav areas="), 1)
		check.eq(said(C, "TOWN sky off"), 0) check.eq(said(C, "TOWN glow: the lamps"), 0)
		print(("%s: %d pieces, %d meshes, %d draws, %d areas for NextBots"):format(key, #W.pieces(), S.alive, #S.drawn, W.screen.navs()))
		W.logs, C.logs = {}, {}
	end
	W.use() W.set("kh2sora_feature_town", "0") T.frames(120) none(T, "off")
end)

check.run("KH2's attack and camera walls: out of each side's own table, at the area's own place, the same on server and client; not his: the body ground", function()
	local t = Room.room()
	for i = #t.attack, 1, -1 do if t.attack[i][1] == "x" then table.remove(t.attack, i) end end -- the way out is closed for bodies only ..
	t.attack[#t.attack + 1] = { "w", 700, 200, 0, 700, 0, 0, 700, 0, 300, 700, 200, 300 } -- .. and there is a house behind it
	t.camera = { { 0x3F0, 500, 200, 0, 500, 0, 0, 500, 0, 300, 500, 200, 300 } }
	local d = disk() d[GROUND] = Room.text(t)
	local T = world({ disk = d }) T.frames(10)
	local function ask(L, set, x)
		L.use() L.asked = {}
		util.TraceLine = function(a) L.asked[#L.asked + 1] = a.whitelist and "ground" or "map" return { Hit = a.whitelist ~= nil, StartSolid = false, Fraction = a.whitelist and 0.4 or 1, HitPos = a.endpos } end
		return L.KH2Sora.MapLine({ start = V(x or 0, 100, 50), endpos = V(1000, 100, 50), town = set })
	end
	for side, L in pairs({ server = T.W, client = T.C }) do
		local reads = L.reads
		local tr, kind = ask(L, "attack")
		check.eq(tr.HitPos.x, 700, side) check.eq(kind, "w") check.eq(tr.HitNormal.x, -1) check.eq(L.KH2Sora.IsTownGround(tr.Entity), true) check.eq(#L.asked, 1)
		check.eq(L.KH2Sora.TownHides(V(690, 100, 50), V(720, 100, 50)), true, "his hand behind the house's front, " .. side) check.eq(L.KH2Sora.TownHides(V(660, 100, 50), V(690, 100, 50)), false)
		tr, kind = ask(L, "camera") check.eq(tr.HitPos.x, 500, side) check.eq(kind, 0x3F0)
		ask(L, nil) check.eq(table.concat(L.asked, " "), "map ground", "all others: the body ground, " .. side)
		check.eq(L.KH2Sora.TownWalls("roof"), nil, "no walls of that name")
		check.eq(L.reads, reads, "nothing is read again, " .. side)
	end
	T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120)
	for side, L in pairs({ server = T.W, client = T.C }) do
		check.eq(ask(L, "attack").Hit, false, side) check.eq(table.concat(L.asked, " "), "map", "the town is gone: one call, " .. side) check.eq(L.KH2Sora.TownWalls("camera"), nil) check.eq(L.KH2Sora.TownHides(V(690, 100, 50), V(720, 100, 50)), false)
	end
	local other = disk() other[GROUND] = Room.text(Room.room({ bench = false }))
	T = world({ disk = d, his = other }) T.frames(10)
	T.C.use() check.eq(T.C.KH2Sora.TownWalls("attack"), nil, "his table is not the server's: no walls out of it")
	ask(T.C, "attack") check.eq(table.concat(T.C.asked, " "), "map")
	-- the test command: 3,000 u over another map's ground
	T = world({ disk = d, map = "gm_construct", cv = { kh2sora_debug_tools = "1" } })
	T.W.use() T.W.command("kh2sora_dbg_town", nil, "1") T.frames(10)
	T.W.use() local z = select(3, T.W.KH2Sora.TownArea()).z
	check.eq(z ~= 0, true) check.eq(ask(T.W, "attack").Hit, false, "nothing down there")
	check.eq(select(2, T.W.KH2Sora.TownRay("attack", V(0, 100, z + 50), V(1000, 100, z + 50))), "w", "but up there")
end)

check.run("all together: a player whose build has another stage, the change of the day, KH2's walls of each day, on both sides; one with both days beside him", function()
	local function walls(t, x, cam) -- the way out is closed for bodies only, a house behind it at x, the camera's wall at cam
		for i = #t.attack, 1, -1 do if t.attack[i][1] == "x" then table.remove(t.attack, i) end end
		t.attack[#t.attack + 1] = { "w", x, 200, 0, x, 0, 0, x, 0, 300, x, 200, 300 }
		t.camera = { { 0x3F0, cam, 200, 0, cam, 0, 0, cam, 0, 300, cam, 200, 300 } }
		return Room.text(t)
	end
	local d, his = disk(), disk()
	local PIC5, G5 = "kh2sora/gen/town_tt05_pic.lua", "kh2sora/gen/town_tt05.lua"
	d[GROUND], d[G5], d[PIC5] = walls(Room.room(), 700, 500), walls(Room.room({ key = "tt05", high = 35 }), 800, 550), Room.text(picture({ key = "tt05" }))
	his[GROUND], his[G5], his[PIC5] = d[GROUND], walls(Room.room({ key = "tt05", high = 40 }), 900, 450), d[PIC5]
	for name, build in pairs({ both = d, other = his }) do
		local T = world({ disk = d, his = build })
		local W, C, S = T.W, T.C, T.S
		W.use() local host, him = W.player({ x = 300, y = 400, host = true }), W.player({ x = 0, y = 0, has = false })
		local me = C.players[1] me.nw2 = him.nw2
		host.has = "tt04:" .. W.net[GROUND] .. " tt05:" .. W.net[G5]
		local function go(n) for _ = 1, n do T.frames(1) local w = C.cv.kh2sora_town_has if w and w ~= "" then him.has = w end end end
		local function ask(L, who, set) -- -> where it ends, how many traces, the wall's kind
			L.use() L.asked = {}
			util.TraceLine = function(a) L.asked[#L.asked + 1] = 1 return { Hit = false, StartSolid = false, Fraction = 1, HitPos = a.endpos } end
			local tr, kind = L.KH2Sora.MapLine({ start = V(0, 100, 50), endpos = V(1000, 100, 50), town = set, mask = MASK_SOLID, filter = function() return true end }, who)
			return tr.HitPos.x, #L.asked, kind
		end
		local function day(n, plain)
			local x, cam = n == 1 and 800 or 700, n == 1 and 550 or 500
			check.eq(W.KH2Sora.TownPlain(host), false) check.eq(W.KH2Sora.TownPlain(him), plain, name .. " day " .. n) check.eq(C.KH2Sora.TownPlain(me), plain, name .. " on his PC, day " .. n)
			check.eq(ask(W, host, "attack"), x) check.eq(ask(W, host, "camera"), cam) check.eq(select(3, ask(W, host, "attack")), "w")
			for side, p in pairs({ [W] = him, [C] = me }) do
				local at, n1 = ask(side, p, "attack") check.eq(at, plain and 1000 or x, name .. " day " .. n) check.eq(n1, 1)
				check.eq(ask(side, p, "camera"), plain and 1000 or cam)
				check.eq(side.KH2Sora.TownHides(V(x - 10, 100, 50), V(x + 10, 100, 50), p), not plain, "his hand")
			end
			W.use() check.eq(W.KH2Sora.TownHides(V(x - 10, 100, 50), V(x + 10, 100, 50), host), true)
			T.draw()
			check.eq(names(S), plain and "" or "sky/dome town/house town/train town/glass", name .. " day " .. n) check.eq(S.floor.hid, not plain) check.eq(S.text[1], plain and "Run Setup to see Twilight Town" or nil)
			check.eq(C.count("SetupWorldFog"), plain and 0 or 1)
			me.pos = V(Room.HALF - 50, 100, 0) go(10)
			local exit = false for _, l in ipairs(S.text) do exit = exit or l:find("closed right now", 1, true) ~= nil end
			check.eq(exit, not plain, "the line at the ways out, " .. name .. " day " .. n) me.pos = V(0, 300, 0) go(64 * 24)
		end
		go(30) him.on = W.pieces()[1] day(0, false)
		him.moved = nil him.pos = V(0, 0, 0)
		W.use() W.command("kh2sora_set_town_day", host, "1") go(60) day(1, name == "other")
		check.eq(him.pos.z, name == "other" and 0 or 36, "lifted, or left on the plain floor")
		W.use() W.command("kh2sora_set_town_day", host, "0") go(60) day(0, false)
		W.use() W.set("kh2sora_feature_town", "0") T.frames(120) none(T, name)
	end
end)

check.run("docs/SETTINGS.md names every setting of the town", function()
	local function slurp(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
	local doc, n = slurp("docs/SETTINGS.md"), 0
	for _, p in ipairs({ "autorun/kh2sora_init.lua", "kh2sora/sh_town.lua", "kh2sora/sv_town.lua", "kh2sora/cl_town.lua", "kh2sora/cl_townsky.lua", "kh2sora/cl_townshadow.lua", "kh2sora/cl_townobj.lua", "kh2sora/cl_townexit.lua", "kh2sora/cl_music.lua" }) do
		local src = slurp("addon/kh2sora/lua/" .. p):gsub("CreateClientConVar%(HAS,", 'CreateClientConVar("kh2sora_town_has",')
		for name in src:gmatch('Create%a*ConVar%("(kh2sora_[%w_]*town[%w_]*)"') do
			if not name:find("^kh2sora_test_") then n = n + 1 check.eq(doc:find("`" .. name .. "`", 1, true) ~= nil, true, name) end -- (a developer's)
		end
	end
	check.eq(n, 7)
end)
