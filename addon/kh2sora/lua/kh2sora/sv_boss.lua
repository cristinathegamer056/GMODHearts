-- Organization XIII bosses, the shared base: server glue (plan 2 Task 7; spec
-- our notes). Everything that can be tested is in core/: bossspawn.lua (who
-- may spawn, one fight per server, fighters), bossrun.lua (one KH2 frame of the fight), bossfight.lua (the group rules),
-- soralevel.lua (the "Sora level"), ring.lua. This file asks GMod (players, traces, damage) and logs.
--
-- kh2sora_feature_bosses 0: nothing below the switch runs; ONE "kh2sora: BOSS off" line at load; the spawn
-- menu's Bosses group is hidden (cl_menu.lua). The VM, the engine-call registry, the ring glue and the Sora-level table
-- are loaded on the FIRST spawn with the switch on, not before.
--
-- This file is the engine-call registry's single owner (core/bdxcall/init.lua): GMod's include runs a file again and
-- returns a NEW table each time, so the registry is included once here and each group's install(BdxCall) fills it.
--
--   KH2Sora.BossRegister(name, def)   a boss the server can spawn (def: core/bosstest.lua BossTest.def()'s shape:
--       name, label, model, bdx (bytes), tables, motions, default_len). Global2 "kh2sora_boss_list" = "name=Label;..."
--       (the spawn menu's list). Plan 3 registers Roxas from the player's build.
--   kh2sora_boss_spawn [name] [data|story]   (Data and the first boss when not named; story only with kh2sora_debug_tools 1) anyone, on a dedicated server admins (kh2sora_boss_admins); the spawn menu runs it.
--       Refusals: one chat line to the asker + "kh2sora: BOSS refused <why> by=<userid>". The slot is claimed BEFORE the
--       ring search (core/bossspawn.lua: two players at the same moment = the second is refused, Review Focus 5) and
--       released when the ring is refused / nobody can fight.
--   kh2sora_boss_leave [all]   out of the fight by one's own word, or its end for all by the host's: sv_bossleave.lua
--   KH2Sora.BossCanHit(ply, ent) / KH2Sora.BossTakeHit(ent, ply, row, attack, kh2[, boost, ball, atkp])   sv_combat.lua's hit path; boost(k) -> k =
--     the attacker's element Boost / Combo Boost after the resistance (bossboost work), row.str_add = his Berserk Charge; atkp = the row's number (his script asks for it, 2,45);
--     -> true when he is immune to the hit (his element bytes multiply to 0). Motion range 27 refuses the hit: no damage, but its karma counts and it is heard (core/bossrun.lua hit_boss "safe")
--   NW2Float kh2sora_watch (> 0: the KH2 camera of this held player looks at the boss, from this server time on) and kh2sora_camreset (the server time
--   of the last camera_reset for him): core/bossrun.lua holds .watch / cam_resets -> cl_boss.lua KH2Sora.BossWatch / BossCamReset -> cl_camera.lua
--   NW2String kh2sora_intro (core/bossintro.lua text): the start scene's length and where this fighter was put for it; NW2Float kh2sora_introt: its start
--   KH2Sora.BossShove(ent, dx, dy, by)   sh_move.lua's body push (by = who; beaten: only those in his end scene move him); NetworkVar BodyBits = what the fighters may do with him now (core/actor.lua)
--   KH2Sora.BossThink(ent)            entities/kh2sora_boss.lua's Think: the KH2 frames due this tick
-- Plan 3 Task 3: bosses from the player's build. With the switch on, each name in BossGen.LIST whose gen table
--   (lua/kh2sora/gen/boss_<name>.lua, builder/gmod/bossdata.py, KH2-derived, git-ignored) is on this server is registered
--   (core/bossgen.lua makes the def): "BOSS registered roxas ..." or "BOSS roxas none (...)" / "BOSS ERROR roxas gen: ..".
--   The gen table is NOT sent to clients: each client draws from its own build (cl_boss.lua).
-- The drawn motion: after every KH2 frame core/bossdraw.lua says whether the motion record changed (a new slot / set /
--   speed, or the clock off by more than BossDraw.TOL); the last record of the tick goes onto the entity's NetworkVars
--   (always, not only with debug: Task 3 carry 1; bounded, a record per motion change). The record's time is that KH2
--   frame's server time (CurTime minus the frames still due after it, plus one frame: anim fix 5, think). Debug line: "BOSS motion slot=.. set=.. f0=..
--   speed=..".
-- His place and facing: every KH2 frame of a tick goes to the clients by itself with its own server time, as a record's (sendPlace,
--   core/bossclock.lua), marked when he came there in no time: a warp (more than WARP_U in one KH2 frame) or a facing snap (more than
--   BossDraw.YAW_SNAP). Debug lines: "ACTOR warp ent=.. t=.. d=..", "BOSS yaw t=.. from=.. to=..". The server keeps the same history:
--   KH2Sora.BossSeen(ply, ent, tick) -> Vector | nil   from his place now to where ply's client drew him when it sent a command naming that
--   tick (sv_combat.lua seenBox). How far that client draws behind: from its snapshot rate, or what it says itself (net "kh2sora_boss_lag"),
--   KH2Sora.BossBalls(ent[, ply, tick]) -> { { x, y, z, r } .., place } | nil   the balls he is hit on, now or then (below, D-BOSS-44)
--   within [that, BossClock.MAX] (0.15 s). nil (his place now) when the whole way back is more than his ping + SEEN_SLACK or sv_maxunlag.
--
-- A BOSS'S OWN FILES (Saix, Xaldin, Xigbar, Larxene; what only he needs goes there, not in here):
--   core/boss_<name>.lua     plain tables: his rows of core/bossgen.lua's and core/actor.lua's tables, the last word on his def (core/bossown.lua says how). Server and client
--   cl_boss_<name>.lua       his client half, run at the end of cl_boss.lua (his gen table and his feature switch it asks for itself)
--   sv_boss_<name>.lua       his server half: include gives function(M, D) -> hooks, run at the start of each of his fights (def.glue instead of the file: tests)
--     M = the loaded cores (M.BossRun, M.BossObj, M.BossFight, M.BossKin, M.Ring, ..)
--     D = { queueFx, sendEvents, log = L, debug, share = KH2Sora.BossShare, bodies(f) -> { { ent, run, h = engine handle, lead = bool } .. }: the bodies that are there, who leads first }
--     THE HOOK TABLE (all may be missing; an error in one ends the fight with one "BOSS ERROR" line). f = the fight's record: f.ent, f.run = the leading body's entity and run
--     (another one may lead a frame later: ask f, keep neither), f.def, f.ring, f.ply[userid] = player (IsValid first), f.gauge = { value, max } | nil
--       start(f)               spawnBody's end: everybody is placed, no KH2 frame has run
--       event(f, e, t, h)      ownEvents: each event e = { kind, .. } of a KH2 frame (kinds: heads of core/bossobj.lua, core/bdxcall/*.lua), of every body: h = whose. t = that frame's
--                              server time. Also while he stands there after winning, and once more in finish() for what the last blow left (won)
--       frame(f, t)            think and leave.frame: the end of each KH2 frame, after its events, places and hits
--       tick(f)                think, and leave's while he stands there after winning: the end of a server tick
--       stick(f, id) -> x, z, w  | nil   where fighter id's stick points (boss space, unit) and how far (0 to 1), while the script has him float in a hold (core/bossrun.lua o.stick)
--       over(f, why)           finish(): once, before anything is cleaned up. why = won | lost | left | quit | error | removed ..: undo here all that start / event / frame / tick did to a player
-- SEVERAL BODIES (def.kin; core/bosskin.lua, sv_bosskin.lua): each has its own kh2sora_boss entity. NetworkVar BodyNo: 0 = the one who leads (the NW2Entity kh2sora_boss of every fighter
--   points to it), else 1, 2, ..; all entities of a fight have the same ring. BossCanHit, BossTakeHit, BossNear, BossShove take any of them; the struck body feels the hit.
-- WHAT THE SCRIPT'S EVENTS BECOME (ownEvents; of any body):
--   gauge          NetworkVars Gauge, GaugeMax (hundredths; 0 = none) of the leading body's entity; before the first event def.tables.gauge
--   camera_warp    NW2Float kh2sora_camwarp (server time) of the fighter it is for -> KH2Sora.BossCamWarp -> cl_camera.lua
--   obj_control    kind 0: NW2Bool kh2sora_nocontrol of every fighter still in -> KH2Sora.BossNoControl -> cl_input.lua. Off again when he is out and at the fight's end
--   camera_shake   nothing but a debug line (D-BOSS-371)
--   fx_set_color   core/bossfxnet.lua's op set_color -> core/bossfxplay.lua inst.color -> core/fxplay.lua
--
-- Log lines (all "kh2sora: BOSS ..."): off | spawn <name> <mode> level=<n> by=<userid> | fight fighters=<ids> hp=<n> |
--   out <id> <dead|left|model|ring|quit> | hit by=<id> dmg=<kh2> hp=<n> karma=<f> (kh2sora_debug_boss 1) | atk <id> row=<n>
--   sub=<n> kh2=<n> gmod=<n> [blocked=<window|reflect|deflect|invuln|barrier|leaf|aerial> [reflected]] (debug) | difficulty <name> (not Standard) | won by=<id> | lost | left | quit | ring open | calls missing=<n> | soralevel level=<n> str=<n> def=<n> hp=<kh2> max=<gmod> |
--   sorahp back <id> max=<n> (debug) |
--   no soralevel | removed (switch off) | rc <id> cmd=<n> slot=<n> (plan 3 Task 5; more in its block below)
-- Debug (kh2sora_debug_tools 1, host): kh2sora_dbg_boss_testscript (registers the hand-made "test" boss,
--   core/bosstest.lua), kh2sora_dbg_boss_spawn_as <who> <name> <story|data> (the spawn as that player: host|humanN|botN|
--   UserID), kh2sora_dbg_boss_end (ends the fight now), kh2sora_dbg_boss_pose <slot> [set 1|161] [frame] [speed] | off
--   (plan 3 Task 3: the drawn motion record held at that slot / frame for a look; the fight itself runs on; "off" = the
--   script's motion again; log "BOSS pose slot=.. set=.. f0=.. speed=.."), kh2sora_dbg_boss_round <cm> [hp] | off (at the end of this file).
local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
if not SERVER then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local BossSpawn = need("kh2sora/core/bossspawn.lua")
local Actor = need("kh2sora/core/actor.lua")
local BossGen = need("kh2sora/core/bossgen.lua")

local cvOn = GetConVar("kh2sora_feature_bosses")
local cvAdmins = GetConVar("kh2sora_boss_admins")
local cvLevel = GetConVar("kh2sora_boss_level")
local cvSora = GetConVar("kh2sora_sora_level")
local cvSoraData = GetConVar("kh2sora_sora_level_data") -- Data fights (D-BOSS-13)
local cvBoosts = GetConVar("kh2sora_power_boosts")
local cvDiff = GetConVar("kh2sora_boss_difficulty")
local cvMax = GetConVar("kh2sora_boss_max")
local cvVisit = GetConVar("kh2sora_boss_visit") -- (core/bossvisit.lua)
local cvDebug = GetConVar("kh2sora_debug_boss")
local cvTools = GetConVar("kh2sora_debug_tools")
local cvScale = GetConVar("kh2sora_hp_scale")
local cvHpMax = GetConVar("kh2sora_hp_max")

local function on() return cvOn and cvOn:GetBool() end
-- who may call a boss; the clients' menus are told (Global2 "kh2sora_boss_who" = "admins" | "all"): a client need not know what kind of server it is on
local function adminsOnly(v) return BossSpawn.admins(tonumber(v) or -1, game.IsDedicated ~= nil and game.IsDedicated()) end
local function publishWho(v) SetGlobal2String("kh2sora_boss_who", adminsOnly(v) and "admins" or "all") end
publishWho(cvAdmins and cvAdmins:GetString())
cvars.AddChangeCallback("kh2sora_boss_admins", function(_, _, new) publishWho(new) end, "kh2sora_boss")
local function debug() return cvDebug and cvDebug:GetBool() end
local function L(fmt, ...) KH2Sora.Log("BOSS " .. fmt, ...) end
-- the cores' own lines already start "kh2sora: "
local function coreLog(line)
	line = tostring(line):gsub("^kh2sora: ", "")
	KH2Sora.Log("%s", line)
end

if not on() then L("off") end

-- the Loco modes that play a hurt motion (core/loco.lua HURT = KH2's slots 10..39)
local HURT_MODES = { flinch = true, airflinch = true, blow = true, blowland = true, airwall = true }

-- the clients' menus are told that a fight is on (Global2 "kh2sora_boss_on" = "1" | ""): a boss far away, or beaten and still lying there, says it wrongly
local slot = BossSpawn.new(function(taken) SetGlobal2String("kh2sora_boss_on", taken and "1" or "") end)
local defs, order = {}, {}
local fight -- { ent, run, ring, name, mode, ids = {id = ply}, ... } the one fight

-- a boss with a switch of his own (BossGen.FEATURE): off = as if this server had none of him
local switched = {} -- name -> bool
for name, cvar in pairs(BossGen.FEATURE) do
	local c = GetConVar(cvar)
	switched[name] = c ~= nil and c:GetBool()
end
local function there() -- the registered ones that can be called
	local out = {}
	for _, n in ipairs(order) do if switched[n] ~= false then out[#out + 1] = n end end
	return out
end

local function publish()
	local parts = {}
	for _, n in ipairs(there()) do parts[#parts + 1] = n .. "=" .. (defs[n].label or n) end
	SetGlobal2String("kh2sora_boss_list", table.concat(parts, ";"))
end

function KH2Sora.BossRegister(name, def)
	if type(name) ~= "string" or not name:match("^[%w_]+$") or type(def) ~= "table" or type(def.bdx) ~= "string" then
		return L("ERROR register: bad boss %s", tostring(name))
	end
	if not defs[name] then order[#order + 1] = name end
	defs[name] = def
	publish()
	L("registered %s (%d bytes of script)", name, #def.bdx)
end

-- ------------------------------------------------------------------ lazy load (first spawn with the switch on)
local M -- the loaded modules
-- Garry's Mod's include runs a file again every time, and these cores name each other: 280 runs of 28 files, 112 ms and 27 MB (measured
-- offline; live one frame of 130 ms at the first spawn). In here each one runs once, as the tests' require does
local function includeOnce(fn)
	local real, seen = include, {}
	_G.include = function(p)
		local r = seen[p]
		if r == nil then
			r = real(p)
			seen[p] = r == nil and false or r
		end
		return r
	end
	local ok, err = pcall(fn)
	_G.include = real
	if not ok then error(err, 0) end
end
local loadAll
local function load()
	if not M then includeOnce(loadAll) end
	return M
end
function loadAll()
	-- filled in a local table: M is set only when every part loaded (an error leaves M nil, the next spawn loads again)
	local m = {}
	m.BdxCall = need("kh2sora/core/bdxcall/init.lua")
	need("kh2sora/core/bdxcall/math.lua").install(m.BdxCall)
	need("kh2sora/core/bdxcall/obj.lua").install(m.BdxCall)
	need("kh2sora/core/bdxcall/battle.lua").install(m.BdxCall)
	m.World = need("kh2sora/core/bdxcall/world.lua")
	m.World.install(m.BdxCall)
	need("kh2sora/core/bdxcall/seph.lua").install(m.BdxCall)
	need("kh2sora/core/bdxcall/org.lua").install(m.BdxCall)
	need("kh2sora/core/bdxcall/xigbar.lua").install(m.BdxCall)
	need("kh2sora/core/bdxcall/mob.lua").install(m.BdxCall) -- (the enemies' calls; command_override, 1,165, is a boss's too)
	m.BdxVM = need("kh2sora/core/bdxvm.lua")
	if KH2Sora.MobModules then KH2Sora.MobModules(m, need) end -- (sv_mob.lua: Heartless and Nobodies run on these)
	m.BossRun = need("kh2sora/core/bossrun.lua")
	m.BossFight = need("kh2sora/core/bossfight.lua")
	m.Ring = need("kh2sora/core/ring.lua")
	m.Units = need("kh2sora/core/units.lua")
	m.Clock = need("kh2sora/core/clock.lua")
	m.Damage = need("kh2sora/core/damage.lua")
	m.Difficulty = need("kh2sora/core/difficulty.lua")
	m.Blade = need("kh2sora/core/blade.lua") -- where a hit shows (D-BOSS-46)
	m.Params = need("kh2sora/core/params.lua")
	m.MoveMath = need("kh2sora/core/movemath.lua") -- what is a loose prop
	m.Forms = need("kh2sora/core/forms.lua") -- the held one's turning speed
	m.SoraLevel = need("kh2sora/core/soralevel.lua")
	m.Support = need("kh2sora/core/support.lua")
	m.BossDraw = need("kh2sora/core/bossdraw.lua")
	m.BossClock = need("kh2sora/core/bossclock.lua")
	m.AClock = need("kh2sora/core/actorclock.lua") -- plan 3 Task 7: the sync probe's marks
	m.BossHits = need("kh2sora/core/bosshits.lua")
	m.BossObj = need("kh2sora/core/bossobj.lua")
	m.BossKin = need("kh2sora/core/bosskin.lua")
	m.BossBody = need("kh2sora/core/bossbody.lua")
	m.BossCmd = need("kh2sora/core/bosscmd.lua")
	m.BossFinish = need("kh2sora/core/bossfinish.lua")
	m.BossIntro = need("kh2sora/core/bossintro.lua") -- how long the start scene is (star)
	m.BossEnding = need("kh2sora/core/bossending.lua") -- D-BOSS-604: his arrival and farewell (sv_bossending.lua)
	m.BossFxNet = need("kh2sora/core/bossfxnet.lua") -- plan 5 Task 4: his effect / sound events' net message
	m.BossAlly = need("kh2sora/core/bossally.lua") -- D-BOSS-55
	m.BossOrb = need("kh2sora/core/bossorb.lua")
	m.SoraDown = need("kh2sora/core/soradown.lua") -- D-BOSS-83
	m.BossFloor = need("kh2sora/core/bossfloor.lua") -- Data Axel plan Task 10: what the fire takes
	m.MpAbil = need("kh2sora/core/mpabil.lua")
	m.BossHp = need("kh2sora/core/bosshp.lua") -- boss fix wave A1: Sora's HP from his level
	include("kh2sora/sv_ring.lua")
	local t = KH2Sora.GenLoad and KH2Sora.GenLoad:read("kh2sora/gen/soralevel.lua") or nil
	m.SoraLevel.set(t)
	if not m.SoraLevel.ready() then L("no soralevel (no gen/soralevel.lua: run the Convert again; boss fights use the normal numbers)") end
	M = m
end

-- ------------------------------------------------------------------ bosses from the build (plan 3 Task 3)
local genDone = {} -- name -> true: each is read once
local function registerGen()
	for _, name in ipairs(BossGen.LIST) do
		local rel = "kh2sora/gen/boss_" .. name .. ".lua"
		local skip = genDone[name] or switched[name] == false
		if not skip then genDone[name] = true end
		if skip then -- nothing to say
		elseif not (file and file.Exists(rel, "LUA")) then
			L("%s none (no gen/boss_%s.lua in this server's build: run Setup.cmd again)", name, name)
		else
			local ok, t = pcall(include, rel)
			local def, why = BossGen.def(name, ok and t or nil)
			if def and not def.hurt[1] then L("%s no body balls in this build (made before them): he is hit on a hull (Build-KH2 again)", name) end
			if def then KH2Sora.BossRegister(name, def) else L("ERROR %s gen: %s", name, ok and tostring(why) or tostring(t)) end
		end
	end
end
if on() then registerGen() end

-- what the first spawn would read, before it (sh_bosswarm.lua): these modules, the bosses' models
function KH2Sora.BossWarmSteps()
	local names = there()
	if not names[1] then return nil end -- no boss in this build (yet)
	local out = { { "modules", load } }
	for _, n in ipairs(names) do
		local l = { defs[n].model }
		for hand in pairs(defs[n].ally and defs[n].ally.hands or {}) do l[#l + 1] = "models/kh2sora/boss/" .. n .. "_" .. tostring(hand) .. ".mdl" end
		for _, r in pairs(defs[n].kin or {}) do if r.motions then l[#l + 1] = "models/kh2sora/boss/" .. r.name .. ".mdl" end end
		for _, m in ipairs(l) do out[#out + 1] = { m, function() if file.Exists(m, "GAME") then util.PrecacheModel(m) end end } end
	end
	return out
end
function KH2Sora.BossFightOn() return fight ~= nil end

-- ------------------------------------------------------------------ helpers
local function say(ply, line)
	if IsValid(ply) then KH2Sora.Say(ply, line) end -- (sv_ownlines.lua)
end
local function uid(ply) return IsValid(ply) and ply:UserID() or 0 end
local function isAdmin(ply) return not IsValid(ply) or ply:IsAdmin() or ply:IsListenServerHost() or game.SinglePlayer() end

local function soraStats(mode, name) -- mode = the fight's: "data" has its own Sora level (Data Roxas: Defense 51); name = the boss (BossGen.SORA)
	mode = BossGen.sora(name, mode)
	local boosts = cvBoosts and cvBoosts:GetInt() or 0
	if mode == "data" then return M.SoraLevel.boosted(M.SoraLevel.stats(cvSoraData and cvSoraData:GetInt() or M.SoraLevel.DATA_DEFAULT), boosts) end
	return M.SoraLevel.boosted(M.SoraLevel.stats(cvSora and cvSora:GetInt() or M.SoraLevel.DEFAULT, M.SoraLevel.STORY_AT), boosts) -- (HP: what he has by that fight)
end

-- the boss's own sheet words (BossFight.set_sheet: +0x188 / +0x18C = the level row's Strength / Defense)
local function sheetWord(run, off)
	local a = run.fight.sheet_addr
	if not a then return 0 end
	return M.BdxVM.peek(run.vm, a + off) or 0
end
local function bossHp(run)
	local a = run.fight.sheet_addr
	return a and M.BdxVM.peek(run.vm, a) or 0
end

-- The boss's events (effects, sounds, screen, camera: BossObj.drain, drained every frame).
-- Plan 5 Task 4 (D-BOSS-27): his effect and sound events go to EVERY client, always: net "kh2sora_boss_fx", binary
-- (core/bossfxnet.lua), sent once a tick, 255 records a message and as many messages as it takes. Each record carries the
-- server time of its own KH2 frame, so a client plays it on the drawn frame it belongs to (as the pose, MStart). Kept per
-- boss: a beaten one's body and the next fight may run in the same tick, and what a removed one still had goes with him.
-- Debug (kh2sora_debug_boss 1): "BOSS fx net msgs=<n> recs=<n> bytes=<n>" once a second (the sums since the last line;
-- bytes = the payload, for each client), "BOSS fx net skip=<n>" = starts with no element id (KH2 answers 0 to them) or
-- calls on the null effect; and all events as text, net "kh2sora_boss_ev" (one message per tick, at most EV_MAX lines;
-- the client logs them as "BOSS ..." lines too).
local EV_MAX = 32 -- lines per tick (ours)
local FXNET_LOG = 1 -- s between the size lines (ours)
util.AddNetworkString("kh2sora_boss_ev")
util.AddNetworkString("kh2sora_boss_fx")
local evq, evDrop = {}, 0
local fxq = setmetatable({}, { __mode = "k" }) -- boss entity -> records not sent yet
local fxStat = { msgs = 0, recs = 0, bits = 0, skip = 0 }
local fxWriter
-- what runs of each, for who gets the entity later and asks (core/bossfxnet.lua)
util.AddNetworkString("kh2sora_boss_fxask")
util.AddNetworkString("kh2sora_boss_fxnow")
local ASKED = 0.5 -- s between two looks whether those who asked are near enough (ours)
local fxRuns, fxAsks = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" }) -- entity -> its list ; -> { at = the next look, by = { [ply] = true } }
net.Receive("kh2sora_boss_fxask", function(_, p)
	local e = Entity(net.ReadUInt(16))
	if not (IsValid(p) and IsValid(e) and (e.kh2sora_boss or e.kh2sora_ally)) then return end
	fxAsks[e] = fxAsks[e] or { at = 0, by = {} }
	fxAsks[e].by[p] = true
end)
local function fxSend(name, ent, recs, to)
	fxWriter = fxWriter or { UInt = net.WriteUInt, Float = net.WriteFloat, Bool = net.WriteBool }
	local from = 1
	while from do
		local bits
		net.Start(name)
		from, bits = M.BossFxNet.write(fxWriter, ent:EntIndex(), recs, from)
		if to then NetEnd.to(to) else NetEnd.all() end
		fxStat.msgs, fxStat.bits = fxStat.msgs + 1, fxStat.bits + math.ceil(bits / 8) * 8
	end
	fxStat.recs = fxStat.recs + #recs
end
local function answerFx(ent) -- after what is new was sent: so he misses nothing that ends from here on
	local A, t = fxAsks[ent], CurTime()
	if not A or t < A.at then return end
	A.at = t + ASKED
	local to, far = {}, false
	if ent.kh2sora_mob then -- (who is far away hears nothing of it, so not its end either: he waits)
		for _, p in ipairs(KH2Sora.MobHears(ent)) do if A.by[p] then to[#to + 1] = p; A.by[p] = nil end end
		for p in pairs(A.by) do if IsValid(p) then far = true else A.by[p] = nil end end
	else
		for p in pairs(A.by) do if IsValid(p) then to[#to + 1] = p end end
	end
	if not far then fxAsks[ent] = nil end
	local recs = to[1] and fxRuns[ent] and M.BossFxNet.running(fxRuns[ent], t)
	if recs then fxSend("kh2sora_boss_fxnow", ent, recs, to) end
end
local function queueFx(ent, run, evs, t, fx0, o) -- fx0, o: another object's than his (sv_bossally.lua)
	local q = fxq[ent] or {}
	fxq[ent] = q
	local function entOf(h) -- an engine handle (a fighter's or his own), or the struck entity itself -> entity index
		if type(h) ~= "number" then return IsValid(h) and h:EntIndex() or 0 end
		local other = run.ent_of and run.ent_of(h) -- (one of several bodies: sv_bosskin.lua)
		if other then return other:EntIndex() end
		if h == run.boss.handle then return fx0 == nil and ent:EntIndex() or fight and IsValid(fight.ent) and fight.ent:EntIndex() or 0 end
		local id = M.BossFight.id_of(run.fight, h)
		local p = id and Player(id)
		return IsValid(p) and p:EntIndex() or 0
	end
	for _, e in ipairs(evs) do
		local r, bad = M.BossFxNet.record(e, t, fx0 or run.boss.fx0 or M.BossObj.FX0, entOf)
		if r then
			q[#q + 1] = r
			if r.handle > 0 and e.handle or fxRuns[ent] then
				fxRuns[ent] = fxRuns[ent] or {}
				M.BossFxNet.keep(fxRuns[ent], r, e, o or run.boss)
			end
		elseif bad then fxStat.skip = fxStat.skip + 1 end
	end
end
local function flushFx(ent)
	local q = fxq[ent]
	local to = q and #q > 0 and ent.kh2sora_mob and KH2Sora.MobHears(ent) or nil -- (an ordinary enemy's: only to who is near)
	if to and not to[1] then fxq[ent], q = nil, nil end
	if q and #q > 0 then
		fxq[ent] = nil
		fxSend("kh2sora_boss_fx", ent, q, to)
	end
	answerFx(ent)
	local t = CurTime()
	fxStat.at = fxStat.at or t
	if t - fxStat.at < FXNET_LOG then return end
	if debug() then
		if fxStat.msgs > 0 then L("fx net msgs=%d recs=%d bytes=%d", fxStat.msgs, fxStat.recs, fxStat.bits / 8) end
		if fxStat.skip > 0 then L("fx net skip=%d", fxStat.skip) end
	end
	fxStat.at, fxStat.msgs, fxStat.recs, fxStat.bits, fxStat.skip = t, 0, 0, 0, 0
end
-- t = the server time of the KH2 frame that made these events
local function sendEvents(ent, run, evs, t, fx0, o)
	if not evs or #evs == 0 then return end
	queueFx(ent, run, evs, t, fx0, o)
	if not debug() then return end
	for _, e in ipairs(evs) do
		local line = e[1] ~= "cmd_over" and M.World.line(e) or nil -- (a command is said again in every frame: offers has its line)
		if line then
			coreLog(line)
			if #evq < EV_MAX then evq[#evq + 1] = line else evDrop = evDrop + 1 end
		end
	end
end
local function flushEvents(ent)
	flushFx(ent)
	if #evq == 0 then return end
	net.Start("kh2sora_boss_ev")
	net.WriteUInt(#evq, 8)
	for _, l in ipairs(evq) do net.WriteString(l) end
	NetEnd.all()
	if evDrop > 0 then L("ev dropped %d (more than %d in a tick)", evDrop, EV_MAX) end
	evq, evDrop = {}, 0
end

-- ------------------------------------------------------------------ the end of a fight
-- plan 3 Task 6, finish A (spec rule 10; core/bossfinish.lua, D-BOSS-23): when he is beaten his entity stays for KH2's
-- finish scene (577 GFR), not solid and out of the fight. His object goes on at the scene's game speed: frozen, normal,
-- a tenth (fix round 1: the act "dead" the engine started at HP 0 runs, Roxas' motion 131 / 132, voice, motion
-- speed 0.05); its motion records draw him. Only his object: the server's speed is never touched (no
-- game.SetTimeScale). Net "kh2sora_boss_finish" (broadcast: his body is the world's) = UInt(16) his entity index,
-- Float the scene's start (server time), UInt(8) n, n x UInt(32) the fighters still in at the finish: their clients show the flash, the finish sound and the
-- blur (cl_boss.lua), and keep his song to the end of the scene (cl_music.lua). The ring opens at once (a new fight may
-- start while the body finishes). His events in the scene (the voice) go to every client as in the fight, stamped with the
-- scene's own frame (fin.t0 + g / 60; plan 5 Task 4).
-- Logs: "BOSS finish by=<id> fighters=<ids> slot=<n> frame=<f> act=<name>", "BOSS finish end".
util.AddNetworkString("kh2sora_boss_finish")
local FIN_MAX = 255 -- fighters in the message (UInt 8; kh2sora_boss_max is at most 8)
local finishing = setmetatable({}, { __mode = "k" }) -- entity -> core/bossfinish.lua's fin (a removed one drops out)
-- one KH2 frame's place for the clients: p = { x, y, z, yaw } (GMod), was = the frame before's | nil; send, hist = core/bossclock.lua's.
-- -> warped, snapped, his entry in hist
local WARP_U = 128 -- u in one KH2 frame (fix round 2: not per tick): a move longer is a warp. Ours: live, his fastest slides
-- move 65-84 u a tick (v up to 5558 u/s); his real jumps were 192, 274, 292 u (fix round 1)
local function sendPlace(ent, send, hist, t, p, was, cut) -- (p[5], p[6], cut: a weapon of his, sv_bossally.lua)
	local d, warped, snapped = 0, false, false
	if was then
		d = math.sqrt((was[1] - p[1]) ^ 2 + (was[2] - p[2]) ^ 2 + (was[3] - p[3]) ^ 2)
		warped, snapped = d > WARP_U, M.BossDraw.yaw_snap(was[4], p[4])
	end
	warped, snapped = warped or cut or false, snapped or cut or false
	if not send.off and M.BossClock.due(send, warped or snapped) then -- (a boss: always; send.off: sv_mob.lua)
		local n, i = M.BossClock.put(send, t)
		if ent.SetPN then
			ent["SetPP" .. i](ent, Vector(p[1], p[2], p[3]))
			ent["SetPA" .. i](ent, M.BossClock.pack(p[4], warped, snapped, p[6], p[5]))
			if send.told ~= send.t0 then send.told = send.t0; ent:SetPT(send.t0) end
			local ps = M.BossClock.pstep(send)
			if ps and send.ps ~= ps then send.ps = ps; ent:SetPStep(ps) end
			ent:SetPN(n)
		end
	end
	if debug() then
		if warped and not cut then KH2Sora.Log("ACTOR warp ent=%d t=%.3f d=%d", ent:EntIndex(), t, math.floor(d + 0.5)) end
		if snapped and not cut then L("yaw t=%.3f from=%.1f to=%.1f", t, was[4], p[4]) end
	end
	return warped, snapped, M.BossClock.add(hist, t, p[1], p[2], p[3], p[4], warped, snapped, p[6], p[5])
end
-- D-BOSS-71: the fighters still in are in the scene with him (NW2Float "kh2sora_finish" = its start: sh_move.lua steps them on its time without
-- their control, cl_boss.lua shows its cameras and white). They are free at its end, or at once: dead, gone, a new life, his body removed (map
-- cleanup, remover), the switch, a new fight they are in; and by the time alone (core/bossfinish.lua held). Nothing hurts them until then (ours:
-- KH2's world stands with them), and their weapon stays
-- his max health of this fight stays through the scene, his HP ring too (KH2's world changes under the full white): hpLater = who keeps it, until
-- the scene ends for him, or for a beaten one until GMod's death (D-BOSS-80); a new life, leaving or a new fight gives it back as well
local hpBack -- (below)
local hpLater = setmetatable({}, { __mode = "k" }) -- player -> { f, id }
local function hpFree(p, f) -- f: only this fight's
	local l = hpLater[p]
	if not l or f and l.f ~= f then return end
	hpLater[p] = nil
	local ok, err = pcall(hpBack, l.f, l.id)
	if not ok then L("ERROR sorahp: %s", tostring(err)) end
end
local inScene = setmetatable({}, { __mode = "k" }) -- player -> the scene (finishing's) he is in. Never told by its time: an NW2Float comes back in 32 bits, not the number it was
local function sceneFree(p)
	inScene[p] = nil
	if IsValid(p) and p:GetNW2Float("kh2sora_finish", 0) ~= 0 then p:SetNW2Float("kh2sora_finish", 0) end
	hpFree(p)
end
local allies -- () -> sv_bossally.lua's parts (below)
local function alliesGone(f)
	local ok, err = pcall(function() allies().gone(f) end)
	f.ally = nil
	if not ok then L("ERROR ally: %s", tostring(err)) end
end
-- his weapons that fought for a player hang on in the scene, as all of KH2's world does (D-BOSS-55), while that player is in it
local function alliesScene(fin, g)
	local f = fin.f
	if not f.ally then return end
	local ok, on = pcall(function()
		local p = allies().owner(f)
		return p ~= nil and inScene[p] == fin and allies().scene(f, g, fin.t0 + g / M.Clock.GFR_PER_SECOND, M.BossFinish)
	end)
	if not ok then L("ERROR ally: %s", tostring(on)) end
	if not (ok and on) then alliesGone(f) end
end
local function sceneOver(ent)
	local fin = finishing[ent]
	finishing[ent] = nil
	if fin and fin.f and fin.f.ally then alliesGone(fin.f) end
	for p in pairs(fin and fin.players or {}) do
		if inScene[p] == fin then sceneFree(p) else hpFree(p, fin.f) end -- (else: down in a later fight or in a newer boss's scene already)
	end
end
hook.Add("PlayerDeath", "kh2sora_boss_finish", sceneFree)
hook.Add("PlayerSilentDeath", "kh2sora_boss_finish", sceneFree)
hook.Add("PlayerSpawn", "kh2sora_boss_finish", sceneFree)
hook.Add("PlayerDisconnected", "kh2sora_boss_finish", sceneFree)
hook.Add("EntityTakeDamage", "kh2sora_boss_finish", function(e)
	if e.IsPlayer and e:IsPlayer() and KH2Sora.IsSora(e) and KH2Sora.BossScene and KH2Sora.BossScene(e) then return true end
end)
hook.Add("PlayerSwitchWeapon", "kh2sora_boss_finish", function(p)
	if KH2Sora.IsSora(p) and KH2Sora.BossScene and KH2Sora.BossScene(p) then return true end
end)
local function placeOf(ring, b)
	local x, y, z = M.Ring.to_gmod(ring, b.pos.x, b.pos.y, b.pos.z)
	return { x, y, z, M.BossRun.gmod_yaw(M.BossObj.facing(b)) }
end
-- his script's fades (sysobj_fadeout / _fadein: Axel in the wall of fire). t = the KH2 frame's server time: his object has taken the first step in it already.
-- slow = how fast his frames run (leave.slow) | nil
local function sendFade(ent, b, t, slow)
	local f = b.faded
	if not f or f == ent.kh2sora_faded or not ent.SetFade then return end
	ent.kh2sora_faded = f
	ent:SetFadeT(t - f.t / M.Clock.GFR_PER_SECOND / (slow or 1))
	ent:SetFade(M.BossDraw.fade_code(f.to, f.frames / (slow or 1)))
	if debug() then L("fade to=%d frames=%g t=%.3f", f.to, f.frames, t) end
end
-- beaten: his end scene shows him, whatever he was at (ours: nobody can hit him in the wall). When he has won his script goes on and brings him out itself
local function unfade(ent, b, t)
	if b.faded and b.faded.to <= 0 and not b.left then
		M.BossObj.fade(b, 1, 10)
		sendFade(ent, b, t)
	end
end
local function setRec(ent, r)
	if r and ent.SetMSlot then
		ent:SetMSlot(r.slot); ent:SetMSet(r.set); ent:SetMStart(r.start); ent:SetMF0(r.f0); ent:SetMSpeed(r.speed)
		if ent.SetMBlend then ent:SetMBlend(math.ceil(r.blend or 0)) end -- plan 4 Task 3 (D-BOSS-17)
		if ent.SetMHide then ent:SetMHide(r.hide or 0) end -- D-BOSS-56
	end
end
local openingPlaces, introTell -- (below)
-- D-BOSS-604: KH2's arrival before the fight and farewell after it (sv_bossending.lua)
local endingParts
local function ending()
	endingParts = endingParts or include("kh2sora/sv_bossending.lua")(M, { places = function(...) return openingPlaces(...) end, sendPlace = sendPlace, setRec = setRec,
		sendEvents = sendEvents, flushEvents = flushEvents, log = L,
		tell = function(f) for id, p in pairs(f.ply) do if IsValid(p) and p:GetNW2Float("kh2sora_introt", 0) ~= 0 then introTell(f, id, p) end end end })
	return endingParts
end
local function finishBody(f)
	local ent, run = f.ent, f.run
	if not (IsValid(ent) and run and M and M.BossFinish) then return false end
	-- the scene begins on the KH2 frame he was beaten in (f.stamp), so it goes on from the fight's frames, one ahead as they are
	local t0 = f.stamp or CurTime()
	local fin = M.BossFinish.start(run, t0, M) -- Task 7 1c: our BossObj / BossRun (no second include)
	local ids = M.BossFinish.who(run.fight)
	finishing[ent] = fin
	fin.players, fin.f = {}, f
	for _, id in ipairs(ids) do
		local p = f.ply[id]
		if IsValid(p) then fin.players[p] = true; inScene[p] = fin; p:SetNW2Float("kh2sora_finish", t0) end
	end
	fin.ring, fin.send, fin.hist, fin.was = f.ring, f.send, f.hist, f.frame
	if not f.hist[1] or f.hist[#f.hist].t < t0 - 1e-4 then -- (beaten between two thinks: that frame did not run any more)
		local p = placeOf(f.ring, run.boss)
		sendPlace(ent, fin.send, fin.hist, t0, p, fin.was)
		fin.was = p
	end
	unfade(ent, run.boss, fin.t0)
	-- plan 5 Task 4 fix 1: what the kill made (the act "dead"'s first slice, g 0) carries the finish's start; the fight's
	-- last frames are in the queue before it with their own times
	sendEvents(ent, run, M.BossObj.drain(run.boss), fin.t0)
	ent.kh2sora_done = true
	if ent.SetNotSolid then ent:SetNotSolid(true) end
	if ent.SetBodyBits then ent:SetBodyBits(Actor.NOLOCK + Actor.NOAUTO) end -- (the auto target's KH2 rule: obj+0x9B8 bit 2
	-- at HP 0, EXE; that the lock ends then too is ours. His body goes on pushing: EXE does not ask his HP, and the
	-- finisher's own step would end behind him, D-BOSS-75)
	setRec(ent, fin.recs[#fin.recs])
	alliesScene(fin, 0)
	net.Start("kh2sora_boss_finish")
	net.WriteUInt(ent:EntIndex(), 16)
	net.WriteFloat(fin.t0)
	local n = math.min(#ids, FIN_MAX)
	net.WriteUInt(n, 8)
	for i = 1, n do net.WriteUInt(ids[i], 32) end
	NetEnd.all()
	local m = run.boss.motion
	L("finish by=%s fighters=%s slot=%s frame=%.1f act=%s", tostring(run.fight.finisher), table.concat(ids, ","),
		tostring(m and m.slot or "-"), m and m.t or 0, tostring(run.boss.act or "-"))
	return true
end
function KH2Sora.BossFarewellDue(p) -- (sv_townarena.lua: the way home waits for it)
	local fin = inScene[p]
	return fin ~= nil and fin.f ~= nil and ending().due(fin)
end
local FAREWELL_AT = 550 -- GFR (ours): the finish scene is all white from 547 on (core/bossfinish.lua WHITE): under it they go to their marks
-- the finishing bodies, each tick (from their entity's Think): his object up to now, the last record, then the body goes
local function finishTick(ent)
	local fin = finishing[ent]
	if not fin then return false end
	-- one KH2 frame ahead of the server's time, as think's stamps are: a client draws as near as one tick behind (core/bossclock.lua)
	local ONE = 1 / M.Clock.GFR_PER_SECOND
	local recs, done = M.BossFinish.advance(fin, CurTime() + ONE, function(g) -- each scene frame's events with its own time
		local t = fin.t0 + g / M.Clock.GFR_PER_SECOND
		sendEvents(ent, fin.run, M.BossObj.drain(fin.run.boss), t)
		-- anim fix: his place too, wherever his object goes in the scene. Roxas beaten in the air stays up there: his act "dead"
		-- puts him in the fly action (his script's own doing); a boss without that falls
		if fin.ring then
			local p = placeOf(fin.ring, fin.run.boss)
			sendPlace(ent, fin.send, fin.hist, t, p, fin.was)
			fin.was = p
		end
		alliesScene(fin, g)
	end)
	setRec(ent, recs[#recs])
	if fin.was then ent:SetPos(Vector(fin.was[1], fin.was[2], fin.was[3])) end
	flushEvents(ent)
	if fin.g >= FAREWELL_AT and not fin.f.def.leave then fin.farewell = false
	elseif fin.g >= FAREWELL_AT then ending().ready(ent, fin, function(p) return inScene[p] == fin end) end
	if done and CurTime() - FrameTime() >= fin.t0 + M.BossFinish.END * ONE - 1e-6 then -- (its last frame is drawn a tick later at the soonest)
		sceneOver(ent)
		L("finish end")
		if not (fin.farewell and ending().leave(ent)) then ent:Remove() end
	end
	return true
end
local ally -- sv_bossally.lua's parts (D-BOSS-55) | nil until a fight with them
function allies()
	ally = ally or include("kh2sora/sv_bossally.lua")(M, { sendPlace = sendPlace, setRec = setRec, queueFx = queueFx, flushFx = flushFx })
	return ally
end
local leave = {} -- (he won: below)
-- his other bodies (sv_bosskin.lua) | nil until a boss with some. f.kin: this fight has them
local kinParts
local bodyFrame, bodyTick, hpVars, controls -- (below)
local function kin()
	kinParts = kinParts or include("kh2sora/sv_bosskin.lua")(M, { sendFade = sendFade, sendEvents = sendEvents, flushEvents = flushEvents, placeOf = placeOf, log = L,
		bodyFrame = function(...) bodyFrame(...) end, bodyTick = function(...) bodyTick(...) end, slowFrame = function(...) leave.step(...) end, hpVars = function(...) hpVars(...) end })
	return kinParts
end
-- which body of the fight's ent is -> f (the one who leads) or its record, its run (core/bosskin.lua's view) | nil: none of them, or not there now
local function bodyOf(ent)
	if not fight then return nil end
	if ent == fight.ent then return fight, fight.run end
	if fight.kin then return kin().body(fight, ent) end
end
-- a hook of the boss's own file (header). An error in one ends the fight as any other
local function own(f, name, ...)
	local fn = f.own and f.own[name]
	if fn then return fn(f, ...) end
end
-- D-BOSS-372: the script has taken the controls (func_obj_control_off(0)): every fighter still in; one who is out, or all at the end: his own again
function controls(f, over)
	local had = f.nocontrol
	if not (had or f.uncontrolled) then return end
	had = had or {}
	f.nocontrol = had
	local one = not over and f.run.control_of and f.run.control_of(f.run) or nil -- (run.control_of, sv_xigbar_scope.lua: a boss whose script means one fighter; 0 = nobody)
	for id, p in pairs(f.ply) do
		local want = not over and f.uncontrolled == true and (one == nil or one == id) and M.BossFight.is_in(f.run.fight, id) == true
		if (had[id] or false) ~= want then
			had[id] = want
			if IsValid(p) then p:SetNW2Bool("kh2sora_nocontrol", want) end
		end
	end
end
-- what every body's events of a KH2 frame are for him: evs = { { h, evs } .. }
local function ownEvents(f, all, t)
	if f.own and f.own.event then for _, l in ipairs(all) do for _, e in ipairs(l.evs) do f.own.event(f, e, t, l.h) end end end
	for _, l in ipairs(all) do
		for _, e in ipairs(l.evs) do
			local k = e[1]
			if k == "gauge" then f.gauge = { e[2], e[3] }
			elseif k == "obj_control" then if e[2] == 0 then f.uncontrolled = e[3] == false or nil end -- (kind 1, the friends: none here)
			elseif k == "camera_warp" then
				local p = f.ply[M.BossFight.id_of(f.run.fight, e[2])]
				if IsValid(p) then p:SetNW2Float("kh2sora_camwarp", t) end
			elseif k == "camera_shake" and debug() then L("camera_shake for=%s frames=%s: KH2's PC picture has none", tostring(e[9]), tostring(e[2])) end -- (D-BOSS-371)
		end
	end
	controls(f)
end
local function flat(all)
	if not all[2] then return all[1] and all[1].evs or {} end
	local out = {}
	for _, l in ipairs(all) do for _, e in ipairs(l.evs) do out[#out + 1] = e end end
	return out
end
local orbParts, seenAt -- sv_bossorb.lua's parts | nil until an orb is in the air; (below)
local function orbs(f)
	if not orbParts and f.run and f.run.orbs.n > 0 then
		orbParts = include("kh2sora/sv_bossorb.lua")(M, { seenAt = function(p, tick) return seenAt(p, tick) end, fight = function() return fight end, log = L, debug = debug })
	end
	return orbParts
end
-- D-BOSS-47, he won: the fight is over for everybody (slot free, ring open, no lock-on, no bar, no hits either way), he stays until KH2's game
-- over screen would come (BossRun.leave, GAMEOVER) or one of his fighters is back (and none is still down, D-BOSS-83), whichever is first. A new boss, the switch, a cleanup: at once.
-- D-BOSS-83: the last fighter is down (sv_soradown.lua: KH2's game over event, the whole game at 0.1 from 8 GFR on, core/soradown.lua): he too,
-- his act, motion, way and (NetworkVar Slow on him, the start: cl_bossfx.lua) effects. His frames run whole, each one ahead of the time
-- it is complete at; his places in between are drawn on the line between two of them.
-- Logs: "BOSS leave slot=<n> act=<name>", "BOSS leave end why=<time|respawn|spawn|off|error>"
leave.on = setmetatable({}, { __mode = "k" }) -- entity -> { f, t0, g }
-- a fighter of his who is still down (sv_soradown.lua) -> his id | nil: the boss stays for him, he dies by him
function leave.down(f)
	for id, p in pairs(f.ply) do if IsValid(p) and KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0 then return id end end
end
function leave.start(f)
	local ent, run = f.ent, f.run
	local lies = leave.down(f)
	if not (IsValid(ent) and run) or not lies and (f.lastout ~= "dead" or f.back) then return false end
	if lies and f.lastout ~= "dead" then f.lastid = lies end
	local p = f.ply[f.lastid]
	local x, y, z
	if IsValid(p) then local q = p:GetPos(); x, y, z = M.Ring.from_gmod(f.ring, q.x, q.y, q.z) end
	M.BossRun.leave(run, f.lastid, x, y, z)
	local s = { f = f, t0 = f.stamp or CurTime(), g = 0, n = 0, slow = f.lastout == "dead" and f.downid == f.lastid }
	leave.on[ent] = s
	if s.slow then ent:SetSlow(s.t0) end
	ent.kh2sora_done = true
	if ent.SetNotSolid then ent:SetNotSolid(true) end
	if ent.SetBodyBits then ent:SetBodyBits(Actor.NOLOCK + Actor.NOAUTO + Actor.NOBODY) end
	setRec(ent, f.drawrec)
	flushEvents(ent)
	if f.kin then kin().each(f, function(b) b.ent.kh2sora_done = true; b.ent:SetNotSolid(true); setRec(b.ent, b.drawrec) end) end
	L("leave slot=%d act=%s", run.boss.motion.slot, tostring(run.boss.act or "-"))
	return true
end
function leave.stop(ent, why)
	local s = leave.on[ent]
	leave.on[ent] = nil
	if s and s.f.kin then pcall(kin().over, s.f, CurTime()) end
	if not IsValid(ent) then return end
	pcall(flushEvents, ent)
	ent:Remove()
	L("leave end why=%s", why)
end
-- a body's new KH2 frame at server time at, its frames running k times as fast (b = f, or another body's record)
function leave.step(f, b, run, at, k)
	b.s0 = b.s1 or b.frame
	sendFade(b.ent, run.boss, at, k)
	b.s1 = placeOf(f.ring, run.boss)
	local st = M.BossDraw.now(run.boss)
	if st then st.speed = st.speed * k end
	b.drawrec = M.BossDraw.anchor(run.boss.def, b.drawrec, st, at) or b.drawrec
end
function leave.way(b, t, k) -- its place in between
	if not b.s1 then return end
	local a, c = b.s0 or b.s1, b.s1
	local p = c
	if k < 1 then
		local far = (a[1] - c[1]) ^ 2 + (a[2] - c[2]) ^ 2 + (a[3] - c[3]) ^ 2 > WARP_U * WARP_U -- a warp, a snap: at the frame's end
		local turn = M.BossDraw.yaw_snap(a[4], c[4]) and 0 or ((c[4] - a[4] + 180) % 360 - 180) * k
		k = far and 0 or k
		p = { a[1] + (c[1] - a[1]) * k, a[2] + (c[2] - a[2]) * k, a[3] + (c[3] - a[3]) * k, a[4] + turn }
	end
	sendPlace(b.ent, b.send, b.hist, t, p, b.frame)
	b.frame = p
end
-- one KH2 frame of him, and of his other bodies; slow = how fast, nil: as always. t = its server time
function leave.frame(s, t, slow)
	local f, run, was = s.f, s.f.run, s.f.ent
	local evs = M.BossRun.frame(run)
	local all = f.kin and kin().frame(f, evs, t, slow) or { { h = run.boss.handle, evs = evs or {} } }
	if f.ent ~= was then leave.on[was], leave.on[f.ent] = nil, s; f.ent.kh2sora_done = true end -- (another one leads)
	sendEvents(f.ent, run, evs, t)
	ownEvents(f, all, t)
	if slow then leave.step(f, f, run, t, slow)
	else
		sendFade(f.ent, run.boss, t)
		local p = placeOf(f.ring, run.boss)
		sendPlace(f.ent, f.send, f.hist, t, p, f.frame)
		f.frame = p
		f.drawrec = M.BossDraw.anchor(run.boss.def, f.drawrec, M.BossDraw.now(run.boss), t) or f.drawrec
	end
	own(f, "frame", t)
	M.BossRun.end_frame(run)
end
function leave.slow(s, t, ONE) -- one GFR of real time
	local D = M.SoraDown
	if D.frames(s.g) > s.n then
		s.n = s.n + 1
		leave.frame(s, s.t0 + D.at(s.n) * ONE, D.scale(s.n))
	end
	leave.way(s.f, t, D.part(s.g))
	if s.f.kin then kin().each(s.f, function(b) leave.way(b, t, D.part(s.g)) end) end
end
function leave.tick(ent)
	local s = leave.on[ent]
	local f, run, ONE = s.f, s.f.run, 1 / M.Clock.GFR_PER_SECOND
	M.BossRun.begin_tick(run)
	local to = math.min(M.BossRun.GAMEOVER, math.floor((CurTime() + ONE - s.t0) / ONE + 1e-6)) -- (one frame ahead, as finishTick)
	while s.g < to do
		s.g = s.g + 1
		local t = s.t0 + s.g * ONE
		if s.slow then leave.slow(s, t, ONE) else leave.frame(s, t) end
	end
	ent = f.ent
	if f.kin then kin().tick(f) end
	own(f, "tick")
	setRec(ent, f.drawrec)
	if f.frame then ent:SetPos(Vector(f.frame[1], f.frame[2], f.frame[3])); ent:SetAngles(Angle(0, f.frame[4], 0)) end
	flushEvents(ent)
	if s.g >= M.BossRun.GAMEOVER and CurTime() - FrameTime() >= s.t0 + s.g * ONE - 1e-6 then leave.stop(ent, "time") end
end
function leave.clear(why, name) for e, s in pairs(leave.on) do if not name or s.f.name == name then leave.stop(e, why) end end end -- (name: that boss only)
hook.Add("PlayerSpawn", "kh2sora_boss_leave", function(p)
	local id = p:UserID()
	for e, s in pairs(leave.on) do if s.f.ply[id] == p and not leave.down(s.f) then leave.stop(e, "respawn") end end
	if fight and fight.run and fight.ply[id] == p and M.BossFight.state(fight.run.fight) == "lost" then fight.back = true end -- (between his fall and the next think)
end)

local function finishClear(name) -- (name: that boss's scene only)
	for e, fin in pairs(finishing) do
		if not name or fin.f and fin.f.name == name then
			sceneOver(e)
			if IsValid(e) then e:Remove() end
		end
	end
	if endingParts then endingParts.clear(name) end
end

-- boss fix wave A1 (D-BOSS-13; core/bosshp.lua): every fighter's max health = the Sora level's KH2 HP made into GMod HP
-- as Sora's own (x kh2sora_hp_scale x kh2sora_hp_max / 100) at the fight's start; put back on every way out (outOne,
-- finish). A fighter held here has ply.kh2sora_bosshp set (sv_combat.lua / sh_player_class.lua leave his max alone).
local function hpAdapter(p)
	if not IsValid(p) then return nil end
	return { max = function() return p:GetMaxHealth() end, hp = function() return p:Health() end,
		set = function(m, h) p:SetMaxHealth(m); p:SetHealth(h) end }
end
local function hpMax() return cvHpMax and cvHpMax:GetFloat() or 100 end
local function hpScale() return cvScale and cvScale:GetFloat() or 1 end
local function soraMaxNow() return M.BossHp.target(M.Params.soraHp.value, hpMax(), hpScale()) end
local function hasSoraHp(p) return IsValid(p) and p.kh2sora_hp and true or false end
local function hpApply(f, ids, st)
	f.hp = M.BossHp.new()
	local max = M.BossHp.target(st.hp, hpMax(), hpScale())
	f.maxHp, f.maxKh2 = max, st.hp * hpMax() / 100 -- (burn)
	for _, id in ipairs(ids) do
		local p = f.ply[id]
		if IsValid(p) and not p.kh2sora_hp and KH2Sora.KeepPlainMax then KH2Sora.KeepPlainMax(p) end -- (Sora's health may be switched on in the fight)
		if M.BossHp.apply(f.hp, id, hpAdapter(p), max, hasSoraHp(p)) then p.kh2sora_bosshp = true end
	end
	return max
end
function hpBack(f, id)
	if not f.hp then return end
	local p = f.ply[id]
	local back = M.BossHp.restore(f.hp, id, hpAdapter(p), hasSoraHp(p), soraMaxNow(), IsValid(p) and p.kh2sora_plainmax or nil)
	if IsValid(p) then p.kh2sora_bosshp = nil end
	if back and debug() then L("sorahp back %d max=%d", id, back) end
end
local function hpBackAll(f)
	if not f.hp then return end
	for _, id in ipairs(M.BossHp.ids(f.hp)) do
		local l = f.ply[id] and hpLater[f.ply[id]]
		if not (l and l.f == f) then hpBack(f, id) end
	end
end

-- Data Axel plan Task 10: his burning floor (core/bossfloor.lua says when it burns and what it takes; run.floor_on / floor_due). The health is set, no damage
-- is dealt: KH2's obj_add_hp (EXE) is no hit either, so nothing of a hit happens: no flinch, sound or spark, no Guard, armour, Damage
-- Control or Second Chance, no Drive (D-BOSS-130). His client hears by NetworkVar Burnt how much of a loss was the floor's (cl_hud.lua). MP Rage does ask it, for each KH2 HP by itself and rounded down. Who may not be hurt by GMod's own rules (god mode,
-- sbox_godmode, another addon's PlayerShouldTakeDamage) loses nothing (D-BOSS-131). NetworkVar FloorT0 on him: since when it burns
-- Log: "BOSS floor on" / "BOSS floor off"
local function floorLit(f, on, t)
	if (f.floor or false) == on then return end
	f.floor = on
	if IsValid(f.ent) and f.ent.SetFloorT0 then f.ent:SetFloorT0(on and t or 0) end
	L("floor %s", on and "on" or "off")
end
local function mayBurn(f, p)
	if p:HasGodMode() then return false end
	local ok, may = pcall(hook.Run, "PlayerShouldTakeDamage", p, f.ent)
	if not ok and not f.mayErr then -- another addon's error: not the end of this fight
		f.mayErr = true
		L("floor: a PlayerShouldTakeDamage hook failed, so he may be hurt: %s", tostring(may))
	end
	return not ok or may ~= false
end
-- his max HP in KH2's numbers: his health is a whole number, the level's HP x the scale may not be
local function kh2Max(f, p)
	local max = p:GetMaxHealth()
	return max == f.maxHp and f.maxKh2 or max / hpScale()
end
local function lower(p, to) -- a loss that is no hit; his own client hears that (cl_hud.lua)
	local hp = p:Health()
	p:SetHealth(to)
	if p.SetBurnt then p:SetBurnt(Vector((p:GetBurnt().x + hp - to) % 4096, 0, 0)) end
end
-- What his script takes from a fighter himself (Sephiroth's Heartless Angel; core/bdxcall/obj.lua obj_add_hp "hp", core/bdxcall/seph.lua "mpdrive"): a loss like the floor's, no hit, never his last
-- KH2 HP; then no MP, and MP Charge from its beginning. After this frame's hits: its own strike comes first (EXE order of his script's calls). Log: "BOSS angel <id> hp=<health>"
local function kh2Hp(f, p) -- as his script reads it
	local hp = p:Health()
	if hp <= M.BossFloor.one(hpScale()) then return math.min(hp, 1) end
	return math.ceil(hp / p:GetMaxHealth() * kh2Max(f, p) - 1e-6)
end
local function fated(f, evs)
	for _, e in ipairs(evs or {}) do
		local id = e[1] == "hp" and M.BossFight.id_of(f.run.fight, e[2]) or e[1] == "mpdrive" and e[2] or nil
		local p = id and M.BossFight.is_in(f.run.fight, id) and f.ply[id] or nil
		if IsValid(p) and p:Alive() and mayBurn(f, p) and not (KH2Sora.TownPassing and KH2Sora.TownPassing(p)) then
			if e[1] == "hp" and e[3] < 0 then
				local one = M.BossFloor.one(hpScale())
				local to = kh2Hp(f, p) + e[3] <= 1 and one or M.BossFloor.take(p:Health(), -e[3], hpScale(), 0)
				if to < p:Health() then lower(p, to) end
				L("angel %d hp=%d", id, p:Health())
			elseif e[1] == "mpdrive" and KH2Sora.MPOf and KH2Sora.MPOf(p) then
				KH2Sora.MPFill(p, "boss") -- (it ends a charge that runs: KH2 sets the whole time anew, EXE)
				KH2Sora.MPSpend(p, KH2Sora.MPOf(p).max + 1, "boss")
			end
		end
	end
end
local function burn(f, id, n)
	local p = f.ply[id]
	if not (IsValid(p) and p:Alive() and mayBurn(f, p)) or KH2Sora.TownPassing and KH2Sora.TownPassing(p) then return end -- (TownPassing: he is leaving)
	f.burnt = f.burnt or {} -- id -> what he has lost beyond his whole health
	local hp = p:Health()
	local to, rest, lost = M.BossFloor.take(hp, n, hpScale(), f.burnt[id])
	f.burnt[id] = rest
	if to ~= hp then lower(p, to) end
	local copies = lost > 0 and KH2Sora.AbilSet and KH2Sora.AbilSet(p).mprage or 0
	if copies > 0 and KH2Sora.MPGain then KH2Sora.MPGain(p, M.MpAbil.rage(lost / hpScale(), kh2Max(f, p), copies)) end
end
local function floorFrame(f, t) -- after each KH2 frame of his, t = its server time
	floorLit(f, f.run.floor_on, t)
	for id, n in pairs(f.run.floor_due or {}) do burn(f, id, n) end
end

-- The pull of his pillars (BossRun.pull_due, core/pull.lua): NetworkVars PullT0, PullPos on him, set once before it begins, so that every player's own machine and
-- the server begin it with the same command; sh_move.lua does the rest. t = this KH2 frame's server time. Log: "BOSS pull on" / "BOSS pull off"
local PULL_MOVED = 1 -- u: he was pushed since it was told (ours)
local function pullFrame(f, t, ONE)
	local ent, x, z, n = f.ent, nil, nil, nil
	if f.run and t then x, z, n = M.BossRun.pull_due(f.run) end
	if not (IsValid(ent) and ent.SetPullT0) then return end
	if not x then
		if f.pull then f.pull = nil; ent:SetPullT0(0); L("pull off") end
		return
	end
	local at = Vector(M.Ring.to_gmod(f.ring, x, 0, z))
	if not f.pull or n == 0 and at:DistToSqr(f.pull) > PULL_MOVED ^ 2 then ent:SetPullPos(at) end
	if not f.pull then ent:SetPullT0(t + math.max(n, 0) * ONE); L("pull on") end
	f.pull = at
end

-- plan 4 Task 7: the fighter held in his capture motion (core/bossrun.lua BossRun.holds, core/bosscmd.lua hold_sync /
-- hold_clear; spec analysis behaviour.md (b) 3, D-BOSS-21). NW2 vars on that player (every client draws him; his own
-- client and the server stop his movement): String "kh2sora_capseq" = the sequence on Sora's model (BossCmd.hold_seq),
-- Int "kh2sora_caplen" = its length (GFR), Float "kh2sora_capt" = the server time of its frame 0 (CurTime minus the motion's
-- time), Float "kh2sora_capon" = the server time of the KH2 frame it began / he was let go on, Vector "kh2sora_capat", Float "kh2sora_capyaw" = where he
-- stands and looks in it (his live facing is already the free player's while the clients still draw the hold; the clients show all this when they draw the boss there: KH2Sora.BossHold, cl_boss.lua), Int "kh2sora_cap" = the capture slot, 0 = free (written last: the lock's key, sh_move.lua / sh_anim.lua).
-- Released on every exit: the motion's end, out (rule 5), won, lost, left, error, switch off.
-- Log (always: one per capture): "BOSS hold <id> slot=<n> n=<n> seq=<name>" / "BOSS hold <id> free"
-- plan 4 Task 7b (D-BOSS-21): KH2's script places the held player (obj_reset_pos / obj_set_dir / obj_move_to_space on him:
-- the clash at the arena's centre with his own facing, the take-back on the floor under him, 250 cm clear of walls) and
-- attaches the boss to him (core/bossobj.lua BossObj.follow). BossRun.holds .place -> the real player: a hull sweep from
-- where he stands (never through a wall, StartSolid = he stays), onto the floor; his facing (NetworkVar Yaw: the body;
-- fix round 1: no SetEyeAngles, cl_camera's CreateMove owns his eye). Only the held fighter, only when the place changed
-- (overlapping another fighter while held is allowed: no movement runs then). His screen (cl_boss.lua): NW2String
-- "kh2sora_capcam" (the obj_camera_start name aimed at him), NW2Float "kh2sora_capwo" / "kh2sora_capwi" + Int
-- "kh2sora_capwon" / "_capwin" (func_screen_whiteout / whitein: server time, frames). A whiteout reaches the fighters held
-- at the tick's start or end; a whitein those too and any fighter whose whiteout is still open (fix round 1: live, The
-- End's whiteout 14 while held, the release ~20 frames later, the whitein 2 after that). An open whiteout is cleared when
-- he is out, at the fight's end, or WHITE_OPEN_MAX s after it once he is free (ours: never white for ever). Released
-- (every exit): the camera name cleared, he stands out of the boss's body and (fix round 1, ours MP: two overlapping
-- player hulls stick in Source) out of every other fighter still in (BossCmd.free_spot), swept (walls), on the floor.
-- Data Axel plan Task 7b: the script may also make him go and turn (heldStep): a new place each KH2 frame, the same way to the real player; cl_boss.lua
-- BossHold draws the way between two of them while NW2Int "kh2sora_capwalk" is 1, or 2: he flies, faster (from his first step in a hold to its end; a placing alone is a cut).
-- Log (always, one per placement / release; the steps of one who goes only with debug): "BOSS place <id> at=x,y,z yaw=<deg>[ wall]" / "BOSS release <id> at=x,y,z"
local PLACE_LIFT = 18 -- u: the sweep runs this high (a step's height: GMod's default StepSize; ours)
local FLOOR_DOWN = 256 -- u: the floor probe under a placed / released fighter (ours)
local cvPropOv = GetConVar("kh2sora_feature_propoverlap") -- (sh_move.lua hull())
local vz = function(z) return Vector(0, 0, z) end
-- his hull from s to e, as his own mover traces it (sh_move.lua hull()): actors never block it, nor does a loose prop it starts inside
local function hullTrace(f, p, s, e)
	local mins, maxs
	if p.GetHull then mins, maxs = p:GetHull() else mins, maxs = p:OBBMins(), p:OBBMaxs() end
	local plain = KH2Sora.TownPlain(f.ent) -- (Twilight Town's ground does not count for him)
	local ent, skip, props = f.ent, {}, cvPropOv ~= nil and cvPropOv:GetBool()
	local tr
	for _ = 1, 4 do
		tr = util.TraceHull({ start = s, endpos = e, mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, collisiongroup = COLLISION_GROUP_PLAYER_MOVEMENT,
			filter = function(x) return not (x == ent or skip[x] or Actor.is(x) or plain and x.kh2sora_townground) end })
		local x = tr.StartSolid and props and tr.Entity
		if not (x and IsValid(x) and x.GetMoveType and M.MoveMath.prop_kind(x:GetClass(), x:GetMoveType() == MOVETYPE_VPHYSICS, x:IsVehicle()) == "physics") then break end
		skip[x] = true
	end
	return tr
end
-- A held or released fighter from one place to another: up by a step (or what is free over him), across, down onto the floor, all with his whole hull,
-- so that he never ends inside a slope, a curb or a prop and his own mover can go on. far: how much lower than the start the floor may be
-- -> the place, blocked on the way, the floor's trace (nil: none within far)
local function goTo(f, p, from, to, far)
	local up = hullTrace(f, p, from, from + vz(PLACE_LIFT))
	local h = up.StartSolid and PLACE_LIFT or up.Hit and math.max(0, up.HitPos.z - from.z) or PLACE_LIFT -- (in something: perhaps he is free over it)
	local tr = hullTrace(f, p, from + vz(h), to + vz(h))
	if tr.Hit and h > 0 then -- a lower ceiling begins on the way: level, if that takes him farther (as Source's own step)
		local lv = hullTrace(f, p, from, to)
		if not lv.StartSolid and (tr.StartSolid or not lv.Hit or (lv.Fraction or 0) > (tr.Fraction or 0)) then tr, h = lv, 0 end
	end
	if tr.StartSolid then return from, true end
	local at, wall = tr.Hit and tr.HitPos or to + vz(h), tr.Hit and true or false
	local dn = hullTrace(f, p, at, Vector(at.x, at.y, math.min(at.z, from.z, to.z) - far))
	if dn.Hit and not dn.StartSolid then return dn.HitPos, wall, dn end
	return at - vz(h), wall
end
-- the engine would move him itself in a vehicle, in noclip, on a ladder (sh_move.lua engineMoves): over with the hold -> true: he stands elsewhere now
local function standUp(p)
	local out = p.InVehicle and p:InVehicle() or false
	if out then p:ExitVehicle() end
	if p.GetMoveType and p:GetMoveType() ~= MOVETYPE_WALK then p:SetMoveType(MOVETYPE_WALK) end
	return out
end
-- A held player who flies (an ordinary enemy's hold: Rising Sun; core/bossobj.lua held_move): from one place to another through the air, with his whole hull: along whatever is in the
-- way (walls, props, roof, floor), never into the ring of a boss's fight -> the place
local FLY_PLANES = 4 -- (ours, as Source's own mover)
local RING_SKIN = 17 -- u: half his hull and a little (ours)
local function flyTo(f, p, from, to)
	local ring = KH2Sora.BossShare.ring()
	if ring and ring ~= f.ring and math.abs(to.z - ring.z) <= M.Ring.BAND then
		local dx, dy, r = to.x - ring.x, to.y - ring.y, ring.r + RING_SKIN
		local d, fx, fy = math.sqrt(dx * dx + dy * dy), from.x - ring.x, from.y - ring.y
		if d < r and fx * fx + fy * fy >= ring.r ^ 2 then
			if d < 1e-3 then dx, dy, d = fx, fy, math.sqrt(fx * fx + fy * fy) end
			to = Vector(ring.x + dx * r / d, ring.y + dy * r / d, to.z)
		elseif d < r and math.abs(from.z - ring.z) > M.Ring.BAND then to = Vector(to.x, to.y, from.z) end -- (from over it: he stays over it)
	end
	local at, way = from, to - from
	local first
	for _ = 1, FLY_PLANES do
		local tr = hullTrace(f, p, at, at + way)
		if tr.StartSolid then return at end
		if not tr.Hit then return at + way end
		local n, rest = tr.HitNormal, 1 - (tr.Fraction or 0)
		at = tr.HitPos
		way = way * rest
		way = way - n * way:Dot(n)
		if first and way:Dot(first) < 0 then -- (a corner: along the edge of the two)
			local c = n:Cross(first)
			local l = c:LengthSqr()
			if l < 1e-6 then return at end
			way = c * (way:Dot(c) / l)
		end
		first = n
		if way:LengthSqr() < 1e-4 then return at end
	end
	return at
end
-- one KH2 frame's step of the held fighter as his script asks for it (BossRun.new o.held_step, boss space): inside the ring, up to a wall, on the
-- floor there; not over an edge more than a step deep, nor up a bank too steep to stand on (his own mover's walls). From where the script has him,
-- not from the player: a tick may run several of these, the player follows once (place)
local function heldStep(f, id, x, y, z, tx, ty, tz, air)
	local p = f.ply[id]
	if not IsValid(p) then return x, y, z end
	local from, to = Vector(M.Ring.to_gmod(f.ring, x, y, z)), Vector(M.Ring.to_gmod(f.ring, tx, ty, tz))
	if standUp(p) then to = p:GetPos() + (to - from); from = p:GetPos() end
	if air then
		local c = (f.def.leaps or f.def.walled) and M.Ring.clamp(f.room, from, to) -- (his own ring holds him too; D-BOSS-602)
		if c then to = Vector(c.x, c.y, c.z) end
		local at = flyTo(f, p, from, to)
		return M.Ring.from_gmod(f.ring, at.x, at.y, at.z)
	end
	local function step()
		local c = M.Ring.clamp(f.room, from, to)
		local at, _, floor = goTo(f, p, from, Vector(c.x, c.y, c.z), PLACE_LIFT)
		if floor and floor.HitNormal and floor.HitNormal.z < M.Params.moveFloorNz.value and at.z > from.z + 0.1 then return from, true end
		return at, floor ~= nil
	end
	local at, ok = step()
	if not ok then
		-- no floor there: an edge (he stays), or he was pressed in the air: then from the floor under him, where place() puts him too
		local g, _, floor = goTo(f, p, from, from, FLOOR_DOWN)
		at = from
		if floor and g.z < from.z - PLACE_LIFT then
			to = Vector(to.x, to.y, g.z); from = g
			at, ok = step()
			if not ok then at = g end
		end
	end
	return M.Ring.from_gmod(f.ring, at.x, at.y, at.z)
end
-- the real player to where the script has flown him: each step of that way was free (flyTo), so only what has closed there since keeps him from it -> the place
local function flown(f, p, to)
	if not hullTrace(f, p, to, to).StartSolid then return to end
	return flyTo(f, p, p:GetPos(), to)
end
-- .. and to where the script puts him in the air (core/bossobj.lua o.hangs: Warp Snipe): a cut, over whatever stands between, but never to the other side of the map: then along what is
-- in the way, up to it. The ring's wall is not asked: the scope's shot flies over it and he meets it there, as in KH2; hangEnd brings him back
local function hung(f, p, to)
	local from, mid = p:GetPos(), vz((p:OBBMins().z + p:OBBMaxs().z) / 2)
	if KH2Sora.MapLine({ start = from + mid, endpos = to + mid }).Hit then return flyTo(f, p, from, to) end
	return flown(f, p, to)
end
-- where he falls from, once free: there, but inside the ring and over none of its holes; no room for him in the air: on the floor below, and without that where the hold began
local function hangEnd(f, id, p, to)
	local ring = f.room or f.ring
	local function good(v) return M.Ring.inside(ring, Vector(v.x, v.y, ring.z)) and not hullTrace(f, p, v, v).StartSolid end
	local c = M.Ring.clamp(ring, to, to)
	c = Vector(c.x, c.y, c.z)
	if good(c) then return c end
	local d = KH2Sora.RingStand and KH2Sora.RingStand(f.ring, p, c.x, c.y)
	return d or f.began and f.began[id] or p:GetPos()
end
local function normYaw(y) y = y % 360; if y > 180 then y = y - 360 end return y end
local function place(f, id, pl)
	local p = f.ply[id]
	if not IsValid(p) then return end
	f.placed = f.placed or {}
	local last = f.placed[id]
	if last and last.x == pl.x and last.y == pl.y and last.z == pl.z and last.yaw == pl.yaw then return end
	f.placed[id] = { x = pl.x, y = pl.y, z = pl.z, yaw = pl.yaw }
	local to, wall = Vector(M.Ring.to_gmod(f.ring, pl.x, pl.y, pl.z)), nil
	if pl.hangs then
		to = hung(f, p, to)
		if pl.bolt then to = hangEnd(f, id, p, to) end -- (D-BOSS-549: KH2 puts him 50 cm before a wall, where his own size keeps him 90 off it: at once, not when he is let go)
	elseif pl.fly then to = flown(f, p, to) else to, wall = goTo(f, p, p:GetPos(), to, FLOOR_DOWN) end
	p:SetPos(to)
	local yaw = normYaw(M.BossRun.gmod_yaw(pl.yaw))
	if p.SetYaw then p:SetYaw(yaw) end
	if pl.walk and last and not debug() then return end -- (he goes: one line a hold)
	L("place %d at=%.0f,%.0f,%.0f yaw=%.0f%s", id, to.x, to.y, to.z, yaw, wall and " wall" or "")
end
local function release(f, id, p)
	if f.placed then f.placed[id] = nil end
	if f.camsent then f.camsent[id] = nil end
	if not (IsValid(p) and p:Alive()) then return end
	local q, high = p:GetPos(), 0
	local l = f.run and M.BossRun.left(f.run, id)
	if l and l.air then -- he was flying: there, and he falls by himself
		local to = Vector(M.Ring.to_gmod(f.ring, l.x, l.y, l.z))
		q = l.hung and hangEnd(f, id, p, hung(f, p, to)) or flown(f, p, to)
		if p.SetYaw then p:SetYaw(normYaw(M.BossRun.gmod_yaw(l.yaw))) end
	elseif l and l.high then -- an enemy's: the way there is walked already (BossObj.root_walk): down onto the floor there, not once more from where he stands
		high = math.max(0, M.Units.khcm_to_u(l.high))
		local to = Vector(M.Ring.to_gmod(f.ring, l.x, l.y, l.z)) - vz(high)
		local at = goTo(f, p, to, to, FLOOR_DOWN)
		q = hullTrace(f, p, at, at).StartSolid and goTo(f, p, q, to, FLOOR_DOWN) or at -- (something has closed round it since: as far as he gets from where he stands)
		if p.SetYaw then p:SetYaw(normYaw(M.BossRun.gmod_yaw(l.yaw))) end
	elseif l then -- the motion has taken him somewhere (Clear Light: 2.8 m back): there, on the floor, then up to its height, and he falls from it
		local to = Vector(M.Ring.to_gmod(f.ring, l.x, l.y, l.z))
		high = math.max(0, to.z - q.z)
		local c = M.Ring.clamp(f.room or f.ring, q, Vector(to.x, to.y, q.z))
		q = goTo(f, p, q, Vector(c.x, c.y, q.z), FLOOR_DOWN)
		if p.SetYaw then p:SetYaw(normYaw(M.BossRun.gmod_yaw(l.yaw))) end
	end
	local blockers = {}
	local function block(b)
		local ent = b.ent
		if not IsValid(ent) or ent.kh2sora_done then return end
		local at, bo, mx = ent:GetPos(), b.body or { 0, 0, 0 }, ent.HULL_MAX or Vector(16, 16, 72)
		blockers[#blockers + 1] = { x = at.x + bo[1], y = at.y + bo[2], r = math.max(mx.x, mx.y) }
	end
	block(f)
	if f.kin then kin().each(f, block) end
	for oid, o in pairs(f.ply) do -- fix round 1 (ours, MP): the other fighters still in
		if oid ~= id and IsValid(o) and o:Alive() and M.BossFight.is_in(f.run.fight, oid) then
			local v = o:GetPos()
			blockers[#blockers + 1] = { x = v.x, y = v.y, r = o:OBBMaxs().x }
		end
	end
	-- D-BOSS-686: at the wall that took him out of the boss, but nearer to the wall than KH2's 90 cm, and the camera of the last blow, 5 cm before that wall, ended in his body
	local keep = BossGen.ONE_LIST[f.name] and function(ax, ay) local c = M.Ring.clamp(f.room or f.ring, q, Vector(ax, ay, q.z)); return c.x, c.y end
	local wide, turn = p:OBBMaxs().x, p.GetYaw and p:GetYaw() or 0
	local x, y
	if keep then x, y = M.BossCmd.free_in(q.x, q.y, wide, blockers, turn, keep) else x, y = M.BossCmd.free_spot(q.x, q.y, wide, blockers, turn) end
	local to = l and l.air and flyTo(f, p, q, Vector(x, y, q.z)) or goTo(f, p, q, Vector(x, y, q.z), FLOOR_DOWN)
	if high > 1 then
		local tr = hullTrace(f, p, to, to + vz(high))
		if not tr.StartSolid then to = tr.Hit and tr.HitPos or to + vz(high) end
	end
	if l and l.hung then to = hangEnd(f, id, p, to) end -- (stepping out of somebody's way must not take him into a hole)
	if f.began then f.began[id] = nil end
	p:SetPos(to)
	L("release %d at=%.0f,%.0f,%.0f", id, to.x, to.y, to.z)
end
local WHITE = { whiteout = { "kh2sora_capwo", "kh2sora_capwon" }, whitein = { "kh2sora_capwi", "kh2sora_capwin" } }
local function whiteClear(p)
	p:SetNW2Float("kh2sora_capwo", 0); p:SetNW2Float("kh2sora_capwi", 0)
	p:SetNW2Int("kh2sora_capwon", 0); p:SetNW2Int("kh2sora_capwin", 0)
end
local WHITE_OPEN_MAX = 3 -- s: an open whiteout of a free fighter is cleared this long after it (ours)
local function holdScreen(f, hs, was)
	f.camsent = f.camsent or {}
	f.whiteOpen = f.whiteOpen or {}
	for id, h in pairs(hs) do
		local p = f.ply[id]
		if IsValid(p) then
			local cam = h.cam or ""
			if f.camsent[id] ~= cam then f.camsent[id] = cam; p:SetNW2String("kh2sora_capcam", cam) end
		end
	end
	for _, w in ipairs(f.white or {}) do
		local k = WHITE[w[1]]
		local out = w[1] == "whiteout"
		for id, p in pairs(f.ply) do
			if k and (not w.who or w.who == id) and (hs[id] or was[id] or (not out and f.whiteOpen[id])) and IsValid(p) then
				if out then whiteClear(p) end -- a new pair
				p:SetNW2Float(k[1], w[2]); p:SetNW2Int(k[2], w[3])
				f.whiteOn = f.whiteOn or {}
				f.whiteOn[id] = true
				f.whiteOpen[id] = out and w[2] or nil
			end
		end
	end
	f.white = nil
	local now = CurTime()
	for id, t in pairs(f.whiteOpen) do
		if not hs[id] and now - t > WHITE_OPEN_MAX then
			f.whiteOpen[id] = nil
			local p = f.ply[id]
			if IsValid(p) then whiteClear(p) end
		end
	end
end

-- his watch as he has been told: the server time it began, 0 = none
local function watchSend(f, id, p, t)
	f.watchsent = f.watchsent or {}
	if (f.watchsent[id] or 0) == t then return end
	f.watchsent[id] = t
	p:SetNW2Float("kh2sora_watch", t)
end
local NO_AT = Vector(0, 0, -1e6) -- kh2sora_capat of nobody held (cl_boss.lua BossHold)
local function holdSend(f, c)
	local p = f.ply[c.id]
	if c.slot <= 0 then
		local ok, err = pcall(release, f, c.id, p) -- the NW2 vars below are cleared even if this fails
		if not ok then L("ERROR release: %s", tostring(err)) end
	end
	if not IsValid(p) then return end
	local held = c.slot > 0
	if not held then
		p:SetNW2String("kh2sora_capcam", ""); p:SetNW2Vector("kh2sora_capat", NO_AT)
		watchSend(f, c.id, p, 0)
	end
	local whose = f.kin and c.of and kin().name(f, c.of) or f.name -- (each body's captures are motions of its own file)
	p:SetNW2String("kh2sora_capseq", held and M.BossCmd.hold_seq(whose, c.slot) or "")
	p:SetNW2Int("kh2sora_caplen", held and c.len or 0)
	p:SetNW2Float("kh2sora_capon", f.since and f.since[c.id] and f.since[c.id].t or f.stamp or CurTime())
	p:SetNW2Float("kh2sora_capt", held and ((f.stamp or CurTime()) - (c.t or 0) / M.Clock.GFR_PER_SECOND) or 0) -- (anim fix 5: the same moment as his)
	if held then
		standUp(p)
		if f.def.hangs then f.began = f.began or {}; f.began[c.id] = f.began[c.id] or p:GetPos() end -- (hangEnd)
	end
	p:SetNW2Int("kh2sora_capwalk", 0) -- (a new hold may follow the last one at once: no way until he walks in it)
	p:SetNW2Int("kh2sora_cap", held and c.slot or 0)
	if held then L("hold %d slot=%d n=%d seq=%s", c.id, c.slot, c.n, M.BossCmd.hold_seq(whose, c.slot))
	else L("hold %d free", c.id) end
end
-- on which KH2 frame (t) each hold began or ended: a tick may have run several
local function holdMarks(f, t)
	local hs = M.BossRun.holds(f.run)
	f.watch = f.watch or {} -- (sent in holds: after the hold itself)
	if not next(hs) and not next(f.since) then return end -- (it has never held anybody: most enemies)
	for id in pairs(f.ply) do
		local h, s = hs[id], f.since[id]
		local key = h and h.slot .. ":" .. h.n or ""
		local new = (s and s.key or "") ~= key
		if new then f.since[id] = { key = key, t = t } end
		f.watch[id] = h and h.watch and (not new and f.watch[id] or t) or nil
	end
end
-- bossodd work: the camera his script starts on a fighter (obj_camera_start), for that fighter's own screen (cl_boss.lua): NW2String
-- "kh2sora_cam" = BossCmd.cam_text: its name, where he stands and looks as it begins (EXE kind 2: taken once; a camera of the room's own
-- frame: the ring's middle and BossRun.cams' dir), the KH2 frame's
-- server time, when the script cancelled it and whether that eases; one value, so a client never has half of it.
-- Not cleared at the release: KH2's camera runs on to its own end. It dies with NW2Entity kh2sora_boss
local function camMarks(f, evs, t)
	f.camn, f.camnew = f.camn or {}, f.camnew or {}
	for _, e in ipairs(evs or {}) do
		if e[1] == "camera_cancel" then
			for id in pairs(f.camn) do
				local p = f.ply[id]
				f.camnew[id] = nil
				local c = IsValid(p) and M.BossCmd.cam_read(p:GetNW2String("kh2sora_cam", "")) or nil
				if c and c.cancel == 0 then
					c.cancel, c.ease = t, e[2] == 1 or e[2] == true
					p:SetNW2String("kh2sora_cam", M.BossCmd.cam_text(c))
				end
			end
		end
	end
	for id, c in pairs(M.BossRun.cams(f.run)) do
		if f.camn[id] ~= c.n then f.camn[id], f.camnew[id] = c.n, { name = c.name, t = t, at = c.at, dir = c.dir } end
	end
	for id, n in pairs(M.BossRun.cam_resets(f.run)) do
		f.camres = f.camres or {}
		if f.camres[id] ~= n then
			f.camres[id] = n
			if IsValid(f.ply[id]) then f.ply[id]:SetNW2Float("kh2sora_camreset", t) end
		end
	end
end
local function camSend(f) -- (after the script's placing)
	for id, c in pairs(f.camnew or {}) do
		local p = f.ply[id]
		if IsValid(p) then
			local at, yaw = nil, nil
			if c.at then at, yaw = Vector(M.Ring.to_gmod(f.ring, c.at[1], c.at[2], c.at[3])), M.BossRun.gmod_yaw(c.dir)
			else at, yaw = p:GetPos(), p.GetYaw and p:GetYaw() or 0 end
			p:SetNW2String("kh2sora_cam", M.BossCmd.cam_text({ t = c.t, x = at.x, y = at.y, z = at.z, yaw = yaw, name = c.name }))
		end
		f.camnew[id] = nil
	end
end
local function holds(f)
	f.hold = f.hold or {}
	local was = {}
	for id in pairs(f.hold) do was[id] = true end
	local hs = M.BossRun.holds(f.run)
	for _, c in ipairs(M.BossCmd.hold_sync(f.hold, hs)) do holdSend(f, c) end
	for id, h in pairs(hs) do -- plan 4 Task 7b
		if h.place then place(f, id, h.place) end
		local p = f.ply[id]
		if IsValid(p) then
			local goes = h.place and h.place.walk and (h.place.fly and 2 or 1) or 0
			if goes > p:GetNW2Int("kh2sora_capwalk", 0) then p:SetNW2Int("kh2sora_capwalk", goes) end
			watchSend(f, id, p, f.watch and f.watch[id] or 0)
			local q, at, yaw = p:GetPos(), f.at[id], p.GetYaw and p:GetYaw() or 0
			local o = h.off
			if o and (o.x ~= 0 or o.y ~= 0 or o.z ~= 0) then -- (an enemy's hold: a wall, a slope or a turn on the motion's way; he himself stands where he stood)
				local x, y, z = M.Ring.from_gmod(f.ring, q.x, q.y, q.z)
				q = Vector(M.Ring.to_gmod(f.ring, x + o.x, y + o.y, z + o.z))
				if p:GetNW2Int("kh2sora_capwalk", 0) == 0 then p:SetNW2Int("kh2sora_capwalk", 1) end
			end
			if not at or at.yaw ~= yaw then p:SetNW2Float("kh2sora_capyaw", yaw) end
			if not at or at.x ~= q.x or at.y ~= q.y or at.z ~= q.z then p:SetNW2Vector("kh2sora_capat", q) end
			f.at[id] = { x = q.x, y = q.y, z = q.z, yaw = yaw }
		end
	end
	for id in pairs(f.at) do if not hs[id] then f.at[id] = nil end end
	camSend(f)
	holdScreen(f, hs, was)
end
local function holdsClear(f)
	for _, c in ipairs(M.BossCmd.hold_clear(f.hold or {})) do holdSend(f, c) end
end
-- fix round 1 (M1): the stuck-player net. sh_move.lua's server side lets a held player go when no live fight holds him (this
-- file refreshed mid-hold: the new copy has no fight), and a spawn clears a hold left on him (the NW2 vars outlive death).
function KH2Sora.BossHolding(p)
	if not IsValid(p) then return false end
	if KH2Sora.MobHolding and KH2Sora.MobHolding(p) then return true end
	local f = fight
	if not f or not f.hold then return false end
	for id, q in pairs(f.ply or {}) do
		if q == p then return f.hold[id] ~= nil end
	end
	return false
end
local function holder(p) return KH2Sora.BossFighter(p) and fight or KH2Sora.MobHolding and KH2Sora.MobHolding(p) or fight end -- the fight, or the enemy, that holds him
-- sv_hurt.lua: a hit meets p. nil = no fight holds him; "refused" = his capture motion cannot be hit now (range 27: whoever hits him);
-- "free" = this one plays a hurt motion (stays = false), so he is let go at once, before it (as KH2: the blow is seen, not the rest of the
-- hold); "held" = a push without a motion: he is held on
function KH2Sora.BossHitHeld(p, stays)
	if not KH2Sora.BossHolding(p) then return nil end
	local f, id = holder(p), p:UserID()
	if M.BossRun.untouchable(f.run, id) then return "refused" end
	if stays then return "held" end
	if not M.BossRun.let_go(f.run, id) then return "held" end
	holdMarks(f, math.max(f.stamp or 0, CurTime()))
	holds(f)
	L("hold %d broken by a hit", id)
	return "free"
end
-- sv_hurt.lua: a blow with this row meets one who carries a weapon of the boss's fight (core/bossrun.lua held_hit; dx, dy = GMod's way it pushes). true = he keeps hold of it: the harm
-- alone, and the push that his object gets
function KH2Sora.BossHeldHit(p, hit, dx, dy)
	local f = fight
	if not (f and f.kin and f.ring and KH2Sora.BossHolding(p)) then return false end
	local x0, _, z0 = M.Ring.from_gmod(f.ring, 0, 0, 0)
	local x, _, z = M.Ring.from_gmod(f.ring, dx, dy, 0)
	return M.BossRun.held_hit(f.run, p:UserID(), hit.react, hit.ks1, x - x0, z - z0)
end
function KH2Sora.BossUnhold(p, why) -- clears a hold no fight keeps; logs "BOSS hold <id> free why=<why>"
	if not IsValid(p) or p:GetNW2Int("kh2sora_cap", 0) <= 0 then return end
	p:SetNW2Int("kh2sora_cap", 0)
	p:SetNW2String("kh2sora_capseq", "")
	p:SetNW2Int("kh2sora_caplen", 0)
	p:SetNW2Float("kh2sora_capt", 0)
	p:SetNW2Vector("kh2sora_capat", NO_AT)
	p:SetNW2Float("kh2sora_watch", 0)
	L("hold %d free why=%s", p:UserID(), tostring(why))
end
hook.Add("PlayerSpawn", "kh2sora_boss_hold", function(p)
	p.kh2sora_held_form = nil -- sh_move.lua: no form carried into the new life
	if not KH2Sora.BossHolding(p) then KH2Sora.BossUnhold(p, "spawn") end
end)

-- what he was offered is gone, and he is told: his slot empties by itself only with nobody else near who may offer something (cl_bosshud.lua slotEntry: a Heartless beside him
-- kept the boss's command in it). Who had nothing is told nothing
local function noOffer(f, id)
	local p, k = f.ply[id], f.offer and f.offer[id]
	if not k or k == "0,0,0,0,0" then return end
	f.offer[id] = nil
	if not IsValid(p) then return end
	net.Start("kh2sora_boss_offer")
	for _ = 1, 5 do net.WriteUInt(0, 16) end
	net.WriteBool(false); net.WriteBool(false); net.WriteBool(false)
	NetEnd.to(p)
	if debug() then L("offer %d 0,0,0,0,0", id) end
end

local function finish(why, extra)
	local f = fight
	if not f then return end
	for id in pairs(f.ply) do noOffer(f, id) end
	if f.kin then
		local ok, err = pcall(function()
			kin().sync(f) -- (the last blow makes the struck one lead)
			if why == "won" then ownEvents(f, kin().over(f, f.stamp or CurTime(), true), f.stamp or CurTime()) end
		end)
		if not ok then L("ERROR bodies: %s", tostring(err)) end
	end
	do
		local ok, err = pcall(own, f, "over", (why or ""):match("^%a*"))
		if not ok then L("ERROR over: %s", tostring(err)) end
	end
	if endingParts then endingParts.lost(f, why) end -- (also of a boss without an arrival: the last one lost to is another then)
	controls(f, true)
	if f.ally and why ~= "won" then alliesGone(f) end -- (won: they stay for his end scene)
	fight = nil
	BossSpawn.release(slot)
	floorLit(f, false) -- however it ends: no fire stays
	pullFrame(f) -- nor a pull
	if f.orbs then orbs(f).gone(f) end -- nor an orb
	if why == "won" and IsValid(f.ent) then
		for _, id in ipairs(M.BossFinish.who(f.run.fight)) do if IsValid(f.ply[id]) then hpLater[f.ply[id]] = { f = f, id = id } end end
	end
	local okHp, errHp = pcall(hpBackAll, f) -- A1: before anything else that could fail
	if not okHp then L("ERROR sorahp: %s", tostring(errHp)) end
	-- the fighter he held is let go on the frame the scene begins on, for every screen
	if why == "won" then for id in pairs(f.hold or {}) do f.since[id] = { key = "", t = f.stamp } end end
	local okHold, errHold = pcall(holdsClear, f) -- plan 4 Task 7: nobody stays held after the fight
	if not okHold then L("ERROR hold: %s", tostring(errHold)) end
	for _, p in pairs(f.ply) do
		if IsValid(p) then
			p:SetNW2Entity("kh2sora_boss", NULL) -- plan 3 Task 5: no bar, no command (cl_bosshud.lua)
			p:SetNW2Float("kh2sora_introt", 0) -- D-BOSS-32
		end
	end
	for id in pairs(f.whiteOn or {}) do -- plan 4 Task 7b: no white left on his screen
		local p = f.ply[id]
		if IsValid(p) then whiteClear(p) end
	end
	if why then L("%s%s", why, extra or "") end
	local body = false
	if why == "won" then
		local ok, res = pcall(finishBody, f)
		if not ok then L("ERROR finish: %s", tostring(res)); sceneOver(f.ent) end
		body = ok and res
		if f.ally and not body then alliesGone(f) end
		if not body then for _, p in pairs(f.ply) do hpFree(p, f) end end
	end
	if why == "lost" or why == "quit" and leave.down(f) then -- (the last one has left while a beaten friend still lies there: the boss stays for him)
		local ok, res = pcall(leave.start, f)
		if not ok then L("ERROR leave: %s", tostring(res)); leave.on[f.ent] = nil end
		body = ok and res
	end
	if not body and IsValid(f.ent) then
		local okFx, errFx = pcall(flushEvents, f.ent) -- what the blow that ended it shows: before the clients lose him
		if not okFx then L("ERROR fx: %s", tostring(errFx)) end
		f.ent.kh2sora_done = true
		f.ent:Remove()
	end
	if f.kin and why ~= "won" and not body then
		local ok, err = pcall(kin().over, f, CurTime())
		if not ok then L("ERROR bodies: %s", tostring(err)) end
	end
	L("ring open")
end

local function outOne(id, why)
	if not fight then return end
	local run = fight.run
	if not M.BossFight.is_in(run.fight, id) then return end
	if M.BossRun.out(run, id, why) then L("out %d %s", id, why); fight.lastid, fight.lastout = id, why end
	noOffer(fight, id)
	holds(fight) -- plan 4 Task 7: an out fighter is let go at once
	if fight.whiteOn and fight.whiteOn[id] then -- plan 4 Task 7b fix round 1: no white left on an out fighter's screen
		fight.whiteOn[id] = nil
		if fight.whiteOpen then fight.whiteOpen[id] = nil end
		local q = fight.ply[id]
		if IsValid(q) then whiteClear(q) end
	end
	local p = fight.ply[id]
	if why == "dead" and IsValid(p) and p:Alive() then hpLater[p] = { f = fight, id = id } -- beaten, GMod's death comes later (KH2Sora.BossDown)
	else hpBack(fight, id) end -- A1: his own max health again
	if IsValid(p) then p:SetNW2Entity("kh2sora_boss", NULL); p:SetNW2Float("kh2sora_introt", 0) end -- a watcher now (spec 4.4); his offers went with him
end

-- who is not in the fight and stands in the ring is put outside, and told why the first time (once a fight)
local function stands(p) return IsValid(p) and p:Alive() and not (KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0) end -- who is beaten is left where he lies (in Twilight Town's hidden arena he looks on from there)
local function putOut(f, p, toward)
	if not (IsValid(p) and KH2Sora.RingPushOut(f.ring, p, toward)) then return end
	local id = p:UserID()
	if debug() then L("ring push %d", id) end
	f.told = f.told or {}
	if f.told[id] then return end
	f.told[id] = true
	say(p, BossSpawn.outside_line(f.ply[id] ~= nil))
end

-- Sora before one who runs into him: where he is for him in this KH2 frame (sh_move.lua PushedAt, D-BOSS-494) | nil: the place he is drawn at. ent, run: that body's own (nil: whoever leads);
-- with them -> his place, Sora's: a blow of his body pushes from the one to the other (sv_hurt.lua)
local function pushed(f, p, ent, run)
	local e, o = ent or f.ent, (run or f.run).boss
	if not (KH2Sora.PushedAt and IsValid(e) and o and o.pos) then return nil end
	local at = Vector(M.Ring.to_gmod(f.ring, o.pos.x, o.pos.y, o.pos.z))
	local q = KH2Sora.PushedAt(p, e, at)
	if not ent then return q end
	if q then return at, q end
end

-- ------------------------------------------------------------------ spawn
local spawnBody, launch
-- what a fighter is told of the start scene: when it begins (f.introAt: one server time for all, D-BOSS-32), how long it is, where he was put for it
function introTell(f, id, p)
	local s, at = f.placed[id], f.introAt
	p:SetNW2String("kh2sora_intro", M.BossIntro.text(at, M.BossIntro.len(f.arrive and f.arrive.s or f.def.start), s, s and s[4], f.arrive and M.BossEnding.ARRIVE))
	p:SetNW2Float("kh2sora_introt", at)
	if s then p:SetNW2Float("kh2sora_camreset", at) end -- (behind him: he was turned)
end
-- KH2's start scene (Data Axel plan Task 20; user, 2026-12-23: everybody): each fighter to a free place of the arc in front of him, turned to him, the
-- caller first; there is none left: he stays where he is -> { [id] = { x, y, z, yaw } } of those who were moved. Log: "BOSS start: no free place <id>"
function openingPlaces(f, ids, ply, at, dir)
	local spots, k, out, order = M.BossIntro.spots(at, dir), 0, {}, {}
	local first = IsValid(ply) and ply:UserID() or nil
	for _, id in ipairs(ids) do table.insert(order, id == first and 1 or #order + 1, id) end
	for _, id in ipairs(order) do
		local p, v, s = f.ply[id], nil, nil
		while IsValid(p) and not v and k < #spots do
			k = k + 1
			s = spots[k]
			local x, y = M.Ring.to_gmod(f.ring, s.x, 0, s.z)
			v = KH2Sora.RingStand(f.ring, p, x, y)
		end
		if v then
			standUp(p)
			if KH2Sora.DriveCut then KH2Sora.DriveCut(p) end -- (a change into a form he has just asked for costs nothing: sv_drive.lua)
			if p.GetMode and p:GetMode() ~= 0 then -- at rest, whatever he was in, as after a hold (sh_move.lua heldMove: his form stays)
				p.kh2sora_held_form = p.GetKS_form and p:GetKS_form() or nil
				p:SetMode(0)
			end
			local yaw = normYaw(M.BossRun.gmod_yaw(s.yaw))
			p:SetPos(v)
			if p.SetYaw then p:SetYaw(yaw) end
			if p.SetEyeAngles then p:SetEyeAngles(Angle(0, yaw, 0)) end -- (first person: the KH2 camera has its own, kh2sora_camreset)
			out[id] = { v.x, v.y, v.z, yaw }
		else L("start: no free place %d", id) end
	end
	return out
end
-- a Sora too weak for a Data boss (D-BOSS-13): the spawner is told to raise the level (a setting of the host) when that helps, else each fighter
-- whose own Keyblade is the reason is told so
local function weakHints(ply, f, ids, st, def, label)
	local lo, hi = M.BossFight.bounds(f.run.fight)
	local pick, cvKbLock = nil, GetConVar("kh2sora_keyblade_lock")
	if KH2Sora.KbOn and KH2Sora.KbOn() and not (cvKbLock and cvKbLock:GetBool()) then
		for _, r in ipairs(KH2Sora.KbPickList()) do if not pick or r.str > pick.str then pick = r end end
	end
	local function held(p) return KH2Sora.HeldRow and IsValid(p) and KH2Sora.HeldRow(p) or nil end
	local mine = held(ply)
	if M.SoraLevel.advice(st, mine and mine.str, def, nil, lo, hi) == "level" then
		return say(ply, string.format(isAdmin(ply) and "%s needs a stronger Sora: raise Sora's level for Data fights in the settings."
			or "%s needs a stronger Sora. Ask the host to raise Sora's level for Data fights.", label))
	end
	local top = M.SoraLevel.stats(M.SoraLevel.HI)
	if M.BossHits.frail({ str = sheetWord(f.run, 0x188), max = sheetWord(f.run, 0x198), min = sheetWord(f.run, 0x19C) }, BossGen.sora(f.name, f.mode), st, top) then
		say(ply, string.format("Sora is only level %d in Data fights, with little health and Defense: %s beats him with a few hits. %s", st.level, label,
			isAdmin(ply) and "You can raise the level in the settings." or "The host can raise the level."))
	end
	for _, id in ipairs(ids) do
		local r = pick and held(f.ply[id])
		local what, k = nil, nil
		if r then what, k = M.SoraLevel.advice(st, r.str, def, pick.str, lo, hi) end
		if what == "keyblade" then
			k = math.floor(k * 10 + 0.5) / 10
			say(f.ply[id], string.format("%s has a high Defense: your %s (Strength +%d) does little to him. %s (+%d) does about %s as much.", label,
				r.name, r.str, pick.name, pick.str, k == 2 and "twice" or k .. " times"))
		end
	end
end
local function trySpawn(ply, name, mode)
	name, mode = name or there()[1], mode or "data"
	local def = defs[name or ""]
	local ok, why = BossSpawn.try(slot, {
		feature = on(), admins = adminsOnly(cvAdmins and cvAdmins:GetString()), admin = isAdmin(ply), name = name, mode = mode,
		known = def ~= nil, story = BossGen.ONLY[name or ""] == "story" or cvTools and cvTools:GetBool(), modes = BossGen.MODES[name or ""], off = switched[name or ""] == false,
	}, uid(ply))
	if not ok then
		say(ply, BossSpawn.refuse_line(why))
		return L("refused %s by=%d", why, uid(ply))
	end
	launch(ply, name, mode, def)
end
-- the slot is ours from here: every early return below releases it, and an error in the rest (fix 1) is caught
function launch(ply, name, mode, def, arena)
	if arena and (not on() or switched[name] == false) then -- (switched off while they were on their way)
		BossSpawn.release(slot)
		return L("refused off by=%d", uid(ply))
	end
	local pending = {}
	local okBody, err = pcall(spawnBody, ply, name, mode, def, pending, arena)
	if not okBody then
		L("ERROR %s", tostring(err))
		if fight then return finish("error") end
		if IsValid(pending.ent) then pending.ent.kh2sora_done = true; pending.ent:Remove() end
		BossSpawn.release(slot)
		L("ring open")
	end
end

-- fighters: the Sora / Roxas players that inside(pos) says yes to, alive, nearest to x, y first, at most kh2sora_boss_max, the caller always
local function whoFights(x, y, inside, caller)
	local cands, byId = {}, {}
	for _, p in ipairs(player.GetAll()) do
		local q = p:GetPos()
		cands[#cands + 1] = { id = p:UserID(), x = q.x - x, y = q.y - y, z = q.z, at = q, sora = KH2Sora.IsSora(p), alive = p:Alive() and not (KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0) }
		cands[#cands].duel = KH2Sora.DuelOpp ~= nil and KH2Sora.DuelOpp(p) ~= nil -- his duel goes on, outside (D-BOSS-92)
		byId[p:UserID()] = p
	end
	local ids, push = BossSpawn.fighters(cands, function(c) return inside(c.at, byId[c.id]) end, cvMax and cvMax:GetInt() or 8, IsValid(caller) and caller:UserID() or nil)
	return ids, push, byId
end
local function nobody(ply)
	BossSpawn.release(slot)
	local why = IsValid(ply) and KH2Sora.DuelOpp and KH2Sora.DuelOpp(ply) and "duel" or "nofighters"
	say(ply, BossSpawn.refuse_line(why))
	L("refused %s by=%d", why, uid(ply))
end
-- Twilight Town (D-TOWN-24, sv_townarena.lua): no room for his ring: whom the fight would count here is taken to the hidden arena, and it begins there. The slot stays taken on the way
local function elsewhere(ply, name, mode, def, r, why)
	local from = IsValid(ply) and ply:GetPos() or nil
	local ids, push, byId = {}, {}, nil
	if from then ids, push, byId = whoFights(from.x, from.y, function(q, p) return KH2Sora.TownArenaNear(ply, p, r) end, ply) end
	if #ids == 0 then return nobody(ply) end
	local list = {}
	for i, id in ipairs(ids) do
		list[i] = byId[id]
		if byId[id] == ply and i > 1 then list[1], list[i] = ply, list[1] end -- (he stands in the middle of the row)
	end
	local ok, line = KH2Sora.TownArenaGo(list, r, function(ring, lead) -- they are there (ring nil: nobody came, or there was no room either)
		if not ring then
			BossSpawn.release(slot)
			say(ply, M.Ring.refuse_line(why))
			return L("refused arena by=%d", uid(ply))
		end
		launch(ply, name, mode, def, { ring = ring, lead = lead })
	end)
	if not ok then
		BossSpawn.release(slot)
		say(ply, line or M.Ring.refuse_line(why))
		return L("refused %s by=%d", line and "arena" or why, uid(ply))
	end
	L("to the arena %s %s by=%d why=%s fighters=%s", name, mode, uid(ply), why, table.concat(ids, ","))
	for _, id in ipairs(push) do if KH2Sora.IsSora(byId[id]) or byId[id] == ply then say(byId[id], byId[id] == ply and KH2Sora.TownArena.LINES.other or BossSpawn.outside_line(false)) end end
end

-- the boss's own server file (header): sv_boss_<name>.lua, or def.glue (tests)
local GLUE = {
	saix = function() return include("kh2sora/sv_boss_saix.lua") end,
	xaldin = function() return include("kh2sora/sv_boss_xaldin.lua") end,
	xigbar = function() return include("kh2sora/sv_boss_xigbar.lua") end,
	larxene = function() return include("kh2sora/sv_boss_larxene.lua") end,
}
local function glue(f, def)
	local make = def.glue or GLUE[f.name] and GLUE[f.name]()
	if type(make) ~= "function" then return end
	f.own = make(M, { queueFx = queueFx, sendEvents = sendEvents, log = L, debug = debug, share = KH2Sora.BossShare,
		bodies = function(q) -- { { ent, run, h, lead } .. }: those that are there
			local out = { { ent = q.ent, run = q.run, h = q.run.boss.handle, lead = true } }
			if q.kin then kin().each(q, function(b, V) out[#out + 1] = { ent = b.ent, run = V, h = b.h, lead = false } end) end
			return out
		end }) or nil
end
local GRACE_MORE, GRACE_MAX = 2, 20 -- KH2 frames (ours): for the ticks and packets between; at most a third of a second
function spawnBody(ply, name, mode, def, pending, arena) -- arena: { ring, lead = who stands before him } he is called in the hidden arena, and they are there | nil
	local clock = debug() and SysTime -- where the time of a spawn goes (kh2sora_debug_boss 1)
	local t0 = clock and clock()
	load()
	local t1 = clock and clock()
	if not M.SoraLevel.ready() and KH2Sora.GenLoad then -- A1: a table that came later (a Convert while the server runs)
		M.SoraLevel.set(KH2Sora.GenLoad:read("kh2sora/gen/soralevel.lua"))
	end
	local tr = IsValid(ply) and ply:GetEyeTrace() or nil
	local at = tr and tr.HitPos or (IsValid(ply) and ply:GetPos()) or Vector(0, 0, 0)
	if IsValid(ply) and at:DistToSqr(ply:GetPos()) > 600 * 600 then at = ply:GetPos() + ply:GetForward() * 200 end -- ours: in front
	local size = def.ring and M.Units.khcm_to_u(def.ring) or nil -- (his own size, or the host's)
	local town = not arena and KH2Sora.TownArenaCan and KH2Sora.TownArenaCan() or false -- Twilight Town: no room here is no end (D-TOWN-24)
	local ring, why = arena and arena.ring, nil
	-- (no room for the whole of it: def.ring_less will do, without the walls of KH2's room. A number = cm, true = the host's size, D-BOSS-420)
	local hosts = def.ring_less == true
	local less = hosts and KH2Sora.RingRadius() or def.ring_less and M.Units.khcm_to_u(def.ring_less) or nil
	if less and size and less >= size then less = nil end -- (no smaller: the same search again)
	if not ring then ring, why = KH2Sora.RingFind(at, ply, size, town or less ~= nil, hosts) end
	if not ring and less then ring, why = KH2Sora.RingFind(at, ply, less, town, hosts) end
	local small = ring ~= nil and size ~= nil and def.ring_less ~= nil and ring.r < size - 1
	if not ring and town then return elsewhere(ply, name, mode, def, size or KH2Sora.RingRadius(), why) end
	if not ring then BossSpawn.release(slot); return end -- RingFind said why (chat + log)
	local ids, push, byId = whoFights(ring.x, ring.y, function(p) return M.Ring.inside(ring, p) end, arena and arena.lead or ply)
	if #ids == 0 then return nobody(ply) end
	leave.clear("spawn") -- the one who won the last fight
	local level = BossSpawn.level(mode, cvLevel and cvLevel:GetInt() or 49, BossGen.level(name, mode))
	local ent = ents.Create("kh2sora_boss")
	pending.ent = ent
	if not IsValid(ent) then
		BossSpawn.release(slot)
		return L("ERROR spawn: no kh2sora_boss entity")
	end
	ent.kh2sora_setup = true
	if ent.SetBossName then ent:SetBossName(name) end
	-- the line of the fight, from the ring's middle to the one who called him (Data Axel plan Task 20: also when the middle is where he stands: he is before him then)
	local lead = arena and arena.lead or ply
	local from = IsValid(lead) and lead:GetPos() or nil
	if from and (from.x - ring.x) ^ 2 + (from.y - ring.y) ^ 2 < 1 then
		local a = math.rad(lead:EyeAngles().y)
		from = Vector(ring.x - math.cos(a), ring.y - math.sin(a), ring.z)
	end
	local dir = from and math.atan2(-(from.y - ring.y), from.x - ring.x) or 0
	local far = def.start_at and def.start_at[1] or 0
	ent:SetPos(Vector(M.Ring.to_gmod(ring, M.Ring.turned(dir, def.start_at and def.start_at.x or 0, 0, far))))
	ent:SetAngles(Angle(0, M.BossRun.gmod_yaw(dir), 0))
	M.Ring.put(ent, ring) -- boss space starts here (his effects at a point, cl_bossfx.lua); its radius: sh_move.lua stops his fighters at the edge (KH2Sora.BossRing)
	ent:SetRingYaw(math.deg(from and math.atan2(ring.y - from.y, ring.x - from.x) or math.pi)) -- from Sora to him, also when nobody called him: KH2's glass lies that way (cl_arena.lua)
	ent:SetModel(def.model or "models/player/combine_super_soldier.mdl")
	ent:Spawn()
	local t2 = clock and clock()
	local stop = BossGen.stop(name, M.Units.u_to_khcm(ring.r)) -- his room stops the fighters before the ring's edge: a held one's way too
	stop = stop and M.Units.khcm_to_u(stop)
	ring.stop = BossGen.STOP_SELF[name] and stop or nil -- (his own steps: core/ring.lua Ring.world)
	ring.leap = def.leap and M.Units.khcm_to_u(def.leap) or nil
	local edged = not small and KH2Sora.RingRoom(ring, ent, name) or nil -- a room that is not round: its cliffs, for him and for every client (sv_ring.lua)
	local f = { ent = ent, def = def, ring = ring, room = edged or stop and { x = ring.x, y = ring.y, z = ring.z, r = math.min(stop, ring.r) } or ring, name = name, mode = mode, ply = {}, clock = M.Clock.new(), since = {}, at = {},
		diff = M.Difficulty.clean(cvDiff and cvDiff:GetInt()), -- the host's, read once: a change counts from the next fight on (D-BOSS-303)
		send = M.BossClock.sender(), hist = M.BossClock.history(), balls = M.BossBody.new(def.hurt), introAt = CurTime(),
		-- the start scene: the KH2 frame he is in (from 0) and the scene's length. While it is KH2's own nothing of his hurts anybody (hurt), whoever
		-- skipped its pictures; his script hears of either (star)
		-- (his fighters hurt him no more than he them, below: KH2Sora.BossOpening)
		-- (def.lead: he is so many frames ahead of its pictures)
		gfr = 0, scene = M.BossIntro.len(def.start) * M.Clock.GFR_PER_SECOND + (def.lead or 0), kh2scene = def.start ~= nil }
	if def.lead then f.introAt = f.introAt + def.lead / M.Clock.GFR_PER_SECOND end -- (set right by his first frame: introFrom)
	for _, id in ipairs(ids) do f.ply[id] = byId[id] end
	local at = {} -- id -> { step, x, y, z }: his script asks for a fighter's place about 40 times a frame, and nobody moves within it (steady)
	local function posOf(id)
		local p = f.ply[id]
		if not IsValid(p) then return nil end
		local a = at[id]
		if a and f.step and a[1] == f.step then return a[2], a[3], a[4] end
		local q = f.run and pushed(f, p) or p:GetPos()
		local x, y, z = M.Ring.from_gmod(ring, q.x, q.y, q.z)
		if f.step then
			a = a or {}
			at[id] = a
			a[1], a[2], a[3], a[4] = f.step, x, y, z
		end
		return x, y, z
	end
	f.lead, f.dir = lead, dir
	local placed = def.arrive and ending().arrive(f, ids, lead, dir) and f.arrive.placed or def.start_at and openingPlaces(f, ids, lead, def.start_at, dir) or {}
	L("spawn %s %s level=%d by=%d ring=%.0f,%.0f,%.0f r=%.0f", name, mode, level, uid(ply), ring.x, ring.y, ring.z, ring.r)
	local okRun, run = pcall(M.BossRun.new, {
		bytes = def.bdx, def = def, mode = mode, level = level, fighters = ids, rng = math.random(0, 0x7FFFFFFF),
		hurting = function(id) -- fix round 1, M4: his 30 safe frames wait while he plays a hurt motion
			local p = f.ply[id]
			local now = IsValid(p) and p.GetMode and KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(p:GetMode())
			return HURT_MODES[now or ""] or false
		end,
		lies = function(id) -- (D-BOSS-546) sent flying or down: his body is not upright
			local p = f.ply[id]
			local now = IsValid(p) and p.GetMode and KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(p:GetMode())
			return now == "blow" or now == "blowland"
		end,
		star = function(id) -- (Data Axel plan Task 7) obj_is_star: the scene at the start, whoever skipped its picture; else what sv_hurt.lua says
			local p = f.ply[id]
			if not IsValid(p) then return false end
			return f.gfr < f.scene or KH2Sora.HurtStar ~= nil and KH2Sora.HurtStar(p)
		end,
		air = function(id)
			local p = f.ply[id]
			return IsValid(p) and KH2Sora.InAir ~= nil and KH2Sora.InAir(p)
		end,
		hp = function(id) local p = f.ply[id]; return IsValid(p) and p:Alive() and kh2Hp(f, p) or 0 end,
		pos = posOf, world = KH2Sora.RingWorld(ring), registry = M.BdxCall, log = coreLog, debug = debug(),
		face = function(id) -- plan 4 Task 7b: his own facing for his proxy (NetworkVar Yaw, GMod degrees)
			local p = f.ply[id]
			if not (IsValid(p) and p.GetYaw) then return nil end
			return -math.rad(p:GetYaw())
		end,
		grace = function(id) -- a Block pressed in time may still be on its way: as long as his line takes there and back (a listen host, a bot: 0)
			local p = f.ply[id]
			local ping = IsValid(p) and not p:IsBot() and p:Ping() or 0
			return ping > 0 and math.min(math.ceil(ping / 1000 * M.Clock.GFR_PER_SECOND) + GRACE_MORE, GRACE_MAX) or 0
		end,
		visit = function() return cvVisit ~= nil and cvVisit:GetBool() end,
		held_step = function(id, ...) return heldStep(f, id, ...) end,
		stick = function(id) if f.own and f.own.stick then return f.own.stick(f, id) end end, -- (the hook table)
		turn = function(id)
			local p = f.ply[id]
			return M.Forms.param(IsValid(p) and p.GetKS_form and p:GetKS_form() or 0, "turnSpeed") or M.Params.turnSpeed.value
		end,
		form = function(h)
			for id, p in pairs(f.ply) do
				if f.run and M.BossFight.handle(f.run.fight, id) == h then return IsValid(p) and p.GetKS_form and p:GetKS_form() or 0 end
			end
			return 0
		end,
		-- whom this player is locked on to, else whom his camera has for him (player+0xDC8: D-FB-2), if that is one of this fight's (def.lock: only for a script that asks, 1,191)
		lock = def.lock and function(id)
			local p = f.ply[id]
			if not (f.run and IsValid(p) and p.GetLockTarget) then return nil end
			local e = p:GetLockTarget()
			if not IsValid(e) then e = p.GetAutoTarget and p:GetAutoTarget() end
			if e ~= f.ent then return nil end
			return M.BossObj.aim(f.run.boss)
		end or nil,
		motion = def.ally and function(id) if f.ally then return allies().motion(f.ply[id]) end; return 0, 0, true end or nil,
		dir = dir,
	})
	if not okRun then
		ent.kh2sora_done = true; ent:Remove(); BossSpawn.release(slot)
		return L("ERROR spawn: %s", tostring(run))
	end
	f.run = run
	for at, p in pairs(def.room_pos or {}) do -- his script's own places of KH2's room, as this fight lies (core/bossgen.lua ROOM_POS)
		for i, v in ipairs({ M.Ring.turned(dir, p[1], p[2], p[3]) }) do M.BdxVM.poke(run.vm, M.BdxVM.WORK + at + 4 * (i - 1), M.BdxVM.f2b(v)) end
	end
	if clock then L("spawn ms modules=%.1f ring+entity+model=%.1f script=%.1f", (t1 - t0) * 1000, (t2 - t1) * 1000, (clock() - t2) * 1000) end
	ent.kh2sora_boss = true
	fight = f
	if run.kin then kin().start(f) end
	if run.ally then
		local okA, errA = pcall(function() allies().make(f) end)
		if not okA then -- the fight goes on without them
			L("no blades: %s", tostring(errA))
			if ally then alliesGone(f) end
			f.ally = nil
		end
	end
	f.placed = placed
	for id, p in pairs(f.ply) do
		if IsValid(p) then
			p:SetNW2Entity("kh2sora_boss", ent) -- plan 3 Task 5
			if endingParts then endingParts.free(p, true) end
			introTell(f, id, p)
			sceneFree(p) -- (the last fight's end scene still runs)
		end
	end
	local miss = M.BdxCall.missing(run.prog)
	L("calls missing=%d%s", #miss, #miss > 0 and (" (" .. table.concat(miss, ", ") .. ": they answer 0)") or "")
	L("fight fighters=%s hp=%d", table.concat(ids, ","), bossHp(run))
	if f.diff ~= M.Difficulty.STANDARD then L("difficulty %s", M.Difficulty.LIST[f.diff + 1].label) end
	local st = soraStats(mode, name)
	if st then
		local max = hpApply(f, ids, st)
		L("soralevel level=%d str=%d def=%d hp=%d max=%d", st.level, st.str, st.def, st.hp, max)
		local worn = M.BossHits.armour_line(BossGen.sora(name, mode), st.def) -- (only for his hits on them)
		if worn then L("%s", worn) end
		if BossGen.sora(name, mode) == "data" then weakHints(ply, f, ids, st, sheetWord(run, 0x18C), BossGen.fight_label(name, mode, tostring(def.label or name))) end -- once per spawn
	end
	for _, id in ipairs(push) do
		local p = byId[id]
		local opp = KH2Sora.DuelOpp and KH2Sora.DuelOpp(p)
		opp = opp and opp:GetPos()
		if stands(p) then putOut(f, p, opp and not M.Ring.inside(ring, opp) and opp or nil) end -- a duel's second to where the first was put (or stands), else each straight out
	end
	glue(f, def)
	local g = def.tables and def.tables.gauge
	if g then f.gauge = { def.start and 0 or g.value or 0, g.max or 0 } end -- (his script tells it only once it changes; with KH2's start scene that is its end, where he empties it: D-BOSS-472)
	own(f, "start")
end

concommand.Add("kh2sora_boss_spawn", function(ply, _, args)
	if not BossSpawn.cooldown(slot, uid(ply), CurTime()) then -- a request within COOLDOWN of this player's last: dropped
		if debug() then L("refused cooldown by=%d", uid(ply)) end
		return
	end
	trySpawn(ply, args[1], args[2] and string.lower(args[2]) or nil)
end)

-- ------------------------------------------------------------------ the fight's hits
-- KH2's start scene still runs in this fight (f.kh2scene; a build without it never has one), for all of them, whoever skipped its pictures (Data Axel plan Task 20)
local function opening(f) return f.kh2scene and f.gfr < f.scene end
--   KH2Sora.BossOpening(p) -> bool   he is a fighter in that scene: nothing hurts him (sv_hurt.lua HurtTake too)
function KH2Sora.BossOpening(p)
	local f = fight
	return f ~= nil and opening(f) and IsValid(p) and p:IsPlayer() and f.ply[p:UserID()] == p and M.BossFight.is_in(f.run.fight, p:UserID()) or false
end
hook.Add("EntityTakeDamage", "kh2sora_boss_opening", function(e) if KH2Sora.BossOpening(e) then return true end end)
-- his script has him out of reach (flag 3: Sephiroth in his warps), or the fight's opening: no attack looks at him (EXE, asked by
-- EXE before the attack is marked used), so what is still there when he is back hits him. An ordinary enemy: MobCanHit
function KH2Sora.BossAway(ent)
	local _, run = bodyOf(ent)
	return run ~= nil and (opening(fight) or M.BossObj.check_flag(run.boss, 3)) or false
end
function KH2Sora.BossCanHit(ply, ent)
	if ent.kh2sora_mob then return KH2Sora.MobCanHit(ply, ent) end
	local b = bodyOf(ent)
	return b ~= nil and not b.nohit and IsValid(ply) and M.BossFight.is_in(fight.run.fight, ply:UserID()) and
		M.BossFight.alive(fight.run.fight, ply:UserID())
end

-- a fighter's body pushed him (sh_move.lua actorPush, server): his share dx, dy (u) goes into his object's next frame, through the
-- ring's wall (EXE -> obj+0xA48). -> bool: he is the boss of the fight
function KH2Sora.BossShove(ent, dx, dy, by)
	local fin = finishing[ent]
	local _, run = nil, nil
	if not fin then _, run = bodyOf(ent) end
	local f = fin and fin.players[by] and fin or run and fight or ent.kh2sora_mob and KH2Sora.MobFight(ent) or nil
	if not (f and f.run and f.ring) then return false end
	if f == fight and opening(f) then return true end -- (he stands where the pictures want him)
	local x0, _, z0 = M.Ring.from_gmod(f.ring, 0, 0, 0)
	local x, _, z = M.Ring.from_gmod(f.ring, dx, dy, 0)
	M.BossObj.shove((run or f.run).boss, x - x0, z - z0)
	return true
end

local function takeHit(ent, ply, row, attack, kh2, boost, ball, atkp)
	local b, run = bodyOf(ent) -- (the struck one of his bodies; run = its view of the fight's)
	if not b then return true end
	if opening(fight) or M.BossObj.check_flag(run.boss, 3) then return true end -- as one who is immune: no spark and no sound of a hit. Flag 3: his script has him out of reach (Sephiroth in his warps; EXE)
	local st = soraStats(fight.mode, fight.name)
	-- task 10 fix 3: his element bytes (DATA enmp, sheet +0x1A8 + atkp Element, +0x1AE; EXE): Data Roxas takes
	-- 25 % of fire / blizzard / thunder and elements 4 / 5 (Story 50 % for 1..4). Fix round 1 (I1): res_el = the row's raw atkp
	-- Element (combatdata.py; element stays 1..3, the Boost's); a gen made before it has element only: 4 / 5 then read byte 0
	local el = row.res_el or row.element or 0
	local a = run.fight.sheet_addr
	local resA = a and M.BossFight.peek8(run.vm, a + 0x1A8 + el) or nil
	local resB = a and M.BossFight.peek8(run.vm, a + 0x1AE) or nil
	local dmg = M.SoraLevel.to_boss(row.power or 0, st, attack, sheetWord(run, 0x18C), row.stat == 1, resA, resB, row.str_add,
		M.BossFight.bounds(run.fight)) -- his own floor and cap: every fighter's hit comes through here
	dmg = M.Difficulty.on_enemy(dmg, fight.diff)
	-- bossboost work: the attacker's element Boost and Combo Boost after the resistance (sv_combat.lua's closure, Strike.boosts;
	-- EXE); str_add above = his Berserk Charge
	local immune = (resA or 100) * (resB or 100) == 0 or nil -- EXE: record flag 4 (BossRun.hit_boss)
	local pre = dmg
	if boost then dmg = boost(dmg) end
	local id = ply:UserID()
	-- karma: DATA atkp RevengeDamage (byte 0x2A; EXE); react: DATA atkp EnemyReaction for the script's damage
	-- trigger (its damage record, EXE); ks1 / ks2: DATA atkp KnockbackStrength1 / 2, his knock-back on a flinch, up / out of a blow (plan 4
	-- Task 1, EXE)
	local hurt = b.balls and b.balls.rows[ball or 0] -- arg: the ball he was hit on picks the flinch (EXE); an old build: 0
	local ok, spared, safe = M.BossRun.hit_boss(run, id, dmg, row.revenge or 0, row.react or 0,
		{ arg = hurt and hurt.arg or 0, ks1 = row.ks1, ks2 = row.ks2, immune = immune, kills = M.BossHits.kills(row), atkp = atkp, h = run.boss.handle }) -- D-BOSS-60
	-- D-BOSS-340: he is heard, beside the Keyblade's own sound and the voice of his hurt motion. An ordinary enemy: sv_mobhit.lua strike
	local cry = (ok or safe) and not immune and M.BossHits.cry(M.BossObj.REACT_GROUP[row.react or 0] or row.react or 0, b.cries or 0)
	if cry and defs[fight.name].seb then
		b.cries = (b.cries or 0) + 1
		queueFx(ent, run, { { "se", defs[fight.name].seb * 1000 + cry, run.boss.pos.x, run.boss.pos.y, run.boss.pos.z } }, CurTime())
	end
	if fight.kin then kin().sync(fight) end -- (his last HP: the struck one leads)
	if safe then -- (range 27 of his motion: no damage)
		if debug() then L("refused by=%d range 27 karma=%.1f", id, run.fight.karma or 0) end
		return immune or safe
	end
	fight.hint = fight.hint or {}
	local hint = M.BossCmd.hint(fight.hint, CurTime(), spared, run.chain_def ~= nil and M.BossFight.spares(run.fight, true))
	if hint then
		for who, p in pairs(fight.ply) do
			if IsValid(p) and not p:IsBot() and M.BossFight.is_in(run.fight, who) then
				net.Start("kh2sora_boss_hint")
				net.WriteUInt(hint, 2)
				NetEnd.to(p)
			end
		end
	end
	if debug() then
		L("hit by=%d dmg=%d (mod %s) hp=%d karma=%.1f%s%s%s", id, dmg, tostring(kh2), bossHp(run), run.fight.karma or 0,
			dmg ~= pre and string.format(" boost=%d", pre) or "", (resA or 100) * (resB or 100) ~= 10000 and string.format(" res=%d/%d el=%d", resA, resB, el) or "",
			spared and " only a finisher beats him" or "")
	end
	return immune
end
function KH2Sora.BossTakeHit(ent, ply, row, attack, kh2, boost, ball, atkp)
	if ent.kh2sora_mob then return KH2Sora.MobTakeHit(ent, ply, row, attack, kh2, boost, ball, atkp) end
	if not bodyOf(ent) then return end
	local f = fight
	local ok, err = pcall(takeHit, ent, ply, row, attack, kh2, boost, ball, atkp)
	if not ok and fight == f then
		L("ERROR %s", tostring(err))
		finish("error")
	end
	return ok and err or nil -- true = immune: sv_combat.lua plays no hit sound / spark; "safe" = nothing hits him now: the sound only
end

-- (header) His box moves with his body too (BossObj.body_off)
local SEEN_SLACK = 0.2 -- s more than his ping (as sv_combat.lua's for a Sora), never over sv_maxunlag: the whole way back, his clock's wait included
-- his client says how far behind it draws the boss (ms; cl_boss.lua: more than its settings tell on a bad line). BossClock.told is the limit
util.AddNetworkString("kh2sora_boss_lag")
net.Receive("kh2sora_boss_lag", function(_, p)
	local s = net.ReadUInt(8) / 1000
	if IsValid(p) then p.kh2sora_bosslag = s end
end)
-- the time ply's client drew him at in its command of that tick | nil
function seenAt(ply, tick)
	if not IsValid(ply) or ply:IsBot() then return nil end
	local T, now = engine.TickInterval(), engine.TickCount()
	tick = math.min(tick, now)
	local host = game.SinglePlayer() or ply:IsListenServerHost()
	local base = M.BossClock.base(T, M.BossClock.rate(ply:GetInfoNum("cl_updaterate", 0), GetConVar("sv_maxupdaterate"), GetConVar("sv_minupdaterate")), host)
	if not host then base = M.BossClock.told(base, ply.kh2sora_bosslag) end
	-- (his own Sora is drawn one tick behind as well: the command's swing meets the boss of that same moment)
	local t = (tick + 1) * T - base
	local unlag = GetConVar("sv_maxunlag")
	if now * T - t > math.min(ply:Ping() / 1000 + SEEN_SLACK, unlag and unlag:GetFloat() or 1) then return nil end
	return t
end
local function recordOf(ent) return ent.kh2sora_mob and KH2Sora.MobFight(ent) or (bodyOf(ent)) end
function KH2Sora.BossSeen(ply, ent, tick)
	local f = recordOf(ent)
	if not f or ent ~= f.ent or not f.hist[1] then return nil end
	local t = seenAt(ply, tick)
	if not t then return nil end
	t = t - M.BossClock.lag(f.send.step)
	local x, y, z, _, e = M.BossClock.at(f.hist, t)
	local p, b, o = ent:GetPos(), e.body or { 0, 0, 0 }, f.body or { 0, 0, 0 }
	if ent.OBBMins and ent.HULL_MIN then -- where the box is on him now, as the caller sees it (the engine's lag compensation may have moved both)
		local m = ent:OBBMins() - ent.HULL_MIN
		o = { m.x, m.y, m.z }
	end
	return Vector(x - p.x + b[1] - o[1], y - p.y + b[2] - o[2], z - p.z + b[3] - o[3])
end
-- where he is hit: the balls on his bones (core/bossbody.lua place; .place = his own place then). Now, or with ply and tick as ply's client
-- drew him in that command. nil = his box is all there is (not the fight's, an old build, a motion without them)
local function seenBack(f, ply, tick) local t = seenAt(ply, tick); return t and t - M.BossClock.lag(f.send.step) end
function KH2Sora.BossBalls(ent, ply, tick)
	local f = recordOf(ent)
	if not f or ent ~= f.ent or not f.balls or not f.hist[1] then return nil end
	local x, y, z, yaw, e = M.BossClock.at(f.hist, ply and tick and seenBack(f, ply, tick) or engine.TickCount() * engine.TickInterval())
	if not e.hurt then return nil end
	local l = M.BossBody.place(f.balls, e.hurt, x, y, z, yaw)
	l.place, l.seen, l.yaw = Vector(x, y, z), e, yaw -- (seen: his record of that moment; an enemy's own guard asks, sv_mobhit.lua MobGuards)
	return l
end
-- the same for a target of core/spells.lua / shots.lua / limitshot.lua hits: t.balls = { { pos, r } .. } KH cm, at = the same in units;
-- kh = the caller's Vector -> KH point. -> t
function KH2Sora.BossTarget(t, kh)
	local l = KH2Sora.BossBalls(t.ent)
	if not l then return t end
	t.balls, t.at = {}, l
	for i, b in ipairs(l) do t.balls[i] = { pos = kh(b), r = M.BossBody.khcm(b.r), tall = b.h and M.BossBody.khcm(b.h) or nil } end
	return t
end
-- the entities a sweep of ply's found, with the boss he fights among them (sv_mob.lua MobNear: the enemies whose body is off their place)
function KH2Sora.BossNear(ply, list)
	if KH2Sora.MobNear then list = KH2Sora.MobNear(ply, list) end
	local b = fight and fight.ent
	if not IsValid(b) or not KH2Sora.BossCanHit(ply, b) then return list end
	if fight.orbs then orbs(fight).add(fight, list) end -- (Shadow Flare's)
	local had = {}
	for _, e in ipairs(list) do had[e] = true end
	if not had[b] then list[#list + 1] = b end
	if fight.kin then kin().each(fight, function(k) if not had[k.ent] and not k.nohit then list[#list + 1] = k.ent end end) end
	return list
end

-- the boss's attack on a fighter (plan 3 Task 4, core/bosshits.lua): the attack's own (Id, SubId) row; KH2 damage from
-- his sheet (Strength, MaxStrength, MinStrength: +0x188 / +0x198 / +0x19C) vs the Sora level's Defense with KH2 armour on
-- (D-BOSS-38, BossHits.worn; EXE),
-- then GMod damage; the row's reaction, knock-back and Type through sv_hurt.lua (KH2Sora.BossAtk bracket: a Type 1 row
-- goes through the Guard; its front test: BossHits.guard_from). A fighter who stopped it (Guard, Reflect, Leaf
-- Bracer, invulnerable frames: .blocked / .refused) is done with that attack (invulnerable frames: a hit for the script, its callback runs, EXE); a stop by a
-- Guard / Reflect / deflect window, the barrier or the bubble reflects a script attack (plan 4 Task 6, report_block).
-- D-BOSS-46: what the struck one shows (EXE): on the ball of his body that was hit (Blade.on_body; who is not Sora: in his box), on the side of the attack, turned from the boss to him, as
-- Sora's own sparks (sv_combat.lua contact). Sent from his feet: each client puts it on him where it draws him
-- off = his invulnerable frames refused it: KH2 asks for the element of a target that takes no hurt (his file has one for EffectOnHit 2)
local function showHit(f, h, p, row, at, off, ent, run) -- ent, run: another body of his has hit
	ent, run = ent or f.ent, run or f.run
	if (row.effect or 0) < 1 then return end
	local o, c = p:GetPos(), at or p:WorldSpaceCenter()
	local q, yaw
	if KH2Sora.IsSora(p) and p.GetYaw then
		local balls = M.Blade.body(p.GetKS_form and p:GetKS_form() or 0, o, p:GetYaw())
		q, yaw = M.Blade.on_body(balls, c, M.Units.khcm_to_u(h.rad or h.r and h.r.shape and h.r.shape.r or 0), ent:GetPos(), o)
	else q, yaw = M.Blade.contact(c, o + p:OBBMins(), o + p:OBBMaxs(), ent:GetPos()) end
	queueFx(ent, run, { { "hit", row.effect, M.BossFight.handle(f.run.fight, h.id), q.x - o.x, q.y - o.y, q.z - o.z, yaw, off } }, f.stamp or CurTime())
end
-- the spark of a parry on fighter id's Keyblade (BossRun.parry's place, boss space), on every client
local function parried(f, id, p, at)
	local o, c = p:GetPos(), Vector(M.Ring.to_gmod(f.ring, at[1], at[2], at[3]))
	queueFx(f.ent, f.run, { { "hit", M.BossFxNet.PARRY, M.BossFight.handle(f.run.fight, id), c.x - o.x, c.y - o.y, c.z - o.z, 0 } }, f.stamp or CurTime())
end
local function hurt(f, h)
	local p = f.ply[h.id]
	if not IsValid(p) then return end
	local run, ent = f.run, f.ent -- whose blow it is
	if f.kin then
		run = M.BossKin.of(run, h.r)
		ent = kin().ent(f, run.boss.handle) or ent
	end
	local tbl = f.run and defs[f.name] and defs[f.name].tables or {}
	local sub = h.sub or (h.r and h.r.sub) or 0 -- a motion window's n-th hit has its own SubId (BossRun.hits)
	local row = M.BossHits.row(tbl.atkp, h.row, sub) or {}
	local st = soraStats(f.mode, f.name)
	local kh2 = M.BossHits.damage(row.power or 0, { str = sheetWord(run, 0x188), max = sheetWord(run, 0x198),
		min = sheetWord(run, 0x19C) }, M.BossHits.worn(BossGen.sora(f.name, f.mode), st and st.def or M.Params.soraDef.value)) -- D-BOSS-38: Defense, general resistance
	kh2 = M.Difficulty.on_player(kh2, f.diff)
	local gmod = M.Damage.to_gmod(kh2, cvScale and cvScale:GetFloat() or 1)
	local sp = h.pos or (h.r and h.r.shape and h.r.shape.pos) -- the touching shape (a motion window has several)
	local at = sp and Vector(M.Ring.to_gmod(f.ring, sp[1], sp[2], sp[3])) or nil
	local dmg = DamageInfo()
	dmg:SetAttacker(ent); dmg:SetInflictor(ent)
	dmg:SetDamageType(DMG_SLASH)
	dmg:SetDamage(gmod)
	dmg:SetDamagePosition(at or p:WorldSpaceCenter())
	local ba = M.BossHits.bracket(ent, row, M.BossHits.guard_from(h.r, at))
	if not (h.r and not h.r.motion) then ba.from, ba.to = pushed(f, p, ent, run) end
	if opening(f) or h.refused or KH2Sora.TownPassing and KH2Sora.TownPassing(p) then ba.refused = true -- as any hit on one whom nothing can hurt now
	else
		KH2Sora.BossAtk = ba
		local ok, err = pcall(p.TakeDamageInfo, p, dmg)
		KH2Sora.BossAtk = nil
		if not ok then L("ERROR hurt: %s", tostring(err)) end
	end
	local stopped = ba.blocked or (ba.refused and "invuln") or nil
	local spark = h.refused and M.BossRun.parry(f.run, h.id, sp) or nil -- his Keyblade's own guard in Sephiroth's Block: the spark of a deflect, no hit's
	if spark then parried(f, h.id, p, spark)
	elseif not ba.blocked then showHit(f, h, p, row, at, ba.refused == true, ent, run) end
	-- a stop (roll invulnerable frames included) marks the attack on him (EXE before the refuse test
	-- EXE: plan 4 Task 6); a Guard / Reflect / deflect / barrier / bubble stop of a script attack reflects it
	-- (EXE, unless the row's RefactSelf is 2: core/bossrun.lua report_block)
	local reflected
	if stopped then reflected = M.BossRun.report_block(f.run, h.r, h.id, h, stopped)
	else M.BossRun.report_hit(f.run, h.r, h.id, h) end
	-- plan 5 Task 7: the row's sound at the fighter, on every client (EXE: also for a hit his invulnerable frames refuse, not for
	-- one he guards); the clients know the id (cl_bosssnd.lua). -1 = none: all of Roxas' rows (DATA 00battle atkp)
	local se = tonumber(row.sound) or -1
	if se >= 0 and (not stopped or stopped == "invuln") then
		local c = p:GetPos()
		queueFx(ent, run, { { "se", se, M.Ring.from_gmod(f.ring, c.x, c.y, c.z) } }, CurTime())
	end
	if debug() then
		L("atk %d row=%d sub=%d kh2=%d gmod=%.1f%s%s", h.id, h.row or -1, sub, kh2, gmod,
			stopped and (" blocked=" .. stopped) or "", reflected and " reflected" or "")
	end
end

-- ------------------------------------------------------------------ reaction commands and the HP bar (plan 3 Task 5)
-- core/bosscmd.lua keeps who has what (core/bossrun.lua decides it: spec rule 8, only the fighter he attacks); here:
--   net "kh2sora_boss_offer" -> one fighter, when his view changed: 5 x UInt(16) (reaction, rows 1..4), bool dim, bool: and a command in Attack's
--     row, UInt(16) cmd, UInt(8) count (BossCmd.attack; cl_bosshud.lua), bool: the sign is not on him who leads but on another body of his or on a ball; then
--   net "kh2sora_boss_mark" -> that fighter, each tick, may get lost: UInt(16) whose, 4 x Float = server time and the sign's place (BossRun.sign_at)
--   net "kh2sora_boss_cmd" <- a fighter's press: UInt(16) cmd, UInt(3) slot (5 = Attack's row) -> BossRun.press (it may come late by his ping; a refusal: debug line only)
--   his strikes on the boss with an attack the fighter owns (Roxas' The End: row 1839, DATA script) -> that fighter's hit
--     on him (takeHit: the row's power vs his Defense, Sora's level; with the Keyblades he holds, a form's second too: EXE,
--     it is in his Strength)
--   the entity's BossHp / BossHpMax each tick (the bar: cl_ehud.lua through cl_bosshud.lua, his fighters only)
-- Logs: "BOSS rc <id> cmd=<n> slot=<n>" (core/bossrun.lua, always); debug: "BOSS offer <id> <rc,t1..t4>", "BOSS press
--   refused <id> cmd=<n> slot=<n> why=<out|none|cmd|nothing>", "BOSS rc hit by=<id> row=<n>"
util.AddNetworkString("kh2sora_boss_offer")
util.AddNetworkString("kh2sora_boss_mark")
util.AddNetworkString("kh2sora_boss_cmd")
util.AddNetworkString("kh2sora_boss_hint") -- UInt(2) BossCmd.HINT_*, once a fight to every fighter still in: cl_bosshud.lua says it
local NO_OFFER = "0,0,0,0,0" -- BossCmd.key of nothing
local function offers(f)
	local run = f.run
	f.offer = f.offer or {}
	for id, p in pairs(f.ply) do
		if IsValid(p) then
			local dim = M.BossRun.barred(run, id)
			local x, y, z, whose = M.BossRun.sign_at(run, id)
			local k = M.BossCmd.key(run.fight, id) .. (dim and ",dim" or "") .. (x and ",at" .. whose or "")
			if (f.offer[id] or NO_OFFER) ~= k then -- a fighter starts with nothing: nothing sent until he has something
				f.offer[id] = k
				net.Start("kh2sora_boss_offer")
				for _, v in ipairs({ M.BossCmd.view(run.fight, id) }) do net.WriteUInt(v, 16) end
				net.WriteBool(dim)
				local cmd, n = M.BossCmd.attack(run.fight, id)
				net.WriteBool(cmd ~= 0)
				if cmd ~= 0 then net.WriteUInt(cmd, 16); net.WriteUInt(math.min(n, 255), 8) end
				net.WriteBool(x ~= nil)
				NetEnd.to(p)
				if debug() then L("offer %d %s", id, k) end
			end
			if x and f.ring then
				x, y, z = M.Ring.to_gmod(f.ring, x, y, z)
				net.Start("kh2sora_boss_mark", true)
				net.WriteUInt(whose, 16)
				for _, v in ipairs({ f.stamp or CurTime(), x, y, z }) do net.WriteFloat(v) end
				NetEnd.to(p)
			end
		end
	end
end
-- the fighter's Reaction Boost on a reaction command's attack (its row says so), after the boss's resistance as sv_combat.lua's closure | nil
local function reactionBoost(f, row)
	local up = M.SoraLevel.reaction_up(soraStats(f.mode, f.name))
	return up > 0 and function(k) return (M.Support.boost(k, row.boost, 0, { comboUp = 0, airComboUp = 0, reactionUp = up })) end or nil
end
local function strikeBoss(f, s)
	local p = f.ply[s.id]
	if not IsValid(p) then return end
	local tbl = defs[f.name] and defs[f.name].tables or {}
	local row = M.BossHits.row(tbl.atkp, s.row, s.sub or 0) or {}
	if debug() then L("rc hit by=%d row=%s", s.id, tostring(s.row)) end
	local held = KH2Sora.HeldAttack and KH2Sora.HeldAttack(p) or nil
	takeHit(f.kin and s.h and kin().ent(f, s.h) or f.ent, p, row, held, "rc", reactionBoost(f, row), nil, s.row)
end
-- his own Keyblades hit him for the winner, or (no h.hand) the blade a held fighter throws in his capture motion (BossRun.capture_hits): that
-- player's hit, with the Attack of the Keyblade he holds (KH2: his sheet, the attack's owner)
-- balls = where he is hit now (ballsKH), h.ball one of them | nil: a build without them
local function allyHit(f, h, balls, target, run) -- target, run: another of his bodies
	target, run = target or f.ent, run or f.run
	local p = f.ply[h.id]
	if not IsValid(p) then return end
	local row = M.BossHits.row(defs[f.name] and defs[f.name].tables.atkp, h.row, h.sub) or {}
	local held = KH2Sora.HeldAttack and KH2Sora.HeldAttack(p) or nil
	if debug() then L("%s hit by=%d row=%d %s", h.hand and "ally" or "blade", h.id, h.row, tostring(h.hand or h.ball)) end
	local immune = takeHit(target, p, row, held, h.hand and "ally" or "blade", reactionBoost(f, row), h.ball, h.row)
	if h.hand and not immune then allies().show(f, h, row, p) end
	if not h.hand and not immune and KH2Sora.SoundSrv then -- the blade's hit: its row's sound from the bank of the Keyblade that flies (EXE),
		-- and its spark where a swing's would be (EXE; sv_combat.lua contact)
		local c, ent, at, yaw, rel, ball = Vector(M.Ring.to_gmod(f.ring, h.pos[1], h.pos[2], h.pos[3])), target, nil, nil, nil, nil
		if KH2Sora.HitContact then
			local b, l = balls and balls[h.ball or 0], nil
			if b then
				local x, y, z = M.Ring.to_gmod(f.ring, b.x, b.y, b.z)
				local o = run.boss.pos
				l = { place = Vector(M.Ring.to_gmod(f.ring, o.x, o.y, o.z)), [h.ball] = { x = x, y = y, z = z, r = M.Units.khcm_to_u(b.r) } }
			end
			at, yaw, rel, ball = KH2Sora.HitContact(p, "boss", c, ent:GetPos() + ent:OBBMins(), ent:GetPos() + ent:OBBMaxs(), ent, l, h.ball)
		end
		local own = h.body and f.kin and kin().ent(f, h.body)
		if own then -- it is what his own thing does that this fighter swings (Saix's claymore): shown out of ITS file, with its sound, not as the Keyblade's (EXE: the attack's
			-- owner; DATA rows 1223, 1301, 1302: sound -1, EffectOnHit 5 and 6 = the black ball with the white rim, FOOTAGE AP 441.2 to 443.9 s)
			local o, q = ent:GetPos(), at or c
			if (row.effect or 0) > 0 then queueFx(own, f.run, { { "hit", row.effect, ent, q.x - o.x, q.y - o.y, q.z - o.z, yaw or 0, false } }, f.stamp or CurTime()) end
			return
		end
		KH2Sora.SoundSrv.hit(c, row, true, p, h.row, at, nil, yaw, rel, ball)
	end
end
-- a Shadow Flare orb that this fighter hit or guarded away meets him (BossRun.thrown_hits): that player's hit, with what the row shows from HIS effects (his script: attack_set_obj_pax)
-- The wave of Xaldin's Jump is such a hit too, but there his script names the fighter: Sora's own file has no element for its EffectOnHit 2 (DATA P_EX100.a.us: only 1), so nothing shows (D-BOSS-645)
local function throwHit(f, h)
	local p, ent = f.ply[h.id], f.ent
	if not IsValid(p) then return end
	local row = M.BossHits.row(defs[f.name] and defs[f.name].tables.atkp, h.row, h.sub) or {}
	if takeHit(ent, p, row, KH2Sora.HeldAttack and KH2Sora.HeldAttack(p) or nil, "orb", nil, h.ball, h.row) or (row.effect or 0) < 1 then return end
	if h.r and h.r.pax and M.BossFight.id_of(f.run.fight, h.r.pax) then return end
	local o, c = ent:GetPos(), Vector(M.Ring.to_gmod(f.ring, h.pos[1], h.pos[2], h.pos[3]))
	local from = p:GetPos()
	queueFx(ent, f.run, { { "hit", row.effect, f.run.boss.handle, c.x - o.x, c.y - o.y, c.z - o.z, math.deg(math.atan2(o.y - from.y, o.x - from.x)), false } }, f.stamp or CurTime())
end
-- where he is hit in this KH2 frame, boss space (KH2 cm)
local function ballsKH(f, pose, run)
	if not (f.balls and pose) then return nil end
	local o, out = (run or f.run).boss, {}
	local face = M.BossObj.facing(o)
	local s, c = math.sin(face), math.cos(face)
	for i, r in ipairs(f.balls.rows) do
		local l, u, a = pose[i * 3 - 2], pose[i * 3 - 1], pose[i * 3]
		out[i] = { x = o.pos.x + a * s - l * c, y = o.pos.y - u, z = o.pos.z + a * c + l * s, r = r.r }
	end
	return out
end
function hpVars(f)
	local ent, run = f.ent, f.run
	if not (IsValid(ent) and ent.SetBossHp) then return end
	local hp, a = bossHp(run), run.fight.sheet_addr
	local max = a and M.BdxVM.peek(run.vm, a + 4) or 0 -- the sheet's row 0 max (BossFight.set_sheet)
	if ent:GetBossHp() ~= hp then ent:SetBossHp(hp) end
	if ent:GetBossHpMax() ~= max then ent:SetBossHpMax(max) end
	local g = f.gauge -- (told in hundredths: his script adds parts of one)
	if g and ent.SetGauge then
		local v, m = math.floor(g[1] * 100 + 0.5), math.floor(g[2] * 100 + 0.5)
		if ent:GetGauge() ~= v then ent:SetGauge(v) end
		if ent:GetGaugeMax() ~= m then ent:SetGaugeMax(m) end
	end
end
net.Receive("kh2sora_boss_cmd", function(_, p)
	local cmd, sl = net.ReadUInt(16), net.ReadUInt(3)
	if KH2Sora.MobPress and IsValid(p) and not KH2Sora.BossFighter(p) then return KH2Sora.MobPress(p, cmd, sl) end -- (an ordinary enemy's)
	local f = fight
	if not (on() and f and M and IsValid(p)) then return end
	local id = p:UserID()
	-- (what he pressed was on his screen: it counts by his moment, D-BOSS-94)
	local ok, res, why = pcall(M.BossRun.press, f.run, id, cmd, sl, M.BossCmd.late_frames(p:Ping() / 1000))
	if not ok then
		L("ERROR %s", tostring(res))
		if fight == f then finish("error") end
		return
	end
	if not res and debug() then L("press refused %d cmd=%d slot=%d why=%s", id, cmd, sl, tostring(why)) end
end)

-- ------------------------------------------------------------------ fighters and the ring, each tick
local BODY_STEP = 2 -- u: the hurtbox follows his drawn body in steps of this (ours)
local CTX_EVERY = 300 -- KH2 frames (5 s) between two "BOSS ctx" lines (ours, debug only)
local MARGIN = 96 -- u past the edge = he left the ring (noclip, a teleport): out "ring" (ours)
local function fighters(f)
	local run = f.run
	for id, p in pairs(f.ply) do
		if M.BossFight.is_in(run.fight, id) then
			if not IsValid(p) then outOne(id, "left")
			elseif not p:Alive() then outOne(id, "dead")
			elseif not KH2Sora.IsSora(p) then outOne(id, "model")
			else
				local q = p:GetPos()
				local dx, dy = q.x - f.ring.x, q.y - f.ring.y
				local d = math.sqrt(dx * dx + dy * dy)
				if f.def.hangs and f.hold and f.hold[id] then -- (Warp Snipe: his script may put him past the edge, on a small ring above all; hangEnd brings him back)
				elseif d > f.ring.r + MARGIN then outOne(id, "ring")
				elseif d > f.ring.r then
					-- (a net since bosstarget: sh_move.lua ends his own steps on the edge; this is for what else moves him)
					p:SetPos(KH2Sora.RingClamp(f.ring, q, q)) -- the wall (D-BOSS-14: a pull back, KH2's room has walls)
					-- stop running into it (ours): a player's SetVelocity ADDS, so add minus the outward part of his velocity;
					-- along the wall and back inward stay as they are
					local v = p:GetVelocity()
					local nx, ny = dx / d, dy / d
					local out = v.x * nx + v.y * ny
					if out > 0 then p:SetVelocity(Vector(-nx * out, -ny * out, 0)) end
				end
			end
		end
	end
	for _, p in ipairs(player.GetAll()) do
		if not f.ply[p:UserID()] or not M.BossFight.is_in(run.fight, p:UserID()) then
			if stands(p) then putOut(f, p) end
		end
	end
end

-- plan 3 Task 7: the sync probe (kh2sora_debug_boss 1; tools/actor_sync.py): every half second of server time the frame
-- of his drawn record and his place at that time ("kh2sora: ACTOR side=sv ..."; each client draws its own side, cl_boss.lua)
local PROBE_STEP = 0.5 -- s (the summon spike's)
-- Both sides ask their own history of his KH2 frames at the mark itself, so the places agree to rounding (tools/actor_sync.py BOSS_UNITS)
local function probe(ent, f)
	local t, last = CurTime(), f.probe
	local mk = last and M.AClock.mark(last.t, t, PROBE_STEP)
	if mk then
		local r -- (a record's start is up to a KH2 frame ahead of the tick that made it: the newest one that has begun at the mark)
		for _, c in ipairs({ f.drawrec or false, last.rec or false, last.old or false }) do if c and c.start <= mk then r = c break end end
		local x, y, z = M.BossClock.at(f.hist, mk)
		local line = r and x and M.BossDraw.probe("sv", ent:EntIndex(), f.run.boss.def, r, mk, x, y, z)
		if line then KH2Sora.Log("%s", line) end
	end
	f.probe = { t = t, rec = f.drawrec, old = last and (last.rec ~= f.drawrec and last.rec or last.old) or nil }
end

-- one call into his script or his hits, in which no fighter is moved: each place is read once. After it (hits, holds, pushes) they are read anew
local steps = 0
local function steady(f, fn, run)
	steps = steps + 1
	f.step = steps
	local ok, r = pcall(fn, run)
	f.step = nil
	if not ok then error(r, 0) end
	return r
end

local dbgAct -- (debug: below)
-- with a lead the scene begins so long after his script's first frame (at ft). The engine lets a new entity think only some ticks after it was made (measured in seven recordings: 0.1 s), so
-- the time told at the spawn was a guess; all screens are still black
local function introFrom(f, ft)
	local t = ft + f.def.lead / M.Clock.GFR_PER_SECOND
	if math.abs(t - f.introAt) < 1e-3 then return end
	f.introAt = t
	for id, p in pairs(f.ply) do if IsValid(p) and p:GetNW2Float("kh2sora_introt", 0) ~= 0 then introTell(f, id, p) end end
end
-- One body's KH2 frame (run = the fight's, or its view of it), at server time ft: its fade, its place, its drawn motion. b = f for the one who leads, else its record (sv_bosskin.lua)
function bodyFrame(f, b, run, ft)
	local ent, o, was = b.ent, run.boss, b.frame
	if not IsValid(ent) then return end
	sendFade(ent, o, ft)
	-- fix round 2: his move per KH2 frame (not per server tick: a 33-tick server runs 2 frames a tick): the warp test
	-- (more than WARP_U in ONE frame), the facing snap (D-BOSS-25: set_dir / xyzrot, EXE: instant;
	-- turn_dir steps 8 deg at most, EXE)
	local p = placeOf(f.ring, o)
	local warped, snapped, e = sendPlace(ent, b.send, b.hist, ft, p, was)
	e.body = { M.BossRun.body_gmod(M.BossObj.body_off(o)) }
	e.hurt = b.balls and M.BossBody.frame(b.balls, o) or nil
	b.pose3 = e.hurt
	b.fromPos, b.fromYaw = not warped and was or nil, not snapped and was and was[4] or nil -- (no way in between)
	b.frame = p
	-- the drawn motion (Task 3): a new record only when it changed; its time = this frame's server time
	local rec = M.BossDraw.anchor(o.def, b.drawrec, M.BossDraw.now(o), ft)
	if rec then b.drawrec, b.drawnew = rec, true end
end
-- .. and what the engine needs of it, once a tick
function bodyTick(f, b, run)
	local ent, o, r = b.ent, run.boss, b.drawrec
	if b.drawnew and r and ent.SetMSlot then
		b.drawnew = false
		setRec(ent, r)
		if f.pose == r then r.sent = true end
		if debug() then
			L("motion slot=%d set=%d f0=%.1f speed=%.2f blend=%g t=%.3f%s", r.slot, r.set, r.f0, r.speed, r.blend or 0, r.start, b ~= f and " body=" .. b.n or "")
		end
	end
	local x, y, z = M.Ring.to_gmod(f.ring, o.pos.x, o.pos.y, o.pos.z)
	local yaw = M.BossRun.gmod_yaw(M.BossObj.facing(o))
	do -- anim fix 5
		local a, fp, fy = f.clock.frac, b.fromPos, b.fromYaw
		if fp then x, y, z = fp[1] + (x - fp[1]) * a, fp[2] + (y - fp[2]) * a, fp[3] + (z - fp[3]) * a end
		if fy then yaw = fy + M.BossDraw.yaw_delta(fy, yaw) * a end
	end
	local bits = M.BossObj.body_bits(o)
	if opening(f) then bits = bit.bor(bits, Actor.FIXED) end -- nobody moves him off his place: who skipped and walks into him takes the whole push himself
	if b.always then bits = bit.bor(bits, b.always) end
	if ent.kh2sora_done then bits = bit.bor(bits, Actor.NOLOCK, Actor.NOAUTO, Actor.NOBODY) end -- (he has won: leave)
	if bits ~= b.bits and ent.SetBodyBits then
		b.bits = bits
		ent:SetBodyBits(bits)
		if debug() then L("body bits=%d", bits) end
	end
	o.warped = false
	ent:SetPos(Vector(x, y, z))
	ent:SetAngles(Angle(0, yaw, 0))
	if b == f and debug() then probe(ent, f) end
	-- plan 3 Task 4 carry 1: his hurtbox where his body is drawn (bone 0 inside the pose: p242 goes 27 m up, KH2 draws it
	-- so; BossObj.body_off), moved only when it changed by more than BODY_STEP
	local ox, oy, oz = M.BossRun.body_gmod(M.BossObj.body_off(o))
	local lo = b.body
	if ent.HULL_MIN and (not lo or math.abs(lo[1] - ox) + math.abs(lo[2] - oy) + math.abs(lo[3] - oz) > BODY_STEP) then
		b.body = { ox, oy, oz }
		local d = Vector(ox, oy, oz)
		ent:SetCollisionBounds(ent.HULL_MIN + d, ent.HULL_MAX + d)
	end
end

-- D-BOSS-604: his arrival, before his script's first frame; after it all to the start scene's places
local function arrival(ent, f)
	local st = M.BossRun.state(f.run)
	if st ~= "on" then return finish(st) end
	hpVars(f)
	if not ending().wait(ent, f, CurTime()) then return flushEvents(ent) end
	flushEvents(ent)
	local ids = {}
	for id in pairs(f.ply) do if M.BossFight.is_in(f.run.fight, id) then ids[#ids + 1] = id end end
	table.sort(ids)
	f.placed = openingPlaces(f, ids, f.lead, f.def.start_at, f.dir)
	f.introAt = CurTime() + (f.def.lead or 0) / M.Clock.GFR_PER_SECOND
	for _, id in ipairs(ids) do introTell(f, id, f.ply[id]) end
end

local function think(ent, f)
	local run = f.run
	fighters(f)
	if f.arrive then return arrival(ent, f) end
	M.BossRun.begin_tick(run)
	local n = M.BossRun.due(f.clock, FrameTime())
	local now = CurTime()
	-- anim fix 5: his place and his pose at the same moment. A tick lies between two KH2 frames: he is sent part of the way of
	-- the last frame (f.clock.frac of it: never past it, a stop or a turn would overshoot), and every stamp below (pose,
	-- warp, snap, effects, screen, holds) is one frame later, so what a tick shows is where he was at the time the pose
	-- clock has then. Not across a warp or a snap. His object and his hits stay on whole frames; the clients get those (sendPlace)
	local ONE = 1 / M.Clock.GFR_PER_SECOND
	for i = 1, n do
		local ft = now - (f.clock.frac + n - i) * ONE + ONE -- this KH2 frame's server time
		f.stamp = ft
		-- Task 7 pre-live 1a / 1b: a hit through KH2Sora.BossTakeHit took his HP to 0 between two thinks: the finish
		-- starts now, no frame of his runs after HP 0 (core/bossrun.lua)
		local st0 = M.BossRun.state(run)
		if st0 == "won" then return finish("won", " by=" .. tostring(run.fight.finisher)) end
		f.gfr = run.frames
		if f.gfr == 0 and f.def.lead then introFrom(f, ft) end
		local evs = steady(f, M.BossRun.frame, run)
		local first = run.boss.handle
		local all = f.kin and kin().frame(f, evs, ft) or { { h = first, evs = evs or {} } }
		ent = f.ent -- (another of his bodies may lead now)
		sendEvents(ent, run, evs, ft) -- plan 5 Task 4: stamped with it
		ownEvents(f, all, ft)
		evs = flat(all)
		floorFrame(f, ft)
		pullFrame(f, ft, ONE)
		if run.orbs.n > 0 then orbs(f).frame(f, ft) end
		for _, e in ipairs(evs or {}) do -- plan 4 Task 7b: the screen fades of this frame, for the held fighter's screen
			if e[1] == "screen" then
				f.white = f.white or {}
				f.white[#f.white + 1] = { e[2], ft, e[3] or 0, who = e.who } -- (who: that fighter's alone)
			elseif e[1] == "camera" and M.BossCmd.CAM_WHITE[e[2]] then -- (his camera motion's own)
				local w = M.BossCmd.CAM_WHITE[e[2]]
				f.white = f.white or {}
				f.white[#f.white + 1] = { "whitein", ft + w[1] * ONE, w[2] }
			end
		end
		bodyFrame(f, f, run, ft)
		holdMarks(f, ft)
		camMarks(f, evs, ft)
		if f.pose then f.drawrec, f.drawnew = f.pose, f.pose.sent ~= true end
		for _, h in ipairs(steady(f, M.BossRun.hits, run)) do hurt(f, h) end
		for _, s in ipairs(M.BossRun.sparks(run)) do
			local p = f.ply[s.id]
			if IsValid(p) then parried(f, s.id, p, s.at) end
		end
		fated(f, evs)
		for _, s in ipairs(M.BossRun.boss_strikes(run)) do strikeBoss(f, s) end -- plan 3 Task 5
		local blade = M.BossRun.blade_held(run)
		local swings = f.ally and M.BossRun.ally_swings(run) -- his Keyblades fight for somebody now (core/bossally.lua)
		local thrown = M.BossRun.thrown(run) -- an orb that a fighter sent back
		local balls = (swings or blade or thrown) and ballsKH(f, f.pose3) or nil -- (one table for all)
		if f.ally then for _, h in ipairs(allies().frame(f, ft, balls)) do allyHit(f, h) end end
		if blade then
			for _, h in ipairs(M.BossRun.capture_hits(run, balls)) do allyHit(f, h, balls) end
			if f.kin then
				kin().each(f, function(b, V)
					if b.nohit then return end
					local l = ballsKH(b, b.pose3, V)
					for _, h in ipairs(M.BossRun.capture_hits(V, l, b.h)) do allyHit(f, h, l, b.ent, V) end
				end)
			end
		end
		if thrown then for _, h in ipairs(M.BossRun.thrown_hits(run, balls)) do throwHit(f, h) end end
		own(f, "frame", ft)
		if fight ~= f then return end -- (his own file ended it)
		M.BossRun.end_frame(run)
		-- the live context count now and then (Task 7 watch-list: a wait loop must not grow the threads; debug only)
		f.frames = (f.frames or 0) + 1
		if f.frames % CTX_EVERY == 0 and debug() then
			local bp = run.boss.pos
			local gx, gy = M.Ring.to_gmod(f.ring, bp.x, bp.y, bp.z)
			L("ctx frame=%d threads=%d act=%d free=%d boss=%.0f,%.0f", f.frames, #run.vm.threads, run.boss.act_th and 1 or 0,
				#(run.vm.free or {}), gx, gy)
		end
		local st = M.BossRun.state(run)
		if st ~= "on" then
			if st == "won" then return finish("won", " by=" .. tostring(run.fight.finisher)) end
			return finish(st)
		end
	end
	if f.dbgAct and not M.BossObj.is_air(run.boss) then dbgAct(f, f.dbgAct); f.dbgAct = nil end
	ent = f.ent
	flushEvents(ent)
	if f.kin then kin().tick(f) end
	if f.ally then allies().tick(f) end
	if f.orbs then orbs(f).tick(f) end
	offers(f)
	holds(f) -- plan 4 Task 7
	hpVars(f)
	bodyTick(f, f, run)
	own(f, "tick")
end

-- fix 1: an error anywhere in a tick (an engine call, a fighter check) ends the fight with ONE line, instead of
-- raising every tick with the slot held
function KH2Sora.BossThink(ent)
	if finishing[ent] then -- plan 3 Task 6: a beaten boss's body in the finish scene
		local ok, err = pcall(finishTick, ent)
		if not ok then L("ERROR finish: %s", tostring(err)); sceneOver(ent); ent:Remove() end
		return
	end
	if endingParts and endingParts.on[ent] then -- D-BOSS-604: his farewell
		local ok, err = pcall(endingParts.think, ent)
		if not ok then L("ERROR farewell: %s", tostring(err)); endingParts.over(ent); ent:Remove() end
		return
	end
	if leave.on[ent] then
		local ok, err = pcall(leave.tick, ent)
		if not ok then L("ERROR leave: %s", tostring(err)); leave.stop(ent, "error") end
		return
	end
	if kinParts and kinParts.gone(ent) then return end -- (one of his bodies that has left)
	local f = fight
	if not f then return end
	if f.kin then -- (whichever of his bodies thinks first in this tick)
		if not f.kin.ents[ent] or f.ran == CurTime() then return end
		f.ran, ent = CurTime(), f.ent
	elseif ent ~= f.ent then return end
	if not on() then return finish("removed (switch off)") end
	local ok, err = pcall(think, ent, f)
	if not ok and fight == f then
		L("ERROR %s", tostring(err))
		finish("error")
	end
	ent = f.ent
	if ent and (finishing[ent] or leave.on[ent]) then return KH2Sora.BossThink(ent) end -- beaten in this tick: the scene's frames of the rest of it
end

-- a hook error must not cut GMod's hook chain for other addons: guarded like the other paths (one line, fight ends)
local function guardedOut(p, why)
	if not (fight and IsValid(p)) then return end
	local f = fight
	local ok, err = pcall(function() outOne(p:UserID(), why) end)
	if not ok then
		L("ERROR %s", tostring(err))
		if fight == f then finish("error") end
	end
end
hook.Add("PlayerDeath", "kh2sora_boss", function(p) guardedOut(p, "dead") end)
-- sv_soradown.lua (D-BOSS-80): is he a fighter still in -> his boss's name | nil; he is beaten: out, as if dead
function KH2Sora.BossFighter(p)
	return fight and fight.run and M and M.BossFight.is_in(fight.run.fight, p:UserID()) and fight.name or nil
end
-- sv_magic.lua: a fighter's own Magic at the fight's level, for what his Cure heals | nil: no fighter, or a build without the levels
function KH2Sora.BossMagic(p)
	local st = KH2Sora.BossFighter(p) and soraStats(fight.mode, fight.name)
	return st and st.mag or nil
end
-- sv_hurt.lua: the health that is KH2's 1 HP for a fighter still in a fight with a burning floor, which leaves him that much | nil: everybody else
function KH2Sora.BossOneHp(p)
	local run = fight and fight.run
	return run and run.floor_def and M.BossFight.is_in(run.fight, p:UserID()) and M.BossFloor.one(hpScale()) or nil
end
function KH2Sora.BossDown(p)
	if fight then fight.downid = p:UserID() end
	guardedOut(p, "dead")
	local f = fight
	local on = f and IsValid(f.ent) and BossGen.LOOKS_ON[f.name] and f.ply[p:UserID()] == p and M.BossFight.state(f.run.fight) == "on"
	p:SetNW2Entity("kh2sora_fallen", on and f.ent or NULL)
end
-- KH2Sora.BossLies(p) -> z | nil   sv_float.lua, at GMod's death of one who was beaten: the height of the arena's floor (u) while the others fight on, or have won since. All of them
-- beaten meanwhile: nil, as for one player alone (KH2: he hangs where he was struck, D-BOSS-80)
function KH2Sora.BossLies(p)
	local e = KH2Sora.BossFallen and KH2Sora.BossFallen(p)
	if not e then return nil end
	-- (D-BOSS-689: he looks on until that boss is gone; before, the first of two beaten within seconds saw the map while the boss stood there still)
	if leave.on[e] or fight and M.BossFight.state(fight.run.fight) == "lost" then return nil end
	local _, _, z = M.Ring.of(e)
	return z
end
-- who looks on sees from beside his friends (cl_follow.lua), not from where he lies: what is near them has to reach his client
hook.Add("SetupPlayerVisibility", "kh2sora_boss_fallen", function(p)
	local f = fight
	if not f or not f.ply or p:Alive() or not (KH2Sora.BossFallen and KH2Sora.BossFallen(p)) then return end
	for _, o in pairs(f.ply) do if o ~= p and IsValid(o) and o:Alive() then AddOriginToPVS(o:GetPos() + Vector(0, 0, 40)) end end
end)
hook.Add("PlayerSpawn", "kh2sora_boss_fallen", function(p) if p.SetNW2Entity and KH2Sora.BossFallen and KH2Sora.BossFallen(p) then p:SetNW2Entity("kh2sora_fallen", NULL) end end)
hook.Add("PlayerDisconnected", "kh2sora_boss", function(p) guardedOut(p, "left") end)
-- by his own word, in the dark (sv_bossleave.lua): out, at rest, outside the ring. The last one: over for all, without a scene
local function quit(p)
	local f = fight
	if not KH2Sora.BossFighter(p) then return end
	guardedOut(p, "quit")
	if fight ~= f then return end
	local lost = M.BossFight.state(f.run.fight) == "lost"
	if lost then finish("quit") end
	if KH2Sora.TownBring then KH2Sora.TownBring(p, p:GetPos(), p:EyeAngles().y) end
	if not lost then putOut(f, p) end
end
include("kh2sora/sv_bossleave.lua")({ slot = slot, out = quit, admin = isAdmin, uid = uid, say = say, log = L, debug = debug, fight = function() return fight end,
	isin = function(p) return KH2Sora.BossFighter(p) ~= nil end,
	fighters = function()
		local out = {}
		for id, p in pairs(fight.ply) do if IsValid(p) and M.BossFight.is_in(fight.run.fight, id) then out[#out + 1] = p end end
		return out
	end })
-- the entity went away some other way (cleanup, remover tool): the fight ends with it
hook.Add("EntityRemoved", "kh2sora_boss", function(e)
	if finishing[e] then sceneOver(e) end
	if endingParts then endingParts.over(e) end
	if fight and (e == fight.ent or fight.kin and fight.kin.ents[e]) and not e.kh2sora_done then
		if e == fight.ent then fight.ent = nil end
		finish("left", " (entity removed)")
	end
end)
for name, cvar in pairs(BossGen.FEATURE) do
	cvars.AddChangeCallback(cvar, function(_, _, new)
		switched[name] = tonumber(new) == 1
		if switched[name] and on() then registerGen() end
		publish()
		if not switched[name] then -- nothing of him stays, as with the main switch below
			if fight and fight.name == name then finish("removed (switch off)") end
			finishClear(name)
			leave.clear("off", name)
		end
	end, "kh2sora_boss")
end
cvars.AddChangeCallback("kh2sora_feature_bosses", function(_, _, new)
	if tonumber(new) == 1 then registerGen() end
	if tonumber(new) ~= 1 then
		L("off")
		if fight then finish("removed (switch off)") end
		finishClear()
		leave.clear("off")
	end
end, "kh2sora_boss")

-- ------------------------------------------------------------------ debug (kh2sora_debug_tools 1, host only)
local function tools(ply, name)
	if not (cvTools and cvTools:GetBool()) then return L("ERROR %s refused: kh2sora_debug_tools is 0", name) end
	if IsValid(ply) and not (game.SinglePlayer() or ply:IsListenServerHost()) then return L("ERROR %s refused: host only", name) end
	return true
end
local function whoIs(s)
	if not s then return nil end
	if s == "host" then return player.GetHumans()[1] end
	local h = s:match("^human(%d+)$")
	if h then return player.GetHumans()[tonumber(h)] end
	local b = s:match("^bot(%d+)$")
	if b then return player.GetBots()[tonumber(b)] end
	local id = tonumber(s)
	return id and Player(id) or nil
end

concommand.Add("kh2sora_dbg_boss_testscript", function(ply)
	if not tools(ply, "kh2sora_dbg_boss_testscript") then return end
	local BossTest = need("kh2sora/core/bosstest.lua")
	KH2Sora.BossRegister("test", BossTest.def())
end)
concommand.Add("kh2sora_dbg_boss_spawn_as", function(ply, _, args)
	if not tools(ply, "kh2sora_dbg_boss_spawn_as") then return end
	local p = whoIs(args[1])
	if not IsValid(p) then return L("ERROR usage: kh2sora_dbg_boss_spawn_as <host|humanN|botN|userid> <name> <story|data>") end
	trySpawn(p, args[2], args[3] and string.lower(args[3]) or nil)
end)
concommand.Add("kh2sora_dbg_boss_pose", function(ply, _, args)
	if not tools(ply, "kh2sora_dbg_boss_pose") then return end
	if not fight then return L("no fight") end
	if args[1] == "off" then fight.pose = nil; fight.drawrec = nil; return L("pose off") end
	local slot = tonumber(args[1])
	if not slot then return L("ERROR usage: kh2sora_dbg_boss_pose <slot> [set 1|161] [frame] [speed] | off") end
	fight.pose = { slot = slot, set = tonumber(args[2]) or 1, start = CurTime(), f0 = tonumber(args[3]) or 0,
		speed = tonumber(args[4]) or 0 }
	L("pose slot=%d set=%d f0=%.1f speed=%.2f", slot, fight.pose.set, fight.pose.f0, fight.pose.speed)
end)
-- Task 7 live tools: his HP on his sheet (n, or n% of his max; at least 1, so the kill stays a fighter's hit: the act
-- "dead" and the finish run as in play), and an act of his table by the engine's own start (BossObj.act_engine)
concommand.Add("kh2sora_dbg_boss_hp", function(ply, _, args)
	if not tools(ply, "kh2sora_dbg_boss_hp") then return end
	if not fight then return L("no fight") end
	local run = fight.run
	local a = run.fight.sheet_addr
	if not a then return L("ERROR kh2sora_dbg_boss_hp: no sheet") end
	local max = M.BdxVM.peek(run.vm, a + 4) or 0
	local s = tostring(args[1] or "")
	local pct = s:match("^(%d+%.?%d*)%%$")
	local hp = pct and math.floor(max * tonumber(pct) / 100) or tonumber(s)
	if not hp then return L("ERROR usage: kh2sora_dbg_boss_hp <hp|pct%>") end
	hp = math.max(1, math.min(math.floor(hp), max))
	M.BdxVM.poke(run.vm, a, hp)
	L("dbg hp=%d/%d", hp, max)
end)
dbgAct = function(f, name) L("dbg act %s ok=%s", name, tostring(M.BossObj.act_engine(f.run.boss, name))) end
concommand.Add("kh2sora_dbg_boss_act", function(ply, _, args)
	if not tools(ply, "kh2sora_dbg_boss_act") then return end
	if not fight then return L("no fight") end
	local name = tostring(args[1] or "")
	-- fix round 1 (M1): in the air it waits for his landing (an act cut in there could leave him hanging)
	if M.BossObj.is_air(fight.run.boss) then
		fight.dbgAct = name
		return L("dbg act %s waits (in the air)", name)
	end
	dbgAct(fight, name)
end)
-- a fighter's hit on him through the hook path (KH2Sora.BossTakeHit, as sv_combat.lua's Keyblade hit): an atkp-like
-- row of that Power (default 100), RevengeDamage (karma, default 0) and EnemyReaction (react, default 0 = none; plan 4
-- Task 1: 3 = a flinch, 4 = a blow, so the hit reaction path runs live; Task 7: a kill or the shared karma meter without
-- chasing him)
concommand.Add("kh2sora_dbg_boss_hit", function(ply, _, args)
	if not tools(ply, "kh2sora_dbg_boss_hit") then return end
	if not fight then return L("no fight") end
	local p = whoIs(args[1])
	if not IsValid(p) then return L("ERROR usage: kh2sora_dbg_boss_hit <host|humanN|botN|userid> [power] [karma] [react]") end
	local power, karma, react = tonumber(args[2]) or 100, tonumber(args[3]) or 0, tonumber(args[4]) or 0
	L("dbg hit by=%d power=%d karma=%g react=%d", p:UserID(), power, karma, react)
	KH2Sora.BossTakeHit(fight.ent, p, { power = power, revenge = karma, react = react }, nil, "dbg")
end)
-- a fighter presses the row he is offered now (slot 0 = the reaction command, 1..4 = the menu rows), as his client's net
-- "kh2sora_boss_cmd" (Task 7: The End from a remote client in a live file); who = "offered": whoever has a real command
-- in that slot now
local function inSlot(id, sl)
	if sl == M.BossCmd.ATTACK then return (M.BossCmd.attack(fight.run.fight, id)) end
	return select(sl + 1, M.BossCmd.view(fight.run.fight, id)) or 0
end
concommand.Add("kh2sora_dbg_boss_press_as", function(ply, _, args)
	if not tools(ply, "kh2sora_dbg_boss_press_as") then return end
	if not fight then return L("no fight") end
	local sl = tonumber(args[2] or "")
	if not sl or sl < 0 or sl > 5 then return L("ERROR usage: kh2sora_dbg_boss_press_as <who|offered> <slot 0..5>") end
	local p
	if args[1] == "offered" then -- the fighter who has a real command (not 0, not a "nothing" row) in that slot now
		for id, q in pairs(fight.ply) do
			local c = inSlot(id, sl)
			if c ~= 0 and not M.BossCmd.NOTHING[c] then p = q end
		end
		if not IsValid(p) then return L("dbg press offered slot=%d: nobody", sl) end
	else
		p = whoIs(args[1])
	end
	if not IsValid(p) then return L("ERROR usage: kh2sora_dbg_boss_press_as <who|offered> <slot 0..5>") end
	local id = p:UserID()
	local cmd = inSlot(id, sl)
	L("dbg press %d slot=%d cmd=%d", id, sl, cmd)
	local ok, why = M.BossRun.press(fight.run, id, cmd, sl)
	if not ok then L("press refused %d cmd=%d slot=%d why=%s", id, cmd, sl, tostring(why)) end
end)
concommand.Add("kh2sora_dbg_boss_end", function(ply)
	if not tools(ply, "kh2sora_dbg_boss_end") then return end
	if fight then finish("removed (debug)") else L("no fight") end
end)

-- kh2sora_dbg_boss_round <cm> [hp] | off: every fighter evenly round the ring's real middle (sv_ring.lua puts it where there is room, not where the
-- caller looks), cm from it, his view to it, full health (hp = his new maximum); the first (lowest user id) stands to the +y side. They STAY there
-- (thrown up they come down on their spot; who is held by the boss goes with him) until "off" or the fight's end. Frame time tests
-- (tests/live/boss_axel_cost.live). Lines: "dbg round cm= mid=x,y n="; once a second "dbg round cm= in=<fighters> there=<fewest within 8 u of
-- their spots in a tick, before they are put back> floor=<on the ground at that moment> back=<times put back>"
do
	local HOOK, THERE = "kh2sora_dbg_boss_round", 8 -- u
	local function stop() hook.Remove("Tick", HOOK) end
	concommand.Add("kh2sora_dbg_boss_round", function(ply, _, args)
		if not tools(ply, "kh2sora_dbg_boss_round") then return end
		if args[1] == "off" then stop(); return L("dbg round off") end
		local f = fight
		if not f then return L("no fight") end
		local cm, hp = tonumber(args[1] or ""), tonumber(args[2] or "")
		if not cm or cm < 0 or (args[2] and not (hp and hp >= 1)) then return L("ERROR usage: kh2sora_dbg_boss_round <cm> [hp] | off") end
		local x, y, z = M.Ring.to_gmod(f.ring, 0, 0, 0)
		local _, y1 = M.Ring.to_gmod(f.ring, -cm, 0, 0)
		local r = y1 - y
		if r >= f.ring.r then return L("ERROR dbg round: %g cm is outside the ring", cm) end
		local ids = {}
		for id, p in pairs(f.ply) do if IsValid(p) and M.BossFight.is_in(f.run.fight, id) then ids[#ids + 1] = id end end
		table.sort(ids)
		local spots = {}
		for i, id in ipairs(ids) do
			local p, a = f.ply[id], math.rad(90 + (i - 1) * 360 / #ids)
			local sx, sy = x + r * math.cos(a), y + r * math.sin(a)
			spots[id] = { x = sx, y = sy }
			if hp then p:SetMaxHealth(math.floor(hp)) end
			p:SetHealth(p:GetMaxHealth())
			if not KH2Sora.BossHolding(p) then
				p:SetPos(KH2Sora.RingStand(f.ring, p, sx, sy) or Vector(sx, sy, z + 1))
				p:SetLocalVelocity(Vector(0, 0, 0))
				p:SetEyeAngles(Angle(0, math.deg(a) + 180, 0))
				if p:IsBot() then p.kh2soraBotHold = p:EyeAngles() end -- (sh_debug.lua: GMod turns an idle bot's view)
				if KH2Sora.Reset then KH2Sora.Reset(p, "tp") end
			end
		end
		L("dbg round cm=%g mid=%.0f,%.0f n=%d", cm, x, y, #ids)
		local at, there, back = CurTime(), nil, 0
		hook.Add("Tick", HOOK, function()
			if fight ~= f or not cvTools:GetBool() then return stop() end
			local now = CurTime() - at >= 1
			local n, ok, floor = 0, 0, 0
			for id, s in pairs(spots) do
				local p = f.ply[id]
				if IsValid(p) and M.BossFight.is_in(f.run.fight, id) then
					n = n + 1
					local q = p:GetPos()
					local here = (q.x - s.x) ^ 2 + (q.y - s.y) ^ 2 <= THERE * THERE
					if here then ok = ok + 1 end
					if now and not (KH2Sora.InAir and KH2Sora.InAir(p)) then floor = floor + 1 end
					if not here and not KH2Sora.BossHolding(p) then
						p:SetPos(Vector(s.x, s.y, q.z)) -- (his height stays his: a throw goes up and comes down)
						back = back + 1
					end
				end
			end
			there = math.min(there or ok, ok)
			if not now then return end
			L("dbg round cm=%g in=%d there=%d floor=%d back=%d", cm, n, there, floor, back)
			at, there, back = CurTime(), nil, 0
			for id in pairs(spots) do local p = f.ply[id]; if IsValid(p) and p:Alive() then p:SetHealth(p:GetMaxHealth()) end end
		end)
	end)
end

-- ------------------------------------------------------------------ for sv_mob.lua
-- What an ordinary enemy does as a boss does, by the same functions. f = its record (KH2Sora.MobFight), which has the fields of a fight that these read.
-- load() -> the cores (M); has(name), gen(name) -> the build's table | nil, why: the one place that reads gen/boss_<name>.lua on the server
KH2Sora.BossShare = {
	load = load, HURT_MODES = HURT_MODES,
	queueFx = queueFx, sendEvents = sendEvents, flushEvents = flushEvents, sendPlace = sendPlace, placeOf = placeOf, sendFade = sendFade, setRec = setRec,
	whiteClear = whiteClear, ring = function() return fight and fight.ring or nil end, -- (ring: of the boss fight that is on)
	showHit = showHit, offers = offers, holds = holds, holdsClear = holdsClear, holdMarks = holdMarks, camMarks = camMarks, heldStep = heldStep,
	has = function(name) return file ~= nil and file.Exists("kh2sora/gen/boss_" .. name .. ".lua", "LUA") end,
	gen = function(name)
		if not KH2Sora.BossShare.has(name) then return nil, "not in this server's build (run Setup again)" end
		local ok, t = pcall(include, "kh2sora/gen/boss_" .. name .. ".lua")
		return ok and t or nil, not ok and tostring(t) or nil
	end,
}
