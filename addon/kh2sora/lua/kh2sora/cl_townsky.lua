-- Twilight Town's sky, haze and the colours on the figures (plan 2026-12-24, Task 9). From each player's own table gen/town_<key>_pic.lua (its fields:
-- builder/gmod/towndata.py) and the light faces of gen/town_<key>.lua; the rules: core/townsky.lua. Nothing runs before cl_town.lua calls it:
--   KH2Sora.TownSkyTake(t, ground, at, piece)   while the picture is built, before its lists are thrown away: t = the picture's table, ground = the ground's, at = the
--                                 area's place, piece(name) = a look at the clock (cl_town.lua build). Nothing is seen yet; what an older take left is freed
--   KH2Sora.TownSkyOn()           the picture is all there: from now on it is seen
--   KH2Sora.TownSkyMix(sky | nil, k)    near a passage: the haze of the area behind it counts too, k = 0 .. 0.5
--   KH2Sora.TownSkyOff()          the picture goes, whatever the reason. Any number of times
-- Several areas (cl_townload.lua): TownSkyTake(.., keep) puts what it takes into keep.sky and leaves the one that is seen alone ; TownSkyShow(sky | nil): from now on that one (nil: none;
--                                 nothing is freed) ; TownSkyFree(sky)
--   KH2Sora.TownHazeOver()        cl_town.lua, after the last see-through list: what of the area's haze lies on all things, however near they are (core/townsky.lua haze
--                                 veil; White Room, Computer Room, Pod Room). All that is painted by then has it, figures too; effects, which come later, have none.
--                                 Not over KH2's sky, nor over the colour behind a room (`behind`): they have no haze. (A see-through thing before them has none either there)
--   KH2Sora.TownSkyOf(ent) -> sky | nil      set by cl_townload.lua: the figure's own area's, for his colour. nil: the one that is seen
-- For who draws a player from a hook of his own (cl_parts.lua, cl_standin.lua), both nil outside the town:
--   KH2Sora.TownLight(ent) -> bool   models drawn from here on, until TownUnlight, have his colour | false: on a boss's glass platform (its own light counts)
--   KH2Sora.TownUnlight()         the engine's light again
--   KH2Sora.TownDark(ent, at) -> 0 .. 1, level    how dark his shadow is and on which level he stands (cl_townshadow.lua); ent nil: whatever is at that place. nil = no
--                                 colours in this build
--   KH2Sora.TownHue(ent) -> { r, g, b, .. }    his colour, 128 = as his picture is: for who paints it himself (cl_towntram.lua). nil: no colours
-- The sky: KH2's model SK0 stands in the area and does not go with the eye (EXE: at 0, 0, 0 in its own size; EXE: what would move it is empty):
-- so it is looked at from his place in the area, all at a hundredth. First of all; its pieces hide each other by their depth, the see-through ones hide nothing
-- (EXE); then the depth is emptied (EXE), so all of the area lies before it. SK1, where an area has one, is a second sky over the first, its
-- depth of its own, in the area's haze (EXE). SK0 has no haze (EXE), and a
-- Limit's darkness (cl_limit.lua) is painted over it afterwards. The dome's corners have the alpha 255, KH2's 128 = once: and the FINISHED sky is that much
-- brighter, the clouds and the sun's glow too (DATA; FOOTAGE: our notes "the finished sky"). KH2 does it with a glow (cl_townglow.lua): where that comes
-- the sky is painted once here; else (switched off, a mirror) once, then brighter() goes over it. Garry's Mod's own small sky (SetupSkyboxFog) is not on this map.
-- A room (the table's `behind`): its sky stands before its windows only, or it has none. What neither covers has KH2's own colour, not this map's sunset.
-- The haze is the engine's own, so it lies on the town and on all figures alike.
-- Figures: KH2 lights them with one colour from all sides, no sun: so players, NPCs, NextBots, bosses here. An entity that has a RenderOverride of its own keeps it.
-- A Sora in Timeless River's clothes stays black and white (D-COS-8): KH2 greys that world's finished picture, its light too, so his light has no colour here.
-- Log: "TOWN sky layers= haze= colours=", "TOWN sky off: <why>", "TOWN haze: the even part is left out: <why>", "TOWN light faces: none of <n> can be read .."
local Sky, ArenaData, Actor = include("kh2sora/core/townsky.lua"), include("kh2sora/core/arenadata.lua"), include("kh2sora/core/actor.lua")
local Arena = include("kh2sora/core/arena.lua")
local GREY, PLAIN = include("kh2sora/core/costume.lua").GREY, include("kh2sora/core/fxgrey.lua").PLAIN
assert(Sky and ArenaData and Actor and Arena and GREY and PLAIN, "kh2sora: a core file of cl_townsky.lua did not load")

local HOOK = "kh2sora_townsky"
local PLACE, TURN, CORNER = 32, 4096, 9 -- builder/gmod/towndata.py
local PIECE = 400 -- corners between two looks at the clock
local SMALL = 100 -- the sky is so many times smaller (builder/town/picture.py SKY)
local NEAR, FAR = 0.1, 40000 -- u, at that size: some pieces stand 340 u from an area's middle, the dome 1,400,000 (KH2's own far end: 1,575,000, EXE)
local BEHIND = 0.001 -- the nearest there while the glow asks what is seen of the sky: then its nearest dome (400 at that size) is as far as the end of the town's own picture
local LOOK = 0.25 -- s between two looks for new figures
local LOST = 0.5 -- s not drawn: then his colour is there at once
local GAMMA = 2.2 -- the engine's light is linear, KH2's colours are not
local HOWS = { solid = true, cut = true, alpha = true, add = true }
local FIGURE = { kh2sora_bossally = true, kh2sora_float = true } -- beside NPCs, NextBots and bosses
local white = nil -- the material of brighter()
local EYE, ONE, SHIFT = Vector(0, 0, 0), Vector(1, 1, 1), Vector(0, 0, 0)

local got = nil -- { sky = { { mat, times, mesh, layer, move } }, times, meshes, haze, light, faces, at }
local on, lit = false, false
local held = false -- somebody draws an entity's models one by one: the hooks and draws in between leave the light on. A part that hangs on him (bonemerge) has the
-- engine run his own draw first, hooks and all, and is drawn after that (Source SDK 2013, C_BaseAnimating::DrawModel)
local states = setmetatable({}, { __mode = "k" }) -- ent -> { r, g, b, a, frame, t, level }
local dressed, lookAt = {}, 0 -- entities that draw through show()

local function log(...) KH2Sora.Log(...) end

-- ------------------------------------------------------------------ the sky
local function build(o, list, piece)
	for i, l in ipairs(list) do
		local v = l.tris
		if not HOWS[l.how] or type(l.u) ~= "number" or type(l.v) ~= "number" or type(v) ~= "table" or #v == 0 or #v % (3 * CORNER) ~= 0 then error("layer " .. i .. " is broken", 0) end
		local mat = Material(l.mat)
		if mat:IsError() then error("the picture " .. l.mat .. " did not load", 0) end
		piece(l.mat)
		local corners, fine = {}, type(l.fine) == "number" and l.fine >= 1 and l.fine or PLACE
		for a = 1, #v, CORNER do
			local sum = 0
			for k = a, a + CORNER - 1 do sum = sum + v[k] end
			if sum ~= sum then error("layer " .. i .. " is broken", 0) end
			corners[#corners + 1] = { pos = Vector(v[a] / fine, v[a + 1] / fine, v[a + 2] / fine), u = v[a + 3] / TURN, v = v[a + 4] / TURN, color = Color(v[a + 5], v[a + 6], v[a + 7], v[a + 8]) }
			if #corners % PIECE == 0 then piece("sky") end
		end
		local m = Mesh(mat)
		o.meshes[#o.meshes + 1] = m
		m:BuildFromTriangles(corners)
		local k = type(l.times) == "number" and l.times > 0 and l.times <= 4 and l.times or 1 -- (an older table has none)
		if l.how == "alpha" or l.how == "add" then k = nil end -- KH2 keeps the mark of what is under a see-through piece (EXE, the frame's mask)
		o.times, o.second = math.max(o.times, k or 1), o.second or l.second == true
		o.sky[#o.sky + 1] = { mat = mat, times = k, mesh = m, layer = { u = l.u, v = l.v }, move = Matrix(), second = l.second == true }
		piece("sky")
	end
	for _, l in ipairs(o.sky) do l.solid, l.once = l.times ~= nil, l.times ~= nil and l.times < o.times end
end

local function free(o)
	for _, m in ipairs(o.meshes) do if m:IsValid() then m:Destroy() end end
	o.sky, o.meshes = {}, {}
end

local inCam = false
-- KH2's marks, as the pieces are painted: a solid one leaves its own, a see-through one what is under it (EXE): so a hill before the sky gets
-- brighter with it, and before the near ground it does not
local function stencil(cmp, pass, ref)
	render.SetStencilCompareFunction(cmp)
	render.SetStencilPassOperation(pass)
	render.SetStencilReferenceValue(ref)
end
local function marking()
	render.ClearStencil()
	render.SetStencilEnable(true)
	render.SetStencilWriteMask(255)
	render.SetStencilTestMask(255)
	render.SetStencilFailOperation(STENCIL_KEEP)
	render.SetStencilZFailOperation(STENCIL_KEEP)
end
local function unmark()
	stencil(STENCIL_ALWAYS, STENCIL_KEEP, 0)
	render.SetStencilEnable(false)
	render.ClearStencil()
end
local WHITE, WHITE_KEYS = "kh2sora_townsky_white", { ["$basetexture"] = "color/white", ["$nocull"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 }
local function sheet(r, g, b) -- the whole screen in that colour (1 = white), blended as OverrideBlend says
	white = white or CreateMaterial(WHITE, "UnlitGeneric", WHITE_KEYS)
	SHIFT.x, SHIFT.y, SHIFT.z = Arena.gain(r), Arena.gain(g), Arena.gain(b)
	white:SetVector("$color2", SHIFT)
	render.SetMaterial(white)
	render.DrawScreenQuad()
end
local function brighter(times) -- what is on the screen where it is marked, times this. In the picture's own numbers, like the pieces' materials (builder/gmod/towndata.py)
	stencil(STENCIL_EQUAL, STENCIL_KEEP, 1)
	render.OverrideBlend(true, BLEND_DST_COLOR, BLEND_ONE, BLENDFUNC_ADD)
	while times > 1 do -- one pass can do twice at the most
		local k = math.min(times, 2)
		sheet(k - 1, k - 1, k - 1)
		times = times / k
	end
	render.OverrideBlend(false)
end
local function place(near, through) -- from his place in the area ; through = whatever stands before it
	local e, at = EyePos(), got.at
	EYE.x, EYE.y, EYE.z = (e.x - at[1]) / SMALL, (e.y - at[2]) / SMALL, (e.z - at[3]) / SMALL
	cam.Start3D(EYE, EyeAngles(), nil, nil, nil, nil, nil, near, FAR)
	inCam = true
	cam.IgnoreZ(through)
end
local function back()
	cam.IgnoreZ(false)
	if inCam then
		inCam = false
		cam.End3D()
	end
end
local SEEN = 10000 -- u: so far one sees in the town at most (ours; the sky, which is farther, is drawn with its own)
-- the haze's numbers for the engine ; small = for the sky's own size
local function fogged(h, small)
	local r, g, b
	if KH2Sora.MapDim then r, g, b = KH2Sora.MapDim() end -- what makes the map darker makes its haze darker (EXE)
	render.FogMode(MATERIAL_FOG_LINEAR)
	local from, to, most = Sky.engine(h, small == 1 and SEEN or nil)
	render.FogStart(from / small)
	render.FogEnd(to / small)
	render.FogMaxDensity(most)
	render.FogColor(h.r * (r or 1), h.g * (g or 1), h.b * (b or 1))
end
local function paint(o)
	place(NEAR, false)
	local second = false
	local how = KH2Sora.TownGlowSky and KH2Sora.TownGlowSky() or "bright"
	local bright = o.times > 1 and how == "bright"
	if bright then marking() end
	local gfr = CurTime() * 60
	for _, l in ipairs(o.sky) do
		if l.second and not second then
			second = true
			render.ClearDepth(false)
			if o.haze then fogged(o.haze, SMALL) end
		end
		render.OverrideDepthEnable(l.solid, l.solid) -- off for a see-through piece, whose material writes none. Not (true, false): while it is on, the engine does not hear another second word (our notes)
		SHIFT.x, SHIFT.y = ArenaData.shift(l.layer, gfr)
		SHIFT.z = 0
		l.move:SetTranslation(SHIFT)
		l.mat:SetMatrix("$basetexturetransform", l.move)
		l.mat:SetVector("$color2", ONE)
		if bright then stencil(STENCIL_ALWAYS, l.solid and STENCIL_REPLACE or STENCIL_KEEP, l.once and 0 or 1) end
		render.SetMaterial(l.mat)
		l.mesh:Draw()
	end
	render.OverrideDepthEnable(false) -- (the sun is see-through too; with a depth of its own the brighter pass would stop at it)
	render.FogMode(MATERIAL_FOG_NONE)
	cam.IgnoreZ(true)
	if bright then stencil(STENCIL_ALWAYS, STENCIL_KEEP, 0) end -- (the last piece's mark is not the sun's: it leaves what is under it)
	if KH2Sora.TownFxSky then KH2Sora.TownFxSky(SMALL) end -- the sun
	if bright then
		render.OverrideDepthEnable(true, false)
		brighter(o.times)
		unmark()
	end
end
-- cl_townglow.lua, while it marks: the pieces that glow (the dome), where nothing stands before them ; once = the solid ones that KH2 gave no such mark (the near ground)
function KH2Sora.TownSkyMark(once)
	if not got then return end
	place(BEHIND, once)
	for _, l in ipairs(got.sky) do
		if l.solid and l.once == once then
			render.SetMaterial(l.mat)
			l.mesh:Draw()
		end
	end
	back()
end
local BACKDROP = 20000 -- u at that size, of FAR
local function veil(h)
	local r, g, b = 1, 1, 1
	if KH2Sora.MapDim then r, g, b = KH2Sora.MapDim() end -- (as fogged())
	render.FogMode(MATERIAL_FOG_NONE)
	if #got.sky > 0 or got.behind then -- its solid pieces once more, behind all else: they mark where one sees it. In a room with `behind`: all that nothing stands before
		marking()
		stencil(STENCIL_ALWAYS, STENCIL_REPLACE, 1)
		render.OverrideBlend(true, BLEND_ZERO, BLEND_ONE, BLENDFUNC_ADD)
		place(BEHIND, false)
		render.OverrideDepthEnable(true, false)
		if got.behind then
			local d = EyeVector()
			white = white or CreateMaterial(WHITE, "UnlitGeneric", WHITE_KEYS)
			render.SetMaterial(white)
			render.DrawQuadEasy(EYE + d * BACKDROP, d * -1, BACKDROP * 8, BACKDROP * 8)
		else
			for _, l in ipairs(got.sky) do
				if l.solid then
					render.SetMaterial(l.mat)
					l.mesh:Draw()
				end
			end
		end
		back()
		stencil(STENCIL_NOTEQUAL, STENCIL_KEEP, 1)
	end
	cam.IgnoreZ(true)
	render.OverrideDepthEnable(true, false)
	local keep, some = 1 - h.veil, h.veil / 255
	render.OverrideBlend(true, BLEND_DST_COLOR, BLEND_ZERO, BLENDFUNC_ADD)
	sheet(keep, keep, keep)
	render.OverrideBlend(true, BLEND_ONE, BLEND_ONE, BLENDFUNC_ADD)
	sheet(h.r * some * (r or 1), h.g * some * (g or 1), h.b * some * (b or 1))
end
function KH2Sora.TownHazeEven() -- is there any here
	local h = on and got and got.haze
	return h and h.veil > 0 and not got.uneven or false
end
function KH2Sora.TownHazeOver()
	local h = on and got and got.haze
	if not h or h.veil <= 0 or got.uneven then return end
	local fog, marked = render.GetFogMode(), #got.sky > 0 or got.behind ~= nil
	local ok, err = pcall(veil, h)
	render.OverrideBlend(false)
	render.OverrideDepthEnable(false)
	back()
	if marked then unmark() end
	render.FogMode(fog)
	if ok then return end
	got.uneven = true
	log("TOWN haze: the even part is left out: %s", tostring(err))
end
local beside, share, mixed = nil, 0, {}
local function now() return Sky.mix(got.haze, beside and beside.haze, share, mixed) end
local function drawSky()
	local c = got.behind
	if c then
		local r, g, b
		if KH2Sora.MapDim then r, g, b = KH2Sora.MapDim() end
		render.Clear(c[1] * (r or 1), c[2] * (g or 1), c[3] * (b or 1), 255) -- (the colours alone: the depth is empty here)
	end
	if #got.sky == 0 then return end
	local tone, fog = render.GetToneMappingScaleLinear(), render.GetFogMode()
	render.SetToneMappingScaleLinear(ONE)
	render.FogMode(MATERIAL_FOG_NONE)
	local ok, err = pcall(paint, got)
	if got.second and now() then fogged(now(), 1) end -- (SK1 had the sky's own size; after an error too)
	if not ok then
		render.OverrideBlend(false)
		unmark()
	end
	render.OverrideDepthEnable(false)
	back()
	render.ClearDepth(false) -- the area lies before all of it (after an error too: else what was drawn hides the town)
	render.FogMode(fog)
	render.SetToneMappingScaleLinear(tone)
	if ok then return end
	hook.Remove("PostDraw2DSkyBox", HOOK)
	free(got)
	log("TOWN sky off: error: %s", tostring(err))
end

-- ------------------------------------------------------------------ the haze
local function haze()
	local h = now()
	if not h then return end
	fogged(h, 1)
	return true
end
function KH2Sora.TownHazeAgain() -- cl_town.lua: another view has begun or ended in the middle of a pass
	if on and got and now() then fogged(now(), 1) end
end
local hooked = false
local function hazy() -- (asked in every frame near a passage)
	local want = on and now() ~= nil
	if want == hooked then return end
	hooked = want
	if want then hook.Add("SetupWorldFog", HOOK, haze) else hook.Remove("SetupWorldFog", HOOK) end
end
-- near a passage: the sky (keep.sky) of the area behind it, and how much its haze counts (core/townpass.lua share)
function KH2Sora.TownSkyMix(o, k)
	beside, share = o, o and k or 0
	hazy()
end

-- ------------------------------------------------------------------ the figures
local function greyed(ent) -- Timeless River's clothes, also on the beaten one who floats
	local ply = ent.IsPlayer and ent:IsPlayer() and ent or ent.GetPly and ent:GetPly()
	return ply and IsValid(ply) and KH2Sora.CostumeOf ~= nil and GREY[KH2Sora.CostumeOf(ply)] == true
end
local between = { 0, 0, 0, 0 }
local function colourOf(ent)
	local s, frame, now = states[ent], FrameNumber(), CurTime()
	if s and s.frame == frame then return s end
	local o, two, k
	if KH2Sora.TownSkyOf then o, two, k = KH2Sora.TownSkyOf(ent) end
	if not o or not o.light then o, two = got, nil end
	local p, at = ent:GetPos(), o.at
	local n, level = Sky.number(o.faces, p.x - at[1], p.y - at[2], p.z - at[3])
	local to = Sky.colour(o.light, n)
	if two and two.light and k > 0 then -- (he is in a passage: his colour goes over from one area's to the other's)
		local c = Sky.colour(two.light, (Sky.number(two.faces, p.x - two.at[1], p.y - two.at[2], p.z - two.at[3])))
		for i = 1, 4 do between[i] = to[i] + (c[i] - to[i]) * k end
		to = between
	end
	if s and now - s.t <= LOST then
		Sky.ease(s, to, math.max(now - s.t, 0) * 60)
	else
		s = s or {}
		states[ent] = s
		s[1], s[2], s[3], s[4] = to[1], to[2], to[3], to[4]
	end
	s.frame, s.t, s.level = frame, now, level
	s.grey = greyed(ent) and (s[1] * PLAIN[1] + s[2] * PLAIN[2] + s[3] * PLAIN[3]) / (PLAIN[1] + PLAIN[2] + PLAIN[3]) or nil -- (a white light stays as it is: ours)
	return s
end

local function dark(ent, p)
	if ent then
		local s = colourOf(ent)
		return s[4] / 128, s.level
	end
	local n, level = Sky.number(got.faces, p.x - got.at[1], p.y - got.at[2], p.z - got.at[3])
	return Sky.colour(got.light, n)[4] / 128, level
end

local function light(ent)
	if KH2Sora.ArenaSkip or not got or not got.light then return false end -- (no town: another addon still calls our show())
	local c = colourOf(ent)
	render.SuppressEngineLighting(true)
	local g = c.grey
	render.ResetModelLighting(((g or c[1]) / 128) ^ GAMMA, ((g or c[2]) / 128) ^ GAMMA, ((g or c[3]) / 128) ^ GAMMA)
	lit = true
	return true
end
local function unlight()
	if not lit then return end
	lit = false
	render.SuppressEngineLighting(false)
end
local function hold(ent)
	held = light(ent)
	return held
end
local function release()
	held = false
	unlight()
end

local function show(self, flags) -- in place of the engine's own draw of an NPC, a NextBot, a boss
	local outer = held
	if not outer then hold(self) end
	if self.DrawTranslucent and bit.band(flags or 0, STUDIO_TRANSPARENCY) ~= 0 then self:DrawTranslucent(flags)
	elseif self.Draw then self:Draw(flags)
	else self:DrawModel(flags) end
	if not outer then release() end
end
local function look()
	release() -- (an error inside a draw: nobody put it off)
	if RealTime() < lookAt then return end
	lookAt = RealTime() + LOOK
	for e in pairs(dressed) do if not IsValid(e) then dressed[e] = nil end end
	for _, e in ipairs(ents.GetAll()) do
		if not dressed[e] and not e.RenderOverride and (FIGURE[e:GetClass()] or Actor.is(e) and not e:IsPlayer()) then dressed[e], e.RenderOverride = true, show end
	end
end

-- ------------------------------------------------------------------ when
KH2Sora.TownSkyBack = back -- (an error while it marks)
local function hide(dress) -- dress: the figures go on through show() (another area's sky follows at once)
	release()
	for _, ev in ipairs({ "PostDraw2DSkyBox", "SetupWorldFog", "PrePlayerDraw", "PostPlayerDraw", "PostDrawOpaqueRenderables", "Think" }) do hook.Remove(ev, HOOK) end
	KH2Sora.TownLight, KH2Sora.TownUnlight, KH2Sora.TownDark, KH2Sora.TownHue = nil, nil, nil, nil
	on, hooked = false, false
	if dress then return end
	for e in pairs(dressed) do if IsValid(e) and e.RenderOverride == show then e.RenderOverride = nil end end
	dressed, lookAt = {}, 0
	for e in pairs(states) do states[e] = nil end
end
function KH2Sora.TownSkyOff()
	hide()
	beside, share = nil, 0
	if got then free(got) end
	got = nil
end
function KH2Sora.TownSkyShow(o)
	if o == got and on then return end
	hide(o ~= nil and o.light ~= nil)
	got = o
	KH2Sora.TownSkyOn()
end
function KH2Sora.TownSkyFree(o)
	if o == beside then KH2Sora.TownSkyMix(nil, 0) end
	if o == got then KH2Sora.TownSkyOff() else free(o) end
end

function KH2Sora.TownSkyTake(t, ground, at, piece, keep)
	if not keep then KH2Sora.TownSkyOff() end
	local o = { sky = {}, meshes = {}, times = 1, at = at, haze = Sky.haze(t.haze) }
	if keep then keep.sky = o else got = o end
	if Sky.light(t.light) then
		o.light, o.faces = t.light, Sky.faces(ground and ground.light, type(t.shade) == "table" and t.shade.levels or nil)
		if #o.faces == 0 and ground and type(ground.light) == "table" and #ground.light > 0 then
			log("TOWN light faces: none of %d can be read (an older build? Run Setup again): all figures have the first colour", #ground.light)
		end
	end
	local c = t.behind
	if type(c) == "table" and #c == 3 then
		for _, v in ipairs(c) do if type(v) ~= "number" or not (v >= 0 and v <= 255) then c = nil break end end
		o.behind = c
	end
	if type(t.sky) ~= "table" then return end
	local ok, err = pcall(build, o, t.sky, piece)
	if ok then return end
	free(o)
	log("TOWN sky off: %s: the map's own sky is shown", tostring(err))
end

function KH2Sora.TownSkyOn()
	if on or not got then return end
	on = true
	if #got.sky > 0 or got.behind then hook.Add("PostDraw2DSkyBox", HOOK, drawSky) end
	hazy()
	if got.light then
		KH2Sora.TownLight, KH2Sora.TownUnlight, KH2Sora.TownDark, KH2Sora.TownHue = hold, release, dark, colourOf
		-- (no answer from either: whoever answers PrePlayerDraw keeps the player from being drawn)
		hook.Add("PrePlayerDraw", HOOK, function(ply) if not held then light(ply) end end)
		hook.Add("PostPlayerDraw", HOOK, function() if not held then unlight() end end)
		hook.Add("PostDrawOpaqueRenderables", HOOK, function() release() end) -- another addon hid a player behind our back: no PostPlayerDraw came
		hook.Add("Think", HOOK, look)
	end
	log("TOWN sky layers=%d haze=%s colours=%s", #got.sky, got.haze and ("%.2f"):format(got.haze.most) or "none", got.light and ("16, faces=%d"):format(#got.faces) or "none")
end
