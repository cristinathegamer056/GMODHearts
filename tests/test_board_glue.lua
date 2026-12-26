-- The skateboard's server half (sv_board.lua, entities/kh2sora_board.lua) round the real Move hook: the command, the refusals and their lines, the board that stays lying, "Hop On", KH2's parked
-- boards of a made-up area, and that nobody rides into a boss fight or a duel.
local check = require("lib.check")
local X = require("lib.move_world")
local fixture = require("fixtures.combat_ref")
local Board = require("kh2sora.core.board")
local Pack = require("kh2sora.core.loco_pack")
local IN, V = X.IN, X.V
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end
local function new(o)
	o = o or {}
	local c = {} for k, v in pairs(cv) do c[k] = v end
	c.kh2sora_feature_board = o.off and 0 or 1
	local W = X.new({ server = true, cv = c, gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } } })
	local E, K = W.env, W.K
	W.boards, W.cmds, W.said, W.timers = {}, {}, {}, {}
	E.concommand = { Add = function(n, f) W.cmds[n] = f end }
	E.timer = { Create = function(n, _, _, f) W.timers[n] = f end, Simple = function(_, f) f() end }
	K.Say = function(p, l) W.said[#W.said + 1] = { p, l } return true end
	E.AddCSLuaFile = function() end
	E.Entity = function(i) for _, x in ipairs(W.ents) do if x.index == i then return x end end return W.NULL end
	E.ENT = {}
	E.include("entities/kh2sora_board.lua")
	local ENT = E.ENT
	local create = E.ents
	E.ents = setmetatable({ Create = function(class)
		check.eq(class, "kh2sora_board")
		local e = W.add({ pos = { 0, 0, 0 }, classname = class, solid = false, movetype = 0 }, "board")
		return setmetatable(e, { __index = function(_, k)
			local own = { SetSkin = function(s, v) s.skin = v end, GetSkin = function(s) return s.skin or 0 end, SetAngles = function(s, a) s.ang = a end, GetAngles = function(s) return s.ang end,
				Spawn = function(s) s:Initialize() end, Remove = function(s) s.valid = false end, SetNoDraw = function(s, v) s.hidden = v end, GetNoDraw = function(s) return s.hidden == true end,
				SetModel = function() end, SetMoveType = function() end, SetSolid = function(s) s.solid = false end, SetCollisionGroup = function() end, SetCollisionBounds = function() end, DrawShadow = function() end, NextThink = function() end }
			return own[k] or ENT[k] or W.E[k]
		end })
	end }, { __index = create })
	E.include("kh2sora/sv_board.lua")
	local p = W:player({ pos = o.pos or { 0, 0, 0 } })
	function W.lying() local t = {} for _, e in ipairs(W.ents) do if e.valid and e.kind == "board" and not e.hidden then t[#t + 1] = e end end return t end
	function W.go(n, c, who) for _ = 1, n or 6 do local k = {} for a, b in pairs(c or {}) do k[a] = b end W:cmd(who or p, k) W:tick() for _, e in ipairs(W.ents) do if e.valid and e.kind == "board" then e:Think() end end end end
	function W.rides(who) return K.BoardMode(who or p) ~= nil end
	W.go(10)
	return W, p
end
local function say(W) return W.said[#W.said] and W.said[#W.said][2] end

check.run("kh2sora_board: on, off, the other way round; his deck by his clothes or his choice", function()
	local W, p = new() local cmd = W.cmds.kh2sora_board
	cmd(p, "", {}) W.go() check.eq(W.rides(), true) check.eq(W.K.BoardSkin(p), 0) cmd(p, "", {}) W.go() check.eq(W.rides(), false) check.eq(#W.lying(), 0, "put away")
	p.info.kh2sora_costume = "tr" cmd(p, "", { "1" }) W.go() check.eq(W.K.BoardSkin(p), Board.SKIN.tr) p.info.kh2sora_board_deck = "ca" cmd(p, "", { "1" }) W.go() check.eq(W.rides(), true) check.eq(W.K.BoardSkin(p), Board.SKIN.ca)
	p.info.kh2sora_board_deck = "he" cmd(p, "", { "2" }) W.go() check.eq(W.rides(), true) check.eq(W.K.BoardSkin(p), Board.SKIN.he, "another deck under him")
	cmd(p, "", { "0" }) cmd(p, "", { "2" }) W.go() check.eq(W.rides(), false, "put away, and another deck chosen before his next step: away it is") cmd(p, "", { "1" }) W.go() check.eq(W.rides(), true)
	cmd(p, "", { "0" }) cmd(p, "", { "0" }) W.go() check.eq(W.rides(), false) cmd(p, "", { "2" }) W.go() check.eq(W.rides(), false) check.eq(#W.said, 0)
	p.info.kh2sora_board_deck, p.info.kh2sora_character = "auto", "roxas" cmd(p, "", {}) W.go() check.eq(W.K.BoardSkin(p), Board.SKIN.roxas, "Roxas has no costumes")
	cmd(p, "", { "0" }) W.go() W.cv.kh2sora_feature_costumes, p.info.kh2sora_character = 0, "sora" cmd(p, "", { "1" }) W.go() check.eq(W.K.BoardSkin(p), Board.SKIN.sora, "the host has no costumes") cmd(p, "", { "0" }) W.go()
	cmd(W.NULL, "", {}) check.eq(#W.said, 0)
end)

check.run("refused: each with its line, and nothing happens", function()
	local function no(key, f, o)
		local W, p = new(o) f(W, p) W.cmds.kh2sora_board(p, "", { "1" }) check.eq(say(W), Board.WHY[key], key) W.go(2) check.eq(W.rides(), false, key)
	end
	no("off", function() end, { off = true }) no("dead", function(_, p) p.alive = false end) no("seat", function(_, p) p.vehicle = true end) no("fly", function(_, p) p.movetype = 8 end)
	no("water", function(W, p) p.water = 2 W.go(1) end)
	-- Garry's Mod's movement has him (sh_engmove.lua)
	no("water", function(_, p) p:SetEngine(true) p:SetEngineWet(true) end) no("air", function(_, p) p:SetEngine(true) end) no("air", function(_, p) p.movetype = 9 end) no("busy", function(_, p) p.IsDrivingEntity = function() return true end end)
	no("form", function(_, p) p:SetKS_form(1) end) no("form", function(_, p) p:SetKS_drive_to(1) end) no("duel", function(W, p) W.K.DuelOpp = function() return p end end)
	no("fight", function(W) W.K.InBossFight = function() return true end end) no("air", function(W) W.go(20, { keys = IN.JUMP }) end) no("busy", function(_, p) p.nw2.kh2sora_cap = 1 end)
	no("busy", function(W, p) p:SetHitReact(3) p:SetHitKs1(50) p:SetHitDir(V(1, 0, 0)) p:SetHitSeq(1) W.go(4) end)
	local W, p = new() p.class = "player_sandbox" check.eq(W.K.BoardRefuse(p), "sora")
	for key, line in pairs(Board.WHY) do check.eq(line:find("%.$") ~= nil, true, key) end
end)

check.run("Get Off and a hit leave it lying: one for each player, gone after a while, with its owner, with the switch", function()
	local W, p = new() local cmd = W.cmds.kh2sora_board
	p.info.kh2sora_board_deck = "nm"
	cmd(p, "", {}) W.go(60, { fwd = 10000 }) W.go(3, { keys = IN.SPEED }) check.eq(W.rides(), false)
	local l = W.lying() check.eq(#l, 1) check.eq(l[1]:GetSkin(), Board.SKIN.nm) check.near(l[1].pos.x, p.pos.x, 8) check.near(l[1].pos.z, 0, 0.1)
	cmd(p, "", {}) W.go(4) check.eq(#W.lying(), 0, "he has another one") W.go(3, { keys = IN.JUMP }) W.go(20, { keys = IN.JUMP }) check.eq(p.pos.z > 60, true)
	p:SetHitReact(3) p:SetHitKs1(50) p:SetHitDir(V(1, 0, 0)) p:SetHitSeq(1) W.go(4) check.eq(#W.lying(), 1) check.near(W.lying()[1].pos.z, 0, 0.1, "it falls down")
	W.go(3900) check.eq(#W.lying(), 1) W.go(400) check.eq(#W.lying(), 0, "60 s")
	for _, f in ipairs({ function() p.alive = false end, function() p.class = "x" end, function() W.cv.kh2sora_feature_board = 0 end }) do
		W, p = new() W.cmds.kh2sora_board(p, "", {}) W.go() W.go(3, { keys = IN.SPEED }) check.eq(#W.lying(), 1) f() W.go(60) check.eq(#W.lying(), 0)
	end
	W, p = new() W.cmds.kh2sora_board(p, "", {}) W.go() p.water = 2 W.go() check.eq(#W.lying(), 0, "in water it is gone")
end)

check.run("Hop On: anybody's, at its place and way, with its deck; two who press: one gets it; too far: nothing", function()
	local W, p = new() local q = W:player({ pos = { 10, 0, 0 } }) W.go(10, nil, q)
	p.info.kh2sora_board_deck = "he" W.cmds.kh2sora_board(p, "", {}) W.go() W.go(3, { keys = IN.SPEED, yaw = 90 })
	local e = W.lying()[1] e.ang = W.env.Angle(0, 90, 0)
	p.pos = V(400, 0, 0) W.go(5) check.eq(W.K.BoardOffer(p), nil)
	q.pos = V(e.pos.x + 12, e.pos.y, 0) W.go(5, nil, q) check.eq(W.K.BoardOffer(q), "hop") check.eq(select(2, W.K.BoardOffer(q)), e)
	local hop = W.cmds.kh2sora_board_hop
	hop(p, "", { tostring(e:EntIndex()) }) W.go(4) check.eq(W.rides(p), false, "too far")
	hop(q, "", { tostring(e:EntIndex()) }) p.pos = V(20, 0, 0) hop(p, "", { tostring(e:EntIndex()) }) W.go(4, nil, q) W.go(4)
	check.eq(W.rides(q), true) check.eq(W.rides(p), false) check.eq(W.K.BoardSkin(q), Board.SKIN.he) check.near(q:GetYaw(), 90, 0.01) check.near(q.pos.x, e.pos.x, 8) check.eq(#W.lying(), 0)
	hop(p, "", { "9999" }) hop(p, "", {}) hop(p, "", { "x" }) hop(p, "", { tostring(q:EntIndex()) }) W.go() check.eq(W.rides(p), false)
end)

check.run("Hop On, where: KH2's own rule (Board.hop) round the board's middle, whatever way he faces; the nearest of several; not from the air. The server's is the same, and gives him no more than his own way since he pressed", function()
	local W, p = new() local K = W.K
	W.cmds.kh2sora_board(p, "", {}) W.go() W.go(3, { keys = IN.SPEED }) local e = W.lying()[1] e.pos = V(0, 0, 0)
	local function offer(x, y, yaw) p.pos = V(x, y, 0) W.go(12, { yaw = yaw }) local k, b = K.BoardOffer(p) return k == "hop" and b or nil end
	for _, yaw in ipairs({ 0, 90, 180, -90 }) do check.eq(offer(32, 0, yaw), e, yaw) check.eq(offer(0, -32, yaw), e, yaw) check.eq(offer(-33.4, 0, yaw), nil, yaw) end
	W.boxes = { { V(18, -40, 0), V(80, 40, 17.7) } } p.pos = V(36, 0, 17.8) p.OnGround = function() return true end W.go(12)
	check.eq(K.BoardOffer(p), nil, "45 cm higher the circle is smaller") p.OnGround, W.boxes = nil, {}
	local f = W.env.ents.Create("kh2sora_board") f.kh2sora_setup = true f:SetPos(V(40, 0, 0)) f:SetAngles(W.env.Angle(0, 0, 0)) f:SetSkin(0) f:Spawn()
	check.eq(offer(15, 0, 0), e) check.eq(offer(25, 0, 0), f, "the nearer one") f:Remove() K.BoardEnts[f] = nil
	p.pos = V(10, 0, 0) W.go(12) W.go(12, { keys = IN.JUMP }) check.eq(K.BoardOffer(p), nil, "not in the air")
	-- the server: at 200 ms his place there may be as far off as he runs in that time
	local function hops(x, ping) if W.rides() then W.cmds.kh2sora_board(p, "", { "0" }) W.go() end p.Ping = function() return ping end p.pos = V(x, 0, 0) W.go(30) e.taken = nil
		W.cmds.kh2sora_board_hop(p, "", { tostring(e:EntIndex()) }) W.go(4) return W.rides() end
	check.eq(hops(50, 0), false) check.eq(hops(75, 200), false) check.eq(hops(60, 200), true, "200 ms") end)

check.run("a boss fight or a duel that begins takes him off within a step, also in the air; he cannot get on in it", function()
	for _, what in ipairs({ "InBossFight", "DuelOpp" }) do
		for _, up in ipairs({ false, true }) do
			local W, p = new() W.cmds.kh2sora_board(p, "", {}) W.go(40, { fwd = 10000 }) if up then W.go(20, { fwd = 10000, keys = IN.JUMP }) end
			W.K[what] = function() return what == "DuelOpp" and p or true end W.go(4) check.eq(W.rides(), false) check.eq(#W.lying(), 0)
			W.cmds.kh2sora_board(p, "", {}) W.go(60) check.eq(W.rides(), false)
		end
	end
end)

check.run("KH2's parked boards stand while the area does; taken, one comes back after 60 s; a broken table: none", function()
	local W, p = new() local K = W.K
	local t = { boards = { { 100, 0, 0, 45, "sora" }, { 100, 200, 0, 0, "roxas" } }, rails = { { { 0, 500, 20 }, { 900, 500, 20 } } }, rail_at = { { { 450, 500, 0, 0, 550, 100, 100 } } } }
	K.Town = { AREAS = { {}, {} } } K.TownEnts = { [{}] = true }
	local stands = true
	K.TownArea = function(n) if n == 2 and stands then return {}, "tt99", V(1000, 0, 0) end end
	K.TownTable = function() return t end
	local look = W.timers.kh2sora_board
	look() local l = W.lying() check.eq(#l, 2) look() check.eq(#W.lying(), 2, "once")
	table.sort(l, function(a, b) return a.pos.y < b.pos.y end) check.near(l[1].pos.x, 1100, 0) check.eq(l[2]:GetSkin(), Board.SKIN.roxas) check.eq(l[1].ang.y, 45)
	local r = K.BoardRails() check.eq(r[201][2][1], 1900) check.eq(r[201][2][3], 20) check.eq(r[201].at[1][1], 1450) check.eq(r[201].at[1][5], 550)
	p.pos = V(1095, 0, 0) W.go(8) W.cmds.kh2sora_board_hop(p, "", { tostring(l[1]:EntIndex()) }) W.go(4) check.eq(W.rides(), true) look() check.eq(#W.lying(), 1)
	W.go(3, { keys = IN.SPEED }) check.eq(#W.lying(), 2, "his own lies there now")
	W.go(4100) look() check.eq(#W.lying(), 2, "his is gone, KH2's is back")
	p.pos = V(1100, 200, 0) check.eq(K.BoardOffer(p), "hop") p.kh2sora_townplain = true check.eq(K.BoardOffer(p), "hop", "a board is a board") p.kh2sora_townplain = nil
	stands = false K.TownEnts = {} look() check.eq(#W.lying(), 0) check.eq(next(K.BoardRails()), nil)
	K.TownEnts, stands, t = { [{}] = true }, true, { boards = { { 1, 2 } } } look() check.eq(#W.lying(), 0)
end)
check.run("Get Off on what is built from props: it lies at his feet and goes along; on the tram's roof: on the street", function()
	local function off(tram)
		local W, p = new({ pos = { 0, 0, 100 } })
		local b = W:prop({ pos = { 0, 0, 0 }, mins = { -400, -400, 90 }, maxs = { 400, 400, 100 } })
		b.kh2sora_towntram = tram
		W.E.SetParent = function(e, on) e.parent = on end
		W.P.OnGround = function() return true end
		W.go(20) W.cmds.kh2sora_board(p, "", { "1" }) W.go(20) check.eq(W.rides(), true) W.go(3, { keys = IN.SPEED })
		local l = W.lying() check.eq(#l, 1)
		return W, p, l[1], b
	end
	local W, p, e, b = off() check.near(e.pos.z, 100, 0.1) check.eq(e.parent, b) check.eq(W.K.BoardOffer(p), "hop")
	W, p, e, b = off(true) check.near(e.pos.z, 0, 0.1) check.eq(e.parent, nil)
end)

check.run("Get Off inside a prop, or over one he passes through: it lies on the ground below, not in it", function()
	local function off(change)
		local W, p = new({ pos = { 0, 0, 0 } })
		W.cmds.kh2sora_board(p, "", { "1" }) W.go(20) check.eq(W.rides(), true)
		local b = W:prop({ pos = { 0, 0, 0 }, mins = { -40, -40, -6 }, maxs = { 40, 40, 6 } }) change(b)
		W.K.BoardStep(p, { ev = { board_off = "button" } }, p.pos)
		local l = W.lying() check.eq(#l, 1) check.near(l[1].pos.z, 0, 0.1) check.eq(l[1].parent, nil)
	end
	off(function(b) b.maxs.z = 60 end)
	for _, g in ipairs({ "COLLISION_GROUP_DEBRIS", "COLLISION_GROUP_DEBRIS_TRIGGER", "COLLISION_GROUP_WEAPON" }) do off(function(b) b.group = X.new({ server = true, cv = cv, gen = {} }).env[g] end) end
end)

check.run("the host switches the costumes off or on: a rider's deck by his clothes goes with it; his own choice stays, and who does not ride is left alone", function()
	local W, p = new() W.cv.kh2sora_feature_costumes = 1 p.info.kh2sora_costume = "tr"
	local function switch(v) W.cv.kh2sora_feature_costumes = v for _, f in ipairs(W.change.kh2sora_feature_costumes) do f() end W.go() end
	switch(0) check.eq(W.rides(), false) switch(1)
	W.cmds.kh2sora_board(p, "", { "1" }) W.go() check.eq(W.K.BoardSkin(p), Board.SKIN.tr)
	switch(0) check.eq(W.rides(), true) check.eq(W.K.BoardSkin(p), Board.SKIN.sora) switch(1) check.eq(W.K.BoardSkin(p), Board.SKIN.tr)
	p.info.kh2sora_board_deck = "he" W.cmds.kh2sora_board(p, "", { "2" }) W.go() switch(0) check.eq(W.K.BoardSkin(p), Board.SKIN.he)
	p.info.kh2sora_board_deck = "auto" switch(1) check.eq(W.K.BoardSkin(p), Board.SKIN.he, "one that he has hopped on: not by his clothes, it stays")
end)

-- "Hop On" onto a board that lies at `at`, from `from` -> how far beside it he is then, his place, the world
local function hop(at, from, o)
	o = o or {}
	local W, p = new({ pos = from })
	for _, b in ipairs(o.boxes or {}) do W.boxes[#W.boxes + 1] = { V(unpack(b[1])), V(unpack(b[2])) } end
	W.ramps = o.ramps
	if o.prop then W:prop({ pos = { 0, 0, 0 }, mins = o.prop[1], maxs = o.prop[2] }) end
	W.P.OnGround = function() return true end
	p.pos = V(unpack(from)) W.go(20)
	local e = W.env.ents.Create("kh2sora_board") e.kh2sora_setup = true e:SetPos(V(unpack(at))) e:SetAngles(W.env.Angle(0, 90, 0)) e:SetSkin(0) e:Spawn()
	if o.by then o.by(W) end
	local was = p.pos
	check.eq(W.K.BoardOffer(p), "hop", "it is offered: " .. (o.what or ""))
	W.cmds.kh2sora_board_hop(p, "", { tostring(e:EntIndex()) })
	local put = p:GetStepPos() put = V(put.x, put.y, put.z)
	W.go(12) check.eq(W.rides(), true, o.what)
	check.eq(W.env.util.TraceHull({ start = p.pos + V(0, 0, 0.1), endpos = p.pos + V(0, 0, 0.1), mins = V(-16, -16, 0), maxs = V(16, 16, 72), filter = p }).StartSolid == true, false, "in nothing: " .. (o.what or ""))
	return math.sqrt((put.x - at[1]) ^ 2 + (put.y - at[2]) ^ 2), put, W, p, was
end
check.run("Hop On sets him onto the board where it lies: on the flat, on a sloping street up and down, over a kerb, on a step, on a prop, beside a wall as near as he fits", function()
	local far, put = hop({ 60, 0, 0 }, { 30, 0, 0 }, { what = "flat" }) check.near(far, 0, 0.1) check.near(put.z, 0, 0.1)
	local t = math.tan(math.rad(10))
	local street = { { n = V(-math.sin(math.rad(10)), 0, math.cos(math.rad(10))), c = 0, x0 = 0, x1 = 500, y0 = -200, y1 = 200 } }
	far, put = hop({ 130, 0, 130 * t }, { 100, 0, 100 * t + 3 }, { ramps = street, what = "a street of 10 degrees, up" }) check.near(far, 0, 0.5) check.eq(math.abs(put.z - 130 * t) < 4, true, put.z)
	far, put = hop({ 100, 10, 100 * t }, { 122, 0, 122 * t + 3 }, { ramps = street, what = "down" }) check.near(far, 0, 0.5) check.eq(math.abs(put.z - 100 * t) < 4, true, put.z)
	far, put = hop({ 60, 0, 12 }, { 30, 0, 0 }, { boxes = { { { 46, -200, 0 }, { 400, 200, 12 } } }, what = "up a kerb" }) check.near(far, 0, 0.1) check.near(put.z, 12, 0.1)
	far, put = hop({ 28, 0, 0 }, { 54, 0, 12 }, { boxes = { { { 46, -200, 0 }, { 400, 200, 12 } } }, what = "down a kerb: its edge is nearer than he is wide" }) check.near(far, 0, 0.1) check.eq(put.z < 12.1, true)
	far, put = hop({ 28, 0, 0 }, { 44, 0, 25 }, { boxes = { { { 45, -200, 0 }, { 80, 200, 25 } } }, what = "down from a bench beside it" }) check.near(far, 0, 0.1) check.eq(put.z < 0.1, true)
	far, put = hop({ 60, 0, 16 }, { 28, 0, 0 }, { boxes = { { { 45, -20, 0 }, { 75, 20, 16 } } }, what = "a step" }) check.near(far, 0, 0.1) check.near(put.z, 16, 0.1)
	far, put = hop({ 60, 0, 16 }, { 28, 0, 0 }, { prop = { { 45, -20, 0 }, { 75, 20, 16 } }, what = "a prop" }) check.near(far, 0, 0.1) check.near(put.z, 16, 0.1)
	far, put = hop({ 60, 0, 0 }, { 40, 25, 0 }, { boxes = { { { 70, -200, 0 }, { 80, 200, 200 } } }, what = "10 u beside a wall" }) check.near(far, 6, 0.3) check.near(put.x, 54, 0.3)
end)
check.run("Hop On: through no wall, up no ledge he could not step on, into nobody: then he rides from where he stands", function()
	local far, put, _, _, was = hop({ 45, 0, 0 }, { 14, 0, 0 }, { boxes = { { { 32, -200, 0 }, { 34, 200, 200 } } }, what = "a thin wall" }) check.near((put - was):Length(), 0, 0.1)
	far, put, _, _, was = hop({ 50, 0, 24 }, { 21, 0, 0 }, { boxes = { { { 38, -200, 0 }, { 400, 200, 24 } } }, what = "a ledge" }) check.near((put - was):Length(), 0, 0.1)
	far, put, _, _, was = hop({ 60, 0, 12 }, { 28, 0, 0 }, { boxes = { { { 46, -200, 0 }, { 400, 200, 12 } } }, what = "another one stands there", by = function(W) W:player({ pos = { 66, 0, 12 } }) end }) check.near((put - was):Length(), 0, 0.1)
end)

check.run("no Hop On for one who sits or flies beside it", function()
	local W, p = new() W.cmds.kh2sora_board(p, "", {}) W.go() W.go(3, { keys = IN.SPEED }) check.eq(W.K.BoardOffer(p), "hop")
	p.vehicle = true check.eq(W.K.BoardOffer(p), nil) p.vehicle = nil local was = p.movetype p.movetype = W.env.MOVETYPE_NOCLIP check.eq(W.K.BoardOffer(p), nil) p.movetype = was check.eq(W.K.BoardOffer(p), "hop")
end)
