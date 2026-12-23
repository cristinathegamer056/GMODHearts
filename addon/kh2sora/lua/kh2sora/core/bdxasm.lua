-- Hand-made BDX programs (no KH2 bytes): asm(src, opt) -> bytes, labels. Same encoder as tests/test_bdxvm.lua. Used by
-- the tests (tests/lib/bdxasm.lua) and by core/bosstest.lua (the live test script, plan 2 Task 7). Pure.
-- Under GMod: include("kh2sora/core/bdxasm.lua"); LuaJIT: require("kh2sora.core.bdxasm").
local BdxVM
if include then BdxVM = include("kh2sora/core/bdxvm.lua") else BdxVM = require("kh2sora.core.bdxvm") end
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
	["div.s"] = { 0x00D6 }, ["sgtz.s"] = { 0x02D5 }, ["add.s"] = { 0x0016 }, sltz = { 0x0185 }, seqz = { 0x0105 }, -- (tests)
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
			elseif k == "i32" then -- a label name = its address (a callback's entry, as KH2's `push L<n>`)
				out[#out + 1] = u16(code) .. i32(type(ins[2]) == "string" and assert(labels[ins[2]], ins[2]) or ins[2])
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


return { asm = asm, OP = OP }
