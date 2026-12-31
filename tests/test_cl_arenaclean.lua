-- cl_arenaclean.lua (D-BOSS-640): the picture of a boss's room as it is on the screen in the end, with an engine that makes it brighter on the way (GMod faked, as measured in the
-- game: PreDrawEffects, the engine's glow, RenderScreenspaceEffects). The hooks of one event come in any order, so both orders are played
local check = require("lib.check")
local hooks, logs, screen, textures, bound, target, frame, keep, boom, w, tone, fog, made
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
_G.MATERIAL_FOG_NONE = 0
_G.hook = { Add = function(ev, id, f) hooks[ev] = hooks[ev] or {} hooks[ev][id] = f end, Remove = function(ev, id) if hooks[ev] then hooks[ev][id] = nil end end }
_G.ScrW, _G.ScrH, _G.FrameNumber = function() return w end, function() return 720 end, function() return frame end
_G.GetConVar = function(n) check.eq(n, "kh2sora_gmod_effects") return { GetBool = function() return keep end } end
_G.GetRenderTarget = function(n) made = made + 1 return { n = n, GetName = function() return n end, IsError = function() return false end } end
_G.CreateMaterial = function() return { SetTexture = function(s, _, t) s.t = t end, IsError = function() return false end } end
_G.render = { GetRenderTarget = function() return target end, CopyRenderTargetToTexture = function(t) if boom then error("boom") end textures[t.n] = screen end,
	SetMaterial = function(m) bound = m end, DrawScreenQuad = function() check.eq(tone.x, 1) check.eq(fog, 0) screen = textures[bound.t.n] end,
	GetFogMode = function() return fog end, FogMode = function(v) fog = v end, SetToneMappingScaleLinear = function(v) tone = v end }
local function load()
	hooks, logs, screen, textures, target, frame, keep, boom, w, tone, fog, made = {}, {}, 0, {}, nil, 1, false, false, 1280, { x = 4 }, 1, 0
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_arenaclean.lua"))()
end
local function call(ev, other, first)
	local own = hooks[ev] and hooks[ev].kh2sora_arenaclean
	if first and other then other() end
	if own then own() end
	if not first and other then other() end
end
-- light: the room's brightness at one point; before, after: what somebody else adds in the two hooks
local function picture(light, before, after, first)
	frame, screen, tone = frame + 1, light, { x = 4 }
	call("PreDrawEffects", before and function() screen = screen + before if KH2Sora.ArenaMore then KH2Sora.ArenaMore() end end, first)
	screen = math.min(screen + 30, 255) -- the engine's glow
	call("RenderScreenspaceEffects", after and function() if KH2Sora.ArenaBack then KH2Sora.ArenaBack() end screen = screen + after end, first)
	return screen
end

check.run("the light over her room is as bright as KH2 has it, not white", function()
	load() check.eq(picture(229), 255, "off: the engine's")
	KH2Sora.ArenaClean(true) check.eq(picture(229), 229) check.eq(picture(140), 140) check.eq(fog, 1) check.eq(made, 1, "one texture")
	KH2Sora.ArenaClean(false) check.eq(picture(229), 255) check.eq(KH2Sora.ArenaBack, nil) check.eq(KH2Sora.ArenaMore, nil)
end)
check.run("what others draw in the same two hooks stays, whoever comes first", function()
	load() KH2Sora.ArenaClean(true)
	for _, first in ipairs({ true, false }) do
		check.eq(picture(100, 20, nil, first), 120) check.eq(picture(100, nil, 40, first), 140) check.eq(picture(100, 20, 40, first), 160)
	end
end)
check.run("GMod's effects are wanted, a second view, another size on the way: the picture stays as it is", function()
	load() KH2Sora.ArenaClean(true)
	keep = true check.eq(picture(100), 130) keep = false
	target = {} check.eq(picture(100), 130) target = nil
	frame, screen = frame + 1, 100 call("PreDrawEffects") w, screen = 1920, 130 call("RenderScreenspaceEffects") check.eq(screen, 130)
	check.eq(picture(100), 100, "the next one of the new size")
end)
check.run("a kept picture is never shown in a later frame", function()
	load() KH2Sora.ArenaClean(true)
	screen = 100 call("PreDrawEffects") frame, screen = frame + 1, 50 call("RenderScreenspaceEffects") check.eq(screen, 50)
	KH2Sora.ArenaMore() screen = 60 KH2Sora.ArenaBack() check.eq(screen, 60)
end)
check.run("it breaks: one line, and off", function()
	load() KH2Sora.ArenaClean(true) boom = true
	check.eq(picture(100), 130) check.eq(#logs, 1) check.eq(picture(100), 130) check.eq(#logs, 1)
end)
