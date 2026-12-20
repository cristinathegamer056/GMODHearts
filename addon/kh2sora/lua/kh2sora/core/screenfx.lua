-- GMod's own screen effects, off while a player is Sora (decided, s10). Pure: no GMod globals.
--   ScreenFx.POST = { { event, id }, .. }     the hooks of GMod's post-processing (PUBLIC garrysmod/lua/postprocess/*.lua)
--   ScreenFx.hud(name) -> bool                the HUD pieces that colour the screen: the red flash, the marks at the edges
--   ScreenFx.step(st, off, tab, add, remove) -> number of hooks put away in this call     off: every POST hook found in tab (hook.GetTable()) is
--     taken out and kept in st; not off: the kept ones are put back, unless GMod has made a new one by then. The player's pp_ settings
--     are never written. Hooks of other addons are not touched.
--   ScreenFx.sora(was, alive, is) -> bool     he counts as Sora until he lives again as somebody else (the red of his death)
local ScreenFx = {}

ScreenFx.POST = {
	{ "RenderScreenspaceEffects", "RenderBloom" },
	{ "RenderScreenspaceEffects", "RenderBokeh" },
	{ "NeedsDepthPass", "NeedsDepthPass_Bokeh" },
	{ "RenderScreenspaceEffects", "RenderColorModify" },
	{ "PostRender", "RenderFrameBlend" },
	{ "RenderScreenspaceEffects", "RenderMotionBlur" },
	{ "RenderScreenspaceEffects", "RenderMaterialOverlay" },
	{ "RenderScreenspaceEffects", "RenderSharpen" },
	{ "RenderScreenspaceEffects", "RenderSobel" },
	{ "RenderScene", "RenderStereoscopy" },
	{ "RenderScreenspaceEffects", "RenderSunbeams" },
	{ "RenderScene", "RenderSuperDoF" },
	{ "RenderScreenspaceEffects", "RenderTexturize" },
	{ "RenderScreenspaceEffects", "RenderToyTown" },
}

local HUD = { CHudDamageIndicator = true, CHudPoisonDamageIndicator = true }
function ScreenFx.hud(name) return HUD[name] == true end

function ScreenFx.step(st, off, tab, add, remove)
	local n = 0
	for i, row in ipairs(ScreenFx.POST) do
		local now = tab[row[1]] and tab[row[1]][row[2]]
		if off then
			if now then
				st[i], n = now, n + 1
				remove(row[1], row[2])
			end
		elseif st[i] then
			if not now then add(row[1], row[2], st[i]) end
			st[i] = nil
		end
	end
	return n
end

function ScreenFx.sora(was, alive, is)
	if alive then return is end
	return was or is
end

return ScreenFx
