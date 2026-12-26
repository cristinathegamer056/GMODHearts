-- A boss called in Twilight Town where there is no room (D-TOWN-24): sv_boss.lua, sv_ring.lua and sv_townarena.lua, all real, on lib/svboss_stub.lua. The town itself is a wall everywhere here
-- (town = "walls") or an open floor; the fade is a short stand-in: its real one runs in test_town_arena.lua.
setfenv(1, require("lib.svboss_stub"))
local Hidden = require("kh2sora.core.townarena")
local TOP = Hidden.TOP
local LINE = "Walls or props are in the way here. Try a more open place."

_G.MOVETYPE_WALK, _G.MOVETYPE_VPHYSICS = 2, 6
_G.GetGlobal2String = function(k, d) return g2[k] or d end
game.MaxPlayers = function() return 16 end
cv.kh2sora_feature_bosses, cv.kh2sora_boss_ring = "1", "500"

-- the world: the town's ground at 0 with walls 60 u to every side of everybody (or open), and the floor up there while it stands
local town, flat = "walls", true
local stands = {}
local function level(z) return z > 3000 and (stands[1] and flat and TOP or nil) or 0 end
util.TraceLine = function(t)
	local g = level(t.start.z)
	local hit = g ~= nil and t.start.z >= g and t.endpos.z <= g
	return { Hit = hit, StartSolid = false, Fraction = hit and 0.5 or 1, HitPos = Vector(t.start.x, t.start.y, hit and g or t.endpos.z), HitNormal = Vector(0, 0, 1) }
end
util.TraceHull = function(t)
	local g = level(t.start.z)
	local flatway = t.start.x ~= t.endpos.x or t.start.y ~= t.endpos.y
	if town == "walls" and t.start.z < 3000 and flatway then return { Hit = true, StartSolid = false, Fraction = 0.1, HitPos = t.start } end
	if g and t.start.z >= g and t.endpos.z < g then return { Hit = true, StartSolid = false, Fraction = 0.9, HitPos = Vector(t.endpos.x, t.endpos.y, g), HitNormal = Vector(0, 0, 1) } end
	return { Hit = false, StartSolid = false, Fraction = 1, HitPos = t.endpos }
end
local make = ents.Create
ents.Create = function(c)
	if c ~= "kh2sora_townarena" then return make(c) end
	local e = { SetPos = function(s, v) s.pos = v end, GetPos = function(s) return s.pos end, IsMarkedForDeletion = function() return false end, GetClass = function() return c end, GetNoDraw = function() return false end,
		Spawn = function(s) stands[1] = s KH2Sora.TownArenaFloor(s) end, Remove = function(s) s.removed = true stands[1] = nil end }
	return e
end
ents.FindInBox = function() return {} end
ents.FindByClass = function() local out = {} for _, e in ipairs(made) do if not e.removed then out[#out + 1] = e end end return out end

GROUND = { IsPlayer = function() return false end, GetMoveType = function() return 0 end }
KH2Sora.IsTownGround = function() return true end
KH2Sora.TownLoad = require("kh2sora.core.townload")
KH2Sora.Town = require("kh2sora.core.town")
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_townarena.lua"))()
hook.Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_townarena.lua"))()

local going = {} -- the short fade: moved in the next step, light in the one after wait ends
KH2Sora.TownFade = function(p, d) going[p] = { d = d } end
KH2Sora.TownPassing = function(p) return going[p] ~= nil end
KH2Sora.TownFaded = function(p) return going[p] ~= nil and going[p].there == true end
KH2Sora.TownFadeStep = function(p)
	local g = going[p]
	if not g then return end
	if not g.there then
		if g.d.stop(p) or g.d.put(p) == false then going[p] = nil return g.d.over(p, "stays") end
		g.there = true
	elseif not (g.d.wait and g.d.wait(p)) then going[p] = nil g.d.over(p, "done") end
end
KH2Sora.TownApart = function(a, b) return math.abs(a.pos.x - b.pos.x) > 2000 end
KH2Sora.InBossFight = function(p) return (p.nw2.kh2sora_introt or 0) ~= 0 or KH2Sora.BossScene(p) ~= nil end
local TOOLS = { walks = function(p) return p.alive end, fighter = KH2Sora.InBossFight, stood = function() end, free = function() return true end,
	bring = function(p, at, yaw) p.pos = at p.eye = Angle(0, yaw, 0) end, place = function(_, v) return v, 0, true end }

local p3, p4 = mkply(3, 300, 0), mkply(4, 5000, 0)
local host = mkply(5, 50, 0, { sora = false })
for _, p in ipairs(players) do
	function p:OnGround() return true end
	function p:GetGroundEntity() return GROUND end
	function p:InVehicle() return false end
	function p:GetMoveType() return 2 end
	function p:EyeAngles() return self.eye or Angle(0, 0, 0) end
	function p:SetNW2Bool(k, v) self.nw2[k] = v end
	function p:SteamID64() return "id" .. self.id end
	function p:GetEyeTrace() return { HitPos = self.pos + Vector(50, 0, 0) } end
end
local function place() -- everybody at his own place, as each test begins
	for i, x in ipairs({ 100, -100, 300, 5000, 50 }) do players[i].pos, players[i].alive, players[i].eye = Vector(x, 0, 0), true, nil end
	for k in pairs(going) do going[k] = nil end
	logs, chat = {}, {}
end
local function up(p) return p.pos.z > 3000 end
local function ticks(n) for _ = 1, n or 1 do now = now + 1 / 60 if hooks["Tick/kh2sora_townarena"] then hooks["Tick/kh2sora_townarena"]() end for _, e in ipairs(made) do if not e.removed then e:Think() end end end end
local function call(p) return cmds.kh2sora_boss_spawn(p, nil, { "test", "story" }) end
local function talk(pat) local n = 0 for _, l in ipairs(chat) do if l:find(pat, 1, true) then n = n + 1 end end return n end
cmds.kh2sora_dbg_boss_testscript(p1)

check.run("any other map, or the town is not up: refused as ever, nobody is moved", function()
	place() call(p1)
	check.eq(chat[1], "1: " .. LINE) check.eq(#chat, 1) check.eq(#made, 0) check.eq(up(p1), false) check.eq(g2.kh2sora_boss_on, "") check.eq(hooks["Tick/kh2sora_townarena"], nil)
end)

check.run("the town with room: the fight stays where he called it", function()
	KH2Sora.TownArenaOn({ area = 1 }, TOOLS)
	place() town = "open" call(p1) town = "walls"
	check.eq(#made, 1) check.eq(made[1].pos.z < 10, true) check.eq(up(p1), false) check.eq(stands[1], nil) check.eq(talk("hidden arena"), 0)
	cmds.kh2sora_dbg_boss_end(p1) ticks(3)
end)

local boss
check.run("no room: the caller and who is near go up, the slot is taken meanwhile, then the boss comes there; a friend in another area and a caller's neighbour who is no Sora stay", function()
	place() call(p1)
	check.eq(talk(Hidden.LINES.go), 3) check.eq(talk(LINE), 0, "no refusal") check.eq(#made, 1, "not called yet") check.eq(g2.kh2sora_boss_on, "1")
	call(p4) check.eq(chat[#chat], "4: A boss fight is already on. One fight per server: wait until it ends.")
	ticks(3)
	check.eq(#made, 2, table.concat(logs, " | ")) boss = made[2]
	check.eq(up(p1) and up(p2) and up(p3), true) check.eq(up(p4) or up(host), false)
	check.eq(has("^BOSS fight fighters=") ~= nil, true) for _, p in ipairs({ p1, p2, p3 }) do check.eq((p.nw2.kh2sora_introt or 0) > 0, true) end
	check.eq(math.abs(boss.pos.z - TOP) < 1, true) check.eq(boss.nw.RingZ, TOP) check.eq(boss.nw.RingR, 500) check.near(boss.nw.RingYaw, 0, 1e-6, "from the caller to him")
	ticks(200) check.eq(up(p1) and up(p2) and up(p3), true)
end)

check.run("one is beaten: his new life at his own place, the others go on; the last is beaten: all home, the floor is gone, the next call is taken", function()
	falls(p2) ticks(5) p2.pos = Vector(0, 0, 0) back(p2) ticks(2) check.eq(p2.pos.x, -100) check.eq(up(p1), true)
	check.eq(g2.kh2sora_boss_on, "1")
	falls(p1) falls(p3) ticks(5) back(p1) back(p3) ticks(5)
	check.eq(p1.pos.x, 100) check.eq(p3.pos.x, 300) check.eq(stands[1], nil) check.eq(g2.kh2sora_boss_on, "") check.eq(hooks["Tick/kh2sora_townarena"], nil)
	place() call(p1) ticks(3) check.eq(up(p1), true)
end)

check.run("the boss is taken away (the host's switch off): home without a scene", function()
	cv.kh2sora_feature_bosses = "0" cbs.kh2sora_feature_bosses(nil, "1", "0") ticks(6)
	for i, x in ipairs({ 100, -100, 300 }) do check.eq(players[i].pos.x, x) check.eq(up(players[i]), false) end
	check.eq(stands[1], nil) cv.kh2sora_feature_bosses = "1"
end)

check.run("switched off while they are on their way: no boss, home again, the slot is free", function()
	place() local n = #made call(p1) cv.kh2sora_feature_bosses = "0" ticks(8)
	cv.kh2sora_feature_bosses = "1"
	check.eq(#made, n) check.eq(up(p1), false) check.eq(p1.pos.x, 100) check.eq(g2.kh2sora_boss_on, "") check.eq(stands[1], nil)
end)

check.run("no room up there either: his own reason is said, the slot is free, nobody has moved", function()
	place() flat = false call(p1) ticks(6) flat = true
	check.eq(talk(LINE), 1) check.eq(p1.pos.x, 100) check.eq(up(p1), false) check.eq(g2.kh2sora_boss_on, "") check.eq(stands[1], nil)
end)

check.run("the other refusals stay: nobody here can fight, a duel; no floor is put up for them", function()
	place() for _, i in ipairs({ 1, 2, 3 }) do players[i].pos = Vector(9000, 0, 0) end
	call(host) check.eq(chat[#chat]:find("Nobody can fight the boss here", 1, true) ~= nil, true) check.eq(stands[1], nil) check.eq(g2.kh2sora_boss_on, "")
	place() KH2Sora.DuelOpp = function(p) return p == p1 and p2 or p == p2 and p1 or nil end
	p3.pos = Vector(9000, 0, 0) call(p1)
	check.eq(talk("You are in a duel"), 1) check.eq(stands[1], nil)
	p3.pos = Vector(300, 0, 0) call(p1) ticks(3) KH2Sora.DuelOpp = nil
	check.eq(up(p3), true, "as in every ring: a free Sora there fights") check.eq(up(p1) or up(p2), false) check.eq(talk(Hidden.LINES.other), 1)
	cmds.kh2sora_dbg_boss_end(p1) ticks(6) check.eq(p3.pos.x, 300)
end)

check.run("a host who is no Sora calls him: the Soras near him go, he stays and reads where they are", function()
	place() call(host) ticks(3)
	check.eq(up(p1) and up(p2) and up(p3), true) check.eq(up(host), false) check.eq(talk(Hidden.LINES.other), 1)
	cmds.kh2sora_dbg_boss_end(p1) ticks(6) check.eq(up(p1), false)
end)

check.run("more than may fight: the caller always, the nearest with him; who is left reads that a fight is on", function()
	place() cv.kh2sora_boss_max = "2" call(p3) ticks(3) cv.kh2sora_boss_max = "8"
	check.eq(up(p3) and up(p1), true) check.eq(up(p2), false) check.eq(talk("2: A boss fight is going on. You can join the next one."), 1)
	cmds.kh2sora_dbg_boss_end(p1) ticks(6)
end)

check.run("won: the scene is seen up there; a second call without room waits until they are home", function()
	place() call(p1) ticks(3)
	local e = made[#made]
	cmds.kh2sora_dbg_boss_hp(p1, nil, { "1" }) cmds.kh2sora_dbg_boss_hit(p1, nil, { "1", "9999" }) ticks(5)
	check.eq((p1.nw2.kh2sora_finish or 0) > 0, true, table.concat(logs, " | ", math.max(1, #logs - 5)))
	chat = {} call(p4) check.eq(chat[1], "4: " .. Hidden.LINES.busy) check.eq(g2.kh2sora_boss_on, "") check.eq(up(p1), true)
	ticks(700)
	check.eq(p1.pos.x, 100) check.eq(p2.pos.x, -100) check.eq(e.removed, true) check.eq(stands[1], nil) check.eq(hooks["Tick/kh2sora_townarena"], nil)
end)

check.run("beaten up there and still lying there while a friend calls the next one: he is left where he lies and reads nothing; his new life is at his own place", function()
	place() call(p1) ticks(3) falls(p2) ticks(5)
	cmds.kh2sora_dbg_boss_end(p1) ticks(6) check.eq(up(p1), false) check.eq(p2.alive, false) check.eq(up(p2), true)
	p2.pos = Vector(20, 0, TOP + 1) local n = #made call(p1) ticks(3) check.eq(#made, n + 1, "the second fight is on") check.eq(up(p1), true)
	check.eq(p2.pos.x, 20, "nobody puts him out of the ring") check.eq(p2.pos.y, 0) check.eq(talk("2: A boss fight is going on"), 0)
	ticks(100) check.eq(p2.pos.x, 20)
	back(p2) ticks(3) check.eq(p2.pos.x, -100) check.eq(up(p1), true)
	cmds.kh2sora_dbg_boss_end(p1) ticks(6) check.eq(stands[1], nil)
end)

-- out by his own word up there, and at once the next call (review, 2026-12-25). This file's fade does not tell the old one's end: the command alone must see that his entry is of another fight
local function both(n) for _ = 1, n do if hooks["Tick/kh2sora_boss_quit"] then hooks["Tick/kh2sora_boss_quit"]() end ticks(1) end end
check.run("he leaves, calls again before his screen is light, and can leave that one too; the host's word for all counts as well; a friend taken along the same", function()
	KH2Sora.TownBring = TOOLS.bring
	local function leave(p, w) now = now + 1.1 return cmds.kh2sora_boss_leave(p, nil, { w }) end
	local function isin(p) return KH2Sora.BossFighter(p) ~= nil end
	for _, word in ipairs({ "", "all" }) do
		place() p3.pos = Vector(9000, 0, 0) now = now + 5 call(p1) both(5) check.eq(isin(p1) and isin(p2), true)
		leave(p1) leave(p2) local k = 0 repeat both(1) k = k + 1 until not up(p1) and not up(p2) or k > 50
		check.eq(KH2Sora.TownPassing(p1), true, "not light yet") now = now + 1.1 call(p1) both(6) check.eq(isin(p1) and isin(p2), true, "in the new one")
		leave(p1, word) both(60) check.eq(isin(p1), false, "out of the second: " .. word) check.eq(p1.pos.x, 100)
		if word == "" then check.eq(isin(p2), true) leave(p2) both(60) end
		check.eq(isin(p2), false) check.eq(p2.pos.x, -100) cmds.kh2sora_dbg_boss_end(p1) both(60)
		check.eq(hooks["Tick/kh2sora_boss_quit"], nil) check.eq(stands[1], nil) check.eq(g2.kh2sora_boss_on, "")
	end
end)
