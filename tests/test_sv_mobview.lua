-- Many enemies on the server (sv_mob.lua, plan T5): how often each one's place is sent, who rests, what a tick leaves behind, the kill feed's names.
-- The hand-made enemy (core/bosstest.lua) walks to its player and hits every two seconds. No KH2 data.
setfenv(1, require("lib.svmob_fix"))
local garbage = require("lib.garbage")
local M = 100 / 2.54 -- u in a metre
local function F(e) return KH2Sora.MobFight(e) end
local function frames(e) return F(e).run.frames end
local function aims(e)
	local fight, l = KH2Sora.MobOf(e).run.fight, {}
	for _, id in ipairs(fight.ids) do if fight.f[id].in_fight then l[#l + 1] = id end end
	table.sort(l)
	return table.concat(l, ",")
end
local function at(p, x, y) p.pos = Vector(x * M, (y or 0) * M, 0) end
local function shot(by, n) return { GetAttacker = function() return by end, GetDamage = function() return n end } end
-- one who stands and does nothing: its idle motion (slot 0) from the start; act: { motion = .. } put into its object after each frame
local function idler(name, len, top, row)
	local A, BT = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local def = BT.def()
	def.bdx = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 0 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" }, "main", { "halt" }, { "b", "main" } }, { triggers = { [0] = "init", [1] = "main" }, work = 0x80 })
	def.motions = { [0] = { len = len or 60, loop_top = top or 0 } }
	row = row or {}
	row.label, row.cost, row.cmds = "Idler", 8, {}
	KH2Sora.MobRegister(name, def, row)
end
idler("idler")

check.run("the step goes by the nearest player: 1, 4 and 8 of them", function()
	for i = 3, 8 do human(mkply(i, 0, 0)) end
	for _, k in ipairs({ 1, 4, 8 }) do
		local all = { unpack(players) }
		only(k); clear()
		for i, p in ipairs(players) do at(p, -60 - i, 0) end -- (the nearest to all of them is the near one)
		at(players[k], 0, 0)
		local near, mid, far = put(5 * M), put(25 * M), put(38 * M)
		tick(1)
		check.eq(F(near).send.step, 1, k .. " players"); check.eq(F(mid).send.step, 2, k .. " players"); check.eq(F(far).send.step, 4, k .. " players")
		for i = #players + 1, #all do players[i] = all[i] end
	end
	only(2)
	clear(); at(p1, 0); at(p2, 0, 1); put(1 * M, 0, "idler")
	local late = assert(KH2Sora.MobSpawn("idler", Vector(38 * M, 0, 0), 0, p1, { delay = 0.2 }))
	tick(20); check.eq(F(late).send.step, 4, "one that came with a delay too")
end)

check.run("the one nearest to a player is sent every frame, however far: his clock needs one", function()
	clear(); only(2); at(p1, 0); at(p2, 0, 1)
	local a, b = put(35 * M, 0, "idler"), put(38 * M, 0, "idler")
	tick(1); check.eq(F(a).send.step, 1); check.eq(F(b).send.step, 4)
	at(p2, 73); tick(40); check.eq(F(b).send.step, 1, "each player has his own")
end)

check.run("a step does not grow while it walks; it does once it has stood", function()
	clear(); at(p1, 0); at(p2, 0, 1)
	put(1 * M, 0, "idler") -- (the clock's)
	local e = put(10 * M)
	tick(5); at(p1, -16); at(p2, -16, 1)
	tick(30); check.eq(F(e).send.step, 1, "it walks to them")
	clear(); put(-15 * M, 0, "idler"); e = put(10 * M, 0, "idler"); at(p1, 0); at(p2, 0, 1)
	put(1 * M, 0, "idler"); tick(20); at(p1, -14); at(p2, -14, 1); tick(1); check.eq(F(e).send.step, 2)
end)

check.run("one that is hit far away, or holds somebody, is sent every frame at once", function()
	clear(); at(p1, 0); at(p2, 0, 1)
	put(1 * M, 0, "idler")
	local e, g = put(38 * M, 0, "idler"), put(38 * M, 99, "idler")
	tick(20); check.eq(F(e).send.step, 4); check.eq(F(g).send.step, 4)
	KH2Sora.MobHurt(e, shot(p1, 5)); tick(1); check.eq(F(e).send.step, 1); check.eq(F(g).send.step, 4)
	F(g).ply[1], F(g).hold = p1, { [1] = {} }
	tick(1); check.eq(F(g).send.step, 1); F(g).hold = nil
end)

check.run("nobody within 40 m: it sees none, and once it stands idle its script rests; a player who comes wakes it at once", function()
	clear(); at(p1, 100); at(p2, -100)
	local e = put(0, 0, "idler")
	check.eq(aims(e), "", "at the spawn already")
	tick(5); local n = frames(e)
	tick(60); check.eq(frames(e), n, "it rests"); check.eq(count("MOB ERROR"), 0, table.concat(logs, " | "))
	local x = e.pos.x
	at(p1, 39); tick(1); check.eq(frames(e), n + 1, "awake in that tick"); check.eq(aims(e), "1"); check.eq(e.pos.x, x)
	at(p1, 43); tick(30); check.eq(aims(e), "1", "not lost at the line itself"); check.eq(frames(e), n + 31)
	at(p1, 45); tick(1); check.eq(aims(e), "")
end)

check.run("a player who only watches, or is hidden from NPCs, keeps it going too: he sees it", function()
	clear(); at(p1, 5); at(p2, -100); p1.watches = true
	local e = put(0, 0, "idler")
	tick(30); check.eq(frames(e) >= 30, true); check.eq(aims(e), ""); p1.watches = nil
end)

check.run("it never rests in the air, dying, holding somebody, or in the middle of another motion; that one waits 5 s at most", function()
	clear(); at(p1, 100); at(p2, -100)
	local e = put(0, 0, "idler")
	local o = F(e).run.boss
	local O = KH2Sora.BossShare.load().BossObj
	local was = O.is_air
	O.is_air = function(b) return b == o or was(b) end
	tick(400); local n = frames(e); tick(5); check.eq(frames(e), n + 5, "in the air"); O.is_air = was
	at(p1, 5); tick(1); at(p1, 100); F(e).ply[1], F(e).hold = p1, { [1] = {} }; tick(400); n = frames(e); tick(5); check.eq(frames(e), n + 5, "holding"); F(e).hold = nil
	clear(); e = put(0, 0) -- (the walker has no idle motion of its own)
	F(e).run.boss.motion.slot = 7
	tick(200); n = frames(e); tick(5); check.eq(frames(e), n + 5, "not idle"); tick(200); n = frames(e); tick(5); check.eq(frames(e), n)
	clear(); e = put(0, 0, "idler"); F(e).run.boss.act_th = {} -- (an act that waits in the idle motion)
	tick(200); n = frames(e); tick(5); check.eq(frames(e), n + 5, "in an act")
	clear(); e = put(0, 0, "idler"); tick(30)
	KH2Sora.MobHurt(e, shot(nil, 5000)); tick(200); check.eq(e.removed, true, "beaten while it rested: its end runs")
end)

check.run("at rest it stands still for the engine and for every client, and goes on where it was", function()
	clear(); at(p1, 100); at(p2, -100)
	local e = put(0, 0, "idler"); tick(10)
	local x, pn = e.pos.x, e:GetPN()
	local pos = {}
	for i = 1, 20 do now = now + 1 / 144; _G.FrameTime = function() return 1 / 144 end; hooks["Think/kh2sora_mob"](); pos[e.pos.x] = true end
	_G.FrameTime = function() return 1 / 60 end
	check.eq(e:GetPN(), pn); check.eq(next(pos), x); check.eq(next(pos, x), nil)
	at(p1, 10); tick(1); check.eq(e:GetPN(), pn + 1); check.near(e:GetPT() + e:GetPN() * math.max(1, (e:GetPStep() or 0) % 8) / 60, now, 0.02, "with the time of now")
	local BD = require("kh2sora.core.bossdraw")
	local m, rec = F(e).run.boss.motion, F(e).drawrec
	check.near(BD.frame(F(e).run.boss.def, rec, now), m.t, 1.5, "its motion goes on at the frame it rested in")
end)

check.run("hit from far away it wakes, knows who did it for 10 s, then rests again; a shot of nobody wakes it as well", function()
	clear(); at(p1, 60); at(p2, -100)
	local e = put(0, 0, "idler"); tick(30)
	local n = frames(e)
	KH2Sora.BossTakeHit(e, p1, { power = 100, react = 0 }, 0, 1, nil, 0, 5)
	tick(1); check.eq(frames(e), n + 1); check.eq(aims(e), "1")
	tick(500); check.eq(aims(e), "1", "8 s later")
	tick(150); check.eq(aims(e), ""); n = frames(e); tick(10); check.eq(frames(e), n)
	KH2Sora.MobHurt(e, shot(nil, 5)); tick(1); check.eq(frames(e), n + 1); check.eq(aims(e), "")
	p1.hidden = true; KH2Sora.MobHurt(e, shot(p1, 5)); tick(700); n = frames(e); tick(10); check.eq(frames(e), n, "who is hidden from NPCs keeps it awake no longer"); p1.hidden = nil
end)

check.run("sent away while it rests, it fades and goes; one that comes while the others run changes nothing for them", function()
	clear(); at(p1, 100); at(p2, -100)
	local e = put(0, 0, "idler"); tick(10); check.eq(F(e).rest, true)
	KH2Sora.MobRemove(e, "leave"); tick(40); check.eq(e.removed, true)
	at(p1, 0); at(p2, 0, 1)
	local a, b = put(35 * M, 0, "idler"), put(38 * M, 0, "idler")
	tick(30)
	local frame, new = KH2Sora.BossShare.load().MobRun.frame, nil
	KH2Sora.BossShare.load().MobRun.frame = function(m) if not new then new = put(39 * M, 0, "idler") end return frame(m) end
	for i = 1, 40 do new = nil; tick(1); KH2Sora.MobRemove(new, "now"); check.eq(F(a).send.step, 1, "tick " .. i) end
	KH2Sora.BossShare.load().MobRun.frame = frame
end)

check.run("a shout wakes who rests within its reach", function()
	clear(); at(p1, 100); at(p2, -100)
	local e = put(0, 0, "idler"); tick(10)
	local T, n = KH2Sora.BossShare.load().MobTalk, frames(e)
	local due, was = T.due, KH2Sora.BossShare.load().MobRun.frame
	local other = put(1 * M, 0)
	KH2Sora.BossShare.load().MobRun.frame = function(m) local evs = was(m); if m == KH2Sora.MobOf(other) then evs[#evs + 1] = { "shout", "x", 0 } end return evs end
	T.due = function(q) for i = #q, 1, -1 do q[i] = nil end return { { KH2Sora.MobOf(e), "x", 0 } } end
	tick(2); KH2Sora.BossShare.load().MobRun.frame, T.due = was, due
	check.eq(frames(e) > n, true); check.eq(count("MOB ERROR"), 0)
end)

check.run("another area of Twilight Town is as far as the moon: it rests", function()
	clear(); at(p1, 5); at(p2, -5)
	local e = put(0, 0, "idler")
	KH2Sora.TownWorld, KH2Sora.TownApart = {}, function() return true end
	tick(10); local n = frames(e); tick(10); check.eq(frames(e), n)
	KH2Sora.TownApart = function(p) return p == p2 end
	tick(1); check.eq(frames(e), n + 1); check.eq(aims(e), "1")
	KH2Sora.TownWorld, KH2Sora.TownApart = nil, nil
end)

check.run("one that flies for good rests in the air too, and goes on from there; not while it is thrown; one of the others never in the air", function()
	idler("bat", nil, nil, { fly = true, wall = { 75, 115 } })
	local O = KH2Sora.BossShare.load().BossObj
	for _, c in ipairs({ { "bat", true }, { "idler", false } }) do
		clear(); at(p1, 5); at(p2, -5)
		local e = put(0, 0, c[1])
		local b = F(e).run.boss
		check.eq(F(e).run.world.fly, c[2] or nil, "its world knows it")
		b.pos.y = -200; O.fly(b, 0, 0, 0, 0, 0)
		tick(10); at(p1, 100); at(p2, -100); tick(20)
		local n = frames(e); tick(10)
		check.eq(frames(e) == n, c[2], c[1]); check.near(b.pos.y, -200, 1e-6)
		if c[2] then
			at(p1, 5); tick(2); check.eq(frames(e) > n, true, "awake"); check.eq(b.flying ~= nil, true)
			b.flying.stop = 0; b.vel = { 1, 0 }
			at(p1, 100); tick(20); n = frames(e); tick(10); check.eq(frames(e) > n, true, "thrown")
		end
	end
end)

check.run("the kill feed names the kind; everything else as before", function()
	clear()
	local e = put(0, 0, "idler")
	check.eq(gm:GetDeathNoticeEntityName(e), "Idler"); check.eq(gm:GetDeathNoticeEntityName("#x"), "#x"); check.eq(gm:GetDeathNoticeEntityName({ class = "npc_zombie" }), "#npc_zombie")
	local was = gm.GetDeathNoticeEntityName
	put(0, 0, "idler"); check.eq(gm.GetDeathNoticeEntityName, was, "put round it once")
end)

-- what sv_mob.lua itself leaves behind, KB for an enemy and tick: the cores and sv_boss.lua's senders answer without a table here
local function own(kind, away)
	clear(); at(p1, away); at(p2, away, 1)
	for i = 1, 20 do put(i * 10, 0, kind) end
	tick(20)
	local L = KH2Sora.BossShare.load()
	local none, place, entry, was = {}, { 0, 0, 0, 0 }, {}, {}
	local function fake(t, k, f) was[#was + 1] = { t, k, t[k] }; t[k] = f end
	local S = KH2Sora.BossShare
	for _, k in ipairs({ "frame", "hits", "strikes" }) do fake(L.MobRun, k, function() return none end) end
	fake(L.MobRun, "state", function() return "on" end); fake(L.MobRun, "hp", function() return 1000, 1000 end)
	fake(L.BossDraw, "now", function() end); fake(L.BossDraw, "anchor", function() end); fake(L.BossRun, "end_frame", function() end)
	for _, k in ipairs({ "sendEvents", "sendFade", "flushEvents" }) do fake(S, k, function() end) end
	fake(S, "placeOf", function() return place end); fake(S, "sendPlace", function() return false, false, entry end)
	jit.off(); jit.flush()
	local kb = garbage(function() tick(1) end, 60) / 20
	jit.on()
	for i = #was, 1, -1 do was[i][1][was[i][2]] = was[i][3] end
	check.eq(count("MOB ERROR"), 0, table.concat(logs, " | "))
	return kb
end
check.run("a tick of twenty leaves next to nothing of sv_mob.lua's own behind", function()
	local kb = own("test", 5); check.eq(kb < 0.1, true, kb .. " KB each, awake")
	kb = own("idler", 100); check.eq(kb < 0.05, true, kb .. " KB each, at rest")
end)

check.run("who hears an enemy: the list is made anew, not grown", function()
	clear(); at(p1, 5); at(p2, 100)
	local e = put(0, 0, "idler")
	check.eq(#KH2Sora.MobHears(e), 1); at(p2, 5); check.eq(#KH2Sora.MobHears(e), 2)
	local f = put(9000 * M, 0, "idler"); check.eq(#KH2Sora.MobHears(f), 0); check.eq(#KH2Sora.MobHears(e), 2)
end)
