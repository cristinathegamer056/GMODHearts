-- cl_hudcmp.lua's bench (TEST ONLY commands): the numbers it prints, and that it leaves the HUD as it found it. Run from the repo root.
package.path = "tests/?.lua;addon/kh2sora/lua/?.lua;" .. package.path
local check = require("lib.check")

check.run("test_cl_hudcmp_bench", function()
	local S = require("lib.hud_stub").new({ cv = { kh2sora_feature_drive = 1, kh2sora_debug_hud = 0 }, paint = { "kh2sora_hud" } })
	local cmds, clock, cost = {}, 0, 0
	_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
	_G.SysTime = function() return clock end
	math.Clamp = math.Clamp or function(x, a, b) return math.max(a, math.min(b, x)) end
	hook.GetTable = function()
		local t = {}
		for k, fn in pairs(S.hooks) do
			local ev, n = k:match("^(.-)/(.+)$"); t[ev] = t[ev] or {}; t[ev][n] = fn
		end
		return t
	end
	hook.Remove = function(ev, n) S.hooks[ev .. "/" .. n] = nil end
	dofile("addon/kh2sora/lua/kh2sora/cl_hudcmp.lua")
	S.think(); S.run(5)
	local draw = S.hooks["HUDPaint/kh2sora_hud"]
	local M, cv = S.K.HudDraw.mesh, S.K.HudDraw.mesh.cv
	local took, first = M.paint, true -- 3 ms by itself, 1 ms as meshes: 0.75 of it in the first paint
	local paint = function(...) took(...); if first then first = false; clock = clock + 0.00075 end end
	M.paint = paint
	local slow = function() first = true; draw(); clock = clock + (M.cv:GetBool() and 0.003 or 0.00025) end
	S.hooks["HUDPaint/kh2sora_hud"] = slow
	for _, n in ipairs({ "cmp", "only", "bench", "view" }) do cmds["kh2sora_dbg_hud" .. n](nil, nil, { "1", "1" }) end
	check.eq(S.seen("refused: kh2sora_debug_tools is 0"), 4, "test tools only"); S.cv.kh2sora_debug_tools = 1
	cmds.kh2sora_dbg_hudbench(nil, nil, { "x", "1" })
	cmds.kh2sora_dbg_hudbench(nil, nil, { "y", "1" }); check.eq(S.seen("HUDBENCH no: one is running"), 1)
	local n = 0
	while S.hooks["PostRender/kh2sora_hudbench"] do
		n = n + 1; check.eq(n < 1000, true, "ends"); S.paint(); clock = clock + 0.005; S.hooks["PostRender/kh2sora_hudbench"]()
	end
	check.eq(clock > 1 and clock < 1.4, true, "about the seconds asked for")
	check.eq(S.seen("mesh-none=1.00 (1.00..1.00) poly-none=3.00 (3.00..3.00) | hooks mesh=1.00 (1.00..1.00) poly=3.00 (3.00..3.00)"), 1, S.logs[#S.logs])
	check.eq(S.seen("HUDPARTS x hud=1.00 cmenu=0.00 ehud=0.00 | lua=0.25 gather=0.00 upload=0.00 (mean 0.00) paint=0.75"), 1, S.logs[#S.logs])
	check.eq(M.paint, paint, "the meshes' calls too"); check.eq(S.hooks["HUDPaint/kh2sora_hud"], slow, "the hook is back"); check.eq(M.cv, cv, "and the ConVar")
end)
