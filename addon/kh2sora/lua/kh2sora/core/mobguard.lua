-- A guard that an enemy carries on its body (Large Body's belly; gen.guards, DATA his .mdlx collision rows of type 13) and the one a held player's Keyblade is in a reaction
-- command (Large Body's Guard: capture 252, DATA atkp 122). Pure: no GMod globals. sv_mobhit.lua and sv_combat.lua ask it.
-- KH2 makes an attack out of each such row in every frame (EXE) and lets it meet the others before anything looks at a body (EXE): so a swing that
-- meets guard and body in one frame is stopped. Two attacks meet (EXE) when
--   * their Types may (table EXE): a guard is Type 2 and meets Type 0 alone. Every spell, Wisdom's bullets, Limit's shots and some finishers are Type 1,
--   * their shapes touch (EXE: the two radii added, the two half heights added),
--   * who makes the attack STANDS within the guard's range of its owner's face (EXE; atkp ReflectRange, degrees to each side). Where the blade is does not count.
--   MobGuard.stops(guards, face, from, ball, atkp) -> bool, index   guards = { { x, y, z, r[, h] } .. } up now, z up; face = his facing { x, y }, from = the attacker's
--       place seen from him { x, y }; ball = the attack's sphere or upright ellipsoid { x, y, z, r[, h] } in the same axes; atkp = its row (none: Type 0)
--   MobGuard.line(guards, face, from, a, b) -> bool, index          the same for a bullet's way from a to b (ours: KH2 has no guns)
--   MobGuard.window(o, w, f) -> shapes                              o = who is held { facing, x, y, z } in boss space (KH cm, y down), w = a gen window, f = his motion's
--       frame -> { { pos = { x, y, z }, r[, h] } .. }, none while it is off (as core/bossrun.lua's own windows)
--   MobGuard.clash(guard, o, shapes, at, atkp) -> pos | nil         those meet the enemy's attack (its shapes, boss space) by one who stands at { x, z }: where
local MobGuard = {}

MobGuard.RANGE = 70 -- degrees to each side: DATA atkp 210 ReflectRange, the row of every type 13 row that is built (Large Body's one)
MobGuard.SELF, MobGuard.OTHER = 2, 0 -- DATA atkp 210 RefactSelf (nothing happens to him), RefactOther: core/guard.lua clash
MobGuard.HELD, MobGuard.HELD_RANGE = 122, 100 -- DATA atkp 122 (Type 2, RefactSelf 2), its ReflectRange

local cos, sin, rad, sqrt = math.cos, math.sin, math.rad, math.sqrt
local COS, HELD_COS = cos(rad(MobGuard.RANGE)), cos(rad(MobGuard.HELD_RANGE))

local function ahead(fx, fy, x, y, least)
	local l = sqrt(x * x + y * y)
	return l > 1e-6 and (x * fx + y * fy) / l > least
end
local function plain(atkp) return not atkp or (atkp.type or 0) == 0 end

function MobGuard.stops(guards, face, from, ball, atkp)
	if not guards or not guards[1] or not plain(atkp) or not ahead(face.x, face.y, from.x, from.y, COS) then return false end
	for i, g in ipairs(guards) do
		local x, y, z, w, v = ball.x - g.x, ball.y - g.y, ball.z - g.z, ball.r + g.r, (ball.h or ball.r) + (g.h or g.r)
		if (x * x + y * y) / (w * w) + z * z / (v * v) < 1 then return true, i end
	end
	return false
end

function MobGuard.line(guards, face, from, a, b)
	if not guards or not guards[1] or not ahead(face.x, face.y, from.x, from.y, COS) then return false end
	for i, g in ipairs(guards) do
		local r, h = g.r, g.h or g.r -- (the ball made round and of size 1)
		local x, y, z = (a.x - g.x) / r, (a.y - g.y) / r, (a.z - g.z) / h
		local dx, dy, dz = (b.x - a.x) / r, (b.y - a.y) / r, (b.z - a.z) / h
		local dd = dx * dx + dy * dy + dz * dz
		local k = dd > 0 and math.max(0, math.min(1, -(x * dx + y * dy + z * dz) / dd)) or 0
		x, y, z = x + dx * k, y + dy * k, z + dz * k
		if x * x + y * y + z * z < 1 then return true, i end
	end
	return false
end

function MobGuard.window(o, w, f)
	local out = {}
	if f < w.start or w.stop >= 0 and f >= w.stop then return out end
	local sn, cs = sin(o.facing), cos(o.facing)
	for _, s in ipairs(w.shapes or {}) do
		local l = s.track and s.track[f] or not s.track and s.at or nil
		if l then out[#out + 1] = { pos = { o.x + l[3] * sn - l[1] * cs, o.y - l[2], o.z + l[3] * cs + l[1] * sn }, r = s.r, h = s.kind == 0 and s.h or nil } end
	end
	return out
end

function MobGuard.clash(guard, o, shapes, at, atkp)
	if not guard[1] or not plain(atkp) or not ahead(sin(o.facing), cos(o.facing), at.x - o.x, at.z - o.z, HELD_COS) then return nil end
	for _, g in ipairs(guard) do
		for _, s in ipairs(shapes) do
			local x, y, z = s.pos[1] - g.pos[1], s.pos[2] - g.pos[2], s.pos[3] - g.pos[3]
			local w, v = s.r + g.r, (s.h or s.r) + (g.h or g.r)
			if (x * x + z * z) / (w * w) + y * y / (v * v) < 1 then return g.pos end
		end
	end
	return nil
end

return MobGuard
