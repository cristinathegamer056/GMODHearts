-- core/arenashadow.lua and the floor under a shadow (core/arena.lua surface, patch): D-BOSS-200
local check = require("lib.check")
local S = require("kh2sora.core.arenashadow")
local Arena = require("kh2sora.core.arena")
local cm = 1 / 2.54

check.run("half of the floor's light; less with the height, none from 3 m; less from 16 m from the eye, none from 20 m", function()
	check.eq(S.strength(0, 100), 0.5) check.near(S.strength(150 * cm, 100), 0.25, 1e-9) check.near(S.strength(300 * cm, 100), 0, 1e-9) check.eq(S.strength(900, 100), 0)
	check.eq(S.strength(-5, 100), 0.5, "a step below the floor's height")
	check.near(S.strength(0, 1600 * cm), 0.5, 1e-9) check.near(S.strength(0, 1800 * cm), 0.25, 1e-9) check.near(S.strength(0, 2000 * cm), 0, 1e-9)
	check.near(S.strength(150 * cm, 1800 * cm), 0.125, 1e-9)
end)
check.run("the town: the area's own number of 128 makes it weaker (footage of the Sandlot: three quarters of the light are left)", function()
	check.near(S.strength(0, 100, 65 / 128), 0.2539, 1e-4) check.near(S.strength(150 * cm, 1800 * cm, 40 / 128), 0.125 * 40 / 128, 1e-9) check.eq(S.strength(0, 100, 1), 0.5)
	local seen = {}
	for i = 1, 32 do
		local x, y = S.tile(i, 128, S.TOWN) local a, b = S.tile(i, 64, S.TOWN) check.eq(a - x, 32) check.eq(b - y, 32)
		check.eq(x >= 8 and y >= 8 and x + 128 + 8 <= S.PAGE and y + 128 + 8 <= S.PAGE, true) check.eq(seen[x .. " " .. y], nil) seen[x .. " " .. y] = true
	end
	check.eq(S.TOWN - 128 >= 2 * 2 * S.STEP, true, "nobody's edge gets into the next picture")
end)
check.run("the height: his feet; held high by a capture: his hips", function()
	check.eq(S.lift(10, 43, 10), 0) check.eq(S.lift(60, 93, 10), 50) check.eq(S.lift(10, 20, 10), 0, "he kneels") check.eq(S.lift(10, 155, 10), 100) check.eq(S.lift(10, nil, 10), 0)
end)
check.run("how sharp: as KH2's own pictures; every one has its own place on the page", function()
	check.eq(S.px("fighter"), 128) check.eq(S.px("roxas"), 128) check.eq(S.px("axel"), 64) check.eq(S.px("weapon"), 64) check.eq(S.px("dusk"), 64) check.eq(S.px("soldier"), 64)
	local seen = {}
	for i = 1, S.MAX do
		local ax, ay = S.tile(i, 64)
		local x, y = S.tile(i, 128)
		check.eq(ax - x, 32, "in the middle of its tile") check.eq(ay - y, 32)
		check.eq(x >= 0 and y >= 0 and x + S.px("fighter") <= S.PAGE and y + S.px("fighter") <= S.PAGE, true)
		check.eq(seen[x .. " " .. y], nil) seen[x .. " " .. y] = true
	end
	local sum = 0 for _, w in ipairs(S.SOFT) do sum = sum + w end
	check.eq(sum, 255, "a whole shadow stays whole") check.eq(S.px("fighter") + 2 * 2 * S.STEP <= S.TILE, true, "nobody's edge gets into the next picture")
	check.eq(S.MAX >= 8 + 1 + 2, true, "eight fighters, the boss, his two Keyblades")
end)
check.run("what flies off him gets into the picture whole; what he holds changes nothing", function()
	local function box(...) local x, y, h = S.box(...) return ("%.0f %.0f %.0f"):format(x, y, h) end
	check.eq(box("fighter"), "0 0 76") check.eq(box("axel", {}), "0 0 76") check.eq(box("weapon"), "0 0 60")
	check.eq(box("fighter", { { 40, -45 } }), "0 0 76", "in his hand")
	check.eq(box("fighter", { { 268, 0 } }), "158 0 234", "6.8 m ahead: Burst Frontier") check.eq(box("axel", { { 0, 160 }, { -160, 0 } }), "-80 80 205")
	for _, p in ipairs({ { 268, 0 }, { -100, 190 }, { 51, 0 } }) do
		local x, y, h = S.box("fighter", { p })
		check.eq(math.abs(-76 - x) <= h and math.abs(76 - x) <= h and math.abs(-76 - y) <= h and math.abs(76 - y) <= h, true, "him")
		-- his bones are the last picture's: at 30 a second the blade is up to 74 u on by now (Burst Frontier, GFR 49 to 51 of capture 252), and points anywhere
		for a = 0, 350, 10 do
			for b = 0, 350, 10 do
				local qx = p[1] + 74 * math.cos(math.rad(a)) + 51.5 * math.cos(math.rad(b)) -- (51.5: the longest Keyblade from its grip on)
				local qy = p[2] + 74 * math.sin(math.rad(a)) + 51.5 * math.sin(math.rad(b))
				if math.abs(qx - x) > h + 0.51 or math.abs(qy - y) > h + 0.51 then error(("the blade is cut: %.0f %.0f, way %d, blade %d"):format(p[1], p[2], a, b)) end
			end
		end
	end
end)
local function patch(g, x, y, half) -- as a list
	local t = {}
	Arena.patch(g, x, y, half, function(a, b, z, u, v) t[#t + 1] = { x = a, y = b, z = z, u = u, v = v } end)
	check.eq(#t, 3 * Arena.patchSize(g, x, y, half), "as many triangles as were said before")
	return t
end
check.run("as much of the page as is in use: every tile up to n is in it whole", function()
	local function used(n) local w, h = S.used(n) return w .. " " .. h end
	check.eq(used(1), "256 256") check.eq(used(2), "512 256") check.eq(used(4), "1024 256") check.eq(used(5), "1024 512") check.eq(used(9), "1024 768") check.eq(used(S.MAX), "1024 1024")
	for n = 1, S.MAX do local w, h = S.used(n) for i = 1, n do
		local x, y = S.tile(i, S.TILE) check.eq(x + S.TILE <= w and y + S.TILE <= h, true)
	end end
end)
check.run("the floor's square under him: its picture as seen from above, forward up, left on the left", function()
	local g = Arena.surface(function() return 3 end, 200)
	local t = patch(g, 50, -20, 76)
	check.eq(g.flat, true) check.eq(#t, 6)
	for _, v in ipairs(t) do
		check.eq(v.z, 3)
		check.near(v.v, 0.5 - (v.x - 50) / 152, 1e-9) check.near(v.u, 0.5 - (v.y + 20) / 152, 1e-9)
	end
end)
check.run("on uneven ground it is the floor's own triangles: all of the picture, no holes; what is more shows nothing", function()
	local kinds = { { "fighter", 76 }, { "axel", 76 }, { "weapon", 60 }, { "fighter", 238 }, { "axel", 194 } }
	local function ramp(x) return 0.02 * x end
	local function step(x) return x > 40 and 8 or 0 end
	local function rough(x, y) return 6 * math.sin(x / 40) * math.cos(y / 55) end
	for _, ground in ipairs({ ramp, step, rough }) do
		local g = Arena.surface(ground, 600, 510)
		check.eq(g.flat, false)
		for _, at in ipairs({ { 33, 47 }, { 0, 0 }, { -64, 32 }, { -210.5, 101.25 } }) do for _, kind in ipairs(kinds) do
			local x, y, half = at[1], at[2], kind[2]
			local t, area, x0, x1, y0, y1 = patch(g, x, y, half), 0, 1e9, -1e9, 1e9, -1e9
			for i = 1, #t, 3 do
				local a, b, c = t[i], t[i + 1], t[i + 2]
				local two = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
				check.eq(two > 0, true, "seen from above") area = area + two / 2
				-- the triangle's middle too: it lies in one plane of the floor
				check.near((a.z + b.z + c.z) / 3, g.z((a.x + b.x + c.x) / 3, (a.y + b.y + c.y) / 3), 1e-6)
			end
			local over = 0
			for _, v in ipairs(t) do
				check.near(v.z, g.z(v.x, v.y), 1e-6)
				check.near(v.v, 0.5 - (v.x - x) / (2 * half), 1e-9) check.near(v.u, 0.5 - (v.y - y) / (2 * half), 1e-9)
				x0, x1, y0, y1 = math.min(x0, v.x), math.max(x1, v.x), math.min(y0, v.y), math.max(y1, v.y)
				over = math.max(over, -v.u, v.u - 1, -v.v, v.v - 1)
			end
			check.near(area, (x1 - x0) * (y1 - y0), 1e-3, "no hole, nothing twice")
			check.eq(x0 <= x - half and x1 >= x + half and y0 <= y - half and y1 >= y + half, true, "all of the picture")
			local px = S.px(kind[1])
			check.eq(over * px + 2 * S.STEP + 1 < (S.TILE - px) / 2, true, "it never gets out of its own tile")
		end end
	end
	check.eq(Arena.patchSize(Arena.surface(ramp, 100), 5000, 0, 76), 0, "beside the floor")
end)
check.run("nine casters on uneven ground: next to no garbage, a few thousand corners", function()
	local g, sum, corners = Arena.surface(function(x) return 0.02 * x end, 600, 510), 0, 0
	local function put(x, y, z, u, v) sum = sum + x + y + z + u + v corners = corners + 1 end
	local function picture(k)
		for i = 1, 9 do
			local x, half = i * 40 - 200 + k * 0.37, i == 1 and 238 or i == 2 and 194 or 76
			Arena.patchSize(g, x, 30, half) Arena.patch(g, x, 30, half, put)
		end
	end
	for k = 1, 200 do picture(k) end -- (warm)
	collectgarbage() collectgarbage("stop")
	local kb, t0 = collectgarbage("count"), os.clock()
	corners = 0
	for k = 1, 200 do picture(k) end
	local ms = (os.clock() - t0) * 1000 / 200
	kb = (collectgarbage("count") - kb) / 200
	collectgarbage("restart")
	print(("     nine casters: %d corners, %.3f ms, %.2f KB a picture"):format(corners / 200, ms, kb))
	check.eq(kb < 1, true, kb .. " KB") check.eq(corners / 200 < 5000, true, corners / 200)
end)
check.run("the ground between the net's corners", function()
	local rough = function(x, y) return 6 * math.sin(x / 40) * math.cos(y / 55) end
	local g = Arena.surface(rough, 300, 276)
	for _, p in ipairs({ { 64, 96 }, { -32, 0 } }) do check.near(g.z(p[1], p[2]), rough(p[1], p[2]), 1e-9) end
	check.eq(type(g.z(5000, -5000)), "number", "far outside: the edge's")
end)
check.run("a room's layers and the shadows lie on one surface", function()
	local rough = function(x, y) return 6 * math.sin(x / 40) * math.cos(y / 55) end
	local tri = { -200, 0, -200, 0, 0, 128, 128, 128, 255, 200, 0, -200, 0, 0, 128, 128, 128, 255, -200, 0, 200, 0, 0, 128, 128, 128, 255 }
	local g = Arena.surface(rough, 300)
	local a, b = Arena.lay(tri, cm, rough), Arena.lay(tri, cm, g)
	check.eq(#a, #b) for i = 1, #a do check.near(a[i].z, b[i].z, 1e-9) check.near(a[i].z, g.z(a[i].x, a[i].y), 1e-6) end
end)
check.run("D-BOSS-684: in the scenes round Xigbar's fight the shadow lies on every floor that is there; outside of all, or without them: one", function()
	local box = { -100, -100, 100, -100, 100, 100, -100, 100 }
	local back = { -100, 100, 100, 100, 100, -100, -100, -100 }
	local far = { 500, 500, 600, 500, 600, 600 }
	local shapes = { [0] = { floor = { far, box } }, { floor = { box, back } }, { floor = { far } }, {}, { floor = { back } } }
	check.eq(S.floors(shapes, 0, 50), 3, "once a shape, whichever way round a piece goes") check.eq(S.floors(shapes, 590, 520), 2) check.eq(S.floors(shapes, 900, 0), 1) check.eq(S.floors(nil, 0, 0), 1)
end)
