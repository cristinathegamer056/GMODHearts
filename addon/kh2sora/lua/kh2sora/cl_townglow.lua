-- KH2's glow on Twilight Town (D-TOWN-13): a soft copy of the sky and the lamps, added to the finished 3D picture, over the figures and under the HUD. The numbers:
-- core/townglow.lua. Nothing runs before cl_town.lua calls it, and it lives as long as the town's picture.
--   KH2Sora.TownGlowTake(t, at, piece)   while the picture is built: t = its table (its glow: builder/gmod/towndata.py), at = the area's place ; TownGlowOn() it is all there ;
--   KH2Sora.TownGlowTown()               cl_town.lua, before its houses: with no sky in view the engine leaves out the sky's hook, and the lamps shine all the same
--   KH2Sora.TownGlowOff()                it goes, any number of times
-- Several areas (cl_townload.lua): TownGlowTake(.., keep) puts what it takes into keep.glow and leaves the one that is seen alone ; TownGlowShow(glow | nil[, more]): from now on that one, near a passage with the lamps of more
--                                         (nil: none; nothing is freed) ; TownGlowFree(glow). The small pictures are the same for all
--   KH2Sora.TownGlowSky() -> "glow"      cl_townsky.lua asks before it paints the sky: the glow comes at the end of this picture, so the sky is painted once, as KH2 does
--                         -> "bright"    no glow here (switched off, a second view, no room for it): the finished sky x its mark, the cheap stand-in (cl_townsky.lua brighter)
--                         -> "plain"     a room without KH2's glow: once, and nothing more
-- What is marked. KH2 keeps it in the screen's alpha. Garry's Mod's is no place for that: every addon, halo and water may write there, and a screen may have none. So at the
-- end of the 3D picture the marked parts are found anew, by depth: the sky's dome once more, behind all else, passes only where nothing stands before it; the lamps' own faces only
-- where one sees them. Both go into the stencil, as Garry's Mod's own halos do it (also with anti-aliasing). Then all else is made black, the picture is taken small, and the
-- screen gets back the copy that was made first. See-through things leave no depth: before the sky they are marked with it, as in KH2 (EXE).
-- Only in the screen's own whole picture: not in mirrors, water, cameras, a view in a corner. Not while a boss's arena is on this screen, its fades included
-- (ArenaDraw stands from one Think to another. Not ArenaCovers: that is true only while the map is drawn, never at the sky and never at the end of the picture).
-- The small pictures' size follows the screen; what is in them is made anew in every picture, so Alt+Tab or a reset of the graphics costs nothing.
--   KH2Sora.GlowRoom(mark) -> bool       a boss's room (cl_arena.lua, D-BOSS-504), at the end of its picture: the same glow for what mark() draws there (true: there was something),
--                                         under the stencil. No town is needed; false = switched off, or it does not work here
-- Setting: kh2sora_town_glow 1 = KH2's glow, 0 = the sky evenly brighter, which is faster (this client only)
-- Log: "ARENA glow size=" at a room's first picture, "ARENA glow off: <why>": none until the screen has another size
-- Log: "TOWN glow size= lamps=" at its first picture, "TOWN glow off: <why>: the sky is made evenly brighter": until the town is built again
-- kh2sora_debug_fx_cost 1: once a second "TOWN glow mean= max= ms" (the processor's time)
local Glow, Arena = include("kh2sora/core/townglow.lua"), include("kh2sora/core/arena.lua")
assert(Glow and Arena, "kh2sora: a core file of cl_townglow.lua did not load")

local cv = CreateClientConVar("kh2sora_town_glow", "1", true, false, "1 = the sky and the lamps of gm_twilight_town, and what shines in some boss rooms, glow as in KH2, 0 = the sky is only made brighter, which is faster (this client only)", 0, 1)
local HOOK = "kh2sora_townglow"
local PLACE, TURN, CORNER = 32, 4096, 9 -- builder/gmod/towndata.py
local PIECE = 400 -- corners between two looks at the clock
local CLOSER = 0.998 -- the lamps' faces, so much nearer to the eye than the town's own: they win against themselves (which may be 0.0015 nearer already: cl_town.lua OVER)
local MISSED = 3 -- pictures whose sky was painted and whose end never came: somebody stops our hook
local FLAGS = 4 + 8 + 256 -- clamped, no smaller copies (cl_arenashadow.lua)
local ONE = Vector(1, 1, 1)

local got = nil -- { lamps = { { mat, mesh } }, meshes, at, has, world = the lamps' place }
local more = nil -- the area behind a passage near by, as got: only its lamps
local on, wide, high = false, 0, 0
local set = nil -- the small pictures and their materials, of a size
local waits, skied, missed, failed, told = false, false, 0, nil, false -- skied: the sky of this picture is ours, painted once
local cost = { sum = 0, max = 0, n = 0, at = 0 }

local function log(...) KH2Sora.Log(...) end

local function broken(why)
	failed, waits = true, false
	log("TOWN glow off: %s: the sky is made evenly brighter", tostring(why))
end

-- ------------------------------------------------------------------ the pictures
local function material(name, tex, more)
	local kv = { ["$basetexture"] = tex:GetName(), ["$nocull"] = 1, ["$nofog"] = 1, ["$ignorez"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 } -- the pictures' own numbers, not linear light
	for k, v in pairs(more or {}) do kv[k] = v end
	local m = CreateMaterial("kh2sora_townglow_" .. name, "UnlitGeneric", kv)
	if not m or m:IsError() then error("no material", 0) end
	m:SetTexture("$basetexture", tex)
	return m
end

local function pictures(w, h)
	local sw, sh = Glow.size(w, h)
	if not sw then error("the screen is too small", 0) end
	local id = sw .. "x" .. sh
	local s = { w = sw, h = sh, of = w .. "x" .. h, page = {}, soft = {} }
	for i, n in ipairs({ "a", "b" }) do
		local rt = GetRenderTargetEx("kh2sora_townglow_" .. n .. "_" .. id, sw, sh, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_NONE, FLAGS, 0, IMAGE_FORMAT_BGRA8888)
		if not rt or rt:IsError() or rt:Width() ~= sw or rt:Height() ~= sh then error("no picture of " .. id, 0) end
		s.page[i] = rt
		s.soft[i] = material(n .. "_" .. id, rt, { ["$translucent"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1 })
	end
	s.add = material("add_" .. id, s.page[1], { ["$additive"] = 1 })
	s.scene = material("scene", render.GetScreenEffectTexture(0))
	s.marked = material("marked", render.GetScreenEffectTexture(1))
	s.corner = {}
	for i = 0, 3 do s.corner[i + 1] = { Vector(i % 3 == 0 and 0 or sw, i < 2 and 0 or sh, 0), i % 3 == 0 and 0 or 1, i < 2 and 0 or 1 } end
	return s
end

-- ------------------------------------------------------------------ one picture
local open = {} -- what of the engine's state is ours now: "cam", "flat", "page", "model", "quads"
local lent = false -- the screen is black but for the marks: the copy must go back
local function enter(what) open[#open + 1] = what end
local LEAVE = { cam = function() cam.End3D() end, flat = function() cam.End2D() end, quads = function() mesh.End() end, page = function()
	render.OverrideAlphaWriteEnable(false)
	render.PopRenderTarget()
end, model = function() cam.PopModelMatrix() end }
local function leave() LEAVE[table.remove(open)]() end

local function sheet(mat)
	render.SetMaterial(mat)
	render.DrawScreenQuad()
end

-- a small picture to draw on. The screen's copy brings whatever alpha the screen had: ours stays 255, or the blending below would take it for see-through
local function onto(i)
	render.PushRenderTarget(set.page[i])
	enter("page")
	render.Clear(0, 0, 0, 255)
	render.OverrideAlphaWriteEnable(true, false)
end

-- a small picture onto the other: whole, and once more by half, moved (core/townglow.lua). With corners of its own: moving the material's picture has no effect in the same frame
local PLAIN, FULL, HALF = { 1, 0, 1, 0 }, 255, 127 -- (128 lets the faint ends grow by rounding: +5 % light, measured; the PS2 rounds down)
local function step(from, move)
	onto(3 - from)
	cam.Start2D()
	enter("flat")
	render.SetMaterial(set.soft[from])
	mesh.Begin(MATERIAL_QUADS, 2)
	enter("quads")
	for k = 1, 2 do
		local m = k == 1 and PLAIN or move
		for _, c in ipairs(set.corner) do
			mesh.Position(c[1])
			mesh.TexCoord(0, m[1] * c[2] + m[2], m[3] * c[3] + m[4])
			mesh.Color(255, 255, 255, k == 1 and FULL or HALF)
			mesh.AdvanceVertex()
		end
	end
	leave()
	leave()
	leave()
	return 3 - from
end

local function lit(o) return o ~= nil and o.has and #o.lamps > 0 end
local function marks(what) -- what() draws, and only the stencil gets it -> its answer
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
	local some = what()
	render.OverrideDepthEnable(false)
	render.OverrideBlend(false)
	return some
end
local function town()
	if skied and KH2Sora.TownSkyMark then
		KH2Sora.TownSkyMark(false) -- what is seen of the sky
		render.SetStencilCompareFunction(STENCIL_EQUAL)
		render.SetStencilPassOperation(STENCIL_ZERO)
		KH2Sora.TownSkyMark(true) -- not where its own near ground is
		render.SetStencilCompareFunction(STENCIL_ALWAYS)
		render.SetStencilPassOperation(STENCIL_REPLACE)
	end
	-- the lamps
	if lit(got) or lit(more) then
		local e = EyePos()
		cam.Start3D(e, EyeAngles())
		enter("cam")
		for i = 1, 2 do
			local o = i == 1 and got or more
			if lit(o) then
				local at = o.at
				o.world:SetTranslation(Vector(e.x + (at[1] - e.x) * CLOSER, e.y + (at[2] - e.y) * CLOSER, e.z + (at[3] - e.z) * CLOSER))
				cam.PushModelMatrix(o.world)
				enter("model")
				for _, l in ipairs(o.lamps) do
					render.SetMaterial(l.mat)
					l.mesh:Draw()
				end
				leave()
			end
		end
		leave()
	end
	return true
end

local function paint(what)
	render.CopyRenderTargetToTexture(render.GetScreenEffectTexture(0))
	if not marks(what) then
		render.SetStencilEnable(false)
		return
	end
	-- all else black, taken as it is; then the screen gets back what it had
	lent = true
	render.SetStencilCompareFunction(STENCIL_NOTEQUAL)
	render.SetStencilPassOperation(STENCIL_KEEP)
	render.ClearBuffersObeyStencil(0, 0, 0, 255, false)
	render.SetStencilEnable(false)
	render.CopyRenderTargetToTexture(render.GetScreenEffectTexture(1))
	sheet(set.scene)
	lent = false
	-- small, then soft
	onto(1)
	sheet(set.marked)
	leave()
	local from = 1
	for _, move in ipairs(Glow.STEPS) do from = step(from, move) end
	-- (an even number of steps: it is on the first page again)
	sheet(set.add)
end

local function ours() -- the screen's own whole picture?
	return not render.GetRenderTarget() and ScrW() == wide and ScrH() == high
end

local function wanted() return on and (got.has or lit(more)) and not failed and cv:GetBool() and KH2Sora.ArenaDraw == nil and ours() end

local function whole(what) -- the glow, and whatever goes wrong the engine as it was -> did it work, why not
	local fog = render.GetFogMode()
	render.SetToneMappingScaleLinear(ONE)
	render.FogMode(MATERIAL_FOG_NONE)
	local ok, err = pcall(paint, what)
	if not ok then
		if KH2Sora.TownSkyBack then KH2Sora.TownSkyBack() end
		while #open > 0 do leave() end
		render.SetStencilEnable(false)
		render.OverrideDepthEnable(false)
		render.OverrideBlend(false)
		if lent then
			lent = false
			pcall(sheet, set.scene)
		end
	end
	render.ClearStencil() -- (whoever comes next may not do it himself; and its settings as the engine has them)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.SetStencilPassOperation(STENCIL_KEEP)
	render.SetStencilReferenceValue(0)
	render.FogMode(fog)
	-- it stays 1: by PostDrawEffects the engine draws without the map's exposure, but its Get still names that (measured: 2 in Saix's room, up to 5.9 in Xigbar's).
	-- That put back made the HUD so many times too bright, and the gun scope white
	return ok, err
end

local function draw()
	if not waits or not ours() then return end
	waits, missed = false, 0
	local t0 = SysTime()
	local ok, err = whole(town)
	skied = false
	if not ok then return broken("error: " .. tostring(err)) end
	if not told then
		told = true
		log("TOWN glow size=%dx%d lamps=%d", set.w, set.h, #got.lamps)
	end
	local dbg = GetConVar("kh2sora_debug_fx_cost")
	if not (dbg and dbg:GetBool()) then return end
	local ms = (SysTime() - t0) * 1000
	cost.sum, cost.max, cost.n = cost.sum + ms, math.max(cost.max, ms), cost.n + 1
	if RealTime() >= cost.at then
		log("TOWN glow mean=%.3f max=%.3f ms", cost.sum / cost.n, cost.max)
		cost.sum, cost.max, cost.n, cost.at = 0, 0, 0, RealTime() + 1
	end
end

local function ready()
	if set and set.of == wide .. "x" .. high then return true end
	local ok, r = pcall(pictures, wide, high)
	if not ok then
		broken(r)
		return false
	end
	set = r
	return true
end

function KH2Sora.TownGlowSky()
	if not got then return "bright" end
	if not got.has then return "plain" end
	if not wanted() then
		if ours() then waits = false end -- (left over from a picture whose end never came)
		return "bright"
	end
	if waits then
		missed = missed + 1
		if missed >= MISSED then
			broken("another addon keeps the end of the picture from us")
			return "bright"
		end
	end
	if not ready() then return "bright" end
	waits, skied = true, true
	return "glow"
end
function KH2Sora.TownGlowTown()
	if waits or not got or not (lit(got) or lit(more)) or not wanted() or not ready() then return end
	waits, skied = true, false
end

local room = {} -- of = the screen's size at the last look, bad = it did not work there, told
function KH2Sora.GlowRoom(what)
	if not cv:GetBool() or render.GetRenderTarget() then return false end
	local w, h = ScrW(), ScrH()
	local of = w .. "x" .. h
	if room.of ~= of then room = { of = of } end
	if room.bad then return false end
	local ok, err = true, nil
	if not set or set.of ~= of then
		ok, err = pcall(pictures, w, h)
		if ok then set = err end
	end
	if ok then ok, err = whole(function()
		cam.Start3D(EyePos(), EyeAngles()) -- (the end of a picture may have a flat camera)
		enter("cam")
		local some = what()
		render.SetToneMappingScaleLinear(ONE) -- (a figure's own drawing may have put the map's back)
		leave()
		return some
	end) end
	if not ok then
		room.bad = true
		log("ARENA glow off: %s", tostring(err))
	elseif not room.told then
		room.told = true
		log("ARENA glow size=%dx%d", set.w, set.h)
	end
	return ok
end

-- ------------------------------------------------------------------ when
local function free(o) for _, m in ipairs(o.meshes) do if m:IsValid() then m:Destroy() end end end

local function hide()
	hook.Remove("PostDrawEffects", HOOK)
	on, waits, skied, missed = false, false, false, 0
end
function KH2Sora.TownGlowOff()
	hide()
	if got then free(got) end
	got, more, set, failed, told = nil, nil, nil, nil, false
end
function KH2Sora.TownGlowShow(o, second)
	if o == got and second == more and on then return end
	hide()
	got, more = o or nil, o and second or nil
	KH2Sora.TownGlowOn()
end
function KH2Sora.TownGlowFree(o)
	free(o)
	if o == more then
		more = nil
		if got and not got.has then hook.Remove("PostDrawEffects", HOOK) end
	end
	if o ~= got then return end
	hide()
	got, more = nil, nil
end

local function lamps(o, list, piece)
	o.world = Matrix()
	o.world:SetScale(Vector(CLOSER, CLOSER, CLOSER))
	for i, l in ipairs(list) do
		local v = l.tris
		if type(l.mat) ~= "string" or type(v) ~= "table" or #v == 0 or #v % (3 * CORNER) ~= 0 then error("list " .. i .. " is broken", 0) end
		local mat = Material(l.mat)
		if not mat:IsError() then -- (without its picture it is no lamp any more)
			local corners = {}
			for a = 1, #v, CORNER do
				corners[#corners + 1] = { pos = Vector(v[a] / PLACE, v[a + 1] / PLACE, v[a + 2] / PLACE), u = v[a + 3] / TURN, v = v[a + 4] / TURN, color = Color(v[a + 5], v[a + 6], v[a + 7], v[a + 8]) }
				if #corners % PIECE == 0 then piece("glow") end
			end
			local m = Mesh(mat)
			o.meshes[#o.meshes + 1] = m
			m:BuildFromTriangles(corners)
			o.lamps[#o.lamps + 1] = { mat = mat, mesh = m }
			piece("glow")
		end
	end
end

function KH2Sora.TownGlowTake(t, at, piece, keep)
	if not keep then KH2Sora.TownGlowOff() end
	local o = { lamps = {}, meshes = {}, at = at, has = Glow.has(t) }
	if keep then keep.glow = o else got = o end
	local list = o.has and type(t.glow) == "table" and t.glow.lists
	if type(list) ~= "table" then return end
	local ok, err = pcall(lamps, o, list, piece)
	if ok then return end
	free(o)
	o.lamps, o.meshes = {}, {}
	log("TOWN glow: the lamps do not: %s", tostring(err))
end

function KH2Sora.TownGlowOn()
	if on or not got then return end
	on = true
	if ScrW() ~= wide or ScrH() ~= high then set, failed, told = nil, nil, false end -- (with several areas nobody calls TownGlowOff at another screen size)
	wide, high = ScrW(), ScrH()
	if got.has or lit(more) then hook.Add("PostDrawEffects", HOOK, draw) end
end
