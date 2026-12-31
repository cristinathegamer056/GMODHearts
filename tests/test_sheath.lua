local check = require("lib.check")
local S = require("kh2sora.core.sheath")
check.run("test_sheath", function()
	check.eq(S.hidden(true, "idle"), true); check.eq(S.hidden(true, "run"), true); check.eq(S.hidden(false, "idle"), false)
	for _, m in ipairs({ "attack", "airattack", "guard", "cast", "limit", "drive" }) do check.eq(S.hidden(true, m), false, m) end
	check.eq(S.hidden(true, nil), true)
	check.eq(S.out("idle", false, false), false); check.eq(S.out("attack", false, false), true)
	check.eq(S.out("idle", true, false), true, "a fight begins"); check.eq(S.out("idle", true, true), false, "put away in the fight: stays")
	check.eq(S.may("idle", 0), true); check.eq(S.may("idle", nil), true); check.eq(S.may("attack", 0), false)
	for f = 1, 6 do -- every Drive Form keeps its Keyblades
		check.eq(S.may("idle", f), false); check.eq(S.hidden(true, "idle", f), false); check.eq(S.out("idle", false, false, f), true)
	end
	local L = {}
	check.eq(S.press(L, true), false, "held when first seen"); check.eq(S.press(L, false), false); check.eq(S.press(L, true), true); check.eq(S.press(L, true), false)
end)
check.run("test_sheath_modes_exist", function()
	local P = require("kh2sora.core.loco_pack")
	local n = 0
	for _, m in ipairs(P.MODES) do if S.uses(m) then n = n + 1 end end
	check.eq(n, 10, "every name is a real mode")
end)
