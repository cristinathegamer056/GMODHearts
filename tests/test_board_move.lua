-- The skateboard through the real Move hook (tests/lib/move_world.lua), server and client: the same place on both, a command run again gives the same, stairs at 12 m/s, a wall, a ramp, props, a
-- hole, and all that takes him off it. Rules: tests/test_board_rules.lua ; the server's part: tests/test_board_glue.lua.
local check = require("lib.check")
local X = require("lib.move_world")
local fixture = require("fixtures.combat_ref")
local Board = require("kh2sora.core.board")
local Pack = require("kh2sora.core.loco_pack")
local IN, V = X.IN, X.V
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end
check.eq(cv.kh2sora_feature_board, 1, "the host's switch, on from the start")
local function new(server, o)
	o = o or {}
	local c = {} for k, v in pairs(cv) do c[k] = v end
	c.kh2sora_feature_board = o.off and 0 or 1
	local W = X.new({ server = server, cv = c, dt = X.f32(1 / (o.tick or 66)), gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } } })
	W.boxes = o.boxes or {}
	W.ramps, W.hole = o.ramps, o.hole
	local p = W:player({ pos = o.pos or { 0, 0, 0 } })
	return W, p
end
local function mode(p) return Pack.mode_name(p:GetMode()) end
local function ask(p, req, skin) local q = p:GetBoardQ() p:SetBoardQ(V(q.x + 1, Board.REQ[req], skin or 0)) end
local FWD = { fwd = 10000 }
local function run(W, p, n, c, each) for i = 1, n do local k = {} for a, b in pairs(c or {}) do k[a] = b end W:cmd(p, k) W:tick() if each then each(i) end end end
local function on(W, p) run(W, p, 10) ask(p, "on") run(W, p, 4) check.eq(mode(p), "board_idle") end
local function speed(p) return math.sqrt(p.vel.x ^ 2 + p.vel.y ^ 2) end

check.run("asked by the server, taken by his next step on both sides; push and roll: 472 u/s", function()
	for _, server in ipairs({ true, false }) do
		local W, p = new(server)
		on(W, p) check.eq(W.K.BoardMode(p), "board_idle")
		run(W, p, 90, FWD) check.eq(mode(p), "board_roll") check.near(speed(p), 1200 / 2.54, 3)
		local x = p.pos.x run(W, p, 66, FWD) check.near(p.pos.x - x, 1200 / 2.54, 8)
		run(W, p, 40, { keys = IN.JUMP, fwd = 10000 }) check.eq(p.pos.z > 100, true) check.eq(W.K.InAir(p), true)
		run(W, p, 80, FWD) check.eq(p.pos.z < 0.1, true) check.eq(Board.is(mode(p)), true)
		run(W, p, 3, { keys = IN.SPEED }) check.eq(Board.is(mode(p)), false) check.eq(W.K.BoardMode(p), nil)
	end
end)

check.run("a wild ride: the client's place is the server's bit by bit, also when he runs his commands again", function()
	local world = { boxes = { { V(300, -200, 0), V(500, 200, 16) }, { V(500, -200, 0), V(700, 200, 32) }, { V(-500, -300, 0), V(-300, 300, 90) } }, hole = { 100, 260, 260, 420 },
		ramps = { { n = V(-0.4472136, 0, 0.8944272), c = -0.4472136 * -900, x0 = -900, x1 = -700, y0 = -400, y1 = 400 } } }
	for _, tick in ipairs({ 33, 66, 100 }) do
		world.tick = tick
		local A, a = new(true, world)
		local B, b = new(false, world)
		local seed = 77 + tick local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n end
		local hist, seen, c = {}, {}, { fwd = 0, side = 0, yaw = 0 }
		for t = 1, 7000 do
			if t % 40 == 10 or rnd(300) == 0 then local s = rnd(8) ask(a, "on", s) ask(b, "on", s) hist = {} elseif rnd(900) == 0 then ask(a, "off") ask(b, "off") hist = {} end
			if rnd(t % 1000 < 500 and 20 or 40) == 0 then local k = rnd(8) * math.pi / 4 c = { fwd = math.cos(k) * 10000, side = math.sin(k) * 10000, yaw = c.yaw } if rnd(5) == 0 then c.fwd, c.side = 0, 0 end end
			c.yaw = (c.yaw + rnd(9) - 4 + 180) % 360 - 180
			local keys = 0
			for _, k in ipairs({ IN.JUMP, IN.BULLRUSH, IN.GRENADE1 }) do if t % 1000 < 500 and Board.is(mode(a)) and rnd(12) == 0 then keys = require("bit").bor(keys, k) end end
			if rnd(a.pos.z > 20 and 20 or 250) == 0 then keys = keys + IN.SPEED end
			if rnd(700) == 0 then for _, p in ipairs({ a, b }) do p:SetHitReact(3) p:SetHitKs1(50) p:SetHitDir(V(1, 0, 0)) p:SetHitSeq(p:GetHitSeq() + 1) end hist = {} end
			if math.abs(a.pos.x) > 1500 or math.abs(a.pos.y) > 1500 or a.pos.z < -100 then a.pos, b.pos, hist = V(0, 0, 0), V(0, 0, 0), {} end
			local cmd = { keys = keys, fwd = c.fwd, side = c.side, yaw = c.yaw }
			local function copy(q) return { keys = q.keys, fwd = q.fwd, side = q.side, yaw = q.yaw } end
			A:cmd(a, copy(cmd)) A:tick()
			B.first = true hist[#hist + 1] = { B:save(b), copy(cmd) }
			B:cmd(b, copy(cmd))
			if #hist >= 6 then B:restore(b, hist[1][1]) B.first = false for _, h in ipairs(hist) do B:cmd(b, copy(h[2])) end hist = {} end
			B:tick()
			seen[mode(a) or "none"] = true
			for _, k in ipairs({ "x", "y", "z" }) do if a.pos[k] ~= b.pos[k] then error("tick " .. t .. " " .. k .. " " .. a.pos[k] .. " / " .. b.pos[k] .. " in " .. mode(a)) end end
			for _, n in ipairs({ "Mode", "ModeGFR", "Yaw", "KS_y", "KS_air", "KS_mseq" }) do check.eq(b["Get" .. n](b), a["Get" .. n](a), n .. " at " .. t) end
			for _, n in ipairs({ "BoardA", "BoardB", "BoardC", "Vel" }) do local u, v = a["Get" .. n](a), b["Get" .. n](b) check.eq(u == v, true, n .. " at " .. t) end
		end
		for _, m in ipairs(Board.MODES) do if Board.MOTION[m].at ~= "rail" then check.eq(seen[m], true, m .. " never came at " .. tick) end end
	end
end)

local function stairs(n, up, rise, tread) local t = {} for i = 1, n do t[i] = { V(200 + (i - 1) * tread, -300, 0), V(200 + i * tread, 300, up and i * rise or (n - i) * rise) } end t[n + 1] = up and { V(200 + n * tread, -300, 0), V(4000, 300, n * rise) } or nil return t end
check.run("stairs at 12 m/s: up he keeps his speed, down he stays on them", function()
	for _, kind in ipairs({ { 8, 12 }, { 16, 24 } }) do
		local W, p = new(true, { boxes = stairs(16, true, kind[1], kind[2]), pos = { -900, 0, 0 } })
		on(W, p)
		local slow, air = 1e9, 0
		run(W, p, 260, FWD, function() if p.pos.x > 150 and p.pos.x < 900 then slow = math.min(slow, speed(p)) if Board.MOTION[mode(p)].at ~= "ground" then air = air + 1 end end end)
		check.near(p.pos.z, 16 * kind[1], 0.2) check.eq(air, 0, "never in the air") check.eq(slow > 460, true) check.eq(p.pos.x > 700, true, "x " .. p.pos.x)
		W, p = new(true, { boxes = stairs(16, false, kind[1], kind[2]), pos = { 0, 0, 0 } })
		W.boxes[#W.boxes + 1] = { V(-3000, -300, 0), V(200, 300, 16 * kind[1]) } p.pos = V(-900, 0, 16 * kind[1])
		on(W, p) air = 0
		run(W, p, 260, FWD, function() if p.pos.x < 180 + 16 * kind[2] and Board.MOTION[mode(p)].at ~= "ground" then air = air + 1 end end)
		check.near(p.pos.z, 0, 0.2) check.eq(air, 0, "down: never in the air")
	end
end)

check.run("a slope takes no speed; a wall holds him, the push goes on; a prop is a wall from the side; over an edge he falls and rides on", function()
	local W, p = new(true, { ramps = { { n = V(-0.4472136, 0, 0.8944272), c = -0.4472136 * 100, x0 = 60, x1 = 700, y0 = -400, y1 = 400 } }, pos = { -900, 0, 0 } })
	on(W, p) run(W, p, 170, FWD) check.eq(p.pos.z > 50, true, "z " .. p.pos.z .. " x " .. p.pos.x) check.eq(mode(p), "board_roll")
	W, p = new(true, { boxes = { { V(60, -900, 0), V(100, 900, 300) } } })
	on(W, p) run(W, p, 200, FWD) check.eq(mode(p), "board_push") check.near(p.pos.x, 44, 0.2) run(W, p, 3) check.eq(mode(p), "board_idle")
	W, p = new(true, { boxes = { { V(60, -900, 0), V(100, 900, 300) } }, pos = { -900, 0, 0 } })
	on(W, p) run(W, p, 260, { fwd = 10000, side = 6000 }) check.eq(math.abs(p.pos.y) > 100, true, "along the wall")
	W, p = new(true) W:prop({ pos = { 200, 0, 0 }, mins = { -20, -20, 0 }, maxs = { 20, 20, 40 } }) on(W, p) run(W, p, 120, FWD) check.near(p.pos.x, 164, 0.3)
	W, p = new(true, { boxes = { { V(-2000, -900, 0), V(200, 900, 200) } }, pos = { -900, 0, 200 } }) on(W, p)
	local fell = false run(W, p, 260, FWD, function() fell = fell or mode(p) == "board_fall" end) check.eq(fell, true) check.near(p.pos.z, 0, 0.1) check.eq(Board.is(mode(p)), true)
end)

check.run("off, the board gone: water, noclip and a ladder, a seat, a boss's hold, death, the switch, a duel, a boss fight, an own reset", function()
	local function off(what, f)
		for _, server in ipairs({ true, false }) do
			local W, p = new(server) on(W, p) run(W, p, 40, FWD) check.eq(Board.is(mode(p)), true, what)
			f(W, p) run(W, p, 4) check.eq(Board.is(mode(p)), false, what) check.eq(W.K.BoardMode(p), nil, what)
			-- and nothing comes back by itself
			p.water, p.movetype, p.vehicle, p.alive = nil, 2, nil, true p.nw2.kh2sora_cap = 0
			run(W, p, 20) check.eq(Board.is(mode(p)), false, what .. " later")
		end
	end
	off("water", function(_, p) p.water = 2 end) off("noclip", function(_, p) p.movetype = 8 end) off("ladder", function(_, p) p.movetype = 9 end) off("seat", function(_, p) p.vehicle = true end)
	off("hold", function(_, p) p.nw2.kh2sora_cap = 3 p.held = true end) off("death", function(_, p) p.alive = false end) off("switch", function(W) W.cv.kh2sora_feature_board = 0 end)
	off("duel", function(W, p) W.K.DuelOpp = function() return p end end) off("fight", function(W) W.K.InBossFight = function() return true end end)
	local W, p = new(true) on(W, p) p.water = 1 run(W, p, 30, FWD) check.eq(Board.is(mode(p)), true, "ankle deep he rides")
end)

check.run("teleported he rides on; no lock, no attack, no spell, no Drive while he rides", function()
	local W, p = new(true) on(W, p) run(W, p, 60, FWD) p.pos = V(3000, 0, 0) run(W, p, 30, FWD) check.eq(Board.is(mode(p)), true) check.eq(p.pos.x > 3000, true)
	W:npc({ pos = { p.pos.x + 60, 40, 0 }, health = 50 })
	W.sweeps = nil
	run(W, p, 3, { keys = IN.ALT1 }) run(W, p, 60, { keys = IN.ATTACK, imp = 241 }) check.eq(p:GetLockTarget().valid, false) check.eq(p:GetKS_atk(), 0) check.eq(W.sweeps, nil) check.eq(Board.is(mode(p)), true)
	W.K.DriveFill(p, 900) W.K.DriveRequest(p, 1, 1, "t") run(W, p, 10) check.eq(p:GetKS_form(), 0) check.eq(Board.is(mode(p)), true)
end)

check.run("a hit throws him off on both sides", function()
	for _, server in ipairs({ true, false }) do
		local W, p = new(server) on(W, p) run(W, p, 60, FWD)
		p:SetHitReact(3) p:SetHitKs1(50) p:SetHitDir(V(1, 0, 0)) p:SetHitSeq(p:GetHitSeq() + 1) run(W, p, 3) check.eq(mode(p), "flinch")
	end
end)

check.run("the switch off, or nobody asks: no variable of the board moves", function()
	local W, p = new(true) run(W, p, 200, { keys = IN.JUMP, fwd = 10000 })
	for _, n in ipairs({ "BoardQ", "BoardA", "BoardB", "BoardC" }) do check.eq(p["Get" .. n](p) == V(0, 0, 0), true, n) end
	W, p = new(true, { off = true }) run(W, p, 10) ask(p, "on") run(W, p, 10) check.eq(mode(p), "idle") check.eq(p:GetBoardA().x, 1, "the request is spent")
end)

check.run("on during the free frames of a swing: no Keyblade hits any more, neither on the board nor after it, until he swings again", function()
	for _, server in ipairs({ true, false }) do
		local W, p = new(server) run(W, p, 10)
		run(W, p, 3, { keys = IN.ATTACK }) check.eq(mode(p), "attack")
		for _ = 1, 100 do if p:GetModeGFR() >= 24 then break end run(W, p, 1) end
		check.eq(mode(p), "attack") check.eq(p:GetKS_atk() ~= 0, true)
		if server then check.eq(W.K.BoardRefuse(p), nil, "the server lets him") check.eq(W.sweeps ~= nil, true, "(a swing's steps are seen here)") end
		ask(p, "on") run(W, p, 4) check.eq(mode(p), "board_idle") W.sweeps = nil
		run(W, p, 40, FWD) check.eq(p:GetKS_atk(), 0) check.eq(W.sweeps, nil, "on the board")
		run(W, p, 3, { keys = IN.SPEED }) check.eq(Board.is(mode(p)), false) run(W, p, 60, FWD) run(W, p, 60) check.eq(p:GetKS_atk(), 0) check.eq(W.sweeps, nil, "after it")
		run(W, p, 3, { keys = IN.ATTACK }) check.eq(p:GetKS_atk() ~= 0, true) check.eq(W.sweeps ~= nil, server, "the next swing hits")
	end
end)
