-- The real Move hook (sh_move.lua), with sv_combat.lua and sv_shots.lua on the server, under GMod stubs: a flat floor at z = 0, walls
-- and boxes from a list, players with every NetworkVar of core/netvars.lua. local W = require("lib.move_stub").new{ server = bool, cv = {}, gen = {} }
--   W.player{ id = n } -> ply; W.tick({ [ply] = cmd }) one tick for each, cmd = { x, y, yaw, down = { [IN_*] = true } }
--   W.box{...} -> a target entity; W.logs; W.cv; W.snapshot(ply) -> { var = value }
-- One realm at a time lives in the globals: W.use() before switching back to another one.
local NetVars = require("kh2sora.core.netvars")
local genload = require("lib.genload_stub")
local S = {}

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
S.V = V
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return V(a.x * b, a.y * b, a.z * b)
end
VM.__unm = function(a) return V(-a.x, -a.y, -a.z) end
VM.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
function VM:Dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
function VM:Cross(b) return V(self.y * b.z - self.z * b.y, self.z * b.x - self.x * b.z, self.x * b.y - self.y * b.x) end
function VM:LengthSqr() return self:Dot(self) end
function VM:Length() return math.sqrt(self:Dot(self)) end
function VM:Length2DSqr() return self.x * self.x + self.y * self.y end
function VM:Length2D() return math.sqrt(self:Length2DSqr()) end
function VM:Normalize() local l = self:Length(); if l > 0 then self.x, self.y, self.z = self.x / l, self.y / l, self.z / l end end

local any
any = setmetatable({}, { __index = function() return any end, __call = function() return any end })

local BITS = { COLLISION_GROUP_DEBRIS = 1, COLLISION_GROUP_DEBRIS_TRIGGER = 2, COLLISION_GROUP_WEAPON = 11, IN_ATTACK = 1, IN_JUMP = 2, IN_ATTACK2 = 2048, IN_SPEED = 131072, IN_WEAPON1 = 1048576, IN_WEAPON2 = 2097152,
	IN_BULLRUSH = 4194304, IN_ALT1 = 16384, MOVETYPE_WALK = 2, MOVETYPE_LADDER = 9, MOVETYPE_VPHYSICS = 6, MOVETYPE_PUSH = 7, MOVETYPE_NONE = 0, MOVETYPE_STEP = 3,
	FCVAR_REPLICATED = 0, FCVAR_NONE = 0, DMG_CLUB = 128, DMG_GENERIC = 0, SOLID_BSP = 1, SOLID_VPHYSICS = 6, MASK_SOLID = 12, MASK_SOLID_BRUSHONLY = 11, MASK_PLAYERSOLID = 33,
	COLLISION_GROUP_PLAYER_MOVEMENT = 8 }
local DEFAULT = { kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1, kh2sora_feature_roll = 1, kh2sora_feature_hurt = 1,
	kh2sora_roll_level = 3, kh2sora_feature_guard = 1, kh2sora_feature_chaintime = 1, kh2sora_feature_drive = 1, kh2sora_hp_scale = 1,
	kh2sora_feature_airfinish = 1, kh2sora_wisdom_level = 1, kh2sora_valor_level = 1, kh2sora_master_level = 1 }

-- a swept box against the world: the floor, W.walls { {axis = "x", at = u} } (solid past it), W.holeX (no floor past it), W.slopes (planes)
local function trace(W, s, e, mins, maxs)
	local f, n, d = 1, V(0, 0, 0), e - s
	local function plane(at, from, v, normal)
		if v < 0 and from >= at - 1e-6 and from + v < at - 1e-6 then
			local t = math.max(0, (at - from) / v)
			if t < f then f, n = t, normal end
		end
	end
	local hole = W.holeX and s.x > W.holeX and e.x > W.holeX
	if not hole then plane(0, s.z + mins.z, d.z, V(0, 0, 1)) end
	for _, p in ipairs(W.slopes or {}) do -- { n = unit normal, c = its points' n . p }: solid behind it; stops 1/32 u before it, as Source
		local k = p.n:Dot(V(p.n.x > 0 and mins.x or maxs.x, p.n.y > 0 and mins.y or maxs.y, p.n.z > 0 and mins.z or maxs.z))
		plane(p.c + 1 / 32, p.n:Dot(s) + k, p.n:Dot(d), p.n)
	end
	if W.ceilZ then plane(-W.ceilZ, -(s.z + maxs.z), -d.z, V(0, 0, -1)) end
	if W.wallX then plane(-W.wallX, -(s.x + maxs.x), -d.x, V(-1, 0, 0)) end
	local start = (not hole and s.z + mins.z < -1e-3) or (W.wallX and s.x + maxs.x > W.wallX + 1e-3) or false
	return { Hit = f < 1 or start, Fraction = f, HitPos = s + d * f, HitNormal = n, StartSolid = start, AllSolid = start, Entity = nil }
end

-- a line against the boxes of W.ents its filter takes (W.traces counts the lines)
local function lineEnts(W, t, tr)
	W.traces = (W.traces or 0) + 1
	if type(t.filter) ~= "function" then return tr end
	local s, d = t.start, t.endpos - t.start
	for _, e in ipairs(W.ents) do
		if e.valid and t.filter(e) then
			local mn, mx = e:WorldSpaceAABB()
			local t0, t1 = 0, 1
			for _, k in ipairs({ "x", "y", "z" }) do
				if math.abs(d[k]) < 1e-9 then
					if s[k] < mn[k] or s[k] > mx[k] then t0, t1 = 1, 0 end
				else
					local a, b = (mn[k] - s[k]) / d[k], (mx[k] - s[k]) / d[k]
					t0, t1 = math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
				end
			end
			if t0 <= t1 and t0 < tr.Fraction then
				tr = { Hit = true, Fraction = t0, HitPos = s + d * t0, HitNormal = V(), StartSolid = t0 == 0, AllSolid = false, Entity = e }
			end
		end
	end
	return tr
end

function S.new(o)
	local W = { cv = setmetatable(o.cv or {}, { __index = DEFAULT }), logs = {}, ents = {}, players = {}, hooks = {}, changes = {}, globals = {},
		tickn = 1000, walls = {}, gen = o.gen or {}, errors = 0 }
	local function convar(n)
		return { GetBool = function() return (tonumber(W.cv[n]) or 0) ~= 0 end, GetInt = function() return math.floor(tonumber(W.cv[n]) or 0) end,
			GetFloat = function() return tonumber(W.cv[n]) or 0 end, GetString = function() return tostring(W.cv[n] or "") end }
	end
	local NULL = { valid = false }
	local KH = {
		Log = function(fmt, ...) W.logs[#W.logs + 1] = string.format(fmt, ...) end,
		IsSora = function(p) return p.sora == true end, AbilSet = function() return {} end, AbilBOn = function() return false end, AbilCOn = function() return false end,
		RollLevel = function(p) return (p and p.rollLevel) or 3 end, GrowthOn = function() return true end, HasKeyblade = function(p) return p.weapon ~= "gun" end, ComboWeapon = function() return false end, LockWeapon = function() return true end,
		WeaponKind = function(p) return p.weapon == "gun" and "gun" or "keyblade" end, EdgeAhead = function() return false end,
		IsHostile = function() return true end, IsDead = function(e) return e.dead == true end, IsFriendly = function(_, e) return e.friend == true end,
		DuelCanHit = function(p, e) return W.duel == e or W.duel == p end, DuelHitBegin = function() end, DuelHitEnd = function() end,
		ReactStart = function(_, e, kind, plan) W.react = { ent = e, kind = kind, plan = plan }; return "test" end,
		MOVE_VARS = NetVars.MOVE_VARS,
		AnimPick = require("kh2sora.core.animpick"), -- sh_anim.lua sets it in both realms
	}
	local M, Units = require("kh2sora.core.movemath"), require("kh2sora.core.units")
	KH.TargetSora = function(pos) return M.from_gmod(pos.x, pos.y, pos.z) end
	KH.TargetCands = function(ply)
		local list, byId = {}, {}
		for _, e in ipairs(W.ents) do
			if e ~= ply and not e.dead and not e.friend and e.valid then
				local k = M.from_gmod(e.pos.x, e.pos.y, e.pos.z + 36)
				list[#list + 1] = { id = e.id, x = k.x, y = k.y, z = k.z, r = Units.u_to_khcm(16), h = Units.u_to_khcm(36), alive = true,
					kind = e.kind or "npc", ent = e }
				byId[e.id] = e
			end
		end
		return list, byId
	end
	KH.TargetAim = function(c, s)
		local dx, dz = c.x - s.x, c.z - s.z
		return { dx = dx, dz = dz, dist = math.sqrt(dx * dx + dz * dz), dy = 0, radius = c.r }
	end

	function W.use()
		for k, v in pairs(BITS) do _G[k] = v end
		_G.SERVER, _G.CLIENT = o.server, not o.server
		_G.Vector, _G.NULL, _G.Angle, _G.FindMetaTable = V, NULL, any, function() return {} end
		_G.GetConVar, _G.CreateConVar, _G.CreateClientConVar = convar, convar, convar
		_G.SetGlobalBool = function(k, v) W.globals[k] = v end
		_G.GetGlobalBool = function(k, d) local v = W.globals[k]; if v == nil then return d end return v end
		_G.hook = { Add = function(ev, name, fn) W.hooks[ev .. "/" .. name] = fn end }
		_G.cvars = { AddChangeCallback = function(n, fn) W.changes[n] = fn end }
		_G.concommand, _G.net, _G.timer = any, any, any
		W.sents = W.sents or {}
		_G.scripted_ents = { Register = function(t, n) W.sents[n] = t end }
		_G.IsValid = function(e) return e ~= nil and e ~= false and e ~= any and e.valid == true end
		_G.IsFirstTimePredicted = function() return true end
		_G.engine = { TickInterval = function() return o.interval or 0.015 end, TickCount = function() return W.tickn end }
		_G.CurTime = function() return W.tickn * (o.interval or 0.015) end
		_G.SysTime = os.clock
		_G.math.Clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
		_G.util = { TraceHull = function(t) return trace(W, t.start, t.endpos, t.mins, t.maxs) end,
			PointContents = function(v) return W.water and W.water(v) and 32 or 0 end,
			TraceLine = function(t) if t.mask == 0x20000000 then return { Hit = false } end return lineEnts(W, t, trace(W, t.start, t.endpos, V(), V())) end, IsValidModel = function() return false end }
		_G.ents = { FindInSphere = function(c, r)
			local out = {}
			W.finds = (W.finds or 0) + 1
			for _, e in ipairs(W.ents) do
				if e.valid and (e.pos + V(0, 0, 36) - c):Length() <= r + 40 + (e.hy or 0) then out[#out + 1] = e end
			end
			return out
		end, FindInBox = function() return W.things or {} end, -- what is at his place, for sh_move.lua's moverNear
			Create = function() return { valid = true, Spawn = function() end, Fire = function() end } end }
		_G.game = { GetWorld = function() return any end }
		_G.player = { GetAll = function() return W.players end }
		_G.LocalPlayer = function() return W.players[1] end
		_G.DamageInfo = function()
			local d = {}
			for _, k in ipairs({ "Attacker", "Inflictor", "DamageType", "Damage", "DamageForce", "DamagePosition" }) do
				d["Set" .. k] = function(s, v) s[k] = v end
				d["Get" .. k] = function(s) return s[k] end
			end
			return d
		end
		_G.file = { Exists = function(p) return W.gen[(p:gsub("^lua/", ""))] ~= nil end, Read = function() return nil end }
		_G.include = function(p)
			if p:find("/gen/", 1, true) then return W.gen[p] end
			return require((p:gsub("%.lua$", ""):gsub("/", ".")))
		end
		_G.KH2Sora = KH
	end
	W.KH = KH

	local function base(t)
		t.valid, t.ang = true, 0
		t.IsNPC = function(s) return s.kind == "npc" end
		t.IsNextBot, t.IsWorld, t.IsVehicle = function() return false end, function() return false end, function() return false end
		t.IsPlayer = function(s) return s.isply == true end
		t.IsBot = function() return false end
		t.Alive = function(s) return not s.dead end
		t.GetPos = function(s) return s.pos end
		t.EntIndex, t.UserID = function(s) return s.id end, function(s) return s.id end
		t.GetInfo = t.GetInfo or function() return "" end
		t.WorldSpaceCenter = function(s) return s.pos + V(0, 0, 36) end
		t.WorldSpaceAABB = function(s) return s.pos + V(-(s.hx or 16), -(s.hy or 16), 0), s.pos + V(s.hx or 16, s.hy or 16, 72) end
		t.GetSolid = function(s) return s.solid or 2 end
		t.GetMoveType = function(s) return s.mt or 3 end
		t.GetOwner, t.GetParent, t.GetPhysicsObject = function() return NULL end, function() return NULL end,
			function(s) return s.mt == 6 and { valid = true } or NULL end
		t.SetLagCompensated, t.LagCompensation, t.EmitSound = function() end, function() end, function() end
		t.GetClass = function() return "npc_test" end
		t.GetNW2Float, t.GetNW2Int = function(_, _, d) return d end, function(_, _, d) return d end -- magic: no MP, no MP Charge
		t.TakeDamageInfo = function(s, d)
			s.hits = s.hits or {}
			s.hits[#s.hits + 1] = { dmg = d.Damage, type = d.DamageType, by = d.Attacker, force = d.DamageForce }
			if s.block and KH.GuardCombo then KH.GuardCombo.blocked = "window"; s.combo = KH.GuardCombo end
			if s.on_hit then s:on_hit(d) end
		end
		W.ents[#W.ents + 1] = t
		return t
	end
	function W.box(t)
		t.kind = t.kind or "npc"
		t.id = t.id or (100 + #W.ents)
		return base(t)
	end
	function W.player(t)
		local nv = {}
		for _, v in ipairs(NetVars.list()) do
			local d = 0
			if v[1] == "Bool" then d = false elseif v[1] == "Vector" then d = V() elseif v[1] == "Entity" then d = NULL end
			nv[v[3]] = d
		end
		nv.KS_land_age = -1
		t.nv, t.sora, t.isply, t.kind, t.mt, t.pos, t.buttons = nv, true, true, "sora", 2, t.pos or V(), 0
		base(t)
		for k in pairs(nv) do
			t["Get" .. k] = function(s) return s.nv[k] end
			t["Set" .. k] = function(s, v) if type(v) == "table" and getmetatable(v) == VM then v = V(v.x, v.y, v.z) end s.nv[k] = v end
		end
		t.OnGround = function() return true end
		t.InVehicle, t.IsDrivingEntity, t.WaterLevel = function() return false end, function() return false end, function() return 0 end
		t.GetHull = function() return V(-16, -16, 0), V(16, 16, 72) end
		t.GetStepSize = function() return 18 end
		t.SetGroundEntity, t.GetGroundEntity = function() end, function() return any end
		t.GetCurrentCommand = function() return { CommandNumber = function() return W.tickn end } end
		t.GetActiveWeapon, t.GetWeapon = function() return NULL end, function() return NULL end
		t.Nick = function(s) return "p" .. s.id end
		W.players[#W.players + 1] = t
		return t
	end
	W.globals = {} -- (networked globals: one world is one realm)
	SetGlobal2String = function(k, v) W.globals[k] = v end
	GetGlobal2String = function(k, d) local v = W.globals[k] if v == nil then return d end return v end
	-- a command's buttons and stick as the StartCommand hooks see them (only those the tests need: W.start = { "<hook id>" .. })
	local function started(ply, c)
		if not W.start then return c end
		local bits, b = {}, 0
		for k, on in pairs(c.down or {}) do if on then bits[k], b = true, bit.bor(b, k) end end
		local o = { x = c.x, y = c.y, yaw = c.yaw, imp = c.imp }
		local cmd = { CommandNumber = function() return W.tickn end, GetButtons = function() return b end, SetButtons = function(_, v) b = v end,
			ClearMovement = function() o.x, o.y = 0, 0 end, SetImpulse = function(_, v) o.imp = v end, GetImpulse = function() return o.imp or 0 end }
		for _, id in ipairs(W.start) do W.hooks["StartCommand/" .. id](ply, cmd) end
		o.down = {}
		for k in pairs(bits) do o.down[k] = bit.band(b, k) ~= 0 end
		return o
	end
	function W.move(ply, c)
		c = started(ply, c or {})
		local now, old = c.down or {}, ply.old or {}
		local mv = { GetOrigin = function() return ply.pos end, SetOrigin = function(_, p) ply.pos = p end, SetVelocity = function() end,
			GetImpulseCommand = function() return 0 end,
			GetForwardSpeed = function() return (c.y or 0) * M.STICK_SCALE end, GetSideSpeed = function() return (c.x or 0) * M.STICK_SCALE end,
			KeyDown = function(_, b) return now[b] == true end, KeyPressed = function(_, b) return now[b] == true and not old[b] end,
			GetMoveAngles = function() return { y = c.yaw or 0 } end, GetImpulseCommand = function() return c.imp or 0 end }
		W.hooks["Move/kh2sora_move"](ply, mv)
		ply.old = now
		if W.hooks["FinishMove/kh2sora_combat"] then W.hooks["FinishMove/kh2sora_combat"](ply, mv) end
	end
	function W.tick(cmds)
		W.tickn = W.tickn + 1
		for _, p in ipairs(W.players) do
			if p.valid and cmds[p] then W.move(p, cmds[p]) end
		end
		if W.hooks["Tick/kh2sora_shots"] then W.hooks["Tick/kh2sora_shots"]() end
	end
	function W.snapshot(ply)
		local out = { x = ply.pos.x, y = ply.pos.y, z = ply.pos.z }
		for k, v in pairs(ply.nv) do
			if type(v) == "table" and getmetatable(v) == VM then
				out[k .. ".x"], out[k .. ".y"], out[k .. ".z"] = v.x, v.y, v.z
			elseif type(v) == "table" then
				out[k] = v.valid and v.id or 0
			else
				out[k] = v
			end
		end
		return out
	end
	function W.count(pat) local n = 0 for _, l in ipairs(W.logs) do if l:find(pat) then n = n + 1 end end return n end

	W.use()
	KH.GenLoad = genload({ realm = o.server and "server" or "client" })
	assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
	dofile("addon/kh2sora/lua/kh2sora/sh_move.lua")
	if o.server then
		dofile("addon/kh2sora/lua/kh2sora/sv_combat.lua")
		local shots = io.open("addon/kh2sora/lua/kh2sora/sv_shots.lua", "rb") -- Wisdom Form's: not in every tree
		if shots then shots:close() dofile("addon/kh2sora/lua/kh2sora/sv_shots.lua") end
	end
	return W
end

return S
