KH2Sora = KH2Sora or {}
-- TEST ONLY, with kh2sora_debug_tools 1: how a KH2 colour, up to 2 x full brightness, reaches the screen (D-FX-19). kh2sora_dbg_fxcolor draws grey
-- strips three ways and reads the pixels back, first in a render target, then in the world before the camera (exposure, fog and all):
--   kh2sora: FXCOLOR place=rt|world way=raw mode=add bg=40 c=1.50 a=1.00 got=<8 values> want=<8> off=<mean> over=<brightest too much>
--   kh2sora: FXCOLOR sum place=.. way=.. mode=.. off=<mean> over=<max>
--   kh2sora: FXCOLOR done hdr=<0|1> fog=<mode> exposure=<the map's, 1 = none> skipped=<passes into another picture: water ..>
--   want = KH2's sum with the picture and the ground as they were READ (row "ground"), so that fog on the ground does not count
--   ways: old  = as before D-FX-19: linear light, colours cut at 255
--         raw  = as cl_fx.lua draws now: $gammacolorread, $linearwrite, KH2's own colours, $color2 1.992
--         flat = raw without the map's exposure (render.SetToneMappingScaleLinear 1), which cl_fx.lua does as well
--         soft = flat with the player's kh2sora_fx_bright at 50: added light x 0.354 before it is cut, the rest as flat
-- kh2sora_dbg_fxcolor 5 = the world's strips stay 5 s for a screenshot (rows from the top: ground, old, raw, flat, soft; columns: the grey steps)
local M = {}
KH2Sora.FxColor = M
local N, CELL = 8, 16
local STEPS = { 16, 48, 80, 112, 144, 176, 216, 255 }
local WAYS = { "ground", "old", "raw", "flat", "soft" }
local SOFT = 0.5 ^ 1.5 -- kh2sora_fx_bright 50 (cl_fx.lua)
local CASES = { -- blend (0 add, 1 alpha, 2 taken away, 3 solid), background, colour, alpha
	{ 0, 0, 1, 1 }, { 0, 0, 1.5, 1 }, { 0, 0, 2, 1 }, { 0, 0, 2, 0.25 }, { 0, 90, 1, 0.5 }, { 0, 90, 1.5, 0.5 }, { 0, 90, 2, 1 },
	{ 1, 90, 1, 0.5 }, { 1, 90, 1.5, 0.5 }, { 1, 90, 2, 1 }, { 3, 90, 1.5, 1 }, { 3, 90, 2, 1 },
	{ 2, 200, 1, 0.5 }, { 2, 200, 1.5, 1 },
}
local MODE = { [0] = "add", [1] = "alpha", [2] = "minus", [3] = "solid" }
M.STEPS, M.WAYS, M.CASES = STEPS, WAYS, CASES

-- what KH2 has on the screen, 0 .. 255
function M.want(p, c, a, blend, bg)
	local s = math.min(255, p * c)
	if blend == 0 then return math.min(255, bg + s * a) end
	if blend == 1 then return bg * (1 - a) + s * a end
	if blend == 2 then return math.max(0, bg - s * a) end
	return s
end

-- the corner colour of a way
function M.colour(way, c)
	if way == "old" then return math.floor(math.min(1, c) * 255 + 0.5) end
	return math.min(255, math.floor(c * 128 + 0.5)) -- KH2's own: 128 = full
end

local mats = {}
local function material(way, tex, blend)
	local name = "kh2sora_fxcolor_" .. way .. blend
	if mats[name] then return mats[name] end
	local kv = { ["$basetexture"] = tex, ["$vertexcolor"] = 1, ["$vertexalpha"] = blend ~= 3 and 1 or nil, ["$nocull"] = 1 }
	if blend == 1 then kv["$translucent"] = 1 elseif blend ~= 3 then kv["$additive"] = 1 end
	if way ~= "old" then
		local g = way == "soft" and blend == 0 and (1.992188 * SOFT) ^ (1 / 2.2) or 1.992188
		kv["$gammacolorread"], kv["$linearwrite"], kv["$color2"] = 1, 1, string.format("[%f %f %f]", g, g, g)
	end
	mats[name] = CreateMaterial(name, "UnlitGeneric", kv)
	return mats[name]
end

-- a strip of the grey steps; at(u 0 .. 1, v 0 .. 1) -> its corner
local function strip(mat, at, col, alpha)
	render.SetMaterial(mat)
	mesh.Begin(MATERIAL_QUADS, 1)
	for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } }) do
		mesh.Position(at(c[1], c[2]))
		mesh.TexCoord(0, c[1], c[2])
		mesh.Color(col, col, col, alpha)
		mesh.AdvanceVertex()
	end
	mesh.End()
end

local steps, white
local seen = {} -- the grey steps as they were read
local function pictures()
	steps = GetRenderTarget("kh2sora_fxcolor_p", N * CELL, CELL)
	white = white or CreateMaterial("kh2sora_fxcolor_bg", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = 1, ["$nocull"] = 1 })
	render.PushRenderTarget(steps)
	cam.Start2D()
	for i, p in ipairs(STEPS) do
		surface.SetDrawColor(p, p, p, 255)
		surface.DrawRect((i - 1) * CELL, 0, CELL, CELL)
	end
	cam.End2D()
	render.CapturePixels()
	for i = 1, N do seen[i] = render.ReadPixel((i - 0.5) * CELL, CELL / 2) end
	KH2Sora.Log("FXCOLOR steps=%s (as asked: %s)", table.concat(seen, ","), table.concat(STEPS, ","))
	render.PopRenderTarget()
end

local function paint(way, case, at)
	strip(white, at, case[2], 255)
	if way == "ground" then return end
	local was = (way == "flat" or way == "soft") and render.GetToneMappingScaleLinear()
	if was then render.SetToneMappingScaleLinear(Vector(1, 1, 1)) end
	if case[1] == 2 then render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_REVERSE_SUBTRACT) end
	strip(material(way, steps:GetName(), case[1]), at, M.colour(way, case[3]), math.floor(case[4] * 255 + 0.5))
	if case[1] == 2 then render.OverrideBlend(false) end
	if was then render.SetToneMappingScaleLinear(was) end
end

local sums
local function say(place, way, case, got, ground)
	local want, off, over, g = {}, 0, 0, {}
	for i, p in ipairs(seen) do
		local w = way == "ground" and case[2] or M.want(p, case[3] * (way == "soft" and case[1] == 0 and SOFT or 1), case[4], case[1], ground[i])
		want[i], g[i] = string.format("%.0f", w), tostring(got[i])
		off, over = off + math.abs(got[i] - w) / N, math.max(over, got[i] - w)
	end
	KH2Sora.Log("FXCOLOR place=%s way=%s mode=%s bg=%d c=%.2f a=%.2f got=%s want=%s off=%.1f over=%.0f", place, way, MODE[case[1]], case[2], case[3], case[4],
		table.concat(g, ","), table.concat(want, ","), off, over)
	local k = place .. " way=" .. way .. " mode=" .. MODE[case[1]]
	local s = sums[k]
	if not s then s = { 0, 0, 0 } sums[k] = s sums[#sums + 1] = k end
	s[1], s[2], s[3] = s[1] + off, s[2] + 1, math.max(s[3], over)
end

local function inTarget()
	local w, h = N * CELL, CELL * #WAYS
	local rt = GetRenderTarget("kh2sora_fxcolor_out", w, h)
	for _, case in ipairs(CASES) do
		render.PushRenderTarget(rt)
		render.Clear(0, 0, 0, 255, true)
		cam.Start2D()
		for r, way in ipairs(WAYS) do paint(way, case, function(u, v) return Vector(u * w, (r - 1 + v) * CELL, 0) end) end
		cam.End2D()
		render.CapturePixels()
		local ground
		for r, way in ipairs(WAYS) do
			local got = {}
			for i = 1, N do got[i] = render.ReadPixel((i - 0.5) * CELL, (r - 0.5) * CELL) end
			ground = ground or got
			say("rt", way, case, got, ground)
		end
		render.PopRenderTarget()
	end
end

-- the strips 40 u before the camera, one case a frame; read when the whole picture (its HDR too) is done
-- (the first version drew into the first pass of the frame: in gm_construct that is the water's reflection, not the screen)
local WIDE, TALL, AWAY, UP = 24, 2.4, 40, 4
local function inWorld(hold)
	local n, spots, stay, ended, skipped, scale = 1, nil, nil, false, {}, 1
	hook.Add("PostDrawTranslucentRenderables", "kh2sora_fxcolor", function(depth, sky, sky3d)
		if depth or sky or sky3d or spots or ended then return end
		local rt = render.GetRenderTarget()
		if rt then skipped[string.lower(rt:GetName() or "?")] = true return end
		scale = render.GetToneMappingScaleLinear().x
		local e, a = EyePos(), EyeAngles()
		local f, r, u = a:Forward(), a:Right(), a:Up()
		local s = {}
		cam.IgnoreZ(true)
		for k, way in ipairs(WAYS) do
			local function at(x, y) return e + f * AWAY + r * ((x - 0.5) * WIDE) + u * ((#WAYS / 2 - k + 1 - y) * TALL + UP) end
			paint(way, CASES[n], at)
			s[k] = {}
			for i = 1, N do s[k][i] = at((i - 0.5) / N, 0.5):ToScreen() end
		end
		cam.IgnoreZ(false)
		spots = s
	end)
	hook.Add("PostRender", "kh2sora_fxcolor", function()
		if not spots then return end
		local s = spots
		spots = nil
		if stay then -- held for the screenshot
			if RealTime() < stay then return end
			ended = true
		else
			render.CapturePixels()
			local ground
			for k, way in ipairs(WAYS) do
				local got = {}
				for i = 1, N do got[i] = render.ReadPixel(math.floor(s[k][i].x), math.floor(s[k][i].y)) end
				ground = ground or got
				say("world", way, CASES[n], got, ground)
			end
			if n < #CASES then n = n + 1 return end
			if hold > 0 then n, stay = 6, RealTime() + hold KH2Sora.Log("FXCOLOR hold: take the screenshot") return end
		end
		hook.Remove("PostDrawTranslucentRenderables", "kh2sora_fxcolor")
		hook.Remove("PostRender", "kh2sora_fxcolor")
		for _, k in ipairs(sums) do KH2Sora.Log("FXCOLOR sum place=%s off=%.1f over=%.0f", k, sums[k][1] / sums[k][2], sums[k][3]) end
		local names = {}
		for k in pairs(skipped) do names[#names + 1] = k end
		table.sort(names)
		KH2Sora.Log("FXCOLOR done hdr=%d fog=%s exposure=%.2f skipped=%s", render.GetHDREnabled() and 1 or 0, tostring(render.GetFogMode()), scale,
			#names > 0 and table.concat(names, ",") or "-")
	end)
end

concommand.Add("kh2sora_dbg_fxcolor", function(_, _, args)
	local cv = GetConVar("kh2sora_debug_tools")
	if not (cv and cv:GetBool()) then KH2Sora.Log("debug: ERROR kh2sora_dbg_fxcolor refused: kh2sora_debug_tools is 0") return end
	local hold = tonumber(args[1]) or 0
	hook.Add("HUDPaint", "kh2sora_fxcolor", function()
		hook.Remove("HUDPaint", "kh2sora_fxcolor")
		sums = {}
		pictures()
		inTarget()
		inWorld(hold)
	end)
end, nil, "TEST ONLY: colours over full brightness, three ways against KH2's sum (kh2sora: FXCOLOR ..)")
