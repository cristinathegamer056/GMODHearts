-- core/townarena.lua: the hidden arena's numbers (D-TOWN-24).
local check = require("lib.check")
local H, Town, Ring = require("kh2sora.core.townarena"), require("kh2sora.core.town"), require("kh2sora.core.ring")
local BossGen, Units = require("kh2sora.core.bossgen"), require("kh2sora.core.units")
local BIGGEST = 3000 -- kh2sora_boss_ring's most (autorun/kh2sora_init.lua)

check.run("the floor lies inside the map's box, over every area's place, and is large enough for the biggest ring a host can set, for the way out of it, and for the farthest leap of a boss", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")) local src = f:read("*a") f:close()
	check.eq(src:match('CreateConVar%("kh2sora_boss_ring".-, 200, (%d+)%)'), tostring(BIGGEST))
	check.eq(H.HALF >= BIGGEST + 4 * Ring.PUSH + 96, true, "who is put out of the ring, and sv_boss.lua's MARGIN")
	for _, cm in pairs(BossGen.LEAP) do check.eq(H.HALF >= Units.khcm_to_u(cm), true) end
	check.eq(H.HALF + H.SIDE < 16000 and H.TOP + 2900 < H.CEIL, true, "air for his highest jump (27 m = 1063 u) and more")
	for _, a in ipairs(Town.AREAS) do if a.at then check.eq(a.at[3] + 3000 < H.LOW, true, a.id) end end -- (what each reaches up to: probed on the player's own tables, 3256 the most)
	check.eq(H.AREA > #Town.AREAS and H.AREA < 256, true, "its number is no area's and goes in 8 bits")
	check.eq(H.inside(0, 0, H.TOP), true) check.eq(H.inside(-H.HALF, H.HALF, H.TOP), true) check.eq(H.inside(0, 0, 3300), false) check.eq(H.inside(9000, 0, H.TOP), false) check.eq(H.inside(0, 0, 0), false)
	check.eq(H.under(H.TOP - 60), true) check.eq(H.under(H.TOP), false)
end)

check.run("one flat floor without a hole, open upwards, few enough faces for one piece", function()
	local faces, area = H.faces(), 0
	check.eq(#faces <= Town.MOST, true) check.eq(Town.check({ v = 1, key = "x", body = faces, entries = { { 0, 0, 0, 0, 0 } } }), true)
	local soup = Town.soup({ body = faces }, "body")
	for x = -H.HALF + 7, H.HALF, 97 do for y = -H.HALF + 5, H.HALF, 101 do
		local t, _, _, _, nz = Town.ray(soup, x, y, 50, 0, 0, -100, true)
		check.near(t, 0.5, 1e-9) check.eq(nz, 1)
	end end
end)

check.run("where they stand: the caller before the middle, eight and more beside him, no two in each other, all in the ring and looking to its middle", function()
	for _, r in ipairs({ 200, 275.6, 500, 3000 }) do
		local ring, all = { x = 10, y = -20, z = 5, r = r }, {}
		for i = 1, 9 do
			local s = H.seat(ring, i)
			check.eq(Ring.inside(ring, s), true) check.eq(s.z, 5)
			local a = math.rad(s.yaw)
			local d = math.sqrt((s.x - 10) ^ 2 + (s.y + 20) ^ 2)
			check.near(s.x + d * math.cos(a), 10, 1e-6) check.near(s.y + d * math.sin(a), -20, 1e-6)
			check.eq(s.yaw >= -180 and s.yaw <= 180, true)
			for _, o in ipairs(all) do check.eq(math.max(math.abs(o.x - s.x), math.abs(o.y - s.y)) >= 33, true, "r " .. r .. " seat " .. i) end
			all[i] = s
		end
		check.near(all[1].yaw, 0, 1e-9)
	end
end)

check.run("other spots on the floor, when things are parked in its middle: each ring and the way out of it lies on it; none for the largest ring", function()
	for _, r in ipairs({ 200, 275.6, 500, 1500 }) do
		local l = H.spots(r) check.eq(#l, 9) check.eq(l[1][1], 0) check.eq(l[1][2], 0)
		for _, s in ipairs(l) do check.eq(math.max(math.abs(s[1]), math.abs(s[2])) + r + 4 * Ring.PUSH + 96 <= H.HALF, true) end
	end
	check.eq(#H.spots(3000), 1) check.eq(H.lies(H.TOP + 1), true) check.eq(H.lies(H.TOP + 100), false)
end)

check.run("who is near, and when the way home begins", function()
	check.eq(H.near(500, 300, 400, 200, 200), true) check.eq(H.near(500, 300, 401, 0, 200), false) check.eq(H.near(500, 0, 0, 201, 200), false) check.eq(H.near(500, 0, 0, -201, 200), false)
	check.eq(H.homeward(546, 577, 0.5), false) check.eq(H.homeward(547, 577, 0.5), true)
end)
