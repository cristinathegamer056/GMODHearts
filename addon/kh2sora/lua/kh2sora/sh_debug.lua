-- Debug tools for the live tests (Task 12). Shared: the box entity must exist on both realms (collision for client
-- prediction); the commands are server-side. Everything is OFF unless kh2sora_debug_tools 1 (default 0, not archived).
-- Only the single-player / listen-server host (or the server console) may use them.
--   kh2sora_dbg_tp x y z yaw [pitch]      put the host at (x, y, z), eye yaw (and pitch, weapons task 7: aim pitch
--                                         shots), zero velocity, Sora state reset
--                                         ("kh2sora: debug: tp ..." + "kh2sora: RESET reason=tp")
--   kh2sora_dbg_strip [who]               strip every weapon of the host (or <who>, below) (weapons task 7 cleanup
--                                         test) ("kh2sora: debug: strip <nick>")
--   kh2sora_dbg_setpos <who> x y z [reset]  put a player at a world spot (weapons T7 fix 1: out of the PVS); "reset"
--                                         (testtools) also resets his Sora state as kh2sora_dbg_tp does (RESET reason=setpos)
--   kh2sora_dbg_fire_as <who> <ticks>      that player holds +attack for <ticks> ticks (a bot's real shot, T7 fix 1)
--   kh2sora_dbg_animevent <who> attack|reload   that player's anim event to every client (T7 fix 1: a bot's kick)
--   kh2sora_dbg_wp_calib                  CLIENT: the next local gun frame is direction-solved and logs the rest
--                                         correction K per chain bone ("kh2sora: WPN calib b170 = {...}", cl_gunpose.lua)
--   kh2sora_dbg_kb_spike include|merge <set> | off   CLIENT: shared-animation Keyblade test (keyblades task 2)
--   kh2sora_dbg_play_file <folder> .. <file>   CLIENT: plays sound/<folder>/../<file> ("SNDTEST file= dur=", keyblades task 1)
--   kh2sora_dbg_box x0 y0 z0 x1 y1 z1     a frozen solid box from corner (x0,y0,z0) to (x1,y1,z1) (stairs, ceilings)
--   kh2sora_dbg_clear                     remove every debug box
--   kh2sora_dbg_probe x y [z0]            "kh2sora: PROBE x,y floor=<z> clear=<units above it>" (hull 32x32x72 down
--                                         from z0, default 1000; then a line up)
--   kh2sora_dbg_hit react ks1 ks2 yawdeg [who]  queue a KH2 hit on the host (or <who>) (below)
--   kh2sora_dbg_dmg class dmgtype dmg [dist_u]  the nearest <class> entity damages the host via TakeDamageInfo (below)
--   kh2sora_dbg_nudge <who> <u> <gfr> tick|think [n]   (pushfix) set <who> u straight back along his facing, once his NEXT
--                                         swing reaches that GFR, n ticks in a row (default 1): from the Tick hook (as a console
--                                         command) or from an entity's Think ("debug: nudge .." per tick)
--   kh2sora_dbg_front class dist [deg]    put the nearest <class> entity dist u in front of the host (hit tests);
--                                         deg turns the spot off his facing (+ = left, CCW; phase 3 task 10: side target)
--   kh2sora_dbg_weapon <class>            give the host that weapon (weapon_*, gmod_tool, gmod_camera) if missing and select it
--   kh2sora_dbg_ammo <type> <n> / kh2sora_dbg_tool <mode>   ammo / toolgun mode for the host (weapons task 9)
--   kh2sora_dbg_gmspawn crate|drum|melon  the host spawns a prop the Q-menu way (gm_spawn; weapons task 9)
--                                         ("debug: weapon active=<class> ply=<idx>")
--   kh2sora_dbg_throw crate|drum|melon|boom dist [speed] [deg]   a prop flung at the host from dist u in front, or
--                                         (boom) an explosive drum broken there (guard task 6)
--   kh2sora_dbg_noclip 0|1                the host's move type: walk / noclip (weapons task 8 fix 1, remap gating)
--   kh2sora_dbg_weapon_as <who> <class>   the same for <who> (a UserID, "host", "humanN", "botN"; bot gun tests)
--   kh2sora_dbg_spikestun_sim [who]      (side job c) Spike for GMod's Stun Club effects on the host (or <who>) without
--                                         Spike loaded: SpikeStunned, NW SpikeStunStart/End, Freeze + SpikeFrozeIt, 1.6 s timer
--                                         ("debug: spikestun_sim <nick> froze=.. t=..", "... over frozen=0|1"); weapon_as also
--                                         takes spike_club when Spike is loaded
--   kh2sora_dbg_rel class li|ht|nu [who]  every <class> NPC gets that disposition (D_LI / D_HT / D_NU) toward the host (or who) (friends test)
--   kh2sora_dbg_health [who]              "kh2sora: debug: health=<hp> armor=<ap>" of the host (or <who>, below)
--   kh2sora_dbg_setpos_as <who> x y z yaw  (abilities_a) put <who> at exactly that spot (z kept: a platform / box top)
--   kh2sora_dbg_hitat <who> <deg> <guard|reflect|aNNN> <gfr> <attacker> [dist] [dmgtype] [dmg] [with]   (deflect cones) one hit on <who>
--                                         the next time he is in that motion at gfr .. gfr + 2 (core/hitat.lua); below
--   kh2sora_dbg_sethealth <who> <hp> [max]   (HUD H1 task 7) set <who>'s (a UserID, "host", "humanN", "botN") health and
--                                         max health (GMod HP; hp may go over max) ("debug: sethealth <nick>=<hp>/<max>")
--   kh2sora_dbg_sethp <class> <hp>        (master task 8) health and max health of every live entity of that class (an NPC that
--                                         survives D334) ("debug: sethp <class> n=<count> hp=<hp>")
--   kh2sora_dbg_put <who> dist [deg]      put player <who> dist u in front of the host, facing him (duel tests); a bot
--                                         then keeps that view (T11 fix round 4: GMod's own bot think turned an idle
--                                         bot's command view yaw by +-55..68 deg every tick, read as an aim flip)
--   kh2sora_dbg_bot_move <bot> fwd yawdps pitchamp [period]   a bot runs (fwd 0..1), turns and sweeps its aim (T11 fix
--                                         round 3); all 0 = stop (the bot then keeps its last view); bots only; stops
--                                         when kh2sora_debug_tools goes to 0
--   kh2sora_dbg_drive_fill <points|full> [who]   (drive task 7) set the host's (or <who>'s) Drive gauge points (clamped to
--                                         the gauge: full = kh2sora_drive_max x 100) ("debug: drive_fill <nick> pts=%d")
--   kh2sora_dbg_form_left <gfr> [who]     (drive task 7) set the running form gauge's GFR left (clamped 0..total; in a form
--                                         only) ("debug: form_left <nick> left=%d total=%d")
--   kh2sora_dbg_shot_info                 (wisdom task 8) Wisdom's live bullets on the server: n= by=<entindex>:<count>,... and their
--                                         cost since the last call (ms a tick, the worst tick, queries, traces)
--   kh2sora_dbg_block fence|door|slope|plate|trigger <dist> [side_u] / kh2sora_dbg_unblock   (wisdom, final review) a wide prop / a closed
--                                         door / the fence leaning 55 deg away / the door lying flat / a trigger volume before the host
--   kh2sora_dbg_hook_cost 1|0             (final review) time Sora's server Move and FinishMove hooks and the spells' Tick; 0 = log and stop
--   set kh2sora_debug_draw_cost 1|0       a client's own ConVar: the same for the spells' Think (decode, steps) and draw hooks
--   kh2sora_dbg_drive_as <who> <form key>|revert   (drive task 7; master task 1: any Forms.DEFS key) a Drive / Revert
--                                         request as <who>, through sv_drive.lua's KH2Sora.DriveRequest (the net message's
--                                         path: same checks, rate limit and logs) ("debug: drive_as <nick> <key>|revert ->
--                                         ok|refused <why>")
--   kh2sora_dbg_limit_as <who> <command>  (limit task 9) a Limit command as <who> (sonic_rave, ars_arcanum, strike_raid, ragnarok)
--                                         through KH2Sora.DriveRequest op 3 ("debug: limit_as <nick> <command> -> ok|refused <why>")
--   kh2sora_dbg_react_as <who>            (limit task 9) his follow-up press (Triangle / E) ("debug: react_as <nick> atk=%d gfr=%d")
--   kh2sora_dbg_mp <n|full|charge> [who]  (magic task 1) set the host's (or <who>'s) MP to n, fill it, or spend it all so
--                                         that MP Charge runs; needs kh2sora_feature_magic 1 (or the Limit Form's two
--                                         features) ("debug: mp <nick> mp=%d/%d charge=%.0f")
--   kh2sora_dbg_antipts <n> [who]         (anti task 5) set the host's (or <who>'s) Anti points ("debug: antipts <nick> pts=%d")
--   kh2sora_dbg_antiforce <0|1> [who]     (anti task 5) his next Drive that rolls uses chance 100 (battle still needed)
--   kh2sora_dbg_kb_as <who> <set|->        (keyblades task 7) a Keyblade pick as <who>, through sh_keyblade.lua's
--                                         KH2Sora.KbRequest (the command's path) ("debug: kb_as <nick> <set> -> ok|refused <why>")
--   kh2sora_dbg_orb_drop <small> <big> [dist_u]   (drive task 8) Drive orbs dropped dist u (default 30: inside KH2's 120 cm
--                                         pickup reach, R2) in front of the host at his centre height, through sv_drive.lua's
--                                         KH2Sora.OrbDrop (kh2sora_feature_drive 1 only) ("debug: orb_drop made=%d")
--   kh2sora_dbg_nextbot <dist> [hp] [max] (drive task 11 fix 1) a standing NextBot (kh2sora_debug_nextbot, default 40 HP)
--                                         dist u in front of the host ("debug: nextbot #<idx> hp=%d nextbot=1 -> x,y,z"). max
--                                         (default = hp): 0 0 = one that reports no health, 1000 40 = health over its max
--   kh2sora_dbg_remove <class>            the entity of <class> nearest the host is removed, no death (a target gone while
--                                         locked; never a player) ("debug: remove <entity>")
--   kh2sora_dbg_orb_list                  (drive task 8 fix 1) every live orb: "ORB list ent=.. h=<cm to the nearest Sora's
--                                         feet> dy=.. reach=0|1", then "debug: orb_list n=%d host=<feet>"
-- Duel tests (duel plan task 3), only with kh2sora_test_duel 1 (default 0, not archived) and host only:
--   <who> = a UserID, "host" (the first human), "humanN" (the Nth human, player.GetHumans() order; task 5: human2 = the
--         second client) or "botN" (the Nth bot, player.GetBots() order)
--   kh2sora_dbg_duel_as <who> <req|accept|decline|surrender> [target who | cls.<class>]   run that duel request as <who>, through
--                                         sv_duel.lua's KH2Sora.DuelOp (same validation and rate limit as the net message)
--   kh2sora_dbg_sup <who|all> skill|armor|god|stall <n>   (support_a) game.SetSkillLevel (1..3, the server's; logs level=<read back>), <who>'s armor, god
--                                         mode (0|1), or his client frozen for n seconds (a real lag: no commands)
--   kh2sora_dbg_mapdmg <who> trigger|door|world|drown|fire|barrel <dmg>   (support_a) one hit no one fights with: that entity
--                                         (made and removed) as attacker and inflictor; fire = burning for <dmg> seconds
--                                         ("debug: mapdmg <nick> <kind> dmg=%d hp=%d->%d alive=0|1")
--   kh2sora_dbg_bot_sora [long|nonlatin]  add a bot (needs +maxplayers > 1) and make it Sora with the Keyblade
--                                         ("debug: bot_sora <nick> userid=<id> alias=botN")
--   kh2sora_dbg_bot_plain                 add a plain bot (not Sora; the fx cost run)
--   kh2sora_dbg_bot_kick <who>            kick that bot (disconnect mid-invite / mid-duel tests)
--   kh2sora_dbg_sbox_hurt 0|1             set sandbox's sbox_playershurtplayers (the consent rule test)
--   kh2sora_dbg_become_as <who> 0|1      KH2Sora.Become(<who>, on) (task 5: makes the remote client Sora; a remote client
--                                         cannot read a live file and gets no keystrokes) ("debug: become_as <nick> on=..")
--   kh2sora_dbg_cmd_as <who> <key> 1|0   run +<key> (1) / -<key> (0) on <who>'s own client (ply:ConCommand), so its real
--                                         input path runs (task 5: the client's E / R / mouse 1 / mouse 2). key = attack,
--                                         attack2, use, reload (the live policy refuses a "+" argument, hence 1|0)
--                                         (weapons task 11: also forward, back, moveleft, moveright: a moving client)
--                                         (aerial recovery task 5: also jump, a remote Aerial Recovery press)
--                                         ("debug: cmd_as <nick> +<key>|-<key>")
--   kh2sora_dbg_sheath_as <who>           (mixmp) L3 on <who>'s own client: his Keyblade away / out
--   kh2sora_dbg_cmenu_as <who> up|down|confirm|back   (hud2) a KH2 command menu command on <who>'s client
--   kh2sora_dbg_page2_as <who> limit|<gesture>   (next1) kh2sora_limit / kh2sora_gesture <gesture> on <who>'s client
--   kh2sora_dbg_mash_as <who> <n> [attack|attack2|r1|flick|both] [1..12]   (hud2) <n> mouse-1 (attack2: mouse-2 = lock; r1: the
--                                         pad's R1; flick: R2 + flick right, left, ..; both: R1 and between them a flick) presses, 12 (or
--                                         that many) a second, timed on <who>'s own client (client command
--                                         kh2sora_dbg_mash; needs kh2sora_debug_tools 1 there: set_as)
--   kh2sora_dbg_state_as <who>            (presshold) weapon, seat, speed, sprint, fov and lock of <who> ("debug: state ..")
--   kh2sora_dbg_pings                     (hud2) every human's alias, name and ping
--   kh2sora_dbg_retry_as <who>            (hud2) a remote client leaves and reconnects (kicked if GMod blocks it)
--   kh2sora_dbg_kick_as <who>             (weapons task 11) kick a remote client (not the host, not a bot)
--   kh2sora_dbg_vehicle <who> enter|exit  (weapons task 11) enter: a seat (prop_vehicle_prisoner_pod) spawned at <who>'s
--                                         feet and <who> put in it; exit: out of it and the seat removed
--                                         ("debug: vehicle <nick> enter|exit invehicle=0|1")
--   kh2sora_dbg_chat <who> <word>         run the PlayerSay hooks as <who> and log "debug: chat .. -> swallowed|passed"
--   kh2sora_dbg_duel_nw                   log every player's duel NW2 values ("debug: duel_nw <nick> opp=.. inv=.. inv_t=.. out=..")
--   kh2sora_dbg_arm weapon_<smg1|ar2|pistol|shotgun>  give every NPC in the map that gun (bullet hurt tests)
--   kh2sora_dbg_scan x0 y0 x1 y1 step [z0]  rows of floor heights ("kh2sora: SCAN y=.. x0=.. st=.. z=...", S = solid)
--   kh2sora_dbg_make door|jeep <dist> [deg] [driver]   (magic 2 review) a closed prop_door_rotating across his way / a jeep dist u in front of
--                                         the host, <driver> in it ("debug: make jeep #<idx> driver=<nick|->")
--   kh2sora_dbg_walk <class> <ticks>      (magic 2 review) how far each live <class> NPC got by itself in that time: "debug: walk ent=.. d=<u>
--                                         mt=.. held=.. gap=.. inside=0|1 at=x,y,z in=<what he is in>" each, then "debug: walk <class> n=.. walked=<those over 10 u>"
--   kh2sora_dbg_hold <class> push|blow|catch|lift [save|changelevel <name> <ticks>]   the real reaction (KH2Sora.ReactStart) on the nearest NPC of
--                                         <class>; <ticks> ticks later, in mid-hold, the game is saved as <name> or the map changed. A catch (lift: straight, no swirl) lasts 400
--                                         ticks (no attack is needed). tests/live/savehold_*.live
--   kh2sora_dbg_game save|changelevel <name>   the engine's command (changelevel: the live reader stays on; load = Start-Copy -Live -Extra "+load <name>"). Before and after it, and when
--                                         a save was loaded (kh2sora_debug_tools 1), each living NPC: "debug: hold <when> <ent> pos=.. mt=.. held=0|1
--                                         holdmt=.. phys=0|1"; after a load also 2 s later, then it is told to walk 200 u: "debug: hold walk <ent> d=.. mt=.."
--   physgun probe (phase 3 task 12 D2, while kh2sora_debug_tools 1, no command): "kh2sora: debug: PHYSGUN pickup|drop
--                                         ent=<ent> pos=x,y,z weapon=<active weapon>" per physgun grab / release
--   Heartless and Nobodies (plan 2026-12-26 heartless-nobodies, T11; sv_mob.lua has kh2sora_dbg_mob <kind | test> [n] and kh2sora_dbg_mob_clear):
--   kh2sora_dbg_mob_off think|send|fx 1|0, .. none   their script / their places on the wire / their effects and sounds do not run ("MOB dbg off=fx,send", "-" = all run)
--   kh2sora_dbg_mob_hit <power> [who]     every one is hit once by the host (or <who>), as by a Keyblade ("MOB dbg hit n= by=<userid> power= left=<not beaten>")
--   kh2sora_dbg_mob_cost on | <case> | stop | off   what they cost the server: on (before the first is put: their map traces are taken then), then for each case put them,
--                                         wait, name it, wait 5 s or more, stop; off gives every function back. A line every 5 s, "MOB cost sv case=.. all=<mean>/<99 %> .." in
--                                         ms a tick (core/mobstat.lua; tools/mobs_cost.py makes the table), "MOB cost sv end case=.. k=<lines>". Refused while
--                                         kh2sora_debug_boss is on, except for a case whose name begins with log
--   set kh2sora_debug_mob_cost <case>|0   a client's own ConVar: the same for its pictures ("MOB cost cl ..", ms a picture)
-- gm_construct has no stairs (its "stairs" are ramps, decision 0001) and its building ceiling is 176 u up: stairs and a
-- low ceiling for tests are built from boxes (as the Task 5 spike did).
KH2Sora = KH2Sora or {}

local cvTools = CreateConVar("kh2sora_debug_tools", "0", FCVAR_NONE,
	"1 = allow the kh2sora_dbg_* test commands (teleport, boxes, probes; host only)", 0, 1)

scripted_ents.Register({
	Type = "anim", Base = "base_anim", PrintName = "kh2sora debug box",
	SetupDataTables = function(self)
		self:NetworkVar("Vector", 0, "BMins")
		self:NetworkVar("Vector", 1, "BMaxs")
	end,
	Initialize = function(self)
		self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
		self:PhysicsInitBox(self:GetBMins(), self:GetBMaxs())
		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_NONE)
		self:EnableCustomCollisions(true)
		self:SetCollisionBounds(self:GetBMins(), self:GetBMaxs())
		local ph = self:GetPhysicsObject()
		if IsValid(ph) then ph:EnableMotion(false) end
	end,
	Think = function(self)
		-- client: the size NetworkVars arrive after Initialize; set the bounds (and the collision) once they do
		if SERVER or self.kh2sizeSet then return end
		local mx = self:GetBMaxs()
		if mx:LengthSqr() == 0 then return end
		self.kh2sizeSet = true
		self:SetRenderBounds(self:GetBMins(), mx)
		self:PhysicsInitBox(self:GetBMins(), mx)
		self:SetSolid(SOLID_VPHYSICS)
		self:EnableCustomCollisions(true)
		self:SetCollisionBounds(self:GetBMins(), mx)
	end,
	Draw = function(self)
		render.SetColorMaterial()
		render.DrawBox(self:GetPos(), self:GetAngles(), self:GetBMins(), self:GetBMaxs(), Color(200, 120, 40, 255))
	end,
}, "kh2sora_debug_box")

-- drive task 11 fix 1: a standing NextBot (kh2sora_dbg_nextbot below): GMod ships no NextBot NPC, and the orb drop of a
-- killed NextBot (sv_drive.lua killDrop via base_nextbot's OnKilled -> hook OnNPCKilled) needs one live
scripted_ents.Register({
	Type = "nextbot", Base = "base_nextbot", PrintName = "kh2sora debug nextbot",
	Initialize = function(self)
		self:SetModel("models/Humans/Group01/male_07.mdl")
		if SERVER then
			local hp = self.kh2sora_hp or 40
			self:SetMaxHealth(self.kh2sora_max or hp)
			self:SetHealth(hp)
		end
	end,
	RunBehaviour = function(self)
		while true do
			self:StartActivity(ACT_IDLE)
			coroutine.wait(1)
		end
	end,
}, "kh2sora_debug_nextbot")

-- kh2sora_dbg_hook_cost 1|0 (final review): the time of Sora's two server hooks, per call (every player's every command). Wraps them
-- while it is on and puts them back; off = nothing here runs
local costOf
local function hookCost(args, list)
	if args[1] == "1" and not costOf then
		costOf = {}
		for _, h in ipairs(list) do
			local fn = (hook.GetTable()[h[1]] or {})[h[2]]
			if fn then
				local c = { ev = h[1], name = h[2], fn = fn, n = 0, sum = 0, max = 0 }
				costOf[#costOf + 1] = c
				hook.Add(h[1], h[2], function(...)
					local t = SysTime()
					local r = fn(...)
					t = (SysTime() - t) * 1000
					c.n, c.sum, c.max = c.n + 1, c.sum + t, math.max(c.max, t)
					return r
				end)
			end
		end
		KH2Sora.Log("debug: hook_cost on n=%d", #costOf)
	elseif args[1] == "0" and costOf then
		for _, c in ipairs(costOf) do
			hook.Add(c.ev, c.name, c.fn)
			KH2Sora.Log("debug: hook_cost %s/%s calls=%d mean=%.3f ms max=%.3f ms", c.ev, c.name, c.n, c.n > 0 and c.sum / c.n or 0, c.max)
		end
		costOf = nil
	end
end
-- kh2sora_dbg_mob_cost / kh2sora_debug_mob_cost: the enemies' functions are wrapped from outside while it is on, and given back after it. A wrapper that somebody
-- else has wrapped since stays (it counts nothing any more)
local MobStat = include("kh2sora/core/mobstat.lua")
local function mobCost(parts)
	local S = MobStat.new({ clock = SysTime, heap = function() return collectgarbage("count") end, parts = parts })
	local C = { S = S, back = {} }
	function C.swap(t, key, make)
		local old = t and t[key]
		if not old then return end
		local new = make(old)
		t[key] = new
		C.back[#C.back + 1] = function() if t[key] == new then t[key] = old end end
	end
	function C.part(t, key, part, count) C.swap(t, key, function(fn) return MobStat.part(S, part, fn, count) end) end
	function C.hook(ev, id, part)
		local fn = (hook.GetTable()[ev] or {})[id]
		if not fn then return end
		local new = MobStat.root(S, fn, part)
		hook.Add(ev, id, new)
		C.back[#C.back + 1] = function() if (hook.GetTable()[ev] or {})[id] == new then hook.Add(ev, id, fn) end end
	end
	function C.rest() -- every hook of the enemies that has no part of its own
		local l = {}
		for ev, t in pairs(hook.GetTable()) do for id in pairs(t) do if type(id) == "string" and id:sub(1, 11) == "kh2sora_mob" then l[#l + 1] = { ev, id } end end end
		for _, h in ipairs(l) do C.hook(h[1], h[2]) end
	end
	function C.close()
		S.on = false
		for i = #C.back, 1, -1 do C.back[i]() end
	end
	-- what one wrapped call costs by itself
	local T = MobStat.new({ clock = SysTime, heap = S.heap, parts = { "a" } })
	local f = MobStat.part(T, "a", function() end)
	local t = SysTime()
	MobStat.root(T, function() for _ = 1, 2000 do f() end end)()
	S.unit = (SysTime() - t) * 1000 / 2000
	return C
end
-- one realm's cases. o = { realm, start() -> C, state() -> heads, hole | nil, mark, tail }
local function mobCases(o)
	local R, cvLog = {}, GetConVar("kh2sora_debug_boss")
	local function log() return cvLog ~= nil and cvLog:GetBool() end
	local function L(fmt, ...) KH2Sora.Log("MOB cost " .. fmt, ...) end
	function R.on() R.C = R.C or o.start(); return R.C end
	function R.stop()
		if not R.case then return end
		L("%s end case=%s k=%d", o.realm, R.case, R.C.S.k)
		R.case = nil
	end
	function R.off()
		R.stop()
		if R.C then R.C.close(); R.C = nil end
	end
	function R.begin(name)
		R.stop()
		if not R.C then return L("refused: not on") end
		if not name:match("^[%w_]+$") then return L("refused: a case is a word") end
		if log() and name:sub(1, 3) ~= "log" then return L("refused: kh2sora_debug_boss is on") end
		R.case = name
		MobStat.fresh(R.C.S)
	end
	function R.tick()
		if not R.case then return end
		local heads, hole, mark, tail = o.state()
		if log() and R.case:sub(1, 3) ~= "log" then hole = hole or "kh2sora_debug_boss is on" end
		local w = MobStat.frame(R.C.S, heads, hole, mark)
		if w then KH2Sora.Log("%s", "MOB " .. MobStat.line(o.realm, R.case, w, "log=" .. (log() and 1 or 0) .. tail)) end
	end
	return R
end
if CLIENT then
	-- weapons task 7: the gun pose's rest correction (cl_gunpose.lua; the logged lines go into GP.REST)
	concommand.Add("kh2sora_dbg_wp_calib", function()
		if not cvTools:GetBool() then
			return KH2Sora.Log("debug: ERROR kh2sora_dbg_wp_calib refused: kh2sora_debug_tools is 0")
		end
		if KH2Sora.GunPoseCalib then KH2Sora.GunPoseCalib() end
	end)
	-- pre-flip (I2): this client acts as if gen/combat.lua were missing here (the server keeps its own): the melee
	-- remap must still follow the server (sh_weapons.lua MeleeCombo, WK.remap_data). Until the next map load.
	concommand.Add("kh2sora_dbg_nocombat", function()
		if not cvTools:GetBool() then
			return KH2Sora.Log("debug: ERROR kh2sora_dbg_nocombat refused: kh2sora_debug_tools is 0")
		end
		KH2Sora.CombatData, KH2Sora.CombatGen = false, nil
		KH2Sora.Log("debug: nocombat client CombatData=0 server=%d", GetGlobalBool("kh2sora_combat_data", false) and 1 or 0)
	end)
	-- keyblades task 2: the local Sora's Keyblade part drawn as a shared-animation blade (Convert `--kb-spike` models in
	-- models/kh2sora/kb/): include = kb/<set>_sora_r.mdl ($includemodel), merge = kb/<set>.mdl bonemerged on an undrawn
	-- kb/anim_sora_r.mdl, off = the normal part. The hidden Kingdom Key part plays the same sequence / cycle: per motion
	-- "kh2sora: KBSPIKE form=%s set=%s seq=%s n=%d bone=kb11 d=%.3f tip=%.3f" = the largest distance (u) of bone kb11, and of a
	-- point 50 u out on kb02, between the two.
	local spike = { ents = {} }
	local function spikeOff()
		KH2Sora.KbSpike = nil
		for _, e in ipairs(spike.ents) do if IsValid(e) then e:Remove() end end
		spike = { ents = {} }
	end
	local function spikeModel(path, parent)
		if not file.Exists(path, "GAME") then return nil end
		local c = ClientsideModel(path, RENDERGROUP_OPAQUE)
		if not IsValid(c) then return nil end
		c:SetNoDraw(true)
		c:SetParent(parent)
		c:SetPos(parent:GetPos())
		c:SetAngles(parent:GetAngles())
		c:AddEffects(EF_BONEMERGE)
		c:SetPlaybackRate(0)
		spike.ents[#spike.ents + 1] = c
		return c
	end
	local function spikeLog(s)
		if s.seq and s.n > 0 then
			KH2Sora.Log("KBSPIKE form=%s set=%s seq=%s n=%d bone=kb11 d=%.3f tip=%.3f", s.form, s.set, s.seq, s.n, s.d, s.tip)
		end
	end
	local TIP = Vector(50, 0, 0)
	local function spikeDraw(_, kk, name, cyc, flags)
		local s = spike
		if not (IsValid(s.anim) and IsValid(s.mesh)) then return end
		if s.seq ~= name then
			spikeLog(s)
			s.seq, s.n, s.d, s.tip = name, 0, 0, 0
			local id = s.anim:LookupSequence(name)
			if id and id >= 0 then s.anim:ResetSequence(id) else KH2Sora.Log("KBSPIKE no sequence %s", name) end
		end
		s.anim:SetPlaybackRate(0)
		s.anim:SetCycle(cyc)
		if s.anim ~= s.mesh then -- nothing draws the animation model: its bones must be set up for this cycle before the mesh merges
			s.anim:InvalidateBoneCache()
			s.anim:SetupBones()
			s.mesh:InvalidateBoneCache()
		end
		s.mesh:DrawModel(flags)
		kk:InvalidateBoneCache()
		kk:SetupBones()
		local function mat(e, b)
			local id = e:LookupBone(b)
			return id and e:GetBoneMatrix(id)
		end
		local a, b, c, d = mat(kk, "kb11"), mat(s.mesh, "kb11"), mat(kk, "kb02"), mat(s.mesh, "kb02")
		if not (a and b and c and d) then return end
		s.n = s.n + 1
		s.d = math.max(s.d, a:GetTranslation():Distance(b:GetTranslation()))
		s.tip = math.max(s.tip, (c * TIP):Distance(d * TIP))
	end
	concommand.Add("kh2sora_dbg_kb_spike", function(_, _, args)
		if not cvTools:GetBool() then
			return KH2Sora.Log("debug: ERROR kh2sora_dbg_kb_spike refused: kh2sora_debug_tools is 0")
		end
		spikeLog(spike)
		spikeOff()
		local form, set = args[1], args[2] or ""
		if form ~= "include" and form ~= "merge" then return KH2Sora.Log("KBSPIKE off") end
		local me = LocalPlayer()
		if form == "merge" then
			spike.anim = spikeModel("models/kh2sora/kb/anim_sora_r.mdl", me)
			spike.mesh = spike.anim and spikeModel("models/kh2sora/kb/" .. set .. ".mdl", spike.anim)
		else
			spike.mesh = spikeModel("models/kh2sora/kb/" .. set .. "_sora_r.mdl", me)
			spike.anim = spike.mesh
		end
		if not spike.mesh then
			spikeOff()
			return KH2Sora.Log("debug: ERROR KBSPIKE no model for form=%s set=%s", form, set)
		end
		spike.form, spike.set = form, set
		KH2Sora.KbSpike = spikeDraw
		KH2Sora.Log("KBSPIKE on form=%s set=%s seqs=%d", form, set, spike.anim:GetSequenceCount())
	end)
	-- keyblades task 1: one sound file, 2D: kh2sora_dbg_play_file <folder> .. <file> (the live file allows no "/": the
	-- arguments are joined with it; path under sound/) -> "kh2sora: SNDTEST file=%s dur=%.3f"
	concommand.Add("kh2sora_dbg_play_file", function(_, _, args)
		if not cvTools:GetBool() then
			return KH2Sora.Log("debug: ERROR kh2sora_dbg_play_file refused: kh2sora_debug_tools is 0")
		end
		local f = table.concat(args, "/")
		if f == "" then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_play_file <folder> .. <file>") end
		surface.PlaySound(f)
		KH2Sora.Log("SNDTEST file=%s dur=%.3f", f, SoundDuration(f))
	end)
	local MASH = { attack = true, attack2 = true, r1 = true, flick = true, both = true }
	-- hud2 MP run: <n> mouse presses, 12 a second, timed on THIS client (from the server, presses merge in one packet)
	concommand.Add("kh2sora_dbg_mash", function(_, _, args)
		local n = tonumber(args[1] or "")
		local key, rate = args[2] or "attack", tonumber(args[3] or "12")
		if not cvTools:GetBool() or not n or n < 1 or n > 100 or not MASH[key] or not rate or rate < 1 or rate > 12 then
			return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_mash 1..100 [attack|attack2|r1|flick|both] [1..12] (this client's kh2sora_debug_tools 1)")
		end
		n = math.floor(n)
		local i = 0
		KH2Sora.Log("debug: mash start n=%d", n)
		timer.Create("kh2sora_dbg_mash", 1 / (2 * rate), 2 * n, function()
			i = i + 1
			local odd = i % 2 == 1
			if key == "attack" or key == "attack2" then
				if IsValid(LocalPlayer()) then LocalPlayer():ConCommand((odd and "+" or "-") .. key) end
			else
				if odd and key ~= "flick" then KH2Sora.AddLivePress(0x0020) end -- core/buttons.lua R1
				if odd == (key == "flick") and key ~= "r1" then KH2Sora.AddLivePress(math.floor((i + 1) / 2) % 2 == 1 and 0x40000 or 0x80000) end
			end
			if i == 2 * n then KH2Sora.Log("debug: mash done n=%d", n) end
		end)
	end)
	CreateClientConVar("kh2sora_debug_draw_cost", "0", false, false, "1 = time the spells' Think and draw hooks, 0 = log and stop", 0, 1)
	cvars.AddChangeCallback("kh2sora_debug_draw_cost", function(_, _, v)
		hookCost({ v }, { { "Think", "kh2sora_magic" }, { "PostDrawTranslucentRenderables", "kh2sora_magic" } })
	end, "kh2sora_draw_cost")
	-- the pictures: bodies (KH2Sora.BossDraw), scale (its bones' sizes), places (where they stand while the picture is drawn), effects
	local cost = mobCases({ realm = "cl",
		start = function()
			local C = mobCost({ "bodies", "scale", "places", "effects" })
			C.hook("PreRender", "kh2sora_boss_place", "places")
			C.hook("PostRender", "kh2sora_boss_place", "places")
			C.hook("Think", "kh2sora_bossfx", "effects")
			C.hook("PostDrawTranslucentRenderables", "kh2sora_bossfx", "effects")
			C.rest()
			C.swap(KH2Sora, "BossDraw", function(fn) return MobStat.root(C.S, fn, "bodies") end)
			C.part(FindMetaTable("Entity"), "ManipulateBoneScale", "scale", "scaled")
			return C
		end,
		state = function()
			local n, boss = 0, nil
			for _, e in ipairs(KH2Sora.BossAll and KH2Sora.BossAll() or {}) do
				if e.kh2sora_mob then n = n + 1 else boss = "a boss fight" end
			end
			return n, boss, "", ""
		end,
	})
	CreateClientConVar("kh2sora_debug_mob_cost", "0", false, false, "a word = time the pictures of Heartless and Nobodies under that name, 0 = stop")
	cvars.AddChangeCallback("kh2sora_debug_mob_cost", function(_, _, v)
		cost.off()
		hook.Remove("Think", "kh2sora_dbg_mobcost")
		if v == "0" or v == "" then return end
		cost.on()
		cost.begin(v)
		hook.Add("Think", "kh2sora_dbg_mobcost", cost.tick)
	end, "kh2sora_mob_cost")
	return
end

local function host(ply)
	if IsValid(ply) then
		if not (game.SinglePlayer() or ply:IsListenServerHost()) then return nil end
		return ply
	end
	return player.GetHumans()[1]
end

local function allowed(ply, name)
	if not cvTools:GetBool() then
		KH2Sora.Log("debug: ERROR %s refused: kh2sora_debug_tools is 0", name)
		return false
	end
	if IsValid(ply) and not (game.SinglePlayer() or ply:IsListenServerHost()) then
		KH2Sora.Log("debug: ERROR %s refused: host only", name)
		return false
	end
	return true
end

local function nums(args, n)
	local t = {}
	for i = 1, n do
		t[i] = tonumber(args[i] or "")
		if not t[i] then return nil end
	end
	return t
end

concommand.Add("kh2sora_dbg_tp", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_tp") then return end
	local a = nums(args, 4)
	local p = host(ply)
	if not a or not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_tp x y z yaw [pitch]") end
	p:SetPos(Vector(a[1], a[2], a[3]))
	p:SetEyeAngles(Angle(tonumber(args[5] or "") or 0, a[4], 0))
	p:SetLocalVelocity(Vector(0, 0, 0))
	KH2Sora.Log("debug: tp %.1f,%.1f,%.1f yaw=%.1f", a[1], a[2], a[3], a[4])
	if KH2Sora.Reset then KH2Sora.Reset(p, "tp") end
end)

-- dist u in front of p (along his body yaw + off degrees), on the floor under that spot, facing p, velocity zeroed
-- up (aircombo2 task 6, optional): the floor trace starts up + 64 u above his feet and also stops on solid entities (a
-- kh2sora_dbg_box pillar), so the entity stands on top of it
local function putFront(p, ent, dist, off, up)
	local yaw = p.GetYaw and p:GetYaw() or p:EyeAngles().y
	local a = math.rad(yaw + off)
	local spot = p:GetPos() + Vector(math.cos(a), math.sin(a), 0) * dist
	local tr = KH2Sora.MapLine({ start = spot + Vector(0, 0, 64 + (up or 0)), endpos = spot - Vector(0, 0, 256), filter = { p, ent },
		mask = up and MASK_SOLID or nil })
	local pos = tr.Hit and tr.HitPos or spot
	ent:SetPos(pos)
	if ent:IsPlayer() then ent:SetEyeAngles(Angle(0, yaw + off + 180, 0)) else ent:SetAngles(Angle(0, yaw + off + 180, 0)) end
	ent:SetLocalVelocity(Vector(0, 0, 0))
	local ph = ent:GetPhysicsObject()
	if IsValid(ph) and ent:GetMoveType() == MOVETYPE_VPHYSICS then
		ph:SetPos(pos)
		ph:SetAngles(ent:GetAngles()) -- weapons task 9: upright and still (a tumbling drum fell over after the put)
		ph:SetVelocity(Vector(0, 0, 0))
		ph:AddAngleVelocity(-ph:GetAngleVelocity())
		ph:Wake()
	end
	return pos
end

-- kh2sora_dbg_front <class> <dist>: the entity of <class> nearest the host is put <dist> u in front of him (along his
-- body yaw, GetYaw), on the floor under that spot, turned to face him, velocity zeroed (phase 3 task 9: hit tests need the
-- target at a known spot; `spawn` drops it along the camera's aim). Optional 3rd arg: degrees off his facing (+ = left).
-- Optional 4th arg (aircombo2 task 6): up = look for the floor from up u above his feet, solid entities included (on a box).
concommand.Add("kh2sora_dbg_front", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_front") then return end
	local p = host(ply)
	local class, dist, off, up = args[1], tonumber(args[2] or ""), tonumber(args[3] or "0") or 0, tonumber(args[4] or "")
	if not class or not dist or not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_front class dist") end
	local best, bd = nil, math.huge
	for _, e in ipairs(ents.FindByClass(class)) do
		-- "new": the one made last, not the nearest (several of one class, each to its own place: magic2.live R1)
		local d = args[5] == "new" and -e:GetCreationID() or e:GetPos():DistToSqr(p:GetPos())
		if d < bd then best, bd = e, d end
	end
	if not IsValid(best) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_front: no %s", class) end
	local pos = putFront(p, best, dist, off, up)
	KH2Sora.Log("debug: front %s -> %.1f,%.1f,%.1f", tostring(best), pos.x, pos.y, pos.z)
end)

-- kh2sora_dbg_airhold <class> <dist> <deg> <up> <secs>: the same entity, held in the air up u above the host's feet for that time (the
-- long air swings of the forms: a target on the floor is out of reach). A push or blow on it counts but does not move it
concommand.Add("kh2sora_dbg_airhold", function(ply, _, args)
	if not SERVER or not allowed(ply, "kh2sora_dbg_airhold") then return end
	local p, class = host(ply), args[1]
	local dist, deg, up, secs = tonumber(args[2] or ""), tonumber(args[3] or ""), tonumber(args[4] or ""), tonumber(args[5] or "")
	if not class or not secs or not dist or not deg or not up or not IsValid(p) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_airhold class dist deg up secs")
	end
	local best, bd = nil, math.huge
	for _, e in ipairs(ents.FindByClass(class)) do
		local d = e:GetPos():DistToSqr(p:GetPos())
		if d < bd then best, bd = e, d end
	end
	if not IsValid(best) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_airhold: no %s", class) end
	local yaw = p.GetYaw and p:GetYaw() or p:EyeAngles().y
	local a, till = math.rad(yaw + deg), CurTime() + secs
	local pos = p:GetPos() + Vector(math.cos(a) * dist, math.sin(a) * dist, up)
	local function put()
		best:SetPos(pos)
		best:SetAngles(Angle(0, yaw + deg + 180, 0))
		best:SetLocalVelocity(Vector(0, 0, 0))
	end
	put()
	hook.Add("Tick", "kh2sora_dbg_airhold", function()
		if not IsValid(best) or CurTime() > till then return hook.Remove("Tick", "kh2sora_dbg_airhold") end
		put()
	end)
	KH2Sora.Log("debug: airhold %s at %.1f,%.1f,%.1f for %.1f s", tostring(best), pos.x, pos.y, pos.z, secs)
end)

-- kh2sora_dbg_remove <class>: the nearest one goes without dying (review of the enemy HP bar: a target removed while locked)
concommand.Add("kh2sora_dbg_remove", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_remove") then return end
	local p, best, bd = host(ply), nil, math.huge
	if not args[1] or not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_remove class") end
	for _, e in ipairs(ents.FindByClass(args[1])) do
		local d = e:GetPos():DistToSqr(p:GetPos())
		if d < bd and not e:IsPlayer() then best, bd = e, d end
	end
	if not IsValid(best) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_remove: no %s", args[1]) end
	KH2Sora.Log("debug: remove %s", tostring(best))
	best:Remove()
end)

local who -- defined below (the player picker)

-- kh2sora_dbg_rel <class> <li|ht|nu> [who]: every <class> NPC gets that disposition toward the host (or <who>) (D_LI / D_HT / D_NU, priority
-- 99), the live-file way to make a friendly NPC (s6 friends test; ent_fire is not on the live allowlist).
concommand.Add("kh2sora_dbg_rel", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_rel") then return end
	local p = args[3] and who(args[3]) or host(ply) -- s8: optional <who> (the MP neutral test: a remote client's own relation)
	local D = { li = D_LI, ht = D_HT, nu = D_NU }
	local class, d = args[1], D[args[2] or ""]
	if not class or not d or not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_rel class li|ht|nu") end
	local n = 0
	for _, e in ipairs(ents.FindByClass(class)) do
		if e:IsNPC() then
			e:AddEntityRelationship(p, d, 99)
			n = n + 1
		end
	end
	KH2Sora.Log("debug: rel %s -> %s (%d npcs)", class, args[2], n)
end)

-- kh2sora_dbg_hit <react> <ks1> <ks2> <yawdeg>: queue a KH2 hit on the host (sv_hurt.lua KH2Sora.QueueHit). yawdeg =
-- the GMod world yaw the hit pushes toward. Applied only while kh2sora_feature_hurt is 1 (sh_move.lua).
-- Optional 5th arg <who> (aerial recovery task 5: a remote client's Sora, "humanN" / "botN" / UserID; the log then ends
-- " who=<nick>").
concommand.Add("kh2sora_dbg_hit", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_hit") then return end
	local a = nums(args, 4)
	local p = args[5] and who(args[5]) or host(ply)
	if not a or not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_hit react ks1 ks2 yawdeg [who]") end
	if not KH2Sora.QueueHit or not KH2Sora.IsSora(p) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_hit: not Sora") end
	local react, ks1, ks2 = math.floor(a[1]), math.floor(a[2]), math.floor(a[3]) -- Int NetworkVars
	local r = math.rad(a[4])
	KH2Sora.QueueHit(p, { react = react, ks1 = ks1, ks2 = ks2 }, math.cos(r), math.sin(r))
	KH2Sora.Log("debug: hit react=%d ks=%d,%d yaw=%.1f%s", react, ks1, ks2, a[4], args[5] and (" who=" .. p:Nick()) or "")
end)

-- kh2sora_dbg_dmg <class> <dmgtype> <dmg> [dist_u] (aerial recovery task 5): the nearest <class> entity (put dist_u in
-- front of the host at his height first, when given) deals that damage to the host through TakeDamageInfo (attacker =
-- inflictor = that entity), so the real EntityTakeDamage path runs (sv_hurt.lua: Guard, the Aerial Recovery parry, the
-- hurt mapping). Log "debug: dmg <ent> type=%d dmg=%d dist=%.0f" (dist = u between the two origins).
concommand.Add("kh2sora_dbg_dmg", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_dmg") then return end
	local p = host(ply)
	local class, dtype, amount = args[1], tonumber(args[2] or ""), tonumber(args[3] or "")
	local du = tonumber(args[4] or "")
	if not class or not dtype or not amount or not IsValid(p) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_dmg class dmgtype dmg [dist_u]")
	end
	local best, bd = nil, math.huge
	for _, e in ipairs(ents.FindByClass(class)) do
		local d = e:GetPos():DistToSqr(p:GetPos())
		if d < bd then best, bd = e, d end
	end
	if not IsValid(best) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_dmg: no %s", class) end
	if du then
		local yaw = p.GetYaw and p:GetYaw() or p:EyeAngles().y
		local r = math.rad(yaw)
		best:SetPos(p:GetPos() + Vector(math.cos(r), math.sin(r), 0) * du)
		best:SetAngles(Angle(0, yaw + 180, 0))
		best:SetLocalVelocity(Vector(0, 0, 0))
	end
	local dist = best:GetPos():Distance(p:GetPos())
	local d = DamageInfo()
	d:SetDamage(math.floor(amount))
	d:SetDamageType(math.floor(dtype))
	d:SetAttacker(best)
	d:SetInflictor(best)
	d:SetDamagePosition(best:WorldSpaceCenter())
	KH2Sora.Log("debug: dmg %s type=%d dmg=%d dist=%.0f", tostring(best), math.floor(dtype), math.floor(amount), dist)
	p:TakeDamageInfo(d)
end)

-- kh2sora_dbg_arm <weapon>: a live-spawned NPC has no gun; this gives every NPC one, so the real bullet damage path
-- (DMG_BULLET -> core/hitmap.lua rule A) runs. Only HL2 guns NPCs can hold.
local ARM_OK = { weapon_smg1 = true, weapon_ar2 = true, weapon_pistol = true, weapon_shotgun = true }
concommand.Add("kh2sora_dbg_arm", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_arm") then return end
	local w = args[1]
	if not ARM_OK[w or ""] then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_arm weapon_smg1|weapon_ar2|weapon_pistol|weapon_shotgun") end
	local n = 0
	for _, e in ipairs(ents.GetAll()) do
		if e:IsNPC() and e.Give then
			e:Give(w)
			n = n + 1
		end
	end
	KH2Sora.Log("debug: armed %d npc(s) with %s", n, w)
end)

-- kh2sora_dbg_weapon <class>: give the host that weapon if he lacks it and select it (phase 3 task 10 C8: physgun out
-- means no swing; the live allowlist has no `use`). weapon_* classes, plus gmod_tool / gmod_camera (weapons task 3).
local function weaponClass(w)
	return w and (w:match("^weapon_[%w_]+$") or w == "gmod_tool" or w == "gmod_camera")
end

local function giveWeapon(p, w)
	if not p:HasWeapon(w) then p:Give(w) end
	p:SelectWeapon(w)
	timer.Simple(0.2, function()
		if IsValid(p) then
			local aw = p:GetActiveWeapon()
			KH2Sora.Log("debug: weapon active=%s ply=%d kind=%s", IsValid(aw) and aw:GetClass() or "none", p:EntIndex(),
				tostring(KH2Sora.WeaponKind(p)))   -- the kind also logs "WPN kind=.." with kh2sora_debug_weapons 1
		end
	end)
end

concommand.Add("kh2sora_dbg_weapon", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_weapon") then return end
	local p, w = host(ply), args[1]
	if not IsValid(p) or not weaponClass(w) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_weapon weapon_<name>|gmod_tool|gmod_camera")
	end
	giveWeapon(p, w)
end)

-- weapons task 9 follow-up: kh2sora_dbg_ammo <type> <n> gives the host n rounds of an ammo type (SMG1_Grenade, RPG_Round,
-- XBowBolt, ...); kh2sora_dbg_tool <mode> selects a toolgun mode for the host (his client runs "gmod_tool <mode>").
-- Logs "debug: ammo <type> +<n> -> <count>", "debug: tool <mode>".
concommand.Add("kh2sora_dbg_ammo", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_ammo") then return end
	local p, t, n = host(ply), args[1], tonumber(args[2] or "")
	if not IsValid(p) or not t or not t:match("^[%w_]+$") or not n then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_ammo <type> <n>")
	end
	p:GiveAmmo(n, t, true)
	KH2Sora.Log("debug: ammo %s +%d -> %d", t, n, p:GetAmmoCount(t))
end)

-- kh2sora_dbg_gmspawn crate|drum|melon: the host spawns that prop the Q-menu way (his client runs "gm_spawn <model>";
-- the sandbox's own spawn trace and PlayerSpawnedProp; names, as the live allowlist takes no "/"). Log "debug: gmspawn".
local GMSPAWN = { crate = "models/props_junk/wood_crate001a.mdl", drum = "models/props_c17/oildrum001.mdl",
	melon = "models/props_junk/watermelon01.mdl" }
concommand.Add("kh2sora_dbg_gmspawn", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_gmspawn") then return end
	local p, m = host(ply), GMSPAWN[args[1] or ""]
	if not IsValid(p) or not m then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_gmspawn crate|drum|melon")
	end
	p:ConCommand("gm_spawn " .. m)
	KH2Sora.Log("debug: gmspawn %s", m)
end)

-- kh2sora_dbg_throw crate|drum|melon|boom <dist> [speed] [deg] (guard task 6): a prop <dist> u in front of the host
-- (along his body yaw + deg, + = left), 40 u up, flung at him at <speed> u/s (a thrown prop: DMG_CRUSH, the prop is
-- the source). boom = an explosive drum on the floor there that blasts at once (util.BlastDamage 60 in 200 u, DMG_BLAST,
-- the drum is attacker and inflictor) and is removed.
-- Log "debug: throw <what> -> #<idx> at x,y,z v=<speed>".
local THROW = { crate = GMSPAWN.crate, drum = GMSPAWN.drum, melon = GMSPAWN.melon,
	boom = "models/props_c17/oildrum001_explosive.mdl" }
concommand.Add("kh2sora_dbg_throw", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_throw") then return end
	local p, what, dist = host(ply), args[1], tonumber(args[2] or "")
	local speed, off = tonumber(args[3] or "") or 600, tonumber(args[4] or "") or 0
	if not IsValid(p) or not THROW[what or ""] or not dist then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_throw crate|drum|melon|boom dist [speed] [deg]")
	end
	local yaw = p.GetYaw and p:GetYaw() or p:EyeAngles().y
	local a = math.rad(yaw + off)
	local dir = Vector(math.cos(a), math.sin(a), 0)
	local pos = p:GetPos() + dir * dist + Vector(0, 0, what == "boom" and 4 or 40)
	local e = ents.Create("prop_physics")
	if not IsValid(e) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_throw: no prop") end
	e:SetModel(THROW[what])
	e:SetPos(pos)
	e:Spawn()
	e:Activate()
	if what == "boom" then
		-- the drum's own blast (a grenade's): DMG_BLAST 60 within 200 u, the drum as attacker and inflictor (breaking it
		-- with TakeDamage from the world gave no damage event on the host in the first run)
		util.BlastDamage(e, e, pos, 200, 60)
		e:Remove()
		speed = 0
	else
		local ph = e:GetPhysicsObject()
		if IsValid(ph) then ph:SetVelocity(-dir * speed) end
	end
	KH2Sora.Log("debug: throw %s -> #%d at %.1f,%.1f,%.1f v=%.0f", what, e:EntIndex(), pos.x, pos.y, pos.z, speed)
end)

-- kh2sora_dbg_prop crate|drum|melon <dx> <dy> <dz> [lift_u] [lift_s] (Reflect fix round 1): a FROZEN prop_physics at the
-- host's position + (dx, dy, dz) (world axes, u; dz to the prop's origin), optionally lifted lift_u units over lift_s
-- seconds in 0.05 s steps (a physgunned / thruster plate rising into him). Log "debug: prop <what> -> #<idx> at x,y,z top=z".
concommand.Add("kh2sora_dbg_prop", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_prop") then return end
	local p, what = host(ply), args[1]
	local d = { tonumber(args[2] or ""), tonumber(args[3] or ""), tonumber(args[4] or "") }
	if not IsValid(p) or not GMSPAWN[what or ""] or not (d[1] and d[2] and d[3]) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_prop crate|drum|melon dx dy dz [lift_u] [lift_s]")
	end
	local e = ents.Create("prop_physics")
	if not IsValid(e) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_prop: no prop") end
	e:SetModel(GMSPAWN[what])
	e:SetPos(p:GetPos() + Vector(d[1], d[2], d[3]))
	e:Spawn()
	e:Activate()
	local ph = e:GetPhysicsObject()
	if IsValid(ph) then ph:EnableMotion(false) end
	local function top() return e:LocalToWorld(e:OBBMaxs()).z end
	KH2Sora.Log("debug: prop %s -> #%d at %.1f,%.1f,%.1f top=%.1f", what, e:EntIndex(), e:GetPos().x, e:GetPos().y,
		e:GetPos().z, top())
	local lift, secs = tonumber(args[5] or ""), tonumber(args[6] or "")
	if lift and secs and secs > 0 then
		local n = math.max(1, math.floor(secs / 0.05))
		local name = "kh2sora_dbg_prop_" .. e:EntIndex()
		local i = 0
		timer.Create(name, 0.05, n, function()
			if not IsValid(e) then return timer.Remove(name) end
			i = i + 1
			e:SetPos(e:GetPos() + Vector(0, 0, lift / n))
			if i == n then KH2Sora.Log("debug: prop #%d lifted top=%.1f", e:EntIndex(), top()) end
		end)
	end
end)

-- kh2sora_dbg_bank <x> <y> <z> <deg> [yaw] (steepslope work): a frozen smooth plate of 190 x 380 u with its middle at x, y, z, rising by deg
-- toward yaw (0 = +x), the long side level: a bank beside a ramp, a slope too steep to stand on (a fence prop has rails he steps on and posts).
-- kh2sora_dbg_bank with no arguments removes them. Log "debug: bank #<idx> box=.. .. .."
local banks = {}
concommand.Add("kh2sora_dbg_bank", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_bank") then return end
	if #args == 0 then
		for _, e in ipairs(banks) do if IsValid(e) then e:Remove() end end
		banks = {}
		return KH2Sora.Log("debug: bank none")
	end
	local a = nums(args, 4)
	local e = a and ents.Create("prop_physics")
	if not a or not IsValid(e) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_bank x y z deg [yaw]") end
	e:SetModel("models/hunter/plates/plate4x8.mdl")
	e:SetPos(Vector(a[1], a[2], a[3]))
	e:SetAngles(Angle(-a[4], tonumber(args[5] or "") or 0, 0))
	e:Spawn()
	e:Activate()
	local ph = e:GetPhysicsObject()
	if IsValid(ph) then ph:EnableMotion(false) end
	banks[#banks + 1] = e
	local w0, w1 = e:WorldSpaceAABB()
	KH2Sora.Log("debug: bank #%d box=%.0f,%.0f,%.0f .. %.0f,%.0f,%.0f", e:EntIndex(), w0.x, w0.y, w0.z, w1.x, w1.y, w1.z)
end)

concommand.Add("kh2sora_dbg_tool", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_tool") then return end
	local p, m = host(ply), args[1]
	if not IsValid(p) or not m or not m:match("^[%w_]+$") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_tool <mode>")
	end
	p:ConCommand("gmod_tool " .. m)
	KH2Sora.Log("debug: tool %s", m)
end)

-- kh2sora_dbg_noclip 0|1: the host's move type walk / noclip (weapons task 8 fix 1: the melee remap is off while the
-- engine moves him; the live allowlist has no `noclip`). Log "debug: noclip=<0|1> movetype=<n>".
concommand.Add("kh2sora_dbg_noclip", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_noclip") then return end
	local p = host(ply)
	if not IsValid(p) then return end
	p:SetMoveType(args[1] == "1" and MOVETYPE_NOCLIP or MOVETYPE_WALK)
	KH2Sora.Log("debug: noclip=%s movetype=%d", args[1] == "1" and "1" or "0", p:GetMoveType())
end)

-- <who>: a UserID, "host" (the first human) or "botN" (the Nth bot)
function who(s)
	if not s then return nil end
	if s == "host" then return player.GetHumans()[1] end
	local h = s:match("^human(%d+)$")
	if h then return player.GetHumans()[tonumber(h)] end
	local n = s:match("^bot(%d+)$")
	if n then return player.GetBots()[tonumber(n)] end
	local id = tonumber(s)
	if id then
		local p = Player(id)
		if IsValid(p) then return p end
	end
	return nil
end

-- kh2sora_dbg_weapon_as <who> <class>: the same for any player or bot (<who> as below; weapons task 3, bot gun tests)
concommand.Add("kh2sora_dbg_weapon_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_weapon_as") then return end
	local p, w = who(args[1]), args[2]
	-- side job c: Spike for GMod's Stun Club too (spike_club, only when that addon is loaded), for a bot that clubs Sora
	local spike = w == "spike_club" and weapons.GetStored("spike_club") ~= nil
	if not IsValid(p) or not (weaponClass(w) or spike) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_weapon_as <who> weapon_<name>|gmod_tool|gmod_camera|spike_club")
	end
	giveWeapon(p, w)
	if spike then KH2Sora.Log("debug: weapon_as %s spike_club active=%s", p:Nick(), tostring(p:GetActiveWeapon())) end
end)

-- side job c: kh2sora_dbg_spikestun_sim [who]: what Spike for GMod's Stun Club does to a player (spikegmod/catch.lua
-- stunPlayer, read-only copy of its effects: SpikeStunned, NW SpikeStunStart / SpikeStunEnd = now + 48/30 s, a Freeze it
-- marks with SpikeFrozeIt, a timer that lifts its own freeze) on the host (or <who>), for a copy WITHOUT Spike's addon.
-- With Spike loaded use its real swing instead (a bot with spike_club + kh2sora_dbg_fire_as).
concommand.Add("kh2sora_dbg_spikestun_sim", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_spikestun_sim") then return end
	local p = args[1] and who(args[1]) or host(ply)
	if not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_spikestun_sim [who]") end
	if p.SpikeStunned then return KH2Sora.Log("debug: spikestun_sim %s already stunned", p:Nick()) end
	local T = (5 + 1 + 13 + 14 + 15) / 30 -- Spike's G.STUN_TIME (spikegmod/core/gadget_rules.lua)
	p.SpikeStunned = true
	p:SetNWFloat("SpikeStunStart", CurTime())
	p:SetNWFloat("SpikeStunEnd", CurTime() + T)
	p.SpikeFrozeIt = not p:IsFrozen()
	if p.SpikeFrozeIt then p:Freeze(true) end
	KH2Sora.Log("debug: spikestun_sim %s froze=%d t=%.2f", p:Nick(), p.SpikeFrozeIt and 1 or 0, T)
	timer.Create("kh2sora_dbg_unstun_" .. p:EntIndex(), T, 1, function()
		if not IsValid(p) then return end
		p.SpikeStunned = false
		p:SetNWFloat("SpikeStunEnd", 0)
		if p.SpikeFrozeIt then p.SpikeFrozeIt = false; p:Freeze(false) end
		KH2Sora.Log("debug: spikestun_sim %s over frozen=%d", p:Nick(), p:IsFrozen() and 1 or 0)
	end)
end)

-- kh2sora_dbg_strip [who]: strip every weapon (weapons task 7: pose / hold cleanup between frames)
concommand.Add("kh2sora_dbg_strip", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_strip") then return end
	local p = args[1] and who(args[1]) or host(ply)
	if not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_strip [userid|host|humanN|botN]") end
	p:StripWeapons()
	KH2Sora.Log("debug: strip %s", p:Nick())
end)

-- kh2sora_dbg_setpos <who> x y z [reset]: put a player at a world spot (weapons task 7 fix 1: a bot out of the host's PVS).
-- testtools: a 5th arg "reset" = KH2Sora.Reset as kh2sora_dbg_tp (aircombo2 task 6: a remote client put in the air
-- without it logged AFIN hold y= that were not heights). Without it: unchanged.
concommand.Add("kh2sora_dbg_setpos", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_setpos") then return end
	local p, a = who(args[1]), { tonumber(args[2] or ""), tonumber(args[3] or ""), tonumber(args[4] or "") }
	if not IsValid(p) or not (a[1] and a[2] and a[3]) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_setpos <userid|host|humanN|botN> x y z [reset]")
	end
	p:SetPos(Vector(a[1], a[2], a[3]))
	p:SetLocalVelocity(Vector(0, 0, 0))
	KH2Sora.Log("debug: setpos %s -> %.1f,%.1f,%.1f", p:Nick(), a[1], a[2], a[3])
	if args[5] == "reset" and KH2Sora.Reset then KH2Sora.Reset(p, "setpos") end
end)

local function holdLog(when)
	for _, e in ipairs(ents.GetAll()) do
		if e:IsNPC() and not KH2Sora.IsDead(e) then
			local p = e:GetPos()
			KH2Sora.Log("debug: hold %s %s pos=%.1f,%.1f,%.1f mt=%d held=%d holdmt=%s phys=%d", when, tostring(e), p.x, p.y, p.z, e:GetMoveType(),
				e:GetNW2Bool("kh2sora_held", false) and 1 or 0, tostring(e.kh2sora_holdmt), e.kh2sora_phys and 1 or 0)
		end
	end
end
local function gameCmd(op, name)
	holdLog("before_" .. op)
	if op ~= "save" and KH2Sora.Live and KH2Sora.Live.rearm then KH2Sora.Live.rearm() end
	game.ConsoleCommand(op .. " " .. name .. "\n")
	if op == "save" then timer.Simple(0.5, function() holdLog("after_save") end) end
end
local GAME_OPS = { save = true, changelevel = true } -- GMod blocks "load" from Lua: start the copy with +load <name>
concommand.Add("kh2sora_dbg_game", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_game") then return end
	if not GAME_OPS[args[1] or ""] or not (args[2] or ""):match("^[%w_]+$") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_game save|changelevel <name>")
	end
	gameCmd(args[1], args[2])
end)
local HOLD_ROWS = { push = { react = 3, ks1 = 100, ks2 = 100 }, blow = { react = 4, ks1 = 100, ks2 = 100 }, catch = { react = 5, ks1 = 150, ks2 = 250, swirl = 10 },
	lift = { react = 5, ks1 = 150, ks2 = 150, swirl = 0 } }
concommand.Add("kh2sora_dbg_hold", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_hold") then return end
	local p, class, row, op, name, n = host(ply), args[1], HOLD_ROWS[args[2] or ""], args[3], args[4] or "", tonumber(args[5] or "")
	if not IsValid(p) or not row or (op and (not GAME_OPS[op] or not name:match("^[%w_]+$") or not n)) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_hold <class> push|blow|catch|lift [save|changelevel <name> <ticks>]")
	end
	local e, bd = nil, math.huge
	for _, c in ipairs(ents.FindByClass(class)) do
		local d = c:GetPos():DistToSqr(p:GetPos())
		if c:IsNPC() and not KH2Sora.IsDead(c) and d < bd then e, bd = c, d end
	end
	if not e then return KH2Sora.Log("debug: ERROR kh2sora_dbg_hold: no %s", class) end
	holdLog("start")
	local d = e:GetPos() - p:GetPos()
	d.z = 0
	d:Normalize()
	local live, stop = KH2Sora.AttackLive, engine.TickCount() + 400
	if row.react == 5 then
		KH2Sora.AttackLive = function(by, swing, st)
			if swing == -1 then return engine.TickCount() < stop end
			return live(by, swing, st)
		end
	end
	local res = KH2Sora.ReactStart(p, e, "npc", include("kh2sora/core/react.lua").plan(row), row, d, { swing = -1, stop = 80 })
	KH2Sora.Log("debug: hold %s -> %s", args[2], tostring(res))
	if not op then return end
	local left = math.max(1, n)
	hook.Add("Tick", "kh2sora_dbg_hold", function()
		left = left - 1
		if left > 0 then return end
		hook.Remove("Tick", "kh2sora_dbg_hold")
		gameCmd(op, name)
	end)
end)
hook.Add("Restored", "kh2sora_dbg_hold", function()
	-- a copy started with +load has kh2sora_debug_tools 0 here: -Live (the reader's seed) counts as well
	local live = GetConVar("kh2sora_live_enable")
	if not (cvTools:GetBool() or (live and live:GetBool()) or (KH2Sora.Live and KH2Sora.Live.runId)) then return end
	holdLog("restored_hook")
	-- server ticks, not timers: the clock jumps when a save is loaded, so timers of 0, 0.1 and 2 s all ran in one tick (measured)
	local n, from = 0, {}
	hook.Add("Tick", "kh2sora_dbg_hold_load", function()
		n = n + 1
		if n == 7 then holdLog("after_load") end
		if n == 133 then
			holdLog("after_2s")
			for _, e in ipairs(ents.GetAll()) do
				if e:IsNPC() and not KH2Sora.IsDead(e) then
					from[e] = e:GetPos()
					e:SetLastPosition(e:GetPos() + Vector(0, 200, 0))
					e:SetSchedule(SCHED_FORCED_GO_RUN)
				end
			end
		end
		if n < 333 then return end
		hook.Remove("Tick", "kh2sora_dbg_hold_load")
		holdLog("after_walk")
		for e, q in pairs(from) do
			if IsValid(e) then KH2Sora.Log("debug: hold walk %s d=%.1f mt=%d", tostring(e), (e:GetPos() - q):Length2D(), e:GetMoveType()) end
		end
		KH2Sora.Log("debug: hold done")
	end)
end)

-- kh2sora_dbg_npc_clear: every NPC gone (between two cases). Log "debug: npc_clear n=<count>"
concommand.Add("kh2sora_dbg_npc_clear", function(ply)
	if not allowed(ply, "kh2sora_dbg_npc_clear") then return end
	local n = 0
	for _, e in ipairs(ents.GetAll()) do
		if e:IsNPC() then n = n + 1; e:Remove() end
	end
	KH2Sora.Log("debug: npc_clear n=%d", n)
end)

-- kh2sora_dbg_ent <class|who> <op> ...: one test target (the <class> entity nearest the host, or a player), for the catch
-- cases of tests/live/master_mp2.live:
--   front <dist> <deg> [who]   dist u in front of <who> (default the host), deg off his facing (+ = left), on the floor
--   still [up]                 MOVETYPE_NONE (an NPC that never falls by itself), lifted <up> u first
--   aimby <who>                <who> looks at its middle (then `kh2sora_dbg_cmd_as <who> attack 1`: his physgun takes it)
--   freeze | loose             its physics object's motion off / on
--   parent | off               parented to a new frozen crate where it stands / unparented (the crate is removed)
--   open | shut                a door
--   remove                     gone (doors, jeeps, crates, NPCs of one test)
--   all                        one "debug: at <ent> pos=x,y,z mt=<movetype> held=<0|1>" line for each living one of the class
--   speed <ticks>              its highest speed and the nearest it came to each player in that time: "debug: speed <ent> max=<u/s> near=<nick>:<u> .."
--   where                      "debug: ent <ent> pos=x,y,z gap=<u over the floor> mt=<movetype> held=<0|1> parent=<0|1> hp=<n>"
--   track <ticks>              that many server ticks (at most 400), each: "TRACK n=<tick> ent=<ent> pos=x,y,z d=<moved this tick> v=<velocity>
--                              mt= held= seq=<sequence> | <host> pos=x,y,z atk=<swing> gfr=" (formroot: what moves A302's target, D-FR-9)
concommand.Add("kh2sora_dbg_ent", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_ent") then return end
	local h, e, op = host(ply), who(args[1]), args[2]
	if not IsValid(h) or not args[1] then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_ent <class|who> <op>") end
	if not e then
		local bd = math.huge
		for _, c in ipairs(ents.FindByClass(args[1])) do
			local d = c:GetPos():DistToSqr(h:GetPos())
			if d < bd and not (c.IsNPC and c:IsNPC() and KH2Sora.IsDead(c)) then e, bd = c, d end
		end
	end
	if not IsValid(e) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_ent: no %s", args[1]) end
	local ph = e:GetPhysicsObject()
	if op == "front" then
		local p, dist = args[5] and who(args[5]) or h, tonumber(args[3] or "")
		if not IsValid(p) or not dist or p == e then return KH2Sora.Log("debug: ERROR kh2sora_dbg_ent front: dist deg [who]") end
		putFront(p, e, dist, tonumber(args[4] or "0") or 0)
	elseif op == "aimby" then
		local p = who(args[3])
		if not IsValid(p) or p == e then return KH2Sora.Log("debug: ERROR kh2sora_dbg_ent aimby: <who>") end
		p:SetEyeAngles((e:WorldSpaceCenter() - p:EyePos()):Angle())
	elseif op == "still" then
		e:SetPos(e:GetPos() + Vector(0, 0, tonumber(args[3] or "") or 0))
		e:SetMoveType(MOVETYPE_NONE)
	elseif op == "freeze" or op == "loose" then
		if not IsValid(ph) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_ent %s: no physics object", op) end
		ph:EnableMotion(op == "loose")
		if op == "loose" then ph:Wake() end
	elseif op == "parent" then
		local c = ents.Create("prop_physics")
		if not IsValid(c) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_ent parent: no crate") end
		c:SetModel(GMSPAWN.crate)
		c:SetPos(e:GetPos())
		c:Spawn()
		local cp = c:GetPhysicsObject()
		if IsValid(cp) then cp:EnableMotion(false) end
		c:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
		e:SetParent(c)
		e.kh2sora_dbgparent = c
	elseif op == "all" then
		for _, c in ipairs(ents.FindByClass(e:GetClass())) do
			if not (c:IsNPC() and KH2Sora.IsDead(c)) then
				local p = c:GetPos()
				KH2Sora.Log("debug: at %s pos=%.1f,%.1f,%.1f mt=%d held=%d", tostring(c), p.x, p.y, p.z, c:GetMoveType(),
					c:GetNW2Bool("kh2sora_held", false) and 1 or 0)
			end
		end
		return
	elseif op == "speed" then
		local n, i, max, near = math.max(1, math.floor(tonumber(args[3] or "") or 66)), 0, 0, {}
		local name = "kh2sora_dbg_speed_" .. e:EntIndex()
		hook.Add("Tick", name, function()
			i = i + 1
			if IsValid(e) then
				max = math.max(max, e:GetVelocity():Length())
				for _, p in ipairs(player.GetAll()) do
					near[p] = math.min(near[p] or math.huge, e:WorldSpaceCenter():Distance(p:WorldSpaceCenter()))
				end
			end
			if i < n and IsValid(e) then return end
			hook.Remove("Tick", name)
			local row = {}
			for p, d in pairs(near) do row[#row + 1] = string.format("%s:%.0f", IsValid(p) and p:Nick() or "?", d) end
			table.sort(row)
			KH2Sora.Log("debug: speed %s max=%.0f near=%s", tostring(e), max, table.concat(row, " "))
		end)
		return
	elseif op == "open" or op == "shut" then
		e:Fire(op == "open" and "Open" or "Close")
	elseif op == "remove" then
		KH2Sora.Log("debug: ent %s remove", tostring(e))
		return e:Remove()
	elseif op == "off" then
		e:SetParent(NULL)
		if IsValid(e.kh2sora_dbgparent) then e.kh2sora_dbgparent:Remove() end
		e.kh2sora_dbgparent = nil
	elseif op == "track" then
		local left, n, last = math.Clamp(math.floor(tonumber(args[3] or "") or 0), 0, 400), 0, e:GetPos()
		hook.Add("Tick", "kh2sora_dbg_track", function()
			if n >= left or not IsValid(e) or not IsValid(h) then return hook.Remove("Tick", "kh2sora_dbg_track") end
			n = n + 1
			local q, v, o = e:GetPos(), e:GetVelocity(), h:GetPos()
			local d = q - last
			last = q
			KH2Sora.Log("TRACK n=%d ent=%s pos=%.1f,%.1f,%.1f d=%.1f,%.1f v=%.0f,%.0f mt=%d held=%d seq=%s | host pos=%.1f,%.1f,%.1f atk=%s gfr=%d", n,
				tostring(e), q.x, q.y, q.z, d.x, d.y, v.x, v.y, e:GetMoveType(), e:GetNW2Bool("kh2sora_held", false) and 1 or 0,
				tostring(e:GetSequenceName(e:GetSequence())), o.x, o.y, o.z, tostring(h.GetKS_atk and h:GetKS_atk()), h.GetKS_gfr and h:GetKS_gfr() or 0)
		end)
	elseif op ~= "where" then
		return KH2Sora.Log("debug: ERROR kh2sora_dbg_ent: op %s", tostring(op))
	end
	local p = e:GetPos()
	local tr = KH2Sora.MapLine({ start = p + Vector(0, 0, 1), endpos = p - Vector(0, 0, 16384), filter = e })
	KH2Sora.Log("debug: ent %s %s pos=%.1f,%.1f,%.1f gap=%.1f mt=%d held=%d parent=%d hp=%d", tostring(e), op, p.x, p.y, p.z,
		p.z - tr.HitPos.z, e:GetMoveType(), e:GetNW2Bool("kh2sora_held", false) and 1 or 0, IsValid(e:GetParent()) and 1 or 0,
		e:Health())
end)

concommand.Add("kh2sora_dbg_make", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_make") then return end
	local h, op, dist = host(ply), args[1], tonumber(args[2] or "")
	if not IsValid(h) or not dist or (op ~= "door" and op ~= "jeep") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_make door|jeep dist [deg] [driver]")
	end
	local e = ents.Create(op == "door" and "prop_door_rotating" or "prop_vehicle_jeep_old")
	if not IsValid(e) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_make: no %s", op) end
	if op == "door" then
		e:SetModel("models/props_c17/door01_left.mdl")
		for k, v in pairs({ hardware = "1", distance = "90", speed = "100", returndelay = "-1", spawnflags = "8192" }) do e:SetKeyValue(k, v) end
	else
		e:SetModel("models/buggy.mdl")
		e:SetKeyValue("vehiclescript", "scripts/vehicles/jeep_test.txt")
	end
	local p = putFront(h, e, dist, tonumber(args[3] or "0") or 0)
	e:SetPos(p + Vector(0, 0, op == "door" and 54 or 4)) -- (the door model's origin is its middle)
	e:Spawn()
	e:Activate()
	local d = args[4] and who(args[4]) or nil
	if IsValid(d) and op == "jeep" then d:EnterVehicle(e) end
	local lo, hi = e:WorldSpaceAABB()
	KH2Sora.Log("debug: make %s box x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f", op, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z) -- (magic2.live R2: round it or through it)
	KH2Sora.Log("debug: make %s #%d driver=%s", op, e:EntIndex(), IsValid(d) and d:Nick() or "-")
end)

concommand.Add("kh2sora_dbg_walk", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_walk") then return end
	local class, n = args[1], tonumber(args[2] or "")
	if not class or not n then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_walk class ticks") end
	local from = {}
	for _, e in ipairs(ents.FindByClass(class)) do
		if e:IsNPC() and not KH2Sora.IsDead(e) then from[e] = e:GetPos() end
	end
	timer.Simple(n * engine.TickInterval(), function()
		local all, walked = 0, 0
		for e, p0 in pairs(from) do
			if IsValid(e) then
				local p = e:GetPos()
				local d = (p - p0):Length2D()
				local one = Vector(1, 1, 1)
				local function hull(to)
					return util.TraceHull({ start = p, endpos = to, mins = e:OBBMins() + one, maxs = e:OBBMaxs() - one, filter = e, mask = MASK_NPCSOLID })
				end
				local tr = hull(p - Vector(0, 0, 16384))
				all, walked = all + 1, walked + (d > 10 and 1 or 0)
				KH2Sora.Log("debug: walk ent=%s d=%.1f mt=%d held=%d gap=%.1f inside=%d at=%.1f,%.1f,%.1f in=%s", tostring(e), d, e:GetMoveType(),
					e:GetNW2Bool("kh2sora_held", false) and 1 or 0, p.z - tr.HitPos.z, tr.StartSolid and 1 or 0, p.x, p.y, p.z, tr.StartSolid and tostring(tr.Entity) or "-")
			end
		end
		KH2Sora.Log("debug: walk %s n=%d walked=%d", class, all, walked)
	end)
end)

-- kh2sora_dbg_rewind <shooter> <target> [s] (shadowlag): where lag compensation puts the target for the shooter's commands, next to the
-- target's put-backs (kh2sora_debug_move 1): "debug: rewind .." for every command up to 20 ticks after a put-back of over 4 u, with its
-- two places. Lag compensation reads between two kept places, so compare the line of rewind places with both (shadowlag_mp 2026-12-15:
-- no place was within 0.5 u of either in the tick itself).
concommand.Add("kh2sora_dbg_rewind", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_rewind") then return end
	local s, t, till = who(args[1]), who(args[2]), CurTime() + (tonumber(args[3] or "") or 10)
	if not IsValid(s) or not IsValid(t) or s == t then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_rewind <shooter> <target> [s]") end
	t.kh2soraPutLog = nil
	hook.Add("FinishMove", "kh2sora_dbg_rewind", function(p)
		if CurTime() > till or not IsValid(s) or not IsValid(t) then hook.Remove("FinishMove", "kh2sora_dbg_rewind") return end
		if p ~= s or not t.kh2soraPutLog then return end
		s:LagCompensation(true)
		local at = t:GetPos()
		s:LagCompensation(false)
		for _, r in ipairs(t.kh2soraPutLog) do
			local back = engine.TickCount() - r.tc
			if back <= 20 and (r.o - r.d):Length() > 4 then
				KH2Sora.Log("debug: rewind tc=%d back=%d at=%.2f,%.2f shadow=%.2f,%.2f draw=%.2f,%.2f", engine.TickCount(), back, at.x, at.y,
					r.o.x, r.o.y, r.d.x, r.d.y)
			end
		end
	end)
end)

-- kh2sora_dbg_nudge <who> <u> <gfr> tick|think [n] (pushfix, tests/live/pushfix_mp.live): somebody else's small teleport
-- against the physics shadow's pull. touch = s since an actor touched him; side > 0: that actor is ahead of him (then
-- today's shadow rule puts any small step back), < 0: he is past it
local function nudgeStep(p, st, via)
	if not IsValid(p) or CurTime() > st.give_up then
		KH2Sora.Log("debug: nudge via=%s gave up", via)
		return true
	end
	if st.done == 0 and (p:GetMode() ~= 12 or p:GetKS_swing() == st.swing or p:GetModeGFR() < st.gfr) then return false end
	local yaw = math.rad(p:GetYaw())
	local f, from = Vector(math.cos(yaw), math.sin(yaw), 0), p:GetPos()
	local age, side = -1, 0
	for ent, tc in pairs(p.kh2soraPushTouch or {}) do
		local a = CurTime() - tc.t
		if IsValid(ent) and (age < 0 or a < age) then age, side = a, (ent:GetPos() - from):Dot(f) end
	end
	p:SetPos(from - f * st.u)
	st.done = st.done + 1
	KH2Sora.Log("debug: nudge %s via=%s %d/%d tc=%d u=%.1f gfr=%d touch=%.3f side=%.1f from=%.3f,%.3f", p:Nick(), via, st.done, st.n,
		engine.TickCount(), st.u, p:GetModeGFR(), age, side, from.x, from.y)
	return st.done >= st.n
end
if SERVER then
	scripted_ents.Register({ Type = "point", Base = "base_point", Think = function(self)
		if not self.kh2soraNudge or nudgeStep(self.kh2soraWho, self.kh2soraNudge, "think") then
			self:Remove()
			return
		end
		self:NextThink(CurTime())
		return true
	end }, "kh2sora_dbg_nudger")
end
concommand.Add("kh2sora_dbg_nudge", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_nudge") then return end
	local p, u, gfr, via, n = who(args[1]), tonumber(args[2] or ""), tonumber(args[3] or ""), args[4], tonumber(args[5] or "1")
	if not IsValid(p) or not p.GetKS_swing or not u or not gfr or not n or (via ~= "tick" and via ~= "think") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_nudge <userid|host|humanN|botN> <u> <gfr> tick|think [n]")
	end
	local st = { u = u, gfr = gfr, n = n, done = 0, swing = p:GetKS_swing(), give_up = CurTime() + 3 }
	if via == "think" then
		local e = ents.Create("kh2sora_dbg_nudger")
		if not IsValid(e) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_nudge: could not create") end
		e.kh2soraNudge, e.kh2soraWho = st, p
		e:Spawn()
		e:NextThink(CurTime())
	else
		hook.Add("Tick", "kh2sora_dbg_nudge", function()
			if nudgeStep(p, st, "tick") then hook.Remove("Tick", "kh2sora_dbg_nudge") end
		end)
	end
end)

-- kh2sora_dbg_animevent <who> attack|reload: the player's third-person anim event, sent by the server to every client
-- (weapons task 7 fix 1: a bot's shot kick seen on the host's client; bots do not press +attack)
concommand.Add("kh2sora_dbg_animevent", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_animevent") then return end
	local p = who(args[1])
	local ev = ({ attack = PLAYERANIMEVENT_ATTACK_PRIMARY, reload = PLAYERANIMEVENT_RELOAD })[args[2] or ""]
	if not IsValid(p) or not ev then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_animevent <userid|host|humanN|botN> attack|reload")
	end
	p:DoAnimationEvent(ev, 0)
	KH2Sora.Log("debug: animevent %s %s", p:Nick(), args[2])
end)

-- kh2sora_dbg_fire_as <who> <ticks>: that player holds +attack for <ticks> server ticks (StartCommand; bots do not
-- take console input) - a real shot through the weapon (weapons task 7 fix 1: a bot's kick seen on the host)
concommand.Add("kh2sora_dbg_fire_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_fire_as") then return end
	local p, n = who(args[1]), tonumber(args[2] or "")
	if not IsValid(p) or not n then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_fire_as <who> ticks") end
	p.kh2soraFireTicks = math.floor(n)
	KH2Sora.Log("debug: fire_as %s ticks=%d", p:Nick(), p.kh2soraFireTicks)
end)
hook.Add("StartCommand", "kh2sora_dbg_fire_as", function(p, cmd)
	local n = p.kh2soraFireTicks
	if not n then return end
	if n <= 0 then
		p.kh2soraFireTicks = nil
		return
	end
	p.kh2soraFireTicks = n - 1
	cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_ATTACK))
end)

-- kh2sora_dbg_bot_move <who> <fwd> <yaw deg/s> <pitch amp deg> [period s]: that player's commands (StartCommand; bots take
-- no console input) get forward move <fwd> (0..1 of 10000), the view yaw turning at <yaw deg/s> and the pitch swept
-- +-<amp> deg over <period> s (default 4); all 0 = stop (T11 fix round 3: the arm cost and pole stability with bots
-- running, turning and aiming)
concommand.Add("kh2sora_dbg_bot_move", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_bot_move") then return end
	local p = who(args[1])
	local f, y, a = tonumber(args[2] or ""), tonumber(args[3] or ""), tonumber(args[4] or "")
	if not IsValid(p) or not p:IsBot() or not f or not y or not a then -- fix round 4 (m-b): bots only
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_bot_move <bot> fwd yawdps pitchamp [period]")
	end
	if f == 0 and y == 0 and a == 0 then
		p.kh2soraBotMove = nil
		p.kh2soraBotHold = p:EyeAngles()
	else
		p.kh2soraBotMove = { f = f, y = y, a = a, per = tonumber(args[5] or "") or 4, t0 = CurTime(), yaw = p:EyeAngles().y }
		p.kh2soraBotHold = nil
	end
	KH2Sora.Log("debug: bot_move %s fwd=%.2f yaw=%.0f pitch=%.0f", p:Nick(), f, y, a)
end)
hook.Add("StartCommand", "kh2sora_dbg_bot_move", function(p, cmd)
	local m, hold = p.kh2soraBotMove, p.kh2soraBotHold
	if not (m or hold) then return end
	if not cvTools:GetBool() then -- fix round 4 (m-b): nothing keeps steering once the debug tools are off
		p.kh2soraBotMove, p.kh2soraBotHold = nil, nil
		return
	end
	if not m then
		cmd:SetViewAngles(hold) -- kh2sora_dbg_put / a stopped move: the bot keeps its view (GMod's bot think turns it)
		return
	end
	m.yaw = m.yaw + m.y * engine.TickInterval()
	local t = CurTime() - m.t0
	cmd:SetViewAngles(Angle(m.a * math.sin(2 * math.pi * t / m.per), m.yaw, 0))
	cmd:SetForwardMove(m.f * 10000)
	cmd:SetSideMove(0)
end)

-- ---------------------------------------------------------------- Drive Forms (drive task 7; sv_drive.lua)
concommand.Add("kh2sora_dbg_drive_fill", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_drive_fill") then return end
	local n = args[1] == "full" and math.huge or tonumber(args[1] or "")
	local p = args[2] and who(args[2]) or host(ply)
	if not n or not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_drive_fill <points|full> [who]") end
	if not KH2Sora.DriveFill or not KH2Sora.IsSora(p) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_drive_fill: not Sora") end
	local g = KH2Sora.DriveFill(p, n)
	KH2Sora.Log("debug: drive_fill %s pts=%d", p:Nick(), g.pts)
end)

concommand.Add("kh2sora_dbg_form_left", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_form_left") then return end
	local n = tonumber(args[1] or "")
	local p = args[2] and who(args[2]) or host(ply)
	if not n or not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_form_left <gfr> [who]") end
	if not KH2Sora.DriveFormLeft then return KH2Sora.Log("debug: ERROR kh2sora_dbg_form_left: no sv_drive") end
	local g, why = KH2Sora.DriveFormLeft(p, n)
	if not g then return KH2Sora.Log("debug: ERROR kh2sora_dbg_form_left %s: %s", p:Nick(), tostring(why)) end
	KH2Sora.Log("debug: form_left %s left=%d total=%d", p:Nick(), g.left, g.total)
end)

local FormsD = include("kh2sora/core/forms.lua") -- master task 1
concommand.Add("kh2sora_dbg_drive_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_drive_as") then return end
	local p, what = who(args[1]), args[2]
	local fid = FormsD.id_of(what)
	local op = (what == "revert") and 2 or (fid and 1 or nil)
	if not IsValid(p) or not op or not KH2Sora.DriveRequest then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_drive_as <userid|host|humanN|botN> <form key>|revert")
	end
	local ok, why = KH2Sora.DriveRequest(p, op, op == 1 and fid or 0, "dbg")
	KH2Sora.Log("debug: drive_as %s %s -> %s%s", p:Nick(), what, ok and "ok" or "refused", ok and "" or (" " .. tostring(why)))
end)

-- kh2sora_dbg_limit_as <who> <sonic_rave|ars_arcanum|strike_raid|ragnarok> (limit task 9): that player's Limit command, by the net
-- message's path; kh2sora_dbg_react_as <who>: his follow-up press, taken by his next Loco step (server only, as dbg_cast_as)
local LimitD = include("kh2sora/core/limit.lua")
concommand.Add("kh2sora_dbg_limit_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_limit_as") then return end
	local p, i = who(args[1]), LimitD.id_of(args[2])
	if not IsValid(p) or not i or not KH2Sora.DriveRequest then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_limit_as <userid|host|humanN|botN> <sonic_rave|ars_arcanum|strike_raid|ragnarok>")
	end
	local ok, why = KH2Sora.DriveRequest(p, 3, i, "dbg")
	KH2Sora.Log("debug: limit_as %s %s -> %s%s", p:Nick(), args[2], ok and "ok" or "refused", ok and "" or (" " .. tostring(why)))
end)
concommand.Add("kh2sora_dbg_react_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_react_as") then return end
	local p = who(args[1])
	if not IsValid(p) or not KH2Sora.IsSora(p) or not p.SetKS_rc_latch then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_react_as <userid|host|humanN|botN> (a Sora)")
	end
	p:SetKS_rc_latch(true)
	KH2Sora.Log("debug: react_as %s atk=%d gfr=%d", p:Nick(), p:GetKS_atk(), p:GetModeGFR())
end)

-- kh2sora_dbg_mp <n|full|charge> [who] (magic task 1; sv_mp.lua)
concommand.Add("kh2sora_dbg_mp", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_mp") then return end
	local a = args[1]
	local n = tonumber(a or "")
	local p = args[2] and who(args[2]) or host(ply)
	if not IsValid(p) or not (n or a == "full" or a == "charge") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_mp <n|full|charge> [who]")
	end
	if not KH2Sora.MPOf or not KH2Sora.MPOf(p) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_mp: not Sora, or MP is off") end
	if n then
		KH2Sora.MPSet(p, n)
	elseif a == "full" then
		KH2Sora.MPFill(p, "dbg")
	else
		KH2Sora.MPSet(p, 0)
		KH2Sora.MPSpend(p, 255, "dbg")
	end
	local m = KH2Sora.MPOf(p)
	KH2Sora.Log("debug: mp %s mp=%d/%d charge=%.0f", p:Nick(), m.mp, m.max, m.charge)
end)

-- kh2sora_dbg_cast_as <who> <slot 1..4> (magic task 8): that player's shortcut press, taken by his next Loco step (server only: his own
-- client sees it as a correction); kh2sora_dbg_spell_list: the live spell objects
concommand.Add("kh2sora_dbg_cast_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_cast_as") then return end
	local p, slot = who(args[1]), tonumber(args[2] or "")
	if not IsValid(p) or not (slot == 1 or slot == 2 or slot == 3 or slot == 4) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_cast_as <userid|host|humanN|botN> <1..4>")
	end
	if not KH2Sora.IsSora(p) or not p.SetKS_cast_latch then return KH2Sora.Log("debug: ERROR kh2sora_dbg_cast_as: not Sora") end
	p:SetKS_cast_latch(slot)
	KH2Sora.Log("debug: cast_as %s slot=%d", p:Nick(), slot)
end)
concommand.Add("kh2sora_dbg_spell_list", function(ply)
	if not allowed(ply, "kh2sora_dbg_spell_list") or not KH2Sora.SpellList then return end
	local l = KH2Sora.SpellList()
	for _, o in ipairs(l) do
		KH2Sora.Log("debug: spell ply=%d serial=%d kind=%s lv=%d fin=%d gfr=%d", o.ply, o.serial, o.kind, o.lv, o.fin and 1 or 0, o.gfr)
	end
	KH2Sora.Log("debug: spells %d", #l)
end)

-- anti task 5 (sv_anti.lua)
concommand.Add("kh2sora_dbg_antipts", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_antipts") then return end
	local n = tonumber(args[1] or "")
	local p = args[2] and who(args[2]) or host(ply)
	if not n or not IsValid(p) or not KH2Sora.AntiSetPts then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_antipts <n> [who]") end
	KH2Sora.Log("debug: antipts %s pts=%d", p:Nick(), KH2Sora.AntiSetPts(p, n))
end)
concommand.Add("kh2sora_dbg_antiforce", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_antiforce") then return end
	local p = args[2] and who(args[2]) or host(ply)
	if (args[1] ~= "0" and args[1] ~= "1") or not IsValid(p) or not KH2Sora.AntiForce then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_antiforce <0|1> [who]")
	end
	KH2Sora.AntiForce(p, args[1] == "1")
	KH2Sora.Log("debug: antiforce %s %s", p:Nick(), args[1])
end)

-- kh2sora_dbg_shot_info (wisdom task 8): Wisdom's live bullets on the server, per player and in all
concommand.Add("kh2sora_dbg_shot_info", function(ply)
	if not allowed(ply, "kh2sora_dbg_shot_info") then return end
	if not KH2Sora.ShotList then return KH2Sora.Log("debug: ERROR kh2sora_dbg_shot_info: no sv_shots") end
	local n, per = 0, {}
	for _, b in ipairs(KH2Sora.ShotList()) do
		n = n + 1
		per[b.ply] = (per[b.ply] or 0) + 1
	end
	local t = {}
	for p, c in pairs(per) do t[#t + 1] = string.format("%d:%d", IsValid(p) and p:EntIndex() or 0, c) end
	table.sort(t)
	local c = KH2Sora.ShotCost()
	KH2Sora.Log("debug: shot_info n=%d by=%s | since the last one: ticks=%d most=%d ms=%.3f max=%.3f finds=%d traces=%d", n,
		#t > 0 and table.concat(t, ",") or "-", c.ticks, c.most, c.ticks > 0 and c.ms / c.ticks or 0, c.max, c.finds, c.traces)
end)

-- kh2sora_dbg_block fence|door <dist> [side_u] (wisdom review I2): a solid thing in front of the host, square to him. fence = a wide
-- frozen prop_physics (he can hit it), door = a closed prop_door_rotating (he cannot); final review: slope = the fence leaning back to a
-- 55 deg slope (no floor for him), plate = the door lying flat, trigger = a trigger_multiple box of 120 u. Log "debug: block <what> -> #<idx> box=.. .. .."
local BLOCK = { fence = { "prop_physics", "models/props_c17/fence01a.mdl" }, door = { "prop_door_rotating", "models/props_c17/door01_left.mdl" } }
BLOCK.slope = { BLOCK.fence[1], BLOCK.fence[2], tilt = 35 }
BLOCK.plate = { BLOCK.door[1], BLOCK.door[2], tilt = 90 }
BLOCK.trigger = { "trigger_multiple", box = 60 }
local blocks = {}
concommand.Add("kh2sora_dbg_unblock", function(ply) -- removes them again
	if not allowed(ply, "kh2sora_dbg_unblock") then return end
	for _, e in ipairs(blocks) do if IsValid(e) then e:Remove() end end
	KH2Sora.Log("debug: unblock n=%d", #blocks)
	blocks = {}
end)
concommand.Add("kh2sora_dbg_block", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_block") then return end
	local p, b, dist, side = host(ply), BLOCK[args[1] or ""], tonumber(args[2] or ""), tonumber(args[3] or "0")
	if not IsValid(p) or not b or not dist or not side then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_block fence|door|slope|plate|trigger dist [side_u]")
	end
	local e = ents.Create(b[1])
	if not IsValid(e) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_block: no %s", b[1]) end
	local yaw = p.GetYaw and p:GetYaw() or p:EyeAngles().y
	local a = math.rad(yaw)
	if b[2] then e:SetModel(b[2]) end
	e:SetAngles(Angle(0, b.box and 0 or yaw, 0))
	e:Spawn()
	e:Activate()
	if b.box then
		e:SetSolid(SOLID_BBOX)
		e:SetCollisionBounds(Vector(-b.box, -b.box, 0), Vector(b.box, b.box, b.box))
		e:SetTrigger(true)
		e:SetNotSolid(true)
	end
	local mn, mx = e:OBBMins(), e:OBBMaxs()
	if mx.x - mn.x > mx.y - mn.y then e:SetAngles(Angle(0, yaw + 90, 0)) end -- the flat side to him
	local mid = e:LocalToWorld((mn + mx) * 0.5) - e:GetPos()
	local at = p:GetPos() + Vector(math.cos(a), math.sin(a), 0) * dist + Vector(-math.sin(a), math.cos(a), 0) * side
	e:SetPos(Vector(at.x - mid.x, at.y - mid.y, at.z - mn.z))
	local ph = e:GetPhysicsObject()
	if IsValid(ph) then ph:EnableMotion(false) end
	if b.tilt then -- the top leans away from him
		local ang = e:GetAngles()
		ang:RotateAroundAxis(Vector(-math.sin(a), math.cos(a), 0), b.tilt)
		e:SetAngles(ang)
		e:SetPos(e:GetPos() + Vector(0, 0, p:GetPos().z - (e:WorldSpaceAABB()).z))
	end
	blocks[#blocks + 1] = e
	local w0, w1 = e:WorldSpaceAABB()
	KH2Sora.Log("debug: block %s -> #%d box=%.0f,%.0f,%.0f .. %.0f,%.0f,%.0f", args[1], e:EntIndex(), w0.x, w0.y, w0.z, w1.x, w1.y, w1.z)
end)

if SERVER then
	concommand.Add("kh2sora_dbg_hook_cost", function(ply, _, args)
		if not allowed(ply, "kh2sora_dbg_hook_cost") then return end
		hookCost(args, { { "Move", "kh2sora_move" }, { "FinishMove", "kh2sora_combat" }, { "Tick", "kh2sora_magic" } })
	end)
end

-- HUD H4: kh2sora_dbg_abil_as <who> <ability name> 0|1 (the server's request path) / kh2sora_dbg_abil_show <who>
concommand.Add("kh2sora_dbg_abil_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_abil_as") then return end
	local p = who(args[1])
	if not IsValid(p) or not args[2] or not KH2Sora.AbilRequest then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_abil_as <userid|host|humanN|botN> <ability> 0|1")
	end
	local ok, why = KH2Sora.AbilRequest(p, { name = args[2], on = args[3] == "1" }, "dbg")
	KH2Sora.Log("debug: abil_as %s %s -> %s%s", p:Nick(), args[2], ok and "ok" or "refused", ok and "" or (" " .. tostring(why)))
end)
concommand.Add("kh2sora_dbg_abil_show", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_abil_show") then return end
	local p = who(args[1])
	if not IsValid(p) or not KH2Sora.AbilShow then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_abil_show <who>") end
	KH2Sora.Log("debug: abil %s set=%s used=%d max=%d", p:Nick(), KH2Sora.AbilShow(p))
end)

-- kh2sora_dbg_kb_as <who> <set|-> (keyblades task 7; "-" = no own pick)
concommand.Add("kh2sora_dbg_kb_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_kb_as") then return end
	local p, set = who(args[1]), args[2]
	if not IsValid(p) or not set or not KH2Sora.KbRequest then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_kb_as <userid|host|humanN|botN> <set|->")
	end
	local ok, why = KH2Sora.KbRequest(p, set == "-" and "" or set, "dbg")
	KH2Sora.Log("debug: kb_as %s %s -> %s %s", p:Nick(), set, ok and "ok" or "refused", tostring(why))
end)

-- kh2sora_dbg_orb_drop <small> <big> [dist_u] (drive task 8)
concommand.Add("kh2sora_dbg_orb_drop", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_orb_drop") then return end
	local small, big, dist = tonumber(args[1] or ""), tonumber(args[2] or ""), tonumber(args[3] or "30")
	local p = host(ply)
	if not small or not big or not dist or not IsValid(p) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_orb_drop <small> <big> [dist_u]")
	end
	if not KH2Sora.OrbDrop then return KH2Sora.Log("debug: ERROR kh2sora_dbg_orb_drop: no sv_drive") end
	local cv = GetConVar("kh2sora_feature_drive")
	if not (cv and cv:GetBool()) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_orb_drop: kh2sora_feature_drive is 0") end
	local yaw = math.rad(p.GetYaw and p:GetYaw() or p:EyeAngles().y)
	local pos = p:WorldSpaceCenter() + Vector(math.cos(yaw), math.sin(yaw), 0) * dist
	local made = KH2Sora.OrbDrop(pos, small, big, "debug", p:EntIndex())
	KH2Sora.Log("debug: orb_drop made=%d at %.1f,%.1f,%.1f", made, pos.x, pos.y, pos.z)
end)

-- kh2sora_dbg_nextbot <dist> [hp] [max] (drive task 11 fix 1): a kh2sora_debug_nextbot dist u in front of the host, facing him
concommand.Add("kh2sora_dbg_nextbot", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_nextbot") then return end
	local p, dist, hp = host(ply), tonumber(args[1] or ""), tonumber(args[2] or "40")
	local max = tonumber(args[3] or args[2] or "40")
	if not IsValid(p) or not dist or not hp or hp < 0 or not max or max < 0 then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_nextbot <dist> [hp] [max]")
	end
	local e = ents.Create("kh2sora_debug_nextbot")
	if not IsValid(e) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_nextbot: could not create") end
	e.kh2sora_hp, e.kh2sora_max = math.floor(hp), math.floor(max)
	e:Spawn()
	local pos = putFront(p, e, dist, 0)
	KH2Sora.Log("debug: nextbot #%d hp=%d nextbot=%d -> %.1f,%.1f,%.1f", e:EntIndex(), e:Health(), e:IsNextBot() and 1 or 0,
		pos.x, pos.y, pos.z)
end)

-- kh2sora_dbg_orb_list (drive task 8 fix 1): one "ORB list ent=.. pos=.. feet=.. h=.. dy=.. reach=0|1" line per live orb
concommand.Add("kh2sora_dbg_orb_list", function(ply)
	if not allowed(ply, "kh2sora_dbg_orb_list") then return end
	local list = ents.FindByClass("kh2sora_driveorb")
	for _, e in ipairs(list) do
		if e.LogLand then e:LogLand("list") end
	end
	local p = host(ply)
	local f = IsValid(p) and p:GetPos() or Vector(0, 0, 0)
	KH2Sora.Log("debug: orb_list n=%d host=%.1f,%.1f,%.1f", #list, f.x, f.y, f.z)
end)

-- kh2sora_dbg_health [who]: the host's health (fall damage / hurt live checks), or <who>'s (duel tests)
concommand.Add("kh2sora_dbg_health", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_health") then return end
	local p = args[1] and who(args[1]) or host(ply)
	if not IsValid(p) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_health: no player") end
	if args[1] then
		KH2Sora.Log("debug: health %s=%d alive=%d", p:Nick(), p:Health(), p:Alive() and 1 or 0)
	else
		KH2Sora.Log("debug: health=%d armor=%d", p:Health(), p:Armor())
	end
end)

-- HUD H1 task 7: kh2sora_dbg_sethealth <who> <hp> [max]: the HUD gauge at a chosen health / max (no kill: hp 0 stays alive)
concommand.Add("kh2sora_dbg_sethealth", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_sethealth") then return end
	local p, hp, max = who(args[1]), tonumber(args[2] or ""), tonumber(args[3] or "")
	if not IsValid(p) or not hp or hp < 0 or (args[3] and (not max or max < 1)) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_sethealth <userid|host|humanN|botN> <hp> [max]")
	end
	if max then p:SetMaxHealth(math.floor(max)) end
	p:SetHealth(math.floor(hp))
	KH2Sora.Log("debug: sethealth %s=%d/%d", p:Nick(), p:Health(), p:GetMaxHealth())
end)

-- master task 8: kh2sora_dbg_sethp <class> <hp>: every live entity of the class (a D334 target that survives its 11 hits)
concommand.Add("kh2sora_dbg_sethp", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_sethp") then return end
	local class, hp = args[1] or "", tonumber(args[2] or "")
	if not string.match(class, "^npc_[%w_]+$") and class ~= "kh2sora_debug_nextbot" or not hp or hp < 1 then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_sethp <npc_class> <hp>")
	end
	local n = 0
	for _, e in ipairs(ents.FindByClass(class)) do
		if not KH2Sora.IsDead(e) then
			e:SetMaxHealth(math.floor(hp))
			e:SetHealth(math.floor(hp))
			n = n + 1
		end
	end
	KH2Sora.Log("debug: sethp %s n=%d hp=%d", class, n, hp)
end)

-- kh2sora_dbg_put <who> <dist> [deg] [face]: player <who> dist u in front of the host (duel tests: kh2sora_dbg_front would
-- pick the nearest player, the host himself); face = his view yaw (GMod degrees) instead of facing the host (pre-flip:
-- a bot walking ACROSS the crosshair line, weapons_srcds.live B)
concommand.Add("kh2sora_dbg_put", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_put") then return end
	local p, e, dist, off = host(ply), who(args[1]), tonumber(args[2] or ""), tonumber(args[3] or "0") or 0
	if not IsValid(p) or not IsValid(e) or not dist or e == p then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_put <userid|host|botN> dist [deg] [face]")
	end
	local pos = putFront(p, e, dist, off, tonumber(args[5] or "")) -- abilities_a: optional 5th arg up = floor search from up u above (a box top)
	local face = tonumber(args[4] or "")
	if face then e:SetEyeAngles(Angle(0, face, 0)) end
	if e:IsBot() then e.kh2soraBotHold = e:EyeAngles() end -- fix round 4: hold that view (StartCommand below)
	KH2Sora.Log("debug: put %s -> %.1f,%.1f,%.1f", e:Nick(), pos.x, pos.y, pos.z)
end)

-- abilities_a (MP checklist): kh2sora_dbg_setpos_as <who> x y z yaw: put <who> (a player or bot, not the host: use
-- kh2sora_dbg_tp for him) at exactly (x, y, z) facing yaw, velocity zeroed. kh2sora_dbg_put drops the player on the floor
-- under the spot, so nobody could be placed on a platform (the ledge test); this keeps the given z.
concommand.Add("kh2sora_dbg_setpos_as", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_setpos_as") then return end
	local e, a = who(args[1]), nums({ unpack(args, 2) }, 4)
	if not IsValid(e) or not a or e == host(ply) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_setpos_as <userid|humanN|botN> x y z yaw")
	end
	e:SetPos(Vector(a[1], a[2], a[3]))
	e:SetEyeAngles(Angle(0, a[4], 0))
	e:SetLocalVelocity(Vector(0, 0, 0))
	if e:IsBot() then e.kh2soraBotHold = e:EyeAngles() end
	KH2Sora.Log("debug: setpos_as %s -> %.1f,%.1f,%.1f yaw=%.1f", e:Nick(), a[1], a[2], a[3], a[4])
end)

-- kh2sora_dbg_hitat (guesses2-ghidra 10, the deflect cones live): arms one hit on <who> (a player token; several may wait).
-- When his motion clock gets there the attacker (a player token or an NPC class: its nearest) is put dist u from him, deg off
-- his facing (+ = his left), facing him, and deals the damage (default DMG_SLASH 10) through TakeDamageInfo, so the real
-- EntityTakeDamage path runs on the GFR wanted. Logs: "debug: hitat armed n=%d who= deg= at=<motion>@<gfr>",
-- "debug: hitat fire n=%d who=%s deg=%d at=%s@%d att=%s hp=%d->%d" (after the GUARD / HURT line of that hit: the same
-- health = blocked), "debug: hitat MISSED n=%d .." after 400 ticks (the motion never played: the case proves nothing).
-- `with` = in the same tick as the hit armed before it. kh2sora_debug_tools 0 drops everything armed.
local HitAt = include("kh2sora/core/hitat.lua")
local HPack = include("kh2sora/core/loco_pack.lua")
local HAttack = include("kh2sora/core/attack.lua")
local armed, armedN = {}, 0

local function hitatAttacker(from, p)
	local e = who(from)
	if IsValid(e) then return e end
	local best, bd = nil, math.huge
	for _, n in ipairs(ents.FindByClass(from)) do
		local d = n:GetPos():DistToSqr(p:GetPos())
		if d < bd then best, bd = n, d end
	end
	return best
end

local function hitatFire(q, p)
	local att = hitatAttacker(q.from, p)
	if not IsValid(att) or att == p then
		return KH2Sora.Log("debug: ERROR kh2sora_dbg_hitat n=%d: no attacker %s", q.n, q.from)
	end
	local pos = p:GetPos()
	local x, y, yaw = HitAt.spot(pos.x, pos.y, p:GetYaw(), q.deg, q.dist)
	att:SetPos(Vector(x, y, pos.z))
	if att:IsPlayer() then att:SetEyeAngles(Angle(0, yaw, 0)) else att:SetAngles(Angle(0, yaw, 0)) end
	att:SetLocalVelocity(Vector(0, 0, 0))
	local d = DamageInfo()
	d:SetDamage(q.dmg)
	d:SetDamageType(q.dtype)
	d:SetAttacker(att)
	d:SetInflictor(att)
	d:SetDamagePosition(att:WorldSpaceCenter())
	local hp, gfr = p:Health(), p:GetModeGFR()
	p:TakeDamageInfo(d)
	KH2Sora.Log("debug: hitat fire n=%d who=%s deg=%d at=%s@%d att=%s hp=%d->%d", q.n, p:Nick(), q.deg, q.what, gfr, tostring(att), hp,
		p:Health())
end

local function hitatState(q)
	local p = q.ply
	if not IsValid(p) or not p.GetModeGFR or not p:Alive() then return nil end
	return HPack.mode_name(p:GetMode()), HAttack.motion_name(p:GetKS_atk()), p:GetModeGFR()
end
local function hitatDo(q)
	if IsValid(q.ply) and q.ply:Alive() then return hitatFire(q, q.ply) end
	KH2Sora.Log("debug: hitat MISSED n=%d who=%s deg=%d at=%s@%d (dead or gone)", q.n, q.who, q.deg, q.what, q.gfr)
end

hook.Add("Tick", "kh2sora_dbg_hitat", function()
	if #armed == 0 then return end
	local missed
	armed, missed = HitAt.step(armed, engine.TickCount(), cvTools:GetBool(), hitatState, hitatDo)
	for _, q in ipairs(missed) do
		local mode, swing, gfr = hitatState(q)
		KH2Sora.Log("debug: hitat MISSED n=%d who=%s deg=%d at=%s@%d now=%s", q.n, q.who, q.deg, q.what, q.gfr,
			mode and string.format("%s:%s@%d", mode, tostring(swing), gfr) or "DEAD")
	end
end)

concommand.Add("kh2sora_dbg_hitat", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_hitat") then return end
	local q = HitAt.parse(args)
	local p = q and who(q.who)
	if not q or not IsValid(p) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_hitat <who> <deg> <guard|reflect|aNNN> <gfr> <attacker> [dist] [dmgtype] [dmg] [with]")
	end
	armedN = armedN + 1
	q.n, q.ply, q.tick = armedN, p, engine.TickCount()
	armed[#armed + 1] = q
	KH2Sora.Log("debug: hitat armed n=%d who=%s deg=%d at=%s@%d", q.n, p:Nick(), q.deg, q.what, q.gfr)
end)

-- ---------------------------------------------------------------- duel tests (duel plan task 3)
local cvTestDuel = CreateConVar("kh2sora_test_duel", "0", FCVAR_NONE,
	"1 = allow the duel test commands (kh2sora_dbg_duel_as / _bot_sora / _bot_kick / _sbox_hurt; host only)", 0, 1)

local function testAllowed(ply, name)
	if not cvTestDuel:GetBool() then
		KH2Sora.Log("debug: ERROR %s refused: kh2sora_test_duel is 0", name)
		return false
	end
	if IsValid(ply) and not (game.SinglePlayer() or ply:IsListenServerHost()) then
		KH2Sora.Log("debug: ERROR %s refused: host only", name)
		return false
	end
	return true
end

concommand.Add("kh2sora_dbg_duel_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_duel_as") then return end
	local p, op = who(args[1]), args[2]
	if not IsValid(p) or not (KH2Sora.DUEL_OPS and KH2Sora.DUEL_OPS[op or ""]) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_duel_as <userid|host|humanN|botN> <req|accept|decline|surrender> [target]")
	end
	local t = nil
	if op == "req" then
		-- test target: a player (<who>), or "cls.<class>" = the first entity of that class (the not_player refusal test)
		local cls = args[3] and args[3]:match("^cls%.([%w_]+)$")
		t = cls and ents.FindByClass(cls)[1] or who(args[3])
		if not IsValid(t) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_duel_as req: no target %s", tostring(args[3])) end
	end
	local ok, why = KH2Sora.DuelOp(p, op, t, "dbg")
	KH2Sora.Log("debug: duel_as %s %s%s -> %s%s", p:Nick(), op, IsValid(t) and (" " .. (t:IsPlayer() and t:Nick() or tostring(t))) or "",
		ok and "ok" or "refused", ok and "" or (" " .. tostring(why)))
end)

-- names for the Reaction slot (hud2 MP run; GMod cuts a name at 31 bytes)
local BOT_NAMES = { long = "Maximilian the Wandering Knight",
	nonlatin = "\208\161\208\190\209\128\208\176 \227\130\173\227\130\164\227\131\150\227\131\172\227\131\188\227\131\137" } -- Cyrillic + katakana
concommand.Add("kh2sora_dbg_bot_sora", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_bot_sora") then return end
	local nick = BOT_NAMES[args[1] or ""]
	if args[1] and not nick then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_bot_sora [long|nonlatin]") end
	if #player.GetAll() >= game.MaxPlayers() then
		return KH2Sora.Log("debug: ERROR kh2sora_dbg_bot_sora: no free slot (maxplayers %d)", game.MaxPlayers())
	end
	local before = {}
	for _, b in ipairs(player.GetBots()) do before[b] = true end
	if nick then player.CreateNextBot(nick) else game.ConsoleCommand("bot\n") end
	timer.Simple(0.5, function()
		local bots = player.GetBots()
		for i, b in ipairs(bots) do
			if not before[b] and IsValid(b) then
				KH2Sora.Become(b, true)
				KH2Sora.Log("debug: bot_sora %s userid=%d alias=bot%d sora=%d keyblade=%d", b:Nick(), b:UserID(), i,
					KH2Sora.IsSora(b) and 1 or 0, KH2Sora.HasKeyblade(b) and 1 or 0)
				return
			end
		end
		KH2Sora.Log("debug: ERROR kh2sora_dbg_bot_sora: no new bot")
	end)
end)

-- kh2sora_dbg_bot_plain: add a plain bot (not Sora; fx plan task 7: the cost run's extra players)
concommand.Add("kh2sora_dbg_bot_plain", function(ply)
	if not testAllowed(ply, "kh2sora_dbg_bot_plain") then return end
	if #player.GetAll() >= game.MaxPlayers() then
		return KH2Sora.Log("debug: ERROR kh2sora_dbg_bot_plain: no free slot (maxplayers %d)", game.MaxPlayers())
	end
	game.ConsoleCommand("bot\n")
	KH2Sora.Log("debug: bot_plain added")
end)

concommand.Add("kh2sora_dbg_bot_kick", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_bot_kick") then return end
	local b = who(args[1])
	if not IsValid(b) or not b:IsBot() then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_bot_kick <bot userid|botN>") end
	KH2Sora.Log("debug: bot_kick %s", b:Nick())
	b:Kick("kh2sora duel test")
end)

concommand.Add("kh2sora_dbg_sbox_hurt", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_sbox_hurt") then return end
	local v = tonumber(args[1] or "")
	if v ~= 0 and v ~= 1 then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_sbox_hurt 0|1") end
	RunConsoleCommand("sbox_playershurtplayers", tostring(v))
	timer.Simple(0.1, function()
		local cv = GetConVar("sbox_playershurtplayers")
		KH2Sora.Log("debug: sbox_playershurtplayers=%s", cv and cv:GetString() or "?")
	end)
end)

concommand.Add("kh2sora_dbg_become_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_become_as") then return end
	local p, on = who(args[1]), tonumber(args[2] or "")
	if not IsValid(p) or (on ~= 0 and on ~= 1) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_become_as <userid|host|humanN|botN> 0|1")
	end
	KH2Sora.Become(p, on == 1)
	timer.Simple(0.5, function()
		if IsValid(p) then
			KH2Sora.Log("debug: become_as %s on=%d sora=%d keyblade=%d", p:Nick(), on, KH2Sora.IsSora(p) and 1 or 0,
				KH2Sora.HasKeyblade(p) and 1 or 0)
		end
	end)
end)

local CMD_AS_OK = { attack = true, attack2 = true, use = true, reload = true,
	forward = true, back = true, moveleft = true, moveright = true, -- weapons task 11: a moving client
	jump = true, -- aerial recovery task 5: a remote client's Aerial Recovery press
	speed = true } -- the deflect cones: a remote client's Guard (the roll key with the stick at rest)
concommand.Add("kh2sora_dbg_cmd_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_cmd_as") then return end
	local p, k, d = who(args[1]), args[2], args[3]
	if not IsValid(p) or p:IsBot() or not CMD_AS_OK[k or ""] or (d ~= "1" and d ~= "0") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_cmd_as <userid|host|humanN> " ..
			"attack|attack2|use|reload|forward|back|moveleft|moveright|jump|speed 1|0")
	end
	local c = (d == "1" and "+" or "-") .. k
	p:ConCommand(c)
	KH2Sora.Log("debug: cmd_as %s %s", p:Nick(), c)
end)

-- kh2sora_dbg_sheath_as <who> (mix_mp.live): kh2sora_sheath on that human's OWN client (what L3 runs there)
concommand.Add("kh2sora_dbg_sheath_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_sheath_as") then return end
	local p = who(args[1])
	if not IsValid(p) or p:IsBot() then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_sheath_as <userid|host|humanN>") end
	p:ConCommand("kh2sora_sheath")
	KH2Sora.Log("debug: sheath_as %s", p:Nick())
end)

-- kh2sora_dbg_castkey_as <who> <1..4> (magic task 10): kh2sora_cast on that human's OWN client, so his prediction and the impulse run
-- (kh2sora_dbg_cast_as writes the server's latch only)
concommand.Add("kh2sora_dbg_castkey_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_castkey_as") then return end
	local p, slot = who(args[1]), args[2]
	if not IsValid(p) or p:IsBot() or not (slot == "1" or slot == "2" or slot == "3" or slot == "4") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_castkey_as <userid|host|humanN> <1..4>")
	end
	p:ConCommand("kh2sora_cast " .. slot)
	KH2Sora.Log("debug: castkey_as %s slot=%s", p:Nick(), slot)
end)

-- hud2 review: a menu command on another human's client (hud_mp.live: the live input reaches only the host's)
local CMENU_AS_OK = { up = true, down = true, confirm = true, back = true }
concommand.Add("kh2sora_dbg_cmenu_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_cmenu_as") then return end
	local p, op = who(args[1]), args[2]
	if not IsValid(p) or p:IsBot() or not CMENU_AS_OK[op or ""] then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_cmenu_as <userid|host|humanN> up|down|confirm|back")
	end
	p:ConCommand("kh2sora_cmenu_" .. op)
	KH2Sora.Log("debug: cmenu_as %s %s", p:Nick(), op)
end)

-- (next1) the menu's second page on <who>'s own client: Limit's list opened / closed, or one gesture
concommand.Add("kh2sora_dbg_page2_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_page2_as") then return end
	local p, op = who(args[1]), args[2] or ""
	if not IsValid(p) or p:IsBot() or not op:match("^%l+$") then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_page2_as <userid|host|humanN> limit|<gesture>") end
	p:ConCommand(op == "limit" and "kh2sora_limit" or "kh2sora_gesture " .. op)
	KH2Sora.Log("debug: page2_as %s %s", p:Nick(), op)
end)

-- HUD H4 (hud_abil_mp.live): kh2sora_dbg_abil_client <who> screen | apmax = kh2sora_abilities / kh2sora_set_ap_max 999 run on
-- <who>'s own client (the second must be refused); kh2sora_dbg_abil_flood <who> <n> = n requests at once (the rate limit)
concommand.Add("kh2sora_dbg_abil_client", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_abil_client") then return end
	local p, cmd = who(args[1]), ({ screen = "kh2sora_abilities", apmax = "kh2sora_set_ap_max 999" })[args[2] or ""]
	if not IsValid(p) or p:IsBot() or not cmd then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_abil_client <userid|host|humanN> screen|apmax")
	end
	p:ConCommand(cmd)
	KH2Sora.Log("debug: abil_client %s %s", p:Nick(), args[2])
end)
-- kh2sora_dbg_abil_reset <who>: his loadout is the starting set (the ConVars) again; an old data/kh2sora/abil.txt stays as it is
concommand.Add("kh2sora_dbg_abil_reset", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_abil_reset") then return end
	local p = who(args[1])
	if not IsValid(p) or not KH2Sora.AbilReset then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_abil_reset <who>") end
	KH2Sora.AbilReset(p)
	KH2Sora.Log("debug: abil_reset %s set=%s used=%d max=%d", p:Nick(), KH2Sora.AbilShow(p))
end)
concommand.Add("kh2sora_dbg_abil_flood", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_abil_flood") then return end
	local p, n = who(args[1]), tonumber(args[2] or "")
	if not IsValid(p) or not KH2Sora.AbilRequest or not n or n < 1 or n > 200 then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_abil_flood <who> 1..200")
	end
	for _ = 1, n do KH2Sora.AbilRequest(p, { name = "ghost", on = true }, "dbg") end
	KH2Sora.Log("debug: abil_flood %s n=%d", p:Nick(), n)
end)

-- items task 4: the latch of <who>'s item slot, as his own menu pick sets it (the server's gate still decides)
concommand.Add("kh2sora_dbg_item_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_item_as") then return end
	local p, slot = who(args[1]), tonumber(args[2] or "")
	if not IsValid(p) or not KH2Sora.IsSora(p) or not slot or slot < 1 or slot > 8 or slot ~= math.floor(slot) then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_item_as <userid|host|humanN|botN> 1..8 (a Sora)")
	end
	KH2Sora.ItemLatch(p, slot)
	KH2Sora.Log("debug: item_as %s slot=%d", p:Nick(), slot)
end)

-- items task 6: <who>'s client itself sends the impulse of slot 1..25 in n commands in a row, past his menu's own checks
concommand.Add("kh2sora_dbg_item_spam_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_item_spam_as") then return end
	local p, slot, n = who(args[1]), tonumber(args[2] or ""), tonumber(args[3] or "1")
	if not IsValid(p) or p:IsBot() or not slot or not n then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_item_spam_as <userid|host|humanN> <slot> <n commands>")
	end
	p:ConCommand(string.format("kh2sora_dbg_item_press %d %d", slot, n))
	KH2Sora.Log("debug: item_spam_as %s slot=%d n=%d", p:Nick(), slot, n)
end)

-- kh2sora_dbg_itemkey_as <who> <1..8>: the pick of that slot on his OWN client, through the sender a spell's press takes too (press_mp.live)
concommand.Add("kh2sora_dbg_itemkey_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_itemkey_as") then return end
	local p, slot = who(args[1]), args[2] or ""
	if not IsValid(p) or p:IsBot() or not slot:match("^[1-8]$") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_itemkey_as <userid|host|humanN> <1..8>")
	end
	p:ConCommand("kh2sora_dbg_item_pick " .. slot)
	KH2Sora.Log("debug: itemkey_as %s slot=%s", p:Nick(), slot)
end)

-- items: n slow frames of ms each on <who>'s own client (cl_items.lua), while an item's effect starts
concommand.Add("kh2sora_dbg_slowframes_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_slowframes_as") then return end
	local p, n, ms = who(args[1]), tonumber(args[2] or ""), tonumber(args[3] or "")
	if not IsValid(p) or p:IsBot() or not n or not ms then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_slowframes_as <userid|host|humanN> <1..30 frames> <ms, at most 300>")
	end
	p:ConCommand(string.format("kh2sora_dbg_slowframes %d %d", n, ms))
	KH2Sora.Log("debug: slowframes_as %s n=%d ms=%d", p:Nick(), n, ms)
end)

-- items task 6: <who>'s client sends this loadout as its own slot editor would ("-" = none: an empty list)
concommand.Add("kh2sora_dbg_items_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_items_as") then return end
	local p, list = who(args[1]), args[2] or ""
	if not IsValid(p) or p:IsBot() or not list:find("^[%d%.%-]+$") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_items_as <userid|host|humanN> 1.1.3.0 (item ids with dots)")
	end
	p:ConCommand("kh2sora_dbg_items_send " .. list)
	KH2Sora.Log("debug: items_as %s %s", p:Nick(), list)
end)

-- items: <who>'s saved loadout set back to this list, nothing sent (he sends it when he becomes Sora; his slot editor starts from it)
concommand.Add("kh2sora_dbg_items_file_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_items_file_as") then return end
	local p, list = who(args[1]), args[2] or ""
	if not IsValid(p) or p:IsBot() or not list:find("^[%d%.]+$") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_items_file_as <userid|host|humanN> 1.1.1 (item ids with dots)")
	end
	p:ConCommand("kh2sora_dbg_items_file " .. list)
	KH2Sora.Log("debug: items_file_as %s %s", p:Nick(), list)
end)

-- hud2 MP run: kh2sora_dbg_mash on another human's client
local MASH = { attack = true, attack2 = true, r1 = true, flick = true, both = true }
concommand.Add("kh2sora_dbg_mash_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_mash_as") then return end
	local p, n, key, rate = who(args[1]), tonumber(args[2] or ""), args[3] or "attack", tonumber(args[4] or "12")
	if not IsValid(p) or p:IsBot() or not n or n < 1 or n > 100 or not MASH[key] or not rate or rate < 1 or rate > 12 then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_mash_as <userid|host|humanN> 1..100 [attack|attack2|r1|flick|both] [1..12]")
	end
	p:ConCommand("kh2sora_dbg_mash " .. math.floor(n) .. " " .. key .. " " .. math.floor(rate))
	KH2Sora.Log("debug: mash_as %s n=%d key=%s rate=%d", p:Nick(), n, key, rate)
end)

-- presshold work: what the held lock keys must not change: <who>'s weapon, seat, speed, view angle and zoom, as the server has them
concommand.Add("kh2sora_dbg_state_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_state_as") then return end
	local p = who(args[1])
	if not IsValid(p) then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_state_as <userid|host|humanN|botN>") end
	local w, l = p:GetActiveWeapon(), p.GetLockTarget and p:GetLockTarget()
	KH2Sora.Log("debug: state %s sora=%d wep=%s veh=%d speed=%.0f sprint=%d fov=%.0f lock=%s", p:Nick(), KH2Sora.IsSora(p) and 1 or 0,
		IsValid(w) and w:GetClass() or "none", p:InVehicle() and 1 or 0, p:GetVelocity():Length2D(), p:IsSprinting() and 1 or 0, p:GetFOV(),
		IsValid(l) and tostring(l) or "none")
end)

-- hud2 MP run: every human's alias and ping (is the relay's latency really there? tools\udp_lag.py)
concommand.Add("kh2sora_dbg_pings", function(ply)
	if not testAllowed(ply, "kh2sora_dbg_pings") then return end
	for i, p in ipairs(player.GetHumans()) do
		KH2Sora.Log("debug: ping human%d %s userid=%d sora=%d ms=%d", i, p:Nick(), p:UserID(), KH2Sora.IsSora(p) and 1 or 0, p:Ping())
	end
end)

-- hud2 MP run: a remote client leaves and comes back by itself (GMod may block `retry`: then he is kicked after 10 s)
concommand.Add("kh2sora_dbg_retry_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_retry_as") then return end
	local p = who(args[1])
	if not IsValid(p) or p:IsBot() or p:IsListenServerHost() then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_retry_as <userid|humanN> (a remote client)")
	end
	local id = p:UserID()
	KH2Sora.Log("debug: retry_as %s userid=%d", p:Nick(), id)
	p:ConCommand("retry")
	timer.Simple(10, function()
		if not IsValid(p) or p:UserID() ~= id then return end
		KH2Sora.Log("debug: retry_as: no reconnect, kicked instead")
		p:Kick("kh2sora hud test")
	end)
end)

-- weapons task 11: a remote client disconnects (kicked: the other copies' gun-pose cleanup for a player that left)
concommand.Add("kh2sora_dbg_kick_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_kick_as") then return end
	local p = who(args[1])
	if not IsValid(p) or p:IsBot() or p:IsListenServerHost() then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_kick_as <userid|humanN> (a remote client, not the host)")
	end
	KH2Sora.Log("debug: kick_as %s", p:Nick())
	p:Kick("kh2sora weapons test")
end)

-- drive task 11 fix 1: set <who>'s health (a PvP kill in a few Keyblade hits: drive_mp.live M8); a dead <who> respawns first
concommand.Add("kh2sora_dbg_sethp_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_sethp_as") then return end
	local p, hp = who(args[1]), tonumber(args[2] or "")
	if not IsValid(p) or not hp or hp < 1 then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_sethp_as <userid|host|humanN|botN> <hp>")
	end
	if not p:Alive() then -- abilities_a mp8: two dead clients stayed dead for 30 Guard cases, which then proved nothing
		p:Spawn()
		KH2Sora.Log("debug: sethp_as %s was dead: respawned", p:Nick())
	end
	p:SetHealth(math.floor(hp))
	KH2Sora.Log("debug: sethp_as %s hp=%d", p:Nick(), p:Health())
end)

-- support_a: what the damage rules depend on (tests/live/support.live)
concommand.Add("kh2sora_dbg_sup", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_sup") then return end
	local p, what, n = who(args[1]), args[2], tonumber(args[3] or "")
	n = n and math.floor(n)
	if what == "skill" and n and n >= 1 and n <= 3 then
		game.SetSkillLevel(n) -- works on a running map; GMod blocks RunConsoleCommand("skill") with a Lua error (live g6, 2026-12-15)
		return KH2Sora.Log("debug: sup skill=%d level=%s", n, tostring(game.GetSkillLevel()))
	end
	if not IsValid(p) or not n or n < 0 or (what ~= "armor" and what ~= "god" and what ~= "stall") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_sup <who|all> skill|armor|god|stall <n>")
	end
	if what == "armor" then p:SetArmor(n)
	elseif what == "god" then if n ~= 0 then p:GodEnable() else p:GodDisable() end
	else p:SendLua(string.format("local t=SysTime()+%d while SysTime()<t do end", math.min(n, 10))) end
	KH2Sora.Log("debug: sup %s %s=%d", p:Nick(), what, n)
end)

local MAPDMG = { trigger = "trigger_hurt", door = "func_door", barrel = "prop_physics" }
concommand.Add("kh2sora_dbg_mapdmg", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_mapdmg") then return end
	local p, kind, n = who(args[1]), args[2] or "", tonumber(args[3] or "")
	if not IsValid(p) or not p:Alive() or not n or not (MAPDMG[kind] or kind == "world" or kind == "drown" or kind == "fire") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_mapdmg <who> trigger|door|world|drown|fire|barrel <dmg> (alive)")
	end
	local hp = p:Health()
	if kind == "fire" then
		p:Ignite(n)
	else
		local src = game.GetWorld()
		if MAPDMG[kind] then
			src = ents.Create(MAPDMG[kind])
			if not IsValid(src) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_mapdmg: no %s", kind) end
		end
		local d = DamageInfo()
		d:SetDamage(n)
		d:SetDamageType(kind == "drown" and DMG_DROWN or kind == "barrel" and DMG_BLAST or kind == "door" and DMG_CRUSH or DMG_GENERIC)
		d:SetAttacker(src)
		d:SetInflictor(src)
		d:SetDamagePosition(p:GetPos() + Vector(40, 0, 0))
		p:TakeDamageInfo(d)
		if MAPDMG[kind] then src:Remove() end
	end
	KH2Sora.Log("debug: mapdmg %s %s dmg=%d hp=%d->%d alive=%d", p:Nick(), kind, n, hp, p:Health(), p:Alive() and 1 or 0)
end)

-- sound plan task 6: kill another player (the KO voice and GMod's muted death sound on every copy, sound_mp.live)
-- kh2sora_dbg_screen fade|shake|punch|post 0|1 (screenfx.live): the host gets a red fade that stays 20 s, a strong shake of 5 s, a view kick, GMod's post-processing
concommand.Add("kh2sora_dbg_screen", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_screen") then return end
	local p = host(ply)
	if not IsValid(p) then return end
	if args[1] == "fade" then p:ScreenFade(SCREENFADE.IN, Color(255, 0, 0, 200), 1, 20)
	elseif args[1] == "shake" then util.ScreenShake(p:GetPos(), 25, 60, 5, 5000)
	elseif args[1] == "punch" then p:ViewPunch(Angle(-30, 20, 0))
	elseif args[1] == "post" then -- GMod's own effects menu: strong bloom, no colour, outlines (1) | as GMod starts (0)
		local on = args[2] == "1"
		for k, v in pairs({ pp_bloom = on and 1 or 0, pp_bloom_multiply = on and 3 or 1, pp_colormod = on and 1 or 0, pp_colormod_color = on and 0 or 1, pp_sobel = on and 1 or 0 }) do
			p:ConCommand(k .. " " .. v)
		end
	else return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_screen fade|shake|punch|post 0|1") end
	KH2Sora.Log("debug: screen %s", args[1])
end)

concommand.Add("kh2sora_dbg_kill_as", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_kill_as") then return end
	local p = who(args[1])
	if not IsValid(p) or not p:Alive() then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_kill_as <userid|host|humanN|botN> (alive)")
	end
	KH2Sora.Log("debug: kill_as %s", p:Nick())
	p:Kill()
end)

-- weapons task 11: a client enters / leaves a vehicle (the shoulder camera's vehicle cut, seen on that client)
concommand.Add("kh2sora_dbg_vehicle", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_vehicle") then return end
	local p, op = who(args[1]), args[2]
	if not IsValid(p) or (op ~= "enter" and op ~= "exit") then
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_vehicle <userid|host|humanN|botN> enter|exit")
	end
	if op == "enter" then
		if p:InVehicle() then return KH2Sora.Log("debug: ERROR kh2sora_dbg_vehicle: %s already in a vehicle", p:Nick()) end
		local v = ents.Create("prop_vehicle_prisoner_pod")
		if not IsValid(v) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_vehicle: no prop_vehicle_prisoner_pod") end
		v:SetModel("models/nova/airboat_seat.mdl")
		v:SetKeyValue("vehiclescript", "scripts/vehicles/prisoner_pod.txt")
		v:SetKeyValue("limitview", "0")
		v:SetPos(p:GetPos())
		v:SetAngles(Angle(0, p:EyeAngles().y - 90, 0))
		v:Spawn()
		v:Activate()
		p.kh2sora_dbgvehicle = v
		p:EnterVehicle(v)
	else
		p:ExitVehicle()
		local v = p.kh2sora_dbgvehicle
		p.kh2sora_dbgvehicle = nil
		timer.Simple(0.1, function() if IsValid(v) then v:Remove() end end)
	end
	timer.Simple(0.2, function()
		if IsValid(p) then KH2Sora.Log("debug: vehicle %s %s invehicle=%d", p:Nick(), op, p:InVehicle() and 1 or 0) end
	end)
end)

-- task 11 fix round 1 (review M7): the test seat goes when its player leaves it any other way or disconnects
if SERVER then
	local function seatGone(p)
		local v = p.kh2sora_dbgvehicle
		p.kh2sora_dbgvehicle = nil
		if IsValid(v) then timer.Simple(0.1, function() if IsValid(v) then v:Remove() end end) end
	end
	hook.Add("PlayerLeaveVehicle", "kh2sora_dbg_vehicle", function(p, v)
		if p.kh2sora_dbgvehicle == v then seatGone(p) end
	end)
	hook.Add("PlayerDisconnected", "kh2sora_dbg_vehicle", seatGone)
end

-- Runs the PlayerSay hooks as <who> for <text> and logs whether the line was swallowed (final-review I1 live check).
concommand.Add("kh2sora_dbg_chat", function(ply, _, args)
	if not testAllowed(ply, "kh2sora_dbg_chat") then return end
	local p = who(args[1])
	if not IsValid(p) or not args[2] then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_chat <who> <text>") end
	local text = "!" .. args[2] -- the live policy refuses "!" in arguments, so pass the word only
	local ret = hook.Run("PlayerSay", p, text, false)
	KH2Sora.Log("debug: chat %s '%s' -> %s", p:Nick(), text, ret == "" and "swallowed" or "passed")
end)

concommand.Add("kh2sora_dbg_duel_nw", function(ply)
	if not testAllowed(ply, "kh2sora_dbg_duel_nw") then return end
	local function nm(e) return IsValid(e) and e:Nick() or "-" end
	for _, p in ipairs(player.GetAll()) do
		local t = p:GetNW2Float("kh2sora_duel_inv_t", 0)
		KH2Sora.Log("debug: duel_nw %s opp=%s inv=%s inv_t=%.1f out=%s", p:Nick(), nm(p:GetNW2Entity("kh2sora_duel_opp", NULL)),
			nm(p:GetNW2Entity("kh2sora_duel_inv", NULL)), t > 0 and (t - CurTime()) or 0, nm(p:GetNW2Entity("kh2sora_duel_out", NULL)))
	end
end)

concommand.Add("kh2sora_dbg_box", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_box") then return end
	local a = nums(args, 6)
	if not a then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_box x0 y0 z0 x1 y1 z1") end
	local lo = Vector(math.min(a[1], a[4]), math.min(a[2], a[5]), math.min(a[3], a[6]))
	local hi = Vector(math.max(a[1], a[4]), math.max(a[2], a[5]), math.max(a[3], a[6]))
	local e = ents.Create("kh2sora_debug_box")
	e:SetBMins(Vector(0, 0, 0))
	e:SetBMaxs(hi - lo)
	e:SetPos(lo)
	e:Spawn()
	KH2Sora.Log("debug: box #%d %.0f,%.0f,%.0f .. %.0f,%.0f,%.0f", e:EntIndex(), lo.x, lo.y, lo.z, hi.x, hi.y, hi.z)
end)

concommand.Add("kh2sora_dbg_clear", function(ply)
	if not allowed(ply, "kh2sora_dbg_clear") then return end
	local n = 0
	for _, e in ipairs(ents.FindByClass("kh2sora_debug_box")) do
		e:Remove()
		n = n + 1
	end
	KH2Sora.Log("debug: cleared %d box(es)", n)
end)

local function probe(x, y, z0)
	local tr = util.TraceHull({ start = Vector(x, y, z0 or 1000), endpos = Vector(x, y, -4000), mins = Vector(-16, -16, 0),
		maxs = Vector(16, 16, 72), mask = MASK_PLAYERSOLID })
	local up = util.TraceLine({ start = tr.HitPos + Vector(0, 0, 1), endpos = tr.HitPos + Vector(0, 0, 1000),
		mask = MASK_PLAYERSOLID })
	return tr.HitPos.z, up.HitPos.z - tr.HitPos.z, tr.StartSolid
end

concommand.Add("kh2sora_dbg_probe", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_probe") then return end
	local a = nums(args, 2)
	if not a then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_probe x y [z0]") end
	local z, clear = probe(a[1], a[2], tonumber(args[3] or ""))
	KH2Sora.Log("PROBE %.0f,%.0f floor=%.2f clear=%.2f", a[1], a[2], z, clear)
end)

local SCAN_MAX_COLS, SCAN_MAX_ROWS = 64, 60 -- per call (each cell is a few traces)
concommand.Add("kh2sora_dbg_scan", function(ply, _, args)
	if not allowed(ply, "kh2sora_dbg_scan") then return end
	local a = nums(args, 5)
	if not a or a[5] <= 0 then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_scan x0 y0 x1 y1 step [z0]") end
	local z0 = tonumber(args[6] or "")
	local rows = 0
	for y = a[2], a[4], a[5] do
		local row = {}
		for x = a[1], a[3], a[5] do
			local z, _, solid = probe(x, y, z0)
			row[#row + 1] = solid and "S" or string.format("%.0f", z)
			if #row >= SCAN_MAX_COLS then break end -- a long row would make one huge log line and stall the server
		end
		KH2Sora.Log("SCAN y=%.0f x0=%.0f st=%.0f z=%s", y, a[1], a[5], table.concat(row, " "))
		rows = rows + 1
		if rows >= SCAN_MAX_ROWS then break end
	end
end)

-- phase 3 task 12 D2: a physgun grab / release (the physgun works with Sora: it carries the prop)
local function physLog(what, ply, ent)
	if not cvTools:GetBool() or not IsValid(ent) then return end
	local p, w = ent:GetPos(), IsValid(ply) and ply:GetActiveWeapon() or NULL
	KH2Sora.Log("debug: PHYSGUN %s ent=%s pos=%.1f,%.1f,%.1f weapon=%s ply=%d", what, tostring(ent), p.x, p.y, p.z,
		IsValid(w) and w:GetClass() or "none", IsValid(ply) and ply:EntIndex() or 0)
end
hook.Add("OnPhysgunPickup", "kh2sora_debug", function(ply, ent) physLog("pickup", ply, ent) end)
hook.Add("PhysgunDrop", "kh2sora_debug", function(ply, ent) physLog("drop", ply, ent) end)
hook.Add("OnPhysgunFreeze", "kh2sora_debug", function(_, _, ent, ply) physLog("freeze", ply, ent) end)

-- kh2sora_dbg_setpos_test <who> stand|walk|swing|air|dash|twin0|twin1|twin2|respawn|seat|lift <n> (tests/live/setpos_mp.live): n server SetPos
-- of that player, in turn from a Tick hook, a timer and an entity's Think, and where his next command finds him. "debug: settest <who>
-- <kind> i= via= gap=<ticks to his next command> lost=0|1", then "debug: settest <who> <kind> END n= nocmd=<without a command in that
-- tick> lost= late=<standing: not there 12 ticks later>". twinN: to A, then N ticks later back to B (where he was): B must win.
-- dash: in the middle of a Quick Run / roll (Square held). respawn: Spawn 0 / 1 tick after it; seat: into a chair 0 / 1 tick after it; lift: rides of a map brush (up= u).
if SERVER then
	local runs = {}
	scripted_ents.Register({ Type = "point", Base = "base_point", Think = function(self)
		local f = self.kh2soraDo
		if f then self.kh2soraDo = nil f() self:Remove() end
		self:NextThink(CurTime())
		return true
	end }, "kh2sora_dbg_thinker")
	local VIA = { "tick", "timer", "think" }
	local function put(r, to, via)
		local function go()
			local p = r.p
			if not IsValid(p) then return end
			r.from, r.to, r.at, r.seen = p:GetPos(), to, engine.TickCount(), false
			p:SetPos(to)
		end
		if via == "timer" then timer.Simple(0, go) return end
		if via == "think" then
			local e = ents.Create("kh2sora_dbg_thinker")
			e:Spawn()
			e.kh2soraDo = go
			e:NextThink(CurTime())
			return
		end
		go()
	end
	local function key(r, k, on) r.p:ConCommand((on and "+" or "-") .. k) end
	local function stop(r)
		runs[r.p] = nil
		if IsValid(r.ent) then r.ent:Remove() end
		if IsValid(r.p) then key(r, "forward", false) key(r, "attack", false) key(r, "speed", false) end
		KH2Sora.Log("debug: settest %s %s END n=%d nocmd=%d lost=%d late=%d sora=%d", r.who, r.kind, r.i, r.nocmd, r.lost, r.late,
			IsValid(r.p) and KH2Sora.IsSora(r.p) and 1 or 0)
	end
	local function liftFor(r)
		for _, b in ipairs(ents.GetAll()) do
			local m = b:GetModel() or ""
			local s = b:OBBMaxs() - b:OBBMins()
			if m:sub(1, 1) == "*" and b:GetSolid() == SOLID_BSP and not b:GetClass():find("trigger") and not b:GetClass():find("clip") and s.x >= 48 and s.y >= 48 then
				local e = ents.Create("func_movelinear")
				e:SetKeyValue("model", m)
				e:SetKeyValue("movedir", "-90 0 0")
				e:SetKeyValue("movedistance", "120")
				e:SetKeyValue("speed", "100")
				local c = b:OBBCenter()
				e:SetKeyValue("origin", string.format("%f %f %f", r.home.x - c.x, r.home.y - c.y, r.home.z - b:OBBMins().z))
				e:Spawn()
				e:Activate()
				KH2Sora.Log("debug: settest lift model=%s of=%s size=%.0f,%.0f,%.0f", m, b:GetClass(), s.x, s.y, s.z)
				return e
			end
		end
	end
	local function act(r, tc)
		r.i = r.i + 1
		local i, k = r.i, r.kind
		local via = VIA[i % 3 + 1]
		r.via, r.counted = via, false
		local to = r.home + Vector(i % 2 * 200 + i % 5, 0, k == "air" and 160 or 0)
		r.next = tc + 24 + i % 7
		if k == "twin0" or k == "twin1" or k == "twin2" then
			local n, back = tonumber(k:sub(5)), r.p:GetPos()
			r.twin = { back = back, at = tc + n, a = back + Vector(0, 150, 0) }
			r.p:SetPos(r.twin.a)
		elseif k == "respawn" or k == "seat" then
			put(r, to, "tick")
			r.second = tc + i % 2
		elseif k == "lift" then
			if not IsValid(r.ent) then r.ent = liftFor(r) end
			if not IsValid(r.ent) then KH2Sora.Log("debug: settest lift NONE (no brush)") r.i = r.n return end
			local top = r.ent:LocalToWorld(r.ent:OBBCenter())
			top.z = r.ent:LocalToWorld(r.ent:OBBMaxs()).z + 1
			put(r, top, "tick")
			r.next, r.up = tc + 200, tc + 20
		else
			put(r, to, via)
		end
		if k == "swing" then key(r, "attack", true) timer.Simple(0.1, function() if IsValid(r.p) then key(r, "attack", false) end end) end
		if k == "walk" or k == "dash" then key(r, "forward", true) end
		if k == "dash" then r.next, r.dash = tc + 80 + i % 7, tc + 45 key(r, "speed", false) end
	end
	hook.Add("Tick", "kh2sora_dbg_settest", function()
		local tc = engine.TickCount()
		for p, r in pairs(runs) do
			if not IsValid(p) then runs[p] = nil
			else
				if r.twin and tc >= r.twin.at then
					local t = r.twin
					r.twin = nil
					p:SetPos(t.back)
					r.from, r.to, r.at, r.seen = t.a, t.back, tc, false
				end
				if r.second and tc >= r.second then
					r.second = nil
					if r.kind == "respawn" then
						p:Spawn()
						r.from, r.to, r.at, r.seen = r.to, p:GetPos(), tc, false
					else
						local c = ents.Create("prop_vehicle_prisoner_pod")
						c:SetModel("models/nova/airboat_seat.mdl")
						c:SetPos(r.home + Vector(-150, 150, 10))
						c:Spawn()
						r.ent, r.out = c, tc + 15
						p:EnterVehicle(c)
						r.seen = true
					end
				end
				if r.out and tc >= r.out then
					r.out = nil
					local ok = p:InVehicle() and p:GetPos():Distance(r.ent:GetPos()) < 60
					KH2Sora.Log("debug: settest %s seat i=%d in=%d lost=%d", r.who, r.i, p:InVehicle() and 1 or 0, ok and 0 or 1)
					if not ok then r.lost = r.lost + 1 end
					p:ExitVehicle()
					r.ent:Remove()
				end
				if r.dash == tc then key(r, "speed", true) end
				if r.kind == "lift" and r.up == tc then r.z = p:GetPos().z r.ent:Fire("Open") end
				if r.kind == "lift" and r.z and tc == r.up + 110 then
					KH2Sora.Log("debug: settest %s lift i=%d up=%.1f", r.who, r.i, p:GetPos().z - r.z)
					r.z = nil
					r.ent:Fire("Close")
				end
				if r.at and r.kind ~= "seat" and r.kind ~= "lift" and tc == r.at + 12 and r.kind ~= "walk" and r.kind ~= "swing" and r.kind ~= "dash" then
					local o = p:GetPos()
					if math.abs(o.x - r.to.x) + math.abs(o.y - r.to.y) > 30 then
						r.late = r.late + 1
						KH2Sora.Log("debug: settest %s %s i=%d LATE at=%.1f,%.1f want=%.1f,%.1f", r.who, r.kind, r.i, o.x, o.y, r.to.x, r.to.y)
					end
				end
				if tc >= r.next then
					if r.i >= r.n then stop(r) else act(r, tc) end
				end
			end
		end
	end)
	hook.Add("PlayerPostThink", "kh2sora_dbg_settest", function(p)
		local r = runs[p]
		if not r or r.seen ~= false then return end
		r.seen = true
		local o, gap = p:GetPos(), engine.TickCount() - r.at
		local lost = r.from:Distance(r.to) > 50 and o:Distance(r.from) < o:Distance(r.to) and 1 or 0
		r.lost = r.lost + lost
		if gap > 0 then r.nocmd = r.nocmd + 1 end
		if gap > 0 or lost == 1 then
			KH2Sora.Log("debug: settest %s %s i=%d via=%s tc=%d gap=%d lost=%d", r.who, r.kind, r.i, r.via, r.at, gap, lost)
		end
	end)
	concommand.Add("kh2sora_dbg_setpos_test", function(ply, _, args)
		if not allowed(ply, "kh2sora_dbg_setpos_test") then return end
		local p, kind, n = who(args[1]), args[2], tonumber(args[3] or "")
		if not IsValid(p) or not kind or not n then
			return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_setpos_test <who> stand|walk|swing|air|dash|twin0|twin1|twin2|respawn|seat|lift <n>")
		end
		local ours, prop = FindMetaTable("Player").kh2soraSetPos, ents.Create("prop_physics") -- sv_setpos.lua's: players only
		KH2Sora.Log("debug: settest setpos ours: player=%d prop=%d", p.SetPos == ours and 1 or 0, prop.SetPos == ours and 1 or 0)
		prop:Remove()
		runs[p] = { p = p, who = args[1], kind = kind, n = n, i = 0, nocmd = 0, lost = 0, late = 0, next = engine.TickCount(), home = p:GetPos() }
	end)
end

-- ------------------------------------------------------------------ Heartless and Nobodies (sv_mob.lua): parts off, hit all, what they cost
do
	local function L(fmt, ...) KH2Sora.Log("MOB " .. fmt, ...) end
	local function heads()
		local n = 0
		for _ in pairs(KH2Sora.Mobs and KH2Sora.Mobs() or {}) do n = n + 1 end
		return n
	end
	local function offNow()
		local l = {}
		for k, v in pairs(KH2Sora.MobOff or {}) do if v then l[#l + 1] = k end end
		table.sort(l)
		return l[1] and table.concat(l, ",") or "-"
	end
	concommand.Add("kh2sora_dbg_mob_off", function(ply, _, args)
		if not allowed(ply, "kh2sora_dbg_mob_off") then return end
		local O, k = KH2Sora.MobOff, args[1] or ""
		if not O or k ~= "none" and (O[k] == nil or args[2] ~= "0" and args[2] ~= "1") then
			return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_mob_off think|send|fx 1|0, or none")
		end
		if k == "none" then for n in pairs(O) do O[n] = false end else O[k] = args[2] == "1" end
		L("dbg off=%s", offNow())
	end)

	concommand.Add("kh2sora_dbg_mob_hit", function(ply, _, args)
		if not allowed(ply, "kh2sora_dbg_mob_hit") then return end
		local power, p = tonumber(args[1] or ""), args[2] and who(args[2]) or not args[2] and host(ply) or nil
		if not power or power < 1 or not IsValid(p) or not KH2Sora.Mobs then
			return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_mob_hit <power> [userid|host|humanN|botN]")
		end
		local n, left = 0, 0
		for ent in pairs(KH2Sora.Mobs()) do
			if KH2Sora.MobCanHit(p, ent) then
				n = n + 1
				KH2Sora.BossTakeHit(ent, p, { power = power, react = 0 }, 0, nil, nil, 0)
				if KH2Sora.MobCanHit(p, ent) then left = left + 1 end
			end
		end
		L("dbg hit n=%d by=%d power=%.0f left=%d", n, p:UserID(), power, left)
	end)

	-- a message that goes out in their tick: its bytes for everybody it goes to (core/netend.lua sends by these two). What the engine sends by itself (the
	-- enemies' NetworkVars: places and poses) is not in it: tools/mobs_cost.py relay counts everything on the line
	local function sends(S, fn, all)
		return function(to, ...)
			local list = all and player.GetHumans() or to
			if not all then list = to == nil and {} or to.UserID and { to } or to.GetPlayers and to:GetPlayers() or to end -- a player, a CRecipientFilter, a list
			local bytes = S.stack[1] and net.BytesWritten() or 0
			for _, p in ipairs(list) do if IsValid(p) and not (p.IsBot and p:IsBot()) then MobStat.sent(S, p:UserID(), bytes) end end
			return fn(to, ...)
		end
	end
	local cost = mobCases({ realm = "sv",
		start = function()
			local C = mobCost({ "script", "traces", "sending", "hits" })
			local B = KH2Sora.BossShare
			local MobRun = B.load().MobRun
			C.rest()
			C.part(MobRun, "frame", "script")
			C.part(MobRun, "hits", "script")
			C.part(KH2Sora, "MobAttack", "hits")
			for _, k in ipairs({ "sendPlace", "sendEvents", "flushEvents", "sendFade", "setRec" }) do C.part(B, k, "sending") end
			C.part(KH2Sora, "RingLine", "traces", "asked")
			C.part(KH2Sora, "MobLine", "traces", "traced")
			for _, k in ipairs({ "MobRound", "MobBox", "MobClose" }) do C.part(KH2Sora, k, "traces", "traced") end -- (MobGap: MapHull)
			C.part(KH2Sora, "MapLine", "traces", "traced")
			C.part(KH2Sora, "MapHull", "traces", "traced")
			C.swap(net, "Send", function(fn) return sends(C.S, fn) end)
			C.swap(net, "Broadcast", function(fn) return sends(C.S, fn, true) end)
			return C
		end,
		state = function()
			local off = offNow()
			return heads(), KH2Sora.BossShare.ring() and "a boss fight" or nil, off, " off=" .. off
		end,
	})
	concommand.Add("kh2sora_dbg_mob_cost", function(ply, _, args)
		if not allowed(ply, "kh2sora_dbg_mob_cost") then return end
		local a = args[1] or ""
		if not KH2Sora.BossShare or not KH2Sora.Mobs then return L("cost refused: no sv_mob") end
		if a == "on" then
			if cost.C then return end
			if heads() > 0 then return L("cost refused: %d of them are there already (their map traces would be missing)", heads()) end
			cost.on()
			hook.Add("Tick", "kh2sora_dbg_mobcost", cost.tick)
			L("cost on call=%.5f ms", cost.C.S.unit)
		elseif a == "off" then
			cost.off()
			hook.Remove("Tick", "kh2sora_dbg_mobcost")
			L("cost off")
		elseif a == "stop" then cost.stop()
		else cost.begin(a) end
	end)
end
