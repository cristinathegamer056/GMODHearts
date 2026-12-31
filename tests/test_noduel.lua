-- No duel for anybody in a boss fight (decided, 2026-12-22; D-BOSS-92): sh_duel.lua's question, sv_duel.lua's refusal and the open offers that
-- end with it, cl_reaction.lua's prompt. Four players, small GMod stubs (no game). A running duel is never ended by it.
local check = require("lib.check")
local Finish = require("kh2sora.core.bossfinish")

local hooks, timers, logs, said, now, players = {}, {}, {}, {}, 100, {}
local V = {}
V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
local function ply(id, x)
	local p = { id = id, nw = {}, alive = true, pos = setmetatable({ x = x, y = 0, z = 0 }, V) }
	function p:IsPlayer() return true end
	function p:IsBot() return true end
	function p:Alive() return self.alive end
	function p:Nick() return self.id end
	function p:UserID() return 1 end
	function p:GetYaw() return 0 end
	function p:EyePos() return self.pos end
	function p:GetAimVector() return self.pos end
	function p:GetPos() return self.pos end
	function p:ChatPrint(s) said[#said + 1] = self.id .. ": " .. s end
	function p:SetNW2Entity(k, v) self.nw[k] = v end
	function p:SetNW2Float(k, v) self.nw[k] = v end
	function p:GetNW2Entity(k, d) return self.nw[k] or d end
	function p:GetNW2Float(k, d) return self.nw[k] or d end
	players[#players + 1] = p
	return p
end
_G.NULL = { valid = false }
_G.IsValid = function(e) return e ~= nil and e.valid ~= false end
_G.CurTime, _G.RealTime = function() return now end, function() return now end
_G.util = { AddNetworkString = function() end, GetPlayerTrace = function() return {} end, TraceLine = function() return nil end }
_G.net = require("lib.netend_stub")({ Receive = function() end, Start = function() end, WriteString = function() end,
	WriteEntity = function() end, WriteFloat = function() end, Send = function() end })
_G.hook = { Add = function(ev, n, fn) hooks[ev .. "/" .. n] = fn end }
_G.concommand = { Add = function() end }
_G.cvars = { AddChangeCallback = function() end }
_G.timer = { Create = function(n, _, _, fn) timers[n] = fn end, Simple = function() end }
_G.player = { GetAll = function() return players end }
_G.Color = function(...) return { ... } end
_G.GetConVar = function() return { GetBool = function() return true end } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.KH2Sora = {
	Say = function(p, l) p:ChatPrint(l) end,
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	IsSora = function() return true end, HasKeyblade = function() return true end,
	DownT0 = function(p) return p:GetNW2Float("kh2sora_down", 0) end, -- sh_soradown.lua
	BossScene = function(p) return Finish.held(p:GetNW2Float("kh2sora_finish", 0), now) end, -- sh_move.lua
}
_G.SERVER, _G.CLIENT = true, false
dofile("addon/kh2sora/lua/kh2sora/sh_duel.lua")
dofile("addon/kh2sora/lua/kh2sora/sv_duel.lua")
local a, b, c, d = ply("Ann", 0), ply("Bob", 60), ply("Cid", 30), ply("Dee", 90)

local function free() for _, p in ipairs(players) do p.nw, p.alive, p.kh2sora_duel_rate = {}, true, nil; KH2Sora.DuelLeave(p, "surrender") end now, logs, said = now + 100, {}, {} end
local function logged(s) for _, l in ipairs(logs) do if l:find(s, 1, true) then return true end end return false end
-- what sv_boss.lua / sv_soradown.lua leave on a player, one after the other
local STATES = {
	{ "called (the intro, the wait for the start, the fight)", function(p) p.nw.kh2sora_introt = now end, true },
	{ "the end scene", function(p) p.nw.kh2sora_introt, p.nw.kh2sora_finish = 0, now end, true },
	{ "the end scene over", function(p) p.nw.kh2sora_finish = now - 60 end, false },
	{ "beaten", function(p) p.nw.kh2sora_introt, p.nw.kh2sora_down = 0, now end, true },
	{ "respawned", function(p) p.nw.kh2sora_introt, p.nw.kh2sora_down = 0, 0 end, false },
}

check.run("who is in a boss fight, on both realms, without the boss's entity (a client far away may not have it)", function()
	for _, s in ipairs(STATES) do free(); s[2](a); check.eq(KH2Sora.InBossFight(a), s[3], s[1]) end
	check.eq(KH2Sora.InBossFight(NULL), false)
end)

check.run("the server refuses an offer from, to and among fighters with its own reason; outsiders duel as always", function()
	for _, s in ipairs(STATES) do
		for _, pair in ipairs({ { a, b }, { b, a } }) do
			free(); s[2](a)
			local ok, why = KH2Sora.DuelOp(pair[1], "req", pair[2], "test")
			check.eq(ok, not s[3], s[1]); check.eq(why, s[3] and "boss_fight" or nil, s[1])
			if s[3] then check.eq(logged("refused boss_fight"), true) end
		end
	end
	free(); a.nw.kh2sora_introt, b.nw.kh2sora_introt = now, now
	check.eq(select(2, KH2Sora.DuelOp(a, "req", b, "test")), "boss_fight", "both")
	check.eq(said[#said], "Ann: Duel: can't invite (not during a boss fight)")
	check.eq(KH2Sora.DuelOp(c, "req", d, "test"), true); check.eq(KH2Sora.DuelOp(d, "accept", nil, "test"), true, "two outsiders")
end)

check.run("an open offer: not to be accepted from the call on, and dropped by the next sweep, whoever of the two is in the fight", function()
	for _, who in ipairs({ a, b }) do
		free(); check.eq(KH2Sora.DuelOp(a, "req", b, "test"), true); check.eq(KH2Sora.DuelOp(c, "req", d, "test"), true)
		who.nw.kh2sora_introt = now
		check.eq(select(2, KH2Sora.DuelOp(b, "accept", nil, "test")), "boss_fight")
		timers.kh2sora_duel_tick()
		check.eq(IsValid(b:GetNW2Entity("kh2sora_duel_inv", NULL)), false); check.eq(IsValid(a:GetNW2Entity("kh2sora_duel_out", NULL)), false)
		check.eq(b:GetNW2Entity("kh2sora_duel_opp", NULL), NULL)
		check.eq(d:GetNW2Entity("kh2sora_duel_inv", NULL), c, "the outsiders' offer stays")
	end
end)

check.run("fight friends: two who are both in it, in any of its states; never an outsider, nor oneself", function()
	for _, s in ipairs(STATES) do for _, o in ipairs(STATES) do
		free(); s[2](a); o[2](b)
		check.eq(KH2Sora.BossFriends(a, b), s[3] and o[3], s[1] .. " / " .. o[1])
		check.eq(KH2Sora.BossFriends(a, c), false); check.eq(KH2Sora.BossFriends(c, a), false); check.eq(KH2Sora.BossFriends(a, a), false)
	end end
	check.eq(KH2Sora.BossFriends(a, NULL), false)
end)

check.run("a running duel is not ended by it", function()
	free(); KH2Sora.DuelOp(a, "req", b, "test"); KH2Sora.DuelOp(b, "accept", nil, "test")
	a.nw.kh2sora_introt = now
	timers.kh2sora_duel_tick()
	check.eq(KH2Sora.DuelOpp(a), b)
end)

check.run("Twilight Town: no accept once a door is between them, or while one is on his way through it; the offer is gone; one apart in one direction only (an open passage) may", function()
	local far, dark = nil, nil
	KH2Sora.TownApart = function(p, q) return far == "both" or far == p end
	KH2Sora.TownPassing = function(p) return p == dark end
	local function try() free(); check.eq(KH2Sora.DuelOp(a, "req", b, "test"), true) end
	for _, c in ipairs({ { "both", nil }, { nil, a }, { nil, b } }) do
		try(); far, dark = c[1], c[2]
		check.eq(select(2, KH2Sora.DuelOp(b, "accept", nil, "test")), "apart"); check.eq(KH2Sora.DuelOpp(a), nil)
		check.eq(IsValid(b:GetNW2Entity("kh2sora_duel_inv", NULL)), false); local told = false for _, l in ipairs(said) do told = told or l == "Bob: Duel: can't accept (they are in another part of town)" end check.eq(told, true)
		far, dark = nil, nil
	end
	try(); far = a; check.eq(KH2Sora.DuelOp(b, "accept", nil, "test"), true); far = nil
	try(); check.eq(KH2Sora.DuelOp(b, "accept", nil, "test"), true)
	KH2Sora.TownApart, KH2Sora.TownPassing = nil, nil
end)

check.run("who takes his offer back by leaving Sora or dying waits as after a no; the one he asked may ask another", function()
	for _, why in ipairs({ "unsora", "death", "respawn" }) do
		free(); check.eq(KH2Sora.DuelOp(a, "req", b, "test"), true); KH2Sora.DuelLeave(a, why)
		check.eq(select(2, KH2Sora.DuelOp(a, "req", b, "test")), "cooldown", why); check.eq(KH2Sora.DuelOp(b, "req", c, "test"), true)
		free(); check.eq(KH2Sora.DuelOp(a, "req", b, "test"), true); KH2Sora.DuelLeave(b, why); check.eq(KH2Sora.DuelOp(a, "req", b, "test"), true, "the asked one's doing: " .. why)
	end
end)

check.run("the client: no prompt for or about a fighter, no invite or waiting line for him, his keys stay his", function()
	free()
	_G.SERVER, _G.CLIENT = false, true
	dofile("addon/kh2sora/lua/kh2sora/sh_duel.lua")
	dofile("addon/kh2sora/lua/kh2sora/cl_reaction.lua")
	local RS, think, me = KH2Sora.ReactionSlot, hooks["Think/kh2sora_reaction"], a
	_G.LocalPlayer = function() return me end
	players = { a, b }
	local function top() think(); local e = RS.top(); return e and e.id or nil end
	check.eq(top(), "duel_prompt", "nobody fights: as always")
	for _, s in ipairs(STATES) do
		for _, who in ipairs({ a, b }) do
			a.nw, b.nw = {}, {}; s[2](who)
			check.eq(top(), not s[3] and "duel_prompt" or nil, s[1] .. ", " .. who.id)
		end
		a.nw, b.nw = { kh2sora_duel_inv = b, kh2sora_duel_inv_t = now + 9 }, {}; s[2](a)
		check.eq(top() == "duel_invite", not s[3], "invited: " .. s[1])
		a.nw, b.nw = { kh2sora_duel_out = b }, {}; s[2](a)
		check.eq(top() == "duel_wait", not s[3], "waiting: " .. s[1])
	end
	a.nw, b.nw = {}, { kh2sora_introt = now }
	players = { a, b, c }
	think(); check.eq(RS.top() and RS.top().ent, c, "an outsider next to a fighter: the other outsider")
end)
local INVITED = function() return { kh2sora_duel_inv = b, kh2sora_duel_inv_t = now + 9 } end
local function client(ride)
	local RS, think = KH2Sora.ReactionSlot, hooks["Think/kh2sora_reaction"]
	RS.entries, players = {}, { a, b }
	a.nw, b.nw = {}, {}
	KH2Sora.BoardMode = function(p) return p == a and ride or nil end
	return RS, function() think() local e = RS.top() return e and e.id or nil end
end
check.run("the client on foot: boss, Limit, an invite, the tram, Hop On, a door, dark ones, the offer of a duel; a dark one hides none that works", function()
	local RS, top = client(nil)
	check.eq(top(), "duel_prompt")
	RS.set("boss_rc", {}) RS.set("trin_break", {}) check.eq(top(), "boss_rc") RS.set("boss_rc", { dim = true }) check.eq(top(), "trin_break", "D-BOSS-471: a boss's dark command hides no Break that works")
	RS.clear("trin_break") RS.set("duel_invite", {}) check.eq(top(), "boss_rc") RS.clear("duel_invite") RS.clear("boss_rc")
	RS.set("board_rc", { dim = true }) check.eq(top(), "board_rc", "alone it is shown, dark") RS.set("tram_rc", { dim = true }) check.eq(top(), "tram_rc")
	RS.set("town_door", { action = "town" }) check.eq(top(), "town_door") RS.set("board_rc", { action = "board" }) check.eq(top(), "town_door", "a board left there does not lock the door") RS.set("board_rc", { action = "tram" }) check.eq(top(), "board_rc", "Grind") RS.set("tram_rc", { action = "tram" }) check.eq(top(), "tram_rc")
	a.nw = INVITED() check.eq(top(), "duel_invite") check.eq(RS.top().action, "accept") check.eq(RS.top().keys.use, true) check.eq(RS.top().dim, nil)
	RS.set("limit_react", {}) check.eq(top(), "limit_react") RS.set("boss_rc", {}) check.eq(top(), "boss_rc")
end)
check.run("in Trinity Limit nobody is offered a duel: Triangle is Break's ; after it again", function()
	local _, top = client(nil) local on = true KH2Sora.TrinityRuns = function() return on end
	check.eq(top(), nil) on = false check.eq(top(), "duel_prompt") KH2Sora.TrinityRuns = nil
end)
check.run("the client in a Drive Form beside a parked board: Hop On is dark as long as the form lasts, so it does not hide the offer of a duel; dark for a moment (a swing) it keeps the slot", function()
	local RS, top = client(nil)
	RS.set("board_rc", { dim = true, lasts = true }) check.eq(top(), "duel_prompt") check.eq(RS.top().action, "req")
	RS.set("board_rc", { dim = true }) check.eq(top(), "board_rc")
	b.pos, b.nw = b.pos, { kh2sora_introt = now } RS.set("board_rc", { dim = true, lasts = true }) check.eq(top(), "board_rc", "nobody to ask: it is shown, dark")
	b.nw = {}
	-- what only tells him something is seen over it, too: his own offer runs, his duel begins ; a prompt of the tram's that Anti Form cannot use, the same
	for _, id in ipairs({ "board_rc", "tram_rc" }) do
		RS.clear("board_rc") RS.set(id, { dim = true, lasts = true })
		a.nw = { kh2sora_duel_out = b } check.eq(top(), "duel_wait", id) a.nw = {} b.nw = { kh2sora_introt = now } check.eq(top(), id)
		b.nw = {} a.nw = { kh2sora_duel_opp = b } check.eq(top(), "duel_msg", id) a.nw = {} top() RS.clear(id)
	end
end)
check.run("the client on the skateboard: an invite takes neither E nor Triangle and hides neither Grind nor a door; it says how to answer; off the board it is as ever", function()
	local RS, top = client("board_roll")
	a.nw = INVITED() check.eq(top(), "duel_invite")
	local e = RS.top() check.eq(e.action, nil) check.eq(e.keys.use, nil) check.eq(e.dim, true) check.eq(e.sub:find("!accept", 1, true) ~= nil, true, e.sub) check.eq(e.sub:find("Get off", 1, true) ~= nil, true)
	RS.set("town_door", { action = "town" }) check.eq(top(), "town_door") RS.set("board_rc", { action = "tram" }) check.eq(top(), "board_rc", "Grind")
	KH2Sora.BoardMode = function() end RS.clear("board_rc") check.eq(top(), "duel_invite") check.eq(RS.top().action, "accept")
	KH2Sora.BoardMode = nil
end)
