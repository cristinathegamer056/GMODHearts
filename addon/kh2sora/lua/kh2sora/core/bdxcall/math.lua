-- Pure engine calls of the BDX interpreter: vectors, random, memory, fixrad, absf, frametime, debug print.
-- Read from the PC exe's set 0 trap table (EXE, 16 bytes a row: function, flags); each call's own function is
-- its tag. Meanings and units: our notes section 5. Pure: no GMod globals.
-- Under LuaJIT, require("kh2sora.core.bdxcall.math") registers into require("kh2sora.core.bdxcall").
-- Under GMod (include runs a file again, so the registry must be handed in): include(this).install(BdxCall).
--
-- A vector = 4 floats (x, y, z, w) at an address. KH2 answers a vector call with ONE fixed vector per call (a static in
-- the exe, overwritten by the next call of the same kind); rotx, outer_product and rot share one (EXE).
-- Here those statics are 16-byte slots at BdxVM.SCRATCH. Most calls first zero any NaN part of their inputs, in place.
-- Angles in radians, yaw = atan2(x, z); frametime = 60 Hz frames this step (1 in normal play).
-- ctx.fight: rng = the random state (a seed number; KH2 keeps one for the whole game), frametime (default 1),
-- debug = log the script's put* lines as "BDX say ..." (the caller sets it from kh2sora_debug_boss).
local BdxVM, MobRows
if include then BdxVM, MobRows = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/mobrows.lua")
else BdxVM, MobRows = require("kh2sora.core.bdxvm"), require("kh2sora.core.mobrows") end
local bit = bit or require("bit")
local band, rshift = bit.band, bit.rshift
local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke

local M = {}

local PI = 3.1415927410125732 -- KH2's float pi (EXE), 2 pi (EXE)
local TWO_PI = 6.2831854820251465
local MAX_FT = 6 -- frametime cap (EXE)
M.MAX_FT = MAX_FT
local RNG0 = 0x00020140 -- the exe's stored seed word (EXE), used when the fight brings none
local HEAP = BdxVM.SCRATCH + 0x100000 -- memory_alloc blocks
M.SLOT = { add = 0, sub = 1, mul = 2, roty = 3, shared = 4, -- shared = rotx / outer_product / rot
	obj = 5, moved = 6, wish = 7, -- core/bdxcall/obj.lua: obj = pos / dir / target_pos / step_pos / bone (EXE)
	strike = 8, reflect = 9, -- core/bdxcall/battle.lua: strike_raid_calc_xyzrot (EXE, also the bghit answers), reflect vector (EXE)
	fxpos = 10 } -- core/bdxcall/world.lua: effect_pos (EXE)
local function slot(k) return BdxVM.SCRATCH + 16 * M.SLOT[k] end

local function rd(vm, a) return b2f(peek(vm, a)) end
local function getv(vm, a) return rd(vm, a), rd(vm, a + 4), rd(vm, a + 8), rd(vm, a + 12) end
local function setv(vm, a, x, y, z, w)
	poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w))
end
-- KH2 zeroes a NaN part of an input vector in place before using it
local function clean(vm, a)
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
local function f(v) return b2f(f2b(v)) end -- round to float32
local function norm3(x, y, z)
	local l = math.sqrt(x * x + y * y + z * z)
	if l ~= 0 then return x / l, y / l, z / l, l end
	return x, y, z, 0
end
-- angle wrap of EXE (-pi..pi; pi -> -pi, -pi -> pi) (x > 0: fmod(x + pi, 2pi) - pi; else pi - fmod(pi - x, 2pi))
local function wrap(a)
	if a > 0 then return math.fmod(a + PI, TWO_PI) - PI end
	return PI - math.fmod(PI - a, TWO_PI)
end
M.wrap = wrap
local function ft(ctx)
	local v = ctx and ctx.fight and ctx.fight.frametime or 1
	if v > MAX_FT then v = MAX_FT end
	return v
end
-- axis-angle rotation of EXE (right hand; the axis is made unit, a zero axis leaves c * v), w kept
local function rot(x, y, z, ax, ay, az, ang)
	ax, ay, az = norm3(ax, ay, az)
	local s, c = math.sin(ang), math.cos(ang)
	local t = 1 - c
	return (ax * ax * t + c) * x + (ax * ay * t - s * az) * y + (s * ay + ax * az * t) * z,
		(s * az + ax * ay * t) * x + (ay * ay * t + c) * y + (ay * az * t - s * ax) * z,
		(ax * az * t - s * ay) * x + (s * ax + ay * az * t) * y + (az * az * t + c) * z
end

-- random: KH2's generator, seed = seed * 69069 (mod 2^32), no add (EXE)
local fallback = {}
local function next_rand(ctx)
	local fight = ctx and ctx.fight or fallback
	local s = (fight.rng or RNG0) % 4294967296
	s = (s * 69069) % 4294967296 -- below 2^53: exact
	fight.rng = s
	return s
end
local function unit_rand(ctx) return f(next_rand(ctx)) * 2 ^ -32 end -- float(seed) x 2^-32 (KH2's constant)

-- memory: a block heap per vm in SCRATCH (KH2: the game's heap, EXE)
local function heap(vm)
	local h = vm.bdx_heap
	if not h then h = { top = HEAP, size = {}, free = {} }; vm.bdx_heap = h end
	return h
end

-- another enemy, one of another machine, that a call here has given a handle (core/bdxcall/battle.lua far_handle): that object while it is there | nil
function M.far(ctx, h)
	local o = ctx and ctx.far and ctx.far.by[h]
	return o and not o.left and o or nil
end

-- which ordinary enemy's fight this is: by its sheet, each kind has one of its own (core/mobrows.lua) -> row, name | nil (a boss)
function M.kind(ctx)
	if not (ctx and ctx.world and ctx.world.mob) then return nil end
	local sheet = ctx.fight and ctx.fight.sheet_row
	for name, r in pairs(MobRows.ROWS) do if r.sheet == sheet then return r, name end end
end

-- a heap block of n bytes (16-aligned), its address; also the battle calls' blocks (teamwork_alloc)
function M.alloc(vm, bytes)
	local h = heap(vm)
	local n = math.max(16, math.ceil((bytes % 4294967296) / 16) * 16)
	local list = h.free[n]
	local addr
	if list and #list > 0 then addr = table.remove(list)
	else addr = h.top; h.top = h.top + n end
	h.size[addr] = n
	return addr
end

-- the script's C strings (labels for the debug print), in program bytes or written memory
local function byte_at(vm, a)
	local w = a - a % 4
	local v = vm.mem[w]
	if v == nil and a >= 0 and a < BdxVM.WORK then return vm.prog.code:byte(a + 1) or 0 end
	return band(rshift(v or 0, 8 * (a % 4)), 0xFF)
end
local function cstr(vm, a)
	local out = {}
	for i = 0, 255 do
		local c = byte_at(vm, a + i)
		if c == 0 then break end
		out[#out + 1] = string.char(c)
	end
	return table.concat(out)
end
M.cstr = cstr
local function say(vm, ctx, s)
	if ctx and ctx.fight and ctx.fight.debug then vm.log("BDX say " .. s) end
end
local function fmtf(v) return ("%.6g"):format(v) end

local DEFS = {
	-- debug print: empty functions in the retail PC exe (they only return); ours log behind the debug flag
	{ 0, 0, "EXE", function(vm, a, ctx) say(vm, ctx, cstr(vm, a[2]) .. " " .. a[1]) end }, -- puti(int, label)
	{ 0, 1, "EXE", function(vm, a, ctx) say(vm, ctx, cstr(vm, a[2]) .. " " .. fmtf(b2f(a[1]))) end }, -- putf
	{ 0, 2, "EXE", function(vm, a, ctx) say(vm, ctx, cstr(vm, a[1])) end }, -- puts(label)
	{ 0, 24, "EXE", function(vm, a, ctx) say(vm, ctx, cstr(vm, a[2]) .. " " .. a[1]) end }, -- stputi
	-- frametime: the game's step in 60 Hz frames x game speed, at most 6 (EXE set by EXE)
	{ 0, 3, "EXE", function(vm, a, ctx) return one(f2b(ft(ctx))) end },
	{ 0, 23, "EXE", function(vm, a) return { f2b(math.abs(b2f(a[1]))) } end }, -- absf
	{ 0, 43, "EXE", function(vm, a) -- fixrad: not finite -> 0, else wrapped
		local v = b2f(a[1])
		if v ~= v or v == math.huge or v == -math.huge then return { 0 } end
		return { f2b(wrap(v)) }
	end },
	{ 0, 4, "EXE", function(vm, a) -- vector_add(a, b): a + b, all 4
		local x, y, z, w = clean(vm, a[1])
		local p, q, r, s = clean(vm, a[2])
		setv(vm, slot("add"), x + p, y + q, z + r, w + s)
		return one(slot("add"))
	end },
	{ 0, 5, "EXE", function(vm, a) -- vector_sub(a, b): a - b, all 4
		local x, y, z, w = clean(vm, a[1])
		local p, q, r, s = clean(vm, a[2])
		setv(vm, slot("sub"), x - p, y - q, z - r, w - s)
		return one(slot("sub"))
	end },
	{ 0, 6, "EXE", function(vm, a) -- vector_len(v): |xyz|
		local x, y, z = getv(vm, a[1])
		return one(f2b(math.sqrt(x * x + y * y + z * z)))
	end },
	{ 0, 7, "EXE", function(vm, a) -- vector_normalize(v): in place, length into w, answers the length
		local x, y, z = getv(vm, a[1])
		local nx, ny, nz, l = norm3(x, y, z)
		setv(vm, a[1], nx, ny, nz, l)
		return one(f2b(l))
	end },
	{ 0, 13, "EXE", function(vm, a) -- vector_roty(v, ang): about +y, +x by pi/2 -> -z (EXE)
		local x, y, z, w = clean(vm, a[1])
		local t = wrap(b2f(a[2]))
		local s, c = math.sin(t), math.cos(t)
		setv(vm, slot("roty"), c * x + s * z, y, c * z - s * x, w)
		return one(slot("roty"))
	end },
	{ 0, 68, "EXE", function(vm, a) -- vector_rotx(v, ang): about +x, +y by pi/2 -> +z (EXE)
		local x, y, z, w = clean(vm, a[1])
		local t = wrap(b2f(a[2]))
		local s, c = math.sin(t), math.cos(t)
		setv(vm, slot("shared"), x, c * y - s * z, s * y + c * z, w)
		return { slot("shared") }
	end },
	{ 0, 21, "EXE", function(vm, a) -- vector_get_rot_xz(a, b): yaw(b) - yaw(a), wrapped
		local x, _, z = getv(vm, a[1])
		local p, _, r = getv(vm, a[2])
		return { f2b(wrap(f(math.atan2(p, r)) - f(math.atan2(x, z)))) }
	end },
	{ 0, 35, "EXE", function(vm, a) -- method_vector_scale(v, k): v x k in place, all 4
		local x, y, z, w = getv(vm, a[1])
		local k = b2f(a[2])
		setv(vm, a[1], x * k, y * k, z * k, w * k)
	end },
	{ 0, 36, "EXE", function(vm, a) -- vector_mul(v, k): v x k, all 4
		local x, y, z, w = clean(vm, a[1])
		local k = b2f(a[2])
		setv(vm, slot("mul"), x * k, y * k, z * k, w * k)
		return one(slot("mul"))
	end },
	{ 0, 42, "EXE", function(vm, a) -- vector_atan_xz(v): yaw = atan2(x, z)
		local x, _, z = clean(vm, a[1])
		return { f2b(math.atan2(x, z)) }
	end },
	{ 0, 45, "EXE", function(vm, a, ctx) -- vector_addf(dst, dir, speed): dst += unit(dir) x speed x frametime
		local x, y, z, w = clean(vm, a[1])
		local p, q, r, s = clean(vm, a[2])
		p, q, r = norm3(p, q, r)
		local k = f(b2f(a[3]) * ft(ctx))
		setv(vm, a[1], x + p * k, y + q * k, z + r * k, w + s * k)
	end },
	{ 0, 46, "EXE", function(vm, a, ctx) -- vector_homing(v, to, rate): v = unit(v) turned toward `to`
		-- by at most rate x frametime radians, w = 0 (EXE)
		local x, y, z = clean(vm, a[1])
		local p, q, r = clean(vm, a[2])
		x, y, z = norm3(x, y, z)
		p, q, r = norm3(p, q, r)
		local d = f(x * p + y * q + z * r)
		local ang = 0
		if d < 1 then ang = PI; if d > -1 then ang = math.acos(d) end end
		local lim = f(b2f(a[3]) * ft(ctx))
		local use = lim
		if ang <= lim and -lim <= ang then use = ang end
		local ax, ay, az = y * r - z * q, z * p - x * r, x * q - y * p
		local nx, ny, nz = rot(x, y, z, ax, ay, az, use)
		setv(vm, a[1], nx, ny, nz, 0)
	end },
	{ 0, 82, "EXE", function(vm, a) -- vector_outer_product(a, b): a x b, w = 0
		local p, q, r = clean(vm, a[2])
		local x, y, z = clean(vm, a[1])
		setv(vm, slot("shared"), y * r - z * q, z * p - x * r, x * q - y * p, 0)
		return { slot("shared") }
	end },
	{ 0, 83, "EXE", function(vm, a) -- vector_rot(v, axis, ang): about the axis, right hand, w kept
		local ax, ay, az = clean(vm, a[2])
		local x, y, z, w = clean(vm, a[1])
		local nx, ny, nz = rot(x, y, z, ax, ay, az, wrap(b2f(a[3])))
		setv(vm, slot("shared"), nx, ny, nz, w)
		return { slot("shared") }
	end },
	{ 0, 91, "EXE", function(vm, a) -- vector_inner_prodcut(a, b): dot of the unit copies = cosine
		local x, y, z = clean(vm, a[1])
		local p, q, r = clean(vm, a[2])
		x, y, z = norm3(x, y, z)
		p, q, r = norm3(p, q, r)
		return { f2b(x * p + y * q + z * r) }
	end },
	{ 0, 16, "EXE", function(vm, a, ctx) -- random_get(n): seed / ceil(2^32 / n), in [0, n)
		local n = a[1] % 4294967296
		local s = next_rand(ctx)
		if n == 0 then return { 0 } end -- KH2 divides by zero here; never seen in a script
		return { math.floor(s / math.floor((n - 1 + 4294967296) / n)) }
	end },
	{ 0, 17, "EXE", function(vm, a, ctx) -- random_getf(k): k x [0, 1)
		return one(f2b(unit_rand(ctx) * b2f(a[1])))
	end },
	{ 0, 18, "EXE", function(vm, a, ctx) -- random_range(lo, hi): lo + (hi - lo) x [0, 1)
		local u = unit_rand(ctx)
		local lo = b2f(a[1])
		return { f2b(f(f(b2f(a[2]) - lo) * u) + lo) }
	end },
	{ 0, 47, "EXE", function(vm, a) -- memory_alloc(bytes) -> address (16-aligned; content: GUESS 0)
		return { M.alloc(vm, a[1]) }
	end },
	{ 0, 48, "EXE", function(vm, a) -- memory_free(address)
		local h = heap(vm)
		local addr = a[1]
		local n = h.size[addr]
		if not n then vm.log(("BDX free of unknown block %d"):format(addr)); return end
		for i = 0, n - 4, 4 do vm.mem[addr + i] = nil end
		h.size[addr] = nil
		h.free[n] = h.free[n] or {}
		table.insert(h.free[n], addr)
	end },
}

function M.install(BdxCall)
	for _, d in ipairs(DEFS) do BdxCall.register("math", d[1], d[2], d[4], d[3]) end
end

if not include then M.install(require("kh2sora.core.bdxcall")) end

return M
