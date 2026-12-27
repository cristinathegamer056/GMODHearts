-- One Shadow Flare orb for tests on tests/lib/move_harness.lua, with the REAL rules of sh_target.lua for it (IsDead, OrbFor): the harness has its own IsDead, which hid that a health of 0 with a
-- max health above it reads as dead.   local put = require("lib.orb_real")(r)  ->  put(pos, index) -> the orb, .n = how often it was hit
return function(r)
	local K, keep = r.env.KH2Sora, {}
	for k, v in pairs(K) do keep[k] = v end
	r.env.include("kh2sora/sh_target.lua")
	local real = { IsDead = K.IsDead, OrbFor = K.OrbFor, Orbs = K.Orbs }
	for k in pairs(K) do K[k] = nil end
	for k, v in pairs(keep) do K[k] = v end
	K.IsDead, K.OrbFor, K.Orbs = real.IsDead, real.OrbFor, real.Orbs
	local boss = {}
	K.BossOf = function() return boss end
	K.BossOrbHit = function(_, e) if e.kh2sora_gone then return false end e.kh2sora_gone = true; e.n = e.n + 1; return true end
	local V = require("lib.move_harness").Vector
	return function(pos, index)
		local e = require("lib.move_harness").ent({ pos = pos, index = index or 70, w = 15.75, h = 31.5, n = 0, kh2sora_orb = true })
		-- as an entity nobody has given any health: 0 of the engine's own maximum
		e.Health, e.GetMaxHealth, e.GetBoss = function() return 0 end, function() return 100 end, function() return boss end
		e.WorldSpaceAABB = function(s) return s.pos - V(15.75, 15.75, 15.75), s.pos + V(15.75, 15.75, 15.75) end
		e.WorldSpaceCenter, e.IsNPC = function(s) return s.pos end, function() return false end
		e.GetClass, e.GetSolid = function() return "kh2sora_bossorb" end, function() return 0 end
		e.OBBMins, e.OBBMaxs = function() return V(-15.75, -15.75, -15.75) end, function() return V(15.75, 15.75, 15.75) end
		r.near[#r.near + 1] = e
		return e
	end
end
