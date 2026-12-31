-- Twilight Town's own effects (D-TOWN-17): the sun, smoke from the chimneys, water. The numbers: core/townfx.lua; from each player's own files (builder/town/areafx.py). The
-- beams of light in the Usual Spot are none of this: they are layers of the area's picture. Nothing runs before cl_town.lua calls it, and it lives as long as that picture.
--   KH2Sora.TownFxTake(t, at, piece, keep)   while the picture is built: t = its table, at = the area's place, piece(name) = a look at the clock ; TownFxOn() it is all there
--   KH2Sora.TownFxOff()                      it goes, any number of times
-- Several areas (cl_townload.lua): Take puts what it takes into keep.fx and leaves the one that is seen alone ; TownFxShow(fx | nil[, more]): from now on that one, and near a passage the smoke of more, but not its sun (nothing is
--                                          freed): so there is one sun, that of the area whose sky one sees ; TownFxFree(fx)
-- Shapes that face the eye (t.fx.faces: the light of the way to Betwixt and Between in the Basement Hall, the one in the Computer Room; the fields: builder/town/areafx.py): made
-- once, they get the view's axes with each picture; a dark one takes light away.
--   KH2Sora.TownFxSky(small)                 cl_townsky.lua, when its sky is painted and before it is made brighter: the sun, over the sky and its hills, behind the houses
--                                          (KH2 draws it when the sky's depth is emptied). The view stands in the area then, all of it `small` times smaller
-- Everything else comes after the figures and by depth, with the town's see-through things and before every effect of ours (cl_townorder.lua); last, after all effects, the sun's light in the lens (pppKeLnsFlsT), over all that is there by then: a soft light round the sun, by the
-- angle to it and by how much of it is seen. The engine tells that (util.PixelVisible, some pictures late); without the sun in view it costs one look.
-- Only in the screen's own whole picture: the lens light. Not while a boss's arena is on this screen: all of it (ArenaDraw: cl_townglow.lua has why).
-- Times: CurTime, so all players see the same smoke. kh2sora_fx_smooth 1: also between KH2's steps.
-- Setting: kh2sora_town_effects 1 | 0 (this client only)
-- Log: "TOWN effects sun= loops= drops= [faces=]", "TOWN effects off: <why>": until the town is built again. kh2sora_debug_fx_cost 1: once a second "TOWN effects mean= max= ms"
local Fx, Arena, ArenaData = include("kh2sora/core/townfx.lua"), include("kh2sora/core/arena.lua"), include("kh2sora/core/arenadata.lua")
assert(Fx and Arena and ArenaData, "kh2sora: a core file of cl_townfx.lua did not load")

local cv = CreateClientConVar("kh2sora_town_effects", "1", true, false, "On the map gm_twilight_town: 1 = the sun, the smoke of the chimneys and the splashing water, 0 = without them (this client only)", 0, 1)
local HOOK = "kh2sora_townfx"
local CORNER = 9 -- numbers a corner of a triangle (builder/gmod/towndata.py)
local ROUND = 0.018 -- of the distance: half the side of what is looked at for the lens light (KH2's is 32 x 8 of 512 x 416 pixels: this has its size. EXE)
local MOST = 4096 -- quads of one mesh.Begin
local PLACE, TURN = Fx.PLACE, Fx.TURN
local ONE = Vector(1, 1, 1)
local FULL = 255 / 128 -- a bright shape's colours are KH2's own, 128 = the picture as it is (as cl_town.lua)

local more = nil -- the area behind a passage near by, as got ; only its loops
local got = nil -- { at, meshes, sun = { at, core, halo, flash, small = the matrix, seen = the engine's handle } | nil, loops = { { mat, round } }, faces = { { mat, mesh, matrix, face, at, turn, dark, k, move, slide } } }
local on, failed, wide, high = false, false, 0, 0
local told = nil -- the last one the log has
local cost = { sum = 0, max = 0, n = 0, at = 0 }
local sky = 0 -- s, of this picture's sun

local function log(...) KH2Sora.Log(...) end

-- ------------------------------------------------------------------ taken
local function free(o)
	for _, m in ipairs(o.meshes) do if m:IsValid() then m:Destroy() end end
	o.meshes, o.sun, o.loops, o.faces = {}, nil, {}, {}
end
local function num(...)
	for _, x in ipairs({ ... }) do if type(x) ~= "number" or x ~= x or x <= 0 then return false end end
	return select("#", ...) == #{ ... }
end
local function picture(name)
	if type(name) ~= "string" then error("a picture has no name", 0) end
	local m = Material(name)
	if m:IsError() then error("the picture " .. name .. " did not load", 0) end
	return m
end
local function shape(o, mat, v) -- triangles as builder/gmod/towndata.py has them
	local corners = {}
	for a = 1, #v, CORNER do
		corners[#corners + 1] = { pos = Vector(v[a] / PLACE, v[a + 1] / PLACE, v[a + 2] / PLACE), u = v[a + 3] / TURN, v = v[a + 4] / TURN, color = Color(v[a + 5], v[a + 6], v[a + 7], v[a + 8]) }
	end
	local m = Mesh(mat)
	o.meshes[#o.meshes + 1] = m
	m:BuildFromTriangles(corners)
	return m
end
local function takeSun(o, s, piece)
	local v = s.core and s.core.tris
	if type(s.at) ~= "table" or #s.at ~= 3 or type(v) ~= "table" or #v == 0 or #v % (3 * CORNER) ~= 0 or type(s.halo) ~= "table" or not num(s.halo.x, s.halo.y)
		or s.flash ~= nil and not num(s.flash.x, s.flash.y, s.flash.far, s.flash.wide) then error("the sun is broken", 0) end
	local sun = { at = Vector(s.at[1], s.at[2], s.at[3]), core = picture(s.core.mat), halo = { mat = picture(s.halo.mat), x = s.halo.x, y = s.halo.y } }
	if s.flash then sun.flash = { mat = picture(s.flash.mat), x = s.flash.x, y = s.flash.y, far = s.flash.far, wide = s.flash.wide } end
	sun.mesh, sun.small = shape(o, sun.core, v), Matrix()
	sun.seen = sun.flash and util.GetPixelVisibleHandle() or nil
	o.sun = sun
	piece("effects")
end
local function take(o, t, piece)
	if t.sun then takeSun(o, t.sun, piece) end
	for _, l in ipairs(t.loops or {}) do
		local r, why = Fx.round(l)
		if not r then error(why, 0) end
		if #r > MOST then error("too many drops", 0) end
		o.loops[#o.loops + 1] = { mat = picture(l.mat), round = r }
		piece("effects")
	end
	for _, l in ipairs(t.faces or {}) do
		local why = Fx.face(l)
		if why then error(why, 0) end
		local mat, at = picture(l.mat), l.at or { 0, 0, 0 }
		o.faces[#o.faces + 1] = { mat = mat, mesh = shape(o, mat, l.tris), matrix = Matrix(), face = l.face, x = o.at[1] + at[1], y = o.at[2] + at[2], z = o.at[3] + at[3], turn = l.turn or 0,
			dark = l.how == "sub", k = l.bright and FULL or 1, move = l.u and { u = l.u, v = l.v }, slide = l.u and Matrix() }
		piece("effects")
	end
end

-- ------------------------------------------------------------------ drawn
local function broken(why)
	failed = true
	log("TOWN effects off: %s", tostring(why))
end
local function wanted() return on and got ~= nil and not failed and cv:GetBool() and KH2Sora.ArenaDraw == nil end

local COLOUR = Color(255, 255, 255)
local function facing(mat, c, right, up, x, y, k, r, g, b) -- a quad that faces the eye ; k = how strong
	COLOUR.r, COLOUR.g, COLOUR.b, COLOUR.a = 255 * k * (r or 1), 255 * k * (g or 1), 255 * k * (b or 1), 255
	render.SetMaterial(mat)
	local side, high = right * x, up * y
	render.DrawQuad(c - side + high, c + side + high, c + side - high, c - side - high, COLOUR)
end

local pushed = false
local V = Vector(0, 0, 0)
local function paintSun(small)
	local s = got.sun
	local a = EyeAngles()
	s.small:SetScale(ONE / small)
	cam.PushModelMatrix(s.small)
	pushed = true
	render.SetMaterial(s.core)
	s.mesh:Draw()
	pushed = false
	cam.PopModelMatrix()
	facing(s.halo.mat, s.at / small, a:Right(), a:Up(), s.halo.x / small, s.halo.y / small, 1)
end
function KH2Sora.TownFxSky(small)
	if not wanted() or not got.sun then return end
	local t0 = SysTime()
	local ok, err = pcall(paintSun, small)
	if pushed then
		pushed = false
		cam.PopModelMatrix()
	end
	sky = sky + SysTime() - t0
	if not ok then broken("error: " .. tostring(err)) end
end

local quads = false
local function corner(x, y, z, u, v, r, g, b, a)
	V.x, V.y, V.z = x, y, z
	mesh.Position(V)
	mesh.TexCoord(0, u, v)
	mesh.Color(r, g, b, a)
	mesh.AdvanceVertex()
end
local function drops(at, l, step, right, up, dr, dg, db)
	local n = Fx.count(l.round, step)
	if n == 0 then return end
	local v = l.round.tris
	local rx, ry, rz, ux, uy, uz = right.x / PLACE, right.y / PLACE, right.z / PLACE, up.x / PLACE, up.y / PLACE, up.z / PLACE
	render.SetMaterial(l.mat)
	mesh.Begin(MATERIAL_QUADS, n)
	quads = true
	Fx.each(l.round, step, function(k, x, y, z, r, g, b, a)
		x, y, z = at[1] + x / PLACE, at[2] + y / PLACE, at[3] + z / PLACE
		r, g, b = r * dr, g * dg, b * db
		local ax, ay, bx, by, cx, cy = v[k + 4], v[k + 5], v[k + 6], v[k + 7], v[k + 8], v[k + 9]
		local u0, v0, u1, v1 = v[k + 10] / TURN, v[k + 11] / TURN, v[k + 12] / TURN, v[k + 13] / TURN
		local dx, dy = bx + cx - ax, by + cy - ay
		corner(x + rx * ax + ux * ay, y + ry * ax + uy * ay, z + rz * ax + uz * ay, u0, v0, r, g, b, a)
		corner(x + rx * bx + ux * by, y + ry * bx + uy * by, z + rz * bx + uz * by, u1, v0, r, g, b, a)
		corner(x + rx * dx + ux * dy, y + ry * dx + uy * dy, z + rz * dx + uz * dy, u1, v1, r, g, b, a)
		corner(x + rx * cx + ux * cy, y + ry * cx + uy * cy, z + rz * cx + uz * cy, u0, v1, r, g, b, a)
	end)
	quads = false
	mesh.End()
end

local SHIFT = Vector(0, 0, 0)
local function shapes(list, ahead, right, up, dr, dg, db)
	local gfr = CurTime() * 60
	for _, l in ipairs(list) do
		if l.move then
			SHIFT.x, SHIFT.y = ArenaData.shift(l.move, gfr)
			l.slide:SetTranslation(SHIFT)
			l.mat:SetMatrix("$basetexturetransform", l.slide)
			SHIFT.x, SHIFT.y = 0, 0
		end
		V.x, V.y, V.z = Arena.gain(dr * l.k), Arena.gain(dg * l.k), Arena.gain(db * l.k)
		l.mat:SetVector("$color2", V)
		local a, b, c, d, e, f, g, h, i = Fx.basis(l.face, l.turn * gfr % (2 * math.pi), ahead.x, ahead.y, ahead.z, right.x, right.y, right.z, up.x, up.y, up.z)
		l.matrix:SetUnpacked(a, b, c, l.x, d, e, f, l.y, g, h, i, l.z, 0, 0, 0, 1)
		render.SetMaterial(l.mat)
		if l.dark then render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_REVERSE_SUBTRACT) end
		cam.PushModelMatrix(l.matrix)
		pushed = true
		l.mesh:Draw()
		pushed = false
		cam.PopModelMatrix()
		if l.dark then render.OverrideBlend(false) end
	end
end

local function ours() return not render.GetRenderTarget() and ScrW() == wide and ScrH() == high end -- the screen's own whole picture?

local through = false
local function flash(s, right, up, ahead, dr, dg, db)
	local f, e = s.flash, EyePos()
	local p = Vector(got.at[1] + s.at.x, got.at[2] + s.at.y, got.at[3] + s.at.z)
	local way = p - e
	local d = way:Length()
	local k, wider, lower = Fx.lens(d, way:Dot(ahead) / d, f.far, f.wide)
	if k <= 0 then return end
	k = k * util.PixelVisible(p, d * ROUND, s.seen)
	if k <= 0.002 then return end
	cam.IgnoreZ(true)
	through = true
	facing(f.mat, p, right, up, f.x * wider, f.y * lower, k, dr, dg, db)
	through = false
	cam.IgnoreZ(false)
end
local function view() -- the eye's directions, how dark the map is
	local a, dr, dg, db = EyeAngles(), 1, 1, 1
	if KH2Sora.MapDim then
		local r, g, b = KH2Sora.MapDim() -- a Limit, a Drive, a storm: the map is darker, and this is the map
		dr, dg, db = r or 1, g or 1, b or 1
	end
	return a:Forward(), a:Right(), a:Up(), dr, dg, db
end
local function lens()
	local ahead, right, up, dr, dg, db = view()
	if KH2Sora.BossDark then -- (behind a boss's wall of fire: not darker than that together)
		local k = KH2Sora.BossDark.light()
		dr, dg, db = math.min(dr, k), math.min(dg, k), math.min(db, k)
	end
	flash(got.sun, right, up, ahead, dr, dg, db)
end
local function paint()
	local ahead, right, up, dr, dg, db = view()
	local smooth = GetConVar("kh2sora_fx_smooth")
	local step = Fx.step(CurTime(), smooth ~= nil and smooth:GetBool())
	shapes(got.faces, ahead, right, up, dr, dg, db)
	for _, l in ipairs(got.loops) do drops(got.at, l, step, right, up, dr, dg, db) end
	for _, l in ipairs(more and more.loops or {}) do drops(more.at, l, step, right, up, dr, dg, db) end
end
local function safe(fn) -- -> how long it took | nil: an error, all of it is off
	local t0, tone, fog = SysTime(), render.GetToneMappingScaleLinear(), render.GetFogMode()
	render.SetToneMappingScaleLinear(ONE)
	render.FogMode(MATERIAL_FOG_NONE)
	local ok, err = pcall(fn)
	if quads then
		quads = false
		mesh.End()
	end
	if through then
		through = false
		cam.IgnoreZ(false)
	end
	if pushed then
		pushed = false
		cam.PopModelMatrix()
	end
	if not ok then render.OverrideBlend(false) end
	render.FogMode(fog)
	render.SetToneMappingScaleLinear(tone)
	if not ok then
		broken("error: " .. tostring(err))
		return nil
	end
	return SysTime() - t0
end
local drawn = nil -- the view (cl_townorder.lua) that has its smoke
local function smoke(depth, inSky, sky3d)
	if not on or depth or sky3d or sky3d == nil and inSky or not wanted() then return end -- (as cl_arena.lua mainPass)
	local v = KH2Sora.TownView
	if v ~= nil and v == drawn then return end
	drawn = v
	local before, took = sky, safe(paint)
	sky = 0 -- (counted or not)
	if not took then return end
	local dbg = GetConVar("kh2sora_debug_fx_cost")
	if not (dbg and dbg:GetBool()) then return end
	local ms = (took + before) * 1000
	cost.sum, cost.max, cost.n = cost.sum + ms, math.max(cost.max, ms), cost.n + 1
	if RealTime() >= cost.at then
		log("TOWN effects mean=%.3f max=%.3f ms", cost.sum / cost.n, cost.max)
		cost.sum, cost.max, cost.n, cost.at = 0, 0, 0, RealTime() + 1
	end
end

local function last() -- the lens light, over every effect
	if not (got and got.sun and got.sun.flash) or not wanted() or not ours() then return end
	sky = sky + (safe(lens) or 0) -- (counted with the next picture)
	if KH2Sora.SmearMore then KH2Sora.SmearMore() end -- (glass shows it too: cl_smear.lua)
end

-- ------------------------------------------------------------------ when
local function hide()
	hook.Remove("PostDrawTranslucentRenderables", HOOK)
	hook.Remove("PreDrawEffects", HOOK)
	KH2Sora.TownFxSmoke, drawn = nil, nil
	on, sky = false, 0
end
function KH2Sora.TownFxOff()
	hide()
	if got then free(got) end
	got, more, failed = nil, nil, false
end
function KH2Sora.TownFxShow(o, second)
	if o == got and second == more and on then return end
	hide()
	got, more = o or nil, o and second or nil
	KH2Sora.TownFxOn()
end
function KH2Sora.TownFxFree(o)
	free(o)
	if o == more then return KH2Sora.TownFxShow(got, nil) end
	if o ~= got then return end
	hide()
	got, more = nil, nil
end
function KH2Sora.TownFxTake(t, at, piece, keep)
	if not keep then KH2Sora.TownFxOff() end
	local o = { at = at, meshes = {}, loops = {}, faces = {} }
	if keep then keep.fx = o else got = o end
	if type(t.fx) ~= "table" then return end -- (none here, or an older build)
	local ok, err = pcall(take, o, t.fx, piece)
	if ok then return end
	free(o)
	log("TOWN effects: this area's do not come: %s", tostring(err))
end
function KH2Sora.TownFxOn()
	if on or not got then return end
	on = true
	if failed or not got.sun and #got.loops == 0 and #got.faces == 0 and not (more and #more.loops > 0) then return end
	wide, high = ScrW(), ScrH() -- (at another size the picture is built again)
	KH2Sora.TownFxSmoke = smoke -- (with the town's own see-through things: cl_townorder.lua)
	hook.Add("PostDrawTranslucentRenderables", HOOK, function(depth, inSky, sky3d)
		if KH2Sora.TownOrder then KH2Sora.TownOrder.first(depth, inSky, sky3d) end -- what the town still owes, the smoke with it (cl_townorder.lua)
		smoke(depth, inSky, sky3d) -- (nobody asked: then here)
	end)
	if got.sun and got.sun.flash then hook.Add("PreDrawEffects", HOOK, last) end
	local n = 0
	for _, l in ipairs(got.loops) do n = n + #l.round end
	if got == told then return end
	told = got
	log("TOWN effects sun=%d loops=%d drops=%d%s", got.sun and 1 or 0, #got.loops, n, #got.faces > 0 and " faces=" .. #got.faces or "")
end
