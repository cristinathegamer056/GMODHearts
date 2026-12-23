-- What the camera, the ledge grab, a gun's view, the Drive orbs, Limit's and Wisdom's shots do with a boss (core/actor.lua through the real
-- files): he is a character to them, no wall, no ledge, no floor; and they aim at his lock-on part.
local check = require("lib.check")
local Boss = require("lib.boss_stub")
local VM = {} VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, b) if type(a) == "number" then a, b = b, a end return V(a.x * b, a.y * b, a.z * b) end
VM.__unm = function(a) return V(-a.x, -a.y, -a.z) end
function VM:Length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function VM:Normalize() end
function VM:Forward() return V(1, 0, 0) end
local any any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
local UP = 72 / 2.54

local filters
local function trace(t) filters[#filters + 1] = t.filter; return { Hit = false, StartSolid = false, HitPos = t.endpos, HitNormal = V(0, 0, 1), Fraction = 1 } end
local names = { "SERVER", "CLIENT", "Vector", "Angle", "NULL", "IsValid", "include", "util", "KH2Sora", "GetConVar", "CreateConVar", "CreateClientConVar", "hook", "ents",
	"engine", "concommand", "net", "timer", "ENT", "AddCSLuaFile", "CurTime", "cvars", "MASK_SOLID", "MASK_SOLID_BRUSHONLY", "COLLISION_GROUP_PLAYER_MOVEMENT", "SOLID_BSP",
	"scripted_ents", "FCVAR_REPLICATED", "FCVAR_NONE", "FCVAR_ARCHIVE", "game" }
local function with(server, fn)
	local keep = {}
	for _, k in ipairs(names) do keep[k] = rawget(_G, k) end
	filters = {}
	_G.SERVER, _G.CLIENT, _G.Vector, _G.NULL = server, not server, V, { valid = false }
	_G.Angle = function() return V() end
	_G.IsValid = function(e) return type(e) == "table" and e.valid == true end
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.util = { TraceHull = trace, TraceLine = trace }
	local function cv() return { GetBool = function() return true end, GetFloat = function() return 1 end, GetInt = function() return 1 end, GetString = function() return "" end } end
	_G.GetConVar, _G.CreateConVar, _G.CreateClientConVar = cv, cv, cv
	_G.hook, _G.concommand, _G.net, _G.timer, _G.cvars, _G.scripted_ents, _G.game = any, any, any, any, any, any, any
	_G.engine = { TickInterval = function() return 0.015 end, TickCount = function() return 1 end }
	_G.CurTime, _G.AddCSLuaFile = function() return 0 end, function() end
	_G.ents = { FindInSphere = function() return {} end }
	_G.MASK_SOLID, _G.MASK_SOLID_BRUSHONLY, _G.COLLISION_GROUP_PLAYER_MOVEMENT, _G.SOLID_BSP = 1, 2, 8, 1
	_G.FCVAR_REPLICATED, _G.FCVAR_NONE, _G.FCVAR_ARCHIVE = 0, 0, 0
	_G.KH2Sora = { Log = function() end, IsSora = function() return true end }
	local ok, err = pcall(fn)
	for _, k in ipairs(names) do _G[k] = keep[k] end
	if not ok then error(err, 0) end
end
local wall = { valid = true, IsPlayer = function() return false end, IsNPC = function() return false end, IsNextBot = function() return false end, GetClass = function() return "prop_physics" end,
	GetSolid = function() return 6 end }
local function passes(n) -- every trace so far: a prop counts, he does not
	local b = Boss.new(V, { pos = V(0, 0, 0) })
	check.eq(#filters >= n, true, #filters .. " traces")
	for i, f in ipairs(filters) do check.eq(f(wall), true, "a prop, trace " .. i); check.eq(f(b), false, "a boss, trace " .. i) end
end

check.run("the ledge grab sees no ledge on him", function()
	with(true, function()
		dofile("addon/kh2sora/lua/kh2sora/sh_ledge.lua")
		local ply = { valid = true, GetHull = function() return V(-16, -16, 0), V(16, 16, 72) end, EntIndex = function() return 1 end }
		KH2Sora.LedgeAt(ply, V(0, 0, 100), { mode = "hang", yaw = 0 })
		passes(1)
	end)
end)

check.run("a gun's view goes through him", function()
	with(true, function()
		dofile("addon/kh2sora/lua/kh2sora/sh_shoulderaim.lua")
		KH2Sora.ShoulderEye({ valid = true, EyeAngles = function() return { p = 0, y = 0, r = 0 } end, GetPos = function() return V() end })
		passes(1)
	end)
end)

check.run("a Drive orb falls through him", function()
	with(true, function()
		_G.ENT = {}
		dofile("addon/kh2sora/lua/entities/kh2sora_driveorb.lua")
		_G.ENT.StepFall({ vx = 0, vy = 0, vz = -5, GetPos = function() return V(0, 0, 90) end, SetPos = function() end }, 1)
		passes(1)
	end)
end)

check.run("Limit's shots aim at his lock-on part; on a client where he is drawn", function()
	for _, server in ipairs({ true, false }) do
		with(server, function()
			dofile("addon/kh2sora/lua/kh2sora/sh_limit.lua")
			local b = Boss.new(V, { pos = V(100, 0, 0), net = V(900, 0, 0) })
			local ply = { valid = true, GetLockTarget = function() return b end, GetAutoTarget = function() return NULL end, GetPos = function() return V() end }
			local t = KH2Sora.LimitCtx(ply, 1, 3, "m", 1, {}).tgt
			local k = require("kh2sora.core.movemath").from_gmod(100, 0, UP)
			check.near(t.x, k.x, 1e-6); check.near(t.y, k.y, 1e-6); check.near(t.z, k.z, 1e-6)
		end)
	end
end)
