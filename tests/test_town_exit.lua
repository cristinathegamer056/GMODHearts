-- The closed ways out of Twilight Town (town plan Task 11): core/townexit.lua (how near a wall of kind x is, when the line stands) and cl_townexit.lua
-- under small GMod stubs. Made-up room; KH2Sora.TownArea / TownTable (sh_town.lua) are stubs.
local check = require("lib.check")
local X = require("kh2sora.core.townexit")

-- a wall across the way at x = 500, y -60 .. 60, z 0 .. 200; a normal wall beside it; the ground
local BODY = { { "g", -500, -500, 0, 500, -500, 0, 500, 500, 0, -500, 500, 0 }, { "w", 500, 60, 0, 500, 500, 0, 500, 500, 200, 500, 60, 200 },
	{ "x", 500, -60, 0, 500, 60, 0, 500, 60, 200, 500, -60, 200 } }

check.run("only the walls of kind x count, moved to where the area stands", function()
	local w = X.walls(BODY, { 0, 0, 0 })
	check.eq(#w, 1); check.near(X.near(w, 400, 0, 0), 100, 1e-6); check.near(X.near(w, 450, 300, 0), math.sqrt(50 ^ 2 + 240 ^ 2), 1e-6, "beside it: to its edge, not to its plane")
	check.near(X.near(w, 500, 0, 230), 30, 1e-6, "over it")
	check.near(X.near(X.walls(BODY, { 1000, 0, 50 }), 1400, 0, 50), 100, 1e-6)
	check.near(X.near(X.walls(BODY), 400, 0, 0), 100, 1e-6)
	check.eq(X.near(X.walls({}), 0, 0, 0), math.huge); check.eq(#X.walls(nil), 0)
end)

check.run("three corners, corners the other way round, a wall without any area", function()
	local a = X.walls({ { "x", 0, 0, 0, 0, 100, 0, 0, 0, 100 } })
	check.near(X.near(a, 10, 20, 20), 10, 1e-6); check.near(X.near(a, 0, 100, 100), math.sqrt(50 ^ 2 * 2), 1e-6, "the long edge")
	check.near(X.near(X.walls({ { "x", 0, 0, 100, 0, 100, 0, 0, 0, 0 } }), -10, 20, 20), 10, 1e-6)
	check.near(X.near(X.walls({ { "x", 0, 0, 0, 0, 100, 0, 0, 100, 0 } }), 0, 0, 50), 50, 1e-6, "a line, not everywhere")
end)

check.run("the line: from 100 u on, 3 s, not again for 20 s, also while he stays or comes back", function()
	local st, t0 = X.new(), 1000
	check.eq(X.step(st, 100.5, t0), 0); check.eq(X.step(st, 100, t0) > 0, true)
	check.eq(X.step(st, 100, t0 + 1), 1); check.eq(X.step(st, 900, t0 + 2), 1, "it stays its 3 s when he turns away")
	check.eq(X.step(st, 50, t0 + 3.01), 0)
	for t = 3.1, 22.9, 0.1 do check.eq(X.step(st, t % 1 < 0.5 and 50 or 900, t0 + t), 0, t) end
	check.eq(X.step(st, 900, t0 + 23.1), 0, "away"); check.eq(X.step(st, 50, t0 + 30) > 0, true, "the next time")
	local a, b = X.step(st, 50, t0 + 30.05), X.step(st, 50, t0 + 30.15); check.eq(a > 0 and a < b and b < 1, true, "it fades in"); check.eq(X.step(st, 50, t0 + 32.95) < 1, true, "and out")
end)

-- ---- the glue
local BASE = { x = 0, y = 0, z = 0 }
local hooks, drawn, now, me, area, tables, reads
local function boot(opts)
	opts = opts or {}
	hooks, drawn, now, reads, BASE = {}, {}, 100, 0, { x = 0, y = 0, z = 0 }
	me = { x = 0, alive = true, sora = false, GetPos = function(s) return { x = s.x, y = 0, z = 0 } end, Alive = function(s) return s.alive end }
	area = { id = "sandlot", at = { 0, 0, 0 } }
	tables = { tt04 = { body = BODY }, tt05 = { body = {} } }
	_G.CLIENT, _G.SERVER = true, false
	_G.hook = { Add = function(ev, id, fn) hooks[ev] = fn; check.eq(id, "kh2sora_townexit") end, Remove = function(ev) hooks[ev] = nil end }
	_G.IsValid = function(e) return type(e) == "table" and not e.gone end
	_G.LocalPlayer = function() return me end
	_G.CurTime = function() return now end
	_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
	_G.TEXT_ALIGN_CENTER = 1
	_G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
	_G.surface = { CreateFont = function() end }
	_G.draw = { SimpleTextOutlined = function(t, _, x, y, c) drawn[#drawn + 1] = { t, x, y, c.a } end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.KH2Sora = { Log = function() end, IsSora = function(p) return p.sora end, TownTable = function(k) reads = reads + 1; return tables[k] end,
		TownArea = function() if area then return area, area.key or "tt04", BASE end end }
	if opts.plain then KH2Sora.TownPlain = function(p) check.eq(p, me); return true end end
	dofile("addon/kh2sora/lua/kh2sora/cl_townexit.lua")
end
local function frames(s) local n = 0; for _ = 1, math.floor(s * 60 + 0.5) do now = now + 1 / 60; drawn = {}; if hooks.HUDPaint then hooks.HUDPaint() end; n = n + #drawn end return n end

check.run("other maps: no hook until the town is put up, none after it went", function()
	boot(); check.eq(next(hooks), nil); check.eq(reads, 0)
	KH2Sora.TownExits(true); check.eq(hooks.HUDPaint ~= nil, true); KH2Sora.TownExits(true); KH2Sora.TownExits(false); check.eq(next(hooks), nil)
end)

check.run("coming near: the line for 3 s, for a normal player as for Sora; then 20 s nothing", function()
	for _, sora in ipairs({ false, true }) do
		boot(); me.sora = sora; KH2Sora.TownExits(true)
		check.eq(frames(5), 0, "in the middle"); me.x = 420
		local n = frames(1); check.eq(n > 50, true); check.eq(drawn[1][1], "This way is closed right now."); check.eq(drawn[1][2], 960)
		n = n + frames(21); check.near(n / 60, 3, 0.2); check.eq(frames(2) > 50, true, "again after the 20 s")
	end
end)

check.run("the area stands elsewhere (the test command): the walls are there too", function()
	boot(); BASE = { x = 5000, y = 0, z = 0 }; KH2Sora.TownExits(true)
	me.x = 420; check.eq(frames(1), 0); me.x = 5420; check.eq(frames(1) > 50, true)
end)

check.run("nothing: dead, no player yet, no area, no table of his own, a player on the plain floor; another day's table counts at once", function()
	boot(); KH2Sora.TownExits(true); me.x = 420
	me.alive = false; check.eq(frames(1), 0, "dead"); me.alive = true
	local p = me; me = nil; check.eq(frames(1), 0); me = p
	local a = area; area = nil; check.eq(frames(1), 0, "no area"); area = a
	tables.tt04 = nil; check.eq(frames(1), 0, "no table")
	area.key = "tt05"; check.eq(frames(1), 0, "no exit in this one"); tables.tt04 = { body = BODY }; area.key = "tt04"; check.eq(frames(1) > 50, true)
	boot(); KH2Sora.TownExits(true); me.x = 420; KH2Sora.ArenaSkip = function() end; check.eq(frames(1), 0, "a boss fight on the glass: no exit to be seen")
	KH2Sora.ArenaSkip = nil; check.eq(frames(1) > 50, true)
	boot({ plain = true }); KH2Sora.TownExits(true); me.x = 420; check.eq(frames(1), 0)
end)
