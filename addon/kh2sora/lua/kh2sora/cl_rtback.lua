-- What we painted on a picture of our own (a render target) can be gone: Windows resets the graphics for a moment (the whole screen black, about 0.6 s), or
-- he comes back by alt-tab in real fullscreen. The engine makes the picture anew, empty, and says nothing. Whoever paints only when something changes asks
-- here as well: Sora's, Roxas' and a costume's face (it was black until the next blink, up to 4 s; live 2026-12-24), a boss's face, the names' stained glass.
--   local Rt = include("kh2sora/cl_rtback.lua")
--   Rt.due(u) -> paint it again now?    after he was away at once, else about four times a second. u = the painter's own table for that picture
--   Rt.done(u)                          it was painted. The next times are spread, so that many pictures are not painted in one frame
--   Rt.back()                           everything may be empty: due at once
-- Away: the window comes to the front again, a gap without any Think, another screen size. A reset that shows in none of these is over after EVERY.
KH2Sora = KH2Sora or {}
local Rt = KH2Sora.RtBack or { n = 0, turn = 0 } -- one for all who include it
KH2Sora.RtBack = Rt
local EVERY, GAP = 0.25, 0.3 -- s (GUESS, ours)

function Rt.back() Rt.n = Rt.n + 1 end
function Rt.due(u) return u.rtN ~= Rt.n or RealTime() >= u.rtAt end
function Rt.done(u)
	Rt.turn = (Rt.turn + 1) % 8
	u.rtN, u.rtAt = Rt.n, RealTime() + EVERY * (1 + Rt.turn / 16)
end

local focused, last = true, nil
hook.Add("Think", "kh2sora_rtback", function()
	local f, t = system.HasFocus(), RealTime()
	if f and not focused or last and t - last > GAP then Rt.back() end
	focused, last = f, t
end)
hook.Add("OnScreenSizeChanged", "kh2sora_rtback", Rt.back)

return Rt
