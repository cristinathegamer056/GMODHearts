-- Many Heartless and Nobodies at once (plan 2026-12-28 more-enemies, stage 2 "speed"): what keeps the script machine cheap, and that nobody can tell. Hand-made programs.
-- The whole server's cost with KH2's own scripts: tools/mobs_bench.lua
local check = require("lib.check")
local garbage = require("lib.garbage")
local A = require("lib.bdxasm")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
for _, g in ipairs({ "math", "obj", "battle", "world", "mob" }) do require("kh2sora.core.bdxcall." .. g) end

local LOOP = A.asm({ "init", { "ret" }, "main", { "push", 3 }, { "syscall", 0, 3 }, { "pop.wp", 8 }, { "halt" }, { "b", "main" } }, { triggers = { [0] = "init", [1] = "main" }, work = 64 })

check.run("enemies of one kind share the program: it is read and decoded once", function()
	local a, b = BdxVM.load(LOOP), BdxVM.load(LOOP .. "")
	check.eq(a == b, true)
	local va, vb = BdxVM.new(a), BdxVM.new(b)
	BdxVM.poke(va, 20, 77)
	check.eq(BdxVM.peek(vb, 20) ~= 77, true, "what one writes into it stays its own")
end)

check.run("an engine call sees the machine as it is at that instruction: steps, budget, pc", function()
	local seen = {}
	local vm = BdxVM.new(BdxVM.load(LOOP), { [0] = { [3] = function(v, a, th) seen[#seen + 1] = { v.steps, v.budget, th.pc } return { 1 } end } })
	vm.budget = 100
	local th = BdxVM.trigger(vm, 1)
	check.eq(vm.steps, 4); check.eq(vm.budget, 96)
	BdxVM.step_all(vm)
	check.eq(vm.steps, 9); check.eq(vm.budget, 91)
	check.eq(#seen, 2)
	check.eq(seen[1][1], 2); check.eq(seen[1][2], 98); check.eq(seen[2][1], 7); check.eq(seen[2][3], seen[1][3])
end)

check.run("BdxCall.lazy answers as BdxCall.table does, and makes a call's function only when it is asked for", function()
	local ctx = { fight = {}, world = {} }
	local all, some = BdxCall.table(ctx), BdxCall.lazy(ctx)
	for set, ids in pairs(all) do
		check.eq(next(some[set]), nil, "nothing made yet")
		for id in pairs(ids) do check.eq(type(some[set][id]), "function", set .. "," .. id); check.eq(some[set][id], some[set][id], "one, kept") end
		check.eq(some[set][65535], nil)
	end
	local log = {}
	local vm = { log = function(l) log[#log + 1] = l end, mem = {}, prog = { code = "" } }
	local lazy = BdxCall.lazy({ fight = {} })
	lazy[1][29](vm, { 0, 0, 0, 0 }); lazy[1][29](vm, { 0, 0, 0, 0 })
	check.eq(#log, 1, "a guessed one is told once")
end)

check.run("the calls that are asked every frame make next to nothing", function()
	local boss = { handle = 0x7000, pos = { x = 1, y = 2, z = 3 }, motion = { ended = false, slot = 4 }, act_queue = {} }
	local body = { "init", { "ret" }, "main" }
	for _ = 1, 20 do
		for _, op in ipairs({ { "push", 0x7000 }, { "syscall", 1, 15 }, { "pop.wp", 8 } }) do body[#body + 1] = op end
	end
	body[#body + 1] = { "halt" }; body[#body + 1] = { "b", "main" }
	local vm = BdxVM.new(BdxVM.load(A.asm(body, { triggers = { [0] = "init", [1] = "main" }, work = 64 })), (BdxCall.lazy or BdxCall.table)({ boss = boss, fight = {}, world = {} }))
	vm.count_coverage = false
	BdxVM.trigger(vm, 1)
	check.eq(BdxVM.peek(vm, BdxVM.WORK + 8), 4)
	jit.off()
	local kb = garbage(function() BdxVM.step_all(vm) end)
	jit.on()
	check.eq(kb < 0.7, true, "KB for 20 calls: " .. kb) -- (with a table for each call's arguments and each answer: 3.7)
end)

check.run("the parts and bone sizes of a picture: into the asker's own tables the same answer as in new ones, nothing left of the last", function()
	local BD = require("kh2sora.core.bossdraw")
	local sp = { groups = { [1] = {}, [2] = {} }, events = { [0] = { [40] = { { 1, true } }, [0] = { { 1, false } }, [9] = { { 2, false } } } },
		soft = { [0] = { b001 = { from = 10, f = { 1, 1, 1, 0.5, 2, 3, 0, 1, 1 } }, b002 = { from = 0, f = { 2, 2, 2 } } } } }
	local keep, into = {}, {}
	for _, f in ipairs({ 0, 5, 10.5, 11.25, 60, 0.5, 9, 40 }) do for _, slot in ipairs({ 0, 3 }) do
		local a, b = BD.soft(sp, slot, 1, f), BD.soft(sp, slot, 1, f, keep)
		for k in pairs({ b001 = 1, b002 = 1 }) do
			check.eq(a[k] == nil, b[k] == nil, k .. " " .. f)
			for i = 1, a[k] and 3 or 0 do check.eq(b[k][i], a[k][i]) end
		end
		local p, q = BD.parts(sp, slot, 1, f, 0), BD.parts(sp, slot, 1, f, 0, into)
		check.eq(q[1], p[1]); check.eq(q[2], p[2]); check.eq(q[1], slot == 3 or f >= 40, "shown " .. f)
	end end
	BD.parts(sp, 0, 1, 5, 0, into); BD.parts(nil, 0, 1, 5, 0, into)
	check.eq(next(into), nil, "no parts at all: an empty one")
	jit.off()
	local kb = garbage(function() BD.soft(sp, 0, 1, 10.5, keep); BD.parts(sp, 0, 1, 10.5, 0, into) end)
	jit.on()
	check.eq(kb < 0.02, true, "KB a picture: " .. kb)
end)

-- Found 2026-12-28: p = { unpack(..) } in BossBody.frame cost 13 enemies half a tick more and up to five times the garbage: LuaJIT compiled that place anew over and over
-- (over a hundred traces, 9 KB a call where 0.13 is right). Counting instructions (tools/mobs_bench.lua work) cannot see that, the compiler is off there: only its time mode does
check.run("what every enemy asks every frame is compiled once and then left alone: his balls, his places", function()
	local Body, Clock, Obj = require("kh2sora.core.bossbody"), require("kh2sora.core.bossclock"), require("kh2sora.core.bossobj")
	local tr = {}
	for i = 0, 21 * 6 - 1 do tr[i] = i end
	local o = Obj.new({ motions = { [1] = { len = 20, loop_top = 20, hurt = tr } }, motion_sets = {} }, 0x100)
	Obj.motion_start(o, 1, 0, 0)
	local b, h, n = Body.new({ { bone = "b001", r = 25 }, { bone = "b002", r = 10 } }), Clock.history(), 0
	local function heard(what) if what == "stop" then n = n + 1 end end
	local function try(name, f)
		jit.flush()
		n = 0
		jit.attach(heard, "trace")
		for i = 1, 5000 do f(i) end
		jit.attach(heard)
		check.eq(n > 0 and n < 50, true, name .. ": traces " .. n)
	end
	try("balls", function(i) o.motion.t = i % 200 / 10; Body.frame(b, o) end)
	try("places", function(i) Clock.add(h, i / 60, i, i, i, i % 360, false, false); Clock.at(h, i / 60 - 0.05) end)
end)
