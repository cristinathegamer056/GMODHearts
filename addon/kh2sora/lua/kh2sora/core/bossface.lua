-- A boss's moving face (Data Axel plan Task 18), pure (no GMod globals): which eye and mouth script he plays, on top of core/face.lua.
-- body = gen/face.lua boss_<name> (builder/gmod/face.py; nil: he has no face, or an old build): the shape of Sora's, its motions by their slot.
--   BossFace.pick(body, slot, gfr, held) -> eyes' script, mouth's script | nil   for Face.step. In each frame a motion's range (trigger 23) that is on, else
--     what his script holds, else the default: the blink (EXE: a range counts for its own frame only, EXE)
--   BossFace.hold(held, body, id, on)   his script's obj_texanm_start / _stop (EXE). held = {} per boss: { eyes | mouth = the
--     expression held }. A stop ends whatever the part of the face that knows this number holds, as KH2's
local Face
if include then Face = include("kh2sora/core/face.lua") else Face = require("kh2sora.core.face") end

local BossFace = {}

function BossFace.hold(held, body, id, on)
	for _, part in ipairs({ "eyes", "mouth" }) do
		if body and body[part].slot[id] then held[part] = on and id or nil end
	end
end

local function base(block, id) return { dfl = id and block.slot[id] or block.dfl, slot = block.slot } end

function BossFace.pick(body, slot, gfr, held)
	if not body then return nil end
	if held and next(held) then body = { eyes = base(body.eyes, held.eyes), mouth = base(body.mouth, held.mouth), motion = body.motion } end
	return Face.slots(body, slot or -1, gfr)
end

return BossFace
