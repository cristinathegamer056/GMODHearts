-- Any controller button respawns a dead Sora (user 2026-12-16; ours: KH2 has its Game Over page). Pure: no GMod globals.
-- Under GMod: local Respawn = include("kh2sora/core/respawn.lua"); cl_input.lua presses +jump for it, GMod's own respawn key
-- (GM:PlayerDeathThink takes a NEW press of attack / attack2 / jump, not before NextSpawnTime, 2 s in sandbox).
--   st = Respawn.new()
--   Respawn.step(st, dead, held, now[, wait]) -> bool   once per command; held = the pad's buttons, now in seconds. true = press in this command.
--     A button that goes down at least wait (WAIT) s after the death counts (not the fight's last presses, nor one still held from then);
--     from there a press in every second command until he lives, for TRY s at most: where the dead wait for the next round
--     (a gamemode of rounds) he does not press on; then the next press counts again.
local Respawn = { WAIT = 1, TRY = 4 }

function Respawn.new() return { since = nil, last = 0, go = false, down = false } end

function Respawn.step(st, dead, held, now, wait)
	local fresh = held ~= 0 and st.last == 0
	st.last = held
	if not dead then
		st.since, st.go, st.down = nil, false, false
		return false
	end
	if not st.since then
		st.since = now
		return false
	end
	if fresh and now - st.since >= (wait or Respawn.WAIT) then st.go = now end
	if st.go and now - st.go > Respawn.TRY then st.go = false end
	st.down = st.go ~= false and not st.down
	return st.down
end

return Respawn
