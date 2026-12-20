-- GMod's screen effects off while he is Sora (core/screenfx.lua, cl_screenfx.lua): put away and back, other addons' hooks and the settings untouched.
local check = require("lib.check")
local Fx = require("kh2sora.core.screenfx")

local function hooks()
	local T = { RenderScreenspaceEffects = { RenderBloom = function() return "bloom" end, OtherAddon = function() end }, PostRender = { RenderFrameBlend = function() end } }
	return T, function(e, i, f) T[e] = T[e] or {}; T[e][i] = f end, function(e, i) if T[e] then T[e][i] = nil end end
end

check.run("put away and back, the others stay", function()
	local T, add, rem = hooks()
	local bloom, other, st = T.RenderScreenspaceEffects.RenderBloom, T.RenderScreenspaceEffects.OtherAddon, {}
	check.eq(Fx.step(st, true, T, add, rem), 2)
	check.eq(T.RenderScreenspaceEffects.RenderBloom, nil); check.eq(T.PostRender.RenderFrameBlend, nil); check.eq(T.RenderScreenspaceEffects.OtherAddon, other)
	check.eq(Fx.step(st, true, T, add, rem), 0, "again: nothing to do")
	Fx.step(st, false, T, add, rem)
	check.eq(T.RenderScreenspaceEffects.RenderBloom, bloom); check.eq(T.PostRender.RenderFrameBlend ~= nil, true); check.eq(next(st), nil)
	check.eq(T.RenderScene, nil, "no hook of his own making")
end)

check.run("a hook made again meanwhile", function()
	local T, add, rem = hooks()
	local st, new = {}, function() end
	Fx.step(st, true, T, add, rem)
	T.RenderScreenspaceEffects.RenderBloom = new
	check.eq(Fx.step(st, true, T, add, rem), 1, "while off: away too")
	Fx.step(st, false, T, add, rem); check.eq(T.RenderScreenspaceEffects.RenderBloom, new)
	Fx.step(st, true, T, add, rem); T.RenderScreenspaceEffects.RenderBloom = print
	Fx.step(st, false, T, add, rem); check.eq(T.RenderScreenspaceEffects.RenderBloom, print, "the newer one wins")
end)

check.run("the red of his death is his; the HUD names", function()
	check.eq(Fx.sora(true, false, false), true); check.eq(Fx.sora(true, true, false), false); check.eq(Fx.sora(false, true, true), true); check.eq(Fx.sora(false, false, false), false)
	check.eq(Fx.hud("CHudDamageIndicator"), true); check.eq(Fx.hud("CHudChat"), false); check.eq(Fx.hud("CHudHealth"), false)
end)

check.run("the glue: off as Sora, back on by the switch, as somebody else and after his death", function()
	local saved, names = {}, { "CLIENT", "include", "CreateClientConVar", "Color", "hook", "LocalPlayer", "IsValid", "GetConVar", "SCREENFADE", "KH2Sora", "DOF_Ents", "DOF_Kill", "DOF_Start", "RealTime" }
	for _, k in ipairs(names) do saved[k] = _G[k] end
	local T, add, rem = hooks()
	local keep, alive, is, fades, kills, starts, logs = false, true, false, 0, 0, 0, {}
	CLIENT, Color, SCREENFADE = true, function() return {} end, { IN = 1, PURGE = 16 }
	include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	CreateClientConVar = function(n, d) if n == "kh2sora_gmod_effects" then check.eq(d, "0") end return { GetBool = function() return n == "kh2sora_gmod_effects" and keep end } end
	hook = { Add = add, Remove = rem, GetTable = function() return T end }
	local me = { Alive = function() return alive end, ScreenFade = function(_, f) check.eq(f, 17); fades = fades + 1 end }
	LocalPlayer, IsValid, RealTime = function() return me end, function(e) return e ~= nil end, function() return 0 end
	GetConVar = function() return { GetBool = function() return true end } end
	DOF_Ents = { {} }
	DOF_Kill, DOF_Start = function() kills = kills + 1; DOF_Ents = {} end, function() starts = starts + 1; DOF_Ents = { {} } end
	KH2Sora = { IsSora = function() return is end, Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
	local ok, err = pcall(function()
		dofile("addon/kh2sora/lua/kh2sora/cl_screenfx.lua")
		local think, hud, blur = T.Think.kh2sora_screenfx, T.HUDShouldDraw.kh2sora_screenfx, T.GetMotionBlurValues.kh2sora_screenfx
		local function state(want, what)
			think(); think()
			check.eq(T.RenderScreenspaceEffects.RenderBloom == nil, want, what); check.eq(hud("CHudDamageIndicator") == false, want, what); check.eq(blur(), want and 0 or nil, what)
			check.eq(hud("CHudChat"), nil)
		end
		state(false, "not Sora"); check.eq(fades, 0); check.eq(kills + starts, 0)
		is = true; state(true, "Sora"); check.eq(fades, 2); check.eq(kills, 1)
		keep = true; state(false, "his switch"); check.eq(starts, 1); check.eq(fades, 2)
		keep = false; state(true, "switched back")
		alive, is = false, false; state(true, "dead")
		alive = true; state(false, "lives again as somebody else")
		check.eq(table.concat(logs, "|"), "SCREENFX off hooks=2|SCREENFX on|SCREENFX off hooks=2|SCREENFX on")
	end)
	for _, k in ipairs(names) do _G[k] = saved[k] end
	if not ok then error(err, 0) end
end)
