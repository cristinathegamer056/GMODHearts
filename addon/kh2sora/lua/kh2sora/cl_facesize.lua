-- How big a face is on this screen (cl_face.lua, cl_bossface.lua: which of its sizes is painted, core/face.lua Face.size).
--   KH2Sora.FacePixels(ent) -> points of the screen a unit has at him | nil, before the first picture. From the last picture's view: faces are painted before this one's is known
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local TALL = 70 -- units from his feet to the top of his head
local x, y, z, wide

hook.Add("RenderScene", "kh2sora_facesize", function(at, _, fov)
	x, y, z = at.x, at.y, at.z
	wide = 2 * math.tan(math.rad(math.Clamp and math.Clamp(fov or 90, 1, 170) or fov) / 2)
end)

function KH2Sora.FacePixels(ent)
	if not x then return nil end
	local p = ent:GetPos()
	local up = z - p.z
	up = up - math.max(0, math.min(up, TALL * (ent.GetModelScale and ent:GetModelScale() or 1)))
	return ScrW() / (wide * math.max(math.sqrt((x - p.x) ^ 2 + (y - p.y) ^ 2 + up * up), 5))
end
