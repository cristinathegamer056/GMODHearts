-- sv_boss.lua / sv_bosskin.lua under the stubs of tests/lib/svboss_stub.lua: a boss with more bodies than one (core/bosskin.lua), each an entity: sent, hit, locked on to; and the hook
-- table of a boss's own files. The stand-in is tests/lib/bosskin_fix.lua's, scripts and numbers of our own, no KH2 data.
setfenv(1, require("lib.svboss_stub"))
local K = require("lib.bosskin_fix")
local BdxVM, BossKin = require("kh2sora.core.bdxvm"), require("kh2sora.core.bosskin")
local BossObj, Actor = require("kh2sora.core.bossobj"), require("kh2sora.core.actor")

cv.kh2sora_feature_bosses, cv.kh2sora_debug_boss, cv.kh2sora_boss_visit = "1", "1", "0"
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()

local N, F, M, said = 0, nil, nil, {} -- F = the fight's record, as his own file gets it; said = the hooks that were called
local function glue(m, d)
	M = m
	local function say(n) return function(f, ...) said[#said + 1] = { n, f = f, ... } end end
	return { start = function(f) F = f; say("start")(f) end, event = say("event"), frame = say("frame"), tick = say("tick"), over = say("over") }, d
end
-- n fighters in a circle, he in the middle -> his entity
local function spawn(n, edit)
	N = N + 1
	local def = K.def({ edit = edit })
	def.name, def.label, def.model, def.glue = "kintest" .. N, "Kin", "models/kin.mdl", def.glue or glue
	def.kin[K.ID].name = def.name
	def.kin[K.GEAR].name = def.name .. "_gear"
	KH2Sora.BossRegister(def.name, def)
	players = {}
	for i = 1, n do
		local p = i == 1 and p1 or i == 2 and p2 or mkply(60 + i, 0, 0)
		players[i] = p
		local a = 2 * math.pi * i / n
		p.pos, p.alive, p.hp, p.nw2 = Vector(200 * math.cos(a), 200 * math.sin(a), 0), true, 100, {}
	end
	logs, sent, said = {}, {}, {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { def.name, "data" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	return b, def
end
local function add(id) return BossKin.appear(F.run.kin, id or K.ID) end
local function view(h) return BossKin.view(F.run.kin, h) end
local function peek(h, a) return BdxVM.peek(view(h).vm, K.W + a) end
local function hp() return BdxVM.peek(F.run.vm, F.run.fight.sheet_addr) end
local function live() local l = {}; for _, e in ipairs(made) do if not e.removed then l[#l + 1] = e end end return l end
local function no_error() check.eq(count("ERROR"), 0, has("ERROR")) end
local function over(e) hooks["EntityRemoved/kh2sora_boss"](e); e.removed = true end
local function clear() for _, e in ipairs(live()) do e:Remove() end end
local HIT = { power = 50, react = 0, revenge = 3 }
local function reset() clear(); made = {} end

check.run("each body is an entity: there when it is made, hidden; seen, solid and lockable from its script's first frame on; its place, motion and name its own (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		reset()
		local a, def = spawn(n)
		run(a, 3)
		check.eq(#live(), 1); check.eq(a.nw.BodyNo or 0, 0, "he leads")
		local h = add(); BossKin.obj(F.run.kin, h).pos.x = 200
		local g = add(K.GEAR)
		run(a, 1)
		check.eq(#live(), 3, "his two others")
		local b, c = made[2], made[3]
		check.eq(b.class, "kh2sora_boss"); check.eq(b.nw.BossName, def.name); check.eq(c.nw.BossName, def.name .. "_gear")
		check.eq(b.model, "models/kin.mdl"); check.eq(c.model, "models/kh2sora/boss/" .. def.name .. "_gear.mdl")
		check.eq(b.nw.BodyNo > 0 and c.nw.BodyNo > b.nw.BodyNo, true)
		check.eq(b.nw.RingX, a.nw.RingX); check.eq(b.nw.RingR, a.nw.RingR); check.eq(b.nw.RingYaw, a.nw.RingYaw)
		run(a, 1); BossObj.motion_start(view(h).boss, 3, 0); run(a, 2)
		check.eq(b.nw.Fade % 2, 0, "seen"); check.eq(b.notsolid, false); check.eq(b.nw.BodyBits, 0)
		check.eq((b.nw.PN or 0) > 0, true, "his places go out"); check.eq(b.nw.MSlot, 3); check.eq(a.nw.MSlot ~= 3, true)
		check.near(b.pos.y, a.nw.RingY - require("kh2sora.core.units").khcm_to_u(200), 0.01); check.near(a.pos.y, a.nw.RingY, 0.01)
		for _, p in ipairs(players) do
			check.eq(KH2Sora.BossCanHit(p, b), true); check.eq(KH2Sora.BossCanHit(p, c), true); check.eq(p.nw2.kh2sora_boss, a)
			local near = KH2Sora.BossNear(p, {}); check.eq(#near, 3, "all in reach of a sweep")
		end
		no_error(); over(a); check.eq(#live(), 0, "the fight ends: nothing stays")
	end
end)

check.run("the fight runs once a tick, whichever of them thinks", function()
	reset()
	local a = spawn(4); add(); run(a, 2)
	local f0 = F.run.frames
	for _ = 1, 10 do now = now + 1 / 60; for _, e in ipairs(live()) do e:Think() end end
	check.eq(F.run.frames, f0 + 10); no_error(); over(a)
end)

check.run("the struck body feels it: its own meter, flinch and script; one HP for all; one with a sheet of its own keeps its own (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		reset()
		local a = spawn(n); run(a, 2)
		local h, g = add(), add(K.GEAR); run(a, 3)
		local b, c, full = made[2], made[3], hp()
		for i, p in ipairs(players) do
			KH2Sora.BossTakeHit(b, p, HIT, nil, 0)
			check.eq(peek(h, 56), i, "its script felt it")
		end
		check.eq(hp() < full, true); check.eq(view(h).fight.karma, 3 * n); check.eq(F.run.fight.karma, 0, "not the one who leads")
		local left, own = hp(), BdxVM.peek(view(g).vm, view(g).fight.sheet_addr)
		KH2Sora.BossTakeHit(c, players[n], HIT, nil, 0)
		check.eq(hp(), left); check.eq(BdxVM.peek(view(g).vm, view(g).fight.sheet_addr) < own, true)
		no_error(); over(a)
	end
end)

check.run("a body's attack: the damage comes from its entity, with its own effects' handles; its events are its entity's", function()
	reset()
	local a = spawn(4); run(a, 2)
	local h = add(); run(a, 2)
	local b, V = made[2], view(h)
	local p = players[3]; p.pos = Vector(b.pos.x, b.pos.y, b.pos.z)
	for i, q in ipairs(players) do if i ~= 3 then q.pos = Vector(b.pos.x + 400, b.pos.y + 40 * i, 0) end end
	V.boss.pos.x = 0; F.run.boss.pos.z = -600
	BossObj.motion_start(V.boss, 3, 0)
	sent = {}
	BossObj.event(V.boss, { "se", 5, 0, 0, 0 })
	run(a, 5)
	check.eq(#p.hurt > 0, true, "hit"); check.eq(p.hurt[#p.hurt].att, b); check.eq(p.hurt[#p.hurt].bracket, true)
	local mine
	for _, m in ipairs(sent) do if m.name == "kh2sora_boss_fx" and m.w[1] == b:EntIndex() then mine = true end end
	check.eq(mine, true, "its sound, on its entity")
	no_error(); over(a)
end)

check.run("a body leaves: not seen, not hit, not in the way from that KH2 frame on; its entity goes a little later; the others fight on", function()
	reset()
	local a = spawn(4); run(a, 2)
	local h = add(); run(a, 3)
	local b = made[2]
	view(h).boss.left = true; BossObj.fade(view(h) and view(h).boss or BossKin.of(F.run, { body = h }).boss, 0, 0)
	run(a, 1)
	check.eq(b.nw.Fade % 2, 1, "faded out"); check.near(b.nw.FadeT, now, 0.035); check.eq(b.notsolid, true)
	check.eq(b.nw.BodyBits, Actor.NOLOCK + Actor.NOAUTO + Actor.NOBODY)
	check.eq(KH2Sora.BossCanHit(p1, b), false); check.eq(#KH2Sora.BossNear(p1, {}), 1)
	local full = hp(); KH2Sora.BossTakeHit(b, p1, HIT, nil, 0); check.eq(hp(), full)
	check.eq(b.removed, false)
	for _ = 1, 60 * 13 do now = now + 1 / 60; for _, e in ipairs(live()) do e:Think() end end
	check.eq(b.removed, true); check.eq(a.removed, false); no_error(); over(a)
end)

check.run("the one who leads leaves: the next is 'the boss' for every fighter: bar, camera, fight go on with that entity (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		reset()
		local a = spawn(n); run(a, 2)
		add(); run(a, 3)
		local b, place = made[2], made[2].pos
		F.run.boss.left = true
		run(a, 1)
		check.eq(F.ent, b); check.eq(b.nw.BodyNo, 0); check.eq(a.nw.BodyNo > 0, true)
		check.near(b.pos.x, place.x, 0.5); check.near(b.pos.y, place.y, 0.5)
		for _, p in ipairs(players) do check.eq(p.nw2.kh2sora_boss, b); check.eq(KH2Sora.BossCanHit(p, b), true); check.eq(KH2Sora.BossCanHit(p, a), false) end
		check.eq(b.nw.BossHp, hp()); check.eq((b.nw.BossHpMax or 0) > 0, true)
		local f0 = F.run.frames
		for _ = 1, 60 * 13 do now = now + 1 / 60; for _, e in ipairs(live()) do e:Think() end end
		check.eq(F.run.frames, f0 + 60 * 13); check.eq(a.removed, true, "his own entity went, the fight did not end with it"); check.eq(count("left"), 0, has("left"))
		no_error(); over(b)
	end
end)

check.run("the last blow on another body: that one leads and dies in the end scene, the others are gone in that moment, their last events sent (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		reset()
		local a = spawn(n); run(a, 2)
		local h = add(); run(a, 3)
		local b = made[2]
		local o = F.run.boss
		BossObj.event(o, { "se", 9, 0, 0, 0 })
		sent = {}
		for _ = 1, 40 do if not F.run.dead then KH2Sora.BossTakeHit(b, players[n], { power = 60000, react = 0 }, nil, 0) end end
		check.eq(F.ent, b)
		run(b, 1)
		check.eq(has("^BOSS won by=") ~= nil, true, table.concat(logs, " | ")); check.eq(b.kh2sora_done, true); check.eq(b.removed, false, "he is seen dying")
		check.eq(a.nw.Fade % 2, 1, "gone"); check.eq(a.notsolid, true)
		local heard; for _, m in ipairs(sent) do if m.name == "kh2sora_boss_fx" and m.w[1] == a:EntIndex() then heard = true end end
		check.eq(heard, true, "his last events")
		for _ = 1, 60 * 3 do now = now + 1 / 60; for _, e in ipairs(live()) do e:Think() end end
		check.eq(a.removed, true); check.eq(b.removed, false)
		run(b, 600); check.eq(b.removed, true); no_error()
	end
end)

check.run("he has won: his bodies stay as they were until the game over, then none is left; a switch off: at once", function()
	reset()
	local a = spawn(2); run(a, 2); add(); run(a, 3)
	falls(p1); falls(p2); run(a, 2)
	check.eq(#live(), 2); check.eq(made[2].nw.BodyBits, Actor.NOLOCK + Actor.NOAUTO + Actor.NOBODY)
	for _ = 1, 60 * 20 do now = now + 1 / 60; for _, e in ipairs(live()) do e:Think() end end
	check.eq(#live(), 0); no_error()
	a = spawn(2); run(a, 2); add(); run(a, 3)
	cbs.kh2sora_feature_bosses(nil, nil, "0"); check.eq(#live(), 0); no_error()
end)

check.run("somebody removes one of his bodies (cleanup): the fight ends, nothing stays", function()
	reset()
	local a = spawn(2); run(a, 2); add(); run(a, 3)
	made[2]:Remove()
	check.eq(#live(), 0); check.eq(count("entity removed"), 1); no_error()
	check.eq(p1.nw2.kh2sora_boss, NULL); check.eq(a.removed, true)
end)

check.run("one that another body holds plays that body's motion", function()
	reset()
	local a, def = spawn(4); run(a, 2)
	local h, g = add(), add(K.GEAR); run(a, 3)
	local V, p = view(g), require("kh2sora.core.bossfight").handle(F.run.fight, players[2].id)
	check.eq((M.BdxCall.get(1, 29).fn(V.vm, { g, p, 253, 0 }, V.ctx, {}) or {})[1] > 0, true)
	run(a, 1)
	check.eq(players[2].nw2.kh2sora_capseq, def.name .. "_gear_cap253"); check.eq(h ~= nil, true)
	no_error(); over(a)
end)

check.run("his own file's hooks: start, each event with whose it is and when, each frame, each tick, the end once with why", function()
	reset()
	local a = spawn(4)
	local function n(k) local c = 0; for _, s in ipairs(said) do if s[1] == k then c = c + 1 end end return c end
	check.eq(n("start"), 1); check.eq(F.ent, a); check.eq(F.def ~= nil, true)
	run(a, 5); check.eq(n("tick"), 5); check.eq(n("frame"), F.run.frames)
	local h = add(); run(a, 2)
	BossObj.event(view(h).boss, { "gauge", 3, 10 }); BossObj.event(F.run.boss, { "gauge", 4, 10 }); run(a, 1)
	local got = {}
	for _, s in ipairs(said) do if s[1] == "event" and s[2][1] == "gauge" then got[s[4]] = s[2][2]; check.near(s[3], now, 0.035) end end
	check.eq(got[h], 3); check.eq(got[F.run.boss.handle], 4)
	over(a); check.eq(n("over"), 1); check.eq(said[#said][1], "over"); check.eq(said[#said][2], "left"); no_error()
end)

check.run("an error in his own file ends the fight with one line, as any other", function()
	reset()
	local bad = 0
	local a = spawn(2, function(d) d.glue = function() return { tick = function() bad = bad + 1; if bad == 3 then error("mine") end end } end end)
	run(a, 5); check.eq(count("ERROR"), 1); check.eq(has("ERROR"):find("mine", 1, true) ~= nil, true); check.eq(#live(), 0)
end)

local function player_handle(i) return require("kh2sora.core.bossfight").handle(F.run.fight, players[i].id) end
check.run("his gauge: there from the start as his def has it, then what his script says, whole for everybody (hundredths)", function()
	reset()
	local a = spawn(4, function(d) d.tables.gauge = { value = 100, max = 100 } end)
	run(a, 1); check.eq(a.nw.Gauge, 10000); check.eq(a.nw.GaugeMax, 10000)
	BossObj.event(F.run.boss, { "gauge", 33.333, 100 }); run(a, 1); check.eq(a.nw.Gauge, 3333)
	no_error(); over(a)
	a = spawn(1); run(a, 1); check.eq(a.nw.GaugeMax or 0, 0, "one without"); over(a)
	a = spawn(4, function(d) d.tables.gauge = { value = 100, max = 100 }; d.start = { len = 300, shots = {}, fades = {} } end)
	run(a, 1); check.eq(a.nw.Gauge or 0, 0, "D-BOSS-472: his script empties it when KH2's start scene is over: nobody who skipped its pictures sees it full"); check.eq(a.nw.GaugeMax, 10000); over(a)
end)

check.run("camera_warp: the camera of the one it is for, on its KH2 frame; nobody's: nothing (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		reset()
		local a = spawn(n); run(a, 2); local h = add(); run(a, 3)
		BossObj.event(view(h).boss, { "camera_warp", player_handle(n) }); BossObj.event(F.run.boss, { "camera_warp", 0 })
		run(a, 1)
		for i, p in ipairs(players) do
			if i == n then check.near(p.nw2.kh2sora_camwarp, now, 0.035) else check.eq(p.nw2.kh2sora_camwarp, nil) end
		end
		no_error(); over(a)
	end
end)

check.run("obj_control: off: no fighter has his controls, one who is out has his at once; on, or the end of the fight: all have them (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		reset()
		local a = spawn(n); run(a, 2)
		local function off() local c = 0; for _, p in ipairs(players) do if p.nw2.kh2sora_nocontrol then c = c + 1 end end return c end
		BossObj.event(F.run.boss, { "obj_control", 1, false }); run(a, 1); check.eq(off(), 0, "the friends': nobody here")
		BossObj.event(F.run.boss, { "obj_control", 0, false }); run(a, 1); check.eq(off(), n)
		if n > 1 then falls(players[n]); run(a, 1); check.eq(players[n].nw2.kh2sora_nocontrol, false); check.eq(off(), n - 1) end
		BossObj.event(F.run.boss, { "obj_control", 0, true }); run(a, 1); check.eq(off(), 0)
		BossObj.event(F.run.boss, { "obj_control", 0, false }); run(a, 1); check.eq(off() > 0, true)
		no_error(); over(a); check.eq(off(), 0, "nobody stays so")
	end
end)
