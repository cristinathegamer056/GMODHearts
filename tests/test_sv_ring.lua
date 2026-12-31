-- sv_ring.lua (KH2Sora.RingFind) with small GMod traces over a made-up map of boxes: the ring goes to the nearest good place that still has the
-- spawner in it. The platform is gm_flatgrass' (read from the map: 2048 x 2048 u, 512 u over the grass).
local check = require("lib.check")
local logs, said, boxes, traces = {}, {}, {}, 0
local V = {}
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__unm = function(a) return Vector(-a.x, -a.y, -a.z) end
_G.SERVER, _G.MASK_PLAYERSOLID, _G.MASK_SOLID_BRUSHONLY = true, 1, 2
_G.IsValid = function(e) return e ~= nil end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local radius = 500
_G.GetConVar = function() return { GetFloat = function() return radius end } end
_G.KH2Sora = { Say = function(p, l) p:ChatPrint(l) end, Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function(p) return p.sora end }
local function sweep(a, b, mn, mx, mask)
	mn, mx = mn or Vector(), mx or Vector()
	traces = traces + 1
	local best, solid = 1, false
	for _, r in ipairs(boxes) do if not ((r.prop or r.town) and mask == 2 or mask == 3 and not r.town) then -- (MASK_SOLID_BRUSHONLY leaves props out, and Twilight Town's ground, an entity; 3: only that is asked for)
		local t0, t1, inside = 0, 1, true
		for i, k in ipairs({ "x", "y", "z" }) do
			local lo, hi, p, d = r[i] - mx[k], r[i + 3] - mn[k], a[k], b[k] - a[k]
			if p <= lo or p >= hi then inside = false end
			if math.abs(d) < 1e-9 then if p <= lo or p >= hi then t0, t1 = 1, 0 end
			else
				local u, v = (lo - p) / d, (hi - p) / d
				if u > v then u, v = v, u end
				t0, t1 = math.max(t0, u), math.min(t1, v)
			end
		end
		if inside then best, solid = 0, true elseif t0 < t1 then best = math.min(best, t0) end
	end end
	return { Hit = best < 1, StartSolid = solid, Fraction = best, HitPos = Vector(a.x + (b.x - a.x) * best, a.y + (b.y - a.y) * best, a.z + (b.z - a.z) * best) }
end
_G.util = { TraceLine = function(t) return sweep(t.start, t.endpos, nil, nil, t.whitelist and 3 or t.mask) end, TraceHull = function(t) return sweep(t.start, t.endpos, t.mins, t.maxs, t.whitelist and 3 or nil) end }
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_ring.lua"))()
local FLATGRASS = { { -1024, -1024, -12304, 1024, 1024, -12288 }, { -15000, -15000, -13000, 15000, 15000, -12800 } }
local function who(x, y, z, sora)
	return { sora = sora ~= false, IsPlayer = function() return true end, Alive = function() return true end, GetPos = function() return Vector(x, y, z) end,
		ChatPrint = function(_, s) said[#said + 1] = s end }
end
local function find(at, p, map) boxes, logs, said, traces = map, {}, {}, 0; return KH2Sora.RingFind(at, p) end
local function off(ring, x, y) return math.sqrt((ring.x - x) ^ 2 + (ring.y - y) ^ 2) end

check.run("gm_flatgrass, at the spawn points and looking over the edge: the ring lies on the platform, he is in it, no complaint", function()
	for _, c in ipairs({ { 11, -576 }, { -512, 576 }, { 512, -576 }, { -512, 0 } }) do
		for _, look in ipairs({ { 0, 0 }, { 0, -200 }, { 200, 0 }, { -140, 140 } }) do
			local ring = find(Vector(c[1] + look[1], c[2] + look[2], -12288), who(c[1], c[2], -12288), FLATGRASS)
			check.eq(ring ~= nil, true, table.concat(logs)); check.eq(ring.z, -12288)
			check.eq(math.abs(ring.x) <= 524 and math.abs(ring.y) <= 524, true, "on the platform"); check.eq(off(ring, c[1], c[2]) <= 452, true); check.eq(#said, 0)
		end
	end
	find(Vector(11, -576, -12288), who(11, -576, -12288), FLATGRASS); check.eq(logs[1]:find("moved=6[23]") ~= nil, true, logs[1])
	local ring = find(Vector(0, 3000, -12800), who(0, 2900, -12800), FLATGRASS); check.eq(ring.y, 3000, "on the grass: where he asked"); check.eq(logs[1]:find("moved"), nil)
end)

check.run("Twilight Town's hidden arena: the largest ring a host can set, and each smaller one, lies in its floor's middle", function()
	local H = require("kh2sora.core.townarena")
	for _, r in ipairs({ 200, 275.6, 500, 3000 }) do
		boxes, logs, said = { { -H.HALF, -H.HALF, H.TOP - 10, H.HALF, H.HALF, H.TOP } }, {}, {}
		local ring = KH2Sora.RingFind(Vector(0, 0, H.TOP), nil, r)
		check.eq(ring ~= nil and ring.x == 0 and ring.y == 0 and ring.z == H.TOP and ring.r == r, true, table.concat(logs))
	end
	boxes = { { -100, -100, -10, 100, 100, 0 } } local ring, why = KH2Sora.RingFind(Vector(0, 0, 0), who(0, 0, 0), 275.6, true)
	check.eq(ring, nil) check.eq(why, "uneven") check.eq(#said, 0, "quiet: sv_boss.lua says it")
end)

check.run("under a wall: the ring moves away from it, never through it to the other side", function()
	local map = { { -9000, -9000, -10, 9000, 9000, 0 }, { -9000, 0, 0, 9000, 20, 400 } }
	local ring = find(Vector(0, -2, 40), who(0, -150, 0), map) -- he looks at the wall
	check.eq(ring ~= nil and ring.y <= -500, true); check.eq(off(ring, 0, -150) <= 452, true)
end)

check.run("no good place near: one clear line, one log line; and not for ever", function()
	local map = { { -300, -300, -10, 300, 300, 0 } }
	check.eq(find(Vector(0, 0, 0), who(0, 0, 0), map), nil)
	check.eq(#said, 1); check.eq(said[1], 'Not enough flat ground here. A smaller circle (250) would fit: page Gameplay, "Size of the boss ring" (the host\'s).'); check.eq(#logs, 1); check.eq(logs[1]:find("fits=250") ~= nil, true, logs[1]); check.eq(logs[1]:find("^BOSS ring refused uneven") ~= nil, true)
	local M = require("kh2sora.core.setmenu")
	for _, r in ipairs(M.rows()) do if r.id == "boss_ring" then check.eq(said[1]:find("page " .. M.cat_label(r.cat) .. ', "' .. r.label .. '"', 1, true) ~= nil, true, "the page and the name the menu has") end end
	check.eq(traces < 4000, true, "traces " .. traces)
	local posts = { { -9000, -9000, -10, 9000, 9000, 0 } } -- a forest
	for x = -1500, 1500, 250 do for y = -1500, 1500, 250 do posts[#posts + 1] = { x, y, 0, x + 40, y + 40, 200 } end end
	check.eq(find(Vector(100, 100, 0), who(100, 100, 0), posts), nil); check.eq(said[1], "Walls or props are in the way here. Try a more open place."); check.eq(traces < 8000, true, "traces " .. traces)
end)

check.run("refused: the line names the biggest smaller circle that would fit, and with it the boss comes; none fits, or his size is his own: as before", function()
	local stage = { { -9000, -9000, -10, 9000, 9000, 0 }, { -315, -315, 0, 315, 315, 35 } } -- as the Struggle's stage
	check.eq(find(Vector(0, 0, 35), who(100, 0, 35), stage), nil)
	local n = tonumber(said[1]:match("^Not enough flat ground here%. A smaller circle %((%d+)%) would fit: page Gameplay, \"Size of the boss ring\""))
	check.eq(n, 300, said[1]); check.eq(traces < 8000, true, "traces " .. traces)
	radius = 350; check.eq(find(Vector(0, 0, 35), who(100, 0, 35), stage), nil); radius = 3000; check.eq(find(Vector(0, 0, 35), who(100, 0, 35), stage) == nil and said[1]:find("(300)", 1, true) ~= nil, true, said[1])
	radius = n; check.eq(find(Vector(0, 0, 35), who(100, 0, 35), stage) ~= nil, true); check.eq(#said, 0)
	radius = 200; check.eq(find(Vector(0, 0, 0), who(0, 0, 0), { { -150, -150, -10, 150, 150, 0 } }), nil); check.eq(said[1], "Not enough flat ground here. Try a more open place."); radius = 500
	check.eq(find(Vector(0, 0, 0), who(0, 0, 0), { { -150, -150, -10, 150, 150, 0 } }), nil); check.eq(said[1], "Not enough flat ground here. Try a more open place.")
	boxes, said = { { -250, -250, -10, 250, 250, 0 } }, {}; check.eq(KH2Sora.RingFind(Vector(0, 0, 0), who(0, 0, 0), 275.6), nil); check.eq(said[1], "Not enough flat ground here. Try a more open place.", "Axel's")
end)

check.run("his own size, but the host's when that is smaller (Xaldin, Larxene): refused, the line names the circle that would fit; quiet: nothing", function()
	local at, me = Vector(0, 0, 0), who(0, 0, 0)
	boxes, said, logs = { { -300, -300, -10, 300, 300, 0 } }, {}, {}
	check.eq(KH2Sora.RingFind(at, me, 334.6, false, true), nil); check.eq(#said, 1)
	local n = tonumber(said[1]:match("A smaller circle %((%d+)%) would fit")); check.eq(n, 250, said[1])
	check.eq(KH2Sora.RingFind(at, me, n) ~= nil, true, "and with it he comes")
	said = {}; check.eq(KH2Sora.RingFind(at, me, 334.6, true, true), nil); check.eq(#said, 0)
end)

check.run("a host who is no Sora: near where he looks; nobody (the console): the same", function()
	local ring = find(Vector(0, -900, -12288), who(0, -400, -12288, false), FLATGRASS); check.eq(ring ~= nil and off(ring, 0, -900) <= 438, true)
	check.eq(find(Vector(0, -700, -12288), nil, FLATGRASS) ~= nil, true); check.eq(#said, 0)
end)

check.run("a small ring of the host's: he is still in it", function()
	radius = 200
	local ring = find(Vector(1000, 0, -12288), who(900, 0, -12288), FLATGRASS); check.eq(ring ~= nil and off(ring, 900, 0) <= 152, true); check.eq(ring.r, 200)
	radius = 500
end)

check.run("the ring of a boss's own size, whatever the host's setting; none named = the setting", function()
	boxes = { { -9000, -9000, -10, 9000, 9000, 0 } }
	for _, set in ipairs({ 500, 3000 }) do
		radius = set
		check.near(KH2Sora.RingFind(Vector(100, 0, 0), who(0, 0, 0), 275.6).r, 275.6, 1e-9); check.eq(KH2Sora.RingFind(Vector(100, 0, 0), who(0, 0, 0)).r, set)
	end
	radius = 500
end)

-- seen while filming Axel: he looked 276 to 600 u ahead, the small ring lay there and he stood outside it: "Nobody can fight the boss here"
check.run("the caller stands in the ring however far ahead he looks (sv_boss.lua: up to 600 u), in a small, a normal and a huge one of the host's", function()
	local map = { { -9000, -9000, -10, 9000, 9000, 0 } }
	for _, r in ipairs({ 200, 275.6, 500, 3000 }) do
		radius = r
		for d = 0, 600, 25 do
			for _, a in ipairs({ 0, 0.7, 2.5, 4 }) do
				boxes, said = map, {}
				local ring = KH2Sora.RingFind(Vector(40 + d * math.cos(a), -30 + d * math.sin(a), 0), who(40, -30, 0))
				check.eq(ring ~= nil and off(ring, 40, -30) <= r, true, ("r %g, %g u ahead: %s"):format(r, d, ring and off(ring, 40, -30) or "none")); check.eq(#said, 0)
				if d < r then check.near(ring.x, 40 + d * math.cos(a), 1e-9, "where he asked"); check.near(ring.y, -30 + d * math.sin(a), 1e-9)
				elseif d > r then check.near(off(ring, 40, -30), r - 48, 1e-6); check.near((ring.y + 30) * math.cos(a), (ring.x - 40) * math.sin(a), 1e-6, "in the direction he looks") end
			end
		end
	end
	radius = 500
	for _, n in ipairs({ 1, 4, 8 }) do -- each of n calls, all look at one place
		for _, d in ipairs({ 100, 270, 400, 600 }) do
			for i = 1, n do
				local a = 2 * math.pi * i / n
				local p = who(d * math.cos(a), d * math.sin(a), 0)
				local ring = KH2Sora.RingFind(Vector(0, 0, 0), p, 275.6)
				check.eq(ring.r, 275.6); check.eq(off(ring, p:GetPos().x, p:GetPos().y) <= 275.6, true, ("caller %d of %d, %d u ahead"):format(i, n, d))
			end
		end
	end
	local ring = KH2Sora.RingFind(Vector(550, 0, 0), who(0, 0, 0, false), 275.6); check.eq(ring.x, 550, "one who does not fight: where he asked")
end)

check.run("a boss with a ring of his own: its middle at most 100 u from the caller, where he looks; not free there = the next place that has him in it", function()
	local open = { { -9000, -9000, -10, 9000, 9000, 0 } }
	for d = 0, 600, 25 do
		for _, a in ipairs({ 0, 0.7, 2.5, 4 }) do
			boxes = open
			local ring = KH2Sora.RingFind(Vector(40 + d * math.cos(a), -30 + d * math.sin(a), 0), who(40, -30, 0), 275.6)
			local k = math.min(d, 100)
			check.near(ring.x, 40 + k * math.cos(a), 1e-6, d .. " u ahead"); check.near(ring.y, -30 + k * math.sin(a), 1e-6)
		end
	end
	for _, d in ipairs({ 100, 250, 550 }) do -- a wall 200 u ahead of him, he looks at it or past it
		boxes, logs = { open[1], { 200, -9000, 0, 220, 9000, 400 } }, {}
		local ring = KH2Sora.RingFind(Vector(d, 0, 0), who(0, 0, 0), 275.6)
		check.eq(ring ~= nil and ring.x <= 200 - 275.6 and off(ring, 0, 0) <= 275.6 - 48, true, "before the wall, he is in it"); check.eq(logs[#logs]:find("moved=") ~= nil, true)
	end
end)

-- mistake hunt, in 1.3.0: his own lines ask the map alone, so he stood 100 u under the plates
check.run("on Twilight Town's ground, which is an entity high over the plain floor, a boss can be called; on props over it he cannot", function()
	local piece = {}
	KH2Sora.MapGround(piece)
	local function town(t) t.town = true return t end
	local plain, high = { -4096, -4096, -20, 4096, 4096, -4 }, town({ 6000, -3000, 700, 12000, 3000, 716 })
	local ring = find(Vector(9000, 0, 716), who(9000, 0, 716), { plain, high })
	check.eq(ring ~= nil, true, table.concat(logs)) check.eq(ring.z, 716) check.eq(#said, 0)
	check.eq(find(Vector(0, 0, 60), who(0, 0, 60), { plain, town({ -3000, -3000, 0, 3000, 3000, 60 }) }) ~= nil, true, "the stage in the Sandlot")
	local props = { 6000, -3000, 850, 12000, 3000, 860, prop = true }
	check.eq(find(Vector(9000, 0, 860), who(9000, 0, 860), { plain, high, props }), nil) check.eq(logs[1]:find("^BOSS ring refused props") ~= nil, true)
	for i = #KH2Sora.mapGround, 1, -1 do KH2Sora.mapGround[i] = nil end
end)

check.run("a floor of props over the ground: refused with one line that says why; the map's own floor, and plates lying on it, are good", function()
	local ground, line = { -9000, -9000, -10, 9000, 9000, 0 }, "This floor is not the map's own (props, for example): the boss would fall through it. Spawn him on the map's ground."
	local function plates(z, half) return { -half, -half, z - 4, half, half, z, prop = true } end
	for _, half in ipairs({ 300, 600, 2000 }) do
		boxes, logs, said = { ground, plates(100, half) }, {}, {}
		check.eq(KH2Sora.RingFind(Vector(0, 0, 100), who(0, 0, 100), 275.6), nil, "half " .. half)
		check.eq(#said, 1); check.eq(said[1], line); check.eq(#logs, 1); check.eq(logs[1]:find("^BOSS ring refused props") ~= nil, true)
	end
	boxes = { ground, { -9000, 0, 96, 9000, 9000, 100, prop = true }, { -9000, -9000, 0, 9000, 0, 100 } } -- half of it is the map's
	local ring = KH2Sora.RingFind(Vector(0, -100, 100), who(0, -100, 100), 275.6); check.eq(ring ~= nil and ring.y <= -275 and ring.z == 100, true, "beside it, on the map's part")
	boxes, said = { ground, plates(4, 600) }, {}
	ring = KH2Sora.RingFind(Vector(0, 0, 4), who(0, 0, 4), 275.6); check.eq(ring ~= nil and ring.x == 0, true); check.eq(#said, 0)
	boxes = { ground, plates(300, 600) } -- a roof of props over him
	check.eq(KH2Sora.RingFind(Vector(0, 0, 0), who(0, 0, 0), 275.6) ~= nil, true)
end)

-- who is put out of the ring
local now = 0
_G.CurTime = function() return now end
local GROUND = { -9000, -9000, -10, 9000, 9000, 0 }
local function body(x, y, z)
	local p = who(x, y, z or 0)
	p.pos = Vector(x, y, z or 0)
	p.GetPos = function(s) return s.pos end
	p.SetPos = function(s, v) s.pos = v end
	p.OBBMins, p.OBBMaxs = function() return Vector(-16, -16, 0) end, function() return Vector(16, 16, 72) end
	return p
end
local function put(map, p, toward) boxes, logs, traces = map, {}, 0; local r = { x = 0, y = 0, z = 0, r = 500 }; return KH2Sora.RingPushOut(r, p, toward), r end
local function deg(p) return math.deg(math.atan2(p.pos.y, p.pos.x)) end

check.run("put out: straight, on open ground; somebody in the air stays as high", function()
	local p = body(300, 0); check.eq(put({ GROUND }, p), true); check.eq(p.pos.x, 516); check.eq(p.pos.y, 0); check.eq(p.pos.z, 0)
	p = body(300, 0, 90); put({ GROUND }, p); check.eq(p.pos.x, 516); check.eq(p.pos.z, 90)
	check.eq(put({ GROUND }, body(600, 0)), false, "not inside")
end)

check.run("put out: never behind a thin wall while another side is open", function()
	local p = body(300, 0); put({ GROUND, { 505, -120, 0, 509, 120, 300 } }, p)
	check.eq(p.pos.x < 505, true, "x " .. p.pos.x); check.eq(math.abs(deg(p)) < 46, true, "the nearest open side: " .. deg(p)); check.eq(off({ x = 0, y = 0 }, p.pos.x, p.pos.y) > 500, true)
end)

check.run("put out: never over a ledge; a step like the ring's own is a floor, and he stands on it", function()
	local p = body(300, 0); put({ { -9000, -9000, -10, 505, 9000, 0 }, { -9000, -9000, -900, 9000, 9000, -890 } }, p)
	check.eq(p.pos.x < 522, true, "x " .. p.pos.x); check.eq(math.abs(p.pos.y) > 100, true)
	p = body(300, 0); put({ GROUND, { 498, -9000, 0, 9000, 9000, 12 } }, p); check.eq(p.pos.x, 516); check.eq(p.pos.z >= 12 and p.pos.z < 14, true, "z " .. p.pos.z)
end)

check.run("put out: walls all round: a floor behind them; no floor anywhere: he stays, asked again only now and then", function()
	local walls = { GROUND }
	for i = 0, 127 do local x, y = 505 * math.cos(i * math.pi / 64), 505 * math.sin(i * math.pi / 64); walls[#walls + 1] = { x - 14, y - 14, 0, x + 14, y + 14, 300 } end
	local p = body(300, 0); check.eq(put(walls, p), true); check.eq(p.pos.x > 516, true)
	p = body(300, 0)
	local ok, ring = put({ { -350, -350, -10, 350, 350, 0 } }, p); check.eq(ok, false); check.eq(p.pos.x, 300); check.eq(#logs, 1)
	traces = 0; now = now + 0.1; check.eq(KH2Sora.RingPushOut(ring, p), false); check.eq(traces, 0)
	boxes = { GROUND }; now = now + 1; check.eq(KH2Sora.RingPushOut(ring, p), true); check.eq(p.pos.x, 516)
end)

check.run("put out: the boss and other bodies between are no wall", function()
	local real, asked = util.TraceHull, nil
	util.TraceHull = function(t) if type(t.filter) == "function" then asked = t.filter end return real(t) end
	put({ GROUND }, body(300, 0)); util.TraceHull = real
	local function e(o) return { IsPlayer = function() return o == "player" end, IsNPC = function() return o == "npc" end, kh2sora_boss = o == "boss" or nil } end
	check.eq(asked(e("player")), false); check.eq(asked(e("npc")), false); check.eq(asked(e("boss")), false); check.eq(asked(e("prop")), true)
end)

check.run("put out toward a duel's other one, from across the ring: beside him, not in him", function()
	local a, b = body(300, 0), body(-300, 20)
	put({ GROUND }, a); local at = a.pos
	put({ GROUND, { at.x - 16, at.y - 16, 0, at.x + 16, at.y + 16, 72 } }, b, at)
	local d = off(at, b.pos.x, b.pos.y)
	check.eq(d >= 32 and d < 250, true, "apart " .. d); check.eq(off({ x = 0, y = 0 }, b.pos.x, b.pos.y) > 500, true)
end)
