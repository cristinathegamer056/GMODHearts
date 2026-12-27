-- "The map" for our own traces, the ONE place that asks for it (Twilight Town plan Task 8). GMod's map is brushes; the ground of our own map is
-- entities (kh2sora_town: a solid made from a mesh), which a trace for brushes alone or with a filter for them does not see.
--   KH2Sora.MapLine(ask) / MapHull(ask) -> trace   as util.TraceLine / TraceHull, `output` too. ask.mask nil: MASK_SOLID_BRUSHONLY, for this call only.
--       No ground of ours on the map: that one call and nothing else. Else a second one that only our ground can answer, and the nearer of the two
--       counts (core/mapask.lua)
--       ask.town = "attack" (Keyblade, bullets) | "camera": KH2's own walls of that name count in place of our body ground (sh_town.lua TownRay, rays in
--       Lua: a solid would stop crates and other addons where KH2 leaves free). MapLine only. -> trace, kind: that wall's (core/town.lua), nil = something
--       else, or nothing. A filter that is no function only with the map's own mask. Other maps: the same one call; a build without such walls: the body ground
--       ask.but = one ground of ours that does not count (the tram, when it asks whether there is room for who stands on it: it has moved already)
--   KH2Sora.MapBrush(ent) -> bool   a trace's filter: of all entities only those made of brushes (func_door ..)
--   KH2Sora.MapGround(ent)          this entity is ground of ours: called by itself in each realm where its solid stands (twice is no harm). One that
--       is gone is forgotten by itself. On a client whose build has another ground nothing is solid: no call there
--   MapLine(ask, ply)               ply = whose own question it is (a swing, a spell, a bullet): neither the ground nor KH2's own walls (ask.town) count for a player who
--       stands on the plain floor
--   KH2Sora.TownPlain(ply) -> bool  he has not the server's ground and stands on the map's plain floor while the ground stands (sh_town.lua sets it, the same on both
--       sides). false on every other map
--   KH2Sora.NotTown(ply, filter) -> filter    for ply's own traces with a filter (an entity, a list, a function, nil): the same one, or for such a player one that also
--       leaves our ground out. GMod asks ShouldCollide for the players' own movement only, not for a trace of ours
KH2Sora = KH2Sora or {}
local MapAsk = include("kh2sora/core/mapask.lua")
assert(MapAsk, "kh2sora: core/mapask.lua did not load")

KH2Sora.mapGround = KH2Sora.mapGround or {} -- (stays through a Lua refresh)
local ground = KH2Sora.mapGround

function KH2Sora.MapGround(ent)
	if not IsValid(ent) then return end
	for _, e in ipairs(ground) do if e == ent then return end end
	ground[#ground + 1] = ent
end

function KH2Sora.MapBrush(ent) return ent:GetSolid() == SOLID_BSP end

local second = { filter = ground, whitelist = true, ignoreworld = true }
local rest = {} -- the ground without ask.but
local spare = {} -- the second answer of an asker with an output of his own: copied when it counts, so nothing is made for it

local function first(trace, ask) -- the engine's own call; the asker's table is as it was
	if ask.mask then return trace(ask) end
	ask.mask = MASK_SOLID_BRUSHONLY
	local tr = trace(ask)
	ask.mask = nil
	return tr
end

local function stands()
	for i = #ground, 1, -1 do
		if not IsValid(ground[i]) then table.remove(ground, i) end
	end
	return ground[1]
end

local function ask2(trace, ask, ply)
	if KH2Sora.TownPlain(ply) or not stands() then return first(trace, ask) end
	local out = ask.output
	local a = first(trace, ask) or out
	second.filter = ground
	if ask.but then
		for i = #rest, 1, -1 do rest[i] = nil end
		for _, e in ipairs(ground) do if e ~= ask.but then rest[#rest + 1] = e end end
		if not rest[1] then return a end
		second.filter = rest
	end
	local into = out and spare or {}
	second.start, second.endpos, second.mins, second.maxs, second.mask, second.output = ask.start, ask.endpos, ask.mins, ask.maxs, MASK_SOLID, into
	local b = trace(second) or into
	if MapAsk.nearer(a, b) == a then return a end
	if not out then return b end
	for k in pairs(out) do if b[k] == nil then out[k] = nil end end
	for k, v in pairs(b) do out[k] = v end
	return out
end

local own -- (the asker's filter, for the length of one trace)
local function not_ground(ent)
	for _, e in ipairs(ground) do if e == ent then return false end end
	return own == nil or own(ent)
end
local function walls(set, ask)
	local filter, was = ask.filter, own -- (was: the engine may work a body out in the middle of a line, and what hangs on it asks another: cl_feet.lua)
	if ask.mask and (filter == nil or type(filter) == "function") then own, ask.filter = filter, not_ground end
	local tr = first(util.TraceLine, ask) or ask.output
	own, ask.filter = was, filter
	local a, b = ask.start, ask.endpos
	local t, kind, nx, ny, nz = KH2Sora.TownRay(set, a, b)
	if not t or tr.StartSolid or tr.Hit and tr.Fraction <= t then return tr end
	local out = ask.output or {}
	for k in pairs(out) do out[k] = nil end
	out.Hit, out.HitWorld, out.HitNonWorld, out.StartSolid, out.AllSolid, out.Fraction, out.FractionLeftSolid = true, false, true, false, false, t, 0
	out.StartPos, out.HitPos, out.HitNormal, out.Entity = a, a + (b - a) * t, Vector(nx, ny, nz), ground[1]
	return out, kind
end

function KH2Sora.MapLine(ask, ply)
	local set = ask.town
	if not set then return ask2(util.TraceLine, ask, ply) end
	ask.town = nil -- (ours, not the engine's)
	local tr, kind
	if KH2Sora.TownPlain(ply) then
		local filter = ask.filter
		if ask.mask then ask.filter = KH2Sora.NotTown(ply, filter) end -- (bullets: they meet things too, and the ground is one)
		tr = first(util.TraceLine, ask)
		ask.filter = filter
	elseif stands() and KH2Sora.TownWalls and KH2Sora.TownWalls(set) then
		tr, kind = walls(set, ask)
	else
		tr = ask2(util.TraceLine, ask, ply)
	end
	ask.town = set
	return tr, kind
end
function KH2Sora.MapHull(ask, ply) return ask2(util.TraceHull, ask, ply) end

function KH2Sora.TownPlain(ply) return ply ~= nil and ply.kh2sora_townplain == true end

function KH2Sora.NotTown(ply, filter)
	if not KH2Sora.TownPlain(ply) then return filter end
	if type(filter) == "function" then return function(e) return not e.kh2sora_townground and filter(e) end end
	local list = type(filter) == "table" and filter[1] ~= nil and filter or { filter }
	return function(e)
		if e.kh2sora_townground then return false end
		for _, x in ipairs(list) do if x == e then return false end end
		return true
	end
end
