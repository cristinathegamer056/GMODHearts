-- The fighters' shadows in a boss arena (D-BOSS-200) and in Twilight Town (D-TOWN-12; core/townshadow.lua has its ground): how dark, how sharp, where. Pure: no GMod globals (tests/test_arenashadow.lua). Drawn by
-- cl_arenashadow.lua; the floor they lie on: core/arena.lua surface, patch.
-- KH2: a silhouette of the model with what it holds, seen from straight above (the light stands at y -10,000,000: EXE, its place EXE; no
-- room sets another), laid on every piece of the room whose flag does not say no (DATA map/*.map: Roxas' whole glass; Axel's floor but for its lines).
--   Shadow.strength(h, dist, dark) -> 0 .. STRONG     how much of the floor's light it takes, h = u over the floor, dist = u from the eye, dark = the fourth number of
--                                               the area's colour under his feet, of 128 (EXE; the arenas: 1)
--   Shadow.floors(shapes, left, ahead) -> 1 .. how many of a room's shapes (core/arenadata.lua) have floor there. In the two scenes round Xigbar's fight every shape of his room is there at once,
--                                               and KH2 lays a shadow on each piece: five floors at one height, five times as much taken from the light (D-BOSS-684)
--   Shadow.lift(feet, hips, floor) -> h         his feet's height; held high by a capture his feet's place stays below, so his hips count too
--   Shadow.px(kind) -> pixels                   the side of his silhouette's picture, 2 HALF wide: a boss's name, "weapon", else a fighter
--   Shadow.box(kind, flying) -> dx, dy, half    what his picture must show, from his hips on: him, and what flies off him: flying = { { x, y }, .. }, places
--                                               against his hips. KH2 stretches one picture over the fighter and all he throws, so it gets coarser
--   Shadow.tile(i, px, size) -> x, y            the i-th picture's place on the page (1 .. MAX), in the middle of its tile (size: TILE | TOWN): on uneven ground a shadow is
--                                               laid a little past its picture (core/arena.lua patch), and there the page must be empty
--   Shadow.used(n) -> w, h                      as much of the page, from its corner on, as n tiles take
local Units
if include then Units = include("kh2sora/core/units.lua") else Units = require("kh2sora.core.units") end

local Shadow = {}
Shadow.STRONG = 64 / 128 -- EXE (obj+0xB8C = 64), EXE; FOOTAGE: red (252, 56, 7) under it (139, 31, 4)
Shadow.HIGH = Units.khcm_to_u(300) -- fades evenly with the height, from here on none. EXE (obj+0x8E0), EXE
Shadow.FAR, Shadow.FADE = Units.khcm_to_u(2000), Units.khcm_to_u(400) -- from the camera: none from FAR on, less over the last FADE. EXE
Shadow.HALF = 76 -- u: half of what a picture shows at least, a Keyblade held out included (ours: KH2 fits it to the motion's own box, EXE)
Shadow.SMALL = 60 -- u: the same for a weapon alone
Shadow.OUT = 50 -- u: so far from his hips a bone counts as flying (a held Keyblade's grip and held chakrams stay nearer)
-- u: round a flying bone: the longest Keyblade from its grip on (51.5 in a build's models; a chakram 21) and the way since the last picture, whose bones
-- these are: at 30 pictures a second up to 74 (Burst Frontier's blade, a build's capture 252; Axel's chakrams 72, motion 201). Below 30 the blade's end may be cut
Shadow.ROUND = 125
-- the bones that leave the body: Axel's chakrams (DATA B_EX110_LV99.mset: up to 4.8 m in his storm, 2.5 m in a slice; no other bone over 1.4 m, Roxas none over 1.1)
Shadow.FLY = { axel = { "b148", "b235" } }
Shadow.BLADE = { "kb02", "kc02", "b230", "b178" } -- a Keyblade's grip, by the model there is (Burst Frontier throws it: capture 252, up to 7 m)
Shadow.HIPS = 45 -- u: hips lower than this over the feet = he stands (ours: Axel's are at 41)
Shadow.PAGE, Shadow.TILE = 1024, 256
Shadow.MAX = (Shadow.PAGE / Shadow.TILE) ^ 2
Shadow.TOWN = 144 -- the town's tiles: its ground is cut to the picture, so it needs no more empty page round it than the softening goes
Shadow.TOWN_MAX = 32 -- of the 49 there is room for (core/townshadow.lua MOST)
-- KH2's picture is 64, 128 or 256 px (DATA 00objentry ShadowSize 1, 2, 3; EXE) over the model's own extent; ours over 386 cm.
-- Seen side by side in the game (Roxas 277.4 and 277.8 s): with twice as many pixels ours was about half as soft
Shadow.PX = { fighter = 128, axel = 64, weapon = 64, dusk = 64, soldier = 64 } -- ShadowSize: Sora, his forms and Roxas 2; Axel, Roxas' Keyblades, Dusk and Soldier 1
-- its edges: five looks STEP pixels apart, their shares of 255. By eye beside the footage; KH2's own way not read (GUESS)
Shadow.SOFT, Shadow.STEP = { 16, 64, 95, 64, 16 }, 1.5
Shadow.NONE = { anti = true } -- forms without one: DATA 00objentry P_EX100_HTLF ShadowSize 0

function Shadow.floors(shapes, left, ahead)
	local n = 0
	for _, s in pairs(shapes or {}) do
		for _, p in ipairs(s.floor or {}) do -- (convex, either way round)
			local more, less, k = false, false, #p
			for i = 1, k, 2 do
				local x, y, x2, y2 = p[i], p[i + 1], p[(i + 1) % k + 1], p[(i + 2) % k + 1]
				local side = (x2 - x) * (ahead - y) - (y2 - y) * (left - x)
				more, less = more or side > 0, less or side < 0
			end
			if not (more and less) then n = n + 1 break end
		end
	end
	return math.max(1, n)
end
function Shadow.strength(h, dist, dark)
	if h >= Shadow.HIGH or dist >= Shadow.FAR then return 0 end
	return Shadow.STRONG * (dark or 1) * (1 - math.max(h, 0) / Shadow.HIGH) * math.min(1, (Shadow.FAR - dist) / Shadow.FADE)
end
function Shadow.lift(feet, hips, floor) return math.max(0, feet - floor, hips and hips - floor - Shadow.HIPS or 0) end
function Shadow.px(kind) return Shadow.PX[kind] or Shadow.PX.fighter end
function Shadow.box(kind, flying)
	local half = kind == "weapon" and Shadow.SMALL or Shadow.HALF
	local lo, hi = { -half, -half }, { half, half }
	for _, p in ipairs(flying or {}) do
		if math.max(math.abs(p[1]), math.abs(p[2])) > Shadow.OUT then
			for k = 1, 2 do lo[k], hi[k] = math.min(lo[k], p[k] - Shadow.ROUND), math.max(hi[k], p[k] + Shadow.ROUND) end
		end
	end
	return (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, math.max(hi[1] - lo[1], hi[2] - lo[2]) / 2
end
function Shadow.used(n)
	local row = Shadow.PAGE / Shadow.TILE
	return math.min(n, row) * Shadow.TILE, math.ceil(n / row) * Shadow.TILE
end
function Shadow.tile(i, px, size)
	size = size or Shadow.TILE
	local row, rim = math.floor(Shadow.PAGE / size), (size - px) / 2
	return (i - 1) % row * size + rim, math.floor((i - 1) / row) * size + rim
end

return Shadow
