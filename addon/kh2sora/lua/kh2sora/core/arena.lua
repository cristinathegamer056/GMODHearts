-- The glass platform of a boss fight: when it is seen, how it comes, its mesh (D-BOSS-97). Pure: no GMod globals (tests/test_arena.lua).
-- Drawn by cl_arena.lua, each player for his own screen; the pictures: core/arenadata.lua.
--   Arena.want(o) -> bool         o = { setting, ring = its place is known, fighter = in a fight now, scene = in his end scene (he won), down = beaten,
--                                 GMod's death not yet }. Everybody else, always: the map
--   Arena.fade(now, t0) -> black, glass   0..1 each: the map goes black, then the glass lights up; t0 = the fight's start (0 = not known: all there)
--   Arena.mesh(r, rGlow, height) -> glass, glow, low   triangle lists { x, y, z, u, v } round the ring's middle, GMod's axes before the turn (x = from
--                                 Sora to Roxas, y = left); height(x, y) = the ground there against the ring's own | nil.
--                                 low = where the tower's top goes (<= 0): its rim goes with the ground, so a black band closes what is between
--   Arena.near(ex, ey, ez, cx, cy, cz) -> tx, ty, tz, s   the clouds (round c) drawn at s of their size round the eye e: the same picture, but
--                                 inside every map's far clipping (KH2's are 9,000 u away)
local Arena = {}
Arena.BLACK, Arena.FULL = 0.75, 1.5 -- s (ours: KH2 loads the room under a black screen)
Arena.OFF = 40 * 0.3 -- u: as far as the glass goes with the ground (40 cm; the ring takes no steeper place)
Arena.NEAR = 0.1
Arena.LIFT = 0.3 -- u: the glow over the glass
local RINGS, SIDES = 12, 72

function Arena.want(o)
	return (o.setting and o.ring and (o.fighter or o.scene or o.down)) and true or false
end

local function part(t, a, b) return math.max(0, math.min(1, (t - a) / (b - a))) end
function Arena.fade(now, t0)
	if not t0 or t0 <= 0 then return 1, 1 end
	return part(now - t0, 0, Arena.BLACK), part(now - t0, Arena.BLACK, Arena.FULL)
end

function Arena.mesh(r, rGlow, height)
	local at = {}
	for i = 0, RINGS do
		at[i] = {}
		for k = 0, SIDES - 1 do
			local a, d = k * 2 * math.pi / SIDES, r * i / RINGS
			local x, y = math.cos(a) * d, math.sin(a) * d
			at[i][k] = i == 0 and k > 0 and at[0][0] or { x, y, math.max(-Arena.OFF, math.min(Arena.OFF, height(x, y) or 0)) }
		end
		at[i][SIDES] = at[i][0]
	end
	local out, low = {}, 0
	for k = 0, SIDES do
		local p = at[RINGS][k]
		low = math.min(low, p[3])
		out[k] = { p[1] * rGlow / r, p[2] * rGlow / r, p[3] }
	end
	local function lay(R, n, up)
		local t = {}
		local function put(p) t[#t + 1] = { x = p[1], y = p[2], z = p[3] + up, u = 0.5 + p[2] / (2 * R), v = 0.5 + p[1] / (2 * R) } end
		for i = 0, n - 1 do
			local p, q = at[i], at[i + 1] or out
			for k = 0, SIDES - 1 do
				put(p[k]) put(q[k + 1]) put(q[k])
				if i > 0 then put(p[k]) put(p[k + 1]) put(q[k + 1]) end
			end
		end
		return t
	end
	local glass = lay(r, RINGS, 0)
	for k = 0, SIDES - 1 do -- the band: the picture's own black edge
		local p, q = at[RINGS][k], at[RINGS][k + 1]
		local function put(c, z) glass[#glass + 1] = { x = c[1], y = c[2], z = z, u = 0.5 + c[2] / (2 * r), v = 0.5 + c[1] / (2 * r) } end
		put(p, p[3]) put(q, q[3]) put(q, low - 1)
		put(p, p[3]) put(q, low - 1) put(p, low - 1)
	end
	return glass, lay(rGlow, RINGS + 1, Arena.LIFT), low
end

function Arena.near(ex, ey, ez, cx, cy, cz)
	local s = Arena.NEAR
	return ex + (cx - ex) * s, ey + (cy - ey) * s, ez + (cz - ez) * s, s
end

return Arena
