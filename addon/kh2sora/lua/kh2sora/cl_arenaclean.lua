-- The bright glow of GMod's engine, taken off a boss's own room (D-BOSS-640). Between PreDrawEffects and RenderScreenspaceEffects the engine makes what is bright brighter, up to a
-- tenth of the screen's range, and nothing else is drawn there (measured in the game: D-BOSS-565). KH2 has no such glow, and Larxene's room has not even KH2's own (DATA 03system.bin
-- `arif`): the light over her room became a solid white lamp. So the picture is kept before that glow and put back after it. The room only (cl_arena.lua says which), and not for who
-- wants GMod's screen effects (kh2sora_gmod_effects 1). It takes the map's colour correction off as well: that is the map's look, not the room's.
--   KH2Sora.ArenaClean(yes)   on | off
--   KH2Sora.ArenaMore()       whoever draws into the picture in PreDrawEffects says so when he has: the hooks there come in no order
--   KH2Sora.ArenaBack()       puts it back, once a picture; whoever draws in RenderScreenspaceEffects calls it first, for the same reason. nil fields = nothing to do
local HOOK = "kh2sora_arenaclean"
local ONE = Vector(1, 1, 1)
local set, at -- { of = the screen's size, tex, mat } ; the frame whose picture is kept and not yet put back

local function pictures(w, h)
	local of = w .. "x" .. h
	if set and set.of == of then return end
	local tex = GetRenderTarget("kh2sora_arenaclean_" .. of, w, h)
	local mat = CreateMaterial("kh2sora_arenaclean_" .. of, "UnlitGeneric", { ["$basetexture"] = tex:GetName(), ["$nocull"] = 1, ["$nofog"] = 1, ["$ignorez"] = 1,
		["$gammacolorread"] = 1, ["$linearwrite"] = 1 }) -- (the picture's own numbers: cl_townglow.lua material)
	if not tex or tex:IsError() or mat:IsError() then error("no picture of " .. of, 0) end
	mat:SetTexture("$basetexture", tex)
	set = { of = of, tex = tex, mat = mat }
end
local function take()
	pictures(ScrW(), ScrH())
	render.CopyRenderTargetToTexture(set.tex)
	at = FrameNumber()
end
local function back()
	local fog = render.GetFogMode()
	-- (the exposure stays 1: by now the engine draws without the map's, but its Get still names that: cl_townglow.lua whole)
	render.SetToneMappingScaleLinear(ONE)
	render.FogMode(MATERIAL_FOG_NONE)
	render.SetMaterial(set.mat)
	render.DrawScreenQuad()
	render.FogMode(fog)
end

local clean
local function safe(fn)
	local ok, err = pcall(fn)
	if ok then return end
	clean(false)
	KH2Sora.Log("ARENA clean off: %s", tostring(err))
end
local function wanted()
	local keep = GetConVar("kh2sora_gmod_effects")
	return not render.GetRenderTarget() and not (keep and keep:GetBool())
end
local function first() if wanted() then safe(take) end end
local function more() if at and at == FrameNumber() and not render.GetRenderTarget() then safe(take) end end
local function last()
	if at == nil or render.GetRenderTarget() then return end
	local now = at == FrameNumber() and set.of == ScrW() .. "x" .. ScrH()
	at = nil
	if now then safe(back) end
end

function clean(yes)
	at = nil
	KH2Sora.ArenaMore, KH2Sora.ArenaBack = yes and more or nil, yes and last or nil
	if yes then
		hook.Add("PreDrawEffects", HOOK, first)
		hook.Add("RenderScreenspaceEffects", HOOK, last)
	else
		hook.Remove("PreDrawEffects", HOOK)
		hook.Remove("RenderScreenspaceEffects", HOOK)
		set = nil
	end
end
KH2Sora.ArenaClean = clean
