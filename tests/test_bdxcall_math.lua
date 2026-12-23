-- Pure engine calls (core/bdxcall/math.lua): vectors, random, memory, fixrad, absf, frametime, debug print.
-- Units and quirks from the PC exe (set 0 trap table, our notes section 5).
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
local BdxMath = require("kh2sora.core.bdxcall.math")

local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke
local PI = 3.1415927410125732 -- KH2's float pi
local EPS = 1e-5

local function u16(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
local function i32(v) v = v % 4294967296; return u16(v % 65536) .. u16(math.floor(v / 65536)) end
local function new_vm(log)
	local hdr = ("test") .. string.rep("\0", 12) .. i32(64) .. i32(512) .. i32(512) .. i32(0) .. i32(0)
	return BdxVM.new(BdxVM.load(hdr .. u16(0x0089)), {}, log)
end

local NAMES = {}
for set, ids in pairs(BdxVM.CALLS) do for id, d in pairs(ids) do NAMES[d.name] = { set, id } end end

-- call a registered fn by name; args are raw words
local function call(vm, name, args, ctx)
	local sid = assert(NAMES[name], name)
	local r = assert(BdxCall.get(sid[1], sid[2]), "not registered: " .. name)
	return r.fn(vm, args, ctx or { fight = {} }, { tag = "t" }) or {}
end
local function setv(vm, a, x, y, z, w)
	poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w or 0))
end
local function getv(vm, a) return b2f(peek(vm, a)), b2f(peek(vm, a + 4)), b2f(peek(vm, a + 8)), b2f(peek(vm, a + 12)) end
local function nearv(vm, a, x, y, z, w, msg)
	local gx, gy, gz, gw = getv(vm, a)
	check.near(gx, x, EPS, (msg or "") .. " x"); check.near(gy, y, EPS, (msg or "") .. " y")
	check.near(gz, z, EPS, (msg or "") .. " z"); check.near(gw, w, EPS, (msg or "") .. " w")
end
local A, B = BdxVM.WORK + 0x100, BdxVM.WORK + 0x200
local NAN = f2b(0 / 0)

check.run("every call of the groups is registered with a source tag", function()
	local list = { "trap_puti", "trap_putf", "trap_puts", "trap_stputi", "trap_frametime", "trap_absf", "trap_fixrad",
		"trap_vector_add", "trap_vector_sub", "trap_vector_len", "trap_vector_normalize", "trap_vector_roty",
		"trap_vector_get_rot_xz", "method_vector_scale", "trap_vector_mul", "trap_vector_atan_xz", "trap_vector_addf",
		"trap_vector_homing", "trap_vector_rotx", "trap_vector_outer_product", "trap_vector_rot",
		"trap_vector_inner_prodcut", "trap_random_get", "trap_random_getf", "trap_random_range",
		"trap_memory_alloc", "trap_memory_free" }
	for _, n in ipairs(list) do
		local sid = NAMES[n]
		local r = BdxCall.get(sid[1], sid[2])
		check.eq(r ~= nil, true, n)
		check.eq(r.tag == "GUESS" or r.tag:find(check.EXE) ~= nil, true, n .. " tag " .. tostring(r and r.tag))
	end
end)

check.run("install after reset registers the calls again", function()
	BdxCall.reset()
	check.eq(BdxCall.get(0, 4), nil)
	BdxMath.install(BdxCall)
	check.eq(BdxCall.get(0, 4) ~= nil, true)
end)

check.run("frametime = 1 frame of 1/60 s by default, the fight's value otherwise, at most 6", function()
	local vm = new_vm()
	check.eq(b2f(call(vm, "trap_frametime", {}, { fight = {} })[1]), 1)
	check.eq(b2f(call(vm, "trap_frametime", {}, { fight = { frametime = 2 } })[1]), 2)
	check.eq(b2f(call(vm, "trap_frametime", {}, { fight = { frametime = 9 } })[1]), 6)
end)

check.run("absf", function()
	check.eq(b2f(call(new_vm(), "trap_absf", { f2b(-2.5) })[1]), 2.5)
end)

check.run("fixrad wraps 4 to 4 - 2pi, -4 to 2pi - 4, pi to -pi, a non-number to 0", function()
	local vm = new_vm()
	check.near(b2f(call(vm, "trap_fixrad", { f2b(4) })[1]), 4 - 2 * PI, EPS)
	check.near(b2f(call(vm, "trap_fixrad", { f2b(-4) })[1]), 2 * PI - 4, EPS)
	check.near(b2f(call(vm, "trap_fixrad", { f2b(PI) })[1]), -PI, EPS)
	check.eq(b2f(call(vm, "trap_fixrad", { f2b(1) })[1]), 1)
	check.eq(b2f(call(vm, "trap_fixrad", { f2b(math.huge) })[1]), 0)
	check.eq(b2f(call(vm, "trap_fixrad", { NAN })[1]), 0)
end)

check.run("vector_add adds all 4 and answers a scratch vector; a NaN input part is zeroed in place", function()
	local vm = new_vm()
	setv(vm, A, 1, 2, 3, 4); setv(vm, B, 10, 20, 30, 40)
	poke(vm, A + 4, NAN)
	local r = call(vm, "trap_vector_add", { A, B })[1]
	check.eq(r >= BdxVM.SCRATCH and r < BdxVM.SCRATCH + 0x10000, true, "in SCRATCH")
	nearv(vm, r, 11, 20, 33, 44)
	check.eq(peek(vm, A + 4), 0, "input zeroed")
end)

check.run("vector_sub", function()
	local vm = new_vm()
	setv(vm, A, 1, 2, 3, 4); setv(vm, B, 10, 20, 30, 40)
	nearv(vm, call(vm, "trap_vector_sub", { B, A })[1], 9, 18, 27, 36)
end)

check.run("each vector call has its own fixed result (KH2 static); rotx, outer_product and rot share one", function()
	local vm = new_vm()
	setv(vm, A, 1, 0, 0, 0); setv(vm, B, 0, 1, 0, 0)
	local a1 = call(vm, "trap_vector_add", { A, B })[1]
	local a2 = call(vm, "trap_vector_add", { A, A })[1]
	local s = call(vm, "trap_vector_sub", { A, B })[1]
	local m = call(vm, "trap_vector_mul", { A, f2b(2) })[1]
	local ry = call(vm, "trap_vector_roty", { A, f2b(1) })[1]
	local rx = call(vm, "trap_vector_rotx", { A, f2b(1) })[1]
	local o = call(vm, "trap_vector_outer_product", { A, B })[1]
	local ro = call(vm, "trap_vector_rot", { A, B, f2b(1) })[1]
	check.eq(a1, a2, "same call, same slot")
	nearv(vm, a1, 2, 0, 0, 0, "second add overwrote the first")
	local seen = {}
	for _, v in ipairs({ a1, s, m, ry, rx }) do check.eq(seen[v], nil, "distinct"); seen[v] = true end
	check.eq(o, rx); check.eq(ro, rx)
end)

check.run("vector_len of (3, 4, 0) = 5, w ignored", function()
	local vm = new_vm()
	setv(vm, A, 3, 4, 0, 100)
	check.eq(b2f(call(vm, "trap_vector_len", { A })[1]), 5)
end)

check.run("vector_normalize scales in place, puts the length in w and answers it; zero stays zero", function()
	local vm = new_vm()
	setv(vm, A, 3, 4, 0, 9)
	check.eq(b2f(call(vm, "trap_vector_normalize", { A })[1]), 5)
	nearv(vm, A, 0.6, 0.8, 0, 5)
	setv(vm, B, 0, 0, 0, 7)
	check.eq(b2f(call(vm, "trap_vector_normalize", { B })[1]), 0)
	nearv(vm, B, 0, 0, 0, 0)
end)

check.run("vector_roty turns +x by pi/2 to -z, w kept", function()
	local vm = new_vm()
	setv(vm, A, 1, 0, 0, 3)
	nearv(vm, call(vm, "trap_vector_roty", { A, f2b(PI / 2) })[1], 0, 0, -1, 3)
	nearv(vm, A, 1, 0, 0, 3, "input untouched")
end)

check.run("vector_rotx turns +y by pi/2 to +z", function()
	local vm = new_vm()
	setv(vm, A, 0, 1, 0, 0)
	nearv(vm, call(vm, "trap_vector_rotx", { A, f2b(PI / 2) })[1], 0, 0, 1, 0)
end)

check.run("vector_get_rot_xz = yaw of b minus yaw of a (yaw = atan2(x, z)), wrapped", function()
	local vm = new_vm()
	setv(vm, A, 0, 0, 1, 0); setv(vm, B, 1, 0, 0, 0)
	check.near(b2f(call(vm, "trap_vector_get_rot_xz", { A, B })[1]), PI / 2, EPS)
	setv(vm, A, math.sin(-3), 0, math.cos(-3), 0); setv(vm, B, math.sin(3), 0, math.cos(3), 0)
	check.near(b2f(call(vm, "trap_vector_get_rot_xz", { A, B })[1]), 6 - 2 * PI, EPS)
end)

check.run("vector_atan_xz: +x = pi/2, -z = pi", function()
	local vm = new_vm()
	setv(vm, A, 1, 0, 0, 0)
	check.near(b2f(call(vm, "trap_vector_atan_xz", { A })[1]), PI / 2, EPS)
	setv(vm, A, 0, 0, -1, 0)
	check.near(b2f(call(vm, "trap_vector_atan_xz", { A })[1]), PI, EPS)
end)

check.run("method_vector_scale scales all 4 in place, no answer", function()
	local vm = new_vm()
	setv(vm, A, 1, 2, 3, 4)
	local r = call(vm, "method_vector_scale", { A, f2b(2) })
	check.eq(#r, 0)
	nearv(vm, A, 2, 4, 6, 8)
end)

check.run("vector_mul answers a scaled copy of all 4", function()
	local vm = new_vm()
	setv(vm, A, 1, 2, 3, 4)
	nearv(vm, call(vm, "trap_vector_mul", { A, f2b(-2) })[1], -2, -4, -6, -8)
	nearv(vm, A, 1, 2, 3, 4, "input untouched")
end)

check.run("vector_addf moves dst along dir (normalized) by speed x frametime", function()
	local vm = new_vm()
	setv(vm, A, 1, 1, 1, 0); setv(vm, B, 0, 0, 10, 0)
	local r = call(vm, "trap_vector_addf", { A, B, f2b(3) }, { fight = { frametime = 2 } })
	check.eq(#r, 0)
	nearv(vm, A, 1, 1, 7, 0)
	nearv(vm, B, 0, 0, 10, 0, "dir untouched")
end)

check.run("vector_homing turns a (made unit) toward b by at most rate x frametime, w = 0", function()
	local vm = new_vm()
	setv(vm, A, 2, 0, 0, 5); setv(vm, B, 0, 0, 1, 0)
	call(vm, "trap_vector_homing", { A, B, f2b(0.1) }, { fight = {} })
	nearv(vm, A, math.cos(0.1), 0, math.sin(0.1), 0)
	setv(vm, A, 2, 0, 0, 5)
	call(vm, "trap_vector_homing", { A, B, f2b(1) }, { fight = { frametime = 2 } })
	nearv(vm, A, 0, 0, 1, 0, "rate past the angle lands on b")
end)

check.run("vector_outer_product: x cross y = z, w = 0", function()
	local vm = new_vm()
	setv(vm, A, 1, 0, 0, 4); setv(vm, B, 0, 1, 0, 4)
	nearv(vm, call(vm, "trap_vector_outer_product", { A, B })[1], 0, 0, 1, 0)
end)

check.run("vector_rot turns v about an axis (any length) by the angle, right hand, w kept", function()
	local vm = new_vm()
	setv(vm, A, 1, 0, 0, 7); setv(vm, B, 0, 0, 2, 0)
	nearv(vm, call(vm, "trap_vector_rot", { A, B, f2b(PI / 2) })[1], 0, 1, 0, 7)
end)

check.run("vector_inner_prodcut = cosine of the angle (both made unit)", function()
	local vm = new_vm()
	setv(vm, A, 2, 0, 0, 0); setv(vm, B, 3, 3, 0, 0)
	check.near(b2f(call(vm, "trap_vector_inner_prodcut", { A, B })[1]), math.sqrt(0.5), EPS)
	nearv(vm, A, 2, 0, 0, 0, "inputs untouched")
end)

check.run("random_get: KH2's generator (x 69069) held by the fight, answer in [0, n)", function()
	local vm = new_vm()
	local fight = { rng = 12345 }
	check.eq(call(vm, "trap_random_get", { 10 }, { fight = fight })[1], 1) -- 852656805 / ceil(2^32 / 10)
	check.eq(fight.rng, 852656805)
	for _ = 1, 1000 do
		local v = call(vm, "trap_random_get", { 7 }, { fight = fight })[1]
		check.eq(v >= 0 and v < 7 and v == math.floor(v), true, "range")
	end
	check.eq(call(vm, "trap_random_get", { 0 }, { fight = fight })[1], 0, "n = 0")
end)

check.run("random_getf = f x (seed / 2^32)", function()
	local fight = { rng = 12345 }
	check.near(b2f(call(new_vm(), "trap_random_getf", { f2b(2) }, { fight = fight })[1]), 2 * 852656805 / 2 ^ 32, 1e-6)
end)

check.run("random_range stays in [a, b)", function()
	local vm = new_vm()
	local fight = { rng = 12345 }
	check.near(b2f(call(vm, "trap_random_range", { f2b(10), f2b(20) }, { fight = fight })[1]),
		10 + 10 * 852656805 / 2 ^ 32, 1e-5)
	for _ = 1, 1000 do
		local v = b2f(call(vm, "trap_random_range", { f2b(-5), f2b(5) }, { fight = fight })[1])
		check.eq(v >= -5 and v < 5, true, "range " .. v)
	end
end)

check.run("same seed, same numbers (two fights)", function()
	local f1, f2 = { rng = 99 }, { rng = 99 }
	for _ = 1, 20 do
		check.eq(call(new_vm(), "trap_random_get", { 1000 }, { fight = f1 })[1],
			call(new_vm(), "trap_random_get", { 1000 }, { fight = f2 })[1])
	end
end)

check.run("memory_alloc gives fresh 16-aligned writable blocks; memory_free gives one back", function()
	local vm = new_vm()
	local a = call(vm, "trap_memory_alloc", { 32 })[1]
	local b = call(vm, "trap_memory_alloc", { 32 })[1]
	check.eq(a ~= b, true)
	check.eq(a % 16, 0); check.eq(b % 16, 0)
	check.eq(math.abs(a - b) >= 32, true, "no overlap")
	poke(vm, a, 77); check.eq(peek(vm, a), 77)
	check.eq(#call(vm, "trap_memory_free", { a }), 0)
	check.eq(peek(vm, a), 0, "freed block cleared")
	check.eq(call(vm, "trap_memory_alloc", { 32 })[1], a, "reused")
end)

-- a C string in work memory
local function puts_str(vm, a, s)
	s = s .. "\0"
	while #s % 4 ~= 0 do s = s .. "\0" end
	for i = 1, #s, 4 do
		local b1, b2, b3, b4 = s:byte(i, i + 3)
		poke(vm, a + i - 1, b1 + b2 * 256 + b3 * 65536 + b4 * 16777216)
	end
end

check.run("puti / putf / puts / stputi log BDX say lines only with the fight's debug flag", function()
	local log = {}
	local vm = new_vm(function(l) log[#log + 1] = l end)
	puts_str(vm, A, "INT")
	puts_str(vm, B, "r")
	local on = { fight = { debug = true } }
	call(vm, "trap_puti", { 5, A }, on)
	call(vm, "trap_putf", { f2b(1.5), B }, on)
	call(vm, "trap_puts", { A }, on)
	call(vm, "trap_stputi", { -3, A }, on)
	check.eq(log[1], "BDX say INT 5")
	check.eq(log[2], "BDX say r 1.5")
	check.eq(log[3], "BDX say INT")
	check.eq(log[4], "BDX say INT -3")
	call(vm, "trap_puts", { A }, { fight = {} })
	check.eq(#log, 4, "debug off: silent")
end)

check.run("strings in the program bytes are read too (push.bd)", function()
	local log = {}
	local hdr = ("test") .. string.rep("\0", 12) .. i32(64) .. i32(512) .. i32(512) .. i32(0) .. i32(0)
	local vm = BdxVM.new(BdxVM.load(hdr .. u16(0x0089) .. "hey!\0\0"), {}, function(l) log[#log + 1] = l end)
	call(vm, "trap_puts", { BdxVM.PROG + #hdr + 2 }, { fight = { debug = true } })
	check.eq(log[1], "BDX say hey!")
end)

-- opt-in: the real script's missing list has none of these calls
local path = os.getenv("KH2SORA_BDX")
if path then
	check.run("real script: no math call missing", function()
		local f = assert(io.open(path, "rb")); local bytes = f:read("*a"); f:close()
		for _, m in ipairs(BdxCall.missing(BdxVM.load(bytes))) do
			local n = m:match("^0,%d+ (.*)") or ""
			check.eq(n:find("^%a+_vector_") or n:find("^trap_random_") or n:find("^trap_memory_")
				or n:find("^trap_st?put") or n == "trap_fixrad" or n == "trap_absf" or n == "trap_frametime" or false, false, m)
		end
	end)
end
