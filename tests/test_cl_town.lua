-- cl_town.lua (Twilight Town plan, Task 6) under small GMod stubs: what is drawn, in which order, built over how many frames, and that every end gives
-- the map back. The room is made up. What Task 5 has (TownArea, TownTable) is stubbed here by the names of its Interfaces block.
--   KH2SORA_TOWN_PIC=<addon>/lua/kh2sora/gen/town_<key>_pic.lua   also loads a player's own table (never in git); without it that test says SKIP
--     (a packed build: tools/town/unpack.py makes such a folder of it, this one and the others below)
local check = require("lib.check")
local K, hooks, logs, now, clock = {}, {}, {}, 0, 0
local V = {}
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
_G.Angle, _G.Color = function() return {} end, function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.Matrix = function() return { scale = 1, SetTranslation = function(s, v) s.at = Vector(v.x, v.y, v.z) end, SetScale = function(s, v) if K.scaleFails then error("no scale") end K.scaled = (K.scaled or 0) + 1 s.scale = v.x end } end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end, Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end }
_G.CurTime, _G.RealTime, _G.SysTime = function() return now end, function() return now end, function() return clock end
local frameMs = 7
_G.RealFrameTime = function() return frameMs / 1000 end
local eye, ahead = Vector(0, 0, 64), Vector(1, 0, 0)
_G.EyePos, _G.EyeVector = function() return eye end, function() return ahead end
_G.concommand = { Add = function() end }
local cvars = {}
_G.CreateClientConVar = function(n, d) cvars[n] = tonumber(d) return { GetInt = function() return cvars[n] end } end

local badMat, mats = {}, {}
local function newMat(name)
	return { name = name, GetName = function(s) return s.name end, IsError = function() return badMat[name] == true end, SetVector = function(s, k, v) s[k] = v.x end,
		SetMatrix = function(s, k, m) s[k] = { m.at.x, m.at.y } end }
end
_G.Material = function(name) mats[name] = mats[name] or newMat(name) return mats[name] end
_G.CreateMaterial = function(name) mats[name] = mats[name] or newMat(name) return mats[name] end
local alive, made, meshMs, drawn, using, failDraw = 0, 0, 0, {}, nil, false
_G.Mesh = function(mat)
	alive, made = alive + 1, made + 1
	local m = { mat = mat, ok = true }
	function m:BuildFromTriangles(t) assert(#t > 0 and #t % 3 == 0 and #t <= 65535, "corners") self.t = t clock = clock + meshMs / 1000 end
	function m:IsValid() return self.ok end
	function m:Destroy() assert(self.ok, "destroyed twice") self.ok = false alive = alive - 1 end
	function m:Draw()
		if failDraw then error("the card") end
		assert(self.ok, "a destroyed mesh is drawn")
		assert(using, "no material")
		drawn[#drawn + 1] = { mat = using.name, first = self.t[1], tint = using["$color2"], shift = using["$basetexturetransform"], t = self.t }
	end
	return m
end
_G.MATERIAL_FOG_NONE = 0
local pushed, tone = 0, 0.5
local toneAtDraw = nil
_G.cam = { PushModelMatrix = function(m) pushed = pushed + 1 K.pushedAt, K.pushedScale = m.at, m.scale end, PopModelMatrix = function() pushed = pushed - 1 end, Start3D = function() end, End3D = function() end }
_G.render = { SetMaterial = function(m) using = m end, GetToneMappingScaleLinear = function() return tone end,
	GetFogMode = function() return MATERIAL_FOG_NONE end,
	SetToneMappingScaleLinear = function(v) if type(v) == "table" then toneAtDraw = v.x else toneAtDraw = nil end end }
local map, world = "gm_twilight_town", {}
_G.game = { GetMap = function() return map end }
_G.ents = { GetAll = function() return world end }
local function brush()
	local e = { hid = false }
	function e:GetModel() return "*1" end
	function e:GetClass() return "class C_FuncBrush" end
	function e:GetNoDraw() return self.hid end
	function e:SetNoDraw(b) self.hid = b end
	return e
end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end

local U = 32 -- a corner's place is in 1/32 u
local function wall(x, y, r) -- one upright triangle 100 u high at x, y
	return { x * U, y * U, 0, 0, 0, r or 255, 255, 255, 255, x * U, (y + 100) * U, 0, 4096, 0, r or 255, 255, 255, 255, x * U, y * U, 100 * U, 0, 4096, r or 255, 255, 255, 255 }
end
local function picture()
	return { v = 1, key = "aa", sky = {}, layers = {
		{ cell = "q1", mat = "m/front", how = "solid", order = 1, tris = wall(500, 0, 128) },
		{ cell = "7", mat = "m/behind", how = "cut", order = 2, tris = wall(-500, 0) },
		{ cell = "q1", mat = "m/glass", how = "alpha", order = 3, tris = wall(400, 0) },
		{ cell = "7", mat = "m/smoke", how = "alpha", order = 4, tris = wall(-400, 0) },
		{ cell = "far", mat = "m/shine", how = "add", order = 5, tris = wall(900, 0) },
		{ cell = "q1", mat = "m/glass", how = "alpha", order = 6, tris = wall(300, 0) },
	} }
end
local GROUND = { v = 1, body = { { "g", -50, -50, 0, 50, -50, 0, 50, 50, 0, -50, 50, 0 }, { "w", 50, 0, 0, 50, 10, 0, 50, 10, 40 }, { "?", 0, 0, 0, 9, 0, 0, 0, 9, 0 } } }
local pics, reads = {}, 0
local area, key, ground, base = nil, nil, nil, nil
_G.KH2Sora = { Town = require("kh2sora.core.town"), GenLoadCore = require("kh2sora.core.genload"), Log = function(f, ...) logs[#logs + 1] = f:format(...) end,
	TownArea = function() if key then return area, key, base end end, TownTable = function() return ground end,
	GenLoad = { read = function(_, rel, o)
		reads = reads + 1
		check.eq(o.mine and o.once, true, "each player's own picture, and it is not kept")
		local t = pics[rel]
		return t and t() or nil, t and "mine" or "missing"
	end } }
local path = "addon/kh2sora/lua/kh2sora/cl_town.lua"
local function fresh() -- a new map: the file is loaded again
	for k in pairs(hooks) do hooks[k] = nil end
	for k in pairs(mats) do mats[k] = nil end
	logs, reads, made, alive, drawn, failDraw, badMat, clock, meshMs, frameMs = {}, 0, 0, 0, {}, false, {}, 0, 0, 7
	area, key, ground, map = { id = "sandlot", at = { 0, 0, 0 } }, "aa", GROUND, "gm_twilight_town" -- (where it stands is TownArea's third answer, not the row's place)
	base = Vector(10, 20, 30)
	pics = { ["kh2sora/gen/town_aa_pic.lua"] = picture }
	eye, ahead, world, now = Vector(0, 0, 64), Vector(1, 0, 0), { brush() }, now + 100
	KH2Sora.MapDim = nil
	dofile(path)
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function draw(pass) drawn = {} KH2Sora.TownDraw(pass) check.eq(pushed, 0, "no matrix is left") return drawn end
local function frame() now = now + 0.016 if hooks["Think/kh2sora_town"] then hooks["Think/kh2sora_town"]() end end
local function run(most) for i = 1, most or 200 do draw("solid") frame() if #draw("solid") > 0 then return i end end end
local function names(list) local t = {} for i, d in ipairs(list) do t[i] = d.mat end return table.concat(t, " ") end
local function said(what) local n = 0 for _, l in ipairs(logs) do if l:find(what, 1, true) then n = n + 1 end end return n end

check.run("another map, or the switch 0: no hook, no file, no mesh", function()
	fresh()
	key = nil
	check.eq(count(hooks), 0, "hooks after loading")
	draw("solid") draw("alpha")
	check.eq(count(hooks) + reads + made + #logs, 0)
	check.eq(world[1].hid, false)
end)

check.run("solid first, then the see-through ones, all in the table's order", function()
	fresh()
	run()
	ahead = Vector(0, 1, 0) -- nothing lies behind: all of it
	eye = Vector(0, -500, 64)
	check.eq(names(draw("solid")), "m/front m/behind")
	check.eq(names(draw("alpha")), "m/glass m/smoke m/shine m/glass")
	local c, d = KH2Sora.TownSeen()
	check.eq(c, 3, "cells") check.eq(d, 6, "draws")
	check.eq(K.pushedAt.x .. " " .. K.pushedAt.y .. " " .. K.pushedAt.z, "10 20 30", "the area's own place")
end)

check.run("the figures' shadows: after the patches on the street, before all other see-through things", function()
	fresh()
	local got = {}
	KH2Sora.TownShadeTake = function(t, at) got[#got + 1] = "take " .. at[1] end KH2Sora.TownShadeOn = function() got[#got + 1] = "on" end KH2Sora.TownShadeOff = function() got[#got + 1] = "off" end
	KH2Sora.TownShadeLay = function() check.eq(pushed, 1, "in the town's own place") drawn[#drawn + 1] = { mat = "SHADOWS" } using = nil end
	for after, want in pairs({ [2] = "SHADOWS m/glass m/smoke m/shine m/glass", [3] = "m/glass SHADOWS m/smoke m/shine m/glass", [4] = "m/glass m/smoke SHADOWS m/shine m/glass", [6] = "m/glass m/smoke m/shine m/glass SHADOWS" }) do
		got = {}
		pics["kh2sora/gen/town_aa_pic.lua"] = function() local t = picture() t.shade = { after = after } return t end
		run() ahead, eye = Vector(0, 1, 0), Vector(0, -500, 64)
		check.eq(names(draw("solid")), "m/front m/behind") check.eq(names(draw("alpha")), want)
		eye, ahead = Vector(0, 0, 64), Vector(1, 0, 0) if after == 4 then check.eq(names(draw("alpha")), "m/glass SHADOWS m/shine m/glass", "that list lies behind the eye") end
		key = nil for _ = 1, 100 do frame() end key = "aa"
		check.eq(got[1] .. " " .. got[2] .. " " .. got[#got], "take 10 on off")
	end
	pics["kh2sora/gen/town_aa_pic.lua"] = picture run() check.eq(names(draw("alpha")):find("SHADOWS"), nil, "an older build")
	KH2Sora.TownShadeTake, KH2Sora.TownShadeOn, KH2Sora.TownShadeOff, KH2Sora.TownShadeLay = nil, nil, nil, nil
end)
check.run("a boss fight's glass covers the whole picture: nothing is drawn for it, and it is there again after", function()
	fresh()
	local covers = true
	KH2Sora.ArenaCovers = function() return covers end
	check.eq(run() ~= nil, false); check.eq(made, 6, "it is built all the same")
	check.eq(#draw("solid") + #draw("alpha"), 0)
	covers = false
	check.eq(#draw("solid") > 0 and #draw("alpha") > 0, true, "the glass still fades in, or another picture (a mirror)")
	KH2Sora.ArenaCovers = nil
	check.eq(#draw("solid") > 0, true)
end)

check.run("corners: 1/32 u, 1/4096 round, the painted light as it is", function()
	fresh()
	run()
	local t = draw("solid")[1].t
	check.eq(t[1].pos.x, 500) check.eq(t[3].pos.z, 100) check.eq(t[2].u, 1) check.eq(t[3].v, 1)
	check.eq(t[1].color.r, 128) check.eq(t[1].color.a, 255)
end)

check.run("cells behind the eye are not drawn, the one he stands in always", function()
	fresh()
	run()
	check.eq(names(draw("solid")), "m/front")
	check.eq(names(draw("alpha")), "m/glass m/shine m/glass")
	local c, d = KH2Sora.TownSeen()
	check.eq(c, 2) check.eq(d, 4)
	ahead = Vector(-1, 0, 0)
	check.eq(names(draw("solid")), "m/behind")
	eye = Vector(10 + 450, 20 + 50, 60) -- in the box of q1 (the area stands at 10, 20, 30), looking away from what is in it
	check.eq(names(draw("solid")), "m/front m/behind")
	eye, ahead = Vector(10 + 510, 20, 64), Vector(-0.6, 0.8, 0) -- just outside of it, one corner still ahead
	check.eq(names(draw("solid")), "m/front m/behind")
end)

-- KH2Sora.TownDraw asks the engine for the view of each pass (core/towncull.lua)
local view, asked, target, frameNo, wide = nil, 0, nil, 0, nil
local function look(yaw, more) -- from the area's middle
	local y = math.rad(yaw)
	eye, ahead, view = Vector(10, 20, 64), Vector(math.cos(y), math.sin(y), 0), { fov = 90, aspect = 16 / 9, width = 1920, height = 1080 }
	view.origin, view.angles = eye, { p = 0, y = yaw, r = 0 }
	_G.EyeAngles = function() return { p = 0, y = yaw, r = 0, Forward = function() return ahead end, Right = function() return Vector(math.sin(y), -math.cos(y), 0) end, Up = function() return Vector(0, 0, 1) end } end
	for k, v in pairs(more or {}) do view[k] = v end
	frameNo = frameNo + 1
end
local function engine(on)
	render.GetViewSetup = on and function(which) asked = asked + 1 check.eq(which, true, "of the pass that is drawn, not the player's own") return view end or nil
	render.GetRenderTarget, _G.FrameNumber, _G.ScrW, asked, target, wide = function() return target end, function() return frameNo end, function() return 1920 end, 0, nil, nil
	V.ToScreen = on and function(p) -- the screen itself, wide = its own angle
		local x, y, z = p.x - eye.x, p.y - eye.y, p.z - eye.z
		local r, d = EyeAngles().Right(), x * ahead.x + y * ahead.y
		local k = 960 / math.tan(math.rad((wide or view.fov) / 2))
		return { x = 960 + k * (x * r.x + y * r.y) / d, y = 540 - k * z / d }
	end or nil
end
local function around() -- a ring of eight walls in one group, 1000 u away, and one see-through list at each
	local t = { v = 1, key = "aa", sky = {}, layers = {} }
	for _, how in ipairs({ "solid", "alpha" }) do
		for i = 0, 7 do
			local a = math.rad(i * 45)
			t.layers[#t.layers + 1] = { cell = "7", mat = how:sub(1, 1) .. i * 45, how = how, order = #t.layers, tris = wall(math.floor(1000 * math.cos(a)), math.floor(1000 * math.sin(a)) - 50) }
		end
	end
	return t
end
local function ring() fresh() pics["kh2sora/gen/town_aa_pic.lua"] = around run() engine(true) end

check.run("list by list: what lies beside the view stays out, the order stays, each pass asks for its angle", function()
	ring() look(0)
	check.eq(names(draw("solid")), "s0 s45 s315") check.eq(names(draw("alpha")), "a0 a45 a315") check.eq(asked, 2, "once a pass")
	local c, d, n, k = KH2Sora.TownSeen()
	check.eq(c .. " " .. d .. " " .. n .. " " .. k, "1 6 16 18", "groups, lists drawn, lists there, corners drawn")
	look(180) check.eq(names(draw("solid")), "s135 s180 s225")
	look(0, { fov = 20 }) check.eq(names(draw("solid")), "s0", "zoom") look(0) check.eq(names(draw("solid")), "s0 s45 s315")
	engine(false)
end)
check.run("each pass has its own view: a camera's picture, then the screen's in the same frame", function()
	ring() look(90) target = "camera"
	check.eq(names(draw("solid")), "s45 s90 s135")
	local was = frameNo
	look(0) frameNo, target = was, nil
	check.eq(names(draw("alpha")), "a0 a45 a315", "not the camera's") check.eq(names(draw("solid")), "s0 s45 s315")
	target = "scope" view.fov = 20 -- from the same place in the same frame
	check.eq(names(draw("solid")), "s0") check.eq(names(draw("alpha")), "a0") target, view.fov = nil, 90
	check.eq(names(draw("alpha")), "a0 a45 a315")
	-- another addon draws a narrower view between the two passes: same place, same way, same frame, same target
	look(0) check.eq(names(draw("solid")), "s0 s45 s315") view.fov = 20 check.eq(names(draw("solid")), "s0") check.eq(names(draw("alpha")), "a0") view.fov = 90
	check.eq(names(draw("alpha")), "a0 a45 a315", "the angle of the view counts too")
	engine(false)
end)
check.run("a pass the engine tells nothing of: whole groups, as before ; without a point he looks from: all of it", function()
	ring() look(0, { origin = Vector(0, 0, 0) })
	check.eq(#draw("solid"), 8) look(0, { ortho = { left = -1 } }) check.eq(#draw("solid"), 8)
	view = nil check.eq(#draw("solid"), 8)
	engine(false)
end)
check.run("the screen itself says it is wider than the setup: the wider one counts", function()
	ring() look(0, { fov = 20 }) wide = 90
	check.eq(names(draw("solid")), "s0 s45 s315")
	target = "camera" check.eq(names(draw("solid")), "s0", "pixels of another picture are not asked")
	engine(false)
end)
check.run("kh2sora_test_town_cull: 1 = whole groups behind the eye as before, 2 = nothing is left out", function()
	ring() look(0)
	cvars.kh2sora_test_town_cull = 2 check.eq(#draw("solid"), 8) check.eq(#draw("alpha"), 8)
	cvars.kh2sora_test_town_cull = 1 check.eq(#draw("solid"), 8, "one group, partly ahead")
	cvars.kh2sora_test_town_cull = 0 check.eq(#draw("solid"), 3) check.eq(#draw("alpha"), 3)
	engine(false)
end)
check.run("plain colours have a box too", function()
	fresh() pics = {} run() engine(true) look(0)
	eye = Vector(-500, 20, 64) view.origin = eye check.eq(#draw("solid"), 1)
	look(180) eye = Vector(-500, 20, 64) view.origin = eye check.eq(#draw("solid"), 0)
	engine(false)
end)

check.run("built in pieces: 4 ms a frame, nothing on the screen before it is all there", function()
	fresh()
	meshMs, frameMs = 3, 4
	draw("solid")
	check.eq(made, 0, "not in the drawing")
	local most, frames = 0, 0
	for _ = 1, 50 do
		local m0, t0 = made, clock
		frame()
		if made > m0 then frames = frames + 1 end
		most = math.max(most, (clock - t0) * 1000)
		if made < 6 then check.eq(#draw("solid"), 0, "half a town") check.eq(world[1].hid, false, "the plain floor stays till then") end
	end
	check.eq(made, 6)
	check.eq(frames >= 3 and most <= 7, true, frames .. " frames, " .. most .. " ms")
	check.eq(#draw("solid") > 0, true)
	check.eq(said("TOWN picture key=aa lists=6"), 1)
	check.eq(reads, 1)
end)

check.run("drawn from a view in the area's own axes: far from the map's middle the corners' places are too coarse for what lies on a wall", function()
	fresh() run() ahead, eye, cvars.kh2sora_test_town_cull = Vector(0, 1, 0), Vector(0, -500, 64), 2
	local real, views, open, order, mode = _G.cam, {}, 0, {}, 1
	local setup, target = { origin = eye, angles = 1, fov = 75, znear = 3, zfar = 28000 }, nil
	_G.cam = setmetatable({ Start3D = function(at, a, ...) open = open + 1 views[#views + 1] = { at = at, more = select("#", ...) } end, End3D = function() open = open - 1 assert(open >= 0) end }, { __index = real })
	local keep = { render.GetViewSetup, render.GetRenderTarget, render.GetFogMode, _G.EyeAngles }
	render.GetViewSetup, render.GetRenderTarget, render.GetFogMode = function() return setup end, function() return target end, function() return mode end
	_G.EyeAngles = function() return 1 end
	KH2Sora.TownHazeAgain = function() order[#order + 1] = "fog " .. open end KH2Sora.TownHazeOver = function() order[#order + 1] = "haze " .. open end
	local function look() views, order = {}, {} local d = draw("solid") check.eq(open, 0) return d end
	local list = look()
	check.eq(#list > 0, true) check.eq(#views, 1) check.near(views[1].at.x, eye.x - base.x, 1e-9) check.near(views[1].at.y, eye.y - base.y, 1e-9) check.near(views[1].at.z, eye.z - base.z, 1e-9) check.eq(views[1].more, 0, "all else as the pass has it")
	check.eq(K.pushedAt.x, 0) check.eq(K.pushedAt.y, 0) check.eq(K.pushedAt.z, 0) check.eq(table.concat(order, ","), "fog 1,fog 0", "the haze's numbers again, inside and after it")
	mode = 0 look() check.eq(#order, 0, "no fog now: none is put on") mode = 1
	-- an engine whose Start3D and End3D put the fog away themselves: what was on before it is on again, inside and after it
	local start, stop = cam.Start3D, cam.End3D
	cam.Start3D, cam.End3D = function(...) mode = 0 return start(...) end, function() mode = 0 return stop() end
	local again = KH2Sora.TownHazeAgain KH2Sora.TownHazeAgain = function() mode = 1 again() end
	mode = 1 look() check.eq(table.concat(order, ","), "fog 1,fog 0", "asked before the view is moved") check.eq(mode, 1) mode = 0 look() check.eq(#order, 0) mode = 1
	cam.Start3D, cam.End3D, KH2Sora.TownHazeAgain = start, stop, again
	-- the tram and all that moves are told whether the view is moved
	local own = {} KH2Sora.TownObjBuild, KH2Sora.TownObjDrop = function() return { mats = {}, moves = {} } end, function() end KH2Sora.TownObjDraw = function(_, pass, a) own[#own + 1] = pass .. " " .. tostring(a) .. " " .. open end
	_G.cam, render.GetViewSetup = real, nil fresh() run() _G.cam = setmetatable({ Start3D = start, End3D = stop }, { __index = real }) render.GetViewSetup = function() return setup end
	ahead, eye, setup.origin, cvars.kh2sora_test_town_cull = Vector(0, 1, 0), Vector(0, -500, 64), eye, 2
	own = {} draw("solid") draw("alpha") cvars.kh2sora_test_town_far = 1 draw("solid") cvars.kh2sora_test_town_far = 0
	check.eq(table.concat(own, ", "), "solid true 1, alpha true 1, solid false 0", "in the area's axes: its place is not added again")
	KH2Sora.TownObjDraw = function() end
	views, order = {}, {} draw("alpha") check.eq(#views, 1) check.eq(order[#order], "haze 0", "the even haze has views of its own")
	-- as before: another picture than the screen's, a view without perspective, one that is not centred, an engine that does not tell, the test switch
	local function old(what) local n = #look() check.eq(n, #list, what) check.eq(#views, 0, what) check.eq(K.pushedAt.x, base.x, what) end
	target = {} old("a mirror") target = nil setup.ortho = { left = 1 } old("ortho") setup.ortho = nil setup.offcenter = {} old("offcenter") setup.offcenter = nil
	setup = nil old("no view") render.GetViewSetup = nil old("no function") render.GetViewSetup = function() return setup end setup = { fov = 75 }
	cvars.kh2sora_test_town_far = 1 old("the test switch") cvars.kh2sora_test_town_far = 0 check.eq(#look(), #list) check.eq(#views, 1)
	-- an error in the middle: the view is closed
	failDraw = true drawn = {} KH2Sora.TownDraw("solid") check.eq(open, 0) check.eq(pushed, 0) failDraw = false
	_G.cam = real render.GetViewSetup, render.GetRenderTarget, render.GetFogMode, _G.EyeAngles = keep[1], keep[2], keep[3], keep[4] KH2Sora.TownHazeAgain, KH2Sora.TownHazeOver = nil, nil
	fresh() KH2Sora.TownObjBuild, KH2Sora.TownObjDraw, KH2Sora.TownObjDrop = nil, nil, nil
end)

check.run("a list that lies on another one in its own plane: some steps nearer along the line of sight, so nothing moves on the screen; the shadows as ever", function()
	fresh()
	pics["kh2sora/gen/town_aa_pic.lua"] = function() local t, got = picture(), {} t.shade = { after = 3 } for _, l in ipairs(t.layers) do local a = l.how ~= "alpha" and l.how ~= "add" if not got[a] then got[a], l.over = true, a and 2 or 1 end end return t end
	KH2Sora.TownShadeTake, KH2Sora.TownShadeOn, KH2Sora.TownShadeOff = function() end, function() end, function() end
	local laid KH2Sora.TownShadeLay = function() laid = K.pushedScale end
	run() ahead, eye = Vector(0, 1, 0), Vector(0, -500, 64)
	local seen, mesh_ = {}, render.SetMaterial
	render.SetMaterial = function(m) mesh_(m) seen[#seen + 1] = { K.pushedScale, K.pushedAt } end
	local function same(p, s, at, from) -- a corner p of the area: it is where it was, seen from `from`, and s times as far
		for _, a in ipairs({ "x", "y", "z" }) do check.near(p[a] * s + at[a] - eye[a], s * (p[a] + base[a] - eye[a]) + 0, 1e-6) end
	end
	local list = draw("solid") check.eq(#list, 2)
	local up = 0 for _, d in ipairs(seen) do if d[1] ~= 1 then up = up + 1 check.near(d[1], 1 - 2 * 0.0005, 1e-12) same(Vector(500, 7, 90), d[1], d[2]) end end check.eq(up, 1)
	seen = {} draw("alpha") check.eq(laid, 1, "the shadows on the street, as it lies") check.near(seen[1][1], 1 - 0.0005, 1e-12) check.eq(seen[#seen][1], 1) same(Vector(-3, 50, 9), seen[1][1], seen[1][2])
	eye = Vector(300, -900, 64) seen = {} draw("alpha") same(Vector(-3, 50, 9), seen[1][1], seen[1][2]) -- the eye has moved
	-- drawn from the area's own axes
	local keep = { render.GetViewSetup, render.GetRenderTarget, _G.EyeAngles, base } render.GetViewSetup, render.GetRenderTarget, _G.EyeAngles = function() return { origin = eye, angles = 1, fov = 75, znear = 3, zfar = 28000 } end, function() end, function() end
	cvars.kh2sora_test_town_cull = 2 seen = {} draw("alpha") local s, at = seen[1][1], seen[1][2] check.near(s, 1 - 0.0005, 1e-12) check.near(at.x, (eye.x - base.x) * (1 - s), 1e-9) check.near(at.y, (eye.y - base.y) * (1 - s), 1e-9) check.near(at.z, (eye.z - base.z) * (1 - s), 1e-9)
	-- once for a level, however often the lists go up and down; and an error in it leaves nothing open
	local setup = render.GetViewSetup render.GetViewSetup = nil
	fresh() pics["kh2sora/gen/town_aa_pic.lua"] = function() local t = picture() t.shade = nil local k = 0 for _, l in ipairs(t.layers) do if l.how == "alpha" or l.how == "add" then k = k + 1 if k % 2 == 1 then l.over = 1 end end end return t end
	run() ahead, eye, cvars.kh2sora_test_town_cull = Vector(0, 1, 0), Vector(0, -500, 64), 2 render.GetViewSetup = setup
	K.scaled = 0 seen = {} draw("alpha") local ups = 0 for _, d in ipairs(seen) do if d[1] ~= 1 then ups = ups + 1 end end check.eq(ups >= 2, true, "goes up " .. ups .. " times") check.eq(K.scaled, 1)
	eye = Vector(5, -700, 64) K.scaled, seen = 0, {} draw("alpha") check.eq(K.scaled, 1, "each pass anew") for _, d in ipairs(seen) do if d[1] ~= 1 then check.near(d[2].x, (eye.x - base.x) * 0.0005, 1e-9) end end
	K.scaleFails = true drawn = {} KH2Sora.TownDraw("alpha") check.eq(pushed, 0, "nothing is popped twice") K.scaleFails, render.GetViewSetup = nil, nil fresh() run() ahead, eye, cvars.kh2sora_test_town_cull = Vector(0, 1, 0), Vector(0, -500, 64), 2 render.GetViewSetup = setup
	cvars.kh2sora_test_town_far = 1 seen = {} draw("alpha") for _, d in ipairs(seen) do check.eq(d[1], 1, "the test switch: all as before") end
	cvars.kh2sora_test_town_far = 2 seen = {} draw("alpha") check.eq(K.pushedAt.x, 0, "2: the area's own axes") for _, d in ipairs(seen) do check.eq(d[1], 1, "2: no levels") end
	cvars.kh2sora_test_town_far, cvars.kh2sora_test_town_cull = 0, 0
	render.GetViewSetup, render.GetRenderTarget, _G.EyeAngles, render.SetMaterial = keep[1], keep[2], keep[3], mesh_ KH2Sora.TownShadeTake, KH2Sora.TownShadeOn, KH2Sora.TownShadeOff, KH2Sora.TownShadeLay = nil, nil, nil, nil
	pics["kh2sora/gen/town_aa_pic.lua"] = picture
end)

check.run("a table in parts is the same picture; one part a frame and nothing else in it", function()
	fresh()
	run() ahead, eye = Vector(0, 1, 0), Vector(0, -500, 64)
	local function all() local t = {} for _, pass in ipairs({ "solid", "alpha" }) do for _, d in ipairs(draw(pass)) do t[#t + 1] = d.mat .. #d.t .. " " .. d.t[1].pos.x .. " " .. d.t[3].pos.z end end return table.concat(t, ";") end
	local want = all()
	fresh()
	local head, own = picture(), pics
	head.parts, head.sum = 3, "x"
	for i, l in ipairs(head.layers) do
		local k = 1 + i % 3
		local rel = "kh2sora/gen/town_aa_pic_" .. k .. ".lua"
		own[rel] = own[rel] or (function() local p = { v = 1, key = "aa", sum = "x", part = k, tris = {} } return function() clock = clock + 0.006 return p end end)()
		local p = own[rel]()
		p.tris[#p.tris + 1], l.tris = { i, l.tris }, i
	end
	clock, meshMs = 0, 1
	own["kh2sora/gen/town_aa_pic.lua"] = function() clock = clock + 0.002 return head end
	draw("solid")
	for i = 1, 4 do
		local r0, m0 = reads, made
		frame()
		check.eq(reads, r0 + 1, "a file a frame") check.eq(made, m0) check.eq(i, reads)
	end
	run() ahead, eye = Vector(0, 1, 0), Vector(0, -500, 64)
	check.eq(all(), want) check.eq(reads, 4)
	check.eq(logs[1]:find("worst=6.0 (table)", 1, true) ~= nil, true, logs[1])
	-- one is missing: plain colours, as with a broken table
	fresh()
	pics["kh2sora/gen/town_aa_pic.lua"] = function() local t = picture() t.parts, t.sum = 2, "x" for i, l in ipairs(t.layers) do l.tris = i end return t end
	run()
	check.eq(names(draw("solid")), "kh2sora_town_flat") check.eq(said("part 1 of 2"), 1, logs[1]) check.eq(said("TOWN no pictures"), 1)
end)

check.run("its numbers packed: the same picture; unpacking and reading are two pieces ; damaged, missing, packed in another way: plain colours and one line", function()
	local G = require("kh2sora.core.genload")
	local function le(v, n) local t = {} for i = 1, n do t[i] = string.char(v % 256) v = math.floor(v / 256) end return table.concat(t) end
	fresh()
	run() ahead, eye = Vector(0, 1, 0), Vector(0, -500, 64)
	local function all() local t = {} for _, pass in ipairs({ "solid", "alpha" }) do for _, d in ipairs(draw(pass)) do t[#t + 1] = d.mat .. #d.t .. " " .. d.t[1].pos.x .. " " .. d.t[3].pos.z end end return table.concat(t, ";") end
	local want = all()
	local function pack(change)
		fresh()
		local head, blocks = picture(), { "", "" }
		for i, l in ipairs(head.layers) do
			local b = { le(i, 2), le(9, 1), le(#l.tris / 9, 4), ("\3"):rep(9) }
			for _, v in ipairs(l.tris) do b[#b + 1] = le(v + 8388608, 3) end
			blocks[1 + i % 2], l.tris = blocks[1 + i % 2] .. table.concat(b), i
		end
		head.parts, head.sum, head.pack = 2, "x", 1
		local b = "KTP1" .. le(2, 1) .. "aa" .. le(1, 1) .. "x" .. le(2, 2)
		for _, x in ipairs(blocks) do b = b .. le(#x, 4) .. le(#x, 4) .. G.hash(x) end
		local asked = {}
		_G.file = { Read = function(p, where) asked[#asked + 1] = where .. " " .. p clock = clock + 0.001 return change.file and change.file(b .. table.concat(blocks)) or not change.file and b .. table.concat(blocks) or nil end }
		_G.util = _G.util or {} util.Decompress = function(x) clock = clock + 0.003 return x end
		if change.head then change.head(head) end
		pics["kh2sora/gen/town_aa_pic.lua"] = function() clock = clock + 0.002 return head end
		clock, meshMs = 0, 1
		return asked
	end
	local asked = pack({})
	draw("solid") local m0 = made
	for i = 1, 3 do frame() check.eq(made, m0, "nothing else in a frame of the table: " .. i) end
	run() ahead, eye = Vector(0, 1, 0), Vector(0, -500, 64)
	check.eq(all(), want) check.eq(table.concat(asked, ","), "GAME data_static/kh2sora/town/aa.dat", "read once") check.eq(said("worst=3.0 (unpack)"), 1, logs[1])
	for what, change in pairs({ ["its file is not there"] = { file = function() return nil end }, ["its file is cut short"] = { file = function(b) return b:sub(1, -2) end },
		["part 2 is damaged"] = { file = function(b) return b:sub(1, -2) .. "~" end }, ["packed in another way"] = { head = function(h) h.pack = 2 end }, ["of another build"] = { head = function(h) h.sum = "y" end } }) do
		pack(change) run()
		check.eq(names(draw("solid")), "kh2sora_town_flat", what) check.eq(said(what), 1, what) check.eq(said("TOWN no pictures"), 1) check.eq(said("Run Setup again"), 1) local n = #logs for _ = 1, 50 do frame() draw("solid") end check.eq(#logs, n, "nothing more is said")
	end
	_G.file = nil
end)

check.run("a slow PC builds with half of its frame", function()
	fresh()
	meshMs, frameMs = 3, 60
	run()
	check.eq(said("in 2 frames"), 1, logs[#logs])
end)

check.run("ground without pictures: flat colours and one line", function()
	for _, broken in ipairs({ false, function() return { v = 2, layers = {} } end, function() return { v = 1, key = "aa", layers = { { cell = "a", mat = "m", how = "solid", tris = { 1, 2, 3 } } } } end,
		function() local t = picture() t.layers[2].tris[4] = "x" return t end, function() local t = picture() t.key = "bb" return t end, function() return { v = 1, key = "aa", layers = {} } end }) do
		fresh()
		pics = { ["kh2sora/gen/town_aa_pic.lua"] = broken or nil }
		run()
		local list = draw("solid")
		check.eq(#list, 1)
		check.eq(#list[1].t, 6 + 3 + 3, "a fan of each face")
		check.eq(list[1].t[1].pos.x, -50)
		check.eq(#draw("alpha"), 0)
		for _ = 1, 100 do draw("solid") frame() end
		check.eq(said("TOWN no pictures"), 1)
		check.eq(alive, 1, "what was built of the broken one is freed")
		check.eq(world[1].hid, true)
	end
end)

check.run("a picture that is not there: its list in its painted light, a see-through one not at all, one line", function()
	fresh()
	badMat = { ["m/front"] = true, ["m/glass"] = true }
	run()
	check.eq(names(draw("solid")), "kh2sora_town_flat")
	check.eq(names(draw("alpha")), "m/shine")
	check.eq(said("2 pictures"), 1, logs[1])
end)

check.run("the area goes: meshes freed, floor back, no hook", function()
	fresh()
	run()
	check.eq(world[1].hid, true)
	check.eq(alive, 6)
	key = nil
	frame()
	check.eq(world[1].hid, false, "at once")
	check.eq(#draw("solid"), 0)
	now = now + 2
	frame()
	check.eq(alive, 0) check.eq(count(hooks), 0)
	local c, d = KH2Sora.TownSeen()
	check.eq(c + d, 0)
	key = "aa"
	run()
	check.eq(alive, 6, "and again")
end)

check.run("'Clean up everything': away for a moment, nothing is built again; the new floor is hidden too", function()
	fresh()
	run()
	key = nil
	for _ = 1, 10 do frame() end
	key = "aa"
	world = { brush() }
	for _ = 1, 60 do draw("solid") frame() end
	check.eq(made, 6) check.eq(reads, 1)
	check.eq(world[1].hid, true)
	world[1].hid = false -- (the server's own word on it comes again with a full update)
	frame()
	check.eq(world[1].hid, true)
end)

check.run("another day: the old one is freed, the new one built", function()
	fresh()
	run()
	pics["kh2sora/gen/town_bb_pic.lua"] = function() local t = picture() t.key, t.layers = "bb", { t.layers[1] } return t end
	key = "bb"
	check.eq(#draw("solid"), 0, "never the old one")
	run()
	check.eq(alive, 1) check.eq(#draw("solid"), 1)
end)

check.run("another screen size: built again", function()
	fresh()
	run()
	hooks["OnScreenSizeChanged/kh2sora_town"]()
	check.eq(alive, 0)
	run()
	check.eq(alive, 6)
	hooks["ShutDown/kh2sora_town"]()
	check.eq(alive, 0)
end)

check.run("on another map (the debug command) none of its brushes is hidden", function()
	fresh()
	map = "gm_construct"
	run()
	for _ = 1, 60 do frame() end
	check.eq(world[1].hid, false)
end)

check.run("the ground's table is not there yet: it waits, and says nothing", function()
	fresh()
	ground = nil
	for _ = 1, 20 do draw("solid") frame() end
	check.eq(made + reads + #logs, 0)
	ground = GROUND
	run()
	check.eq(#draw("solid") > 0, true)
end)

check.run("a Limit and a Drive make it darker, as the map; the map's exposure is not for KH2's painted light", function()
	fresh()
	run()
	draw("solid")
	check.eq(mats["m/front"]["$color2"] or 1, 1)
	check.eq(toneAtDraw, nil, "given back")
	KH2Sora.MapDim = function() return 0.5, 0.5, 0.5 end
	check.near(draw("solid")[1].tint, 0.5 ^ (1 / 2.2), 1e-6)
	KH2Sora.MapDim = function() return nil end
	check.eq(draw("solid")[1].tint, 1)
	KH2Sora.MapDim = function() return 0.5, 0.5, 0.5 end
	draw("solid")
	local old = render.SetToneMappingScaleLinear
	local seen = {}
	render.SetToneMappingScaleLinear = function(v) seen[#seen + 1] = v end
	draw("solid")
	render.SetToneMappingScaleLinear = old
	check.eq(#seen, 2) check.eq(seen[1].x, 1) check.eq(seen[2], tone)
end)

check.run("pictures that move: by the clock, u and v rounds a GFR, only theirs", function()
	fresh()
	pics["kh2sora/gen/town_aa_pic.lua"] = function()
		local t = picture()
		t.layers[1].u, t.layers[1].v = 0, -0.01
		t.layers[3].u, t.layers[3].v, t.layers[3].mat = 0.25, 0, "m/water"
		return t
	end
	run()
	now = 100.5 -- 6030 GFR
	local s = draw("solid")[1].shift
	check.near(s[1], 0, 1e-6) check.near(s[2], 0.7, 1e-6)
	local a = draw("alpha")
	check.near(a[1].shift[1], 0.5, 1e-6) check.eq(a[2].shift, nil)
	now = now + 1 / 60
	check.near(draw("solid")[1].shift[2], 0.69, 1e-6)
end)

local function film(list) return function() local t = picture() t.layers[1].film = list return t end end
check.run("a picture with frames: each stays its time, round and round, by the clock; the mesh is one", function()
	fresh()
	pics["kh2sora/gen/town_aa_pic.lua"] = film({ { "m/front", 10 }, { "m/two", 6 }, { "m/front", 4 } })
	run()
	check.eq(made, 6)
	for gfr, want in pairs({ [0] = "m/front", [9.9] = "m/front", [10] = "m/two", [15.9] = "m/two", [16] = "m/front", [19.9] = "m/front", [20] = "m/front", [30] = "m/two" }) do
		now = 200 + (gfr + 0.001) / 60 -- (200 s = 600 rounds)
		check.eq(draw("solid")[1].mat, want, gfr)
	end
	KH2Sora.MapDim = function() return 0.5, 0.5, 0.5 end
	now = 200 + 11 / 60
	check.near(draw("solid")[1].tint, 0.5 ^ (1 / 2.2), 1e-6, "each frame gets the town's tint")
	KH2Sora.MapDim = nil
end)
check.run("frames: a picture that is not there leaves the first one still; a broken list = a broken table", function()
	fresh()
	pics["kh2sora/gen/town_aa_pic.lua"] = film({ { "m/front", 10 }, { "m/two", 6 } })
	badMat["m/two"] = true
	run()
	now = 200 + 11 / 60
	check.eq(draw("solid")[1].mat, "m/front") check.eq(said("1 pictures did not load"), 1, logs[1])
	for _, bad in ipairs({ {}, 7, { { "m/front", 0 } }, { { "m/front", 0 / 0 } }, { { "m/front" } }, { { 7, 10 } }, { "m/front" } }) do
		fresh()
		pics["kh2sora/gen/town_aa_pic.lua"] = film(bad)
		run()
		check.eq(said("TOWN no pictures"), 1)
	end
end)

check.run("a bright list: 128 = the picture as it is, so twice the tint; it darkens with the others", function()
	fresh()
	pics["kh2sora/gen/town_aa_pic.lua"] = function() local t = picture() t.layers[1].bright = true return t end
	run()
	check.near(draw("solid")[1].tint, 255 / 128, 1e-6)
	check.eq(draw("alpha")[1].tint, 1)
	KH2Sora.MapDim = function() return 0.25, 0.25, 0.25 end
	check.near(draw("solid")[1].tint, (0.25 * 255 / 128) ^ (1 / 2.2), 1e-6)
	check.near(draw("alpha")[1].tint, 0.25 ^ (1 / 2.2), 1e-6)
	badMat["m/front"] = true
	hooks["OnScreenSizeChanged/kh2sora_town"]()
	KH2Sora.MapDim = nil
	run()
	local d = draw("solid")[1]
	check.eq(d.mat, "kh2sora_town_flat") check.eq(d.tint, 1, "a lost picture's plain colours are everybody's")
end)

check.run("moves and light that are no numbers: the table is broken", function()
	for _, bad in ipairs({ { u = "x", v = 0 }, { u = 0 }, { u = 0 / 0, v = 0 } }) do
		fresh()
		pics["kh2sora/gen/town_aa_pic.lua"] = function() local t = picture() t.layers[2].u, t.layers[2].v = bad.u, bad.v return t end
		run()
		check.eq(said("TOWN no pictures"), 1)
	end
end)

check.run("the things that move get both passes, their materials the town's tint and clock", function()
	fresh()
	local passes, glow, belt = {}, Material("m/glow"), Material("m/belt")
	KH2Sora.TownObjBuild = function() return { mats = { [glow] = 255 / 128 }, moves = { [belt] = { u = 0.5, v = 0 } } } end
	KH2Sora.TownObjDraw = function(_, pass) passes[#passes + 1] = pass end
	KH2Sora.TownObjDrop = function() end
	run()
	passes = {}
	now = 1 / 60
	KH2Sora.TownHazeOver = function() passes[#passes + 1] = "haze" end
	draw("solid") draw("alpha")
	KH2Sora.TownHazeOver = nil
	check.eq(table.concat(passes, " "), "solid alpha haze")
	check.near(glow["$color2"], 255 / 128, 1e-6) check.near(belt["$basetexturetransform"][1], 0.5, 1e-6)
	KH2Sora.TownObjBuild, KH2Sora.TownObjDraw, KH2Sora.TownObjDrop = nil, nil, nil
end)

check.run("an error in the drawing: one line, the flat ground; a second one: the plain floor; never an error every frame", function()
	fresh()
	run()
	failDraw = true
	draw("solid")
	failDraw = false
	check.eq(alive, 0)
	run()
	check.eq(names(draw("solid")), "kh2sora_town_flat")
	failDraw = true
	for _ = 1, 50 do draw("solid") frame() end
	check.eq(alive, 0) check.eq(world[1].hid, false)
	check.eq(said("TOWN no pictures"), 1) check.eq(said("TOWN plain colours of"), 1) check.eq(#logs, 7, table.concat(logs, "\n"))
end)

check.run("the server never reads or names the picture tables", function()
	fresh()
	local published = {}
	_G.SERVER, _G.CLIENT = true, false
	_G.GetConVar = function() return { GetBool = function() return true end } end
	_G.SetGlobal2String = function(k) published[k] = true end
	_G.file = { Find = function() return { "town_tt04.lua", "town_tt04_pic.lua", "town_tt05_pic.lua", "other.lua" } end,
		Read = function(p) check.eq(p:find("_pic", 1, true), nil, p) return "return {}" end, Exists = function() return true end }
	local old = KH2Sora.GenLoad
	dofile("addon/kh2sora/lua/kh2sora/sh_gen.lua")
	KH2Sora.GenLoad, _G.SERVER, _G.CLIENT = old, nil, nil
	check.eq(published["kh2sora_gen:kh2sora/gen/other.lua"], true)
	for k in pairs(published) do check.eq(k:find("_pic", 1, true), nil, k) end
end)

check.run("a player's own table (KH2SORA_TOWN_PIC)", function()
	local p = os.getenv("KH2SORA_TOWN_PIC")
	if not p then return print("SKIP no KH2SORA_TOWN_PIC") end
	fresh()
	local n, lists, elsewhere = 0, 0, nil
	for i = 1, 99 do -- (its parts, when it is cut)
		local q = p:gsub("%.lua$", "_" .. i .. ".lua")
		pics["kh2sora/gen/town_aa_pic_" .. i .. ".lua"] = function() local t = dofile(q) t.key = "aa" for _, e in ipairs(t.tris) do n = n + #e[2] / 9 end return t end
	end
	pics["kh2sora/gen/town_aa_pic.lua"] = function()
		local t = dofile(p)
		if not t.pack then t.key = "aa" end
		for _, l in ipairs(t.layers) do n, lists = n + (t.parts and 0 or #l.tris / 9), lists + 1 end
		if t.parts then elsewhere = function() for _, set in ipairs({ t.sky or {}, t.glow and t.glow.lists or {}, t.fx and t.fx.loops or {}, t.fx and t.fx.faces or {}, t.fx and t.fx.sun and { t.fx.sun.core } or {} }) do for _, l in ipairs(set) do n = n - #l.tris / 9 end end for _, m in ipairs(t.objects and t.objects.models or {}) do for _, l in ipairs(m.lists) do n = n - #l.tris / 9 end end end end
		return t
	end
	local head = dofile(p)
	if head.pack then -- its numbers are packed (core/townpack.lua): the whole of them, counted on their own
		local dat, Pack = require("lib.town_dat")((p:gsub("\\", "/"):gsub("/[^/]*$", ""))), require("kh2sora.core.townpack")
		_G.file, _G.util = { Read = dat.Read }, _G.util or {} util.Decompress = dat.Decompress
		local b = dat.Read("data_static/kh2sora/town/" .. head.key .. ".dat")
		local at = assert(Pack.open(b, head.key, head.sum, head.parts))
		for i = 1, head.parts do for _, e in ipairs(assert(Pack.part(b, at, i, util.Decompress, KH2Sora.GenLoadCore.hash))) do n = n + #e[2] / 9 end end
		pics["kh2sora/gen/town_" .. head.key .. "_pic.lua"], key = pics["kh2sora/gen/town_aa_pic.lua"], head.key
	end
	local real = os.clock
	_G.SysTime = function() return real() end
	local frames = run(2000)
	_G.SysTime = function() return clock end
	print(logs[#logs])
	check.eq(alive, lists)
	local corners, seen = 0, 0
	for _, a in ipairs({ Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0) }) do
		ahead = a
		draw("solid") draw("alpha")
		local c, d = KH2Sora.TownSeen()
		print(("looking %d %d: %d cells, %d of %d lists"):format(a.x, a.y, c, d, lists))
		seen = math.max(seen, d)
	end
	check.eq(seen <= lists and seen > 0, true)
	eye, ahead = Vector(0, 0, 90000), Vector(0, 0, -1)
	for _, pass in ipairs({ "solid", "alpha" }) do for _, d in ipairs(draw(pass)) do corners = corners + #d.t end end
	if elsewhere then elsewhere() end
	check.eq(corners, n, "every corner is in a mesh")
	print(frames .. " frames")
	_G.file = nil
end)

for _, file in ipairs({ "tests/live/town_picture.live", "tests/live/town_cull.live", "tests/live/town_flicker.live", "tests/live/town_square.live", "tests/live/town_order.live", "tests/live/boss_dark.live" }) do check.run(file .. ": every line is valid", function()
	local Cmd, Policy = require("kh2sora.core.live_cmd"), require("kh2sora.core.live_policy")
	local have = io.open(file) -- the public copy has no live files
	if not have then return print("SKIP no live files") end
	have:close()
	for line in io.lines(file) do
		local c, err = Cmd.parse_line(line)
		check.eq(err, nil, line)
		if c and c.verb == "console" then check.eq((Policy.console_ok(c.text)) and true, true, line) end
	end
end) end

check.run("a player's own ground in plain colours (KH2SORA_TOWN_GROUND)", function()
	local p = os.getenv("KH2SORA_TOWN_GROUND")
	if not p then return print("SKIP no KH2SORA_TOWN_GROUND") end
	fresh()
	ground, pics = dofile(p), {}
	run()
	print(#ground.body .. " faces, " .. #draw("solid")[1].t / 3 .. " triangles")
end)
