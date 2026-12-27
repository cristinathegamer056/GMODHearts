-- Everything of Sora's that hits an enemy sends a Shadow Flare orb away (sv_combat.lua, kind "orb"): a swing under the real Move hook (tests/lib/move_stub.lua; Anti Form, whose shapes are in
-- tests/fixtures/anti_ref.lua), a spell, a Wisdom shot, a Limit's projectile through their own ways in.
local check = require("lib.check")
local Stub = require("lib.move_stub")
local combat, ref = require("fixtures.combat_ref"), require("fixtures.anti_ref")
local V = Stub.V
local function world()
	local W = Stub.new({ server = true, cv = { kh2sora_feature_anti = 1, kh2sora_debug_combat = 1, kh2sora_debug_move = 0 }, gen = {
		["kh2sora/gen/anti_combat.lua"] = { atkp = ref.atkp, ptya = ref.ptya, motion = ref.motion, root = ref.root }, ["kh2sora/gen/anti_blade.lua"] = { r = {}, l = {} }, ["kh2sora/gen/anti_bodyvol.lua"] = ref.bodyvol,
		["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = combat.ptya, motion = combat.motion }, ["kh2sora/gen/blade.lua"] = {}, ["kh2sora/gen/rootmotion.lua"] = {},
		["kh2sora/gen/forms.lua"] = { anti = { seq = { entry = { frames = 6 }, jump = { frames = 28, loop = 28 }, a322 = { frames = 108, loop = 108 } } } } } })
	W.got, W.se = {}, 0
	W.KH.OrbFor = function(_, e) return e.valid and not e.kh2sora_gone end
	W.KH.BossOrbHit = function(q, e) if e.kh2sora_gone then return false end e.kh2sora_gone = true; W.got[#W.got + 1] = { q, e }; return true end
	W.KH.SoundSrv = { hit = function() W.se = W.se + 1 end }
	return W
end
local function orb(W, x, y, z)
	local e = W.box({ pos = V(x, y, z) })
	e.kh2sora_orb = true
	e.WorldSpaceAABB = function(s) return s.pos - V(16, 16, 16), s.pos + V(16, 16, 16) end
	return e
end
local function swing(W, p, put)
	W.tick({ [p] = {} }); p:SetDriveReq(6); p:SetDriveSeq(p:GetDriveSeq() + 1)
	for _ = 1, 80 do W.tick({ [p] = {} }) end
	put()
	W.tick({ [p] = { down = { [IN_ATTACK] = true } } })
	for _ = 1, 70 do W.tick({ [p] = {} }) end
end

check.run("an orb in the swing is hit once, with the swing's sound, no damage of GMod's; one far away is not", function()
	local W = world(); local p, near, far = W.player({ id = 1 }), nil, nil
	swing(W, p, function() near, far = orb(W, p.pos.x + 30, p.pos.y, p.pos.z + 36), orb(W, p.pos.x + 900, p.pos.y, 36) end)
	check.eq(#W.got, 1); check.eq(W.got[1][1], p); check.eq(W.got[1][2], near); check.eq(W.se, 1); check.eq(#(near.hits or {}), 0); check.eq(W.count("HIT orb"), 1); check.eq(W.errors, 0)
end)

check.run("over a line with a delay it is hit where he saw it (BossOrbSeen: from its place now to that one)", function()
	for _, d in ipairs({ -200, 0 }) do
		local W = world(); local p = W.player({ id = 1 })
		p.GetCurrentCommand = function() return { CommandNumber = function() return 1 end, TickCount = function() return 1 end } end
		W.KH.BossOrbSeen = function(q, e, tick) check.eq(q, p); check.eq(type(tick), "number"); return V(d, 0, 0) end
		swing(W, p, function() orb(W, p.pos.x + 230, p.pos.y, p.pos.z + 36) end)
		check.eq(#W.got, d == 0 and 0 or 1)
	end
end)

check.run("a spell, a shot, a Limit's projectile: each sends it away, without the sound of a blade", function()
	local W = world(); local p = W.player({ id = 1 })
	W.tick({ [p] = {} })
	local at = V(0, 0, 0)
	for _, f in ipairs({ function(e) return W.KH.SpellHit(p, { ent = e, kind = "orb", row = { power = 0, react = 0 }, atkp = 658, spell = "magnet", swing = 0, sub = 0, n = 0, g = 0, pos = at, at = at }) end,
		function(e) return W.KH.ShotHit(p, { ent = e, kind = "orb", row = { power = 10 }, sub = 0, g = 0, swing = 0, pos = at, at = at, form = 2 }) end,
		function(e) return W.KH.LimitShotHit(p, { ent = e, kind = "orb", atkp = 1866, swing = 0, pos = at, at = at }) end }) do
		local e, n = orb(W, 50, 0, 36), #W.got
		check.eq(W.KH.HitKind(p, e), "orb"); check.eq(f(e), "hit"); check.eq(#W.got, n + 1)
		check.eq(W.KH.HitKind(p, e), nil, "gone for whatever comes next"); check.eq(f(e), "dropped"); check.eq(#W.got, n + 1)
	end
	check.eq(W.se, 0)
end)
