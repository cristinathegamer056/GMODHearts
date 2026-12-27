-- sh_town.lua, sv_town.lua, entities/kh2sora_town.lua: when the ground stands, who is put where, what cannot take it away. Under lib/town_stub.lua.
local check = require("lib.check")
local Stub = require("lib.town_stub")
local Room = require("lib.town_room")
local new, V = Stub.new, Stub.V
local REL = "kh2sora/gen/town_tt04.lua"

local function whole(W, msg)
	local n, seen = 0, {}
	for _, e in ipairs(W.pieces()) do
		check.eq(e.built, true, (msg or "") .. " solid"); check.eq(seen[e:GetPiece()], nil, "each piece once"); seen[e:GetPiece()] = true
		n = n + #e.mesh / 3
	end
	local want = 0
	for _, f in ipairs(Room.room().body) do want = want + (#f - 1) / 3 - 2 end
	check.eq(n, want, (msg or "") .. " every triangle of the ground")
	return #W.pieces()
end

check.run("the ground stands when the map starts: solid pieces that do not move, known to both sides", function()
	local W = new()
	local n = whole(W)
	check.eq(W.has("^TOWN on key=tt04 pieces=" .. n .. " hash=%x%x%x%x%x%x%x%x$") ~= nil, true, table.concat(W.logs, "\n"))
	check.eq(W.has("^TOWN built side=sv piece=1 .*ms=") ~= nil, true)
	for _, e in ipairs(W.pieces()) do
		check.eq(e.isMoveType, MOVETYPE_NONE); check.eq(e.phys.moves, false); check.eq(e.isSolid, SOLID_VPHYSICS); check.eq(e.custom, true); check.eq(e.shadow, false)
		check.eq(e:UpdateTransmitState(), TRANSMIT_ALWAYS); check.eq(W.KH2Sora.IsTownGround(e), true)
	end
	local area, key, base = W.KH2Sora.TownArea()
	check.eq(area.id, "sandlot"); check.eq(key, "tt04"); check.eq(base, V(0, 0, 0))
	check.eq(W.KH2Sora.IsTownGround(nil), false); check.eq(W.KH2Sora.IsTownGround(W.player()), false)
	check.eq(W.KH2Sora.TownTable("tt04").key, "tt04")
	check.eq(rawequal(select(3, W.KH2Sora.TownArea()), base), true, "asked several times a picture: no new Vector each time")
end)

check.run("a client builds the same from its own table; another table or none: nothing, one line", function()
	local W = new()
	local C = new({ server = false, net = W.net })
	local list = C.mirror(W)
	for i, e in ipairs(list) do
		check.eq(e.built, true); check.eq(#e.mesh, #W.pieces()[i].mesh); check.eq(e.pos, W.pieces()[i].pos)
		for k, v in ipairs(e.mesh) do check.eq(v, W.pieces()[i].mesh[k]) end
	end
	check.eq(C.has("^TOWN built side=cl") ~= nil, true)
	local area, key = C.KH2Sora.TownArea()
	check.eq(area.id, "sandlot"); check.eq(key, "tt04")
	for name, disk in pairs({ other = { [REL] = Room.text(Room.room({ bench = false })) }, none = {}, broken = { [REL] = "return {" } }) do
		C = new({ server = false, net = W.net, disk = disk })
		check.eq(C.mirror(W)[2].next > C.now, true, name .. ": nothing to look after (piece 1 asks who stands on the plain floor)")
		for _ = 1, 3 do for _, e in ipairs(C.mirror(W)) do e:Think() check.eq(e.built, nil, name); check.eq(e.mesh, nil, name) end end
		local n = 0
		for _, l in ipairs(C.logs) do if l:find("^TOWN off why=") then n = n + 1 end end
		check.eq(n, 1, name .. ": one line")
		check.eq(C.KH2Sora.TownTable("tt04"), nil, name)
		check.eq(select(2, C.KH2Sora.TownArea()), "tt04", name .. ": he knows where he is")
	end
end)

check.run("the server's word comes after the entity: the client asks again at once, not a quarter of a second later", function()
	local W = new()
	local net = {}
	local C = new({ server = false, net = net })
	local list = C.mirror(W)
	check.eq(list[1].built, nil); check.eq(list[1].next, C.now, "the next frame")
	check.eq(C.has("TOWN off"), nil, "not here yet is no failure")
	net[REL] = W.net[REL]
	list[1]:Think(); check.eq(list[1].built, true)
	check.eq(list[1].next, C.now, "built: it looks every frame, or he falls on his own screen")
	list[1].phys = nil
	list[1]:Think(); check.eq(list[1].phys ~= nil, true, "lost physics are made again"); check.eq(list[1].next, C.now)
	list[1].phys = nil; C.nomesh = true; list[1]:Think(); check.eq(list[1].built, nil, "it did not work this time")
	C.nomesh = nil; C.now = C.now + 0.3; list[1]:Think(); check.eq(list[1].built, true, "but the next"); check.eq(list[1].next, C.now)
	list[1].phys.pos = V(0, 0, 50); list[1]:Think(); check.eq(list[1].phys.pos, list[1].pos, "and put back in their place")
end)

-- GMod's client drops the physics of all pieces at once now and then (seen live 2026-12-24, in play and after a teleport)
check.run("lost ground on a client: there again before the next movement step, and looked for every frame", function()
	local W = new({ most = 2 })
	local C = new({ server = false, net = W.net, most = 2 })
	local list = C.mirror(W)
	check.eq(#list > 1, true)
	for _, e in ipairs(list) do e.phys = nil end
	C.run("SetupMove")
	for i, e in ipairs(list) do check.eq(e.phys ~= nil, true, "SetupMove " .. i); check.eq(e.built, true) end
	for _, e in ipairs(list) do e.phys = nil; e:Think(); check.eq(e.phys ~= nil, true, "Think"); check.eq(e.next, C.now, "every frame") end
	local logs = #C.logs
	for _, e in ipairs(list) do e.PhysicsFromMesh = function() error("built again though it is there") end end
	for _ = 1, 20 do C.run("SetupMove"); for _, e in ipairs(list) do e:Think() end end
	check.eq(#C.logs, logs, "nothing to do, nothing said")
	for _, e in ipairs(list) do e:Remove() end
	C.tick(2); check.eq(C.count("SetupMove"), 0, "no hook without ground")
	W.use(); check.eq(W.count("SetupMove"), 0, "the server keeps its own")
end)

check.run("lost ground on a client: a try that fails is not the last one", function()
	local W = new()
	local C = new({ server = false, net = W.net })
	local e = C.mirror(W)[1]
	local ask = C.KH2Sora.TownTable
	C.KH2Sora.TownTable = function() return nil, "pending" end
	e.phys = nil; C.run("SetupMove"); e:Think(); check.eq(e.phys, nil)
	C.KH2Sora.TownTable = ask
	C.run("SetupMove"); check.eq(e.phys ~= nil, true, "the table came")
	C.nomesh = true; e.phys = nil; C.run("SetupMove"); check.eq(e.built, nil)
	C.nomesh = nil; C.now = C.now + 0.3; e:Think(); check.eq(e.phys ~= nil, true, "GMod took it the second time"); check.eq(e.built, true)
end)

check.run("a client whose Global2 fits but whose entity says another ground builds nothing", function()
	local W = new()
	local C = new({ server = false, net = W.net })
	W.use(); for _, e in ipairs(W.pieces()) do e:SetHash("00000000") end
	C.use(); check.eq(C.mirror(W)[1].built, nil); check.eq(C.has("^TOWN off why=differ") ~= nil, true)
end)

check.run("another map, or switch 0: no entity, no hook, no file read", function()
	for name, o in pairs({ map = { map = "gm_construct" }, off = { cv = { kh2sora_feature_town = "0" } } }) do
		local W = new(o)
		W.tick(5)
		check.eq(#W.ents, 0, name); check.eq(W.count(), 0, name .. ": hooks"); check.eq(W.reads, 0, name .. ": files"); check.eq(#W.logs, 0, name .. ": lines")
		check.eq(W.KH2Sora.TownArea(), nil, name); check.eq(next(W.net), nil, name)
		local p = W.player({ x = 0, y = 0, z = -5000 }); W.tick(5); check.eq(p.moved, nil, name)
		if name == "map" then W.set("kh2sora_feature_town", "1"); W.tick(3); check.eq(#W.ents, 0, "another map stays as it is"); check.eq(W.count(), 0) end
	end
	local C = new({ server = false, map = "gm_construct" })
	check.eq(C.count(), 0); check.eq(C.reads, 0)
end)

check.run("the switch in the running game: up, everybody on it; down, nothing stays", function()
	local W = new({ cv = { kh2sora_feature_town = "0" } })
	local a, b = W.player({ x = 0, y = 0, z = -4 }), W.player({ x = 10, y = 0, z = -4 })
	W.set("kh2sora_feature_town", "1"); W.tick()
	whole(W); check.eq(a.pos.z >= 0, true, "not under the ground"); check.eq(b.pos.z >= 0, true)
	check.eq(math.max(math.abs(a.pos.x - b.pos.x), math.abs(a.pos.y - b.pos.y)) >= 32, true)
	W.set("kh2sora_feature_town", "0"); W.tick()
	check.eq(#W.ents, 0); check.eq(W.count(), 0); check.eq(W.KH2Sora.TownArea(), nil); check.eq(W.has("^TOWN off why=switch") ~= nil, true)
	W.set("kh2sora_feature_town", "1"); W.set("kh2sora_feature_town", "0"); W.set("kh2sora_feature_town", "1"); W.tick(2); whole(W, "on again")
end)

check.run("no table on the server, or a broken one: the map's floor for all, one line for the owner, nobody is moved", function()
	for name, c in pairs({ none = { {}, "missing" }, broken = { { [REL] = "return {" }, "broken" }, empty = { { [REL] = "return { v = 1, key = 'tt04', body = {} }" }, "no ground" },
		other = { { [REL] = Room.text(Room.room()):gsub("tt04", "tt05") }, "the ground of tt05" } }) do
		local W = new({ disk = c[1], dedicated = true })
		local p = W.spawn(W.player()); W.tick(50)
		check.eq(#W.ents, 0, name); check.eq(p.moved, nil, name); check.eq(W.count(), 0, name)
		local n = 0
		for _, l in ipairs(W.logs) do if l:find("Setup") then n = n + 1; check.eq(l:find("this server") ~= nil, true) end end
		check.eq(n, 1, name .. ": one line"); check.eq(W.has("^TOWN off why=" .. c[2] .. " key=tt04$") ~= nil, true, name .. ": " .. table.concat(W.logs, "\n"))
	end
end)

check.run("taken away: Clean up everything, Remove on a piece: it stands again in the same tick, nobody is moved", function()
	local W = new()
	local n = whole(W)
	local p = W.player({ x = 0, y = 300, z = 0 }); p.on = W.pieces()[1]
	W.cleanup()
	check.eq(whole(W, "cleanup"), n)
	W.pieces()[2]:Remove(); W.tick(); check.eq(whole(W, "remove"), n)
	for _, e in ipairs(W.pieces()) do e:Remove() end
	W.tick(); check.eq(whole(W, "all removed"), n)
	check.eq(p.moved, nil)
end)

-- what remover.lua's DoRemoveEntity does to each thing of a contraption (games/g1): not solid and not drawn at once, gone a second later
local function takes(e) e:SetNotSolid(true); e:SetMoveType(MOVETYPE_NONE); e:SetNoDraw(true) end

check.run("taken away through a thing tied to it: the remover's right click on that thing is refused; other clicks and contraptions are not", function()
	local W = new()
	local p, e = W.player(), W.pieces()[2]
	local function thing() return { GetClass = function() return "prop_physics" end, IsPlayer = function() return false end } end
	local button, crate, far, loose = thing(), thing(), thing(), thing()
	W.tie(button, e); W.tie(crate, far); W.tie(button, crate)
	local function may(ent, name, b) return W.run("CanTool", p, { Entity = ent }, name, nil, b) ~= false end
	check.eq(may(button, "remover", 2), false, "the button on the ground"); check.eq(may(far, "remover", 2), false, "at the end of a chain")
	check.eq(may(button, "remover", nil), false, "a caller that says no button")
	check.eq(may(button, "remover", 1), true, "it alone"); check.eq(may(button, "remover", 3), true, "its ties"); check.eq(may(button, "colour", 2), true)
	check.eq(may(loose, "remover", 2), true, "tied to nothing"); W.tie(loose, thing()); check.eq(may(loose, "remover", 2), true, "not tied to the ground")
	check.eq(may(nil, "remover", 2), true, "the sky")
end)

check.run("taken away by whatever makes it not solid or not drawn: another stands there in the same tick, and the old one's end is no second gap", function()
	for what, f in pairs({ remover = takes, solid = function(e) e:SetNotSolid(true) end, drawn = function(e) e:SetNoDraw(true) end }) do
		local W = new()
		local n = whole(W)
		local olds = W.pieces()
		for _, e in ipairs(olds) do f(e) end
		W.tick(); check.eq(whole(W, what), n)
		for _, e in ipairs(W.pieces()) do check.eq(e:IsSolid(), true, what); check.eq(e:GetNoDraw(), false, what) end
		for _, e in ipairs(olds) do check.eq(e.removed, true, what .. ": the old one is gone") end
		local now = W.pieces()
		W.tick(70); for i, e in ipairs(W.pieces()) do check.eq(e, now[i], what .. ": made once") end
	end
end)

check.run("a piece the engine never calls solid is not made again and again", function()
	local W = new({ start = false })
	local create = ents.Create
	ents.Create = function(c) local e = create(c); e.IsSolid = function() return false end; return e end
	W.run("InitPostEntity"); W.tick()
	local first = W.pieces()
	W.tick(5); for i, e in ipairs(W.pieces()) do check.eq(e, first[i]) end
end)

check.run("the ground comes back round somebody: he is lifted onto it, and nobody else is", function()
	local W = new()
	W.tick(3)
	local sunk, well, car = W.player({ x = 0, y = 300, z = -4 }), W.player({ x = 200, y = 300, z = 0 }), W.player({ x = 300, y = 300, z = -4 })
	local fly = W.player({ x = -200, y = 300, z = -4, mt = MOVETYPE_NOCLIP }); car.car = true
	W.tick(3); check.eq(sunk.moved, nil, "only when a piece was made")
	takes(W.pieces()[1]); W.tick()
	check.eq(sunk.moved, 1); check.eq(sunk.pos, V(0, 300, 0)); check.eq(#sunk.resets, 0, "no new start for so little")
	check.eq(well.moved, nil); check.eq(car.moved, nil); check.eq(car.car, true); check.eq(fly.moved, nil)
	sunk.pos = V(0, 300, -60); W.cleanup(); W.tick(); check.eq(sunk.pos, V(0, 300, 0), "after a clean up, and from farther down")
end)

check.run("taken away: physgun, tools, properties, gravity gun, drive, duplicator refuse it; other things are not touched", function()
	local W = new()
	local e, p, prop = W.pieces()[1], W.player(), { GetClass = function() return "prop_physics" end, IsPlayer = function() return false end }
	for _, ev in ipairs({ "PhysgunPickup", "GravGunPunt", "GravGunPickupAllowed", "CanPlayerUnfreeze", "CanDrive" }) do
		check.eq(W.run(ev, p, e), false, ev); check.eq(W.run(ev, p, prop), nil, ev)
	end
	check.eq(W.run("CanTool", p, { Entity = e }, "remover", nil, 1), false); check.eq(W.run("CanTool", p, { Entity = prop }, "remover", nil, 1), nil); check.eq(W.run("CanTool", p, {}, "x"), nil)
	check.eq(W.run("CanProperty", p, "remover", e), false); check.eq(W.run("CanProperty", p, "remover", prop), nil)
	check.eq(e.PhysgunDisabled, true); check.eq(e.DisableDuplicator, true); check.eq(e.DoNotDuplicate, true); check.eq(e:CanTool(p, {}, "remover", nil, 1), false); check.eq(e:CanProperty(p, "remover"), false)
end)

check.run("tools: as on a map's ground, things are placed on it and tied to it; what changes the ground itself is refused", function()
	local W = new()
	local e, p = W.pieces()[1], W.player()
	local function may(name, button, n) -- both answers are the same: the server's hook and the entity's own (both sides)
		local tool = { NumObjects = function() return n or 0 end }
		local a = W.run("CanTool", p, { Entity = e }, name, tool, button) ~= false
		check.eq(e:CanTool(p, { Entity = e }, name, tool, button), a, name)
		return a
	end
	for _, n in ipairs({ "lamp", "light", "button", "thruster", "wheel", "hoverball", "balloon", "camera", "dynamite", "emitter", "rope", "elastic", "hydraulic", "paint", "creator", "duplicator", "advdupe2" }) do
		check.eq(may(n, 1), true, n)
	end
	for _, n in ipairs({ "remover", "colour", "material", "submaterial", "nocollide", "physprop", "trails", "weight", "resizer", "stacker" }) do for b = 1, 2 do check.eq(may(n, b), false, n) end end
	for _, n in ipairs({ "duplicator", "advdupe2" }) do check.eq(may(n, 2), false, n .. " takes no copy of it") end
	for _, n in ipairs({ "axis", "weld", "motor" }) do check.eq(may(n, 1, 0), false, n .. ": it would move the ground"); check.eq(may(n, 1, 1), true, n .. ": a thing onto the ground") end
	check.eq(may("rope", 3), false, "reload would take off what others have tied to it")
	check.eq(W.run("CanTool", p, { Entity = e }, "remover"), false, "a caller that says no button")
end)

check.run("our own traces know each solid piece, on both sides; a client that builds nothing knows none", function()
	local W = new()
	local n = #W.pieces()
	W.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }); check.eq(W.asked[#W.asked], n, "server")
	local C = new({ server = false, net = W.net }); C.mirror(W)
	C.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }); check.eq(C.asked[#C.asked], n, "client")
	C = new({ server = false, net = W.net, disk = {} }); C.mirror(W)
	C.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }); check.eq(#C.asked, 1, "without a build")
	W.use(); W.cleanup(); W.tick()
	W.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }); check.eq(W.asked[#W.asked], n, "after a clean up: only those that are there")
	W.set("kh2sora_feature_town", "0"); W.tick()
	W.asked = {}; W.KH2Sora.MapLine({ start = V(0, 0, 9), endpos = V(0, 0, -9) }); check.eq(#W.asked, 1, "none: the one call of every map")
end)

check.run("NextBots' areas: asked for when the ground stands and after a clean up, taken back when it goes", function()
	local W = new({ cv = { kh2sora_feature_town = "0" } })
	local got = {}
	W.KH2Sora.TownNav = function(t, at) got[#got + 1] = t and { t, at } or "off" end
	W.tick(3); check.eq(#got, 0)
	W.set("kh2sora_feature_town", "1"); W.tick(3); check.eq(#got, 1); check.eq(got[1][1], W.KH2Sora.TownTable("tt04")); check.eq(got[1][2][3], 0)
	W.cleanup(); W.tick(3); check.eq(#got, 2); check.eq(got[2][1], got[1][1], "the same table: nothing is counted again")
	W.set("kh2sora_feature_town", "0"); W.tick(3); check.eq(#got, 3); check.eq(got[3], "off")
end)

check.run("a piece made by anybody else goes away", function()
	local W = new()
	local e = ents.Create("kh2sora_town"); e:Spawn(); check.eq(e.going, true); check.eq(e.mesh, nil)
	W.tick(); whole(W)
end)

check.run("eight at once, then twenty: all on the ground, none in another; props on a place are passed over", function()
	local W = new({ max = 32 })
	local first = W.KH2Sora.Town.spots(Room.room(), 1)[1]
	W.bodies[1] = V(first.x, first.y, 0)
	local list = {}
	for i = 1, 20 do list[i] = W.spawn(W.player()) end
	for i, p in ipairs(list) do
		check.eq(p.pos.z >= 0 and p.pos.z < 3, true, "on the ground"); check.eq(p.eye.p, 0); check.eq(p.eye.r, 0); check.eq(p.vel, V(0, 0, 0)); check.eq(#p.resets, 0, "the spawn has a reset of its own")
		check.eq(p.pos.x == first.x and p.pos.y == first.y, false, "not into the prop")
		for j = 1, i - 1 do local q = list[j].pos; check.eq(math.max(math.abs(p.pos.x - q.x), math.abs(p.pos.y - q.y)) >= 32, true, i .. " and " .. j) end
	end
	local small = new({ max = 1 })
	for _ = 1, 40 do small.spawn(small.player()) end -- (more than there are places: no error)
	local p = small.player({ x = 1, y = 2, z = 3 }); small.run("PlayerSpawn", p, true); check.eq(p.moved, nil, "a save game's player stays where he was")
end)

check.run("TownPut: the nearest free place, upright, still, reset", function()
	local W = new()
	local p = W.player({ x = 480, y = -90, z = -4 }); p.car = true
	check.eq(W.KH2Sora.TownPut(p), true)
	check.eq(p.pos.x, 500); check.eq(p.pos.y, -100); check.eq(p.eye.y, 180); check.eq(p.vel, V(0, 0, 0)); check.eq(p.resets[1], "tp"); check.eq(p.car, false)
	W.set("kh2sora_feature_town", "0"); W.tick(); check.eq(W.KH2Sora.TownPut(p), false, "no town, no place")
end)

check.run("a fall: back where he last stood for half a second", function()
	local W = new()
	local p = W.player({ x = 100, y = 300, z = 0 }); p.on = W.pieces()[1]; p.yaw = 77
	W.tick(40)
	p.pos = V(150, 300, 0); p.on = nil; W.tick(5)
	p.on = W.pieces()[1]; W.tick(10) -- (0.16 s: not long enough)
	p.on, p.pos = nil, V(150, 300, -299); W.tick(); check.eq(p.moved, nil, "not yet")
	p.pos = V(150, 300, -301); W.tick()
	check.eq(p.moved, 1); check.eq(p.pos.x, 100); check.eq(p.pos.y, 300); check.eq(p.pos.z >= 0, true); check.eq(p.vel, V(0, 0, 0)); check.eq(p.resets[1], "tp"); check.eq(p.eye.y, 77)
	check.eq(W.has("^TOWN back ply=1 at=100,300,") ~= nil, true)
	W.tick(20); check.eq(p.moved, 1, "once")
	p.pos = V(1601, 0, 0); W.tick(); check.eq(p.moved, 2, "far beside it"); check.eq(p.pos.x, 100)
end)

check.run("a fall: he never stood there, or somebody stands there now: a free place", function()
	local W = new()
	local a, b = W.player({ x = 0, y = 0, z = -400 }), nil
	W.tick(); check.eq(a.moved, 1); check.eq(a.pos.z >= 0, true)
	a.on = W.pieces()[1]; W.tick(40)
	local at = a.pos
	a.pos, a.on = V(0, 0, -400), nil
	b = W.player({ x = at.x + 4, y = at.y, z = 0 }); W.tick()
	check.eq(a.moved, 2); check.eq(math.max(math.abs(a.pos.x - b.pos.x), math.abs(a.pos.y - b.pos.y)) >= 32, true, "not into the other")
end)

check.run("a fall: what he stood on counts only if it is the town's ground; a new life forgets the old place", function()
	local W = new()
	local p = W.player({ x = 100, y = 300, z = 40 }); p.on = { GetClass = function() return "prop_physics" end }
	W.tick(60); p.pos, p.on = V(100, 300, -400), nil; W.tick()
	check.eq(p.pos.x == 100 and p.pos.y == 300, false, "the crate may be gone")
	p.on = W.pieces()[1]; p.pos = V(-300, -300, 0); W.tick(40); W.spawn(p)
	p.pos = V(0, 0, -400); W.tick(); check.eq(p.moved, 2); check.eq(p.pos.x == -300 and p.pos.y == -300, false, "another life's place")
end)

-- GMod still says "he stands on the piece" in the tick after another addon has put him elsewhere (live 2026-12-24: put back under the ground, 59 times)
check.run("a fall: a place under the ground is never the one he is put back to", function()
	local W = new()
	local p = W.player({ x = 100, y = 300, z = 0 })
	p.on = W.pieces()[1]; W.tick(40)
	p.pos = V(100, 300, -400); W.tick(); check.eq(p.moved, 1); check.eq(p.pos.z > -5, true, "on the ground, not " .. p.pos.z)
	check.eq(p.pos.x, 100, "where he stood"); W.tick(5); check.eq(p.moved, 1)
end)

check.run("a fall: noclip, spectators and the dead are left alone; props too", function()
	local W = new()
	local list = { W.player({ z = -5000, mt = MOVETYPE_NOCLIP }), W.player({ z = -5000, mt = MOVETYPE_OBSERVER }), W.player({ z = -5000, alive = false }), W.player({ z = -5000 }) }
	list[4].obs = 5
	W.tick(10)
	for i, p in ipairs(list) do check.eq(p.moved, nil, i) end
	list[1].mt = MOVETYPE_WALK; W.tick(); check.eq(list[1].moved, 1, "noclip off down there")
	local car = W.player({ z = -5000 }); car.car = true; W.tick(); check.eq(car.moved, 1, "out of a falling car"); check.eq(car.car, false)
	local seat = W.player({ x = 1700, y = 0, z = 0 }); seat.car, seat.on = true, W.pieces()[1] -- (the ground he stood on when he got in)
	W.tick(); check.eq(seat.moved, 1, "in a seat far beside it"); check.eq(seat.car, false)
	local rider = W.player({ x = 100, y = 300, z = 20 }); rider.car = true; W.tick(60); check.eq(rider.moved, nil, "a ride through the town"); check.eq(rider.car, true)
end)

check.run("the ground comes up under a seated player: out of the seat and onto it; noclip stays where it is", function()
	local W = new({ cv = { kh2sora_feature_town = "0" } })
	local seated, flying = W.player({ x = 0, y = 0, z = -4 }), W.player({ x = 0, y = 0, z = -4, mt = MOVETYPE_NOCLIP })
	seated.car = true
	W.set("kh2sora_feature_town", "1"); W.tick()
	check.eq(seated.car, false); check.eq(seated.moved, 1); check.eq(seated.pos.z >= 0, true, "not under the ground"); check.eq(flying.moved, nil)
end)

check.run("the test tool: the area on any map, high over its ground; only with the debug tools and for the host", function()
	local W = new({ map = "gm_flatgrass", floor = -12800, cv = { kh2sora_feature_town = "0" } })
	local host, guest = W.player({ host = true }), W.player()
	W.command("kh2sora_dbg_town", host, "1"); W.tick(); check.eq(#W.ents, 0, "debug tools off")
	W.cv.kh2sora_debug_tools = "1"
	W.command("kh2sora_dbg_town", guest, "1"); W.tick(); check.eq(#W.ents, 0, "a guest")
	W.command("kh2sora_dbg_town", host, "1"); W.tick(); whole(W)
	local _, key, base = W.KH2Sora.TownArea()
	check.eq(key, "tt04"); check.eq(base.z, -12800 + 3000)
	check.eq(host.pos.z >= base.z and host.pos.z < base.z + 3, true, "he stands up there")
	local C = new({ server = false, map = "gm_flatgrass", net = W.net })
	check.eq(C.mirror(W)[1].built, true); check.eq(select(3, C.KH2Sora.TownArea()).z, base.z)
	W.use(); W.command("kh2sora_dbg_town", host, "0"); W.tick(); check.eq(#W.ents, 0); check.eq(W.count(), 0)
end)

check.run("the picture: piece 1 alone draws it, both passes, and only if the picture's file is there", function()
	local W = new()
	local C = new({ server = false, net = W.net })
	local list, passes = C.mirror(W), {}
	list[1]:Draw(); list[1]:DrawTranslucent() -- (no picture yet: no error)
	C.KH2Sora.TownDraw = function(pass) passes[#passes + 1] = pass end
	for _, e in ipairs(list) do e:Draw(); e:DrawTranslucent() end
	check.eq(table.concat(passes, " "), "solid alpha"); check.eq(list[1]:GetPiece(), 1)
	check.eq(list[1].RenderGroup, RENDERGROUP_BOTH)
	C = new({ server = false, net = W.net, disk = {} }); list = C.mirror(W)
	check.eq(list[1].rhi.x >= 32768 and list[1].rlo.z <= -32768, true, "also without a build")
	-- the entity is there before its values are
	C = new({ server = false, net = W.net }); local e = ents.Create("kh2sora_town"); e:Spawn(); e:Think(); check.eq(e.built, nil); check.eq(e.next, C.now)
	for k, v in pairs(W.pieces()[1].nw) do e.nw[k] = v end
	e:Think(); check.eq(e.built, true); check.eq(e.rhi.x >= 32768, true, "values that come late")
	list = C.mirror(W); check.eq(list[1].rhi.x >= 32768 and list[1].rlo.y <= -32768, true, "seen from everywhere: its picture goes on far behind the walls")
	list[1].rhi = V(1, 1, 1); list[1].phys = nil; list[1]:Think(); check.eq(list[1].built, true); check.eq(list[1].rhi.x >= 32768, true, "and after it was made solid again")
end)

check.run("the loader: the switches start at 1, every file is sent and loaded in its realm, the tables never sent", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local src = f:read("*a"):gsub("\r", "")
	f:close()
	for _, n in ipairs({ "town", "townareas" }) do check.eq(src:find('CreateConVar("kh2sora_feature_' .. n .. '", "1", FCVAR_REPLICATED', 1, true) ~= nil, true, "the switch: " .. n) end
	for _, n in ipairs({ "core/town.lua", "sh_town.lua" }) do check.eq(src:find('AddCSLuaFile("kh2sora/' .. n .. '")', 1, true) ~= nil, true, n) end
	check.eq(src:find('AddCSLuaFile("kh2sora/sv_town.lua")', 1, true), nil)
	check.eq(src:gsub("%-%-[^\n]*", ""):find("gen/town", 1, true), nil, "a table made from KH2 is never sent")
	local gen, shared, server = src:find('\ninclude("kh2sora/sh_gen.lua")', 1, true), src:find('\ninclude("kh2sora/sh_town.lua")', 1, true), src:find('\n\tinclude("kh2sora/sv_town.lua")', 1, true)
	check.eq(gen ~= nil and shared ~= nil and server ~= nil and gen < shared and shared < server, true, "the order")
end)

check.run("sh_gen.lua: the server neither hashes nor names the town's tables at the start of a map", function()
	local GenLoad = require("kh2sora.core.genload")
	check.eq(GenLoad.map_only(REL), true); check.eq(GenLoad.map_only("kh2sora/gen/town_tt04_pic.lua"), true); check.eq(GenLoad.map_only("kh2sora/gen/blade.lua"), false)
	for _, rel in ipairs(GenLoad.known_rels(require("kh2sora.core.forms").DEFS)) do check.eq(GenLoad.map_only(rel), false, rel) end
	-- the real sh_gen.lua on a server whose folder holds them
	local W, told, asked = new({ map = "gm_construct" }), {}, {}
	local G = setmetatable({
		file = {
			Find = function() return { "blade.lua", "extra.lua", "town_tt04.lua", "town_tt04_pic.lua", "town_tt05.lua", "arena_sephiroth.lua" } end,
			Read = function(p) asked[p] = true return "return {}" end, Exists = function() return true end,
		},
		SetGlobal2String = function(k, v) told[k] = v end, GetGlobal2String = function(_, d) return d end,
	}, { __index = _G })
	G.KH2Sora = { Log = W.KH2Sora.Log }
	setfenv(assert(loadfile("addon/kh2sora/lua/kh2sora/sh_gen.lua")), G)()
	check.eq(told["kh2sora_gen:kh2sora/gen/blade.lua"] ~= nil, true); check.eq(told["kh2sora_gen:kh2sora/gen/extra.lua"] ~= nil, true, "what lies there is told")
	for _, list in ipairs({ told, asked }) do for k in pairs(list) do check.eq(k:find("town_", 1, true), nil, k); check.eq(k:find("arena_", 1, true), nil, k .. ": 1.2 MB nobody asks the server for") end end
end)

-- ---- another day (plan Task 12). The made-up tt05 has a stage of 35 u, x and y from -200 to 200
local REL5 = "kh2sora/gen/town_tt05.lua"
local STAGE = Room.room({ key = "tt05", high = 35 })
local function both(o)
	o = o or {}
	o.disk = o.disk or { [REL] = Room.text(Room.room()), [REL5] = Room.text(STAGE) }
	return new(o)
end
-- the screens get dark first (Load.LEAD), then the ground changes: so many ticks later, and n more
local LEAD = math.ceil(require("kh2sora.core.townload").LEAD * 64)
local function turn(W, n) W.tick(LEAD + (n or 1)) end
local function key(W) return (select(2, W.KH2Sora.TownArea())) end
local function lines(W, pat) local n = 0 for _, l in ipairs(W.logs) do if l:find(pat) then n = n + 1 end end return n end
local function stands(W, day) -- the ground, the setting and what the menus are told say the same
	check.eq(key(W), day == 1 and "tt05" or "tt04"); check.eq(W.cv.kh2sora_town_day, tostring(day))
	local n, want = 0, 0
	for _, e in ipairs(W.pieces()) do check.eq(e:GetKey(), key(W)); check.eq(e.built, true); n = n + #e.mesh / 3 end
	for _, f in ipairs((day == 1 and STAGE or Room.room()).body) do want = want + (#f - 1) / 3 - 2 end
	check.eq(n, want, "every triangle, once")
end
local function outside(p, what) check.eq(p.pos.z >= 35 or math.abs(p.pos.x) >= 216 or math.abs(p.pos.y) >= 216, true, what .. ": inside the stage") end

check.run("the day of the Struggle: the host's command brings its ground, the areas for NextBots and the places with it, and is remembered", function()
	local W = both()
	local got, host = {}, W.player({ host = true, x = 400, y = 300 })
	W.KH2Sora.TownNav = function(t) got[#got + 1] = t end
	check.eq(W.net.kh2sora_town_days, "0 1", "what the menus are told")
	W.day(host, "1"); turn(W)
	stands(W, 1); check.eq(#W.said, 0); check.eq(got[1], (W.KH2Sora.TownTable("tt05")))
	check.eq(W.kept[1][1], host); check.eq(W.kept[1][2], "kh2sora_town_day"); check.eq(W.kept[1][3], 1); check.eq(lines(W, "^TOWN day key=tt05 "), 1)
	check.eq(W.net[REL5]:match("^%x+$") ~= nil, true, "the clients can hold their own against it")
	W.tick(100); check.eq(host.moved, nil, "he stood beside it"); stands(W, 1)
	W.cleanup(); W.tick(); stands(W, 1); W.pieces()[1]:Remove(); W.tick(); stands(W, 1)
	W.day(host, "0"); turn(W); stands(W, 0); check.eq(#W.kept, 2)
	W.set("kh2sora_feature_town", "0"); W.tick(); check.eq(#W.ents, 0); check.eq(W.count(), 0); check.eq(W.net.kh2sora_town_days, "")
end)

check.run("whoever is lifted goes with KH2Sora's mover, which puts back a plain SetPos beside others (live 2026-12-24); under the stage and out of noclip", function()
	local W = both()
	local by = {}
	W.KH2Sora.MoveBy = function(p, v) by[#by + 1] = { p, v } p:SetPos(p:GetPos() + v) end
	local a, b = W.player({ x = 0, y = 0, z = 0 }), W.player({ x = 300, y = 450, z = -4, mt = MOVETYPE_NOCLIP })
	W.day(nil, "1"); turn(W)
	check.eq(#by, 1); check.eq(by[1][1], a); check.eq(by[1][2].x, 0); check.eq(a.pos.z > 30, true); check.eq(a.moved, 1)
	b.mt = MOVETYPE_WALK; W.tick(2); check.eq(#by, 2); check.eq(by[2][1], b); check.eq(b.moved, 1)
end)

check.run("under the stage: four players, an NPC, props, a tower and what is tied together stand on it; those beside it are left alone", function()
	local W = both()
	local list = { W.player({ x = 0, y = 0 }), W.player({ x = 60, y = 0 }), W.player({ x = -100, y = 150 }), W.player({ x = 190, y = -190 }) }
	local npc, a, b, frozen = W.thing({ x = -60, y = -60, z = 0, npc = true, half = 16, tall = 72 }), W.thing({ x = 100, y = 100, z = 0 }), W.thing({ x = 100, y = 100, z = 20 }), W.thing({ x = -150, y = 0, z = 0, frozen = true })
	local tied, seat, free = W.thing({ x = -260, y = 0, z = 0 }), W.thing({ x = 0, y = 150, z = 0, class = "prop_vehicle_prisoner_pod" }), W.thing({ x = 450, y = 450, z = 0 })
	local child = W.thing({ x = 0, y = 150, z = 5, parent = seat })
	W.tie(frozen, tied); W.tie(tied, W.pieces()[1]); W.tie(free, W.pieces()[1])
	local rider, flying, beside = W.player({ x = 0, y = 150, z = 5 }), W.player({ x = 0, y = -100, z = 0, mt = MOVETYPE_NOCLIP }), W.player({ x = 400, y = 0 })
	rider.car = true
	W.set("kh2sora_town_day", "1"); turn(W)
	stands(W, 1)
	for i, p in ipairs(list) do check.eq(p.pos.z, 36, i); check.eq(#p.resets, 0, "not a new start for so little"); check.eq(p.moved, 1) end
	check.eq(npc.pos.z, 36); check.eq(a.pos.z, 36); check.eq(b.pos.z, 56); check.eq(frozen.pos.z, 36); check.eq(tied.pos.z, 36, "tied to it"); check.eq(seat.pos.z, 36)
	check.eq(a.wakes, 1); check.eq(frozen.wakes, 0, "frozen stays frozen")
	check.eq(free.moved, nil, "both tied to the ground: not one thing because of that"); check.eq(child.moved, nil, "goes with its parent"); check.eq(rider.moved, nil, "goes with his seat"); check.eq(rider.car, true)
	check.eq(flying.moved, nil); check.eq(beside.moved, nil)
	W.tick(10); for i, p in ipairs(list) do check.eq(p.moved, 1, i .. ": once") end
end)

check.run("under the stage: eight at once; none in another, none in the stage; half in its side: beside it", function()
	local W, list = both(), {}
	for i = 1, 8 do list[i] = W.player({ x = -210 + (i % 4) * 60, y = -205 + math.floor((i - 1) / 4) * 60 }) end
	W.set("kh2sora_town_day", "1"); turn(W)
	for i, p in ipairs(list) do
		outside(p, i)
		for j = 1, i - 1 do local q = list[j].pos; check.eq(math.max(math.abs(p.pos.x - q.x), math.abs(p.pos.y - q.y)) >= 32 or math.abs(p.pos.z - q.z) >= 72, true, i .. " and " .. j) end
	end
end)

check.run("a new house where he stood: a free place, upright, still; an NPC and a prop too; none inside another", function()
	local W = both({ disk = { [REL] = Room.text(Room.room()), [REL5] = Room.text(Room.room({ key = "tt05", high = 280 })) } })
	local list = { W.player({ x = 0, y = 0 }), W.player({ x = 60, y = 0 }), W.thing({ x = -80, y = 0, z = 0, npc = true, half = 16, tall = 72 }), W.thing({ x = -80, y = 80, z = 0 }) }
	W.set("kh2sora_town_day", "1"); turn(W)
	for i, p in ipairs(list) do
		check.eq(math.abs(p.pos.x) >= 200 or math.abs(p.pos.y) >= 200, true, i); check.eq(p.pos.z >= 0 and p.pos.z < 3, true, i)
		for j = 1, i - 1 do local q = list[j].pos; check.eq(math.max(math.abs(p.pos.x - q.x), math.abs(p.pos.y - q.y)) >= 26, true, i .. " and " .. j) end
	end
	check.eq(list[1].resets[1], "tp"); check.eq(lines(W, "^TOWN day key=tt05 .*away=4"), 1, table.concat(W.logs, "\n"))
end)

check.run("back on the normal day: they come down by themselves and without a scratch, for a moment only; things that lay on the stage are woken", function()
	local W = both({ cv = { kh2sora_town_day = "1" } })
	stands(W, 1)
	local p, c = W.player({ x = 0, y = 0, z = 35 }), W.thing({ x = 100, y = 0, z = 35 }); p.on = W.pieces()[1]
	check.eq(W.run("GetFallDamage", p, 900), nil, "the town changes no fall")
	W.set("kh2sora_town_day", "0"); turn(W)
	stands(W, 0); check.eq(p.moved, nil); check.eq(c.moved, nil); check.eq(c.wakes, 1); check.eq(W.run("GetFallDamage", p, 900), 0)
	W.tick(64 * 4); check.eq(W.run("GetFallDamage", p, 900), nil)
	-- where he stood on the stage is no place to be put back to
	p.on, p.pos = nil, V(0, 0, -400); W.tick(); check.eq(p.pos.z < 10, true)
end)

check.run("in a boss fight or a duel: refused with a line, nothing changes, nothing is remembered; from the console too", function()
	for name, f in pairs({ boss = function(W) W.fight(true) end, duel = function(W, p) p.foe = p end, scene = function(W, p) W.KH2Sora.InBossFight = function(q) return q == p end end }) do
		local W = both()
		local host, p = W.player({ host = true, x = 400, y = 300 }), W.player({ x = 0, y = 0 })
		f(W, p)
		W.day(host, "1"); turn(W)
		stands(W, 0); check.eq(p.moved, nil, name); check.eq(#W.kept, 0, name); check.eq(#W.said, 1, name); check.eq(W.said[1][1], host); check.eq(W.said[1][2], "Not during a fight.", name)
		check.eq(select(2, W.KH2Sora.TownDay(1)), "Not during a fight.")
		W.set("kh2sora_town_day", "1"); turn(W, 3); stands(W, 0); check.eq(lines(W, "^TOWN day stays key=tt04 why=Not during a fight%.$"), 1, table.concat(W.logs, "\n"))
	end
end)

check.run("two changes in one second, or in one tick: the last one stands", function()
	local W = both()
	local host, p = W.player({ host = true, x = 400, y = 300 }), W.player({ x = 0, y = 0 })
	W.day(host, "1"); W.tick(20); W.day(host, "0"); turn(W); stands(W, 0)
	W.day(host, "1"); W.day(host, "0"); turn(W); stands(W, 0); W.day(host, "0"); W.day(host, "1"); turn(W); stands(W, 1)
	check.eq(W.kept[#W.kept][3], 1); outside(p, "the last")
	local n = #W.pieces(); W.day(host, "1"); turn(W, 5); check.eq(#W.pieces(), n, "the same day again: nothing")
	W.fight(true); W.said = {}; W.day(host, "1"); check.eq(#W.said, 0, "it stands already: no refusal")
end)

check.run("the clients hear of another day first: one word to all, the ground Load.LEAD s later; taken back, refused or switched off: one word that it does not come", function()
	local W = both()
	local host, p = W.player({ host = true, x = 400, y = 300 }), W.player({ x = 0, y = 0 })
	local function word(i, ...) local m, want = W.sent[i], { ... } check.eq(m.name, "kh2sora_town_go"); check.eq(m.to, nil, "to all"); check.eq(#m, #want); for k, v in ipairs(want) do check.eq(m[k], v) end end
	W.day(host, "1"); W.tick(); check.eq(#W.sent, 1); word(1, 1, 0, 1); check.eq(key(W), "tt04"); check.eq(p.moved, nil)
	W.tick(LEAD - 1); check.eq(key(W), "tt04"); check.eq(p.moved, nil); check.eq(p.frozen, nil); W.tick(1); stands(W, 1); check.eq(p.pos.z, 36); check.eq(#W.sent, 1)
	W.day(host, "0"); W.tick(9); W.day(host, "1"); W.tick(); check.eq(#W.sent, 3); word(2, 1, 0, 0); word(3, 3, 0); W.tick(99); stands(W, 1); check.eq(#W.sent, 3)
	W.day(host, "0"); W.tick(9); p.foe = host; W.tick(); check.eq(#W.sent, 5, "at once, not after the wait"); word(5, 3, 0); stands(W, 1); W.tick(99); stands(W, 1); p.foe = nil
	W.day(host, "0"); W.tick(9); W.cleanup(); W.tick(LEAD); stands(W, 0); check.eq(#W.sent, 6)
	W.day(host, "1"); W.tick(9); W.set("kh2sora_feature_town", "0"); W.tick(); check.eq(#W.sent, 8); word(8, 3, 0); W.tick(99); check.eq(#W.ents, 0); check.eq(#W.sent, 8)
end)

check.run("who may: the host and admins; others, and nonsense, change nothing; on another map or switched off there is a plain answer", function()
	local W = both()
	local guest, admin = W.player({ x = 400 }), W.player({ x = 450, admin = true })
	W.day(guest, "1"); turn(W); stands(W, 0); check.eq(#W.kept, 0)
	for _, v in ipairs({ "2", "-1", "x", "0.5", "nan" }) do W.day(admin, v); turn(W); stands(W, 0) end
	W.command("kh2sora_set_town_day", admin); W.tick(); stands(W, 0)
	W.day(admin, "1"); turn(W); stands(W, 1)
	W = both({ map = "gm_construct" }); check.eq(W.net.kh2sora_town_days, nil)
	check.eq(select(2, W.KH2Sora.TownDay(1)), "Only on the Twilight Town map."); W.set("kh2sora_town_day", "1"); turn(W, 3); check.eq(#W.ents, 0); check.eq(W.reads, 0); check.eq(W.count(), 0)
	W = both({ cv = { kh2sora_feature_town = "0" } }); check.eq(W.KH2Sora.TownDay(1), false); check.eq(select(2, W.KH2Sora.TownDay(1)), "Twilight Town is switched off on this server.")
	W.set("kh2sora_town_day", "1"); turn(W, 3); check.eq(#W.ents, 0); W.set("kh2sora_feature_town", "1"); W.tick(); stands(W, 1)
end)

check.run("a day the server's build lacks: the other one stands, one line, the setting says so; no word of Setup for one missing day alone", function()
	for want, disk in pairs({ ["1"] = { [REL] = Room.text(Room.room()) }, ["0"] = { [REL5] = Room.text(STAGE), [REL] = "return {" } }) do
		local W = both({ disk = disk, cv = { kh2sora_town_day = want } })
		local other = 1 - tonumber(want)
		stands(W, other); check.eq(W.net.kh2sora_town_days, tostring(other)); check.eq(lines(W, "^TOWN day none key=tt0%d why="), 1); check.eq(lines(W, "Setup"), 0)
		local host = W.player({ host = true, x = 400 })
		W.day(host, want); turn(W); stands(W, other); check.eq(W.said[1][2], "Not in the server's build. Run Setup again.")
		W.set("kh2sora_town_day", want); W.tick(3); stands(W, other)
	end
end)

check.run("a client whose table of one day differs builds nothing on that day only", function()
	local W = both()
	local host = W.player({ host = true, x = 400 })
	local C = both({ server = false, net = W.net, disk = { [REL] = Room.text(Room.room()), [REL5] = Room.text(Room.room({ key = "tt05", high = 40 })) } })
	check.eq(C.mirror(W)[1].built, true); for _, e in ipairs(C.ents) do e:Remove() end; C.tick()
	W.use(); W.day(host, "1"); turn(W)
	C.use(); for _, e in ipairs(C.mirror(W)) do check.eq(e.built, nil) end
	check.eq(key(C), "tt05"); check.eq(C.has("^TOWN off why=differ side=cl key=tt05") ~= nil, true, table.concat(C.logs, "\n")); for _, e in ipairs(C.ents) do e:Remove() end; C.tick()
	W.use(); W.day(host, "0"); turn(W); C.use(); for _, e in ipairs(C.mirror(W)) do check.eq(e.built, true) end
end)

check.run("the test command on another map has its days too", function()
	local W = both({ map = "gm_flatgrass", floor = -12800, cv = { kh2sora_feature_town = "0", kh2sora_debug_tools = "1" } })
	local host = W.player({ host = true })
	W.command("kh2sora_dbg_town", host, "1"); W.tick(); local z = -12800 + 3000
	host.pos = V(0, 0, z); W.day(host, "1"); turn(W); stands(W, 1); check.eq(host.pos.z, z + 36)
end)

-- ---- the pieces of wave 2 together (second join)
local function pair() -- -> a server with both days and the two words of each day's ground
	local W = both()
	return W, "tt04:" .. W.net[REL], "tt05:" .. W.net[REL5]
end
check.run("another day: the plain question is asked again; who has the other day's ground alone is plain on this day only, and is put up when his own comes", function()
	local W, normal, stage = pair()
	local host = W.player({ host = true, x = 400, y = 300 })
	local whole, one, two, none = W.player({ x = 0, y = 0, has = normal .. " " .. stage }), W.player({ x = 60, y = 60, has = normal .. " tt05:ffffffff" }),
		W.player({ x = -100, y = 100, z = -4, has = "tt04:ffffffff " .. stage }), W.player({ x = 100, y = -100, z = -4, has = "none" })
	local seat = W.thing({ x = 0, y = 150, z = 0, class = "prop_vehicle_prisoner_pod" })
	W.tick(3)
	local function plain(p) return W.KH2Sora.TownPlain(p) end
	check.eq(plain(whole), false); check.eq(plain(one), false); check.eq(plain(two), true); check.eq(plain(none), true)
	for _, p in ipairs({ whole, one, two, none }) do p.moved, p.rules, p.resets = nil, 0, {} end
	W.set("kh2sora_town_day", "1"); turn(W)
	stands(W, 1)
	check.eq(plain(whole), false); check.eq(plain(one), true, "his is another one"); check.eq(one.nw2.kh2sora_town_plain, true, "and every PC hears it"); check.eq(plain(two), false); check.eq(plain(none), true)
	check.eq(whole.pos.z, 36); check.eq(one.moved, nil, "not lifted onto what he does not have"); check.eq(none.moved, nil)
	check.eq(two.moved, 1, "put up, once"); check.eq(two.resets[1], "tp"); outside(two, "two")
	check.eq(one.rules, 1); check.eq(whole.rules, 0); check.eq(none.rules, 0, "the same answer: the engine is not told")
	W.tick(70); check.eq(one.moved, nil); check.eq(none.moved, nil); check.eq(two.moved, 1)
	local e = W.pieces()[1]
	check.eq(W.run("ShouldCollide", one, e), false); check.eq(W.run("ShouldCollide", two, e), nil)
	W.set("kh2sora_town_day", "0"); turn(W)
	check.eq(plain(one), false); check.eq(one.moved, 1, "the normal day is his again: up onto it"); check.eq(one.pos.z >= 0, true); check.eq(plain(two), true); check.eq(two.moved, 1)
	-- the pieces that come back round a plain player do not lift him either
	W.cleanup(); W.tick(3); check.eq(two.moved, 1); check.eq(none.moved, nil)
	-- his word comes in the same moment
	W.set("kh2sora_town_day", "1"); none.has = stage; turn(W, 2); check.eq(plain(none), false); check.eq(none.moved, 1); outside(none, "none"); check.eq(seat.pos.z, 36)
end)

check.run("another day: a seated or flying player whose ground comes is not moved", function()
	local W, _, stage = pair()
	local sits, flies = W.player({ x = 0, y = 0, z = -4, has = stage }), W.player({ x = 90, y = 0, z = -4, has = stage, mt = MOVETYPE_NOCLIP })
	sits.car = true; W.tick(2)
	W.set("kh2sora_town_day", "1"); turn(W)
	check.eq(W.KH2Sora.TownPlain(sits), false); check.eq(sits.car, true); check.eq(sits.moved, nil); check.eq(flies.moved, nil)
end)

check.run("the remover's right click on something tied to the ground says why nothing happens: one line, his own, not again for 10 seconds", function()
	local W = new()
	local p, q, e = W.player(), W.player(), W.pieces()[2]
	local button, loose = W.thing({ x = 0, y = 300 }), W.thing({ x = 90, y = 300 })
	W.tie(button, e)
	local function click(who, ent, b, name) return W.run("CanTool", who, { Entity = ent }, name or "remover", nil, b) end
	check.eq(click(p, button, 2), false); check.eq(#W.said, 1); check.eq(W.said[1][1], p)
	check.eq(W.said[1][2], "This is tied to the ground of Twilight Town. Remove it with a left click.")
	W.tick(64 * 9); check.eq(click(p, button, 2), false); check.eq(#W.said, 1, "not more than once in 10 seconds")
	check.eq(click(q, button, 2), false); check.eq(#W.said, 2, "another player reads his own")
	W.tick(64 * 2); click(p, button, 2); check.eq(#W.said, 3)
	W.tick(64 * 11)
	click(p, button, 1); click(p, button, 3); click(p, button, 2, "weld"); click(p, loose, 2); click(p, e, 2); check.eq(click(p, button, nil), false); check.eq(#W.said, 3, "only that click")
end)

check.run("one piece GMod does not make solid the first time: tried again, on the server and on a client; the others are left alone", function()
	local W = both({ start = false })
	W.nomesh = function(e) return e:GetPiece() == 2 end
	W.run("InitPostEntity"); W.tick()
	local first = W.pieces()
	check.eq(first[1].built, true); check.eq(first[2].built, nil)
	W.tick(40); check.eq(W.pieces()[2].built, nil)
	W.nomesh = nil; W.tick(64 * 5)
	for i, e in ipairs(W.pieces()) do check.eq(e, first[i], "no piece is made anew for it"); check.eq(e.built, true, i) end
	check.eq(lines(W, "^TOWN built side=sv piece=2 "), 1); check.eq(lines(W, "^TOWN off why=no physics"), 1)
	local C = both({ server = false, net = W.net })
	C.nomesh = function(e) return e:GetPiece() == 2 end
	local list = C.mirror(W)
	check.eq(list[2].built, nil)
	C.nomesh = nil
	for _ = 1, 40 do C.tick(); for _, e in ipairs(list) do e:Think() end end
	check.eq(list[2].built, true); check.eq(lines(C, "^TOWN built side=cl piece=1 "), 1)
	check.eq(C.cv.kh2sora_town_has:find("^tt04:") ~= nil, true, "one lost try is no word to the server")
end)

check.run("a client that could not make a piece solid said none; when GMod takes it after all he says what he has again", function()
	local W = both()
	local C = both({ server = false, net = W.net, })
	C.nomesh = function(e) return e:GetPiece() == 2 end
	local list = C.mirror(W)
	local function go(n) for _ = 1, n do C.tick(); for _, e in ipairs(list) do e:Think() end end end
	go(64 * 3); check.eq(C.cv.kh2sora_town_has, "none"); local tries = 0
	C.nomesh = function(e) if e:GetPiece() == 2 then tries = tries + 1 return true end end
	go(64 * 20); check.eq(tries > 2 and tries < 12, true, "less and less often: " .. tries)
	C.nomesh = nil; go(64 * 5)
	check.eq(list[2].built, true); check.eq(C.cv.kh2sora_town_has:find("^tt04:%x+ tt05:%x+$") ~= nil, true, C.cv.kh2sora_town_has)
end)

check.run("only the day that stands is kept in memory, on both sides; a change reads the other one", function()
	local function kept(L, net)
		local seen = setmetatable({}, { __mode = "k" })
		local L2 = both({ server = L, start = false, net = net })
		local read, own = L2.KH2Sora.GenLoad.read, L2.KH2Sora.GenLoad.ownOf
		function L2.KH2Sora.GenLoad:read(rel, o) local t, a, b = read(self, rel, o) if t then seen[t] = t.key end return t, a, b end
		function L2.KH2Sora.GenLoad:ownOf(rel, h) local o = own(self, rel, h) if o and o.fn then seen[o.fn] = "compiled " .. rel:match("tt%d+") end return o end
		return L2, function()
			L2.use(); if jit then jit.flush() end -- (a compiled trace may hold a table it has met)
			collectgarbage(); collectgarbage()
			local t = {}
			for _, k in pairs(seen) do t[k] = true end
			local s = {} for k in pairs(t) do s[#s + 1] = k end table.sort(s)
			return table.concat(s, " ")
		end
	end
	local W, on = kept(true)
	W.run("InitPostEntity"); W.tick(3)
	check.eq(on(), "tt04"); check.eq(W.net.kh2sora_town_days, "0 1"); check.eq(W.net[REL5]:match("^%x+$") ~= nil, true, "its number is known all the same")
	W.set("kh2sora_town_day", "1"); turn(W, 3); check.eq(on(), "tt05"); stands(W, 1)
	W.set("kh2sora_town_day", "0"); turn(W, 3); check.eq(on(), "tt04"); stands(W, 0)
	local C, his = kept(false, W.net)
	C.mirror(W); C.tick(); for _, e in ipairs(C.pieces()) do e:Think() end
	check.eq(his(), "tt04")
	W.use(); W.set("kh2sora_town_day", "1"); turn(W, 3)
	C.use(); local old = C.pieces(); C.mirror(W); for _, e in ipairs(old) do e:Remove() end; C.tick(3)
	check.eq(his(), "tt05"); check.eq(C.pieces()[1].built, true)
end)

check.run("the other day's file is gone or broken by the time it is wanted: the day that stands stays, one line", function()
	local W = both()
	local host = W.player({ host = true, x = 400 })
	W.disk[REL5] = "return {"
	W.day(host, "1"); turn(W, 3); stands(W, 0); check.eq(lines(W, "^TOWN day stays key=tt04 why="), 1, table.concat(W.logs, "\n"))
	-- another whole one meanwhile (Setup has run): that one, with its own number and places
	W.disk[REL5] = Room.text(STAGE):gsub("^%-%- made up for a test", "-- another head") .. " "
	W.day(host, "1"); turn(W, 3); stands(W, 1); check.eq(W.pieces()[1]:GetHash(), W.net[REL5])
end)

check.run("under the stage: a Drive orb on the square is lifted too, and falls onto the stage; one on its way to somebody is left alone; back: it falls again", function()
	local W = both()
	local function orb(p) p.class, p.mt, p.solid, p.half, p.tall, p.loose = "kh2sora_driveorb", 0, false, 1, 1, 0; p.orb = {}; p = W.thing(p); p.at = p.pos; p.pos = V(0, 0, -900)
		function p:Where() return self.at end; function p:Shift(by) self.at, self.moved = self.at + by, true end; function p:Loose() self.loose = self.loose + 1 end return p end
	local lies, flies, beside = orb({ x = 50, y = 50, z = 0 }), orb({ x = 90, y = 50, z = 20, taken = true }), orb({ x = 450, y = 450, z = 0 })
	W.set("kh2sora_town_day", "1"); turn(W)
	check.eq(lies.at.z >= 35 and lies.at.z <= 37, true, lies.at.z); check.eq(lies.loose, 1); check.eq(flies.moved, nil); check.eq(beside.moved, nil); check.eq(beside.loose, 0)
	lies.at = V(50, 50, 35); W.set("kh2sora_town_day", "0"); turn(W); check.eq(lies.loose, 2, "its ground has gone")
end)

check.run("a ducked player is asked with his own body: he is lifted where there is room for him as he is", function()
	local W = both()
	local low, tall = W.player({ x = 0, y = 0, duck = true }), W.player({ x = 0, y = 150 })
	W.bodies = { V(0, 0, 75), V(0, 150, 75) }
	W.set("kh2sora_town_day", "1"); turn(W)
	check.eq(low.pos, V(0, 0, 36)); check.eq(#low.resets, 0); check.eq(#tall.resets, 1, "standing he has no room there: a free place")
end)
check.run("a fall: the place where he stood ducked is good for him as long as he is ducked", function()
	for _, duck in ipairs({ true, false }) do
		local W = new()
		local p = W.player({ x = -300, y = -300, duck = true })
		p.on = W.pieces()[1]; W.tick(40)
		W.bodies = { V(-300, -300, 50) }; p.duck, p.on, p.pos = duck, nil, V(0, 0, -400); W.tick()
		check.eq(p.pos.x == -300 and p.pos.y == -300, duck, tostring(duck))
	end
end)

check.run("a player who flew into the ground is lifted when he comes out of noclip; one who stands well, flies on or has another ground is not", function()
	local W, normal = pair()
	local function fly(p) p.mt = MOVETYPE_NOCLIP return W.player(p) end
	local low, well, on, plain = fly({ x = 0, y = 300, z = -4 }), fly({ x = 100, y = 300, z = 5 }), fly({ x = 200, y = 300, z = -4 }), fly({ x = 300, y = 300, z = -4, has = "none" })
	local dead = fly({ x = 400, y = 300, z = -4 })
	W.tick(20); for _, p in ipairs({ low, well, on, plain }) do check.eq(p.moved, nil) end
	low.mt, well.mt, plain.mt, dead.alive = MOVETYPE_WALK, MOVETYPE_WALK, MOVETYPE_WALK, false
	W.tick(); check.eq(low.moved, 1); check.eq(low.pos, V(0, 300, 0)); check.eq(#low.resets, 0)
	W.tick(20); check.eq(low.moved, 1); check.eq(well.moved, nil); check.eq(on.moved, nil); check.eq(plain.moved, nil); check.eq(dead.moved, nil); check.eq(normal ~= nil, true)
end)
