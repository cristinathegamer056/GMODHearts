-- KH2 Drive Forms stage 1, server side (drive task 7): the Drive gauge, the Drive / Revert queue, the form gauge.
-- Off (no request taken, no gauge change, no log) unless kh2sora_feature_drive 1. Pure parts: core/drive.lua (gauge,
-- form gauge, Drive.decide / Drive.follow), core/forms.lua (form rows). The movement itself is predicted (sh_move.lua ->
-- core/loco.lua "Drive Forms"): no net message moves Sora; the server only writes the queue head the step reads.
--
-- Rules (spec decisions 2 / 9 / 11, Review Focus 1 / 2 / 4 / 5):
--   Gauge: per player g = Drive.new(kh2sora_drive_max) (start 0 points, GUESS), made on first use; kept across death
--     (GUESS), cleared at become 0 / a class change. Published as DrivePts (points) / FormLeft / FormTotal (GFR).
--   Request (net "kh2sora_drive", client -> server: UInt(2) op 1 = Drive + UInt(4) form, 2 = Revert, 3 = a
--     Limit command + UInt(4) index -> KH2Sora.LimitRequest, sv_limit.lua; and kh2sora_dbg_drive_as through KH2Sora.DriveRequest, the same path): feature on, KH2Sora.IsSora, at most RATE_MAX a
--     second per player (GUESS, as the duel requests), then Drive.decide (queue: one entry at a time, DriveSeq ~=
--     KS_drive_done = "queue"; Drive.request_ok on the server's Loco state, Loco.drive_state via KH2Sora.DriveState;
--     the form's gen data loaded here = KH2Sora.FormData[form]; enabled = Forms.enabled(form): its own feature ConVar,
--     refused "off", master task 1). Drive ok -> Drive.spend, DriveReq = form,
--     DriveSeq + 1. Revert ok only in a form -> DriveReq = 0, DriveSeq + 1.
--     anti task 5: KH2Sora.AntiRoll (sv_anti.lua) may turn an accepted Drive into Anti (form 6): the spend and DriveReq are the
--     result's, the req line ends " to=anti"; a refund gives the Anti points back too (KH2Sora.AntiRefund).
--     Anti Form asked for (D-AF-17): only with KH2Sora.AntiPicks and KH2Sora.AntiReady, for Forms.pick_cost; the gauge keeps "chosen" until the form ends,
--     and the clients hear it as NW2Bool kh2sora_antiself (cl_drive.lua: Revert is not grey in a fight). Nothing is sent for anybody else.
--   Each server Loco step (sh_move.lua -> KH2Sora.DriveStep): ev.drive_start logged; Drive.follow (R3: ev.revert
--     "queue" / "off" -> Drive.revert; ev.drive_refused air / busy / form -> the spend back); ev.form_enter ->
--     Drive.enter(g, form, the form row's lvCvar e.g. kh2sora_valor_level; master task 1), health = max (EXE: full HP on entering a form).
--   Tick: in a form Drive.tick(g, GFR of the tick, KS_bmode == 1) (GUESS-light: KH2's battle flag = our battle mode,
--     core/bstance.lua; field = DATA sstm DriveTimeRelax 0.5); empty (by time or by hits) -> a Revert is
--     queued as soon as the queue is free and the motion takes a command (Loco.drive_state cmd), why "empty".
--   Ends outside the step: death (why death), become 0 / 1 or a class change (why become), a debug tp / a fresh Loco
--     state (noclip, vehicle, water, teleport: why reset), kh2sora_feature_drive -> 0 (why off): Drive.revert and the
--     queue dropped (KS_drive_done = DriveSeq); a Drive queued but not yet taken by Move is refunded (Review Focus 1:
--     no points spent); a drive-in already running keeps its spend (GUESS).
--   kh2sora_drive_max changed: Drive.set_max on every gauge (a lowered max clamps the points, EXE via Kairi).
--   KH2Sora.DriveHit(ply, drain, atkp): Drive.gain(g, Drive.hit_points(drain), false) per landed Keyblade hit
--     (sv_combat.lua; EXE drain x DATA sstm DriveEnemy 0.75; MP Charge: none in GMod). In a form the hit
--     costs form time instead (Drive.hit_form: drain x 15 x 0.2 GFR; a blocked hit, a prop and the world cost nothing).
-- Logs (always while the feature is on: state changes; kh2sora_debug_move 1: the tick line):
--   kh2sora: DRIVE req ply=%d form=%s ok=%d why=%s pts=%d          per request (why "-" when ok; form "revert" for op 2)
--   kh2sora: DRIVE start ply=%d form=%s seq=%d cmd=%d               the step took a Drive (client: DRIVE pred start, sh_move)
--   kh2sora: DRIVE refused ply=%d why=%s pts=%d                     the step refused a queued Drive (spend given back)
--   kh2sora: DRIVE enter ply=%d form=%s lv=%d left=%d hp=%d
--   kh2sora: DRIVE gain ply=%d +%d pts=%d atkp=%d
--   kh2sora: DRIVE cost ply=%d -%.0f GFR left=%.0f atkp=%d          a hit landed in a form
--   kh2sora: DRIVE tick ply=%d left=%.0f battle=%d                  every 60 GFR in a form (kh2sora_debug_move 1)
--   kh2sora: DRIVE revert ply=%d why=menu|empty|off|death|become|reset
--   kh2sora: DRIVE max ply=%d bars=%d pts=%d
-- The host's menu (player feedback s10), feature on only:
--   kh2sora_fill_drive (the "Fill the Drive gauge" button; host / admin / console): the Drive gauge of EVERY Sora full, once.
--   kh2sora_drive_always 1 ("always full", default 0 = KH2): every Sora's Drive gauge is filled up again each tick, also in a form.
--   Neither touches the form gauge: a form runs out and ends as always.
--   kh2sora: DRIVE fill by=%d soras=%d              (by = EntIndex, 0 = the console)
-- Drive orbs (drive task 8; core/orbs.lua, entities/kh2sora_driveorb.lua), feature on only:
--   Kill hooks OnNPCKilled / PlayerDeath: the attacker a Sora (not the victim himself), the victim a living kind
--     (Drive.fills: npc / nextbot / player / sora, as the hit gain) -> Orbs.drop(victim:GetMaxHealth(), is_player) orbs at
--     the victim's centre (KH2Sora.OrbDrop; with orbMax live ones no more come, as in KH2: Orbs.room). Each is thrown up its own way (core/orbs.lua).
--   KH2Sora.OrbSpawn(pos, drops) -> made     drops = Orbs.prizes' list: any sort whose switch is on, out of the one list of 256 (sv_prize.lua: HP and MP too)
--   KH2Sora.OrbOn(sort) -> bool     Drive: kh2sora_feature_drive; HP: kh2sora_feature_enemies; MP: that and KH2Sora.MPOn()
--   KH2Sora.OrbTake(ply, big): the one gain path (gainPts, as KH2Sora.DriveHit) with Orbs.points(big): in a form
--     the orb gives form time (Drive.gain_form, EXE); a full gauge takes it for 0 (EXE). Each orb entity calls it once (server only; Orbs.taker gives one taker).
--   kh2sora: ORB drop victim=%s small=%d big=%d by=%d     (by = the attacker's EntIndex)
--   kh2sora: ORB take ply=%d big=%d +%d pts=%d            in a form: %+.0f GFR left=%.0f (Anti: minus)
--   kh2sora: ORB expire n=%d                               orbs gone this tick by orbLife
-- ply = EntIndex. Tags: every KH2 number lives in core/params.lua / core/forms.lua with its src.
if not SERVER then return end
KH2Sora = KH2Sora or {}

local Drive = include("kh2sora/core/drive.lua")
local Forms = include("kh2sora/core/forms.lua")
local Orbs = include("kh2sora/core/orbs.lua") -- drive task 8
local Params = include("kh2sora/core/params.lua")
assert(Drive and Forms and Orbs and Params, "kh2sora: core/drive.lua / forms.lua / orbs.lua did not load")

util.AddNetworkString("kh2sora_drive")

local cvDrive = GetConVar("kh2sora_feature_drive")
-- master task 1: the form row's level ConVar (Forms.DEFS lvCvar) and own feature switch
local function formLevel(form)
	local d = Forms.DEFS[form]
	local cv = d and d.lvCvar and GetConVar(d.lvCvar)
	return cv and cv:GetInt() or 1
end
local function cvBool(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end
local cvMax = GetConVar("kh2sora_drive_max")
local cvAlways = GetConVar("kh2sora_drive_always")
local cvDebug = GetConVar("kh2sora_debug_move") -- sh_move.lua made it (included before this file)
local cvTools = GetConVar("kh2sora_debug_tools") -- sh_debug.lua made it (included before this file)

local RATE_MAX = 4 -- requests a second per player (GUESS, as sv_duel.lua)
local TICK_LOG = 60 -- GFR between DRIVE tick lines
local ANTI = Forms.ID.anti
local OP_DRIVE, OP_REVERT, OP_LIMIT = 1, 2, 3 -- limit task 9: 3 = a Limit command (form = its index)

local function on() return cvDrive ~= nil and cvDrive:GetBool() end
local function dbg() return cvDebug ~= nil and cvDebug:GetBool() end
local function idx(ply) return ply:EntIndex() end
local function fname(f) return Forms.name(f) or tostring(f) end

local function gauge(ply)
	local g = ply.kh2sora_drive
	if not g then
		g = Drive.new(cvMax and cvMax:GetInt() or 9)
		ply.kh2sora_drive = g
	end
	return g
end

-- the gauge into the NetworkVars (only while the class's vars exist)
local function publish(ply, g)
	local own = g ~= nil and g.chosen == true
	if own ~= (ply.kh2sora_antiself == true) then
		ply.kh2sora_antiself = own or nil
		ply:SetNW2Bool("kh2sora_antiself", own)
	end
	if not ply.SetDrivePts then return end
	local pts, left, total = 0, 0, 0
	if g then
		pts, left, total = g.pts, math.max(0, g.left), g.total
	end
	if ply:GetDrivePts() ~= pts then ply:SetDrivePts(pts) end
	if ply:GetFormLeft() ~= left then ply:SetFormLeft(left) end
	if ply:GetFormTotal() ~= total then ply:SetFormTotal(total) end
end
KH2Sora.DrivePublish = function(ply) publish(ply, ply.kh2sora_drive) end

local function queue(ply, form)
	ply:SetDriveReq(form)
	ply:SetDriveSeq(ply:GetDriveSeq() + 1)
end

KH2Sora.DriveQueue = queue -- limit task 9: sv_limit.lua, 16 + the command

-- the form ends outside a Loco step (death, become, reset, feature off): refund a Drive still in the queue, revert,
-- drop the queue entry
local function dropForm(ply, why)
	local g = ply.kh2sora_drive
	if not g then return end
	local had = g.form ~= 0 or g.pending
	g.revert_why = nil
	if g.pending and ply.GetDriveSeq and ply:GetDriveSeq() ~= ply:GetKS_drive_done() then
		Drive.refund(g) -- not taken by Move yet: no points spent (Review Focus 1)
		if KH2Sora.AntiRefund then KH2Sora.AntiRefund(ply) end -- anti task 5
	else
		Drive.revert(g)
	end
	if ply.GetDriveSeq then ply:SetKS_drive_done(ply:GetDriveSeq()) end
	if had and on() then KH2Sora.Log("DRIVE revert ply=%d why=%s", idx(ply), why) end
	publish(ply, g)
end

-- rate limit: true = drop
local function limited(ply)
	local now = RealTime()
	local r = ply.kh2sora_drive_rate
	if not r or now - r.t0 >= 1 then
		r = { t0 = now, n = 0 }
		ply.kh2sora_drive_rate = r
	end
	r.n = r.n + 1
	if r.n <= RATE_MAX then return false end
	local first = not r.logged
	r.logged = true
	return true, first
end

-- One entry for every request source (net, debug). op 1 = Drive to form, 2 = Revert. -> ok, why
function KH2Sora.DriveRequest(ply, op, form, src)
	if not (IsValid(ply) and ply:IsPlayer()) then return false, "not_player" end
	if not on() then return false, "off" end -- feature off: dropped silently (no log, no rate slot)
	local lim, first = limited(ply)
	if lim then -- logged once per second per player, so a client cannot flood the log
		if first then KH2Sora.Log("DRIVE req ply=%d ok=0 why=rate (more than %d a second: dropped)", idx(ply), RATE_MAX) end
		return false, "rate"
	end
	if not KH2Sora.IsSora(ply) or not ply.GetDriveSeq then
		KH2Sora.Log("DRIVE req ply=%d form=- ok=0 why=notsora pts=0", idx(ply))
		return false, "notsora"
	end
	if KH2Sora.BossLeaving and KH2Sora.BossLeaving(ply) then
		KH2Sora.Log("DRIVE req ply=%d ok=0 why=leaving", idx(ply))
		return false, "leaving"
	end
	if op == OP_LIMIT then return KH2Sora.LimitRequest(ply, form) end -- limit task 9 (sv_limit.lua: its own checks, MP, log)
	local g = gauge(ply)
	local st = KH2Sora.DriveState and KH2Sora.DriveState(ply) or nil
	local anti = op == OP_DRIVE and form == ANTI
	local ok, why = Drive.decide(g, op, form, {
		pick = anti and KH2Sora.AntiPicks ~= nil and KH2Sora.AntiPicks(ply),
		st = st or { cmd = false }, -- no Loco state yet (Mode 0): busy
		seq = ply:GetDriveSeq(), done = ply:GetKS_drive_done(),
		data = KH2Sora.FormData ~= nil and KH2Sora.FormData[form] == true and (not anti or KH2Sora.AntiReady()),
		battle = ply:GetKS_bmode() == 1, -- anti task 4: no Revert out of Anti in battle
		over = KH2Sora.FightOver ~= nil and KH2Sora.FightOver(ply),
		enabled = Forms.enabled(form, cvBool), -- master1 review I1: false must reach Drive.decide (Revert / badform first)
	})
	local to = form
	if ok then
		if op == OP_DRIVE then
			if KH2Sora.AntiRoll then to = KH2Sora.AntiRoll(ply, form) end -- anti task 5 (its feature 0: the form itself)
			Drive.spend(g, to == form and Forms.pick_cost(to) or Forms.DEFS[to].cost, anti)
			queue(ply, to)
		else
			g.revert_why = "menu"
			queue(ply, 0)
		end
	end
	KH2Sora.Log("DRIVE req ply=%d form=%s ok=%d why=%s pts=%d%s", idx(ply), op == OP_REVERT and "revert" or fname(form),
		ok and 1 or 0, ok and "-" or tostring(why), g.pts, to ~= form and " to=" .. fname(to) or "")
	publish(ply, g)
	return ok == true, why
end

net.Receive("kh2sora_drive", function(_, ply)
	local op = net.ReadUInt(2)
	local form = (op == OP_DRIVE or op == OP_LIMIT) and net.ReadUInt(4) or 0
	KH2Sora.DriveRequest(ply, op, form, "net")
end)

-- After every server Loco step (sh_move.lua), with the step's events. cmd = the user command's number.
function KH2Sora.DriveStep(ply, s, cmd)
	local g = ply.kh2sora_drive
	if not g then return end
	local ev = s.ev
	if ev.drive_start and on() then
		KH2Sora.Log("DRIVE start ply=%d form=%s seq=%d cmd=%d", idx(ply), fname(ev.drive_start), s.drive_done or 0, cmd)
	end
	local had = g.form ~= 0 or g.pending
	local r = Drive.follow(g, ev)
	if r == "refused" then
		if KH2Sora.AntiRefund then KH2Sora.AntiRefund(ply) end -- anti task 5
		if on() then KH2Sora.Log("DRIVE refused ply=%d why=%s pts=%d", idx(ply), tostring(ev.drive_refused), g.pts) end
	elseif r and had then
		local why = r == "off" and "off" or (g.revert_why or "menu")
		g.revert_why = nil
		if on() or why == "off" then KH2Sora.Log("DRIVE revert ply=%d why=%s", idx(ply), why) end
	end
	if ev.form_enter and on() then
		local lv = formLevel(ev.form_enter)
		Drive.enter(g, ev.form_enter, lv)
		ply:SetHealth(ply:GetMaxHealth()) -- EXE: a form starts at full HP
		if KH2Sora.MPFill then KH2Sora.MPFill(ply, "form") end -- magic task 1: and full MP (sv_mp.lua; nothing with MP off)
		g.tick_acc = 0
		KH2Sora.Log("DRIVE enter ply=%d form=%s lv=%d left=%d hp=%d", idx(ply), fname(ev.form_enter), lv, g.left, ply:Health())
		if KH2Sora.AntiHook then KH2Sora.AntiHook(ply, ev.form_enter) end -- sv_anti.lua
	end
	-- the step has no form but the gauge does (a Revert the step refused as "noform", a state the server did not see end):
	-- the gauge follows the step, never the other way round
	if g.form ~= 0 and (s.form or 0) == 0 then
		Drive.revert(g)
		g.revert_why = nil
		if on() then KH2Sora.Log("DRIVE revert ply=%d why=reset", idx(ply)) end
	end
	publish(ply, g)
end

-- sh_move.lua: a fresh Loco state (noclip / vehicle / water / a teleport ended the old one) has no form
function KH2Sora.DriveFresh(ply)
	local g = ply.kh2sora_drive
	if g and (g.form ~= 0 or g.pending) then dropForm(ply, "reset") end
end

-- somebody puts him elsewhere in the middle of the change (sv_town.lua bring): it is cut off, so what he paid comes back
function KH2Sora.DriveCut(ply)
	local g = ply.kh2sora_drive
	if not g or not g.pending then return end
	local back = Drive.refund(g)
	if KH2Sora.AntiRefund then KH2Sora.AntiRefund(ply) end
	if ply.GetDriveSeq then ply:SetKS_drive_done(ply:GetDriveSeq()) end
	KH2Sora.Log("DRIVE cut ply=%d back=%d", idx(ply), back)
	publish(ply, g)
end

-- sh_player_class.lua: before the Sora vars are zeroed (reason on / off / spawn / death / class / tp ...)
function KH2Sora.DriveReset(ply, reason)
	ply.kh2sora_held_form = nil -- plan 4 Task 7 fix N1: a form a boss hold saved (sh_move.lua) never outlives a reset
	if reason == "spawn" then return end -- the death before it already ended the form
	local why = (reason == "death") and "death" or ((reason == "on" or reason == "off" or reason == "class") and "become")
		or "reset"
	dropForm(ply, why)
	if reason == "off" or reason == "class" then
		ply.kh2sora_drive = nil -- the gauge is cleared at become 0 (kept across death: GUESS)
		ply.kh2sora_drive_rate = nil
		publish(ply, nil)
	end
end

-- the one gauge gain path (hits and orbs): Drive.gain (no gain in a form / pending, capped at full) -> added, g
local function gainPts(ply, x)
	local g = gauge(ply)
	local add = Drive.gain(g, x, KH2Sora.MpDriveRate and KH2Sora.MpDriveRate(ply) or false) -- magic 2 task 6
	if add > 0 then publish(ply, g) end
	return add, g
end

function KH2Sora.DriveHit(ply, drain, atkp)
	if not on() or not KH2Sora.IsSora(ply) then return end
	local f = ply.kh2sora_drive
	if f and f.form ~= 0 then -- in a form the hit costs form time (EXE)
		local cost = Drive.hit_form(f, drain or 0)
		if cost > 0 then
			publish(ply, f)
			KH2Sora.Log("DRIVE cost ply=%d -%.0f GFR left=%.0f atkp=%d", idx(ply), cost, f.left, atkp or -1)
		end
		return
	end
	local add, g = gainPts(ply, Drive.hit_points(drain or 0))
	if add > 0 then
		KH2Sora.Log("DRIVE gain ply=%d +%d pts=%d atkp=%d", idx(ply), add, g.pts, atkp or -1)
	end
end

-- ---------------------------------------------------------------- Drive orbs (drive task 8)
local ORB = "kh2sora_driveorb"
local orbs = {} -- live orbs, oldest first
local expired = 0 -- orbs gone this tick (orbLife), logged once per tick

function KH2Sora.OrbExpired(n)
	expired = expired + (n or 1)
end

local function liveOrbs()
	local keep = {}
	for _, e in ipairs(orbs) do
		if IsValid(e) and not e.taken then keep[#keep + 1] = e end
	end
	orbs = keep
	return orbs
end

-- master task 7: a Sora's Draw copies (item 405: only the form's own, Forms.DEFS items; Master 2)
function KH2Sora.OrbDraw(ply)
	local d = Forms.DEFS[ply.GetKS_form and ply:GetKS_form() or 0]
	return d and d.items.draw or 0
end

local cvEnemies = GetConVar("kh2sora_feature_enemies")
function KH2Sora.OrbOn(sort)
	if sort == Orbs.DRIVE then return on() end
	return cvEnemies ~= nil and cvEnemies:GetBool() and (sort ~= Orbs.MP or KH2Sora.MPOn())
end

function KH2Sora.OrbSpawn(pos, drops)
	local room, made = Orbs.room(#liveOrbs(), math.huge), 0
	for _, d in ipairs(drops) do
		for _ = 1, KH2Sora.OrbOn(d.sort) and d.n or 0 do
			if made >= room then return made end -- KH2's list is full
			local e = ents.Create(ORB)
			if not IsValid(e) then
				KH2Sora.Log("ORB ERROR could not create %s", ORB)
				return made
			end
			e.kh2sora_drop = true
			e:SetPos(pos)
			e:SetBig(d.big)
			if d.sort ~= Orbs.DRIVE then e:SetSort(d.sort) end
			e:Spawn()
			if IsValid(e) then
				orbs[#orbs + 1] = e
				made = made + 1
			end
		end
	end
	return made
end

-- small + big orbs at pos (a Vector); victim = a class name for the log, by = the attacker's EntIndex. -> orbs made
function KH2Sora.OrbDrop(pos, small, big, victim, by)
	if not on() then return 0 end
	small, big = math.max(0, math.floor(small or 0)), math.max(0, math.floor(big or 0))
	if Orbs.room(#liveOrbs(), small + big) == 0 then return 0 end
	local made = KH2Sora.OrbSpawn(pos, { { sort = Orbs.DRIVE, big = false, n = small }, { sort = Orbs.DRIVE, big = true, n = big } }) -- KH2 fills its list small ones first
	KH2Sora.Log("ORB drop victim=%s small=%d big=%d by=%d", tostring(victim), small, big, by or -1)
	if cvTools and cvTools:GetBool() and isvector(pos) then
		KH2Sora.Log("ORB drop at=%.1f,%.1f,%.1f", pos.x, pos.y, pos.z) -- debug (fix 1): the drop spot
	end
	return made
end

-- an orb reached ply (entities/kh2sora_driveorb.lua, once per orb)
function KH2Sora.OrbTake(ply, big)
	if not on() or not KH2Sora.IsSora(ply) then return 0 end
	local g = gauge(ply)
	if g.form ~= 0 then -- EXE: in a form an orb refills the form gauge
		local gfr = Drive.gain_form(g, Orbs.points(big))
		publish(ply, g)
		KH2Sora.Log("ORB take ply=%d big=%d %+.0f GFR left=%.0f", idx(ply), big and 1 or 0, gfr, math.max(0, g.left))
		return gfr
	end
	local add
	add, g = gainPts(ply, Orbs.points(big))
	KH2Sora.Log("ORB take ply=%d big=%d +%d pts=%d", idx(ply), big and 1 or 0, add, g.pts)
	return add
end

local function killDrop(victim, attacker, is_player)
	if not on() or not IsValid(victim) or victim == attacker or not KH2Sora.IsSora(attacker) then return end
	local kind
	if is_player then
		kind = KH2Sora.IsSora(victim) and "sora" or "player"
	else
		kind = victim:IsNextBot() and "nextbot" or (victim:IsNPC() and "npc" or nil)
	end
	if not Drive.fills(kind) then return end
	local small, big = Orbs.drop(victim:GetMaxHealth(), is_player)
	KH2Sora.OrbDrop(victim:WorldSpaceCenter(), small, big, is_player and "player" or victim:GetClass(), idx(attacker))
end

hook.Add("OnNPCKilled", "kh2sora_drive_orbs", function(npc, attacker)
	killDrop(npc, attacker, false)
end)
hook.Add("PlayerDeath", "kh2sora_drive_orbs", function(victim, _, attacker)
	killDrop(victim, attacker, true)
end)

local function removeOrbs()
	for _, e in ipairs(ents.FindByClass(ORB)) do
		if (e.sort or Orbs.DRIVE) == Orbs.DRIVE then -- (HP and MP orbs have their own switches)
			e.taken = true
			e:Remove()
		end
	end
	local keep = {}
	for _, e in ipairs(orbs) do if (e.sort or Orbs.DRIVE) ~= Orbs.DRIVE then keep[#keep + 1] = e end end
	orbs = keep
end
hook.Add("PostCleanupMap", "kh2sora_drive_orbs", function() orbs = {} end)

-- debug (sh_debug.lua kh2sora_dbg_drive_fill / kh2sora_dbg_form_left): -> the gauge, or nil + why
function KH2Sora.DriveFill(ply, pts)
	local g = gauge(ply)
	g.pts = math.max(0, math.min(math.floor(pts), Drive.cap(g))) -- math.huge = full
	publish(ply, g)
	return g
end
concommand.Add("kh2sora_fill_drive", function(ply)
	if not KH2Sora.HostOrAdmin(ply, "drive fill") then return end
	if not on() then return KH2Sora.Log("DRIVE fill: Drive Forms is off") end
	local n = 0
	for _, p in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(p) and p.SetDrivePts then
			KH2Sora.DriveFill(p, math.huge)
			n = n + 1
		end
	end
	KH2Sora.Log("DRIVE fill by=%d soras=%d", IsValid(ply) and idx(ply) or 0, n)
end, nil, "Host / admin: fill every Sora's Drive gauge")
function KH2Sora.DriveFormLeft(ply, gfr)
	local g = ply.kh2sora_drive
	if not g or g.form == 0 then return nil, "not in a form" end
	g.left = math.max(0, math.min(gfr, g.total))
	publish(ply, g)
	return g
end

hook.Add("Tick", "kh2sora_drive", function()
	if expired > 0 then
		KH2Sora.Log("ORB expire n=%d", expired)
		expired = 0
	end
	if not on() then return end
	local always = cvAlways ~= nil and cvAlways:GetBool()
	local gfr = engine.TickInterval() * 60 -- KH2 runs 60 GFR a second (core/clock.lua)
	for _, ply in ipairs(player.GetAll()) do
		if always and KH2Sora.IsSora(ply) and ply.SetDrivePts then
			local a = gauge(ply)
			if a.pts < Drive.cap(a) then KH2Sora.DriveFill(ply, math.huge) end
		end
		local g = ply.kh2sora_drive
		if g and KH2Sora.IsSora(ply) and ply.GetDriveSeq then
			if g.form ~= 0 and g.left > 0 then
				local battle = ply:GetKS_bmode() == 1
				-- (the end scene of a beaten boss: KH2's whole world stands or crawls, the form gauge too; D-BOSS-71)
				local n = KH2Sora.BossSceneTick and KH2Sora.BossSceneTick(ply, CurTime()) or gfr
				if KH2Sora.TownPassing and KH2Sora.TownPassing(ply) then n = 0 end -- (in the dark between two areas of Twilight Town: KH2 loads there, its clock stands)
				if n > 0 then Drive.tick(g, n, battle) end
				g.tick_acc = (g.tick_acc or 0) + n
				if g.tick_acc >= TICK_LOG then
					g.tick_acc = g.tick_acc - TICK_LOG
					if dbg() then KH2Sora.Log("DRIVE tick ply=%d left=%.0f battle=%d", idx(ply), math.max(0, g.left), battle and 1 or 0) end
				end
				publish(ply, g)
			end
			-- the form gauge ran out (time or hits): a Revert as soon as the queue is free and the motion takes it:
			-- not in a move's first GFR (range 14; EXE; Loco.drive_state cmd)
			if Drive.empty(g) and Drive.queue_free(ply:GetDriveSeq(), ply:GetKS_drive_done()) then
				local st = KH2Sora.DriveState and KH2Sora.DriveState(ply) or nil
				if not st or st.cmd ~= false then
					g.revert_why = "empty"
					queue(ply, 0)
				end
			end
		end
	end
end)

cvars.AddChangeCallback("kh2sora_feature_drive", function(_, _, new)
	if tonumber(new) == 1 then return end
	removeOrbs() -- drive task 8: no orbs with the feature off
	expired = 0
	for _, p in ipairs(player.GetAll()) do
		if p.kh2sora_drive then
			local g = p.kh2sora_drive
			if g.form ~= 0 or g.pending then
				dropForm(p, "off")
				KH2Sora.Log("DRIVE revert ply=%d why=off", idx(p)) -- (dropForm logs only while the feature is on)
			elseif p.GetDriveSeq then
				p:SetKS_drive_done(p:GetDriveSeq())
			end
		end
	end
end, "kh2sora_drive")

cvars.AddChangeCallback("kh2sora_drive_max", function(_, _, new)
	for _, p in ipairs(player.GetAll()) do
		local g = p.kh2sora_drive
		if g then
			Drive.set_max(g, tonumber(new) or 9)
			if on() then KH2Sora.Log("DRIVE max ply=%d bars=%d pts=%d", idx(p), g.max, g.pts) end
			publish(p, g)
		end
	end
end, "kh2sora_drive")

hook.Add("PlayerDisconnected", "kh2sora_drive", function(ply)
	ply.kh2sora_drive, ply.kh2sora_drive_rate = nil, nil
end)
