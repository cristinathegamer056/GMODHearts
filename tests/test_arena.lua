-- core/arena.lua: when the glass platform is seen, how it comes, its mesh (D-BOSS-97)
local check = require("lib.check")
local Arena = require("kh2sora.core.arena")
local ArenaData = require("kh2sora.core.arenadata")

check.run("only a fighter with a known ring, the winner's scene and a beaten one see it", function()
	-- when: a fighter with a ring; also in his end scene and while he lies beaten
	local function want(o, k, v)
		local t = { setting = true, ring = true, fighter = true }
		for a, b in pairs(o or {}) do t[a] = b end
		if k then t[k] = v end
		return Arena.want(t)
	end
	check.eq(want(), true)
	check.eq(want({ setting = false }), false, "the setting, in the same frame")
	check.eq(want({ ring = false }), false, "no ring known (joined in the middle)")
	check.eq(want({ fighter = false }), false, "a watcher, a fighter who is out, a boss that is gone: the map")
	check.eq(want({ fighter = false, scene = true }), true, "he won: until his end scene is white")
	check.eq(want({ fighter = false, down = true }), true, "beaten: until GMod's death")
	check.eq(want({ fighter = false, down = true, setting = false }), false)
end)
check.run("the map goes black, then the glass lights up", function()
	-- how it comes: the map goes black first, then the glass lights up
	local b, g = Arena.fade(100, 100)
	check.eq(b, 0) check.eq(g, 0)
	b, g = Arena.fade(100 + Arena.BLACK, 100)
	check.eq(b, 1) check.eq(g, 0)
	b, g = Arena.fade(101.5, 100)
	check.eq(b, 1) check.eq(g, 1)
	b, g = Arena.fade(99, 100) -- the server's time is a little ahead
	check.eq(b, 0) check.eq(g, 0)
	b, g = Arena.fade(5000, 0) -- no start known
	check.eq(b, 1) check.eq(g, 1)
end)
check.run("the mesh: its rim exactly, a slope, 40 cm at most, no hole, the table's own way round", function()
	-- the mesh: reaches its rim exactly, follows a slope, at most 40 cm off, laid as arenadata.lua says
	local E = { r = 1250, glow = { r = 1320 } }
	local R, G = 510, 510 * 1320 / 1250
	local slope = function(x) return x * 0.01 end
	local all, glow, low = Arena.mesh(R, G, slope)
	local band, glass = 72 * 6, {} -- the last corners: down to the tower's top
	for i, v in ipairs(all) do if i <= #all - band then glass[i] = v else check.near(math.sqrt(v.x * v.x + v.y * v.y), R, 1e-6) check.eq(v.z >= low - 1, true) end end
	check.near(low, -R * 0.01, 1e-6)
	check.eq(#glass % 3, 0) check.eq(#glow % 3, 0)
	local far, farG = 0, 0
	local K = ArenaData.scale(E, 500)
	for _, v in ipairs(glass) do
		far = math.max(far, math.sqrt(v.x * v.x + v.y * v.y))
		check.near(v.z, v.x * 0.01, 1e-6)
		local lx, _, lz = v.y / K, 0, v.x / K -- GMod's axes back to KH2's: gmod(x, up, z) = z, x, up
		local u, w = ArenaData.uv(E, lx, lz)
		check.near(v.u, u, 1e-6) check.near(v.v, w, 1e-6)
	end
	for _, v in ipairs(glow) do farG = math.max(farG, math.sqrt(v.x * v.x + v.y * v.y)) check.near(v.u, 0.5 + v.y / (2 * G), 1e-6) end
	check.near(far, R, 1e-6) check.near(farG, G, 1e-6)
	local area = 0
	for i = 1, #glass, 3 do
		local a, c, d = glass[i], glass[i + 1], glass[i + 2]
		area = area + math.abs((c.x - a.x) * (d.y - a.y) - (d.x - a.x) * (c.y - a.y)) / 2
	end
	check.eq(area > 0.998 * math.pi * R * R, true, "no hole")
	for i, v in ipairs((Arena.mesh(R, G, function() return -500 end))) do if i <= #glass then check.near(v.z, -Arena.OFF, 1e-6) end end
	for i, v in ipairs((Arena.mesh(R, G, function() return nil end))) do if i <= #glass then check.eq(v.z, 0) end end -- no ground there: the ring's own height
end)
check.run("clouds drawn near are the same picture", function()
	-- the clouds nearer, but the same picture: a point and its place lie on one line from the eye
	local tx, ty, tz, s = Arena.near(100, 200, 300, 10, 20, 30)
	local px, py, pz = 9000, -400, 700
	local qx, qy, qz = px * s + tx, py * s + ty, pz * s + tz
	local dx, dy, dz = 10 + px - 100, 20 + py - 200, 30 + pz - 300
	check.near((qx - 100) / dx, s, 1e-9) check.near((qy - 200) / dy, s, 1e-9) check.near((qz - 300) / dz, s, 1e-9)
end)

-- a room's layers (Data Axel): a square of 8 m in two triangles, and a line over it that ends elsewhere
local K = 1 / 2.54
local function tri(up, ...)
	local t = {}
	for _, p in ipairs({ ... }) do for _, v in ipairs({ p[1], up, p[2], p[1] / 100, p[2] / 100, 128, 64, 32, 200 }) do t[#t + 1] = v end end
	return t
end
local SQUARE = tri(0, { -400, -400 }, { 400, -400 }, { -400, 400 }, { 400, -400 }, { 400, 400 }, { -400, 400 })
local LINE = tri(0.2, { -390, 13 }, { 377, 31 }, { 377, 60 })
local function area(t)
	local s = 0
	for i = 1, #t, 3 do local a, b, c = t[i], t[i + 1], t[i + 2] s = s + math.abs((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) / 2 end
	return s
end
check.run("a room's layer on flat ground: as it is, KH2's size, its own colours; the ceiling never asks for the ground", function()
	for _, h in ipairs({ 0, 3 }) do
		local t = Arena.lay(SQUARE, K, function() return h end)
		check.eq(#t, 6)
		check.near(t[1].x, -400 * K, 1e-9) check.near(t[2].y, 400 * K, 1e-9) check.near(t[1].z, h, 1e-9) -- x = forward, y = left
		check.eq(t[1].u, -4) check.eq(t[1].r, 128) check.eq(t[1].g, 64) check.eq(t[1].b, 32) check.eq(t[1].a, 200)
	end
	for _, v in ipairs((Arena.lay(SQUARE, K, function() return nil end))) do check.eq(v.z, 0) end
	local up = Arena.lay(tri(1000, { 0, 0 }, { 100, 0 }, { 0, 100 }), K, nil)
	check.eq(#up, 3) check.near(up[1].z, 1000 * K, 1e-9)
end)
check.run("a room's floor goes with the ground, 40 cm at most, whole, its picture in place", function()
	local ground = function(x, y) return 0.03 * x - 0.02 * y end
	local t = Arena.lay(SQUARE, K, ground)
	check.near(area(t), (800 * K) ^ 2, 1e-3, "no hole, nothing twice")
	for _, v in ipairs(t) do check.near(v.z, ground(v.x, v.y), 1e-6) check.near(v.v, v.x / K / 100, 1e-6) check.near(v.u, v.y / K / 100, 1e-6) check.near(v.a, 200, 1e-9) end
	local far = 0
	for _, v in ipairs(Arena.lay(SQUARE, K, function(x) return x end)) do far = math.max(far, math.abs(v.z)) end
	check.near(far * 2.54, 40, 1e-6)
end)
check.run("what lies outside the ring does not bend the floor; flat or not is told", function()
	local R, asked = 100, 0
	local outside = function(x, y) asked = math.max(asked, math.sqrt(x * x + y * y)) return x * x + y * y > (R + 0.01) ^ 2 and 15 or 0 end
	local t, flat = Arena.lay(SQUARE, K, outside, nil, R)
	check.eq(flat, true) check.eq(asked <= R + 0.001, true) check.eq(#t, 6)
	check.eq(select(2, Arena.lay(SQUARE, K, outside)), false, "(without the ring it would)")
	check.eq(select(2, Arena.lay(SQUARE, K, nil)), true)
	check.eq(select(4, Arena.mesh(510, 540, function() return 2 end)), true) check.eq(select(4, Arena.mesh(510, 540, function(x) return x * 0.01 end)), false)
end)
check.run("all layers of a room lie on one surface, also on rough ground: no line sinks into the floor", function()
	local rough = function(x, y) return 6 * math.sin(x / 40) * math.cos(y / 55) end
	local floor, line = Arena.lay(SQUARE, K, rough), Arena.lay(LINE, K, rough)
	check.near(area(line), 766.99 * 29 / 2 * K * K, 5)
	local function under(x, y)
		for i = 1, #floor, 3 do
			local a, b, c = floor[i], floor[i + 1], floor[i + 2]
			local d = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
			if math.abs(d) > 1e-9 then
				local s, t = ((x - a.x) * (c.y - a.y) - (c.x - a.x) * (y - a.y)) / d, ((b.x - a.x) * (y - a.y) - (x - a.x) * (b.y - a.y)) / d
				if s >= -1e-7 and t >= -1e-7 and s + t <= 1 + 1e-7 then return a.z + s * (b.z - a.z) + t * (c.z - a.z) end
			end
		end
	end
	for i = 1, #line, 3 do
		local a, b, c = line[i], line[i + 1], line[i + 2]
		local x, y, z = (a.x + b.x + c.x) / 3, (a.y + b.y + c.y) / 3, (a.z + b.z + c.z) / 3
		check.near(z - under(x, y), 0.2 * K, 1e-6)
	end
end)
check.run("a fan: its place turns with the room, itself clockwise seen from below", function()
	local x, y, z, deg = Arena.fan({ 600, 1039, 0 }, math.pi / 120, K, 0, 60)
	check.near(x, 0, 1e-9) check.near(y, 600 * K, 1e-9) check.near(z, 1039 * K, 1e-9) check.near(deg, 90, 1e-9)
	x, y, z, deg = Arena.fan({ 600, 1039, 0 }, math.pi / 120, K, 90, 240) check.near(x, -600 * K, 1e-9) check.near(y, 0, 1e-9) check.near(deg, 90, 1e-9)
	-- GMod's yaw grows from forward (x) to left (y): seen from above against the clock, so from below with it, as in KH2 (video, 163 s)
end)
check.run("how bright a room's picture comes out", function()
	check.eq(Arena.gain(255 / 128), 255 / 128) check.near(Arena.gain(0.5) ^ 2.2, 0.5, 1e-9) check.eq(Arena.gain(0), 0)
end)

check.run("a rock that stands by the floor goes up and down with the ground under each of its corners, uncut", function()
	local g = Arena.surface(function(x) return x / 10 end, 200, 100)
	local tri = { 0, 254, 254, 0, 0, 1, 2, 3, 4, 0, 0, 25.4, 0, 0, 1, 2, 3, 4, 0, 0, 2540, 0.5, 1, 1, 2, 3, 4 } -- (left, up, ahead)
	local t = Arena.raise(tri, 1 / 2.54, g)
	check.eq(#t, 3); check.near(t[1].z, 100 + g.z(100, 0), 1e-9); check.near(t[2].z, g.z(10, 0), 1e-9); check.near(t[3].z, g.z(1000, 0), 1e-9, "past the ring as at its edge")
	check.near(t[1].x, 100, 1e-9); check.eq(t[3].u, 0.5); check.eq(t[1].a, 4)
	local flat = Arena.surface(function() return 3 end, 200, 100); check.near(Arena.raise(tri, 1 / 2.54, flat)[2].z, 3, 1e-9)
end)

-- KH2's see-through spot (D-BOSS-388)
check.run("a pillar stands before Sora: its middle at his height is nearer to the camera; higher or lower than it, its own middle counts", function()
	check.eq(Arena.spotUp(120, 0, 600), 120); check.eq(Arena.spotUp(700, 0, 600), 300); check.eq(Arena.spotUp(-1, 0, 600), 300); check.eq(Arena.spotUp(600, 0, 600), 600)
end)
check.run("the see-through spot: 4:3 of the screen's middle is 512 x 416, 1.6 times 200 cm of his height, and its height comes from his place ACROSS the screen, as in KH2", function()
	-- he stands in the middle, 200 cm of him are 104 of KH2's 416 lines: s = 166.4
	local x, y, rx, ry = Arena.spot(960, 700, 960, 430, 1920, 1080)
	check.near(x, 960, 1e-6); check.near(rx, 166.4 / 2 * 1440 / 512, 1e-6); check.near(ry, 166.4 / 2 * 1080 / 416, 1e-6)
	check.near(y, (256 - 48 + 166.4 / 4) * 1080 / 416, 1e-6)
	local x2, y2 = Arena.spot(960 + 281.25, 700, 960 + 281.25, 430, 1920, 1080) -- 100 of 512 to the right: 100 lines lower
	check.near(x2 - x, 281.25, 1e-6); check.near(y2 - y, 100 * 1080 / 416, 1e-6)
	local _, y3 = Arena.spot(960, 300, 960, 30, 1920, 1080); check.near(y3, y, 1e-6, "how high he is on the screen does not matter")
	check.eq(Arena.spot(960, 430, 960, 430, 1920, 1080), nil); check.eq(Arena.spot(960, 0 / 0, 960, 430, 1920, 1080), nil)
	-- FOOTAGE cr 1.20 (1056 x 594 of the picture): fitted middle 561, 430, half height 208, by eye his place across 560
	local _, fy = Arena.spot(560, 470, 560, 470 - 208 * 2 / 1.6, 1056, 594); check.near(fy, 430, 6)
end)
check.run("the spot's rim: half through in the middle, less and less outwards, nothing at its end", function()
	local s = Arena.SPOT
	check.eq(s[1][1], 0); check.near(s[1][2], 0.5, 1e-9); check.eq(s[#s][2], 0)
	for i = 2, #s do check.eq(s[i][1] > s[i - 1][1] and s[i][2] <= s[i - 1][2], true) end
end)
check.run("a layer of several pillars is cut into one list each: every triangle to the nearest", function()
	local function tri(l, a) local t = {} for i = 0, 2 do for _, v in ipairs({ l + i, 50 * i, a, 0, 0, 1, 2, 3, 4 }) do t[#t + 1] = v end end return t end
	local all = {} for _, q in ipairs({ { 900, 0 }, { 0, 900 }, { 880, 10 }, { 0, -900 } }) do for _, v in ipairs(tri(q[1], q[2])) do all[#all + 1] = v end end
	local got = Arena.split(all, { { 900, 0, 0, 600 }, { 0, 900, 0, 600 }, { 0, -900, 0, 600 }, { -900, 0, 0, 600 } })
	check.eq(#got[1], 54); check.eq(#got[2], 27); check.eq(#got[3], 27); check.eq(#got[4], 0); check.eq(got[1][28], 880); check.eq(got[3][3], -900)
end)
