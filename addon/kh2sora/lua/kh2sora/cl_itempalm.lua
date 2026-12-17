-- Where an item's sparks start (cl_fx.lua KH2Sora.FX.item, element 0): his palm on the motion's trigger frame, as KH2 (EXE).
-- Not read from the drawn Sora: his bones are those of the last drawn frame, so after a slow frame the hand was still down (and another
-- player is drawn a little late). A hidden model of the same file is posed once on that frame; the palm's place from the origin is kept.
--   Palm.at(model path, sequence, cycle, bone, u along the bone's +y, origin, yaw) -> Vector | nil (no such model, motion or bone)
local Palm = {}
local kept = {}

local function measure(path, seq, cycle, bone, along)
	local c = ClientsideModel(path, RENDERGROUP_OTHER)
	if not IsValid(c) then return nil end
	c:SetNoDraw(true)
	c:SetPos(Vector(0, 0, 0))
	c:SetAngles(Angle(0, 0, 0))
	local id, b, at = c:LookupSequence(seq), c:LookupBone(bone), nil
	if id and id >= 0 and b then
		c:ResetSequence(id)
		c:SetPlaybackRate(0)
		c:SetCycle(cycle)
		c:InvalidateBoneCache()
		c:SetupBones()
		local m = c:GetBoneMatrix(b)
		at = m and LocalToWorld(Vector(0, along, 0), Angle(0, 0, 0), m:GetTranslation(), m:GetAngles()) or nil
	end
	c:Remove()
	return at
end

function Palm.at(path, seq, cycle, bone, along, origin, yaw)
	if not path then return nil end
	local key = path .. "|" .. seq .. "|" .. cycle
	kept[key] = kept[key] or measure(path, seq, cycle, bone, along)
	return kept[key] and (LocalToWorld(kept[key], Angle(0, 0, 0), origin, Angle(0, yaw, 0))) or nil
end

return Palm
