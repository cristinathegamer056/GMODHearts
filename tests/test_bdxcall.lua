-- Engine-call registry (core/bdxcall). Hand-made programs only. Opt-in real check: KH2SORA_BDX.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")

local function u16(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
local function i32(v) v = v % 4294967296; return u16(v % 65536) .. u16(math.floor(v / 65536)) end

-- trigger 0 code: syscall <set>,<id> for each pair, then ret. PUBLIC encodings: syscall 0x000A + set*64, ret 0x0089.
local function prog_of(pairs_)
	local code = {}
	for _, p in ipairs(pairs_) do code[#code + 1] = u16(0x000A + p[1] * 64) .. u16(p[2]) end
	code[#code + 1] = u16(0x0089)
	local hdr = ("test") .. string.rep("\0", 12) .. i32(64) .. i32(512) .. i32(512)
		.. i32(0) .. i32(14) .. i32(0) .. i32(0) -- trigger 0 -> entry 14 (entries are 16-bit words from byte 16: 28 + 8 + 8 = 44)
	return BdxVM.load(hdr .. table.concat(code))
end

check.run("registered call answers with ctx", function()
	BdxCall.reset()
	local got
	-- 0,3 trap_frametime: 0 in, 1 out
	BdxCall.register("test", 0, 3, function(vm, args, ctx) got = ctx; return { 7 } end, "PUBLIC")
	local ctx = { boss = {}, world = {}, fight = {} }
	local prog = prog_of({ { 0, 3 } })
	local vm = BdxVM.new(prog, BdxCall.table(ctx), function() end)
	local th, r = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(r, "done")
	check.eq(got, ctx)
end)

check.run("registered call receives the calling context", function()
	BdxCall.reset()
	local gth
	BdxCall.register("test", 0, 3, function(vm, args, ctx, th) gth = th; return { 0 } end, "PUBLIC")
	local vm = BdxVM.new(prog_of({ { 0, 3 } }), BdxCall.table({ fight = {} }), function() end)
	local th = BdxVM.trigger(vm, 0, {}, 100)
	check.eq(gth, th)
	check.eq(gth.tag, "trigger0#1")
end)

check.run("missing lists a call the script uses and nobody registered", function()
	BdxCall.reset()
	BdxCall.register("test", 0, 3, function() return { 0 } end, "PUBLIC")
	local prog = prog_of({ { 0, 3 }, { 0, 16 }, { 0, 16 } })
	local m = BdxCall.missing(prog)
	check.eq(#m, 1)
	check.eq(m[1], "0,16 trap_random_get")
	local total, done, guess = BdxCall.stats(prog)
	check.eq(total, 2); check.eq(done, 1); check.eq(guess, 0)
end)

check.run("a GUESS call logs BDX guess <name> once per fight", function()
	BdxCall.reset()
	BdxCall.register("test", 0, 3, function() return { 0 } end, "GUESS")
	local prog = prog_of({ { 0, 3 }, { 0, 3 } })
	local fight1, fight2 = {}, {}
	local log = {}
	local function lg(l) log[#log + 1] = l end
	local calls1 = BdxCall.table({ fight = fight1 })
	local vm = BdxVM.new(prog, calls1, lg)
	BdxVM.trigger(vm, 0, {}, 100)
	BdxVM.trigger(vm, 0, {}, 100)
	check.eq(#log, 1)
	check.eq(log[1], "BDX guess trap_frametime")
	-- a rebuilt table for the same fight does not log again; a new fight does
	local vm2 = BdxVM.new(prog, BdxCall.table({ fight = fight1 }), lg)
	BdxVM.trigger(vm2, 0, {}, 100)
	check.eq(#log, 1)
	local vm3 = BdxVM.new(prog, BdxCall.table({ fight = fight2 }), lg)
	BdxVM.trigger(vm3, 0, {}, 100)
	check.eq(#log, 2)
end)

check.run("register rejects a bad tag", function()
	BdxCall.reset()
	check.eq(pcall(BdxCall.register, "t", 0, 3, function() end, "maybe"), false)
end)
