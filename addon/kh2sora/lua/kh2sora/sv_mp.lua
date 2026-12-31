-- The MP pool on the server, shared by Magic and Limit (magic task 1 = limit task 6). Rules with their tags: core/mp.lua.
-- Off (no pool, no NW2 write, no log) unless KH2Sora.MPOn(): kh2sora_feature_magic 1, or kh2sora_feature_drive 1 and
-- kh2sora_feature_limit 1 (a ConVar that does not exist yet = 0).
--   (or kh2sora_feature_trinity 1: Trinity Limit costs all of it)
--   Pool ply.kh2sora_mp: made on first use from kh2sora_mp_max (full), for a Sora only; kept across death, a running charge
--     goes on (project decision 6, GUESS); full on a Drive Form's entry (sv_drive.lua -> MPFill "form"), kept at Revert. Not Sora
--     (become 0 / a class change): the pool and its running charge stand still, the clients see none, and both come back with him
--     (review I4: become 0 -> 1 gave full MP and skipped MP Charge); dropped only when MPOn() turns false (or he leaves).
--   Server owned: clients only read NW2 kh2sora_mp (Int), kh2sora_mpmax (Int, 0 = no pool), kh2sora_mpcharge (Float: the part
--     of MP Charge still to run in steps of 1/200, 0 = not charging), written on change.
--   MPGain(ply, n) -> added, mp (MP Rage, sv_mpabil.lua; that file's MpRate is MP Charge's speed, its MpCharge the log of a charge)
--   MPOrb(ply, n) -> added (an MP orb, sv_prize.lua; EXE): while MP Charge runs it is that much shorter instead, itemMpGfr a point, a Limit or not
--   MPOn() / MPOf(ply) / MPSpend(ply, cost, why) -> started | nil, "nopool" / "charge" (nothing taken, no log) / MPRefund(ply, cost, started) / MPFill(ply, why) /
--     MPPause(ply, on) (a running Limit) / MPSet(ply, n) (debug) / MPReset(ply, reason) (sh_player_class.lua).
-- Logs: kh2sora: MP spend ply=%d cost=%d mp=%d charge=%d why=%s | MP refund ply=%d mp=%d | MP charge done ply=%d |
--   MP fill ply=%d mp=%d why=form|dbg | MP max ply=%d max=%d     (ply = EntIndex; charge 1 = this spend started it)
if not SERVER then return end
KH2Sora = KH2Sora or {}

local MP = include("kh2sora/core/mp.lua")
local Params = include("kh2sora/core/params.lua")
assert(MP, "kh2sora: core/mp.lua did not load")

local function flag(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end

function KH2Sora.MPOn()
	return flag("kh2sora_feature_magic") or (flag("kh2sora_feature_drive") and flag("kh2sora_feature_limit")) or flag("kh2sora_feature_trinity")
end

local function publish(ply, m)
	local sent = ply.kh2sora_mp_sent
	if not m and not sent then return end
	sent = sent or {}
	local mp, max, ch = m and m.mp or 0, m and m.max or 0, m and MP.net_charge(m) or 0
	if sent.mp ~= mp then ply:SetNW2Int("kh2sora_mp", mp) end
	if sent.max ~= max then ply:SetNW2Int("kh2sora_mpmax", max) end
	if sent.ch ~= ch then ply:SetNW2Float("kh2sora_mpcharge", ch) end
	sent.mp, sent.max, sent.ch = mp, max, ch
	ply.kh2sora_mp_sent = m and sent or nil
end

local function drop(ply)
	ply.kh2sora_mp, ply.kh2sora_mp_paused = nil, nil
	publish(ply, nil)
end

-- the player's pool; nil with MP off or for a player who is not Sora
function KH2Sora.MPOf(ply)
	if not KH2Sora.MPOn() or not KH2Sora.IsSora(ply) then return nil end
	local m = ply.kh2sora_mp
	if not m then
		local cv = GetConVar("kh2sora_mp_max")
		m = MP.new(cv and cv:GetInt() or nil)
		ply.kh2sora_mp = m
	end
	if not ply.kh2sora_mp_sent then publish(ply, m) end -- new, or Sora again
	return m
end

function KH2Sora.MPSpend(ply, cost, why)
	local m = KH2Sora.MPOf(ply)
	if not m then return nil, "nopool" end
	if MP.charging(m) then return nil, "charge" end
	local started = MP.spend(m, cost)
	publish(ply, m)
	KH2Sora.Log("MP spend ply=%d cost=%d mp=%d charge=%d why=%s", ply:EntIndex(), cost, m.mp, started and 1 or 0, tostring(why))
	if started and KH2Sora.MpCharge then KH2Sora.MpCharge(ply, true) end
	return started
end

function KH2Sora.MPRefund(ply, cost, started)
	local m = KH2Sora.MPOf(ply)
	if not m then return end
	MP.refund(m, cost, started)
	publish(ply, m)
	KH2Sora.Log("MP refund ply=%d mp=%d", ply:EntIndex(), m.mp)
end

function KH2Sora.MPFill(ply, why)
	local m = KH2Sora.MPOf(ply)
	if not m then return end
	MP.fill(m)
	publish(ply, m)
	KH2Sora.Log("MP fill ply=%d mp=%d why=%s", ply:EntIndex(), m.mp, tostring(why))
	return m
end

function KH2Sora.MPGain(ply, n)
	local m = KH2Sora.MPOf(ply)
	if not m then return 0, 0 end
	local add = MP.gain(m, n)
	if add > 0 then publish(ply, m) end
	return add, m.mp
end

local function chargeDone(ply)
	KH2Sora.Log("MP charge done ply=%d", ply:EntIndex())
	if KH2Sora.MpCharge then KH2Sora.MpCharge(ply, false) end
end

function KH2Sora.MPOrb(ply, n)
	local m = KH2Sora.MPOf(ply)
	if not m then return 0 end
	if not MP.charging(m) then return (KH2Sora.MPGain(ply, n)) end
	local done = MP.tick(m, n * Params.itemMpGfr.value, false, 1)
	publish(ply, m)
	if done then chargeDone(ply) end
	return 0
end

function KH2Sora.MPSet(ply, n)
	local m = KH2Sora.MPOf(ply)
	if not m then return end
	MP.set(m, n)
	publish(ply, m)
	return m
end

function KH2Sora.MPPause(ply, on)
	ply.kh2sora_mp_paused = on and true or nil
end

function KH2Sora.MPReset(ply, reason)
	if reason ~= "off" and reason ~= "class" then return end
	ply.kh2sora_mp_paused = nil -- a Limit does not outlive this
	publish(ply, nil) -- (MPOf / the Tick hook publish it again as Sora)
end

hook.Add("Tick", "kh2sora_mp", function()
	if not KH2Sora.MPOn() then
		for _, ply in ipairs(player.GetAll()) do
			if ply.kh2sora_mp then drop(ply) end
		end
		return
	end
	local gfr = engine.TickInterval() * 60 -- KH2 runs 60 GFR a second (core/clock.lua)
	for _, ply in ipairs(player.GetAll()) do
		local m = KH2Sora.MPOf(ply)
		if m and MP.charging(m) and not (KH2Sora.TownPassing and KH2Sora.TownPassing(ply)) then -- (in the dark between two areas of Twilight Town it stands, as the form's time does)
			local done = MP.tick(m, gfr, ply.kh2sora_mp_paused, KH2Sora.MpRate and KH2Sora.MpRate(ply) or nil)
			publish(ply, m)
			if done then chargeDone(ply) end
		end
	end
end)

cvars.AddChangeCallback("kh2sora_mp_max", function(_, _, new)
	if not KH2Sora.MPOn() then return end
	for _, ply in ipairs(player.GetAll()) do
		local m = ply.kh2sora_mp
		if m then
			MP.set_max(m, tonumber(new))
			if KH2Sora.IsSora(ply) then publish(ply, m) end
			KH2Sora.Log("MP max ply=%d max=%d", ply:EntIndex(), m.max)
		end
	end
end, "kh2sora_mp")
