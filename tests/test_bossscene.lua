-- D-BOSS-71: a fighter in the scene of a beaten boss (sv_boss.lua NW2Float "kh2sora_finish" = its start) through the real Move glue
-- (tests/lib/move_stub.lua): the same game speed as the boss, no control, and the control back without a press nobody made.
local check = require("lib.check")
local fixture = require("fixtures.combat_ref")
local file = dofile
function dofile(p) -- a tree without sv_shots.lua
	local f = io.open(p, "r")
	if not f then return nil end
	f:close()
	return file(p)
end
local Stub = require("lib.move_stub")
local Pack = require("kh2sora.core.loco_pack")
local BossFinish = require("kh2sora.core.bossfinish")

local TI, now
local function world(server)
	local W = Stub.new({ server = server, cv = { kh2sora_debug_move = 1 }, gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } } })
	W.start = { "kh2sora_bossscene" }
	TI, now = engine.TickInterval(), 50
	_G.CurTime = function() return now end
	return W
end
local function nw2(p)
	p.nw2 = {}
	p.GetNW2Int = function(s, k, d) local v = s.nw2[k] if v == nil then return d end return v end
	p.GetNW2Float, p.GetNW2String = p.GetNW2Int, p.GetNW2Int
	p.SetNW2Int = function(s, k, v) s.nw2[k] = v end
end
local function run(W, cmds, n) for _ = 1, n do now = now + TI; W.tick(cmds) end end
local function ticks(g) return math.floor(g / 60 / TI + 0.5) end
local function mode(p) return Pack.mode_name(p:GetMode()) end

for _, server in ipairs({ true, false }) do
	local side = server and " (server)" or " (client)"
	check.run("his swing stands to 104 GFR, goes on to 126, then at a tenth; another Sora keeps his speed" .. side, function()
		local W = world(server)
		local p, o = W.player({ id = 1 }), W.player({ id = 2, pos = Stub.V(0, 400, 0) })
		nw2(p); nw2(o)
		run(W, { [p] = {}, [o] = {} }, 10)
		run(W, { [p] = { down = { [IN_ATTACK] = true } }, [o] = {} }, 4)
		check.eq(mode(p), "attack")
		p.nw2.kh2sora_finish = now
		local function t() return p:GetModeGFR() + p:GetClockFrac() end
		local a, x = t(), p.pos.x
		local n = ticks(103)
		run(W, { [p] = { y = 1 }, [o] = { y = 1 } }, n)
		check.near(t(), a, 1e-6, "frozen"); check.near(p.pos.x, x, 1e-6)
		check.eq(o.pos.x ~= 0 or o.pos.y ~= 400, true, "the other one walks")
		run(W, { [p] = {}, [o] = {} }, ticks(125) - n); n = ticks(125)
		check.eq(mode(p), "attack", "the swing is longer than 22 GFR")
		check.near(t(), a + BossFinish.game(n * TI * 60), 1.01)
		local b = t()
		run(W, { [p] = {}, [o] = {} }, ticks(40))
		if mode(p) == "attack" then check.near(t() - b, 4.9, 1.2, "40 GFR of real time = about 5 of his") end
	end)

	check.run("D-BOSS-604: in the farewell after it no press and no stick reaches him, but his time goes as ever; nobody pushes him off his mark; free when it is taken back, or 3 s after its end" .. side, function()
		local I = require("kh2sora.core.bossintro")
		local W = world(server)
		local p = W.player({ id = 1 })
		nw2(p); run(W, { [p] = {} }, 10)
		local x, t0 = p.pos.x, now
		p.nw2.kh2sora_introt, p.nw2.kh2sora_intro = t0, I.text(t0, 2, { p.pos.x, p.pos.y, p.pos.z }, 0, 2)
		local g, far = KH2Sora.BossScene(p); check.eq(g, 577); check.eq(far, true)
		local a = p:GetModeGFR(); run(W, { [p] = { down = { [IN_ATTACK] = true, [IN_JUMP] = true }, y = 1 } }, ticks(60))
		check.eq(mode(p), "idle"); check.near(p.pos.x, x, 1e-6); check.near(p:GetModeGFR() - a, 60, 2, "not a tenth of it")
		p.nw2.kh2sora_introt = 0; check.eq(KH2Sora.BossScene(p), nil)
		p.nw2.kh2sora_introt = t0; now = t0 + 5.1; check.eq(KH2Sora.BossScene(p), nil, "a server that says nothing")
		p.nw2.kh2sora_intro = I.text(t0, 200, { 0, 0, 0 }, 0, 1); check.eq(KH2Sora.BossScene(p), nil, "the arrival belongs to the fight")
	end)

	check.run("in the scene no press reaches him; a key held over its end is no press either, the next one is" .. side, function()
		local W = world(server)
		local p = W.player({ id = 1 })
		nw2(p)
		run(W, { [p] = {} }, 10)
		local t0 = now
		p.nw2.kh2sora_finish = t0
		local press = { down = { [IN_ATTACK] = true, [IN_JUMP] = true }, y = 1 }
		local x = p.pos.x
		while now < t0 + 560 / 60 do run(W, { [p] = press }, 2); run(W, { [p] = {} }, 1) end
		check.eq(mode(p), "idle"); check.near(p.pos.x, x, 1e-6)
		check.eq(p:GetKS_atk_latch(), false); check.eq(p:GetKS_jump_latch(), false)
		while now < t0 + 577 / 60 + 0.3 do
			run(W, { [p] = press }, 1)
			check.eq(mode(p) ~= "jump" and mode(p) ~= "attack", true, "held on: " .. tostring(mode(p)))
		end
		check.eq(p.pos.x ~= x or p.pos.y ~= 0, true, "the stick moves him by the time alone, also when nobody cleared the value")
		run(W, { [p] = {} }, 3); run(W, { [p] = { down = { [IN_ATTACK] = true } } }, 4)
		check.eq(mode(p), "attack", "a new press")
	end)
end

check.run("broken off (cleared): free in the same tick", function()
	local W = world(true)
	local p = W.player({ id = 1 })
	nw2(p)
	run(W, { [p] = {} }, 10)
	p.nw2.kh2sora_finish = now
	run(W, { [p] = { y = 1 } }, 30)
	local x, y = p.pos.x, p.pos.y
	p.nw2.kh2sora_finish = 0
	run(W, { [p] = { y = 1 } }, 30)
	check.eq(p.pos.x ~= x or p.pos.y ~= y, true)
end)

check.run("a client's prediction runs a command again: the same keys come out", function()
	local W = world(false)
	local p = W.player({ id = 1 })
	nw2(p)
	local fn = W.hooks["StartCommand/kh2sora_bossscene"]
	local function cmd(n, b)
		local c = { b = b }
		c.CommandNumber, c.GetButtons, c.SetButtons = function() return n end, function() return c.b end, function(_, v) c.b = v end
		c.ClearMovement, c.SetImpulse = function() end, function() end
		fn(p, c); return c.b
	end
	p.nw2.kh2sora_finish = now
	check.eq(cmd(1, IN_ATTACK), 0)
	p.nw2.kh2sora_finish = 0
	check.eq(cmd(2, IN_ATTACK), 0, "still down from before"); check.eq(cmd(3, 0), 0); check.eq(cmd(4, IN_ATTACK), IN_ATTACK)
	check.eq(cmd(2, IN_ATTACK), 0, "again"); check.eq(cmd(4, IN_ATTACK), IN_ATTACK); check.eq(cmd(5, IN_ATTACK), IN_ATTACK)
end)
