-- sv_boss.lua under the stubs of tests/lib/svboss_stub.lua, second part (the first: tests/test_sv_boss.lua): the held one's blade, who is in the fight and who may
-- call it, two bosses, the cameras of a hold, the held player's way through a map, the burning floor, the start scene, the chain of reaction commands.
setfenv(1, require("lib.svboss_stub"))

cv.kh2sora_feature_bosses = "1" -- (off at the stubs' load, for the first part's own test)
cmds.kh2sora_dbg_boss_testscript(p1)

-- Data Axel plan Task 5: he holds rule 7's pick in a capture whose thrown blade hits HIM (gen captures[slot].blade). His script starts the motion
-- with the number of the attack it reads in its damage trigger, so MSlot shows it. strike: it also strikes him from the held one with row 1839
local function bladeDef(name, strike)
	local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local code = {
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "bnez", "wait" }, { "syscall", 1, 3 }, { "pop.wp", 8 }, { "push.d.wp", 4 }, { "push", 7 }, { "push.s", 0 }, { "syscall", 1, 11 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 252 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 } }
	if strike then
		for _, c in ipairs({ { "push.d.wp", 8 }, { "push", 1839 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 28 },
			{ "push.d.wp", 28 }, { "push.wp", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 2, 17 } }) do code[#code + 1] = c end
	end
	for _, c in ipairs({ "wait", { "halt" }, { "b", "main" },
		"dmg", { "syscall", 2, 45 }, { "pop.wp", 20 }, { "push.d.wp", 4 }, { "push.d.wp", 20 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" } }) do code[#code + 1] = c end
	local def = BossTest.def()
	def.name, def.label, def.bdx = name, "Blade test", A.asm(code, { triggers = { [0] = "init", [1] = "main", [6] = "dmg" }, work = 64 })
	def.motions = { [0] = { len = 900, loop_top = 0 }, [7] = { len = 900, loop_top = 0 }, [131] = { len = 900, loop_top = 0 }, [1839] = { len = 900, loop_top = 0 }, [2034] = { len = 900, loop_top = 0 } }
	def.captures = { [252] = { len = 40, loop_top = 40, rg = {}, blade = { { start = 5, stop = 8, atkp = 2034, group = 4, shapes = { { kind = 3, r = 400, h = 400, at = { 0, 90, 0 } } } } } } }
	def.tables.atkp[2034] = { power = 100, react = 17, ks1 = 30, ks2 = 30, interval = 0, flags = 32, sound = 500014 }
	def.tables.atkp[1839] = { power = 1, react = 0 }
	return def
end
check.run("the held one's blade hits him: one hit, his, with the Attack of the Keyblade he holds, its number for the script; 1, 4 and 8 fighters", function()
	KH2Sora.BossRegister("blade", bladeDef("blade"))
	local extra, others = {}, {}
	for i = 3, 20 do others[i], players[i] = players[i], nil end -- (the tests above leave one behind a gap)
	KH2Sora.HeldAttack = function(p) return 10 * p.id end
	local heard = {} -- Task 19: the row's sound, from the bank of the Keyblade that flies (its thrower's)
	KH2Sora.SoundSrv = { hit = function(pos, row, keyblade, atk, atkp, at, nospark, yaw, rel, ball) heard[#heard + 1] = { pos, row.sound, keyblade, atk, atkp, nospark, at = at, yaw = yaw, rel = rel, ball = ball } end }
	local asked = {} -- Task 15: the spark's place and turn, as a swing's hit on him (sv_combat.lua contact)
	KH2Sora.HitContact = function(ply, kind, c, mn, mx, ent, balls, i) asked[#asked + 1] = { ply = ply, kind = kind, c = c, mn = mn, mx = mx, ent = ent, balls = balls, i = i }; return Vector(1, 2, 3), 77, Vector(4, 5, 6), i or 0 end
	local function begin(name)
		now, logs = now + 2, {}
		cmds.kh2sora_boss_spawn(p1, nil, { name, "data" })
		return made[#made]
	end
	for _, n in ipairs({ 1, 4, 8 }) do
		p1.pos, p2.pos, p1.alive, p2.alive, p1.sora, p2.sora = Vector(100, 0, 0), Vector(-100, 0, 0), true, true, true, n > 1
		for id = 3, n do if not extra[id] then extra[id] = mkply(id, 100 * math.cos(id), 100 * math.sin(id)) end end
		local b = begin("blade")
		for _ = 1, 20 do now = now + 1 / 60; b:Think() end
		check.eq(has("^BOSS ERROR"), nil, table.concat(logs, " | "))
		local held = tonumber((has("^BOSS hold %d+ slot=252") or ""):match("hold (%d+)"))
		check.eq(select(2, has("^BOSS fight fighters="):match("fighters=([%d,]+)"):gsub("%d+", "")), n)
		check.eq(count("^BOSS hit by="), 1, n .. ": " .. table.concat(logs, " | "))
		check.eq(count("^BOSS hit by=" .. held .. " "), 1, "the held one's"); check.eq(b.nw.MSlot, 2034, "the script reads 2034")
		check.eq(has("^BOSS blade hit by=" .. held .. " row=2034") ~= nil, true)
		local s = heard[1]
		check.eq(#heard, 1, "one sound a hit"); check.eq(s[2], 500014); check.eq(s[3], true); check.eq(s[4], Player(held)); check.eq(s[5], 2034); check.eq(s[6], nil, "with its spark")
		check.eq(s.at.y, 2); check.eq(s.yaw, 77); check.eq(s.rel.z, 6); check.eq(s.ball, 0)
		check.eq(#asked, 1); check.eq(asked[1].ply, Player(held)); check.eq(asked[1].kind, "boss"); check.eq(asked[1].ent, b); check.eq(asked[1].balls, nil, "no balls in this build: his box")
		check.near(asked[1].mx.z - asked[1].mn.z, b:OBBMaxs().z - b:OBBMins().z, 1e-6); asked = {}
		local at, his = s[1], b:GetPos(); check.eq((at.x - his.x) ^ 2 + (at.y - his.y) ^ 2 + (at.z - his.z) ^ 2 < 300 ^ 2, true, "at him")
		heard = {}
		local dmg = has("^BOSS hit by="):match("dmg=(%d+)")
		local row = { power = 100, react = 0 }
		for _, c in ipairs({ { 10 * held, true }, { 10 * held + 10, false } }) do
			logs = {}
			KH2Sora.BossTakeHit(b, Player(held), row, c[1], "t")
			check.eq(has("^BOSS hit by="):match("dmg=(%d+)") == dmg, c[2], "Attack " .. c[1])
		end
		now = now + 1 / 60; b:Think(); check.eq(b.nw.MSlot, 0, "a hit without a row")
		KH2Sora.BossTakeHit(b, Player(n), row, 3, "t", nil, nil, 131); now = now + 1 / 60; b:Think(); check.eq(b.nw.MSlot, 131, "a plain hit's own number")
		cmds.kh2sora_dbg_boss_end(p1)
	end
	KH2Sora.BossRegister("bladestrike", bladeDef("bladestrike", true))
	local b = begin("bladestrike")
	for _ = 1, 3 do now = now + 1 / 60; b:Think() end
	check.eq(b.nw.MSlot, 1839, "a reaction command's strike has its row's number: " .. table.concat(logs, " | "))
	cmds.kh2sora_dbg_boss_end(p1)
	-- where he is hit: his balls when the build has them. One 30 m beside him: the blade misses it
	for _, side in ipairs({ 3000, 0 }) do
		local def = bladeDef("bladeballs")
		local tr = {}
		for g = 0, 900 do tr[g * 3], tr[g * 3 + 1], tr[g * 3 + 2] = side, 90, 0 end
		def.hurt, def.motions[7].hurt = { { bone = "b001", r = 25, arg = 0 } }, tr
		KH2Sora.BossRegister("bladeballs", def)
		b = begin("bladeballs")
		for _ = 1, 20 do now = now + 1 / 60; b:Think() end
		check.eq(count("^BOSS hit by="), side == 0 and 1 or 0, "ball at " .. side .. ": " .. table.concat(logs, " | "))
		check.eq(#asked, side == 0 and 1 or 0)
		if asked[1] then -- Task 15: the ball he is hit on, in the world: 90 cm over his place
			local l, i, o = asked[1].balls, asked[1].i, b:GetPos(); check.eq(i, 1); check.near(l[i].x, o.x, 1); check.near(l[i].z - l.place.z, 90 / 2.54, 0.01); check.near(l[i].r, 25 / 2.54, 0.01); check.near(l.place.x, o.x, 1)
		end
		asked = {}
		cmds.kh2sora_dbg_boss_end(p1)
	end
	-- Task 6: two (and more) KH2 frames in one tick: each frame's own window is asked, once. Open for one GFR, wherever in the tick that lies
	local ft0 = _G.FrameTime
	local ok, err = pcall(function()
		for _, n in ipairs({ 1, 4, 8 }) do
			for id = 1, 8 do local p = id == 1 and p1 or id == 2 and p2 or extra[id]; p.sora, p.alive = id <= n, true; if id > 2 then players[id] = id <= n and p or nil end end
			for per = 1, 3 do
				for at = 5, 7 do
					local def = bladeDef("bladetick")
					local w = def.captures[252].blade[1]
					w.start, w.stop = at, at + 1
					KH2Sora.BossRegister("bladetick", def)
					b = begin("bladetick")
					_G.FrameTime = function() return per / 60 end
					for _ = 1, 20 do now = now + per / 60; b:Think() end
					_G.FrameTime = ft0
					check.eq(count("^BOSS blade hit by="), 1, ("%d fighters, %d frames a tick, GFR %d: %s"):format(n, per, at, table.concat(logs, " | ")))
					check.eq(count("^BOSS hit by="), 1)
					cmds.kh2sora_dbg_boss_end(p1)
				end
			end
		end
	end)
	_G.FrameTime = ft0
	if not ok then error(err, 0) end
	-- the balls' places are worked out only in a frame that asks for them: while the blade's capture runs, not after it, not for a capture without one
	for _, blade in ipairs({ true, false }) do
		local def, reads = bladeDef("bladelazy"), 0
		local tr = {}
		for g = 0, 900 do tr[g * 3], tr[g * 3 + 1], tr[g * 3 + 2] = 0, 90, 0 end
		for _, m in pairs(def.motions) do m.hurt = tr end
		def.hurt = { setmetatable({ bone = "b001", arg = 0 }, { __index = function(_, k) if k == "r" then reads = reads + 1; return 25 end end }) }
		if not blade then def.captures[252].blade = nil end
		KH2Sora.BossRegister("bladelazy", def)
		b = begin("bladelazy")
		reads = 0
		for _ = 1, 20 do now = now + 1 / 60; b:Think() end
		check.eq(reads > 0, blade, "held in 252, with a blade: " .. tostring(blade) .. ", " .. reads)
		for _ = 1, 40 do now = now + 1 / 60; b:Think() end
		reads = 0
		for _ = 1, 20 do now = now + 1 / 60; b:Think() end
		check.eq(reads, 0, "the capture is over: nobody asks")
		cmds.kh2sora_dbg_boss_end(p1)
	end
	KH2Sora.HeldAttack = nil
	for i = 3, 20 do players[i] = others[i] end
end)

check.run("what the first spawn would read, before it (sh_bosswarm.lua): the modules, each boss's models; is a fight on (sh_gcstep.lua)", function()
	KH2Sora.BossRegister("warm", { bdx = "x", model = "models/kh2sora/boss/warm.mdl", ally = { hands = { light = {} } } })
	local oldFile, got, pre = _G.file, {}, util.PrecacheModel
	_G.file = { Exists = function(p) return p ~= "models/kh2sora/boss/warm_light.mdl" end }
	util.PrecacheModel = function(m) got[#got + 1] = m end
	local names, l = {}, KH2Sora.BossWarmSteps()
	for _, s in ipairs(l) do names[s[1]] = true s[2]() end
	check.eq(l[1][1], "modules"); check.eq(names["models/kh2sora/boss/warm_light.mdl"], true)
	check.eq((" " .. table.concat(got, " ") .. " "):find(" models/kh2sora/boss/warm.mdl ", 1, true) ~= nil, true)
	check.eq(table.concat(got, " "):find("warm_light", 1, true), nil, "not there: left alone")
	check.eq(type(KH2Sora.BossFightOn()), "boolean")
	_G.file, util.PrecacheModel = oldFile, pre
end)

check.run("the ring's line: the same question within a tick is asked once, with the same answer; in the next tick anew", function()
	local real, n, asked = util.TraceLine, 0, nil
	util.TraceLine = function(t) n = n + 1 asked = { t.start.x, t.start.y, t.start.z, t.endpos.x, t.endpos.y, t.endpos.z, t.mask, t.filter } return real(t) end
	local function line(...) return table.concat({ tostring((KH2Sora.RingLine(...))), tostring(select(2, KH2Sora.RingLine(...))), tostring(select(4, KH2Sora.RingLine(...))), tostring(select(8, KH2Sora.RingLine(...))) }, " ") end
	now = now + 1
	local a = line(1, 2, 50, 1, 2, -50)
	check.eq(n, 1); check.eq(a, "true 1 0 false"); check.eq(table.concat(asked, " ", 1, 7), "1 2 50 1 2 -50 2"); check.eq(asked[8], nil)
	local up = line(1, 2, 50, 1, 2, 90); check.eq(n, 2); check.eq(up, "false nil nil false")
	check.eq(line(1, 2, 50, 1, 2, -50), a); check.eq(n, 2, "still known")
	check.eq(line(1, 2, 50, 1, 2, -50, true), a); check.eq(n, 3, "the map alone is another question"); check.eq(asked[8]({}), false)
	for i = 1, 40 do line(i, 7, 50, i, 7, -50) end -- more than are kept: asked, right all the same
	check.eq(line(40, 7, 50, 40, 7, -50), "true 40 0 false")
	n = 0; now = now + 0.015; line(1, 2, 50, 1, 2, -50); check.eq(n, 1, "the next tick")
	util.TraceLine = real
end)

local OUT, WATCH = "You are out of this fight. You can join the next one.", "A boss fight is going on. You can join the next one."
local function told(id, line) local n = 0; for _, l in ipairs(chat) do if l == id .. ": " .. line then n = n + 1 end end return n end
local function endFight() cmds.kh2sora_dbg_boss_end(p1); for _ = 1, 30 do now = now + 1 / 60; made[#made]:Think() end end

check.run("noduel: two in a running duel are not taken into the fight, they stand outside the ring; alone, no fight begins (D-BOSS-92)", function()
	local opp, keep = {}, players
	players = { p1, p2 }
	local p7, p8 = mkply(7, 50, 50), mkply(8, -50, 50)
	KH2Sora.DuelOpp = function(p) return opp[p] end
	opp[p7], opp[p8] = p8, p7
	p1.alive, p2.alive = true, true
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	p1.nw2, p2.nw2 = {}, {}
	logs, chat = {}, {}
	cmds.kh2sora_boss_spawn(p7, nil, { "test", "story" }) -- one of the two calls him for the others
	check.eq(has("^BOSS fight fighters=1,2 ") ~= nil, true, table.concat(logs, " | "))
	for _, p in ipairs({ p7, p8 }) do
		check.eq(p.nw2.kh2sora_boss, nil); check.eq(p.pos.x ^ 2 + p.pos.y ^ 2 >= 900 ^ 2, true, "outside")
		check.eq(told(p.id, WATCH), 1)
	end
	check.eq((p7.pos - p8.pos).x ^ 2 + (p7.pos - p8.pos).y ^ 2 < 400 ^ 2, true, "on the same side")
	p8.pos = Vector(-850, 0, 0); made[#made]:Think()
	check.eq(p8.pos.x < -900, true, "he walks back in later, elsewhere: out where he is")
	endFight()
	p1.pos, p2.pos = Vector(5000, 0, 0), Vector(5000, 0, 0)
	p7.pos, p8.pos = Vector(50, 50, 0), Vector(-50, 50, 0)
	logs, chat = {}, {}
	cmds.kh2sora_boss_spawn(p7, nil, { "test", "story" })
	check.eq(has("^BOSS refused duel by=7") ~= nil, true)
	check.eq(chat[#chat], "7: You are in a duel: finish it before you call a boss.")
	check.eq(p7.pos.x, 50, "nobody was moved")
	KH2Sora.DuelOpp = nil
	players = keep
end)

check.run("who is put out of the ring is told why, once a fight: a late one, one who was beaten and lives again", function()
	local keep = players
	players = { p1, p2 }
	local late = mkply(9, 5000, 0)
	p1.alive, p2.alive, p1.pos, p2.pos = true, true, Vector(100, 0, 0), Vector(-100, 0, 0)
	local function step(n) for _ = 1, n do now = now + 1 / 60; made[#made]:Think() end end
	for fightNo = 1, 2 do
		logs, chat = {}, {}
		p2.alive, p2.pos, late.pos = true, Vector(-100, 0, 0), Vector(5000, 0, 0)
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
		step(5)
		check.eq(told(9, WATCH) + told(2, OUT) + told(1, OUT), 0, "nobody was pushed")
		p2.alive = false; hooks["PlayerDeath/kh2sora_boss"](p2); step(5)
		check.eq(told(2, OUT), 0, "dead: not yet")
		p2.alive = true
		for _ = 1, 3 do late.pos, p2.pos = Vector(200, 0, 0), Vector(0, 200, 0); step(5) end
		check.eq(told(9, WATCH), 1, "fight " .. fightNo); check.eq(told(2, OUT), 1, "fight " .. fightNo)
		check.eq(told(9, OUT) + told(2, WATCH) + told(1, WATCH), 0)
		check.eq(late.pos.x ^ 2 + late.pos.y ^ 2 >= 900 ^ 2, true)
		endFight()
	end
	players = keep
end)

check.run("the story fight is for developers yet; no mode named = Data, no boss named = the first one there is", function()
	local keep, first = players, g2.kh2sora_boss_list:match("^([%w_]+)=")
	players = { p1 }
	p1.alive, p1.pos, p1.nw2 = true, Vector(100, 0, 0), {}
	cv.kh2sora_feature_bosses, cv.kh2sora_debug_tools = "1", "0"
	logs, chat = {}, {}
	local n = #made
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" }); cmds.kh2sora_boss_spawn(p1, nil, { "test", "STORY" })
	check.eq(#made, n); check.eq(#chat, 2); check.eq(chat[1], "1: The story fight comes in a later update."); check.eq(has("^BOSS refused story by=1") ~= nil, true)
	for _, args in ipairs({ { "test" }, { "test", "data" }, {} }) do
		logs = {}
		cmds.kh2sora_boss_spawn(p1, nil, args)
		check.eq(has("^BOSS spawn " .. (args[1] or first) .. " data level=99 by=1") ~= nil, true, table.concat(logs, " | "))
		cv.kh2sora_debug_tools = "1"; endFight(); cv.kh2sora_debug_tools = "0"
	end
	cv.kh2sora_debug_tools = "1"
	players = keep
end)

check.run("who may call a boss: by itself everyone in a hosted game, admins on a dedicated server; the owner's choice wins", function()
	local keep = players
	players = { p1, p2 }
	p1.alive, p2.alive, p1.pos, p2.pos, p1.nw2, p2.nw2 = true, true, Vector(100, 0, 0), Vector(-100, 0, 0), {}, {}
	cv.kh2sora_feature_bosses, cv.kh2sora_debug_tools = "1", "1"
	local dedi = false
	game.IsDedicated = function() return dedi end
	local function try(value, dedicated, admin)
		dedi, p2.admin, cv.kh2sora_boss_admins = dedicated, admin or false, value
		cbs.kh2sora_boss_admins("kh2sora_boss_admins", "", value)
		logs, chat = {}, {}
		cmds.kh2sora_boss_spawn(p2, nil, { "test", "data" })
		local ok = has("^BOSS spawn test data") ~= nil
		if ok then endFight() else check.eq(chat[#chat], "2: Only admins can call a boss on this server."); check.eq(has("^BOSS refused admins by=2") ~= nil, true) end
		return ok, g2.kh2sora_boss_who
	end
	for _, c in ipairs({ { "-1", false, true }, { "-1", true, false }, { "0", true, true }, { "1", true, false }, { "1", false, false } }) do
		local ok, who = try(c[1], c[2])
		check.eq(ok, c[3], c[1] .. " " .. tostring(c[2])); check.eq(who, c[3] and "all" or "admins", "what the menus are told")
	end
	check.eq((try("-1", true, true)), true, "an admin on a dedicated server")
	game.IsDedicated, p2.admin, cv.kh2sora_boss_admins = nil, false, "0"
	cbs.kh2sora_boss_admins("kh2sora_boss_admins", "1", "0")
	players = keep
end)

-- Seen live 2026-12-23 on a listen host, 3 of 3: from the second fight in a game on, the host's own client had no ring. A client that behaves so: an
-- NW2 value is told once for an entity number and not again while it is the same; when the entity goes, the client forgets it. A NetworkVar comes
-- with its entity, always
check.run("a second fight with the same entity number and the same values: the client knows the ring again (NW2 did not)", function()
	local Ring = require("kh2sora.core.ring")
	local keep = players
	players = { p1 }
	p1.alive, p1.pos, p1.nw2 = true, Vector(100, 0, 0), {}
	local told = {} -- the server's memory for number 90
	local function arrives(e)
		local c = { nw2 = {} }
		for k in pairs(e.nw) do local v = e.nw[k]; c["Get" .. k] = function() return v end end
		for k, v in pairs(e.nw2 or {}) do if told[k] ~= v and not (type(v) == "table" and told[k] and told[k].x == v.x and told[k].y == v.y and told[k].z == v.z) then told[k], c.nw2[k] = v, v end end
		for _, n in ipairs({ "Float", "Vector", "Entity" }) do c["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k]; if v == nil then return d end return v end end
		return c
	end
	local first
	for fightNo = 1, 3 do
		p1.pos = Vector(100, 0, 0)
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "data" })
		local e = made[#made]
		e.EntIndex = function() return 90 end
		local c = arrives(e)
		local x, y, z, r = Ring.of(c)
		check.eq(r, 900, "fight " .. fightNo); check.eq(x == e.nw.RingX and y == e.nw.RingY and z == e.nw.RingZ, true)
		check.near(c.GetRingYaw(), 180, 1e-9, "the glass lies from him to the boss")
		first = first or { x, y, z, r }
		check.eq(x == first[1] and y == first[2] and z == first[3] and r == first[4], true, "the same values again")
		check.eq(next(e.nw2 or {}), nil, "nothing of a boss in NW2")
		e:SetNW2Float("probe", 900) -- this client loses such a value, as the one in the game did
		check.eq(arrives(e):GetNW2Float("probe", 0), fightNo == 1 and 900 or 0)
		endFight()
	end
	players = keep
end)

check.run("NW2 only on players, NPCs and the like, never on an entity of our own (GMod's wiki: on Lua entities values get mixed up or are not set)", function()
	for _, f in ipairs({ "kh2sora/sv_boss.lua", "kh2sora/sv_bossally.lua", "kh2sora/sv_float.lua", "entities/kh2sora_boss.lua", "entities/kh2sora_bossally.lua", "entities/kh2sora_float.lua" }) do
		local h = assert(io.open("addon/kh2sora/lua/" .. f, "rb")); local s = h:read("*a"); h:close()
		for who in s:gmatch("([%w_%.]+):SetNW2") do check.eq(who == "p", true, f .. ": " .. who) end
		check.eq(s:find("self:GetNW2", 1, true), nil, f)
	end
end)

-- Data Axel plan Task 3: any number of bosses. The file again for each server (what is registered is asked once), made-up builds
local function server(have, axel) -- have = { [name] = gen }; -> names in the list
	local A = require("lib.bdxasm")
	local bytes = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "halt" }, { "b", "main" } },
		{ triggers = { [0] = "init", [1] = "main" }, work = 64 })
	local hp, lv, el = {}, {}, { 100, 100, 100, 100, 100, 100, 100 }
	for i = 1, 32 do hp[i] = 1000 end
	for l = 1, 99 do lv[l] = { 100, 30, 10, 0, 0, 0 } end
	local function gen(name)
		return { v = 1, name = name, ai = bytes, motions = { [0] = { len = 200, loop_top = 0 } }, lv = lv, fx = { el = {} },
			sheets = { data = { id = 1, level = 99, hp = hp, w44 = 0, w46 = 0, elem = el } } }
	end
	_G.file = { Exists = function(rel) local n = rel:match("^kh2sora/gen/boss_(%w+)%.lua$"); return n ~= nil and have[n] == true end }
	_G.include = function(p)
		local n = p:match("^kh2sora/gen/boss_(%w+)%.lua$")
		if n then return gen(n) end
		return assert(loadfile("addon/kh2sora/lua/" .. p))()
	end
	logs, chat = {}, {}
	cv.kh2sora_feature_bosses, cv.kh2sora_feature_axel, cv.kh2sora_debug_tools, cv.kh2sora_boss_ring = "1", axel, "0", "500"
	players = { p1 }
	p1.alive, p1.pos, p1.nw2 = true, Vector(100, 0, 0), {}
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
	local raw = cmds.kh2sora_boss_spawn
	cmds.kh2sora_boss_spawn = function(...) now = now + 2; return raw(...) end
	return g2.kh2sora_boss_list
end
local function closeFight() cv.kh2sora_debug_tools = "1"; cmds.kh2sora_dbg_boss_end(p1); cv.kh2sora_debug_tools = "0" end
local function axelSwitch(v) local old = cv.kh2sora_feature_axel; cv.kh2sora_feature_axel = v; cbs.kh2sora_feature_axel("kh2sora_feature_axel", old, v) end

check.run("two bosses: both in the list with Axel's switch on; off = only Roxas, he cannot be called; on and off while the server runs", function()
	check.eq(server({ roxas = true, axel = true }, "1"), "roxas=Roxas;axel=Axel"); check.eq(count("^BOSS registered"), 2)
	check.eq(#KH2Sora.BossWarmSteps(), 3)
	check.eq(server({ roxas = true, axel = true }, "0"), "roxas=Roxas"); check.eq(count("axel"), 0, "not a word of him")
	check.eq(#KH2Sora.BossWarmSteps(), 2)
	local n = #made
	cmds.kh2sora_boss_spawn(p1, nil, { "axel", "data" }); check.eq(#made, n); check.eq(#chat, 1); check.eq(chat[1], "1: This boss is switched off on this server.")
	axelSwitch("1"); check.eq(g2.kh2sora_boss_list, "roxas=Roxas;axel=Axel")
	cmds.kh2sora_boss_spawn(p1, nil, { "axel", "data" }); check.eq(#made, n + 1, table.concat(logs, " | ")); check.eq(made[#made].nw.BossName, "axel")
	axelSwitch("0"); check.eq(g2.kh2sora_boss_list, "roxas=Roxas"); check.eq(made[#made].removed, true, "switched off in his fight: he is gone"); check.eq(KH2Sora.BossFightOn(), false)
	axelSwitch("1"); axelSwitch("1"); check.eq(g2.kh2sora_boss_list, "roxas=Roxas;axel=Axel"); check.eq(count("^BOSS registered axel"), 1, "read once")
	cmds.kh2sora_boss_spawn(p1, nil, { "roxas", "data" }); axelSwitch("0"); check.eq(made[#made].removed, false, "Roxas' fight goes on"); closeFight()
	check.eq(count("ERROR"), 0, table.concat(logs, " | "))
end)

check.run("a build without him: said once, one boss in the list, no error; a call is refused in plain words", function()
	check.eq(server({ roxas = true }, "1"), "roxas=Roxas")
	axelSwitch("0"); axelSwitch("1")
	check.eq(count("^BOSS axel none %(no gen/boss_axel%.lua"), 1); check.eq(count("ERROR"), 0); check.eq(g2.kh2sora_boss_list, "roxas=Roxas")
	cmds.kh2sora_boss_spawn(p1, nil, { "axel", "data" })
	check.eq(#chat, 1); check.eq(chat[1], "1: This boss is not in the server's build.")
end)

check.run("Axel has no story fight: refused with one chat line, for a developer too", function()
	server({ roxas = true, axel = true }, "1")
	local n = #made
	for i, dev in ipairs({ "0", "1" }) do
		cv.kh2sora_debug_tools = dev
		cmds.kh2sora_boss_spawn(p1, nil, { "axel", "story" })
		check.eq(#made, n); check.eq(#chat, i); check.eq(chat[i], "1: There is no such fight against this boss. Spawn him from the spawn menu.")
	end
	check.eq(count("^BOSS refused mode by=1"), 2)
	for _, c in ipairs({ { { roxas = true }, "1" }, { { roxas = true, axel = true }, "0" } }) do -- not in the build; switched off
		server(c[1], c[2]); cmds.kh2sora_boss_spawn(p1, nil, { "axel", "story" })
		check.eq(chat[1], "1: There is no such fight against this boss. Spawn him from the spawn menu.")
	end
end)

check.run("Axel's ring is KH2's 7 m whatever the setting says, Roxas' is the setting; the caller fights, near or 550 u away", function()
	server({ roxas = true, axel = true }, "1")
	for _, c in ipairs({ { "axel", "500", 700 / 2.54 }, { "axel", "3000", 700 / 2.54 }, { "roxas", "500", 500 }, { "roxas", "3000", 3000 } }) do
		for _, x in ipairs({ 100, 270, 550, 700 }) do -- (700: over 600 he comes 200 u in front)
			cv.kh2sora_boss_ring, p1.pos = c[2], Vector(-x, 0, 0) -- he looks at 0, 0
			local n = #made
			cmds.kh2sora_boss_spawn(p1, nil, { c[1], "data" })
			check.eq(#made, n + 1, c[1] .. " " .. x .. ": " .. tostring(chat[#chat]))
			local e = made[#made]
			check.near(e.nw.RingR, c[3], 1e-6); check.eq(math.abs(e.nw.RingX + x) <= c[3], true)
			local want = x == 700 and -500 or x <= c[3] and 0 or -x + c[3] - 48 -- the host's ring
			if c[1] == "axel" then want = -x + 100 end -- his own: 100 u in front of the caller
			check.near(e.nw.RingX, want, 1e-6)
			closeFight()
		end
	end
	check.eq(#chat, 0, tostring(chat[1]))
end)

check.run("his switch off in his end scene, or while he stands over the beaten: he goes at once and everybody is free; Roxas' scene goes on", function()
	server({ roxas = true, axel = true }, "1")
	local function start(name)
		p1.alive, p1.pos, p1.nw2, logs = true, Vector(100, 0, 0), {}, {}
		cmds.kh2sora_boss_spawn(p1, nil, { name, "data" })
		return made[#made]
	end
	local function kill(e)
		for _ = 1, 400 do
			if has("^BOSS won") then break end
			KH2Sora.BossTakeHit(e, p1, { power = 50000 }, nil, 0); now = now + 1 / 60; e:Think()
		end
		check.eq(has("^BOSS won") ~= nil, true, table.concat(logs, " | "):sub(-400)); check.eq(e.removed, false, "in his end scene"); check.eq(p1.nw2.kh2sora_finish > 0, true)
	end
	local e = start("axel"); kill(e)
	axelSwitch("0"); check.eq(e.removed, true); check.eq(p1.nw2.kh2sora_finish, 0, "he moves again"); axelSwitch("1")
	e = start("axel"); for _ = 1, 10 do now = now + 1 / 60; e:Think() end
	falls(p1); for _ = 1, 5 do now = now + 1 / 60; e:Think() end; check.eq(has("^BOSS leave slot=") ~= nil, true); check.eq(e.removed, false)
	axelSwitch("0"); check.eq(e.removed, true); check.eq(has("^BOSS leave end why=off") ~= nil, true); axelSwitch("1")
	e = start("roxas"); kill(e); axelSwitch("0"); check.eq(e.removed, false); check.eq(p1.nw2.kh2sora_finish > 0, true)
	axelSwitch("1"); start("axel"); closeFight()
	e = start("roxas"); for _ = 1, 10 do now = now + 1 / 60; e:Think() end
	falls(p1); for _ = 1, 5 do now = now + 1 / 60; e:Think() end; axelSwitch("0"); check.eq(e.removed, false)
	check.eq(count("ERROR"), 0, table.concat(logs, " | "))
end)

-- the caller 100 u from the place he looks at, and more: the ring lies 100 u in front of him; the others round the ring's middle: n in all inside, some outside
check.run("Axel's ring with 1, 4 and 8 Soras inside and others outside: 275.6 u, the caller fights, exactly those inside are in", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, out in ipairs({ 0, 3 }) do
			for _, x in ipairs({ 100, 270, 550 }) do
				server({ roxas = true, axel = true }, "1")
				p1.pos = Vector(-x, 0, 0)
				local mid, r = -x + 100, 700 / 2.54
				local want = { 1 }
				for i = 2, n do -- (up to 20 u from the edge)
					local a, d = 2 * math.pi * i / n + 0.3, (r - 20) * i / n
					mkply(100 + i, mid + d * math.cos(a), d * math.sin(a)); want[#want + 1] = 100 + i
				end
				local far = {}
				for i = 1, out do local a = 1.5 * i; far[i] = mkply(200 + i, mid + (r + 40 * i) * math.cos(a), (r + 40 * i) * math.sin(a)) end -- (Roxas' 500 would have them)
				local keep = {}
				for _, p in ipairs(far) do keep[p] = { p.pos.x, p.pos.y } end
				local what = ("%d inside, %d outside, %d u"):format(n, out, x)
				cmds.kh2sora_boss_spawn(p1, nil, { "axel", "data" })
				local e = made[#made]
				check.near(e.nw.RingR, 700 / 2.54, 1e-6, what); check.near(e.nw.RingX, mid, 1e-6, what)
				local got = {}
				for id in has("^BOSS fight fighters="):match("fighters=([%d,]+)"):gmatch("%d+") do got[#got + 1] = tonumber(id) end
				table.sort(got)
				check.eq(table.concat(got, ","), table.concat(want, ","), what)
				for _, p in ipairs(players) do check.eq(KH2Sora.BossCanHit(p, e), p.id < 200, what .. ": " .. p.id) end
				for _ = 1, 5 do now = now + 1 / 60; e:Think() end
				for _, p in ipairs(far) do check.eq(KH2Sora.BossCanHit(p, e), false); check.eq(p.pos.x == keep[p][1] and p.pos.y == keep[p][2], true, "left where he stood"); check.eq(p.nw2.kh2sora_boss, nil, "no bar") end
				closeFight()
			end
		end
	end
end)

local function fighters() -- of the last fight, sorted
	local got = {}
	for id in has("^BOSS fight fighters="):match("fighters=([%d,]+)"):gmatch("%d+") do got[#got + 1] = tonumber(id) end
	table.sort(got)
	return got
end
check.run("friends round the caller (50 u apart, two rows): 1, 4 and 8 all fight in Axel's ring, whatever he looks at", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, d in ipairs({ 0, 100, 250, 550 }) do
			server({ roxas = true, axel = true }, "1")
			p1.pos = Vector(-d, 0, 0) -- (he looks at 0, 0)
			for i = 2, n do local k = i - 1; mkply(100 + i, -d - 40 * (k % 2), (k % 2 == 0 and 1 or -1) * 50 * math.ceil(k / 2)) end
			cmds.kh2sora_boss_spawn(p1, nil, { "axel", "data" })
			check.near(made[#made].nw.RingX, -d + math.min(d, 100), 1e-6)
			check.eq(#fighters(), n, ("%d Soras, %d u ahead"):format(n, d)); check.eq(fighters()[1], 1)
			closeFight()
		end
	end
end)

check.run("10 Soras inside, the caller the farthest from the middle: 8 fight, he and the nearest 7; Axel and Roxas", function()
	for _, c in ipairs({ { "axel", 100 }, { "roxas", 450 } }) do
		server({ roxas = true, axel = true }, "1")
		p1.pos = Vector(-c[2], 0, 0)
		for i = 2, 10 do mkply(100 + i, 9 * i * math.cos(i), 9 * i * math.sin(i)) end
		cmds.kh2sora_boss_spawn(p1, nil, { c[1], "data" })
		check.eq(made[#made].nw.RingX, 0)
		check.eq(table.concat(fighters(), " "), "1 102 103 104 105 106 107 108", c[1])
		check.eq(KH2Sora.BossCanHit(p1, made[#made]), true)
		closeFight()
	end
end)

-- Data Axel plan Task 7. n fighters on this server, the others of these tests put aside meanwhile
local function withFighters(n, fn)
	local keep, l, tools = {}, {}, cv.kh2sora_debug_tools
	cv.kh2sora_debug_tools = "1"
	for i = 1, 20 do keep[i], players[i] = players[i], nil end
	for id = 1, n do l[id] = mkply(id, 100 * math.cos(id * 0.7), 100 * math.sin(id * 0.7)) end
	local ok, err = pcall(fn, l)
	cmds.kh2sora_dbg_boss_end(l[1])
	for i = 1, 20 do players[i] = keep[i] end
	cv.kh2sora_debug_tools = tools
	if not ok then error(err, 0) end
end
-- he watches rule 7's pick, starts camera "10" of the room, holds that one in 253 (30 GFR), puts him 50 cm in front; 12 frames later the reset
local function watchDef(name, reset)
	local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local def = BossTest.def()
	local code = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "bnez", "wait" }, { "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.s", 50 }, { "pop.wp", 40 }, { "push.s", 1 }, { "pop.wp", 44 },
		{ "push.wp", 0 }, { "syscall", 1, 207 },
		{ "push", 0x3031 }, { "pop.wp", 16 }, { "push.wp", 0 }, { "push.wp", 16 }, { "syscall", 1, 164 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		{ "push.d.wp", 8 }, { "push.wp", 32 }, { "syscall", 1, 153 } }
	for _ = 1, reset and 12 or 0 do code[#code + 1] = { "halt" } end
	if reset then code[#code + 1] = { "syscall", 1, 295 } end
	for _, c in ipairs({ "wait", { "halt" }, { "b", "main" } }) do code[#code + 1] = c end
	def.name, def.label, def.bdx = name, "Watch test", A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.captures = { [253] = { len = 30, loop_top = 30, rg = { { 13, 0, -1, {} } } } }
	return def
end

check.run("camera_watch, the room's camera and camera_reset: on the held one's screen only; the ring's middle, whoever stands where; 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, reset in ipairs({ true, false }) do
			withFighters(n, function(l)
				KH2Sora.BossRegister("watch", watchDef("watch", reset))
				now, logs = now + 2, {}
				cmds.kh2sora_boss_spawn(l[1], nil, { "watch", "data" })
				local b = made[#made]
				now = now + 1 / 60; b:Think()
				local held
				for _, p in ipairs(l) do if (p.nw2.kh2sora_cap or 0) > 0 then held = p end end
				check.eq(held ~= nil, true, table.concat(logs, " | "))
				local c = require("kh2sora.core.bosscmd").cam_read(held.nw2.kh2sora_cam)
				check.eq(c.name, "10"); check.near(math.abs(c.yaw), 180, 1e-3, "boss space -z")
				check.near(c.x, b.nw.RingX or b.pos.x, 1e-3); check.near(c.y, b.nw.RingY or b.pos.y, 1e-3)
				check.eq(math.abs(held.pos.x - c.x) + math.abs(held.pos.y - c.y) > 10, true, "he stands beside it")
				check.near(held.nw2.kh2sora_watch, held.nw2.kh2sora_capon, 1e-9, "from the frame of the hold on")
				check.eq(held.nw2.kh2sora_camreset, nil)
				local at = held.nw2.kh2sora_watch
				for _ = 1, 6 do now = now + 1 / 60; b:Think() end
				check.eq(held.nw2.kh2sora_watch, at, "it lasts")
				for _ = 1, 12 do now = now + 1 / 60; b:Think() end
				check.eq((held.nw2.kh2sora_cap or 0) > 0, true, "held on")
				check.eq(held.nw2.kh2sora_watch, reset and 0 or at, "the reset ends it")
				check.eq(held.nw2.kh2sora_camreset ~= nil, reset)
				if reset then check.near((held.nw2.kh2sora_camreset - at) * 60, 12, 1.01, "on its KH2 frame") end
				for _ = 1, 20 do now = now + 1 / 60; b:Think() end
				check.eq(held.nw2.kh2sora_cap, 0); check.eq(held.nw2.kh2sora_watch, 0, "the hold's end ends it")
				for _, p in ipairs(l) do
					if p ~= held then check.eq(p.nw2.kh2sora_watch, nil); check.eq(p.nw2.kh2sora_camreset, nil); check.eq(p.nw2.kh2sora_cam, nil) end
				end
				check.eq(has("^BOSS ERROR"), nil, table.concat(logs, " | "))
			end)
		end
	end
	-- the fight ends in it: nobody's camera is left turned
	withFighters(4, function(l)
		now = now + 2
		cmds.kh2sora_boss_spawn(l[1], nil, { "watch", "data" })
		local b = made[#made]
		now = now + 1 / 60; b:Think()
		local n = 0
		for _, p in ipairs(l) do if (p.nw2.kh2sora_watch or 0) > 0 then n = n + 1 end end
		check.eq(n, 1)
		cmds.kh2sora_dbg_boss_end(l[1])
		for _, p in ipairs(l) do check.eq(p.nw2.kh2sora_watch or 0, 0) end
	end)
end)

check.run("a watched fighter who is beaten or leaves the server: his watch is gone at once, and nobody else gets one; 1, 4 and 8 fighters", function()
	KH2Sora.BossRegister("watch", watchDef("watch", false))
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, how in ipairs({ "PlayerDeath", "PlayerDisconnected" }) do
			withFighters(n, function(l)
				now, logs = now + 2, {}
				cmds.kh2sora_boss_spawn(l[1], nil, { "watch", "data" })
				local b = made[#made]
				for _ = 1, 3 do now = now + 1 / 60; b:Think() end
				local held
				for _, p in ipairs(l) do if (p.nw2.kh2sora_watch or 0) > 0 then held = p end end
				check.eq(held ~= nil, true, table.concat(logs, " | "))
				if how == "PlayerDeath" then held.alive = false end
				hooks[how .. "/kh2sora_boss"](held)
				check.eq(held.nw2.kh2sora_watch, 0, how); check.eq(held.nw2.kh2sora_cap, 0)
				for _ = 1, 5 do now = now + 1 / 60; if not b.removed then b:Think() end end
				for _, p in ipairs(l) do check.eq(p.nw2.kh2sora_watch or 0, 0, how .. " " .. p.id) end
				check.eq(has("^BOSS ERROR"), nil, table.concat(logs, " | "))
			end)
		end
	end
end)

check.run("two watched holds of one fighter with nothing between them: the second has its own start", function()
	local A = require("lib.bdxasm")
	local def = watchDef("watch2", false)
	local W2 = { { "push.wp", 0 }, { "syscall", 1, 207 }, { "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 } }
	local code = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "push.d.wp", 8 }, { "bnez", "wait" }, { "syscall", 1, 3 }, { "pop.wp", 8 } }
	for k = 1, 2 do for _, c in ipairs(W2) do code[#code + 1] = c end; for _ = 1, k == 1 and 10 or 0 do code[#code + 1] = { "halt" } end end
	for _, c in ipairs({ "wait", { "halt" }, { "b", "main" } }) do code[#code + 1] = c end
	def.bdx = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	KH2Sora.BossRegister("watch2", def)
	withFighters(4, function(l)
		now, logs = now + 2, {}
		cmds.kh2sora_boss_spawn(l[1], nil, { "watch2", "data" })
		local b, starts = made[#made], {}
		for _ = 1, 20 do
			now = now + 1 / 60; b:Think()
			for _, p in ipairs(l) do if (p.nw2.kh2sora_cap or 0) > 0 then
				check.eq(p.nw2.kh2sora_watch >= p.nw2.kh2sora_capon, true, "never older than its hold")
				starts[p.nw2.kh2sora_watch] = true
			end end
		end
		local n = 0
		for _ in pairs(starts) do n = n + 1 end
		check.eq(n, 2)
	end)
end)

check.run("obj_is_star asks the server: everybody in the start scene (230 GFR), then what sv_hurt.lua says of that one; 1, 4 and 8 fighters", function()
	local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = "star", "Star test"
	def.bdx = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "syscall", 1, 3 }, { "pop.wp", 8 }, { "ret" },
		"main", { "push.d.wp", 4 }, { "push.d.wp", 8 }, { "syscall", 1, 225 }, { "push", 7 }, { "add" }, { "push.s", 0 }, { "syscall", 1, 12 }, { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 }) -- his motion: 7 no star, 8 a star
	def.motions = { [7] = { len = 900, loop_top = 0 }, [8] = { len = 900, loop_top = 0 } }
	KH2Sora.BossRegister("star", def)
	for _, n in ipairs({ 1, 4, 8 }) do
		withFighters(n, function(l)
			local star = {}
			KH2Sora.HurtStar = function(p) return star[p] == true end
			now, logs = now + 2, {}
			cmds.kh2sora_boss_spawn(l[1], nil, { "star", "data" })
			local b = made[#made]
			local function slot(k) for _ = 1, k do now = now + 1 / 60; b:Think() end return b.nw.MSlot end
			check.eq(slot(2), 8, "the scene: " .. table.concat(logs, " | ")); check.eq(slot(226), 8)
			check.eq(slot(4), 7, "over: a free one")
			local who = 0
			for _, p in ipairs(l) do star[p] = true; if slot(2) == 8 then who = who + 1 end star[p] = nil; check.eq(slot(2), 7) end
			check.eq(who, 1, "the one asked about")
			KH2Sora.HurtStar = nil; check.eq(slot(2), 7, "without sv_hurt.lua")
		end)
	end
	KH2Sora.HurtStar = nil
end)

-- Data Axel plan Task 7b: his script asks the one he holds (252, 60 GFR) to look at the ring's middle and to go 12 cm a GFR to boss space +x
-- (GMod -y) for 34 GFR
local function pullDef()
	local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = "pull", "Pull test"
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "bnez", "wait" }, { "halt" }, -- (OBJ_MAIN's first slice runs at the spawn)
		{ "push.s", 1 }, { "pop.wp", 32 }, { "push.s", -1 }, { "pop.wp", 56 }, { "push", 34 }, { "pop.wp", 16 },
		{ "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 252 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		"go", { "push.d.wp", 8 }, { "push.wp", 48 }, { "syscall", 1, 4 },
		{ "push.d.wp", 8 }, { "push.wp", 32 }, { "push.s", 12 }, { "syscall", 1, 89 }, { "halt" },
		{ "push.d.wp", 16 }, { "push", 1 }, { "sub" }, { "pop.wp", 16 }, { "push.d.wp", 16 }, { "bnez", "go" },
		"wait", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.captures = { [252] = { len = 60, loop_top = 60, rg = {} } }
	return def
end
local CM = 1 / 2.54
-- n fighters, fighter 1 the nearest -> boss, the held one; each(b, held, i) after every tick; per = KH2 frames a tick
local function pull(n, ticks, each, per, at)
	KH2Sora.BossRegister("pull", pullDef())
	local ft0, saved, tools, dbg = _G.FrameTime, {}, cv.kh2sora_debug_tools, cv.kh2sora_debug_boss
	cv.kh2sora_debug_tools, cv.kh2sora_debug_boss = "1", "0"
	for i = #players, 1, -1 do saved[i] = players[i]; players[i] = nil end
	players[1], players[2] = p1, p2
	for id = 3, n do mkply(id, 300 * math.cos(id), 300 * math.sin(id)) end
	p1.pos, p2.pos = at or Vector(100, 0, 0), Vector(-300, 0, 0)
	for _, p in ipairs(players) do p.alive, p.sora, p.yaw, p.removed = true, p.id <= n, 90, nil; p.nw2.kh2sora_cap = 0 end
	logs = {}; now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "pull", "data" })
	local b, held = made[#made], nil
	_G.FrameTime = function() return (per or 1) / 60 end
	local ok, err = pcall(function()
		for i = 1, ticks do
			now = now + (per or 1) / 60; b:Think()
			for _, p in ipairs(players) do if (p.nw2.kh2sora_cap or 0) > 0 then held = p end end
			each(b, held, i)
		end
	end)
	_G.FrameTime = ft0
	cmds.kh2sora_dbg_boss_end(p1)
	cv.kh2sora_debug_tools, cv.kh2sora_debug_boss = tools, dbg
	for i = #players, 1, -1 do players[i] = nil end
	for i, p in ipairs(saved) do players[i] = p end
	if not ok then error(err, 0) end
	return b, held
end

check.run("the held one's real player goes and turns with the script, a tick at a time; the others stay: 1, 4 and 8 fighters, 1 to 3 KH2 frames a tick", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for per = 1, 3 do
			local was, steps, most = nil, 0, 0
			local _, held = pull(n, math.ceil(50 / per), function(_, h)
				if not h or (h.nw2.kh2sora_cap or 0) == 0 then return end
				if was and h.pos.y ~= was then steps = steps + 1; most = math.max(most, math.abs(h.pos.y - was)) end
				was = h.pos.y
				check.near(h.nw2.kh2sora_capat.y, h.pos.y, 1e-9, "every client is told where he is"); check.near(h.pos.x, 100, 1e-3); check.near(h.pos.z, 0, 1e-6, "on the floor")
				for _, p in ipairs(players) do if p ~= h then check.eq(p.yaw, 90); check.near(p.pos.z, 0, 1e-9) end end
			end, per)
			check.eq(held, p1, table.concat(logs, " | ")); check.eq(has("^BOSS ERROR"), nil, table.concat(logs, " | "))
			check.near(was, -34 * 12 * CM, 0.02, n .. " fighters, " .. per .. " frames a tick: 4.08 m")
			check.eq(steps >= math.floor(33 / per) - 1, true, "tick by tick: " .. steps); check.near(most, 12 * CM * per, 12 * CM + 0.01, "never a jump")
			check.near(math.abs(p1.yaw), 180, 1e-3, "he looks to the middle")
			if n > 1 then check.near(p2.pos.x, -300, 1e-9) end -- (alone in it he is a bystander: pushed out of the ring)
			check.eq(count("^BOSS place 1 "), 1, "one line a hold, not one a tick")
		end
	end
end)

check.run("a wall 1 m away stops the held one; the ring's edge too", function()
	local hull = util.TraceHull
	local wall = -100 * CM -- (a plane across his way; his hull is 16 thick)
	local function walls(t)
		if t.start.y == t.endpos.y then return hull(t) end -- (up and down)
		local a, e = t.start.y - 16, t.endpos.y - 16
		if a > wall and e <= wall + 1 / 32 then local f = a > e and math.max(0, a - wall - 1 / 32) / (a - e) or 0; return { Hit = true, StartSolid = false, HitPos = t.start + (t.endpos - t.start) * f } end
		return { Hit = false, StartSolid = a <= wall - 0.01 }
	end
	local last, script
	local BR
	for i = 1, 60 do local n, v = debug.getupvalue(KH2Sora.BossHitHeld, i); if n == "M" then BR = v.BossRun end end -- (sv_boss.lua's own copy)
	local real = BR.holds
	BR.holds = function(run) local hs = real(run); if hs[1] and hs[1].place then script = -hs[1].place.x * CM end; return hs end -- (GMod y of the script's own place)
	local ok, err = pcall(pull, 4, 50, function(_, h) util.TraceHull = walls; if h and h.nw2.kh2sora_cap > 0 then last = h.pos.y; check.eq(h.pos.y - 16 >= wall - 1e-6, true, "not in it") end end)
	util.TraceHull, BR.holds = hull, real
	if not ok then error(err, 0) end
	check.near(script, wall + 16 + 1 / 32, 0.01, "the script has him there too, not behind the wall")
	check.near(last, wall + 16 + 1 / 32, 0.01, "at the wall, as near as Source lets him")
	-- the edge
	local far = 0
	pull(1, 50, function(_, h) if h then far = math.max(far, math.sqrt(h.pos.x ^ 2 + h.pos.y ^ 2)) end end, 1, Vector(0, -450, 0))
	local R = tonumber(has("^BOSS spawn "):match(" r=(%d+)"))
	check.near(far, R, 0.02, "to the edge, not over it")
	-- a room that stops its fighters earlier (BossGen.STOP): the held one too, with 1, 4 and 8
	local BG -- (sv_boss.lua's own copy)
	local function find(fn, deep)
		for i = 1, 60 do
			local k, v = debug.getupvalue(fn, i)
			if k == "BossGen" then BG = v elseif not BG and deep > 0 and type(v) == "function" then find(v, deep - 1) end
		end
	end
	find(cmds.kh2sora_boss_spawn, 2)
	assert(BG, "sv_boss.lua's own core/bossgen.lua is no upvalue within two steps of kh2sora_boss_spawn any more: look for it elsewhere")
	BG.STOP.pull = 440 * 2.54
	for _, n in ipairs({ 1, 4, 8 }) do
		far = 0
		pull(n, 50, function(_, h) if h then far = math.max(far, math.sqrt(h.pos.x ^ 2 + h.pos.y ^ 2)) end end, 1, Vector(0, -290, 0))
		check.near(far, 440, 0.02, n .. " fighters")
	end
	-- a room of a size of its own (Roxas'): the same 114 cm before the edge of the host's ring
	for _, u in ipairs({ 330, 400 }) do
		local cvr = cv.kh2sora_boss_ring
		cv.kh2sora_boss_ring, BG.STOP.pull, BG.ROOM.pull = tostring(u), 1156, 1270
		for _, n in ipairs({ 1, 4, 8 }) do
			far = 0
			local ok2, err2 = pcall(pull, n, 50, function(_, h) if h then far = math.max(far, math.sqrt(h.pos.x ^ 2 + h.pos.y ^ 2)) end end, 1, Vector(0, -(u - 114 / 2.54 - 100), 0))
			if not ok2 then cv.kh2sora_boss_ring = cvr; error(err2, 0) end
			local r = tonumber(has("^BOSS spawn "):match(" r=(%d+)"))
			check.near(far, r - 114 / 2.54, 0.02, n .. " fighters, ring " .. r)
		end
		cv.kh2sora_boss_ring = cvr
	end
	BG.STOP.pull, BG.ROOM.pull = nil, nil
	-- and the boss himself, on the ground, when his row says so
	for _, self in ipairs({ true, false }) do
	BG.STOP.stopped, BG.STOP_SELF.stopped, now = 300 * 2.54, self or nil, now + 2
	local tools = cv.kh2sora_debug_tools
	cv.kh2sora_debug_tools = "1"
	local b = rootBoss("stopped", lin(3000, 0))
	KH2Sora.BossShove(b, 5000, 0)
	for _ = 1, 3 do now = now + 1 / 60; b:Think() end
	BG.STOP.stopped, BG.STOP_SELF.stopped = nil, nil
	cmds.kh2sora_dbg_boss_end(p1)
	cv.kh2sora_debug_tools = tools
	if self then check.near(b.pos.x, 300, 0.05) else check.eq(b.pos.x > 400, true, "one without such a row: to the ring's edge") end
	end
end)

check.run("let go he stands free; dies, leaves or the fight goes in the middle: no step more; he falls to no leftover", function()
	local at
	local _, held = pull(4, 75, function(b, h, i) at = h and h.pos or at; if i == 50 then p2.pos = Vector(at.x + 5, at.y, 0) end end)
	check.eq(held.nw2.kh2sora_cap, 0); check.eq(has("^BOSS release 1 ") ~= nil, true)
	check.eq((held.pos - p2.pos):DistToSqr(Vector(0, 0, 0)) >= 32 ^ 2 - 1, true, "not in the one who stands there"); check.near(held.pos.z, 0, 1e-6)
	for what, gone in pairs({
		dies = function() p1.alive = false end,
		leaves = function() p1.removed = true end,
		ends = function() cmds.kh2sora_dbg_boss_end(p1) end,
		removed = function(b) b:Remove() end,
	}) do
		local before
		pull(4, 40, function(b, _, i)
			if i == 10 then gone(b); before = nil
			elseif i == 11 then before = p1.pos
			elseif i > 11 then check.eq(p1.pos, before, what .. ": he is not moved any more") end
		end)
		p1.alive, p1.removed = true, nil
		check.eq(has("^BOSS ERROR"), nil, what .. ": " .. table.concat(logs, " | "))
		if what ~= "leaves" then check.eq(p1.nw2.kh2sora_cap, 0, what .. ": free") end
	end
end)

check.run("he turns at the speed of the form he is in", function()
	local drive = p1.GetKS_form
	for form, rate in pairs({ [0] = 0.2617994, [2] = 0.1308997 }) do
		p1.GetKS_form = function() return form end
		local seen, t0 = {}, nil
		pull(1, 6, function(_, h) if h then seen[#seen + 1] = h.yaw end end)
		check.near(math.abs(seen[3] - seen[2]), math.deg(rate), 0.01, "form " .. form)
	end
	p1.GetKS_form = drive
end)

-- ------------------------------------------------------------------ fix round 1: a world his whole hull meets
-- solids = { { hit = function(mn, mx) -> bool, ent = nil (the map) | entity }, .. }; the floor z 0 is always there. A trace goes in small steps and
-- stops 1/32 short, as Source's; its normal: up for a way down, else level
local function world(solids, pit) -- pit: from this y on the floor is 40 u lower
	local function inside(t, p)
		local a, b = t.mins or Vector(0, 0, 0), t.maxs or Vector(0, 0, 0)
		local mn, mx = p + a, p + b
		if mn.z < (pit and mx.y <= pit and -40 or 0) then return true end
		for _, s in ipairs(solids) do
			if s.hit(mn, mx) and (not s.ent or type(t.filter) ~= "function" or t.filter(s.ent)) then return true, s.ent, s.nz end
		end
		return false
	end
	local function trace(t)
		local d = t.endpos - t.start
		local len = math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z)
		local was, ent = inside(t, t.start)
		if was then return { Hit = true, StartSolid = true, AllSolid = true, Fraction = 0, HitPos = t.start, HitNormal = Vector(0, 0, 0), Entity = ent } end
		local n = math.max(1, math.ceil(len / 0.25))
		for i = 1, n do
			local hit, e, nz = inside(t, t.start + d * (i / n))
			if hit then
				local a, b = (i - 1) / n, i / n
				for _ = 1, 24 do local m = (a + b) / 2; if inside(t, t.start + d * m) then b = m else a = m end end
				local f = math.max(0, a - 1 / 32 / len)
				return { Hit = true, StartSolid = false, Fraction = f, HitPos = t.start + d * f, HitNormal = d.z < -0.5 * len and Vector(0, 0, nz or 1) or Vector(0, 1, 0), Entity = e }
			end
		end
		return { Hit = false, StartSolid = false, Fraction = 1, HitPos = t.endpos, HitNormal = Vector(0, 0, 0) }
	end
	return trace, function(p) return not inside({ mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 72) }, p) end, inside
end
-- a box from y0 down to y1 (his way goes to -y), z0 to z1
local function box(y0, y1, z0, z1, ent, nz) return { ent = ent, nz = nz, hit = function(mn, mx) return mn.y < y0 and mx.y > y1 and mn.z < z1 and mx.z > z0 end } end
local function thing(class, kind)
	local e = { GetClass = function() return class end, GetMoveType = function() return kind == "prop" and MOVETYPE_VPHYSICS or 3 end, IsVehicle = function() return false end }
	function e:IsPlayer() return false end
	function e:IsNPC() return kind == "npc" end
	function e:IsWorld() return false end
	return e
end
-- his whole way through that world -> his last y while held, the held one; every place he is put on is free (free: others the test knows he may be in)
local function walk(solids, o)
	o = o or {}
	local tr, free = world(solids, o.pit)
	local hull, line, mt = util.TraceHull, util.TraceLine, MOVETYPE_VPHYSICS
	_G.MOVETYPE_VPHYSICS = 6
	local last, lows, high = nil, 0, 0
	local ok, held = pcall(function()
		local _, h = pull(o.n or 4, o.ticks or 70, function(b, h, i)
			util.TraceHull, util.TraceLine = tr, tr
			if i < 3 or not h then return end
			if h.nw2.kh2sora_cap > 0 then last = h.pos.y; high = math.max(high, h.pos.z) end
			if not o.within then check.eq(free(h.pos), true, (h.nw2.kh2sora_cap > 0 and "held" or "let go") .. ", tick " .. i .. ": in something at y " .. h.pos.y .. " z " .. h.pos.z) end
			if o.each then o.each(h, i) end
		end, o.per)
		return h
	end)
	util.TraceHull, util.TraceLine, _G.MOVETYPE_VPHYSICS = hull, line, mt
	if not ok then error(held, 0) end
	check.eq(has("^BOSS ERROR"), nil, table.concat(logs, " | ")); check.eq(has("^BOSS release 1 ") ~= nil, true, "let go")
	return last, held, high
end
local WHOLE = -34 * 12 * CM

check.run("fix 1: slopes, a curb, stairs, a low plate: his whole hull is free at every step and when he is let go: 1, 4 and 8 fighters, 1 to 3 KH2 frames a tick", function()
	local function slope(k) return { hit = function(mn) return mn.z < math.max(0, -40 - mn.y) * k end } end -- (up from y -40 on: highest under his front)
	local down = { hit = function(mn, mx) return mn.z < math.max(0, 12 - math.max(0, -40 - mx.y) * 0.1) and mn.y < -30 end } -- a curb up, then a slope down
	local worlds = { ["1 in 10"] = { slope(0.1) }, ["1 in 2"] = { slope(0.5) }, curb = { box(-60, -1000, 0, 8) }, down = { down },
		stairs = { box(-50, -1000, 0, 8), box(-70, -1000, 0, 16), box(-90, -1000, 0, 24), box(-110, -1000, 0, 32) }, plate = { box(-60, -90, 0, 6, thing("prop_physics", "prop")) } }
	for name, w in pairs(worlds) do
		for _, n in ipairs({ 1, 4, 8 }) do for per = 1, 3 do
			local last = walk(w, { n = n, per = per, ticks = math.ceil(70 / per) })
			check.near(last, WHOLE, 0.05, name .. ", " .. n .. " fighters, " .. per .. " a tick: the whole way")
		end end
	end
end)

check.run("fix 1: an NPC in his way, or one he already overlaps, does not stop him, as in his own steps; nor a loose prop he starts inside", function()
	local npc, prop = thing("npc_citizen", "npc"), thing("prop_physics", "prop")
	check.near(walk({ box(-80, -110, 0, 72, npc) }, { within = true }), WHOLE, 0.05, "in his way")
	check.near(walk({ box(10, -30, 0, 72, npc) }, { within = true }), WHOLE, 0.05, "overlapping at the start")
	check.near(walk({ box(10, -30, 0, 72, prop) }, { within = true }), WHOLE, 0.05, "a loose prop round him at the start")
	check.near(walk({ box(-80, -110, 0, 72, prop) }), -80 + 16, 0.1, "a loose prop in his way stops him, as in his own steps")
	check.near(walk({ box(-80, -110, 0, 72, thing("prop_dynamic", "prop")) }), -80 + 16, 0.1, "and a fixed one")
end)

check.run("fix 1: under an 80 u ceiling he goes on: the height that is free, not 18 u; under it a curb of 6 u is climbed, one of 12 is not", function()
	local roof = box(-30, -1000, 80, 500)
	check.near(walk({ roof }), WHOLE, 0.05)
	check.near(walk({ roof, box(-60, -1000, 0, 6) }), WHOLE, 0.05, "78 of 80")
	check.near(walk({ roof, box(-60, -1000, 0, 12) }), -60 + 16, 0.1, "84 do not go under 80")
end)

check.run("fix 1: a floor more than a step lower is no way to go; a bank too steep to stand on is a wall", function()
	local last, held = walk({}, { pit = -60, each = function(h) check.near(h.pos.z, 0, 0.1, "up there") end })
	check.eq(last > -60 - 16 and last < -60 - 10, true, "to the edge, as far as his hull stands on it: " .. last); check.near(held.pos.z, 0, 0.1)
	local bank = { nz = 0.3, hit = function(mn) return mn.z < math.max(0, -60 - mn.y) * 3 end }
	local far, _, high = walk({ bank })
	check.eq(far > -60, true, "at the bank's foot: " .. far); check.near(high, 0, 0.1, "not up it")
end)

check.run("fix 1: when he is held he leaves a vehicle, and noclip and a ladder end", function()
	local WALK = MOVETYPE_WALK
	_G.MOVETYPE_WALK = 2
	local ok, err = pcall(function()
		for how, mt in pairs({ noclip = 8, ladder = 9, vehicle = 2, walk = 2 }) do
			local set, left, seat = 0, 0, how == "vehicle"
			p1.GetMoveType = function() return mt end
			p1.SetMoveType = function(_, v) mt = v; set = set + 1 end
			p1.InVehicle = function() return seat end
			p1.ExitVehicle = function(p) seat = false; left = left + 1; p.pos = Vector(140, 0, 0) end -- (he gets out beside it)
			local last
			pull(4, 50, function(_, h, i)
				if i == 1 then check.eq(h == nil or not p1:InVehicle(), true, how) end
				if h and h.nw2.kh2sora_cap > 0 then last = h.pos end
			end)
			check.eq(mt, 2, how); check.eq(set, (how == "noclip" or how == "ladder") and 1 or 0, how .. ": once, only when needed"); check.eq(left, how == "vehicle" and 1 or 0, how)
			check.near(last.y, WHOLE, 0.05, how .. ": the whole way"); check.near(last.x, how == "vehicle" and 140 or 100, 1e-3, how .. ": from where he stands now")
		end
	end)
	_G.MOVETYPE_WALK = WALK
	p1.GetMoveType, p1.SetMoveType, p1.InVehicle, p1.ExitVehicle = nil, nil, nil, nil
	if not ok then error(err, 0) end
end)

check.run("fix 1: the clients are told that he walks: from the first step on, not of a placing, over with the hold", function()
	local seen = {}
	local _, held = pull(4, 75, function(_, h) if h then seen[#seen + 1] = h.nw2.kh2sora_capwalk or 0 end end)
	check.eq(seen[1], 1); check.eq(held.nw2.kh2sora_capwalk, 0)
	p1.nw2.kh2sora_capwalk = nil
	local dbg = cv.kh2sora_debug_tools
	cv.kh2sora_debug_tools = "1"
	KH2Sora.BossRegister("pl", t7b_def(require("lib.bdxasm"), require("kh2sora.core.bosstest")))
	p1.pos, p2.pos, p1.alive, p2.alive, p1.sora, p2.sora = Vector(100, 0, 0), Vector(-200, 0, 0), true, true, true, true
	now = now + 2; cmds.kh2sora_boss_spawn(p1, nil, { "pl", "data" })
	local b, was = made[#made], false
	for _ = 1, 10 do now = now + 1 / 60; b:Think(); for _, p in ipairs(players) do if (p.nw2.kh2sora_cap or 0) > 0 then was = true; check.eq(p.nw2.kh2sora_capwalk or 0, 0, "placed") end end end
	check.eq(was, true, table.concat(logs, " | ")); cmds.kh2sora_dbg_boss_end(p1); cv.kh2sora_debug_tools = dbg
end)

check.run("Task 8: a new hold right after the last one: the clients are not told that he walks before he does", function()
	local def = pullDef()
	local A = require("lib.bdxasm") -- walks in the first hold (4 GFR), then a second one in the next frame, in which he does not go
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 8 }, { "bnez", "wait" }, { "halt" },
		{ "push.s", 1 }, { "pop.wp", 32 }, { "push.s", -1 }, { "pop.wp", 56 }, { "push", 4 }, { "pop.wp", 16 }, { "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 252 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		"go", { "push.d.wp", 8 }, { "push.wp", 48 }, { "syscall", 1, 4 }, { "push.d.wp", 8 }, { "push.wp", 32 }, { "push.s", 12 }, { "syscall", 1, 89 }, { "halt" },
		{ "push.d.wp", 16 }, { "push", 1 }, { "sub" }, { "pop.wp", 16 }, { "push.d.wp", 16 }, { "bnez", "go" },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 252 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		"wait", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	local was = pullDef
	for _, n in ipairs({ 1, 4, 8 }) do
		local seen = {}
		pullDef = function() return def end
		local ok, err = pcall(pull, n, 20, function(_, h) if h and h.nw2.kh2sora_cap > 0 then seen[#seen + 1] = h.nw2.kh2sora_capwalk end end)
		pullDef = was
		if not ok then error(err, 0) end
		check.eq(count("^BOSS hold 1 slot=252"), 2, table.concat(logs, " | "))
		check.eq(seen[2], 1, n .. ": he walks"); check.eq(seen[#seen], 0, n .. ": the second hold")
	end
end)

check.run("Task 8: his script's command is not for one in the air (KH2Sora.InAir, Flags bit 1), pressed by his client: 1, 4 and 8 fighters", function()
	local def = pullDef()
	def.bdx = require("kh2sora.core.bosstest").bytes()
	def.reactions = { { group = 0, cmd = 444, shape = 3, bone = 16384, x = 0, y = 0, z = 0, ph = 100, r = 3000, h = 3000 } }
	def.tables.cmd = { [444] = { flags = 2, require = 0 } }
	def.motions_exact = nil
	local was, inAir = pullDef, KH2Sora.InAir
	pullDef = function() return def end
	local ok, err = pcall(function()
		for _, n in ipairs({ 1, 4, 8 }) do
			local air, ask, a, b = true, nil, nil, nil
			KH2Sora.InAir = function(p) ask = p; return air end
			pull(n, 8, function(_, _, i)
				if i == 5 or i == 7 then
					air = i == 5
					inmsg = { 444, 0 }; recv.kh2sora_boss_cmd(nil, p1)
					if i == 5 then a = count("^BOSS rc 1 cmd=444") else b = count("^BOSS rc 1 cmd=444") end
				end
			end)
			check.eq(a, 0, n .. ": in the air"); check.eq(b, 1, n .. ": on the floor: " .. table.concat(logs, " | ")); check.eq(ask, p1)
		end
	end)
	pullDef, KH2Sora.InAir = was, inAir
	if not ok then error(err, 0) end
end)

check.run("fix 1: pressed in the air he goes from the floor under him, the whole way: 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local last
		pull(n, 50, function(_, h) if h and h.nw2.kh2sora_cap > 0 then last = h.pos; check.near(h.pos.z, 0, 0.05, "on the floor") end end, 1, Vector(100, 0, 60))
		check.near(last.y, WHOLE, 0.05, n .. " fighters")
	end
end)

-- ------------------------------------------------------------------ Data Axel plan Task 10: the burning floor (who burns when: tests/test_bossfloor.lua)
local FloorFix = require("lib.bossfloor_fix")
-- n fighters with a health of their own; fn(b, l, step, spent): step(k) = k ticks, spent = { [id] = MP he got }
local function floorFight(n, o, fn)
	withFighters(n, function(l)
		local spent, abil, was = {}, { mprage = o.mprage }, { cv.kh2sora_hp_scale, KH2Sora.AbilSet, KH2Sora.MPGain, KH2Sora.DriveGain }
		cv.kh2sora_hp_scale = tostring(o.scale or 1)
		KH2Sora.AbilSet = function() return abil end
		KH2Sora.MPGain = function(p, k) spent[p.id] = (spent[p.id] or 0) + k; return k, 0 end
		for _, p in ipairs(l) do
			p.hp, p.max, p.sets = o.hp or 100, o.max or 100, 0
			function p:Health() return self.hp end
			function p:GetMaxHealth() return self.max end
			function p:SetHealth(h) self.hp, self.sets = h, self.sets + 1 end
			function p:SetMaxHealth(h) self.max = h end
			function p:SetBurnt(v) self.burnt = v end -- (core/netvars.lua)
			function p:GetBurnt() return self.burnt or Vector() end
			function p:HasGodMode() return self.god == true end
		end
		local def = FloorFix.def({ at = o.at or 1, off = o.off })
		def.name = "floor"
		KH2Sora.BossRegister("floor", def)
		now, logs = now + 300, {} -- (past the last scene)
		cmds.kh2sora_boss_spawn(l[1], nil, { "floor", "data" })
		local b = made[#made]
		local function step(k) for _ = 1, k do now = now + 1 / 60; b:Think() end end
		local ok, err = pcall(fn, b, l, step, spent)
		cv.kh2sora_hp_scale, KH2Sora.AbilSet, KH2Sora.MPGain, KH2Sora.DriveGain = was[1], was[2], was[3], was[4]
		may = true
		if not ok then error(err, 0) end
		check.eq(count("ERROR"), 0, table.concat(logs, " | "))
	end)
end
local SCENE = 240 -- ticks: past the start scene's 230 GFR, in which nothing burns
local function lostAll(l, lo, hi, what, from) for _, p in ipairs(l) do local d = (from or 100) - p.hp; check.eq(d >= lo and d <= hi, true, ("%s: %d of %d lost %g"):format(what, p.id, #l, d)) end end

check.run("the burning floor: 6 HP a second from every fighter, not in the start scene; no hit, no Drive; FloorT0 = the disc's own frame; 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		floorFight(n, { at = 31, hp = 100 }, function(b, l, step)
			KH2Sora.DriveGain = function() error("nothing to the Drive gauge") end
			check.eq(b.nw.FloorT0 or 0, 0)
			sent = {}
			step(30); check.eq(b.nw.FloorT0 or 0, 0, "lit, but no disc yet"); check.eq(count("^BOSS floor on$"), 0)
			step(1)
			local N, t = require("kh2sora.core.bossfxnet"), nil
			for _, m in ipairs(sent) do
				if m.name == "kh2sora_boss_fx" then
					local at = 0
					local function nxt() at = at + 1; return m.w[at] end
					local _, recs = N.read({ UInt = nxt, Float = nxt, Bool = nxt })
					for _, r in ipairs(recs) do if r.id == 11 and r.op == N.OP.start then t = r.t end end
				end
			end
			check.eq(t ~= nil, true, "the disc's start is sent"); check.near(b.nw.FloorT0, t, 1e-9, "the same time"); check.eq(count("^BOSS floor on$"), 1)
			step(SCENE - 31); lostAll(l, 0, 1, "the scene")
			for _, p in ipairs(l) do p.scene, p.hp = 100 - p.hp, 100 end
			local sets = b.sets.FloorT0
			step(600); lostAll(l, 59, 60, "600 frames"); check.eq(b.sets.FloorT0, sets, "told once")
			for _, p in ipairs(l) do check.eq(#p.hurt, 0, "no damage event"); check.eq(p.burnt.x, 100 - p.hp + p.scene, "his own client is told how much of it was the floor") end
			check.eq(count("^BOSS floor"), 1)
		end)
	end
end)

check.run("the floor ends at 1 HP and never kills; one more hit there does, Second Chance or not; 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		floorFight(n, { hp = 3 }, function(_, l, step)
			step(SCENE + 60)
			for _, p in ipairs(l) do check.eq(p.hp, 1); p.sets = 0 end
			step(600)
			for _, p in ipairs(l) do check.eq(p.hp, 1); check.eq(p.alive, true); check.eq(p.sets, 0, "nothing is set any more") end
		end)
	end
	-- KH2's smallest hit, 1, on what the floor leaves, with all three abilities (their own hooks: tests/test_support_hook.lua)
	local S, D = require("kh2sora.core.support"), require("kh2sora.core.damage")
	for _, scale in ipairs({ 0.5, 1, 1.5, 2, 3, 5 }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			floorFight(n, { scale = scale, hp = 10 * scale }, function(_, l, step)
				step(SCENE + 200)
				local out = mkply(70, 5000, 0)
				check.eq(KH2Sora.BossOneHp(out), nil, "no fighter")
				for _, p in ipairs(l) do
					local one, dmg = KH2Sora.BossOneHp(p), math.floor(D.to_gmod(1, scale))
					check.eq(p.hp, one, "scale " .. scale)
					check.eq((S.take({ dmg = dmg, hp = p.hp, max = 120 * scale, ddc = 0.5, second = true, once = true, one = one })) >= p.hp, true, "beaten: scale " .. scale)
				end
				falls(l[1]); check.eq(KH2Sora.BossOneHp(l[1]), nil, "out")
				if n > 1 then check.eq(KH2Sora.BossOneHp(l[2]) ~= nil, true) end
			end)
			check.eq(KH2Sora.BossOneHp(p1), nil, "no fight")
		end
	end
end)

check.run("small numbers: kh2sora_hp_scale 0.5 takes 3 a second and ends at 1, 3 takes 18 and ends at 3; a scale that changes in the fight counts at once", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		floorFight(n, { scale = 0.5 }, function(_, l, step)
			step(SCENE); for _, p in ipairs(l) do p.hp = 100 end
			step(600); lostAll(l, 29, 30, "half")
			step(3000); for _, p in ipairs(l) do check.eq(p.hp, 1) end
		end)
		floorFight(n, { scale = 3, hp = 300 }, function(_, l, step)
			step(SCENE); for _, p in ipairs(l) do p.hp = 300 end
			step(300); lostAll(l, 87, 90, "three", 300)
			step(1200); for _, p in ipairs(l) do check.eq(p.hp, 3) end
			cv.kh2sora_hp_scale = "1"; step(60); for _, p in ipairs(l) do check.eq(p.hp, 1) end
		end)
	end
end)

check.run("what he loses gives MP by MP Rage, one KH2 HP at a time (KH2 rounds each down), also with another health scale; nothing without the ability", function()
	for _, c in ipairs({ { 3, 1, 125, 1 }, { 2, 1, 125, 1 }, { 1, 1, 125, 0 }, { 1, 1, 60, 1 }, { 3, 0.5, 60, 1 }, { 1, 0.5, 60, 0 }, { 3, 5, 600, 1 }, { 1, 5, 600, 0 }, { nil, 1, 60, 0 } }) do -- copies, scale, his max, MP for each
		for _, n in ipairs({ 1, 4, 8 }) do
			floorFight(n, { mprage = c[1], scale = c[2], hp = c[3], max = c[3] }, function(_, l, step, got)
				step(SCENE); for _, p in ipairs(l) do p.hp = c[3]; got[p.id] = nil end
				step(200)
				for _, p in ipairs(l) do local g = got[p.id] or 0; check.eq(g >= 19 * c[4] and g <= 20 * c[4], true, ("%s copies, scale %g: %g"):format(tostring(c[1]), c[2], g)) end
				step(3000); for _, p in ipairs(l) do p.hp = 1; got[p.id] = nil end
				step(100); for _, p in ipairs(l) do check.eq(got[p.id] or 0, 0, "nothing lost, nothing got") end
			end)
		end
	end
end)

check.run("god mode, a server that lets nobody be hurt: the floor takes nothing from them; without it they burn again", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		floorFight(n, {}, function(_, l, step)
			step(SCENE); for _, p in ipairs(l) do p.hp = 100 end
			l[1].god = true
			step(100); check.eq(l[1].hp, 100); for i = 2, n do check.eq(l[i].hp <= 91, true) end
			l[1].god, may = nil, false
			local was = {}; for i, p in ipairs(l) do was[i] = p.hp end
			step(100); for i, p in ipairs(l) do check.eq(p.hp, was[i]) end
			may = true; step(100); for i, p in ipairs(l) do check.eq(was[i] - p.hp >= 9, true) end
			may = "error"; step(100) -- another addon's hook is broken: he may be hurt, and the fight goes on
			for i, p in ipairs(l) do check.eq(was[i] - p.hp >= 18, true, "burns on") end
			check.eq(KH2Sora.BossFightOn(), true); check.eq(count("so he may be hurt"), 1, "said once")
		end)
	end
end)

check.run("who is no fighter does not burn: outside, watching, one who joins in the fire, one who was beaten and is back in the ring; they stand outside", function()
	for _, n in ipairs({ 2, 4, 8 }) do
		floorFight(n, {}, function(b, l, step)
			step(SCENE)
			local function body(p) p.hp = 100; p.Health, p.SetHealth, p.GetMaxHealth, p.HasGodMode = l[1].Health, l[1].SetHealth, l[1].GetMaxHealth, l[1].HasGodMode; return p end
			local late, npc = body(mkply(60, 20, 20)), body(mkply(61, 60, 0, { sora = false }))
			step(1); falls(l[2]); step(5); back(l[2]); l[2].hp, l[2].pos = 100, Vector(10, 10, 0)
			local h = l[1].hp
			step(200)
			check.eq(late.hp, 100, "he came later"); check.eq(npc.hp, 100, "no Sora"); check.eq(l[2].hp, 100, "beaten before")
			check.eq(h - l[1].hp >= 19, true, "the others burn")
			for _, p in ipairs({ late, npc, l[2] }) do check.eq(p.pos.x ^ 2 + p.pos.y ^ 2 >= b.nw.RingR ^ 2 - 1, true, p.id .. " stands outside") end
			check.eq(has("^BOSS fight fighters=.*60"), nil)
		end)
	end
end)

check.run("the fire goes out in the fight: FloorT0 0 in that frame, one line, nobody loses more", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		floorFight(n, { off = 400 }, function(b, l, step)
			step(399); check.eq(b.nw.FloorT0 > 0, true); step(1); check.eq(b.nw.FloorT0, 0); check.eq(count("^BOSS floor off$"), 1)
			local was = {}; for i, p in ipairs(l) do was[i] = p.hp end
			step(200); for i, p in ipairs(l) do check.eq(p.hp, was[i]) end
			check.eq(count("^BOSS floor"), 2)
		end)
	end
end)

check.run("gone: won, lost, removed, switched off, the map cleaned, an error: FloorT0 0 at once and nobody loses HP any more", function()
	local ends = {
		won = function(b, l, step) for _ = 1, 20 do KH2Sora.BossTakeHit(b, l[1], { power = 50000 }, nil, 0) end step(1) end,
		lost = function(_, l, step) for _, p in ipairs(l) do falls(p) end step(1); check.eq(has("^BOSS leave slot=") ~= nil, true); for _, p in ipairs(l) do p.alive = true end end,
		removed = function(_, l) cmds.kh2sora_dbg_boss_end(l[1]) end,
		off = function() cv.kh2sora_feature_bosses = "0"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "1", "0") end,
		cleaned = function(b) b:Remove() end,
		error = function(_, l, step) local f = l[1].Alive; l[1].Alive = function() error("broken") end; step(1); l[1].Alive = f; check.eq(count("^BOSS ERROR"), 1); logs = {} end,
	}
	for _, n in ipairs({ 1, 4, 8 }) do
		for what, fn in pairs(ends) do
			floorFight(n, {}, function(b, l, step)
				step(SCENE + 20); check.eq(b.nw.FloorT0 > 0, true, what)
				for _, p in ipairs(l) do p.hp = 100 end
				fn(b, l, step)
				if what ~= "cleaned" then check.eq(b.nw.FloorT0, 0, what) end -- (he is no entity any more)
				if what ~= "error" then check.eq(count("^BOSS floor off$"), 1, what) end
				step(100); for _, p in ipairs(l) do check.eq(p.hp >= 99, true, what .. ": " .. p.hp) end
				if not b.removed then check.eq(b.nw.FloorT0, 0, what .. ", later") end
				cv.kh2sora_feature_bosses = "1"
			end)
		end
	end
end)

check.run("a boss without a floor: FloorT0 is never touched, no health is set", function()
	withFighters(4, function(l)
		KH2Sora.BossRegister("nofloor", require("kh2sora.core.bosstest").def())
		now, logs = now + 300, {}
		cmds.kh2sora_boss_spawn(l[1], nil, { "nofloor", "data" })
		check.eq(count("^BOSS spawn nofloor"), 1)
		for _, p in ipairs(l) do p.SetHealth = function() error("health set") end end
		for _ = 1, 400 do now = now + 1 / 60; made[#made]:Think() end
		check.eq(made[#made].sets.FloorT0, nil); check.eq(count("^BOSS floor"), 0); check.eq(count("ERROR"), 0, table.concat(logs, " | "))
	end)
end)

-- (last in this file: from here on the server has a table of Sora's levels)
check.run("MP Rage counts with KH2's own maximum, not with the whole number his health has: 75 HP at kh2sora_hp_scale 0.5 is 38 here", function()
	local lv, hpl = {}, {}
	for l = 1, 99 do lv[l] = { str = 30, mag = 20, def = 12 }; hpl[l] = 65 end -- (+ 10, core/soralevel.lua ROXAS_HP)
	KH2Sora.GenLoad = { read = function(_, p) if p == "kh2sora/gen/soralevel.lua" then return { v = 2, hp = 65, lv = lv, hpl = hpl } end end }
	for _, scale in ipairs({ 0.5, 1, 5, 0.3 }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			floorFight(n, { mprage = 1, scale = scale, hp = 100 }, function(_, l, step, got)
				step(SCENE)
				for _, p in ipairs(l) do check.eq(p.max, math.floor(75 * scale + 0.5)); p.hp = p.max; got[p.id] = nil end
				step(200)
				for _, p in ipairs(l) do check.eq((got[p.id] or 0) >= 19, true, "scale " .. scale .. ": " .. (got[p.id] or 0) .. " MP") end -- 1 of 75 x 75 = 1 for each
				for _, p in ipairs(l) do p.max = 76 * scale * 2; p.hp = p.max; got[p.id] = nil end -- another addon gave him more
				step(100); for _, p in ipairs(l) do check.eq(got[p.id] or 0, 0) end
			end)
		end
	end
	KH2Sora.GenLoad = nil
end)

-- ---------------------------------------------------------------- KH2's start scene (Data Axel plan Task 20; the made-up event of tests/lib/startcam.lua)
local BossIntro = require("kh2sora.core.bossintro")
local KH = 2.54 -- cm a unit
-- a fight of n with the scene in the build: his ring 275.6 u, KH2's places 165 / 185
local function startFight(n, o, fn)
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label, def.ring, def.start, def.start_at = "opening", "Opening test", 700, require("lib.startcam")(), { 165, 185 }
	for k, v in pairs(o or {}) do def[k] = v or nil end
	KH2Sora.BossRegister("opening", def)
	withFighters(n, function(l)
		for _, p in ipairs(l) do
			p.hp = 100
			function p:Health() return self.hp end
			function p:GetMaxHealth() return 100 end
			function p:SetHealth(h) self.hp = h end
			function p:SetMaxHealth() end
		end
		now, logs = now + 2, {}
		if o and o.before then o.before(l) end
		cmds.kh2sora_boss_spawn(l[o and o.caller or 1], nil, { "opening", "data" })
		local b = made[#made]
		local function step(k) for _ = 1, k do now = now + 1 / 60; b:Think() end end
		check.eq(count("ERROR"), 0, table.concat(logs, " | "))
		fn(b, l, step)
		check.eq(count("ERROR"), 0, table.concat(logs, " | "))
	end)
end
local function told(p) return BossIntro.read(p.nw2.kh2sora_intro, p.nw2.kh2sora_introt) end

-- FOOTAGE (seven starts of KH2's: Saix AP, DM, Xigbar PS, Larxene AP and CR twice): his script begins 5 to 10 GFR BEFORE the scene's first picture (heard and seen against its cuts). Ours began about
-- 6 after it: the engine asks a new entity to think only some ticks after it was made. All he did came 0.2 to 0.3 s late: Saix's dark and his glow at the moon call
check.run("start scene: with a lead his script begins so many KH2 frames before the scene, however late his entity first thinks; the scene is over so much later for all", function()
	for _, late in ipairs({ 1, 7 }) do
		startFight(2, { lead = 8 }, function(b, l, step)
			local f0 = now + late / 60
			now = now + (late - 1) / 60
			local before = l[1].nw2.kh2sora_introt
			check.eq(before > now - (late - 1) / 60, true, "black from the first moment: the scene is told, still to come")
			step(1) -- his first frame
			for _, p in ipairs(l) do
				check.near(p.nw2.kh2sora_introt, f0 + 1 / 60 + 8 / 60, 1.01 / 60, late .. " ticks late"); check.near(told(p).len, 5, 1e-6, "as long as KH2's"); check.eq(p.nw2.kh2sora_camreset, p.nw2.kh2sora_introt)
			end
			local t0 = l[1].nw2.kh2sora_introt
			check.eq(l[2].nw2.kh2sora_introt, t0)
			step(300); check.eq(KH2Sora.BossOpening(l[1]), true, "300 GFR of his script: the picture has 8 more")
			step(10); check.eq(KH2Sora.BossOpening(l[1]), false); check.eq(l[1].nw2.kh2sora_introt, t0, "set once")
		end)
	end
	startFight(1, nil, function(b, l, step)
		local t = l[1].nw2.kh2sora_introt; check.near(t, now, 2e-3, "no lead (the three older bosses): from the spawn, as ever"); now = now + 0.1; step(1); check.eq(l[1].nw2.kh2sora_introt, t)
	end)
end)

check.run("start scene: every fighter stands 350 cm from him and faces him, 72 cm apart, the caller in the middle, inside his 275.6 u and where his room lets them stand (607 cm); 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		startFight(n, nil, function(b, l)
			local rx, ry = b.nw.RingX, b.nw.RingY
			check.near(math.sqrt((b.pos.x - rx) ^ 2 + (b.pos.y - ry) ^ 2) * KH, 165, 0.01, "he, behind the middle")
			check.near(math.sqrt((l[1].pos.x - rx) ^ 2 + (l[1].pos.y - ry) ^ 2) * KH, 185, 0.01, "the caller, before it")
			for i, p in ipairs(l) do
				local dx, dy = b.pos.x - p.pos.x, b.pos.y - p.pos.y
				check.near(math.sqrt(dx * dx + dy * dy) * KH, 350, 0.01, n .. " fighters, " .. i)
				check.near(math.abs(BD_delta(p.yaw, math.deg(math.atan2(dy, dx)))), 0, 0.01, "faces him"); check.near(p.eye.y, p.yaw, 1e-6)
				check.eq(math.sqrt((p.pos.x - rx) ^ 2 + (p.pos.y - ry) ^ 2) * KH < 607, true, "in the room")
				for j = 1, i - 1 do check.eq(p.pos:DistToSqr(l[j].pos) ^ 0.5 * KH > 71.9, true, "no body (70 cm wide) in another") end
				local s = told(p)
				check.near(s.len, 5, 1e-6); check.near(s.at[1], p.pos.x, 1e-3); check.near(s.at[2], p.pos.y, 1e-3); check.near(s.at[3], p.pos.z, 1e-3); check.near(BD_delta(s.yaw, p.yaw), 0, 1e-3)
				check.near(p.nw2.kh2sora_camreset, p.nw2.kh2sora_introt, 1e-9, "the KH2 camera starts behind him")
			end
			local face = math.deg(math.atan2(l[1].pos.y - b.pos.y, l[1].pos.x - b.pos.x))
			check.near(BD_delta(b.ang.y, face), 0, 0.01, "he faces the caller from the first moment")
			check.near(BD_delta(b.nw.RingYaw, face + 180), 0, 0.01, "the glass lies from Sora to him")
		end)
	end
end)

check.run("start scene: the middle is the caller's, though others stand nearer to the ring's; 4 and 8", function()
	for _, n in ipairs({ 4, 8 }) do
		startFight(n, { caller = n, before = function(l) l[n].pos = Vector(-150, 40, 0) end }, function(b, l)
			local function far(p) return math.sqrt((p.pos.x - b.nw.RingX) ^ 2 + (p.pos.y - b.nw.RingY) ^ 2) * KH end
			check.near(far(l[n]), 185, 0.01); check.near(BD_delta(b.ang.y, math.deg(math.atan2(40, -150))), 0, 0.01)
			for i = 1, n - 1 do check.eq(far(l[i]) > 186, true) end
		end)
	end
end)

check.run("start scene: called on the very spot one stands on: he is in front of the caller, and the glass lies that way", function()
	startFight(1, { before = function(l) l[1].pos = Vector(0, 0, 0); l[1].yaw = 90 end }, function(b, l)
		check.near(b.pos.x, 0, 0.01); check.near(b.pos.y * KH, 165, 0.01); check.near(l[1].pos.y * KH, -185, 0.01); check.near(BD_delta(b.nw.RingYaw, 90), 0, 0.01)
	end)
end)

check.run("start scene: a place that is not free is left out; where none is, he stays where he is and gets our own shot", function()
	local real = util.TraceHull
	for _, n in ipairs({ 1, 4, 8 }) do
		local spots, solid = {}, nil
		util.TraceHull = function(t)
			if t.mins.x < -10 and solid and solid(t.start) then return { Hit = true, StartSolid = true, Fraction = 0, HitPos = t.start } end
			return real(t)
		end
		local ok, err = pcall(function()
			startFight(n, nil, function(_, l) for i, p in ipairs(l) do spots[i] = p.pos end end)
			solid = function(v) return math.abs(v.x - spots[1].x) < 5 and math.abs(v.y - spots[1].y) < 5 end -- (something stands on the caller's)
			startFight(n, nil, function(b, l)
				for i, p in ipairs(l) do
					check.near(math.sqrt((b.pos.x - p.pos.x) ^ 2 + (b.pos.y - p.pos.y) ^ 2) * KH, 350, 0.01, "another place of the arc")
					check.eq(p.pos:DistToSqr(spots[1]) > 100, true); check.eq(told(p).at ~= nil, true)
					for j = 1, i - 1 do check.eq(p.pos:DistToSqr(l[j].pos) > 400, true) end
				end
			end)
			solid = function() return true end
			local was = {}
			startFight(n, { before = function(l) for i, p in ipairs(l) do was[i] = p.pos end end }, function(_, l)
				for i, p in ipairs(l) do check.eq(p.pos, was[i], "stays"); check.eq(told(p).at, nil); check.near(told(p).len, 5, 1e-6, "the scene is as long") end
				check.eq(count("^BOSS start: no free place"), n)
			end)
		end)
		util.TraceHull = real
		if not ok then error(err, 0) end
	end
end)

check.run("start scene: a blow of his at GFR 299 does nothing to anybody, skipped or not, one at 300 does; 1, 4 and 8", function()
	local BossTest = require("kh2sora.core.bosstest")
	local every, radius = BossTest.EVERY, BossTest.RADIUS
	BossTest.RADIUS = 1000
	local ok, err = pcall(function()
		for _, n in ipairs({ 1, 4, 8 }) do
			for gfr, hurt in pairs({ [299] = 0, [300] = 1 }) do
				BossTest.EVERY = gfr + 2 -- (it counts once before the first frame, GFR 0)
				startFight(n, nil, function(_, l, step)
					step(299); for _, p in ipairs(l) do check.eq(#p.hurt, 0) end
					step(8); for _, p in ipairs(l) do check.eq(#p.hurt, hurt, ("%d fighters, GFR %d"):format(n, gfr)) end
					check.eq(count("^BOSS atk .*blocked=invuln"), hurt == 0 and n or 0, "as KH2's: refused, but his script hears of it")
				end)
			end
		end
	end)
	BossTest.EVERY, BossTest.RADIUS = every, radius
	if not ok then error(err, 0) end
end)

check.run("start scene: his script hears that nobody can be hurt for its 300 GFR (so nobody burns either); without the scene 230", function()
	for _, c in ipairs({ { 1, 300 }, { 4, 300 }, { 8, 300 }, { 1, 230 }, { 4, 230 }, { 8, 230 } }) do
		local ctx, n, len = nil, c[1], c[2]
		startFight(n, len == 230 and { start = false, start_at = false } or nil, function(b, l, step)
			local R, new = nil, nil
			step(1)
			for i = 1, 20 do local k, v = debug.getupvalue(KH2Sora.BossCanHit, i); if k == "fight" then ctx = v.run.ctx; R = v.run.fight end; if not k then break end end
			local h = require("kh2sora.core.bossfight").handle(R, l[n]:UserID())
			step(len - 2); check.eq(ctx.star(h), true); step(3); check.eq(ctx.star(h), false)
		end)
	end
end)

check.run("a build from before: he begins in the middle, nobody is moved, the scene is the script's 230 GFR", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local was = {}
		startFight(n, { start = false, start_at = false, before = function(l) for i, p in ipairs(l) do was[i] = p.pos end end }, function(b, l)
			check.near(b.pos.x, b.nw.RingX, 0.01); check.near(b.pos.y, b.nw.RingY, 0.01)
			for i, p in ipairs(l) do check.eq(p.pos, was[i]); check.eq(told(p).at, nil); check.near(told(p).len, 230 / 60, 1e-3) end
		end)
	end
end)

check.run("start scene: whoever skipped it does him no damage and does not push him before GFR 300; nor does anything else hurt a fighter; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		startFight(n, { hurt = false }, function(b, l, step)
			local fight; for i = 1, 20 do local k, v = debug.getupvalue(KH2Sora.BossCanHit, i); if k == "fight" then fight = v end; if not k then break end end
			local out = mkply(90, 5000, 0)
			local function hp() return b:GetBossHp() end
			local function hit(p) return KH2Sora.BossTakeHit(b, p, { power = 100, revenge = 10 }, 100, 50) end
			step(1); local full = hp()
			for _, g in ipairs({ 2, 299 }) do
				while fight.gfr < g do step(1) end
				check.eq(fight.gfr, g)
				for _, p in ipairs(l) do
					check.eq(hit(p), true, "as one who is immune: no spark, no sound"); check.eq(KH2Sora.BossShove(b, 5, 0, p:UserID()), true)
					check.eq(KH2Sora.BossOpening(p), true); check.eq(hooks["EntityTakeDamage/kh2sora_boss_opening"](p), true)
				end
				check.eq(KH2Sora.BossOpening(out), false, "nobody else"); check.eq(hooks["EntityTakeDamage/kh2sora_boss_opening"](out), nil)
				check.eq(fight.run.fight.karma or 0, 0); check.eq(fight.run.boss.shove_x, 0, "not pushed"); check.eq(fight.run.boss.shove_z, 0)
			end
			step(1); check.eq(hp(), full); check.eq(fight.gfr, 300)
			for _, p in ipairs(l) do check.eq(KH2Sora.BossOpening(p), false); check.eq(hooks["EntityTakeDamage/kh2sora_boss_opening"](p), nil); hit(p) end
			step(1); check.eq(hp() < full, true, "from 300 on")
			for i, p in ipairs(players) do if p == out then table.remove(players, i) end end
		end)
	end
	-- a build from before: as it was
	startFight(1, { start = false, start_at = false }, function(b, l, step)
		step(2); local full = b:GetBossHp(); KH2Sora.BossTakeHit(b, l[1], { power = 100 }, 100, 50); step(1)
		check.eq(b:GetBossHp() < full, true); check.eq(KH2Sora.BossOpening(l[1]), false)
	end)
end)

check.run("start scene: every way out of it: death, another model, a disconnect, the host ends the fight, the boss is removed; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, how in ipairs({ "dead", "model", "left", "end", "removed" }) do
			startFight(n, nil, function(b, l, step)
				step(60)
				local p, all = l[n], n == 1 or how == "end" or how == "removed"
				if how == "dead" then p.alive = false; step(1)
				elseif how == "model" then p.sora = false; step(1)
				elseif how == "left" then hooks["PlayerDisconnected/kh2sora_boss"](p)
				elseif how == "end" then cmds.kh2sora_dbg_boss_end(l[1])
				else b:Remove() end
				check.eq(p.nw2.kh2sora_introt, 0, how); check.eq(KH2Sora.BossOpening(p), false)
				for i = 1, n - 1 do check.eq(KH2Sora.BossOpening(l[i]), not all, how .. ", the others"); check.eq(l[i].nw2.kh2sora_introt > 0, not all) end
				if not all then step(200); check.eq(KH2Sora.BossOpening(l[1]), true); check.eq(b.removed, false, "the scene goes on for them") end
			end)
		end
	end
end)

check.run("start scene: one who swings or jumps as it begins starts it at rest, his form kept; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		startFight(n, { before = function(l) for i, p in ipairs(l) do p.mode, p.form = i % 3, 3; function p:GetMode() return self.mode end; function p:SetMode(m) self.mode = m end; function p:GetKS_form() return self.form end end end }, function(_, l)
			for i, p in ipairs(l) do check.eq(p.mode, 0); check.eq(p.kh2sora_held_form, i % 3 > 0 and 3 or nil) end
		end)
	end
end)

check.run("start scene: a Drive asked for just before is cut off first, so it is paid back; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local cut, was = {}, KH2Sora.DriveCut
		KH2Sora.DriveCut = function(p) cut[p] = (cut[p] or "") .. (p.mode ~= 0 and "in his swing " or "at rest ") end
		startFight(n, { before = function(l) for i, p in ipairs(l) do p.mode = i % 2; function p:GetMode() return self.mode end; function p:SetMode(m) self.mode = m end end end }, function(_, l)
			for i, p in ipairs(l) do check.eq(cut[p], i % 2 == 1 and "in his swing " or "at rest ", "once, before he is put at rest: " .. i) end
		end)
		KH2Sora.DriveCut = was
	end
end)

check.run("start scene: he is a wall to whoever walks into him till GFR 300 (KH2's immovable body), then his own weight; 1, 4 and 8", function()
	local Actor = require("kh2sora.core.actor")
	for _, n in ipairs({ 1, 4, 8 }) do
		startFight(n, nil, function(b, _, step)
			step(1); check.eq(bit.band(b.nw.BodyBits or 0, Actor.FIXED) ~= 0, true); step(298); check.eq(bit.band(b.nw.BodyBits, Actor.FIXED) ~= 0, true)
			step(3); check.eq(bit.band(b.nw.BodyBits, Actor.FIXED), 0)
		end)
		startFight(n, { start = false, start_at = false }, function(b, _, step) step(2); check.eq(bit.band(b.nw.BodyBits or 0, Actor.FIXED), 0) end)
	end
end)

check.run("start scene: the landing ring and the burning floor wait for GFR 300 too; 1, 4 and 8", function()
	local Party, Floor, scene, inAir = require("lib.bossparty_fix"), require("lib.bossfloor_fix"), require("lib.startcam"), KH2Sora.InAir
	KH2Sora.InAir = function() return false end
	local ok, err = pcall(function()
		for _, n in ipairs({ 1, 4, 8 }) do
			for _, at in ipairs({ 5, 200, 320 }) do -- (it runs 20 GFR)
				local d = Party.def({ ring = at })
				d.start, d.start_at = scene(), { 165, 185 }
				local o = {}; for k, v in pairs(d) do o[k] = v end
				o.ring = 700
				startFight(n, o, function(_, l, step)
					step(at + 60)
					for i, p in ipairs(l) do check.eq(#p.hurt, at > 300 and 1 or 0, ("ring at %d, %d of %d"):format(at, i, n)) end
					check.eq(count("^BOSS atk .*blocked=invuln"), at > 300 and 0 or n, "his script hears of it")
				end)
			end
			local d = Floor.def({ at = 31 })
			d.start, d.start_at = scene(), { 165, 185 }
			startFight(n, d, function(b, l, step)
				for _, p in ipairs(l) do p.hp = 100; function p:SetBurnt() end; function p:GetBurnt() return Vector() end; function p:HasGodMode() return false end end
				step(300); check.eq((b.nw.FloorT0 or 0) > 0, true, "it burns"); for _, p in ipairs(l) do check.eq(p.hp, 100) end
				step(120); for _, p in ipairs(l) do check.eq(p.hp < 92 and p.hp > 86, true, "6 a second from then on: " .. p.hp) end
			end)
		end
	end)
	KH2Sora.InAir = inAir
	if not ok then error(err, 0) end
end)

-- ------------------------------------------------------------------ Data Axel plan Task 11 (who is struck when: tests/test_bossparty.lua)
check.run("his landing ring, attack_strike on each fighter: one blow each through the hurt path, from the ring's middle; who jumps gets none; 1, 4 and 8 fighters", function()
	local Party, inAir = require("lib.bossparty_fix"), KH2Sora.InAir
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, air in ipairs({ false, true }) do
			withFighters(n, function(l)
				local def = Party.def({ ring = 5 })
				KH2Sora.BossRegister("party", def)
				KH2Sora.InAir = function(p) return air and p == l[1] end
				for _, p in ipairs(l) do function p:Health() return 100 end; p.GetMaxHealth = p.Health; function p:SetHealth() end; p.SetMaxHealth = p.SetHealth end
				now, logs = now + 300, {}
				cmds.kh2sora_boss_spawn(l[1], nil, { "party", "data" })
				local b, x, y, z = made[#made], nil, nil, nil
				for _, s in ipairs(logs) do local a, c, d = s:match("ring=([-%d]+),([-%d]+),([-%d]+)"); if a then x, y, z = tonumber(a), tonumber(c), tonumber(d) end end
				check.eq(x ~= nil, true, "where the ring is")
				local r = 300 / 2.54 -- 3 m
				for i, p in ipairs(l) do p.pos = Vector(x + r * math.cos(2 * math.pi * i / n), y + r * math.sin(2 * math.pi * i / n), z); p.hurt = {} end
				for _ = 1, 60 do now = now + 1 / 60; b:Think() end
				for i, p in ipairs(l) do
					check.eq(#p.hurt, air and i == 1 and 0 or 1, ("fighter %d of %d"):format(i, n))
					if p.hurt[1] then check.eq(p.hurt[1].dmg > 0, true); check.eq(p.hurt[1].bracket, true, "as his attack") end
				end
				check.eq(count("ERROR"), 0, table.concat(logs, " | "))
			end)
		end
	end
	KH2Sora.InAir = inAir
end)

-- ------------------------------------------------------------------ Data Axel plan Task 12: the chain with friends (its rules: tests/test_bosschain.lua)
local ChainFix = require("lib.bosschain_fix")
-- n fighters; fn(c): c.b the boss, c.l they, c.step(ticks), c.wait(cmd) -> who has it on his screen, c.press(p, cmd), c.hit(p), c.held() -> { ids }, c.hp()
local function chainFight(n, fn)
	withFighters(n, function(l)
		local dbg, seen = cv.kh2sora_debug_boss, 0
		cv.kh2sora_debug_boss = "1"
		for _, p in ipairs(l) do function p:Health() return 100 end; p.GetMaxHealth = p.Health; function p:SetHealth() end; p.SetMaxHealth = p.SetHealth end
		KH2Sora.BossRegister("chain", ChainFix.def())
		now, logs = now + 300, {}
		cmds.kh2sora_boss_spawn(l[1], nil, { "chain", "data" })
		local c = { b = made[#made], l = l, screen = {} }
		local function read() -- (what each one's client was told last)
			for i = seen + 1, #logs do local id, cmd = logs[i]:match("^BOSS offer (%d+) (%d+),"); if id then c.screen[tonumber(id)] = tonumber(cmd) end end
			seen = #logs
		end
		function c.step(k) for _ = 1, k do now = now + 1 / 60; c.b:Think(); read() end end
		function c.wait(cmd)
			for _ = 1, 300 do
				local who, k = nil, 0
				for _, p in ipairs(l) do if c.screen[p.id] == cmd then who, k = p, k + 1 end end
				if who then check.eq(k, 1, cmd .. " on one screen only"); return who end
				c.step(1)
			end
			error(cmd .. " was never offered: " .. table.concat(logs, " | "))
		end
		function c.press(p, cmd) inmsg = { cmd, 0 }; recv.kh2sora_boss_cmd(nil, p) end
		function c.hit(p) KH2Sora.BossTakeHit(c.b, p, { power = 1, react = 3, revenge = 5, ks1 = 0, ks2 = 0 }, 10, "t") end
		function c.held() local t = {}; for _, p in ipairs(l) do if (p.nw2.kh2sora_cap or 0) > 0 then t[#t + 1] = p.id .. ":" .. p.nw2.kh2sora_cap end end return table.concat(t, " ") end
		function c.hp() return tonumber(logs[#logs]:match("hp=(%d+)")) end
		local ok, err = pcall(fn, c)
		cv.kh2sora_debug_boss = dbg
		if not ok then error(err, 0) end
		check.eq(count("^BOSS ERROR"), 0, table.concat(logs, " | "))
	end)
end
local function mate(c, p) return c.l[p.id % #c.l + 1] end
-- nothing of a hold on p's screen; never: he was never held, so no camera was ever sent to him
local function clear(p, never, w)
	for _, k in ipairs({ "cap", "watch", "capwo", "capwi" }) do check.eq(p.nw2["kh2sora_" .. k] or 0, 0, w .. ": " .. k .. " of " .. p.id) end
	if never then check.eq(p.nw2.kh2sora_cam, nil, w .. ": cam of " .. p.id); check.eq(p.nw2.kh2sora_camreset, nil, w) end
end
-- up to the hold in 254 (Overtaker), all the others hitting him in every tick
local function overtaker(c, each)
	local own = c.wait(444)
	c.press(own, 444); c.step(1); check.eq(c.held(), own.id .. ":252")
	local rc
	for _ = 1, 120 do
		for _, p in ipairs(c.l) do if p ~= own then c.hit(p) end end
		c.step(1); if each then each(own) end
		if c.screen[own.id] == 490 then rc = true; break end
	end
	check.eq(rc, true, "Overtaker in spite of the friends' hits: " .. c.b.nw.MSlot)
	c.press(own, 490); c.step(1); check.eq(c.held(), own.id .. ":254")
	return own
end

check.run("the chain through his clients' presses, the friends hitting him all the time: HP and no karma; commands, hold, camera and white are the owner's; 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		chainFight(n, function(c)
			local own = overtaker(c)
			if n > 1 then
				local karma = {}
				for _, l in ipairs(logs) do if l:find("^BOSS hit by=") and not l:find("by=" .. own.id .. " ") then karma[l:match("karma=([%d.]+)")] = true end end
				check.eq(karma["0.0"], true); karma["0.0"] = nil; check.eq(next(karma), nil, "no karma from a friend")
				c.hit(mate(c, own)); local hp = c.hp(); c.hit(mate(c, own)); check.eq(c.hp() < hp, true, "it takes HP")
			end
			for _ = 1, 45 do for _, p in ipairs(c.l) do if p ~= own then c.hit(p) end end c.step(1) end
			check.eq(c.wait(443), own); c.press(own, 443); c.step(1); check.eq(c.held(), own.id .. ":255"); c.step(100)
			check.eq(c.held(), ""); check.eq(c.b.nw.MSlot, 191, "dazed")
			for _, p in ipairs(c.l) do if p ~= own then for _, k in ipairs({ "cap", "watch", "capwo", "capwi", "camreset" }) do check.eq(p.nw2["kh2sora_" .. k] or 0, 0, k) end end end
		end)
	end
end)

check.run("two clients press Burst Frontier in one tick: one hold, the other press is refused with its reason; 4 and 8 fighters", function()
	for _, n in ipairs({ 4, 8 }) do
		chainFight(n, function(c)
			local own = c.wait(444)
			c.press(own, 444); c.press(mate(c, own), 444); c.step(2)
			check.eq(c.held(), own.id .. ":252"); check.eq(count("^BOSS chain %d+$"), 1); check.eq(count("^BOSS rc %d+ cmd=444"), 1); check.eq(has("^BOSS press refused " .. mate(c, own).id .. " cmd=444") ~= nil, true)
		end)
	end
end)

check.run("the owner is beaten or leaves the server in 252, in Overtaker, in Clear Light, the friends hit on: he is free in that tick, camera too, nobody else gets anything; Clear Light still ends in his daze; then a friend's dive; 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, how in ipairs({ "PlayerDeath", "PlayerDisconnected" }) do
			for _, at in ipairs({ 252, 254, 255 }) do
				chainFight(n, function(c)
					local w, own = n .. " " .. how .. " " .. at, nil
					local function all() for _, p in ipairs(c.l) do if p ~= own then c.hit(p) end end end
					if at == 252 then own = c.wait(444); c.press(own, 444); c.step(5) else own = overtaker(c) end
					if at == 255 then
						for _ = 1, 70 do if c.screen[own.id] ~= 443 then all(); c.step(1) end end
						c.press(own, 443); c.step(5)
					end
					check.eq(c.held(), own.id .. ":" .. at, w)
					if at == 252 then check.eq(own.nw2.kh2sora_watch > 0, true, w)
					else check.eq(require("kh2sora.core.bosscmd").cam_read(own.nw2.kh2sora_cam).name, at == 254 and "00" or "10", w .. ": his camera") end
					local cam = own.nw2.kh2sora_cam
					if how == "PlayerDeath" then own.alive = false end
					hooks[how .. "/kh2sora_boss"](own)
					check.eq(c.held(), "", w); clear(own, false, w); check.eq(own.nw2.kh2sora_boss, NULL, w .. ": his camera is over (cl_boss.lua: with the fight)")
					if n == 1 then c.step(1); check.eq(count("^BOSS lost"), 1); own.alive = true; return end
					local slot = c.b.nw.MSlot
					for i = 1, at == 255 and 78 or 75 do
						all(); c.step(1); check.eq(c.held(), "", w)
						if at ~= 252 then check.eq(c.b.nw.MSlot, slot, w .. ": he plays it on, tick " .. i) end
						for _, p in ipairs(c.l) do check.eq(c.screen[p.id] == 490 or c.screen[p.id] == 443, false, "nobody has the next command"); if p ~= own then clear(p, true, w) end end
					end
					if at == 255 then c.step(12); check.eq(c.b.nw.MSlot, 191, w .. ": dazed") end
					check.eq(own.nw2.kh2sora_cam, cam, w .. ": no new camera")
					check.eq(c.wait(444) ~= own, true, w); own.alive = true
				end)
			end
		end
	end
end)

check.run("gone in Overtaker: removed, switched off, the map cleaned: everybody is free in that tick; 1, 4 and 8 fighters", function()
	local ends = {
		removed = function(c) cmds.kh2sora_dbg_boss_end(c.l[1]) end,
		off = function() cv.kh2sora_feature_bosses = "0"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "1", "0"); cv.kh2sora_feature_bosses = "1" end,
		cleaned = function(c) c.b:Remove() end,
	}
	for _, n in ipairs({ 1, 4, 8 }) do
		for what, fn in pairs(ends) do
			chainFight(n, function(c)
				overtaker(c); fn(c)
				check.eq(c.held(), "", what)
				for _, p in ipairs(c.l) do
					for _, k in ipairs({ "watch", "capwo", "capwi" }) do check.eq(p.nw2["kh2sora_" .. k] or 0, 0, what .. " " .. k) end
					check.eq(p.nw2.kh2sora_boss, NULL, what .. ": no fight on his screen"); check.eq(KH2Sora.BossHolding(p), false)
				end
			end)
		end
	end
end)

check.run("a press that comes late by its player's ping (D-BOSS-94), through the server: the news and the press each held back by a ping still count; past that none; a friend's ping is not his; 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, c in ipairs({ { 0, 3, 8 }, { 30, 9, 13 }, { 60, 14, 19 }, { 120, 25, 30 }, { 200, 39, 45 } }) do -- ms; ticks after the end: with both waits; too late
			for i, wait in ipairs({ c[2], c[3] }) do
				chainFight(n, function(f)
					local own = f.wait(444)
					for _, p in ipairs(f.l) do p.ping = p == own and c[1] or 500 end
					own.pos = Vector(420, 0, 0) -- (out of the row's reach: the command is gone in the middle of his dive)
					f.step(1); while f.screen[own.id] == 444 do f.step(1) end
					f.step(wait - 1); check.eq(f.b.nw.MSlot, 209, "still the same dive")
					f.press(own, 444); f.step(1)
					check.eq(f.held(), i == 1 and own.id .. ":252" or "", ("%d fighters, %d ms, %d ticks after the end"):format(n, c[1], wait))
					for _, p in ipairs(f.l) do p.ping = nil end
				end)
			end
		end
	end
end)
