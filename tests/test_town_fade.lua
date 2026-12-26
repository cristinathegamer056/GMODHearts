-- The short dark over a change of the Sandlot's day (sv_town.lua, cl_townload.lua; rules: core/townload.lua): a server and three clients under lib/town_stub.lua, on
-- made-up rooms. In every picture of every client: the town, or black. One area alone and several.
local check = require("lib.check")
local Stub = require("lib.town_stub")
local Room = require("lib.town_room")
local Load = require("kh2sora.core.townload")
local V = Stub.V
local GEN, GO = "kh2sora/gen/town_", "kh2sora_town_go"
local TRI = { -32000, -32000, 0, 0, 0, 255, 128, 64, 255, 32000, 0, 0, 4096, 0, 255, 255, 255, 255, 0, 32000, 3200, 0, 2048, 255, 255, 255, 255 }
local AREAS = { { id = "second", name = "Second", at = { 5000, 0, 0 }, days = { "tt03" } } }
local SECOND = V(5000, -300, 0)

local function picture(key)
	local light = {}
	for i = 1, 16 do light[i] = { 128, 128, 128, 60 } end
	return { v = 1, key = key, light = light, haze = { r = 1, g = 2, b = 3, near = 0, far = 1000, ends = { 204, 255 } }, sky = { { mat = "sky/" .. key, how = "solid", u = 0, v = 0, tris = TRI } },
		layers = { { cell = "q", mat = "town/" .. key, how = "solid", order = 1, tris = TRI } } }
end
local function disk(o)
	o = o or {}
	local d = {}
	for _, k in ipairs(o.keys or { "tt04", "tt05", "tt03" }) do
		d[GEN .. k .. ".lua"] = Room.text(Room.room({ key = k, high = k == "tt05" and (o.high or 35) or nil }))
		d[GEN .. k .. "_pic.lua"] = Room.text(picture(k))
	end
	return d
end

-- o.his[i] = what the i-th client has on his disk ; o.many: the developer switch for several areas
local function world(o)
	o = o or {}
	local cv = { kh2sora_feature_townareas = o.many and "1" or "0" }
	local all = { all = true, cv = cv, areas = AREAS, most = 50 }
	local function realm(more) local q = {} for k, v in pairs(all) do q[k] = v end for k, v in pairs(more) do q[k] = v end return Stub.new(q) end
	local W = realm({ disk = o.disk or disk() })
	local T = { W = W, clients = {} }
	function T.join(d)
		local i = #T.clients + 1
		W.use()
		local p = W.player({ x = -300 + 100 * i, y = 300, z = 0, has = false })
		local C = realm({ server = false, net = W.net, disk = d or o.disk or disk() })
		local c = { i = i, p = p, W = C, S = C.screen, copies = {}, heard = #W.sent, said = 0, flash = 0, early = 0, dark = 0, longest = 0, black = 0 }
		C.use()
		c.me = C.player({ x = 0, y = 300, z = 0, nw2 = p.nw2 })

		T.clients[i] = c
		return c
	end
	for i = 1, 3 do T.join(o.his and o.his[i]) end
	local function frame(c)
		local C, S, p = c.W, c.S, c.p
		C.use()
		if not c.deaf then
			for i = c.heard + 1, #W.sent do if W.sent[i].name == GO and (W.sent[i].to == p or W.sent[i].to == nil) then C.receive(GO, nil, unpack(W.sent[i])) end end
		end
		c.heard = #W.sent
		local there = {}
		for _, e in ipairs(W.pieces()) do
			there[e] = true
			if not c.copies[e] then
				local n = ents.Create("kh2sora_town")
				for k, v in pairs(e.nw) do n.nw[k] = v end
				n.pos = e.pos
				if n.nw.Area == 1 and c.key and c.key ~= n.nw.Key then
					if c.dark < 255 and not c.blank then c.early = c.early + 1 end
					c.key = n.nw.Key
				end
				if n.nw.Area == 1 then c.key = n.nw.Key end
				n:Spawn()
				c.copies[e] = n
			end
		end
		for e, n in pairs(c.copies) do if not there[e] then n:Remove() c.copies[e] = nil end end
		local his = C.cv.kh2sora_town_has
		if his and his ~= "" then p.has = his end
		c.me.pos = p.pos
		S.eye = c.eye or p.pos + V(0, 0, 64)
		C.tick()
		for _, e in ipairs(C.pieces()) do e:Think() end
		C.run("Think")
		if c.loading then return end -- (the game runs, his screen does not draw yet)
		S.clear() S.frame = S.frame + 1
		C.run("SetupWorldFog") C.run("PostDraw2DSkyBox")
		for _, e in ipairs(C.pieces()) do e:Draw() end
		C.run("PostDrawOpaqueRenderables")
		for _, e in ipairs(C.pieces()) do e:DrawTranslucent() end
		C.run("HUDPaint") C.run("PostDrawHUD")
		check.eq(S.balanced(), true)
		c.town = nil
		for _, d in ipairs(S.drawn) do if d.mat:find("^town/") or d.mat == "kh2sora_town_flat" then c.town = d.mat end end
		c.dark = S.dark
		if not c.town and c.dark < 255 then c.flash = c.flash + 1 end
		c.black = c.dark == 255 and c.black + 1 or 0
		c.longest = math.max(c.longest, c.black)
		for i = c.said + 1, #C.sent do W.use() W.receive(C.sent[i].name, p, unpack(C.sent[i])) end
		c.said = #C.sent
	end
	function T.frames(n, each)
		for _ = 1, n or 1 do
			W.use() W.tick() W.run("Think")
			for _, c in ipairs(T.clients) do frame(c) end
			if each then each() end
		end
	end
	function T.day(d) W.use() W.day(nil, d) end
	function T.fresh() for _, c in ipairs(T.clients) do c.flash, c.early, c.longest, c.black = 0, 0, 0, 0 end end
	return T
end
-- his PC needs so many frames more for each picture (of that key)
local function slow(c, frames, key)
	c.W.use()
	local real = c.W.KH2Sora.GenLoad.read
	local left = {}
	c.W.KH2Sora.GenLoad.read = function(s, rel, o)
		if rel:find("_pic", 1, true) and (not key or rel:find(key, 1, true)) then
			left[rel] = left[rel] or frames
			while left[rel] > 0 do left[rel] = left[rel] - 1 coroutine.yield("table") end
			left[rel] = nil
		end
		return real(s, rel, o)
	end
end
local function Stub_run(W, ev, ...)
	for _, fn in pairs(W.hooks[ev] or {}) do
		local r = fn(...)
		if r ~= nil then return r end
	end
end
local function said(W, pat) local n = 0 for _, l in ipairs(W.logs) do if l:find(pat) then n = n + 1 end end return n end
local function home(T) for _, e in ipairs(T.W.pieces()) do if e:GetArea() == 1 then return e:GetKey() end end end
local function clean(T, what) -- it is light, and nothing of the fade is left
	for _, c in ipairs(T.clients) do
		check.eq(c.dark, 0, what) check.eq(c.W.hooks.HUDPaint and c.W.hooks.HUDPaint.kh2sora_townload, nil, what .. ": painted no more")
		if not c.W.KH2Sora.TownMany then check.eq(c.W.hooks.Think and c.W.hooks.Think.kh2sora_townload, nil, what .. ": asleep") end
		for _, p in ipairs({ c.p, c.me }) do check.eq(p.frozen, nil, what .. ": nobody is held") end
	end
end
local EACH = { alone = {}, several = { many = true } }
local OUT, MOST = Load.OUT * 64, Load.MOST * 64

for name, o in pairs(EACH) do
	check.run(name .. ": the day changes: dark before the old picture goes, light when the new one stands; the town or black in every picture of all three", function()
		local T = world(o)
		for i, c in ipairs(T.clients) do slow(c, i * 6) end
		T.frames(120) clean(T, "before") T.fresh()
		for n, day in ipairs({ "1", "0" }) do
			local key, was = day == "1" and "tt05" or "tt04", day == "1" and "tt04" or "tt05"
			T.day(day)
			T.frames(10, function() for _, c in ipairs(T.clients) do check.eq(c.town, "town/" .. was, "the old one so long") check.eq(c.key, was) end end)
			for _, c in ipairs(T.clients) do check.eq(c.dark > 40 and c.dark < 130, true, "a fade, no jump: " .. c.dark) end
			T.frames(120)
			for i, c in ipairs(T.clients) do
				check.eq(c.town, "town/" .. key) check.eq(c.flash, 0, "no empty plain, client " .. i) check.eq(c.early, 0, "the ground waits for the dark")
				check.eq(c.longest > 5 and c.longest < 50, true, "short: " .. c.longest) check.eq(said(c.W, "^TOWN fade over key=" .. key .. " dark=0%.%d+ plain=0$"), n == 1 and 1 or 2, table.concat(c.W.logs, "\n"))
			end
			clean(T, "after")
		end
	end)

	check.run(name .. ": nobody is held or stopped for it, and the server's ground changes once, after the dark", function()
		local T = world(o)
		T.clients[1].p.pos = V(0, 0, 0)
		T.frames(60) T.clients[1].p.pos = V(0, 0, 0) T.day("1")
		local n = 0
		while home(T) == "tt04" do n = n + 1 T.frames(1) for _, c in ipairs(T.clients) do check.eq(c.p.frozen, nil) check.eq(T.W.KH2Sora.TownPassing(c.p), false) end end
		check.eq(n >= OUT and n <= OUT + 12, true, "after " .. n) T.frames(60) check.eq(said(T.W, "^TOWN day key="), 1)
		check.eq(T.clients[1].p.pos.z > 30, true, "the stage lifts who stands there: " .. T.clients[1].p.pos.z)
	end)

	check.run(name .. ": a picture that is slow, or never comes: 3 s at the most, then plain colours, then the picture", function()
		local T = world(o)
		T.frames(60) T.fresh()
		slow(T.clients[1], 5 * 64) slow(T.clients[2], 1e9)
		T.day("1") T.frames(OUT + MOST + 45)
		for i = 1, 2 do local c = T.clients[i] check.eq(c.town, "kh2sora_town_flat") check.eq(c.dark, 0) check.eq(c.longest <= MOST + 2, true, "dark for " .. c.longest) check.eq(c.flash, 0) check.eq(c.S.floor.hid, true) end
		check.eq(T.clients[3].town, "town/tt05") check.eq(said(T.clients[1].W, "^TOWN fade over key=tt05 dark=[%d.]+ plain=1$"), 1)
		local alive = T.clients[3].S.alive
		T.frames(3 * 64) check.eq(T.clients[1].town, "town/tt05") check.eq(T.clients[1].S.alive, alive, "the plain one is freed") check.eq(T.clients[1].flash, 0) check.eq(T.clients[2].town, "kh2sora_town_flat")
		T.day("0") T.frames(OUT + 6 * 64) check.eq(T.clients[1].town, "town/tt04") check.eq(T.clients[2].town, "kh2sora_town_flat") check.eq(T.clients[2].flash, 0)
		T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120) for _, c in ipairs(T.clients) do check.eq(c.S.alive, 0, "nothing is left") check.eq(c.S.floor.hid, false) end
	end)

	check.run(name .. ": a second change in the middle: the last one counts, no flash; back before the ground has changed: light again, nothing is built", function()
		for _, after in ipairs({ OUT + 9, OUT + 14, OUT + 40 }) do
			local T = world(o)
			for i, c in ipairs(T.clients) do slow(c, 4 + i * 4) end
			T.frames(120) T.fresh()
			T.day("1") T.frames(after) T.day("0") T.frames(150)
			for _, c in ipairs(T.clients) do check.eq(c.town, "town/tt04", "after " .. after) check.eq(c.flash, 0, "after " .. after) end
			clean(T, "after " .. after)
		end
		local T = world(o)
		T.frames(60) T.fresh()
		local made = T.clients[1].S.made
		T.day("1") T.frames(15) T.day("0") T.frames(1)
		local dark = T.clients[1].dark T.frames(3) check.eq(T.clients[1].dark < dark and dark > 0, true, "light again at once")
		T.frames(200) check.eq(T.clients[1].S.made, made) check.eq(said(T.W, "^TOWN day key="), 0) check.eq(home(T), "tt04")
		for _, c in ipairs(T.clients) do check.eq(c.flash, 0) end clean(T, "taken back")
		for i = 1, 9 do T.day(tostring(i % 2)) T.frames(i * 3) end
		T.frames(200) for _, c in ipairs(T.clients) do check.eq(c.town, "town/tt05") check.eq(c.flash, 0) end clean(T, "nine times")
	end)

	check.run(name .. ": a player without the build sees no dark at all; one who has only the old day sees the sign after it, one who has only the new one no plain on the way", function()
		local T = world({ many = o.many, disk = disk(), his = { {}, disk({ keys = { "tt04", "tt03" } }), disk({ keys = { "tt05", "tt03" } }) } })
		slow(T.clients[3], 12)
		T.frames(60) T.fresh() T.clients[1].blank, T.clients[3].blank = true, true
		check.eq(T.clients[3].S.text[1] ~= nil, true) check.eq(T.clients[3].dark, 0)
		T.day("1")
		T.frames(OUT, function() check.eq(T.clients[1].dark, 0) check.eq(T.clients[3].dark, 0, "he has nothing to hide yet") end)
		check.eq(T.clients[2].dark > 200, true)
		T.frames(20, function() check.eq(T.clients[1].dark, 0) end)
		T.frames(120)
		check.eq(T.clients[1].town, nil) check.eq(T.clients[1].S.text[1] ~= nil, true) check.eq(T.clients[1].longest, 0)
		check.eq(T.clients[2].town, nil) check.eq(T.clients[2].S.text[1] ~= nil, true) check.eq(T.clients[2].longest < 20, true) check.eq(T.clients[2].early, 0)
		check.eq(T.clients[3].town, "town/tt05") check.eq(T.clients[3].longest >= 10, true, "black while it is built") clean(T, "after")
	end)

	check.run(name .. ": the first picture after joining comes out of the dark, also for one who joins in the middle of a change", function()
		local T = world(o)
		for _, c in ipairs(T.clients) do slow(c, 10) end
		T.frames(1) for _, c in ipairs(T.clients) do check.eq(c.flash, 0, "not one picture of the plain") check.eq(c.dark, 255) end
		T.frames(100) for _, c in ipairs(T.clients) do check.eq(c.town, "town/tt04") check.eq(c.flash, 0) end clean(T, "joined")
		for _, when in ipairs({ 5, OUT + 2, OUT + 9, OUT + 15 }) do
			T.day(T.W.cv.kh2sora_town_day == "0" and "1" or "0") T.frames(when)
			local c = T.join() slow(c, 10)
			T.frames(150) check.eq(c.town, T.W.cv.kh2sora_town_day == "1" and "town/tt05" or "town/tt04") check.eq(c.flash, 0, "at " .. when) check.eq(c.longest < 80, true, "at " .. when .. ": " .. c.longest)
		end
		clean(T, "all")
		-- the 3 s begin when he sees something, not behind the loading screen
		local c = T.join() slow(c, 10) c.loading = true T.frames(5 * 64) c.loading = nil
		T.frames(1) check.eq(c.dark, o.many and 0 or 255, "(several: built without him looking)") T.frames(100) check.eq(c.flash, 0) check.eq(c.longest > 5, not o.many) check.eq(said(c.W, "plain=1"), 0) clean(T, "loaded")
		-- without a HUD nothing can be dark: the picture comes as it did before
		c = T.join() slow(c, 5 * 64) c.W.run = function(ev, ...) if ev ~= "HUDPaint" then return Stub_run(c.W, ev, ...) end end
		T.frames(4 * 64) check.eq(c.town, nil) T.frames(2 * 64) check.eq(c.town ~= nil, true) clean(T, "no HUD")
	end)

	check.run(name .. ": a boss arena on this screen stays light; a fight that begins while it gets dark keeps the day, light again at once", function()
		local T = world(o)
		T.frames(60)
		T.clients[1].W.KH2Sora.ArenaDraw = function() end -- (cl_arena.lua: there as long as the arena is on the screen)
		T.day("1") T.frames(OUT + 60, function() check.eq(T.clients[1].dark, 0) end)
		T.clients[1].W.KH2Sora.ArenaDraw = nil T.frames(60) check.eq(T.clients[1].town, "town/tt05") clean(T, "after it")
		T.fresh() T.day("0") T.frames(10) check.eq(T.clients[2].dark > 0, true)
		T.W.fight(true) T.frames(2) local dark = T.clients[2].dark T.frames(3) check.eq(T.clients[2].dark < dark, true)
		T.frames(100) check.eq(T.W.cv.kh2sora_town_day, "1") check.eq(home(T), "tt05") check.eq(T.clients[2].town, "town/tt05") check.eq(T.clients[2].flash, 0) clean(T, "the fight")
		check.eq(said(T.W, "^TOWN day stays key=tt05"), 1)
	end)

	check.run(name .. ": in a Limit too: it has its own dark on the houses, before and after", function()
		local T = world(o)
		T.frames(60) T.fresh()
		for _, c in ipairs(T.clients) do c.W.KH2Sora.MapDim = function() return 0.5, 0.5, 0.5 end end
		T.day("1") T.frames(120)
		for _, c in ipairs(T.clients) do check.eq(c.town, "town/tt05") check.eq(c.flash, 0) check.near(c.S.mats["town/tt05"]["$color2"], 0.5 ^ (1 / 2.2), 1e-6) end
		clean(T, "Limit")
	end)

	check.run(name .. ": Setup has run between two days: the new file comes out of the dark, who has another one reads the sign, no dark stays", function()
		local T = world(o)
		T.frames(60) T.fresh()
		local new = disk({ high = 60 })
		for _, W in ipairs({ T.W, T.clients[1].W }) do W.use() W.disk[GEN .. "tt05.lua"] = new[GEN .. "tt05.lua"] W.KH2Sora.TownOnly("tt04") end
		T.day("1") T.frames(400)
		check.eq(T.clients[1].town, "town/tt05", table.concat(T.clients[1].W.logs, "\n")) check.eq(T.clients[1].flash, 0)
		check.eq(T.clients[2].town, nil) check.eq(T.clients[2].S.text[1] ~= nil, true) clean(T, "Setup")
	end)

	check.run(name .. ": the server's word is lost, or no ground follows it: black at once, or light again after 3 s", function()
		local T = world(o)
		for _, c in ipairs(T.clients) do slow(c, 8) end
		T.frames(90) T.fresh() T.clients[1].deaf = true
		T.day("1") T.frames(120) check.eq(T.clients[1].flash, 0) check.eq(T.clients[1].town, "town/tt05") clean(T, "deaf")
		local c = T.clients[2]
		c.W.use() c.W.receive(GO, nil, 1, 0, 0) T.frames(OUT + 20) check.eq(c.dark, 255) T.frames(MOST + 20) check.eq(c.town, "town/tt05") clean(T, "nothing came")
		c.W.use() c.W.receive(GO, nil, 1, 0, 1) T.frames(3) check.eq(c.dark, 0, "that day stands already")
	end)

	check.run(name .. ": another screen size, the town switched on in play, 'Clean up everything'", function()
		local T = world(o)
		for _, c in ipairs(T.clients) do slow(c, 8) end
		T.frames(90) T.fresh()
		for _, c in ipairs(T.clients) do c.W.use() c.W.run("OnScreenSizeChanged") end
		T.frames(90) for _, c in ipairs(T.clients) do check.eq(c.flash, 0, "built anew") check.eq(c.longest > 0, true) end clean(T, "size")
		T.fresh() T.W.use() T.W.cleanup() T.frames(30, function() for _, c in ipairs(T.clients) do check.eq(c.dark, 0) end end) for _, c in ipairs(T.clients) do check.eq(c.flash, 0) end
		T.day("1") T.frames(5) T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(200) clean(T, "switched off in the middle")
		T.fresh() T.W.use() T.W.set("kh2sora_feature_town", "1") T.frames(90) for _, c in ipairs(T.clients) do check.eq(c.town, "town/tt05") check.eq(c.flash, 0) end clean(T, "on again")
	end)
end

check.run("several: who sees another area has no dark; who comes back meanwhile does", function()
	local T = world({ many = true })
	for _, c in ipairs(T.clients) do slow(c, 8) end
	T.frames(60) T.clients[1].eye = SECOND + V(0, 0, 64) T.frames(60) T.clients[2].eye = SECOND + V(0, 0, 64) T.frames(60)
	check.eq(T.clients[1].town, "town/tt03") T.fresh()
	T.day("1") T.frames(OUT - 8) T.clients[2].eye = nil T.frames(1, function() check.eq(T.clients[1].dark, 0) end)
	T.frames(120, function() check.eq(T.clients[1].dark, 0) end)
	for _, c in ipairs(T.clients) do check.eq(c.flash, 0) end check.eq(T.clients[2].town, "town/tt05") check.eq(T.clients[1].town, "town/tt03") clean(T, "after")
end)
