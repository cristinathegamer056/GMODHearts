-- Duel glue, server (duel plan task 3). Not in KH2 (see our notes). The pure state is core/duel.lua (the
-- one st from KH2Sora.DuelTable(), keys = player ENTITIES, never SteamID); sh_duel.lua answers "may A hit B". This file
-- owns every change of that state: requests, validation, NW2 mirroring, the end hooks, chat and logs.
-- Off unless kh2sora_feature_duel 1 AND kh2sora_feature_combat 1 (KH2Sora.DuelOn()).
--
-- Requests (all go through KH2Sora.DuelOp(ply, op, target, src)):
--   net "kh2sora_duel" (client -> server, requests only): op UInt(3): 1 req + target Entity, 2 accept, 3 decline,
--     4 surrender
--   console kh2sora_duel_accept | kh2sora_duel_decline | kh2sora_duel_surrender; chat !accept !decline !surrender
--   test only (sh_debug.lua, kh2sora_test_duel 1): kh2sora_dbg_duel_as <who> <req|accept|decline|surrender> [target]
-- Rate limit: at most RATE_MAX requests a second per player (any source); extra ones are dropped and logged once per
--   1 s window.
-- Validation on req: both valid players, not self, DuelOn, both Sora (KH2Sora.IsSora), alive, Keyblade active
--   (KH2Sora.HasKeyblade), neither in a boss fight (KH2Sora.InBossFight, reason boss_fight; the 0.25 s tick drops an open
--   invite of a fighter, a running duel goes on: D-BOSS-92), horizontal distance <= RANGE + SLACK and |dz| < DY + SLACK (KH cm via core/units.lua), then
--   Duel.request (self / busy / pending / cooldown). On accept: both still Sora / alive / Keyblade, and
--   not parted by a door of Twilight Town (reason apart), then Duel.accept.
-- Cooldown mirror (task 5, spec 6.2): after a decline / timeout, or when the sender is gone by his own doing (no longer Sora, dead, respawned), net "kh2sora_duel_cool" (server -> client) goes to BOTH
--   players of the pair: Entity other, Float end (CurTime) of the pair's re-invite cooldown (Duel.cooldown_until). The
--   client's prompt skips that player until then (cl_reaction.lua); the server still refuses "cooldown" by itself.
--   Log: "kh2sora: duel: cooldown A <-> B until +10.0s".
-- Invite chat line: net "kh2sora_duel_invchat" (server -> the invited client): String = the line. His client prints it, or
--   not while KH2's command menu shows the invite in its Reaction slot (cl_reaction.lua); the server can't know that.
-- NW2 on every player (KH2Sora.DuelSync): kh2sora_duel_opp (Entity, NULL = none), kh2sora_duel_inv (Entity, who
--   invites me), kh2sora_duel_inv_t (Float, expiry CurTime, 0 = none), kh2sora_duel_out (Entity, whom I invited).
-- Ends (KH2Sora.DuelLeave(ply, why)): surrender, death (PlayerDeath / PlayerSilentDeath; the win message asks
--   KH2Sora.DuelKiller(victim) BEFORE Duel.finish), disconnect (PlayerDisconnected), unsora (KH2Sora.Become(ply, false)
--   calls DuelLeave; the 0.25 s tick also catches a class change), switch (kh2sora_feature_duel / _combat -> 0), map
--   (ShutDown). A respawn cancels the player's invites and clears ply.kh2sora_duel_lastatk. Each end clears the two
--   players' locks / auto targets on each other (SetLockTarget(NULL)) and their lastatk.
-- Logs (always on; rare events):
--   kh2sora: duel: req A -> B ok | refused <reason>     kh2sora: duel: accept A vs B | accept by B refused <reason>
--   kh2sora: duel: decline A -> B | decline by B refused none     kh2sora: duel: timeout A -> B
--   kh2sora: duel: start A vs B       kh2sora: duel: end A vs B <why> winner=<name|none>
--   kh2sora: duel: cancel A -> B <why>    kh2sora: duel: lock cleared A on B
--   kh2sora: duel: rate limit A: dropped (more than 4 a second)    kh2sora: duel: surrender by A refused none
-- Names in logs: "<nick>#<userid>".
if not SERVER then return end
KH2Sora = KH2Sora or {}

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local Duel = include("kh2sora/core/duel.lua")
assert(Duel, "kh2sora: core/duel.lua did not load")
local Units = include("kh2sora/core/units.lua")
assert(Units, "kh2sora: core/units.lua did not load")

util.AddNetworkString("kh2sora_duel")
util.AddNetworkString("kh2sora_duel_cool")
util.AddNetworkString("kh2sora_duel_invchat")

local RANGE = 250 -- GUESS, KH cm, horizontal prompt range (spec 6.2)
local DY = 150 -- GUESS, KH cm, |height difference| for the prompt (spec 6.2)
local SLACK = 50 -- GUESS, KH cm, server slack on both (spec 6.3: the client's position lags)
local RATE_MAX = 4 -- GUESS, duel requests a second per player (spec 6.6)
local TICK = 0.25 -- s, expiry / validity sweep (GUESS: plan task 3)

local OP_REQ, OP_ACCEPT, OP_DECLINE, OP_SURRENDER = 1, 2, 3, 4
local OPS = { req = OP_REQ, accept = OP_ACCEPT, decline = OP_DECLINE, surrender = OP_SURRENDER }
KH2Sora.DUEL_OPS = OPS

local REASON_TEXT = {
	self = "that is you", busy_a = "you are in a duel", busy_b = "they are in a duel",
	pending = "an invite is already pending", cooldown = "wait a moment before inviting them again",
	feature_off = "duels are off", not_sora = "both players must be Sora", dead = "both players must be alive",
	no_keyblade = "both players need the Keyblade out", range = "too far away", not_player = "no such player",
	boss_fight = "not during a boss fight", apart = "they are in another part of town", none = "no invite", expired = "the invite ran out",
}

local function st() return KH2Sora.DuelTable() end

-- safe for anything a client can name: NULL / invalid -> "(gone)", a non-player entity -> tostring (Nick / UserID are
-- player-only; a req naming a prop or NPC must log its refusal, not raise a Lua error)
local function name(p)
	if not IsValid(p) then return "(gone)" end
	if not p:IsPlayer() then return tostring(p) end
	return string.format("%s#%d", p:Nick(), p:UserID())
end

local function nick(p)
	if not IsValid(p) then return "(gone)" end
	if not p:IsPlayer() then return tostring(p) end
	return p:Nick()
end

-- other = whom that duel or invite is with; mark (core/ownlines.lua): PASSES = pointless once the next line about it comes, NOW = he must act within seconds
local PASSES, NOW = 1, 2
local function about(other) return IsValid(other) and other:IsPlayer() and "duel " .. other:UserID() or nil end
local function chat(p, msg, other, mark)
	if IsValid(p) and p:IsPlayer() then KH2Sora.Say(p, msg, about(other), mark) end -- (sv_ownlines.lua)
end

-- ------------------------------------------------------------------ NW2 mirror

function KH2Sora.DuelSync(p)
	if not IsValid(p) then return end
	local s = st()
	local opp = Duel.opponent(s, p)
	p:SetNW2Entity("kh2sora_duel_opp", IsValid(opp) and opp or NULL)
	local a, exp = Duel.invite_to(s, p)
	p:SetNW2Entity("kh2sora_duel_inv", IsValid(a) and a or NULL)
	p:SetNW2Float("kh2sora_duel_inv_t", (IsValid(a) and exp) or 0)
	local out = Duel.invite_from(s, p)
	p:SetNW2Entity("kh2sora_duel_out", IsValid(out) and out or NULL)
end

local function syncAll()
	for _, p in ipairs(player.GetAll()) do KH2Sora.DuelSync(p) end
end

-- the pair cooldown to both players' clients (their "Duel!" prompt skips the other until it ends)
local function sendCool(a, b)
	local t = Duel.cooldown_until(st(), a, b, CurTime())
	if not t then return end
	for _, pr in ipairs({ { a, b }, { b, a } }) do
		local to, other = pr[1], pr[2]
		if IsValid(to) and to:IsPlayer() and not to:IsBot() and IsValid(other) then
			net.Start("kh2sora_duel_cool")
			net.WriteEntity(other)
			net.WriteFloat(t)
			NetEnd.to(to)
		end
	end
	KH2Sora.Log("duel: cooldown %s <-> %s until +%.1fs", name(a), name(b), t - CurTime())
end

-- ------------------------------------------------------------------ checks

-- nil = may duel; else a reason key
local function fitness(p)
	if not (IsValid(p) and p:IsPlayer()) then return "not_player" end
	if not KH2Sora.DuelOn() then return "feature_off" end
	if not KH2Sora.IsSora(p) then return "not_sora" end
	if not p:Alive() then return "dead" end
	if not KH2Sora.HasKeyblade(p) then return "no_keyblade" end
	if KH2Sora.InBossFight and KH2Sora.InBossFight(p) then return "boss_fight" end
	return nil
end

local function inRange(a, b)
	local d = b:GetPos() - a:GetPos()
	local h = math.sqrt(d.x * d.x + d.y * d.y)
	return h <= Units.khcm_to_u(RANGE + SLACK) and math.abs(d.z) < Units.khcm_to_u(DY + SLACK), h
end

-- Twilight Town: one of them is on his way through a door, or each is in an area the other is not to be seen from. A duel would bar both from every door
local function parted(a, b)
	local on = KH2Sora.TownPassing
	if on and (on(a) or on(b)) then return true end
	return KH2Sora.TownApart ~= nil and KH2Sora.TownApart(a, b) and KH2Sora.TownApart(b, a)
end

-- rate limit: true = drop this request
local function limited(p)
	local now = RealTime()
	local r = p.kh2sora_duel_rate
	if not r or now - r.t0 >= 1 then
		r = { t0 = now, n = 0, logged = false }
		p.kh2sora_duel_rate = r
	end
	r.n = r.n + 1
	if r.n <= RATE_MAX then return false end
	if not r.logged then
		r.logged = true
		KH2Sora.Log("duel: rate limit %s: dropped (more than %d a second)", name(p), RATE_MAX)
	end
	return true
end

-- ------------------------------------------------------------------ ends

local function clearLock(p, other)
	if not (IsValid(p) and IsValid(other)) then return end
	local cleared = false
	if p.GetLockTarget and p:GetLockTarget() == other then
		p:SetLockTarget(NULL)
		cleared = true
	end
	if p.GetAutoTarget and p:GetAutoTarget() == other then
		p:SetAutoTarget(NULL)
		cleared = true
	end
	if cleared then KH2Sora.Log("duel: lock cleared %s on %s", name(p), name(other)) end
end

local END_TEXT = {
	surrender = "surrendered", death = "a player died", disconnect = "a player left", unsora = "a player is no longer Sora",
	switch = "duels were switched off", map = "map change",
}

-- End ply's duel, or cancel every invite to / from him. why: surrender / death / disconnect / unsora / switch / map /
-- respawn. killer (death only): who won, from KH2Sora.DuelKiller (asked by the caller before this).
function KH2Sora.DuelLeave(ply, why, killer)
	local s = st()
	if not s or ply == nil then return end
	local opp, asked = Duel.opponent(s, ply), Duel.invite_from(s, ply)
	local b, others = Duel.finish(s, ply, why)
	if opp ~= nil then
		local winner = nil
		if why == "death" and killer ~= nil and killer == opp then winner = opp end
		KH2Sora.Log("duel: end %s vs %s %s winner=%s", name(ply), name(opp), why, winner and name(winner) or "none")
		local msg
		if winner then
			msg = nick(winner) .. " won the duel"
		elseif why == "surrender" then
			msg = "The duel ended: " .. nick(ply) .. " surrendered"
		else
			msg = "The duel ended"
		end
		chat(ply, msg, opp)
		chat(opp, msg, ply)
		clearLock(ply, opp)
		clearLock(opp, ply)
		if IsValid(ply) then ply.kh2sora_duel_lastatk = nil end
		if IsValid(opp) then opp.kh2sora_duel_lastatk = nil end
	else
		for _, o in ipairs(others or {}) do
			KH2Sora.Log("duel: cancel %s <-> %s %s", name(ply), name(o), why)
			chat(o, "The duel invite with " .. nick(ply) .. " was cancelled", ply)
			chat(ply, "The duel invite with " .. nick(o) .. " was cancelled", o)
		end
		if asked ~= nil and (why == "unsora" or why == "death" or why == "respawn") then -- (or he could ask the same one again and again)
			Duel.cool(s, ply, asked, CurTime())
			sendCool(ply, asked)
		end
	end
	syncAll()
	return b
end

local function leaveAll(why)
	local s = st()
	if not s then return end
	local seen = {}
	local list = {}
	for p in pairs(s.pair) do if not seen[p] then seen[p] = true list[#list + 1] = p end end
	for p in pairs(s.from) do if not seen[p] then seen[p] = true list[#list + 1] = p end end
	for p in pairs(s.to) do if not seen[p] then seen[p] = true list[#list + 1] = p end end
	for _, p in ipairs(list) do
		if Duel.opponent(s, p) ~= nil or Duel.invite_from(s, p) ~= nil or Duel.invite_to(s, p) ~= nil then
			KH2Sora.DuelLeave(p, why)
		end
	end
end

-- ------------------------------------------------------------------ requests

local function doReq(a, b)
	local s = st()
	local why = fitness(a) or ((not (IsValid(b) and b:IsPlayer())) and "not_player") or fitness(b)
	if not why and a == b then why = "self" end
	local h = 0
	if not why then
		local ok
		ok, h = inRange(a, b)
		if not ok then why = "range" end
	end
	local ok
	if not why then
		ok, why = Duel.request(s, a, b, CurTime())
	end
	if not ok then
		KH2Sora.Log("duel: req %s -> %s refused %s", name(a), name(b), why or "?")
		chat(a, "Duel: can't invite (" .. (REASON_TEXT[why] or why or "?") .. ")")
		return false, why
	end
	KH2Sora.Log("duel: req %s -> %s ok dist=%.0fcm", name(a), name(b), Units.u_to_khcm(h))
	if not b:IsBot() then
		net.Start("kh2sora_duel_invchat")
		net.WriteString(nick(a) .. " challenges you to a duel: E / Triangle (Xbox: Y) accept, R / D-pad Down decline (or !accept / !decline)")
		net.WriteString(about(a) or "")
		NetEnd.to(b)
	end
	chat(a, "Duel invite sent to " .. nick(b), b, PASSES)
	syncAll()
	return true
end

local function doAccept(b)
	local s = st()
	local a = Duel.invite_to(s, b)
	local why = fitness(b)
	if not why and a == nil then why = "none" end
	if not why then why = fitness(a) or parted(a, b) and "apart" or nil end
	if why then
		KH2Sora.Log("duel: accept by %s refused %s", name(b), why)
		chat(b, "Duel: can't accept (" .. (REASON_TEXT[why] or why) .. ")", nil, NOW)
		-- the challenger is no longer fit: drop the invite (his slot and mine clear)
		if a ~= nil and why ~= "feature_off" and fitness(b) == nil then KH2Sora.DuelLeave(b, "cancelled") end
		return false, why
	end
	local got
	got, why = Duel.accept(s, b, CurTime())
	if got == nil then
		KH2Sora.Log("duel: accept by %s refused %s", name(b), why or "?")
		chat(b, "Duel: can't accept (" .. (REASON_TEXT[why] or why or "?") .. ")", nil, NOW)
		syncAll()
		return false, why
	end
	b.kh2sora_duel_lastatk, got.kh2sora_duel_lastatk = nil, nil
	KH2Sora.Log("duel: accept %s vs %s", name(got), name(b))
	KH2Sora.Log("duel: start %s vs %s", name(got), name(b))
	chat(got, "Duel! " .. nick(got) .. " vs " .. nick(b), b, PASSES + NOW)
	chat(b, "Duel! " .. nick(got) .. " vs " .. nick(b), got, PASSES + NOW)
	syncAll()
	return true
end

local function doDecline(b)
	local a = Duel.decline(st(), b, CurTime())
	if a == nil then
		KH2Sora.Log("duel: decline by %s refused none", name(b))
		return false, "none"
	end
	KH2Sora.Log("duel: decline %s -> %s", name(a), name(b))
	sendCool(a, b)
	chat(a, nick(b) .. " declined the duel", b)
	chat(b, "You declined " .. nick(a) .. "'s duel", a)
	syncAll()
	return true
end

local function doSurrender(p)
	if Duel.opponent(st(), p) == nil then
		KH2Sora.Log("duel: surrender by %s refused none", name(p))
		return false, "none"
	end
	KH2Sora.DuelLeave(p, "surrender")
	return true
end

-- One entry for every request source. op: 1..4 or "req" / "accept" / "decline" / "surrender". -> ok, reason
function KH2Sora.DuelOp(ply, op, target, src)
	if not (IsValid(ply) and ply:IsPlayer()) then return false, "not_player" end
	if type(op) == "string" then op = OPS[op] end
	-- feature off: drop silently (no log, no rate slot) so a client cannot make the server log forever
	if not KH2Sora.DuelOn() and op ~= OP_SURRENDER and op ~= OP_DECLINE then return false, "feature_off" end
	if limited(ply) then return false, "rate" end
	if op == OP_REQ then return doReq(ply, target)
	elseif op == OP_ACCEPT then return doAccept(ply)
	elseif op == OP_DECLINE then return doDecline(ply)
	elseif op == OP_SURRENDER then return doSurrender(ply)
	end
	KH2Sora.Log("duel: bad op %s from %s (%s)", tostring(op), name(ply), src or "?")
	return false, "bad_op"
end

net.Receive("kh2sora_duel", function(_, ply)
	local op = net.ReadUInt(3)
	local target = nil
	if op == OP_REQ then target = net.ReadEntity() end
	KH2Sora.DuelOp(ply, op, target, "net")
end)

for cmd, op in pairs({ kh2sora_duel_accept = OP_ACCEPT, kh2sora_duel_decline = OP_DECLINE,
	kh2sora_duel_surrender = OP_SURRENDER }) do
	concommand.Add(cmd, function(ply)
		if IsValid(ply) then KH2Sora.DuelOp(ply, op, nil, "console") end
	end)
end

local CHAT = { ["!accept"] = OP_ACCEPT, ["!decline"] = OP_DECLINE, ["!surrender"] = OP_SURRENDER }
hook.Add("PlayerSay", "kh2sora_duel", function(ply, text)
	local op = CHAT[string.lower(string.Trim(text or ""))]
	if not op then return end
	-- only swallow the line when duels are on and this player has a duel or an invite; otherwise leave it alone
	local s = st()
	if not (KH2Sora.DuelOn() and s and IsValid(ply)) then return end
	if Duel.opponent(s, ply) == nil and Duel.invite_from(s, ply) == nil and Duel.invite_to(s, ply) == nil then return end
	KH2Sora.DuelOp(ply, op, nil, "chat")
	return ""
end)

-- ------------------------------------------------------------------ ends: hooks

local function onDeath(ply)
	local s = st()
	if not s or not IsValid(ply) then return end
	if Duel.opponent(s, ply) == nil and Duel.invite_from(s, ply) == nil and Duel.invite_to(s, ply) == nil then return end
	local killer = KH2Sora.DuelKiller(ply) -- before Duel.finish: after it the pair is gone and it answers nil
	KH2Sora.DuelLeave(ply, "death", killer)
end
hook.Add("PlayerDeath", "kh2sora_duel", function(ply) onDeath(ply) end)
hook.Add("PlayerSilentDeath", "kh2sora_duel", function(ply) onDeath(ply) end)

hook.Add("PlayerDisconnected", "kh2sora_duel", function(ply)
	KH2Sora.DuelLeave(ply, "disconnect")
	ply.kh2sora_duel_rate = nil
end)

hook.Add("PlayerSpawn", "kh2sora_duel", function(ply)
	ply.kh2sora_duel_lastatk = nil
	local s = st()
	if s and Duel.opponent(s, ply) == nil and (Duel.invite_from(s, ply) ~= nil or Duel.invite_to(s, ply) ~= nil) then
		KH2Sora.DuelLeave(ply, "respawn")
	end
	timer.Simple(0, function() if IsValid(ply) then KH2Sora.DuelSync(ply) end end)
end)

local function onSwitch(_, _, new)
	if tonumber(new) == 1 then return end
	leaveAll("switch")
end
cvars.AddChangeCallback("kh2sora_feature_duel", onSwitch, "kh2sora_duel")
cvars.AddChangeCallback("kh2sora_feature_combat", onSwitch, "kh2sora_duel")

hook.Add("ShutDown", "kh2sora_duel", function() leaveAll("map") end)

-- expiry + validity sweep: invites run out; a duel / invite with a player gone, dead, not Sora or the switch off ends
timer.Create("kh2sora_duel_tick", TICK, 0, function()
	local s = st()
	if not s then return end
	local exp = Duel.tick(s, CurTime())
	for _, e in ipairs(exp) do
		KH2Sora.Log("duel: timeout %s -> %s", name(e.a), name(e.b))
		sendCool(e.a, e.b)
		chat(e.a, "Your duel invite to " .. nick(e.b) .. " ran out", e.b)
		chat(e.b, "The duel invite from " .. nick(e.a) .. " ran out", e.a)
	end
	local ends = {}
	local on = KH2Sora.DuelOn()
	local function judge(p)
		if not IsValid(p) then return "disconnect" end
		if not on then return "switch" end
		if not KH2Sora.IsSora(p) then return "unsora" end
		if not p:Alive() then return "death" end
		return nil
	end
	for p in pairs(s.pair) do
		local why = judge(p)
		if why then ends[#ends + 1] = { p, why } end
	end
	local function judgeInvite(p)
		return judge(p) or (KH2Sora.InBossFight and KH2Sora.InBossFight(p) and "boss_fight" or nil)
	end
	for b, inv in pairs(s.to) do
		local why = judgeInvite(b)
		if why then ends[#ends + 1] = { b, why } else
			why = judgeInvite(inv.from)
			if why then ends[#ends + 1] = { inv.from, why } end
		end
	end
	for _, e in ipairs(ends) do
		local p = e[1]
		if Duel.opponent(s, p) ~= nil or Duel.invite_from(s, p) ~= nil or Duel.invite_to(s, p) ~= nil then
			KH2Sora.DuelLeave(p, e[2])
		end
	end
	if #exp > 0 then syncAll() end
end)

KH2Sora.Log("duel: server glue loaded")
