-- One boss fight, frame by frame: what the boss entity's Think runs (plan 2 Task 7). Pure: no GMod globals (glue:
-- entities/kh2sora_boss.lua, sv_boss.lua; tests/test_bossrun.lua). Under GMod: include("kh2sora/core/bossrun.lua");
-- LuaJIT: require("kh2sora.core.bossrun").
--
-- It holds the VM (core/bdxvm.lua), the boss object (core/bossobj.lua) and the fight (core/bossfight.lua: the group
-- rules), and the engine-call registry the glue hands in (sv_boss.lua is its single owner under GMod: include re-runs
-- a file, so a second include of core/bdxcall/init.lua would be a new, empty registry).
--   BossRun.new(o) -> run   o = { bytes (the .bdx), def = { tables, motions, motion_sets, motions_exact, default_len,
--       target_height }, mode =
--       "story" | "data", level (Story's; Data = 99), fighters = { id... }, rng (a fresh seed per fight), pos(id) ->
--       x, y, z (boss space: KH2 cm, y down; nil = gone), lock(id), world (core/ring.lua Ring.world), form(handle),
--       registry (core/bdxcall/init.lua), log(line), debug }
--     Spawn argument 2 = 1 for Data, 0 for Story (Roxas reads obj_unit_arg(obj, 2) == 1, research section 5).
--     Runs OBJ_INIT (trigger 0, the boss's handle as its argument) and OBJ_MAIN (trigger 1) once, as tools/bdx_dryrun.lua.
--   BossRun.frame(run) -> events   ONE KH2 frame (60 Hz): every script context steps once (BdxVM.step_all; an
--     OBJ_MAIN that ended starts again next frame, as the dry run, GUESS), then the object (acts, motion, movement:
--     BossObj.update), then the fight's clock and karma drain (BossFight.tick). Returns the boss's drained events
--     (BossObj.drain: effects, sounds, screen; core/bdxcall/world.lua M.line makes their "BOSS ..." lines).
--   BossRun.hits(run) -> { { r, id, row, sub, pos, interval } }   the live attacks (BossFight.attacks_live) that touch a
--     fighter this frame and may hit him: a script attack once; a motion-window attack by KH2's repeat-hit rule (core/rehit.lua: its mark, its row's
--     Interval, sub = the n-th hit's SubId, BossHits.rehit_sub); both only if his hit groups allow it (M4, below). pos, rad = the touching shape's centre (boss space) and radius.
--     Also the fighters his script struck with attack_strike in this frame (2,17; Axel's landing ring): each a hit of that attack, once; pos = where the attack
--     is (nil: nowhere). What his script does for "the player" in a thread of its own it does for each of them: core/bossparty.lua, def.each. The glue
--     hurts him (atkp row `row`, SubId `sub`) and calls report_hit / report_block with the entry
--   o.star(id) -> bool (BossRun.new, optional): nothing can hurt that fighter now, as far as the glue knows (a roll, after a block, Reflect's barrier, the
--     start scene); with untouchable below it answers the script's obj_is_star. def.no_hurting: a fighter without a KH2
--     motion number is never "in a hurt motion" (core/bossgen.lua)
--   o.air(id) -> bool   (optional) that fighter is in the air by himself: some commands are not for him then (floats), obj_is_air. Without it nobody ever is
--   BossRun.can_strike(run, r, id) -> bool    attack_is_strike
--   BossRun.holding(run) -> id | nil          the fighter he holds now (of several bodies: the one captured last, by whichever)
--   BossRun.held(run) -> id | nil             .. whom this body itself holds (run = its view, core/bosskin.lua): two bodies may hold a fighter each
--   BossRun.untouchable(run, id) -> bool      held in a part of a capture motion that nothing can hit (range 27)
--   BossRun.let_go(run, id) -> bool           a blow that throws or flinches him ends his capture motion, so the hold (true: he was held)
--   BossRun.report_hit(run, r, id, h) -> callback | nil   his script's trigger 15 (KEY_HIT), BossFight.attack_hit + the attack's hit callback started as a
--     context (its entry, with its argument: core/bdxcall/battle.lua attack_set_hit_callback)
--   BossRun.report_block(run, r, id, h, kind) -> reflected   the fighter stopped it; kind = sv_hurt's .blocked (window /
--     reflect / deflect / barrier / aerial / leaf) or "invuln" (invulnerable frames). A stop marks the attack on him as a
--     hit does (EXE: KH2 marks the target before its refuse test EXE,
--     so a roll's invulnerable frames end a script attack for him for its life, a motion window until its Interval;
--     plan 4 Task 6 trace). "invuln" is a hit for the attack (flag 2, EXE) and runs its hit callback (fix round
--     1: report_hit minus the damage). A script attack stopped by an attack (window / reflect / deflect = atkp 161 / 162,
--     barrier / aerial = Type 3) whose row's RefactSelf is not 2 is reflected (EXE: flag 0x200, the
--     reflecter = his handle; BossFight.attack_hit "reflect"); a clash and "leaf" run no hit callback. A motion-window attack
--     stopped by an attack staggers HIM by its own row (D-BOSS-37: `stagger` below; BossObj.reflected): true, too
--   BossRun.motion_attacks(run)   (fix round 1; in BossRun.frame after the object's update) his motion-window attacks:
--     each range trigger 10 [atkp, part] / 33 [atkp, part, n] of the playing motion (DATA B_EX390.mset; gen motions[slot]
--     .hits) is an attack while the motion's frame f = floor(time) (the start frame while a blend holds it, D-BOSS-17)
--     is in start <= f < stop (stop -1 = to the end; EXE), dropped the first frame it is not (EXE),
--     and at a new start of the motion or a loop's wrap. Its shapes = his model's collision rows of that part (DATA
--     B_EX390.mdlx, type 6): a row on a bone follows the bone through the drawn pose (gen track per GFR; EXE
--     EXE: the posed bone matrices, D-HIT-1), a row on 0x4000 sits at his object (its feet), then ph up. Each
--     window has its own hit mark and a hit group (M4, below). A row with Power 0 and no pull
--     opens nothing (as core/bodyvol.lua, GUESS). The record has .motion = true, .shapes, .key, .g
--   BossRun.end_frame(run)   the engine drops freed attacks (BossFight.attacks_sweep) and the frame's strikes
--   BossRun.hit_boss(run, id, dmg, karma, react, hit) -> bool   a fighter's hit (BossFight.hit_boss); then, as KH2's
--     battle object hit handler (EXE): the reaction patterns (plan 4 Task 1, EXE) rewrite the kind,
--     the current act's damage callback (BossObj.on_hit) and the script's damage trigger KEY_DAMAGE (6) run with the hit's
--     damage record (core/bdxcall/battle.lua damage_rec: the atkp row's EnemyReaction `react` at +0x27, the kind after
--     the patterns at +0x26), then the battle class's reaction (BossObj.hurt, EXE: hurt motion, knock-back; hit =
--     { arg, ks1, ks2 = the atkp row's KnockbackStrength1 / 2, kills = may it take his last HP: BossFight.spares, the second value returned }; the hit's direction = from the fighter to him, flat: GUESS, KH2's record
--     +0x00 not traced to its writer; hit.arg = +0x24, the struck ball's argument, EXE; nil = 0). After the
--     killing hit too: the act "dead" has begun, and its own code finds him in the air when that blow throws (D-BOSS-72). Each hit has its own record while its trigger lives (plan 3 Task 4 carry 2:
--     a trigger that waits past the frame, or that the tick's step budget left for the next tick, keeps reading ITS
--     hit; run.dmg.live[thread] = address, freed when the context ends, BossRun.frame). No break-out check here (boss
--     fix wave A4): KH2 checks karma at his motion's frame trigger 0x1C (EXE case 0x1C; BossObj.motion_bits
--     -> motion.revenge), so BossRun.frame runs BossFight.revenge_check after his object's frame when it fired, only
--     while he has a "revenge" act and is not dead (D-BOSS-14)
--     hit.atkp = the attack row's number, for the script's 2,45 (Data Axel plan Task 5; nil = 0)
--   BossRun.capture_hits(run, balls) -> { { id, row, sub, pos, ball } }   (Data Axel plan Task 5) the blade that a held fighter throws in his
--     capture motion (Burst Frontier: DATA the second motion of P_EX100.mset's capture 252, range 10) meets the boss: its windows
--     def.captures[slot].blade (the shape of a motion's `hits`; a track is in Sora's frame) are on while start <= f < stop, from his place
--     and facing now, or the script's (pinned). A window hits once, or again after its row's Interval; a new capture is a new attack.
--     balls as BossRun.ally_hits (the first one touched = .ball); nil = a build or a motion without them: his hull, a fighter's size, where his body is drawn.
--     pos = the middle of the blade's shape. Call before end_frame
--   BossRun.blade_held(run) -> bool   somebody is held in a capture with a blade: only then capture_hits has anything to do
--   BossRun.out(run, id, why)   rule 5 (BossFight.out)
--   Reaction commands (plan 3 Task 5, core/bosscmd.lua; spec rule 8: only the fighter he is attacking):
--     * the script's command_override_top goes to the fighter its calling hook runs on (Roxas: a hook on the player he
--       captured in his clash), else to the fighter he holds captured; only while that fighter is in (rule 5); never to
--       rule 7's pick, never passed on;
--     * a chain of commands (core/bosschain.lua, def.chain) is one fighter's from its first command on: until it is over all of this is for him,
--       another's press is refused ("chain"), and the others' hits take HP and do nothing else (hit_skips, hit_boss);
--     * his reaction rows (def.reactions = gen `reactions`, DATA his mdlx collision type 5: group, command, ball / upright
--       ellipsoid at his object + ph up, r, h) offer their command while their group is on (BossObj.group_on) to rule 7's held
--       pick only, when that fighter's body touches the shape (BossRun.touch, the body of his attacks; KH2's is a little smaller: D-BOSS-101). A command with the Require gate (03system cmd
--       Flags bit 6, def.tables.cmd) only while that fighter's captured motion has range 26 = its Require (EXE).
--       A fighter held in a capture is where its root has taken him (def.captures[slot].root, as motions' root; Axel's 254 goes up the wall).
--       A row on a bone is not placed (none for Roxas or Axel, DATA; one "BOSS reaction row on bone" line);
--     * captured fighters (their proxies) step their capture motion each frame after the boss (BossObj.capture_tick).
--     Every fighter handle and the boss's handle are their own records (VM word handle + 4 = handle: KH2 passes an object
--     where the script expects an object record, EXE obj_hook's argument, EXE the callback's player).
--   BossRun.press(run, id, cmd, slot[, late]) -> ok, why   that fighter pressed it (BossCmd.take; late: so many frames ago at most, D-BOSS-94); ok = the script's
--     REACTION_CALLBACK (trigger 11) runs at once with (his object, cmd, the aim record: its first word = the boss)
--     (EXE; argument order: his script reads the command second and uses the third as the
--     object it captures)
--   BossRun.boss_strikes(run) -> { { id, row, sub } }   this frame's attack_strike calls that hit the BOSS with an attack a
--     fighter owns (Roxas: after The End his hook strikes him with row 1839 from the captured player, DATA script); the
--     glue turns them into the fighter's hit on him (sv_boss.lua). Call before end_frame.
--   BossRun.holds(run) -> { [id] = { slot, n, t, len, cam, place, watch } }   (plan 4 Task 7) the fighters held in his capture motion now: a
--     fighter still in (rule 5) whose proxy plays a capture (BossObj.capture: slot = the capture slot, n = its capture count,
--     t = the motion's time in GFR, len = def.captures[slot].len); nobody once the fight is not "on" or he is beaten
--     (run.dead). core/bosscmd.lua BossCmd.hold_sync turns it into what each player is told (sv_boss.lua). Plan 4 Task 7b:
--     place = { x, y, z, yaw } (boss space) when the script placed / turned him (obj_reset_pos / obj_set_pos /
--     obj_set_dir / obj_move_to_space on the player, KH2's clash and take-back): the glue moves the real player there;
--     also when it asks him to turn or to move (o.held_step); place.walk = it has moved him in this hold;
--     cam = the obj_camera_start name aimed at him ("00" clash, "80" take-back, "10" The End), nil = none
--     (or def.watches[slot]: the hold of a command whose own camera is that one, DATA 03system cmd CmdCamera 1 / 3)
--     watch = true: his script called camera_watch in this hold (or in the frame it began): the KH2 camera of that one's screen looks at the boss
--     until camera_reset or the hold's end (EXE: until he moves by himself again)
--   BossRun.cam_resets(run) -> { [id] = how many camera_reset }   those still in, each counted for the last one he held
--   o.face(id) -> yaw (boss space) | nil   (BossRun.new, optional; plan 4 Task 7b) the fighter's own facing for his proxy
--     (obj_dir(player): KH2 reads the player's own; the clash turns him with obj_set_dir(player, obj_dir(...)))
--   o.held_step(id, x, y, z, tx, ty, tz) -> x, y, z   (BossRun.new, optional; boss space; Data Axel plan Task 7b) how far fighter id gets when the script
--     moves him (obj_move_request while he is held) from x, y, z to tx, ty, tz: the glue's walls, ring and floor. Without it the world's own move
--   o.turn(id) -> rad a GFR   (optional) his turning speed for obj_wish_dir while he is held: TurnSpeed of the form he is in (DATA 03system prty,
--     obj+0x134; EXE puts that row's back); without it his own
--     Asked of a fighter who is not held, both calls do nothing. The boss's body pushes a held one as any other (EXE), but not while
--       one hangs on the other, nor one whose motion has range 31: Roxas' Reversal begins with both on one spot, and his script pulls Sora along the line between them
--   run.floor_on, run.floor_due   (Data Axel plan Task 10, core/bossfloor.lua; def.floor) after BossRun.frame: did his floor burn in this frame, and what
--     it takes from whom: { [id] = KH2 HP } | nil, only from those still in. The glue takes it off their health (no hit: nobody blocks it or flinches)
--   BossRun.state(run) -> "on" | "won" | "lost" | "left" (the script made him leave)
--   BossRun.touch(shape, x, y, z[, body]) -> bool   an attack's ball / line against a fighter standing at (x, y, z): an upright
--     body BODY_H tall, BODY_R thick (GUESS, D-BOSS-14). shape.h (a motion row's upright ellipsoid, half height h, half
--     width r: EXE) = (d / (r + BODY_R))^2 + (dy / (h + BODY_R))^2 <= 1 with d the flat distance and dy the
--     height gap to the body (GUESS: KH2's own ellipsoid test against a body not read)
--   BossRun.begin_tick(run)   once per server tick, before its frames: fills the VM's step budget (TICK_STEPS)
--   BossRun.due(clock, dt) -> KH2 frames to run this server tick (core/clock), at most MAX_FRAMES (ours: a hitch never
--     runs a burst of frames; the boss is then slower for that moment)
--   BossRun.gmod_yaw(yaw) -> GMod yaw in degrees (boss space: yaw = atan2(x, z), GMod x = KH2 z, GMod y = -KH2 x)
--   BossRun.body_gmod(x, y, z) -> GMod offset (u) of a boss-space offset (BossObj.body_off: where his body is drawn)
--   A boss whose blows are answered by each fighter for himself (def.own_words, def.rc_all, def.blocked, def.held_met: core/bossgen.lua, Sephiroth's Flash):
--     * his reaction and hit triggers run for the fighter they are about (th.fighter, and th.only for what a hit starts), so "the player pressed Block" is each one's own;
--     * one frame's hits come in this order: the one he aims at, then by distance. The first that makes his script do something decides his act (r.decided; fight.face: that act's "player"),
--       the later ones start none. A friend who blocked too is bounced off for himself: capture BLOCKED.cap, white, camera; Sephiroth does nothing more;
--     * o.grace(id) -> frames (optional): how long a Block pressed in time may still be on its way over that fighter's line. His blow waits so long for it (not in the air: he could not),
--       and as long as the blow on the one he aims at waits, so do the friends': that one counts first;
--     * hits' .refused = true: it met one who is held where nothing can hit him. No harm; the glue reports it as "invuln"
--   o.hp(id) -> KH2 HP   (optional; def.fighter_hp) a fighter's HP as his script reads it (obj_sheet, sheet_hp). Without it: Sora's own at the start
--   BossRun.thrown(run) -> bool, BossRun.thrown_hits(run, balls) -> as capture_hits, .r too   Shadow Flare orbs that a fighter hit or guarded away (core/bossorb.lua) are his attacks:
--     what of them meets the boss now. balls as capture_hits (nil: his lock-on part). Not while he cannot be hit (flag 3: his warps; EXE). Call before end_frame
--   o.visit() -> bool   (optional) the host's switch for def.visit (ours, not KH2; core/bossvisit.lua), asked every frame: at a choice of his main thread the fighter who has hidden far away
--     long enough is his target and the visit's act what he does (fight.face, as for an act that a blow begins). Off, or no def.visit: nothing of it runs
--   run.orbs   the bodies of those orbs still in the air (BossOrb.list, .hit)
--   A body of its own sheet that a fighter carries (def.kin; Saix's claymore; DATA B_EX220_LV99.bdx, its motions 242 and 243):
--     * its windows are that fighter's blows on the boss (BossRun.hits passes them over, blade_held, capture_hits of the body that is struck, .own), its commands are his alone, and "the
--       player" of its script is he. BossRun.carried(run, V) -> id | nil
--     * o.stick(id) -> x, z, w (optional): where his stick points (boss space, unit) and how far, 0 to 1. While the script has him float (obj_hover) it stands at +16 of his record:
--       KH2's object has its wish there (obj+0x10 .. +0x1C, EXE), and the script walks him by it
--   BossRun.held_hit(run, id, react, ks1, dx, dz) -> bool   a blow on one who carries such a thing (boss space, away from who struck). The words of his motion (range 36, DATA 00battle patn)
--     may turn it into a push alone (EXE): he keeps what he carries and is pushed, by the script's addition more (1,348; EXE). -> true: no hurt motion, he stays held
--   def.hit_dir = true: his script reads the way of a blow out of the damage record itself (+0; Saix, DATA B_EX160_LV99.bdx L1213)
--   def.prog(bytes, dir) -> bytes | nil   (optional) his script as this fight's room lies (Saix's moon: core/boss_saix.lua)
local bit = bit or require("bit")
local BdxVM, BossObj, BossFight, Clock, Battle, Units, Rehit, BossHits, BossCmd, BossAlly, Params, BossFloor, BossParty, BossChain, Actor, MoveMath, BossOrb, BossVisit, BdxMath, BossKin, Hurt, Ring
if include then
	Hurt = include("kh2sora/core/hurt.lua")
	BossOrb, BossVisit = include("kh2sora/core/bossorb.lua"), include("kh2sora/core/bossvisit.lua")
	Actor, MoveMath = include("kh2sora/core/actor.lua"), include("kh2sora/core/movemath.lua")
	BossChain = include("kh2sora/core/bosschain.lua")
	BossParty = include("kh2sora/core/bossparty.lua")
	BossFloor = include("kh2sora/core/bossfloor.lua")
	Params = include("kh2sora/core/params.lua")
	Units = include("kh2sora/core/units.lua")
	Rehit, BossHits = include("kh2sora/core/rehit.lua"), include("kh2sora/core/bosshits.lua")
	BossCmd, BossAlly = include("kh2sora/core/bosscmd.lua"), include("kh2sora/core/bossally.lua")
	BdxVM, BossObj = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bossobj.lua")
	BossFight, Clock = include("kh2sora/core/bossfight.lua"), include("kh2sora/core/clock.lua")
	BdxMath = include("kh2sora/core/bdxcall/math.lua")
	BossKin, Ring = include("kh2sora/core/bosskin.lua"), include("kh2sora/core/ring.lua")
	Battle = include("kh2sora/core/bdxcall/battle.lua") -- only its damage record (install is sv_boss.lua's)
else
	Hurt = require("kh2sora.core.hurt")
	BdxVM, BossObj = require("kh2sora.core.bdxvm"), require("kh2sora.core.bossobj")
	Actor, MoveMath = require("kh2sora.core.actor"), require("kh2sora.core.movemath")
	BossOrb, BossVisit = require("kh2sora.core.bossorb"), require("kh2sora.core.bossvisit")
	BossFloor, BossParty, BossChain = require("kh2sora.core.bossfloor"), require("kh2sora.core.bossparty"), require("kh2sora.core.bosschain")
	BossFight, Clock = require("kh2sora.core.bossfight"), require("kh2sora.core.clock")
	Battle, BdxMath = require("kh2sora.core.bdxcall.battle"), require("kh2sora.core.bdxcall.math")
	Units, Params = require("kh2sora.core.units"), require("kh2sora.core.params")
	Rehit, BossHits = require("kh2sora.core.rehit"), require("kh2sora.core.bosshits")
	BossCmd, BossAlly = require("kh2sora.core.bosscmd"), require("kh2sora.core.bossally")
	BossKin, Ring = require("kh2sora.core.bosskin"), require("kh2sora.core.ring")
end

local BossRun = {}
local LIB = { BossRun = BossRun, BossObj = BossObj, BossFight = BossFight, BdxVM = BdxVM, BdxMath = BdxMath } -- (for def.wired: a boss's own file asks for none itself)

BossRun.STEPS = 20000 -- VM steps per context and frame (ours, as BossObj.STEPS: a runaway loop stops, the server does not)
BossRun.MAX_FRAMES = 4 -- KH2 frames per server tick at most (ours)
-- VM steps per server tick for every context together (BdxVM vm.budget, refilled by begin_tick). GUESS (ours): Roxas'
-- script takes at most 1473 steps in one frame offline (tools/bdx_dryrun.lua --obj, B_EX390, 600 / 7200 frames), so a
-- full tick of MAX_FRAMES is ~5900; 50000 = ~8x that. Spent: the scripts wait for the next tick (one log line per fight).
BossRun.TICK_STEPS = 50000
BossRun.BODY_H = 170 -- cm: a fighter's body for the boss's attacks. GUESS (KH2 tests its own hit shapes, not read)
BossRun.BODY_R = 30 -- cm. GUESS
BossRun.DATA_LEVEL = 99 -- spec decision 2: Data stays 99
BossRun.KEY_DAMAGE = 6 -- the damage trigger's key: EXE starts trigger 6 of the object's script, one argument
BossRun.KEY_REACTION = 11 -- REACTION_CALLBACK (PUBLIC Bdxio; EXE starts trigger 0xB)
BossRun.KEY_FALL = 13 -- plan 4 Task 4: EXE starts trigger 0xD when he leaves the floor (Roxas: OBJ_FALL)
BossRun.KEY_LAND = 14 -- anim fix: EXE starts trigger 0xE when he lands (Roxas has none)
BossRun.KEY_HIT = 15 -- his attack met somebody: EXE -> his class's +0xE0 EXE starts trigger 0xF (whom, the attack)
BossRun.KEY_REFLECT = 19 -- EXE starts trigger 0x13 when an attack of his meets another (none of the scripts we know has it)
BossRun.KEY_CALLBACK = 17 -- EXE case 7 starts trigger 0x11 (Axel: OBJ_ANMATR_CALLBACK; Roxas has none)
BossRun.KEY_ANMATR = 16 -- plan 5 Task 2: EXE starts trigger 0x10 (Roxas: OBJ_ANMATR_EFFECT)
BossRun.SHEETS = BdxVM.SCRATCH + 0x350000 -- the fighters' HP for his script (def.fighter_hp), 16 bytes each
BossRun.AIM = BdxVM.SCRATCH + 0x340000 -- the aim record a reaction callback gets (KH2 player+0xDD0 +0x10: EXE of
                                       -- the boss; ours: its first word = the boss's handle, all his script reads)

-- An ordinary enemy's holds (plan 2026-12-28 more-enemies, "holds"); a boss has none of this (run.mob):
--   * A command offered inside a hold: while the held one's motion says so (range 20, core/bossobj.lua offer_in), it is his alone (inner_offers).
--   * An enemy may take hold of a player without a press (Dancer): obj_attach(player, enemy, 0x4002, ends by itself). He stands on the enemy's frame without its own root
--     (EXE 0x4002 = obj+0x808), and each one's root takes them round (DATA: both go 3.6 m to the side, never more than 1.6 m apart). It ends when the ENEMY's motion
--     has no range 13 (carry). From the hold on "the player" of its script is he (fight.used), as he is of every
--     command of the later kinds; not of a row's with free_aim (core/mobrows.lua).
--   * An enemy that hangs on the one it holds (Hook Bat, Bat Cry) is his weapon: its own windows are his blows on the OTHER enemies (DATA atkp 377, 650: Team 1 = Sora's), not
--     blows on players (flung; BossRun.blade_held, capture_hits).
--   * One hold a player: o.taken(id) -> the BossRun of another enemy that holds him, or true = he cannot be held at all (no Sora: the motions are in Sora's models only) | nil.
--     This script finds him captured (p.taken, core/bdxcall 1,101), and an obj_motion_capture of him does nothing.
--   * run.hit_done: the script said of the last hit "this one is done with" (syscall 2,15).
--   BossRun.others(run, x, y, z, r) -> { obj, .. }   ctx.others: the other enemies there, nearest first, from o.others(x, y, z, r) -> { { key, obj, place() } .. }, place()
--     -> x, y, z, dir in this run's space. Each is a stand-in to read: its place and facing here, always as they are now, and a handle of its own that world.obj knows; everything
--     else is read from the real one
local function atkp_of(run) return run.def_tables and run.def_tables.atkp end
BossRun.OTHER0 = 0x7D000000 -- handles of the stand-ins (as BossFight.FIGHTER0: outside VM memory)

local SLOT = { [0] = BossCmd.ATTACK, [1] = BossCmd.RC, [3] = 1, [4] = 2, [5] = 3, [6] = 4 } -- command_override's slots (EXE; core/bdxcall/mob.lua 1,165)
local visit_start, gated -- (below)
-- What his object calls by itself. run: his, or one body's of several (core/bosskin.lua)
local function wire(run, mob)
	local boss, vm, ctx, prog = run.boss, run.vm, run.ctx, run.prog
	boss.aim = function() -- anim fix: range 22 / frame trigger 15 aim at the record his script reads (btlobj_target)
		local x, _, z = Battle.own_target_pos(vm, ctx, boss.handle)
		return x, z
	end
	-- plan 4 Task 4: left above the floor (core/bossobj.lua BossObj.tick) -> his fall trigger, run at once inside the
	-- move (EXE(obj+0x5B0, 0xD)). A script without one: none (GUESS: the object class's
	-- +0x50 not read; the ring's floor then holds him as before, D-BOSS-6).
	if prog.triggers[BossRun.KEY_FALL] then
		boss.on_fall = function() BdxVM.trigger(vm, BossRun.KEY_FALL, {}, BossRun.STEPS) end
	end
	if prog.triggers[BossRun.KEY_LAND] then boss.on_land = function() BdxVM.trigger(vm, BossRun.KEY_LAND, {}, BossRun.STEPS) end end
	-- plan 5 Task 2: an effect his motion started (core/bossobj.lua) -> trigger 16 with (his handle, the element, its
	-- handle), at once inside the motion's frame (EXE). Roxas: element 71 = his ground wave.
	if prog.triggers[BossRun.KEY_ANMATR] then
		boss.on_anmatr = function(id, h) BdxVM.trigger(vm, BossRun.KEY_ANMATR, { boss.handle, id, h }, BossRun.STEPS) end
	end
	if mob and prog.triggers[BossRun.KEY_REFLECT] then
		boss.on_reflect = function(mine, other) BdxVM.trigger(vm, BossRun.KEY_REFLECT, { mine, other }, BossRun.STEPS) end
	end
	if prog.triggers[BossRun.KEY_CALLBACK] then
		boss.on_callback = function(a, b) BdxVM.trigger(vm, BossRun.KEY_CALLBACK, { boss.handle, a, b }, BossRun.STEPS) end
	end
end

function BossRun.new(o)
	local def = o.def or {}
	local data = o.mode == "data"
	local dir, pos = o.dir or 0, { 0, 0, 0 }
	local turned = def.prog and def.prog(o.bytes, dir) or nil
	local prog = BdxVM.load(turned or o.bytes)
	if def.start_at then
		local x, c, s = def.start_at.x or 0, math.cos(dir), math.sin(dir)
		pos = { -def.start_at[1] * s - x * c, 0, -def.start_at[1] * c + x * s }
	end -- KH2's place in the start scene (core/bossintro.lua spots)
	local boss = BossObj.new({
		unit_args = { [2] = data and 1 or 0 }, motions = def.motions, default_len = def.default_len,
		motion_sets = def.motion_sets, motions_exact = def.motions_exact, -- plan 3 Task 3: the hooked sets, missing slots
		target_height = def.target_height, pos = pos, dir = dir,
		groups0 = def.groups0, -- the groups on by default (BossObj.group_on)
		btl_bits = def.btl_bits, patn = def.patn, patn_order = def.patn_order, -- plan 4 Task 1 (BossGen.def)
		fx = def.fx, -- plan 5 Task 2: his element table (core/bossfx.lua)
		guards = def.guards, -- (BossObj.guards)
		points = def.points, -- (BossObj.fixed_point)
		parts = def.scaleparts and def.scaleparts.parts or nil, -- (core/bossdraw.lua switched)
		lands = def.lands or def.kin ~= nil, -- (D-BOSS-369)
	})
	for _, c in pairs(def.captures or {}) do -- the windows of a thrown blade that are two attacks
		local twins = Rehit.twins(c.blade or {})
		for i, w in ipairs(c.blade or {}) do w.twin = twins[i] end
	end
	local fight = BossFight.new({
		boss = boss, fighters = o.fighters, level = data and BossRun.DATA_LEVEL or o.level, data = data, rng = o.rng,
		tables = def.tables, pos = o.pos, lock = o.lock, log = o.log, open = o.open,
	})
	fight.debug, fight.aim_up = o.debug and true or false, def.aim_up
	fight.own = def.own_words ~= nil -- (core/bdxcall/seph.lua)
	fight.returns = def.returns -- (core/bdxcall/battle.lua own_target)
	if fight.debug then -- anim audit: what his motion data has and this runtime does not run, once per type
		for _, g in ipairs(BossObj.gaps(def)) do
			(o.log or print)(("kh2sora: BOSS motion %s %d not run (%d motions, first %s)"):format(g.kind, g.type, g.n, g.first))
		end
	end
	local dead = BossObj.script_gaps(prog.triggers)
	if #dead > 0 then (o.log or print)(("kh2sora: BOSS script triggers not run: %s"):format(table.concat(dead, ", "))) end
	fight.frametime = 1 -- one KH2 frame per step (60 Hz)
	local run = { boss = boss, fight = fight, prog = prog, frames = 0, proxies = {}, limits = {},
		log = o.log or function() end, dmg = { live = {}, free = {}, n = 0 }, def_tables = def.tables,
		reflect = def.reflect, -- D-BOSS-37: ReflectHitBack / ReflectAction by row (core/bossgen.lua)
		clash_rows = def.clash_rows, -- D-BOSS-95
		returns = def.returns, -- (BossRun.thrown)
		rc_slots = def.rc_slots or {}, the_end = def.the_end, -- (hit_skips)
		bg_rows = def.bg_rows, bg_shows = def.bg_shows, pull_def = def.pull, -- (attack_map, pull_due)
		grace = o.grace, wait = {}, captures = def.captures or {}, -- (header)
		watches = def.watches or {}, own = def.own_words ~= nil, rc_all = def.rc_all or {}, blocked = def.blocked, held_met = def.held_met, whitein = {}, blk = {}, -- (header)
		clash_slot = def.clash_slot } -- final fix wave item 4: Roxas' clash motion (core/bossgen.lua)
	-- the boss's world: the glue's (ring, floor, map lines) plus the fighters as objects for the obj calls (a proxy per
	-- fighter handle, its position and facing (o.face) fresh at each lookup; an out fighter has none: BossFight.where is
	-- nil). Plan 4 Task 7b: a proxy the script placed or turned (p.pinned, core/bdxcall/obj.lua) keeps that: to the
	-- frame's end, and while that fighter is held (BossRun.holds .place: the glue moves the real player there)
	local base = o.world or {}
	local world = setmetatable({}, { __index = base })
	local face = o.face
	local none = {}
	local function taken(id) -- (asked once a frame, and anew when one begins: what was asked between two of them, by a blow on it, is older than the others' frames of this tick)
		if not o.taken then return nil end
		local asked = run.asked
		if not asked or asked.n ~= run.frames then asked = { n = run.frames }; run.asked = asked end
		if asked[id] == nil then asked[id] = o.taken(id) or false end
		return asked[id]
	end
	world.obj = function(h)
		local id = BossFight.id_of(fight, h)
		if run.kin and not id then return BossKin.obj(run.kin, h) or base.obj and base.obj(h) or nil end
		if not id then return h == boss.handle and boss or run.guests and BossRun.guest(run, h) or BossAlly.obj(run.ally, h) or BossOrb.obj(run.orbs, h) or base.obj and base.obj(h) or nil end
		local x, y, z = BossFight.where(fight, id)
		if not x then return nil end
		local p = run.proxies[h]
		if not p then
			p = BossObj.new({ handle = h, motions = def.captures }); p.proxy, p.bones_up, p.bones_sway, p.hooked = true, def.fighter_bones, def.fighter_sways, def.hook_holds and function() for _, th in ipairs(run.vm.threads) do if th.hook_on == h then return true end end end or nil; run.proxies[h] = p
			if def.mob then
				p.linger = true
				-- Sora's half turns him to his target (range 22, frame trigger 15: DATA only the Soldier's Cyclone, 252 all through and 253 at frame 6 and to 20). KH2: his own
				-- target record; ours: the one whose command he took (D-MOB-26)
				p.btl_bits = 2
				p.aim = function()
					if not p.capture then return nil end
					p.pinned = true
					return boss.pos.x, boss.pos.z
				end
			end
			if def.leaps then p.linger, p.leap = true, true end
			p.hangs = def.hangs
			if def.fighter_hp then -- his sheet: only the HP of row 0, as it is when it is asked for
				local addr = BossRun.SHEETS + 16 * (h - BossFight.FIGHTER0) / BossFight.STEP
				p.sheet_of = function(vm) BdxVM.poke(vm, addr, math.max(0, math.floor(o.hp and o.hp(id) or Params.soraHp.value))); return addr end
			end
			if o.air then p.airborne = function() return o.air(id) == true end end -- (obj_is_air)
			if not (o.motion or def.no_hurting) then p.hurting = function() return run.hurting ~= nil and run.hurting(id) == true end end -- (BossObj.hurt_now)
			if def.proxied then def.proxied(run, p, id) end
		end
		if o.taken then
			p.taken = taken(id) and true or nil
			p.motions = p.taken and not p.capture and none or p.held_by and p.capture and p.motions or def.captures or none
		end
		if not p.pinned then
			p.pos.x, p.pos.y, p.pos.z = x, y, z
			local yaw = face and face(id)
			if yaw then BossObj.set_yaw(p, yaw) end
		end
		if o.motion and not p.capture then -- what he does himself (his weapons watch it: core/bossally.lua)
			local slot, t, loop = o.motion(id)
			local m = p.motion
			m.slot, m.t, m.blend, m.loop_top = slot or 0, t or 0, 0, loop and -1 or math.huge
		end
		return p
	end
	if o.form then world.form = o.form end
	run.world, run.held_step, run.turn, run.stick = world, o.held_step, o.turn, o.stick
	run.dir = dir -- (how the fight lies)
	run.hurting, run.air = o.hurting, o.air
	run.body, run.lies = def.body, o.lies -- (body_for)
	run.bolt = def.bolt -- (holds: place.bolt)
	run.tgt = o.tgt -- (core/mobrun.lua: one record of each player for all enemies; whoever keeps it lets it run down)
	if o.tgt then run.gkey = tostring(run) .. "|" end
	run.floor_def, run.floor_st, run.floor_on = def.floor, def.floor and BossFloor.new(), false
	if fight.debug and def.motions_exact and atkp_of(run) then
		local any
		for _, a in pairs(atkp_of(run)) do any = any or a.cgroup ~= nil end
		if not any then run.log("kh2sora: BOSS no hit groups in his attack rows (rebuild): both hands of one attack hit as one") end
	end
	local ctx = { boss = boss, world = world, fight = fight, def = def }
	run.ctx = ctx
	run.reactions, run.def_tables = def.reactions or {}, def.tables
	for i, r in ipairs(run.reactions) do r.n = i end -- (prompt_at)
	ctx.cmd_top = function(ids, h) BossRun.cmd_top(run, ids, h) end
	ctx.event = function() return def.stands ~= nil and def.start ~= nil and run.frames < def.start.len + (def.lead or 0) end -- (D-BOSS-472; Roxas, Axel and Sephiroth never ask in their fights)
	ctx.star = function(h)
		local id = BossFight.id_of(fight, h)
		if not id then return false end
		local by = taken(id)
		return BossRun.untouchable(run, id) or by and by ~= true and BossRun.untouchable(by, id) or o.star ~= nil and o.star(id) or false
	end
	run.free_aim = def.mob and def.mob.free_aim or nil
	run.cmds = def.mob and def.mob.cmds or {}
	local command = def.mob and function(who, slot, cmd, _, h) BossRun.cmd_over(who, SLOT[slot], cmd, h) end or BossRun.cmd_boss -- (who: his run, or one body's of several)
	ctx.cmd = function(...) command(run, ...) end
	if def.kin then ctx.decides = function(id, cmd) return not gated(run, cmd, run.proxies[BossFight.handle(fight, id)]) end end
	run.mob, run.ask_others, ctx.teamwork = def.mob ~= nil, o.others, o.teamwork
	ctx.others = function(x, y, z, r) return BossRun.others(run, x, y, z, r) end
	run.chain_def, run.name, run.refuse, run.hit_dir, run.shield_flag, run.own_cams = def.chain, def.name, def.refuse, def.hit_dir, def.shield_flag, def.own_cams -- (own_cams: player_cams leaves "camera" alone; refuse(run, id, cmd) -> why | nil: his own word against a press)
	run.follows, run.throws = def.follows, def.throws -- (follows: his attacks may hang on an effect, 2,61; throws: so may a fighter's, and they meet him: thrown)
	run.party = BossParty.new(def.each)
	ctx.started = function(th, entry, arg, by) BossParty.started(run.party, th, entry, arg, by) end
	ctx.holding = function() return BossRun.holding(run) end
	if def.visit and o.visit then
		run.visit, run.visit_def, run.visit_on = BossVisit.new(fight.ids), def.visit, o.visit
		ctx.act_start = function(b, name, th) return visit_start(run, b, name, th) end
	end
	if def.instead then -- an act that we have not yet: another one in its place
		local start = ctx.act_start or function(b, name) return BossObj.act_start(b, name) end
		ctx.act_start = function(b, name, th) return start(b, def.instead[name] or name, th) end
	end
	if def.walls and not base.edged then ctx.walls = def.walls end -- cm: bg_get_random_pos finds nothing behind KH2's walls, where the ring has not their line (core/bdxcall/world.lua)
	ctx.lid = def.lid -- (his script's lines end under it: bghit_check_line there)
	if def.places then ctx.placed = function(pc, x, y, z) return BossRun.placed(def, dir, pc, x, y, z) end end
	ctx.can_strike = function(r, id) return BossRun.can_strike(run, r, id) end
	local vm = BdxVM.new(prog, (o.registry.lazy or o.registry.table)(ctx), o.log, def.max_ctx, def.own_words)
	vm.count_coverage = false -- live play: no per-step counting
	run.vm = vm
	run.orbs = BossOrb.new()
	world.appear = function(id, th) return BossOrb.appear(run.orbs, id, th) or base.appear and base.appear(id) or 0 end
	run.ally_def = def.ally
	run.ally = BossAlly.new(run, o.registry, o.log)
	if run.ally then
		fight.ally_objs = run.ally.by
		world.appear = function(id) return BossAlly.appear(run.ally, id) or base.appear and base.appear(id) or 0 end
	end
	if def.part then world.part_obj = function(n) return n == def.part and boss.handle or base.part_obj and base.part_obj(n) or 0 end end
	boss.entry, boss.part, run.alone = def.entry, def.part, { run }
	if def.kin then
		run.kin = BossKin.new(run, o.registry, o.log, { def = def, INIT = BossRun.STEPS, STEPS = BossRun.TICK_STEPS, AIM = BossRun.AIM, wire = function(V) wire(V, def.mob) end,
			start_main = BossRun.start_main, cmd_top = BossRun.cmd_top, cmd = command, held = BossRun.held, let_go = BossRun.let_go, party = BossParty.new, started = BossParty.started })
	end
	BdxVM.poke(vm, boss.handle + 4, boss.handle) -- objects are their own records (header)
	for _, id in ipairs(fight.ids) do
		local h = BossFight.handle(fight, id)
		BdxVM.poke(vm, h + 4, h)
	end
	BdxVM.poke(vm, BossRun.AIM, boss.handle)
	if def.wired then def.wired(run, o, LIB) end -- (his own changes to what his script calls: core/boss_xaldin.lua)
	if def.stands then BossObj.stand(boss) end
	BdxVM.trigger(vm, 0, { boss.handle }, BossRun.STEPS)
	BossRun.start_main(run)
	wire(run, def.mob)
	return run
end

-- A place of KH2's room that his script puts somebody at, as this fight lies: the one way for all of them. def.places = { { from, to, stay } .. }: the lines of his script (addresses of its
-- calls) in which obj_set_pos means such a place, cm from the room's middle; every other place it reckons from where somebody is. stay: no farther out than he walks (def.stop)
function BossRun.placed(def, dir, pc, x, y, z)
	for _, r in ipairs(pc and def.places or {}) do
		if pc >= r[1] and pc < r[2] then
			x, y, z = Ring.turned(dir, x, y, z)
			local d = r.stay and def.stop and math.sqrt(x * x + z * z) or 0
			if d > (def.stop or 0) then x, z = x * def.stop / d, z * def.stop / d end
			return x, y, z
		end
	end
	return x, y, z
end

-- OBJ_MAIN (trigger 1): its first slice now; then BossRun.frame runs it inside his update, not with the other threads
function BossRun.start_main(run)
	run.main = BdxVM.trigger(run.vm, 1, {}, BossRun.STEPS)
	if run.main and run.main.pc then BdxVM.own(run.vm, run.main) end
end

-- attack_set_time (plan 5 Task 2; EXE, once a frame before the attack's hit test): t += 1; past `frames` it is
-- freed, so it hits for `frames` GFR; until then both radii = (set_time's pair) x (1 - s) + (set_radius' pair as it is now) x s,
-- s = sin(t / frames x pi / 2)
local function attacks_age(fight)
	for _, r in pairs(fight.attacks) do
		local sh = r.shape
		local tm = sh and sh.time
		if tm and tm.frames > 0 and r.flags % 0x1000 < 0x800 then
			tm.t = tm.t + 1
			if tm.t > tm.frames then r.flags = r.flags + 0x800
			else
				local s = math.sin(tm.t / tm.frames * math.pi / 2)
				sh.r, sh.r2 = tm.r_from * (1 - s) + sh.set_r * s, tm.r_to * (1 - s) + sh.set_r2 * s
			end
		end
	end
end

-- His script's attack against the map (BossGen.BG_ROWS; EXE): only one that has gone more than 2 cm in this frame (flag 4), a line from its last place to its
-- place, without its radius (the rows' +0x28, how far down to look too, is 0 for all of his: DATA). Met: flag 0x10 (a floor) or 8, once, and r.bg = where. One that begins
-- inside something solid (over a map's ceiling) has met it there
local FLOOR_NY = 0.7 -- (ours: what counts as a floor; y down)
function BossRun.attack_map(run, r)
	local s, row, w = r.shape, atkp_of(run), run.world
	local line = w.hit or w.line -- (hit: without the room's invisible edge, core/ring.lua)
	row = row and row[r.atkp_row]
	if not (s and s.pos and s.from and row and math.floor(row.flags or 0) % 2 == 1 and line) then return false end
	local f = r.flags
	if math.floor(f / 4) % 2 == 0 or math.floor(f / 8) % 4 ~= 0 or math.floor(f / 0x800) % 2 == 1 then return false end
	local a, b = s.from, s.pos
	local hit, p, n, solid = line({ x = a[1], y = a[2], z = a[3] }, { x = b[1], y = b[2], z = b[3] })
	if not hit then return false end
	if run.bg_rows and run.bg_rows[r.atkp_row] == "floor" and (solid or not n or n.y >= -FLOOR_NY) then return false end -- (a row of BG_ROWS that only a floor stops)
	r.flags = f + ((not n or n.y < -FLOOR_NY) and 0x10 or 8)
	r.bg = p and { p.x, p.y, p.z } or { a[1], a[2], a[3] }
	-- what shows there (EXE, the Epic exe EXE to EXE): the element of the attack's effect file (its +0x28: r.pax) for this EffectOnHit, on a floor or elsewhere, turned to
	-- where the ground looks (EXE: x = atan2(-ny, its length on the ground), y = atan2(nx, nz)). D-BOSS-567: the four new bosses' only
	local by = run.bg_shows and (row.effect or 0) > 0 and (r.pax == run.boss.handle and run.boss or BossKin.obj(run.kin, r.pax))
	if by then
		local x, y, z = 0, -1, 0
		if n then x, y, z = n.x, n.y, n.z end
		BossObj.event(by, { "hit_bg", row.effect, r.bg[1], r.bg[2], r.bg[3], math.atan2(-y, math.sqrt(x * x + z * z)), math.atan2(x, z), math.floor(r.flags / 0x10) % 2 == 1 })
	end
	return true
end
local function attacks_map(run)
	if not run.bg_rows then return end
	for _, r in ipairs(BossFight.attacks_live(run.fight)) do if run.bg_rows[r.atkp_row] and not r.motion then BossRun.attack_map(run, r) end end
end

-- Hit groups (fix round 1, M4). KH2: an attack has its own mark on a target (+0x20) and a group (+0x24, EXE): its row's
-- ComboGroup when not 0 (DATA atkp +0x2C, gen `cgroup`; none in a gen made before it: 0), else the one it was made with.
-- A fighter's record run.tgt[id] (the target's +0xC98) = { group = the last one that hit him, n = its hits in a row, safe = GFR }:
-- an attack of another group cannot hit while safe > 0, 255 always can (EXE); a hit sets safe = 30 (a
-- player), which runs down each frame he plays no hurt motion (EXE; o.hurting). A refused attack still marks him.
-- The record is the player's own, so with several enemies there is one for all of them (o.tgt = { [id] = record }, sv_mob.lua): an attack of another enemy cannot
-- hit him either. BossRun.age_targets lets it run down then; a group made here gets the enemy's own mark, a row's ComboGroup is the same number for all.
BossRun.SAFE = 30 -- GFR: EXE (0x41F00000)
local ANY = 255
local function new_group(run)
	run.groupn = (run.groupn or 256) + 1 -- (EXE: a counter; above every ComboGroup byte)
	return run.gkey and run.gkey .. run.groupn or run.groupn
end
local function group_for(run, row, given)
	local a = atkp_of(run)
	a = a and a[row]
	local c = a and a.cgroup or 0
	if c ~= 0 then return c end
	return given or new_group(run)
end
-- attack r touches fighter id: may it hit him? -> n (the hits of its group before this one) | nil. Counts it.
local function group_hit(run, r, id)
	run.tgt = run.tgt or {}
	local t = run.tgt[id]
	if not t then t = { n = 0, safe = 0 }; run.tgt[id] = t end
	if not r.grp then r.grp = group_for(run, r.atkp_row, r.group and r.group >= 0 and (run.gkey or "") .. "s" .. r.group or nil) end
	if not (r.grp == t.group or r.grp == ANY or t.safe <= 0) then return nil end
	if r.grp == t.group then t.n = t.n + 1 else t.group, t.n = r.grp, 0 end
	t.safe = BossRun.SAFE
	return t.n
end
function BossRun.age_targets(tgt, n, hurting)
	for id, t in pairs(tgt) do
		if t.safe > 0 and not (hurting and hurting(id)) then t.safe = math.max(0, t.safe - n) end
	end
end

-- D-BOSS-47: he has beaten them all. KH2 runs on until the game over screen: his act goes on, his attacks meet nobody (EXE asks
-- EXE first), he may even begin the next one (PUBLIC DC 380.5 s). Ours, as the user wants it: what he does now ends as it would, no
-- act begins after it, then he stands: his idle, Keyblades as he has them. The one who fell last stays where he aims.
-- The caller asks BossRun.hits no more. o.closed: core/bossobj.lua act_start / act_push
BossRun.GAMEOVER = 252 -- GFR from the last blow to KH2's game over screen: PUBLIC DC 232.25 -> 236.45 s, 380.55 -> 384.7 s
BossRun.STAND_BLEND = 8 -- ours
function BossRun.leave(run, id, x, y, z)
	run.leaving = true
	for _, V in ipairs(run.kin and run.kin.bodies or { run }) do V.boss.closed, V.boss.act_queue = true, {} end
	run.fight.ghost = x and { id = id, x = x, y = y, z = z } or nil
end
local function leave_frame(run)
	local o, m = run.boss, run.boss.motion
	if run.stands or o.act_th or BossObj.is_air(o) then return end
	run.stands = true
	if run.main then
		if run.main.pc then BdxVM.kill(run.vm, run.main) end
		run.main = nil
	end
	-- a motion that ends goes on to its end (a flinch has his idle waiting already), a walk stops
	if m.slot == 0 or #m.push > 0 then return end
	if m.loop or m.none or m.t >= m.len then BossObj.motion_start(o, 0, BossRun.STAND_BLEND, 0)
	else BossObj.motion_push(o, 0, BossRun.STAND_BLEND, 0) end
end

-- The camera calls of this frame that name no player (KH2 has one): they are for the fighter he holds at its end, the last captured. His script calls
-- them just before it captures (camera, watch) or long after (reset: also for one who is free again by then)
local function took(run) -- whom he captured last: this body, when he has several
	if run.kin then return run.fight.took end
	return run.fight.captured
end
local function player_cams(run, evs)
	local p
	for _, e in ipairs(evs) do
		local k = e[1]
		if k == "camera_watch" or k == "camera_reset" or k == "camera" and not run.own_cams and (e[3] == "room" or e[3] == "held") then
			local q = e.who and run.proxies[BossFight.handle(run.fight, e.who)]
			if not q then p = p or run.proxies[took(run) or 0]; q = p end
			if not q then return end
			local p = q
			if k == "camera_reset" then p.watch, p.cam_resets = nil, (p.cam_resets or 0) + 1
			elseif not p.capture then -- nobody held: nobody's
			elseif k == "camera_watch" then p.watch = p.capture_n
			else p.cam, p.cam_n, p.cam_room = e[2], (p.cam_n or 0) + 1, e[3] == "room" or nil end
		end
	end
end

-- The bodies of the boss and of one he holds, KH2's rule for every two objects (header; D-BOSS-34): each one's mover pushes itself out of the other and leaves
-- the other's share for its next step (EXE: obj+0xA48). of = "boss" | "held", whose mover it is. p = the held one, of handle h, still in the fight;
-- p.push = { x, z }: what he is pushed by. His body is on his object, so where his capture motion's root has taken him (rooted)
local SW = Params.pushSoraWeight.value
local rooted
local function bodies(run, h0, p, of)
	local o = run.boss
	if not (p.capture and p.push and BossFight.is_in(run.fight, BossFight.id_of(run.fight, h0))) or o.attach or p.carried == p.capture_n then return end
	local px, py, pz = rooted(p)
	local ph, r, h, w = Actor.body(run.name_of or run.name, BossObj.body_bits(o, true))
	if not ph then return end
	local mine = of == "held"
	local s, sw, g = p.push, p.motion.on[31] and 0 or SW, mine and 1 or -1
	-- (from the mover's body to the other's; push_pen has GMod's axes: x = KH2 z, y = -KH2 x)
	local dx, dz, up = (o.pos.x - px - s[1]) * g, (o.pos.z - pz - s[2]) * g, (py - o.pos.y + ph - Params.pushSoraPh.value) * g
	local a, b = MoveMath.push_pen(dz, -dx, up, Params.pushSoraR.value + r, Params.pushSoraH.value + h, Params.pushMargin.value)
	if not a then return end
	local fa, fb = MoveMath.push_split(mine and sw or w, mine and w or sw)
	local x, z = -b, a
	local ks, ko = mine and -fa or fb, mine and fb or -fa
	s[1], s[2] = s[1] + x * ks, s[2] + z * ks
	BossObj.shove(o, x * ko, z * ko)
end

-- An enemy's frame without the root of its motion (0x4002): x, y, z, facing
local unrooted = BossObj.unrooted
-- The player who hangs on the enemy (header): on its frame, his own root from there, all of it through his own mover from where he stood when it took hold of him, so a wall or a
-- fence between the two keeps him on his side. -> true: done for this frame
local function carry(run, h, p)
	local at, o = p.attach, run.boss
	if not at then return false end
	local id = BossFight.id_of(run.fight, h)
	if at[1] ~= o.handle or not p.capture or not BossFight.is_in(run.fight, id) or o.left or math.floor(at[3] or 0) % 2 == 1 and not BossObj.range_on(o.motion, 13) then
		p.attach, p.attach_local, p.attach_face = nil, nil, nil
		return false
	end
	local x, y, z, dir = unrooted(o)
	local r, lx, _, lz = p.motion.root, 0, 0, 0
	if r then lx, _, lz = BossObj.root_at(r, p.motion.t) end
	local s, c = math.sin(dir), math.cos(dir)
	local tx, tz = x + lz * s - lx * c, z + lz * c + lx * s
	local gx, gy, gz = tx, y, tz
	local from = p.carried == p.capture_n and p.carry_at
	if run.held_step then
		if not from then -- (not from its place: it reaches over a fence and stands where he has no room)
			if p.root_n == p.capture_n then from = { rooted(p) } else from = { BossFight.where(run.fight, id) } end
			if not from[1] then from = { x, y, z } end
		end
		gx, gy, gz = run.held_step(id, from[1], from[2], from[3], tx, from[2], tz)
	end
	p.carry_at = { gx, gy, gz }
	if p.carried == p.capture_n then p.walked = p.capture_n end -- (the first place is a cut)
	p.carried, p.pinned = p.capture_n, true
	BossObj.set_yaw(p, dir)
	if r then
		p.pos.x, p.pos.y, p.pos.z = x, y, z
		p.root_n, p.root_k, p.root_dir, p.root_off = p.capture_n, p.motion.t, p.dir, { x = gx - tx, y = gy - y, z = gz - tz }
	else p.pos.x, p.pos.y, p.pos.z = gx, gy, gz end
	p.move_req, p.push = nil, nil
	return true
end

-- what the script asked of a fighter this frame (header, o.held_step): done for a held one who is still in, dropped for every other
local function held_move(run, h, p)
	local id = BossFight.id_of(run.fight, h)
	local s = p.push
	local k = p.kick -- (held_hit; EXE: this frame's way, then x 0.9 until it is under 1)
	if k and p.capture then
		s = { (s and s[1] or 0) + k.x * k.v, (s and s[2] or 0) + k.z * k.v }
		k.v = k.v * BossObj.KNOCK_DECAY
		if k.v < BossObj.KNOCK_MIN then p.kick = nil end
	else p.kick = nil end
	if s and p.capture and (s[1] ~= 0 or s[2] ~= 0) then p.pinned = true end
	if p.hover and p.capture then p.pinned = true end
	if p.linger and p.capture and BossFight.is_in(run.fight, id) then BossObj.root_walk(p, run.held_step and function(...) return run.held_step(id, ...) end) end
	if not (p.capture and p.pinned and BossFight.is_in(run.fight, id)) then
		p.move_req, p.movement, p.wish_dir, p.push, p.hover = nil, nil, p.dir, nil, nil
		return
	end
	p.push = { 0, 0 }
	p.turn_speed = run.turn and run.turn(id) or Params.turnSpeed.value
	BossObj.held_move(p, 1, s and s[1] or 0, s and s[2] or 0, function(x, y, z, air)
		local o = p.pos
		if run.held_step then return run.held_step(id, o.x, o.y, o.z, x, y, z, air) end
		if run.world.move then return run.world.move(p, x - o.x, y - o.y, z - o.z) end
		return x, y, z
	end)
end

-- where the sticks of those point who float in a hold (header, o.stick), for every script
local function sticks(run, all)
	for h, p in pairs(run.proxies) do
		if p.stuck or p.capture and p.hover then
			local x, z, w = 0, 0, 0
			if p.capture and p.hover then x, z, w = run.stick(BossFight.id_of(run.fight, h)) end
			w = w or 0
			p.stuck = p.capture and p.hover and true or nil -- (once more after it: nothing stays)
			for _, V in ipairs(all) do
				for i, v in ipairs({ w > 0 and x or 0, 0, w > 0 and z or 0, w }) do BdxVM.poke(V.vm, h + 12 + 4 * i, BdxVM.f2b(v)) end
			end
		end
	end
end
-- who carries this body (header) -> id | nil
function BossRun.carried(run, V)
	local at = V.full == false and not V.boss.left and V.boss.attach
	local p = at and run.proxies[at[1]]
	local id = p and p.capture and p.held_by == V.h and BossFight.id_of(run.fight, at[1]) or nil
	return id and BossFight.is_in(run.fight, id) and id or nil
end
-- (header)
function BossRun.held_hit(run, id, react, ks1, dx, dz)
	local h = BossFight.handle(run.fight, id)
	local p, V = run.proxies[h], nil
	if not (p and p.capture and run.kin and p.held_by) then return false end
	V = BossKin.view(run.kin, p.held_by)
	if not V or V.full ~= false then return false end
	local words, m = 0, p.motion
	local f = m.blend > 0 and m.t0_gfr or m.t
	for _, r in ipairs(m.rg or {}) do
		if r[1] == 36 and f >= r[2] and (r[3] < 0 or f < r[3]) and r[4] and r[4][1] then words = bit.bor(words, bit.lshift(1, r[4][1] % 32)) end
	end
	local kind = BossObj.patn_rewrite({ patn = run.boss.def.patn, patn_order = run.boss.def.patn_order, d14 = words, motion = m }, react or 0)
	local class = Hurt.class(kind)
	if class >= 2 then return false end
	local l = math.sqrt(dx * dx + dz * dz)
	if class == 1 and l > 0 then
		local s = Hurt.flinch_power(ks1, kind) + Battle.hitback(run.fight, id)
		if s < 0 then s, dx, dz = -s, -dx, -dz end
		p.kick = { x = dx / l, z = dz / l, v = s * BossObj.KNOCK_K }
	end
	return true
end

-- his burning floor in this frame (header, run.floor_on): right after the script's threads, one of which it is in KH2
local function burn(run)
	local c, fight = run.floor_def, run.fight
	run.floor_on = c ~= nil and not run.leaving and BossFloor.lit(run)
	if not run.floor_on then return end
	local ids = {}
	for _, id in ipairs(fight.ids) do if BossFight.is_in(fight, id) then ids[#ids + 1] = id end end
	run.floor_due = BossFloor.step(run.floor_st, ids, function(id) return run.ctx.star(BossFight.handle(fight, id)) end, c.step)
end

-- He visits who hides (header, o.visit; core/bossvisit.lua). Every start of an act by his script comes through visit_start. st.go = { id, th }: the act in which he chooses runs with id as its
-- target; what it starts is the visit then, if id is still the one. A choice that a hit begins (his answer at 70 %) is not from his main thread and stays as it is
function visit_start(run, o, name, th)
	local st, d, fight = run.visit, run.visit_def, run.fight
	if o ~= run.boss or not st.on then return BossObj.act_start(o, name) end
	local go = st.go
	if go and th == go.th then
		st.go = nil
		if BossVisit.due(st) == go.id and BossObj.act_start(o, d.act) and o.act == d.act then
			fight.face = { id = go.id, th = o.act_th }
			BossVisit.went(st, go.id)
			run.log("kh2sora: BOSS visit " .. tostring(go.id))
			return
		end
		return BossObj.act_start(o, name)
	end
	if not (th == run.main and d.at[name]) then return BossObj.act_start(o, name) end
	local id = not run.leaving and not BossRun.holding(run) and BossVisit.due(st) or nil
	if not BossObj.act_start(o, name) then return end
	st.go = nil
	if id and o.act == name then
		fight.face = { id = id, th = o.act_th }
		st.go = { id = id, th = o.act_th }
	else BossVisit.own(st) end
end
-- once a frame, after his step: how far everybody is from him now
local function visit_frame(run)
	local st, o = run.visit, run.boss
	st.on = run.visit_on() == true
	if not st.on then
		st.go = nil
		return BossVisit.clear(st)
	end
	if run.visit_def.pause[o.act] then return end
	local dists = {}
	for _, id in ipairs(run.fight.ids) do
		local x, y, z = BossFight.where(run.fight, id)
		local p = run.proxies[BossFight.handle(run.fight, id)]
		if x then dists[id] = p and p.capture and 0 or math.sqrt((x - o.pos.x) ^ 2 + (y - o.pos.y) ^ 2 + (z - o.pos.z) ^ 2) end
	end
	BossVisit.tick(st, dists, 1)
end

-- Task 7 pre-live 1a: from HP 0 nothing of his runs here (EXE sets obj+0x9B8 bit 2: the battle
-- object's hit handler skips him; the mission event re_deadboss takes his frames: core/bossfinish.lua runs the act "dead")
local function limit(run, tag, r)
	if r ~= "limit" then return end
	local k = tag:gsub("#%d+$", "")
	if not run.limits[k] then run.limits[k] = true; run.log("BDX step limit " .. k) end
end
-- run in these two: his, or one body's of several (core/bosskin.lua)
local function threads(run)
	BossParty.frame(run) -- (a thread for "the player" that began in the last frame: one for each of the others too)
	run.boss.late = true -- (a motion they start: BossObj.motion_start)
	local res = BdxVM.step_all(run.vm, BossRun.STEPS)
	run.boss.late = nil
	for tag, r in pairs(res) do limit(run, tag, r) end
end
local function update(run)
	BossObj.begin(run.boss, 1, run.world)
	-- boss fix wave A4: his motion passed frame trigger 0x1C this frame (EXE) -> the karma check; only a boss
	-- with a "revenge" act can break out (KH2 starts that act by name; none = nothing, no log line); never once "dead"
	-- has started (Task 7 fix round 1; run.dead returns above anyway)
	local acts = run.boss.acts
	if run.boss.motion.revenge and acts and acts[BossFight.REVENGE] and not run.dead and not run.leaving and not BossChain.shields(run)
		and not (run.shield_flag and BossObj.check_flag(run.boss, 8)) then -- (Xigbar's way back is 10 frames, a flinch's check comes later than that; only one left due by another's hit, ours, D-BOSS-14, could cut it off)
		if BossFight.revenge_check(run.fight) then run.fight.team = nil end
	end
	local main = run.main
	if run.stands then -- (his script starts nothing more)
	elseif main and main.pc then
		local r = BdxVM.resume(run.vm, main, BossRun.STEPS)
		limit(run, main.tag, r)
		if r == "done" then BdxVM.release(run.vm, main) end
	else BossRun.start_main(run) end
	BossRun.dmg_sweep(run)
	BossObj.act_update(run.boss)
	for h, p in pairs(run.proxies) do
		if p.capture and run.world.obj(h) then p.push = p.push or { 0, 0 }; bodies(run, h, p, "boss") end -- (world.obj: his place now)
	end
	BossObj.move(run.boss, 1, run.world)
end
function BossRun.frame(run)
	run.floor_due, run.asked = nil, nil
	if run.dead then run.floor_on = false; return {} end
	local K = run.kin
	local all = K and K.bodies or run.alone
	if run.leaving then for _, V in ipairs(all) do leave_frame(V) end end
	if K and run.stick then sticks(run, all) end
	if run.tgt and not run.gkey then BossRun.age_targets(run.tgt, 1, run.hurting) end
	-- anim fix: KH2's order. The started threads run after the objects of the last frame (task 20500, EXE, past the
	-- new effects' places: core/bossfx.lua); then his own update (EXE): his motion's tick, his script (EXE:
	-- OBJ_MAIN, then the acts), the mover
	for _, V in ipairs(all) do threads(V) end
	if K then
		for _, V in ipairs(K.ghosts) do threads(V) end
		BossKin.hear(K)
	end
	burn(run)
	if K then
		local now = {}
		for i = #all, 1, -1 do now[#now + 1] = all[i] end -- the newest first (EXE); one made meanwhile begins in the next frame
		for _, V in ipairs(now) do BossKin.begin(K, V); update(V) end
		BossKin.sweep(K)
	else update(run) end
	BossOrb.frame(run.orbs)
	for h, p in pairs(run.proxies) do
		BossObj.capture_tick(p)
		if not (p.attach and carry(K and K.by[p.attach[1]] or run, h, p)) then
			for _, V in ipairs(all) do bodies(V, h, p, "held") end
			held_move(run, h, p)
		end
		if p.hangs and p.capture then
			p.hung = nil
			if BossObj.hanging(p) then
				local x, y, z = rooted(p)
				local m = p.motion
				p.hung = { x, y, z, (p.dir or 0) - (m.root and select(4, BossObj.root_at(m.root, m.blend > 0 and m.t0_gfr or m.t)) or 0) }
			end
		end
		if p.pinned and not p.capture then p.pinned, p.cam = nil, nil end -- plan 4 Task 7b: free = his own place again
	end
	if run.ally then BossAlly.frame(run.ally) end
	if run.mob or run.follows then Battle.follow(run.fight, run.boss) end -- (a shock wave that hangs on an effect: 2,61)
	attacks_age(run.fight)
	attacks_map(run)
	for _, V in ipairs(all) do BossRun.motion_attacks(V) end
	BossChain.tick(run)
	if run.visit then visit_frame(run) end
	for _, V in ipairs(all) do
		if V.full == false then V.fight.used = BossRun.held(V) -- (its script's "the player" is who holds it, however he came to it)
		elseif V.fight.used and BossRun.held(V) ~= V.fight.used then V.fight.used = nil end
	end
	if run.mob then
		if not run.free_aim then run.fight.used = run.fight.used or BossRun.holding(run) end -- (from the hold on, pressed or not: header)
		BossRun.inner_offers(run)
	end
	for _, V in ipairs(all) do BossRun.rc_offers(V) end
	BossCmd.tick(run.fight)
	BossFight.tick(run.fight, 1)
	run.frames = run.frames + 1
	if K then
		for _, V in ipairs(all) do if V ~= K.lead then BossFight.drain(V.fight, 1) end end
		BossKin.frame(K)
		for _, e in ipairs(K.evs) do player_cams(e.V, e.evs) end
	end
	local evs = BossObj.drain(run.boss)
	player_cams(run, evs)
	if run.mob then
		for _, e in ipairs(evs) do -- (the calls' word for the grab; the attach itself says the same)
			local p = e[1] == "carry" and run.proxies[e.id and BossFight.handle(run.fight, e.id) or run.fight.captured or 0]
			if e[1] == "star" and e.id then run.stars = run.stars or {}; run.stars[e.id] = run.frames + (e[2] or 0) end -- (1,91 on a player: nothing hurts him so long)
			if p and e[2] and e[2] ~= 0 then p.attach = p.attach or p.capture and { run.boss.handle, e[3] or 16386, 1 } or nil
			elseif p then p.attach = nil end
		end
	end
	for _, id in ipairs(run.whitein) do BossObj.event(run.boss, { "screen", "whitein", 0, who = id }) end -- (friend_block: the frame after)
	if run.whitein[1] then run.whitein = {} end
	return evs
end

-- closest distance between segments p0-p1 and q0-q1 (points as {x, y, z})
local function seg_dist(p0, p1, q0, q1)
	local dx, dy, dz = p1[1] - p0[1], p1[2] - p0[2], p1[3] - p0[3]
	local ex, ey, ez = q1[1] - q0[1], q1[2] - q0[2], q1[3] - q0[3]
	local rx, ry, rz = p0[1] - q0[1], p0[2] - q0[2], p0[3] - q0[3]
	local a, e = dx * dx + dy * dy + dz * dz, ex * ex + ey * ey + ez * ez
	local f = ex * rx + ey * ry + ez * rz
	local s, t
	local function clamp(v) if v < 0 then return 0 elseif v > 1 then return 1 end return v end
	if a <= 1e-9 and e <= 1e-9 then s, t = 0, 0
	elseif a <= 1e-9 then s, t = 0, clamp(f / e)
	else
		local c = dx * rx + dy * ry + dz * rz
		if e <= 1e-9 then t, s = 0, clamp(-c / a)
		else
			local b = dx * ex + dy * ey + dz * ez
			local den = a * e - b * b
			s = den > 1e-9 and clamp((b * f - c * e) / den) or 0
			t = (b * s + f) / e
			if t < 0 then t, s = 0, clamp(-c / a) elseif t > 1 then t, s = 1, clamp((b - c) / a) end
		end
	end
	local x = p0[1] + dx * s - (q0[1] + ex * t)
	local y = p0[2] + dy * s - (q0[2] + ey * t)
	local z = p0[3] + dz * s - (q0[3] + ez * t)
	return math.sqrt(x * x + y * y + z * z)
end

function BossRun.touch(shape, x, y, z, body)
	local p = shape and shape.pos
	if not p then return false end
	-- a script attack without a line is the same ellipsoid with half height r2 (EXE; plan 5 Task 2
	-- fix 1); a line keeps its first radius (Roxas' lines have r2 = r)
	local h = shape.h or (not shape.line and shape.r2) or nil
	if h and h ~= shape.r then
		local R = BossRun.BODY_R
		local head = y - (body and body.head or BossRun.BODY_H)
		if body then y = y - body.foot end
		local dy = 0
		if p[2] > y then dy = p[2] - y elseif p[2] < head then dy = head - p[2] end
		local dx, dz = p[1] - x, p[3] - z
		local a, b = (shape.r or 0) + R, h + R
		return (dx * dx + dz * dz) / (a * a) + dy * dy / (b * b) <= 1
	end
	local feet, head = { x, y - (body and body.foot or 0), z }, { x, y - (body and body.head or BossRun.BODY_H), z } -- y down: the head is at smaller y
	local a = p
	local b = (shape.line and shape.from) or p
	return seg_dist(a, b, feet, head) <= (shape.r or 0) + BossRun.BODY_R
end

-- a script attack has met him: for good, or (def.held_met) for its row's Interval (EXE: the mark goes after so many frames)
local function seen(run, r, id)
	if not (r.hit_ids and r.hit_ids[id]) then return false end
	local gap = run.held_met and r.met_at and r.met_at[id] and (BossHits.row(atkp_of(run), r.atkp_row, r.sub) or {}).interval or 0
	return gap <= 0 or run.frames - r.met_at[id] < gap
end

local function book_of(run, id)
	run.rehit = run.rehit or {}
	local b = run.rehit[id]
	if not b then b = Rehit.new(); run.rehit[id] = b end
	return b
end

-- held in a capture motion with range 27 on: nothing hits him (EXE case 0x1B -> obj+0x18C bit 22, EXE).
-- GUESS-light: the attack does not mark him either
local function untouchable(run, id)
	local p = run.proxies[BossFight.handle(run.fight, id)]
	local star = run.stars and run.stars[id]
	return star ~= nil and run.frames < star or p and p.capture and (p.motion.on[27] or run.mob and BossObj.check_flag(p, 8)) or false -- (flag 8: set on both in the Samurai's duel, DATA M_EX910.bdx)
end
BossRun.untouchable = untouchable
-- The boss (or another body of his, o) is in range 27 of his own motion: nothing hits him (EXE case 0x1B -> obj+0x18C bit 22 -> EXE, which his class's +0xB8
-- EXE asks: EXE ends there, before the HP). The hit is spent on him all the same (EXE), unlike at flag 3 (KH2Sora.BossAway); its karma counts (EXE
-- adds it before EXE), and its sound and his cry are heard (EXE). An ordinary enemy: not asked
-- His flag 8 is the same (EXE asks it first: obj+0x120 bit 8, then the range's bit 22). Asked of a boss with def.shield_flag alone: Xigbar's script needs it, for a hit in the middle
-- of his room's change would leave him with it, and with pattern 9 (cannot be beaten), for good; the older ones' fights were made without
function BossRun.shielded(run, o)
	o = o or run.boss
	return not run.mob and (o.motion.on[27] == true or run.shield_flag == true and BossObj.check_flag(o, 8))
end
-- a hurt motion takes the place of the capture motion on him (EXE -> the player's +0xC0 EXE): no capture any more, so
-- the script sees him gone and the attach ends (EXE, range 13)
function BossRun.let_go(run, id)
	local p = run.proxies[BossFight.handle(run.fight, id)]
	if not (p and p.capture) then return false end
	if p.carried == p.capture_n and p.motion.root then p.left_by = { BossObj.root_at(p.motion.root, p.motion.t) } end -- (where the grab has taken him, not where it began)
	BossObj.dropped(p)
	p.capture, p.pinned, p.cam, p.attach = false, nil, nil, nil
	return true
end

-- the blow that ends a clash or a take-back is for the one he held in it (D-BOSS-95), whoever else stands in its 10 m
local function not_his(run, r, id)
	return run.clash_rows ~= nil and run.clash_rows[r.atkp_row] == true and BossFight.id_of(run.fight, took(BossKin.of(run, r))) ~= id
end

-- where the blows of this run meet him. One whom an enemy's grab carries: where it has taken him by now (body_at; KH2 has him there, EXE; the real player waits where
-- it began). Without it the Dancer's throw, 3.8 m on, met nobody. Every other one, held or not: the real player's place, as it was
local body_at
local function meets_at(run, id)
	local p = run.mob and run.proxies[BossFight.handle(run.fight, id)]
	if p and p.capture and p.carried == p.capture_n then return body_at(run, id) end
	return BossFight.where(run.fight, id)
end

-- the body the blows meet: def.body, but the whole height of one who is thrown down (o.lies: his balls lie on the floor then) or held in a motion of the script's
local function body_for(run, id)
	if not run.body or run.lies and run.lies(id) then return nil end
	local p = run.proxies[BossFight.handle(run.fight, id)]
	return not (p and p.capture) and run.body or nil
end

-- a motion-window attack: the fighters it may hit now (KH2's repeat rule), one entry each, first touching shape
local function motion_hits(run, r, out, taken)
	local fight = run.fight
	local atkp = atkp_of(run)
	for _, id in ipairs(fight.ids) do
		local tk = r.key .. "|" .. id
		if not taken[tk] and not not_his(run, r, id) and (run.held_met or not untouchable(run, id)) and Rehit.can(book_of(run, id), r.key, r.g) then
			local x, y, z = meets_at(run, id)
			for _, s in ipairs(x and r.shapes or {}) do
				if BossRun.touch(s, x, y, z, body_for(run, id)) then
					local n = group_hit(run, r, id)
					local sub = BossHits.rehit_sub(atkp, r.atkp_row, n or run.tgt[id].n)
					local row = BossHits.row(atkp, r.atkp_row, sub) or {}
					if not n then BossRun.report_block(run, r, id, { interval = row.interval or 0 }, "invuln")
					else out[#out + 1] = { r = r, id = id, row = r.atkp_row, sub = sub, pos = s.pos, rad = s.r, interval = row.interval or 0, n = n, refused = untouchable(run, id) or nil } end
					taken[tk] = true
					break
				end
			end
		end
	end
end

-- Whoever blocked parries 12 times after the blow, on its frames + 2, 6 .. 46 (DATA his script: the blows of row BLOCKED.blows; alone each one is a real blow). With friends those blows
-- fly at the one he aims at only, or not at all when that one did not block: BossRun.sparks gives each blocker what is missing, for the eye and the ear alone.
-- run.blk[id] = { at = the blow's frame, last = of his latest parry, n = the next one's place in that row }, until his next such blow flies
local PARRIES, PARRY_FROM, PARRY_EVERY = 12, 2, 4
local function pressed(run, id) return BdxVM.peek_own(run.vm, id, BdxVM.WORK + run.blocked.word) ~= 0 end
-- the blows after a Block, which are nobody's own: for those who blocked. Who did not is struck by his own alone: beside a friend who had blocked he took 22 to 24 instead of 13
local function not_theirs(run, r, id)
	local b = run.blocked
	if not b or r.only ~= nil or r.atkp_row ~= b.blows then return false end
	return not (pressed(run, id) or run.blk[id] ~= nil)
end
-- may this script attack of his hit fighter id now, as far as the two of them go (not: is he safe from its hit group)?
local function may_meet(run, r, id)
	return (r.only == nil or r.only == id) and not seen(run, r, id) and not not_his(run, r, id) and not not_theirs(run, r, id) and (run.held_met or not untouchable(run, id))
end
-- it meets him: one entry in out, or refused and spent when he is safe from its group (EXE)
local function land(run, r, id, out)
	local n = group_hit(run, r, id)
	if not n then return BossRun.report_block(run, r, id, nil, "invuln") end
	local sub = (r.sub or 0) ~= 0 and r.sub or BossHits.rehit_sub(atkp_of(run), r.atkp_row, n)
	out[#out + 1] = { r = r, id = id, row = r.atkp_row, sub = sub, pos = r.shape.pos, refused = untouchable(run, id) or nil }
end

-- attack_is_strike for a fighter (core/bdxcall/battle.lua 2,18). KH2's strike marks him at once; ours at the frame's end: so one of this frame counts as done
function BossRun.can_strike(run, r, id)
	if run.dead or run.leaving or not BossFight.alive(run.fight, id) or not may_meet(run, r, id) or untouchable(run, id) then return false end
	for _, s in ipairs(run.fight.strikes) do if s.atk == r and s.who == id then return false end end
	return true
end

-- the blow that one may block (def.blocked.row): each entry lies in run.wait until it is due (header, o.grace)
local function blocks_wait(run, out)
	local b, fight = run.blocked, run.fight
	for i = #out, 1, -1 do
		local h = out[i]
		if h.row == b.row and h.r.motion then
			table.remove(out, i)
			table.insert(run.wait, 1, { h = h, due = run.frames + (h.refused and 0 or not (run.air and run.air(h.id)) and run.grace and run.grace(h.id) or 0) })
			Rehit.land(book_of(run, h.id), h.r.key, h.r.g, h.interval, fight.now) -- (it is his now: no second one)
		end
	end
	if not run.wait[1] then return end
	local function due(w) return run.frames >= w.due or pressed(run, w.h.id) end
	local first = false -- the one he aims at still has time
	for _, w in ipairs(run.wait) do first = first or w.h.id == fight.pick and not due(w) end
	local left = {}
	for _, w in ipairs(run.wait) do
		local h = w.h
		if not BossFight.alive(fight, h.id) then -- (he is out: it met nobody)
		elseif first or not due(w) then left[#left + 1] = w
		else
			fight.attacks[h.r.handle] = h.r -- (its window may be over: his script asks which attack it was; end_frame drops it again)
			h.refused = untouchable(run, h.id) or nil
			out[#out + 1] = h
		end
	end
	run.wait = left
end
-- one frame's hits: the one he aims at first, then the nearer ones (header)
local function in_turn(run, out)
	if not out[2] then return end
	local fight, p, d = run.fight, run.boss.pos, {}
	for i, h in ipairs(out) do
		local x, _, z = BossFight.where(fight, h.id)
		d[h] = { h.id == fight.pick and -1 or x and (x - p.x) ^ 2 + (z - p.z) ^ 2 or math.huge, i }
	end
	table.sort(out, function(a, b) local x, y = d[a], d[b]; if x[1] ~= y[1] then return x[1] < y[1] end return x[2] < y[2] end)
end

-- whose weapon an enemy is that hangs on the one it holds (header) -> id | nil. The whole motion long: it is let go before its last window (DATA the Bat's 241: 650 from 124 on)
local function flung(run)
	if not run.mob then return nil end
	local o, at, was = run.boss, run.boss.attach, run.flung
	local p = at and run.proxies[at[1]]
	if p and p.capture then
		if not was or was.n ~= o.motion.n then was = { n = o.motion.n, id = BossFight.id_of(run.fight, at[1]) }; run.flung = was end
	elseif not was or was.n ~= o.motion.n then return nil end
	return BossFight.is_in(run.fight, was.id) and was.id or nil
end

function BossRun.hits(run)
	local fight, out, taken = run.fight, {}, {}
	if run.dead then return out end -- Task 7 1a: a beaten boss hurts nobody (EXE, obj+0x9B8 bit 2)
	local his = flung(run)
	for _, r in ipairs(BossFight.attacks_live(fight)) do
		if r.motion then if not (his or run.kin and BossRun.carried(run, BossKin.of(run, r))) then motion_hits(run, r, out, taken) end
		elseif r.shape and r.shape.pos and not r.owner_fighter then -- (a fighter's own: BossRun.ally_hits)
			for _, id in ipairs(fight.ids) do
				if may_meet(run, r, id) then
					local x, y, z = meets_at(run, id)
					if x and BossRun.touch(r.shape, x, y, z, body_for(run, id)) then land(run, r, id, out) end
				end
			end
		end
	end
	for _, s in ipairs(fight.strikes) do -- his script's attack_strike on a fighter: a hit without a shape
		local r, id = s.atk, s.who
		if id and not r.owner_fighter and BossFight.alive(fight, id) and may_meet(run, r, id) then
			local met = false
			for _, h in ipairs(out) do met = met or h.r == r and h.id == id end -- (struck twice, or its shape met him in this frame)
			if not met then land(run, r, id, out) end
		end
	end
	if run.blocked then
		blocks_wait(run, out)
		for _, h in ipairs(out) do
			local k = h.refused and h.row == run.blocked.blows and run.blk[h.id]
			if k then k.last = run.frames end
		end
	end
	if run.own then in_turn(run, out) end
	return out
end

-- this attack is done with that fighter
local function seen_by(run, r, id)
	r.hit_ids = r.hit_ids or {}
	r.hit_ids[id] = true
	if run.held_met then r.met_at = r.met_at or {}; r.met_at[id] = run.frames end
end

-- a fighter's Guard / Reflect / Leaf Bracer / invulnerable frames stopped the hit (plan 3 Task 4): the attack is done with
-- him, no hit flag, no hit callback (plan 4 Task 6: a clash of two attacks reflects a script attack, report_block)
-- a landed (or stopped) hit marks the attack on that fighter
local function mark(run, r, id, h)
	if r.motion then
		Rehit.land(book_of(run, id), r.key, r.g, h and h.interval or 0, run.fight.now)
	else
		seen_by(run, r, id)
	end
end

-- plan 4 Task 6: the stops that are attacks. A Guard / Reflect / deflect window (sv_hurt kinds window / reflect / deflect:
-- atkp 161 / 162, Type 2) and the Reflect spell's barrier / the Aerial Recovery bubble (barrier / aerial: Type 3) are KH2
-- attacks; two attacks that meet (EXE, table EXE) each run EXE, which sets the attack's
-- flag 0x200 and its reflecter (+0x90 = the other attack's owner) unless its own row's RefactSelf (atkp +0x13, DATA) is 2.
-- Leaf Bracer and invulnerable frames are no attack (no clash). A script attack only (flag 0x100: KH2 runs no owner
-- reaction for it, EXE +0xD0); a motion window has the owner's reaction instead (`stagger`, D-BOSS-37).
-- These kinds trust sv_hurt / core/guard.lua's Type table (EXE): it says the stop met the attack. Roxas'
-- script attacks are Type 1 (only barrier / aerial meet them); a later boss with Type 2 / 3 script attacks needs that
-- table's Type 2-2 / 3-x cells checked there, not here.
local CLASH = { window = true, reflect = true, deflect = true, barrier = true, aerial = true }

-- his swing met a block: his class's answer (EXE -> vtable +0xD0 = EXE, D-BOSS-37). Only HIS row counts, never
-- what he met: RefactSelf 2 = nothing; else once an attack (flag 0x40) ReflectedMotion + ReflectHitBack end his act and
-- ReflectAction starts one. Not modelled: his script's trigger 0x13 and the act row's +0x18 callback, which KH2 runs first
-- (Roxas has neither, DATA; a boss with the callback: met). Ours for the flag 0x40: a window of a motion he has left already answers no more (its other hand's row,
-- or a second fighter's Guard in the same frame; KH2 restarts the same motion there: no difference). -> true: he staggers
-- An enemy's act may have a callback for it (act row +0x18, core/bossobj.lua reflected(o, { mine, other })): KH2 runs that first, at every such meeting. other = the attack that
-- stopped it, whose owner and row the script asks for (Large Body: atkp 122, Sora's held Guard; h.by = { id, atkp }, sv_mobhit.lua)
local GUARD = 161 -- DATA atkp: Sora's own Guard
local function guard_attack(run, id, by)
	local fight = run.fight
	local hd = BossFight.handle(fight, by and by.id or id)
	fight.atk_n = (fight.atk_n or 0) + 1
	local h = Battle.ATK0 + Battle.ATK_STEP * fight.atk_n
	fight.attacks[h] = { handle = h, atkp_row = by and by.atkp or GUARD, sub = 0, motion = true, owner = hd, owner_fighter = by and by.id or id, pax = hd,
		flags = 0x900, reflecter = 0, shape = { pos = nil, r = 0 }, shapes = {} } -- (over already: gone with this frame)
	return h
end
-- a boss's act that hears of it (Saix's calm combo, DATA B_EX160_LV99.bdx L5702: it asks whether the attack that stopped him is the player's, turns to him and answers). KH2 has one
-- player: ours is the one who stopped it, for as long as the act runs that comes of it
local function met(run, o, r, id, by)
	local fight = run.fight
	local face, used, th = fight.face, fight.used, o.act_th
	fight.used = id
	BossObj.reflected(o, { mine = r.handle, other = guard_attack(run, id, by) })
	fight.used = used
	if o.act_th ~= th and o.act_th then fight.face = { id = id, th = o.act_th } else fight.face = face end
end
local function stagger(run, r, id, row, by)
	local o = run.boss
	if run.mob and BossObj.struck and not (run.dead or o.left) then BossObj.reflected(o, { mine = r.handle, other = guard_attack(run, id, by) })
	elseif not (run.dead or o.left or o.act_wait) and BossObj.hears_met(o) and BossFight.alive(run.fight, id) then met(run, o, r, id, by) end
	if row.refself == nil or row.refself == 2 or (row.refmotion or 0) == 0 then return false end
	if run.dead or o.left or r.mn ~= o.motion.n or not BossFight.alive(run.fight, id) then return false end
	local x = run.reflect and run.reflect[r.atkp_row] or {}
	if not BossObj.reflected(o, { slot = row.refmotion, push = x.push, act = x.act }) then return false end
	run.log(("kh2sora: BOSS stagger by=%s row=%d slot=%d act=%s"):format(tostring(id), r.atkp_row, row.refmotion, tostring(x.act)))
	return true
end

-- -> true when the stop reflected the attack (attack_is_reflect / attack_reflecter now answer it). Hit callbacks (fix
-- round 1): a clash runs none (+0x98 is a body hit's: EXE marks the fighter's +0xC98 first, so the body never
-- reaches EXE; a clash runs the attack's +0xA4 one, which Roxas never sets). A refused body hit ("invuln") is a
-- hit for the attack: EXE sets flag 2 and marks the target, then +0xC0 refuses
-- (+0xB8 = EXE) and the +0x98 callback runs anyway (EXE, no test on the refuse): as
-- report_hit, minus the damage. "leaf" stays a plain stop (GUESS: Leaf Bracer's path through +0xB8 / +0xC0 not traced).
function BossRun.report_block(run, r, id, h, kind)
	if kind == "invuln" then
		BossRun.report_hit(run, r, id, h)
		return false
	end
	local reflected = false
	if r.motion and CLASH[kind] then
		reflected = stagger(BossKin.of(run, r), r, id, BossHits.row(atkp_of(run), r.atkp_row, h and h.sub or r.sub) or {}, h and h.by)
	elseif CLASH[kind] then
		local row = BossHits.row(atkp_of(run), r.atkp_row, r.sub)
		-- no row / no RefactSelf column (an older gen): nothing to read, no reflect. An out fighter reflects nothing (rule 5)
		if row and row.refself ~= nil and row.refself ~= 2 and BossFight.alive(run.fight, id) then
			BossFight.attack_hit(run.fight, r, id, "reflect")
			BossOrb.thrown_back(run.orbs, r, id)
			reflected = true
		end
	end
	-- every stop marks the attack on that fighter (a clash: EXE marks his +0xC98 unless the partner is a Type 2 / 3
	-- row with RefactSelf 2, i.e. not for his attack meeting our row 162, but then our 162's own run marks Sora's body)
	mark(run, r, id, h)
	return reflected
end

-- what the winner's blades hit now (core/bossally.lua); balls = where the boss is hit, boss space { {x, y, z, r} .. }. Call before end_frame
-- (only while ally_swings: they fight for somebody now)
function BossRun.ally_swings(run) return run.ally ~= nil and run.ally.was end
function BossRun.ally_hits(run, balls) return run.ally and BossAlly.hits(run.ally, balls) or {} end

-- A friend who blocked the blow as well (header): what his script does for "the player" in the act that a Block starts (DATA rc_success, L10598), without that act: the white, the shot at
-- him, Sora's own motion, turned away from him
local function friend_block(run, id)
	local o, fight, h = run.boss, run.fight, BossFight.handle(run.fight, id)
	local p = run.world.obj(h)
	if not p then return end
	fight.capture_ids = (fight.capture_ids or 0) + 1
	if BossObj.capture(p, run.blocked.cap, 0, fight.capture_ids) == 0 then return end
	BossObj.motion_push(p, 0, 0, 0)
	BossObj.set_dir(p, p.pos.x - o.pos.x, 0, p.pos.z - o.pos.z)
	p.pinned = true -- (as the script's own turning of him: core/bdxcall/obj.lua)
	BossObj.event(o, { "screen", "whiteout", 0, who = id })
	BossObj.event(o, { "camera_watch", o.handle, who = id })
	run.whitein[#run.whitein + 1] = id
end
-- his script's trigger 15 for that fighter (header)
local function hit_trigger(run, r, id)
	local o, fight, h = run.boss, run.fight, BossFight.handle(run.fight, id)
	local p, act = run.world.obj(h), o.act_th
	local held, later = p and p.capture_n, r.decided ~= nil
	BdxVM.trigger(run.vm, BossRun.KEY_HIT, { h, r.handle }, BossRun.STEPS, { fighter = id, only = id, no_act = later or nil })
	if o.act_th ~= act and o.act_th then
		r.decided = id
		fight.face = { id = id, th = o.act_th }
	elseif p and p.capture_n ~= held then r.decided = r.decided or id end
	local b = run.blocked
	if b and r.atkp_row == b.row and pressed(run, id) then
		run.blk[id] = { at = run.frames, last = run.frames - PARRY_EVERY, n = 0 }
		if later then friend_block(run, id) end
	end
end

-- the parries that no blow of his stands for (above) -> { { id, at = where it sparks, boss space } .. }. Each frame, after its hits
function BossRun.sparks(run)
	local out = {}
	if not run.blocked or run.dead then return out end
	for _, id in ipairs(run.fight.ids) do
		local k = run.blk[id]
		local age = k and run.frames - k.at
		if k and BossFight.alive(run.fight, id) and k.n < PARRIES and age >= PARRY_FROM + PARRY_EVERY * k.n then
			k.n = k.n + 1
			local at = run.frames - k.last >= PARRY_EVERY and BossRun.parry(run, id, { run.boss.pos.x, nil, run.boss.pos.z })
			if at then k.last = run.frames; out[#out + 1] = { id = id, at = at } end
		end
	end
	return out
end

-- what a fighter threw back at him (header)
local function his_throw(run, r) return r.owner_fighter ~= nil and not run.ally and r.shape ~= nil and r.shape.pos ~= nil and (r.shape.r or 0) > 0 end
function BossRun.thrown(run)
	if run.orbs.n == 0 and not run.returns and not run.throws then return false end -- (def.returns: Xigbar's shots, sent back; def.throws: Xaldin's wind, a fighter's own)
	for _, r in ipairs(BossFight.attacks_live(run.fight)) do if his_throw(run, r) then return true end end
	return false
end
function BossRun.thrown_hits(run, balls)
	local o, out = run.boss, {}
	if run.dead or BossObj.check_flag(o, 3) then return out end
	if not balls then
		local x, y, z = BossObj.aim(o)
		local t = Actor.target({ GetBossName = function() return run.name end })
		balls = { { x = x, y = y, z = z, r = t.r } }
	end
	for _, h in ipairs(BossAlly.hits({ run = run, by = {} }, balls)) do
		if his_throw(run, h.r) then
			h.r.flags = (bit or require("bit")).bor(h.r.flags, 2) -- (his script: attack_is_hit)
			out[#out + 1] = h
		end
	end
	return out
end

-- The attack's hit callback in the script, with three values (EXE, count 3): the argument it was set with, the struck one's object, the
-- attack. The object is a record of ours that holds its handle; x, y, z = its bone word 0x4001, the middle of its body (core/bdxcall/obj.lua 1,83). Only the
-- Samurai's duel uses one here (M_EX910.bdx 1494: the flash where the last blow meets, element 13 on the two of the duel, 14 on the others): without the second and
-- the third the script played it nowhere
local STRUCK = 0x7D000000 -- (ours: the handle of another enemy, which is no object of this run)
local RECS = 32 -- records in use at once (ours; a callback is over in the frame after its hit)
local SORA_UP = 85 -- cm (DATA P_EX100.mdlx collision row type 1: root, 85 up)
local function run_callback(run, r, h, x, y, z)
	local cb = r and r.callback
	if not (cb and cb.entry and cb.entry ~= 0) then return end
	run.cbn = (run.cbn or 0) + 1
	run.cbrec = run.cbrec or {}
	local i = run.cbn % RECS
	local rec = run.cbrec[i] or BdxMath.alloc(run.vm, 16)
	run.cbrec[i] = rec
	BdxVM.poke(run.vm, rec + 4, h)
	run.ctx.struck = run.ctx.struck or {}
	run.ctx.struck[rec] = { x, y, z }
	BdxVM.spawn(run.vm, cb.entry, { cb.arg or 0, rec, r.handle or 0 }, "hitcb" .. cb.entry .. "#" .. run.cbn)
end
-- an attack of the player's that this run's script made (core/bdxcall/battle.lua "pattack") met an enemy: own = this one, else another (boss space, its middle)
function BossRun.struck(run, r, own, x, y, z) run_callback(run, r, own and run.boss.handle or STRUCK, x, y, z) end

function BossRun.report_hit(run, r, id, h)
	-- Roxas: his clash's last blow (row 1836) binds his element 70 on whom it hit, the white burst (DATA B_EX390.bdx L38). Before the
	-- attack's own callback, also for a hit that invulnerable frames refuse
	run = BossKin.of(run, r)
	if run.own and r then hit_trigger(run, r, id)
	elseif run.vm and not (run.kin and run.boss.left) then BdxVM.trigger(run.vm, BossRun.KEY_HIT, { BossFight.handle(run.fight, id), r and r.handle or 0 }, BossRun.STEPS) end
	local cb = BossFight.attack_hit(run.fight, r, id, "hit")
	mark(run, r, id, h)
	if cb then
		local x, y, z = run.fight.pos(id)
		run_callback(run, r, BossFight.handle(run.fight, id), x or 0, (y or 0) - SORA_UP, z or 0)
	end
	return cb
end

function BossRun.end_frame(run)
	BossFight.attacks_sweep(run.fight)
	run.fight.strikes = {}
end

-- ------------------------------------------------------------------ his motion-window attacks (fix round 1)
local PULL = 5 -- atkp EnemyReaction 5 (a catch: lands with Power 0, core/bodyvol.lua)

local function win_close(r)
	if r.flags % 0x1000 < 0x800 then r.flags = r.flags + 0x800 end -- freed: BossFight.attacks_sweep drops it
end

-- the window's shapes at motion frame f, boss space (KH2 cm, y down): the row's point (+x left, +y up, +z forward of
-- object o, KH cm) turned by its yaw, from its position
local function win_shapes(o, w, f)
	local a = BossObj.facing(o)
	local sn, cs = math.sin(a), math.cos(a)
	local px, py, pz = o.pos.x, o.pos.y, o.pos.z
	local d = o.leap and o.root_n == o.capture_n and o.root_off -- (the track has the way of the motion's root in it; this is what the world made of it)
	if d then px, py, pz = px + d.x, py + d.y, pz + d.z end
	local list = {}
	for _, s in ipairs(w.shapes or {}) do
		local l = s.track and s.track[f] or (not s.track and s.at) or nil
		if l then
			list[#list + 1] = { pos = { px + l[3] * sn - l[1] * cs, py - l[2], pz + l[3] * cs + l[1] * sn },
				r = s.r, h = s.kind == 0 and s.h or nil }
		end
	end
	return list
end
local function win_place(o, r, w, f)
	local list = win_shapes(o, w, f)
	r.shapes, r.shape = list, list[1] or { pos = nil, r = 0 }
	r.g = (r.g or -1) + 1 -- its own age, GFR: what the row's Interval counts (the motion's frame goes back at a loop)
end

-- A blow meets the Keyblade of a held one whose own half guards then (gen captures[slot].key.guard; DATA Sephiroth's 252 and 253: atkp 1719, type 2,
-- RefactSelf 2 = the deflect that only sparks, EXE). at = the blow's place (boss space) -> where it sparks: on the guard's ball, on the
-- side of the blow (EXE; at[2] nil: as high as the ball) | nil
function BossRun.parry(run, id, at)
	local p = run.proxies[BossFight.handle(run.fight, id)]
	local key = p and p.capture and p.motions[p.capture_slot].key
	if not (key and at) then return nil end
	local m = p.motion
	local f = math.floor(m.blend > 0 and m.t0_gfr or m.t)
	for _, w in ipairs(key.guard or {}) do
		if f >= w.start and (w.stop < 0 or f < w.stop) then
			local s = win_shapes(p, w, f)[1]
			if s then
				local x, y, z = at[1] - s.pos[1], (at[2] or s.pos[2]) - s.pos[2], at[3] - s.pos[3]
				local d = math.sqrt(x * x + y * y + z * z)
				if d < 1e-3 then x, y, z, d = 0, -1, 0, 1 end
				return { s.pos[1] + x / d * s.r, s.pos[2] + y / d * s.r, s.pos[3] + z / d * s.r }
			end
		end
	end
	return nil
end

function BossRun.motion_attacks(run)
	local o, fight = run.boss, run.fight
	local st = run.mw
	if not st then st = { open = {}, serial = 0 }; run.mw = st end
	local m = o.motion
	local hits = m and not m.none and m.hits or nil
	local f = hits and math.floor(m.blend > 0 and m.t0_gfr or m.t) or nil
	if st.n ~= (m and m.n) or not f then -- another start, or no windows
		for _, r in pairs(st.open) do win_close(r) end
		st.open, st.serial, st.n = {}, st.serial + 1, m and m.n
	elseif st.f and f < st.f then st.serial = st.serial + 1 end -- the loop wrapped: windows opening from now on are new attacks;
	-- one that is on in this frame and was in the last stays the same (EXE: its part's bit in both)
	st.f = f
	if not hits then return end
	local atkp = atkp_of(run)
	if o.new_group then st.last, o.new_group = new_group(run), nil end -- his frame trigger 25 (EXE)
	for i, w in ipairs(hits) do
		local live = f >= w.start and (w.stop < 0 or f < w.stop)
		local r = st.open[i]
		if r and not live then win_close(r); st.open[i] = nil; r = nil end
		local a = atkp and atkp[w.atkp]
		if live and not r and a and ((a.power or 0) > 0 or a.react == PULL) then
			fight.atk_n = (fight.atk_n or 0) + 1
			local h = Battle.ATK0 + Battle.ATK_STEP * fight.atk_n
			r = { handle = h, atkp_row = w.atkp, sub = 0, group = nil, motion = true, owner = o.handle, pax = o.handle,
				key = (run.tag or "") .. "m" .. st.serial .. ":w" .. i, flags = 0x101, body = run.h, -- (tag, h: core/bosskin.lua)
				 mn = m.n, -- mn: the motion start it belongs to
				grp = group_for(run, w.atkp, (w.n or 0) > 0 and st.last or nil), -- M4: a third value above 0 = the last one's
				callback = nil, reflecter = 0, shape = { pos = nil, r = 0 }, shapes = {} }
			fight.attacks[h] = r
			st.open[i], st.last = r, r.grp
			if run.blocked and w.atkp == run.blocked.row then run.blk = {} end -- (the next one: who blocked the last one counts no more)
		end
		if r then win_place(o, r, w, f) end
	end
end

-- ------------------------------------------------------------------ the blade a held fighter throws (header)
-- the first ball that shape s meets (EXE: the radii added, the half heights added)
local function first_ball(s, balls)
	for i, b in ipairs(balls) do
		local dx, dy, dz, w, v = s.pos[1] - b.x, s.pos[2] - b.y, s.pos[3] - b.z, s.r + b.r, (s.h or s.r) + (b.h or b.r)
		if (dx * dx + dz * dz) / (w * w) + dy * dy / (v * v) <= 1 then return i end
	end
	return nil
end

-- is anybody held in a capture that has a blade (so that the caller needs his balls)?
function BossRun.blade_held(run)
	if flung(run) then return true end
	for _, V in ipairs(run.kin and run.kin.bodies or {}) do if BossRun.carried(run, V) then return true end end
	for _, p in pairs(run.proxies) do
		if p.capture and p.motions[p.capture_slot].blade then return true end
	end
	return false
end

-- who: whose balls these are (sv_mobhit.lua MobBlades asks once for each enemy near; nil: his own): each is hit once a window
function BossRun.capture_hits(run, balls, who)
	local fight, out = run.fight, {}
	if run.dead then return out end
	local atkp = atkp_of(run)
	for _, id in ipairs(fight.ids) do
		local h = BossFight.handle(fight, id)
		local p = run.proxies[h]
		local wins = p and p.capture and BossFight.is_in(fight, id) and p.motions[p.capture_slot].blade
		if wins and run.world.obj(h) then -- (his place and facing of this frame)
			local m = p.motion
			local f = math.floor(m.blend > 0 and m.t0_gfr or m.t)
			if p.blade_n ~= p.capture_n then p.blade_n, p.blade_hit = p.capture_n, {} end
			local had = p.blade_hit[who or 0]
			if not had then had = {}; p.blade_hit[who or 0] = had end
			-- (a twin window is two attacks from its second frame on)
			for k = 1, 2 * #wins do
				local i = math.ceil(k / 2)
				local w, second = wins[i], k % 2 == 0
				local st = had[k]
				local row = BossHits.row(atkp, w.atkp)
				local gap = row and row.interval or 0
				if row and (not second or w.twin) and f >= w.start + (second and 1 or 0) and (w.stop < 0 or f < w.stop) and (not st or gap > 0 and f - st.f >= gap) then
					for _, s in ipairs(win_shapes(p, w, f)) do
						local ball, met
						if balls then ball = first_ball(s, balls); met = ball ~= nil
						else
							local o = run.boss
							local bx, by, bz = BossObj.body_off(o)
							met = BossRun.touch(s, o.pos.x + bx, o.pos.y + by, o.pos.z + bz)
						end
						if met then
							local n = st and st.n or 0
							had[k] = { f = f, n = n + 1 }
							out[#out + 1] = { id = id, row = w.atkp, sub = BossHits.rehit_sub(atkp, w.atkp, n), pos = s.pos, ball = ball }
							break
						end
					end
				end
			end
		end
	end
	local id = who ~= nil and balls and who ~= run.ent and flung(run) or nil -- (run.ent: whose run this is, sv_mobrc.lua; it does not hit itself)
	local by = {} -- whose weapon each other body is now (header)
	for _, V in ipairs(run.kin and run.kin.bodies or {}) do by[V.h] = BossRun.carried(run, V) end
	if id or next(by) then
		local struck = id and who or run.boss.handle
		for _, r in ipairs(BossFight.attacks_live(fight)) do
			local row = r.motion and BossHits.row(atkp, r.atkp_row)
			local id = by[r.body] or id
			if row and id then
				local who = struck
				r.met = r.met or {}
				local st, gap = r.met[who], row.interval or 0
				if not st or gap > 0 and run.frames - st.f >= gap then
					for _, s in ipairs(r.shapes or {}) do
						local ball, met = nil, nil
						if balls then ball = first_ball(s, balls); met = ball ~= nil
						else
							local o = run.boss
							local bx, by, bz = BossObj.body_off(o)
							met = BossRun.touch(s, o.pos.x + bx, o.pos.y + by, o.pos.z + bz)
						end
						if met then
							local n = st and st.n or 0
							r.met[who] = { f = run.frames, n = n + 1 }
							out[#out + 1] = { id = id, row = r.atkp_row, sub = BossHits.rehit_sub(atkp, r.atkp_row, n), pos = s.pos, ball = ball, own = true, body = by[r.body] and r.body or nil } -- (own: the enemy's window, not the Keyblade's; body: whose of his bodies)
							break
						end
					end
				end
			end
		end
	end
	return out
end

-- the damage records: the lowest free one, or the next address (M.DMG + n x DMG_STEP)
local function dmg_take(run)
	local d = run.dmg
	table.sort(d.free, function(x, y) return x > y end)
	local a = table.remove(d.free)
	if not a then a = Battle.DMG + Battle.DMG_STEP * d.n; d.n = d.n + 1 end
	return a
end
-- records whose trigger context has ended go back (each frame, after the contexts ran)
function BossRun.dmg_sweep(run)
	local d = run.dmg
	for th, a in pairs(d.live) do
		if not th.pc then d.live[th] = nil; d.free[#d.free + 1] = a end
	end
end

BossRun.DEAD_ACT = "dead" -- EXE: the name the engine starts at HP 0 (the exe's string at EXE)
-- Plan 4 Task 1 fix round 1 (absorbs plan 4 Task 5). EXE: during his clash motion 241 (obj+0x180 == 0xF1) a
-- player's hit (attacker kind 1) returns after the damage (EXE; karma EXE came before): no act callback,
-- no trigger 6, no reaction. EXE (the test before it) is true only for the object named 'B_EX390' (the string
-- at EXE): Roxas' def sets clash_slot = 241 (core/bossgen.lua), any other boss has none (final fix wave item 4).
-- Ours (MP): the same for The End / Reversal / its follow-up (242 / 246 / 247) when the hitter is not the fighter
-- involved in the reaction command: single-player KH2 meets only that one. Involved: the one he captured or one holding
-- an offer; for 246 / 247 also rule 7's held pick (242 not: the pick is re-rolled at an act start and may land on the
-- last hitter, whose hits would flinch him out of The End, which has no range 36). One fighter left in: nothing skips
-- (single-player KH2 skips nothing in 242 / 246 / 247) (final fix wave items 2, 3). The numbers are Roxas' (def.rc_slots, def.the_end:
-- core/bossgen.lua); a boss without them skips nothing here.
local function involved(run, id, slot)
	local f = run.fight
	local h = took(run)
	if h and BossFight.id_of(f, h) == id then return true end
	if slot ~= run.the_end and f.pick == id then return true end
	local rc, t1 = BossCmd.view(f, id)
	return rc ~= 0 or t1 ~= 0
end
local function n_in(run)
	local f, n = run.fight, 0
	for _, id in ipairs(f.ids) do if f.f[id].in_fight then n = n + 1 end end
	return n
end
function BossRun.hit_skips(run, id)
	local s = run.boss.motion.slot
	if run.clash_slot and s == run.clash_slot then return "clash" end
	if BossChain.spares(run, id) then return "chain" end
	if run.rc_slots[s] and n_in(run) > 1 and not involved(run, id, s) then return "rc" end
	return nil
end
-- hit.immune (his element bytes multiply to 0, sv_boss.lua): KH2 still adds the karma (EXE, no test) and runs the act
-- callback and trigger 6 (EXE), but the kind +0x26 is 0: damage_is_reaction false, no flinch / blow / knock-back
-- -> ok, spared | false, nil, "safe": nothing hits him now (shielded)
-- hit.h: which of his bodies was struck (core/bosskin.lua); nil = the one that leads
function BossRun.hit_boss(run, id, dmg, karma, react, hit)
	if run.kin then run = BossKin.view(run.kin, hit and hit.h); if not (run and run.begun) then return false end end -- (it has left, or its script has not begun: no pose, no sheet)
	local skip = BossFight.is_in(run.fight, id) and BossRun.hit_skips(run, id) or nil
	local c, last = skip == "chain" and run.fight.chain or nil, run.fight.last_hitter
	run.hit_done = nil
	if BossRun.shielded(run) then return false, nil, BossFight.add_karma(run.fight, id, not c and karma or 0) and "safe" or nil end
	local ok, spared = BossFight.hit_boss(run.fight, id, dmg, not c and karma or 0, hit and hit.kills)
	if ok and c then -- (D-BOSS-137: HP only; one number in the chain's last line, no line for each)
		run.fight.last_hitter, c.spared = last, c.spared + 1
	elseif ok and skip then
		run.log(("kh2sora: BOSS hit skip %s by=%d slot=%d"):format(skip, id, run.boss.motion.slot))
	elseif ok then
		local o = run.boss
		local addr, act = dmg_take(run), o.act_th
		local x, _, z = BossFight.where(run.fight, id)
		local dx, dz = 0, 0
		if x then dx, dz = o.pos.x - x, o.pos.z - z end
		local l = math.sqrt(dx * dx + dz * dz)
		if l > 1e-6 then dx, dz = dx / l, dz / l else dx, dz = -o.dirv[1], -o.dirv[3] end
		local rec, final = Battle.damage_rec(run.vm, react or 0, addr, o, hit and hit.immune, hit and hit.atkp,
			(run.mob or run.hit_dir) and { elem = run.mob and hit and hit.elem or nil, arg = run.mob and hit and hit.arg or nil, dir = { dx, dz } } or nil)
		BossObj.on_hit(o, rec)
		local th = BdxVM.trigger(run.vm, BossRun.KEY_DAMAGE, { rec }, BossRun.STEPS)
		if th and th.pc then run.dmg.live[th] = addr else run.dmg.free[#run.dmg.free + 1] = addr end
		run.hit_done = BdxVM.peek(run.vm, addr + 0x18) % 2 == 1
		if not run.hit_done then -- (bit 0: his script says it is done, 2,15; EXE)
			BossObj.hurt(o, { kind = final, raw = react or 0, arg = hit and hit.arg or 0, ks1 = hit and hit.ks1, ks2 = hit and hit.ks2, dir = { dx, dz }, by = id }) -- the killing hit too: EXE, D-BOSS-72
		end
		if o.act_th ~= act then run.fight.team = nil end -- (it does something of its own now: core/bosskin.lua)
	end
	-- plan 3 Task 6 fix round 1: HP 0 -> the class's death routine (boss: EXE ->
	-- EXE) starts the act "dead" when the table has it (EXE), at once; the finish body
	-- (core/bossfinish.lua) runs it. Roxas: DATA act table L1715 "dead" -> L35294
	if ok and run.fight.hp_zero and not run.dead then
		run.dead = true
		run.dead_act = BossObj.act_engine(run.boss, BossRun.DEAD_ACT)
		if run.kin then BossKin.died(run.kin, run) end
	end
	return ok, spared
end

-- the other enemies near a place (header)
function BossRun.others(run, x, y, z, r)
	local out, ask = {}, run.ask_others
	if not ask then return out end
	run.guests, run.guest_of = run.guests or {}, run.guest_of or setmetatable({}, { __mode = "k" })
	for _, e in ipairs(ask(x, y, z, r)) do
		local g = run.guest_of[e.key]
		if not g then
			run.guest_n = (run.guest_n or 0) + 1
			local pos, place, real = {}, e.place, e.obj
			g = setmetatable({ handle = BossRun.OTHER0 + 16 * run.guest_n }, { __index = function(_, k)
				if k ~= "pos" and k ~= "dir" and k ~= "dirv" and k ~= "left" then return real[k] end
				local px, py, pz, dir = place()
				if k == "left" then return not px or real.left end
				if k == "pos" then
					if px then pos.x, pos.y, pos.z = px, py, pz end -- (gone: its last place)
					return pos
				end
				dir = dir or 0
				return k == "dir" and dir or { math.sin(dir), 0, math.cos(dir), dir }
			end })
			run.guest_of[e.key] = g
			BdxVM.poke(run.vm, g.handle + 4, g.handle)
		end
		run.guests[g.handle] = g
		out[#out + 1] = g
	end
	return out
end
function BossRun.guest(run, h) -- | nil: gone
	local g = run.guests[h]
	if g and g.left then run.guests[h] = nil; return nil end
	return g
end

-- o.open: a player who comes later (core/bossfight.lua)
function BossRun.join(run, id)
	local ok, new = BossFight.join(run.fight, id)
	if ok and new then
		local h = BossFight.handle(run.fight, id)
		for _, V in ipairs(run.kin and run.kin.bodies or { run }) do BdxVM.poke(V.vm, h + 4, h) end
	end
	return ok, new
end
function BossRun.out(run, id, why)
	local ok = BossFight.out(run.fight, id, why)
	for _, V in ipairs(ok and run.kin and run.kin.bodies or {}) do -- (what each of them knew of him)
		for _, k in ipairs({ "last_hitter", "breakout_by", "pick" }) do if V.fight[k] == id then V.fight[k] = nil end end
	end
	if ok and BossChain.owner(run) == id then BossChain.tick(run) end
	return ok
end

-- ------------------------------------------------------------------ reaction commands (plan 3 Task 5; header)
-- command_override_top's player (world.lua): the fighter the calling hook runs on (on_h), else the fighter the boss holds
-- captured now; only a fighter still in (rule 5). Never rule 7's pick, never passed on (Task 5 fix round 1)
-- what goes on between him and that fighter: the start of his motion and the capture. A late press counts only while it is the same
local function cmd_key(run, who)
	local p = run.proxies[BossFight.handle(run.fight, who)]
	if p and p.capture and p.flew then return (run.tag or "") .. "up:" .. p.capture_n end -- (Rising Sun goes on whatever its enemy does meanwhile)
	return (run.tag or "") .. (run.boss.motion.n or 0) .. ":" .. (p and p.capture and p.capture_n or 0)
end
function BossRun.cmd_top(run, ids, on_h)
	local fight = run.fight
	local who = on_h and BossFight.id_of(fight, on_h)
	who = who or BossRun.held(run)
	if who and BossFight.alive(fight, who) then BossCmd.top(fight, who, ids, cmd_key(run, who)) end
end

-- a fighter's captured motion says "this command" (range 26 [cmd], EXE case 0x1A -> obj+0x638 / bit 21)
local function cmd26(p)
	if not (p and p.capture) then return nil end
	local m = p.motion
	local f = math.floor(m.blend > 0 and m.t0_gfr or m.t)
	for _, r in ipairs(m.rg or {}) do
		if r[1] == 26 and f >= r[2] and (r[3] < 0 or f < r[3]) and r[4] then return r[4][1] end
	end
	return nil
end

-- a held one's place and facing with his capture motion's root in it, boss space
function rooted(p)
	local m = p.motion
	if not m.root then return p.pos.x, p.pos.y, p.pos.z end
	local l, u, a = BossObj.root_at(m.root, m.blend > 0 and m.t0_gfr or m.t)
	local sn, cs = math.sin(p.dir or 0), math.cos(p.dir or 0)
	local x, y, z = p.pos.x + a * sn - l * cs, p.pos.y - u, p.pos.z + a * cs + l * sn
	local f = p.root_n ~= nil and p.root_n == p.capture_n and p.root_off -- (an enemy's hold: BossObj.root_walk)
	if f then return x + f.x, y + f.y, z + f.z end
	return x, y, z
end

-- where fighter id's reaction body is, boss space: KH2 tests a row on his object (EXE), and a held one's object goes
-- with his capture motion's root, from his place and facing of this frame or the script's. His proxy stays behind on purpose: the boss
-- attached to him follows the frame without that root (id 0x4002 = obj+0x808, EXE)
function body_at(run, id)
	local h = BossFight.handle(run.fight, id)
	local p = run.proxies[h]
	if not (p and p.capture and (p.motion.root or p.walked == p.capture_n) and run.world.obj(h)) then return BossFight.where(run.fight, id) end
	return rooted(p) -- (without a root: the script moves him, the real player comes a tick later)
end

-- the fighter he holds now -> id | nil. KH2 has one player, so its script keeps one hold: a second one would end the first (Axel's Burst Frontier: the
-- first's thread stops turning him and his blade goes astray): core/bosschain.lua sees to that.
local function holding(run)
	local h = run.fight.captured
	local p = h and run.proxies[h]
	if not (p and p.capture) then return nil end
	local id = BossFight.id_of(run.fight, h)
	return id and BossFight.is_in(run.fight, id) and id or nil
end
BossRun.holding, BossRun.cmd26, BossRun.body_at = holding, cmd26, body_at
function BossRun.held(run)
	if not run.kin then return holding(run) end
	local h = took(run)
	local p = h and run.proxies[h]
	if not (p and p.capture and p.held_by == run.h) then return nil end
	local id = BossFight.id_of(run.fight, h)
	return id and BossFight.is_in(run.fight, id) and id or nil
end

-- can this build play what the command does? (an old build without Sora's half: no offer, never an error)
local function able(run, cmd)
	for _, slot in ipairs(run.mob and BossCmd.NEEDS[cmd] or {}) do if not run.captures[slot] then return false end end
	return true
end
-- the command gate of 03system (Flags bit 6): only while the held one's motion names the command it needs
function gated(run, cmd, p)
	local c = run.def_tables and run.def_tables.cmd and run.def_tables.cmd[cmd]
	return c ~= nil and c.flags ~= nil and math.floor(c.flags / 64) % 2 == 1 and cmd26(p) ~= c.require
end
-- command_override of an ordinary enemy's script (core/bdxcall/mob.lua 1,165): one row of the menu of the player it holds, in this frame. Only a command that the kind is known to have
-- (core/mobrows.lua cmds)
function BossRun.cmd_over(run, slot, cmd, h)
	local id, p = BossFight.id_of(run.fight, h), run.proxies[h]
	if not (id and p and p.capture and BossFight.is_in(run.fight, id) and run.cmds[cmd]) or not able(run, cmd) or gated(run, cmd, p) then return end
	BossCmd.offer(run.fight, id, cmd, slot, cmd_key(run, id))
end
-- command_override of a boss's script: one row of the menu of the fighter its hook runs on, else of the one it means by "the player" (KH2 has one), held or not. slot as the script says
-- it: 0 Attack's row with a count (BossCmd.ATTACK), 1 the reaction row, 3 to 6 the menu's four. No gate: the call does not ask for one (EXE), only the search for rows does
function BossRun.cmd_boss(run, slot, cmd, count, h, th)
	local fight, at = run.fight, SLOT[slot]
	if not at then return end
	local id = BossFight.id_of(fight, h) or BossFight.id_of(fight, BossFight.player(fight, run.ctx, th))
	if id and BossFight.alive(fight, id) then BossCmd.offer(fight, id, cmd, at, cmd_key(run, id), count) end
end
-- the commands inside a hold (header): his motion's own (EXE range 20 [cmd]), or the enemy's while it holds him
function BossRun.inner_offers(run)
	local fight, o = run.fight, run.boss
	if not next(run.proxies) then return end
	for _, id in ipairs(fight.ids) do
		local p = run.proxies[BossFight.handle(fight, id)]
		if p and p.capture and BossFight.is_in(fight, id) then
			for _, says in ipairs({ p.offer_in or {}, fight.captured == p.handle and o.offer_in or {} }) do -- { command, and a number of its own }
				local cmd = says[1]
				if cmd and able(run, cmd) and not gated(run, cmd, p) then BossCmd.offer(fight, id, cmd, BossCmd.RC, cmd_key(run, id)) end
			end
		end
	end
end

-- Where the middle of a prompt is now, boss space -> x, y, z | nil (nowhere). offer = a row of his reactions: on his body (bone 0x4000), or on a bone, which moves (the gen's
-- motions[slot].rc[row's number], its point GFR by GFR as an attack window's track: left, up with ph in it, ahead); offer.o = whose row it is, if not the boss's.
-- Or { atk = an attack of his, off = {x, y, z} }: a ball that flies (EXE: the attack's place + its +0x128)
function BossRun.prompt_at(run, offer)
	local r = offer.atk
	if r then
		local p, d = r.shape and r.shape.pos, offer.off
		if not p or r.flags % 0x1000 >= 0x800 then return nil end
		if d then return p[1] + d[1], p[2] + d[2], p[3] + d[3] end
		return p[1], p[2], p[3]
	end
	local o = offer.o or run.boss
	local l, u, a -- left, up, ahead
	if offer.bone == 16384 then l, u, a = offer.x or 0, (offer.ph or 0) - (offer.y or 0), -(offer.z or 0)
	else
		local m = o.motion
		local t = m.rc and m.rc[offer.n]
		if not t then
			if not run.rc_bone then run.rc_bone = true; run.log("kh2sora: BOSS reaction row on bone " .. tostring(offer.bone) .. " not placed") end
			return nil
		end
		local i = 3 * math.max(0, math.min(math.floor(m.blend > 0 and m.t0_gfr or m.t), (#t + 1) / 3 - 1))
		l, u, a = t[i], t[i + 1], t[i + 2]
	end
	local yaw = BossObj.facing(o)
	local sn, cs = math.sin(yaw), math.cos(yaw)
	return o.pos.x + a * sn - l * cs, o.pos.y - u, o.pos.z + a * cs + l * sn
end

-- Where the sign of fighter id's command stands -> x, y, z (boss space), whose | nil: on him who leads, as with every boss (the client knows him). KH2 (EXE,
-- EXE): not at the row that is touched (prompt_at) but on the lock-on part of the object that has it; a ball's on the ball itself (EXE: its place, without off)
function BossRun.sign_at(run, id)
	local e = BossCmd.reaction(run.fight, id)
	if not e then return nil end
	local p = e.ball and e.ball.shape.pos -- (it may be over by now: where it was)
	if p then return p[1], p[2], p[3], e.ball.handle % 65536 end
	local V = run.kin and BossKin.by_key(run.kin, e.key, true)
	if not V or V == run.kin.lead then return nil end
	local x, y, z = BossObj.aim(V.boss)
	return x, y, z, V.h % 65536
end

-- The command on one of his attacks: attack.rc = { cmd =, r =, h =, off = } (EXE: +0x11C cmd, +0x120 radius, +0x124 height, 0 or less = the radius; the shape is an upright
-- ellipsoid, EXE). Of several in reach the one nearest on the flat (EXE)
local function offer_ball(run, who, one, x, y, z, open)
	local best, bd
	for _, k in pairs(run.fight.attacks) do
		local c = k.rc
		if c and k.body == run.h and able(run, c.cmd) and (run.rc_all[c.cmd] or false) == (one ~= nil) and open(c.cmd) then
			local px, py, pz = BossRun.prompt_at(run, { atk = k, off = c.off })
			if px and BossRun.touch({ pos = { px, py, pz }, r = c.r, h = (c.h or 0) > 0 and c.h or c.r }, x, y, z) then
				local d = (px - x) ^ 2 + (pz - z) ^ 2
				if not best or d < bd or d == bd and k.handle < best.handle then best, bd = k, d end
			end
		end
	end
	if best then BossCmd.offer(run.fight, who, best.rc.cmd, BossCmd.RC, cmd_key(run, who), nil, best) end
	return best and best.rc.cmd, bd
end

-- Whose axes: a reaction row comes as it is in his file (gen `reactions`: x left, y DOWN, z BACK of his object, bone 0x4000: EXE) and is
-- turned here, only here. An attack row (gen motions' `hits`) is turned by the builder (builder/gmod/bossdata.py _hits: left, up with ph in it,
-- ahead) and win_shapes takes it as it comes
-- def.rc_all: such a command is for every fighter in reach who is not held (one who has pressed it is: KH2's prompt goes with the press, GUESS that it does not come again)
function BossRun.rc_offers(run, one)
	local rows = run.reactions
	local o, fight = run.boss, run.fight
	local balls = false -- one of his attacks has a command on it
	for _, k in pairs(fight.attacks) do if k.rc and k.body == run.h then balls = true break end end
	if #rows == 0 and not balls then return end
	if not one and next(run.rc_all) then
		for _, id in ipairs(fight.ids) do
			local p = run.proxies[BossFight.handle(fight, id)]
			if BossFight.is_in(fight, id) and not (p and p.capture) then BossRun.rc_offers(run, id) end
		end
	end
	local own, chain = BossChain.owner(run), run.chain_def
	local who = one or own or run.full == false and BossRun.held(run) or fight.pick
	local due = false -- (no row for him is on in this frame: most of the time)
	for _, r in ipairs(rows) do
		if (run.rc_all[r.cmd] or false) == (one ~= nil) and BossObj.group_on(o, r.group) then due = true break end
	end
	if not (due or balls) then return end
	local x, y, z
	if who then x, y, z = body_at(run, who) end
	if not x then return end
	local cmdt = run.def_tables and run.def_tables.cmd or {}
	-- offered only while his motion names what the command asks for (EXE, the gate of rows and attacks alike)
	local function open(cmd)
		local c = cmdt[cmd]
		return not (c and c.flags and math.floor(c.flags / 64) % 2 == 1) or cmd26(run.proxies[BossFight.handle(fight, who)]) == c.require
	end
	local bc, bd
	if balls then bc, bd = offer_ball(run, who, one, x, y, z, open) end -- (first: a row of his own body in the same frame takes the slot. KH2 weighs the commands' priorities, EXE: not here)
	for _, r in ipairs(rows) do
		if BossObj.group_on(o, r.group) and able(run, r.cmd) and (own or not chain or r.group ~= chain.group) and (run.rc_all[r.cmd] or false) == (one ~= nil) then -- (the next command of a chain whose owner is gone: nobody's)
			local px, py, pz = BossRun.prompt_at(run, r)
			-- (the ball has the same command and is nearer: its sign stays, EXE)
			if px and not (bc == r.cmd and bd <= (px - x) ^ 2 + (pz - z) ^ 2) and open(r.cmd) and BossRun.touch({ pos = { px, py, pz }, r = r.r or 0, h = r.shape == 0 and r.h or nil }, x, y, z) then
				BossCmd.offer(fight, who, r.cmd, BossCmd.RC, cmd_key(run, who))
			end
		end
	end
end

-- A command whose Flags have bit 1 (DATA 03system cmd: Burst Frontier and Overtaker; not Clear Light, none of Roxas') cannot be used by one who floats
-- (range 3 or 30 of his capture motion) or is in the air (o.air) (EXE: obj+0x18C & 0x1000020). It stays on
-- his screen all the same (the search EXE does not ask). Capture 252 has range 3 to its end, so a second Burst Frontier never takes his
-- blade from him (D-BOSS-105)
local function floats(run, id, h, cmd)
	local c, p = run.def_tables and run.def_tables.cmd and run.def_tables.cmd[cmd], run.proxies[h]
	if not (c and c.flags and math.floor(c.flags / 2) % 2 == 1) then return false end
	if not (p and p.capture) then return run.air ~= nil and run.air(id) == true end
	local m = p.motion
	local f = math.floor(m.blend > 0 and m.t0_gfr or m.t)
	for _, r in ipairs(m.rg or {}) do
		if (r[1] == 3 or r[1] == 30) and f >= r[2] and (r[3] < 0 or f < r[3]) then return true end
	end
	return false
end

-- may he not use the reaction command he is offered now? KH2 shows it all the same, dark, its name grey (FOOTAGE: Data Axel, Sora in the air at 36.8 and
-- 122.4 s, Overtaker while he still throws at 264.0 s): D-HUD-68
function BossRun.barred(run, id)
	local cmd = BossCmd.view(run.fight, id)
	return cmd ~= 0 and floats(run, id, BossFight.handle(run.fight, id), cmd)
end

function BossRun.press(run, id, cmd, slot, late)
	-- boss fix wave B8: beaten ("dead" started), gone or over = no press (no REACTION_CALLBACK after the fight)
	if run.dead or BossRun.state(run) ~= "on" then return false, "over" end
	if run.kin then run = BossKin.by_key(run.kin, BossCmd.key_of(run.fight, id, cmd, slot)); if not run then return false, "gone" end end -- (whose command it is)
	local h = BossFight.handle(run.fight, id)
	local ball = BossCmd.ball_of(run.fight, id, cmd, slot)
	if ball and run.fight.attacks[ball.handle] ~= ball then return false, "gone" end -- (his script would write into a shot that is over)
	local ok, why = BossCmd.take(run.fight, id, cmd, slot, late, h and cmd_key(run, id), function()
		local own = BossChain.owner(run)
		return own and own ~= id and "chain" or run.refuse and run.refuse(run, id, cmd) or floats(run, id, h, cmd) and "float" or nil
	end)
	if not ok then return false, why end
	if run.chain_def and cmd == run.chain_def.first then BossChain.begin(run, id) end
	if not run.rc_all[cmd] then run.fight.used = id end -- (BossFight.pick_target: until he is let go)
	run.rcn = (run.rcn or 0) + 1
	-- the aim of who pressed (EXE): whose it is, and at +8 the attack that has the command, 0 = none
	BdxVM.poke(run.vm, BossRun.AIM, ball and (ball.rc and ball.rc.owner or ball.owner) or run.boss.handle)
	BdxVM.poke(run.vm, BossRun.AIM + 8, ball and ball.handle or 0)
	BdxVM.trigger(run.vm, BossRun.KEY_REACTION, { h, cmd, BossRun.AIM }, BossRun.STEPS, run.own and { fighter = id } or nil)
	run.log(("kh2sora: BOSS rc %d cmd=%d slot=%d%s"):format(id, cmd, slot or 0, why > 0 and (" late=%d"):format(why) or ""))
	return true
end

function BossRun.boss_strikes(run)
	local out, h = {}, run.boss.handle
	if run.dead then return out end -- Task 7 1a
	for _, s in ipairs(run.fight.strikes or {}) do
		local r = s.atk
		if (s.handle == h or run.kin and BossKin.obj(run.kin, s.handle)) and r and r.owner_fighter and BossFight.alive(run.fight, r.owner_fighter) then
			out[#out + 1] = { id = r.owner_fighter, row = r.atkp_row, sub = r.sub, h = run.kin and s.handle or nil }
		end
	end
	return out
end

function BossRun.state(run)
	if run.boss.left and not run.ghost then return "left" end
	return BossFight.state(run.fight)
end

-- plan 4 Task 7 (header)
function BossRun.holds(run)
	local out, some = {}, false
	for _, p in pairs(run.proxies) do if p.capture and p.capture_slot then some = true break end end -- (asked four times a frame by every enemy; most hold nobody)
	if not some or run.dead or BossRun.state(run) ~= "on" then return out end
	local fight = run.fight
	for _, id in ipairs(fight.ids) do
		local p = BossFight.is_in(fight, id) and run.proxies[BossFight.handle(fight, id)]
		if p and p.capture and p.capture_slot then
			local m = p.motions and p.motions[p.capture_slot]
			out[id] = { slot = p.capture_slot, n = p.capture_n or 0, t = p.motion and p.motion.t or 0, len = m and m.len or 0,
				cam = p.cam, watch = p.watch ~= nil and p.watch == p.capture_n or run.watches[p.capture_slot] or nil }
			if p.root_n ~= nil and p.root_n == p.capture_n then out[id].off = p.root_off end -- (how far his picture stands from his place)
			out[id].of = run.kin and p.held_by or nil -- (whose motions: core/bosskin.lua)
			if p.pinned then out[id].place = { x = p.pos.x, y = p.pos.y, z = p.pos.z, yaw = p.dir or 0, walk = p.walked == p.capture_n, fly = p.leap or p.aloft or BossObj.hanging(p), hangs = BossObj.hanging(p), bolt = p.capture_slot == run.bolt } end
		end
	end
	return out
end

-- where a hold that ran to its end leaves him (boss space; BossObj.left_at): { x, y, z, yaw } | nil. Asked in the frame it is over. air: he flies there now, however it ends
function BossRun.left(run, id)
	local p = run.proxies[BossFight.handle(run.fight, id) or 0]
	if p and p.leap and not p.capture then -- (in the air, wherever his motion had him, cut short or not)
		local x, y, z, yaw = BossObj.left_at(p)
		if not x then x, y, z = rooted(p); yaw = p.dir or 0 end
		return { x = x, y = y, z = z, yaw = yaw, air = true }
	end
	if p and p.hung then -- (o.hangs: he falls from there, also when the fight ends in the middle of it; hung: the ring's wall and the floor are asked only now)
		local h = p.hung
		return { x = h[1], y = math.min(0, h[2]), z = h[3], yaw = h[4], air = true, hung = true }
	end
	if p and p.carries and p.aloft and p.left_by then -- (up there at the end of his motion: he falls from where that has him)
		local x, y, z, yaw = BossObj.left_at(p)
		return { x = x, y = math.min(0, y), z = z, yaw = yaw, air = true }
	end
	if p and p.aloft then return { x = p.pos.x, y = p.pos.y, z = p.pos.z, yaw = p.dir or 0, air = true } end
	if not p or p.capture or run.dead or BossRun.state(run) ~= "on" then return nil end
	local x, y, z, yaw, high = BossObj.left_at(p)
	return x and { x = x, y = y, z = z, yaw = yaw, high = high } or nil
end

-- the cameras his script has started on the fighters still in: { [id] = { name, n = the how-manieth, at, dir } } (held or not). at, dir (boss space):
-- the place and facing a camera of the room's own frame has (obj_camera_start_global, EXE: no object, so x to the left, y down, z to the
-- back are the room's axes as they are); nil = that fighter's own
function BossRun.cams(run)
	local out, fight = {}, run.fight
	for _, id in ipairs(fight.ids) do
		local p = BossFight.is_in(fight, id) and run.proxies[BossFight.handle(fight, id)]
		local own = p and p.cam_at and p.cam_at.n == p.cam_n and p.cam_at -- (p.cam_at = { x, y, z, n = , dir = }: a place of its own for the n-th, core/xigbar_snipe.lua)
		if p and p.cam_n then out[id] = { name = p.cam, n = p.cam_n, at = own or p.cam_room and { 0, 0, 0 } or nil, dir = own and own.dir or p.cam_room and math.pi or nil } end
	end
	return out
end
function BossRun.cam_resets(run)
	local out, fight = {}, run.fight
	for _, id in ipairs(fight.ids) do
		local p = BossFight.is_in(fight, id) and run.proxies[BossFight.handle(fight, id)]
		out[id] = p and p.cam_resets or nil
	end
	return out
end

-- The pull of his script now (core/bdxcall/seph.lua) | nil. A beaten one, one who leaves, one with nobody left pulls nobody
function BossRun.pull(run)
	if run.dead or run.leaving or BossRun.state(run) ~= "on" then return nil end
	local best
	for _, v in pairs(run.fight.vacuums or {}) do if not best or v.h < best.h then best = v end end
	return best
end
-- .. and the one that is about to begin (def.pull, core/bossgen.lua PULL): -> its middle x, z and in how many KH2 frames (0 = it runs) | nil. The players hear of it before it begins, so that
-- each one's own prediction starts it in the same moment as the server
function BossRun.pull_due(run)
	local v = BossRun.pull(run)
	if v then return v.x, v.z, 0 end
	local c, o = run.pull_def, run.boss
	if not c or o.motion.slot ~= c.slot or o.motion.none or run.dead or run.leaving or BossRun.state(run) ~= "on" then return nil end
	if run.pull_n ~= o.motion.n then run.pull_n, run.pull_f = o.motion.n, run.frames end
	local n = c.at - (run.frames - run.pull_f)
	if n < -1 then return nil end -- (it is over, and the motion still runs)
	return o.pos.x, o.pos.z, n
end

function BossRun.begin_tick(run)
	if not run.kin then run.vm.budget = BossRun.TICK_STEPS; return end
	for _, l in ipairs({ run.kin.bodies, run.kin.ghosts }) do for _, V in ipairs(l) do V.vm.budget = BossRun.TICK_STEPS end end
end

function BossRun.due(clock, dt)
	local n = Clock.advance(clock, dt)
	if n > BossRun.MAX_FRAMES then n = BossRun.MAX_FRAMES end
	return n
end

function BossRun.gmod_yaw(yaw) return -math.deg(yaw) end

-- a boss-space offset (KH2 cm, y down) -> GMod units (core/ring.lua's axes: GMod x = KH2 z, y = -KH2 x, z = -KH2 y)
function BossRun.body_gmod(x, y, z)
	return Units.khcm_to_u(z), -Units.khcm_to_u(x), -Units.khcm_to_u(y)
end

return BossRun
