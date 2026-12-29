-- What the enemies cost, by part (core/mobstat.lua) with a made-up clock and heap; the switches and the measuring of sh_debug.lua on the stubs of
-- tests/test_sv_mob.lua; the live files tests/live/mobs_*.live. No KH2 data.
setfenv(1, require("lib.svboss_stub"))
local M = require("kh2sora.core.mobstat")
local t, kb = 0, 1000 -- s, KB
local function spend(ms, k) t = t + ms / 1000; kb = kb + (k or 0) end
local function new(o)
	t, kb = 0, 1000
	o = o or {}
	return M.new({ clock = function() return t end, heap = function() return kb end, parts = { "script", "traces", "hits" }, every = o.every or 1 })
end
-- n frames of 10 ms, body() in each; what the last frame() gave
local function frames(S, n, body, heads, hole, mark)
	local w
	for _ = 1, n do
		local t0 = t
		if body then body() end
		t = math.max(t, t0 + 0.010)
		w = M.frame(S, heads or 3, hole, mark) or w
	end
	return w
end

check.run("the parts add up: a part inside another counts once, the rest is `other`", function()
	local S = new()
	local trace = M.part(S, "traces", function() spend(0.5) end)
	local script = M.part(S, "script", function() spend(1); trace(); trace(); spend(1) end)
	local tick = M.root(S, function() spend(0.25); script(); spend(0.25) end)
	M.frame(S, 3)
	local w = frames(S, 101, tick)
	check.eq(w.hole, nil)
	check.near(w.parts.script.mean, 2, 1e-6); check.near(w.parts.traces.mean, 1, 1e-6); check.near(w.parts.hits.mean, 0, 1e-6); check.near(w.parts.other.mean, 0.5, 1e-6)
	check.near(w.all.mean, 3.5, 1e-6)
	local sum = 0
	for _, p in pairs(w.parts) do sum = sum + p.mean end
	check.near(sum, w.all.mean, 1e-6)
	check.near(w.frame.mean, 10, 1e-6)
end)

check.run("outside a tick of the enemies nothing is counted (a boss uses the same functions)", function()
	local S = new()
	local n = 0
	local send = M.part(S, "script", function() n = n + 1; spend(1) end)
	M.frame(S, 3)
	local w = frames(S, 101, send)
	check.eq(n, 101); check.near(w.all.mean, 0, 1e-9); check.near(w.parts.script.mean, 0, 1e-9)
end)

check.run("several roots in one frame are one sample; a root may name its part", function()
	local S = new()
	local a, b = M.root(S, function() spend(1) end, "script"), M.root(S, function() spend(2) end, "hits")
	M.frame(S, 3)
	local w = frames(S, 101, function() a(); spend(3); b(); a() end)
	check.near(w.parts.script.mean, 2, 1e-6); check.near(w.parts.hits.mean, 2, 1e-6); check.near(w.all.mean, 4, 1e-6); check.near(w.parts.other.mean, 0, 1e-6)
end)

check.run("a root inside a root is a part of it, not a second tick", function()
	local S = new()
	local inner = M.root(S, function() spend(1) end, "hits")
	local outer = M.root(S, function() spend(1); inner() end)
	M.frame(S, 3)
	local w = frames(S, 101, outer)
	check.near(w.all.mean, 2, 1e-6); check.near(w.parts.hits.mean, 1, 1e-6); check.near(w.parts.other.mean, 1, 1e-6)
end)

check.run("arguments, all results and nil among them go through; an error comes out as it was and leaves the count right", function()
	local S = new()
	local f = M.part(S, "script", function(a, b, c) return c, nil, a, nil end)
	local bad = M.part(S, "traces", function() spend(1); error({ "mine" }) end)
	local caught
	local tick = M.root(S, function()
		check.eq(select("#", f(1, nil, 3)), 4)
		local x, y, z = f(1, nil, 3)
		check.eq(x, 3); check.eq(y, nil); check.eq(z, 1)
		local ok, e = pcall(bad)
		caught = not ok and e
		spend(2)
	end)
	M.frame(S, 3)
	local w = frames(S, 101, tick)
	check.eq(type(caught) == "table" and caught[1], "mine")
	check.near(w.parts.traces.mean, 1, 1e-6); check.near(w.parts.other.mean, 2, 1e-6)
	local e = select(2, pcall(M.root(S, function() error("here", 0) end)))
	check.eq(e, "here"); check.eq(#S.stack, 0)
end)

check.run("99 %: the few long ones do not hide in the mean, and one alone is not it", function()
	local S, k = new({ every = 2 }), 0
	local tick = M.root(S, function() k = k + 1; spend(k % 50 == 0 and 5 or 1) end)
	M.frame(S, 3)
	local w = frames(S, 201, tick)
	check.near(w.all.p99, 5, 1e-6, "two in a hundred"); check.eq(w.all.mean < 1.2, true)
	S, k = new({ every = 2 }), 0
	tick = M.root(S, function() k = k + 1; spend(k == 50 and 5 or 1) end)
	M.frame(S, 3)
	check.near(frames(S, 201, tick).all.p99, 1, 1e-6)
end)

check.run("a hole: refused with its reason, never averaged", function()
	local function hole(fn) local S = new(); M.frame(S, 3); local w = fn(S); check.eq(w.all, nil, "no numbers"); check.eq(w.parts, nil); return w.hole end
	check.eq(hole(function(S) frames(S, 50); spend(400); return frames(S, 80) end), "stall 410 ms")
	check.eq(hole(function(S) frames(S, 50); return frames(S, 60, nil, 2) end), "heads 3>2")
	check.eq(hole(function(S) frames(S, 50, nil, 3, "debug log"); return frames(S, 60) end), "debug log")
	check.eq(hole(function(S) M.fresh(S); frames(S, 50, nil, 3, nil, "-"); return frames(S, 60, nil, 3, nil, "think") end), "switched ->think")
	check.eq(hole(function(S) local w; for _ = 1, 6 do t = t + 0.2; w = M.frame(S, 3) or w end; return w end), "few 5")
end)

check.run("after a hole the next window is clean again, and windows are numbered", function()
	local S = new()
	M.frame(S, 3); frames(S, 50)
	local a = frames(S, 60, nil, 2)
	local b = frames(S, 101, nil, 2)
	check.eq(a.k, 1); check.eq(a.hole ~= nil, true); check.eq(b.k, 2); check.eq(b.hole, nil); check.eq(b.heads, 2)
end)

check.run("a new case starts from nothing", function()
	local S = new()
	M.frame(S, 3); frames(S, 50); M.fresh(S)
	spend(900)
	check.eq(M.frame(S, 7), nil)
	local w = frames(S, 101, nil, 7)
	check.eq(w.hole, nil); check.eq(w.k, 1); check.eq(w.heads, 7)
end)

check.run("garbage: what ours makes a second, also while the collector takes some away; and everybody's", function()
	local S, k = new(), 0
	local tick = M.root(S, function() k = k + 1; spend(1, 10); if k % 4 == 0 then kb = kb - 500 end end)
	M.frame(S, 3)
	local w = frames(S, 101, function() tick(); kb = kb + 30 end)
	check.near(w.gar, 10 * 100 / 1024, 1e-3, "10 KB, 100 times a second"); check.near(w.garall, 40 * 100 / 1024, 1e-3)
end)

check.run("counts and bytes: a second, by player", function()
	local S = new()
	local ask = M.part(S, "traces", function() spend(0.1) end, "asked")
	local tick = M.root(S, function() ask(); ask(); M.count(S, "traced", 1); M.sent(S, 12, 50); M.sent(S, 13, 100); M.sent(S, 12, 50) end)
	M.sent(S, 12, 9999) -- (no enemy's tick)
	M.frame(S, 3)
	local w = frames(S, 101, tick)
	check.near(w.counts.asked, 2, 1e-6, "a tick"); check.near(w.counts.traced, 1, 1e-6)
	check.near(w.net[12], 10000, 1); check.near(w.net[13], 10000, 1)
end)

check.run("off: the wrapped functions still work and count nothing", function()
	local S, n = new(), 0
	local f = M.part(S, "script", function() n = n + 1; return n end)
	local r = M.root(S, f)
	S.on = false
	check.eq(r(), 1); check.eq(S.now.script or 0, 0)
end)

check.run("the measuring's own toll is told", function()
	local S = new()
	local f = M.part(S, "script", function() end)
	local tick = M.root(S, function() for _ = 1, 9 do f() end end)
	S.unit = 0.001 -- ms a call
	M.frame(S, 3)
	check.near(frames(S, 101, tick).toll, 0.010, 1e-6)
end)

check.run("a line: every part by name; a refused one has no number to misread", function()
	local S = new()
	local tick = M.root(S, M.part(S, "script", function() spend(1) end))
	M.frame(S, 3)
	local w = frames(S, 101, tick)
	w.net[7] = 250
	local l = M.line("sv", "shadow_3", w, "log=0")
	check.eq(l:match("^cost sv case=shadow_3 k=1 n=%d+ s=1%.%d+ heads=3 all=1%.000/1%.000 script=1%.000/1%.000 traces=0%.000/0%.000 hits=0%.000/0%.000 other=0%.000/0%.000 frame=10%.000/10%.000 ") ~= nil, true, l)
	check.eq(l:find(" net=7:250 log=0", 1, true) ~= nil, true, l)
	check.eq(M.line("cl", "x", { k = 4, n = 9, s = 5, heads = 2, hole = "heads 3>2" }, "log=1"), "cost cl case=x k=4 REFUSED log=1 hole=heads 3>2")
end)

-- ------------------------------------------------------------------ the glue in sh_debug.lua, server
cv.kh2sora_feature_enemies, cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "1", "1", "500", "-1", "1"
cv.kh2sora_debug_boss, cv.kh2sora_feature_bosses = "0", "0"
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.bit = require("bit")
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
_G.SysTime = os.clock
_G.CreateConVar = function(k, v) cv[k] = cv[k] or v; return cvar(k) end
_G.scripted_ents = { Register = function() end }
_G.engine = { TickInterval = function() return 1 / 60 end, TickCount = function() return 0 end }
_G.hook.GetTable = function()
	local out = {}
	for k, f in pairs(hooks) do local ev, id = k:match("^([^/]+)/(.+)$"); out[ev] = out[ev] or {}; out[ev][id] = f end
	return out
end
_G.hook.Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end
local create = _G.ents.Create
_G.ents.Create = function(c)
	local e = create(c)
	e.SetHealth = function(s, v) s.health = v end; e.SetMaxHealth = function(s, v) s.maxhealth = v end; e.SetNoDraw = function() end
	return e
end
for _, p in ipairs(players) do
	p.IsFlagSet = function() return false end; p.GetObserverMode = function() return 0 end; p.InVehicle = function() return false end
end
include("kh2sora/sv_ring.lua")
for _, f in ipairs({ "sv_mob", "sv_mobhit", "sh_debug" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
local def, row = require("kh2sora.core.bosstest").mob()
KH2Sora.MobRegister("test", def, row)
_G.net.BytesWritten = function() return 20 end
local function tick(n) for _ = 1, n do now = now + 1 / 60; hooks["Think/kh2sora_mob"](); if hooks["Tick/kh2sora_dbg_mobcost"] then hooks["Tick/kh2sora_dbg_mobcost"]() end end end
local function cost(...) cmds.kh2sora_dbg_mob_cost(p1, nil, { ... }) end
local function put(n) for i = 1, n do assert(KH2Sora.MobSpawn("test", Vector(60 * i, 0, 0), 0, p1)) end end
local function mobs() local l = {}; for e in pairs(KH2Sora.Mobs()) do l[#l + 1] = e end; return l end
local function gone() for _, e in ipairs(mobs()) do KH2Sora.MobRemove(e, "now") end; logs = {} end
-- everything that may be wrapped, to see that all of it is given back
local function wrapped()
	local MR, B, l = KH2Sora.BossShare.load().MobRun, KH2Sora.BossShare, {}
	for _, x in ipairs({ { MR, "frame" }, { MR, "hits" }, { KH2Sora, "MobAttack" }, { B, "sendPlace" }, { B, "sendEvents" }, { B, "flushEvents" }, { B, "sendFade" }, { B, "setRec" },
		{ KH2Sora, "RingLine" }, { KH2Sora, "MapLine" }, { KH2Sora, "MapHull" }, { _G.net, "Send" }, { _G.net, "Broadcast" }, { hooks, "Think/kh2sora_mob" } }) do l[#l + 1] = x[1][x[2]] end
	return l
end
local clock = 0
_G.SysTime = function() clock = clock + 1e-6; return clock end -- (each look at the clock takes a microsecond)
local function real(n) for _ = 1, n do clock = clock + 0.015; tick(1) end end

check.run("measuring: parts, counts and bytes of real enemies; the parts are the whole; everything is given back", function()
	gone()
	local before = wrapped()
	cost("on")
	for i, f in ipairs(wrapped()) do check.eq(f ~= before[i], true, "wrapped " .. i) end
	check.eq(#mobs(), 0); cost("base"); real(400); cost("stop")
	put(5); real(20)
	p1.pos, p2.pos = Vector(100, 1200, 0), Vector(-100, 1200, 0) -- (they walk: RingLine is only asked on the way, MobLine also where they stand)
	cost("test_5"); real(700); cost("stop")
	p1.pos, p2.pos = Vector(100, 0, 0), Vector(-100, 0, 0)
	check.eq(count("REFUSED"), 0, table.concat(logs, " | "))
	local b, l = has("^MOB cost sv case=base k=1 "), has("^MOB cost sv case=test_5 k=2 ")
	check.eq(b ~= nil, true); check.eq(b:find("heads=0 all=0.000/0.000", 1, true) ~= nil or tonumber(b:match(" all=([%d.]+)")) < 0.01, true, b)
	check.eq(l:match(" heads=(%d+)"), "5")
	local sum = 0
	for _, p in ipairs({ "script", "traces", "sending", "hits", "other" }) do
		local v = tonumber(l:match(" " .. p .. "=([%d.]+)/"))
		check.eq(v ~= nil, true, p); sum = sum + v
		if p ~= "hits" then check.eq(v > 0, true, p .. " " .. l) end
	end
	check.near(sum, tonumber(l:match(" all=([%d.]+)/")), 0.004)
	check.eq(tonumber(l:match(" asked=([%d.]+)")) > 0, true, l); check.eq(tonumber(l:match(" traced=([%d.]+)")) > 0, true, l)
	check.eq(l:find(" log=0 off=-", 1, true) ~= nil, true, l)
	check.eq(has("^MOB cost sv end case=test_5 k=2$") ~= nil, true, table.concat(logs, " | "))
	cost("off")
	for i, f in ipairs(wrapped()) do check.eq(f, before[i], "given back " .. i) end
	check.eq(hooks["Tick/kh2sora_dbg_mobcost"], nil)
	real(5); check.eq(#mobs(), 5, "they go on"); gone()
end)

check.run("measuring: hits on players are counted, and what is sent, by player", function()
	gone(); cost("on"); put(3); real(5)
	local hurt = p1.TakeDamageInfo
	p1.TakeDamageInfo = function(...) clock = clock + 0.002; return hurt(...) end; p2.TakeDamageInfo = p1.TakeDamageInfo
	cost("hits"); real(700); cost("stop")
	p1.TakeDamageInfo, p2.TakeDamageInfo = hurt, hurt
	local h = 0
	for _, l in ipairs(logs) do h = math.max(h, tonumber(l:match(" hits=([%d.]+)/") or 0)) end
	check.eq(h > 0, true, table.concat(logs, " | "))
	cost("off"); gone()
end)

check.run("bytes: a message to one, to a list, to all, to a filter; only in the enemies' own tick", function()
	gone(); cost("on"); put(1); real(2)
	local Net = include("kh2sora/core/netend.lua")
	local function say(how, to) net.Start("x"); Net[how](to) end
	local was = KH2Sora.MobHoldTick
	KH2Sora.MobHoldTick = function() say("to", p1); say("to", { p1, p2 }); say("to", { GetPlayers = function() return { p2 } end }); say("all") end
	cost("bytes"); real(400); cost("stop")
	KH2Sora.MobHoldTick = was
	local l = has("^MOB cost sv case=bytes k=1 ")
	local a, b = l:match(" net=1:(%d+),2:(%d+)")
	check.eq(a ~= nil, true, l); check.near(tonumber(a) / tonumber(b), 1, 0.01, "three messages each"); check.near(tonumber(a), 60 / 0.0152, 400, l)
	logs = {}
	cost("outside"); for _ = 1, 400 do clock = clock + 0.015; say("to", p1); hooks["Tick/kh2sora_dbg_mobcost"]() end; cost("stop")
	check.eq(has("case=outside k=1 "):find(" net=- ", 1, true) ~= nil, true)
	cost("off"); gone()
end)

check.run("measuring is refused: the log is on, enemies are there already, not switched on, tools off", function()
	gone(); cv.kh2sora_debug_boss = "1"
	cost("on"); cost("base"); check.eq(count("cost refused: kh2sora_debug_boss is on"), 1, table.concat(logs, " | ")); real(400)
	check.eq(count("^MOB cost sv case="), 0)
	cost("log_test"); real(400); cost("stop"); check.eq(has("case=log_test k=1 .* log=1 ") ~= nil, true, "on purpose, and it says so")
	cv.kh2sora_debug_boss = "0"; cost("off")
	put(1); logs = {}
	cost("on"); check.eq(has("cost refused: 1 of them are there already") ~= nil, true, table.concat(logs, " | ")); check.eq(hooks["Tick/kh2sora_dbg_mobcost"], nil)
	cost("x"); check.eq(has("cost refused: not on") ~= nil, true)
	cv.kh2sora_debug_tools = "0"; logs = {}; cost("on"); check.eq(has("refused: kh2sora_debug_tools is 0") ~= nil, true); cv.kh2sora_debug_tools = "1"
	gone()
end)

check.run("a hole in the game: one goes, the log comes on, a switch, a boss fight: that window is refused", function()
	local function refused(fn, back)
		gone(); cost("on"); put(3); real(5); cost("c"); real(50); fn(); real(400); cost("off")
		if back then back() end
		return has("^MOB cost sv case=c k=1 REFUSED") or table.concat(logs, " | ")
	end
	check.eq(refused(function() KH2Sora.MobRemove(mobs()[1], "now") end):match("hole=(.*)"), "heads 3>2")
	check.eq(refused(function() cv.kh2sora_debug_boss = "1" end, function() cv.kh2sora_debug_boss = "0" end):match("hole=(.*)"), "kh2sora_debug_boss is on")
	check.eq(refused(function() cmds.kh2sora_dbg_mob_off(p1, nil, { "fx", "1" }) end):match("hole=(.*)"), "switched ->fx")
	cmds.kh2sora_dbg_mob_off(p1, nil, { "none" })
	local ring = KH2Sora.BossShare.ring
	check.eq(refused(function() KH2Sora.BossShare.ring = function() return { x = 9000, y = 9000, z = 0, r = 10 } end end, function() KH2Sora.BossShare.ring = ring end):match("hole=(.*)"), "a boss fight")
	gone()
end)

check.run("somebody else's wrapper over ours stays when ours goes, and works", function()
	gone(); cost("on")
	local ours, n = KH2Sora.MobAttack, 0
	KH2Sora.MobAttack = function(...) n = n + 1; return ours(...) end
	local theirs = KH2Sora.MobAttack
	cost("off")
	check.eq(KH2Sora.MobAttack, theirs)
	put(1); real(300); check.eq(n > 0, true); check.eq(count("ERROR"), 0, table.concat(logs, " | "))
	KH2Sora.MobAttack = nil
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mobhit.lua"))()
	gone()
end)

check.run("a part off and on; what it is now is told", function()
	local off, O = function(...) cmds.kh2sora_dbg_mob_off(p1, nil, { ... }) end, KH2Sora.MobOff
	logs = {}
	off("think", "1"); check.eq(O.think, true); check.eq(O.send, false); check.eq(has("^MOB dbg off=think$") ~= nil, true, table.concat(logs))
	off("send", "1"); off("fx", "1"); check.eq(has("^MOB dbg off=fx,send,think$") ~= nil, true); off("think", "0"); check.eq(O.think, false); check.eq(O.fx, true)
	off("none"); check.eq(O.send, false); check.eq(O.fx, false); check.eq(logs[#logs], "MOB dbg off=-")
	off("walk", "1"); check.eq(logs[#logs]:find("ERROR usage", 1, true) ~= nil, true)
	cv.kh2sora_debug_tools = "0"; off("fx", "1"); check.eq(O.fx, false); cv.kh2sora_debug_tools = "1"
end)

check.run("hit all: each once, by who is named, with a player's own sum; a big one beats them all and he did it", function()
	gone(); put(4); real(3)
	cmds.kh2sora_dbg_mob_hit(p1, nil, { "100" })
	check.eq(has("^MOB dbg hit n=4 by=1 power=100 left=4$") ~= nil, true, table.concat(logs, " | "))
	for _, m in pairs(KH2Sora.Mobs()) do local hp, max = require("kh2sora.core.mobrun").hp(m); check.eq(hp < max, true) end
	local first = mobs()[1]
	cmds.kh2sora_dbg_mob_hit(p1, nil, { "1000000", "human2" })
	check.eq(logs[#logs], "MOB dbg hit n=4 by=2 power=1000000 left=0"); check.eq(KH2Sora.MobFight(first).killer, p2)
	real(60); check.eq(#mobs(), 0)
	cmds.kh2sora_dbg_mob_hit(p1, nil, { "x" }); check.eq(logs[#logs]:find("ERROR usage", 1, true) ~= nil, true)
	gone()
end)

-- ------------------------------------------------------------------ a client's pictures
check.run("client: bodies, bone sizes, places and effects by part; a word starts it, 0 gives everything back", function()
	_G.SERVER, _G.CLIENT = false, true
	local was, washooks = KH2Sora, hooks
	hooks, logs = {}, {}
	local Ent = { ManipulateBoneScale = function() clock = clock + 0.0005 end }
	_G.FindMetaTable = function(n) check.eq(n, "Entity"); return Ent end
	_G.CreateClientConVar = _G.CreateConVar
	local list = { { kh2sora_mob = true }, { kh2sora_mob = true } }
	_G.KH2Sora = { Log = was.Log, BossAll = function() return list end, BossDraw = function(e) clock = clock + 0.001; Ent.ManipulateBoneScale(e, 1); return e end }
	local function spends(ev, id, s) _G.hook.Add(ev, id, function() clock = clock + s end) end
	spends("PreRender", "kh2sora_boss_place", 0.0002); spends("PostRender", "kh2sora_boss_place", 0.0001); spends("Think", "kh2sora_bossfx", 0.0003)
	spends("PostDrawTranslucentRenderables", "kh2sora_bossfx", 0.0004); spends("Think", "kh2sora_mobview", 0.0006); spends("Think", "kh2sora_other", 0.002)
	assert(loadfile("addon/kh2sora/lua/kh2sora/sh_debug.lua"))()
	local before = { _G.KH2Sora.BossDraw, Ent.ManipulateBoneScale }
	local olds = {}
	for k, f in pairs(hooks) do olds[k] = f end
	local function pictures(n)
		for _ = 1, n do
			for k, f in pairs(hooks) do if not k:find("mobcost") then f() end end
			for _, e in ipairs(list) do check.eq(_G.KH2Sora.BossDraw(e), e) end
			clock = clock + 0.01
			if hooks["Think/kh2sora_dbg_mobcost"] then hooks["Think/kh2sora_dbg_mobcost"]() end
		end
	end
	local set = cbs.kh2sora_debug_mob_cost
	set(nil, nil, "shadow_2"); pictures(500); set(nil, nil, "0")
	local l = has("^MOB cost cl case=shadow_2 k=1 ")
	check.eq(l ~= nil, true, table.concat(logs, " | "))
	local function ms(p) return tonumber(l:match(" " .. p .. "=([%d.]+)/")) end
	check.near(ms("bodies"), 2, 0.02, l); check.near(ms("scale"), 1, 0.02); check.near(ms("places"), 0.3, 0.02); check.near(ms("effects"), 0.7, 0.02); check.near(ms("other"), 0.6, 0.02)
	check.near(ms("all"), 4.6, 0.06); check.near(ms("frame"), 16.6, 0.1); check.eq(l:match(" heads=(%d+)"), "2"); check.eq(tonumber(l:match(" scaled=([%d.]+)")), 2)
	check.eq(has("^MOB cost cl end case=shadow_2 k=1$") ~= nil, true)
	check.eq(_G.KH2Sora.BossDraw, before[1]); check.eq(Ent.ManipulateBoneScale, before[2])
	for k, f in pairs(olds) do check.eq(hooks[k], f, k) end
	check.eq(hooks["Think/kh2sora_dbg_mobcost"], nil)
	list[3] = {}; logs = {}
	set(nil, nil, "boss"); pictures(500); check.eq(has("k=1 REFUSED .*hole=a boss fight") ~= nil, true); set(nil, nil, "0")
	cv.kh2sora_debug_boss = "1"; list[3] = nil; logs = {}
	set(nil, nil, "x"); pictures(400); check.eq(has("refused: kh2sora_debug_boss is on") ~= nil, true); check.eq(has("case=x"), nil); set(nil, nil, "0")
	cv.kh2sora_debug_boss = "0"
	_G.SERVER, _G.CLIENT, _G.KH2Sora, hooks = true, false, was, washooks
end)

-- ------------------------------------------------------------------ the live files (only in the private repo)
local LIVE = { "mobs_ground", "mobs_cost_test", "mobs_cost", "mobs_cost_mp", "mobs_cost_new", "mobs_cost_new_mp", "mobs_looks", "mobs_mp", "mobs_film" }
if io.open("docs/RESUME.md") then
	local LiveCmd, Policy = require("kh2sora.core.live_cmd"), require("kh2sora.core.live_policy")
	local function slurp(path) local h = assert(io.open(path, "rb"), path); local s = h:read("*a"); h:close(); return (s:gsub("\r", "")) end
	local src = {}
	local p = io.popen('dir /b /s "addon\\*.lua"')
	for l in p:lines() do l = l:gsub("\r", ""); src[#src + 1] = slurp(l) end
	p:close()
	src = table.concat(src, "\n")
	local function read(f) -- -> its commands in order, its comment lines
		local cs, notes = {}, {}
		for l in slurp("tests/live/" .. f .. ".live"):gmatch("[^\n]+") do
			local c, err = LiveCmd.parse_line(l)
			if err then error(f .. ": " .. l .. ": " .. err) end
			if c then cs[#cs + 1] = c else notes[#notes + 1] = l end
		end
		return cs, notes
	end

	check.run("live files: every line goes through the parser and the policy, and names what is there", function()
		for _, f in ipairs(LIVE) do
			local cs = read(f)
			check.eq(#cs > 20 and #cs < LiveCmd.MAX_QUEUE, true, f .. " " .. #cs)
			for _, c in ipairs(cs) do
				local key = c.verb == "set" and Policy.set_name(c.key) or c.verb == "set_as" and c.key
				if c.verb == "set" then check.eq(key ~= nil, true, f .. ": " .. c.key); check.eq(Policy.set_value_ok(c.value), true) end
				if c.verb == "set_as" then check.eq(Policy.client_set_ok(c.key), true, f .. ": " .. c.key) end
				if key and not src:find('ConVar("' .. key .. '"', 1, true) then error(f .. ": no such setting: " .. key) end
				if c.verb == "console" then
					check.eq(Policy.console_ok(c.text), true, f .. ": " .. c.text)
					local name = c.text:match("^kh2sora_[%w_]+")
					if name and not src:find('concommand.Add("' .. name .. '"', 1, true) then error(f .. ": no such command: " .. name) end
				end
			end
		end
	end)

	-- does one of our log formats give this line (its beginning)? word by word, %s and %d stand for anything, one word at least must be the same
	local formats = {}
	for x in src:gmatch('%(%s*"([^"\n]+)"') do formats[#formats + 1] = x end
	local function logged(want)
		want = want:gsub("^MOB cost (%a+ end)", "%1"):gsub("^MOB ", "")
		for _, x in ipairs(formats) do
			local fw, same, all = x:gmatch("%S+"), 0, true
			for w in want:gmatch("%S+") do
				local q = fw()
				if q == w then same = same + 1
				elseif not (q and w:find("^" .. q:gsub("%%[%d%.]*%a", "\1"):gsub("%p", "%%%0"):gsub("\1", ".-") .. "$")) then all = false break end
			end
			if all and same > 0 then return true end
		end
		return false
	end

	check.run("live files: each says how to run it and what it expects in the log, in words that our log has", function()
		for _, f in ipairs(LIVE) do
			local _, notes = read(f)
			local all, n = table.concat(notes, "\n"), 0
			check.eq(all:find("HOW TO RUN", 1, true) ~= nil, true, f); check.eq(all:find("NEVER", 1, true) ~= nil, true, f .. ": what must never be there")
			for want in all:gmatch("# EXPECT '([^']+)'") do
				n = n + 1
				if not logged(want) then error(f .. ": nothing logs: " .. want) end
			end
			check.eq(n > 0, true, f .. ": EXPECT")
			check.eq(logged("MOB hit test at="), false); check.eq(logged("MOB walks"), false)
		end
	end)

	check.run("live files of the cost: the place alone first, measured before they are put, long enough, the right number, all given back", function()
		for _, f in ipairs({ "mobs_cost_test", "mobs_cost", "mobs_cost_mp", "mobs_cost_new", "mobs_cost_new_mp" }) do
			local cs = read(f)
			local on, there, case, waited, cases, boss, off, clients, settled = false, 0, nil, 0, 0, "0", {}, {}, 0
			check.eq(cs[1].text, "MOBCOST start", f)
			for _, c in ipairs(cs) do
				local a = {}
				for w in (c.text or ""):gmatch("%S+") do a[#a + 1] = w end
				if c.verb == "set" and c.key == "kh2sora_debug_boss" then boss = c.value end
				if c.verb == "wait" then waited, settled = waited + c.ticks, settled + c.ticks end
				if a[1] == "kh2sora_dbg_mob" then check.eq(on, true, f .. ": on before the first"); check.eq(case, nil, f); check.eq(there, 0, f .. ": cleared before"); there, settled = tonumber(a[3]), 0 end
				if a[1] == "kh2sora_dbg_mob_clear" then check.eq(case, nil, f); there = 0 end
				if a[1] == "kh2sora_dbg_mob_off" then check.eq(case, nil, f); if a[2] == "none" then off = {} else off[a[2]] = a[3] == "1" or nil end end
				if c.verb == "set_as" and c.key == "kh2sora_debug_mob_cost" then
					clients[c.who] = c.value ~= "0" and c.value or nil
					if c.value ~= "0" then check.eq(c.value, case, f .. ": the client's word") end
				end
				if a[1] == "kh2sora_dbg_mob_cost" then
					if a[2] == "on" then check.eq(there, 0); on = true
					elseif a[2] == "off" then on = false
					elseif a[2] == "stop" then
						check.eq(case ~= nil, true, f); check.eq(waited >= 700, true, f .. " " .. case .. ": two windows of 5 s"); check.eq(next(clients), nil, f .. ": the clients stop first")
						case = nil
					else
						if cases == 0 then check.eq(a[2], "base", f .. ": the place alone first") end
						case, waited, cases = a[2], 0, cases + 1
						check.eq(there, case:match("^base") and 0 or tonumber(case:match("_(%d+)$")), f .. " " .. case)
						check.eq(there == 0 or settled >= 150, true, f .. " " .. case .. ": they come first")
						check.eq(boss, case:match("^log") and "1" or "0", f .. " " .. case .. ": kh2sora_debug_boss")
						check.eq(next(off) ~= nil, case:match("^no") ~= nil, f .. " " .. case .. ": a part off is in the name")
					end
				end
			end
			check.eq(on, false, f .. ": given back"); check.eq(there, 0, f); check.eq(next(off), nil, f); check.eq(boss, "0", f); check.eq(cases >= 5, true, f)
		end
	end)
end
