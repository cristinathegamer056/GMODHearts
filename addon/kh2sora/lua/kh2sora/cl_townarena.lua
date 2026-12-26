-- The hidden arena on this screen (rules: core/townarena.lua): the floor itself, for who has no boss's own arena in his build (cl_arena.lua: who has it sees that, whatever
-- kh2sora_boss_arena says), for one up there who does not fight, and for the moments before and after it.
-- Only for who is up there. Nothing runs before the floor's entity draws.
--   KH2Sora.TownArenaHere() -> bool      this player is up there, and the floor is solid on his PC
--   KH2Sora.TownArenaDraw(ent)           entities/kh2sora_townarena.lua
--   KH2Sora.TownArenaHides(ent) -> bool  fighting up there while he is not, or the other way round: not to be seen (a boss's effects: cl_bossfx.lua, cl_bosswall.lua)
if not CLIENT then return end
local Arena = include("kh2sora/core/arena.lua")
assert(Arena, "kh2sora: core/arena.lua did not load")
local STEP = 128 -- u: a tile (ours)
local TILES = { { 74, 80, 104 }, { 60, 66, 88 } } -- (ours, nothing of KH2)
local HOOK = "kh2sora_townarena"
local ONE, GREY = Vector(1, 1, 1), Vector(1, 1, 1)
local mesh, mat, place = nil, nil, nil

function KH2Sora.TownArenaHere()
	local e, me = KH2Sora.TownArenaFloor(), LocalPlayer()
	return e ~= nil and e.built == true and IsValid(me) and KH2Sora.TownArenaUp(me)
end
function KH2Sora.TownArenaHides(e)
	local me = LocalPlayer()
	return IsValid(me) and IsValid(e) and KH2Sora.TownArenaApart(me, e) == true
end

local function drop()
	if mesh and mesh:IsValid() then mesh:Destroy() end
	mesh = nil
end
local function build()
	mat = mat or CreateMaterial("kh2sora_townarena_flat", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$nocull"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 })
	local H, t = KH2Sora.TownArena.HALF, {}
	for i = 0, 2 * H / STEP - 1 do
		for k = 0, 2 * H / STEP - 1 do
			local c = TILES[(i + k) % 2 + 1]
			local x, y, col = i * STEP - H, k * STEP - H, Color(c[1], c[2], c[3], 255)
			local a, b, d, e = Vector(x, y, 0), Vector(x + STEP, y, 0), Vector(x + STEP, y + STEP, 0), Vector(x, y + STEP, 0)
			for _, p in ipairs({ a, d, b, a, e, d }) do t[#t + 1] = { pos = p, u = 0, v = 0, color = col } end
		end
	end
	mesh = Mesh(mat)
	mesh:BuildFromTriangles(t)
	hook.Add("OnScreenSizeChanged", HOOK, drop)
	hook.Add("ShutDown", HOOK, drop)
end

function KH2Sora.TownArenaDraw(e)
	if not KH2Sora.TownArenaHere() or KH2Sora.ArenaCovers and KH2Sora.ArenaCovers() then return end
	if not (mesh and mesh:IsValid()) then build() end
	place = place or Matrix()
	place:SetTranslation(e:GetPos())
	local r, g, b = 1, 1, 1
	if KH2Sora.MapDim then r, g, b = KH2Sora.MapDim() end -- (a Limit, a Drive, a boss's storm: this is the map now)
	GREY.x, GREY.y, GREY.z = Arena.gain(r or 1), Arena.gain(g or 1), Arena.gain(b or 1)
	local tone = render.GetToneMappingScaleLinear()
	render.SetToneMappingScaleLinear(ONE)
	mat:SetVector("$color2", GREY)
	render.SetMaterial(mat)
	cam.PushModelMatrix(place)
	mesh:Draw()
	cam.PopModelMatrix()
	render.SetToneMappingScaleLinear(tone)
end
