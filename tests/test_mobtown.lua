-- KH2's own groups of enemies in Twilight Town: the rules (core/mobtown.lua), then sv_mobtown.lua and the hook in sv_townload.lua on the town's stub with several areas, then with the
-- real sv_mob.lua and its hand-made enemy. Areas, places and groups are made up. KH2SORA_MOB_GEN = a folder of gen tables with mobs/<key>.lua: also the player's own groups.
local check = require("lib.check")
local MobTown = require("kh2sora.core.mobtown")
local Rows = require("kh2sora.core.mobrows").ROWS

local function dusks(n, x) local l = {}; for i = 1, n do l[i] = { "dusk", (x or 400) + 100 * i, 0, 0, 90, 15 * (i - 1) } end; return l end
local BOX = { 0, 0, 50, 0, 300, 200, 60 }
local function group(id, set, box, list) return { id = id, set = set or "b_00", box = box or BOX, list = list or dusks(3) } end

-- ------------------------------------------------------------------ the rules
-- a world of numbers: areas[n] = { key, sets }; come answers with its members, or a word
local function world(areas)
	local w = { st = MobTown.new(), now = 0, came = {}, left = {}, players = {}, answer = nil }
	local o = {
		area = function(n) return areas[n].key, areas[n].sets end,
		come = function(n, g, _, dead)
			if w.answer then return nil, w.answer end
			local out, which = {}, {}
			for i in ipairs(g.list) do if not (dead and dead[i]) then out[#out + 1] = { n = n, id = g.id, i = i }; which[#which + 1] = i end end
			w.came[#w.came + 1] = n .. ":" .. g.set .. ":" .. g.id
			w.last = out
			return out, nil, which
		end,
		others = function() return w.others or #areas - 1 end,
		leave = function(n, ents) w.left[#w.left + 1] = n .. ":" .. #ents end,
	}
	function w.step(n) for _ = 1, n or 1 do w.now = w.now + 1 / 60; MobTown.step(w.st, w.now, w.players, o) end end
	function w.put(id, n, x, y, z) for _, p in ipairs(w.players) do if p.id == id then p.n, p.x, p.y, p.z = n, x or 0, y or 0, z or 0; return p end end
		w.players[#w.players + 1] = { id = id, n = n, x = x or 0, y = y or 0, z = z or 0, may = true }; return w.players[#w.players] end
	function w.said() local s = table.concat(w.came, " "); w.came = {}; return s end
	w.o = o
	return w
end
local function area(key, ...) return { key = key, sets = MobTown.read({ mobs = { ... } }) } end
local OUT = 900 -- u: beside the box

check.run("a table without groups, or with a broken one: no groups, no error", function()
	for _, t in ipairs({ {}, { mobs = {} }, { mobs = 5 }, { mobs = { 5 } }, { mobs = { { id = 1, set = "b_00", box = { 1 }, list = dusks(1) } } }, { mobs = { { id = 1, set = "b_00", box = BOX, list = { { "dusk", 1 } } } } } }) do
		check.eq(#MobTown.read(t), 0)
	end
	local w = world({ { key = "old", sets = {} } }); w.put(1, 1); w.step(3); check.eq(w.said(), "")
end)

check.run("a box: turned as an exit's, feet on its edge count; a round one has no corners; the group's other boxes count too", function()
	local g = MobTown.read({ mobs = { { id = 1, set = "b_00", box = { 100, 50, 0, 90, 300, 100, 60 }, more = { { 5000, 0, 0, 0, 100, 100, 60, 1 } }, list = dusks(1) } } })[1].groups[1]
	check.eq(MobTown.inside(g, 100, 340, 0), true); check.eq(MobTown.inside(g, 100, 360, 0), false); check.eq(MobTown.inside(g, 190, 50, 0), true); check.eq(MobTown.inside(g, 210, 50, 0), false)
	check.eq(MobTown.inside(g, 100, 50, 61), false); check.eq(MobTown.inside(g, 100, 50, -60), true)
	check.eq(MobTown.inside(g, 5090, 0, 0), true); check.eq(MobTown.inside(g, 5080, 80, 0), false, "the corner of a round one")
end)

for _, many in ipairs({ 1, 4, 8 }) do
	check.run("players who walk into one box in the same tick: the group comes once (" .. many .. ")", function()
		local w = world({ area("a", group(7)) })
		for i = 1, many do w.put(i, 1, OUT) end
		w.step(5); check.eq(w.said(), "", "nobody in it")
		for i = 1, many do w.put(i, 1, 10 * i) end
		w.step(200); check.eq(w.said(), "1:b_00:7")
		for i = 1, many do w.put(i, 1, OUT) end
		w.step(5); for i = 1, many do w.put(i, 1) end
		w.step(5); check.eq(w.said(), "", "out and in: it stands there still"); check.eq(#w.left, 0)
	end)
end

check.run("beaten: it stays away until everybody has left the area; half beaten and left: the rest goes, whole again next time", function()
	local w = world({ area("a", group(7)), { key = "b", sets = {} } })
	w.put(1, 1); w.put(2, 1); w.step(2); check.eq(w.said(), "1:b_00:7")
	for _, e in ipairs(w.last) do MobTown.gone(w.st, e, true) end
	w.put(1, 1, OUT); w.put(2, 1, OUT); w.step(5); w.put(1, 1); w.step(300); check.eq(w.said(), "")
	w.put(1, 2); w.step(5); w.put(1, 1); w.step(300); check.eq(w.said(), "", "the other one is still there"); check.eq(#w.left, 0)
	w.put(1, 2); w.put(2, 2); w.step(1); w.put(1, 1); w.step(300); check.eq(w.said(), "1:b_00:7")
	MobTown.gone(w.st, w.last[1], true)
	w.put(1, 2); w.step(1); check.eq(table.concat(w.left, " "), "1:2", "the two that are left go at once")
	MobTown.gone(w.st, w.last[2], false)
	w.put(1, 1); w.step(300); check.eq(w.said(), "1:b_00:7"); check.eq(#w.last, 3)
end)

local FIVE = { area("a", group(7)), { key = "b", sets = {} }, { key = "c", sets = {} }, { key = "d", sets = {} }, { key = "e", sets = {} } }
local function names(l) local t = {}; for i, m in ipairs(l) do t[i] = m.i end; return table.concat(t, " ") end
for _, many in ipairs({ 1, 4, 8 }) do
	check.run("KH2: who is beaten stays away until three other areas have been entered; who was not is there again at the next visit (" .. many .. ")", function()
		local w = world(FIVE)
		local function go(n) for i = 1, many do w.put(i, n) end; w.step(1) end
		go(1); w.step(300); check.eq(w.said(), "1:b_00:7")
		MobTown.gone(w.st, w.last[2], true)
		go(2); go(1); w.step(300); check.eq(w.said(), "1:b_00:7"); check.eq(names(w.last), "1 3", "one other area")
		go(2); go(3); go(2); go(3); go(1); w.step(300); w.said(); check.eq(names(w.last), "1 3", "two others, each twice: two")
		for _, m in ipairs(w.last) do MobTown.gone(w.st, m, true) end
		w.step(300); go(2); go(3); go(1); w.step(300); check.eq(w.said(), "", "all are beaten: nobody")
		go(2); go(3); go(4); go(1); w.step(300); check.eq(w.said(), "1:b_00:7"); check.eq(names(w.last), "1 2 3", "three others: all of them")
	end)
end

check.run("the others count from when the last one has left it; a friend who goes about makes it count too; dying is no way out", function()
	local w = world(FIVE)
	w.put(1, 1); w.put(2, 1); w.step(1); w.said()
	for _, m in ipairs(w.last) do MobTown.gone(w.st, m, true) end
	for n = 2, 5 do w.put(2, n); w.step(1) end -- (the first is still there)
	w.put(1, 2); w.step(1); w.put(1, 1); w.step(300); check.eq(w.said(), "")
	w.put(1, 2); w.step(1); w.put(2, 3); w.step(1); w.put(2, 4); w.step(1); w.put(1, 1); w.step(300); check.eq(w.said(), "1:b_00:7")
	for _, m in ipairs(w.last) do MobTown.gone(w.st, m, true) end
	local all = w.players; w.players = {}; w.step(5); w.players = { all[1] }; w.step(300); check.eq(w.said(), "", "he died in it and is back in it")
end)

check.run("a town of fewer areas: all the others there are; the Sandlot alone: when nobody is there any more", function()
	local w = world({ FIVE[1], FIVE[2], FIVE[3] })
	w.put(1, 1); w.step(1); w.said(); for _, m in ipairs(w.last) do MobTown.gone(w.st, m, true) end
	w.put(1, 2); w.step(1); w.put(1, 1); w.step(300); check.eq(w.said(), "")
	w.put(1, 2); w.step(1); w.put(1, 3); w.step(1); w.put(1, 1); w.step(300); check.eq(w.said(), "1:b_00:7")
	w = world({ FIVE[1] })
	w.put(1, 1); w.step(1); w.said(); for _, m in ipairs(w.last) do MobTown.gone(w.st, m, true) end
	w.step(300); check.eq(w.said(), "")
	local all = w.players; w.players = {}; w.step(1); w.players = all; w.step(300); check.eq(w.said(), "1:b_00:7")
end)

check.run("removed and not beaten (a tool, a clean up): it does not jump back at him; out of the box and in again: whole", function()
	local w = world({ area("a", group(7)) })
	w.put(1, 1); w.step(2); w.said()
	MobTown.gone(w.st, w.last[1], true); MobTown.gone(w.st, w.last[2], true); w.step(5); check.eq(w.said(), "")
	MobTown.gone(w.st, w.last[3], false); w.step(300); check.eq(w.said(), "")
	w.put(1, 1, OUT); w.step(1); w.put(1, 1); w.step(1); check.eq(w.said(), "1:b_00:7")
	MobTown.gone(w.st, {}, true) -- (none of ours)
end)

check.run("no room, or somebody stands there: it is asked again, not each tick, while somebody is in the box", function()
	local w, n = world({ area("a", group(7)) }), 0
	local come = w.o.come
	w.o.come = function(...) n = n + 1; return come(...) end
	w.answer = "full"; w.put(1, 1); w.step(60); check.eq(n >= 2 and n <= 4, true, n .. " times in a second")
	w.answer = nil; w.step(60); check.eq(w.said(), "1:b_00:7")
	w = world({ area("a", group(7)) }); w.answer = "never"; w.put(1, 1); w.step(60); w.answer = nil; w.step(300); check.eq(w.said(), "", "none of its kinds is here: not in this visit")
end)

check.run("KH2 has one set at a time: each visit the next one of those the area has, then the first again; other areas count for themselves", function()
	local w = world({ area("a", group(1, "b_00"), group(2, "b_10"), group(3, "b_10"), group(4, "b_20")), area("b", group(9, "b_00")) })
	local seen = {}
	for i = 1, 4 do w.put(1, 1); w.step(1); seen[i] = w.said(); w.put(1, 2); w.step(1); check.eq(w.said(), "2:b_00:9") end
	check.eq(table.concat(seen, " | "), "1:b_00:1 | 1:b_10:2 1:b_10:3 | 1:b_20:4 | 1:b_00:1")
end)

check.run("not within 3 m of somebody who has just come in; after a while it does; another one's box brings it sooner", function()
	local w = world({ area("a", group(7, nil, nil, dusks(1, 0))), { key = "b", sets = {} } })
	w.put(1, 2); w.step(300)
	w.put(1, 1, 60, 0); w.step(60); check.eq(w.said(), "", "the Dusk's place is 40 u beside him")
	w.step(60 * MobTown.CAME); check.eq(w.said(), "1:b_00:7")
	w.put(1, 2); w.step(2)
	w.put(1, 1, -200, 0); w.step(1); check.eq(w.said(), "1:b_00:7", "300 u away")
	-- in a door's dark: he brings none, and has only come when it is light
	w.put(1, 2); w.step(2)
	local p = w.put(1, 1, 60, 0); p.may, p.comes = false, true
	w.step(300); check.eq(w.said(), ""); p.may, p.comes = true, nil; w.step(60); check.eq(w.said(), ""); w.step(60 * MobTown.CAME); check.eq(w.said(), "1:b_00:7")
end)

check.run("who may not bring one (flying, in a boss's fight) keeps the area up all the same", function()
	local w = world({ area("a", group(7)) })
	local p = w.put(1, 1); w.step(1); w.said(); p.may = false; w.step(60); check.eq(#w.left, 0)
	local v = world({ area("a", group(7)) }); v.put(1, 1).may = false; v.step(300); check.eq(v.said(), "")
end)

check.run("another ground in the area (the Sandlot's other day): the old one's go", function()
	local areas = { area("a", group(7)) }
	local w = world(areas); w.put(1, 1); w.step(1); w.said()
	areas[1] = { key = "a2", sets = {} }; w.step(1); check.eq(w.left[1], "1:3")
	areas[1] = area("a", group(7)); w.step(1); check.eq(w.said(), "1:b_00:7")
end)

check.run("room: three Dusks cost 39 of 50; a fourth thing of 12 does not fit, nor a head too many", function()
	local three = { Rows.dusk.cost, Rows.dusk.cost, Rows.dusk.cost }
	check.eq(MobTown.room({}, three, 50), true); check.eq(MobTown.room(three, { 12 }, 50), false); check.eq(MobTown.room(three, { 11 }, 50), true); check.eq(MobTown.room({ 12 }, three, 50), false)
	local crowd = {}; for i = 1, 58 do crowd[i] = 0 end
	check.eq(MobTown.room(crowd, three, 500), false); check.eq(#crowd, 58, "the list is the caller's")
end)

check.run("which of them have room: in KH2's order, one that has none does not keep the next out", function()
	local d = Rows.dusk.cost
	check.eq(table.concat(MobTown.fitting({}, { d, d, d, d }, 50), " "), "1 2 3")
	check.eq(table.concat(MobTown.fitting({ d, d }, { d, d }, 50), " "), "1"); check.eq(#MobTown.fitting({ 40 }, { d, d }, 50), 0)
	check.eq(table.concat(MobTown.fitting({}, { d, 60, 8 }, 50), " "), "1 3")
end)

for _, many in ipairs({ 1, 4, 8 }) do
	check.run("a group that comes in parts: the others while somebody is in the box; beaten only when all have come (" .. many .. ")", function()
		local w = world({ area("a", group(7, nil, nil, dusks(4))), { key = "b", sets = {} } })
		local free, got = 3, {}
		w.o.come = function(_, g, rest, dead)
			local out, later, which = {}, {}, {}
			for i in ipairs(g.list) do
				if (not rest or rest[i]) and not (dead and dead[i]) then
					if free > 0 then free = free - 1; out[#out + 1] = { i = i }; which[#which + 1] = i else later[i] = true end
				end
			end
			if #out == 0 then return nil, "full" end
			for _, m in ipairs(out) do got[#got + 1] = m end
			return out, next(later) and later or nil, which
		end
		local function all(x) for i = 1, many do w.put(i, 1, x) end end
		all(0); w.step(120); check.eq(#got, 3)
		MobTown.gone(w.st, got[1], true); free = 1; all(OUT); w.step(120); check.eq(#got, 3, "nobody in the box")
		all(0); w.step(60); check.eq(#got, 4); check.eq(got[4].i, 4)
		for i = 2, 3 do MobTown.gone(w.st, got[i], true) end
		check.eq(select(3, MobTown.gone(w.st, got[4], true)), "beaten"); free = 9; w.step(300); check.eq(#got, 4)
		-- all that came are beaten before there was room for the last: it is not over
		for i = 1, many do w.put(i, 2) end; w.step(1); free = 3; all(0); w.step(300); check.eq(#got, 7)
		for i = 5, 7 do check.eq(select(3, MobTown.gone(w.st, got[i], true)), nil) end
		free = 1; w.step(60); check.eq(#got, 8); check.eq(got[8].i, 4)
		-- the area goes: also those that came later
		for i = 1, many do w.put(i, 2) end; w.step(1); check.eq(w.left[#w.left], "1:1")
		-- removed, not beaten, with one still to come: away, then whole
		free = 3; all(0); w.step(300); check.eq(#got, 11)
		for i = 9, 11 do MobTown.gone(w.st, got[i], false) end
		free = 9; w.step(300); check.eq(#got, 11); all(OUT); w.step(1); all(0); w.step(1); check.eq(#got, 15)
	end)
end

-- ------------------------------------------------------------------ in the town: sv_townload.lua's hook, sv_mobtown.lua; the enemies are counted only
local Stub, Room = require("lib.town_stub"), require("lib.town_room")
local GEN, MOBS = "kh2sora/gen/town_", "kh2sora/gen/mobs/"
local SECOND = { id = "second", name = "Second", at = { 5000, 0, 0 }, days = { "tt03" } }
local function ground(key, exits)
	local t = Room.room({ key = key, bench = false })
	t.exits = exits or {}
	return Room.text(t)
end
local function groups(key, ...) return Room.text({ v = 1, key = key, mobs = { ... } }) end
local ON = { kh2sora_feature_enemies = "1", kh2sora_town_enemies = "1", kh2sora_enemy_limit = "50", kh2sora_feature_townareas = "1" }
local AT = { { "dusk", 100, 0, -4, 90, 0 }, { "dusk", 200, 0, 0, 90, 15 }, { "dusk", 300, 0, 200, 90, 30 } }
local function town(o)
	o = o or {}
	local cv = {}
	for k, v in pairs(ON) do cv[k] = v end
	for k, v in pairs(o.cv or {}) do cv[k] = v end
	local disk = o.disk or { [MOBS .. "tt04.lua"] = groups("tt04", group(225, nil, nil, o.list or AT)), [GEN .. "tt04.lua"] = ground("tt04", { { 3, 600, 100, 100, 90, 100, 30, 100 } }), [GEN .. "tt05.lua"] = ground("tt05"),
		[MOBS .. "tt03.lua"] = groups("tt03", group(1, nil, nil, dusks(1, 0)), group(2, nil, { 0, 450, 50, 0, 300, 100, 60 }, { { "dusk", 0, 400, 0, 0, 0 }, { "soldier", 100, 400, 0, 0, 0 } })),
		[GEN .. "tt03.lua"] = ground("tt03", { { 4, 600, 100, 100, 90, 100, 30, 100 } }) }
	local W = Stub.new({ all = true, map = o.map, cv = cv, areas = o.areas or { SECOND }, disk = disk, start = false })
	_G.MASK_SOLID = 3
	local K = W.KH2Sora
	_G.file = _G.file or {}
	_G.file.Find = function() local l = {}; for p in pairs(disk) do if p:sub(1, #MOBS) == MOBS then l[#l + 1] = p end end; return l end
	_G.file.Exists = _G.file.Exists or function() return false end
	W.mobs, W.n, W.asked2, W.no = {}, 0, {}, nil
	K.Mobs = function() return W.mobs end
	K.MobOf = function(e) return W.mobs[e] end
	K.BossFighter = function(p) return p.boss end
	K.MobSpares = function(p) return p.boss ~= nil end
	K.MobShut = function() return false end
	K.MobSpawn = function(kind, pos, yaw, by, opt)
		local why = type(W.no) == "function" and W.no(kind) or type(W.no) == "string" and W.no
		W.asked2[#W.asked2 + 1] = kind
		if why then return nil, why end
		if W.cv.kh2sora_feature_enemies ~= "1" then return nil, "off" end
		local e = { kind = kind, pos = pos, yaw = yaw, by = by, opt = opt, kh2sora_mob = true }
		W.mobs[e], W.n = { ent = e, def = { cost = Rows[kind].cost } }, W.n + 1
		return e
	end
	K.MobRemove = function(e, how) if W.mobs[e] then W.how = how; W.beat(e, nil) end end
	function W.beat(e, by) W.mobs[e], W.n = nil, W.n - 1; e.removed = true; W.run("KH2Sora.MobGone", e, e.kind, by, e.opt.group) end
	function W.go(n) for _ = 1, n or 1 do W.tick(); W.run("Think") end end
	function W.list() local l = {}; for e in pairs(W.mobs) do l[#l + 1] = e end; table.sort(l, function(a, b) return a.pos.x < b.pos.x end); return l end
	W.run("InitPostEntity"); W.tick()
	return W
end
local V = Stub.V

check.run("the Sandlot gives its three Dusks: at KH2's places, on the ground where they lie a little under it, one after the other", function()
	local W = town()
	local p = W.player({ x = 0, y = 550 }); W.go(300); check.eq(W.n, 0, "outside of the box")
	p.pos = V(-250, 0, 0); W.go(2); check.eq(W.n, 3, table.concat(W.logs, "\n"))
	local l = W.list()
	check.eq(l[1].pos.x, 100); check.eq(l[1].pos.z >= 0 and l[1].pos.z <= 5, true, "z " .. l[1].pos.z); check.eq(l[3].pos.z, 200); check.eq(l[2].yaw, 90)
	check.eq(l[1].opt.story[2267] and l[3].opt.story[2091], true, "the days of KH2 whose lists these are: they leave what they leave then")
	check.eq(l[1].opt.delay, nil); check.near(l[2].opt.delay, 0.25, 1e-9); check.near(l[3].opt.delay, 0.5, 1e-9); check.eq(l[1].by, nil); check.eq(l[1].opt.group, "town:tt04:225")
	W.go(300); check.eq(W.n, 3)
	for _, e in ipairs(l) do W.beat(e, p) end
	W.go(300); check.eq(W.n, 0, "beaten")
	check.eq(W.has("^MOB town come area=tt04 group=225 set=b_00 n=3$") ~= nil, true); check.eq(W.has("^MOB town beaten area=tt04 group=225$") ~= nil, true)
end)

check.run("the late set b_21: no days as Roxas; a build with it has one visit more in the turn, the early ones stay as they were", function()
	check.eq(MobTown.story("b_21"), nil); for _, s in ipairs({ "b_00", "b_10", "b_20" }) do check.eq(MobTown.story(s), MobTown.STORY, s) end
	local late = groups("tt04", group(225), group(313, "b_21", nil, { { "dancer", 100, 0, 0, 90, 0 }, { "dusk", 200, 0, 0, 90, 5 } }))
	local W = town({ disk = { [MOBS .. "tt04.lua"] = late, [GEN .. "tt04.lua"] = ground("tt04") }, areas = {} })
	local p = W.player({ x = -250, y = 0 }); W.go(2); check.eq(W.n, 3); check.eq(W.list()[1].opt.story[2267], true)
	p.alive = false; W.go(2); check.eq(W.n, 0); p.alive = true; W.go(300)
	local l = W.list(); check.eq(#l, 2, table.concat(W.logs, " | ")); check.eq(l[1].kind, "dancer"); check.eq(l[1].opt.story, nil); check.eq(l[2].opt.story, nil)
end)

check.run("two areas share the limit, first come; the second gets its one when there is room again; the empty area's go at once", function()
	local W = town()
	local a, b = W.player({ x = -250, y = 0 }), W.player({ x = 5000 - 250, y = 0 })
	W.no = function(kind) return kind == "soldier" and "nobuild" or nil end
	W.go(120)
	-- (39 of 50: no room for the second area's 13)
	check.eq(W.n, 3); check.eq(W.list()[3].pos.x < 1000, true)
	a.pos = V(5000 - 280, 0, 0); W.go(1); check.eq(W.n, 0); check.eq(W.how, "now")
	W.go(120); check.eq(W.n, 1); check.eq(W.list()[1].pos.x, 5100)
	b.pos = V(5000 + 300, 450, 0); W.go(120); check.eq(W.n, 2, "the Soldier is not in this build: the group comes without him")
	local n = 0; for _, l in ipairs(W.logs) do if l:find("^MOB town without soldier") then n = n + 1 end end; check.eq(n, 1, "one line")
	local asks = 0; for _, k in ipairs(W.asked2) do if k == "soldier" then asks = asks + 1 end end; check.eq(asks, 1)
end)

local FOUR = { AT[1], AT[2], AT[3], { "dusk", 400, 0, 0, 90, 45 } }
check.run("a group that costs more than the limit by itself (4 Dusks = 52 of 50): those that fit, the last when one is beaten; then it stays away", function()
	local W = town({ list = FOUR })
	local p = W.player({ x = -250, y = 0 }); W.go(300); check.eq(W.n, 3, table.concat(W.logs, "\n")); check.eq(W.list()[3].pos.x, 300)
	check.eq(W.has("^MOB town come area=tt04 group=225 set=b_00 n=3 later=1$") ~= nil, true)
	W.beat(W.list()[2], p); W.go(60); check.eq(W.n, 3); local l = W.list(); check.eq(l[3].pos.x, 400); check.eq(l[3].opt.delay, nil, "at once: its wait was for those before it")
	W.go(300); check.eq(W.n, 3); check.eq(W.has("^MOB town beaten"), nil)
	for _, e in ipairs(l) do W.beat(e, p) end; W.go(300); check.eq(W.n, 0); check.eq(W.has("^MOB town beaten area=tt04 group=225$") ~= nil, true)
end)

check.run("such a group beside others: as many as have room; one that would fit alone still waits whole", function()
	local W = town({ list = FOUR }); local own = W.KH2Sora.MobSpawn("dusk", V(0, 0, 0), 0, nil, {})
	W.player({ x = -250, y = 0 }); W.go(120); check.eq(W.n, 3, "his own and two"); W.KH2Sora.MobRemove(own, "now"); W.go(60); check.eq(W.n, 3)
	W = town(); own = W.KH2Sora.MobSpawn("dusk", V(0, 0, 0), 0, nil, {})
	W.player({ x = -250, y = 0 }); W.go(300); check.eq(W.n, 1); W.KH2Sora.MobRemove(own, "now"); W.go(60); check.eq(W.n, 3)
end)

check.run("a host's lower limit: 20 = one Dusk after the other, 10 = none, with one line; raised: the rest", function()
	local W = town({ cv = { kh2sora_enemy_limit = "20" } })
	local p = W.player({ x = -250, y = 0 })
	for i = 1, 3 do W.go(120); check.eq(W.n, 1); check.eq(W.list()[1].pos.x, 100 * i); W.beat(W.list()[1], p) end
	W.go(300); check.eq(W.n, 0)
	W = town({ cv = { kh2sora_enemy_limit = "10" } }); W.player({ x = -250, y = 0 }); W.go(300); check.eq(W.n, 0)
	local n = 0; for _, l in ipairs(W.logs) do if l:find("^MOB town: the limit of enemies") then n = n + 1 end end; check.eq(n, 1)
	W.set("kh2sora_enemy_limit", "50"); W.go(60); check.eq(W.n, 3)
end)

check.run("no published hash knows of the groups: a friend whose build has none has the same ground", function()
	local W = town(); W.player({ x = -250, y = 0 }); W.go(2); check.eq(W.n, 3)
	for rel in pairs(W.net) do check.eq(rel:find("mobs", 1, true), nil, rel) end
	check.eq(require("kh2sora.core.town").rel("tt04"):find("mobs", 1, true), nil)
end)

check.run("whole or not at all: one is refused, those that came are taken back; later all of them come", function()
	local W = town()
	W.player({ x = -250, y = 0 })
	local n = 0
	W.no = function() n = n + 1; return n % 3 == 0 and "place" or nil end
	W.go(2); check.eq(#W.asked2, 3); check.eq(W.n, 0); W.go(60); check.eq(W.n, 0)
	W.no = nil; W.go(60); check.eq(W.n, 3)
	for _, e in ipairs(W.list()) do W.beat(e, W.players[1]) end; W.go(300); check.eq(W.n, 0, "those that were taken back do not count as members")
end)

check.run("never on top of somebody, nor in a thing of his", function()
	local W = town()
	local p = W.player({ x = 200, y = 10 }); W.go(500); check.eq(W.n, 0); check.eq(#W.asked2, 0, "nobody was asked for")
	p.pos = V(-250, 0, 0); local crate = W.thing({ x = 100, y = 0, z = 0 }); W.go(120); check.eq(W.n, 0)
	crate.removed = true; W.go(60); check.eq(W.n, 3)
end)

check.run("no room for its body at KH2's place: beside it, or lower where nothing is under its feet; nowhere: the group comes without that one, one line", function()
	local W = town(); W.player({ x = -250, y = 0 }); W.bodies[1] = { x = 116, y = 0, z = 0 }; W.go(2)
	check.eq(W.n, 3); check.eq(W.list()[1].pos.x, 84)
	W = town(); W.player({ x = -250, y = 0 }); W.bodies[1] = { x = 300, y = 0, z = 250 }
	local line = util.TraceLine; util.TraceLine = function(t) return { Hit = false, StartSolid = false, Fraction = 1, HitPos = t.endpos } end
	W.go(2); util.TraceLine = line
	check.eq(W.n, 3); check.eq(W.list()[3].pos.z, 176)
	W = town(); W.player({ x = -250, y = 0 }); W.bodies[1] = { x = 100, y = 0, z = 0 }; W.go(300)
	check.eq(W.n, 2); local n = 0; for _, l in ipairs(W.logs) do if l:find("^MOB town without dusk: no room") then n = n + 1 end end; check.eq(n, 1)
end)

check.run("the switches, off and on in the middle: all of ours go at once, those called by hand stay; no hook while the town has none", function()
	for _, name in ipairs({ "kh2sora_town_enemies", "kh2sora_feature_enemies" }) do
		local W = town()
		W.player({ x = -250, y = 0 }); W.go(2); check.eq(W.n, 3)
		local own = W.KH2Sora.MobSpawn("shadow", V(0, 0, 0), 0, nil, {})
		local hooks, less = W.count("Think") + W.count("KH2Sora.MobGone"), name == "kh2sora_town_enemies" and 2 or 0
		W.set(name, "0"); W.go(2); check.eq(W.n, 1); check.eq(W.mobs[own] ~= nil, true); check.eq(W.count("Think") + W.count("KH2Sora.MobGone"), hooks - less)
		W.go(120); check.eq(W.n, 1); W.KH2Sora.MobRemove(own, "now")
		W.set(name, "1"); W.go(300); check.eq(W.n, 3, "on again")
		W.set("kh2sora_feature_town", "0"); W.go(3); check.eq(W.n, 0, "the town goes"); check.eq(W.count("Think") + W.count("KH2Sora.MobGone"), hooks - 2)
	end
	local W = town({ cv = { kh2sora_town_enemies = "0" } }); W.player({ x = -250, y = 0 }); W.go(120); check.eq(W.n, 0); check.eq(W.count("KH2Sora.MobGone"), 0)
end)

check.run("everybody leaves by KH2's door, one after the other: with the last one they go; back again: those not beaten, and not in his face", function()
	local W = town()
	local a, b = W.player({ x = -250, y = 0, bot = true }), W.player({ x = -250, y = 50, bot = true })
	W.go(2); check.eq(W.n, 3); W.beat(W.list()[1], a); check.eq(W.n, 2)
	a.pos = V(590, 100, 0); W.go(120); check.eq(a.pos.x > 3000, true, "he is through"); check.eq(W.n, 2)
	b.alive = false; W.go(1); check.eq(W.n, 0, "the last one there has died: KH2 loads the room anew")
	b.alive = true; W.go(300); check.eq(W.n, 2, "the beaten one stays away")
end)

check.run("up in the hidden arena, flying, seated, in a boss's fight, on the plain floor: they bring none", function()
	for what, set in pairs({ arena = function(p, W) W.KH2Sora.TownArenaUp = function(q) return q == p end end, fly = function(p) p.mt = 8 end, seat = function(p) p.car = true end, fight = function(p) p.boss = "roxas" end, dead = function(p) p.alive = false end, down = function(p, W) W.KH2Sora.DownT0 = function() return 5 end end }) do
		local W = town(); local p = W.player({ x = -250, y = 0 }); set(p, W); W.go(300); check.eq(W.n, 0, what)
	end
	local W = town(); W.player({ x = -250, y = 0, has = "none" }); W.go(300); check.eq(W.n, 0, "his PC has no such ground")
end)

check.run("the Sandlot alone, and its other day: the groups are that day's", function()
	local W = town({ cv = { kh2sora_feature_townareas = "0" } })
	local p = W.player({ x = -250, y = 0, host = true }); W.go(300); check.eq(W.n, 3); check.eq(W.KH2Sora.TownMore, nil)
	W.command("kh2sora_set_town_day", p, "1"); W.go(120); check.eq(W.n, 0)
	W.command("kh2sora_set_town_day", p, "0"); W.go(400); check.eq(W.n, 3)
end)

check.run("a build of before this has no such table: no enemies, no error, one line that says why; another map: nothing", function()
	local W = town({ areas = {}, disk = { [GEN .. "tt04.lua"] = Room.text(Room.room()) } })
	W.player({ x = -250, y = 0 }); W.go(300); check.eq(W.n, 0); check.eq(W.has("^MOB ERROR"), nil)
	local n = 0; for _, l in ipairs(W.logs) do if l:find("^MOB town: no groups of enemies in this server's build %(run Setup again%)$") then n = n + 1 end end
	check.eq(n, 1, "it says why, once: " .. table.concat(W.logs, " | "))
	W = town({ map = "gm_construct" }); W.player({ x = -250, y = 0 }); W.go(60); check.eq(W.n, 0); check.eq(W.count("Think"), 0)
end)

check.run("an error in it: one line, ours go, the town goes on; the switch off and on tries again", function()
	local W = town()
	W.player({ x = -250, y = 0 })
	local was, i = W.KH2Sora.MobSpawn, 0
	W.KH2Sora.MobSpawn = function(...) i = i + 1; if i == 3 then error("broken") end return was(...) end
	W.go(300)
	local n = 0; for _, l in ipairs(W.logs) do if l:find("MOB ERROR town") then n = n + 1 end end
	check.eq(n, 1); check.eq(#W.pieces() > 0, true); check.eq(W.n, 0, "the two of the group that had come")
	W.KH2Sora.MobSpawn = was; W.set("kh2sora_town_enemies", "0"); W.go(2); W.set("kh2sora_town_enemies", "1"); W.go(300); check.eq(W.n, 3)
end)

-- ------------------------------------------------------------------ with sv_mob.lua itself, a hand-made enemy in the Dusk's place, and a town of two areas side by side
check.run("sv_mob.lua: a group comes, is beaten, comes again; the area goes while one of them holds a player: he is free", function()
	local S = require("lib.svboss_stub")
	local cv, hooks, players, p1, p2, Vec = S.cv, S.hooks, S.players, S.p1, S.p2, S.Vector
	for k, v in pairs({ kh2sora_feature_enemies = "1", kh2sora_town_enemies = "1", kh2sora_enemy_level = "1", kh2sora_enemy_limit = "50", kh2sora_enemy_admins = "-1", kh2sora_enemy_difficulty = "1", kh2sora_debug_boss = "0" }) do cv[k] = v end
	_G.FL_NOTARGET, _G.OBS_MODE_NONE, _G.MASK_SOLID, _G.bit = 65536, 0, 3, require("bit")
	_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
	_G.game.IsDedicated = function() return false end
	_G.hook.Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end
	local byName = {}
	_G.cvars.AddChangeCallback = function(n, fn) byName[n] = byName[n] or {}; table.insert(byName[n], fn) end
	_G.hook.Run = function(ev, ...) if ev == "PlayerShouldTakeDamage" then return true end for k, fn in pairs(hooks) do if k:find("^" .. ev:gsub("%.", "%%.") .. "/") then fn(...) end end end
	for _, p in ipairs(players) do
		p.IsFlagSet, p.GetObserverMode, p.InVehicle = function() return false end, function() return 0 end, function() return false end
	end
	local create = _G.ents.Create
	_G.ents.Create = function(c) local e = create(c); e.SetHealth, e.SetMaxHealth, e.SetNoDraw = function() end, function() end, function() end; return e end
	include("kh2sora/sv_ring.lua")
	for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobrc", "sv_mobtown" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
	local K = _G.KH2Sora
	K.MobRegister("dusk", (require("kh2sora.core.bosstest").mob()), Rows.dusk)
	local A, B = { area = 1, key = "a", base = Vec(0, 0, 0) }, { area = 2, key = "b", base = Vec(20000, 0, 0) }
	K.TownMore = { of = function(p) return p.pos.x > 10000 and B or A end }
	K.TownTools, K.TownPassing, K.TownArenaUp, K.IsTownGround = { walks = function(p) return p.alive end }, function() return false end, function() return false end, function() return false end
	_G.file = { Exists = function() return false end, Find = function() return { "a.lua" } end }
	K.GenLoad = { read = function(_, rel) return rel == "kh2sora/gen/mobs/a.lua" and { mobs = { group(5, nil, { 0, 0, 50, 0, 2000, 2000, 60 }) } } or nil end }
	local function n() local i = 0; for _ in pairs(K.Mobs()) do i = i + 1 end return i end
	local function tick(k) for _ = 1, k or 1 do S.now = S.now + 1 / 60; for _, name in ipairs({ "Think/kh2sora_mob", "Think/kh2sora_mobtown" }) do if hooks[name] then hooks[name]() end end end end
	K.MobTown(A)
	tick(2); check.eq(n(), 3, table.concat(S.logs, " | "))
	-- beaten by one of them, by the other, and the last by nobody's hand
	local i = 0
	for e in pairs(K.Mobs()) do
		i = i + 1
		local f = K.MobFight(e); f.wake = nil
		if i < 3 then K.BossTakeHit(e, i == 1 and p1 or p2, { power = 1000000, react = 0 }, 0, 1, nil, 0, 5)
		else K.MobHurt(e, { GetAttacker = function() return nil end, GetDamage = function() return 1e6 end }) end
	end
	tick(200); check.eq(n(), 0, "beaten, and it stays away"); check.eq(S.count("MOB town beaten area=a group=5"), 1)
	p1.pos, p2.pos = Vec(20000, 0, 0), Vec(20000, 100, 0); tick(2); p1.pos, p2.pos = Vec(100, 0, 0), Vec(-100, 0, 0); tick(300)
	check.eq(n(), 3, "left, and back: all three")
	-- one is beaten and its end is still being played when they leave: it counts as beaten
	local last = next(K.Mobs()); K.MobFight(last).wake = nil
	K.BossTakeHit(last, p1, { power = 1000000, react = 0 }, 0, 1, nil, 0, 5); check.eq(n(), 3, "still there")
	K.TownWorld, K.TownApart = { list = { 1, 2, 3, 4, 5 } }, function() return false end
	p1.pos, p2.pos = Vec(20000, 0, 0), Vec(20000, 100, 0); tick(1); check.eq(n(), 0)
	p1.pos, p2.pos = Vec(100, 0, 0), Vec(-100, 0, 0); tick(300); check.eq(n(), 2, "the two others"); K.TownWorld = nil
	p1.pos, p2.pos = Vec(20000, 0, 0), Vec(20000, 100, 0); tick(2); p1.pos, p2.pos = Vec(100, 0, 0), Vec(-100, 0, 0); tick(300); check.eq(n(), 3)
	local e = next(K.Mobs())
	local f = K.MobFight(e); f.hold, f.ply[1] = { [1] = {} }, p1
	p1.nw2.kh2sora_cap = 253; check.eq(K.MobHolding(p1), f)
	K.MobHoldFrame, K.MobHoldTick = nil, nil
	p1.pos, p2.pos = Vec(20000, 0, 0), Vec(20000, 100, 0); hooks["Think/kh2sora_mobtown"]()
	check.eq(n(), 0); check.eq(p1.nw2.kh2sora_cap, 0, "free"); check.eq(K.MobHolding(p1), nil); check.eq(S.count("MOB ERROR"), 0, table.concat(S.logs, " | "))
	-- the switch of all enemies in the middle: both files hear it
	p1.pos = Vec(100, 0, 0); tick(300); check.eq(n(), 3)
	cv.kh2sora_feature_enemies = "0"; for _, fn in ipairs(byName.kh2sora_feature_enemies) do fn(nil, nil, "0") end
	check.eq(n(), 0); tick(5); check.eq(n(), 0); cv.kh2sora_feature_enemies = "1"; tick(300); check.eq(n(), 3, "on again")
	for _, fn in ipairs(byName.kh2sora_town_enemies) do fn(nil, nil, "0") end
	check.eq(n(), 0); check.eq(hooks["Think/kh2sora_mobtown"], nil); check.eq(hooks["KH2Sora.MobGone/kh2sora_mobtown"], nil)
end)

check.run("the player's own Sandlot: three Dusks, 39 of 50; late in the story a Dancer and two, 41 (D-MOB-235) (KH2SORA_MOB_GEN)", function()
	local dir = os.getenv("KH2SORA_MOB_GEN")
	local f = dir and io.open(dir .. "/mobs/tt04.lua", "rb")
	if not f then return print("SKIP no mobs/tt04.lua in KH2SORA_MOB_GEN") end
	f:close()
	local sets = MobTown.read(dofile(dir .. "/mobs/tt04.lua"))
	check.eq(#sets, 2)
	for i, want in ipairs({ { "dusk dusk dusk", 39 }, { "dancer dusk dusk", 41 } }) do
		local names, cost = {}, 0
		check.eq(#sets[i].groups, 1)
		for _, m in ipairs(sets[i].groups[1].list) do names[#names + 1] = m[1]; cost = cost + Rows[m[1]].cost end
		table.sort(names)
		check.eq(table.concat(names, " "), want[1]); check.eq(cost, want[2])
	end
end)

check.run("a boss's ring over one of the places: nobody of the group is made and taken back again and again; the ring gone: they come", function()
	local W = town()
	W.player({ x = -250, y = 0 })
	local ring = true
	W.KH2Sora.MobShut = function(p, kind) check.eq(kind, "dusk"); return ring and p.x > 250 end
	W.go(300); check.eq(W.n, 0); check.eq(#W.asked2, 0, "none was even made")
	ring = false; W.go(60); check.eq(W.n, 3)
end)

check.run("switched off while they stand: nothing of them is kept", function()
	local W = town()
	W.player({ x = -250, y = 0 }); W.go(2); check.eq(W.n, 3)
	local weak = setmetatable({}, { __mode = "k" })
	local was = W.KH2Sora.MobOf
	W.set("kh2sora_town_enemies", "0"); W.go(2)
	W.KH2Sora.MobOf = function(e) local m = { ent = e }; weak[m] = true; return m end -- (as core/mobrun.lua's: it knows its own entity)
	W.set("kh2sora_town_enemies", "1"); W.go(300); check.eq(W.n, 3); check.eq(next(weak) ~= nil, true)
	W.set("kh2sora_town_enemies", "0"); W.go(2); check.eq(W.n, 0)
	W.KH2Sora.MobOf = was
	W.asked2, W.mobs = {}, {}; collectgarbage(); collectgarbage()
	check.eq(next(weak), nil)
end)
