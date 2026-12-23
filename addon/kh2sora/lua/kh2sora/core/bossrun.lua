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
--     Interval, sub = the n-th hit's SubId, BossHits.rehit_sub); both only if his hit groups allow it (M4, below). pos = the touching shape's centre (boss space). The glue
--     hurts him (atkp row `row`, SubId `sub`) and calls report_hit / report_block with the entry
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
--   BossRun.out(run, id, why)   rule 5 (BossFight.out)
--   Reaction commands (plan 3 Task 5, core/bosscmd.lua; spec rule 8: only the fighter he is attacking):
--     * the script's command_override_top goes to the fighter its calling hook runs on (Roxas: a hook on the player he
--       captured in his clash), else to the fighter he holds captured; only while that fighter is in (rule 5); never to
--       rule 7's pick, never passed on;
--     * his reaction rows (def.reactions = gen `reactions`, DATA his mdlx collision type 5: group, command, ball / upright
--       ellipsoid at his object + ph up, r, h) offer their command while their group is on (his motion's range 4, BossObj
--       motion_bits) to rule 7's held pick only, when that fighter's body touches the shape (BossRun.touch, the body of his
--       attacks: GUESS, KH2 tests the player's own reaction body, not read). A command with the Require gate (03system cmd
--       Flags bit 6, def.tables.cmd) only while that fighter's captured motion has range 26 = its Require (EXE).
--       A row on a bone is not placed (none for Roxas, DATA; one "BOSS reaction row on bone" line);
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
--   BossRun.holds(run) -> { [id] = { slot, n, t, len, cam, place } }   (plan 4 Task 7) the fighters held in his capture motion now: a
--     fighter still in (rule 5) whose proxy plays a capture (BossObj.capture: slot = the capture slot, n = its capture count,
--     t = the motion's time in GFR, len = def.captures[slot].len); nobody once the fight is not "on" or he is beaten
--     (run.dead). core/bosscmd.lua BossCmd.hold_sync turns it into what each player is told (sv_boss.lua). Plan 4 Task 7b:
--     place = { x, y, z, yaw } (boss space) when the script placed / turned him (obj_reset_pos / obj_set_pos /
--     obj_set_dir / obj_move_to_space on the player, KH2's clash and take-back): the glue moves the real player there;
--     cam = the obj_camera_start name aimed at him ("00" clash, "80" take-back, "10" The End), nil = none
--   o.face(id) -> yaw (boss space) | nil   (BossRun.new, optional; plan 4 Task 7b) the fighter's own facing for his proxy
--     (obj_dir(player): KH2 reads the player's own; the clash turns him with obj_set_dir(player, obj_dir(...)))
--   BossRun.state(run) -> "on" | "won" | "lost" | "left" (the script made him leave)
--   BossRun.touch(shape, x, y, z) -> bool   an attack's ball / line against a fighter standing at (x, y, z): an upright
--     body BODY_H tall, BODY_R thick (GUESS, D-BOSS-14). shape.h (a motion row's upright ellipsoid, half height h, half
--     width r: EXE) = (d / (r + BODY_R))^2 + (dy / (h + BODY_R))^2 <= 1 with d the flat distance and dy the
--     height gap to the body (GUESS: KH2's own ellipsoid test against a body not read)
--   BossRun.begin_tick(run)   once per server tick, before its frames: fills the VM's step budget (TICK_STEPS)
--   BossRun.due(clock, dt) -> KH2 frames to run this server tick (core/clock), at most MAX_FRAMES (ours: a hitch never
--     runs a burst of frames; the boss is then slower for that moment)
--   BossRun.gmod_yaw(yaw) -> GMod yaw in degrees (boss space: yaw = atan2(x, z), GMod x = KH2 z, GMod y = -KH2 x)
--   BossRun.body_gmod(x, y, z) -> GMod offset (u) of a boss-space offset (BossObj.body_off: where his body is drawn)
local BdxVM, BossObj, BossFight, Clock, Battle, Units, Rehit, BossHits, BossCmd, BossAlly
if include then
	Units = include("kh2sora/core/units.lua")
	Rehit, BossHits = include("kh2sora/core/rehit.lua"), include("kh2sora/core/bosshits.lua")
	BossCmd, BossAlly = include("kh2sora/core/bosscmd.lua"), include("kh2sora/core/bossally.lua")
	BdxVM, BossObj = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bossobj.lua")
	BossFight, Clock = include("kh2sora/core/bossfight.lua"), include("kh2sora/core/clock.lua")
	Battle = include("kh2sora/core/bdxcall/battle.lua") -- only its damage record (install is sv_boss.lua's)
else
	BdxVM, BossObj = require("kh2sora.core.bdxvm"), require("kh2sora.core.bossobj")
	BossFight, Clock = require("kh2sora.core.bossfight"), require("kh2sora.core.clock")
	Battle = require("kh2sora.core.bdxcall.battle")
	Units = require("kh2sora.core.units")
	Rehit, BossHits = require("kh2sora.core.rehit"), require("kh2sora.core.bosshits")
	BossCmd, BossAlly = require("kh2sora.core.bosscmd"), require("kh2sora.core.bossally")
end

local BossRun = {}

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
BossRun.KEY_ANMATR = 16 -- plan 5 Task 2: EXE starts trigger 0x10 (Roxas: OBJ_ANMATR_EFFECT)
BossRun.AIM = BdxVM.SCRATCH + 0x340000 -- the aim record a reaction callback gets (KH2 player+0xDD0 +0x10: EXE of
                                       -- the boss; ours: its first word = the boss's handle, all his script reads)

local function atkp_of(run) return run.def_tables and run.def_tables.atkp end

function BossRun.new(o)
	local def = o.def or {}
	local data = o.mode == "data"
	local prog = BdxVM.load(o.bytes)
	local boss = BossObj.new({
		unit_args = { [2] = data and 1 or 0 }, motions = def.motions, default_len = def.default_len,
		motion_sets = def.motion_sets, motions_exact = def.motions_exact, -- plan 3 Task 3: the hooked sets, missing slots
		target_height = def.target_height, pos = { 0, 0, 0 }, dir = o.dir or 0,
		btl_bits = def.btl_bits, patn = def.patn, patn_order = def.patn_order, -- plan 4 Task 1 (BossGen.def)
		fx = def.fx, -- plan 5 Task 2: his element table (core/bossfx.lua)
	})
	local fight = BossFight.new({
		boss = boss, fighters = o.fighters, level = data and BossRun.DATA_LEVEL or o.level, data = data, rng = o.rng,
		tables = def.tables, pos = o.pos, lock = o.lock, log = o.log,
	})
	fight.debug = o.debug and true or false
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
		clash_slot = def.clash_slot } -- final fix wave item 4: Roxas' clash motion (core/bossgen.lua)
	-- the boss's world: the glue's (ring, floor, map lines) plus the fighters as objects for the obj calls (a proxy per
	-- fighter handle, its position and facing (o.face) fresh at each lookup; an out fighter has none: BossFight.where is
	-- nil). Plan 4 Task 7b: a proxy the script placed or turned (p.pinned, core/bdxcall/obj.lua) keeps that: to the
	-- frame's end, and while that fighter is held (BossRun.holds .place: the glue moves the real player there)
	local base = o.world or {}
	local world = setmetatable({}, { __index = base })
	local face = o.face
	world.obj = function(h)
		local id = BossFight.id_of(fight, h)
		if not id then return h == boss.handle and boss or BossAlly.obj(run.ally, h) or base.obj and base.obj(h) or nil end
		local x, y, z = BossFight.where(fight, id)
		if not x then return nil end
		local p = run.proxies[h]
		if not p then p = BossObj.new({ handle = h, motions = def.captures }); p.proxy = true; run.proxies[h] = p end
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
	run.world = world
	run.hurting = o.hurting
	if fight.debug and def.motions_exact and atkp_of(run) then
		local any
		for _, a in pairs(atkp_of(run)) do any = any or a.cgroup ~= nil end
		if not any then run.log("kh2sora: BOSS no hit groups in his attack rows (rebuild): both hands of one attack hit as one") end
	end
	local ctx = { boss = boss, world = world, fight = fight }
	run.ctx = ctx
	run.reactions, run.def_tables = def.reactions or {}, def.tables
	ctx.cmd_top = function(ids, h) BossRun.cmd_top(run, ids, h) end
	local vm = BdxVM.new(prog, o.registry.table(ctx), o.log)
	vm.count_coverage = false -- live play: no per-step counting
	run.vm = vm
	run.ally_def = def.ally
	run.ally = BossAlly.new(run, o.registry, o.log)
	if run.ally then
		fight.ally_objs = run.ally.by
		world.appear = function(id) return BossAlly.appear(run.ally, id) or base.appear and base.appear(id) or 0 end
	end
	if def.part then world.part_obj = function(n) return n == def.part and boss.handle or base.part_obj and base.part_obj(n) or 0 end end
	BdxVM.poke(vm, boss.handle + 4, boss.handle) -- objects are their own records (header)
	for _, id in ipairs(fight.ids) do
		local h = BossFight.handle(fight, id)
		BdxVM.poke(vm, h + 4, h)
	end
	BdxVM.poke(vm, BossRun.AIM, boss.handle)
	BdxVM.trigger(vm, 0, { boss.handle }, BossRun.STEPS)
	BossRun.start_main(run)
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
	return run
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

-- Hit groups (fix round 1, M4). KH2: an attack has its own mark on a target (+0x20) and a group (+0x24, EXE): its row's
-- ComboGroup when not 0 (DATA atkp +0x2C, gen `cgroup`; none in a gen made before it: 0), else the one it was made with.
-- A fighter's record run.tgt[id] (the target's +0xC98) = { group = the last one that hit him, n = its hits in a row, safe = GFR }:
-- an attack of another group cannot hit while safe > 0, 255 always can (EXE); a hit sets safe = 30 (a
-- player), which runs down each frame he plays no hurt motion (EXE; o.hurting). A refused attack still marks him.
BossRun.SAFE = 30 -- GFR: EXE (0x41F00000)
local ANY = 255
local function new_group(run)
	run.groupn = (run.groupn or 256) + 1 -- (EXE: a counter; above every ComboGroup byte)
	return run.groupn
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
	if not r.grp then r.grp = group_for(run, r.atkp_row, r.group and r.group >= 0 and "s" .. r.group or nil) end
	if not (r.grp == t.group or r.grp == ANY or t.safe <= 0) then return nil end
	if r.grp == t.group then t.n = t.n + 1 else t.group, t.n = r.grp, 0 end
	t.safe = BossRun.SAFE
	return t.n
end
local function groups_age(run)
	for id, t in pairs(run.tgt or {}) do
		if t.safe > 0 and not (run.hurting and run.hurting(id)) then t.safe = t.safe - 1 end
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
	run.boss.closed, run.boss.act_queue = true, {}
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

-- Task 7 pre-live 1a: from HP 0 nothing of his runs here (EXE sets obj+0x9B8 bit 2: the battle
-- object's hit handler skips him; the mission event re_deadboss takes his frames: core/bossfinish.lua runs the act "dead")
function BossRun.frame(run)
	if run.dead then return {} end
	if run.leaving then leave_frame(run) end
	groups_age(run)
	local vm = run.vm
	local function limit(tag, r)
		if r == "limit" then
			local k = tag:gsub("#%d+$", "")
			if not run.limits[k] then run.limits[k] = true; run.log("BDX step limit " .. k) end
		end
	end
	-- anim fix: KH2's order. The started threads run after the objects of the last frame (task 20500, EXE, past the
	-- new effects' places: core/bossfx.lua); then his own update (EXE): his motion's tick, his script (EXE:
	-- OBJ_MAIN, then the acts), the mover
	run.boss.late = true -- (a motion they start: BossObj.motion_start)
	local res = BdxVM.step_all(vm, BossRun.STEPS)
	run.boss.late = nil
	for tag, r in pairs(res) do limit(tag, r) end
	BossObj.begin(run.boss, 1, run.world)
	-- boss fix wave A4: his motion passed frame trigger 0x1C this frame (EXE) -> the karma check; only a boss
	-- with a "revenge" act can break out (KH2 starts that act by name; none = nothing, no log line); never once "dead"
	-- has started (Task 7 fix round 1; run.dead returns above anyway)
	local acts = run.boss.acts
	if run.boss.motion.revenge and acts and acts[BossFight.REVENGE] and not run.dead and not run.leaving then BossFight.revenge_check(run.fight) end
	local main = run.main
	if run.stands then -- (his script starts nothing more)
	elseif main and main.pc then
		local r = BdxVM.resume(vm, main, BossRun.STEPS)
		limit(main.tag, r)
		if r == "done" then BdxVM.release(vm, main) end
	else BossRun.start_main(run) end
	BossRun.dmg_sweep(run)
	BossObj.act_update(run.boss)
	BossObj.move(run.boss, 1, run.world)
	for _, p in pairs(run.proxies) do
		BossObj.capture_tick(p)
		if p.pinned and not p.capture then p.pinned, p.cam = nil, nil end -- plan 4 Task 7b: free = his own place again
	end
	if run.ally then BossAlly.frame(run.ally) end
	attacks_age(run.fight)
	BossRun.motion_attacks(run)
	BossRun.rc_offers(run)
	BossCmd.tick(run.fight)
	BossFight.tick(run.fight, 1)
	run.frames = run.frames + 1
	return BossObj.drain(run.boss)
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

function BossRun.touch(shape, x, y, z)
	local p = shape and shape.pos
	if not p then return false end
	-- a script attack without a line is the same ellipsoid with half height r2 (EXE; plan 5 Task 2
	-- fix 1); a line keeps its first radius (Roxas' lines have r2 = r)
	local h = shape.h or (not shape.line and shape.r2) or nil
	if h and h ~= shape.r then
		local R = BossRun.BODY_R
		local head = y - BossRun.BODY_H
		local dy = 0
		if p[2] > y then dy = p[2] - y elseif p[2] < head then dy = head - p[2] end
		local dx, dz = p[1] - x, p[3] - z
		local a, b = (shape.r or 0) + R, h + R
		return (dx * dx + dz * dz) / (a * a) + dy * dy / (b * b) <= 1
	end
	local feet, head = { x, y, z }, { x, y - BossRun.BODY_H, z } -- y down: the head is at smaller y
	local a = p
	local b = (shape.line and shape.from) or p
	return seg_dist(a, b, feet, head) <= (shape.r or 0) + BossRun.BODY_R
end

local function seen(_, r, id) return r.hit_ids and r.hit_ids[id] or false end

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
	return p and p.capture and p.motion.on[27] or false
end
BossRun.untouchable = untouchable
-- a hurt motion takes the place of the capture motion on him (EXE -> the player's +0xC0 EXE): no capture any more, so
-- the script sees him gone and the attach ends (EXE, range 13)
function BossRun.let_go(run, id)
	local p = run.proxies[BossFight.handle(run.fight, id)]
	if not (p and p.capture) then return false end
	p.capture, p.pinned, p.cam = false, nil, nil
	return true
end

-- the blow that ends a clash or a take-back is for the one he held in it (D-BOSS-95), whoever else stands in its 10 m
local function not_his(run, r, id)
	return run.clash_rows ~= nil and run.clash_rows[r.atkp_row] == true and BossFight.id_of(run.fight, run.fight.captured) ~= id
end

-- a motion-window attack: the fighters it may hit now (KH2's repeat rule), one entry each, first touching shape
local function motion_hits(run, r, out, taken)
	local fight = run.fight
	local atkp = atkp_of(run)
	for _, id in ipairs(fight.ids) do
		local tk = r.key .. "|" .. id
		if not taken[tk] and not not_his(run, r, id) and not untouchable(run, id) and Rehit.can(book_of(run, id), r.key, r.g) then
			local x, y, z = BossFight.where(fight, id)
			for _, s in ipairs(x and r.shapes or {}) do
				if BossRun.touch(s, x, y, z) then
					local n = group_hit(run, r, id)
					local sub = BossHits.rehit_sub(atkp, r.atkp_row, n or run.tgt[id].n)
					local row = BossHits.row(atkp, r.atkp_row, sub) or {}
					if not n then BossRun.report_block(run, r, id, { interval = row.interval or 0 }, "invuln")
					else out[#out + 1] = { r = r, id = id, row = r.atkp_row, sub = sub, pos = s.pos, interval = row.interval or 0, n = n } end
					taken[tk] = true
					break
				end
			end
		end
	end
end

function BossRun.hits(run)
	local fight, out, taken = run.fight, {}, {}
	if run.dead then return out end -- Task 7 1a: a beaten boss hurts nobody (EXE, obj+0x9B8 bit 2)
	for _, r in ipairs(BossFight.attacks_live(fight)) do
		if r.motion then motion_hits(run, r, out, taken)
		elseif r.shape and r.shape.pos and not r.owner_fighter then -- (a fighter's own: BossRun.ally_hits)
			for _, id in ipairs(fight.ids) do
				if not seen(run, r, id) and not not_his(run, r, id) and not untouchable(run, id) then
					local x, y, z = BossFight.where(fight, id)
					if x and BossRun.touch(r.shape, x, y, z) then
						local n = group_hit(run, r, id)
						if n then
							local sub = (r.sub or 0) ~= 0 and r.sub or BossHits.rehit_sub(atkp_of(run), r.atkp_row, n)
							out[#out + 1] = { r = r, id = id, row = r.atkp_row, sub = sub, pos = r.shape.pos }
						else BossRun.report_block(run, r, id, nil, "invuln") end
					end
				end
			end
		end
	end
	return out
end

-- this attack is done with that fighter
local function seen_by(_, r, id)
	r.hit_ids = r.hit_ids or {}
	r.hit_ids[id] = true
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
-- (Roxas has neither, DATA). Ours for the flag 0x40: a window of a motion he has left already answers no more (its other hand's row,
-- or a second fighter's Guard in the same frame; KH2 restarts the same motion there: no difference). -> true: he staggers
local function stagger(run, r, id, row)
	local o = run.boss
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
		reflected = stagger(run, r, id, BossHits.row(atkp_of(run), r.atkp_row, h and h.sub or r.sub) or {})
	elseif CLASH[kind] then
		local row = BossHits.row(atkp_of(run), r.atkp_row, r.sub)
		-- no row / no RefactSelf column (an older gen): nothing to read, no reflect. An out fighter reflects nothing (rule 5)
		if row and row.refself ~= nil and row.refself ~= 2 and BossFight.alive(run.fight, id) then
			BossFight.attack_hit(run.fight, r, id, "reflect")
			reflected = true
		end
	end
	-- every stop marks the attack on that fighter (a clash: EXE marks his +0xC98 unless the partner is a Type 2 / 3
	-- row with RefactSelf 2, i.e. not for his attack meeting our row 162, but then our 162's own run marks Sora's body)
	mark(run, r, id, h)
	return reflected
end

-- what the winner's blades hit now (core/bossally.lua); balls = where the boss is hit, boss space { {x, y, z, r} .. }. Call before end_frame
function BossRun.ally_hits(run, balls) return run.ally and BossAlly.hits(run.ally, balls) or {} end

function BossRun.report_hit(run, r, id, h)
	-- Roxas: his clash's last blow (row 1836) binds his element 70 on whom it hit, the white burst (DATA B_EX390.bdx L38). Before the
	-- attack's own callback, also for a hit that invulnerable frames refuse
	if run.vm then BdxVM.trigger(run.vm, BossRun.KEY_HIT, { BossFight.handle(run.fight, id), r and r.handle or 0 }, BossRun.STEPS) end
	local cb = BossFight.attack_hit(run.fight, r, id, "hit")
	mark(run, r, id, h)
	if cb and cb.entry and cb.entry ~= 0 then
		run.cbn = (run.cbn or 0) + 1
		BdxVM.spawn(run.vm, cb.entry, { cb.arg or 0 }, "hitcb" .. cb.entry .. "#" .. run.cbn)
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
-- his object, KH cm) turned by his yaw, from his object's position
local function win_place(o, r, w, f)
	local sn, cs = math.sin(o.dir or 0), math.cos(o.dir or 0)
	local px, py, pz = o.pos.x, o.pos.y, o.pos.z
	local list = {}
	for _, s in ipairs(w.shapes or {}) do
		local l = s.track and s.track[f] or (not s.track and s.at) or nil
		if l then
			list[#list + 1] = { pos = { px + l[3] * sn - l[1] * cs, py - l[2], pz + l[3] * cs + l[1] * sn },
				r = s.r, h = s.kind == 0 and s.h or nil }
		end
	end
	r.shapes, r.shape = list, list[1] or { pos = nil, r = 0 }
	r.g = (r.g or -1) + 1 -- its own age, GFR: what the row's Interval counts (the motion's frame goes back at a loop)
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
				key = "m" .. st.serial .. ":w" .. i, flags = 0x101, mn = m.n, -- mn: the motion start it belongs to
				grp = group_for(run, w.atkp, (w.n or 0) > 0 and st.last or nil), -- M4: a third value above 0 = the last one's
				callback = nil, reflecter = 0, shape = { pos = nil, r = 0 }, shapes = {} }
			fight.attacks[h] = r
			st.open[i], st.last = r, r.grp
		end
		if r then win_place(o, r, w, f) end
	end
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
-- (single-player KH2 skips nothing in 242 / 246 / 247) (final fix wave items 2, 3).
BossRun.RC_SLOTS = { [242] = true, [246] = true, [247] = true }
BossRun.THE_END = 242
local function involved(run, id, slot)
	local f = run.fight
	if f.captured and BossFight.id_of(f, f.captured) == id then return true end
	if slot ~= BossRun.THE_END and f.pick == id then return true end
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
	if BossRun.RC_SLOTS[s] and n_in(run) > 1 and not involved(run, id, s) then return "rc" end
	return nil
end
-- hit.immune (his element bytes multiply to 0, sv_boss.lua): KH2 still adds the karma (EXE, no test) and runs the act
-- callback and trigger 6 (EXE), but the kind +0x26 is 0: damage_is_reaction false, no flinch / blow / knock-back
function BossRun.hit_boss(run, id, dmg, karma, react, hit)
	local skip = BossFight.is_in(run.fight, id) and BossRun.hit_skips(run, id) or nil
	local ok, spared = BossFight.hit_boss(run.fight, id, dmg, karma, hit and hit.kills)
	if ok and skip then
		run.log(("kh2sora: BOSS hit skip %s by=%d slot=%d"):format(skip, id, run.boss.motion.slot))
	elseif ok then
		local o = run.boss
		local addr = dmg_take(run)
		local rec, final = Battle.damage_rec(run.vm, react or 0, addr, o, hit and hit.immune)
		BossObj.on_hit(o, rec)
		local th = BdxVM.trigger(run.vm, BossRun.KEY_DAMAGE, { rec }, BossRun.STEPS)
		if th and th.pc then run.dmg.live[th] = addr else run.dmg.free[#run.dmg.free + 1] = addr end
		do
			local x, _, z = BossFight.where(run.fight, id)
			local dx, dz = 0, 0
			if x then dx, dz = o.pos.x - x, o.pos.z - z end
			local l = math.sqrt(dx * dx + dz * dz)
			if l > 1e-6 then dx, dz = dx / l, dz / l else dx, dz = -o.dirv[1], -o.dirv[3] end
			BossObj.hurt(o, { kind = final, raw = react or 0, arg = hit and hit.arg or 0, ks1 = hit and hit.ks1, ks2 = hit and hit.ks2, dir = { dx, dz }, by = id }) -- the killing hit too: EXE, D-BOSS-72
		end
	end
	-- plan 3 Task 6 fix round 1: HP 0 -> the class's death routine (boss: EXE ->
	-- EXE) starts the act "dead" when the table has it (EXE), at once; the finish body
	-- (core/bossfinish.lua) runs it. Roxas: DATA act table L1715 "dead" -> L35294
	if ok and run.fight.hp_zero and not run.dead then
		run.dead = true
		run.dead_act = BossObj.act_engine(run.boss, BossRun.DEAD_ACT)
	end
	return ok, spared
end

function BossRun.out(run, id, why) return BossFight.out(run.fight, id, why) end

-- ------------------------------------------------------------------ reaction commands (plan 3 Task 5; header)
-- command_override_top's player (world.lua): the fighter the calling hook runs on (on_h), else the fighter the boss holds
-- captured now; only a fighter still in (rule 5). Never rule 7's pick, never passed on (Task 5 fix round 1)
-- what goes on between him and that fighter: the start of his motion and the capture. A late press counts only while it is the same
local function cmd_key(run, who)
	local p = run.proxies[BossFight.handle(run.fight, who)]
	return (run.boss.motion.n or 0) .. ":" .. (p and p.capture and p.capture_n or 0)
end
function BossRun.cmd_top(run, ids, on_h)
	local fight = run.fight
	local who = on_h and BossFight.id_of(fight, on_h)
	if not who then
		local h = fight.captured
		local p = h and run.proxies[h]
		if p and p.capture then who = BossFight.id_of(fight, h) end
	end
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

function BossRun.rc_offers(run)
	local rows = run.reactions
	if #rows == 0 then return end
	local o, fight = run.boss, run.fight
	local groups = o.motion.groups or {}
	local who = fight.pick
	local x, y, z
	if who then x, y, z = BossFight.where(fight, who) end
	if not x then return end
	local sn, cs = math.sin(o.dir or 0), math.cos(o.dir or 0)
	local cmdt = run.def_tables and run.def_tables.cmd or {}
	for _, r in ipairs(rows) do
		if groups[r.group] then
			if r.bone ~= 16384 then
				if not run.rc_bone then run.rc_bone = true; run.log("kh2sora: BOSS reaction row on bone " .. tostring(r.bone) .. " not placed") end
			else
				local lx, ly, lz = r.x or 0, (r.y or 0) + (r.ph or 0), r.z or 0
				local shape = { pos = { o.pos.x + lz * sn - lx * cs, o.pos.y - ly, o.pos.z + lz * cs + lx * sn }, r = r.r or 0,
					h = (r.shape == 0) and r.h or nil }
				local c = cmdt[r.cmd]
				local gate = c and c.flags and math.floor(c.flags / 64) % 2 == 1
				local ok = not gate or cmd26(run.proxies[BossFight.handle(fight, who)]) == c.require
				if ok and BossRun.touch(shape, x, y, z) then BossCmd.offer(fight, who, r.cmd, BossCmd.RC, cmd_key(run, who)) end
			end
		end
	end
end

function BossRun.press(run, id, cmd, slot, late)
	-- boss fix wave B8: beaten ("dead" started), gone or over = no press (no REACTION_CALLBACK after the fight)
	if run.dead or BossRun.state(run) ~= "on" then return false, "over" end
	local h = BossFight.handle(run.fight, id)
	local ok, why = BossCmd.take(run.fight, id, cmd, slot, late, h and cmd_key(run, id))
	if not ok then return false, why end
	run.rcn = (run.rcn or 0) + 1
	BdxVM.trigger(run.vm, BossRun.KEY_REACTION, { h, cmd, BossRun.AIM }, BossRun.STEPS)
	run.log(("kh2sora: BOSS rc %d cmd=%d slot=%d%s"):format(id, cmd, slot or 0, why > 0 and (" late=%d"):format(why) or ""))
	return true
end

function BossRun.boss_strikes(run)
	local out, h = {}, run.boss.handle
	if run.dead then return out end -- Task 7 1a
	for _, s in ipairs(run.fight.strikes or {}) do
		local r = s.atk
		if s.handle == h and r and r.owner_fighter and BossFight.alive(run.fight, r.owner_fighter) then
			out[#out + 1] = { id = r.owner_fighter, row = r.atkp_row, sub = r.sub }
		end
	end
	return out
end

function BossRun.state(run)
	if run.boss.left then return "left" end
	return BossFight.state(run.fight)
end

-- plan 4 Task 7 (header)
function BossRun.holds(run)
	local out = {}
	if run.dead or BossRun.state(run) ~= "on" then return out end
	local fight = run.fight
	for _, id in ipairs(fight.ids) do
		local p = BossFight.is_in(fight, id) and run.proxies[BossFight.handle(fight, id)]
		if p and p.capture and p.capture_slot then
			local m = p.motions and p.motions[p.capture_slot]
			out[id] = { slot = p.capture_slot, n = p.capture_n or 0, t = p.motion and p.motion.t or 0, len = m and m.len or 0,
				cam = p.cam }
			if p.pinned then out[id].place = { x = p.pos.x, y = p.pos.y, z = p.pos.z, yaw = p.dir or 0 } end
		end
	end
	return out
end

-- the cameras his script has started on the fighters still in: { [id] = { name, n = the how-manieth } } (held or not)
function BossRun.cams(run)
	local out, fight = {}, run.fight
	for _, id in ipairs(fight.ids) do
		local p = BossFight.is_in(fight, id) and run.proxies[BossFight.handle(fight, id)]
		if p and p.cam_n then out[id] = { name = p.cam, n = p.cam_n } end
	end
	return out
end

function BossRun.begin_tick(run) run.vm.budget = BossRun.TICK_STEPS end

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
