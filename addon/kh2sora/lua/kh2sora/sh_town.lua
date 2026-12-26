-- Twilight Town, both realms (plan 2026-12-24, Task 5): which area stands, and this PC's own table of its ground (rules: core/town.lua).
--   KH2Sora.Town                        core/town.lua
--   KH2Sora.TownArea() -> area, key, base | nil     the row of Town.AREAS that stands, its day's table, where its middle is (Vector). nil: no town here.
--                                       A client knows it from the server's entities, also when his own build has no such ground. TownArea(n): that row, when it stands
--   KH2Sora.TownTable(key) -> t, hash | nil, why    this PC's table, checked; read only when asked, and kept while its day stands. why = "pending" (client: the server's hash is
--                                       not here yet, ask again), "missing", "broken" (server: there, but no table), "differ", or what is broken. A client gets it only if it is the server's
--   KH2Sora.TownPieces(key) -> list | nil           Pass.pieces of it, kept as long (which of them stand: Pass.stands)
--   KH2Sora.TownOnly(key)               forgets what is kept of every other table (sv_town.lua, and a client when the last piece of another day has gone)
--   KH2Sora.TownWalls(set) -> true | nil             has the town that stands walls of its own of that name in this PC's build: "attack" | "camera"
--   KH2Sora.TownRay(set, a, b) -> t, kind, nx, ny, nz     the way a -> b (Vectors on the map) through them, as KH2's own line (core/town.lua Town.ray, front).
--                                       Traces go through KH2Sora.MapLine{ town = set } (sh_mapask.lua); the camera asks here (cl_camera.lua)
--   KH2Sora.TownHides(a, b, ply) -> bool            does an attack wall stand between his body's axis a and his hand b: KH2 keeps Sora 35 u off a wall, here he comes
--                                       as near as 16 (D-TOWN-1), and a blade that begins behind a wall would meet it no more. Never for a player on the plain floor
--   KH2Sora.IsTownGround(ent) -> bool       a piece of it, or the tram (sh_towntram.lua)
-- Several areas (core/townload.lua; sv_townload.lua, cl_townload.lua): KH2Sora.TownWorld = Load.world of all that stand, nil while there is only one
--   KH2Sora.TownWhere(pos) -> n | nil                 in which one (row of Town.AREAS). nil: only one stands
--   KH2Sora.TownLink(w, link)                         the passages one can walk through (core/townpass.lua), out of the tables: w.passes = { { a, b = the rows, ka, kb = their keys,
--                                                     ia, ib = the row of `next` in each table, door = Pass.door }, .. }, each a link of the loader's. This PC may lack one of the two tables
--   KH2Sora.TownOpen(key) -> { [row of next] = true } | nil     which of that area's passages are open now: the server's word, Global2 "kh2sora_town_pass" = "<key>:<row> .."
--   KH2Sora.TownApart(ply, ent) -> bool               ent is in another one than he and not in a passage: no target for him. By their places alone, the same on both sides
--   KH2Sora.TownHas(ply, key, hash) -> bool           has his PC that ground (his word; bots have all)
--   KH2Sora.TownTool(name, tool, button) -> bool    may this tool be used with the ground under its beam (as CanTool's arguments; core/town.lua Town.tool)
-- Who has not the server's ground (Task 7) stands on the map's plain floor, 4 u lower, and the ground is not solid for him, on both sides alike:
--   kh2sora_town_has                    his own ConVar (userinfo, not saved): Town.word of his grounds, "none", "" = he has not said yet
--   NW2Bool kh2sora_town_plain          the server's answer (sv_town.lua)
--   KH2Sora.TownPlain(ply)              sh_mapask.lua: the answer as a field, which is all that is looked at
--   KH2Sora.TownMark(ply, plain) -> changed      sets that field and tells the engine
--   KH2Sora.TownCollide(a, b)           the hook ShouldCollide, only while the ground stands
--   KH2Sora.TownSay(ent, failed)        client: sets kh2sora_town_has ; ent, failed = his PC could not make that piece solid | it can after all: "none" while there is one
--   KH2Sora.TownEach(on, has, key, hash)     client: each frame from piece 1: the server's answers for all players ; has = its ground is solid here ; key, hash = the
--                                       server's ground: his word follows what this PC has of it now (Setup may have run since he said it). false: the ground is gone
-- On any other map, and with the switch 0, this file only defines these: no hook, nothing is read.
local Town = include("kh2sora/core/town.lua")
KH2Sora.Town = Town
local Pass = include("kh2sora/core/townpass.lua")
KH2Sora.TownPass = Pass
local Load = include("kh2sora/core/townload.lua")
KH2Sora.TownLoad = Load
include("kh2sora/sh_townarena.lua") -- a boss fight that has no room in the town
local CLASS = "kh2sora_town"

local tables, cut = {}, {}
function KH2Sora.TownTable(key)
	local k = tables[key]
	if not k then
		local L, rel = KH2Sora.GenLoad, Town.rel(key)
		if SERVER then L:publish({ rel }) end -- (the clients' own tables are held against this)
		local t, why = L:read(rel, { shared = true, once = true }) -- (kept in here)
		if why == "pending" then return nil, why end
		if t then
			local known = L:known()[rel]
			local hash = known and known.here or (L:ownOf(rel, true) or {}).hash
			local ok, bad = Town.check(t, key)
			if ok then ok, bad = Pass.check(t) end
			if not ok then k = { why = bad } elseif not hash then k = { why = "no hash" } else k = { t = t, hash = hash } end
		else
			local known = L:known()[rel]
			k = { why = not SERVER and why or known and known.here and "broken" or "missing" }
		end
		tables[key] = k
	end
	if k.t then return k.t, k.hash end
	return nil, k.why
end

function KH2Sora.TownPieces(key)
	if not cut[key] then
		local t = KH2Sora.TownTable(key)
		cut[key] = t and Pass.pieces(Town, t, Town.MOST) or nil
	end
	return cut[key]
end

function KH2Sora.TownTool(name, tool, button)
	return Town.tool(name, button, type(tool) == "table" and tool.NumObjects and tool:NumObjects() or 0)
end

function KH2Sora.IsTownGround(ent) return IsValid(ent) and (ent:GetClass() == CLASS or ent.kh2sora_towntram == true) end

function KH2Sora.TownWhere(pos)
	local w = KH2Sora.TownWorld
	return w and Load.where(w, pos.x, pos.y, pos.z) or nil
end
function KH2Sora.TownApart(ply, ent)
	local w = KH2Sora.TownWorld
	if not w then return false end
	local apart = KH2Sora.TownArenaApart(ply, ent) -- (the hidden arena high over all of them)
	if apart ~= nil then return apart end
	local a, b = ply:GetPos(), ent:GetPos()
	local n = Load.where(w, a.x, a.y, a.z)
	if n == nil or not Load.unseen(w, n, b.x, b.y, b.z) then return false end
	local to = Load.where(w, b.x, b.y, b.z, n)
	for _, p in ipairs(w.passes or {}) do -- (through an open passage near him he sees the whole other area)
		if (p.a == n and p.b == to or p.a == to and p.b == n) and Pass.far(p.door, a.x, a.y, a.z) <= Load.NEAR and (KH2Sora.TownOpen(p.ka) or {})[p.ia] then return false end
	end
	return true
end

-- ---------------------------------------------------------------- who has it
local ID, HAS, NW = "kh2sora_town", "kh2sora_town_has", "kh2sora_town_plain"
function KH2Sora.TownMark(ply, plain)
	if KH2Sora.TownPlain(ply) == plain then return false end
	ply.kh2sora_townplain = plain or nil
	if plain then ply:SetCustomCollisionCheck(true) end -- (stays: another addon may want it too)
	ply:CollisionRulesChanged()
	return true
end

function KH2Sora.TownHas(ply, key, hash) return ply:IsBot() or not Town.plain(ply:GetInfo(HAS), Town.tag(key, hash)) end

-- (nothing is worked out here: the engine must get the same answer until CollisionRulesChanged)
function KH2Sora.TownCollide(a, b)
	if a.kh2sora_townplain and b.kh2sora_townground or b.kh2sora_townplain and a.kh2sora_townground then return false end
end

if CLIENT then
	local AGAIN = 2 -- s: so long on the plain floor with the ground on this PC, and he says it again
	local said, mine, since, hooked = nil, nil, nil, false -- what he said last (Town.word), what he has: { [key] = hash }
	local all = true -- (every piece of his could be made solid)
	local bad = setmetatable({}, { __mode = "k" })
	local function list()
		local out, cv = {}, GetConVar("kh2sora_town_day")
		local stands, more = cv and cv:GetInt() + 1 or 1, GetConVar("kh2sora_feature_townareas")
		for n, area in ipairs(Town.AREAS) do
			for i, key in ipairs((n == Town.HOME or more and more:GetBool()) and area.days or {}) do
				local own = KH2Sora.GenLoad:ownOf(Town.rel(key), true)
				local ok, t = pcall(own and own.fn)
				if ok and Town.check(t, key) then out[key] = own.hash end
				if i ~= (n == Town.HOME and stands or 1) then KH2Sora.GenLoad:forget(Town.rel(key)) end
			end
		end
		return out
	end
	-- (RunConsoleCommand, a tick after it was made: so it reached the server in the trial of 2026-12-24)
	function KH2Sora.TownSay(ent, failed)
		if ent then bad[ent] = failed or nil end
		if not mine then
			mine = list()
			CreateClientConVar(HAS, "", false, true, "Twilight Town: which of its grounds this PC has (set by GMODHearts itself)")
		end
		local has, lost = {}, false
		for k, h in pairs(mine) do has[k] = h end
		for e in pairs(bad) do
			if IsValid(e) then
				has[e:GetKey()] = nil
				lost = lost or e:GetArea() == Town.HOME
			end
		end
		local word = Town.word(lost and {} or has)
		all = word == Town.word(mine)
		if word == said then return end
		said = word
		timer.Simple(0, function() RunConsoleCommand(HAS, said) end)
	end
	-- (from the table that is kept, no file is read ; looked at only when one of the three is new)
	local seen = {}
	local function follow(key, hash)
		if not mine or key == "" then return end
		local t, here = KH2Sora.TownTable(key)
		local s = seen[key]
		if here == "pending" or s and s.hash == hash and s.here == here then return end
		seen[key] = { hash = hash, here = here }
		if t ~= nil and here == hash then mine[key] = hash elseif mine[key] == hash then mine[key] = nil end
	end
	KH2Sora.TownFollow = follow -- (another area's first piece: only his word)
	function KH2Sora.TownEach(on, has, key, hash)
		if not on then
			hook.Remove("ShouldCollide", ID)
			hooked, since, seen = false, nil, {}
			for _, p in ipairs(player.GetAll()) do KH2Sora.TownMark(p, false) end
			return
		end
		follow(key, hash)
		KH2Sora.TownSay()
		if not hooked then
			hooked = true
			hook.Add("ShouldCollide", ID, KH2Sora.TownCollide)
		end
		for _, p in ipairs(player.GetAll()) do KH2Sora.TownMark(p, p:GetNW2Bool(NW, false)) end
		if not all or not has or not KH2Sora.TownPlain(LocalPlayer()) then since = nil return end
		since = since or CurTime()
		if CurTime() - since < AGAIN then return end
		since = CurTime()
		RunConsoleCommand(HAS, "again") -- (the same value once more is no change, and is not sent)
		timer.Simple(0, function() RunConsoleCommand(HAS, said) end)
	end
	local cv = GetConVar("kh2sora_feature_town")
	if game.GetMap() == Town.MAP and cv and cv:GetBool() then KH2Sora.TownSay() end -- (now, so that the server knows it before he spawns)
end

-- the pieces themselves say it (entities/kh2sora_town.lua puts them in)
KH2Sora.TownEnts = setmetatable({}, { __mode = "k" })
function KH2Sora.TownArea(n)
	n = n or Town.HOME
	for e in pairs(KH2Sora.TownEnts) do
		if IsValid(e) and not e:IsMarkedForDeletion() and e:GetPiece() > 0 and e:GetArea() == n and e:GetKey() ~= "" then
			e.townBase = e.townBase or e:GetOrigin() -- (a piece never moves; asked several times a picture, and GetOrigin makes a new Vector)
			return Town.AREAS[e:GetArea()], e:GetKey(), e.townBase
		end
	end
	return nil
end

-- made when first asked for, kept as long as the table
local SQUARE = 256 -- u: a side of the grid's squares (ours)
local walls = {}
local PASS = "kh2sora_town_pass"
local word, open = "", {}
function KH2Sora.TownOpen(key)
	if not KH2Sora.TownWorld then return nil end
	local now = GetGlobal2String(PASS, "")
	if now ~= word then
		word, open = now, {}
		for k, i in now:gmatch("(%S+):(%d+)") do
			open[k] = open[k] or {}
			open[k][tonumber(i)] = true
		end
		for k in pairs(walls) do if (KH2Sora.TownTable(k) or {}).next then walls[k] = nil end end -- (what stands across a way has changed)
	end
	return open[key]
end
local function wallsIn(key, set)
	local gone = KH2Sora.TownOpen(key)
	local of = walls[key]
	if not of then of = {} walls[key] = of end
	if of[set] == nil then
		local t, why = KH2Sora.TownTable(key)
		if why == "pending" then return nil end
		local out = t and gone and Pass.gone(t, set, gone)
		if out then
			local there = {}
			for i, f in ipairs(t[set]) do if not out[i] then there[#there + 1] = f end end
			t = { [set] = there }
		end
		local s = t and Town.soup(t, set)
		of[set] = s and s.n > 0 and Town.grid(s, SQUARE) or false
	end
	return of[set]
end
local function wallsOf(set)
	local _, key, base = KH2Sora.TownArea()
	if not key then return nil end
	return wallsIn(key, set), base
end
function KH2Sora.TownOnly(key)
	local stand = KH2Sora.TownWorld and KH2Sora.TownWorld.keys or {} -- (the other areas' stay)
	for _, kept in ipairs({ tables, cut, walls }) do
		for k in pairs(kept) do if k ~= key and not stand[k] then kept[k] = nil end end
	end
	for _, area in ipairs(Town.AREAS) do
		for _, k in ipairs(area.days) do if k ~= key and not stand[k] then KH2Sora.GenLoad:forget(Town.rel(k)) end end
	end
end
function KH2Sora.TownWalls(set) return wallsOf(set) and true or nil end
-- every area the way touches, the nearest face of all
local function rayAll(w, set, a, b)
	local best, kind, nx, ny, nz
	for i = 1, #w.list do
		local p = w.list[i]
		local s = p.t and Load.touches(p, a.x, a.y, a.z, b.x, b.y, b.z) and wallsIn(p.key, set)
		if s then
			local t, k, x, y, z = Town.ray(s, a.x - p.at[1], a.y - p.at[2], a.z - p.at[3], b.x - a.x, b.y - a.y, b.z - a.z, true)
			if t and (not best or t < best) then best, kind, nx, ny, nz = t, k, x, y, z end
		end
	end
	return best, kind, nx, ny, nz
end
function KH2Sora.TownRay(set, a, b)
	if KH2Sora.TownWorld then return rayAll(KH2Sora.TownWorld, set, a, b) end
	local s, o = wallsOf(set)
	if not s then return nil end
	return Town.ray(s, a.x - o.x, a.y - o.y, a.z - o.z, b.x - a.x, b.y - a.y, b.z - a.z, true)
end
function KH2Sora.TownHides(a, b, ply) return not KH2Sora.TownPlain(ply) and KH2Sora.TownRay("attack", a, b) ~= nil end

function KH2Sora.TownLink(w, link)
	w.passes = {}
	local function to(p, q) -- p's table says where q lies
		local r, i = Pass.to(p.t, q.key)
		if not r then return false end
		local lo, hi = {}, {}
		for k = 1, 3 do lo[k], hi[k] = q.lo[k] - q.at[k], q.hi[k] - q.at[k] end
		local d = Pass.door(r, p.at, lo, hi)
		w.passes[#w.passes + 1] = { a = p.n, b = q.n, ka = p.key, kb = q.key, ia = i, ib = q.t and select(2, Pass.to(q.t, p.key)) or nil, door = d }
		link(w, p.n, q.n, function(x, y) return Pass.beyond(d, x, y) end, function(x, y, z) return Pass.inside(d, x, y, z) end)
		return true
	end
	for i, p in ipairs(w.list) do
		for k = i + 1, #w.list do
			local q = w.list[k]
			if not (p.t and to(p, q)) and q.t then to(q, p) end
		end
	end
end
