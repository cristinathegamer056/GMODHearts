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
