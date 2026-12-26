-- The catch driver (sv_react.lua) with sv_combat.lua's AttackLive, under small GMod stubs (no game). Master review round 3:
-- F1 an attacker whose commands stop, F2 a caught NPC killed by the next hit, F3 an NPC that was MOVETYPE_NONE before,
-- F4 a duel / PvP that ends mid-catch, F5 parented entities and players in vehicles.
local check = require("lib.check")

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return V(a.x * b, a.y * b, a.z * b)
end
function VM:Dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
function VM:LengthSqr() return self:Dot(self) end
function VM:Length2D() return math.sqrt(self.x * self.x + self.y * self.y) end
function VM:DistToSqr(b) return (self - b):LengthSqr() end
function VM:Normalize() local l = math.sqrt(self:LengthSqr()); self.x, self.y, self.z = self.x / l, self.y / l, self.z / l end

local hooks, off, logs = {}, {}, {}
local cv = { kh2sora_feature_combat = 1, kh2sora_pvp = 0, kh2sora_debug_combat = 1 }
local tick = 1000
local function convar(n)
	return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetFloat = function() return cv[n] or 0 end,
		GetInt = function() return cv[n] or 0 end, GetString = function() return tostring(cv[n] or "") end }
end
_G.SERVER, _G.CLIENT = true, false
_G.Vector = V
_G.FCVAR_NONE, _G.DMG_CLUB = 0, 128
_G.MOVETYPE_NONE, _G.MOVETYPE_STEP, _G.MOVETYPE_WALK, _G.MOVETYPE_VPHYSICS = 0, 3, 2, 6
_G.MASK_NPCSOLID, _G.MASK_PLAYERSOLID = 1, 2
_G.GetConVar, _G.CreateConVar = convar, function(n) return convar(n) end
_G.cvars = { AddChangeCallback = function(n, fn, id) off[id or n] = fn end }
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false and e.valid ~= false end
_G.engine = { TickCount = function() return tick end, TickInterval = function() return 1 / 60 end }
_G.CurTime = function() return -5 end -- FinishMove runs in the player's own time: the rule must not read it
_G.file = { Exists = function(p) return p == "kh2sora/gen/blade.lua" end }
_G.include = function(p)
	if p:find("/gen/", 1, true) then return {} end
	return require((p:gsub("%.lua$", ""):gsub("/", ".")))
end
-- the world: a floor at z = 0 (and a ceiling at z = ceil for a hull that reaches it)
local ceil = math.huge
local floorz, body = 0, nil -- body = { ent, x0, x1, z0, z1 }: an entity a hull can start inside
local later = {}
_G.timer = { Simple = function(_, fn) later[#later + 1] = fn end }
_G.util = { TraceHull = function(t)
	local s, e = t.start, t.endpos
	if s.z + (t.maxs and t.maxs.z or 0) > ceil then
		return { Hit = true, Fraction = 0, HitPos = s, HitNormal = V(0, 0, 0), StartSolid = true }
	end
	if body and t.maxs and s.x + t.maxs.x > body.x0 and s.x + t.mins.x < body.x1 and s.z + t.maxs.z > body.z0 and s.z + t.mins.z < body.z1 then
		local skip = false
		for _, o in ipairs(type(t.filter) == "table" and t.filter or {}) do skip = skip or o == body.ent end
		if not skip then return { Hit = true, Fraction = 0, HitPos = s, HitNormal = V(0, 0, 0), StartSolid = true, Entity = body.ent } end
	end
	local mz = (t.mins and t.mins.z or 0) - floorz
	s, e = s + V(0, 0, mz), e + V(0, 0, mz)
	if e.z < 0 and s.z >= 0 then
		local f = s.z / (s.z - e.z)
		return { Hit = true, Fraction = f, HitPos = s + (e - s) * f - V(0, 0, mz), HitNormal = V(0, 0, 1), StartSolid = false }
	end
	return { Hit = false, Fraction = 1, HitPos = e - V(0, 0, mz), HitNormal = V(0, 0, 0), StartSolid = false }
end }
util.TraceLine = function(t) return util.TraceHull({ start = t.start, endpos = t.endpos }) end
local duel = {}
_G.KH2Sora = {
	IsSora = function(e) return e.sora == true end,
	IsDead = function(e) return e.dead == true end,
	IsFriendly = function() return false end,
	DuelCanHit = function(_, e) return duel[e] == true end,
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	AnimPick = { mode_name = function(m) return m end },
}
_G.KH2Sora.GenLoad = { read = function(_, rel) return rel == "kh2sora/gen/blade.lua" and {} or nil end,
	when = function(_, rel, _, fn) fn(rel == "kh2sora/gen/blade.lua" and {} or nil, "server") end }
require("kh2sora.sh_mapask")
require("kh2sora.sv_combat")
require("kh2sora.sv_react")

local function ent(t)
	t.valid, t.nw = true, {}
	t.IsNPC = function(s) return s.npc == true end
	t.IsNextBot = function() return false end
	t.IsWorld = function() return false end
	t.IsPlayer = function(s) return s.player == true end
	t.Alive = function(s) return not s.dead end
	t.GetPos = function(s) return s.pos end
	t.SetPos = function(s, p) s.pos = p; s.sets = (s.sets or 0) + 1 end
	t.WorldSpaceCenter = function(s) return s.pos + V(0, 0, 36) end
	t.OBBMins = function() return V(-16, -16, 0) end
	t.OBBMaxs = function() return V(16, 16, 72) end
	t.GetMoveType = function(s) return s.mt end
	t.SetMoveType = function(s, m) s.mt = m end
	t.StopMoving = function() end
	t.SetNW2Bool = function(s, k, v) s.nw[k] = v end
	t.GetParent = function(s) return s.parent end
	t.InVehicle = function(s) return s.vehicle == true end
	t.GetSequence = function() return 0 end
	t.GetSequenceName = function() return "idle" end
	return t
end
local function sora()
	local s = ent({ sora = true, player = true, pos = V(0, 0, 0), mt = 2, mode = "attack", swing = 7, connected = false })
	s.GetStepPos = function(e) return e.pos end
	s.GetMode = function(e) return e.mode end
	s.GetKS_swing = function(e) return e.swing end
	s.SetKS_connected = function(e, v) e.connected = v end
	s.GetActiveWeapon = function() return nil end
	return s
end
local function npc(mt) return ent({ npc = true, pos = V(100, 0, 0), mt = mt or 3 }) end
local CATCH = { kind = "catch", lo = 150, hi = 250, swirl = 30 }
local DIR = V(1, 0, 0)
-- one command of the attacker's swing at gfr; then / else: one server tick
local function command(s, gfr)
	KH2Sora.CombatStep(s, { mode = "idle", swing = s.swing, gfr = gfr }, { mode = "idle", swing = s.swing, gfr = gfr })
	hooks["FinishMove/kh2sora_combat"](s)
end
local function ticks(n) for _ = 1, n do tick = tick + 1; hooks["Tick/kh2sora_react"]() end end
local function caught(s, e, kind, stop)
	command(s, 20)
	return KH2Sora.ReactStart(s, e, kind or "npc", CATCH, {}, DIR, { swing = s.swing, stop = stop or 80 })
end
local function clean() ticks(2000); cv.kh2sora_pvp = 0; duel = {}; logs = {} end

check.run("catch_holds_while_commands_come", function()
	local s, n = sora(), npc()
	check.eq(caught(s, n), "catch"); check.eq(n.mt, 0); check.eq(n.nw.kh2sora_held, true)
	for g = 21, 80 do command(s, g); ticks(1) end
	check.eq(n.mt, 0, "held to the window's last GFR")
	command(s, 81); ticks(400)
	check.eq(n.mt, 3, "then let go"); check.eq(n.nw.kh2sora_held, false)
	clean()
end)

check.run("catch_start_solid: out of another NPC, never through a door or a lift (review I1)", function()
	local function inside(e, x0, x1, z0, z1)
		local s, n = sora(), npc()
		s.pos, floorz = V(300, 0, -40), -1000
		body = { ent = e, x0 = x0, x1 = x1, z0 = z0, z1 = z1 }
		caught(s, n)
		for g = 21, 60 do command(s, g); ticks(1) end
		local p = n.pos
		body, floorz = nil, 0
		command(s, 81); clean()
		return p
	end
	local p = inside(ent({ npc = true, pos = V(100, 0, 0) }), 90, 120, 0, 72)
	check.eq(p.x > 110 or p.x < 90, true, "an NPC he overlaps does not hold him")
	p = inside(ent({ pos = V(110, 0, 0) }), 110, 114, 0, 100)
	check.eq(p.x, 100, "a closed door he touches"); check.eq(p.y, 0)
	p = inside(ent({ pos = V(0, 0, 0) }), -500, 500, -50, 0.5)
	check.eq(p.z, 0, "a lift floor 0.5 u inside him: he does not sink")
end)

check.run("F1_commands_stop", function()
	local s, n = sora(), npc()
	caught(s, n, "npc", 80) -- GFR 20 of 80: 60 GFR = 1 s are left
	ticks(55)
	local function ended() for _, l in ipairs(logs) do if l:find("REACT catch end", 1, true) then return true end end return false end
	check.eq(ended(), false, "a lagging attacker keeps him for the rest of the window")
	ticks(30)
	check.eq(ended(), true, "let go a moment after it (his connection is cut)")
	ticks(400); check.eq(n.mt, 3)
	clean()
end)

check.run("F2_killed_by_the_next_hit", function()
	local s, n = sora(), npc()
	caught(s, n); ticks(5)
	n.dead = true
	check.eq(KH2Sora.ReactStart(s, n, "npc", { kind = "push", power = 10 }, {}, DIR, { swing = 7, stop = 80 }), "killed")
	check.eq(n.mt, 3, "its own movetype again"); check.eq(n.nw.kh2sora_held, false)
	clean()
end)

check.run("F3_movetype_none_before", function()
	local s, n = sora(), npc(0)
	s.pos = V(0, 0, 400) -- drawn up into the air
	caught(s, n)
	for g = 21, 80 do command(s, g); ticks(1) end
	check.eq(n.pos.z > 100, true, "up in the air")
	command(s, 81)
	ticks(3); check.eq(n.pos.z > 50, true, "a fall, not a jump to the floor")
	ticks(600)
	check.near(n.pos.z, 0, 1, "down on the floor"); check.eq(n.mt, 0); check.eq(n.nw.kh2sora_held, false)
	-- a blow that replaces the catch up there: the same
	n = npc(0); s.swing = 8; caught(s, n)
	for g = 21, 60 do command(s, g); ticks(1) end
	KH2Sora.ReactStart(s, n, "npc", { kind = "blow", up = 5, out = 2 }, {}, DIR, { swing = 8, stop = 80 })
	ticks(900); check.near(n.pos.z, 0, 1)
	-- one that was never caught keeps the old rule: its blow ends at the height it began
	n = npc(0); n.pos = V(100, 0, 300)
	KH2Sora.ReactStart(s, n, "npc", { kind = "blow", up = 5, out = 2 }, {}, DIR, { swing = 8, stop = 80 })
	ticks(900); check.eq(n.pos.z > 250, true)
	clean()
end)

check.run("F3_feature_off", function()
	local s, n = sora(), npc(0)
	s.pos = V(0, 0, 400); caught(s, n)
	for g = 21, 60 do command(s, g); ticks(1) end
	off.kh2sora_react(nil, nil, "0")
	check.near(n.pos.z, 0, 1e-6); check.eq(n.nw.kh2sora_held, false)
	clean()
end)

check.run("F4_consent_ends_mid_catch", function()
	for _, how in ipairs({ "pvp", "duel" }) do
		local s = sora()
		local p = ent({ player = true, sora = false, pos = V(100, 0, 0), mt = 2 })
		if how == "pvp" then cv.kh2sora_pvp = 1 else duel[p] = true end
		check.eq(caught(s, p, "player"), "catch")
		ticks(10); local n = p.sets
		check.eq((n or 0) > 0, true)
		cv.kh2sora_pvp = 0; duel = {}
		ticks(10)
		check.eq(p.sets, n, how .. " over: he is free at once")
		clean()
	end
end)

check.run("F5_parented_and_vehicles", function()
	local s = sora()
	cv.kh2sora_pvp = 1
	local n = npc(); n.parent = ent({ pos = V(0, 0, 0) })
	check.eq(caught(s, n), "none"); check.eq(n.mt, 3); ticks(10); check.eq(n.sets, nil)
	local p = ent({ player = true, pos = V(100, 0, 0), mt = 2, vehicle = true })
	check.eq(caught(s, p, "player"), "none"); ticks(10); check.eq(p.sets, nil)
	local woke = 0
	local prop = ent({ pos = V(50, 0, 0), mt = 6, parent = n })
	prop.GetPhysicsObject = function() return { Wake = function() woke = woke + 1 end, AddVelocity = function() woke = woke + 1 end } end
	check.eq(caught(s, prop, "prop"), "none"); check.eq(woke, 0)
	prop.parent = nil
	check.eq(caught(s, prop, "prop"), "catch"); check.eq(woke, 2)
	-- he gets in / is parented mid-catch
	p.vehicle = false
	check.eq(caught(s, p, "player"), "catch"); ticks(6)
	p.vehicle = true; local k = p.sets; ticks(10); check.eq(p.sets, k)
	clean()
end)

local function gunner()
	local g = ent({ player = true, pos = V(300, 0, 0), mt = 2, gun = "weapon_physgun" })
	g.GetActiveWeapon = function(s) return s.gun and { GetClass = function() return s.gun end } or nil end
	return g
end
local function pick(g, n) hooks["OnPhysgunPickup/kh2sora_react"](g, n) end
local function drop(g, n)
	hooks["PhysgunDrop/kh2sora_react"](g, n)
	for _, fn in ipairs(later) do fn() end
	later = {}
end

check.run("physgun_held_is_not_caught", function()
	local s, n, g = sora(), npc(), gunner()
	pick(g, n)
	check.eq(caught(s, n), "none"); check.eq(n.mt, 3); ticks(10); check.eq(n.sets, nil)
	drop(g, n)
	check.eq(caught(s, n), "catch", "put down: caught again")
	clean()
	-- a holder that is gone, dead or has another weapon out holds nothing (a drop that was never told)
	for _, how in ipairs({ "valid", "dead", "gun" }) do
		n, g = npc(), gunner(); pick(g, n)
		if how == "valid" then g.valid = false elseif how == "dead" then g.dead = true else g.gun = "weapon_crowbar" end
		check.eq(caught(s, n), "catch", how); clean()
	end
end)

check.run("physgun_pickup_in_mid_catch", function()
	local s, n, g = sora(), npc(), gunner()
	caught(s, n); ticks(10)
	check.eq(n.mt, 0)
	local k = n.sets
	pick(g, n)
	check.eq(n.mt, 3, "at once"); check.eq(n.nw.kh2sora_held, false)
	command(s, 30); ticks(10); check.eq(n.sets, k, "the catch does not move it")
	check.eq(KH2Sora.ReactStart(s, n, "npc", CATCH, {}, DIR, { swing = 7, stop = 80 }), "none", "nor the spin's next hit")
	n.mt = 0 -- the gun gives back the movetype it found at the pickup
	drop(g, n)
	check.eq(n.mt, 3, "the movetype from before the catch")
	-- frozen with the gun: that is wanted, it stays
	caught(s, n); ticks(5); pick(g, n); n.mt = 0
	hooks["OnPhysgunFreeze/kh2sora_react"]({}, {}, n, g)
	drop(g, n); check.eq(n.mt, 0)
	-- one that was not caught is left alone
	n = npc(); pick(g, n); n.mt = 0; drop(g, n); check.eq(n.mt, 0)
	clean()
end)

check.run("not_standing_movetype_none_stays", function()
	local s, n = sora(), npc(0)
	n.pos = V(100, 0, 60)
	check.eq(caught(s, n), "none"); ticks(60)
	check.eq(n.sets, nil, "frozen in the air: it stays there"); check.eq(n.mt, 0); check.eq(n.nw.kh2sora_held, nil)
	-- a ceiling turret: its hull touches the ceiling
	ceil = 200
	n.pos = V(100, 0, 150); n.OBBMaxs = function() return V(16, 16, 51) end
	check.eq(caught(s, n), "none"); check.eq(n.sets, nil)
	ceil = math.huge
	-- on the ground (a hair above or in it): caught as before, and again by the next hit up in the air
	for _, z in ipairs({ 0, 0.5 }) do
		n = npc(0); n.pos = V(100, 0, z); s.pos = V(0, 0, 400)
		check.eq(caught(s, n), "catch")
		for f = 21, 60 do command(s, f); ticks(1) end
		check.eq(n.pos.z > 50, true)
		check.eq(KH2Sora.ReactStart(s, n, "npc", CATCH, {}, DIR, { swing = 7, stop = 80 }), "catch")
		ticks(900); check.near(n.pos.z, 0, 1)
	end
	-- a push moves the one in the air as before, and it is still not caught then
	n = npc(0); n.pos = V(100, 0, 60); s.pos = V(0, 0, 0)
	check.eq(KH2Sora.ReactStart(s, n, "npc", { kind = "push", power = 40 }, {}, DIR, { swing = 7, stop = 80 }), "push")
	ticks(2); check.eq(caught(s, n), "none"); ticks(200); check.eq(n.pos.z > 50, true)
	clean()
end)

-- a game saved while a reaction holds an NPC (MOVETYPE_NONE): the engine saves that move type and the entity's Lua table, not the driver
local function run_later() local l = later; later = {}; for _, fn in ipairs(l) do fn() end end
local function load(n, by) -- the loaded game: the same table and move type on a new entity, no driver
	local e = npc(n.mt)
	for k, v in pairs(n) do
		if type(k) == "string" and k:find("^kh2sora_") then e[k] = v end
	end
	e.pos = n.pos
	_G.ents = { GetAll = function() return { e, ent({ pos = V(0, 0, 0), mt = 6 }) } end }
	hooks[(by or "Restored") .. "/kh2sora_react"]()
	check.eq(e.sets, nil, "not before the other entities are whole"); check.eq(e.mt, n.mt)
	run_later()
	return e
end
check.run("saved_in_mid_hold: push, blow and catch give the move type back after a load", function()
	for _, plan in ipairs({ { kind = "push", power = 40 }, { kind = "blow", up = 20, out = 5 }, CATCH }) do
		local s, n = sora(), npc()
		command(s, 20)
		KH2Sora.ReactStart(s, n, "npc", plan, {}, DIR, { swing = 7, stop = 80 }); ticks(3)
		check.eq(n.mt, 0, plan.kind)
		local e = load(n)
		check.eq(e.mt, 3, plan.kind); check.eq(e.nw.kh2sora_held, false)
		load(e); check.eq(e.mt, 3, "once")
		check.eq(n.mt, 0, "the running game is not touched")
		check.eq(load(n, "InitPostEntity").mt, 3, "a map change that carries him over: no Restored there")
		hooks["Restored/kh2sora_react"](); run_later(); clean()
		local later_on = load(n)
		check.eq(later_on.nw.kh2sora_held, nil, "over before the save: nothing to give back")
	end
end)
check.run("saved_in_mid_hold: one that never moved by itself", function()
	local s, n = sora(), npc(0)
	s.pos = V(0, 0, 400)
	caught(s, n)
	for g = 21, 60 do command(s, g); ticks(1) end
	check.eq(n.pos.z > 50, true)
	local e = load(n)
	check.eq(e.mt, 0); check.near(e.pos.z, 0, 1e-6, "nothing else would bring it down")
	clean()
	e = load(npc(0)); check.eq(e.mt, 0); check.eq(e.nw.kh2sora_held, nil, "frozen by somebody else: never ours")
	-- a reaction that runs right now is not ended by the hook
	n = npc(); caught(s, n)
	_G.ents = { GetAll = function() return { n } end }
	hooks["Restored/kh2sora_react"](); run_later()
	check.eq(n.mt, 0); clean()
	check.eq(n.mt, 3)
	-- somebody gave it another move type since the save: that one stays
	n = npc(); caught(s, n); n.mt = 8
	e = load(n)
	check.eq(e.mt, 8); check.eq(e.kh2sora_holdmt, nil); check.eq(e.nw.kh2sora_held, false); clean()
end)
check.run("physgun: a record saved by the older code (no list of holders)", function()
	local s, n, a = sora(), npc(), gunner()
	n.kh2sora_phys = { ply = a, mt = 3 }
	check.eq(caught(s, n), "catch"); ticks(3)
	n.kh2sora_phys = { ply = a, mt = 3 }
	pick(a, n); check.eq(n.kh2sora_phys.by[a], true)
	drop(a, n); check.eq(n.mt, 3)
	n.kh2sora_phys = { ply = a, mt = 3 }
	hooks["PhysgunDrop/kh2sora_react"](a, n); run_later(); clean()
end)

check.run("physgun: two players on one NPC out of a catch", function()
	local function taken()
		local s, n, a, b = sora(), npc(), gunner(), gunner()
		caught(s, n); ticks(5)
		pick(a, n); pick(b, n)
		n.mt = 0 -- (what both found or set)
		return n, a, b, s
	end
	local n, a, b, s = taken()
	drop(a, n); check.eq(n.mt, 0, "the other one still has it"); check.eq(KH2Sora.ReactStart(s, n, "npc", CATCH, {}, DIR, { swing = 7, stop = 80 }), "none")
	drop(b, n); check.eq(n.mt, 3, "first in, first out")
	n, a, b = taken()
	drop(b, n); check.eq(n.mt, 0); drop(a, n); check.eq(n.mt, 3, "last in, first out")
	n, a, b = taken()
	a.valid = false -- left without a drop
	drop(b, n); check.eq(n.mt, 3)
	n, a, b = taken()
	b.gun = "weapon_crowbar" -- changed weapon, no drop told
	drop(a, n); check.eq(n.mt, 3)
	n, a, b = taken()
	hooks["OnPhysgunFreeze/kh2sora_react"]({}, {}, n, b)
	drop(b, n); drop(a, n); check.eq(n.mt, 0, "frozen on purpose")
	n, a = taken()
	drop(gunner(), n); check.eq(n.kh2sora_phys ~= nil, true, "a drop of one who never had it"); drop(a, n)
	clean()
end)
check.run("physgun: the record of somebody who left without a drop still counts", function()
	local s, n, a, b = sora(), npc(), gunner(), gunner()
	caught(s, n); ticks(5); pick(a, n)
	a.valid = false
	n.mt = 0 -- frozen by something else since
	pick(b, n)
	drop(b, n); check.eq(n.mt, 3, "its last known own move type")
	clean()
end)
check.run("physgun: a drop does not end a new reaction", function()
	local s, n, a = sora(), npc(), gunner()
	caught(s, n); ticks(5); pick(a, n)
	hooks["PhysgunDrop/kh2sora_react"](a, n)
	check.eq(caught(s, n), "catch"); check.eq(n.mt, 0)
	for _, fn in ipairs(later) do fn() end
	later = {}
	check.eq(n.mt, 0, "caught again in the same tick"); clean(); check.eq(n.mt, 3)
end)
check.run("physgun: a drop does not end a new hold", function()
	local s, n, a = sora(), npc(), gunner()
	caught(s, n); ticks(5); pick(a, n)
	hooks["PhysgunDrop/kh2sora_react"](a, n)
	n.mt = 0
	KH2Sora.MagnetHeld = function(e) return e == n end -- (magic 2: Magnet took it in the same tick)
	for _, fn in ipairs(later) do fn() end
	later = {}
	check.eq(n.mt, 0)
	KH2Sora.MagnetHeld = nil
	clean()
end)
