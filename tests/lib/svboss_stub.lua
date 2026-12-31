-- The GMod stubs and helpers of tests/test_sv_boss*.lua: sv_boss.lua and entities/kh2sora_boss.lua loaded on them, two Soras p1 and p2 at the ring.
-- What stands here is one table, the environment of this file and of those tests: setfenv(1, require("lib.svboss_stub")). So a test may put a new value
-- into a name (logs = {}, now = now + 1) and the stubs see it. Every other name is GMod's, stubbed in _G for the addon's files.
local S = setmetatable({}, { __index = _G })
setfenv(1, S)

check = require("lib.check")
-- a player's NW2Float is kept in 32 bits: a server time comes back a little off, so nothing may ask whether it is the same one
local cell = require("ffi").new("float[1]")
function f32(v) cell[0] = v; return tonumber(cell[0]) end
Ring = require("lib.bossring") -- his places as every client gets them

logs, chat, g2, cmds, hooks, cbs, nets = {}, {}, {}, {}, {}, {}, {}
cv = {
	kh2sora_feature_bosses = "0", kh2sora_boss_admins = "0", kh2sora_boss_level = "49", kh2sora_sora_level = "50", kh2sora_sora_level_data = "99", kh2sora_power_boosts = "0", kh2sora_boss_difficulty = "1",
	kh2sora_boss_ring = "900", kh2sora_boss_max = "8", kh2sora_debug_boss = "1", kh2sora_debug_tools = "1", kh2sora_hp_scale = "1", kh2sora_feature_propoverlap = "1",
}
function cvar(n)
	return {
		GetBool = function() return tonumber(cv[n]) ~= nil and tonumber(cv[n]) ~= 0 end,
		GetInt = function() return math.floor(tonumber(cv[n]) or 0) end,
		GetFloat = function() return tonumber(cv[n]) or 0 end,
		GetString = function() return cv[n] end,
	}
end
_G.GetConVar = function(n) return cv[n] and cvar(n) or nil end
_G.SERVER, _G.CLIENT = true, false
_G.KH2Sora = { Say = function(p, l) p:ChatPrint(l) end, Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end }
_G.SetGlobal2String = function(k, v) g2[k] = v end
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
may = true -- what GMod's own rules say to "may he be hurt?" (sbox_godmode, another addon): PlayerShouldTakeDamage
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end, Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end, Run = function(ev) if ev == "PlayerShouldTakeDamage" then if may == "error" then error("a broken addon") end return may end end }
_G.cvars = { AddChangeCallback = function(n, fn) cbs[n] = fn end }
_G.game = { SinglePlayer = function() return false end }
_G.FrameTime = function() return 1 / 60 end
now = 0
_G.CurTime = function() return now end
_G.AddCSLuaFile = function() end
_G.EF_NOINTERP = 8
_G.EFL_FORCE_CHECK_TRANSMIT, _G.TRANSMIT_ALWAYS = 128, 0
_G.MASK_PLAYERSOLID, _G.MASK_SOLID_BRUSHONLY, _G.MOVETYPE_NONE, _G.SOLID_BBOX, _G.COLLISION_GROUP_NPC, _G.SIMPLE_USE, _G.DMG_SLASH = 1, 2, 0, 2, 9, 3, 4
_G.include = function(p) return assert(loadfile("addon/kh2sora/lua/" .. p))() end

V = {}
V.__index = V
function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
V.__unm = function(a) return Vector(-a.x, -a.y, -a.z) end
V.Dot = function(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
V.LengthSqr = function(a) return a.x * a.x + a.y * a.y + a.z * a.z end
V.Cross = function(a, b) return Vector(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) end
function V:DistToSqr(b) local d = self - b; return d.x * d.x + d.y * d.y + d.z * d.z end
_G.Vector = Vector
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
-- a flat floor at z 0 everywhere, nothing in the way
_G.util = {
	TraceLine = function(t)
		local hit = (t.start.z >= 0) ~= (t.endpos.z >= 0) or t.endpos.z == 0
		return { Hit = hit, StartSolid = false, HitPos = Vector(t.start.x, t.start.y, 0), HitNormal = Vector(0, 0, 1) }
	end,
	TraceHull = function(t)
		if t.start.z >= 0 and t.endpos.z < 0 then return { Hit = true, StartSolid = false, Fraction = t.start.z / (t.start.z - t.endpos.z), HitPos = Vector(t.endpos.x, t.endpos.y, 0), HitNormal = Vector(0, 0, 1) } end
		return { Hit = false, StartSolid = false, Fraction = 1, HitPos = t.endpos }
	end,
	AddNetworkString = function(n) nets[n] = true end,
}
sent, recv, inmsg = {}, {}, {}
_G.net = require("lib.netend_stub")({
	Start = function(n) sent[#sent + 1] = { name = n, lines = {}, u = {} } end,
	WriteUInt = function(v, bits) local m = sent[#sent]; m.w = m.w or {}; m.w[#m.w + 1] = v; m.n = v; m.u[#m.u + 1] = v; m.bits = m.bits or {}; m.bits[#m.u] = bits end,
	WriteFloat = function(v) local m = sent[#sent]; m.w[#m.w + 1] = v end, -- plan 5 Task 4 (m.w = every value in order)
	WriteBool = function(v) local m = sent[#sent]; m.w[#m.w + 1] = v end,
	WriteString = function(l) local m = sent[#sent]; m.lines[#m.lines + 1] = l end,
	Broadcast = function() sent[#sent].out = true end,
	Send = function(p) sent[#sent].to = p end, -- plan 3 Task 5
	Receive = function(n, fn) recv[n] = fn end,
	ReadUInt = function() return table.remove(inmsg, 1) end,
})
_G.NULL = { removed = true }

players = {}
function mkply(id, x, y, o)
	o = o or {}
	local p = { id = id, pos = Vector(x, y, 0), alive = true, sora = o.sora ~= false, admin = o.admin or false, hurt = {} }
	function p:UserID() return self.id end
	function p:EntIndex() return 40 + self.id end -- plan 5 Task 4
	function p:GetPos() return self.pos end
	function p:SetPos(v) self.pos = v end
	function p:Alive() return self.alive end
	function p:IsAdmin() return self.admin end
	function p:IsListenServerHost() return self.id == 1 end
	function p:IsPlayer() return true end
	function p:ChatPrint(s) chat[#chat + 1] = self.id .. ": " .. s end
	p.nw2 = {}
	function p:SetNW2Entity(k, v) self.nw2[k] = v end -- plan 3 Task 5
	function p:SetNW2Int(k, v) self.nw2[k] = v end -- plan 4 Task 7: the hold
	function p:SetNW2Float(k, v) self.nw2[k] = f32(v) end
	function p:SetNW2Bool(k, v) self.nw2[k] = v end
	function p:SetNW2String(k, v) self.nw2[k] = v end
	function p:SetNW2Vector(k, v) self.nw2[k] = v end
	function p:Ping() return self.ping or 0 end
	function p:IsBot() return false end
	function p:GetInfoNum(k, d) return self.info and self.info[k] or d end
	function p:GetNW2Int(k, d) local v = self.nw2[k] if v == nil then return d end return v end -- fix round 1 (M1)
	p.GetNW2String, p.GetNW2Float = p.GetNW2Int, p.GetNW2Int
	function p:GetEyeTrace() return { HitPos = Vector(0, 0, 0) } end
	function p:GetForward() return Vector(1, 0, 0) end
	function p:GetVelocity() return Vector(0, 0, 0) end
	function p:SetYaw(y) self.yaw = y end -- plan 4 Task 7b: his facing (NetworkVar Yaw) and eye
	function p:GetYaw() return self.yaw or 0 end
	function p:SetEyeAngles(a) self.eye = a end
	function p:EyeAngles() return self.eye or Angle(0, self.yaw or 0, 0) end
	function p:SetVelocity() end
	function p:WorldSpaceCenter() return self.pos + Vector(0, 0, 36) end
	function p:OBBMins() return Vector(-16, -16, 0) end
	function p:OBBMaxs() return Vector(16, 16, 72) end
	function p:TakeDamageInfo(d)
		self.hurt[#self.hurt + 1] = { dmg = d.dmg, att = d.att, bracket = KH2Sora.BossAtk and KH2Sora.BossAtk.ent == d.att }
	end
	players[#players + 1] = p
	return p
end
_G.player = {
	GetAll = function() return players end,
	GetHumans = function() return players end, -- human2 = players[2]
	GetBots = function() return {} end,
}
_G.Player = function(id) for _, p in ipairs(players) do if p.id == id then return p end end end
_G.DamageInfo = function()
	local d = {}
	function d:SetAttacker(a) self.att = a end
	function d:SetInflictor() end
	function d:SetDamageType() end
	function d:SetDamage(n) self.dmg = n end
	function d:SetDamagePosition() end
	return d
end
KH2Sora.IsSora = function(p) return p.sora end
KH2Sora.DownT0 = function(p) return p.nw2.kh2sora_down or 0 end -- sh_soradown.lua
KH2Sora.RingRadius = nil
do local F = require("kh2sora.core.bossfinish"); KH2Sora.BossScene = function(p) return F.held(p:GetNW2Float("kh2sora_finish", 0), now) end end -- (sh_move.lua's)

-- the entity: its own file, on a stub
_G.ENT = {}
assert(loadfile("addon/kh2sora/lua/entities/kh2sora_boss.lua"))()
ENT = _G.ENT
-- an enemy's: the boss's with its own file over it (ENT.Base), as GMod does it. tests/test_sv_mob.lua
_G.ENT = {}
for k, v in pairs(ENT) do _G.ENT[k] = v end
assert(loadfile("addon/kh2sora/lua/entities/kh2sora_mob.lua"))()
ENTS = { kh2sora_boss = ENT, kh2sora_mob = _G.ENT }
_G.ENT = ENT
made = {}
_G.ents = { Create = function(class)
	check.eq(ENTS[class] ~= nil, true, class)
	local e = { pos = Vector(), removed = false, class = class }
	for k, f in pairs(ENTS[class]) do e[k] = f end
	function e:SetPos(v) self.pos = v end
	function e:SetNW2Vector(k, v) self.nw2 = self.nw2 or {}; self.nw2[k] = v end
	function e:SetNW2Float(k, v) self.nw2 = self.nw2 or {}; self.nw2[k] = v end
	function e:GetPos() return self.pos end
	function e:SetModel(m) self.model = m end
	function e:SetAngles(a) self.ang = a end
	-- who is sent it: Source asks UpdateTransmitState when it spawns and when that flag is added, and keeps the answer. e.transmit
	function e:AddEFlags(n) if n == _G.EFL_FORCE_CHECK_TRANSMIT then self.transmit = self.UpdateTransmitState and self:UpdateTransmitState() end end
	function e:Spawn() self.spawned = true; self:AddEFlags(_G.EFL_FORCE_CHECK_TRANSMIT); self:Initialize() end
	function e:Remove() self.removed = true; for k, fn in pairs(hooks) do if k:find("^EntityRemoved/") then fn(self) end end end
	function e:NextThink() end
	for _, n in ipairs({ "SetMoveType", "SetSolid", "SetCollisionBounds", "SetCollisionGroup", "SetUseType" }) do e[n] = function() end end
	function e:SetNotSolid(b) self.notsolid = b end -- plan 3 Task 6: the finish body
	e.fx = {} -- plan 3 Task 7: effects on / off per tick
	function e:AddEffects(f) self.fx[#self.fx + 1] = "+" .. f end
	function e:RemoveEffects(f) self.fx[#self.fx + 1] = "-" .. f end
	local index = 101 + #made -- (each its own)
	function e:EntIndex() return index end
	-- plan 3 Task 3: the NetworkVars (a Set<name> call counts in e.sets[name])
	e.nw, e.sets = {}, {}
	function e:NetworkVar(_, _, n)
		self["Set" .. n] = function(s, v) s.nw[n] = v; s.sets[n] = (s.sets[n] or 0) + 1; if not s.spawned then s.born = s.born or {}; s.born[n] = v end end
		self["Get" .. n] = function(s) return s.nw[n] end
	end
	if e.SetupDataTables then e:SetupDataTables() end
	function e:OBBMins() return Vector(-16, -16, 0) end
	function e:OBBMaxs() return Vector(16, 16, 80) end
	made[#made + 1] = e
	return e
end }

function has(pat)
	for _, l in ipairs(logs) do if l:find(pat) then return l end end
	return nil
end
function think(e, n) for _ = 1, n do e:Think() end end
function BD_delta(a, b) return (b - a + 180) % 360 - 180 end -- plan 4 Task 8

assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
-- the tests below spawn as fast as they like: each request a few seconds after the last (Task 0 item 3's cooldown has
-- its own test at the end, with the raw command)
rawSpawn = cmds.kh2sora_boss_spawn
cmds.kh2sora_boss_spawn = function(...) now = now + 2; return rawSpawn(...) end

p1, p2 = mkply(1, 100, 0), mkply(2, -100, 0)

-- shared by the tests
function count(pat) local n = 0; for _, l in ipairs(logs) do if l:find(pat) then n = n + 1 end end; return n end
function run(e, n) for _ = 1, n do now = now + 1 / 60; e:Think() end end
function falls(p) p.alive = false; hooks["PlayerDeath/kh2sora_boss"](p) end
function back(p) p.alive = true; for k, f in pairs(hooks) do if k:find("^PlayerSpawn/") then f(p) end end end
function lin(n, per, yaw)
	local r = { x = {}, y = {}, z = {}, yaw = {} }
	for g = 0, n do r.x[g], r.y[g], r.z[g], r.yaw[g] = 0, 0, per * g, (yaw or 0) * g end
	return r
end
-- Anim fix 5: his place and his pose are of the same moment. Between two KH2 frames he is sent part of the way of the last
-- frame (never past it), and every stamp (pose record, warp, snap, effects, holds) is one frame later: what he is sent at a
-- tick is where KH2 had him at the time the pose clock shows then.
function rootBoss(name, track, motions)
	local A = require("lib.bdxasm")
	local BossTest = require("kh2sora.core.bosstest")
	local def = BossTest.def()
	def.name, def.label = name, name
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 0x80 })
	def.motions = motions or { [201] = { len = 3000, loop_top = 3000, root = track } }
	KH2Sora.BossRegister(name, def)
	p1.pos, p2.pos, p1.alive, p2.alive = Vector(100, 0, 0), Vector(-100, 0, 0), true, true
	logs = {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { name, "story" })
	local b = made[#made]
	check.eq(b.removed, false, table.concat(logs, " | "))
	return b, def
end
-- plan 4 Task 7b: the held fighter is placed where the script puts him (obj_reset_pos / obj_set_dir on the player, KH2's
-- clash at B_EX390.txt 15656-15671: the arena's centre, his own facing) and the boss is attached to him (16386 = the
-- player's matrix). The glue moves the REAL player there (SetPos after a hull sweep: never through a wall; his facing:
-- NetworkVar Yaw + eye yaw), only the held one; on release he stands on the floor, out of the boss's body.
-- Script: W8 = sysobj_player, capture 253 (30 GFR, range 13), reset_pos(W8, (0, 0, 0)), set_dir(W8, (0, 0, -1)),
-- attach(HIM, W8, 16386, 1, 0, 0)
function t7b_def(A, BossTest)
	local def = BossTest.def()
	def.name, def.label = "pl", "Place test"
	def.bdx = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main",
		{ "push.d.wp", 8 }, { "bnez", "wait" },
		{ "push.s", -1 }, { "pop.wp", 56 },
		{ "syscall", 1, 3 }, { "pop.wp", 8 },
		{ "push.s", 4 }, { "syscall", 0, 31 }, -- whiteout (4 frames)
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 },
		{ "push.d.wp", 8 }, { "push.wp", 32 }, { "syscall", 1, 153 },
		{ "push.d.wp", 8 }, { "push.wp", 48 }, { "syscall", 1, 79 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 16386 }, { "push", 1 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 18 },
		{ "push", 0x3038 }, { "pop.wp", 16 }, { "push.wp", 0 }, { "push.wp", 16 }, { "push.d.wp", 8 }, { "syscall", 1, 157 }, -- camera_start(HIM, "80", W8)
		{ "halt" }, { "push.s", 2 }, { "syscall", 0, 32 }, -- the next frame: whitein (2 frames)
		{ "halt" }, { "halt" }, { "push", 1 }, { "syscall", 1, 223 }, -- two later: camera_cancel(1)
		"wait", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.captures = { [253] = { len = 30, loop_top = 30, rg = { { 13, 0, -1, {} } } } }
	return def
end

return S
