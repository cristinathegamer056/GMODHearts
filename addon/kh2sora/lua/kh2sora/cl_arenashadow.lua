-- The fighters' shadows in a boss arena (D-BOSS-200), a part of cl_arena.lua: KH2's silhouettes from straight above, on the arena's own floor. On the
-- normal map the fighters have GMod's shadows (the boss has none there), and nothing here runs.
-- How: each fighter is drawn once more, all white, on a page of our own (seen from above, core/arenashadow.lua TILE). The floor's pieces that take a shadow
-- mark the screen as they are drawn (stencil 1); the page is made a little soft, as KH2's edges are; then each silhouette is laid on the floor under him and takes its part of the light that is there.
--   KH2Sora.ArenaShadow = { take(o, list), mark(on), lay(o, push, pop), clean() }
--     take     o = the arena (cl_arena.lua: place, surf, flat), list = { { ent | at = its place, kind, draw = fn }, .. } -> how many shadows there are
--     mark     what is drawn from here on takes shadows | false: does not | nil: leaves the floor's marks as they are
--     lay      after the solid floor. Axel: before its lights, which take none; Roxas: after his glass's glow, else that lights them up again (seen: 0.61 of
--              the light left under one, KH2 0.49 to 0.57; its glow is made of the picture that has them already)
--     wanted   the player wants them (kh2sora_boss_shadows; read every picture). Not: cl_arena.lua gives take an empty list; nothing is drawn, made or marked
--     clean    whatever of the engine's state is still ours goes back (after an error too)
-- A fighter's draw runs twice in such a picture, and so do other addons' PrePlayerDraw / PostPlayerDraw hooks on him: what they draw then is on the page too (white).
-- Setting: kh2sora_boss_shadows 1 = shadows in the arena, 0 = none (this client only)
-- kh2sora_debug_fx_cost 1: once a second "ARENA shadows n= mean= ms max= ms draw= soft= lay= ms" (the processor's time for take and lay; of its mean:
-- the fighters drawn once more, the page made soft, the shadows laid; what is left of it: where they are)
local Arena = include("kh2sora/core/arena.lua")
local Shadow = include("kh2sora/core/arenashadow.lua")
assert(Arena and Shadow, "kh2sora: a core file of cl_arenashadow.lua did not load")

local A = {}
local cv = CreateClientConVar("kh2sora_boss_shadows", "1", true, false, "Boss fights in the boss's arena: 1 = the fighters have shadows, 0 = none, which is faster (this client only)", 0, 1)
function A.wanted() return cv:GetBool() end
local page, page2, white, dark, soft, soft2 -- the page and one to soften it; the material of a silhouette, the one that lays it, the two pages' for softening
local shades, n = {}, 0
local onPage, inView, masked, blended, noDepth = false, false, false, false, false
local cost = { ms = 0, sum = 0, max = 0, n = 0, at = 0, draw = 0, soft = 0, lay = 0 }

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

-- one page onto the other (as much of it as has tiles in use), five times side by side (dx, dy pixels apart), each with its share of the light
local function soften(to, mat, dx, dy)
	render.PushRenderTarget(to)
	onPage = true
	render.Clear(0, 0, 0, 255) -- (the page has no depth: asked to clear that too, nothing is cleared)
	cam.Start2D()
	inView = "2D"
	render.SetMaterial(mat)
	local w_, h_ = Shadow.used(n)
	mesh.Begin(MATERIAL_QUADS, #Shadow.SOFT)
	for i, w in ipairs(Shadow.SOFT) do
		local x, y = (i - 3) * dx, (i - 3) * dy
		for k = 0, 3 do
			local a, b = (k == 1 or k == 2) and 1 or 0, k >= 2 and 1 or 0
			mesh.Position(Vector(x + a * w_, y + b * h_, 0))
			mesh.TexCoord(0, a * w_ / Shadow.PAGE, b * h_ / Shadow.PAGE)
			mesh.Color(w, w, w, 255)
			mesh.AdvanceVertex()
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

function A.take(o, list)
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
			local strong = Shadow.strength(Shadow.lift(at.z, hips and hips.z, floor), math.sqrt((at.x - eye.x) ^ 2 + (at.y - eye.y) ^ 2 + (at.z - eye.z) ^ 2)) * (f.alpha or 1)
			if strong > 0 then
				if not onPage then
					render.PushRenderTarget(page)
					onPage = true
					render.Clear(0, 0, 0, 255) -- (the page has no depth: asked to clear that too, nothing is cleared)
				end
				render.MaterialOverride(white) -- (each time: somebody's own draw may have taken it off)
				local off = {}
				for i, b in ipairs(e and flying(e, f.kind) or {}) do
					local bx, by = b.x - mid.x, b.y - mid.y
					off[i] = { bx * c + by * s, by * c - bx * s }
				end
				local ox, oy, H = Shadow.box(f.kind, off)
				x, y = x + ox, y + oy
				n = n + 1
				local px = Shadow.px(f.kind)
				local tx, ty = Shadow.tile(n, px)
				cam.Start({ type = "3D", x = tx, y = ty, w = px, h = px, origin = Vector(p.x + x * c - y * s, p.y + x * s + y * c, math.max(at.z, mid.z) + 200), angles = Angle(90, p.yaw, 0),
					znear = 1, zfar = 1000, ortho = { left = -H, right = H, top = -H, bottom = H } })
				inView = true
				local t1 = SysTime()
				f.draw()
				cost.draw = cost.draw + (SysTime() - t1) * 1000
				inView = false
				cam.End()
				local q = shades[n] or {}
				shades[n] = q
				if bare(e) then strong = 0 end -- (his form's first picture: only the draw told; the tile is spent, nobody else gets it, lay leaves it out)
				q.x, q.y, q.half, q.strong, q.u, q.v, q.w = x, y, H, strong, tx / Shadow.PAGE, ty / Shadow.PAGE, px / Shadow.PAGE
			end
		end
	end
	A.clean()
	if n > 0 then
		local t1 = SysTime()
		soften(page2, soft, Shadow.STEP, 0)
		soften(page, soft2, 0, Shadow.STEP)
		cost.soft = cost.soft + (SysTime() - t1) * 1000
	end
	cost.ms = (SysTime() - t0) * 1000
	return n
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

local function said()
	local cv = GetConVar("kh2sora_debug_fx_cost")
	if not (cv and cv:GetBool()) then
		cost.draw, cost.soft, cost.lay = 0, 0, 0
		return
	end
	cost.sum, cost.max, cost.n = cost.sum + cost.ms, math.max(cost.max, cost.ms), cost.n + 1
	if RealTime() < cost.at then return end
	KH2Sora.Log("ARENA shadows n=%d mean=%.2f ms max=%.2f ms draw=%.2f soft=%.2f lay=%.2f ms", n, cost.sum / cost.n, cost.max, cost.draw / cost.n, cost.soft / cost.n, cost.lay / cost.n)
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
		if size > 0 then
			mesh.Begin(MATERIAL_TRIANGLES, size)
			Arena.patch(o.surf, q.x, q.y, q.half, put)
			mesh.End()
		end
	end
	pop()
	A.clean()
	local ms = (SysTime() - t0) * 1000
	cost.ms, cost.lay = cost.ms + ms, cost.lay + ms
	said()
end

function A.clean()
	if inView == "2D" then cam.End2D() elseif inView then cam.End() end
	inView = false
	if onPage then
		onPage = false
		render.MaterialOverride(nil)
		render.PopRenderTarget()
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
