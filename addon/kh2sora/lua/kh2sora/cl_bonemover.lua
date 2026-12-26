-- GMod keeps what ManipulateBoneScale / Angles / Position set in a client object of its own, "manipulate_bone", one per entity, a child of it. When an
-- entity the server knows goes (a player leaves, a full update makes everybody anew), the engine leaves that object behind for good (measured: one per
-- Sora each time; those of our ClientsideModels it clears itself). So: it goes with its player or boss.
--   KH2Sora.BoneMoved(ent)   said wherever our code sets a bone of such an entity. Only these are looked at: what another addon moves is its own
-- Only client objects (index -1): bones set on the server (the Inflator, "Edit Bones") hang on him in one of the same class, which the server sends; taken
-- away here alone it could cost the connection
local BONES = "manipulate_bone"
local moved = setmetatable({}, { __mode = "k" }) -- entity -> true

function KH2Sora.BoneMoved(ent) moved[ent] = true end

hook.Add("EntityRemoved", "kh2sora_bonemover", function(ent)
	if not moved[ent] then return end
	local list = {}
	for _, e in ipairs(ents.FindByClass(BONES)) do
		if e:EntIndex() == -1 and e:GetParent() == ent then list[#list + 1] = e end
	end
	if not list[1] then return end
	timer.Simple(0, function() -- the engine is through with him then. One that still has a parent stays: a full update names entities that go on standing
		for _, e in ipairs(list) do
			if IsValid(e) and e:EntIndex() == -1 and not IsValid(e:GetParent()) then e:Remove() end
		end
	end)
end)
