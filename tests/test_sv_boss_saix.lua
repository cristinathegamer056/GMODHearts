-- sv_boss.lua / sv_bosskin.lua / sv_boss_saix.lua under the stubs of tests/lib/svboss_stub.lua: what somebody carries, his stick out of his commands, a ring that is smaller where the map
-- has no room, a body no attack finds. The stand-in boss is tests/lib/bosskin_fix.lua's, scripts and numbers of our own, no KH2 data.
setfenv(1, require("lib.svboss_stub"))
local K = require("lib.bosskin_fix")
local BdxVM, BossKin, BossFight = require("kh2sora.core.bdxvm"), require("kh2sora.core.bosskin"), require("kh2sora.core.bossfight")
local BossObj, Hurt, Units, Params = require("kh2sora.core.bossobj"), require("kh2sora.core.hurt"), require("kh2sora.core.units"), require("kh2sora.core.params")
_G.hook.Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end

cv.kh2sora_feature_bosses, cv.kh2sora_debug_boss, cv.kh2sora_boss_visit = "1", "1", "0"
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
local N, F, M, own = 0, nil, nil, nil
local STICK = "StartCommand/kh2sora_saix_stick"
local function glue(m, d)
	M = m
	own = assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss_saix.lua"))()(m, d)
	local start = own.start
	own.start = function(f) F = f; start(f) end
	return own, d
end
local function spawn(n, edit)
	N = N + 1
	local def = K.def({ edit = function(d)
		local g = d.kin[K.GEAR]
		g.hurt = {}
		g.motions[0] = { len = 200, loop_top = 0, hits = { { start = 0, stop = -1, atkp = 100, group = 1, n = -1, shapes = { { kind = 3, r = 60, at = { 0, 0, 0 } } } } } }
		if edit then edit(d) end
	end })
	def.name, def.label, def.model, def.glue = "saixtest" .. N, "Kin", "models/kin.mdl", glue
	def.kin[K.ID].name, def.kin[K.GEAR].name = def.name, def.name .. "_gear"
	KH2Sora.BossRegister(def.name, def)
	players = {}
	for i = 1, n do
		local p = i == 1 and p1 or i == 2 and p2 or mkply(60 + i, 0, 0)
		players[i] = p
		local a = 2 * math.pi * i / n
		p.pos, p.alive, p.hp, p.nw2 = Vector(200 * math.cos(a), 200 * math.sin(a), 0), true, 100, {}
	end
	logs, sent = {}, {}
	now = now + 2
	F = nil
	cmds.kh2sora_boss_spawn(p1, nil, { def.name, "data" })
	return made[#made], def
end
local function no_error() check.eq(count("ERROR"), 0, has("ERROR")) end
local function over(e) hooks["EntityRemoved/kh2sora_boss"](e); e.removed = true end
local function reset() for _, e in ipairs(made) do if not e.removed then e:Remove() end end made = {} end
local REC, VEC = K.W + 300, K.W + 320
local function call(V, id, ...) return (M.BdxCall.get(1, id).fn(V.vm, { ... }, V.ctx, {}) or {})[1] end
-- player i takes the thing -> its handle, its view, its entity
local function take(a, i)
	local g = BossKin.appear(F.run.kin, K.GEAR); run(a, 3)
	local V, h = BossKin.view(F.run.kin, g), BossFight.handle(F.run.fight, players[i].id)
	check.eq(call(V, 29, g, h, 253, 0) > 0, true)
	BdxVM.poke(V.vm, REC + 4, g); BdxVM.poke(V.vm, VEC + 4, h); call(V, 18, REC, VEC, 5, 0, 0, 0)
	run(a, 1)
	return g, V, made[#made]
end
local BossRun = require("kh2sora.core.bossrun")

check.run("a body without a ball to be hit on: nobody's target, in nobody's way, no sweep finds it; the others as ever", function()
	reset()
	local a = spawn(4); run(a, 2)
	local b0 = #made
	BossKin.appear(F.run.kin, K.GEAR); BossKin.appear(F.run.kin, K.ID); run(a, 3)
	local g, h = made[b0 + 1], made[b0 + 2]
	for _, p in ipairs(players) do
		check.eq(KH2Sora.BossCanHit(p, g), false); check.eq(KH2Sora.BossCanHit(p, h), true)
		for _, e in ipairs(KH2Sora.BossNear(p, {})) do check.eq(e ~= g, true) end
	end
	check.eq(g.notsolid ~= false, true); check.eq(h.notsolid, false); check.eq(g.nw.Fade % 2, 0, "seen all the same")
	no_error(); over(a)
end)

check.run("whoever carries it keeps it through a flinch, is pushed the way the hit goes; a throw is the old way; who holds nothing: not asked (1, 4, 8 fighters)", function()
	local flinch, blow
	for r = 0, 40 do if Hurt.class(r) == 1 then flinch = flinch or r elseif Hurt.class(r) >= 2 then blow = blow or r end end
	for _, n in ipairs({ 1, 4, 8 }) do
		reset()
		local a = spawn(n); run(a, 2)
		local _, V = take(a, n)
		local p = players[n]
		check.eq(BossRun.carried(F.run, V), p.id)
		check.eq(KH2Sora.BossHeldHit(p, { react = flinch, ks1 = 200 }, 0, -1), true)
		local k = F.run.proxies[BossFight.handle(F.run.fight, p.id)].kick
		check.near(k.x, 1, 1e-6, "GMod's -y is KH2's x"); check.near(k.z, 0, 1e-6)
		check.eq(KH2Sora.BossHeldHit(p, { react = blow, ks1 = 200, ks2 = 100 }, 0, -1), false)
		if n > 1 then check.eq(KH2Sora.BossHeldHit(players[1], { react = flinch, ks1 = 200 }, 0, -1), false) end
		no_error(); over(a)
	end
	check.eq(KH2Sora.BossHeldHit(p1, { react = flinch, ks1 = 200 }, 0, -1), false, "no fight")
end)

-- seen in the game: Sora hit him with the claymore and a Keyblade's spark came, not the claymore's black ball
check.run("what the carried thing hits shows out of ITS own file, on him who was hit; no spark and no sound of the Keyblade (1, 4 fighters)", function()
	local key = 0
	KH2Sora.SoundSrv = { hit = function() key = key + 1 end }
	for _, n in ipairs({ 1, 4 }) do
		for _, effect in ipairs({ 5, 0 }) do
			reset(); key = 0
			local a = spawn(n, function(d) d.tables.atkp[100].effect = effect; d.tables.atkp[100].sound = -1 end); run(a, 2)
			local _, V, e = take(a, n)
			F.run.proxies[BossFight.handle(F.run.fight, players[n].id)].pos = { x = F.run.boss.pos.x, y = F.run.boss.pos.y, z = F.run.boss.pos.z }
			local struck = 0
			local hits = M.BossRun.capture_hits
			M.BossRun.capture_hits = function(...) local out = hits(...); struck = struck + #out; return out end
			players[n].pos = a:GetPos(); sent = {}
			BossObj.motion_start(V.boss, 0, 0); run(a, 4)
			M.BossRun.capture_hits = hits
			local its = 0
			for _, m in ipairs(sent) do if m.name == "kh2sora_boss_fx" and m.w[1] == e:EntIndex() then its = its + 1 end end
			check.eq(struck > 0, true, "it hits"); check.eq(its, effect > 0 and 1 or 0, "effect " .. effect); check.eq(key, 0)
			no_error(); over(a)
		end
	end
	KH2Sora.SoundSrv = nil
end)

check.run("his stick: from his commands while he is held, turned by his view; forward is the way he looks; nobody else's, and gone with the fight (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		reset()
		local a = spawn(n); run(a, 2)
		check.eq(hooks[STICK] ~= nil, true)
		take(a, n)
		local p = players[n]
		check.eq((p.nw2.kh2sora_cap or 0) > 0, true)
		local function cmd(f, s, yaw) hooks[STICK](p, { GetForwardMove = function() return f end, GetSideMove = function() return s end, GetViewAngles = function() return { y = yaw } end }) end
		check.eq(own.stick(F, p.id), nil, "none yet")
		cmd(0, 0, 0); check.eq(select(3, own.stick(F, p.id)), 0)
		cmd(10000, 0, 0); local x, z, w = own.stick(F, p.id)
		check.near(x, 0, 1e-6); check.near(z, 1, 1e-6, "GMod's x is KH2's z"); check.eq(w > 0.9, true)
		cmd(10000, 0, 90); x, z = own.stick(F, p.id); check.near(x, -1, 1e-6); check.near(z, 0, 1e-6)
		cmd(0, 10000, 0); x, z = own.stick(F, p.id); check.near(math.abs(x), 1, 1e-6); check.near(x, 1, 1e-6, "right: GMod's -y")
		if n > 1 then hooks[STICK](players[1], { GetForwardMove = function() return 9 end, GetSideMove = function() return 9 end, GetViewAngles = function() return { y = 0 } end }); check.eq(own.stick(F, players[1].id), nil, "not held") end
		no_error(); over(a); check.eq(hooks[STICK], nil, "nothing stays")
	end
end)

check.run("whoever carries it goes down or leaves: his hold is over at once, the fight goes on without an error (4, 8 fighters); alone: it ends", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, gone in ipairs({ false, true }) do
			reset()
			local a = spawn(n); run(a, 2)
			local _, V = take(a, n)
			local p = players[n]
			if gone then
				for k, fn in pairs(hooks) do if k:find("^PlayerDisconnected/kh2sora_boss") then fn(p) end end
				p.removed = true
			else falls(p) end
			run(a, 3)
			check.eq(BossRun.carried(F.run, V), nil)
			if not gone then check.eq(p.nw2.kh2sora_cap or 0, 0) end
			no_error()
			if n > 1 then check.eq(a.removed, false); run(a, 20); no_error() end
			p.removed = false
			over(a)
		end
	end
end)

check.run("no room for his whole ring: the smaller one, without his room's walls; none for that either: the usual refusal; both asked once", function()
	reset()
	local real, asked, room = KH2Sora.RingFind, {}, 500 -- (u: less than the whole, more than the smaller)
	KH2Sora.RingFind = function(at, _, r, quiet) asked[#asked + 1] = { r, quiet }; if r <= room then return { x = at.x, y = at.y, z = at.z, r = r } end return nil, "blocked" end
	local big, less = Units.khcm_to_u(1875), Units.khcm_to_u(1096)
	local function edit(d) d.ring, d.ring_less = 1875, 1096 end
	local a = spawn(2, edit); check.eq(#asked, 2); check.near(asked[1][1], big, 1e-6); check.near(asked[2][1], less, 1e-6)
	check.eq(asked[1][2], true, "no word to the player for the first"); check.eq(asked[2][2], false)
	check.near(a.nw.RingR, less, 1e-3); no_error(); over(a)
	room, asked = 1e9, {}; a = spawn(2, edit); check.eq(#asked, 1); check.near(a.nw.RingR, big, 1e-3); over(a)
	room, asked, F = 1, {}, nil; local n = #made; spawn(2, edit); check.eq(F, nil); check.eq(#asked, 2)
	for i = n + 1, #made do check.eq(made[i].removed, true, "nothing stays") end
	KH2Sora.RingFind = real
end)
