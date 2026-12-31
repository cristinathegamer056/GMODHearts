-- A made-up a870 in the form the build gives it (builder/gmod/combatdata.py, rootmotion): the root's way and the hit windows are none of KH2's numbers
local T = {}
function T.gen(o)
	o = o or {}
	local fix = require("fixtures.combat_ref")
	local motion = {} for k, v in pairs(fix.motion) do motion[k] = v end
	if not o.nobuild then motion.a870 = { frames = 222, free_from = 222, nograv = { 0, 215 } } end
	local z, zero = {}, {}
	for i = 0, 222 do z[i] = i < 10 and -i or i < 160 and -10 or i < 198 and -10 + (i - 160) * 8 or 294 zero[i] = 0 end
	local win = {} for n = 1, 10 do win[n] = { 10 + n * 15, 14 + n * 15, n == 10 and 503 or 501, 1, 5 } end
	local root = { a870 = { z = z, x = zero, y = zero, yaw = zero } }
	return { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fix.ptya, motion = motion }, ["kh2sora/gen/rootmotion.lua"] = root }, win
end
return T
