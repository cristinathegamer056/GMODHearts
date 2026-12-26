-- KH2 has no blood (decided, 2026-12-21: GMod's blood sprayed when Roxas hit Sora): the real sh_player_class.lua, server side
package.path = "tests/?.lua;" .. package.path
local check = require("lib.check")

local hooks, cmds, class, runs = {}, {}, nil, {}
local function none() end
local env = setmetatable({}, { __index = _G })
env.SERVER, env.CLIENT, env.DONT_BLEED, env.FCVAR_NONE = true, false, -1, 0
env.IsValid = function(x) return x ~= nil and x ~= false end
env.Vector = function() return {} end
env.CreateConVar = function() return { GetBool = function() return false end, GetInt = none, GetFloat = none } end
env.GetConVar = env.CreateConVar
env.string = setmetatable({ GetFileFromFilename = function(x) return x end, StripExtension = function(x) return x end }, { __index = string })
env.cvars = { AddChangeCallback = none }
env.concommand = { Add = function(n, f) cmds[n] = f end }
env.hook = { Add = function(n, id, f) hooks[n .. "/" .. id] = f end, Call = function(n, _, ply)
	local f = hooks[n .. "/kh2sora_spawn"]; return f and f(ply)
end }
env.timer = { Simple = none, Create = none }
env.player = { GetAll = function() return {} end, GetHumans = function() return {} end }
env.util = setmetatable({}, { __index = function() return none end })
env.file = setmetatable({}, { __index = function() return none end })
env.include, env.AddCSLuaFile, env.DEFINE_BASECLASS = function() return {} end, none, none
env.player_manager = { GetPlayerClasses = function() return { player_sandbox = {} } end, RegisterClass = function(_, t) class = t end,
	SetPlayerClass = function(p, c) p.cls = c end, GetPlayerClass = function(p) return p.cls end, OnPlayerSpawn = none, RunClass = function(_, what) runs[#runs + 1] = what end }
local K = setmetatable({}, { __index = function() return nil end })
K.IsSora = function(p) return p.cls ~= "player_sandbox" end
K.Log = none
env.KH2Sora = K
local f = assert(loadfile("addon/kh2sora/lua/kh2sora/sh_player_class.lua"))
setfenv(f, env)
f()

local function mkply(blood)
	local p = { cls = "player_sandbox", blood = blood, GetBloodColor = function(s) return s.blood end, SetBloodColor = function(s, c) s.blood = c end,
		Alive = function() return true end, IsPlayer = function() return true end, SetupHands = none, OnGround = function() return true end, HasWeapon = function() return false end }
	for _, n in ipairs({ "SlowWalkSpeed", "WalkSpeed", "RunSpeed", "CrouchedWalkSpeed", "DuckSpeed", "UnDuckSpeed", "JumpPower", "AvoidPlayers" }) do p["Get" .. n], p["Set" .. n] = none, none end
	return p
end

check.run("Sora does not bleed; his own colour comes back", function()
	local p = mkply(0)
	K.Become(p, true)
	check.eq(p.blood, -1)
	K.Become(p, true)
	check.eq(p.blood, -1, "twice in a row keeps the first colour")
	K.Become(p, false)
	check.eq(p.blood, 0)
end)

check.run("another addon's colour is kept (a green player)", function()
	local p = mkply(2)
	K.Become(p, true); check.eq(p.blood, -1)
	K.Become(p, false); check.eq(p.blood, 2)
end)

check.run("a respawn as Sora: still no blood, even if the spawn set it again", function()
	local p = mkply(0)
	K.Become(p, true)
	p.blood = 0
	hooks["PlayerSpawn/kh2sora_spawn"](p)
	hooks["PlayerSetModel/kh2sora_spawn"](p)
	check.eq(p.blood, -1)
end)

check.run("another addon takes the class away: his own colour comes back, once; not while our own code switches it", function()
	local p = mkply(3)
	p.OnGround = function() return true end
	K.Become(p, true); check.eq(p.blood, -1)
	p.kh2sora_switching = true
	class.ClassChanged({ Player = p }); check.eq(p.blood, -1, "our own switch")
	p.kh2sora_switching = nil
	class.ClassChanged({ Player = p }); check.eq(p.blood, 3); check.eq(p.kh2sora_want, false)
	p.blood = 1 -- (that addon's own)
	class.ClassChanged({ Player = p }); check.eq(p.blood, 1)
end)

check.run("a player who is not Sora is left alone", function()
	local p = mkply(0)
	hooks["PlayerSetModel/kh2sora_spawn"](p)
	K.Become(p, false)
	check.eq(p.blood, 0)
end)
