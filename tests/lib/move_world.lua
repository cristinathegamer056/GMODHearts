-- The whole server or client side of Sora's movement under a small engine of our own, to hold two versions of the code against each other bit by bit:
-- the real sh_move.lua with sh_target, sh_weapons, sh_abil, sh_keyblade, sh_items, sh_ledge, sh_limit, sh_duel, sh_soradown and, on the server, sv_mp, sv_drive,
-- sv_limit. The engine's own numbers are rounded as the game does: Vectors and Float NetworkVars are 32-bit floats, Ints whole.
--   local W = require("lib.move_world").new({ server = bool, root = "addon/kh2sora/lua/", gen = table | function(path), cv = { .. }, seed = n })
--   W:player{ pos = {x,y,z} } , W:npc{ .. }, W:prop{ .. }, W:boss{ .. }   ->  entity (a plain table with methods)
--   W:cmd(ply, { keys, fwd, side, yaw, imp })    one user command: StartCommand hooks, Move, FinishMove
--   W:ground(faces)                              faces { kind, x, y, z, .. } of a town's ground table (core/town.lua) as solid triangles, met from both sides (tools/town/rideboard.lua)
--   W:tick()                                     the server's Tick hooks; the time goes on
--   W:state(ply) -> string                       everything networked and the place, every bit of it (%.17g)
--   W:save(ply) / W:restore(ply, t)              what a client's prediction restores
--   W.calls                                      how often each engine call was made since W.calls = {}
local ffi, bit = require("ffi"), require("bit")
if not pcall(ffi.typeof, "struct kh2_vec") then ffi.cdef("struct kh2_vec { float x, y, z; };") end
local NetVars = require("kh2sora.core.netvars")
local X = {}

local f32box = ffi.new("float[1]")
local function f32(x) f32box[0] = x return tonumber(f32box[0]) end
X.f32 = f32
local VT = {}
local V
VT.__index = VT
VT.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VT.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VT.__unm = function(a) return V(-a.x, -a.y, -a.z) end
VT.__mul = function(a, b) if type(a) == "number" then a, b = b, a end return V(a.x * b, a.y * b, a.z * b) end
VT.__div = function(a, b) return V(a.x / b, a.y / b, a.z / b) end
VT.__eq = function(a, b) return type(a) == "cdata" and type(b) == "cdata" and a.x == b.x and a.y == b.y and a.z == b.z end
function VT:Dot(b) return f32(self.x * b.x + self.y * b.y + self.z * b.z) end
function VT:LengthSqr() return f32(self.x * self.x + self.y * self.y + self.z * self.z) end
function VT:Length() return f32(math.sqrt(self.x * self.x + self.y * self.y + self.z * self.z)) end
function VT:Length2DSqr() return f32(self.x * self.x + self.y * self.y) end
function VT:Length2D() return f32(math.sqrt(self.x * self.x + self.y * self.y)) end
function VT:DistToSqr(b) return (self - b):LengthSqr() end
function VT:Distance(b) return (self - b):Length() end
function VT:Cross(b) return V(self.y * b.z - self.z * b.y, self.z * b.x - self.x * b.z, self.x * b.y - self.y * b.x) end
function VT:Normalize() local l = self:Length() if l > 0 then self.x, self.y, self.z = self.x / l, self.y / l, self.z / l end end
function VT:GetNormalized() local v = V(self.x, self.y, self.z) v:Normalize() return v end
function VT:IsZero() return self.x == 0 and self.y == 0 and self.z == 0 end
V = ffi.metatype("struct kh2_vec", VT)
X.V = function(x, y, z) return V(x or 0, y or 0, z or 0) end

local IN = { ATTACK = 1, JUMP = 2, DUCK = 4, USE = 32, ATTACK2 = 2048, RELOAD = 8192, ALT1 = 16384, SPEED = 131072, WALK = 262144, WEAPON1 = 1048576, WEAPON2 = 2097152,
	BULLRUSH = 4194304, GRENADE1 = 8388608, GRENADE2 = 16777216 }
X.IN = IN

local MODES = { MOVETYPE_NONE = 0, MOVETYPE_WALK = 2, MOVETYPE_STEP = 3, MOVETYPE_FLY = 4, MOVETYPE_FLYGRAVITY = 5, MOVETYPE_VPHYSICS = 6, MOVETYPE_PUSH = 7, MOVETYPE_NOCLIP = 8, MOVETYPE_LADDER = 9,
	MOVETYPE_CUSTOM = 11, COLLISION_GROUP_DEBRIS = 1, COLLISION_GROUP_DEBRIS_TRIGGER = 2, COLLISION_GROUP_WEAPON = 11, COLLISION_GROUP_PLAYER_MOVEMENT = 8, OBS_MODE_NONE = 0,
	FCVAR_REPLICATED = 8192, FCVAR_ARCHIVE = 128, FCVAR_NONE = 0, FCVAR_USERINFO = 512, MASK_SOLID = 11, MASK_SOLID_BRUSHONLY = 16395, MASK_PLAYERSOLID = 33636363, MASK_NPCSOLID_BRUSHONLY = 147467,
	SOLID_BSP = 1, SOLID_BBOX = 2, SOLID_VPHYSICS = 6, DMG_CLUB = 128, DMG_GENERIC = 0 }

local quiet
quiet = setmetatable({}, { __index = function() return quiet end, __call = function() return quiet end })

function X.new(o)
	local W = setmetatable({ server = o.server and true or false, cv = o.cv or {}, logs = {}, ents = {}, players = {}, boxes = {}, hooks = {}, n = 0, time = 0, dt = o.dt or f32(0.015),
		calls = {}, globals = {}, near = 0, missing = {}, change = {}, first = true }, { __index = X.M })
	local root = o.root or "addon/kh2sora/lua/"
	local env = {}
	W.env = env
	local function count(k) W.calls[k] = (W.calls[k] or 0) + 1 end
	setmetatable(env, { __index = function(_, k)
		local v = _G[k]
		if v == nil and type(k) == "string" and not W.missing[k] then W.missing[k] = true end
		return v
	end })
	env._G = env
	env.SERVER, env.CLIENT = W.server, not W.server
	for k, v in pairs(MODES) do env[k] = v end
	for k, v in pairs(IN) do env["IN_" .. k] = v end
	env.Vector = function(x, y, z) count("Vector") return V(x or 0, y or 0, z or 0) end
	env.Angle = function(p, y, r)
		return { p = p or 0, y = y or 0, r = r or 0, Forward = function(s) local a = math.rad(f32(s.y)) return V(math.cos(a), math.sin(a), 0) end }
	end
	env.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a or 255 } end
	env.bit = bit
	env.math = setmetatable({ Clamp = function(x, a, b) return math.min(math.max(x, a), b) end, Round = function(x, d) local m = 10 ^ (d or 0) return math.floor(x * m + 0.5) / m end },
		{ __index = math })
	env.NULL = { valid = false, IsValid = function() return false end, EntIndex = function() return 0 end }
	W.NULL = env.NULL
	env.IsValid = function(e) return e ~= nil and e ~= false and type(e) == "table" and e.valid == true end
	env.isnumber = function(v) return type(v) == "number" end
	env.isstring = function(v) return type(v) == "string" end
	local function convar(n)
		return { GetBool = function() count("ConVar") return (tonumber(W.cv[n]) or 0) ~= 0 end, GetInt = function() count("ConVar") return math.floor(tonumber(W.cv[n]) or 0) end,
			GetFloat = function() count("ConVar") return tonumber(W.cv[n]) or 0 end, GetString = function() count("ConVar") return tostring(W.cv[n] or "") end, GetName = function() return n end }
	end
	local made = {}
	env.GetConVar = function(n) if W.cv[n] == nil then return nil end made[n] = made[n] or convar(n) return made[n] end
	env.CreateConVar = function(n, d) if W.cv[n] == nil then W.cv[n] = tonumber(d) or d end return env.GetConVar(n) end
	env.CreateClientConVar = env.CreateConVar
	env.cvars = { AddChangeCallback = function(n, fn) W.change[n] = W.change[n] or {} table.insert(W.change[n], fn) end }
	env.hook = { Add = function(ev, name, fn) W.hooks[ev] = W.hooks[ev] or {} table.insert(W.hooks[ev], { name, fn }) end, Remove = function() end, Run = function() end, GetTable = function() return {} end }
	env.engine = { TickInterval = function() return W.dt end, TickCount = function() return W.n end }
	env.CurTime = function() return W.time end
	env.UnPredictedCurTime, env.RealTime, env.SysTime, env.FrameNumber = env.CurTime, env.CurTime, env.CurTime, function() return W.n end
	env.IsFirstTimePredicted = function() return W.first end
	env.LocalPlayer = function() return W.players[1] end
	local world = { valid = false, world = true, IsWorld = function() return true end, IsPlayer = function() return false end, IsNPC = function() return false end, IsNextBot = function() return false end,
		EntIndex = function() return 0 end, GetClass = function() return "worldspawn" end, IsValid = function() return false end }
	setmetatable(world, { __tostring = function() return "[0][worldspawn]" end })
	setmetatable(env.NULL, { __tostring = function() return "[NULL Entity]" end })
	W.world = world
	env.game = { GetWorld = function() return world end, SinglePlayer = function() return false end, MaxPlayers = function() return 32 end }
	env.util = setmetatable({ TraceHull = function(t) count("TraceHull") return W:trace(t, t.mins, t.maxs) end, PointContents = function(v) -- a player with water = 2 | 3 stands in it up to there
		for _, p in ipairs(W.players or { W.ply }) do if (p.water or 0) >= 2 and v.z - p.pos.z <= (p.water >= 3 and 64 or 36) then return 32 end end
		return 0
	end, TraceLine = function(t) if t.mask == 0x20000000 then return { Hit = false } end count("TraceLine") return W:trace(t, V(0, 0, 0), V(0, 0, 0)) end,
		AddNetworkString = function() return 0 end }, { __index = function() return quiet end })
	env.ents = setmetatable({ FindInSphere = function(c, r) count("FindInSphere") return W:sphere(c, r) end, FindInBox = function() count("FindInBox") return {} end,
		GetAll = function() count("ents.GetAll") local t = {} for _, e in ipairs(W.ents) do if e.valid then t[#t + 1] = e end end return t end,
		GetCount = function() local n = 0 for _, e in ipairs(W.ents) do if e.valid then n = n + 1 end end return n end }, { __index = function() return quiet end })
	env.player = { GetAll = function() count("player.GetAll") local t = {} for _, p in ipairs(W.players) do if p.valid then t[#t + 1] = p end end return t end }
	env.player.GetHumans, env.player.GetBots = env.player.GetAll, function() return {} end
	env.player_manager = { GetPlayerClass = function(p) count("GetPlayerClass") return p.class end, GetPlayerClasses = function() return {} end, RegisterClass = function() end }
	env.concommand, env.net, env.timer, env.scripted_ents, env.file = quiet, o.net or quiet, quiet, quiet, quiet
	env.SetGlobalBool = function(k, v) W.globals[k] = v end
	env.SetGlobal2String = env.SetGlobalBool
	env.GetGlobalBool = function(k, d) if W.globals[k] == nil then return d end return W.globals[k] end
	env.GetGlobal2String = env.GetGlobalBool
	env.Msg, env.MsgN, env.ErrorNoHalt = function() end, function() end, function(...) error(table.concat({ ... })) end

	-- the metatables: every engine method in one place, as FindMetaTable gives them
	local E, P = {}, {}
	W.E, W.P = E, P
	for _, ty in ipairs({ "Int", "Float", "Bool", "Vector", "Entity" }) do
		E["GetDT" .. ty] = function(s, i)
			count("GetDT")
			local v = s.dt[ty][i]
			if v == nil then
				if ty == "Bool" then return false elseif ty == "Vector" then return V(0, 0, 0) elseif ty == "Entity" then return env.NULL end
				return 0
			end
			if ty == "Vector" then return V(v.x, v.y, v.z) end
			if ty == "Entity" and not v.valid and not v.world then return env.NULL end
			return v
		end
		E["SetDT" .. ty] = function(s, i, v)
			count("SetDT")
			if ty == "Int" then assert(type(v) == "number" and v == math.floor(v), "an Int NetworkVar got " .. tostring(v)) v = tonumber(ffi.cast("int32_t", v))
			elseif ty == "Float" then assert(type(v) == "number", "a Float NetworkVar got " .. tostring(v)) v = f32(v)
			elseif ty == "Bool" then assert(type(v) == "boolean", "a Bool NetworkVar got " .. tostring(v))
			elseif ty == "Vector" then v = V(v.x, v.y, v.z) end
			s.dt[ty][i] = v
		end
	end
	for _, ty in ipairs({ "Int", "Float", "Bool", "String", "Entity", "Var" }) do
		E["GetNW2" .. ty] = function(s, k, d) count("GetNW2") local v = s.nw2[k] if v == nil then return d end return v end
		E["SetNW2" .. ty] = function(s, k, v) count("SetNW2") if ty == "Float" then v = f32(v) end s.nw2[k] = v end
	end
	E.GetNW2Entity = function(s, k, d) count("GetNW2") local v = s.nw2[k] if v == nil then return d or env.NULL end return v end
	E.IsValid = function(s) return s.valid end
	E.IsPlayer = function(s) count("IsPlayer") return s.kind == "player" end
	E.IsNPC = function(s) count("IsNPC") return s.kind == "npc" end
	E.IsNextBot = function(s) count("IsNextBot") return s.kind == "nextbot" end
	E.IsWorld, E.IsWeapon, E.IsScripted = function() return false end, function(s) return s.kind == "weapon" end, function(s) return s.scripted == true end
	E.IsVehicle = function(s) return s.kind == "vehicle" end
	E.IsRagdoll = function(s) return s.kind == "ragdoll" end
	E.EntIndex = function(s) return s.index end
	E.GetClass = function(s) count("GetClass") return s.classname end
	E.GetPos = function(s) count("GetPos") return V(s.pos.x, s.pos.y, s.pos.z) end
	E.GetNetworkOrigin = function(s) return V(s.pos.x, s.pos.y, s.pos.z) end
	E.SetPos = function(s, v) s.pos = V(v.x, v.y, v.z) end
	E.OBBMins, E.OBBMaxs = function(s) return V(s.mins.x, s.mins.y, s.mins.z) end, function(s) return V(s.maxs.x, s.maxs.y, s.maxs.z) end
	E.OBBCenter = function(s) return (s.mins + s.maxs) * 0.5 end
	E.LocalToWorld = function(s, v) return s.pos + v end
	E.WorldSpaceCenter = function(s) return s.pos + (s.mins + s.maxs) * 0.5 end
	E.WorldSpaceAABB = function(s) return s.pos + s.mins, s.pos + s.maxs end
	E.BoundingRadius = function(s) return f32((s.maxs - s.mins):Length() * 0.5) end -- (the engine's: half the diagonal, about the box's middle)
	E.Health, E.GetMaxHealth = function(s) return s.health end, function(s) return s.maxhealth end
	E.SetHealth = function(s, v) s.health = v end
	E.IsSolid = function(s) return s.solid ~= false end
	E.GetSolid = function(s) return s.solid == false and 0 or 2 end
	E.GetMoveType = function(s) return s.movetype end
	E.GetCollisionGroup = function(s) return s.group or 0 end
	E.GetVelocity = function(s) return s.vel or V(0, 0, 0) end
	E.GetParent, E.GetOwner = function() return env.NULL end, function(s) return s.owner or env.NULL end
	E.GetPhysicsObject = function() return env.NULL end
	E.GetGroundEntity = function(s) return s.ground or env.NULL end
	E.SetGroundEntity = function(s, e) s.ground = e end
	E.WaterLevel = function(s) return s.water or 0 end
	E.IsDormant = function() return false end
	E.IsOnFire = function() return false end
	E.LookupBone = function() return nil end
	E.GetTable = function(s) return s end
	E.GetHoldType = function(s) return s.hold or "melee2" end
	E.SetAngles, E.EmitSound, E.SetNoDraw = function() end, function() end, function() end
	E.Disposition = function(s, p) count("Disposition") return s.disp or 1 end
	P.Alive = function(s) return s.alive ~= false end
	P.InVehicle = function(s) return s.vehicle == true end
	P.IsDrivingEntity = function(s) return s.driving == true end
	P.OnGround = function(s) return s.pos.z <= 0.01 end
	P.GetHull = function(s) count("GetHull") return V(-16, -16, 0), V(16, 16, 72) end
	P.GetStepSize = function() return 18 end
	P.GetActiveWeapon = function(s) count("GetActiveWeapon") return s.weapon or env.NULL end
	P.GetWeapon = function() return env.NULL end
	P.GetObserverMode = function() return 0 end
	P.EyeAngles = function(s) return env.Angle(0, s.eye or 0, 0) end
	P.GetInfo = function(s, k) count("GetInfo") return s.info[k] or "" end
	P.IsBot = function(s) return s.bot == true end
	P.Nick, P.SteamID, P.UserID = function(s) return "p" .. s.index end, function(s) return "STEAM_" .. s.index end, function(s) return s.index end
	P.LagCompensation, P.IsSuperAdmin = function() end, function() return false end
	P.GetCurrentCommand = function(s) return { CommandNumber = function() return s.cmdn or 0 end, GetImpulse = function() return 0 end } end
	env.FindMetaTable = function(n) return n == "Entity" and E or n == "Player" and P or quiet end

	-- GMod's own accessors (includes/extensions/entity.lua): Set reads the old value for the notifies first
	local acc = {}
	for _, v in ipairs(NetVars.list()) do
		local ty, slot, name = v[1], v[2], v[3]
		local G, S = E["GetDT" .. ty], E["SetDT" .. ty]
		acc["Get" .. name] = function(s) count("Get()") return G(s, slot) end
		acc["Set" .. name] = function(s, x) count("Set()") G(s, slot) return S(s, slot, x) end
	end
	local function name(e) return "[" .. tostring(e.index) .. "][" .. tostring(e.classname) .. "]" end
	local pmeta = { __index = function(_, k) return acc[k] or P[k] or E[k] end, __tostring = name }
	local emeta = { __index = E, __tostring = name }

	local function add(e, kind)
		e.valid, e.kind = true, kind
		e.pos = V(e.pos[1] or 0, e.pos[2] or 0, e.pos[3] or 0)
		e.mins, e.maxs = e.mins and V(unpack(e.mins)) or V(-16, -16, 0), e.maxs and V(unpack(e.maxs)) or V(16, 16, 72)
		e.nw2, e.health, e.maxhealth = {}, e.health or 100, e.maxhealth or 100
		e.dt = { Int = {}, Float = {}, Bool = {}, Vector = {}, Entity = {} }
		e.index = e.index or #W.ents + 1
		W.ents[#W.ents + 1] = e
		if W.hooks.OnEntityCreated then W:run("OnEntityCreated", e) end
		return e
	end
	W.add = add
	function W:weapon(class, hold)
		return setmetatable(add({ pos = { 0, 0, 0 }, classname = class, hold = hold, movetype = 0, solid = false, scripted = true, index = 1000 + #W.ents }, "weapon"), emeta)
	end
	function W:player(e)
		e.classname, e.movetype, e.info = "player", 2, e.info or {}
		setmetatable(e, pmeta)
		e.index = #W.players + 1
		add(e, "player")
		e.class = "player_kh2sora"
		W.players[#W.players + 1] = e
		for _, v in ipairs(NetVars.reset_values()) do e["Set" .. v[1]](e, v[2]) end
		e.keyblade = W:weapon("weapon_kh2_keyblade", "melee2")
		e.weapon = e.keyblade
		return e
	end
	function W:npc(e) e.classname, e.movetype = "npc_zombie", 3 return setmetatable(add(e, e.kind or "npc"), emeta) end
	function W:prop(e) e.classname, e.movetype = "prop_physics", 6 return setmetatable(add(e, "prop"), emeta) end
	function W:boss(e)
		e.classname, e.movetype, e.kh2sora_boss, e.scripted = "kh2sora_boss", 4, true, true
		local b = setmetatable(add(e, "boss"), emeta)
		b.HULL_MIN, b.HULL_MAX = V(-16, -16, 0), V(16, 16, 72)
		b.GetBossName, b.GetBodyBits = function() return e.name or "roxas" end, function(s) return s.bits or 0 end
		return b
	end
	env.include = function(path)
		if path:find("/gen/", 1, true) then
			if type(o.gen) == "function" then return o.gen(path) end
			return (o.gen or {})[path]
		end
		if path == "kh2sora/zz_prof.lua" then return end
		local fn = assert(loadfile(root .. path))
		setfenv(fn, env)
		return fn()
	end
	local gen = function(path) return env.include(path) end
	local KH = {
		MOVE_VARS = NetVars.MOVE_VARS, NetVars = NetVars,
		Log = function(f, ...) W.logs[#W.logs + 1] = string.format(f, ...) end,
		IsSora = function(p) return env.IsValid(p) and p:IsPlayer() and env.player_manager.GetPlayerClass(p) == "player_kh2sora" end,
		-- as core/genload.lua: opts.mine is a client's word, a server gets nothing for it (tests/test_genload.lua)
		GenLoad = { when = function(_, rel, o, fn) local t = not (o and o.mine and env.SERVER) and gen(rel) or nil fn(t, t == nil and "missing" or nil) end,
			read = function(_, rel, o) local t = not (o and o.mine and env.SERVER) and gen(rel) or nil return t, t == nil and "missing" or nil end, main_mode = function() return true end },
		BossCanHit = function(p, e) return p.nw2.kh2sora_boss == e end, BossHolding = function(p) return p.held == true end, BossShove = function() return true end, HitKind = function(_, e) return e.kind == "npc" and "npc" or nil end,
		MagicStep = function(p, s) W.magic = (W.magic or 0) + (s.ev.cast_start and 1 or 0) end,
	}
	env.KH2Sora = KH
	W.K = KH
	for _, f in ipairs({ "sh_duel", "sh_soradown", "sh_target", "sh_weapons", "sh_abil", "sh_limit", "sh_keyblade", "sh_mapask", "sh_ledge", "sh_board", "sh_gesture", "sh_trinity", "sh_move", "sh_items" }) do
		local there = io.open(root .. "kh2sora/" .. f .. ".lua", "rb") -- (sh_mapask: the town's branch ; sh_board: the skateboard's)
		if there then there:close() env.include("kh2sora/" .. f .. ".lua") end
	end
	if W.server then
		for _, f in ipairs({ "sv_mp", "sv_drive", "sv_limit", "sv_trinity" }) do
			local there = io.open(root .. "kh2sora/" .. f .. ".lua", "rb")
			if there then there:close() env.include("kh2sora/" .. f .. ".lua") end
		end
		KH.CombatStep = function(p, a, b) W.sweeps = (W.sweeps or "") .. table.concat({ p.index, tostring(a.atk), tostring(a.gfr), tostring(b.atk or b.motion), tostring(b.gfr), ("%.17g"):format(b.yaw) }, ",") .. ";" end
	end
	return W
end

local M = {}
X.M = M
-- triangles sorted into upright squares ; the box against one: by the planes that can part them, over the time of the move
local CELL = 128
function M:ground(faces)
	local G = { }
	for _, f in ipairs(faces) do
		for k = 5, #f - 3, 3 do
			local t = { f[2], f[3], f[4], f[k], f[k + 1], f[k + 2], f[k + 3], f[k + 4], f[k + 5] }
			local ux, uy, uz, vx, vy, vz = t[4] - t[1], t[5] - t[2], t[6] - t[3], t[7] - t[1], t[8] - t[2], t[9] - t[3]
			local wx, wy, wz = vx - ux, vy - uy, vz - uz
			local ax = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }, { uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx } }
			for _, e in ipairs({ { ux, uy, uz }, { vx, vy, vz }, { wx, wy, wz } }) do ax[#ax + 1] = { 0, -e[3], e[2] } ax[#ax + 1] = { e[3], 0, -e[1] } ax[#ax + 1] = { -e[2], e[1], 0 } end
			t.ax = {}
			for _, a in ipairs(ax) do
				local l = math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3])
				if l > 1e-6 then
					local x, y, z = a[1] / l, a[2] / l, a[3] / l
					local p, q, r = x * t[1] + y * t[2] + z * t[3], x * t[4] + y * t[5] + z * t[6], x * t[7] + y * t[8] + z * t[9]
					t.ax[#t.ax + 1] = { x, y, z, math.min(p, q, r), math.max(p, q, r) }
				end
			end
			for i = math.floor(math.min(t[1], t[4], t[7]) / CELL), math.floor(math.max(t[1], t[4], t[7]) / CELL) do
				for j = math.floor(math.min(t[2], t[5], t[8]) / CELL), math.floor(math.max(t[2], t[5], t[8]) / CELL) do
					G[i * 4096 + j] = G[i * 4096 + j] or {}
					table.insert(G[i * 4096 + j], t)
				end
			end
		end
	end
	self.mesh = G
end
local function meets(t, cx, cy, cz, hx, hy, hz, d) -- -> the part of the way at which the box meets it, the way out x, y, z ; below 0: it starts in it
	local t0, t1, nx, ny, nz = -1e9, 1e9, 0, 0, 0
	for _, a in ipairs(t.ax) do
		local x, y, z = a[1], a[2], a[3]
		local r = math.abs(x) * hx + math.abs(y) * hy + math.abs(z) * hz
		local c, v = x * cx + y * cy + z * cz, x * d[1] + y * d[2] + z * d[3]
		local lo, hi = a[4] - r - c, a[5] + r - c
		if math.abs(v) < 1e-9 then
			if lo >= 0 or hi <= 0 then return nil end
		else
			local u, w, s = lo / v, hi / v, v > 0 and -1 or 1
			if u > w then u, w = w, u end
			if u > t0 then t0, nx, ny, nz = u, x * s, y * s, z * s end
			t1 = math.min(t1, w)
		end
		if t0 >= t1 then return nil end
	end
	if t1 <= 0 or t0 > 1 then return nil end
	return t0, nx, ny, nz
end
local round = 0
local function mesh(G, s, d, mins, maxs, best) -- -> as meets, the first of all
	round = round + 1
	local hx, hy, hz = (maxs.x - mins.x) / 2, (maxs.y - mins.y) / 2, (maxs.z - mins.z) / 2
	local cx, cy, cz, f, nx, ny, nz = s.x + mins.x + hx, s.y + mins.y + hy, s.z + mins.z + hz, nil, nil, nil, nil
	for i = math.floor((cx - hx + math.min(0, d[1])) / CELL), math.floor((cx + hx + math.max(0, d[1])) / CELL) do
		for j = math.floor((cy - hy + math.min(0, d[2])) / CELL), math.floor((cy + hy + math.max(0, d[2])) / CELL) do
			for _, t in ipairs(G[i * 4096 + j] or {}) do
				if t.round ~= round then
					t.round = round
					local a, x, y, z = meets(t, cx, cy, cz, hx, hy, hz, d)
					if a and a < best then best, f, nx, ny, nz = a, a, x, y, z end
				end
			end
		end
	end
	return f, nx, ny, nz
end
function M:run(ev, ...) for _, h in ipairs(self.hooks[ev] or {}) do local r = h[2](...) if r ~= nil then return r end end end

-- the sphere query: whose box it touches, in an order of its own
function M:sphere(c, r)
	local out = {}
	for i = #self.ents, 1, -1 do
		local e = self.ents[i]
		if e.valid then
			local dx = math.max(e.pos.x + e.mins.x - c.x, 0, c.x - e.pos.x - e.maxs.x)
			local dy = math.max(e.pos.y + e.mins.y - c.y, 0, c.y - e.pos.y - e.maxs.y)
			local dz = math.max(e.pos.z + e.mins.z - c.z, 0, c.z - e.pos.z - e.maxs.z)
			if dx * dx + dy * dy + dz * dz <= r * r then out[#out + 1] = e end
		end
	end
	return out
end

local function sweep(s, d, lo, hi) -- a point s going d against a box -> enter fraction, normal axis, sign | nil ; true = starts inside
	local t0, t1, ax, sg = -1e9, 1e9, nil, 0
	for i = 1, 3 do
		local a, v, l, h = s[i], d[i], lo[i], hi[i]
		if math.abs(v) < 1e-12 then
			if a <= l or a >= h then return nil end
		else
			local u, w = (l - a) / v, (h - a) / v
			local n = v > 0 and -1 or 1
			if u > w then u, w = w, u end
			if u > t0 then t0, ax, sg = u, i, n end
			t1 = math.min(t1, w)
		end
	end
	if t0 >= t1 or t1 <= 0 or t0 > 1 then return nil end
	return t0, ax, sg
end
function M:trace(t, mins, maxs)
	local s, e = t.start, t.endpos
	local d = { e.x - s.x, e.y - s.y, e.z - s.z }
	local from = { s.x, s.y, s.z }
	local best, n, ent, solid = 1, V(0, 0, 0), self.NULL, false
	local function box(lo, hi, who)
		local f, ax, sg = sweep(from, d, { lo.x - maxs.x, lo.y - maxs.y, lo.z - maxs.z }, { hi.x - mins.x, hi.y - mins.y, hi.z - mins.z })
		if not f then return end
		if f < 0 then solid, best, ent = true, 0, who return end
		if f < best and not solid then best, ent, n = f, who, V(ax == 1 and sg or 0, ax == 2 and sg or 0, ax == 3 and sg or 0) end
	end
	-- the floor (not over a hole), the boxes of the map, a ramp
	local hole = self.hole
	if not (hole and s.x > hole[1] and s.x < hole[2] and s.y > hole[3] and s.y < hole[4]) then box(V(-1e6, -1e6, -1e3), V(1e6, 1e6, 0), self.world) end
	for _, b in ipairs(self.boxes) do box(b[1], b[2], self.world) end
	for _, p in ipairs(self.ramps or {}) do -- { n, c, x0, x1, y0, y1 }: solid under the plane between these
		local k = p.n.x * (p.n.x > 0 and mins.x or maxs.x) + p.n.y * (p.n.y > 0 and mins.y or maxs.y) + p.n.z * mins.z
		local a, v = p.n.x * s.x + p.n.y * s.y + p.n.z * s.z + k - p.c, p.n.x * d[1] + p.n.y * d[2] + p.n.z * d[3]
		local f = v < 0 and a >= -1e-3 and math.max(a / -v, 0) or nil
		if f and f < best and not solid then
			local x, y = s.x + d[1] * f, s.y + d[2] * f
			if x > p.x0 and x < p.x1 and y > p.y0 and y < p.y1 then best, n, ent = f, V(p.n.x, p.n.y, p.n.z), self.world end
		end
	end
	if self.mesh then
		local f, x, y, z = mesh(self.mesh, s, d, mins, maxs, best)
		if f and f < 0 then solid, best, ent = true, 0, self.world elseif f and not solid then best, ent, n = f, self.world, V(x, y, z) end
	end
	if t.mask ~= MODES.MASK_SOLID_BRUSHONLY and t.mask ~= MODES.MASK_NPCSOLID_BRUSHONLY then
		local fl = t.filter
		for _, x in ipairs(self.ents) do
			if x.valid and x.solid ~= false then
				local skip = x == fl
				if type(fl) == "function" then skip = not fl(x) elseif type(fl) == "table" and fl.valid == nil then for _, q in ipairs(fl) do if q == x then skip = true end end end
				if not skip then box(x.pos + x.mins, x.pos + x.maxs, x) end
			end
		end
	end
	local len = math.sqrt(d[1] * d[1] + d[2] * d[2] + d[3] * d[3])
	local f = best
	if best < 1 and best > 0 and len > 0 then f = math.max(0, best - 0.03125 / len) end -- (Source stops 1/32 u before)
	f = f32(f)
	return { StartSolid = solid, AllSolid = solid, Fraction = f, Hit = solid or best < 1, HitPos = V(s.x + d[1] * f, s.y + d[2] * f, s.z + d[3] * f), HitNormal = n, Entity = ent, HitSky = false }
end

function M:cmd(p, c)
	c = c or {}
	p.cmdn = (p.cmdn or 0) + (c.again and 0 or 1)
	local keys, old = c.keys or 0, p.oldkeys or 0
	local ucmd = { GetButtons = function() return keys end, SetButtons = function(_, k) keys = k end, CommandNumber = function() return p.cmdn end,
		ClearMovement = function() c.fwd, c.side = 0, 0 end, SetImpulse = function() c.imp = 0 end, SetViewAngles = function() end, GetViewAngles = function() return self.env.Angle(0, 0, 0) end }
	for _, h in ipairs(self.hooks.StartCommand or {}) do if h[1] == "kh2sora_held" or h[1] == "kh2sora_bossscene" or h[1] == "kh2sora_board" or h[1] == "kh2sora_weapons_remap" then h[2](p, ucmd) end end
	self.lastKeys = keys
	local mv = { o = V(p.pos.x, p.pos.y, p.pos.z), v = V(0, 0, 0) }
	function mv:GetOrigin() return V(self.o.x, self.o.y, self.o.z) end
	function mv:SetOrigin(v) self.o = V(v.x, v.y, v.z) end
	function mv:SetVelocity(v) self.v = V(v.x, v.y, v.z) end
	function mv:GetForwardSpeed() return f32(c.fwd or 0) end
	function mv:GetVelocity() return p.vel or V(0, 0, 0) end
	function mv:GetSideSpeed() return f32(c.side or 0) end
	function mv:GetUpSpeed() return f32(c.up or 0) end
	function mv:SetUpSpeed() end
	function mv:GetAngles() return self.ang end
	function mv:GetMoveAngles() return self.ang end
	mv.ang = { p = 0, y = f32(c.yaw or 0), r = 0 }
	function mv:GetImpulseCommand() return c.imp or 0 end
	function mv:KeyDown(k) return bit.band(keys, k) ~= 0 end
	function mv:KeyPressed(k) return bit.band(keys, k) ~= 0 and bit.band(old, k) == 0 end
	for _, h in ipairs(self.hooks.Move) do if h[1] == "kh2sora_move" then p.handled = h[2](p, mv) end end
	p.pos, p.vel, p.oldkeys = mv.o, mv.v, keys
end
function M:tick()
	self.n = self.n + 1
	self.time = self.n * self.dt
	for _, h in ipairs(self.hooks.Tick or {}) do if h[1] ~= "kh2sora_move_post" then h[2]() end end
end

local function num(v) if v == math.floor(v) and math.abs(v) < 1e15 then return ("%d"):format(v) end return ("%.17g"):format(v) end
local LIST
function M:state(p)
	if not LIST then LIST = NetVars.list() end
	local t = { num(p.pos.x), num(p.pos.y), num(p.pos.z), num(p.vel.x), num(p.vel.y), num(p.vel.z), p.handled and 1 or 0, p.ground and p.ground.index or p.ground and "w" or "-" }
	for _, v in ipairs(LIST) do
		local x = p.dt[v[1]][v[2]]
		if v[1] == "Bool" then x = x and 1 or 0
		elseif v[1] == "Entity" then x = x and x.valid and x.index or 0
		elseif v[1] == "Vector" then x = x and num(x.x) .. "/" .. num(x.y) .. "/" .. num(x.z) or 0
		else x = num(x or 0) end
		t[#t + 1] = x
	end
	return table.concat(t, " ")
end
local function copyDt(dt)
	local t = {}
	for ty, l in pairs(dt) do t[ty] = {} for i, v in pairs(l) do t[ty][i] = ty == "Vector" and V(v.x, v.y, v.z) or v end end
	return t
end
function M:save(p) return { dt = copyDt(p.dt), pos = V(p.pos.x, p.pos.y, p.pos.z), old = p.oldkeys, n = p.cmdn } end
function M:restore(p, t) p.dt, p.pos, p.oldkeys, p.cmdn = copyDt(t.dt), V(t.pos.x, t.pos.y, t.pos.z), t.old, t.n end
return X
