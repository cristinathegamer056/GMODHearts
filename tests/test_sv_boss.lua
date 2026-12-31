-- sv_boss.lua + entities/kh2sora_boss.lua (plan 2 Task 7) under small GMod stubs: the switch, one fight per server at
-- the glue (Review Focus 5), the fight's frames through the entity's Think, hits both ways, the ends. No GMod here: the
-- live run (tests/live/boss_base.live) checks the real engine.
-- Stubs: tests/lib/svboss_stub.lua. More of the same: tests/test_sv_boss_axel.lua (what came with Data Axel).
setfenv(1, require("lib.svboss_stub"))

check.run("no boss in this build: nothing to read before a spawn, asked again later (sh_bosswarm.lua)", function()
	check.eq(KH2Sora.BossWarmSteps(), nil)
end)

check.run("switch 0: one BOSS off line at load, a spawn is refused in plain words, nothing loads", function()
	check.eq(#logs, 1); check.eq(logs[1], "BOSS off")
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	check.eq(chat[#chat], "1: Bosses are switched off on this server.")
	check.eq(has("^BOSS refused off by=1") ~= nil, true)
	check.eq(#made, 0)
end)

check.run("the test boss: registered by the debug command, listed for the spawn menu", function()
	cv.kh2sora_feature_bosses = "1"
	cmds.kh2sora_dbg_boss_testscript(p1)
	check.eq(g2.kh2sora_boss_list, "test=Test boss")
end)

check.run("fix 1: load() failing after the claim: one BOSS ERROR, the slot is released, the half load is dropped", function()
	logs = {}
	local real = _G.include
	_G.include = function(p) if p == "kh2sora/core/bossrun.lua" then error("broken bossrun") end; return real(p) end
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	_G.include = real
	check.eq(count("^BOSS ERROR .*broken bossrun"), 1)
	check.eq(#made, 0, "no boss")
	check.eq(has("^BOSS refused fight") == nil, true)
	-- the next spawn (below) loads everything again and is accepted
end)

local boss
check.run("two players spawn at the same moment: the first gets the fight, the second is refused (Focus 5)", function()
	logs = {}
	-- (this first spawn loads the cores: each runs once. Live it was a frame of 130 ms: include runs a file every time it is named)
	local real, runs = _G.include, {}
	local function counted(p) runs[p] = (runs[p] or 0) + 1 return real(p) end
	_G.include = counted
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	check.eq(_G.include, counted, "the game's own include is back")
	_G.include = real
	check.eq(runs["kh2sora/core/bossrun.lua"], 1)
	for p, n in pairs(runs) do check.eq(n, 1, p) end
	cmds.kh2sora_boss_spawn(p2, nil, { "test", "data" })
	check.eq(#made, 1, "one boss")
	boss = made[1]
	check.eq(chat[#chat], "2: A boss fight is already on. One fight per server: wait until it ends.")
	check.eq(has("^BOSS spawn test story level=49 by=1") ~= nil, true)
	check.eq(has("^BOSS calls missing=0$") ~= nil, true)
	check.eq(has("^BOSS fight fighters=1,2 hp=1650$") ~= nil, true, "1000 x 1.65 for two")
	check.eq(has("^BOSS refused fight by=2") ~= nil, true)
	check.eq(has("^BOSS no soralevel") ~= nil, true, "no build here: the normal numbers")
end)

check.run("D-BOSS-32: the intro camera's start time goes to the fighters only, the same for all", function()
	local t = p1.nw2.kh2sora_introt
	check.eq(t, now - 2, "the spawn's own time (the refused second spawn moved the clock 2 s on)")
	check.eq(p2.nw2.kh2sora_introt, t, "p2 the same server time")
	for _, p in ipairs(players) do
		if p ~= p1 and p ~= p2 then check.eq(p.nw2.kh2sora_introt or 0, 0, "a watcher has none: " .. p.id) end
	end
end)

check.run("D-BOSS-494: where a fighter is for one who runs into him: sh_move.lua PushedAt is asked with his place of the frame; his script and his blows take what it says", function()
	local real, asked, hit = p1.GetPos, 0, 0
	local x, y = p1.pos.x, p1.pos.y
	KH2Sora.PushedAt = function(p, e, at)
		check.eq(e, boss); check.eq(math.abs(at.x - boss.pos.x) < 20 and math.abs(at.y - boss.pos.y) < 20, true)
		asked = asked + 1
		return p == p1 and Vector(x, y, 0) or nil
	end
	local take = p1.TakeDamageInfo
	p1.TakeDamageInfo = function(s, d) hit = hit + 1; check.eq(KH2Sora.BossAtk.to.x, x); check.eq(KH2Sora.BossAtk.from ~= nil, true); return take(s, d) end
	think(boss, 5); check.eq(asked > 0, true)
	p1.TakeDamageInfo, KH2Sora.PushedAt = take, nil
end)

check.run("the entity's Think runs the fight: the boss walks to a fighter, his swing hurts him through the atkp bracket", function()
	local real, reads = p1.GetPos, 0
	p1.GetPos = function(s) reads = reads + 1 return real(s) end
	think(boss, 130)
	p1.GetPos = real
	check.eq(reads <= 130 * 2.1, true, "his place is read once for the script and once for the hits, not at every question: " .. reads)
	local d = math.sqrt(boss.pos.x ^ 2 + boss.pos.y ^ 2)
	check.eq(d > 1, true, "moved off the centre")
	local n = #p1.hurt + #p2.hurt
	check.eq(n, 1, "one swing, one fighter hit")
	local h = p1.hurt[1] or p2.hurt[1]
	check.eq(h.att, boss); check.eq(h.bracket, true); check.eq(h.dmg > 0, true)
	check.eq(KH2Sora.BossAtk, nil, "bracket closed")
	-- what the struck one shows (EXE): told to every client with the hit
	local FxNet = require("kh2sora.core.bossfxnet")
	local function shown()
		local hits = {}
		for _, m in ipairs(sent) do
			if m.name == "kh2sora_boss_fx" then
				local at = 0
				local function nxt() at = at + 1; return m.w[at] end
				local _, recs = FxNet.read({ UInt = nxt, Float = nxt, Bool = nxt })
				check.eq(m.out, true, "to every client")
				for _, r in ipairs(recs) do if r.op == FxNet.OP.hit then hits[#hits + 1] = r end end
			end
		end
		return hits
	end
	local hits = shown()
	check.eq(#hits, 1, "one hit, one record")
	local p, r = p1.hurt[1] and p1 or p2, hits[1]
	check.eq(r.id, 3, "the row's EffectOnHit"); check.eq(r.ent, p:EntIndex())
	check.eq(r.x ^ 2 + r.y ^ 2 <= 16 ^ 2 + 0.01 and r.z >= 0 and r.z <= 72, true, ("on his own round shape: %.1f %.1f %.1f"):format(r.x, r.y, r.z))
	local want = math.deg(math.atan2(p.pos.y - boss.pos.y, p.pos.x - boss.pos.x)) % 360
	check.eq(math.abs((r.yaw * 360 / 256 - want + 180) % 360 - 180) < 3, true, "from him to the struck one")
	check.eq(has("^BOSS atk %d row=1 sub=0 kh2=%d+ gmod=") ~= nil, true)
	check.eq(r.off, false)
	-- his invulnerable frames (a roll): told as such (DATA: only EffectOnHit 2 has an element for it). A Guard, a Reflect: nothing of it (EXE
	-- EXE has the Guard's own spark), also when both are said
	local want_n = 1
	for _, what in ipairs({ "refused", "blocked" }) do
		local real, stops = {}, 0
		for _, q in ipairs({ p1, p2 }) do
			real[q] = q.TakeDamageInfo
			q.TakeDamageInfo = function() stops = stops + 1; KH2Sora.BossAtk[what] = "guard"; KH2Sora.BossAtk.refused = true end
		end
		for _ = 1, 1500 do
			if stops > 0 then break end
			think(boss, 1)
		end
		for q, f in pairs(real) do q.TakeDamageInfo = f end
		check.eq(stops > 0, true, what .. ": he swung"); if what == "refused" then want_n = 1 + stops end
		local all = shown()
		check.eq(#all, want_n, what); check.eq(all[#all].off, true)
	end
end)

check.run("the blow that ends the fight: what it shows is sent before he goes", function()
	local FxNet = require("kh2sora.core.bossfxnet")
	local n, gone, real = #sent, nil, {}
	for _, p in ipairs({ p1, p2 }) do
		real[p] = p.TakeDamageInfo
		p.TakeDamageInfo = function()
			for _, q in ipairs({ p1, p2 }) do q.alive = false; hooks["PlayerDeath/kh2sora_boss"](q) end
		end
	end
	local b, rm = boss, boss.Remove
	b.Remove = function(s) gone = #sent; return rm(s) end
	for _ = 1, 900 do if has("^BOSS lost$") then break end think(b, 1) end
	check.eq(b.removed, false, "D-BOSS-47: he stays"); check.eq(g2.kh2sora_boss_on, "", "lost: the menus are free though he still stands there"); hooks["PlayerSpawn/kh2sora_boss_leave"](p1)
	for p, f in pairs(real) do p.TakeDamageInfo, p.alive = f, true end
	check.eq(b.removed, true); check.eq(has("^BOSS lost$") ~= nil, true)
	local hits = 0
	for i = n + 1, gone do
		local m, at = sent[i], 0
		local function nxt() at = at + 1; return m.w[at] end
		if m.name == "kh2sora_boss_fx" then
			local _, recs = FxNet.read({ UInt = nxt, Float = nxt, Bool = nxt })
			for _, r in ipairs(recs) do if r.op == FxNet.OP.hit then hits = hits + 1 end end
		end
	end
	check.eq(hits >= 1, true, "sent while he was still there")
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	boss = table.remove(made); made[1] = boss
end)

check.run("fighters' hits: only fighters may hit; HP to 0 = won by that fighter, the ring opens, a new fight may start", function()
	local p3 = mkply(3, 5000, 0)
	check.eq(KH2Sora.BossCanHit(p3, boss), false, "not a fighter")
	check.eq(KH2Sora.BossCanHit(p2, boss), true)
	-- Cure's amount in a fight: his level's Magic, as his spells on the boss (sv_magic.lua)
	local function up(fn, name) for i = 1, 60 do local n, v = debug.getupvalue(fn, i) if n == name then return v end end end
	local SL = up(up(KH2Sora.BossMagic, "soraStats"), "M").SoraLevel -- (his own instance)
	check.eq(KH2Sora.BossMagic(p2), nil, "no soralevel: the normal number")
	SL.set({ hp = 20, lv = { [50] = { str = 30, mag = 32, def = 30 }, [99] = { str = 52, mag = 54, def = 53 } } })
	check.eq(KH2Sora.BossMagic(p2), SL.stats(cv.kh2sora_sora_level).mag); check.eq(KH2Sora.BossMagic(p3), nil, "not a fighter")
	do -- whose fight it is goes along: Sephiroth's story fight has the Data level's Sora (BossGen.SORA)
		local i = 1
		while debug.getupvalue(KH2Sora.BossMagic, i) ~= "soraStats" do i = i + 1 end
		local _, real = debug.getupvalue(KH2Sora.BossMagic, i)
		local asked
		debug.setupvalue(KH2Sora.BossMagic, i, function(mode, name) asked = tostring(mode) .. " " .. tostring(name); return real(mode, name) end)
		KH2Sora.BossMagic(p2); check.eq(asked, "story " .. tostring(KH2Sora.BossFighter(p2)))
		debug.setupvalue(KH2Sora.BossMagic, i, real)
	end
	SL.set(nil)
	for _ = 1, 400 do
		if boss.removed then break end
		KH2Sora.BossTakeHit(boss, p2, { power = 50000 }, nil, 0) -- no soralevel: Str 1 over his Def (Damage.kh2 floor), so a big Power
		think(boss, 1)
	end
	check.eq(has("^BOSS won by=2$") ~= nil, true); check.eq(g2.kh2sora_boss_on, "", "won: the menus are free")
	check.eq(p1.nw2.kh2sora_introt, 0, "D-BOSS-32: the end clears the intro's start"); check.eq(p2.nw2.kh2sora_introt, 0)
	check.eq(has("^BOSS ring open$") ~= nil, true)
	-- plan 3 Task 6: finish A: his body stays for the scene (577 GFR), not solid, then goes
	check.eq(boss.removed, false, "the body stays for the finish")
	check.eq(boss.notsolid, true)
	players[3] = nil
	logs = {}
	cmds.kh2sora_boss_spawn(p2, nil, { "test", "data" })
	check.eq(#made, 2, "the ring is open during the finish")
	check.eq(has("^BOSS spawn test data level=99 by=2") ~= nil, true)
	for _ = 1, 600 do
		if boss.removed then break end
		now = now + 1 / 60
		think(boss, 1)
	end
	check.eq(boss.removed, true, "gone when the scene ends")
	check.eq(has("^BOSS finish end$") ~= nil, true)
end)

check.run("out: a fighter's death is final; all out = lost; the switch going off ends a fight", function()
	local b = made[2]
	p1.alive = false
	hooks["PlayerDeath/kh2sora_boss"](p1)
	check.eq(has("^BOSS out 1 dead$") ~= nil, true)
	check.eq(p1.nw2.kh2sora_introt, 0, "D-BOSS-32: out: no intro"); check.eq(p2.nw2.kh2sora_introt > 0, true, "the other keeps his")
	p1.alive = true
	think(b, 1)
	check.eq(b.removed, false, "p2 still in")
	p2.sora = false
	think(b, 1)
	check.eq(has("^BOSS out 2 model$") ~= nil, true)
	check.eq(has("^BOSS lost$") ~= nil, true)
	check.eq(b.removed, true)
	p2.sora = true
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	local c = made[3]
	cv.kh2sora_feature_bosses = "0"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "1", "0")
	check.eq(c.removed, true)
	check.eq(has("^BOSS removed %(switch off%)$") ~= nil, true)
end)

check.run("fix 1: an engine call that errors mid-fight: one BOSS ERROR, the fight ends, a new spawn is accepted", function()
	cv.kh2sora_feature_bosses = "1"
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	local b = made[#made]
	check.eq(b.removed, false); check.eq(g2.kh2sora_boss_on, "1", "every client's menu knows it")
	local real = p1.GetPos
	p1.GetPos = function() error("engine call broke") end
	think(b, 5)
	p1.GetPos = real
	check.eq(count("^BOSS ERROR .*engine call broke"), 1, "once per fight, not per tick")
	check.eq(b.removed, true)
	check.eq(has("^BOSS ring open$") ~= nil, true)
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	check.eq(has("^BOSS spawn test story") ~= nil, true, "the slot is free")
	cmds.kh2sora_dbg_boss_end(p1)
end)

check.run("fix 1: the edge stops the outward run (players' SetVelocity adds: the outward part is taken away, the rest kept)", function()
	logs = {}
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0) -- the earlier fights moved them
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	local b = made[#made]
	local got
	p1.pos = Vector(905, 0, 0)
	p1.GetVelocity = function() return Vector(200, 50, 0) end
	p1.SetVelocity = function(_, v) got = v end
	think(b, 1)
	check.eq(got ~= nil, true, table.concat(logs, " | "))
	check.near(got.x, -200, 1e-6); check.near(got.y, 0, 1e-6)
	p1.GetVelocity = function() return Vector(-100, 0, 0) end; got = nil
	p1.pos = Vector(905, 0, 0)
	think(b, 1)
	check.eq(got, nil, "running back in: untouched")
	p1.GetVelocity = function() return Vector(0, 0, 0) end; p1.SetVelocity = function() end
	p1.pos = Vector(100, 0, 0)
	cmds.kh2sora_dbg_boss_end(p1)
end)

check.run("the map is cleaned up in the middle of a fight: the menus are free again", function()
	cv.kh2sora_feature_bosses = "1"; logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	check.eq(g2.kh2sora_boss_on, "1"); think(made[#made], 5); made[#made]:Remove(); check.eq(g2.kh2sora_boss_on, "")
end)

check.run("nobody to fight inside the ring: refused, the slot is free again", function()
	cv.kh2sora_feature_bosses = "1"
	p1.sora, p2.sora = false, false
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	check.eq(chat[#chat], "1: Nobody can fight the boss here: stand close, as Sora or Roxas, when you spawn him."); check.eq(g2.kh2sora_boss_on, "")
	p1.sora = true
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	check.eq(has("^BOSS fight fighters=1 hp=1000$") ~= nil, true)
end)

check.run("hook guard: an error in the death / disconnect handler is caught: one BOSS ERROR, the fight ends, no throw", function()
	cmds.kh2sora_dbg_boss_end(p1)
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	local b = made[#made]
	check.eq(b.removed, false)
	local real = p1.UserID
	p1.UserID = function() error("userid broke") end
	local ok = pcall(hooks["PlayerDeath/kh2sora_boss"], p1)
	p1.UserID = real
	check.eq(ok, true, "the hook handler itself must not throw")
	check.eq(count("^BOSS ERROR .*userid broke"), 1)
	check.eq(b.removed, true)
	check.eq(has("^BOSS ring open$") ~= nil, true)
end)

check.run("a boss entity made any other way removes itself", function()
	local e = ents.Create("kh2sora_boss")
	e:Spawn()
	check.eq(e.removed, true)
end)

check.run("the boss's events: the net message exists; nothing is sent while the test boss makes none", function()
	check.eq(nets.kh2sora_boss_ev, true)
	local n = 0
	for _, m in ipairs(sent) do if m.name == "kh2sora_boss_ev" then n = n + 1 end end
	check.eq(n, 0)
end)

-- Task 0 item 3 (plan 3): a player's second request within a second is dropped quietly (no chat line, no refusal)
check.run("spawn cooldown: a player's requests within a second are dropped", function()
	cv.kh2sora_feature_bosses = "1"
	cmds.kh2sora_dbg_boss_end(p1)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	p1.sora, p2.sora = true, true
	now = now + 10
	logs = {}
	local nchat = #chat
	rawSpawn(p1, nil, { "test", "story" })
	check.eq(has("^BOSS spawn test story") ~= nil, true)
	rawSpawn(p1, nil, { "test", "story" })
	check.eq(has("^BOSS refused fight") == nil, true, "the second is dropped before the checks")
	check.eq(#chat, nchat, "no chat line")
	now = now + 1
	rawSpawn(p1, nil, { "test", "story" })
	check.eq(has("^BOSS refused fight by=1") ~= nil, true, "a second later it is a request again")
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- Task 0 item 7 (plan 3): a hit's karma is its atkp row's RevengeDamage (builder combatdata.py "revenge", byte 0x2A,
-- EXE) through the live path sv_combat -> KH2Sora.BossTakeHit -> BossRun.hit_boss
check.run("karma: a hit adds its atkp row's revenge", function()
	cv.kh2sora_feature_bosses = "1"
	cmds.kh2sora_dbg_boss_end(p1)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	p1.sora, p2.sora = true, true
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	local b = made[#made]
	check.eq(b.removed, false)
	KH2Sora.BossTakeHit(b, p1, { power = 10, revenge = 7, react = 4 }, nil, 0)
	check.eq(has("^BOSS hit by=1 .* karma=7%.0$") ~= nil, true, table.concat(logs, " | "))
	KH2Sora.BossTakeHit(b, p1, { power = 10 }, nil, 0)
	check.eq(has("^BOSS hit by=1 .* karma=7%.0$") ~= nil, true, "a row without revenge adds nothing")
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- D-BOSS-60: the row's own Flags (gen/combat.lua, gen/magic.lua ..: atkp Flags, bit 0x20) reach BossRun.hit_boss, also through Berserk
-- Charge's view of the row; the finish scene starts with the finisher only
check.run("D-BOSS-60: a row without Flags 0x20 leaves him 1 HP on the bar, whoever swings; one with it wins", function()
	cv.kh2sora_feature_bosses = "1"
	cmds.kh2sora_dbg_boss_end(p1)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	p1.sora, p2.sora = true, true
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	local b = made[#made]
	local swing, fin = { power = 50000, react = 3, flags = 0 }, { power = 100, react = 7, flags = 32 }
	for i = 1, 40 do KH2Sora.BossTakeHit(b, i % 2 == 0 and p1 or p2, i % 3 == 0 and setmetatable({ str_add = 2 }, { __index = swing }) or swing, nil, 0) end
	KH2Sora.BossTakeHit(b, p1, { power = 50000, flags = 1 }, nil, 0) -- (a bullet of Wisdom's)
	now = now + 1 / 60; b:Think()
	check.eq(b.nw.BossHp, 1, "the last sliver"); check.eq(b.removed, false)
	check.eq(has("^BOSS hit by=1 .* hp=1 .*only a finisher") ~= nil, true, table.concat(logs, " | "):sub(-600))
	check.eq(has("^BOSS won"), nil)
	local function hints() local n = 0; for _, m in ipairs(sent) do if m.name == "kh2sora_boss_hint" then n = n + 1; check.eq(m.u[1], 2) end end return n end
	check.eq(hints(), 0, "nobody is stuck yet")
	now = now + 10.1; KH2Sora.BossTakeHit(b, p1, swing, nil, 0); check.eq(hints(), 2, "to both fighters"); KH2Sora.BossTakeHit(b, p1, swing, nil, 0); check.eq(hints(), 2, "once")
	KH2Sora.BossTakeHit(b, p2, setmetatable({ str_add = 2 }, { __index = fin }), nil, 0)
	now = now + 1 / 60; b:Think()
	check.eq(has("^BOSS won by=2") ~= nil, true, table.concat(logs, " | "):sub(-600))
	check.eq(has("^BOSS finish by") ~= nil, true, "the scene: " .. table.concat(logs, " | "):sub(-300)); check.eq(b.removed, false, "his body stays for it")
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- plan 3 Task 3: a boss from the build's gen table (registered when the switch goes on), and his drawn motion on the
-- entity ALWAYS (carry 1: not only with kh2sora_debug_boss 1), a record per motion change, not per tick
check.run("the build's boss is registered and his motion record reaches the entity with debug 0", function()
	cmds.kh2sora_dbg_boss_end(p1)
	local A = require("lib.bdxasm")
	local bytes = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 3 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" }, -- sysobj_motion_start(h, 3, 0)
		"main", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	local hp = {}
	for i = 1, 32 do hp[i] = 0 end
	hp[1] = 1000
	local lv = {}
	for l = 1, 99 do lv[l] = { 100, 30, 10, 0, 0, 0 } end
	local gen = { v = 1, name = "roxas", obj = "X", ai = bytes, motions = { [3] = { len = 200, loop_top = 0 } }, -- longer than the 120 frames below: no loop seam
		motion_sets = {}, missing_slots = {}, lv = lv,
		sheets = { story = { id = 1, level = 0, hp = hp, w44 = 0, w46 = 0, elem = { 100, 100, 100, 100, 100, 100, 100 } } },
		fx = { el = {} }, -- plan 5 Task 1: every gen has an element table (none of them used here)
		scaleparts = { models = { "boss/roxas", "boss/roxas_2" } } }
	local realInc = _G.include
	_G.file = { Exists = function(rel, where) return rel == "kh2sora/gen/boss_roxas.lua" and where == "LUA" end }
	_G.include = function(p) if p == "kh2sora/gen/boss_roxas.lua" then return gen end; return realInc(p) end
	logs = {}
	cv.kh2sora_feature_bosses = "1"
	cv.kh2sora_debug_boss = "0"
	cbs.kh2sora_feature_bosses(nil, "0", "1")
	check.eq(has("^BOSS registered roxas") ~= nil, true, table.concat(logs, " | "))
	check.eq(g2.kh2sora_boss_list:find("roxas=Roxas", 1, true) ~= nil, true)
	local said = 0
	for _, l in ipairs(logs) do if l:find("^BOSS roxas no body balls in this build .*hit on a hull") then said = said + 1 end end
	check.eq(said, 1, "a build made before them says so, once")
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	cmds.kh2sora_boss_spawn(p1, nil, { "roxas", "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	check.eq(b.model, "models/kh2sora/boss/roxas.mdl")
	check.eq(b.nw.BossName, "roxas")
	for _ = 1, 120 do now = now + 1 / 60; b:Think() end -- server time runs with the ticks (FrameTime 1/60)
	check.eq(b.nw.MSlot, 3); check.eq(b.nw.MSet, 1); check.eq(b.nw.MSpeed, 1)
	check.eq(b.nw.MBlend, 0, "plan 4 Task 3: the record's blend goes out with it (a cut here)")
	check.eq(b.nw.MHide, 0, "and whether his Keyblades are hidden (D-BOSS-56)")
	check.eq(b.sets.MSlot, 1, "one record for the motion start (fix round 1: KH2's 0 -> 2 step needs no second), not per tick")
	check.eq(has("^BOSS motion") == nil, true, "the debug line only with debug")
	-- the look tool (debug tools): the drawn record held at a slot / frame, then the script's again
	cmds.kh2sora_dbg_boss_pose(p1, nil, { "201", "1", "181" })
	for _ = 1, 3 do now = now + 1 / 60; b:Think() end
	check.eq(b.nw.MSlot, 201); check.eq(b.nw.MF0, 181); check.eq(b.nw.MSpeed, 0)
	local n = b.sets.MSlot
	for _ = 1, 30 do now = now + 1 / 60; b:Think() end
	check.eq(b.sets.MSlot, n, "held: sent once")
	cmds.kh2sora_dbg_boss_pose(p1, nil, { "off" })
	for _ = 1, 3 do now = now + 1 / 60; b:Think() end
	check.eq(b.nw.MSlot, 3, "the script's motion again")
	_G.include = realInc
	_G.file = nil
	cv.kh2sora_debug_boss = "1"
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- plan 3 Task 5: reaction commands and the bar through the glue, 3 fighters. The script (as tests/test_bosscmd.lua's):
-- captures the fighter rule 7 picks into its slot 253 and overrides his menu (104, 104, 672, 104) while that capture
-- motion's range 4 is on; trigger 11 = REACTION_CALLBACK: an attack the fighter owns strikes the boss (row 1839)
check.run("Task 5: only the captured fighter gets The End; his press hits the boss; NW2 / HP vars; out clears", function()
	local A = require("lib.bdxasm")
	local bytes = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main",
		{ "push.d.wp", 8 }, { "bnez", "have" },
		{ "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		"have",
		{ "push.d.wp", 8 }, { "syscall", 1, 101 }, { "beqz", "wait" },
		{ "push.d.wp", 8 }, { "push", 4 }, { "syscall", 1, 150 }, { "beqz", "wait" },
		{ "push", 104 }, { "push", 104 }, { "push", 672 }, { "push", 104 }, { "push.wp", 0 }, { "syscall", 1, 237 },
		"wait", { "halt" }, { "b", "main" },
		"react",
		{ "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 },
		{ "push.d.sp", 8 }, { "push", 1839 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 28 },
		{ "push.d.wp", 28 }, { "push.wp", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 2, 17 },
		{ "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [11] = "react" }, work = 64 })
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label, def.bdx = "rc", "RC test", bytes
	def.captures = { [253] = { len = 600, loop_top = 600, rg = { { 4, 30, 400, { 7 } }, { 19, 30, 400, {} } } } }
	def.tables.atkp[1839] = { power = 50000, react = 0, revenge = 0 }
	cv.kh2sora_feature_bosses = "1"
	KH2Sora.BossRegister("rc", def)
	local p3 = mkply(3, 0, 150)
	p1.pos, p2.pos, p1.alive, p2.alive, p1.sora, p2.sora = Vector(100, 0, 0), Vector(-100, 0, 0), true, true, true, true
	sent = {}
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "rc", "data" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	for _, p in ipairs({ p1, p2, p3 }) do check.eq(p.nw2.kh2sora_boss, b, "fighter " .. p.id .. ": NW2 boss") end
	local function offersTo()
		local t = {}
		for _, m in ipairs(sent) do
			if m.name == "kh2sora_boss_offer" then t[#t + 1] = m.to.id .. "=" .. table.concat(m.u, ",") end
		end
		return t
	end
	local got
	for _ = 1, 120 do
		now = now + 1 / 60; b:Think()
		local t = offersTo()
		if #t > 0 then got = t; break end
	end
	check.eq(got and #got, 1, "one fighter gets it: " .. table.concat(got or {}, " "))
	local who = tonumber(got[1]:match("^(%d+)="))
	check.eq(got[1], who .. "=0,104,104,672,104")
	check.eq(b.nw.BossHp > 0 and b.nw.BossHp == b.nw.BossHpMax, true, "the bar's numbers")
	local other = who == 1 and p2 or p1
	inmsg = { 672, 3 }; recv.kh2sora_boss_cmd(nil, other)
	check.eq(has("^BOSS press refused " .. other.id .. " cmd=672 slot=3 why=none") ~= nil, true, "not his")
	local hp0 = b.nw.BossHp
	for _ = 1, 380 do now = now + 1 / 60; b:Think() end
	Player(who).ping = 120
	inmsg = { 672, 3 }; recv.kh2sora_boss_cmd(nil, Player(who))
	check.eq(has("^BOSS rc " .. who .. " cmd=672 slot=3") ~= nil, true, table.concat(logs, " | "))
	now = now + 1 / 60; b:Think()
	check.eq(has("^BOSS rc hit by=" .. who .. " row=1839") ~= nil, true)
	check.eq(b.removed or b.nw.BossHp < hp0, true, "The End's strike took his HP (power 50000: he may be down)")
	if not b.removed then
		cmds.kh2sora_dbg_boss_end(p1)
	end
	for _, p in ipairs({ p1, p2, p3 }) do check.eq(p.nw2.kh2sora_boss, NULL, "fight over: watcher " .. p.id) end
	-- out clears one fighter at once
	cmds.kh2sora_boss_spawn(p1, nil, { "rc", "data" })
	local c = made[#made]
	check.eq(p3.nw2.kh2sora_boss, c)
	p3.alive = false; hooks["PlayerDeath/kh2sora_boss"](p3)
	check.eq(p3.nw2.kh2sora_boss, NULL, "out: a watcher")
	check.eq(p1.nw2.kh2sora_boss, c, "the others still fight")
	-- whoever is offered something hears that it is gone: as he goes out, and as the fight ends (an enemy beside him would keep the boss's command in the slot, cl_bosshud.lua)
	for _, how in ipairs({ "out", "end" }) do
		p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
		if how == "end" then now = now + 2; cmds.kh2sora_boss_spawn(p1, nil, { "rc", "data" }); c = made[#made] end
		sent, got = {}, nil
		for _ = 1, 700 do now = now + 1 / 60; c:Think(); got = offersTo()[1]; if got then break end end
		check.eq(got ~= nil and not got:find("=0,0,0,0,0", 1, true), true, how)
		local id = tonumber(got:match("^(%d+)=")); sent = {}
		if how == "out" then Player(id).alive = false; hooks["PlayerDeath/kh2sora_boss"](Player(id)) else cmds.kh2sora_dbg_boss_end(p1) end
		check.eq(table.concat(offersTo(), " "), id .. "=0,0,0,0,0", how .. ": once, to him alone")
		if how == "out" then sent = {}; cmds.kh2sora_dbg_boss_end(p1); check.eq(#offersTo(), 0, "nobody else had anything") end
	end
	p1.alive, p2.alive = true, true
	for i, p in ipairs(players) do if p == p3 then table.remove(players, i) break end end
end)

-- plan 4 Task 7: the captured fighter is held (NW2 kh2sora_cap / _capseq / _caplen / _capt) while his proxy plays the
-- capture, only him; let go on every exit: out (death), the fight's end (dbg end = switch off / won / lost / left all
-- go through finish), an error mid-fight. 3 fighters (the "rc" boss of the test above: 253, 600 GFR)
check.run("plan 4 Task 7: only the captured fighter is held; released on out, on the fight's end and on an error", function()
	local p3 = Player(3) or mkply(3, 0, 150)
	p1.pos, p2.pos, p3.pos = Vector(100, 0, 0), Vector(-100, 0, 0), Vector(0, 150, 0)
	for _, p in ipairs({ p1, p2, p3 }) do p.alive, p.sora = true, true end
	local function heldIds()
		local t = {}
		for _, p in ipairs({ p1, p2, p3 }) do if (p.nw2.kh2sora_cap or 0) > 0 then t[#t + 1] = p.id end end
		return t
	end
	for _, how in ipairs({ "out", "end", "error" }) do
		logs = {}
		now = now + 2
		cmds.kh2sora_boss_spawn(p1, nil, { "rc", "data" })
		local b = made[#made]
		check.eq(b.removed, false, how .. ": " .. table.concat(logs, " | "))
		local ft0 = _G.FrameTime
		_G.FrameTime = function() return 1.5 / 60 end -- one frame, half a frame left over
		now = now + 1.5 / 60; b:Think()
		_G.FrameTime = ft0
		local h = heldIds()
		check.eq(#h, 1, how .. ": one fighter held: " .. table.concat(h, ","))
		local p = Player(h[1])
		check.eq(p.nw2.kh2sora_cap, 253, how .. ": in slot 253")
		check.eq(p.nw2.kh2sora_capseq, "rc_cap253", how .. ": the sequence")
		check.near((p.nw2.kh2sora_capt - now) * 60 % 1, 0.5, 1e-3, how .. ": of the same moment as his pose (its KH2 frame's stamp, not the tick's)")
		check.eq(p.nw2.kh2sora_caplen, 600, how .. ": its length")
		check.eq(p.nw2.kh2sora_capt <= now + 1 / 60 + 1e-6 and p.nw2.kh2sora_capt > now - 0.2, true, how .. ": frame 0's server time")
		check.eq(has("^BOSS hold " .. p.id .. " slot=253 n=1 seq=rc_cap253") ~= nil, true, how .. ": the log line")
		for _ = 1, 5 do now = now + 1 / 60; b:Think() end
		check.eq(count("^BOSS hold " .. p.id .. " slot="), 1, how .. ": told once, not per tick")
		-- fix round 1 (M1): sh_move.lua's server side asks whether a live fight still holds him
		check.eq(KH2Sora.BossHolding(p), true, how .. ": the fight holds him")
		for _, q in ipairs({ p1, p2, p3 }) do
			if q ~= p then check.eq(KH2Sora.BossHolding(q), false, how .. ": not the others") end
		end
		if how == "out" then
			p.alive = false; hooks["PlayerDeath/kh2sora_boss"](p)
			check.eq(p.nw2.kh2sora_cap, 0, "out: let go at once")
			check.eq(p.nw2.kh2sora_capseq, "", "out: no sequence")
			p.alive = true
			cmds.kh2sora_dbg_boss_end(p1)
		elseif how == "end" then
			cmds.kh2sora_dbg_boss_end(p1)
			check.eq(p.nw2.kh2sora_cap, 0, "the fight's end lets him go")
		else
			local real = p1.GetPos
			p1.GetPos = function() error("engine call broke") end
			now = now + 1 / 60; b:Think()
			p1.GetPos = real
			check.eq(b.removed, true, "error: the fight ended")
			check.eq(p.nw2.kh2sora_cap, 0, "error: let go")
		end
		check.eq(has("^BOSS hold " .. p.id .. " free") ~= nil, true, how .. ": the free line")
		check.eq(#heldIds(), 0, how .. ": nobody held")
		check.eq(KH2Sora.BossHolding(p), false, how .. ": no fight holds him")
	end
	-- M1: a hold left on a player with no fight (sv_boss.lua refreshed mid-hold) is cleared when he spawns
	logs = {}
	p2.nw2.kh2sora_cap, p2.nw2.kh2sora_capseq = 253, "rc_cap253"
	hooks["PlayerSpawn/kh2sora_boss_hold"](p2)
	check.eq(p2.nw2.kh2sora_cap, 0, "spawn: let go"); check.eq(p2.nw2.kh2sora_capseq, "", "spawn: no sequence")
	check.eq(has("^BOSS hold " .. p2.id .. " free why=spawn") ~= nil, true, "spawn: said")
	logs = {}
	hooks["PlayerSpawn/kh2sora_boss_hold"](p2)
	check.eq(#logs, 0, "a spawn with no hold says nothing")
	for i, q in ipairs(players) do if q == p3 then table.remove(players, i) break end end
end)

check.run("plan 4 Task 7b: only the held one moves (3 fighters): to the script's place and facing; out of the boss on release", function()
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	KH2Sora.BossRegister("pl", t7b_def(A, BossTest))
	local p3 = Player(3) or mkply(3, 0, 150)
	p1.pos, p2.pos, p3.pos = Vector(100, 0, 0), Vector(-100, 0, 0), Vector(0, 150, 0)
	for _, p in ipairs({ p1, p2, p3 }) do p.alive, p.sora, p.yaw, p.eye = true, true, 10, nil end
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "pl", "data" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	local centre = Vector(b.pos.x, b.pos.y, b.pos.z) -- boss space (0, 0, 0) = the ring's centre (his spawn)
	local before = {}
	for _, p in ipairs({ p1, p2, p3 }) do before[p.id] = Vector(p.pos.x, p.pos.y, p.pos.z) end
	now = now + 1 / 60; b:Think()
	local held
	for _, p in ipairs({ p1, p2, p3 }) do if (p.nw2.kh2sora_cap or 0) > 0 then held = p end end
	check.eq(held ~= nil, true, "one held")
	check.near(held.pos.x, centre.x, 0.01, "moved to the script's place (x)")
	check.near(held.pos.y, centre.y, 0.01, "moved to the script's place (y)")
	check.near(held.pos.z, centre.z, 0.01, "on the floor there")
	check.near(math.abs(held.yaw), 180, 1e-6, "his facing = the script's dir (0, 0, -1): GMod yaw 180 (or -180)")
	check.eq(held.eye, nil, "fix round 1 (minor 5): no SetEyeAngles (cl_camera's CreateMove owns the eye; the body is Yaw)")
	for _, p in ipairs({ p1, p2, p3 }) do
		if p ~= held then
			check.near(p.pos.x, before[p.id].x, 1e-9, "fighter " .. p.id .. " not moved")
			check.near(p.pos.y, before[p.id].y, 1e-9, "fighter " .. p.id .. " not moved")
			check.eq(p.yaw, 10, "fighter " .. p.id .. " not turned")
		end
	end
	check.eq(has("^BOSS place " .. held.id .. " ") ~= nil, true, "a place line: " .. table.concat(logs, " | "))
	-- the clients hold him back until they draw the boss there: when it began, and where he stands
	check.near(held.nw2.kh2sora_capon, held.nw2.kh2sora_capwo, 1e-9, "the KH2 frame of the capture = of the whiteout")
	local at = held.nw2.kh2sora_capat
	check.near(at.x, held.pos.x, 1e-9); check.near(at.y, held.pos.y, 1e-9); check.near(at.z, held.pos.z, 1e-9)
	-- the camera the script starts on him (bossodd work): its name, KH2 frame, and where he stands as it begins, all in one value
	local function cam() return require("kh2sora.core.bosscmd").cam_read(held.nw2.kh2sora_cam) end
	local c = cam()
	check.eq(c.name, "80"); check.near(c.t, held.nw2.kh2sora_capon, 1e-5); check.eq(c.cancel, 0)
	check.near(c.x, held.pos.x, 1e-3); check.near(c.y, held.pos.y, 1e-3); check.near(c.z, held.pos.z, 1e-3)
	check.near(c.yaw, held.yaw, 1e-3)
	for _, p in ipairs({ p1, p2, p3 }) do if p ~= held then check.eq(p.nw2.kh2sora_cam, nil, "fighter " .. p.id .. ": no camera") end end
	-- his screen: the whiteout of that frame, then the whitein (the white pair on him only)
	check.eq(held.nw2.kh2sora_capwo ~= nil and held.nw2.kh2sora_capwo > 0, true, "the whiteout's time on him")
	check.eq(held.nw2.kh2sora_capwon, 4, "its frames")
	for _ = 1, 3 do -- a tick may run no KH2 frame
		if (held.nw2.kh2sora_capwi or 0) > 0 then break end
		now = now + 1 / 60; b:Think()
	end
	check.eq((held.nw2.kh2sora_capwi or 0) >= held.nw2.kh2sora_capwo, true, "the whitein (here the same frame: the spawn ran the whiteout)")
	check.eq(held.nw2.kh2sora_capwin, 2, "its frames")
	for _, p in ipairs({ p1, p2, p3 }) do
		if p ~= held then check.eq(p.nw2.kh2sora_capwo or 0, 0, "fighter " .. p.id .. ": no white") end
	end
	-- the boss sits on him (attach): his entity at the same spot
	check.near(b.pos.x, centre.x, 0.01, "the boss is on the held fighter")
	-- fix round 1 (review important 2): another fighter walks onto the centre while he is held (overlap allowed then)
	local other = held == p1 and p2 or p1
	other.pos = Vector(centre.x + 10, centre.y, 0)
	-- release (the 30-GFR capture ends): on the floor, out of the boss's body (player hull 16 + boss hull 16)
	local on = held.nw2.kh2sora_capon
	local line, floors, heads = _G.util.TraceHull, 0, 0
	b.IsPlayer, b.IsNPC, b.IsNextBot = function() return false end, function() return false end, function() return false end
	_G.util.TraceHull = function(t)
		if type(t.filter) == "function" then floors = floors + 1; if t.filter(b) then heads = heads + 1 end end
		return line(t)
	end
	for _ = 1, 40 do now = now + 1 / 60; b:Think() end
	_G.util.TraceHull = line
	check.eq(floors > 0, true); check.eq(heads, 0, "the boss's box is no floor to put him on")
	check.eq(held.nw2.kh2sora_cap, 0, "let go")
	local x = cam()
	check.eq(x.name, "80"); check.eq(x.t, c.t, "the same camera"); check.eq(x.x, c.x)
	check.eq(x.cancel > c.t and x.cancel < c.t + 0.2, true, "the script's cancel, on its KH2 frame: " .. x.cancel - c.t); check.eq(x.ease, true)
	check.near((held.nw2.kh2sora_capon - on) * 60, 30, 1.5, "and when, on the boss's clock")
	local dx, dy = held.pos.x - b.pos.x, held.pos.y - b.pos.y
	check.eq(math.sqrt(dx * dx + dy * dy) >= 32, true, "not inside the boss: " .. math.sqrt(dx * dx + dy * dy))
	check.near(held.pos.z, 0, 1e-6, "on the floor")
	local ox, oy = held.pos.x - other.pos.x, held.pos.y - other.pos.y
	check.eq(math.sqrt(ox * ox + oy * oy) >= 32, true, "not inside the other fighter: " .. math.sqrt(ox * ox + oy * oy))
	check.eq(has("^BOSS release " .. held.id .. " ") ~= nil, true, "a release line")
	check.eq(held.nw2.kh2sora_capcam, "", "the camera name cleared on release")
	cmds.kh2sora_dbg_boss_end(p1)
	check.eq(held.nw2.kh2sora_capwo, 0, "the fight's end clears the white")
	for i, q in ipairs(players) do if q == p3 then table.remove(players, i) break end end
end)

-- Data Axel plan Task 9b: KH2 leaves him where the capture motion's root has taken him: 2.8 m from Axel after Clear Light (DATA mset 255)
check.run("the end of a hold with a root: at its end place, not beside the boss; a high one: he falls from there; a wall stops him", function()
	local A, BossTest, u = require("lib.bdxasm"), require("kh2sora.core.bosstest"), require("kh2sora.core.units").khcm_to_u
	for _, c in ipairs({ { 0, 0 }, { 200, 0 }, { 0, 60 } }) do
		local up, wall = c[1], c[2]
		local def = t7b_def(A, BossTest)
		local r = { x = {}, y = {}, z = {}, yaw = {} }
		for g = 0, 30 do r.x[g], r.y[g], r.z[g], r.yaw[g] = 0, up * g / 30, -280 * g / 30, 0 end
		def.captures[253].root = r
		KH2Sora.BossRegister("pl", def)
		p1.pos, p2.pos = Vector(100, 0, 0), Vector(-400, 300, 0)
		for _, p in ipairs({ p1, p2 }) do p.alive, p.sora, p.yaw = true, true, 10 end
		logs = {}; now = now + 2
		cmds.kh2sora_boss_spawn(p1, nil, { "pl", "data" })
		local b = made[#made]
		now = now + 1 / 60; b:Think()
		check.eq((p1.nw2.kh2sora_cap or 0) > 0, true, "held")
		local at, tr = Vector(p1.pos.x, p1.pos.y, p1.pos.z), _G.util.TraceHull
		if wall > 0 then
			_G.util.TraceHull = function(t)
				local o = tr(t)
				if t.start.x <= at.x + wall and t.endpos.x > at.x + wall then return { Hit = true, HitPos = Vector(at.x + wall, t.endpos.y, t.endpos.z), Fraction = 0.5, HitNormal = Vector(-1, 0, 0) } end
				return o
			end
		end
		for _ = 1, 40 do now = now + 1 / 60; b:Think() end
		_G.util.TraceHull = tr
		check.eq(p1.nw2.kh2sora_cap, 0, "let go")
		-- he looks along -x (the script's 0, 0, -1): back is +x
		check.near(p1.pos.x - at.x, wall > 0 and wall or u(280), 0.6); check.near(p1.pos.y, at.y, 0.6); check.near(p1.pos.z - at.z, u(up), 0.6)
		check.near(math.abs(p1.yaw), 180, 1e-6)
		cmds.kh2sora_dbg_boss_end(p1)
	end
end)

check.run("D-BOSS-686: let go at the wall with somebody beside him: out of that one, never nearer to the wall than his body may be; a published boss as before", function()
	local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local function switch(name, v) if name ~= "pl" then cbs["kh2sora_feature_" .. name](nil, nil, v) end end
	for _, name in ipairs({ "saix", "xaldin", "larxene", "pl" }) do -- (Xigbar needs his own room to stand in; the rule is asked by the same list)
		switch(name, "1")
		local def = t7b_def(A, BossTest)
		local r = { x = {}, y = {}, z = {}, yaw = {} }
		for g = 0, 30 do r.x[g], r.y[g], r.z[g], r.yaw[g] = 0, 0, -3000 * g / 30, 0 end -- (as far as the ring lets him)
		def.captures[253].root = r
		KH2Sora.BossRegister(name, def)
		p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
		for _, p in ipairs({ p1, p2 }) do p.alive, p.sora, p.yaw = true, true, 10; p.nw2.kh2sora_cap = 0 end
		logs = {}; now = now + 2
		cmds.kh2sora_boss_spawn(p1, nil, { name, "data" })
		local b = made[#made]
		now = now + 1 / 60; b:Think()
		check.eq((p1.nw2.kh2sora_cap or 0) > 0, true, name .. ": held; " .. table.concat(logs, " | "))
		local cx, cy, _, R = require("kh2sora.core.ring").of(b)
		local stop = require("kh2sora.core.bossgen").stop(name, R * 2.54)
		check.eq(stop ~= nil, name ~= "pl")
		R = math.min(R, stop and stop / 2.54 or R) -- (90 cm before the wall of his room)
		p2.pos = Vector(cx + R - 10, cy + 2, p1.pos.z)
		for _ = 1, 40 do now = now + 1 / 60; b:Think() end
		check.eq(p1.nw2.kh2sora_cap, 0, "let go")
		local lx, ly = has("^BOSS release 1 "):match("at=(%-?%d+),(%-?%d+)") -- (whole u; the ring brings in who is out of it, a tick later)
		local d, off = math.sqrt((lx - cx) ^ 2 + (ly - cy) ^ 2), math.sqrt((lx - p2.pos.x) ^ 2 + (ly - p2.pos.y) ^ 2)
		check.eq(d <= R + 1, name ~= "pl", name .. ": " .. d .. " of " .. R)
		check.eq(off >= 32 - 1, true, name .. ": not inside the other one: " .. off)
		cmds.kh2sora_dbg_boss_end(p1)
		switch(name, "0")
	end
end)

check.run("the end of a hold with a root, 1, 4 and 8 fighters, one of them on the spot he comes to: beside that one, nobody else moves", function()
	local A, BossTest, u = require("lib.bdxasm"), require("kh2sora.core.bosstest"), require("kh2sora.core.units").khcm_to_u
	local more = {}
	for i = #players + 1, 8 do more[#more + 1] = mkply(30 + i, 0, 0) end
	local all = { p1, p2 }
	for _, q in ipairs(players) do if q ~= p1 and q ~= p2 then all[#all + 1] = q end end
	for _, n in ipairs({ 1, 4, 8 }) do
		local def = t7b_def(A, BossTest)
		local r = { x = {}, y = {}, z = {}, yaw = {} }
		for g = 0, 30 do r.x[g], r.y[g], r.z[g], r.yaw[g] = 0, 0, -280 * g / 30, 0 end
		def.captures[253].root = r
		KH2Sora.BossRegister("pl", def)
		for i, p in ipairs(all) do
			p.pos = i == 1 and Vector(100, 0, 0) or Vector(-300, 90 * (i - 4), 0)
			p.alive, p.sora, p.yaw = i <= n, i <= n, 10
			p.nw2.kh2sora_cap = 0
		end
		logs = {}; now = now + 2
		cmds.kh2sora_boss_spawn(p1, nil, { "pl", "data" })
		local b = made[#made]
		now = now + 1 / 60; b:Think()
		check.eq((p1.nw2.kh2sora_cap or 0) > 0, true, n .. ": held")
		check.near(p1.nw2.kh2sora_capyaw, p1.yaw, 1e-9, "every client is told how he stands in it")
		local yaw, spot = p1.yaw, Vector(p1.pos.x + u(280), p1.pos.y, p1.pos.z)
		if n > 1 then all[n].pos = Vector(spot.x, spot.y, spot.z) end
		local before = {}
		for i = 2, n do before[i] = Vector(all[i].pos.x, all[i].pos.y, all[i].pos.z) end
		for _ = 1, 40 do now = now + 1 / 60; b:Think() end
		check.eq(p1.nw2.kh2sora_cap, 0, "let go")
		check.near(p1.nw2.kh2sora_capyaw, yaw, 1e-9, "the last hold's stays told until the next")
		local d = math.sqrt((p1.pos.x - spot.x) ^ 2 + (p1.pos.y - spot.y) ^ 2)
		if n == 1 then check.near(d, 0, 0.6) else check.eq(d >= 32 and d < 80, true, n .. ": beside him: " .. d) end
		for i = 2, n do check.near(all[i].pos.x, before[i].x, 1e-6, "fighter " .. i); check.near(all[i].pos.y, before[i].y, 1e-6) end
		cmds.kh2sora_dbg_boss_end(p1)
	end
	for _, q in ipairs(more) do for i, o in ipairs(players) do if o == q then table.remove(players, i) break end end end
	for _, p in ipairs(all) do p.alive, p.sora = true, true end
end)

check.run("his script's fade goes to the clients with its KH2 frame's time; beaten while he is gone he is seen in his end scene", function()
	local A, BossTest, BD = require("lib.bdxasm"), require("kh2sora.core.bosstest"), require("kh2sora.core.bossdraw")
	local def = BossTest.def()
	def.name, def.label = "fa", "Fade test"
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main",
		{ "push.d.wp", 8 }, { "bnez", "wait" }, { "push", 1 }, { "pop.wp", 8 },
		{ "halt" }, { "halt" }, { "halt" }, { "halt" },
		{ "push.d.wp", 4 }, { "push.s", 10 }, { "syscall", 1, 19 },
		"wait", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	KH2Sora.BossRegister("fa", def)
	p1.pos, p1.alive, p1.sora = Vector(100, 0, 0), true, true
	local ft0 = _G.FrameTime
	for _, tick in ipairs({ 1 / 60, 1 / 22 }) do
		_G.FrameTime = function() return tick end
		logs = {}; now = now + 2
		cmds.kh2sora_boss_spawn(p1, nil, { "fa", "data" })
		local b = made[#made]
		check.eq(b.removed, false, table.concat(logs, " | "))
		local q = {}
		for _ = 1, 60 do
			now = now + tick; b:Think()
			if (b.nw.Fade or 0) > 0 then BD.fades(q, b.nw.FadeT, b.nw.Fade); if q.first == nil then q.first = now end end
		end
		check.eq(b.nw.Fade, 21, "out in 10 frames"); check.eq(b.sets.Fade, 1, "told once")
		check.eq(b.nw.FadeT <= q.first + 1e-6 and b.nw.FadeT > q.first - tick - 2 / 60, true, "its own frame's time")
		check.eq(BD.alpha(q, now), 0)
		for _ = 1, 400 do
			if has("^BOSS won") then break end
			KH2Sora.BossTakeHit(b, p1, { power = 50000 }, nil, 0)
			now = now + tick; b:Think()
		end
		check.eq(has("^BOSS won") ~= nil, true); check.eq(b.nw.Fade, 20, "seen again"); check.near(b.nw.FadeT, now, 0.1)
		for _ = 1, 800 do if b.removed then break end now = now + tick; b:Think() end
	end
	_G.FrameTime = ft0
end)

check.run("plan 4 Task 7b: the placement never goes through a wall (hull sweep from where he stands)", function()
	local p3 = Player(3) or mkply(3, 0, 150)
	p1.pos, p2.pos, p3.pos = Vector(100, 0, 0), Vector(-200, 0, 0), Vector(0, 250, 0) -- fix round 1: 1 is rule 7's pick
	for _, p in ipairs({ p1, p2, p3 }) do p.alive, p.sora, p.yaw = true, true, 10 end
	logs = {}
	now = now + 2
	local realHull = util.TraceHull
	cmds.kh2sora_boss_spawn(p1, nil, { "pl", "data" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	local cx = b.pos.x
	-- a wall at x = cx + 50 (between the far fighters and the centre)
	util.TraceHull = function(t)
		local a, e = t.start, t.endpos
		if (a.x - (cx + 50)) * (e.x - (cx + 50)) < 0 then
			local f = (a.x - (cx + 50)) / (a.x - e.x)
			local fx = a.x + (e.x - a.x) * f + (a.x > e.x and 17 or -17)
			return { Hit = true, StartSolid = false, Fraction = f, HitPos = Vector(fx, a.y + (e.y - a.y) * f, a.z + (e.z - a.z) * f) }
		end
		return { Hit = false, StartSolid = false, Fraction = 1, HitPos = e }
	end
	local held
	for _ = 1, 3 do
		now = now + 1 / 60; b:Think()
		for _, p in ipairs({ p1, p2, p3 }) do if (p.nw2.kh2sora_cap or 0) > 0 then held = p end end
		if held then break end
	end
	util.TraceHull = realHull
	check.eq(held, p1, "fighter 1 held (the nearest; fix round 1, minor 4: pinned)")
	check.near(held.pos.x, cx + 67, 0.01, "stopped at the wall, his side of it")
	cmds.kh2sora_dbg_boss_end(p1)
	for i, q in ipairs(players) do if q == p3 then table.remove(players, i) break end end
end)


-- DATA B_EX390.a.us, camera motion "80" (the take-back's): its own whitein (event op 0x12: frame 1, 4, type 5). "00" and "10" have none
check.run("the take-back's camera brings its white: on the held one's screen, a frame after the cut", function()
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	for _, cam in ipairs({ "80", "00" }) do
		local def = BossTest.def()
		def.name, def.label = "cw" .. cam, "Camera white"
		def.bdx = A.asm({
			"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
			"main",
			{ "push.d.wp", 8 }, { "bnez", "wait" },
			{ "syscall", 1, 3 }, { "pop.wp", 8 },
			{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 256 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
			{ "push", cam:byte(1) + 256 * cam:byte(2) }, { "pop.wp", 56 }, -- the name
			{ "push.wp", 0 }, { "push.wp", 56 }, { "push.d.wp", 8 }, { "syscall", 1, 157 },
			"wait", { "halt" }, { "b", "main" },
		}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
		def.captures = { [256] = { len = 30, loop_top = 30, rg = {} } }
		KH2Sora.BossRegister(def.name, def)
		for _, p in ipairs({ p1, p2 }) do p.alive, p.sora, p.nw2.kh2sora_capwi, p.nw2.kh2sora_capwo = true, true, 0, 0 end
		p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
		logs = {}
		now = now + 2
		cmds.kh2sora_boss_spawn(p1, nil, { def.name, "data" })
		local b = made[#made]
		local held
		for _ = 1, 4 do
			now = now + 1 / 60; b:Think()
			for _, p in ipairs({ p1, p2 }) do if (p.nw2.kh2sora_cap or 0) > 0 then held = held or p end end
		end
		check.eq(held ~= nil, true, table.concat(logs, " | "))
		check.eq(held.nw2.kh2sora_capcam, cam)
		if cam == "80" then
			check.near(held.nw2.kh2sora_capwi, held.nw2.kh2sora_capon + 1 / 60, 1e-3); check.eq(held.nw2.kh2sora_capwin, 8)
			local other = held == p1 and p2 or p1
			check.eq(other.nw2.kh2sora_capwi or 0, 0, "the others see none")
		else
			check.eq(held.nw2.kh2sora_capwi or 0, 0, "the clash's camera has none of its own")
		end
		b:Remove()
	end
end)

-- plan 4 Task 7b fix round 1 (review important 1): The End's whiteout comes while held, the release ~20 frames later, the
-- whitein after that (live log 24808 / 24861 / 24874): the released fighter still gets the whitein (an open whiteout).
-- An open whiteout never stays: out, the fight's end, or no whitein within WHITE_OPEN_MAX s after the hold clear it.
local function white_def(A, BossTest, wi)
	local def = BossTest.def()
	def.name, def.label = wi and "pw" or "pn", "White test"
	local code = {
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main",
		{ "push.d.wp", 8 }, { "bnez", "wait" },
		{ "push", 30 }, { "pop.wp", 60 },
		{ "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		{ "halt" }, { "push.s", 28 }, { "syscall", 0, 31 }, -- whiteout 28 frames, while held
		"lp", { "halt" }, { "push.d.wp", 60 }, { "push", 1 }, { "sub" }, { "pop.wp", 60 }, { "push.d.wp", 60 }, { "bnez", "lp" },
	}
	if wi then code[#code + 1] = { "push.s", 28 }; code[#code + 1] = { "syscall", 0, 32 } end -- 30 frames on: free by then
	for _, i in ipairs({ "wait", { "halt" }, { "b", "main" } }) do code[#code + 1] = i end
	def.bdx = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.captures = { [253] = { len = 10, loop_top = 10, rg = {} } }
	return def
end

check.run("plan 4 Task 7b fix round 1: whiteout (held) -> release -> whitein in three ticks reaches him; an open one never stays", function()
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	KH2Sora.BossRegister("pw", white_def(A, BossTest, true))
	KH2Sora.BossRegister("pn", white_def(A, BossTest, false))
	local p3 = Player(3) or mkply(3, 0, 150)
	local function go(name)
		p1.pos, p2.pos, p3.pos = Vector(100, 0, 0), Vector(-200, 0, 0), Vector(0, 250, 0)
		for _, p in ipairs({ p1, p2, p3 }) do p.alive, p.sora, p.nw2.kh2sora_capwo, p.nw2.kh2sora_capwi = true, true, 0, 0 end
		logs = {}
		now = now + 2
		cmds.kh2sora_boss_spawn(p1, nil, { name, "data" })
		local b = made[#made]
		check.eq(b.removed, false, table.concat(logs, " | "))
		local t = { wo = nil, free = nil }
		for i = 1, 60 do
			now = now + 1 / 60; b:Think()
			if not t.wo and (p1.nw2.kh2sora_capwo or 0) > 0 then t.wo = i; check.eq((p1.nw2.kh2sora_cap or 0) > 0, true, "held at the whiteout") end
			if t.wo and not t.free and (p1.nw2.kh2sora_cap or 0) == 0 then t.free = i; break end
		end
		return b, t
	end
	local b, t = go("pw")
	check.eq(t.wo ~= nil and t.free ~= nil and t.free > t.wo, true, "whiteout, then the release in a later tick")
	check.eq(p1.nw2.kh2sora_capwo > 0 and (p1.nw2.kh2sora_capwi or 0) == 0, true, "released: the whiteout still open (no cut)")
	local wiAt
	for i = 1, 60 do
		now = now + 1 / 60; b:Think()
		if (p1.nw2.kh2sora_capwi or 0) > 0 then wiAt = i; break end
	end
	check.eq(wiAt ~= nil and wiAt > 1, true, "the whitein in a third, later tick reaches the released fighter")
	check.eq(p1.nw2.kh2sora_capwi > p1.nw2.kh2sora_capwo, true, "after the whiteout")
	check.eq(p1.nw2.kh2sora_capwin, 28, "its frames")
	for _, p in ipairs({ p2, p3 }) do check.eq(p.nw2.kh2sora_capwo or 0, 0, "fighter " .. p.id .. ": no white") end
	cmds.kh2sora_dbg_boss_end(p1)
	-- out while it is open: cleared
	b = go("pw")
	check.eq(p1.nw2.kh2sora_capwo > 0, true, "open again")
	p1.alive = false; hooks["PlayerDeath/kh2sora_boss"](p1)
	check.eq(p1.nw2.kh2sora_capwo, 0, "out: no white left")
	p1.alive = true
	cmds.kh2sora_dbg_boss_end(p1)
	-- no whitein ever: cleared WHITE_OPEN_MAX s after (ours)
	b = go("pn")
	check.eq(p1.nw2.kh2sora_capwo > 0, true, "open (no whitein in this script)")
	for _ = 1, 4 * 60 do now = now + 1 / 60; b:Think() end
	check.eq(p1.nw2.kh2sora_capwo, 0, "no whitein: cleared after a while, never white for ever")
	cmds.kh2sora_dbg_boss_end(p1)
	for i, q in ipairs(players) do if q == p3 then table.remove(players, i) break end end
end)

-- Task 7 live tool: a fighter's press of the row he is offered (as his client's net "kh2sora_boss_cmd" would send it):
-- kh2sora_dbg_boss_press_as <who> <slot 0 = reaction, 1..4 = menu rows>
check.run("Task 7: kh2sora_dbg_boss_press_as presses the offered row (The End through BossRun.press)", function()
	p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "rc", "data" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	local who
	for _ = 1, 120 do
		now = now + 1 / 60; b:Think()
		local l = has("^BOSS offer %d+ 0,104,104,672,104")
		if l then who = tonumber(l:match("^BOSS offer (%d+)")); break end
	end
	check.eq(who ~= nil, true, table.concat(logs, " | "))
	local other = who == 1 and 2 or 1
	cmds.kh2sora_dbg_boss_press_as(p1, nil, { tostring(other), "3" })
	check.eq(has("^BOSS dbg press " .. other .. " slot=3 cmd=0") ~= nil, true, table.concat(logs, " | "))
	-- "offered" = the fighter who has a real command (not 0, not a "nothing" row) in that slot now
	cmds.kh2sora_dbg_boss_press_as(p1, nil, { "offered", "1" })
	check.eq(has("^BOSS dbg press offered slot=1: nobody") ~= nil, true, table.concat(logs, " | "))
	cmds.kh2sora_dbg_boss_press_as(p1, nil, { "offered", "3" })
	check.eq(has("^BOSS rc " .. who .. " cmd=672 slot=3") ~= nil, true, table.concat(logs, " | "))
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- Task 7 (live: the sync probe saw 289 u between server and client the tick he warped): a script warp (obj_set_pos /
-- obj_reset_pos) that moves him more than WARP_U in one tick is sent without interpolation (fix round 1: held WARP_HOLD)
check.run("Task 7: a script warp of his object: networked with both places, no EF_NOINTERP, an ACTOR warp line", function()
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = "warp", "Warp test"
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 },
		{ "push.d.wp", 8 }, { "push", 30 }, { "sub" }, { "bnez", "wait" },
		{ "push.s", 1000 }, { "pop.wp", 0x40 }, { "push.s", 0 }, { "pop.wp", 0x44 }, { "push.s", 0 }, { "pop.wp", 0x48 },
		{ "push.s", 1 }, { "pop.wp", 0x4C },
		{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "syscall", 1, 148 }, -- obj_set_pos(h, (1000, 0, 0)) at frame 30
		"wait", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 0x80 })
	KH2Sora.BossRegister("warp", def)
	p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "warp", "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	local seen = {}
	local warps
	for i = 1, 60 do
		local n = #b.fx
		now = now + 1 / 60; b:Think(); warps = Ring.read(b, warps)
		for k = n + 1, #b.fx do seen[#seen + 1] = i .. b.fx[k] end
	end
	-- anim fix 6: the engine keeps interpolating (EF_NOINTERP would cut the pose fade of a blended start on the warp)
	check.eq(#seen, 0, table.concat(seen, ","))
	check.eq(has("^ACTOR warp ent=%d+ t=[%d.]+ d=%d+") ~= nil, true, "the warp's line for tools/actor_sync.py")
	-- the warp is marked on its own frame for every client's drawing (cl_boss.lua), the place before it on the frame before
	local w, was = Ring.last(warps, "cp")
	check.eq(w ~= nil, true, "marked")
	local cur = b:GetPos()
	check.eq(math.abs(was.x - cur.x) + math.abs(was.y - cur.y) > 64, true, "the place before the jump")
	check.near(w.x, cur.x, 0.01, "the one after it"); check.near(w.y, cur.y, 0.01)
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- Task 7 fix round 2 (review): the warp test and his speed are per KH2 frame, not per server tick. A -tickrate 33
-- server runs 2 KH2 frames a tick: his 84 u-a-frame slide is 168 u a tick and must not count as a warp; a tick with 0
-- frames (66 ticks / 60 frames) keeps the last speed; a real 290 u move in one frame is still a warp
check.run("Task 7 fix 2: 2 frames a tick of 84 u = no warp; 290 u in one frame = warp", function()
	local A = require("lib.bdxasm")
	local Units = require("kh2sora.core.units")
	local BossTest = require("kh2sora.core.bosstest")
	local STEP, BIG = 84 * Units.KHCM_PER_UNIT, 290 * Units.KHCM_PER_UNIT
	local def = BossTest.def()
	def.name, def.label = "slide", "Slide test"
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 },
		{ "push.d.wp", 8 }, { "push", 30 }, { "sub" }, { "sltz" }, { "bnez", "wait" },
		{ "push.d.wp", 0x40 }, { "push.s", STEP }, { "add.s" }, { "pop.wp", 0x40 }, -- x += 84 u every frame from 30
		{ "push.d.wp", 8 }, { "push", 36 }, { "sub" }, { "bnez", "put" },
		{ "push.d.wp", 0x40 }, { "push.s", BIG }, { "add.s" }, { "pop.wp", 0x40 }, -- frame 36: 290 u more at once
		"put", { "push.s", 1 }, { "pop.wp", 0x4C },
		{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "syscall", 1, 148 },
		"wait", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 0x80 })
	KH2Sora.BossRegister("slide", def)
	p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "slide", "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	local ft0 = _G.FrameTime
	local ok, err = pcall(function()
		_G.FrameTime = function() return 2 / 60 end -- a 33-tick server: 2 KH2 frames a tick
		for _ = 1, 40 do -- until he slides (frame 30 on; the ring's wall at 900 u stops him by frame ~41)
			local y = b.pos.y
			now = now + 2 / 60; b:Think()
			if math.abs(b.pos.y - y) > 1 then break end
		end
		local n = 0
		for _, l in ipairs(logs) do if l:find("^ACTOR warp") then n = n + 1 end end
		check.eq(n, 0, "a fast slide at 2 frames a tick is no warp: " .. table.concat(logs, " | "):sub(1, 400))
		check.eq(#b.fx, 0, "no EF_NOINTERP in the slide")
		_G.FrameTime = function() return 0 end -- a tick with no KH2 frame
		b:Think()
		_G.FrameTime = function() return 2 / 60 end
		for _ = 1, 6 do now = now + 2 / 60; b:Think() end -- past frame 36
		local w = has("^ACTOR warp ent=%d+ t=[%d.]+ d=%d+")
		check.eq(w ~= nil, true, "the 290 u move is a warp")
		local d = tonumber(w:match("d=(%d+)"))
		check.eq(d >= 370 and d <= 375, true, "d = that frame's move (84 + 290): " .. tostring(d))
	end)
	_G.FrameTime = ft0
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

-- plan 5 final wave: a warp, a motion cut and a facing snap in one KH2 frame carry the same time, that frame's, whichever of the
-- tick's frames it is: every client draws all three from the same drawn frame, and an effect of that frame is not older than the warp
check.run("plan 5: the warp is on its own frame (= MStart = the snap) with 1, 2, 3 frames a tick, wherever in the tick", function()
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	local ft0, where = _G.FrameTime, {}
	for per = 1, 3 do
		for at = 30, 29 + per do
			local def = BossTest.def()
			def.name, def.label = "warpcut", "Warp and cut test"
			def.bdx = A.asm({
				"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
				"main", { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 },
				{ "push.d.wp", 8 }, { "push", 20 }, { "sub" }, { "bnez", "f30" },
				{ "push.s", 0 }, { "pop.wp", 0x40 }, { "push.s", 1 }, { "pop.wp", 0x48 }, -- frame 20: yaw 0
				{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "syscall", 1, 79 }, { "b", "wait" },
				"f30", { "push.d.wp", 8 }, { "push", at }, { "sub" }, { "bnez", "wait" },
				{ "push.s", 0 }, { "pop.wp", 0x40 }, { "push.s", 0 }, { "pop.wp", 0x44 }, { "push.s", -1000 }, { "pop.wp", 0x48 }, { "push.s", 1 }, { "pop.wp", 0x4C },
				{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "syscall", 1, 148 }, -- obj_set_pos, set_dir 180 deg, a motion cut
				{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "syscall", 1, 79 },
				{ "push.d.wp", 4 }, { "push", 202 }, { "push.s", 0 }, { "syscall", 1, 11 },
				"wait", { "halt" }, { "b", "main" },
			}, { triggers = { [0] = "init", [1] = "main" }, work = 0x80 })
			KH2Sora.BossRegister("warpcut", def)
			p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
			logs = {}
			now = now + 2
			cmds.kh2sora_boss_spawn(p1, nil, { "warpcut", "story" })
			local b = made[#made]
			check.eq(b.removed, false, table.concat(logs, " | "))
			local tick, h, w
			local ok, err = pcall(function()
				_G.FrameTime = function() return per / 60 end
				for _ = 1, 40 do
					now = now + per / 60; b:Think()
					h = Ring.read(b, h)
					w = Ring.last(h, "cp")
					if w then tick = now break end
				end
				check.eq(tick ~= nil, true, "no warp"); check.eq(b.nw.MSlot, 202)
				local msg = per .. " frames a tick, frame " .. at
				check.near(w.t, b.nw.MStart, 1e-6, msg .. ": the pose cut"); check.eq(w, (Ring.last(h, "cy")), msg .. ": the snap")
				check.near(tonumber(has("^ACTOR warp ent=%d+ t=[%d.]+"):match(" t=([%d.]+)")), w.t, 1e-3, "the probe's line")
				where[per .. ":" .. math.floor((tick - w.t) * 60 + 1.5)] = true -- (stamps are one frame later: anim fix 5)
			end)
			_G.FrameTime = ft0
			cmds.kh2sora_dbg_boss_end(p1)
			if not ok then error(err, 0) end
		end
	end
	for per = 1, 3 do for k = 0, per - 1 do check.eq(where[per .. ":" .. k], true, per .. " frames a tick, " .. k .. " before its end") end end
end)

-- plan 4 Task 8 (blend-turn.md B / Fix 3b): a set_dir snap (EXE: instant) is networked with its KH2 frame's
-- server time (the same time as a motion record cut on that frame) as every frame is, and marked, so
-- every client snaps the facing on the drawn frame of the pose cut (cl_boss.lua). A turn_dir step (EXE: at
-- most 0.069813 x 2 = 8 deg a frame) is no snap: the engine's interpolated angles draw it as KH2 does.
check.run("Task 8: a 170 deg set_dir snap is marked on its frame (= the cut's MStart); 8 deg/frame turn_dir is not", function()
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	local S, C = math.sin(math.rad(170)), math.cos(math.rad(170))
	local def = BossTest.def()
	def.name, def.label = "turn", "Turn test"
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 },
		{ "push.d.wp", 8 }, { "push", 20 }, { "sub" }, { "bnez", "f30" },
		{ "push.s", 0 }, { "pop.wp", 0x40 }, { "push.s", 1 }, { "pop.wp", 0x48 }, -- frame 20: face +z (yaw 0)
		{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "syscall", 1, 79 }, { "b", "wait" },
		"f30", { "push.d.wp", 8 }, { "push", 30 }, { "sub" }, { "bnez", "turn" },
		{ "push.s", S }, { "pop.wp", 0x40 }, { "push.s", C }, { "pop.wp", 0x48 }, -- frame 30: set_dir 170 deg at once
		{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "syscall", 1, 79 },
		{ "push.d.wp", 4 }, { "push", 202 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "b", "wait" }, -- and a motion cut
		"turn", { "push.d.wp", 8 }, { "push", 30 }, { "sub" }, { "sltz" }, { "bnez", "wait" },
		{ "push.s", 1 }, { "pop.wp", 0x40 }, { "push.s", 0 }, { "pop.wp", 0x48 }, -- from 31: turn_dir toward +x
		{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "push.s", 0.069813 }, { "syscall", 1, 80 }, { "pop.wp", 0x50 },
		"wait", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 0x80 })
	KH2Sora.BossRegister("turn", def)
	p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "turn", "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	local ft0 = _G.FrameTime
	local ok, err = pcall(function()
		_G.FrameTime = function() return 2 / 60 end -- a 33-tick server: 2 KH2 frames a tick (the snap's frame is not the tick's)
		local h
		for _ = 1, 16 do now = now + 2 / 60; b:Think(); h = Ring.read(b, h) end -- through frame 30
		local y, was = Ring.last(h, "cy")
		check.eq(y ~= nil, true, "the set_dir snap is marked: " .. table.concat(logs, " | "):sub(1, 600))
		check.eq(b.nw.MSlot, 202, "the cut's record")
		check.near(y.t, b.nw.MStart, 1e-6, "the cut's frame time (same drawn frame as the pose cut)")
		check.near(math.abs(BD_delta(was.yaw, y.yaw)), 170, 0.02, "the whole 170 deg")
		check.near(BD_delta(was.yaw, 0), 0, 0.01, "his yaw the frame before (0)")
		check.eq(has("^BOSS yaw t=[%d.]+ from=[%-%d.]+ to=[%-%d.]+") ~= nil, true, "the debug line")
		for _ = 1, 10 do now = now + 2 / 60; b:Think(); h = Ring.read(b, h) end -- 20 frames of 8 deg turn_dir steps
		check.eq((Ring.last(h, "cy")), y, "an 8 deg/frame turn_dir is not a snap")
	end)
	_G.FrameTime = ft0
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

-- Task 8 fix round 1 (review minor 2): two snaps in one server tick: each on its own frame (boss clock: every frame is sent)
check.run("Task 8 fix 1: two snaps in one tick: both, each on its own frame", function()
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	local function dirAt(frame, deg, label, nxt)
		return { label, { "push.d.wp", 8 }, { "push", frame }, { "sub" }, { "bnez", nxt },
			{ "push.s", math.sin(math.rad(deg)) }, { "pop.wp", 0x40 }, { "push.s", math.cos(math.rad(deg)) }, { "pop.wp", 0x48 },
			{ "push.d.wp", 4 }, { "push.wp", 0x40 }, { "syscall", 1, 79 } }
	end
	local code = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 } }
	local function add(t) for _, x in ipairs(t) do code[#code + 1] = x end end
	add(dirAt(10, 0, "d10", "d20")); add({ { "b", "wait" } })
	add(dirAt(20, 90, "d20", "d30")); add({ { "b", "wait" } }) -- a sure snap: tells the test frame 20 ran
	add(dirAt(30, 170, "d30", "d31"))
	add({ { "push.d.wp", 4 }, { "push", 202 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "b", "wait" } })
	add(dirAt(31, -60, "d31", "wait"))
	add({ "wait", { "halt" }, { "b", "main" } })
	local def = BossTest.def()
	def.name, def.label = "turn2", "Turn test 2"
	def.bdx = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 0x80 })
	KH2Sora.BossRegister("turn2", def)
	p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "turn2", "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	local ft0 = _G.FrameTime
	local ok, err = pcall(function()
		_G.FrameTime = function() return 1 / 60 end
		local k, h, y = 0, nil, nil
		while not (y and math.abs(BD_delta(y.yaw, -90)) < 0.01) and k < 40 do
			now = now + 1 / 60; b:Think(); k = k + 1
			h = Ring.read(b, h); y = Ring.last(h, "cy")
		end
		check.eq(k < 40, true, "frame 20's snap seen")
		for _ = 1, 9 do now = now + 1 / 60; b:Think() end -- frames 21..29
		check.eq(b.nw.MSlot ~= 202, true, "frame 30 not run yet")
		_G.FrameTime = function() return 2 / 60 end
		now = now + 2 / 60; b:Think() -- frames 30 and 31 in one tick
		check.eq(b.nw.MSlot, 202)
		h = Ring.read(b, h)
		local n = #h
		check.eq(h[n - 1].cy and h[n].cy, true)
		check.near(h[n - 1].t, b.nw.MStart, 1e-6, "the first snap's time (frame 30, the cut)"); check.near(h[n].t - h[n - 1].t, 1 / 60, 1e-6)
		check.near(BD_delta(h[n - 2].yaw, -90), 0, 0.01, "the yaw before the first snap")
		check.near(BD_delta(h[n - 1].yaw, -170), 0, 0.01, "between them"); check.near(BD_delta(h[n].yaw, 60), 0, 0.01, "the yaw after the last snap")
	end)
	_G.FrameTime = ft0
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

-- plan 5 Task 1: a gen made before his effect table: one ERROR line, no roxas; the test boss (no gen) still registers
check.run("a gen without fx.el: ERROR line, roxas not registered, 'test' still spawns", function()
	local savedLogs, realInc = logs, _G.include
	logs = {}
	local old = { v = 1, name = "roxas", ai = "x", motions = {}, fx = { ids = { 71 } } }
	_G.file = { Exists = function(rel) return rel == "kh2sora/gen/boss_roxas.lua" end }
	_G.include = function(p) if p == "kh2sora/gen/boss_roxas.lua" then return old end; return realInc(p) end
	cv.kh2sora_feature_bosses = "1"
	local ok, err = pcall(function()
		assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
		check.eq(has("^BOSS ERROR roxas gen: no effect table %(run Build%-KH2 %+ Convert%-Sora%)$") ~= nil, true, table.concat(logs, " | "))
		check.eq(has("^BOSS registered roxas"), nil)
		cmds.kh2sora_dbg_boss_testscript(p1)
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
		check.eq(has("^BOSS spawn test story") ~= nil, true, table.concat(logs, " | "))
		cmds.kh2sora_dbg_boss_end(p1)
	end)
	_G.include, _G.file, logs = realInc, nil, savedLogs
	if not ok then error(err, 0) end
end)

check.run("no gen table: one BOSS none line, no roxas", function()
	-- the registration ran once above; a fresh load of the glue with the switch on and no file
	local saved = { logs = logs }
	logs = {}
	_G.file = { Exists = function() return false end }
	cv.kh2sora_feature_bosses = "1"
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
	check.eq(has("^BOSS roxas none %(no gen/boss_roxas.lua") ~= nil, true, table.concat(logs, " | "))
	_G.file = nil
	logs = saved.logs
end)

-- plan 3 Task 6 (finish A, spec rule 10): the screen part of the finish goes to the fighters still in at the finish only;
-- his body is the world's (every client draws the entity); the server's own speed is never touched
local function finishMsgs() local r = {}; for _, m in ipairs(sent) do if m.name == "kh2sora_boss_finish" then r[#r + 1] = m end end; return r end
check.run("Task 6: finish plays for fighters only", function()
	-- the glue was loaded afresh by the test above: the test boss again; requests a few seconds apart (cooldown)
	cv.kh2sora_feature_bosses, cv.kh2sora_debug_boss = "1", "1"
	cmds.kh2sora_dbg_boss_testscript(p1)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	now = now + 2
	local p3 = mkply(3, 5000, 0) -- outside the ring: a watcher
	local p4 = mkply(4, 0, 100)
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	local b = made[#made]
	check.eq(has("^BOSS fight fighters=1,2,4 ") ~= nil, true, table.concat(logs, " | "))
	p4.alive = false
	hooks["PlayerDeath/kh2sora_boss"](p4) -- out before the finish: a watcher now
	p4.alive = true
	local n0 = #finishMsgs()
	for _ = 1, 400 do
		if has("^BOSS won") then break end
		KH2Sora.BossTakeHit(b, p1, { power = 50000 }, nil, 0)
		think(b, 1)
	end
	local m = finishMsgs()
	check.eq(#m, n0 + 1, "one finish message")
	m = m[#m]
	check.eq(m.out, true, "to every client (his body is in the world)")
	check.eq(m.u[1], b:EntIndex(), "his entity")
	check.eq(table.concat(m.u, ",", 2), "2,1,2", "count, then the fighters still in: 1 and 2 (not 4, out; not 3, a watcher)")
	check.eq(table.concat(m.bits, ","), "16,8,32,32", "fix round 1: the count is 8 bits (4 capped it at 15)")
	check.eq(m.w[2] >= now - 1e-6 and m.w[2] <= now + 1 / 60 + 1e-6, true, "the scene's start in server time = the newest frame's: the screen follows his body's clock")
	check.eq(has("^BOSS finish by=1 fighters=1,2 slot=") ~= nil, true)
	check.eq(p1.nw2.kh2sora_boss, NULL, "no bar any more")
	players[3], players[4] = nil, nil
	while not b.removed do now = now + 1 / 60; think(b, 1) end
end)

-- D-BOSS-71: the fighters still in are held on the scene's time (NW2 kh2sora_finish = its start, sh_move.lua), nobody else; every way out clears it
check.run("the end scene holds the fighters still in, and only them, until the white is full", function()
	local ends = {
		time = function() end,
		death = function(p) p.alive = false; hooks["PlayerDeath/kh2sora_boss"](p); hooks["PlayerDeath/kh2sora_boss_finish"](p); p.alive = true end,
		silent = function(p) hooks["PlayerSilentDeath/kh2sora_boss_finish"](p) end,
		spawn = function(p) hooks["PlayerSpawn/kh2sora_boss_finish"](p) end,
		cleanup = function(_, b) b:Remove() end, -- also the remover tool
		off = function() cv.kh2sora_feature_bosses = "0"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "1", "0"); cv.kh2sora_feature_bosses = "1" end,
		newboss = function() cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" }) end,
		gone = function(p) hooks["PlayerDisconnected/kh2sora_boss"](p); hooks["PlayerDisconnected/kh2sora_boss_finish"](p) end,
	}
	for how, stop in pairs(ends) do
		p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
		local p3, p4 = mkply(3, 5000, 0), mkply(4, 0, 100)
		now, logs = now + 5, {}
		cmds.kh2sora_dbg_boss_testscript(p1)
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
		local b = made[#made]
		p4.alive = false; hooks["PlayerDeath/kh2sora_boss"](p4); p4.alive = true
		for _ = 1, 400 do
			if has("^BOSS won") then break end
			KH2Sora.BossTakeHit(b, p1, { power = 50000 }, nil, 0); think(b, 1)
		end
		local t0 = f32(finishMsgs()[#finishMsgs()].w[2])
		local function at(p) return p.nw2.kh2sora_finish or 0 end
		check.eq(at(p1), t0, how); check.eq(at(p2), t0, how); check.eq(at(p3) + at(p4), 0, how .. ": a watcher and one who was out: not held")
		for _ = 1, 200 do now = now + 1 / 60; think(b, 1) end
		check.eq(at(p2), t0, how .. ": still held in the slow part")
		-- D-BOSS-75: the ones in the scene move him by their share of a push, as in the fight; one who walks into the picture does not
		local x = b.pos.x
		check.eq(KH2Sora.BossShove(b, 6, 0, p3), false, how); check.eq(KH2Sora.BossShove(b, 6, 0, p2), true, how)
		for _ = 1, 3 do now = now + 1 / 60; think(b, 1) end
		check.near(b.pos.x - x, 6, 1e-6, how .. ": his share, once")
		check.eq(hooks["EntityTakeDamage/kh2sora_boss_finish"](p2, {}), true, how .. ": nothing hurts one who cannot act")
		check.eq(hooks["EntityTakeDamage/kh2sora_boss_finish"](p3, {}), nil, how .. ": a watcher as ever")
		check.eq(hooks["PlayerSwitchWeapon/kh2sora_boss_finish"](p2), true); check.eq(hooks["PlayerSwitchWeapon/kh2sora_boss_finish"](p3), nil)
		stop(p2, b)
		if how == "time" then
			while not b.removed do check.eq(at(p2), t0); now = now + 1 / 60; think(b, 1) end
			check.near((now - t0) * 60, 577, 2.5)
		end
		check.eq(at(p2), 0, how .. ": free"); check.eq(hooks["EntityTakeDamage/kh2sora_boss_finish"](p2, {}), nil)
		check.eq(at(p1), (how == "death" or how == "silent" or how == "spawn" or how == "gone") and t0 or 0, how .. ": the other one")
		players[3], players[4] = nil, nil
		if how == "newboss" then check.eq(b.removed, false, "his body's scene goes on for whoever watches"); cmds.kh2sora_dbg_boss_end(p1) end
		while not b.removed do now = now + 1 / 60; think(b, 1) end
		check.eq(at(p1), 0, how)
	end
end)

check.run("one who is in a newer boss's end scene already: the older one's end does not free him from it", function()
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	local function win()
		logs = {}
		cmds.kh2sora_dbg_boss_testscript(p1)
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
		local b = made[#made]
		for _ = 1, 400 do
			if has("^BOSS won") then break end
			KH2Sora.BossTakeHit(b, p1, { power = 50000 }, nil, 0); think(b, 1)
		end
		check.eq(has("^BOSS finish by") ~= nil, true, table.concat(logs, " | "):sub(-300))
		return b
	end
	now = now + 5
	local old = win()
	local first = p1.nw2.kh2sora_finish
	for _ = 1, 180 do now = now + 1 / 60; think(old, 1) end -- (a new one may be called after a moment only)
	local new = win() -- (his spawn frees both from the old scene, whose body stays)
	local second = p1.nw2.kh2sora_finish
	check.eq(old.removed, false); check.eq(new ~= old, true); check.eq(second > first, true, "in the new scene")
	while not old.removed do now = now + 1 / 60; think(old, 1); if not old.removed then think(new, 1) end end
	check.eq(new.removed, false, "the older one ends first")
	check.eq(p1.nw2.kh2sora_finish, second, "still held"); check.eq(p2.nw2.kh2sora_finish, second)
	while not new.removed do now = now + 1 / 60; think(new, 1) end
	check.eq(p1.nw2.kh2sora_finish, 0, "free at its own end"); check.eq(p2.nw2.kh2sora_finish, 0)
end)

check.run("Task 6: server speed unchanged during finish", function()
	local scaled = {}
	game.SetTimeScale = function(v) scaled[#scaled + 1] = "game " .. v end
	_G.physenv = { SetTimeScale = function(v) scaled[#scaled + 1] = "phys " .. v end }
	_G.RunConsoleCommand = function(c, v) scaled[#scaled + 1] = c .. " " .. tostring(v) end
	-- a boss in a motion (slot 3, 200 GFR) that a hit can beat
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = "fin", "Finish test"
	def.motions = { [3] = { len = 200, loop_top = 0 } }
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 3 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" }, -- sysobj_motion_start(h, 3, 0)
		"main", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	KH2Sora.BossRegister("fin", def)
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "fin", "story" })
	local b = made[#made]
	for _ = 1, 400 do
		if has("^BOSS won") then break end
		KH2Sora.BossTakeHit(b, p2, { power = 50000 }, nil, 0)
		think(b, 1)
	end
	-- during the scene: his body's records go 0, his speed, a tenth (core/bossfinish.lua); nothing else
	local speeds = {}
	local t0 = now
	while not b.removed do
		local s = b.nw.MSpeed
		if speeds[#speeds] ~= s then speeds[#speeds + 1] = s end
		now = now + 1 / 60
		think(b, 1)
	end
	check.eq(#scaled, 0, "no time scale: " .. table.concat(scaled, "; "))
	check.near(now - t0, 577 / 60, 2.5 / 60, "the scene's length in server time, and the tick its last frame is drawn in")
	-- (fix round 1: the frozen record is set in the same tick as the win, so his speed-1 record is never seen after it)
	check.eq(table.concat(speeds, ","), "0,1,0.1", "frozen at once, his speed, a tenth to the end")
	game.SetTimeScale, _G.physenv, _G.RunConsoleCommand = nil, nil, nil
end)

-- Task 7 (live test tools, debug tools only, host): kh2sora_dbg_boss_hp <n|n%> sets his HP on his sheet (the phases
-- read it; at least 1: a kill stays a fighter's hit, so the act "dead" and the finish run as in play);
-- kh2sora_dbg_boss_act <name> starts an act of his table by the engine's start (BossObj.act_engine, as the death routine)
local function M_karma() -- the fight's shared meter, read through the debug hp line's neighbour: the hit debug line
	local l
	for _, x in ipairs(logs) do if x:find("^BOSS hit by=") then l = x end end
	return l and tonumber(l:match("karma=([%d%.%-]+)")) or 0
end
check.run("Task 7: kh2sora_dbg_boss_hp / kh2sora_dbg_boss_act (debug tools, host)", function()
	logs = {}
	cmds.kh2sora_dbg_boss_hp(p1, nil, { "50%" })
	check.eq(has("^BOSS no fight") ~= nil, true)
	p1.alive, p2.alive = true, true
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "fin", "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	think(b, 2)
	local max = b.nw.BossHpMax
	check.eq(max > 0, true)
	cmds.kh2sora_dbg_boss_hp(p1, nil, { "50%" })
	think(b, 1)
	check.eq(b.nw.BossHp, math.floor(max * 0.5))
	check.eq(has("^BOSS dbg hp=" .. math.floor(max * 0.5) .. "/" .. max) ~= nil, true, table.concat(logs, " | "))
	cmds.kh2sora_dbg_boss_hp(p1, nil, { "0" })
	think(b, 1)
	check.eq(b.nw.BossHp, 1, "at least 1")
	check.eq(has("^BOSS won") == nil, true)
	cmds.kh2sora_dbg_boss_hp(p2, nil, { "7" })
	check.eq(has("^BOSS ERROR kh2sora_dbg_boss_hp refused: host only") ~= nil, true)
	cmds.kh2sora_dbg_boss_act(p1, nil, { "nope" })
	check.eq(has("^BOSS dbg act nope ok=false") ~= nil, true, table.concat(logs, " | "))
	-- the third argument = the row's RevengeDamage (karma on the shared meter)
	local k0 = M_karma()
	cmds.kh2sora_dbg_boss_hit(p1, nil, { "host", "0", "25" })
	check.near(M_karma() - k0, 25, 1e-6, "karma 25 from the host's hit")
	-- a fighter's hit through the hook path (KH2Sora.BossTakeHit, as sv_combat.lua's Keyblade hit): HP 1 -> won by him
	cmds.kh2sora_dbg_boss_hit(p1, nil, { "human2", "50000" })
	check.eq(has("^BOSS dbg hit by=2 power=50000") ~= nil, true, table.concat(logs, " | "))
	think(b, 1)
	check.eq(has("^BOSS won by=2") ~= nil, true, table.concat(logs, " | "))
	cmds.kh2sora_dbg_boss_end(p1)
end)


-- task 10 fix 3: the boss's element bytes on a fighter's hit (sheet +0x1A8 + atkp Element, +0x1AE; DATA enmp elem, Data
-- Roxas 100 physical / 25 fire, blizzard, thunder; EXE): a fire row deals a quarter, a physical row all of it
check.run("task 10 fix 3: a fire row on a 25 % element byte deals a quarter, a physical row all of it", function()
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = "elem", "Element test"
	def.tables.enmp[1].elem = { 100, 25, 25, 25, 25, 25, 100 }
	KH2Sora.BossRegister("elem", def)
	cv.kh2sora_feature_bosses = "1"
	cmds.kh2sora_dbg_boss_end(p1)
	p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
	p1.sora, p2.sora = true, true
	logs = {}
	now = now + 5
	cmds.kh2sora_boss_spawn(p1, nil, { "elem", "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	logs = {}
	KH2Sora.BossTakeHit(b, p1, { power = 4000 }, nil, 0)
	local full = tonumber((has("^BOSS hit by=1 dmg=%d+") or ""):match("dmg=(%d+)"))
	check.eq(has("^BOSS hit by=1 .* karma=[%d.]+$") ~= nil, true, "physical: byte 0 = 100, no res part " .. table.concat(logs, " | "))
	logs = {}
	KH2Sora.BossTakeHit(b, p1, { power = 4000, element = 1 }, nil, 0)
	local line = has("^BOSS hit by=1 .* res=25/100 el=1$")
	check.eq(line ~= nil, true, table.concat(logs, " | "))
	local quarter = tonumber((line or ""):match("dmg=(%d+)"))
	check.eq(full ~= nil and quarter ~= nil and quarter == math.ceil(full / 4), true, tostring(full) .. " -> " .. tostring(quarter))
	-- fix round 1 (I1): an Element 4 / 5 row (res_el: the raw atkp Element; element stays 1..3 for the Boost) on a 25 % byte
	for _, el in ipairs({ 4, 5 }) do
		logs = {}
		KH2Sora.BossTakeHit(b, p1, { power = 4000, res_el = el }, nil, 0)
		local l5 = has("^BOSS hit by=1 .* res=25/100 el=" .. el .. "$")
		check.eq(l5 ~= nil, true, "el " .. el .. ": " .. table.concat(logs, " | "))
		check.eq(tonumber((l5 or ""):match("dmg=(%d+)")), math.ceil(full / 4), "el " .. el .. ": a quarter")
	end
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- bossboost work: the fighter's own damage abilities on the boss (EXE runs for every victim): the row's str_add
-- (Berserk Charge, core/mpabil.lua) joins his Strength before the Defense; sv_combat.lua's boost closure (element Boost, Combo
-- Boost) runs on the damage after the boss's resistance. Three fighters in one fight, each with his own.
check.run("bossboost: each fighter's Berserk / boost closure on his own hit, after the resistance", function()
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = "boost", "Boost test"
	def.tables.enmp[1].elem = { 100, 25, 25, 25, 25, 25, 100 }
	for l = 1, 99 do def.tables.lv[l][3] = 0 end -- Defense 0: Sora's Strength counts whole (no stat floor)
	KH2Sora.BossRegister("boost", def)
	cv.kh2sora_feature_bosses = "1"
	cmds.kh2sora_dbg_boss_end(p1)
	local p3 = Player(3) or mkply(3, 0, 150)
	local p4 = Player(4)
	if p4 then p4.pos = Vector(5000, 0, 0) end -- a watcher
	p1.pos, p2.pos, p3.pos = Vector(100, 0, 0), Vector(-100, 0, 0), Vector(0, 150, 0)
	for _, p in ipairs({ p1, p2, p3 }) do p.alive, p.sora = true, true end
	logs = {}
	now = now + 5
	cmds.kh2sora_boss_spawn(p1, nil, { "boost", "story" })
	local b = made[#made]
	check.eq(has("^BOSS fight fighters=1,2,3 ") ~= nil, true, table.concat(logs, " | "))
	local function dmg(id)
		for i = #logs, 1, -1 do
			local d = logs[i]:match("^BOSS hit by=" .. id .. " dmg=(%d+)")
			if d then return tonumber(d) end
		end
	end
	logs = {}
	KH2Sora.BossTakeHit(b, p2, { power = 4000 }, nil, 0)
	local full = dmg(2)
	check.eq(full ~= nil, true, table.concat(logs, " | "))
	local seen = {}
	local double = function(k) seen[#seen + 1] = k; return k * 2, { base = k, pct = 100 } end
	logs = {}
	KH2Sora.BossTakeHit(b, p1, { power = 4000 }, nil, 0, double)
	KH2Sora.BossTakeHit(b, p2, { power = 4000 }, nil, 0)
	KH2Sora.BossTakeHit(b, p3, { power = 4000, str_add = 2 }, nil, 0)
	check.eq(dmg(1), full * 2, "p1: his closure " .. table.concat(logs, " | "))
	check.eq(dmg(2), full, "p2: nothing of p1's or p3's")
	check.eq(dmg(3), full + 80, "p3: Strength + 2 x Power 4000 / 100")
	check.eq(has("^BOSS hit by=1 .* boost=" .. full .. "$") ~= nil, true, "the damage before the boost in the line " .. table.concat(logs, " | "))
	-- a fire row on the 25 % byte: the closure gets the damage after the resistance's ceil
	logs, seen = {}, {}
	KH2Sora.BossTakeHit(b, p1, { power = 4000, element = 1 }, nil, 0, double)
	check.eq(seen[1], math.ceil(full / 4), "the closure sees the resisted damage")
	check.eq(dmg(1), 2 * math.ceil(full / 4))
	check.eq(has("^BOSS hit by=1 .* boost=%d+ res=25/100 el=1$") ~= nil, true, table.concat(logs, " | "))
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- KH2 marks a hit whose two element bytes multiply to 0 (EXE: record +0x18 bit 2, +0x26 = 0)
check.run("bossboost: +0x1AE = 0 -> dmg 0 through a real boost closure, immune, karma still rises (3 fighters)", function()
	local Strike, Abil, MpAbil = require("kh2sora.core.strike"), require("kh2sora.core.abil"), require("kh2sora.core.mpabil")
	local def = require("kh2sora.core.bosstest").def()
	def.name, def.label = "immune", "Immune test"
	def.tables.enmp[1].elem = { 100, 100, 100, 100, 100, 100, 0 }
	KH2Sora.BossRegister("immune", def)
	cmds.kh2sora_dbg_boss_end(p1)
	local p3 = Player(3)
	p1.pos, p2.pos, p3.pos = Vector(100, 0, 0), Vector(-100, 0, 0), Vector(0, 150, 0)
	for _, p in ipairs({ p1, p2, p3 }) do p.alive, p.sora = true, true end
	logs = {}
	now = now + 5
	cmds.kh2sora_boss_spawn(p1, nil, { "immune", "story" })
	local b = made[#made]
	check.eq(has("^BOSS fight fighters=1,2,3 ") ~= nil, true, table.concat(logs, " | "))
	for i, p in ipairs({ p1, p2, p3 }) do
		local sup = { lim = Abil.limits({ comboboost = i }), d74 = 3 }
		local boost = function(k) return Strike.boosts(k, 1, sup, function(d) return (MpAbil.boosted(d, 0, 120, 1)) end) end
		logs = {}
		check.eq(KH2Sora.BossTakeHit(b, p, { power = 4000, revenge = 5, react = 3 }, nil, 0, boost), true, "immune")
		check.eq(has("^BOSS hit by=" .. i .. " dmg=0 .* karma=" .. 5 * i .. "%.0 res=100/0 el=0$") ~= nil, true, table.concat(logs, " | "))
	end
	cmds.kh2sora_dbg_boss_end(p1)
end)

-- the boss's own floor and cap on every fighter's hit (EXE, his sheet's +0x1A4 / +0x1A0)
check.run("his floor and cap hold every hit on him, of one fighter's HP with three in the ring; a build without the words: as before", function()
	local BossTest = require("kh2sora.core.bosstest")
	for _, old in ipairs({ false, true }) do
		local def = BossTest.def()
		def.name, def.label = "bounds", "Bounds test"
		local e = def.tables.enmp[1]
		e.hp[1], e.w44, e.w46 = 3400, not old and 79 or nil, not old and 26 or nil -- 9 to 27
		for l = 1, 99 do def.tables.lv[l] = { 100, 45, 900, 16, 5 } end -- a Defense nobody comes over
		KH2Sora.BossRegister("bounds", def)
		cmds.kh2sora_dbg_boss_end(p1)
		local p3 = Player(3) or mkply(3, 0, 150)
		p1.pos, p2.pos, p3.pos = Vector(100, 0, 0), Vector(-100, 0, 0), Vector(0, 150, 0)
		for _, p in ipairs({ p1, p2, p3 }) do p.alive, p.sora = true, true end
		logs = {}; now = now + 5
		cmds.kh2sora_boss_spawn(p1, nil, { "bounds", "story" })
		local b = made[#made]
		check.eq(has("^BOSS fight fighters=1,2,3 ") ~= nil, true, table.concat(logs, " | "))
		local function hit(p, row, attack) -- the damage of a hit
			logs = {}
			KH2Sora.BossTakeHit(b, p, row, attack, 0)
			return tonumber((has("^BOSS hit by=%d+ dmg=%d+") or ""):match("dmg=(%d+)"))
		end
		check.eq(hit(p1, { power = 100 }, 3), old and 1 or 9)
		check.eq(hit(p2, { power = 100, stat = 1 }, 1), old and 1 or 9, "a spell")
		local top = hit(p3, { power = 100 }, 3000)
		if old then check.eq(top > 2000, true) else check.eq(top, 27, "the cap") end
		cmds.kh2sora_dbg_boss_end(p1)
	end
end)

-- plan 5 Task 4: his effect and sound events to every client (net "kh2sora_boss_fx", core/bossfxnet.lua). The glue is
-- loaded afresh with its cores in sight: `inject` = events put into each KH2 frame, on top of the script's own
local FxNet = require("kh2sora.core.bossfxnet")
local core = {}
local inject = function() end
local function fxFresh()
	local real = _G.include
	_G.include = function(p)
		local m = real(p)
		if p == "kh2sora/core/bossrun.lua" then
			local frame = m.frame
			core.Run = m
			m.frame = function(run) core.run = run; inject(run); return frame(run) end
		elseif p == "kh2sora/core/bossobj.lua" then core.Obj = m
		elseif p == "kh2sora/core/bossfight.lua" then core.Fight = m
		elseif p == "kh2sora/core/bossfinish.lua" then
			local start = m.start
			m.start = function(run, ...) -- an event made at the kill (g 0), as the act "dead"'s first slice makes them
				local fin = start(run, ...)
				core.Obj.event(run.boss, { "voice", 1234, 1 })
				return fin
			end
		end
		return m
	end
	cv.kh2sora_feature_bosses = "1"
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
	local raw = cmds.kh2sora_boss_spawn
	cmds.kh2sora_boss_spawn = function(...) now = now + 2; return raw(...) end
	cmds.kh2sora_dbg_boss_testscript(p1)
	return function() _G.include = real end
end
-- the fx messages since `from` in `sent`: {ent, recs}
local function fxMsgs(from)
	local out = {}
	for i = from + 1, #sent do
		local m = sent[i]
		if m.name == "kh2sora_boss_fx" then
			local at = 0
			local function nxt() at = at + 1; return m.w[at] end
			local ent, recs = FxNet.read({ UInt = nxt, Float = nxt, Bool = nxt })
			check.eq(m.out, true, "to every client"); check.eq(at, #m.w, "read to its end")
			out[#out + 1] = { ent = ent, recs = recs }
		end
	end
	return out
end
local fxRestore, fxBoss

check.run("plan 5 Task 4: events are sent with kh2sora_debug_boss 0, 4 fighters, the text message stays debug only", function()
	fxRestore = fxFresh()
	cv.kh2sora_debug_boss = "0"
	check.eq(nets.kh2sora_boss_fx, true)
	p1.pos, p2.pos, p1.alive, p2.alive, p1.sora, p2.sora = Vector(100, 0, 0), Vector(-100, 0, 0), true, true, true, true
	mkply(3, 0, 100); mkply(4, 0, -100)
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	fxBoss = made[#made]
	fxBoss.EntIndex = function() return 501 end
	-- plan 5 Task 5: the ring's centre, for the places in the records (ring space): there when the entity arrives
	local c = { x = fxBoss.born.RingX, y = fxBoss.born.RingY, z = fxBoss.born.RingZ }
	check.eq(c.x ~= nil and c.y ~= nil and c.z ~= nil, true, "set before Spawn")
	local line = has("^BOSS spawn")
	check.eq(line:match("ring=(%S+)"), string.format("%.0f,%.0f,%.0f", c.x, c.y, c.z), "this fight's ring")
	inject = function(run)
		local h3
		for h, id in pairs(run.fight.by_handle) do if id == 3 then h3 = h end end
		local o = run.boss
		o.events[#o.events + 1] = { "fx_bind_other", 40, h3, 0, 0, handle = core.Obj.FX0 + 16 * 5 }
		o.events[#o.events + 1] = { "fx_bind_other", 41, o.handle, 0, 0, handle = core.Obj.FX0 + 16 * 6 }
		o.events[#o.events + 1] = { "fx_bind_other", 42, 12345, 0, 0, handle = core.Obj.FX0 + 16 * 7 }
		o.events[#o.events + 1] = { "voice", 9, 5 }
	end
	logs = {}
	local n = #sent
	now = now + 1 / 60; think(fxBoss, 1)
	local ms = fxMsgs(n)
	check.eq(#ms, 1, table.concat(logs, " | ")); check.eq(ms[1].ent, 501)
	local by = {}
	for _, r in ipairs(ms[1].recs) do if r.op == FxNet.OP.bind_other then by[r.id] = r.ent end; if r.op == FxNet.OP.voice then by.voice = r.cue end end
	check.eq(by[40], 43, "fighter 3's entity"); check.eq(by[41], 501, "himself"); check.eq(by[42], 0, "nobody we know"); check.eq(by.voice, 9)
	for i = n + 1, #sent do check.eq(sent[i].name ~= "kh2sora_boss_ev", true, "no text with debug 0") end
	check.eq(has("^BOSS fx") == nil, true, "no log line with debug 0")
	inject = function() end
end)

check.run("plan 5 Task 4: a frame's events carry that frame's server time ft (3 KH2 frames in one tick)", function()
	local k = 0
	inject = function(run) k = k + 1; run.boss.events[#run.boss.events + 1] = { "voice", k, 0 } end
	local ft = _G.FrameTime
	_G.FrameTime = function() return 3.5 / 60 end -- a slow tick: 3 frames due, half a frame left over
	local n = #sent
	now = now + 3.5 / 60; think(fxBoss, 1)
	_G.FrameTime = ft
	local t = {}
	for _, m in ipairs(fxMsgs(n)) do for _, r in ipairs(m.recs) do if r.op == FxNet.OP.voice then t[r.cue] = r.t end end end
	check.eq(#t, 3)
	for i = 1, 3 do check.near(t[i], now - (0.5 + 3 - i) / 60 + 1 / 60, 1e-6, "frame " .. i) end
	inject = function() end
end)

check.run("plan 5 Task 4: 300 events in a tick = two messages, nothing dropped; one size line a second with debug", function()
	cv.kh2sora_debug_boss = "1"
	local ft = _G.FrameTime
	_G.FrameTime = function() return 2 / 60 end
	inject = function(run) for i = 1, 150 do run.boss.events[i] = { "voice", i, 0 } end end
	logs = {}
	local n = #sent
	now = now + 2 / 60; think(fxBoss, 1)
	local ms, got = fxMsgs(n), 0
	check.eq(#ms, 2); check.eq(#ms[1].recs, 255)
	for _, m in ipairs(ms) do for _, r in ipairs(m.recs) do if r.op == FxNet.OP.voice then got = got + 1 end end end
	check.eq(got, 300)
	inject = function(run) run.boss.events[1] = { "voice", 1, 0 } end
	_G.FrameTime = ft
	for _ = 1, 130 do now = now + 1 / 60; think(fxBoss, 1) end
	local lines = count("^BOSS fx net msgs=%d+ recs=%d+ bytes=%d+$")
	check.eq(lines >= 2 and lines <= 3, true, "lines in 2.2 s: " .. lines)
	inject = function() end
end)

check.run("he is heard when struck: cue 0 and 1 of his own bank in turn, 2 and 3 for a blow; an attack without a reaction, an immune hit, one who is out: nothing", function()
	cv.kh2sora_debug_boss = "0"
	local run, def = core.run, require("kh2sora.core.bosstest").def()
	def.seb = 777; KH2Sora.BossRegister("test", def)
	local function heard(from) local out = {}; for _, m in ipairs(fxMsgs(from)) do for _, r in ipairs(m.recs) do if r.op == FxNet.OP.se then out[#out + 1] = r.id end end end; return table.concat(out, " ") end
	local function by(p, react, power) KH2Sora.BossTakeHit(fxBoss, p, { power = power or 1, react = react }, nil, 0) end
	local n = #sent
	for i, react in ipairs({ 1, 3, 5, 12, 0, 2 }) do by(i % 2 == 0 and p2 or p1, react) end
	now = now + 1 / 60; think(fxBoss, 1)
	check.eq(heard(n), "777000 777001 777000 777001")
	n = #sent; by(p1, 4); by(p2, 3); by(p1, 15); now = now + 1 / 60; think(fxBoss, 1)
	check.eq(heard(n), "777002 777001 777002", "one count for both, whoever hits")
	n = #sent
	local peek8, at = core.Fight.peek8, run.fight.sheet_addr + 0x1AE
	core.Fight.peek8 = function(vm, a) return a == at and 0 or peek8(vm, a) end
	by(p1, 3); core.Fight.peek8 = peek8
	by(mkply(77, 5000, 0), 3)
	def.seb = nil; by(p1, 3)
	now = now + 1 / 60; think(fxBoss, 1)
	check.eq(heard(n), "", "immune; no fighter of his; a build that does not name his bank")
	def.seb, n = 777, #sent
	local on, sheet, karma = run.boss.motion.on, run.fight.sheet_addr, run.fight.karma
	local hp = require("kh2sora.core.bdxvm").peek(run.vm, sheet)
	run.boss.motion.on = setmetatable({ [27] = true }, { __index = on })
	check.eq(KH2Sora.BossTakeHit(fxBoss, p1, { power = 50, react = 3, revenge = 4 }, nil, 0), "safe", "nothing hits him in range 27: heard all the same, his karma grows")
	run.boss.motion.on = on
	check.eq(require("kh2sora.core.bdxvm").peek(run.vm, sheet), hp); check.eq(run.fight.karma, karma + 4)
	now = now + 1 / 60; think(fxBoss, 1); check.eq(heard(n):find("^77700[01]$") ~= nil, true, heard(n))
	def.seb = nil
end)

check.run("plan 5 Task 4: the finish's events carry fin.t0 + g / 60, on his body; a new fight's do not mix with them", function()
	cv.kh2sora_debug_boss = "0"
	local run
	local n0 = #sent
	core.run.boss.def.fx = { el = { [0] = { loop = true, total = 240, bound = true, bone = 120, flags = 581 } } } -- plan 5 Task 6
	for _ = 1, 400 do
		if has("^BOSS won") then break end
		KH2Sora.BossTakeHit(fxBoss, p1, { power = 50000 }, nil, 0)
		run = core.run
		think(fxBoss, 1)
	end
	check.eq(has("^BOSS won") ~= nil, true)
	local t0 = finishMsgs()[#finishMsgs()].w[2]
	run.boss.def.fx = nil
	-- one late tick over 110 scene frames; his object runs from g 104 (the freeze's end): an event in each frame it runs
	local k, real = 0, { update = core.Obj.update, tick = core.Obj.tick }
	for name, fn in pairs(real) do
		core.Obj[name] = function(o, ...)
			if name == "tick" or run.dead_act then k = k + 1; core.Obj.event(o, { "voice", 2000 + k, 0 }) end
			return fn(o, ...)
		end
	end
	if run.dead_act then core.Obj.tick = real.tick end
	now = t0 + 109.5 / 60 -- (the frame of 110 / 60 is made one ahead)
	think(fxBoss, 1)
	core.Obj.update, core.Obj.tick = real.update, real.tick
	local ms = fxMsgs(n0)
	local recs = {}
	for _, m in ipairs(ms) do check.eq(m.ent, 501); for _, r in ipairs(m.recs) do if r.t >= t0 - 1e-6 then recs[#recs + 1] = r end end end
	local t, n = {}, nil
	for _, r in ipairs(recs) do if r.op == FxNet.OP.voice then t[r.cue] = r.t end end
	check.near(t[1234], t0, 1e-6, "made at the kill: the finish's start")
	local burst = {}
	for _, r in ipairs(recs) do if r.op == FxNet.OP.death then burst[#burst + 1] = r end end
	check.eq(#burst, 1, "his death burst, once"); check.eq(burst[1].id, 0); check.near(burst[1].t, t0, 1e-6)
	check.eq(k, 6)
	for i = 1, 6 do check.near(t[2000 + i], t0 + (104 + i) / 60, 1e-6, "scene frame " .. 104 + i) end
	-- the next fight while his body finishes
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	local b2 = made[#made]
	b2.EntIndex = function() return 502 end
	inject = function(r2) r2.boss.events[1] = { "voice", 2, 0 } end
	core.Obj.event(run.boss, { "voice", 1, 0 })
	n = #sent
	b2:Think(); fxBoss:Think()
	local own = {}
	for _, m in ipairs(fxMsgs(n)) do for _, r in ipairs(m.recs) do if r.op == FxNet.OP.voice then own[m.ent] = r.cue end end end
	check.eq(own[502], 2); check.eq(own[501], 1)
	inject = function() end
	cmds.kh2sora_dbg_boss_end(p1)
end)

check.run("plan 5 Task 7: his hit plays the row's sound at that fighter on every client; -1 = none; a guarded one none", function()
	local Test = require("kh2sora.core.bosstest")
	local hurt0 = {}
	local function fight(se, how)
		local def = Test.def()
		def.tables.atkp[Test.ATKP].sound = se
		KH2Sora.BossRegister("test", def)
		for i, p in ipairs(players) do
			hurt0[i] = hurt0[i] or p.TakeDamageInfo
			p.hurt, p.alive = {}, true
			p.TakeDamageInfo = function(s, d) hurt0[i](s, d); if how then KH2Sora.BossAtk[how[1]] = how[2] end end
		end
		p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
		local b, n, hits, out = made[#made], #sent, 0, {}
		for _ = 1, 130 do now = now + 1 / 60; think(b, 1) end
		local who
		for _, p in ipairs(players) do hits = hits + #p.hurt; if #p.hurt > 0 then who = p end end
		for _, m in ipairs(fxMsgs(n)) do for _, r in ipairs(m.recs) do if r.op == FxNet.OP.se then out[#out + 1] = r end end end
		check.eq(hits, 1, "one swing, " .. #players .. " players")
		local c = Vector(b.nw.RingX, b.nw.RingY, b.nw.RingZ)
		cmds.kh2sora_dbg_boss_end(p1)
		return out, who, c
	end
	local out, who, c = fight(500005)
	check.eq(#out, 1); check.eq(out[1].id, 500005)
	local x, y = require("kh2sora.core.ring").to_gmod(c, out[1].x, out[1].y, out[1].z)
	check.near(x, who.pos.x, 0.01); check.near(y, who.pos.y, 0.01)
	check.eq(#fight(-1), 0, "none (all of Roxas' rows, DATA)"); check.eq(#fight(nil), 0, "no sound column")
	check.eq(#fight(500005, { "blocked", "window" }), 0, "guarded")
	check.eq(#fight(500005, { "refused", true }), 1, "invulnerable frames: KH2 plays it (EXE)")
	for i, p in ipairs(players) do p.TakeDamageInfo = hurt0[i] end
	cmds.kh2sora_dbg_boss_testscript(p1)
end)

check.run("plan 5 Task 4 fix 1: the switch going off mid-fight and mid-finish: nothing is sent any more", function()
	local function off() cv.kh2sora_feature_bosses = "0"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "1", "0") end
	local function silent(b, why)
		core.Obj.event(core.run.boss, { "voice", 1, 0 })
		local n = #sent
		for _ = 1, 5 do now = now + 1 / 60; b:Think() end
		check.eq(#fxMsgs(n), 0, why); check.eq(b.removed, true, why)
	end
	local function spawn()
		cv.kh2sora_feature_bosses = "1"
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
		return made[#made]
	end
	inject = function(r) r.boss.events[1] = { "voice", 2, 0 } end
	local b = spawn()
	local n = #sent
	now = now + 1 / 60; think(b, 1)
	check.eq(#fxMsgs(n), 1, "he was sending")
	off(); silent(b, "mid-fight")
	b = spawn()
	now = now + 1 / 60; think(b, 1)
	cv.kh2sora_feature_bosses = "0"; silent(b, "mid-fight, his own Think sees it first")
	b = spawn()
	logs = {}
	for _ = 1, 400 do
		if has("^BOSS won") then break end
		KH2Sora.BossTakeHit(b, p1, { power = 50000 }, nil, 0)
		n = #sent
		now = now + 1 / 60; think(b, 1)
	end
	check.eq(b.removed, false, "in the finish")
	check.eq(#fxMsgs(n), 1, "the finish was sending, in the very tick of the kill")
	off(); silent(b, "mid-finish")
	inject = function() end
	cv.kh2sora_feature_bosses = "1"
	players[3], players[4] = nil, nil
	fxRestore()
	cv.kh2sora_debug_boss = "1"
end)

-- a boss whose script takes a fighter into his capture 253 (300 GFR) on its frame `at`
local function heldBoss(name, at)
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = name, name
	def.captures = { [253] = { len = 300, loop_top = 300, rg = {} } }
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 },
		{ "push.d.wp", 8 }, { "push", at or 12 }, { "sub" }, { "bnez", "wait" },
		{ "syscall", 1, 3 }, { "pop.wp", 12 },
		{ "push.wp", 0 }, { "push.d.wp", 12 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 16 },
		"wait", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 0x80 })
	KH2Sora.BossRegister(name, def)
	p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { name, "story" })
	return made[#made]
end

check.run("anim 5: place = the pose's own moment at 66, 33 and 22 ticks: equal steps, no beat, the yaw too", function()
	local BD, Units = require("kh2sora.core.bossdraw"), require("kh2sora.core.units")
	local ft0 = _G.FrameTime
	for _, rate in ipairs({ 200 / 3, 33, 22 }) do
		local b, def = rootBoss("rooty" .. math.floor(rate), lin(3000, 3))
		local ok, err = pcall(function()
			_G.FrameTime = function() return 1 / rate end
			local base, last, lo, hi
			for i = 1, math.floor(2 * rate) do
				now = now + 1 / rate; b:Think()
				local rec = { slot = b.nw.MSlot, set = b.nw.MSet, start = b.nw.MStart, f0 = b.nw.MF0, speed = b.nw.MSpeed }
				if i > 6 then
					local off = b.pos.x - Units.khcm_to_u(3 * BD.frame(def, rec, now))
					base = base or off
					check.near(off, base, 1e-4, rate .. " tick " .. i)
					local d = last and b.pos.x - last
					if d then lo, hi = math.min(lo or d, d), math.max(hi or d, d) end
				end
				last = b.pos.x
			end
			check.near(hi - lo, 0, 1e-4, rate .. ": constant steps")
		end)
		_G.FrameTime = ft0
		cmds.kh2sora_dbg_boss_end(p1)
		if not ok then error(err, 0) end
	end
	-- turning: the same for the yaw
	local b, def = rootBoss("rootyaw", lin(3000, 0, 0.01))
	local ok, err = pcall(function()
		_G.FrameTime = function() return 0.7 / 60 end
		local base
		for i = 1, 100 do
			now = now + 0.7 / 60; b:Think()
			local rec = { slot = b.nw.MSlot, set = b.nw.MSet, start = b.nw.MStart, f0 = b.nw.MF0, speed = b.nw.MSpeed }
			if i > 8 then
				local off = (b.ang.y - math.deg(0.01 * BD.frame(def, rec, now)) + 180) % 360 - 180
				base = base or off
				check.near(off, base, 1e-3, "tick " .. i)
			end
		end
	end)
	_G.FrameTime = ft0
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

check.run("anim 5: no place in between across a warp: before it the old side, from its frame's tick the new place", function()
	local Units = require("kh2sora.core.units")
	local track = lin(3000, 0)
	for g = 60, 3000 do track.z[g] = 1000 end -- the root jumps 1000 cm in one frame
	local b = rootBoss("rootwarp", track)
	local ft0 = _G.FrameTime
	local ok, err = pcall(function()
		_G.FrameTime = function() return 0.7 / 60 end
		local x0 = b.pos.x
		local d, h = Units.khcm_to_u(1000), nil
		for i = 1, 140 do
			now = now + 0.7 / 60; b:Think()
			local x = b.pos.x - x0
			check.eq(math.abs(x) < 1e-3 or math.abs(x - d) < 1e-3, true, "tick " .. i .. ": " .. x)
			h = Ring.read(b, h)
			if x > 1 then check.eq(Ring.last(h, "cp") ~= nil, true) end
		end
		check.near(b.pos.x - x0, d, 1e-3)
	end)
	_G.FrameTime = ft0
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

-- live 2026-12-21: 7 of the 8 log lines with waiting frames were in the finish scene. In the fight every frame is made one KH2 frame
-- before its time, so the host's one tick behind always has the next one; the scene had no such lead
check.run("review 1a: the scene goes on from his last frame, one frame ahead as the fight: nobody who draws him a tick late has to wait", function()
	local ft0 = _G.FrameTime
	for _, T in ipairs({ 0.015, 0.03, 0.045 }) do
		for _, by in ipairs({ "hit", "strike" }) do -- between two thinks | in the middle of one
			local b = rootBoss("scene" .. by, lin(3000, 10))
			local ok, err = pcall(function()
				_G.FrameTime = function() return T end
				now = math.ceil(now / T) * T
				local h, last
				local function tick()
					now = now + T; b:Think()
					if b.removed then return end
					h = Ring.read(b, h)
					if not h[1] then return end
					check.eq(h[#h].t >= now - 1e-6 or last ~= nil and h[#h].t > last - 1e-3, true, ("tick %g: the newest frame is %.1f ms old"):format(T, (now - h[#h].t) * 1000))
				end
				for _ = 1, 40 do tick() end
				local n, a = #finishMsgs(), nil
				if by == "hit" then
					for _ = 1, 60 do KH2Sora.BossTakeHit(b, p1, { power = 90000 }, nil, 0) end
				else
					local real = core.Run.end_frame
					core.Run.end_frame = function(r) if not a then a = true; for _ = 1, 60 do core.Run.hit_boss(r, 1, 100000, 0, 0) end end return real(r) end
					while not a do tick() end
					core.Run.end_frame = real
				end
				for _ = 1, 2 do if #finishMsgs() == n then tick() end end -- (a tick may run no KH2 frame)
				check.eq(#finishMsgs(), n + 1, "beaten")
				local t0 = finishMsgs()[n + 1].w[2]
				last = t0 + 577 / 60 -- (the scene's end: nothing comes after it)
				check.eq(has("ERROR"), nil)
				local e
				while not b.removed do tick(); e = now end
				for i = 2, #h do check.near(h[i].t - h[i - 1].t, 1 / 60, 1e-3, "no frame is left out or comes twice, also at the kill") end
				check.near(h[#h].t, t0 + 577 / 60, 1e-3)
				check.eq(e - T >= t0 + 577 / 60 - 1e-6, true, "his body stays until the last frame has been drawn a tick late"); check.eq(e - T < t0 + 577 / 60 + T + 1e-6, true)
			end)
			_G.FrameTime = ft0
			if not b.removed then cmds.kh2sora_dbg_boss_end(p1) b.removed = true end
			if not ok then error(err, 0) end
		end
	end
end)

check.run("review 1a: beaten while he holds a fighter: he is let go in the drawn frame the scene begins in", function()
	local b = heldBoss("heldwin")
	local held
	for _ = 1, 40 do
		now = now + 1 / 60; b:Think()
		for _, p in ipairs({ p1, p2 }) do if (p.nw2.kh2sora_cap or 0) > 0 then held = p end end
		if held then break end
	end
	check.eq(held ~= nil, true)
	for _ = 1, 5 do now = now + 1 / 60; b:Think() end
	local n = #finishMsgs()
	for _ = 1, 60 do core.Run.hit_boss(core.run, held.id, 100000, 0, 0) end
	now = now + 1 / 60; b:Think()
	check.eq(#finishMsgs(), n + 1); check.eq(held.nw2.kh2sora_cap, 0)
	check.near(held.nw2.kh2sora_capon, finishMsgs()[n + 1].w[2], 1e-3)
	while not b.removed do now = now + 1 / 60; b:Think() end
end)

check.run("anim: beaten in the air, his body's place follows his object in the finish scene (a boss whose dead act lets him fall)", function()
	cv.kh2sora_debug_boss = "0"
	local b = rootBoss("fallwin", lin(3000, 0))
	for _ = 1, 5 do now = now + 1 / 60; b:Think() end
	local o = core.run.boss
	o.pos.y = -500
	core.Obj.sysjump(o, 0)
	now = now + 1 / 60; b:Think()
	local z = b.pos.z
	check.eq(z > 100, true, "up: " .. z)
	for _ = 1, 50 do -- (a hit's damage is capped)
		if o.pos.y > -300 then break end
		KH2Sora.BossTakeHit(b, p1, { power = 90000 }, nil, 0)
	end
	now = now + 1 / 60; b:Think()
	check.eq(has("^BOSS won") ~= nil and has("^BOSS finish by") ~= nil, true, "beaten up there: " .. table.concat(logs, " | "):sub(1, 400))
	z = b.pos.z
	check.eq(z > 100, true, "the scene starts in the air: " .. z)
	local h = Ring.read(b)
	for _ = 1, 420 do
		now = now + 1 / 60; b:Think(); if b.removed then break end; z = b.pos.z
		h = Ring.read(b, h)
		check.near(h[#h].z, z, 1e-6, "the clients get the same places, frame by frame")
		check.near(h[#h].t, now, 1 / 60 + 1e-6)
	end
	check.eq(z < 40, true, "came down: " .. z)
	cv.kh2sora_debug_boss = "1"
end)

-- what a fighter sees is what he hits (sv_combat.lua seenBox): his box is moved to where the attacker's client drew him
check.run("boss clock: BossSeen = his place at the attacker's drawn time; never longer ago than his ping allows", function()
	local Units = require("kh2sora.core.units")
	local BC = require("kh2sora.core.bossclock")
	local b = rootBoss("seen", lin(3000, 10))
	local ft0, T = _G.FrameTime, 0.015
	_G.engine = { TickInterval = function() return T end, TickCount = function() return math.floor(now / T + 0.5) end }
	local ok, err = pcall(function()
		_G.FrameTime = function() return T end
		now = math.ceil(now / T) * T
		for _ = 1, 80 do now = now + T; b:Think() end
		local v = Units.khcm_to_u(10) * 60 -- u/s, along +x
		local tc = engine.TickCount()
		local host, far = p1, p2
		far.ping, far.info = 150, { cl_updaterate = 66 }
		-- the next tick's command: his client drew him one tick (the host) / two snapshots behind the tick it names
		now = now + T
		local d = KH2Sora.BossSeen(host, b, tc + 1)
		check.near(d.x, 0, v * 0.017, "host: the newest there is"); check.eq(math.abs(d.y) < 1e-6, true)
		d = KH2Sora.BossSeen(far, b, tc + 1 - 10)
		check.near(d.x, -v * (10 * T + BC.base(T, 66, false) - 2 * T), v * 0.001, "where that client drew him")
		check.eq(KH2Sora.BossSeen(far, b, tc - 40), nil, "a tick too old to be his: his place now")
		far.ping = 0
		check.eq(KH2Sora.BossSeen(far, b, tc - 25), nil)
		check.eq(KH2Sora.BossSeen(far, b, tc + 900) ~= nil, true, "a tick that is not yet = now")
		-- review I1: no setting of his takes him farther back than his ping + 0.2 s and sv_maxunlag, the wait of his own clock included
		far.ping = 0
		for _, rate in ipairs({ 1, 10, 0.001 }) do
			far.info = { cl_updaterate = rate }
			for back = 0, 40 do
				local s = KH2Sora.BossSeen(far, b, tc + 1 - back)
				if s then check.eq(-s.x <= v * (0.2 + 1 / 60), true, "rate " .. rate .. ", " .. back .. " ticks: " .. -s.x / v * 1000 .. " ms") end
			end
			d = KH2Sora.BossSeen(far, b, tc + 1)
			check.eq(d ~= nil and -d.x <= v * (BC.MAX + 1 / 60), true, "rate " .. rate)
		end
		far.info = { cl_updaterate = 66 }
		cv.sv_maxunlag = "0.05"
		check.eq(KH2Sora.BossSeen(far, b, tc + 1 - 4), nil, "sv_maxunlag"); check.eq(KH2Sora.BossSeen(far, b, tc + 1) ~= nil, true)
		cv.sv_maxunlag = nil
		-- review I3: he says how far behind he draws (it grows on a bad line); the server takes it between its own number and MAX
		local function says(ms) inmsg = { ms }; recv.kh2sora_boss_lag(8, far) end
		local function back() return -KH2Sora.BossSeen(far, b, tc + 1).x / v end
		local own = back()
		says(90); check.near(back() - own, 0.06, 0.001)
		says(255); check.near(back() - own, BC.MAX - 2 * T, 0.001, "at most MAX")
		says(1); check.near(back(), own, 1e-6, "at least its own")
		says(90); host.kh2sora_bosslag = 0.09
		check.near(KH2Sora.BossSeen(host, b, tc + 1).x, 0, v * 0.017, "the host has no wait to tell")
		host.kh2sora_bosslag, far.kh2sora_bosslag = nil, nil
		local l = { "x" }
		check.eq(KH2Sora.BossNear(host, l)[2], b); check.eq(#KH2Sora.BossNear(host, l), 2, "once")
	end)
	_G.FrameTime = ft0; p2.ping, p2.info, _G.engine = nil, nil, nil
	cmds.kh2sora_dbg_boss_end(p1)
	check.eq(KH2Sora.BossSeen(p1, b, 1), nil, "no fight")
	if not ok then error(err, 0) end
end)

-- p242 carries his body 27 m up while he stays where he is: the box goes with the body, then as well
check.run("boss clock: BossSeen takes the body's own way too, as that client saw it", function()
	local n = 3000
	local body = { x = {}, y = {}, z = {} }
	for g = 0, n do body.x[g], body.y[g], body.z[g] = 0, 25.4 * g, 0 end -- 10 u up a frame
	local b = rootBoss("seenbody", nil, { [201] = { len = n, loop_top = n, body = body } })
	local ft0, T = _G.FrameTime, 0.015
	_G.engine = { TickInterval = function() return T end, TickCount = function() return math.floor(now / T + 0.5) end }
	b.HULL_MIN, b.HULL_MAX = Vector(-16, -16, 0), Vector(16, 16, 72)
	function b:SetCollisionBounds(a) self.mins = a end
	function b:OBBMins() return self.mins end
	local ok, err = pcall(function()
		_G.FrameTime = function() return T end
		now = math.ceil(now / T) * T
		for _ = 1, 60 do now = now + T; b:Think() end
		p2.ping, p2.info = 150, { cl_updaterate = 66 }
		local tc = engine.TickCount()
		local d = KH2Sora.BossSeen(p2, b, tc - 10)
		check.near(d.x, 0, 1e-6); check.near(d.z, -11 * T * 600, 25, "600 u/s up, 11 ticks ago")
	end)
	_G.FrameTime = ft0; p2.ping, p2.info, _G.engine = nil, nil, nil
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

-- D-BOSS-47 (user 2026-12-22: "stays standing there for a few seconds, or until you respawn, and then leaves"). KH2 runs on to the game over screen
-- a boss whose act plays motion 201 (90 GFR), then pushes itself again; an attack of his covers the whole ring
local function winner(name, code)
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = name, name
	if code then def.bdx = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 }) end
	def.motions = { [0] = { len = 60, loop_top = 0 }, [201] = { len = 90, loop_top = 90 }, [1] = { len = 40, loop_top = 0 } }
	KH2Sora.BossRegister(name, def)
	p1.pos, p2.pos, p1.alive, p2.alive, p1.sora, p2.sora = Vector(100, 0, 0), Vector(-100, 0, 0), true, true, true, true
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { name, "story" })
	return made[#made], def
end

check.run("he won: he stays 252 GFR, out of the fight, then goes; two fighters: only after the last one", function()
	local b = winner("w1")
	run(b, 30)
	falls(p1); run(b, 5); check.eq(b.removed, false); check.eq(has("^BOSS leave"), nil, "one is still in")
	back(p1); run(b, 5); check.eq(b.removed, false, "back while the other fights: nothing")
	falls(p2); run(b, 1)
	check.eq(has("^BOSS lost$") ~= nil, true); check.eq(has("^BOSS leave slot=") ~= nil, true); check.eq(b.removed, false)
	check.eq(KH2Sora.BossCanHit(p1, b), false, "nobody hits him"); check.eq(b.kh2sora_done, true)
	check.eq(b.nw.BodyBits % 8, 7, "no lock-on, no auto target, no body")
	check.eq(p1.nw2.kh2sora_boss, NULL); check.eq(p2.nw2.kh2sora_boss, NULL, "no bar, the ring open")
	local n, h1, h2 = 0, #p1.hurt, #p2.hurt
	p2.alive = true -- (somebody stands in his attacks: they meet nobody)
	while not b.removed and n < 400 do run(b, 1); n = n + 1 end
	check.eq(n >= 250 and n <= 254, true, "gone after " .. n); check.eq(#p1.hurt, h1); check.eq(#p2.hurt, h2)
	check.eq(has("^BOSS leave end why=time$") ~= nil, true); check.eq(b.nw.MSlot, 0, "he stood")
end)

check.run("he won: gone with the first of his fighters who is back; somebody else's spawn changes nothing; back in the same frame: at once", function()
	local b = winner("w2")
	run(b, 30); falls(p1); falls(p2); run(b, 20); check.eq(b.removed, false)
	back(Player(3) or mkply(3, 5000, 0)); check.eq(b.removed, false, "no fighter of his")
	back(p2); check.eq(b.removed, true); check.eq(has("^BOSS leave end why=respawn$") ~= nil, true)
	b = winner("w2")
	run(b, 30); falls(p1); falls(p2); back(p1); run(b, 1)
	check.eq(b.removed, true, "he fell and was back before the next think"); check.eq(has("^BOSS leave slot"), nil)
end)

check.run("D-BOSS-83: a fighter of his is down (sv_soradown.lua): out from the blow on; the last one: he runs slowly, then goes as before", function()
	local b = winner("w4", { -- plays 201 once, 90 GFR long
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 }, "rest", { "halt" }, { "b", "rest" } })
	run(b, 30)
	check.eq(KH2Sora.BossFighter(p1), "w4"); check.eq(KH2Sora.BossFighter(Player(3)), nil, "a watcher")
	KH2Sora.BossDown(p1, now)
	check.eq(has("^BOSS out 1 dead$") ~= nil, true); check.eq(KH2Sora.BossFighter(p1), nil); check.eq(p1.nw2.kh2sora_boss, NULL)
	run(b, 5); check.eq(has("^BOSS lost"), nil, "p2 fights on"); check.eq(b.nw.Slow or 0, 0, "at normal speed")
	local t0 = now -- 35 of its 90 GFR
	KH2Sora.BossDown(p2, t0); run(b, 1)
	check.eq(has("^BOSS leave slot=201") ~= nil, true)
	check.near(b.nw.Slow, t0, 2 / 60, "his effects on every screen (cl_bossfx.lua)")
	run(b, 30); check.eq(b.nw.MSlot, 201); check.near(b.nw.MSpeed, 0.1, 1e-9)
	run(b, 200); check.eq(b.nw.MSlot, 201, "his motion is not over: 35 + 31 of its 90")
	local n = 0
	while not b.removed and n < 60 do run(b, 1); n = n + 1 end
	check.eq(n >= 15 and n <= 25, true, "gone at 252: " .. n); check.eq(has("ERROR"), nil)
	b = winner("w4"); p1.nw2.kh2sora_down = now; b.removed = true; hooks["EntityRemoved/kh2sora_boss"](b)
	b = winner("w4"); check.eq(KH2Sora.BossFighter(p1), nil, "one who is down is in no new fight"); check.eq(KH2Sora.BossFighter(p2), "w4")
	p1.nw2.kh2sora_down = nil; cmds.kh2sora_dbg_boss_end(p1)
end)

check.run("D-BOSS-83, review: he stays while one of his fighters is still down: the other is back, or leaves the server, or is out some other way", function()
	local b = winner("w5")
	run(b, 30)
	KH2Sora.BossDown(p1); run(b, 60); KH2Sora.BossDown(p2); p2.nw2.kh2sora_down = now; run(b, 60)
	p1.alive = false; back(p1); check.eq(b.removed, false, "p2 is still down")
	run(b, 20); p2.nw2.kh2sora_down = nil; back(p2); check.eq(b.removed, true); check.eq(has("^BOSS leave end why=respawn$") ~= nil, true)
	for _, how in ipairs({ "left", "model" }) do
		b = winner("w5"); run(b, 30)
		KH2Sora.BossDown(p1); p1.nw2.kh2sora_down = now; run(b, 60)
		if how == "left" then hooks["PlayerDisconnected/kh2sora_boss"](p2) else p2.sora = false end
		run(b, 2); check.eq(b.removed, false, how); check.eq(has("^BOSS leave slot=") ~= nil, true); check.eq(has("ERROR"), nil)
		p2.sora = true
		run(b, 180); check.eq(b.removed, false, "his killer is there when he dies")
		p1.nw2.kh2sora_down = nil; back(p1); check.eq(b.removed, true)
	end
	b = winner("w5"); run(b, 30) -- the first is back between the last one's fall and the next think
	KH2Sora.BossDown(p1); KH2Sora.BossDown(p2); p2.nw2.kh2sora_down = now; back(p1); run(b, 1); check.eq(b.removed, false)
	p2.nw2.kh2sora_down = nil; back(p2); check.eq(b.removed, true)
end)

check.run("he won: a new boss, the switch, a cleanup, a last fighter who only left: he goes at once", function()
	local b = winner("w3")
	run(b, 30); falls(p1); falls(p2); run(b, 10); check.eq(b.removed, false)
	local c = winner("w3b"); check.eq(b.removed, true); check.eq(c.removed, false); check.eq(has("^BOSS leave end why=spawn$") ~= nil, true)
	run(c, 30); falls(p1); falls(p2); run(c, 10); check.eq(c.removed, false)
	cv.kh2sora_feature_bosses = "0"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "1", "0"); check.eq(c.removed, true)
	cv.kh2sora_feature_bosses = "1"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "0", "1")
	b = winner("w3")
	run(b, 30); falls(p1); falls(p2); run(b, 10); logs = {}
	b.removed = true; hooks["EntityRemoved/kh2sora_boss"](b) -- cleanup, the remover tool
	check.eq(has("ERROR"), nil); back(p1); check.eq(has("^BOSS leave end"), nil)
	b = winner("w3")
	run(b, 30); falls(p1); p2.sora = false; run(b, 1); check.eq(b.removed, true, "the last one became somebody else"); p2.sora = true
	b = winner("w3")
	run(b, 30); falls(p1); hooks["PlayerDisconnected/kh2sora_boss"](p2); run(b, 1); check.eq(b.removed, true, "or left the server")
	back(p1); back(p2)
end)

-- bossodd work round 3: the balls on his bones, at his place, turn and pose of that moment (core/bossbody.lua)
check.run("BossBalls: his balls now, and as the attacker's client drew him: place, turn and the motion's own frame", function()
	local Units = require("kh2sora.core.units")
	local BC = require("kh2sora.core.bossclock")
	local U = Units.khcm_to_u
	local n, hurt = 3000, {}
	for g = 0, n do hurt[g * 3], hurt[g * 3 + 1], hurt[g * 3 + 2] = 0, g, 50 end -- one ball, 50 cm ahead of him, 1 cm up a frame
	local b, def = rootBoss("balls", lin(n, 10), { [201] = { len = n, loop_top = n, root = lin(n, 10), hurt = hurt } })
	check.eq(KH2Sora.BossBalls(b), nil, "a boss without rows (an old build): the hull")
	cmds.kh2sora_dbg_boss_end(p1)
	def.hurt = { { bone = "b001", r = 25 } }
	KH2Sora.BossRegister("balls", def); now = now + 2; cmds.kh2sora_boss_spawn(p1, nil, { "balls", "story" }); b = made[#made]
	local ft0, T = _G.FrameTime, 0.015
	_G.engine = { TickInterval = function() return T end, TickCount = function() return math.floor(now / T + 0.5) end }
	local ok, err = pcall(function()
		_G.FrameTime = function() return T end
		now = math.ceil(now / T) * T
		for _ = 1, 80 do now = now + T; b:Think() end
		local l = KH2Sora.BossBalls(b)
		check.eq(#l, 1); check.near(l[1].r, U(25), 1e-9)
		check.near(l.place.x, b.pos.x, U(10), "his place now")
		check.near(l[1].x, l.place.x + U(50), 1e-6, "ahead of him (yaw 0)"); check.near(l[1].y, l.place.y, 1e-6)
		p2.ping, p2.info = 150, { cl_updaterate = 66 }
		local tc, back = engine.TickCount(), 10 * T + BC.base(T, 66, false) - 2 * T
		now = now + T
		local s = KH2Sora.BossBalls(b, p2, tc + 1 - 10)
		check.near(l[1].x - s[1].x, U(10) * 60 * back, U(10) * 1.1, "where that client drew him")
		check.near((l[1].z - s[1].z) / U(1), 60 * back, 1.1, "in the pose it drew him in")
		check.near(s.place.x - b.pos.x, KH2Sora.BossSeen(p2, b, tc + 1 - 10).x, 1e-6, "the same moment as BossSeen")
		check.near(KH2Sora.BossBalls(b, p2, tc - 60)[1].x, l[1].x, U(10) * 1.1, "a tick too old: now")
		local t = KH2Sora.BossTarget({ ent = b, mn = 1 }, function(v) return { x = v.x, y = v.y, z = v.z } end)
		check.near(t.balls[1].r, 25, 1e-9); check.near(t.balls[1].pos.x, KH2Sora.BossBalls(b)[1].x, 1e-9)
		check.eq(KH2Sora.BossBalls(p1), nil, "not him")
	end)
	_G.FrameTime = ft0; p2.ping, p2.info, _G.engine = nil, nil, nil
	cmds.kh2sora_dbg_boss_end(p1)
	check.eq(KH2Sora.BossBalls(b), nil, "no fight")
	if not ok then error(err, 0) end
end)

-- EXE (+0x24) -> EXE: the struck ball's own argument picks the flinch
check.run("BossTakeHit: the ball he is hit on picks the flinch: 10 / 11 from the front, 12 / 13 from behind; two fighters", function()
	local m = { [201] = { len = 3000, loop_top = 3000 }, [0] = { len = 100, loop_top = 0 } }
	for s = 10, 13 do m[s] = { len = 58, loop_top = 58 } end
	local b, def = rootBoss("args", nil, m)
	cmds.kh2sora_dbg_boss_end(p1)
	def.motions_exact, def.btl_bits = true, 2
	local function go(hurt, ball, p, want)
		def.hurt = hurt
		KH2Sora.BossRegister("args", def); now = now + 2; cmds.kh2sora_boss_spawn(p1, nil, { "args", "story" }); b = made[#made]
		p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0) -- yaw 0 = he looks along +x
		for _ = 1, 3 do now = now + 1 / 60; b:Think() end
		logs = {}
		KH2Sora.BossTakeHit(b, p, { power = 1, react = 3, ks1 = 0 }, nil, "t", nil, ball)
		now = now + 1 / 60; b:Think()
		check.eq(b.nw.MSlot, want, "ball " .. tostring(ball) .. " " .. table.concat(logs, " | "))
		cmds.kh2sora_dbg_boss_end(p1)
	end
	local new, old = {}, {}
	for i, a in ipairs({ 0, 1, 1, 1, 0 }) do new[i] = { bone = "b", r = 25, arg = a }; old[i] = { bone = "b", r = 25 } end
	for i, w in ipairs({ 10, 11, 11, 11, 10 }) do go(new, i, p1, w); go(new, i, p2, w + 2) end
	go(new, nil, p1, 10); go(new, 0, p1, 10); go(old, 2, p1, 10); go(nil, 2, p1, 10)
end)

check.run("review I4: a hold's times are those of its own KH2 frame, also when that is not the tick's last", function()
	local savedFT, seen = _G.FrameTime, 0
	_G.FrameTime = function() return 3 / 60 end -- 3 frames a tick
	local ok, err = pcall(function()
		for lead = 0, 2 do
			local b, held = heldBoss("holdframe", 12 + lead), nil
			for _ = 1, 12 do
				now = now + 3 / 60; b:Think()
				for _, p in ipairs({ p1, p2 }) do if (p.nw2.kh2sora_cap or 0) > 0 then held = p end end
				if held then break end
			end
			check.eq(held ~= nil, true, table.concat(logs, " | "):sub(1, 500))
			local before = math.floor((now + 1 / 60 - held.nw2.kh2sora_capon) * 60 + 0.01) -- frames of that tick after it
			check.eq(before >= 0 and before <= 2, true, tostring(before))
			seen = seen + 10 ^ before
			cmds.kh2sora_dbg_boss_end(p1)
			check.eq(held.nw2.kh2sora_capat.z < -5e5, true, "no place of his stays behind")
		end
	end)
	_G.FrameTime = savedFT
	if not ok then error(err, 0) end
	check.eq(seen, 111, "once on each of a tick's three frames")
end)

check.run("the sync probe: his place at the mark itself, from the frames the clients get", function()
	cv.kh2sora_debug_boss = "1"
	local b = rootBoss("probe", lin(3000, 10))
	local ft0, h = _G.FrameTime, nil
	local ok, err = pcall(function()
		_G.FrameTime = function() return 0.7 / 60 end
		local n = 0
		for _ = 1, 200 do
			logs = {}
			now = now + 0.7 / 60; b:Think(); h = Ring.read(b, h)
			local l = has("^ACTOR side=sv") or ""
			local x, t = l:match("pos=([%-%d.]+),.- t=([%d.]+) span=%d+$")
			if x then
				n = n + 1
				check.near(tonumber(x), (require("kh2sora.core.bossclock").at(h, tonumber(t))), 0.06)
			else
				check.eq(l, "", "no speed to excuse a difference")
			end
		end
		check.eq(n >= 2, true, "lines: " .. n)
	end)
	_G.FrameTime = ft0
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

check.run("the sync probe: the motion of the mark itself, not one that begins a KH2 frame later (his frames are stamped up to one ahead)", function()
	cv.kh2sora_debug_boss = "1"
	local BossObj = require("kh2sora.core.bossobj")
	local b = rootBoss("probe2", nil, { [201] = { len = 60, loop_top = 0 }, [202] = { len = 60, loop_top = 0 } })
	local ft0 = _G.FrameTime
	local ok, err = pcall(function()
		_G.FrameTime = function() return 0.9 / 60 end
		local recs, n, ahead = {}, 0, 0
		for i = 1, 600 do
			logs = {}
			if i % 2 == 0 then BossObj.motion_start(core.run.boss, i % 4 == 0 and 201 or 202, 0, 0) end
			now = now + 0.9 / 60; b:Think()
			if b:GetMStart() and (#recs == 0 or recs[#recs][1] ~= b:GetMStart()) then recs[#recs + 1] = { b:GetMStart(), b:GetMSlot() } end
			local slot, t = (has("^ACTOR side=sv") or ""):match("slot=(%d+) .- t=([%d.]+) span=")
			if slot then
				local want
				for _, r in ipairs(recs) do if r[1] <= tonumber(t) + 1e-6 then want = r[2] else ahead = ahead + 1 end end
				if want then n = n + 1; check.eq(tonumber(slot), want, "at " .. t) end
			end
		end
		check.eq(n >= 10, true, "lines: " .. n); check.eq(ahead > 0, true, "some began just after a mark")
	end)
	_G.FrameTime = ft0
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

check.run("fix round 1, M5: the atkp row's own strengths reach his blow (up 3, out 45)", function()
	local b = rootBoss("strong", nil, { [0] = { len = 60, loop_top = 0 }, [201] = { len = 60, loop_top = 0 }, [16] = { len = 28, loop_top = 8 }, [17] = { len = 80, loop_top = 80 },
		[18] = { len = 28, loop_top = 8 }, [19] = { len = 80, loop_top = 80 } })
	now = now + 1 / 60; b:Think()
	local o = core.run.boss
	o.def.motions_exact = true
	KH2Sora.BossTakeHit(b, p1, { power = 1, react = 7, ks1 = 3, ks2 = 45 }, nil, 0)
	check.eq(o.blow ~= nil, true); check.eq(o.blow.vy, 3); check.eq(o.blow.vxz, 45)
	cmds.kh2sora_dbg_boss_end(p1)
end)

check.run("fix round 1, M1: kh2sora_dbg_boss_act waits until he is on the ground", function()
	local b = rootBoss("actwait", lin(3000, 0))
	now = now + 1 / 60; b:Think()
	local o, A2 = core.run.boss, {}
	local real = core.Obj.act_engine
	core.Obj.act_engine = function(_, n) A2[#A2 + 1] = n; return true end
	local ok, err = pcall(function()
		o.pos.y = -100; core.Obj.sysjump(o, 0)
		cmds.kh2sora_dbg_boss_act(p1, nil, { "atk_x" })
		check.eq(#A2, 0, "in the air: not yet"); check.eq(has("^BOSS dbg act atk_x waits") ~= nil, true)
		for _ = 1, 60 do now = now + 1 / 60; b:Think() end
		check.eq(table.concat(A2, ","), "atk_x", "once, after the landing")
		cmds.kh2sora_dbg_boss_act(p1, nil, { "atk_y" })
		check.eq(A2[2], "atk_y", "on the ground: at once")
	end)
	core.Obj.act_engine = real
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

-- our notes (decided, 2026-12-21): nobody could touch him or lock on to him. sh_move.lua gives his share of a push here; his
-- state for the others is networked (core/actor.lua's bits)
check.run("a fighter's push moves his object by his share on his next frames, 1, 3 and 4 of them at once; not over the ring", function()
	local Units = require("kh2sora.core.units")
	check.eq(KH2Sora.BossShove ~= nil, true)
	local b = rootBoss("shoved", lin(3000, 0))
	local ok, err = pcall(function()
		for _ = 1, 3 do now = now + 1 / 60; b:Think() end
		local p = b.pos
		for _, n in ipairs({ 1, 3, 4 }) do
			for _ = 1, n do check.eq(KH2Sora.BossShove(b, 2, -1), true) end
			for _ = 1, 3 do now = now + 1 / 60; b:Think() end
			check.near(b.pos.x - p.x, 2 * n, 1e-6, "x " .. n); check.near(b.pos.y - p.y, -n, 1e-6, "y " .. n)
			check.near(b.pos.z, p.z, 1e-6)
			p = b.pos
		end
		KH2Sora.BossShove(b, 5000, 0)
		for _ = 1, 3 do now = now + 1 / 60; b:Think() end
		check.eq(b.pos.x <= 901, true, "the ring's wall: " .. b.pos.x)
		check.eq(KH2Sora.BossShove({}, 1, 1), false, "another entity")
	end)
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
	check.eq(KH2Sora.BossShove(b, 1, 1), false, "no fight")
end)

check.run("his state bits are networked when they change: flags, a warp's tick, his body in the finish scene", function()
	local Actor = require("kh2sora.core.actor")
	local b = rootBoss("bits", lin(3000, 0))
	local function tick() now = now + 1 / 60; b:Think() end
	tick(); tick()
	check.eq(b.nw.BodyBits or 0, 0)
	local o = core.run.boss
	core.Obj.set_flag(o, 2); tick(); check.eq(b.nw.BodyBits, Actor.FIXED)
	local n = b.sets.BodyBits
	tick(); tick(); check.eq(b.sets.BodyBits, n, "only a change is sent")
	core.Obj.reset_flag(o, 2); core.Obj.set_flag(o, 5); tick(); check.eq(b.nw.BodyBits, Actor.NOLOCK)
	core.Obj.reset_flag(o, 5); o.warped = true; tick(); check.eq(b.nw.BodyBits, Actor.NOBODY, "the warp's own tick"); tick(); check.eq(b.nw.BodyBits, 0)
	for _ = 1, 100 do if b.notsolid then break end KH2Sora.BossTakeHit(b, p1, { power = 90000 }, nil, 0); tick() end
	check.eq(b.notsolid, true); check.eq(b.nw.BodyBits, Actor.NOLOCK + Actor.NOAUTO, "beaten: his body still pushes (EXE do not ask his HP; D-BOSS-75)")
	check.eq(p1.nw2.kh2sora_boss, NULL, "no longer anybody's target")
	for _ = 1, 420 do if b.removed then break end tick() end
end)

check.run("review I1: the fight's own radius is networked before he spawns; the ConVar changing mid-fight does not touch it", function()
	local b = rootBoss("radius", lin(3000, 0))
	local ok, err = pcall(function()
		check.eq(b.born.RingR, 900, "with his first snapshot"); check.eq(b.sets.RingR, 1)
		cv.kh2sora_boss_ring = "300"
		for _ = 1, 5 do now = now + 1 / 60; b:Think() end
		check.eq(b.nw.RingR, 900); check.eq(b.sets.RingR, 1)
		p1.pos = Vector(700, 0, 0); now = now + 1 / 60; b:Think()
		check.near(p1.pos.x, 700, 1e-6, "his Think holds the same ring")
	end)
	cv.kh2sora_boss_ring = "900"
	cmds.kh2sora_dbg_boss_end(p1)
	if not ok then error(err, 0) end
end)

check.run("D-BOSS-55: his weapons hang on in his end scene while their player is in it, then go; any other end: at once", function()
	local F, def = require("lib.bossally_fix"), require("kh2sora.core.bosstest").def()
	def.name, def.label, def.part, def.ally = "blades2", "Blades test", 500, F.fight().ally_def -- (the test boss's script: he has a sheet)
	KH2Sora.BossRegister("blades2", def)
	local calls, owner, run, given = {}, nil, nil, nil
	local tr = {}
	for g = 0, 900 do tr[g * 3], tr[g * 3 + 1], tr[g * 3 + 2] = 0, 90, 0 end
	def.ally.word = 104 -- (a word his script leaves alone)
	def.hurt = { { bone = "b001", r = 25, arg = 0 } } -- the balls he is hit on
	def.motions = { [0] = { len = 900, loop_top = 0, hurt = tr } }
	local real = _G.include
	local G = { make = function(f) if f.name ~= "blades2" then error("no entity") end; f.ally = {} end, motion = function() return 0, 0, true end, tick = function() end,
		frame = function(f, _, balls) run, given = f.run, type(balls) == "table" and #balls or balls; return {} end,
		owner = function() return owner end, scene = function(_, g) calls[#calls + 1] = g; return true end,
		gone = function(f) calls[#calls + 1] = "gone"; f.ally = nil end }
	_G.include = function(p) if p == "kh2sora/sv_bossally.lua" then return function() return G end end; return real(p) end
	for _, how in ipairs({ "time", "dead", "again", "nobody", "off" }) do
		logs, calls, owner = {}, {}, how ~= "nobody" and p1 or nil
		p1.pos = Vector(100, 0, 0); p1.alive = true
		cmds.kh2sora_boss_spawn(p1, nil, { "blades2", "story" })
		local b = made[#made]
		now = now + 1 / 60; b:Think()
		-- (Data Axel plan Task 7) his Keyblades get the balls he is hit on while they fight for somebody, else none are worked out
		local VM = require("kh2sora.core.bdxvm")
		require("kh2sora.core.bossobj").motion_start(run.boss, 0, 0, 0)
		for _, on in ipairs({ false, true, false }) do
			VM.poke(run.vm, VM.WORK + def.ally.word, VM.WORK + 0x900); VM.poke(run.vm, VM.WORK + 0x900 + 64, on and 1 or 0)
			for _ = 1, 3 do now = now + 1 / 60; b:Think() end
			check.eq(given, on and 1 or nil, "the ally on: " .. tostring(on))
		end
		if how == "off" then
			cmds.kh2sora_dbg_boss_end(p1); check.eq(table.concat(calls, ","), "gone")
		else
			for _ = 1, 400 do if has("^BOSS won") then break end KH2Sora.BossTakeHit(b, p1, { power = 90000 }, nil, 0); now = now + 1 / 60; b:Think() end
			check.eq(has("^BOSS won") ~= nil, true, how .. table.concat(logs, "|"))
			if how == "nobody" then check.eq(calls[1], "gone", "none was fighting for anybody")
			else
				check.eq(calls[1], 0)
				for _ = 1, 100 do now = now + 1 / 60; b:Think() end
				check.eq(calls[#calls] ~= "gone" and calls[#calls] >= 99, true)
				if how == "dead" or how == "again" then
					hooks["PlayerDeath/kh2sora_boss_finish"](p1)
					if how == "again" then p1:SetNW2Float("kh2sora_finish", now) end -- he is in another boss's scene already
					now = now + 1 / 60; b:Think(); check.eq(calls[#calls], "gone")
				end
			end
			for _ = 1, 700 do if b.removed then break end now = now + 1 / 60; b:Think() end
			check.eq(b.removed, true); check.eq(calls[#calls], "gone")
			local n = 0
			for _, c in ipairs(calls) do if c == "gone" then n = n + 1 end end
			check.eq(n, 1, how)
		end
		check.eq(has("^BOSS ERROR"), nil, how .. table.concat(logs, "|"))
	end
end)

check.run("D-BOSS-55: his weapons cannot be made: one line, and the fight goes on without them", function()
	local F, def = require("lib.bossally_fix"), require("kh2sora.core.bosstest").def()
	def.name, def.label, def.bdx = "blades", "Blades test", F.BYTES
	def.part, def.ally = 500, F.fight().ally_def
	KH2Sora.BossRegister("blades", def)
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "blades", "data" }) -- (the parts above: an error)
	local b = made[#made]
	check.eq(has("^BOSS no blades: ") ~= nil, true, table.concat(logs, " | "))
	for _ = 1, 30 do now = now + 1 / 60; b:Think() end
	check.eq(b.removed, false, table.concat(logs, " | ")); check.eq(p1.nw2.kh2sora_boss, b)
	check.eq(has("^BOSS ERROR"), nil)
	cmds.kh2sora_dbg_boss_end(p1)
	check.eq(b.removed, true); check.eq(has("^BOSS ERROR"), nil)
end)

check.run("a hit on the one he holds: not while his motion cannot be hit (range 27); a blow lets him go at once, a push does not (D-BOSS-21)", function()
	local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local def = t7b_def(A, BossTest)
	def.name, def.label = "held", "Held test"
	def.captures = { [253] = { len = 90, loop_top = 90, rg = { { 13, 0, -1, {} }, { 27, 0, 20, {} } } } }
	KH2Sora.BossRegister("held", def)
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	p1.alive, p2.alive, p1.sora, p2.sora = true, true, true, true
	logs = {}
	cmds.kh2sora_boss_spawn(p1, nil, { "held", "data" })
	local b = made[#made]
	now = now + 1 / 60; b:Think()
	local held = (p1.nw2.kh2sora_cap or 0) > 0 and p1 or p2
	local other = held == p1 and p2 or p1
	check.eq(held.nw2.kh2sora_cap, 253, table.concat(logs, " | "))
	check.eq(KH2Sora.BossHitHeld(other, false), nil, "not held: as ever")
	check.eq(KH2Sora.BossHitHeld(held, true), "refused"); check.eq(KH2Sora.BossHitHeld(held, false), "refused"); check.eq(held.nw2.kh2sora_cap, 253)
	for _ = 1, 30 do now = now + 1 / 60; b:Think() end
	check.eq(KH2Sora.BossHitHeld(held, true), "held"); check.eq(held.nw2.kh2sora_cap, 253, "a push: held on")
	check.eq(KH2Sora.BossHitHeld(held, false), "free")
	check.eq(held.nw2.kh2sora_cap, 0, "before his next move"); check.eq(KH2Sora.BossHolding(held), false)
	check.near(held.nw2.kh2sora_capon, now, 2 / 60, "the clients let go at this moment")
	check.eq(KH2Sora.BossHitHeld(held, false), nil)
	for _ = 1, 10 do now = now + 1 / 60; b:Think() end
	check.eq(held.nw2.kh2sora_cap, 0, "and he stays free"); check.eq(has("^BOSS ERROR"), nil, table.concat(logs, " | "))
	cmds.kh2sora_dbg_boss_end(p1)
end)

check.run("the sign of a command on another body of his: the fighter it is for hears its place each tick, nobody else; one line more when it begins", function()
	local F, Fight = require("lib.bosskin_fix"), require("kh2sora.core.bossfight")
	local S = KH2Sora.BossShare
	S.load()
	local t = F.fight({ at = { { 2000, 0 }, { 100, 0 } } })
	local main, a = t.run.boss.handle, t.add(20)
	t.step(1); local o = t.view(a).boss; o.pos.x = 2100
	for _, h in ipairs({ a, main }) do Fight.repick(t.view(h).fight); Fight.pick_target(t.view(h).fight) end
	t.step(2)
	local f = { run = t.run, ply = { [1] = p1, [2] = p2 }, ring = { x = 0, y = 0, z = 0, r = 3000, yaw = 0 }, stamp = 50 }
	sent = {}
	local function heard(p, name) local l = {}; for _, m in ipairs(sent) do if m.name == name and m.to == p then l[#l + 1] = m end end return l end
	S.offers(f); o.pos.x = 2150; f.stamp = 50.1; S.offers(f)
	check.eq(#heard(p1, "kh2sora_boss_offer"), 1); check.eq(heard(p1, "kh2sora_boss_offer")[1].u[1], 682); check.eq(#heard(p2, "kh2sora_boss_offer"), 1)
	check.eq(heard(p1, "kh2sora_boss_offer")[1].w[8], true, "elsewhere"); check.eq(heard(p2, "kh2sora_boss_offer")[1].w[8], false, "on him who leads")
	local l = heard(p1, "kh2sora_boss_mark")
	check.eq(#l, 2); check.eq(#heard(p2, "kh2sora_boss_mark"), 0); check.eq(l[2].w[2], 50.1); check.eq(l[1].w[1], l[2].w[1])
	local d = math.sqrt((l[2].w[3] - l[1].w[3]) ^ 2 + (l[2].w[4] - l[1].w[4]) ^ 2)
	check.near(d, require("kh2sora.core.units").khcm_to_u(50), 1e-3, "as far as it has gone")
end)

check.run("D-BOSS-657: beaten while a friend fights on: the boss is known to his screen until his next life, and his body's floor to his death; alone, both beaten, or an older boss: neither", function()
	local G -- (the server's own copy: include runs a file anew)
	for i = 1, 60 do local n, v = debug.getupvalue(KH2Sora.BossDown, i); if n == "BossGen" then G = v end end
	local target = KH2Sora.BossFallen
	KH2Sora.BossFallen = function(p) local e = p.nw2.kh2sora_fallen; return IsValid(e) and e or nil end
	G.LOOKS_ON.lk = true
	local spawn = hooks["PlayerSpawn/kh2sora_boss_fallen"]
	local b = winner("lk"); run(b, 30)
	KH2Sora.BossDown(p1); check.eq(p1.nw2.kh2sora_fallen, b); check.near(KH2Sora.BossLies(p1), b.nw.RingZ or 0, 1e-6); check.eq(KH2Sora.BossLies(p2), nil)
	spawn(p1); check.eq(KH2Sora.BossFallen(p1), nil, "his next life")
	KH2Sora.BossDown(p2); p2.nw2.kh2sora_down = now; check.eq(KH2Sora.BossFallen(p2), nil, "the last one: as alone"); p2.nw2.kh2sora_down = nil; b.removed = true; hooks["EntityRemoved/kh2sora_boss"](b)
	b = winner("lk"); run(b, 30); KH2Sora.BossDown(p1); KH2Sora.BossDown(p2); check.eq(KH2Sora.BossLies(p1), nil, "both, before his death came"); check.eq(KH2Sora.BossFallen(p1), b, "D-BOSS-689: he sees the arena until the boss is gone"); check.eq(KH2Sora.BossFallen(p2), nil); b.removed = true; hooks["EntityRemoved/kh2sora_boss"](b)
	b = winner("old"); run(b, 30); KH2Sora.BossDown(p1); check.eq(KH2Sora.BossFallen(p1), nil, "a boss of before"); b.removed = true; hooks["EntityRemoved/kh2sora_boss"](b)
	-- D-BOSS-689: what is near his friends reaches the client of one who looks on; nobody else's
	b = winner("lk"); run(b, 30); KH2Sora.BossDown(p1)
	local seen, was = {}, _G.AddOriginToPVS
	_G.AddOriginToPVS = function(v) seen[#seen + 1] = v end
	local sees = hooks["SetupPlayerVisibility/kh2sora_boss_fallen"]
	sees(p1); check.eq(#seen, 0, "he lives still"); p1.alive = false; sees(p1); check.eq(#seen, 1); check.eq(seen[1].x, p2.pos.x); check.eq(seen[1].y, p2.pos.y); sees(p2); check.eq(#seen, 1); p1.alive = true
	_G.AddOriginToPVS = was; b.removed = true; hooks["EntityRemoved/kh2sora_boss"](b)
	G.LOOKS_ON.lk, KH2Sora.BossFallen = nil, target
	for _, n in ipairs({ "roxas", "axel", "sephiroth" }) do check.eq(G.LOOKS_ON[n], nil) end
end)
