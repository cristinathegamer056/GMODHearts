-- Engine calls of the groups target / attack / btlobj / enemy / sheet / damage / teamwork / strike / limit: whom the
-- boss aims at, his attacks, his stats sheet and the break-out meter. Read from the PC exe's trap tables (set 1 EXE
-- EXE, set 2 EXE, set 6 EXE, set 10 EXE); each call's own function is its tag.
-- Meanings and units: our notes section 5. Pure.
-- Under LuaJIT, require("kh2sora.core.bdxcall.battle") registers into require("kh2sora.core.bdxcall").
-- Under GMod: include(this).install(BdxCall).
--
-- The group rules are in core/bossfight.lua (ctx.fight = a BossFight): a target search answers the fighter that rule
-- 7 picks; an out fighter is never "existing", so the boss's own target record finds another one (btlobj_target).
--
-- A target (KH2: 16 bytes in script-visible memory) = 4 words: object handle, part, attack handle (0 = none),
-- kind (-1 = set by hand). The boss's own target record (KH2 obj+0xBF8) sits at TGT; target_dup hands out copies.
-- An attack (KH2: a YS::ATTACK_MAGIC engine object, 0x138 bytes) is a handle here; its record is fight.attacks[h] =
-- { atkp_row, sub, group, shape, bone, owner, pax, flags, callback, reflecter }: the glue (plan 2 Task 7) turns
-- it into hits on fighters through the hurt path (KH2Sora.HurtTake) and reports back with BossFight.attack_hit.
-- Attack flags (attack+8): 1 has a position, 2 hit an object, 4 moved more than 2 x frametime this frame,
-- 8 / 0x10 hit the background, 0x20 line shape, 0x200 reflected, 0x800 freed.
local BdxVM, BdxMath, BossFight, BossObj, BossFx
if include then
	BdxVM = include("kh2sora/core/bdxvm.lua")
	BdxMath = include("kh2sora/core/bdxcall/math.lua")
	BossFight = include("kh2sora/core/bossfight.lua")
	BossObj = include("kh2sora/core/bossobj.lua")
	BossFx = include("kh2sora/core/bossfx.lua")
else
	BdxVM = require("kh2sora.core.bdxvm")
	BdxMath = require("kh2sora.core.bdxcall.math")
	BossFight = require("kh2sora.core.bossfight")
	BossObj = require("kh2sora.core.bossobj")
	BossFx = require("kh2sora.core.bossfx")
end
local bit = bit or require("bit")
local band, bor, bnot = bit.band, bit.bor, bit.bnot
local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke

local M = {}

local PI = 3.1415927410125732 -- EXE
local TWO_PI = 6.2831854820251465 -- EXE
local HALF_PI = 1.5707963705062866 -- EXE (and -: EXE)
local GIMBAL = 1.9073486328125e-06 -- EXE
M.TGT = BdxVM.SCRATCH + 0x310000 -- the boss's own target record (KH2 obj+0xBF8)
M.TPOOL = BdxVM.SCRATCH + 0x320000 -- target_dup records (KH2: a pool of 20-byte rows, EXE)
M.ATK0 = BdxVM.SCRATCH + 0x400000 -- attack handles (KH2: a pointer to the attack object)
M.ATK_STEP = 0x140
M.DMG = BdxVM.SCRATCH + 0x330000 -- the damage records the glue hands to the script's damage trigger (core/bossrun.lua:
M.DMG_STEP = 0x80 --              one per live trigger 6, M.DMG + k x DMG_STEP; plan 3 Task 4 carry 2)
M.DMG_ROW = 0x70 -- (ours) where in a record's step the attack row lies that its word +0x20 points to

local function slot(k) return BdxVM.SCRATCH + 16 * BdxMath.SLOT[k] end
local function rd(vm, a) return b2f(peek(vm, a)) end
local function getv(vm, a) return rd(vm, a), rd(vm, a + 4), rd(vm, a + 8), rd(vm, a + 12) end
local function setv(vm, a, x, y, z, w)
	poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w))
end
local function clean(vm, a) -- KH2 zeroes a NaN part of an input vector in place
	for i = 0, 12, 4 do
		local v = rd(vm, a + i)
		if v ~= v then poke(vm, a + i, 0) end
	end
	return getv(vm, a)
end
local function b(v) return v and 1 or 0 end
local function ft(ctx)
	local v = ctx and ctx.fight and ctx.fight.frametime or 1
	if v > BdxMath.MAX_FT then v = BdxMath.MAX_FT end -- 6 (EXE)
	return v
end
local function unit(x, y, z) -- EXE: zero stays zero
	local l = math.sqrt(x * x + y * y + z * z)
	if l ~= 0 then return x / l, y / l, z / l, l end
	return x, y, z, 0
end
local function cross(ax, ay, az, bx, by, bz) -- EXE (a x b)
	return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
end

local function fight_of(ctx) return ctx and ctx.fight end
local function boss_of(ctx, h)
	if h == 0 or not ctx then return nil end
	if ctx.boss and ctx.boss.handle == h then return ctx.boss end
	if ctx.world and ctx.world.obj then return ctx.world.obj(h) end
end
local function rec_handle(vm, a) -- an obj record address -> its engine handle (the word at +4)
	if a == 0 then return 0 end
	return peek(vm, a + 4)
end

-- a handle's position (KH2 cm, y down) and whether it exists: a fighter (rule 5: out = gone), or an object
local function locate(ctx, h)
	local fight = fight_of(ctx)
	local id = fight and BossFight.id_of(fight, h)
	if id then
		local x, y, z = BossFight.where(fight, id)
		if x then return x, y, z end
		return nil
	end
	local o = boss_of(ctx, h)
	if o and not o.left then return o.pos.x, o.pos.y, o.pos.z end
end

------------------------------------------------------------------ targets (4 words)
local function t_set(vm, t, h, part, atk, kind)
	poke(vm, t, h); poke(vm, t + 4, part); poke(vm, t + 8, atk); poke(vm, t + 12, kind)
end
local function t_clear(vm, t) t_set(vm, t, 0, 0, 0, -1) end -- EXE

local function atk_rec(ctx, h)
	local fight = fight_of(ctx)
	return fight and fight.attacks[h]
end

-- EXE: an attack target exists while the attack does; else the object must be alive
local function t_exist(vm, ctx, t)
	local ah = peek(vm, t + 8)
	if ah ~= 0 then return atk_rec(ctx, ah) ~= nil end
	local h = peek(vm, t)
	return h ~= 0 and locate(ctx, h) ~= nil
end

-- EXE: an attack target -> the attack's position; else the object's target part (its collision row of type 3: BossObj.aim;
-- a fighter's place from the glue); gone -> (0, 0, 0)
local function t_pos(vm, ctx, t)
	local ah = peek(vm, t + 8)
	if ah ~= 0 then
		local r = atk_rec(ctx, ah)
		if r and r.shape.pos then return r.shape.pos[1], r.shape.pos[2], r.shape.pos[3], r end
		return 0, 0, 0
	end
	local h = peek(vm, t)
	local x, y, z = locate(ctx, h)
	if not x then return 0, 0, 0 end
	local fight = fight_of(ctx)
	local o = not (fight and BossFight.id_of(fight, h)) and boss_of(ctx, h) or nil
	if o then return BossObj.aim(o) end
	return x, fight and fight.aim_up and y - fight.aim_up or y, z
end
M.target_point = t_pos

-- EXE kinds: 0 the player (or the lock-on helper EXE's pick), 1 the one who hit it last
-- (obj+0xD40), 2 the player. Roxas' script uses 0 and 2. Ours: every kind -> rule 7's pick (kinds 3-6 search
-- other objects: GUESS the same, not used by Roxas).
local function t_search(vm, ctx, t, kind, keep)
	t_clear(vm, t)
	local fight = fight_of(ctx)
	if fight and not keep then BossFight.repick(fight) end -- an explicit search: a rule 7 boundary
	local id = fight and BossFight.pick_target(fight, fight.now)
	if id then poke(vm, t, BossFight.handle(fight, id)) end
	poke(vm, t + 12, kind)
end

local function pool(vm)
	vm.bdx_tpool = vm.bdx_tpool or { top = M.TPOOL, free = {} }
	return vm.bdx_tpool
end

-- the boss's (or any object's) own target record, refreshed when its target is gone (EXE: not existing
-- and obj+0x6C8 bit 4 (every battle enemy, EXE) and kind ~= 3 -> search kind 2)
local function own_target(vm, ctx, h)
	local boss = ctx and ctx.ally and ctx.ally.run.boss
	if boss and boss.handle ~= h and not ctx.ally.by[h] then -- asked by one of his weapons: the player's own target (his lock-on) is the boss
		t_set(vm, M.TGT + 0x8000, boss.left and 0 or boss.handle, 0, 0, 0)
		return M.TGT + 0x8000
	end
	vm.bdx_tgt = vm.bdx_tgt or { n = 0 }
	local t = vm.bdx_tgt[h]
	if not t then
		t = M.TGT + 16 * vm.bdx_tgt.n
		vm.bdx_tgt.n = vm.bdx_tgt.n + 1
		vm.bdx_tgt[h] = t
		t_clear(vm, t)
	end
	if not t_exist(vm, ctx, t) and peek(vm, t + 12) ~= 3 then t_search(vm, ctx, t, 2, true) end -- the held pick
	return t
end
M.own_target = own_target
-- where it is -> x, y, z | nil (nobody left): range 22's and frame trigger 15's aim (core/bossrun.lua)
function M.own_target_pos(vm, ctx, h)
	local t = own_target(vm, ctx, h)
	if not t_exist(vm, ctx, t) then return nil end
	local x, y, z = t_pos(vm, ctx, t)
	return x, y, z
end

-- the shape distance (EXE): kind 0 = an upright capsule-ish volume (r1 sideways, r2 up and down:
-- y is squeezed by r1 / r2, the length cut by r1, y stretched back), kind 3 = a ball (distance - r1). A plain
-- position (a fighter here: KH2 would use its target part) has kind 0 and no size: the straight distance.
local function shape_dist(px, py, pz, vx, vy, vz, kind, r1, r2)
	local dx, dy, dz = px - vx, py - vy, pz - vz
	if kind == 0 then
		if r1 and r2 and r1 > 0 and r2 > 0 then
			dy = dy * (r1 / r2)
			local ux, uy, uz, l = unit(dx, dy, dz)
			dx, dy, dz = ux * (l - r1), uy * (l - r1), uz * (l - r1)
			dy = dy * (r2 / r1)
		end
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	elseif kind == 3 then
		return math.sqrt(dx * dx + dy * dy + dz * dz) - r1
	end
	return 0
end
M.shape_dist = shape_dist

------------------------------------------------------------------ strike raid rotation
-- (v, u) -> the three angles of a frame looking along -v (EXE): both made unit (w 0); u = v -> u = -y;
-- row0 = unit(u x v), row2 = -v, u is OVERWRITTEN with v x row0, row1 = unit(row2 x row0); then matrix -> angles
-- (EXE) and the smaller of the two equal turns. Answer: the static vector EXE.
local function wrapf(x) -- EXE
	if x <= 0 then while x < -PI do x = x + TWO_PI end
	else while x > PI do x = x - TWO_PI end end
	return x
end
local function asin_c(x) -- EXE
	if x > 1 then return HALF_PI end
	if x < -1 then return -HALF_PI end
	return math.asin(x)
end
local function mat_angles(m) -- m[r][c], rows 1..3
	local s = m[1][3]
	if s < -1 then s = -1 elseif s > 1 then s = 1 end
	local cxy = math.sqrt(math.abs(m[1][1] * m[1][1] + m[1][2] * m[1][2]))
	local e0, e1, e2
	if cxy <= GIMBAL then
		if s <= 0 then e0 = math.atan2(m[2][1], m[2][2]) * 0.5
		else e0 = math.atan2(-m[2][1], m[2][2]) * 0.5 end
		e1 = asin_c(-s)
		if s < 0 then e2 = -e0 else e2 = e0 end
	else
		e2 = math.atan2(m[1][2], m[1][1])
		e1 = asin_c(-s)
		e0 = math.atan2(m[2][3], m[3][3])
	end
	local a0, a1, a2 = wrapf(e0), wrapf(e1), wrapf(e2)
	local b0, b1, b2 = wrapf(e0 + PI), wrapf(PI - e1), wrapf(e2 + PI)
	if b0 * b0 + b1 * b1 + b2 * b2 < a0 * a0 + a1 * a1 + a2 * a2 then return b0, b1, b2 end
	return a0, a1, a2
end
M.mat_angles = mat_angles

local function strike_raid(vm, va, ua)
	clean(vm, va); clean(vm, ua)
	local vx, vy, vz = unit(rd(vm, va), rd(vm, va + 4), rd(vm, va + 8)) -- a copy: v stays as it is
	local ux, uy, uz = unit(rd(vm, ua), rd(vm, ua + 4), rd(vm, ua + 8))
	if ux == vx and uy == vy and uz == vz then ux, uy, uz = 0, -1, 0 end
	local r0x, r0y, r0z = unit(cross(ux, uy, uz, vx, vy, vz))
	local r2x, r2y, r2z = -vx, -vy, -vz
	local nx, ny, nz = cross(vx, vy, vz, r0x, r0y, r0z)
	setv(vm, ua, nx, ny, nz, 0)
	local r1x, r1y, r1z = unit(cross(r2x, r2y, r2z, r0x, r0y, r0z))
	local a, b2, c = mat_angles({ { r0x, r0y, r0z }, { r1x, r1y, r1z }, { r2x, r2y, r2z } })
	setv(vm, slot("strike"), a, b2, c, 0)
	return slot("strike")
end

------------------------------------------------------------------ attacks
local function new_attack(vm, ctx, owner_h, atkp, group, sub, th)
	local fight = fight_of(ctx)
	if not fight then return 0 end
	fight.atk_n = (fight.atk_n or 0) + 1
	local h = M.ATK0 + M.ATK_STEP * fight.atk_n
	local id = BossFight.id_of(fight, owner_h)
	-- rule 7: a new pick before each attack of HIS (the next target question gets it). Not for what a fighter's thread does beside his act (a column)
	if not id and not (th and th.fighter) then BossFight.repick(fight) end
	fight.attacks[h] = {
		handle = h, atkp_row = atkp, sub = sub, group = group, -- KH2 looks the row up by (id, sub) (EXE)
		shape = { pos = nil, from = nil, line = false, r = 0, r2 = 0, set_r = 0, set_r2 = 0, time = nil }, -- set_*: attack_set_radius (+0x104, +0x108)
		bone = nil, -- KH2 has no bone here: the attack moves only by set_pos / set_line
		owner = owner_h, owner_fighter = id, pax = owner_h, flags = 0x100, callback = nil, reflecter = 0,
		only = th and th.fighter and owner_h == 0 and 0 or th and th.only or nil, -- the one fighter it may meet (core/bossparty.lua); nil = everybody; 0 = nobody: it is a fighter's who is out
		by = th,
	}
	if fight.attack_log ~= false then fight.log(("kh2sora: boss attack new %d atkp %d"):format(h, atkp)) end
	return h
end

local function attack_rv(vm, ctx, r) -- EXE -> the static EXE
	local p = r.shape.pos or { 0, 0, 0 }
	local o = boss_of(ctx, r.owner)
	local dx, dy, dz = 0, 0, 0
	if o and not o.left then -- toward the owner's target point (KH2 EXE; ours: pos raised, as obj_target_pos)
		local h = o.def and o.def.target_height or 100 -- GUESS: 100 cm, as obj.lua's target height
		dx, dy, dz = unit(o.pos.x - p[1], o.pos.y - h - p[2], o.pos.z - p[3])
	else
		local fight = fight_of(ctx)
		local id = fight and BossFight.id_of(fight, r.reflecter)
		local d = id and fight.dir and { fight.dir(id) }
		if d and d[1] then dx, dy, dz = d[1], d[2] or 0, d[3] end
	end
	local fight = fight_of(ctx)
	local id = fight and BossFight.id_of(fight, r.reflecter)
	if id and BossFight.alive(fight, id) then -- the reflecter's own target (a fighter: its lock-on)
		local lx, ly, lz = fight.lock(id)
		if lx then
			local ex, ey, ez = unit(lx - p[1], ly - p[2], lz - p[3])
			dx, dy, dz = unit(dx + ex, dy + ey, dz + ez)
		end
	end
	setv(vm, slot("reflect"), dx, dy, dz, 1)
	return slot("reflect")
end

local DEFS = {
	------------------------------------------------------------------ target
	{ 1, 120, "EXE", function(vm, a, ctx) -- target_pos(t) -> the shared object vector, w 1 (EXE)
		local x, y, z = t_pos(vm, ctx, a[1])
		setv(vm, slot("obj"), x, y, z, 1)
		return { slot("obj") }
	end },
	{ 1, 121, "EXE", function(vm, a, ctx) -- target_search(t, obj, kind) (EXE)
		t_search(vm, ctx, a[1], a[3])
	end },
	{ 1, 131, "EXE", function(vm, a, ctx) -- target_dup(t) -> a new record, a copy (EXE)
		local p = pool(vm)
		local n = table.remove(p.free)
		if not n then n = p.top; p.top = p.top + 16 end
		for i = 0, 12, 4 do poke(vm, n + i, peek(vm, a[1] + i)) end
		return { n }
	end },
	{ 1, 132, "EXE", function(vm, a, ctx) -- target_free(t): the record back to the pool (EXE)
		local p = pool(vm)
		if a[1] >= M.TPOOL and a[1] < p.top then p.free[#p.free + 1] = a[1] end
	end },
	{ 1, 140, "EXE", function(vm, a, ctx) -- target_is_exist(t) (EXE)
		return { b(t_exist(vm, ctx, a[1])) }
	end },
	{ 1, 160, "EXE", function(vm, a, ctx) -- target_set_obj(t, obj): that object, part 0, kind -1 (EXE)
		t_set(vm, a[1], rec_handle(vm, a[2]), 0, 0, -1)
	end },
	{ 6, 9, "EXE", function(vm, a, ctx) -- target_dist(t, v) -> float (EXE)
		local vx, vy, vz = clean(vm, a[2])
		local x, y, z, r = t_pos(vm, ctx, a[1])
		local d
		if r then d = shape_dist(x, y, z, vx, vy, vz, 0, r.shape.r, r.shape.r2) -- an attack: its two radii
		else d = shape_dist(x, y, z, vx, vy, vz, 0) end
		return { f2b(d) }
	end },
	-- target_searcher_search_obj(t, obj, v): t cleared, then the object's target part nearest to v (EXE);
	-- a fighter has one part here (part 0); a gone one leaves t cleared
	{ 6, 11, "EXE", function(vm, a, ctx)
		clean(vm, a[3])
		t_clear(vm, a[1])
		local h = rec_handle(vm, a[2])
		if h ~= 0 and locate(ctx, h) then t_set(vm, a[1], h, 0, 0, -1) end
	end },
	{ 6, 16, "EXE", function(vm, a) t_clear(vm, a[1]) end }, -- target_clear(t) (EXE)

	------------------------------------------------------------------ btlobj / enemy / sheet / damage
	{ 2, 23, "EXE", function(vm, a, ctx) -- btlobj_target(obj) -> the object's own target record
		return { own_target(vm, ctx, rec_handle(vm, a[1])) }
	end },
	-- btlobj_set_sheet(obj, enmp row, x): a new sheet from that row (EXE); the
	-- third argument is not passed on. Rule 6's HP scale is applied in BossFight.set_sheet.
	{ 2, 9, "EXE", function(vm, a, ctx)
		local fight = fight_of(ctx)
		if not fight then return end
		local addr = BossFight.set_sheet(fight, vm, a[2])
		local o = boss_of(ctx, rec_handle(vm, a[1]))
		if o then o.sheet_addr = addr end
	end },
	{ 10, 52, "EXE", function(vm, a, ctx) -- btlobj_is_reflect_motion(obj): motion 140..150 playing
		local o = boss_of(ctx, rec_handle(vm, a[1]))  -- (EXE: obj+0x180 - 0x8C < 11; +0x180 = the slot)
		local s = o and o.motion and o.motion.slot or -1
		return { b(s >= 0x8C and s - 0x8C < 11) }
	end },
	{ 2, 5, "EXE", function(vm, a, ctx) -- enemy_is_no_control(obj): obj+0x18C bit 9 (the motion's
		local o = boss_of(ctx, rec_handle(vm, a[1])) -- no-control bit, the same one obj_motion_is_no_control reads)
		return { b(o and o.motion and o.motion.no_control) }
	end },
	{ 2, 6, "EXE", function(vm, a, ctx) -- enemy_is_damage_motion(obj): a hurt motion plays (EXE, as obj_is_damage_motion)
		local o = boss_of(ctx, rec_handle(vm, a[1]))
		return { b(o and BossObj.hurt_now(o)) }
	end },
	-- enemy_set_karma_limit(obj, f): obj+0xD4C. Roxas asks 85.0 (Data) / 100.0 (Story): DATA B_EX390.bdx (his AI
	-- script, from the player's build)
	{ 2, 76, "EXE", function(vm, a, ctx)
		local fight = fight_of(ctx)
		if fight then fight.karma_limit = b2f(a[2]) end
	end },
	{ 1, 228, "EXE", function(vm, a) -- sheet_hp(sheet, i) -> the HP now of row i; no sheet (a fighter's: ours): 0
		return { a[1] ~= 0 and peek(vm, a[1] + 12 * a[2]) or 0 }
	end },
	{ 1, 230, "EXE", function(vm, a) -- sheet_hp_rate(sheet, i) -> float cur / max of row i (12 bytes)
		local r = a[1] + 12 * a[2]
		return { f2b(peek(vm, r) / peek(vm, r + 4)) }
	end },
	-- sheet_set_element_rate(sheet, i, pct): byte +0x1A8 + i = ceil(enmp element i (16-bit at row +0x48 + 2i) x
	-- pct / 100) (EXE)
	{ 1, 311, "EXE", function(vm, a, ctx)
		local fight = fight_of(ctx)
		local e = fight and fight.sheet_row and fight.tables.enmp and fight.tables.enmp[fight.sheet_row]
		local base = e and e.elem and e.elem[a[2] + 1] or 0
		BossFight.poke8(vm, a[1] + 0x1A8 + a[2], math.floor((base * a[3] + 99) / 100))
	end },
	-- damage_is_reaction(dmg): the hit's reaction kind (byte +0x26) grouped (EXE: 1, 12 -> 1;
	-- 3, 6, 8, 10, 13, 16, 18 -> 3; 4, 7, 9, 11, 15, 17 -> 4; others kept) > 1
	{ 2, 8, "EXE", function(vm, a)
		local w = peek(vm, a[1] + 0x24)
		local k = band(bit.rshift(w, 16), 0xFF)
		local g = M.REACT[k] or k
		return { b(g > 1) }
	end },
	-- damage_attack_param_id(dmg) -> the number of the attack it was: the u16 at +2 of the row the record's word +0x20 points to
	{ 2, 45, "EXE", function(vm, a)
		local row = a[1] ~= 0 and peek(vm, a[1] + 0x20) or 0
		return { row ~= 0 and band(bit.rshift(peek(vm, row), 16), 0xFFFF) or 0 }
	end },

	------------------------------------------------------------------ attack
	-- attack_new(obj, atkp id, group, sub) -> an attack owned by the object (EXE): group -1 =
	-- a new hit group (core/bossrun.lua, M4: a hit makes him safe from other groups for a while)
	{ 2, 10, "EXE", function(vm, a, ctx, th)
		return { new_attack(vm, ctx, rec_handle(vm, a[1]), a[2], a[3], a[4], th) }
	end },
	{ 2, 11, "EXE", function(vm, a, ctx) -- attack_set_radius(atk, r, r2): r2 <= 0 -> r (EXE)
		local r = atk_rec(ctx, a[1])
		if not r then return end
		local r1, r2 = b2f(a[2]), b2f(a[3])
		local s = r.shape
		s.r, s.r2 = r1, (r2 > 0) and r2 or r1
		s.set_r, s.set_r2 = s.r, s.r2
	end },
	-- attack_set_pos(atk, v): the second time on, the last position is kept as the sweep start and flag 4 is set
	-- when it moved more than 2 x frametime; position flag on, line flag off (EXE)
	{ 2, 12, "EXE", function(vm, a, ctx)
		local x, y, z = clean(vm, a[2])
		local r = atk_rec(ctx, a[1])
		if not r then return end
		local s = r.shape
		if band(r.flags, 1) == 0 then s.from = { x, y, z }
		else
			s.from = s.pos
			local d = math.sqrt((x - s.pos[1]) ^ 2 + (y - s.pos[2]) ^ 2 + (z - s.pos[3]) ^ 2)
			if d <= 2 * ft(ctx) then r.flags = band(r.flags, bnot(4)) else r.flags = bor(r.flags, 4) end
		end
		s.pos, s.line = { x, y, z }, false
		r.flags = bor(band(r.flags, bnot(0x20)), 1)
	end },
	{ 2, 19, "EXE", function(vm, a, ctx) -- attack_set_line(atk, a, b): a line from a to b (EXE)
		local bx, by, bz = clean(vm, a[3])
		local x, y, z = clean(vm, a[2])
		local r = atk_rec(ctx, a[1])
		if not r then return end
		r.shape.pos, r.shape.from, r.shape.line = { x, y, z }, { bx, by, bz }, true
		r.flags = bor(r.flags, 0x20)
	end },
	-- attack_set_time(atk, frames, r, r2): KH2 keeps them (+0xD0, +0xD4, +0xD8; r <= 0 -> the set radii) (EXE):
	-- the pair of radii it starts from; it grows to the set pair and is freed after the frames (EXE, core/bossrun.lua)
	{ 2, 62, "EXE", function(vm, a, ctx)
		local r = atk_rec(ctx, a[1])
		if not r then return end
		local r1, r2 = b2f(a[3]), b2f(a[4])
		r.shape.time = { frames = b2f(a[2]), t = 0, r_from = r1 > 0 and r1 or r.shape.set_r, r_to = r2 > 0 and r2 or r.shape.set_r2 }
	end },
	{ 2, 13, "EXE", function(vm, a, ctx) -- attack_free(atk): flag 0x800, the engine drops it (EXE)
		local r = atk_rec(ctx, a[1])
		if r then r.flags = bor(r.flags, 0x800) end
	end },
	{ 2, 14, "EXE", function(vm, a, ctx) -- attack_is_hit(atk): flags 2 | 0x18 | 0x200 (EXE)
		local r = atk_rec(ctx, a[1])
		return { b(r and band(r.flags, 0x21A) ~= 0) }
	end },
	{ 2, 29, "EXE", function(vm, a, ctx) -- attack_is_hit_bg(atk): flags & 0x18
		local r = atk_rec(ctx, a[1])
		return { b(r and band(r.flags, 0x18) ~= 0) }
	end },
	{ 2, 39, "EXE", function(vm, a, ctx) -- attack_is_reflect(atk): flag 0x200
		local r = atk_rec(ctx, a[1])
		return { b(r and band(r.flags, 0x200) ~= 0) }
	end },
	{ 2, 44, "EXE", function(vm, a, ctx) -- attack_reflecter(atk) -> the handle that reflected it (+0x90)
		local r = atk_rec(ctx, a[1])
		return { r and r.reflecter or 0 }
	end },
	-- attack_get_reflect_vector(atk) -> unit(toward the owner's target point + toward the reflecter's own target)
	-- (EXE; static EXE, w 1)
	{ 2, 43, "EXE", function(vm, a, ctx)
		local r = atk_rec(ctx, a[1])
		if not r then setv(vm, slot("reflect"), 0, 0, 0, 1); return { slot("reflect") } end
		return { attack_rv(vm, ctx, r) }
	end },
	{ 2, 25, "EXE", function(vm, a, ctx) -- attack_get_param_id(atk) -> the atkp id (+0x18)
		local r = atk_rec(ctx, a[1])
		return { r and r.atkp_row or 0 }
	end },
	{ 2, 22, "EXE", function(vm, a, ctx) -- attack_set_obj_pax(atk, obj): whose effect base (+0x28 =
		local r = atk_rec(ctx, a[1])                     -- obj+0x80) its hit effects use
		if r then r.pax = rec_handle(vm, a[2]) end
	end },
	-- attack_set_hit_callback(atk, entry, arg): on a hit the script's code at entry runs with arg (+0x98 the running
	-- script, +0x9C entry, +0xA0 arg) (the call's arguments when it runs: not read, GUESS (atk, arg))
	{ 2, 38, "EXE", function(vm, a, ctx, th)
		local r = atk_rec(ctx, a[1])
		if r then r.callback = { entry = a[2], arg = a[3] } end
	end },
	-- attack_strike(atk, obj, x, y): a hit on that object at once, no shape (EXE makes the hit, the object's
	-- own receive runs); here a strike event: fight.strikes {atk, fighter id or handle, x, y}. On a fighter: BossRun.hits; on the boss: BossRun.boss_strikes
	{ 2, 17, "EXE", function(vm, a, ctx)
		local fight = fight_of(ctx)
		local r = atk_rec(ctx, a[1])
		local h = rec_handle(vm, a[2])
		if not fight or not r or h == 0 then return end
		local id = BossFight.id_of(fight, h)
		if id and not BossFight.alive(fight, id) then return end -- rule 5: never an out fighter
		fight.strikes[#fight.strikes + 1] = { atk = r, who = id, handle = h, a = a[3], b = a[4] }
	end },

	-- attack_is_strike(atk, obj): could that strike hit it (EXE): the attack has not marked it, it can be hit, it is on the other side and neither
	-- the attack's owner nor its effect base; not whether it is safe from this attack's hit group just now (EXE reads the mark alone). Counts
	-- nothing. ctx.can_strike = core/bossrun.lua, for a fighter; anybody else: ours, only a fighter's attack may
	{ 2, 18, "EXE", function(vm, a, ctx)
		local fight = fight_of(ctx)
		local r, h = atk_rec(ctx, a[1]), rec_handle(vm, a[2])
		if not r or h == 0 or h == r.owner or h == r.pax then return { 0 } end
		local id = BossFight.id_of(fight, h)
		if id then return { b(not r.owner_fighter and ctx.can_strike ~= nil and ctx.can_strike(r, id)) } end
		return { b(r.owner_fighter and boss_of(ctx, h)) }
	end },

	------------------------------------------------------------------ teamwork / strike / limit
	-- teamwork_alloc(id, n) -> a zeroed n + 1 byte block per id; asked again: the same block, its first byte set to 1
	-- (EXE; KH2: one list for the game, ours: per fight)
	{ 2, 21, "EXE", function(vm, a, ctx)
		local fight = fight_of(ctx) or {}
		fight.teamwork = fight.teamwork or {}
		local addr = fight.teamwork[a[1]]
		if addr then BossFight.poke8(vm, addr, 1); return { addr } end
		vm = fight.tw_vm or vm -- (one memory for the fight's VMs: core/bossally.lua)
		local alloc = BdxMath.alloc(vm, a[2] + 1)
		if fight.tw_blocks then fight.tw_blocks[#fight.tw_blocks + 1] = { alloc, alloc + a[2] + 3 } end
		for i = 0, a[2], 4 do poke(vm, alloc + i, 0) end
		fight.teamwork[a[1]] = alloc
		return { alloc }
	end },
	{ 6, 68, "EXE", function(vm, a) -- strike_raid_calc_xyzrot(v, u) -> three angles (see above)
		return { strike_raid(vm, a[1], a[2]) }
	end },
	-- limit_effect_start(h, group, id) -> an effect on that object's effect manager (+0x18), looping, 30000 (EXE)
	-- (EXE); an event for the clients, as the obj_effect_* calls
	{ 2, 57, "EXE", function(vm, a, ctx)
		local o = boss_of(ctx, a[1]) or (ctx and ctx.boss)
		if not o then return { 0 } end
		-- his own effect file: GUESS (D-BOSS-9: whose the manager at h+0x18 is was not traced)
		return { BossFx.start(o, a[2], "limit", nil, nil, nil, { a[3] }) }
	end },
}

M.REACT = BossObj.REACT_GROUP -- EXE (core/bossobj.lua)

-- the damage record for the script's damage trigger: the hit's own reaction kind at byte +0x27 and the kind after the
-- object's reaction patterns at +0x26 (plan 4 Task 1: EXE run by the hit handler EXE before the
-- trigger; BossObj.patn_rewrite with the boss object o; no o = as hit). The glue fills the kind from the hitting attack's
-- atkp row; the other fields 0 (not read). addr = which record (default M.DMG): BossRun gives each live trigger its own
-- (KH2 hands the hit's own record, EXE), so a trigger that waits never reads the next hit's.
-- immune = the victim's two element bytes multiply to 0 (EXE): +0x18 bit 2 (4) and +0x26 = 0, and the
-- patterns leave it alone (EXE tests the bit first); +0x27 stays the hit's own.
-- atkp = the attack row's number (nil: 0, a hit without one): +0x20 points to a row that holds only that, a u16 at +2 (2,45)
--   M.damage_rec(vm, kind, addr, o[, immune[, atkp]]) -> addr, kind after the patterns
function M.damage_rec(vm, kind, addr, o, immune, atkp)
	addr = addr or M.DMG
	kind = kind or 0
	for i = 0, 0x3C, 4 do poke(vm, addr + i, 0) end
	local final = immune and 0 or o and BossObj.patn_rewrite(o, kind) or kind
	if immune then poke(vm, addr + 0x18, 4) end
	BossFight.poke8(vm, addr + 0x27, kind)
	BossFight.poke8(vm, addr + 0x26, final)
	poke(vm, addr + M.DMG_ROW, bit.lshift(atkp or 0, 16))
	poke(vm, addr + 0x20, addr + M.DMG_ROW)
	return addr, final
end

M.DEFS = DEFS
M.strike_raid = strike_raid

-- the group = the word after trap_ in the call's name (target, attack, btlobj, enemy, sheet, damage, teamwork,
-- strike, limit)
local function group_of(set, id)
	local d = BdxVM.CALLS[set] and BdxVM.CALLS[set][id]
	return d and d.name:match("^%a+_(%a+)_") or "battle"
end
function M.install(BdxCall)
	for _, d in ipairs(DEFS) do BdxCall.register(group_of(d[1], d[2]), d[1], d[2], d[4], d[3]) end
end

if not include then M.install(require("kh2sora.core.bdxcall")) end

return M
