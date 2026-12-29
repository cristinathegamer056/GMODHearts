-- sh_respawn.lua, cl_comfort.lua: the press that brings a dead Sora back makes no move in his new life (decided, 2026-12-28: he jumped)
local check = require("lib.check")
local bit = require("bit")
local ATT, JUMP, DUCK, ATT2, SPEED, BULL = 1, 2, 4, 2048, 131072, 4194304
local Respawn = require("kh2sora.core.respawn")

local function side(server, me)
	local hooks = {}
	local env = setmetatable({ SERVER = server, CLIENT = not server, bit = bit, IN_ATTACK = ATT, IN_JUMP = JUMP, IN_ATTACK2 = ATT2, IN_SPEED = SPEED, IN_BULLRUSH = BULL }, { __index = _G })
	env.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	env.hook = { Add = function(e, n, f) hooks[e] = f end }
	env.LocalPlayer = function() return me end
	env.IsValid, env.GetConVar, env.RealTime = function(e) return e ~= nil end, function() end, function() return me and me.t or 0 end
	env.timer, env.file = { Create = function() end }, {}
	env.KH2Sora = { IsSora = function(p) return p.sora end, Log = function() end }
	return hooks, env
end
local function load(env, f) local c = assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f)); setfenv(c, env); c() end
local function player() return { sora = true, kh2sora_want = true, alive = true, Alive = function(s) return s.alive end } end
local function command(b, n) return { b = b, CommandNumber = function() return n or 1 end, GetButtons = function(c) return c.b end, SetButtons = function(c, v) c.b = v end } end
local function run(hooks, p, list) local o = {}; for i, b in ipairs(list) do local c = command(b); hooks.StartCommand(p, c); o[i] = c.b end return table.concat(o, " ") end

local function Z(k, b, every) local o = {}; for i = 1, k do o[i] = b and (i - 1) % every == 0 and b or 0 end return o end
local function Z0(k) return (("0 "):rep(k):sub(1, -2)) end
check.run("server: from the spawn after a death the keys are out until they have been up for a few commands; then they are his", function()
	local h, env = side(true); load(env, "sh_respawn.lua")
	local p = player()
	h.PlayerSpawn(p); check.eq(run(h, p, { JUMP }), "2", "joining is no respawn: nothing taken")
	h.PostPlayerDeath(p); h.PlayerSpawn(p)
	check.eq(run(h, p, { JUMP, JUMP, 0, 0, 0, JUMP }), "0 0 0 0 0 0", "held on, let go, a press at once"); check.eq(run(h, p, Z(20)), Z0(20)); check.eq(run(h, p, { JUMP }), "2", "then it is his")
	h.PostPlayerDeath(p); h.PlayerSpawn(p)
	check.eq(run(h, p, Z(24, JUMP, 2)), Z0(24), "a client far away presses on until it hears that he lives")
	h.PostPlayerDeath(p); h.PlayerSpawn(p); check.eq(run(h, p, { 0, 0, 0, JUMP, JUMP }), "0 0 0 0 0", "live, 2026-12-28: three empty commands, then what he still holds")
	h.PostPlayerDeath(p); h.PlayerSpawn(p)
	check.eq(run(h, p, { ATT + DUCK, SPEED, ATT2, BULL, DUCK }), "4 0 0 0 4", "every key that is a move of his, and no other")
	p.kh2sora_want = nil; h.PostPlayerDeath(p); h.PlayerSpawn(p); check.eq(run(h, p, { JUMP }), "2", "not Sora: GMod's own")
end)
check.run("server: the command that brings him back is his new life's first move too: without the press", function()
	local h, env = side(true); load(env, "sh_respawn.lua")
	local p = player(); local function move(b) local mv = { b = b, GetButtons = function(m) return m.b end, SetButtons = function(m, v) m.b = v end }; h.SetupMove(p, mv); return mv.b end
	check.eq(move(JUMP), JUMP, "alive: nothing"); h.PostPlayerDeath(p); local c = command(JUMP); h.StartCommand(p, c); check.eq(c.b, JUMP, "GMod reads it: it respawns him")
	h.PlayerSpawn(p); check.eq(move(JUMP + DUCK), DUCK, "in the same command")
	check.eq(run(h, p, Z(24)), Z0(24)); check.eq(move(JUMP), JUMP)
end)
check.run("client: the same for his own commands, from the first one in which he lives", function()
	local p = player(); local h, env = side(false, p); load(env, "sh_respawn.lua")
	check.eq(run(h, p, { JUMP }), "2"); p.alive = false; check.eq(run(h, p, { JUMP, 0, JUMP }), "2 0 2", "dead: the press goes out")
	p.alive = true; p.sora = false; check.eq(run(h, p, { 0, 0, JUMP }), "0 0 0", "his class comes a few commands later"); p.sora = true; check.eq(run(h, p, Z(25, JUMP, 26)), Z0(25)); run(h, p, Z(3)); check.eq(run(h, p, { JUMP }), "2")
	p.alive = false; run(h, p, { 0 }); p.alive = true; local c = command(JUMP, 0); h.StartCommand(p, c); check.eq(c.b, JUMP, "a command that is never sent counts for nothing")
	check.eq(run(h, p, { JUMP }), "0"); h.StartCommand(player(), command(0))
end)
check.run("the pad's button that did it is the game's again only when it was let go", function()
	local Gate, CROSS = require("kh2sora.core.padgate"), 1
	local p = player(); local h, env = side(false, p); local raw = 0
	env.KH2Sora.PadGate = Gate.new()
	env.KH2Sora.Pad = { Read = function() return Gate.pad(env.KH2Sora.PadGate, { lx = 0, ly = 1, rx = 0, ry = 0, l2 = 0, r2 = 0, buttons = raw }) end }
	load(env, "cl_comfort.lua")
	local function tick(t, alive, b) p.t, p.alive, raw = t, alive, b; local c = command(0); h.CreateMove(c); return c.b, env.KH2Sora.Pad.Read() end
	tick(0, true, 0); tick(1, false, 0); check.eq((tick(3, false, CROSS)), JUMP, "it respawns him"); p.sora = false
	local b, pad = tick(3.1, true, CROSS); check.eq(b, 0); check.eq(pad.buttons, 0, "no jump, no choice in the menu"); check.eq(pad.ly, 1, "he may walk")
	p.sora = true; b, pad = tick(3.2, true, CROSS); check.eq(pad.buttons, 0, "and not when his class has come")
	Gate.release(env.KH2Sora.PadGate, 0); b, pad = tick(3.3, true, CROSS); check.eq(pad.buttons, CROSS, "a new press")
	env.KH2Sora.PadGate.on = true; tick(4, false, 0); tick(5.5, false, CROSS); tick(5.6, true, CROSS); check.eq(env.KH2Sora.PadGate.on, true, "a menu that is open keeps the pad")
end)
check.run("quiet: three commands without a key, in a row, after the first twenty", function()
	local q = Respawn.hush(); for _ = 1, 16 do check.eq(Respawn.quiet(q, false), false) end; local o = {}
	for i, d in ipairs({ false, false, true, false, false, false }) do o[i] = Respawn.quiet(q, d) and "1" or "0" end
	check.eq(table.concat(o), "000001")
end)
