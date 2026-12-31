-- cl_bosstrail.lua (D-BOSS-162, D-BOSS-478): what is drawn, kept and marked, picture by picture (GMod faked)
local check = require("lib.check")
local hooks, log, conv, target, marks, scene, g, logs, boom
local function did(s) log[#log + 1] = s end
_G.MATERIAL_TRIANGLES, _G.MATERIAL_FOG_NONE = 2, 0
for i, k in ipairs({ "STENCIL_ALWAYS", "STENCIL_EQUAL", "STENCIL_KEEP", "STENCIL_REPLACE", "BLEND_ZERO", "BLEND_ONE", "BLEND_SRC_ALPHA", "BLENDFUNC_ADD" }) do _G[k] = i end
_G.Vector = function(x, y, z) return { x = x, y = y, z = z, SetUnpacked = function(s, a, b, c) s.x, s.y, s.z = a, b, c end } end
_G.EyePos, _G.EyeAngles = function() return { x = 0, y = 0, z = 0 } end, function() return { p = 0, y = 0, r = 0 } end
_G.GetConVar = function(n) check.eq(n, "kh2sora_screen_smear") return { GetBool = function() return conv end } end
_G.hook = { Add = function(ev, id, f) check.eq(id, "kh2sora_bosstrail") hooks[ev] = f end }
_G.ScrW, _G.ScrH = function() return 1000 end, function() return 500 end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.GetRenderTarget = function(n) return { n = n:match("trail(%d)") } end
_G.CreateMaterial = function() return { SetTexture = function(s, _, t) s.t = t.n end, IsError = function() return false end } end
_G.surface = { SetDrawColor = function() end, DrawRect = function() end }
local open, stencil, blend, flat, tone, corners, alpha = 0, false, nil, 0, 7, 0, 0
_G.cam = { Start2D = function() flat = flat + 1 end, End2D = function() flat = flat - 1 end }
_G.mesh = { Begin = function(_, n) open = open + 1 corners = 0 alpha = 0 mesh.n = n end, Position = function() end, TexCoord = function() end, AdvanceVertex = function() corners = corners + 1 end,
	Color = function(_, _, _, a) check.eq(a >= 0 and a <= 255, true) alpha = math.max(alpha, a) if boom then error("boom") end end,
	End = function() open = open - 1 if boom then return end check.eq(corners, mesh.n * 3) check.eq(flat, 1) did((stencil and "light" or "trail") .. mesh.t .. ":" .. math.floor(alpha)) end }
_G.render = setmetatable({ GetRenderTarget = function() return target end, CopyRenderTargetToTexture = function(t) did("keep" .. t.n) end, SetMaterial = function(m) mesh.t = m.t end,
	SetStencilEnable = function(v) stencil = v end, OverrideBlend = function(v, a, b) blend = v and { a, b } or nil end, GetToneMappingScaleLinear = function() return 7 end, SetToneMappingScaleLinear = function(v) tone = v end,
	GetFogMode = function() return 1 end, GetViewSetup = function() return { origin = EyePos(), angles = EyeAngles(), fov = 90, aspect = 2, width = 1000, height = 500 } end }, { __index = function() return function() end end })
local function start()
	local t = { sides = 4, across = -0.8, into = -0.6, rings = { { 1, 5, 0 }, { 2, 4, 1 }, { 4, 2, 1 } }, steps = {} }
	for i = 1, 24 do t.steps[i] = { -0.1, i > 22 and 0 or 0.5 } end
	return { smear = 280, len = 300, trail = t }
end
local function load(s)
	hooks, log, logs, conv, target, marks, scene, g, boom = {}, {}, {}, true, nil, false, s or start(), 0, false
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, BossTrail = function() if scene then return scene, g, 50 end end, ArenaShine = function() did("mark") mesh.t = 9 return marks end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_bosstrail.lua"))()
end
local function picture(at)
	g, log = at, {}
	hooks.PreDrawEffects(false, false)
	check.eq(open, 0) check.eq(stencil, false) check.eq(blend, nil) check.eq(flat, 0) check.eq(tone, 7)
	return table.concat(log, " ")
end
local A = math.floor(0.75 * 255) -- (2 - 0.5) 0.5

check.run("nothing before its time; two frames before it the picture is kept, then each shows the one before", function()
	load()
	check.eq(picture(200), ""); check.eq(picture(278), "keep0"); check.eq(picture(279), "keep1")
	check.eq(picture(280), "trail1:" .. A .. " mark keep0"); check.eq(picture(281), "trail0:" .. A .. " mark keep1")
	check.eq(picture(304), ""); check.eq(#logs, 0, tostring(logs[1]))
end)

check.run("more pictures than KH2's 60: all of one frame show the same one, one is kept a frame", function()
	load() picture(279)
	check.eq(picture(280), "trail0:" .. A .. " mark keep1"); check.eq(picture(280.5), "trail0:" .. A .. " mark"); check.eq(picture(281), "trail1:" .. A .. " mark keep0")
end)

check.run("fewer: the one before is older, and weaker by as much", function()
	load() picture(278)
	check.eq(picture(280), "trail0:" .. math.floor(0.75 ^ 2 * 255) .. " mark keep1")
end)

check.run("the marked places get it once more as light; twice as many frames, three times", function()
	load() marks = true picture(279)
	check.eq(picture(280), "trail0:" .. A .. " mark light0:" .. A .. " keep1")
	local got = picture(282)
	check.eq(select(2, got:gsub("light1", "")), 2, got) -- 3 x 0.5625 = 1 + 0.69
end)

check.run("no room of KH2's on the screen, or an older one: no light", function()
	load() KH2Sora.ArenaShine = nil picture(279)
	check.eq(picture(280), "trail0:" .. A .. " keep1")
end)

check.run("not with the smeared picture off, not in a mirror's picture, not after he skipped, not with an older build's scene", function()
	load() conv = false check.eq(picture(279), "") check.eq(picture(280), "")
	load() picture(279) target = {} check.eq(picture(280), "") target = nil
	load() picture(279) scene = nil check.eq(picture(280), "") scene = start() check.eq(picture(281), "keep0", "begins anew")
	local s = start() s.trail = nil load(s) check.eq(picture(279), "") check.eq(picture(280), "")
	s = start() s.trail.sides = nil load(s) check.eq(picture(280), "") check.eq(#logs, 0)
end)

check.run("the last two of KH2's frames are clear: nothing is drawn", function()
	load() picture(301) check.eq(picture(302), "keep1")
end)

check.run("an error: one line, all is given back, and no more of it in this scene", function()
	load() picture(279) boom = true check.eq(picture(280), "") boom = false
	check.eq(#logs, 1) check.eq(picture(281), "") check.eq(#logs, 1)
end)
