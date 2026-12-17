-- Hide GMod's world model of Sora's active weapon (pure, tests/test_wephide.lua; no GMod globals). our notes.
-- Cause (measured s6 on g2, log "PROBE"): Player:DrawWorldModel(false) only sets EF_NODRAW on the weapon that is out
-- at that moment; the next weapon's Deploy clears EF_NODRAW on itself (and Holster sets it on the old one). sh_anim
-- used to call it once when the KH2 animation started, so any weapon switched to, picked up or given later was drawn
-- (floating at his waist; since weapons T1 in his hand). So the hide is re-applied whenever the active weapon is not
-- the one last hidden or is drawn again.
--   WH.step(st, want, active_id, active_drawn) -> "hide" | "show" | nil
--     st          per-player table (kept by the caller)
--     want        the weapon must be hidden (KH2Sora.AnimActive)
--     active_id   the active weapon (any comparable key: the entity itself), nil = none
--     active_drawn  the active weapon is drawn now (no EF_NODRAW)
--   "hide" = call DrawWorldModel(false) now; "show" = DrawWorldModel(true) once after Sora stops (only if we hid).
local WH = {}

function WH.step(st, want, active_id, active_drawn)
	if want then
		if active_id == nil then return nil end
		if st.hidden ~= active_id or active_drawn then
			st.hidden = active_id
			return "hide"
		end
		return nil
	end
	if st.hidden ~= nil then
		st.hidden = nil
		return "show"
	end
	return nil
end

return WH
