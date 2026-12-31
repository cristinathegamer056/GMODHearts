-- The fighters' shadows in a boss arena (D-BOSS-200), a part of cl_arena.lua: KH2's silhouettes from straight above, on the arena's own floor. On the
-- normal map the fighters have GMod's shadows (the boss has none there), and nothing here runs.
-- How: each fighter is drawn once more, all white, on a page of our own (seen from above, core/arenashadow.lua TILE). The floor's pieces that take a shadow
-- mark the screen as they are drawn (stencil 1); the page is made a little soft, as KH2's edges are; then each silhouette is laid on the floor under him and takes its part of the light that is there.
--   KH2Sora.ArenaShadow = { take(o, list), mark(on), lay(o, push, pop), clean() }
--     take     o = the arena (cl_arena.lua: place, surf, flat), list = { { ent | at = its place, kind, draw = fn, dark = of the ground's colour, 0 .. 1 | nil: 1 }, .. } -> how many shadows there are
--     mark     what is drawn from here on takes shadows | false: does not | nil: leaves the floor's marks as they are
--     lay      after the solid floor. Axel: before its lights, which take none; Roxas: after his glass's glow, else that lights them up again (seen: 0.61 of
--              the light left under one, KH2 0.49 to 0.57; its glow is made of the picture that has them already)
--     wanted   the player wants them (kh2sora_boss_shadows; read every picture). Not: cl_arena.lua gives take an empty list; nothing is drawn, made or marked
--     clean    whatever of the engine's state is still ours goes back (after an error too)
-- For Twilight Town (cl_townshadow.lua, D-TOWN-12), on the same page with smaller tiles; a silhouette stays there until it is made anew:
--     keep(list, p, now, failed)   makes those of list anew; a mistake in one's draw costs only his: failed(f, err). { key, ent | at, kind, half | nil, draw, x, y, z (his place against p, set here), thing = not a figure: at is its middle }
--     kept(key) -> r | nil   his silhouette: r.u, v, w its place on the page; r.half; r.ox, oy its middle, r.mx, my, hip his hips, all against his place; r.none; r.made
--     use(r)   he has a shadow in this picture: nobody else gets his tile
--     paint(v, n, shadows, ms)   lays n numbers of v, six a corner: x, y, z, u, v, strength 0 .. 255. ms = the time until here
--     forget() all of them (the arena has used the page; the town is gone)
-- For both: of(e, draw) -> one of list: a fighter, a boss, his weapon, anybody ; alpha(e) -> how much he is to be seen ; bare(e) a form without a shadow ;
--     weapon(p) draws what he holds ; other(e) an NPC
-- A fighter's draw runs twice in such a picture, and so do other addons' PrePlayerDraw / PostPlayerDraw hooks on him: what they draw then is on the page too (white).
-- Setting: kh2sora_boss_shadows 1 = shadows in the arena, 0 = none (this client only)
-- kh2sora_debug_fx_cost 1: once a second "ARENA | TOWN shadows n= mean= ms max= ms draw= soft= lay= ms" (the processor's time for take and lay; of its mean:
-- the fighters drawn once more, the page made soft, the shadows laid; what is left of it: where they are)
local Arena = include("kh2sora/core/arena.lua")
local Shadow = include("kh2sora/core/arenashadow.lua")
assert(Arena and Shadow, "kh2sora: a core file of cl_arenashadow.lua did not load")

local A = {}
local cv = CreateClientConVar("kh2sora_boss_shadows", "1", true, false, "Boss fights in the boss's arena: 1 = the fighters have shadows, 0 = none, which is faster (this client only)", 0, 1)
function A.wanted() return cv:GetBool() end
A.floors = Shadow.floors
local page, page2, white, dark, soft, soft2 -- the page and one to soften it; the material of a silhouette, the one that lays it, the two pages' for softening
local shades, n = {}, 0
local onPage, inView, masked, blended, noDepth = false, false, false, false, false
local fog = nil -- the street's haze while the page is painted. With it nothing on the page is black: GMod's own rectangle takes 0.017 of the haze's colour at no distance at all (its line
-- begins before the eye: core/townsky.lua engine), made soft it was twice that, and the whole place of a silhouette lay on the street as a faint square (decided, 2026-12-25)
local function clear() -- the page is painted from here on ; A.clean() puts the haze back
	if fog == nil then fog = render.GetFogMode() end
	render.FogMode(MATERIAL_FOG_NONE)
end
local cost = { ms = 0, sum = 0, max = 0, n = 0, at = 0, draw = 0, soft = 0, lay = 0 }

local tiles, owner = {}, {} -- the town's silhouettes: [key] = r ; [tile] = key

local function make()
	-- clamped, no smaller copies (cl_face.lua's flags)
	local function sheet(name) return GetRenderTargetEx(name, Shadow.PAGE, Shadow.PAGE, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_NONE, 4 + 8 + 256, 0, IMAGE_FORMAT_BGRA8888) end
	page, page2 = sheet("kh2sora_arenashadow"), sheet("kh2sora_arenashadow2")
	local function of(name, rt, more)
		local kv = { ["$basetexture"] = rt:GetName(), ["$vertexcolor"] = 1, ["$nocull"] = 1, ["$nofog"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1, ["$additive"] = more }
		local m = CreateMaterial(name, "UnlitGeneric", kv)
		m:SetTexture("$basetexture", rt)
		return m
	end
	white = CreateMaterial("kh2sora_arenashadow_w", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$model"] = 1, ["$nocull"] = 1, ["$nofog"] = 1 })
	dark = of("kh2sora_arenashadow_d", page)
	soft, soft2 = of("kh2sora_arenashadow_s", page, 1), of("kh2sora_arenashadow_s2", page2, 1)
end

local function wipe(list) -- (in a 2D view of the page)
	surface.SetDrawColor(0, 0, 0, 255)
	for _, f in ipairs(list) do
		local x, y = Shadow.tile(f.tile, Shadow.TOWN, Shadow.TOWN)
		surface.DrawRect(x, y, Shadow.TOWN, Shadow.TOWN)
	end
end

-- one page onto the other (as much of it as has tiles in use; with a list its tiles alone), five times side by side (dx, dy pixels apart), each with its share of the light
local PIX = Vector(0, 0, 0) -- used again: the engine copies it
local function soften(to, mat, dx, dy, list)
	clear()
	render.PushRenderTarget(to)
	onPage = true
	local apart = list and to == page -- (the other tiles there are to stay)
	if not apart then render.Clear(0, 0, 0, 255) end -- (the page has no depth: asked to clear that too, nothing is cleared)
	cam.Start2D()
	inView = "2D"
	if apart then wipe(list) end
	render.SetMaterial(mat)
	local x_, y_, w_, h_ = 0, 0, Shadow.used(n)
	mesh.Begin(MATERIAL_QUADS, #Shadow.SOFT * (list and #list or 1))
	for t = 1, list and #list or 1 do
		if list then
			x_, y_ = Shadow.tile(list[t].tile, Shadow.TOWN, Shadow.TOWN)
			w_, h_ = Shadow.TOWN, Shadow.TOWN
		end
		for i, w in ipairs(Shadow.SOFT) do
			local x, y = (i - 3) * dx, (i - 3) * dy
			for k = 0, 3 do
				local a, b = (k == 1 or k == 2) and 1 or 0, k >= 2 and 1 or 0
				PIX.x, PIX.y = x + x_ + a * w_, y + y_ + b * h_
				mesh.Position(PIX)
				mesh.TexCoord(0, (x_ + a * w_) / Shadow.PAGE, (y_ + b * h_) / Shadow.PAGE)
				mesh.Color(w, w, w, 255)
				mesh.AdvanceVertex()
			end
		end
	end
	mesh.End()
	inView = false
	cam.End2D()
	onPage = false
	render.PopRenderTarget()
end

local function boneOf(e, name)
	local id = e:LookupBone(name)
	return id and e:GetBonePosition(id) or nil
end
-- a form without a shadow (FormDrawn: the one he was last drawn in)
local function bare(e)
	return e and e:IsPlayer() and KH2Sora.FormDrawn and Shadow.NONE[KH2Sora.FormDrawn(e) or ""] or false
end
-- the places of what flies off him now
local function flying(e, kind)
	local t = {}
	for _, b in ipairs(Shadow.FLY[kind] or {}) do t[#t + 1] = boneOf(e, b) end
	if kind == "fighter" and e:IsPlayer() and KH2Sora.PartEnt then
		for _, part in ipairs({ "keyblade", "keyblade_l" }) do
			local kb = KH2Sora.PartEnt(e, part)
			if IsValid(kb) then
				for _, b in ipairs(Shadow.BLADE) do
					local at = boneOf(kb, b)
					if at then t[#t + 1] = at break end
				end
			end
		end
	end
	return t
end

A.bare = bare

function A.weapon(p) -- what a fighter holds: an entity of its own
	local w = p:GetActiveWeapon()
	if not IsValid(w) or w:GetNoDraw() then return end
	if w.RenderOverride then w:RenderOverride()
	elseif w.DrawWorldModel then w:DrawWorldModel()
	else w:DrawModel() end
end
function A.other(e)
	if e.RenderOverride then e:RenderOverride() elseif e.Draw then e:Draw() else e:DrawModel() end
	if e.GetActiveWeapon then A.weapon(e) end
end
function A.alpha(e)
	if e.kh2sora_ally and e.GetMHide and e:GetMHide() == 1 then return 0 end
	return e.kh2sora_boss and KH2Sora.BossAlpha and KH2Sora.BossAlpha(e) or 1
end
function A.of(e, draw)
	local f = { ent = e, alpha = A.alpha(e), kind = e.kh2sora_ally and "weapon" or e.kh2sora_boss and e.GetBossName and e:GetBossName() or "fighter" }
	function f.draw()
		if e.kh2sora_boss and f.alpha < 1 then KH2Sora.BossDraw(e, true) else draw() end
		if e:IsPlayer() then A.weapon(e) end
	end
	return f
end

-- his silhouette, px pixels wide at tx, ty: at = his place, mid = his hips; x, y = they against p, along its directions c, s. -> its middle, its half
local function shoot(p, f, at, mid, x, y, c, s, tx, ty, px)
	render.MaterialOverride(white) -- (each time: somebody's own draw may have taken it off)
	local ox, oy, H = 0, 0, f.half
	if not H then
		local off = {}
		for i, b in ipairs(f.ent and flying(f.ent, f.kind) or {}) do
			local bx, by = b.x - mid.x, b.y - mid.y
			off[i] = { bx * c + by * s, by * c - bx * s }
		end
		ox, oy, H = Shadow.box(f.kind, off)
	end
	x, y = x + ox, y + oy
	cam.Start({ type = "3D", x = tx, y = ty, w = px, h = px, origin = Vector(p.x + x * c - y * s, p.y + x * s + y * c, math.max(at.z, mid.z) + 200), angles = Angle(90, p.yaw, 0),
		znear = 1, zfar = 1000, ortho = { left = -H, right = H, top = -H, bottom = H } })
	inView = true
	local t1 = SysTime()
	render.SetColorModulation(1, 1, 1) -- (the engine sets them for each thing it draws, and the last one's stay: a black crate's would make him no shadow at all)
	render.SetBlend(1)
	KH2Sora.ShadowPage = true -- (cl_parts.lua: without the hidden body)
	f.draw()
	KH2Sora.ShadowPage = nil
	cost.draw = cost.draw + (SysTime() - t1) * 1000
	inView = false
	cam.End()
	return x, y, H
end

function A.take(o, list, floors) -- floors(x, y in the arena's own directions) -> on how many floors a shadow lies there | nil: one
	local t0 = SysTime()
	n = 0
	if #list == 0 then return 0 end
	if not page then make() end
	local p, eye = o.place, EyePos()
	local c, s = math.cos(math.rad(p.yaw)), math.sin(math.rad(p.yaw))
	for _, f in ipairs(list) do
		if n >= Shadow.MAX then break end
		local e = f.ent
		local none = bare(e) -- (asked before he is drawn: nothing of him may be on the page)
		-- he is put where he is drawn first (held in a capture that is metres from his place), then asked for his bones
		if e and e:IsPlayer() and KH2Sora.ApplyDrawOrigin then KH2Sora.ApplyDrawOrigin(e) end
		local at = e and e:GetPos() or f.at
		local hips = e and boneOf(e, "b000") or nil
		local mid = hips or at
		local dx, dy = mid.x - p.x, mid.y - p.y
		local x, y = dx * c + dy * s, dy * c - dx * s -- in the arena's own directions
		if not none and x * x + y * y < (p.r + Shadow.HALF) ^ 2 then
			local floor = p.z + o.surf.z(x, y)
			local strong = Shadow.strength(Shadow.lift(at.z, hips and hips.z, floor), math.sqrt((at.x - eye.x) ^ 2 + (at.y - eye.y) ^ 2 + (at.z - eye.z) ^ 2), f.dark) * (f.alpha or 1)
			if strong > 0 then
				if not onPage then
					A.forget() -- (the town's)
					render.PushRenderTarget(page)
					onPage = true
					clear()
					render.Clear(0, 0, 0, 255) -- (the page has no depth: asked to clear that too, nothing is cleared)
				end
				n = n + 1
				local px, H = Shadow.px(f.kind), nil
				local tx, ty = Shadow.tile(n, px)
				x, y, H = shoot(p, f, at, mid, x, y, c, s, tx, ty, px)
				local q = shades[n] or {}
				shades[n] = q
				if bare(e) then strong = 0 end -- (his form's first picture: only the draw told; the tile is spent, nobody else gets it, lay leaves it out)
				q.times = floors and floors(x, y) or 1
				q.x, q.y, q.half, q.strong, q.u, q.v, q.w = x, y, H, strong, tx / Shadow.PAGE, ty / Shadow.PAGE, px / Shadow.PAGE
			end
		end
	end
	A.clean()
	if n > 0 then
		local t1 = SysTime()
		soften(page2, soft, Shadow.STEP, 0)
		soften(page, soft2, 0, Shadow.STEP)
		A.clean()
		cost.soft = cost.soft + (SysTime() - t1) * 1000
	end
	cost.ms = (SysTime() - t0) * 1000
	return n
end

-- ------------------------------------------------------------------ Twilight Town
function A.kept(key) return tiles[key] end
function A.use(r) r.used = FrameNumber() end
function A.forget() tiles, owner = {}, {} end

local function tileFor(key) -- his own; else a free one; else that of whoever has had no shadow the longest
	local r = tiles[key]
	if r then return r end
	local best, oldest = nil, FrameNumber()
	for i = 1, Shadow.TOWN_MAX do
		local other = owner[i] ~= nil and tiles[owner[i]] or nil
		if not other then best = i break end
		if other.used < oldest then best, oldest = i, other.used end
	end
	if not best then return nil end
	if owner[best] ~= nil then tiles[owner[best]] = nil end
	r = { tile = best }
	owner[best], tiles[key] = key, r
	return r
end

local fresh = {}
function A.keep(list, p, now, failed)
	if #list == 0 then return end
	if not page then make() end
	local first = next(tiles) == nil
	for i = #fresh, 1, -1 do fresh[i] = nil end
	for _, f in ipairs(list) do
		local r = tileFor(f.key)
		if r then
			A.use(r)
			f.tile = r.tile
			fresh[#fresh + 1] = f
		end
	end
	if #fresh == 0 then return end
	render.PushRenderTarget(page)
	onPage = true
	clear()
	if first then render.Clear(0, 0, 0, 255) end
	cam.Start2D()
	inView = "2D"
	wipe(fresh)
	inView = false
	cam.End2D()
	for _, f in ipairs(fresh) do
		local e, r = f.ent, tiles[f.key]
		if e and e:IsPlayer() and KH2Sora.ApplyDrawOrigin then KH2Sora.ApplyDrawOrigin(e) end -- (as in take)
		local at = e and not f.thing and e:GetPos() or f.at
		if not f.thing then f.x, f.y, f.z = at.x - p.x, at.y - p.y, at.z - p.z end
		local hips = e and not f.thing and boneOf(e, "b000") or nil
		local mid = hips or at
		local px = Shadow.px(f.kind)
		local tx, ty = Shadow.tile(r.tile, px, Shadow.TOWN)
		local mx, my = mid.x - p.x, mid.y - p.y
		local ok, x, y, H = pcall(shoot, p, f, at, mid, mx, my, 1, 0, tx, ty, px)
		if not ok then
			if inView then cam.End() end
			inView = false
			tiles[f.key], owner[r.tile] = nil, nil
			failed(f, x)
		else
			r.u, r.v, r.w, r.half, r.ox, r.oy = tx / Shadow.PAGE, ty / Shadow.PAGE, px / Shadow.PAGE, H, x - f.x, y - f.y
			r.mx, r.my, r.hip, r.made, r.none = mx - f.x, my - f.y, hips and hips.z - at.z or nil, now, bare(e) -- (his form's first picture: only the draw told)
		end
	end
	A.clean()
	local t1 = SysTime()
	soften(page2, soft, Shadow.STEP, 0, fresh)
	soften(page, soft2, 0, Shadow.STEP, fresh)
	A.clean()
	cost.soft = cost.soft + (SysTime() - t1) * 1000
end

function A.mark(takes)
	if n == 0 then return end
	masked = true
	render.SetStencilEnable(takes ~= nil)
	if takes == nil then return end
	render.SetStencilWriteMask(255)
	render.SetStencilTestMask(255)
	render.SetStencilReferenceValue(takes and 1 or 0)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.SetStencilPassOperation(STENCIL_REPLACE)
	render.SetStencilFailOperation(STENCIL_KEEP)
	render.SetStencilZFailOperation(STENCIL_KEEP)
end

local function said(what, n)
	local cv = GetConVar("kh2sora_debug_fx_cost")
	if not (cv and cv:GetBool()) then
		cost.draw, cost.soft, cost.lay = 0, 0, 0
		return
	end
	cost.sum, cost.max, cost.n = cost.sum + cost.ms, math.max(cost.max, cost.ms), cost.n + 1
	if RealTime() < cost.at then return end
	KH2Sora.Log("%s shadows n=%d mean=%.2f ms max=%.2f ms draw=%.2f soft=%.2f lay=%.2f ms", what, n, cost.sum / cost.n, cost.max, cost.draw / cost.n, cost.soft / cost.n, cost.lay / cost.n)
	cost.sum, cost.max, cost.n, cost.at, cost.draw, cost.soft, cost.lay = 0, 0, 0, RealTime() + 1, 0, 0, 0
end

-- a corner of the shadow q, of the strength g (one function and one Vector for all: up to thousands of corners a picture on uneven ground)
local q, g, corner = nil, 0, Vector(0, 0, 0)
local function put(x, y, z, u, v)
	corner:SetUnpacked(x, y, z)
	mesh.Position(corner)
	mesh.TexCoord(0, q.u + u * q.w, q.v + v * q.w)
	mesh.Color(g, g, g, 255)
	mesh.AdvanceVertex()
end

function A.lay(o, push, pop)
	if n == 0 then return end
	local t0 = SysTime()
	A.mark(true)
	render.SetStencilCompareFunction(STENCIL_EQUAL)
	render.SetStencilPassOperation(STENCIL_KEEP)
	-- the floor's light x (1 - how much is taken)
	blended = true
	render.OverrideBlend(true, BLEND_ZERO, BLEND_ONE_MINUS_SRC_COLOR, BLENDFUNC_ADD)
	noDepth = o.flat -- (as the floor's lights: cl_arena.lua)
	push(o.flat and o.world or o.over)
	cam.IgnoreZ(o.flat)
	render.OverrideDepthEnable(true, false) -- (without the depth test it would stand in front of everything drawn later)
	render.SetMaterial(dark)
	for i = 1, n do
		q = shades[i]
		g = math.floor(q.strong * 255 + 0.5)
		local size = g > 0 and Arena.patchSize(o.surf, q.x, q.y, q.half) or 0
		for _ = 1, size > 0 and q.times or 0 do
			mesh.Begin(MATERIAL_TRIANGLES, size)
			Arena.patch(o.surf, q.x, q.y, q.half, put)
			mesh.End()
		end
	end
	pop()
	A.clean()
	local ms = (SysTime() - t0) * 1000
	cost.ms, cost.lay = cost.ms + ms, cost.lay + ms
	said("ARENA", n)
end

local MOST = 8000 * 18 -- numbers for one mesh: 8000 triangles
function A.paint(v, count, shadows, before)
	local t0 = SysTime()
	blended = true
	render.OverrideBlend(true, BLEND_ZERO, BLEND_ONE_MINUS_SRC_COLOR, BLENDFUNC_ADD)
	render.OverrideDepthEnable(true, false) -- (as in lay)
	render.SetMaterial(dark)
	for from = 0, count - 1, MOST do
		local to = math.min(from + MOST, count)
		mesh.Begin(MATERIAL_TRIANGLES, (to - from) / 18)
		for i = from, to - 6, 6 do
			local s = v[i + 6]
			corner:SetUnpacked(v[i + 1], v[i + 2], v[i + 3])
			mesh.Position(corner)
			mesh.TexCoord(0, v[i + 4], v[i + 5])
			mesh.Color(s, s, s, 255)
			mesh.AdvanceVertex()
		end
		mesh.End()
	end
	A.clean()
	local ms = (SysTime() - t0) * 1000
	cost.ms, cost.lay = before + ms, cost.lay + ms
	said("TOWN", shadows)
end

function A.clean()
	KH2Sora.ShadowPage = nil
	if inView == "2D" then cam.End2D() elseif inView then cam.End() end
	inView = false
	if onPage then
		onPage = false
		render.MaterialOverride(nil)
		render.PopRenderTarget()
	end
	if fog ~= nil then
		render.FogMode(fog)
		fog = nil
	end
	if blended then blended = false render.OverrideBlend(false) render.OverrideDepthEnable(false) end
	if noDepth then noDepth = false cam.IgnoreZ(false) end
	if masked then
		masked = false
		render.SetStencilEnable(false)
		render.SetStencilReferenceValue(0)
		render.SetStencilCompareFunction(STENCIL_ALWAYS)
		render.SetStencilPassOperation(STENCIL_KEEP)
		render.ClearStencil()
	end
end

KH2Sora.ArenaShadow = A
