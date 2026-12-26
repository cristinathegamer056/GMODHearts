-- core/townday.lua: another day's ground comes up where somebody or something stands. On the made-up room of lib/town_room.lua, its stage 35 u high.
local check = require("lib.check")
local Room = require("lib.town_room")
local Town = require("kh2sora.core.town")
local Day = require("kh2sora.core.townday")
local NORMAL, STAGE = Room.room(), Room.room({ key = "tt05", high = 35 }) -- (the stage: x and y from -200 to 200, over the bench too)

local function box(x, y, z, half, tall, o)
	local b = { lo = { x - half, y - half, z }, hi = { x + half, y + half, z + tall } }
	for k, v in pairs(o or {}) do b[k] = v end
	return b
end
local function man(x, y, z) return box(x, y, z or 0, 16, 72, { person = true }) end
local function crate(x, y, z, o) return box(x, y, z or 0, 10, 20, o) end
local function settle(list, was, now) return Day.settle(was or NORMAL, now or STAGE, list) end
local function up(r) return r and (r.away and "away" or r.up) end

check.run("what is new between two days: the stage's faces alone, whatever their place in the list", function()
	local new, gone = Day.fresh(NORMAL, STAGE), Day.fresh(STAGE, NORMAL)
	check.eq(#new, 5); check.eq(#gone, 0)
	local turned = Room.room(); table.insert(turned.body, 1, table.remove(turned.body)); check.eq(#Day.fresh(NORMAL, turned), 0)
	check.eq(#Day.fresh(NORMAL, NORMAL), 0)
end)

check.run("under the stage: players and things are put on top, 1 u over it; who stands elsewhere is not touched", function()
	local r = settle({ man(0, 0), man(-190, 100), crate(-50, -50), man(400, 0), crate(-400, 300), man(0, 0, 36), man(-60, 60, 300) })
	check.eq(up(r[1]), 36); check.eq(up(r[2]), 36, "at its edge"); check.eq(up(r[3]), 36, "wholly inside: no face of it touches the crate")
	for i = 4, 7 do check.eq(r[i], nil, i .. ": free") end
end)

check.run("half in the stage's side: up onto it if his middle is over it, else a step aside; a thing goes up either way", function()
	local r = settle({ man(-190, 0), man(-210, 0), crate(-205, 0), man(205, 210) })
	check.eq(up(r[1]), 36); check.eq(r[2].x, -8); check.eq(r[2].y, 0); check.eq(up(r[2]), nil); check.eq(up(r[3]), 36); check.eq(r[4].x == 0 or r[4].y == 0, true)
	check.eq(settle({ man(-216, 0) })[1], nil, "he only touches it")
end)

check.run("in a wall or a new house: no way up, so away; a wall that stood there before is nobody's concern", function()
	local house = Room.room({ high = 280 })
	local r = settle({ man(0, 0), crate(0, 0), man(400, 0) }, NORMAL, house)
	check.eq(up(r[1]), "away"); check.eq(up(r[2]), "away"); check.eq(r[3], nil)
	r = settle({ man(-205, 0) }, Room.room(), house); check.eq(r[1].x, -16, "never to the other side of the new wall")
	check.eq(settle({ crate(-600, 300), man(180, 0) }, NORMAL, Room.room())[1], nil); check.eq(settle({ man(180, 0) }, NORMAL, NORMAL)[1], nil)
end)

check.run("nobody ends inside anything: every place on the square, in both directions, is free of the new ground", function()
	local list = {}
	for x = -580, 580, 29 do for y = -580, 580, 29 do list[#list + 1] = man(x, y) end end
	local free = function(b, dz)
		local lo, hi = { b.lo[1] + 2, b.lo[2] + 2, b.lo[3] + dz + 0.5 }, { b.hi[1] - 2, b.hi[2] - 2, b.hi[3] + dz }
		for _, f in ipairs(STAGE.body) do if Town.reaches(f, lo, hi) then return false end end
		return true
	end
	for i, r in pairs(settle(list)) do
		local b, x, y = list[i], r.x or 0, r.y or 0
		check.eq(r.away, nil, "nobody has to go far")
		check.eq(free(man(b.lo[1] + 16 + x, b.lo[2] + 16 + y), r.up or 0), true, i .. " " .. b.lo[1] .. "," .. b.lo[2])
	end
	local n = 0
	for i, b in ipairs(list) do if math.abs(b.lo[1] + 16) < 200 and math.abs(b.lo[2] + 16) < 200 then n = n + 1; check.eq(up(settle(list)[i]), 36) if n > 5 then break end end end
end)

check.run("what is tied together goes as one; what stands on a lifted thing goes with it, a tower too", function()
	local r = settle({ crate(-190, 0, 0, { group = 1 }), crate(-300, 0, 0, { group = 1 }), crate(-300, 50, 0, { group = 2 }) })
	check.eq(up(r[1]), 36); check.eq(up(r[2]), 36, "its other end outside the stage"); check.eq(r[3], nil)
	r = settle({ crate(0, 0), box(0, 0, 20, 10, 20), man(0, 0, 40), box(0, 0, 200, 10, 20) })
	for i = 1, 3 do check.eq(up(r[i]), 36, i) end
	check.eq(r[4], nil, "one that hangs high over them")
	r = settle({ box(0, 0, 0, 40, 60), box(0, 0, 80, 40, 10) }) -- (a frozen thing 20 u over it: only as far as it must)
	check.eq(up(r[1]), 36); check.eq(up(r[2]), 16)
end)

check.run("back on the normal day: nobody is moved; what lay on the stage is woken, nothing else", function()
	local r = settle({ man(0, 0, 35), crate(0, 100, 35), crate(400, 0), crate(-50, 0, 300) }, STAGE, NORMAL)
	check.eq(r[1].up, nil); check.eq(r[2].up, nil); check.eq(r[2].loose, true)
	check.eq(r[3], nil); check.eq(r[4], nil)
end)

check.run("a thing on the ground with a hair of it under: no lift (measures of the engine are not exact)", function()
	check.eq(settle({ crate(400, 0, -1), man(400, 0, -0.5) })[1], nil)
	check.eq(settle({ man(0, 0, 34) })[1], nil, "already on it, 1 u low")
end)

check.run("many things: a square full of them is done at once", function()
	local list = {}
	for i = 1, 1000 do list[i] = crate(-590 + (i * 37) % 1180, -590 + (i * 91) % 1180, (i % 4) * 20) end
	local t0 = os.clock(); settle(list); check.eq(os.clock() - t0 < 1, true)
end)

check.run("a player's own two days (KH2SORA_TOWN_GEN)", function()
	local dir = os.getenv("KH2SORA_TOWN_GEN")
	if not dir then return print("SKIP no KH2SORA_TOWN_GEN") end
	local a, b = dofile(dir .. "/town_tt04.lua"), dofile(dir .. "/town_tt05.lua")
	for _, way in ipairs({ { a, b }, { b, a } }) do
		local was, now = way[1], way[2]
		local soup, all, list = Town.soup(was, "body"), Town.soup(now, "body"), {}
		local lo, hi = Town.box(was)
		for x = lo[1], hi[1], 24 do
			for y = lo[2], hi[2], 24 do
				local d, _, _, _, nz = Town.ray(soup, x, y, 200, 0, 0, -400)
				if d and nz > 0.9 then
					local z, ok = 200 - 400 * d, true
					for _, f in ipairs(was.body) do ok = ok and not Town.reaches(f, { x - 16, y - 16, z + 2 }, { x + 16, y + 16, z + 72 }) end
					if ok then list[#list + 1] = man(x, y, z) end
				end
			end
		end
		local t0, n, aside, away = os.clock(), 0, 0, 0
		local r = Day.settle(was, now, list)
		local ms = (os.clock() - t0) * 1000
		for i, p in ipairs(list) do
			local w = r[i] or {}
			if w.away then away = away + 1 else
				if w.up then n = n + 1 elseif w.x then aside = aside + 1 end
				local z = p.lo[3] + (w.up or 0)
				p = man(p.lo[1] + 16 + (w.x or 0), p.lo[2] + 16 + (w.y or 0))
				for _, f in ipairs(now.body) do
					check.eq(Town.reaches(f, { p.lo[1] + 2, p.lo[2] + 2, z + 2 }, { p.hi[1] - 2, p.hi[2] - 2, z + 71 }), false, ("%s: at %.0f %.0f %.0f"):format(now.key, p.lo[1] + 16, p.lo[2] + 16, z))
				end
				check.eq(Town.ray(all, p.lo[1] + 16, p.lo[2] + 16, z + 2, 0, 0, -400) ~= nil, true, "ground under him")
			end
		end
		print(("%s: %d places, %d lifted, %d a step aside, %d away, %.0f ms"):format(now.key, #list, n, aside, away, ms))
	end
end)
