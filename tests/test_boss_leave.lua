-- Out of a boss fight by one's own word (decided, 2026-12-25; D-BOSS-219): the words and rows (core/bossspawn.lua, core/bosspage.lua, core/setmenu.lua), then sv_boss.lua, sv_bossleave.lua and the
-- real fade of sv_townload.lua together on lib/svboss_stub.lua, on a map without the town. From the hidden arena, and what the screens show: tests/test_town_arena.lua.
setfenv(1, require("lib.svboss_stub"))
local P, BS, M = require("kh2sora.core.bosspage"), require("kh2sora.core.bossspawn"), require("kh2sora.core.setmenu")
local Load = require("kh2sora.core.townload")

-- ---------------------------------------------------------------- the menu
local env, rows, st
local function menu(o)
	env = { str = function(n) return n == "kh2sora_feature_bosses" and "1" or "0" end, def = function() return "0" end, sora = true, bosses = "roxas=Roxas;axel=Axel", boss_fight = true }
	for k, v in pairs(o) do env[k] = v end
	rows, st = M.rows(), M.new()
	st.cat = 2
end
local function shown() local o = {} for i, r in ipairs(M.list(st, rows, env)) do o[i] = r.label end return table.concat(o, " | ") end
local function ev(e) return M.route(st, rows, env, e or {}) end
local function cmd(o) return o.run and table.concat(o.run[1], " ") or nil end
local LEAVE, END, REST = "Leave the fight", "End the fight for everyone", "Data Roxas | Data Axel | Boss difficulty"

check.run("the rows: a fighter's own way out first, the host's under it; neither while no fight is on, nor for who has nothing to end", function()
	menu({ boss_in = true }) check.eq(shown(), LEAVE .. " | " .. REST)
	menu({ boss_in = true, boss_others = true }) check.eq(shown(), LEAVE .. " | " .. REST, "a guest ends nobody's fight")
	menu({ boss_in = true, may_set = true }) check.eq(shown(), LEAVE .. " | " .. REST, "alone: the second would do the same")
	menu({ boss_in = true, boss_others = true, may_set = true }) check.eq(shown(), LEAVE .. " | " .. END .. " | " .. REST)
	menu({ boss_others = true, may_set = true }) check.eq(shown(), END .. " | " .. REST, "a host who only looks on")
	menu({ may_set = true }) check.eq(shown(), END .. " | " .. REST, "they are still on their way to the hidden arena")
	menu({ boss_others = true }) check.eq(shown(), REST, "beaten, or never in it")
	menu({ boss_fight = false, boss_in = false, may_set = true }) check.eq(shown(), REST)
end)

check.run("chosen: the menu closes and the command goes out, both ways; the texts are in KH2's letters", function()
	menu({ boss_in = true, boss_others = true, may_set = true })
	ev() local o = ev({ confirm = true }) check.eq(cmd(o), "kh2sora_boss_leave") check.eq(o.close, true)
	menu({ boss_in = true, boss_others = true, may_set = true })
	ev() ev({ down = true }) o = ev({ confirm = true }) check.eq(cmd(o), "kh2sora_boss_leave all") check.eq(o.close, true)
	for _, r in ipairs(M.list(st, rows, env)) do check.eq((r.label .. M.say(r.help, env)):find("[;=_*@]"), nil, r.label) end
end)

check.run("never by accident: the press that turned the page, or one meant for \"Start the fight\" as somebody else's fight begins, leaves nothing; nor does one meant for Leave call a boss", function()
	menu({ boss_in = true }) st.cat = 1 ev({ next = true, hold = true }) check.eq(ev({ confirm = true, hold = true }).run, nil)
	menu({ boss_fight = false }) ev() env.boss_fight, env.boss_in = true, true local o = ev({ confirm = true }) check.eq(o.run, nil) check.eq(o.sound, "error")
	menu({ boss_in = true }) ev({ now = 1 }) env.boss_fight, env.boss_in = false, false o = ev({ confirm = true, now = 1.1 }) check.eq(o.run, nil) check.eq(o.sound, "error")
end)

check.run("the search finds it by what one would type, from every page", function()
	for _, w in ipairs({ "quit", "stop", "give up", "end", "leave", "exit", "quit boss", "surrender" }) do
		menu({ boss_in = true, boss_others = true, may_set = true }) st.cat, st.query = 1, w
		check.eq(shown():find(LEAVE, 1, true) ~= nil and shown():find(END, 1, true) ~= nil, true, w .. ": " .. shown())
		menu({ boss_fight = false }) st.cat, st.query = 1, w check.eq(shown():find(LEAVE, 1, true), nil, w)
	end
end)

check.run("the rules: who may, and the plain words", function()
	check.eq(BS.leave({ busy = true, fight = true, fights = true }), "leave") check.eq(BS.leave({ busy = true, fight = true, fights = true, all = true, admin = true }), "all")
	check.eq(BS.leave({ busy = true }), "leave", "on their way: it waits") check.eq(BS.leave({ busy = true, all = true, admin = true }), "all")
	for why, e in pairs({ nofight = {}, notin = { busy = true, fight = true, admin = true }, noend = { busy = true, fight = true, fights = true, all = true } }) do
		local what, no = BS.leave(e) check.eq(what, nil) check.eq(no, why) check.eq(BS.refuse_line(why):find("cannot be spawned"), nil, why)
	end
end)

-- ---------------------------------------------------------------- the server
_G.MOVETYPE_WALK, _G.MOVETYPE_NOCLIP = 2, 8
_G.GetGlobal2String = function(k, d) return g2[k] or d end
hook.Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end
net.Send = net.Send or function() end
KH2Sora.Town, KH2Sora.TownLoad, KH2Sora.TownPass = require("kh2sora.core.town"), Load, require("kh2sora.core.townpass")
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_townload.lua"))()
KH2Sora.TownTools = { walks = function(p) return p.alive end } -- (sv_town.lua's, the town has never stood here)
KH2Sora.TownBring = function(p, at, yaw) p.pos = at p.rest = (p.rest or 0) + 1 p.eye = Angle(0, yaw, 0) if p.mode ~= 0 then p.mode = 0 end end
local RING = 900
local p3, p4 = mkply(3, 300, 0), mkply(4, 5000, 0) -- (1 = the host, IsListenServerHost)
for _, p in ipairs(players) do
	p.mhp = 100 p.hp = 100
	function p:GetMaxHealth() return self.mhp end
	function p:SetMaxHealth(n) self.mhp = n end
	function p:Health() return self.hp end
	function p:SetHealth(n) self.hp = n end
	function p:Freeze(b) self.frozen = b end
	function p:IsFrozen() return self.frozen == true end
	function p:InVehicle() return false end
	function p:SetLocalVelocity() end
	function p:SetMoveType() end
	function p:GetMoveType() return 2 end
end
cv.kh2sora_feature_bosses = "1"
cmds.kh2sora_dbg_boss_testscript(p1)

local boss, heard
heard = 0
local function begin(list) -- a fight with the first n players
	for i, x in ipairs({ 100, -100, 300, 5000 }) do
		local p = players[i]
		p.pos, p.alive, p.hp, p.mhp, p.nw2, p.hurt, p.rest, p.kh2sora_drive = Vector(list[i] and x or 5000 + 100 * i, 0, 0), true, 100, 100, {}, {}, 0, nil
	end
	now, logs, chat, sent, heard = now + 5, {}, {}, {}, 0
	cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
	boss = made[#made]
	check.eq(boss.removed, false, table.concat(logs, " | "))
end
local function step(n, each) for _ = 1, n or 1 do
	now = now + 1 / 60
	if hooks["Tick/kh2sora_boss_quit"] then hooks["Tick/kh2sora_boss_quit"]() end
	for _, e in ipairs(made) do if not e.removed then e:Think() end end
	for i = heard + 1, #sent do -- (each PC says that its picture is there)
		local m = sent[i]
		if m.name == "kh2sora_town_go" and m.u[1] == 2 then inmsg[1] = m.u[2] recv.kh2sora_town_go(nil, m.to) end
	end
	heard = #sent
	if each then each() end
end end
local function leave(p, word) return cmds.kh2sora_boss_leave(p, nil, { word }) end
local function isin(p) return KH2Sora.BossFighter(p) ~= nil end
local function dist(p) return math.sqrt((p.pos.x - boss.nw.RingX) ^ 2 + (p.pos.y - boss.nw.RingY) ^ 2) end
local function talk(line) local n = 0 for _, l in ipairs(chat) do if l:find(line, 1, true) then n = n + 1 end end return n end
local function calm(what) -- nothing of ours goes on
	check.eq(hooks["Tick/kh2sora_boss_quit"], nil, what .. ": a hook") check.eq(hooks["PlayerDisconnected/kh2sora_boss_quit"], nil, what) check.eq(hooks["EntityTakeDamage/kh2sora_townload"], nil, what .. ": hurt again")
	for _, p in ipairs(players) do check.eq(p.frozen == true, false, what .. ": held " .. p.id) end
end
local function clean(p, what)
	check.eq(p.nw2.kh2sora_boss, NULL, what .. ": his bar, commands, song, arena") check.eq(p.nw2.kh2sora_introt, 0, what) check.eq(p.nw2.kh2sora_cap or 0, 0, what .. ": held") check.eq(p.nw2.kh2sora_finish or 0, 0, what .. ": no end scene")
	check.eq(p.nw2.kh2sora_down or 0, 0, what .. ": not beaten") check.eq(p.alive, true, what) check.eq(p.mhp, 100, what .. ": his own max health")
end

check.run("alone: dark, out, light where he stood; the boss goes at once, neither won nor lost; the next fight can be called", function()
	begin({ 1 }) step(30) p1.hp = p1.mhp * 0.5 local x = p1.pos.x
	leave(p1) check.eq(hooks["Tick/kh2sora_boss_quit"] ~= nil, true)
	step(20) check.eq(isin(p1), true, "not before it is dark") check.eq(p1.frozen, true) check.eq(boss.removed, false) check.eq(hooks["EntityTakeDamage/kh2sora_townload"](p1), true, "nothing hurts him now")
	step(15) check.eq(isin(p1), false) check.eq(boss.removed, true) check.eq(g2.kh2sora_boss_on, "") clean(p1, "out") check.eq(p1.hp, 50, "his health keeps its share: nothing to win by it")
	check.eq(p1.pos.x, x) check.eq(p1.rest, 1, "at rest")
	step(300) calm("after")
	check.eq(count("^BOSS out 1 quit$"), 1) check.eq(count("^BOSS quit$"), 1) check.eq(count("^BOSS lost"), 0) check.eq(count("^BOSS won"), 0) check.eq(count("^BOSS finish"), 0) check.eq(count("^BOSS leave"), 0, "he does not stand there on") check.eq(count("ERROR"), 0)
	local fades = {} for _, m in ipairs(sent) do if m.name == "kh2sora_town_go" and m.to == p1 then fades[#fades + 1] = m.u[1] .. ":" .. m.u[2] end end
	check.eq(table.concat(fades, " "), "1:254 2:254 3:254")
	begin({ 1 }) check.eq(isin(p1), true) cmds.kh2sora_dbg_boss_end(p1)
end)

check.run("with friends: he alone; outside the ring, he reads that the next one is his; he does not come back in; the fight goes on, and the last one ends it for the beaten one too", function()
	begin({ 1, 1, 1 }) step(30) leave(p2) step(40)
	check.eq(isin(p2), false) check.eq(isin(p1) and isin(p3), true) check.eq(boss.removed, false) check.eq(dist(p2) >= RING, true, "outside: " .. dist(p2)) clean(p2, "out")
	check.eq(talk("2: You are out of this fight. You can join the next one."), 1)
	p2.pos = Vector(0, 0, 0) step(2) check.eq(dist(p2) >= RING, true, "put out again") check.eq(isin(p2), false)
	local n = #p2.hurt step(400) check.eq(#p2.hurt, n, "nothing of his meets him any more") check.eq(boss.removed, false) calm("one out")
	falls(p1) step(5) check.eq(boss.removed, false)
	leave(p3) step(40) check.eq(boss.removed, true) check.eq(g2.kh2sora_boss_on, "") check.eq(count("^BOSS quit$"), 1) clean(p3, "the last")
	back(p1) step(200) calm("after") check.eq(count("ERROR"), 0)
end)

check.run("a beaten friend still lies there as the last one leaves: the boss stays for him until his new life", function()
	begin({ 1, 1 }) step(30) p2.nw2.kh2sora_down = now KH2Sora.BossDown(p2) step(3)
	leave(p1) step(40) clean(p1, "the last") check.eq(g2.kh2sora_boss_on, "", "the fight is over") check.eq(boss.removed, false)
	p2.nw2.kh2sora_down = nil back(p2) check.eq(boss.removed, true) step(100) calm("after") check.eq(count("ERROR"), 0)
end)

check.run("two in one tick, and the last two at that", function()
	begin({ 1, 1 }) step(30) leave(p1) leave(p2) step(40)
	check.eq(boss.removed, true) clean(p1, "one") clean(p2, "two") check.eq(count("^BOSS quit$"), 1) step(200) calm("after") check.eq(count("ERROR"), 0)
end)

check.run("the host ends it for everyone, also when he is not in it; the others read why; a guest is refused", function()
	begin({ 1, 1 }) step(30) leave(p2, "all") check.eq(chat[#chat], "2: " .. BS.refuse_line("noend")) step(60) check.eq(isin(p1) and isin(p2), true)
	leave(p1, "ALL") step(40) check.eq(boss.removed, true) clean(p1, "host") clean(p2, "guest") check.eq(talk("2: " .. BS.ENDED), 1) check.eq(talk("1: " .. BS.ENDED), 0) step(200) calm("after")
	begin({ 1, 1, 1 }) step(30) leave(p1) step(200) check.eq(isin(p1), false) check.eq(isin(p2) and isin(p3), true)
	leave(p1, "all") step(40) check.eq(boss.removed, true) clean(p2, "2") clean(p3, "3") step(200) calm("after") check.eq(count("ERROR"), 0)
	begin({ 1, 1 }) step(30) leave(NULL, "all") step(40) check.eq(boss.removed, true, "the server's console") step(200) leave(NULL) check.eq(count("quit refused"), 1)
end)

check.run("in KH2's start scene, on his mark: out of it, the scene goes on for the other", function()
	local def = require("kh2sora.core.bosstest").def()
	def.name, def.label, def.ring, def.start, def.start_at = "leavescene", "Scene", 700, require("lib.startcam")(), { 165, 185 }
	KH2Sora.BossRegister("leavescene", def)
	begin({ 1, 1 }) cmds.kh2sora_dbg_boss_end(p1) now = now + 5
	p1.pos, p2.pos, p1.nw2, p2.nw2 = Vector(100, 0, 0), Vector(-100, 0, 0), {}, {}
	cmds.kh2sora_boss_spawn(p1, nil, { "leavescene", "story" }) boss = made[#made] step(20)
	check.eq(KH2Sora.BossOpening(p2), true, "the scene runs") leave(p2) step(45)
	check.eq(KH2Sora.BossOpening(p1), true, "it still does") check.eq(isin(p2), false) clean(p2, "scene") check.eq(dist(p2) >= boss.nw.RingR, true) check.eq(isin(p1), true)
	leave(p1) step(200) check.eq(boss.removed, true) clean(p1, "both") calm("after") check.eq(count("ERROR"), 0)
end)

check.run("held by the boss: let go in the dark, his camera, white and hold are gone; the boss's script goes on for the other, or ends", function()
	local BossTest, A = require("kh2sora.core.bosstest"), require("lib.bdxasm")
	local def = t7b_def(A, BossTest) def.name = "leavehold" def.captures[253].len, def.captures[253].loop_top = 3000, 0
	KH2Sora.BossRegister("leavehold", def)
	for _, two in ipairs({ true, false }) do
		for i = 1, 2 do local p = players[i] p.pos, p.alive, p.nw2, p.mhp, p.hp = Vector(i == 1 and 100 or two and -200 or 6000, 0, 0), true, {}, 100, 100 end
		p3.pos, now, logs = Vector(7000, 0, 0), now + 5, {}
		cmds.kh2sora_boss_spawn(p1, nil, { "leavehold", "story" }) boss = made[#made] step(20)
		check.eq((p1.nw2.kh2sora_cap or 0) > 0, true, "held")
		leave(p1) step(60)
		check.eq(isin(p1), false) clean(p1, "held") check.eq(p1.nw2.kh2sora_capcam, "") check.eq(p1.nw2.kh2sora_capwo or 0, 0) check.eq(p1.nw2.kh2sora_watch or 0, 0) check.eq(boss.removed, not two)
		step(200) check.eq(count("ERROR"), 0, table.concat(logs, " | ")) calm("after") cmds.kh2sora_dbg_boss_end(p1)
	end
end)

check.run("in the middle of a Drive change: it stays dark until he has the form, at most a few seconds; he is not frozen for it, or GMod runs no step of his and the form never comes", function()
	begin({ 1 }) step(30) local g, left = { pending = true }, 60 p1.kh2sora_drive = g leave(p1)
	step(50, function() if not p1.frozen and g.pending then left = left - 1 end end)
	check.eq(isin(p1), true, "dark, still in it") check.eq(p1.frozen == true, false) check.eq(hooks["EntityTakeDamage/kh2sora_townload"](p1), true, "nothing hurts him")
	step(40, function() if not p1.frozen and left > 0 then left = left - 1 if left == 0 then g.pending = false end end end)
	check.eq(left, 0, "he had his steps") check.eq(isin(p1), false) clean(p1, "form") step(200) calm("after")
	begin({ 1 }) step(30) p1.kh2sora_drive = { pending = true } leave(p1) step(math.ceil((Load.OUT + Load.MOST) * 60) + 5) check.eq(isin(p1), false, "never for ever") step(200) calm("after")
	begin({ 1 }) step(30) p1.frozen = true p1.kh2sora_drive = { pending = true } leave(p1) step(20) check.eq(p1.frozen, true, "somebody else holds him: that is not ours") p1.kh2sora_drive.pending = false step(300) check.eq(p1.frozen, true) p1.frozen = nil calm("after")
end)

check.run("it is decided another way while it gets dark: beaten, won, dead by a command, gone from the server, no Sora any more: no second end, light again, nobody is held", function()
	begin({ 1 }) step(30) leave(p1) step(10) cmds.kh2sora_dbg_boss_hp(p1, nil, { "1" }) cmds.kh2sora_dbg_boss_hit(p1, nil, { "1", "9999" }) step(2)
	check.eq(count("^BOSS won"), 1) check.eq((p1.nw2.kh2sora_finish or 0) > 0, true, "his end scene") check.eq(count(" quit$"), 0) step(700) calm("won") check.eq(boss.removed, true)
	begin({ 1, 1 }) step(30) leave(p2) step(10) falls(p2) step(100) check.eq(count("^BOSS out 2 dead$"), 1) check.eq(count(" quit$"), 0) calm("dead") check.eq(boss.removed, false) back(p2)
	p1.alive = true leave(p1) step(10) p1.sora = false step(60) p1.sora = true check.eq(count("^BOSS out 1 model$"), 1) calm("model") check.eq(boss.removed, true)
	begin({ 1, 1 }) step(30) leave(p2) step(10) p2.removed = true hooks["PlayerDisconnected/kh2sora_boss"](p2) hooks["PlayerDisconnected/kh2sora_boss_quit"](p2) step(60) p2.frozen = nil calm("gone") p2.removed = nil check.eq(isin(p1), true)
	leave(p1) step(10) cmds.kh2sora_dbg_boss_end(p1) step(60) calm("ended") check.eq(count("ERROR"), 0)
end)

check.run("refused in one plain line: nobody's fight, not in it, beaten; a flood of asks is one a second", function()
	begin({ 1, 1 }) step(30)
	leave(p4) check.eq(chat[#chat], "4: " .. BS.refuse_line("notin")) check.eq(isin(p1) and isin(p2), true)
	local n = #chat for _ = 1, 50 do leave(p4) end check.eq(#chat, n, "dropped")
	step(70) leave(p4) check.eq(#chat, n + 1)
	for _ = 1, 20 do leave(p2) end step(20) for _ = 1, 20 do leave(p2) end step(200) check.eq(count("^BOSS out 2 quit$"), 1) check.eq(count("^BOSS quit asked by=2$"), 1)
	leave(p2) check.eq(chat[#chat], "2: " .. BS.refuse_line("notin"), "he is out already")
	cmds.kh2sora_dbg_boss_end(p1) step(70) leave(p1) check.eq(chat[#chat], "1: " .. BS.refuse_line("nofight")) calm("after")
end)

check.run("the fighters are still on their way to the hidden arena: it waits for the fight, or is forgotten with it", function()
	for _, how in ipairs({ "leave", "all", "none" }) do
		now = now + 5 logs, chat = {}, {}
		for i = 1, 2 do local p = players[i] p.pos, p.alive, p.nw2, p.mhp, p.hp = Vector(i == 1 and 100 or -100, 0, 0), true, {}, 100, 100 end
		p3.pos = Vector(7000, 0, 0)
		local go
		KH2Sora.TownArenaCan, KH2Sora.TownArenaNear, KH2Sora.TownArenaGo = function() return true end, function(_, p) return p.id < 3 end, function(_, _, fn) go = fn return true end
		local find = KH2Sora.RingFind KH2Sora.RingFind = function() return nil, "blocked" end
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" }) KH2Sora.RingFind = find
		KH2Sora.TownArenaCan = nil
		check.eq(go ~= nil and g2.kh2sora_boss_on == "1", true) local n = #made
		leave(p1, how == "all" and "all" or nil) step(100) check.eq(#chat, 0, "no refusal")
		go(how ~= "none" and find(Vector(0, 0, 0), p1) or nil, p1)
		if how == "none" then step(5) check.eq(#made, n) else
			boss = made[#made] step(60) check.eq(isin(p1), false) check.eq(isin(p2), how == "leave") check.eq(boss.removed, how == "all") clean(p1, how)
		end
		step(200) calm(how) check.eq(count("ERROR"), 0, table.concat(logs, " | ")) cmds.kh2sora_dbg_boss_end(p1)
	end
end)

check.run("he is leaving: KH2Sora.BossLeaving, from the word until he is out (sv_drive.lua takes no Drive then)", function()
	begin({ 1, 1 }) step(30) check.eq(KH2Sora.BossLeaving(p1), false)
	leave(p1) check.eq(KH2Sora.BossLeaving(p1), true) step(10) check.eq(KH2Sora.BossLeaving(p1), true) check.eq(KH2Sora.BossLeaving(p2), false) step(40) check.eq(KH2Sora.BossLeaving(p1), false) cmds.kh2sora_dbg_boss_end(p1)
end)
check.run("another fade takes the place of his while it gets light: he can leave the next fight; asked while the old light still comes, nobody is held", function()
	begin({ 1 }) step(30) leave(p1) repeat step(1) until not isin(p1) now = now + 1.1 cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" }) boss = made[#made] check.eq(isin(p1), true) check.eq(p1.frozen, true)
	leave(p1) step(100) check.eq(isin(p1), false) check.eq(boss.removed, true) step(100) calm("ring")
	local told = {} for i = 1, 2 do KH2Sora.TownFade(p2, { to = Load.HERE, any = true, stop = function() return false end, put = function() end, over = function(_, why) told[#told + 1] = i .. why end }) end
	check.eq(table.concat(told, " "), "1anew") for _ = 1, 300 do now = now + 1 / 60 KH2Sora.TownFadeStep(p2) end check.eq(table.concat(told, " "), "1anew 2done") calm("two fades")
	-- his old light still comes, a friend's fight is on its way to the arena: he may ask, and his own fade goes to its end
	begin({ 1 }) step(30) leave(p1) repeat step(1) until not isin(p1)
	local go KH2Sora.TownArenaCan, KH2Sora.TownArenaNear, KH2Sora.TownArenaGo = function() return true end, function(_, p) return p == p2 end, function(_, _, fn) go = fn return true end
	local find = KH2Sora.RingFind KH2Sora.RingFind = function() return nil, "blocked" end p2.pos = Vector(0, 0, 0) now = now + 2 cmds.kh2sora_boss_spawn(p2, nil, { "test", "story" }) KH2Sora.RingFind, KH2Sora.TownArenaCan = find, nil
	check.eq(g2.kh2sora_boss_on, "1") leave(p1) step(400) check.eq(p1.frozen, false, "light again") go(nil) step(5) calm("nobody came")
end)
