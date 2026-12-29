-- A small world for tests on lib/svboss_stub.lua: boxes that a player's hull is swept against, over a floor at z 0. World.solids = { { x0, y0, z0, x1, y1, z1, ent = .., hole = true } };
-- hole: no floor there, but at its z0
local World = { solids = {} }
local Vector
local EPS = 0.03125 -- u: Source's own distance from what a trace has hit
local function hull(a, b, lo, hi, box, z0)
	local t0, t1, n = -1e-9, 1, nil
	local d = { b.x - a.x, b.y - a.y, b.z - a.z }
	local p = { a.x, a.y, a.z }
	local mn = { box[1] - hi.x, box[2] - hi.y, box[3] - hi.z }
	local mx = { box[4] - lo.x, box[5] - lo.y, box[6] - lo.z }
	local inside = true
	for i = 1, 3 do
		if p[i] <= mn[i] or p[i] >= mx[i] then inside = false end
		if d[i] == 0 then if p[i] <= mn[i] or p[i] >= mx[i] then return nil end
		else
			local u, v = (mn[i] - p[i]) / d[i], (mx[i] - p[i]) / d[i]
			local s = -1
			if u > v then u, v, s = v, u, 1 end
			if u >= t0 then t0, n = u, { i, s } end
			t1 = math.min(t1, v)
			if t0 >= t1 then return inside and 0 or nil, nil, inside end
		end
	end
	if inside then return 0, nil, true end
	if not n then return nil end
	return t0, n
end
local function boxes(at)
	local out = {}
	local hole
	for _, s in ipairs(World.solids) do if s.hole then hole = s else out[#out + 1] = s end end
	if hole then
		out[#out + 1] = { -9e4, -9e4, -9e4, hole[1], 9e4, 0 }
		out[#out + 1] = { hole[1], -9e4, -9e4, 9e4, 9e4, hole[3] }
	else out[#out + 1] = { -9e4, -9e4, -9e4, 9e4, 9e4, 0 } end
	return out
end
local LO, HI = { x = -16, y = -16, z = 0 }, { x = 16, y = 16, z = 72 }
function World.inside(p)
	for i, b in ipairs(boxes()) do
		local _, _, on = hull(p.pos, p.pos, LO, HI, b)
		if on then return i end
	end
end
function World.install(V)
	Vector = V
	_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
	_G.bit = require("bit")
	_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
	_G.game.IsDedicated = function() return false end
	_G.engine = { TickInterval = function() return 1 / 60 end, TickCount = function() return 0 end }
	_G.util.TraceHull = function(t)
		local a, b = t.start, t.endpos
		local len = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2 + (b.z - a.z) ^ 2)
		local best, n, ent
		for _, box in ipairs(boxes()) do
			local f, m, on = hull(a, b, t.mins, t.maxs, box)
			if on then return { Hit = true, StartSolid = true, Fraction = 0, HitPos = V(a.x, a.y, a.z), HitNormal = V(0, 0, 0), Entity = _G.NULL } end
			if f and (not best or f < best) then best, n = f, m end
		end
		if not best then return { Hit = false, StartSolid = false, Fraction = 1, HitPos = b, HitNormal = V(0, 0, 0) } end
		best = len > 0 and math.max(0, best - EPS / len) or 0
		local k = { 0, 0, 0 }
		k[n[1]] = n[2]
		return { Hit = true, StartSolid = false, Fraction = best, HitPos = V(a.x + (b.x - a.x) * best, a.y + (b.y - a.y) * best, a.z + (b.z - a.z) * best), HitNormal = V(k[1], k[2], k[3]), Entity = _G.NULL }
	end
end
function World.human(p)
	p.IsFlagSet = function() return false end
	p.GetObserverMode = function() return 0 end
	p.InVehicle = function() return false end
	p.Health, p.Armor = function() return 100 end, function() return 0 end
	p.GetLockTarget = function(s) return s.lock or _G.NULL end
	return p
end
function World.ents()
	local create = _G.ents.Create
	_G.ents.Create = function(c)
		local e = create(c)
		for _, n in ipairs({ "SetHealth", "SetMaxHealth", "SetNoDraw", "SetNW2Bool" }) do e[n] = function() end end
		return e
	end
end
return World
