-- Magnet, Reflect and the Magic abilities on the server (magic 2 tasks 4, 6, 7): the real sh_move, sv_mp, sv_mpabil, sv_magic, sv_magnet,
-- sv_combat, sv_react and sv_hurt under tests/lib/move_harness.lua. 3+ players. Data: tests/fixtures.
local check = require("lib.check")
local H = require("lib.move_harness")
local Spells = require("kh2sora.core.spells")
local V = H.Vector
local ref, magic, root = require("fixtures.combat_ref"), require("fixtures.magic2_ref"), require("fixtures.root_ref")
Spells.Magic.set_data(magic)

local motion = {}
for k, v in pairs(ref.motion) do motion[k] = v end
for k, v in pairs(magic.combat) do motion[k] = v end
local CM = 1 / require("kh2sora.core.units").u_to_khcm(1)
local MAGNET, REFLECT, FIRE, CURE = 1, 2, 3, 4
local CLUB, BULLET, BLAST, BURN = 128, 2, 64, 8

local function world(o)
	o = o or {}
	local cv = { kh2sora_feature_magic = 1, kh2sora_feature_magic2 = 1, kh2sora_magic_level = 1, kh2sora_feature_combat = 1, kh2sora_mp_max = 100,
		kh2sora_feature_hurt = 1, kh2sora_hp_scale = 1, kh2sora_pvp = 0, kh2sora_debug_move = 1 }
	for k, v in pairs(o.cv or {}) do cv[k] = v end
	local r = H.realm({ server = true, cvars = cv, gen = { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = motion, atkp = {} },
		["kh2sora/gen/magic.lua"] = magic, ["kh2sora/gen/rootmotion.lua"] = root } })
	local K, env = r.env.KH2Sora, r.env
	env.MASK_NPCSOLID_BRUSHONLY, env.MASK_NPCSOLID, env.SCHED_FLINCH_PHYSICS, env.NPC_STATE_SCRIPT = 3, 4, 99, 4
	r.later = {}
	env.timer = { Simple = function(_, fn) r.later[#r.later + 1] = fn end }
	env.util.TraceHull = function(t) return r:sweep(t) end
	env.ents.FindInBox = function() return {} end
	K.DuelCanHit, K.DuelHitBegin, K.DuelHitEnd = function() return false end, function() end, function() end
	K.IsFriendly = function(_, e) return e.friend == true end
	r.abil = {}
	K.AbilSet = function(p) return r.abil[p] or {} end
	for _, f in ipairs({ "sv_hurt", "sv_mp", "sv_mpabil", "sv_magic", "sv_magnet", "sv_combat", "sv_react" }) do env.include("kh2sora/" .. f .. ".lua") end
	r.all, r.near, r.players = {}, {}, {}
	for i = 1, o.players or 3 do
		local p = H.player(env, "p" .. i)
		p.index, p.pos, p.info.kh2sora_magic_shortcuts = i, V(0, (i - 1) * 4000, 0), "magnet,reflect,fire,cure"
		p.GetYaw, p.IsVehicle = function() return 0 end, function() return false end
		r.players[i], r.all[i], r.near[i] = p, p, p
		-- GMod's order: the damage hooks, then the health, then the Post hook
		p.TakeDamageInfo = function(s, d) r.took = r.took or {} r.took[s] = r.hurt(s, d.Damage, d.DamageType, d.Attacker, d) end
	end
	function r.hurt(p, n, ty, att, d)
		if not d then
			d = env.DamageInfo()
			d:SetDamage(n) d:SetDamageType(ty) d:SetAttacker(att) d:SetInflictor(att) d:SetDamageForce(V()) d:SetDamagePosition(V())
		end
		for k, f in pairs({ a = r.hooks["EntityTakeDamage/kh2sora_mprage"], b = r.hooks["EntityTakeDamage/kh2sora_hurt"] }) do
			if f(p, d) then return false end
		end
		p.health = p.health - n
		r.hooks["PostEntityTakeDamage/kh2sora_mprage"](p, d, true)
		return true
	end
	r.K = K
	-- a hull sweep: the floor (z = 0), r.boxes = { { lo, hi, ent } } (props and doors: what MASK_NPCSOLID_BRUSHONLY does not see) and the other bodies
	r.boxes = {}
	function r.sweep(_, t)
		local s, e, mn, mx = t.start, t.endpos, t.mins, t.maxs
		local d = e - s
		local best = { StartSolid = false, Hit = false, Fraction = 1, HitPos = V(e.x, e.y, e.z), HitNormal = V(), Entity = env.NULL }
		local list = { { V(-1e6, -1e6, -1e6), V(1e6, 1e6, 0), env.NULL } }
		if t.mask == 4 or t.mask == 2 then
			for _, b in ipairs(r.boxes) do list[#list + 1] = b end
			for _, b in ipairs(r.near) do
				if not b.phys and b.valid ~= false then list[#list + 1] = { b:GetPos() + b:OBBMins(), b:GetPos() + b:OBBMaxs(), b } end
			end
		end
		for _, b in ipairs(list) do
			local skip = false
			for _, f in ipairs(type(t.filter) == "table" and t.filter or {}) do skip = skip or f == b[3] end
			if not skip then
				local t0, t1, n = -math.huge, math.huge, V()
				for _, k in ipairs({ "x", "y", "z" }) do
					local lo, hi = b[1][k] - mx[k], b[2][k] - mn[k]
					if math.abs(d[k]) < 1e-9 then
						if s[k] <= lo + 1e-6 or s[k] >= hi - 1e-6 then t0 = math.huge end
					else
						local a, c, sign = (lo - s[k]) / d[k], (hi - s[k]) / d[k], -1
						if a > c then a, c, sign = c, a, 1 end
						if a > t0 then t0, n = a, V() n[k] = sign end
						t1 = math.min(t1, c)
					end
				end
				if t0 < t1 - 1e-9 and t1 > 1e-6 and t0 < best.Fraction then
					if t0 < -1e-4 then return { StartSolid = true, Hit = true, Fraction = 0, HitPos = V(s.x, s.y, s.z), HitNormal = V(), Entity = b[3] } end
					t0 = math.max(0, t0)
					best = { StartSolid = false, Hit = true, Fraction = t0, HitPos = s + d * t0, HitNormal = n, Entity = b[3] }
				end
			end
		end
		return best
	end
	return r
end
local function later(r) local l = r.later r.later = {} for _, f in ipairs(l) do f() end end
local function tick(r, n, each)
	for _ = 1, n or 1 do
		local at = r.n + 1
		for _, p in ipairs(r.all) do r.ply = p r:cmd({ n = at }) end
		r:frame()
		if each then each() end
	end
end
local function logs(r, pat)
	local out = {}
	for _, l in ipairs(r.logs) do if l:find(pat) then out[#out + 1] = l end end
	return out
end
local function npc(r, o)
	local e = H.ent(o)
	e.index, e.mt, e.nw2 = e.index + #r.near, o.mt or 3, {}
	for k, f in pairs({ GetMoveType = function(s) return s.mt end, SetMoveType = function(s, m) s.mt = m end, SetPos = function(s, p) s.pos = p end,
		OBBMins = function(s) return V(-s.w, -s.w, 0) end, OBBMaxs = function(s) return V(s.w, s.w, s.h) end, StopMoving = function(s) s.mt = 3 end,
		IsCurrentSchedule = function(s, n) return s.sched == n end, SetSchedule = function(s, n) s.sched = n end,
		SetNW2Bool = function(s, k, v) s.nw2[k] = v end, GetNW2Bool = function(s, k, d) if s.nw2[k] == nil then return d end return s.nw2[k] end,
		IsVehicle = function(s) return s.vehicle == true end, GetChildren = function(s) return s.children or {} end, BoundingRadius = function() return 20 end,
		GetParent = function(s) return s.parent end, GetNPCState = function(s) return s.state or 0 end,
		IsNextBot = function(s) return s.nextbot == true end, IsNPC = function(s) return s.kind == "npc" and not s.nextbot end }) do e[k] = f end
	if e.kind == "prop" then
		local phys = { valid = true, v = V(), GetMaterial = function() return "metal" end, IsMotionEnabled = function() return not e.frozen end,
			Wake = function() end, AddVelocity = function(s, v) s.v = s.v + v s.n = (s.n or 0) + 1 end, GetVelocity = function(s) return s.v end }
		e.AddCallback = function(s, n, f) s.cb = n == "PhysicsCollide" and f or nil return 1 end
		e.RemoveCallback = function(s) s.cb = nil end
		e.phys, e.GetPhysicsObject, e.IsPlayerHolding = phys, function() return phys end, function(s) return s.carried == true end
	end
	r.near[#r.near + 1] = e
	return e
end
local function press(p, slot) p:SetKS_cast_latch(slot) end

check.run("Magnet: hit once, held, drawn in, free after 167 GFR", function()
	local r = world()
	local p = r.players[1]
	local a, b = npc(r, { pos = V(90, 0, 0) }), npc(r, { pos = V(-60, 30, 0) })
	tick(r, 5)
	press(p, MAGNET)
	tick(r, 45)
	check.eq(p.nw2.kh2sora_mp, 70); check.eq(#a.hits, 1); check.eq(a.mt, 0); check.eq(a.nw2.kh2sora_held, true); check.eq(a.sched, 99)
	check.eq(#logs(r, "MAGNET hold"), 2)
	tick(r, 130)
	local o = Spells.unpack(p.nw2.kh2sora_spell1)
	for _, e in ipairs({ a, b }) do
		local d = math.sqrt((e.pos.x / CM - o.pos.z) ^ 2 + (-e.pos.y / CM - o.pos.x) ^ 2 + ((e.pos.z + 36) / CM - o.pos.y) ^ 2)
		check.eq(d < 125 and d > 35, true, "at its hold radius round the centre: " .. d); check.eq(e.pos.z > 10, true, "off the floor")
	end
	check.eq(a.mt, 0)
	tick(r, 55)
	check.eq(#logs(r, "MAGNET free .*why=done"), 2); check.eq(a.mt, 3); check.eq(a.nw2.kh2sora_held, false); check.eq(#a.hits, 1)
	check.eq(#logs(r, "REACT end"), 0, "no push of its own")
	tick(r, 20)
	check.eq(#logs(r, "SPELL end .*why=done"), 1)
end)

check.run("Magnet: who is not held", function()
	local r = world({ cv = { kh2sora_pvp = 1 } })
	local p, q = r.players[1], r.players[2]
	q.pos = V(0, 60, 0)
	local big, fly = npc(r, { pos = V(80, 0, 0), h = 120 }), npc(r, { pos = V(0, -80, 0), mt = 5 })
	local bot, friend = npc(r, { pos = V(-80, 0, 0), nextbot = true }), npc(r, { pos = V(60, 60, 0), friend = true })
	local still = npc(r, { pos = V(60, -60, 0), mt = 0 })
	still.nw2.kh2sora_held = true -- somebody else's hold: never kept as its normal state
	local from = q.pos
	tick(r, 5)
	press(p, MAGNET)
	tick(r, 60)
	check.eq(#logs(r, "MAGNET hold"), 0); check.eq(#friend.hits, 0); check.eq(#big.hits + #fly.hits + #bot.hits + #still.hits, 4, "the plain hit")
	check.eq(r.took[q], true); check.eq((q.pos - from):Length2D() < 80 and q.pos.z == 0, true, "a push, not a pull"); check.eq(q:GetHitSeq(), 2)
	check.eq(q:GetHitReact(), 3, "not the pull's own reaction 5"); check.eq(still.mt, 0)
end)

check.run("Magnet: every early end gives the NPC back", function()
	for _, c in ipairs({ { "dies", function(_, p) p.alive = false end }, { "not Sora", function(_, p) p.sora = false end },
		{ "leaves", function(r, p) p.valid = false table.remove(r.all, 1) table.remove(r.near, 1) r.hooks["PlayerDisconnected/kh2sora_magic"](p) end },
		{ "gone without a word", function(r, p) p.valid = false table.remove(r.all, 1) table.remove(r.near, 1) end },
		{ "magic2 0", function(r) r:set("kh2sora_feature_magic2", 0) end }, { "magic 0", function(r) r:set("kh2sora_feature_magic", 0) end },
		{ "cleanup", function(r) r.hooks["PreCleanupMap/kh2sora_magnet"]() end } }) do
		local r = world()
		local e = npc(r, { pos = V(90, 0, 0) })
		tick(r, 5)
		press(r.players[1], MAGNET)
		tick(r, 60)
		check.eq(e.mt, 0, c[1])
		c[2](r, r.players[1])
		tick(r, 2)
		check.eq(e.mt, 3, c[1]); check.eq(#logs(r, "MAGNET free"), 1, c[1]); check.eq(e.nw2.kh2sora_held, false)
		local at = e.pos
		tick(r, 30)
		check.eq((e.pos - at):Length(), 0, "nothing moves it")
	end
end)

check.run("Magnet: two casters, one target; killed while held; a reaction running before", function()
	local r = world()
	local a, b = r.players[1], r.players[2]
	b.pos = V(0, 60, 0)
	local e = npc(r, { pos = V(50, 0, 0) })
	tick(r, 5)
	press(a, MAGNET)
	tick(r, 36)
	r.K.ReactStart(a, e, "npc", { kind = "push", power = 200 }, {}, V(1, 0, 0))
	check.eq(e.mt, 0, "held by the push")
	tick(r, 4)
	press(b, MAGNET)
	tick(r, 45)
	check.eq(#e.hits, 2)
	tick(r, 160)
	check.eq(#logs(r, "MAGNET free"), 0, "the second one still holds it"); check.eq(e.mt, 0)
	tick(r, 60)
	check.eq(#logs(r, "MAGNET free"), 1); check.eq(e.mt, 3, "its own move type, never the held one")
	-- killed by another Sora's hit
	local d = npc(r, { pos = V(90, 10, 0) })
	r.K.MPFill(a, "dbg")
	press(a, MAGNET)
	tick(r, 60)
	check.eq(d.mt, 0)
	check.eq(r.K.ReactStart(b, d, "npc", { kind = "push", power = 200 }, {}, V(1, 0, 0)), "held", "no push while held")
	d.alive = false
	tick(r, 2)
	check.eq(#logs(r, "MAGNET free .*why=killed"), 1); check.eq(d.mt, 3)
end)

check.run("Magnet: props are drawn, frozen ones stay", function()
	local r = world()
	local a, b = npc(r, { kind = "prop", pos = V(90, 0, 0), h = 30, mt = 6 }), npc(r, { kind = "prop", pos = V(0, 60, 0), h = 30, mt = 6, frozen = true })
	tick(r, 5)
	press(r.players[1], MAGNET)
	tick(r, 100)
	check.eq(a.phys.n > 5 and a.phys.n < 20, true, "about every 0.1 s: " .. a.phys.n); check.eq(b.phys.n, nil, "not even the hit's own push")
	check.eq(a.phys.v.x < 0 and a.phys.v.z > 0, true, "toward the centre"); check.eq(a.mt, 6)
end)

check.run("Reflect: starts with the press, takes everything, bursts by the count", function()
	local r = world()
	local p = r.players[1]
	local z = npc(r, { pos = V(500, 0, 0) })
	tick(r, 5)
	check.eq(r.K.ReflectUp(p), false)
	press(p, REFLECT)
	tick(r, 3)
	check.eq(p.nw2.kh2sora_mp, 90)
	check.eq(r.K.ReflectUp(p), true, "nothing can hurt him (sv_hurt.lua HurtStar)"); check.eq(r.K.ReflectUp(z), false)
	local L = table.concat(r.logs, "\n")
	check.eq(L:find("CAST start") < L:find("CAST shot"), true, "the start's line first")
	for _ = 1, 8 do check.eq(r.hurt(p, 5, BULLET, z), false) end -- one shotgun blast
	check.eq(r.hurt(p, 5, BLAST, z), false); check.eq(r.hurt(p, 5, BURN, r.env.NULL), false); check.eq(r.hurt(p, 5, BURN, r.env.NULL), false)
	check.eq(p.health, 20); check.eq(p:GetHitSeq(), 0, "no hurt reaction")
	check.eq(Spells.unpack(p.nw2.kh2sora_spell1).count, 1, "the clients see the count")
	for _ = 1, 4 do tick(r, 1) check.eq(r.hurt(p, 5, CLUB, z), false) end
	check.eq(#logs(r, "REFLECT block"), 5); check.eq(#logs(r, "REFLECT void"), 2); check.eq(#logs(r, "GUARD repel"), 0, "nobody is pushed by it")
	local near = npc(r, { pos = V(310 * CM + 16, 0, 0) }) -- only the second burst hit (320 cm) reaches it
	local at = npc(r, { pos = V(100, 0, 0), index = 70 })
	at.SetPos = function() end -- (the blow would carry it out of reach)
	tick(r, 110)
	check.eq(#logs(r, "REFLECT burst .*tier=2 count=5"), 1); check.eq(Spells.unpack(p.nw2.kh2sora_spell1).burst, 2)
	check.eq(#near.hits, 1); check.eq(#at.hits, 4, "28 GFR every 10, then the last one"); check.eq(#z.hits, 0)
	check.eq(r.K.ReflectUp(p), false)
	check.eq(r.hurt(p, 5, CLUB, z), true, "over: it hurts again")
end)

-- fbguard: kh2sora_feature_reflectrepel 1: what meets the barrier (DATA atkp 573: Type 3, RefactSelf 2, RefactOther 0, as the Guard's 161 but
-- for the Type) sends its melee attacker back by the Guard's own path; the count and the burst stay as they are
check.run("Reflect repels: a melee attacker staggers with the switch, not without; count and burst are the same", function()
	local seen = {}
	for _, on in ipairs({ 0, 1 }) do
		local r = world({ cv = { kh2sora_feature_reflectrepel = on } })
		local p = r.players[1]
		local z = npc(r, { pos = V(40, 0, 0) })
		z.SetPos = function() end
		tick(r, 5)
		press(p, REFLECT)
		tick(r, 3)
		check.eq(r.hurt(p, 5, CLUB, z), false); check.eq(r.hurt(p, 5, CLUB, z), false) -- twice in one tick: one repel
		check.eq(#logs(r, "GUARD repel .*how=npc dir=1.00,%-?0.00"), on, "pushed away from Sora")
		check.eq(z.sched, on == 1 and 99 or nil, "the flinch")
		for _ = 1, 4 do tick(r, 1) check.eq(r.hurt(p, 5, 4, z), false) end -- a slash is melee too
		check.eq(#logs(r, "GUARD repel"), on * 5, "each blow")
		check.eq(p.health, 20); check.eq(p:GetHitSeq(), 0); check.eq(p:GetBlockSeq(), 0, "he plays no Guard reaction")
		tick(r, 110)
		seen[on] = { #logs(r, "REFLECT block"), #z.hits, logs(r, "REFLECT burst")[1] }
	end
	check.eq(seen[0][1], 5); check.eq(seen[1][1], 5)
	check.eq(seen[0][3] ~= nil, true); check.eq(seen[1][3], seen[0][3], "the same burst"); check.eq(seen[1][2], seen[0][2], "the same hits of it")
end)
check.run("Reflect repels: bullets, blasts and a trigger push nobody; a NextBot is pushed", function()
	local r = world({ cv = { kh2sora_feature_reflectrepel = 1 } })
	local p = r.players[1]
	local z, n = npc(r, { pos = V(60, 0, 0) }), npc(r, { pos = V(0, 60, 0), nextbot = true })
	tick(r, 5)
	press(p, REFLECT)
	tick(r, 3)
	for _, ty in ipairs({ BULLET, BLAST, BURN, 256, 0 }) do check.eq(r.hurt(p, 5, ty, z), false) tick(r, 1) end
	check.eq(r.hurt(p, 5, CLUB, r.env.NULL), false)
	check.eq(#logs(r, "GUARD repel"), 0); check.eq(z.sched, nil)
	check.eq(r.hurt(p, 5, CLUB, n), false); check.eq(#logs(r, "GUARD repel .*how=nextbot dir=%-?0.00,1.00"), 1)
	tick(r, 120)
	check.eq(r.hurt(p, 5, CLUB, z), true, "the barrier is over"); check.eq(#logs(r, "GUARD repel"), 1)
end)
check.run("Reflect repels: another Sora by KH2's own rule, a plain player by the push, nobody without pvp or a duel", function()
	for _, pvp in ipairs({ 0, 1 }) do
		local r = world({ cv = { kh2sora_feature_reflectrepel = 1, kh2sora_pvp = pvp } })
		local K, p, q, plain = r.K, r.players[1], r.players[2], r.players[3]
		r.env.KH2Sora.CanHitPlayer = function() return r.cv.kh2sora_pvp == 1 end
		q.pos, plain.pos, plain.sora = V(60, 0, 0), V(-60, 0, 0), false
		plain.SetVelocity = function(s, v) s.vel = v end
		tick(r, 5)
		press(p, REFLECT)
		tick(r, 3)
		local function swing(c) -- a hit in sv_combat.lua's bracket
			c.ent = p
			K.GuardCombo = c
			check.eq(r.hurt(p, 5, CLUB, q), false)
			K.GuardCombo = nil
			check.eq(c.blocked, "barrier")
			return c
		end
		local seq = q:GetHitSeq()
		local c = swing({ refself = 0 })
		check.eq(q:GetHitSeq(), seq + pvp, "RefactSelf 0: he rebounds"); check.eq(c.met, true, "his swing connected")
		if pvp == 1 then check.eq(q:GetHitReact(), require("kh2sora.core.hurt").REBOUND) end
		tick(r, 1); seq = q:GetHitSeq()
		c = swing({ refself = 2 }); check.eq(q:GetHitSeq(), seq, "RefactSelf 2: he goes on"); check.eq(c.met, true)
		tick(r, 1)
		swing({ refself = 2, magic = true }) -- Type 1 meets Type 3 as well
		tick(r, 1)
		swing({ magic = true }); swing({ spell = true }); swing({ spell = true, magic = true })
		check.eq(q:GetHitSeq(), seq, "a Type 1 swing without the column and a spell: nothing to their owner")
		tick(r, 1)
		check.eq(r.hurt(p, 5, CLUB, plain), false); check.eq(plain.vel ~= nil, pvp == 1, "a plain player")
	end
end)

check.run("Reflect: nothing blocked, a recast, death, another Sora's spell", function()
	local r = world({ cv = { kh2sora_pvp = 1 } })
	local p, q = r.players[1], r.players[2]
	local z = npc(r, { pos = V(60, 0, 0) })
	tick(r, 5)
	press(p, REFLECT)
	tick(r, 100)
	check.eq(#logs(r, "REFLECT burst"), 0); check.eq(#z.hits, 0)
	press(p, REFLECT)
	tick(r, 5)
	r.hurt(p, 5, CLUB, z)
	tick(r, 35)
	press(p, REFLECT)
	tick(r, 10)
	check.eq(#logs(r, "SPELL end .*why=recast"), 1); check.eq(Spells.unpack(p.nw2.kh2sora_spell3).count, 1, "the count goes on")
	p.alive = false
	tick(r, 80)
	check.eq(#logs(r, "REFLECT burst"), 0, "no burst from a corpse")
	p.alive = true
	q.pos = V(0, 30, 0)
	tick(r, 60)
	press(p, REFLECT)
	tick(r, 2)
	local c = {}
	r.K.GuardCombo = { ent = p, spell = true }
	c = r.K.GuardCombo
	check.eq(r.hurt(p, 5, 0, q), false); check.eq(c.blocked, "barrier")
	r.K.GuardCombo = nil
end)

check.run("magic 2 off: no barrier, no hold, nothing asked", function()
	local r = world({ cv = { kh2sora_feature_magic2 = 0 } })
	local p, z = r.players[1], npc(r, { pos = V(60, 0, 0) })
	tick(r, 5)
	press(p, REFLECT)
	tick(r, 5)
	check.eq(#logs(r, "CAST refused .*why=noslot"), 1); check.eq(r.hurt(p, 5, CLUB, z), true); check.eq(#logs(r, "REFLECT") + #logs(r, "MAGNET") + #logs(r, "MPABIL"), 0)
end)

-- ---------------------------------------------------------------- abilities
local ON = { kh2sora_feature_mpabil = 1 }
check.run("MP Rage: the HP really lost, not in MP Charge, not for another", function()
	local r = world({ cv = ON })
	local p, q = r.players[1], r.players[2]
	local z = npc(r, { pos = V(300, 0, 0) })
	r.abil[p] = { mprage = 1 }
	tick(r, 5)
	r.K.MPSet(p, 10) r.K.MPSet(q, 10)
	r.hurt(p, 4, CLUB, z) r.hurt(q, 4, CLUB, z)
	check.eq(p.nw2.kh2sora_mp, 25, "4 of 20 HP: 15"); check.eq(q.nw2.kh2sora_mp, 10); check.eq(#logs(r, "MPABIL rage ply=1 lost=4.0 add=15 mp=25"), 1)
	r.K.MPSpend(p, 255, "t")
	r.hurt(p, 4, CLUB, z)
	check.eq(p.nw2.kh2sora_mp, 0, "never during MP Charge")
	r.cv.kh2sora_feature_mpabil = 0
	r.K.MPSet(p, 10)
	r.hurt(p, 4, CLUB, z)
	check.eq(p.nw2.kh2sora_mp, 10)
end)

check.run("MP Haste, the gauge's rate", function()
	local r = world({ cv = ON })
	local p, q = r.players[1], r.players[2]
	r.abil[p] = { mphastega = 1 }
	tick(r, 5)
	check.eq(r.K.MpDriveRate(p), false)
	r.K.MPSpend(p, 255, "t") r.K.MPSpend(q, 255, "t")
	tick(r, 100)
	local a, b = 3000 - r.K.MPOf(p).charge, 3000 - r.K.MPOf(q).charge
	check.near(a / b, 1.75, 0.001); check.eq(#logs(r, "MPABIL haste ply=1 rate=1.75"), 1); check.eq(#logs(r, "MPABIL haste"), 1)
	check.eq(r.K.MpDriveRate(p), true)
end)

check.run("Leaf Bracer: 60 GFR from Cure's cast frame", function()
	local r = world({ cv = ON })
	local p, q = r.players[1], r.players[2]
	local z = npc(r, { pos = V(60, 0, 0) })
	r.abil[p] = { leafbracer = 1 }
	tick(r, 5)
	press(p, CURE) press(q, CURE)
	tick(r, 60)
	check.eq(#logs(r, "MPABIL leaf"), 1)
	check.eq(r.hurt(p, 5, CLUB, z), false); check.eq(r.hurt(p, 5, BLAST, z), false); check.eq(r.hurt(q, 5, CLUB, z), true)
	check.eq(#logs(r, "GUARD repel ent=.*how=npc"), 1, "the melee hit only"); check.eq(p:GetHitSeq(), 0)
	tick(r, 40)
	check.eq(r.hurt(p, 5, CLUB, z), true, "over")
end)

check.run("Berserk Charge and the Boosts in the damage", function()
	local r = world({ cv = ON })
	local p, q = r.players[1], r.players[2]
	local z = npc(r, { pos = V(60, 0, 0) })
	r.abil[p] = { fireboost = 2, berserkcharge = 1 }
	tick(r, 5)
	local function hit(ply, row) z.hits = {} r.K.SpellHit(ply, { ent = z, kind = "npc", row = row, atkp = 1, spell = "fire", swing = 1, sub = 0, n = 0, g = 0, pos = z.pos, at = z.pos, dir = V(1, 0, 0), yaw = 0 }) return z.hits[1].Damage end
	local fire, ice, blade = { power = 1000, stat = 1, element = 1 }, { power = 1000, stat = 1, element = 2 }, { power = 1000 }
	local base, sword = hit(q, fire), hit(q, blade)
	check.eq(hit(p, fire), math.floor((base * 140 + 99) / 100)); check.eq(hit(p, ice), base); check.eq(hit(p, blade), sword)
	check.eq(#logs(r, "MPABIL boost ply=1 element=1 copies=2 pct=140"), 1)
	r.K.MPSpend(p, 255, "t")
	check.eq(hit(p, blade), sword + 20, "Str + 2 x Power 1000 / 100"); check.eq(hit(p, ice), base, "Magic is not Str"); check.eq(hit(q, blade), sword)
	check.eq(#logs(r, "MPABIL berserk ply=1 on=1"), 1)
	r.cv.kh2sora_feature_mpabil = 0
	check.eq(hit(p, fire), base)
end)

-- ---------------------------------------------------------------- review of 92651e3
local function centre(r) return Spells.unpack(r.players[1].nw2.kh2sora_spell1).pos end
local function caught(o)
	local r = world(o)
	local e = npc(r, { pos = V(90, 0, 0) })
	tick(r, 5)
	press(r.players[1], MAGNET)
	tick(r, 60)
	check.eq(e.mt, 0)
	return r, e
end

check.run("review 1: the physgun takes a held NPC", function()
	local r, e = caught()
	local q = r.players[2]
	q.GetActiveWeapon = function() return { GetClass = function() return "weapon_physgun" end } end
	r.hooks["OnPhysgunPickup/kh2sora_react"](q, e)
	check.eq(e.mt, 3, "let go at the pickup"); check.eq(e.nw2.kh2sora_held, false); check.eq(#logs(r, "MAGNET free .*why=grabbed"), 1)
	e.mt = 5 -- (whatever the physgun sets while it carries)
	local at = e.pos
	tick(r, 200)
	check.eq(e.mt, 5, "nobody touches its move type while it is carried"); check.eq((e.pos - at):Length(), 0)
	r.K.MPFill(r.players[1], "dbg")
	press(r.players[1], MAGNET)
	tick(r, 200)
	check.eq(#logs(r, "MAGNET hold"), 1, "a carried one is not held")
	e.mt = 0 -- the drop gives back what it found at the pickup
	r.hooks["PhysgunDrop/kh2sora_react"](q, e)
	later(r)
	check.eq(e.mt, 3, "not frozen for good")
end)

check.run("review 1: frozen with the physgun out of a hold stays frozen", function()
	local r, e = caught()
	local q = r.players[2]
	r.hooks["OnPhysgunPickup/kh2sora_react"](q, e)
	r.hooks["OnPhysgunFreeze/kh2sora_react"](nil, nil, e)
	e.mt = 0
	r.hooks["PhysgunDrop/kh2sora_react"](q, e)
	later(r)
	check.eq(e.mt, 0)
end)

check.run("review 2: a closed door and a wall of props stop it, bodies do not end in each other", function()
	local r = world()
	local e = npc(r, { pos = V(-70, 0, 0) })
	r.boxes[1] = { V(-40, -200, 0), V(-36, 200, 400), { valid = true, IsNPC = function() return false end, IsNextBot = function() return false end, IsPlayer = function() return false end } }
	local list = {}
	for i = 1, 5 do list[i] = npc(r, { pos = V(i % 2 == 0 and 30 or 64, -70 + 23 * i, 0) }) end
	tick(r, 5)
	press(r.players[1], MAGNET)
	local worst = -math.huge
	tick(r, 150, function() worst = math.max(worst, e.pos.x) end)
	check.eq(#logs(r, "MAGNET hold"), 6); check.eq(worst <= -56 + 0.01, true, "never into the door: " .. worst)
	check.eq(e.pos.z > 10, true, "but up along it")
	tick(r, 90)
	list[6] = e
	for i = 1, 6 do
		for j = i + 1, 6 do
			local d = list[i].pos - list[j].pos
			check.eq(math.abs(d.x) >= 31.9 or math.abs(d.y) >= 31.9 or math.abs(d.z) >= 71.9, true, i .. " in " .. j)
		end
		check.eq(list[i].mt, 3)
	end
end)

check.run("review 3: vehicles, carried props and what carries a player are left alone", function()
	for _, c in ipairs({ { "jeep", function(_, e) e.vehicle = true end }, { "carried", function(_, e) e.carried = true end },
		{ "a friend stands on it", function(r, e) r.players[2].GetGroundEntity = function() return e end end }, { "a seat on it", function(_, e) e.children = { { IsVehicle = function() return true end, IsPlayer = function() return false end } } end },
		{ "welded to what he stands on", function(r, e)
			local f = npc(r, { kind = "prop", pos = V(900, 0, 0), h = 30, mt = 6 })
			r.players[2].GetGroundEntity = function() return f end
			r.env.constraint = { GetAllConstrainedEntities = function() return { [e] = e, [f] = f } end }
		end } }) do
		local r = world()
		local e = npc(r, { kind = "prop", pos = V(90, 0, 0), h = 30, mt = 6 })
		c[2](r, e)
		tick(r, 5)
		press(r.players[1], MAGNET)
		tick(r, 100)
		check.eq(e.phys.n, nil, c[1]); check.eq(#e.hits, 0, c[1])
	end
	local r = world()
	local e = npc(r, { kind = "prop", pos = V(90, 0, 0), h = 30, mt = 6 })
	tick(r, 5)
	press(r.players[1], MAGNET)
	tick(r, 60)
	local n = e.phys.n
	r.players[2].GetGroundEntity = function() return e end
	tick(r, 60)
	check.eq(n > 0, true); check.eq(e.phys.n, n, "he jumped on it: no pull any more")
end)

check.run("review 3: a pulled crate hurts nobody the caster may not hurt", function()
	local r = world()
	local p, q = r.players[1], r.players[2]
	local e = npc(r, { kind = "prop", pos = V(90, 0, 0), h = 30, mt = 6 })
	tick(r, 5)
	for _, x in ipairs({ e, p, q }) do x.GetVelocity = function() return V() end end
	check.eq(r.hurt(q, 5, 1, e), true, "before: GMod's own rule")
	q.health = 20
	press(p, MAGNET)
	tick(r, 60)
	local seq = q:GetHitSeq()
	check.eq(r.hurt(q, 5, 1, e), false); check.eq(r.hurt(p, 5, 1, e), false, "nor the caster"); check.eq(q:GetHitSeq(), seq, "no flinch either")
	local jeep = { valid = true, IsPlayer = function() return false end, IsVehicle = function() return true end, GetDriver = function() return q end }
	local d = r.env.DamageInfo()
	d:SetAttacker(e) d:SetInflictor(e) d:SetDamage(5) d:SetDamageType(1)
	check.eq(r.hooks["EntityTakeDamage/kh2sora_magnet"](jeep, d), true, "his jeep")
	check.eq(r.hurt(q, 5, 1, r.players[3]), true, "another player's own hit is not ours")
	r.cv.kh2sora_pvp = 1
	check.eq(r.hurt(q, 5, 1, e), true, "pvp"); check.eq(r.hurt(p, 5, 1, e), false)
	r.cv.kh2sora_pvp = 0
	tick(r, 130)
	check.eq(r.hurt(q, 5, 1, e), false, "just let go: it still flies")
	tick(r, 260)
	q.health = 20
	check.eq(r.hurt(q, 5, 1, e), true, "lies about: GMod's own rule again")
end)

check.run("review 3: slow near a player", function()
	local function speed(at)
		local r = world()
		r.players[2].pos = at
		local e = npc(r, { kind = "prop", pos = V(90, 0, 0), h = 30, mt = 6 })
		r.players[1].pos = V(0, 0, 0)
		tick(r, 5)
		r.K.MagnetPull(r.players[1], { pos = { x = 0, y = 70, z = 5000 }, lv = 1, props = { [e] = true } }, 6)
		for _ = 1, 10 do r.K.MagnetPull(r.players[1], { pos = { x = 0, y = 70, z = 5000 }, lv = 1, props = { [e] = true } }, 6) end
		return e.phys.v:Length(), r, e
	end
	local v = speed(V(130, 0, 0))
	check.eq(v <= 100.01 and v > 50, true, "a friend next to it: " .. v)
end)

check.run("review 4 / 5: the body's middle goes to the hold radius", function()
	local r, e = caught()
	local hold = tonumber(logs(r, "MAGNET hold")[1]:match(" r=(%d+)"))
	r.players[1].pos = V(0, -3000, 0) -- (his own body would be in the way)
	tick(r, 110)
	local c = centre(r)
	local m = e:WorldSpaceCenter()
	local d = math.sqrt((m.x / CM - c.z) ^ 2 + (-m.y / CM - c.x) ^ 2 + (m.z / CM - c.y) ^ 2)
	check.eq(math.abs(d - hold) < 6, true, d .. " / " .. hold)
end)

check.run("review 6: Reflect's last hit never lands on a player (KH2's own 30 GFR after a hit, EXE)", function()
	local r = world({ cv = { kh2sora_pvp = 1, kh2sora_debug_combat = 1 } })
	local p, q = r.players[1], r.players[2]
	q.pos = V(60, 0, 0)
	local z = npc(r, { pos = V(-60, 0, 0) })
	z.SetPos = function() end
	tick(r, 5)
	press(p, REFLECT)
	tick(r, 5)
	r.hurt(p, 5, CLUB, z)
	q.TakeDamageInfo = function(s, d) s.hits = s.hits or {} s.hits[#s.hits + 1] = d end
	tick(r, 110, function() q.pos = V(60, 0, 0) end)
	check.eq(#z.hits, 4, "an NPC takes all"); check.eq(#q.hits, 3, "a player only the light ones")
	check.eq(#logs(r, "HIT .*atkp=667 ent=" .. tostring(z):gsub("%p", "%%%0")), 1); check.eq(#logs(r, "HIT .*atkp=667"), 1)
end)

check.run("review minor: a script takes it back, a saved game too", function()
	local r, e = caught()
	e.state = 4
	tick(r, 1)
	check.eq(e.mt, 3); check.eq(#logs(r, "MAGNET free .*why=script"), 1)
	tick(r, 60)
	check.eq(e.mt, 3)
	r, e = caught()
	local s = world() -- the loaded game: a new Lua state, the entity with its saved table and move type
	s.env.ents.GetAll = function() return { e } end
	s.hooks["Restored/kh2sora_react"]() later(s)
	check.eq(e.mt, 3); check.eq(e.nw2.kh2sora_held, false)
	local f = npc(s, { pos = V(90, 0, 0), mt = 0 })
	s.env.ents.GetAll = function() return { f } end
	s.hooks["Restored/kh2sora_react"]() later(s)
	check.eq(f.mt, 0, "never ours")
end)

check.run("a catch of Master's that runs on it ends, its own move type is the one that comes back", function()
	local r = world()
	local p = r.players[1]
	local e, fixed = npc(r, { pos = V(90, 0, 0) }), npc(r, { pos = V(-60, 0, 0), mt = 0 })
	local C = { kind = "catch", lo = 50, hi = 60, swirl = 3 }
	tick(r, 5)
	press(p, MAGNET)
	tick(r, 30)
	r.K.AttackLive = function() return true end
	for _, x in ipairs({ e, fixed }) do check.eq(r.K.ReactStart(p, x, "npc", C, {}, V(1, 0, 0), { swing = 1, stop = 99 }), "catch") end
	check.eq(e.mt, 0)
	tick(r, 30)
	check.eq(#logs(r, "MAGNET hold"), 1, "the one that never walks stays the catch's")
	check.eq(r.K.ReactStart(r.players[2], e, "npc", C, {}, V(1, 0, 0), { swing = 1, stop = 99 }), "held")
	tick(r, 200)
	check.eq(e.mt, 3)
end)

-- ---------------------------------------------------------------- second review (b5f5940)
local function crate(r, at, o)
	o = o or {}
	o.kind, o.pos, o.h, o.mt = "prop", at, 30, 6
	local e = npc(r, o)
	e.GetVelocity = function() return V() end
	e.WorldSpaceAABB = function(s) return s.pos + V(-s.w, -s.w, 0), s.pos + V(s.w, s.w, s.h) end
	return e
end
local function still(r) for _, x in ipairs(r.all) do x.GetVelocity = function() return V() end end end

check.run("again F2: the whole welded group is marked, and a loose prop it knocks on", function()
	local r = world()
	local p, q = r.players[1], r.players[2]
	still(r)
	local e, f, g, far = crate(r, V(90, 0, 0)), crate(r, V(900, 0, 0)), crate(r, V(900, 90, 0)), crate(r, V(900, 190, 0))
	r.env.constraint = { GetAllConstrainedEntities = function(x) return (x == e or x == f) and { [e] = e, [f] = f } or {} end }
	tick(r, 5)
	press(p, MAGNET)
	tick(r, 60)
	check.eq(r.hurt(q, 5, 1, f), false, "welded to the pulled one")
	check.eq(r.hurt(q, 1, 1, g), true, "not touched yet")
	e.cb(e, { HitEntity = g })
	check.eq(r.hurt(q, 5, 1, g), false, "knocked on")
	check.eq(r.hurt(q, 1, 1, far), true)
	e.cb(e, { HitEntity = r.env.NULL }) e.cb(e, { HitEntity = q })
	tick(r, 130 + 260)
	check.eq(e.cb, nil, "its collision callback is gone"); q.health = 20
	check.eq(r.hurt(q, 1, 1, g), true); check.eq(r.hurt(q, 1, 1, f), true)
end)

check.run("again F2: the 3 s start again with every pull; a pickup ends them for the group", function()
	local r = world()
	local p, q = r.players[1], r.players[2]
	still(r)
	local e, f = crate(r, V(90, 0, 0)), crate(r, V(900, 0, 0))
	r.env.constraint = { GetAllConstrainedEntities = function(x) return (x == e or x == f) and { [e] = e, [f] = f } or {} end }
	tick(r, 5)
	press(p, MAGNET)
	tick(r, 42)
	local o = { pos = { x = 0, y = 180, z = 0 }, lv = 1, props = { [e] = true } }
	tick(r, 190) -- (the spell is over about now)
	for _ = 1, 3 do r.K.MagnetPull(p, o, 6) tick(r, 150) end
	check.eq(r.hurt(q, 5, 1, e), false, "2.25 s after the last pull, 7 s after the first")
	tick(r, 60)
	check.eq(r.hurt(q, 1, 1, e), true, "3.1 s after it")
	for _, h in ipairs({ "OnPhysgunPickup", "GravGunOnPickedUp", "GravGunPunt", "OnPlayerPhysicsPickup" }) do
		r.K.MagnetPull(p, o, 6)
		check.eq(r.hurt(q, 5, 1, e), false, h)
		check.eq(r.hooks[h .. "/kh2sora_magnet"](q, f), nil, "never an answer for the game")
		check.eq(r.hurt(q, 1, 1, e), true, h .. ": somebody's own prop now"); check.eq(r.hurt(q, 1, 1, f), true)
	end
end)

check.run("again F3: prop protection", function()
	for _, c in ipairs({ { "may", true, true }, { "may not", false, false }, { "a part he may not move", true, false, true } }) do
		local r = world()
		local e, f = crate(r, V(90, 0, 0)), crate(r, V(900, 0, 0))
		r.env.CPPI = {}
		e.CPPICanPhysgun = function(_, p) return p == r.players[1] and c[2] end
		f.CPPICanPhysgun = function() return not c[4] end
		r.env.constraint = { GetAllConstrainedEntities = function() return { [e] = e, [f] = f } end }
		tick(r, 5)
		press(r.players[1], MAGNET)
		tick(r, 80)
		check.eq((e.phys.n or 0) > 0, c[3], c[1]); check.eq(#e.hits, 1, "the hit as any spell's")
	end
end)

check.run("again F3: he stands on a loose prop that lies on the pulled one", function()
	for _, c in ipairs({ { 30, 0, nil, "on it" }, { 60, 1, nil, "one more between" }, { 0, 0, 1, "beside it" } }) do
		local r = world()
		local e = crate(r, V(90, 0, 0))
		local mid = c[2] == 1 and crate(r, V(90, 0, 30)) or nil
		local top = crate(r, c[3] and V(122, 0, 0) or V(95, 0, c[1]))
		r.env.ents.FindInBox = function(lo, hi)
			local out = {}
			for _, x in ipairs(r.near) do
				local a, b = x:WorldSpaceAABB()
				if a.x <= hi.x and b.x >= lo.x and a.y <= hi.y and b.y >= lo.y and a.z <= hi.z and b.z >= lo.z then out[#out + 1] = x end
			end
			return out
		end
		r.players[2].GetGroundEntity = function() return top end
		tick(r, 5)
		press(r.players[1], MAGNET)
		tick(r, 80)
		check.eq((e.phys.n or 0) > 0, c[3] == 1, c[4])
		check.eq(top.phys.n, nil, "his own one never")
		check.eq(mid and mid.phys.n, nil)
	end
end)

check.run("again F3: a pulled crate and an NPC: the caster's friends are spared, the others are not", function()
	local r = world()
	still(r)
	local e = crate(r, V(90, 0, 0))
	local pal, foe = npc(r, { pos = V(500, 0, 0), friend = true }), npc(r, { pos = V(500, 90, 0) })
	tick(r, 5)
	press(r.players[1], MAGNET)
	tick(r, 60)
	local d = r.env.DamageInfo()
	d:SetAttacker(e) d:SetInflictor(e) d:SetDamage(5) d:SetDamageType(1)
	check.eq(r.hooks["EntityTakeDamage/kh2sora_magnet"](pal, d), true); check.eq(r.hooks["EntityTakeDamage/kh2sora_magnet"](foe, d), nil)
end)

check.run("again: one behind the caster is drawn through him, and never let go inside him", function()
	local function overlap(a, b)
		local x, y = a.pos, b.pos
		return math.abs(x.x - y.x) < 31.99 and math.abs(x.y - y.y) < 31.99 and x.z < y.z + 71.99 and y.z < x.z + 71.99
	end
	for _, at in ipairs({ V(-60, 0, 0), V(-50, 40, 0), V(-40, -40, 0), V(60, 0, 0) }) do
		local r = world()
		local p = r.players[1]
		local e = npc(r, { pos = at })
		tick(r, 5)
		press(p, MAGNET)
		local hung, run, last = 0, 0, nil
		tick(r, 210, function()
			if e.mt ~= 0 then return end
			run = last and (e.pos - last):Length() < 0.05 and run + 1 or 0 -- (one tick in eleven has no GFR)
			hung = math.max(hung, run)
			last = e.pos
		end)
		local hold = tonumber(logs(r, "MAGNET hold")[1]:match(" r=(%d+)"))
		check.eq(hung < 3, true, "hung for " .. hung .. " ticks")
		tick(r, 20)
		check.eq(e.mt, 3); check.eq(overlap(e, p), false, "let go inside him"); check.eq(p.pos.x, 0)
		local c, m = centre(r), last + V(0, 0, 36)
		local d = math.sqrt((m.x / CM - c.z) ^ 2 + (-m.y / CM - c.x) ^ 2 + (m.z / CM - c.y) ^ 2)
		check.eq(math.abs(d - hold) < 8, true, "at its radius: " .. d .. " / " .. hold)
	end
	-- no room on his other side: along the wall
	local r = world()
	local p = r.players[1]
	for i, b in ipairs({ { V(-60, -60, 0), V(-20, 60, 200) }, { V(-60, 20, 0), V(60, 60, 200) } }) do r.boxes[i] = { b[1], b[2], r.env.NULL } end
	local e = npc(r, { pos = V(5, -60, 0) })
	tick(r, 5)
	press(p, MAGNET)
	tick(r, 235)
	check.eq(e.mt, 3); check.eq(overlap(e, p), false); check.eq(e.pos.x >= -4 and e.pos.y <= 4, true, "not in a wall")
end)

check.run("the held Keyblade's Magic counts for Cure and for a spell's hit, also after another pick while it runs (D-KB-8)", function()
	local function go(slot, mag, after)
		local r = world({ cv = { kh2sora_debug_combat = 1 } })
		local p = r.players[1]
		r.K.HeldRow = function() return { mag = mag } end
		p.health, p.maxhealth = 5, 200
		local e = npc(r, { pos = V(60, 0, 0) })
		tick(r, 5)
		press(p, slot)
		tick(r, 63, function() if after and logs(r, "MAGIC cast")[1] then mag = after end end)
		local hit = logs(r, "HIT .*spell=fire")[1]
		return p.health, hit and tonumber(hit:match("kh2=(%d+)"))
	end
	local base, more = go(CURE), go(CURE, 6)
	check.eq(go(CURE, 1), base, "the Kingdom Key"); check.eq(more > base, true)
	local function kh2(...) local _, n = go(FIRE, ...) return n end
	check.eq(kh2(), 4); check.eq(kh2(6), 6, "50 x 12"); check.eq(kh2(6, 1), 6)
end)

check.run("Reflect's bursts and Fire's ring hit a boss on his balls, not on his box (three Soras)", function()
	-- (bossodd work round 3) a boss: the balls on his bones (sv_boss.lua BossTarget), found by name when his box is out of the search
	local function boss(r, at)
		local b = require("lib.boss_stub").new(V, { pos = V(100, 0, 0) })
		r.took, r.at = {}, at
		r.K.BossCanHit = function() return true end
		r.K.BossTakeHit = function(e, p, _, _, _, _, ball) r.took[#r.took + 1] = p; check.eq(ball, 1, "the ball he was hit on") end
		r.K.BossNear = function(_, l) l[#l + 1] = b return l end
		r.K.BossTarget = function(t, kh)
			t.at = { { x = r.at.x, y = r.at.y, z = r.at.z, r = 10 } }
			t.balls = { { pos = kh(r.at), r = 25.4 } }
			return t
		end
		return b
	end
	for _, c in ipairs({ { V(100, 0, 40), true }, { V(2000, 0, 40), false } }) do -- his box is beside Sora in both
		local r = world({ players = 3 })
		boss(r, c[1])
		local p, z = r.players[1], npc(r, { pos = V(500, 0, 0) })
		tick(r, 5); press(p, REFLECT); tick(r, 3); r.hurt(p, 5, CLUB, z); tick(r, 110)
		check.eq(#r.took > 0, c[2], "Reflect, " .. #r.took); for _, q in ipairs(r.took) do check.eq(q, p) end
		r.took, r.at = {}, V(c[1].x * 0.5, 0, 40); r.K.MPFill(p, "test"); press(p, FIRE); tick(r, 90)
		check.eq(#r.took > 0, c[2], "Fire, " .. #r.took)
	end
end)

check.run("Magnet sends a Shadow Flare orb away and does not hold it", function()
	local r = world()
	local o = require("lib.orb_real")(r)(V(60, 0, 60))
	tick(r, 5)
	press(r.players[1], MAGNET)
	for _ = 1, 150 do tick(r) end
	check.eq(o.n, 1); check.eq(#logs(r, "MAGNET hold"), 0); check.eq(#o.hits, 0)
end)
