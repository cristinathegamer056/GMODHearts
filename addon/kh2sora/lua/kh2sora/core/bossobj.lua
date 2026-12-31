-- The boss object: what KH2's engine keeps for one object that an AI script drives (position, direction, acts,
-- motion, flags). Pure: no GMod globals. Under GMod: include("kh2sora/core/bossobj.lua"); LuaJIT: require.
-- Read from the PC exe (our notes section 5); KH2 units: cm, radians,
-- motion time in 60 Hz frames (GFR). KH2's y axis points down (a jump goes to negative y).
--
-- Acts (EXE add, EXE start, EXE push, EXE the per-frame run): an act is a named
-- row of the script's act table {entry, on_end, on_start, priority, flags}. Starting one ends the current act (its
-- on_end callback runs at once, its thread is killed), spawns a thread at `entry` with the script's object address as
-- its only argument, then runs on_start at once. The act thread runs inside the object's update, one step (to its
-- next halt) per frame. When it ends, the next queued act (act_push) starts in the same frame. Flags: 2 = locked
-- (act_start / act_push do nothing while it runs), 1 clear = waits while the object is in the air or the motion has
-- no control.
-- The frame's order (anim fix; EXE): the wishes cleared, the motion's tick with its frame triggers and ranges
-- (BossObj.begin), then the script (OBJ_MAIN and the other contexts, then the acts: EXE; BossRun.frame / BossObj.
-- act_update), then the action's own update, the yaw's steering, the root's delta (EXE) and the mover (BossObj.move).
-- Motion (EXE start, EXE the per-frame tick, EXE): time t counts up by frametime x
-- speed. A motion the script starts comes after that frame's tick, so it stands at its start frame in that frame. Blend
-- b > 2: t runs from 2 to b first, then from the start frame.
-- At the end (t >= len) a pushed motion starts, else t wraps to loop_top; either way motion_is_end is true for that one
-- frame. Lengths: def.motions[slot] = {len =, loop_top =} (gen/boss_<name>.lua, plan 3); a slot it does not have
-- gets def.default_len (GUESS 60, D-BOSS-5).
-- Root movement (plan 3 Task 4, carry 1): the motion's root track moves the object (EXE: the root at the
-- motion's time t minus the last one (motion+0xEC), the delta at +0xFC; no root while it blends (+0x48 > 0); EXE
-- at the loop seam: the end's part plus the new part; EXE: the yaw delta first, then the delta turned by the
-- object's yaw; EXE adds it to the frame's other movement). def.motions[slot].root = {x, y, z, yaw}, 0-based by
-- GFR (gen, DATA the bake's motion.bin: KH cm, +x left, +y up, +z forward of the motion). A fresh motion starts its root
-- where it starts (no jump; KH2's reset in EXE not read to the last field: GUESS-light). A track that lifts
-- (any y) keeps the floor from pulling him down while it plays (o.root_air; GUESS: KH2 has no such flag, D-BOSS-6).
-- Plan 4 Task 4: his fall as KH2 (BossObj.tick / BossObj.sysjump / BossObj.action_step below): a motion range of type 3 /
-- 24 / 30 holds him in the air (o.float), obj_sysjump starts the fall action 1, and left above the floor in a ground
-- action his script's fall trigger runs (o.on_fall, core/bossrun.lua: key 13).
-- An ordinary enemy (o.mob: its world is core/mobworld.lua's) has more of KH2's object class than the three bosses, whose fights stay as they are: the class's own
-- fall and landing, a fall when a float ends, the edges of a floor, "stuck". Each such place asks o.mob (tests/test_mobobj.lua, test_mobworld.lua).
local BdxVM, BdxMath, BossFx, Hurt, Params, Actor, BossBody
if include then
	BdxVM, BossFx = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bossfx.lua")
	BdxMath = include("kh2sora/core/bdxcall/math.lua")
	Hurt, Params, Actor = include("kh2sora/core/hurt.lua"), include("kh2sora/core/params.lua"), include("kh2sora/core/actor.lua")
	BossBody = include("kh2sora/core/bossbody.lua")
else
	BdxVM, BossFx = require("kh2sora.core.bdxvm"), require("kh2sora.core.bossfx")
	BdxMath = require("kh2sora.core.bdxcall.math")
	Hurt, Params, Actor = require("kh2sora.core.hurt"), require("kh2sora.core.params"), require("kh2sora.core.actor")
	BossBody = require("kh2sora.core.bossbody")
end
local bit = bit or require("bit")
local band, bor, bnot, lshift = bit.band, bit.bor, bit.bnot, bit.lshift
local wrap = BdxMath.wrap

local BossObj = {}

BossObj.HANDLE = 0x7F000000 -- the boss's engine handle (stand-in for KH2's object pointer; outside VM memory)
BossObj.TURN_K = 2.0 -- turn_dir multiplies the rate by this (EXE reads EXE; see section 5)
BossObj.DEFAULT_TURN = 0.19634954631328583 -- the object's own turn rate obj+0x134, rad: EXE (every object's
-- defaults at obj+0x128: walk 2, run 8, 160, this = 0x3E490FDB, the fall's cap = sstm FallMax); EXE would replace
-- them by a move table row, DATA 00objentry B_EX390 +0x4E = 0: he has none
BossObj.TURN_NEAR = 50 -- cm: EXE turn only to a target farther than this (EXE)
BossObj.DEFAULT_LEN = 60 -- GUESS (D-BOSS-5): motion length when the def has none for a slot
BossObj.BLEND_MIN = 2.0 -- a blend at or below this starts at once (EXE = 2.0)
BossObj.STEPS = 20000 -- VM steps per run (our guard, not KH2)
local QUEUE = 15 -- act_push keeps at most 15 (a ring of 16, EXE)
local MOTION_PUSH = 4 -- motion_push ring (EXE)

local function vec_yaw(yaw)
	yaw = wrap(yaw)
	return { math.sin(yaw), 0, math.cos(yaw), yaw }
end

-- KH2's boss class (00objentry type 3; Roxas too, DATA) switches on patterns 2, 10 and 15 of obj+0xD10 when it is made (EXE).
-- 10: only a finisher takes his last HP (core/bossfight.lua BossFight.spares). 2 and 15 are about who hits him: Sora's friends (15: one of
-- their light hits takes 1 HP, EXE), nobody here. As reactions 10 and 15 keep every kind (DATA 00battle patn). Enemies (type 4) have none of it
BossObj.BOSS_PATTERNS = 0x8404

function BossObj.new(def)
	def = def or {}
	local p = def.pos or {}
	local yaw = def.dir or 0
	local o = {
		def = def,
		handle = def.handle or BossObj.HANDLE,
		pos = { x = p.x or p[1] or 0, y = p.y or p[2] or 0, z = p.z or p[3] or 0 },
		dir = wrap(yaw), dirv = vec_yaw(yaw), wish_dir = wrap(yaw), xyzrot = false,
		turn_speed = def.turn_speed or BossObj.DEFAULT_TURN,
		acts = {}, act = nil, act_row = nil, act_th = nil, act_prio = 0, act_lock = false, act_wait = false,
		act_new = false, act_queue = {}, act_table = nil, script_obj = nil, vm = nil,
		bone_point = BossObj.key_point, -- (core/bossfx.lua)
		motions = def.motions or {}, default_len = def.default_len or BossObj.DEFAULT_LEN,
		motion = { slot = -1, t0_gfr = 0, speed = 1, loop = false, t = 0, len = 0, loop_top = 0, blend = 0, blend0 = 0, none = false,
			fresh = false, ended = false, push = {}, no_control = false, hook = nil, range = 0, trigger = 0, groups = {},
			on = {} }, -- on[type] = that range type is active at its frame (EXE obj+0x18C / +0x190)
		flags = {}, -- words: flags[n >> 5] bit (n & 31) (EXE: obj+0x120)
		hp = def.hp or 0, sheet = def.sheet, sheet_addr = def.sheet_addr or 0,
		unit_args = def.unit_args or {}, appear_way = def.appear_way or -1,
		move_req = nil, movement = nil, moved = { 0, 0, 0 }, wish_move = { 0, 0, 0 },
		-- the action (EXE obj+0xC): hop 9, fall 1, blow 4, flying 5, none = 0; air = its flag bit 0 (an air action); pend = an
		-- armed take-off (obj+0x648); chain_* = the motions near the top / on landing (obj+0x118 / +0x11C, on = +0x124 bit 0)
		air = false, hop = nil, pend = nil, chain_up = -1, chain_land = 5, chain_on = false, act_tmr = 0, act_v = { 0, 0, 0 }, vel = { 0, 0 }, root_d = nil, root_air = false, alpha = 1, fade = nil, left = false,
		parts_hidden = {}, patterns = def.patterns or BossObj.BOSS_PATTERNS, events = {}, btl_bits = def.btl_bits or 0,
		-- plan 4 Task 1: the motion's pattern words obj+0xD14 / +0xD18 (range 36 / 37), the reaction-pattern rows (DATA
		-- 00battle patn), the knock-back (obj+0xD24 dir / +0xD30 speed), our frame clock, the pending 0x1C check (ours, MP)
		lands = def.lands, -- (class_land)
		groups0 = def.groups0 or 1, shut = {}, -- (BossObj.group_on); 1 = group 0: DATA B_EX390.mdlx, the word at +4 of the collision table
		d14 = 0, d18 = 0, patn = def.patn, patn_order = def.patn_order or {}, knock = 0, knock_dir = nil, clock = 0,
		hurt_due = nil, shove_x = 0, shove_z = 0, -- (obj+0xA48)
		aim = nil, -- () -> x, z of his own target record obj+0xBF8 | nil (core/bossrun.lua)
		anmatr_off = {}, -- motion effects switched off, by element id (obj+0x1B8, EXE; Roxas never does)
	}
	return o
end

local function log(o, s) if o.vm then o.vm.log(s) end end

-- Requests for the clients (effects, sounds, parts, screen, camera, commands): o.events, a list of tables
-- {kind, ...} (core/bdxcall/world.lua M.line makes the "BOSS ..." line). The glue (plan 2 Task 7) takes them every
-- frame with BossObj.drain; the list keeps at most EVENTS_MAX (ours), dropping the oldest, so a fight without a
-- reader cannot grow it without end (one "BDX events full" log line per object).
BossObj.EVENTS_MAX, BossObj.event, BossObj.FX0 = BossFx.EVENTS_MAX, BossFx.event, BossFx.FX0
function BossObj.drain(o)
	local ev = o.events
	o.events = {}
	return ev
end

-- Effects: KH2 answers an effect pointer; ours a handle FX0 + 16 n per object and a record o.fx[handle]
-- (core/bossfx.lua: what a start answers, how long it is active; BossObj.tick ages them and drops the ended ones).
BossObj.FX0 = BossFx.FX0
BossObj.fx_start = BossFx.start -- (core/bossfinish.lua: his death burst; the client loads that file, so it includes no boss core)

-- Flags (EXE set, EXE reset, EXE check): bit n of the words at obj+0x120.
function BossObj.set_flag(o, n)
	local w = math.floor(n / 32)
	o.flags[w] = bor(o.flags[w] or 0, lshift(1, n % 32))
end
function BossObj.reset_flag(o, n)
	local w = math.floor(n / 32)
	o.flags[w] = band(o.flags[w] or 0, bnot(lshift(1, n % 32)))
end
function BossObj.check_flag(o, n)
	return band(o.flags[math.floor(n / 32)] or 0, lshift(1, n % 32)) ~= 0
end

-- Direction. Normal mode: dirv = (sin yaw, 0, cos yaw, yaw), yaw = atan2(x, z) (EXE).
-- After set_xyzrot the object is in rotation mode: dirv = the three angles, yaw = the y angle (EXE), and
-- set_dir keeps that mode; turn_dir does nothing there.
function BossObj.set_yaw(o, yaw)
	o.dirv = vec_yaw(yaw)
	o.dir = o.dirv[4]
	o.wish_dir = o.dir
	o.xyzrot = false
end
function BossObj.set_dir(o, x, y, z, w)
	if o.xyzrot then
		o.dirv = { x, y, z, y }
		o.dir = y
		return
	end
	if o.attach and o.attach_local and not o.proxy then -- he hangs on another: v is three angles in that one's frame, v.y his turn (EXE with obj+0x9B8 bit 3, which EXE sets); D-BOSS-545
		local L, was = o.attach_local, o.attach_turn or 0
		local s, c = math.sin(y - was), math.cos(y - was)
		L[1], L[3], L[4] = L[1] * c + L[3] * s, L[3] * c - L[1] * s, L[4] + y - was
		o.attach_turn = y
		BossObj.set_yaw(o, (o.attach_face or 0) + L[4])
		return
	end
	BossObj.set_yaw(o, math.atan2(x, z))
end
function BossObj.set_xyzrot(o, x, y, z)
	o.dirv = { x, y, z, y }
	o.dir = y
	o.xyzrot = true
end
-- the rows (x, y, z axis: his left, down, his back) of an object turned by obj_set_xyzrot (core/bdxcall/battle.lua mat_angles backwards)
function BossObj.rot_rows(o)
	local d = o.dirv
	local a, b, c = d[1], d[2], d[3]
	if not o.xyzrot then a, b, c = 0, o.dir + math.pi, 0 end -- (EXE: x = his left, z = his back)
	local sa, ca, sb, cb, sc, cc = math.sin(a), math.cos(a), math.sin(b), math.cos(b), math.sin(c), math.cos(c)
	return { cb * cc, cb * sc, -sb }, { sa * sb * cc - ca * sc, sa * sb * sc + ca * cc, sa * cb }, { ca * sb * cc + sa * sc, ca * sb * sc - sa * cc, ca * cb }
end
-- where he is aimed at, boss space: his lock-on part (collision row type 3) on its bone as his motion has it now (gen motions[slot].aim, 0-based:
-- left, up, ahead a GFR), else def.target_height over his place (a build without; the lock-on takes that one: core/actor.lua)
function BossObj.aim(o)
	local p, m = o.pos, o.motion
	local k = m and m.aim
	if not k then return p.x, p.y - (o.def and o.def.target_height or 0), p.z end
	local i = 3 * math.max(0, math.min(math.floor(m.blend > 0 and m.t0_gfr or m.t), (#k + 1) / 3 - 1))
	local s, c = math.sin(o.dir), math.cos(o.dir)
	return p.x - k[i] * c + k[i + 2] * s, p.y - k[i + 1], p.z + k[i + 2] * c + k[i] * s -- (left = (-cos, sin) in (x, z), as every track of his)
end
-- bone 2 of a boss's weapon as his motion has it now (gen ally.<hand>.motions[slot].key): the point (or with w 0 the way) x along the bone's own
-- x axis, boss space. nil: another bone, or no track. The track is 0-based (builder/gmod/bossdata.py Zero), six numbers a GFR
-- .. and the bones of a boss that his script asks for the way they point (gen motions[slot].bones: Xigbar's muzzles)
function BossObj.key_point(o, bone, x, w)
	local m = o and o.motion
	local row = m and o.motions and o.motions[m.slot]
	local k = row and (bone == 2 and row.key or row.bones and row.bones[bone])
	if not k then return nil end
	local f = math.floor(m.blend > 0 and m.t0_gfr or m.t)
	local i = 6 * math.max(0, math.min(f, (#k + 1) / 6 - 1))
	local l, u, a = w * k[i] + x * k[i + 3], w * k[i + 1] + x * k[i + 4], w * k[i + 2] + x * k[i + 5] -- left, up, ahead
	local X, Y, Z = BossObj.rot_rows(o)
	local p = o.pos
	return w * p.x + l * X[1] - u * Y[1] - a * Z[1], w * p.y + l * X[2] - u * Y[2] - a * Z[2], w * p.z + l * X[3] - u * Y[3] - a * Z[3]
end
-- A bone that the boss's own file knows at the frames his script asks for it (def.points[bone][slot] = { { frame, left, up, ahead } .. }, the script's offset in it): the last one that is
-- reached, or the first
function BossObj.fixed_point(o, bone)
	local m = o and o.motion
	local rows = m and o.def and o.def.points and o.def.points[bone]
	rows = rows and rows[m.slot]
	if not rows then return nil end
	local f, r = m.blend > 0 and m.t0_gfr or m.t, rows[1]
	for i = 2, #rows do if f >= rows[i][1] - 1 then r = rows[i] end end
	local X, Y, Z = BossObj.rot_rows(o)
	local p = o.pos
	return p.x + r[2] * X[1] - r[3] * Y[1] - r[4] * Z[1], p.y + r[2] * X[2] - r[3] * Y[2] - r[4] * Z[2], p.z + r[2] * X[3] - r[3] * Y[3] - r[4] * Z[3]
end
-- turn toward (x, z) by at most rate x 2 radians (rate 0 = the object's own); true while still turning
-- (EXE: no frametime factor)
function BossObj.turn_dir(o, x, z, rate)
	if o.xyzrot then return false end
	if rate == 0 or rate == nil then rate = o.turn_speed end
	rate = rate * BossObj.TURN_K
	local want = math.atan2(x, z)
	local d = wrap(want - o.dir)
	local turning = true
	if d > rate then want = wrap(rate + o.dir)
	elseif -rate > d then want = wrap(o.dir - rate)
	else turning = false end
	BossObj.set_yaw(o, want)
	return turning
end

-- The wish obj+0x7A8 (obj_wish_dir, frame trigger 15): every frame, after the acts and before the mover, his yaw goes
-- toward it by at most his own rate x frametime (EXE his class's update EXE ->
-- EXE). set_dir / turn_dir set the wish too (EXE), so then nothing is left to turn.
function BossObj.steer_yaw(o, gfr)
	if o.xyzrot then return end
	local d = wrap(o.wish_dir - o.dir)
	if d == 0 then return end
	local k, wish = o.turn_speed * gfr, o.wish_dir
	if d > k then d = k elseif d < -k then d = -k end
	BossObj.set_yaw(o, o.dir + d)
	o.wish_dir = wish
end

-- His target seen from him -> dx, dz | nil: his own target record (obj+0xBF8, the one btlobj_target answers), farther than
-- 50 cm on the flat (EXE); battle bit 1 only (EXE case 0x16, EXE case 0xF)
local function to_target(o)
	if band(o.btl_bits or 0, 2) == 0 or not o.aim then return nil end
	local x, z = o.aim()
	if not x then return nil end
	local dx, dz = x - o.pos.x, z - o.pos.z
	if dx * dx + dz * dz <= BossObj.TURN_NEAR ^ 2 then return nil end
	return dx, dz
end

-- Motion
-- with a motion set hooked (motion_hook), its slot first: def.motion_sets[set][slot] (EXE order)
function BossObj.motion_len(o, slot)
	local sets, hook = o.def.motion_sets, o.motion and o.motion.hook
	local m = hook and sets and sets[hook] and sets[hook][slot] or o.motions[slot]
	if m and m.len then return m.len, m.loop_top or 0 end
	return o.default_len, 0
end
-- the slot's row (hooked set first, as motion_len)
local function motion_row(o, slot)
	local sets, hook = o.def.motion_sets, o.motion and o.motion.hook
	return hook and sets and sets[hook] and sets[hook][slot] or o.motions[slot]
end
-- the root track at time t (linear between its GFR keys, clamped to its ends) -> x, y, z, yaw
local function root_at(r, t)
	local n = #r.z -- 0-based: r.z[0 .. n]
	if t <= 0 then return r.x[0], r.y[0], r.z[0], r.yaw[0] end
	if t >= n then return r.x[n], r.y[n], r.z[n], r.yaw[n] end
	local a = math.floor(t)
	local f = t - a
	local b = a + 1
	return r.x[a] + (r.x[b] - r.x[a]) * f, r.y[a] + (r.y[b] - r.y[a]) * f, r.z[a] + (r.z[b] - r.z[a]) * f,
		r.yaw[a] + (r.yaw[b] - r.yaw[a]) * f
end
BossObj.root_at = root_at
local function lifts(r)
	if not r then return false end
	for g = 0, #r.y do if math.abs(r.y[g]) > 1e-3 then return true end end
	return false
end
-- true when the def has the boss's real motions (def.motions_exact, plan 3: a gen table) and neither set has this slot
local function no_motion(o, slot)
	if not o.def.motions_exact then return false end
	local sets, hook = o.def.motion_sets, o.motion and o.motion.hook
	return not ((hook and sets and sets[hook] and sets[hook][slot]) or o.motions[slot])
end
local fire, fire_fx -- frame triggers (below)
-- slot, blend frames, start frame (EXE); clears the motion_push queue.
-- A slot in neither set (plan 3 Task 3, Roxas' 44 / 45 with def.motions_exact): EXE finds no motion, EXE
-- clears the motion pointer (+0x18) and fails, so the slot (+0x28) is not changed and the tick (EXE) returns at
-- once: m.none, the motion stops where it is and never ends (the pushed motions are dropped too: EXE resets them
-- before the lookup). What KH2 then draws (the last pose) is GUESS.
function BossObj.motion_start(o, slot, blend, start, keep_push)
	local m = o.motion
	BossFx.motion_start(o) -- plan 5 Task 2 fix 1: the effects tied to the last motion end
	if no_motion(o, slot) then
		m.none, m.fresh, m.ended = true, false, false
		BossObj.motion_ranges(o)
		if not keep_push then m.push = {} end
		return
	end
	m.none, o.chain_on = false, false -- (EXE clears obj+0x124 bit 0: the leap's next motions are off)
	local len, top = BossObj.motion_len(o, slot)
	m.slot, m.len, m.loop_top = slot, len, top
	m.loop = top < len
	-- fix round 1 (M2): started after his update (o.late: a hit, task 21000; a thread, 20500), the next tick skips it once
	-- (motion+0x34 bit 0; started inside the update, a landing's too, EXE clears the bit at once: EXE's end)
	m.fresh, m.ended = o.late or false, false
	blend, start = blend or 0, start or 0
	if blend <= BossObj.BLEND_MIN then m.t, m.blend, m.t0_gfr = start, 0, start
	else m.t, m.blend, m.t0_gfr = 2.0, blend, start end
	-- plan 4 Task 3: the start's blend, kept for the motion's whole life (m.blend counts down to 0): the client draws the
	-- whole motion with the fade-in variant it started with (core/bossdraw.lua BossDraw.seq, D-BOSS-17)
	m.blend0 = m.blend
	if not keep_push then m.push = {} end
	local row = motion_row(o, slot)
	m.root = row and row.root or nil
	if m.root then m.rlast = { root_at(m.root, m.t0_gfr) } else m.rlast = nil end
	o.root_air = not o.mob and lifts(m.root) -- (KH2 has no such flag: an enemy is held by its ranges alone)
	m.body = row and row.body or nil
	m.hurt = row and row.hurt or nil -- the balls he is hit on (core/bossbody.lua)
	m.guard = row and row.guard or nil -- its guards' places (BossObj.guards)
	m.rc = row and row.rc or nil -- where his reaction rows on a bone are (BossRun.prompt_at)
	m.aim = row and row.aim or nil -- his lock-on part's middle (BossObj.aim)
	m.hits = row and row.hits or nil -- his attack windows (core/bossrun.lua motion_attacks; fix round 1)
	m.rg, m.ft = row and row.rg or nil, row and row.ft or nil -- the motion's range / frame triggers (DATA, gen; Task 5)
	m.n = (m.n or 0) + 1 -- which start this is (a new start = new window attacks)
	-- the ranges at the start frame at once, and its frame triggers unless a blend comes first (EXE,
	-- EXE(start, -1))
	BossObj.motion_ranges(o)
	if m.blend <= 0 then fire(o, start, nil); fire_fx(o) end
end
-- Where his body is drawn from the object (plan 3 Task 4 carry 1): bone 0 moving inside the pose (def.motions[slot].body =
-- bone 0 minus its rest, 0-based by GFR, the motion's own frame: +x left, +y up, +z forward; gen, DATA pose.bin) is no
-- object movement in KH2 (EXE reads only the root curve), so KH2 draws the body away from the object (p242: up to
-- 27 m). -> x, y, z boss space (KH2 cm, y down), turned by the yaw; at the start frame while a blend holds it (D-BOSS-17);
-- 0, 0, 0 without a track. sv_boss.lua moves his hurtbox there (GUESS-light: KH2's body collision hangs on his bones).
function BossObj.body_off(o)
	local m = o.motion
	local b = m.body
	if not b then return 0, 0, 0 end
	local t = m.blend > 0 and m.t0_gfr or m.t
	local n = #b.z
	if t < 0 then t = 0 elseif t > n then t = n end
	local a = math.floor(t)
	local f, c = t - a, math.min(a + 1, n)
	local lx, ly, lz = b.x[a] + (b.x[c] - b.x[a]) * f, b.y[a] + (b.y[c] - b.y[a]) * f, b.z[a] + (b.z[c] - b.z[a]) * f
	local face = BossObj.facing(o)
	local sn, cs = math.sin(face), math.cos(face)
	return lz * sn - lx * cs, -ly, lz * cs + lx * sn
end

-- motion_change (EXE): nothing when it is the motion already playing; between the walk / run slots 1
-- and 2 the new one starts at the same phase
function BossObj.motion_change(o, slot, blend, ft)
	local m = o.motion
	if slot == m.slot then return end
	local start = 0
	if (m.slot == 1 or m.slot == 2) and (slot == 1 or slot == 2) and m.len > 0 then
		local len = BossObj.motion_len(o, slot)
		start = math.fmod(len * (((ft or 1) + m.t + blend) / m.len), len)
	end
	BossObj.motion_start(o, slot, blend, start)
end
-- KH2 begins every object with it, before its script's first line (EXE BOSS EXE; ENEMY the same): with no motion yet and one in slot 0 it stands
-- in that, blend 0, from frame 0; then triggers 0 and 1 (EXE). Without it nothing of him is drawn as his script has it until it starts a motion: Saix's does at 230, Sephiroth's at 220 (D-BOSS-472)
function BossObj.stand(o)
	if o.motion.slot >= 0 or not motion_row(o, 0) then return end
	BossObj.motion_start(o, 0, 0, 0)
	o.motion.fresh = true -- (started outside his update: as motion_start's o.late)
end
function BossObj.motion_push(o, slot, blend, start)
	local m = o.motion
	if #m.push >= MOTION_PUSH then table.remove(m.push, 1) end -- a ring of 4 overwrites the oldest
	m.push[#m.push + 1] = { slot = slot, blend = blend or 0, start = start or 0 }
end
function BossObj.motion_in_loop(o)
	local m = o.motion
	return m.slot >= 0 and m.blend <= 0 and m.loop_top <= m.t
end

-- the root delta from the last sample to time t (EXE), added to o.root_d
local function root_step(o, m, t)
	local x, y, z, yaw = root_at(m.root, t)
	local l = m.rlast
	local d = o.root_d or { 0, 0, 0, 0 }
	d[1], d[2], d[3], d[4] = d[1] + x - l[1], d[2] + y - l[2], d[3] + z - l[3], d[4] + yaw - l[4]
	o.root_d = d
	m.rlast = { x, y, z, yaw }
end

local function root_yaw(o) local l = not o.xyzrot and o.motion.root and o.motion.rlast; return l and l[4] or 0 end -- how far the motion's root has turned him so far

local function motion_tick(o, dt)
	local m = o.motion
	m.trigger, m.revenge = 0, false -- (+0x155, EXE)
	if m.slot < 0 or m.none then return end -- EXE: no motion pointer, no time
	m.ended = false
	local old = m.t
	local t = old + dt * m.speed
	if t == 1.0 and old == 0 then t = 2.0 end -- EXE: the first step from 0 lands on 2
	m.t = t
	if m.blend > 0 then
		if t >= m.blend then -- the blend is over: the start frame's triggers now, then up to the time
			m.t = t - m.blend + m.t0_gfr; m.blend = 0
			fire(o, m.t0_gfr, nil)
			fire(o, m.t0_gfr, m.t)
		end
		return
	end
	if t < m.len then return fire(o, old, t) end
	fire(o, old, m.len)
	if m.root then root_step(o, m, m.len) end -- the end's part (EXE keeps it across the seam)
	if #m.push == 0 then
		t = t - m.len + m.loop_top
		if t > m.len then t = m.len end
		m.t = t
		if m.root then m.rlast = { root_at(m.root, m.loop_top) } end -- the new part from loop_top (BossObj.move)
		fire(o, m.loop_top, t)
	else
		local p = table.remove(m.push, 1)
		BossObj.motion_start(o, p.slot, p.blend, p.start, true)
	end
	m.ended = true
end

-- The motion's script-visible bits, once per frame after the tick (plan 3 Task 5). KH2 clears them every frame (EXE
-- EXE: motion +0x154 and the group words obj+0x5A0) and sets them again from every range trigger active at the
-- frame (EXE: start <= f < end, end -1 = to the motion's end) through EXE: types 16..19 -> +0x154 bits
-- 0..3, which obj_motion_check_range(obj, 1..4) reads (EXE: obj+0x2AC = +0x158 + 0x154); type 4 [g] -> group g
-- on (EXE; a reaction / hit collision row of that group is live, EXE). Frame triggers 9..12 -> +0x155
-- bits 0..3 (EXE), which obj_motion_check_trigger(obj, 1..4) reads (EXE). f = t; while a blend
-- holds the start frame, f = the start frame (D-BOSS-17, as the attack windows). Frame triggers (EXE) fire when the
-- time passes them: old < F <= t, at a loop's wrap old < F <= len and loop_top < F <= t (EXE),
-- those on the start frame at the start, or with a blend at its end; a script bit lasts until the next tick.
-- Anim fix: range 9 = no control (obj+0x18C bit 9); frame trigger 0 = the take-off of an armed leap (BossObj.take_off).
-- Frame trigger 0x1C (boss fix wave A4; EXE case 0x1C: the karma break-out check) sets m.revenge for that frame;
-- core/bossrun.lua runs BossFight.revenge_check on it.
-- Plan 4 Task 1: with battle bit 1 (obj+0x6C8 & 2) range 36 [n] sets bit n of obj+0xD14 and range 37 [n] bit n of obj+0xD18
-- (EXE case 0x24 / 0x25); both words are cleared every frame and at a motion start (EXE, called by the
-- tick EXE and the start EXE). Ours (MP, D-BOSS-14): a pending 0x1C check of a flinch another fighter
-- restarted (BossObj.hurt, o.hurt_due) fires on its first flinch's frame.
-- Plan 5 Task 2: frame trigger 1 [id] starts element `id` (EXE case 1 -> EXE) unless o.anmatr_off has it,
-- then the script hears of it in the same frame: o.on_anmatr(id, handle), handle 0 when his table has no such element
-- (core/bossrun.lua: trigger 16). They run last (ours): the script may start another motion.
BossObj.FT_REVENGE = 0x1C -- EXE
BossObj.FT_FX = 1 -- EXE
-- Anim fix: range 22 [deg] turns him toward his target every frame it is on (EXE case 0x16 -> EXE ->
-- turn_dir by deg, 0 = his own rate); frame trigger 15 [deg]: 0 = the wish obj+0x7A8 to it (EXE; BossObj.
-- steer_yaw turns him), else one such turn.
-- Frame trigger 7 [a, b] starts his script's trigger 17 with (his handle, a, b) (EXE case 7 -> EXE key 0x11): o.on_callback(a, b), last
-- as the effects do, in their order. Axel's storm: it slows its own last part
BossObj.FT_CALLBACK = 7 -- EXE
BossObj.FT_AIM = 15 -- EXE
-- Frame triggers 23 and 24 [n] (EXE cases 0x17, 0x18 -> EXE): he fades out / in over n frames, n up to 2 = at once. DATA: only the Samurai has them (its warp)
BossObj.FT_OUT, BossObj.FT_IN = 23, 24 -- EXE
-- Range 20 [cmd, x] (EXE case 0x14): the menu offers cmd to the player meanwhile, and in a capture motion the command goes to the one who holds him:
-- o.offer_in = { cmd, x } while it is on, else nil (core/bossrun.lua offers it)
-- Is collision group g on (his reaction rows' groups)? EXE: the script's word first (o.shut: core/bdxcall/obj.lua 1,53 / 1,54;
-- a motion change leaves it; false = opened by it, 1,52), then the motion's range 4 (on), its range 5 (off: EXE case 5 -> EXE; DATA: only the Large
-- Body's 202 and 205, whose belly guard goes down), then his collision table's own word (o.groups0, bit g & 31)
function BossObj.group_on(o, g)
	local by = o.shut[g]
	if by ~= nil then return not by end
	by = o.motion.groups[g]
	if by ~= nil then return by end
	return band(o.groups0, lshift(1, g)) ~= 0
end

function BossObj.motion_ranges(o)
	local m = o.motion
	local range, groups, on = 0, m.groups, m.on
	for k in pairs(groups) do groups[k] = nil end
	for k in pairs(on) do on[k] = nil end
	local b1 = band(o.btl_bits or 0, 2) ~= 0
	if b1 then o.d14, o.d18 = 0, 0 end
	o.offer_in = nil
	if m.slot >= 0 and not m.none then
		local f = m.blend > 0 and m.t0_gfr or m.t
		for _, r in ipairs(m.rg or {}) do
			local ty, a, e = r[1], r[2], r[3]
			local v = r[4] and r[4][1]
			if f >= a and (e < 0 or f < e) then
				on[ty] = true
				if ty >= 16 and ty <= 19 then range = bor(range, lshift(1, ty - 16))
				elseif ty == 4 and v then groups[v] = true
				elseif ty == 5 and v then groups[v] = groups[v] or false
				elseif ty == 20 then o.offer_in = r[4]
				elseif ty == 22 then
					local dx, dz = to_target(o)
					if dx then BossObj.turn_dir(o, dx, dz, math.rad(v or 0)) end
				elseif ty == 36 and b1 and v then o.d14 = bor(o.d14, lshift(1, v % 32))
				elseif ty == 37 and b1 and v then o.d18 = bor(o.d18, lshift(1, v % 32)) end
			end
		end
	end
	m.range, m.no_control = range, on[9] or false
	o.float, o.float3 = on[3] or on[24] or on[30] or false, on[3] or false
end

-- frame trigger 15 [v deg] (header)
local function aim_at(o, v)
	local dx, dz = to_target(o)
	if dx and (v or 0) > 0 then BossObj.turn_dir(o, dx, dz, math.rad(v))
	elseif dx then o.wish_dir = math.atan2(dx, dz) end
end

-- the frame triggers with a < F <= b (b nil: exactly a)
function fire(o, a, b)
	local m = o.motion
	for _, r in ipairs(m.ft or {}) do
		local ty, F, v = r[1], r[2], r[3] and r[3][1]
		if b and F > a and F <= b or not b and F == a then
			if ty == 0 then BossObj.take_off(o)
			elseif ty == 3 then BossObj.jump3(o)
			elseif ty >= 9 and ty <= 12 then m.trigger = bor(m.trigger, lshift(1, ty - 9))
			elseif ty == BossObj.FT_REVENGE then m.revenge = true
			elseif ty == 25 then o.new_group = true -- a new hit group (EXE case 0x19 -> EXE; core/bossrun.lua)
			elseif ty == BossObj.FT_AIM then
				aim_at(o, v)
			elseif ty == BossObj.FT_FX then
				o.fx_due = o.fx_due or {}
				o.fx_due[#o.fx_due + 1] = v
			elseif ty == BossObj.FT_OUT or ty == BossObj.FT_IN then
				BossObj.fade(o, ty == BossObj.FT_IN and 1 or 0, (v or 0) > 2 and v or 1)
			elseif ty == BossObj.FT_CALLBACK and o.on_callback then
				o.fx_due = o.fx_due or {}
				o.fx_due[#o.fx_due + 1] = { v or 0, r[3] and r[3][2] or 0 }
			end
		end
	end
end
function fire_fx(o)
	local list = o.fx_due
	o.fx_due = nil
	for _, id in ipairs(list or {}) do
		if type(id) == "table" then o.on_callback(id[1], id[2])
		elseif not o.anmatr_off[id] then
			local h = BossFx.start(o, id, "motion")
			if o.on_anmatr then o.on_anmatr(id, h) end
		end
	end
end
-- one frame of the motion: its tick, then its ranges, then what the frame's effects tell the script
local function motion_frame(o, dt)
	if o.motion.fresh then -- EXE: started since the last frame's update: only its bits are cleared
		o.motion.fresh, o.motion.trigger, o.motion.revenge = false, 0, false
		return
	end
	motion_tick(o, dt)
	BossObj.motion_ranges(o)
	local due, m = o.hurt_due, o.motion
	if due then
		if not BossObj.hurt_slot(m.slot) or m.revenge then o.hurt_due = nil
		elseif (o.clock or 0) >= due.at then m.revenge, o.hurt_due = true, nil end
	end
	fire_fx(o)
end

-- The trigger types this runtime runs, all others are ignored (anim audit 2026-12-21, D-BOSS-33: an ignored type was
-- silent, so his turns, leaps and landings were missing unseen). Ranges (EXE): 3 / 24 / 30 floats, 4 / 5 groups on / off,
-- 10 / 33 attack windows (core/bossrun.lua), 13 the attach's end, 16..19 script bits, 22 the turn, 26 the command gate, 27 cannot be hit
-- (captured fighters: core/bossrun.lua), 9 no control, 20 a command inside a hold (o.offer_in), 21 the act stands still (where o.waits), 36 / 37 patterns.
-- Frame triggers (EXE): 0 the take-off, 15 the aim, 1 effects, 8 sounds, 13 / 14 voices and 2 the footsteps of a held Sora (each client: core/bosssnd.lua), 9..12 script bits,
-- 0x1C the karma check; 26 / 27 a part of him fades (each client: core/bossfade.lua); 7 his script's trigger 17, 23 / 24 fades, 25 a new hit group (core/bossrun.lua). Range 29 (stays on its floor: the edge) and trigger 3 (the jump in three
-- motions): only enemies have them (DATA).
BossObj.RUNS = {
	range = { [3] = true, [4] = true, [5] = true, [9] = true, [10] = true, [13] = true, [16] = true, [17] = true, [18] = true, [19] = true, [20] = true, [21] = true, [24] = true,
		[22] = true, [26] = true, [27] = true, [29] = true, [30] = true, [31] = true, [33] = true, [36] = true, [37] = true, [44] = true }, -- (31, 44: BossObj.body_bits)
	trigger = { [0] = true, [1] = true, [2] = true, [3] = true, [7] = true, [8] = true, [9] = true, [10] = true, [11] = true, [12] = true, [13] = true, [14] = true, [15] = true, [23] = true, [24] = true, [25] = true, [26] = true, [27] = true,
		[0x1C] = true },
	-- the script's own (its trigger table, the engine starts them; core/bossrun.lua KEY_*): 0 init, 1 main
	script = { [0] = true, [1] = true, [6] = true, [11] = true, [13] = true, [14] = true, [15] = true, [16] = true, [17] = true, [0x13] = true },
}
-- BossObj.gaps(def) -> { { kind = "range" | "trigger", type, n = motions with it, first = "slot" | "set:slot" }, .. } the
-- types in the def's motions, hooked sets and captures that are not in BossObj.RUNS (ranges first, by type)
-- BossObj.script_gaps(triggers) -> { key, .. }   the triggers of his script that nobody here starts, in order
function BossObj.script_gaps(triggers)
	local out = {}
	for k in pairs(triggers or {}) do if not BossObj.RUNS.script[k] then out[#out + 1] = k end end
	table.sort(out)
	return out
end
function BossObj.gaps(def)
	local rows, out = {}, {}
	local function add(set, t)
		for slot, r in pairs(t or {}) do
			if not r.same then rows[#rows + 1] = { set = set, slot = slot, rg = r.rg, ft = r.ft } end
		end
	end
	add(0, def.motions); add(1000, def.captures)
	for k, t in pairs(def.motion_sets or {}) do add(k, t) end
	table.sort(rows, function(a, b) if a.set ~= b.set then return a.set < b.set end return a.slot < b.slot end)
	for _, kind in ipairs({ "range", "trigger" }) do
		local by, list = {}, {}
		for _, r in ipairs(rows) do
			local seen = {}
			for _, e in ipairs((kind == "range" and r.rg or kind == "trigger" and r.ft) or {}) do
				local ty = e[1]
				if not BossObj.RUNS[kind][ty] and not seen[ty] then
					seen[ty] = true
					local g = by[ty]
					if not g then
						g = { kind = kind, type = ty, n = 0, first = (r.set > 0 and r.set < 1000 and r.set .. ":" or "") .. r.slot }
						by[ty] = g; list[#list + 1] = g
					end
					g.n = g.n + 1
				end
			end
		end
		table.sort(list, function(a, b) return a.type < b.type end)
		for _, g in ipairs(list) do out[#out + 1] = g end
	end
	return out
end

-- Capture (plan 3 Task 5): another object (a fighter) plays a motion of THIS boss's motion file. Roxas' file carries
-- Sora's halves of his reaction commands (DATA B_EX390.mset entries 252..256 AR10 / AR11 / AR12 / AR22 / AR20, gen
-- `captures`). KH2: the capture flag is motion bit 14 (obj_motion_is_capture, EXE) and the id at obj+0x184
-- (obj_motion_capture_id, EXE). The capture call's own function (trap 1,29) was not traced: ours = the fighter's
-- object (a proxy, core/bossrun.lua) plays that motion on the boss clock with its ranges and triggers; the capture is
-- over the frame its motion ends or another starts (GUESS); the id stays. The fighter's own GMod animation is not
-- changed (Sora drawing AR motions is not built: plan 3 Task 5 report).
--   BossObj.capture(o, slot, blend, id) -> id | 0 (no such capture motion: 0, nothing changes)
--   BossObj.capture_tick(o)   one frame of a captured object (motion, bits, end)
--       o.hooked() (def.hook_holds, Xigbar's): while a thread of his script runs on him (obj_hook) he stays in the ended motion, at its last frame. The end of a motion does not take the bit
--       (EXE sets bit 1 alone; the next motion's start does: EXE), and Xigbar's thread starts that one itself (DATA B_EX140_LV99.bdx L6007, L7424). That Sora does not
--       go on by himself meanwhile: GUESS (without it the chain Break + 2 Warp Snipes, FOOTAGE four times, could not be)
--       o.linger (an ordinary enemy's, core/bossrun.lua): a capture that ends with no motion pushed after it is still that one, with its id, for one frame more: KH2's object
--       has it until another motion starts (obj+0x184, EXE), and the Soldier's script starts Cyclone's second half by that. The bosses' scripts always push one
--       o.carries (core/bossrun.lua carried: he has a weapon of the boss's fight in his hand, which hangs on him wherever the root takes him): his next motion begins there too, in the air as well
--       o.leap (with o.linger; def.leaps: Xaldin's Jump): his capture motions rise and fall, and every bit of that goes through the mover too, in the air (root_walk); obj_set_movement
--       takes him over there in one frame, a cut; and an ended capture stays until his script starts the next one, LEAP_WAIT frames at most
--       o.hangs (def.hangs: Xigbar's Warp Snipe): his script puts him in the air (obj_set_pos_trans, DATA B_EX140_LV99.bdx L4562, L7654), and there he stays while his motion has range 3: KH2
--       lets nobody with it fall or land (EXE; DATA his captures 253 to 256 have it from the first frame to the end). BossObj.hanging(o); o.hung = { x, y, z, yaw }:
--       where the last such frame had him, with the root of his motion; from there he falls when he is free (core/bossrun.lua left). Without range 3 a held one is put onto the floor, as ever
function BossObj.hanging(o) return o.hangs and o.capture and o.pinned and o.float3 and true or false end
BossObj.LEAP_WAIT = 30 -- GFR (ours: Xaldin's script waits 12 between two halves of Jump, DATA B_EX130.bdx L2988; a script that has died keeps nobody)
local function settle(o) -- the root's way so far becomes his place
	local m, sn, cs, f = o.motion, math.sin(o.dir or 0), math.cos(o.dir or 0), o.root_n == o.capture_n and o.root_off or nil
	local l, u, a = root_at(m.root, m.blend > 0 and m.t0_gfr or m.t)
	o.pos.x, o.pos.z = o.pos.x + a * sn - l * cs + (f and f.x or 0), o.pos.z + a * cs + l * sn + (f and f.z or 0)
	if f then o.pos.y = o.pos.y + f.y end
	if o.leap then o.pos.y = o.pos.y - u end
	if o.carries then
		o.pos.y = math.min(0, o.pos.y - u)
		if o.pos.y < 0 then o.aloft, o.flew = true, true end
	end
	o.pinned = true
end
function BossObj.capture(o, slot, blend, id)
	if not o.motions[slot] then return 0 end
	local first = not o.capture
	if first then o.aloft, o.flew, o.drop, o.movement, o.act_tmr, o.act_v, o.hung = nil, nil, nil, nil, 0, { 0, 0, 0 }, nil end -- (a hold of its own: held_move)
	-- a hold's next motion begins where the root of this one has taken him (KH2: the root moves the object itself, EXE): Large Body's 480 in the middle of Kickback, 254
	if not first and (o.linger or o.carries) and o.motion.root and o.carried ~= o.capture_n then settle(o) end
	BossObj.motion_start(o, slot, blend or 0, 0)
	o.motion.fresh = true -- his motion's own frame of this tick is over already (KH2: each object ticks once a frame)
	o.capture, o.capture_id, o.capture_slot, o.left_by = true, id, slot, nil
	o.capture_n, o.over = (o.capture_n or 0) + 1, nil
	if first then -- a range 22 at its first frame likewise, before the triggers and also through a blend (EXE). DATA: Bat Cry, 252, 0 to 8 {360};
		-- Large Body's Full Swing pressed by itself, 255, 0 to 12 {15}; the Soldier's Cyclone, 252, all through {30}
		for _, r in ipairs(o.motion.rg or {}) do
			local dx, dz = nil, nil
			if r[1] == 22 and r[2] == 0 then dx, dz = to_target(o) end
			if dx then BossObj.turn_dir(o, dx, dz, math.rad(r[4] and r[4][1] or 0)) end
		end
	end
	if first and o.motion.blend <= 0 then -- whom he turns to is known only now (p.aim, core/bossrun.lua): a frame trigger 15 at frame 0. DATA: Large Body's Guard, 252, {360}
		for _, r in ipairs(o.motion.ft or {}) do if r[1] == BossObj.FT_AIM and r[2] == 0 then aim_at(o, r[3] and r[3][1]) end end
	end
	o.fall_slot, o.land_slot = nil, nil -- (core/bdxcall/seph.lua)
	return id
end

function BossObj.capture_tick(o)
	local m = o.motion
	if not o.capture then
		o.offer_in = nil
		if m.ended then m.ended = false end
		return
	end
	local on = not m.none and m.slot == o.capture_slot
	if o.leap and o.over and o.over < BossObj.LEAP_WAIT then o.over = o.over + 1; return end
	if o.linger and o.over then -- (the script had its frame with the ended one, and started none)
		o.capture, o.over, m.ended, o.offer_in = false, nil, false, nil
		local r = o.motions[o.capture_slot].root
		if r then o.left_by = { root_at(r, #r.z) } end
		return
	end
	motion_frame(o, 1)
	if m.ended and not m.none and m.slot == o.capture_slot and o.hooked and o.hooked() then return end
	if m.none or m.slot ~= o.capture_slot or m.ended then
		if o.linger and on and m.slot == o.capture_slot then o.over = 1; return end
		o.capture, o.offer_in = false, nil
		local r = on and m.ended and o.motions[o.capture_slot].root -- (cut short: no end place; at its end the pushed motion is on already: Axel's all push 4)
		if r then o.left_by = { root_at(r, #r.z) } end
	end
end
-- where the capture motion that has just ended leaves him: KH2 moves the object itself with the root (EXE), ours had him stand still
-- meanwhile -> x, y, z (from his place and facing), yaw[, high: the way there was walked (root_walk), and he is so high over its floor] | nil: no root, or none has ended
function BossObj.left_at(o)
	local l = o.left_by
	if not l then return nil end
	local sn, cs = math.sin(o.dir or 0), math.cos(o.dir or 0)
	local f = o.root_n ~= nil and o.root_n == o.capture_n and o.root_off or nil
	local x, y, z = o.pos.x + l[3] * sn - l[1] * cs, o.pos.y - l[2], o.pos.z + l[3] * cs + l[1] * sn
	if f then x, y, z = x + f.x, y + f.y, z + f.z end
	return x, y, z, (o.dir or 0) - l[4], f and l[2] or nil
end

-- An enemy's hold (o.linger): the way of the capture motion's root in this frame through the mover too, on the flat (KH2: the root moves the object itself, EXE ->
-- EXE). What the world makes of it stands in o.root_off = { x, y, z }, which goes with the root everywhere (core/bossrun.lua rooted, holds; BossObj.left_at): what a wall
-- keeps from him, the height of the floor there, and that a turn on the way turns him where he is then, not round the place he started from. His place stays what it was
function BossObj.root_walk(o, step)
	local m = o.motions[o.capture_slot]
	local r = o.capture and m and m.root
	if not r then return end
	local p, dir = o.pos, o.dir or 0
	if o.root_n ~= o.capture_n then o.root_n, o.root_k, o.root_dir, o.root_off = o.capture_n, 0, dir, { x = 0, y = 0, z = 0 } end
	local f, sn, cs = o.root_off, math.sin(dir), math.cos(dir)
	local x0, y0, z0 = root_at(r, o.root_k)
	if not o.leap then y0 = 0 end
	if dir ~= o.root_dir then
		local s0, c0 = math.sin(o.root_dir), math.cos(o.root_dir)
		f.x, f.z = f.x + z0 * (s0 - sn) - x0 * (c0 - cs), f.z + z0 * (c0 - cs) + x0 * (s0 - sn)
		o.root_dir = dir
	end
	o.root_k = o.motion.t
	local x1, y1, z1 = root_at(r, o.root_k)
	if not o.leap then y1 = 0 end
	if not step or x0 == x1 and z0 == z1 and y0 == y1 then return end
	local bx, by, bz = p.x + f.x, p.y + f.y, p.z + f.z
	local tx, tz = bx + z1 * sn - x1 * cs, bz + z1 * cs + x1 * sn
	local x, y, z = step(bx + z0 * sn - x0 * cs, by - y0, bz + z0 * cs + x0 * sn, tx, by - y1, tz, o.leap)
	f.x, f.y, f.z = f.x + x - tx, f.y + y - by + y1, f.z + z - tz
end

-- One KH2 frame of a held object after its motion: what the script asked of it (obj_wish_dir, obj_move_request), as KH2's update does for every
-- object, the player's too: the yaw goes toward the wish by at most its own rate x frametime (EXE), then unit x speed x
-- frametime through the mover's collision (EXE: a wall stops it), once (obj+0xA58 is cleared there).
-- px, pz (cm): what the boss's body pushes him by, in the same sum (core/bossrun.lua). step(tx, ty, tz, air) -> x, y, z: where that way ends. The capture motion's own root is not in it (core/bossrun.lua body_at)
-- In an ordinary enemy's hold (o.linger) also his action's own step: what obj_set_movement asks for, action 0 (ground_step, every 2 GFR; Rising Sun's dives, DATA M_EX760.bdx). While a
-- float holds him (range 3, 24, 30) and the way goes up he leaves the floor: o.aloft, step's air: his way is free, not over the floor (EXE: obj+0x18C & 0x1000020), until no
-- float holds him any more: then he falls (action 1: EXE, from rest) and is down where the step ends higher than asked. o.flew: he has been up in this hold
-- .. and in a boss's hold after obj_hover (o.hover = { k, vy }; action 6, EXE): the velocity, height too, goes toward what obj_set_movement asks for, k of the last kept, every
-- 2 GFR (its step is the fly's: EXE). Saix's claymore: whoever has taken it walks by his stick
-- .. and turns to where that way goes (D-BOSS-550; EXE: the wish obj+0x7A8 = the way asked for, before EXE turns him, if EXE lets him: his motion has range 47,
-- or not range 41, as action 6 has flag 0x100). DATA B_EX220_LV99.mset: 252 has 41 and 47. No way asked for: the last wish stays. Not modelled: a motion that turns him by range 22 or 28
local function hover_step(o)
	local h, m = o.hover, o.movement
	local v = BossObj.steer(o, h.k, h.k, false)
	h.vy = h.vy * h.k + (m and m.speed > 0 and m.y * m.speed * (1 - h.k) or 0)
	return { v[1], h.vy, v[2] }
end
function BossObj.held_move(o, gfr, px, pz, step)
	local way = o.hover and not o.linger and o.movement
	if way and way.speed > 0 and (way.x ~= 0 or way.z ~= 0) and (BossObj.range_on(o.motion, 47) or not BossObj.range_on(o.motion, 41)) then
		o.wish_dir = math.atan2(way.x, way.z)
	end
	BossObj.steer_yaw(o, gfr)
	local r, p = o.move_req, o.pos
	o.move_req = nil
	local k = r and r.speed * gfr or 0
	local ax, ay, az = 0, 0, 0
	if o.linger then
		o.act_tmr = o.movement and o.movement.speed > BossObj.STEP_EVERY_FRAME and -2 or o.act_tmr - gfr
		while o.act_tmr < 0 do o.act_v, o.act_tmr = BossObj.ground_step(o), o.act_tmr + 2 end
		ax, ay, az = o.act_v[1] * gfr, o.act_v[2] * gfr, o.act_v[3] * gfr
		o.movement = nil
	elseif o.hover then
		o.act_tmr = o.act_tmr - gfr
		while o.act_tmr < 0 do o.act_v, o.act_tmr = hover_step(o), o.act_tmr + 2 end
		ax, ay, az = o.act_v[1] * gfr, o.act_v[2] * gfr, o.act_v[3] * gfr
		o.movement = nil
	end
	if k == 0 and px == 0 and pz == 0 and ax == 0 and ay == 0 and az == 0 and not o.aloft then return end
	r = r or o.pos
	local dy = r.y * k + ay
	if o.linger and o.float and (dy < 0 or o.leap) then o.aloft, o.flew = true, true end
	if o.aloft then
		o.drop = not o.float and (o.drop or 0) + gfr or nil
		if o.drop then dy = dy + math.min(BossObj.FALL_G * (o.drop - gfr / 2), BossObj.FALL_MAX) * gfr end
	end
	local ty = p.y + dy
	p.x, p.y, p.z = step(p.x + r.x * k + px + ax, ty, p.z + r.z * k + pz + az, o.aloft or BossObj.hanging(o))
	if o.drop and dy > 0 and p.y < ty - 1e-3 then o.aloft, o.drop = nil, nil end
	if not o.leap then o.walked = o.capture_n end
end

-- Acts
local function sync_call(o, entry, tag, args)
	local vm = o.vm
	local th = BdxVM.spawn(vm, entry, args or { o.script_obj }, tag)
	if not th then return end -- over the VM's context cap (it logged)
	BdxVM.own(vm, th)
	th.sync = true -- run to its end at once: the step budget does not cut it (core/bdxvm.lua)
	local r = BdxVM.resume(vm, th, BossObj.STEPS)
	if r ~= "done" then vm.log("BDX act callback " .. tag .. " did not end in one run (" .. r .. ")") end
	BdxVM.release(vm, th)
end
-- His face (Data Axel plan Task 18, D-BOSS-150): the picture scripts his script starts (event "face", id, on). One whose act ends without its stop (a hit
-- cuts his line at the start off) is stopped with that act: o.faces = { [id] = the thread of the act that started it }
function BossObj.face(o, id, on)
	o.faces = o.faces or {}
	o.faces[id] = on and o.act_th or nil
	BossObj.event(o, { "face", id, on })
end
BossObj.call = sync_call -- (core/bosskin.lua: an act row's answer to a call)
local function end_faces(o, th)
	for id, by in pairs(o.faces or {}) do
		if by == th then BossObj.face(o, id, false) end
	end
end

local function end_act(o) -- EXE
	local row, th = o.act_row, o.act_th
	if not th then return end
	-- boss fix wave B6: let go of the act first, so an on_end that starts another act (re-entry) does not end this one
	-- again (GUESS: KH2's own order inside EXE not read to the end)
	o.act_th, o.act_row, o.act = nil, nil, nil
	if row.on_end ~= 0 then sync_call(o, row.on_end, "act_end " .. row.name) end
	end_faces(o, th)
	BdxVM.kill(o.vm, th)
end
BossObj.end_act = end_act -- (core/bosskin.lua: the object goes)
function BossObj.act_leave(o, name) -- what his script does at the end of that act, without the act (core/xigbar_snipe.lua)
	local row = o.acts and o.acts[name]
	if row and row.on_end ~= 0 then sync_call(o, row.on_end, "act_end " .. row.name) end
end
local function begin(o, row) -- EXE
	end_act(o)
	local th = BdxVM.spawn(o.vm, row.entry, { o.script_obj }, "act " .. row.name)
	if not th then return end -- over the VM's context cap (it logged): no act
	BdxVM.own(o.vm, th)
	o.act_th, o.act_row, o.act = th, row, row.name
	o.act_prio = row.prio
	o.act_lock = band(row.flags, 2) ~= 0
	o.act_wait = band(row.flags, 1) == 0
	o.act_new = true
	log(o, "ACT start " .. row.name)
	if row.on_start ~= 0 then sync_call(o, row.on_start, "act_begin " .. row.name) end
end

-- start by name now (ends the current act, empties the queue); refused while a locked act runs
function BossObj.act_start(o, name)
	if o.act_lock then return false end
	if o.closed then end_act(o); o.act_prio = 0; return true end -- (the fight is lost: BossRun.leave)
	local row = o.acts[name]
	if not row then log(o, "BDX act not in table " .. tostring(name)); return false end
	end_act(o)
	o.act_queue = {}
	o.act_prio = 0
	begin(o, row)
	return true
end
-- the engine's own act start (EXE, as EXE starts "dead" at HP 0): only the act machine's paused bit
-- (+0x12C bit 0, ours has none) stops it, not a locked act; false when the table has no such act (EXE)
function BossObj.act_engine(o, name)
	local row = o.acts and o.acts[name]
	if not row then return false end
	end_act(o)
	o.act_queue = {}
	o.act_prio = 0
	begin(o, row)
	return o.act_row == row
end
function BossObj.act_push(o, name)
	if o.closed then return true end
	if o.act_lock then return false end
	local row = o.acts[name]
	if not row or #o.act_queue >= QUEUE then return false end
	o.act_queue[#o.act_queue + 1] = row
	return true
end
-- the next queued act, only when none runs (priority 0) (EXE)
local function pull(o)
	if #o.act_queue == 0 or o.act_prio ~= 0 then return false end
	begin(o, table.remove(o.act_queue, 1))
	return true
end
-- the act and its queue end, not while a locked one runs (EXE)
function BossObj.act_clear(o)
	if o.act_lock then return end
	end_act(o)
	o.act_queue, o.act_prio = {}, 0
end
function BossObj.act_exec(o) return #o.act_queue > 0 or o.act_row ~= nil end

-- The act interrupt (EXE): true while the object plays a hurt motion (slots 10..39, EXE) or a
-- reflect motion (140..150, EXE) and its battle bits (obj+0x6C8) have bit 1, or plays motion 50 and they have
-- bit 3. KH2 also needs the act machine's own paused bit clear (+0x12C bit 0: ours has none) and obj+0x158 set (a
-- pointer the hurt / reflect tests check first; who sets it was not traced: ours = a motion is playing).
-- o.btl_bits = def.btl_bits or 0 (bit 1 is set by EXE, bit 3 by EXE, each from an object-class setup; bit
-- 4 for every battle enemy by EXE). Plan 4 Task 1: Roxas has bit 1 (gen btl_bits 2: EXE is called by his
-- battle-object constructor EXE); an old gen / the test boss 0 = no interrupt.
BossObj.INTERRUPT_PRIO = 300 -- EXE
function BossObj.interrupts(o)
	local bits = o.btl_bits or 0
	local s = o.motion and o.motion.slot or -1
	if s < 0 then return false end
	if band(bits, 2) ~= 0 and ((s >= 10 and s < 40) or (s >= 140 and s < 151)) then return true end
	if band(bits, 8) ~= 0 then return s == 50 end
	return false
end

-- A hit on the object (EXE, from the battle object's hit handler EXE, before the damage trigger):
-- the current act's damage callback (the act row's 16-bit at +0x10 = act_table_add argument 8) runs at once with
-- (the script's object record, the hit's damage record), unless the act still waits (+0x12C bit 2 = our act_wait).
-- Roxas' rows all have 0 there (B_EX390 dry run).
function BossObj.on_hit(o, rec)
	local row = o.act_row
	if not (row and o.act_th and o.vm) or o.act_wait then return end
	local cb = row.args and row.args[3] and band(row.args[3], 0xFFFF) or 0
	if cb ~= 0 then sync_call(o, cb, "act_hit " .. row.name, { o.script_obj, rec }) end
end

-- His attack `mine` and the attack `other` met (EXE: at every such meeting, whatever RefactSelf says, before the stagger): the current act's callback for
-- it (EXE; act row +0x18 = act_table_add argument 12) at once with (the script's object record, mine, other), unless the act still waits; then his script's trigger 0x13
-- with (mine, other): o.on_reflect (core/bossrun.lua). -> did anybody hear it. DATA: the Large Body's slide and jump have the callback (it asks whether `other` is row 122, Sora's
-- held guard); none of the scripts we know has the trigger
local function on_met(o, by)
	local row, heard = o.act_row, false
	if row and o.act_th and o.vm and not o.act_wait then
		local cb = row.args and row.args[6] and band(row.args[6], 0xFFFF) or 0
		if cb ~= 0 then
			sync_call(o, cb, "act_met " .. row.name, { o.script_obj, by.mine or 0, by.other or 0 })
			heard = true
		end
	end
	if o.on_reflect then o.on_reflect(by.mine or 0, by.other or 0); heard = true end
	return heard
end

-- would the act that runs hear of it?
function BossObj.hears_met(o)
	local row = o.act_row
	return row ~= nil and o.act_th ~= nil and row.args ~= nil and row.args[6] ~= nil and band(row.args[6], 0xFFFF) ~= 0
end

-- His attack hit somebody: act_table_add's argument 9 (act row +0x12) looks made for it, but KH2 never runs it. PC exe: the function that starts a row's callback (EXE) is
-- called from EXE (rows +0xC, +0xE only: all four callers pass 1 or 2), EXE (+0x10) and EXE (+0x18), and nothing else in the act machine reads +0x12. So the
-- Large Body's own motion for a hit (206) is not seen there either. -> false (D-MOB-228)
function BossObj.struck() return false end

-- Another enemy calls the act `name` (EXE): KH2 does not start it, it runs that row's callback for calls (+0x14 = act_table_add argument 10)
-- at once with (the script's object record, the caller's); the callback starts the act or not. No such row or no callback: nothing. The caller's record is
-- 0 here (it lives in another VM; Dusk's and Neoshadow's callbacks drop it)
function BossObj.on_call(o, name)
	local row = o.acts and o.acts[name]
	local cb = row and o.vm and row.args and row.args[5] and band(row.args[5], 0xFFFF) or 0
	if cb ~= 0 then sync_call(o, cb, "act_call " .. name, { o.script_obj, 0 }) end
end

-- the current act's callback (EXE) with the script's object record, unless the act still waits: i = 1 the
-- take-off (act row +0xC = act_table_add argument 6), 2 the landing (+0xE = argument 7)
local function act_cb(o, i, tag)
	local row = o.act_row
	if not (row and o.act_th and o.vm) or o.act_wait then return end
	local cb = row.args and row.args[i] and band(row.args[i], 0xFFFF) or 0
	if cb ~= 0 then sync_call(o, cb, tag .. row.name) end
end

-- ------------------------------------------------------------------ hit reactions (plan 4 Task 1)
-- The reaction kind's group (EXE): 1, 12 -> 1; 3, 6, 8, 10, 13, 16, 18 -> 3 (a flinch); 4, 7, 9, 11, 15, 17
-- -> 4 (a blow); others kept
BossObj.REACT_GROUP = { [1] = 1, [12] = 1, [3] = 3, [6] = 3, [8] = 3, [10] = 3, [13] = 3, [16] = 3, [18] = 3,
	[4] = 4, [7] = 4, [9] = 4, [11] = 4, [15] = 4, [17] = 4 }
BossObj.FLINCH = { 10, 11, 12, 13 } -- EXE table EXE (front, front odd, back, back odd)
BossObj.FLINCH_AIR = { 14, 15 } -- EXE (front, behind)
BossObj.BLOW = { 16, 18 } -- EXE case 4 (front, behind)
BossObj.AIR_NEXT = 4 -- EXE case 3 in the air: EXE(..., 4) pushes motion 4
BossObj.KNOCK_K = 0.1 -- EXE: obj+0xD30 = strength x EXE (0.1, exe data)
BossObj.KNOCK_DECAY = 0.9 -- EXE: obj+0xD30 x EXE (0.9) ^ frametime each frame
BossObj.KNOCK_MIN = 1.0 -- EXE: below EXE (1.0) it stops

function BossObj.hurt_slot(s) return s ~= nil and s >= 10 and s < 40 end -- EXE
-- does o play a hurt motion now? o.hurting() answers for a fighter whose motions have no KH2 number here (core/bossrun.lua)
function BossObj.hurt_now(o) return o.hurting and o.hurting() or BossObj.hurt_slot(o.motion.slot) end

-- The reaction-pattern rewrite (EXE, from the hit handler EXE): for each patn row in file order whose
-- bit is in (obj+0xD14 | obj+0xD10) & ~obj+0xD18, the kind becomes row[hit kind + 1] unless 255 (the row reads the hit's
-- own kind +0x27, so the last matching row wins). Special rows: bit 2 also needs the attacker's obj+0x6C8 bit 14: one of
-- the two friends, set in their class alone (EXE), so never a player: skipped (DATA M_EX910.bdx turns it on for good: a friend's light hit or Magnet does not move the Samurai, Sora's does); bit 7 only on the ground, bit 8 only in the air (GUESS-light: their other flags, the
-- object's +0x18C bit 6 and its state word bit 1, taken as clear). Roxas uses bits 1 and 3 (DATA his range 36, his script).
function BossObj.patn_rewrite(o, kind)
	local p = o.patn
	if not p then return kind end
	local bits = bor(band(bor(o.d14 or 0, o.patterns or 0), bnot(o.d18 or 0)), o.steady and 2 or 0) -- (steady: ours, pattern 1 for a while: core/boss_larxene.lua)
	if bits == 0 then return kind end
	local out = kind
	for _, b in ipairs(o.patn_order or {}) do
		if band(bits, lshift(1, b % 32)) ~= 0 and p[b] then
			local ok = true
			if b == 2 then ok = false elseif b == 7 then ok = not BossObj.in_air(o) elseif b == 8 then ok = BossObj.in_air(o) end
			local v = ok and p[b][kind + 1]
			if v then out = v end
		end
	end
	return out
end

-- does the object have this slot (EXE: the hooked set, then the base)
local function has_slot(o, slot) return motion_row(o, slot) ~= nil end
local function face(o, x, z) if x ~= 0 or z ~= 0 then BossObj.set_dir(o, x, 0, z) end end -- EXE

-- the knock-back (EXE, strength EXE): dir = the hit's direction (reversed for a negative strength),
-- speed obj+0xD30 = (strength + sheet +0x1C8) x 0.1 cm per GFR; it moves him each frame (EXE,
-- battle bit 1 only, BossObj.tick). Strength = the hitting atkp row's KnockbackStrength1 (+0xC) unless 0x7FFF, then or
-- without a row the system's HitBackSmall (EXE: sstm +0x34, DATA 200; Hurt.flinch_power). GUESS-light: sheet +0x1C8 = 0 (our sheet does not fill it); the gate
-- EXE taken as "not flag 0 / flag 7" (its obj+0x9B8 bit 0 / obj+0x6C8 bit 27 not traced)
local function pushable(o) return not (BossObj.check_flag(o, 0) or BossObj.check_flag(o, 7)) end
local function knock(o, rec)
	if not pushable(o) then return end
	local s = Hurt.flinch_power(rec.ks1, rec.kind)
	local d = rec.dir or { 0, 0 }
	local x, z = d[1] or 0, d[2] or 0
	if s < 0 then s, x, z = -s, -x, -z end
	local l = math.sqrt(x * x + z * z)
	if l <= 0 then return end
	o.knock_dir = { x / l, 0, z / l }
	o.knock = s * BossObj.KNOCK_K
end

local hurt
-- BossObj.hurt(o, rec, from_front) -> slot | nil: the battle class's reaction to a hit (EXE, the class
-- method at +0xC8 the hit handler EXE calls after the damage trigger), by the group of the kind after the
-- patterns. rec = { kind (+0x26), raw (+0x27), arg (+0x24: the struck body row's argument), ks1, dir = {x, z} (the hit's
-- direction, boss space), by (the fighter) }; from_front = the hit comes at his face (dot(facing, dir) < 0; nil = from dir).
--   group 1: the knock-back only;  group 2: the flinch (EXE) only
--   group 3: on the ground the flinch + the knock-back; in the air (in_air) 14 / 15 facing the hit, then motion 4 (EXE), and
--     a hop of 50 cm along the hit at strength x sstm HitBackToJump (EXE: his action's jump, BossObj.jump)
--   group 4: 16 from the front (he faces the attacker) / 18 from behind (he faces along the hit) and the blow's flight
--     (BossObj.blow): the row's KnockbackStrength1 up / 2 out when the hit's own kind is a blow, both 0 = the system's
--     (EXE). Ours: 32767 = the system's too (KH2 takes the number as it is; no such blow row, DATA)
-- The flinch (EXE): table EXE [front 0 / behind 2, +1 unless +0x24 is 0 or 2..5]; a slot he lacks -> the
-- index ^ 1 (EXE); no turn; then idle pushed (EXE slot 0). GUESS-light: his object data's state bit 4
-- (EXE case 3) taken as clear. Ours: a def without its real motions (the test boss, motions_exact unset) plays
-- none. Ours (MP, D-BOSS-14): when ANOTHER fighter's hit restarts a hurt motion before its 0x1C frame, the first one's
-- check stays due (o.hurt_due), so three fighters cannot hold him in a flinch forever.
function BossObj.hurt(o, rec, from_front)
	o.late = true
	local slot = hurt(o, rec, from_front)
	o.late = nil
	return slot
end
function hurt(o, rec, from_front)
	local k = rec.kind or 0
	local g = BossObj.REACT_GROUP[k] or k
	-- plan 4 Task 7b fix round 1: attached (EXE) and the group (EXE) & ~2 != 0 -> EXE, the attach
	-- dropped, before the switch (all.c EXE); group 0 / 2 keep it. Ours ends o.attach (his place stays world)
	if o.attach and g ~= 0 and g ~= 2 then BossObj.detach(o) end
	if g == 0 or g > 4 then return nil end
	if not o.def.motions_exact then return nil end
	local d = rec.dir or { 0, 0 }
	local dx, dz = d[1] or 0, d[2] or 0
	if from_front == nil then from_front = (o.dirv[1] * dx + o.dirv[3] * dz) < 0 end
	local slot
	if g == 1 then knock(o, rec); return nil end
	if g == 4 then
		slot = from_front and BossObj.BLOW[1] or BossObj.BLOW[2]
		if from_front then face(o, -dx, -dz) else face(o, dx, dz) end
		BossObj.motion_start(o, slot, 0, 0)
		local own = BossObj.REACT_GROUP[rec.raw or k] == 4
		BossObj.blow(o, dx, dz, Hurt.blow_speeds(own and rec.ks1 or nil, own and rec.ks2 or nil))
	elseif g == 3 and BossObj.in_air(o) then
		local i = from_front and 1 or 2
		if not has_slot(o, BossObj.FLINCH_AIR[i]) then i = 3 - i end
		slot = BossObj.FLINCH_AIR[i]
		if from_front then face(o, -dx, -dz) else face(o, dx, dz) end
		BossObj.motion_start(o, slot, 0, 0)
		BossObj.motion_push(o, BossObj.AIR_NEXT, 0, 0)
		if pushable(o) then
			BossObj.jump(o, dx, Params.airFlinchUp.value, dz, Hurt.flinch_power(rec.ks1, rec.kind) * Params.hitBackToJump.value)
		end
	else
		local i = from_front and 0 or 2
		local a = rec.arg or 0
		if not (a == 0 or (a >= 2 and a <= 5)) then i = i + 1 end
		if not has_slot(o, BossObj.FLINCH[i + 1]) then i = bit.bxor(i, 1) end
		slot = BossObj.FLINCH[i + 1]
		if g == 3 and o.flying and o.flying.stop then BossObj.catch(o) end
		BossObj.motion_start(o, slot, 0, 0)
		BossObj.motion_push(o, 0, 0, 0)
		if g == 3 then knock(o, rec) end
	end
	local F
	for _, r in ipairs(o.motion.ft or {}) do if r[1] == BossObj.FT_REVENGE then F = r[2]; break end end
	local due = o.hurt_due
	if not (due and rec.by and due.by ~= rec.by and (o.clock or 0) < due.at) then
		o.hurt_due = F and { at = (o.clock or 0) + F, by = rec.by, blow = g == 4 or nil } or nil
	end
	log(o, ("BOSS hurt slot=%d kind=%d raw=%s by=%s"):format(slot, k, tostring(rec.raw), tostring(rec.by)))
	return slot
end

-- His own attack was stopped (EXE, his class method +0xD0; the caller core/bossrun.lua has done its tests: RefactSelf
-- not 2, once an attack). r = { slot = ReflectedMotion, push = ReflectHitBack, act = ReflectAction's name | nil }.
--   the motion (EXE) at once, then idle, and the push straight back along his own facing (below 0 = 50, 0 = none; x 0.1
--   cm per GFR, x 0.9 a frame: knock's rule); in the air motion 4 after it and a hop (EXE, as the air flinch's)
--   the act and its queue end (EXE), then the act `act` starts (EXE), both not while a locked act runs
--   (+0x12C bit 0). Below priority 300 that act waits while slots 140..150 or a hurt motion play (BossObj.interrupts)
-- -> false: a def without its real motions (the test boss, ours)
-- With r = { mine, other } (the two attacks' records) it is what comes before that: his act and his script hear of it (on_met)
BossObj.REFLECT_PUSH = 50 -- EXE: EXE
function BossObj.reflected(o, r)
	if not r.slot then return on_met(o, r) end
	if not o.def.motions_exact then return false end
	local air = BossObj.in_air(o)
	o.late = true
	BossObj.motion_start(o, r.slot, 0, 0)
	BossObj.motion_push(o, air and BossObj.AIR_NEXT or 0, 0, 0)
	o.late = nil
	local s = r.push or -1
	if s < 0 then s = BossObj.REFLECT_PUSH end
	local dx, dz = -o.dirv[1], -o.dirv[3]
	if s > 0 and pushable(o) then
		if air then BossObj.jump(o, dx, Params.airFlinchUp.value, dz, s * Params.hitBackToJump.value)
		else o.knock_dir, o.knock = { dx, 0, dz }, s * BossObj.KNOCK_K end
	end
	if not o.act_lock then
		end_act(o)
		o.act_queue, o.act_prio = {}, 0
		if r.act then BossObj.act_start(o, r.act) end
	end
	return true
end

-- In the air, KH2's two tests (anim fix). in_air (EXE): an air action, or range 3 / 30 now (obj+0x18C & 0x1000020)
-- or in the last frame (obj+0x120 bit 23, set by EXE). is_air (obj_is_air, EXE): that, or the fly action
-- (its flag bit 1), or range 24.
function BossObj.in_air(o)
	local on = o.motion.on
	return o.air or on[3] or on[30] or o.was_float or false
end
function BossObj.is_air(o) return BossObj.in_air(o) or (o.flying and true) or o.motion.on[24] or false end

-- one frame of the act machine (EXE). Below priority 300 (the act's, or the highest run this frame) the
-- interrupt (BossObj.interrupts) stops it for the frame. Range 21 (obj+0x18C bit 18, EXE case 0x15) stands it still
-- too, unless the act is locked: only where the kind's row says waits (core/mobworld.lua). DATA: Dusk's 5 and 157 have it as well, and with it his
-- fights change; he stays as he was until somebody decides that (D-MOB-229). Creeper 201, Armored Knight 5: new.
function BossObj.act_update(o)
	if not o.act_table or not o.vm then return end
	if o.waits and o.motion.on[21] and not o.act_lock then return end
	o.act_new = true
	local seen = 0
	for _ = 1, 64 do -- our guard against acts that start each other forever
		local started = pull(o)
		if not started and not o.act_new then return end
		o.act_new = false
		local th = o.act_th
		if th then
			if o.act_wait then
				-- EXE: in the air (EXE, unless attached) or no control (range 9) = not yet
				if (BossObj.in_air(o) and not o.attach) or o.motion.no_control then return end
				o.act_wait = false
			end
			local p = math.max(o.act_prio, seen)
			if p < BossObj.INTERRUPT_PRIO and BossObj.interrupts(o) then return end
			local r = BdxVM.resume(o.vm, th, BossObj.STEPS)
			seen = p
			if r == "limit" then o.vm.log("BDX act " .. tostring(o.act) .. " hit the step limit"); return end
			if r == "budget" then return end -- the tick's step budget is spent: the act goes on next tick
			if r == "done" and not o.act_new and o.act_th == th then end_act(o); o.act_prio = 0 end
		end
	end
	o.vm.log("BDX act loop guard")
end

-- The guards on his body (def.guards = { { bone, r[, h], group, kind } .. }, DATA his .mdlx collision rows of type 13; the Large Body's belly) that are up now: their group is on
-- (EXE makes an attack out of each such row in every frame) -> { { x, y, z, r[, h], group, atkp } .. }, boss space, KH cm; NO_GUARD, one empty list for all, else.
-- Where they are: the motion's own track, motions[slot].guard, three numbers a row and GFR (0-based: +x left, +y up, +z ahead), as its hurt balls'
local NO_GUARD = {}
function BossObj.guards(o)
	local rows = o.def.guards
	if not rows or not rows[1] or o.left then return NO_GUARD end
	o.guard_body = o.guard_body or BossBody.new(rows, "guard")
	local pose, out = BossBody.frame(o.guard_body, o), nil -- (always: a blend begins at the last pose)
	if not pose then return NO_GUARD end
	local p, a = o.pos, BossObj.facing(o)
	local s, c = math.sin(a), math.cos(a)
	for i, r in ipairs(rows) do
		if BossObj.group_on(o, r.group or 0) then
			local l, u, f = pose[i * 3 - 2], pose[i * 3 - 1], pose[i * 3]
			out = out or {}
			out[#out + 1] = { x = p.x + f * s - l * c, y = p.y - u, z = p.z + f * c + l * s, r = r.r, h = r.h, group = r.group or 0, atkp = r.atkp }
		end
	end
	return out or NO_GUARD
end

-- One KH2 frame of the object after the scripts: motion, movement, fade. world.move(o, dx, dy, dz) -> x, y, z (the
-- ring clamp + ground); no world: free movement.
-- Movement (EXE): the motion's root delta (EXE; header), move_request (unit dir x speed per frame,
-- EXE: obj+0xA58 x obj+0xA64 x frametime, no inertia; lasts one frame) and the action's step (below).
-- plan 4 Task 2: set_movement (EXE) is not a mover term: it is the steering wish (obj+0x10 dir, obj+0x1C
-- speed) that the action's step turns into its velocity o.vel (obj+0x20, BossObj.action_step). The wish lasts one
-- frame: EXE calls the object class's vtable +0x10 (EXE, zeroes obj+0x10..0x1F), then the motion tick,
-- +0x18, +0x20 (EXE: the act runner, his script), +0x28, then the mover (all.c:531796-531815), so
-- clear -> act -> mover is EXE; ours clears o.movement after the mover pass, the same order frame to frame.
local function hangs_on(q) return q ~= nil and (q.capture or not q.proxy) and BossObj.range_on(q.motion, 13) end -- (a player's proxy: only while he is held)
function BossObj.begin(o, gfr, world)
	gfr = gfr or 1
	if world and world.mob then o.mob, o.waits = true, world.waits end
	o.was_float = o.motion.on[3] or o.motion.on[30] or false
	o.held = o.float -- any float in the last frame (obj+0x120 bits 23 / 24)
	-- plan 4 Task 4 fix 1: the attach ends (EXE) when its arg 4 (obj+0x6A6) bit 0 is set and
	-- the other's motion has no range 13 (obj+0x18C bit 15, EXE case 0xD) at its frame; ours: the other's
	-- capture motion (a fighter proxy, BossObj.capture), none = over. GUESS-light: EXE (the other's state) not
	-- read; KH2 runs it at the start of the update, ours after the act (one frame later at most). No world.obj: kept.
	local at = o.attach
	if at and band(at[3] or 0, 1) ~= 0 and world and world.obj then
		if not hangs_on(world.obj(at[1])) then BossObj.detach(o) end
	end
	o.clock = (o.clock or 0) + gfr
	o.root_d = nil
	motion_frame(o, gfr)
end

-- another actor's body pushed him: his share, KH2 cm on the ground (EXE adds it to obj+0xA48)
function BossObj.shove(o, dx, dz) o.shove_x, o.shove_z = o.shove_x + dx, o.shove_z + dz end

-- What the others may do with him now, as core/actor.lua's bits (sv_boss.lua networks them). EXE:
--   lock-on EXE: not with flag 5 (obj+0x120); a held lock is kept or dropped by it alone (EXE); flags 19 / 28 are asked when
--     a target is picked (EXE; ours: they end a lock too). Its other test, attached to the player (obj+0x6A0, that object's +0x6C8 bit 7), is
--     about the fighter he holds: sh_target.lua kindOf, sh_move.lua heldMove. Not modelled: a motion that switches his target part's
--     collision group off (ranges 4 / 5; Roxas' part is group 0, no motion of his does)
--   the auto target also EXE: not with flag 3 (his way out, L4353), not from HP 0 (the fight is over then)
--   the push EXE: none with flag 1 or in the frame of a warp (obj+0x9B8 bit 12: EXE, cleared by the mover)
--   immovable EXE: flag 2 (Roxas' atk_keyblade, on_start L17452), range 31, an attach; not modelled: flag 10, an event
--   the heaviest EXE: range 44 (DATA Roxas' 202 to 204: his leap and dive)
-- o.warped: since the glue last asked (a tick may run several frames; sv_boss.lua clears it); now = in this KH2 frame alone (o.warp_now)
function BossObj.body_bits(o, now)
	local f = BossObj.check_flag
	if o.left then return bor(Actor.NOLOCK, Actor.NOAUTO, Actor.NOBODY) end
	local n = 0
	if f(o, 5) or f(o, 19) or f(o, 28) then n = bor(n, Actor.NOLOCK) end
	if f(o, 3) then n = bor(n, Actor.NOAUTO) end
	if now and o.warp_now or not now and o.warped or f(o, 1) then n = bor(n, Actor.NOBODY) end
	if o.attach or f(o, 2) or o.motion.on[31] then n = bor(n, Actor.FIXED) end
	if o.motion.on[44] then n = bor(n, Actor.HEAVY) end
	if o.attach then n = bor(n, Actor.ATTACHED) end
	if f(o, 0) and f(o, 1) then n = bor(n, Actor.GONE) end
	return n
end

-- (all.c:526745-526752) obj+0x20 = unit(move / frametime) x min(|move / frametime|, 8.0) (EXE); ours keeps the sideways part (o.vel is x, z)
local function leave_floor(o, mx, my, mz)
	local l = math.sqrt(mx * mx + my * my + mz * mz)
	if l > 0 then
		local s = math.min(l, BossObj.TAKEOFF_VMAX) / l
		o.vel = { mx * s, mz * s }
	end
	BossObj.reset_flag(o, 26)
	act_cb(o, 1, "act_takeoff ") -- the act's own callback first (EXE(.., 1); none of Roxas' acts has one)
	if o.on_fall and not BossObj.check_flag(o, 26) then o.on_fall(o) end
end
-- An enemy at an edge (EXE): asked only while its motion has range 29 or a hit pushes it back; no floor a little farther than its
-- step goes: it stays where it is, and the push is over. Else nothing holds it: it walks off and falls
local function at_edge(o, world, dx, dy, dz)
	local push = (o.knock or 0) > 0 and band(o.btl_bits or 0, 2) ~= 0
	if not (o.motion.on[29] or push) or not world.ground or BossObj.is_air(o) or o.attach or BossObj.check_flag(o, 0) then return false end
	local l, p = math.sqrt(dx * dx + dz * dz), o.pos
	if l < 1e-6 then return false end
	local k = (l + (world.AHEAD or 0)) / l
	local g = world.ground(p.x + dx * k, p.y, p.z + dz * k)
	if g and p.y + math.max(dy, 0) + (world.SNAP or BossObj.SNAP_DOWN) >= g then return false end
	if push then o.knock = 0 end
	return true
end
-- Against something for STUCK frames, not getting STUCK_K of the way it asks for (DATA: the part at which their own scripts give up a way): its script's act "leave"
-- (ours: KH2's rooms have no place to be stuck in; D-MOB-15). Not against a prop or a door (world.thing): a fort holds, and whoever is in it may open it.
-- Nor one that flies for good (world.fly): its own script leaves when Sora is far enough (DATA M_EX520, M_EX780: 2000)
BossObj.STUCK, BossObj.STUCK_K = 600, 0.3
BossObj.TOUCH = 0.001 -- cm: EXE (EXE), asked by EXE for a body in the air

function BossObj.move(o, gfr, world)
	gfr = gfr or 1
	-- plan 4 Task 7b: attached = action 3, his place on the other's frame (BossObj.follow); no other = he stays
	local par = o.attach and world and world.obj and world.obj(o.attach[1]) or nil
	BossObj.action_update(o)
	BossObj.steer_yaw(o, gfr)
	do -- the root's delta since the last sample (EXE: after the acts; none while it blends)
		local m = o.motion
		if m.root and m.blend <= 0 and not m.none then root_step(o, m, m.t) end
	end
	local dx, dy, dz = 0, 0, 0
	local rd = o.root_d
	-- EXE: the yaw first (EXE keeps it negated, -atan2: + in the track is his left, + in obj+0x68C his right), then the way
	-- (+x left, +y up, +z forward) turned by the yaw less the root's own so far: along his facing at the motion's start
	if rd and not par then
		if rd[4] ~= 0 and not o.xyzrot then -- the wish turns with it (obj+0x7A8)
			local wish = wrap(o.wish_dir - rd[4])
			BossObj.set_yaw(o, o.dir - rd[4])
			o.wish_dir = wish
		end
		local a = o.dir + root_yaw(o)
		local s, c = math.sin(a), math.cos(a)
		dx, dy, dz = rd[3] * s - rd[1] * c, -rd[2], rd[3] * c + rd[1] * s -- left = (-cos, sin) in (x, z); KH2 y down
	end
	local r = o.move_req
	if r then
		local k = r.speed * gfr
		dx, dy, dz = dx + r.x * k, dy + r.y * k, dz + r.z * k
	end
	-- the action's own movement (EXE: obj+0xB98 x frametime; obj+0xB98 = the action's step over 2 GFR / 2,
	-- taken again whenever the timer obj+0xBA8 drops below 0 (it loses the frametime each frame, gains 2): exe
	-- EXE = 2.0, EXE = 1.0 read from the exe's data)
	o.act_tmr = o.act_tmr - gfr
	local mv = o.movement
	if mv and mv.speed > BossObj.STEP_EVERY_FRAME then o.act_tmr = -2 end -- EXE: obj+0x1C > 100 -> timer -2.0
	while o.act_tmr < 0 do
		o.act_v = BossObj.action_step(o)
		o.act_tmr = o.act_tmr + 2
	end
	local av = o.act_v
	dx, dy, dz = dx + av[1] * gfr, dy + av[2] * gfr, dz + av[3] * gfr
	-- plan 4 Task 1: the knock-back (EXE, battle bit 1 only): below 1.0 it stops, else it moves
	-- him dir x speed x frametime and the speed x 0.9 ^ frametime
	local kn = o.knock or 0
	if kn > 0 and band(o.btl_bits or 0, 2) ~= 0 and o.knock_dir then
		if kn < BossObj.KNOCK_MIN then o.knock = 0
		else
			local kd = o.knock_dir
			dx, dy, dz = dx + kd[1] * kn * gfr, dy + kd[2] * kn * gfr, dz + kd[3] * kn * gfr
			o.knock = kn * BossObj.KNOCK_DECAY ^ gfr
		end
	end
	-- what the fighters' bodies pushed him by since his last frame (EXE obj+0xA48, added here and zeroed at the end: EXE)
	dx, dz = dx + o.shove_x, dz + o.shove_z
	o.shove_x, o.shove_z = 0, 0
	-- EXE: obj+0xA28 (obj_get_wish_movement, EXE) = the summed movement x EXE, and obj+0xA38
	-- (obj_get_moved, EXE) = the real movement x the same; EXE = 1 / frametime (EXE)
	local inv = gfr > 0 and 1 / gfr or 1
	o.wish_move = { dx * inv, dy * inv, dz * inv }
	local p = o.pos
	local x, y, z
	-- plan 4 Task 4: left above the floor in a ground action (EXE: only when EXE (flag 0 clear, not
	-- attached obj+0x6A0 (EXE); obj+0x9B8 bit 0 taken as set); the action's +0xC bits 0 / 1 and obj+0x18C &
	-- 0x1000060 clear, obj+0x18C bit 23 clear; the collision's no-floor flag obj+0x744 bit 0) -> the move's velocity copy,
	-- obj+0x120 bit 26 cleared, the script's trigger 0xD (EXE; Roxas: OBJ_FALL = obj_sysjump(0), motion 4,
	-- obj_exec_fall) runs at once. Fix round 1: the no-floor flag is EXE's test: the floor lower than his y + the
	-- frame's drop (move y > 0 only) + PH - H - 1 (his collision record, not read) -> BossObj.SNAP_DOWN. o.root_air (ours)
	-- and the fly action 5 (flags 0x102: bit 1) hold him too.
	if not o.mob and o.on_fall and not (o.air or o.root_air or o.float or o.flying or o.attach)
		and not BossObj.check_flag(o, 0) and world and world.ground then
		local g = world.ground(p.x + dx, p.y + dy, p.z + dz)
		if g and p.y + math.max(dy, 0) + BossObj.SNAP_DOWN < g then leave_floor(o, dx * inv, dy * inv, dz * inv) end
	end
	local asked = o.mob and math.sqrt(dx * dx + dz * dz) or 0
	if o.mob and world and at_edge(o, world, dx, dy, dz) then dx, dy, dz = 0, 0, 0 end
	local floor
	if par then x, y, z = BossObj.follow(o, par, rd) -- plan 4 Task 7b: no mover, no floor (action 3)
	elseif world and world.move then x, y, z, floor = world.move(o, dx, dy, dz)
	else x, y, z = p.x + dx, p.y + dy, p.z + dz end
	-- the landing (anim fix, one rule for every way he is in the air; EXE): an air action or range
	-- 30, not held by range 3 (obj+0x18C bit 5), not attached, flag 0 clear (EXE), moving down or still (move y >= 0)
	-- and on the floor -> BossObj.land. GUESS guard: no floor under him (our probe found none) -> the last floor he stood on
	-- (o.last_floor), so he never falls forever. Fix round 1 (I1): the floor is looked for from his old height, so a
	-- roof over him is none; GUESS-light (fix 2): a fall that starts under rising ground lands at once on it (Ring.world floor).
	-- fix round 1 (I1): what stopped him moves the fall's curve too (EXE: obj+0xF8 += got - asked), and a rise cut
	-- to less than sstm CeilingStop of what was asked is a ceiling (obj+0x120 bit 22): BossObj.action_update
	if o.fall then o.fall.base = o.fall.base + (y - p.y) - dy end
	o.ceiling = dy < 0 and (y - p.y) / dy < Params.ceilingStop.value
	local landed
	-- an enemy also out of the fly action or range 24 in the frame after a range 3 / 30 (EXE: obj+0x120 bit 23)
	if (o.air or o.motion.on[30] or o.mob and o.was_float and (o.flying or o.motion.on[24])) and not o.float3 and dy >= 0 and not o.attach and not BossObj.check_flag(o, 0) then
		local g = o.mob and floor or world and world.ground and world.ground(x, p.y, z, true) or o.last_floor or (o.hop and o.hop.y0)
		-- (an enemy: lying exactly on the floor is no touch, its way must go more than TOUCH into it. Else the Armored Knight's dive, whose range 30 begins a frame before his
		-- rise does, was over in every second try. The bosses as they were; one with o.lands as an enemy, when range 30 alone holds him: Larxene's dash 219 has it and lies on the floor)
		if g and y >= g and (not (o.mob or o.lands and not o.air) or p.y + dy > g + BossObj.TOUCH) then y, landed = g, true end
	end
	o.moved = { (x - p.x) * inv, (y - p.y) * inv, (z - p.z) * inv }
	if o.mob and not (world and world.fly) then o.stuck = asked * inv > 1 and (x - p.x) ^ 2 + (z - p.z) ^ 2 < (BossObj.STUCK_K * asked) ^ 2 and not world.thing and (o.stuck or 0) + gfr or math.max(0, (o.stuck or 0) - gfr) end
	p.x, p.y, p.z = x, y, z
	if landed then BossObj.land(o)
	-- an enemy leaves the floor after its move, by the floor the move has found (EXE): its script's word first, else the class falls (EXE)
	elseif o.mob and floor and y + math.max(dy, 0) + (world.SNAP or BossObj.SNAP_DOWN) < floor
		and not (o.air or o.float or o.flying or o.attach or o.motion.on[29] or BossObj.check_flag(o, 0)) then
		leave_floor(o, dx * inv, dy * inv, dz * inv)
		if not BossObj.check_flag(o, 26) then BossObj.class_fall(o) end
	end
	if o.mob and (o.stuck or 0) >= BossObj.STUCK and o.acts.leave and not o.act_lock then
		o.stuck = 0
		log(o, "MOB stuck: leave")
		BossObj.act_engine(o, "leave")
	end
	if not (o.air or o.root_air or o.float) then o.last_floor = y end -- fix round 1: the fall's no-floor guard (GUESS)
	o.move_req, o.movement, o.warp_now = nil, nil, nil -- one frame each (EXE, above)
	BossFx.age(o, gfr) -- plan 5 Task 2: effects that end by themselves
	local f = o.fade
	if f then
		f.t = f.t + gfr
		if f.t >= f.frames then o.alpha = f.to; o.fade = nil
		else o.alpha = f.from + (f.to - f.from) * f.t / f.frames end
	elseif o.alpha <= 0 and not o.left then -- (ours: his act was cut off in the wall)
		o.unseen = (o.unseen or 0) + gfr
		if o.unseen > BossObj.HIDDEN_MAX then BossObj.fade(o, 1, 10) end
	end
end

-- how much of him is seen (obj+0xA08; EXE: always from the other end, no frames = one). o.faded = the last one, for
-- the clients (sv_boss.lua sendFade); core/bossdraw.lua BossDraw.alpha is the same way there
BossObj.HIDDEN_MAX = 300 -- GFR (ours): never unseen for longer; his script comes back after 60
function BossObj.fade(o, to, frames)
	o.fade = { from = 1 - to, to = to, frames = math.max(1, frames), t = 0 }
	o.faded, o.unseen = o.fade, 0
end
-- one whole frame without a script (the finish's body without a "dead" act; tests)
function BossObj.tick(o, gfr, world)
	BossObj.begin(o, gfr, world)
	BossObj.move(o, gfr, world)
end

-- the action replaced (EXE: its enter, the step timer obj+0xBA8 = 0); none given = action 0
local function set_action(o, k, v)
	o.hop, o.fall, o.flying, o.blow, o.hover = nil, nil, nil, nil, nil -- (hover: core/bdxcall/obj.lua 1,73)
	if k then o[k] = v end
	o.air = k == "hop" or k == "fall" or k == "blow" -- action flag bit 0
	o.act_tmr = 0
	if k == "hop" or k == "fall" then o.was_float, o.held = false, false end -- (EXE: obj+0x120 bits 23 / 24)
end

-- The landing (EXE's second half): obj+0x120 bit 27 cleared, the act's land callback (act row +0xE, EXE(..,
-- 2)); then, unless it set bit 27 (obj_exec_land), the script's trigger 0xE (o.on_land; Roxas has none) and the action's own
-- landing: hop / fall EXE: action 0, the chain's landing motion obj+0x11C (5 = only if he has it, EXE) at
-- once, slot 0 pushed; blow EXE: action 0, the playing slot + 1, slot 0 pushed. Action 0 (range 30 alone) has none.
-- GUESS-light: obj+0x194 bit 4 (skips the motion) taken as clear; ours: a blow whose motion was replaced (slot + 1 is then
-- no landing) or whose next slot he lacks plays none.
-- An enemy's class (EXE), when neither the act nor the script has said the word: it falls (action 1); it lands: motion 5, if
-- it has it, then 0. No motion of the first three bosses gets there (DATA, offline runs); theirs stays as it was. o.lands: a boss whose class does it (Larxene dives with range 30, motion 205, and her script waits until she stands)
function BossObj.class_fall(o)
	BossObj.sysjump(o, 0)
	BossObj.set_flag(o, 26)
end
local function class_land(o)
	set_action(o)
	o.act_v = { o.act_v[1], 0, o.act_v[3] }
	if motion_row(o, BossObj.LAND_SLOT) then
		BossObj.motion_start(o, BossObj.LAND_SLOT, 0, 0)
		BossObj.motion_push(o, 0, 0, 0)
	end
	BossObj.set_flag(o, 27)
end
function BossObj.land(o)
	BossObj.reset_flag(o, 27)
	act_cb(o, 2, "act_land ")
	if not BossObj.check_flag(o, 27) and o.on_land then o.on_land(o) end
	if BossObj.check_flag(o, 27) then return end
	if not o.air then
		if o.mob or o.lands then class_land(o) end
		return
	end
	local slot = o.chain_land
	if o.blow then
		slot = BossObj.hurt_slot(o.motion.slot) and o.motion.slot + 1 or -1
		if o.hurt_due and o.hurt_due.blow then o.hurt_due = nil end -- his 0x1C belongs to the flight's motion (KH2)
	end
	set_action(o)
	o.act_v = { o.act_v[1], 0, o.act_v[3] } -- the last step holds until the next one; its y part ends on the floor
	if slot >= 0 and motion_row(o, slot) then
		BossObj.motion_start(o, slot, 0, 0)
		BossObj.motion_push(o, 0, 0, 0)
	end
	BossObj.set_flag(o, 27)
end

-- plan 4 Task 7b: an attached object (obj_attach, core/bdxcall/obj.lua) on the other's frame. EXE: his world
-- matrix = his own (position obj+0x670, rotation obj+0x680, both zeroed by the attach) x the other's frame (0x4002 = its
-- model matrix obj+0x808, EXE). His own root delta (EXE, as BossObj.tick) moves the offset in the
-- other's frame. GUESS-light: action 3's own step (its table entry at EXE + 3 is data, not read) adds nothing;
-- the other's frame = its place and yaw (ours: no root on a fighter's proxy).
--   BossObj.follow(o, par, rd) -> x, y, z   rd = { x left, y up, z forward, yaw } of this frame or nil; sets his yaw
--   BossObj.facing(o) -> the yaw his body has in the world: attached = the frame he hangs on, without his own root's turn, which goes to obj_dir only
--     (EXE adds it to the facing, EXE turns him by obj+0x680, zeroed by the attach). FOOTAGE: Data Axel lies still in Clear Light
--     while the root of his 242 makes half a turn, then stands up facing Sora
--   BossObj.unrooted(o) -> x, y, z, facing     an enemy's frame 0x4002: his place less the way of his motion's root (EXE: obj+0x808 = his matrix x the root's backwards)
function BossObj.facing(o)
	if not o.attach or o.xyzrot then return o.dir or 0 end
	if o.attach_turn then return wrap((o.attach_face or 0) + o.attach_turn) end
	return o.attach_face or o.dir or 0
end
function BossObj.unrooted(o)
	local l = not o.xyzrot and o.motion.root and o.motion.rlast
	local a, p = o.dir or 0, o.pos
	if not l then return p.x, p.y, p.z, a end
	a = a + l[4]
	local s, c = math.sin(a), math.cos(a)
	return p.x - l[3] * s + l[1] * c, p.y + l[2], p.z - l[3] * c - l[1] * s, a
end
function BossObj.follow(o, par, rd)
	local L = o.attach_local or { 0, 0, 0, 0 }
	o.attach_local = L
	local hung = par.carries and par.capture
	if rd and not hung then
		L[4] = L[4] - rd[4] -- (as in BossObj.move: EXE negates it too)
		local a = L[4] + root_yaw(o)
		local s, c = math.sin(a), math.cos(a)
		L[1], L[2], L[3] = L[1] + rd[3] * s - rd[1] * c, L[2] - rd[2], L[3] + rd[3] * c + rd[1] * s
	end
	local P, qx, qy, qz = par.dir or 0, par.pos.x, par.pos.y, par.pos.z
	if par.motion and not par.proxy and not par.attach then qx, qy, qz, P = BossObj.unrooted(par) end -- (another enemy's: D-BOSS-545)
	o.attach_face = P
	if not o.xyzrot then BossObj.set_yaw(o, P + L[4]) end
	local s, c = math.sin(P), math.cos(P)
	local x, y, z = qx + L[1] * c + L[3] * s, qy + L[2], qz - L[1] * s + L[3] * c
	local m = hung and par.motion.root and par.motion
	if m then -- his object is where the root of his motion has it (DATA B_EX220_LV99.mset 253 lifts him 137 cm). The weapon's own motion has the same way in it, 242 as 253 and 243 as 254: once, not twice
		local l, u, a = root_at(m.root, m.blend > 0 and m.t0_gfr or m.t)
		x, y, z = x + a * s - l * c, y - u, z + a * c + l * s
	end
	return x, y, z
end
-- a hold of one who carries a weapon is cut short: he is where its motion had him (core/bossrun.lua let_go)
function BossObj.dropped(o) if o.carries and o.capture and o.motion.root then settle(o) end end

-- A player who hangs on an enemy (obj_attach with the player as the first object: the Dancer's throw): his proxy has no update of its own here, so whoever moves him asks once a
-- frame, after the other's step.  BossObj.hang(p, world) ->
--   nil            he hangs on nobody
--   true           he hangs there: p.pos and his facing are set (BossObj.follow)
--   false, x, y, z let go in this frame (flag bit 0 and the other gone, or its motion without range 13: EXE). p.pos stays his last place. KH2 moves him from the
--                  other's middle (x, y, z = its place here) to his own through the map (EXE), so that no wall is between the two
function BossObj.hang(p, world)
	local at = p.attach
	if not at then return nil end
	local q = world and world.obj and world.obj(at[1])
	if q then p.hung = q.pos end
	if not q or band(at[3] or 0, 1) ~= 0 and not hangs_on(q) then
		local c = p.hung or p.pos
		p.attach, p.attach_local, p.hung = nil, nil, nil
		return false, c.x, c.y, c.z
	end
	p.pos.x, p.pos.y, p.pos.z = BossObj.follow(p, q)
	return true
end

-- The hop (obj_hop, EXE): v = (x, height, z, speed), k1 = GFR to the top, k2 = how much of
-- the sideways speed each step keeps. Gravity g = 2 height / k1^2 (obj+0x10C), start speed y = -g k1 (obj+0xE4, KH2 y
-- down: up), sideways = (x, 0, z) made unit x speed (obj+0xE0). Action mode 2 (obj+0x648).
function BossObj.hop(o, x, height, z, speed, k1, k2)
	local l = math.sqrt(x * x + z * z)
	if l > 0 then x, z = x / l * speed, z / l * speed else x, z = 0, 0 end
	local g = (k1 ~= 0) and (2 * height / (k1 * k1)) or 0
	set_action(o, "hop", { g = g, k2 = k2, vy = -(g * k1), y0 = o.pos.y })
	o.vel = { x, z } -- plan 4 Task 2: the hop's enter (EXE via EXE) copies obj+0xE0 into the velocity obj+0x20
end

-- A leap is armed by the script and started by its motion's frame trigger 0 (anim fix; EXE set
-- obj+0x648 = 2 hop, 1 jump, 3 fly jump and the chain -1 / 5 / off; EXE case 0 -> EXE(9 / 1 / 0xB)). A
-- motion without that trigger never starts it: he stays on the floor in his ground action, so nothing waits for it.
-- kind "hop": x, height, z, speed, k1, k2 (BossObj.hop); "jump" / "flyjump": x, y, z, speed (BossObj.jump)
function BossObj.arm(o, kind, ...)
	o.pend = { kind = kind, ... }
	o.chain_up, o.chain_land, o.chain_on = -1, BossObj.LAND_SLOT, false
end
function BossObj.take_off(o)
	local p = o.pend
	if not p then return end
	local up, land = o.chain_up, o.chain_land
	o.pend = nil
	if p.kind == "hop" then BossObj.hop(o, p[1], p[2], p[3], p[4], p[5], p[6])
	else BossObj.jump(o, p[1], p[2], p[3], p[4]) end -- GUESS-light: the fly jump (action 0xB) as the jump; his script asks
	-- for both only at a step in the floor (obj_check_step), which we never answer
	o.chain_up, o.chain_land, o.chain_on = up, land, true
end
-- The jump in three motions (action 7: frame trigger 3, EXE; its step EXE, update EXE, landing EXE): the armed jump's curve, straight up;
-- 5 GFR before the top motion 156; from the top on sideways too, and it hangs there until 156 is in its loop. It lands on 157, then 0 (BossObj.land's chain)
BossObj.J3_UP, BossObj.J3_HANG, BossObj.J3_LAND = 155, 156, 157
BossObj.J3_LERP, BossObj.J3_DECAY = 0.95, 0.9 -- EXE: EXE
function BossObj.jump3(o)
	local p = o.pend
	if not p or p.kind == "hop" then return end -- (ours: KH2 would take the curve of some jump before)
	o.pend = nil
	BossObj.jump(o, p[1], p[2], p[3], p[4])
	o.fall.three = true
	o.chain_up, o.chain_land, o.chain_on = -1, BossObj.J3_LAND, false
end
local function jump3_step(o, f)
	local v, m = { 0, 0 }, o.motion
	if f.top <= f.t + 2 then
		v = BossObj.steer(o, BossObj.J3_LERP, BossObj.J3_DECAY, false)
		if m.slot == BossObj.J3_HANG and not BossObj.motion_in_loop(o) then return { v[1], 0, v[2] } end
	end
	return { v[1], BossObj.fall_y(o, f) / 2, v[2] }
end
-- obj+0x118 / +0x11C from obj_hop's / obj_jump's last argument: the next slot near the top, the one after it on landing
function BossObj.chain(o, slot) o.chain_up, o.chain_land = slot + 1, slot + 2 end

-- The action's own update (its vtable +0x38), after the acts and before the mover (EXE): 5 GFR before the top
-- of a leap the chain's motion starts with blend 8 (hop EXE: 5 g + v >= 0; fall EXE: top <= t + 5;
-- EXE), unless another motion started since the take-off. Before it: a float that just ended in a fall goes on from
-- his place and last speed (EXE: t = v / g, base = y - g t^2 / 2, obj+0x20 = the last real movement).
BossObj.CHAIN_BLEND = 8 -- EXE: EXE
BossObj.CHAIN_AHEAD = 5 -- GFR: EXE
BossObj.CEIL_AFTER = 6 -- GFR: EXE
-- Thrown out of the fly action (action 8, an enemy's alone; D-MOB-221): BossObj.blow starts it, action_step brakes it. Its update (EXE): when the next speed would be less than
-- o.flying.stop, the blow's next motion (EXE: the playing slot + 1), idle after it, and it stands in the air in the action it came from: 5, or 0 where range 24 holds it
local function speed3(o) return math.sqrt(o.vel[1] ^ 2 + o.vel[2] ^ 2 + o.flying.vy ^ 2) end
function BossObj.catch(o) -- (EXE, a flinch while it is thrown)
	local k = o.flying.k
	o.vel = { 0, 0 }
	if o.motion.on[24] then set_action(o) else set_action(o, "flying", { k = k, vy = 0 }) end
end
local function thrown_update(o)
	local fl = o.flying
	if not (fl and fl.stop) or speed3(o) * BossObj.FLYBLOW_BRAKE >= fl.stop then return end
	local slot = BossObj.hurt_slot(o.motion.slot) and o.motion.slot + 1 or -1 -- (as BossObj.land: another motion since then has no next one)
	BossObj.catch(o)
	if o.hurt_due and o.hurt_due.blow then o.hurt_due = nil end
	if slot >= 0 and motion_row(o, slot) then
		BossObj.motion_start(o, slot, 0, 0)
		BossObj.motion_push(o, 0, 0, 0)
	end
end
function BossObj.action_update(o)
	-- an enemy whose float has just ended (EXE): a jump's next motion comes now (EXE); in action 0 the class falls (and lands in the same
	-- frame when it is on the floor: its acts' own landings wait for that)
	if o.mob and o.held and not o.float and not o.flying and not o.attach then
		BossObj.reset_flag(o, 26)
		if o.air then
			if o.chain_up >= 0 and motion_row(o, o.chain_up) then BossObj.motion_start(o, o.chain_up, BossObj.CHAIN_BLEND, 0) end
			o.chain_on = false
			BossObj.set_flag(o, 26)
		else
			BossObj.class_fall(o)
			o.held = true -- (goes on from its place and last speed, as every fall: below)
		end
	end
	thrown_update(o)
	local f, h = o.fall, o.hop
	if o.held and not o.float and f and not o.attach then
		f.t, f.top, f.rise = math.max(o.moved[2], 0) / BossObj.FALL_G, 0, 0
		f.base = o.pos.y - BossObj.FALL_G * f.t * f.t * 0.5
		o.vel = { o.moved[1], o.moved[3] }
	end
	if f and f.three then
		if f.top <= f.t + BossObj.CHAIN_AHEAD and o.motion.slot == BossObj.J3_UP and motion_row(o, BossObj.J3_HANG) then BossObj.motion_start(o, BossObj.J3_HANG, 0, 0) end
		return
	end
	-- fix round 1 (I1): a rise the ceiling stopped, more than 6 GFR after its start: the chain's motion now, and he falls
	-- from there (EXE: his action's +0x20 with 0)
	if f and o.ceiling and f.t > BossObj.CEIL_AFTER and f.t < f.top then
		if o.chain_on and o.chain_up >= 0 and motion_row(o, o.chain_up) then BossObj.motion_start(o, o.chain_up, BossObj.CHAIN_BLEND, 0) end
		BossObj.sysjump(o, 0)
		return
	end
	if not o.chain_on or o.chain_up < 0 then return end
	if h and h.vy + h.g * BossObj.CHAIN_AHEAD >= 0 or f and f.top <= f.t + BossObj.CHAIN_AHEAD then
		if motion_row(o, o.chain_up) then BossObj.motion_start(o, o.chain_up, BossObj.CHAIN_BLEND, 0) end
		o.chain_on = false
	end
end

-- plan 4 Task 2: the action velocity (obj+0x20) and its steering (EXE). Constants read from the exe's data.
BossObj.FALL_LERP = 0.9 -- EXE (action 1, the fall): EXE, the a of EXE
BossObj.FALL_DECAY = 0.95 -- EXE: EXE, the d of EXE
BossObj.STEP_EVERY_FRAME = 100 -- EXE: EXE; a wish speed over it takes the step every frame

-- EXE: wish speed (obj+0x1C) > 0: v = wish x (1 - a) + v x a (EXE), wish = dir (obj+0x10) x speed;
-- else v = v x d. fall: EXE zeroes the dir's y first (obj+0x14 = 0, not made unit again). Sideways only: the
-- y of obj+0x20 belongs to the hop (its own speed y, o.hop.vy).
function BossObj.steer(o, a, d, fall)
	local v, m = o.vel, o.movement
	if m and m.speed > 0 then
		local wx, wz = m.x * m.speed, m.z * m.speed
		if fall then m.y = 0 end
		o.vel = { wx * (1 - a) + v[1] * a, wz * (1 - a) + v[2] * a }
	else
		o.vel = { v[1] * d, v[2] * d }
	end
	return o.vel
end

-- The fall action 1's sideways step (EXE, action table EXE: vtable EXE):
-- the velocity steered with 0.9 / 0.95. Its y: BossObj.fall_y (plan 4 Task 4).
function BossObj.fall_step(o)
	local v = BossObj.steer(o, BossObj.FALL_LERP, BossObj.FALL_DECAY, true)
	return { v[1], 0, v[2] }
end

-- plan 4 Task 4: the fall (action 1). Constants read from the exe's data (blk_57b000 / blk_713000).
BossObj.FALL_G = 0.40816327929496765 -- EXE: EXE, cm / GFR^2 (KH2 y down)
BossObj.FALL_MAX = 16 -- cm / GFR, obj+0x138: EXE = sstm FallMax (DATA 03system, core/params.lua fallMax)
BossObj.LAND_SLOT = 5 -- EXE sets obj+0x11C = 5, the motion EXE starts on landing
-- off the floor (fix round 1): EXE sets the no-floor flag when the floor is lower than y + the frame's drop +
-- (PH - H - 1) of the object's collision record. Roxas' record is not read: Sora's value (core/params.lua kh2SnapDown =
-- 24 cm, same formula, DATA P_EX100), GUESS-light: Roxas is Sora's size.
BossObj.SNAP_DOWN = 24
BossObj.TAKEOFF_VMAX = 8.0 -- EXE: EXE, the takeoff velocity's cap per GFR
local FALL_DT = 2.0 -- EXE: the action step's time, EXE
-- the floats: range types 3 / 24 / 30 (EXE -> obj+0x18C bits 5 / 6 / 24, the mask 0x1000060 that
-- EXE (y step 0), EXE (no takeoff) and EXE (bit 5: no landing) test), at the motion's frame
-- (BossObj.motion_ranges: m.on, o.float; o.float3 = range 3, the only one that blocks the landing, EXE)
-- a range of type ty active at the motion's frame, for another object's motion (the attach)
function BossObj.range_on(m, ty)
	if m.slot < 0 or m.none or not m.rg then return false end
	local f = math.floor(m.blend > 0 and m.t0_gfr or m.t)
	for _, r in ipairs(m.rg) do
		if r[1] == ty and f >= r[2] and (r[3] < 0 or f < r[3]) then return true end
	end
	return false
end
-- obj_sysjump(obj, h) (EXE -> the action's +0x20; action 0's = EXE: EXE(h), then
-- EXE(obj, 1): action 1, its enter EXE, step timer obj+0xBA8 = 0). EXE, h < 0: t = obj+0xF0 =
-- sqrt(|h x -2 / g|), base obj+0xF8 = h, rise obj+0xFC = 0, top obj+0xF4 = 0; h >= 0: t = 0, base 0, rise = -h, top =
-- sqrt(|2h / g|) (EXE); the enter adds his y to the base (obj+0xEC = 0: the velocity obj+0x20 kept). Roxas:
-- h = 0 (OBJ_FALL, atk_keyblade after 207): y = y0 + 0.5 g t^2 from rest. GUESS-light: during a hop (action 9: its +0x20
-- not in the refs dump) the same.
function BossObj.sysjump(o, h)
	BossObj.jump(o, o.vel[1], h, o.vel[2]) -- (EXE: obj+0xEC = 0, the velocity kept)
end
-- the jump into action 1 (EXE: EXE(v), then EXE(obj, 1)): h as sysjump's; with a speed the
-- velocity = unit(x, 0, z) x speed (obj+0xE0), without one it is (x, z). The chain: -1 / 5
function BossObj.jump(o, x, h, z, speed)
	local g = BossObj.FALL_G
	local f
	if h < 0 then f = { t = math.sqrt(math.abs(h * -2 / g)), base = h, rise = 0, top = 0 }
	else f = { t = 0, base = 0, rise = -h, top = math.sqrt(math.abs((h + h) / g)) } end
	f.base = f.base + o.pos.y
	set_action(o, "fall", f)
	if speed then
		local l = math.sqrt(x * x + z * z)
		local k = l > 0 and speed / l or 0
		x, z = x * k, z * k
	end
	o.vel = { x, z }
	o.chain_up, o.chain_land, o.chain_on = -1, BossObj.LAND_SLOT, true
end

-- obj_fly(obj, v, k) (fix round 1; EXE): obj+0x20 = unit(v.xyz) x v.w, obj+0x108 = k, EXE(obj, 5):
-- the fly action 5 (vtable EXE, flags 0x102: no takeoff (bit 1), no landing (bit 0 clear), so it leaves the fall).
-- Its step EXE: the whole velocity (y too) steered by EXE with a = d = k; no gravity.
function BossObj.fly(o, x, y, z, w, k)
	local l = math.sqrt(x * x + y * y + z * z)
	local s = l > 0 and w / l or 0
	o.vel = { x * s, z * s }
	set_action(o, "flying", { k = k, vy = y * s })
end
-- obj_idle (EXE: EXE(obj, 0)): action 0 ends whatever ran, a hop in the air too (anim fix: a leap's
-- hang is this, with range 30 on; without a float he then leaves the floor again: his OBJ_FALL)
function BossObj.idle(o) set_action(o) end
-- Its own flying: the k of the fly action, 0 where range 24 holds it | nil: it walks. A whirl is a fly action of ours (sv_mobhit.lua caught), in KH2 an action of its own: there
-- o.flying.own = how it flew before | false: it walked
local function own_fly(o)
	local f = o.flying
	if f and f.own == nil then return f.k end
	return f and f.own or o.motion.on[24] and 0 or nil
end
-- It hangs on another (obj_attach): action 3; an enemy in the fly action, or while range 24 holds it, takes that action up again when it is over (EXE: obj+0x6A8 = 5, else
-- 0; EXE), steered as before (obj+0x108 stays). Its speed then: ours 0 (the Hook Bat's k is 0, DATA M_EX520.bdx, so it is the script's wish at once)
function BossObj.hang_on(o)
	o.attach_fly = o.mob and own_fly(o) or nil
	set_action(o)
end
function BossObj.detach(o)
	local k = o.attach and o.attach_fly
	o.attach, o.attach_local, o.attach_fly, o.attach_turn = nil, nil, nil, nil
	if k then o.vel = { 0, 0 }; set_action(o, "flying", { k = k, vy = 0 }) end
end

-- The blow (action 4; anim fix; EXE case 4 -> EXE): the velocity obj+0x20 = up / out along the hit (dx, dz),
-- then core/hurt.lua's model, Sora's own (the same functions: enter EXE, step EXE every 2 GFR), until the
-- floor (BossObj.land: EXE). Thrown out of the fly action, or while range 24 holds it, an enemy takes action 8 (EXE): up x FlyBlowUpAdjust, no gravity, and
-- it never comes to the floor. In a whirl one that walks is in an action without that bit (0xE, EXE), so it takes the arc. The bosses are left as they were: all of Roxas' flying motions carry range 36, so no blow reaches him there (DATA)
BossObj.FLYBLOW_UP, BossObj.FLYBLOW_BRAKE, BossObj.FLYBLOW_STOP = 0.3, 0.8, 0.05 -- DATA 03system.bin pref/sstm +0x44, +0x3C, +0x40
function BossObj.blow(o, dx, dz, up, out)
	local k = o.mob and own_fly(o)
	if k then
		o.vel = { dx * out, dz * out }
		set_action(o, "flying", { k = k, vy = -up * BossObj.FLYBLOW_UP })
		o.flying.stop = speed3(o) * BossObj.FLYBLOW_STOP -- (its enter EXE)
		return
	end
	local b = Hurt.blow_start(up, out)
	b.dx, b.dz = dx, dz
	set_action(o, "blow", b)
	o.vel = { dx * out, dz * out }
end

-- The fall's y step over 2 GFR (EXE): t (obj+0xF0) + 2, then the curve at t: t >= top: rise + base +
-- g (t - top)^2 x 0.5; else sin(sin(t / top x pi x 0.5) x pi x 0.5) x rise + base (EXE = pi, EXE =
-- 0.5); the step = the curve minus his y, capped at 2 x obj+0x138 (FALL_MAX); 0 while a float holds
-- him (obj+0x18C & 0x1000060; t runs on).
function BossObj.fall_y(o, f)
	f.t = f.t + FALL_DT
	if o.float then return 0 end
	local y
	if f.top <= f.t then y = f.rise + f.base + BossObj.FALL_G * (f.t - f.top) ^ 2 * 0.5
	else
		local r = f.top ~= 0 and f.t / f.top or f.t
		y = math.sin(math.sin(r * math.pi * 0.5) * math.pi * 0.5) * f.rise + f.base
	end
	return math.min(y - o.pos.y, FALL_DT * BossObj.FALL_MAX)
end

-- Action 0's step, on the floor (EXE, vtable EXE; landing EXE and obj_idle's
-- EXE(obj, 0) set action 0). Its normal path (obj+0x18C bit 6 and obj+0x190 bit 0 clear): wish speed > 0 ->
-- the step = unit(dir) x speed (its y too; the floor holds him) and obj+0x20 set from it at once; else obj+0x20 = 0 and
-- the step 0. No easing, no glide-out. GUESS-light: obj+0x190 bit 0 (the blend through EXE with his param
-- record's +0x28 / +0x2C) is the range-42 link Sora's loco uses (core/loco.lua); Roxas' gen has no range 42, so never.
-- GUESS: its other paths are not modelled (obj+0x18C bit 6 -> a = d = obj+0x108; the link object obj+0x9D8's values).
function BossObj.ground_step(o)
	local m = o.movement
	if m and m.speed > 0 then
		local l = math.sqrt(m.x * m.x + m.y * m.y + m.z * m.z)
		if l > 0 then
			local k = m.speed / l
			o.vel = { m.x * k, m.z * k }
			return { m.x * k, m.y * k, m.z * k }
		end
	end
	o.vel = { 0, 0 }
	return { 0, 0, 0 }
end

-- One step of the object's action over 2 GFR, as a speed per GFR (the exe's obj+0xB98 = the step's v x 2 GFR / 2).
-- The hop (action 9, EXE): the velocity steered with a = d = k2 (obj+0x108), speed y + 2 g; The fall speed is
-- capped at obj+0x138 (FALL_MAX). Otherwise action 0 on the floor (ground_step).
function BossObj.action_step(o)
	local f = o.fall
	if f then -- plan 4 Task 4: action 1 (EXE): the y step over 2 GFR -> per GFR (obj+0xB98 = step / 2)
		if f.three then return jump3_step(o, f) end
		local s = BossObj.fall_step(o)
		s[2] = BossObj.fall_y(o, f) / FALL_DT
		return s
	end
	local fl = o.flying
	if fl then -- fix round 1: action 5 (EXE): the velocity with y, steered with a = d = k (EXE)
		if fl.stop then -- action 8 (EXE): braked first, then it moves by that
			local b = BossObj.FLYBLOW_BRAKE
			o.vel, fl.vy = { o.vel[1] * b, o.vel[2] * b }, fl.vy * b
			return { o.vel[1], fl.vy, o.vel[2] }
		end
		local m = o.movement
		local wy = m and m.speed > 0 and m.y * m.speed or nil
		local v = BossObj.steer(o, fl.k, fl.k, false)
		if wy then fl.vy = wy * (1 - fl.k) + fl.vy * fl.k else fl.vy = fl.vy * fl.k end
		return { v[1], fl.vy, v[2] }
	end
	local b = o.blow
	if b then
		Hurt.blow_step(b, BossObj.FALL_G, BossObj.FALL_MAX)
		o.vel = { b.dx * b.vxz, b.dz * b.vxz }
		return { o.vel[1], -b.vy, o.vel[2] }
	end
	local h = o.hop
	if h then
		local v = BossObj.steer(o, h.k2, h.k2, false)
		h.vy = math.min(h.vy + 2 * h.g, BossObj.FALL_MAX)
		return { v[1], h.vy, v[2] }
	end
	return BossObj.ground_step(o)
end

-- one frame of the object with its acts (header: the frame's order)
function BossObj.update(o, gfr, world)
	BossObj.begin(o, gfr, world)
	BossObj.act_update(o)
	BossObj.move(o, gfr, world)
end

return BossObj
