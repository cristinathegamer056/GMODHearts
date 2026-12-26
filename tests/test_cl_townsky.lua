-- cl_townsky.lua under small GMod stubs: outside the town nothing stands; the order of the drawing; that all is given back. A made-up square, nothing of KH2.
local check = require("lib.check")
local hooks, logs, order, made, dead, now, frame = {}, {}, {}, 0, 0, 10, 1
local badMat, failDraw, failQuad, dim
local st = {} -- what the engine has now
local function did(s) order[#order + 1] = s end
local VM = {}
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__add, VM.__mul = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end, function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
_G.EyeVector = function() return Vector(1, 0, 0) end
_G.Angle, _G.Color = function() return {} end, function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.Matrix = function() return { SetTranslation = function(s, v) s.x, s.y = v.x, v.y end } end
_G.MATERIAL_FOG_NONE, _G.MATERIAL_FOG_LINEAR, _G.STUDIO_TRANSPARENCY = 0, 1, 0x80000000
_G.CurTime, _G.RealTime, _G.FrameNumber = function() return now end, function() return now end, function() return frame end
_G.EyeAngles = function() return "eye" end
local EYE = { 1300, 1900, 250 } -- in the area: 300, -100, 200
_G.EyePos = function() return Vector(EYE[1], EYE[2], EYE[3]) end
for _, n in ipairs({ "ALWAYS", "EQUAL", "NOTEQUAL", "KEEP", "REPLACE" }) do _G["STENCIL_" .. n] = n end
local ends = {} -- of each piece: where the haze ended while it was drawn
local marks = {} -- of each piece: what it leaves in the stencil
local writes, wiped, fogs = {}, 0, {} -- of each piece: does it write depth ; how often the depth was emptied ; its haze
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev] = hooks[ev] or {} hooks[ev][id] = fn end, Remove = function(ev, id) if hooks[ev] then hooks[ev][id] = nil end end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local painted = {} -- picture -> its $color2
_G.BLEND_DST_COLOR, _G.BLEND_ONE, _G.BLEND_ZERO, _G.BLENDFUNC_ADD = 2, 1, 0, 0
local function engine(k) return k <= 1 and k ^ 2.2 or k end -- what the shader gets of a $color2 (SDK 2013)
local quadMat = { n = "white", IsError = function() return false end, SetVector = function(s, k, v) s[k], s.rgb = engine(v.x), { engine(v.x), engine(v.y), engine(v.z) } end }
local quadKv
_G.CreateMaterial = function(_, _, kv) quadKv = kv return quadMat end
_G.Material = function(n) return { n = n, IsError = function() return n == badMat end, SetVector = function(s, k, v) s[k] = v if k == "$color2" then painted[n] = { x = engine(v.x), y = engine(v.y), z = engine(v.z) } end end, SetMatrix = function(s, _, m) s.at = ("%.3f,%.3f"):format(m.x, m.y) end } end
local built = {}
_G.Mesh = function(m) made = made + 1
	return { BuildFromTriangles = function(_, t) built[m.n] = t end, IsValid = function() return true end, Destroy = function() dead = dead + 1 end,
		Draw = function()
			if failDraw then error("no mesh") end
			assert((st.depth or m.n:find("^cloud") or m.n == "far2") and st.tone.x == 1 and st.cam == 1, "the state of the sky's draw")
			marks[m.n] = st.on and st.pass == "REPLACE" and st.cmp == "ALWAYS" and st.ref or nil
			ends[m.n] = st.to
			writes[m.n], fogs[m.n] = st.noZ and "through all" or st.write, st.fog
			did(m.n .. "@" .. tostring(m.at))
		end } end
local start
_G.cam = { Start3D = function(p, a, _, _, _, _, _, n, f) start = { p, a, n, f } st.cam = st.cam + 1 end, End3D = function() st.cam = st.cam - 1 end, IgnoreZ = function(v) st.noZ = v end }
local using
_G.render = { SetMaterial = function(m) using = m end,
	OverrideBlend = function(v, src, dst, fn) st.blend = v and ("%s %s %s"):format(src, dst, fn) or nil end,
	DrawScreenQuad = function() -- picture x its colour + picture
		if st.blend == "2 0 0" or st.blend == "1 1 0" then -- the veil: picture x its colour ; picture + its colour
			assert(using == quadMat and st.noZ and st.depth and not st.write and st.fog == 0 and (not st.on or st.cmp == "NOTEQUAL" and st.pass == "KEEP" and st.ref == 1), "the state of the veil")
			if failQuad then error("no quad") end
			local c = quadMat.rgb
			if st.blend == "2 0 0" then did(st.on and "but the sky" or "all") end
			return did(("%s %.3f %.3f %.3f"):format(st.blend == "2 0 0" and "x" or "+", c[1], c[2], c[3]))
		end
		assert(using == quadMat and st.blend == "2 1 0" and st.noZ and st.depth and not st.write and st.on and st.cmp == "EQUAL" and st.pass == "KEEP" and st.ref == 1 and st.fog == 0 and st.tone.x == 1, "the state of the brighter pass")
		if failQuad then error("no quad") end
		did(("x%.4f"):format(1 + quadMat["$color2"]))
	end, OverrideDepthEnable = function(v, w) if v ~= st.depth then st.depth, st.write = v, v and w end end, -- (as the engine: while it is on, another second word is not heard)
	SetStencilEnable = function(v) st.on = v end, ClearStencil = function() st.clean = true end, SetStencilWriteMask = function() end, SetStencilTestMask = function() end,
	SetStencilReferenceValue = function(v) st.ref = v end, SetStencilCompareFunction = function(v) st.cmp = v end, SetStencilPassOperation = function(v) st.pass = v end,
	SetStencilFailOperation = function(v) assert(v == "KEEP") end, SetStencilZFailOperation = function(v) assert(v == "KEEP") end,
	ClearDepth = function(stencil) assert(stencil == false, "nobody's marks go") wiped = wiped + 1 did("wiped") end, GetFogMode = function() return st.fog end, FogMode = function(v) st.fog = v end,
	FogStart = function(v) st.from = v end, FogEnd = function(v) st.to = v end, FogMaxDensity = function(v) st.from, st.to, st.most = require("lib.haze")(st.from, st.to, v) end, FogColor = function(r, g, b) st.colour = ("%.0f %.0f %.0f"):format(r, g, b) end,
	GetToneMappingScaleLinear = function() return st.tone end, SetToneMappingScaleLinear = function(v) st.tone = v end,
	SuppressEngineLighting = function(v) st.lit = v end, ResetModelLighting = function(r, g, b) st.light = ("%.0f %.0f %.0f"):format(r ^ (1 / 2.2) * 128, g ^ (1 / 2.2) * 128, b ^ (1 / 2.2) * 128) end }
local all = {}
_G.ents = { GetAll = function() return all end }

local TRI = { 0, 0, 320, 0, 0, 255, 128, 64, 255, 320, 0, 320, 4096, 0, 255, 255, 255, 255, 0, 320, 320, 0, 2048, 0, 0, 0, 128 }
local function table_()
	local light = {}
	for i = 1, 16 do light[i] = { 100 + i, 90, 80, 60 } end
	return { v = 1, sky = { { mat = "dome", how = "solid", u = 0, v = 0, times = 1.5, tris = TRI }, { mat = "cloud", how = "alpha", u = 0.001, v = 0.002, tris = TRI } },
		haze = { r = 100, g = 50, b = 20, near = 0, far = 1000, ends = { 204, 255 } }, light = light }
end
local GROUND = { light = { { 3, 0, 0, -4, 100, 0, -4, 100, 100, -4, 0, 100, -4 } } }
local AT = { 1000, 2000, 50 }
local function load()
	hooks, logs, order, made, dead, now, frame, badMat, failDraw, failQuad, dim, all, built = {}, {}, {}, 0, 0, 10, 1, nil, nil, nil, nil, {}, {}
	writes, wiped, fogs, marks = {}, 0, {}, {}
	st = { fog = 7, tone = Vector(5, 5, 5), cam = 0, noZ = false, depth = false, lit = false }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, MapDim = function() if dim then return dim, dim, dim end end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_townsky.lua"))()
end
local pieces
local function go(t, ground)
	load() pieces = 0
	KH2Sora.TownSkyTake(t or table_(), ground or GROUND, AT, function() pieces = pieces + 1 end)
	KH2Sora.TownSkyOn()
end
local function count() local n = 0 for _, l in pairs(hooks) do for _ in pairs(l) do n = n + 1 end end return n end
local function call(ev, ...) local r for _, f in pairs(hooks[ev] or {}) do r = f(...) end return r end
local function clean(what)
	check.eq(count(), 0, what) check.eq(made, dead, "meshes freed") check.eq(KH2Sora.TownLight, nil) check.eq(KH2Sora.TownUnlight, nil) check.eq(st.lit, false)
end
local function who(x, y, z, o)
	o = o or {}
	o.GetPos = function() return Vector(AT[1] + x, AT[2] + y, AT[3] + z) end
	o.IsNPC, o.IsNextBot, o.GetClass = o.IsNPC or function() return false end, o.IsNextBot or function() return false end, o.GetClass or function() return "npc" end
	o.IsPlayer = o.IsPlayer or function() return false end
	o.move = function(a, b, c) o.GetPos = function() return Vector(AT[1] + a, AT[2] + b, AT[3] + c) end end
	return o
end

check.run("outside the town: no hook, no picture, nothing for the figures; off again and again does nothing", function()
	load() clean("loaded") check.eq(made, 0)
	KH2Sora.TownSkyOn() clean("on without a table") KH2Sora.TownSkyOff() KH2Sora.TownSkyOff() clean("off") check.eq(#logs, 0)
end)
check.run("taken but not on: nothing is drawn yet; then the sky, and off gives all back", function()
	load() pieces = 0 KH2Sora.TownSkyTake(table_(), GROUND, AT, function() pieces = pieces + 1 end)
	check.eq(count(), 0) check.eq(made, 2) check.eq(pieces > 0, true, "it is built in pieces")
	KH2Sora.TownSkyOn() check.eq(count() > 0, true) KH2Sora.TownSkyOff() clean("off")
end)
check.run("a room: what no wall and no sky covers has KH2's colour, not the map's own sky; it darkens with the map", function()
	local t = table_() t.sky, t.behind = {}, { 32, 16, 6 }
	local cleared = {}
	render.Clear = function(r, g, b, a, depth, marks_) cleared[#cleared + 1] = ("%d %d %d %d"):format(r, g, b, a) did("clear") assert(not depth and not marks_, "only the colours") end
	go(t) call("PostDraw2DSkyBox")
	check.eq(table.concat(order, " "), "clear") check.eq(cleared[1], "32 16 6 255") check.eq(st.cam, 0) check.eq(wiped, 0)
	dim = 0.5 call("PostDraw2DSkyBox") check.eq(cleared[2], "16 8 3 255") dim = nil
	KH2Sora.TownSkyOff() clean("off")
	t = table_() t.behind = { 0, 0, 0 } go(t) call("PostDraw2DSkyBox")
	check.eq(table.concat(order, " "), "clear dome@0.000,0.000 cloud@0.600,0.200 x1.5000 wiped", "half a dome before a window: first the colour")
	for _, bad in ipairs({ { 1, 2 }, { 1, 2, "x" }, 7, { 1, 2, 0 / 0 }, { 1, 2, 256 } }) do t = table_() t.sky, t.behind = {}, bad go(t) check.eq(hooks.PostDraw2DSkyBox and next(hooks.PostDraw2DSkyBox), nil) end
	go() cleared = {} call("PostDraw2DSkyBox") check.eq(#cleared, 0, "a whole sky needs none")
	render.Clear = nil
end)
check.run("the sky: round the eye, in the table's order, the clouds go on, the engine's state as it was", function()
	go() now = 10 call("PostDraw2DSkyBox")
	check.eq(table.concat(order, " "), "dome@0.000,0.000 cloud@0.600,0.200 x1.5000 wiped") -- 600 KH2 frames
	check.eq(start[2], "eye")
	check.eq(st.fog, 7) check.eq(st.tone.x, 5) check.eq(st.cam, 0) check.eq(st.noZ, false) check.eq(st.depth, false)
	check.eq(built.dome[2].pos.x, 10) check.eq(built.dome[2].u, 1) check.eq(built.dome[1].color.g, 128) check.eq(built.dome[3].color.a, 128)
end)
check.run("KH2's sky stands in the area: seen from where he is in it, at a hundredth; hills hide what is behind them, and all of it lies behind the area", function()
	go() call("PostDraw2DSkyBox")
	check.near(start[1].x, 3, 1e-9) check.near(start[1].y, -1, 1e-9) check.near(start[1].z, 2, 1e-9)
	check.eq(writes.dome, true) check.eq(writes.cloud, false, "it is hidden, it does not hide") check.eq(wiped, 1)
	EYE[1] = 1400 call("PostDraw2DSkyBox") check.near(start[1].x, 4, 1e-9) EYE[1] = 1300
	check.eq(start[3] <= 0.1, true, "a piece 340 u away is not cut")
	go() failDraw = true call("PostDraw2DSkyBox") check.eq(wiped, 1, "an error: what was drawn does not hide the town")
end)
check.run("the second sky (SK1): over the first whatever its depth, in the area's haze, at a hundredth too; the first has none", function()
	local t = table_()
	t.sky[3] = { mat = "far", how = "solid", u = 0, v = 0, times = 1, tris = TRI, second = true }
	t.sky[4] = { mat = "far2", how = "alpha", u = 0, v = 0, tris = TRI, second = true }
	go(t) call("PostDraw2DSkyBox")
	check.eq(table.concat(order, " "), "dome@0.000,0.000 cloud@0.600,0.200 wiped far@0.000,0.000 far2@0.000,0.000 x1.5000 wiped")
	check.eq(fogs.dome, 0) check.eq(fogs.cloud, 0) check.eq(fogs.far, 1) check.eq(fogs.far2, 1) check.eq(ends.far, 10) check.near(st.most, 0.2, 1e-9) check.eq(st.colour, "100 50 20")
	check.eq(st.to, 1000, "the area's own size again: whoever only switches the haze on gets that") check.eq(st.fog, 7)
	st.to = nil failQuad = true call("PostDraw2DSkyBox") check.eq(st.to, 1000, "after an error too") check.eq(st.fog, 7) failQuad = nil
	t.haze = nil go(t) call("PostDraw2DSkyBox") check.eq(fogs.far, 0)
	st.depth, st.tone = true, Vector(1, 1, 1) KH2Sora.TownSkyMark(true) check.eq(order[#order]:sub(1, 3), "far", "it takes the first one's glow away where it stands")
end)
check.run("finer numbers of a newer build", function()
	local t = table_() t.sky[1].fine = 1024 go(t) check.near(built.dome[2].pos.x, 320 / 1024, 1e-9) check.near(built.cloud[2].pos.x, 10, 1e-9)
	t = table_() t.sky[1].fine = "x" go(t) check.near(built.dome[2].pos.x, 10, 1e-9)
end)
check.run("the finished sky is made brighter, clouds and glow too: once, after the last piece; a piece marked with less keeps its own", function()
	local t = table_()
	table.insert(t.sky, 2, { mat = "ground", how = "solid", u = 0, v = 0, times = 1, tris = TRI })
	t.sky[1].times = 1.9922
	go(t) call("PostDraw2DSkyBox")
	check.eq(table.concat(order, " "), "dome@0.000,0.000 ground@0.000,0.000 cloud@0.600,0.200 x1.9922 wiped")
	check.eq(painted.dome.x, 1) check.eq(painted.cloud.x, 1) check.eq(painted.ground.x, 1)
	check.eq(marks.dome, 1) check.eq(marks.ground, 0) check.eq(marks.cloud, nil, "a see-through piece leaves the mark of what is under it: a hill before the ground is not brighter, before the sky it is")
	check.eq(st.on, false) check.eq(st.clean, true) check.eq(st.cmp .. st.pass .. st.ref, "ALWAYSKEEP0", "given back")
	check.eq(quadKv["$linearwrite"], 1, "in the picture's own numbers, as the pieces") check.eq(quadKv["$gammacolorread"], 1) check.eq(st.blend, nil, "given back")
end)
check.run("the sun comes after the sky's pieces and before the brighter pass, and leaves the marks alone, whatever the last piece was", function()
	for _, times in ipairs({ 1, 1.5 }) do
		local t = table_()
		t.sky[3] = { mat = "roof", how = "solid", u = 0, v = 0, times = times, tris = TRI, second = true }
		go(t) local seen
		KH2Sora.TownFxSky = function(small) seen = { small, st.on, st.cmp, st.pass, st.noZ, st.write, st.fog } did("sun") end
		call("PostDraw2DSkyBox") check.eq(table.concat(order, " "):match("roof%S* (.*)$"), "sun x1.5000 wiped")
		check.eq(seen[1], 100) check.eq(seen[2], true) check.eq(seen[3] .. seen[4], "ALWAYSKEEP", "it writes no mark") check.eq(seen[5], true) check.eq(seen[6], false, "it writes no depth: the brighter pass would stop at it") check.eq(seen[7], 0)
		KH2Sora.TownGlowSky = function() return "glow" end order, st.on = {}, false call("PostDraw2DSkyBox") check.eq(seen[2], false, "no marks here then") check.eq(st.on, false)
	end
end)
check.run("the sky: more than twice takes two passes; once, none, or nonsense in the table: no pass", function()
	local t = table_() t.sky[1].times = 3 go(t) call("PostDraw2DSkyBox")
	check.eq(table.concat(order, " ", 3), "x2.0000 x1.5000 wiped")
	for _, bad in ipairs({ "x", 0 / 0, -1, 0, 99, 1 }) do t = table_() t.sky[1].times = bad go(t) call("PostDraw2DSkyBox") check.eq(#order, 3, tostring(bad)) check.eq(painted.dome.x, 1, tostring(bad)) end
	t = table_() t.sky[1].times = nil go(t) call("PostDraw2DSkyBox") check.eq(#order, 3) check.eq(painted.dome.x, 1)
	t = table_() t.sky[1].times, t.sky[2].times = 1, 2 go(t) call("PostDraw2DSkyBox") check.eq(#order, 3, "a see-through piece has no mark of its own")
end)
check.run("KH2's glow comes (cl_townglow.lua): the sky once, each piece as it is, no brighter pass; a room without it: the same", function()
	for _, how in ipairs({ "glow", "plain" }) do
		local t = table_()
		table.insert(t.sky, 2, { mat = "ground", how = "solid", u = 0, v = 0, times = 1, tris = TRI })
		go(t) KH2Sora.TownGlowSky = function() return how end call("PostDraw2DSkyBox")
		check.eq(table.concat(order, " "), "dome@0.000,0.000 ground@0.000,0.000 cloud@0.600,0.200 wiped") check.eq(painted.dome.x, 1) check.eq(painted.ground.x, 1) check.eq(painted.cloud.x, 1)
		KH2Sora.TownGlowSky = function() return "bright" end order = {} call("PostDraw2DSkyBox") check.eq(order[4], "x1.5000", "another view of the same picture") check.eq(marks.ground, 0)
	end
end)
check.run("the glow asks for its marks: the dome behind all else, then the near ground whatever is there; never a cloud", function()
	local t = table_()
	table.insert(t.sky, 2, { mat = "ground", how = "solid", u = 0, v = 0, times = 1, tris = TRI })
	go(t) st.fog, st.tone, st.depth = 0, Vector(1, 1, 1), true
	local z = {} local ignore = cam.IgnoreZ cam.IgnoreZ = function(v) z[#z + 1] = v ignore(true) end
	KH2Sora.TownSkyMark(false) check.eq(start[3] <= 0.001, true, "behind all else, however near the dome is") check.near(start[1].x, 3, 1e-9) check.eq(table.concat(order, " "):match("^%S+"):sub(1, 4), "dome") check.eq(#order, 1) check.eq(z[1], false) check.eq(z[2], false) check.eq(st.cam, 0)
	KH2Sora.TownSkyMark(true) check.eq(#order, 2) check.eq(order[2]:sub(1, 6), "ground") check.eq(z[3], true) check.eq(z[4], false) check.eq(st.cam, 0)
	cam.IgnoreZ = ignore KH2Sora.TownSkyOff() KH2Sora.TownSkyMark(false) check.eq(#order, 2, "no sky, no marks")
end)
check.run("an error in the brighter pass: the blending is given back too", function()
	go() failQuad = true call("PostDraw2DSkyBox")
	check.eq(st.on, false) check.eq(st.blend, nil) check.eq(st.fog, 7) check.eq(st.cam, 0) check.eq(st.noZ, false) check.eq(st.depth, false) check.eq(next(hooks.PostDraw2DSkyBox), nil)
end)
check.run("an error in the sky: said once, the sky goes, haze and light stay, the engine's state as it was", function()
	go() failDraw = true call("PostDraw2DSkyBox") call("PostDraw2DSkyBox")
	check.eq(st.fog, 7) check.eq(st.tone.x, 5) check.eq(st.cam, 0) check.eq(st.noZ, false) check.eq(st.depth, false)
	check.eq(next(hooks.PostDraw2DSkyBox), nil) check.eq(call("SetupWorldFog"), true) check.eq(KH2Sora.TownLight ~= nil, true)
	check.eq(#logs, 2) check.eq(logs[2]:find("TOWN sky", 1, true) ~= nil, true)
end)
check.run("the haze by the table's numbers, darker with the map", function()
	go() check.eq(call("SetupWorldFog"), true)
	check.eq(st.fog, 1) check.eq(st.from, 0) check.eq(st.to, 1000) check.near(st.most, 0.2, 1e-9) check.eq(st.colour, "100 50 20")
	dim = 0.5 call("SetupWorldFog") check.eq(st.colour, "50 25 10")
end)
local function veiled(sky)
	local t = table_()
	t.haze.ends = { 102, 153 }
	if not sky then t.sky = {} end
	return t
end
check.run("a room whose haze lies on all things: an even veil over what is there by then, in the picture's own numbers; the engine's haze from where it grows on", function()
	go(veiled()) call("SetupWorldFog") check.near(st.from, 400, 1e-9) check.eq(st.to, 1000) check.near(st.most, 1 - 102 / 153, 1e-9)
	st.fog, order = 1, {} KH2Sora.TownHazeOver()
	check.eq(table.concat(order, " "), "all x 0.600 0.600 0.600 + 0.157 0.078 0.031")
	check.eq(st.fog, 1) check.eq(st.blend, nil) check.eq(st.noZ, false) check.eq(st.depth, false) check.eq(st.cam, 0) check.eq(st.on or false, false)
	dim, order = 0.5, {} KH2Sora.TownHazeOver() check.eq(order[3], "+ 0.078 0.039 0.016", "a darker map has a darker haze")
	go() order = {} KH2Sora.TownHazeOver() check.eq(#order, 0, "no such room: nothing")
	KH2Sora.TownSkyOff() KH2Sora.TownHazeOver() check.eq(#order, 0)
end)
check.run("the veil and a room with a colour behind it: nothing stands there, so KH2 has no haze on it, nor on the sky before it", function()
	for _, sky in ipairs({ false, true }) do
		local t = veiled(sky) t.behind = { 0, 0, 0 }
		go(t) st.tone, order, start = Vector(1, 1, 1), {}, nil
		local far
		render.DrawQuadEasy = function(at, n, w, h)
			assert(using == quadMat and st.cam == 1 and st.blend == "0 1 0" and st.on and st.pass == "REPLACE" and st.cmp == "ALWAYS" and st.ref == 1 and st.depth and not st.write and not st.noZ, "it only marks, and only where nothing stands before it")
			far = { at.x - start[1].x, w, h, n.x }
			did("behind")
		end
		KH2Sora.TownHazeOver()
		check.eq(table.concat(order, " "), "behind but the sky x 0.600 0.600 0.600 + 0.157 0.078 0.031")
		check.eq(far[1] > 10000 and far[1] < start[4], true, "farther than all, nearer than the camera's end") check.eq(far[2] > 5 * far[1] and far[3] > 5 * far[1], true, "the widest view does not see past it") check.eq(far[4], -1)
		check.eq(st.on, false) check.eq(st.cam, 0) check.eq(st.depth, false) check.eq(st.blend, nil)
	end
	render.DrawQuadEasy = nil
end)
check.run("the veil and a sky: KH2's sky has no haze, so not where one sees it", function()
	go(veiled(true)) st.tone, order = Vector(1, 1, 1), {} KH2Sora.TownHazeOver()
	check.eq(table.concat(order, " "):gsub("dome@%S*", "dome"), "dome but the sky x 0.600 0.600 0.600 + 0.157 0.078 0.031")
	check.eq(marks.dome, 1) check.eq(st.on, false) check.eq(st.cam, 0) check.eq(st.depth, false) check.eq(st.noZ, false)
end)
check.run("an error in the veil: said once, it stays away, the engine's state as it was", function()
	go(veiled()) failQuad, st.fog = true, 1 KH2Sora.TownHazeOver() KH2Sora.TownHazeOver()
	check.eq(st.fog, 1) check.eq(st.blend, nil) check.eq(st.noZ, false) check.eq(st.depth, false) check.eq(#logs, 2) check.eq(logs[2]:find("TOWN haze", 1, true) ~= nil, true)
end)
check.run("an older table: what is missing is not there, no error", function()
	local t = table_() t.haze = nil go(t) check.eq(hooks.SetupWorldFog, nil) check.eq(KH2Sora.TownLight ~= nil, true) call("PostDraw2DSkyBox") check.eq(#order, 4)
	t = table_() t.light = nil go(t) check.eq(KH2Sora.TownLight, nil) check.eq(hooks.PrePlayerDraw, nil) check.eq(call("SetupWorldFog"), true)
	t = table_() t.sky = nil go(t) check.eq(hooks.PostDraw2DSkyBox, nil) check.eq(call("SetupWorldFog"), true)
	go({ v = 1 }) clean("nothing in it")
	go(table_(), {}) KH2Sora.TownLight(who(50, 50, 0)) check.eq(st.light, "101 90 80", "no light faces: all have the first colour")
end)
check.run("a picture of the sky that is not there: no sky, one line, the rest stays", function()
	load() badMat = "cloud" KH2Sora.TownSkyTake(table_(), GROUND, AT, function() end) KH2Sora.TownSkyOn()
	check.eq(hooks.PostDraw2DSkyBox, nil) check.eq(made, dead) check.eq(call("SetupWorldFog"), true) check.eq(logs[1]:find("cloud", 1, true) ~= nil, true)
	local t = table_() t.sky[2].tris = { 1, 2, 3 } go(t) check.eq(hooks.PostDraw2DSkyBox, nil) check.eq(made, dead)
	t = table_() t.sky[1].tris = { unpack(TRI) } t.sky[1].tris[5] = 0 / 0 go(t) check.eq(hooks.PostDraw2DSkyBox, nil)
end)
check.run("a player: the colour of the ground before his body, the engine's light after it", function()
	go() local p = who(50, 50, 0)
	check.eq(call("PrePlayerDraw", p), nil, "never an answer: he would not be drawn") check.eq(st.lit, true) check.eq(st.light, "104 90 80")
	check.eq(call("PostPlayerDraw", p), nil) check.eq(st.lit, false)
	call("PrePlayerDraw", who(500, 0, 0)) check.eq(st.light, "101 90 80", "no face: the first colour")
end)
check.run("he walks out of the light: eased, once a picture whatever is drawn of him; far from sight: at once", function()
	local t = table_() t.light[4] = { 180, 90, 80, 60 }
	go(t) local p = who(50, 50, 0) KH2Sora.TownLight(p) check.eq(st.light, "180 90 80")
	p.move(500, 0, 0) now, frame = now + 1 / 60, 2 KH2Sora.TownLight(p) check.eq(st.light, "164 90 80") KH2Sora.TownLight(p) check.eq(st.light, "164 90 80")
	now, frame = now + 2 / 60, 3 KH2Sora.TownLight(p) check.eq(st.light, "132 90 80")
	p.move(50, 50, 0) now, frame = now + 5, 4 KH2Sora.TownLight(p) check.eq(st.light, "180 90 80")
end)
check.run("Timeless River's clothes stay without colour in the town's coloured light, the beaten one's too; a white light stays as it is; everybody else has the ground's colour", function()
	local wears = {}
	local function sora(key) local p = who(50, 50, 0, { IsPlayer = function() return true end }) wears[p] = key return p end
	local function lit(e) check.eq(KH2Sora.TownLight(e), true) KH2Sora.TownUnlight() return st.light end
	go() KH2Sora.CostumeOf = function(p) return wears[p] or "none" end
	-- 104 90 80 by KH2's weights of a grey picture (core/fxgrey.lua), their sum counted as 1
	check.eq(lit(sora("wi")), "92 92 92") for _, k in ipairs({ "none", "nm", "xm", "tr" }) do check.eq(lit(sora(k)), "104 90 80", k) end
	check.eq(lit(who(50, 50, 0)), "104 90 80", "no player: not asked")
	check.eq(lit(who(50, 50, 0, { GetPly = function() return sora("wi") end })), "92 92 92", "beaten, he floats")
	check.eq(lit(who(50, 50, 0, { GetPly = function() return nil end })), "104 90 80", "whose is gone")
	local t = table_() for i = 1, 16 do t.light[i] = { 128, 128, 128, 60 } end
	go(t) KH2Sora.CostumeOf = function(p) return wears[p] or "none" end check.eq(lit(sora("wi")), "128 128 128", "as on any other map")
	local p = sora("wi") lit(p) wears[p] = "none" frame = frame + 1 check.eq(lit(p), "128 128 128") check.near(select(1, KH2Sora.TownDark(p)), 60 / 128, 1e-9, "his shadow is as dark as ever")
end)
check.run("on the glass platform of a boss fight its own light counts", function()
	go() KH2Sora.ArenaSkip = function() end st.lit = "arena"
	check.eq(KH2Sora.TownLight(who(50, 50, 0)), false) KH2Sora.TownUnlight() check.eq(st.lit, "arena")
	st.lit = false
end)
check.run("whoever hides a player after us: the light does not stay on", function()
	go() call("PrePlayerDraw", who(50, 50, 0)) call("PostDrawOpaqueRenderables") check.eq(st.lit, false)
end)
check.run("NPCs, NextBots and bosses: drawn as ever, in the ground's colour; off gives them back", function()
	go()
	local seen = {}
	local function said(n) return function(_, f) seen[#seen + 1] = n .. (st.lit and "+" or "-") .. tostring(f) end end
	local npc = who(50, 50, 0, { IsNPC = function() return true end, DrawModel = said("npc") })
	local bot = who(50, 50, 0, { IsNextBot = function() return true end, DrawModel = said("no"), Draw = said("bot"), DrawTranslucent = said("glass") })
	local boss = who(50, 50, 0, { kh2sora_boss = true, Draw = said("boss") })
	local prop, own = who(0, 0, 0, { GetClass = function() return "prop_physics" end }), function() end
	local other = who(0, 0, 0, { IsNPC = function() return true end, RenderOverride = own })
	local ply, ally = who(0, 0, 0, { IsPlayer = function() return true end }), who(0, 0, 0, { GetClass = function() return "kh2sora_bossally" end })
	all = { npc, bot, boss, prop, other, ply, ally }
	call("Think")
	check.eq(ply.RenderOverride, nil, "a player has his hooks") check.eq(ally.RenderOverride ~= nil, true)
	check.eq(prop.RenderOverride, nil) check.eq(other.RenderOverride, own, "another addon's stays")
	npc:RenderOverride(1) bot:RenderOverride(1) bot:RenderOverride(0x80000001) boss:RenderOverride(1)
	check.eq(table.concat(seen, " "), "npc+1 bot+1 glass+" .. tostring(0x80000001) .. " boss+1") check.eq(st.lit, false)
	bot.RenderOverride = own KH2Sora.TownSkyOff()
	check.eq(npc.RenderOverride, nil) check.eq(boss.RenderOverride, nil) check.eq(bot.RenderOverride, own) check.eq(other.RenderOverride, own) clean("off")
end)
check.run("how dark a figure's shadow is and how high he stands: the fourth number of his ground's colour of 128; nil outside the town", function()
	load() check.eq(KH2Sora.TownDark, nil)
	local t = table_() t.light[4][4] = 40 t.shade = { levels = { 2 } } go(t)
	local dark, level = KH2Sora.TownDark(who(50, 50, 0)) check.near(dark, 40 / 128, 1e-9) check.eq(level, 2)
	dark, level = KH2Sora.TownDark(who(500, 50, 0)) check.near(dark, 60 / 128, 1e-9) check.eq(level, 0)
	KH2Sora.TownSkyOff() check.eq(KH2Sora.TownDark, nil)
	t.light = nil go(t) check.eq(KH2Sora.TownDark, nil, "no colours in the table") KH2Sora.TownSkyOff()
end)
check.run("another day: the old sky is freed when the new one is taken", function()
	go() KH2Sora.TownSkyTake(table_(), GROUND, AT, function() end) check.eq(made, 4) check.eq(dead, 2) check.eq(count(), 0) KH2Sora.TownSkyOn() KH2Sora.TownSkyOff() clean("off")
end)
check.run("a boss whose own parts hang on it: the engine draws it again inside its draw, the light stays on for the part", function()
	go()
	local seen, boss, deep = nil, nil, false
	boss = who(50, 50, 0, { kh2sora_boss = true, Draw = function(s) if deep then return end deep = true s:RenderOverride(0) seen = st.lit deep = false end })
	all = { boss } call("Think") boss:RenderOverride(1)
	check.eq(seen, true) check.eq(st.lit, false)
	boss.Draw = function() error("boom", 0) end pcall(boss.RenderOverride, boss, 1) now = now + 0.01 call("Think") check.eq(st.lit, false, "a mistake of its own: off by the next picture")
	call("PrePlayerDraw", who(50, 50, 0)) call("PostPlayerDraw") check.eq(st.lit, false)
end)
check.run("Sora's parts (cl_parts.lua): the engine's extra run of the draw hooks for each of them finds the light held and leaves it; nothing is asked or made anew, on a boss's glass neither", function()
	-- (so these two hooks need not ask KH2Sora.PartsOf: tests/test_less_waste.lua)
	go() local p = who(50, 50, 0)
	local asked, where = 0, p.GetPos p.GetPos = function(s) asked = asked + 1 return where(s) end
	call("PrePlayerDraw", p) call("PostPlayerDraw", p) check.eq(st.lit, false)
	KH2Sora.PartsOf = p
	for part = 1, 4 do
		check.eq(KH2Sora.TownLight(p), true) st.light = "kept"
		local n = asked
		check.eq(call("PrePlayerDraw", p), nil) check.eq(call("PostPlayerDraw", p), nil)
		check.eq(st.lit, true, "part " .. part) check.eq(st.light, "kept", "not set again") check.eq(asked, n)
	end
	KH2Sora.TownUnlight() check.eq(st.lit, false) KH2Sora.PartsOf = nil
	KH2Sora.ArenaSkip = function() end st.lit = "arena" check.eq(KH2Sora.TownLight(p), false)
	call("PrePlayerDraw", p) call("PostPlayerDraw", p) check.eq(st.lit, "arena") KH2Sora.TownUnlight() check.eq(st.lit, "arena") st.lit = false
end)
check.run("another addon wraps our draw of an NPC and the town goes: drawn as ever, no error", function()
	go()
	local n = 0
	local npc = who(50, 50, 0, { IsNPC = function() return true end, DrawModel = function() n = n + 1 end })
	all = { npc } call("Think")
	local ours = npc.RenderOverride
	npc.RenderOverride = function(s, f) ours(s, f) end
	KH2Sora.TownSkyOff() npc:RenderOverride(1) check.eq(n, 1) check.eq(st.lit, false)
	KH2Sora.TownSkyTake({ v = 1 }, GROUND, AT, function() end) npc:RenderOverride(1) check.eq(n, 2, "a table without colours")
end)
check.run("the ground of an older build: its light faces have no number, and the log says so", function()
	go(nil, { light = { { 1, 0, 0, 0, -4, 100, 0, -4, 100, 100, -4, 0, 100, -4 } } }) check.eq(logs[1]:find("older build", 1, true) ~= nil, true)
	go() check.eq(logs[1]:find("older build", 1, true), nil) go(nil, {}) check.eq(logs[1]:find("older build", 1, true), nil)
end)

check.run("near a passage: the haze of both areas mixed, by numbers that change on the way; also when only one of them has any", function()
	go() local function fog() st.to, st.most = nil, nil call("SetupWorldFog") return st.to, st.most end
	local near = {} KH2Sora.TownSkyTake({ haze = { r = 0, g = 0, b = 0, near = 0, far = 3000, ends = { 102, 255 } } }, nil, AT, function() end, near)
	check.eq(fog(), 1000) KH2Sora.TownSkyMix(near.sky, 0.25) local to, most = fog() check.near(to, 1 / (0.75 / 1000 + 0.25 / 3000), 1e-6) check.near(most, 0.2 + 0.4 * 0.25, 1e-9)
	local n, add, remove = 0, hook.Add, hook.Remove hook.Add, hook.Remove = function(...) n = n + 1 add(...) end, function(...) n = n + 1 remove(...) end
	for i = 1, 9 do KH2Sora.TownSkyMix(near.sky, i / 20) end check.eq(n, 0, "no hook is touched in every frame") hook.Add, hook.Remove = add, remove
	KH2Sora.TownSkyMix(near.sky, 0) check.eq(fog(), 1000) KH2Sora.TownSkyMix(near.sky, 0.5) KH2Sora.TownSkyMix(nil, 0) check.eq(fog(), 1000)
	local none = {} KH2Sora.TownSkyTake({}, nil, AT, function() end, none) KH2Sora.TownSkyShow(none.sky) check.eq(fog(), nil)
	KH2Sora.TownSkyMix(near.sky, 0.5) to, most = fog() check.near(to, 3000, 1e-6) check.near(most, 0.3, 1e-9) KH2Sora.TownSkyMix(nil, 0) check.eq(fog(), nil)
	KH2Sora.TownSkyMix(near.sky, 0.5) KH2Sora.TownSkyFree(near.sky) check.eq(fog(), nil, "the other one is gone") KH2Sora.TownSkyOff() check.eq(next(hooks.SetupWorldFog), nil)
end)
check.run("near a passage's middle a figure's colour is on the way to the other area's, so it does not flip there", function()
	go() local a = who(50, 50, 0) local own = { KH2Sora.TownDark(a) }
	local dim = {} for i = 1, 16 do dim[i] = { 0, 0, 0, 0 } end
	local near = {} KH2Sora.TownSkyTake({ light = dim }, GROUND, AT, function() end, near)
	local mine = {} KH2Sora.TownSkyTake(table_(), GROUND, AT, function() end, mine)
	KH2Sora.TownSkyOf = function() return mine.sky, near.sky, 0.25 end
	check.near(KH2Sora.TownDark(who(50, 50, 0)), own[1] * 0.75, 1e-9) check.eq(select(2, KH2Sora.TownDark(who(50, 50, 0))), own[2])
	KH2Sora.TownSkyOf = function() return mine.sky, near.sky, 0 end check.near(KH2Sora.TownDark(who(50, 50, 0)), own[1], 1e-9)
	KH2Sora.TownSkyOf = function() return mine.sky, nil end check.near(KH2Sora.TownDark(who(50, 50, 0)), own[1], 1e-9) KH2Sora.TownSkyOf = nil KH2Sora.TownSkyOff()
end)
