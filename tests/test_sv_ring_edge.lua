-- sv_ring.lua RingRoom: the edge of a boss's room from this server's own build, for the fight and for every client. Made-up numbers, no KH2 data.
local check = require("lib.check")
local Ring = require("kh2sora.core.ring")
local U = require("kh2sora.core.units").khcm_to_u
local logs, tbl, reads = {}, nil, 0
_G.SERVER = true
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.GetConVar = function() return nil end
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
local function load()
	logs, reads = {}, 0
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, GenLoad = { read = function(_, rel, o) check.eq(rel, "kh2sora/gen/arena_sephiroth.lua"); check.eq(o.once, true); reads = reads + 1; return tbl end } }
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_ring.lua"))()
end
local function round(r) local t = {} for i = 1, 72 do t[i] = r end return t end
local function boss(yaw) local e = { yaw = yaw }; function e:SetRingEdge(s) self.edge = s end; function e:GetRingEdge() return self.edge or "" end; function e:GetRingYaw() return self.yaw end; return e end

check.run("his edge: on the ring, on his entity, and the way of a held fighter a body's width before it", function()
	local t = round(1400); t[1] = 1200
	tbl = { v = 1, sephiroth = { edge = t, cam = round(2000) } }
	load()
	for n = 1, 2 do
		local ring, e = { x = 0, y = 0, z = 5, r = 600, stop = 420, leap = 700 }, boss(90)
		local room = KH2Sora.RingRoom(ring, e, "sephiroth")
		check.near(Ring.reach_at(ring, 0, 9), U(1200), 0.3, "ahead = his yaw"); check.near(ring.self, U(150), 1e-6); check.eq(ring.inset, nil); check.eq(ring.stop, nil)
		check.near(room.inset, U(90), 1e-6); check.eq(room.z, 5); check.eq(room.r, 600); check.near(Ring.reach_at(room, 0, 9), U(1200), 0.3)
		local c = KH2Sora.RingClamp(room, nil, { x = 0, y = 900, z = 5 }); check.near(Ring.depth(room, c.x, c.y), U(90), 0.05)
		check.eq(Ring.room(e).cam ~= nil, true, "the camera's wall goes along")
	end
	check.eq(reads, 1, "read once"); check.eq(#logs, 2); check.eq(logs[1]:match("^BOSS ring edge=(%d+)%.%.(%d+)"), "1200")
end)

check.run("no table, a damaged one, another boss: a circle, the same for everybody", function()
	for _, bad in ipairs({ false, { v = 1 }, { v = 2, sephiroth = { edge = round(1400) } }, { v = 1, sephiroth = { edge = { 1, 2 } } }, { v = 1, sephiroth = {} } }) do
		tbl = bad or nil
		load()
		local ring, e = { x = 0, y = 0, z = 5, r = 600, stop = 420 }, boss(0)
		check.eq(KH2Sora.RingRoom(ring, e, "sephiroth"), nil); check.eq(ring.edge, nil); check.eq(ring.stop, 420); check.eq(e.edge, nil); check.eq(#logs, 1)
	end
	tbl = { v = 1, axel = {} } load()
	check.eq(KH2Sora.RingRoom({ r = 1 }, boss(0), "axel"), nil); check.eq(reads, 0); check.eq(#logs, 0, "his room is round")
end)

-- what stops his orbs and meteors (Sephiroth plan Task 6): KH2's rock, only in KH2's arena
local ROCK = { { 500, 0, 1500, -500, 0, 1500, -500, 1000, 1500, 500, 1000, 1500 } } -- (left, up, ahead) open side: to the middle
local function flying(rock, players)
	tbl = { v = 1, sephiroth = { edge = round(1300), rock = rock } }
	load()
	_G.CurTime = function() return 5 end
	_G.player = { GetAll = function() return players end }
	local ring, e = { x = 0, y = 0, z = 0, r = 600 }, boss(0)
	for _, p in ipairs(players) do
		p.GetNW2Entity = function(_, k) check.eq(k, "kh2sora_boss"); return p.out and {} or e end
		p.GetInfoNum = function(_, k, d) if k == "kh2sora_boss_room" then return p.room or d end check.eq(k, "kh2sora_boss_arena"); return p.on or d end
		p.IsBot = function() return p.bot == true end
	end
	local room = KH2Sora.RingRoom(ring, e, "sephiroth")
	check.eq(room ~= nil, true); check.eq(e.edge:find("-500", 1, true), nil, "the clients do not get it")
	return function(up) return (Ring.world(ring).hit({ x = 0, y = -up, z = 1200 }, { x = 0, y = -up, z = 1600 })) end, ring
end
check.run("the rock is there when somebody of the fight sees it, not for watchers or bots, always up in the hidden arena", function()
	check.eq(flying(ROCK, { {} })(100), true); check.eq(flying(ROCK, { { on = 0 } })(100), false, "the normal map"); check.eq(flying(ROCK, { { on = 0 }, { on = 1 } })(100), true)
	check.eq(flying(ROCK, { { on = 0 }, { on = 1, out = true } })(100), false); check.eq(flying(ROCK, { { on = 0 }, { bot = true } })(100), false)
	check.eq(flying(ROCK, { { room = 0 } })(100), false, "his own build has no such room: he fights on the normal map"); check.eq(flying(ROCK, { { room = 0 }, {} })(100), true)
	local hit = flying(ROCK, { { on = 0 } }); KH2Sora.TownArenaUp = function() return true end
	check.eq(flying(ROCK, { { on = 0 } })(100), false)
	local h2 = flying(ROCK, { { on = 0 } }); KH2Sora.TownArenaUp = function() return true end; check.eq(h2(100), true)
	check.eq(flying(nil, { {} })(100), false, "a build from before"); check.eq(#logs, 1)
	for _, bad in ipairs({ 5, { 5 }, { { 1, 2, 3 } }, { { 0 / 0, 0, 1500, 500, 0, 1500, 500, 1000, 1500 } }, { { "a", 0, 1500, 500, 0, 1500, 500, 1000, 1500 } } }) do check.eq(flying(bad, { {} })(100), false); check.eq(#logs, 2) end
end)

-- a room with several shapes (Xigbar's): the walls, the rock and the text for the clients change together. BossGen's row for him is another lane's: made up here
check.run("a room's shapes: 0 at the start, another one in the fight, one that is not in the build changes nothing", function()
	local BossGen = require("kh2sora.core.bossgen")
	local was = BossGen.EDGE.xigbar
	BossGen.EDGE.xigbar = { fighter = 60, self = 80 }
	local function box(w, h) return { w, h, w, -h, -w, -h, -w, h } end
	tbl = { v = 1, xigbar = { rock = ROCK, cam = round(2500), shapes = { { n = 0, line = box(1600, 700), holes = {}, high = 1000, rock = {} },
		{ n = 1, line = box(700, 750), holes = { { 100, 300, 300, 300, 300, 100, 100, 100 } }, high = 900, rock = { { 0, 0, 500, -9, 0, 500, 0, 9, 500 } } } } } }
	logs, reads = {}, 0
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, GenLoad = { read = function(_, rel) check.eq(rel, "kh2sora/gen/arena_xigbar.lua"); reads = reads + 1; return tbl end } }
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_ring.lua"))()
	local ring, e = { x = 0, y = 0, z = 5, r = 800, stop = 420 }, boss(0)
	local room = KH2Sora.RingRoom(ring, e, "xigbar")
	check.eq(room.edge.n, 4); check.eq(#ring.rock, 1); check.eq(ring.wall, 1000); check.eq(Ring.room(e).shape, 0); check.near(room.inset, U(60), 1e-6)
	room = KH2Sora.RingRoom(ring, e, "xigbar", 1)
	check.eq(room.edge.n, 8); check.eq(ring.edge.n, 8); check.eq(#ring.rock, 2); check.eq(ring.wall, 900); check.eq(Ring.room(e).shape, 1); check.near(ring.self, U(80), 1e-6)
	local text = e.edge
	check.eq(KH2Sora.RingRoom(ring, e, "xigbar", 3), nil); check.eq(e.edge, text); check.eq(ring.edge.n, 8); check.eq(logs[#logs]:find("shape 3 is not there", 1, true) ~= nil, true)
	check.eq(KH2Sora.RingRoom(ring, e, "xigbar", 1, true).edge.n, 4, "a normal map: its size alone"); check.eq(Ring.room(e).shape, 1); check.eq(reads, 1)
	BossGen.EDGE.xigbar = was
end)
