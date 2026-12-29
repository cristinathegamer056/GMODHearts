-- KH2 AI bytecode interpreter (core/bdxvm.lua). Hand-made programs only: no KH2 bytes in the repo.
-- Opt-in real check: KH2SORA_BDX = a .bdx file from the player's own build, KH2SORA_BDX_TXT = Bdxio "decode -r -b" text.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")

-- Encodings: PUBLIC, OpenKh.Command.Bdxio/Models/BdxInstructionDescs.cs (16-bit words, little-endian).
local OP = {
	push = { 0x0000, "i32" }, ["push.s"] = { 0x0010, "f32" },
	["push.d.wp"] = { 0x0070, "i16" }, ["pop.wp"] = { 0x0041, "i16" },
	["push.sp"] = { 0x0020, "i16" }, ["push.d.sp"] = { 0x0030, "i16" }, ["pop.sp"] = { 0x0001, "i16" },
	add = { 0x0006 }, sub = { 0x0046 }, ret = { 0x0089 }, halt = { 0x0009 }, dup = { 0x0149 }, drop = { 0x00C9 },
	["push.wp"] = { 0x0060, "i16" }, ["push.d.pop"] = { 0x0003, "i16" }, ["pop.sp.d"] = { 0x0081, "i16" },
	["memcpy.sp"] = { 0x0002, "i16i16" }, ["memcpy.sp.d"] = { 0x0082, "i16i16" }, ["memcpy.wp"] = { 0x0042, "i16i16" },
	mul = { 0x0086 }, div = { 0x00C6 }, land = { 0x0286 }, lor = { 0x02C6 }, ["cvt.w.s"] = { 0x0005 },
	["cvt.s.w"] = { 0x0055 }, ["sltz.s"] = { 0x0195 }, ["sgez.s"] = { 0x0295 }, ["sub.s"] = { 0x0056 },
	["div.s"] = { 0x00D6 }, mod = { 0x0106 }, ["mod.s"] = { 0x0116 },
	sin = { 0x0189 }, cos = { 0x01C9 }, degr = { 0x0209 }, radd = { 0x0249 },
	b = { 0x0007, "rel16" }, beqz = { 0x0047, "rel16" }, bnez = { 0x0087, "rel16" },
	jal32 = { 0x000B, "ssub_rel32" }, syscall = { 0x000A, "ssub_i16" },
}

local function size_of(ins)
	local k = OP[ins[1]][2]
	if k == nil then return 1 end
	if k == "i32" or k == "f32" or k == "ssub_rel32" then return 3 end
	if k == "i16i16" then return 3 end
	return 2
end

local function u16(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
local function i32(v) v = v % 4294967296; return u16(v % 65536) .. u16(math.floor(v / 65536)) end

-- asm({ {"push", 2}, "label", {"b", "label"}, ... }, {triggers = {[key] = "label"}, work = n})
local function asm(src, opt)
	opt = opt or {}
	local trig = opt.triggers or { [0] = "start" }
	local nt = 0
	for _ in pairs(trig) do nt = nt + 1 end
	local e0 = 4 * nt + 10 -- PUBLIC: first code entry after the trigger table (Bdxio encoder)
	local labels, e = {}, e0
	for _, ins in ipairs(src) do
		if type(ins) == "string" then labels[ins] = e else e = e + size_of(ins) end
	end
	local out, e2 = {}, e0
	for _, ins in ipairs(src) do
		if type(ins) ~= "string" then
			local d = OP[ins[1]]
			local code, k, sz = d[1], d[2], size_of(ins)
			local function rel(l) return labels[l] - e2 - sz end
			if k == nil then out[#out + 1] = u16(code)
			elseif k == "i32" then out[#out + 1] = u16(code) .. i32(ins[2])
			elseif k == "f32" then out[#out + 1] = u16(code) .. i32(BdxVM.f2b(ins[2]))
			elseif k == "i16" then out[#out + 1] = u16(code) .. u16(ins[2])
			elseif k == "i16i16" then out[#out + 1] = u16(code) .. u16(ins[2]) .. u16(ins[3])
			elseif k == "rel16" then out[#out + 1] = u16(code) .. u16(rel(ins[2]))
			elseif k == "ssub_rel32" then out[#out + 1] = u16(code + ins[2] * 64) .. i32(rel(ins[3]))
			elseif k == "ssub_i16" then out[#out + 1] = u16(code + ins[2] * 64) .. u16(ins[3]) end
			e2 = e2 + sz
		end
	end
	local hdr = { ("test"):rep(1) .. string.rep("\0", 12), i32(opt.work or 64), i32(512), i32(512) }
	local keys = {}
	for key in pairs(trig) do keys[#keys + 1] = key end
	table.sort(keys)
	for _, key in ipairs(keys) do hdr[#hdr + 1] = i32(key) .. i32(labels[trig[key]]) end
	hdr[#hdr + 1] = i32(0) .. i32(0)
	return table.concat(hdr) .. table.concat(out), labels
end

local function run(src, opt, calls)
	local bytes, labels = asm(src, opt)
	local prog = BdxVM.load(bytes)
	local log = {}
	local vm = BdxVM.new(prog, calls or {}, function(line) log[#log + 1] = line end)
	return vm, prog, log, labels
end

check.run("push / add / pop.wp", function()
	local vm = run({ "start", { "push", 2 }, { "push", 3 }, "add_", { "add" }, { "pop.wp", 0 }, { "ret" } })
	local th, r = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(r, "done")
	check.eq(BdxVM.peek(vm, BdxVM.WORK + 0), 5)
	check.eq(#th.stack, 0)
end)

check.run("float immediate", function()
	local vm = run({ "start", { "push.s", 0.75 }, { "pop.wp", 4 }, { "ret" } })
	BdxVM.trigger(vm, 0, {}, 100)
	check.eq(BdxVM.b2f(BdxVM.peek(vm, BdxVM.WORK + 4)), 0.75)
end)

check.run("negative immediate", function()
	local vm = run({ "start", { "push", -1 }, { "pop.wp", 8 }, { "ret" } })
	BdxVM.trigger(vm, 0, {}, 100)
	check.eq(BdxVM.peek(vm, BdxVM.WORK + 8), -1)
end)

check.run("branch beqz taken and not taken", function()
	local function prog(v)
		return { "start", { "push", v }, { "beqz", "zero" }, { "push", 11 }, { "pop.wp", 0 }, { "ret" },
			"zero", { "push", 22 }, { "pop.wp", 0 }, { "ret" } }
	end
	local vm = run(prog(0))
	BdxVM.trigger(vm, 0, {}, 100)
	check.eq(BdxVM.peek(vm, BdxVM.WORK), 22)
	vm = run(prog(5))
	BdxVM.trigger(vm, 0, {}, 100)
	check.eq(BdxVM.peek(vm, BdxVM.WORK), 11)
end)

check.run("jal32 / ret keep the stack depth and the frame", function()
	local vm = run({ "start", { "push", 7 }, { "pop.sp", 0 }, { "push", 40 }, { "jal32", 4, "fn" },
		{ "push.d.sp", 0 }, { "pop.wp", 4 }, { "ret" },
		"fn", { "pop.sp", 0 }, { "push.d.sp", 0 }, { "push", 2 }, { "add" }, { "pop.wp", 0 }, { "ret" } })
	local th, r = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(r, "done")
	check.eq(BdxVM.peek(vm, BdxVM.WORK + 0), 42)
	check.eq(BdxVM.peek(vm, BdxVM.WORK + 4), 7) -- caller's frame slot 0 untouched by the callee's
	check.eq(#th.stack, 0)
end)

check.run("jal32 k moves the frame k WORDS (EXE: frame += k * 4; plan 3 Task 5)", function()
	-- caller: slot 4 = 9; jal32 2 -> the callee's slot 0 is the caller's slot 8 (2 words on), not its byte 2
	local vm = run({ "start", { "push", 9 }, { "pop.sp", 4 }, { "push", 11 }, { "jal32", 2, "fn" },
		{ "push.d.sp", 4 }, { "pop.wp", 0 }, { "push.d.sp", 8 }, { "pop.wp", 4 }, { "ret" },
		"fn", { "pop.sp", 0 }, { "ret" } })
	local _, r = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(r, "done")
	check.eq(BdxVM.peek(vm, BdxVM.WORK + 0), 9, "the caller's slot 4 untouched")
	check.eq(BdxVM.peek(vm, BdxVM.WORK + 4), 11, "the callee's slot 0 = the caller's slot 8")
end)

check.run("Fix round 1: kill from inside a context's own call: it runs on to its next halt, then ends (EXE)", function()
	-- trap 1,8 (obj_act_start, 2 in) answered by a handler that kills its caller (as BossObj.act_start's end_act does)
	local vm = run({ "start",
		{ "push", 0 }, { "push", 0 }, { "syscall", 1, 8 },
		{ "push", 3 }, { "pop.wp", 0 }, { "halt" }, { "push", 4 }, { "pop.wp", 0 }, { "ret" } }, nil,
		{ [1] = { [8] = function(v, _, th) BdxVM.kill(v, th) end } })
	local th, r = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(r, "done", "the halt ends it")
	check.eq(BdxVM.peek(vm, BdxVM.WORK), 3, "the steps after the call ran")
	check.eq(th.pc, nil)
	check.eq(BdxVM.resume(vm, th), "done", "never resumed")
	check.eq(BdxVM.peek(vm, BdxVM.WORK), 3)
end)

check.run("syscall stub out-count", function()
	-- trap_random_range = set 0 id 18, 2 in 1 out (PUBLIC, BdxTraps.cs)
	local vm, _, log = run({ "start", { "push", 1 }, { "push", 9 }, { "syscall", 0, 18 }, { "halt" }, { "ret" } })
	local th, r = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(r, "yield")
	check.eq(#th.stack, 1)
	local calls = 0
	for _, l in ipairs(log) do if l:find("^CALL 0,18 trap_random_range in=2") then calls = calls + 1 end end
	check.eq(calls, 1)
end)

check.run("syscall handler gets args in push order and its results", function()
	local seen
	local calls = { [1] = { [39] = function(_, args) seen = args; return { 77 } end } } -- trap_obj_unit_arg
	local vm = run({ "start", { "push", 5 }, { "push", 2 }, { "syscall", 1, 39 }, { "pop.wp", 0 }, { "ret" } }, nil, calls)
	BdxVM.trigger(vm, 0, {}, 100)
	check.eq(seen[1], 5)
	check.eq(seen[2], 2)
	check.eq(BdxVM.peek(vm, BdxVM.WORK), 77)
end)

check.run("trigger args are on the stack; halt yields and resume goes on", function()
	local vm = run({ "start", { "pop.sp", 0 }, "loop", { "push.d.sp", 0 }, { "push", 1 }, { "add" }, { "pop.sp", 0 },
		{ "push.d.sp", 0 }, { "pop.wp", 0 }, { "halt" }, { "b", "loop" } })
	local th, r = BdxVM.trigger(vm, 0, { 10 }, 100)
	check.eq(r, "yield")
	check.eq(BdxVM.peek(vm, BdxVM.WORK), 11)
	check.eq(BdxVM.step_all(vm, 100)[th.tag], "yield")
	check.eq(BdxVM.peek(vm, BdxVM.WORK), 12)
	check.eq(#th.stack, 0)
end)

check.run("step limit stops a runaway loop", function()
	local vm = run({ "start", "x", { "b", "x" } })
	local _, r = BdxVM.trigger(vm, 0, {}, 50)
	check.eq(r, "limit")
end)

check.run("trigger table", function()
	local _, prog, _, labels = run({ "a", { "ret" }, "b_", { "ret" } }, { triggers = { [0] = "a", [1] = "b_" } })
	check.eq(prog.triggers[0], labels.a)
	check.eq(prog.triggers[1], labels.b_)
	check.eq(prog.name, "test")
	check.eq(prog.work_size, 64)
end)

check.run("words several machines have in common: from SHARED on, only with vm.shared, and nothing else of them", function()
	local src = { "start", { "ret" } }
	local a, b, c = run(src), run(src), run(src)
	local at, last = BdxVM.SHARED, BdxVM.SHARED_END - 4
	a.shared = {}; b.shared = a.shared
	BdxVM.poke(a, at, 7); BdxVM.poke(b, last, 4294967295); BdxVM.poke(c, at, 9)
	check.eq(BdxVM.peek(b, at), 7); check.eq(BdxVM.peek(a, last), -1); check.eq(BdxVM.peek(c, at), 9); check.eq(BdxVM.peek(a, at + 4), 0)
	BdxVM.poke(a, at - 4, 5); BdxVM.poke(a, BdxVM.SHARED_END, 5); BdxVM.poke(a, BdxVM.WORK, 5)
	check.eq(BdxVM.peek(b, at - 4), 0); check.eq(BdxVM.peek(b, BdxVM.SHARED_END), 0); check.eq(BdxVM.peek(b, BdxVM.WORK), 0)
end)

check.run("vm.after runs once a slice, when it is over", function()
	local seen = {}
	local function add(vm) BdxVM.poke(vm, BdxVM.WORK + 4, BdxVM.peek(vm, BdxVM.WORK)) end
	local vm = run({ "start", { "syscall", 1, 5 }, { "push", 5 }, { "pop.wp", 0 }, { "ret" } }, nil, { [1] = { [5] = function(v)
		v.after = { add, function() seen[#seen + 1] = 1 end }
		return {}
	end } })
	BdxVM.trigger(vm, 0, {}, 100)
	check.eq(#seen, 1); check.eq(BdxVM.peek(vm, BdxVM.WORK + 4), 5, "after all it did")
	BdxVM.trigger(vm, 0, {}, 100); check.eq(#seen, 2)
end)

check.run("disasm spelling", function()
	local _, prog = run({ "start", { "push.s", 0.75 }, { "push", -1 }, { "pop.wp", 8 }, { "syscall", 2, 76 },
		{ "jal32", 4, "start" }, { "b", "start" } })
	local d = BdxVM.disasm(prog)
	check.eq(d[1], "push.s 0.75")
	check.eq(d[2], "push -1")
	check.eq(d[3], "pop.wp W8")
	check.eq(d[4], "syscall 2, 76")
	check.eq(d[5], "jal32 4, L" .. prog.triggers[0])
	check.eq(d[6], "b L" .. prog.triggers[0])
end)

check.run("disasm float spelling is the shortest round trip (Bdxio / .NET)", function()
	local _, prog = run({ "start", { "push.s", 118.8 }, { "push.s", 13.200001 }, { "push.s", -0.008727 }, { "ret" } })
	local d = BdxVM.disasm(prog)
	check.eq(d[1], "push.s 118.8")
	check.eq(d[2], "push.s 13.200001")
	check.eq(d[3], "push.s -0.008727")
end)

check.run("float bits round trip", function()
	for _, v in ipairs({ 0, 1, -1, 0.75, 0.4, 3.1415927, -1e-20, 1e30, 13.2 }) do
		local b = BdxVM.f2b(v)
		check.eq(BdxVM.f2b(BdxVM.b2f(b)), b)
	end
	check.eq(BdxVM.f2b(1.0), 0x3F800000)
	check.eq(BdxVM.f2b(-2.0), -1073741824) -- 0xC0000000 as signed int32
end)

-- ---- Task 1 (plan 2): contexts, review fixes ----
-- Runs `src` as trigger 0 and returns th, result, vm, log.
local function go(src, opt, setup)
	local vm, _, log = run(src, opt)
	if setup then setup(vm) end
	local th, r = BdxVM.trigger(vm, 0, {}, 1000)
	return th, r, vm, log
end
local W = BdxVM.WORK

check.run("damage trigger keeps main's halted context", function()
	-- trigger 0 = main: slot 0 = 7, one value (99) left on its stack, halt; afterwards reads both
	-- trigger 6 = damage: writes 5 to work 0, ret
	local vm = run({ "main", { "push", 7 }, { "pop.sp", 0 }, { "push", 99 }, { "halt" },
		{ "push.d.sp", 0 }, { "pop.wp", 4 }, { "pop.wp", 8 }, { "halt" }, { "ret" },
		"dmg", { "push", 5 }, { "pop.wp", 0 }, { "ret" } }, { triggers = { [0] = "main", [6] = "dmg" } })
	local main, r = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(r, "yield")
	local d, r2 = BdxVM.trigger(vm, 6, {}, 100)
	check.eq(r2, "done")
	check.eq(BdxVM.peek(vm, W), 5)
	check.eq(#vm.threads, 1) -- only main stays
	check.eq(vm.threads[1], main)
	check.eq(#main.stack, 1)
	check.eq(BdxVM.step_all(vm, 100)[main.tag], "yield")
	check.eq(BdxVM.peek(vm, W + 4), 7) -- slot 0 survived the damage run
	check.eq(BdxVM.peek(vm, W + 8), 99) -- and so did its stack value
	check.eq(d.pc, nil)
	check.eq(main.base == d.base, false)
end)

check.run("spawned thread runs each frame", function()
	local vm, _, _, labels = run({ "start", { "ret" }, "worker", { "push.d.wp", 0 }, { "push", 1 }, { "add" },
		{ "pop.wp", 0 }, { "halt" }, { "b", "worker" } })
	local th = BdxVM.spawn(vm, labels.worker, {}, "w")
	check.eq(BdxVM.peek(vm, W), 0) -- nothing runs before step_all
	for i = 1, 3 do check.eq(BdxVM.step_all(vm, 100).w, "yield"); check.eq(BdxVM.peek(vm, W), i) end
	check.eq(#vm.threads, 1)
	check.eq(vm.threads[1], th)
end)

check.run("finished contexts are dropped and their frames reused", function()
	local vm = run({ "start", { "ret" } })
	local a = BdxVM.trigger(vm, 0, {}, 10)
	local b = BdxVM.trigger(vm, 0, {}, 10)
	check.eq(#vm.threads, 0)
	check.eq(a.base, b.base)
end)

local function word(vm, th, off) return BdxVM.peek(vm, th.base + off) end

check.run("memcpy.sp copies 16 bytes from a popped address", function()
	local th, _, vm = go({ "start", { "push.wp", 0 }, { "memcpy.sp", 16, 8 }, { "ret" } }, nil, function(vm)
		for i = 0, 3 do BdxVM.poke(vm, W + i * 4, 100 + i) end
	end)
	for i = 0, 3 do check.eq(word(vm, th, 8 + i * 4), 100 + i) end
	check.eq(word(vm, th, 24), 0)
	check.eq(#th.stack, 0)
end)

check.run("memcpy.sp.d goes through the pointer in slot 0", function()
	local th, _, vm = go({ "start", { "push", W + 64 }, { "pop.sp", 0 }, { "push.wp", 0 }, { "memcpy.sp.d", 16, 4 },
		{ "ret" } }, nil, function(vm) for i = 0, 3 do BdxVM.poke(vm, W + i * 4, 200 + i) end end)
	for i = 0, 3 do check.eq(BdxVM.peek(vm, W + 64 + 4 + i * 4), 200 + i) end
	check.eq(#th.stack, 0)
end)

check.run("memcpy with an odd size logs BDX odd size", function()
	local _, _, _, log = go({ "start", { "push.wp", 0 }, { "memcpy.sp", 6, 0 }, { "ret" } })
	local n = 0
	for _, l in ipairs(log) do if l:find("BDX odd size", 1, true) then n = n + 1 end end
	check.eq(n, 1)
end)

check.run("push.d.pop adds the offset", function()
	local _, _, vm = go({ "start", { "push.wp", 0 }, { "push.d.pop", 8 }, { "pop.wp", 100 }, { "ret" } }, nil,
		function(vm) BdxVM.poke(vm, W + 8, 1234); BdxVM.poke(vm, W, 55) end)
	check.eq(BdxVM.peek(vm, W + 100), 1234)
end)

-- one binary op on two pushed values -> work 0
local function binop(op, x, y, isfloat)
	local push = isfloat and "push.s" or "push"
	local _, _, vm = go({ "start", { push, x }, { push, y }, { op }, { "pop.wp", 0 }, { "ret" } })
	local v = BdxVM.peek(vm, W)
	return isfloat and BdxVM.b2f(v) or v
end

check.run("sub / div / sub.s / div.s take the top as right operand", function()
	check.eq(binop("sub", 7, 2), 5)
	check.eq(binop("div", 7, 2), 3)
	check.eq(binop("div", -7, 2), -3)
	check.eq(binop("sub.s", 7.0, 2.0, true), 5.0)
	check.eq(binop("div.s", 7.0, 2.0, true), 3.5)
end)

check.run("div by zero leaves what was to be divided (EXE)", function()
	check.eq(binop("div", 7, 0), 7)
	check.eq(binop("div.s", 7.0, 0.0, true), 7)
end)

check.run("cvt.w.s int to float", function()
	local _, _, vm = go({ "start", { "push", 3 }, { "cvt.w.s" }, { "pop.wp", 0 }, { "ret" } })
	check.eq(BdxVM.b2f(BdxVM.peek(vm, W)), 3.0)
end)

check.run("cvt.s.w truncates toward zero (-2.7 -> -2)", function()
	local function cv(f)
		local _, _, vm = go({ "start", { "push.s", f }, { "cvt.s.w" }, { "pop.wp", 0 }, { "ret" } })
		return BdxVM.peek(vm, W)
	end
	check.eq(cv(-2.7), -2)
	check.eq(cv(2.7), 2)
end)

check.run("sltz.s / sgez.s on -0.5 and 0.0", function()
	local function un(op, f)
		local _, _, vm = go({ "start", { "push.s", f }, { op }, { "pop.wp", 0 }, { "ret" } })
		return BdxVM.peek(vm, W)
	end
	check.eq(un("sltz.s", -0.5), 1)
	check.eq(un("sltz.s", 0.0), 0)
	check.eq(un("sgez.s", -0.5), 0)
	check.eq(un("sgez.s", 0.0), 1)
end)

check.run("land / lor give 0 / 1", function()
	check.eq(binop("land", 5, 7), 1)
	check.eq(binop("land", 5, 0), 0)
	check.eq(binop("lor", 0, 0), 0)
	check.eq(binop("lor", 0, 9), 1)
end)

check.run("mul wraps like 32-bit", function()
	local x, y = 0x12345678, 0x9ABCDEF1
	-- low 32 bits from 16-bit halves: (xl*yl + ((xh*yl + xl*yh) mod 2^16) * 2^16) mod 2^32
	local xl, xh, yl, yh = x % 65536, math.floor(x / 65536), y % 65536, math.floor(y / 65536)
	local want = require("bit").tobit(xl * yl + ((xh * yl + xl * yh) % 65536) * 65536)
	check.eq(binop("mul", x, y), want)
	check.eq(binop("mul", 0x7FFFFFFF, 0x7FFFFFFF), 1) -- (2^31 - 1)^2 = 1 mod 2^32
	check.eq(binop("mul", -3, 5), -15)
end)

check.run("f2b rounds ties to even", function()
	check.eq(BdxVM.f2b(1 + 2 ^ -24), 0x3F800000) -- halfway 1.0 / 1.0+2^-23: even mantissa 0 wins
	check.eq(BdxVM.f2b(1 + 3 * 2 ^ -24), 0x3F800002) -- halfway mant 1 / 2: even mantissa 2 wins
	check.eq(BdxVM.f2b(1 + 2 ^ -24 + 2 ^ -40), 0x3F800001) -- above halfway rounds up
end)

check.run("bdxcalls load failure raises, naming the file", function()
	local name, mine = "kh2sora.core.bdxcalls", "kh2sora.core.bdxvm"
	local savedc, savedv, savedp = package.loaded[name], package.loaded[mine], package.preload[name]
	local function try(loader)
		package.loaded[name], package.loaded[mine] = nil, nil
		package.preload[name] = loader
		local ok, err = pcall(require, mine)
		package.loaded[name], package.loaded[mine], package.preload[name] = savedc, savedv, savedp
		return ok, tostring(err)
	end
	local ok, err = try(function() return nil end)
	check.eq(ok, false)
	check.eq(err:find("bdxcalls", 1, true) ~= nil, true)
	ok, err = try(function() error("boom bdxcalls") end)
	check.eq(ok, false)
	check.eq(err:find("boom", 1, true) ~= nil, true)
end)

check.run("coverage counts executed instructions and ops", function()
	local th, _, vm = go({ "start", { "push", 1 }, { "pop.wp", 0 }, { "ret" }, "never", { "halt" }, { "ret" } })
	local c = BdxVM.coverage(vm)
	check.eq(c.executed, 3)
	check.eq(c.total, 3) -- "never" is not reachable from a trigger
	check.eq(c.by_op.push, 1)
	check.eq(c.static_by_op["pop.wp"], 1)
	check.eq(th.pc, nil)
end)

check.run("frame overflow is logged once per context", function()
	local th, _, _, log = go({ "start", { "push", 1 }, { "pop.sp", 600 }, { "push.d.sp", 600 }, { "drop" },
		{ "push", 1 }, { "pop.sp", 508 }, { "ret" } })
	local n = 0
	for _, l in ipairs(log) do if l == "BDX frame overflow " .. th.tag then n = n + 1 end end
	check.eq(n, 1)
	local _, _, _, log2 = go({ "start", { "push", 1 }, { "pop.sp", 508 }, { "ret" } }) -- last word of 512: fine
	check.eq(#log2, 0)
end)

check.run("entries is a set and coverage counting can be switched off", function()
	local vm = run({ "start", { "push", 1 }, { "pop.wp", 0 }, { "ret" } })
	for _ = 1, 3 do BdxVM.trigger(vm, 0, {}, 100) end
	local n = 0
	for _ in pairs(vm.entries) do n = n + 1 end
	check.eq(n, 1)
	check.eq(BdxVM.coverage(vm).executed, 3)
	local off = run({ "start", { "push", 1 }, { "pop.wp", 0 }, { "ret" } })
	off.count_coverage = false
	BdxVM.trigger(off, 0, {}, 100)
	check.eq(BdxVM.peek(off, W), 1) -- it still runs
	local c = BdxVM.coverage(off)
	check.eq(c.executed, 0)
	check.eq(next(c.by_op), nil)
	check.eq(c.total, 3)
end)

check.run("two live contexts from one trigger get different tags", function()
	local vm = run({ "start", { "halt" }, { "b", "start" } })
	local a = BdxVM.trigger(vm, 0, {}, 100)
	local b = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(a.tag, "trigger0#1")
	check.eq(b.tag, "trigger0#2")
	local res = BdxVM.step_all(vm, 100)
	check.eq(res[a.tag], "yield")
	check.eq(res[b.tag], "yield")
	check.eq(BdxVM.spawn(vm, 0, {}).tag ~= BdxVM.spawn(vm, 0, {}).tag, true)
end)

-- Task 0 item 1 (plan 3): a known call without a handler and an unknown call log ONCE per VM (a fight), with a count
check.run("an unregistered call and an unknown call log once per VM and keep a count", function()
	-- trap_random_range = set 0 id 18 (known, no handler here); set 0 id 4000 = not in the call table
	local vm, _, log = run({ "start", "loop", { "push", 1 }, { "push", 9 }, { "syscall", 0, 18 }, { "drop" },
		{ "syscall", 0, 4000 }, { "halt" }, { "b", "loop" } })
	BdxVM.trigger(vm, 0, {}, 100)
	for _ = 1, 5 do BdxVM.step_all(vm, 100) end
	local known, unknown = 0, 0
	for _, l in ipairs(log) do
		if l:find("^CALL 0,18 ") then known = known + 1 end
		if l:find("^CALL 0,4000 %? unknown") then unknown = unknown + 1 end
	end
	check.eq(known, 1, "the stub line once")
	check.eq(unknown, 1, "the unknown line once")
	check.eq(#vm.unknown, 1, "vm.unknown once")
	check.eq(vm.calln["0,18"], 6, "count kept")
	check.eq(vm.calln["0,4000"], 6, "count kept")
	vm.call_log_all = true -- the dry run's mode: every line
	BdxVM.step_all(vm, 100)
	known = 0
	for _, l in ipairs(log) do if l:find("^CALL 0,18 ") then known = known + 1 end end
	check.eq(known, 2)
end)

-- Task 0 item 2: a cap on live contexts per VM, and a step budget across contexts
check.run("context cap: over it a spawn / trigger is refused, one log line per VM", function()
	local vm, _, log = run({ "start", { "halt" }, { "b", "start" } })
	vm.max_ctx = 3
	check.eq(BdxVM.MAX_CTX >= 32, true, "the default has headroom over the dry run's 8")
	for _ = 1, 3 do check.eq(BdxVM.spawn(vm, 0, {}) ~= nil, true) end
	check.eq(BdxVM.spawn(vm, 0, {}), nil, "the 4th is refused")
	local th, r = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(th, nil); check.eq(r, "refused")
	local n = 0
	for _, l in ipairs(log) do if l:find("^BDX context cap 3") then n = n + 1 end end
	check.eq(n, 1, "one line")
	check.eq(vm.refused, 2)
	-- an owned context (an act thread) counts too; releasing it frees a place
	local vm2 = run({ "start", { "halt" }, { "b", "start" } })
	vm2.max_ctx = 1
	local a = BdxVM.own(vm2, BdxVM.spawn(vm2, 0, {}))
	check.eq(BdxVM.spawn(vm2, 0, {}), nil)
	BdxVM.release(vm2, a)
	check.eq(BdxVM.spawn(vm2, 0, {}) ~= nil, true)
end)

check.run("step budget: once spent, the rest wait (still live) until it is filled again; one log line per VM", function()
	local vm, _, log, L = run({ "start", { "ret" }, "w", { "push.d.wp", 0 }, { "push", 1 }, { "add" }, { "pop.wp", 0 },
		{ "halt" }, { "b", "w" } })
	local a = BdxVM.spawn(vm, L.w, {}, "a")
	local b = BdxVM.spawn(vm, L.w, {}, "b")
	vm.budget = 7 -- a's first run is 5 steps: b gets 2, not enough to reach its halt
	local res = BdxVM.step_all(vm, 100)
	check.eq(res.a, "yield")
	check.eq(res.b, "budget")
	check.eq(BdxVM.peek(vm, W), 1, "only a added (b stopped before its store)")
	check.eq(b.pc ~= nil, true, "b is still live")
	res = BdxVM.step_all(vm, 100)
	check.eq(res.a, nil, "nothing ran: the budget is spent")
	check.eq(#vm.threads, 2)
	vm.budget = 100
	res = BdxVM.step_all(vm, 100)
	check.eq(res.a, "yield"); check.eq(res.b, "yield")
	check.eq(#b.stack, 0)
	check.eq(BdxVM.peek(vm, W), 2, "b went on where it stopped: it adds 1 to the 1 it read before the budget ran out")
	local n = 0
	for _, l in ipairs(log) do if l:find("^BDX step budget") then n = n + 1 end end
	check.eq(n, 1, "one line")
end)

-- the script machine's sums as KH2 does them (EXE, group 9; every step rounded to a float)
local PI, PIO2 = BdxVM.b2f(0x40490FDB), BdxVM.b2f(0x3FC90FDB)
local function sum(op, x, y)
	local src = { "start", { "push.s", x } }
	if y then src[#src + 1] = { "push.s", y } end
	src[#src + 1] = { op }; src[#src + 1] = { "pop.wp", 0 }; src[#src + 1] = { "ret" }
	local vm = run(src)
	BdxVM.trigger(vm, 0, {}, 100)
	return BdxVM.b2f(BdxVM.peek(vm, BdxVM.WORK))
end

check.run("cos: exactly 0 for -90 degrees, else the wrapped angle's", function()
	check.eq(sum("cos", -PIO2), 0)
	check.eq(sum("cos", sum("degr", -90)), 0, "an angle made of degrees")
	check.near(sum("cos", sum("degr", 270)), 0, 1e-6)
	check.eq(sum("cos", PIO2) ~= 0, true, "+90 is not: a float's half pi")
	check.near(sum("cos", PIO2), 7.55e-8, 1e-9, "(with the rounding of its floats)")
	check.near(sum("cos", 0), 1, 1e-7)
	check.near(sum("cos", 3), math.cos(3), 1e-6)
	check.near(sum("cos", 7), math.cos(7), 1e-6, "wrapped")
	check.near(sum("cos", -2), math.cos(2), 1e-6)
end)

check.run("sin wraps its angle first", function()
	for _, x in ipairs({ 0, 1, -1, 3, 4, 7 }) do check.near(sum("sin", x), math.sin(x), 1e-6, x) end
	check.near(sum("sin", 2 * PI), -2.384e-7, 1e-9, "a whole turn, with the rounding of its floats")
end)

check.run("degr wraps its answer into -pi .. pi, radd does not", function()
	check.near(sum("degr", 90), math.pi / 2, 1e-6)
	check.near(sum("degr", -90), -math.pi / 2, 1e-6)
	check.near(sum("degr", 270), -math.pi / 2, 1e-6)
	check.near(sum("degr", 360), 0, 1e-6)
	check.near(sum("degr", 450), math.pi / 2, 1e-6)
	check.near(sum("radd", 7), math.deg(7), 1e-4)
end)

check.run("a division by 0 leaves what was to be divided", function()
	check.eq(sum("div.s", 2.5, 0), 2.5)
	check.eq(sum("div.s", -7, 0), -7)
	check.eq(sum("div.s", 5, 2), 2.5)
	local function whole(x, y)
		local vm = run({ "start", { "push", x }, { "push", y }, { "div" }, { "pop.wp", 0 }, { "ret" } })
		BdxVM.trigger(vm, 0, {}, 100)
		return BdxVM.peek(vm, BdxVM.WORK)
	end
	check.eq(whole(9, 0), 9)
	check.eq(whole(-9, 2), -4)
	check.eq(whole(9, -2147483648), 9, "the exe asks whether these bits are 0 as a float: -0 is")
end)

-- Opt-in: every instruction of a real script against Bdxio's text (labels, comments, data and push label names ignored).
local bdx, txt = os.getenv("KH2SORA_BDX"), os.getenv("KH2SORA_BDX_TXT")
if bdx and txt then
	check.run("real disasm matches Bdxio", function()
		local f = assert(io.open(bdx, "rb")); local bytes = f:read("*a"); f:close()
		local want, starts, in_text = {}, {}, false
		for line in io.lines(txt) do
			local rev = line:match("^; codeRevealer:(.*)$")
			if rev then for n in rev:gmatch("%-l (%d+)") do starts[#starts + 1] = tonumber(n) end end
			if line:match("^ section %.text") then in_text = true
			elseif line:match("^ section ") then in_text = false
			elseif in_text and line:match("^ %a") then
				local ins = line:gsub(";.*$", ""):gsub("%s+$", ""):gsub("^ ", "")
				if not ins:match("^d[bw] ") then want[#want + 1] = (ins:gsub("^push L", "push ")) end
			end
		end
		local got = BdxVM.disasm(BdxVM.load(bytes), starts)
		local bad = 0
		for i = 1, math.max(#want, #got) do
			local g = got[i] and got[i]:gsub("^push L", "push ")
			if g ~= want[i] then
				bad = bad + 1
				if bad <= 5 then print(("  line %d: got %s want %s"):format(i, tostring(g), tostring(want[i]))) end
			end
		end
		print(("  real disasm: %d instructions, %d differ"):format(#want, bad))
		check.eq(bad, 0)
		check.eq(#got, #want)
	end)
else
	print("SKIP real disasm (set KH2SORA_BDX and KH2SORA_BDX_TXT)")
end
