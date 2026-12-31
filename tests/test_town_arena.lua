-- The hidden arena of Twilight Town (sv_townarena.lua, cl_townarena.lua and their lines in the town's other files; rules: test_townarena.lua): a server and three clients under
-- lib/town_stub.lua on made-up rooms. What sv_boss.lua does with it: test_sv_boss_arena.lua.
local check = require("lib.check")
local Stub, Room = require("lib.town_stub"), require("lib.town_room")
local Load, Hidden = require("kh2sora.core.townload"), require("kh2sora.core.townarena")
local V = Stub.V
local GEN, GO = "kh2sora/gen/town_", "kh2sora_town_go"
local TRI = { -32000, -32000, 0, 0, 0, 255, 128, 64, 255, 32000, 0, 0, 4096, 0, 255, 255, 255, 255, 0, 32000, 3200, 0, 2048, 255, 255, 255, 255 }
local AREAS = { { id = "second", name = "Second", at = { 5000, 0, 0 }, days = { "tt03" } } }
local TOP, END = Hidden.TOP, require("kh2sora.core.bossfinish").END

local function picture(key)
	local light = {}
	for i = 1, 16 do light[i] = { 128, 128, 128, 60 } end
	return { v = 1, key = key, light = light, haze = { r = 1, g = 2, b = 3, near = 0, far = 1000, ends = { 204, 255 } }, sky = { { mat = "sky/" .. key, how = "solid", u = 0, v = 0, tris = TRI } },
		layers = { { cell = "q", mat = "town/" .. key, how = "solid", order = 1, tris = TRI } } }
end
local function disk()
	local d = {}
	for _, k in ipairs({ "tt04", "tt05", "tt03" }) do
		d[GEN .. k .. ".lua"] = Room.text(Room.room({ key = k, high = k == "tt05" and 35 or nil }))
		d[GEN .. k .. "_pic.lua"] = Room.text(picture(k))
	end
	return d
end

-- three players on the server, each with his client. o.many ; o.ring = false: no place up there either
local function world(o)
	o = o or {}
	local all = { all = true, cv = { kh2sora_feature_townareas = o.many ~= false and "1" or "0" }, areas = AREAS, most = 50, disk = disk(), map = o.map }
	local function realm(more) local q = {} for k, v in pairs(all) do q[k] = v end for k, v in pairs(more) do q[k] = v end return Stub.new(q) end
	local W = realm({})
	local T = { W = W, clients = {}, fight = {}, called = {}, finish = {} }
	W.KH2Sora.IsSora = function(p) return p.sora ~= false end
	W.KH2Sora.DownT0 = function(p) return p.nw2.kh2sora_down or 0 end
	W.KH2Sora.InBossFight = function(p) return (p.nw2.kh2sora_introt or 0) ~= 0 or W.KH2Sora.DownT0(p) > 0 or W.KH2Sora.BossScene(p) ~= nil end
	W.KH2Sora.BossScene = function(p) local t0 = p.nw2.kh2sora_finish or 0 local g = t0 > 0 and (W.now - t0) * 60 return g and g < END and g or nil end
	W.KH2Sora.RingFind = function(at, _, r) T.asked = (T.asked or 0) + 1 return o.ring ~= false and T.asked > (o.parked or 0) and { x = at.x, y = at.y, z = at.z, r = r } or nil, "blocked" end
	function T.dress(p, id)
		p.steam, p.nw2, p.mode, p.form = id, p.nw2 or {}, 5, 0
		function p:SteamID64() return self.steam end
		function p:GetNW2Float(k, d) return self.nw2[k] or d end
		function p:GetMode() return self.mode end
		function p:SetMode(m) self.mode = m end
		function p:GetKS_form() return self.form end
		function p:SetYaw(y) self.body = y end
		function p:SetMoveType(m) self.mt = m end
		return p
	end
	function T.join(x, y, id)
		W.use()
		local p = T.dress(W.player({ x = x, y = y, z = 0, has = false }), id)
		local C = realm({ server = false, net = W.net })
		local c = { p = p, W = C, S = C.screen, copies = {}, heard = #W.sent, said = 0 }
		C.use()
		if o.fly ~= "always" then C.KH2Sora.CameraAnew = function() c.anew = true end end
		c.me = C.player({ x = x, y = y, z = 0, nw2 = p.nw2 })
		local real, words = c.me.GetNW2Bool, {} -- (the server's word that he is up there comes two pictures after his place)
		function c.me:GetNW2Bool(k, d)
			if k ~= "kh2sora_townup" then return real(self, k, d) end
			if W.now ~= words.at then words.at = W.now words[#words + 1] = self.nw2[k] or false end
			return words[math.max(1, #words - 2)]
		end
		T.clients[#T.clients + 1] = c
		return c
	end
	for i = 1, 3 do T.join(-400 + 100 * i, 300, "7656" .. i) end
	-- the others as each client has them
	for _, c in ipairs(T.clients) do
		c.W.use() c.others = {}
		for _, d in ipairs(T.clients) do if d ~= c then c.others[d] = c.W.player({ x = 0, y = 0, z = 0, nw2 = d.p.nw2 }) end end
	end
	local function frame(c)
		local C, S, p = c.W, c.S, c.p
		C.use()
		for i = c.heard + 1, #W.sent do if W.sent[i].name == GO and (W.sent[i].to == p or W.sent[i].to == nil) then C.receive(GO, nil, unpack(W.sent[i])) end end
		c.heard = #W.sent
		local there = {}
		for _, e in ipairs(W.ents) do if not e.removed and not e.going then
			there[e] = true
			if not c.copies[e] and not (c.late and e.class == "kh2sora_townarena") then
				local n = ents.Create(e.class)
				for k, v in pairs(e.nw) do n.nw[k] = v end
				n.pos = e.pos
				n:Spawn()
				c.copies[e] = n
			end
		end end
		for e, n in pairs(c.copies) do if not there[e] then n:Remove() c.copies[e] = nil end end
		local his = C.cv.kh2sora_town_has
		if his and his ~= "" then p.has = his end
		c.me.alive = p.alive
		local to = c.me.pos + V(0, 0, 64) -- (his eye comes a picture later than he)
		if not o.fly or c.anew then S.eye, c.anew = to, nil else S.eye = S.eye + (to - S.eye) * 0.08 end -- (o.fly: Sora's own camera, which flies after him; CameraAnew puts it behind him)
		c.me.pos = p.pos
		c.me:GetNW2Bool("kh2sora_townup")
		for d, q in pairs(c.others) do q.pos = d.p.pos end
		C.tick()
		for _, e in ipairs(C.ents) do if e.Think then e:Think() end end
		C.run("Think")
		S.clear() S.frame = S.frame + 1
		C.run("SetupWorldFog") C.run("PostDraw2DSkyBox")
		for _, e in ipairs(C.ents) do if e.Draw then e:Draw() end end
		C.run("PostDrawOpaqueRenderables")
		for _, e in ipairs(C.pieces()) do e:DrawTranslucent() end
		C.run("HUDPaint") C.run("PostDrawHUD")
		check.eq(S.balanced(), true)
		c.town, c.floor, c.dark = nil, false, S.dark
		for _, d in ipairs(S.drawn) do
			if d.mat:find("^town/") then c.town = d.mat end
			if d.mat == "kh2sora_townarena_flat" then c.floor = true check.eq(d.z, TOP) end
		end
		if not c.mute then for i = c.said + 1, #C.sent do W.use() W.receive(C.sent[i].name, p, unpack(C.sent[i])) end end
		c.said = #C.sent
	end
	function T.frames(n, each)
		for _ = 1, n or 1 do
			W.use()
			for _, p in ipairs(W.players) do -- (what he stands on)
				if not p.air and p.on == nil and p.alive and not (p.pos.z > TOP + 60) then
					local high = p.pos.z > 3000
					for _, e in ipairs(W.ents) do if not e.removed and (high and e.class == "kh2sora_townarena" or not high and e.class == "kh2sora_town" and e:GetArea() == (p.pos.x > 2500 and 2 or 1)) then p.on = e end end
				end
			end
			W.tick() W.run("Think")
			for _, c in ipairs(T.clients) do if not c.gone then frame(c) end end
			if each then each() end
		end
	end
	T.P = {}
	for i, c in ipairs(T.clients) do T.P[i] = c.p end
	local real = {}
	for _, p in ipairs(T.P) do real[p] = p.SetPos function p:SetPos(v) self.on = nil real[p](self, v) end end
	-- as sv_boss.lua does: when they are there, the fight begins for them
	function T.go(list, r)
		W.use()
		return W.KH2Sora.TownArenaGo(list, r or 500, function(ring, lead)
			T.called[#T.called + 1] = { ring = ring, lead = lead }
			if not ring then return end
			T.ring = ring
			for _, p in ipairs(W.players) do if p.alive and p.sora ~= false and W.KH2Sora.TownArenaUp(p) and not p.foe then p.nw2.kh2sora_introt = W.now T.fight[p] = true end end
		end)
	end
	function T.out(p) p.nw2.kh2sora_introt = 0 T.fight[p] = nil end
	function T.won() for p in pairs(T.fight) do T.out(p) p.nw2.kh2sora_finish = W.now end end
	T.frames(150)
	for i, p in ipairs(T.P) do p.pos, p.on = V(-400 + 100 * i, 300, 0), nil end -- (where they stand now)
	T.frames(60)
	return T
end
local function said(W, line) local n = 0 for _, s in ipairs(W.said) do if s[2] == line then n = n + 1 end end return n end
local function up(p) return p.pos.z > 4000 end
local function floors(W) local n = 0 for _, e in ipairs(W.ents) do if e.class == "kh2sora_townarena" and not e.removed and not e.going then n = n + 1 end end return n end
local function hookd(W) for ev, l in pairs(W.hooks) do if l.kh2sora_townarena then return ev end end return nil end
local function quiet(T, what) -- all as before: nobody held, dark, or up there; no hook, no floor
	for i, c in ipairs(T.clients) do if not c.gone then
		check.eq(c.p.frozen == true, false, what .. ": held " .. i) check.eq(c.dark, 0, what .. ": dark " .. i) check.eq(up(c.p), false, what .. ": up there " .. i) check.eq(c.town ~= nil, true, what .. ": he sees the town " .. i)
		check.eq(floors(c.W), 0, what)
	end end
	check.eq(floors(T.W), 0, what .. ": the floor") check.eq(hookd(T.W), nil, what .. ": hooks")
	check.eq(T.W.hooks.EntityTakeDamage and next(T.W.hooks.EntityTakeDamage), nil, what .. ": can be hurt again")
end
local function at(p, x, y, what) check.eq(p.pos.x == x and p.pos.y == y and p.pos.z < 10 and p.pos.z >= 0, true, (what or "") .. ": at home, not at " .. p.pos.x .. " " .. p.pos.y .. " " .. p.pos.z) end

for name, many in pairs({ ["several areas"] = true, ["the Sandlot alone"] = false }) do
	check.run(name .. ": into the dark, onto the floor, the boss when all have arrived, light; won: home in the end scene's white, each to his own place and view; the third stays all the while", function()
		local T = world({ many = many })
		local W, P, c = T.W, T.P, T.clients
		quiet(T, "before")
		P[1].yaw, P[2].yaw = 33, -120
		local still = P[3].moved or 0
		check.eq(T.go({ P[1], P[2] }), true)
		check.eq(said(W, Hidden.LINES.go), 2) check.eq(floors(W), 1)
		T.frames(20, function() check.eq(up(P[1]) or up(P[2]), false, "not before it is dark") check.eq(P[1].frozen and P[2].frozen, true) check.eq(P[3].frozen == true, false) end)
		check.eq(c[1].dark > 100 and c[1].dark < 255 and c[2].dark > 100, true, "KH2's fade") check.eq(c[3].dark, 0)
		T.frames(20)
		check.eq(#T.called, 1, "the boss is called once") check.eq(T.called[1].lead, P[1]) check.eq(T.called[1].ring.z, TOP)
		check.eq(up(P[1]) and up(P[2]), true) check.eq(P[1].pos.x, -200) check.eq(P[1].yaw, 0, "he looks to the middle") check.eq(P[1].body, 0) check.eq(math.abs(P[2].pos.y - P[1].pos.y) > 40, true)
		check.eq(P[1].mode, 0, "at rest") check.eq(#P[1].resets, #P[3].resets, "no reset: his Drive Form and his gauges stay")
		T.frames(120)
		for i = 1, 2 do
			check.eq(c[i].floor, true, "the plain floor is seen (no arena of the boss's in this test)") check.eq(c[i].town, nil, "nothing of the town") check.eq(c[i].dark, 0) check.eq(P[i].frozen == true, false)
		end
		check.eq(c[3].floor, false, "not from the town") check.eq(c[3].town ~= nil, true)
		if many then -- (who is to be seen: cl_townload.lua)
			check.eq(c[3].others[c[1]]:GetNoDraw(), true, "out of sight") check.eq(c[1].others[c[3]]:GetNoDraw(), true) check.eq(c[1].others[c[2]]:GetNoDraw(), false, "but they see each other")
			W.use() check.eq(W.KH2Sora.TownApart(P[1], P[3]), true) check.eq(W.KH2Sora.TownApart(P[3], P[1]), true) check.eq(W.KH2Sora.TownApart(P[1], P[2]), false)
		end
		T.frames(300) check.eq(up(P[1]), true, "for the whole fight")
		T.won() local t0 = W.now
		local left
		T.frames(700, function()
			if not left and not up(P[1]) then left = (W.now - t0) * 60 end
		end)
		T.frames(60)
		check.eq(left >= END - 1 and left <= END + 6, true, "home at the scene's end: " .. tostring(left))
		at(P[1], -300, 300, "the first") at(P[2], -200, 300, "the second") at(P[3], -100, 300, "the third")
		check.eq(P[1].yaw, 33) check.eq(P[2].yaw, -120) check.eq(P[3].moved or 0, still, "never moved")
		quiet(T, "after")
	end)
end

check.run("beaten: his new life begins at his own place while the other fights on; beaten and lying there he stays; then the other too, and the floor goes", function()
	local T = world()
	local W, P = T.W, T.P
	T.go({ P[1], P[2] }) T.frames(150)
	P[1].nw2.kh2sora_introt, P[1].nw2.kh2sora_down = 0, W.now T.frames(60) check.eq(up(P[1]), true, "KH2's game over is shown up there")
	P[1].nw2.kh2sora_down, P[1].alive = 0, false T.frames(100) check.eq(up(P[1]), true, "dead: not moved")
	W.use() W.spawn(P[1]) T.frames(2) at(P[1], -300, 300) check.eq(up(P[2]), true) check.eq(floors(W), 1)
	T.frames(100) at(P[1], -300, 300)
	T.out(P[2]) P[2].alive = false T.frames(5) W.use() W.spawn(P[2]) T.frames(100) at(P[2], -200, 300)
	quiet(T, "after")
end)

check.run("out without a scene (the boss is removed, the switch, an error, he is no Sora any more): home at once, with the fade; Clean up everything takes no floor from under them", function()
	local T = world()
	local W, P, c = T.W, T.P, T.clients
	T.go({ P[1], P[2] }) T.frames(150)
	T.out(P[1]) P[1].sora = false
	T.frames(20) check.eq(up(P[1]), true) check.eq(c[1].dark > 100, true)
	T.frames(120) at(P[1], -300, 300) check.eq(up(P[2]), true)
	W.use() W.cleanup() check.eq(floors(W), 1, "there again before anything moves") T.out(P[2]) T.frames(150)
	at(P[2], -200, 300) quiet(T, "after")
end)

check.run("his place is taken: the nearest free one of the same area; from another area back into it", function()
	local T = world()
	local W, P = T.W, T.P
	P[1].pos, P[1].on = V(4700, 250, 0), nil T.frames(120)
	T.go({ P[1], P[2] }) T.frames(150)
	W.use() W.thing({ x = 4700, y = 250, z = 0, half = 20, tall = 40 }) W.thing({ x = -200, y = 300, z = 0, half = 20, tall = 40 })
	T.out(P[1]) T.out(P[2]) T.frames(200)
	check.eq(P[1].pos.x > 4300 and P[1].pos.x < 5700 and P[1].pos.x ~= 4700, true, "second area: " .. P[1].pos.x) check.eq(math.abs(P[2].pos.x) < 700 and P[2].pos.x ~= -200, true, "Sandlot: " .. P[2].pos.x)
	quiet(T, "after")
end)

check.run("on the way: one dies, one begins a duel, one leaves: the rest fights. Nobody left: the call ends, everybody is where he was", function()
	local T = world()
	local W, P = T.W, T.P
	T.go({ P[1], P[2], P[3] }) T.frames(10)
	P[2].foe = P[3] P[3].alive = false T.frames(150)
	check.eq(up(P[1]), true) at(P[2], -200, 300, "the duelist") check.eq(#T.called, 1) check.eq(T.called[1].lead, P[1])
	W.use() W.spawn(P[3]) T.frames(3) at(P[3], -100, 300)
	T.out(P[1]) T.frames(150) quiet(T, "after")
	P[2].foe = nil
	T.go({ P[1], P[2] }) T.frames(10) P[1].foe, P[2].foe = P[2], P[1] T.frames(100)
	check.eq(#T.called, 2) check.eq(T.called[2].ring, nil, "sv_boss.lua gives the slot back") at(P[1], -300, 300) quiet(T, "a duel instead")
end)

check.run("no place up there either: they stay, the call ends", function()
	local T = world({ ring = false })
	T.go({ T.P[1], T.P[2] }) T.frames(150)
	check.eq(#T.called, 1) check.eq(T.called[1].ring, nil) at(T.P[1], -300, 300) at(T.P[2], -200, 300) quiet(T, "after")
end)

check.run("there it stays dark until the boss's own arena is on the screen, 3 s at most; with that setting off it gets light at once", function()
	for _, how in ipairs({ "comes", "never", "off" }) do
		local T = world()
		local c = T.clients[1]
		local K = c.W.KH2Sora
		K.ArenaLoads = function() return how ~= "off" and K.ArenaDraw == nil end
		T.go({ T.P[1] }) T.frames(42) check.eq(#T.called, 1) if how ~= "off" then check.eq(c.dark, 255, how) end
		if how == "off" then T.frames(40) check.eq(c.dark, 0) check.eq(c.floor, true)
		else
			T.frames(100) check.eq(c.dark, 255, how) check.eq(K.TownVeil(), 1)
			if how == "comes" then K.ArenaDraw = function() end T.frames(1) check.eq(c.dark, 0) else T.frames(150) check.eq(c.dark, 0, how) end
		end
	end
end)

check.run("the floor is a part of the map for our own traces, on both sides, and is made solid again when a PC has lost it", function()
	local T = world()
	T.go({ T.P[1] }) T.frames(60)
	for _, W in ipairs({ T.W, T.clients[1].W, T.clients[3].W }) do
		local n = 0
		for _, e in ipairs(W.KH2Sora.mapGround) do if e.class == "kh2sora_townarena" then n = n + 1 check.eq(e.kh2sora_townground, nil, "solid for him too who has no town") check.eq(#e.mesh, 64 * 6) end end
		check.eq(n, 1)
	end
	local C = T.clients[1].W C.use()
	local e = C.KH2Sora.TownArenaFloor() e.phys = nil e.IsValidPhys = nil
	C.run("SetupMove") check.eq(e.phys ~= nil, true)
end)

check.run("a slow PC: the others wait for it in the dark, 3 s at most; a bot is not waited for", function()
	local T = world()
	local W, P, c = T.W, T.P, T.clients
	c[2].mute = true P[3].bot = true
	T.go({ P[1], P[2], P[3] })
	T.frames(math.floor((Load.OUT + Load.MOST) * 64) - 5, function() check.eq(#T.called, 0) end) check.eq(c[1].dark, 255) check.eq(P[1].frozen, true)
	T.frames(12) check.eq(#T.called, 1)
	T.frames(60) check.eq(c[1].dark, 0) check.eq(P[1].frozen == true or P[2].frozen == true or P[3].frozen == true, false)
end)

check.run("his PC has the floor before it answers: without it he stays in the dark", function()
	local T = world()
	T.clients[1].late = true
	T.go({ T.P[1] }) T.frames(100) check.eq(#T.called, 0) check.eq(T.clients[1].dark, 255)
	T.clients[1].late = nil T.frames(5) check.eq(#T.called, 1)
end)

check.run("in the air, seated, flying, on the tram: he stands up there, and comes back to where he last stood", function()
	local T = world()
	local W, P = T.W, T.P
	P[1].air, P[1].on, P[1].pos = true, nil, V(-300, 340, 90)
	P[2].car = true P[2].pos = V(-150, 200, 10)
	P[3].mt, P[3].on = MOVETYPE_NOCLIP, nil P[3].pos = V(0, 0, 200) P[3].air = true
	T.go({ P[1], P[2], P[3] }) T.frames(60)
	for i = 1, 3 do check.eq(up(P[i]), true, i) check.eq(P[i].mt, MOVETYPE_WALK, i) check.eq(P[i].car == true, false, i) end
	for i = 1, 3 do P[i].air = nil T.out(P[i]) end
	T.frames(200) at(P[1], -300, 300) at(P[2], -200, 300) at(P[3], -100, 300) quiet(T, "after")
end)

check.run("a friend who has just asked for a form when the boss is called: all wait for him in the dark, and he has it up there", function()
	local T = world() local P, c = T.P, T.clients
	T.go({ P[1], P[2] }) T.frames(10) P[2].kh2sora_drive = { form = 0, pending = true } T.frames(90) check.eq(up(P[2]), false) check.eq(#T.called, 0) check.eq(c[1].dark, 255) check.eq(c[2].dark, 255)
	P[2].kh2sora_drive.pending = nil T.frames(10) check.eq(up(P[1]) and up(P[2]), true) check.eq(#T.called, 1)
end)

check.run("a Drive Form goes with him, there and back", function()
	local T = world()
	T.P[1].form = 4 T.go({ T.P[1] }) T.frames(60) check.eq(T.P[1].kh2sora_held_form, 4) check.eq(T.P[1].mode, 0)
end)

check.run("he leaves the server up there: his place is kept, he is put there when he is back and has his ground; not for ever", function()
	for _, long in ipairs({ false, true }) do
		local T = world()
		local W, P, c = T.W, T.P, T.clients
		T.go({ P[1], P[2] }) T.frames(150)
		W.use() W.run("PlayerDisconnected", P[1]) table.remove(W.players, 1) P[1].removed, c[1].gone = true, true
		T.frames(30) check.eq(up(P[2]), true) T.out(P[2]) T.frames(150) at(P[2], -200, 300) check.eq(floors(W), 0, "the floor is not kept for him")
		if long then W.now = W.now + Hidden.STAY + 1 end
		local d = T.join(0, 0, "76561") W.use() W.spawn(d.p) d.others = {}
		T.frames(150)
		if long then check.eq(d.p.pos.x == -300 and d.p.pos.y == 300, false) else at(d.p, -300, 300, "back again") end
		check.eq(hookd(W), nil)
	end
end)

check.run("nobody stays up there: under the floor back onto it; teleported away he stays where he was put; flown up there and let go he goes home; no noclip flyer is touched", function()
	local T = world()
	local W, P = T.W, T.P
	T.go({ P[1], P[2] }) T.frames(150)
	P[1].pos = V(0, 0, TOP - 90) T.frames(2) check.eq(P[1].pos.z, TOP + 1)
	P[1]:SetPos(V(100, -300, 0)) T.out(P[1]) T.frames(150) at(P[1], 100, -300, "an admin's goto")
	P[3].mt, P[3].air = MOVETYPE_NOCLIP, true P[3]:SetPos(V(500, 500, TOP + 300)) T.frames(100) check.eq(P[3].pos.z, TOP + 300)
	P[3].mt, P[3].air = MOVETYPE_WALK, nil P[3]:SetPos(V(500, 500, TOP)) T.frames(150) check.eq(up(P[3]), false) check.eq(up(P[2]), true)
	T.out(P[2]) T.frames(150) quiet(T, "after")
end)

local function remover(e) function e:Remove() self.removed = true end return e end
check.run("the air up there is everybody's: a pilot, a builder on his own platform, a duel are left alone; one who really stands on the floor, or fell off it, goes home", function()
	local T = world()
	local W, P, c = T.W, T.P, T.clients
	P[3].car, P[3].air = true, true P[3]:SetPos(V(1500, 900, TOP + 800)) c[3].S.ahead = V(0, 0, -1) T.frames(50) local seen = c[3].town check.eq(seen ~= nil, true) P[3].car = false
	T.go({ P[1] }) T.frames(150)
	W.use() local plane = remover(W.thing({ x = 1500, y = 900, z = TOP + 800 }))
	P[3].car, P[3].air = true, true P[3].GetVehicle = function(self) return self.car and plane or nil end P[3]:SetPos(V(1500, 900, TOP + 800)) T.frames(100)
	check.eq(P[3].car, true) check.eq(P[3].pos.z, TOP + 800) check.eq(c[3].dark, 0) check.eq(c[3].town, seen, "the pilot's picture does not change") check.eq(c[3].floor, false)
	check.eq(c[3].others[c[1]]:GetNoDraw(), true) check.eq(c[1].others[c[3]]:GetNoDraw(), true, "nor does the fight see him")
	T.out(P[1]) T.frames(150) check.eq(plane.removed, nil) check.eq(P[3].pos.z, TOP + 800) check.eq(floors(W), 0)
	P[3].car = false
	T.go({ P[1] }) T.frames(150)
	W.use() local house = remover(W.thing({ x = 1500, y = 900, z = 5500, frozen = true })) P[3].air = nil P[3]:SetPos(V(1500, 900, 5520)) P[3].on = house T.frames(150)
	check.eq(P[3].pos.z, 5520) check.eq(house.removed, nil)
	P[2].foe, P[3].foe = P[3], P[2] P[3]:SetPos(V(1500, 900, TOP)) P[2]:SetPos(V(1400, 900, TOP)) T.frames(100) check.eq(up(P[2]) and up(P[3]), true, "a duel on the floor")
	T.out(P[1]) T.frames(150) check.eq(up(P[1]), false) check.eq(floors(W), 1, "not taken from under them")
	check.eq(T.go({ P[1] }), true, "it does not bar the next fight") T.frames(150) check.eq(up(P[1]), true) T.out(P[1])
	P[2].foe, P[3].foe = nil, nil P[3].air = true P[3]:SetPos(V(3500, 900, TOP - 80)) T.frames(150) P[3].air = nil T.frames(100)
	check.eq(up(P[2]) or up(P[3]), false, "the duel is over: one stood there, one fell") quiet(T, "after")
end)

check.run("what goes with the floor: what lies on it and what the fighters made; never frozen things, what is tied to them, a vehicle with somebody in it, other people's in the air", function()
	local T = world()
	local W, P = T.W, T.P
	T.go({ P[1] }) T.frames(150) W.use()
	local function thing(t, by) local e = remover(W.thing(t)) function e:GetCreator() return by end return e end
	local lies, high, his, ice, tied, air = thing({ x = 0, y = 500, z = TOP }), thing({ x = 0, y = 900, z = TOP + 300 }, P[1]), thing({ x = 300, y = 900, z = TOP + 300 }, P[2]), thing({ x = 600, y = 0, z = TOP, frozen = true }, P[1]),
		thing({ x = 700, y = 0, z = TOP }, P[1]), thing({ x = 900, y = 900, z = TOP + 900, npc = true }, P[2])
	W.tie(ice, tied)
	T.out(P[1]) T.frames(150)
	check.eq(lies.removed, true) check.eq(high.removed, true) check.eq(his.removed, nil) check.eq(ice.removed, nil) check.eq(tied.removed, nil) check.eq(air.removed, nil)
	quiet(T, "after")
	T.go({ P[1] }) T.frames(150) W.use() local car = thing({ x = 100, y = 100, z = TOP }) P[2].car, P[2].air = true, true P[2].GetVehicle = function(self) return self.car and car or nil end P[2]:SetPos(V(100, 100, TOP))
	T.out(P[1]) T.frames(150) check.eq(car.removed, nil) check.eq(floors(W), 1, "he sits in it, it has landed") P[2]:SetPos(V(0, 0, 0)) P[2].car, P[2].air = false, nil T.frames(5) check.eq(car.removed, true) check.eq(floors(W), 0)
end)

check.run("a second call while the floor still stands: what lies on it from the fight before goes with it in the end, and what the fighters of then made; what was there before the first stays", function()
	local T = world()
	local W, P = T.W, T.P
	W.use() local old = remover(W.thing({ x = 0, y = 900, z = TOP + 2 }))
	T.go({ P[1] }) T.frames(150) W.use()
	local crate, high = remover(W.thing({ x = 0, y = 500, z = TOP })), remover(W.thing({ x = 300, y = 900, z = TOP + 300 })) function high:GetCreator() return P[1] end
	T.out(P[1]) T.frames(42) check.eq(up(P[1]), false) check.eq(floors(W), 1, "his screen is not light yet")
	check.eq(T.go({ P[2] }), true) T.frames(150) check.eq(crate.removed, nil) T.out(P[2]) T.frames(150)
	check.eq(crate.removed, true) check.eq(high.removed, true) check.eq(old.removed, nil) quiet(T, "after")
end)

check.run("called from a platform of his own high over the town: back onto it; it is gone meanwhile: the town", function()
	for _, gone in ipairs({ false, true }) do
		local T = world()
		local W, P = T.W, T.P
		W.use() local house = W.thing({ x = 1500, y = 900, z = 5500, frozen = true }) P[1]:SetPos(V(1500, 900, 5520)) P[1].on = house T.frames(5)
		T.go({ P[1] }) T.frames(150) check.eq(P[1].pos.z, TOP + 1) if gone then house.removed = true end T.out(P[1]) T.frames(40) P[1].on = not gone and house or nil T.frames(100)
		check.eq(P[1].pos.z > 5500, not gone) check.eq(floors(W), 0)
	end
end)

check.run("back within the ten minutes, but he has begun something new (a boss fight, a duel, a door): his old place is forgotten; who left before he was moved is not remembered", function()
	for _, what in ipairs({ "fight", "duel", "early" }) do
		local T = world()
		local W, P, c = T.W, T.P, T.clients
		T.go({ P[1], P[2] }) T.frames(what == "early" and 10 or 150)
		W.use() W.run("PlayerDisconnected", P[1]) table.remove(W.players, 1) P[1].removed, c[1].gone = true, true T.frames(30)
		local d = T.join(0, 0, "76561") d.others = {} W.use() W.spawn(d.p)
		if what == "fight" then d.p.nw2.kh2sora_introt = W.now elseif what == "duel" then d.p.foe = P[3] end
		T.frames(100) check.eq(d.p.pos.x == -300 and d.p.pos.y == 300, false, what)
		d.p.nw2.kh2sora_introt, d.p.foe = 0, nil W.use() d.p:SetPos(V(100, -300, 0)) T.frames(100) at(d.p, 100, -300, what .. ", over again: he stays")
	end
end)

check.run("friends who fly or drive are busy: a call by somebody else does not take them, their own does", function()
	local T = world()
	local W, P = T.W, T.P
	W.use() local N = W.KH2Sora.TownArenaNear
	P[2].mt, P[3].car = MOVETYPE_NOCLIP, true
	check.eq(N(P[1], P[2], 500), false) check.eq(N(P[1], P[3], 500), false) check.eq(N(P[2], P[2], 500), true) check.eq(N(P[3], P[3], 500), true) check.eq(N(P[3], P[1], 500), true)
	P[2].mt, P[3].car = MOVETYPE_WALK, false check.eq(N(P[1], P[2], 500), true)
end)

check.run("again at once, as often as they like; things parked at the spot: another one up there, their seats and the fight go with it", function()
	local T = world({ parked = 3 })
	local P = T.P
	for i = 1, 4 do check.eq(T.go({ P[1], P[2] }), true, i) T.frames(60) check.eq(up(P[1]) and up(P[2]), true, i) T.out(P[1]) T.out(P[2]) T.frames(i == 2 and 42 or 60) end
	T.frames(100) quiet(T, "after")
	check.eq(#T.called, 4) check.eq(T.asked, 4 + 3) check.eq(math.abs(T.called[1].ring.x) + math.abs(T.called[1].ring.y) > 1000, true) check.eq(T.called[2].ring.x, 0)
	T.go({ P[1] }) T.frames(60) check.eq(up(P[1]), true)
end)

check.run("Sora's camera flies after him: it is put behind him at once; one that cannot be (another addon's) flies in the dark. No other area is shown on its way, no name is said, won, beaten or out", function()
	for _, fly in ipairs({ "sora", "always" }) do
		for _, how in ipairs({ "won", "out", "beaten" }) do
			local T = world({ fly = fly })
			local W, P, c = T.W, T.P, T.clients[1]
			local what = fly .. " " .. how
			c.W.cv.kh2sora_town_names = "1"
			P[1].pos, P[1].on = V(4700, 250, 0), nil T.frames(1400)
			local function names() local n = 0 for _, l in ipairs(c.W.logs) do if l:find("^TOWN name") then n = n + 1 end end return n end
			local n, far, seen = names(), 0, 0
			local function look()
				c.W.use()
				check.eq(c.W.KH2Sora.TownNow(), 2, what)
				local d = (c.S.eye - c.me.pos - V(0, 0, 64)):Distance(V()) if d > 1000 and c.dark < 255 then seen = seen + 1 end if d > 1000 then far = far + 1 end
			end
			T.go({ P[1], P[2] }) T.frames(150, look) check.eq(up(P[1]), true, what) T.frames(1100, look)
			if how == "won" then T.won() T.frames(800, look) elseif how == "out" then T.out(P[1]) T.frames(300, look)
			else T.out(P[1]) P[1].alive = false T.frames(200, look) W.use() W.spawn(P[1]) check.eq(P[1].pos.x, 4700, "at once, not a moment in the Sandlot") c.anew = true T.frames(1, look) T.frames(300, look) end
			check.eq(up(P[1]), false, what) check.eq(names(), n, what .. ": no name") check.eq(seen <= 1 or how == "beaten" and fly == "always", true, what .. ": pictures with the eye far from him: " .. seen)
			if fly == "sora" then check.eq(far <= 4, true, what .. ": there at once: " .. far) end
			check.eq(c.dark, 0, what)
		end
	end
end)

check.run("beaten up there: the arena's floor and picture stay for him, in any length, while his friend fights on and after the fight is over for all, until his new life; then the floor goes", function()
	for _, many in ipairs({ true, false }) do
		local T = world({ many = many })
		local W, P, c = T.W, T.P, T.clients
		T.go({ P[1], P[2] }) T.frames(150)
		local function look() check.eq(c[1].town, nil, "no town under him") check.eq(c[1].floor, true) check.eq(c[1].dark, 0) end
		T.out(P[1]) P[1].alive = false T.frames(400, look)
		T.out(P[2]) T.frames(150, look) check.eq(up(P[2]), false) T.frames(3000, look) check.eq(floors(W), 1)
		check.eq(T.go({ P[2] }), true, "he bars nobody's next fight") T.frames(150, look) check.eq(up(P[2]), true) T.out(P[2]) T.frames(200, look)
		W.use() W.spawn(P[1]) at(P[1], -300, 300, "at once") T.frames(100) at(P[1], -300, 300) quiet(T, "after")
	end
end)

check.run("beaten up there and the town is switched off, so that nothing stands there any more: his screen stays dark until his new life. A bot keeps no floor", function()
	local T = world()
	local W, P, c = T.W, T.P, T.clients
	T.go({ P[1] }) T.frames(150) T.out(P[1]) P[1].alive = false T.frames(60)
	W.use() for _, e in ipairs(W.ents) do if e.class == "kh2sora_townarena" then e:Remove() end end W.hooks.Tick.kh2sora_townarena = nil
	T.frames(3) T.frames(500, function() check.eq(c[1].dark, 255) end)
	T = world() W, P = T.W, T.P P[1].bot = true T.go({ P[1] }) T.frames(150) T.out(P[1]) P[1].alive = false T.frames(60) check.eq(floors(W), 0)
end)

check.run("the name of a place: not on the way up, not up there, not at home again; the picture never shows another area on the way", function()
	for _, where in ipairs({ V(4700, 250, 0), V(-300, 300, 0) }) do
		local T = world()
		local P, c = T.P, T.clients
		c[1].W.cv.kh2sora_town_names = "1"
		local function names() local n = 0 for _, l in ipairs(c[1].W.logs) do if l:find("^TOWN name") then n = n + 1 end end return n end
		P[1].pos, P[1].on = where.x > 2500 and V(-300, 300, 0) or V(4700, 250, 0), nil T.frames(1100)
		P[1].pos, P[1].on = where, nil T.frames(1400) -- (past the 15 s in which a name is not said again)
		local n, shown = names(), c[1].W.KH2Sora.TownNow()
		check.eq(n >= 1, true, "it is said when he comes there") check.eq(shown, where.x > 2500 and 2 or 1)
		T.go({ P[1] }) T.frames(150, function() c[1].W.use() check.eq(c[1].W.KH2Sora.TownNow(), shown) end) check.eq(up(P[1]), true)
		T.frames(1100) T.out(P[1]) T.frames(300, function() c[1].W.use() check.eq(c[1].W.KH2Sora.TownNow(), shown) end)
		check.eq(up(P[1]), false) check.eq(names(), n)
	end
end)

check.run("one fight at a time up there; what was made there goes with the floor, what was there before stays", function()
	local T = world()
	local W, P = T.W, T.P
	W.use() local old = W.thing({ x = 900, y = 0, z = TOP + 500, frozen = true })
	T.go({ P[1] }) T.frames(150)
	local ok, line = T.go({ P[2] }) check.eq(ok, false) check.eq(line, Hidden.LINES.busy) check.eq(P[2].frozen == true, false)
	W.use() local crate = W.thing({ x = 100, y = 0, z = TOP }) function crate:Remove() self.removed = true end function old:Remove() self.removed = true end
	local below = W.thing({ x = 100, y = 0, z = 0 }) function below:Remove() self.removed = true end
	T.out(P[1]) T.frames(150)
	check.eq(crate.removed, true) check.eq(old.removed, nil) check.eq(below.removed, nil) quiet(T, "after")
end)

check.run("the other areas or the whole town are switched off meanwhile: everybody comes down, onto ground", function()
	local T = world()
	local W, P = T.W, T.P
	T.go({ P[1], P[2] }) T.frames(150)
	W.use() W.set("kh2sora_feature_town", "0") T.frames(10) check.eq(up(P[1]), true)
	T.out(P[1]) T.out(P[2]) T.frames(300)
	check.eq(up(P[1]) or up(P[2]), false) check.eq(P[1].pos.z <= 0 and math.abs(P[1].pos.x) < 4096, true) check.eq(floors(W), 0) check.eq(hookd(W), nil) check.eq(P[1].frozen == true, false)
end)

-- out of the fight by his own word (sv_bossleave.lua; the fight's side: tests/test_boss_leave.lua)
local function leaving(T, p, done)
	local W = T.W
	W.use()
	return W.KH2Sora.TownArenaLeave(p, function(q) return T.fight[q] == true end, function(q) T.out(q) end, function() done[#done + 1] = p end)
end
check.run("he leaves the fight up there: one fade, dark over the boss's own arena too, home with his own view; his friend fights on up there; then he too, and all is as before", function()
	local T = world()
	local W, P, c, done = T.W, T.P, T.clients, {}
	P[1].yaw = 33
	T.go({ P[1], P[2] }) T.frames(150)
	check.eq(leaving(T, P[3], done), false, "one who was never up there")
	local K = c[1].W.KH2Sora c[1].W.use() K.ArenaDraw = function() end -- (the boss's own arena is on his screen while he fights)
	check.eq(leaving(T, P[1], done), true)
	local most, falls, was = 0, 0, 0
	T.frames(200, function()
		if up(P[1]) then check.eq(T.fight[P[1]], true, "in the fight until it is dark") else K.ArenaDraw = nil end
		most = math.max(most, c[1].dark) if c[1].dark < was and was == 255 then falls = falls + 1 end was = c[1].dark
		check.eq(c[2].dark, 0)
	end)
	check.eq(most, 255) check.eq(falls, 1, "light once") check.eq(c[1].dark, 0) at(P[1], -300, 300, "he") check.eq(P[1].yaw, 33) check.eq(P[1].frozen == true, false) check.eq(#done, 1)
	check.eq(up(P[2]), true) check.eq(floors(W), 1) check.eq(#P[1].resets, #P[3].resets, "his form and gauges stay")
	leaving(T, P[2], done) T.frames(200) at(P[2], -200, 300) check.eq(#done, 2) quiet(T, "after")
end)
check.run("won up there, without the boss's own arena on the screen (kh2sora_boss_arena 0): the way home gets dark under the end scene's white, never over it", function()
	local T = world()
	local C, S, P = T.clients[1].W, T.clients[1].S, T.P
	local bossfinish = require("kh2sora.core.bossfinish")
	T.go({ P[1] }) T.frames(150) T.won() local t0, both = T.W.now, 0
	C.use() C.KH2Sora.WhiteAdd("bossfinish", function() local g = (T.W.now - t0) * 60 return g >= 0 and g < END and bossfinish.screen(g).white or nil end)
	T.frames(700, function()
		local g = (T.W.now - t0) * 60
		if g >= END - 28 and g < END - 1 then both = both + 1 check.eq(S.white, 255, "the full white stays: GFR " .. g) end
	end)
	check.eq(both > 20, true) T.frames(60) at(P[1], -300, 300, "home") check.eq(S.dark, 0)
end)
check.run("D-BOSS-604: the boss's farewell comes before the way home", function()
	local T = world()
	local K, P = T.W.KH2Sora, T.P
	local real, due, runs = K.BossScene, true, false
	K.BossScene = function(p) if runs then return END, true end return real(p) end
	K.BossFarewellDue = function() return due end
	local function up() return P[1]:GetPos().z > 1000 end
	T.go({ P[1] }) T.frames(150) check.eq(up(), true) T.won()
	T.frames(500) runs, due = true, false check.eq(up(), true, "it is still to come") T.frames(400) check.eq(up(), true, "it runs")
	runs = false T.frames(200) check.eq(up(), false, "then home") at(P[1], -300, 300, "home")
end)

check.run("called again while his screen is still getting light at home: the old fade tells its end once, the new way up keeps his place, and he comes home from it", function()
	local T = world()
	local W, P, done = T.W, T.P, {}
	for _, by in ipairs({ "left", "home" }) do -- (by his own word, or the boss was taken away)
		done = {} T.go({ P[1] }) T.frames(150) if by == "left" then leaving(T, P[1], done) else T.out(P[1]) end
		local k = 0 repeat T.frames(1) k = k + 1 until not up(P[1]) or k > 200
		W.use() check.eq(W.KH2Sora.TownPassing(P[1]), true, "not light yet") check.eq(#done, 0)
		check.eq(T.go({ P[1] }), true) check.eq(#done, by == "left" and 1 or 0, "told at once")
		T.frames(150) check.eq(up(P[1]) and T.fight[P[1]], true, by) check.eq(P[1].frozen == true, false)
		leaving(T, P[1], done) T.frames(200) at(P[1], -300, 300, by) check.eq(#done, by == "left" and 2 or 1) quiet(T, by)
	end
end)
check.run("the fight ends another way while it gets dark for him: taken away: home in the same dark; won: the end scene first; beaten: he stays there; gone from the server: nothing is left", function()
	for _, how in ipairs({ "off", "won", "beaten", "gone" }) do
		local T = world()
		local P, done = T.P, {}
		T.go({ P[1] }) T.frames(150) leaving(T, P[1], done) T.frames(10)
		if how == "off" then T.out(P[1]) T.frames(40) check.eq(up(P[1]), false)
		elseif how == "won" then T.won() T.frames(100) check.eq(up(P[1]), true) T.frames(700)
		elseif how == "beaten" then T.out(P[1]) P[1].nw2.kh2sora_down = T.W.now T.frames(100) check.eq(up(P[1]), true) P[1].nw2.kh2sora_down, P[1].alive = 0, false T.frames(5) T.W.use() T.W.spawn(P[1])
		else
			T.W.use() T.W.run("PlayerDisconnected", P[1]) table.remove(T.W.players, 1) P[1].removed, T.clients[1].gone = true, true
		end
		T.frames(200) if how ~= "gone" then at(P[1], -300, 300, how) check.eq(#done, 1, how) quiet(T, how) else check.eq(floors(T.W), 0) check.eq(T.W.hooks.EntityTakeDamage and next(T.W.hooks.EntityTakeDamage), nil, "(his place is kept for a while: the hooks stay)") end
	end
end)
check.run("the same dark on a map without the town, over the boss's own arena and over his start scene; the picture comes back when that arena is gone, three seconds at most", function()
	for _, stuck in ipairs({ false, true }) do
		local W = Stub.new({ all = true, map = "gm_construct", disk = {}, areas = AREAS })
		local C = Stub.new({ all = true, server = false, map = "gm_construct", disk = {}, areas = AREAS, net = W.net })
		W.use()
		local p = W.player({ x = 0, y = 0, z = 0, has = false }) function p:SteamID64() return "1" end
		C.use() local me, S = C.player({ x = 0, y = 0, z = 0, nw2 = {} }), C.screen
		C.KH2Sora.ArenaDraw = function() end
		local put, over, heard, said, darks = 0, nil, #W.sent, 0, {}
		W.use() W.KH2Sora.TownFade(p, { to = Load.HERE, any = true, stop = function() return false end, put = function() put = put + 1 if not stuck then C.KH2Sora.ArenaDraw = nil end end, over = function(_, why) over = why end })
		local light
		for i = 1, 400 do
			W.use() W.KH2Sora.TownFadeStep(p) W.tick()
			C.use() for k = heard + 1, #W.sent do if W.sent[k].name == GO then C.receive(GO, nil, unpack(W.sent[k])) end end heard = #W.sent
			C.tick() C.run("Think") S.clear() S.frame = S.frame + 1 C.run("HUDPaint") check.eq(S.dark, 0, "not among the HUD's own pictures: over all of them") C.run("PostDrawHUD") -- (which comes under the start scene too)
			darks[i] = S.dark
			for k = said + 1, #C.sent do W.use() W.receive(C.sent[k].name, p, unpack(C.sent[k])) end said = #C.sent
			if put > 0 and not light and S.dark < 255 then light = i end
		end
		check.eq(put, 1) check.eq(over, "done") check.eq(math.max(unpack(darks)), 255) check.eq(darks[400], 0) check.eq(p.frozen == true, false) check.eq(me ~= nil, true)
		check.eq(light > 30 and light < (stuck and 230 or 45), true, "light after " .. tostring(light))
		if stuck then check.eq(light > 180, true) end
		check.eq(C.hooks.Think and C.hooks.Think.kh2sora_townload, nil, "asleep again")
	end
end)

check.run("on another map and while nobody is up there: no hook, no entity, no offer", function()
	local W = Stub.new({ all = true, map = "gm_construct", disk = disk(), areas = AREAS })
	check.eq(W.KH2Sora.TownArenaCan(), false) check.eq(W.count(), 0) check.eq(#W.ents, 0) check.eq(W.KH2Sora.TownArenaIn(V(0, 0, TOP)), false)
	W.set("kh2sora_debug_tools", "1") W.command("kh2sora_dbg_town", nil, "1") W.tick(3) check.eq(W.KH2Sora.TownArenaCan(), false, "nor for the test command's town on it")
end)

check.run("who is near enough to be taken: as far as the ring reaches, in the same area, not one who is on his way through a door", function()
	local T = world()
	local W, P = T.W, T.P
	W.use() local N = W.KH2Sora.TownArenaNear
	check.eq(N(P[1], P[1], 500), true) check.eq(N(P[1], P[3], 500), true) check.eq(N(P[1], P[3], 150), false)
	P[3].pos = V(-100, 300, 250) check.eq(N(P[1], P[3], 500), false)
	P[3].pos = V(4400, 0, 0) check.eq(N(P[1], P[3], 6000), false, "another area")
end)
