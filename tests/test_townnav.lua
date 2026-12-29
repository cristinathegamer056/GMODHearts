-- core/townnav.lua: rectangles for NextBots over the town's ground. Made-up rooms only (tests/lib/town_rooms.lua).
-- KH2SORA_TOWN_GEN=<addon>/lua/kh2sora/gen (the folder, as for tests/test_town_join.lua) looks at a local, git-ignored build too: its tt04.
local check = require("lib.check")
local R = require("lib.town_rooms")
local Nav = require("kh2sora.core.townnav")
local function truthy(v, m) check.eq(not not v, true, m) end

local function square(size) return R.new():floor(0, 0, size, size, 0):ring(0, 0, size, size, 0, 200):entry(100, 100) end
local function at(areas, x, y, z) -- the rectangle there, its height there
	for i, a in ipairs(areas) do
		if x >= a[1] and x <= a[3] and y >= a[2] and y <= a[4] then
			local u, v = (x - a[1]) / (a[3] - a[1]), (y - a[2]) / (a[4] - a[2])
			local h = (a[5] * (1 - u) + a[6] * u) * (1 - v) + (a[7] * (1 - u) + a[8] * u) * v
			if not z or math.abs(h - z) < 12 then return i, h end
		end
	end
end
local function sound(areas, links) -- what holds in every room
	local has, next_ = {}, {}
	for _, l in ipairs(links) do
		local k = l[1] .. ">" .. l[2]
		truthy(not has[k], "once " .. k); has[k] = l[3]
		next_[l[1]] = next_[l[1]] or {}; table.insert(next_[l[1]], l[2])
	end
	for _, l in ipairs(links) do
		local a, b = areas[l[1]], areas[l[2]]
		check.eq(has[l[2] .. ">" .. l[1]], (l[3] + 2) % 4, "both ways, from the other side")
		local s = l[3] -- 0 -y, 1 +x, 2 +y, 3 -x: they share a piece of that edge
		if s == 0 then check.eq(a[2], b[4]) elseif s == 1 then check.eq(a[3], b[1]) elseif s == 2 then check.eq(a[4], b[2]) else check.eq(a[1], b[3]) end
		local k = s % 2 == 0 and 1 or 2
		truthy(math.min(a[k + 2], b[k + 2]) - math.max(a[k], b[k]) >= 25, "a square's width at least")
	end
	local seen, todo = { [1] = true }, { 1 }
	while #todo > 0 do
		for _, j in ipairs(next_[table.remove(todo)] or {}) do
			if not seen[j] then seen[j] = true; todo[#todo + 1] = j end
		end
	end
	for i in ipairs(areas) do truthy(seen[i], "one can get to " .. i) end
end
local function apart(areas) -- (one storey)
	for i, a in ipairs(areas) do
		for j = i + 1, #areas do
			local b = areas[j]
			truthy(not (a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4]), i .. " lies on " .. j)
		end
	end
end

check.run("a square with a bench one goes round: 95 % of it, none in a wall, neighbours linked both ways", function()
	local bx0, by0, bx1, by1 = 510, 610, 640, 660
	local areas, links = Nav.areas(square(1200):box(bx0, by0, bx1, by1, 0, 40).t)
	truthy(#areas >= 4 and #areas <= 12, #areas .. " rectangles, large ones"); sound(areas, links); apart(areas)
	local all, got = 0, 0
	for x = 18, 1182, 4 do
		for y = 18, 1182, 4 do
			if not (x > bx0 - 16 and x < bx1 + 16 and y > by0 - 16 and y < by1 + 16) then
				all = all + 1
				if at(areas, x, y) then got = got + 1 end
			end
		end
	end
	truthy(got / all >= 0.95, "covered " .. got / all)
	for _, a in ipairs(areas) do
		truthy(a[1] >= 15.8 and a[2] >= 15.8 and a[3] <= 1184.2 and a[4] <= 1184.2, "not in the walls")
		truthy(a[3] <= bx0 - 15.8 or a[1] >= bx1 + 15.8 or a[4] <= by0 - 15.8 or a[2] >= by1 + 15.8, "not in the bench")
		for k = 5, 8 do check.eq(a[k], 0) end
	end
end)

check.run("a low bench is stepped on; steps lead onto a stage; a ledge of 40 u without steps stays out", function()
	local areas, links = Nav.areas(square(1000):box(200, 400, 300, 500, 0, 17):box(500, 200, 540, 500, 0, 16):box(540, 200, 580, 500, 0, 32):box(580, 200, 800, 500, 0, 44)
		:box(500, 700, 800, 900, 0, 40).t)
	sound(areas, links)
	local _, h = at(areas, 250, 450); check.near(h, 17, 1)
	_, h = at(areas, 700, 350); check.near(h, 44, 1)
	check.eq(at(areas, 650, 800), nil)
end)

check.run("a slope: the corners lie on it, a few rectangles are enough; too steep is no ground", function()
	local r = R.new():floor(0, 0, 400, 400, 0):quad("g", 400, 0, 0, 800, 0, 200, 800, 400, 200, 400, 400, 0):floor(800, 0, 1200, 400, 200):ring(0, 0, 1200, 400, 0, 400):entry(100, 100)
	local areas, links = Nav.areas(r.t)
	sound(areas, links); apart(areas)
	truthy(#areas <= 8, #areas .. " rectangles")
	for x = 30, 1170, 30 do
		local _, h = at(areas, x, 200)
		check.near(h, math.max(0, math.min(200, (x - 400) / 2)), 6, "x " .. x)
	end
	areas = Nav.areas(R.new():floor(0, 0, 400, 400, 0):quad("g", 400, 0, 0, 800, 0, 600, 800, 400, 600, 400, 400, 0):entry(100, 100).t)
	for _, a in ipairs(areas) do truthy(a[3] <= 425, "not up there") end
end)

check.run("under a roof of 60 u nobody stands, under one of 80 u he does", function()
	local function roof(z) return Nav.areas(square(800):quad("w", 300, 300, z, 300, 500, z, 500, 500, z, 500, 300, z).t) end
	check.eq(at(roof(60), 400, 400), nil); truthy(at(roof(80), 400, 400))
	check.eq(at(Nav.areas(square(800):floor(300, 300, 500, 500, 60).t), 400, 400), nil, "a floor without an underside is a roof too")
end)

check.run("two storeys: the bridge and what is under it", function()
	local r = square(1000):floor(400, 0, 600, 1000, 120):quad("w", 400, 0, 118, 400, 1000, 118, 600, 1000, 118, 600, 0, 118)
	r:quad("g", 100, 700, 0, 400, 700, 120, 400, 900, 120, 100, 900, 0)
	local areas, links = Nav.areas(r.t)
	sound(areas, links)
	truthy(at(areas, 500, 300, 0)); truthy(at(areas, 500, 300, 120))
end)

check.run("a closed exit is a wall; what no entry leads to is left out; no ground: none", function()
	local r = R.new():floor(0, 0, 1000, 400, 0):ring(0, 0, 1000, 400, 0, 200):quad("x", 500, 0, 0, 500, 400, 0, 500, 400, 200, 500, 0, 200):entry(100, 100)
	local areas = Nav.areas(r.t)
	truthy(at(areas, 300, 200)); check.eq(at(areas, 700, 200), nil)
	r:entry(900, 200)
	truthy(at(Nav.areas(r.t), 700, 200), "each entry counts")
	local a, l = Nav.areas(R.new():floor(0, 0, 400, 400, 0):entry(900, 900).t)
	check.eq(#a, 0); check.eq(#l, 0)
	a, l = Nav.areas(R.new():entry(0, 0).t)
	check.eq(#a, 0); check.eq(#l, 0)
end)

check.run("an entry in a tight corner or in a bench still counts: the nearest place where one can stand", function()
	local r = R.new():floor(0, 0, 600, 600, 0):ring(0, 0, 600, 600, 0, 200):box(290, 290, 330, 330, 0, 60):entry(310, 310)
	truthy(at(Nav.areas(r.t), 100, 100))
	r.t.entries = {}; r:entry(2, 2)
	truthy(at(Nav.areas(r.t), 100, 100))
end)

check.run("faces without a size do no harm; far too much ground: none, and why", function()
	local r = square(400):quad("g", 50, 50, 0, 50, 50, 0, 50, 50, 0):quad("w", 60, 60, 0, 90, 60, 0, 120, 60, 0)
	truthy(at(Nav.areas(r.t), 200, 200))
	local most = Nav.MOST
	Nav.MOST = 50
	local a, l, why = Nav.areas(r.t)
	Nav.MOST = most
	check.eq(#a, 0); check.eq(#l, 0); truthy(tostring(why):find("too much ground", 1, true))
end)

local function rests(t)
	local n, longest, last = 0, 0, os.clock()
	local function rest()
		local now = os.clock()
		n, longest, last = n + 1, math.max(longest, now - last), now
	end
	local t0 = os.clock()
	local areas, links = Nav.areas(t, rest)
	return areas, links, n, longest * 1000, (os.clock() - t0) * 1000
end
check.run("it asks for a rest all the time, with LuaJIT's compiler and without, and the answer is the same", function()
	local r = square(2000)
	for i = 0, 5 do r:box(200 + 260 * i, 300, 300 + 260 * i, 340, 0, 40):box(200 + 260 * i, 1200, 260 + 260 * i, 1500, 0, 17) end
	local a = Nav.areas(r.t)
	for _, on in ipairs({ true, false }) do
		if on then jit.on() else jit.off(); jit.flush() end
		local b, links, n, longest, all = rests(r.t)
		jit.on()
		print(("  compiler %s: %d rectangles, %d links, %d rests, longest %.1f ms, all %.0f ms"):format(on and "on" or "off", #b, #links, n, longest, all))
		check.eq(#b, #a)
		for i in ipairs(a) do for k = 1, 8 do check.eq(b[i][k], a[i][k]) end end
		truthy(n > 5000, n .. " rests"); truthy(longest < 40, "longest " .. longest .. " ms (a busy PC has room here)")
	end
end)

local gen = os.getenv("KH2SORA_TOWN_GEN")
if gen then
	check.run("a real table", function()
		local t = dofile(gen .. "/town_tt04.lua")
		for _, on in ipairs({ true, false }) do
			if on then jit.on() else jit.off(); jit.flush() end
			local a, l, n, longest, all = rests(t)
			jit.on()
			sound(a, l)
			local size = 0
			for _, q in ipairs(a) do size = size + (q[3] - q[1]) * (q[4] - q[2]) end
			print(("  compiler %s: %d rectangles, %d links, %d squares, %d rests, longest %.1f ms, all %.0f ms"):format(on and "on" or "off", #a, #l, size / 625, n, longest, all))
			for _, e in ipairs(t.entries) do
				local near = false
				for _, q in ipairs(a) do near = near or (e[2] > q[1] - 40 and e[2] < q[3] + 40 and e[3] > q[2] - 40 and e[3] < q[4] + 40) end
				truthy(near, "every entry has a rectangle")
			end
		end
	end)
end
