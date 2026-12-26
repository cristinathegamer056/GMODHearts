-- The real sh_move.lua under GMod stubs, one instance per realm (magic review I5). No game, no physics: an endless floor at z 0.
--   local H = require("lib.move_harness")
--   local r = H.realm({ server = bool, cvars = { name = number | string }, gen = { ["kh2sora/gen/x.lua"] = table }, tick = s })
--   r.ply  (NetworkVars = methods Get / Set<name>; fields: sora, keyblade, weapon, alive, info = { userinfo }, nw2 = {})
--   r:cmd({ keys = IN bits, fwd, side, imp, yaw, n }) -> { events }   one user command through the Move hook; every Loco step of it
--       = one entry { ev = s.ev, mode, atk, gfr, swing, input }.  n = the command number (default: the next)
--   r:save() -> copy ; r:restore(copy)      the networked state (NetworkVars + origin), as a client's prediction restores it
--   r:wire(other)                           copies other's NetworkVars, origin and NW2 into r (a snapshot)
--   r:frame()                               one server tick: every Tick hook (the time goes on with cmd)
--   H.ent(fields) -> an NPC / prop: pos, w (half width), h (height), kind = "npc" | "prop", mat; .hits = the DamageInfos it took
--   r.hooks["Event/name"], r.logs, r.cv (the ConVars' values, writable), r.env (the realm's globals), r.first (IsFirstTimePredicted)
-- include() here is GMod's: every call runs the file again and returns a NEW table (each realm has its own globals too), so a
-- module whose data is set on another instance fails here as it does in the game. require() in the plain tests hides that.
local NetVars = require("kh2sora.core.netvars")
local bit = require("bit")

local H = {}
H.IN = { JUMP = 2, ATTACK = 1, SPEED = 131072, ATTACK2 = 2048, WEAPON1 = 1048576, WEAPON2 = 2097152, ALT1 = 16384, BULLRUSH = 4194304, GRENADE1 = 8388608, GRENADE2 = 16777216,
	WALK = 262144, RELOAD = 8192, USE = 32, DUCK = 4 }

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__unm = function(a) return V(-a.x, -a.y, -a.z) end
VM.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return V(a.x * b, a.y * b, a.z * b)
end
VM.__div = function(a, b) return V(a.x / b, a.y / b, a.z / b) end
function VM:Dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
function VM:LengthSqr() return self:Dot(self) end
function VM:Length() return math.sqrt(self:Dot(self)) end
function VM:Length2DSqr() return self.x * self.x + self.y * self.y end
function VM:Length2D() return math.sqrt(self:Length2DSqr()) end
function VM:Cross(b) return V(self.y * b.z - self.z * b.y, self.z * b.x - self.x * b.z, self.x * b.y - self.y * b.x) end
function VM:Normalize() local l = self:Length() if l > 0 then self.x, self.y, self.z = self.x / l, self.y / l, self.z / l end end
function VM:GetNormalized() local v = V(self.x, self.y, self.z) v:Normalize() return v end
function VM:DistToSqr(b) return (self - b):LengthSqr() end
function VM:Distance(b) return (self - b):Length() end
function VM:IsZero() return self.x == 0 and self.y == 0 and self.z == 0 end
H.Vector = V

-- a trace's end against the floor z = 0 (the hull's feet / the line's point)
local function trace(d)
	local s, e = d.start, d.endpos
	local tr = { StartSolid = false, AllSolid = false, Fraction = 1, Hit = false, HitPos = V(e.x, e.y, e.z), HitNormal = V(0, 0, 0), Entity = nil }
	if s.z < 0 then tr.StartSolid, tr.AllSolid, tr.Hit, tr.Fraction, tr.HitPos = true, true, true, 0, V(s.x, s.y, s.z) return tr end
	if e.z < 0 then
		local f = s.z / (s.z - e.z)
		tr.Hit, tr.Fraction, tr.HitNormal = true, f, V(0, 0, 1)
		local p = s + (e - s) * f
		tr.HitPos = V(p.x, p.y, 0)
	end
	return tr
end

local any
any = setmetatable({}, { __index = function() return any end, __call = function() return any end })

local DEFAULT = { Vector = function() return V(0, 0, 0) end, Bool = function() return false end, Entity = function() return nil end }
local function player(env, name)
	local p = { sora = true, keyblade = true, alive = true, valid = true, weapon = "kh2sora_keyblade", pos = V(0, 0, 0), info = {}, nw2 = {},
		nv = {}, name = name, index = 1, eye = 0, health = 20, maxhealth = 20 }
	for _, v in ipairs(NetVars.list()) do
		local ty, n = v[1], v[3]
		local def = DEFAULT[ty] or function() return 0 end
		p["Get" .. n] = function(s) if s.nv[n] == nil then return def() end return s.nv[n] end
		p["Set" .. n] = function(s, x)
			if ty == "Int" then assert(x == math.floor(x), n .. ": an Int NetworkVar got " .. tostring(x)) end
			s.nv[n] = x
		end
	end
	local m = {
		Alive = function(s) return s.alive end, IsPlayer = function() return true end, IsNPC = function() return false end,
		IsNextBot = function() return false end, IsBot = function() return false end, IsWorld = function() return false end,
		EntIndex = function(s) return s.index end, UserID = function(s) return s.index end, GetMoveType = function(s) return s.movetype or 2 end,
		InVehicle = function() return false end, IsDrivingEntity = function(s) return s.driving == true end, WaterLevel = function(s) return s.level or 0 end, IsFlagSet = function(s, f) return s.flag == f end, GetHull = function() return V(-16, -16, 0), V(16, 16, 72) end,
		EmitSound = function(s, n) s.realm.sounds[#s.realm.sounds + 1] = n end, OnGround = function(s) return s.pos.z <= 0.01 end, GetStepSize = function() return 18 end, GetPos = function(s) return s.pos end, SetPos = function(s, v) s.pos = v end,
		GetGroundEntity = function(s) return s.ground end, SetGroundEntity = function(s, e) s.ground = e end,
		GetPhysicsObject = function() return nil end, GetInfo = function(s, k) return s.info[k] or "" end,
		GetNW2Int = function(s, k, d) return s.nw2[k] or d end, GetNW2Float = function(s, k, d) return s.nw2[k] or d end,
		GetNW2Bool = function(s, k, d) if s.nw2[k] == nil then return d end return s.nw2[k] end,
		SetNW2Int = function(s, k, x) s.nw2[k] = x end, SetNW2Float = function(s, k, x) s.nw2[k] = x end,
		GetCurrentCommand = function(s) return { CommandNumber = function() return s.cmdn or 0 end } end,
		EyeAngles = function(s) return { y = s.eye, p = 0, r = 0 } end, Health = function(s) return s.health end,
		SetHealth = function(s, h) s.health = h end, GetMaxHealth = function(s) return s.maxhealth end,
		GetOwner = function() return nil end, GetParent = function() return nil end, IsSolid = function() return true end,
		SetNW2String = function(s, k, x) s.nw2[k] = x end, GetNW2String = function(s, k, d) return s.nw2[k] or d end, GetNetworkOrigin = function(s) return s.pos end, WorldSpaceCenter = function(s) return s.pos + V(0, 0, 36) end,
		WorldSpaceAABB = function(s) return s.pos + V(-16, -16, 0), s.pos + V(16, 16, 72) end, OBBMins = function() return V(-16, -16, 0) end,
		OBBMaxs = function() return V(16, 16, 72) end, GetWeapon = function() return nil end, GetActiveWeapon = function() return nil end,
		GetSolid = function() return 2 end, IsOnFire = function() return false end, Nick = function(s) return s.name end,
		TakeDamageInfo = function(s, d) s.hits = s.hits or {} s.hits[#s.hits + 1] = d if s.guard then s.guard(d) end end,
		GetClass = function() return "player" end, GetObserverMode = function() return 0 end, LagCompensation = function() end,
	}
	for k, f in pairs(m) do p[k] = f end
	return p
end

function H.ent(o)
	local e = { valid = true, pos = V(0, 0, 0), w = 16, h = 72, kind = "npc", hits = {}, fire = 0, index = 50 }
	for k, v in pairs(o) do e[k] = v end
	local no = function() return false end
	local prop = e.kind == "prop"
	local phys = prop and { valid = true, GetMaterial = function() return e.mat or "metal" end } or nil
	for k, f in pairs({ IsNPC = function() return not prop end, IsNextBot = no, IsPlayer = no, IsWorld = no, IsVehicle = no, IsWeapon = no,
		GetOwner = function(s) return s.owner end, GetParent = function() return nil end, GetPhysicsObject = function() return phys end,
		GetMoveType = function() return prop and 6 or 3 end, GetPos = function(s) return s.pos end, SetLagCompensated = no,
		WorldSpaceCenter = function(s) return s.pos + V(0, 0, s.h / 2) end, EntIndex = function(s) return s.index end,
		WorldSpaceAABB = function(s) return s.pos + V(-s.w, -s.w, 0), s.pos + V(s.w, s.w, s.h) end, GetSolid = function() return 6 end,
		TakeDamageInfo = function(s, d) s.hits[#s.hits + 1] = d end, IsOnFire = function(s) return s.fire > 0 end,
		Ignite = function(s) s.fire = s.fire + 1 end, GetClass = function() return prop and "prop_physics" or "npc_citizen" end }) do e[k] = f end
	return e
end

local R = {}
R.__index = R

function H.realm(o)
	local r = setmetatable({ changed = {}, hooks = {}, logs = {}, cv = o.cvars or {}, steps = {}, first = true, tick = o.tick or 0.015, n = 0, time = 0 }, R)
	local env = {}
	r.env = env
	setmetatable(env, { __index = _G })
	env._G = env
	env.SERVER, env.CLIENT = o.server and true or false, not o.server
	env.Vector, env.bit = V, bit
	env.Angle = function(p, y, rr) return { p = p or 0, y = y or 0, r = rr or 0 } end
	env.math = setmetatable({ Clamp = function(x, a, b) return x < a and a or (x > b and b or x) end,
		Round = function(x, d) local m = 10 ^ (d or 0) return math.floor(x * m + 0.5) / m end }, { __index = math })
	for k, v in pairs(H.IN) do env["IN_" .. k] = v end
	env.MOVETYPE_LADDER, env.IN_USE, env.OBS_MODE_NONE = 9, 32, 0
	env.MOVETYPE_WALK, env.MOVETYPE_NONE, env.MOVETYPE_VPHYSICS, env.MOVETYPE_STEP = 2, 0, 6, 3
	env.FCVAR_REPLICATED, env.FCVAR_ARCHIVE, env.MASK_SOLID_BRUSHONLY, env.MASK_PLAYERSOLID = 8192, 128, 1, 2
	env.NULL = { valid = false, IsValid = function() return false end, EntIndex = function() return 0 end }
	env.IsValid = function(e) return e ~= nil and e ~= false and type(e) == "table" and e.valid ~= false end
	env.GetConVar = function(n)
		return { GetBool = function() return (tonumber(r.cv[n]) or 0) ~= 0 end, GetInt = function() return math.floor(tonumber(r.cv[n]) or 0) end,
			GetFloat = function() return tonumber(r.cv[n]) or 0 end, GetString = function() return tostring(r.cv[n] or "") end }
	end
	env.CreateConVar = function(n, d) if r.cv[n] == nil then r.cv[n] = tonumber(d) or d end return env.GetConVar(n) end
	env.CreateClientConVar = env.CreateConVar
	env.hook = { Add = function(ev, name, fn) r.hooks[ev .. "/" .. name] = fn end, Run = function() end }
	env.FL_WATERJUMP = 8
	r.effects, r.sounds = {}, {} -- what was sent: { name, <EffectData's fields>, all = to him too } ; sound names
	env.EffectData = function() return setmetatable({}, { __index = function(_, k) local f = k:match("^Set(.+)") return f and function(s, v) s[f] = v end end }) end
	env.util = setmetatable({ Effect = function(n, d, _, all) r.effects[#r.effects + 1] = { name = n, Origin = d.Origin, Scale = d.Scale, Flags = d.Flags, all = all, z = r.ply.pos.z } end, TraceHull = function(d) return r.hull and r.hull(d, trace) or trace(d) end, PointContents = function(p) return r.water and r.water(p) and (r.slime and 16 or 32) or 0 end,
		TraceLine = function(d) if d.mask == 0x20000000 then return { Hit = r.brush ~= nil and r.brush(d.start, d.endpos) or false } end return r.wall and r.wall(d) or trace(d) end }, { __index = function() return any end })
	env.engine = { TickInterval = function() return r.tick end, TickCount = function() return r.n end }
	env.CurTime = function() return r.time end
	env.UnPredictedCurTime, env.RealTime = env.CurTime, env.CurTime
	env.game = { GetWorld = function() return any end, SinglePlayer = function() return false end }
	env.DamageInfo = function()
		local d = {}
		for _, k in ipairs({ "Attacker", "Inflictor", "Damage", "DamageType", "DamageForce", "DamagePosition" }) do
			d["Set" .. k] = function(_, v) d[k] = v end
			d["Get" .. k] = function() return d[k] end
		end
		return d
	end
	env.DMG_CLUB, env.DMG_GENERIC, env.DMG_SHOCK, env.SOLID_BSP, env.FCVAR_NONE = 128, 0, 256, 1, 0
	env.ents = setmetatable({ FindInSphere = function(c, rad)
		local out = {}
		for _, e in ipairs(r.near or {}) do if (e.pos - c):Length() <= rad + 80 then out[#out + 1] = e end end
		return out
	end }, { __index = function() return any end })
	env.player = { GetAll = function() return r.all or { r.ply } end }
	env.IsFirstTimePredicted = function() return r.first end
	env.LocalPlayer = function() return r.ply end
	env.isvector = function(v) return type(v) == "table" and v.x ~= nil end
	env.cvars = { AddChangeCallback = function(n, fn) r.changed[n] = r.changed[n] or {} table.insert(r.changed[n], fn) end }
	env.concommand, env.net, env.timer, env.scripted_ents = any, any, any, any
	env.globals = {}
	env.SetGlobalBool = function(k, v) env.globals[k] = v end
	env.SetGlobal2String = env.SetGlobalBool
	env.GetGlobalBool = function(k, d) if env.globals[k] == nil then return d end return env.globals[k] end
	env.GetGlobal2String = env.GetGlobalBool
	env.include = function(path)
		if path:find("/gen/", 1, true) then return (o.gen or {})[path] end
		local fn = assert(loadfile("addon/kh2sora/lua/" .. path))
		setfenv(fn, env)
		local m = fn()
		if path == "kh2sora/core/loco.lua" then
			r.loco = m
			local step = m.step
			m.step = function(s, input, world)
				local req = step(s, input, world)
				r.steps[#r.steps + 1] = { ev = s.ev, mode = s.mode, atk = s.atk, gfr = s.gfr, swing = s.swing, input = input, yaw = s.yaw }
				return req
			end
		end
		return m
	end
	env.KH2Sora = {
		MOVE_VARS = NetVars.MOVE_VARS,
		Log = function(f, ...) r.logs[#r.logs + 1] = string.format(f, ...) end,
		IsSora = function(p) return p ~= nil and p.sora == true end,
		HasKeyblade = function(p) return p.keyblade end, ComboWeapon = function() return false end, LockWeapon = function(p) return p.keyblade end,
		WeaponKind = function(p) return p.keyblade and "keyblade" or "gun" end, AbilSet = function() return {} end, AbilBOn = function() return false end, AbilCOn = function() return false end, GrowthOn = function() return true end,
		RollLevel = function() return 3 end, -- HUD H4
		TargetCands = function() return r.cands or {}, r.byId or {} end, TargetSora = function(pos) return { x = 0, y = 0, z = 0, pos = pos } end,
		TargetAim = function(c) return c.aim end, EdgeAhead = function() return false end, IsHostile = function() return true end,
		IsDead = function(e) return e.alive == false end, IsFriendly = function() return false end,
		GenLoad = { when = function(_, rel, _, fn) local t = (o.gen or {})[rel] fn(t, t == nil and "missing" or nil) end,
			read = function(_, rel) return (o.gen or {})[rel] end, main_mode = function() return true end },
	}
	r.ply = player(env, o.server and "server" or "client")
	r.ply.realm = r
	env.include("kh2sora/sh_mapask.lua")
	env.include("kh2sora/sh_move.lua")
	r.move = assert(r.hooks["Move/kh2sora_move"], "no Move hook")
	return r
end
H.player = player

function R:cmd(c)
	c = c or {}
	local p = self.ply
	self.n = c.n or self.n + 1
	self.time = self.n * self.tick
	p.cmdn = self.n
	local keys, old = c.keys or 0, p.oldkeys or 0
	local mv = { o = p.pos, v = p.evel or V(0, 0, 0) }
	function mv:GetOrigin() return self.o end
	function mv:SetOrigin(v) self.o = v end
	function mv:GetVelocity() return self.v end
	function mv:SetVelocity(v) self.v = v end
	function mv:GetForwardSpeed() return c.fwd or 0 end
	function mv:GetSideSpeed() return c.side or 0 end
	function mv:GetUpSpeed() return self.up or c.up or 0 end
	function mv:SetUpSpeed(v) self.up = v end
	function mv:GetMoveAngles() return { p = 0, y = c.yaw or 0, r = 0 } end
	function mv:GetAngles() return { p = 0, y = c.view or 0, r = 0 } end
	function mv:GetImpulseCommand() return c.imp or 0 end
	function mv:KeyDown(k) return bit.band(keys, k) ~= 0 end
	function mv:KeyPressed(k) return bit.band(keys, k) ~= 0 and bit.band(old, k) == 0 end
	self.steps = {}
	self.handled = self.move(p, mv)
	if not self.handled and self.engine then self.engine(p, mv, c) end -- the test's own engine movement
	p.pos, p.oldkeys, p.evel = mv.o, keys, mv.v
	return self.steps
end

local function copy(v)
	if getmetatable(v) == VM then return V(v.x, v.y, v.z) end
	return v
end
function R:save()
	local t = { nv = {}, pos = copy(self.ply.pos), keys = self.ply.oldkeys, n = self.n }
	for k, v in pairs(self.ply.nv) do t.nv[k] = copy(v) end
	return t
end
function R:restore(t)
	self.ply.nv = {}
	for k, v in pairs(t.nv) do self.ply.nv[k] = copy(v) end
	self.ply.pos, self.ply.oldkeys, self.n = copy(t.pos), t.keys, t.n
end
function R:frame()
	for k, fn in pairs(self.hooks) do
		if k:sub(1, 5) == "Tick/" and k ~= "Tick/kh2sora_move_post" then fn() end
	end
end
function R:set(cv, v)
	self.cv[cv] = v
	for _, fn in ipairs(self.changed[cv] or {}) do fn(cv, "", tostring(v)) end
end
function R:wire(other)
	self:restore(other:save())
	self.ply.nw2 = {}
	for k, v in pairs(other.ply.nw2) do self.ply.nw2[k] = v end
end

return H
