-- Trinity Limit in sv_hurt.lua's damage hook (the scaffold of tests/test_guard_hook.lua): nobody hurts him while he is in it, a fall and the map do ; and he is a swinging one to both lists there
local check = require("lib.check")
local src = assert(io.open("tests/test_guard_hook.lua", "rb")):read("*a"):gsub("\r\n", "\n")
local cut = assert(src:find('check.run("hook_feature_off"', 1, true))
local tools = src:match("\nlocal Blade = require.-\nend\nlocal function swinger.-\nend\nlocal function swing_on.-\nend\n")
src = src:sub(1, cut - 1) .. assert(tools) .. "return { take = take, sora = sora, ent = ent, dmg = dmginfo, swinger = swinger, on = swing_on, cv = cvars, ahead = AHEAD, tick = function() tick = tick + 10 end }"
local T = assert(loadstring(src, "guard scaffold"))()
local Pack = require("kh2sora.core.loco_pack")
local CLUB, FALL = 128, 32

check.run("who hits him in it: no damage, no reaction, no block ; the other's swing has connected ; out of it, or without an attacker: as ever", function()
	for _, guard in ipairs({ 0, 1 }) do
		T.cv.kh2sora_feature_guard = guard
		for _, holds in ipairs({ true, false }) do
			local s, z = T.sora("trinity", 40), T.ent({ npc = true, pos = T.ahead }) s.iframes = 0
			KH2Sora.TrinityHolds = function(p) return holds and p == s end
			local combo = { ent = s, refself = 0 } KH2Sora.GuardCombo = combo
			local r = T.take(s, T.dmg(CLUB, z)) KH2Sora.GuardCombo = nil
			check.eq(r, holds and true or nil) check.eq(s.hseq, holds and 0 or 1) check.eq(s.bseq, 0) check.eq(combo.refused ~= nil, holds) check.eq(combo.blocked, nil)
			local n = s.hseq T.take(s, T.dmg(FALL, s)) check.eq(T.take(s, T.dmg(CLUB, z)), holds and true or nil) check.eq(s.hseq >= n, true)
		end
	end
	KH2Sora.TrinityHolds = nil
end)
check.run("the lists of swings: a window that turns blows away counts in it as in any swing ; his own blow on a guard throws him back as from the air", function()
	T.on(1) T.tick()
	local motion, hands = require("kh2sora.core.attack").motion_name, KH2Sora.Blade.deflect_hands
	KH2Sora.Blade.deflect_hands = function(n) return n == "a870" and { { atkp = 162 } } or nil end -- (made up: KH2's has none)
	local s = T.swinger("a870", 40) s.mode = Pack.mode_id("trinity") check.eq(motion(s.atk), "a870")
	check.eq(T.take(s, T.dmg(CLUB, T.ent({ npc = true, pos = T.ahead }))), true) KH2Sora.Blade.deflect_hands = hands
	for _, m in ipairs({ "trinity", "attack" }) do T.tick() local a = T.swinger("a870", 40) a.mode = Pack.mode_id(m) check.eq(KH2Sora.SwingMet(a, 1, 0, 1, 0, true), m == "trinity" and "rebound" or "deflect", m) end
end)
