-- The tram in the town (entities/kh2sora_towntram.lua, sh_, sv_, cl_towntram.lua): a server and a client under lib/town_stub.lua, on made-up rooms. Rules: test_towntram.lua.
local check = require("lib.check")
local Stub = require("lib.town_stub")
local Room = require("lib.town_room")
local Tram = require("kh2sora.core.towntram")
local V = Stub.V
local GEN, R = "kh2sora/gen/town_", 380
local AT = { 5000, 0, 0 }
local AREAS = { { id = "second", name = "Second", at = AT, days = { "tt03" } } }

local function drives(rise) -- a ring ; rise = u: up one half of it and down the other
	local t = { step = 2 * math.pi * R / 240, way = {}, lo = { -230, -50, -4 }, hi = { 70, 50, 156 } }
	for i = 0, 239 do
		local a = math.rad(i * 1.5)
		for _, v in ipairs({ R * math.cos(a), R * math.sin(a), 4 + (rise or 0) * (1 - math.cos(a)), (i * 1.5 + 270) % 360 - 180 }) do t.way[#t.way + 1] = v end
	end
	t.react, t.aim = { { 1, 140, 0, 40, 50, 60 }, { 1, -300, 0, 40, 50, 60 }, { 2, 60, 0, 126, 80, 24 }, { 2, -220, 0, 126, 80, 24 } }, { -80, 0 }
	return t
end
local TRI = { 0, 0, 0, 0, 0, 255, 128, 64, 255, 320, 0, 0, 4096, 0, 255, 255, 255, 255, 0, 320, 0, 0, 2048, 1, 2, 3, 255 }
local function picture(key, tram)
	local t = { v = 1, key = key, sky = {}, layers = { { cell = "q1", mat = "town/" .. key, how = "solid", order = 1, tris = TRI } } }
	if tram then t.objects = { models = { { lists = { { mat = "town/tram", how = "solid", bone = 1, tris = TRI } } } }, things = {}, tram = { model = 1, sound = "kh2sora_town/tt03_tram.wav", jump = "town/jump.wav", jumpon = "town/jumpon.wav", far = 2000 } } end
	return t
end
local function disk(o)
	o = o or {}
	local d = {}
	for _, k in ipairs({ "tt04", "tt03" }) do
		local t = Room.room({ key = k, bench = false })
		if k == "tt03" and o.tram ~= false then t.tram = o.tram or drives() end
		d[GEN .. k .. ".lua"], d[GEN .. k .. "_pic.lua"] = Room.text(t), Room.text(picture(k, k == "tt03"))
	end
	return d
end
local FILES = { "kh2sora/sh_mapask.lua" }
local function world(o)
	o = o or {}
	local cv = { kh2sora_feature_townareas = "1" }
	return Stub.new({ all = true, cv = cv, areas = AREAS, most = 50, disk = o.disk or disk(o), single = o.single })
end
-- a client of it ; his own clock runs ahead of what the server last said by `ahead` s
local function client(W, o)
	o = o or {}
	local C = Stub.new({ all = true, server = false, net = W.net, cv = { kh2sora_feature_townareas = "1" }, areas = AREAS, most = 50, disk = o.disk or disk() })
	C.sounds = {}
	_G.UnPredictedCurTime = function() return C.real or C.now end
	_G.IsFirstTimePredicted = function() return C.first ~= false end
	_G.CreateSound = function(_, f) local s = { f = f, on = false, SetSoundLevel = function() end, PlayEx = function(q, v) q.on, q.v = true, v end, ChangeVolume = function(q, v) q.v = v end, FadeOut = function(q) q.on = false end, Stop = function(q) q.on = false end } C.sounds[#C.sounds + 1] = s return s end
	return C
end
local function word(e, c) for k, v in pairs(e.nw) do c.nw[k] = v end end -- what the server has told of it comes in
local function on(e, ahead, left, up) -- a place beside / on it as it stands now
	local p = KH2Sora.TownTram.pose(e, CurTime(), {})
	return V(AT[1] + p[1] + p.c * ahead - p.s * left, AT[2] + p[2] + p.s * ahead + p.c * left, p[3] + (up or -4))
end
local function local_(e, v, time) -- where v is in its own axes at that time
	local p = KH2Sora.TownTram.pose(e, time, {})
	local x, y = v.x - AT[1] - p[1], v.y - AT[2] - p[2]
	return p.c * x + p.s * y, p.c * y - p.s * x, v.z - p[3]
end
local function said(W, pat) local n = 0 for _, l in ipairs(W.logs) do if l:find(pat) then n = n + 1 end end return n end

check.run("no tram in any table: no entity, no hook, nothing asked for", function()
	local W = world({ tram = false })
	W.tick(5)
	check.eq(#W.trams(), 0) check.eq(#W.pieces() > 0, true) check.eq(W.count("SetupMove"), 0) check.eq(W.count("SetupPlayerVisibility"), 0) check.eq(said(W, "tram"), 0)
end)

check.run("it stands in its area, once, solid on both sides alike; clean up brings it back; the switch takes it and its hooks away", function()
	local W = world()
	W.tick(5)
	check.eq(#W.trams(), 1)
	local e = W.trams()[1]
	check.eq(e:GetKey(), "tt03") check.eq(e.built, true) check.eq(e.phys.moves, false) check.eq(e.custom, true)
	check.eq(e.lo.x, -230) check.eq(e.hi.z, 156) check.eq(#e.mesh, 36)
	for _, v in ipairs(e.mesh) do check.eq((v.x == -230 or v.x == 70) and (v.y == -50 or v.y == 50) and (v.z == -4 or v.z == 156), true) end
	local C = client(W) W.use() local copies = C.use() and C.mirror(W)
	local c = C.trams()[1]
	check.eq(#C.trams(), 1) check.eq(c.built, true) check.eq(#c.mesh, 36)
	for i, v in ipairs(c.mesh) do check.eq(v == e.mesh[i], true) end
	W.use() W.cleanup() W.tick(3)
	check.eq(#W.trams(), 1) check.eq(W.trams()[1] ~= e, true)
	W.set("kh2sora_feature_town", "0") W.tick(3)
	check.eq(#W.trams(), 0) check.eq(W.count("SetupMove") + W.count("SetupPlayerVisibility") + W.count("FinishMove"), 0)
	check.eq(copies ~= nil, true)
end)

check.run("its solid looks outward on all six sides", function()
	local W = world()
	local e = W.trams()[1]
	for i = 1, #e.mesh, 3 do
		local a, b, c = e.mesh[i], e.mesh[i + 1], e.mesh[i + 2]
		local u, w = b - a, c - a
		local n = V(u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x)
		local m = V((a.x + b.x + c.x) / 3 + 80, (a.y + b.y + c.y) / 3, (a.z + b.z + c.z) / 3 - 76) -- (from its middle)
		check.eq(n.x * m.x + n.y * m.y + n.z * m.z > 0, true, "triangle " .. i)
	end
end)

check.run("a damaged way: one line, no tram, the town stands", function()
	local t = drives() t.hi = { 1, 2 }
	local W = world({ tram = t })
	W.tick(3)
	check.eq(#W.trams(), 0) check.eq(#W.pieces() > 0, true) check.eq(said(W, "^TOWN no tram key=tt03"), 1)
end)

check.run("it drives without a word; what the snapshot has of its place never changes", function()
	local W = world()
	local p = W.player({ x = AT[1], y = 0, z = 0, yaw = 90 }) -- (in the middle of the ring: near enough to see it always)
	W.tick(64) -- (before he came nobody saw it, so it hurried)
	local e, before = W.trams()[1], {}
	for k, v in pairs(e.nw) do before[k] = v end
	local far, last = 0, nil
	for _ = 1, 64 * 30 do
		W.tick()
		if last then far = far + math.sqrt((e.pos - last):DistToSqr(V())) end
		last = e.pos
		W.run("SetupPlayerVisibility", p)
		check.eq(e.pos == e:GetOrigin(), true) check.eq(e.ang.y, 0)
	end
	for k, v in pairs(before) do check.eq(e.nw[k] == v, true, k) end
	check.near(far, 30 * 60 * Tram.SLOW, 60 * Tram.SLOW)
	check.eq(#W.sent, 0)
end)

check.run("server and client have it in the same place at the same time, over a stop and a start, also when the word comes late", function()
	local W = world()
	local C = client(W)
	C.mirror(W)
	local e, c = W.trams()[1], C.trams()[1]
	W.use()
	W.tick(20)
	local late, stops = {}, 0
	local spot = on(e, 260, 0)
	local p = W.player({ x = spot.x, y = spot.y, z = 0 })
	for i = 1, 64 * 6 do
		W.use()
		if i == 64 * 3 then p.pos = V(0, 0, 0) end
		W.tick()
		late[#late + 1] = { at = W.now + 0.05, t0 = e:GetT0(), s0 = e:GetS0(), v0 = e:GetV0(), v1 = e:GetV1() }
		if e:GetV1() == 0 then stops = stops + 1 end
		local a = KH2Sora.TownTram.pose(e, W.now, {})
		C.use()
		while late[1] and late[1].at <= W.now do local w = table.remove(late, 1) c.nw.T0, c.nw.S0, c.nw.V0, c.nw.V1 = w.t0, w.s0, w.v0, w.v1 end
		local b = KH2Sora.TownTram.pose(c, W.now, {})
		for k = 1, 3 do check.near(a[k], b[k], 0.01, "tick " .. i) end
	end
	check.eq(stops > 60, true) check.eq(e:GetV1(), Tram.FAST < 1 and 0 or e:GetV1())
end)

check.run("who stands on it is where he stood on it, foreseen on his PC to the last hair, however far ahead that is", function()
	local W = world()
	local C = client(W)
	C.mirror(W)
	local e, c = W.trams()[1], C.trams()[1]
	W.use() W.tick(5)
	local at = on(e, -80, 20, 156)
	local p, me = W.player({ x = at.x, y = at.y, z = at.z }), nil
	p.on = e
	C.use() me = C.player({ x = at.x, y = at.y, z = at.z, nw2 = p.nw2 }) me.on = c
	local t0 = W.now
	local lx, ly = nil, nil
	local ahead = {}
	for i = 1, 400 do
		local t = t0 + i / 64
		C.use() word(e, c) C.now = t
		local mine = C.move(me)
		ahead[i] = mine
		W.use() W.tick()
		check.near(W.now, t, 1e-9)
		local his = W.move(p)
		check.near(his.x, mine.x, 0.02) check.near(his.y, mine.y, 0.02) check.near(his.z, mine.z, 0.02)
		local x, y, z = local_(e, his, t)
		if i == 1 then lx, ly = x, y end
		check.near(x, lx, 0.02, "he slides") check.near(y, ly, 0.02) check.near(z, 156, 0.02)
	end
	check.eq(e:GetV1() > Tram.SLOW, true) -- (it hurries with him, as KH2's)
	check.eq(math.sqrt((ahead[1] - ahead[400]):DistToSqr(V())) > 100, true)
end)

check.run("its way climbs and falls: who stands on it, Sora or not, a crate and an NPC go up and down with it", function()
	local W = world({ tram = drives(190) }) -- (half as steep as a stair, so more than 1 u a tick)
	local C = client(W, { disk = disk({ tram = drives(190) }) })
	C.mirror(W)
	local e, c = W.trams()[1], C.trams()[1]
	W.use() W.player({ x = AT[1], y = 0, z = 0 }) W.tick(5)
	local at, box, npc = on(e, -80, 20, 156), on(e, -160, 0, 156), on(e, 20, 0, 156)
	local p, crate, man = W.player({ x = at.x, y = at.y, z = at.z }), W.thing({ x = box.x, y = box.y, z = box.z }), W.thing({ x = npc.x, y = npc.y, z = npc.z, npc = true })
	p.on = e
	C.use() local me = C.player({ x = at.x, y = at.y, z = at.z, nw2 = p.nw2 }) me.on = c
	local top, low = -1e9, 1e9
	for i = 1, 64 * 12 do
		W.use() W.tick()
		local x, y, z = local_(e, W.move(p), W.now)
		check.near(x, -80, 0.05, "left behind, tick " .. i) check.near(y, 20, 0.05) check.near(z, 156, 0.05)
		for _, q in ipairs({ { crate, -160 }, { man, 20 } }) do
			x, y, z = local_(e, q[1].pos, W.now)
			check.near(x, q[2], 0.05, "tick " .. i) check.near(z, 156, 0.05)
		end
		top, low = math.max(top, p.pos.z), math.min(low, p.pos.z)
		C.use() word(e, c) C.now = W.now
		local mine = C.move(me)
		check.near(mine.x, p.pos.x, 0.05) check.near(mine.z, p.pos.z, 0.05)
	end
	check.eq(top - low > 300, true)
end)

check.run("a client that joins in the moment between the word and the stop: it still drives there, and stops where it stops for all", function()
	local W = world()
	W.player({ x = AT[1], y = 0, z = 0 })
	W.tick(64)
	local e = W.trams()[1]
	local spot = on(e, 200, 0)
	W.player({ x = spot.x, y = spot.y, z = 0 })
	local n = 0
	repeat W.tick() n = n + 1 until e:GetV1() == 0 or n > 200
	check.eq(e:GetV1(), 0) check.eq(e:GetT0() > W.now + 0.1, true)
	local C = client(W)
	C.mirror(W)
	local c = C.trams()[1]
	for i = 1, 20 do
		W.use()
		local a = KH2Sora.TownTram.pose(e, W.now, {})
		C.use()
		local b = KH2Sora.TownTram.pose(c, W.now, {})
		for k = 1, 3 do check.near(b[k], a[k], 0.05, "tick " .. i) end
		W.use() W.tick()
	end
end)

check.run("nobody in its area: nothing is looked for there; who comes back finds it where the clock has it, and what stood on it is not thrown", function()
	local W = world()
	local me = W.player({ x = AT[1], y = 0, z = 0 })
	W.tick(64)
	local e, asked, find = W.trams()[1], 0, ents.FindInBox
	local box = on(e, -100, 0, 156)
	local crate = W.thing({ x = box.x, y = box.y, z = box.z })
	W.tick(3)
	ents.FindInBox = function(...) asked = asked + 1 return find(...) end
	me.pos = V(128, 0, 0) -- (home)
	W.tick(3) asked = 0
	local t0, s0, was = W.now, Tram.at(e.t, KH2Sora.TownTram.stretch(e), W.now), crate.pos
	W.tick(200)
	check.eq(asked, 0) check.eq(crate.pos == was, true)
	me.pos = V(AT[1], 0, 0)
	W.tick()
	check.eq(crate.pos == was, true, "taken along from where the tram was long ago")
	local p = KH2Sora.TownTram.pose(e, W.now, {})
	check.near(e.pos.x, AT[1] + p[1], 1e-6)
	check.eq(Tram.at(e.t, KH2Sora.TownTram.stretch(e), W.now) - s0 >= (W.now - t0) * 60 * Tram.SLOW - 0.1, true)
	W.tick(3) check.eq(asked > 0, true)
end)

check.run("it was waiting when the last one left: it still goes on", function()
	local W = world()
	local e = W.trams()[1]
	local spot = on(e, 160, 0)
	local p = W.player({ x = spot.x, y = spot.y, z = 0 })
	W.tick(40) check.eq(e:GetV1(), 0)
	p.pos = V(128, 0, 0)
	W.tick(64) check.eq(e:GetV1() > 0, true)
end)

check.run("a tram out of a save game goes when the town begins", function()
	local W = world()
	W.set("kh2sora_feature_town", "0") W.tick(3)
	local old = ents.Create("kh2sora_towntram")
	old:SetArea(2) old:SetKey("tt03") old:Spawn()
	W.set("kh2sora_feature_town", "1") W.tick(3)
	check.eq(old.removed, true) check.eq(#W.trams(), 1)
end)

check.run("a bridge over the way: who stands on it is kept there, it drives on under him; things too", function()
	local W = world()
	W.tick(5)
	local e = W.trams()[1]
	local at, box = on(e, -80, 0, 156), on(e, -120, 0, 156)
	local p, crate = W.player({ x = at.x, y = at.y, z = at.z }), W.thing({ x = box.x, y = box.y, z = box.z })
	p.on = e
	local trace, bridge = util.TraceHull, true
	util.TraceHull = function(t)
		if t.whitelist and bridge then return { Hit = true, StartSolid = false, Fraction = 0, HitPos = t.start } end
		return trace(t)
	end
	for _ = 1, 10 do W.tick() W.move(p) end
	check.near(p.pos.x, at.x, 1e-6) check.near(p.pos.y, at.y, 1e-6) check.eq(crate.pos == box, true)
	bridge = false
	W.tick() W.move(p)
	check.eq(p.pos == at, false) check.eq(crate.pos == box, false)
end)

check.run("a Sora on it: his mover's own places go along and he turns with it; in the air he is left behind", function()
	local W = world()
	W.tick(5)
	local e = W.trams()[1]
	local at = on(e, -80, 0, 156)
	local p = W.player({ x = at.x, y = at.y, z = at.z })
	p.on = e
	W.KH2Sora.IsSora = function() return true end
	W.KH2Sora.PushWay = function(_, d) p.way = d or "forgotten" end
	p.v = { DrawPos = at, StepPos = at + V(1, 0, 0), StepPrev = at - V(1, 0, 0), Yaw = 170, YawPrev = 168, Mode = 3 }
	for k in pairs(p.v) do p["Get" .. k] = function(s) return s.v[k] end p["Set" .. k] = function(s, x) s.v[k] = x end end
	W.tick()
	local x0, y0 = local_(e, p.v.StepPos, W.now - 1 / 64)
	W.move(p)
	check.eq(p.pos == p.v.DrawPos, true)
	local x, y = local_(e, p.v.StepPos, W.now)
	check.near(x, x0, 0.01) check.near(y, y0, 0.01) check.eq(p.v.Yaw > 170, true) check.near(p.v.Yaw - p.v.YawPrev, 2, 1e-9) check.eq(p.way, "forgotten")
	p.on = nil
	local was = p.pos
	W.tick() W.move(p)
	check.eq(p.pos == was, true)
end)

check.run("in its way at its side: put out on both sides alike; against a wall it goes through him, only in that command and only for him", function()
	local W = world()
	W.tick(5)
	local e = W.trams()[1]
	local at = on(e, -80, 40)
	local p = W.player({ x = at.x, y = at.y, z = 0 })
	W.move(p)
	local _, y = local_(e, p.pos, W.now)
	check.eq(y > 66, true) check.eq(e.notSolid ~= true, true)
	local wall = on(e, -80, 40)
	p.pos = V(wall.x, wall.y, 0)
	W.bodies[1] = V(wall.x, wall.y, 0)
	local within
	W.move(p, function(v) within = e.notSolid return v end)
	check.eq(within, true) check.eq(e.notSolid, false) check.eq(p.pos.x, wall.x)
	local q = W.player({ x = AT[1], y = 0, z = 0 })
	W.move(q, function(v) within = e.notSolid return v end)
	check.eq(within, false)
end)

check.run("nobody it does not concern: flying, dead, in a car, on the plain floor, far away", function()
	local W = world()
	W.tick(5)
	local e = W.trams()[1]
	for _, k in ipairs({ { mt = MOVETYPE_NOCLIP }, { alive = false }, { car = true }, { plain = true } }) do
		local at = on(e, -80, 40)
		local p = W.player({ x = at.x, y = at.y, z = 0, mt = k.mt, alive = k.alive, car = k.car })
		p.kh2sora_townplain = k.plain
		W.move(p)
		check.eq(p.pos.x, at.x)
	end
end)

check.run("things and NPCs that stand on it go along; what lies in its way is pushed; frozen or held things are left alone", function()
	local W = world()
	W.player({ x = AT[1], y = 0, z = 0 })
	W.tick(5)
	local e = W.trams()[1]
	local function thing(a, l, up, o) local v = on(e, a, l, up) o = o or {} o.x, o.y, o.z = v.x, v.y, v.z return W.thing(o) end
	local crate, high, npc = thing(-100, 0, 156), thing(-100, 0, 176), thing(-50, 0, 156, { npc = true })
	local ice, mine, way, street = thing(-200, 0, 156, { frozen = true }), thing(40, 0, 156, { held = true }), thing(-80, 45, -4), thing(-80, 90, -4)
	local t0 = W.now
	local a = { local_(e, crate.pos, t0) }
	local street0, ice0, mine0 = street.pos, ice.pos, mine.pos
	W.tick(20)
	for _, x in ipairs({ crate, high }) do local b = { local_(e, x.pos, W.now) } check.near(b[1], a[1], 0.05) check.near(b[2], a[2], 0.05) end
	check.near((local_(e, npc.pos, W.now)), -50, 0.05) check.eq((npc.turned or 0) > 1, true) check.eq((crate.turned or 0) > 1, true)
	check.eq(ice.pos == ice0, true) check.eq(mine.pos == mine0, true) check.eq(street.pos == street0, true) check.eq(street.flies, nil)
	check.eq(way.flies ~= nil and way.wakes > 0, true)
end)

check.run("the tools do not take it, and nobody is put back onto its roof after a fall", function()
	local W = world()
	W.tick(5)
	local e, p = W.trams()[1], W.player({ x = AT[1] - 300, y = 0, z = 0 })
	check.eq(W.run("PhysgunPickup", p, e), false) check.eq(W.run("CanProperty", p, "remover", e), false) check.eq(W.run("CanTool", p, { Entity = e }, "remover", {}, 1), false)
	p.on = W.pieces()[#W.pieces()]
	W.tick(64)
	local at = on(e, -80, 0, 156)
	p.pos, p.on = at, e
	W.tick(64)
	p.pos, p.on = V(AT[1], 0, -2000), nil
	W.tick(2)
	check.eq(p.pos.z < 100 and p.pos.z > -10, true)
end)

check.run("the reaction button at it: his PC and the server reckon the same jump, for each player his own", function()
	local W = world()
	local C = client(W) C.mirror(W)
	local e, c = W.trams()[1], C.trams()[1]
	W.use() W.tick(5)
	local M = require("kh2sora.core.movemath")
	for _, q in ipairs({ { 150, 10, -4, 1, 10 }, { -320, 0, -4, 1, 20 }, { -270, 40, 90, 2, 20 } }) do
		W.use()
		local at = on(e, q[1], q[2], q[3])
		local a = KH2Sora.TownTramLeap(W.player({ x = at.x, y = at.y, z = at.z }), at)
		C.use() word(e, c) C.now = W.now
		local b = KH2Sora.TownTramLeap(C.player({ x = at.x, y = at.y, z = at.z }), at)
		check.eq(a.kind, q[4]) check.eq(a.speed, q[5]) check.near(a.x * a.x + a.z * a.z, 1, 1e-9)
		for _, k in ipairs({ "kind", "x", "z", "speed" }) do check.near(a[k], b[k], 1e-4, k) end
		W.use()
		local mid, way = on(e, -80, 0), M.from_gmod(1, 0, 0)
		local to = M.from_gmod(mid.x - at.x, mid.y - at.y, 0)
		check.near(a.x * to.z - a.z * to.x, 0, 1e-3, "towards its middle") check.eq(a.x * to.x + a.z * to.z > 0, true) check.eq(way ~= nil, true)
	end
	W.use()
	local at = on(e, 150, 0)
	local p = W.player({ x = at.x, y = at.y, z = 0 }) p.kh2sora_townplain = true
	check.eq(KH2Sora.TownTramLeap(p, at), nil, "he has not this ground") p.kh2sora_townplain = nil
	check.eq(KH2Sora.TownTramLeap(p, on(e, -80, 100)), nil) check.eq(KH2Sora.TownTramLeap(p, V(0, 0, 0)), nil)
	local old = drives() old.react = nil
	W = world({ tram = old }) W.tick(3) e = W.trams()[1]
	check.eq(e.built, true) check.eq(KH2Sora.TownTramLeap(p, on(e, 150, 0)), nil, "a build without the places")
end)

check.run("the prompt: there where it is offered, dark when he cannot, gone with the tram; everybody hears a jump once", function()
	local W = world()
	W.tick(5)
	local C = client(W) C.mirror(W)
	local c, K = C.trams()[1], C.KH2Sora
	local sets, air, mode = 0, false, "idle"
	local RS = { entries = {} }
	function RS.set(id, e) sets = sets + 1 RS.entries[id] = e end
	function RS.clear(id) RS.entries[id] = nil end
	K.ReactionSlot, K.IsSora, K.InAir = RS, function() return true end, function() return air end
	K.AnimPick = { mode_name = function(i) return i end }
	local steps = {}
	K.Sound = { play_step = function(p, n) steps[#steps + 1] = n end }
	local at = on(c, 150, 0)
	local me = C.player({ x = at.x, y = at.y, z = 0 })
	c.nw.V0, c.nw.V1 = 0, 0 -- (it stands)
	c.nw.S0 = Tram.at(c.t, KH2Sora.TownTram.stretch(c), C.now) c.nw.T0 = C.now
	me.pos = on(c, 150, 0)
	local obj = K.TownObjBuild(picture("tt03", true).objects, AT, nil, nil) obj.key = "tt03" c:Think() K.TownObjDraw(obj, "solid")
	c:Think() c:Think()
	local e = RS.entries.tram_rc
	check.eq(e.text, "Jump") check.eq(e.action, "tram") check.eq(e.keys.use, true) check.eq(e.dim, nil) check.eq(sets, 1, "no new table each frame")
	air = true me.pos = on(c, 150, 0, 10) c:Think() e = RS.entries.tram_rc check.eq(e.dim, true) check.eq(e.lasts, nil, "in the air: a moment") check.eq(e.action, nil) check.eq(e.keys.use, nil, "E stays Garry's Mod's")
	me.pos = on(c, 60, 0, 90) c:Think() e = RS.entries.tram_rc check.eq(e.text, "Jump on") check.eq(e.action, "tram")
	me.GetKS_form = function() return 6 end c:Think() check.eq(RS.entries.tram_rc.dim, true, "Anti Form") check.eq(RS.entries.tram_rc.lasts, true, "as long as that lasts") me.GetKS_form = function() return 1 end c:Think() check.eq(RS.entries.tram_rc.dim, nil)
	local rides = "board_roll" K.BoardMode = function() return rides end c:Think() check.eq(RS.entries.tram_rc, nil, "on the skateboard the button is its own") rides = nil c:Think() check.eq(RS.entries.tram_rc.text, "Jump on")
	me.pos = on(c, -80, 200) c:Think() check.eq(RS.entries.tram_rc, nil)
	me.pos = on(c, 60, 0, 90) c:Think() check.eq(RS.entries.tram_rc ~= nil, true) me.alive = false c:Think() check.eq(RS.entries.tram_rc, nil) me.alive = true
	-- another one jumps
	C.screen.eye = V(AT[1], 100, 64)
	local heard, seq = {}, 5
	local o = C.player({ x = AT[1], y = 0, z = 0 })
	o.GetMode, o.GetKS_mseq, o.IsDormant = function() return mode end, function() return seq end, function() return false end
	o.EmitSound = function(_, f, _, _, v) heard[#heard + 1] = f check.eq(v > 0 and v <= 0.8, true) end
	c:Think() check.eq(#heard, 0)
	mode, seq = "leap", 6 c:Think() c:Think() check.eq(table.concat(heard, " "), "town/jump.wav")
	mode, seq = "leapon", 7 c:Think() c:Think() mode, seq = "fall", 8 c:Think() check.eq(table.concat(heard, " "), "town/jump.wav town/jumpon.wav") check.eq(table.concat(steps, " "), "25 25")
	C.screen.eye = V(AT[1], 9000, 64) mode, seq = "leap", 9 c:Think() check.eq(#heard, 2, "too far to be heard")
	me.pos = on(c, 60, 0, 90) c:Think() check.eq(RS.entries.tram_rc ~= nil, true) c:Remove() C.tick(2) check.eq(RS.entries.tram_rc, nil)
	K.TownObjDrop(obj)
end)

check.run("the picture: drawn where it stands for who is ahead of the server, its loop only while it drives, all of it gone with it", function()
	local W = world()
	W.tick(5)
	local C = client(W)
	C.mirror(W)
	local c, S = C.trams()[1], C.screen
	local me = C.player({ x = AT[1], y = 0, z = 0 })
	local obj = C.KH2Sora.TownObjBuild(picture("tt03", true).objects, AT, nil, nil)
	obj.key = "tt03"
	check.eq(next(obj.mats), nil) check.eq(next(obj.own) ~= nil, true)
	local ahead = 0.1
	for _ = 1, 200 do -- (his commands' time is 0.1 s and a tick past the picture's)
		C.real = C.now
		C.now = C.real + ahead + 1 / 64
		C.move(me)
		C.now = C.real + 1 / 64
		C.real = nil
		c:Think()
	end
	S.clear()
	C.KH2Sora.TownObjDraw(obj, "solid")
	check.eq(#S.drawn, 1, table.concat(C.logs, "\n")) check.eq(S.drawn[1].mat, "town/tram")
	local p = C.KH2Sora.TownTram.pose(c, C.now + ahead, {})
	check.near(S.drawn[1].x, AT[1] + p[1], 0.05) check.near(S.drawn[1].y, AT[2] + p[2], 0.05)
	check.near(c.pos.x, AT[1] + p[1], 0.05)
	c:Think()
	check.eq(#C.sounds, 1) check.eq(C.sounds[1].f, "kh2sora_town/tt03_tram.wav") check.eq(C.sounds[1].on, true)
	-- how far it carries: whole near by, then evenly less
	local near = 560 / 2.54
	for _, d in ipairs({ 100, near, 700, 1500, 1990, 2500 }) do
		S.eye = c.pos + V(0, 0, d) c:Think()
		check.near(C.sounds[1].v, 0.8 * math.max(0, math.min(1, 1 - (d - near) / (2000 - near))), 0.011, d .. " u away")
	end
	S.eye = V(0, 0, 64)
	c.nw.T0, c.nw.S0, c.nw.V0, c.nw.V1 = C.now, 0, 0, 0
	c:Think()
	check.eq(C.sounds[1].on, false)
	c.nw.T0, c.nw.V1 = C.now + 0.01, Tram.SLOW C.now = C.now + 1 c:Think() check.eq(C.sounds[1].on, true)
	c:Remove() C.tick(2)
	check.eq(C.sounds[1].on, false)
	S.clear() C.KH2Sora.TownObjDraw(obj, "solid") check.eq(#S.drawn, 0)
	C.KH2Sora.TownObjDrop(obj)
	check.eq(S.balanced(), true)
end)

check.run("putting up the areas fails after the tram stands: it goes with them, the Sandlot stays", function()
	local W = world()
	local p = W.player({ x = 0, y = 300, z = 0 }) W.use()
	W.set("kh2sora_feature_town", "0") W.tick(5) check.eq(#W.trams(), 0)
	local real = KH2Sora.TownLoad.world
	KH2Sora.TownLoad.world = function() error("made up") end
	W.set("kh2sora_feature_town", "1") local seen = 0
	for _ = 1, 60 do W.tick() seen = math.max(seen, #W.trams()) end
	KH2Sora.TownLoad.world = real
	check.eq(seen, 1, "it stood before") check.eq(said(W, "^TOWN areas: error"), 1) check.eq(#W.trams(), 0) check.eq(KH2Sora.TownMore, nil) check.eq(KH2Sora.TownArea() ~= nil and #W.pieces() > 0, true)
	for _, e in ipairs(W.pieces()) do check.eq(e:GetArea(), 1) end check.eq(p ~= nil, true) check.eq(W.count("SetupPlayerVisibility"), 0)
end)
