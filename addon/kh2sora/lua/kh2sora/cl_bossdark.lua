-- What lies behind a boss's wall of fire is dark while he fights on a normal map (kh2sora_boss_arena 0, not in the hidden arena; Data Axel). Ours, the user's wish (2026-12-25, "Darken what's behind"; D-BOSS-218):
-- KH2 has a black room behind the fire, and the wall is thin at its top; on a map one saw roofs and flags through it. The fire itself stays KH2's.
--   KH2Sora.BossDark.draw(x, y, z, r, k[, at once])   cl_bosswall.lua, before the fire: the ring's middle and radius, k = how much there is of the fire, 0 = none for this player.
--                                                     The dark follows it, half a second for all of it
--   KH2Sora.BossDark.over()    the fire is gone: the dark goes by itself, softly, then nothing of it is left
--   KH2Sora.BossDark.light()   how much of the light behind the wall is left, 1 .. LIGHT (cl_townfx.lua: the sun's light in the lens)
-- How: the picture so far, map, sky and all, is multiplied where it lies outside of the ring. By the depth: the round wall of the ring is drawn as one sees it from within, with a lid far above;
-- what stands before it (floor, figures, all that is inside) keeps its light. The camera may be outside, behind his back: then what is beside the ring or behind the camera is
-- dark too, whatever its depth; only the strip of ground between the camera and the ring is not, and there the fire's near side stands.
-- Setting: kh2sora_boss_dark 1 | 0 (this client only), read every picture.
-- Nobody else sees it: a watcher has the place as it is. A Limit's, a Drive's or his storm's dark is on the map already (KH2Sora.MapDim): together never darker than LIGHT.
-- A mistake in it: one line, "BOSSWALL without the dark behind it: ..", and no more of it.
-- What the engine draws after it (a map's own glass and water, sprites) is as bright as ever. A thing outside of the ring during a Limit or a Drive is a little brighter than the map behind it: their
-- dark lies on the map and not on things, as KH2's, and one cannot tell the two apart here.
if not CLIENT then return end
local HOOK = "kh2sora_bossdark"
local cv = CreateClientConVar("kh2sora_boss_dark", "1", true, false, "Data Axel's fight on the normal map: 1 = what lies behind his wall of fire is dark for you, 0 = as bright as ever (this client only)", 0, 1)
-- of the light: chosen by pictures of the Sandlot with KH2's own fire before it (reckoned): at 0.35 roofs still stand out at the thin top, at 0.15 the place is gone
local LIGHT = 0.25
local TIME, STEP = 0.5, 0.25 -- s: all of it ; the most one picture counts for
local HIGH = 6000 -- u over and under the ring
local NEAR = 12 -- u: a wall so near might be cut off by the eye's own plane: there it is drawn whatever the depth. Nothing fits between
local NEARBY = 50 -- u from the eye: what is drawn like that (its size does not matter)
local SIDES, ROUND = 44, 24
local pi, sin, cos, sqrt = math.pi, math.sin, math.cos, math.sqrt

local mat, last = nil, nil -- last = { x, y, z, r }: the ring's
local broken = false
local v, at = 0, nil -- how much there is of the dark, 0 .. 1 ; when that was
local r_, g_, b_ = 255, 255, 255
local P, ONE = Vector(0, 0, 0), Vector(1, 1, 1)
local function put(x, y, z)
	P:SetUnpacked(x, y, z)
	mesh.Position(P)
	mesh.Color(r_, g_, b_, 255)
	mesh.AdvanceVertex()
end

local ways, outs = {}, {}
local function paint()
	local e = EyePos()
	local ex, ey, ez = e.x, e.y, e.z
	local R, dx, dy = last.r, ex - last.x, ey - last.y
	local d = sqrt(dx * dx + dy * dy)
	local out = d > 1e-3 and math.atan2(dy, dx) or 0 -- the way from the middle to the eye
	-- so far to each side of it there is nothing of the ring to be seen, or its wall is right before the eye
	local half
	if d >= R then half = pi - math.asin(R / d)
	else
		local c = d > 1e-3 and (R * R - d * d - NEAR * NEAR) / (2 * NEAR * d) or 1
		half = c >= 1 and 0 or math.acos(math.max(c, -1))
	end
	local low, high = last.z - HIGH, last.z + HIGH
	for i = 0, SIDES do -- where a look leaves the ring
		local a = half + (2 * pi - 2 * half) * i / SIDES
		local c = cos(a)
		ways[i] = out + a
		outs[i] = math.max(0, -d * c + sqrt(math.max(0, R * R - d * d * (1 - c * c))))
	end
	mesh.Begin(MATERIAL_TRIANGLES, SIDES * 3)
	for i = 1, SIDES do
		local ax, ay = ex + cos(ways[i - 1]) * outs[i - 1], ey + sin(ways[i - 1]) * outs[i - 1]
		local bx, by = ex + cos(ways[i]) * outs[i], ey + sin(ways[i]) * outs[i]
		put(ax, ay, low) put(bx, by, low) put(bx, by, high)
		put(ax, ay, low) put(bx, by, high) put(ax, ay, high)
		put(ex, ey, high) put(ax, ay, high) put(bx, by, high)
	end
	mesh.End()
	if half <= 0 then return end
	cam.IgnoreZ(true)
	mesh.Begin(MATERIAL_TRIANGLES, ROUND * 2)
	for i = 1, ROUND do
		local a, b = out - half + 2 * half * (i - 1) / ROUND, out - half + 2 * half * i / ROUND
		local ax, ay, bx, by = ex + cos(a) * NEARBY, ey + sin(a) * NEARBY, ex + cos(b) * NEARBY, ey + sin(b) * NEARBY
		put(ax, ay, ez) put(bx, by, ez) put(ex, ey, ez + NEARBY)
		put(ax, ay, ez) put(bx, by, ez) put(ex, ey, ez - NEARBY)
	end
	mesh.End()
end

local function level(dim) return math.floor(255 * math.min(1, (1 - (1 - LIGHT) * v) / math.max(dim or 1, 0.01)) + 0.5) end
local function lay()
	if v <= 0 then return end
	local r, g, b
	if KH2Sora.MapDim then r, g, b = KH2Sora.MapDim() end
	r_, g_, b_ = level(r), level(g), level(b)
	if r_ + g_ + b_ >= 765 then return end
	mat = mat or CreateMaterial("kh2sora_bossdark", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$nocull"] = 1, ["$nofog"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 })
	local tone = render.GetToneMappingScaleLinear()
	render.SetToneMappingScaleLinear(ONE)
	render.OverrideBlend(true, BLEND_ZERO, BLEND_SRC_COLOR, BLENDFUNC_ADD) -- the picture x the colour
	render.OverrideDepthEnable(true, false)
	render.SetMaterial(mat)
	local ok, err = pcall(paint)
	cam.IgnoreZ(false)
	render.OverrideDepthEnable(false)
	render.OverrideBlend(false)
	render.SetToneMappingScaleLinear(tone)
	if ok then return end
	broken, v = true, 0
	KH2Sora.Log("BOSSWALL without the dark behind it: %s", tostring(err))
end
local function follow(k)
	local now = RealTime()
	local step = math.max(0, math.min(now - (at or now), STEP)) / TIME
	at = now
	v = k > v and math.min(k, v + step) or math.max(k, v - step)
	if v <= 0 and k <= 0 then at = now end
end

local D, alone = {}, false
local function stop()
	if not alone then return end
	alone = false
	hook.Remove("PostDrawOpaqueRenderables", HOOK)
end
function D.draw(x, y, z, r, k, soon)
	stop()
	if broken then return end
	last = last or {}
	last.x, last.y, last.z, last.r = x, y, z, r
	if not cv:GetBool() then k = 0 end -- (softly too)
	if soon then v, at = k, RealTime() else follow(k) end
	lay()
end
function D.light() return 1 - (1 - LIGHT) * v end
function D.over()
	if alone or v <= 0 then return end
	alone = true
	hook.Add("PostDrawOpaqueRenderables", HOOK, function(depth, sky, sky3d)
		if depth or sky3d or sky3d == nil and sky or render.GetRenderTarget() then return end -- (as cl_arena.lua mainPass)
		follow(0)
		if v <= 0 or KH2Sora.ArenaSkip then
			v = 0
			return stop()
		end
		if KH2Sora.TownOrder and KH2Sora.TownOrder.late(lay) then return end
		lay()
	end)
end
KH2Sora.BossDark = D
