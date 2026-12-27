-- KH2's Drive, HP and MP orbs as pure logic (drive task 8, mobs T6). Units: KH cm, GFR (KH Y up: dy is the vertical axis). No GMod globals.
-- Under GMod: local Orbs = include("kh2sora/core/orbs.lua").
--   Orbs.drop(max_hp, is_player) -> small, big   the orbs a kill drops: the first Params.orbTiers row with max_hp <= maxHp
--     (the victim's GetMaxHealth() in GMod HP, GUESS); a killed player = row 1; no max_hp = row 1.
--   Orbs.DRIVE, .HP, .MP = 0, 1, 2; Orbs.SORTS[sort] = { gives = { small, big }, radius = { small, big } cm, elem (its look), land, get (its sounds) }.
--     Everywhere below a sort that is left out is a Drive orb. Munny is left out (wish: it has no use here)
--   Orbs.prizes(rows, id) -> { { sort, big, n }, .. }   what row `id` of 00battle przt drops, in KH2's order (EXE); rows = the build's gen/prize.lua,
--     { [id] = { HP small, big, MP small, big, Drive small, big } }. An id it has not: row 72 (EXE)
--   Orbs.radius(big, sort) -> cm   its middle over its lowest point
--   Orbs.points(big, sort) -> points   (EXE): KH2 HP, MP, or Drive points, which the caller adds with Drive.gain
--     (with a full gauge he still takes the orb for 0, EXE; in a form it is form time, in Anti Form it costs time: Drive.gain_form, EXE).
--   Orbs.in_reach(dx, dy, dz, draw) -> bool   orb minus Sora's feet: horizontal sqrt(dx^2 + dz^2) <= orbReach + draw x drawReach
--     (draw = his Draw copies, master task 7; nil = 0) and
--     |dy| <= orbReachH (EXE via Kairi).
--   Orbs.taker(orb, soras) -> index | nil   orb = { x, y, z, sort }, soras = list of { x, y, z, draw, nohp } (feet): the nearest Sora in his own reach;
--     nohp = he walks over HP orbs (Anti Form, EXE)
--     (squared 3D distance); a tie -> the lowest index, so one orb has exactly one taker (Review Focus 4).
--   Orbs.room(live, adding) -> n   how many of the new ones still come: KH2's list holds orbMax, what is too much never appears.
-- How one flies (our notes: KH2's own code; it runs once per GFR, speeds are cm per 1/30 s):
--   Orbs.new(x, y, z, rand) -> o   thrown up from there: rand() = 0..1. o = { x, y, z (its lowest point), vx, vy (up), vz, left (GFR), state "fall" | "rest", .. }
--   Orbs.step(o, sweep) -> "land" | "gone" | nil   one GFR. sweep(x, y, z, dx, dy, dz) -> x, y, z, floor: where that way ends in the world, on a floor?
--       "land" = it touches a floor and this landing is heard (the first two); "gone" = its time is over
--       o.turns goes up with every step that touched something: between two of them its way follows from place and speed alone:
--   Orbs.ahead(o, n) -> dx, dy, dz   how far its next n steps take it if nothing is in the way
--   Orbs.glide(x, y, z, vx, vy, vz) -> g; Orbs.glided(g, gfr) -> x, y, z   that way, for a client (between two steps: on the line between them)
--   Orbs.open(o) -> bool   can it be taken: from the top of its first arc until it fades
--   Orbs.alpha(left) -> 0..1
--   Orbs.up(form) -> cm   the point over his origin an orb flies to
--   Orbs.fly(dx, dy, dz) -> f; Orbs.flown(f, gfr) -> dx, dy, dz, alpha | nil   its middle seen from that point gfr after he took it (at gfr 0 where
--       it was); nil = it has arrived. Only seen: he has its points from the start (EXE)
--   Orbs.frame(now, id, n) -> i   the frame (0-based) of an element of n 60 Hz frames shown now: 30 pictures a second, each orb begins elsewhere
--   Orbs.glow(g, now, big) -> element | nil   he took one: the glow to start on him (g = what is kept for him); Orbs.glow_next(g, now) -> element | nil every
--       frame: KH2 keeps one glow on until the longest time asked for is over; ours are of a fixed length, so another follows
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local Orbs = {}

local function P(k)
	return Params[k].value
end

function Orbs.drop(max_hp, is_player)
	local tiers = P("orbTiers")
	if is_player or not tonumber(max_hp) then
		return tiers[1].small, tiers[1].big
	end
	for _, t in ipairs(tiers) do
		if max_hp <= t.maxHp then
			return t.small, t.big
		end
	end
	local t = tiers[#tiers]
	return t.small, t.big
end

-- radius, sounds EXE (se000: HP 12 / 16, MP 13 / 17, Drive 30 / 31); gives EXE
Orbs.DRIVE, Orbs.HP, Orbs.MP = 0, 1, 2
Orbs.SORTS = {
	[0] = { gives = { P("orbSmall"), P("orbBig") }, radius = P("orbRadius"), elem = "orb", land = "orb_land", get = "orb_get" },
	{ gives = { 1, 5 }, radius = { 12.6, 27 }, elem = "hporb", land = "hporb_land", get = "hporb_get" },
	{ gives = { 1, 3 }, radius = { 16, 28.8 }, elem = "mporb", land = "mporb_land", get = "mporb_get" },
}

function Orbs.points(big, sort)
	return Orbs.SORTS[sort or 0].gives[big and 2 or 1]
end

function Orbs.radius(big, sort)
	return Orbs.SORTS[sort or 0].radius[big and 2 or 1]
end

local ORDER = { Orbs.HP, Orbs.MP, Orbs.DRIVE }
local UNKNOWN = 72 -- EXE: the row for an id that is not there
function Orbs.prizes(rows, id)
	local r, out = rows[id] or rows[UNKNOWN], {}
	for i = 1, r and #ORDER * 2 or 0 do
		if r[i] > 0 then out[#out + 1] = { sort = ORDER[math.ceil(i / 2)], big = i % 2 == 0, n = r[i] } end
	end
	return out
end

function Orbs.in_reach(dx, dy, dz, draw)
	local r = P("orbReach") + (draw or 0) * P("drawReach")
	return dx * dx + dz * dz <= r * r and math.abs(dy) <= P("orbReachH")
end

function Orbs.taker(orb, soras)
	local best, bd = nil, math.huge
	for i, s in ipairs(soras) do
		local dx, dy, dz = orb.x - s.x, orb.y - s.y, orb.z - s.z
		if Orbs.in_reach(dx, dy, dz, s.draw) and not (s.nohp and orb.sort == Orbs.HP) then
			local d = dx * dx + dy * dy + dz * dz
			if d < bd then -- strict: a tie keeps the lower index
				best, bd = i, d
			end
		end
	end
	return best
end

function Orbs.room(live, adding)
	return math.max(0, math.min(adding, P("orbMax") - live))
end

function Orbs.new(x, y, z, rand)
	local side, up = P("orbThrowSide"), P("orbThrowUp")
	return {
		x = x, y = y, z = z,
		vx = (rand() * 2 - 1) * side, vy = up[2] - rand() * (up[2] - up[1]), vz = (rand() * 2 - 1) * side,
		left = P("orbLife"), state = "fall", landed = 0, look = P("orbLook"), open = false, turns = 0,
	}
end

local HALF = 0.5 -- a GFR is half of the 1/30 s the speeds are for
local ODD = 0.1 -- cm per 1/30 s: went this much less (or more) far than it wanted = a wall (EXE)

-- what a step does to its speed
local function slowed(vx, vy, vz)
	local drag = P("orbDrag")
	return vx * drag, math.max(vy - P("orbGravity"), -P("orbFallMax")), vz * drag
end

function Orbs.ahead(o, n)
	local dx, dy, dz, vx, vy, vz = 0, 0, 0, o.vx, o.vy, o.vz
	for _ = 1, n do
		dx, dy, dz = dx + vx * HALF, dy + vy * HALF, dz + vz * HALF
		vx, vy, vz = slowed(vx, vy, vz)
	end
	return dx, dy, dz
end

function Orbs.glide(x, y, z, vx, vy, vz)
	return { from = { x, y, z, vx, vy, vz }, n = 0, x = x, y = y, z = z, vx = vx, vy = vy, vz = vz }
end

function Orbs.glided(g, gfr)
	gfr = math.max(0, gfr)
	local n = math.floor(gfr)
	if n < g.n then
		local f = g.from
		g.n, g.x, g.y, g.z, g.vx, g.vy, g.vz = 0, f[1], f[2], f[3], f[4], f[5], f[6]
	end
	for _ = g.n + 1, n do
		g.x, g.y, g.z = g.x + g.vx * HALF, g.y + g.vy * HALF, g.z + g.vz * HALF
		g.vx, g.vy, g.vz = slowed(g.vx, g.vy, g.vz)
	end
	g.n = n
	local u = (gfr - n) * HALF
	return g.x + g.vx * u, g.y + g.vy * u, g.z + g.vz * u
end

local function fall(o, sweep)
	local x, y, z = o.x, o.y, o.z
	local nx, ny, nz, floor = sweep(x, y, z, o.vx * HALF, o.vy * HALF, o.vz * HALF)
	local heard = nil
	if floor or math.abs(nx - x - o.vx * HALF) + math.abs(ny - y - o.vy * HALF) + math.abs(nz - z - o.vz * HALF) > 1e-6 then o.turns = o.turns + 1 end
	if floor and o.vy <= 0 then
		if -o.vy <= P("orbRest") then
			o.vx, o.vy, o.vz, o.state, o.look = 0, 0, 0, "rest", P("orbLook")
		else
			o.vy = -o.vy * P("orbBounce")
			if o.landed < P("orbLandSounds") then heard = "land" end
			o.landed = o.landed + 1
		end
	end
	if math.abs((nx - x) / HALF - o.vx) > ODD then o.vx = -o.vx end
	if math.abs((nz - z) / HALF - o.vz) > ODD then o.vz = -o.vz end
	o.x, o.y, o.z = nx, ny, nz
	if o.state == "fall" then
		o.vx, o.vy, o.vz = slowed(o.vx, o.vy, o.vz)
	end
	if o.vy <= 0 then o.open = true end
	return heard
end

function Orbs.step(o, sweep)
	local heard
	if o.state == "fall" then
		heard = fall(o, sweep)
	else
		o.look = o.look - 1
		if o.look <= 0 then
			o.look = P("orbLook")
			local _, _, _, floor = sweep(o.x, o.y, o.z, 0, -1, 0)
			if not floor then o.state, o.turns = "fall", o.turns + 1 end
		end
	end
	o.left = o.left - 1
	if o.left <= 0 then return "gone" end
	return heard
end

function Orbs.open(o)
	return o.open and o.left >= P("orbFade")
end

function Orbs.alpha(left)
	return math.max(0, math.min(1, left / P("orbFade")))
end

function Orbs.up(form)
	return form == 6 and P("orbUpAnti") or P("orbUp")
end

function Orbs.fly(dx, dy, dz)
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	local k = len > 1e-3 and 1 / len or 0
	return { len = len, n = 0, x = dx * k, y = dy * k, z = dz * k, px = dx * k, pz = dz * k }
end

function Orbs.flown(f, gfr)
	local all = P("orbFly")
	if gfr >= all then return nil end
	gfr = math.max(0, gfr)
	local want = math.min(math.ceil(gfr), all - 1)
	if want < f.n then f.n, f.x, f.z = 0, f.x0 or f.x, f.z0 or f.z end
	if f.n == 0 then f.x0, f.z0, f.px, f.pz = f.x, f.z, f.x, f.z end
	while f.n < want do
		f.n = f.n + 1
		-- KH2 turns it about its own downward axis: clockwise, seen from above
		local a = math.min(P("orbFlyArc") / math.max(f.len * (all - f.n) / all, 1e-3), P("orbFlyTurn"))
		local c, s = math.cos(a), math.sin(a)
		f.px, f.pz = f.x, f.z
		f.x, f.z = c * f.x + s * f.z, c * f.z - s * f.x
	end
	local t = (all - gfr) / all
	if gfr >= f.n then return f.x * f.len * t, f.y * f.len * t, f.z * f.len * t, t end -- the last step, or right on one
	-- between KH2's two steps, for more than 60 pictures a second
	local u = f.n - gfr
	local now, was = f.len * (all - f.n) / all, f.len * (all - f.n + 1) / all
	local x, z = f.x * now * (1 - u) + f.px * was * u, f.z * now * (1 - u) + f.pz * was * u
	return x, f.y * f.len * t, z, t
end

function Orbs.frame(now, id, n)
	local pics = math.floor(n / 2)
	return (math.floor(now * 30 + 1e-4) + id * 7 % math.max(1, pics - 1)) % pics * 2
end

local GLOW = { "orbglow", "orbglow_big" }
local function glows(g, now, i)
	g.till = now + P("orbGlow")[i] / 60
	return GLOW[i]
end

function Orbs.glow(g, now, big)
	if g.till and g.till - now > 2 then g.till, g.want = nil, nil end -- the clock went back
	local i = big and 2 or 1
	g.want = math.max(g.want or 0, now + P("orbGlow")[i] / 60)
	if g.till and now < g.till then return nil end
	return glows(g, now, i)
end

function Orbs.glow_next(g, now)
	if not g.till or now < g.till then return nil end
	if g.want > g.till + 1e-3 and g.want > now then return glows(g, now, (g.want - now) * 60 > P("orbGlow")[1] and 2 or 1) end
	g.till, g.want = nil, nil
	return nil
end

return Orbs
