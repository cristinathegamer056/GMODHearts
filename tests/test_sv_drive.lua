-- Drive task 7: sv_drive.lua under small GMod stubs (no game). Proves the server glue: feature 0 takes nothing, the queue
-- (one entry at a time), the step's events (start / enter / revert), the empty form gauge's Revert, refunds when the form
-- ends outside a step, the gauge kept across death and cleared at become 0, per-hit gain, the gauge size, the rate limit.
-- Drive task 8: kill drops (feature, attacker, kinds, tiers), orb pickups through the one gain path, orbMax, feature off.
local check = require("lib.check")

-- ---------------------------------------------------------------- stubs
local hooks, callbacks, nets = {}, {}, {}
local cv = { kh2sora_feature_drive = 0, kh2sora_valor_level = 1, kh2sora_drive_max = 9, kh2sora_debug_move = 1 }
local logs = {}
local now = 100
local players = {}
_G.SERVER = true
_G.util = { AddNetworkString = function() end }
_G.net = { Receive = function(n, fn) nets[n] = fn end }
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.cvars = { AddChangeCallback = function(n, fn) callbacks[n] = fn end }
_G.GetConVar = function(n)
	return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetInt = function() return cv[n] or 0 end }
end
_G.IsValid = function(e) return e ~= nil and e.valid ~= false end
_G.RealTime = function() return now end
_G.engine = { TickInterval = function() return 1 / 60 end } -- 1 GFR a tick, so the arithmetic is exact
_G.player = { GetAll = function() return players end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
-- drive task 8: the orb entities (ents.Create / FindByClass), oldest first
local made = {}
local function newOrb(class)
	local e = { valid = true, class = class }
	e.SetPos = function(s, v) s.pos = v end
	e.SetBig = function(s, b) s.big = b end
	e.Spawn = function() end
	e.Remove = function(s) s.valid = false end
	return e
end
_G.ents = {
	Create = function(class) local e = newOrb(class); made[#made + 1] = e; return e end,
	FindByClass = function(class)
		local t = {}
		for _, e in ipairs(made) do if e.valid and e.class == class then t[#t + 1] = e end end
		return t
	end,
}
local cmds = {}
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
local driveState = { grounded = true, free = true }
_G.KH2Sora = {
	IsSora = function(e) return e ~= nil and e.sora == true end,
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	DriveState = function() return driveState end,
	FormData = { [1] = true },
	HostOrAdmin = function(p, what) -- sh_player_class.lua's
		if p ~= nil and not p.admin then logs[#logs + 1] = what .. ": refused"; return false end
		return true
	end,
}

local function newPly(id)
	local v = { DriveSeq = 0, DriveReq = 0, DrivePts = 0, FormLeft = 0, FormTotal = 0, KS_drive_done = 0, KS_bmode = 0 }
	local p = { valid = true, sora = true, id = id, hp = 50, maxhp = 100, v = v }
	for k in pairs(v) do
		p["Get" .. k] = function(s) return s.v[k] end
		p["Set" .. k] = function(s, x) s.v[k] = x end
	end
	p.IsPlayer = function() return true end
	p.EntIndex = function(s) return s.id end
	p.Health = function(s) return s.hp end
	p.SetHealth = function(s, h) s.hp = h end
	p.GetMaxHealth = function(s) return s.maxhp end
	return p
end

require("kh2sora.sv_drive")

local function clear() for i = #logs, 1, -1 do logs[i] = nil end end
local function has(pat)
	for _, l in ipairs(logs) do if l:find(pat) then return true end end
	return false
end
local function count(pat)
	local n = 0
	for _, l in ipairs(logs) do if l:find(pat) then n = n + 1 end end
	return n
end
local function tickN(n) for _ = 1, n do hooks["Tick/kh2sora_drive"]() end end
-- the Loco step taking the queue head (as core/loco.lua does), with its events
local function step(p, ev, form)
	p.v.KS_drive_done = p.v.DriveSeq
	KH2Sora.DriveStep(p, { ev = ev, drive_done = p.v.DriveSeq, form = form or 0 }, 7)
end
local function setFeature(v)
	cv.kh2sora_feature_drive = v
	callbacks.kh2sora_feature_drive(nil, nil, tostring(v))
end

-- ---------------------------------------------------------------- tests
check.run("sv_drive_feature_off_takes_nothing", function()
	local p = newPly(1); players = { p }; clear()
	check.eq(select(2, KH2Sora.DriveRequest(p, 1, 1, "net")), "off")
	KH2Sora.DriveHit(p, 4, 0)
	tickN(5)
	check.eq(p.v.DriveSeq, 0); check.eq(p.v.DrivePts, 0); check.eq(#logs, 0, "no line with the feature off")
end)

check.run("sv_drive_queue_start_enter", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(2); players = { p }; clear()
	KH2Sora.DriveFill(p, 300)
	check.eq(KH2Sora.DriveRequest(p, 1, 1, "net"), true, "exactly the cost")
	check.eq(p.v.DriveSeq, 1); check.eq(p.v.DriveReq, 1); check.eq(p.v.DrivePts, 0)
	check.eq(has("DRIVE req ply=2 form=valor ok=1 why=%- pts=0"), true)
	-- a second request before Move took the first (Review Focus 5)
	KH2Sora.DriveFill(p, 900)
	check.eq(select(2, KH2Sora.DriveRequest(p, 1, 1, "net")), "queue")
	check.eq(p.v.DriveSeq, 1, "DriveSeq never skips")
	KH2Sora.DriveFill(p, 0)
	step(p, { drive_start = 1 })
	check.eq(has("DRIVE start ply=2 form=valor seq=1 cmd=7"), true)
	cv.kh2sora_valor_level = 3
	KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	check.eq(has("DRIVE enter ply=2 form=valor lv=3 left=3000 hp=100"), true, "(3 - 1 + 3) x 600, full HP")
	check.eq(p.v.FormTotal, 3000); check.eq(p.v.FormLeft, 3000)
	cv.kh2sora_valor_level = 1
	-- no gain in a form
	clear(); KH2Sora.DriveHit(p, 4, 0) -- D-MF-14: it costs 12 GFR of form time
	check.eq(has("DRIVE gain"), false)
	-- field drain at half speed (DriveTimeRelax), battle at full
	tickN(60)
	check.eq(p.v.FormLeft, 2958); check.eq(has("DRIVE tick ply=2 left=2958 battle=0"), true)
	p.v.KS_bmode = 1; tickN(60)
	check.eq(p.v.FormLeft, 2898)
	-- menu Revert
	check.eq(KH2Sora.DriveRequest(p, 2, 0, "net"), true)
	check.eq(p.v.DriveSeq, 2); check.eq(p.v.DriveReq, 0)
	clear(); step(p, { revert = "queue" })
	check.eq(has("DRIVE revert ply=2 why=menu"), true); check.eq(p.v.FormLeft, 0)
	check.eq(select(2, KH2Sora.DriveRequest(p, 2, 0, "net")), "noform")
end)

check.run("sv_drive_empty_revert_once", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(3); players = { p }; clear()
	KH2Sora.DriveFill(p, 300); now = now + 2
	KH2Sora.DriveRequest(p, 1, 1, "net"); step(p, { drive_start = 1 })
	KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	KH2Sora.DriveFormLeft(p, 2)
	p.v.KS_bmode = 1
	tickN(2)
	check.eq(p.v.DriveSeq, 2, "a Revert queued"); check.eq(p.v.DriveReq, 0)
	tickN(5)
	check.eq(p.v.DriveSeq, 2, "once")
	clear(); step(p, { revert = "queue" })
	check.eq(count("DRIVE revert ply=3 why=empty"), 1)
	-- the gauge fills again after the form
	KH2Sora.DriveHit(p, 4, 12)
	check.eq(has("DRIVE gain ply=3 %+3 pts=3 atkp=12"), true)
end)

check.run("sv_drive_death_refunds_untaken_keeps_gauge", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(4); players = { p }; clear(); now = now + 2
	KH2Sora.DriveFill(p, 450)
	KH2Sora.DriveRequest(p, 1, 1, "net")
	check.eq(p.v.DrivePts, 150)
	KH2Sora.DriveReset(p, "death") -- the queue entry was not taken by Move
	check.eq(p.v.DrivePts, 450, "refunded (Review Focus 1)")
	check.eq(p.v.KS_drive_done, p.v.DriveSeq, "queue dropped")
	check.eq(has("DRIVE revert ply=4 why=death"), true)
	-- taken (drive-in running) then death: the spend stays (GUESS), the gauge is kept across death
	now = now + 2
	KH2Sora.DriveRequest(p, 1, 1, "net"); step(p, { drive_start = 1 })
	KH2Sora.DriveReset(p, "death")
	check.eq(p.v.DrivePts, 150)
	KH2Sora.DriveReset(p, "spawn")
	check.eq(p.v.DrivePts, 150, "kept across death")
	KH2Sora.DriveReset(p, "off")
	check.eq(p.v.DrivePts, 0, "cleared at become 0")
end)

check.run("sv_drive_feature_off_mid_form", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(5); players = { p }; clear(); now = now + 2
	KH2Sora.DriveFill(p, 900)
	KH2Sora.DriveRequest(p, 1, 1, "net"); step(p, { drive_start = 1 })
	KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	setFeature(0)
	check.eq(count("DRIVE revert ply=5 why=off"), 1)
	check.eq(p.v.FormLeft, 0); check.eq(p.v.DrivePts, 600, "points kept")
	-- the Loco's own "off" revert on its next step logs nothing more
	step(p, { revert = "off" })
	check.eq(count("DRIVE revert"), 1)
	setFeature(1)
end)

check.run("sv_drive_step_refusal_refund", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(6); players = { p }; clear(); now = now + 2
	KH2Sora.DriveFill(p, 300)
	KH2Sora.DriveRequest(p, 1, 1, "net")
	step(p, { drive_refused = "air" })
	check.eq(p.v.DrivePts, 300); check.eq(has("DRIVE refused ply=6 why=air pts=300"), true)
	-- a form the step does not have (refused noform): the gauge follows the step
	now = now + 2
	KH2Sora.DriveRequest(p, 1, 1, "net"); step(p, { drive_start = 1 })
	KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	clear(); step(p, { drive_refused = "noform" }, 0)
	check.eq(has("DRIVE revert ply=6 why=reset"), true); check.eq(p.v.FormLeft, 0)
end)

check.run("sv_drive_max_rate_notsora", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(7); players = { p }; clear(); now = now + 2
	KH2Sora.DriveFill(p, 600)
	cv.kh2sora_drive_max = 3; callbacks.kh2sora_drive_max(nil, nil, "3")
	check.eq(has("DRIVE max ply=7 bars=3 pts=300"), true); check.eq(p.v.DrivePts, 300)
	cv.kh2sora_drive_max = 9; callbacks.kh2sora_drive_max(nil, nil, "9")
	check.eq(p.v.DrivePts, 300, "a raised max keeps the points")
	-- at most 4 requests a second; the drop is logged once
	clear()
	for _ = 1, 4 do KH2Sora.DriveRequest(p, 2, 0, "net") end
	check.eq(select(2, KH2Sora.DriveRequest(p, 2, 0, "net")), "rate")
	check.eq(select(2, KH2Sora.DriveRequest(p, 2, 0, "net")), "rate")
	check.eq(count("why=rate"), 1)
	now = now + 1.5
	check.eq(select(2, KH2Sora.DriveRequest(p, 2, 0, "net")), "noform", "a new second")
	-- not Sora; no form data on the server
	local q = newPly(8); q.sora = false
	check.eq(select(2, KH2Sora.DriveRequest(q, 1, 1, "net")), "notsora")
	KH2Sora.FormData[1] = nil
	KH2Sora.DriveFill(p, 900); now = now + 2
	check.eq(select(2, KH2Sora.DriveRequest(p, 1, 1, "net")), "nodata")
	KH2Sora.FormData[1] = true
	-- the Loco state not free
	driveState = { grounded = false, free = false, cmd = false }
	check.eq(select(2, KH2Sora.DriveRequest(p, 1, 1, "net")), "busy", "the motion takes no command")
	driveState = nil
	check.eq(select(2, KH2Sora.DriveRequest(p, 1, 1, "net")), "busy", "no state: noclip, a seat, water")
	driveState = { grounded = false, free = false, cmd = true }; now = now + 2
	check.eq(KH2Sora.DriveRequest(p, 1, 1, "net"), true, "in the air (D-DF-4)")
	driveState = { grounded = true, free = true }
end)

-- ---------------------------------------------------------------- drive task 8: orbs
local function victim(class, maxhp, opts)
	opts = opts or {}
	return { valid = true, GetClass = function() return class end, GetMaxHealth = function() return maxhp end,
		IsNPC = function() return opts.npc ~= false end, IsNextBot = function() return opts.nextbot == true end,
		WorldSpaceCenter = function() return "center" end }
end
local function liveCount()
	return #ents.FindByClass("kh2sora_driveorb")
end

check.run("sv_drive_orbs_kill_drop", function()
	setFeature(0); made = {}; clear()
	local a = newPly(11); players = { a }
	hooks["OnNPCKilled/kh2sora_drive_orbs"](victim("npc_citizen", 40), a)
	check.eq(#made, 0, "feature 0: no orb"); check.eq(#logs, 0, "feature 0: no line")
	setFeature(1); clear()
	hooks["OnNPCKilled/kh2sora_drive_orbs"](victim("npc_citizen", 40), a)
	check.eq(has("ORB drop victim=npc_citizen small=2 big=0 by=11"), true, "citizen tier 1")
	check.eq(#made, 2); check.eq(made[1].pos, "center", "at the victim's centre")
	check.eq(made[1].big, false); check.eq(made[2].big, false)
	made = {}
	hooks["OnNPCKilled/kh2sora_drive_orbs"](victim("npc_combine_s", 150), a)
	check.eq(has("ORB drop victim=npc_combine_s small=0 big=2 by=11"), true, "tier 2")
	hooks["OnNPCKilled/kh2sora_drive_orbs"](victim("npc_antlionguard", 500, { nextbot = false }), a)
	check.eq(has("small=0 big=4"), true, "tier 3")
	-- not by a Sora, a non-living victim, a self kill: nothing
	made = {}; clear()
	local plain = newPly(12); plain.sora = false
	hooks["OnNPCKilled/kh2sora_drive_orbs"](victim("npc_citizen", 40), plain)
	hooks["OnNPCKilled/kh2sora_drive_orbs"](victim("npc_citizen", 40), nil)
	hooks["OnNPCKilled/kh2sora_drive_orbs"](victim("prop_thing", 40, { npc = false }), a)
	hooks["PlayerDeath/kh2sora_drive_orbs"](a, nil, a)
	check.eq(#made, 0, "no orb"); check.eq(count("ORB drop"), 0)
	-- a player killed by a Sora: tier 1 whatever his max HP
	local v = newPly(13); v.maxhp = 1000; v.GetClass = function() return "player" end
	v.WorldSpaceCenter = function() return "center" end
	hooks["PlayerDeath/kh2sora_drive_orbs"](v, nil, a)
	check.eq(has("ORB drop victim=player small=2 big=0 by=11"), true, "player tier 1")
	-- a nextbot
	hooks["OnNPCKilled/kh2sora_drive_orbs"](victim("my_nextbot", 40, { npc = false, nextbot = true }), a)
	check.eq(has("ORB drop victim=my_nextbot small=2"), true, "nextbot")
end)

check.run("sv_drive_orbs_take_one_gain_path", function()
	setFeature(1); clear()
	local p = newPly(21); players = { p }
	check.eq(KH2Sora.OrbTake(p, false), 1, "small +1")
	check.eq(KH2Sora.OrbTake(p, true), 3, "big +3")
	check.eq(has("ORB take ply=21 big=0 %+1 pts=1"), true); check.eq(has("ORB take ply=21 big=1 %+3 pts=4"), true)
	check.eq(p.v.DrivePts, 4, "published")
	KH2Sora.DriveFill(p, 900); clear()
	check.eq(KH2Sora.OrbTake(p, true), 0, "full gauge: taken for 0")
	check.eq(has("ORB take ply=21 big=1 %+0 pts=900"), true)
	local q = newPly(22); q.sora = false
	check.eq(KH2Sora.OrbTake(q, true), 0, "not Sora")
	setFeature(0); clear()
	check.eq(KH2Sora.OrbTake(p, true), 0, "feature 0"); check.eq(#logs, 0)
end)

check.run("sv_drive_orbs_max_and_off", function()
	setFeature(1); made = {}; clear()
	check.eq(KH2Sora.OrbDrop("here", 254, 0, "debug", 1), 254)
	check.eq(KH2Sora.OrbDrop("here", 1, 4, "debug", 1), 2, "KH2's list is full at 256: the rest never comes")
	check.eq(liveCount(), 256); check.eq(made[1].valid, true, "the oldest stays")
	check.eq(made[255].big, false); check.eq(made[256].big, true)
	clear()
	check.eq(KH2Sora.OrbDrop("here", 0, 4, "debug", 1), 0); check.eq(#logs, 0)
	made[1].taken = true -- one flies into a Sora: it has left the list
	check.eq(KH2Sora.OrbDrop("here", 0, 4, "debug", 1), 1)
	KH2Sora.OrbExpired(1); KH2Sora.OrbExpired(3)
	tickN(1)
	check.eq(has("ORB expire n=4"), true)
	clear(); tickN(1)
	check.eq(count("ORB expire"), 0, "logged once")
	setFeature(0)
	check.eq(liveCount(), 0, "feature 0 removes every orb")
	check.eq(KH2Sora.OrbDrop("here", 1, 0, "debug", 1), 0, "feature 0: no drop")
	check.eq(#ents.FindByClass("kh2sora_driveorb"), 0)
end)

-- master1 review I1: the server refuses a form row whose own feature ConVar is 0 (net / dbg_drive_as path), and takes it
-- when the switch is 1; Valor (no feature of its own) is untouched
check.run("sv_drive_form_feature_off_refused", function()
	local Forms = require("kh2sora.core.forms")
	Forms.DEFS[9] = { key = "fake", cost = 3, prty = {}, items = {}, growth = {}, feature = "kh2sora_feature_fake", src = {} }
	KH2Sora.FormData[9] = true
	local ok, err = pcall(function()
		cv.kh2sora_feature_drive = 1
		cv.kh2sora_feature_fake = 0
		local p = newPly(31); players = { p }; clear()
		KH2Sora.DriveFill(p, 900)
		check.eq(select(2, KH2Sora.DriveRequest(p, 1, 9, "net")), "off", "feature 0: refused off")
		check.eq(p.v.DriveSeq, 0, "nothing queued"); check.eq(p.v.DrivePts, 900, "nothing spent")
		check.eq(has("DRIVE req ply=31 form=fake ok=0 why=off"), true)
		now = now + 10
		cv.kh2sora_feature_fake = 1
		check.eq(KH2Sora.DriveRequest(p, 1, 9, "net"), true, "feature 1: taken")
		local q = newPly(32); players = { q }
		KH2Sora.DriveFill(q, 900)
		check.eq(KH2Sora.DriveRequest(q, 1, 1, "net"), true, "valor: no own feature")
	end)
	Forms.DEFS[9] = nil
	KH2Sora.FormData[9] = nil
	cv.kh2sora_feature_fake = nil
	assert(ok, err)
end)

check.run("sv_orb_in_form_gives_form_time", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(31); players = { p }; clear(); now = now + 2
	KH2Sora.DriveFill(p, 300)
	KH2Sora.DriveRequest(p, 1, 1, "net"); step(p, { drive_start = 1 })
	KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	KH2Sora.DriveFormLeft(p, 500); clear()
	check.eq(KH2Sora.OrbTake(p, true), 36) -- 3 points x 12
	check.eq(p.v.FormLeft, 536); check.eq(p.v.DrivePts, 0)
	check.eq(has("ORB take ply=31 big=1 %+36 GFR left=536"), true)
	KH2Sora.DriveReset(p, "off")
end)

check.run("sv_drive_hits_cost_form_time", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(41); players = { p }; clear(); now = now + 2
	KH2Sora.DriveFill(p, 300)
	KH2Sora.DriveRequest(p, 1, 1, "net"); step(p, { drive_start = 1 })
	KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	KH2Sora.DriveFormLeft(p, 20); clear()
	KH2Sora.DriveHit(p, 4, 178)
	check.eq(p.v.FormLeft, 8); check.eq(p.v.DrivePts, 0)
	check.eq(has("DRIVE cost ply=41 %-12 GFR left=8 atkp=178"), true); check.eq(has("DRIVE gain"), false)
	-- the next hit empties it: the form stays until the motion takes a Revert
	driveState = { grounded = true, free = false, cmd = false }
	local seq = p.v.DriveSeq
	KH2Sora.DriveHit(p, 4, 178)
	tickN(30)
	check.eq(p.v.FormLeft, 0); check.eq(p.v.DriveSeq, seq, "no Revert before that")
	-- an orb before that keeps the form
	KH2Sora.OrbTake(p, false)
	driveState = { grounded = true, free = false, cmd = true }
	tickN(1)
	check.eq(p.v.DriveSeq, seq, "12 GFR left again")
	KH2Sora.DriveHit(p, 4, 178); clear()
	tickN(3)
	check.eq(p.v.DriveSeq, seq + 1, "one Revert"); check.eq(p.v.DriveReq, 0)
	step(p, { revert = "queue" })
	check.eq(count("DRIVE revert ply=41 why=empty"), 1)
	driveState = { grounded = true, free = true }
	-- feature off: nothing
	cv.kh2sora_feature_drive = 0; clear()
	KH2Sora.DriveHit(p, 4, 178)
	check.eq(#logs, 0)
	cv.kh2sora_feature_drive = 1
end)

check.run("sv_drive_menu_revert_held_back", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(42); players = { p }; clear(); now = now + 2
	KH2Sora.DriveFill(p, 300)
	driveState = { grounded = true, free = true, cmd = true }
	KH2Sora.DriveRequest(p, 1, 1, "net"); step(p, { drive_start = 1 })
	KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	local seq = p.v.DriveSeq
	driveState = { grounded = false, free = false, cmd = false }
	local ok, why = KH2Sora.DriveRequest(p, 2, 0, "net")
	check.eq(ok, false); check.eq(why, "busy"); check.eq(p.v.DriveSeq, seq, "nothing queued: no buffer")
	driveState.cmd = true
	tickN(5)
	check.eq(p.v.DriveSeq, seq, "the refused press does not come later")
	check.eq(KH2Sora.DriveRequest(p, 2, 0, "net"), true); check.eq(p.v.DriveSeq, seq + 1)
	driveState = { grounded = true, free = true }
end)

-- player feedback (s10): the host's "Fill the Drive gauge" button and the "always full" switch
check.run("sv_drive_fill_button: every Sora, nobody else; only the host / an admin / the console; nothing with the feature off", function()
	setFeature(1)
	local a, b, c = newPly(51), newPly(52), newPly(53); c.sora = false; a.admin = true
	players = { a, b, c }; clear()
	cmds.kh2sora_fill_drive(b)
	check.eq(a.v.DrivePts + b.v.DrivePts, 0, "a guest is refused"); check.eq(has("refused"), true)
	cmds.kh2sora_fill_drive(a)
	check.eq(a.v.DrivePts, 900); check.eq(b.v.DrivePts, 900); check.eq(c.v.DrivePts, 0); check.eq(c.kh2sora_drive, nil)
	check.eq(has("DRIVE fill by=51 soras=2"), true)
	KH2Sora.DriveFill(a, 0); cmds.kh2sora_fill_drive(nil); check.eq(a.v.DrivePts, 900); check.eq(has("DRIVE fill by=0 soras=2"), true)
	setFeature(0); KH2Sora.DriveFill(a, 0); cmds.kh2sora_fill_drive(a); check.eq(a.v.DrivePts, 0)
	setFeature(1)
end)

check.run("sv_drive_always_full: off = nothing; on = the Drive gauge of every Sora, also in a form; the form gauge runs out as always", function()
	setFeature(1); cv.kh2sora_drive_always = 0; cv.kh2sora_valor_level = 1
	local p = newPly(54); players = { p }
	tickN(3); check.eq(p.v.DrivePts, 0); check.eq(p.kh2sora_drive, nil, "switch off: not touched")
	cv.kh2sora_drive_always = 1; tickN(1); check.eq(p.v.DrivePts, 900)
	check.eq(KH2Sora.DriveRequest(p, 1, 1, "net"), true); check.eq(p.v.DrivePts, 600, "the spend is KH2's")
	tickN(1); check.eq(p.v.DrivePts, 900)
	step(p, { drive_start = 1 }); KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	local left = p.v.FormLeft; check.eq(left > 0, true)
	tickN(60); check.eq(p.v.FormLeft, left - 30, "the field's own drain"); check.eq(p.v.DrivePts, 900)
	KH2Sora.DriveFormLeft(p, 0); tickN(1); check.eq(p.v.DriveReq, 0); step(p, { revert = "queue" }); check.eq(p.v.FormLeft, 0, "he leaves the form"); check.eq(p.v.DrivePts, 900)
	cv.kh2sora_drive_max = 5; callbacks.kh2sora_drive_max(nil, nil, "5"); tickN(1); check.eq(p.v.DrivePts, 500)
	cv.kh2sora_drive_max = 9; callbacks.kh2sora_drive_max(nil, nil, "9"); tickN(1); check.eq(p.v.DrivePts, 900)
	cv.kh2sora_drive_always = 0; KH2Sora.DriveFill(p, 100); tickN(5); check.eq(p.v.DrivePts, 100)
	setFeature(0); cv.kh2sora_drive_always = 1; tickN(5); check.eq(p.v.DrivePts, 100, "Drive Forms off"); cv.kh2sora_drive_always = 0
end)

-- plan 4 Task 7 fix round 2 (N1): a form saved by a boss hold (ply.kh2sora_held_form, sh_move.lua) never outlives a Drive reset
check.run("T7 fix N1: DriveReset clears the form a boss hold saved, for every reason", function()
	cv.kh2sora_feature_drive = 1
	for _, why in ipairs({ "off", "class", "death", "spawn", "on", "tp" }) do
		local p = newPly(7); players = { p }; clear()
		p.kh2sora_held_form = 1
		KH2Sora.DriveReset(p, why)
		check.eq(p.kh2sora_held_form, nil, why)
	end
end)

check.run("D-BOSS-71: the form gauge runs on the end scene's time", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(71); players = { p }
	KH2Sora.DriveFill(p, 300); KH2Sora.DriveRequest(p, 1, 1, "net"); step(p, { drive_start = 1 })
	KH2Sora.DriveStep(p, { ev = { form_enter = 1 }, drive_done = 1, form = 1 }, 8)
	p.v.KS_bmode = 1; tickN(1)
	local left, slow, was = p.v.FormLeft, 0, _G.CurTime
	_G.CurTime = _G.CurTime or function() return 0 end
	KH2Sora.BossSceneTick = function() return slow end
	tickN(100); check.eq(p.v.FormLeft, left, "KH2's world stands")
	slow = 0.1; tickN(100); check.near(left - p.v.FormLeft, 10, 1.01)
	KH2Sora.BossSceneTick = nil; _G.CurTime = was
end)

check.run("sv_drive_over", function() -- D-HUD-65: the fight is decided: no form any more, the points stay; Revert goes on
	cv.kh2sora_feature_drive = 1
	local p = newPly(72); players = { p }
	KH2Sora.DriveFill(p, 300); KH2Sora.FightOver = function(q) return q == p end
	check.eq(select(2, KH2Sora.DriveRequest(p, 1, 1, "net")), "over"); check.eq(p.v.DrivePts, 300); check.eq(p.v.DriveSeq, 0)
	KH2Sora.FightOver = nil
	check.eq(KH2Sora.DriveRequest(p, 1, 1, "net"), true)
end)

check.run("he is leaving a boss fight (sv_bossleave.lua): no Drive, no Limit, nothing is paid", function()
	cv.kh2sora_feature_drive = 1
	local p = newPly(77); players = { p }; clear()
	KH2Sora.DriveFill(p, 300)
	KH2Sora.BossLeaving = function(q) return q == p end
	for _, op in ipairs({ 1, 3 }) do check.eq(select(2, KH2Sora.DriveRequest(p, op, 1, "net")), "leaving") end
	KH2Sora.BossLeaving = nil
	check.eq(p.v.DrivePts, 300); check.eq(p.v.DriveSeq, 0)
	check.eq(KH2Sora.DriveRequest(p, 1, 1, "net"), true, "out: as ever")
end)
