-- npchead work: Sora comes down on an actor's head. The real sh_move.lua's Tick hook and after-physics input under stubs; the engine's
-- physics shadow is made up as seen live (it stands on the actor's top and takes his origin there). 3 players. No Loco here: the
-- fall and KH2's push-out are core/movemath.lua's, as the mover calls them.
local check = require("lib.check")
local M = require("kh2sora.core.movemath")
local V = {} V.__index = V
local function vec(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return vec(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return vec(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, b) if type(a) == "number" then a, b = b, a end return vec(a.x * b, a.y * b, a.z * b) end
function V:Length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function V:LengthSqr() return self:Length() ^ 2 end
function V:Length2D() return math.sqrt(self.x ^ 2 + self.y ^ 2) end
local any any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
local hooks, sents, cv, now, tc = {}, {}, {}, 0, 0
local all = {}
local stubs = { Vector = vec, SERVER = true, CLIENT = false, FindMetaTable = any, Angle = any, MOVETYPE_WALK = 2, MOVETYPE_STEP = 3, MOVETYPE_VPHYSICS = 6, MOVETYPE_PUSH = 7,
	hook = { Add = function(e, n, f) hooks[e .. "/" .. n] = f end, Remove = function() end }, concommand = any, cvars = any, net = any, timer = any,
	util = any, scripted_ents = { Register = function(t, n) sents[n] = t end }, CurTime = function() return now end,
	engine = { TickCount = function() return tc end, TickInterval = function() return 0.015 end },
	IsValid = function(e) return type(e) == "table" and e.valid == true end, game = { SinglePlayer = function() return false end, GetWorld = function() return any end },
	ents = { FindInSphere = function() return all end, Create = function() return { valid = true, Spawn = function() end, Fire = function() end } end },
	player = { GetAll = function() local t = {} for _, e in ipairs(all) do if e.player then t[#t + 1] = e end end return t end } }
stubs.GetConVar = function(n)
	cv[n] = cv[n] or { v = 0, GetBool = function(s) return s.v ~= 0 end, GetInt = function(s) return s.v end, GetFloat = function(s) return s.v end,
		GetString = function(s) return tostring(s.v) end }
	return cv[n]
end
stubs.CreateConVar, stubs.CreateClientConVar = stubs.GetConVar, stubs.GetConVar
stubs.include = function(p)
	if p:find("/gen/", 1, true) then return nil end
	return require((p:gsub("%.lua$", ""):gsub("/", ".")))
end
for k, v in pairs(stubs) do _G[k] = v end
setmetatable(_G, { __index = function(_, k) if type(k) == "string" and k:match("^[A-Z][A-Z_]+$") then return any end end })
local logs = {}
KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function(p) return p.sora == true end, GenLoad = any, NET_VARS = {} }

local function body(o)
	o.valid, o.mt = true, o.mt or 3
	local po = { valid = true, GetPos = function() return o.shadow or o.pos end, SetPos = function(_, v) o.shadow = v end, GetVelocity = function() return vec() end }
	return setmetatable(o, { __index = function(_, k)
		if k == "GetPos" then return function(s) return s.pos end elseif k == "SetPos" then return function(s, v) s.pos = v end
		elseif k == "GetDrawPos" then return function(s) return s.draw end elseif k == "GetMode" then return function() return 5 end
		elseif k == "GetModeGFR" or k == "WaterLevel" then return function() return 0 end elseif k == "Alive" or k == "IsSolid" then return function() return true end
		elseif k == "GetPhysicsObject" then return function() return po end elseif k == "EntIndex" then return function(s) return s.index end
		elseif k == "GetHull" then return function() return vec(-16, -16, 0), vec(16, 16, 72) end
		elseif k == "OBBMins" then return function(s) return s.mn end elseif k == "OBBMaxs" then return function(s) return s.mx end
		elseif k == "IsPlayer" then return function(s) return s.player == true end elseif k == "IsNPC" then return function(s) return s.npc == true end
		elseif k == "IsNextBot" then return function(s) return s.nb == true end elseif k == "GetMoveType" then return function(s) return s.mt end
		elseif k == "GetGroundEntity" then return function(s) return s.ground end end
		if k:match("^Is") or k:match("^Get") or k:match("^In") then return function() return false end end
	end })
end
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
dofile("addon/kh2sora/lua/kh2sora/sh_move.lua")
for _, n in ipairs({ "actorpush", "pushpost" }) do GetConVar("kh2sora_feature_" .. n).v = 1 end
local DRAW_JUMP = 4
local PH, RS, HS = 85 / 2.54, 35 / 2.54, 55 / 2.54 -- GMod u of Sora's push body (the numbers do not matter here)

-- one server tick: fall 5.7 u and KH2's push, then the Tick hook, the engine's physics step, the after-physics input.
-- acts = the bodies; wall = the map: his x / y stay at or under it; share = what he takes of a push (the other half moves the actor)
local function tick(p, acts, wall, share)
	tc, now = tc + 1, now + 0.015
	if (p.pos - p.draw):Length() > DRAW_JUMP then p.externs = (p.externs or 0) + 1 if p.pos.z > p.draw.z then p.lifts = (p.lifts or 0) + 1 end p.draw = p.pos end -- the Move hook: a teleport
	local d, sx, sy = p.draw, 0, 0
	for _, act in ipairs(acts) do
		local mn, mx = act.mn or vec(-16, -16, 0), act.mx or vec(16, 16, 72)
		local e = act.pos + (mn + mx) * 0.5
		local px, py = M.push_pen(e.x - d.x, e.y - d.y, e.z - d.z - PH, RS + (mx.x - mn.x) / 2, HS + (mx.z - mn.z) / 2, 2)
		if px then
			sx, sy = sx - px * (share or 1), sy - py * (share or 1)
			if share then act.pos = act.pos + vec(px, py, 0) * (1 - share) end
		end
	end
	d = vec(d.x + sx, d.y + sy, math.max(0, d.z - 5.7))
	if wall then d = vec(math.min(d.x, wall.x), math.min(d.y, wall.y), d.z) end
	p.draw, p.pos = d, d
	hooks["Tick/kh2sora_move_post"]()
	for _, act in ipairs(acts) do
		local mx, q = act.mx or vec(16, 16, 72), p.pos
		local dx, dy, dz = 16 + mx.x - math.abs(q.x - act.pos.x), 16 + mx.y - math.abs(q.y - act.pos.y), act.pos.z + mx.z - q.z
		if dx > 0 and dy > 0 and dz > 0 then -- out of the box the shortest way (GUESS; seen live: up, while he is near the top)
			if act.sticky or dz <= math.min(dx, dy) then p.pos = vec(q.x, q.y, q.z + dz + 0.5)
			elseif dx < dy then p.pos = vec(q.x + (q.x < act.pos.x and -dx or dx), q.y, q.z)
			else p.pos = vec(q.x, q.y + (q.y < act.pos.y and -dy or dy), q.z) end
		end
	end
	sents.kh2sora_postphys.AcceptInput(nil, "kh2sora_postphys")
end
local function sora(i, pos) return body({ index = i, player = true, sora = true, mt = 2, pos = pos, draw = pos }) end
local ACT = {
	npc = function() return body({ index = 9, npc = true, pos = vec(), mn = vec(-16, -16, 0), mx = vec(16, 16, 72) }) end,
	nextbot = function() return body({ index = 9, nb = true, pos = vec(), mn = vec(-24, -24, 0), mx = vec(24, 24, 60) }) end,
	player = function() return body({ index = 9, player = true, mt = 2, pos = vec(), draw = vec() }) end,
	sora = function() return sora(9, vec()) end,
}
for name, make in pairs(ACT) do
	check.run("he does not stay on the head: " .. name, function()
		local act, q = make(), sora(3, vec(900, 0, 0))
		local p = sora(2, vec(3, 2, 110))
		all = { act, p, q }
		local n = 0
		while p.draw.z > 0 and n < 60 do tick(p, { act }) n = n + 1 end
		check.eq(p.externs or 0, 0, "never taken as a teleport"); check.eq(p.draw.z, 0); check.eq(n <= 21, true, "ticks " .. n)
		check.eq(math.sqrt(p.draw.x ^ 2 + p.draw.y ^ 2) > 16, true, "out at its side")
		check.eq(q.pos.x, 900)
	end)
end
local function down(p, acts, wall, share)
	local n = 0
	while p.draw.z > 0 and n < 60 do tick(p, acts, wall, share) n = n + 1 end
	for _ = 1, 10 do tick(p, acts, wall, share) end
	return n
end
-- (x 16: deep between the two the made-up shadow is thrown out of one AND the other in one tick, 33 u sideways, which is more than one
-- body can do and is taken as a teleport, on main too. Real or not: only npchead_mp.live "two" tells. Here: nothing lifts him)
check.run("a very big body (160 x 160 x 200), met off-centre", function()
	for _, x in ipairs({ 3, 30, 60, 85 }) do
		local a = ACT.npc()
		a.mn, a.mx, a.sticky = vec(-80, -80, 0), vec(80, 80, 200), true -- the shadow stands on its top as long as it is over it
		local p = sora(2, vec(x, 10, 230))
		all = { a, p }
		local n = down(p, { a })
		check.eq(p.lifts or 0, 0, "x " .. x); check.eq(p.draw.z, 0); check.eq(n <= 42, true, "ticks " .. n)
	end
end)
check.run("two bodies side by side: off one, past the other, down", function()
	for _, x in ipairs({ 3, 16, 17, 30 }) do
		local a, b = ACT.npc(), ACT.nextbot()
		b.pos = vec(42, 0, 0)
		local p = sora(2, vec(x, 2, 110))
		all = { a, b, p }
		local n = down(p, { a, b })
		check.eq(p.lifts or 0, 0, "x " .. x); check.eq(p.draw.z, 0); check.eq(n <= 21, true, "ticks " .. n)
	end
end)
check.run("an enemy in a corner: he lands, inside the room, never held up", function()
	for _, off in ipairs({ { -3, -2 }, { 0.5, 0.5 }, { -10, 0.4 } }) do
		for name, share in pairs({ npc = 0.5, player = 1 }) do -- a citizen gives way by half, a player who is no Sora not at all
			local a = ACT[name]()
			local p = sora(2, vec(off[1], off[2], 110))
			all = { a, p }
			local n = down(p, { a }, vec(0.9, 0.9), share)
			check.eq(p.externs or 0, 0, name); check.eq(p.draw.z, 0); check.eq(n <= 21, true, "ticks " .. n)
			check.eq(p.pos.x <= 0.9 and p.pos.y <= 0.9, true, "not in the wall")
		end
	end
end)
check.run("what is still taken", function()
	local act = ACT.npc()
	local p = sora(2, vec(3, 2, 60))
	all = { act, p }
	local function moved(o, ground) -- somebody sets his origin to o; put back?
		p.draw, p.pos, p.ground = vec(3, 2, 60), o, ground
		sents.kh2sora_postphys.AcceptInput(nil, "kh2sora_postphys")
		return (p.pos - p.draw):Length() < 0.01
	end
	check.eq(moved(vec(3, 2, 72.5)), true); check.eq(moved(vec(3, 2, 90)), false, "over its head"); check.eq(moved(vec(300, 2, 72.5)), false)
	check.eq(moved(vec(3, 2, 72.5), body({ mt = 7 })), false, "a lift carries him")
	check.eq(moved(vec(3, 2, 72.5), body({ mt = 6 })), false, "a prop (physgun, thruster, wire) lifts him")
	check.eq(moved(vec(3, 2, 72.5), body({ mt = 3 })), true, "any other ground: no lift")
	GetConVar("kh2sora_feature_actorpush").v = 0
	check.eq(moved(vec(3, 2, 72.5)), false, "actorpush 0 = as before"); GetConVar("kh2sora_feature_actorpush").v = 1
end)

-- Twilight Town's stage comes up under a crowd (seen live 2026-12-24): a SetPos beside others looks like the shadow's push and is put back; MoveBy is not
check.run("the ground comes up under a crowd: SetPos is undone beside another, KH2Sora.MoveBy takes him along", function()
	for _, way in ipairs({ "SetPos", "MoveBy" }) do
		local act, q = ACT.player(), sora(3, vec(900, 0, 0))
		local p = sora(2, vec(29, 5, 0))
		function p:SetDrawPos(v) self.draw = v end
		function p:GetStepPos() return self.step end
		function p:SetStepPos(v) self.step = v end
		function p:GetStepPrev() return self.prev end
		function p:SetStepPrev(v) self.prev = v end
		p.step, p.prev, p.kh2soraWay = vec(29.5, 5, 0), vec(28.5, 5, 0), { { x = 28, y = 5, z = 0 } }
		all = { act, p, q }
		act.pos = act.pos + vec(0, 0, 39)
		if way == "SetPos" then p:SetPos(p.pos + vec(0, 0, 39)) else KH2Sora.MoveBy(p, vec(0, 0, 39)) end
		hooks["Tick/kh2sora_move_post"]()
		if way == "SetPos" then check.eq(p.pos.z, 0, "undone (if this ever changes, MoveBy may go)")
		else
			check.eq(p.pos.z, 39) check.eq(p.draw.z, 39) check.eq(p.step.z, 39) check.eq(p.prev.z, 39)
			check.eq(p.step.x, 29.5, "in the middle of his step") check.eq(p.kh2soraWay, nil, "his old way is no way back")
		end
	end
	local plain = body({ index = 4, player = true, mt = 2, pos = vec(1, 2, 3) })
	KH2Sora.MoveBy(plain, vec(0, 0, 5)) check.eq(plain.pos.z, 8, "whoever is no Sora: a SetPos")
end)
