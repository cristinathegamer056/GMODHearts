-- A boss as the real entity is (entities/kh2sora_boss.lua: a scripted "anim" entity): neither NPC nor NextBot nor player. Tests that
-- let him answer IsNPC() = true hid that nothing could lock on to him or walk past him (our notes, user 2026-12-21).
--   B.new(Vector, o) -> ent    o = { pos, name, index, bits, fields .. }
--   B.fight(ent, plys)         plys = the fighters: NW2Entity "kh2sora_boss" (sv_boss.lua), GetNW2Entity made for every one of them
local B = {}
function B.new(Vector, o)
	local e = { valid = true, kh2sora_boss = true, name = "roxas", index = 200, bits = 0, solid = 2, group = 11, HULL_MIN = Vector(-16, -16, 0),
		HULL_MAX = Vector(16, 16, 72), yaw = 0 }
	for k, v in pairs(o or {}) do e[k] = v end
	e.id, e.mn, e.mx = e.index, e.mn or e.HULL_MIN, e.mx or e.HULL_MAX
	local no = function() return false end
	local none = function() return NULL end
	for k, f in pairs({
		IsNPC = no, IsNextBot = no, IsPlayer = no, IsWorld = no, IsVehicle = no, IsWeapon = no, IsBot = no, IsValid = function(s) return s.valid end,
		GetClass = function() return "kh2sora_boss" end, EntIndex = function(s) return s.index end, GetMoveType = function() return 0 end,
		GetPos = function(s) return s.pos end, SetPos = function(s, v) s.pos = v end, GetNetworkOrigin = function(s) return s.net or s.pos end,
		OBBMins = function(s) return s.mn end, OBBMaxs = function(s) return s.mx end,
		OBBCenter = function(s) return Vector((s.mn.x + s.mx.x) / 2, (s.mn.y + s.mx.y) / 2, (s.mn.z + s.mx.z) / 2) end,
		LocalToWorld = function(s, v) -- turned by his yaw, as the engine does
			local a = math.rad(s.yaw)
			return Vector(s.pos.x + v.x * math.cos(a) - v.y * math.sin(a), s.pos.y + v.x * math.sin(a) + v.y * math.cos(a), s.pos.z + v.z)
		end,
		WorldSpaceAABB = function(s) return s.pos + s.mn, s.pos + s.mx end,
		WorldSpaceCenter = function(s) return Vector(s.pos.x + (s.mn.x + s.mx.x) / 2, s.pos.y + (s.mn.y + s.mx.y) / 2, s.pos.z + (s.mn.z + s.mx.z) / 2) end,
		GetSolid = function(s) return s.solid end, IsSolid = function(s) return s.solid ~= 0 end, GetCollisionGroup = function(s) return s.group end,
		Health = function() return 0 end, GetMaxHealth = function() return 0 end, -- (his HP is his script's sheet, not GMod's)
		GetOwner = none, GetParent = none, GetPhysicsObject = none, GetGroundEntity = none,
		GetRingX = function(s) return s.ring and s.ring.x or 0 end, GetRingY = function(s) return s.ring and s.ring.y or 0 end, -- sv_boss.lua: the ring's centre, radius
		GetRingZ = function(s) return s.ring and s.ring.z or 0 end, GetRingR = function(s) return s.ringr or 0 end,
		GetBodyNo = function(s) return s.no or 0 end, -- sv_bosskin.lua: 0 = the one who leads
		GetNW2Vector = function(_, _, d) return d end, GetNW2Float = function(_, _, d) return d or 0 end,
		GetNW2Bool = function(_, _, d) return d end, GetNW2Int = function(_, _, d) return d end, GetVelocity = function() return Vector(0, 0, 0) end,
		GetBossName = function(s) return s.name end, GetBodyBits = function(s) return s.bits end,
		SetLagCompensated = function(s, on) s.lc = on end, EmitSound = no, TakeDamageInfo = function(s) s.gmod = (s.gmod or 0) + 1 end,
	}) do e[k] = f end
	return e
end
function B.fight(ent, plys)
	for _, p in ipairs(plys) do
		p.bossent = ent
		p.GetNW2Entity = function(s, k) return k == "kh2sora_boss" and s.bossent or NULL end
	end
end
return B
