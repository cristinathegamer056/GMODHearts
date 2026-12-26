-- Twilight Town's picture (map gm_twilight_town; plan 2026-12-24, Task 6): each player's own table gen/town_<key>_pic.lua (its fields: builder/gmod/towndata.py),
-- one mesh a list, drawn by piece 1 of the ground (entities/kh2sora_town.lua). Never sent, never asked of the server.
-- Nothing runs and nothing is read before that entity draws: on every other map this file does nothing.
-- A large table comes in parts, one a frame (packed: core/townpack.lua; an older build's: town_<key>_pic_1.lua ..; core/town.lua Town.whole). Built in pieces over some frames, as the glass platform (cl_arena.lua); until it is all there one sees the map's plain floor.
-- Ground without pictures (none in this build, or a broken table): the ground's own faces in plain colours, and one line. A single picture that is not
-- there: its list in its painted light alone; a see-through one is left out.
-- The sky, the haze and the colours on the figures (cl_townsky.lua), the trains and cloths (cl_townobj.lua) and the figures' shadows
-- (cl_townshadow.lua) and KH2's glow (cl_townglow.lua) come and go with it; in plain colours there are none.
-- No ground on this PC, or another one than the server's (Task 7): the map's plain floor, a sign before the middle, and the same once in the chat.
--   KH2Sora.TownDraw(pass, area)      "solid" in the entity's Draw, "alpha" in its DrawTranslucent. The first call begins to build
--   KH2Sora.TownSeen() -> cells, draws, lists, corners   of the last picture: groups seen, lists drawn, lists there, corners drawn
-- Several areas (cl_townload.lua: KH2Sora.TownMany = { shown = area, picture() -> o | nil }): this file builds and draws, that one says which:
--   KH2Sora.TownPicture.new(base, key) -> o | nil (its ground is not here yet) ; .step(o, ms) builds on: o.ready, or o.bad = it failed (new again: in plain colours) ;
--       .single() -> the one built here while one area stands | nil ; .flat(o) the ground in plain colours at once, o.flat ; .free(o) ; .given(key) nothing of it can be drawn ; .floor(hide) the map's own ; .drop(why) the single one's
-- Log: "TOWN picture key= lists= ..", "TOWN no pictures ..", "TOWN <n> pictures did not load ..", "TOWN floor hidden|not found", "TOWN picture off why="
-- What cannot be on the screen in a pass is left out, list by list (core/towncull.lua).
-- Debug: kh2sora_dbg_town_seen logs "TOWN seen cells= draws= of= corners= view=", view = what was known of the last pass: wide (list by list) | behind (whole groups behind the eye) | all
--        kh2sora_test_town_far (TEST ONLY) 1 = drawn from the map's middle, as before: far from it what lies on a wall flickers (near() below) ; 2 = as now, without the levels (OVER)
--        kh2sora_test_town_cull (TEST ONLY, to compare) 0 = as it should be, 1 = only whole groups behind the eye, 2 = nothing is left out
local Arena = include("kh2sora/core/arena.lua")
assert(Arena, "kh2sora: a core file of cl_town.lua did not load")

local NoBuild = include("kh2sora/core/nobuild.lua")
local Units = include("kh2sora/core/units.lua")
local ArenaData = include("kh2sora/core/arenadata.lua")
assert(NoBuild and Units and ArenaData, "kh2sora: a core file of cl_town.lua did not load")

local Cull, Lean = include("kh2sora/core/towncull.lua"), include("kh2sora/core/fxlean.lua")
assert(Cull and Lean, "kh2sora: a core file of cl_town.lua did not load")
local TownPack = include("kh2sora/core/townpack.lua")
assert(TownPack, "kh2sora: core/townpack.lua did not load")
local cvFar = CreateClientConVar("kh2sora_test_town_far", "0", false, false, "TEST ONLY: 1 = Twilight Town is drawn from the map's middle, as before: what lies on a wall flickers ; 2 = not that, but what lies in one plane with another piece is not drawn nearer", 0, 2)
local cvCull = CreateClientConVar("kh2sora_test_town_cull", "0", false, false, "TEST ONLY: what of Twilight Town is not drawn. 0 = all that cannot be on the screen, 1 = only whole groups behind the eye, 2 = nothing is left out", 0, 2)

local HOOK = "kh2sora_town"
local MAP = KH2Sora.Town.MAP -- the only map whose floor is ours to hide
local PLACE, TURN, CORNER = 32, 4096, 9 -- builder/gmod/towndata.py
local SLICE, MOST, PIECE = 4, 50, 400 -- building: ms a frame, or half of a long frame up to MOST; corners between two looks at the clock
local AWAY = 1 -- s: "Clean up everything" takes the ground away for a moment; its picture is kept that long
local FIND = 0.5 -- s between two looks for the map's floor
local PASS = { solid = "solid", cut = "solid", alpha = "alpha", add = "alpha" }
-- the ground's faces in plain colours, by their kind (builder/town/bake.py); ours, nothing of KH2
local PLAIN = { g = { 120, 150, 110 }, s = { 190, 170, 90 }, w = { 150, 140, 125 }, l = { 140, 125, 105 }, x = { 190, 90, 80 } }
local ONE = Vector(1, 1, 1)
local FULL = 255 / 128 -- a bright list's colours are KH2's own, 128 = the picture as it is (as cl_arena.lua)

local on = nil -- { key, lists = { { mat, mesh, cell, pass } }, cells = { { lo, hi, seen, boxes } }, meshes, mats, world, at, ready, .. }
local plain, given = {}, {} -- [key]: only plain colours in this game | nothing at all (they failed too)
local floor, sought, told = nil, 0, false
local awayAt = nil
local seenCells, seenDraws, seenOf, seenCorners = 0, 0, 0, 0
local tinted, stamp = {}, 0 -- [a material's name] = the brightness it has now: areas share materials, and one of them sets it for all ; + 1 with each change

local function log(...) KH2Sora.Log(...) end

-- ------------------------------------------------------------------ build and drop
local function showFloor()
	if IsValid(floor) then floor:SetNoDraw(false) end
	floor, sought = nil, 0
end

local function free(o)
	if KH2Sora.TownObjDrop then KH2Sora.TownObjDrop(o.moving) end
	for _, m in ipairs(o.meshes) do if m:IsValid() then m:Destroy() end end
end

local function drop(why)
	local o = on
	on, awayAt, seenCells, seenDraws, seenOf, seenCorners = nil, nil, 0, 0, 0, 0
	showFloor()
	hook.Remove("Think", HOOK)
	hook.Remove("OnScreenSizeChanged", HOOK)
	hook.Remove("ShutDown", HOOK)
	if KH2Sora.TownSkyOff then KH2Sora.TownSkyOff() end
	if KH2Sora.TownShadeOff then KH2Sora.TownShadeOff() end
	if KH2Sora.TownGlowOff then KH2Sora.TownGlowOff() end
	if KH2Sora.TownFxOff then KH2Sora.TownFxOff() end
	if KH2Sora.TownOrder then KH2Sora.TownOrder.off() end
	if not o then return end
	free(o)
	if o.flat then free(o.flat) end
	log("TOWN picture off why=%s", why)
end

local function flatMat()
	return CreateMaterial("kh2sora_town_flat", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$nocull"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 })
end

-- a list's own box, in the box of its group. Lists are never drawn in another order for it
local function cellOf(o, name)
	local c = o.byName[name]
	if not c then
		c = Cull.group()
		o.byName[name] = c
		o.cells[#o.cells + 1] = c
	end
	local box = Cull.box()
	Cull.add(c, box)
	return box
end
local grow = Cull.grow

-- u, v = the movement of its picture | nil; bright = true | nil
local function put(o, mat, corners, cell, pass, u, v, bright, l)
	local m = Mesh(mat)
	o.meshes[#o.meshes + 1] = m
	m:BuildFromTriangles(corners)
	o.lists[#o.lists + 1] = { mat = mat, mesh = m, cell = cell, pass = pass, alone = l and l.alone, far = l and l.far, edge = l and l.edge, both = l and l.both, over = l and l.over } -- (builder/town/seam.py, over.py)
	cell.n = #corners
	o.mats[mat] = bright and FULL or 1
	if u then o.moves[mat] = { u = u, v = v } end
	return o.lists[#o.lists]
end

-- a part of its table after the other: packed (data_static/kh2sora/town/<key>.dat, core/townpack.lua), or files in Lua as an older build has them
local function partsOf(t, rel, piece)
	if t.pack == nil then return function(i) return (KH2Sora.GenLoad:read(rel:gsub("%.lua$", "_" .. i .. ".lua"), { mine = true, once = true })) end end
	local b, at, why
	return function(i)
		if not at then
			if t.pack ~= 1 then error("its numbers are packed in another way (" .. tostring(t.pack) .. ")", 0) end
			b = file.Read("data_static/kh2sora/town/" .. t.key .. ".dat", "GAME") -- (about 0.2 MB)
			at, why = TownPack.open(b, t.key, t.sum, t.parts)
			if not at then error(why, 0) end
			piece("file") -- (the first look at a new file can take long: an antivirus)
		end
		local tris
		tris, why = TownPack.part(b, at, i, util.Decompress, KH2Sora.GenLoadCore.hash, function() piece("unpack") end)
		if not tris then error(why, 0) end
		return { v = t.v, key = t.key, sum = t.sum, part = i, tris = tris }
	end
end

local function pictures(o, piece)
	local rel = "kh2sora/gen/town_" .. o.key .. "_pic.lua"
	local t = KH2Sora.GenLoad:read(rel, { mine = true, once = true })
	piece("table")
	if not t then error("none in this build", 0) end
	if t.v ~= 1 or type(t.layers) ~= "table" or #t.layers == 0 then error("the table is of another version (" .. tostring(t.v) .. ")", 0) end
	if t.key ~= o.key then error("it is the picture of " .. tostring(t.key), 0) end
	local whole, why = KH2Sora.Town.whole(t, partsOf(t, rel, piece), function() piece("table") end)
	if not whole then error(why, 0) end
	if KH2Sora.TownSkyTake then KH2Sora.TownSkyTake(t, o.ground, o.at, piece, o.many and o) end
	if KH2Sora.TownShadeTake then KH2Sora.TownShadeTake(t, o.at, piece, o.many and o) end
	if KH2Sora.TownGlowTake then KH2Sora.TownGlowTake(t, o.at, piece, o.many and o) end
	if KH2Sora.TownFxTake then KH2Sora.TownFxTake(t, o.at, piece, o.many and o) end
	o.with = {} -- the areas it can be drawn together with
	for _, k in ipairs(type(t.with) == "table" and t.with or {}) do o.with[k] = true end
	local after = type(t.shade) == "table" and t.shade.after or nil
	local flat, lost, first = nil, {}, nil
	for i, l in ipairs(t.layers) do
		local pass, v = PASS[l.how], l.tris
		if not pass or type(v) ~= "table" or #v == 0 or #v % (3 * CORNER) ~= 0 then error("list " .. i .. " is broken", 0) end
		if l.u ~= nil or l.v ~= nil then
			local sum = type(l.u) == "number" and type(l.v) == "number" and l.u + l.v
			if not sum or sum ~= sum then error("list " .. i .. " is broken", 0) end
		end
		local long = l.film ~= nil and KH2Sora.Town.film(l.film) or nil
		if l.film ~= nil and not long then error("list " .. i .. " is broken", 0) end
		local mat = Material(l.mat)
		local own = not mat:IsError()
		piece(l.mat)
		if not own then
			if not lost[l.mat] then lost[l.mat], lost.n, first = true, (lost.n or 0) + 1, first or l.mat end
			flat = flat or flatMat()
			mat = pass == "solid" and flat or nil
		end
		if mat then
			local c, corners = cellOf(o, l.cell), {}
			for a = 1, #v, CORNER do
				local x, y, z, u, w = v[a] / PLACE, v[a + 1] / PLACE, v[a + 2] / PLACE, v[a + 3] / TURN, v[a + 4] / TURN
				local r, g, b, k = v[a + 5], v[a + 6], v[a + 7], v[a + 8]
				local all = x + y + z + u + w + r + g + b + k
				if all ~= all then error("list " .. i .. " is broken", 0) end
				grow(c, x, y, z)
				corners[#corners + 1] = { pos = Vector(x, y, z), u = u, v = w, color = Color(r, g, b, k) }
				if #corners % PIECE == 0 then piece("corners") end
			end
			local list = put(o, mat, corners, c, pass, own and l.u, l.v, own and l.bright, l)
			piece("mesh")
			if own and long then -- a picture with frames: the same mesh with one material after the other
				local frames = {}
				for k, f in ipairs(l.film) do
					local m = Material(f[1])
					piece(f[1])
					if m:IsError() then -- (the first stands still)
						if not lost[f[1]] then lost[f[1]], lost.n, first = true, (lost.n or 0) + 1, first or f[1] end
						frames = nil
						break
					end
					frames[k] = m
				end
				if frames then
					for _, m in ipairs(frames) do o.mats[m], o.moves[m] = o.mats[mat], o.moves[mat] end
					list.film, list.long, list.frames = l.film, long, frames
					o.films[#o.films + 1] = list
				end
			end
		end
		if i == after then o.shade = #o.lists end
		t.layers[i] = { how = l.how } -- (its numbers are not needed any more)
	end
	if KH2Sora.TownObjBuild then
		o.moving = KH2Sora.TownObjBuild(t.objects, o.at, piece, function(m) o.meshes[#o.meshes + 1] = m end)
		if o.moving then o.moving.key = o.key end
		for m, k in pairs(o.moving and o.moving.mats or {}) do o.mats[m] = k end
		for m, v in pairs(o.moving and o.moving.moves or {}) do o.moves[m] = v end
	end
	if lost.n then log("TOWN %d pictures did not load (the first: %s): plain colours there. Run Setup again", lost.n, first) end
end

local function faces(o)
	local corners, c = {}, cellOf(o, "ground")
	local body, gone = o.ground.body, KH2Sora.TownOpen and KH2Sora.TownPass.gone(o.ground, "body", KH2Sora.TownOpen(o.key))
	if gone then -- (the closing wall of a way that is open)
		body = {}
		for i, f in ipairs(o.ground.body) do if not gone[i] then body[#body + 1] = f end end
	end
	for _, f in ipairs(body) do
		local n = (#f - 1) / 3
		local function at(i) return f[i * 3 - 1], f[i * 3], f[i * 3 + 1] end
		-- a little shade by the way it looks, or a room of one colour has no edges
		local x1, y1, z1 = at(1)
		local x2, y2, z2 = at(2)
		local x3, y3, z3 = at(3)
		local ax, ay, az, bx, by, bz = x2 - x1, y2 - y1, z2 - z1, x3 - x1, y3 - y1, z3 - z1
		local nx, ny, nz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
		local long = math.max(math.sqrt(nx * nx + ny * ny + nz * nz), 1e-9)
		local p, s = PLAIN[f[1]] or PLAIN.w, 0.7 + (0.2 * nz + 0.1 * nx + 0.06 * ny) / long
		local col = Color(math.floor(p[1] * s), math.floor(p[2] * s), math.floor(p[3] * s), 255)
		for i = 2, n - 1 do
			for _, j in ipairs({ 1, i, i + 1 }) do
				local x, y, z = at(j)
				grow(c, x, y, z)
				corners[#corners + 1] = { pos = Vector(x, y, z), u = 0, v = 0, color = col }
			end
		end
	end
	put(o, flatMat(), corners, c, "solid")
end

local function finish(o)
	Cull.finish(o.cells)
	o.world = Matrix()
	o.world:SetTranslation(Vector(o.at[1], o.at[2], o.at[3]))
	o.names = {}
	for m in pairs(o.mats) do
		o.names[m] = m:GetName()
		tinted[o.names[m]] = nil -- (the engine may have read it anew since)
	end
	stamp = stamp + 1
	o.byName, o.ground, o.ready = nil, nil, true
end
local function build(o, piece)
	if plain[o.key] then faces(o) else pictures(o, piece) end
	finish(o)
end

-- the pictures failed: plain colours; those too: nothing more in this game
local function fail(o, why, advice)
	local key = o.key
	if plain[key] then
		given[key] = true
		log("TOWN plain colours of %s: %s: the map's floor is shown", key, tostring(why))
	else
		plain[key] = true
		log("TOWN no pictures key=%s: %s: the ground is shown in plain colours%s", key, tostring(why), advice or "")
	end
	if o.many then o.bad = true else drop("error") end
end

local function step(o, most) -- the next pieces of it
	local t0, t = SysTime(), 0
	most = most or math.max(SLICE, math.min(MOST, RealFrameTime() * 500))
	repeat
		local was = t
		local ok, name = coroutine.resume(o.co, o, coroutine.yield)
		if not ok then return fail(o, name, ". Run Setup again") end
		t = (SysTime() - t0) * 1000
		if t - was > o.worst then o.worst, o.what = t - was, name or "end" end
	until o.ready or t > most or name == "table" -- (a file of the table is a frame of its own)
	o.sum, o.frames = o.sum + t, o.frames + 1
	if o.ready then
		if KH2Sora.TownSkyOn and not o.many then KH2Sora.TownSkyOn() end
		if KH2Sora.TownShadeOn and not o.many then KH2Sora.TownShadeOn() end
		if KH2Sora.TownGlowOn and not o.many then KH2Sora.TownGlowOn() end
		if KH2Sora.TownFxOn and not o.many then KH2Sora.TownFxOn() end
		log("TOWN picture key=%s lists=%d cells=%d%s ms=%.1f in %d frames, worst=%.1f (%s)", o.key, #o.lists, #o.cells, plain[o.key] and " plain" or "", o.sum, o.frames, o.worst, o.what)
	end
end

-- ------------------------------------------------------------------ when
-- the map has one brush entity, its plain floor (map/README.md), so that is the engine's model *1; a client is not told the names of the map's entities
local function hideFloor()
	if IsValid(floor) then
		if not floor:GetNoDraw() then floor:SetNoDraw(true) end
		return
	end
	if RealTime() < sought then return end
	sought = RealTime() + FIND
	if game.GetMap() ~= MAP then return end
	for _, e in ipairs(ents.GetAll()) do
		if e:GetModel() == "*1" then
			floor = e
			e:SetNoDraw(true)
			if told ~= "hidden" then log("TOWN floor hidden class=%s", e:GetClass()) end
			told = "hidden"
			return
		end
	end
	if not told then
		told = "missing"
		log("TOWN floor not found")
	end
end

local function think()
	local _, key = KH2Sora.TownArea()
	if key ~= on.key then
		if key then return drop("another day") end
		showFloor()
		awayAt = awayAt or RealTime()
		if RealTime() - awayAt > AWAY then drop("the area is gone") end
		return
	end
	awayAt = nil
	if on.flat and on.flat.bad then return drop("error") end
	if not on.ready then step(on) end
	if not on then return end
	if on.ready and on.flat then -- (cl_townload.lua had plain colours shown: it took too long)
		free(on.flat)
		on.flat = nil
	end
	if on.ready or on.flat then hideFloor() end
end

local function new(base, key, many)
	local ground = KH2Sora.TownTable(key)
	if not ground then return nil end -- not there yet, or not in this build: then there is no ground here either
	local o = { key = key, at = { base.x, base.y, base.z }, ground = ground, lists = {}, cells = {}, byName = {}, meshes = {}, mats = {}, moves = {}, films = {}, worst = 0, sum = 0, frames = 0, what = "-", many = many }
	o.co = coroutine.create(build)
	return o
end

local function start(base, key) -- base = where its middle stands (the test command puts it high over another map's ground)
	on = new(base, key)
	if not on then return end
	hook.Add("Think", HOOK, think)
	hook.Add("OnScreenSizeChanged", HOOK, function() drop("screen") end) -- the meshes are gone then: the next picture builds them again
	hook.Add("ShutDown", HOOK, function() drop("shutdown") end)
end

KH2Sora.TownPicture = {
	new = function(base, key) return not given[key] and new(base, key, true) or nil end,
	step = step,
	given = function(key) return given[key] == true end,
	drop = function(why) if on then drop(why) end end,
	single = function() return on end,
	free = function(o)
		free(o)
		if o.flat then free(o.flat) end
		if o.sky and KH2Sora.TownSkyFree then KH2Sora.TownSkyFree(o.sky) end
		if o.shadow and KH2Sora.TownShadeFree then KH2Sora.TownShadeFree(o.shadow) end
		if o.glow and KH2Sora.TownGlowFree then KH2Sora.TownGlowFree(o.glow) end
		if o.fx and KH2Sora.TownFxFree then KH2Sora.TownFxFree(o.fx) end
		o.sky, o.shadow, o.glow, o.fx, o.flat, o.meshes = nil, nil, nil, nil, nil, {}
	end,
	flat = function(o)
		local f = new(Vector(o.at[1], o.at[2], o.at[3]), o.key, true)
		if not f then return end
		faces(f)
		finish(f)
		o.flat = f
	end,
	floor = function(hide) if hide then hideFloor() else showFloor() end end,
}

-- ------------------------------------------------------------------ drawing
-- a Limit, a Drive and a boss's storm make the map darker before the first entity is drawn (cl_limit.lua), and this is the map
local GREY = Vector(1, 1, 1)
local function tint(o)
	local r, g, b
	if KH2Sora.MapDim then r, g, b = KH2Sora.MapDim() end
	r, g, b = r or 1, g or 1, b or 1
	if o.stamp == stamp and o.r == r and o.g == g and o.b == b then return end
	o.r, o.g, o.b = r, g, b
	local new = false
	for m, k in pairs(o.mats) do
		local name = o.names[m]
		local t = tinted[name]
		if not t or t[1] ~= r or t[2] ~= g or t[3] ~= b then
			if not t then t = {} tinted[name] = t end
			t[1], t[2], t[3], new = r, g, b, true
			GREY.x, GREY.y, GREY.z = Arena.gain(r * k), Arena.gain(g * k), Arena.gain(b * k)
			m:SetVector("$color2", GREY)
		end
	end
	if new then stamp = stamp + 1 end
	o.stamp = stamp
end

-- water, screens, lights: their pictures, and those with frames, go on by the server's clock, as the sky's (KH2: since one came into the area)
local SHIFT, shift = Vector(0, 0, 0), nil
local function flow(o)
	local now = CurTime()
	for _, l in ipairs(o.films) do l.mat = l.frames[KH2Sora.Town.frame(l.film, l.long, now * 60)] end
	if o.flowed == now or next(o.moves) == nil then return end
	o.flowed, shift = now, shift or Matrix()
	for m, v in pairs(o.moves) do
		SHIFT.x, SHIFT.y = ArenaData.shift(v, now * 60)
		shift:SetTranslation(SHIFT)
		m:SetMatrix("$basetexturetransform", shift)
	end
end

-- the view of this pass, worked out anew when a picture begins (its solid pass) and whenever anything of it is another one, its angle too (another addon may draw a
-- narrower one from the same place between a picture's two passes: so each pass asks the engine). serial: another number = another view
local V, AT = { serial = 0 }, Vector(0, 0, 0)
local function onScreen(x, y, z)
	AT.x, AT.y, AT.z = x, y, z
	local s = AT:ToScreen()
	return s.x, s.y
end
local function sides(h, v, e, a, target) -- h, v = what the engine says (Cull.sides)
	if not h or h == "all" then return h end
	local f, r, u = a:Forward(), a:Right(), a:Up()
	if not target then -- the screen itself can be measured: should it be the wider one, it counts (core/fxlean.lua; nil: it does not say)
		local W = Lean.view(e, f, r, u, onScreen, ScrW())
		if W then h, v = math.max(h, W.h), math.max(v, W.v) end
	end
	return h, v, f, r, u
end
local function place(e, a) return V.a and V.x == e.x and V.y == e.y and V.z == e.z and V.p == a.p and V.w == a.y and V.q == a.r end
local function view(pass, e, how)
	if how ~= 0 or not render.GetViewSetup then
		V.a, V.h, V.serial, V.setup = false, how == 2 and "all" or nil, V.serial + 1, nil
		return
	end
	local a, target, frame = EyeAngles(), render.GetRenderTarget(), FrameNumber()
	V.setup = render.GetViewSetup(true)
	local still, across, up = place(e, a), Cull.sides(V.setup, e, a)
	if still and pass ~= "solid" and V.frame == frame and V.target == target and V.across == across and V.up == up then return end
	local h, v, f, r, u = sides(across, up, e, a, target)
	V.across, V.up = across, up
	if not (still and V.h == h and V.v == v) then V.serial = V.serial + 1 end
	V.a, V.frame, V.target, V.h, V.v, V.f, V.r, V.u, V.x, V.y, V.z, V.p, V.w, V.q = true, frame, target, h, v, f, r, u, e.x, e.y, e.z, a.p, a.y, a.r
end
local function look(o, pass)
	local e, at = EyePos(), o.at
	view(pass, e, cvCull:GetInt())
	if o.looked == V.serial then return o.cellsSeen end
	local x, y, z = e.x - at[1], e.y - at[2], e.z - at[3]
	if V.h == "all" then o.cellsSeen = Cull.all(o.cells) elseif V.h then o.cellsSeen = Cull.mark(o.cells, V.h, V.v, x, y, z, V.f, V.r, V.u) else o.cellsSeen = Cull.behind(o.cells, x, y, z, EyeVector()) end
	o.looked = V.serial
	return o.cellsSeen
end

-- the sign: 3 m before the middle (which side is its front: ours), as high as his eyes, turned to him
local SIGN, FONT, SIZE, SCALE = Vector(Units.khcm_to_u(300), 0, 72), "kh2sora_town_sign", 96, 0.2
local font = false
local function sign(base, key)
	local t, why = KH2Sora.TownTable(key)
	if t or why == "pending" or not KH2Sora.TownPlain(LocalPlayer()) then return end
	if not font then
		font = true
		surface.CreateFont(FONT, { font = "Verdana", size = SIZE, weight = 700, extended = true })
		log("BUILD own=town why=%s", why)
		if KH2Sora.TellOnce then KH2Sora.TellOnce("town", NoBuild.town_chat(why)) end
	end
	cam.Start3D2D(base + SIGN, Angle(0, EyeAngles().y - 90, 90), SCALE)
	local ok, err = pcall(draw.SimpleTextOutlined, NoBuild.TOWN, FONT, 0, 0, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 4, Color(8, 16, 48, 220))
	cam.End3D2D()
	if not ok then error(err, 0) end
end

-- The corners' places go to the card as 32-bit numbers of the MAP: 14,000 u from its middle they are 0.001 u apart, and the depth is worked out from the small difference of two sums of such
-- numbers. So what lies 0.3 u before a wall (KH2's own distance: posters, drawings, windows) was behind it in one picture and before it in the next, all of it at once. KH2 reckons each area
-- from its own middle, and so does this: the same view, moved by the area's place, and nothing to add to the corners. As the sky does it (cl_townsky.lua). Measured: our notes
local NOWHERE, FROM, foggy = nil, Vector(0, 0, 0), false
local function near(at) -- -> true: the view is moved, cam.End3D ends it. Only for the screen's own picture, seen as people see
	if cvFar:GetInt() == 1 or not render.GetViewSetup or render.GetRenderTarget() then return false end
	local s, e = V.setup or render.GetViewSetup(true), EyePos() -- (look() has just asked)
	if type(s) ~= "table" or s.ortho or s.offcenter then return false end
	FROM.x, FROM.y, FROM.z = e.x - at[1], e.y - at[2], e.z - at[3]
	foggy = render.GetFogMode() ~= MATERIAL_FOG_NONE -- (asked first: another view may put it away)
	cam.Start3D(FROM, EyeAngles()) -- (all else as this pass has it)
	return true
end
local function fogAgain()
	if foggy and KH2Sora.TownHazeAgain then KH2Sora.TownHazeAgain() end
end

local pushed, moved = false, false
local function home() -- back in the pass's own view
	if not moved then return end
	moved = false
	cam.End3D()
	fogAgain()
end
-- Two pieces in one plane, one over the other (a sign on its wall): the depth cannot tell which is in front. The build marks the one that is to be seen, and it is drawn OVER of its distance
-- nearer, each corner along the line from the eye: on the screen nothing moves (builder/town/over.py). Three levels at most; the lamps' glow stands nearer still (cl_townglow.lua CLOSER)
local OVER = 0.0005
local above, done, SHIFT, SIZE = {}, {}, Vector(0, 0, 0), Vector(1, 1, 1) -- done[n] = level n is reckoned for this pass of this area
local function lifted(o, n) -- -> the matrix of level n, for this eye
	if done[n] then return above[n] end
	local m, e, s = above[n] or Matrix(), EyePos(), 1 - OVER * n
	above[n] = m
	local x, y, z = o.at[1], o.at[2], o.at[3]
	SHIFT.x, SHIFT.y, SHIFT.z = (e.x - x) * (1 - s), (e.y - y) * (1 - s), (e.z - z) * (1 - s)
	if not moved then SHIFT.x, SHIFT.y, SHIFT.z = SHIFT.x + x, SHIFT.y + y, SHIFT.z + z end
	SIZE.x, SIZE.y, SIZE.z = s, s, s
	m:SetTranslation(SHIFT)
	m:SetScale(SIZE)
	done[n] = true
	return m
end
-- other = the key of the area that is drawn too (cl_townload.lua) | nil ; second: this is that one, he is not in it ; within: he is in the passage
local function paint(o, pass, other, second, within)
	local n = look(o, pass)
	if pass == "solid" and not second then
		seenDraws, seenOf, seenCorners = 0, 0, 0
		if KH2Sora.TownGlowTown then KH2Sora.TownGlowTown() end
	end
	seenCells = n
	if pass == "solid" then seenOf = seenOf + #o.lists end
	tint(o)
	flow(o)
	moved = near(o.at)
	if moved then
		if not NOWHERE then
			NOWHERE = Matrix()
			NOWHERE:SetTranslation(Vector(0, 0, 0))
		end
		fogAgain()
	end
	local flat = moved and NOWHERE or o.world
	cam.PushModelMatrix(flat)
	pushed = true
	local last, level, before = nil, 0, cvFar:GetInt() ~= 0
	for k in pairs(done) do done[k] = nil end
	local function to(n) -- the matrix of this level
		local m = n > 0 and lifted(o, n) or flat -- (first: an error in it leaves the old one, which is popped once)
		level = n
		cam.PopModelMatrix()
		cam.PushModelMatrix(m)
	end
	local shade = pass == "alpha" and not second and KH2Sora.TownShadeLay and o.shade -- the figures' shadows come after this list: the patches on the street are under them
	for i, l in ipairs(o.lists) do
		if l.pass == pass and l.cell.seen and (not l.both or l.both == other) and (not other or l.alone ~= other and not (l.far == other and (second or within)) and not (l.edge == other and second and not within)) then
			local up = not before and l.over or 0
			if up ~= level then to(up) end
			if l.mat ~= last then
				last = l.mat
				render.SetMaterial(last)
			end
			l.mesh:Draw()
			seenDraws, seenCorners = seenDraws + 1, seenCorners + l.cell.n
		end
		if i == shade then
			if level ~= 0 then to(0) end
			KH2Sora.TownShadeLay()
			last = nil
		end
	end
	pushed = false
	cam.PopModelMatrix()
	if o.moving then KH2Sora.TownObjDraw(o.moving, pass, moved) end -- (after the area's own lists, as KH2; matrices of its own; an error in there costs only them)
	home()
	if pass ~= "alpha" then return end
	if KH2Sora.TownOrder then KH2Sora.TownOrder.haze() elseif KH2Sora.TownHazeOver then KH2Sora.TownHazeOver() end -- (last: it lies on all of it, and on the engine's see-through things)
end

function KH2Sora.TownDraw(pass, n)
	local many, o = KH2Sora.TownMany, on
	local other, second, within = nil, false, false
	if many then
		o, other, second, within = many.picture(n)
		if o == false then return end
	elseif n and n ~= KH2Sora.Town.HOME then return end
	local _, key, base = KH2Sora.TownArea(n)
	if not key then return end
	if many and not o then
		if pass == "alpha" and n == KH2Sora.Town.HOME and not (KH2Sora.ArenaCovers and KH2Sora.ArenaCovers()) then sign(base, key) end
		return
	elseif not o then
		if not given[key] then start(base, key) end
		if KH2Sora.TownDusk and (on or select(2, KH2Sora.TownTable(key)) == "pending") then KH2Sora.TownDusk() end
		if not on and pass == "alpha" and not (KH2Sora.ArenaCovers and KH2Sora.ArenaCovers()) then sign(base, key) end
		return
	end
	if not o.ready and not many and o.flat then o = o.flat end
	if not o.ready or o.key ~= key then return end
	if KH2Sora.TownArenaHere and KH2Sora.TownArenaHere() then return end -- (high over it, in the hidden arena: cl_townarena.lua)
	if KH2Sora.ArenaCovers and KH2Sora.ArenaCovers() then return end -- (a boss fight's glass wipes all of it: cl_arena.lua)
	local tone = render.GetToneMappingScaleLinear()
	render.SetToneMappingScaleLinear(ONE) -- KH2's painted light, not the map's exposure (as cl_arena.lua)
	local ok, err = pcall(paint, o, pass, other, second, within)
	if pushed then
		pushed = false
		cam.PopModelMatrix()
	end
	home()
	render.SetToneMappingScaleLinear(tone)
	if not ok then fail(o, "error: " .. tostring(err)) end
end

function KH2Sora.TownSeen() return seenCells, seenDraws, seenOf, seenCorners end
concommand.Add("kh2sora_dbg_town_seen", function() log("TOWN seen cells=%d draws=%d of=%d corners=%d view=%s", seenCells, seenDraws, seenOf, seenCorners, V.h == "all" and "all" or V.h and "wide" or "behind") end)
