-- Engine calls that only Sephiroth's script names. Read from the Steam PC exe (set tables EXE set 1, EXE set 2); each call's own function is its tag. Pure.
-- Under LuaJIT, require("kh2sora.core.bdxcall.seph") registers into require("kh2sora.core.bdxcall"). Under GMod: include(this).install(BdxCall), after the other groups.
-- Events of his boss object for the glue (sv_boss.lua), id = the fighter: { "fly_to_jump", id }  { "mpdrive", id, k }
local BdxVM, BdxMath, BossObj, BossFight
if include then
	BdxVM, BdxMath = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bdxcall/math.lua")
	BossObj, BossFight = include("kh2sora/core/bossobj.lua"), include("kh2sora/core/bossfight.lua")
else
	BdxVM, BdxMath = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall.math")
	BossObj, BossFight = require("kh2sora.core.bossobj"), require("kh2sora.core.bossfight")
end
local bor = (bit or require("bit")).bor
local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke

local M = {}

local QUARTER = 0.7853981852531433 -- pi / 4 (EXE)
local BGPOS = BdxVM.SCRATCH + 0x360000 -- where 2,42 answers (KH2: a pointer into the attack, +0xB4)

local function setv(vm, a, x, y, z, w) poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w)) end
local function rd(vm, a) local v = b2f(peek(vm, a)); if v ~= v then poke(vm, a, 0); return 0 end return v end -- (KH2 zeroes a NaN part in place)
local function obj(vm, ctx, a) return a ~= 0 and ctx.world and ctx.world.obj and ctx.world.obj(peek(vm, a + 4)) or nil end
-- the fighter an object record names, still in the fight | nil
local function fighter(vm, ctx, a)
	local id = a ~= 0 and ctx.fight and BossFight.id_of(ctx.fight, peek(vm, a + 4)) or nil
	return id and BossFight.alive(ctx.fight, id) and id or nil
end
local function attack(ctx, h) return ctx.fight and ctx.fight.attacks[h] end
local VAC0 = BdxVM.SCRATCH + 0x380000 -- the pulls we hand out (KH2: a pointer to one of 0x34 bytes)
local function vacuum(ctx, h) return ctx.fight.vacuums and ctx.fight.vacuums[h] end
local function mul32(a, k) -- (32 bits, unsigned)
	local lo, hi = k % 65536, math.floor(k / 65536)
	return (a * lo + ((a * hi) % 65536) * 65536) % 4294967296
end

-- bg_get_random_pos_air(centre, r0, r1, h0, h1) (EXE): the dice, the spokes and the radius of bg_get_random_pos (core/bdxcall/world.lua, the
-- same seed and counter), but no floor is asked for: y = the centre's less a height in h0 .. h1, drawn for each spoke (y down, so his -100 is 1 m LOWER). The way
-- from the centre to 20 cm past the spot, 100 cm over it, must be clear; none is: the centre itself.
-- Ours: both ends of that way are LIFT higher. KH2's floor is flat and has one side; over a map's own a line along the ground would meet every little rise
local LIFT = 40 -- cm (core/ring.lua FLAT: how uneven his floor may be)
local function random_air(vm, ctx, cx, cy, cz, r0, r1, h0, h1)
	local st = vm.bdx_bgrand
	if not st then st = { seed = 1, n = 0 }; vm.bdx_bgrand = st end
	local function part(s) return b2f(f2b(s)) * 2 ^ -32 end
	local r = part(mul32(st.seed, 69069)) * (r1 - r0) + r0
	st.seed = mul32(st.seed, 0x1C587629)
	local base = bor(math.floor(st.n / 4) % 2, st.n * 2) * QUARTER + part(st.seed) * QUARTER
	st.n = (st.n + 1) % 8
	local w, k = ctx.world, 0
	while r0 <= r do
		k = k + 1
		local a = BdxMath.wrap(k * QUARTER + base)
		local s, c = math.sin(a), math.cos(a)
		st.seed = mul32(st.seed, 69069)
		local y = cy - (part(st.seed) * (h1 - h0) + h0)
		if not (w and w.line and w.line({ x = cx, y = cy - LIFT, z = cz }, { x = cx + s * (r + 20), y = y - 100 - LIFT, z = cz + c * (r + 20) })) then return cx + s * r, y, cz + c * r end
		if k > 7 then r, k = r - 100, 0 end
	end
	return cx, cy, cz
end

local DEFS = {
	-- obj_fly_to_jump(obj) (EXE): his action becomes the fall, with the way he has just gone as its speed. Ours: the free player's own mover does that
	{ 1, 95, "EXE", function(vm, a, ctx)
		local id, o = fighter(vm, ctx, a[1]), obj(vm, ctx, a[1])
		if not id then return end
		if o then BossObj.idle(o) end
		BossObj.event(ctx.boss, { "fly_to_jump", id })
	end },
	-- obj_set_fall_motion / obj_set_land_motion(obj, slot): obj+0x118 / +0x11C. His script gives a Sora 4 and 5, what he falls and lands with anyway. Until he is held again (BossObj.capture)
	{ 1, 179, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.fall_slot = a[2] end end },
	{ 1, 180, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.land_slot = a[2] end end },
	{ 1, 248, "EXE", function(vm, a, ctx)
		local x, y, z = random_air(vm, ctx, rd(vm, a[1]), rd(vm, a[1] + 4), rd(vm, a[1] + 8), b2f(a[2]), b2f(a[3]), b2f(a[4]), b2f(a[5]))
		local at = BdxVM.SCRATCH + 16 * BdxMath.SLOT.obj -- (EXE, as bg_get_random_pos)
		setv(vm, at, x, y, z, 1)
		return { at }
	end },
	{ 1, 309, "EXE", function(vm, a, ctx) return { ctx.fight and BossFight.id_of(ctx.fight, a[1]) and 1 or 0 } end }, -- sysobj_is_player(h): obj+0x6C8 bit 7
	-- obj_start_mpdrive(obj, k) (EXE): MP 0, and MP Charge runs for k x his own charge time
	{ 1, 353, "EXE", function(vm, a, ctx)
		local id = fighter(vm, ctx, a[1])
		if id then BossObj.event(ctx.boss, { "mpdrive", id, b2f(a[2]) }) end
	end },
	-- damage_exec_reaction(dmg): bit 0 of the record's +0x18 = the reaction has been done; the class's own (EXE) then returns at once: no flinch, no blow (core/bossrun.lua hit_boss)
	{ 2, 15, "EXE", function(vm, a) if a[1] ~= 0 then poke(vm, a[1] + 0x18, bor(peek(vm, a[1] + 0x18), 1)) end end },
	{ 2, 42, "EXE", function(vm, a, ctx) -- attack_hit_bg_pos(atk): where it met the map (core/bossrun.lua attack_map)
		local r = attack(ctx, a[1])
		local p = r and r.bg or { 0, 0, 0 }
		setv(vm, BGPOS, p[1], p[2], p[3], 1)
		return { BGPOS }
	end },
	{ 2, 67, "EXE", function(vm, a, ctx) -- attack_new_combo_group() (EXE): one counter for the game, ours for the fight
		local f = ctx.fight
		local n = (f.combo_group or 0x100) + 1
		f.combo_group = n > 0x10000000 and 0x100 or n
		return { f.combo_group }
	end },
	-- the pull (core/pull.lua; EXE the defaults, EXE the work): f.vacuums[handle] = { x, z, speed, near, rate, reach, rot, ignore = {[kind] = true} }
	{ 2, 77, "EXE", function(vm, a, ctx) -- vacuum_create(pos, speed)
		local f = ctx.fight
		f.vacuums, f.vacuum_n = f.vacuums or {}, (f.vacuum_n or 0) + 1
		local h = VAC0 + 16 * f.vacuum_n
		f.vacuums[h] = { h = h, x = rd(vm, a[1]), z = rd(vm, a[1] + 8), speed = b2f(a[2]), near = 100, rate = 0.01, reach = 0, rot = 0, ignore = {} }
		return { h }
	end },
	{ 2, 78, "EXE", function(vm, a, ctx) if ctx.fight.vacuums then ctx.fight.vacuums[a[1]] = nil end end }, -- vacuum_destroy(v)
	{ 2, 79, "EXE", function(vm, a, ctx) local v = vacuum(ctx, a[1]); if v then v.ignore[a[2]] = true end end }, -- vacuum_set_ignore_type(v, kind): 3 = bosses, he himself
	{ 2, 82, "EXE", function(vm, a, ctx) local v = vacuum(ctx, a[1]); if v then v.rot = b2f(a[2]) end end }, -- vacuum_set_rot_speed: round the middle; his is 0, not built
	{ 2, 83, "EXE", function(vm, a, ctx) local v = vacuum(ctx, a[1]); if v then v.near = b2f(a[2]) end end },
	{ 2, 84, "EXE", function(vm, a, ctx) local v = vacuum(ctx, a[1]); if v then v.rate = b2f(a[2]) end end },
	{ 7, 32, "GUESS", function(vm, a, ctx) local v = vacuum(ctx, a[1]); if v then v.reach = b2f(a[2]) end end }, -- vacuum_set_effective_range(v, r): by its name, the word +0x14 of EXE
}
M.DEFS = DEFS

-- KH2 has one screen and one camera. The whites and camera calls of a fighter's thread, or of an act that is about one (fight.face), say whose: event .who. For a boss with own words only
local WHOSE = { { 0, 31 }, { 0, 32 }, { 1, 207 }, { 1, 295 } } -- func_screen_whiteout / whitein, camera_watch / _reset (core/bdxcall/world.lua)
local function whose(fn)
	return function(vm, a, ctx, th)
		local f, o = ctx.fight, ctx.boss
		if not (f and f.own and o) then return fn(vm, a, ctx, th) end
		local last = o.events[#o.events]
		local r = fn(vm, a, ctx, th)
		local e = o.events[#o.events]
		if e and e ~= last then e.who = th and th.fighter or f.face and th == f.face.th and f.face.id or nil end
		return r
	end
end

function M.install(BdxCall)
	for _, c in ipairs(WHOSE) do
		local r = BdxCall.get(c[1], c[2])
		if r then BdxCall.register(r.group, c[1], c[2], whose(r.fn), r.tag) end
	end
	for _, d in ipairs(DEFS) do BdxCall.register("seph", d[1], d[2], d[4], d[3]) end
end

if not include then M.install(require("kh2sora.core.bdxcall")) end

return M
