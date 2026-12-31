-- Boss dry run: KH2 AI script, every engine call stubbed and logged.
--   luajit tools/bdx_dryrun.lua <file.bdx> <unit_arg_2> [frames=600] [act_runs=5] [--obj]     (cwd = repo root)
-- Runs OBJ_INIT (trigger 0) once, then one context per target of trap_magic_start_thread / trap_thread_start (entry =
-- argument 2 of thread_start / 1 of magic_start_thread, GUESS from the values) and per act-table callback x act_runs (trap_act_table_add: argument 4 and, when set, argument 11 are code
-- entries, GUESS; each as its own context with the object as its only argument, GUESS), and OBJ_MAIN
-- (trigger 1) every frame through step_all: a run that ends is started again. Answers trap_obj_unit_arg
-- (argument 2 -> <unit_arg_2>, else 0), trap_sheet_hp_rate (1.0), the random calls (fixed generator), the thread
-- starters, and every other call with an output at random 0 / 1 / 2 (GUESS). Prints the first 20 CALL lines per call,
-- then a SUMMARY block with the opcode coverage.
-- --obj (anywhere in the arguments): the real boss object instead. Every registered engine call answers (core/bdxcall:
-- math, obj, world; the thread starters stay this file's), the acts run as KH2 runs them (core/bossobj.lua: act table, queue, one step per frame inside the object's
-- update), the object stands in a flat fake world (ground y 0, lines hit only that floor, a fake player 300 cm away). Motion lengths: GUESS 60 GFR
-- per slot, or with --gen=<gen/boss_<name>.lua> (a local Convert-Sora's, never in git; plan 3 Task 1) his own motions
-- and motion sets (len / loop_top per slot, the hooked set). Prints one `ACT start <name>` line per act start and their distinct names,
-- and how many script-started threads (thread_start / magic_start_thread, registered calls) are alive at the end.
-- --start=<entry>[:<frames>] (with --obj): every <frames> (300) frames, a context at code word <entry> with the args
-- (the boss's script object record, 0), e.g. a routine that casts a magic thread, to check that its threads end.
-- The .bdx comes from the player's own build (builder/boss/bdxextract.py), never from the repo.
package.path = "addon/kh2sora/lua/?.lua;addon/kh2sora/lua/?/init.lua;" .. package.path
local BdxVM = require("kh2sora.core.bdxvm")
local OBJ_MODE = false
local START, START_EVERY -- --start=<entry>[:<frames>]
local GEN -- --gen=<file>: the boss's gen table (motions, motion_sets)
do
	local rest = {}
	for i = 1, #arg do
		local e, n = arg[i]:match("^%-%-start=(%d+):?(%d*)$")
		if arg[i] == "--obj" then OBJ_MODE = true
		elseif arg[i]:match("^%-%-gen=") then GEN = dofile(arg[i]:sub(7))
		elseif e then START, START_EVERY = tonumber(e), tonumber(n) or 300
		else rest[#rest + 1] = arg[i] end
	end
	for i = 1, #arg do arg[i] = rest[i] end
end

local STEPS = 20000 -- per context and frame
local EVN, EVA = {}, {} -- --obj: the boss's events by kind, and by (current act, kind)
local path, ua2, frames = arg[1], tonumber(arg[2] or "0"), tonumber(arg[3] or "600")
local act_runs = tonumber(arg[4] or "5") -- how many times each act callback runs (GUESS: runs 2-5 see other random answers; 1 run = 52 % coverage)
local f = assert(io.open(path, "rb"), "cannot open " .. tostring(path))
local bytes = f:read("*a"); f:close()
local prog = BdxVM.load(bytes)

local SELF = 0x7F000000 -- stand-in object handle (GUESS: any non-zero value outside the VM memory regions)
local seen, order, by_name = {}, {}, {}
local function note(set, id, args)
	local d = BdxVM.CALLS[set][id]
	local key = set .. "," .. id
	if not seen[key] then seen[key] = 0; order[#order + 1] = key end
	seen[key] = seen[key] + 1
	by_name[d.name] = by_name[d.name] or {}
	local list = by_name[d.name]
	if #list < 8 then list[#list + 1] = { unpack(args) } end
end

local acts, act_seen = {}, {}  -- act-table callback entries, in the order added
local spawned, bad_entry, deduped = 0, 0, 0
local limit_tags = {}
local vm -- set below
local function start_thread(entry, args, tag)
	if not BdxVM.decode(prog, entry) then bad_entry = bad_entry + 1; return end
	for _, th in ipairs(vm.threads) do
		if th.tag == tag .. entry and th.pc then deduped = deduped + 1; return end -- one live context per entry
	end
	spawned = spawned + 1
	BdxVM.spawn(vm, entry, args, tag .. entry)
end
-- deterministic random numbers (Park-Miller): a script that polls random_range would loop forever on a constant 0
local rng = 12345
local function rnd() rng = rng * 16807 % 2147483647; return rng / 2147483647 end
local calls = {
	[0] = {
		[16] = function(_, a) note(0, 16, a); return { math.floor(rnd() * 2147483647) } end,        -- trap_random_get
		[17] = function(_, a) note(0, 17, a); return { BdxVM.f2b(rnd()) } end,                     -- trap_random_getf
		[18] = function(_, a) note(0, 18, a); return { a[1] + math.floor(rnd() * (a[2] - a[1] + 1)) } end, -- trap_random_range, GUESS: inclusive
		[9] = function(_, a) note(0, 9, a); print("THREAD_START " .. table.concat(a, " ")); start_thread(a[2], { a[3], a[4] }, "thread"); return { 1 } end, -- trap_thread_start
	},
	[2] = {
		[20] = function(_, a) note(2, 20, a); start_thread(a[1], { a[2] }, "magic"); return { 1 } end, -- trap_magic_start_thread
	},
	[1] = {
		[6] = function(_, a) -- trap_act_table_add
			note(1, 6, a)
			for _, e in ipairs({ a[4], a[11] }) do
				if e and e ~= 0 and not act_seen[e] then act_seen[e] = true; acts[#acts + 1] = e end
			end
		end,
		[39] = function(_, a) note(1, 39, a); return { a[2] == 2 and ua2 or 0 } end, -- trap_obj_unit_arg
		[230] = function(_, a) note(1, 230, a); return { BdxVM.f2b(1.0) } end,    -- trap_sheet_hp_rate
	},
}
local printed = {}
local function log(line)
	local key = line:match("^CALL (%d+,%d+) ")
	printed[key or line] = (printed[key or line] or 0) + 1
	if printed[key or line] <= 20 then print(line) end -- a polling loop would print millions
	local set, id = line:match("^CALL (%d+),(%d+) ")
	if set then
		local args = {}
		for v in line:match("in=%d+ ?(.*)$"):gmatch("%S+") do args[#args + 1] = tonumber(v) end
		note(tonumber(set), tonumber(id), args)
	end
end

-- Every other call with an output answers 0 / 1 / 2 at random (GUESS: a constant 0 left half the script unreached).
if true then
	for set, ids in pairs(BdxVM.CALLS) do
		for id, d in pairs(ids) do
			calls[set] = calls[set] or {}
			if d.n_out > 0 and not calls[set][id] then
				calls[set][id] = function(_, a) note(set, id, a); local r = {}; for i = 1, d.n_out do r[i] = math.floor(rnd() * 3) end; return r end
			end
		end
	end
end
local boss, world, ctx, BossObj
local act_starts, act_names = {}, {}
if OBJ_MODE then
	local BdxCall = require("kh2sora.core.bdxcall")
	require("kh2sora.core.bdxcall.math")
	require("kh2sora.core.bdxcall.obj")
	require("kh2sora.core.bdxcall.world")
	require("kh2sora.core.bdxcall.org")
	require("kh2sora.core.bdxcall.xigbar")
	BossObj = require("kh2sora.core.bossobj")
	local Ring = require("kh2sora.core.ring")
	boss = BossObj.new({ unit_args = { [2] = ua2 }, default_len = BossObj.DEFAULT_LEN, -- GUESS 60 GFR per slot without --gen
		motions = GEN and GEN.motions, motion_sets = GEN and GEN.motion_sets, motions_exact = GEN and true or nil,
		fx = GEN and GEN.fx }) -- plan 5 Task 2: his element table; without --gen every effect start answers 0
	local nm, ns = 0, 0
	for _ in pairs(GEN and GEN.motions or {}) do nm = nm + 1 end
	for _ in pairs(GEN and GEN.motion_sets or {}) do ns = ns + 1 end
	print(("MOTIONS %s: %d slots, %d hooked sets"):format(GEN and "gen" or "GUESS 60 GFR each", nm, ns))
	local player = BossObj.new({ handle = 0x7E000000, pos = { 300, 0, 0 } })
	world = {
		move = function(o, dx, dy, dz) return o.pos.x + dx, 0, o.pos.z + dz end, -- flat floor at y 0, no walls
		ground = function() return 0 end,
		line = Ring.world({ x = 0, y = 0, z = 0, r = Ring.RADIUS }).line, -- the flat floor at y 0, no walls
		player = function() return player.handle end,
		obj = function(h) if h == player.handle then return player end end,
	}
	ctx = { boss = boss, world = world, fight = { rng = 12345 } }
	for set, ids in pairs(BdxCall.table(ctx)) do -- registered calls win over the stubs (the thread starters too)
		for id, fn in pairs(ids) do
			calls[set] = calls[set] or {}
			calls[set][id] = function(v, a, th) note(set, id, a); return fn(v, a, th) end
		end
	end
end
vm = BdxVM.new(prog, calls, function(line)
	local name = line:match("^ACT start (.+)$")
	if name then
		act_starts[#act_starts + 1] = name
		if not act_names[name] then act_names[name] = true; act_names[#act_names + 1] = name end
	end
	log(line)
end)
vm.call_log_all = true -- every CALL line (note() counts the calls without a handler from them)
-- boss fix wave B9: the stub mode runs every act callback x act_runs as its own context (55 x 5 for B_EX390), over the
-- live cap BdxVM.MAX_CTX (64; plan 2 Task 4 added it after these runs were first made): offline only, a larger cap
if not OBJ_MODE then vm.max_ctx = 4096 end
if OBJ_MODE and prog.triggers[16] then -- plan 5 Task 2: as core/bossrun.lua BossRun.KEY_ANMATR
	boss.on_anmatr = function(id, h)
		print(("ANMATR motion %d t %.0f element %d handle %s"):format(boss.motion.slot, boss.motion.t, id, h ~= 0 and "yes" or "0"))
		BdxVM.trigger(vm, 16, { boss.handle, id, h }, STEPS)
	end
end
local depths = {}
local function step(label, r, th)
	depths[#depths + 1] = ("%s:%s:%d"):format(label, tostring(r), th and #th.stack or -1)
end

print(("RUN %s name=%s work=%d stack=%d temp=%d unit_arg_2=%d frames=%d"):format(path, prog.name, prog.work_size,
	prog.stack_size, prog.temp_size, ua2, frames))
local init, r0 = BdxVM.trigger(vm, 0, { OBJ_MODE and boss.handle or SELF }, STEPS)
step("init", r0, init)
-- each act-table callback once, as its own context
local act_ctx = {}
for _, e in ipairs(OBJ_MODE and {} or acts) do
	if BdxVM.decode(prog, e) then
		for r = 1, act_runs do act_ctx[#act_ctx + 1] = BdxVM.spawn(vm, e, { SELF }, "act" .. e .. "." .. r) end
	else bad_entry = bad_entry + 1 end
end
local main, mr = BdxVM.trigger(vm, 1, {}, STEPS)
local main_runs, yields = 1, 0
step("main0", mr, main)
local limits = 0
local thr_max, thr_live_max, thr_started = 0, {}, {} -- --obj: script-started threads alive at once
local frame_steps_max, ctx_max = 0, 0 -- the VM's caps (core/bdxvm.lua BdxVM.MAX_CTX, core/bossrun.lua BossRun.TICK_STEPS) come from these
for i = 1, frames do
	local steps0 = vm.steps
	local res = BdxVM.step_all(vm, STEPS)
	for tag, r in pairs(res) do -- per entry: script-started threads carry a serial (tag "magic<entry>#<n>")
		if r == "limit" then local k = tag:gsub("#%d+$", ""); limits = limits + 1; limit_tags[k] = (limit_tags[k] or 0) + 1 end
	end
	local r = res[main.tag]
	if r == nil then -- main finished earlier: start it again
		main = BdxVM.trigger(vm, 1, {}, STEPS); main_runs = main_runs + 1
		r = "done"
	end
	if r == "yield" then yields = yields + 1 end
	step("main" .. i, r, main)
	if OBJ_MODE and START and boss.script_obj and i % START_EVERY == 0 then
		BdxVM.spawn(vm, START, { boss.script_obj, 0 }, "start" .. START .. "#" .. i)
	end
	if OBJ_MODE then
		BossObj.update(boss, 1, world)
		-- the glue's job; here the events are only counted (plan 3 Task 3, carry 5: which act makes the effect churn)
		for _, e in ipairs(BossObj.drain(boss)) do
			local k = tostring(e[1]) .. (e.kind and ("/" .. tostring(e.kind)) or "")
			EVN[k] = (EVN[k] or 0) + 1
			local ak = tostring(boss.act or "-") .. " " .. k
			EVA[ak] = (EVA[ak] or 0) + 1
		end
		local live = 0
		for _, th in ipairs(vm.threads) do
			local kind, e = th.tag:match("^(%a+)(%d+)#%d+$")
			if (kind == "magic" or kind == "thread") and th.pc then
				live = live + 1
				thr_live_max[kind .. e] = math.max(thr_live_max[kind .. e] or 0, 1)
			end
		end
		thr_max = math.max(thr_max, live)
	end
	frame_steps_max = math.max(frame_steps_max, vm.steps - steps0)
	ctx_max = math.max(ctx_max, vm.nctx - #vm.free)
end
local act_odd, act_not_self = 0, 0
for _, th in ipairs(act_ctx) do
	if #th.stack ~= 0 then
		act_odd = act_odd + 1
		local only_self = #th.stack == 1 and th.stack[1] == SELF
		if not only_self then act_not_self = act_not_self + 1 end
		print(("  act %s %s with stack depth %d, leftover %s {SELF}"):format(th.tag, th.pc and "still live (halted / step limit)" or "ended", #th.stack,
			only_self and "equals" or "is NOT"))
	end
end

-- Summary
local function fl(b) return BdxVM.b2f(b) end
local function args_of(name, conv)
	local out = {}
	for _, a in ipairs(by_name[name] or {}) do
		local p = {}
		for j, v in ipairs(a) do p[j] = conv and conv(j, v) or tostring(v) end
		out[#out + 1] = "(" .. table.concat(p, " ") .. ")"
	end
	return table.concat(out, " ")
end
local count = function(name)
	for _, k in ipairs(order) do
		local s, i = k:match("(%d+),(%d+)")
		if BdxVM.CALLS[tonumber(s)][tonumber(i)].name == name then return seen[k] end
	end
	return 0
end

-- stack depth: init must end at 0; every OBJ_MAIN step (yield or done) must leave the same depth
local bad_depth, first = 0, nil
for _, d in ipairs(depths) do
	local label, r, n = d:match("^(.-):(.-):(%d+)$")
	n = tonumber(n)
	if r == "limit" then bad_depth = bad_depth + 1 end
	if label == "init" then if n ~= 0 then bad_depth = bad_depth + 1 end
	else first = first or n; if n ~= first then bad_depth = bad_depth + 1 end end
end

-- phase numbers: float words 0.75 / 0.4 anywhere in work memory after the run
local phase = {}
for _, v in ipairs({ 0.75, 0.4 }) do
	local bits, at = BdxVM.f2b(v), {}
	for a, w in pairs(vm.mem) do
		if w == bits and a >= BdxVM.WORK and a < BdxVM.FRAME then at[#at + 1] = ("W%d"):format(a - BdxVM.WORK) end
	end
	table.sort(at)
	phase[#phase + 1] = ("%s at %s"):format(v, #at > 0 and table.concat(at, ",") or "-")
end

print("SUMMARY")
if OBJ_MODE then
	local function top(t, n)
		local l = {}
		for k, v in pairs(t) do l[#l + 1] = { k, v } end
		table.sort(l, function(a, b) return a[2] > b[2] end)
		local out = {}
		for i = 1, math.min(n, #l) do out[#out + 1] = l[i][1] .. "=" .. l[i][2] end
		return table.concat(out, " ")
	end
	print("  events by kind (--obj): " .. top(EVN, 20))
	print("  events by act and kind (--obj): " .. top(EVA, 12))
	print(("  per minute (--obj): binds %.0f, kills %.0f"):format((EVN.fx_bind or 0) * 3600 / frames,
		((EVN.fx_loop_end_kill or 0) + (EVN.fx_kill or 0)) * 3600 / frames))
end
print(("  distinct calls reached: %d"):format(#order))
print(("  unknown opcodes / calls: %d %s"):format(#vm.unknown, table.concat(vm.unknown, "; ")))
print(("  stack underflows: %d"):format(vm.underflow or 0))
print(("  contexts: %d act callbacks (%d with a non-empty stack at the end), %d script-started threads (%d repeats skipped), %d bad entries, %d step limits")
	:format(#act_ctx, act_odd, spawned, deduped, bad_entry, limits))
print(("  act callbacks with a leftover that is not exactly {SELF}: %d"):format(act_not_self))
print(("  per frame: at most %d VM steps, at most %d live contexts (frames in use)"):format(frame_steps_max, ctx_max))
for tag, n in pairs(limit_tags) do print(("  step limit in %s: %d frames"):format(tag, n)) end
if OBJ_MODE then
	local started, live_end = {}, {}
	for _, th in ipairs(vm.threads) do
		local kind, e = th.tag:match("^(%a+)(%d+)#%d+$")
		if (kind == "magic" or kind == "thread") and th.pc then live_end[kind .. e] = (live_end[kind .. e] or 0) + 1 end
	end
	local names = {}
	for k in pairs(thr_live_max) do names[#names + 1] = k end
	table.sort(names)
	local parts = {}
	for _, k in ipairs(names) do parts[#parts + 1] = ("%s=%d"):format(k, live_end[k] or 0) end
	print(("  script threads (--obj): %d started, at most %d alive at once; alive at the end by entry: %s")
		:format((seen["0,9"] or 0) + (seen["2,20"] or 0), thr_max,
			#parts > 0 and table.concat(parts, " ") or "-"))
end
local cov = BdxVM.coverage(vm)
print(("  coverage executed=%d total=%d (%.1f%%)"):format(cov.executed, cov.total, 100 * cov.executed / cov.total))
local ops = {}
for name, n in pairs(cov.static_by_op) do ops[#ops + 1] = name end
table.sort(ops)
local never = {}
for _, name in ipairs(ops) do
	print(("  op %-12s executed %8d  in script %6d"):format(name, cov.by_op[name] or 0, cov.static_by_op[name]))
	if not cov.by_op[name] then never[#never + 1] = name end
end
print("  opcodes in the script never executed: " .. (#never > 0 and table.concat(never, ", ") or "none"))
print(("  stack depth: init %s; OBJ_MAIN steps %d (starts %d, yields %d), depth %s, bad %d"):format(
	depths[1], frames, main_runs, yields, tostring(first), bad_depth))
print(("  trap_act_table_add: %d"):format(count("trap_act_table_add")))
print(("  trap_btlobj_set_sheet: %s"):format(args_of("trap_btlobj_set_sheet")))
print(("  trap_enemy_set_karma_limit: %s"):format(args_of("trap_enemy_set_karma_limit",
	function(_, v) return ("%d/%g"):format(v, fl(v)) end)))
print(("  phase numbers stored: %s"):format(table.concat(phase, "; ")))
print(("  trap_obj_act_start: %d"):format(count("trap_obj_act_start")))
local names = {}
for _, k in ipairs(order) do
	local s, i = k:match("(%d+),(%d+)")
	names[#names + 1] = ("%s x%d"):format(BdxVM.CALLS[tonumber(s)][tonumber(i)].name, seen[k])
end
print("  calls: " .. table.concat(names, ", "))
if OBJ_MODE then
	print(("  ACT starts: %d, distinct %d: %s"):format(#act_starts, #act_names, table.concat(act_names, ", ")))
	print(("  boss at end: act %s, motion slot %d t %.1f, pos %.1f %.1f %.1f, yaw %.3f"):format(tostring(boss.act),
		boss.motion.slot, boss.motion.t, boss.pos.x, boss.pos.y, boss.pos.z, boss.dir))
end
