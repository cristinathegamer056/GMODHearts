KH2Sora = KH2Sora or {}
-- Frame probe (graphical pass, s3): one line per drawn frame while kh2sora_debug_frame is 1 (client, default 0):
--   kh2sora: FRAME t=<RealTime> dt=<FrameTime> p=<x,y,z of the local player as drawn> e=<view origin>
-- 2 = no line per frame, but the frame rate four times a second:
--   kh2sora: FRAME fps=<mean> worst=<longest frame, ms> n=<frames>
-- 3 = one line per frame longer than LONG only (what a hitch is: a heap that falls by many MB = Lua's garbage collection; one that
--   grows by MB = something built or decoded; neither = the engine, a file, or the server's tick on this PC):
--   kh2sora: FRAME long=<ms> t=<CurTime> heap=<MB> dheap=<KB in that frame>
-- The per-frame distance / dt shows judder (uneven steps) without needing eyes on the screen.
local cvFrame = CreateClientConVar("kh2sora_debug_frame", "0", false, false,
	"1 = log the local player's drawn position every frame (kh2sora: FRAME ...), 2 = the frame rate 4 times a second, 3 = every frame over 30 ms", 0, 3)
local LONG = 0.030 -- s
local last, t0, n, worst = nil, 0, 0, 0
local heap = 0 -- KB at the last frame
hook.Add("PostRender", "kh2sora_debug_frame", function()
	local mode = cvFrame:GetInt()
	if mode == 0 then last = nil return end
	if mode == 3 then
		local now, kb = SysTime(), collectgarbage("count")
		if last and now - last > LONG then
			KH2Sora.Log("FRAME long=%.1f t=%.3f heap=%.1f MB dheap=%.0f KB", (now - last) * 1000, CurTime(), kb / 1024, kb - heap)
		end
		last, heap = now, kb
		return
	end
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
