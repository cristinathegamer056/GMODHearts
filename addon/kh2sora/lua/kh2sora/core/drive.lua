-- KH2 Drive gauge and form gauge as pure logic (drive task 4). Points: 100 per bar. Units: points, GFR.
-- Under GMod: local Drive = include("kh2sora/core/drive.lua").
--   Drive.new(max) -> g { pts, max, form, left, total, pending }
--   Drive.set_max / bars / full / gain / hit_points / request_ok / spend / queue_free / enter / tick / revert
--   Drive.follow(g, ev) -> why | nil   (drive task 6, R3) the server after each Loco step, with the step's events: ev.revert
--     ("queue": a Revert / an empty gauge's revert the step took; "off": the feature went off) -> Drive.revert, returns it;
--     ev.drive_refused "busy" (the step could not take a Drive the server spent for) -> the spend's points back
--     (g.pending_cost, clamped to max x 100: Review Focus 1 "no points spent") and Drive.revert, returns "refused". Death / become are not step events: the server calls Drive.revert itself there.
--     request_ok's st.cmd (the motion takes a command now, in the air too: EXE, D-DF-4) comes from Loco.drive_state(s) (core/loco.lua).
--     (drive task 7) "form" refunds too: the step found a form the gauge did not (the server's check passed); "noform" is a
--     Revert (never a spend); "pending" keeps the running drive-in's spend.
--   Drive.cap(g) -> max x 100; Drive.refund(g) -> points back (a pending spend, clamped to the cap) and Drive.revert
--     (drive task 7: also the server's refund of a Drive still queued when the form ends outside a step).
--   Drive.fills(kind) -> bool   (drive task 7 fix 1) a landed hit fills the gauge only on a living target: React.kind
--     npc / nextbot / player / sora (KH2 gains from hitting enemies, EXE); prop / world / other never. A player
--     reaches here only when the hit itself was allowed (kh2sora_pvp / duel, sv_combat.lua CanHitPlayer).
--   Drive.decide(g, op, form, c) -> true | nil, why   (drive task 7) the server's request check (sv_drive.lua): op 1 = Drive
--     to `form`, 2 = Revert; c = { st = Loco.drive_state, seq = DriveSeq, done = KS_drive_done, data = the form's gen data
--     loaded }. Order: queue (one entry at a time: Drive.queue_free), badop, Revert -> noform unless in a form, busy (c.st.cmd ==
--     false: KH2 asks the same gate at the confirm press and drops a refused one, EXE ->
--     EXE; D-DF-17), badform
--     (no Forms.DEFS row), nomenu (anti task 4: a form KH2 never offers: Anti), off (c.enabled == false: Forms.enabled, master task 1), nodata, then Drive.request_ok (form / busy / bars). Spends nothing: the caller spends.
--   Anti Form (anti task 4; Forms.DEFS anti.is): Drive.spend takes a part bar too when the cost is more than the bars held;
--     Drive.enter gives a fixedBars row 6 bars; Drive.gain_form turns every gain into a loss; Drive.decide refuses a Revert
--     while c.battle (why "anti"), unless g.chosen: he chose it himself (c.pick = Forms.picks, else "nomenu"; Drive.spend's third
--     argument sets g.chosen, Drive.revert clears it: user, 2026-12-26, D-AF-17). An empty gauge, death and "off" still end it (they do not ask Drive.decide).
local Params, Forms
if include then
	Params = include("kh2sora/core/params.lua")
	Forms = include("kh2sora/core/forms.lua")
else
	Params = require("kh2sora.core.params")
	Forms = require("kh2sora.core.forms")
end

local Drive = {}

local function P(k)
	return Params[k].value
end

local function is_anti(form)
	local d = Forms.DEFS[form]
	return d ~= nil and d.anti ~= nil and d.anti.is == true
end

local function clamp_max(n)
	n = math.floor(tonumber(n) or P("driveMaxCap"))
	return math.max(P("driveMaxMin"), math.min(P("driveMaxCap"), n))
end

function Drive.new(max)
	return { pts = P("driveStart"), max = clamp_max(max), form = 0, left = 0, total = 0 }
end

-- A lowered max clamps the points; a raised max keeps them (a full gauge is then not full: drive_add(0) re-run,
-- EXE via Kairi sora_drive.h:10).
function Drive.set_max(g, n)
	g.max = clamp_max(n)
	g.pts = math.min(g.pts, g.max * P("driveBarPoints"))
end

function Drive.bars(g)
	return math.floor(g.pts / P("driveBarPoints"))
end

function Drive.full(g)
	return g.pts == g.max * P("driveBarPoints")
end

-- EXE: floor(x * (mp and MpDriveRate or 1)), capped at full. In a form KH2 adds form time instead
-- (Drive.gain_form, for orbs); a hit there costs form time (Drive.hit_form). None while a
-- Drive is pending (GUESS).
function Drive.gain(g, x, mp)
	if g.form ~= 0 or g.pending then
		return 0
	end
	local add = math.floor(x * (mp and P("mpDriveRate") or 1))
	if add < 0 then
		add = 0
	end
	local room = g.max * P("driveBarPoints") - g.pts
	if add > room then
		add = room
	end
	g.pts = g.pts + add
	return add
end

-- An orb taken in a form: points x formOrbTime GFR more form time, at most the full gauge (EXE state 2 ->
-- EXE; KH2 takes the orb at a full gauge too). In Anti the same add is negative (EXE: form 6): the orb
-- costs time. -> GFR added (Anti: 0 or less)
function Drive.gain_form(g, pts)
	if g.form == 0 then return 0 end
	local was, add = g.left, pts * P("formOrbTime")
	if is_anti(g.form) then add = -add end
	g.left = math.max(0, math.min(g.total, was + add))
	return g.left - was
end

-- A landed hit in a form (EXE state 2 -> EXE): drain (the atkp row's DriveDrain, its SubId row) x
-- formHitCost GFR off the form gauge, x formHitEnemy for an ordinary enemy (ZAKO), never under 0. Per target and landed hit;
-- no form or ability changes it. GMod targets are never bosses (GUESS, as Drive.hit_points). -> GFR taken
function Drive.hit_form(g, drain, boss)
	if g.form == 0 then return 0 end
	local was = g.left
	g.left = math.max(0, was - drain * P("formHitCost") * (boss and 1 or P("formHitEnemy")))
	return was - g.left
end

-- the form gauge is empty: the server queues a Revert once the motion takes a command (EXE tests <= 0 every
-- frame, so an orb taken before that keeps the form)
function Drive.empty(g)
	return g.form ~= 0 and g.left <= 0
end

-- EXE: drain x (boss and 1 or DriveEnemy). GMod targets are never bosses (GUESS).
function Drive.hit_points(drain, boss)
	return drain * (boss and 1 or P("driveEnemy"))
end

function Drive.request_ok(g, cost, st)
	if g.form ~= 0 or g.pending then
		return nil, "form"
	end
	if st.cmd == false then
		return nil, "busy"
	end
	if g.pts < cost * P("driveBarPoints") then
		return nil, "bars"
	end
	return true
end

-- EXE (anti task 4, read there): bars = max(0, bars - cost), and the part bar is wiped when the bars were full or
-- fewer than the cost. For a form he can pay that is points - cost x 100 (full bars hold no part bar); Anti (9 bars, rolled
-- on a cheaper form's Drive) takes everything.
function Drive.spend(g, cost, chosen)
	local bar, had = P("driveBarPoints"), g.pts
	local bars = Drive.bars(g)
	local part = (bars >= g.max or bars < cost) and 0 or had - bars * bar
	g.pts = math.max(0, bars - cost) * bar + part
	g.pending = true
	g.chosen = chosen or nil
	g.pending_cost = had - g.pts -- drive task 6 fix 1: refunded if the step refuses the Drive (Drive.follow)
end

-- seq == done: the previous Drive / Revert request was taken by Move; else a new one is refused (queue).
function Drive.queue_free(seq, done)
	return seq == done
end

function Drive.enter(g, form, lv)
	g.form = form
	local d = Forms.DEFS[form]
	local n = d and d.fixedBars and P("antiFormDriveCount") - 2 or lv - 1 -- EXE
	g.total = (n + P("formBaseBars")) * P("driveTime")
	g.left = g.total
	g.pending = nil
	g.pending_cost = nil
end

-- true exactly once, when the form gauge reaches <= 0.
function Drive.tick(g, gfr, battle)
	if g.form == 0 or g.left <= 0 then
		return false
	end
	g.left = math.max(0, g.left - gfr * (battle and 1 or P("driveTimeRelax")))
	return g.left <= 0
end

function Drive.revert(g)
	g.form = 0
	g.left = 0
	g.total = 0
	g.chosen = nil
	g.pending = nil
	g.pending_cost = nil
end

-- the gauge's full points (max bars x 100)
function Drive.cap(g)
	return g.max * P("driveBarPoints")
end

-- a pending Drive's spend back, clamped to the gauge (drive task 6 fix 1), then Drive.revert. -> points given back
function Drive.refund(g)
	local before = g.pts
	if g.pending then
		g.pts = math.min(g.pts + (g.pending_cost or 0), Drive.cap(g))
	end
	Drive.revert(g)
	return g.pts - before
end

local REFUSED_SPEND = { air = true, busy = true, form = true, off = true } -- drive task 7: "form" too
function Drive.follow(g, ev)
	if not ev then
		return nil
	end
	if ev.revert then
		Drive.revert(g)
		return ev.revert
	end
	if ev.drive_refused and REFUSED_SPEND[ev.drive_refused] and g.pending then
		Drive.refund(g)
		return "refused"
	end
	return nil
end

local FILLS = { npc = true, nextbot = true, player = true, sora = true, boss = true } -- boss: plan 2 Task 7 (an enemy, as KH2)
function Drive.fills(kind)
	return FILLS[kind] == true
end

function Drive.decide(g, op, form, c)
	if not Drive.queue_free(c.seq, c.done) then
		return nil, "queue"
	end
	if op == 2 then
		if g.form == 0 then
			return nil, "noform"
		end
		if c.battle and is_anti(g.form) and not g.chosen then
			return nil, "anti" -- KH2 greys Anti's Revert while in battle (EXE)
		end
		if c.st and c.st.cmd == false then
			return nil, "busy" -- the motion takes no Revert now (D-DF-17)
		end
		return true
	end
	if op ~= 1 then
		return nil, "badop"
	end
	local d = Forms.DEFS[form]
	if not d then
		return nil, "badform"
	end
	if d.noMenu and not c.pick then
		return nil, "nomenu" -- Anti: only the roll gives it (EXE)
	end
	if c.enabled == false then
		return nil, "off" -- master task 1: the form's own feature ConVar is 0
	end
	if not c.data then
		return nil, "nodata"
	end
	if c.over then
		return nil, "over" -- the fight is decided (EXE, D-HUD-65)
	end
	return Drive.request_ok(g, Forms.pick_cost(form), c.st)
end

return Drive
