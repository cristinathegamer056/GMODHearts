-- The white over this player's own screen (D-BOSS-73): one rectangle for everybody who wants one. KH2's white lies over the whole picture, the HUD
-- too (PUBLIC, both recordings of a beaten boss), so it is drawn after every HUDPaint (PostDrawHUD); chat, menus and the scoreboard stay readable.
--   KH2Sora.WhiteAdd(id, fn)   fn() -> 0..1 | nil[, true = black instead (the start scene's fades)], asked every frame; the strongest white of all is drawn, and the strongest black UNDER it (the town's
--       dark on the way home from its hidden arena comes under the end scene's white). fn nil: it asks no more. The same id again = in its place. One that
--       fails is dropped with one line ("WHITE <id>: ..."), so nobody is left with a white screen. Times: core/whitefade.lua
local asks = {}

function KH2Sora.WhiteAdd(id, fn) asks[id] = fn end

hook.Add("PostDrawHUD", "kh2sora_white", function()
	local a, b = 0, 0 -- white, black
	for id, fn in pairs(asks) do
		local ok, v, dark = pcall(fn)
		if not ok then
			asks[id] = nil
			KH2Sora.Log("WHITE %s: %s", id, tostring(v))
		elseif v and dark then b = math.max(b, v)
		elseif v then a = math.max(a, v) end
	end
	if a <= 0 and b <= 0 then return end
	cam.Start2D() -- (this hook promises no 2D space)
	if b > 0 then
		surface.SetDrawColor(0, 0, 0, math.floor(math.min(b, 1) * 255 + 0.5))
		surface.DrawRect(0, 0, ScrW(), ScrH())
	end
	if a > 0 then
		surface.SetDrawColor(255, 255, 255, math.floor(math.min(a, 1) * 255 + 0.5))
		surface.DrawRect(0, 0, ScrW(), ScrH())
	end
	cam.End2D()
end)
