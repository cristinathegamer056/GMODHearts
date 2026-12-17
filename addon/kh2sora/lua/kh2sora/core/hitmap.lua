-- GMod damage -> KH2 hit (Task 5). Pure: no GMod globals. GMod has no KH2 attack params (atkp: react, KnockbackStrength),
-- so the WHOLE mapping is GUESS (our notes; thresholds in core/params.lua hit* rows):
--   fall / drown / damage over time (burn, poison, nerve gas, radiation, acid, paralyze, dissolve)  -> nil (no hit:
--     each tick would stun-lock him; KH2 has no such hit)
--   generic damage with no real attacker (console, the world, a trigger_hurt: callers pass has_attacker false for those)
--                                                                                    -> nil
--   explosion (DMG_BLAST) or a damage force >= hitForceBlow                          -> react 4 (blow)
--   a light bullet (DMG_BULLET / DMG_BUCKSHOT, damage < hitBulletHeavy)              -> react 0x0C (push only, half
--     power; our rule A: auto-fire must not stun-lock him)
--   anything else                                                                    -> react 3 (flinch + push)
-- ks1 / ks2 = ksDefault (the system default: Hurt uses the sstm HitBackSmall / BlowUp / BlowSpeed rows).
-- Under GMod: local HitMap = include("kh2sora/core/hitmap.lua"). Under LuaJIT tests: require("kh2sora.core.hitmap").
--   HitMap.DMG = the damage-type bits (GMod's DMG_* values, so tests need no globals)
--   HitMap.from_damage(dmgtype, amount, force_len, has_attacker, from_trigger) -> { react, ks1, ks2 } | nil   (amount only
--     splits light / heavy bullets: GUESS; from_trigger = the inflictor or attacker is a trigger_hurt -> nil for every damage type)
--   HitMap.hit_dir(blast, sora, att, dpos, fx, fy) -> dx, dy | nil   the direction the hit pushes Sora (ground plane, not
--     normalised; positions are {x,y} or nil). Ref 8.1: KH2 uses the hit record's own direction; only reactions
--     0x0F..0x12 use Sora - attacker. GMod: an explosion's attacker is the thrower, so DMG_BLAST uses Sora - damage position,
--     else the horizontal damage force (already pointing away), else the attacker; other damage uses Sora - attacker,
--     else Sora - damage position. nil = no direction (the caller pushes him backwards).
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end
local band = bit.band

local M = {}

M.DMG = { GENERIC = 0, BULLET = 2, SLASH = 4, BUCKSHOT = 536870912, CLUB = 128, FALL = 32, BLAST = 64, DROWN = 16384,
	BURN = 8, SLOWBURN = 2097152, POISON = 131072, NERVEGAS = 65536, RADIATION = 262144, ACID = 1048576,
	PARALYZE = 32768, DROWNRECOVER = 524288, DISSOLVE = 67108864, CRUSH = 1 }

function M.from_damage(dmgtype, amount, force_len, has_attacker, from_trigger)
	local D = M.DMG
	if from_trigger then return nil end -- inflictor / attacker is a trigger_hurt: no hit, whatever the damage type
	local ignored = bit.bor(D.FALL, D.DROWN, D.BURN, D.SLOWBURN, D.POISON, D.NERVEGAS, D.RADIATION, D.ACID, D.PARALYZE,
		D.DROWNRECOVER, D.DISSOLVE)
	if band(dmgtype, ignored) ~= 0 then return nil end
	if (dmgtype == D.GENERIC or dmgtype == D.CRUSH) and not has_attacker then return nil end
	local react = Params.hitReactFlinch.value
	if band(dmgtype, M.DMG.BLAST) ~= 0 or (force_len or 0) >= Params.hitForceBlow.value then
		react = Params.hitReactBlow.value
	elseif band(dmgtype, bit.bor(D.BULLET, D.BUCKSHOT)) ~= 0 and (amount or 0) < Params.hitBulletHeavy.value then
		react = Params.hitReactBullet.value
	end
	return { react = react, ks1 = Params.ksDefault.value, ks2 = Params.ksDefault.value }
end

function M.hit_dir(blast, sora, att, dpos, fx, fy)
	local function away(from)
		local dx, dy = sora.x - from.x, sora.y - from.y
		if dx * dx + dy * dy >= 1e-6 then return dx, dy end
	end
	local function try(...)
		for _, f in ipairs({ ... }) do
			local dx, dy = f()
			if dx then return dx, dy end
		end
	end
	local function fromAtt() if att then return away(att) end end
	local function fromPos() if dpos then return away(dpos) end end
	local function fromForce()
		if (fx or 0) * (fx or 0) + (fy or 0) * (fy or 0) >= 1e-6 then return fx, fy end
	end
	if blast then return try(fromPos, fromForce, fromAtt) end
	return try(fromAtt, fromPos)
end

-- cratefix: true when a physics prop (v = vx, vy, vz u/s; p = px, py, pz) is being SHOVED by Sora (his velocity sv, at
-- s): his own movement drives him toward the prop faster than PUSH_SELF and the prop moves away from him faster than
-- PUSH_AWAY (the Keyblade lunge into a crate; KH2 has no such damage). Not matched: a prop that hit him and rebounded
-- while he stands still or walks away, a clearly falling prop (vz < FALL_VZ), a prop almost above him (horizontal
-- distance < MIN_DIST). Horizontal tests. All four thresholds are GUESS (not measured in KH2; our notes).
M.PUSH_AWAY = 50 -- GUESS u/s: the prop's speed along "away from Sora"
M.PUSH_SELF = 100 -- GUESS u/s: Sora's own speed toward the prop (the H4 lunge: 427)
M.FALL_VZ = -150 -- GUESS u/s: a prop falling faster than this is a drop onto him, not a shove
M.MIN_DIST = 8 -- GUESS u: nearer than this horizontally = on top of him, the direction is noise
function M.pushed_prop(vx, vy, vz, px, py, pz, sx, sy, sz, svx, svy)
	local ax, ay = px - sx, py - sy
	local l = math.sqrt(ax * ax + ay * ay)
	if l < M.MIN_DIST or vz < M.FALL_VZ then return false end
	local away = (vx * ax + vy * ay) / l
	local toward = ((svx or 0) * ax + (svy or 0) * ay) / l
	return away > M.PUSH_AWAY and toward > M.PUSH_SELF
end

return M
