-- A Keyblade in the colours of the world whose costume he wears (KH2 has a copy of all 24 for Halloween Town, Space Paranoids and Timeless River; Christmas
-- Town takes Halloween Town's: core/costume.lua Costume.KB): the same model with other pictures, by this PC's own build (gen/costumes.lua kb).
--   KH2Sora.KbDress(ent, ply)      ent = a Keyblade model drawn for him; called when it is made, and before each draw of one that several Soras share. Sets
--     only what has changed. A build without that picture: the normal one
local Costume = include("kh2sora/core/costume.lua")
assert(Costume, "kh2sora: costume.lua failed to load")
local kb = nil
local wears = setmetatable({}, { __mode = "k" }) -- ent -> the world whose colours it has | nil
KH2Sora.GenLoad:when("kh2sora/gen/costumes.lua", { mine = true, once = true }, function(t) kb = type(t) == "table" and t.kb or nil end)

local function copy(m, world)
	local r = kb and kb[m]
	local n = r and r[world]
	return n and KH2Sora.HasFile("materials/models/kh2sora/" .. n .. ".vmt") and "models/kh2sora/" .. n or nil
end

function KH2Sora.KbDress(ent, ply)
	if not IsValid(ent) then return end
	local world = kb and Costume.KB[KH2Sora.CostumeOf(ply)] or nil
	if wears[ent] == world then return end
	local was = wears[ent]
	wears[ent] = world
	for i, m in ipairs(ent:GetMaterials()) do
		m = m:match("kh2sora/([%w_]+)$")
		local new = m and world and copy(m, world) or nil
		if new or was and m and copy(m, was) then ent:SetSubMaterial(i - 1, new) end
	end
end
