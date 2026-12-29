-- The guard an enemy carries on its body (core/mobguard.lua; Large Body's belly): which attacks it stops, from where, and when. Made-up balls, no KH2 data
package.path = "addon/kh2sora/lua/?.lua;" .. package.path
local check = require("lib.check")
local G = require("kh2sora.core.mobguard")
local BELLY = { { x = 50, y = 0, z = 80, r = 60, group = 7 } } -- he stands at 0, 0 and looks along +x
local FACE = { x = 1, y = 0 }
local SWING, FINISHER, WINDOW = { type = 0 }, { type = 1 }, { type = 2 }
local function from(deg, d) return { x = math.cos(math.rad(deg)) * (d or 150), y = math.sin(math.rad(deg)) * (d or 150) } end
local function ball(x, y, z, r, h) return { x = x, y = y, z = z, r = r or 10, h = h } end

check.run("a swing from the front that meets the ball is stopped; past it, over it, or with no ball up it is not", function()
	local hit, i = G.stops(BELLY, FACE, from(0), ball(110, 0, 80), SWING)
	check.eq(hit, true); check.eq(i, 1)
	check.eq(G.stops(BELLY, FACE, from(0), ball(121, 0, 80), SWING), false, "the radii added")
	check.eq(G.stops(BELLY, FACE, from(0), ball(50, 0, 160), SWING), false, "over it")
	check.eq(G.stops(BELLY, FACE, from(0), ball(50, 0, 160, 10, 30), SWING), true, "a tall volume: the half heights added")
	check.eq(G.stops({}, FACE, from(0), ball(50, 0, 80), SWING), false); check.eq(G.stops(nil, FACE, from(0), ball(50, 0, 80), SWING), false)
	check.eq(G.stops(BELLY, FACE, from(0), ball(50, 0, 80), nil), true, "a row without a type is an ordinary blow")
end)

check.run("what counts is where the attacker stands, not where his blade is: 70 degrees to each side of his face", function()
	for _, s in ipairs({ 1, -1 }) do
		check.eq(G.stops(BELLY, FACE, from(69 * s), ball(50, 0, 80), SWING), true); check.eq(G.stops(BELLY, FACE, from(71 * s), ball(50, 0, 80), SWING), false)
	end
	check.eq(G.stops(BELLY, FACE, from(180), ball(50, 0, 80), SWING), false, "from behind")
	check.eq(G.stops(BELLY, { x = 0, y = 1 }, from(90), ball(50, 0, 80), SWING), true, "turned"); check.eq(G.stops(BELLY, { x = 0, y = 1 }, from(0), ball(50, 0, 80), SWING), false)
	check.eq(G.stops(BELLY, FACE, { x = 0, y = 0 }, ball(50, 0, 80), SWING), false, "on one spot there is no side")
end)

check.run("only KH2's Type 0 meets it: finishers, spells, shots and guards pass", function()
	for _, row in ipairs({ FINISHER, WINDOW, { type = 3 } }) do check.eq(G.stops(BELLY, FACE, from(0), ball(50, 0, 80), row), false, "type " .. row.type) end
end)

check.run("a bullet's way through the ball", function()
	local function way(a, b, f) return (G.line(BELLY, FACE, f or from(0), a, b)) end
	check.eq(way({ x = 500, y = 0, z = 80 }, { x = -50, y = 0, z = 80 }), true)
	check.eq(way({ x = 500, y = 0, z = 80 }, { x = 120, y = 0, z = 80 }), false, "it ends before")
	check.eq(way({ x = 500, y = 0, z = 170 }, { x = -50, y = 0, z = 170 }), false, "at the head")
	check.eq(way({ x = 500, y = 70, z = 80 }, { x = -50, y = 70, z = 80 }), false, "at the arm")
	check.eq(way({ x = -500, y = 0, z = 80 }, { x = 500, y = 0, z = 80 }, from(180)), false, "in the back")
	check.eq(G.line({ { x = 0, y = 0, z = 0, r = 10, h = 50 } }, FACE, from(0), { x = 100, y = 0, z = 45 }, { x = -100, y = 0, z = 45 }), true, "a tall one")
	check.eq(G.line({}, FACE, from(0), { x = 1, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }), false)
end)

-- the held one's Keyblade: a window at his own place, 50 ahead and 100 up; KH2's axes (y down)
local HELD = { facing = 0, x = 0, y = 0, z = 0 }
local W = { start = 5, stop = 30, atkp = 122, shapes = { { kind = 1, r = 40, at = { 0, 100, 50 } } } }
check.run("a held Keyblade that guards: its balls while its window is on, turned with him", function()
	check.eq(#G.window(HELD, W, 4), 0); check.eq(#G.window(HELD, W, 30), 0)
	local s = G.window(HELD, W, 5)[1]
	check.near(s.pos[1], 0, 1e-6); check.near(s.pos[2], -100, 1e-6); check.near(s.pos[3], 50, 1e-6); check.eq(s.r, 40)
	s = G.window({ facing = math.pi / 2, x = 10, y = -5, z = 0 }, W, 29)[1]
	check.near(s.pos[1], 60, 1e-6); check.near(s.pos[2], -105, 1e-6); check.near(s.pos[3], 0, 1e-6)
	local track = { start = 0, stop = -1, shapes = { { kind = 0, r = 10, h = 30, track = { [0] = { 5, 0, 0 } } } } }
	s = G.window(HELD, track, 0)[1]
	check.near(s.pos[1], -5, 1e-6, "+x is his left"); check.eq(s.h, 30); check.eq(#G.window(HELD, track, 9), 0, "no place in that frame")
end)

check.run("his blow and that guard meet: the shapes touch and his blow comes from the front of who holds it", function()
	local guard, blow = G.window(HELD, W, 10), { { pos = { 0, -90, 120 }, r = 40 } }
	local at = { x = 0, z = 200 }
	check.eq(G.clash(guard, HELD, blow, at, { type = 0 }) ~= nil, true)
	check.eq(G.clash(guard, HELD, { { pos = { 0, -90, 131 }, r = 40 } }, at, { type = 0 }), nil, "not there yet")
	check.eq(G.clash(guard, HELD, blow, { x = 0, z = -200 }, { type = 0 }), nil, "from behind")
	check.eq(G.clash(guard, HELD, blow, { x = 200, z = -20 }, { type = 0 }) ~= nil, true, "100 degrees to each side")
	check.eq(G.clash(guard, HELD, blow, at, { type = 1 }), nil, "his wave (Type 1) goes through")
	check.eq(G.clash({}, HELD, blow, at, { type = 0 }), nil)
end)
