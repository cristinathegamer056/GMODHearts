-- The white over this player's own screen (D-BOSS-73): one rectangle for everybody who wants one. KH2's white lies over the whole picture, the HUD
-- too (PUBLIC, both recordings of a beaten boss), so it is drawn after every HUDPaint (PostDrawHUD); chat, menus and the scoreboard stay readable.
--   KH2Sora.WhiteAdd(id, fn)   fn() -> 0..1 | nil[, true = black instead (the start scene's fades)], asked every frame; the strongest white of all is drawn, and the strongest black UNDER it (the town's
--       dark on the way home from its hidden arena comes under the end scene's white). fn nil: it asks no more. The same id again = in its place. One that
--       fails is dropped with one line ("WHITE <id>: ..."), so nobody is left with a white screen. Times: core/whitefade.lua
--   KH2Sora.WhiteOver(a)   the white itself (2D): light that is added, so bright places are white first and dark ones last (D-BOSS-476)
local asks = {}

-- On the picture's own numbers, as KH2: GMod's plain rectangle is mixed in linear light (measured: a white of 5/6 made 231 of 255 out of 11, not 214)
local mat
local function fill(v, a)
	mat = mat or CreateMaterial("kh2sora_white", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1, ["$nofog"] = 1,
		["$ignorez"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 })
	surface.SetMaterial(mat)
	surface.SetDrawColor(v, v, v, math.floor(math.min(a, 1) * 255 + 0.5))
	surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
end
function KH2Sora.WhiteOver(a)
	render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD)
	fill(255, a)
	render.OverrideBlend(false)
end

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
	if b > 0 then fill(0, b) end
	if a > 0 then KH2Sora.WhiteOver(a) end
	cam.End2D()
end)
