-- One whole ride on the skateboard through all its layers, the real files of both sides: the server's command (sv_board.lua), the Move hook (sh_move.lua, sh_board.lua, core/board.lua) on the server
-- and, foreseen and run again, on his own PC, his picture (sh_anim.lua), the board, its sounds and prompts (cl_board.lua, a table as builder/gmod/board.py writes it), the command menu's three
-- commands (core/cmenu.lua). On, push, turn, jump, tricks, land, Heelflip, Grind on a rail of the town, Handstand, Pop-Jump, off, Hop On; without ping and with 100 and 200 ms.
-- The parts by themselves: test_board_rules, test_board_move, test_board_glue, test_cl_board
local check = require("lib.check")
local X = require("lib.move_world")
local fixture = require("fixtures.combat_ref")
local Board = require("kh2sora.core.board")
local CMenu = require("kh2sora.core.cmenu")
local IN, V = X.IN, X.V
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end
local AREA = { boards = { { 300, -300, 0, 90, "tr" } }, rails = { { { 2500, 40, 20 }, { 4000, 40, 20 } }, { { 2500, 90, 20 }, { 4000, 90, 20 } } },
	rail_at = { { { 3250, 40, 20, 0, 800, 110, 100 } }, { { 3250, 90, 20, 90, 60, 800, 100 } } } } -- (the second one's box is turned; it begins 10 u beside the first rail)
local GEN = { v = 1, decks = { sora = true, tr = true }, sounds = { roll = "roll", [17] = "push", [18] = "jump", [19] = "land", [21] = "grab", [22] = "flip", [23] = "spin", [24] = "walk" },
	at = { board_flip = { { 1, 22 } }, board_grab = { { 1, 21 } }, board_jump = { { 1, 18 } }, board_land = { { 4, 19 } }, board_push = { { 0, 17 } }, board_spin = { { 1, 23 } }, board_walk = { { 1, 24 } } },
	loop = { board_flip = 36, board_grind = 0, board_land = 8, board_leana = 0, board_leanb = 0, board_roll = 0, board_stand = 0 }, steps = { board_push = { 1, 40 } } }

local function world(server)
	local c = {} for k, v in pairs(cv) do c[k] = v end
	c.kh2sora_feature_board, c.kh2sora_feature_sound, c.kh2sora_feature_anim, c.kh2sora_snd_gain, c.kh2sora_board_tilt, c.kh2sora_board_deck = 1, 1, 1, 1, 1, "auto"
	local W = X.new({ server = server, cv = c, dt = X.f32(1 / 66), gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } } })
	local K = W.K
	K.Town, K.TownEnts = { AREAS = { {}, {} } }, { [{}] = true }
	K.TownArea = function(n) if n == 2 then return {}, "tt99", V(0, 0, 0) end end
	K.TownTable = function() return AREA end
	return W, K, W.env
end
local function serverSide()
	local W, K, E = world(true)
	W.cmds, W.said, W.timers = {}, {}, {}
	E.concommand = { Add = function(n, f) W.cmds[n] = f end }
	E.timer = { Create = function(n, _, _, f) W.timers[n] = f end, Simple = function(_, f) f() end }
	K.Say = function(_, l) W.said[#W.said + 1] = l return true end
	E.Entity = function(i) for _, x in ipairs(W.ents) do if x.index == i then return x end end return W.NULL end
	local find = E.ents
	E.ents = setmetatable({ Create = function(class)
		local e = W.add({ pos = { 0, 0, 0 }, classname = class, solid = false, movetype = 0 }, "board")
		local own = { SetSkin = function(s, v) s.skin = v end, GetSkin = function(s) return s.skin or 0 end, SetAngles = function(s, a) s.ang = a end, GetAngles = function(s) return s.ang end,
			Spawn = function(s) K.BoardEnts[s] = true end, Remove = function(s) s.valid = false end, SetNoDraw = function(s, v) s.hidden = v end, GetNoDraw = function(s) return s.hidden == true end }
		return setmetatable(e, { __index = function(_, k) return own[k] or W.E[k] end })
	end }, { __index = find })
	E.include("kh2sora/sv_board.lua")
	return W, K, E
end
local function clientSide(S)
	local W, K, E = world(false)
	W.heard, W.drawn, W.loops, W.steps = {}, {}, {}, 0
	for i, n in ipairs({ "RENDERGROUP_OPAQUE", "CHAN_AUTO", "OBS_MODE_NONE" }) do E[n] = i end
	E.EyePos = function() return V(0, 0, 64) end
	E.MainEyePos = function() return W.players[1].pos + V(0, 0, 64) end
	E.FrameTime = function() return W.dt end
	E.ClientsideModel = function(path)
		local c = { valid = true, path = path }
		function c:SetNoDraw() end function c:SetPos(p) self.pos = p end function c:SetAngles(a) self.ang = a end function c:SetSkin(n) self.skin = n end function c:SetPlaybackRate() end function c:InvalidateBoneCache() end
		function c:LookupSequence(n) self.names = self.names or {} self.names[#self.names + 1] = n return #self.names end function c:ResetSequence(n) self.seq = self.names[n] end function c:SetCycle(n) self.cycle = n end
		function c:Remove() self.valid = false end
		function c:DrawModel() W.drawn[#W.drawn + 1] = { pos = self.pos, yaw = self.ang.y, seq = self.seq, cycle = self.cycle, skin = self.skin } end
		return c
	end
	E.CreateSound = function() local s = {} function s:SetSoundLevel() end function s:PlayEx() self.on = true end function s:ChangeVolume() end function s:FadeOut() self.on = false end function s:Stop() self.on = false end W.loops[#W.loops + 1] = s return s end
	K.GenLoad = { read = function(_, rel) if rel == "kh2sora/gen/board.lua" then return GEN, "mine" end return nil, "missing" end, when = function(_, rel, _, fn) fn(nil, "missing") end }
	K.HasFile = function() return true end
	K.Sound = { play_step = function() W.steps = W.steps + 1 end }
	K.ReactionSlot = { entries = {}, set = function(id, e) K.ReactionSlot.entries[id] = e return e end, clear = function(id) K.ReactionSlot.entries[id] = nil end }
	K.CharacterOf = function() return "sora" end
	E.include("kh2sora/sh_anim.lua")
	E.include("kh2sora/cl_board.lua")
	K.BoardEnts = S.K.BoardEnts -- (the entities themselves are the engine's business)
	return W, K, E
end
local function person(W)
	local p = W:player({ pos = { 0, 0, 0 } })
	p.GetModel = function() return "models/kh2sora/sora_body.mdl" end
	p.LookupSequence = function() return 3 end
	p.GetRenderBounds, p.SetRenderBounds, p.GetModelRenderBounds = function() return V(-16, -16, 0), V(16, 16, 72) end, function() end, function() return V(-16, -16, 0), V(16, 16, 72) end
	p.SetupBones, p.SetRenderOrigin = function() end, function() end
	p.ShouldDrawLocalPlayer = function() return true end
	p.EmitSound = function(_, f) W.heard[#W.heard + 1] = f end
	return p
end

-- lag = ticks each way. Returns run(n, keys): each tick a command foreseen by his PC, run by the server lag ticks later, whose word is back lag ticks after that and is checked and built on
local function pair(lag)
	local S = serverSide()
	local C, CK = clientSide(S)
	local s, c = person(S), person(C)
	local R = { S = S, C = C, s = s, c = c, seen = {}, menu = {}, modes = {}, g = 0, wrong = 0 }
	local cmds, foreseen, snaps, stood = {}, {}, {}, {}
	local menu = CMenu.new()
	local function copy(k) return { keys = k.keys, fwd = k.fwd, side = k.side, yaw = k.yaw } end
	local function row(W, p) return ("%.17g %.17g %.17g %d %d %.17g %.17g %.17g"):format(p.pos.x, p.pos.y, p.pos.z, p:GetMode(), p:GetModeGFR(), p:GetBoardB().x, p:GetBoardB().y, p:GetYaw()) end
	function R.tick(k)
		R.g = R.g + 1
		local g = R.g
		cmds[g] = k
		C.first = true C:cmd(c, copy(k)) foreseen[g] = row(C, c)
		C:tick()
		if g > lag then S:cmd(s, copy(cmds[g - lag])) end
		S:tick()
		for _, f in pairs(S.timers) do f() end
		snaps[g] = S:save(s) stood[g] = row(S, s)
		local m = g - 2 * lag -- the command the word that arrives now speaks of
		if m >= 1 then
			if foreseen[m] ~= stood[g - lag] then R.wrong, R.last = R.wrong + 1, g end
			C:restore(c, snaps[g - lag]) C.first = false
			for i = m + 1, g do C:cmd(c, copy(cmds[i])) foreseen[i] = row(C, c) end
			C.first = true
		end
		-- his picture
		local pick = CK.Anim(c)
		C:run("Think")
		C.drawn = {}
		C:run("PostPlayerDraw", c, 1)
		R.pick = pick
		local mode = pick.mode
		if Board.is(mode) then
			check.eq(pick.base, mode) check.eq(#C.drawn, 1, "one board")
			local d, o = C.drawn[1], CK.DrawOrigin(c)
			check.eq(d.pos.x == o.x and d.pos.y == o.y and d.pos.z == o.z, true, "under his feet") check.eq(d.cycle, pick.cycle) check.eq(d.seq:sub(1, #mode), mode) check.eq(d.yaw, pick.draw_yaw)
			R.skin = d.skin
		else check.eq(#C.drawn, 0, "no board in " .. mode) end
		if R.modes[#R.modes] ~= mode then R.modes[#R.modes + 1] = mode end
		local now = CK.BoardMode(c)
		local t = {}
		for i, r in ipairs(now and CMenu.rows(menu, { form = 0, board = Board.MOTION[now].at }) or {}) do t[i] = r.label end
		R.menu = table.concat(t, ", ")
	end
	function R.run(n, k) for _ = 1, n do R.tick(k or {}) end end
	function R.press(key, k) k = k or {} for _ = 1, 3 do R.tick({ keys = key, fwd = k.fwd, side = k.side, yaw = k.yaw }) end end -- (a step comes every 2 or 3 ticks)
	function R.till(mode, k, most) for _ = 1, most or 200 do if R.C.K.BoardMode(c) == mode then return true end R.tick(k or {}) end error("never " .. mode .. ", but " .. tostring(R.C.K.BoardMode(c))) end
	return R
end
local GO = { fwd = 10000, yaw = 0 }

for _, lag in ipairs({ 0, 4, 7 }) do -- (ticks of 15 ms each way: 0, 120, 210 ms there and back)
	check.run(("a whole ride, %d ms there and back"):format(lag * 2 * 15), function()
		local R = pair(lag)
		local S, C, s, c = R.S, R.C, R.s, R.c
		R.run(10 + 2 * lag) S.cmds.kh2sora_board(s, "", { "1" }) R.run(4 + 2 * lag)
		check.eq(S.K.BoardMode(s), "board_idle") check.eq(C.K.BoardMode(c), "board_idle") check.eq(R.menu, "Heelflip, Jump, Get Off") check.eq(R.skin, 0)
		R.run(2 * lag + 2) R.wrong = 0
		R.till("board_push", GO) R.till("board_roll", GO) R.run(40, GO)
		R.till("board_leana", { fwd = 10000, yaw = 60 }, 10) R.run(3, { fwd = 10000, yaw = 60 }) R.till("board_roll", GO)
		R.run(30, { fwd = 10000, yaw = -20 })
		R.press(IN.JUMP, GO) check.eq(R.menu, "360° Spin, Air Walk, Method Grab") R.run(12, { keys = IN.JUMP, fwd = 10000 }) check.eq(c.pos.z > 40, true)
		R.press(IN.ATTACK, GO) check.eq(C.K.BoardMode(c), "board_spin") R.run(28, GO) R.press(IN.JUMP, GO) check.eq(C.K.BoardMode(c), "board_walk")
		R.till("board_land", GO) R.till("board_roll", GO)
		R.press(IN.ATTACK, GO) check.eq(C.K.BoardMode(c), "board_flip") R.run(60, GO) R.till("board_roll", GO)
		-- to the rail: straight on along y = 40, then the prompt, and both know the same one
		check.eq(C.K.BoardOffer(c), nil, "no rail near")
		for _, p in ipairs({ s, c }) do p.pos = V(2300, 5, 0) end R.run(2 * lag + 2, {}) for _, p in ipairs({ s, c }) do p.pos = V(2300, 5, 0) end
		R.run(4 * lag + 4, {}) R.wrong = 0
		local n = 0
		while not C.K.ReactionSlot.entries.board_rc do R.tick(GO) n = n + 1 check.eq(n < 200, true, "Grind is offered") end
		check.eq(C.K.ReactionSlot.entries.board_rc.text, "Grind") check.eq(select(2, C.K.BoardOffer(c)), 201)
		R.press(IN.GRENADE1, GO) check.eq(C.K.BoardMode(c), "board_grind") check.eq(R.menu, "360° Spin, Pop-Jump, Handstand") R.run(12, GO)
		check.near(c.pos.y, 40, 0.01) check.near(c.pos.z, 20, 0.01) check.eq(c:GetBoardB().x, 201) check.eq(C.K.BoardOffer(c), nil)
		check.near(C.K.ReactionSlot.entries.board_rc and 1 or 0, 0, 0)
		R.press(IN.SPEED, GO) check.eq(C.K.BoardMode(c), "board_stand") local x = c.pos.x R.run(22, GO) check.near(c.pos.x - x, 1440 / 2.54 * 22 / 66, 20)
		R.press(IN.JUMP, GO) check.eq(C.K.BoardMode(c), "board_jump") R.till("board_land", GO) R.till("board_roll", GO)
		check.eq(R.wrong, 0, "his PC foresaw every step, at " .. tostring(R.last))
		R.run(20, {}) R.press(IN.SPEED, {}) check.eq(C.K.BoardMode(c), nil) check.eq(R.menu, "") R.run(2 * lag + 4) check.eq(S.K.BoardMode(s), nil) check.eq(R.wrong, 0)
		-- it lies where he got off ; again onto it, and away
		local lies for e in pairs(S.K.BoardEnts) do if e.valid and e.pos.x > 1000 then lies = e end end
		check.eq(lies ~= nil, true) check.near((lies.pos - s.pos):Length(), 0, 60)
		for _, p in ipairs({ s, c }) do p.pos = V(lies.pos.x + 8, lies.pos.y, 0) end R.run(4 * lag + 4)
		check.eq(C.K.ReactionSlot.entries.board_rc.text, "Hop On") check.eq(C.K.ReactionSlot.entries.board_rc.ent, lies)
		S.cmds.kh2sora_board_hop(s, "", { tostring(lies.index) }) R.run(4 * lag + 6) check.eq(C.K.BoardMode(c), "board_idle") check.near((s.pos - lies.pos):Length(), 0, 1) check.eq(lies.valid, false)
		S.cmds.kh2sora_board(s, "", { "0" }) R.run(2 * lag + 4) check.eq(C.K.BoardMode(c), nil)
		R.wrong = 0 s.pos = V(s.pos.x + 5, s.pos.y, 0) R.run(2 * lag + 3) check.eq(R.wrong > 0, true, "(an error would have been seen)")
		-- what was seen and heard on the way
		local got = {} for _, m in ipairs(R.modes) do got[m] = true end
		for _, m in ipairs({ "board_idle", "board_push", "board_roll", "board_leana", "board_jump", "board_spin", "board_walk", "board_land", "board_flip", "board_grind", "board_stand", "idle" }) do check.eq(got[m], true, m) end
		local all = {} for _, f in ipairs(C.heard) do all[f] = (all[f] or 0) + 1 end
		check.eq(all.push >= 2, true) check.eq(all.jump, 2, "his jump and the Pop-Jump") check.eq(all.spin, 1) check.eq(all.walk, 1) check.eq(all.flip, 1) check.eq(all.land, 2) check.eq(C.steps >= 2, true)
		for _, l in ipairs(C.loops) do check.eq(l.on, false, "the rolling has ended") end check.eq(#C.loops > 0, true)
	end)
end

check.run("the parked board of an area: its deck and its place; two of them press at once: one rides, the other is not moved", function()
	local R = pair(0)
	R.run(5) local e for b in pairs(R.S.K.BoardEnts) do if b.valid then e = b end end
	check.eq(e ~= nil, true) check.eq(e.pos.x, 300) check.eq(e.skin, Board.SKIN.tr)
	local q = person(R.S) q.pos = V(300, -335, 0)
	for _, p in ipairs({ R.s, R.c }) do p.pos = V(310, -300, 0) end R.run(5) R.S:cmd(q, {}) R.S:cmd(q, {})
	check.eq(R.C.K.ReactionSlot.entries.board_rc.text, "Hop On")
	R.S.cmds.kh2sora_board_hop(R.s, "", { tostring(e.index) }) R.S.cmds.kh2sora_board_hop(q, "", { tostring(e.index) })
	check.eq(R.s:GetStepPos().z >= 1 / 32, true, "a little over the floor, as the engine's own traces end: exactly on it he is in the ground, finds no floor and hangs there")
	for _ = 1, 6 do R.tick({}) R.S:cmd(q, {}) end
	check.eq(R.S.K.BoardMode(R.s), "board_idle") check.eq(R.S.K.BoardMode(q), nil) check.near((q.pos - V(300, -335, 0)):Length(), 0, 0.1) check.near(R.s.pos.x, 300, 1) check.near(R.s:GetYaw(), 90, 0.01) check.eq(R.skin, Board.SKIN.tr) check.eq(e.valid, false)
end)

check.run("a bench as KH2's: its line a little under the seat, its ends stand up, a wall at one end; from the ground beside it, both ways, never into something; the picture on the line", function()
	local was = { AREA.rails, AREA.rail_at }
	AREA.rails, AREA.rail_at = { { { 2800, 40, 16.6 }, { 2946, 40, 16.6 } }, { { 3200, 0, 0 }, { 3500, 0, 120 } } }, { { { 2878, 40, 0, 0, 200, 120, 100 } }, { { 3350, 0, 60, 0, 300, 120, 200 } } }
	for _, way in ipairs({ 1, -1 }) do
		local R = pair(4)
		local bench = { { V(2800, 30, 0), V(2946, 50, 17) }, { V(2795, 30, 0), V(2806, 50, 25) }, { V(2940, 30, 0), V(2952, 50, 25) }, { V(2700, 0, 0), V(2790, 80, 200) } }
		R.S.boxes, R.C.boxes = bench, bench
		R.run(20, { fwd = 10000, yaw = way == 1 and 0 or 180 }) R.run(20) R.S.cmds.kh2sora_board(R.s, "", { "1" }) R.run(12)
		local from = V(way == 1 and 2810 or 2940, -20, 0)
		for _, p in ipairs({ R.s, R.c }) do p.pos = V(from.x, from.y, 0) end R.run(10, { yaw = way == 1 and 0 or 180 })
		for _, p in ipairs({ R.s, R.c }) do p.pos = V(from.x, from.y, 0) end R.run(12, {}) R.wrong = 0
		check.eq(select(2, R.C.K.BoardOffer(R.c)), 201)
		R.press(IN.GRENADE1, { yaw = way == 1 and 0 or 180 }) check.eq(R.C.K.BoardMode(R.c), "board_grind")
		local over, low, on = 0, 1e9, 0
		for _ = 1, 40 do
			R.tick({}) if R.C.K.BoardMode(R.c) ~= "board_grind" then break end
			local at = R.c:GetStepPos() + V(0, 0, 0.01) -- (between two steps he is drawn on the line from one to the other)
			local tr = R.C:trace({ start = at, endpos = at, mask = 0, filter = R.c }, V(-16, -16, 0), V(16, 16, 72)) check.eq(tr.StartSolid, false, "in nothing")
			if R.c:GetBoardA().y >= 4 then on = on + 1 low, over = math.min(low, R.c.pos.z), math.max(over, R.c.pos.z) end
			local h = R.C.K.BoardOver(R.c, R.c.pos) if h then check.near(R.c.pos.z - h, 16.6, 0.01) end
		end
		check.eq(on > 5, true, "he was on it") check.eq(low >= 16.6 and over <= 16.6 + 18, true, low .. " " .. over)
		check.eq(R.C.K.BoardMode(R.c), "board_jump") R.till("board_land", {}) check.eq(R.wrong, 0)
	end
	-- a sloping one: how he lies on it
	local R = pair(0) R.c:SetBoardA(V(0, 4, 0)) R.c:SetBoardB(V(202, 200, 1))
	local h, x, y, z = R.C.K.BoardOver(R.c, V(3300, 0, 47)) check.near(h, 7, 0.01) check.near(x, -0.3714, 0.001) check.near(y, 0, 1e-6) check.near(z, 0.9285, 0.001)
	R.c:SetBoardA(V(0, 0, 0)) check.eq(R.C.K.BoardOver(R.c, V(3300, 0, 47)), nil, "on his way to it: not yet")
	AREA.rails, AREA.rail_at = was[1], was[2]
end)

check.run("which rail: the last one of the list whose box he stands in, as KH2; outside every box none, near as it may be", function()
	local R = pair(0)
	local r = R.S.K.BoardRails()
	local function at(x, y, z) local n = Board.near(r, x, y, z or 0, 1, 0) return n and n.id or nil end
	check.eq(at(3000, 0), 201) check.eq(at(3000, 45), 202, "nearer to the first, but the second one's box came later") check.eq(at(3000, 140), 202) check.eq(at(3000, -65), 201) check.eq(at(3000, -72), nil, "2.9 m, out of the box")
	R.run(5) R.S.cmds.kh2sora_board(R.s, "", { "1" }) R.run(6) for _, p in ipairs({ R.s, R.c }) do p.pos = V(3000, 0, 0) end R.run(6)
	check.eq(R.C.K.BoardOffer(R.c), "grind") R.c.kh2sora_townplain = true check.eq(R.C.K.BoardOffer(R.c), nil, "his PC has not this ground")
	check.eq(at(3000, 0, -81), 201, "a little under it") check.eq(at(3000, 0, 121), nil)
end)

check.run("Grind takes him through nothing: a wall or a prop between him and the rail = no prompt and no Grind; what a bench's edge is he goes over", function()
	local was = { AREA.rails, AREA.rail_at }
	AREA.rails, AREA.rail_at = { { { 2500, 115, 20 }, { 4000, 115, 20 } } }, { { { 3250, 0, 0, 0, 800, 200, 200 } } }
	local function try(what, put, free)
		local R = pair(0)
		for _, W in ipairs({ R.S, R.C }) do put(W) end
		R.run(5) R.S.cmds.kh2sora_board(R.s, "", { "1" }) R.run(8)
		for _, p in ipairs({ R.s, R.c }) do p.pos = V(3000, 0, 0) end R.run(20)
		check.eq(R.C.K.BoardOffer(R.c), free and "grind" or nil, what) check.eq(R.C.K.ReactionSlot.entries.board_rc ~= nil, free, what)
		R.press(IN.GRENADE1) R.run(20)
		check.eq(R.S.K.BoardMode(R.s) == "board_grind", free, what) check.eq(R.s.pos.y > 100, free, what .. " y " .. R.s.pos.y)
	end
	local function wall(y0, y1, h) return function(W) W.boxes = { { V(2000, y0, 0), V(4500, y1, h) } } end end
	local function prop(t) return function(W) W:prop({ pos = { 3000, 60, 0 }, mins = { -600, -t / 2, 0 }, maxs = { 600, t / 2, 300 } }).IsRagdoll = function() return false end end end
	try("free", function() end, true) try("a low edge", wall(56, 64, 20), true)
	for _, t in ipairs({ 8, 40 }) do try("a wall " .. t, wall(60 - t / 2, 60 + t / 2, 300), false) end
	for _, t in ipairs({ 8, 40, 60 }) do try("a prop " .. t, prop(t), false) end
	AREA.rails, AREA.rail_at = was[1], was[2]
end)

check.run("Grind is offered when a press would do it: not before a trick's motion takes the next command", function()
	local R = pair(0)
	R.run(5) R.S.cmds.kh2sora_board(R.s, "", { "1" }) R.run(6) for _, p in ipairs({ R.s, R.c }) do p.pos = V(3000, 0, 0) end R.run(10)
	check.eq(R.C.K.BoardOffer(R.c), "grind")
	R.press(IN.ATTACK) check.eq(R.C.K.BoardMode(R.c), "board_flip") check.eq(R.C.K.BoardOffer(R.c), nil) check.eq(R.C.K.ReactionSlot.entries.board_rc, nil)
	local n = 0 while not R.C.K.BoardOffer(R.c) do R.tick({}) n = n + 1 check.eq(n < 60, true) end
	check.eq(R.C.K.BoardMode(R.c), "board_flip") check.near(R.c:GetModeGFR(), Board.MOTION.board_flip.free, 2)
	R.press(IN.GRENADE1) check.eq(R.C.K.BoardMode(R.c), "board_grind") check.eq(R.S.K.BoardMode(R.s), "board_grind")
end)

-- on the long rail of a bench at y = 75, at a place where he grinds ; glide = he is still on his way to it
local function onRail(lag, glide, fn)
	local was = { AREA.rails, AREA.rail_at }
	AREA.rails, AREA.rail_at = { { { 2500, 75, 20 }, { 5000, 75, 20 } } }, { { { 3750, 0, 0, 0, 1300, 200, 200 } } }
	local ok, err = pcall(function()
		local R = pair(lag)
		R.run(10 + 2 * lag) R.S.cmds.kh2sora_board(R.s, "", { "1" }) R.run(8 + 4 * lag)
		for _ = 1, 2 do for _, p in ipairs({ R.s, R.c }) do p.pos = V(3000, 0, 0) end R.run(20 + 4 * lag) end
		R.press(IN.GRENADE1) if not glide then R.run(12 + 2 * lag) else for _ = 1, 60 do if R.S.K.BoardMode(R.s) == "board_grind" then break end R.tick({}) end end
		check.eq(R.S.K.BoardMode(R.s), "board_grind")
		check.eq(R.s:GetBoardA().y >= 4, not glide, "on it, or on his way")
		R.wrong = 0
		fn(R)
	end)
	AREA.rails, AREA.rail_at = was[1], was[2]
	if not ok then error(err, 0) end
end
local function propAt(R, x0, x1, y0, y1)
	for _, W in ipairs({ R.S, R.C }) do W:prop({ pos = { (x0 + x1) / 2, (y0 + y1) / 2, 0 }, mins = { (x0 - x1) / 2, (y0 - y1) / 2, 0 }, maxs = { (x1 - x0) / 2, (y1 - y0) / 2, 300 } }).IsRagdoll = function() return false end end
end
check.run("things across the rail: a wall of props as a map's wall, thick or thin, there before or put there in his glide, 0 and 210 ms: he falls before it", function()
	for _, lag in ipairs({ 0, 7 }) do
		for _, thick in ipairs({ 8, 60, 300 }) do
			onRail(lag, false, function(R)
				local x = math.floor(R.s.pos.x) + 250
				propAt(R, x, x + thick, -300, 300) R.run(70 + 2 * lag)
				check.eq(R.S.K.BoardMode(R.s) ~= "board_grind", true, thick .. " he has fallen") check.eq(R.s.pos.x <= x - 15.9, true, thick .. ": in front of it, not at " .. R.s.pos.x .. " of " .. x)
				check.eq(R.wrong, 0, thick .. ": his PC foresaw it") check.eq(R.C.K.BoardMode(R.c), R.S.K.BoardMode(R.s))
			end)
		end
	end
	for _, thick in ipairs({ 8, 24 }) do onRail(0, true, function(R)
		local y = R.s.pos.y + 17 check.eq(y < 58, true, "on his way: " .. y)
		propAt(R, 2000, 5000, y, y + thick) R.run(40)
		check.eq(R.S.K.BoardMode(R.s) ~= "board_grind", true, "put there in his glide") check.eq(R.s.pos.y <= y - 15.9, true, "on his side of it: " .. R.s.pos.y) check.eq(R.wrong, 0)
	end) end
	onRail(0, false, function(R) -- one that comes down on him
		local x = R.s.pos.x propAt(R, x - 200, x + 400, -300, 300) R.run(8) check.eq(R.S.K.BoardMode(R.s) ~= "board_grind", true, "one came down on him") check.eq(R.s.pos.x < x + 60, true, "not carried through it: " .. R.s.pos.x - x) check.eq(R.wrong, 0)
	end)
	onRail(0, false, function(R) local x = R.s.pos.x R.run(40) check.eq(R.S.K.BoardMode(R.s), "board_grind", "nothing there: he goes on") check.eq(R.s.pos.x > x + 200, true) end)
end)

check.run("somebody else sets his place while he grinds, near (a boss's ring) or far, also in his glide: he is off the rail there and does not come back to it", function()
	for _, glide in ipairs({ false, true }) do
		for _, by in ipairs({ V(-16.5, 0, 0), V(0, -21, 0), V(-200, 0, 0), V(-3000, 0, 0), V(0, 3000, 100) }) do
			onRail(0, glide, function(R)
				local to = V(R.s.pos.x + by.x, R.s.pos.y + by.y, R.s.pos.z + by.z)
				for _, p in ipairs({ R.s, R.c }) do p.pos = V(to.x, to.y, to.z) end
				local what = ("%s %g %g"):format(tostring(glide), by.x, by.y)
				R.run(4) check.eq(R.S.K.BoardMode(R.s) ~= "board_grind", true, what) check.eq(R.S.K.BoardMode(R.s) ~= nil, true, what .. ": still on his board")
				R.run(40) check.eq(R.S.K.BoardMode(R.s) ~= "board_grind", true, what) check.near(R.s.pos.y, to.y, 40, what) check.eq(R.wrong, 0, what)
			end)
		end
	end
	onRail(0, true, function(R) for _, p in ipairs({ R.s, R.c }) do p.pos = V(p.pos.x - 6, p.pos.y, p.pos.z) end R.run(30) check.eq(R.S.K.BoardMode(R.s), "board_grind", "a small push takes nobody off") end)
end)

-- Twilight Town's hidden arena (sv_townarena.lua, D-TOWN-24): called while he rides
for _, lag in ipairs({ 0, 7 }) do for _, how in ipairs({ "rolls", "on a rail", "has just pressed for it" }) do
	check.run(("a boss without room is called while he %s, %d ms: he stands up there on his feet, no board under him or left lying, and nobody is on one again at home"):format(how, lag * 2 * 15), function()
		local Hidden = require("kh2sora.core.townarena")
		local R = pair(lag)
		local S, C, s, c = R.S, R.C, R.s, R.c
		local E, K = S.env, S.K
		for _, W in ipairs({ S, C }) do W.boxes = { { V(-Hidden.HALF, -Hidden.HALF, Hidden.TOP - 10), V(Hidden.HALF, Hidden.HALF, Hidden.TOP) } } end
		-- what of the town and the boss it asks: short stand-ins
		local floor, faded, called, home = nil, {}, 0, V(2300, 5, 0)
		K.TownLoad, K.Say = require("kh2sora.core.townload"), function() end
		K.Town.HOME, K.Town.FLOOR = 1, -4
		K.IsTownGround, K.TownPlain, K.TownPassing = function() return true end, function() return false end, function(p) return faded[p] ~= nil end
		K.InBossFight = function(p) return (p.nw2.kh2sora_introt or 0) ~= 0 end
		K.RingFind = function(at, _, r) return { x = at.x, y = at.y, z = at.z, r = r } end
		K.TownFade = function(p, d) faded[p] = { d = d, n = 0 } end
		K.TownFaded = function(p) return faded[p] ~= nil and faded[p].there == true end
		K.TownFadeStep = function(p)
			local g = faded[p]
			if not g then return end
			g.n = g.n + 1
			if g.n == 33 then g.d.put(p) g.there = true elseif g.there and not (g.d.wait and g.d.wait(p)) then faded[p] = nil g.d.over(p, "done") end
		end
		local before = E.ents
		E.ents = setmetatable({ FindInBox = function() return {} end, FindByClass = function() return {} end, Create = function(class)
			if class ~= "kh2sora_townarena" then return before.Create(class) end
			local e = S.add({ pos = { 0, 0, 0 }, classname = class, solid = false, movetype = 0 }, "floor")
			floor = setmetatable(e, { __index = function(_, k) return ({ Spawn = function(f) K.TownArenaFloor(f) end, Remove = function(f) f.valid = false end, IsMarkedForDeletion = function() return false end })[k] or S.E[k] end })
			return floor
		end }, { __index = before })
		s.SetEyeAngles, s.SetLocalVelocity = function() end, function() end
		E.game.GetMap = function() return "gm_construct" end E.cvars, E.engine.ActiveGamemode = E.cvars or { AddChangeCallback = function() end }, nil
		E.include("kh2sora/sh_townarena.lua") E.include("kh2sora/sv_townarena.lua") E.include("kh2sora/sv_town.lua")
		s.SetMoveType, s.GetMoveType = function(p, m) p.movetype = m end, function(p) return p.movetype end
		K.TownArenaOn({ area = 1 }, { walks = function(p) return p.alive ~= false end, fighter = K.InBossFight, free = function() return true end, stood = function() return home, 0, nil end,
			place = function() return home, 0, true end, bring = K.TownBring })
		R.run(10 + 2 * lag)
		if how ~= "has just pressed for it" then
			S.cmds.kh2sora_board(s, "", { "1" }) R.run(8 + 2 * lag)
			for _, p in ipairs({ s, c }) do p.pos = V(2600, 5, 0) end R.run(4 * lag + 8, how == "rolls" and GO or {})
			if how == "on a rail" then R.press(IN.GRENADE1, GO) R.run(2 * lag + 4, GO) check.eq(S.K.BoardMode(s), "board_grind") else check.eq(S.K.BoardMode(s) ~= nil, true) end
		end
		local lying = 0 for e in pairs(K.BoardEnts) do if e.valid then lying = lying + 1 end end
		check.eq(K.TownArenaGo({ s }, 500, function(ring) called = called + 1 s.nw2.kh2sora_introt = 1 c.nw2.kh2sora_introt = 1 check.eq(ring ~= nil, true) end), true)
		for i = 1, 40 do if i == 32 and how == "has just pressed for it" then S.cmds.kh2sora_board(s, "", { "1" }) end R.tick({}) end
		R.run(4 * lag + 10)
		check.eq(called, 1) check.near(s.pos.z, Hidden.TOP, 1) check.near(c.pos.z, Hidden.TOP, 1)
		check.eq(S.K.BoardMode(s), nil) check.eq(C.K.BoardMode(c), nil) check.eq(s:GetBoardA().y, 0) check.eq(s:GetBoardA().x, s:GetBoardQ().x, "nothing asked for is left")
		check.eq(#C.drawn, 0) for _, l in ipairs(C.loops) do check.eq(l.on, false, "the rolling is heard no more") end
		R.wrong = 0 R.run(30, GO) check.eq(R.wrong, 0, "his PC foresees his steps up there") check.eq(s.pos.x > -190, true, "he runs")
		local now = 0 for e in pairs(K.BoardEnts) do if e.valid then now = now + 1 end end
		check.eq(now, lying, "no board has been left")
		s.nw2.kh2sora_introt, c.nw2.kh2sora_introt = 0, 0
		R.run(60 + 4 * lag) check.near(s.pos.z, 0, 1.1) check.eq(S.K.BoardMode(s), nil) check.eq(floor.valid, false)
		S.cmds.kh2sora_board(s, "", { "1" }) R.run(8 + 2 * lag) check.eq(S.K.BoardMode(s), "board_idle", "and he can ride again")
	end)
end end
