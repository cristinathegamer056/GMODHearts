-- The hidden arena of Twilight Town (decided, 2026-12-25; D-TOWN-24; design: our notes): a boss who has no room for his ring where he is called is
-- fought on a floor of ours high over the town, and everybody comes back to his place afterwards. Pure: no GMod globals (tests/test_townarena.lua). All numbers ours, GMod units.
-- The glue: sh_townarena.lua, sv_townarena.lua, cl_townarena.lua, entities/kh2sora_townarena.lua, a few lines in sv_boss, sv_ring, sv_town, sv_townload, cl_townload, cl_town.
--   Hidden.inside(x, y, z) -> bool      up there (from a fall's depth under the floor to the map's ceiling)
--   Hidden.under(z) -> bool             he is there and under the floor: something has pushed him through
--   Hidden.faces() -> faces             the floor for Town.triangles, from its own middle
--   Hidden.near(r, dx, dy, dz, band) -> bool      would the fight count him today: so far from the caller, seen from above, and no more than band (Ring.BAND) over or under him
--   Hidden.seat(ring, i) -> { x, y, z, yaw }      where the i-th of them stands when it gets light: the caller before the middle, the others beside him in turn, all looking to it.
--                                       (A boss whose start scene is in the build has places of his own: sv_boss.lua openingPlaces)
--   Hidden.spots(r) -> { { x, y }, .. }  where a ring of that size may lie on the floor: its middle, then round it as far out as it fits (things may be parked in the air up there)
--   Hidden.lies(z) -> bool              so high is the foot of what lies on the floor, or just over it
--   Hidden.homeward(gfr, last, out) -> bool       KH2's end scene is at gfr of last (BossFinish.END), the screen needs out s to get dark: now the way home begins, so that the full white
--                                       goes over into it
local Hidden = {}

Hidden.AREA = 255 -- its number in the fade's message (sv_townload.lua); Town.AREAS will not have so many
Hidden.TOP = 4480 -- its height. The highest face of all 32 areas ends at 3256, walls for blade and camera included; the map's ceiling is at 7488 (map/gm_twilight_town.vmf)
Hidden.HALF = 3328 -- its square's half side: the largest ring a host can set (3000), and round it whoever steps out
Hidden.LOW, Hidden.CEIL = Hidden.TOP - 480, 7488 -- (LOW: still 744 over the town)
Hidden.SIDE = 256 -- beside the floor that still counts
local TILE = 832 -- a face's side: no huge triangles for the engine
local EDGE = 164 -- from the ring to the floor's edge: who is put out of it, who leaves it
local BEFORE, BESIDE = 200, 56 -- from the middle to who called him ; between two of them
Hidden.STAY = 600 -- s: so long is the place of one who has left the server kept
Hidden.LINES = {
	go = "There is no room for the boss here, so you fight in a hidden arena. After the fight you are back here.",
	other = "There is no room for the boss here, so the fight is in a hidden arena.",
	busy = "The hidden arena is still in use. Try again in a moment.",
}

function Hidden.inside(x, y, z)
	local far = Hidden.HALF + Hidden.SIDE
	return z >= Hidden.LOW and z <= Hidden.CEIL and math.abs(x) <= far and math.abs(y) <= far
end
function Hidden.under(z) return z < Hidden.TOP - 40 end

function Hidden.faces()
	local out, H = {}, Hidden.HALF
	for x = -H, H - TILE, TILE do
		for y = -H, H - TILE, TILE do out[#out + 1] = { "g", x, y, 0, x + TILE, y, 0, x + TILE, y + TILE, 0, x, y + TILE, 0 } end
	end
	return out
end

function Hidden.near(r, dx, dy, dz, band) return dx * dx + dy * dy <= r * r and math.abs(dz) <= band end

function Hidden.seat(ring, i)
	local d = math.min(BEFORE, ring.r * 0.6)
	local a = math.pi + math.floor(i / 2) * (i % 2 == 0 and 1 or -1) * BESIDE / d
	return { x = ring.x + d * math.cos(a), y = ring.y + d * math.sin(a), z = ring.z, yaw = (math.deg(a) + 360) % 360 - 180 }
end

function Hidden.spots(r)
	local out, far = { { 0, 0 } }, Hidden.HALF - r - EDGE
	if far < r then return out end -- (hardly another place)
	for i = 0, 7 do
		local a = i * math.pi / 4
		out[#out + 1] = { far * math.cos(a), far * math.sin(a) }
	end
	return out
end
function Hidden.lies(z) return math.abs(z - Hidden.TOP) <= 64 end

function Hidden.homeward(gfr, last, out) return gfr >= last - out * 60 end

return Hidden
