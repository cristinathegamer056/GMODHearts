-- Engine calls of the groups obj / sysobj / act: the boss object (core/bossobj.lua), its acts, motion and flags.
-- Read from the PC exe's set 1 trap table (EXE; set 6 EXE, set 8 EXE); each call's own
-- function is its tag. Meanings and units: our notes section 5. Pure.
-- Under LuaJIT, require("kh2sora.core.bdxcall.obj") registers into require("kh2sora.core.bdxcall").
-- Under GMod: include(this).install(BdxCall).
--
-- Objects. An "obj" argument is the address of the script's own object record; the word at +4 is the engine handle
-- (KH2: a pointer; the script stores the handle that trigger 0 gets). A "sysobj" argument is the handle itself.
-- ctx.boss = the BossObj (handle o.handle); any other handle goes to ctx.world.obj(handle) (nil = none: the call does
-- nothing and answers 0, GUESS: KH2 has no such case for a live object).
-- Vector answers: obj_pos / obj_dir / target_pos / step_pos / apply_bone_matrix share one fixed vector (EXE
-- EXE), get_moved and get_wish_movement have their own (EXE): BdxMath.SLOT obj /
-- moved / wish.
-- ctx.world (all optional): move(o, dx, dy, dz) -> x, y, z; ground(x, y, z) -> y | nil; obj(handle) -> object;
-- player() -> handle (only without a BossFight in ctx.fight); appear(id) -> handle; part_obj(part) -> handle.
local BdxVM, BdxMath, BossObj, BossFight, BossFx
if include then
	BdxVM = include("kh2sora/core/bdxvm.lua")
	BdxMath = include("kh2sora/core/bdxcall/math.lua")
	BossObj = include("kh2sora/core/bossobj.lua")
	BossFx = include("kh2sora/core/bossfx.lua")
	BossFight = include("kh2sora/core/bossfight.lua")
else
	BdxVM = require("kh2sora.core.bdxvm")
	BdxMath = require("kh2sora.core.bdxcall.math")
	BossObj = require("kh2sora.core.bossobj")
	BossFx = require("kh2sora.core.bossfx")
	BossFight = require("kh2sora.core.bossfight")
end
local bit = bit or require("bit")
local band, bor, bnot, lshift, rshift = bit.band, bit.bor, bit.bnot, bit.lshift, bit.rshift
local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke

local M = {}

local ROWS, ROW = 128, 32 -- act table: 128 rows of 32 bytes (EXE)
local NO_SE = 0x60708 -- trap_obj_play_se ignores this id (EXE)

local function slot(k) return BdxVM.SCRATCH + 16 * BdxMath.SLOT[k] end
local function rd(vm, a) return b2f(peek(vm, a)) end
local function getv(vm, a) return rd(vm, a), rd(vm, a + 4), rd(vm, a + 8), rd(vm, a + 12) end
local function setv(vm, a, x, y, z, w)
	poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w))
end
local function clean(vm, a) -- KH2 zeroes a NaN part of an input vector in place
	local x, y, z, w = getv(vm, a)
	if x ~= x then poke(vm, a, 0); x = 0 end
	if y ~= y then poke(vm, a + 4, 0); y = 0 end
	if z ~= z then poke(vm, a + 8, 0); z = 0 end
	if w ~= w then poke(vm, a + 12, 0); w = 0 end
	return x, y, z, w
end
-- the answer of a call that is asked every frame: one table for all of them, read at once (core/bdxvm.lua syscall) and never kept
local ANSWER = {}
local function one(v) ANSWER[1] = v; return ANSWER end
local function b(v) return v and 1 or 0 end
local function ft(ctx)
	local v = ctx and ctx.fight and ctx.fight.frametime or 1
	if v > BdxMath.MAX_FT then v = BdxMath.MAX_FT end -- 6 (EXE)
	return v
end

-- plan 4 Task 7b: the script placed / turned a fighter's proxy (core/bossrun.lua): it keeps that until the frame's end,
-- and while that fighter is held in a capture (the glue moves the real player there)
local function pin(o) if o.proxy then o.pinned = true end end
-- Data Axel plan Task 7b: a wish or a move counts for a held fighter only, from the place he has now (BossObj.held_move)
local function pull(o) if o.capture then pin(o) end end

local function by_handle(ctx, h)
	if h == 0 or not ctx then return nil end
	if ctx.boss and ctx.boss.handle == h then return ctx.boss end
	local fight = ctx.fight -- a fighter's handle (saved by the script) resolves only while that fighter is in (rule 5)
	if fight and fight.f and BossFight.id_of(fight, h) and not BossFight.alive(fight, BossFight.id_of(fight, h)) then
		return nil
	end
	return ctx.world and ctx.world.obj and ctx.world.obj(h) or BdxMath.far(ctx, h)
end
local function obj(vm, ctx, a) -- an obj record address -> object
	if a == 0 then return nil end
	return by_handle(ctx, peek(vm, a + 4))
end

-- the first living object that fits, in the engine's order: the newest first (EXE) -> it | nil, how many fit
local function search(ctx, fits)
	local first, n = nil, 0
	for _, o in ipairs(ctx and (ctx.bodies and ctx.bodies() or { ctx.boss }) or {}) do
		if not o.left and fits(o) then first, n = first or o, n + 1 end
	end
	return first, n
end

-- act tables live in script memory (rows written as KH2 writes them) with a name -> row map beside them
local function tables(vm)
	vm.bdx_acts = vm.bdx_acts or {}
	return vm.bdx_acts
end
local function table_at(vm, a)
	local t = tables(vm)
	t[a] = t[a] or { n = 0 }
	return t[a]
end
local function lo16(v) return band(v, 0xFFFF) end
local function pair(x, y) return bor(lo16(x or 0), lshift(lo16(y or 0), 16)) end

local ev = BossObj.event -- bounded; the glue drains it (BossObj.drain)

-- a player who hangs on an ordinary enemy (the Dancer's grab): the glue carries him: { "carry", on, bone, id = the player }
local function on_enemy(ctx, o)
	return o.proxy and o.attach and ctx.world and ctx.world.mob and ctx.boss and o.attach[1] == ctx.boss.handle
end
local function let_go(ctx, o)
	if on_enemy(ctx, o) then ev(ctx.boss, { "carry", false, o.attach[2], id = BossFight.id_of(ctx.fight, o.handle) }) end
	BossObj.detach(o)
end

local DEFS = {
	------------------------------------------------------------------ act
	{ 1, 5, "EXE", function(vm, a) -- act_table_init(table): 128 empty rows (EXE)
		local t = table_at(vm, a[1])
		for k in pairs(t) do t[k] = nil end
		t.n = 0
		for i = 0, ROWS - 1 do poke(vm, a[1] + ROW * i, 0) end
	end },
	-- act_table_add(table, name, prio | flags << 16, entry, on_end, a6..a10, on_start, a12) (EXE): the row with
	-- that name, else the first empty one. on_end runs when the act ends, on_start right after it starts (EXE,
	-- EXE); a6..a10 and a12 are kept, their use not read (0 in Roxas).
	{ 1, 6, "EXE", function(vm, a) -- act_table_add
		local t = table_at(vm, a[1])
		local name = BdxMath.cstr(vm, a[2])
		local row = t[name]
		if not row then
			if t.n >= ROWS then vm.log("BDX act table full " .. name); return end
			row = { name = name, addr = a[1] + ROW * t.n }
			t.n = t.n + 1
			t[name] = row
			poke(vm, row.addr, a[2])
		end
		row.prio, row.flags = lo16(a[3]), band(rshift(a[3], 16), 0xFFFF)
		row.entry, row.on_end, row.on_start = lo16(a[4]), lo16(a[5]), lo16(a[11])
		row.args = { a[6], a[7], a[8], a[9], a[10], a[12] }
		poke(vm, row.addr + 4, a[3])
		poke(vm, row.addr + 8, pair(a[4], a[5])); poke(vm, row.addr + 12, pair(a[6], a[7]))
		poke(vm, row.addr + 16, pair(a[8], a[9])); poke(vm, row.addr + 20, pair(a[10], a[11]))
		poke(vm, row.addr + 24, pair(a[12], 0)); poke(vm, row.addr + 28, 0)
	end },
	{ 1, 7, "EXE", function(vm, a, ctx) -- obj_set_act_table(obj, table): the object's acts; callbacks get `obj`
		local o = obj(vm, ctx, a[1])
		if not o then return end
		o.vm, o.script_obj, o.act_table = vm, a[1], a[2]
		o.acts = table_at(vm, a[2])
	end },
	-- th.no_act: his blow met one more fighter, and what he does was decided by the first (core/bossrun.lua report_hit)
	{ 1, 8, "EXE", function(vm, a, ctx, th) -- obj_act_start(obj, name) (EXE)
		local o = obj(vm, ctx, a[1])
		if not o or th and th.no_act then return end
		local name = BdxMath.cstr(vm, a[2])
		if ctx.act_start then ctx.act_start(o, name, th) else BossObj.act_start(o, name) end -- (core/bossrun.lua visit_start)
	end },
	{ 1, 9, "EXE", function(vm, a, ctx, th) -- obj_act_push(obj, name): queued after the current act (EXE)
		local o = obj(vm, ctx, a[1])
		if o and not (th and th.no_act) then BossObj.act_push(o, BdxMath.cstr(vm, a[2])) end
	end },
	{ 1, 10, "EXE", function(vm, a, ctx) -- obj_is_act_exec(obj): an act runs or waits in the queue
		local o = obj(vm, ctx, a[1])
		return one(b(o and BossObj.act_exec(o)))
	end },
	------------------------------------------------------------------ motion
	{ 1, 11, "EXE", function(vm, a, ctx) -- sysobj_motion_start(h, slot, blend)
		local o = by_handle(ctx, a[1])
		if o then BossObj.motion_start(o, a[2], b2f(a[3]), 0) end
	end },
	{ 1, 61, "EXE", function(vm, a, ctx) -- sysobj_motion_frame_start(h, slot, start frame, blend)
		local o = by_handle(ctx, a[1])
		if o then BossObj.motion_start(o, a[2], b2f(a[4]), b2f(a[3])) end
	end },
	{ 1, 12, "EXE", function(vm, a, ctx) -- sysobj_motion_change(h, slot, blend): only if another motion
		local o = by_handle(ctx, a[1])
		if o then BossObj.motion_change(o, a[2], b2f(a[3]), ft(ctx)) end
	end },
	{ 1, 13, "EXE", function(vm, a, ctx) -- sysobj_motion_push(h, slot, blend): plays when the current ends
		local o = by_handle(ctx, a[1])
		if o then BossObj.motion_push(o, a[2], b2f(a[3]), 0) end
	end },
	{ 1, 14, "EXE", function(vm, a, ctx) -- sysobj_motion_is_end(h): the frame the motion reached its end
		local o = by_handle(ctx, a[1])
		return one(b(o and o.motion.ended))
	end },
	{ 1, 15, "EXE", function(vm, a, ctx) -- sysobj_motion_id(h): the slot playing
		local o = by_handle(ctx, a[1])
		return one(o and o.motion.slot or 0)
	end },
	{ 1, 63, "EXE", function(vm, a, ctx) -- obj_is_motion_in_loop(obj): t >= loop_top, no blend (EXE)
		local o = obj(vm, ctx, a[1])
		return one(b(o and BossObj.motion_in_loop(o)))
	end },
	{ 1, 67, "EXE", function(vm, a, ctx) -- obj_motion_get_length(obj, slot) -> float frames; slot < 0 or the
		local o = obj(vm, ctx, a[1])                   -- current one: the current length (EXE)
		if not o then return { 0 } end
		if a[2] < 0 or a[2] == o.motion.slot then return { f2b(o.motion.len) } end
		return { f2b((BossObj.motion_len(o, a[2]))) }
	end },
	{ 1, 69, "EXE", function(vm, a, ctx) -- obj_motion_get_time(obj) -> float frames
		local o = obj(vm, ctx, a[1])
		return { f2b(o and o.motion.t or 0) }
	end },
	{ 1, 107, "EXE", function(vm, a, ctx) -- obj_motion_speed(obj, k): time runs k x frametime per frame
		local o = obj(vm, ctx, a[1])
		if o then o.motion.speed = b2f(a[2]) end
	end },
	-- motion_hook(obj, set): motions are looked up in that motion set first (Roxas: 161 = his second set
	-- B_EX390_2.mset, DATA); the lookup order is EXE, the call's inner function EXE was not read
	{ 1, 75, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if o then o.motion.hook = a[2] end
	end },
	{ 1, 76, "EXE", function(vm, a, ctx) -- obj_motion_unhook(obj)
		local o = obj(vm, ctx, a[1])
		if o then o.motion.hook = nil end
	end },
	{ 1, 77, "EXE", function(vm, a, ctx) -- obj_motion_is_hook(obj)
		local o = obj(vm, ctx, a[1])
		return { b(o and o.motion.hook ~= nil) }
	end },
	-- the next three read motion state that KH2 fills from the motion file's trigger data (no control / ranges /
	-- one-frame triggers); ours come from def.motions[slot] once plan 3 bakes them, until then 0 (D-BOSS-5)
	{ 1, 78, "EXE", function(vm, a, ctx) -- obj_motion_is_no_control(obj)
		local o = obj(vm, ctx, a[1])
		return one(b(o and o.motion.no_control))
	end },
	{ 1, 150, "EXE", function(vm, a, ctx) -- obj_motion_check_range(obj, n): range n (1..8) is on
		local o = obj(vm, ctx, a[1])
		return { b(o and band(o.motion.range, lshift(1, (a[2] - 1) % 32)) ~= 0) }
	end },
	{ 1, 151, "EXE", function(vm, a, ctx) -- obj_motion_check_trigger(obj, n): trigger n fired this frame
		local o = obj(vm, ctx, a[1])
		return { b(o and band(o.motion.trigger, lshift(1, (a[2] - 1) % 32)) ~= 0) }
	end },
	-- obj_motion_capture(owner, obj, slot, blend) -> id: obj plays the owner's motion `slot` (Sora's half of a reaction
	-- command, plan 3 Task 5: core/bossobj.lua BossObj.capture; the owner's def.captures = gen `captures`, DATA his mset's
	-- AR entries). The call's function was not traced (GUESS-light: argument order from his script, which captures the
	-- player with the boss as the owner and reads the id back on the player). Ours: only a fighter can be captured, by the
	-- boss; ids count up per fight from 1; 0 = refused (no such motion, or not a fighter)
	{ 1, 29, "GUESS", function(vm, a, ctx)
		local owner, o = obj(vm, ctx, a[1]), obj(vm, ctx, a[2])
		local fight = ctx and ctx.fight
		if not (owner and o and fight and fight.f) or owner == o then return { 0 } end
		local caps, own = nil, nil
		if ctx.captures_of then caps, own = ctx.captures_of(owner.handle) end -- (one of several bodies, its own motions: core/bosskin.lua)
		if not caps and owner ~= ctx.boss then return { 0 } end
		if not BossFight.id_of(fight, o.handle) then return { 0 } end
		if caps and caps[a[3]] then o.motions, o.held_by, o.carries = caps, owner.handle, own or nil elseif caps then return { 0 } end
		fight.capture_ids = (fight.capture_ids or 0) + 1
		local id = BossObj.capture(o, a[3], b2f(a[4]), fight.capture_ids)
		if id ~= 0 and caps then fight.took = o.handle end -- (.. and this body's own: BossRun.held)
		if id ~= 0 and own then ctx.taker = o.handle end -- ("the player" of a thing's script is from here on who has taken it: BossFight.player)
		if id ~= 0 then fight.captured = o.handle end -- the last captured fighter (core/bossrun.lua: rule 8's "attacked")
		return { id }
	end },
	{ 1, 101, "EXE", function(vm, a, ctx) -- obj_motion_is_capture(obj): motion flag bit 14
		local o = obj(vm, ctx, a[1])
		return { b(o and (o.capture or o.taken)) } -- (taken: another enemy holds him, or nobody can: core/bossrun.lua)
	end },
	{ 1, 238, "EXE", function(vm, a, ctx) -- obj_motion_capture_id(obj)
		local o = obj(vm, ctx, a[1])
		return { o and (o.capture and o.capture_id or -1) or 0 } -- (obj+0x184: each motion's start makes it -1, EXE; KH2 has it from the capture on)
	end },
	------------------------------------------------------------------ flags
	{ 1, 70, "EXE", function(vm, a, ctx) -- obj_set_flag(obj, n)
		local o = obj(vm, ctx, a[1])
		if o then BossObj.set_flag(o, a[2]) end
	end },
	{ 1, 71, "EXE", function(vm, a, ctx) -- obj_reset_flag(obj, n): does nothing while flag 19 or 28 is set
		local o = obj(vm, ctx, a[1])                   -- (EXE tests word 0 & 0x10080000)
		if o and band(o.flags[0] or 0, 0x10080000) == 0 then BossObj.reset_flag(o, a[2]) end
	end },
	{ 1, 72, "EXE", function(vm, a, ctx) -- obj_check_flag(obj, n)
		local o = obj(vm, ctx, a[1])
		return { b(o and BossObj.check_flag(o, a[2])) }
	end },
	{ 1, 65, "EXE", function(vm, a, ctx) -- obj_exec_fall(obj): flag 26 (its effect: GUESS, not modelled)
		local o = obj(vm, ctx, a[1])
		if o then BossObj.set_flag(o, 26) end
	end },
	{ 1, 66, "EXE", function(vm, a, ctx) -- obj_exec_land(obj): flag 27 (its effect: GUESS, not modelled)
		local o = obj(vm, ctx, a[1])
		if o then BossObj.set_flag(o, 27) end
	end },
	{ 1, 211, "EXE", function(vm, a, ctx) -- obj_pattern_enable(obj, n): pattern bit n (obj+0xD10)
		local o = obj(vm, ctx, a[1])
		if o then o.patterns = bor(o.patterns, lshift(1, a[2] % 32)) end
	end },
	{ 1, 212, "EXE", function(vm, a, ctx) -- obj_pattern_disable(obj, n)
		local o = obj(vm, ctx, a[1])
		if o then o.patterns = band(o.patterns, bnot(lshift(1, a[2] % 32))) end
	end },
	{ 1, 324, "EXE", function(vm, a, ctx) -- obj_pattern_reset(obj, n): the same bit off (obj+0xD10)
		local o = obj(vm, ctx, a[1])
		if o then o.patterns = band(o.patterns, bnot(lshift(1, a[2] % 32))) end
	end },
	------------------------------------------------------------------ position / direction
	{ 1, 147, "EXE", function(vm, a, ctx) -- obj_pos(obj) -> vector (w 1)
		local o = obj(vm, ctx, a[1])
		local p = o and o.pos or { x = 0, y = 0, z = 0 }
		setv(vm, slot("obj"), p.x, p.y, p.z, 1)
		return one(slot("obj"))
	end },
	{ 1, 148, "EXE", function(vm, a, ctx, th) -- obj_set_pos(obj, v) (EXE)
		local x, y, z = clean(vm, a[2])
		if ctx.placed then x, y, z = ctx.placed(th and th.pc, x, y, z) end -- (a place of KH2's room: core/bossrun.lua placed)
		local o = obj(vm, ctx, a[1])
		if o then o.pos.x, o.pos.y, o.pos.z = x, y, z; o.warped, o.warp_now = true, true; pin(o) end -- plan 3 Task 7: a jump (sv_boss: no interpolation)
	end },
	{ 1, 153, "EXE", function(vm, a, ctx) -- obj_reset_pos(obj, v): set_pos plus flag 21 (a warp, EXE)
		local x, y, z = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if o then o.pos.x, o.pos.y, o.pos.z = x, y, z; BossObj.set_flag(o, 21); o.warped, o.warp_now = true, true; pin(o) end
	end },
	-- obj_set_pos_trans(obj, v) (EXE): as obj_set_pos, and bit 12 of obj+0x9B8 until the next move is done: no body pushes it meanwhile (EXE; ours: not kept,
	-- one who is held is pushed as after obj_set_pos)
	{ 1, 217, "EXE", function(vm, a, ctx)
		local x, y, z = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if o then o.pos.x, o.pos.y, o.pos.z = x, y, z; o.warped, o.warp_now = true, true; pin(o) end
	end },
	{ 1, 1, "EXE", function(vm, a, ctx) -- obj_set_rot(obj, yaw): at once, and what it wants to turn to (EXE)
		local o = obj(vm, ctx, a[1])
		if o then BossObj.set_yaw(o, b2f(a[2])); pin(o) end
	end },
	{ 1, 98, "EXE", function(vm, a, ctx) -- obj_step_pos(obj): pos with y = the ground under it (EXE)
		local o = obj(vm, ctx, a[1])
		local p = o and o.pos or { x = 0, y = 0, z = 0 }
		local g = ctx and ctx.world and ctx.world.ground and ctx.world.ground(p.x, p.y, p.z)
		setv(vm, slot("obj"), p.x, g or p.y, p.z, 1)
		return one(slot("obj"))
	end },
	{ 1, 201, "EXE", function(vm, a, ctx) -- obj_dir(obj) -> (sin yaw, 0, cos yaw, yaw) (EXE)
		local o = obj(vm, ctx, a[1])
		local d = o and o.dirv or { 0, 0, 1, 0 }
		setv(vm, slot("obj"), d[1], d[2], d[3], d[4])
		return one(slot("obj"))
	end },
	{ 1, 79, "EXE", function(vm, a, ctx) -- obj_set_dir(obj, v): yaw = atan2(x, z) (EXE)
		local x, y, z = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if o then BossObj.set_dir(o, x, y, z); pin(o) end
	end },
	{ 8, 2, "EXE", function(vm, a, ctx) -- obj_set_xyzrot(obj, v): three angles, yaw = v.y (EXE)
		local x, y, z = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if o then BossObj.set_xyzrot(o, x, y, z); pin(o) end
	end },
	{ 1, 80, "EXE", function(vm, a, ctx) -- obj_turn_dir(obj, v, rate): 1 while turning (EXE)
		local x, _, z = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if not o then return { 0 } end
		return { b(BossObj.turn_dir(o, x, z, b2f(a[3]))) }
	end },
	{ 1, 4, "EXE", function(vm, a, ctx) -- obj_wish_dir(obj, v): the yaw it wants = atan2(x, z) (EXE)
		local x, _, z = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if o then pull(o); o.wish_dir = math.atan2(x, z) end
	end },
	{ 1, 89, "EXE", function(vm, a, ctx) -- obj_move_request(obj, v, speed): move along unit(v) (EXE)
		local x, y, z = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if not o then return end
		local l = math.sqrt(x * x + y * y + z * z)
		if l > 0 then x, y, z = x / l, y / l, z / l end
		pull(o)
		o.move_req = { x = x, y = y, z = z, speed = b2f(a[3]) }
	end },
	{ 1, 111, "EXE", function(vm, a, ctx) -- obj_set_movement(obj, v, speed): the steering wish for this frame (EXE: obj+0x10 / +0x1C; core/bossobj.lua BossObj.steer, plan 4 Task 2)
		local x, y, z = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if not o then return end
		local l = math.sqrt(x * x + y * y + z * z)
		if l > 0 then x, y, z = x / l, y / l, z / l end
		local k = b2f(a[3])
		pull(o)
		o.movement = k ~= 0 and { x = x, y = y, z = z, speed = k } or nil
	end },
	{ 1, 62, "EXE", function(vm, a, ctx) -- obj_get_moved(obj): last frame's movement, w 1
		local o = obj(vm, ctx, a[1])
		local m = o and o.moved or { 0, 0, 0 }
		setv(vm, slot("moved"), m[1], m[2], m[3], 1)
		return one(slot("moved"))
	end },
	{ 1, 64, "EXE", function(vm, a, ctx) -- obj_get_wish_movement(obj): the movement asked for, w 1
		local o = obj(vm, ctx, a[1])
		local m = o and o.wish_move or { 0, 0, 0 }
		setv(vm, slot("wish"), m[1], m[2], m[3], 1)
		return one(slot("wish"))
	end },
	{ 1, 88, "EXE", function(vm, a, ctx) -- obj_target_pos(obj) = target_pos of that object (EXE): its target part;
		local o = obj(vm, ctx, a[1])     -- ours: its place raised by def.target_height (y down; an object without: GUESS 100 cm)
		local p = o and o.pos or { x = 0, y = 0, z = 0 }
		local h = o and o.def.target_height or 100
		setv(vm, slot("obj"), p.x, p.y - h, p.z, 1)
		return { slot("obj") }
	end },
	-- obj_apply_bone_matrix(obj, bone, v): v x the bone's matrix (EXE). 0x4000 = the object itself: its matrix EXE
	-- (x = its left, y down, z = its BACK) at its place. 0x4001 has the same turn, its place from a collision row (GUESS: the
	-- object's; Roxas asks only for (0, 0, 0)). A real bone: his weapons' bone 2 goes by
	-- its own track (BossObj.key_point; v's w: 1 a point, 0 a way); any other: GUESS, no skeleton here: pos + v turned by the yaw; it says so once
	{ 1, 83, "EXE", function(vm, a, ctx)
		local hit = a[2] == 0x4001 and ctx and ctx.struck and ctx.struck[a[1]] -- (whom an attack met: core/bossrun.lua run_callback; its script asks with a zero vector)
		if hit then setv(vm, slot("obj"), hit[1], hit[2], hit[3], 1); return { slot("obj") } end
		local o = obj(vm, ctx, a[1])
		local x, y, z = clean(vm, a[3])
		local p = o and o.pos or { x = 0, y = 0, z = 0 }
		local t = o and o.dir or 0
		local kx, ky, kz = BossObj.key_point(o, a[2], x, rd(vm, a[3] + 12))
		if not kx then kx, ky, kz = BossObj.fixed_point(o, a[2]) end
		if kx then
			setv(vm, slot("obj"), kx, ky, kz, rd(vm, a[3] + 12))
			return { slot("obj") }
		end
		local up = o and o.bones_up and o.bones_up[a[2]] -- (def.fighter_bones: cm over his feet as he stands, the bone's x axis up; turns and motions of his: not here)
		if up then
			local w = o.bones_sway and o.bones_sway[a[2]] -- (def.fighter_sways: { side, up, ahead (cm), GFR of a round })
			local r = w and 2 * math.pi * ((ctx.fight.now or 0) % w[4]) / w[4] or 0
			local sx, sy, sz = w and w[1] * math.cos(r) or 0, w and w[2] * math.sin(2 * r) or 0, w and w[3] * math.cos(r) or 0
			setv(vm, slot("obj"), p.x + math.cos(t) * sx + math.sin(t) * sz, p.y - up - x - sy, p.z + math.cos(t) * sz - math.sin(t) * sx, 1)
			return { slot("obj") }
		end
		local s, c = math.sin(t), math.cos(t)
		if a[2] == 0x4000 or a[2] == 0x4001 then x, z = -x, -z end
		if a[2] ~= 0x4000 and not vm.bdx_bone_guess then
			vm.bdx_bone_guess = true
			vm.log("BDX guess trap_obj_apply_bone_matrix")
		end
		setv(vm, slot("obj"), p.x + c * x + s * z, p.y + y, p.z + c * z - s * x, 1)
		return { slot("obj") }
	end },
	------------------------------------------------------------------ the object itself
	{ 1, 39, "EXE", function(vm, a, ctx) -- obj_unit_arg(obj, n): the spawn argument n (EXE)
		local o = obj(vm, ctx, a[1])
		return one(o and o.unit_args[a[2]] or 0)
	end },
	{ 1, 218, "EXE", function(vm, a, ctx) -- obj_set_unit_arg(obj, n, v): the word the call above reads (EXE: obj+0x9F4 + 4n)
		local o = obj(vm, ctx, a[1])
		if o then o.unit_args[a[2]] = a[3] end
	end },
	{ 1, 110, "EXE", function(vm, a, ctx) -- obj_get_appear_way(obj): how the spawn record has it, -1 none
		local o = obj(vm, ctx, a[1])
		return { o and o.appear_way or -1 }
	end },
	{ 1, 84, "EXE", function(vm, a, ctx) -- obj_sheet(obj) -> the address of its stats sheet (Task 5 fills it)
		local o = obj(vm, ctx, a[1])
		local at = o and (o.sheet_of and o.sheet_of(vm) or o.sheet_addr) or 0 -- (sheet_of: a fighter's, core/bossrun.lua)
		if at ~= 0 and o.sheet_of then vm.bdx_sheets = vm.bdx_sheets or {}; vm.bdx_sheets[at] = o.handle end -- (whose: sheet_set_hitback_addition, core/bdxcall/battle.lua)
		return { at }
	end },
	-- sysobj_player() -> the player's handle. KH2 has one player; in a boss fight ours is the fighter rule 7 picks
	-- this frame (BossFight.player: the same pick as the target calls; 0 when every fighter is out); without a fight,
	-- world.player()
	{ 1, 3, "EXE", function(vm, a, ctx, th)
		local fight = ctx and ctx.fight
		if fight and fight.f then return { BossFight.player(fight, ctx, th) } end
		local w = ctx and ctx.world
		return { w and w.player and w.player() or 0 }
	end },
	-- sysobj_party(i) -> 0 = the player, 1 and 2 = his party (EXE); Sora is alone in every fight here. Ours: in a fighter's thread him (0 when he is
	-- out); else the one he holds (ctx.holding, core/bossrun.lua), else sysobj_player's
	{ 1, 93, "EXE", function(vm, a, ctx, th)
		local fight = ctx and ctx.fight
		if a[1] ~= 0 or not (fight and fight.f) then return { 0 } end
		local id = not (th and th.fighter) and ctx.holding and ctx.holding() or nil
		return { id and BossFight.handle(fight, id) or BossFight.player(fight, ctx, th) }
	end },
	{ 1, 94, "EXE", function(vm, a, ctx) -- sysobj_is_exist(h); a fighter: still in the fight and there
		local fight = ctx and ctx.fight
		local id = fight and fight.f and BossFight.id_of(fight, a[1])
		if id then return { b(BossFight.alive(fight, id)) } end
		local o = by_handle(ctx, a[1])
		return { b(o and not o.left) }
	end },
	{ 1, 319, "EXE", function(vm, a, ctx) -- sysobj_is_sora(h): obj+0x6C8 bit 24. Every fighter is a Sora
		return { b(ctx.fight and ctx.fight.f and BossFight.id_of(ctx.fight, a[1])) }
	end },
	-- obj_is_dead(obj): obj+0x9B8 bit 2, set by the class's "beaten" (EXE). The scripts end with it what they do to the player. Ours: a fighter who is out for any reason; the boss
	-- once his HP are 0; one that is gone
	{ 1, 272, "EXE", function(vm, a, ctx)
		local h, fight = a[1] ~= 0 and peek(vm, a[1] + 4) or 0, ctx.fight
		local id = fight and fight.f and BossFight.id_of(fight, h)
		if id then return { b(not BossFight.is_in(fight, id) or not BossFight.alive(fight, id)) } end
		local o = by_handle(ctx, h)
		return { b(o and (o.left or o == ctx.boss and fight and fight.hp_zero)) }
	end },
	{ 1, 0, "EXE", function(vm, a, ctx, th) -- sysobj_appear(id) -> handle: a new object by its objentry type (EXE). Ours: those we have (core/bosskin.lua, bossally, bossorb)
		local w = ctx and ctx.world
		return { w and w.appear and w.appear(a[1], th, ctx.body) or 0 }
	end },
	{ 1, 210, "EXE", function(vm, a, ctx) -- obj_search_by_part(rec, part): the first object whose objentry +0x4C is part (EXE) into rec+4
		local w = ctx and ctx.world
		poke(vm, a[1] + 4, w and w.part_obj and w.part_obj(a[2]) or 0)
	end },
	{ 1, 114, "EXE", function(vm, a, ctx, th) -- obj_search_by_entry(rec, id): the first object of that objentry id (EXE; 0x236 = the player)
		local fight = ctx and ctx.fight
		if a[2] == 0x236 then poke(vm, a[1] + 4, fight and fight.f and BossFight.player(fight, ctx, th) or 0); return end
		local o = search(ctx, function(o) return o.entry == a[2] end)
		poke(vm, a[1] + 4, o and o.handle or 0)
	end },
	{ 1, 292, "EXE", function(vm, a, ctx) -- obj_search_by_unit_arg(rec, n, v): the first object whose unit argument n is v
		local o = search(ctx, function(o) return (o.unit_args[a[2]] or 0) == a[3] end)
		poke(vm, a[1] + 4, o and o.handle or 0)
	end },
	{ 1, 323, "EXE", function(vm, a, ctx) return { select(2, search(ctx, function(o) return o.entry == a[1] end)) } end }, -- obj_count_entry(id) (EXE)
	{ 1, 222, "EXE", function(vm, a, ctx) -- obj_get_entry_id(obj): its objentry row's first word (EXE); a fighter: P_EX100's (DATA 00objentry.bin: 84)
		local o = obj(vm, ctx, a[1])
		return { o and (o.entry or o.proxy and 84) or 0 }
	end },
	{ 1, 28, "EXE", function(vm, a, ctx) -- obj_leave(obj): fades out at once and is gone (glue removes it)
		local o = obj(vm, ctx, a[1])
		if not o then return end
		if not o.left then BossObj.fade(o, 0, 0) end
		o.left = true
	end },
	{ 1, 19, "EXE", function(vm, a, ctx) -- sysobj_fadeout(h, frames) (not after leave)
		local o = by_handle(ctx, a[1])
		if o and not o.left then BossObj.fade(o, 0, b2f(a[2])) end
	end },
	{ 1, 20, "EXE", function(vm, a, ctx) -- sysobj_fadein(h, frames)
		local o = by_handle(ctx, a[1])
		if o and not o.left then BossObj.fade(o, 1, b2f(a[2])) end
	end },
	-- obj_hook(obj, entry, arg): a thread at `entry` that belongs to the object, args (handle[, arg]) (EXE,
	-- EXE); ours runs with the other threads (step_all). Tags carry a serial (hook<entry>#<n>, as spawn's own):
	-- two hooks at one entry keep apart in step_all's results.
	{ 1, 112, "EXE", function(vm, a, ctx, by)
		local h = peek(vm, a[1] + 4)
		local args = { h }
		if a[3] ~= 0 then args[2] = a[3] end
		vm.bdx_hooktag = (vm.bdx_hooktag or 0) + 1
		local th = BdxVM.spawn(vm, a[2], args, "hook" .. a[2] .. "#" .. vm.bdx_hooktag) -- nil over the context cap (it logged)
		if th and by then th.fighter, th.only = by.fighter, by.only end -- (a fighter's thread started it: core/bossparty.lua)
		local o = obj(vm, ctx, a[1])
		if o and th then -- an object has one hook (obj+0xD48): the one before ends (EXE), whichever script it came from
			local was = o.hook_th
			if was and was[2].pc then BdxVM.kill(was[1], was[2]) end
			o.hook_th = { vm, th }
		end
		if th then th.hook_on = h end -- the object it runs on (command_override_top's player, world.lua; Task 5 fix 1)
	end },
	{ 1, 108, "GUESS", function(vm, a, ctx) -- obj_show_part(obj, n) (EXE not read): an event for the glue
		local o = obj(vm, ctx, a[1])
		if o then o.parts_hidden[a[2]] = nil; ev(o, { "part", a[2], true }) end
	end },
	{ 1, 109, "GUESS", function(vm, a, ctx) -- obj_hide_part(obj, n) (EXE not read)
		local o = obj(vm, ctx, a[1])
		if o then o.parts_hidden[a[2]] = true; ev(o, { "part", a[2], false }) end
	end },
	-- obj_disable_collision(obj, group) / obj_reset_collision(obj, group): his collision group shut, given back (BossObj.group_on)
	{ 1, 53, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.shut[a[2]] = true end end },
	{ 1, 54, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.shut[a[2]] = nil end end },
	{ 1, 52, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.shut[a[2]] = false end end }, -- obj_enable_collision(obj, group): on, whatever his motion says
	-- obj_hide(obj) / obj_show(obj): the whole object (the scripts of a boss's weapons: core/bossally.lua); its shadow alone: not drawn here
	{ 1, 133, "GUESS", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.hidden = true end end },
	{ 1, 134, "GUESS", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.hidden = false end end },
	{ 6, 45, "GUESS", function() end },
	{ 1, 318, "EXE", function(vm, a, ctx) -- obj_play_se(obj, id): a sound at the object (id 0x60708: none)
		local o = obj(vm, ctx, a[1])
		if o and a[2] ~= NO_SE and a[2] > 0 and a[2] < 2 ^ 31 then ev(o, { "se", a[2], o.pos.x, o.pos.y, o.pos.z }) end
	end },
	-- obj_voice(obj, cue, prio): the class method +0xA0 of the object, his: EXE (table EXE) -> EXE, the
	-- voice slot. His motions' voice triggers call the same method (EXE cases 0xD / 0xE), so the cue is one of n_roxas. A cue < 0: none (EXE)
	{ 1, 262, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if o and a[2] >= 0 and a[2] < 2 ^ 31 then ev(o, { "voice", a[2], a[3] }) end
	end },
	{ 1, 74, "EXE", function(vm, a, ctx) -- obj_idle(obj): action 0; ours also drops this frame's wishes
		local o = obj(vm, ctx, a[1])
		if o then o.move_req, o.movement = nil, nil; BossObj.idle(o) end -- plan 4 Task 4 fix 1: EXE -> action 0
	end },
	{ 1, 56, "GUESS", function(vm, a, ctx) return { ctx.culled and ctx.culled(obj(vm, ctx, a[1])) and 1 or 0 } end }, -- obj_is_culling(obj): off screen; a server has no screen: 0, or what his own file says (ctx.culled)
	-- obj_is_star(obj): nothing can hurt him now. Only a battle object has the method (+0xB8), Sora's: EXE (Reflect's barrier) -> EXE:
	-- range 27, the frames after a block or in a roll, a scene. ctx.star(handle) = core/bossrun.lua and its glue. Ours: the boss himself 0
	{ 1, 225, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if o and o.star_until and (o.clock or 0) < o.star_until then return { 1 } end -- (an enemy whose script said so: 1,91, core/bdxcall/mob.lua)
		return { b(o and ctx.star and ctx.star(o.handle)) }
	end },
	-- obj_add_hp(obj, n, a3, a4): class method +0xE8. Ours: an event {"hp", handle, n}; the health is the glue's, and whoever takes the event keeps a
	-- fighter at 1 HP or more. Nobody takes it yet: Axel's floor, the one that calls it, asks sheet_hp first, and a fighter has no sheet here (0)
	{ 1, 155, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if o and ctx.boss then ev(ctx.boss, { "hp", o.handle, a[2] }) end
		return { 0 }
	end },
	-- obj_can_decide_command(obj, cmd, target): not read. GUESS (plan 3 Task 5): yes for a fighter still in the fight (his
	-- script asks it on the captured player before it overrides the menu with The End, cmd 672), no for anything else
	{ 1, 221, "GUESS", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		local fight = ctx and ctx.fight
		local id = o and fight and fight.f and BossFight.id_of(fight, o.handle)
		return { b(id ~= nil and BossFight.alive(fight, id) and (not ctx.decides or ctx.decides(id, a[2]))) } -- (decides: a fight of several objects asks the command's own gate too, core/bossrun.lua gated)
	end },
	-- obj_is_damage_motion(obj): a hurt motion plays = motion slot 10..39 (EXE: obj+0x180, the slot
	-- sysobj_motion_id reads, minus 10 < 30; the reflect motions are 140..150, core/bdxcall/battle.lua)
	{ 6, 63, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		return { b(o and BossObj.hurt_now(o)) }
	end },
	-- obj_attach(obj, other, id, flags, a5, a6) (plan 4 Task 7b trace): EXE(obj, other, id, flags):
	-- obj+0x6A0 = other, +0x6A4 = id, +0x6A6 = flags; obj+0x670 (his position) = (0, 0, 0, 1) = now an offset in the
	-- other's frame; flags bit 1 clear -> obj+0x680 (his rotation) zeroed too; action 3 (EXE); a5 != 0 -> a
	-- record at +0x10..0x20 of the attach (a5, a6; Roxas passes 0). The frame he follows = EXE(other, id): id
	-- 0x4002 (Roxas' 16386, DATA script B_EX390.txt:15381 / :15700 / :15938) = the other's +0x808 (its model matrix: place and
	-- facing); 0x4000 = its +0x40 with +0x670; a plain id = that bone (EXE). EXE: his world = offset x
	-- that frame. Ours: o.attach_local = { x, y, z, yaw } in the other's frame (BossObj.follow); a bone id: GUESS (the
	-- other's place, as 0x4002; none in Roxas' script).
	{ 1, 18, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if o then
			o.attach = { peek(vm, a[2] + 4), a[3], a[4], a[5], a[6] }
			o.attach_face, o.attach_turn = nil, nil
			o.attach_local = { 0, 0, 0, 0 } -- flags bit 1 set keeps +0x680: ours 0 too (GUESS-light: none in his script)
			-- plan 4 Task 4 fix 1: EXE(obj, 3): action 3 replaces the fall / fly / hop (its step:
			-- GUESS-light, BossObj.tick: he moves with the other and his own root only); arg 4 bit 0 = it ends by itself
			-- (BossObj.tick, EXE)
			BossObj.hang_on(o) -- fix 2: action 3 is not an air action (no stuck obj_is_air after a detach)
			if on_enemy(ctx, o) then ev(ctx.boss, { "carry", true, a[3], id = BossFight.id_of(ctx.fight, o.handle) }) end
		end
	end },
	-- obj_camera_start(obj, name, other) (plan 4 Task 7b trace): EXE: the name's first 4 chars
	-- packed (little-endian) are looked up as a type 0x16 entry in the object's resource list obj+0x928 (EXE:
	-- KH2's camera motion in his own files); a camera object (class 0xB, EXE) runs it on his frame (obj+0x80),
	-- other = its target (EXE). Roxas: "00" the clash (B_EX390.txt:15691), "80" the take-back (:15372), "10"
	-- The End (:15944), each with the player. Ours: an event, and the name and a count on the other's proxy (BossRun.cams; that fighter's
	-- screen plays it: core/evcam.lua from the gen's cams, cl_boss.lua; a build without them: a GUESS framing)
	{ 1, 157, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		local name = BdxMath.cstr(vm, a[2])
		local q = a[3] ~= 0 and obj(vm, ctx, a[3]) or nil
		if q and not q.proxy then -- (it looks at one of his own bodies, Larxene's Merge: for the one it captures with it, core/bossrun.lua player_cams)
			if o then ev(o, { "camera", name, "held" }) end
			return
		end
		if q then q.cam, q.cam_n, q.cam_room = name, (q.cam_n or 0) + 1, nil end
		if o then ev(o, { "camera", name }) end
	end },
	-- obj_camera_start_global(obj, name): the same without a target (EXE hands EXE a 0), so its frame is the room's own. His script
	-- names no player and captures him right after it: core/bossrun.lua gives it to the one he holds at the frame's end
	{ 1, 164, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if o then ev(o, { "camera", BdxMath.cstr(vm, a[2]), "room" }) end
	end },
	-- obj_texanm_start(obj, script) / _stop: a picture script of his model (EXE): his face
	{ 1, 85, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then BossObj.face(o, a[2], true) end end },
	{ 1, 86, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then BossObj.face(o, a[2], false) end end },
	------------------------------------------------------------------ effects (events for the clients, Task 6)
	-- KH2 hands these to the object's effect manager (obj+0x80, EXE) and answers an effect pointer, 0 for an id
	-- his effect file does not have (core/bossfx.lua). b and c (the last two arguments) go to EXE, not read further
	{ 1, 21, "EXE", function(vm, a, ctx) -- obj_effect_start(obj, id, b, c) -> EXE: unbound (its
		local o = obj(vm, ctx, a[1])                 -- code at EXE passes owner 0)
		return { o and BossFx.start(o, a[2], "start", nil, nil, nil, { a[3], a[4] }) or 0 }
	end },
	{ 1, 22, "EXE", function(vm, a, ctx) -- obj_effect_start_pos(obj, id, pos, b, c) -> EXE
		local o = obj(vm, ctx, a[1])
		if not o then return { 0 } end
		local x, y, z = getv(vm, a[3])
		return { BossFx.start(o, a[2], "pos", x, y, z, { a[4], a[5] }) }
	end },
	{ 1, 87, "EXE", function(vm, a, ctx) -- obj_effect_start_bind(obj, id, b, c) -> EXE
		local o = obj(vm, ctx, a[1])
		return { o and BossFx.start(o, a[2], "bind", nil, nil, nil, { a[3], a[4] }) or 0 }
	end },
	-- obj_effect_start_bind_other(obj, id, other, b, c) -> EXE: obj's own effect file, on the other object
	{ 1, 149, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		return { o and BossFx.start(o, a[2], "bind_other", nil, nil, nil, { peek(vm, a[3] + 4), a[4], a[5] }) or 0 }
	end },
	-- obj_effect_unbind(obj, fx) -> EXE: only one in his live list. Told once (the script of a blade asks every frame)
	{ 1, 169, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		local r = o and o.fx and o.fx[a[2]]
		if r and not r.unbound then r.unbound = true; BossFx.unbind(r); ev(o, { "fx_unbind", a[2], handle = a[2], id = r.id }) end
	end },
	------------------------------------------------------------------ jumps / air (anim fix: armed here, started by the
	-- motion's frame trigger 0: BossObj.arm / take_off; the last argument = the chain: slot + 1 near the top, + 2 on landing)
	-- method_obj_jump(obj, v, slot, blend, chain): v: y as obj_sysjump's h, x, z = direction, w = speed (EXE)
	{ 1, 55, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if not o then return end
		local x, y, z, w = clean(vm, a[2])
		BossObj.arm(o, "jump", x, y, z, w)
		BossObj.motion_start(o, a[3], b2f(a[4]), 0)
		if a[5] ~= 0 then BossObj.chain(o, a[3]) end
	end },
	-- obj_jump_direct(obj, v): his action's +0x18 with v, at once, no motion: every action has EXE there, the jump into the fall (BossObj.jump).
	-- Axel's break-out: v = (0, 0, 0), so his fly ends and he falls from where he is
	{ 1, 227, "EXE", function(vm, a, ctx)
		local x, y, z, w = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if o then BossObj.jump(o, x, y, z, w) end
	end },
	-- obj_hop(obj, v, k1, k2, slot, blend, chain): the hop's physics from the exe (BossObj.hop, Task 6 carry 1)
	{ 1, 156, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if not o then return end
		local x, y, z, w = clean(vm, a[2])
		BossObj.arm(o, "hop", x, y, z, w, b2f(a[3]), b2f(a[4]))
		BossObj.motion_start(o, a[5], b2f(a[6]), 0)
		if a[7] ~= 0 then BossObj.chain(o, a[5]) end
	end },
	{ 1, 168, "EXE", function(vm, a, ctx) -- obj_flyjump(obj, v, slot, blend, chain) (EXE)
		local o = obj(vm, ctx, a[1])
		if not o then return end
		local x, y, z, w = clean(vm, a[2])
		BossObj.arm(o, "flyjump", x, y, z, w)
		BossObj.motion_start(o, a[3], b2f(a[4]), 0)
		if a[5] ~= 0 then BossObj.chain(o, a[3]) end
	end },
	{ 1, 128, "EXE", function(vm, a, ctx) -- obj_sysjump(obj, h): the action's +0x20 (plan 4 Task 4: the
		local o = obj(vm, ctx, a[1])                      -- fall action 1, BossObj.sysjump)
		if o then BossObj.sysjump(o, b2f(a[2])) end
	end },
	{ 1, 58, "EXE", function(vm, a, ctx) -- obj_fly(obj, v, k): the fly action 5 (plan 4 Task 4 fix 1)
		local o = obj(vm, ctx, a[1])
		if o then
			local x, y, z, w = clean(vm, a[2])
			BossObj.fly(o, x, y, z, w, b2f(a[3]))
		end
	end },
	-- obj_hover(obj, v, k) (EXE): obj+0x20 = unit(v.xyz) x v.w, obj+0x108 = k, action 6. Its step is the fly's (EXE -> action 5's: steered with a = d = k, no gravity), but its
	-- flags (0x100) have neither the air bit nor the fly bit: he counts as standing. DATA: Saix's claymore gives it to the player who has taken it, v.w 0 speed, k 0.7.
	-- Ours: o.hover = { k, vy }, for whoever moves a held fighter; an object that is not held stands as in action 0
	{ 1, 73, "EXE", function(vm, a, ctx)
		local x, y, z, w = clean(vm, a[2])
		local o = obj(vm, ctx, a[1])
		if not o then return end
		BossObj.idle(o)
		local l = math.sqrt(x * x + y * y + z * z)
		local s = l > 0 and w / l or 0
		o.vel, o.hover = { x * s, z * s }, { k = b2f(a[3]), vy = y * s }
	end },
	{ 1, 102, "EXE", function(vm, a, ctx) -- obj_detach(obj) -> EXE (its inside not read): ours ends
		local o = obj(vm, ctx, a[1])                   -- o.attach (plan 4 Task 4 fix 1)
		if o then let_go(ctx, o) end
	end },
	-- obj_is_attach(obj) (EXE: obj+0x6A0). A player on an enemy, by an attach that ends by itself (flags bit 0): over when that enemy's own motion has no range 13 any more
	-- (EXE; BossObj.begin does it for one that hangs on somebody else's captured motion)
	{ 1, 161, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		if o and on_enemy(ctx, o) and band(o.attach[3] or 0, 1) ~= 0 and not BossObj.range_on(ctx.boss.motion, 13) then let_go(ctx, o) end
		return { b(o and o.attach) }
	end },
	{ 1, 57, "EXE", function(vm, a, ctx) -- obj_is_jump(obj): an air action (its flag bit 0)
		local o = obj(vm, ctx, a[1])
		return one(b(o and o.air))
	end },
	{ 1, 60, "EXE", function(vm, a, ctx) -- obj_is_air(obj): BossObj.is_air; a free fighter: as the glue says (core/bossrun.lua o.air)
		local o = obj(vm, ctx, a[1])
		return { b(o and (BossObj.is_air(o) or o.airborne ~= nil and not o.capture and o.airborne())) }
	end },
	{ 1, 124, "EXE", function(vm, a, ctx) return { 0 } end }, -- obj_is_entry_fly(obj) (EXE, objentry +0x48 bit 3): no boss of ours; an enemy: core/bdxcall/mob.lua
	{ 1, 119, "GUESS", function(vm, a, ctx) return { 0 } end }, -- obj_check_step(obj, v, a, b): no step (EXE)
	-- obj_move_to_space(obj, r, flag) (plan 4 Task 7b trace): EXE: a body sphere grown in steps
	-- (EXE) up to r through the collision (EXE), the place it is pushed to kept; set only when one was
	-- found (EXE). Roxas: the take-back, r 250 cm, flag 0 (B_EX390.txt:15325). Ours: world.space(o, r) -> x, y, z
	-- (GUESS-light, core/ring.lua: the ring's wall and the map's walls r away); none = no move
	{ 1, 220, "EXE", function(vm, a, ctx)
		local o = obj(vm, ctx, a[1])
		local w = ctx and ctx.world
		if not (o and w and w.space) then return end
		local x, y, z = w.space(o, b2f(a[2]))
		if x then o.pos.x, o.pos.y, o.pos.z = x, y, z; pin(o) end
	end },
}

M.DEFS = DEFS

function M.install(BdxCall)
	for _, d in ipairs(DEFS) do BdxCall.register("obj", d[1], d[2], d[4], d[3]) end
end

if not include then M.install(require("kh2sora.core.bdxcall")) end

return M
