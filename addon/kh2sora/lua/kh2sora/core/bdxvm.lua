-- KH2 AI bytecode ("BDX") interpreter: runs a boss's own AI script, taken from the player's own build, server side.
-- Pure: no GMod globals except `bit` (LuaJIT and GMod both have it).
-- Under GMod: include("kh2sora/core/bdxvm.lua"); under LuaJIT tests: require("kh2sora.core.bdxvm").
--
-- Encoding: PUBLIC, OpenKh.Command.Bdxio (MIT): 16-bit little-endian words; opcode = bits 0-3, sub = bits 4-5,
-- ssub = bits 6-15; Imm16 = 1 word (signed), Imm32 / Float32 = 2 words (low first); relative targets =
-- entry + size + imm. Code entry E is at file byte 16 + 2E. Header: name[16], work, stack, temp (int32),
-- trigger records {key, entry} up to {0, 0}.
-- Semantics (stack effects, addressing) are not in OpenKH: read from how Roxas' script (B_EX390) uses them,
-- GUESS until traced in the exe (plan 2):
--   .sp = frame slot (sp + n); .wp = work memory n; .bd = code word n (program bytes); .sp.d = (pointer in slot 0) + n;
--   push.X = address, push.d.X = 32-bit value there, pop.X = store, memcpy.X size, n = pop source, copy size bytes;
--   push.d.pop n = pop address, push value at address + n; memcpy 0 = pop value, pop address, store;
--   memcpy k (k > 0) = pop source, pop destination, copy k bytes; jal(32) k = call with the frame moved by k words (4k bytes: EXE; until plan 3 Task 5 we moved it k bytes, so a
--   callee's pops overwrote its caller's slots k..). KH2 also writes the return pc and k at the new frame -4 / -8 and
--   the sentinel 0x3f3f3f40 at those offsets plus the frame size (EXE cases 8 / 0xB); ours keeps them in
--   th.rstack instead and writes nothing there (a script that read those words would differ: Roxas' does not);
--   halt = wait for the next frame (trigger returns "yield", step_all() goes on); ret with no caller = context done.
--   Every trigger / spawn is its own context; contexts share memory, calls and the program.
-- Values are raw 32-bit words (signed Lua numbers); floats are kept as their IEEE-754 bits.
local bit = bit or require("bit")
local band, bor, bxor, bnot, lshift, rshift, arshift, tobit =
	bit.band, bit.bor, bit.bxor, bit.bnot, bit.lshift, bit.rshift, bit.arshift, bit.tobit

local BdxVM = {}

BdxVM.PROG = 0x00000000 -- program bytes (file offset)
BdxVM.WORK = 0x01000000 -- work memory
BdxVM.FRAME = 0x02000000 -- frame (sp) memory
BdxVM.SCRATCH = 0x03000000 -- engine call outputs
BdxVM.SHARED = 0x06000000 -- words that several machines have in common (vm.shared), up to
BdxVM.SHARED_END = 0x06100000

-- No pcall: a missing or broken bdxcalls.lua must stop the load, naming the file (a silent {} hid every call).
local CALLS
if include then CALLS = include("kh2sora/core/bdxcalls.lua") else CALLS = require("kh2sora.core.bdxcalls") end
if type(CALLS) ~= "table" then error("bdxvm: kh2sora/core/bdxcalls.lua did not load (got " .. type(CALLS) .. ")", 2) end
BdxVM.CALLS = CALLS

-- Contexts: one shared memory per vm; every thread (a trigger run, a script-started thread, an act callback) is a
-- context {pc, base, sp, rstack, stack, tag} with its own operand stack, return stack and frame region
-- (prog.stack_size bytes at FRAME + n * stack_size). GUESS: that KH2 gives each thread its own frame like this.
-- Float32 <-> bits, pure Lua.
local TWO23, TWO31, TWO32 = 2 ^ 23, 2 ^ 31, 2 ^ 32
local EXP = {} -- a normal float's bits: (2^23 + mantissa) x EXP[exponent]
for e = 1, 254 do EXP[e] = 2 ^ (e - 150) end
function BdxVM.b2f(b)
	local x = EXP[band(rshift(b, 23), 255)]
	if x then
		x = (band(b, TWO23 - 1) + TWO23) * x
		if tobit(b) < 0 then return -x end
		return x
	end
	local u = b % TWO32
	local sign = u >= TWO31 and -1 or 1
	local e = math.floor(u / TWO23) % 256
	local m = u % TWO23
	if e == 0 then return sign * m * 2 ^ -149 end
	if e == 255 then return m == 0 and sign * math.huge or 0 / 0 end
	return sign * (1 + m / TWO23) * 2 ^ (e - 127)
end

-- round half to even (EXE: GUESS that the PC build rounds float stores this way; the spike review says half-even)
local function rhe(x)
	local fl = math.floor(x)
	local d = x - fl
	if d > 0.5 then return fl + 1 end
	if d < 0.5 then return fl end
	return fl % 2 == 0 and fl or fl + 1
end

function BdxVM.f2b(f)
	if f == 0 and 1 / f > 0 then return 0 end
	if f ~= f then return 0x7FC00000 end
	local s = 0
	if f < 0 or (f == 0 and 1 / f < 0) then s = TWO31; f = -f end
	local u
	if f == 0 then u = 0
	elseif f == math.huge then u = 255 * TWO23
	else
		local m, e = math.frexp(f) -- f = m * 2^e, m in [0.5, 1)
		local E = e + 126
		if E <= 0 then
			u = rhe(f / 2 ^ -149)
		else
			local x = (m * 2 - 1) * TWO23
			local mant = math.floor(x) -- (rhe, written out: this is asked thousands of times a frame)
			local d = x - mant
			if d > 0.5 or d == 0.5 and mant % 2 == 1 then mant = mant + 1 end
			if mant >= TWO23 then mant = 0; E = E + 1 end
			if E >= 255 then u = 255 * TWO23 else u = E * TWO23 + mant end
		end
	end
	return tobit(s + u)
end
local b2f, f2b = BdxVM.b2f, BdxVM.f2b

-- Instruction table: PUBLIC, OpenKh BdxInstructionDescs.cs (order matters: first match wins).
-- {code, mask, name, size, args}; args: "s" ssub, "i" imm16, "I" imm32, "F" float32, "W" imm16 work, "A" imm16 code,
-- "R" imm16 relative, "R32" imm32 relative.
local DESCS = {
	{ 0x0000, 0x003F, "push", 3, { "I" } }, { 0x0010, 0x003F, "push.s", 3, { "F" } },
	{ 0x0020, 0xFFFF, "push.sp", 2, { "i" } }, { 0x0060, 0xFFFF, "push.wp", 2, { "W" } },
	{ 0x00A0, 0xFFFF, "push.sp.d", 2, { "i" } }, { 0x00E0, 0xFFFF, "push.bd", 2, { "A" } },
	{ 0x0030, 0xFFFF, "push.d.sp", 2, { "i" } }, { 0x0070, 0xFFFF, "push.d.wp", 2, { "W" } },
	{ 0x00B0, 0xFFFF, "push.d.sp.d", 2, { "i" } }, { 0x00F0, 0xFFFF, "push.d.bd", 2, { "A" } },
	{ 0x0001, 0xFFCF, "pop.sp", 2, { "i" } }, { 0x0041, 0xFFCF, "pop.wp", 2, { "W" } },
	{ 0x0081, 0xFFCF, "pop.sp.d", 2, { "i" } }, { 0x00C1, 0xFFCF, "pop.bd", 2, { "A" } },
	{ 0x0002, 0xFFCF, "memcpy.sp", 3, { "i", "i" } }, { 0x0042, 0xFFCF, "memcpy.wp", 3, { "i", "W" } },
	{ 0x0082, 0xFFCF, "memcpy.sp.d", 3, { "i", "i" } }, { 0x00C2, 0xFFCF, "memcpy.bd", 3, { "i", "A" } },
	{ 0x0003, 0x000F, "push.d.pop", 2, { "i" } }, { 0x0004, 0x000F, "memcpy", 1, { "s" } },
	{ 0x0005, 0xFFFF, "cvt.w.s", 1 }, { 0x0085, 0xFFFF, "neg", 1 }, { 0x00C5, 0xFFFF, "not", 1 },
	{ 0x0105, 0xFFFF, "seqz", 1 }, { 0x0145, 0xFFFF, "abs", 1 }, { 0x0185, 0xFFFF, "sltz", 1 },
	{ 0x01C5, 0xFFFF, "slez", 1 }, { 0x0205, 0xFFFF, "seqz", 1 }, { 0x0245, 0xFFFF, "snez", 1 },
	{ 0x0285, 0xFFFF, "sgez", 1 }, { 0x02C5, 0xFFFF, "sgtz", 1 },
	{ 0x0055, 0xFFFF, "cvt.s.w", 1 }, { 0x0095, 0xFFFF, "neg.s", 1 }, { 0x0155, 0xFFFF, "abs.s", 1 },
	{ 0x0195, 0xFFFF, "sltz.s", 1 }, { 0x01D5, 0xFFFF, "slez.s", 1 }, { 0x0215, 0xFFFF, "seqz.s", 1 },
	{ 0x0255, 0xFFFF, "snez.s", 1 }, { 0x0295, 0xFFFF, "sgez.s", 1 }, { 0x02D5, 0xFFFF, "sgtz.s", 1 },
	{ 0x0006, 0xFFFF, "add", 1 }, { 0x0046, 0xFFFF, "sub", 1 }, { 0x0086, 0xFFFF, "mul", 1 },
	{ 0x00C6, 0xFFFF, "div", 1 }, { 0x0106, 0xFFFF, "mod", 1 }, { 0x0146, 0xFFFF, "and", 1 },
	{ 0x0186, 0xFFFF, "or", 1 }, { 0x01C6, 0xFFFF, "xor", 1 }, { 0x0206, 0xFFFF, "sll", 1 },
	{ 0x0246, 0xFFFF, "sra", 1 }, { 0x0286, 0xFFFF, "land", 1 }, { 0x02C6, 0xFFFF, "lor", 1 },
	{ 0x0016, 0xFFFF, "add.s", 1 }, { 0x0056, 0xFFFF, "sub.s", 1 }, { 0x0096, 0xFFFF, "mul.s", 1 },
	{ 0x00D6, 0xFFFF, "div.s", 1 }, { 0x0116, 0xFFFF, "mod.s", 1 },
	{ 0x0007, 0xFFCF, "b", 2, { "R" } }, { 0x0047, 0xFFCF, "beqz", 2, { "R" } }, { 0x0087, 0xFFCF, "bnez", 2, { "R" } },
	{ 0x0008, 0x000F, "jal", 2, { "s", "R" } },
	{ 0x0009, 0xFFCF, "halt", 1 }, { 0x0049, 0xFFCF, "exit", 1 }, { 0x0089, 0xFFCF, "ret", 1 },
	{ 0x00C9, 0xFFCF, "drop", 1 }, { 0x0149, 0xFFCF, "dup", 1 }, { 0x0189, 0xFFCF, "sin", 1 },
	{ 0x01C9, 0xFFCF, "cos", 1 }, { 0x0209, 0xFFCF, "degr", 1 }, { 0x0249, 0xFFCF, "radd", 1 },
	{ 0x000A, 0x000F, "syscall", 2, { "s", "i" } }, { 0x000B, 0x000F, "jal32", 3, { "s", "R32" } },
}
-- Bdxio stops a linear walk after these.
local STOPS = { b = true, exit = true, ret = true }

local function u16at(bytes, off)
	local a, b = bytes:byte(off + 1, off + 2)
	return (a or 0) + (b or 0) * 256
end
local function s16(v) return v >= 32768 and v - 65536 or v end

-- Program bytes as 32-bit words (little-endian), signed.
local function i32at(bytes, off)
	return tobit(u16at(bytes, off) + u16at(bytes, off + 2) * 65536)
end

local prepare -- (below: what run_ asks of an instruction)
-- Decodes the instruction at entry e: {e, name, size, args = {decoded values}, desc}; nil if no match.
local function decode(prog, e)
	local cache = prog._dec
	local hit = cache[e]
	if hit ~= nil then return hit or nil end
	local off = 16 + 2 * e
	if off + 2 > #prog.code then cache[e] = false; return nil end
	local w = u16at(prog.code, off)
	local d
	for _, x in ipairs(DESCS) do
		if band(w, x[2]) == x[1] then d = x; break end
	end
	if not d then cache[e] = false; return nil end
	local args, pos = {}, off + 2
	for i, k in ipairs(d[5] or {}) do
		if k == "s" then args[i] = rshift(w, 6)
		elseif k == "I" or k == "F" then args[i] = i32at(prog.code, pos); pos = pos + 4
		elseif k == "R32" then args[i] = e + d[4] + i32at(prog.code, pos); pos = pos + 4
		elseif k == "R" then args[i] = e + d[4] + s16(u16at(prog.code, pos)); pos = pos + 2
		elseif k == "W" or k == "A" then args[i] = u16at(prog.code, pos); pos = pos + 2
		else args[i] = s16(u16at(prog.code, pos)); pos = pos + 2 end
	end
	local ins = { e = e, name = d[3], size = d[4], args = args, kinds = d[5], a1 = args[1], a2 = args[2], next = e + d[4] }
	prepare(ins)
	cache[e] = ins
	return ins
end
BdxVM.decode = decode

-- A program is only read, never written (what a script writes there is in its vm.mem): many enemies of one kind share one, and each instruction is decoded once
local loaded = setmetatable({}, { __mode = "v" })
function BdxVM.load(bytes)
	if loaded[bytes] then return loaded[bytes] end
	local name = bytes:sub(1, 16):match("^[^%z]*")
	local prog = {
		name = name, work_size = i32at(bytes, 16), stack_size = i32at(bytes, 20), temp_size = i32at(bytes, 24),
		triggers = {}, code = bytes, _dec = {},
	}
	local off = 28
	while off + 8 <= #bytes do
		local key, addr = i32at(bytes, off), i32at(bytes, off + 4)
		off = off + 8
		if key == 0 and addr == 0 then break end
		prog.triggers[key] = addr
	end
	loaded[bytes] = prog
	return prog
end

-- Bdxio prints a float the .NET way: the shortest text that reads back to the same float32 (118.8, 13.200001).
local function fmt_float(bits)
	local f = b2f(bits)
	if f == 0 then return "0" end
	local p, e10
	for q = 1, 9 do
		local s = string.format("%." .. (q - 1) .. "e", f)
		if f2b(tonumber(s)) == bits or q == 9 then
			p, e10 = q, tonumber(s:match("e([%+%-]%d+)$"))
			break
		end
	end
	if e10 >= 15 or e10 < -5 then -- .NET switches to exponent form only out there: 1E-06, 1E+15
		local m = string.format("%." .. (p - 1) .. "e", f):gsub("%.?0*e", "e")
		return (m:gsub("e([%+%-])0*(%d%d)", "E%1%2"))
	end
	local decimals = math.max(0, p - 1 - e10)
	local s = string.format("%." .. decimals .. "f", f)
	if decimals > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
	return s
end

local function fmt(ins)
	if not ins.kinds then return ins.name end
	local parts = {}
	for i, k in ipairs(ins.kinds) do
		local v = ins.args[i]
		if k == "F" then parts[i] = fmt_float(v)
		elseif k == "W" then parts[i] = "W" .. v
		elseif k == "A" or k == "R" or k == "R32" then parts[i] = "L" .. v
		else parts[i] = tostring(v) end
	end
	return ins.name .. " " .. table.concat(parts, ", ")
end

-- Every instruction reached from the triggers and `starts` (entries): {[entry] = ins}.
local function walk(prog, starts)
	local seen, work = {}, {}
	for _, a in pairs(prog.triggers) do work[#work + 1] = a end
	for _, a in ipairs(starts or {}) do work[#work + 1] = a end
	while #work > 0 do
		local e = table.remove(work)
		while e and not seen[e] do
			local ins = decode(prog, e)
			if not ins then break end
			seen[e] = ins
			local n = ins.name
			if n == "b" then work[#work + 1] = ins.args[1]
			elseif n == "beqz" or n == "bnez" then work[#work + 1] = ins.args[1]
			elseif n == "jal" or n == "jal32" then work[#work + 1] = ins.args[2] end
			if STOPS[n] then break end
			e = e + ins.size
		end
	end
	return seen
end

-- Disassembly in Bdxio's spelling, code reached from the triggers and `starts` (entries), sorted by entry.
function BdxVM.disasm(prog, starts)
	local seen = walk(prog, starts)
	local es = {}
	for e in pairs(seen) do es[#es + 1] = e end
	table.sort(es)
	local out = {}
	for i, e in ipairs(es) do out[i] = fmt(seen[e]) end
	return out
end

-- Memory: words keyed by byte address. Program region reads the file bytes unless written.
-- vm.shared = a table of words | nil: the words from SHARED on are that table's, not this machine's own. Several enemies, each with a machine of its own, share it
-- (core/bdxcall/battle.lua teamwork_alloc)
local SHARED, SHARED_END = BdxVM.SHARED, BdxVM.SHARED_END
local function peek(vm, a)
	local v = vm.mem[a]
	if v ~= nil then return v end
	if a >= 0 and a < BdxVM.WORK then
		if a + 4 <= #vm.prog.code then return i32at(vm.prog.code, a) end
	end
	if a >= SHARED and a < SHARED_END and vm.shared then return vm.shared[a] or 0 end
	return 0
end
BdxVM.peek = peek
local function poke(vm, a, v)
	if a >= SHARED and a < SHARED_END and vm.shared then vm.shared[a] = tobit(v); return end
	vm.mem[a] = tobit(v)
end
BdxVM.poke = poke

-- Guards (ours, not KH2; plan 3 Task 0): a script that starts threads without end or loops across many contexts must
-- not take the server with it.
--   MAX_CTX: live contexts per VM (frames in use: step_all's, owned act threads, callbacks). Over it BdxVM.spawn
--     returns nil (trigger: nil, "refused"), one "BDX context cap <n>" line per VM, vm.refused counts. GUESS (ours):
--     Roxas' script (B_EX390, tools/bdx_dryrun.lua --obj, 600 and 7200 frames) has at most 8 live at once; 64 = 8x.
--   vm.budget: steps left for every context together (nil = no budget). BossRun.begin_tick fills it each server tick
--     (BossRun.TICK_STEPS). Spent: a context stops where it is ("budget", still live, goes on next fill) and step_all
--     runs no more contexts; one "BDX step budget" line per VM, vm.budget_out counts. Act callbacks that KH2 runs to
--     their end at once (th.sync, core/bossobj.lua) are not cut.
--   Calls: a known call without a handler and an unknown call log ONCE per VM ("CALL ..." line; vm.unknown gets the
--     unknown one once); vm.calln["set,id"] counts every call. vm.call_log_all = true logs every one (the dry run).
BdxVM.MAX_CTX = 64

-- max_ctx: this VM's own cap (nil: MAX_CTX)
-- own = { n .. } | nil: work words that a thread with th.fighter (core/bossparty.lua) has for that fighter alone: KH2's script keeps "the player pressed" in one word, and there are several
--   players here. A thread without a fighter has the common word, and a fighter who has written none yet reads that. Only where the script names the word itself (push.d.wp, pop.wp ..), not
--   through an address it has kept
--   BdxVM.peek_own(vm, fighter, a) -> what such a thread would read there
function BdxVM.new(prog, calls, log, max_ctx, own)
	local words
	for _, n in ipairs(own or {}) do words = words or {}; words[BdxVM.WORK + n] = {} end
	return {
		own = words,
		prog = prog, calls = calls or {}, log = log or function() end,
		mem = {}, threads = {}, steps = 0, unknown = {},
		free = {}, nctx = 0, entries = {}, cov = {}, nexec = 0, opn = {}, tagn = {},
		count_coverage = true, -- set false to skip the per-step coverage counting (the live entity does)
		max_ctx = max_ctx or BdxVM.MAX_CTX, refused = 0, budget = nil, budget_out = 0, calln = {}, call_log_all = false,
	}
end

function BdxVM.peek_own(vm, who, a)
	local w = vm.own and vm.own[a]
	if w and w[who] ~= nil then return w[who] end
	return peek(vm, a)
end

local function push(th, v) local s = th.stack; s[#s + 1] = tobit(v) end
local function pop(vm, th)
	local s = th.stack
	local n = #s
	if n == 0 then vm.underflow = (vm.underflow or 0) + 1; return 0 end
	local v = s[n]; s[n] = nil
	return v
end

local function addr(vm, th, kind, n)
	if kind == "sp" then
		if th.sp + n >= vm.prog.stack_size and not th.overflow then
			th.overflow = true -- once per context: a write here lands in the next context's frame
			vm.log("BDX frame overflow " .. th.tag)
		end
		return th.base + th.sp + n
	end
	if kind == "wp" then return BdxVM.WORK + n end
	if kind == "bd" then return BdxVM.PROG + 16 + 2 * n end
	-- "sp.d": the pointer in frame slot 0, plus n
	return peek(vm, th.base + th.sp) + n
end
local ADDR_KIND = {
	["push.sp"] = "sp", ["push.wp"] = "wp", ["push.sp.d"] = "sp.d", ["push.bd"] = "bd",
	["push.d.sp"] = "sp", ["push.d.wp"] = "wp", ["push.d.sp.d"] = "sp.d", ["push.d.bd"] = "bd",
	["pop.sp"] = "sp", ["pop.wp"] = "wp", ["pop.sp.d"] = "sp.d", ["pop.bd"] = "bd",
	["memcpy.sp"] = "sp", ["memcpy.wp"] = "wp", ["memcpy.sp.d"] = "sp.d", ["memcpy.bd"] = "bd",
}

local function copy(vm, dst, src, size)
	if size % 4 ~= 0 then vm.log(("BDX odd size %d"):format(size)) end
	local mem = vm.mem
	if dst + size > SHARED then
		for i = 0, size - 1, 4 do poke(vm, dst + i, peek(vm, src + i)) end
		return
	end
	for i = 0, size - 1, 4 do mem[dst + i] = tobit(mem[src + i] or peek(vm, src + i)) end
end

-- 32-bit wrapping multiply from 16-bit halves (a double product above 2^53 loses low bits).
local function mul32(x, y)
	local xl, xh = band(x, 0xFFFF), band(rshift(x, 16), 0xFFFF)
	local yl, yh = band(y, 0xFFFF), band(rshift(y, 16), 0xFFFF)
	return tobit(xl * yl + ((xh * yl + xl * yh) % 65536) * 65536)
end

-- Its sums on angles (EXE, group 9), every step rounded to a float as there: sin and cos of the angle brought into -pi..pi, cos exactly 0 for the
-- float of -90 degrees (its own test; not for +90), degr's answer brought into -pi..pi, radd's not. An enemy that steers up or down divides by that cos
local PI, TURN, DOWN = b2f(0x40490FDB), b2f(0x40C90FDB), -b2f(0x3FC90FDB)
local function f32(x) return b2f(f2b(x)) end
local function wrap(x) return f32(f32(math.fmod(f32(x + PI), TURN)) - PI) end
local function cos32(x)
	x = wrap(x)
	return x == DOWN and 0 or math.cos(x)
end

local function trunc(x) return x >= 0 and math.floor(x) or -math.floor(-x) end

-- one value in, one out; two values, y = the top one, the right operand
local ONE = {
	["cvt.w.s"] = function(v) return f2b(v) end,
	["cvt.s.w"] = function(v) return trunc(b2f(v)) end,
	neg = function(v) return -v end,
	["not"] = function(v) return bnot(v) end,
	abs = function(v) return math.abs(v) end,
	seqz = function(v) return v == 0 and 1 or 0 end,
	snez = function(v) return v ~= 0 and 1 or 0 end,
	sltz = function(v) return v < 0 and 1 or 0 end,
	slez = function(v) return v <= 0 and 1 or 0 end,
	sgez = function(v) return v >= 0 and 1 or 0 end,
	sgtz = function(v) return v > 0 and 1 or 0 end,
	["neg.s"] = function(v) return f2b(-b2f(v)) end,
	["abs.s"] = function(v) return f2b(math.abs(b2f(v))) end,
	["seqz.s"] = function(v) return b2f(v) == 0 and 1 or 0 end,
	["snez.s"] = function(v) return b2f(v) ~= 0 and 1 or 0 end,
	["sltz.s"] = function(v) return b2f(v) < 0 and 1 or 0 end,
	["slez.s"] = function(v) return b2f(v) <= 0 and 1 or 0 end,
	["sgez.s"] = function(v) return b2f(v) >= 0 and 1 or 0 end,
	["sgtz.s"] = function(v) return b2f(v) > 0 and 1 or 0 end,
	sin = function(v) return f2b(math.sin(wrap(b2f(v)))) end,
	cos = function(v) return f2b(cos32(b2f(v))) end,
	degr = function(v) return f2b(wrap(f32(f32(b2f(v) * PI) / 180))) end,
	radd = function(v) return f2b(f32(b2f(v) * 180) / PI) end,
}
local TWO = {
	add = function(x, y) return x + y end,
	sub = function(x, y) return x - y end,
	mul = mul32,
	div = function(x, y) return (y == 0 or y == -2147483648) and x or trunc(x / y) end, -- EXE: it asks whether y's bits are 0 as a float; then x stays as it is
	mod = function(x, y) return y == 0 and 0 or math.fmod(x, y) end, -- ours: KH2 would stop with an error
	["and"] = function(x, y) return band(x, y) end,
	["or"] = function(x, y) return bor(x, y) end,
	xor = function(x, y) return bxor(x, y) end,
	sll = function(x, y) return lshift(x, y) end,
	sra = function(x, y) return arshift(x, y) end,
	land = function(x, y) return x ~= 0 and y ~= 0 and 1 or 0 end,
	lor = function(x, y) return (x ~= 0 or y ~= 0) and 1 or 0 end,
	["add.s"] = function(x, y) return f2b(b2f(x) + b2f(y)) end,
	["sub.s"] = function(x, y) return f2b(b2f(x) - b2f(y)) end,
	["mul.s"] = function(x, y) return f2b(b2f(x) * b2f(y)) end,
	["div.s"] = function(x, y) -- EXE: divided by 0 it stays x
		x, y = b2f(x), b2f(y)
		return f2b(y == 0 and x or x / y)
	end,
	["mod.s"] = function(x, y) -- ours: KH2 gives no number there
		x, y = b2f(x), b2f(y)
		return f2b(y == 0 and 0 or math.fmod(x, y))
	end,
}
-- What run_ does with an instruction, as a number, in the order of how often the twelve enemies' scripts do it (measured, tools/mobs_bench.lua): 45 to 150 instructions a frame for each
-- enemy, so nothing is asked by name there. ins.k, ins.way = an address' kind (addr) and what happens with it; ins.f = ONE's or TWO's; ins.key = the call's name in vm.calln
local PUSHD_SP, SYSCALL, BEQZ, PUSH_SP, POP_SP, COPY_SP, CONST, ONE_OP, TWO_OP, JUMP, HALT, PUSHD_POP = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12
local RET, JAL, BNEZ, DUP, DROP, MEMCPY, ANY_ADDR, EXIT, OTHER = 13, 14, 15, 16, 17, 18, 19, 20, 21
local OPS = {
	["push.d.sp"] = PUSHD_SP, syscall = SYSCALL, beqz = BEQZ, ["push.sp"] = PUSH_SP, ["pop.sp"] = POP_SP, ["memcpy.sp"] = COPY_SP, push = CONST, ["push.s"] = CONST, b = JUMP, halt = HALT,
	["push.d.pop"] = PUSHD_POP, ret = RET, jal = JAL, jal32 = JAL, bnez = BNEZ, dup = DUP, drop = DROP, memcpy = MEMCPY, exit = EXIT,
}
-- the calls that are asked most (measured, tools/mobs_bench.lua). Their functions neither keep the arguments nor run a script, so they get them in one table that is used again
local LEAN, BUF = {}, { {}, {}, {} }
for k in ("0,3 0,4 0,5 0,6 0,7 0,13 0,17 0,36 1,4 1,10 1,14 1,15 1,39 1,57 1,59 1,62 1,63 1,64 1,78 1,98 1,111 1,120 1,147 1,201 2,5 2,23"):gmatch("%S+") do LEAN[k] = true end
function prepare(ins)
	local name = ins.name
	ins.k = ADDR_KIND[name]
	ins.f = ONE[name] or TWO[name]
	ins.op = OPS[name] or ONE[name] and ONE_OP or TWO[name] and TWO_OP or ins.k and ANY_ADDR or OTHER
	if ins.k then ins.way = name:sub(1, 7) == "push.d." and "load" or name:sub(1, 5) == "push." and "push" or name:sub(1, 4) == "pop." and "pop" or "copy" end
	if name == "syscall" then
		ins.key = ins.a1 .. "," .. ins.a2
		ins.lean = LEAN[ins.key]
	end
end

local NOTHING = {}
local function syscall(vm, th, ins)
	local set, id, key = ins.a1, ins.a2, ins.key
	local d = CALLS[set]
	d = d and d[id]
	local n = (vm.calln[key] or 0) + 1
	vm.calln[key] = n
	local say = n == 1 or vm.call_log_all
	if not d then
		if n == 1 then vm.unknown[#vm.unknown + 1] = ("syscall %d, %d"):format(set, id) end
		if say then vm.log(("CALL %d,%d ? unknown"):format(set, id)) end
		return
	end
	local args
	local s, n_in = th.stack, d.n_in
	local top = #s
	if n_in == 0 then args = {}
	elseif ins.lean and top >= n_in and n_in <= 3 then
		args = BUF[n_in]
		for i = n_in, 1, -1 do args[i], s[top] = s[top], nil; top = top - 1 end
	elseif top >= n_in and n_in <= 3 then -- (made as long as it will be: a table that is filled from its end grows again and again)
		if n_in == 1 then args = { s[top] }; s[top] = nil
		elseif n_in == 2 then args = { s[top - 1], s[top] }; s[top], s[top - 1] = nil, nil
		else args = { s[top - 2], s[top - 1], s[top] }; s[top], s[top - 1], s[top - 2] = nil, nil, nil end
	else
		args = { 0, 0, 0, 0 }
		for i = n_in + 1, 4 do args[i] = nil end
		for i = 5, n_in do args[i] = 0 end
		for i = n_in, 1, -1 do args[i] = pop(vm, th) end
	end
	local h = vm.calls[set]
	h = h and h[id]
	local res
	if h then res = h(vm, args, th) or NOTHING
	elseif not say then res = NOTHING
	else
		local a = {}
		for i = 1, d.n_in do a[i] = tostring(args[i]) end
		vm.log(("CALL %d,%d %s in=%d %s"):format(set, id, d.name, d.n_in, table.concat(a, " ")))
		res = NOTHING
	end
	if d.n_out == 1 then s[#s + 1] = tobit(res[1] or 0)
	else for i = 1, d.n_out do push(th, res[i] or 0) end end
end

-- how many instructions run_ may do before it has to ask again: to its own limit, or to the end of the budget that all contexts share. A context killed meanwhile finishes its slice
-- (BdxVM.kill): not cut by the budget
local function until_(vm, th, n, max_steps, budgeted)
	if budgeted and not th.killed and vm.budget < max_steps - n then return n + math.max(vm.budget, 0) end
	return max_steps
end
local function settle(vm, th, n, budgeted)
	vm.steps = vm.steps + n
	if budgeted and not th.killed then vm.budget = vm.budget - n end
end
-- Runs context th from th.pc until halt ("yield"), the outermost ret / exit ("done") or max_steps ("limit").
-- What others see of it is put right before each engine call and at its end: th.pc, vm.steps, vm.budget (`since` = the instructions counted there already)
local function run_(vm, th, max_steps)
	local prog = vm.prog
	local cache, mem, s = prog._dec, vm.mem, th.stack
	local n, since = 0, 0
	local cov, opn, counting = vm.cov, vm.opn, vm.count_coverage
	local own = th.fighter ~= nil and vm.own or nil
	local budgeted = vm.budget ~= nil and not th.sync
	local pc, top = th.pc, #s
	local fp, stop = th.base + th.sp, until_(vm, th, 0, max_steps, budgeted)
	local last = th.base + prog.stack_size -- (an address from here on: addr says it once)
	while true do
		if n >= stop then
			th.pc = pc
			settle(vm, th, n - since, budgeted)
			if n >= max_steps then return "limit" end
			vm.budget_out = vm.budget_out + 1
			if vm.budget_out == 1 then vm.log("BDX step budget spent (" .. th.tag .. ")") end
			return "budget"
		end
		n = n + 1
		local ins = cache[pc] or decode(prog, pc)
		if not ins then
			settle(vm, th, n - since, budgeted)
			vm.unknown[#vm.unknown + 1] = ("entry %d word 0x%04X in %s"):format(pc, u16at(prog.code, 16 + 2 * pc), th.tag)
			th.pc = nil
			return "done"
		end
		local op, a1 = ins.op, ins.a1
		if counting then
			local name = ins.name
			if not cov[pc] then cov[pc] = true; vm.nexec = vm.nexec + 1 end
			opn[name] = (opn[name] or 0) + 1
		end
		pc = ins.next
		if op == PUSHD_SP then
			local at = fp + a1
			if at >= last then at = addr(vm, th, "sp", a1) end
			top = top + 1
			s[top] = mem[at] or peek(vm, at)
		elseif op == SYSCALL then
			th.pc = ins.e
			settle(vm, th, n - since, budgeted)
			since = n
			syscall(vm, th, ins)
			top, fp = #s, th.base + th.sp
			stop = until_(vm, th, n, max_steps, budgeted)
		elseif op == BEQZ or op == BNEZ then
			local v = s[top]
			if v then s[top] = nil; top = top - 1 else v = pop(vm, th) end
			if (v == 0) == (op == BEQZ) then pc = a1 end
		elseif op == PUSH_SP then
			local at = fp + a1
			if at >= last then at = addr(vm, th, "sp", a1) end
			top = top + 1
			s[top] = tobit(at)
		elseif op == POP_SP then
			local at = fp + a1
			if at >= last then at = addr(vm, th, "sp", a1) end
			local v = s[top]
			if v then s[top] = nil; top = top - 1 else v = pop(vm, th) end
			if at < SHARED then mem[at] = v else poke(vm, at, v) end
		elseif op == COPY_SP then -- memcpy.X size, n
			local at = fp + ins.a2
			if at >= last then at = addr(vm, th, "sp", ins.a2) end
			local src = s[top]
			if src then s[top] = nil; top = top - 1 else src = pop(vm, th) end
			copy(vm, at, src, a1)
		elseif op == CONST then
			top = top + 1
			s[top] = tobit(a1)
		elseif op == ONE_OP then
			if top > 0 then s[top] = tobit(ins.f(s[top]))
			else
				top = 1
				s[1] = tobit(ins.f(pop(vm, th)))
			end
		elseif op == TWO_OP then -- the top is the right operand
			local y = pop(vm, th)
			local x = pop(vm, th)
			push(th, ins.f(x, y))
			top = #s
		elseif op == JUMP then pc = a1
		elseif op == HALT then
			th.pc = pc
			settle(vm, th, n - since, budgeted)
			return "yield"
		elseif op == PUSHD_POP then
			local at = (s[top] or pop(vm, th)) + a1
			if top == 0 then top = 1 end
			s[top] = mem[at] or peek(vm, at)
		elseif op == RET then
			local r = th.rstack[#th.rstack]
			if not r then th.pc = nil; settle(vm, th, n - since, budgeted); return "done" end
			th.rstack[#th.rstack] = nil
			th.sp = r.sp
			fp = th.base + r.sp
			pc = r.pc
		elseif op == JAL then
			th.rstack[#th.rstack + 1] = { pc = pc, sp = th.sp }
			th.sp = th.sp + 4 * a1 -- k WORDS (EXE cases 8 / 0xB: frame += (op >> 6) * 4; plan 3 Task 5 fix)
			fp = th.base + th.sp
			if th.sp >= prog.stack_size and not th.overflow then
				th.overflow = true
				vm.log("BDX frame overflow " .. th.tag)
			end
			pc = ins.a2
		elseif op == ANY_ADDR then
			local k, way = ins.k, ins.way
			local mine = own and k == "wp" and own[BdxVM.WORK + a1] -- (a fighter's own word)
			if mine and way == "load" then push(th, BdxVM.peek_own(vm, th.fighter, BdxVM.WORK + a1))
			elseif mine and way == "pop" then mine[th.fighter] = pop(vm, th)
			elseif way == "load" then push(th, peek(vm, addr(vm, th, k, a1)))
			elseif way == "push" then push(th, addr(vm, th, k, a1))
			elseif way == "pop" then poke(vm, addr(vm, th, k, a1), pop(vm, th))
			else copy(vm, addr(vm, th, k, ins.a2), pop(vm, th), a1) end
			top = #s
		elseif op == DUP then local v = pop(vm, th); push(th, v); push(th, v); top = #s
		elseif op == DROP then pop(vm, th); top = #s
		elseif op == MEMCPY then
			if a1 == 0 then local v = pop(vm, th); poke(vm, pop(vm, th), v)
			else local src = pop(vm, th); copy(vm, pop(vm, th), src, a1) end
			top = #s
		elseif op == EXIT then
			th.pc = nil; th.rstack = {}
			settle(vm, th, n - since, budgeted)
			return "done"
		else vm.unknown[#vm.unknown + 1] = ins.name end
	end
end

-- run_ wrapped: a context killed while it ran (BdxVM.kill from one of its own calls) ends HERE, at the end of its slice
-- (halt, exit, outermost ret; ours also the step limit), and its frame is freed only now. KH2: the interpreter (EXE
-- EXE) never looks at the thread between instructions; it returns only from op 9 (halt -> 1, exit -> 2, the
-- outermost ret -> 3) or an error (5). A thread its act replaced (EXE) is only
-- linked into a free list, which EXE empties after the act machine's run (EXE); so the rest of that
-- slice runs (Roxas: act_start slide_duelbaut_a, then act_push atk_duelbaut_a, DATA script L34285 / L32976 / L32963),
-- and it is never run again.
-- vm.after = { fn(vm) .. } | nil: what a call wants done when the slice it came in is over (it has then said all it had to say)
local function run(vm, th, max_steps)
	local outer = th.running
	th.running = true
	local r = run_(vm, th, max_steps)
	th.running = outer
	if vm.after and not outer then for i = 1, #vm.after do vm.after[i](vm) end end
	if th.killed and not outer then
		th.pc = nil
		if th.owned then BdxVM.release(vm, th) end
		return "done"
	end
	return r
end

-- A new context at code entry `entry`, args pushed in order (the script pops them into its frame). It runs at the
-- next step_all (or at once through trigger).
-- Over the context cap (vm.max_ctx live): nil.
function BdxVM.live(vm) return vm.nctx - #vm.free end
function BdxVM.spawn(vm, entry, args, tag)
	if BdxVM.live(vm) >= vm.max_ctx then
		vm.refused = vm.refused + 1
		if vm.refused == 1 then vm.log("BDX context cap " .. vm.max_ctx .. " (" .. tostring(tag or entry) .. " refused)") end
		return nil
	end
	local n = table.remove(vm.free) or vm.nctx
	if n == vm.nctx then vm.nctx = vm.nctx + 1 end
	local size = vm.prog.stack_size
	local base = BdxVM.FRAME + n * size
	for a = base, base + size - 4, 4 do vm.mem[a] = nil end -- a reused frame starts clean
	if not tag then -- default tags carry a serial number: two live contexts never share a step_all result key
		vm.tagn.ctx = (vm.tagn.ctx or 0) + 1
		tag = "ctx#" .. vm.tagn.ctx
	end
	local th = { pc = entry, base = base, sp = 0, rstack = {}, stack = {}, tag = tag, slot = n }
	for _, v in ipairs(args or {}) do push(th, v) end
	vm.threads[#vm.threads + 1] = th
	vm.entries[entry] = true
	return th
end

-- Drops finished contexts and frees their frames.
local function reap(vm)
	local keep = {}
	for _, th in ipairs(vm.threads) do
		if th.pc then keep[#keep + 1] = th else vm.free[#vm.free + 1] = th.slot end
	end
	vm.threads = keep
end

-- Starts trigger `key` as a NEW context and runs it now. A halted one stays in vm.threads (step_all goes on with it).
-- Returns th, "done" | "yield" | "limit" | "budget"; no such trigger: nil, "done"; over the context cap: nil, "refused".
-- mark = { fighter =, only =, .. } | nil: what the new context has from its first instruction on (core/bossparty.lua)
function BdxVM.trigger(vm, key, args, max_steps, mark)
	local e = vm.prog.triggers[key]
	if not e then return nil, "done" end
	local nk = (vm.tagn[key] or 0) + 1
	vm.tagn[key] = nk
	local th = BdxVM.spawn(vm, e, args, "trigger" .. key .. "#" .. nk)
	if not th then return nil, "refused" end
	for k, v in pairs(mark or {}) do th[k] = v end
	local r = run(vm, th, max_steps or 100000)
	if r == "done" then reap(vm) end
	return th, r
end

-- One KH2 frame: every context that has not finished runs once (up to a halt), in spawn order. Contexts spawned
-- meanwhile start next frame. Returns {[tag] = result}.
function BdxVM.step_all(vm, max_steps)
	local res = {}
	local list = {}
	for i, th in ipairs(vm.threads) do list[i] = th end
	for _, th in ipairs(list) do
		if vm.budget and vm.budget <= 0 then break end -- spent: the rest wait for the next fill (still live)
		if th.pc then res[th.tag] = run(vm, th, max_steps or 100000) end
	end
	reap(vm)
	return res
end

-- Contexts that an owner runs itself (KH2 runs an object's act thread inside the object's update, not with the
-- other threads): own() takes th out of step_all's list; the owner runs it with resume() and calls release() when
-- it is done, which frees its frame. kill() ends a context: now, or, from inside one of its own calls, at the end of
-- its current slice (run, above; its frame stays its own until then, so a context spawned meanwhile gets another).
function BdxVM.own(vm, th)
	for i, t in ipairs(vm.threads) do
		if t == th then table.remove(vm.threads, i); break end
	end
	th.owned = true
	return th
end
function BdxVM.release(vm, th)
	if th.released then return end
	th.released = true
	th.pc = nil
	vm.free[#vm.free + 1] = th.slot
end
function BdxVM.kill(vm, th)
	th.killed = true
	if th.running then return end -- run() ends it after this slice
	th.pc = nil
	if th.owned then BdxVM.release(vm, th) end
end

-- Goes on with one context after a "yield".
function BdxVM.resume(vm, th, max_steps)
	if not th.pc then return "done" end
	local r = run(vm, th, max_steps or 100000)
	if r == "done" then reap(vm) end
	return r
end

-- Instructions executed at least once / instructions reachable from the triggers and every entry started so far,
-- and execution counts per opcode name (by_op) next to the static count per name (static_by_op).
function BdxVM.coverage(vm)
	local starts = {}
	for e in pairs(vm.entries) do starts[#starts + 1] = e end
	local seen = walk(vm.prog, starts)
	local total, static = 0, {}
	for _, ins in pairs(seen) do
		total = total + 1
		static[ins.name] = (static[ins.name] or 0) + 1
	end
	local by_op = {}
	for k, v in pairs(vm.opn) do by_op[k] = v end
	return { executed = vm.nexec, total = total, by_op = by_op, static_by_op = static }
end

return BdxVM
