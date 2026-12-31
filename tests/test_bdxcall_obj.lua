-- Engine calls of the groups obj / sysobj / act (core/bdxcall/obj.lua) on a BossObj, with hand-made callbacks.
-- Meanings from the PC exe (set 1 trap table, our notes section 5).
local check = require("lib.check")
local A = require("lib.bdxasm")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
local BdxObj = require("kh2sora.core.bdxcall.obj")
local BossObj = require("kh2sora.core.bossobj")

local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke
local EPS = 1e-5
local W = BdxVM.WORK

local NAMES = {}
for set, ids in pairs(BdxVM.CALLS) do for id, d in pairs(ids) do NAMES[d.name] = { set, id } end end

-- callbacks: each takes the object record address (pop.sp 0) and marks work words
local SRC = {
	"start", { "ret" },
	"cb", { "pop.sp", 0 }, { "push.d.sp", 0 }, { "pop.wp", 104 }, { "push", 1 }, { "pop.wp", 100 }, { "halt" },
	{ "push", 2 }, { "pop.wp", 100 }, { "ret" },
	"cb2", { "pop.sp", 0 }, { "push", 7 }, { "pop.wp", 116 }, { "halt" }, { "ret" },
	"on_start", { "pop.sp", 0 }, { "push", 1 }, { "pop.wp", 108 }, { "ret" },
	"on_end", { "pop.sp", 0 }, { "push", 1 }, { "pop.wp", 112 }, { "ret" },
	-- Fix round 1 (Task 5): an act that starts another and then queues a third, back to back, as Roxas' decision acts do
	-- (DATA script L34285 / L32976: act_start slide_duelbaut_a, act_push atk_duelbaut_a); then a mark, then a halt
	"starter", { "pop.sp", 0 }, { "push.wp", 0x400 }, { "push.wp", 0x220 }, { "syscall", 1, 8 },
	{ "push.wp", 0x400 }, { "push.wp", 0x200 }, { "syscall", 1, 9 },
	{ "push", 5 }, { "pop.wp", 120 }, { "halt" }, { "push", 6 }, { "pop.wp", 120 }, { "ret" },
	-- boss fix wave B6: an on_end that starts another act (re-entry into the act machine while the old act ends);
	-- counts its runs in W+124
	"end_starts", { "pop.sp", 0 }, { "push.d.wp", 124 }, { "push", 1 }, { "add" }, { "pop.wp", 124 },
	{ "push.wp", 0x400 }, { "push.wp", 0x220 }, { "syscall", 1, 8 }, { "ret" },
}
local OBJ, T = W + 0x400, W + 0x1000 -- the script's object record, the act table
local NM = { idle = W + 0x200, a = W + 0x210, b = W + 0x220, dead = W + 0x230 }

local function str(vm, addr, s)
	s = s .. "\0"
	while #s % 4 ~= 0 do s = s .. "\0" end
	for i = 1, #s, 4 do
		local b1, b2, b3, b4 = s:byte(i, i + 3)
		poke(vm, addr + i - 1, b1 + 256 * b2 + 65536 * b3 + 16777216 * b4)
	end
end

local function setup(def)
	local bytes, labels = A.asm(SRC, { work = 0x2000 })
	local log = {}
	local vm = BdxVM.new(BdxVM.load(bytes), {}, function(l) log[#log + 1] = l end)
	local o = BossObj.new(def or {})
	poke(vm, OBJ + 4, o.handle)
	for k, a in pairs(NM) do str(vm, a, k) end
	local ctx = { boss = o, world = {}, fight = {} }
	return vm, o, ctx, labels, log
end
local function call(vm, ctx, name, args)
	local sid = assert(NAMES[name], name)
	local r = assert(BdxCall.get(sid[1], sid[2]), "not registered: " .. name)
	return r.fn(vm, args, ctx, { tag = "t" }) or {}
end
local function add(vm, ctx, name, prio, flags, entry, on_end, on_start)
	call(vm, ctx, "trap_act_table_add", { T, NM[name], prio + flags * 65536, entry, on_end or 0, 0, 0, 0, 0, 0,
		on_start or 0, 0 })
end
local function setv(vm, a, x, y, z, w)
	poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w or 0))
end
local function getv(vm, a) return b2f(peek(vm, a)), b2f(peek(vm, a + 4)), b2f(peek(vm, a + 8)), b2f(peek(vm, a + 12)) end
local function has(log, s) for _, l in ipairs(log) do if l == s then return true end end return false end

check.run("act_table_add then obj_act_start runs that act's callback as a context", function()
	local vm, o, ctx, L, log = setup()
	call(vm, ctx, "trap_act_table_init", { T })
	add(vm, ctx, "idle", 100, 0, L.cb)
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.idle })
	check.eq(has(log, "ACT start idle"), true, "log line")
	check.eq(o.act, "idle")
	check.eq(peek(vm, W + 100), 0, "not run before the object's update")
	BossObj.update(o, 1)
	check.eq(peek(vm, W + 100), 1, "ran to its halt")
	check.eq(peek(vm, W + 104), OBJ, "its argument is the object record")
	check.eq(#vm.threads, 0, "the act thread is the object's, not step_all's")
end)

check.run("obj_is_act_exec true until the callback ends", function()
	local vm, o, ctx, L = setup()
	call(vm, ctx, "trap_act_table_init", { T })
	add(vm, ctx, "idle", 100, 0, L.cb)
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	check.eq(call(vm, ctx, "trap_obj_is_act_exec", { OBJ })[1], 0, "none yet")
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.idle })
	check.eq(call(vm, ctx, "trap_obj_is_act_exec", { OBJ })[1], 1)
	BossObj.update(o, 1)
	check.eq(call(vm, ctx, "trap_obj_is_act_exec", { OBJ })[1], 1, "halted, still running")
	BossObj.update(o, 1)
	check.eq(peek(vm, W + 100), 2)
	check.eq(call(vm, ctx, "trap_obj_is_act_exec", { OBJ })[1], 0, "ended")
	check.eq(o.act, nil)
end)

check.run("act_push waits for the current act; on_start / on_end run at once", function()
	local vm, o, ctx, L, log = setup()
	call(vm, ctx, "trap_act_table_init", { T })
	add(vm, ctx, "a", 100, 1, L.cb2, L.on_end, L.on_start)
	add(vm, ctx, "b", 100, 1, L.cb)
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.a })
	check.eq(peek(vm, W + 108), 1, "on_start ran")
	call(vm, ctx, "trap_obj_act_push", { OBJ, NM.b })
	BossObj.update(o, 1)
	check.eq(peek(vm, W + 116), 7, "a ran")
	check.eq(o.act, "a", "b waits")
	check.eq(peek(vm, W + 112), 0)
	BossObj.update(o, 1)
	check.eq(peek(vm, W + 112), 1, "on_end ran when a ended")
	check.eq(o.act, "b", "b started in the same frame")
	check.eq(peek(vm, W + 100), 1, "and ran")
	check.eq(has(log, "ACT start b"), true)
end)

check.run("Fix round 1: an act that starts another goes on to its halt: its act_push lands (EXE)", function()
	local vm, o, ctx, L = setup()
	vm.calls = BdxCall.table(ctx)
	call(vm, ctx, "trap_act_table_init", { T })
	add(vm, ctx, "a", 100, 1, L.starter)
	add(vm, ctx, "b", 100, 1, L.cb2)
	add(vm, ctx, "idle", 100, 1, L.cb)
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.a })
	local old = o.act_th
	BossObj.update(o, 1)
	check.eq(peek(vm, W + 120), 5, "the killed act ran on to its halt")
	check.eq(o.act, "b", "b replaced a")
	check.eq(#o.act_queue, 1, "the push after the start landed")
	check.eq(o.act_queue[1] and o.act_queue[1].name, "idle")
	check.eq(old.pc, nil, "the old context ended at its halt, never resumed")
	check.eq(old.released, true, "and its frame was freed then")
	check.eq(o.act_th ~= old and o.act_th.slot ~= old.slot, true, "b's frame is not a's (a was still running when b started)")
	BossObj.update(o, 1)
	check.eq(peek(vm, W + 120), 5, "a never ran again")
end)

check.run("a locked act (flags & 2) refuses act_start; flags & 1 clear waits in the air", function()
	local vm, o, ctx, L = setup()
	call(vm, ctx, "trap_act_table_init", { T })
	add(vm, ctx, "dead", 300, 3, L.cb2)
	add(vm, ctx, "idle", 100, 0, L.cb)
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.dead })
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.idle })
	check.eq(o.act, "dead")
	-- a waiting act does not run while the object is in the air
	local vm2, o2, ctx2, L2 = setup()
	call(vm2, ctx2, "trap_act_table_init", { T })
	add(vm2, ctx2, "idle", 100, 0, L2.cb)
	call(vm2, ctx2, "trap_obj_set_act_table", { OBJ, T })
	call(vm2, ctx2, "trap_obj_act_start", { OBJ, NM.idle })
	o2.air = true
	BossObj.update(o2, 1)
	check.eq(peek(vm2, W + 100), 0, "waited")
	o2.air = false
	BossObj.update(o2, 1)
	check.eq(peek(vm2, W + 100), 1, "ran once on the ground")
end)

check.run("act_table_add writes KH2's 32-byte row into script memory", function()
	local vm, _, ctx, L = setup()
	call(vm, ctx, "trap_act_table_init", { T })
	add(vm, ctx, "a", 300, 1, L.cb2, L.on_end, L.on_start)
	check.eq(peek(vm, T), NM.a, "name")
	check.eq(peek(vm, T + 4), 0x0001012C, "priority | flags << 16")
	check.eq(peek(vm, T + 8), L.cb2 + L.on_end * 65536, "entry, on_end")
	check.eq(peek(vm, T + 20), L.on_start * 65536, "a10, on_start")
	add(vm, ctx, "a", 100, 0, L.cb) -- same name: the same row
	check.eq(peek(vm, T + 32), 0, "no second row")
end)

check.run("obj_pos returns a vector that obj_set_pos changed", function()
	local vm, o, ctx = setup()
	local V = W + 0x800
	setv(vm, V, 10, -20, 30, 0)
	call(vm, ctx, "trap_obj_set_pos", { OBJ, V })
	check.near(o.pos.y, -20, EPS)
	local r = call(vm, ctx, "trap_obj_pos", { OBJ })
	check.eq(r[1], BdxVM.SCRATCH + 16 * 5, "the shared object vector")
	local x, y, z, w = getv(vm, r[1])
	check.near(x, 10, EPS); check.near(y, -20, EPS); check.near(z, 30, EPS); check.near(w, 1, EPS)
	local d = call(vm, ctx, "trap_obj_dir", { OBJ })
	check.eq(d[1], r[1], "obj_dir answers in the same vector")
end)

check.run("Task 7: obj_set_pos / obj_reset_pos mark a warp (the glue draws the jump without interpolation)", function()
	local vm, o, ctx = setup()
	local V = W + 0x800
	setv(vm, V, 10, -20, 30, 0)
	check.eq(o.warped, nil)
	call(vm, ctx, "trap_obj_set_pos", { OBJ, V })
	check.eq(o.warped, true)
	o.warped = nil
	call(vm, ctx, "trap_obj_reset_pos", { OBJ, V })
	check.eq(o.warped, true)
end)

check.run("check_flag after set_flag / reset_flag", function()
	local vm, _, ctx = setup()
	call(vm, ctx, "trap_obj_set_flag", { OBJ, 5 })
	check.eq(call(vm, ctx, "trap_obj_check_flag", { OBJ, 5 })[1], 1)
	check.eq(call(vm, ctx, "trap_obj_check_flag", { OBJ, 6 })[1], 0)
	call(vm, ctx, "trap_obj_reset_flag", { OBJ, 5 })
	check.eq(call(vm, ctx, "trap_obj_check_flag", { OBJ, 5 })[1], 0)
	-- KH2: reset_flag does nothing while flag 19 or 28 is set
	call(vm, ctx, "trap_obj_set_flag", { OBJ, 5 }); call(vm, ctx, "trap_obj_set_flag", { OBJ, 19 })
	call(vm, ctx, "trap_obj_reset_flag", { OBJ, 5 })
	check.eq(call(vm, ctx, "trap_obj_check_flag", { OBJ, 5 })[1], 1, "kept")
	call(vm, ctx, "trap_obj_exec_land", { OBJ })
	check.eq(call(vm, ctx, "trap_obj_check_flag", { OBJ, 27 })[1], 1, "exec_land = flag 27")
end)

check.run("motion calls: motion_is_end after len GFR, id, length, time", function()
	local vm, o, ctx = setup({ motions = { [5] = { len = 10, loop_top = 0 }, [6] = { len = 33 } } })
	call(vm, ctx, "trap_sysobj_motion_start", { o.handle, 5, f2b(0) })
	check.eq(call(vm, ctx, "trap_sysobj_motion_id", { o.handle })[1], 5)
	check.near(b2f(call(vm, ctx, "trap_obj_motion_get_length", { OBJ, -1 })[1]), 10, EPS)
	check.near(b2f(call(vm, ctx, "trap_obj_motion_get_length", { OBJ, 6 })[1]), 33, EPS)
	local first
	for f = 1, 10 do
		BossObj.update(o, 1)
		if call(vm, ctx, "trap_sysobj_motion_is_end", { o.handle })[1] == 1 and not first then first = f end
	end
	check.eq(first, 9)
	check.near(b2f(call(vm, ctx, "trap_obj_motion_get_time", { OBJ })[1]), 2, EPS, "wrapped to 0, then 0 -> 2")
end)

check.run("set_dir / turn_dir clamp to the traced turn speed", function()
	local vm, o, ctx = setup()
	local V = W + 0x800
	setv(vm, V, 0, 0, 1)
	call(vm, ctx, "trap_obj_set_dir", { OBJ, V })
	setv(vm, V, 1, 0, 0)
	check.eq(call(vm, ctx, "trap_obj_turn_dir", { OBJ, V, f2b(0.25) })[1], 1)
	local x, y, z, w = getv(vm, call(vm, ctx, "trap_obj_dir", { OBJ })[1])
	check.near(w, 0.5, EPS, "yaw 0.25 x 2")
	check.near(x, math.sin(0.5), EPS); check.near(y, 0, EPS); check.near(z, math.cos(0.5), EPS)
	for _ = 1, 3 do call(vm, ctx, "trap_obj_turn_dir", { OBJ, V, f2b(0.25) }) end
	check.eq(call(vm, ctx, "trap_obj_turn_dir", { OBJ, V, f2b(0.25) })[1], 0, "reached")
	check.near(o.dir, math.pi / 2, EPS)
end)

check.run("unit_arg answers the spawn argument; a record with another handle is not the boss", function()
	local vm, _, ctx = setup({ unit_args = { [2] = 1 } })
	check.eq(call(vm, ctx, "trap_obj_unit_arg", { OBJ, 2 })[1], 1)
	check.eq(call(vm, ctx, "trap_obj_unit_arg", { OBJ, 1 })[1], 0)
	poke(vm, W + 0x500 + 4, 12345)
	check.eq(call(vm, ctx, "trap_obj_unit_arg", { W + 0x500, 2 })[1], 0)
end)

check.run("every obj / sysobj / act call of Roxas is registered with a source tag", function()
	check.eq(#BdxObj.DEFS, 109, "83 of Roxas + check_flag + obj_detach (plan 4 Task 4 fix 1) + hide, show, hide_shadow (his weapons) + Axel: disable_, reset_collision, add_hp, jump_direct, camera_start_global, texanm_start, _stop, sysobj_party + the Nobodies: obj_is_attach, pattern_reset + the four members: set_rot, enable_collision, hover, set_pos_trans, set_unit_arg, is_dead, is_sora + several bodies: obj_search_by_entry, _by_unit_arg, obj_get_entry_id, obj_count_entry")
	for _, d in ipairs(BdxObj.DEFS) do
		local r = BdxCall.get(d[1], d[2])
		local name = BdxVM.CALLS[d[1]][d[2]].name
		check.eq(r ~= nil, true, name)
		check.eq(name:match("_obj_") ~= nil or name:match("^trap_sysobj_") ~= nil or name:match("^trap_act_") ~= nil, true, name)
		check.eq(r.tag == "GUESS" or r.tag:find(check.EXE) ~= nil, true, name .. " tag " .. r.tag)
	end
end)

check.run("install after reset registers the calls again", function()
	BdxCall.reset()
	check.eq(BdxCall.get(1, 8), nil)
	BdxObj.install(BdxCall)
	check.eq(BdxCall.get(1, 8) ~= nil, true)
end)

-- Task 0 item 4 (plan 3): two obj_hook threads at one entry get their own tags (step_all's result keys stay apart)
check.run("obj_hook tags are serial", function()
	local vm, o, ctx, L = setup()
	-- two objects: each keeps its own (one object has one hook alone, the test below)
	call(vm, ctx, "trap_obj_hook", { OBJ, L.cb2, 0 })
	o.hook_th = nil -- (as another object's)
	call(vm, ctx, "trap_obj_hook", { OBJ, L.cb2, 5 })
	local n = #vm.threads
	check.eq(vm.threads[n - 1].tag ~= vm.threads[n].tag, true, vm.threads[n].tag)
	check.eq(vm.threads[n].tag:match("^hook" .. L.cb2 .. "#%d+$") ~= nil, true, vm.threads[n].tag)
	local res = BdxVM.step_all(vm, 100)
	check.eq(res[vm.threads[n - 1].tag], "yield"); check.eq(res[vm.threads[n].tag], "yield")
	vm.max_ctx = vm.nctx - #vm.free -- full: refused quietly (one cap line from the VM)
	call(vm, ctx, "trap_obj_hook", { OBJ, L.cb2, 0 })
	check.eq(#vm.threads, n)
end)

-- org4 S: obj+0xD48 is one word; what stood there is ended before the new one goes in (EXE)
check.run("obj_hook: the new hook of an object ends its old one; one that is refused leaves it alone", function()
	local vm, o, ctx, L = setup()
	local n0 = #vm.threads
	call(vm, ctx, "trap_obj_hook", { OBJ, L.cb2, 0 })
	local first = o.hook_th[2]
	call(vm, ctx, "trap_obj_hook", { OBJ, L.cb2, 5 })
	check.eq(first.pc, nil); check.eq(o.hook_th[2] ~= first, true)
	BdxVM.step_all(vm, 100); check.eq(#vm.threads, n0 + 1)
	vm.max_ctx = vm.nctx - #vm.free
	local second = o.hook_th[2]
	call(vm, ctx, "trap_obj_hook", { OBJ, L.cb2, 0 })
	check.eq(o.hook_th[2], second); check.eq(second.pc ~= nil, true)
end)

-- Task 0 item 2: an act cannot start over the context cap: no error, the act stays as it was
check.run("act_start over the context cap: refused without an error", function()
	local vm, o, ctx, L, log = setup()
	call(vm, ctx, "trap_act_table_init", { T })
	add(vm, ctx, "idle", 100, 0, L.cb, L.on_end, L.on_start)
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	vm.max_ctx = vm.nctx - #vm.free
	local ok = pcall(call, vm, ctx, "trap_obj_act_start", { OBJ, NM.idle })
	check.eq(ok, true)
	check.eq(o.act, nil)
	BossObj.update(o, 1)
end)

-- Task 0 item 6a (plan 3): the act machine's interrupt below priority 300 (EXE): with
-- obj+0x6C8 bit 1 a hurt motion (slots 10..39) or a reflect motion (140..150) stops the act for the frame; with bit 3,
-- motion slot 50 does. Which of the bits Roxas' object has is not traced: def.btl_bits, default 0 (no interrupt).
check.run("act interrupt below priority 300 while a hurt / reflect motion plays", function()
	local function go(bits, prio, slot)
		local vm, o, ctx, L = setup({ btl_bits = bits })
		call(vm, ctx, "trap_act_table_init", { T })
		add(vm, ctx, "idle", prio, 1, L.cb)
		call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
		call(vm, ctx, "trap_obj_act_start", { OBJ, NM.idle })
		BossObj.motion_start(o, slot, 0)
		BossObj.update(o, 1)
		return peek(vm, W + 100)
	end
	check.eq(go(2, 100, 15), 0, "bit 1, hurt motion: stopped")
	check.eq(go(2, 100, 145), 0, "bit 1, reflect motion: stopped")
	check.eq(go(2, 100, 0), 1, "bit 1, a normal motion: runs")
	check.eq(go(2, 300, 15), 1, "priority 300: runs")
	check.eq(go(8, 100, 50), 0, "bit 3, slot 50: stopped")
	check.eq(go(8, 100, 15), 1, "bit 3 alone, hurt motion: runs")
	check.eq(go(0, 100, 15), 1, "no bits (the default): runs")
	check.eq(BossObj.interrupts(BossObj.new({ btl_bits = 2, motions = {} })), false, "no motion yet")
end)

-- Task 0 item 6a: a hit runs the current act's damage callback (EXE: the act row's 16-bit at +0x10 =
-- act_table_add argument 8) at once, with (object, the hit's damage record); not while the act waits
SRC[#SRC + 1] = "cbhit"
for _, ins in ipairs({ { "pop.sp", 4 }, { "pop.sp", 0 }, { "push.d.sp", 0 }, { "pop.wp", 120 }, { "push.d.sp", 4 },
	{ "pop.wp", 124 }, { "ret" } }) do SRC[#SRC + 1] = ins end
check.run("a hit runs the act's damage callback (act_table_add argument 8)", function()
	local vm, o, ctx, L = setup()
	call(vm, ctx, "trap_act_table_init", { T })
	call(vm, ctx, "trap_act_table_add", { T, NM.idle, 100 + 1 * 65536, L.cb, 0, 0, 0, L.cbhit, 0, 0, 0, 0 })
	call(vm, ctx, "trap_act_table_add", { T, NM.a, 100, L.cb, 0, 0, 0, L.cbhit, 0, 0, 0, 0 }) -- flags 0: waits
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.a })
	BossObj.on_hit(o, 0x3330000)
	check.eq(peek(vm, W + 120), 0, "the act still waits: no callback")
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.idle })
	BossObj.on_hit(o, 0x3330000)
	check.eq(peek(vm, W + 120), OBJ, "its first argument: the object record")
	check.eq(peek(vm, W + 124), 0x3330000, "its second: the damage record")
	local live = BdxVM.live(vm)
	BossObj.on_hit(BossObj.new({}), 1) -- no act table: nothing
	check.eq(BdxVM.live(vm), live, "no context left behind")
end)

-- Task 6 carry 1: obj_hop's vertical motion reaches obj_get_wish_movement, as KH2's mover writes it (EXE:
-- obj+0xA28 = the frame's summed movement x 1/frametime; the hop action EXE). Roxas' atk_charge
-- (DATA script L10503 / L10571) hops with v (0, 350, 0, 1), k1 15, k2 0.01 and waits for wish y > 0 (KH2 y down: the
-- fall after the top). Before: wish y stayed 0 and he waited for ever.
check.run("Task 6: obj_hop wish movement y < 0 rising, > 0 after the top; he lands back on the floor", function()
	local vm, o, ctx = setup({ motions = { [203] = { len = 30, ft = { { 0, 0, {} } } } } }) -- frame trigger 0 = the take-off
	local V = W + 0x1800
	setv(vm, V, 0, 350, 0, 1)
	call(vm, ctx, "trap_obj_hop", { OBJ, V, f2b(15), f2b(0.01), 203, f2b(0), 1 })
	check.eq(call(vm, ctx, "trap_obj_is_jump", { OBJ })[1], 1, "in the air")
	local first_down, top, landed = nil, 0, nil
	for f = 1, 60 do
		BossObj.tick(o, 1)
		local r = call(vm, ctx, "trap_obj_get_wish_movement", { OBJ })
		local _, y = getv(vm, r[1])
		if f == 1 then check.eq(y < 0, true, "frame 1 rises (y < 0), got " .. y) end
		if y > 0 and not first_down then first_down = f end
		top = math.min(top, o.pos.y)
		if not o.air and not landed then landed = f end
	end
	check.eq(first_down ~= nil and first_down >= 14 and first_down <= 17, true, "y > 0 near the top (15 GFR): " .. tostring(first_down))
	check.eq(top < -300 and top > -400, true, "about 350 cm up (KH2 y down): " .. top)
	check.eq(landed ~= nil and landed >= 34 and landed <= 38, true, "lands: 15 GFR up, down at most 16 cm a GFR (obj+0x138): " .. tostring(landed))
	check.near(o.pos.y, 0, EPS, "back on the floor")
	local r = call(vm, ctx, "trap_obj_get_wish_movement", { OBJ })
	local _, y = getv(vm, r[1])
	check.near(y, 0, EPS, "on the ground again: no vertical wish (ground action GUESS)")
end)

-- boss fix wave B6: end_act (EXE) lets go of the act (act_th / act_row) BEFORE its on_end runs, so an on_end
-- that starts another act does not end the same act again (before: on_end ran again and again, a recursion)
check.run("B6: an on_end that starts another act runs once; the new act stands", function()
	local vm, o, ctx, L, log = setup()
	vm.calls = BdxCall.table(ctx) -- the script's own act_start reaches this object
	call(vm, ctx, "trap_act_table_init", { T })
	add(vm, ctx, "a", 100, 1, L.cb2, L.end_starts)
	add(vm, ctx, "b", 100, 1, L.cb2)
	add(vm, ctx, "idle", 100, 1, L.cb2)
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	call(vm, ctx, "trap_obj_act_start", { OBJ, NM.a })
	check.eq(o.act, "a")
	local ok, err = pcall(call, vm, ctx, "trap_obj_act_start", { OBJ, NM.idle })
	check.eq(ok, true, tostring(err))
	check.eq(peek(vm, W + 124), 1, "a's on_end once: " .. table.concat(log, " | "))
	check.eq(o.act, "idle", "the outer start wins (it began after a's on_end)")
	check.eq(o.act_th ~= nil, true)
end)

check.run("plan 4 Task 4 fix 2: obj_attach mid-fall clears the fall and the air (EXE -> action 3), so a detach is not stuck", function()
	local Ring = require("kh2sora.core.ring")
	local vm, o, ctx = setup({ motions = { [4] = { len = 38, loop_top = 14 } } })
	o.pos.y = -0.4
	BossObj.sysjump(o, 0)
	poke(vm, W + 0x600 + 4, 77)
	call(vm, ctx, "trap_obj_attach", { OBJ, W + 0x600, 16386, 1, 0, 0 })
	check.eq(o.fall, nil); check.eq(o.air, false, "air cleared")
	o.attach = nil -- detached
	BossObj.tick(o, 1, Ring.world({ x = 0, y = 0, z = 0, r = 900 }))
	check.near(o.pos.y, 0, 1e-6, "back on the floor")
end)

check.run("plan 5 Task 7: obj_play_se / obj_voice become the records se / voice (ops 15 / 16)", function()
	local Net = require("kh2sora.core.bossfxnet")
	local vm, o, ctx = setup()
	o.pos.x, o.pos.y, o.pos.z = 10, -20, 30
	call(vm, ctx, "trap_obj_play_se", { OBJ, 393084 })
	call(vm, ctx, "trap_obj_play_se", { OBJ, 0x60708 }) -- none (EXE)
	call(vm, ctx, "trap_obj_play_se", { OBJ, 0xFFFFFFFF }); call(vm, ctx, "trap_obj_play_se", { OBJ, 0 }) -- no sound (EXE)
	call(vm, ctx, "trap_obj_voice", { OBJ, 9, 5 })
	call(vm, ctx, "trap_obj_voice", { OBJ, 0xFFFFFFFF, 5 }); call(vm, ctx, "trap_obj_voice", { OBJ, -1, 5 }) -- no cue (EXE)
	local recs = {}
	for _, e in ipairs(BossObj.drain(o)) do recs[#recs + 1] = Net.record(e, 7, BossObj.FX0) end
	check.eq(#recs, 2)
	check.eq(recs[1].op, 15); check.eq(recs[1].id, 393084); check.eq(recs[1].x, 10); check.eq(recs[1].y, -20); check.eq(recs[1].z, 30)
	check.eq(recs[2].op, 16); check.eq(recs[2].cue, 9); check.eq(recs[2].prio, 5)
end)

-- plan 5 Task 2: the five effect calls through core/bossfx.lua, with a made-up element table
check.run("obj_effect_start / _pos / _bind / _bind_other / _unbind: a handle for an id of his table, else 0", function()
	local fx = { el = { [7] = { loop = true, total = 30, tail = 24 } } }
	local vm, o, ctx = setup({ fx = fx })
	local V, OTHER = W + 0x620, W + 0x640
	setv(vm, V, 1, 2, 3, 1)
	poke(vm, OTHER + 4, 77)
	local function all(id)
		return { call(vm, ctx, "trap_obj_effect_start", { OBJ, id, 8, 9 })[1],
			call(vm, ctx, "trap_obj_effect_start_pos", { OBJ, id, V, 8, 9 })[1],
			call(vm, ctx, "trap_obj_effect_start_bind", { OBJ, id, 8, 9 })[1],
			call(vm, ctx, "trap_obj_effect_start_bind_other", { OBJ, id, OTHER, 8, 9 })[1] }
	end
	for _, h in ipairs(all(6)) do check.eq(h, 0) end
	check.eq(#o.events, 0)
	local want = { "fx 7 8 9", "fx_pos 7 1 2 3 8 9", "fx_bind 7 8 9", "fx_bind_other 7 77 8 9" }
	for i, h in ipairs(all(7)) do
		local e = o.events[i]
		check.eq(h, BossObj.FX0 + 16 * i); check.eq(e.handle, h); check.eq(e.id, 7)
		check.eq(table.concat(e, " "), want[i])
	end
	o.def.fx = nil -- KH2: obj+0x80 == 0 (EXE)
	for _, h in ipairs(all(7)) do check.eq(h, 0) end
end)

check.run("obj_apply_bone_matrix with 0x4000 (the object itself): +x his left, +z his back (EXE)", function()
	local vm, o, ctx, _, log = setup({ pos = { 1000, -5, 2000 } })
	local V = W + 0x620
	local function at(bone, yaw, x, y, z)
		BossObj.set_yaw(o, yaw)
		setv(vm, V, x, y, z, 1)
		return getv(vm, call(vm, ctx, "trap_obj_apply_bone_matrix", { OBJ, bone, V })[1])
	end
	local x, y, z = at(0x4000, 0, 300, -200, 50)
	check.near(x, 700, EPS); check.near(y, -205, EPS); check.near(z, 1950, EPS)
	x, y, z = at(0x4000, math.pi / 2, 300, -200, 50)
	check.near(x, 950, EPS); check.near(z, 2300, EPS)
	check.eq(#log, 0, "0x4000 is no guess")
	-- a real bone: its own matrix counts (no skeleton here), as before; one line a fight says so
	x, y, z = at(2, 0, 300, 0, 50)
	check.near(x, 1300, EPS); check.near(z, 2050, EPS)
	at(2, 0, 1, 1, 1)
	check.eq(#log, 1); check.eq(log[1], "BDX guess trap_obj_apply_bone_matrix")
end)

check.run("obj_disable_collision / obj_reset_collision (1,53 / 1,54): that object's group, until it is given back (EXE)", function()
	local vm, o, ctx = setup({ groups0 = 0x100001 }) -- groups 0, 20
	local other = BossObj.new({ handle = 77, groups0 = 0x100001 })
	ctx.world.obj = function(h) return h == 77 and other or nil end
	poke(vm, W + 0x600 + 4, 77)
	local function do_it(name, obj, g) check.eq(#call(vm, ctx, name, { obj, g }), 0, "answers nothing") end
	do_it("method_obj_disable_collision", OBJ, 20)
	check.eq(BossObj.group_on(o, 20), false); check.eq(BossObj.group_on(o, 0), true, "only that group"); check.eq(BossObj.group_on(other, 20), true, "only that object")
	do_it("method_obj_disable_collision", OBJ, 20); do_it("method_obj_reset_collision", OBJ, 0)
	check.eq(BossObj.group_on(o, 20), false)
	do_it("method_obj_reset_collision", OBJ, 20)
	check.eq(BossObj.group_on(o, 20), true, "shut twice, one reset: a bit, no count")
	do_it("method_obj_disable_collision", W + 0x600, 0)
	check.eq(BossObj.group_on(other, 0), false); check.eq(BossObj.group_on(o, 0), true)
	poke(vm, W + 0x610 + 4, 99); do_it("method_obj_disable_collision", W + 0x610, 0); do_it("method_obj_reset_collision", W + 0x610, 0) -- no such object
end)

-- Data Axel plan Task 7
check.run("obj_jump_direct with (0, 0, 0): his fly ends and he falls from where he is, no sideways way left (EXE)", function()
	local vm, o, ctx = setup({ pos = { 0, -300, 0 } })
	local V = W + 0x600
	local world = { ground = function() return 0 end }
	setv(vm, V, 0, 0, 5, 9)
	call(vm, ctx, "trap_obj_fly", { OBJ, V, f2b(1) })
	BossObj.tick(o, 1, world)
	check.eq(o.flying ~= nil, true); check.near(o.pos.y, -300, EPS)
	local z = o.pos.z
	check.eq(z > 1, true, "he flies")
	setv(vm, V, 0, 0, 0, 1)
	call(vm, ctx, "trap_obj_jump_direct", { OBJ, V })
	check.eq(o.flying, nil); check.eq(o.air, true)
	local last = o.pos.y
	for _ = 1, 200 do
		BossObj.tick(o, 1, world)
		check.eq(o.pos.y >= last, true, "down, never up"); last = o.pos.y
	end
	check.near(o.pos.y, 0, EPS, "on the floor"); check.near(o.pos.z, z, EPS, "straight down"); check.eq(o.air, false)
	call(vm, ctx, "trap_obj_jump_direct", { W + 0x500, V }) -- an object that is not there
end)

check.run("obj_jump_direct with a way: up by y, then along (x, z) at w a GFR", function()
	local vm, o, ctx = setup()
	setv(vm, W + 0x600, 0, 100, 2, 4)
	call(vm, ctx, "trap_obj_jump_direct", { OBJ, W + 0x600 })
	BossObj.tick(o, 1)
	check.eq(o.pos.y < 0, true); check.eq(o.pos.z > 0, true); check.near(o.pos.x, 0, EPS)
end)

check.run("obj_texanm_start / _stop: a face event of the boss, on and off", function()
	local vm, o, ctx = setup()
	call(vm, ctx, "trap_obj_texanm_start", { OBJ, 33 })
	call(vm, ctx, "trap_obj_texanm_stop", { OBJ, 33 })
	local e = BossObj.drain(o)
	check.eq(#e, 2)
	check.eq(e[1][1], "face"); check.eq(e[1][2], 33); check.eq(e[1][3], true)
	check.eq(e[2][1], "face"); check.eq(e[2][2], 33); check.eq(e[2][3], false)
end)

check.run("a picture script ends with the act that started it when its stop never came; one stopped, or another act's, is left alone", function()
	local vm, o, ctx, L = setup()
	call(vm, ctx, "trap_act_table_init", { T })
	for _, n in ipairs({ "a", "b" }) do add(vm, ctx, n, 100, 1, L.cb2, 0, 0) end
	call(vm, ctx, "trap_obj_set_act_table", { OBJ, T })
	local function faces() local t = {}; for _, e in ipairs(BossObj.drain(o)) do if e[1] == "face" then t[#t + 1] = e[2] .. (e[3] and "+" or "-") end end return table.concat(t, " ") end
	local function start(n) call(vm, ctx, "trap_obj_act_start", { OBJ, NM[n] }) end
	local function face(on, id) call(vm, ctx, on and "trap_obj_texanm_start" or "trap_obj_texanm_stop", { OBJ, id }) end
	start("a"); face(true, 33); check.eq(faces(), "33+")
	start("b"); check.eq(faces(), "33-", "cut off"); start("a"); check.eq(faces(), "", "once")
	face(true, 33); face(false, 33); start("b"); check.eq(faces(), "33+ 33-", "its own stop: nothing more")
	face(true, 33); BossObj.act_engine(o, "a"); check.eq(faces(), "33+ 33-", "the engine's own start (he is beaten) too")
	start("b"); face(true, 33); BossObj.update(o, 1); BossObj.update(o, 1); check.eq(o.act, nil); check.eq(faces(), "33+ 33-", "the act came to its end without a stop")
	face(true, 12); start("a"); start("b"); check.eq(faces(), "12+", "started outside an act: no act ends it")
end)

-- the calls about a fighter need a real fight: n fighters, a made-up def, the last one held in capture 253 (range 27 on in GFR 0 to 19)
local BossRun, BossFight = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight")
for _, m in ipairs({ "math", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m).install(BdxCall) end -- (a test above has reset the list)
local BossTest = require("kh2sora.core.bosstest")
NAMES.trap_obj_camera_start = { 1, 157 } -- (another set has a call of that name)
local function fightOf(n, opt)
	local def, ids = BossTest.def(), {}
	for i = 1, n do ids[i] = i end
	def.captures = { [253] = { len = 40, loop_top = 40, rg = { { 27, 0, 20, {} } } } }
	def.no_hurting = opt and opt.no_hurting
	local o = { bytes = def.bdx, def = def, mode = "data", fighters = ids, rng = 7, registry = BdxCall, pos = function(id) return 100 * id, 0, 0 end }
	for k, v in pairs(opt or {}) do o[k] = v end
	return BossRun.new(o)
end
local function ask(run, name, id, ...) -- the call on fighter id's own record
	return call(run.vm, run.ctx, name, { id == 0 and run.boss.handle or BossFight.handle(run.fight, id), ... })[1]
end

check.run("obj_is_star: held where nothing hits him, or what the glue says (a roll, after a block); not a free, a flinching or an out one, not the boss; 1, 4 and 8", function()
	local fn, tag = BdxCall.get(1, 225).fn, BdxCall.get(1, 225).tag
	check.eq(fn ~= nil and tag:find(check.EXE) ~= nil, true, "the tag: " .. tag)
	for _, n in ipairs({ 1, 4, 8 }) do
		for who = 1, n do
			local star, hurt = {}, {}
			local run = fightOf(n, { star = function(id) return star[id] or false end, hurting = function(id) return hurt[id] or false end })
			local function all(want, what) for i = 1, n do check.eq(ask(run, "trap_obj_is_star", i), i == who and want or 0, ("%s: %d of %d"):format(what, i, n)) end end
			all(0, "free")
			star[who] = true; all(1, "a roll, or the 80 GFR after a block")
			star[who] = nil; hurt[who] = true; all(0, "a flinch")
			hurt[who] = nil
			BossObj.capture(run.world.obj(BossFight.handle(run.fight, who)), 253, 0, 1)
			BossRun.frame(run); all(1, "held in range 27")
			for _ = 1, 25 do BossRun.frame(run) end
			all(0, "held, the range is over")
			check.eq(ask(run, "trap_obj_is_star", 0), 0, "the boss")
			star[who] = true; BossRun.out(run, who, "dead"); all(0, "out")
		end
	end
	check.eq(ask(fightOf(2), "trap_obj_is_star", 1), 0, "a caller without the option")
	check.eq(ask(fightOf(2, { no_hurting = true, star = function() return true end }), "trap_obj_is_star", 1), 1, "every boss is told, Roxas too, with an old build as well")
end)

check.run("enemy_ / obj_is_damage_motion on a fighter: he plays a hurt motion (the glue says it); a caller who names his motions: their number alone; 1, 4 and 8", function()
	for _, name in ipairs({ "trap_enemy_is_damage_motion", "trap_obj_is_damage_motion" }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			local hurt = {}
			local run = fightOf(n, { hurting = function(id) return hurt[id] or false end })
			for who = 1, n do
				hurt = { [who] = true }
				for i = 1, n do check.eq(ask(run, name, i), i == who and 1 or 0, ("%s %d of %d"):format(name, i, n)) end
			end
			hurt = {}
			for i = 1, n do check.eq(ask(run, name, i), 0) end
		end
		local slot = 43 -- (thrown against a wall: a hurt mode of ours, not one of KH2's hurt motions)
		local run = fightOf(1, { hurting = function() return true end, motion = function() return slot, 0, false end })
		check.eq(ask(run, name, 1), 0); slot = 16; check.eq(ask(run, name, 1), 1)
		for _, n in ipairs({ 1, 4, 8 }) do -- Roxas from a build before his weapons: nobody names the motions, and he hears no, as ever
			run = fightOf(n, { no_hurting = true, hurting = function() return true end })
			for i = 1, n do check.eq(ask(run, name, i), 0, "def.no_hurting") end
		end
	end
end)

check.run("obj_add_hp: an event for the glue with the fighter's handle and how much; a fighter has no sheet, so the script's own floor finds 0 HP", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run = fightOf(n)
		BossObj.drain(run.boss)
		check.eq(call(run.vm, run.ctx, "trap_sheet_hp", { ask(run, "trap_obj_sheet", n), 0 })[1], 0, "his sheet: 0")
		ask(run, "trap_obj_add_hp", n, -6, 0, 0)
		local e = BossObj.drain(run.boss)
		check.eq(#e, 1); check.eq(e[1][1], "hp"); check.eq(e[1][2], BossFight.handle(run.fight, n)); check.eq(e[1][3], -6)
		BossRun.out(run, n, "dead")
		ask(run, "trap_obj_add_hp", n, -6, 0, 0)
		check.eq(#BossObj.drain(run.boss), 0, "an out one: nothing")
	end
end)

check.run("obj_camera_start_global: his camera in the room's frame, on the one he holds, the same wherever that one stands; obj_camera_start as before; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for who = 1, n do
			for _, at in ipairs({ { 0, 0 }, { 640, -210 } }) do
				local run = fightOf(n, { pos = function(id) return at[1] + 10 * id, 0, at[2] end })
				local name = BdxVM.SCRATCH + 0x700000
				str(run.vm, name, "10")
				local function hold() BossObj.capture(run.world.obj(BossFight.handle(run.fight, who)), 253, 0, 1); run.fight.captured = BossFight.handle(run.fight, who) end
				ask(run, "trap_obj_camera_start_global", 0, name) -- (KH2's order: the camera, then the capture)
				hold()
				BossRun.frame(run)
				local c = BossRun.cams(run)
				for i = 1, n do check.eq(c[i] ~= nil, i == who, i .. " of " .. n) end
				check.eq(c[who].name, "10"); check.eq(c[who].n, 1)
				check.eq(table.concat(c[who].at, ","), "0,0,0"); check.near(c[who].dir, math.pi, EPS)
				check.eq(BossRun.holds(run)[who].cam, "10")
				str(run.vm, name, "00")
				ask(run, "trap_obj_camera_start", 0, name, BossFight.handle(run.fight, who))
				BossRun.frame(run)
				c = BossRun.cams(run)[who]
				check.eq(c.name, "00"); check.eq(c.n, 2); check.eq(c.at, nil, "1,157: his own place, as ever"); check.eq(c.dir, nil)
			end
		end
	end
	local run = fightOf(4) -- nobody held: nobody's screen
	str(run.vm, BdxVM.SCRATCH + 0x700000, "10")
	ask(run, "trap_obj_camera_start_global", 0, BdxVM.SCRATCH + 0x700000)
	BossRun.frame(run)
	check.eq(next(BossRun.cams(run)), nil)
end)

check.run("camera_watch: only the one he holds then, for that hold, until the reset; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for who = 1, n do
			local run = fightOf(n)
			local function hold(id) BossObj.capture(run.world.obj(BossFight.handle(run.fight, id)), 253, 0, 1); run.fight.captured = BossFight.handle(run.fight, id) end
			local function watched()
				local t = {}
				for id, h in pairs(BossRun.holds(run)) do if h.watch then t[#t + 1] = id end end
				return table.concat(t, ",")
			end
			ask(run, "trap_camera_watch", 0); hold(who) -- (KH2's order: watch, then the capture)
			BossRun.frame(run)
			check.eq(watched(), tostring(who), n .. " fighters")
			for _ = 1, 10 do BossRun.frame(run) end
			check.eq(watched(), tostring(who), "it lasts")
			if n > 1 then hold(who % n + 1); BossRun.frame(run); check.eq(watched(), tostring(who), "another one held without it: not him") end
			for _ = 1, 40 do BossRun.frame(run) end
			check.eq(watched(), "", "the hold is over")
			hold(who); BossRun.frame(run); check.eq(watched(), "", "his next hold is another one")
			ask(run, "trap_camera_watch", 0); BossRun.frame(run); check.eq(watched(), tostring(who), "asked in the middle of a hold")
			check.eq(BossRun.cam_resets(run)[who], nil)
			call(run.vm, run.ctx, "trap_camera_reset", {}); BossRun.frame(run)
			check.eq(watched(), "", "the reset ends it")
			for i = 1, n do check.eq(BossRun.cam_resets(run)[i], i == who and 1 or nil, "the reset is his alone") end
			if n > 1 then
				for _ = 1, 40 do BossRun.frame(run) end
				hold(who % n + 1); BossRun.frame(run); ask(run, "trap_camera_watch", 0); hold(who); BossRun.frame(run)
				check.eq(BossRun.holds(run)[who % n + 1] ~= nil, true, "two held at once"); check.eq(watched(), tostring(who), "the one it was called for")
			end
			BossRun.let_go(run, who); hold(who); ask(run, "trap_camera_watch", 0); BossRun.frame(run); BossRun.out(run, who, "dead")
			check.eq(watched(), "", "out"); check.eq(BossRun.cam_resets(run)[who], nil)
		end
	end
	local run = fightOf(4)
	ask(run, "trap_camera_watch", 0); BossRun.frame(run)
	BossObj.capture(run.world.obj(BossFight.handle(run.fight, 2)), 253, 0, 1); run.fight.captured = BossFight.handle(run.fight, 2)
	BossRun.frame(run)
	check.eq(BossRun.holds(run)[2].watch, nil, "nobody held in that frame: it is gone")
end)
