-- A small stand-in for the engine's traces: a map and things of upright boxes, for sv_mobworld.lua's own code (test_mobworld.lua, test_mobfort.lua). Ours.
--   Slabs.box(x0, y0, z0, x1, y1, z1), Slabs.turned(cx, cy, hx, hy, yaw, z0, z1) -> a solid: planes { nx, ny, nz, d } (inside: n . p <= d); it is its own entity too
--   Slabs.world(map, things) -> { line = RingLine's form on the map alone, line2, hull = util.TraceLine, util.TraceHull ; n = { map, line, hull } calls }
-- As the engine does it: a trace that starts in one thing and leaves it goes on, and then names the NEXT one it meets, with StartSolid still true (vphysics, enginetrace: ClipTraceToTrace)
local Slabs = {}
local Ent = {}
Ent.__index = Ent
function Ent:GetSolid() return rawget(self, "solid") or 6 end
function Ent:GetCollisionGroup() return rawget(self, "group") or 0 end
function Ent:BoundingRadius() return rawget(self, "radius") or 34 end
function Ent:GetModel() return rawget(self, "model") or "models/x.mdl" end
function Ent:GetClass() return rawget(self, "class") or "prop_physics" end
function Ent:IsScripted() return rawget(self, "scripted") == true end
for _, n in ipairs({ "IsRagdoll", "IsPlayer", "IsNPC", "IsNextBot" }) do Ent[n] = function(self) return rawget(self, n .. "_") == true end end
function Slabs.ent(t) return setmetatable(t, Ent) end

function Slabs.box(x0, y0, z0, x1, y1, z1) return Slabs.ent({ { 1, 0, 0, x1 }, { -1, 0, 0, -x0 }, { 0, 1, 0, y1 }, { 0, -1, 0, -y0 }, { 0, 0, 1, z1 }, { 0, 0, -1, -z0 } }) end
function Slabs.turned(cx, cy, hx, hy, yaw, z0, z1)
	local c, s = math.cos(yaw), math.sin(yaw)
	local p = { { c, s, 0, c * cx + s * cy + hx }, { -c, -s, 0, -c * cx - s * cy + hx }, { -s, c, 0, -s * cx + c * cy + hy }, { s, -c, 0, s * cx - c * cy + hy }, { 0, 0, 1, z1 }, { 0, 0, -1, -z0 } }
	local ex, ey = math.abs(c) * hx + math.abs(s) * hy, math.abs(s) * hx + math.abs(c) * hy
	p.bevel = { { 1, 0, 0, cx + ex }, { -1, 0, 0, -cx + ex }, { 0, 1, 0, cy + ey }, { 0, -1, 0, -cy + ey } } -- (the engine's axis planes for a hull)
	return Slabs.ent(p)
end

-- one solid -> t0 | nil, plane, starts in it, never leaves it
local function clip(b, s, e, lo, hi)
	local t0, t1, n = -1, 2, nil
	for k = 1, lo and b.bevel and 2 or 1 do
		for _, p in ipairs(k == 1 and b or b.bevel) do
			local d = p[4]
			if lo then
				d = d - (p[1] * (p[1] > 0 and lo.x or hi.x) + p[2] * (p[2] > 0 and lo.y or hi.y) + p[3] * (p[3] > 0 and lo.z or hi.z))
			end
			local da, db = p[1] * s.x + p[2] * s.y + p[3] * s.z - d, p[1] * e.x + p[2] * e.y + p[3] * e.z - d
			if da > 0 and db > 0 then return nil end
			if da > 0 then
				local t = da / (da - db)
				if t > t0 then t0, n = t, p end
			elseif db > 0 then t1 = math.min(t1, da / (da - db)) end
		end
	end
	if t0 > t1 then return nil end
	if not n then return 0, nil, true, t1 > 1 end
	return t0, n, false
end
local function trace(ask, map, things, lo, hi)
	local s, e = ask.start, ask.endpos
	local best, plane, who, starts = 1, nil, nil, false
	local function one(b, ent)
		local t, n, inside, all = clip(b, s, e, lo, hi)
		if not t then return end
		if inside then
			starts = true
			if all then best, plane, who = 0, nil, ent end
		elseif t < best then best, plane, who = t, n, ent end
	end
	if not ask.ignoreworld then for _, b in pairs(map) do one(b, Slabs.WORLD) end end
	for _, b in pairs(things) do
		Slabs.ent(b)
		if ask.filter == nil or ask.filter(b) then one(b, b) end
	end
	local d = plane and math.max(0, best - 0.03 / math.max(0.03, math.sqrt((e.x - s.x) ^ 2 + (e.y - s.y) ^ 2 + (e.z - s.z) ^ 2))) or best -- (it stops 1/32 u before)
	return { Hit = plane ~= nil or who ~= nil, StartSolid = starts, Entity = who, Fraction = d, HitNormal = { x = plane and plane[1] or 0, y = plane and plane[2] or 0, z = plane and plane[3] or 0 },
		HitPos = { x = s.x + (e.x - s.x) * d, y = s.y + (e.y - s.y) * d, z = s.z + (e.z - s.z) * d } }
end
Slabs.WORLD = Slabs.ent({ solid = 1 })

function Slabs.world(map, things)
	local w = { n = { map = 0, line = 0, hull = 0 } }
	function w.line(ax, ay, az, bx, by, bz)
		w.n.map = w.n.map + 1
		local tr = trace({ start = { x = ax, y = ay, z = az }, endpos = { x = bx, y = by, z = bz } }, map, {})
		if not tr.Hit and not tr.StartSolid then return false end
		return true, tr.HitPos.x, tr.HitPos.y, tr.HitPos.z, tr.HitNormal.x, tr.HitNormal.y, tr.HitNormal.z, tr.StartSolid
	end
	function w.line2(ask) w.n.line = w.n.line + 1; return trace(ask, map, things) end
	function w.hull(ask) w.n.hull = w.n.hull + 1; return trace(ask, map, things, ask.mins, ask.maxs) end
	return w
end

-- sv_mobworld.lua itself, on whatever world is set last: Slabs.use(world)
local now
function Slabs.use(w) now = w end
function Slabs.load()
	_G.SERVER, _G.CLIENT = true, false
	_G.SOLID_BSP, _G.SOLID_BBOX, _G.SOLID_VPHYSICS, _G.MASK_SOLID = 1, 2, 6, 33570827
	_G.Vector = _G.Vector or function(x, y, z) return { x = x, y = y, z = z } end
	_G.include = _G.include or function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.IsValid = _G.IsValid or function(e) return e ~= nil end
	_G.KH2Sora = _G.KH2Sora or {}
	_G.KH2Sora.RingLine = function(...) return now.line(...) end
	_G.util = { TraceLine = function(t) return now.line2(t) end, TraceHull = function(t) return now.hull(t) end }
	_G.KH2Sora.MapHull = function(t) return now.hull(t) end
	dofile("addon/kh2sora/lua/kh2sora/sv_mobworld.lua")
	local K, inc = _G.KH2Sora, _G.include
	_G.include = nil -- (the cores under LuaJIT)
	return function(origin, shut) return K.MobWorld(require("kh2sora.core.mobworld"), origin, shut) end, inc
end
return Slabs
