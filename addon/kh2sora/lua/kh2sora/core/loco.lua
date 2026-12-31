-- KH2 base Sora's locomotion: ground (idle / walk / run), jump, fall, land. Pure: no GMod globals, no collision.
-- Under GMod: local Loco = include("kh2sora/core/loco.lua").
--
-- Port of Dusklight Hearts core\kairiphys.cpp (read-only) with its feature.physics.vanilla rules ON, i.e. the
-- KH2 behaviour: collide() 107-207 (landing 125-147, walk-off 171-205), pre() 210-462 (take-off 330-333, release
-- 334, jump press 339-347, short hop / apex / ceiling 398-411, Land ranges 424-436, intent zeroing 437-442, turn
-- 443-455), move() 465-560 (ground 480-483, air 534-556), arc_at 75-82, step_turn 71-74; physics_air.cpp 23-35
-- (the same arc) and physics_jump.cpp 14 (apex time). Where Dusklight / Kairi and KH2's exe or data disagree, KH2
-- wins: our notes-11 and 13. Every number comes from core/params.lua (tagged EXE / DATA).
--
-- Step model: Loco.step advances ONE KH2 ACTION physics step = 2 GFR (Params.physStep, EXE).
--   state.gfr counts GFR in the current mode (the motion clock: A003 jump, A004 fall, A005 land, ...).
--   The world given to a step is the result of the PREVIOUS step's move (the glue's mover, Task 12 / Task 5).
--   A landing found there happened inside that move. KH2 lands inside the frame's collision (EXE -> the JUMP
--   landing EXE -> set ACTION EXE), AFTER that frame's physics timer += 2 (EXE), and
--   EXE sets the timer +0xba8 to 0, so the first IDLE step runs on the very next frame. So the first Loco step
--   after the touchdown is Land GFR 0 (s.gfr 0 there), Land plants him for 6 still steps (GFR 0..10) and he moves on
--   the 7th (GFR 12). (Epic exe: EXE, same code.) Dusklight kairiphys / kh2ctl
--   count the touchdown as age 0 and plant 5 steps: our notes "Land GFR 0".
--
-- Units and axes: KH cm and GFR. Vectors {x, y, z}: y up, z = the yaw-0 direction, x = the yaw +pi/2 direction.
-- Yaw convention: KH2's atan2(x, z) (as core/stick.lua's dir): 0 = +z, +pi/2 = +x. World move yaw = cam_yaw +
-- stick.dir. Task 12 converts state.yaw and the move vector to GMod's yaw / axes (and KH cm to units via core/units).
--
-- API
--   Loco.new([yaw]) -> state  { mode = 'idle'|'walk'|'run'|'jump'|'fall'|'land', gfr, vel = {x, y, z} cm/GFR, yaw,
--                               ev = this step's events (see below), iframes, ... internal fields }
--   Loco.step(state, input, world) -> request
--     input   = { stick = Stick.read(...), jump_down = bool, jump_pressed = bool, cam_yaw = rad,
--                 roll_pressed = bool, roll_level = 0..4 (Dodge Roll level; 0 / nil = no roll),
--                 hit = a hit (below) }   (all optional)
--     Dodge Roll (core/roll.lua): mode 'roll'; needs Loco.set_root(gen rootmotion table) first. state.iframes counts
--     down 2 per step; ev.roll_start.
--     world   = { on_ground = bool, got_dz = cm, req_dz = cm, ceiling = bool }  the last move's result. nil is
--               allowed only while grounded (= standing, nothing moved); airborne or in the take-off it is an error.
--     request = { move = {x, y, z} KH cm for this step, anim = mode, air = bool, edge = cm | nil }
--       request.edge (ground steps while a hit push is active; Ref 16.5 / 21.3, EXE): the mover
--                            probes the floor with the move lengthened by this much (edgeProbe, 18 cm); none there =
--                            it cancels the step's move and calls Loco.edge_stop(state) (push zeroed). Flinch pushes
--                            never knock Sora off a ledge; a blow (air) has no probe.
--       request.air = true : the JUMP ACTION (jump after the take-off, fall). move.y is the asked vertical move; the
--                            mover applies it as is (no floor snap) and reports got_dz / on_ground.
--       request.air = false: a ground step (idle / walk / run / land / the take-off). move.y is 0; the mover keeps him
--                            on the floor (step-down snap) and reports on_ground = false when there is none (walk-off).
--   state.ev flags (true or nil): jump_start, launch, short_hop, ceiling, walkoff, landed, land_free.
--   'jump' covers the take-off (A003 GFR 0..3, still on the ground) and the rise; 'fall' starts 5 GFR before the apex,
--   on a short hop, a ceiling stop or a walk-off.
--   Hurt (core/hurt.lua, Ref 8): Loco.hit(state, hit) -> false (iframes) | "none" | "push" | "flinch" | "airflinch" | "blow".
--     hit = { react, ks1, ks2, dir = {x, z} unit (KH2 ground plane, the way the hit pushes Sora), low = bool }.
--     Between steps the state's height / mode still lack the last move's result (collide runs at the next step), so
--     a live glue passes the hit as input.hit: Loco.step applies it after collide, sets state.hit_result (Loco.hit's
--     result; nil = no hit this step) and ev.hit.
--     Modes flinch (ground push, free at GFR 50), airflinch (a new 50 cm arc, 36 GFR, then fall), blow (sent flying:
--     request.air, no steering, lands on the world's on_ground), blowland (free at landing GFR 40). state.anim = the
--     motion name (flinch_f / flinch_f_low / flinch_b / flinch_b_low / airflinch_f / airflinch_b / blow_f / blow_b /
--     blow_f_land / blow_b_land); request.anim is state.anim in these modes. Facing is not steered in them.
--   Gun facing (weapons task 4, "twist, then turn"): input.aim_yaw = KH yaw rad (optional; the glue sets it when a gun
--     is out). state.gun_face = the facing the body is drawn at: turns toward the stick's intent clamped to within
--     Params.gunTwistMax of the aim (standing: the aim) at turnSpeed; = yaw with no aim and in roll / hurt modes. It
--     never feeds back: yaw, movement, hits and modes are the same with and without an aim.
--   world.ceiling is not read: KH2 decides the ceiling by got / asked < CeilingStop (EXE).
--   Attacks (phase 3 task 4; core/attack.lua, core/combo.lua: the glue calls Loco.Combo.set_data(gen combat) and
--   Loco.set_root(gen rootmotion) first):
--     input.attack_pressed = bool; input.combo_ctx = Combo.press's ctx minus air / motion / gfr / connected (Loco fills
--       those): { targets, lock, edge_ahead, aim = { dx, dz, dist, dy, radius } | nil } where aim = the target the
--       swing aims at (the lock, else the auto target; core/attack.lua start_air's tgt); input.connected = true on a step
--       the playing swing has connected (latched in state.connected, cleared at every swing start).
--     aircombo1 task 2: input.aircombo = bool (kh2sora_feature_aircombo), input.limits = core/abil.lua's Abil.limits table
--       (the glue sets it only with input.aircombo); Loco passes limits = input.aircombo and input.limits or nil to both
--       Combo.press calls (nil = the Params combo limits and no Combo Master, today's path).
--     aircombo2 task 2: input.airfinish = bool (kh2sora_feature_airfinish); Loco passes stats = input.airfinish and
--       input.limits and input.limits.stats or nil to both Combo.press calls (the ptya ability gate, core/combo.lua
--       ctx.stats; nil = no ability row, today's path). s.ev.pick = the picked ptya index (0-based) at every swing start.
--       C4 (the press read on the frame between steps) with input.airfinish: an air entry (Sweep / Dive / A331 / the edge
--       A330) starts its air swing on the step (Attack.start_air + the snap), as the step's press does; without it the
--       press is used and no swing starts (as before). The frame trigger 21 snap runs with input.aircombo or input.airfinish.
--     abilities_a task 2: input.abil_a = bool (kh2sora_feature_abilities_a). stats = the ground ability stats
--       (Abil.ground_stats: Slapshot 90 / Dodge Slash 91 / Slide Dash 92 / Guard Break 93 / Flash Step 177) of the limits
--       only with input.abil_a, plus the air ones with input.airfinish (in a form: that form's limits; Valor's ptya has no
--       ability rows, DATA body_valor.json). Without input.abil_a a ground stat never reaches Combo. The five moves run on
--       the existing paths: root track, range 29 NO_FALL_OFF, trigger 16 command lock (DATA sora_motion.bin).
--     abilities_a task 3: frame trigger 21 after frame 0 (Combo.motion_info(...).lockturn, A314 30 deg @28) in a ground
--       swing with input.abil_a, a lock and an aim: s.yaw = s.want_yaw = Attack.snap toward the aim on the step whose
--       span_frames hold the frame; s.ev.lockturn = { swing, gfr, from, to } (Loco yaws). No lock = no turn (GUESS).
--     abilities_b task 2: input.abil_b = bool (kh2sora_feature_abilities_b): the stage B stats (Abil.B_STATS: Explosion 94 /
--       Vicinity Break 180) reach Combo only with it. Task 3: a swing inside range 27 NO_HIT (Combo.motion_info(...).nohit:
--       Explosion 32..64, DATA mset) holds s.iframes > 0 with it (A212's rule for every swing that has the range). A315 (root z 0, then 100 cm back) and A319 run on the existing paths.
--     abilities_c task 3: input.abil_c = bool (kh2sora_feature_abilities_c), base Sora only (a form's own Id 12 / 38 / 39 / 40 rows are
--       not read here but by square_form / retaliate_form / reflect_c: no ability, whatever input.abil_c is): the stage C stats reach Combo only with it. Square (input.roll_pressed) in a swing = Combo.square, after jump and
--       before Guard / roll ("free" goes on to them; any other no = the press is lost); in a blow past AerialRec's gate =
--       Combo.retaliate (jump = Aerial Recovery is asked first, EXE); the attack press in Reflect
--       from its free GFR 40 = Combo.press with ctx.reflect. s.ev.cabil = { via } at their start (also Magnet Burst's, via "pick"),
--       s.ev.cabil_refused = { via, why }. Finishing Leap A316: its root y is his height while range 3 runs (1..63, DATA
--       sora_motion.bin: 66 cm at 24, 0 at 32, 150 at 64), then Fall from there; s.ev.rooty = { gfr, y }, s.ev.rooty_blocked at a
--       ceiling. Ranges 3 / 27, triggers 16 / 21 of the six motions (Abil.C_MOTIONS) need no other feature.
--     aircombo2 task 3 (only with input.airfinish, read per step as afOn; off = main): range 3 NO_GRAVITY in an air swing
--       (MI(s.atk, s.gfr).no_gravity, a <= gfr < b, EXE) holds the height: the step's dy = 0,
--       vel.y = 0, s.ev.hold; the air brake runs as on every air swing step. Every held step starts a new arc (h 0) here, so
--       after the range, the swing or the feature he falls from rest (EXE; until 2026-12-15 the old arc's clock
--       ran on and FallMax dropped him at once). Frame trigger 16 at
--       an air swing's END (-> fall): s.cmd_lock = its p1 (DISABLE_COMMAND_TIME, EXE case 0x10), s.ev.air_cmdlock
--       = { swing = name, lock = n } when n > 0; counted down in free frames, cleared in a non-free frame (the existing rule,
--       EXE). A Land cuts the swing before its end: no hold on the ground, no lock (Review Focus 5).
--     aircombo1 task 3: with input.aircombo, a swing whose motion has frame trigger 21 @ GFR 0 (A332 360) and a lock with an aim
--       snaps s.yaw / s.want_yaw toward the aim at the start (Attack.snap); s.ev.snap = { from, to }.
--     aircombo1 task 4: the root yaw of A332 / A333 (airattack) turns s.yaw / s.want_yaw (Attack.step_root, subtracted)
--       only with input.aircombo; off = these tracks are not read (no spin, as before). The Guard's row is never read.
--       Final review fix 4: the yaw they add is summed in state.spin_yaw (packed) and given back when the swing is cut
--       (Land, hit, wall rebound, new swing, mode change, feature off): Sora faces his body yaw again; the run-out keeps it.
--     Modes 'attack' (ground: root motion only, intent zeroed, the body keeps turning to want_yaw; a range 22 / 28
--       window with an aim turns toward it instead; range 29 = request.edge, no walk-off) and 'airattack' (the arc
--       restarts per swing, intent 0 = v x airBrake per step, Land cuts it, the end -> fall). state.atk = the swing's
--       motion name ("a300"), request.anim = state.atk in these modes. state.d74 / d75 = the combo counters, cmd_lock =
--       GFR the attack command stays refused after an unchained A300-A302 (+0xb94, Ref 14 #3), swing = +1 per start.
--     ev.swing_start (a new swing, also a chained one), ev.swing_end (the attack modes were left: end, Land, walk-off,
--       a hit). No free range in a swing: jump / roll are refused (Ref 7.1 / 15.7).
--   Guard (guard task 3; core/guard.lua, Params "Phase 4: Guard"):
--     input.guard_on = bool (kh2sora_feature_guard); the press is input.roll_pressed (Square / Shift): a roll first
--       (Roll.can_start: active stick), else the Guard when guard_on, the stick is neutral (Stick.speed 0), grounded (not
--       the take-off, not airborne, not the roll's air state) and in the same free range a roll needs (Roll.free).
--     input.guard_aim = { dx, dz, dist } | nil (fbguard, kh2sora_feature_guardface: the locked target, else the auto target, from Sora): he faces it on the start
--       step (ev.guard_turn = { from, to }), not within turnNear (our notes D-FB-2).
--     Mode 'guard' (slot 692, 60 GFR, no move, intent zeroed; free from 52: a stick / jump / roll / attack / a new Guard,
--       else idle at 60). Mode 'reflect' (slot 168, 70 GFR, free from 40, the same rules).
--     input.block = { seq, dir = {x, y} } (the server's block queue, BlockSeq / BlockDir; dir = the way the attack pushes
--       Sora on the KH ground plane: x, KH z) applied once per seq (state.block_done = the last seq taken), after the
--       hit, before the step's clock. state.block_result: "reflect" (in the Reflect's window GFR 0..40: repelled, no new
--       reaction), "invuln" (guard_inv > 0: no reaction), "window" (in the Guard, or with input.abil_a in a ground swing =
--       atkp 161's window in Flash Step, guesses2-ghidra 10: Reflect cut in at GFR 0 (it ends the swing), Sora faces
--       -dir, guard_inv = 80, the slide = KH2's push started at reflectSlide along dir: the same EXE /
--       EXE push as a hit's, with its ledge probe and its 1 cm/GFR stop), "late" (none of these: no reaction).
--     state.guard_inv = invulnerable KH frames left after a block (+0xD70), 2 per step in every mode; Loco.hit refuses
--       while > 0. Events: ev.guard_start, ev.guard_end (the guard modes were left: end, free, a hit, a walk-off),
--       ev.block. request.anim = "guard" / "reflect".
--   Wall (fx plan task 6; core/wallhit.lua): Loco.wall(state) -> bool, called by the glue between steps when a swing's blade
--     touched the world: modes 'wall' (A320, 60 GFR, the push 50 along -facing, free from 40 like the Reflect) and
--     'airwall' (A350, 40 GFR, the air hop-back, then Fall; no free range like the air flinch). request.anim = "wall" /
--     "airwall". d74 - 1 and state.connected as KH2's EXE.
--   Aerial Recovery (aerial recovery plan task 2; core/aerialrec.lua, Params "aerialRec*"; feature
--     kh2sora_feature_aerialrecovery AND kh2sora_ability_aerialrecovery -> input.aerialrec = bool):
--     a jump press in mode 'blow' at blow GFR >= 16 (AerialRec.gate, EXE; no buffer: a refused press is lost)
--     starts mode 'airrecover' (A212, slot 162; request.anim "airrecover"): a fresh 100 cm arc from the current height
--     (aerialRecH, the JUMP physics), horizontal v = the press step's stick world dir x aerialRecV (10 cm/GFR; 0 with no
--     stick), facing snaps to the stick (kept with none), the intent zeroed (air brake) while GFR < 24 (range 1), no root
--     motion. state.iframes = AerialRec.no_hit_left(gfr) (NO_HIT 0 <= GFR < 16, range 27); 0 once the mode is left (a Land
--     before 16 included). At GFR 30 -> Fall, then the normal Land. Jump / roll / Guard do nothing in it (no air jump,
--     no second recovery until a new blow); attack from GFR 24 (Combo: motion airrecover free_from 24) = the air combo.
--     A ceiling restarts the arc at h 0 and A212 plays on (as airattack, GUESS-light).
--     Final's E212 (range 3 from GFR 6, gen/final_combat.lua nograv) holds its height from there, then falls from rest.
--     Events: ev.airrec_start = the blow's GFR at the press (a number); ev.airrec_refused = "off" | "mode" | "early" when
--     the press came in blow / blowland / airflinch and did nothing (a blowland press from its free GFR 40 is the normal
--     jump: no refusal event).
--   Drive Forms (drive task 6; core/forms.lua, core/drive.lua; feature kh2sora_feature_drive -> input.drive_on). Off = main:
--     the queue is not read, no form, jump 185 / A003, Square = roll / Guard; every field below stays 0 / false.
--     Input (sh_move, Task 7): input.drive_on = bool, input.form_lv = { [form id] = 1..7 } (each DEFS lvCvar), input.drive = { seq, form }
--       (the server's queue head: DriveSeq / DriveReq), input.form_limits = { [form] = Forms.limits(form, set) } (R6).
--     State (packed, core/loco_pack.lua): s.form (0 base, 1 Valor), s.drive_done (the last queue seq taken = KS_drive_done,
--       R4), s.hjump (this jump is the High Jump, R5; s.jump_seq = "hjump" | "jump" mirrors it), s.drive_to (the form the
--       drive-in swaps to).
--     The form's numbers: P(k) = Forms.param(formP, k) or Params[k] (formP = s.form while input.drive_on, set at the top of
--       Loco.step and at every swap / revert): Valor walk 2 / run 12 / jump 235 / turn (DATA 03system pref prty moveset 2).
--       Combo data / motion ranges are the form's (Combo.set_data(d, form), core/combo.lua; ev.combo_nodata = form at the
--       entry when the form has none: the base data plays). Limits: input.form_limits[form] whatever input.aircombo is (R6;
--       none = Forms.limits(form) with no ability set). Combo ctx.jumpHeight = the jump height now (EXE).
--     Queue (once per seq: input.drive.seq ~= s.drive_done -> s.drive_done = seq; Review Focus 5): form > 0 with s.form 0,
--       also in the air (D-DF-4) -> mode 'drive' (A120 drivein, base slot 210; ev.drive_start = form; intent zeroed, no move, off the floor he hangs,
--       no walk-off: DATA P_EX100.mset slot 210 range 3 NO_GRAVITY over 0..159); at GFR Params driveSwap (40, GUESS: A120
--       return 40, Kairi sora_form.h:8) s.form = form, mode 'entry' (A121, the form's slot 215, AnimPick.length("entry",
--       form) GFR, DATA 6; ev.form_enter = form), then idle, off the floor fall from rest. s.iframes is held > 0 through drive / entry (DATA range 27 NO_HIT over all of A120 / A121) and is 0
--       once they are left. form == 0 in a form -> s.form = 0 at once, ev.revert = "queue" (the mode plays on with the
--       base data). Refused (the seq is still taken; ev.drive_refused): "pending" (in drive / entry), "form" (a Drive in a
--       form), "noform" (a Revert with none), "busy" (the take-off, a hurt motion before its range 14). The server clears
--       its pending spend on a refusal and resets the gauge on every revert: Drive.follow (core/drive.lua, R3).
--     input.drive_on false with s.form ~= 0 or in drive / entry -> s.form = 0, ev.revert = "off"; drive / entry -> idle, a
--       ground swing -> idle, an air swing -> fall (the form's motion would run on the base data), other modes go on.
--       input.drive_on false mid High Jump (base or form) -> s.hjump false, s.jump_seq "jump" (the arc goes on).
--       formP is 0 again at the end of every Loco.step (Loco.step_form() reads it; drive final fix).
--     input.lift (cm; ours, D-EM-4, the jump out of the water): with jump_pressed: the arc starts so far over his feet. Its clock starts before 0 and he
--       comes up to its start with its own first speed; request.still = the take-off meanwhile: the mover leaves him where he is
--     Jump: Forms.jump(s.form, input.form_lv, input.drive_on; input.hjump_off: level 0 in the base form, HUD H4) -> arc height + s.hjump; ev.jump_h = the height;
--       request.anim "hjump" in mode jump when s.hjump (B003 / slot 806, EXE).
--     Square (input.roll_pressed) in a form (Forms.DEFS[form]): stick active -> nothing when DEFS.roll == false (no slot
--       838 in P_EX100_BTLF.mset), ev.roll_refused = "form"; stick at rest -> the ptya row Id DEFS.square (Valor 11 = B330
--       a330, DATA 00battle ptya) through the swing start (Combo.entry, R7): its Jump > 0 = an air launch (Attack.start_air,
--       a new combo d74 = d75 = 1), in the roll's free range with no command lock (GUESS-light: the free gate only). No
--       Guard in a form.
--   Limit Form's commands (limit task 7; core/limit.lua has the chains and their sources):
--     Modes `limit` (on the floor: the motion's root only, as a ground swing) and `airlimit` (the JUMP physics, as an air swing);
--       request.anim = state.atk = "k4NN". Input: the Drive queue with form >= 16 (16 + the command) starts one in form 3, on the
--       floor in idle / walk / run / Land, else ev.limit_refused (sv_limit.lua gives the MP back); input.react_pressed = the
--       follow-up press. iframes = NO_HIT (range 27) left, nothing else. Jump, Square, Attack, spells and Drive wait; a hit, a
--       Revert and the feature's end cut it (ev.limit_end). No wall rebound (GUESS).
--     A form with guard = true (Limit): Square at rest = the Guard, with the form's window (1..35) and free frame (35); with roll =
--       true: the stick + Square = the Dodge Roll of input.form_roll_level (the form's own growth: project decision 5), never
--       input.roll_level. Loco.set_root(tbl, form): the form's own root tracks.
--   Items (items task 3): mode 'item' = A110 (DATA P_EX100.mset slot 38, 50 GFR): input.item = slot 1..8 of a use sh_items.lua's gate
--     let through -> ev.item_start = slot, or ev.item_refused = "air" | "busy" (the floor or the free range went in this step, or
--     another command took it). He stands still; from itemFreeFrom (range 2) the stick leaves and commands are taken. A hit, a
--     walk-off or a drive-in cuts it. What the item does is the server's (sv_items.lua): nothing here heals.
--     Loco.item_state(s) -> grounded, busy (busy = outside the free ranges of jump / roll / Guard, or under the command lock;
--     which commands KH2 takes an item in is GUESS).
--   Aerial Dodge (master task 4; growth 2, EXE = JUMP's jump command; DATA fmab AirDodgeHeight / AirDodgeSpeed):
--     Input: input.adodge_on = bool | nil (base Sora: kh2sora_feature_aerialdodge, in Master: kh2sora_feature_master; nil =
--       the feature is not there at all: no event either, main's ev list). Level = Forms.growth_level("aerialdodge", s.form,
--       input.form_lv, input.adodge_on) at the press: Master 1..4 by its LV, base = that - 1, other forms 0.
--     s.adodge_ok (packed; KH2 +0x124 bit 1, set by JUMP's enter EXE from a ground ACTION): true at a jump start
--       (EXE), a walk-off, a roll leaving the floor and a swing that launches him from the ground (GUESS: those routes into
--       JUMP are not traced); false at a dodge, a blow, an air flinch, a walk-off in a reaction (GUESS) and an Aerial
--       Recovery; true again on any Revert in the air, the feature going off too (PUBLIC khwiki Aerial_Dodge). An air wall
--       rebound (A350) leaves it as it is (GUESS: not traced).
--     A jump press in 'jump' from GFR 8 (DATA A003 / B003 range 1) or in 'fall', level >= 1 and adodge_ok -> mode 'adodge'
--       (A160, request.anim "a160", a cut in): a new arc of airDodgeHeight[level] from here, hvel = the stick's world dir x
--       airDodgeSpeed[level] (0 with the stick at rest), no release watch (a tap gets the full height), then jump's
--       rules: Fall 5 GFR before the apex, ceiling, Land. A160's range 1 starts at GFR 4: the intent is zeroed before it (the
--       air brake runs from the press step, as on a jump's launch step) and attack is refused before it.
--     ev.adodge = level; a press in jump / fall / adodge that did nothing: ev.adodge_refused = "off" (adodge_on false) |
--       "level" | "early" (jump GFR < 8, A160 GFR < 4) | "used".
--   Magic (magic task 7; core/magic.lua; the glue calls Loco.Magic.set_data(gen magic)); no input.magic = main:
--     Input: input.cast_slot = 1..8 (Magic.cast_slot's id, a press: this step only), input.magic = { on = kh2sora_feature_magic, level =
--       1..3, spells = Magic.shortcuts list, charging = MP Charge runs, mp }.
--     A press starts mode 'cast' (state.atk = the cast motion "m056".., GFR 0, swing + 1, the combo counted by Magic.gate) with
--       ev.cast_start = { spell, motion, fin, air, voice }, or is lost (no buffer): ev.cast_refused = Magic.refuse's why |
--       "lock" (the +0xb94 command lock) | "gate". Read after jump / roll / Guard and before the attack (GUESS-light order);
--       read on the step only, not on the frame between the steps (GUESS-light: up to 1 GFR late).
--     Ground: Sora stands (no intent, no root move) and is not held at ledges. Air: a new arc of magicJump (40 cm, EXE
--       EXE) from here with the horizontal speed kept under the air brake; range 3 holds the height (whatever
--       input.airfinish is), then he falls from there from rest (EXE). Land cuts the cast; a ceiling does not.
--     input.magic.two = kh2sora_feature_magic2: Magnet and Reflect too. input.nofinish (swings and spells) = Berserk Charge while MP Charge
--       runs (magic 2 task 6): no finisher; nil = main.
--     A cast frame of 0 (Reflect): the shot comes on the step of cast_start, ev.cast_shot.first = true.
--     The motion clock crossing Magic.cast_frame -> ev.cast_shot = { spell, motion, fin, air, lv }, once (the server pays and sends
--       the spell there). Blizzard's shot pushes Sora back: the hit push (EXE) with the magi row's +28 along
--       -facing (DATA BLIZZARD_x.mag trap_obj_hitback), so 50 = ~41 cm, the Lv1 finisher's 100 = ~90 cm, with its ledge probe.
--     Turns: ranges 28 (as a swing's) and 22 (Magic.turn_target) toward input.combo_ctx.aim, the aim of now (range 22 in KH2: the
--       press's target, D-MAG-14). Frame trigger 21 at the start, with a lock only, as a swing's (m062 / m065: 1 degree). Range 35 (Magic.window) is a combo window of the playing motion for swings and spells.
--     In a Drive Form (formmagic; input.magic.forms = kh2sora_feature_formmagic, else ev.cast_refused = "form"): his own cast motions (gen/magic.lua
--       forms + gen/<key>_combat.lua) with their root moves, whatever input.formroot is (DATA: Wisdom's, Master's), range 41 / 42 (the stick
--       moves him, his speed stays), range 3 on the ground (Master floats over an edge); ev.cast_shot.form, .shot = which of the motion's shots
--       (Final's Blizzard finisher: 1..5), .f = its cast frame. A Revert ends the cast: ev.cast_end = "revert"
--     ev.cast_end (once, when the cast is left) = "end" | "chain" (the next command) | "land" | "fall" (the floor went) | "hit" |
--       "form" (a drive-in) | "off" (the feature). A cast is not a swing: no ev.swing_start / swing_end.
--   Wisdom Form (wisdom task 5; the rows prtyAccel / prtyBrake / takeoff* / shoots of core/forms.lua, the motion fields move / keep of
--     gen/wisdom_combat.lua; every other form has none of them, so nothing changes there):
--     Momentum (range 42 + prty Accel > 0): idle / walk / run / Land / the take-off and the shots keep state.vel: stick held v = 0.85 v +
--       0.15 target, none (or the intent zeroed: Land GFR 0..11) v = 0.97 v per step (EXE). ev.carry = { v,
--       target } (cm/GFR). In the air: the base air rule (GUESS).
--     Range 41: the stick keeps moving (and, with no target in the turn window, turning) him during a shot. Range 3 of his air shot
--       holds the height whatever input.airfinish is. A form that shoots never uses base Sora's root tracks: Loco.set_root(tbl, form).
--   Quick Run (wisdom task 6; core/qrun.lua): input.qrun_on = kh2sora_feature_wisdom (nil / false = main's Square exactly), input.roll_down =
--     Square held now. Level = Forms.growth_level("quickrun", s.form, input.form_lv): Wisdom 1..4 by its LV, base one less, other forms 0.
--     Modes qrun (A150, until Square is up or the level's time is over) -> qrun_end (A151, 36 GFR) -> idle / walk / run; also out of a Dodge
--     Roll at GFR 10 with Square held. No command, no stick, no fall until qrun_end GFR 28 (then the ordinary walk-off).
--     ev.qrun_start = level, ev.qrun_end = "release" | "time" | "off".
--   Glide (final task 4; core/glide.lua; growth 3's Final branch): input.glide_on = kh2sora_feature_final (nil / false = main's air exactly),
--     input.roll_down = Square held now, world.floor_dist = cm from his feet to the floor below (nil = none found). Level =
--     Forms.growth_level("glide", s.form, input.form_lv): Final 1..4 by its LV, base one less, other forms 0.
--     Square PRESSED in a free frame of jump / fall / adodge / airrecover above the start height -> mode 'glide' (stick) or 'hover' (none); hover
--     with a stick -> glide, never back (EXE via Kairi). Both run until Square is up or the floor is near -> fall with the
--     speed kept, from rest downwards; an attack or Aerial Dodge press cuts them (range 1 AIR on every frame, DATA slots 820..834).
--     s.bank = "l" | "r" | nil (packed) -> request.anim "glide" / "glide_l" / "glide_r" / "hover".
--     ev.glide_start = level, ev.glide_end = "release" | "floor" | "off" | "land" | "hit" | "cmd".
--   A form's own motions (input.formroot = kh2sora_feature_formroot; our notes D-FR rows): root tracks
--     (Loco.set_root(gen <key>_combat root, form id)), turn / finisher windows, range 41, range 3 without input.airfinish, A303's rise.
--     Loco.own_form(form, on) -> does it play its own (a form that shoots or has ownMotions: always; another with no `root` in the build: never).
--   Onto the tram (core/leap.lua, D-TOWN-22): input.leap = { kind = 1 | 2, x, z = the way (KH axes, length 1), speed = cm/GFR } | nil: the reaction command he has pressed and is
--     offered (sh_towntram.lua). Taken on this step when KH2 lets him use a command, else lost. Modes leap / leapon until 5 GFR before the top, then fall: a jump like any other. ev.leap = kind
--   The skateboard (core/board.lua, its header): input.board | nil, s.board, the modes board_*; ev.board_*. All its rules are in there; it is called round everything else here.
--     Loco.drive_state(s) -> { grounded, free } for Drive.request_ok (Review Focus 1): free = idle / walk / run / Land.
local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end
local Roll
if include then
	Roll = include("kh2sora/core/roll.lua")
	assert(Roll, "kh2sora: roll.lua failed to load")
else
	Roll = require("kh2sora.core.roll")
end
local QRun
if include then
	QRun = include("kh2sora/core/qrun.lua")
	assert(QRun, "kh2sora: qrun.lua failed to load")
else
	QRun = require("kh2sora.core.qrun")
end
local Glide
if include then
	Glide = include("kh2sora/core/glide.lua")
	assert(Glide, "kh2sora: glide.lua failed to load")
else
	Glide = require("kh2sora.core.glide")
end
local Ledge
if include then
	Ledge = include("kh2sora/core/ledge.lua")
	assert(Ledge, "kh2sora: ledge.lua failed to load")
else
	Ledge = require("kh2sora.core.ledge")
end
local Hurt
if include then
	Hurt = include("kh2sora/core/hurt.lua")
	assert(Hurt, "kh2sora: hurt.lua failed to load")
else
	Hurt = require("kh2sora.core.hurt")
end
local Stick
if include then
	Stick = include("kh2sora/core/stick.lua")
	assert(Stick, "kh2sora: stick.lua failed to load")
else
	Stick = require("kh2sora.core.stick")
end
local Attack, Combo
if include then
	Attack = include("kh2sora/core/attack.lua")
	Combo = include("kh2sora/core/combo.lua")
	assert(Attack and Combo, "kh2sora: attack.lua / combo.lua failed to load")
else
	Attack = require("kh2sora.core.attack")
	Combo = require("kh2sora.core.combo")
end
local Guard
if include then
	Guard = include("kh2sora/core/guard.lua")
	assert(Guard, "kh2sora: guard.lua failed to load")
else
	Guard = require("kh2sora.core.guard")
end
local AerialRec
if include then
	AerialRec = include("kh2sora/core/aerialrec.lua")
	assert(AerialRec, "kh2sora: aerialrec.lua failed to load")
else
	AerialRec = require("kh2sora.core.aerialrec")
end
local Abil -- abilities_a task 2: the ground stat ids (Abil.ground_stats)
if include then
	Abil = include("kh2sora/core/abil.lua")
	assert(Abil, "kh2sora: abil.lua failed to load")
else
	Abil = require("kh2sora.core.abil")
end
local Forms, AnimPick
if include then
	Forms = include("kh2sora/core/forms.lua")
	AnimPick = include("kh2sora/core/animpick.lua")
	assert(Forms and AnimPick, "kh2sora: forms.lua / animpick.lua failed to load")
else
	Forms = require("kh2sora.core.forms")
	AnimPick = require("kh2sora.core.animpick")
end

local Magic
if include then
	Magic = include("kh2sora/core/magic.lua")
	assert(Magic, "kh2sora: magic.lua failed to load")
else
	Magic = require("kh2sora.core.magic")
end

-- limit task 7: the Limit commands (core/limit.lua: their chain, follow-ups, NO_HIT); modes limit (on the floor) / airlimit (JUMP physics)
local Limit
if include then
	Limit = include("kh2sora/core/limit.lua")
	assert(Limit, "kh2sora: limit.lua failed to load")
else
	Limit = require("kh2sora.core.limit")
end
local LIMIT = Limit.MODES
local Board -- the skateboard (core/board.lua), round the whole step (the end of this file)
if include then
	Board = include("kh2sora/core/board.lua")
	assert(Board, "kh2sora: board.lua failed to load")
else
	Board = require("kh2sora.core.board")
end

local PI = math.pi
local sin, cos, sqrt, atan2 = math.sin, math.cos, math.sqrt, math.atan2

local Loco = {}
-- The Combo instance Loco reads (phase 3 task 8): under GMod every include() runs the file again and returns a NEW table,
-- so the glue must call Loco.Combo.set_data(gen combat), not set_data on its own include of combo.lua.
Loco.Combo = Combo
-- drive task 6: the AnimPick instance Loco reads the entry's length from (Loco.AnimPick.set_form(form, gen/forms rows))
Loco.AnimPick = AnimPick
-- magic task 7: the Magic instance Loco reads (Loco.Magic.set_data(gen magic))
Loco.Limit = Limit -- limit task 9: sh_move.lua
Loco.Magic = Magic
Magic.set_combo(Combo) -- (its command gate reads the same data)

-- drive task 6: the form whose numbers / data this step uses (0 = base): s.form while input.drive_on (Loco.step)
local formP = 0
-- formroot (input.formroot = kh2sora_feature_formroot; set next to formP in Loco.step): a form plays its own root tracks, turn
-- windows, finisher windows and range 41 (gen/<key>_combat.lua root / turnx / fins / move, Loco.set_root(tbl, form)); false, or a
-- build without `root` = before: base Sora's tracks. A form that shoots (Wisdom) or has ownMotions (Final) always does. formroot = form id -> its tracks
local rootOn = false
local formroot = {}
function Loco.own_form(form, on) -- sh_move.lua asks the same for the turn window's hold
	local d = form and form ~= 0 and Forms.DEFS[form] or nil
	return d ~= nil and (d.shoots == true or d.ownMotions == true or (on and formroot[form] ~= nil)) or false
end
local function own()
	return Loco.own_form(formP, rootOn)
end
-- a number of the form; his own plyr row (Forms.DEFS plyrOwn) only with his own motions: an older build is as the switch at 0
function Loco.own_param(form, key, on)
	return Forms.param(form, key, Loco.own_form(form, on))
end
-- the motion's ranges in the form's data (core/combo.lua)
local function MI(name, gfr)
	return Combo.motion_info(name, gfr, formP, own())
end

-- the wall rebound he is in by the form's own row (frames, free_from, cmdlock, nograv); nil = base Sora's numbers (Params)
local function wall_row(s)
	return Loco.own_form(s.form, rootOn) and Combo.motion_row(s.mode, s.form) or nil
end
local NOROW = {}
Roll.wall_row = wall_row -- Roll.guard_free: its free range

-- The motions the SERVER's build has a length for, networked by the glue ("kh2sora_motions:<form>"): ",a300,...,entry=54,".
-- A client reads them (Loco.set_server_motions(function(form) -> string | nil)), so both realms refuse the same swings
-- (Combo.can_end) and leave the entry on the same step, also when only one of them lacks the data.
-- state.ev.nomotion = the motion refused, or cut because its end can't come (the glue logs each once).
-- Every other mode ends by Params or by the world (roll, Guard, Reflect, wall, flinches, blow, land, A212, drive).
-- A new mode that waits for a gen motion's length needs the same: refuse it at the start, end it when the length is gone.
local server_motions = nil
function Loco.set_server_motions(fn)
	server_motions = fn
	Combo.set_server_motions(fn)
end
local LIST_MAX = 511 -- a networked string's limit (PUBLIC, GMod wiki SetGlobal2String)
function Loco.motion_list(form)
	return Combo.motion_list(form) .. string.format("entry=%g,", AnimPick.length("entry", form))
end
-- the list cut into strings that fit, and put together again: get(i) = part i | "" ; nil while one is not here yet (a client then
-- refuses nothing, the server's state decides). "entry=" is the list's end. (mixmp: 518 characters since the cast motions: never sent)
function Loco.motion_parts(form)
	local l, out = Loco.motion_list(form), {}
	for i = 1, #l, LIST_MAX do out[#out + 1] = l:sub(i, i + LIST_MAX - 1) end
	return out
end
function Loco.motion_join(get)
	local l = ""
	for i = 1, 9 do
		local p = get(i)
		if p == nil or p == "" then return nil end
		l = l .. p
		if #p < LIST_MAX or l:find(",entry=[%d%.]+,$") then return l:find(",entry=[%d%.]+,$") and l or nil end
	end
	return nil
end
local function entry_len(form)
	local l = server_motions and server_motions(form or 0)
	return l and tonumber(string.match(l, ",entry=([%d%.]+),")) or AnimPick.length("entry", form)
end

-- The root-motion table (gen/rootmotion.lua; the glue passes it). Only the `roll` track is used: { z = {[0]=0, ...} }.
local rollroot = nil
local atkroot = nil -- the whole table: the attack tracks by motion name ("a300" ...)
function Loco.set_root(tbl, form)
	if form and form ~= 0 then
		formroot[form] = tbl
		return
	end
	rollroot = tbl and tbl.roll or nil
	atkroot = tbl
end
-- aircombo1 task 4: the yaw-only root tracks (A332 / A333: KH2's root yaw curve, no position; DATA P_EX100.mset slots
-- 732 / 736 via the bake) turn Sora only with kh2sora_feature_aircombo. spinOn = input.aircombo of the step running (set
-- at the top of Loco.step); off = no track for these names (yaw untouched, the old path). The Guard (A322, slot 692) has
-- a yaw-only row in the bake too (0 -> -2 pi -> 0) but is never read: its runtime application in KH2 is not traced
-- (EXE is documented for the finishers only) and the user ruled vanilla's Guard does not spin (s7).
local SPIN = { a332 = true, a333 = true }
local spinOn = false
-- aircombo2 task 3: afOn = input.airfinish of the step running (set next to spinOn in Loco.step): the range 3 hold (move)
-- and the trigger 16 lock at an air swing's end (pre)
local afOn = false
local cOn = false -- abilities_c task 3: input.abil_c of the step running, base form only
-- one of stage C's swings playing with the feature on: its own ranges and triggers count whatever the other features are
local function cswing(name)
	return cOn and Abil.C_MOTIONS[name] == true
end
local function root_of(name)
	if own() then -- a motion without a track has no root, never base Sora's
		return name and formroot[formP] and formroot[formP][name] or nil
	end
	-- limit task 7: a form with ownRoot (Limit) uses its own tracks with kh2sora_feature_formroot 0 too; a name its table lacks: base Sora's
	-- (Limit's A332 moves him ~200 cm: never hidden by base Sora's SPIN rule)
	local d = formP ~= 0 and Forms.DEFS[formP] or nil
	local fr = name ~= nil and d and d.ownRoot and formroot[formP] or nil
	if fr and fr[name] then
		return fr[name]
	end
	if not atkroot or name == nil then
		return nil
	end
	if SPIN[name] and not spinOn then
		return nil
	end
	return atkroot[name]
end
-- final review fix 4 (aircombo1): EXE draws body yaw + pi - the PLAYING motion's root yaw at its frame, so
-- the root yaw is a term of A332 / A333 while they play, not a turn of the body. Loco folds it into s.yaw step by step
-- (step_root) and keeps the sum in state.spin_yaw (packed); when the SPIN swing is cut (Land, a hit, a wall rebound, a
-- new swing, any mode change, the feature going off) the sum is given back: Sora faces his body yaw again. The run-out
-- to Fall (its last frame) keeps the yaw as before (A333 ends at 2 pi, A332 near 0: the same facing).
local function spin_rewind(s)
	local a = s.spin_yaw or 0
	if a ~= 0 then
		s.yaw = Loco.wrap(s.yaw + a)
		s.want_yaw = Loco.wrap(s.want_yaw + a)
	end
	s.spin_yaw = 0
end
-- the swing's root step (attack / airattack): step_root, summing the applied root yaw of a SPIN swing
local function atk_root(s, a, b)
	local root = root_of(s.atk)
	local rx, rz, dyaw, dy = Attack.step_root(s, root, a, b)
	-- (a form's own track: no give-back on a cut, EXE has none: the turn is in the body yaw)
	if root and (SPIN[s.atk] and not own() or LIMIT[s.mode]) and dyaw ~= 0 then
		s.spin_yaw = (s.spin_yaw or 0) + dyaw
	end
	return rx, rz, dy
end

local function P(k)
	if formP ~= 0 then
		local v = Loco.own_param(formP, k, rootOn)
		if v ~= nil then return v end
	end
	return Params[k].value
end

-- KH2's intent speed for a stick read (Stick.speed with the form's prty WalkSpeed / RunSpeed, EXE)
-- wisdom task 5: range 42 KEEP_MOMENTUM with a prty Accel > 0 (Wisdom; base / Valor / Master: 0 = the old instant speed). The loco
-- motions have the range over their whole length, the jump over its take-off (DATA P_EX100_MAGF.mset slots 0 / 4 / 8 / 22 / 14), so a
-- client without the form's tables glides the same
-- final task 3: the GFR ranges of a form's take-off / Land / Aerial Recovery (Forms.DEFS moveIn / lockTurn; Final only)
local function mode_row(s, key)
	local d = formP ~= 0 and Forms.DEFS[formP] or nil
	local r = d and d[key] and d[key][s.mode]
	return r and s.gfr >= r[1] and s.gfr < r[2] and r or nil -- a <= GFR < b (EXE)
end
local KEEP_MODES = { idle = true, walk = true, run = true, land = true }
local function keeps_at(name, gfr)
	return P("prtyAccel") > 0 and name ~= nil and MI(name, gfr).keep == true
end
local function keeps(s)
	if P("prtyAccel") <= 0 then return false end
	if s.mode == "jump" and mode_row(s, "moveIn") then return false end
	if KEEP_MODES[s.mode] or (s.mode == "jump" and s.takeoff > 0) then return true end
	return (s.mode == "attack" or s.mode == "cast" and not Magic.is_air(s.atk)) and keeps_at(s.atk, s.gfr)
end
-- one 2-GFR step of it (EXE via PHYS_REF 1.2): stick v = a v + (1 - a) target, no stick v = b v
local function glide(s, speed, dx, dz)
	local v = s.vel
	if speed > 0 then
		local a = P("prtyAccel")
		v.x, v.z = a * v.x + (1 - a) * dx * speed, a * v.z + (1 - a) * dz * speed
	else
		local b = P("prtyBrake")
		v.x, v.z = b * v.x, b * v.z
	end
	s.ev.carry = { v = sqrt(v.x * v.x + v.z * v.z), target = speed }
end

local function intent_speed(stick)
	if not stick then return 0 end
	if stick.run then return P("runSpeed") elseif stick.walk then return P("walkSpeed") end
	return 0
end

-- kairiphys.cpp 66-70
function Loco.wrap(a)
	while a > PI do
		a = a - 2 * PI
	end
	while a < -PI do
		a = a + 2 * PI
	end
	return a
end

-- kairiphys.cpp 71-74: at most `rate` toward `want`, the short way.
function Loco.step_turn(face, want, rate)
	local d = Loco.wrap(want - face)
	if d > rate then
		d = rate
	elseif d < -rate then
		d = -rate
	end
	return Loco.wrap(face + d)
end

-- Apex time T = sqrt(2h / G) GFR (EXE; ref 2.2 line 202; physics_jump.cpp 14).
function Loco.apex_gfr(h)
	return h > 0 and sqrt(2 * h / P("gravity")) or 0
end

-- KH2's jump height at arc time t (EXE; kairiphys.cpp 75-82). a = {h, apex, base}.
function Loco.arc_at(a, t)
	if a.apex <= t then
		local u = t - a.apex
		return a.base + a.h - P("gravity") * u * u * 0.5
	end
	if t < 0 then return a.base + t * a.h * PI * PI / (4 * a.apex) end -- (input.lift) before its start: a straight line with its first speed
	local f = a.apex > 0 and t / a.apex or t
	return a.base + a.h * sin(sin(f * PI * 0.5) * PI * 0.5)
end

-- A new arc of height h from height y, clock 0 (kairiphys.cpp 14-16 arc, 17-21 enter_jump's base).
local function arc_start(s, h, y)
	s.arc = { h = h, apex = Loco.apex_gfr(h), base = y }
	s.air = 0
end

-- the swing modes (phase 3 task 4)
-- (cast, magic task 7: a spell's motion; the swings' rules for the clock, the gate, the turns and the lock)
local ATK = { attack = true, airattack = true, cast = true, limit = true, airlimit = true } -- limit task 7
-- a cast motion on the ground / in the air (state.atk decides)
local function cast_air(s) return s.mode == "cast" and Magic.is_air(s.atk) end
local function cast_ground(s) return s.mode == "cast" and not Magic.is_air(s.atk) end
-- formmagic: a form's ground cast ; the root move of a form's cast over [a, b] (DATA; base Sora's casts have none)
local function cast_form(s) return formP ~= 0 and cast_ground(s) end
local function cast_root(s, a, b)
	local t = formP ~= 0 and formroot[formP]
	return Attack.step_root(s, t and t[s.atk] or nil, a, b)
end
local CAST_END = { land = "land", drive = "form" } -- the mode it is left for -> ev.cast_end; else "end" / "fall"
-- drive task 6: the drive-in and the form's entry (no command, no move, no walk-off)
local DRIVE = { drive = true, entry = true }

-- the mode start counter after one more start (sound plan fix wave): every mode start, a change or a restart of the
-- same mode (a re-hit flinch, a new roll, a new swing), moves it, so cl_sound.lua keys motion instances on it exactly
-- (no ModeGFR heuristic). Wraps in 16 bits (an Int NetworkVar holds it; only a change is read).
function Loco.next_seq(s)
	return ((s.mseq or 0) + 1) % 65536
end

local function set_mode(s, m)
	if s.mode ~= m then
		if ATK[s.mode] then -- leaving a swing (its end, Land, a walk-off): ev.swing_end
			spin_rewind(s) -- a cut SPIN swing gives its root yaw back (the run-out cleared it first)
			if s.mode == "cast" then
				s.ev.cast_end = s.ev.cast_end or CAST_END[m] or "end"
			elseif LIMIT[s.mode] then
				s.ev.limit_end = s.ev.limit_end or (m == "land" and "land") or (m == "fall" and "fall") or "done"
				s.d74, s.d75 = 0, 0
			else
				s.ev.swing_end = true
			end
			s.atk = nil
		end
		s.mode, s.gfr = m, 0
		s.mseq = Loco.next_seq(s)
		s.anim = nil
	end
end


-- the modes a hit puts Sora in: no stick, no steering, no new actions until their free range
local HURT = { flinch = true, airflinch = true, blow = true, blowland = true, airwall = true }
-- the Guard's modes (guard task 3): no stick, no move, no new actions until their free frame
local GUARD = { guard = true, reflect = true }
-- the modes with the Guard's rules (no stick, no move but the push, no command before the free frame): the Guard, the
-- Reflect and the ground wall rebound A320 (fx plan task 6; Roll.guard_free has the free frames)
-- (and Quick Run, wisdom task 6: A150 / A151 have range 14 only, so no command and no stick until A151's end; it moves by its own rule)
-- and KH2's item use A110 (items task 3)
local FREEZE = { guard = true, reflect = true, wall = true, qrun = true, qrun_end = true, item = true }

-- The JUMP ACTION (kairiphys Act::Jump): after the take-off, or falling. An air swing and the Aerial Recovery (A212) run
-- the JUMP physics too.
local function airborne(s)
	return s.mode == "fall" or s.mode == "airflinch" or s.mode == "airwall" or s.mode == "airattack"
		or s.mode == "airrecover" or s.mode == "adodge" or Glide.MODES[s.mode] or (s.mode == "jump" and s.takeoff <= 0) or cast_air(s) or s.mode == "airlimit"
end

-- the modes a jump press may be an Aerial Recovery press in (the rest of the gate is AerialRec.gate)
local RECOVER_FROM = { blow = true, blowland = true, airflinch = true }

-- A320's ALLOW_COMBO (fx plan task 6 fix round 1): mode wall from its combo_from frame (DATA gen/combat.lua motion wall, 16)
local function wall_combo(s, gfr)
	return s.mode == "wall" and MI("wall", gfr).allow_combo
end

-- the motion playing, as Combo names it (gen/combat.lua keys): the swing, the hurt motion, else the mode
-- aircombo1 task 3: frame trigger 21 TURN_TO_LOCK @ GFR 0 (A332 360), read right after a swing starts: faces the lock
-- (c.aim is the lock's whenever c.lock is set). No lock = no snap (GUESS, see Attack.snap). Both features off = no snap.
local function snap_start(s, input, c)
	if not (input.aircombo or input.airfinish or cswing(s.atk) or s.mode == "cast" or formP == Limit.FORM) or c.lock == nil or not c.aim then return end -- aircombo2 task 2: or airfinish
	local deg = MI(s.atk, 0).snap
	if not deg or (c.aim.dx * c.aim.dx + c.aim.dz * c.aim.dz) < 1e-6 then return end
	local old = s.yaw
	local y = Attack.snap(s, deg, atan2(c.aim.dx, c.aim.dz))
	s.yaw, s.want_yaw = y, y
	s.ev.snap = { from = old, to = y }
end

local function cur_motion(s)
	if ATK[s.mode] then
		return s.atk
	elseif HURT[s.mode] then
		return s.anim
	elseif s.mode == "adodge" then
		return "a160" -- master task 4: A160 (slot 810)
	elseif Glide.MODES[s.mode] then
		return "fall" -- final task 4: the glide motions have Fall's ranges (1 AIR all along), so no row of their own is needed
	end
	return s.mode
end

-- a reaction, the Guard / Reflect and the wall rebound take no command before their free frame (guard task 3)
local function hurt_takes(s)
	if FREEZE[s.mode] and not Roll.guard_free(s) then return false end
	return not HURT[s.mode] or (s.mode == "flinch" and s.gfr >= P("flinchFreeFrom"))
		or (s.mode == "blowland" and s.gfr >= P("blowLandFreeFrom"))
end

-- range 29 NO_FALL_OFF on the swing's current GFR (Ref 7.1 / 16.5)
local function no_fall_off(s)
	return (s.mode == "attack" or s.mode == "limit") and MI(s.atk, s.gfr).no_fall_off
end

-- formroot: a ground swing with range 3 NO_GRAVITY in a form's own data (Valor's A303 from GFR 63): its root's rise is the only
-- height it gets, and nothing makes him leave the ground action (EXE)
-- (and base Sora's Finishing Leap, the one base swing with a root y: abilities_c task 3)
local function rises(s)
	return s.mode == "attack" and (own() or s.atk == "a316" and cswing(s.atk))
end
local function floats(s)
	return (rises(s) or cast_form(s)) and MI(s.atk, s.gfr).no_gravity
end
-- anti: the same for the floor test after a step: KH2 tests every frame, so the step's last frame decides too. Range 3 of Anti's dash
-- F322 begins at GFR 2 (DATA 2..107), inside the first step (0, then 2), and the root lifts him in that step already
local function floated(s)
	if floats(s) then return true end
	local f = (rises(s) or cast_form(s)) and Loco.span_frames(s)
	return f and MI(s.atk, f[#f]).no_gravity
end
-- he is off the floor in it (world.on_ground of the last move; set in Loco.step)
local offGround = false
local function lifted(s)
	return offGround and (rises(s) or cast_form(s))
end

-- Walk / run motion pick: run when speed >= (Walk + Run) / 2 (EXE; kairiphys.cpp 41).
local function loco_mode(speed)
	if speed <= 0 then
		return "idle"
	end
	return speed < (P("walkSpeed") + P("runSpeed")) / 2 and "walk" or "run"
end

function Loco.new(yaw)
	return {
		mode = "idle",
		gfr = 0,
		vel = { x = 0, y = 0, z = 0 },
		yaw = yaw or 0,
		gun_face = yaw or 0, -- weapons task 4: the drawn facing with a gun (input.aim_yaw); = yaw without an aim
		ev = {},
		-- internal
		want_yaw = yaw or 0, -- KH2's wanted yaw +0x7a8, kept after the stick (EXE)
		y = 0, -- height summed from the world's got_dz (the arc is a height: the step asks arc - where he is)
		arc = { h = 0, apex = 0, base = 0 },
		air = 0, -- arc clock, GFR
		takeoff = 0, -- GFR left before the arc starts (A003 frame trigger 0)
		hvel = { x = 0, z = 0 }, -- launch velocity, fixed at the press
		held = false, -- jump hold watch (bits 16 / 17) and release (bit 18): EXE
		released = false,
		no_steer = 0, -- air steps with the intent zeroed after the launch (A003 GFR 4..7)
		spin_yaw = 0, -- final review fix 4: the root yaw A332 / A333 have folded into yaw so far (rad, subtracted; spin_rewind)
		land_age = -1, -- steps since the touchdown (Land GFR = 2 x (land_age - 1)), -1 = none
		last_drop = 0, -- the last grounded step's drop (cm), for the walk-off's vertical speed
		ceiling_hit = false,
		blow_air = false, -- the blow's hit came in the air: its first step needs a world too (not packed)
		iframes = 0, -- invulnerable GFR left (Dodge Roll; the hurt rules read it), counts down 2 per step in every mode
		carry = { x = 0, z = 0 }, -- the air roll's capped horizontal carry, cm/GFR (Ref 6.2)
		roll_air = false, -- the roll's floor is gone (GFR 0..34): an h = 0 fall arc runs under the root motion
		-- hurt (Task 4)
		anim = nil, -- the hurt motion name while in a hurt mode
		hfront = false, hlow = false, -- the hit came from the front / was a low hit (picks the motion)
		push = { v = 0, total = 0, frames = 0 }, -- the hit push (Hurt.push_step); v = 0 = none
		pdir = { x = 0, z = 0 }, -- its direction
		blow = { vxz = 0, vy = 0, minxz = 0, x = 0, y = 0, frames = 0 }, -- the blow's velocities
		bdir = { x = 0, z = 0 }, -- the blow's direction
		-- attacks (phase 3 task 4)
		atk = nil, -- the swing's motion name ("a300" ...) in the attack modes
		d74 = 0, d75 = 0, -- the combo counters (status +0xd74 / +0xd75; core/combo.lua)
		cmd_lock = 0, -- GFR the attack command is refused (+0xb94; frame trigger 16 of A300-A302)
		connected = false, -- this swing connected (+0x120 bit 25)
		swing = 0, -- +1 per swing start
		-- guard (guard task 3)
		guard_inv = 0, -- invulnerable KH frames left after a block (+0xD70, EXE)
		block_done = 0, -- the last block seq taken (input.block.seq)
		mseq = 0, -- sound plan fix wave: +1 per mode start (a change or a restart: Loco.next_seq), so a client sees every
		          -- restart of a motion (a re-hit flinch at GFR 1) that ModeGFR alone cannot show (cl_sound.lua instance key)
		-- drive task 6 (header "Drive Forms")
		form = 0, drive_done = 0, hjump = false, jump_seq = "jump", drive_to = 0,
		bank = nil, -- final task 4: the glide leans "l" / "r"
		adodge_ok = false, -- master task 4: this airtime may Aerial Dodge (KH2 +0x124 bit 1)
	}
end

local function leave_ground(s)
	-- Walk-off: no floor -> the leave-ground runs on this (the next) step, no coyote step (EXE). The
	-- move carries on, capped at 8 cm/GFR (EXE); the fall is an h = 0 arc started at airtime vy / G, so
	-- it continues the last grounded step's downward speed (+0xa3c). kairiphys.cpp 183-201 (vanilla walkoff).
	local cap = P("walkoffCarryMax")
	local v = sqrt(s.vel.x * s.vel.x + s.vel.z * s.vel.z)
	if v > cap then
		s.vel.x, s.vel.z = s.vel.x * cap / v, s.vel.z * cap / v
	end
	arc_start(s, 0, s.y)
	if s.last_drop > 0 then
		local G = P("gravity")
		s.air = s.last_drop / P("physStep") / G
		s.arc.base = s.y + 0.5 * G * s.air * s.air
	end
	s.held, s.released = false, false
	s.land_age = -1
	s.roll_air = false
	-- a reaction that slides off an edge has no dodge (GUESS, master review: KH2 sets its bit when JUMP is entered from a
	-- ground ACTION, EXE; that a walk-off enters it, and from which ACTIONs, is not traced)
	s.adodge_ok = not HURT[s.mode]
	set_mode(s, "fall")
	s.ev.walkoff = true
end

-- ---------------------------------------------------------------- 1. the last move's result (kairiphys collide)
-- On a floor and not moving up (KH2 EXE). A step that asked to go down is a landing also when the floor lifted him: up a slope
-- the slide gives got > 0 step after step, and he kept falling until he turned round (player report s10)
local function touched_down(w, got, req) return w.on_ground and (got <= 0 or req < 0) end
local function collide(s, w)
	local got, req = w.got_dz or 0, w.req_dz or 0
	s.y = s.y + got
	if s.mode == "roll" then
		-- Dodge Roll: floor gone inside GFR 0..34 = the roll goes on in the air (no walk-off, landing = no Land); from
		-- 34 on a missing floor is an ordinary walk-off (Ref 6.2)
		if w.on_ground == false then
			if s.gfr < P("rollKeepEnd") then
				if not s.roll_air then
					s.roll_air = true
					s.adodge_ok = true -- GUESS: as a walk-off (the roll is a ground ACTION; its route into JUMP is not traced)
					arc_start(s, 0, s.y)
					-- leaves the ground: v = the last frame move capped at 8 cm/GFR (Ref 6.2; EXE, as the walk-off)
					local cap = P("walkoffCarryMax")
					local cx, cz = s.vel.x, s.vel.z
					local v = sqrt(cx * cx + cz * cz)
					if v > cap then
						cx, cz = cx * cap / v, cz * cap / v
					end
					s.carry.x, s.carry.z = cx, cz
				end
				return
			end
		else
			-- the floor is back: the air state ends (also on a step-up, got > 0); no Land inside 0..34
			s.roll_air = false
			s.last_drop = got < 0 and -got or 0 -- the walk-off after GFR 34 continues this drop
			return
		end
	end
	if s.mode == "blow" then
		-- landing: the floor test passed while falling (vy < 0 keeps the take-off step from landing at once)
		if touched_down(w, got, req) and s.blow.vy < 0 then
			s.ev.landed = true
			set_mode(s, "blowland")
			s.anim = Hurt.anim("blowland", s.hfront, s.hlow)
			s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
			s.land_age = -1
		end
		return
	end
	if airborne(s) then
		-- Ceiling: a rising step got < CeilingStop of its request (EXE, DATA sstm; kairiphys.cpp 128).
		s.ceiling_hit = req > 0 and got / req < P("ceilingStop")
		-- Landing: the floor test passed and the step's vertical result is not upward (EXE;
		-- ref 5 line 350). Land (A005) always, not by height or speed; the ACTION goes back to IDLE.
		if touched_down(w, got, req) and s.mode == "airlimit" and Limit.keeps_air(Combo.row(s.atk, formP), s.gfr) then
			s.ev.landed = true
			s.mode = "limit" -- range 49: the same motion goes on, on the floor (limit task 7)
			s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
			s.ceiling_hit, s.last_drop = false, 0
			return
		end
		if touched_down(w, got, req) and formP == 0 and Attack.carries(s) and (s.atk == "a321" or s.arc.h == 0) then -- (a342: only when he followed, its own launch has a height)
			arc_start(s, 0, s.y) -- (ours, Attack.carry: the floor does not take the slam from him)
			s.vel.y = 0
			return
		end
		if touched_down(w, got, req) then
			s.ev.landed = true
			set_mode(s, "land")
			-- the first Land step (next, in pre) is Land GFR 0: the touchdown frame is not part of Land (see the top)
			s.gfr = -P("physStep")
			s.land_age = 0
			s.held, s.released, s.no_steer, s.ceiling_hit = false, false, 0, false
			s.vel.y = 0
		end
		return
	end
	-- on the ground (idle / walk / run / land / the take-off)
	-- (a swing in range 29 NO_FALL_OFF never walks off: EXE tests the range, Ref 16.5)
	-- (drive / entry: A120's range 3 NO_GRAVITY over its whole length, DATA P_EX100.mset slot 210: no walk-off; the entry
	-- too, GUESS-light)
	if w.on_ground == false and s.takeoff <= 0 and not no_fall_off(s) and not floated(s) and not DRIVE[s.mode]
		and not QRun.hold(s) then -- Quick Run over an edge keeps its height (wisdom task 6; DATA slots 814 / 818 range 3)
		if s.mode == "cast" then s.ev.cast_end = "fall" end
		leave_ground(s)
		return
	end
	if req > 0 and got < req - 0.5 and rises(s) then s.ev.rooty_blocked = true end -- abilities_c: a ceiling over Finishing Leap
	-- grounded: the drop of the step just made (kairiphys.cpp 503 lastDrop)
	s.last_drop = got < 0 and -got or 0
end

-- ---------------------------------------------------------------- Guard (guard task 3)
-- Square with a neutral stick, grounded, in a roll's free range (KH2 ptya Id 11 = standing still; Dusklight guard.hpp)
local function guard_can_start(s, input)
	if not input.guard_on then
		return false
	end
	if input.stick and Stick.speed(input.stick) > 0 then
		return false
	end
	if s.takeoff > 0 or s.roll_air or airborne(s) then
		return false
	end
	return Roll.free(s)
end

local function guard_start(s, input)
	s.mode, s.gfr, s.anim = "guard", 0, nil
	s.mseq = Loco.next_seq(s) -- a new Guard (also a restart at its free frame) is a new motion instance (sound)
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	s.push.v = 0 -- a Guard out of a flinch leaves its push
	s.roll_air = false
	s.land_age, s.takeoff, s.no_steer = -1, 0, 0
	s.held, s.released, s.ceiling_hit = false, false, false
	s.ev.guard_start = true
	-- fbguard: frame trigger 21 @0 (Params guardTurnDeg): he faces his target at once
	local aim = input.guard_aim
	if aim and aim.dist > P("turnNear") then
		local from = s.yaw
		s.yaw = Attack.snap(s, P("guardTurnDeg"), atan2(aim.dx, aim.dz))
		s.want_yaw = s.yaw
		s.ev.guard_turn = { from = from, to = s.yaw }
	end
end

-- input.block (the server judged a block): -> "reflect" | "invuln" | "window" | "late" (Loco header "Guard")
-- abil_a: a block may also cut a ground swing (the server queues one only for an atkp 161 window, core/guard.lua ROWS)
local function apply_block(s, b, abil_a)
	s.block_done = b.seq
	local dx, dz = 0, 0
	if b.dir then
		dx, dz = b.dir.x or 0, b.dir.y or 0
	end
	local l = sqrt(dx * dx + dz * dz)
	if l > 1e-9 then
		dx, dz = dx / l, dz / l
	else
		dx, dz = -sin(s.yaw), -cos(s.yaw) -- no direction: from straight ahead
	end
	-- a hit in the Reflect's window is repelled with no new reaction (atkp 162 RefactSelf 2: no restart, no new 80)
	if s.mode == "reflect" and s.gfr ~= nil and Guard.window("reflect", s.gfr) then
		return "reflect"
	end
	local swing = abil_a and s.mode == "attack"
	if s.mode ~= "guard" and not swing then
		return (s.guard_inv or 0) > 0 and "invuln" or "late" -- the Guard was already left (a hit replaced it): the server blocked, nothing plays
	end
	-- (frames left of an earlier 80 do not matter: EXE asks nothing about +0xD70 and sets it to 80 again)
	-- EXE: face the attack (EXE), the push (EXE power 200 x 0.1, decay EXE), motion 42 =
	-- slot 168 cut in, +0xD70 = 80. GFR -physStep: the step's clock makes it Reflect GFR 0 (as Land, the top of the file)
	if swing then -- the swing ends as a hit ends it (Loco.hit)
		spin_rewind(s)
		s.atk = nil
		s.ev.swing_end = true
		s.held, s.released, s.takeoff, s.no_steer, s.land_age = false, false, 0, 0, -1
		s.roll_air, s.ceiling_hit = false, false
	end
	s.mode, s.gfr, s.anim = "reflect", -P("physStep"), nil
	s.mseq = Loco.next_seq(s) -- the Reflect cut in: a new motion instance (sound)
	s.yaw = atan2(-dx, -dz)
	s.want_yaw = s.yaw
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	s.push = { v = P("reflectSlide"), total = 0, frames = 0 }
	s.pdir = { x = dx, z = dz }
	s.guard_inv = P("guardInvuln")
	return "window"
end

-- D4: the motion clock at the next step: a motion at its GFR 0 now shows 2 one frame later and 3 on the next step
-- (EXE); else the step's 2 GFR. The step's root / roll move runs over [state.gfr, Loco.span_end(state)].
function Loco.span_end(s)
	return s.gfr + P("physStep") + ((s.kq and s.gfr == 0) and P("firstFrameSkip") or 0)
end
-- the motion clock of each frame this step covers (its own frame and the one before the next step): 0 then 2 after a
-- start, else gfr, gfr + 1; a swing begun on the frame between the steps (C4) also has that frame's GFR 0
function Loco.span_frames(s)
	if s.span_a then
		return { s.span_a, s.gfr, s.gfr + 1 }
	elseif s.kq and s.gfr == 0 then
		return { 0, P("firstFrameSkip") + 1 }
	end
	return { s.gfr, s.gfr + 1 }
end

-- ---------------------------------------------------------------- Drive Forms (drive task 6)
local function set_form(s, f, on)
	s.form = f
	formP = (on and f ~= 0) and f or 0
end

-- high_up, below (anti): used at a ground swing's own end too: the dash F322 ends 2 cm up, he stands, no Fall and Land.
-- formroot: the swing at a Revert. KH2 makes a new Sora where the old one is (EXE): standing (+0xe10 = 1)
-- out of a ground action, falling (2, the arc goes on unless range 3 held him) out of the air one; no swing goes on. Standing he has
-- the floor test of every frame: a floor within 24 cm takes him (EXE), else he falls from rest (EXE)
-- world.floor_high = the hook looked: no floor within 24 cm (review: past a ledge the root's rise says nothing); nil = not looked
local floorHigh = nil
local function high_up(s)
	if not lifted(s) then return false end
	if floorHigh ~= nil then return floorHigh end
	local r = root_of(s.atk) -- the root's rise = his height over the floor the swing began on
	return r and r.y and (r.y[math.min(s.gfr, #r.y)] or 0) > P("kh2SnapDown")
end
local function revert_swing(s)
	if s.mode == "cast" then s.ev.cast_end = "revert" end
	if s.mode == "airattack" or cast_air(s) then
		if MI(s.atk, s.gfr).no_gravity then arc_start(s, 0, s.y) end
		set_mode(s, "fall")
		return
	end
	local high = high_up(s)
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	if high then
		s.last_drop = 0
		leave_ground(s)
	else
		set_mode(s, "idle")
	end
end

-- the same out of a reaction: he falls (his sideways speed stays; a blow's arc is over: its action has flag 0x40, EXE) or stands
local function revert_hurt(s)
	local air = s.mode == "blow" or airborne(s)
	s.push.v = 0
	if air then
		if s.mode == "blow" then arc_start(s, 0, s.y) end
		set_mode(s, "fall")
	else
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
		set_mode(s, "idle")
	end
end

-- the motion takes a Drive / a Revert now (EXE with command 4's flags 0x8111 / 5's 0x8131: the bits it asks are the same, DATA cmd: range 14 ALLOW_RC, else no
-- command lock +0xb94 and range 0 / 1 / 2, 11 or 50): the server's Revert at an empty form gauge waits for it. Range 14
-- (DATA): base Sora's swings from GFR 8 to the end (most), his reactions and the Guard; in Valor only a304 / a332 / a333 (from
-- 65 / 46 / 89); no Master swing has one, so a Master swing takes a Revert from its range 11 (combo) / 50 (finisher) on
local function command_free(s)
	if DRIVE[s.mode] or s.mode == "leap" or s.mode == "leapon" or s.mode == "trinity" or Board.is(s.mode) then return false end
	local name, f = cur_motion(s), s.form or 0
	local own_f = Loco.own_form(f, rootOn) -- formroot: the second finisher window takes it too (rootOn: the switch of the last step)
	if Combo.motion_info(name, s.gfr, f, own_f).allow_rc then return true end
	if (s.cmd_lock or 0) > 0 or not hurt_takes(s) and not wall_combo(s, s.gfr) then return false end
	if not ATK[s.mode] and (name == nil or not Combo.can_end(name, f)) then return true end -- no row (on the server): never hold a Revert back for ever
	local i = Combo.motion_info(name, s.gfr, f, own_f)
	return i.free or i.allow_combo or i.allow_finisher
end

-- the server's queue head (input.drive), once per seq (Loco header "Drive Forms")
local function drive_queue(s, input)
	local q = input.drive
	if not input.drive_on or not q or q.seq == nil or q.seq == (s.drive_done or 0) then
		return
	end
	s.drive_done = q.seq
	local form = q.form or 0
	if DRIVE[s.mode] then
		s.ev.drive_refused = "pending"
		return
	end
	if form >= Limit.REQ then -- limit task 7: a Limit command (its MP is paid; a refusal gives it back: sv_limit.lua)
		local m = s.mode
		local why = formP ~= Limit.FORM and "form" or q.off and "off" or not Combo.can_end("k400", formP) and "nodata"
			or (airborne(s) or s.takeoff > 0 or s.roll_air or m == "blow" or m == "jump") and "air"
			or not (m == "idle" or m == "walk" or m == "run" or m == "land") and "busy" or nil
		if why then
			s.ev.limit_refused = why
		elseif Limit.start(s, form - Limit.REQ) then
			s.held, s.released, s.no_steer, s.land_age, s.ceiling_hit = false, false, 0, -1, false
		end
		return
	end
	if form == 0 then
		if (s.form or 0) == 0 then
			s.ev.drive_refused = "noform"
			return
		end
		if ATK[s.mode] and (own() or s.mode == "cast") then revert_swing(s)
		elseif HURT[s.mode] then revert_hurt(s) end
		set_form(s, 0, true)
		-- review F1: a swing only the form has (Master's a334) has no base row, so it would never get free: it ends here, in
		-- the air as Fall (the arc goes on), else idle. One base Sora has too goes on with the base data (D-DF-17)
		if ATK[s.mode] and not Combo.can_end(s.atk, 0) then
			if LIMIT[s.mode] then s.ev.limit_end = "revert" end
			set_mode(s, airborne(s) and "fall" or "idle")
		end
		if airborne(s) then s.adodge_ok = true end -- PUBLIC khwiki Aerial_Dodge: a revert gives the dodge back mid-air
		s.ev.revert = "queue"
		return
	end
	if q.off then
		s.ev.drive_refused = "off" -- the form's own feature went 0 after the request: the points go back (Drive.follow)
		return
	end
	if (s.form or 0) ~= 0 then
		s.ev.drive_refused = "form"
		return
	end
	-- D-DF-4: the motion decides, not the floor (EXE); the server asked it at the press (Drive.decide). Here only what may have
	-- come since: a hit whose motion takes nothing yet, the take-off
	if s.takeoff > 0 or (HURT[s.mode] or s.mode == "jump") and not command_free(s) then
		s.ev.drive_refused = "busy"
		return
	end
	set_mode(s, "drive") -- (a swing / Guard the server saw as free is cut; set_mode gives a swing's root yaw back)
	s.drive_to = form
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	s.push.v = 0
	s.held, s.released, s.no_steer, s.land_age, s.ceiling_hit = false, false, 0, -1, false
	s.hjump, s.jump_seq = false, "jump"
	s.roll_air, s.last_drop, s.d74, s.d75 = false, 0, 0, 0 -- (a new Sora comes out of it: EXE)
	s.ev.drive_start = form
end

-- items task 3 (Loco header "Items"): may an item be used now? -> on the ground, busy
function Loco.item_state(s)
	if Board.is(s.mode) then return Board.MOTION[s.mode].at == "ground", true end
	if s.mode == "trinity" then return false, true end
	local grounded = not (airborne(s) or s.takeoff > 0 or s.roll_air or s.mode == "blow" or s.mode == "jump")
	return grounded, not Roll.free(s) or s.cmd_lock > 0
end

local function item_start(s, slot)
	s.mode, s.gfr, s.anim = "item", 0, nil
	s.mseq = Loco.next_seq(s) -- (also a second item in the first one's free range)
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	s.push.v = 0
	s.land_age, s.takeoff, s.no_steer = -1, 0, 0
	s.held, s.released, s.ceiling_hit = false, false, false
	s.ev.item_start = slot
end


function Loco.drive_state(s)
	local grounded = not (airborne(s) or s.takeoff > 0 or s.roll_air or s.mode == "blow" or s.mode == "jump" or s.mode == "leap" or s.mode == "leapon" or s.mode == "trinity")
	if Board.is(s.mode) then grounded = Board.MOTION[s.mode].at == "ground" end
	local m = s.mode
	local free = grounded and (m == "idle" or m == "walk" or m == "run" or m == "land")
	return { grounded = grounded, free = free, cmd = command_free(s) }
end

-- Forms.jump with input.hjump_off (HUD H4: the player switched High Jump off on the ability screen) = level 0 in the base
-- form; a form keeps its own growth (GUESS)
local function hj(s, input)
	return Forms.jump(s.form, input.form_lv, input.drive_on and not (input.hjump_off and (s.form or 0) == 0))
end
-- Combo ctx.jumpHeight: the jump height now (feature off: nil = Params, main)
local function jump_h(s, input)
	if not input.drive_on then return nil end
	return (hj(s, input))
end

-- an air swing's start; out of a ground mode it starts the airtime from a ground ACTION (master task 4: adodge_ok)
local function swing_air(s, entry, aim, jh)
	if not airborne(s) then s.adodge_ok = true end
	return Attack.start_air(s, entry, aim, jh)
end

-- the attack limits (R6): in a form its own, whatever input.aircombo is; base = main's path
local function limits_of(input)
	if formP ~= 0 then
		return input.form_limits and input.form_limits[formP] or Forms.limits(formP, nil)
	end
	return input.aircombo and input.limits or nil
end
-- abilities_a task 2: the ptya stats split: each stat follows its own feature (ground stage A input.abil_a, stage B
-- input.abil_b, the air ones input.airfinish)
local function stats_of(input)
	local l = (formP ~= 0) and limits_of(input) or input.limits
	local o = {}
	for id in pairs(l and l.stats or o) do
		local on
		if Abil.GROUND_STATS[id] then
			on = input.abil_a
		elseif Abil.B_STATS[id] then
			on = input.abil_b
		elseif Abil.C_STATS[id] then -- abilities_c task 1
			on = input.abil_c
		else
			on = input.airfinish
		end
		if on then o[id] = true end
	end
	return o
end
-- abilities_c task 3 (Loco header): a stage C press. square_c -> true = it started a swing; retaliate_c the same
local function start_c(s, input, c, entry, via, own_row)
	spin_rewind(s)
	if not entry.air then
		Attack.start_ground(s, entry, keeps_at(entry.name, 0))
	elseif via == "blow" then
		Attack.start_air(s, entry, c.aim, jump_h(s, input))
		if formP == 0 and Attack.carry(s, c.aim, 2) and c.aim.dx * c.aim.dx + c.aim.dz * c.aim.dz >= 1e-6 then -- (ours: he faces whom he is carried to)
			s.yaw = atan2(c.aim.dx, c.aim.dz)
			s.want_yaw = s.yaw
		end
		s.push.v, s.blow_air, s.adodge_ok = 0, false, false -- an airtime out of a blow: no Aerial Dodge (as A212, EXE)
	else
		swing_air(s, entry, c.aim, jump_h(s, input))
	end
	snap_start(s, input, c)
	s.ev.pick, s.ev.cabil = entry.idx, not own_row and { via = via } or nil
	return true
end
-- what Square's moves in a combo come out of: a swing, and the ground's wall rebound (motion 41, range 11 from GFR 16; it counts as a hit and takes
-- one swing back, EXE). The one in the air (43) has no such range
local SQUARE_FROM = { attack = true, airattack = true, wall = true }
-- D-GC-5, D-AF-11: the same presses in a form whose own table has such a row (DEFS squareCombo, squareBlow, reflectRow): no ability, no feature of
-- their own. Range 3 is "in the air" (EXE). A row can be his Guard (Limit's Id 12): it starts as any Guard, the stick is not asked
local function square_form(s, input)
	local d = formP ~= 0 and Forms.DEFS[formP] or nil
	if not (d and d.squareCombo) or not SQUARE_FROM[s.mode] or s.cmd_lock > 0 then return false end
	local motion = cur_motion(s)
	local entry = Combo.square(s, { form = formP, own = own(), air = s.mode == "airattack" or MI(motion, s.gfr).no_gravity, guard = input.guard_on, motion = motion, gfr = s.gfr, connected = s.connected,
		limits = limits_of(input), stats = stats_of(input), nofinish = input.nofinish })
	if not entry then return false end
	if entry.name ~= "guard" then return start_c(s, input, input.combo_ctx or {}, entry, "square", true) end
	spin_rewind(s)
	s.ev.swing_end = s.atk ~= nil or s.ev.swing_end
	s.atk = nil
	guard_start(s, input)
	return true
end
local function retaliate_form(s, input)
	local d = formP ~= 0 and Forms.DEFS[formP] or nil
	if not (d and d.squareBlow) or s.mode ~= "blow" or not input.combo_ctx then return false end
	if not AerialRec.gate(s.mode, s.gfr, true, P("aerialRecAfter")) then return false end -- EXE, as retaliate_c
	local entry = Combo.retaliate(s, { form = formP, limits = limits_of(input), stats = stats_of(input) })
	return entry ~= nil and start_c(s, input, input.combo_ctx, entry, "blow", true)
end
local function square_c(s, input)
	if not cOn or not SQUARE_FROM[s.mode] then return false end
	local stats = stats_of(input)
	if next(Abil.c_stats(stats)) == nil then return false end
	local c = input.combo_ctx or {}
	local entry, why = Combo.square(s, { air = s.mode == "airattack", motion = cur_motion(s), gfr = s.gfr, connected = s.connected,
		limits = limits_of(input), stats = stats, nofinish = input.nofinish })
	if entry then return start_c(s, input, c, entry, "square") end
	if why ~= "free" then s.ev.cabil_refused = { via = "square", why = why } end
	return false
end
local function retaliate_c(s, input)
	if not cOn or s.mode ~= "blow" or not input.combo_ctx then return false end -- (no combo_ctx: no Keyblade out)
	local stats = stats_of(input)
	if not stats[Abil.DEFS.retaliatingslash.stat] then return false end
	local ok, why = AerialRec.gate(s.mode, s.gfr, true, P("aerialRecAfter")) -- EXE: the recovery's own gate
	local entry
	if ok then entry, why = Combo.retaliate(s, { limits = limits_of(input), stats = stats }) end
	if entry then return start_c(s, input, input.combo_ctx, entry, "blow") end
	s.ev.cabil_refused = { via = "blow", why = why }
	return false
end
-- the attack press that may be Counterguard (Combo.press ctx.reflect); cabil_of: a press started one of stage C's swings
local function reflect_c(s)
	local d = formP ~= 0 and Forms.DEFS[formP] or nil
	return (cOn or d and d.reflectRow) and s.mode == "reflect" or nil
end
local function cabil_of(s, via) if cswing(s.atk) then s.ev.cabil = { via = via } end end
-- The helpers pre() calls, as fields of ONE table: LuaJIT allows a function 60 upvalues (outer locals it uses), one more and
-- this file does not load: nobody can move as Sora. pre() had 43, 62 with all release branches merged; with this table 32.
-- A NEW helper for pre() goes in here (or is a Loco.<name> field), not into a file-level local pre() uses (our notes
-- "locoroom work", tests/test_upvalues.lua). The table is filled once, at load: define the helper above it.
local PRE = {
	entry_end = function(s) -- off the floor: the fall from rest (EXE)
		if offGround then leave_ground(s) else set_mode(s, "idle") end
	end,
	drive_queue = drive_queue, set_form = set_form,
	limits_of = limits_of, stats_of = stats_of,
	wall_combo = wall_combo, hurt_takes = hurt_takes,
	guard_can_start = guard_can_start, guard_start = guard_start,
	root_of = root_of, high_up = high_up, spin_rewind = spin_rewind, swing_air = swing_air, snap_start = snap_start,
	square_c = square_c, square_form = square_form, retaliate_form = retaliate_form, retaliate_c = retaliate_c, reflect_c = reflect_c, cabil_of = cabil_of, cswing = cswing,
}


-- ---------------------------------------------------------------- Magic (magic task 7, Loco header "Magic")
-- the motion clock went from a to s.gfr: the cast frame in (a, gfr] sends the spell
local function cast_shot(s, input, a)
	local f, shot
	for i, g in ipairs(s.mode == "cast" and Magic.cast_frames(s.atk, formP) or {}) do
		if a < g and s.gfr >= g then f, shot = g, i end
	end
	if not f then return end
	local m = Magic.motion(s.atk)
	local lv = input.magic and input.magic.level or 1
	s.ev.cast_shot = { spell = m.spell, motion = s.atk, fin = m.fin, air = airborne(s), lv = lv }
	if formP ~= 0 then s.ev.cast_shot.form, s.ev.cast_shot.shot, s.ev.cast_shot.f = formP, shot, f end
	if m.spell == "blizzard" then
		local row = Magic.row(m.spell, lv, m.fin, formP)
		if row and row[8] > 0 then -- (Master's is 0)
			s.push = Hurt.push_start(row[8]) -- magi +28
			s.pdir = { x = -sin(s.yaw), z = -cos(s.yaw) }
		end
	end
end

-- a shortcut press: ev.cast_start or ev.cast_refused; busy = another command took the step, or no command may be read now
local function cast_press(s, input, busy)
	local mg = input.magic
	local spell = Magic.cast_slot(mg.spells, input.cast_slot, mg.two)
	local why = Magic.refuse({ on = mg.on, two = mg.two, form = s.form, formmagic = mg.forms, charging = mg.charging, spell = spell, busy = busy })
	if not why and s.cmd_lock > 0 then why = "lock" end
	local air = airborne(s)
	local ok, fin
	if not why then
		ok, fin = Magic.gate(s, { air = air, motion = cur_motion(s), gfr = s.gfr, form = formP, own = own(), limits = limits_of(input),
			berserk_charge = input.nofinish })
		if not ok then why = fin end
	end
	if why then
		s.ev.cast_refused = why
		return false
	end
	local pick = Magic.pick(spell, air, fin, spell == "cure") -- Cure's target is Sora himself (decision 3)
	if s.mode == "cast" then s.ev.cast_end = "chain" end
	spin_rewind(s)
	s.mode, s.gfr, s.anim = "cast", 0, nil
	s.mseq = Loco.next_seq(s)
	s.atk = pick.motion
	s.swing = (s.swing or 0) + 1 -- a new command instance (the server's hit bit, the drawn motion)
	s.connected = false
	s.takeoff, s.no_steer, s.land_age = 0, 0, -1
	s.held, s.released, s.ceiling_hit, s.roll_air = false, false, false, false
	if air then
		arc_start(s, P("magicJump"), s.y)
	elseif keeps_at(s.atk, 0) then
		s.vel.y = 0
	else
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	end
	if input.combo_ctx then snap_start(s, input, input.combo_ctx) end -- DATA m062 / m065 trigger 21 @0
	s.ev.cast_start = { spell = spell, motion = pick.motion, fin = pick.fin, air = air, voice = pick.voice }
	cast_shot(s, input, -1) -- magic 2: Reflect's cast frame is 0 (DATA m071 / m072 / m073 trigger @0)
	if s.ev.cast_shot then s.ev.cast_shot.first = true end
	return true
end

-- wisdom task 6: the Quick Run level this player has now (Wisdom its growth, base that - 1, other forms 0)
local function qrun_level(s, input)
	return input.qrun_on and Forms.growth_level("quickrun", s.form or 0, input.form_lv, true) or 0
end

-- final task 4: the Glide level this player has now (Final its growth, base that - 1, other forms 0)
local function glide_level(s, input)
	return input.glide_on and Glide.level(s.form or 0, input.form_lv, true) or 0
end

-- ---------------------------------------------------------------- 2-4. presses, ACTION tick, turn (kairiphys pre)
local function pre(s, input, fresh, floor)
	local step = P("physStep")
	if s.land_age >= 0 then
		s.land_age = s.land_age + 1
	end
	-- D4: the motion clock (EXE): a motion that showed its GFR 0 on the last step shows 2 one frame later, so
	-- 3 on this step (0, 2, 3, 4 ... per frame); later steps add the step. state.gfr is the KH2 motion clock.
	local g_prev = s.gfr
	s.gfr = s.gfr + step + (fresh and P("firstFrameSkip") or 0)
	-- C4: the clock of the frame between the last step and this one (a press made then is read on that frame, as KH2
	-- reads the pad every frame, Ref 25.2 / EXE): 2 after a fresh start, else the last step's GFR + 1
	local g_mid = fresh and (P("firstFrameSkip") + 1) or (g_prev + 1)
	local stick = input.stick
	local speed = intent_speed(stick)
	local stick_speed = speed -- the stick as held (the gun facing's intent; speed below is zeroed by the ranges)
	local yaw = (input.cam_yaw or 0) + (stick and stick.dir or 0)
	local dx, dz = sin(yaw), cos(yaw)

	if s.mode == "cast" then cast_shot(s, input, g_prev) end -- magic task 7: the motion's events, before any command cuts it

	-- drive task 6: the server's Drive / Revert queue (before the commands: a drive-in started here takes none)
	PRE.drive_queue(s, input)

	-- the take-off countdown: the arc starts at A003 GFR 4, its base taken here (kairiphys.cpp 330-333, 17-21)
	if s.takeoff > 0 then
		s.takeoff = s.takeoff - step
		-- (the gfr test: wisdom task 5, a take-off at GFR 7 on the motion clock 0, 3, 5, 7; base's 4 gives the same step either way)
		if s.takeoff <= 0 or s.gfr >= P("takeoffGfr") then
			s.takeoff = 0
			s.arc.base = 0
			s.arc.base = s.y - Loco.arc_at(s.arc, s.air) -- (air < 0 only with input.lift)
			s.vel.x, s.vel.z = s.hvel.x, s.hvel.z
			-- A003 GFR 4..7: still no range, the intent zeroed for 2 air steps (DATA A003 range 1 from 8; EXE
			-- EXE with w = 0: v x 0.95)
			s.no_steer = (P("takeoffNoIntent") - P("takeoffGfr")) / step
			s.ev.launch = true
		end
	end
	-- the release watch (kairiphys.cpp 334; EXE step 3)
	if s.held and not input.jump_down then
		s.held, s.released = false, true
	end

	-- C4: an attack press made on the frame between the steps (input.attack_sub == 1) is read there, at its own clock
	-- g_mid, before this step's frame (no input buffer: EXE; ALLOW_COMBO is tested on the frame the press
	-- comes, EXE). Accepted: the ground swing began on that frame, so on this step it is one frame old =
	-- GFR 2 (the first-frame quirk), and this step's root runs from its GFR 0 (state.span_a). An air swing is still
	-- started on the step (GUESS-light: its arc / launch are step physics).
	local swung = false
	if s.kq and input.attack_pressed and input.attack_sub == 1 and s.cmd_lock <= 0 and not airborne(s) and not lifted(s) and not DRIVE[s.mode] and not LIMIT[s.mode]
		and (not HURT[s.mode] or (s.mode == "flinch" and g_mid >= P("flinchFreeFrom"))
			or (s.mode == "blowland" and g_mid >= P("blowLandFreeFrom")))
		and not (FREEZE[s.mode] and not Roll.guard_free(s) and not PRE.wall_combo(s, g_mid)) then
		local c = input.combo_ctx or {}
		-- B3 (P4): the old ground swing's root already ran to this step's clock (the last step covered [g_prev, s.gfr]);
		-- the new swing begins on g_mid, so that root over [g_mid, s.gfr] never happened (KH2 cuts on that frame)
		local tail_atk, tail_to = s.mode == "attack" and s.atk or nil, s.gfr
		local endinfo = (s.mode == "attack" or s.mode == "cast") and MI(s.atk, g_mid) -- (a cast here is a ground one)
		if endinfo and s.mode ~= "cast" and not endinfo.free and not Combo.can_end(s.atk, formP) then
			s.ev.nomotion, endinfo.free = s.atk, true
		end
		if endinfo and endinfo.free then
			-- review-D4 Important 2: the old swing ends on that frame (the motion clock runs before the commands, Ref
			-- 25.2): as the step's end below (its frame trigger 16 lock too), then the press is read from idle
			s.cmd_lock = endinfo.cmdlock or 0
			set_mode(s, loco_mode(speed))
			s.gfr = P("firstFrameSkip") + 1 -- the new loco mode began on that frame: 2 on this step
		end
		local motion = cur_motion(s)
		if s.cmd_lock <= 0 then
			local entry, via, miss = Combo.press(s, {
				reflect = PRE.reflect_c(s),
				air = false, motion = motion, gfr = ATK[s.mode] and g_mid or s.gfr, connected = s.connected,
				window35 = s.mode == "cast" and Magic.window(motion, g_mid, formP) or nil, -- magic task 7
				targets = c.targets or {}, lock = c.lock, edge_ahead = c.edge_ahead,
				limits = PRE.limits_of(input), -- aircombo1 task 2; drive task 6 R6: a form's own
				stats = PRE.stats_of(input), -- aircombo2 task 2
				form = formP, own = own(), jumpHeight = jump_h(s, input), -- drive task 6
				nofinish = input.nofinish, -- magic 2 task 6
			})
			s.ev.nomotion = miss or s.ev.nomotion
			if entry and entry.air and input.airfinish then
				-- aircombo2 task 2 (Review Focus 1): an air entry starts on the step, as the step's press below does (its
				-- arc / launch are step physics: no s.gfr / span_a override, no B3 tail rewind)
				swung = true
				PRE.spin_rewind(s)
				if s.mode == "cast" then s.ev.cast_end = "chain" end
				PRE.swing_air(s, entry, c.aim, jump_h(s, input))
				PRE.snap_start(s, input, c)
				s.ev.pick = entry.idx
			elseif entry and not entry.air then
				swung = true
				if s.mode == "cast" then s.ev.cast_end = "chain" end
				if tail_atk and (atkroot or own()) and tail_to > g_mid then
					-- (step_root backwards: the move from the clock reached back to g_mid, the root yaw undone too)
					local rx, rz = Attack.step_root(s, PRE.root_of(tail_atk), tail_to, g_mid)
					s.rewind = { x = rx, z = rz }
				end
				PRE.spin_rewind(s) -- (a ground swing: no SPIN sum; kept for symmetry)
				Attack.start_ground(s, entry, keeps_at(entry.name, 0))
				PRE.snap_start(s, input, c) -- aircombo1 task 3
				s.ev.pick = entry.idx -- aircombo2 task 2
				PRE.cabil_of(s, via)
				s.gfr = P("firstFrameSkip") + 1 -- one frame old on this step: 0 then 2 (EXE)
				s.span_a = 0
				s.ev.swing_sub = true
			end
		end
		input = setmetatable({ attack_pressed = false }, { __index = input }) -- the press is used
	end

	-- The swing's motion end (the motion clock runs before the commands, Ref 25.2): a ground swing -> idle / walk / run,
	-- and A300-A302's frame trigger 16 @ the last frame = DISABLE_COMMAND_TIME 8 (+0xb94, EXE case 0x10;
	-- whether it survives is Ref 14 #3, GUESS-light); an air swing -> Fall (NextMotionId 4, EXE), the arc goes on.
	if LIMIT[s.mode] then -- limit task 7
		local row = Combo.row(s.atk, formP)
		local c = input.combo_ctx
		if not row or not Limit.tick(s, row, g_prev, { react = input.react_pressed, cut = spin_rewind,
			aim = c and c.aim, entry = function(id) return Combo.entry(id, formP) end }) then
			s.spin_yaw = 0
			s.cmd_lock = row and row.cmdlock or 0 -- frame trigger 16 at the last frame (as a swing's)
			s.ev.limit_end = "done"
			set_mode(s, airborne(s) and "fall" or loco_mode(speed))
		end
	elseif ATK[s.mode] then
		local info = MI(s.atk, s.gfr)
		if s.mode ~= "cast" and not info.free and not Combo.can_end(s.atk, formP) then
			s.ev.nomotion, info.free = s.atk, true -- its end can't come (the data is gone, or a Revert left a form's own swing)
		end
		if info.free or (s.mode == "cast" and Magic.over(s.atk, s.gfr, formP)) then
			if s.mode == "attack" or cast_ground(s) then
				s.cmd_lock = info.cmdlock or 0
				-- formroot: Valor's A303 ends 125 cm up: the ordinary leave-ground at once, the arc from there (GUESS-light: KH2
				-- shows its idle for one frame first; nothing is traced that keeps him up without range 3)
				if PRE.high_up(s) then leave_ground(s) else set_mode(s, loco_mode(speed)) end
			else
				s.spin_yaw = 0 -- the run-out: the yaw stays (final review fix 4: only a cut gives it back)
				local name = s.atk
				local lock_on = afOn or PRE.cswing(name) or s.mode == "cast" or formP == Limit.FORM -- (the cast motions' trigger 16 is part of the magic feature)
				set_mode(s, "fall")
				if lock_on then
					-- aircombo2 task 3: frame trigger 16 DISABLE_COMMAND_TIME at the air swing's end (EXE case 0x10)
					local n = info.cmdlock or 0
					s.cmd_lock = n
					if n > 0 then
						s.ev.air_cmdlock = { swing = name, lock = n }
					end
				end
			end
		end
	end

	-- The jump press: from IDLE (idle / walk / run / Land: Land from GFR 0, EXE motion 5), not during the
	-- take-off. Height prty JumpHeight, launch = live intent dir x speed (EXE).
	-- kairiphys.cpp 339-347. In the air the jump command is the Aerial Dodge (above).
	-- No input buffer: a press is read on its step only (EXE); with chaintime a ground press made on the
	-- frame between the steps was read above (C4).
	local jumped = false
	-- Aerial Recovery (aerial recovery plan task 2): before the jump block, in the blow modes only (AerialRec.gate, EXE
	-- EXE). Accepted: A212 cut in at GFR 0 (a new mseq), a fresh arc (EXE via arc_start), the horizontal
	-- v and facing from this step's stick (EXE; BlowRecoveryV), no push, no jump latches.
	if input.jump_pressed and RECOVER_FROM[s.mode] then
		local ok, why = AerialRec.gate(s.mode, s.gfr, input.aerialrec, P("aerialRecAfter")) -- P: the form's plyr row (master task 7)
		if ok then
			local blowgfr = s.gfr
			set_mode(s, "airrecover")
			arc_start(s, P("aerialRecH"), s.y)
			if speed > 0 then
				local v = P("aerialRecV")
				s.vel.x, s.vel.z = dx * v, dz * v
				s.yaw = atan2(dx, dz)
			else
				s.vel.x, s.vel.z = 0, 0
			end
			s.vel.y = 0
			s.want_yaw = s.yaw
			s.push.v = 0
			s.held, s.released, s.no_steer, s.takeoff = false, false, 0, 0
			s.blow_air, s.roll_air, s.ceiling_hit = false, false, false
			s.land_age = -1
			s.adodge_ok = false -- an airtime out of a blow: no Aerial Dodge (EXE)
			s.ev.airrec_start = blowgfr
			jumped = true
		else
			s.ev.airrec_refused = why
		end
	end
	-- Aerial Dodge (master task 4; Loco header "Aerial Dodge"): JUMP's jump command EXE
	if input.jump_pressed and not jumped and input.adodge_on ~= nil
		and (s.mode == "jump" or s.mode == "fall" or s.mode == "adodge" or Glide.MODES[s.mode]) then
		local lv = Forms.growth_level("aerialdodge", s.form or 0, input.form_lv, input.adodge_on)
		if not input.adodge_on then
			s.ev.adodge_refused = "off"
		elseif lv < 1 then
			s.ev.adodge_refused = "level"
		elseif s.mode == "jump" and (s.gfr < P("takeoffNoIntent") or s.air < 0) then
			s.ev.adodge_refused = "early" -- A003 / B003: range 1 from GFR 8
		elseif not s.adodge_ok then
			s.ev.adodge_refused = "used"
		elseif s.mode == "adodge" and s.gfr < P("airDodgeFree") then
			s.ev.adodge_refused = "early" -- given back in A160 itself (a Revert): its range 1 from GFR 4, as the attack
		else
			jumped = true
			arc_start(s, P("airDodgeHeight")[lv], s.y)
			local v = speed > 0 and P("airDodgeSpeed")[lv] or 0
			s.hvel.x, s.hvel.z = dx * v, dz * v
			s.vel.x, s.vel.y, s.vel.z = s.hvel.x, 0, s.hvel.z
			s.held, s.released, s.no_steer, s.ceiling_hit = false, false, 0, false
			s.hjump, s.jump_seq = false, "jump"
			s.adodge_ok = false
			set_mode(s, "adodge")
			s.ev.adodge = lv
		end
	end
	local hurt_free = PRE.hurt_takes(s)
	if DRIVE[s.mode] then
		hurt_free = false -- drive task 6: no command in the drive-in / entry (pad dead: Kairi sora_form.h CHANGEFORM)
	end
	-- A320 (mode wall) has ALLOW_COMBO (range 11) from GFR 16 (DATA gen/combat.lua combo_from): the swing press only
	local atk_free = hurt_free or PRE.wall_combo(s, s.gfr)
	if s.mode == "adodge" and s.gfr < P("airDodgeFree") then
		atk_free = false -- A160: range 1 from GFR 4 (DATA slot 810)
	end
	if input.jump_pressed and not jumped and s.mode ~= "jump" and s.mode ~= "fall" and s.mode ~= "airrecover" and s.mode ~= "adodge" and not Glide.MODES[s.mode] and hurt_free
		and not ATK[s.mode] and (s.mode ~= "roll" or s.gfr >= P("rollFreeFrom")) then
		jumped = true
		s.ev.airrec_refused = nil -- blowland from its free GFR 40: the normal jump, not a refused recovery
		s.push.v = 0
		s.roll_air = false
		-- drive task 6: the High Jump (Forms.jump: fmab HighJumpHeight, motion 806) / the form's prty jump; feature off = 185
		local jh, jseq = hj(s, input)
		arc_start(s, jh, s.y)
		if input.lift then s.air = -input.lift * 4 * s.arc.apex / (PI * PI * jh) end
		s.hjump, s.jump_seq = jseq == "hjump", jseq
		if input.drive_on then s.ev.jump_h = jh end -- task 11: feature off = main's ev list (MOVE ev= parity)
		s.hvel.x, s.hvel.z = dx * speed, dz * speed
		s.takeoff = P("takeoffGfr")
		s.held, s.released = input.jump_down and true or false, false
		s.land_age = -1
		set_mode(s, "jump")
		s.adodge_ok = true -- master task 4: JUMP entered from a ground ACTION (EXE)
		s.ev.jump_start = true
	end
	-- drive task 6: Square in a form (Loco header "Drive Forms"): never a roll / Guard; stick at rest = the form's ptya row
	local rolled = false
	-- final task 4: Square in the air = the Glide, asked before everything else Square does (EXE). He keeps his speed
	local glv = glide_level(s, input)
	if glv > 0 and input.roll_pressed and not jumped and not swung and Glide.can_start(s.mode, s.gfr, formP, glv, floor) then
		set_mode(s, stick_speed > 0 and "glide" or "hover")
		s.held, s.released, s.no_steer, s.ceiling_hit = false, false, 0, false
		s.hjump, s.jump_seq = false, "jump"
		s.bank = nil
		s.ev.glide_start = glv
		rolled = true
	end
	-- abilities_c task 3: Square's condition moves, before Quick Run / roll / Guard (EXE step 3; the Glide above never
	-- starts in a swing or a blow)
	if input.roll_pressed and not jumped and not swung and not rolled and (PRE.square_c(s, input) or PRE.square_form(s, input) or PRE.retaliate_c(s, input)
		or PRE.retaliate_form(s, input)) then
		swung, rolled = true, true -- a press is one command
	end
	-- wisdom task 6: KH2's Square order (core/qrun.lua). Only its third answer is taken here; "square" / "roll" are the blocks below
	local qlv = qrun_level(s, input)
	local fdef = input.drive_on and (s.form or 0) ~= 0 and Forms.DEFS[s.form] or nil
	if qlv > 0 and not jumped and not swung and input.roll_pressed and Roll.free(s) and not (s.takeoff > 0 or s.roll_air or airborne(s))
		and QRun.order({ stick = stick_speed > 0, square = not fdef or fdef.square ~= nil, roll_level = input.roll_level,
			roll_motion = rollroot ~= nil and not (fdef and fdef.roll == false), qrun_level = qlv }) == "qrun" then
		-- the stick at rest: his heading (+0x7A8) at the full speed (EXE, docs/research unknowns-a answer 2)
		QRun.start(s, stick_speed > 0 and Loco.wrap(yaw) or s.want_yaw, qlv)
		rolled = true
	end
	if fdef and not jumped and not rolled and input.roll_pressed then
		local dash = stick_speed <= 0
		if not dash then
			if fdef.roll == false and fdef.square and fdef.ownMotions then
				dash = true -- anti task 6: KH2 asks Dodge Roll, Quick Run, then Id 11 again (EXE); Anti has neither motion (GUESS)
			elseif fdef.roll == false then
				rolled = true
				s.ev.roll_refused = "form"
			end
		end
		if dash and not fdef.guard then -- (limit task 7: a form with a Guard falls through to the Guard press below)
			rolled = true -- a press is one command
			local entry, miss
			if fdef.square and atk_free and s.cmd_lock <= 0 and not swung and Roll.free(s)
				and not (s.takeoff > 0 or s.roll_air or airborne(s)) then
				entry, miss = Combo.entry(fdef.square, formP)
				s.ev.nomotion = miss or s.ev.nomotion
			end
			if entry then
				local c = input.combo_ctx or {}
				swung = true
				PRE.spin_rewind(s)
				if entry.air then
					PRE.swing_air(s, entry, c.aim, jump_h(s, input))
				else
					Attack.start_ground(s, entry, keeps_at(entry.name, 0))
				end
				s.d74, s.d75 = 1, 1 -- a new combo (as Combo.press's ground -> air entry, EXE)
				PRE.snap_start(s, input, c)
				s.ev.pick = entry.idx
			end
		end
	end
	-- The roll press (Ref 6.2): free range only, stick active, level >= 1, and a root track to move along.
	local rlv = input.roll_level
	if fdef and fdef.roll then rlv = input.form_roll_level end -- limit task 7: the form's own growth, never Sora's (EXE)
	if not jumped and not rolled and input.roll_pressed and rollroot and Roll.can_start(s, input, rlv) then
		Roll.start(s, input, rlv)
		rolled = true
	end
	-- The same press with a neutral stick = the Guard (guard task 3; the spec's "context button": KH2 standing still)
	if not jumped and not rolled and input.roll_pressed and PRE.guard_can_start(s, input) then
		PRE.guard_start(s, input)
		rolled = true -- a press is one command: no attack on the same step
	end
	-- magic task 7: the spell shortcut (one command: an accepted or refused spell leaves the attack press below as it is)
	if input.cast_slot and input.magic then
		swung = cast_press(s, input, jumped or rolled or swung or not atk_free) or swung
	end
	-- items task 3: the item the glue's gate let through (GUESS-light: after jump / roll / Guard, before the attack)
	if input.item then
		local grounded, busy = Loco.item_state(s)
		if grounded and not (busy or jumped or rolled or swung) then
			item_start(s, input.item)
			rolled = true
		else
			s.ev.item_refused = (grounded or jumped) and "busy" or "air"
		end
	end
	-- The attack press (Ref 7.1, EXE gate / EXE pick, core/combo.lua): refused under the +0xb94 lock
	-- (EXE) and lost when the gate refuses it (no buffer). GUESS-light: a jump / roll accepted on the same step
	-- wins (the dispatch order of EXE for two commands in one frame is not checked here).
	-- Hurt modes: only in their free range, as jump / roll (Ref 8.2-8.4). The blow has none before its Land; Combo's
	-- "free at the motion end" is for swings only, and Loco holds the blow past its motion until it lands.
	if input.attack_pressed and not swung and not jumped and not rolled and atk_free and s.cmd_lock <= 0 then
		local c = input.combo_ctx or {}
		local entry, via, miss = Combo.press(s, {
			reflect = PRE.reflect_c(s),
			air = airborne(s) or lifted(s), motion = cur_motion(s), gfr = s.gfr, connected = s.connected,
			window35 = s.mode == "cast" and Magic.window(s.atk, s.gfr, formP) or nil, -- magic task 7
			-- (lifted: GUESS, formroot: high up in A303 the second finisher window picks from the air rows)
			targets = c.targets or {}, lock = c.lock, edge_ahead = c.edge_ahead,
			limits = PRE.limits_of(input), -- aircombo1 task 2; drive task 6 R6: a form's own
			stats = PRE.stats_of(input), -- aircombo2 task 2
			form = formP, own = own(), jumpHeight = jump_h(s, input), -- drive task 6
			nofinish = input.nofinish, -- magic 2 task 6
		})
		s.ev.nomotion = miss or s.ev.nomotion
		if entry then
			swung = true
			PRE.spin_rewind(s) -- a new swing cuts a SPIN swing: its root yaw goes (final review fix 4)
			if s.mode == "cast" then s.ev.cast_end = "chain" end
			if entry.air then
				PRE.swing_air(s, entry, c.aim, jump_h(s, input))
			else
				Attack.start_ground(s, entry, keeps_at(entry.name, 0))
			end
			PRE.snap_start(s, input, c) -- aircombo1 task 3
			s.ev.pick = entry.idx -- aircombo2 task 2
			PRE.cabil_of(s, via)
		end
	end

	-- the ACTION tick
	if Glide.MODES[s.mode] then
		if s.mode == "hover" and stick_speed > 0 then
			set_mode(s, "glide")
		end
		s.bank = s.mode == "glide" and Glide.bank(s.yaw, yaw, stick_speed > 0) or nil
		local why = glv < 1 and "off" or Glide.ends(input.roll_down, floor)
		if why then
			-- JUMP again: a fall from rest at this height, the horizontal speed kept (EXE via Kairi glide_end -> fall_start)
			arc_start(s, 0, s.y)
			set_mode(s, "fall")
			s.ev.glide_end = why
		end
	elseif airborne(s) then
		local hopMin, early = P("hopMin"), P("apexEarly")
		if s.mode == "airflinch" and s.gfr >= P("airFlinchFrames") then
			set_mode(s, "fall") -- A204 / A205 36 GFR, no free range: next motion Fall (Ref 8.3)
		elseif s.mode == "airwall" and s.gfr >= ((wall_row(s) or NOROW).frames or P("airWallFrames")) then
			local row = wall_row(s)
			set_mode(s, "fall") -- A350 40 GFR, no free range: next motion Fall (EXE queue 4)
			s.cmd_lock = row and (row.cmdlock or 0) or P("airWallCmdLock") -- its last frame trigger: the attack command is refused 20 GFR (as A300-A302's 8)
		elseif s.mode == "airrecover" and s.gfr >= P("aerialRecFrames") then
			set_mode(s, "fall") -- A212 30 GFR, then Fall (DATA mset slot 162 length; EXE)
		end
		if s.released and hopMin < s.air and s.air < s.arc.apex - early then
			-- short hop: restart from the curve's height at max(t, hopMin + 2) with h = G/2 x 5^2 (EXE;
			-- kairiphys.cpp 399-403)
			local t = math.max(s.air, hopMin + 2)
			arc_start(s, P("shortHop"), Loco.arc_at(s.arc, t))
			s.held, s.released = false, false
			set_mode(s, "fall")
			s.ev.short_hop = true
		elseif s.arc.apex <= s.air + early then
			s.held, s.released = false, false -- a late release does nothing (ref 2.3 line 246)
		end
		if s.ceiling_hit and hopMin < s.air and s.air < s.arc.apex then
			-- ceiling: the arc restarts with h = 0 from here, Fall (EXE; kairiphys.cpp 407-409).
			-- The clock window hopMin < air < apex: KAIRI sora.c 9938 (kept by Dusklight's vanilla mode, not gated by V);
			-- EXE unverified (EXE): open item in our notes.
			arc_start(s, 0, s.y)
			s.held, s.released = false, false
			-- an air swing goes on under the new arc (kairiphys.cpp 408 airceil, GUESS-light); A212 too (as airattack, GUESS-light)
			if s.mode ~= "airattack" and s.mode ~= "airrecover" and s.mode ~= "cast" and s.mode ~= "airlimit" then
				set_mode(s, "fall")
			end
			s.ev.ceiling = true
		end
		s.ceiling_hit = false
		-- Fall plays from 5 GFR before the apex (EXE; kairiphys.cpp 410-411)
		if (s.mode == "jump" or s.mode == "adodge") and s.air >= s.arc.apex - early then
			set_mode(s, "fall")
		end
	elseif QRun.MODES[s.mode] then
		if qlv < 1 then
			set_mode(s, "idle") -- the feature went off / a Revert to a base Sora without it (GUESS)
			s.ev.qrun_end = "off"
		elseif QRun.tick(s, input.roll_down, qlv) == "end" then
			set_mode(s, loco_mode(speed))
		end
	elseif QRun.from_roll(s, g_prev, input.roll_down, qlv) then
		QRun.start(s, s.yaw, qlv)
	elseif s.mode == "roll" then
		-- Dodge Roll: airborne at GFR 34 -> Fall; from GFR 36 a stick leaves it; GFR 52 -> idle (Ref 6.2)
		if s.roll_air and s.gfr >= P("rollKeepEnd") then
			s.roll_air = false
			set_mode(s, "fall")
		elseif s.gfr >= P("rollFrames") then
			set_mode(s, "idle")
		elseif s.gfr >= P("rollFreeFrom") and speed > 0 then
			set_mode(s, loco_mode(speed))
		end
	elseif s.mode == "drive" then
		-- drive task 6: the body swap at driveSwap (GUESS 40), then the form's entry
		if s.gfr >= P("driveSwap") then
			local f = s.drive_to or 0
			s.drive_to = 0
			if f > 0 then
				PRE.set_form(s, f, true)
				set_mode(s, "entry")
				s.ev.form_enter = f
				if not Combo.has_form(f) then
					s.ev.combo_nodata = f -- the base data plays (the glue logs it once)
				end
			else
				set_mode(s, "idle")
			end
		end
	elseif s.mode == "entry" then
		if s.gfr >= entry_len(s.form) then
			PRE.entry_end(s)
		end
	elseif s.mode == "flinch" then
		-- BLEND_TO_IDLE from GFR 50 (Ref 8.2: "control returns at 50 frames"): with no input the flinch cuts to idle there,
		-- unlike the roll / blow-land which the Ref only gives a free range, not a stated return (final review item 4)
		if s.gfr >= P("flinchFreeFrom") then
			s.push.v = 0
			set_mode(s, loco_mode(speed))
		end
	elseif s.mode == "blowland" then
		-- Ref 8.4: free from GFR 40 (a stick leaves; jump / roll were read above); with no input the motion plays out
		local len = s.hfront and P("blowFLandFrames") or P("blowBLandFrames")
		if s.gfr >= len or (s.gfr >= P("blowLandFreeFrom") and speed > 0) then
			set_mode(s, loco_mode(speed))
			s.ev.land_free = true
		end
	elseif FREEZE[s.mode] then
		-- Guard 60 GFR, free from 52; Reflect 70 GFR, free from 40 (BLEND_TO_IDLE): a stick leaves in the free range
		-- (jump / roll / attack / a new Guard were read above), else the motion plays out to idle
		local row = s.mode == "wall" and wall_row(s) or nil
		local len = s.mode == "guard" and P("guardFrames") or (s.mode == "wall" and (row and row.frames or P("wallFrames")) or P("reflectFrames"))
		if s.mode == "item" then len = AnimPick.length("item", s.form) end
		if s.gfr >= len or (Roll.guard_free(s) and speed > 0) then
			set_mode(s, loco_mode(speed))
			if row and row.cmdlock then s.cmd_lock = row.cmdlock end -- Master's A320: frame trigger 16 at its end
		end
	elseif s.mode == "blow" then
		-- in the air until the world says landed (collide); no free range
	elseif s.mode == "attack" or s.mode == "cast" or s.mode == "limit" then
		-- a ground swing / cast: no free range until its end (read above, before the commands)
	elseif s.mode == "land" then
		-- Land A005 (kairiphys.cpp 425-431): range 2 from GFR 12 lets the stick end it (EXE); with no
		-- stick it plays its 26 GFR
		local lc = P("physStep") * (s.land_age - 1) -- Land GFR (0 on the first step after the touchdown)
		if (lc >= P("landFree") and speed > 0) or lc >= P("landFrames") then
			set_mode(s, loco_mode(speed))
			s.land_age = -1
			s.ev.land_free = true
		end
	elseif s.mode ~= "jump" then
		set_mode(s, loco_mode(speed)) -- idle / walk / run (kairiphys.cpp 432-435)
	end

	-- The intent is zeroed outside ranges 0 / 1 / 2 / 41, after the dispatch (EXE; kairiphys.cpp 437-442):
	-- Land GFR 0..11, the take-off GFR 0..3 (ground) and 4..7 (air).
	local moveIn = mode_row(s, "moveIn") ~= nil and (s.mode ~= "jump" or s.takeoff > 0)
	if s.mode == "land" and P("physStep") * (s.land_age - 1) < P("landFree") and not moveIn then
		speed = 0
	end
	if (s.takeoff > 0 and not moveIn) or HURT[s.mode] or FREEZE[s.mode] or DRIVE[s.mode] then
		speed = 0
	end
	-- A212: range 1 (ALLOW_MOVEMENT) from GFR 24 only (DATA mset slot 162 range 1): the intent zeroed before it
	if s.mode == "airrecover" and s.gfr < P("aerialRecAirFrom") then
		speed = 0
	end
	-- A160: range 1 from GFR 4 only (DATA slot 810): the intent zeroed before it (EXE)
	if s.mode == "adodge" and s.gfr < P("airDodgeFree") then
		speed = 0
	end
	-- the swings have none of those ranges (Ref 15.6). The press step still had the old motion's ranges (rebuilt by the
	-- motion clock before the commands, Ref 25.2), so its stick still writes the wanted yaw (Ref 7.1 "no snap").
	-- range 41 ALLOW_MOVEMENT keeps the stick (EXE; formroot: Master's D334, GFR 0..200); an air swing's start step still
	-- moves its launch v
	local moving -- (a Limit: K435's range 41, limit task 7)
	if LIMIT[s.mode] then moving = s.gfr > 0 and Limit.moves(Combo.row(s.atk, formP), s.gfr)
	else moving = ATK[s.mode] and (s.mode == "attack" or s.gfr > 0) and MI(s.atk, s.gfr).move or false end
	if ATK[s.mode] and not swung and not moving then
		speed = 0
	end

	-- Range 22 / 28 windows with an aim: per GFR, deg x turnStepMul toward it, nothing within turnNear; the window writes
	-- wanted = body (EXE; Ref 7.1 / 18.1). Before the body turn (Ref 25.2).
	local aim = input.combo_ctx and input.combo_ctx.aim
	local aimed = false
	local lockIn = aim and mode_row(s, "lockTurn") or nil
	if aim and (ATK[s.mode] or lockIn) then
		-- formroot: a form's own track may spin him inside a turn window (Valor's A300: -360 deg over GFR 26..36, window 22..30). KH2
		-- does both per frame (turn, then the root: EXE), so each frame's turn starts from the yaw the
		-- root has brought him to by then
		local spin = ATK[s.mode] and own() and PRE.root_of(s.atk) or nil
		local from = s.span_a or s.gfr
		local tyaw = atan2(aim.dx, aim.dz)
		local tdist = aim.dist or sqrt(aim.dx * aim.dx + aim.dz * aim.dz)
		for _, f in ipairs(Loco.span_frames(s)) do
			local deg = lockIn and lockIn[3] or MI(s.atk, f).turn_deg or (s.mode == "cast" and Magic.turn_target(s.atk, f, formP)) or nil
			local off = spin and Attack.root_yaw(spin, from, f - 1) or 0
			local y, turned = Attack.turn(off == 0 and s or { yaw = Loco.wrap(s.yaw - off) }, deg, tyaw, tdist)
			if turned then
				if off ~= 0 then y = Loco.wrap(y + off) end
				s.yaw, s.want_yaw = y, y
				aimed = true
			end
		end
	end
	-- abilities_a task 3: frame trigger 21 TURN_TO_LOCK after frame 0 (DATA P_EX100.mset: A314 30 deg @28), ground swings
	-- with input.abil_a only: on the step whose motion-clock frames (span_frames) hold f, a snap of up to deg toward the
	-- lock (Attack.snap, as the GFR-0 one); no lock / no aim = no turn (GUESS, as the GFR-0 snap)
	local cc = input.combo_ctx
	if ((input.abil_a or PRE.cswing(s.atk)) and s.mode == "attack" or formP == Limit.FORM and (s.mode == "attack" or s.mode == "airattack")) and cc and cc.lock and cc.aim
		and (cc.aim.dx * cc.aim.dx + cc.aim.dz * cc.aim.dz) >= 1e-6 then
		local lt = Combo.lockturn(s.atk, formP)
		if lt then
			local fs = Loco.span_frames(s)
			for _, t in ipairs(lt) do
				for _, f in ipairs(fs) do
					if f == t[1] then
						local old = s.yaw
						local y = Attack.snap(s, t[2], atan2(cc.aim.dx, cc.aim.dz))
						s.yaw, s.want_yaw = y, y
						s.ev.lockturn = { swing = s.atk, gfr = t[1], from = old, to = y }
						break
					end
				end
			end
		end
	end
	if s.no_steer > 0 then
		speed, s.no_steer = 0, s.no_steer - 1
	end
	-- want_speed feeds only the wanted-yaw write below; the physics gets speed = 0 in a swing from its first step on (an air
	-- swing's launch v must not be blended toward the stick by the air control on the press step; review fix 1)
	local want_speed = speed
	if ATK[s.mode] and not moving then
		speed = 0
	end
	if (moving or lockIn) and aimed then
		want_speed = 0 -- GUESS (wisdom task 5): while the turn window aims him the stick slides him but does not turn him away
	end

	-- Turn: the wanted yaw follows the intent; the body turns toward it every step, stick or not (EXE /
	-- EXE; kairiphys.cpp 448-450). Ground, take-off and air alike, TurnSpeed per GFR.
	if s.mode ~= "roll" and not HURT[s.mode] then -- the roll and the hurt modes do not steer (Ref 6.2, 8.2-8.4)
		if want_speed > 0 then
			s.want_yaw = atan2(dx, dz)
		end
		s.yaw = Loco.step_turn(s.yaw, s.want_yaw, P(Glide.MODES[s.mode] and "glideTurn" or "turnSpeed") * step)
	end
	-- Gun facing (weapons task 4, rule G2, "twist, then turn"; GUESS: KH2 has no guns). After the body turn; reads
	-- s.yaw only, writes only s.gun_face. With an aim, outside roll / hurt: the stick's intent direction clamped to within
	-- gunTwistMax of the aim (no stick: the aim itself), turned toward at turnSpeed per GFR. Else gun_face = yaw.
	local aim_yaw = input.aim_yaw
	if aim_yaw and s.mode ~= "roll" and not HURT[s.mode] and not FREEZE[s.mode] then
		local want = aim_yaw
		if stick_speed > 0 then
			local lim = math.rad(P("gunTwistMax"))
			local d = Loco.wrap(atan2(dx, dz) - aim_yaw)
			-- backpedal hysteresis (fix round 1): an intent within gunBackBand of straight behind the aim keeps the side
			-- gun_face is already on, so float rounding of the camera yaw cannot flip the clamp between +lim and -lim
			if math.abs(d) > PI - math.rad(P("gunBackBand")) then
				local cur = Loco.wrap((s.gun_face or s.yaw) - aim_yaw)
				if cur ~= 0 then
					d = cur > 0 and PI or -PI
				end
			end
			if d > lim then
				d = lim
			elseif d < -lim then
				d = -lim
			end
			want = Loco.wrap(aim_yaw + d)
		end
		s.gun_face = Loco.step_turn(s.gun_face or s.yaw, want, P("turnSpeed") * step)
	else
		s.gun_face = s.yaw
	end
	if s.iframes > 0 then -- 1 per GFR in every mode; after the roll start so its own step counts
		s.iframes = math.max(0, s.iframes - step)
	end
	-- the +0xb94 lock counts down in free frames and is cleared in any frame with no free range (EXE, Ref 14 #3)
	if s.cmd_lock > 0 then
		if MI(cur_motion(s), s.gfr).free then
			s.cmd_lock = math.max(0, s.cmd_lock - step)
		else
			s.cmd_lock = 0
		end
	end
	s.qlv = qrun_level(s, input) -- for move() on this step only (not packed)
	s.glv, s.gfloor = glv, floor -- final task 4: the same
	return speed, dx, dz
end

-- ---------------------------------------------------------------- 5. the ACTION physics (kairiphys move)
local function move(s, speed, dx, dz, aim) -- aim: the target of now (Attack.carry)
	local step = P("physStep")
	if s.mode == "roll" then
		-- root motion along the facing (+ the carry in the air); no floor -> the h = 0 fall arc under it (Ref 6.2)
		local d = Roll.step_move(s.gfr, root_of("roll") or rollroot, Loco.span_end(s))
		local fx, fz = sin(s.yaw) * d, cos(s.yaw) * d
		if not s.roll_air then
			s.vel.x, s.vel.z, s.vel.y = fx / step, fz / step, 0
			return { x = fx, y = 0, z = fz }, false
		end
		-- root is still summed; the capped carry runs the JUMP physics with the intent zeroed (airBrake; EXE)
		local b = P("airBrake")
		s.carry.x, s.carry.z = s.carry.x * b, s.carry.z * b
		s.vel.x, s.vel.z = s.carry.x, s.carry.z
		fx, fz = fx + s.carry.x * step, fz + s.carry.z * step
		s.air = s.air + step
		local dy = Loco.arc_at(s.arc, s.air) - s.y
		local cap = P("fallMax") * step
		if dy < -cap then
			dy = -cap
		end
		s.vel.y = dy / step
		return { x = fx, y = dy, z = fz }, true
	end
	if QRun.MODES[s.mode] then
		local fx, fz = QRun.physics(s, s.qlv or 1)
		return { x = fx, y = 0, z = fz }, false
	end
	if Glide.MODES[s.mode] then
		-- final task 4: the glide = a speed eased toward GlideSpeed along the facing, the hover brakes (EXE)
		if s.mode == "glide" then
			local v = Glide.speed(sqrt(s.vel.x * s.vel.x + s.vel.z * s.vel.z), s.glv)
			s.vel.x, s.vel.z = sin(s.yaw) * v, cos(s.yaw) * v
		else
			local b = P("glideHoverBrake")
			s.vel.x, s.vel.z = s.vel.x * b, s.vel.z * b
		end
		s.vel.y = -Glide.sink(s.gfloor, s.glv)
		return { x = s.vel.x * step, y = s.vel.y * step, z = s.vel.z * step }, true
	end
	if s.mode == "blow" then
		-- Ref 8.4 / 8.8: brake, + G once, FallMax, move v x 2; the stick is ignored
		local dxz, dy = Hurt.blow_step(s.blow, P("gravity"), P("fallMax"))
		local mv = { x = s.bdir.x * dxz, y = dy, z = s.bdir.z * dxz }
		s.vel.x, s.vel.y, s.vel.z = mv.x / step, dy / step, mv.z / step
		return mv, true
	end
	if s.mode == "flinch" or s.mode == "blowland" or FREEZE[s.mode] or DRIVE[s.mode] then
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
		-- a Drive off the floor stays where it is (D-DF-4), but for a floor within 24 cm (world.floor_high; EXE)
		return { x = 0, y = 0, z = 0 }, DRIVE[s.mode] and offGround and floorHigh ~= false or false -- the push (flinch, the Reflect's slide) is added by Loco.step
	end
	if s.mode == "attack" or s.mode == "limit" then
		-- a ground swing: the root only, in the body yaw (Ref 7.1 / 18.1, EXE; core/attack.lua)
		local up = floats(s)
		local fx, fz, fy = atk_root(s, s.span_a or s.gfr, Loco.span_end(s))
		s.span_a = nil
		if keeps(s) then -- wisdom task 5: his own speed under the swing; the root (if any) on top
			glide(s, speed, dx, dz)
			s.vel.y = 0
			return { x = s.vel.x * step + fx, y = 0, z = s.vel.z * step + fz }, false
		end
		if up or (rises(s) and fy ~= 0) then -- formroot: the root's rise, with no floor under him needed
			if not own() and fy ~= 0 then s.ev.rooty = { gfr = Loco.span_end(s), y = root_of(s.atk).y[math.min(Loco.span_end(s), #root_of(s.atk).y)] } end
			s.vel.x, s.vel.y, s.vel.z = fx / step, fy / step, fz / step
			return { x = fx, y = fy, z = fz }, true
		end
		s.vel.x, s.vel.y, s.vel.z = fx / step, 0, fz / step
		return { x = fx, y = 0, z = fz }, false
	end
	if cast_form(s) then -- formmagic: the form's root move, his own speed (Wisdom, Final: range 42) under it
		local fx, fz = cast_root(s, s.span_a or s.gfr, Loco.span_end(s))
		s.span_a = nil
		if keeps(s) then
			glide(s, speed, dx, dz)
			s.vel.y = 0
			return { x = s.vel.x * step + fx, y = 0, z = s.vel.z * step + fz }, false
		end
		s.vel.x, s.vel.y, s.vel.z = fx / step, 0, fz / step
		return { x = fx, y = 0, z = fz }, floats(s)
	end
	if s.mode == "cast" and not airborne(s) then -- magic task 7: he stands (the cast motions have no root move); the push is added by Loco.step
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
		return { x = 0, y = 0, z = 0 }, false
	end
	if not airborne(s) and keeps(s) then
		glide(s, speed, dx, dz)
		s.vel.y = 0
		return { x = s.vel.x * step, y = 0, z = s.vel.z * step }, false
	end
	if not airborne(s) then
		-- IDLE physics: velocity = intent dir x speed at once, prty Accel / Brake 0 (EXE; kairiphys.cpp
		-- 480-483). Land's range 42 with the intent zeroed and Brake 0 is the same stop.
		s.vel.x, s.vel.z, s.vel.y = dx * speed, dz * speed, 0
		return { x = s.vel.x * step, y = 0, z = s.vel.z * step }, false
	end
	-- JUMP physics (EXE; kairiphys.cpp 534-556): air control per step, then the arc height
	s.air = s.air + step
	if speed > 0 then
		local k = P("airKeep")
		s.vel.x = k * s.vel.x + (1 - k) * dx * speed
		s.vel.z = k * s.vel.z + (1 - k) * dz * speed
	elseif not ((s.mode == "airattack" or s.mode == "airrecover" or s.mode == "airlimit") and s.gfr == 0) then
		-- (an air swing's own start step moves the full launch v: Ref 19's travel v x 2 x (1 - 0.95^n) / 0.05; A212's start
		-- step likewise moves its full 10 cm/GFR, GUESS-light)
		local b = P("airBrake")
		s.vel.x, s.vel.z = s.vel.x * b, s.vel.z * b
	end
	local dy = Loco.arc_at(s.arc, s.air) - s.y
	local cap = P("fallMax") * step
	if dy < -cap then
		dy = -cap
	end
	-- aircombo2 task 3: range 3 NO_GRAVITY holds the height (EXE). Its end starts the arc anew from here
	-- with the vertical speed he has, 0 (EXE @ EXE..EXE: h = apex = 0, clock = v / G, base = y):
	-- a fall from rest, no drop at FallMax. Set on every held step: whatever ends the hold (the range, the motion, a cut, the
	-- feature off) falls the same.
	-- (a form with its own motions: always; formroot, Wisdom's C330 too)
	local held = (((afOn or cswing(s.atk) or own() or formP == Limit.FORM) and s.mode == "airattack") or s.mode == "airlimit") and MI(s.atk, s.gfr).no_gravity
	if held or s.mode == "cast" and MI(s.atk, s.gfr).no_gravity or s.mode == "airwall" and own() and MI("airwall", s.gfr).no_gravity then
		dy = 0
		s.ev.hold = true
		arc_start(s, 0, s.y)
	end
	-- Final's Aerial Recovery E212 (final review 5; DATA slot 160 range 3 from GFR 6; no other form's A212 has the range): the same hold,
	-- then a fall from rest (the range's end starts the arc anew, EXE)
	if s.mode == "airrecover" and MI("airrecover", s.gfr).no_gravity then
		dy = 0
		s.ev.hold = true
		arc_start(s, 0, s.y)
	end
	s.vel.y = dy / step
	local rx, rz = 0, 0
	if s.mode == "cast" and formP ~= 0 then
		rx, rz = cast_root(s, s.span_a or s.gfr, Loco.span_end(s))
		s.span_a = nil
	elseif s.mode == "airattack" or s.mode == "airlimit" then -- no air root translation in the base slots (Ref 19); a root yaw would still apply (subtracted: step_root)
		local a, b = s.span_a or s.gfr, Loco.span_end(s)
		rx, rz = atk_root(s, a, b)
		s.span_a = nil
		if held and own() then -- anti task 6: the root's own height while gravity is off, up and down (DATA, raw mset keys: F333 85.7 cm; Final's E332, slot 732:
			-- 0 at GFR 80, 300 at 120, 400 at 140, -400 at 164, -300 at 180; a floor on the way lands him, no range 49). Every own() form, not Anti only; the arc's
			-- clock ran on as in every range 3 (EXE), so the arc is only moved up with him
			local rise = Attack.root_rise(root_of(s.atk), a, b)
			if rise ~= 0 then
				dy, s.vel.y = rise, rise / step
				s.arc.base = s.arc.base + rise
			end
		end
	end
	if formP == 0 and Attack.carries(s) then -- (ours: Attack.carry)
		local x, y, z = Attack.carry(s, aim, step)
		if x then
			s.vel.x, s.vel.y, s.vel.z = 0, 0, 0 -- (nothing of it stays: a target that is gone, or the end, leaves him at rest)
			arc_start(s, 0, s.y + y)
			s.ev.hold = true
			return { x = x, y = y, z = z }, true
		end
	end
	return { x = s.vel.x * step + rx, y = dy, z = s.vel.z * step + rz }, true
end

local NO_WORLD = { on_ground = true, got_dz = 0, req_dz = 0, ceiling = false }

function Loco.step(s, input, world)
	if world == nil and (airborne(s) or s.takeoff > 0 or s.roll_air or (s.mode == "blow" and (s.gfr > 0 or s.blow_air))) then
		error("kh2sora: Loco.step needs the last move's world while airborne")
	end
	s.ev = {}
	spinOn = input and input.aircombo and true or false -- aircombo1 task 4: the SPIN tracks (root_of)
	rootOn = input and input.formroot and true or false -- formroot: a form's own tracks and windows (own)
	offGround = world ~= nil and world.on_ground == false
	afOn = input and input.airfinish and true or false -- aircombo2 task 3: the range 3 hold, the air trigger 16 lock
	cOn = input and input.abil_c and (s.form or 0) == 0 and true or false -- abilities_c task 3
	if not spinOn then
		spin_rewind(s) -- final review fix 4: the feature went off mid-spin = the term is gone (the tracks are hidden)
	end
	if s.wall_swing_end then
		s.ev.swing_end = true
		s.wall_swing_end = nil
	end
	local was = s.mode
	-- drive task 6: the feature went off in a form / the drive-in: base at once (Review Focus 2); then the form of this step
	local on = input and input.drive_on and true or false
	if not on and ((s.form or 0) ~= 0 or DRIVE[s.mode] or (s.drive_to or 0) ~= 0) then
		if s.mode == "cast" and (s.form or 0) ~= 0 then -- formmagic: base Sora has no such clip
			s.ev.cast_end = "revert"
			if cast_air(s) then arc_start(s, 0, s.y) end
			set_mode(s, cast_air(s) and "fall" or "idle")
		end
		s.form, s.drive_to = 0, 0
		if LIMIT[s.mode] then
			s.ev.limit_end = "off"
			set_mode(s, airborne(s) and "fall" or "idle")
		elseif DRIVE[s.mode] or s.mode == "attack" then
			set_mode(s, "idle")
		elseif s.mode == "airattack" then
			set_mode(s, "fall")
		end
		if airborne(s) then s.adodge_ok = true end -- as every Revert in the air (drive_queue)
		s.ev.revert = "off"
	end
	if not on and s.hjump then
		s.hjump, s.jump_seq = false, "jump" -- drive final fix (T6-M1): off mid High Jump = the plain jump, also packed
	end
	formP = (on and (s.form or 0) ~= 0) and s.form or 0
	if s.mode == "cast" and not (input and input.magic and input.magic.on and (formP == 0 or input.magic.forms)) then -- magic task 7: the feature went off
		s.ev.cast_end = "off"
		set_mode(s, cast_air(s) and "fall" or "idle")
	end
	-- D4 / C4 (kh2sora_feature_chaintime; input.kh2clock): KH2's motion clock and per-frame attack press. Off = the
	-- step clock (0, 2, 4 per step; a press read on its step).
	s.kq = input and input.kh2clock and true or false
	-- D4: the motion showed its GFR 0 on the last step. Taken from the motion pre() runs (review-D4 Important 1): one a
	-- landing / hit / block starts on this step (a new mseq) is never fresh, so its first step shows the same GFR
	-- whatever Sora did on the step before (Land / Reflect 0, flinch / blow 2)
	local gfr0, mseq0 = s.gfr, s.mseq
	collide(s, world or NO_WORLD)
	-- input.hit: applied here, after the last move's result is in the state (height, landing), so an air flinch's arc
	-- starts at the real hit height (Task 6 live H3: a hit applied between steps started it one move low)
	if input and input.connected then
		s.connected = true -- this swing connected (+0x120 bit 25; the server's hit test)
	end
	s.hit_result = nil
	if input and input.hit then
		s.hit_result = Loco.hit(s, input.hit)
		s.ev.hit = true
	end
	-- guard task 3: +0xD70 counts down 1 per GFR in every mode (EXE), before this step's block
	-- so a block's 80 is whole at the end of its step
	s.guard_inv = s.guard_inv or 0
	if s.guard_inv > 0 then
		s.guard_inv = math.max(0, s.guard_inv - P("physStep"))
	end
	s.block_result = nil
	local b = input and input.block
	if b and b.seq ~= nil and b.seq ~= (s.block_done or 0) then
		s.block_result = apply_block(s, b, input.abil_a)
		s.ev.block = true
	end
	local fresh = s.kq and gfr0 == 0 and s.gfr == 0 and s.mseq == mseq0
	floorHigh = world and world.floor_high
	local speed, dx, dz = pre(s, input or {}, fresh, world and world.floor_dist)
	-- A212's NO_HIT (mset slot 162 range 27, GFR 0..16) as GFR left; leaving the mode (Fall, a Land before 16, a swing, a
	-- hit) ends it at once: the next motion has no NO_HIT range
	if s.mode == "airrecover" then
		s.iframes = AerialRec.no_hit_left(s.gfr)
	elseif was == "airrecover" then
		s.iframes = 0
	end
	-- drive task 6: no hit through the drive-in and the entry (DATA range 27 NO_HIT, slots 210 / 215), 0 once they are left
	if DRIVE[s.mode] then
		local left
		if s.mode == "drive" then
			left = P("driveSwap") - s.gfr + entry_len(s.drive_to)
		else
			left = entry_len(s.form) - s.gfr
		end
		s.iframes = math.max(P("physStep"), left)
	elseif DRIVE[was] then
		s.iframes = 0
	end
	-- limit task 7: range 27 NO_HIT of the Limit's motion, nothing else (leaving the Limit ends it)
	if LIMIT[s.mode] then
		s.iframes = Limit.nohit_left(Combo.row(s.atk, formP), s.gfr)
	elseif LIMIT[was] then
		s.iframes = 0
	end
	-- abilities_b task 3: range 27 NO_HIT in a swing; read per step, so the feature going off or a cut ends it at once
	if input and (input.abil_b or input.abil_c) and ATK[s.mode] and s.atk and MI(s.atk, s.gfr).nohit then
		s.iframes = math.max(s.iframes, P("physStep"))
	end
	-- anti task 6: range 27 NO_HIT of a form's own motions (DATA P_EX100_HTLF.mset: F311 0..8, F304 12..44, F303 from 12, F212 0..20): one
	-- step's worth each step, so it is used up on the first step outside the range
	if formP ~= 0 and Forms.DEFS[formP].ownMotions and MI(cur_motion(s), s.gfr).nohit then
		s.iframes = math.max(P("physStep"), s.iframes)
	end
	local mv, air = move(s, speed, dx, dz, input.combo_ctx and input.combo_ctx.aim)
	-- range 29 NO_FALL_OFF: the ledge probe (EXE true in range 29; Ref 16.5): the mover stops him at the edge
	local edge = no_fall_off(s) and P("edgeProbe") or nil
	if s.push.v ~= 0 then -- the hit push (Ref 8.2): a flinch's whole move, an extra on any other mode
		-- a grounded step with an active push runs the ledge probe (EXE true while +0xd30 > 0; Ref 16.5)
		if not air then
			edge = P("edgeProbe")
		end
		local d = Hurt.push_step(s.push)
		mv.x, mv.z = mv.x + s.pdir.x * d, mv.z + s.pdir.z * d
		if s.mode == "flinch" or s.mode == "reflect" or s.mode == "wall" then
			local step = P("physStep")
			s.vel.x, s.vel.z = mv.x / step, mv.z / step
		end
	end
	if GUARD[was] and not GUARD[s.mode] then
		s.ev.guard_end = true
	end
	if Glide.MODES[was] and not Glide.MODES[s.mode] then
		s.bank = nil
		s.ev.glide_end = s.ev.glide_end or (s.ev.landed and "land" or s.ev.hit and "hit" or "cmd")
	end
	local anim = s.mode
	if s.mode == "glide" then
		anim = Glide.motion(s.mode, s.bank)
	elseif HURT[s.mode] then
		anim = s.anim
	elseif ATK[s.mode] then
		anim = s.atk
	elseif s.mode == "jump" and s.hjump then
		anim = "hjump" -- drive task 6: the High Jump's motion (slot 806)
	elseif s.mode == "drive" then
		anim = "drivein" -- drive task 6: A120 (slot 210)
	elseif s.mode == "adodge" then
		anim = "a160" -- master task 4 (slot 810)
	end
	-- B3 (P4): the start of this step's move, back to the frame the new swing began on (KH cm, not part of move; the
	-- mover puts the origin there without drawing the way back: sh_move.lua)
	local rewind = s.rewind
	s.rewind = nil
	-- split (formroot): a form's own swing moves up to 34 u in one step: the glue takes it in parts (stairs, sh_move.lua)
	local split = s.mode == "attack" and own() or cast_form(s) or nil
	formP = 0 -- drive final fix (T6-M3): one Loco steps every player; no form leaks past this step
	return { move = mv, anim = anim, air = air, edge = edge, rewind = rewind, split = split, still = s.takeoff > 0 and s.air < 0 or nil }
end

-- ---------------------------------------------------------------- the ledge grab (core/ledge.lua), around the whole step: a grab and the modes
-- hang / climb never reach the code above. input.ledge = kh2sora_feature_ledge; world.ledge = { move = to the place at the edge, KH cm, yaw =
-- facing the wall } | nil from the mover. ev: hang_start, climb_start, hang_end = "jump" | "lost" | "climbed" | "cut" (a hit, a block, the Drive
-- queue, the feature off: he lets go and the step runs as a fall's)
do
	local step0 = Loco.step
	local function let_go(s)
		set_mode(s, "fall")
		s.hang_off = true
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
		arc_start(s, 0, s.y)
	end
	local function ready() return Ledge.ready(root_of("climb")) end
	function Loco.step(s, input, world)
		local on = input ~= nil and input.ledge and ready()
		local q, b = input and input.drive, input and input.block
		local cut = not on or input.hit ~= nil or q and q.seq ~= nil and q.seq ~= (s.drive_done or 0)
			or b and b.seq ~= nil and b.seq ~= (s.block_done or 0) or not input.drive_on and (s.form or 0) ~= 0
		local edge = world and world.ledge
		local hung = Ledge.MODES[s.mode]
		if hung and cut or not hung and (cut or not edge or world.on_ground or not Ledge.due(s)) then
			if hung then
				let_go(s)
				if world then world.on_ground = false end -- (beside the edge, never a floor)
			end
			local req = step0(s, input, world)
			if hung then s.ev.hang_end = "cut" end
			if s.hang_off and not (airborne(s) or DRIVE[s.mode] or s.mode == "blow" or s.mode == "land" or s.mode == "blowland") then s.hang_off = false end
			return req
		end
		local step = P("physStep")
		s.ev = {}
		s.hit_result, s.block_result = nil, nil
		s.y = s.y + (world and world.got_dz or 0)
		s.guard_inv = math.max(0, (s.guard_inv or 0) - step)
		s.iframes = math.max(0, s.iframes - step)
		s.cmd_lock = math.max(0, (s.cmd_lock or 0) - step)
		local mv = { x = 0, y = 0, z = 0 }
		if not hung then
			set_mode(s, "hang")
			s.ev.hang_start = true
			s.held, s.released, s.no_steer, s.takeoff, s.land_age, s.ceiling_hit = false, false, 0, 0, -1, false
			s.hjump, s.jump_seq = false, "jump"
			s.push.v = 0
			arc_start(s, 0, s.y)
		elseif s.mode == "hang" then
			s.gfr = s.gfr + step
			if not edge or input.jump_pressed and s.gfr >= P("hangDropGfr") then
				let_go(s)
				s.ev.hang_end = edge and "jump" or "lost"
				edge = nil
			elseif Ledge.up(input.stick) then
				set_mode(s, "climb")
				s.ev.climb_start = true
				edge = nil
			end
		else
			s.gfr = s.gfr + step
			edge = nil
			if s.gfr >= P("climbFrames") then
				let_go(s)
				s.ev.hang_end = "climbed"
			end
		end
		if edge then
			s.yaw = edge.yaw
			mv = edge.move
		elseif s.mode == "climb" then
			local root = root_of("climb")
			local x, z = Attack.step_root(s, root, s.gfr, s.gfr + step)
			mv = { x = x, y = Attack.root_rise(root, s.gfr, s.gfr + step), z = z }
		end
		s.want_yaw, s.gun_face = s.yaw, s.yaw
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
		return { move = mv, anim = s.mode, air = true }
	end
end

-- the form P / MI read outside a step (always 0 after Loco.step; drive final fix test hook)
function Loco.step_form()
	return formP
end

-- The mover's ledge probe found no floor (Ref 16.5, EXE): the step's move was cancelled; the push is zeroed
-- here, in the same step, so the next steps ask no probe and the flinch plays on in place (its velocity is the push).
function Loco.edge_stop(s)
	s.push.v = 0
	if s.mode == "flinch" or s.mode == "reflect" or s.mode == "wall" then
		s.vel.x, s.vel.z = 0, 0
	end
	s.ev.edge_stop = true
end

-- ---------------------------------------------------------------- the wall rebound (fx plan task 6)
-- EXE (+0x120 bit 25 "connected", d74 - 1) -> EXE (once per swing): grounded motion 41 = A320 ("wall",
-- slot 164: the push at power 50 along -facing, EXE, then idle), airborne motion 43 = A350 ("airwall", slot 172:
-- the air hop-back EXE with power 50, then Fall). Called by the glue between steps when the swing's blade
-- touched the world (core/wallhit.lua decides when); like a hit it ends the swing. -> true when started (Sora was in a
-- swing). The first Loco step after it shows the motion at GFR 0 (as the Reflect).
function Loco.wall(s, y)
	if not ATK[s.mode] or s.mode == "cast" or LIMIT[s.mode] then -- (a Limit's motion has no rebound: GUESS; a cast has no blade)
		return false
	end
	local air = s.mode == "airattack"
	spin_rewind(s) -- final review fix 4: the rebound cuts a SPIN swing (its push runs along the body yaw)
	s.wall_swing_end = true -- Loco.step clears state.ev first: the event is raised on the next step (not packed: a tick
	                        -- boundary between the call and that step drops it; no consumer reads swing_end outside loco.lua)
	s.atk = nil
	if (s.d74 or 0) ~= 0 then
		s.d74 = s.d74 - 1
	end
	s.connected = true
	s.gfr = -P("physStep")
	s.mseq = Loco.next_seq(s)
	s.held, s.released, s.takeoff, s.no_steer, s.land_age = false, false, 0, 0, -1
	s.roll_air, s.ceiling_hit = false, false
	local fx, fz = sin(s.yaw), cos(s.yaw)
	s.pdir = { x = -fx, z = -fz }
	if air then
		s.mode, s.anim = "airwall", "airwall"
		s.push = { v = 0, total = 0, frames = 0 }
		arc_start(s, P("airFlinchUp"), y or s.y) -- y = the step's resolved height (no pop)
		local v = P("wallPush") * P("hitBackToJump")
		s.vel.x, s.vel.y, s.vel.z = -fx * v, 0, -fz * v
	else
		s.mode, s.anim = "wall", nil
		s.push = Hurt.push_start(P("wallPush"))
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	end
	return true
end

-- ---------------------------------------------------------------- hit (Ref 8.1-8.9)
local function in_air(s)
	-- the ACTION flag (Ref 8.3, EXE): the JUMP action (airborne(): not the take-off, GFR 0..3 on the ground), the
	-- blow action (flags 0x1c1, bit 0 set, Ref 8.9) and the roll's air state
	-- (formroot: GUESS, high up in Valor's A303 a hit is an air flinch too: a ground one would be cut by the fall at once)
	if Board.is(s.mode) then return Board.MOTION[s.mode].at ~= "ground" end
	if s.mode == "trinity" then return true end
	return airborne(s) or s.mode == "blow" or s.roll_air or lifted(s) or (s.mode == "leap" or s.mode == "leapon") and s.takeoff <= 0
end
Loco.in_air = in_air -- (sh_move.lua KH2Sora.InAir)

-- every reaction state takes new hits from its first frame (Ref 8.9); only iframes (roll) and the 80 KH frames after a
-- block (guard_inv, +0xD70: EXE refuse) ignore one.
function Loco.hit(s, hit)
	if hit.react == Hurt.REBOUND then -- his swing met a block (sv_hurt.lua): no hit on him, so his own invulnerable frames do not matter
		if not Loco.wall(s) then return false end
		s.gfr, s.wall_swing_end, s.ev.swing_end = 0, nil, true -- inside Loco.step here (the wall trace calls it after the step)
		return "rebound"
	end
	if s.iframes > 0 or (s.guard_inv or 0) > 0 then
		return false
	end
	local c = Hurt.class(hit.react)
	local caught = c == 5 -- master review I2: a catch's ks1 / ks2 are its hold radii, not push powers
	if c == 5 or c == 6 then
		c = 3 -- class 5 (tornado) / 6 (0x0E): Sora's slots 20-24 are empty: treated as class 3 (our notes)
	end
	if c == 0 then
		return "none"
	end
	local dx, dz = hit.dir.x, hit.dir.z
	local power = caught and 0 or Hurt.flinch_power(hit.ks1, hit.react)
	if c == 1 then -- push only: the mode and motion stay
		s.push = Hurt.push_start(power)
		s.pdir = { x = dx, z = dz }
		return "push"
	end
	-- final review fix 4: a reaction cuts a SPIN swing: its root yaw goes first, so front / back is judged on the body
	-- yaw (GUESS-light: KH2's front test reading the body yaw, not the drawn one, is not traced)
	if ATK[s.mode] then spin_rewind(s) end
	local front = Hurt.from_front(sin(s.yaw), cos(s.yaw), dx, dz)
	local function enter(mode)
		if ATK[s.mode] then -- a hit cancels the swing (Ref 8.6: the reaction motion replaces it)
			s.atk = nil
			if s.mode == "cast" then
				s.ev.cast_end = "hit"
			elseif LIMIT[s.mode] then
				s.ev.limit_end = "hit"
				s.d74, s.d75 = 0, 0
			else
				s.ev.swing_end = true
			end
		end
		s.mode, s.gfr = mode, 0
		s.mseq = Loco.next_seq(s)
		s.held, s.released, s.takeoff, s.no_steer, s.land_age = false, false, 0, 0, -1
		s.roll_air, s.ceiling_hit = false, false
		s.hfront, s.hlow = front, hit.low and true or false
		s.anim = Hurt.anim(mode, front, s.hlow)
		s.push = { v = 0, total = 0, frames = 0 }
		s.pdir = { x = dx, z = dz }
	end
	local function face(toward_attacker)
		local sgn = toward_attacker and -1 or 1
		s.yaw = atan2(sgn * dx, sgn * dz)
		s.want_yaw = s.yaw
	end
	if c == 4 then
		local was_air = in_air(s)
		enter("blow")
		s.adodge_ok = false -- master task 4: this airtime does not start from a ground ACTION
		s.blow_air = was_air
		local up, out = Hurt.blow_speeds(hit.ks1, hit.ks2)
		s.blow = Hurt.blow_start(up, out)
		s.bdir = { x = dx, z = dz }
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
		face(front) -- from the front: faces the attacker; from behind: along the hit (A210 / A213)
		return "blow"
	end
	if in_air(s) then
		-- air flinch: a new 50 cm arc, the horizontal P x HitBackToJump along the hit, faces the attack (Ref 8.3).
		-- GUESS-light: a class 2 (no push) hit in the air gets the arc with no horizontal move.
		enter("airflinch")
		s.adodge_ok = false -- master task 4
		arc_start(s, P("airFlinchUp"), s.y)
		local v = c == 3 and power * P("hitBackToJump") or 0
		s.vel.x, s.vel.y, s.vel.z = dx * v, 0, dz * v
		face(true)
		return "airflinch"
	end
	enter("flinch")
	if c == 3 then
		s.push = Hurt.push_start(power)
	end
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	return "flinch"
end

-- ---------------------------------------------------------------- onto the tram (core/leap.lua), around the whole step as the ledge grab: the modes leap / leapon never reach the code above
do
	local Leap
	if include then
		Leap = include("kh2sora/core/leap.lua")
		assert(Leap, "kh2sora: leap.lua failed to load")
	else
		Leap = require("kh2sora.core.leap")
	end
	local step0 = Loco.step
	local function may(s, kind, world) -- EXE
		if (s.form or 0) == Leap.ANTI or Ledge.MODES[s.mode] then return false end
		local own = Leap.usable(s.mode, s.gfr + P("physStep"), kind)
		if own ~= nil then return own end
		if kind == 1 and (in_air(s) or s.takeoff > 0 or world and world.on_ground == false) then return false end
		return (s.cmd_lock or 0) <= 0 and command_free(s)
	end
	local function start(s, leap, k)
		set_mode(s, k.mode)
		s.held, s.released, s.no_steer, s.land_age, s.ceiling_hit, s.last_drop = false, false, 0, -1, false, 0
		s.roll_air, s.blow_air, s.hjump, s.jump_seq, s.bank, s.spin_yaw = false, false, false, "jump", nil, 0
		s.push.v, s.cmd_lock = 0, 0
		s.hvel.x, s.hvel.z = leap.x * leap.speed, leap.z * leap.speed
		s.takeoff = k.off
		if leap.kind == 1 then s.adodge_ok = true end -- (from the ground, as a jump: EXE)
		s.ev.leap = leap.kind
	end
	local function run(s, k, input, starts)
		local step = P("physStep")
		local a, b = k.turn[1], atan2(s.hvel.x, s.hvel.z)
		for f = s.gfr, s.gfr + 1 do
			if f < a then s.yaw = Attack.turn(s, k.turn[2], b, math.huge) s.want_yaw = s.yaw end
		end
		if s.takeoff > 0 and not starts then
			s.takeoff = s.takeoff - step
			if s.gfr >= k.off then s.takeoff = 0 end
		end
		if s.takeoff > 0 then
			s.vel.x, s.vel.y, s.vel.z, s.gun_face = 0, 0, 0, s.yaw
			return { move = { x = 0, y = 0, z = 0 }, anim = s.mode, air = false }
		end
		if s.ev.leap and k.off == 0 or not s.ev.leap and s.gfr >= k.off and s.air < 0 then
			arc_start(s, k.high, s.y)
			s.vel.x, s.vel.z = s.hvel.x, s.hvel.z
			s.ev.launch = true
		end
		local stick = input.stick
		local speed = k.move and s.gfr >= k.move and intent_speed(stick) or 0
		s.air = s.air + step
		if speed > 0 then
			local keep, to = P("airKeep"), (input.cam_yaw or 0) + (stick.dir or 0)
			s.vel.x, s.vel.z = keep * s.vel.x + (1 - keep) * sin(to) * speed, keep * s.vel.z + (1 - keep) * cos(to) * speed
			s.want_yaw = atan2(sin(to), cos(to))
		else
			s.vel.x, s.vel.z = s.vel.x * P("airBrake"), s.vel.z * P("airBrake")
		end
		s.yaw = Loco.step_turn(s.yaw, s.want_yaw, P("turnSpeed") * step)
		s.gun_face = s.yaw
		local dy = Loco.arc_at(s.arc, s.air) - s.y
		s.vel.y = dy / step
		return { move = { x = s.vel.x * step, y = dy, z = s.vel.z * step }, anim = s.mode, air = true }
	end
	function Loco.step(s, input, world)
		local k, leap = Leap.KINDS[Leap.MODES[s.mode] or 0], input and input.leap
		if not k and not leap then return step0(s, input, world) end
		input = input or {}
		local q, b, w, step = input.drive, input.block, world or NO_WORLD, P("physStep")
		local cut = input.hit ~= nil or q and q.seq ~= nil and q.seq ~= (s.drive_done or 0) or b and b.seq ~= nil and b.seq ~= (s.block_done or 0)
			or not input.drive_on and (s.form or 0) ~= 0
		if leap and (cut or not Leap.KINDS[leap.kind] or not may(s, leap.kind, world)) then leap = nil end
		if k and not leap then
			local got, req = w.got_dz or 0, w.req_dz or 0
			-- his feet are on something again, a ceiling, the last GFR before the top: the rest is any jump's (EXE), with the same curve
			local over = s.takeoff <= 0 and (touched_down(w, got, req) or req > 0 and got / req < P("ceilingStop") and s.air > P("hopMin") or s.air >= s.arc.apex - P("apexEarly"))
			if cut or over then
				set_mode(s, s.takeoff > 0 and "idle" or "fall")
				s.gfr, s.takeoff = -step, 0
				k = nil
			end
		end
		if not k and not leap then return step0(s, input, world) end
		formP = input.drive_on and s.form or 0
		s.ev = {}
		s.hit_result, s.block_result = nil, nil
		s.y = s.y + (w.got_dz or 0)
		s.guard_inv = math.max(0, (s.guard_inv or 0) - step)
		s.iframes = math.max(0, s.iframes - step)
		if leap then
			k = Leap.KINDS[leap.kind]
			start(s, leap, k)
			s.air = -1 -- (not off the ground yet)
		else
			s.gfr = s.gfr + step + (input.kh2clock and s.gfr == 0 and P("firstFrameSkip") or 0)
		end
		local req = run(s, k, input, leap ~= nil)
		formP = 0
		return req
	end
	Loco.Leap = Leap
end

-- ---------------------------------------------------------------- the skateboard (core/board.lua), round the whole step: the modes board_* never reach the code above. Neither riding nor asked: nothing
do
	local step0 = Loco.step
	Board.L = { P = P, set_mode = set_mode, arc_start = arc_start, next_seq = Loco.next_seq, arc_at = Loco.arc_at, wrap = Loco.wrap, step_turn = Loco.step_turn, touched_down = touched_down,
		intent = intent_speed, hit = Loco.hit, class = Hurt.class, push_step = Hurt.push_step, REBOUND = Hurt.REBOUND, GROUND = NO_WORLD,
		aloft = function(s) return in_air(s) or s.takeoff > 0 or s.mode == "jump" or Ledge.MODES[s.mode] ~= nil end,
		free = function(s) return s.takeoff <= 0 and not Ledge.MODES[s.mode] and not LIMIT[s.mode] and command_free(s) and (s.cmd_lock or 0) <= 0 end }
	function Loco.step(s, input, world)
		if not Board.is(s.mode) and not (input and input.board) then return step0(s, input, world) end
		input = input or {}
		local was = Board.is(s.mode)
		formP = 0
		local req = Board.step(s, input, world)
		if req then return req end
		local ev, done = s.ev, s.done
		s.done = nil
		if was then
			-- the step in which he gets off: his presses were the board's
			input = setmetatable({ attack_pressed = false, roll_pressed = false, jump_pressed = false, react_pressed = false, cast_slot = false, item = false, leap = false, board = false }, { __index = input })
			if done then world = NO_WORLD end
		end
		req = step0(s, input, world)
		for k, v in pairs(ev) do if s.ev[k] == nil then s.ev[k] = v end end
		return req
	end
	Loco.Board = Board
end

-- ---------------------------------------------------------------- the gestures (core/gesture.lua), round all of it. Neither one nor asked for one: nothing
do
	local step0, Gesture = Loco.step, nil
	if include then
		Gesture = include("kh2sora/core/gesture.lua")
		assert(Gesture, "kh2sora: gesture.lua failed to load")
	else
		Gesture = require("kh2sora.core.gesture")
	end
	function Loco.step(s, input, world)
		if not s.gest and not (input and input.gesture) then return step0(s, input, world) end
		return Gesture.step(step0, s, input, world)
	end
	Loco.Gesture = Gesture
end

-- ---------------------------------------------------------------- Trinity Limit (core/trinmove.lua), round all of it. Neither in it nor asked for it: nothing
do
	local step0, TrinMove = Loco.step, nil
	if include then
		TrinMove = include("kh2sora/core/trinmove.lua")
		assert(TrinMove, "kh2sora: trinmove.lua failed to load")
	else
		TrinMove = require("kh2sora.core.trinmove")
	end
	TrinMove.L = { P = P, set_mode = set_mode, arc_start = arc_start, arc_at = Loco.arc_at, next_seq = Loco.next_seq, step_root = Attack.step_root, root_rise = Attack.root_rise,
		root = root_of, GROUND = NO_WORLD, LIMIT_REQ = Limit.REQ,
		free = function(s) return s.takeoff <= 0 and not Ledge.MODES[s.mode] and not LIMIT[s.mode] and (s.form or 0) == 0 and command_free(s) end }
	function Loco.step(s, input, world)
		if s.mode ~= TrinMove.MODE and not (input and input.trinity) then return step0(s, input, world) end
		return TrinMove.step(step0, s, input, world)
	end
	Loco.TrinMove = TrinMove
end

return Loco
