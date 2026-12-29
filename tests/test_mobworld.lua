-- The world as one enemy meets it (core/mobworld.lua): floor, stairs, walls, roofs, edges, pits, the step test; and how many lines it asks the map for.
-- Our own blocks and numbers, no KH2 data. GMod units: x ahead, z up; boss space: z ahead, x = -y, y down, cm.
local check = require("lib.check")
local O, MobWorld, Ring = require("kh2sora.core.bossobj"), require("kh2sora.core.mobworld"), require("kh2sora.core.ring")
local U = require("kh2sora.core.units").u_to_khcm(1) -- cm

-- a map of solid blocks, each a list of planes { nx, ny, nz, d } (inside: n . p <= d)
local function box(x0, y0, z0, x1, y1, z1) return { { 1, 0, 0, x1 }, { -1, 0, 0, -x0 }, { 0, 1, 0, y1 }, { 0, -1, 0, -y0 }, { 0, 0, 1, z1 }, { 0, 0, -1, -z0 } } end
local function map(blocks)
	local m = { n = 0 }
	function m.trace(ax, ay, az, bx, by, bz)
		m.n = m.n + 1
		local best, bn
		for _, b in pairs(blocks) do
			local t0, t1, n = -1, 1, nil
			for _, p in ipairs(b) do
				local da, db = p[1] * ax + p[2] * ay + p[3] * az - p[4], p[1] * bx + p[2] * by + p[3] * bz - p[4]
				if da > 0 and db > 0 then t0, t1 = 2, 1 break end
				if da > 0 then
					local t = da / (da - db)
					if t > t0 then t0, n = t, p end
				elseif db > 0 then t1 = math.min(t1, da / (da - db)) end
			end
			if t0 <= t1 then
				if not n then return true, ax, ay, az, 0, 0, 0, true end
				if not best or t0 < best then best, bn = t0, n end
			end
		end
		if not best then return false end
		return true, ax + (bx - ax) * best, ay + (by - ay) * best, az + (bz - az) * best, bn[1], bn[2], bn[3], false
	end
	return m
end
local GROUND = box(-4000, -4000, -64, 4000, 4000, 0)
-- things = blocks that players have put there (a list that a test may change): sv_mobworld.lua's own traces on lib/slabs.lua
local Slabs = require("lib.slabs")
local real = Slabs.load()
local function put(blocks, x, y, z, things)
	local m, w, ring = map(blocks), nil, nil
	if things then
		local s = Slabs.world(blocks, things)
		Slabs.use(s)
		m = setmetatable({}, { __index = function(_, k) return s.n[({ n = "map", lines = "line", boxes = "hull" })[k]] end, __newindex = function(_, k, v) s.n[({ n = "map", lines = "line", boxes = "hull" })[k]] = v end })
		w, ring = real({ x = 0, y = 0, z = 0 })
	else w, ring = MobWorld.new({ x = 0, y = 0, z = 0 }, m.trace) end
	local px, py, pz = Ring.from_gmod(ring, x or 0, y or 0, z or 0)
	local o = O.new({ motions_exact = true, pos = { px, py, pz }, motions = { [0] = { len = 60, loop_top = 0, rg = {}, ft = {} }, [5] = { len = 20, loop_top = 20, rg = {}, ft = {} } } })
	O.motion_start(o, 0, 0, 0)
	return o, w, m, function() return Ring.to_gmod(ring, o.pos.x, o.pos.y, o.pos.z) end
end
-- n frames toward (gx, gy), speed cm a frame; each(k)
local function walk(o, w, gx, gy, speed, n, each)
	local l = math.sqrt(gx * gx + gy * gy)
	for k = 1, n do
		o.move_req = { x = -gy / l, y = 0, z = gx / l, speed = speed }
		O.update(o, 1, w)
		if each then each(k) end
	end
end
local function still(o, w, n) for _ = 1, n do O.update(o, 1, w) end end

check.run("it is an enemy's world; without a map a flat floor", function()
	local w = MobWorld.new({ x = 0, y = 0, z = 0 })
	check.eq(w.mob, true); check.eq(w.ground(100, -30, 5), 0); check.eq((w.step({ pos = { x = 0, y = 0, z = 0 } }, { 0, 0, 1 }, 100, 50, 300)), 0)
end)

check.run("stairs of 18 u, up and down: on every step, never in the air", function()
	local st = { GROUND }
	for i = 1, 5 do st[#st + 1] = box(100 + 28 * (i - 1), -100, 0, 100 + 28 * i, 100, 18 * i) end
	st[#st + 1] = box(240, -100, 0, 1000, 100, 90)
	local o, w, _, at = put(st)
	local air
	walk(o, w, 1, 0, 6, 150, function() air = air or o.air end)
	local x, _, z = at()
	check.near(z, 90, 0.01, "up"); check.eq(x > 300, true, x); check.eq(air, false)
	local heights = {}
	walk(o, w, -1, 0, 6, 150, function() air = air or o.air; local _, _, h = at(); heights[math.floor(h + 0.5)] = true end)
	x, _, z = at()
	check.near(z, 0, 0.01, "down"); check.eq(x < 60, true, x); check.eq(air, false); check.eq(heights[54], true, "each step")
end)

check.run("a ledge of 100 u: it walks off, falls and lands (KH2: nothing holds an enemy at an edge)", function()
	local o, w, _, at = put({ GROUND, box(-500, -500, 0, 100, 500, 100) }, 0, 0, 100)
	local air, slots = false, {}
	walk(o, w, 1, 0, 6, 200, function() air = air or o.air; slots[o.motion.slot] = true end)
	local x, _, z = at()
	check.near(z, 0, 0.01); check.eq(x > 200, true, x); check.eq(air, true); check.eq(slots[5], true, "it landed")
end)

check.run("range 29, or knocked back: it stays at the edge (EXE)", function()
	local ledge = { GROUND, box(-500, -500, 0, 100, 500, 100) }
	local o, w, _, at = put(ledge, 0, 0, 100)
	o.motion.rg = { { 29, 0, -1, {} } }
	walk(o, w, 1, 0, 6, 200)
	local x, _, z = at()
	check.near(z, 100, 0.01); check.eq(x < 100 and x > 85, true, x)
	o, w, _, at = put(ledge, 70, 0, 100)
	o.btl_bits, o.knock_dir, o.knock = 2, { 0, 0, 1 }, 60
	still(o, w, 60)
	x, _, z = at()
	check.near(z, 100, 0.01); check.eq(x < 100, true, x); check.eq(o.knock, 0, "the push is over")
	o, w, _, at = put({ GROUND }, 70, 0, 0) -- (no edge: the same push goes on)
	o.btl_bits, o.knock_dir, o.knock = 2, { 0, 0, 1 }, 60
	still(o, w, 60)
	check.eq((at()) > 200, true, (at()))
end)

check.run("a pit without a bottom: it stays before it; in the air too it never gets over it, and it never falls for ever", function()
	local o, w, _, at = put({ box(-500, -500, -64, 100, 500, 0) })
	walk(o, w, 1, 0, 6, 300)
	local x, _, z = at()
	check.near(z, 0, 0.01); check.eq(x <= 100 and x > 95, true, x)
	O.jump(o, 0, 200, 1, 12)
	still(o, w, 300)
	x, _, z = at()
	check.near(z, 0, 0.01); check.eq(x <= 100, true, x); check.eq(o.air, false)
	walk(o, w, -1, 0, 6, 60)
	check.eq((at()) < 0, true, "and it can walk away")
end)

check.run("a wall at 30 degrees: what goes into it is taken, along it it goes on; a body's width before it", function()
	local nx, ny = -math.sin(math.rad(30)), math.cos(math.rad(30)) -- the wall's face, toward him; his way is +x
	local d = -100 -- (its plane: n . p = -100: 100 u from where he starts)
	local o, w, _, at = put({ GROUND, { { nx, ny, 0, d }, { -nx, -ny, 0, 140 }, { 0, 0, 1, 300 }, { 0, 0, -1, 0 } } })
	local least, xs = 1e9, {}
	walk(o, w, 1, 0, 8, 300, function(k)
		local x, y = at()
		least = math.min(least, nx * x + ny * y - d)
		xs[k] = x
	end)
	local _, y = at()
	check.near(least * U, MobWorld.WALL, 0.5, "its width")
	check.eq(y > 50, true, "along it: " .. y)
	check.near((xs[300] - xs[200]) * U, 100 * 8 * math.cos(math.rad(30)) ^ 2, 2, "the part that goes along it")
end)

check.run("a corner: it stands; and it comes out of it again", function()
	local o, w, _, at = put({ GROUND, box(100, -1000, 0, 200, 1000, 200), box(-1000, 100, 0, 1000, 200, 200) })
	walk(o, w, 1, 1, 8, 200)
	local x, y = at()
	local r = MobWorld.WALL / U
	check.near(x, 100 - r, 0.5); check.near(y, 100 - r, 0.5)
	walk(o, w, -1, -1, 8, 20)
	check.eq((at()) < x - 30, true)
end)

check.run("a doorway of 48 u: it goes through; a crate of 40 u is a wall, not a step; a fast one does not go through a thin wall", function()
	local o, w, _, at = put({ GROUND, box(100, 24, 0, 110, 1000, 200), box(100, -1000, 0, 110, -24, 200) }, 0, 5)
	walk(o, w, 1, 0, 8, 100)
	check.eq((at()) > 200, true, (at()))
	o, w, _, at = put({ GROUND, box(100, -100, 0, 150, 100, 40) })
	walk(o, w, 1, 0, 8, 100)
	local x, _, z = at()
	check.near(z, 0, 0.01); check.near(x, 100 - MobWorld.WALL / U, 0.5)
	o, w, _, at = put({ GROUND, box(100, -100, 0, 101, 100, 200) })
	walk(o, w, 1, 0, 200, 20)
	check.near((at()), 100 - MobWorld.WALL / U, 0.5)
	-- in the air as well
	o, w, _, at = put({ GROUND, box(100, -100, 0, 110, 100, 400) })
	O.jump(o, 0, 200, 1, 20)
	for _ = 1, 100 do O.update(o, 1, w); check.eq((at()) < 100, true) end
	check.near(o.pos.y, 0, 1e-3)
end)

check.run("a slope of 30 degrees is no wall: as long a way as on the flat, along the ground (EXE); one of 60 is", function()
	local function ramp(deg)
		local s, c = math.sin(math.rad(deg)), math.cos(math.rad(deg))
		return { { -s, 0, c, -s * 100 }, { 1, 0, 0, 2000 }, { 0, 1, 0, 500 }, { 0, -1, 0, 500 }, { 0, 0, -1, 64 } }
	end
	local o, w, _, at = put({ GROUND, ramp(30) })
	walk(o, w, 1, 0, 8, 100)
	local x, _, z = at()
	check.near(z, (x - 100) * math.tan(math.rad(30)), 0.5, "on it"); check.eq(o.air, false)
	walk(o, w, 1, 0, 8, 50)
	local x2, _, z2 = at()
	check.near(math.sqrt((x2 - x) ^ 2 + (z2 - z) ^ 2) * U, 400, 2)
	o, w, _, at = put({ GROUND, ramp(60) })
	walk(o, w, 1, 0, 8, 100)
	check.eq((at()) < 100, true, (at())); check.near(o.pos.y, 0, 1e-3)
end)

check.run("a roof 3 m over a jump of 5: its head stays under it, it comes down again and lands", function()
	local o, w, _, at = put({ GROUND, box(-500, -500, 300 / U, 500, 500, 300 / U + 20) })
	o.motions[155] = { len = 38, loop_top = 30, rg = {}, ft = { { 3, 5, {} } } }
	o.motions[156], o.motions[157] = { len = 64, loop_top = 8, rg = {}, ft = {} }, { len = 40, loop_top = 40, rg = {}, ft = {} }
	O.arm(o, "flyjump", 0, 500, 1, 10); O.motion_start(o, 155, 0, 0)
	local top, seen, last = 0, {}, nil
	for _ = 1, 500 do
		O.update(o, 1, w); top = math.min(top, o.pos.y)
		if o.motion.slot ~= last then last = o.motion.slot; seen[#seen + 1] = last end
	end
	check.near(top, -(300 - MobWorld.HEAD), 0.5); check.eq(table.concat(seen, " "), "155 156 157 0"); check.near(o.pos.y, 0, 1e-3); check.eq((at()) > 10, true)
end)

check.run("a floor over its head is never its floor, a deck it jumps onto is", function()
	local o, w = put({ GROUND, box(-500, -500, 60, 500, 500, 70) })
	walk(o, w, 1, 0, 6, 30)
	check.near(o.pos.y, 0, 1e-3)
	local at
	o, w, _, at = put({ GROUND, box(100, -500, 0, 900, 500, 60) }, 50)
	O.jump(o, 0, 260, 1, 20)
	still(o, w, 200)
	local x, _, z = at()
	check.near(z, 60, 0.01); check.eq(x > 100, true, x)
	-- over the lip while it still rises: up onto it, never with its feet in it
	for h = 120, 200, 4 do
		o, w, _, at = put({ GROUND, box(100, -500, 0, 900, 500, 60) }, 60)
		O.jump(o, 0, h, 1, 14)
		for _ = 1, 100 do
			O.update(o, 1, w)
			x, _, z = at()
			check.eq(x <= 100 or z > 59.99, true, h .. ": " .. x .. " " .. z)
		end
	end
end)

check.run("check_step (EXE): level, higher, lower, a wall, nothing below; the way is made flat; no way: its own place", function()
	local function ask(blocks, z, v) local o, w = put(blocks, 0, 0, z); return w.step(o, v or { 0, 0, 1 }, 100, 60, 300) end
	check.eq((ask({ GROUND })), 0)
	check.eq((ask({ GROUND, box(30, -50, 0, 90, 50, 18) })), 0, "18 u is level: less than 0.4 of 115 cm")
	check.eq((ask({ GROUND, box(30, -50, 0, 90, 50, 20) })), 1)
	check.eq((ask({ GROUND, box(-90, -50, 0, 30, 50, 18) }, 18)), 0)
	check.eq((ask({ GROUND, box(-90, -50, 0, 30, 50, 40) }, 40)), 2)
	local s, edge = ask({ GROUND, box(30, -50, 0, 90, 50, 200) })
	check.eq(s, 3); check.eq(edge, false)
	s, edge = ask({ box(-90, -50, -10, 30, 50, 0) })
	check.eq(s, 3); check.eq(edge, true)
	check.eq((ask({ GROUND, box(30, -50, 0, 90, 50, 20) }, 0, { 0, -5, 3 })), 1, "v's height and length do not count")
	check.eq((ask({ GROUND, box(30, -50, 0, 90, 50, 20) }, 0, { 0, 1, 0 })), 0)
end)

-- ------------------------------------------------------------------ what players put there (decided, 2026-12-26: props stop them)
check.run("a prop is a wall, frozen or not: half a player's width before it; it slides along it; taken away it goes on", function()
	local things = { box(100, -900, 0, 104, 900, 96) }
	local o, w, m, at = put({ GROUND }, 0, 0, 0, things)
	walk(o, w, 1, 0, 6, 200)
	local x = at(); check.near(x, 100 - 16, 0.1)
	walk(o, w, 1, 1, 6, 60); local x2, y = at(); check.near(x2, x, 0.1); check.eq(y > 30, true, "along it: " .. y)
	o, w, m, at = put({ GROUND }, 0, 0, 0, things)
	walk(o, w, 1, 0, 6, 60); things[1] = nil; walk(o, w, 1, 0, 6, 100); check.eq((at()) > 150, true)
end)

check.run("a fort: four props round him, bars at any height over a step, a table: no way in; a gap as wide as a door: in", function()
	local function fort(z0, z1) return { box(100, -100, z0, 104, 100, z1), box(300, -100, z0, 304, 100, z1), box(100, -100, z0, 304, -96, z1), box(100, 96, z0, 304, 100, z1) } end
	for _, h in ipairs({ { 0, 96 }, { 0, 30 }, { 24, 30 }, { 40, 44 }, { 60, 64 } }) do
		local o, w, _, at = put({ GROUND }, 0, 0, 0, fort(h[1], h[2]))
		walk(o, w, 1, 0, 6, 300); check.eq((at()) < 100, true, h[1] .. " to " .. h[2] .. ": " .. (at()))
	end
	local gap = { box(100, 24, 0, 104, 200, 96), box(100, -200, 0, 104, -24, 96) }
	local o, w, _, at = put({ GROUND }, 0, 0, 0, gap); walk(o, w, 1, 0, 6, 200); check.eq((at()) > 200, true, at())
end)

check.run("it steps onto a low one, stands on it, walks off it and falls; one that is taken from under its feet lets it fall", function()
	local things = { box(60, -100, 0, 300, 100, 18) }
	local o, w, _, at = put({ GROUND }, 0, 0, 0, things)
	walk(o, w, 1, 0, 6, 60); local _, _, z = at(); check.near(z, 18, 0.05)
	still(o, w, 60); _, _, z = at(); check.near(z, 18, 0.05)
	things[1] = nil; still(o, w, 60); _, _, z = at(); check.near(z, 0, 0.05); check.eq(o.air, false)
	o, w, _, at = put({ GROUND }, 0, 0, 100, { box(-60, -60, 0, 60, 60, 100) })
	still(o, w, 30); _, _, z = at(); check.near(z, 100, 0.05, "it was put on one"); walk(o, w, 1, 0, 6, 100); _, _, z = at(); check.near(z, 0, 0.05)
end)

check.run("a prop dropped on it, or put where it stands: it is not lifted, not held, walks out of it by itself, and is out", function()
	for _, h in ipairs({ 30, 72, 400 }) do
		local things = {}
		local o, w, _, at = put({ GROUND }, 0, 0, 0, things)
		still(o, w, 10); things[1] = box(-40, -40, 0, 40, 40, h)
		still(o, w, 30); local x, _, z = at(); check.near(z, 0, 0.05, h .. " high"); check.near(x, 0, 0.05)
		walk(o, w, 1, 0, 6, 60); x, _, z = at(); check.eq(x > 60, true, x); check.near(z, 0, 0.05)
		walk(o, w, -1, 0, 6, 100); x = at(); check.near(x, 40 + 16, 0.1, "now it is a wall")
	end
	-- a wall of the map stays one while it is inside a prop
	local o, w, _, at = put({ GROUND, box(60, -200, 0, 80, 200, 200) }, 0, 0, 0, { box(-100, -100, 0, 58, 100, 90) })
	walk(o, w, 1, 0, 6, 100); check.near((at()), 60 - MobWorld.WALL / U, 0.1)
end)

check.run("in the air: over a prop it lands on it; one that falls onto it there does not hold it up", function()
	local things = {}
	local o, w, _, at = put({ GROUND }, 0, 0, 300, things)
	O.class_fall(o); still(o, w, 5); local _, _, z0 = at(); things[1] = box(-40, -40, z0 - 30, 40, 40, z0 + 60)
	still(o, w, 120); local _, _, z = at(); check.near(z, 0, 0.05, "through and down")
	o, w, _, at = put({ GROUND }, 0, 0, 300, { box(-40, -40, 0, 40, 40, 50) }); O.class_fall(o); still(o, w, 120); _, _, z = at(); check.near(z, 50, 0.05)
end)

check.run("one that comes at it: it goes on out of it; a moving one stops it like any", function()
	local things = { box(200, -40, 0, 240, 40, 72) }
	local o, w, _, at = put({ GROUND }, 0, 0, 0, things)
	local x0 = 200
	walk(o, w, 1, 0, 6, 200, function() x0 = x0 - 2; things[1] = box(x0, -40, 0, x0 + 40, 40, 72) end)
	check.eq((at()) > x0 + 40, true, "it came over him and he is behind it")
end)

check.run("pushing against a prop is not being stuck: it stays there, for he may open it; against the map it leaves as ever", function()
	local function left(props, blocks)
		local o, w = put(blocks, 0, 0, 0, props)
		o.acts = { leave = { name = "leave" } }
		local n = 0
		local was = O.act_engine
		O.act_engine = function(_, a) if a == "leave" then n = n + 1 end return true end
		walk(o, w, 1, 0, 6, 900)
		O.act_engine = was
		return n
	end
	local wall = box(60, -400, 0, 64, 400, 200)
	check.eq(left({ wall }, { GROUND }), 0); check.eq(left({}, { GROUND, wall }) > 0, true)
end)

check.run("what it asks for: one sweep more a frame while it walks, up to nine along a wall of theirs, none while it stands; no line more", function()
	local o, w, m = put({ GROUND }, 0, 0, 0, {})
	still(o, w, 100); check.eq(m.boxes, 0); m.lines, m.n = 0, 0
	walk(o, w, 1, 0, 6, 100); check.eq(m.boxes <= 100, true, m.boxes); check.eq(m.n + m.lines <= 200, true, m.n + m.lines)
	o, w, m = put({ GROUND }, 0, 0, 0, { box(100, -4000, 0, 104, 4000, 96) }); walk(o, w, 1, 0, 6, 60); m.boxes = 0
	walk(o, w, 1, 1, 6, 100); check.eq(m.boxes <= 900, true, m.boxes)
end)

check.run("a lift that starts under one who stands still takes it along, whenever it starts: up to 200 u a second, a floor 8 u thick", function()
	for phase = 0, 15 do
		for _, speed in ipairs({ 60, 200 }) do
			local top, m = 0, { n = 0 }
			local w = MobWorld.new({ x = 0, y = 0, z = 0 }, function(ax, ay, az, bx, by, bz)
				if az <= top and az >= top - 8 then return true, ax, ay, az, 0, 0, 1, true end
				if az > top and bz <= top then return true, ax, ay, top, 0, 0, 1 end
				return false
			end)
			local o = { pos = { x = 0, y = 0, z = 0 } }
			local function frame() local x, y, z = w.move(o, 0, 0, 0); o.pos.x, o.pos.y, o.pos.z = x, y, z end
			for _ = 1, 20 + phase do frame() end
			for _ = 1, 90 do top = top + speed / 60; frame() end
			for _ = 1, 10 do frame() end
			check.near(-o.pos.y / 2.54, top, 1, speed .. " u/s, phase " .. phase)
		end
	end
end)

check.run("lines a frame: hardly any standing, 2 walking, 3 along a wall, 2 falling, 1 rising", function()
	local function per(m, n, fn) m.n = 0; fn(); return m.n / n end
	local o, w, m = put({ GROUND })
	check.eq(per(m, 300, function() still(o, w, 300) end) <= 0.2, true, m.n)
	check.eq(per(m, 100, function() walk(o, w, 1, 0, 6, 100) end) <= 2, true, m.n)
	o, w, m = put({ GROUND, { { -0.6, 0.8, 0, -60 }, { 0.6, -0.8, 0, 100 }, { 0, 0, 1, 300 }, { 0, 0, -1, 0 } } })
	walk(o, w, 1, 0, 6, 30)
	check.eq(per(m, 100, function() walk(o, w, 1, 0, 6, 100) end) <= 3, true, m.n)
	o, w, m = put({ GROUND }, 0, 0, 400)
	O.jump(o, 0, 0, 1, 10); still(o, w, 2)
	check.eq(per(m, 20, function() still(o, w, 20) end) <= 2, true, m.n); check.eq(o.air, true)
	o, w, m = put({ GROUND })
	O.jump(o, 0, 500, 1, 0); still(o, w, 2)
	check.eq(per(m, 20, function() still(o, w, 20) end) <= 1, true, m.n); check.eq(o.air, true)
end)

check.run("it stands still and the floor goes: it notices within a quarter of a second", function()
	local blocks = { GROUND, box(-100, -100, 0, 100, 100, 100) }
	local o, w, _, at = put(blocks, 0, 0, 100)
	still(o, w, 30)
	check.eq(o.air, false)
	blocks[2] = nil
	still(o, w, 16)
	check.eq(o.air, true)
	still(o, w, 100)
	check.near(select(3, at()), 0, 0.05)
end)

check.run("inside something solid (a door shut on it): it can walk out", function()
	local o, w, _, at = put({ GROUND, box(-20, -100, 0, 20, 100, 100) })
	walk(o, w, 1, 0, 6, 60)
	local x, _, z = at()
	check.eq(x > 100, true, x); check.near(z, 0, 0.05)
end)

check.run("the ring of a boss has the last word", function()
	local m = map({ GROUND, box(-1000, 60, 0, 1000, 70, 200) })
	local w, ring = MobWorld.new({ x = 0, y = 0, z = 0 }, m.trace, function() return { x = 400, y = 0, z = 0, r = 300 } end)
	local o = O.new({})
	walk(o, w, 1, 0.1, 6, 300)
	local x, y = Ring.to_gmod(ring, o.pos.x, o.pos.y, o.pos.z)
	check.eq((x - 400) ^ 2 + y ^ 2 >= 299.9 ^ 2, true, x .. " " .. y)
end)

-- a kind that flies for good, or is wider than today's four (core/mobrows.lua fly, wall)
local function sized(blocks, x, y, z, size)
	local m = map(blocks)
	local w, ring = MobWorld.new({ x = 0, y = 0, z = 0 }, m.trace, nil, nil, size)
	local px, py, pz = Ring.from_gmod(ring, x, y, z)
	local o = O.new({ motions_exact = true, pos = { px, py, pz }, motions = { [0] = { len = 60, loop_top = 0, rg = {}, ft = {} }, [5] = { len = 20, loop_top = 20, rg = {}, ft = {} } } })
	O.motion_start(o, 0, 0, 0)
	return o, w, function() return Ring.to_gmod(ring, o.pos.x, o.pos.y, o.pos.z) end
end
local function fly(o, w, gx, gy, up, speed, n)
	O.fly(o, 0, 0, 0, 0, 0)
	for _ = 1, n do
		o.movement = { x = -gy, y = -up, z = gx, speed = speed }
		O.update(o, 1, w)
	end
end

check.run("one that flies for good goes over a drop deeper than 12 m, not out of the map; one of today's four does neither", function()
	local cliff = { box(-500, -500, -64, 100, 500, 0), box(100, -500, -4000, 1000, 500, -3900) }
	local o, w, at = sized(cliff, 0, 0, 80, { fly = true })
	fly(o, w, 1, 0, 0, 6, 100)
	check.eq((at()) > 200, true, (at())); check.near(select(3, at()), 80, 0.05); check.eq(w.fly, true)
	fly(o, w, 1, 0, 0, 6, 900)
	check.eq((at()) <= 1000 and (at()) > 990, true, "the map ends there: " .. (at()))
	fly(o, w, -1, 0, 0, 6, 100); check.eq((at()) < 900, true, "it can turn back")
	o, w, at = sized(cliff, 0, 0, 80)
	fly(o, w, 1, 0, 0, 6, 100)
	check.eq((at()) <= 100, true, (at())); check.eq(w.fly, nil)
	-- falling there (a whirl let go) it comes down on that floor
	o, w, at = sized(cliff, 300, 0, 80, { fly = true })
	O.sysjump(o, 0); still(o, w, 700)
	check.near(select(3, at()), -3900, 0.05)
end)

check.run("how near a wall comes, and a roof: by its kind's size", function()
	local room = { GROUND, box(200, -500, 0, 220, 500, 400), box(-4000, -4000, 200, 4000, 4000, 220) }
	for _, c in ipairs({ { nil, 45, 205 }, { { 75, 115 }, 75, 190 }, { { r = 130, up = 150 }, 130, 280 } }) do
		local o, w, at = sized(room, 0, 0, 60, { fly = true, wall = c[1] })
		fly(o, w, 1, 0, 0, 6, 200)
		check.near((at()), 200 - c[2] / U, 0.05, "wall")
		fly(o, w, 0, 0, 1, 6, 200)
		check.near(select(3, at()), 200 - c[3] / U, 0.05, "roof")
	end
	check.eq(MobWorld.WALL, 45); check.eq(MobWorld.HEAD, 205)
end)

check.run("a flyer does not come into what is over a low passage (Hook Bat, gm_construct, 2026-12-29); lower down it goes through", function()
	-- a wall from x 100 to 300 with a passage 108 u high in it
	local pass = { GROUND, box(100, -500, 108, 300, 500, 400) }
	local size = { fly = true, wall = { 90, 115 } } -- (the Hook Bat's: its middle 115 cm = 45 u up)
	local mid = 115 / U
	for _, z in ipairs({ 70, 86, 100 }) do -- the middle beside the wall over the passage, the low lines (18 and 37 u) under it, or not
		local o, w, at = sized(pass, 0, 0, z, size)
		fly(o, w, 1, 0, 0, 6, 200)
		local x, _, h = at()
		check.eq(x <= 100 - 90 / U + 0.05 or h + mid < 108, true, "z " .. z .. ": " .. x .. ", " .. h)
	end
	local o, w, at = sized(pass, 0, 0, 20, size)
	fly(o, w, 1, 0, 0, 6, 100); check.eq((at()) > 200, true, "it goes through low: " .. (at()))
	-- on the slant up, as it went in there
	o, w, at = sized(pass, 40, 0, 30, size)
	for _ = 1, 60 do fly(o, w, 1, 0, 1, 6, 1); local x, _, h = at(); check.eq(x < 100 or h + mid < 108, true, x .. ", " .. h) end
	-- one that is in there already comes out again
	o, w, at = sized(pass, 200, 0, 75, size)
	fly(o, w, -1, 0, 0, 6, 200); check.eq((at()) < 100, true, "out again: " .. (at()))
end)

check.run("a wide one on its feet still goes through a door of 48 u, and slides along a wall", function()
	local o, w, at = sized({ GROUND, box(200, 24, 0, 220, 1000, 200), box(200, -1000, 0, 220, -24, 200) }, 0, 0, 0, { wall = { 130, 150 } })
	walk(o, w, 1, 0, 6, 200); check.eq((at()) > 260, true, (at()))
	o, w, at = sized({ GROUND, box(200, -1000, 0, 220, 1000, 200) }, 0, 0, 0, { wall = { 130, 150 } })
	walk(o, w, 1, 1, 6, 200)
	local x, y = at()
	check.near(x, 200 - 130 / U, 0.05); check.eq(y > 200, true, y)
end)

check.run("range 21 is for the kinds whose row says waits", function()
	local _, w = sized({ GROUND }, 0, 0, 0, { waits = true }); check.eq(w.waits, true)
	_, w = sized({ GROUND }, 0, 0, 0, {}); check.eq(w.waits, nil)
end)
