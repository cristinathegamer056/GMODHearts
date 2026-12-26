-- core/townpass.lua: two areas with one passage. Made-up numbers; with KH2SORA_TOWN=<addon>/lua/kh2sora/gen also a player's own two tables (never in git), else that test says SKIP.
package.path = "addon/kh2sora/lua/?.lua;" .. package.path
local check = require("lib.check")
local Pass = require("kh2sora.core.townpass")
local Town = require("kh2sora.core.town")

local function up(x, y1, y2, kind) return { kind, x, y1, 0, x, y2, 0, x, y2, 100, x, y1, 100 } end
local function floor(x1, x2) return { "g", x1, -50, 0, x2, -50, 0, x2, 50, 0, x1, 50, 0 } end
-- a ground from x = -200 to 100, its wall at x = 100, the corridor to x = 300; the other area's middle at x = 400
local function ground()
	return { v = 1, key = "aa", body = { floor(-200, 100), up(-200, -50, 50, "w"), up(100, -50, 50, "x"), floor(100, 300) }, attack = { up(50, 0, 9, "w"), up(100, -50, 50, "w") }, camera = {}, entries = { { 0, 0, 0, 0, 0 } },
		next = { { to = "bb", at = { 400, 0, 0 }, line = { 200, 0, 50, 1, 0, 60, 100, -50, 50 }, gates = { 3 }, attack = { 2 }, camera = {}, walls = { { "w", 100, 50, 0, 300, 50, 0, 300, 50, 100, 100, 50, 100 } } } } }
end
local function door() return Pass.door(ground().next[1], { 10, 20, 0 }, { -100, -80, 0 }, { 300, 80, 200 }) end

check.run("a table without a passage is as it was", function()
	local t = ground(); t.next = nil
	check.eq(Pass.check(t), true)
	check.eq(#Pass.pieces(Town, t, 2), #Town.pieces(t, 2)); check.eq(Pass.gone(t, "body", { true }), nil); check.eq(Pass.to(t, "bb"), nil)
	for _, p in ipairs(Pass.pieces(Town, t, 2)) do check.eq(Pass.stands(p, nil), true); check.eq(Pass.stands(p, { true }), true) end
end)

check.run("closed: the wall stands; open: it does not, and the sides do", function()
	local t = ground()
	check.eq(Pass.check(t), true)
	local function kinds(open)
		local n = {}
		for _, p in ipairs(Pass.pieces(Town, t, 2)) do
			if Pass.stands(p, open) then for _, f in ipairs(p.faces) do n[f[1]] = (n[f[1]] or 0) + 1 end end
		end
		return n
	end
	local n = kinds(nil); check.eq(n.g, 2); check.eq(n.w, 1); check.eq(n.x, 1)
	n = kinds({ true }); check.eq(n.g, 2); check.eq(n.w, 2); check.eq(n.x, nil)
	check.eq(Pass.pieces(Town, t, 2)[1].door, nil, "piece 1 draws the area: always there")
	check.eq(Pass.gone(t, "body", nil), nil); check.eq(Pass.gone(t, "body", { true })[3], true); check.eq(Pass.gone(t, "body", { true })[2], nil)
	check.eq(Pass.gone(t, "attack", { true })[2], true); check.eq(Pass.gone(t, "attack", { true })[1], nil); check.eq(Pass.gone(t, "camera", { true }), nil); check.eq(Pass.gone(t, "attack", {}), nil)
	check.eq(#t.body, 4, "the table stays whole")
end)

check.run("a row that is not whole", function()
	for name, f in pairs({ gate = function(r) r.gates = { 2 } end, none = function(r) r.gates = {} end, twice = function(r) r.gates = { 3, 3 } end, out = function(r) r.gates = { 9 } end,
		at = function(r) r.at = { 1, 2 } end, nan = function(r) r.at[1] = 0 / 0 end, line = function(r) r.line[9] = nil end, walls = function(r) r.walls[1][5] = "x" end, to = function(r) r.to = nil end, attack = function(r) r.attack = { 7 } end, camera = function(r) r.camera = nil end }) do
		local t = ground(); f(t.next[1])
		check.eq(Pass.check(t), nil, name)
	end
	local t = ground(); t.next = 5; check.eq(Pass.check(t), nil)
end)

check.run("which area: the middle of the passage, and only within the other's box", function()
	local d = door() -- (middle at x = 210, y = 20; the other's box x 310 .. 710)
	check.eq(Pass.beyond(d, 209, 20), false); check.eq(Pass.beyond(d, 320, 20), true); check.eq(Pass.beyond(d, 709, 20), true)
	check.eq(Pass.beyond(d, 800, 20), false, "farther out is the first area's again"); check.eq(Pass.beyond(d, 400, 200), false)
	local wide = Pass.door(ground().next[1], { 10, 20, 0 }, { -250, -80, 0 }, { 300, 80, 200 })
	check.eq(Pass.beyond(wide, 210.1, 20), true, "changes in the middle"); check.eq(Pass.beyond(wide, 209.9, 20), false)
end)

check.run("in the passage: both areas show it; how far on the way", function()
	local d = Pass.door(ground().next[1], { 0, 0, 0 }, { -300, -80, 0 }, { 300, 80, 200 })
	for x, want in pairs({ [50] = false, [150] = true, [250] = true, [350] = false }) do check.eq(Pass.inside(d, x, 0, 0), want, x) end
	check.eq(Pass.inside(d, 150, 0, 500), false, "over the passage") check.eq(Pass.inside(d, 150, 70, 0), false, "beside it") check.eq(Pass.inside(d, 150, 0, -6), true, "feet a little low")
	check.eq(Pass.inside(d, 90, 0, 0), false) check.eq(Pass.inside(d, 90, 0, 0, 24), true, "a body beside its end") check.eq(Pass.inside(d, 70, 0, 0, 24), false)
	check.eq(Pass.far(d, 200, 30, 90), 50) check.eq(Pass.along(d, 150, 40), -50) check.eq(Pass.along(d, 230, 0), 30)
end)

check.run("two tables about each other; the grounds as one", function()
	local a = { at = { 400, 1.5, 0 } }
	check.eq(Pass.fits(a, { at = { -400, -1.5, 0 } }), true) check.eq(Pass.fits(a, { at = { -400, -1.6, 0 } }), false)
	local t, u = ground(), ground()
	local g = Pass.one({ { t = t, at = { 10, 0, 0 }, open = { true } }, { t = u, at = { 410, 5, 1 } } })
	check.eq(#g.body, 4 - 1 + 1 + 4, "without the closing wall, with the side; the other as it is") check.eq(#g.entries, 2)
	check.eq(g.body[5][2], 200, "moved") check.eq(g.body[5][3], -45) check.eq(g.body[5][4], 1) check.eq(g.entries[2][2], 400) check.eq(g.key, "aa")
	check.eq(t.body[1][2], -200, "the tables stay as they are")
end)

check.run("a player's own two tables", function()
	local dir = os.getenv("KH2SORA_TOWN")
	if not dir then return print("SKIP: KH2SORA_TOWN is not set") end
	local a, b = dofile(dir .. "/town_tt03.lua"), dofile(dir .. "/town_tt02.lua")
	for t, to in pairs({ [a] = "tt02", [b] = "tt03" }) do check.eq(Town.check(t, t.key), true); check.eq(Pass.check(t), true); check.eq(Pass.to(t, to) ~= nil, true) end
	local ra, rb = Pass.to(a, "tt02"), Pass.to(b, "tt03")
	local d = Pass.door(ra, { 0, 0, 0 }, Town.box(b))
	local e = Pass.door(rb, ra.at, Town.box(a))
	check.near(d.x, e.x, 0.01); check.near(d.y, e.y, 0.01); check.near(d.nx, -e.nx, 0.001)
	for _, p in ipairs(a.entries) do check.eq(Pass.beyond(d, p[2], p[3]), false, "the alley's entries"); check.eq(Pass.beyond(e, p[2], p[3]), true, "from the other side") end
	for _, p in ipairs(b.entries) do check.eq(Pass.beyond(d, p[2] + ra.at[1], p[3] + ra.at[2]), true, "the Usual Spot's entries") end
end)

check.run("how much the other area's haze counts: half in the middle from both sides, nothing at the ends and beside the passage", function()
	local d = { x = 100, y = 0, z = 0, nx = 1, ny = 0, wide = 50, deep = 200, low = -10, high = 100 }
	check.near(Pass.share(d, 100, 0, false), 0.5, 1e-9) check.near(Pass.share(d, 100, 0, true), 0.5, 1e-9)
	check.near(Pass.share(d, 0, 30, false), 0.25, 1e-9) check.near(Pass.share(d, 200, 30, true), 0.25, 1e-9)
	check.eq(Pass.share(d, -100, 0, false), 0) check.eq(Pass.share(d, 300, 0, true), 0) check.eq(Pass.share(d, -900, 0, false), 0) check.eq(Pass.share(d, 900, 0, true), 0)
	check.eq(Pass.share(d, 100, 500, false), 0) local a, b = Pass.share(d, 50, 60, false), Pass.share(d, 50, 50, false) check.eq(a > 0 and a < b, true, "no jump at its side")
end)
