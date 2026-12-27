-- A pull towards a boss (Sephiroth's fire pillars). KH2 moves every object by it, Sora too, whatever he does: his own step, in the air as on the ground, plus this one (EXE
-- EXE adds EXE). Here each player's own predicted move does it (sh_move.lua), so nothing jerks. Pure, KH cm and GFR. Under GMod: include("kh2sora/core/pull.lua"); LuaJIT: require.
--   Pull.step(v, x, z, weight, gfr) -> dx, dz    who stands at x, z goes so far in gfr. v = { x, z = its middle, speed (cm a GFR), near (cm: nothing there, inwards of it he is pushed OUT),
--       rate (of the speed for each cm from near: 0.01 = whole at 100 cm), reach (cm; 0 = no end) }. Height does not count. weight = 00objentry +0x50, 100 = Sora; 0 = not pulled.
--       KH2 makes the speed weight / 100 x speed and then holds it between two limits, and both are the speed itself (EXE), so any other weight changes nothing
--   Pull.on(t0, now, len) -> bool                it runs now: it began at t0 (0 = none) and lasts len (all in the same time)
local Pull = {}

function Pull.step(v, x, z, weight, gfr)
	if weight == 0 then return 0, 0 end
	local dx, dz = v.x - x, v.z - z
	local d = math.sqrt(dx * dx + dz * dz)
	if d == 0 or (v.reach ~= 0 and d >= v.reach) then return 0, 0 end
	local k = v.speed * math.max(-1, math.min((d - v.near) * v.rate, 1)) * gfr / d
	return dx * k, dz * k
end

function Pull.on(t0, now, len) return t0 > 0 and now >= t0 and now < t0 + len end

return Pull
