-- Move glue (Task 12): KH2 locomotion (core/loco.lua) drives the Sora player. Shared and predicted: the Move hook reads
-- only the player's NetworkVars, the move data and traces, so client prediction runs the same code as the server.
--
-- Each tick (decision 0001, mode a: Move returns true, our own hull collision):
--   1. Frame clock: Clock.advance(engine.TickInterval()) gives the GFR due (60/s); one Loco.step per 2 GFR
--      (Params.physStep, EXE); the odd GFR and the fraction are kept in ClockFrac.
--   2. Input: the stick the client put in the command (cl_input.lua: forward / side = -1..1 x 10000, raw, not a speed)
--      -> core/stick.lua; the jump = IN_JUMP. A press seen on a tick with no step is latched until the next step and
--      counts as held on it (GUESS-light: KH2 polls the pad every GFR, its 2-GFR physics step sees a press made on
--      either frame). kh2sora_feature_chaintime 1 (C4): the attack press keeps its frame after the last step (KS_atk_f,
--      M.press_frame): one on the frame between the steps is read there (input.attack_sub = 1, core/loco.lua).
--   3. Loco.step(state, input, world) with world = the previous step's move result (never nil while airborne).
--   4. The request's move (KH cm) -> GMod units (core/units.lua via core/movemath.lua), then the mover:
--        ground step: the level move projected on the floor plane (KH2 keeps the 3D length: our notes "Ground
--        slopes"), hull slide (4 clips), step-up by ply:GetStepSize() (GUESS: Source 18 u), snap down by
--        StepSize + 2 (GUESS; decision 0003) -> on_ground; no floor in reach = on_ground false (Loco walks off on its next step).
--        req.edge (a hit push is active, Ref 16.5): first the move lengthened by req.edge is slid and floor-probed with
--        the same snap reach; no floor = the step's move is cancelled, Loco.edge_stop zeroes the push (ev edge_stop).
--        air step: the asked 3D move, hull slide; on_ground = a floor (normal z >= 0.7, GUESS: Source) hit or within
--        0.25 u under the end point. got_dz / req_dz = the vertical result / ask in KH cm (Loco decides the ceiling
--        from got / req < CeilingStop and the landing from on_ground and got <= 0).
--   5. The state goes back into the NetworkVars (KH2Sora.MOVE_VARS, sh_player_class.lua).
--   Drawn origin (s3, judder fix): the steps move a hidden physics position (StepPos); the player's origin is
--   StepPrev + (StepPos - StepPrev) * t, t = the GFR since the last step / physStep (0..1). GMod ticks at 66/s and a
--   step comes 30 times a second, so without this some ticks moved him a whole step (16 cm at a run) and others not
--   at all: measured on g1 (tests/live/judder.live) the drawn run speed swung 0..537 u/s frame to frame. Cost: the
--   drawn body trails the physics by up to one step (2 GFR = 33 ms). An origin that differs from the last DrawPos by
--   more than DRAW_JUMP (a teleport by the map or another addon) restarts StepPos / StepPrev there.
--   s7 (kh2sora_feature_drawsmooth 1): the facing the same way: YawPrev = the yaw before the last step, KH2Sora.DrawYaw
--   draws between it and Yaw (core/drawsmooth.lua DS.step_yaw).
--   s7 (kh2sora_feature_battlestance 1): KH2's battle mode per GFR (core/bstance.lua: a live HOSTILE candidate of
--   KH2Sora.TargetCands within 1200 cm on the ground plane = an enemy, project decision: BStance.is_enemy) in KS_bmode / KS_btimer / KS_bgrace (s10: with the stance's own distance
--   kh2sora_stance_range its state rides in KS_btimer, KH2Sora.StanceMode; the music's = NW2Int kh2sora_music_fight); sh_anim.lua
--   plays the battle idle / walk / run then. Log (server): kh2sora: STANCE battle|field enemy=<cm>|none at each switch.
-- The engine moves him instead (return nil, the state starts fresh after) for noclip / ladder / any move type but
-- MOVETYPE_WALK, vehicles, water up to the waist, and when dead.
-- Not handled yet (GUESS / later): moving platforms and base velocity, pushing props, crouch (always the standing hull).
--
-- Log (server only, kh2sora_debug_move 1), one line per Loco step:
--   kh2sora: MOVE mode=%s gfr=%d v=%.3f y=%.2f vy=%.3f dh=%.3f gnd=%d p=%.1f,%.1f,%.1f cmd=%d st=%.2f,%.2f[ ev=a,b]
--   v = Loco's horizontal velocity, KH cm/GFR; y = the player's z in KH cm; vy = Loco's vertical velocity (KH cm/GFR);
--   dh = the horizontal distance really moved this step / 2 GFR (KH cm/GFR); gnd = the move's on_ground;
--   p = position in units; cmd = the user command's number, st = the stick it carried (x, y); ev = the step's Loco events (jump_start, launch, short_hop, ceiling, walkoff, landed,
--   land_free, roll_start, hit).
--   kh2sora: HIT react=%d class=%d result=%s  per queued hit, on the step that takes it (result false = i-frames).
--   Guard (guard task 3, kh2sora_feature_guard 1): the IN_SPEED press is read with the roll OR the guard feature on
--   (roll_level 0 when the roll feature is off); input.guard_on = the feature; Loco picks roll (active stick) or Guard
--   (stick at rest). input.block from BlockSeq / BlockDir (header of the block queue below). Logs:
--   kh2sora: GUARD start | GUARD turn from=%.1f to=%.1f lock=%s (fbguard: he faced his lock (nil = the auto target), GMod yaws) | GUARD end mode=%s | GUARD apply result=reflect|invuln|window|late seq=%d inv=%d mode=%s
--   The MOVE line ends with face=%.1f (state.yaw) gface=%.1f (state.gun_face), both as GMod yaws.
--   Aerial Recovery (aerial recovery plan task 2): input.aerialrec = kh2sora_feature_aerialrecovery AND
--   Abil.has(KH2Sora.AbilSet(ply), "aerialrecovery") = kh2sora_ability_aerialrecovery (Loco's `airrecover` mode, core/aerialrec.lua). Logs (server, kh2sora_debug_move 1):
--   kh2sora: AERIAL start blowgfr=%d face=%.1f v=%.2f   (the blow's GFR at the press, the GMod yaw, cm/GFR horizontal)
--   kh2sora: AERIAL refused why=off|mode|early mode=%s gfr=%d   (a jump press in blow / blowland / airflinch that did nothing)
--   Air combo stage 2 (aircombo2 task 1): afinOn = kh2sora_feature_airfinish; input.airfinish = afinOn; limits (with .stats) are
--   also built when afinOn (ACOMBO lines still only while aircOn). Loco passes limits.stats as Combo's ctx.stats (the ptya
--   ability gate, aircombo2 task 2). Logs (kh2sora_debug_move 1, only while afinOn), at each ev.swing_start:
--   kh2sora: AFIN swing=%s idx=%d d74=%d d75=%d air=%d stats=%s cmd=%d   (server; idx = the ptya index picked (s.ev.pick),
--     stats = the equipped stat ids sorted, joined by ",", or "-")
--   kh2sora: AFIN pred swing=%s idx=%d cmd=%d   (client, IsFirstTimePredicted() only)
--   aircombo2 task 3 (server, kh2sora_debug_move 1, only while afinOn): the range 3 hold and the air trigger 16 lock (Loco
--   ev.hold / ev.air_cmdlock; y = Loco's height, KH cm; dy = the step's asked vertical move, KH cm):
--   kh2sora: AFIN hold swing=%s gfr=%d y=%.1f   (the first held step of a swing)
--   kh2sora: AFIN drop swing=%s gfr=%d dy=%.1f   (the first step after it: the start of the fall, or the swing cut)
--   kh2sora: AFIN cmdlock swing=%s lock=%d   (an air swing's end set the command lock)
--   Ground abilities stage A (abilities_a task 1): abilA = kh2sora_feature_abilities_a; input.abil_a = abilA; limits are also
--   built when abilA (KH2Sora.AbilSet already zeroes the six stage-A ConVars while it is 0: Abil.gate_a).
--   abilities_a task 2 (kh2sora_debug_move 1, only while abilA), at each ev.swing_start whose motion is one of the five
--   (Abil.move_of): kh2sora: GABIL swing=%s move=%s idx=%d d74=%d d75=%d stats=%s cmd=%d   (server; stats = the equipped
--   ground stat ids sorted, or "-") / kh2sora: GABIL pred swing=%s idx=%d cmd=%d   (client, IsFirstTimePredicted() only).
--   Ground abilities stage B (abilities_b task 2): abilB = kh2sora_feature_abilities_b (KH2Sora.AbilBOn); input.abil_b = abilB;
--   limits also built when abilB. Its two swings (Abil.B_MOTIONS) log BABIL in place of GABIL, only while abilB, same fields
--   (stats = the stage B ids) and the same client "BABIL pred" line.
--   Ground abilities stage C (abilities_c tasks 1 / 3): abilC = kh2sora_feature_abilities_c (KH2Sora.AbilCOn); input.abil_c = abilC;
--   limits also built when abilC; IN_SPEED is read when abilC too. Debug lines, only while abilC (cabilLog):
--   kh2sora: CABIL swing=%s move=%s idx=%d via=square|reflect|blow|pick d74=%d d75=%d cmd=%d   (server)
--   kh2sora: CABIL pred swing=%s via=%s cmd=%d   (client, IsFirstTimePredicted() only)
--   kh2sora: CABIL refused via=%s why=%s gfr=%d   (server) / CABIL rooty swing=a316 gfr=%d y=%.1f blocked=%d   (server; GFR 24, 32, 64 of the
--   root; y = its height there, blocked = 1 once a ceiling stopped him)
--   abilities_a task 3 (server): kh2sora: GABIL turn swing=%s gfr=%d from=%.1f to=%.1f lock=%d   (Loco ev.lockturn, frame
--   trigger 21 after GFR 0; from / to = Loco yaws in degrees (KH2 yaw), lock = the lock target's EntIndex)
--   Air combo stage 1 (aircombo1 task 2): aircOn = kh2sora_feature_aircombo; input.aircombo = aircOn, input.limits =
--   Abil.limits(KH2Sora.AbilSet(ply)) only while aircOn (read once per Move call from the replicated kh2sora_ability_*
--   ConVars, so client and server pick the same swing; core/combo.lua ctx.limits, Combo Master). Feature 0 = nil limits =
--   the Params combo limits (main). Logs (kh2sora_debug_move 1, only while aircOn), at each ev.swing_start:
--   kh2sora: ACOMBO swing=%s d74=%d d75=%d air=%d max=%d fin=%d cm=%d cmd=%d   (server; max = the air / ground limit of
--     the swing's side, fin = finisherCount, cm = Combo Master, cmd = the user command's number)
--   kh2sora: ACOMBO pred swing=%s d74=%d cmd=%d   (client, IsFirstTimePredicted() only: match its cmd with the server's)
--   kh2sora: ACOMBO snap swing=%s from=%.1f to=%.1f cmd=%d   (server; the A332 lock snap at GFR 0, GMod yaws as MOVE face=)
--
-- Weapons task 4 (gun facing, "twist, then turn"): when KH2Sora.WeaponKind(ply) is "gun" (kh2sora_feature_weapons 1),
--   input.aim_yaw = the lock target's direction when locked, else the camera yaw (M.cam_yaw(move angles)). Loco keeps
--   state.gun_face (KS_gun_face); its yaw / movement do not change. KH2Sora.DrawYaw(ply) -> GMod yaw = gun_face with a
--   gun, else Yaw (sh_anim.lua's render angles).
--
-- Phase 3 task 8 (combat glue; sh_target.lua has the target helpers):
--   Attack: IN_ATTACK's press (cl_input.lua: mouse 1, the pad's attack role by layout, a live press) reaches Loco as
--   input.attack_pressed only with kh2sora_feature_combat 1, the Keyblade out (spec 7) and gen/combat.lua loaded
--   (weapons task 8: or a combo melee weapon out, KH2Sora.ComboWeapon with kh2sora_feature_weapons 1; its press is
--   IN_BULLRUSH, moved there from IN_ATTACK by sh_weapons.lua's StartCommand)
--   (Combo.set_data). Latched like the jump (KS_atk_latch) until the next step; lost when Combo refuses it (no buffer).
--   Lock: IN_ALT1 = the R1 toggle, IN_WEAPON1 / IN_WEAPON2 = switch right / left, each press in 12 commands and counted once
--   (core/presshold.lua; what was counted last is kept with the switch latch), only with kh2sora_feature_lockon 1 and the Keyblade
--   out; latched (KS_lock_latch, KS_sw_latch). Feature off / no Keyblade: no lock (LockTarget cleared). kh2sora_debug_move 1
--   (server): "LOCK press ply=<index> n=<command> lock=0|1 sw=-1|0|1"; the client's first command: "LOCKCMD sent n=" (cl_input.lua).
--   Weapons task 10 (W7): with kh2sora_feature_weapons 1 ANY weapon locks too (KH2Sora.LockWeapon), by the same keys
--   (pad R1 / live R1 / mouse 3); IN_ATTACK2 stays its secondary. A gun / plain
--   weapon runs no auto target (AutoTarget NULL): its toggle locks the nearest candidate. Off reason "weapon" = the
--   weapon out cannot lock (feature weapons 0 and no Keyblade).
--   Targets, once per tick (either feature on, Keyblade out): KH2Sora.TargetCands; per Loco step, before it: Target.auto
--   (window = a range 22 / 28 turn window ran in the last step's GFR; gfr = STEP), Target.keep then lock_toggle (keep
--   first: a stale id would make lock_toggle release), switch; input.combo_ctx = Target.combo_ctx + aim (the lock, else
--   the auto target) + edge_ahead (KH2Sora.EdgeAhead, probed only on a step with a press, on the ground).
--   input.connected = KS_connected (the server's hit bit, Task 9 writes it) on the tick's first step only (Loco latches
--   it; a later step of the same tick may already be a new swing).
--   NetworkVars written: AutoTarget, LockTarget (Entity), AutoHold (Int, GFR).
--   Hits (phase 3 task 9): on the SERVER, with the attack enabled, every step that ends in a swing is handed to
--   KH2Sora.CombatStep(ply, before {atk, swing, gfr}, after {atk, swing, gfr, d74, d75, yaw, pos (u), start}); sv_combat.lua
--   sweeps them in FinishMove. KH2Sora.CombatGen = the loaded gen/combat.lua (its atkp rows).
--   Log (server): kh2sora: LOCK on ent=%s | LOCK off reason=toggle|lost|feature|weapon|held|dead|engine (held: a boss holds him, heldMove; dead: killed while locked; engine: noclip / vehicle / water / ladder) | LOCK switch ent=%s; with
--   kh2sora_debug_move 1 also kh2sora: ATTACK press on=%d keyblade=%d data=%d per IN_ATTACK press.
--
-- Magic (magic task 7, kh2sora_feature_magic 1; 0 = no input.magic, no latch: main): gen/magic.lua through GenLoad (shared, as
--   gen/combat.lua) -> Loco.Magic.set_data. KS_cast_latch (a small id in a Float slot) = the spell press of the command
--   (its impulse, cl_input.lua, core/presshold.lua; core/magic.lua Magic.latch: 1..4 a shortcut, 5..10 a spell of the Magic page) +
--   16 x the press counted last (spells and items), read by the
--   tick's first step as input.cast_slot and dropped there (no buffer); only with the Keyblade out and the attack feature's data
--   (atkOn), and not in the command that starts a fresh state (Mode 0). input.magic = { on, level = kh2sora_magic_level,
--   spells = the player's kh2sora_magic_shortcuts (his own ConVar / user info on the server; read on a press only), charging /
--   mp = the NW2 values of sv_mp.lua }. Debug lines (kh2sora_debug_move 1): "CAST start / refused / shot / end" from
--   sv_magic.lua, "CAST pred ..." from cl_magic.lua.
-- Items (items tasks 3 / 4, kh2sora_feature_items 1; 0 = no input.item: main): the command's press 231..238 (core/presshold.lua) = use slot 1..8;
--   sh_items.lua latches and gates it, input.item reaches the tick's first step, sv_items.lua follows the step's events.
--
-- Drive Forms (drive task 7, kh2sora_feature_drive 1; 0 = exactly main: input.drive_on false, no form data read by Loco,
--   no DRIVE line): input.drive_on, input.form_lv = { [id] = each Forms.DEFS lvCvar } (master task 1), input.drive =
--   { seq = DriveSeq, form = DriveReq } (the server's queue head, sv_drive.lua), input.form_limits = { [id] =
--   Forms.limits(id, KH2Sora.AbilSet) } for every DEFS id (R6).
--   master task 7: a form row's own feature ConVar 0 while he is in it (or driving into it) = input.drive_on false for that
--   step: Loco's revert "off". The auto target's range = the form's plyr autoRange (Master 500).
-- Limit Form (limit task 9; core/limit.lua, core/loco.lua header): DriveReq 16 + n = a Limit command, off with the form's feature.
--   KS_rc_latch = the follow-up press (a new edge of IN_GRENADE1 / IN_GRENADE2): input.react_pressed of the next step, only in mode limit / airlimit; beside the tram of Twilight Town input.leap (D-TOWN-22).
--   input.form_roll_level = the form's own Dodge Roll (kh2sora_limit_level), 0 with kh2sora_feature_roll 0. The form's root tracks: gen/limit_rootmotion.lua.
--   Server: KH2Sora.LimitStep(ply, s, pos) (sv_limit.lua). Client: kh2sora: LIMIT pred start cmd=%s seq=%d first=%d
-- The skateboard (sh_board.lua, core/board.lua; its modes board_*): while he rides IN_ATTACK / IN_BULLRUSH, IN_SPEED and IN_GRENADE1 / 2 are its presses (the latches they have on foot), there is no
--   attack, lock, spell or item, and KH2Sora.BoardInput / BoardAfter stand round each step. Who neither rides nor has asked for it: two Vectors are read in a step, nothing else.
-- Aerial Dodge (master tasks 4 / 7; core/loco.lua header): input.adodge_on = true in a form whose growth ability it is
--   (Master), in base Sora with kh2sora_feature_aerialdodge 1 (with or without the Drive feature); else nil (main). Logs
--   (kh2sora_debug_move 1; the server "DODGE ..", the predicting client "DODGE pred .."):
--   kh2sora: DODGE ply=%d lv=%d form=%s h=<arc cm> v=<cm/GFR>   kh2sora: DODGE refused ply=%d why=level|early|used form=%s
--   kh2sora: DODGE apex ply=%d dy=<KH cm over the press height>
--   Form data, loaded once in both realms like gen/combat.lua (KH2-derived, git-ignored, may be absent), per DEFS row:
--   gen/forms.lua -> Loco.AnimPick.set_form(id, forms[key].seq); gen/<key>_combat.lua -> Loco.Combo.set_data(t, id);
--   KH2Sora.FormData[id] = true (the server refuses a Drive without it: why nodata), KH2Sora.FormGen[id] = that table
--   (sv_combat.lua's atkp rows),
--   KH2Sora.FormsGen = gen/forms.lua. A fresh Loco state takes no queue entry queued before it (s.drive_done = DriveSeq).
--   Server: KH2Sora.DriveStep(ply, s, cmd) after every step (Drive.follow / Drive.enter, sv_drive.lua), KH2Sora.DriveFresh
--   on a fresh state; KH2Sora.DriveState(ply) -> Loco.drive_state of the networked state (nil with no state).
--   Logs: kh2sora: DRIVE pred start form=%s seq=%d cmd=%d first=%d   (client, once per Drive seq, the first prediction
--     that has the start; first = IsFirstTimePredicted(): 0 = seen in a re-prediction (task 11); the server's DRIVE start
--     is sv_drive.lua's); kh2sora_debug_move 1 (server): kh2sora: DRIVE jump h=%.1f seq=%s form=%s lv=%d at a jump's
--     start, kh2sora: DRIVE apex dy=%.1f (KH cm over the take-off, on the first falling step after the take-off rise).
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Clock = need("kh2sora/core/clock.lua")
local Loco = need("kh2sora/core/loco.lua")
local Stick = need("kh2sora/core/stick.lua")
local Units = need("kh2sora/core/units.lua")
local Params = need("kh2sora/core/params.lua")
local Pack = need("kh2sora/core/loco_pack.lua")
local M = need("kh2sora/core/movemath.lua")
local Hurt = need("kh2sora/core/hurt.lua")
local Roll = need("kh2sora/core/roll.lua") -- s8: Roll.clamp_level
-- Loco's own Combo instance (include() returns a new table per call: set_data must reach the one Loco reads)
local Combo = Loco.Combo
assert(Combo, "kh2sora: Loco.Combo missing")
local Target = need("kh2sora/core/target.lua")
local PressHold = need("kh2sora/core/presshold.lua")
local BStance = need("kh2sora/core/bstance.lua") -- s7 combo-smooth
local DS = need("kh2sora/core/drawsmooth.lua")   -- s7 combo-smooth
local WallHit = need("kh2sora/core/wallhit.lua")   -- fx plan task 6
local Blade = need("kh2sora/core/blade.lua")       -- fx plan task 6: this file's own instance (the wall trace's blade line)
local Forms = need("kh2sora/core/forms.lua")       -- drive task 7
local SP = need("kh2sora/core/shadowpull.lua")      -- pushfix: the engine's physics shadow or a teleport

-- release task 1: every gen table below comes through KH2Sora.GenLoad (sh_gen.lua): with kh2sora_feature_ownbuild 1 a
-- client reads its own build and uses these shared (predicted) tables only when they match the server's (else as absent).
-- GenLoad:when calls back at once on the server and on main's path; a remote client may wait a few ticks for the
-- server's hashes (the tables then arrive before its first predicted move that needs them, or the fallbacks run).
local GL = KH2Sora.GenLoad
-- Dodge Roll's root motion (gen/rootmotion.lua, KH2-derived build output, git-ignored): may be absent.
KH2Sora.RollRootMissing = true
GL:when("kh2sora/gen/rootmotion.lua", { shared = true }, function(tbl)
	if tbl then
		Loco.set_root(tbl)
		KH2Sora.RollRootMissing = nil
	end
end)
-- KH2's combo data (gen/combat.lua, KH2-derived build output, git-ignored): may be absent -> no attacks.
-- KH2Sora.CombatGen (the atkp rows, the swings' lengths) is also what this client DRAWS every Sora's swings with, so a
-- client whose table differs from the server's keeps its own there (release task 1: drawn, not predicted): only
-- Combo.set_data and CombatData (the prediction) need the match.
local function drawnOwn(rel, why)
	if CLIENT and why ~= "lua" and why ~= "missing" then return (GL:read(rel)) end
	return nil
end
-- The motions this server's build has a length for, per form: a swing without one would never end, so nobody starts it
-- (Loco.set_server_motions). A client reads the server's list, whatever its own build has.
local MOTIONS_KEY = "kh2sora_motions:"
local function partKey(id, i) return MOTIONS_KEY .. id .. (i > 1 and ":" .. i or "") end
local motionParts = {} -- id -> how many were sent
local function publishMotion(id)
	local parts = Loco.motion_parts(id)
	for i = 1, math.max(#parts, motionParts[id] or 0) do SetGlobal2String(partKey(id, i), parts[i] or "") end
	motionParts[id] = #parts
end
local function publishMotions()
	if CLIENT then return end
	publishMotion(0)
	for id in pairs(Forms.DEFS) do publishMotion(id) end
end
if CLIENT then
	local joined = {} -- form -> { first part, last part, list }: asked in every step
	local function motionsOf(form)
		local a, b = GetGlobal2String(partKey(form, 1), ""), GetGlobal2String(partKey(form, 2), "")
		local j = joined[form]
		if not j or j[1] ~= a or j[2] ~= b or not j[3] then
			j = { a, b, Loco.motion_join(function(i) return GetGlobal2String(partKey(form, i), "") end) }
			joined[form] = j
		end
		return j[3]
	end
	Loco.set_server_motions(motionsOf)
end
-- one line per motion and realm: "kh2sora: NOMOTION swing=a311 form=base: ..."
local noMotionLogged = {}
local function logNoMotion(name, form)
	name = string.lower(name)
	local key = form .. ":" .. name
	if noMotionLogged[key] then return end
	noMotionLogged[key] = true
	KH2Sora.Log("NOMOTION swing=%s form=%s: the server's build has no length for it, not played (run the Convert again)",
		name, Forms.name(form) or "base")
end
if KH2Sora.TrinityLoco then KH2Sora.TrinityLoco(Loco) end
KH2Sora.CombatData = false
GL:when("kh2sora/gen/combat.lua", { shared = true }, function(tbl, why)
	if tbl then Combo.set_data(tbl) end
	KH2Sora.CombatData = tbl ~= nil
	KH2Sora.CombatGen = tbl or drawnOwn("kh2sora/gen/combat.lua", why) -- sv_combat.lua reads its atkp rows (Task 9)
	if KH2Sora.OnCombatGen then KH2Sora.OnCombatGen(KH2Sora.CombatGen) end -- sh_anim.lua's AnimPick (a late client)
	-- pre-flip (I2): the client's melee remap follows the server's data (WK.remap_data, sh_weapons.lua)
	if SERVER then SetGlobalBool("kh2sora_combat_data", KH2Sora.CombatData) end
	publishMotions()
end)
-- drive task 7: the form data (gen/forms.lua, gen/<key>_combat.lua: KH2-derived build output, git-ignored, may be absent),
-- read once in both realms on Loco's own Combo / AnimPick instances; used only with kh2sora_feature_drive 1 (Loco)
KH2Sora.FormData = KH2Sora.FormData or {}
KH2Sora.FormGen = KH2Sora.FormGen or {}
GL:when("kh2sora/gen/forms.lua", { shared = true }, function(forms, why)
	KH2Sora.FormsGen = forms or drawnOwn("kh2sora/gen/forms.lua", why) -- drawn (sh_anim) / menu rows; predicted = forms
	if KH2Sora.OnFormsGen then KH2Sora.OnFormsGen(KH2Sora.FormsGen) end -- sh_anim.lua: its own AnimPick (a late client)
	for id, d in pairs(Forms.DEFS) do -- master task 1: one load per form row
		GL:when("kh2sora/gen/" .. d.key .. "_combat.lua", { shared = true }, function(fc)
			local fr = forms and forms[d.key]
			if type(fr) == "table" and type(fr.seq) == "table" and fc then
				Loco.AnimPick.set_form(id, fr.seq)
				Combo.set_data(fc, id)
				Loco.set_root(fc.root, id) -- formroot: his own swings' root tracks (Loco.own_form says when they are used)
				KH2Sora.FormData[id] = true
				KH2Sora.FormGen[id] = fc
				publishMotions()
			end
		end)
		if d.ownRoot then -- limit task 9
			GL:when("kh2sora/gen/" .. d.key .. "_rootmotion.lua", { shared = true }, function(t) Loco.set_root(t, id) end)
		end
	end
end)

-- magic task 7: the spells and their cast motions, on Loco's own Magic instance (absent / not the server's = no spell: "nodata")
GL:when("kh2sora/gen/magic.lua", { shared = true }, function(t)
	Loco.Magic.set_data(t)
end)

-- fx plan task 6 (kh2sora_feature_fx 1): the swing's blade line (gen/blade.lua seg, KH2-derived build output, git-ignored: may be
-- absent -> no wall rebound). Final review I3: read like gen/combat.lua, from the LUA path only (the server's file; the server
-- sends it, kh2sora_init.lua), loaded once here in both realms; the server publishes kh2sora_wall_data and a client predicts
-- the rebound only while it is set, so both realms decide from the same data.
local wallBlade = false -- true = this realm's Blade has the server's blade lines
GL:when("kh2sora/gen/blade.lua", { shared = true }, function(t)
	if t then
		Blade.set_data(t)
		wallBlade = true
	end
	if SERVER then SetGlobalBool("kh2sora_wall_data", wallBlade) end
end)
-- master review I4: each form's own blades (gen/<key>_blade.lua, the same shared table rule as gen/blade.lua), per form
-- (kh2sora_wall_data_<key>). A form without them has no rebound: never base Sora's windows.
local NO_HANDS = {}
local wallHands = {} -- form id -> { "<key>_r", "<key>_l" | nil }
for id, d in pairs(Forms.DEFS) do
	GL:when("kh2sora/gen/" .. d.key .. "_blade.lua", { shared = true }, function(t)
		local two = Forms.hands(id) == 2
		local good = t ~= nil and type(t.r) == "table" and (not two or type(t.l) == "table")
		if good then
			Blade.set_data(t.r, d.key .. "_r")
			if two then Blade.set_data(t.l, d.key .. "_l") end
			wallHands[id] = { d.key .. "_r", two and d.key .. "_l" or nil }
		end
		if SERVER then SetGlobalBool("kh2sora_wall_data_" .. d.key, good) end
	end)
end
local wallMissLogged = false
local function wallData()
	if not wallBlade then return nil end
	if CLIENT and not GetGlobalBool("kh2sora_wall_data", false) then return nil end
	return true
end
-- -> the hand keys (WallHit.each) and atkp rows of the body he wears
local function wallSet(form)
	-- CombatGen alone may be this client's own, differing table (drawn, not predicted): CombatData = shared with the server
	if form == 0 then return WallHit.BASE, KH2Sora.CombatData and KH2Sora.CombatGen and KH2Sora.CombatGen.atkp or nil end
	local hands, fc = wallHands[form], KH2Sora.FormGen[form]
	if not hands or not fc then return NO_HANDS end
	if CLIENT and not GetGlobalBool("kh2sora_wall_data_" .. Forms.DEFS[form].key, false) then return NO_HANDS end
	return hands, fc.atkp
end
-- Every ConVar this file reads lives in ONE table: LuaJIT refuses a function with more than 60 upvalues (the file does not
-- load, nobody can move as Sora) and the Move hook had 56. A new one = a CV.<Name> field, never a new file-level local
-- (tests/test_upvalues.lua fails above 55). Looked up once here; CV.<Name> per command is one table read.
local CV = {}
-- NV.GetKS_y(ply) = ply:GetKS_y(), without the search through a player's three tables for each of them (some 60 a tick: core/netvars.lua accessors)
local NV = need("kh2sora/core/netvars.lua").accessors(FindMetaTable and FindMetaTable("Entity"))
CV.Fx = GetConVar("kh2sora_feature_fx")

local KeybladesW = need("kh2sora/core/keyblades.lua") -- keyblades task 8
-- The swing's blade line (grip -> tip) at blade frame g, placed at pos (GMod) / yaw, traced against the map only
-- (sh_mapask.lua; KH2's BG test, EXE). -> trace result | nil (no blade line at g), kind: in Twilight Town the kind of
-- KH2's own attack wall it met (nil: a map's wall, or none)
-- hand = the form hand's data key, nil = base Sora's blade
local function wallTrace(ply, pos, yaw, name, g, hand, reach)
	local grip, tip = Blade.seg(name, g, hand)
	if not grip then return nil end
	-- keyblades task 8: reach = his own Keyblade's length (nil = the Kingdom Key's line: feature 0, set 00, no table)
	if reach then tip = KeybladesW.wall_tip(grip, tip, reach) end
	local kp = M.from_gmod(pos.x, pos.y, pos.z)
	local a = Blade.world_point(grip, kp, yaw)
	local b = Blade.world_point(tip, kp, yaw)
	local ax, ay, az = M.to_gmod(a)
	local bx, by, bz = M.to_gmod(b)
	local tip3 = Vector(bx, by, bz)
	local grip3, axis3 = Vector(ax, ay, az), Vector(pos.x, pos.y, az)
	local tr, kind = KH2Sora.MapLine({ start = grip3, endpos = tip3, filter = ply, town = "attack" }, ply)
	if tr.StartSolid or KH2Sora.TownHides and KH2Sora.TownHides(axis3, grip3, ply) then
		-- final review I4: the grip already behind the face (Sora against a wall) or under the floor (a low swing): cast
		-- again from his body axis at the grip's height (GUESS, as Dusklight's kh2wall); still solid there = no wall
		tr, kind = KH2Sora.MapLine({ start = axis3, endpos = tip3, filter = ply, town = "attack" }, ply)
	end
	return tr, kind
end

CV.Combat = GetConVar("kh2sora_feature_combat")
CV.Lockon = GetConVar("kh2sora_feature_lockon")
local combatWarned = false
CV.Roll = GetConVar("kh2sora_feature_roll")
CV.Hurt = GetConVar("kh2sora_feature_hurt")
CV.Guard = GetConVar("kh2sora_feature_guard")
CV.GuardFace = GetConVar("kh2sora_feature_guardface") -- fbguard
CV.Battle = GetConVar("kh2sora_feature_battlestance") -- s7
CV.Stance = GetConVar("kh2sora_stance_range") -- player feedback s10: metres
CV.Smooth = GetConVar("kh2sora_feature_drawsmooth")   -- s7
CV.Chain = GetConVar("kh2sora_feature_chaintime")   -- combofix D4 / C4
CV.PropOv = GetConVar("kh2sora_feature_propoverlap") -- Reflect fix (row 27 extended to props)
CV.Push = GetConVar("kh2sora_feature_actorpush") -- P2 (landing blow): KH2's actor push-out
CV.Lag = GetConVar("kh2sora_feature_shadowlag") -- shadowlag work: a fast move that leaves the physics shadow behind
CV.Pull = GetConVar("kh2sora_feature_pushpull") -- pushfix: a shadow pull back along his way is put back too
CV.Aerial = GetConVar("kh2sora_feature_aerialrecovery") -- aerial recovery plan task 2
local Abil = need("kh2sora/core/abil.lua")
CV.Ledge = GetConVar("kh2sora_feature_ledge")
CV.AirCombo = GetConVar("kh2sora_feature_aircombo") -- aircombo1 task 2
CV.AirFinish = GetConVar("kh2sora_feature_airfinish") -- aircombo2 task 1
CV.AbilA = GetConVar("kh2sora_feature_abilities_a") -- abilities_a task 1
CV.Drive = GetConVar("kh2sora_feature_drive") -- drive task 7
CV.Magic = GetConVar("kh2sora_feature_magic") -- magic task 7
CV.MagicLv = GetConVar("kh2sora_magic_level")
CV.Magic2 = GetConVar("kh2sora_feature_magic2") -- magic 2: Magnet and Reflect
CV.FormMagic = GetConVar("kh2sora_feature_formmagic") -- spells in Wisdom, Master and Final Form
local MpAbil = need("kh2sora/core/mpabil.lua")
CV.Shortcuts = CLIENT and GetConVar("kh2sora_magic_shortcuts") or nil -- my own (only my own moves are predicted)
local function shortcutsOf(ply, two)
	local str
	if CLIENT then str = CV.Shortcuts and CV.Shortcuts:GetString() else str = ply:GetInfo("kh2sora_magic_shortcuts") end
	return Loco.Magic.shortcuts(str, two)
end
-- input.magic for this tick (header "Magic"), nil = the feature is off; canCast false drops the latch (cl.cast). One helper, so
-- the Move hook gets one upvalue more and not three. Second result = input.nofinish (magic 2 task 6: Berserk Charge, EXE),
-- nil without it; abilSet is gated by kh2sora_feature_mpabil, and it needs the MP pool only (Limit's too)
-- The command's press (a spell or an item) is counted here, once per command, with one memory for both (core/presshold.lua): the part
-- of KS_cast_latch above the waiting spell, read from the netvar so a fresh state keeps it. Third result = input.item (sh_items.lua).
local function magicInput(ply, cl, canCast, impulse, abilSet, s, n, mv)
	local on, two = CV.Magic ~= nil and CV.Magic:GetBool() or false, CV.Magic2 ~= nil and CV.Magic2:GetBool() or false
	local charging = ply:GetNW2Float("kh2sora_mpcharge", 0) > 0
	local nofinish = MpAbil.berserk(abilSet, charging) > 0 or nil
	local press, mem = 0, 0
	local gest = KH2Sora.GesturesOn ~= nil and KH2Sora.GesturesOn()
	local kept = math.floor(NV.GetKS_cast_latch(ply) + 0.5)
	local trin = KH2Sora.TrinityOn ~= nil and KH2Sora.TrinityOn()
	if on or gest or trin or (KH2Sora.ItemsOn and KH2Sora.ItemsOn()) then
		press, mem = PressHold.press(math.floor(kept / 16) % 1024, PressHold.from_impulse(impulse))
	end
	cl.castMem = 16 * mem + (gest and KH2Sora.GestureLatch(ply, cl, press, math.floor(kept / 16384) % 16, n, mv) or 0) -- (sh_gesture.lua)
		+ (trin and KH2Sora.TrinityLatch(cl, press, math.floor(kept / 262144), n) or 0) -- (sh_trinity.lua)
	local item = KH2Sora.ItemInput and KH2Sora.ItemInput(ply, s, press, n) or nil
	local id = on and Loco.Magic.latch(press, two) or 0
	if id ~= 0 then cl.cast = id end
	if not (on and canCast) then cl.cast = 0 end
	if not on or n <= 0 then return nil, nofinish, item end
	return { on = true, two = two, forms = CV.FormMagic ~= nil and CV.FormMagic:GetBool() or false, level = CV.MagicLv and CV.MagicLv:GetInt() or 1, spells = cl.cast ~= 0 and shortcutsOf(ply, two) or nil,
		charging = charging, mp = ply:GetNW2Int("kh2sora_mp", 0) }, nofinish, item
end
-- master task 1: each form row's level ConVar (Forms.DEFS lvCvar), looked up once
CV.FormLv = {}
for id, d in pairs(Forms.DEFS) do
	CV.FormLv[id] = d.lvCvar and GetConVar(d.lvCvar) or false
end
-- master task 7: each form row's own feature switch (nil = none) and base Sora's Aerial Dodge
CV.FormFeat = {}
for id, d in pairs(Forms.DEFS) do CV.FormFeat[id] = d.feature and GetConVar(d.feature) or nil end
CV.ADodge = GetConVar("kh2sora_feature_aerialdodge")
CV.FormRoot = GetConVar("kh2sora_feature_formroot")
function CV.FormRootOn() return CV.FormRoot ~= nil and CV.FormRoot:GetBool() end
-- limit task 9: the follow-up press of a running Limit (IN_GRENADE1 / 2 in turn, cl_input.lua), latched to the next step and dropped there (KH2 has no
-- buffer: EXE); the roll's level in a form that rolls by its own growth. One helper for the Move hook.
function CV.limitInput(input, s, cl, rollOn)
	if Loco.Limit.MODES[s.mode] then input.react_pressed = cl.rc end
	cl.rc = false
	local d = input.drive_on and Forms.DEFS[s.form or 0]
	if d and d.roll then
		input.form_roll_level = rollOn and Forms.growth_level("dodgeroll", s.form, input.form_lv, true) or 0
	end
end
function CV.limitPredLog(ply, s) -- once per start, as DRIVE pred start
	if ply.kh2sora_pred_lseq == (s.drive_done or 0) then return end
	ply.kh2sora_pred_lseq = s.drive_done or 0
	KH2Sora.Log("LIMIT pred start cmd=%s seq=%d first=%d", s.ev.limit_start, s.drive_done or 0, IsFirstTimePredicted() and 1 or 0)
end
local function formOn(form) -- a form whose feature went off ends as with kh2sora_feature_drive 0 (Loco revert "off")
	if form == 0 then return true end
	if form >= Loco.Limit.REQ then form = Loco.Limit.FORM end -- limit task 9: a Limit command in the queue
	local d = Forms.DEFS[form]
	if not d then return false end
	return d.feature == nil or (CV.FormFeat[form] ~= nil and CV.FormFeat[form]:GetBool())
end
-- wisdom task 8: Quick Run (Loco header) goes with Wisdom Form's switch, for base Sora too
-- abilities_c task 3: the CABIL lines (header); kh2sora_feature_abilities_c 1 and kh2sora_debug_move 1
local ROOTY_AT = { [24] = true, [32] = true, [64] = true }
function CV.cabilLog(ply, s)
	local cmd = ply:GetCurrentCommand()
	local cn = cmd and cmd:CommandNumber() or -1
	local c, no, y = s.ev.cabil, s.ev.cabil_refused, s.ev.rooty
	if CLIENT then
		if c and IsFirstTimePredicted() then KH2Sora.Log("CABIL pred swing=%s via=%s cmd=%d", tostring(s.atk), c.via, cn) end
		return
	end
	if c then
		KH2Sora.Log("CABIL swing=%s move=%s idx=%d via=%s d74=%d d75=%d cmd=%d", tostring(s.atk), tostring(Abil.move_of(s.atk)),
			s.ev.pick or -1, c.via, s.d74 or 0, s.d75 or 0, cn)
	end
	if no then KH2Sora.Log("CABIL refused via=%s why=%s gfr=%d", no.via, tostring(no.why), s.gfr) end
	if y and (ROOTY_AT[y.gfr] or ROOTY_AT[y.gfr - 1] or s.ev.rooty_blocked) then
		KH2Sora.Log("CABIL rooty swing=%s gfr=%d y=%.1f blocked=%d", tostring(s.atk), y.gfr, y.y, s.ev.rooty_blocked and 1 or 0)
	end
end

-- KH2Sora.AbilKept, or without sh_abil.lua the same worked out now
local FORM_LIMITS = { __index = function(t, id) return Forms.DEFS[id] and Forms.limits(id, t.of) or nil end }
function CV.abil(ply)
	if KH2Sora.AbilKept then return KH2Sora.AbilKept(ply) end
	local set = KH2Sora.AbilSet(ply)
	return { set = set, limits = Abil.limits(set), forms = setmetatable({ of = set }, FORM_LIMITS) }
end
function CV.QRunOn()
	return CV.Drive ~= nil and CV.Drive:GetBool() and formOn(Forms.ID.wisdom)
end
-- final task 4: the Glide goes with Final Form's switch, for base Sora too
function CV.GlideOn()
	return CV.Drive ~= nil and CV.Drive:GetBool() and formOn(Forms.ID.final)
end
-- "GLIDE ..." lines (kh2sora_debug_move 1), server and the predicting client: start, lean, end, and the height once a second
function CV.GlideLog(ply, s, dist)
	if CLIENT and not IsFirstTimePredicted() then return end
	local tag = SERVER and "" or " pred"
	local id = ply:EntIndex()
	if s.ev.glide_start then
		ply.kh2sora_gbank, ply.kh2sora_gt = nil, CurTime() + 1
		KH2Sora.Log("GLIDE%s start ply=%d lv=%d form=%s mode=%s floor=%.0f", tag, id, s.ev.glide_start, tostring(Forms.name(s.form or 0)),
			s.mode, dist or -1)
	end
	if s.ev.glide_end then
		KH2Sora.Log("GLIDE%s end ply=%d why=%s floor=%.0f", tag, id, s.ev.glide_end, dist or -1)
	elseif s.mode == "glide" or s.mode == "hover" then
		if s.bank ~= ply.kh2sora_gbank then
			ply.kh2sora_gbank = s.bank
			KH2Sora.Log("GLIDE%s bank ply=%d side=%s", tag, id, s.bank or "-")
		end
		if CurTime() >= (ply.kh2sora_gt or 0) then
			ply.kh2sora_gt = CurTime() + 1
			KH2Sora.Log("GLIDE%s h=%.1f v=%.2f vy=%.2f ply=%d", tag, dist or -1, math.sqrt(s.vel.x * s.vel.x + s.vel.z * s.vel.z), s.vel.y, id)
		end
	end
end
-- "QRUN ..." and "MOVE carry ..." lines (kh2sora_debug_move 1), server and the predicting client; carry once a second
function CV.WisdomLog(ply, s)
	if CLIENT and not IsFirstTimePredicted() then return end
	local tag = SERVER and "" or " pred"
	if s.ev.qrun_start then
		KH2Sora.Log("QRUN%s start ply=%d lv=%d form=%s face=%.1f", tag, ply:EntIndex(), s.ev.qrun_start, tostring(Forms.name(s.form or 0)),
			M.gmod_yaw(s.yaw))
	elseif s.ev.qrun_end then
		KH2Sora.Log("QRUN%s end ply=%d why=%s", tag, ply:EntIndex(), s.ev.qrun_end)
	end
	if s.ev.carry and CurTime() >= (ply.kh2sora_carryt or 0) then
		ply.kh2sora_carryt = CurTime() + 1
		KH2Sora.Log("MOVE%s carry ply=%d v=%.2f target=%.2f", tag, ply:EntIndex(), s.ev.carry.v, s.ev.carry.target)
	end
end
-- "DODGE ..." lines (kh2sora_debug_move 1), server and the predicting client: the press, then the apex over its height
local function dodgeLog(ply, s, z0, z1)
	if CLIENT and not IsFirstTimePredicted() then return end
	local tag = SERVER and "DODGE" or "DODGE pred"
	if s.ev.adodge then
		ply.kh2sora_jy = nil -- the jump's own apex line would read the dodge's
		ply.kh2sora_ady = Units.u_to_khcm(z0)
		KH2Sora.Log("%s ply=%d lv=%d form=%s h=%.1f v=%.1f", tag, ply:EntIndex(), s.ev.adodge, tostring(Forms.name(s.form or 0)),
			s.arc.h, math.sqrt(s.hvel.x * s.hvel.x + s.hvel.z * s.hvel.z))
	elseif s.ev.adodge_refused then
		KH2Sora.Log("%s refused ply=%d why=%s form=%s", tag, ply:EntIndex(), s.ev.adodge_refused, tostring(Forms.name(s.form or 0)))
	end
	if ply.kh2sora_ady and not s.ev.adodge then
		if s.mode ~= "adodge" and s.mode ~= "fall" then
			ply.kh2sora_ady = nil -- cut (a swing, a hit, a landing) before the apex
		elseif s.vel.y <= 0 then
			KH2Sora.Log("%s apex ply=%d dy=%.1f", tag, ply:EntIndex(), math.max(Units.u_to_khcm(z0), Units.u_to_khcm(z1)) - ply.kh2sora_ady)
			ply.kh2sora_ady = nil
		end
	end
end
CV.PushLag = CreateConVar("kh2sora_dbg_pushlag", "0", FCVAR_REPLICATED,
	"P2 fix round 1 A/B: 1 = actor push from lag-compensated positions (server) / drawn positions (client); 0 = current / networked", 0, 1)
local rollWarned = false

local afinHold = setmetatable({}, { __mode = "k" }) -- aircombo2 task 3: ply -> { atk, swing } of the hold being logged
CV.Debug = CreateConVar("kh2sora_debug_move", "0", FCVAR_REPLICATED,
	"1 = log every KH2 physics step of Sora's movement (kh2sora: MOVE ...)", 0, 1)

local STEP = Params.physStep.value -- GFR per Loco step
local GFR_S = Clock.GFR_PER_SECOND
local MASK = MASK_PLAYERSOLID
local FLOOR_NZ = Params.moveFloorNz.value -- GUESS: Source's walkable floor (decisions 0001 / 0003)
local LAND_PROBE = Params.moveLandProbe.value -- u under an air step's end that still counts as the floor
local GROUND_PROBE = Params.moveGroundProbe.value -- u: the floor under a standing player (slope normal / fresh state)
local SNAP_EXTRA = Params.moveSnapExtra.value -- u: ground snap reach = step size + this
local MAX_STEPS = 8 -- per tick (a hitch); the rest of the GFR is dropped
local DRAW_JUMP = 4 -- u: the origin moved this far from where we put it = someone else moved him
-- P2 (kh2sora_feature_actorpush): KH2's actor push-out in u (core/params.lua; EXE)
local PUSH_R = Units.khcm_to_u(Params.pushSoraR.value)
local PUSH_H = Units.khcm_to_u(Params.pushSoraH.value)
local PUSH_PH = Units.khcm_to_u(Params.pushSoraPh.value)
local PUSH_MARGIN = Units.khcm_to_u(Params.pushMargin.value)
local PUSH_W = Params.pushSoraWeight.value
local PUSH_NPC_W = Params.pushNpcWeight.value
local PUSH_FIND = 160 -- u: actors this near are tested (GUESS: past a strider-size hull + Sora's body)
local HUMAN_VOL = 32 * 32 * 72 -- u^3: a player hull; an NPC's push weight grows with its hull volume past this (GUESS)
local pushOn = false -- this Move call's kh2sora_feature_actorpush (hull() reads it; set at the Move hook's start)

-- ---------------------------------------------------------------- collision (decision 0001 mode a, from the spike)
-- an actor Sora can overlap (NPC / NextBot / another player / a boss: core/actor.lua): the separation rule below applies to these only
local Actor = include("kh2sora/core/actor.lua")
local function isActor(ent) return IsValid(ent) and Actor.is(ent) end
-- the overlap kind M.overlap_skips takes: actor / world / physics (a free physics prop: M.prop_kind, from the class and
-- the networked move type, the same on the server and a predicting client) / other
local function overlapKind(ent)
	if isActor(ent) then return "actor" end
	if not IsValid(ent) or ent:IsWorld() then return "world" end
	return M.prop_kind(ent:GetClass(), ent:GetMoveType() == MOVETYPE_VPHYSICS, ent:IsVehicle())
end

-- Phase 3 T10 fix 1 (our notes, GUESS): a hull that STARTS inside an actor ignores that actor, so Sora can
-- move out of an NPC he already overlaps (Source's own player movement has CheckStuck; this mover had none, and an air
-- swing that ended overlapping the citizen it hit left him AllSolid, hanging in the air). Walls / the world still block.
-- Reflect fix (kh2sora_feature_propoverlap, default 1; row 27 extended): the same for a free physics prop the hull
-- starts inside (a blocked thrown crate comes to rest overlapping him: the floor trace found no floor, the walk-off cut
-- the Reflect into a fall). Up to 3 entities are filtered (a prop pile). Every trace user goes through here; the floor
-- traces pass solidProps (floorTrace below: a prop he is sunk into is first tried as his floor).
-- P2 (kh2sora_feature_actorpush): actors never block the mover at all (KH2 solves the map only; actors are pushed apart
-- by actorPush below, before it), the filter a function then (true = the trace hits ent).
local hullFilter = {} -- reused per call (review-reflect M3: no new table on the hottest path)
local function skipActors(ent)
	if ent == hullFilter[1] or isActor(ent) then return false end
	for i = 2, #hullFilter do
		if hullFilter[i] == ent then return false end
	end
	return true
end
local ZERO = Vector(0, 0, 0)
local UP = Vector(0, 0, 1)
local hulls = setmetatable({}, { __mode = "k" }) -- ply -> { time, mins, maxs }: asked once a move (two new Vectors each time)
local function hullOf(ply)
	local h, now = hulls[ply], CurTime()
	if not h or h[1] ~= now then
		h = h or {}
		hulls[ply] = h
		h[1], h[2], h[3] = now, ply:GetHull()
	end
	return h[2], h[3]
end
-- a player on Twilight Town's plain floor (sh_mapask.lua TownPlain): its ground does not stop him
local function skipTown(ent)
	if ent.kh2sora_townground then return false end
	if pushOn then return skipActors(ent) end
	for i = 1, #hullFilter do
		if hullFilter[i] == ent then return false end
	end
	return true
end
local function hull(ply, s, e, solidProps, ray) -- ray: a line down his middle instead of the hull
	local mins, maxs = ZERO, ZERO
	if not ray then mins, maxs = hullOf(ply) end
	local filter = hullFilter
	for i = #filter, 1, -1 do filter[i] = nil end
	filter[1] = ply
	local props = not solidProps and CV.PropOv and CV.PropOv:GetBool() or false
	local out = ply.kh2sora_townplain and skipTown or pushOn and skipActors or filter
	local tr
	for _ = 1, 4 do
		tr = util.TraceHull({ start = s, endpos = e, mins = mins, maxs = maxs, mask = MASK,
			filter = out, collisiongroup = COLLISION_GROUP_PLAYER_MOVEMENT })
		if not (tr.StartSolid and #filter < 4) then break end
		local ent = tr.Entity
		local kind = overlapKind(ent)
		if not M.overlap_skips(kind, props) then break end
		if CV.Debug:GetBool() and SERVER then
			KH2Sora.Log("MOVE overlap ent=%s kind=%s pos=%.1f,%.1f,%.1f: ignored", tostring(ent), kind, s.x, s.y, s.z)
		end
		filter[#filter + 1] = ent
	end
	return tr
end

-- Moves the hull by d (units) with up to 4 clips on the planes it hits. -> end, hit a ceiling, hit a floor
-- ground = a move on the floor, the floor's normal: a slope too steep to stand on is a wall to him, it does not lift him (KH2 pushes the BG sphere out of it and
-- the floor ray puts him back on the floor before it: EXE; before: he climbed it a step, lost the floor, fell, landed ...).
-- The wall's normal lies in the floor's plane: on a ramp beside a bank the move goes on along the line where the two meet, so going down he
-- is pushed out sideways as the bank comes nearer (a level normal left him the way down into the bank: he stopped dead)
local function slide(ply, pos, d, ground)
	local planes = {}
	local hitCeil, hitFloor = false, false
	local left = d
	for _ = 1, 4 do
		if left:LengthSqr() < 1e-10 then break end
		local tr = hull(ply, pos, pos + left)
		if tr.AllSolid then
			-- phase 3 task 10 (diagnostic): the hull starts inside something and cannot move (our notes: stuck in an NPC)
			if CV.Debug:GetBool() and SERVER then
				KH2Sora.Log("MOVE allsolid ent=%s pos=%.1f,%.1f,%.1f", tostring(tr.Entity), pos.x, pos.y, pos.z)
			end
			return pos, hitCeil, hitFloor
		end
		if tr.Fraction > 0 then pos = tr.HitPos end
		if tr.Fraction >= 1 then break end
		left = left * (1 - tr.Fraction)
		local n = tr.HitNormal
		if n.z < -FLOOR_NZ then hitCeil = true end
		if n.z >= FLOOR_NZ then hitFloor = true end
		if ground and n.z > 0 and n.z < FLOOR_NZ then
			n = n - ground * n:Dot(ground)
			n:Normalize()
		end
		left = left - n * left:Dot(n)
		for _, p in ipairs(planes) do
			if left:Dot(p) < 0 then
				local c = p:Cross(n)
				c:Normalize()
				left = c * c:Dot(left)
			end
		end
		planes[#planes + 1] = n
	end
	return pos, hitCeil, hitFloor
end

-- review-reflect I2: a free physics prop the hull starts inside is first tried as the FLOOR: a trace down from a step
-- above (the prop not ignored) that lands on its top puts him on it (Source's CheckStuck-like unstick: a rising
-- physgunned / thruster plate, a settled stack, a crate thrown under his feet). Only when that also starts inside it
-- (he is in its side, e.g. a blocked crate leaning on his front) is it ignored, as an actor, and the floor beneath used.
local function floorTrace(ply, pos, dist)
	local tr = hull(ply, pos, pos - Vector(0, 0, dist), true)
	if tr.StartSolid and CV.PropOv and CV.PropOv:GetBool() and M.overlap_skips(overlapKind(tr.Entity), true) and not isActor(tr.Entity) then
		local top = pos + Vector(0, 0, ply:GetStepSize())
		local t2 = hull(ply, top, pos - Vector(0, 0, dist), true)
		if t2.Hit and not t2.StartSolid and t2.HitNormal.z >= FLOOR_NZ then
			if CV.Debug:GetBool() and SERVER then
				KH2Sora.Log("MOVE unstick ent=%s up=%.1f", tostring(t2.Entity), t2.HitPos.z - pos.z)
			end
			return t2
		end
		tr = hull(ply, pos, pos - Vector(0, 0, dist))
	end
	if tr.Hit and not tr.StartSolid and tr.HitNormal.z >= FLOOR_NZ then return tr end
	-- his hull leans on a steep slope: the floor under his middle holds him (KH2's floor test is one ray there, EXE)
	if tr.Hit and not tr.StartSolid and tr.HitNormal.z > 0 then
		local w = ply:GetHull().x -- (the mins: < 0)
		local mid = hull(ply, pos, pos + Vector(0, 0, w * 2 - dist), false, true)
		local m = mid.HitNormal
		-- on a ramp his middle is above the floor when the hull's edge touches it: that height comes on top of dist
		if mid.Hit and not mid.StartSolid and m.z >= FLOOR_NZ and pos.z - mid.HitPos.z <= dist - w * (math.abs(m.x) + math.abs(m.y)) / m.z then
			return { Hit = true, StartSolid = false, HitPos = tr.HitPos, HitNormal = mid.HitNormal, Entity = mid.Entity, Fraction = tr.Fraction }
		end
	end
	return nil
end
-- final task 4: KH cm from his feet to the floor straight below (his hull; NPCs and players are no floor, props are), nil = none: the
-- void, something steeper than a floor (FLOOR_NZ) or he is inside a prop. KH2 takes that as height 0: no glide. Only while he glides or presses Square in the air: run by the server and the predicting client alike, never networked
function CV.FloorDist(ply, pos)
	local tr = floorTrace(ply, pos, Units.khcm_to_u(Params.glideProbe.value))
	return tr and math.max(0, Units.u_to_khcm(pos.z - tr.HitPos.z)) or nil
end

-- P2 (kh2sora_feature_actorpush): an actor's push body (u): centre, radius, half-height, weight, is a Sora; nil = none.
-- A Sora: P_EX100's (DATA). Another actor has no KH2 body: its hull's box (radius = the narrower half-width, GUESS),
-- weight pushNpcWeight x its volume / a player's (at least 1x, GUESS); 0 (immovable) for a non-Sora player (his own
-- client moves him; the server will not) and an NPC moved by physics (turrets, rollermines). The client reads the
-- last networked origin (what the server has), not the drawn one between snapshots.
local function pushBody(ent)
	if ent:IsPlayer() then
		-- review-pushout M3: a dead, non-solid (observer) or seated player (vehicle driver / passenger) has no body here
		if not ent:Alive() or not ent:IsSolid() or ent:InVehicle() or ent:GetObserverMode() ~= OBS_MODE_NONE then
			return nil
		end
	elseif not ent:IsSolid() and not Actor.boss(ent) or (ent:IsNPC() and ent:Health() <= 0) then -- (a boss: Actor.push knows; D-BOSS-75)
		return nil
	end
	-- The actor's place. Default (kh2sora_dbg_pushlag 0): the client reads its last networked origin, the server the
	-- current one. Fix round 1 (review-pushout I2) A/B, kh2sora_dbg_pushlag 1: the client reads the drawn (interpolated)
	-- place and the server runs actorPush under the player's lag compensation (players and NPCs put back where that
	-- client drew them). Measured mppush3b / 3c: not fewer predicted-client corrections than 0, so 0 stays default.
	local p = (CLIENT and not CV.PushLag:GetBool()) and ent:GetNetworkOrigin() or ent:GetPos()
	if ent:IsPlayer() and KH2Sora.IsSora(ent) then
		return p + Vector(0, 0, PUSH_PH), PUSH_R, PUSH_H, CV.onMark(ent, p) and 0 or PUSH_W, true
	end
	if Actor.boss(ent) then -- his own KH2 body and weight; his place, not where a motion draws him (row 1 is on the object: bone 0x4000)
		local ph, r, h, w = Actor.push(ent)
		if not ph then return nil end
		return Actor.place_now(ent) + Vector(0, 0, Units.khcm_to_u(ph)), Units.khcm_to_u(r), Units.khcm_to_u(h), w, false
	end
	local mn, mx
	if ent:IsPlayer() then mn, mx = ent:GetHull() else mn, mx = ent:OBBMins(), ent:OBBMaxs() end
	local sx, sy, sz = mx.x - mn.x, mx.y - mn.y, mx.z - mn.z
	local w = 0
	local mt = ent:GetMoveType()
	-- MOVETYPE_NONE: movable only while sv_react.lua holds a reacting NPC so (networked "kh2sora_held"; its share goes
	-- onto the reaction's path, KH2Sora.ReactShove); any other still NPC (barnacle, scripted) is immovable, as a KH2
	-- actor with weight 0 / the immovable flags (EXE): Sora takes it all (review-pushout M1)
	if mt == MOVETYPE_NONE and not ent:GetNW2Bool("kh2sora_held", false) then
		mt = -1
	end
	if not ent:IsPlayer() and (mt == MOVETYPE_STEP or mt == MOVETYPE_WALK or mt == MOVETYPE_FLY
		or mt == MOVETYPE_FLYGRAVITY or mt == MOVETYPE_CUSTOM or mt == MOVETYPE_NONE) then
		w = PUSH_NPC_W * math.max(1, sx * sy * sz / HUMAN_VOL)
	end
	return p + (mn + mx) * 0.5, math.min(sx, sy) * 0.5, sz * 0.5, w, false
end

-- P2: an NPC / NextBot moved by its share on the server (KH2 adds it to that actor's move, +0xa48): a hull trace
-- against the world / brushes only, so never into a wall
local function shove1(ent, dx, dy, by)
	if Actor.boss(ent) then return KH2Sora.BossShove and KH2Sora.BossShove(ent, dx, dy, by) and 1 or 0 end -- (sv_boss.lua moves him)
	if KH2Sora.ReactShove and KH2Sora.ReactShove(ent, Vector(dx, dy, 0), by) then return 1 end
	if ent:GetMoveType() == MOVETYPE_NONE then return 0 end -- held still by something else (a barnacle ...): not moved
	local p = ent:GetPos()
	local tr = KH2Sora.MapHull({ start = p, endpos = p + Vector(dx, dy, 0), mins = ent:OBBMins(), maxs = ent:OBBMaxs(),
		mask = MASK_NPCSOLID_BRUSHONLY, filter = ent })
	if not tr.StartSolid and tr.Fraction > 0 then ent:SetPos(tr.HitPos) end
	return tr.Fraction
end
local function shove(ent, dx, dy, by)
	if not CV.Debug:GetBool() then return shove1(ent, dx, dy, by) end
	local a = ent:GetPos()
	local f = shove1(ent, dx, dy, by)
	local b = ent:GetPos()
	-- pushfix: the target before / after Sora's share (its place after the engine's step: "TARGET phys")
	KH2Sora.Log("TARGET shove ent=%d by=%d tc=%d want=%.2f,%.2f from=%.3f,%.3f to=%.3f,%.3f", ent:EntIndex(), by:EntIndex(),
		engine.TickCount(), dx, dy, a.x, a.y, b.x, b.y)
	return f
end

-- P2: KH2's actor push-out for Sora at pos (EXE; the move solve EXE adds it to this step's move,
-- then solves the map): his own share of every overlap with an actor (core/movemath push_pen / push_split). The server
-- also moves an NPC / NextBot by its share; another Sora takes his share in his own mover (predicted there), so no
-- player's state is written from outside. -> gx, gy (u) to add to the step's move
-- shadowPush (below) / the touch record in actorPush
local PUSH_JUMP_SLACK = SP.SLACK -- u (core/shadowpull.lua)
local pushShoves = {} -- reused: the NPC shares of one actorPush call, applied after the lag compensation ends
-- A fighter on his mark of KH2's start scene (sv_boss.lua NW2 kh2sora_introt / _intro; core/bossintro.lua) is moved by nobody until it is over, whoever skipped and
-- walks into him. Both realms read the same values. MARK: how near counts as on it (ours: the first step of who leaves is more)
CV.FAREWELL = include("kh2sora/core/bossending.lua").LEAVE
CV.MARK, CV.marks = 1, setmetatable({}, { __mode = "k" })
CV.Intro = include("kh2sora/core/bossintro.lua")
function CV.told(p) -- -> what he was told of the scene he is in (BossIntro.read), when it began | nil
	local t0 = p:GetNW2Float("kh2sora_introt", 0)
	if t0 <= 0 then return nil end
	local text, m = p:GetNW2String("kh2sora_intro", ""), CV.marks[p]
	if not m or m.text ~= text or m.t0 ~= t0 then m = CV.Intro.read(text, t0); m.text, m.t0 = text, t0; CV.marks[p] = m end
	return m, t0
end
function CV.onMark(p, pos)
	local m, t0 = CV.told(p)
	return m ~= nil and m.at ~= nil and CurTime() < t0 + m.len and (pos.x - m.at[1]) ^ 2 + (pos.y - m.at[2]) ^ 2 < CV.MARK ^ 2
end
-- Can anybody reach him at all? A cheap look before the engine is asked who is round him (mover speed: in a crowd each Sora went through everything
-- within 224 u). Across only (the touch record asks no height): the two bodies' radii, or the two boxes with the slack, at their corner; the places are the
-- ones pushBody uses. A Sora's body is KH2's; anybody else is as wide as his own size at most, his middle where his box has it. A boss: BOSS_R more
-- than any of theirs (core/actor.lua ROWS). true = perhaps. With the lag compensation test on: always.
CV.BOSS_R = Units.khcm_to_u(150)
function CV.pushNear(ply, pos)
	if not KH2Sora.Bodies or CV.PushLag:GetBool() then return true end
	local players, others = KH2Sora.Bodies()
	local x, y, mine = pos.x, pos.y, nil
	for k = 1, 2 do
		local list = k == 1 and players or others
		for i = 1, #list do
			local e = list[i]
			if e ~= ply and IsValid(e) then
				local p = CLIENT and e:GetNetworkOrigin() or e:GetPos()
				local dx, dy = p.x - x, p.y - y
				local d = dx * dx + dy * dy
				local size = e:BoundingRadius()
				mine = mine or ply:BoundingRadius()
				local far = 1.4143 * (mine + math.max(size, CV.BOSS_R) + PUSH_JUMP_SLACK) + (k == 1 and size or e:OBBCenter():Length2D()) + 1
				if d <= far * far then
					if k == 2 or not KH2Sora.IsSora(e) then return true end
					local mn, mx = hullOf(ply)
					far = 1.4143 * ((mx.x - mn.x) * 0.5 + PUSH_R + PUSH_JUMP_SLACK) + 1
					if d <= math.max(far, 2 * PUSH_R + 1) ^ 2 then return true end
				end
			end
		end
	end
	return false
end
CV.NONE = {}
-- Where the bosses of his fight whose push is solved in every frame (Actor.swept, D-BOSS-494) stood at his last step -> { [ent] = place, n = the frames since } | nil. (A step comes after two ticks or three.) Kept by step, whoever is near or not: from
-- afar one comes in a step or two. A client that runs a command again takes what it had then. FAR: a move longer than that in a step is no way (his warp: sv_boss.lua WARP_U, 2 frames)
CV.FAR, CV.OLD = 256, 4 * STEP / Clock.GFR_PER_SECOND
function CV.way(ply)
	if not (ply.GetNW2Entity and IsValid(ply:GetNW2Entity("kh2sora_boss"))) or not KH2Sora.Bodies then ply.kh2soraWays = nil return nil end
	local w, now = ply.kh2soraWays, CurTime()
	if not w then w = { by = {}, last = {}, went = {}, at = -1 }; ply.kh2soraWays = w end
	local cmd = CLIENT and ply:GetCurrentCommand()
	local n = cmd and cmd:CommandNumber() or 0
	if CLIENT and not IsFirstTimePredicted() then return w.by[n] end
	local was, last, went = nil, {}, {}
	local _, others = KH2Sora.Bodies()
	for i = 1, #others do
		local e = others[i]
		if IsValid(e) and Actor.boss(e) and Actor.swept(e) then
			local p, o = Actor.place_now(e), now - w.at <= CV.OLD and w.last[e] or nil
			last[e] = Vector(p.x, p.y, p.z)
			local l = o and (o - p):Length() or 0
			went[e] = l <= CV.FAR and l or nil
			if l > 0 and l <= CV.FAR then was = was or { n = math.max(STEP, math.ceil((now - w.at) * GFR_S - 0.01)) }; was[e] = o end
		end
	end
	w.last, w.went, w.at = last, went, now
	if CLIENT then w.by[n], w.by[n - 128] = was, nil end
	return was
end
-- KH2Sora.PushedAt(ply, ent, at) -> Vector | nil: where Sora is for such a one who is at `at` now and runs: his place of the last step and what he is pushed on since. For his aim, his hits and
-- which way they push (sv_boss.lua posOf). In KH2 both places are of one frame. Here Sora steps every second or third tick and the place he is drawn at trails behind by as much: he was past
-- Sora by it, hit him from the other side and turned round. nil: he does not run (CV.FAST in a step), he does not know him
CV.FAST = Units.khcm_to_u(40)
function KH2Sora.PushedAt(ply, ent, at)
	local w = ply.kh2soraWays
	local o = w and CurTime() - w.at <= CV.OLD and w.last[ent]
	if not o then return nil end
	local way = at - o
	local l = way:Length()
	if l > CV.FAR or math.max(l, w.went[ent] or 0) <= CV.FAST then return nil end
	local ph, r, h, bw = Actor.push(ent)
	local s = ply:GetStepPos()
	if not ph then return nil end
	local px, py = M.push_way(way, at + Vector(0, 0, Units.khcm_to_u(ph)) - s - Vector(0, 0, PUSH_PH), CV.STILL, math.max(1, math.ceil((CurTime() - w.at) * GFR_S - 0.01)),
		PUSH_R + Units.khcm_to_u(r), PUSH_H + Units.khcm_to_u(h), PUSH_MARGIN, (M.push_split(PUSH_W, bw)))
	local fa = M.push_split(PUSH_W, bw)
	return px and s - Vector(px * fa, py * fa, 0) or s
end
CV.STILL = { x = 0, y = 0, z = 0 }
local function actorPush(ply, pos, move)
	local way = CV.way(ply)
	if CV.onMark(ply, pos) then return 0, 0 end
	if not CV.pushNear(ply, pos) then return 0, 0 end
	local _, is = nil, CV.NONE
	if KH2Sora.Bodies then _, _, is = KH2Sora.Bodies() end -- is[ent] == false: nobody
	local c = pos + Vector(0, 0, PUSH_PH)
	local sx, sy = 0, 0
	local near = ents.FindInSphere(c, PUSH_FIND + 64) -- (+64 u: an actor that lag compensation moves back into reach)
	local any = false
	for _, ent in ipairs(near) do
		if ent ~= ply and is[ent] ~= false and isActor(ent) then any = true break end
	end
	if not any then return 0, 0 end
	local lag = SERVER and not ply:IsBot() and CV.PushLag:GetBool()
	local hmn, hmx = ply:GetHull()
	local hw = (hmx.x - hmn.x) * 0.5
	if lag then ply:LagCompensation(true) end
	local nsh = 0
	for _, ent in ipairs(near) do
		if ent ~= ply and is[ent] ~= false and isActor(ent) then
			local ec, er, eh, ew, sora = pushBody(ent)
			if ec then
				local d = ec - c
				local px, py
				local from = way and way[ent]
				if from then px, py = M.push_way(ec - from, d, move, way.n, PUSH_R + er, PUSH_H + eh, PUSH_MARGIN, (M.push_split(PUSH_W, ew)))
				else px, py = M.push_pen(d.x, d.y, d.z, PUSH_R + er, PUSH_H + eh, PUSH_MARGIN) end
				-- (shadowPush: who touched him lately, and where: a KH2 overlap, or the GMod boxes (hull / OBB, 2D) that
				-- the engine's physics shadows solve, within PUSH_JUMP_SLACK: the step that closes the gap comes after this test)
				-- (a boss has no physics body: nothing of the engine's pushes or pulls Sora out of him, sv_boss.lua's own SetPos does)
				if not Actor.boss(ent) and (px or math.abs(d.x) < hw + er + PUSH_JUMP_SLACK and math.abs(d.y) < hw + er + PUSH_JUMP_SLACK) then
					ply.kh2soraPushTouch = ply.kh2soraPushTouch or setmetatable({}, { __mode = "k" })
					ply.kh2soraPushTouch[ent] = { t = CurTime(), x = ec.x, y = ec.y }
					-- pushfix (cause B of the corrections in contact): the same line in both realms, joined by n (the user
					-- command): T = the actor's place this push was solved from; first=0 = the client's re-run of n
					if CV.Debug:GetBool() then
						local cmd = ply:GetCurrentCommand()
						KH2Sora.Log("PUSH%s n=%d first=%d ent=%d T=%.3f,%.3f p=%.3f,%.3f pen=%.2f,%.2f", SERVER and "S" or "C",
							cmd and cmd:CommandNumber() or -1, (SERVER or IsFirstTimePredicted()) and 1 or 0, ent:EntIndex(), ec.x, ec.y,
							pos.x, pos.y, px or 0, py or 0)
					end
				end
				if px then
					local fa, fb, cancel = M.push_split(PUSH_W, ew)
					if cancel then sx, sy = 0, 0 end -- (never with Sora's own weight 100; the ported branch)
					sx, sy = sx - px * fa, sy - py * fa
					if SERVER and fb > 0 and not sora then
						nsh = nsh + 1
						pushShoves[nsh] = { ent, px * fb, py * fb }
					end
					if SERVER and CV.Debug:GetBool() then
						KH2Sora.Log("MOVE push ent=%s pen=%.2f,%.2f self=%.2f other=%.2f w=%.0f mt=%d at=%.1f,%.1f", tostring(ent),
							px, py, fa, fb, ew, ent:GetMoveType(), ec.x, ec.y)
					end
				end
			end
		end
	end
	if lag then ply:LagCompensation(false) end
	for i = 1, nsh do
		local sh = pushShoves[i]
		pushShoves[i] = nil
		if IsValid(sh[1]) then shove(sh[1], sh[2], sh[3], ply) end
	end
	return sx, sy
end

-- P2: an origin jump that is the engine's physics-shadow push out of an actor, not a teleport: measured (Test B, push60
-- "MOVE extern"): the new origin is the shadow's place, 8-18 u from the drawn one, level, with an actor body beside
-- him. A jump longer than SP.MAX, or with height (but see below), or with no actor near is taken as a teleport (as before).
-- Fix round 1 (review-pushout M6): only when an actor's box overlaps his hull at the drawn origin (2D, within
-- PUSH_JUMP_SLACK) and the jump points away from it, no longer than that overlap + PUSH_JUMP_SLACK (the shadow solves
-- boxes, not KH2's ellipsoids).
-- npchead work: with height too, when he is inside an actor's box and the jump goes to its top / bottom, not past it (M.shadow_rise:
-- he came down on its head). Not on a moving platform or a prop
-- (a lift, a physgun, a thruster, a wire: the ground itself lifts him).
local function shadowPush(ply, origin)
	local dp = ply:GetDrawPos()
	local d = origin - dp
	local level = math.abs(d.z) <= 4
	local ground = ply:GetGroundEntity()
	local gm = IsValid(ground) and ground:GetMoveType()
	local rise = math.abs(d.z) > 0.05 and gm ~= MOVETYPE_PUSH and gm ~= MOVETYPE_VPHYSICS
	if not level and not rise then return false end
	local jl = d:Length2D()
	local pmn, pmx = ply:GetHull()
	local list = {}
	for _, ent in ipairs(ents.FindInSphere(dp + Vector(0, 0, PUSH_PH), PUSH_FIND)) do
		if ent ~= ply and isActor(ent) and not Actor.boss(ent) then -- (no physics body, no shadow: actorPush)
			local mn, mx
			if ent:IsPlayer() then mn, mx = ent:GetHull() else mn, mx = ent:OBBMins(), ent:OBBMaxs() end
			local ep = ent:GetPos()
			if rise then
				local ox = (pmx.x - pmn.x + mx.x - mn.x) * 0.5 - math.abs((ep.x + (mn.x + mx.x) * 0.5) - dp.x)
				local oy = (pmx.y - pmn.y + mx.y - mn.y) * 0.5 - math.abs((ep.y + (mn.y + mx.y) * 0.5) - dp.y)
				if M.shadow_rise(d.z, jl, dp.z + pmn.z, dp.z + pmx.z, ep.z + mn.z, ep.z + mx.z, ox, oy, SP.SLACK, SP.MAX) then return true end
			end
			local tc = ply.kh2soraPushTouch and ply.kh2soraPushTouch[ent]
			list[#list + 1] = { x = ep.x + (mn.x + mx.x) * 0.5, y = ep.y + (mn.y + mx.y) * 0.5, px = ep.x, py = ep.y,
				hw = (pmx.x - pmn.x + mx.x - mn.x) * 0.5, hd = (pmx.y - pmn.y + mx.y - mn.y) * 0.5,
				touch = tc and { x = tc.x, y = tc.y, age = CurTime() - tc.t } or nil }
		end
	end
	return SP.away(dp, origin, list)
end

-- pushfix (kh2sora_feature_pushpull 1, server, asked only right after the engine's physics step): in a lunge THROUGH an
-- actor the shadow pulls him back toward it, which shadowPush refuses: the next Move took it as a teleport ("MOVE
-- extern"), so the lunge lost up to 32 u (82 cm) and the player's own client, which cannot see it, was corrected by as
-- much. core/shadowpull.lua SP.pull. The client needs no rule of its own: every pull is put back before the snapshot is
-- built, so it never gets one; an origin it does get off DrawPos is a teleport on both sides.
-- shadowlag work (kh2sora_feature_shadowlag 1): SP.lag's prop(): something the engine moves is at his place (from where he is to where
-- the engine left him): it pushed him. A thing at rest beside his way did not. Debris and dropped weapons do not touch players.
local PROP_V = 10 -- u/s (GUESS)
local function noTouch(g) return g == COLLISION_GROUP_DEBRIS or g == COLLISION_GROUP_DEBRIS_TRIGGER or g == COLLISION_GROUP_WEAPON end
KH2Sora.NoTouch = noTouch -- (what a player passes through is no floor for his skateboard either: sv_board.lua, cl_board.lua)
local function moverNear(ply, d, o)
	local mn, mx = ply:GetHull()
	local s = Vector(SP.SLACK, SP.SLACK, SP.SLACK)
	local lo = Vector(math.min(d.x, o.x), math.min(d.y, o.y), math.min(d.z, o.z)) + mn - s
	local hi = Vector(math.max(d.x, o.x), math.max(d.y, o.y), math.max(d.z, o.z)) + mx + s
	for _, e in ipairs(ents.FindInBox(lo, hi)) do
		local mt = IsValid(e) and e ~= ply and not isActor(e) and e:GetMoveType()
		if (mt == MOVETYPE_VPHYSICS or mt == MOVETYPE_PUSH) and e:IsSolid() and not noTouch(e:GetCollisionGroup()) and e:GetParent() ~= ply then
			if e:GetVelocity():Length() > PROP_V then return true end
			local a, b = e:WorldSpaceAABB()
			if a.x < d.x + mx.x and b.x > d.x + mn.x and a.y < d.y + mx.y and b.y > d.y + mn.y and a.z < d.z + mx.z and b.z > d.z + mn.z + 1 then return true end
		end
	end
	return false
end

-- the skateboard's rail (the rules on it: CV.OnRail)
function CV.Rails(ply) -- he grinds, or is on his way onto it
	local on = KH2Sora.BoardMode and KH2Sora.BoardMode(ply)
	return on == "board_grind" or on == "board_stand"
end
function CV.PlaceSet(ply) -- somebody has set his place since his last command, and it was not putBack below
	local s = ply.kh2soraSetAt
	return s ~= nil and s.new ~= nil and not (s.back and (s.new - s.back):LengthSqr() < 0.0025)
end
function CV.RailBehind(c, d, o) -- his body can be no farther behind than the places he has just come from, and a little
	local far = 0
	for _, p in ipairs(c.pts) do far = math.max(far, (Vector(p.x, p.y, p.z or d.z) - d):Length()) end -- (SP.note: his last five places and more; with late commands ticks go by without one)
	return (o - d):Length() <= far + SP.SLACK
end
local OFF_RAIL = Units.khcm_to_u(need("kh2sora/core/board.lua").RAIL.speed) -- u: farther from the rail's place core/board.lua lets go of him too
function CV.OffRail(ply, origin) -- somebody else has set his place (both sides, a jump taken by the Move hook): the rail has no hold on him any more, else his way onto it would go on from there
	if CV.Rails(ply) and (origin - NV.GetDrawPos(ply)):LengthSqr() > OFF_RAIL * OFF_RAIL then
		local B = NV.GetBoardB(ply)
		NV.SetBoardB(ply, Vector(0, B.y, B.z))
	end
end

-- -> "pull" / "lag" / "rail" (put him back) or false
local function shadowPull(ply, o, d, mine)
	local age = nil
	for ent, tc in pairs(ply.kh2soraPushTouch or {}) do
		if IsValid(ent) then
			local a = CurTime() - tc.t
			if age == nil or a < age then age = a end
		end
	end
	local pre = ply.kh2soraPrePhys
	local g = ply:GetGroundEntity()
	local gm = IsValid(g) and g:GetMoveType()
	local c = { mine = mine, touch = age, pts = ply.kh2soraWay or {}, tc = engine.TickCount(),
		pre = pre and pre.tc == engine.TickCount() and pre.pos or nil,
		pusher = gm == MOVETYPE_PUSH, ground = gm == MOVETYPE_PUSH or gm == MOVETYPE_VPHYSICS and g:GetVelocity():Length() > PROP_V, prop = function() return moverNear(ply, d, o) end }
	-- on the skateboard's rail his body scrapes along the bench's edge and is held there: KH2 sets him on the rail whatever stands round it (core/board.lua), so all that the
	-- engine's step does to him there is undone, however long it lasts. Not a place somebody has given him: that one is his (sv_setpos.lua saw it, near or far: a boss's ring, an admin's
	-- goto), or it is farther than his body can be behind (CV.RailBehind: the map's own teleports)
	local on = CV.Rails(ply)
	if on and CV.PlaceSet(ply) then return false end
	local rail = on and c.pre and (c.pre - d):LengthSqr() <= 0.0025 and CV.RailBehind(c, d, o)
	local kind = rail and "rail" or CV.Pull and CV.Pull:GetBool() and SP.pull(d, o, c) and "pull" or CV.Lag and CV.Lag:GetBool() and SP.lag(d, o, c) and "lag"
	if not kind then return false end
	-- the two bounds on what SP.pull cannot tell from a pull (a Think's SetPos, see kh2sora_prephys below)
	local key = kind == "lag" and "kh2soraLagRun" or "kh2soraPullRun"
	ply[key] = ply[key] or {}
	local why = not rail and not SP.held(ply[key], CurTime(), kind == "lag" and SP.LAG_RUN or nil) and "run" or nil
	if not why then
		-- a door / train / lift now stands where he would go back to: it moved him, not the shadow. (The map itself does not
		-- count: DrawPos lies between two steps, so on stairs it can be inside one. Nor does Twilight Town, whose ground is entities ; its tram does.)
		local tr = hull(ply, d, d, rail) -- (on a rail a prop counts too: CV.OnRail)
		local e = tr.Entity
		if tr.StartSolid and IsValid(e) and not (KH2Sora.IsTownGround and KH2Sora.IsTownGround(e) and not e.kh2sora_towntram) then why = "solid " .. e:GetClass() end
	end
	if why and CV.Debug:GetBool() then
		KH2Sora.Log("MOVE shadow pull taken ply=%d tc=%d d=%.3f why=%s", ply:EntIndex(), engine.TickCount(), (o - d):Length(), why)
	end
	return not why and kind
end
local function pullOn() return CV.Pull ~= nil and CV.Pull:GetBool() or CV.Lag ~= nil and CV.Lag:GetBool() end

-- pushfix: his last places, for shadowPull. draw nil / false = forget them (a teleport was taken, or the feature is off).
-- On KH2Sora, not a local: the Move hook gets no upvalue from it (LuaJIT's limit: CV above).
function KH2Sora.PushWay(ply, draw)
	if not draw or not pullOn() then
		if ply.kh2soraWay then ply.kh2soraWay = nil end
		return
	end
	ply.kh2soraWay = ply.kh2soraWay or {}
	SP.note(ply.kh2soraWay, draw.x, draw.y, draw.z, engine.TickCount())
end

-- Another place for a player, `by` from where he is, in the middle of what he does (server): the ground comes up under him (Twilight Town). The mover's own
-- places go along. A SetPos alone would show as a jump of his origin, and beside an actor shadowPush takes that for the engine's push and puts him back.
function KH2Sora.MoveBy(ply, by)
	ply:SetPos(ply:GetPos() + by)
	if not KH2Sora.IsSora(ply) or ply:GetMode() == 0 then return end
	ply:SetDrawPos(ply:GetDrawPos() + by)
	ply:SetStepPos(ply:GetStepPos() + by)
	ply:SetStepPrev(ply:GetStepPrev() + by)
	KH2Sora.PushWay(ply)
end

local SPLIT_U = 12 -- u: the longest part of a split step (GUESS, ours): below one tread and one riser of Source's stairs (8 / 12 u)
-- one move on the ground with its step-up
local function groundStep(ply, pos, d, step, g) -- g = the floor's normal (slide)
	local p1 = slide(ply, pos, d, g)
	local up = hull(ply, pos, pos + Vector(0, 0, step))
	local p2 = slide(ply, up.HitPos, d, g)
	local dn = hull(ply, p2, p2 - Vector(0, 0, up.HitPos.z - pos.z + step))
	if dn.Hit and not dn.StartSolid and dn.HitNormal.z >= FLOOR_NZ then
		local d1 = (p1 - pos):Length2DSqr()
		local d2 = (dn.HitPos - pos):Length2DSqr()
		if d2 > d1 + 1e-4 then return dn.HitPos end
	end
	return p1
end

-- The skateboard on a rail (core/board.lua): KH2 sets him on it (EXE), whatever stands round it, and a rail lies on its bench or wall. So he goes where there is
-- room for him, not by what lies on the way: to the place itself (higher by as much as a face of the ground is in his feet), on his way onto it also at the rail's height beside that place
-- (over the bench's edge, as up a stair), else as far as he comes: core/board.lua sees that and he falls. Never into something.
CV.LIFT = { 0, 0.5, 1, 2, 4, 6, 8, 10, 12, 15, 18 } -- u (ours): the ground's own roundness, a bench's end that stands up over its seat ; as high as a stair, no higher than that over the place asked for. (Beside a rail that place may be one that RailRoom has lifted already: then up to twice as high over the rail itself)
function CV.RailRoom(ply, at) -- -> the place there is for him there | nil
	for _, up in ipairs(CV.LIFT) do
		local p = at + Vector(0, 0, up)
		if not hull(ply, p, p, true).StartSolid then return p end -- (nor in a prop: one he starts inside does not count for him on foot, and he would go through a wall of them)
	end
end
KH2Sora.BoardRoom = CV.RailRoom -- (sh_board.lua: where he gets onto one)
function KH2Sora.BoardWay(ply, pos, at) -- can he get there: straight, or over an edge as OnRail takes him (up, across, down), as high as CV.LIFT over `at`, which RailRoom may have lifted by as much itself ; else a wall or a prop stands between
	if not hull(ply, pos, at).Hit then return true end
	for _, up in ipairs({ 0, CV.LIFT[#CV.LIFT] }) do
		local z = math.max(pos.z, at.z + up)
		local a, b = Vector(pos.x, pos.y, z), Vector(at.x, at.y, z)
		if not hull(ply, pos, a).Hit and not hull(ply, a, b).Hit and not hull(ply, b, at).Hit then return true end
	end
	return false
end
function CV.OnRail(ply, pos, req)
	local gx, gy, gz = M.to_gmod(req.move)
	local function open(at) -- room for him there, and nothing between (a step onto the rail is wide: he would be on the other side of a thin wall that was put there in his glide)
		local p = CV.RailRoom(ply, at)
		return p and KH2Sora.BoardWay(ply, pos, p) and p or nil
	end
	local rise = Units.khcm_to_u(req.rail)
	local np = open(pos + Vector(gx, gy, gz)) or rise > gz and open(pos + Vector(gx, gy, rise))
		or not hull(ply, pos, pos, true).StartSolid and slide(ply, pos, Vector(gx, gy, gz)) or pos -- (something has come down on him: he stays, and falls)
	return np, { on_ground = false, got_dz = Units.u_to_khcm(np.z - pos.z), req_dz = req.move.y }, nil
end

-- One Loco request -> new position, world result, the floor trace (or nil). pgx, pgy: the actor push (P2, u), added
-- to the move before the map, as KH2 sums it (EXE).
local function apply(ply, pos, req, pgx, pgy)
	if req.rail then return CV.OnRail(ply, pos, req) end
	if req.still then return pos, { on_ground = false, got_dz = 0, req_dz = 0 }, nil end
	local gx, gy, gz = M.to_gmod(req.move)
	gx, gy = gx + (pgx or 0), gy + (pgy or 0)
	if not req.air then
		local under = floorTrace(ply, pos, GROUND_PROBE)
		local g = under and under.HitNormal or UP
		if under then
			local n = g
			gx, gy, gz = M.on_floor(gx, gy, n.x, n.y, n.z)
		else
			gz = 0
		end
		local np = pos
		local step = ply:GetStepSize()
		if req.edge and (gx ~= 0 or gy ~= 0) then
			-- ledge probe (Ref 16.5, EXE): the move lengthened by req.edge along itself; no floor in the snap
			-- reach there = this step's move is cancelled (he stops at the edge) and Loco zeroes the push
			local d = Vector(gx, gy, gz)
			local long = d * (1 + Units.khcm_to_u(req.edge) / d:Length())
			local pe = slide(ply, pos, long, g)
			if not floorTrace(ply, pe, step + SNAP_EXTRA) then
				local stay = floorTrace(ply, pos, step + SNAP_EXTRA)
				np = stay and stay.HitPos or pos
				return np, { on_ground = stay ~= nil, got_dz = Units.u_to_khcm(np.z - pos.z), req_dz = 0, edge_stop = true },
					stay
			end
		end
		local snap
		local parts = req.split and math.ceil(math.sqrt(gx * gx + gy * gy) / SPLIT_U) or 1
		if parts > 1 then -- formroot: a form's long swing step (Valor's A302 34 u): KH2 moves half of it a frame; stairs and slopes
			local p = pos
			local px, py = M.to_gmod(req.move)
			px, py = (px + (pgx or 0)) / parts, (py + (pgy or 0)) / parts
			for _ = 1, parts do
				local fl = floorTrace(ply, p, GROUND_PROBE)
				local ax, ay, az = px, py, 0
				if fl then ax, ay, az = M.on_floor(px, py, fl.HitNormal.x, fl.HitNormal.y, fl.HitNormal.z) end
				p = groundStep(ply, p, Vector(ax, ay, az), step, fl and fl.HitNormal or UP)
				snap = floorTrace(ply, p, step + SNAP_EXTRA)
				if snap then p = snap.HitPos end
			end
			return p, { on_ground = snap ~= nil, got_dz = Units.u_to_khcm(p.z - pos.z), req_dz = 0 }, snap
		end
		if gx ~= 0 or gy ~= 0 then np = groundStep(ply, pos, Vector(gx, gy, gz), step, g) end
		snap = floorTrace(ply, np, step + SNAP_EXTRA)
		if snap then np = snap.HitPos end
		return np, { on_ground = snap ~= nil, got_dz = Units.u_to_khcm(np.z - pos.z), req_dz = 0 }, snap
	end
	local np, _, hitFloor = slide(ply, pos, Vector(gx, gy, gz))
	local fl = floorTrace(ply, np, LAND_PROBE)
	return np, { on_ground = hitFloor or fl ~= nil, got_dz = Units.u_to_khcm(np.z - pos.z), req_dz = req.move.y }, fl
end

-- where he comes on foot from pos to a place beside him, by this mover's own steps (a stair's height up at a time, down an edge as far as `deep` u, along walls): on the ground there | nil: over
-- a deeper edge. sv_board.lua: onto a parked skateboard
local PACE = 8 -- u (ours)
function KH2Sora.WalkTo(ply, pos, to, deep)
	local step = ply:GetStepSize()
	local p = pos
	for _ = 1, math.ceil((to - pos):Length2D() / PACE) + 4 do -- (and a little for a way along a wall)
		local dx, dy = to.x - p.x, to.y - p.y
		local far = math.sqrt(dx * dx + dy * dy)
		if far < 0.05 then break end
		local k = math.min(1, PACE / far)
		dx, dy = dx * k, dy * k
		local fl = floorTrace(ply, p, GROUND_PROBE)
		local g, dz = fl and fl.HitNormal or UP, 0
		if fl then dx, dy, dz = M.on_floor(dx, dy, g.x, g.y, g.z) end
		local snap = floorTrace(ply, groundStep(ply, p, Vector(dx, dy, dz), step, g), math.max(deep, step + SNAP_EXTRA))
		if not snap then return nil end
		local on = (snap.HitPos - p):Length2D() > 0.05
		p = snap.HitPos
		if not on then break end
	end
	return p
end

-- A boss's ring is a wall to his fighters (KH2's room has walls there): KH2 solves the map after the bodies' push (EXE), so
-- the step ends on the edge, in both realms. A move, no jump: a wall or prop inside the ring still stops him. On CV: the Move hook's
-- upvalue limit.
do
	local Ring = include("kh2sora/core/ring.lua")
	function CV.RingStop(ply, from, pos, world, floor)
		local ring = KH2Sora.BossRing and KH2Sora.BossRing(ply)
		if not ring then return pos, floor end
		local x, y = Ring.hold(Ring.wear(ring), from, pos) -- (wear: a room that is not round has its edge on the boss, the server's for everybody)
		if not x then return pos, floor end
		local d = Vector(x - pos.x, y - pos.y, 0)
		if not world.on_ground then return (slide(ply, pos, d)), floor end
		local step = ply:GetStepSize()
		local np = groundStep(ply, pos, d, step, floor and floor.HitNormal or UP)
		local fl = floorTrace(ply, np, step + SNAP_EXTRA)
		if fl then return fl.HitPos, fl end
		return np, floor
	end
end

-- Trinity Limit's warp (core/trinity.lua Trinity.warp): how far his hull comes from pos toward `to` in one step: walls, props, the edge of a boss's ring. Straight; where the ground between
-- is not level also over it, a step's height or his own up, across and down again (ours: KH2's fields are flat, GMod's are not) ; the nearest of the three to `to`
do
	local Ring = include("kh2sora/core/ring.lua")
	local function go(ply, a, b)
		local tr = hull(ply, a, b)
		return tr.StartSolid and a or tr.HitPos
	end
	function CV.TrinClear(ply, pos, to)
		local ring = KH2Sora.BossRing and KH2Sora.BossRing(ply)
		if ring then
			local x, y = Ring.hold(Ring.wear(ring), pos, to)
			if x then to = Vector(x, y, to.z) end
		end
		local best = go(ply, pos, to)
		local mins, maxs = hullOf(ply)
		for _, up in ipairs({ ply:GetStepSize(), maxs.z - mins.z }) do
			if (best - to):LengthSqr() < 1 then break end
			local a = go(ply, pos, pos + Vector(0, 0, up))
			local p = go(ply, go(ply, a, Vector(to.x, to.y, math.max(to.z, a.z))), to)
			if (p - to):LengthSqr() < (best - to):LengthSqr() then best = p end
		end
		return best
	end
	function CV.TrinWarp(ply, pos)
		CV.warped = SERVER
		return pos
	end
	-- (server) the engine's own body of him goes along at once: it would come after him through everything between
	function CV.TrinShadow(ply, draw)
		CV.warped = nil
		KH2Sora.PushWay(ply)
		local po = ply:GetPhysicsObject()
		if IsValid(po) then po:SetPos(draw, true) end
	end
	function CV.InTrinity(ply) return KH2Sora.TrinityOf ~= nil and KH2Sora.TrinityOf(ply) ~= nil end
end

-- The pull of his boss's attack (core/pull.lua, Sephiroth's fire pillars), added to a step as KH2 adds it (EXE), in both realms: his NetworkVars say since when (known before it
-- begins) and where, BossGen.PULL the rest. Not for one who is held (he has no step), nor for who only watches (no boss of his) -> u of this step
do
	local Pull, BossGen = include("kh2sora/core/pull.lua"), include("kh2sora/core/bossgen.lua")
	function CV.PullStep(ply, pos)
		local b = KH2Sora.BossOf and KH2Sora.BossOf(ply)
		local t0 = b and b.GetPullT0 and b:GetPullT0() or 0
		local v = t0 > 0 and BossGen.PULL[b:GetBossName()]
		if not v or not Pull.on(t0, CurTime(), v.len / 60) then return 0, 0 end
		local c = b:GetPullPos()
		local k, p = M.from_gmod(c.x, c.y, c.z), M.from_gmod(pos.x, pos.y, pos.z)
		local dx, dz = Pull.step({ x = k.x, z = k.z, speed = v.speed, near = v.near, rate = v.rate, reach = v.reach }, p.x, p.z, Params.pushSoraWeight.value, STEP)
		local gx, gy = M.to_gmod({ x = dx, y = 0, z = dz })
		return gx, gy
	end
end

-- ---------------------------------------------------------------- state <-> NetworkVars
-- "GetKS_<name>" / "SetKS_<name>" built once (KH2Sora.MOVE_VARS comes from sh_player_class.lua)
local ksNames = nil
local function names()
	if not ksNames then
		ksNames = {}
		for i, fd in ipairs(KH2Sora.MOVE_VARS) do ksNames[i] = { fd[1], "GetKS_" .. fd[1], "SetKS_" .. fd[1] } end
	end
	return ksNames
end

-- all of them straight from the engine and back (core/netvars.lua); false = a test without the engine's GetDT / SetDT
CV.readVars, CV.writeVars = need("kh2sora/core/netvars.lua").move_access(FindMetaTable and FindMetaTable("Entity"))
CV.flatIn, CV.flatOut = {}, {}
local function load(ply)
	local f = CV.flatIn -- (one table for all: Pack.unpack copies out of it)
	f.mode, f.gfr, f.yaw = NV.GetMode(ply), NV.GetModeGFR(ply), M.cam_yaw(NV.GetYaw(ply))
	local v = NV.GetVel(ply)
	f.vx, f.vy, f.vz = v.x, v.y, v.z
	if CV.readVars then CV.readVars(ply, f)
	else for _, n in ipairs(names()) do f[n[1]] = ply[n[2]](ply) end end
	return Pack.unpack(f)
end

-- drive task 7: Loco.drive_state of the networked state (sv_drive.lua's request check), nil with no state (Mode 0)
function KH2Sora.DriveState(ply)
	if not KH2Sora.IsSora(ply) or not ply.GetKS_y or ply:GetMode() == 0 then return nil end
	return Loco.drive_state(load(ply))
end

-- is he in the air by KH2's own word (sv_boss.lua: Burst Frontier and Overtaker are not for him then)? false with no state (Mode 0: the engine moves him)
function KH2Sora.InAir(ply)
	if not KH2Sora.IsSora(ply) or not ply.GetKS_y or ply:GetMode() == 0 then return false end
	return Loco.in_air(load(ply)) and true or false
end

KH2Sora.ItemState = Loco.item_state -- items task 3 (sh_items.lua's gate)
-- the same of the networked state (a menu pick and the Items row, every frame: cl_items.lua) -> grounded, busy. Only the fields that
-- Loco.item_state reads, in one kept table: no garbage (tests/test_sh_move_itemstate.lua holds it against the whole state)
local itemView = {}
function KH2Sora.ItemStateOf(ply)
	local v = itemView
	v.mode, v.gfr, v.form = Pack.mode_name(ply:GetMode()) or "idle", ply:GetModeGFR(), ply:GetKS_form()
	v.takeoff, v.roll_air, v.cmd_lock = ply:GetKS_takeoff(), ply:GetKS_roll_air(), ply:GetKS_cmd_lock()
	return Loco.item_state(v)
end
KH2Sora.ItemMode = Pack.mode_id("item") -- items task 4 (sv_items.lua: is he still in A110?)

local function save(ply, s, world, latch, clockv, rlatch, cl, bst)
	local f = Pack.pack(s, CV.flatOut)
	f.bmode, f.btimer, f.bgrace = bst.mode, math.floor(bst.timer), math.floor(bst.grace)
	f.w_on_ground, f.w_got, f.w_req, f.jump_latch = world.on_ground and true or false, world.got_dz, world.req_dz,
		latch and true or false
	f.roll_latch = rlatch and true or false
	f.atk_latch, f.lock_latch = cl.atk and true or false, cl.lock and true or false
	f.sw_latch = PressHold.pack(cl.sw or 0, cl.mem or 0)
	f.atk_f = cl.atk and (cl.atk_f or 0) or 0
	f.cast_latch = (cl.cast or 0) + (cl.castMem or 0)
	f.rc_latch = cl.rc and true or false
	NV.SetMode(ply, f.mode)
	NV.SetModeGFR(ply, f.gfr)
	NV.SetYaw(ply, M.gmod_yaw(s.yaw))
	NV.SetVel(ply, Vector(f.vx, f.vy, f.vz))
	NV.SetClockFrac(ply, clockv)
	if CV.writeVars then CV.writeVars(ply, f)
	else for _, n in ipairs(names()) do ply[n[3]](ply, f[n[1]]) end end
end

-- A tick without a step changes nothing of the state: only what the rest of the hook asks of it is read, and only what such a tick does change is written:
-- the clock, the presses, the battle stance and a block that is dropped. (unpack and pack of the rest give the same bits: tests/lib/move_same.lua.) The yaw goes through both of
-- its conversions as before.
CV.NOABIL = { set = {}, limits = {}, forms = {} }
function CV.standStill(ply)
	local v = NV.GetVel(ply)
	return { yaw = M.cam_yaw(NV.GetYaw(ply)), vel = { x = v.x, y = v.y, z = v.z }, block_done = NV.GetKS_block_done(ply) }
end
function CV.saveStill(ply, s, latch, clockv, rlatch, cl, bst)
	NV.SetYaw(ply, M.gmod_yaw(s.yaw))
	NV.SetClockFrac(ply, clockv)
	NV.SetKS_bmode(ply, bst.mode) NV.SetKS_btimer(ply, math.floor(bst.timer)) NV.SetKS_bgrace(ply, math.floor(bst.grace))
	NV.SetKS_jump_latch(ply, latch and true or false) NV.SetKS_roll_latch(ply, rlatch and true or false)
	NV.SetKS_atk_latch(ply, cl.atk and true or false) NV.SetKS_lock_latch(ply, cl.lock and true or false)
	NV.SetKS_sw_latch(ply, PressHold.pack(cl.sw or 0, cl.mem or 0))
	NV.SetKS_atk_f(ply, cl.atk and (cl.atk_f or 0) or 0)
	NV.SetKS_cast_latch(ply, (cl.cast or 0) + (cl.castMem or 0))
	NV.SetKS_rc_latch(ply, cl.rc and true or false)
	NV.SetKS_block_done(ply, s.block_done)
end

-- Weapons task 4: the yaw Sora's body is drawn at (GMod degrees): the gun facing with a gun out, else Loco's facing.
-- s7 (kh2sora_feature_drawsmooth 1): the facing drawn between the yaw before the last Loco step (YawPrev) and Yaw by the
-- origin's fraction (ClockFrac / physStep), as the drawn origin (header "Drawn origin"): it turned in 2-GFR jumps (30
-- deg per step at turnSpeed, up to 56 deg in A304's spin) while the body slid smoothly.
function KH2Sora.DrawYaw(ply)
	if ply.GetKS_gun_face and ply:GetMode() ~= 0 and KH2Sora.WeaponKind(ply) == "gun" then
		return M.gmod_yaw(ply:GetKS_gun_face())
	end
	return KH2Sora.FaceYaw(ply) or ply:GetYaw()
end

-- Loco's own facing alone, whatever he holds (GMod degrees; between two steps as above): what KH2's field camera turns behind (cl_camera.lua).
-- nil = his mover does not have him (Garry's Mod's movement does: water, ladders)
function KH2Sora.FaceYaw(ply)
	if not ply.GetMode or ply:GetMode() == 0 then return nil end
	if CV.Smooth and CV.Smooth:GetBool() and ply.GetYawPrev then
		return DS.step_yaw(ply:GetYawPrev(), ply:GetYaw(), ply:GetClockFrac(), STEP)
	end
	return ply:GetYaw()
end

-- s7: the horizontal distance (KH cm) from Sora's feet to the nearest live ENEMY candidate (KH2's battle mode counts
-- team-2 objects by their position on the ground plane, EXE); nil = none. Enemy (project decision) =
-- BStance.is_enemy: a hostile NPC / NextBot (KH2Sora.IsHostile), a duel / pvp player; neutral / friendly never.
local function nearestEnemy(ply, cands, pos)
	local best = nil
	for _, c in ipairs(cands or {}) do
		local e = c.ent
		if c.alive ~= false and IsValid(e) and not Actor.boss(e) and BStance.is_enemy(c.kind, KH2Sora.IsHostile(ply, e)) then
			local d = Units.u_to_khcm((e:GetPos() - pos):Length2D())
			if best == nil or d < best then best = d end
		end
	end
	-- the boss of his fight, also while nobody may lock on to him (KH2 counts the team, not the lock-on part)
	local function near(e)
		local d = Units.u_to_khcm((Actor.place_now(e) - pos):Length2D())
		if best == nil or d < best then best = d end
	end
	local b = KH2Sora.BossOf and KH2Sora.BossOf(ply)
	if b then near(b) return best end
	-- a Heartless or a Nobody by the same rule (one flat on the floor cannot be locked on to, and is an enemy near); not for who is in a boss's fight
	for _, e in ipairs(KH2Sora.Bodies and select(2, KH2Sora.Bodies()) or {}) do
		if e.kh2sora_mob and IsValid(e) and not KH2Sora.IsDead(e) and not (KH2Sora.TownWorld and KH2Sora.TownApart(ply, e)) then near(e) end
	end
	return best
end

-- Player feedback s10: the stance's and the battle music's own distances (core/bstance.lua). near = nearestEnemy of the candidates,
-- who reach past KH2's 1200 cm only a little: a longer distance looks for enemies itself. At KH2's distance nothing of this runs.
local KH2_RANGE = BStance.range_cm(nil)
local FAR_PAD = 300 -- KH cm: the sphere is round, the rule is the distance on the ground plane (GUESS, as sh_target's margin)
local function enemyWithin(ply, pos, near, range)
	if range <= KH2_RANGE or near and near < range then return near end
	local rows = {}
	local far = Units.khcm_to_u(range + FAR_PAD)
	for _, e in ipairs(KH2Sora.MayTarget and KH2Sora.MayTarget(ply, pos, far) or ents.FindInSphere(pos, far)) do
		rows[#rows + 1] = KH2Sora.TargetRow(ply, e)
	end
	return nearestEnemy(ply, rows, pos)
end

-- The music's fight for a player with another distance than KH2's, server only: the server sees every enemy, his client not those
-- behind the walls. NW2Int kh2sora_music_fight: -1 = as KS_bmode, else 0 | 1 (cl_music.lua). His setting comes as user info.
local MUSIC_NW = "kh2sora_music_fight"
local function musicStep(ply, pos, near, mode, timer, grace, bst, due)
	local t = CurTime()
	if t >= (ply.kh2sora_mrange_t or 0) or not ply.kh2sora_mrange then
		ply.kh2sora_mrange, ply.kh2sora_mrange_t = BStance.range_cm(ply:GetInfo("kh2sora_music_range")), t + 0.5
	end
	local range, st, pub = ply.kh2sora_mrange, ply.kh2sora_mstance, -1
	local kh2 = range == KH2_RANGE
	if not bst then
		st = nil
	elseif st or not kh2 then
		if due < 1 then return end
		near = enemyWithin(ply, pos, near, range)
		st = BStance.own(st, mode, timer, grace, bst, BStance.want(true, near, range), due, kh2)
		pub = st and st.mode or -1
	end
	ply.kh2sora_mstance = st
	if pub == (ply.kh2sora_mfight or -1) then return end
	ply.kh2sora_mfight = pub
	ply:SetNW2Int(MUSIC_NW, pub)
	KH2Sora.Log("STANCE music ply=%d %s range=%.0fcm enemy=%s", ply:EntIndex(), pub == 1 and "battle" or pub == 0 and "field" or "kh2",
		range, near and string.format("%.0fcm", near) or "none")
end

-- KH2's battle mode for `due` GFR -> { mode, timer = KS_btimer's number, grace } (save)
local function battleStep(ply, pos, cands, due)
	local mode, grace = NV.GetKS_bmode(ply), NV.GetKS_bgrace(ply)
	if not (CV.Battle and CV.Battle:GetBool()) then
		if SERVER then musicStep(ply, pos, nil, 0, 0, 0, nil, due) end
		return { mode = BStance.FIELD, timer = 0, grace = grace }
	end
	local timer, look = BStance.unpack(NV.GetKS_btimer(ply))
	local bst = { mode = mode, timer = timer, grace = grace }
	local near = nearestEnemy(ply, cands or KH2Sora.TargetCands(ply, pos), pos)
	if BStance.advance(bst, BStance.want(true, near), due) and SERVER then
		KH2Sora.Log("STANCE %s enemy=%s", bst.mode == BStance.BATTLE and "battle" or "field",
			near and string.format("%.0fcm", near) or "none")
	end
	if SERVER then musicStep(ply, pos, near, mode, timer, grace, bst, due) end
	local range = BStance.range_cm(CV.Stance and CV.Stance:GetInt())
	if look or range ~= KH2_RANGE then
		if due >= 1 then
			local was = look and look.mode or mode
			local e = enemyWithin(ply, pos, near, range)
			look = BStance.own(look, mode, timer, grace, bst, BStance.want(true, e, range), due, range == KH2_RANGE)
			local is = look and look.mode or bst.mode
			if SERVER and is ~= was then
				KH2Sora.Log("STANCE pose ply=%d %s range=%.0fcm enemy=%s", ply:EntIndex(), is == BStance.BATTLE and "battle" or "field",
					range, e and string.format("%.0fcm", e) or "none")
			end
		end
		bst.timer = BStance.pack(bst, look)
	end
	return bst
end
-- the stance he is drawn in (0 | 1); KS_bmode itself stays KH2's 1200 cm for the Drive rules
function KH2Sora.StanceMode(ply) return BStance.look(ply:GetKS_bmode(), ply:GetKS_btimer()) end

-- The engine moves him (and the Loco state starts fresh when we take over again).
local EM = need("kh2sora/sh_engmove.lua")
local EM_FREE = need("kh2sora/core/engmove.lua").FREE
local engineMoves = EM.moves
KH2Sora.EngineMoves = engineMoves -- cl_input.lua: leave the engine's own forward / side alone then
KH2Sora.EngineWay = EM.way
function EM.now(ply, mv) -- .. for this command: may a ladder take him (his mode; never as a boss's fight ends)
	return EM.step(ply, mv, (EM_FREE[Pack.mode_name(NV.GetMode(ply)) or "idle"] or false) and KH2Sora.BossScene(ply) == nil)
end

function CV.Riding(ply) return KH2Sora.BoardRides ~= nil and KH2Sora.BoardRides(NV.GetMode(ply)) end -- the skateboard (sh_board.lua)

local ATK_MODE = { attack = true, airattack = true, cast = true, limit = true, airlimit = true, trinity = true } -- cast: magic task 7; limit task 9
-- a range 28 turn window (EXE; a cast's range 22 is not one) ran in the last step's GFR (Target.auto's `window`: it refills the auto target's hold)
local function turnWindowRan(s)
	if not ATK_MODE[s.mode] or not s.atk or s.gfr < 1 then return false end
	-- formroot: a form with its own motions reads its own windows (else base Sora's, as before: our notes)
	local form = Loco.own_form(s.form or 0, CV.FormRootOn()) and s.form or nil
	for f = math.max(0, s.gfr - STEP), s.gfr - 1 do
		-- (Limit Form reads its own with formroot 0 too: limit task 9)
		if Combo.motion_info(s.atk, f, form or s.form == Loco.Limit.FORM and s.form or nil, form ~= nil).turn_deg then return true end
	end
	return false
end

local function entOf(byId, id)
	local e = id and byId[id]
	return IsValid(e) and e or NULL
end

local function evList(ev)
	local t = {}
	for k in pairs(ev) do t[#t + 1] = k end
	if #t == 0 then return "" end
	table.sort(t)
	return " ev=" .. table.concat(t, ",")
end

-- this command's lock / switch press -> lock, sw, memory. Read with the lock off too: a press made then must not count when it comes on
local function lockInput(ply, mv, lockOn)
	local _, mem = PressHold.unpack(NV.GetKS_sw_latch(ply))
	local lock, sw
	lock, sw, mem = PressHold.read(mv, mem)
	if not lockOn then return false, 0, mem end
	if SERVER and (lock or sw ~= 0) and CV.Debug:GetBool() then
		local cmd = ply:GetCurrentCommand()
		KH2Sora.Log("LOCK press ply=%d n=%d lock=%d sw=%d", ply:EntIndex(), cmd and cmd:CommandNumber() or 0, lock and 1 or 0, sw)
	end
	return lock, sw, mem
end

-- plan 4 Task 7: held in a boss's capture motion (sv_boss.lua NW2Int "kh2sora_cap" > 0; core/bosscmd.lua header). KH2 puts
-- the player into the boss's motion (the capture bit, EXE): his own control stops. Ours: no Loco step and no
-- press reaches him (attack, magic, items, Drive, jump, roll, Guard, lock presses dropped), he stays where he is (no gravity:
-- KH2 places the held player itself, GUESS), and the state starts fresh when he is let go (Mode 0, as after the engine moved
-- him: idle). The boss's reaction commands still reach the server (their own net message, cl_bosshud.lua). Predicted: the
-- client reads the same NW2 value. sh_anim.lua draws the capture motion. Log (server, kh2sora_debug_move 1): "MOVE held slot=<n>"
-- once per hold.
-- Fix round 1 (I1): a Drive form is kept. The form he had when the hold began (ply.kh2sora_held_form) goes into the fresh
-- state made when he is let go, and that fresh state does not call KH2Sora.DriveFresh (which would drop the form and its
-- gauge). KS_form is not touched while held (no step saves), so cl_parts.lua draws the form body. The form's timer is
-- sv_drive.lua's Tick hook, so it keeps running while held (GUESS: not traced in KH2). Everything else starts fresh (latches,
-- combo, air state): the same as after the engine moved him. The name is KH2Sora.BossHeld: KH2Sora.HeldSlot is sh_keyblade.lua's.
-- D-BOSS-673: while a script has taken the controls (func_obj_control_off) KH2 takes no new target: EXE asks for them (EXE) before it goes on to EXE.
-- What he has already stays. Only for the four new bosses (Actor.swept)
local function noNewAim(ply)
	if not (ply.GetNW2Bool and ply:GetNW2Bool("kh2sora_nocontrol", false)) then return false end
	local b = KH2Sora.BossOf and KH2Sora.BossOf(ply)
	return IsValid(b) and Actor.swept(b)
end
CV.NoNewAim = noNewAim -- (the step below has no room for another local)
local function heldSlot(ply) return ply:GetNW2Int("kh2sora_cap", 0) end
KH2Sora.BossHeld = heldSlot
-- D-BOSS-547: KH2 goes on with the auto target and the lock while the script holds him: EXE asks for his controls, not for the capture.
-- Only in the fights of the four new bosses (Actor.swept); the older ones' stand still in a hold, as they were made
local function heldAim(ply, mv)
	local b = KH2Sora.BossOf and KH2Sora.BossOf(ply)
	if not (IsValid(b) and Actor.swept(b) and CV.Lockon and CV.Lockon:GetBool() and KH2Sora.HasKeyblade(ply)) then return false end
	local press, sw, mem = lockInput(ply, mv, true)
	ply:SetKS_sw_latch(PressHold.pack(0, mem))
	local pos, was = mv:GetOrigin(), ply:GetLockTarget()
	local cands, byId = KH2Sora.TargetCands(ply, pos, was)
	local sora, form = KH2Sora.TargetSora(pos), ply:GetKS_form()
	local ae, hold = ply:GetAutoTarget(), ply:GetAutoHold()
	local due = (ply.kh2sora_held_gfr or 0) + engine.TickInterval() * 60 -- (the hold's netvar counts whole frames)
	local whole = math.floor(due)
	ply.kh2sora_held_gfr = due - whole
	local autoId
	autoId, hold = Target.auto(cands, sora, M.cam_yaw(ply:GetYaw()), IsValid(ae) and ae:EntIndex() or nil, hold, false, whole,
		Loco.own_param(form, "autoRange", CV.FormRootOn()), nil, Loco.own_param(form, "autoDown", CV.FormRootOn()))
	if noNewAim(ply) and not (IsValid(ae) and autoId == ae:EntIndex()) then autoId, hold = nil, 0 end
	ply:SetAutoTarget(entOf(byId, autoId)); ply:SetAutoHold(hold)
	local far, gone = BStance.lock_cm(CV.Stance and CV.Stance:GetInt())
	local id = IsValid(was) and was:EntIndex() or nil
	if id and not Target.keep({ id = id }, cands, sora, gone) then
		if SERVER then KH2Sora.Log("LOCK off reason=lost held") end
		id = KH2Sora.LockNext and KH2Sora.LockNext(ply, was, cands, sora, far) or nil
	end
	if press then
		local had = id
		id = Target.lock_toggle({ id = id }, cands, autoId, sora, far)
		if SERVER and (had or id) then KH2Sora.Log("LOCK %s held", id and "on" or "off reason=toggle") end
	end
	if sw ~= 0 and id then id = Target.switch(cands, id, sw, sora, far) or id end
	ply:SetLockTarget(entOf(byId, id))
	return true
end
local function heldMove(ply, mv) -- true = held: this tick's move is done
	local slot = heldSlot(ply)
	local down = KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(ply) > 0 -- D-BOSS-80: beaten by a boss (EXE: on the spot, no step)
	if slot <= 0 and not down then return false end
	if SERVER and slot > 0 and not (KH2Sora.BossHolding and KH2Sora.BossHolding(ply)) then -- fix M1: no live fight holds him (sv_boss.lua)
		if KH2Sora.BossUnhold then KH2Sora.BossUnhold(ply, "nofight") else ply:SetNW2Int("kh2sora_cap", 0) end
		if not down then return false end
	end
	if ply:GetMode() ~= 0 then
		ply.kh2sora_held_form = not down and ply:GetKS_form() or nil -- I1: the fresh state after the hold keeps it
		ply:SetMode(0)
		-- no step runs while he is held, so frames of invulnerability from before it (a roll, the Guard) would stand still and refuse the
		-- blow that ends it; KH2's have run out by then
		ply:SetKS_iframes(0); ply:SetKS_guard_inv(0)
		if SERVER and CV.Debug:GetBool() then KH2Sora.Log("MOVE held slot=%d", slot) end
	end
	ply:SetHitDone(ply:GetHitSeq()) -- a push queued while held is dropped (a hit with a hurt motion has let him go before: sv_hurt.lua)
	ply:SetKS_block_done(ply:GetBlockSeq())
	if KH2Sora.ItemDrop then KH2Sora.ItemDrop(ply) end
	if ply.GetKS_cast_latch and ply:GetKS_cast_latch() ~= 0 then ply:SetKS_cast_latch(0) end
	-- the boss is attached to him now: KH2 drops the lock in that frame (EXE) and nothing gives it back: he
	-- presses again. Here, not at the first step after the hold: by then the boss may be free already, and the lock lived on or not by chance
	-- (a lock on somebody else has nothing to do with it and stays)
	local lt, at = ply:GetLockTarget(), ply:GetAutoTarget()
	-- (one who holds him from afar can still be locked: Axel in Burst Frontier, FOOTAGE)
	-- nor one he cannot be locked on to any more: Xaldin takes off while his command's Jump holds this one (the same test: flag 5; D-BOSS-582)
	if IsValid(lt) and lt.kh2sora_boss and (Actor.attached(lt) or not Actor.lockable(lt)) then
		if SERVER then KH2Sora.Log("LOCK off reason=held") end
		ply:SetLockTarget(NULL)
	end
	if IsValid(at) and at.kh2sora_boss and (Actor.attached(at) or not Actor.lockable(at)) then ply:SetAutoTarget(NULL); ply:SetAutoHold(0) end
	if (slot <= 0 or down or not heldAim(ply, mv)) and ply:GetKS_sw_latch() ~= 0 then ply:SetKS_sw_latch(0) end
	mv:SetVelocity(Vector(0, 0, 0))
	return true
end
if SERVER then
	-- a GMod weapon out (kh2sora_feature_weapons) fires from the command's own buttons, outside the Move step: dropped while
	-- held; E too, or he would climb into a vehicle. Server only: the client's command menu reads IN_ATTACK in CreateMove (cl_input.lua), the server decides the shot
	hook.Add("StartCommand", "kh2sora_held", function(ply, cmd)
		if heldSlot(ply) > 0 and KH2Sora.IsSora(ply) then
			cmd:SetButtons(bit.band(cmd:GetButtons(), bit.bnot(bit.bor(IN_ATTACK, IN_ATTACK2, IN_BULLRUSH, IN_RELOAD, IN_USE))))
		end
	end)
end

-- D-BOSS-71: he has beaten a boss (sv_boss.lua NW2Float "kh2sora_finish" = the scene's start, the fighters still in only). KH2 slows its whole
-- world; ours: his own steps run on the scene's time (core/bossfinish.lua: stand, go, a tenth), so his swing, his fall and his blade's hits do,
-- on every screen. He has no control (KH2's event takes it, EXE): stick, buttons, spells, items and Drive are dropped, also what was
-- pressed just before. Over by the time alone at the full white. Predicted: both realms read the same value.
local BossFinish = include("kh2sora/core/bossfinish.lua")
assert(BossFinish, "kh2sora: core/bossfinish.lua did not load")
-- D-BOSS-604: after it the beaten boss's farewell (core/bossending.lua): he is in it as in this scene, but time goes as ever: its end and true
function KH2Sora.BossScene(ply) -- -> GFR since its start[, true: the farewell] | nil
	if not ply.GetNW2Float then return nil end
	local g = BossFinish.held(ply:GetNW2Float("kh2sora_finish", 0), CurTime())
	if g then return g end
	local m, t0 = CV.told(ply)
	if m and m.kind == CV.FAREWELL and CurTime() < t0 + m.len + 3 then return BossFinish.END, true end -- (3 s: the server ends it, core/bossending.lua HOLD)
	return nil
end
function KH2Sora.BossSceneTick(ply, t) -- -> GFR of his time that the tick at time t runs | nil: his time is everybody's
	if not ply.GetNW2Float then return nil end
	return BossFinish.tick(ply:GetNW2Float("kh2sora_finish", 0), t, engine.TickInterval())
end
function CV.sceneStep(ply, g, dt) -- his latches emptied; dt = real seconds -> the scene's
	for _, k in ipairs({ "atk", "lock", "jump", "roll", "rc" }) do
		local n = "KS_" .. k .. "_latch"
		if ply["Get" .. n] and ply["Get" .. n](ply) then ply["Set" .. n](ply, false) end
	end
	if ply:GetKS_sw_latch() ~= 0 then ply:SetKS_sw_latch(0) end
	if ply.GetKS_cast_latch and ply:GetKS_cast_latch() ~= 0 then ply:SetKS_cast_latch(0) end
	if KH2Sora.ItemDrop then KH2Sora.ItemDrop(ply) end
	ply:SetHitDone(ply:GetHitSeq())
	return (BossFinish.game(g + dt * 60) - BossFinish.game(g)) / 60
end
local sceneKeys = setmetatable({}, { __mode = "k" }) -- player -> BossFinish.keys' table, while he needs one
hook.Add("StartCommand", "kh2sora_bossscene", function(ply, cmd)
	local on = KH2Sora.BossScene(ply) ~= nil and KH2Sora.IsSora(ply)
	local mem = sceneKeys[ply]
	if not on and not mem then return end
	if not mem then mem = {}; sceneKeys[ply] = mem end
	cmd:SetButtons(BossFinish.keys(mem, cmd:CommandNumber(), cmd:GetButtons(), on))
	if on then
		mem.off = nil
		cmd:ClearMovement(); cmd:SetImpulse(0)
	elseif (mem.down or 0) == 0 then
		mem.off = mem.off or CurTime() + 3 -- (long after any command that could run again)
		if CurTime() > mem.off then sceneKeys[ply] = nil end
	else mem.off = nil end
end)

hook.Add("Move", "kh2sora_move", function(ply, mv)
	if not KH2Sora.IsSora(ply) or not ply.GetKS_y then return end
	if KH2Sora.DownT0 and KH2Sora.DownT0(ply) > 0 and ply:Alive() and heldMove(ply, mv) then return true end -- D-BOSS-80: in water, on a ladder, in noclip too
	if heldSlot(ply) > 0 and ply:Alive() and heldMove(ply, mv) then return true end -- held by a boss: the same (Data Axel plan Task 7b)
	if EM.now(ply, mv) then
		if NV.GetMode(ply) ~= 0 then NV.SetMode(ply, 0) end
		NV.SetHitDone(ply, NV.GetHitSeq(ply)) -- a hit queued while the engine moves him is dropped, not kept for later
		NV.SetKS_block_done(ply, NV.GetBlockSeq(ply)) -- a block too (guard task 3)
		if KH2Sora.ItemDrop then KH2Sora.ItemDrop(ply) end -- an item press too (items task 3)
		-- guard final fix I1: the Loco does not step here, so the 80 invulnerable frames would freeze; the state he gets
		-- back is fresh (guard_inv 0) anyway: end them now (never longer than KH2's 80)
		if NV.GetKS_guard_inv(ply) ~= 0 then NV.SetKS_guard_inv(ply, 0) end
		if NV.GetKS_iframes(ply) ~= 0 then NV.SetKS_iframes(ply, 0) end -- a roll's or a reaction's too: nothing counts them down here (as heldMove)
		if NV.GetKS_sw_latch(ply) ~= 0 then NV.SetKS_sw_latch(ply, 0) end -- no press is read here: the next one is a new one
		if ply.GetKS_cast_latch and NV.GetKS_cast_latch(ply) ~= 0 then NV.SetKS_cast_latch(ply, 0) end -- a spell / an item too
		if IsValid(NV.GetLockTarget(ply)) or IsValid(NV.GetAutoTarget(ply)) then -- no lock in noclip / vehicles / water
			if SERVER and IsValid(NV.GetLockTarget(ply)) then
				KH2Sora.Log("LOCK off reason=%s", ply:Alive() and "engine" or "dead") -- phase 3 task 12
			end
			NV.SetLockTarget(ply, NULL)
			NV.SetAutoTarget(ply, NULL)
			NV.SetAutoHold(ply, 0)
		end
		return
	end
	local tickS, scene, farewell = engine.TickInterval(), KH2Sora.BossScene(ply)
	if scene then local s = CV.sceneStep(ply, scene, tickS); if not farewell then tickS = s end end -- D-BOSS-71
	local origin = mv:GetOrigin()
	pushOn = CV.Push and CV.Push:GetBool() or false

	-- 1. frame clock
	local rest, frac = M.clock_split(NV.GetClockFrac(ply))
	local clock = { frac = frac }
	local n
	-- C4 (kh2sora_feature_chaintime): the frame a press on this tick's command is read on, counted from the last step: the
	-- command's time is the tick's start (its input was sampled before the tick runs; GUESS-light), rest + frac GFR after
	-- the last step, rounded up to the next frame (KH2 reads the pad on every frame); frame 1 at the earliest (the step
	-- itself has run). Measured on g3 (s7 combofix): the tick's END instead put the chain about 1 frame late.
	local kq = CV.Chain and CV.Chain:GetBool() or false
	local pressF = M.press_frame(rest, frac)
	local due = Clock.advance(clock, tickS) -- GFR this tick
	n, rest = M.take_steps(rest, due, STEP)
	if n > MAX_STEPS then n = MAX_STEPS end

	-- 2. input
	local sx, sy = M.decode_stick(mv:GetForwardSpeed(), mv:GetSideSpeed())
	local down = mv:KeyDown(IN_JUMP)
	-- Dodge Roll press (cl_input.lua puts the roll key / Square into IN_SPEED); only while kh2sora_feature_roll is 1
	local steps = n > 0 -- (a tick between two steps, 55 % of them, only counts time, keeps the presses and draws him on his way: what only a step reads is not asked)
	local rollOn = CV.Roll and CV.Roll:GetBool()
	-- guard task 3: the same press is the Guard with the stick at rest (Loco decides), while kh2sora_feature_guard is 1
	local guardOn = CV.Guard and CV.Guard:GetBool() or false
	-- aerial recovery plan task 2: the jump press in a blow is the Aerial Recovery with the feature AND the ability on
	local abil = steps and CV.abil(ply) or CV.NOABIL -- (kept while nothing it is made of changes: sh_abil.lua AbilKept)
	local abilSet = abil.set -- aircombo1 task 1: read once per Move call
	local aerialOn = (CV.Aerial and CV.Aerial:GetBool() and Abil.has(abilSet, "aerialrecovery")) and true or false
	-- aircombo1 task 2: the combo limits from the same set; nil with the feature off (Combo uses the Params rows)
	local aircOn = (CV.AirCombo and CV.AirCombo:GetBool()) and true or false
	local afinOn = (CV.AirFinish and CV.AirFinish:GetBool()) and true or false -- aircombo2 task 1: kh2sora_feature_airfinish
	local abilA = (CV.AbilA and CV.AbilA:GetBool()) and true or false -- abilities_a task 1: kh2sora_feature_abilities_a
	local abilB = KH2Sora.AbilBOn() -- abilities_b task 2
	local abilC = KH2Sora.AbilCOn() -- abilities_c task 1
	local limits = (aircOn or afinOn or abilA or abilB or abilC) and abil.limits or nil
	local qrunOn = CV.QRunOn() -- wisdom task 8
	local glideOn = CV.GlideOn() -- final task 4
	local qrunBase = steps and qrunOn and KH2Sora.GrowthOn(ply, "quickrun") -- HUD H4: off on his ability screen (base Sora only; Square still rolls / guards)
	local riding = CV.Riding(ply) -- the skateboard: the presses are its own
	local rollPress = (rollOn or guardOn or qrunOn or glideOn or abilC or riding) and mv:KeyPressed(IN_SPEED)
	local rollLevel = steps and rollOn and Roll.clamp_level(KH2Sora.RollLevel(ply)) or 0 -- HUD H4: 0 when he switched it off
	-- Attack / lock (phase 3 task 8): Keyblade out + the feature on (spec 7)
	local keyblade = KH2Sora.HasKeyblade(ply)
	-- weapons task 8: a combo melee weapon (crowbar, stunstick, fists, melee SWEP with damage) swings the KH2 combo too;
	-- its press rides in IN_BULLRUSH (sh_weapons.lua's StartCommand remap, G3), the Keyblade's in IN_ATTACK
	local melee = not keyblade and KH2Sora.ComboWeapon(ply)
	local atkKey = melee and IN_BULLRUSH or IN_ATTACK
	local atkOn = (keyblade or melee) and CV.Combat and CV.Combat:GetBool() or false
	if atkOn and not KH2Sora.CombatData then
		if not combatWarned then
			combatWarned = true
			KH2Sora.Log("combat: no combo data (gen/combat.lua missing): no attacks")
		end
		atkOn = false
	end
	-- release task 1 review (I2): in a form whose tables are not the server's this client predicts no swing (the server's
	-- one shows, as with no combo data); the base set would predict another swing than the form's
	if atkOn then
		local form = ply.GetKS_form and NV.GetKS_form(ply) or 0
		if CLIENT and form ~= 0 and not Forms.can_predict(form, KH2Sora.FormData, GL:main_mode()) then atkOn = false end
	end
	-- weapons task 10 (W7): any weapon locks with kh2sora_feature_weapons 1 (KH2Sora.LockWeapon)
	local lockOn = (keyblade or KH2Sora.LockWeapon(ply)) and CV.Lockon and CV.Lockon:GetBool() or false
	if riding then atkOn, lockOn = false, false end
	local atkPress = atkOn and mv:KeyPressed(atkKey)
	if SERVER and CV.Debug:GetBool() and mv:KeyPressed(atkKey) then
		KH2Sora.Log("ATTACK press on=%d keyblade=%d data=%d%s", atkOn and 1 or 0, keyblade and 1 or 0,
			KH2Sora.CombatData and 1 or 0, melee and " melee=1" or "")
	end
	local lockPress, swPress, lockMem = lockInput(ply, mv, lockOn)
	if rollPress and rollOn and KH2Sora.RollRootMissing and not rollWarned then
		rollWarned = true
		KH2Sora.Log("roll: no root motion table (gen/rootmotion.lua missing)")
	end

	-- 3. state (Mode 0 = none: a fresh state, on the floor or about to walk off into a fall)
	local s, world, latch, still
	local rlatch
	local cl = { atk = false, lock = false, sw = 0, mem = lockMem, cast = 0, atk_f = nil, castMem = nil, rc = nil, fresh = nil } -- (nil: room for them, so the table need not grow)
	-- the attack / lock / switch / spell latches
	local pos, prev
	local jumped = NV.GetMode(ply) ~= 0 and (origin - NV.GetDrawPos(ply)):LengthSqr() > DRAW_JUMP * DRAW_JUMP
	if jumped and pushOn and shadowPush(ply, origin) then
		-- P2: the engine's physics shadow pushed him out of an actor's (Test B: the shadow's place = the new origin):
		-- the push-out rule (actorPush) owns that while it applies, so the jump is not taken
		if SERVER and CV.Debug:GetBool() then
			local dp = NV.GetDrawPos(ply)
			KH2Sora.Log("MOVE extern ignored d=%.1f draw=%.1f,%.1f,%.1f origin=%.1f,%.1f,%.1f", (origin - dp):Length(), dp.x,
				dp.y, dp.z, origin.x, origin.y, origin.z)
		end
		jumped = false
	end
	if NV.GetMode(ply) == 0 or jumped then
		if SERVER and CV.Debug:GetBool() and NV.GetMode(ply) ~= 0 then
			-- P2 (Test B): who moved him outside this mover; the physics shadow's place too
			local po = ply:GetPhysicsObject()
			local dp = NV.GetDrawPos(ply)
			KH2Sora.Log("MOVE extern d=%.1f draw=%.1f,%.1f,%.1f origin=%.1f,%.1f,%.1f phys=%s gnd=%s",
				(origin - dp):Length(), dp.x, dp.y, dp.z, origin.x, origin.y, origin.z,
				IsValid(po) and tostring(po:GetPos()) or "-", tostring(ply:GetGroundEntity()))
		end
		if jumped then
			CV.OffRail(ply, origin)
			if KH2Sora.TrinityMoved then KH2Sora.TrinityMoved(ply, (origin - NV.GetDrawPos(ply)):Length()) end
		end
		pos, prev = origin, origin
		KH2Sora.PushWay(ply) -- pushfix: a teleport: his way starts here
	else
		pos, prev = NV.GetStepPos(ply), NV.GetStepPrev(ply)
	end
	if NV.GetMode(ply) == 0 then
		s = Loco.new(M.cam_yaw(NV.GetYaw(ply)))
		world = { on_ground = EM.lift ~= nil or floorTrace(ply, pos, GROUND_PROBE) ~= nil, got_dz = 0, req_dz = 0 } -- (out of the water: as if on the ground)
		latch = mv:KeyPressed(IN_JUMP)
		rlatch = false
		cl.fresh = true
		s.block_done = NV.GetBlockSeq(ply) -- a fresh state takes no block queued before it (guard task 3)
		local keep = ply.kh2sora_held_form -- plan 4 Task 7 fix I1: let go by a boss's capture, the form goes on
		ply.kh2sora_held_form = nil
		if EM.left then keep = NV.GetKS_form(ply) end -- out of deep water, off a ladder: the same (no step has saved since; from the networked value, so a command run again finds it too)
		-- fix N1: only while the form is still his: the server's gauge (sv_drive.lua) has it, the client's KS_form shows it
		if keep and keep ~= 0 and (SERVER and not (ply.kh2sora_drive and ply.kh2sora_drive.form == keep)
			or CLIENT and NV.GetKS_form(ply) ~= keep) then keep = nil end
		if keep and keep ~= 0 then
			s.form = keep
		-- drive task 7: nor a Drive / Revert queued before it (sv_drive.lua ends the old state's form, refunds an untaken one)
		elseif SERVER and KH2Sora.DriveFresh then KH2Sora.DriveFresh(ply) end
		s.drive_done = NV.GetDriveSeq(ply)
		if KH2Sora.BoardDrop then KH2Sora.BoardDrop(ply) end
	else
		if steps then
			s = load(ply)
			world = { on_ground = NV.GetKS_w_on_ground(ply), got_dz = NV.GetKS_w_got(ply), req_dz = NV.GetKS_w_req(ply) }
		else s, still = CV.standStill(ply), true end
		latch = NV.GetKS_jump_latch(ply) or mv:KeyPressed(IN_JUMP)
		rlatch = NV.GetKS_roll_latch(ply)
		cl.atk, cl.lock, cl.sw = NV.GetKS_atk_latch(ply), NV.GetKS_lock_latch(ply), (PressHold.unpack(NV.GetKS_sw_latch(ply)))
		cl.atk_f = NV.GetKS_atk_f(ply)
		cl.cast = math.floor(NV.GetKS_cast_latch(ply) + 0.5) % 16
		cl.rc = NV.GetKS_rc_latch(ply)
	end
	rlatch = rlatch or rollPress or false
	if atkOn and atkPress and not cl.atk then cl.atk_f = kq and pressF or 0 end
	cl.atk = atkOn and (cl.atk or atkPress) or riding and (cl.atk or mv:KeyPressed(IN_ATTACK) or mv:KeyPressed(IN_BULLRUSH)) or false
	if not kq then cl.atk_f = 0 -- feature 0: no press frame (the same netvars on the wire as before; review-D4 Minor 10)
	elseif (cl.atk_f or 0) < 1 then cl.atk_f = 2 end -- a latch from before the feature / an old save: the step's frame
	cl.lock = lockOn and (cl.lock or lockPress) or false
	if not lockOn then cl.sw = 0 elseif swPress ~= 0 then cl.sw = swPress end

	-- Targets (phase 3 task 8): candidates once per tick; the auto target / lock per step below
	local tgtOn = atkOn or lockOn
	-- fx plan task 6: the wall rebound, kh2sora_feature_fx 1, the Keyblade out, KH2's attack data and the blade data loaded
	local wallOn = atkOn and keyblade and CV.Fx ~= nil and CV.Fx:GetBool() and wallData() ~= nil or false
	if not wallOn and not wallMissLogged and atkOn and keyblade and CV.Fx ~= nil and CV.Fx:GetBool() then
		-- final review M6: once per realm, so a client that never predicts the rebound shows why
		wallMissLogged = true
		KH2Sora.Log("WALL off: no blade data (%s) realm=%s", wallBlade and "server has none" or "gen/blade.lua missing",
			SERVER and "server" or "client")
	end
	-- the auto target as before (the Keyblade, or a weapon whose attack is the KH2 combo); a gun / plain weapon's lock
	-- takes the nearest candidate (Target.lock_toggle without an auto target) and sets no auto mark (task 10)
	local autoOn = tgtOn and (keyblade or atkOn)
	local cands, byId = nil, nil
	local autoId, hold, lockId = nil, 0, nil
	local lockEnt = NV.GetLockTarget(ply)
	if tgtOn then
		cands, byId = KH2Sora.TargetCands(ply, pos, lockOn and lockEnt or nil)
		local ae = NV.GetAutoTarget(ply)
		autoId = IsValid(ae) and ae:EntIndex() or nil
		hold = NV.GetAutoHold(ply)
		lockId = (lockOn and IsValid(lockEnt)) and lockEnt:EntIndex() or nil
	end
	if SERVER and IsValid(lockEnt) and not lockOn then
		KH2Sora.Log("LOCK off reason=%s", (CV.Lockon and CV.Lockon:GetBool()) and "weapon" or "feature")
	end
	local connected = NV.GetKS_connected(ply)

	-- s7: KH2's battle mode (core/bstance.lua), one BStance.step per GFR of this tick; feature off = the field
	local bst = battleStep(ply, pos, cands, due)

	-- Hit queue (sv_hurt.lua / kh2sora_dbg_hit write HitSeq): applied once, by the first Loco step of a tick that has one
	-- (input.hit: after the step's collide, so the state has the last move's height; a tick with no step keeps it
	-- queued), so the client's prediction and the server agree. Only while kh2sora_feature_hurt is 1; otherwise the
	-- queued hit is dropped.
	local hit = nil
	if NV.GetHitSeq(ply) ~= NV.GetHitDone(ply) and (n > 0 or not (CV.Hurt and CV.Hurt:GetBool())) then
		NV.SetHitDone(ply, NV.GetHitSeq(ply))
		if CV.Hurt and CV.Hurt:GetBool() then
			local d = NV.GetHitDir(ply)
			local kd = M.from_gmod(d.x, d.y, 0) -- the axis swap lives in movemath; scaled to a unit vector below
			local kl = math.sqrt(kd.x * kd.x + kd.z * kd.z)
			if kl > 0 then kd.x, kd.z = kd.x / kl, kd.z / kl else kd.x, kd.z = -math.sin(s.yaw), -math.cos(s.yaw) end
			hit = { react = NV.GetHitReact(ply), ks1 = NV.GetHitKs1(ply), ks2 = NV.GetHitKs2(ply),
				dir = { x = kd.x, z = kd.z },
				low = false } -- GMod has no hit height: the low flinches (A201 / A203) never play (D-T5-1)
		end
	end
	-- Block queue (guard task 3; the server's damage hook, guard task 4, writes BlockDir and bumps BlockSeq): like the hit
	-- queue, but the seq taken lives in the Loco state (KS_block_done, Loco.step takes a seq once), so a replayed
	-- prediction cannot play the Reflect twice. Given to the tick's first step; a tick with no step keeps it queued.
	-- kh2sora_feature_guard 0: dropped.
	local block = nil
	local bseq = NV.GetBlockSeq(ply)
	if bseq ~= s.block_done then
		if not guardOn then
			s.block_done = bseq
		elseif n > 0 then
			local d = NV.GetBlockDir(ply)
			local kd = M.from_gmod(d.x, d.y, 0) -- KH ground plane (x, KH z); Loco makes it a unit vector
			block = { seq = bseq, dir = { x = kd.x, y = kd.z } }
		end
	end

	-- drive task 7: Drive Forms input (header "Drive Forms"); feature 0 = none of it (Loco's main path)
	local driveOn = CV.Drive ~= nil and CV.Drive:GetBool() or false
	local driveIn = nil
	local tram = KH2Sora.TownTram ~= nil and next(KH2Sora.TownTram.ents) ~= nil -- D-TOWN-22: its reaction commands (sh_towntram.lua)
	cl.rc = (driveOn or tram or riding or s.trin ~= nil or CV.InTrinity(ply)) and (cl.rc or mv:KeyPressed(IN_GRENADE1) or mv:KeyPressed(IN_GRENADE2)) or false -- limit task 9
	local hjumpOff = steps and driveOn and not KH2Sora.GrowthOn(ply, "highjump") -- HUD H4
	if steps and driveOn then
		driveIn = { lvs = {}, q = { seq = NV.GetDriveSeq(ply), form = NV.GetDriveReq(ply) }, limits = abil.forms }
		if scene or not formOn(driveIn.q.form) then driveIn.q.off = true end -- switched off since the request: refused, refunded
		for id, cv in pairs(CV.FormLv) do
			driveIn.lvs[id] = cv and cv:GetInt() or 1
		end
	end

	-- master task 7: base Sora's Aerial Dodge reads Master's level with kh2sora_feature_drive 0 too
	local adodgeBase = CV.ADodge ~= nil and CV.ADodge:GetBool() or false
	local adodgeOn = steps and adodgeBase and KH2Sora.GrowthOn(ply, "aerialdodge") -- HUD H4: off on his ability screen (base Sora only)
	local adodgeLv = nil
	if steps and adodgeBase and not driveIn then
		adodgeLv = {}
		for id, cv in pairs(CV.FormLv) do adodgeLv[id] = cv and cv:GetInt() or 1 end
	end
	-- magic task 7; itemIn = the item slot let through, for the first step (items task 3; kh2sora_feature_items 0: nil)
	local magicIn, noFin, itemIn = magicInput(ply, cl, atkOn and keyblade and not cl.fresh, mv:GetImpulseCommand(), abilSet, s, n, mv)

	local camYaw = M.cam_yaw(mv:GetMoveAngles().y)
	local gunAim = steps and KH2Sora.WeaponKind(ply) == "gun" -- weapons task 4: aim_yaw per step below
	local floor
	local yawPrev = nil -- s7: Loco's yaw before the last step (YawPrev)
	for i = 1, n do
		local input = { stick = Stick.read(sx, sy), jump_down = down or latch, jump_pressed = latch, cam_yaw = camYaw,
			roll_pressed = rlatch, roll_level = rollLevel, hit = hit, guard_on = guardOn, block = block, kh2clock = kq,
			aerialrec = aerialOn, aircombo = aircOn, limits = limits, airfinish = afinOn, abil_a = abilA,
			abil_b = abilB, abil_c = abilC,
			-- (room for what may follow: a table that grows key by key costs more than the step itself)
			drive_on = nil, form_lv = nil, drive = nil, form_limits = nil, qrun_on = nil, roll_down = nil, glide_on = nil, formroot = nil, hjump_off = nil, nofinish = nil,
			adodge_on = nil, magic = nil, cast_slot = nil, item = nil, aim_yaw = nil, guard_aim = nil, combo_ctx = nil, connected = nil, attack_pressed = nil, attack_sub = nil,
			ledge = nil, react_pressed = nil, form_roll_level = nil, lift = latch and EM.lift and Units.u_to_khcm(EM.lift) or nil }
		if driveIn and formOn(s.form or 0) and formOn(s.drive_to or 0) then -- master task 7: else Loco's revert "off"
			input.drive_on, input.form_lv, input.drive, input.form_limits = true, driveIn.lvs, driveIn.q, driveIn.limits
			input.qrun_on, input.roll_down = (s.form or 0) == 0 and qrunBase or (s.form or 0) ~= 0 and qrunOn, mv:KeyDown(IN_SPEED) -- wisdom task 8: Quick Run lasts while Square is held
			input.glide_on = glideOn
			input.formroot = CV.FormRootOn()
			input.hjump_off = hjumpOff
		end
		input.nofinish = noFin -- magic 2 task 6
		-- master task 7: the Aerial Dodge switch (Loco header): the form's own in a form, else base Sora's; nil = none (main)
		local dform = input.drive_on and (s.form or 0) or 0
		if dform ~= 0 and driveIn.q.seq ~= (s.drive_done or 0) and driveIn.q.form == 0 then dform = 0 end -- reverts this step
		if dform ~= 0 then
			if Forms.DEFS[dform].growthAbility == "aerialdodge" then input.adodge_on = true end
		elseif adodgeBase then
			input.adodge_on = adodgeOn
			input.form_lv = input.form_lv or adodgeLv
		end
		if s.trin then cl.brk, cl.rc = cl.rc, false end -- Trinity's "Break": Triangle is nobody else's meanwhile
		if KH2Sora.BoardInput then KH2Sora.BoardInput(ply, input, s, cl, world, pos, prev) end
		if tram and cl.rc and not Loco.Limit.MODES[s.mode] then input.leap = KH2Sora.TownTramLeap(ply, pos) end
		if driveIn then CV.limitInput(input, s, cl, rollOn) else cl.rc = false end
		if magicIn then
			input.magic = magicIn
			input.cast_slot = cl.cast ~= 0 and cl.cast or nil
			cl.cast = 0
		end
		latch = false
		rlatch = false
		input.item, itemIn = itemIn, nil
		if gunAim then input.aim_yaw = camYaw end
		if tgtOn then
			local sora = KH2Sora.TargetSora(pos)
			if autoOn then
				local had = autoId
				autoId, hold = Target.auto(cands, sora, s.yaw, autoId, hold, turnWindowRan(s), STEP,
					driveOn and Loco.own_param(s.form or 0, "autoRange", CV.FormRootOn()) or nil, -- master task 7: the form's plyr row
					driveOn and Loco.own_param(s.form or 0, "autoTime", CV.FormRootOn()) or nil, -- wisdom task 5
					driveOn and Loco.own_param(s.form or 0, "autoDown", CV.FormRootOn()) or nil) -- formroot
				if autoId ~= had and CV.NoNewAim(ply) then autoId, hold = nil, 0 end
			else
				autoId, hold = nil, 0
			end
			if lockOn then
				local far, gone = BStance.lock_cm(CV.Stance and CV.Stance:GetInt())
				-- keep first: a stale id would make lock_toggle release instead of lock (Task 7)
				if lockId ~= nil and not Target.keep({ id = lockId }, cands, sora, gone) then
					if SERVER then
						local surf = -1 -- the surface distance at the release (KH cm); -1 = the target is gone
						for i = 1, #cands do
							if cands[i].id == lockId then surf = Target.surface(cands[i], sora) end
						end
						KH2Sora.Log("LOCK off reason=lost surface=%.0fcm", surf)
					end
					lockId = KH2Sora.LockNext and KH2Sora.LockNext(ply, ply:GetLockTarget(), cands, sora, far)
					if SERVER and lockId then KH2Sora.Log("LOCK next ent=%s", tostring(entOf(byId, lockId))) end
				end
				if cl.lock then
					local was = lockId
					local st = { id = lockId }
					lockId = Target.lock_toggle(st, cands, autoId, sora, far)
					if SERVER then
						if lockId then
							KH2Sora.Log("LOCK on ent=%s", tostring(entOf(byId, lockId)))
						elseif was then
							KH2Sora.Log("LOCK off reason=toggle")
						end
					end
				end
				if cl.sw ~= 0 and lockId ~= nil then
					local nid = Target.switch(cands, lockId, cl.sw, sora, far)
					if nid then
						lockId = nid
						if SERVER then KH2Sora.Log("LOCK switch ent=%s", tostring(entOf(byId, nid))) end
					end
				end
				cl.lock, cl.sw = false, 0
			end
			if guardOn and input.roll_pressed and CV.GuardFace and CV.GuardFace:GetBool() then -- fbguard: a Guard faces the lock, else the auto target (KH2: +0xDC8)
				local id = lockId or autoId
				for i = 1, #cands do
					if id ~= nil and cands[i].id == id and cands[i].alive then input.guard_aim = KH2Sora.TargetAim(cands[i], sora) end
				end
			end
			if gunAim and lockId ~= nil then -- locked: aim at the lock target (G2)
				local le = entOf(byId, lockId)
				if IsValid(le) then
					local d = le:GetPos() - pos
					local k = M.from_gmod(d.x, d.y, 0)
					if k.x * k.x + k.z * k.z > 1e-6 then input.aim_yaw = math.atan2(k.x, k.z) end
				end
			end
			if atkOn then
				local ctx = Target.combo_ctx(cands, sora, s.yaw, lockId)
				local aimId = lockId or autoId
				local ac = nil
				for i = 1, #cands do if cands[i].id == aimId then ac = cands[i] end end
				if ac == nil and (s.form or 0) == 0 and (s.mode == "blow" or s.mode == "airattack" and (s.atk == "a321" or s.atk == "a342")) then ac = Target.near(cands, sora) end -- (ours: Attack.carry)
				ctx.aim = ac and KH2Sora.TargetAim(ac, sora) or nil
				ctx.edge_ahead = (cl.atk and world.on_ground) and KH2Sora.EdgeAhead(ply, pos, s.yaw) or false
				input.combo_ctx = ctx
				input.connected = connected
				connected = false
				-- (press_frame is at most 2 today, so a press is always read at i = 1; the > 2 i branch and the carry below
				-- keep a later frame correct should it ever be larger: review-D4 Minor 6)
				if kq and cl.atk and cl.atk_f > 2 * i then
					input.attack_pressed = false -- C4: made after this step's frame: kept for a later step
				else
					input.attack_pressed = cl.atk
					input.attack_sub = (kq and cl.atk and cl.atk_f == 2 * i - 1) and 1 or nil
					cl.atk = false
				end
			end
		end
		local before = (SERVER and atkOn) and { atk = s.atk, swing = s.swing, gfr = s.gfr, mseq = s.mseq } or nil
		local wb4 = wallOn and { atk = s.atk, swing = s.swing, gfr = s.gfr } or nil
		yawPrev = s.yaw
		if glideOn then -- final task 4: the floor below, for the Glide only
			world.floor_dist = (s.mode == "glide" or s.mode == "hover" or (input.roll_pressed and not world.on_ground))
				and CV.FloorDist(ply, pos) or nil
		end
		-- anti: in a form's ground swing that has him off the floor: is one within KH2's 24 cm (Loco high_up)
		world.floor_high = nil
		if (s.mode == "attack" and ((s.form or 0) ~= 0 or s.atk == "a316") or s.mode == "drive") and not world.on_ground then -- (drive: D-DF-4)
			world.floor_high = floorTrace(ply, pos, Units.khcm_to_u(Params.kh2SnapDown.value)) == nil
		end
		local gdist = glideOn and world.floor_dist or nil
		local formWas = s.form or 0
		input.ledge = CV.Ledge ~= nil and CV.Ledge:GetBool()
		world.ledge = input.ledge and KH2Sora.LedgeAt(ply, pos, s) or nil -- ledge grab (sh_ledge.lua)
		if KH2Sora.GestureInput then KH2Sora.GestureInput(ply, input, s, cl) end
		if s.trin or cl.trin then KH2Sora.TrinityInput(ply, input, s, cl, mv, pos, cands, lockId, autoId, atkOn and keyblade, CV.TrinClear) end -- (sh_trinity.lua)
		local req = Loco.step(s, input, world)
		if input.trinity then
			KH2Sora.TrinityAfter(ply, s)
			if req.warp then pos = CV.TrinWarp(ply, req.warp.pos) end
		end
		if input.gesture then KH2Sora.GestureAfter(ply, s) end
		if s.board then KH2Sora.BoardAfter(ply, s, pos) end
		if s.ev.nomotion then logNoMotion(s.ev.nomotion, formWas) end
		-- drive task 7 (the server's line: sv_drive.lua). Task 11: once per Drive seq, on the FIRST prediction that has the
		-- start, first=1|0 = IsFirstTimePredicted(). The request reaches the client as a NetworkVar after it already predicted
		-- the cmd the server took it on, so that cmd's start is seen in a RE-prediction (first=0); same cmd = predicted.
		if s.ev.drive_start and CLIENT and ply.kh2sora_pred_dseq ~= (s.drive_done or 0) then
			ply.kh2sora_pred_dseq = s.drive_done or 0
			local cmd = ply:GetCurrentCommand()
			KH2Sora.Log("DRIVE pred start form=%s seq=%d cmd=%d first=%d", tostring(Forms.name(s.ev.drive_start)),
				s.drive_done or 0, cmd and cmd:CommandNumber() or -1, IsFirstTimePredicted() and 1 or 0)
		end
		if CLIENT and s.ev.limit_start then CV.limitPredLog(ply, s) end
		if SERVER and KH2Sora.DriveStep then -- drive task 7: the gauge follows the step (R3); off: nothing to follow
			local cmd = ply:GetCurrentCommand()
			KH2Sora.DriveStep(ply, s, cmd and cmd:CommandNumber() or -1)
		end
		if SERVER and KH2Sora.ItemStep then KH2Sora.ItemStep(ply, s) end -- items task 4 (sv_items.lua)
		if hit and SERVER and CV.Debug:GetBool() then
			KH2Sora.Log("HIT react=%d class=%d result=%s", hit.react, Hurt.class(hit.react), tostring(s.hit_result))
		end
		hit = nil
		block = nil
		if aircOn and s.ev.swing_start and CV.Debug:GetBool() then -- aircombo1 task 2
			local cmd = ply:GetCurrentCommand()
			local cn = cmd and cmd:CommandNumber() or -1
			if SERVER then
				local air = s.mode == "airattack"
				-- task 11: in a form the step used the form's limits (R6, input.form_limits): log those
				local lim = (driveOn and (s.form or 0) ~= 0 and driveIn.limits and driveIn.limits[s.form]) or limits
				KH2Sora.Log("ACOMBO swing=%s d74=%d d75=%d air=%d max=%d fin=%d cm=%d cmd=%d", tostring(s.atk), s.d74 or 0,
					s.d75 or 0, air and 1 or 0, air and lim.comboAir or lim.comboGround, lim.finisherCount,
					lim.comboMaster and 1 or 0, cn)
				if s.ev.snap then -- aircombo1 task 3
					KH2Sora.Log("ACOMBO snap swing=%s from=%.1f to=%.1f cmd=%d", tostring(s.atk), M.gmod_yaw(s.ev.snap.from),
						M.gmod_yaw(s.ev.snap.to), cn) -- GMod yaws, as MOVE face= (task 6: was KH2 degrees)
				end
			elseif IsFirstTimePredicted() then
				KH2Sora.Log("ACOMBO pred swing=%s d74=%d cmd=%d", tostring(s.atk), s.d74 or 0, cn)
			end
		end
		if afinOn and s.ev.swing_start and CV.Debug:GetBool() then -- aircombo2 task 2
			local cmd = ply:GetCurrentCommand()
			local cn = cmd and cmd:CommandNumber() or -1
			if SERVER then
				local ids = {}
				for id in pairs(limits and limits.stats or {}) do
					ids[#ids + 1] = id
				end
				table.sort(ids)
				KH2Sora.Log("AFIN swing=%s idx=%d d74=%d d75=%d air=%d stats=%s cmd=%d", tostring(s.atk), s.ev.pick or -1,
					s.d74 or 0, s.d75 or 0, s.mode == "airattack" and 1 or 0, #ids > 0 and table.concat(ids, ",") or "-", cn)
			elseif IsFirstTimePredicted() then
				KH2Sora.Log("AFIN pred swing=%s idx=%d cmd=%d", tostring(s.atk), s.ev.pick or -1, cn)
			end
		end
		if abilC and CV.Debug:GetBool() then CV.cabilLog(ply, s) end
		local isB = Abil.B_MOTIONS[s.atk] -- abilities_b task 2
		if (isB and abilB or not isB and abilA and not Abil.C_MOTIONS[s.atk]) and s.ev.swing_start and CV.Debug:GetBool() and Abil.move_of(s.atk) then -- abilities_a task 2: GABIL
			local tag = isB and "BABIL" or "GABIL"
			local cmd = ply:GetCurrentCommand()
			local cn = cmd and cmd:CommandNumber() or -1
			if SERVER then
				local ids = {}
				local lim = (driveOn and (s.form or 0) ~= 0 and driveIn.limits and driveIn.limits[s.form]) or limits
				for id in pairs((isB and Abil.b_stats or Abil.ground_stats)(lim and lim.stats)) do
					ids[#ids + 1] = id
				end
				table.sort(ids)
				KH2Sora.Log("%s swing=%s move=%s idx=%d d74=%d d75=%d stats=%s cmd=%d", tag, tostring(s.atk), Abil.move_of(s.atk),
					s.ev.pick or -1, s.d74 or 0, s.d75 or 0, #ids > 0 and table.concat(ids, ",") or "-", cn)
			elseif IsFirstTimePredicted() then
				KH2Sora.Log("%s pred swing=%s idx=%d cmd=%d", tag, tostring(s.atk), s.ev.pick or -1, cn)
			end
		end
		if SERVER and abilA and s.ev.lockturn and CV.Debug:GetBool() then -- abilities_a task 3: trigger 21 after GFR 0
			local lt = s.ev.lockturn
			KH2Sora.Log("GABIL turn swing=%s gfr=%d from=%.1f to=%.1f lock=%d", tostring(lt.swing), lt.gfr, math.deg(lt.from),
				math.deg(lt.to), IsValid(NV.GetLockTarget(ply)) and NV.GetLockTarget(ply):EntIndex() or 0)
		end
		if SERVER and afinOn and CV.Debug:GetBool() then -- aircombo2 task 3: AFIN hold / drop / cmdlock
			local h = afinHold[ply]
			if h and not (s.ev.hold and h.swing == s.swing) then
				KH2Sora.Log("AFIN drop swing=%s gfr=%d dy=%.1f", tostring(h.atk), s.gfr, req.move.y)
				afinHold[ply], h = nil, nil
			end
			if s.ev.hold and not h then
				KH2Sora.Log("AFIN hold swing=%s gfr=%d y=%.1f", tostring(s.atk), s.gfr, s.y)
				afinHold[ply] = { atk = s.atk, swing = s.swing }
			end
			if s.ev.air_cmdlock then
				KH2Sora.Log("AFIN cmdlock swing=%s lock=%d", tostring(s.ev.air_cmdlock.swing), s.ev.air_cmdlock.lock)
			end
		elseif SERVER then
			afinHold[ply] = nil
		end
		if SERVER and CV.Debug:GetBool() then -- guard task 3
			if s.ev.block then
				KH2Sora.Log("GUARD apply result=%s seq=%d inv=%d mode=%s", tostring(s.block_result), s.block_done or 0,
					s.guard_inv or 0, s.mode)
			end
			if s.ev.guard_end then KH2Sora.Log("GUARD end mode=%s", s.mode) end
			if s.ev.guard_start then KH2Sora.Log("GUARD start") end
			if s.ev.guard_turn then
				KH2Sora.Log("GUARD turn from=%.1f to=%.1f lock=%s", M.gmod_yaw(s.ev.guard_turn.from), M.gmod_yaw(s.ev.guard_turn.to), tostring(lockId))
			end
			if s.ev.airrec_start then -- aerial recovery plan task 2
				KH2Sora.Log("AERIAL start blowgfr=%d face=%.1f v=%.2f", s.ev.airrec_start, M.gmod_yaw(s.yaw),
					math.sqrt(s.vel.x * s.vel.x + s.vel.z * s.vel.z))
			end
			if s.ev.airrec_refused and CV.Aerial and CV.Aerial:GetBool() then
				KH2Sora.Log("AERIAL refused why=%s mode=%s gfr=%d", s.ev.airrec_refused, s.mode, s.gfr)
			end
		end
		if req.rewind then
			-- B3 (P4, chaintime): a swing begun on the frame between the steps starts from there: the old swing's root
			-- tail is taken back first (world only), and the origin is not drawn along that way (prev = the start)
			local rx, ry = M.to_gmod({ x = req.rewind.x, y = 0, z = req.rewind.z })
			local back = slide(ply, pos, Vector(rx, ry, 0))
			-- no drawn step back: the origin drawn on the last tick may already lie past the cut on that tail (the press
			-- is dated to a frame the tick before had drawn): start there then, the closest point of [back, pos] to it
			local seg = pos - back
			local l2 = seg:LengthSqr()
			if l2 > 1e-6 then
				local u = math.Clamp((NV.GetDrawPos(ply) - back):Dot(seg) / l2, 0, 1)
				back = back + seg * u
			end
			pos = back
		end
		local p0 = pos
		prev = pos
		local pgx, pgy = 0, 0
		if pushOn then pgx, pgy = actorPush(ply, pos, req.move) end
		local pullx, pully = CV.PullStep(ply, pos)
		pos, world, floor = apply(ply, pos, req, pgx + pullx, pgy + pully)
		pos, floor = CV.RingStop(ply, p0, pos, world, floor)
		if SERVER and driveOn and CV.Debug:GetBool() then -- drive task 7: the jump's height (High Jump, G5)
			if s.ev.jump_h then
				ply.kh2sora_jy, ply.kh2sora_jup = Units.u_to_khcm(p0.z), false
				KH2Sora.Log("DRIVE jump h=%.1f seq=%s form=%s lv=%d", s.ev.jump_h, tostring(s.jump_seq),
					tostring(Forms.name(s.form or 0)),
					-- the form's LV; base: the High Jump owner's (stage 1 line)
					driveIn.lvs[(s.form or 0) ~= 0 and s.form or Forms.growth_owner("highjump")] or 1)
			elseif ply.kh2sora_jy and s.vel.y > 0 then
				ply.kh2sora_jup = true -- task 11: the KH2 jump holds vy 0 over its first GFR (take-off frames): apex only after rising
			elseif ply.kh2sora_jy and ply.kh2sora_jup and s.vel.y <= 0 then
				KH2Sora.Log("DRIVE apex dy=%.1f", Units.u_to_khcm(pos.z) - ply.kh2sora_jy)
				ply.kh2sora_jy = nil
			end
		elseif SERVER then
			ply.kh2sora_jy = nil -- task 7 review Minor 3: no stale apex after kh2sora_debug_move 0 mid-jump
		end
		if CV.Debug:GetBool() then dodgeLog(ply, s, p0.z, pos.z) else ply.kh2sora_ady = nil end -- master task 7
		if driveOn and CV.Debug:GetBool() then CV.WisdomLog(ply, s) end -- wisdom task 8
		if glideOn and CV.Debug:GetBool() then CV.GlideLog(ply, s, gdist) end -- final task 4
		if input.ledge and CV.Debug:GetBool() then KH2Sora.LedgeLog(ply, s) end
		if world.edge_stop then Loco.edge_stop(s) end
		if magicIn and KH2Sora.MagicStep then -- magic task 8 (sv_magic.lua): the spell's voice, payment and object
			KH2Sora.MagicStep(ply, s, pos, magicIn.level, tgtOn and entOf(byId, lockId or autoId) or nil)
		end
		if SERVER and driveOn and KH2Sora.LimitStep then KH2Sora.LimitStep(ply, s, pos) end -- limit task 9 (sv_limit.lua)
		-- (a cast: only a form with castHits has Keyblades that hit then: magic task 7, finalair)
		if before and s.atk and KH2Sora.CombatStep and (s.mode ~= "cast" or driveOn and (s.form or 0) ~= 0 and Forms.DEFS[s.form].castHits) then -- sv_combat.lua (Task 9) sweeps the step in FinishMove
			KH2Sora.CombatStep(ply, before, { atk = s.atk, swing = s.swing, gfr = s.gfr, d74 = s.d74, d75 = s.d75,
				yaw = s.yaw, pos = pos, start = s.ev.swing_start and true or false, cast = s.mode == "cast" or nil,
				form = driveOn and (s.form or 0) or 0 }) -- drive task 7: the form's blades (sv_combat.lua)
		elseif before and driveOn and (s.form or 0) ~= 0 and KH2Sora.CombatStep and Forms.DEFS[s.form].motionHits
			and Forms.DEFS[s.form].motionHits[req.anim] then -- final task 6: his Keyblades hit outside swings
			KH2Sora.CombatStep(ply, before, { motion = req.anim, mseq = s.mseq, gfr = s.gfr, yaw = s.yaw, pos = pos, form = s.form })
		end
		if before and driveOn and KH2Sora.ShotStep then -- wisdom task 8 (sv_shots.lua): the bullets of this step's frames
			KH2Sora.ShotStep(ply, s, Loco.span_end(s), pos, byId and entOf(byId, lockId or autoId) or nil)
		end
		if SERVER and input.formroot and s.mode == "drive" and KH2Sora.DriveBlast then KH2Sora.DriveBlast(ply, s, pos) end -- formroot
		if wb4 and s.atk and (s.mode == "attack" or s.mode == "airattack") then
			-- fx plan task 6: the swing's blade touched the world inside a BG Hit window (once per swing: the rebound ends it)
			local f0 = (wb4.atk == s.atk and wb4.swing == s.swing) and wb4.gfr or -1
			local reach -- keyblades: the lines of the Keyblades he held at this swing's start, as its hits (sv_combat.lua kbSnap)
			if KH2Sora.KbOn and KH2Sora.KbOn() then
				ply.kh2sora_kbwall, reach = KeybladesW.latch(ply.kh2sora_kbwall, s.swing, f0 == -1, KH2Sora.HeldWallReaches, ply)
			end
			local keys, rows = wallSet(driveOn and (s.form or 0) or 0)
			WallHit.each(s.atk, math.max(f0, -1), s.gfr, keys, rows, Blade.window, function(g, win, hand)
				local tr, mark = wallTrace(ply, pos, s.yaw, s.atk, g, hand, KeybladesW.hand_reach(reach, hand))
				-- final review I4: KH2's line cast takes only BG polygons flagged for attacks (EXE mode 4,
				-- attribute bit 0x80); a GMod map has no such flag: a wall = not floor / ceiling, above step height.
				-- Twilight Town has them: whatever is marked counts
				local isWall, why = WallHit.is_wall(tr, pos.z, ply:GetStepSize(), s.mode ~= "airattack", mark ~= nil)
				if tr and tr.Hit and not isWall and SERVER and CV.Debug:GetBool() then
					KH2Sora.Log("WALL skip swing=%s gfr=%d why=%s nz=%.2f dz=%.1f", s.atk, g, why, tr.HitNormal.z,
						tr.HitPos.z - pos.z)
				end
				if isWall then
					local was, wgfr = s.atk, g
					if WallHit.start(Loco, s, true, s.y + (world.got_dz or 0)) and CV.Debug:GetBool() then
						local cmd = ply:GetCurrentCommand()
						local cn = cmd and cmd:CommandNumber() or -1
						if SERVER then
							KH2Sora.Log("WALL swing=%s gfr=%d atkp=%d mode=%s cmd=%d dz=%.1f nz=%.2f", was, wgfr, win.atkp, s.mode, cn,
								tr.HitPos.z - pos.z, tr.HitNormal.z)
						elseif IsFirstTimePredicted() then
							-- final review I3: the client predicted the same rebound (match its cmd with the server's)
							KH2Sora.Log("WALL pred swing=%s gfr=%d atkp=%d mode=%s cmd=%d", was, wgfr, win.atkp, s.mode, cn)
						end
					end
					return true
				end
			end)
		end
		if SERVER and CV.Debug:GetBool() then
			local v = math.sqrt(s.vel.x * s.vel.x + s.vel.z * s.vel.z)
			local dh = Units.u_to_khcm((pos - p0):Length2D()) / STEP
			local cmd = ply:GetCurrentCommand()
			KH2Sora.Log("MOVE mode=%s gfr=%d v=%.3f y=%.2f vy=%.3f dh=%.3f gnd=%d p=%.1f,%.1f,%.1f cmd=%d st=%.2f,%.2f%s face=%.1f gface=%.1f push=%.2f,%.2f%s", s.mode,
				s.gfr, v, Units.u_to_khcm(pos.z), s.vel.y, dh, world.on_ground and 1 or 0, pos.x, pos.y, pos.z,
				cmd and cmd:CommandNumber() or -1, sx, sy, evList(s.ev), M.gmod_yaw(s.yaw or 0),
				M.gmod_yaw(s.gun_face or s.yaw or 0), pgx, pgy,
				req.rewind and string.format(" rewind=%.2f,%.2f", req.rewind.x, req.rewind.z) or "")
				-- face = the facing as a GMod yaw (task 11, L4); push = P2's actor push in this step (u)
		end
	end

	if SERVER and tgtOn and KH2Sora.TrinityShare and KH2Sora.TrinityOn() then KH2Sora.TrinityShare(ply, s, mv, pos, cands, lockId, autoId) end

	-- 4. results: the drawn origin between the last two step positions (header "Drawn origin")
	local t = (rest + clock.frac) / STEP
	if t > 1 then t = 1 elseif t < 0 then t = 0 end
	local draw = prev + (pos - prev) * t
	mv:SetOrigin(draw)
	if CV.warped then CV.TrinShadow(ply, draw) end
	NV.SetStepPos(ply, pos)
	NV.SetStepPrev(ply, prev)
	NV.SetDrawPos(ply, draw)
	if SERVER then KH2Sora.PushWay(ply, pushOn and draw) end -- pushfix: his way
	local gx, gy, gz = M.to_gmod(s.vel)
	mv:SetVelocity(Vector(gx, gy, gz) * GFR_S) -- units/s, for animation and other code; we do not integrate it
	if n > 0 then
		if world.on_ground then
			ply:SetGroundEntity(floor and IsValid(floor.Entity) and floor.Entity or game.GetWorld())
		else
			ply:SetGroundEntity(NULL)
		end
	end
	-- targets (Entity / Int NetworkVars; NULL when the feature is off)
	NV.SetAutoTarget(ply, autoOn and entOf(byId, autoId) or NULL)
	NV.SetLockTarget(ply, (lockOn and tgtOn) and entOf(byId, lockId) or NULL)
	NV.SetAutoHold(ply, autoOn and hold or 0)
	if yawPrev ~= nil then
		NV.SetYawPrev(ply, M.gmod_yaw(yawPrev))
	elseif NV.GetMode(ply) == 0 then
		NV.SetYawPrev(ply, M.gmod_yaw(s.yaw))
	end
	if kq and cl.atk then cl.atk_f = math.max(1, cl.atk_f - 2 * n) end -- C4: the press's frame after the new last step
	if still then CV.saveStill(ply, s, latch, M.clock_join(rest, clock.frac), rlatch, cl, bst)
	else save(ply, s, world, latch, M.clock_join(rest, clock.frac), rlatch, cl, bst) end
	return true
end)

-- combofix drawn-origin fix (a), kh2sora_feature_actorpush 1: the engine's physics shadow pushes Sora out of an actor
-- AFTER this mover (Test B), so his end-of-tick origin, the one every client draws, sat 1-24 u off DrawPos for 1-3 ticks
-- per lunge (landing-drawnorigin.md section 2) until the next Move ignored it (shadowPush). KH2 has no actor collision
-- besides the push-out (EXE), so while the rule applies (the same shadowPush test) his origin is put back on
-- DrawPos at the end of the tick, before it is networked. (Turning the engine contact off with ShouldCollide was tried
-- first: it also let NPC melee traces pass through him: contact.live K1 0 HURT against 2 with push off.)
-- B3 diagnostic (fix round 1, kh2sora_debug_move 1): the origin the engine holds at the end of the server tick against
-- the one this mover set (DrawPos): something moving him after the Move hook shows here ("MOVE post")
if SERVER then
	-- the put-back itself (also review I3: never while the engine moves him: vehicle / seat, noclip, ladder, water,
	-- dead). Fix round 1 (coordinator project decision on review I4): the physics shadow too, so props / physics meet him where
	-- he is drawn. phys0 / phys1 = the shadow's distance from DrawPos before the put-back and after his SetPos (which
	-- teleports it as well); it is then set on DrawPos explicitly
	local function soraPushed(ply)
		return KH2Sora.IsSora(ply) and ply.GetDrawPos and ply:GetMode() ~= 0 and ply:Alive() and not engineMoves(ply)
	end
	local function putBack(ply, o, d, dbg, why)
		local po = ply:GetPhysicsObject()
		local pd0 = IsValid(po) and (po:GetPos() - d):Length() or -1
		ply:SetPos(d)
		local pd1 = IsValid(po) and (po:GetPos() - d):Length() or -1
		if IsValid(po) then po:SetPos(d, true) end
		if ply.kh2soraSetAt then ply.kh2soraSetAt.back = d end -- (not somebody else's SetPos: CV.PlaceSet)
		ply.kh2soraPutBacks = (ply.kh2soraPutBacks or 0) + 1
		if dbg then
			local h = ply.kh2soraPutLog or {} -- for kh2sora_dbg_rewind
			ply.kh2soraPutLog = h
			h[#h + 1] = { tc = engine.TickCount(), o = o, d = d }
			if #h > 40 then table.remove(h, 1) end
			KH2Sora.Log("MOVE shadow put back ply=%d n=%d why=%s d=%.3f phys0=%.3f phys1=%.3f origin=%.3f,%.3f,%.3f",
				ply:EntIndex(), ply.kh2soraPutBacks, why, (o - d):Length(), pd0, pd1, o.x, o.y, o.z)
		end
	end
	-- draworigin job: the engine's physics step (which runs the shadow's push) comes AFTER this Tick hook. A point entity
	-- fired from the Tick hook with delay 0 takes its input in the entity I/O event queue, serviced later in the same
	-- server frame. kh2sora_debug_move 1 logs the origin there ("MOVE postphys"); kh2sora_feature_pushpost 1 puts him
	-- back there too (same shadowPush rule, why=phys).
	local cvPost = GetConVar("kh2sora_feature_pushpost")
	-- pushfix: his origin before the engine's physics step: at the Tick hook, then again after each of his commands.
	-- A teleport made before his PlayerPostThink (another addon's Move / Think hook, a console command) shows here, so it is
	-- taken. One made AFTER it and before the physics step does not: NPC, NextBot, door and train Thinks run there. If it
	-- puts him straight back along his own last way (40 u or less, in contact, level) it looks like a pull and is put back;
	-- sideways, ahead, farther or with height it is taken. shadowPull bounds it: not when the thing that moved him fills
	-- his place (a door), and for at most SP.RUN_T at a stretch (a NextBot dragging him gets him after 0.25 s). A single
	-- such SetPos is lost. "MOVE postphys" logs his shadow's place and speed (ph / pv) to find a better test.
	local function prePhys(ply)
		ply.kh2soraPrePhys = { tc = engine.TickCount(), pos = ply:GetPos() }
	end
	hook.Add("PlayerPostThink", "kh2sora_prephys", function(ply)
		if (pullOn() or CV.Debug:GetBool()) and soraPushed(ply) then prePhys(ply) end
	end)
	local postEnt
	scripted_ents.Register({ Type = "point", Base = "base_point", AcceptInput = function(_, name)
		if name ~= "kh2sora_postphys" then return end
		local pushOn = CV.Push ~= nil and CV.Push:GetBool() and cvPost ~= nil and cvPost:GetBool()
		local dbg = CV.Debug:GetBool()
		for _, ply in ipairs(player.GetAll()) do
			if soraPushed(ply) then
				local o, d = ply:GetPos(), ply:GetDrawPos()
				local o0 = o
				local po = dbg and ply:GetPhysicsObject() or nil -- as the engine's step left it, before a put-back
				if ply.kh2soraLagRun and (o - d):LengthSqr() <= SP.LAG_MIN * SP.LAG_MIN then SP.kept(ply.kh2soraLagRun) end
				local ph, pv = -1, -1
				if po and IsValid(po) then ph, pv = (po:GetPos() - o):Length(), po:GetVelocity():Length2D() end
				if pushOn and (o - d):LengthSqr() > 0.0025 and shadowPush(ply, o) then
					putBack(ply, o, d, dbg, "phys")
					o = ply:GetPos()
				elseif pushOn and pullOn() and (o - d):LengthSqr() > 0.0025 then -- (soraPushed above = the mover moves him)
					local kind = shadowPull(ply, o, d, true)
					if kind then
						putBack(ply, o, d, dbg, kind)
						o = ply:GetPos()
					end
				end
				if dbg and ply.kh2soraPushTouch then -- pushfix: where the targets stand after the engine's step
					for ent, tc in pairs(ply.kh2soraPushTouch) do
						if IsValid(ent) and CurTime() - tc.t <= SP.TOUCH_T then
							local e = ent:GetPos()
							KH2Sora.Log("TARGET phys ent=%d by=%d tc=%d at=%.3f,%.3f", ent:EntIndex(), ply:EntIndex(),
								engine.TickCount(), e.x, e.y)
						end
					end
				end
				if dbg and ((o0 - d):LengthSqr() > 0.0025 or ply:GetMode() == 12) then
					-- pre = the origin before the engine's step, off DrawPos (pushfix; -1 = not sampled this tick)
					local pre = ply.kh2soraPrePhys
					KH2Sora.Log("MOVE postphys ply=%d tc=%d d0=%.3f d=%.3f origin0=%.3f,%.3f draw=%.3f,%.3f pre=%.3f ph=%.3f pv=%.1f", ply:EntIndex(),
						engine.TickCount(), (o0 - d):Length(), (o - d):Length(), o0.x, o0.y, d.x, d.y,
						pre and pre.tc == engine.TickCount() and (pre.pos - d):Length() or -1, ph, pv)
				end
			end
		end
		return true
	end }, "kh2sora_postphys")
	local function postPhysQueue(pushOn, dbg)
		if not (dbg or (pushOn and cvPost ~= nil and cvPost:GetBool())) then return end
		if not IsValid(postEnt) then
			postEnt = ents.Create("kh2sora_postphys")
			if not IsValid(postEnt) then return end
			postEnt:Spawn()
		end
		postEnt:Fire("kh2sora_postphys", "", 0)
	end
	local postWarned = false -- pushfix: kh2sora_feature_pushpull without pushpost does nothing: said once each time
	hook.Add("Tick", "kh2sora_move_post", function()
		local pushOn = CV.Push ~= nil and CV.Push:GetBool()
		local dbg = CV.Debug:GetBool()
		local idle = pushOn and pullOn() and not (cvPost ~= nil and cvPost:GetBool())
		if idle and not postWarned then
			KH2Sora.Log("MOVE kh2sora_feature_pushpull / shadowlag 1 does nothing while kh2sora_feature_pushpost is 0")
		end
		postWarned = idle
		if not (pushOn or dbg) then return end
		for _, ply in ipairs(player.GetAll()) do
			if soraPushed(ply) then
				local o, d = ply:GetPos(), ply:GetDrawPos()
				if pushOn and (o - d):LengthSqr() > 0.0025 and shadowPush(ply, o) then
					putBack(ply, o, d, dbg, "tick")
					o = ply:GetPos()
				end
				if pullOn() or dbg then prePhys(ply) end
				if dbg and ((o - d):LengthSqr() > 0.0025 or ply:GetMode() == 12) then
					-- ph = the physics shadow's distance from the origin
					local po = ply:GetPhysicsObject()
					KH2Sora.Log("MOVE post ply=%d tc=%d mode=%d gfr=%d d=%.3f origin=%.3f,%.3f,%.3f draw=%.3f,%.3f ph=%.3f pb=%d",
						ply:EntIndex(), engine.TickCount(), ply:GetMode(), ply:GetModeGFR(), (o - d):Length(), o.x, o.y, o.z,
						d.x, d.y, IsValid(po) and (po:GetPos() - o):Length() or -1, ply.kh2soraPutBacks or 0)
				end
			end
		end
		postPhysQueue(pushOn, dbg)
	end)
	-- (a second put-back as each snapshot is built, SetupPlayerVisibility, was tried twice and parked. The shadow does
	-- push him after this hook: 50-66 dented snapshots per SP test run, up to ~20 u, drawn by clients (our notes).
	-- A/B, 3 SP repeats at 60 / 144 fps + MP (landing-drawnorigin.md): the put-back alone cut the dents to 5-9 but drew
	-- one-frame spikes up to 35 u at 144 fps, MP corrections no better; with his velocity also reset to the mover's
	-- path, 10-19 dents (max 9.6 u), 144 fps up to 11.9 u past the newest tick (4.3-6.3 without), MP Q3 corrections
	-- above the spread. Not kept. The draworigin job's event-queue put-back above (kh2sora_feature_pushpost) runs at the
	-- same point; measured there with the right tick interval (0.015 s), it did not show those spikes: our notes)
	-- draworigin job diagnostics (kh2sora_debug_move 1): his origin as each snapshot is built ("MOVE snap") and the
	-- mover's DrawPos per user command, labelled by the command number ("MOVE cmd"): the reference path for a predicting
	-- client (the end-of-tick "MOVE post" holds a tick when no command arrived and runs two in the next)
	hook.Add("SetupPlayerVisibility", "kh2sora_move_snap", function(viewer)
		if not CV.Debug:GetBool() then return end
		for _, ply in ipairs(player.GetAll()) do
			if soraPushed(ply) and ply:GetMode() == 12 then
				local o, d = ply:GetPos(), ply:GetDrawPos()
				KH2Sora.Log("MOVE snap ply=%d to=%d tc=%d d=%.3f origin=%.3f,%.3f", ply:EntIndex(), viewer:EntIndex(),
					engine.TickCount(), (o - d):Length(), o.x, o.y)
			end
		end
	end)
	hook.Add("FinishMove", "kh2sora_move_cmd", function(ply)
		if not CV.Debug:GetBool() or not ply.GetDrawPos then return end
		local cmd = ply:GetCurrentCommand()
		if not cmd then return end
		local d = ply:GetDrawPos()
		local imp = cmd:GetImpulse() -- (a spell's or an item's press: 211..250, core/presshold.lua)
		KH2Sora.Log("MOVE cmd ply=%d n=%d tc=%d mode=%d draw=%.3f,%.3f,%.3f%s", ply:EntIndex(), cmd:CommandNumber(),
			engine.TickCount(), ply:GetMode(), d.x, d.y, d.z, imp > 203 and " imp=" .. imp or "")
	end)
end

-- Fix round 1 diagnostic (kh2sora_debug_move 1): a predicted client's own correction per command: the origin a
-- re-run of command N ends at against the first prediction of N ("PREDERR"); 0 when the server agreed
if CLIENT then
	local predAt, gapPrev = {}, nil
	hook.Add("FinishMove", "kh2sora_prederr", function(ply, mv)
		if not CV.Debug:GetBool() then gapPrev = nil end -- commands of a time without the log are no gap
		if not CV.Debug:GetBool() or ply ~= LocalPlayer() or not ply.GetMode then return end -- task 11: a non-Sora client (no GetMode) errored here
		local cmd = ply:GetCurrentCommand()
		if not cmd then return end
		local n = cmd:CommandNumber()
		local o = mv:GetOrigin()
		if IsFirstTimePredicted() then
			-- commands the engine never ran here (no prediction while it waits for a full update, e.g. after a hitch)
			if gapPrev and n > gapPrev + 1 then KH2Sora.Log("PREDGAP from=%d to=%d", gapPrev + 1, n - 1) end
			gapPrev = n
			KH2Sora.CmdNewest = n -- draworigin job: DCLK cn= (the newest predicted command this frame)
			predAt[n] = o
			predAt[n - 256] = nil
		elseif predAt[n] then
			local e = o - predAt[n]
			if e:Length2D() > 0.01 then
				KH2Sora.Log("PREDERR n=%d e=%.3f dz=%.3f mode=%s push=%d lag=%d x=%.0f", n, e:Length2D(), e.z, tostring(ply:GetMode()), CV.Push:GetBool() and 1 or 0, GetConVar("kh2sora_dbg_pushlag"):GetInt(), o.x)
			elseif math.abs(e.z) > 0.01 then -- the height alone (holdfall: the fall after a hold)
				KH2Sora.Log("PREDERRZ n=%d dz=%.3f mode=%s", n, e.z, tostring(ply:GetMode()))
			end
			predAt[n] = o
		end
	end)
end
