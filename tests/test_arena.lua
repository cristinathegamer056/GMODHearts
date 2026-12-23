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
