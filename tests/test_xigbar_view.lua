-- core/xigbar_view.lua: the view through Xigbar's scope on his target's screen (four members plan, G3 lane V). Numbers of our own; the scope is led by tests/lib/xigbar_fix.lua X.scope
local check = require("lib.check")
local X = require("lib.xigbar_fix")
local Link, View = require("kh2sora.core.xigbar_link"), require("kh2sora.core.xigbar_view")
local LAG = 0.1 -- s that he is drawn behind the server
local START = { eye = { x = 0, y = -300, z = 100 }, look = { x = 0, y = 0, z = 100 }, fov = 0.8, roll = 0.2 }
local HIM = { x = 0, y = 2000, z = 800 }
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end
local function text(o) return Link.text({ scope = o.scope ~= false, t0 = o.t0 or 10, height = 200, closeup = 150, seq = o.seq or 0, t = o.t or 10, x = o.x or 0, y = o.y or 0 }) end
local function see(V, t, o)
	o = o or {}
	return View.cam(V, t, { start = o.start or function() return START end, him = o.him or HIM, at = o.at or { x = 0, y = 0, z = 0 }, zoom = o.zoom or 0.4, wall = o.wall })
end

check.run("it begins with the frame he is drawn in that began it, from the last picture, and flies on in KH2's spring", function()
	local V = View.new()
	View.tell(V, text({}), 10.02, true)
	check.eq(View.on(V, 9.95), false); check.eq(see(V, 9.95), nil)
	local c = see(V, 10)
	check.near(dist(c.eye, START.eye), 0, 1e-9, "no jump"); check.near(c.fov, 0.8, 1e-9)
	local last, way = c.eye, 0
	for i = 1, 180 do
		c = see(V, 10 + i / 60)
		way = math.max(way, dist(c.eye, last)); last = { x = c.eye.x, y = c.eye.y, z = c.eye.z }
	end
	local x, y, z = Link.eye(0, 2000, 1000, 0, 0, 0, 0.4, 150)
	check.eq(dist(c.eye, { x = x, y = y, z = z }) < 15, true, "three seconds later it is there (KH2's spring keeps a rest)")
	check.eq(dist(c.look, { x = 0, y = 0, z = 0 }) < 15, true)
	check.eq(way < 400, true, "never a cut"); check.near(c.fov, 1.5, 0.02); check.near(c.roll, 0, 0.02)
end)

check.run("what the scope looks at is in the middle at once and stays there, however the aim moves (EXE); only the eye is soft", function()
	for _, zoom in ipairs({ 0.4, 0.9 }) do
		local V = View.new()
		View.tell(V, text({}), 10, true)
		local function aim(i) return { x = 8 * i, y = 0, z = 141 } end
		for i = 0, 200 do
			local c, a = see(V, 10 + i / 60, { at = aim(i), zoom = zoom }), aim(math.max(0, i - 1)) -- (two frames of KH2 are blended, so all of the view is one behind, the eye too)
			check.near(dist(c.look, a), 0, 0.01, zoom .. " frame " .. i)
			local x, y = Link.picture(c.eye.x, -c.eye.z, c.eye.y, c.look.x, -c.look.z, c.look.y, a.x, -a.z, a.y)
			check.near(x, 0, 0.05); check.near(y, 0, 0.05)
		end
	end
end)

check.run("the same at every frame rate, and asked as often as one likes", function()
	local function at(fps, times)
		local V = View.new()
		View.tell(V, text({}), 10, true)
		local c
		for i = 0, fps do for _ = 1, times do c = see(V, 10 + i / fps) end end
		return c
	end
	local a = at(60, 1)
	for _, fps in ipairs({ 30, 40, 90, 144, 300 }) do
		local b = at(fps, 3)
		check.near(b.eye.x, a.eye.x, 1); check.near(b.eye.y, a.eye.y, 1); check.near(b.eye.z, a.eye.z, 1)
	end
end)

check.run("Break: nearer; a long gap (the game was not in front) puts it where it belongs", function()
	local V = View.new()
	View.tell(V, text({}), 10, true)
	for i = 0, 180 do see(V, 10 + i / 60) end
	local far = dist(see(V, 13).eye, { x = 0, y = 0, z = 0 })
	for i = 1, 60 do see(V, 13 + i / 60, { zoom = 1 }) end
	check.eq(dist(see(V, 14, { zoom = 1 }).eye, { x = 0, y = 0, z = 0 }) < far / 3, true)
	local x, y, z = Link.eye(0, 2000, 1000, 0, 0, 0, 0.4, 150)
	check.near(dist(see(V, 40).eye, { x = x, y = y, z = z }), 0, 1)
end)

check.run("a wall before the eye: it stays on this side; a wall is asked from what he aims at", function()
	local V, asked = View.new(), nil
	View.tell(V, text({}), 10, true)
	local wall = function(from, to) asked = from; return to.y > 500 and { x = from.x, y = 500, z = from.z } or nil end
	for i = 0, 200 do local c = see(V, 10 + i / 60, { wall = wall }); check.eq(c.eye.y <= 500.001, true) end
	check.near(asked.y, see(V, 10 + 200 / 60, { wall = wall }).look.y, 60)
end)

check.run("the end: he is drawn a little behind, so the view waits for that moment; out of the fight, or dead: at once", function()
	local V = View.new()
	View.tell(V, text({}), 10, true); see(V, 10.5)
	View.tell(V, text({ scope = false, seq = 3, t = 17 }), 17.02, true)
	check.eq(View.on(V, 16.95), true); check.eq(see(V, 16.95, { at = false }) ~= nil, true, "without an aim: the last one")
	check.eq(View.on(V, 17.03), false); check.eq(see(V, 17.03), nil)
	V = View.new(); View.tell(V, text({}), 10, true); View.tell(V, "", 17, true)
	check.eq(View.on(V, 16.95), true, "all of it over in one word: the same"); check.eq(View.on(V, 17.01), false)
	V = View.new(); View.tell(V, text({}), 10, true); View.tell(V, "", 17, false)
	check.eq(View.on(V, 16.95), false); check.eq(View.pic(V, 17, 16.95), nil)
	V = View.new(); View.tell(V, text({}), 10, true); View.clear(V)
	check.eq(View.on(V, 11), false); View.tell(V, text({}), 11, true); check.eq(View.on(V, 11), false, "the scope he died in does not come back")
	View.tell(V, text({ seq = 2, t = 13 }), 13, true); check.eq(View.on(V, 13.5), false, "nor with a new picture of it")
	View.tell(V, text({ t0 = 30, t = 30 }), 30, true); check.eq(View.on(V, 30), true, "the next one does")
end)

check.run("no word of the end ever comes: the view goes when the drawn clock is past it all the same", function()
	local V = View.new()
	View.tell(V, text({}), 10, true); View.tell(V, "", 500, true) -- (a clock that jumped)
	check.eq(View.on(V, 11), false)
end)

check.run("the picture: gold at once (Break is open), the first and the last with the drawn frame; frames of KH2; gone with the word", function()
	local V = View.new()
	View.tell(V, text({}), 10, true)
	check.eq(View.pic(V, 10.05, 9.95), nil)
	local s, f = View.pic(V, 10.6, 10.5); check.eq(s, 0); check.near(f, 30, 1e-6)
	View.tell(V, text({ seq = 2, t = 13 }), 13.01, true)
	s, f = View.pic(V, 13.01, 12.91); check.eq(s, 2); check.near(f, 0.6, 1e-6)
	View.tell(V, text({ seq = 1, t = 14 }), 13.99, true); s, f = View.pic(V, 13.99, 13.9); check.eq(s, 1); check.eq(f, 0, "never before its first")
	View.tell(V, text({ scope = false, seq = 3, t = 17 }), 17.02, true)
	s, f = View.pic(V, 17.02, 16.92); check.eq(s, 1, "the one before, until then"); check.near(f, 3.02 * 60, 1e-6)
	s, f = View.pic(V, 17.2, 17.1); check.eq(s, 3); check.near(f, 6, 1e-6)
	View.tell(V, "", 18, true); check.eq(View.pic(V, 18.2, 18.1), nil)
end)

check.run("the picture's place glides from number to number, and starts where it starts", function()
	local V = View.new()
	View.tell(V, text({ x = 4, y = -4 }), 10, true)
	local _, _, x, y = View.pic(V, 10.2, 10.1); check.eq(x, 4); check.eq(y, -4)
	View.tell(V, text({ x = 5, y = -4 }), 10.2, true)
	_, _, x = View.pic(V, 10.21, 10.11); check.eq(x > 4 and x < 5, true)
	_, _, x = View.pic(V, 10.7, 10.6); check.near(x, 5, 0.01)
end)

check.run("a white for all comes to one without a scope; he has no view and no aim", function()
	local V = View.new()
	View.tell(V, text({ scope = false, seq = 4, t = 50 }), 50, true)
	check.eq(View.on(V, 51), false); check.eq((View.pic(V, 50.1, 50)), 4)
end)

check.run("a whole scope for 1, 4 and 8 fighters: only its target has a view, nobody an error", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local f, st = X.fight(n)
		local h, V, seen, pics = X.hooks("sv_xigbar_scope", f), {}, {}, {}
		for i = 1, n do V[i], seen[i], pics[i] = View.new(), 0, {} end
		for g = 0, 460 do
			X.scope(st, n, g); X.frame(h, f)
			for i = 1, n do
				local p, t = f.ply[i].nw2, f.t - LAG
				View.tell(V[i], p.kh2sora_xigview or "", f.t, true)
				if see(V[i], t, { at = p.kh2sora_xigaim, zoom = p.kh2sora_xigzoom }) then seen[i] = seen[i] + 1 end
				local s = View.pic(V[i], f.t, t)
				if s then pics[i][s] = (pics[i][s] or 0) + 1 end
			end
		end
		check.near(seen[n], 401, 2)
		for s = 0, 3 do check.eq((pics[n][s] or 0) > 20, true, "picture " .. s) end
		for i = 1, n - 1 do check.eq(seen[i], 0); check.eq(next(pics[i]), nil) end
	end
end)

check.run("how much larger the white is drawn so that it covers any screen: 4:3, 5:4, Steam Deck, 16:9, 21:9, 32:9", function()
	local Layout = require("kh2sora.core.hudlayout")
	for _, s in ipairs({ { 1024, 768 }, { 1280, 1024 }, { 1280, 800 }, { 1920, 1080 }, { 3440, 1440 }, { 5120, 1440 } }) do
		for _, cover in ipairs({ 256, 343 }) do
			local L = Layout.frame(s[1], s[2])
			local k = View.cover(cover, s[1] / L.ux, s[2] / L.unit)
			check.eq(k >= 1 and cover * k * L.ux * 2 >= s[1] - 0.01 and 2 * 208 * k * L.unit >= s[2] - 0.01, true)
		end
	end
	check.eq(View.cover(343, 600, 416), 1)
end)
