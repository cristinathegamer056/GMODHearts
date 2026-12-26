-- cl_facesize.lua: how many points of the screen a unit has at a player or boss, from the last picture's view
local check = require("lib.check")
local hooks = {}
_G.CLIENT, _G.KH2Sora = true, {}
_G.hook = { Add = function(n, _, f) hooks[n] = f end }
_G.ScrW = function() return 1920 end
dofile("addon/kh2sora/lua/kh2sora/cl_facesize.lua")
local function at(x, y, z) return { x = x, y = y, z = z } end
local function who(p, s) return { GetPos = function() return p end, GetModelScale = function() return s or 1 end } end
check.run("before the first picture: not known", function() check.eq(KH2Sora.FacePixels(who(at(0, 0, 0))), nil) end)
check.run("by distance and lens", function()
	hooks.RenderScene(at(100, 0, 60), nil, 90)
	check.near(KH2Sora.FacePixels(who(at(0, 0, 0))), 9.6, 0.01)
	hooks.RenderScene(at(200, 0, 60), nil, 90); check.near(KH2Sora.FacePixels(who(at(0, 0, 0))), 4.8, 0.01)
	hooks.RenderScene(at(200, 0, 60), nil, 30); check.near(KH2Sora.FacePixels(who(at(0, 0, 0))), 17.9, 0.1, "a camera's zoom")
end)
check.run("from the nearest point between his feet and the top of his head; never endless", function()
	hooks.RenderScene(at(0, 0, 170), nil, 90); check.near(KH2Sora.FacePixels(who(at(0, 0, 0))), 9.6, 0.01, "from above: 100 over a head at 70")
	hooks.RenderScene(at(0, 0, 240), nil, 90); check.near(KH2Sora.FacePixels(who(at(0, 0, 0), 2)), 9.6, 0.01, "twice as tall")
	hooks.RenderScene(at(0, 0, 30), nil, 90); local n = KH2Sora.FacePixels(who(at(0, 0, 0))); check.eq(n < 1e4, true)
end)
