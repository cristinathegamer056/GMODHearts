KH2Sora = KH2Sora or {}
-- Frame probe (graphical pass, s3): one line per drawn frame while kh2sora_debug_frame is 1 (client, default 0):
--   kh2sora: FRAME t=<RealTime> dt=<FrameTime> p=<x,y,z of the local player as drawn> e=<view origin>
-- 2 = no line per frame, but the frame rate four times a second:
--   kh2sora: FRAME fps=<mean> worst=<longest frame, ms> n=<frames>
-- The per-frame distance / dt shows judder (uneven steps) without needing eyes on the screen.
local cvFrame = CreateClientConVar("kh2sora_debug_frame", "0", false, false,
	"1 = log the local player's drawn position every frame (kh2sora: FRAME ...), 2 = the frame rate 4 times a second", 0, 2)
local last, t0, n, worst = nil, 0, 0, 0
hook.Add("PostRender", "kh2sora_debug_frame", function()
	local mode = cvFrame:GetInt()
	if mode == 0 then last = nil return end
	if mode == 2 then
		local now = SysTime()
		if not last then last, t0, n, worst = now, now, 0, 0 return end
		n, worst, last = n + 1, math.max(worst, now - last), now
		if now - t0 >= 0.25 then
			KH2Sora.Log("FRAME fps=%.0f worst=%.1f n=%d", n / (now - t0), worst * 1000, n)
			t0, n, worst = now, 0, 0
		end
		return
	end
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local p, e = ply:GetPos(), KH2Sora.LastEye or EyePos() -- the KH2 camera eye when it runs
	KH2Sora.Log("FRAME t=%.4f dt=%.4f p=%.2f,%.2f,%.2f e=%.2f,%.2f,%.2f", RealTime(), FrameTime(), p.x, p.y, p.z,
		e.x, e.y, e.z)
end)
