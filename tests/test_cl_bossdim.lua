-- cl_bossdim.lua (Data Axel plan Task 19) under small stubs, with the real cl_limit.lua: how dark the map is in a boss's storm, on whose screen, and that it is gone
-- with the fight. The light's numbers are Data Axel's (DATA his script L8996, L9506: 80 of 128 in 60 GFR, back in 30).
local check = require("lib.check")
local OP = require("kh2sora.core.bossfxnet").OP

local now, hooks, painted, me, broken
_G.CLIENT = true
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.gone end
_G.LocalPlayer = function() return me end
_G.UnPredictedCurTime = function() return now end
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.GetConVar = function() return { GetBool = function() return true end } end
_G.CreateClientConVar = _G.GetConVar
_G.CreateMaterial = function() return {} end
_G.BLEND_ZERO, _G.BLEND_SRC_COLOR, _G.BLENDFUNC_ADD, _G.IN_USE = 0, 1, 2, 32
_G.Color, _G.Vector = function(...) return { ... } end, function(...) return { ... } end
_G.render = { OverrideBlend = function() end, GetRenderTarget = function() end }
_G.cam = { Start2D = function() if broken then error("no screen") end end, End2D = function() end }
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
_G.surface = { SetMaterial = function() end, SetDrawColor = function(r, g, b) painted = { r, g, b } end, DrawTexturedRect = function() end }

local logs
local function fresh()
	now, hooks, painted, broken, logs = 100, {}, nil, false, {}
	me = { boss = nil }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, BossOf = function(p) local b = p.boss; return IsValid(b) and b or nil end, BossDrawnTime = function() return now end }
	dofile("addon/kh2sora/lua/kh2sora/cl_limit.lua")
	dofile("addon/kh2sora/lua/kh2sora/cl_bossdim.lua")
end
local function light(t, handle, c, n) return { op = OP.light, handle = handle, t = t, r = c, g = c, b = c, n = n, out = false } end
local function out(t, handle, n) return { op = OP.light, handle = handle, t = t, r = 128, g = 128, b = 128, n = n, out = true } end
local function dark(t) -- of 128, at that time; 128 = as it is
	now = t
	local r, g, b = KH2Sora.MapDim()
	if not r then return 128 end
	check.eq(g, r); check.eq(b, r)
	return r * 128
end
local G = 1 / 60

check.run("the storm: 128 to 80 in 60 GFR, stays, back in 30; counted from the light's own KH2 frame", function()
	fresh()
	local b = {}; me.boss = b
	check.eq(dark(100), 128)
	KH2Sora.BossDimEvents(b, { light(101, 1, 80, 60) })
	check.eq(dark(100.99), 128, "not before he is drawn there")
	check.near(dark(101 + 30 * G), 104, 1e-6); check.near(dark(101 + 60 * G), 80, 1e-6); check.near(dark(108), 80, 1e-6)
	KH2Sora.BossDimEvents(b, { out(109, 1, 30) })
	check.near(dark(109 + 15 * G), 104, 1e-6); check.near(dark(109 + 29 * G), 80 + 48 * 29 / 30, 1e-6)
	check.eq(dark(109 + 30 * G), 128); check.eq(KH2Sora.MapDim(), nil, "nothing to draw")
end)

check.run("both in one long frame, and one after the other in one message", function()
	fresh()
	local b = {}; me.boss = b
	KH2Sora.BossDimEvents(b, { light(101, 1, 80, 60), out(101 + 30 * G, 1, 30) })
	check.near(dark(101 + 45 * G), 116, 1e-6, "it goes from where it was"); check.eq(dark(103), 128)
end)

check.run("several lights at once: each has its own weight and all are multiplied (EXE); one that goes leaves the others", function()
	fresh()
	local b = {}; me.boss = b
	-- DATA Sephiroth's script: 96 in 30 from his last phase to the end, over it the Flash's 48 in 10
	KH2Sora.BossDimEvents(b, { light(101, 1, 96, 30) }); check.near(dark(103), 96, 1e-6)
	KH2Sora.BossDimEvents(b, { light(104, 2, 48, 10) }); check.near(dark(104), 96, 1e-6, "no jump"); check.near(dark(104 + 5 * G), 96 * 88 / 128, 1e-6); check.near(dark(105), 96 * 48 / 128, 1e-6)
	KH2Sora.BossDimEvents(b, { out(106, 2, 10) }); check.near(dark(108), 96, 1e-6, "the last phase stays dark")
	KH2Sora.BossDimEvents(b, { light(109, 3, 40, 10) }); check.near(dark(110), 30, 1e-6)
	KH2Sora.BossDimEvents(b, { out(111, 1, 30) }); check.near(dark(113), 40, 1e-6)
	KH2Sora.BossDimEvents(b, { out(114, 3, 0) }); check.eq(dark(114 + 1.01 * G), 128, "0, 1 or 2 GFR = the next frame (EXE)"); check.eq(KH2Sora.MapDim(), nil)
	KH2Sora.BossDimEvents(b, { out(115, 9, 30) }); check.eq(dark(116), 128, "the end of a light this player never had")
end)

-- EXE: each light has its own way in and out, and the map's colour is multiplied with all of them
check.run("lights that overlap: every one counts, each comes and goes by itself (Sephiroth from 30 % on: 96, in his Flash 96 x 48)", function()
	fresh()
	local b = {}; me.boss = b
	KH2Sora.BossDimEvents(b, { light(101, 1, 96, 30) }); check.near(dark(103), 96, 1e-6)
	KH2Sora.BossDimEvents(b, { light(104, 2, 48, 10) }); check.near(dark(104), 96, 1e-6, "no jump"); check.near(dark(104 + 5 * G), 96 * 88 / 128, 1e-6); check.near(dark(105), 36, 1e-6)
	KH2Sora.BossDimEvents(b, { out(106, 2, 10) }); check.near(dark(108), 96, 1e-6, "the Flash is over, the last phase is not")
	-- his Block: the act that begins has a light of its own while the last one's still goes
	KH2Sora.BossDimEvents(b, { light(110, 3, 48, 10) }); check.near(dark(111), 36, 1e-6)
	KH2Sora.BossDimEvents(b, { out(112, 3, 10), light(112, 4, 48, 10) }); check.near(dark(112 + 5 * G), 96 * (88 / 128) ^ 2, 1e-6); check.near(dark(113), 36, 1e-6)
	KH2Sora.BossDimEvents(b, { out(114, 1, 0) }); check.near(dark(114 + 1.01 * G), 48, 1e-6, "0, 1 or 2 GFR = the next frame (EXE)")
	KH2Sora.BossDimEvents(b, { out(115, 9, 30), out(115, 4, 10) }); check.eq(dark(116), 128, "the end of one nobody has: nothing")
end)

check.run("Meteor's violet: each colour for itself, on top of the dark of the last phase", function()
	fresh()
	local b = {}; me.boss = b
	local v = light(103, 2, 0, 60); v.r, v.g, v.b = 64, 48, 80
	KH2Sora.BossDimEvents(b, { light(101, 1, 96, 30), v })
	now = 105; local r, g, bl = KH2Sora.BossDim()
	check.near(r, 48, 1e-6); check.near(g, 36, 1e-6); check.near(bl, 60, 1e-6)
end)

check.run("the dark of the last phase outlives a picture without his fight (a full update), not the end of it", function()
	fresh()
	local b = {}; me.boss = b
	KH2Sora.BossDimEvents(b, { light(101, 1, 96, 30) }); check.near(dark(103), 96, 1e-6)
	me.boss = nil; check.eq(dark(103 + G), 128); check.eq(dark(103 + 3 * G), 128)
	me.boss = b; check.near(dark(103 + 4 * G), 96, 1e-6, "here again: it was sent only once")
	me.boss = nil; dark(104); dark(104.6); me.boss = b; check.eq(dark(104.7), 128, "half a second without it: over")
end)

check.run("Sephiroth beaten, or the last fighter: he is out at once, his light goes as KH2's: 30 GFR into the end scene; it stays for the game over. Axel's too; a boss without a row: gone at once", function()
	for _, how in ipairs({ "won", "lost" }) do
		for name, stays in pairs({ sephiroth = true, axel = true, somebody = false }) do
			fresh()
			local b, scene, down = { GetBossName = function() return name end }, nil, 0
			KH2Sora.BossScene = function(p) check.eq(p, me); return scene end
			KH2Sora.DownT0 = function() return down end
			me.boss = b
			KH2Sora.BossDimEvents(b, { light(101, 1, 96, 30) }); check.near(dark(103), 96, 1e-6)
			me.boss = nil
			if how == "won" then
				scene = 0; KH2Sora.BossDimEvents(b, { out(103, 1, 30) })
				check.near(dark(103 + 15 * G), stays and 112 or 128, 1e-6, name); check.eq(dark(104), 128)
				if stays then
					fresh(); KH2Sora.BossScene = function() return 5 end
					KH2Sora.BossDimEvents(b, { light(101, 1, 96, 30) }); check.eq(dark(103), 128, "only one who had it: a light of a scene he comes into is not his")
				end
			else
				down = 103; check.near(dark(103.5), stays and 96 or 128, 1e-6, name); check.near(dark(106), stays and 96 or 128, 1e-6)
				-- KH2's game over is slow, his light's way out with it: 8 GFR at full speed, then a tenth
				b.GetSlow = function() return 106 end
				KH2Sora.BossDimEvents(b, { out(106, 1, 10) })
				if stays then check.near(dark(106 + 18 * G), 96 + 32 * 0.9, 1e-6); check.eq(dark(106 + 30 * G), 128) end
				down = 0; check.eq(dark(107), 128)
			end
		end
	end
end)

check.run("gone at once when the fight ends in the dark: he is removed, the map cleaned, this player out, the fight won; a new fight begins bright", function()
	for _, how in ipairs({ "removed", "out" }) do
		fresh()
		local b = {}; me.boss = b
		KH2Sora.BossDimEvents(b, { light(101, 1, 80, 60) }); check.near(dark(103), 80, 1e-6)
		if how == "removed" then b.gone = true else me.boss = nil end
		check.eq(dark(103 + G), 128, how)
		local c = how == "removed" and {} or b; me.boss = c
		check.eq(dark(104), 128, "and it does not come back"); KH2Sora.BossDimEvents(c, { out(105, 1, 30) }); check.eq(dark(105.1), 128)
		KH2Sora.BossDimEvents(c, { light(106, 2, 80, 60) }); check.near(dark(108), 80, 1e-6)
	end
end)

check.run("only on his fighters' screens; other records and Roxas' fight change nothing", function()
	fresh()
	local b, other = {}, {}
	KH2Sora.BossDimEvents(b, { light(101, 1, 80, 60) }); check.eq(dark(103), 128, "a watcher")
	me.boss = other; KH2Sora.BossDimEvents(b, { light(103, 1, 80, 60) }); check.eq(dark(105), 128, "another boss's fighter")
	KH2Sora.BossDimEvents(other, { { op = OP.bind, handle = 1, t = 105, id = 3 }, { op = OP.face, handle = 0, t = 105, id = 33, on = true } }); check.eq(dark(107), 128)
	me = nil; KH2Sora.BossDimEvents(b, { light(108, 1, 80, 60) }); check.eq(dark(110), 128, "no player yet")
end)

check.run("on the map: painted before anything else is in the picture; with a Limit both count; a paint that fails drops this light with one line, the next one counts again", function()
	fresh()
	local b = {}; me.boss = b
	local pre = hooks["PreDrawOpaqueRenderables/kh2sora_limit_dim"]
	pre(false, false, false); check.eq(painted, nil)
	KH2Sora.BossDimEvents(b, { light(101, 1, 80, 60) }); now = 103
	pre(true, false, false); pre(false, true, true); pre(false, false, true); pre(false, true); check.eq(painted, nil, "not into the depth pass or the 3D sky (or an older GMod's two words)")
	pre(false, true, false); check.eq(painted[1], 160, "a map without a 3D sky (gm_twilight_town) has its sky in the main picture: GMod says sky = true, sky3d = false there (live 2026-12-24)"); painted = nil
	pre(false, false, false); check.eq(painted[1], 160, "x 2: the blend halves it"); check.eq(painted[3], 160)
	KH2Sora.DriveDark = { w = 1, idx = 5 } -- 48 of 128 (core/limitdim.lua)
	check.near(dark(103), 80 * 48 / 128, 1e-6, "KH2 multiplies all of them")
	KH2Sora.DriveDark = nil
	broken = true; pre(false, false, false); pre(false, false, false); check.eq(#logs, 1); check.eq(dark(104), 128)
	KH2Sora.BossDimEvents(b, { out(105, 1, 30) }); check.eq(dark(105.1), 128)
	broken = false; KH2Sora.BossDimEvents(b, { light(106, 2, 80, 60) }); check.near(dark(108), 80, 1e-6, "the next storm")
	painted = nil; pre(false, false, false); check.eq(painted[1], 160)
end)

check.run("the file is sent to the clients and loaded after cl_boss and cl_limit", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:find('AddCSLuaFile("kh2sora/cl_bossdim.lua")', 1, true) ~= nil, true)
	local i = init:find('include("kh2sora/cl_bossdim.lua")', 1, true)
	check.eq(i ~= nil and i > init:find('include("kh2sora/cl_boss.lua")', 1, true) and i > init:find('include("kh2sora/cl_limit.lua")', 1, true), true)
end)

-- GMod's own eye: it closes before the bright fire, and on the map after the fight it took 8 s and more to open again (film, PC and PS2 build)
check.run("the exposure of before the fight is back the moment the fight has left his screen, once, and only there", function()
	fresh()
	local scale, sets, hdr, scene = 1.4, {}, true, nil
	render.GetToneMappingScaleLinear = function() return { x = scale, y = scale, z = scale } end
	render.ResetToneMappingScale = function(x) sets[#sets + 1] = x; scale = x end
	render.GetHDREnabled = function() return hdr end
	KH2Sora.BossScene = function() return scene end
	local function frame(dt) now = now + (dt or 1 / 60); hooks["RenderScreenspaceEffects/kh2sora_bossdim"]() end
	frame(); frame(); check.eq(#sets, 0)
	me.boss = {}; frame(); scale = 0.6; frame(); frame(); check.eq(#sets, 0, "in the fight the engine's")
	me.boss, scene = nil, 200; frame(); check.eq(#sets, 0, "nor in his end scene, the fire is still there")
	scene = nil; frame(); check.eq(#sets, 1); check.eq(sets[1], 1.4); frame(); frame(); check.eq(#sets, 1, "from there on the engine's again")
	scale = 0.9; frame(1); me.boss = {}; frame(); scale = 0.5; frame(); me.boss = nil; frame(); check.eq(sets[2], 0.9, "each fight its own")
	-- beaten: out of the fight at once, the room stays about 4 s for KH2's game over
	local down = 0
	KH2Sora.DownT0 = function(p) check.eq(p, me); return down end
	scale = 1.2; frame(1); me.boss = {}; frame(); scale = 0.6; frame(); me.boss, down = nil, now; frame(); scale = 0.4; frame(3); check.eq(#sets, 2, "the fire is still there")
	down = 0; frame(); check.eq(sets[3], 1.2, "alive again: the one of before the fight, not of the game over")
	-- a picture without a fight in between (a change of his, a full update) is not the map's own light
	scale = 1.1; frame(1); me.boss = {}; frame(); scale = 0.5; frame(); me.boss = nil; frame(); scale = 0.5; frame(0.2); me.boss = {}; frame(); me.boss = nil; frame(); check.eq(sets[#sets], 1.1)
	local n = #sets
	hdr = false; me.boss = {}; frame(1); me.boss = nil; frame(); check.eq(#sets, n, "a map without such an eye")
	render.GetToneMappingScaleLinear, render.ResetToneMappingScale, render.GetHDREnabled = nil, nil, nil
	me.boss = {}; frame(); me.boss = nil; frame()
end)

check.run("an enemy's light (the Samurai's duel): only on the screen of the one it holds; after the hold it goes out in its own time", function()
	fresh()
	local e, held, near = { kh2sora_mob = true }, 252, true
	local function eyes()
		me.GetNW2Entity = function(_, k) return k == "kh2sora_mob" and near and e or nil end
		me.GetNW2Int = function(_, _, d) return held > 0 and held or d end
	end
	eyes()
	KH2Sora.BossDimEvents(e, { light(100, 1, 64, 60) })
	check.near(dark(101.5), 64, 1e-6)
	held, near = 0, false; KH2Sora.BossDimEvents(e, { out(101.6, 1, 30) })
	check.near(dark(101.6 + 15 * G), 96, 1e-6, "the way out is seen"); check.eq(dark(103), 128)
	fresh(); eyes(); held, near = 0, true -- a friend beside them
	KH2Sora.BossDimEvents(e, { light(100, 1, 64, 60) }); check.eq(dark(102), 128)
	fresh(); eyes(); KH2Sora.BossDimEvents(e, { light(100, 1, 64, 60) }); held = 252
	check.near(dark(101.5), 64, 1e-6, "the light came before the hold")
end)

check.run("the duel stays as dark as KH2 has it: GMod's own eye (the exposure) does not open while the light is on (D-MOB-303)", function()
	fresh()
	local e, held, scale, sets = { kh2sora_mob = true }, 252, 1.4, 0
	me.GetNW2Entity = function(_, k) return k == "kh2sora_mob" and held > 0 and e or nil end
	me.GetNW2Int = function(_, _, d) return held > 0 and held or d end
	render.GetToneMappingScaleLinear = function() return { x = scale, y = scale, z = scale } end
	render.ResetToneMappingScale = function(x) scale = x; sets = sets + 1 end
	render.GetHDREnabled = function() return true end
	local function frame(t) dark(t); hooks["RenderScreenspaceEffects/kh2sora_bossdim"](); local s = scale; scale = scale + 0.02; return s end -- (the eye opens a little with each picture)
	scale = 1.4; frame(99.98); scale = 1.4
	KH2Sora.BossDimEvents(e, { light(100, 1, 64, 60) })
	for i = 1, 180 do check.near(frame(100 + i * G), 1.4, 0.021, "picture " .. i) end
	held = 0; KH2Sora.BossDimEvents(e, { out(103.1, 1, 30) })
	for i = 1, 28 do check.near(frame(103.1 + i * G), 1.4, 0.021, "on its way out " .. i) end
	local n = sets; for i = 1, 30 do frame(105 + i * G) end
	check.eq(sets, n, "then the engine's again")
	render.GetToneMappingScaleLinear, render.ResetToneMappingScale, render.GetHDREnabled = nil, nil, nil
end)

check.run("a light of another of his bodies counts; it stays when another one leads, and when that one is gone", function()
	fresh()
	local a, b = {}, {}
	me.boss = a
	KH2Sora.BossBody = function(p, e) return p.boss ~= nil and (e == a or e == b) end
	KH2Sora.BossDimEvents(b, { light(101, 1, 80, 60) }); check.near(dark(103), 80, 1e-6)
	KH2Sora.BossDimEvents(a, { light(103, 2, 64, 1) }); check.near(dark(104), 40, 1e-6, "both")
	me.boss = b; check.near(dark(105), 40, 1e-6)
	a.gone = true; check.near(dark(106), 40, 1e-6)
	me.boss = nil; check.eq(dark(106.1), 128)
end)
