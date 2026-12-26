-- The real sh_player_class.lua (server side) and the health part of the real sv_combat.lua over a small GMod: player classes as GMod's own
-- player_manager gives them out (its OnPlayerSpawn: speeds from the class; health only at a real spawn). tests/test_become.lua
local M = {}
local function none() end
local STATS = { "SlowWalkSpeed", "WalkSpeed", "RunSpeed", "CrouchedWalkSpeed", "DuckSpeed", "UnDuckSpeed", "JumpPower", "AvoidPlayers" }
local function class(t) -- GMod's player_sandbox, changed by t
	local c = { SlowWalkSpeed = 100, WalkSpeed = 200, RunSpeed = 400, CrouchedWalkSpeed = 0.3, DuckSpeed = 0.3, UnDuckSpeed = 0.3, JumpPower = 200, AvoidPlayers = true, MaxHealth = 100 }
	for k, v in pairs(t or {}) do c[k] = v end
	return c
end

-- o.sandbox = false: a game mode without player_sandbox. -> { K = KH2Sora, hooks, cmds, cvs, logs, errors, sora_max, player(), spawn(p), classes, tick() }
function M.new(o)
	o = o or {}
	local G = { hooks = {}, cmds = {}, logs = {}, errors = {}, cvs = { kh2sora_feature_combat = 1, kh2sora_hp_max = 100, kh2sora_hp_scale = 1 }, ran = {}, players = {} }
	G.classes = { player_default = class() }
	if o.sandbox ~= false then G.classes.player_sandbox = class() end
	local later, callbacks = {}, {}
	local env = setmetatable({}, { __index = _G })
	env.SERVER, env.CLIENT, env.DONT_BLEED, env.FCVAR_NONE, env.NULL, env.GAMEMODE = true, false, -1, 0, nil, {}
	env.IsValid = function(x) return x ~= nil and x ~= false end
	env.Vector = function() return {} end
	env.GetConVar = function(n) return { GetBool = function() return (G.cvs[n] or 0) ~= 0 end, GetFloat = function() return G.cvs[n] or 0 end, GetInt = function() return G.cvs[n] or 0 end } end
	env.CreateConVar = env.GetConVar
	env.string = setmetatable({ GetFileFromFilename = function(x) return x end, StripExtension = function(x) return x end }, { __index = string })
	env.cvars = { AddChangeCallback = function(n, f) callbacks[n] = callbacks[n] or {}; table.insert(callbacks[n], f) end }
	env.concommand = { Add = function(n, f) G.cmds[n] = f end }
	env.hook = { Add = function(n, id, f) G.hooks[n .. "/" .. id] = f end, Call = function(n, _, p)
		local f = G.hooks[n .. "/kh2sora_spawn"]
		local r = f and f(p)
		if n == "PlayerSetModel" and r == nil then p.model = "the game mode's" end
		return r
	end }
	env.timer = { Simple = function(_, f) later[#later + 1] = f end, Create = none }
	env.player = { GetAll = function() return G.players end, GetHumans = function() return G.players end }
	env.util = setmetatable({}, { __index = function() return none end })
	env.include = function(p) if p:find("core/netvars") then return { reset_values = function() return {} end } end return {} end
	env.FindMetaTable = none
	local PM = {}
	env.player_manager = PM
	function PM.GetPlayerClasses() local c = {} for k, v in pairs(G.classes) do c[k] = v end return c end
	function PM.RegisterClass(n, t, base) local c = class(G.classes[base]) for k, v in pairs(t) do c[k] = v end G.classes[n] = c end
	function PM.SetPlayerClass(p, n)
		local was = p.cls ~= n and G.classes[p.cls]
		if was and was.ClassChanged then was.ClassChanged({ Player = p }) end
		if not G.classes[n] then G.errors[#G.errors + 1] = n; p.cls = nil return end p.cls = n end
	function PM.GetPlayerClass(p) return p.cls end
	function PM.OnPlayerSpawn(p, transition)
		local c = G.classes[p.cls]
		if not c then return end
		for _, n in ipairs(STATS) do p[n] = c[n] end
		if not transition then p.max, p.hp = c.MaxHealth, 100 end
	end
	function PM.RunClass(p, what) G.ran[#G.ran + 1] = (p.cls or "none") .. ":" .. what; if what == "SetModel" and p.cls == "player_kh2sora" then p.model = "sora" end end
	local K = { Say = function(p, l) p:ChatPrint(l) end, Log = function(f, ...) G.logs[#G.logs + 1] = string.format(f, ...) end, DuelLeave = function(p) p.duel = nil end }
	env.KH2Sora, G.K = K, K
	local function run(src, name)
		local f = assert(loadstring(src, "@" .. name)); setfenv(f, env); f()
	end
	local function read(p) local f = assert(io.open("addon/kh2sora/lua/kh2sora/" .. p, "rb")); local s = f:read("*a"):gsub("\r", ""); f:close(); return s end
	run(read("sh_player_class.lua"), "sh_player_class.lua")
	if G.hooks["PostGamemodeLoaded/kh2sora_player_class"] then G.hooks["PostGamemodeLoaded/kh2sora_player_class"]() end
	local combat = read("sv_combat.lua")
	local a, b = combat:find("-- HP (spec 9)\nlocal cvHpMax", 1, true), combat:find("\n-- %-+ step records")
	assert(a and b, "sv_combat.lua: the health part was not found")
	env.Damage, env.Params = require("kh2sora.core.damage"), { soraHp = { value = 100 } }
	env.cvScale, env.on = env.GetConVar("kh2sora_hp_scale"), function() return G.cvs.kh2sora_feature_combat ~= 0 end
	run(combat:sub(a, b), "sv_combat.lua")

	-- a boss fight's hold on his maximum: the real lines of sv_boss.lua
	local boss = read("sv_boss.lua")
	local c, d = boss:find("local function hpAdapter(p)", 1, true), boss:find("\nlocal function hpBackAll", 1, true)
	assert(c and d, "sv_boss.lua: the health part was not found")
	env.M, env.cvHpMax = { BossHp = require("kh2sora.core.bosshp"), Params = env.Params }, env.GetConVar("kh2sora_hp_max")
	env.debug = function() return false end
	run(boss:sub(c, d) .. "\nKH2Sora.TestHp = { hpApply, hpBack }", "sv_boss.lua")
	function G.fight(p, kh2hp) local f = { ply = { p } }; K.TestHp[1](f, { 1 }, { hp = kh2hp }); return function() K.TestHp[2](f, 1) end end

	function G.other(p, cls) PM.SetPlayerClass(p, cls); PM.OnPlayerSpawn(p, true) end -- another addon changes his class
	function G.set(n, v) G.cvs[n] = v; for _, f in ipairs(callbacks[n] or {}) do f(n, nil, tostring(v)) end end
	function G.tick() local l = later; later = {}; for _, f in ipairs(l) do f() end end
	function G.player(cls)
		local p = { cls = cls or "player_sandbox", hp = 100, max = 100, blood = 0, said = {}, weapons = {}, alive = true }
		p.GetBloodColor, p.SetBloodColor = function(s) return s.blood end, function(s, c) s.blood = c end
		p.Alive, p.IsPlayer, p.OnGround = function(s) return s.alive end, function() return true end, function() return true end
		p.IsBot, p.EntIndex, p.SetupHands = function() return false end, function() return 1 end, none
		p.Health, p.SetHealth = function(s) return s.hp end, function(s, v) s.hp = v end
		p.GetMaxHealth, p.SetMaxHealth = function(s) return s.max end, function(s, v) s.max = v end
		p.HasWeapon, p.Give, p.StripWeapon = function(s, w) return s.weapons[w] == true end, function(s, w) s.weapons[w] = true end, function(s, w) s.weapons[w] = nil end
		p.SelectWeapon, p.GetActiveWeapon, p.GetWeapons = none, none, function() return {} end
		p.ChatPrint = function(s, l) s.said[#s.said + 1] = l end
		p.EyeAngles, p.SetVel, p.SetYaw, p.SetMode = function() return { y = 0 } end, none, none, function(s) s.resets = (s.resets or 0) + 1 end
		for _, n in ipairs(STATS) do p["Get" .. n], p["Set" .. n] = function(s) return s[n] end, function(s, v) s[n] = v end end
		env.player_manager.OnPlayerSpawn(p, true)
		G.players[#G.players + 1] = p
		return p
	end
	-- a spawn as GM:PlayerSpawn does it; give(p) = what the game mode does to him before his model is set
	function G.spawn(p, cls, give)
		p.alive = true
		G.hooks["PlayerSpawn/kh2sora_spawn"](p)
		env.player_manager.SetPlayerClass(p, cls or "player_sandbox")
		env.player_manager.OnPlayerSpawn(p)
		if give then give(p) end
		env.hook.Call("PlayerSetModel", nil, p)
		G.tick()
	end
	G.class = class
	return G
end

return M
