-- Twilight Town, a player without the right build (plan 2026-12-24, Task 7): who stands on the map's plain floor, on both sides alike, where he is put, what
-- he reads, and that the ground counts in none of his own traces. Under lib/town_stub.lua, on a made-up room.
local check = require("lib.check")
local Stub = require("lib.town_stub")
local Room = require("lib.town_room")
local Town = require("kh2sora.core.town")
local new, V = Stub.new, Stub.V
local GROUND, PICTURE = "kh2sora/gen/town_tt04.lua", "kh2sora/gen/town_tt04_pic.lua"
local OTHER = Room.text(Room.room({ bench = false }))
local FLOOR = Town.FLOOR
local function said(W, pat) local n = 0 for _, l in ipairs(W.logs) do if l:find(pat) then n = n + 1 end end return n end

-- a server, one player on it, and that player's own PC: his word goes one way, his networked values the other
local function link(o)
	o = o or {}
	local W = new({ max = 8, cv = o.cv, disk = o.server })
	local C = new({ server = false, all = o.all, net = W.net, disk = o.disk, cv = o.cv, nomesh = o.nomesh })
	local L = { W = W, C = C }
	C.nomesh = o.nomesh
	W.use() L.p = W.player({ has = false }) W.spawn(L.p)
	C.use() L.me = C.player({ nw2 = L.p.nw2 })
	function L.net(n)
		for _ = 1, n or 1 do
			C.use()
			if not L.copies or #C.pieces() ~= #W.pieces() then for _, e in ipairs(C.pieces()) do e:Remove() end C.tick() L.copies = C.mirror(W) end
			C.tick()
			for _, e in ipairs(C.pieces()) do e:Think() end
			local says = C.cv.kh2sora_town_has
			W.use()
			if says and says ~= "" then L.p.has = says end
			W.tick()
		end
	end
	function L.both() W.use() local a = W.KH2Sora.TownPlain(L.p) C.use() return a, C.KH2Sora.TownPlain(L.me) end
	return L
end
local function collide(W, a, b) W.use() return W.run("ShouldCollide", a, b), W.run("ShouldCollide", b, a) end

-- ------------------------------------------------------------------ the rule
check.run("the rule: the server's ground in his list = the ground; another one, none, no word yet, or no ground on the server = the plain floor", function()
	local s = Town.tag("tt04", "0a1b2c3d")
	check.eq(Town.plain(s, s), false)
	check.eq(Town.plain("tt04:0a1b2c3d tt05:11111111", s), false); check.eq(Town.plain("tt05:11111111 tt04:0a1b2c3d", s), false, "the order is nothing")
	check.eq(Town.plain("tt04:ffffffff tt05:0a1b2c3d", s), true, "another version, although the other day's number is the same")
	check.eq(Town.plain("tt04:0a1b2c3d4", s), true); check.eq(Town.plain("xtt04:0a1b2c3d", s), true)
	for _, no in ipairs({ "", "none" }) do check.eq(Town.plain(no, s), true) end
	check.eq(Town.plain(nil, s), true)
	check.eq(Town.plain(s, nil), true, "the server has none: all alike")
end)

-- ------------------------------------------------------------------ half a build
check.run("his word: the Sandlot's two days in full, all other grounds in six letters each; all of the town fits into a ConVar; an older word is understood", function()
	local has, n = {}, 0
	for _, a in ipairs(Town.AREAS) do for _, k in ipairs(a.days) do n = n + 1 has[k] = ("%08x"):format(0x9e3779b9 * n % 2 ^ 32) end end
	local word = Town.word(has)
	check.eq(n, 33) check.eq(#word <= 240, true, #word .. " letters") check.eq(word:find('[^%w:+ ]'), nil, "nothing the console minds")
	check.eq(word:sub(1, 27), "tt04:" .. has.tt04 .. " tt05:" .. has.tt05, "as an older server reads it")
	for k, h in pairs(has) do
		check.eq(Town.plain(word, Town.tag(k, h)), false, k)
		check.eq(Town.plain(word, Town.tag(k, ("%08x"):format((tonumber(h, 16) + 1) % 2 ^ 32))), true, k .. " of another build")
		local less = {} for q, v in pairs(has) do if q ~= k then less[q] = v end end
		check.eq(Town.plain(Town.word(less), Town.tag(k, h)), true, k .. " is not there") for q, v in pairs(less) do check.eq(Town.plain(Town.word(less), Town.tag(q, v)), false, q) end
	end
	check.eq(Town.word({}), "none") check.eq(Town.word({ tt07 = "0a1b2c3d" }):find("tt"), nil) check.eq(Town.plain(Town.word({ tt07 = "0a1b2c3d" }), "tt07:0a1b2c3d"), false)
	check.eq(Town.plain("tt04:0a1b2c3d tt05:11111111 tt03:22222222 tt07:33333333", "tt03:22222222"), false, "the word of a version before this one")
	check.eq(Town.plain("+", "tt03:22222222"), true) check.eq(Town.plain("+0", "tt03:22222222"), true) check.eq(Town.word({ room = "0a1b2c3d" }), "room:0a1b2c3d", "a key of another make stays as it is")
end)

check.run("half a build: ground without pictures is the town's ground; pictures without ground, another version's, a broken one, none: the plain floor, on both sides", function()
	local whole = Room.text(Room.room())
	local pic = "return { v = 1, key = 'tt04', layers = {} }"
	for name, c in pairs({
		whole = { { [GROUND] = whole, [PICTURE] = pic }, false }, ["ground without pictures"] = { { [GROUND] = whole }, false },
		["pictures without ground"] = { { [PICTURE] = pic }, true }, ["another version"] = { { [GROUND] = OTHER, [PICTURE] = pic }, true },
		broken = { { [GROUND] = "return {" }, true }, ["not whole"] = { { [GROUND] = "return { v = 1, key = 'tt04', body = {} }" }, true }, none = { {}, true },
	}) do
		local L = link({ disk = c[1] })
		L.net(4)
		local sv, cl = L.both()
		check.eq(sv, c[2], name); check.eq(cl, c[2], name .. ": his own PC")
		check.eq(L.p.pos.z, (c[2] and FLOOR or 0) + 1, name .. ": his height")
		local want = nil if c[2] then want = false end
		for _, side in ipairs({ { L.W, L.p }, { L.C, L.me } }) do
			local W, p = side[1], side[2]
			for _, e in ipairs(W.pieces()) do
				local a, b = collide(W, p, e)
				check.eq(a, want, name); check.eq(b, a, name .. ": asked the other way round")
				check.eq(e.check, true, "the engine asks for this piece")
			end
			if c[2] then check.eq(p.check, true, name) end
			check.eq(collide(W, p, p), nil, "two players")
		end
		check.eq(L.C.pieces()[1].built, not c[2] and true or nil, name)
	end
end)

check.run("he says what he has of every day, once, and none when he has none", function()
	local b = Room.text(Room.room({ key = "tt05" }))
	local L = link({ disk = { [GROUND] = Room.text(Room.room()), ["kh2sora/gen/town_tt05.lua"] = b } })
	L.net(5)
	check.eq(#L.C.ran, 1); check.eq(L.C.ran[1][1], "kh2sora_town_has")
	check.eq(L.C.ran[1][2]:match("^tt04:%x+ tt05:%x+$") ~= nil, true, L.C.ran[1][2])
	L = link({ disk = {} }); L.net(5); check.eq(#L.C.ran, 1); check.eq(L.C.ran[1][2], "none")
end)

check.run("on the town's map with the switch on he says it while the map loads, before there is any ground", function()
	local W = new()
	local C = new({ server = false, net = W.net }); C.tick()
	check.eq(#C.ran, 1); check.eq(Town.plain(C.cv.kh2sora_town_has, Town.tag("tt04", W.net[GROUND])), false)
	C = new({ server = false, cv = { kh2sora_feature_town = "0" } }); C.tick(3); check.eq(#C.ran, 0, "switch 0"); check.eq(C.cv.kh2sora_town_has, nil); check.eq(C.reads, 0)
	C = new({ server = false, map = "gm_construct" }); C.tick(3); check.eq(#C.ran, 0, "another map"); check.eq(C.cv.kh2sora_town_has, nil); check.eq(C.reads, 0)
end)

check.run("the word gets lost: a player who has the ground and stands on the plain floor says it again", function()
	local L = link()
	L.C.use(); L.C.mirror(L.W); L.C.tick(); L.W.use(); L.W.tick() -- (the server hears nothing)
	L.C.use()
	for _ = 1, 64 * 3 do L.C.tick() for _, e in ipairs(L.C.pieces()) do e:Think() end end
	check.eq(#L.C.ran >= 3, true, "again"); check.eq(#L.C.ran < 8, true, "not every frame: " .. #L.C.ran)
	check.eq(L.C.ran[2][2], "again", "the same word twice is no news to the engine"); check.eq(L.C.ran[3][2], L.C.ran[1][2])
	L = link({ disk = {} }); L.net(64 * 5); check.eq(#L.C.ran, 1, "who has none said so")
end)

check.run("Setup has run during the game: he says what stands on his PC now, once, and both sides agree", function()
	local REL5 = "kh2sora/gen/town_tt05.lua"
	local five = Room.text(Room.room({ key = "tt05" }))
	local newer = five .. " "
	for name, c in pairs({ ["the host's own PC, a new ground"] = { newer, newer, false, 2 }, ["the server's alone"] = { newer, five, true, 1 }, ["his alone"] = { five, newer, true, 2 },
		["his is gone"] = { five, nil, true, 2 }, ["no change"] = { five, five, false, 1 } }) do
		local whole = Room.text(Room.room())
		local mine, theirs = { [GROUND] = whole, [REL5] = five }, { [GROUND] = whole, [REL5] = five }
		local L = link({ disk = mine, server = theirs })
		L.net(4)
		check.eq((L.both()), false, name)
		theirs[REL5], mine[REL5] = c[1], c[2]
		L.C.set("kh2sora_town_day", "1"); L.W.use(); L.W.set("kh2sora_town_day", "1"); L.W.tick(42)
		L.copies = nil
		L.net(64 * 5)
		local sv, cl = L.both()
		check.eq(L.C.pieces()[1]:GetKey(), "tt05", name); check.eq(L.C.pieces()[1].built, not c[3] and true or nil, name .. ": solid on his PC")
		check.eq(sv, c[3], name); check.eq(cl, c[3], name .. ": his own PC")
		if not c[3] then check.eq(L.p.pos.z, 1, name .. ": on the ground, not under it") end -- (who loses it falls the 4 u: nothing falls in the stub)
		check.eq(#L.C.ran, c[4], name .. ": words")
		-- the normal day again: that ground is his as before
		L.C.set("kh2sora_town_day", "0"); L.W.use(); L.W.set("kh2sora_town_day", "0"); L.W.tick(42)
		L.copies = nil
		L.net(64 * 5)
		check.eq((L.both()), false, name .. ": back"); check.eq(#L.C.ran, c[4], name .. ": no more words")
	end
end)

check.run("his own PC cannot make the ground solid: he says none, and stands on the plain floor", function()
	local L = link({ nomesh = true })
	L.net(64 * 4)
	local sv, cl = L.both()
	check.eq(sv, true); check.eq(cl, true); check.eq(L.C.cv.kh2sora_town_has, "none"); check.eq(#L.C.ran, 2, "and it stays so")
end)

-- ------------------------------------------------------------------ when the answer comes
check.run("the answer comes after he spawned: once onto the right floor, never into the ground; then nothing moves him", function()
	local W = new()
	local p = W.spawn(W.player({ has = false }))
	check.eq(W.KH2Sora.TownPlain(p), true); check.eq(p.pos.z, FLOOR + 1); check.eq(p.moved, 1)
	W.tick(20); check.eq(p.moved, 1)
	p.has = "tt04:" .. W.net[GROUND]; W.tick()
	check.eq(W.KH2Sora.TownPlain(p), false); check.eq(p.nw2.kh2sora_town_plain, false); check.eq(p.pos.z, 1); check.eq(p.moved, 2); check.eq(p.vel, V(0, 0, 0)); check.eq(p.resets[1], "tp")
	p.on = W.pieces()[1]; W.tick(100); check.eq(p.moved, 2); check.eq(p.rules, 2, "the engine is told at each change, and only then")
	-- no build: he stays
	local q = W.spawn(W.player({ has = false })); q.has = "none"; W.tick(100); check.eq(q.moved, 1); check.eq(q.rules, 1); check.eq(q.pos.z, FLOOR + 1)
	-- the answer is there first: the right floor at once
	p = W.spawn(W.player()); check.eq(p.pos.z, 1); W.tick(50); check.eq(p.moved, 1); check.eq(p.rules, 0)
end)

check.run("the answer comes while he flies, sits or is dead: he is not moved, and his next life is on the ground", function()
	local W = new()
	for name, f in pairs({ fly = function(p) p.mt = MOVETYPE_NOCLIP end, seat = function(p) p.car = true end, dead = function(p) p.alive = false end }) do
		local p = W.spawn(W.player({ has = false }))
		f(p); p.has = nil; W.tick(10)
		check.eq(W.KH2Sora.TownPlain(p), false, name); check.eq(p.moved, 1, name); check.eq(p.car, name == "seat" and true or nil, name)
		p.mt, p.car = MOVETYPE_WALK, false; W.spawn(p); check.eq(p.pos.z, 1, name)
	end
end)

check.run("the ground comes back, he runs far off, the fall: a player on the plain floor", function()
	local W = new()
	local p = W.spawn(W.player({ has = "none" }))
	p.pos = V(100, 100, FLOOR); W.tick(5)
	W.cleanup(); W.tick(5); check.eq(p.moved, 1, "the ground that comes back is not in him")
	p.pos = V(100, 100, -5000); W.tick(); check.eq(p.moved, 2); check.eq(p.pos.z, FLOOR + 1)
	W.set("kh2sora_feature_town", "0"); W.tick()
	check.eq(W.KH2Sora.TownPlain(p), false, "no town, no question"); check.eq(p.nw2.kh2sora_town_plain, false); check.eq(W.count(), 0); check.eq(p.moved, 2)
	W.set("kh2sora_feature_town", "1"); W.tick(3); check.eq(W.KH2Sora.TownPlain(p), true); check.eq(p.moved, 2, "he stands on that floor already")
end)

check.run("the test command on another map: who has no ground stays on that map's own", function()
	local W = new({ map = "gm_flatgrass", floor = -12800, cv = { kh2sora_feature_town = "0", kh2sora_debug_tools = "1" } })
	local host, guest = W.player({ host = true }), W.player({ has = "none", x = 5, y = 5, z = -12800 })
	W.command("kh2sora_dbg_town", host, "1"); W.tick(100)
	check.eq(host.pos.z > -10000, true); check.eq(guest.moved, nil); check.eq(W.KH2Sora.TownPlain(guest), true)
	W.run("PlayerSpawn", guest, false); check.eq(guest.moved, nil)
end)

-- ------------------------------------------------------------------ many
check.run("eight players, two of them without the ground, and a bot: each his own answer, the same on every PC, nobody in another", function()
	local W = new({ max = 16 })
	local list = {}
	for i = 1, 8 do list[i] = W.spawn(W.player({ has = i == 3 and "none" or i == 6 and "tt04:00000000" or nil })) end
	list[9] = W.spawn(W.player({ bot = true }))
	W.tick(10)
	local C = new({ server = false, net = W.net })
	local his = {}
	for i, p in ipairs(list) do his[i] = C.player({ nw2 = p.nw2 }) end
	C.mirror(W)
	for i, p in ipairs(list) do
		local plain = i == 3 or i == 6
		check.eq(W.KH2Sora.TownPlain(p), plain, i); check.eq(C.KH2Sora.TownPlain(his[i]), plain, i .. " on another's PC"); check.eq(p.pos.z, (plain and FLOOR or 0) + 1, i)
		check.eq(collide(C, his[i], C.pieces()[1]) == false, plain, i)
		for j = 1, i - 1 do local q = list[j].pos check.eq(math.max(math.abs(p.pos.x - q.x), math.abs(p.pos.y - q.y)) >= 32, true, i .. " and " .. j) end
	end
	check.eq(said(W, "^TOWN ply=%d+ plain="), 8, "one line for each answer, none for the bot")
	-- the ground goes: nothing of it stays on their PCs
	for _, e in ipairs(C.pieces()) do e:Remove() end
	C.tick(3); check.eq(C.count(), 0)
	for i in ipairs(his) do check.eq(C.KH2Sora.TownPlain(his[i]), false, i) end
end)

check.run("everybody's floor is said once, the town's too and a bot's: else a newcomer gets the first player's word on the clients", function()
	local W = new({ max = 8 })
	local none, whole, bot = W.spawn(W.player({ has = "none" })), W.spawn(W.player()), W.spawn(W.player({ bot = true }))
	check.eq(none.nw2.kh2sora_town_plain, true, "who has no ground: at once") check.eq(bot.nw2.kh2sora_town_plain, nil)
	W.tick(70)
	check.eq(none.nw2.kh2sora_town_plain, true) check.eq(whole.nw2.kh2sora_town_plain, false) check.eq(bot.nw2.kh2sora_town_plain, false)
	local n, set = 0, bot.SetNW2Bool
	for _, p in ipairs({ none, whole, bot }) do p.SetNW2Bool = function(...) n = n + 1 return set(...) end end
	W.tick(200) check.eq(n, 0, "once")
	local late = W.spawn(W.player()) W.tick(70) check.eq(late.nw2.kh2sora_town_plain, false, "a late joiner")
end)
check.run("the server has no ground: all on the map's floor, nobody is asked, moved or told to run Setup", function()
	local W = new({ disk = {}, dedicated = true })
	local p = W.spawn(W.player()); W.tick(20)
	check.eq(p.moved, nil); check.eq(W.count(), 0); check.eq(p.rules, 0); check.eq(next(p.nw2), nil)
	local C = new({ server = false, all = true, net = W.net, disk = {} })
	C.player(); C.tick(20)
	check.eq(next(C.told), nil); check.eq(C.count(), 0); check.eq(#C.logs, 0)
end)

-- ------------------------------------------------------------------ what he sees
local function draw(C) C.use() C.screen.clear() C.screen.board = nil for _, e in ipairs(C.pieces()) do e:Draw() end for _, e in ipairs(C.pieces()) do e:DrawTranslucent() end check.eq(C.screen.balanced(), true) end

check.run("he sees the plain floor and, 3 m before the middle, 'Run Setup to see Twilight Town', turned to him; the same once in the chat", function()
	for name, disk in pairs({ none = {}, other = { [GROUND] = OTHER } }) do
		local L = link({ all = true, disk = disk })
		L.net(6)
		L.C.screen.yaw = 30
		draw(L.C)
		check.eq(L.C.screen.text[1], "Run Setup to see Twilight Town", name); check.eq(#L.C.screen.text, 1, "once a picture")
		local b = L.C.screen.board
		check.near(b.at.x, 300 / 2.54, 1e-6); check.eq(b.at.y, 0); check.eq(b.at.z > 40 and b.at.z < 120, true, "at the height of his eyes"); check.eq(b.ang.y, 30 - 90); check.eq(b.ang.r, 90)
		check.eq(L.C.screen.floor.hid, false); check.eq(#L.C.screen.drawn, 0)
		check.eq(L.C.told.town:find("Run Setup to see Twilight Town", 1, true), 1); check.eq(L.C.told.town:find("this server's", 1, true) ~= nil, name == "other", name)
		check.eq(said(L.C, "^BUILD own=town why="), 1); draw(L.C); check.eq(said(L.C, "^BUILD own=town why="), 1)
		L.C.KH2Sora.ArenaCovers = function() return true end; draw(L.C); check.eq(#L.C.screen.text, 0, "a boss fight's glass is over it")
	end
end)

check.run("who has the ground never reads it, not even while the server waits for his word; nor before the server's own is known", function()
	local L = link({ all = true, disk = { [GROUND] = Room.text(Room.room()) } })
	for _ = 1, 30 do L.net() draw(L.C) check.eq(#L.C.screen.text, 0) end
	check.eq(next(L.C.told), nil)
	local W = new()
	local C = new({ server = false, all = true, net = {}, disk = {} })
	C.player({ nw2 = { kh2sora_town_plain = true } }); C.mirror(W); C.tick(3); draw(C)
	check.eq(#C.screen.text, 0); check.eq(next(C.told), nil)
end)

-- ------------------------------------------------------------------ his own traces
local LUA = "addon/kh2sora/lua/kh2sora/"
local function slurp(p) local f = assert(io.open(p, "rb")) local s = f:read("*a"):gsub("\r", "") f:close() return s end
local function ent(t) t.valid = true return t end
local WALL = ent({ kh2sora_townground = true, GetSolid = function() return SOLID_VPHYSICS end, IsPlayer = function() return false end, IsNPC = function() return false end, GetClass = function() return "kh2sora_town" end })
local CRATE = ent({ GetSolid = function() return SOLID_VPHYSICS end, IsPlayer = function() return false end, IsNPC = function() return false end, GetClass = function() return "prop_physics" end })
local function hits(filter, e) -- as the engine: a function says who is hit, an entity or a list who is not
	if type(filter) == "function" then return filter(e) == true end
	if type(filter) == "table" and filter[1] ~= nil then for _, x in ipairs(filter) do if x == e then return false end end return true end
	return filter ~= e
end
-- the lines of a file from a up to b, with their own small world; asked = the traces they made
local function cut(file, a, b, tail, vars)
	local s = slurp(LUA .. file)
	local i = assert(s:find(a, 1, true), file .. ": no " .. a)
	local j = assert(s:find(b, i + #a, true), file .. ": no " .. b)
	local asked = {}
	local function trace(t) local c = {} for k, v in pairs(t) do c[k] = v end asked[#asked + 1] = c return { Hit = false, StartSolid = false, Fraction = 1, HitPos = t.endpos, HitNormal = V(0, 0, 1) } end
	local env = setmetatable({ util = { TraceLine = trace, TraceHull = trace }, Vector = V, IsValid = function(e) return e ~= nil and e.valid == true end, KH2Sora = { Log = function() end } }, { __index = _G })
	env.include = function(p) return setfenv(assert(loadfile("addon/kh2sora/lua/" .. p)), env)() end
	env.include("kh2sora/sh_mapask.lua")
	for k, v in pairs(vars or {}) do env[k] = v end
	return setfenv(assert(loadstring(s:sub(i, j - 1) .. "\n" .. tail, "=" .. file)), env)(), asked, env.KH2Sora
end
local function him(plain) return ent({ kh2sora_townplain = plain or nil, isply = true, GetHull = function() return V(-16, -16, 0), V(16, 16, 72) end, OBBMins = function() return V(-16, -16, 0) end, OBBMaxs = function() return V(16, 16, 72) end,
	IsPlayer = function() return true end, IsNPC = function() return false end, GetSolid = function() return 2 end, GetPos = function() return V(0, 0, 0) end, GetActiveWeapon = function() return CRATE.none end,
	GetNW2Entity = function() return nil end, GetClass = function() return "player" end }) end
local ACTOR = { is = function(e) return e.isply == true end, boss = function() return false end }
local units = { khcm_to_u = function(x) return x end }

local function body(ply, push)
	local f, asked = cut("sh_move.lua", "local hullFilter = {}", "\n-- Moves the hull by d (units)", "return hull", { CurTime = function() return 1 end, pushOn = push, MASK = 1, COLLISION_GROUP_PLAYER_MOVEMENT = 8,
			isActor = ACTOR.is, overlapKind = function() return "world" end, CV = { Debug = { GetBool = function() return false end } }, M = { overlap_skips = function() return false end } })
		f(ply, V(0, 0, 0), V(0, 0, -9)); return asked
end
local OWN = {
	{ "sh_move.lua his own body", body }, { "sh_move.lua his own body, actors do not stop him", function(ply) return body(ply, true) end },
	{ "sh_ledge.lua the edge he may hold", function(ply)
		local f, asked = cut("sh_ledge.lua", "local function solidFor(ply)", "\n-- one way out from his middle", "return function(p) hullTr(1, 2, 3, 4, solidFor(p)) end", { Actor = ACTOR, MASK = 1, COLLISION_GROUP_PLAYER_MOVEMENT = 8 })
		f(ply); return asked
	end },
	{ "sh_target.lua the edge before him", function(ply)
		local f, asked = cut("sh_target.lua", "local function hull(ply, s, e)", "\nfunction KH2Sora.EdgeAhead", "return hull", { MASK = 1, COLLISION_GROUP_PLAYER_MOVEMENT = 8 })
		f(ply, V(0, 0, 0), V(0, 0, -9)); return asked
	end },
	{ "sv_boss.lua a boss holds him", function(ply)
		local f, asked = cut("sv_boss.lua", "local function hullTrace(f, p, s, e)", "\n-- A held or released fighter", "return hullTrace", { Actor = ACTOR, COLLISION_GROUP_PLAYER_MOVEMENT = 8 })
		f({ ent = ply }, ply, V(0, 0, 0), V(0, 0, -9)); return asked
	end },
	{ "sv_react.lua he is hit away", function(ply)
		local f, asked = cut("sv_react.lua", "local function trace(ent, s, e, by, skip)", '\nlocal Actor = include("kh2sora/core/actor.lua")', "return trace", { MASK_NPCSOLID = 9 })
		f(ply, V(0, 0, 0), V(0, 0, -9), nil); return asked
	end },
	{ "sv_shots.lua his bullets", function(ply)
		local f, asked = cut("sv_shots.lua", "local function wall(a, b", "\nlocal function warn(", "return wall", { gm = function(p) return p end, cost = { traces = 0 }, Shots = { stops = function() return true end } })
		f(V(0, 0, 0), V(0, 0, -9), ply); return asked
	end },
	{ "sv_float.lua beaten, he floats", function(ply)
		local f, asked = cut("sv_float.lua", "local function make(ply, d)", "\n\tkeep[ply] =", "end return make", { Actor = ACTOR, vec = function(p) return p end,
			Floating = { place = function(a) a.line(V(0, 0, 0), V(0, 0, -9)) return V(0, 0, 0), 0 end } })
		ply.GetRagdollEntity = function() return nil end
		f(ply, { pos = V(0, 0, 0), yaw = 0 }); return asked
	end },
	{ "sh_shoulderaim.lua his eye", function(ply)
		local _, asked, KH = cut("sh_shoulderaim.lua", "local function camFilter(ent)", "\nlocal function stamp()", "return 1", { Actor = ACTOR, HULL_MINS = 1, HULL_MAXS = 1, MARGIN = 1,
			SC = { UP = 60, eye = function() return { 0, 0, 0 } end } })
		KH.ShoulderEye(ply, { y = 0, p = 0 }); return asked
	end },
}
check.run("the ground counts in none of his own traces; in everybody else's it does, and what else is hit stays as it was", function()
	for _, place in ipairs(OWN) do
		for _, plain in ipairs({ false, true }) do
			local ply = him(plain)
			local asked = place[2](ply)
			check.eq(#asked > 0, true, place[1])
			for _, t in ipairs(asked) do
				check.eq(hits(t.filter, WALL), not plain, place[1] .. (plain and ": he has no ground" or ": he has it"))
				check.eq(hits(t.filter, CRATE), true, place[1] .. ": a crate"); check.eq(hits(t.filter, ply), place[1]:find("bullets") ~= nil, place[1] .. ": himself")
			end
		end
	end
end)

check.run("NotTown keeps the filter itself for all others, and what it left out for him", function()
	local _, _, KH = cut("sh_target.lua", "local function hull(ply, s, e)", "\nfunction KH2Sora.EdgeAhead", "return hull")
	local a, b, f = him(false), him(true), function(e) return e ~= CRATE end
	for _, x in ipairs({ a, f, { a } }) do check.eq(KH.NotTown(a, x), x, "the very same") end
	check.eq(KH.NotTown(a, nil), nil); check.eq(KH.NotTown(nil, f), f)
	local other = him(false)
	for _, c in ipairs({ { b, b, true, true }, { { b, CRATE }, b, false, true }, { f, nil, false, true } }) do
		local g = KH.NotTown(b, c[1])
		check.eq(hits(g, WALL), false); if c[2] then check.eq(hits(g, c[2]), false) end check.eq(hits(g, CRATE), c[3]); check.eq(hits(g, other), c[4])
	end
	check.eq(hits(KH.NotTown(b, nil), CRATE), true); check.eq(hits(KH.NotTown(b, nil), WALL), false)
end)

check.run("'the map' (MapLine, MapHull) asked for him: the map alone, one call; for everybody else, and for an NPC he pushes, the ground too", function()
	local W = new()
	local p, q = W.player({ has = "none" }), W.player()
	W.tick()
	local function ask(who) W.asked = {} W.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }, who) return #W.asked end
	check.eq(ask(p), 1); check.eq(ask(q), 2); check.eq(ask(nil), 2)
	for _, c in ipairs({ { "sh_move.lua", "local function wallTrace(", "\nCV.Combat = ", 2, 0 }, { "sh_limit.lua", "local function line(a, b, ply)", "\nfunction KH2Sora.LimitWall", 1, 0 },
		{ "sv_magic.lua", "local function line(a, b, ply)", "\nlocal function write(", 1, 0 } }) do
		local s = slurp(LUA .. c[1])
		local i = assert(s:find(c[2], 1, true), c[1]) s = s:sub(i, s:find(c[3], i, true))
		local n, his = 0, 0
		for l in s:gmatch("[^\n]+") do if l:find("MapLine(", 1, true) then n = n + 1 if l:find("}, ply)", 1, true) then his = his + 1 end end end
		check.eq(n, c[4], c[1]); check.eq(his, n, c[1] .. ": each says whose it is")
	end
	local s = slurp(LUA .. "sh_move.lua")
	local i = s:find("local function shove1(", 1, true)
	check.eq(s:sub(i, s:find("\nend\n", i, true)):find("filter = ent })", 1, true) ~= nil, true, "the NPC's own way is asked, not his")
end)
