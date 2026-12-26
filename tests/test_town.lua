-- core/town.lua: a table of ground checked, cut into pieces, asked with rays, places to stand. On a made-up room (lib/town_room.lua).
local check = require("lib.check")
local Town = require("kh2sora.core.town")
local Room = require("lib.town_room")
local room = Room.room

local function face(f) return table.concat(f, " ") end
local function refused(name, t, pat)
	local ok, why = Town.check(t)
	check.eq(ok, nil, name)
	check.eq(type(why) == "string" and why:find(pat) ~= nil, true, name .. ": " .. tostring(why))
end

check.run("the areas are data: a place, days, one map", function()
	check.eq(Town.MAP, "gm_twilight_town"); check.eq(Town.FLOOR, -4)
	check.eq(Town.AREAS[1].id, "sandlot"); check.eq(Town.AREAS[1].days[1], "tt04"); check.eq(Town.AREAS[1].days[2], "tt05")
	check.eq(Town.MOST >= 1 and Town.MOST % 1 == 0, true)
	local GenLoad = require("kh2sora.core.genload")
	local ids = {}
	for _, a in ipairs(Town.AREAS) do
		for _, k in ipairs(a.days) do check.eq(GenLoad.map_only(Town.rel(k)), true, "GenLoad leaves it to the town: " .. k) end
		if a.by then check.eq(ids[a.by], true, "the row it hangs on stands above it") check.eq(a.at, nil) else for i = 1, 3 do check.eq(a.at[i] % 1, 0, "a whole place") end end
		ids[a.id] = true
	end
end)

check.run("every area the builder knows has one row, by the same name; nothing but the Sandlot has a second day or a wall round its doors", function()
	local f = assert(io.open("builder/town/areas.py", "rb"))
	local src = f:read("*a")
	f:close()
	local names, days, n = {}, {}, 0
	for num, name in src:gmatch("\n    _tt%((%d+), \"([^\"]+)\"") do names[("tt%02d"):format(num)] = name n = n + 1 end
	check.eq(n >= 15, true)
	for _, a in ipairs(Town.AREAS) do
		check.eq(#a.days, a.id == "sandlot" and 2 or 1) check.eq(a.part, nil, a.id .. ": KH2's doors lead there")
		check.eq(a.name, names[a.days[1]], a.id)
		for _, k in ipairs(a.days) do check.eq(names[k] ~= nil and not days[k], true, k) days[k] = true end
	end
	for k in pairs(names) do check.eq(days[k], true, k .. " has a place") end
	-- the Mysterious Tower plays a pair of its own, all nine rooms; everywhere else it is the town's
	local tower = {}
	for _, a in ipairs(Town.AREAS) do check.eq(a.music, a.name:find("^Tower") and "mt" or nil, a.id) if a.music then tower[#tower + 1] = a.days[1] end end
	local own = 0 for _, name in pairs(names) do if name:find("^Tower") then own = own + 1 end end
	check.eq(own, 9) check.eq(#tower, own, "each of the builder's rooms of the Tower")
end)

check.run("every area but the Sandlot stands beside the plain floor, inside the map's box", function()
	for i, a in ipairs(Town.AREAS) do
		if i > 1 and a.at then
			check.eq(math.max(math.abs(a.at[1]), math.abs(a.at[2])) > 4096, true, a.id) check.eq(math.max(math.abs(a.at[1]), math.abs(a.at[2])) < 16000, true, a.id)
			check.eq(a.at[3] >= 0 and a.at[3] <= 1000, true, a.id)
		end
	end
end)

check.run("an area by what a developer types: its id, its name, KH2's number, a beginning that only one has", function()
	local rows = { { id = "sandlot", name = "Sandlot", days = { "tt04", "tt05" } }, { id = "stop", name = "Sunset Station", days = { "tt11" } }, { id = "hill", name = "Sunset Hill", days = { "tt12" } }, { id = "sun", name = "The Moon", days = { "tt99" } } }
	local function find(s) return Town.find(s, rows) end
	check.eq(find("sandlot"), 1) check.eq(find("Sunset Hill"), 3) check.eq(find("sunsethill"), 3) check.eq(find("SUNSET ST"), 2) check.eq(find("tt11"), 2) check.eq(find("11"), 2) check.eq(find("tt05"), 1) check.eq(find("5"), 1)
	check.eq(find("sun"), 4, "an id comes first") check.eq(find("sunset"), nil, "two begin so") check.eq(find(""), nil) check.eq(find(nil), nil) check.eq(find("%"), nil) check.eq(find("the moo"), 4) check.eq(find("hil"), 3)
	for i, a in ipairs(Town.AREAS) do check.eq(Town.find(a.id), i) check.eq(Town.find(a.name), i) check.eq(Town.find(a.days[1]), i) end
end)

check.run("check: a whole table passes, a broken one is refused with the reason", function()
	check.eq(Town.check(room()), true)
	refused("nothing", nil, "not a table")
	local t = room(); t.v = 2; refused("version", t, "version")
	t = room(); t.key = nil; refused("no key", t, "key")
	check.eq(Town.check(room(), "tt04"), true); check.eq(Town.check(room(), "tt05"), nil, "another day's ground under this name")
	check.eq(select(2, Town.check(room(), "tt05")), "the ground of tt04")
	t = room(); t.body = {}; refused("no faces", t, "no ground")
	t = room(); t.body = nil; refused("no body", t, "no ground")
	t = room(); t.body[3] = { "g", 0, 0, 0 / 0, 1, 0, 0, 1, 1, 0 }; refused("nan", t, "body 3")
	t = room(); t.body[3] = { "g", 0, 0, 1 / 0, 1, 0, 0, 1, 1, 0 }; refused("inf", t, "body 3")
	t = room(); t.body[4] = { "g", 0, 0, 0, Town.FAR + 1, 0, 0, 1, 1, 0 }; refused("outside its box", t, "body 4")
	t = room(); t.body[5] = { "g", 0, 0, 0, 1, 0, 0 }; refused("two corners", t, "body 5")
	t = room(); t.body[6] = { "q", 0, 0, 0, 1, 0, 0, 1, 1, 0 }; refused("a kind we do not know", t, "body 6")
	t = room(); t.attack[2] = { "w", 0, 0, 0, 1, 0, "0", 1, 1, 0 }; refused("a text for a number", t, "attack 2")
	t = room(); t.camera[1] = { 0, 1 }; refused("camera", t, "camera 1")
	t = room(); t.entries = {}; refused("no way in", t, "entries")
	t = room(); t.entries[2] = { 0, 1, 2, 3 }; refused("half an entry", t, "entries 2")
	t = room(); t.exits[1][2] = 0 / 0; refused("exit", t, "exits 1")
	t = room(); t.exits[1][9] = 2; check.eq(Town.check(t), true, "the entry it leads to"); t.exits[1][9] = "2"; refused("its entry is a text", t, "exits 1")
	t = room(); t.light = nil; check.eq(Town.check(t), true, "an area without a light part stands")
end)

check.run("pieces: at most `most` faces, every face once, whole places, each face in its piece's box, the same every time", function()
	for _, most in ipairs({ 1, 7, 50, 1000 }) do
		local t = room()
		local want, n = {}, 0
		for _, f in ipairs(t.body) do want[face(f)] = (want[face(f)] or 0) + 1; n = n + 1 end
		local ps = Town.pieces(t, most)
		check.eq(#ps >= math.ceil(n / most), true, "enough pieces for " .. most)
		if most == 50 then check.eq(#ps, math.ceil(n / most), "and no more than needed") end
		for _, p in ipairs(ps) do
			check.eq(#p.faces >= 1 and #p.faces <= most, true, #p.faces .. " faces")
			for a = 1, 3 do check.eq(p.at[a] % 1, 0) end
			for _, f in ipairs(p.faces) do
				local w = { f[1] }
				for k = 2, #f do
					local a = (k - 2) % 3 + 1
					check.eq(f[k] >= p.lo[a] and f[k] <= p.hi[a], true, "in its box")
					w[k] = f[k] + p.at[a]
				end
				w = face(w)
				check.eq(want[w] ~= nil and want[w] > 0, true, "a face of the table, once")
				want[w] = want[w] - 1; n = n - 1
			end
		end
		check.eq(n, 0, "all of them")
		local again = Town.pieces(room(), most)
		check.eq(#again, #ps)
		for i, p in ipairs(ps) do
			for a = 1, 3 do check.eq(again[i].at[a], p.at[a]) end
			for j, f in ipairs(p.faces) do check.eq(face(again[i].faces[j]), face(f), "server and client cut alike") end
		end
	end
end)

check.run("triangles: counterclockwise as the table has them; one without a size is left out", function()
	local q = { "g", 0, 0, 0, 10, 0, 0, 10, 10, 0, 0, 10, 0 }
	local v = Town.triangles({ q })
	check.eq(#v, 6)
	for i = 1, 6, 3 do
		local a, b, c = v[i], v[i + 1], v[i + 2]
		check.eq((b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1]) > 0, true, "seen from above")
	end
	check.eq(#Town.triangles({ { "g", 0, 0, 0, 10, 0, 0, 20, 0, 0 } }), 0, "a line is no triangle")
	check.eq(#Town.triangles({ { "g", 0, 0, 0, 10, 0, 0, 20, 0, 0, 0, 10, 0 } }), 3, "half of a bad one stays")
end)

check.run("ray: hits from both sides, on the line between two triangles and two faces, and nothing beside", function()
	local s = Town.soup(room(), "body")
	local t, kind, _, _, nz = Town.ray(s, 50, 30, 100, 0, 0, -200)
	check.near(t, 0.5, 1e-9); check.eq(kind, "g"); check.near(nz, 1, 1e-9)
	for i = 0, 20 do -- a tile's diagonal ; the seam between two tiles ; a corner of four
		check.near(Town.ray(s, 10 * i, 10 * i, 100, 0, 0, -200), 0.5, 1e-9, "on the diagonal")
		check.near(Town.ray(s, 200, 7 * i - 400, 100, 0, 0, -200), 0.5, 1e-9, "on the seam")
	end
	check.near(Town.ray(s, 200, 200, 100, 0, 0, -200), 0.5, 1e-9, "on a corner")
	check.near(Town.ray(s, 50, 30, -100, 0, 0, 200), 0.5, 1e-9, "from below")
	check.eq(Town.ray(s, 50, 30, 100, 0, 0, -99), nil, "too short")
	check.eq(Town.ray(s, 5000, 0, 100, 0, 0, -200), nil, "beside")
	local d, k = Town.ray(s, 0, 100, 40, 1200, 0, 0)
	check.near(d, 0.5, 1e-9); check.eq(k, "x", "the wall that closes the exit")
	check.near(Town.ray(s, 240, 0, 100, 0, 0, -100), 0.82, 1e-9, "the nearest: the bench before the ground")
	check.near(Town.ray(Town.soup(room(), "camera"), 0, 0, 10, -1200, 0, 0), 0.5, 1e-9, "a camera face has its flags first")
	check.eq(Town.soup(room(), "light").n, 1, "a light face: the number of its colour first")
	local old = room(); old.light = { { 1, 2, -600, -600, 0, 0, -600, 0, 0, 0, 0 } }
	check.eq(Town.check(old), true, "a build from before has two numbers there"); check.eq(Town.soup(old, "light").n, 1); check.eq(Town.soup(old, "light")[1], -600)
	local bare = room(); bare.light = nil
	check.eq(Town.soup(bare, "light").n, 0, "a part that is not there is empty")
end)

local function apart(a, b) return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y)) end
local function stands(t, p)
	local s = Town.soup(t, "body")
	for _, c in ipairs({ { 0, 0 }, { 15.9, 15.9 }, { -15.9, 15.9 }, { 15.9, -15.9 }, { -15.9, -15.9 } }) do
		local d = Town.ray(s, p.x + c[1], p.y + c[2], p.z + 40, 0, 0, -80)
		check.near(d and 40 - 80 * d, 0, 0.01, "on the ground")
	end
	check.eq(math.abs(p.x) <= Room.HALF - 16 and math.abs(p.y) <= Room.HALF - 16, true, "not in a wall")
	local b = Room.BENCH
	check.eq(p.x + 16 <= b[1] or p.x - 16 >= b[3] or p.y + 16 <= b[2] or p.y - 16 >= b[4], true, "not half on the bench")
end

check.run("eight at once: KH2's entries first, one of each way in, then places beside them; none in another or in a wall", function()
	local t = room()
	local p = Town.spots(t, 8)
	check.eq(#p, 8)
	check.eq(p[1].x, -500); check.eq(p[1].yaw, 0); check.eq(p[2].x, 500); check.eq(p[2].yaw, 180); check.eq(p[3].y, 500); check.eq(p[3].yaw, 270)
	for i, a in ipairs(p) do
		stands(t, a)
		for j = 1, i - 1 do check.eq(apart(a, p[j]) >= 32, true, "a body's width apart: " .. i .. " and " .. j) end
	end
	check.eq(p[4].yaw == 0 or p[4].yaw == 180 or p[4].yaw == 270, true, "he looks where the entry looks")
end)

check.run("twenty and a hundred players: more places while there are any, then they repeat, no error", function()
	local p = Town.spots(room(), 20)
	check.eq(#p, 20)
	-- a cell of 100 x 100 with one way in: room for a few only
	local small, q = room({ bench = false }), nil
	small.entries = { { 0, 0, 0, 0, 90 } }
	for _, w in ipairs({ { 50, -50, 50, 50 }, { 50, 50, -50, 50 }, { -50, 50, -50, -50 }, { -50, -50, 50, -50 } }) do
		small.body[#small.body + 1] = { "w", w[1], w[2], 0, w[3], w[4], 0, w[3], w[4], 90, w[1], w[2], 90 }
	end
	q = Town.spots(small, 20)
	check.eq(#q, 20)
	for i, a in ipairs(q) do check.eq(math.abs(a.x) <= 34 and math.abs(a.y) <= 34, true, "nobody behind the wall: " .. i) end
	check.eq(q[1].x, 0); check.eq(#Town.spots(small, 0), 0)
	small.entries = { { 0, -45, 0, 0, 90 } } -- no way in with room for a body, and nothing beside it from there
	small.body[#small.body + 1] = { "w", -28, -50, 0, -28, 50, 0, -28, 50, 90, -28, -50, 90 }
	check.eq(Town.spots(small, 2)[1].x, -45, "then the entry itself: better than no place")
end)

check.run("a room so small that places a step apart are few (Roxas's): closer ones too, but nobody in another", function()
	local t = room({ bench = false })
	t.body = { { "g", -60, -60, 0, 60, -60, 0, 60, 60, 0, -60, 60, 0 } }
	for _, w in ipairs({ { 60, -60, 60, 60 }, { 60, 60, -60, 60 }, { -60, 60, -60, -60 }, { -60, -60, 60, -60 } }) do t.body[#t.body + 1] = { "w", w[1], w[2], 0, w[3], w[4], 0, w[3], w[4], 90, w[1], w[2], 90 } end
	t.entries = { { 0, 0, 0, 0, 90 } }
	local own = {}
	for _, a in ipairs(Town.spots(t, 9)) do own[a.x .. " " .. a.y] = a end
	local n = 0 for _, a in pairs(own) do n = n + 1 for _, b in pairs(own) do check.eq(a == b or math.max(math.abs(a.x - b.x), math.abs(a.y - b.y)) >= 33, true) end end
	check.eq(n, 9)
end)

check.run("an area that is all stairs: places on the slope too, but only where the flat ones do not do; a step or an edge is none", function()
	local t = room({ bench = false })
	-- a ramp of 100 x 400 between two walls, rising by half; at its foot a landing of 100 x 60, all else away
	t.body = { { "g", -60, -50, 0, 0, -50, 0, 0, 50, 0, -60, 50, 0 }, { "s", 0, -50, 0, 400, -50, 200, 400, 50, 200, 0, 50, 0 }, { "w", -60, -50, 0, 400, -50, 0, 400, -50, 300, -60, -50, 300 }, { "w", 400, 50, 0, -60, 50, 0, -60, 50, 300, 400, 50, 300 } }
	t.entries = { { 0, -30, 0, 0, 0 } }
	local own, n = {}, 0
	for i, a in ipairs(Town.spots(t, 6)) do
		check.eq(own[a.x] == nil, true, "one of its own: " .. i) own[a.x] = true
		if a.x >= 16 then check.near(a.z, (a.x + 16) / 2, 0.01, "on the highest ground under his body") n = n + 1 end
	end
	check.eq(n >= 5, true)
	for _, a in ipairs(Town.spots(room(), 40)) do check.eq(a.z == 0 or a.z == Room.BENCH[5], true, "a room with enough of it keeps to the flat") end
end)

check.run("a stage where the entry looks: the places keep off its edge", function()
	local t = room({ bench = false, high = 35 })
	for _, a in ipairs(Town.spots(t, 60)) do
		local on = math.abs(a.x) <= 184 and math.abs(a.y) <= 184
		local off = math.abs(a.x) >= 216 or math.abs(a.y) >= 216
		check.eq(on or off, true, a.x .. " " .. a.y)
	end
end)

check.run("pick: the first free place; the nearest free one; all taken: the one with the most room", function()
	local spots = { { x = 0, y = 0, z = 0 }, { x = 48, y = 0, z = 0 }, { x = 96, y = 0, z = 0 } }
	check.eq(Town.pick(spots, {}), spots[1])
	check.eq(Town.pick(spots, { { x = 5, y = 5, z = 0 } }), spots[2], "passed over")
	check.eq(Town.pick(spots, { { x = 5, y = 5, z = 200 } }), spots[1], "somebody high over it does not count")
	check.eq(Town.pick(spots, {}, { x = 90, y = 0, z = 0 }), spots[3], "the nearest")
	check.eq(Town.pick(spots, { { x = 96, y = 0, z = 0 } }, { x = 90, y = 0, z = 0 }), spots[2])
	check.eq(Town.pick(spots, { { x = 0, y = 0, z = 0 }, { x = 48, y = 0, z = 0 }, { x = 76, y = 0, z = 0 } }), spots[3])
	check.eq(Town.pick(spots, {}, nil, function(s) return s == spots[3] end), spots[3], "a prop on the others")
	check.eq(Town.pick({}, {}), nil)
	check.eq(select(2, Town.pick(spots, {})), true) check.eq(select(2, Town.pick({ spots[1] }, { spots[1] })), false, "it is not free") check.eq(select(2, Town.pick(spots, {}, nil, function() return false end)), false)
end)

check.run("fell: 300 under the lowest place or 1,000 beside the box; a high jump is no fall", function()
	local lo, hi = Town.box(room())
	check.eq(lo[1], -600); check.eq(lo[3], 0); check.eq(hi[3], 300)
	check.eq(Town.fell(lo, hi, 0, 0, -299), false); check.eq(Town.fell(lo, hi, 0, 0, -301), true)
	check.eq(Town.fell(lo, hi, 1599, 0, 0), false); check.eq(Town.fell(lo, hi, 1601, 0, 0), true); check.eq(Town.fell(lo, hi, 0, -1601, 0), true)
	check.eq(Town.fell(lo, hi, 0, 0, 5000), false)
end)

check.run("the owner's line: what is missing and what to do, for a server and for a PC", function()
	check.eq(Town.no_ground(true):find("server") ~= nil and Town.no_ground(true):find("Setup") ~= nil, true)
	check.eq(Town.no_ground(false):find("PC") ~= nil and Town.no_ground(false):find("Setup") ~= nil, true)
end)

-- ---- attack and camera walls (Task 10)
local function same(a, b, what) -- two answers of Town.ray
	for i = 1, 5 do check.eq(a[i], b[i], what .. ", value " .. i) end
end
check.run("the grid's answer is the plain ray's: 2,000 rays in a made-up room, from either side and from the open side", function()
	math.randomseed(10)
	local t = room({ high = 40 })
	t.body[#t.body + 1] = { "w", -900, 256, 0, 900, 256, 0, 900, 256, 90 } -- (along a line of the grid, and out of the room)
	local plain, grid = Town.soup(t, "body"), Town.grid(Town.soup(t, "body"), 256)
	check.eq(grid.n, plain.n)
	local hits = 0
	local function r(n) return (math.random() * 2 - 1) * n end
	for i = 1, 2000 do
		local x, y, z, dx, dy, dz = r(700), r(700), 140 + r(180), r(1500), r(1500), r(400)
		if i % 5 == 0 then x, y = math.floor(x / 128) * 128, math.floor(y / 128) * 128 end -- from a line between squares
		if i % 7 == 0 then dx = 0 end
		if i % 11 == 0 then dy = 0 end
		for _, front in ipairs({ false, true }) do
			local a, b = { Town.ray(plain, x, y, z, dx, dy, dz, front) }, { Town.ray(grid, x, y, z, dx, dy, dz, front) }
			same(b, a, string.format("ray %d %g,%g,%g + %g,%g,%g", i, x, y, z, dx, dy, dz))
			if a[1] then hits = hits + 1 end
		end
	end
	check.eq(hits > 1000, true, "rays that meet something: " .. hits)
	check.eq(Town.ray(Town.grid(Town.soup({}, "body"), 256), 0, 0, 0, 10, 10, 10), nil, "no faces")
	check.eq(Town.ray(grid, 0 / 0, 0, 0, 1, 1, 1), nil, "a place that is none ends") check.eq(Town.ray(grid, 0, 0, 50, 1e12, 0, 0) ~= nil, true, "a very long way")
end)

check.run("the grid asks only the squares on the way", function()
	local s = Town.grid(Town.soup(room(), "body"), 256)
	local asked = {}
	for k, l in pairs(s.grid) do s.grid[k] = setmetatable({}, { __index = function(_, i) asked[k] = true return l[i] end, __len = function() return #l end }) s.count[k] = #l end
	Town.ray(s, 10, 10, 50, 100, 0, 0)
	local n, all = 0, 0
	for _ in pairs(asked) do n = n + 1 end
	for _ in pairs(s.grid) do all = all + 1 end
	check.eq(n, 1, "one square of " .. all) check.eq(all >= 16, true)
end)

check.run("from the open side only (KH2: EXE): a face met from its back lets the ray on", function()
	local s = Town.soup({ w = { { "w", 100, -50, 0, 100, -50, 100, 100, 50, 100, 100, 50, 0 }, { "x", 200, -50, 0, 200, 50, 0, 200, 50, 100, 200, -50, 100 } } }, "w")
	local open = select(3, Town.ray(s, 0, 0, 50, 150, 0, 0)) -- which way the first one looks
	check.eq(open, -1, "the test's own first face looks at the start")
	local t, kind = Town.ray(s, 0, 0, 50, 400, 0, 0, true)
	check.eq(t, 0.25) check.eq(kind, "w")
	t, kind = Town.ray(s, 400, 0, 50, -400, 0, 0, true) -- from the other side: the second is open to it
	check.eq(t, 0.5) check.eq(kind, "x")
	t, kind = Town.ray(s, 150, 0, 50, 100, 0, 0, true)
	check.eq(t, nil, "out through its back")
	check.eq((Town.ray(s, 150, 0, 50, 100, 0, 0)), 0.5, "asked as before: either side")
end)

check.run("an attack passes a wall that only bodies meet and hits the house behind it; the camera has walls of its own", function()
	local t = room()
	for i = #t.attack, 1, -1 do if t.attack[i][1] == "x" then table.remove(t.attack, i) end end
	t.attack[#t.attack + 1] = { "w", 700, 200, 0, 700, 0, 0, 700, 0, 300, 700, 200, 300 }
	t.camera = { { 0x3F0, 500, 200, 0, 500, 0, 0, 500, 0, 300, 500, 200, 300 } }
	local function at(set) local d, kind = Town.ray(Town.grid(Town.soup(t, set), 256), 0, 100, 50, 1000, 0, 0, true) return d, kind end
	for i = 1, 16 do check.eq(Town.ray(Town.soup(room({ bench = false }), "body"), 10, 10, 50, 900 * math.cos(i), 900 * math.sin(i), 0, true) ~= nil, true, "the made-up room is open to its inside") end
	local d, kind = at("body") check.near(d, 0.6, 1e-9) check.eq(kind, "x")
	d, kind = at("attack") check.near(d, 0.7, 1e-9) check.eq(kind, "w")
	d, kind = at("camera") check.near(d, 0.5, 1e-9) check.eq(kind, 0x3F0)
end)

check.run("a camera face's flags and a light face's number are numbers, or the table is refused", function()
	for _, set in ipairs({ "camera", "light" }) do
		for name, v in pairs({ word = "x", none = false, nan = 0 / 0, inf = math.huge, list = {} }) do
			local t = room(); t[set][1][1] = v
			local ok, why = Town.check(t)
			check.eq(ok, nil, set .. " " .. name); check.eq(why:find("^" .. set .. " 1 ") ~= nil, true, why)
		end
	end
	local t = room(); t.camera[1][1] = 0x803F1; check.eq(Town.check(t), true, "flags are larger than any place")
	t = room(); t.light = { { 1, "x", -600, -600, 0, 0, -600, 0, 0, 0, 0 } }; check.eq(Town.check(t), nil, "the second one of an older light face")
end)

-- a picture's table in parts: each number in the place of a list of numbers is that list's own number
local function cut()
	local head = { v = 1, key = "aa", sum = "abc", parts = 3, layers = { { tris = 1 }, { tris = 2 }, { tris = 4 } }, sky = { { tris = 3 } }, objects = { models = { { lists = { { tris = 5 } } } } }, glow = { on = true, lists = { { tris = 6 } } } }
	local parts = { { { 3, { 31, 32 } }, { 1, { 11 } } }, { { 1, { 12, 13 } }, { 2, { 21 } } }, { { 4, { 41 } }, { 5, { 51 } }, { 6, { 61 } } } }
	for i, p in ipairs(parts) do parts[i] = { v = 1, key = "aa", sum = "abc", part = i, tris = p } end
	return head, parts
end
check.run("a picture's table in parts: whole again, a rest after each part; in one piece: as it is", function()
	local head, parts = cut()
	local rests = 0
	local t = assert(Town.whole(head, function(i) check.eq(rests, i - 1, "one after the other") return parts[i] end, function() rests = rests + 1 end))
	local function l(x) return table.concat(x.tris, " ") end
	check.eq(l(t.layers[1]), "11 12 13", "a list cut in two") check.eq(l(t.layers[2]), "21") check.eq(l(t.layers[3]), "41") check.eq(l(t.sky[1]), "31 32") check.eq(l(t.objects.models[1].lists[1]), "51") check.eq(l(t.glow.lists[1]), "61", "the lamps") check.eq(t.glow.on, true) check.eq(rests, 3)
	local one = { v = 1, key = "aa", layers = { { tris = { 1 } } } }
	check.eq(Town.whole(one, function() error("asked for a part") end, error), one)
end)
check.run("which frame of a picture is there now", function()
	local f = { { "a", 10 }, { "b", 6 }, { "c", 4 } }
	check.eq(Town.film(f), 20)
	for gfr, want in pairs({ [0] = 1, [9.99] = 1, [10] = 2, [16] = 3, [19.99] = 3, [20] = 1, [2000000 + 12] = 2 }) do check.eq(Town.frame(f, 20, gfr), want, gfr) end
	for _, bad in ipairs({ {}, "x", { { "a", -1 } }, { { "a", math.huge } }, { { "a", 0 / 0 } }, { { "a", 1 }, 5 } }) do check.eq(Town.film(bad), nil) end
end)
check.run("a part that is not there, of another build or of another area, a list nobody has: nil and why", function()
	local function bad(change, what)
		local head, parts = cut()
		change(head, parts)
		local t, why = Town.whole(head, function(i) return parts[i] end, function() end)
		check.eq(t, nil, what) check.eq(why:find(what, 1, true) ~= nil, true, why)
	end
	bad(function(_, p) p[2] = nil end, "part 2 of 3") bad(function(_, p) p[3].sum = "abd" end, "part 3 of 3") bad(function(_, p) p[1].key = "bb" end, "part 1 of 3") bad(function(_, p) p[1], p[2] = p[2], p[1] end, "part 1 of 3")
	bad(function(_, p) p[2].tris = nil end, "part 2 of 3") bad(function(_, p) p[2].tris[1] = 7 end, "part 2 of 3") bad(function(_, p) p[3].tris[1] = nil p[3].tris[1] = { 9, { 1 } } end, "list 4")
	bad(function(h) h.parts = 0 / 0 end, "parts") bad(function(h) h.parts = 1e9 end, "parts") bad(function(h) h.parts = "3" end, "parts")
end)
