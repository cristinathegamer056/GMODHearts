-- KH2's spell objects after the shot (magic task 6): Fire, Blizzard, Thunder, Cure of base Sora. Pure: no entities, no time, no random
-- numbers, so the server and every client step the same object. Under GMod: local Spells = include("kh2sora/core/spells.lua").
-- KH cm, GFR, y up, yaw as core/loco.lua (0 = +z, +pi/2 = +x). Sizes and times: gen/magic.lua magi rows (Magic.row).
--   Spells.spawn(kind, lv, fin, at) -> o | nil   at = { pos, yaw, air } ; air: Fire he was in the air (trap_obj_is_jump); pos: Fire Sora, Blizzard the shot's start, Thunder the
--       point of Spells.thunder_point (air = its second result). o = { kind, lv, fin, index, gfr, done, why, ... }
--   Spells.step(o, gfr, ctx) -> vols   gfr whole GFR; ctx = { owner_pos (nil = the caster is gone: Fire ends), wall(a, b) -> bool }.
--       One entry per volume and GFR: { shape = "ellip", c, r, h (half height), atkp, tier, g = the object's GFR, key }
--       tier = the magi index = the atkp rows' SubId high byte: Rehit.row(atkp[v.atkp], n, v.tier); key = the attack inside the
--       object (one hit mark per key and target). o.done with o.why = done | hit | wall | owner.
--   Spells.hits(vols, targets) -> { { vol, target[, ball] } }   (a target with balls = { { pos, r[, tall = half height] } .. }, a boss: those instead; ball = which)   targets = { pos (centre), r, h (half height), ... }: upright cylinders
--   Spells.hit_taken(o)                 a hit landed: ends a shot that does not pierce (none in stage 1)
--   Spells.reflected(o)                 a Type 3 attack met it (the Aerial Recovery bubble; stage 2: the Reflect spell;
--       never a Guard, EXE): ends the Blizzard shard (DATA BLIZZARD_n.mag), nothing else and nothing flies back
--   Spells.take(o, id, st, v, now, is_player) -> row, n | nil     the volume v of o touches the target `id` (any key): the atkp row of this
--       hit, or nil = no hit now. Counts the hit. st = the target's own table (kept with it, {} at first), now = GFR of game time;
--       o.group = this object's own name among all casters' (set by the glue).
--       EXE (guesses-ghidra 1.5): o's own timers (o.books), the count n starts again after another
--       spell's hit on him, and a hit PLAYER is immune to every other spell for 30 GFR
--   Spells.ring_put(ring, o) -> slot    ring = { serial, [1..RING] }: the next slot, the oldest one is used again; o.serial + 1 each
--   Spells.pack(o, t) -> str ; Spells.unpack(str) -> { serial, kind, lv, fin, air, pos, yaw, t, stop, count, burst } | nil     one slot on the wire (one
--       string, so a client never sees half of it; Reflect has two more words: count, burst tier or -1): t = the server time of GFR 0, stop = the GFR it ended early at, nil = it did not
--   Spells.thunder_point(pos, yaw, target | nil, lv, ground) -> point, air     ground(p, up) -> y | nil: the floor under p, traced
--       from `up` cm above it. pos = Sora, target = the target's point
--   Spells.blizzard_point(pos, yaw, motion, wall) -> the shard's start: the Keyblade's tip at the cast frame (Params.blizzardFrom).
--       motion = the cast motion "m059" | "m060" | "m061" (nil = the ground one); wall as in ctx: with a wall between him and the tip it
--       starts in his own axis (ours: GMod's walls can be thinner than the Keyblade is long)
--   Spells.heal(lv, mag, form, friend) -> KH2 HP      Cure: Power x Magic / 100 rounded up (EXE Type 6). friend = KH2's own amount for
--       another one of the party
--   Spells.cured(hp, max, add | nil) -> his health after it (GMod HP; add nil = full), never less than before
--   Spells.cure_reaches(row, from, to) -> bool      is he near enough: level distance only (row = o.row: 280 / 600 / 1200 cm)
--   Spells.flammable(mat) -> bool       GMod surface props that Fire ignites (ours; project decision 5)
--
--   Drive Forms (formmagic): at.form = 2 Wisdom, 4 Master, 5 Final (nil / 0 = base Sora: nothing of this). at.shot = which of the motion's
--       shots (Final's Blizzard finisher sends five), at.pos2 = the left Keyblade's end, at.points = Spells.thunder_points. Then o.form, and
--       several shards / bolts in one object: o.parts = { { pos, dx, dy, dz, yaw, delay, done, why, stop } }, each an attack of its own (own
--       timers, own immunity group: v.part). o.dirty = a part ended early since the glue last cleared it (the ring string is written again).
--       ctx.target = where the target of the cast is now (nil = none): Wisdom's shards home on it.
--   Spells.thunder_points(pos, yaw, target | nil, lv, fin, form, ground, rnd) -> { { pos, air, delay }, .. }     rnd() -> 0..1
--   Spells.blizzard_tips(pos, yaw, motion, gfr, form, wall) -> start, start of the left Keyblade's | nil
--   Spells.part_over(o, v) -> bool      the part this volume belongs to ended (by an earlier hit of the same step)
--   Spells.part_pos(o, i, frac) -> pos | nil     a shard between two GFR (drawing)
--   Spells.bound(o) -> bool             Fire's ring and Reflect hang on the Sora who cast them: a Revert makes a new one, they end
--   The string: after the old words "f<form>", "n<shot>", "t<target id>", "q<x,y,z>" (pos2), "p<x,y,z,air,delay>" per bolt, "s<part,gfr>" per early end
-- Rules (DATA magic/<SPELL>_n.mag scripts, read 2026-12-14 / 15; EXE where named):
--   Shape: a spell's attack is an ELLIPSOID, radius r and half height h; h 0 = a sphere (EXE: collision
--     shape 0, or 3 when r = h). Not a cylinder. The overlap with a target here: its upright cylinder (GMod's hull; ours).
--   Fire: one attack (atkp 502) on the ring at Sora, +0 / +4, for +8 GFR (44 there = 42: Params.fireTime). Waves = the target's own hit count (Rehit tier rows).
--     Its centre = the ring element's: Params.fireUp over his root, fireUpAir when he was in the air at the shot (DATA script, EXE).
--   Blizzard: a sphere +24 from the shot's start along Sora's facing, +20 cm a GFR; +16 GFR in all (the script flies +16 - 12, then
--     fades for 12, still moving and hitting). Turn +12 = 0 for base Sora: no homing. A wall ends it. It does NOT end on a hit:
--     the script ends it only with a flag that just Wisdom's finisher and Master set, so it goes through everyone on the line.
--   Thunder: the point = the target's, else 300 cm ahead and 80 up; on the floor below it when that is nearer than +32 (atkp 250),
--     else there in the air (atkp 251). +48 GFR with no attack; then for +52 GFR the burst (sphere +36) and the column (atkp 249,
--     radius +44, half height +40, its foot on the point) together. One attack (trap_attack_dup keeps the serial, EXE
--     EXE): a target takes one of the two, the burst first.
--   Cure: no volume. The script goes through the 3 of the party (no summon): who is under +56 from the caster's bone 0x4001, the height set to 0,
--     is healed at the shot: the target himself by atkp 708 with element 3, another one by 709 with element 4. No wall is asked.
--   The forms (the same scripts): Fire, Final: the attack is copied (trap_attack_dup: one serial) onto a second ring at Params.fireUpOuter, 30 cm smaller
--     each way; his finisher's first one is 450 cm wide. Blizzard, Wisdom's finisher: 5 shards at 0 / +-35 / +-70 deg that home with turn x 0.5 / 1 / 2;
--     Master: 7, level, 0.96 up, 0.96 down, +-45 deg 0.4 up and 0.4 down (not normalised: the slanted ones are faster); these end at a hit. Final: the
--     right and the left Keyblade's, his finisher right, left, right, left, both. Thunder: thunder_points. Magnet: a second attack (976,
--     radius half the height) from the sphere's start to the pull's end.
--   Magnet (magic 2 task 2; DATA MAGNET_n.mag script, guesses2-ghidra 2): at = the centre (Spells.magnet_point). One attack (658, one hit per
--     target) with its full radius from the shot on (only the sphere's EFFECT grows) for lead 16 + grow + hold GFR: o.pull is true
--     and every volume is one GFR of pull (core/magnet.lua); then shrink GFR with no attack.
--   Reflect (magic 2 task 3; DATA REFLECT_n.mag script, guesses2-ghidra 1): o.barrier for Params.reflectLife GFR round Sora, no volume; o.count =
--     blocked hits (Spells.reflect_take). Then o.burst = tier 0..3 of the count: 0 = over, else 574 / 576 / 578 for m[22] GFR and
--     667 / 668 / 669, wider and higher by reflectBurstAdd, for m[23] GFR, each at the place Sora has when it starts. The finisher uses the
--     level's normal rows (the script rounds the index down). The two attacks are two attacks: own timers, own immunity group.
--   Spells.reflect_take(o, dmg, tick) -> "block" | "void" | "pass"   dmg = { type (DMG bits), has_source, src_id }: while the barrier is up
--       nothing hurts Sora; "block" = counted, from any side, once per source and tick (GUESS: a shotgun's pellets); "void" = not
--       blockable (blast, fire, fall ..): no damage, not counted; "pass" = no barrier
--   Spells.reflect_recast(old, new)     a second Reflect while one is up: the new one keeps the count, the old one ends with no burst
--   Spells.reflect_tier(count) -> 0..3
--   Spells.magnet_point(pos, yaw, air, target | nil, lv, ground) -> centre     the floor under the target (else under the Keyblade's
--       raised tip: the release element's point, Params.magnetFrom), at most the height
--       below it, + the height; no such floor: the point itself
local Magic, Params, Damage, Rehit, Guard
if include then
	Magic = include("kh2sora/core/magic.lua")
	Params = include("kh2sora/core/params.lua")
	Damage = include("kh2sora/core/damage.lua")
	Rehit = include("kh2sora/core/rehit.lua")
	Guard = include("kh2sora/core/guard.lua")
	assert(Magic and Params and Damage and Rehit and Guard, "kh2sora: spells.lua deps failed to load")
else
	Magic = require("kh2sora.core.magic")
	Params = require("kh2sora.core.params")
	Damage = require("kh2sora.core.damage")
	Rehit = require("kh2sora.core.rehit")
	Guard = require("kh2sora.core.guard")
end

local Spells = {}
-- The Magic instance with the data this file reads: under GMod each include() is a new table, so the glue calls
-- Spells.Magic.set_data (sv_magic.lua)
Spells.Magic = Magic
Spells.RING = 4 -- ours: spells of one Sora a client can draw at once (Thunder, the longest wait, is over before a 5th cast)

local sin, cos, max, abs = math.sin, math.cos, math.max, math.abs
local FIRE, BLIZZARD, COLUMN, THUNDER, THUNDER_AIR, CURE = 502, 248, 249, 250, 251, 708 -- DATA the scripts' atkp ids
local MAGNET2 = 976 -- the forms only
local MAGNET, BURST, BURST_END = 658, { 574, 576, 578 }, { 667, 668, 669 } -- DATA the scripts' atkp ids

-- GUESS: the GMod surface prop names that burn
local FLAMMABLE = { wood = true, wood_crate = true, wood_plank = true, wood_furniture = true, wood_panel = true, wood_box = true,
	wood_solid = true, paper = true, cardboard = true }

local function add(p, x, y, z)
	return { x = p.x + x, y = p.y + y, z = p.z + z }
end

-- { left, up, ahead } of his root -> the point; his left = (-cos, sin), as Blade.world_point
local function from_root(pos, yaw, l)
	local s, c = sin(yaw), cos(yaw)
	return add(pos, -c * l[1] + s * l[3], l[2], s * l[1] + c * l[3])
end

local WISDOM, MASTER, FINAL = 2, 4, 5
local RAD = math.pi / 180
-- the shards of one shot: { a = deg beside his facing, y = up per cm ahead, turn = x the row's homing, left = the left Keyblade's }
local W5 = { { a = 0, turn = 0.5 }, { a = 35, turn = 1 }, { a = -35, turn = 1 }, { a = 70, turn = 2 }, { a = -70, turn = 2 } }
local M7 = { { a = 0 }, { a = 0, y = 0.96 }, { a = 0, y = -0.96 }, { a = 45, y = -0.4 }, { a = -45, y = -0.4 }, { a = 45, y = 0.4 }, { a = -45, y = 0.4 } }
local RIGHT, LEFT, BOTH = { { a = 0 } }, { { a = 0, left = true } }, { { a = 0 }, { a = 0, left = true } }
local function shards(form, fin, shot)
	if form == WISDOM then return fin and W5 or RIGHT, not fin end
	if form == MASTER then return M7, false end
	if not fin or shot == 5 then return BOTH, true end
	return shot % 2 == 0 and LEFT or RIGHT, true
end
local function parts_of(o, at)
	local out = {}
	if o.kind == "blizzard" then
		local list, pierce = shards(o.form, o.fin, o.shot)
		for i, s in ipairs(list) do
			local yaw = o.yaw + s.a * RAD
			out[i] = { pos = add(s.left and at.pos2 or at.pos, 0, 0, 0), dx = sin(yaw), dy = s.y or 0, dz = cos(yaw), yaw = yaw, turn = (s.turn or 0) * o.row[4],
				left = s.left, delay = 0, pierce = pierce }
		end
	else
		for i, p in ipairs(at.points) do out[i] = { pos = add(p.pos, 0, 0, 0), air = p.air, delay = p.delay, pierce = true } end
	end
	return out
end

function Spells.spawn(kind, lv, fin, at)
	local form = at.form or 0
	local row = Magic.row(kind, lv, fin, form)
	if not row then return nil end
	local o = { kind = kind, lv = lv, fin = fin and true or false, index = Magic.index(lv, fin, form), gfr = 0, done = false, why = nil,
		row = row, pos = add(at.pos, 0, 0, 0), start = add(at.pos, 0, 0, 0), yaw = at.yaw or 0, air = at.air and true or false }
	if form ~= 0 then
		o.form, o.shot, o.pos2, o.points, o.target = form, at.shot or 1, at.pos2, at.points, at.target
		if kind == "blizzard" or kind == "thunder" and at.points then o.parts = parts_of(o, at) end
	end
	if kind == "blizzard" then
		o.dx, o.dz = sin(o.yaw), cos(o.yaw)
		o.pierce = true
	elseif kind == "magnet" then
		o.pull = true
	elseif kind == "reflect" then
		o.barrier, o.count = true, 0
		o.up = Params[o.form and "reflectUpForm" or "reflectUp"].value[lv]
		o.index = Magic.index(lv, false, form)
	elseif kind == "fire" then
		local up = Params[o.air and "fireUpAir" or "fireUp"].value
		o.up = up[lv] or up[#up]
	end
	return o
end

local function finish(o, why)
	o.done, o.why = true, why
end

local function vol(o, c, r, h, atkp, key)
	return { shape = "ellip", c = c, r = r, h = h > 0 and h or r, atkp = atkp, tier = o.index, g = o.gfr, key = key or 1 }
end

local function fire_time(m) local f = Params.fireTime.value return m[3] == f[1] and f[2] or m[3] end

-- one GFR of each spell: adds the volumes of o.gfr to out; row[1] = the record's +0
local STEP = {}
function STEP.fire(o, ctx, out)
	local m = o.row
	if o.gfr >= fire_time(m) then return finish(o, "done") end
	if not ctx.owner_pos then return finish(o, "owner") end
	o.pos = add(ctx.owner_pos, 0, 0, 0)
	local r = o.form == FINAL and o.fin and 450 or m[1]
	out[#out + 1] = vol(o, add(o.pos, 0, o.up, 0), r, m[2], FIRE)
	if o.form == FINAL then out[#out + 1] = vol(o, add(o.pos, 0, Params.fireUpOuter.value[o.lv], 0), m[1] - 30, m[2] - 30, FIRE) end
end
function STEP.blizzard(o, ctx, out)
	local m = o.row
	if o.gfr >= m[5] then return finish(o, "done") end
	if o.gfr > 0 then
		local to = add(o.pos, o.dx * m[6], 0, o.dz * m[6])
		if ctx.wall and ctx.wall(o.pos, to) then return finish(o, "wall") end
		o.pos = to
	end
	out[#out + 1] = vol(o, o.pos, m[7], 0, BLIZZARD)
end
function STEP.thunder(o, _, out)
	local m = o.row
	if o.gfr < m[13] then return end
	if o.gfr >= m[13] + m[14] then return finish(o, "done") end
	out[#out + 1] = vol(o, o.pos, m[10], 0, o.air and THUNDER_AIR or THUNDER)
	out[#out + 1] = vol(o, add(o.pos, 0, m[11], 0), m[12], m[11], COLUMN)
end
function STEP.cure(o)
	finish(o, "done")
end
local function magnet_pull(m) return Params.magnetLead.value + m[17] + m[18] end
function STEP.magnet(o, _, out)
	local n = magnet_pull(o.row)
	if o.gfr >= n then
		o.pull = false
		return
	end
	out[#out + 1] = vol(o, o.pos, o.row[20], 0, MAGNET)
	if o.form and o.gfr >= Params.magnetLead.value then
		local v = vol(o, o.pos, o.row[16] * 0.5, 0, MAGNET2, 2)
		v.part = 2
		out[#out + 1] = v
	end
end
function STEP.reflect(o, ctx, out)
	local m, life = o.row, Params.reflectLife.value
	if not ctx.owner_pos then
		o.barrier = false
		return finish(o, "owner")
	end
	local g = o.gfr - life
	if g <= 0 or g == m[22] then o.pos = add(ctx.owner_pos, 0, o.up, 0) end
	if g < 0 then return end
	if o.barrier then o.barrier, o.burst = false, Spells.reflect_tier(o.count) end
	local b = o.burst
	if b == 0 or g >= m[22] + m[23] then return finish(o, "done") end
	local r, h = m[21 + 3 * b], m[22 + 3 * b]
	if g < m[22] then
		out[#out + 1] = vol(o, o.pos, r, h, BURST[b])
	else
		local a = Params.reflectBurstAdd.value
		local v = vol(o, o.pos, r + a, h + a, BURST_END[b], 2)
		v.part = 2
		out[#out + 1] = v
	end
end
-- the GFR an object lives at the longest
local LIFE = {
	fire = function(_, m) return fire_time(m) end,
	blizzard = function(_, m) return m[5] end,
	thunder = function(_, m) return m[13] + m[14] end,
	magnet = function(_, m) return magnet_pull(m) + m[19] end,
	reflect = function(o, m) return Params.reflectLife.value + (o.burst ~= 0 and m[22] + m[23] or 0) end,
}

-- trap_vector_homing: the way (dx, dy, dz) turned toward (x, y, z) by at most `most` rad; its length stays
local function home(p, x, y, z, most)
	local a, b = math.sqrt(p.dx * p.dx + p.dy * p.dy + p.dz * p.dz), math.sqrt(x * x + y * y + z * z)
	if a < 1e-6 or b < 1e-6 then return end
	local ux, uy, uz, vx, vy, vz = p.dx / a, p.dy / a, p.dz / a, x / b, y / b, z / b
	local c = math.max(-1, math.min(1, ux * vx + uy * vy + uz * vz))
	local ang = math.acos(c)
	if ang <= most then
		p.dx, p.dy, p.dz = vx * a, vy * a, vz * a
	else
		local s = sin(ang)
		if s < 1e-6 then vx, vy, vz, s, ang = uz, 0, -ux, 1, math.pi * 0.5 end -- straight behind: to one side
		local k, l = sin(ang - most) / s, sin(most) / s
		p.dx, p.dy, p.dz = (ux * k + vx * l) * a, (uy * k + vy * l) * a, (uz * k + vz * l) * a
	end
	p.yaw = math.atan2(p.dx, p.dz)
end
local function part_end(o, p, why)
	p.done, p.why = true, why
	if why ~= "done" then p.stop, o.dirty = o.gfr, true end
end
local function part_vol(o, i, c, r, h, atkp)
	local v = vol(o, c, r, h, atkp, i)
	v.part = i
	return v
end
local PART = {}
function PART.blizzard(o, p, i, g, ctx, out)
	local m = o.row
	if g >= m[5] then return part_end(o, p, "done") end
	if g > 0 then
		if p.turn > 0 and ctx.target then home(p, ctx.target.x - p.pos.x, ctx.target.y - p.pos.y, ctx.target.z - p.pos.z, p.turn) end
		local to = add(p.pos, p.dx * m[6], p.dy * m[6], p.dz * m[6])
		if ctx.wall and ctx.wall(p.pos, to) then return part_end(o, p, "wall") end
		p.pos = to
	end
	out[#out + 1] = part_vol(o, i, p.pos, m[7], 0, BLIZZARD)
end
function PART.thunder(o, p, i, g, _, out)
	local m = o.row
	if g < m[13] then return end
	if g >= m[13] + m[14] then return part_end(o, p, "done") end
	out[#out + 1] = part_vol(o, i, p.pos, m[10], 0, p.air and THUNDER_AIR or THUNDER)
	out[#out + 1] = part_vol(o, i, add(p.pos, 0, m[11], 0), m[12], m[11], COLUMN)
end
local function part_len(o) return o.kind == "blizzard" and o.row[5] or o.row[13] + o.row[14] end
local function parts_done(o)
	local why = "done"
	for _, p in ipairs(o.parts) do
		if not p.done then return end
		if p.why ~= "done" then why = p.why end
	end
	finish(o, why)
end
local function step_parts(o, gfr, ctx, out)
	for _ = 1, gfr do
		if o.done then break end
		for i, p in ipairs(o.parts) do
			local g = o.gfr - p.delay
			if not p.done and g >= 0 then
				PART[o.kind](o, p, i, g, ctx, out)
				if not p.done and g + 1 >= part_len(o) then part_end(o, p, "done") end
			end
		end
		o.gfr = o.gfr + 1
		parts_done(o)
	end
	return out
end

function Spells.step(o, gfr, ctx)
	local out = {}
	if o.parts then return step_parts(o, gfr, ctx or {}, out) end
	for _ = 1, gfr do
		if o.done then break end
		STEP[o.kind](o, ctx or {}, out)
		if not o.done then o.gfr = o.gfr + 1 end
	end
	-- the last GFR is over: done now, not a step later
	if not o.done then
		if o.gfr >= (LIFE[o.kind] and LIFE[o.kind](o, o.row) or 0) then finish(o, "done") end
	end
	return out
end

local function part_cut(o, v, why)
	local p = v and o.parts[v.part]
	if o.kind ~= "blizzard" or not p or (p.done and p.why ~= "done") or (why == "hit" and p.pierce) then return end
	part_end(o, p, why)
	p.stop = v.g
	o.done = false
	parts_done(o)
end
function Spells.part_over(o, v)
	local p = o.parts and o.parts[v.part]
	if p then return p.why == "hit" or p.why == "reflect" end
	return not o.parts and (o.why == "reflect" or o.why == "hit")
end
function Spells.part_pos(o, i, frac)
	local p = o.parts[i]
	if not p or p.done then return nil end
	local k = o.gfr > 0 and o.row[6] * (frac or 0) or 0
	return add(p.pos, p.dx * k, p.dy * k, p.dz * k)
end
function Spells.bound(o) return o.kind == "fire" or o.kind == "reflect" end

function Spells.hit_taken(o, v)
	if o.parts then return part_cut(o, v, "hit") end
	if o.kind == "blizzard" and not o.pierce and (not o.done or o.why == "done") then finish(o, "hit") end
end

function Spells.reflected(o, v)
	if o.parts then return part_cut(o, v, "reflect") end
	if o.kind == "blizzard" and (not o.done or o.why == "done") then finish(o, "reflect") end
end

function Spells.take(o, id, st, v, now, is_player)
	local group = v.part and tostring(o.group) .. ":" .. v.part or o.group -- (magic 2: Reflect's second attack)
	if st.till and now < st.till and st.group ~= group then return nil end
	o.books = o.books or {}
	local book = o.books[id]
	if not book then
		book = Rehit.new()
		o.books[id] = book
	end
	if not Rehit.can(book, v.key, v.g) then return nil end
	local n = st.group == group and st.n or 0
	local D = Magic.data()
	local row = Rehit.row(D and D.atkp[v.atkp], n, v.tier)
	if not row then return nil end
	Rehit.land(book, v.key, v.g, row.interval)
	st.group, st.n = group, n + 1
	st.till = is_player and now + Params.spellPlayerImmune.value or nil
	return row, n
end

function Spells.ring_put(ring, o)
	ring.serial = (ring.serial or 0) + 1
	o.serial = ring.serial
	local slot = (o.serial - 1) % Spells.RING + 1
	ring[slot] = o
	return slot
end

function Spells.pack(o, t)
	local s = string.format("%d %s %d %d %d %.2f %.2f %.2f %.4f %.3f %d", o.serial, o.kind, o.lv, o.fin and 1 or 0, o.air and 1 or 0,
		o.start.x, o.start.y, o.start.z, o.yaw, t, (o.done and o.why ~= "done") and o.gfr or -1)
	if o.kind == "reflect" then s = string.format("%s %d %d", s, o.count, o.burst or -1) end
	if not o.form then return s end
	local w = { s, "f" .. o.form }
	if o.shot > 1 then w[#w + 1] = "n" .. o.shot end
	if o.target then w[#w + 1] = "t" .. o.target end
	if o.pos2 then w[#w + 1] = string.format("q%.1f,%.1f,%.1f", o.pos2.x, o.pos2.y, o.pos2.z) end
	for _, p in ipairs(o.points or {}) do w[#w + 1] = string.format("p%.0f,%.0f,%.0f,%d,%d", p.pos.x, p.pos.y, p.pos.z, p.air and 1 or 0, p.delay) end
	for i, p in ipairs(o.parts or {}) do
		if p.stop then w[#w + 1] = string.format("s%d,%d", i, p.stop) end
	end
	return table.concat(w, " ")
end

local function nums(s)
	local t = {}
	for x in string.gmatch(s, "[^,]+") do t[#t + 1] = tonumber(x) end
	return t
end
-- the words of a form's spell, from word `from` on, into r | nil: not one
local function unpack_form(r, w, from)
	for i = from, #w do
		local k, n = string.sub(w[i], 1, 1), nums(string.sub(w[i], 2))
		if k == "f" and #n == 1 then r.form = n[1]
		elseif k == "n" and #n == 1 then r.shot = n[1]
		elseif k == "t" and #n == 1 then r.target = n[1]
		elseif k == "q" and #n == 3 then r.pos2 = { x = n[1], y = n[2], z = n[3] }
		elseif k == "p" and #n == 5 then
			r.points = r.points or {}
			r.points[#r.points + 1] = { pos = { x = n[1], y = n[2], z = n[3] }, air = n[4] == 1, delay = n[5] }
		elseif k == "s" and #n == 2 then
			r.stops = r.stops or {}
			r.stops[n[1]] = n[2]
		else
			return nil
		end
	end
	return r.form and r or nil
end

function Spells.unpack(str)
	local w = {}
	for x in string.gmatch(str or "", "%S+") do w[#w + 1] = x end
	local len = w[2] == "reflect" and 13 or 11
	if #w < len then return nil end
	local n = {}
	for i = 1, len do
		local x = w[i]
		n[i] = tonumber(x)
		if i ~= 2 and not n[i] then return nil end
	end
	local r = { serial = n[1], kind = w[2], lv = n[3], fin = n[4] == 1, air = n[5] == 1, pos = { x = n[6], y = n[7], z = n[8] }, yaw = n[9],
		t = n[10], stop = n[11] >= 0 and n[11] or nil,
		count = n[12], burst = n[13] and n[13] >= 0 and n[13] or nil }
	if #w == len then return r end
	return unpack_form(r, w, len + 1)
end

-- an upright ellipsoid against an upright cylinder: squash y so the ellipsoid is a sphere, nearest point of the cylinder
function Spells.hits(vols, targets)
	local out = {}
	for _, v in ipairs(vols) do
		for _, t in ipairs(targets) do
			if t.balls then -- a boss: the first of his balls it meets (EXE); radii and half heights added (EXE)
				for i, b in ipairs(t.balls) do
					local dx, dy, dz, w, h = b.pos.x - v.c.x, b.pos.y - v.c.y, b.pos.z - v.c.z, v.r + b.r, v.h + (b.tall or b.r)
					if (dx * dx + dz * dz) / (w * w) + dy * dy / (h * h) < 1 then
						out[#out + 1] = { vol = v, target = t, ball = i }
						break
					end
				end
			else
				local dx, dz = t.pos.x - v.c.x, t.pos.z - v.c.z
				local d = max(0, math.sqrt(dx * dx + dz * dz) - t.r)
				local y = max(0, abs(t.pos.y - v.c.y) - t.h) * v.r / v.h
				if d * d + y * y <= v.r * v.r then out[#out + 1] = { vol = v, target = t } end
			end
		end
	end
	return out
end

function Spells.thunder_point(pos, yaw, target, lv, ground)
	local ahead = Params.thunderAhead.value
	local p = target and add(target, 0, 0, 0) or add(pos, sin(yaw) * ahead, Params.thunderUp.value, cos(yaw) * ahead)
	local row = Magic.row("thunder", lv, false)
	local y = ground(p, target and Params.thunderProbeTarget.value or Params.thunderProbe.value)
	if y and row and p.y - y < row[9] then
		p.y = y
		return p, false
	end
	return p, true
end

-- Wisdom's finisher: the bolt, then three on a ring round the point; Master: from him to the point; Final: the bolt and some at random
-- places round it. Every bolt looks for its own floor. GUESS: the side of Master's 45 deg
local LINE, GAP_M, GAP, SIDE, FAR = { 0, 0.47, 0.78, 1 }, 16, 8, 45 * RAD, 800
function Spells.thunder_points(pos, yaw, target, lv, fin, form, ground, rnd)
	local row = Magic.row("thunder", lv, fin, form)
	local up, probe = Params.thunderUp.value, target and Params.thunderProbeTarget.value or Params.thunderProbe.value
	local out = {}
	local function bolt(p, from, delay)
		local y, q = ground(p, from), add(p, 0, 0, 0)
		local air = not (y and p.y - y < row[9])
		if not air then q.y = y end
		out[#out + 1] = { pos = q, air = air, delay = delay }
	end
	local a, d = yaw, Params.thunderAhead.value
	if form == MASTER then a, d = yaw + SIDE, FAR end
	local p = target or add(pos, sin(a) * d, up, cos(a) * d)
	if form == MASTER then
		for i, k in ipairs(LINE) do bolt(add(pos, (p.x - pos.x) * k, (p.y - pos.y) * k, (p.z - pos.z) * k), probe, (i - 1) * GAP_M) end
		return out
	end
	bolt(p, probe, 0)
	if form == WISDOM and fin then
		for i = 1, 3 do
			local b = yaw + i * math.pi * 2 / 3
			bolt(add(p, sin(b) * row[10] * 1.5, 0, cos(b) * row[10] * 1.5), Params.thunderProbe.value, i * GAP)
		end
	elseif form == FINAL then
		local r = row[10] * 2.5
		for i = 1, fin and 7 or 2 do
			local b, l = rnd() * math.pi * 2, r * (0.4 + 0.6 * rnd())
			bolt(add(p, sin(b) * l, r * 0.1 * (2 * rnd() - 1), cos(b) * l), Params.thunderProbe.value, i * GAP)
		end
	end
	return out
end

function Spells.magnet_point(pos, yaw, air, target, lv, ground, from)
	local p = target and add(target, 0, 0, 0) or from_root(pos, yaw, from or Params.magnetFrom.value[air and 2 or 1])
	local row = Magic.row("magnet", lv, false)
	if not row then return p end
	local h = row[16]
	local y = ground(p, h)
	if y and p.y - y <= h then p.y = y + h end
	return p
end

function Spells.reflect_tier(count)
	local t = Params.reflectTier.value
	return (count or 0) <= 0 and 0 or count >= t[2] and 3 or count >= t[1] and 2 or 1
end

function Spells.reflect_up(o) return not o.done and o.barrier == true and o.gfr < Params.reflectLife.value end -- is its barrier there?
function Spells.reflect_take(o, dmg, tick)
	if not Spells.reflect_up(o) then return "pass" end
	if not Guard.blockable(dmg.type, dmg.has_source) then return "void" end
	o.seen = o.seen or {}
	local id = dmg.src_id or 0
	if o.seen[id] ~= tick then
		o.seen[id] = tick
		o.count = o.count + 1
	end
	return "block"
end

function Spells.reflect_recast(old, new)
	if old.kind ~= "reflect" or old.done or not old.barrier then return end
	new.count, old.barrier = new.count + old.count, false
	finish(old, "recast")
end

function Spells.blizzard_point(pos, yaw, motion, wall)
	local l = Params.blizzardFrom.value[motion == "m060" and 2 or motion == "m061" and 3 or 1]
	local axis = add(pos, 0, l[2], 0)
	local p = from_root(pos, yaw, l)
	return wall and wall(axis, p) and axis or p
end

function Spells.blizzard_tips(pos, yaw, motion, gfr, form, wall)
	local r, l = Magic.tips(motion, form)
	local base = Params.blizzardFrom.value[1]
	local function at(t)
		local q = t and t[gfr] or base -- (a build without the pose: the ground one, GUESS)
		local axis, p = add(pos, 0, q[2], 0), from_root(pos, yaw, q)
		return wall and wall(axis, p) and axis or p
	end
	return at(r), form == FINAL and at(l) or nil
end

-- DATA atkp 709 (not in gen/magic.lua): half of 708's Power, 200 / 250 / 300 and Wisdom 400 / 500 / 600; Master and Final 3000 as 708's
local function friend_power(p) return p < 3000 and p / 2 or p end

function Spells.heal(lv, mag, form, friend)
	local D = Magic.data()
	local sub = Magic.index(lv, false, form) * 256
	for _, r in ipairs(D and D.atkp[CURE] or {}) do
		if r.sub == sub then return Damage.kh2(friend and friend_power(r.power) or r.power, mag, 0) end
	end
	return 0
end

function Spells.cured(hp, most, add)
	return max(hp, add and math.min(most, math.floor(hp + add + 0.5)) or most)
end

function Spells.cure_reaches(row, from, to)
	local x, z = to.x - from.x, to.z - from.z
	return x * x + z * z < row[15] * row[15]
end

function Spells.flammable(mat)
	return mat ~= nil and FLAMMABLE[string.lower(mat)] == true
end

return Spells
