-- "Become Sora" is remembered on the player's own PC (user 2026-12-16). Pure: no GMod globals.
--   st = Remember.new(saved)      saved = he was Sora when he last played
--   Remember.step(st, sora, alive, now) -> "become" | "save1" | "save0" | nil     every look at the local player (about twice a second)
--     "become": once, at the first look, when saved and not Sora yet. "save1": he is Sora and it is not saved. "save0": he was Sora
--     here and has been alive and not Sora for OFF s = he switched it off (a death, a map change or leaving the game is no switch;
--     nor is a server that refuses him: then he never was Sora there)
local Remember = { OFF = 2 }

function Remember.new(saved) return { saved = saved and true or false, asked = false, was = false, offAt = nil } end

function Remember.step(st, sora, alive, now)
	local first = not st.asked
	st.asked = true
	if sora then
		st.was, st.offAt = true, nil
		if not st.saved then st.saved = true; return "save1" end
		return nil
	end
	if first and st.saved then return "become" end
	if not st.was or not alive then st.offAt = nil; return nil end
	st.offAt = st.offAt or now
	if now - st.offAt < Remember.OFF then return nil end
	st.was, st.offAt = false, nil
	if st.saved then st.saved = false; return "save0" end
	return nil
end

return Remember
