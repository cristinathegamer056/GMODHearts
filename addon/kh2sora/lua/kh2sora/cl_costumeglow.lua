-- Space Paranoids' glowing lines on this client: before each picture the glow's surroundings for this view and its light (core/costumeglow.lua), on the
-- materials of the bodies somebody here wears (his own and the form he is in). Garry's Mod's own setting mat_specular 0 switches reflections off, and the
-- lines would be black: then the same materials get the picture with the glow painted in, which stands still. The engine may load a material anew (that
-- setting, a new screen mode): so what it has is asked of the material itself each time, not remembered.
--   KH2Sora.CostumeGlow(exposure)      the lines' light for another exposure than the map's, until it is called again (cl_arena.lua: 1, then the map's)
local Glow = include("kh2sora/core/costumeglow.lua")
local Forms = include("kh2sora/core/forms.lua")
assert(Glow and Forms, "kh2sora: a core file of cl_costumeglow.lua did not load")
local KEY, DIR = "tr", "models/kh2sora/"
local gen, mats, all -- mats[name] = { m, flat = the painted one's name, tint, own, paint, paintName } | false; all = those in use, a list
local tint
KH2Sora.GenLoad:when("kh2sora/gen/costumes.lua", { mine = true, once = true }, function(t)
	gen = type(t) == "table" and type(t.glow) == "table" and type(t.glow.mats) == "table" and t.glow or nil
	mats, all, tint = {}, {}, nil
end)

local function ask(body)
	local l = body and gen.mats[body]
	for name, flat in pairs(type(l) == "table" and l or {}) do
		if mats[name] == nil then
			local m = Material(DIR .. name)
			mats[name] = m and not m:IsError() and { m = m, flat = flat } or false
			if mats[name] then all[#all + 1] = mats[name] end
		end
	end
end
local function wanted() -- -> somebody wears it
	local any = false
	for _, ply in ipairs(player.GetAll()) do
		if KH2Sora.CostumeOf(ply) == KEY then
			any = true
			ask("sora")
			ask(ply.GetKS_form and Forms.name(ply:GetKS_form()))
		end
	end
	return any
end

local function painted(x) -- mat_specular 0
	if x.paint == nil then
		local f = Material(DIR .. x.flat)
		x.paint = not f:IsError() and f:GetTexture("$basetexture") or false
		x.paintName = x.paint and x.paint:GetName()
	end
	if not x.paint then return end
	local has = x.m:GetTexture("$basetexture")
	if has and has:GetName() == x.paintName then return end
	x.own = has
	x.m:SetTexture("$basetexture", x.paint)
end
local function moving(x, frame)
	if x.own then
		x.m:SetTexture("$basetexture", x.own)
		x.own = nil
	end
	local same = x.m:GetInt("$envmapframe") == frame
	if not same then x.m:SetInt("$envmapframe", frame) end
	-- (frame 0 is what a freshly loaded one has too)
	if not same or frame == 0 or x.tint ~= tint then
		x.tint = tint
		x.m:SetVector("$envmaptint", Vector(tint, tint, tint))
	end
end

function KH2Sora.CostumeGlow(exposure)
	if not gen or not tint then return end -- (nobody wears it, or the lines stand still)
	tint = Glow.tint(render.GetHDREnabled(), exposure)
	for _, x in ipairs(all) do
		if x.tint ~= tint then
			x.tint = tint
			x.m:SetVector("$envmaptint", Vector(tint, tint, tint))
		end
	end
end

local cvSpec
hook.Add("PreDrawOpaqueRenderables", "kh2sora_costumeglow", function(depth, sky, sky3d)
	if not gen or depth or sky3d or sky3d == nil and sky then return end -- (as cl_arena.lua mainPass)
	if not wanted() then tint = nil return end
	cvSpec = cvSpec or GetConVar("mat_specular")
	if cvSpec ~= nil and not cvSpec:GetBool() then
		tint = nil
		for _, x in ipairs(all) do painted(x) end
		return
	end
	local a = EyeAngles()
	local frame = Glow.frame(a.y, a.p, gen.yaws, gen.pitches)
	tint = Glow.tint(render.GetHDREnabled(), render.GetToneMappingScaleLinear().x)
	for _, x in ipairs(all) do moving(x, frame) end
end)
