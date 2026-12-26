-- Twilight Town with several areas (sv_townload.lua, cl_townload.lua; rules: test_townload.lua): a server and a client under lib/town_stub.lua, on made-up rooms.
-- First of all: with one area everything is as without this.
local check = require("lib.check")
local Stub = require("lib.town_stub")
local Room = require("lib.town_room")
local Load = require("kh2sora.core.townload")
local V = Stub.V
local GEN = "kh2sora/gen/town_"

-- the Sandlot (4) - a second area (3) - a third (6). Door 4-3: the closing wall at x = 600, y = 0 .. 200 of each room; 3-6: at its left side, no wall there
local TRI = { -32000, -32000, 0, 0, 0, 255, 128, 64, 255, 32000, 0, 0, 4096, 0, 255, 255, 255, 255, 0, 32000, 3200, 0, 2048, 255, 255, 255, 255 } -- (as wide as the room: never all behind the eye)
local AREAS = { { id = "second", name = "Second", at = { 5000, 0, 0 }, days = { "tt03" } }, { id = "third", name = "Third", at = { 5000, 6000, 0 }, days = { "tt06" }, music = "hb" } }
local EAST, WEST = { 600, 100, 100, 90, 100, 30, 100 }, { -590, 100, 100, 270, 100, 30, 100 }
local function exit(to, at) return { to, unpack(at) } end
local function room(key, exits, high)
	local t = Room.room({ key = key, high = high })
	t.exits = exits
	t.entries = { { 0, 480, 100, 0, 180 }, { 1, -480, 100, 0, 0 }, { 2, 0, 400, 0, 270 } }
	return t
end
local function picture(key, lists)
	local light = {}
	for i = 1, 16 do light[i] = { 128, 128, 128, 60 } end
	light[2] = { key == "tt03" and 32 or 64, 128, 128, 60 }
	local t = { v = 1, key = key, light = light, haze = { r = 1, g = 2, b = 3, near = 0, far = key == "tt03" and 3000 or key == "tt06" and 6000 or 1000, ends = { 204, 255 } },
		sky = { { mat = "sky/" .. key, how = "solid", u = 0, v = 0, tris = TRI } }, layers = {} }
	for i = 1, lists or 2 do t.layers[i] = { cell = "q" .. i, mat = "town/" .. key .. "_" .. i, how = "solid", order = i, tris = TRI } end
	return t
end
local function disk(o)
	o = o or {}
	local d = {}
	d[GEN .. "tt04.lua"] = Room.text(room("tt04", { exit(3, EAST) }))
	d[GEN .. "tt05.lua"] = Room.text(room("tt05", { exit(3, EAST) }, 35))
	d[GEN .. "tt03.lua"] = Room.text(room("tt03", { exit(4, EAST), exit(6, WEST) }, o.other and 20))
	d[GEN .. "tt06.lua"] = Room.text(room("tt06", { exit(3, EAST) }))
	for _, k in ipairs({ "tt04", "tt05", "tt03", "tt06" }) do d[GEN .. k .. "_pic.lua"] = Room.text(picture(k, o.lists)) end
	for _, k in ipairs(o.without or {}) do d[GEN .. k .. ".lua"], d[GEN .. k .. "_pic.lua"] = nil, nil end
	return d
end

local ON = { kh2sora_feature_townareas = "1" }
local function world(o)
	o = o or {}
	local cv = {}
	for k, v in pairs(o.cv or ON) do cv[k] = v end
	local all = { all = true, cv = cv, areas = o.areas or AREAS, doors = o.doors, most = o.most or 50 }
	local function realm(more) local q = {} for k, v in pairs(all) do q[k] = v end for k, v in pairs(more) do q[k] = v end return Stub.new(q) end
	local W = realm({ disk = o.disk or disk() })
	local C = realm({ server = false, net = W.net, disk = o.his or o.disk or disk() })
	local T = { W = W, C = C, S = C.screen, copies = {}, seen = 0, said = 0 }
	W.use()
	local p = W.player({ x = 0, y = 300, z = 0, has = false })
	C.use()
	local me = C.player({ x = 0, y = 300, z = 0, nw2 = p.nw2 })
	T.p, T.me, T.eye = p, me, nil
	if o.doors then C.KH2Sora.IsSora = function() return true end end
	local function follow()
		local stand = W.pieces()
		for _, e in ipairs(stand) do if not p.air and p.on == nil and e:GetArea() == (T.on or 1) then p.on = e end end
		C.use()
		local there = {}
		for _, e in ipairs(stand) do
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
		local his = C.cv.kh2sora_town_has
		if his and his ~= "" then p.has = his end
		me.pos = p.pos
		T.S.eye = T.eye or me.pos + V(0, 0, 64)
		for i = T.seen + 1, #W.sent do if W.sent[i].name == "kh2sora_town_go" and (W.sent[i].to == p or W.sent[i].to == nil) then C.receive("kh2sora_town_go", nil, unpack(W.sent[i])) end end
		T.seen = #W.sent
	end
	function T.frames(n)
		for _ = 1, n or 1 do
			W.use() W.tick() W.run("Think")
			follow()
			C.tick()
			for _, e in ipairs(C.pieces()) do e:Think() end
			C.run("Think")
			T.S.clear() T.S.frame = T.S.frame + 1
			C.run("SetupWorldFog") C.run("PostDraw2DSkyBox")
			for _, e in ipairs(C.pieces()) do e:Draw() end
			C.run("PostDrawOpaqueRenderables") C.run("PreDrawTranslucentRenderables", false, true, false)
			for _, e in ipairs(C.pieces()) do e:DrawTranslucent() end
			C.run("HUDPaint") C.run("PostDrawHUD")
			check.eq(T.S.balanced(), true)
			if not T.deaf then for i = T.said + 1, #C.sent do W.use() W.receive(C.sent[i].name, p, unpack(C.sent[i])) end end
			T.said = #C.sent
		end
	end
	function T.put(x, y, z) p.pos, p.on, T.on = V(x, y, z or 0), nil, nil end
	function T.cam(x, y, z) T.eye = x and V(x, y, z or 64) or nil end
	return T
end
local function said(W, pat) local n = 0 for _, l in ipairs(W.logs) do if l:find(pat) then n = n + 1 end end return n end
local function names(S) local t = {} for i, d in ipairs(S.drawn) do t[i] = d.mat end return table.concat(t, " ") end
local function hooks(W) local t = {} for ev, l in pairs(W.hooks) do for id in pairs(l) do t[#t + 1] = ev .. "/" .. id end end table.sort(t) return table.concat(t, " ") end
local HOME, SECOND, THIRD = "sky/tt04 town/tt04_1 town/tt04_2", "sky/tt03 town/tt03_1 town/tt03_2", "sky/tt06 town/tt06_1 town/tt06_2"

-- everything one can see from outside of a visit to the town, as text
local function visit(o)
	local T = world(o)
	local W, C, out = T.W, T.C, {}
	local function note(what)
		out[#out + 1] = what
		for side, R in pairs({ sv = W, cl = C }) do
			out[#out + 1] = side .. " " .. hooks(R) .. " reads=" .. R.reads .. " " .. #R.pieces() .. " sent=" .. #R.sent
			for _, e in ipairs(R.pieces()) do out[#out + 1] = ("%d %d %s %s %g %g %g %s"):format(e:GetArea(), e:GetPiece(), e:GetKey(), e:GetHash(), e.pos.x, e.pos.y, e.pos.z, tostring(e.built)) end
			for k, v in pairs(R.net) do out[#out + 1] = "net " .. k .. "=" .. tostring(v) end
		end
		out[#out + 1] = names(T.S) .. " | " .. table.concat(T.S.text, " ") .. " | " .. T.S.dark .. " | " .. T.S.alive .. " " .. T.S.made .. " " .. tostring(T.S.fog.to) .. " " .. tostring(T.S.floor.hid) .. " navs=" .. W.screen.navs()
		out[#out + 1] = ("%g %g %g moved=%d plain=%s has=%s"):format(T.p.pos.x, T.p.pos.y, T.p.pos.z, T.p.moved or 0, tostring(T.p.nw2.kh2sora_town_plain), tostring(T.p.has))
	end
	C.use() local npc = C.thing({ x = 3000, y = 0, z = 0, npc = true })
	T.frames(40) note("start")
	T.put(580, 100) T.frames(120) note("at the way out")
	T.put(0, 0, -900) T.p.air = true T.frames(5) T.p.air = nil note("fallen")
	W.use() W.day(nil, "1") T.frames(60) note("the other day")
	W.use() W.cleanup() T.frames(60) note("clean up")
	C.use() local t, k = C.KH2Sora.TownRay("attack", V(0, 300, 50), V(3000, 300, 50)) out[#out + 1] = tostring(t) .. tostring(k)
	W.use() t, k = W.KH2Sora.TownRay("attack", V(0, 300, 50), V(3000, 300, 50)) out[#out + 1] = tostring(t) .. tostring(k)
	out[#out + 1] = "npc " .. tostring(npc.hid) .. " " .. (npc.sets or 0)
	W.use() W.set("kh2sora_feature_town", "0") T.frames(120) note("off")
	for _, R in ipairs({ W, C }) do for _, l in ipairs(R.logs) do out[#out + 1] = (l:gsub("ms=[%d.]+", "ms"):gsub("^(TOWN fade over .*)dark=%S+", "%1")) end end
	return out
end
check.run("one area only: a whole visit is the same to the last line, with the switch on or off, and with other rows while it is off or none of them is in the build", function()
	local OFF = { kh2sora_feature_townareas = "0" }
	local plain = visit({ areas = {}, cv = {} })
	check.eq(#plain > 60, true)
	local function same(what, other)
		local a, b = {}, {}
		for _, l in ipairs(plain) do a[#a + 1] = l end
		for _, l in ipairs(other) do if not (what == "none in the build" and (l:find("stays closed") or l:find("^net .*tt0[36]"))) then b[#b + 1] = l end end
		table.sort(a) table.sort(b)
		for i = 1, math.max(#a, #b) do
			if what == "none in the build" then a[i], b[i] = tostring(a[i]):gsub("reads=%d+", ""), tostring(b[i]):gsub("reads=%d+", "") end
			check.eq(b[i], a[i], what)
		end
	end
	same("switch on", visit({ areas = {}, cv = ON }))
	same("other rows, switch off", visit({ cv = OFF }))
	same("none in the build", visit({ disk = disk({ without = { "tt03", "tt06" } }) }))
end)

-- a way through the door: he walks into it
local function walkIn(T) T.put(300, 100) T.frames(30) T.put(585, 100) end
check.run("the other areas are put up a bit a tick, the Sandlot at once; till they stand their doors are shut; switched off meanwhile: nothing of them stays", function()
	local T = world()
	local W = T.W
	W.use() check.eq(#W.pieces() % 3, 0) check.eq(W.KH2Sora.TownMore ~= nil, true, "a map begins, nobody is there: at once")
	local function again() W.use() W.set("kh2sora_feature_town", "0") W.tick(3) W.set("kh2sora_feature_town", "1") W.tick() end
	again() check.eq(W.KH2Sora.TownArea() ~= nil, true) check.eq(W.KH2Sora.TownMore, nil) check.eq(W.KH2Sora.TownWorld, nil)
	local before, most, ticks = #W.pieces(), 0, 0
	T.put(585, 100)
	repeat
		local n, r = #W.pieces(), W.reads
		W.tick() W.run("Think") ticks = ticks + 1
		most = math.max(most, #W.pieces() - n)
		check.eq(W.reads - r <= 2, true, "one file a tick (its hash is told, then it is read)") if not W.KH2Sora.TownMore then check.eq(T.p.pos.x, 585) check.eq(#W.sent, 0) end
	until W.KH2Sora.TownMore or ticks > 100
	check.eq(ticks > 4 and ticks < 20, true, ticks) check.eq(#W.pieces(), 3 * before) check.eq(most, before, "never the pieces of two areas") check.eq(said(W, "^TOWN areas n=3"), 2)
	walkIn(T) T.frames(120) check.eq(T.p.pos.x > 4000, true, "then they are open") check.eq(T.W.screen.navs() > 0, true) check.eq(hooks(W):find("townload_build"), nil)
	-- given up in the middle
	T = world() W = T.W again() for _ = 1, 4 do W.tick() end check.eq(#W.pieces() > before, true)
	W.set("kh2sora_feature_town", "0") for _ = 1, 40 do W.tick() W.run("Think") end
	check.eq(#W.pieces(), 0) check.eq(hooks(W), "") check.eq(W.KH2Sora.TownMore, nil) check.eq(W.KH2Sora.TownWorld, nil)
	W.set("kh2sora_feature_town", "1") for _ = 1, 40 do W.tick() end check.eq(#W.pieces(), 3 * before)
	-- "Clean up everything" in the middle: all of it stands in the end
	T = world() W = T.W again() for _ = 1, 4 do W.tick() end W.cleanup() for _ = 1, 40 do W.tick() end check.eq(#W.pieces(), 3 * before)
end)

check.run("the ground of all areas stands for everybody, on both sides, each at its place; rays ask the area their way touches", function()
	local T = world()
	T.frames(30)
	local by = {}
	for _, R in ipairs({ T.W, T.C }) do
		local n = {}
		for _, e in ipairs(R.pieces()) do check.eq(e.built, true) n[e:GetArea()] = (n[e:GetArea()] or 0) + 1 check.eq(e:GetOrigin().x, e:GetArea() == 1 and 0 or 5000) end
		by[#by + 1] = n[1] .. " " .. n[2] .. " " .. n[3]
		R.use()
		check.eq(R.KH2Sora.TownWhere(V(5100, 0, 0)), 2) check.eq(R.KH2Sora.TownWhere(V(5000, 6000, 0)), 3)
		local t, kind, nx = R.KH2Sora.TownRay("attack", V(5000, 300, 50), V(6000, 300, 50))
		check.near(t, 0.6, 1e-9) check.eq(nx, -1) check.eq(R.KH2Sora.TownRay("attack", V(3000, 300, 50), V(4000, 300, 50)), nil)
		check.eq(R.KH2Sora.TownWalls("camera"), true)
		check.eq(R.KH2Sora.TownRay("camera", V(4300, -300, 50), V(4500, -300, 50)) ~= nil, true)
	end
	check.eq(by[1], by[2])
	check.eq(T.W.screen.navs() > 200, false) check.eq(said(T.W, "^TOWN areas n=3"), 1, table.concat(T.W.logs, "\n"))
	local one = world({ areas = {} }) one.frames(30) check.eq(T.W.screen.navs(), 3 * one.W.screen.navs(), "NextBots' areas in each")
end)

check.run("a client loses the solids of all pieces at once: those of the area he is in are there before his next step, the others come a few a frame, or as soon as he is there", function()
	local T = world({ most = 1 })
	T.frames(60)
	local C, list = T.C, T.C.pieces()
	local function gone() local home, far = 0, 0 for _, e in ipairs(list) do if not e.phys then if e:GetArea() == 1 then home = home + 1 else far = far + 1 end end end return home, far end
	local function lose() for _, e in ipairs(list) do e.phys = nil end end
	C.use() check.eq(#list > 20, true, #list .. " pieces")
	lose() C.run("SetupMove", T.me) local home, far = gone()
	check.eq(home, 0) check.eq(far > 8, true, "not all of them in one go: " .. far)
	C.run("SetupMove", T.me) C.run("SetupMove", T.me) check.eq(select(2, gone()), far, "more steps in the same frame build no more")
	for i = 1, 40 do T.frames(1) local _, now = gone() check.eq(far - now <= 4 and now <= far, true, "frame " .. i) far = now end
	check.eq(far, 0)
	C.use() lose() C.run("SetupMove", T.me) T.me.pos = V(5000, 0, 0) C.run("SetupMove", T.me)
	for _, e in ipairs(list) do if e:GetArea() == 2 then check.eq(e.phys ~= nil, true, "he is over there now: at once") end end
end)

check.run("pictures: the camera's area; a neighbour from 1,000 u before the door; away 30 s after one is two doors off; sky, haze and floor are the camera's", function()
	local T = world()
	T.cam(-590, 0) T.frames(30)
	check.eq(names(T.S), HOME, table.concat(T.C.logs, "\n")) check.eq(T.S.alive, 3) check.eq(T.S.fog.to, 1000) check.eq(T.S.floor.hid, true)
	T.cam(100, 100) T.frames(30)
	check.eq(T.S.alive, 6, "the neighbour is there") check.eq(names(T.S), HOME, "and not drawn")
	T.cam(5000 + 500, 100) T.frames(1) check.eq(names(T.S), SECOND, "no moment without a picture") check.eq(T.S.fog.to, 3000) check.eq(T.S.drawn[2].x, 5000) check.eq(T.S.dark, 0)
	T.cam(5000 - 590, 100) T.frames(20) check.eq(T.S.alive, 9)
	T.cam(5000, 6000) T.frames(1) check.eq(names(T.S), THIRD) T.frames(64 * 29) check.eq(T.S.alive, 9) T.frames(64 * 2) check.eq(T.S.alive, 6, "the Sandlot's meshes are freed") check.eq(said(T.C, "^TOWN dropped area=1"), 1)
	T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120)
	check.eq(T.S.alive, 0) check.eq(hooks(T.C), "") check.eq(hooks(T.W), "") check.eq(T.S.floor.hid, false) check.eq(T.C.KH2Sora.TownWorld, nil) check.eq(T.W.KH2Sora.TownWorld, nil) check.eq(T.C.KH2Sora.TownLight, nil)
end)

check.run("the figures' shadows lie on the ground of the area that is drawn, on none where its build has none; a neighbour's picture takes nothing away", function()
	local d = disk()
	local function face(x) return { 0, x, 0, 0, x + 3200, 0, 0, x, 3200, 0 } end
	for key, faces in pairs({ tt04 = { face(0) }, tt03 = { face(0), face(3200) } }) do
		local t = picture(key)
		t.shade = { after = 1, levels = {}, faces = faces }
		d[GEN .. key .. "_pic.lua"] = Room.text(t)
	end
	local T = world({ disk = d })
	local function nothing() end T.C.use() T.C.KH2Sora.ArenaShadow = { forget = nothing, clean = nothing, keep = nothing, kept = nothing, of = function() return { out = true } end, alpha = function() return 0 end } -- (nobody is drawn here: whose ground it is, is asked)
	local PRE = "PreDrawTranslucentRenderables/kh2sora_townshadow"
	local function now(what, n) -- which ground, by how many faces it has
		check.eq(hooks(T.C):find(PRE, 1, true) ~= nil, n > 0, what)
		local last for _, l in ipairs(T.C.logs) do last = l:match("^TOWN shadows faces=(%d+)$") or last end
		if n > 0 then check.eq(tonumber(last), n, what) end
	end
	T.cam(-590, 0) T.frames(30) now("the Sandlot", 1)
	T.cam(100, 100) T.frames(30) check.eq(T.S.alive, 6) now("with the neighbour beside it", 1)
	T.cam(5500, 100) T.frames(1) now("the second", 2)
	T.cam(5000 - 590, 100) T.frames(20) T.cam(5000, 6000) T.frames(1) now("the third has none in this build", 0)
	T.cam(5000, 0) T.frames(5) now("back", 2)
	T.C.use() T.C.run("OnScreenSizeChanged") now("the pictures are gone", 0) T.frames(40) now("made again", 2)
	T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120) now("off", 0) check.eq(hooks(T.C), "")
end)

check.run("the smoke is that of the area that is drawn; it goes with the town", function()
	local d = disk()
	for _, key in ipairs({ "tt04", "tt03" }) do
		local t = picture(key)
		if key == "tt04" then t.fx = { loops = { { mat = "smoke", len = 4, drops = { 0, 1 }, tris = { 0, 1, 2, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } } } } end
		d[GEN .. key .. "_pic.lua"] = Room.text(t)
	end
	local T = world({ disk = d })
	local function on() T.C.use() return hooks(T.C):find("PostDrawTranslucentRenderables/kh2sora_townfx", 1, true) ~= nil end
	T.cam(-590, 0) T.frames(30) check.eq(on(), true, "the Sandlot") T.cam(100, 100) T.frames(30) check.eq(on(), true, "with the neighbour beside it")
	T.cam(5500, 100) T.frames(1) check.eq(on(), false, "an area without") T.cam(-590, 0) T.frames(30) check.eq(on(), true, "back")
	T.C.run("OnScreenSizeChanged") check.eq(on(), false) T.frames(40) check.eq(on(), true, "made again")
	T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120) check.eq(hooks(T.C), "")
end)

check.run("a wall's picture that two areas share: a Limit's darkness never stays on it after a change of area", function()
	local d = disk()
	for _, key in ipairs({ "tt04", "tt03" }) do
		local t = picture(key)
		t.layers[1].mat = "town/shared"
		d[GEN .. key .. "_pic.lua"] = Room.text(t)
	end
	local T = world({ disk = d })
	local function dim(v) T.C.KH2Sora.MapDim = v and function() return v, v, v end or nil end
	local function tints(want, what) T.frames(1) local n = 0 for _, l in ipairs(T.S.drawn) do if l.mat:find("^town/") then n = n + 1 check.near(l.tint, want, 1e-6, what .. " " .. l.mat) end end check.eq(n, 2, what) end
	local HALF = 0.5 ^ (1 / 2.2)
	T.cam(100, 100) T.frames(30) tints(1, "at first")
	T.cam(5500, 100) tints(1, "next door") dim(0.5) tints(HALF, "the Limit there")
	T.cam(100, 100) dim(nil) tints(1, "back, the Limit is over")
	T.cam(5500, 100) tints(1, "and there again") dim(0.5) tints(HALF, "dark") T.cam(100, 100) tints(HALF, "dark here too")
end)

check.run("an arena is on this screen: no dark for a town that nobody sees; without it there would be", function()
	for _, arena in ipairs({ false, true }) do
		local T = world()
		T.cam(-590, 0) T.frames(30)
		T.C.use()
		local P, hold = T.C.KH2Sora.TownPicture, true
		local real = P.step
		P.step = function(o, ms) if not hold then return real(o, ms) end end
		-- (cl_arena.lua: there as long as the arena is on the screen)
		if arena then T.C.KH2Sora.ArenaDraw = function() end end
		T.cam(4420, 6000) T.frames(3) check.eq(T.S.dark, arena and 0 or 255)
		-- it comes while the screen is dark: light at once
		T.C.KH2Sora.ArenaDraw = function() end T.frames(1) check.eq(T.S.dark, 0)
		T.C.KH2Sora.ArenaDraw = nil hold = false T.frames(40) check.eq(names(T.S), THIRD) check.eq(T.S.dark, 0)
	end
end)

check.run("a neighbour's picture in parts and the Sandlot's day changes while they are read: the new day's picture, nothing of the old one, no line of a mistake", function()
	local d = disk()
	for _, key in ipairs({ "tt04", "tt05" }) do
		local t, n = picture(key, 6), 0
		t.parts, t.sum = 8, key
		for _, set in ipairs({ t.layers, t.sky }) do
			for _, l in ipairs(set) do
				n = n + 1
				d[GEN .. key .. "_pic_" .. n .. ".lua"] = Room.text({ v = 1, key = key, sum = key, part = n, tris = { { n, l.tris } } })
				l.tris = n
			end
		end
		check.eq(n, 7) d[GEN .. key .. "_pic_8.lua"] = Room.text({ v = 1, key = key, sum = key, part = 8, tris = {} })
		d[GEN .. key .. "_pic.lua"] = Room.text(t)
	end
	for _, after in ipairs({ 2, 5, 9, 12 }) do -- (frames: among the parts, at the last, while it is built)
		local T = world({ disk = d })
		T.cam(5000, 0) T.frames(8) T.cam(4500, 100) T.frames(after)
		T.W.use() T.W.day(nil, "1") T.frames(120)
		T.cam(100, 100) T.frames(2)
		check.eq(names(T.S), "sky/tt05 town/tt05_1 town/tt05_2 town/tt05_3 town/tt05_4 town/tt05_5 town/tt05_6", "after " .. after)
		check.eq(T.S.alive, 3 + 3 + 7, "nothing of the old day is left") check.eq(said(T.C, "^TOWN no pictures"), 0) check.eq(said(T.C, "damaged"), 0)
	end
end)

check.run("KH2's glow is that of the area that is drawn; a neighbour that is built beside it leaves it alone; all of it goes with the town", function()
	local d = disk()
	for _, key in ipairs({ "tt04", "tt03" }) do
		local t = picture(key)
		t.glow = { on = key == "tt04", lists = {} }
		d[GEN .. key .. "_pic.lua"] = Room.text(t)
	end
	local T = world({ disk = d })
	local END = "PostDrawEffects/kh2sora_townglow"
	local function on() T.C.use() return hooks(T.C):find(END, 1, true) ~= nil end
	T.cam(-590, 0) T.frames(30) check.eq(on(), true, "the Sandlot")
	T.cam(100, 100) T.frames(30) check.eq(T.S.alive, 6) check.eq(on(), true, "with the neighbour beside it")
	T.cam(5500, 100) T.frames(1) check.eq(on(), false, "a room without")
	T.cam(-590, 0) T.frames(30) check.eq(on(), true, "back")
	-- the small pictures: of this screen's size, also after another one
	local asked = {}
	local function small()
		T.C.use()
		local was = { GetRenderTargetEx, CreateMaterial, render.GetScreenEffectTexture }
		GetRenderTargetEx = function(n, w, h) asked[#asked + 1] = w .. "x" .. h return { IsError = function() return false end, Width = function() return w end, Height = function() return h end, GetName = function() return n end } end
		CreateMaterial = function() return { IsError = function() return false end, SetTexture = function() end } end
		render.GetScreenEffectTexture = function() return { GetName = function() return "screen" end } end
		T.C.cv.kh2sora_town_glow = "1"
		local said = KH2Sora.TownGlowSky()
		T.C.cv.kh2sora_town_glow = "0"
		KH2Sora.TownGlowSky()
		GetRenderTargetEx, CreateMaterial, render.GetScreenEffectTexture = was[1], was[2], was[3]
		return said
	end
	check.eq(small(), "glow") check.eq(table.concat(asked, " "), "480x270 480x270")
	T.S.w, T.S.h = 800, 600
	T.C.use() T.C.run("OnScreenSizeChanged") check.eq(on(), false) T.frames(40) check.eq(on(), true, "made again")
	check.eq(small(), "glow", "another size") check.eq(table.concat(asked, " "), "480x270 480x270 200x150 200x150")
	T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120) check.eq(on(), false) check.eq(hooks(T.C), "")
end)

check.run("a neighbour is built a few ms a frame: never more than 3 and the one bit of work that went over", function()
	local T = world({ disk = disk({ lists = 60 }) })
	T.cam(-590, 0) T.frames(200)
	T.C.use()
	local clock, spent, most = 0, 0, 0
	local real = _G.Mesh
	local function slow(m) local k = real(m) local b = k.BuildFromTriangles k.BuildFromTriangles = function(...) clock, spent = clock + 0.001, spent + 1 return b(...) end return k end
	T.cam(100, 100)
	for _ = 1, 100 do
		spent = 0
		T.C.use() _G.SysTime, _G.Mesh = function() return clock end, slow
		T.S.eye = T.eye
		T.C.now = T.C.now + 1 / 64
		T.C.run("Think")
		most = math.max(most, spent)
	end
	_G.Mesh = real
	check.eq(T.S.alive, 122) check.eq(most >= 2 and most <= 5, true, "meshes in a frame: " .. most)
end)

check.run("KH2's fade: into the box, dark, over there, dark until his PC says the picture is there, light again; stopped and unhurt meanwhile", function()
	local T = world()
	T.frames(30)
	walkIn(T)
	T.frames(2)
	check.eq(T.p.frozen, true) check.eq(T.p.pos.x, 585) check.eq(T.S.dark > 0 and T.S.dark < 40, true) T.W.use() check.eq(T.W.run("EntityTakeDamage", T.p), true) check.eq(T.W.run("EntityTakeDamage", {}), nil)
	local dark = 0
	for _ = 1, 40 do T.frames(1) if T.p.pos.x > 4000 then break end dark = T.S.dark end
	check.eq(dark > 240, true, "all dark before he is moved") check.eq(T.p.pos.x, 5000 + 480) check.eq(T.p.pos.y, 100) check.eq(T.p.yaw, 180) check.eq(T.p.vel.z, 0) check.eq(T.p.resets[#T.p.resets], "tp")
	T.on = 2 T.frames(10) check.eq(T.p.frozen, false) T.frames(40) check.eq(T.S.dark, 0) check.eq(names(T.S), SECOND) check.eq(hooks(T.W):find("EntityTakeDamage"), nil)
	check.eq(said(T.W, "^TOWN go ply=1 from=1 to=2 wait=0%.%d+ late=0$"), 1, table.concat(T.W.logs, "\n"))
	T.frames(120) check.eq(T.p.pos.x, 5480, "he stays") check.eq(said(T.W, "^TOWN go"), 1)
	-- and on to the third, and back
	T.put(5000 - 585, 100) T.frames(120) check.eq(T.p.pos.x, 5480) check.eq(T.p.pos.y, 6100) check.eq(names(T.S), THIRD)
	T.put(5585, 6100) T.frames(120) check.eq(T.p.pos.x, 5000 - 480, "by the way he had left") check.eq(T.p.yaw, 0)
end)

check.run("who arrives inside a box stands there; no way through in a fight, in a vehicle, while flying; a bot does not wait", function()
	local T = world()
	local d, r = disk(), room("tt03", { exit(4, EAST), exit(6, WEST) })
	r.entries[1] = { 0, 580, 100, 0, 180 } d[GEN .. "tt03.lua"] = Room.text(r)
	T = world({ disk = d }) walkIn(T) T.frames(60) T.on = 2 local x = T.p.pos.x check.eq(x > 5570, true, "in the box of the way back") T.frames(120) check.eq(T.p.pos.x, x) check.eq(said(T.W, "^TOWN go"), 1)
	T = world()
	T.p.foe = {} walkIn(T) T.frames(60) check.eq(T.p.pos.x, 585) check.eq(#T.W.sent, 0, "a duel")
	T.p.foe = nil T.frames(60) check.eq(T.p.pos.x > 4000, true, "after it, still in the box")
	T = world() T.p.car = true walkIn(T) T.frames(60) check.eq(T.p.pos.x, 585) T = world() T.p.mt = 8 walkIn(T) T.frames(60) check.eq(T.p.pos.x, 585)
	T = world() T.W.use() local b = T.W.player({ x = 300, y = 100, z = 0, bot = true }) T.frames(5) b.pos = V(585, 100, 0) T.frames(36) check.eq(b.pos.x, 5480) check.eq(b.frozen, false) check.eq(#T.W.sent, 0)
	-- killed on the way
	T = world() T.frames(30) walkIn(T) T.frames(10) T.p.alive = false T.frames(60) check.eq(T.p.frozen, false) check.eq(T.p.pos.x, 585) check.eq(T.S.dark, 0)
end)

check.run("a picture that is slow: dark for 3 s at most, then the ground in plain colours, then the picture", function()
	local T = world()
	local slow = true
	T.C.use()
	local P = T.C.KH2Sora.TownPicture
	local real = P.step
	P.step = function(o, ms) if not (slow and o.key == "tt03") then return real(o, ms) end end
	walkIn(T)
	T.frames(40) T.on = 2 check.eq(T.p.pos.x, 5480) T.frames(150) check.eq(T.S.dark, 255) check.eq(T.p.frozen, true)
	T.frames(80) check.eq(T.p.frozen, false) check.eq(T.S.dark, 0) check.eq(names(T.S), "kh2sora_town_flat") check.eq(T.S.drawn[1].x, 5000) check.eq(said(T.W, "late=1"), 1)
	slow = false T.frames(20) check.eq(names(T.S), SECOND) check.eq(T.S.alive, 6, "the plain one is freed")
end)

check.run("somebody is put far away by another addon: his screen is dark until the picture is there; who flies there sees the old one so long", function()
	local T = world()
	T.cam(-590, 0) T.frames(30)
	T.C.use()
	local P, hold = T.C.KH2Sora.TownPicture, true
	local real = P.step
	P.step = function(o, ms) if not hold then return real(o, ms) end end
	T.cam(4420, 6000) T.frames(3) check.eq(T.S.dark, 255) check.eq(names(T.S), "sky/tt04", "(its houses lie behind him)") hold = false T.frames(2) check.eq(names(T.S), THIRD) T.frames(40) check.eq(T.S.dark, 0)
	hold = true
	for y = 5700, 3000, -300 do T.cam(4420, y) T.frames(1) end
	T.cam(4420, 2900) T.frames(1) check.eq(names(T.S):match("^sky/tt06") ~= nil, true) check.eq(T.S.dark, 0) hold = false T.frames(5) check.eq(names(T.S), SECOND)
end)

check.run("friends, NPCs, props and what they hold in an area that is not drawn are hidden on this screen, and come back; what another hides stays hidden", function()
	local T = world()
	local C = T.C
	C.use()
	local friend = C.player({ x = 5000, y = 0, z = 0 })
	local gun = C.thing({ x = 0, y = 0, z = 0, parent = friend }) gun.parent = friend
	local npc, prop, near = C.thing({ x = 5100, y = 0, z = 0, npc = true }), C.thing({ x = 5000, y = 6000, z = 0 }), C.thing({ x = 100, y = 0, z = 0 })
	local own = C.thing({ x = 5000, y = 50, z = 0, hid = true })
	T.frames(40)
	check.eq(friend.hid, true) check.eq(gun.hid, true) check.eq(npc.hid, true) check.eq(prop.hid, true) check.eq(near.hid, nil) check.eq(own.sets, nil) check.eq(T.me.hid, nil) check.eq(T.S.floor.hid, true)
	C.use() check.eq(C.KH2Sora.TownUnseen(friend), true) check.eq(C.KH2Sora.TownUnseen(near), false)
	T.me.sees = friend check.eq(C.run("HUDDrawTargetID"), true) T.me.sees = near check.eq(C.run("HUDDrawTargetID"), nil)
	C.word(npc, false) T.frames(40) check.eq(npc.hid, true, "the engine took it back")
	-- no target from another area, the same on both sides
	for _, R in ipairs({ T.W, C }) do R.use() local a, b = { GetPos = function() return V(500, 0, 0) end }, { GetPos = function() return V(4450, 0, 0) end } check.eq(R.KH2Sora.TownApart(a, b), true) check.eq(R.KH2Sora.TownApart(a, a), false) end
	T.cam(5100, 0) T.frames(3) check.eq(friend.hid, false) check.eq(gun.hid, false) check.eq(npc.hid, false) check.eq(prop.hid, true) check.eq(near.hid, true) check.eq(own.hid, true)
	friend.alive = false T.cam(5000, 6000) T.frames(5) C.word(friend, true) T.cam(5100, 0) T.frames(5) check.eq(friend.hid, true, "a dead one is the server's")
	friend.alive = true C.word(friend, false)
	T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120)
	check.eq(npc.hid, false) check.eq(prop.hid, false) check.eq(near.hid, false) check.eq(own.hid, true) check.eq(C.KH2Sora.TownUnseen, nil)
end)

check.run("a figure has the colour of its own area; the music is the area's own where it has one", function()
	local T = world()
	T.cam(100, 100) T.frames(40)
	local C = T.C
	C.use()
	local a, b = { GetPos = function() return V(-300, -300, 0) end }, { GetPos = function() return V(4700, -300, 0) end }
	C.KH2Sora.TownLight(a) check.near(T.S.lit[1], 0.5 ^ 2.2, 1e-9) C.KH2Sora.TownUnlight() C.KH2Sora.TownLight(b) check.near(T.S.lit[1], 0.25 ^ 2.2, 1e-9) C.KH2Sora.TownUnlight()
	check.eq(C.KH2Sora.TownMusic(), nil)
	local Music = require("kh2sora.core.music")
	check.eq(select(2, Music.mode(-1, true, true)), "tt") check.eq(select(2, Music.mode(-1, true, true, "hb")), "hb") check.eq(select(2, Music.mode(1, true, true, "hb")), nil)
	T.cam(5000, 6000) T.frames(60) C.use() check.eq(C.KH2Sora.TownMusic(), "hb")
end)

check.run("falling out: back where one last stood, in that area; no room there: a free place of the same area", function()
	local T = world()
	T.frames(30)
	T.on = 2 T.p.pos, T.p.on = V(5200, 300, 0), nil T.frames(60)
	T.p.air, T.p.on = true, nil T.p.pos = V(5200, 300, -900) T.frames(1) check.eq(T.p.pos.x, 5200) check.eq(T.p.pos.y, 300) check.eq(T.p.pos.z, 1)
	T.W.bodies = { V(5200, 300, 0) } T.p.pos = V(5200, 300, -900) T.frames(1) check.eq(T.p.pos.x > 4400 and T.p.pos.z > 0, true) check.eq(T.p.pos.x ~= 5200, true)
	T = world() T.frames(20) T.put(100, 300) T.frames(80) T.W.bodies = { V(100, 300, 0) } T.p.air, T.p.on = true, nil T.p.pos = V(5000, 0, -900) T.frames(1) check.eq(T.p.pos.x < 700, true, "he stood in the Sandlot, wherever he comes out under the town")
end)

check.run("a PC without that area's ground, or with another one: the Sandlot is as ever, the door stays shut with one line; put there he comes back; friends there are not seen", function()
	for name, his in pairs({ none = disk({ without = { "tt03", "tt06" } }), other = disk({ other = true, without = { "tt06" } }) }) do
		local T = world({ disk = disk(), his = his })
		T.C.use() local friend = T.C.player({ x = 5000, y = 0, z = 0 })
		T.frames(40)
		check.eq(T.p.nw2.kh2sora_town_plain, false, name) check.eq(names(T.S), HOME, name) check.eq(friend.hid, true, name)
		walkIn(T) T.frames(120) check.eq(T.p.pos.x, 585, name) check.eq(T.p.frozen, nil, name) check.eq(#T.W.said, 1, name) check.eq(T.W.said[1][2]:find("Run Setup to see the rest of the town", 1, true) ~= nil, true)
		T.S.text = {} T.frames(1) check.eq(T.S.alive, 3, name .. ": nothing of the other areas is built")
		T.put(200, 300) T.frames(60) T.put(5000, 0) T.frames(3) check.eq(T.p.pos.x, 200, name) check.eq(T.p.pos.z, 1) check.eq(#T.W.said, 1, "one line")
		check.eq(said(T.W, "^TOWN out ply=1 area=2"), 1)
	end
	-- nothing at all: the plain floor, the sign, no door
	local T = world({ disk = disk(), his = {} })
	T.frames(40) check.eq(T.p.nw2.kh2sora_town_plain, true) check.eq(#T.S.drawn, 0) check.eq(T.S.floor.hid, false) check.eq(T.S.text[1] ~= nil, true) check.eq(T.S.made, 0)
	walkIn(T) T.frames(60) check.eq(T.p.pos.x, 585) check.eq(#T.W.sent, 0)
end)

check.run("the line at a wall: none at an open door; 'Run Setup' where it is shut for him alone", function()
	local T = world() T.put(480, 100) T.frames(30) T.put(520, 100) T.frames(3) check.eq(#T.S.text, 0)
	T = world({ disk = disk(), his = disk({ without = { "tt03", "tt06" } }) }) T.put(520, 100) T.frames(30) check.eq(T.S.text[1], "Run Setup to see the rest of the town.")
	T = world({ disk = disk({ without = { "tt03", "tt06" } }) }) T.put(520, 100) T.frames(30) check.eq(T.S.text[1], "This way is closed right now.")
end)

check.run("the Sandlot's other day, while others stand in another area: they stay, its doors and picture are the new day's", function()
	local T = world()
	T.frames(30) walkIn(T) T.frames(40) T.on = 2 T.p.on = nil T.frames(60)
	local x, kept = T.p.pos.x, {} check.eq(x, 5480)
	for i, R in ipairs({ T.W, T.C }) do R.use() kept[i] = R.KH2Sora.TownTable("tt03") end
	x = 5235 T.p.pos, T.p.on = V(x, 330, 0), nil T.frames(60)
	T.W.use() T.W.day(nil, "1") T.frames(4)
	T.p.pos, T.p.air, T.p.on = V(x, 330, -900), true, nil T.frames(1) check.eq(T.p.pos.x, x, "and where one stood there still counts") check.eq(T.p.pos.y, 330) T.p.air = nil T.frames(60)
	check.eq(T.p.pos.x, x) check.eq(names(T.S), SECOND)
	for i, R in ipairs({ T.W, T.C }) do R.use() check.eq(R.KH2Sora.TownTable("tt03"), kept[i], "the other areas' tables stay") end
	T.C.use() check.eq(T.C.KH2Sora.TownWorld.keys.tt05, true) check.eq(T.C.KH2Sora.TownWorld.keys.tt04, nil)
	T.cam(0, 300) T.frames(60) check.eq(names(T.S), "sky/tt05 town/tt05_1 town/tt05_2")
	T.cam() T.put(5200, 100) T.frames(30) T.put(5585, 100) T.frames(120) check.eq(T.p.pos.x, 480) check.eq(names(T.S), "sky/tt05 town/tt05_1 town/tt05_2")
end)

check.run("'Clean up everything', a piece taken away, another screen size, the switch: all of it comes back, or goes", function()
	local T = world()
	T.cam(100, 100) T.frames(40)
	local made, reads = T.S.made, T.C.reads
	T.W.use() T.W.cleanup() T.frames(100) check.eq(T.S.made, made, "no picture is built again") check.eq(names(T.S), HOME)
	T.W.use() for _, e in ipairs(T.W.pieces()) do if e:GetArea() == 3 then e:Remove() break end end T.frames(4) local n = 0 for _, e in ipairs(T.W.pieces()) do if e:GetArea() == 3 then n = n + 1 end end check.eq(n, #T.W.KH2Sora.TownPieces("tt06"))
	T.C.use() T.C.run("OnScreenSizeChanged") check.eq(T.S.alive, 0) T.frames(30) check.eq(names(T.S), HOME) check.eq(T.S.alive, 6)
	T.W.use() T.W.set("kh2sora_feature_townareas", "0") T.frames(120)
	check.eq(names(T.S), HOME) check.eq(T.S.alive, 3) check.eq(T.C.KH2Sora.TownMany, nil) for _, e in ipairs(T.W.pieces()) do check.eq(e:GetArea(), 1) end
	T.W.use() T.W.set("kh2sora_feature_townareas", "1") T.frames(120) check.eq(T.C.KH2Sora.TownWorld ~= nil, true) check.eq(names(T.S), HOME)
end)

check.run("a client's word that he is ready counts only for the area he waits for, in the dark", function()
	local T = world()
	T.deaf = true
	T.frames(30) walkIn(T) T.frames(5) T.W.use() T.W.receive("kh2sora_town_go", T.p, 2) T.frames(60) check.eq(T.p.frozen, true, "said too early")
	T.W.use() T.W.receive("kh2sora_town_go", T.p, 3) T.frames(5) check.eq(T.p.frozen, true, "another area") T.W.use() T.W.receive("kh2sora_town_go", T.p, 2) T.frames(1) check.eq(T.p.frozen, false)
	T.W.use() T.W.receive("kh2sora_town_go", T.p, 2) T.W.receive("kh2sora_town_go", {}, 7)
end)

check.run("he says it only when his camera is there too: the server's word may come before his new place", function()
	local T = world()
	T.frames(30) walkIn(T) T.cam(585, 100) T.frames(60) check.eq(T.p.pos.x, 5480) check.eq(T.C.KH2Sora.TownHeld(2) ~= nil, true) check.eq(#T.C.sent, 0) check.eq(T.S.dark, 255)
	T.cam() T.frames(1) check.eq(#T.C.sent, 1)
end)

check.run("Garry's Mod does not make another area's piece solid on his PC: that area is shut for him, the Sandlot is not", function()
	local T = world()
	T.C.nomesh = function(e) return e:GetArea() == 2 end
	T.frames(120) check.eq(T.p.nw2.kh2sora_town_plain, false) check.eq(T.p.has:find("+03", 1, true), nil) check.eq(T.p.has:find("tt04", 1, true) ~= nil, true)
	walkIn(T) T.frames(60) check.eq(T.p.pos.x, 585) check.eq(#T.W.said, 1)
	T.C.nomesh = nil T.frames(300) check.eq(T.p.has:find("+03", 1, true) ~= nil, true) T.put(300, 100) T.frames(20) T.put(585, 100) T.frames(60) check.eq(T.p.pos.x, 5480)
end)

check.run("a broken picture of a neighbour: its ground in plain colours, the others stay whole", function()
	local d = disk() d[GEN .. "tt03_pic.lua"] = "return { v = 1, key = 'tt03', layers = { { how = 'solid', tris = { 1 } } } }"
	local T = world({ disk = d }) T.cam(100, 100) T.frames(40) check.eq(names(T.S), HOME) T.cam(5400, 100) T.frames(2) check.eq(names(T.S), "kh2sora_town_flat") check.eq(said(T.C, "^TOWN no pictures key=tt03"), 1)
	T.cam(100, 100) T.frames(2) check.eq(names(T.S), HOME)
end)

-- ---------------------------------------------------------------- the review of 2026-12-24
check.run("a friend who dies unseen is seen again: when one comes before his new life, and after it", function()
	for _, first in ipairs({ "one comes", "he lives" }) do
		local T = world()
		local C = T.C
		C.use() local friend = C.player({ x = 5000, y = 0, z = 0 })
		T.frames(40) check.eq(friend.hid, true)
		friend.alive = false T.frames(40)
		if first == "one comes" then T.cam(5100, 0) T.frames(40) friend.alive = true else friend.alive = true T.frames(10) T.cam(5100, 0) end
		T.frames(40) check.eq(friend.hid, false, first) check.eq(C.KH2Sora.TownUnseen(friend), false) check.eq(next(friend.fx), nil, "nothing of ours stays on him")
		T.cam(0, 300) T.frames(40) check.eq(friend.hid, true, "and he is hidden again")
	end
end)

check.run("what the server hides while it is hidden here stays hidden, until the server shows it", function()
	for _, wait in ipairs({ 0, 40 }) do -- (looked at once more in between, or not)
		local T = world()
		local C = T.C
		C.use()
		local friend = C.player({ x = 5000, y = 0, z = 0 })
		local prop, gun, blinks = C.thing({ x = 5100, y = 0, z = 0 }), C.thing({ x = 0, y = 0, z = 0 }), C.thing({ x = 5100, y = 50, z = 0 })
		gun.parent = friend blinks.fx[256] = true
		T.frames(40) check.eq(prop.hid, true) check.eq(gun.hid, true) check.eq(blinks.hid, true)
		C.word(prop, true) C.word(gun, true) C.word(friend, true)
		T.frames(wait) T.cam(5100, 0) T.frames(40)
		check.eq(prop.hid, true, "a prop") check.eq(gun.hid, true, "the weapon he has put away") check.eq(friend.hid, true) check.eq(blinks.hid, false) check.eq(blinks.fx[256], true, "its own mark stays") check.eq(blinks.fx[64], nil)
		C.word(prop, false) C.word(gun, false) C.word(friend, false) T.frames(40) check.eq(prop.hid, false) check.eq(friend.hid, false)
		T.cam(0, 300) T.frames(40) check.eq(prop.hid, true) check.eq(gun.hid, true)
		C.word(prop, true) T.W.use() T.W.set("kh2sora_feature_town", "0") T.frames(120) check.eq(prop.hid, true, "also at the end") check.eq(gun.hid, false)
	end
	-- a game that does not keep our mark: at least nothing stays away
	local T = world() T.C.use() local prop = T.C.thing({ x = 5100, y = 0, z = 0 }) prop.AddEffects = function() end
	T.frames(40) check.eq(prop.hid, true) T.cam(5100, 0) T.frames(40) check.eq(prop.hid, false)
end)

check.run("a thing whose model comes later is hidden then; brush models and the map itself never", function()
	local T = world()
	local C = T.C
	C.use()
	local late, brush, map = C.thing({ x = 5100, y = 0, z = 0 }), C.thing({ x = 5100, y = 0, z = 0 }), C.thing({ x = 5100, y = 0, z = 0 })
	local model = nil
	late.GetModel = function() return model end brush.GetModel = function() return "*7" end map.GetModel = function() return "maps/gm_twilight_town.bsp" end
	T.frames(40) check.eq(late.sets, nil) model = "" T.frames(40) check.eq(late.sets, nil)
	model = "a.mdl" T.frames(40) check.eq(late.hid, true) check.eq(brush.sets, nil) check.eq(map.sets, nil)
end)

check.run("the server's box of an area has another text and no piece came or went: the client's box is the new one", function()
	local T = world()
	T.frames(40)
	local name = "kh2sora_town_box_2"
	local lo, hi = Load.box(T.W.net[name])
	check.eq(T.C.KH2Sora.TownWorld[2].hi[1], hi[1])
	T.W.net[name] = Load.words({ 0, 0, 0 }, lo, { hi[1] + 500, hi[2], hi[3] })
	T.frames(20) check.eq(T.C.KH2Sora.TownWorld[2].hi[1], hi[1] + 500) check.eq(names(T.S), HOME) check.eq(T.S.made, T.S.alive, "no picture is built again")
	local had = T.C.KH2Sora.TownWorld T.frames(60) check.eq(T.C.KH2Sora.TownWorld, had, "and not made anew without need")
end)

check.run("the other areas are gone: their ground tables are let go, the Sandlot's stays", function()
	for _, switch in ipairs({ "kh2sora_feature_townareas", "kh2sora_feature_town" }) do
		local T = world()
		T.frames(40)
		local C, kept = T.C, {}
		C.use() for _, k in ipairs({ "tt04", "tt03", "tt06" }) do kept[k] = C.KH2Sora.TownTable(k) check.eq(kept[k] ~= nil, true) end
		T.W.use() T.W.set(switch, "0") T.frames(120)
		C.use() check.eq(C.KH2Sora.TownMany, nil)
		check.eq(C.KH2Sora.TownTable("tt04"), kept.tt04, switch)
		for _, k in ipairs({ "tt03", "tt06" }) do check.eq(C.KH2Sora.TownTable(k) ~= kept[k], true, switch .. " " .. k) end
	end
end)

check.run("a duel or a boss fight begins while it gets dark: he stays, free, and it is light again; after it the door takes him", function()
	for _, how in ipairs({ "duel", "boss" }) do
		local T = world()
		local fight = false
		T.W.KH2Sora.InBossFight = function() return how == "boss" and fight end
		T.frames(30) walkIn(T) T.frames(5) check.eq(T.p.frozen, true)
		fight, T.p.foe = true, how == "duel" and {} or nil
		T.frames(1) check.eq(T.p.frozen, false, how) T.W.use() check.eq(T.W.run("EntityTakeDamage", T.p), nil, "he can be hurt")
		T.frames(60) check.eq(T.p.pos.x, 585, how) check.eq(T.S.dark, 0) check.eq(said(T.W, "^TOWN go"), 0)
		fight, T.p.foe = false, nil T.frames(60) check.eq(T.p.pos.x, 5480, how)
	end
end)

check.run("a hit on his way through a door brings no reaction and no push either, whichever hook runs first (sv_hurt.lua)", function()
	local T = world({ cv = { kh2sora_feature_townareas = "1", kh2sora_feature_hurt = "1" } })
	local W, p = T.W, T.p
	W.use()
	_G.engine = { TickCount = function() return math.floor(W.now * 64) end, TickInterval = function() return 1 / 64 end }
	W.KH2Sora.IsSora = function(e) return e == p end
	p.seq = 0
	for _, n in ipairs({ "HitReact", "HitKs1", "HitKs2", "HitDir" }) do p["Set" .. n] = function(s, v) s[n] = v end end
	p.SetHitSeq, p.GetHitSeq, p.GetKS_iframes, p.GetYaw = function(s, v) s.seq = v end, function(s) return s.seq end, function() return 0 end, function() return 0 end
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_hurt.lua"))()
	local function vec(x, y, z) return { x = x, y = y, z = z, Length = function() return math.sqrt(x * x + y * y + z * z) end, IsZero = function() return x == 0 and y == 0 and z == 0 end } end
	local blast = { GetAttacker = function() end, GetInflictor = function() end, GetDamageType = function() return 64 end, GetDamage = function() return 50 end,
		GetDamageForce = function() return vec(9000, 0, 0) end, GetDamagePosition = function() return vec(500, 100, 0) end }
	local function hit() W.use() return W.hooks.EntityTakeDamage.kh2sora_hurt(p, blast) end
	T.frames(30) check.eq(hit(), nil) check.eq(p.seq, 1, "outside a door it counts")
	walkIn(T) T.frames(5) check.eq(p.frozen, true) check.eq(hit(), true) check.eq(p.seq, 1, "none on the way")
	T.frames(28) T.on = 2 check.eq(hit(), true) T.frames(80) check.eq(p.pos.x, 5480) check.eq(p.seq, 1)
	check.eq(hit(), nil) check.eq(p.seq, 2, "and after it again")
end)

-- ---------------------------------------------------------------- a passage KH2 built into two areas (core/townpass.lua, sh_townpass.lua)
-- the alley's closing wall at x = 600, y = 0 .. 200 of its room; behind it a corridor of 400.4 u to the closing wall of the other room, which lies the other way round and at
-- no whole unit. Both have the corridor's ground, the alley its sides. Its other way out leads to the Sandlot: not in this trial
local WALK = { { id = "alley", name = "Back Alley", at = { 0, 8000, 0 }, days = { "tt03" }, part = "alley" }, { id = "usual", name = "Usual", by = "alley", days = { "tt02" }, part = "alley" } }
local AT, LONG = { 1600.4, 200.3, 0 }, 400.4
local function turned(list)
	local out = {}
	for i, f in ipairs(list) do
		local g = { f[1] }
		for k = 2, #f, 3 do g[k], g[k + 1], g[k + 2] = -f[k], -f[k + 1], f[k + 2] end
		out[i] = g
	end
	return out
end
local function gate(t) for i, f in ipairs(t.body) do if f[1] == "x" then return i end end end
local function row(t, to, at, x, y, nx, walls)
	return { to = to, at = at, line = { x, y, 70, nx, 0, 140, LONG / 2, -75, 90 }, gates = { gate(t) }, attack = { gate(t) }, camera = {}, walls = walls }
end
local function walkDisk(o)
	o = o or {}
	local d = disk()
	local a, b = room("tt03", { exit(2, EAST), exit(4, WEST) }), room("tt02", {})
	for _, t in ipairs({ a, b }) do local x = t.body[gate(t)] for k = 4, #x, 3 do if x[k] > 0 then x[k] = 900 end end end -- (KH2's closing walls go up far over their doors)
	b.body, b.attack, b.exits = turned(b.body), turned(b.attack), { { 3, -600, -100, 100, 90, 100, 30, 100 } }
	for _, e in ipairs(b.entries) do e[2], e[3] = -e[2], -e[3] end
	local e = 600 + LONG
	a.body[#a.body + 1] = { "g", 600, 0, 0, e, 0, 0, e, 200, 0, 600, 200, 0 }
	b.body[#b.body + 1] = { "g", -e, -200, 0, -600, -200, 0, -600, 0, 0, -e, 0, 0 }
	a.next = { row(a, "tt02", AT, 600 + LONG / 2, 100, 1, { { "w", e, 0, 0, 600, 0, 0, 600, 0, 200, e, 0, 200 }, { "w", 600, 200, 0, e, 200, 0, e, 200, 200, 600, 200, 200 } }) }
	if not o.oneway then b.next = { row(b, "tt03", { -AT[1], -AT[2], 0 }, -600 - LONG / 2, -100, -1, {}) } end
	if o.wrong then b.next[1].at[1] = -1500 end
	d[GEN .. "tt03.lua"], d[GEN .. "tt02.lua"] = Room.text(a), Room.text(b)
	for _, k in ipairs({ "tt03", "tt02" }) do d[GEN .. k .. "_pic.lua"] = Room.text(picture(k)) end
	for _, k in ipairs(o.without or {}) do d[GEN .. k .. ".lua"], d[GEN .. k .. "_pic.lua"] = nil, nil end
	return d
end
local function walk(o)
	o = o or {}
	local T = world({ areas = WALK, disk = o.disk or walkDisk(), his = o.his })
	function T.at(x, y, z) T.put(x, 8000 + (y or 100), z) end -- (the alley's own axes)
	T.frames(60)
	return T
end
local USUAL = "sky/tt02 town/tt02_1 town/tt02_2"
local function stand(W, n) local out = {} for _, e in ipairs(W.pieces()) do if e:GetArea() == n then for _, k in ipairs((function() local r = {} for _, f in ipairs(W.KH2Sora.TownPieces(e:GetKey())[e:GetPiece()].faces) do r[#r + 1] = f[1] end return r end)()) do out[k] = (out[k] or 0) + 1 end end end return out end
local function across(W, z) W.use() local t, k = W.KH2Sora.TownRay("attack", V(500, 8100, z or 50), V(1200, 8100, z or 50)) return t and k end

check.run("a passage: the second area stands where the first one's table says, to the hundredth, on whole units; the closing walls are gone, the sides stand, on both sides alike", function()
	local T = walk()
	for _, R in ipairs({ T.W, T.C }) do
		R.use()
		local _, _, base = R.KH2Sora.TownArea(3)
		check.near(base.x, AT[1], 1e-6) check.near(base.y, 8000 + AT[2], 1e-6)
		check.eq(stand(R, 2).x, nil, "the alley's closing wall") check.eq(stand(R, 3).x, nil) check.eq(stand(R, 2).w > 12, true)
		local lo, n = math.huge, 0
		for _, e in ipairs(R.pieces()) do
			for _, k in ipairs({ "x", "y", "z" }) do check.eq(e.pos[k], math.floor(e.pos[k]), "whole units") end
			check.eq(e.built, true)
			if e:GetArea() == 3 then
				n = n + 1
				local a, b = math.huge, -math.huge
				for _, v in ipairs(e.mesh) do a, b = math.min(a, v.x), math.max(b, v.x) end
				lo = math.min(lo, e.pos.x + a)
				check.near(e.lo.x, a - 10, 1e-6, "its box lies round the solid") check.near(e.hi.x, b + 10, 1e-6)
			end
		end
		check.near(lo, AT[1] - 600 - LONG, 1e-6, "its corridor begins at the alley's closing wall") check.eq(n > 0, true)
		check.eq(across(R), nil, "a blow meets nothing in the open way") check.eq(select(2, R.KH2Sora.TownRay("attack", V(500, 8300, 50), V(700, 8300, 50))), "w", "beside it the wall is there")
		check.eq(#R.KH2Sora.TownWorld.links, 1)
	end
	check.eq(T.W.has("^TOWN pass tt03%-tt02 open") ~= nil, true) check.eq(T.W.has("^TOWN areas n=3") ~= nil, true)
end)

check.run("walking through: nothing gets dark, the picture changes in the middle and back, and only the ways out that are not open say so", function()
	local T = walk()
	T.at(0) T.frames(200) check.eq(names(T.S), SECOND)
	local sent = #T.W.sent
	for _, way in ipairs({ { 560, 1240, 20 }, { 1240, 560, -20 } }) do
		for x = way[1], way[2], way[3] do
			T.at(x) T.frames(12)
			check.eq(T.S.dark, 0, x) check.eq(names(T.S), x < 800.2 and SECOND or USUAL, x) check.eq(#T.S.text, 0, "no line in the passage")
			check.eq(T.p.pos.x, x, "nobody is put anywhere")
		end
	end
	check.eq(#T.W.sent, sent, "no door of KH2's with a fade") check.eq(said(T.W, "^TOWN back"), 0)
	T.at(-580) T.frames(60) check.eq(#T.W.sent, sent, "no way to the Sandlot yet") check.eq(T.p.pos.x, -580)
	T.put(580, 100) T.frames(120) check.eq(T.S.text[1] ~= nil, true) check.eq(names(T.S), HOME) check.eq(T.p.pos.x, 580, "nor from it")
end)

check.run("the name of a place (cl_townname.lua): on joining, at a door once it gets light, for a normal player; not for another day; without a fade at the passage's other end, once", function()
	local function named(T) local t = {} for _, l in ipairs(T.C.logs) do t[#t + 1] = l:match("^TOWN name key=(%w+)") end return table.concat(t, " ") end
	local T = world() T.C.cv.kh2sora_town_names = "1" T.frames(200) check.eq(named(T), "tt04")
	walkIn(T) T.frames(20) check.eq(named(T), "tt04") T.on = 2 T.frames(60) check.eq(T.S.dark, 0) check.eq(named(T), "tt04 tt03") check.eq(T.S.text[1] ~= nil, true) T.frames(300) check.eq(#T.S.text, 0) check.eq(named(T), "tt04 tt03")
	T = walk() T.C.cv.kh2sora_town_names = "1" T.at(0) T.frames(200)
	local before = named(T)
	for _ = 1, 3 do for _, x in ipairs({ 700, 780, 820, 900, 820, 780 }) do T.at(x) T.frames(12) end end check.eq(named(T), before, "to and fro in its middle")
	T.C.use() T.C.KH2Sora.TownWorld[2].t, T.keep = nil, T.C.KH2Sora.TownWorld[2].t check.eq(T.C.KH2Sora.TownNow(), nil, "a place his build has not") T.C.KH2Sora.TownWorld[2].t = T.keep
	T.at(900) T.frames(12) T.at(1700) T.frames(20) check.eq(named(T), before .. " tt02") check.eq(T.S.text[1] ~= nil, true)
end)

check.run("who and what is in the other area is hidden, nobody in the passage is", function()
	local T = walk()
	T.C.use()
	local deep, mid, near = T.C.thing({ x = 1700, y = 8100, z = 0, npc = true }), T.C.thing({ x = 900, y = 8100, z = 0 }), T.C.thing({ x = 0, y = 8300, z = 0 })
	T.at(0) T.frames(200) check.eq(deep.hid, true) check.eq(mid.hid == true, false) check.eq(near.hid == true, false)
	T.at(-560) T.frames(2) T.C.use() check.eq(T.C.KH2Sora.TownApart(T.me, deep), true, "far from the passage") check.eq(T.C.KH2Sora.TownApart(T.me, mid), false) T.at(0)
	T.at(1500) T.frames(60) check.eq(deep.hid, false) check.eq(mid.hid == true, false) check.eq(near.hid, true)
	deep.pos = V(700, 8100, 0) T.frames(60) check.eq(deep.hid, false)
end)

check.run("a boss fight near the passage: it is closed on both sides, who stands in it is put out, and it opens after it; one far away changes nothing", function()
	local T = walk()
	local W, fighter = T.W, nil
	W.use()
	local other = W.player({ x = 0, y = 8300, z = 0 })
	W.KH2Sora.InBossFight = function(p) return p == fighter end
	T.at(1100) T.frames(30)
	fighter = other W.use() W.fight(true) other.pos = V(0, 100, 0) T.frames(60)
	check.eq(across(W), nil, "it is in the Sandlot")
	other.pos = V(0, 8300, 0) T.at(700) T.frames(60)
	check.eq(T.p.pos.x < 600 or T.p.pos.x > 1000.4, true, "out of the passage")
	for _, R in ipairs({ W, T.C }) do check.eq(across(R), "x") check.eq(stand(R, 2).x, 1) check.eq(stand(R, 3).x, 1) for _, e in ipairs(R.pieces()) do check.eq(e.built, true) end end
	check.eq(said(W, "^TOWN pass tt03%-tt02 shut"), 1)
	T.at(-300) T.frames(60)
	W.use() W.fight(false) fighter = nil T.frames(60)
	for _, R in ipairs({ W, T.C }) do check.eq(across(R), nil) check.eq(stand(R, 2).x, nil) end
	-- in the very plane of a closing wall his middle is still, or already, outside: his body is not
	for _, x in ipairs({ 588, 1012 }) do
		T.at(x) T.frames(60) check.eq(T.p.pos.x, x, "open")
		fighter = other W.use() W.bodies[1] = V(x < 800 and 600 or 1000.4, 8100, 0) W.fight(true) T.frames(60) W.use() W.bodies[1] = nil -- (the wall: the made-up world knows only such bodies)
		check.eq(math.abs(T.p.pos.x - 600) >= 16 and math.abs(T.p.pos.x - 1000.4) >= 16 and (T.p.pos.x < 600 or T.p.pos.x > 1000.4), true, "not in the wall: " .. T.p.pos.x)
		W.use() W.fight(false) fighter = nil T.frames(60)
	end
	for _, x in ipairs({ 582, 1018 }) do -- (at the closed wall, outside: he is left alone)
		fighter = other W.use() W.fight(true) T.frames(30) T.at(x) T.frames(60) check.eq(T.p.pos.x, x, "beside the wall")
		W.use() W.fight(false) fighter = nil T.frames(60)
	end
	-- he runs in while it shuts ; he gets in while it is shut (a teleport, a wall that came late)
	T.at(560) T.frames(30) fighter = other W.use() W.fight(true)
	for i = 1, 30 do if T.p.pos.x >= 560 and T.p.pos.x < 760 then T.at(560 + i * 10) end T.frames(1) end
	T.frames(40) check.eq(T.p.pos.x < 584 or T.p.pos.x > 1016.4, true, "ran in: " .. T.p.pos.x)
	T.at(800) T.frames(40) check.eq(T.p.pos.x < 584 or T.p.pos.x > 1016.4, true, "got in: " .. T.p.pos.x)
	W.use() W.fight(false) fighter = nil T.frames(60)
	fighter = other W.use() W.fight(true) T.frames(40) other.pos = V(590, 8100, 0) T.frames(40) -- (a fighter who walks out in the fight, up to the wall)
	check.eq(across(W), "x", "it stays shut") W.use() W.fight(false) fighter = nil T.frames(60)
	-- a fighter in the passage himself: no wall comes down on him
	fighter = T.p W.use() W.fight(true) T.at(700) T.frames(60) check.eq(across(W), nil) check.eq(T.p.pos.x, 700)
end)

check.run("a PC that has the alley but not the other ground: he does not come through and does not fall, others do", function()
	local T = walk({ his = walkDisk({ without = { "tt02" } }) })
	T.at(300) T.frames(60)
	check.eq(T.p.pos.x, 300)
	for x = 560, 720, 20 do T.at(x) T.frames(4) check.eq(T.p.pos.x, x, "the near half is his") end
	T.p.yaw = 33 T.at(770) T.frames(4)
	check.near(T.p.pos.x, 750, 3, "just before the line") check.near(T.p.pos.y, 8100, 1e-6) check.eq(T.p.yaw, 33, "he looks where he looked")
	T.frames(60) check.near(T.p.pos.x, 750, 3, "and stays there")
	T.W.use() T.W.bodies[1] = V(750, 8100, 0) T.at(770) T.frames(4) T.W.use() T.W.bodies[1] = nil
	check.eq(T.p.pos.x < 600, true, "no room there: back in the alley") check.eq(T.p.pos.y > 7000, true, "not in the Sandlot") check.eq(T.p.pos.z >= 0, true)
	local n = 0 for _, s in ipairs(T.W.said) do if s[2]:find("Run Setup") then n = n + 1 end end check.eq(n, 1)
	T.at(790) T.frames(4) check.eq(T.p.pos.x < 753, true) n = 0 for _, s in ipairs(T.W.said) do if s[2]:find("Run Setup") then n = n + 1 end end check.eq(n, 1, "one line is enough")
	T.at(1500) T.frames(4) check.eq(T.p.pos.y < 2000, true, "put into it by somebody: the Sandlot")
	T.at(560) T.frames(30) check.eq((T.S.text[1] or ""):find("Run Setup") ~= nil, true, "he reads why")
	T.W.use() local friend = T.W.player({ x = 1100, y = 8100, z = 0 }) T.frames(5) check.eq(friend.pos.x, 1100, "one who has it")
end)

check.run("two tables that do not fit together, or no second one: that area stays away and the alley's wall stands", function()
	for what, d in pairs({ oneway = walkDisk({ oneway = true }), wrong = walkDisk({ wrong = true }), none = walkDisk({ without = { "tt02" } }) }) do
		local T = walk({ disk = d })
		check.eq(stand(T.W, 3).g, nil, what) check.eq(stand(T.W, 2).x, 1, what) check.eq(across(T.W), "x", what) check.eq(across(T.C), "x", what)
		check.eq(T.W.has("^TOWN area tt02 stays closed: ") ~= nil, true, what)
		T.at(560) T.frames(30) check.eq(T.S.text[1], "This way is closed right now.", what)
	end
end)

check.run("falling out in the second area, clean up, the switch off and on, plain colours: the passage is as it was", function()
	local T = walk()
	T.at(1700) T.on = 3 T.frames(60) T.at(1700, 100, -900) T.p.air = true T.frames(5) T.p.air = nil
	check.eq(T.p.pos.x, 1700) check.eq(T.p.pos.z >= 0, true)
	T.W.use() T.W.cleanup() T.frames(60)
	for _, R in ipairs({ T.W, T.C }) do check.eq(across(R), nil) check.eq(stand(R, 2).x, nil) check.eq(stand(R, 2).g ~= nil, true) end
	T.W.use() T.W.set("kh2sora_feature_townareas", "0") T.frames(120) check.eq(across(T.W), nil) check.eq(#stand(T.W, 2), 0) check.eq(T.C.KH2Sora.TownWorld, nil) check.eq(T.W.net.kh2sora_town_pass, "")
	T.W.use() T.W.set("kh2sora_feature_townareas", "1") T.frames(120) check.eq(across(T.C), nil) check.eq(stand(T.C, 3).g ~= nil, true)
	local d = walkDisk() d[GEN .. "tt03_pic.lua"] = nil
	T = walk({ disk = d }) T.at(0) T.frames(200)
	local red = 0
	for _, m in ipairs(T.S.drawn) do for _, v in ipairs(m.t or {}) do if v.pos and v.pos.x == 600 and v.color.r > v.color.g * 1.6 then red = red + 1 end end end
	check.eq(red, 0, "no closing wall in plain colours either")
end)

-- both pictures with the builder's marks (seam.py): the first list of each its own, then one that is a stand-in for the other area, then its own roofs over there
local function seamed(o)
	local d = walkDisk(o)
	for k, to in pairs({ tt03 = "tt02", tt02 = "tt03" }) do
		local t = picture(k, 3)
		t.with = { to }
		t.layers[2].alone, t.layers[3].far = to, to
		t.layers[4] = { cell = "q1", mat = "town/" .. k .. "_edge", how = "solid", order = 3, tris = TRI, edge = to }
		t.layers[5] = { cell = "q1", mat = "town/" .. k .. "_glass", how = "alpha", order = 4, tris = TRI }
		d[GEN .. k .. "_pic.lua"] = Room.text(t)
	end
	return d
end
check.run("near the passage both areas are drawn, each without its stand-in for the other; the sky is one area's; the solid lists of both come before the see-through ones", function()
	local T = walk({ disk = seamed() })
	T.at(0) T.frames(260)
	local A = "sky/tt03 town/tt03_1 town/tt03_3 town/tt03_edge town/tt02_1 town/tt02_glass town/tt03_glass" -- (the see-through things of the area he is in come last: cl_townorder.lua)
	local B = "sky/tt02 town/tt03_1 town/tt02_1 town/tt02_3 town/tt02_edge town/tt03_glass town/tt02_glass"
	local MID = "sky/%s town/tt03_1 town/tt03_edge town/tt02_1 town/tt02_edge town/%s_glass town/%s_glass" -- in the passage: no house of one in a room of the other, but no gap at its corners
	check.eq(names(T.S), A, "from the alley")
	for _, m in ipairs(T.S.drawn) do if m.mat == "town/tt02_1" then check.near(m.x, AT[1], 1e-6) check.near(m.y, 8000 + AT[2], 1e-6) end end
	T.at(950) T.frames(20) check.eq(names(T.S), MID:format("tt02", "tt03", "tt02"), "behind the middle")
	T.at(700) T.frames(20) check.eq(names(T.S), MID:format("tt03", "tt02", "tt03"), "before it")
	T.at(990, 300) T.frames(20) T.cam(990, 8300, 64) T.frames(20) check.eq(names(T.S), B, "out of the passage, on the other side") T.cam()
	T.at(-560) T.frames(60) check.eq(names(T.S), SECOND .. " town/tt03_3 town/tt03_edge town/tt03_glass", "far from the passage: the whole alley alone")
	T.S.clear() T.C.command("kh2sora_dbg_town_seen", nil)
end)
check.run("the strips in the seam are there only while the other area is drawn too", function()
	local d = seamed()
	local t = picture("tt03", 3) t.with = { "tt02" } t.layers[2].both, t.layers[3].both = "tt02", "tt09"
	d[GEN .. "tt03_pic.lua"] = Room.text(t)
	local T = walk({ disk = d })
	T.at(0) T.frames(260) check.eq(names(T.S):find("town/tt03_1 town/tt03_2 town/tt02_1", 1, true) ~= nil, true, names(T.S))
	T.at(-560) T.frames(60) check.eq(names(T.S), "sky/tt03 town/tt03_1")
end)
check.run("while both are drawn nobody in either is hidden, and shadows are laid once", function()
	local T = walk({ disk = seamed() })
	T.C.use()
	local deep, near = T.C.thing({ x = 1700, y = 8100, z = 0, npc = true }), T.C.thing({ x = 0, y = 8300, z = 0 })
	local laid = 0
	T.C.KH2Sora.TownShadeLay = function() laid = laid + 1 end
	T.at(300) T.frames(260) check.eq(deep.hid == true, false) check.eq(near.hid == true, false)
	T.at(-560) T.frames(60) check.eq(deep.hid, true)
	T.at(300) T.frames(60) check.eq(deep.hid, false)
	T.at(1500) T.frames(60) check.eq(near.hid == true, false)
end)
check.run("a neighbour whose picture is not there yet, or without the marks: one area at a time, as before", function()
	local d = seamed() d[GEN .. "tt02_pic.lua"] = Room.text(picture("tt02"))
	local T = walk({ disk = d }) T.at(0) T.frames(260) check.eq(names(T.S), SECOND .. " town/tt03_3 town/tt03_edge town/tt03_glass")
	T.at(1300) T.frames(30) check.eq(names(T.S), USUAL)
	T = walk({ disk = seamed({ without = { "tt02" } }) }) T.at(0) T.frames(260) check.eq(names(T.S), SECOND .. " town/tt03_3 town/tt03_edge town/tt03_glass")
end)

check.run("NextBots walk through: the two grounds are one for them", function()
	local T = walk()
	T.W.use()
	local g = T.W.KH2Sora.TownMore.grounds()
	check.eq(#g, 1) check.eq(T.W.KH2Sora.TownMore.grounds()[1].t, g[1].t, "the same table each time")
	local areas, links = require("kh2sora.core.townnav").areas(g[1].t)
	local function at(x, y) for i, a in ipairs(areas) do if x >= a[1] and x <= a[3] and y >= a[2] and y <= a[4] then return i end end end
	local from, to, seen, list, i = at(0, 300), at(1700, 100), {}, {}, 1
	check.eq(from ~= nil and to ~= nil, true) seen[from], list[1] = true, from
	while list[i] do for _, l in ipairs(links) do if l[1] == list[i] and not seen[l[2]] then seen[l[2]] = true list[#list + 1] = l[2] end end i = i + 1 end
	check.eq(seen[to], true)
end)

check.run("no room at the other side: he waits before the door, light, with one line; as soon as there is some he goes; it gets full while it is dark: light again, he stays", function()
	local d, r = disk(), room("tt03", { exit(4, EAST), exit(6, WEST) })
	r.entries = { { 0, 480, 100, 0, 180 } }
	for _, w in ipairs({ { 530, 50, 530, 150 }, { 530, 150, 430, 150 }, { 430, 150, 430, 50 }, { 430, 50, 530, 50 } }) do r.body[#r.body + 1] = { "w", w[1], w[2], 0, w[3], w[4], 0, w[3], w[4], 90, w[1], w[2], 90 } end
	d[GEN .. "tt03.lua"] = Room.text(r)
	local T = world({ disk = d })
	T.W.use() local other = T.W.player({ x = 5480, y = 100, z = 0 })
	T.frames(30) walkIn(T) T.frames(120)
	check.eq(T.p.pos.x, 585) check.eq(T.p.frozen == true, false) check.eq(T.S.dark, 0) check.eq(#T.W.said, 1) check.eq(T.W.said[1][2]:find("no room", 1, true) ~= nil, true, T.W.said[1][2])
	T.W.use() other.pos = V(0, -400, 0) T.frames(60) check.eq(T.p.pos.x, 5480) check.eq(#T.W.said, 1)
	T = world({ disk = d }) T.W.use() other = T.W.player({ x = 0, y = -400, z = 0 })
	T.frames(30) walkIn(T) T.frames(10) check.eq(T.S.dark > 0, true) T.W.use() other.pos = V(5480, 100, 0) T.frames(90)
	check.eq(T.p.pos.x, 585) check.eq(T.p.frozen, false) check.eq(T.S.dark, 0) check.eq(T.W.KH2Sora.TownPassing(T.p), false)
	T.W.use() other.pos = V(0, -400, 0) T.frames(90) check.eq(T.p.pos.x, 5480)
end)

check.run("a door takes his Drive Form along (TownBring), his moves end; while he is changing into one it waits for him", function()
	local T = world() T.frames(30) local p = T.p
	p.mode, p.form, p.kh2sora_drive = 7, 4, { form = 4, pending = true } local resets = #p.resets
	function p:GetMode() return self.mode end function p:SetMode(m) self.mode = m end function p:GetKS_form() return self.form end function p:SetYaw(y) self.body = y end
	walkIn(T) T.frames(60) check.eq(p.pos.x < 1000, true, "he is changing") check.eq(p.frozen == true, false)
	p.kh2sora_drive.pending = false T.frames(100)
	check.eq(p.pos.x, 5480) check.eq(p.kh2sora_held_form, 4) check.eq(p.mode, 0) check.eq(p.body, 180) check.eq(#p.resets, resets, "no reset: that would end the form")
end)

check.run("a Drive asked for while it is getting dark: it stays dark until he has the form, 3 s more at the most; then he goes", function()
	for _, long in ipairs({ 40, 1000 }) do
		local T = world() T.frames(30) local p = T.p p.kh2sora_drive = { form = 0 }
		walkIn(T) T.frames(20) check.eq(p.frozen, true) p.kh2sora_drive.pending = true T.frames(14)
		local n = 14 while p.pos.x < 1000 and n < 400 do check.eq(T.S.dark, 255) if n == long then p.kh2sora_drive.pending = nil end T.frames(1) n = n + 1 end
		check.eq(p.pos.x, 5480) check.eq(long == 40 and n <= 45 or long == 1000 and n > 180 and n < 215, true, long .. ": " .. n)
		T.frames(100) check.eq(T.S.dark, 0) check.eq(p.frozen, false)
	end
end)

-- a door of ours (core/town.lua DOORS): in the Sandlot's middle, into the second area and back
local DOORS = { { from = 4, to = 3, text = "Enter", box = { 0, 300, 36, 90, 22, 18, 36 }, come = { 0, 0, 0, 45 } }, { from = 3, to = 4, text = "Leave", box = { 60, 0, 36, 90, 22, 18, 36 }, come = { -60, 300, 0, 180 } } }
check.run("a door that opens with a button: nobody goes through by standing there; pressed: KH2's dark, over there, light; and back; two at once do not come into each other", function()
	local T = world({ doors = DOORS })
	local W, RS = T.W, { entries = {} }
	T.C.use() T.C.KH2Sora.ReactionSlot, T.C.KH2Sora.IsSora = RS, function() return true end
	function RS.set(id, e) RS.entries[id] = e end
	function RS.clear(id) RS.entries[id] = nil end
	T.put(100, 300) T.frames(60) check.eq(RS.entries.town_door, nil, "who passes by reads nothing")
	T.put(0, 300) T.frames(200) check.eq(T.p.pos.x, 0) check.eq(RS.entries.town_door.text, "Enter") check.eq(RS.entries.town_door.action, "town") check.eq(#W.sent, 0)
	W.use() W.command("kh2sora_town_door", T.p) check.eq(T.p.frozen, true) T.frames(20) check.eq(T.S.dark > 0, true) check.eq(RS.entries.town_door, nil, "in the dark: gone")
	T.frames(200) check.eq(T.p.pos.x, 5000) check.eq(T.p.pos.y, 0) check.eq(T.p.frozen, false) check.eq(T.S.dark, 0) check.eq(RS.entries.town_door, nil, "he steps out beside it")
	W.use() W.command("kh2sora_town_door", T.p) T.frames(60) check.eq(T.p.pos.x, 5000, "not before it")
	T.put(5060, 0) T.frames(5) check.eq(RS.entries.town_door.text, "Leave") W.use() W.command("kh2sora_town_door", T.p) T.frames(200) check.eq(T.p.pos.x, -60) check.eq(T.p.pos.y, 300)
	-- two
	W.use() local other = W.player({ x = 0, y = 310, z = 0 }) T.put(0, 290) T.frames(5) W.use()
	W.command("kh2sora_town_door", T.p) W.command("kh2sora_town_door", other) T.frames(400)
	check.eq(T.p.pos.x > 4000 and other.pos.x > 4000, true, "both")
	check.eq(math.max(math.abs(T.p.pos.x - other.pos.x), math.abs(T.p.pos.y - other.pos.y)) >= 32, true, "beside each other")
end)
check.run("a door of ours: not in a fight, not dead, not from a seat; who has not that ground reads why; the area gone: no door, no prompt, no hook left", function()
	local T = world({ doors = DOORS, his = disk({ without = { "tt03" } }) })
	T.frames(60) T.put(0, 300) T.frames(5) local W = T.W W.use() W.command("kh2sora_town_door", T.p) T.frames(5) check.eq(T.p.pos.x, 0) check.eq(#W.said, 1) check.eq(W.said[1][2]:find("Run Setup", 1, true) ~= nil, true)
	T.frames(64) W.use() local n, t0 = #W.said, W.now for _ = 1, 60 do W.command("kh2sora_town_door", T.p) T.frames(1) W.use() end
	check.eq(#W.said - n <= math.ceil((W.now - t0) / 0.5) + 1, true, "a wild finger is not answered 60 times: " .. #W.said - n) check.eq(#W.said > n, true)
	T = world({ doors = DOORS }) W = T.W T.frames(60) T.put(0, 300) T.frames(5)
	local function no(what, set, unset) W.use() set() W.command("kh2sora_town_door", T.p) check.eq(T.p.frozen == true, false, what) unset() end
	no("dead", function() T.p.alive = false end, function() T.p.alive = true end) no("a duel", function() T.p.foe = T.p end, function() T.p.foe = nil end)
	no("a seat", function() T.p.car = true end, function() T.p.car = nil end)
	W.use() W.set("kh2sora_feature_town", "0") T.frames(120) check.eq(hooks(T.C):find("towndoor", 1, true), nil) W.use() W.command("kh2sora_town_door", T.p)
end)
check.run("a door of ours for a player who is not Sora: his own key and the word, and Use is the door's", function()
	local T = world({ doors = DOORS }) local C = T.C C.use() C.KH2Sora.IsSora = function() return false end
	input = { LookupBinding = function() return "e" end } T.frames(60) T.put(0, 300) T.frames(5)
	check.eq(table.concat(T.S.text, " "):find("E: Enter", 1, true) ~= nil, true, table.concat(T.S.text, " "))
	local bind for id, f in pairs(C.hooks.PlayerBindPress) do bind = f end
	C.use() check.eq(bind(T.me, "+use", true), true) check.eq(C.ran[#C.ran][1], "kh2sora_town_door") check.eq(bind(T.me, "+jump", true), nil)
	T.put(100, 300) T.frames(5) C.use() check.eq(bind(T.me, "+use", true), nil) input = nil
end)

check.run("KH2's own place of arrival lies on a stair, where no place of ours is: he still comes in just there; with somebody on it: beside him", function()
	local d = disk()
	local t = room("tt03", { exit(4, EAST), exit(6, WEST) }) t.entries[1] = { 0, 175, 0, 0, 180 } -- (half on the bench, half on the ground)
	d[GEN .. "tt03.lua"] = Room.text(t)
	for _, taken in ipairs({ false, true }) do
		local T = world({ disk = d })
		T.frames(30)
		if taken then T.W.use() T.W.player({ x = 5175, y = 0, z = 0 }) end
		walkIn(T) T.frames(200)
		check.eq(T.W.KH2Sora.TownWhere(T.p.pos), 2)
		local far = math.max(math.abs(T.p.pos.x - 5175), math.abs(T.p.pos.y)) check.eq(taken and far >= 32 or far == 0, true, tostring(taken) .. " " .. far)
	end
end)

check.run("the developer's way into an area: kh2sora_dbg_town_go", function()
	local T = walk()
	T.W.use() T.p.host = true local y = T.p.pos.y
	T.W.command("kh2sora_dbg_town_go", T.p, "alley") T.frames(2) check.eq(T.p.pos.y, y, "refused without the debug tools")
	T.W.use() T.W.cv.kh2sora_debug_tools = "1"
	for _, c in ipairs({ { "alley", 2 }, { "usual", 3 }, { "sandlot", 1 } }) do
		T.W.use() T.W.command("kh2sora_dbg_town_go", T.p, c[1]) T.frames(30)
		T.W.use() check.eq(T.W.KH2Sora.TownWhere(T.p.pos), c[2], c[1])
	end
	-- by its name too, as it is written on the console: two words
	for _, c in ipairs({ { 2, "Back", "Alley" }, { 3, "tt02" }, { 1, "sand" } }) do
		T.W.use() T.W.command("kh2sora_dbg_town_go", T.p, unpack(c, 2)) T.frames(30)
		T.W.use() check.eq(T.W.KH2Sora.TownWhere(T.p.pos), c[1], c[2])
	end
	T.W.use() T.W.command("kh2sora_dbg_town_go", T.p, "moon") check.eq(T.W.has("ERROR.*sandlot alley usual") ~= nil, true)
end)

check.run("near an open passage one can aim at whom one sees through it: server and player say the same; not from afar, not while it is shut", function()
	local T = walk()
	for _, R in ipairs({ T.W, T.C }) do
		R.use()
		local function p(x, y) return { GetPos = function() return V(x, 8000 + (y or 100), 0) end } end
		local function apart(a, b) return R.KH2Sora.TownApart(p(a), p(b)) end
		check.eq(apart(300, 1500), false) check.eq(apart(1500, 300), false, "there and back") check.eq(apart(-560, 1500), true) check.eq(apart(300, 500), false)
		check.eq(R.KH2Sora.TownApart(p(300), { GetPos = function() return V(0, 0, 0) end }), true, "a third area")
		local real = GetGlobal2String GetGlobal2String = function(k, d) if k == "kh2sora_town_pass" then return "" end return real(k, d) end
		check.eq(apart(300, 1500), true, "shut") GetGlobal2String = real check.eq(apart(300, 1500), false)
	end
end)
check.run("over the middle nothing jumps: haze by the way, the lamps, smoke and shadow ground of both; the sun and the sky are the camera's", function()
	local d = seamed()
	local T = walk({ disk = d }) T.C.use()
	local mix, got = nil, {}
	for _, k in ipairs({ "Shade", "Glow", "Fx" }) do T.C.KH2Sora["Town" .. k .. "Show"] = function(a, b) got[k] = { a, b } end end
	local real = T.C.KH2Sora.TownSkyMix T.C.KH2Sora.TownSkyMix = function(o, k) mix = { o, k } return real(o, k) end
	T.at(0) T.frames(260) T.C.use()
	local A, B = T.C.KH2Sora.TownHeld(2), T.C.KH2Sora.TownHeld(3) check.eq(A ~= nil and B ~= nil, true)
	check.eq(mix[1], B.sky) check.eq(mix[2], 0) check.eq(got.Fx[1], A.fx) check.eq(got.Fx[2], B.fx) check.eq(got.Glow[2], B.glow)
	local function of(x) local own, other, k = T.C.KH2Sora.TownSkyOf({ GetPos = function() return V(x, 8100, 0) end }) return own, other, k end
	local own, other, k = of(799) check.eq(own, A.sky) check.eq(other, B.sky) check.eq(k > 0.48 and k <= 0.5, true) own, other, k = of(801) check.eq(own, B.sky) check.eq(other, A.sky) check.eq(k > 0.48 and k <= 0.5, true)
	own, other, k = of(0) check.eq(own, A.sky) check.eq((k or 0) == 0, true)
	T.at(799) T.frames(20) local a = mix[2] check.eq(mix[1], B.sky) check.eq(a > 0.48 and a <= 0.5, true)
	T.at(801) T.frames(20) check.eq(mix[1], A.sky) check.eq(mix[2] > 0.48 and mix[2] <= 0.5, true) check.eq(got.Fx[1], B.fx) check.eq(got.Fx[2], A.fx) check.eq(got.Glow[1], B.glow) check.eq(got.Glow[2], A.glow)
	if A.shadow then check.eq(got.Shade[2].shadow, A.shadow) check.eq(got.Shade[2].has(0, 8100, 0), true) check.eq(got.Shade[2].has(1500, 8100, 0), false) check.near(got.Shade[2].side(790, 8100, 0), 10, 1e-6) check.eq(got.Shade[2].side(0, 8100, 0), nil) end
	T.at(-560) T.frames(60) check.eq(mix[1], nil) check.eq(got.Fx[2], nil) check.eq(got.Glow[2], nil) check.eq(got.Shade[2], nil)
end)
check.run("another screen size beside a passage: both pictures are built again, no error", function()
	local T = walk({ disk = seamed() }) T.at(0) T.frames(260) check.eq(names(T.S):find("tt02_1", 1, true) ~= nil, true)
	T.C.use() T.C.hooks.OnScreenSizeChanged.kh2sora_townload() names(T.S) check.eq(T.C.KH2Sora.TownMany.beside, nil)
	for _, n in ipairs({ 2, 3, 1 }) do T.C.KH2Sora.TownMany.picture(n) end T.C.KH2Sora.TownMany.picture()
	T.frames(260) check.eq(names(T.S):find("tt02_1", 1, true) ~= nil, true) check.eq(T.C.has("ERROR"), nil)
end)
check.run("a client that changes his word all the time: two lines a second, cut short; the last word counts in the end; a fighter is not moved to another place", function()
	local T = world() T.frames(60)
	local W = T.W W.use()
	T.put(-300, 350) T.frames(40) W.use()
	local lines, moved, own = said(W, "^TOWN ply="), T.p.moved or 0, T.p.has
	local long = ("x"):rep(400)
	for i = 1, 66 do T.p.has = i % 2 == 1 and long .. i or own W.tick() end
	check.eq(said(W, "^TOWN ply=") - lines <= 3, true, "lines " .. said(W, "^TOWN ply=") - lines) check.eq((T.p.moved or 0) - moved <= 2, true, "moves " .. (T.p.moved or 0) - moved)
	for _, l in ipairs(W.logs) do if l:find("^TOWN ply=") then check.eq(#l < 120, true, l) end end
	T.p.has = own W.tick(80) check.eq(W.KH2Sora.TownPlain(T.p), false)
	T.p.foe = T.p T.p.has = "junk" W.tick(80) check.eq(W.KH2Sora.TownPlain(T.p), true)
	T.put(-300, 350, -4) moved = T.p.moved or 0
	T.p.has = own W.tick(80) check.eq(W.KH2Sora.TownPlain(T.p), false) check.near(T.p.pos.x, -300, 1) check.near(T.p.pos.y, 350, 1)
end)
