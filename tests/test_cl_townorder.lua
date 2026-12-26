-- cl_townorder.lua: in which order a picture of Twilight Town is put together, whatever the engine sorts, whoever loaded first and whoever stops a hook.
-- User, 2026-12-25: Data Axel on the open Sandlot, "you can see the flags through axel's flames"
local check = require("lib.check")
local hooks, did, many, tint, rt, eye, yaw, frame
_G.CLIENT, _G.render = true, { GetRenderTarget = function() return rt end, SetColorModulation = function(r) tint = r end, SetBlend = function() end }
_G.hook = { Add = function(e, n, f) hooks[e] = hooks[e] or {} hooks[e][n] = f end, Remove = function(e, n) (hooks[e] or {})[n] = nil end }
_G.EyePos, _G.EyeAngles, _G.FrameNumber, _G.ScrW = function() return eye end, function() return { p = 0, y = yaw, r = 0 } end, function() return frame end, function() return 1920 end
local function load()
	hooks, did, many, rt, eye, yaw, frame = {}, {}, nil, nil, { x = 0, y = 0, z = 0 }, 0, 1
	_G.KH2Sora = { Town = { HOME = 1 }, TownPicture = { single = function() return {} end }, Log = function(f, ...) did[#did + 1] = f:format(...) end,
		TownDraw = function(pass, n) did[#did + 1] = pass .. n if pass == "alpha" then check.eq(tint, 1, "the last thing's colour is not the town's") end end,
		TownShadePre = function() did[#did + 1] = "silhouettes" end, TownFxSmoke = function() did[#did + 1] = "smoke" end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_townorder.lua"))()
end
local O = function() return KH2Sora.TownOrder end
local function solid(...) for _, n in ipairs({ ... }) do KH2Sora.TownDraw("solid", n) O().solid(n) end end
local function alpha(...) for _, n in ipairs({ ... }) do O().alpha(n) end end
local function pre(a, b, c) tint = 0.2 for _, f in pairs(hooks.PreDrawTranslucentRenderables or {}) do check.eq(f(a or false, b or false, c or false), nil, "it stops nobody") end end
local function wall() if not O().late(function() did[#did + 1] = "wall" end) then did[#did + 1] = "wall now" end end
local function text() local t = table.concat(did, " ") did = {} return t end

check.run("no town in the picture: no hook, and nobody waits", function()
	load() check.eq(next(hooks), nil) wall() O().first(false, false, false) check.eq(text(), "wall now")
end)

check.run("the hook lives as long as the town's picture; who has not the build has none", function()
	load() solid(1) check.eq(next(hooks.PreDrawTranslucentRenderables) ~= nil, true) O().off() O().off() check.eq(next(hooks.PreDrawTranslucentRenderables), nil) wall() check.eq(text(), "solid1 wall now")
	solid(1) pre() check.eq(text(), "solid1 silhouettes alpha1 smoke", "back again") load() KH2Sora.TownPicture.single = function() return nil end solid(1) alpha(1) check.eq(next(hooks), nil) check.eq(text(), "solid1 silhouettes alpha1 smoke")
end)

check.run("all solid things, the silhouettes, the town's see-through things, its smoke, the wall of fire, then the engine's see-through things and the effects", function()
	load()
	for _ = 1, 3 do
		solid(1) wall() check.eq(text(), "solid1", "the wall waits")
		pre() did[#did + 1] = "sprite" alpha(1) O().first(false, false, false) did[#did + 1] = "effects"
		check.eq(text(), "silhouettes alpha1 smoke wall sprite effects", "each once")
	end
end)

check.run("this map has no 3D sky: GMod calls the main picture a sky there ; the depth's own pass and a 3D sky's are none", function()
	load() solid(1) wall() pre(false, true, false) check.eq(text(), "solid1 silhouettes alpha1 smoke wall")
	solid(1) pre(true, false, false) check.eq(text(), "solid1") alpha(1) check.eq(text(), "silhouettes alpha1 smoke", "as before: when the engine asks")
	solid(1) pre(false, true, true) check.eq(text(), "solid1") pre(false, false, false) check.eq(text(), "silhouettes alpha1 smoke")
end)

check.run("a passage: the area behind it first, the one he is in over it, whatever the engine sorts", function()
	for _, turn in ipairs({ { 1, 2 }, { 2, 1 } }) do
		load() KH2Sora.TownMany = { shown = 1, beside = 2 } solid(turn[1], turn[2], 3) wall() pre() alpha(turn[2], turn[1], 3)
		check.eq(text(), ("solid%d solid%d solid3 silhouettes alpha2 alpha3 alpha1 smoke wall"):format(turn[1], turn[2]))
		KH2Sora.TownMany.shown, KH2Sora.TownMany.beside = 2, 1 solid(1, 2, 3) pre() check.eq(text(), "solid1 solid2 solid3 silhouettes alpha1 alpha3 alpha2 smoke")
	end
end)

check.run("another addon stops the hook: the town comes when the engine asks for it, the wall after the last of it", function()
	load() KH2Sora.TownMany = { shown = 1, beside = 2 } solid(1, 2) wall() alpha(2) check.eq(text(), "solid1 solid2 silhouettes alpha2") alpha(1) check.eq(text(), "alpha1 smoke wall") O().first(false, false, false) check.eq(text(), "")
	-- and if that does not come either (the see-through pass is stopped): before the first effect
	solid(1, 2) wall() O().first(true, false, false) check.eq(text(), "solid1 solid2") O().first(false, false, false) O().first(false, false, false) check.eq(text(), "silhouettes alpha2 alpha1 smoke wall")
end)

check.run("a mirror, then the screen: each picture has all of it; a picture that was cut off leaves nothing behind", function()
	load() solid(1) pre() alpha(1) solid(1) wall() pre() alpha(1) check.eq(text(), "solid1 silhouettes alpha1 smoke solid1 silhouettes alpha1 smoke wall")
	solid(1) wall() check.eq(text(), "solid1") solid(1) pre() check.eq(text(), "solid1 silhouettes alpha1 smoke", "that wall was for the other picture")
	pre() O().first(false, false, false) check.eq(text(), "", "a picture without the town in it") wall() check.eq(text(), "wall now")
end)

check.run("a view inside a view (another addon renders one between the town's solid and see-through part): neither loses anything", function()
	for _, how in ipairs({ "a picture of its own", "the screen, from elsewhere", "the screen, looking elsewhere" }) do
		load() solid(1) wall() local outer = KH2Sora.TownView
		if how == "a picture of its own" then rt = {} elseif how == "the screen, from elsewhere" then eye = { x = 9, y = 0, z = 0 } else yaw = 90 end
		check.eq(O().late(function() end), nil, "nothing to wait for: the town is not in that one yet") solid(1) check.eq(KH2Sora.TownView ~= outer, true) pre() alpha(1) O().first(false, false, false) check.eq(text(), "solid1 solid1 silhouettes alpha1 smoke", how)
		rt, eye, yaw = nil, { x = 0, y = 0, z = 0 }, 0 pre() check.eq(KH2Sora.TownView, outer) alpha(1) O().first(false, false, false) check.eq(text(), "silhouettes alpha1 smoke wall", how .. ": and the outer one")
	end
	-- many that were cut off, the camera on its way: nothing piles up, nothing of theirs is drawn
	load() for i = 1, 50 do frame, eye = i, { x = i, y = 0, z = 0 } solid(1) wall() end text() frame, eye = 51, { x = 3, y = 0, z = 0 } pre() check.eq(text(), "", "an old picture's place") solid(1) pre() check.eq(text(), "solid1 silhouettes alpha1 smoke")
end)

check.run("a room's even haze lies on GMod's see-through things too, not on our effects nor on the smoke", function()
	load() local drew = KH2Sora.TownDraw KH2Sora.TownDraw = function(pass, n) drew(pass, n) if pass == "alpha" then O().haze() end end KH2Sora.TownHazeOver = function() did[#did + 1] = "haze" end
	KH2Sora.TownHazeEven = function() return true end
	solid(1) wall() pre() did[#did + 1] = "sprite" alpha(1) O().first(false, false, false) O().first(false, false, false) check.eq(text(), "solid1 silhouettes alpha1 wall sprite haze smoke")
	KH2Sora.TownHazeEven = function() return false end solid(1) pre() O().first(false, false, false) check.eq(text(), "solid1 silhouettes alpha1 smoke", "none here")
	KH2Sora.TownHazeEven = function() return true end solid(1) O().first(false, false, false) check.eq(text(), "solid1 silhouettes alpha1 haze smoke", "the see-through pass was stopped")
	KH2Sora.TownDraw = drew solid(1) pre() O().first(false, false, false) check.eq(text(), "solid1 silhouettes alpha1 smoke", "a boss's glass: the town drew nothing")
end)

check.run("each effect hook of ours asks for it first, before the glass platform is laid (else the town's windows would lie on the glass)", function()
	local names = {}
	for _, n in ipairs({ "cl_fx", "cl_bossfx", "cl_limit", "cl_magic", "cl_shots", "cl_smear", "cl_arena", "cl_townfx", "cl_drawhook", "cl_fxcolor" }) do
		local f = assert(io.open("addon/kh2sora/lua/kh2sora/" .. n .. ".lua", "rb")) local src = f:read("*a") f:close()
		for body in src:gmatch('hook%.Add%("PostDrawTranslucentRenderables", "[%w_]+", function%(depth, sky, sky3d%)\r?\n(.-)\r?\nend%)') do
			if body:find("ArenaDraw", 1, true) then names[#names + 1] = n check.eq(body:match("^%s*(.-)%s*%-%- "), "if KH2Sora.TownOrder then KH2Sora.TownOrder.first(depth, sky, sky3d) end", n) end
		end
	end
	check.eq(table.concat(names, " "), "cl_fx cl_bossfx cl_limit cl_magic cl_shots cl_smear")
end)

check.run("each view has a number of its own: who makes something once for a view asks for it", function()
	load() solid(1) local a = KH2Sora.TownView pre() alpha(1) check.eq(KH2Sora.TownView, a) solid(1) check.eq(KH2Sora.TownView ~= a, true)
end)

check.run("an error in what waited: one line, the others are drawn, the next picture has all of it", function()
	load() local function boom() error("boom") end solid(1) O().late(boom) wall() pre() local t = text() check.eq(t:find("boom", 1, true) ~= nil, true) check.eq(t:sub(-4), "wall")
	for _ = 1, 3 do solid(1) O().late(boom) pre() end check.eq(text():find("boom", 1, true), nil, "said once")
end)
