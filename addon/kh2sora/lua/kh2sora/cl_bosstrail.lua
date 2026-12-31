KH2Sora = KH2Sora or {}
-- The trail in the last 0.4 s of a boss's start scene, on a fighter's own screen (D-BOSS-162; its shape and numbers: core/evtrail.lua): the picture before once more, through a mesh with a round
-- hole in the middle. And why KH2's bright floors go white in it (D-BOSS-478): its glow (cl_townglow.lua has the same one) takes what is marked in the room, the picture before in it, and adds it once
-- more, 60 times a second. So what cl_arena.lua marks (KH2Sora.ArenaShine) gets the picture before a second time, as light. The glow itself, with its soft edge, comes after it and is not in the picture that is kept: nothing counts twice (D-BOSS-504).
-- Which scene and when: KH2Sora.BossTrail() (cl_boss.lua). After all effects of the picture (PreDrawEffects), before the HUD. One picture is kept for each of KH2's frames, whatever the frame rate, in
-- two textures by turns, from two frames before it begins. kh2sora_screen_smear 0 = none of it. A build without `trail`: the even blur of before (cl_boss.lua).
-- Log: "TRAIL failed: <why>": none for the rest of that scene
local T, Cull = include("kh2sora/core/evtrail.lua"), include("kh2sora/core/towncull.lua")
assert(T and Cull, "kh2sora: a core file of cl_bosstrail.lua did not load")

local FOV = math.tan(math.rad(43.6 / 2)) -- of half the angle up, should the engine not tell the view's (DATA: the scene's own at its end)
local ONE, V = Vector(1, 1, 1), Vector(0, 0, 0)
local st = nil -- { t0, kept, shown = frames of the two pictures, turn = where the newest is }
local bad = nil -- the scene (its t0) in which it broke
local tex, wide, high, mat = {}, nil, nil, nil
local out = {}
local flat, open = false, false

local function picture(i)
	if not mat then
		mat = CreateMaterial("kh2sora_bosstrail", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$translucent"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$ignorez"] = 1,
			["$nocull"] = 1, ["$nofog"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 }) -- the picture's own numbers, not linear light (cl_townglow.lua)
		if not mat or mat:IsError() then mat = nil error("no material", 0) end
	end
	mat:SetTexture("$basetexture", tex[i])
	render.SetMaterial(mat)
end
local function start2D() cam.Start2D() flat = true end
local function end2D() flat = false cam.End2D() end

-- the mesh once, each corner `of`(its alpha) strong
local function lay(n, of)
	start2D()
	mesh.Begin(MATERIAL_TRIANGLES, n / 3)
	open = true
	for i = 1, n do
		local c = out[i]
		V:SetUnpacked(c[1], c[2], 0)
		mesh.Position(V)
		mesh.TexCoord(0, c[3], c[4])
		mesh.Color(255, 255, 255, of(c[5]) * 255)
		mesh.AdvanceVertex()
	end
	open = false
	mesh.End()
	end2D()
end
local function plain(a) return a end

local MOST = 3 -- layers of light: with that a place is white
local function light(n, old, i)
	if not KH2Sora.ArenaShine then return end
	render.ClearStencil()
	render.SetStencilEnable(true)
	render.SetStencilWriteMask(255)
	render.SetStencilTestMask(255)
	render.SetStencilReferenceValue(1)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.SetStencilPassOperation(STENCIL_REPLACE)
	render.SetStencilFailOperation(STENCIL_KEEP)
	render.SetStencilZFailOperation(STENCIL_KEEP)
	render.OverrideBlend(true, BLEND_ZERO, BLEND_ONE, BLENDFUNC_ADD) -- only the marks
	render.OverrideDepthEnable(true, false)
	local some = KH2Sora.ArenaShine()
	render.OverrideDepthEnable(false)
	render.OverrideBlend(false)
	if some then
		picture(i) -- (the marks were drawn with the room's own materials)
		render.SetStencilCompareFunction(STENCIL_EQUAL)
		render.SetStencilPassOperation(STENCIL_KEEP)
		render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD)
		for low = 0, math.min(MOST, math.ceil(T.light(1, old))) - 1 do
			local most = 0
			for k = 1, n do most = math.max(most, T.light(out[k][5], old) - low) end
			if most <= 0 then break end
			lay(n, function(a) return math.max(0, math.min(1, T.light(a, old) - low)) end)
		end
		render.OverrideBlend(false)
	end
	render.SetStencilEnable(false)
end

local function keep(k)
	local w, h = ScrW(), ScrH()
	if wide ~= w or high ~= h then
		for i = 0, 1 do tex[i] = GetRenderTarget("kh2sora_trail" .. i .. "_" .. w .. "x" .. h, w, h) end
		wide, high, st.kept, st.shown = w, h, nil, nil
	end
	-- the copy brings the screen's alpha along, and it would count in the blending: first it is made whole, the colours stay (cl_arena.lua pillars)
	render.OverrideAlphaWriteEnable(true, true)
	render.OverrideBlend(true, BLEND_ZERO, BLEND_ONE, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
	start2D()
	surface.SetDrawColor(255, 255, 255, 255)
	surface.DrawRect(0, 0, w, h)
	end2D()
	render.OverrideBlend(false)
	render.OverrideAlphaWriteEnable(false)
	st.shown, st.kept, st.turn = st.kept, k, 1 - st.turn
	render.CopyRenderTargetToTexture(tex[st.turn])
end

local function paint(scene, k)
	local i, from = st.turn, st.kept
	if from == k then i, from = 1 - st.turn, st.shown end
	if k >= 0 and from and scene.trail.steps[k + 1][2] > 0 and wide == ScrW() and high == ScrH() then
		local _, v = Cull.sides(render.GetViewSetup and render.GetViewSetup(true), EyePos(), EyeAngles())
		local n = T.mesh(out, scene.trail, k, v or FOV, wide, high, k - from)
		if n > 0 then
			picture(i)
			lay(n, plain)
			light(n, k - from, i)
		end
	end
	if st.kept ~= k then keep(k) end
end

hook.Add("PreDrawEffects", "kh2sora_bosstrail", function()
	if render.GetRenderTarget() or not KH2Sora.BossTrail then return end
	local scene, g, t0 = KH2Sora.BossTrail()
	local k = scene and bad ~= t0 and T.step(scene, g)
	local cv = k and GetConVar("kh2sora_screen_smear")
	if not k or cv and not cv:GetBool() or not T.good(scene.trail) then st = nil return end
	if not st or st.t0 ~= t0 or st.kept and st.kept > k then st = { t0 = t0, turn = 1 } end
	local tone, fog = render.GetToneMappingScaleLinear(), render.GetFogMode()
	render.SetToneMappingScaleLinear(ONE)
	render.FogMode(MATERIAL_FOG_NONE)
	local ok, err = pcall(paint, scene, k)
	if not ok then
		if open then open = false mesh.End() end
		if flat then end2D() end
		render.OverrideDepthEnable(false)
		render.OverrideBlend(false)
		render.OverrideAlphaWriteEnable(false)
		render.SetStencilEnable(false)
		bad, st = t0, nil
		KH2Sora.Log("TRAIL failed: %s", tostring(err))
	end
	render.ClearStencil() -- (whoever comes next may not do it himself; and its settings as the engine has them)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.SetStencilPassOperation(STENCIL_KEEP)
	render.SetStencilReferenceValue(0)
	render.FogMode(fog)
	render.SetToneMappingScaleLinear(tone)
	if KH2Sora.ArenaMore then KH2Sora.ArenaMore() end -- (cl_arenaclean.lua)
end)
