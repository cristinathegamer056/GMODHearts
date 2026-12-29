-- KH2's own groups of enemies in Twilight Town (plan 2026-12-26 heartless-nobodies, T10; the rules: core/mobtown.lua). There is a hook only while kh2sora_town_enemies is 1 and the
-- town stands; with kh2sora_feature_enemies 0 it does nothing. The groups: gen/mobs/<key>.lua, beside the ground's own table and
-- read here only: that one's hash says who has the server's ground, and they are no part of it. A build without them has none.
--   KH2Sora.MobTown(up | nil)     sv_townload.lua: the town stands (up = the Sandlot: { area, base, key }; the others: KH2Sora.TownMore) | it goes: all of ours go with it
-- An area is up for them while somebody living is in it (not up in the hidden arena, not on the plain floor), and gone with the last one: then they go at once (KH2Sora.MobRemove frees whom
-- one of them holds). Only one who is on his feet makes a group come: not flying, seated, beaten, in a door's dark or in a boss's fight.
-- A group comes whole or not at all, but one that costs more than the limit by itself: those that have room, the others when there is some (D-MOB-89).
-- First the room (core/mobcap.lua) and every place are looked at. A place: KH2's own; where its body stands in the ground or a wall, the nearest free one (HULL is wider than KH2's body); something of a player on it: later. None at all, or its kind is not in this server's build: the group comes without that one.
-- Log: "MOB town come area= group= set= n= (later=)", "MOB town beaten area= group=", "MOB town left area= n=", "MOB town without <kind>: ..", "MOB ERROR town: .." (then nothing more until the switch or the town)
if not SERVER then return end
KH2Sora = KH2Sora or {}
local MobTown = include("kh2sora/core/mobtown.lua")
local Rows = include("kh2sora/core/mobrows.lua").ROWS
assert(MobTown and Rows, "kh2sora: a core file of sv_mobtown.lua did not load")

local HOOK, GEN = "kh2sora_mobtown", "kh2sora/gen/mobs/"
local GFR = 1 / 60 -- s: a delay's unit (EXE, core/clock.lua)
local FEET = 2 -- u: MobSpawn looks for room so much over the place
local MINS, MAXS = Vector(-16, -16, 0), Vector(16, 16, 72) -- entities/kh2sora_boss.lua HULL_MIN, HULL_MAX
-- where else it may stand, in this order (u, ours): a little higher, lower (only where nothing is under its feet), beside. On all of KH2's early places tried (2026-12-26): 19 up is enough for
-- those on the ground
local UPS, DOWNS, ASIDE = { 0, 1, 2, 5, 9, 14, 19 }, { 8, 16, 24, 32, 40 }, { 8, 16 }
local WAYS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local home, st = nil, nil -- the Sandlot ; MobTown.new() while it runs
local keys, lacks, told = {}, {}, {} -- [key] = its sets ; [kind] = not in this build ; a line already said
local mobOf = setmetatable({}, { __mode = "k" }) -- ent -> core/mobrun.lua's: how it went

local function L(fmt, ...) KH2Sora.Log("MOB " .. fmt, ...) end
local function once(id, ...)
	if told[id] then return end
	told[id] = true
	L(...)
end
local function yes(name) local cv = GetConVar(name) return cv ~= nil and cv:GetBool() end
local function areaOf(ply) return KH2Sora.TownMore and KH2Sora.TownMore.of(ply) or home end
local stands = {} -- [n] = the area somebody is in now: { area, key, base }

-- ------------------------------------------------------------------ places
local function hits(from, to) return KH2Sora.MapHull({ start = from, endpos = to, mins = MINS, maxs = MAXS }) end
local function at(p, x, y, z) -- free there -> its feet, down on the ground if that is nearer than KH2's place
	local q = p + Vector(x, y, z + FEET)
	if hits(q, q).StartSolid then return nil end
	local tr = hits(q, p + Vector(x, y, math.min(z, 0)))
	return tr.Hit and not tr.StartSolid and tr.HitPos or p + Vector(x, y, math.min(z, 0))
end
local function fit(p)
	for _, z in ipairs(UPS) do local q = at(p, 0, 0, z) if q then return q end end
	local feet = p + Vector(0, 0, FEET)
	if not KH2Sora.MapLine({ start = feet, endpos = p - Vector(0, 0, DOWNS[#DOWNS]) }).Hit then
		for _, z in ipairs(DOWNS) do local q = at(p, 0, 0, -z) if q then return q end end
	end
	for _, r in ipairs(ASIDE) do
		for _, z in ipairs(UPS) do
			for _, w in ipairs(WAYS) do local q = at(p, r * w[1], r * w[2], z) if q then return q end end
		end
	end
	return nil
end
local function other(e) return not KH2Sora.IsTownGround(e) end
local function taken(p) -- somebody, or something of theirs
	local q = p + Vector(0, 0, FEET)
	return util.TraceHull({ start = q, endpos = q, mins = MINS, maxs = MAXS, mask = MASK_SOLID, filter = other }).StartSolid
end

-- ------------------------------------------------------------------ a group
local half = {} -- those that came just now, until all that were asked for are there
local function back() -- (no members yet: MobTown.gone knows none of them)
	local list = half
	half = {}
	for _, e in ipairs(list) do KH2Sora.MobRemove(e, "now") end
end
local function limit() local cv = GetConVar("kh2sora_enemy_limit") return cv and cv:GetInt() or 50 end
local function come(n, g, rest, dead) -- rest = { [i] = true }: only these of its list; dead: not these
	local u, id = stands[n], stands[n].key .. ":" .. g.id
	local places, more, costs = {}, {}, {}
	for i, m in ipairs(g.list) do
		if rest and not rest[i] or dead and dead[i] then -- (he has come already, or is beaten)
		elseif not lacks[m[1]] and Rows[m[1]] then
			local p = fit(u.base + Vector(m[2], m[3], m[4]))
			if p then
				places[#places + 1] = { m, p, i }
				more[#more + 1] = Rows[m[1]].cost
			else
				once("place" .. id .. i, "town without %s: no room at its place area=%s group=%d", m[1], u.key, g.id)
			end
		elseif not Rows[m[1]] then once(m[1], "town without %s: no such kind", m[1]) end
	end
	if #places == 0 then return nil, "never" end
	for _, mob in pairs(KH2Sora.Mobs()) do costs[#costs + 1] = mob.def.cost end
	local later, first = nil, 0
	if not MobTown.room(costs, more, limit()) then
		if not rest then
			if MobTown.room({}, more, limit()) then return nil, "full" end
			once("limit" .. id, "town: the limit of enemies is too low for all at once of area=%s group=%d", u.key, g.id)
		end
		local now = MobTown.fitting(costs, more, limit())
		if #now == 0 then return nil, "full" end
		later = {}
		for _, p in ipairs(places) do later[p[3]] = true end
		for i, k in ipairs(now) do now[i] = places[k]; later[places[k][3]] = nil end
		places = now
	end
	if rest or dead then first = places[1][1][6] end -- (his wait was for those before him, who are here since long, or do not come)
	for _, p in ipairs(places) do if taken(p[2]) then return nil, "place" end end
	for _, p in ipairs(places) do if KH2Sora.MobShut(p[2], p[1][1]) then return nil, "ring" end end -- (before the first is made: MobSpawn would refuse the one, and the others go again)
	for _, p in ipairs(places) do
		local m = p[1]
		local wait = m[6] - first
		local ent, why = KH2Sora.MobSpawn(m[1], p[2], m[5], nil, { group = "town:" .. id, delay = wait > 0 and wait * GFR or nil, story = MobTown.story(g.set) })
		if not ent then
			back()
			if why ~= "nobuild" then return nil, why end
			lacks[m[1]] = true
			once(m[1], "town without %s: this build has it not", m[1])
			return come(n, g, rest, dead) -- (once for each kind at most)
		end
		half[#half + 1] = ent
	end
	local out = half
	half = {}
	for _, e in ipairs(out) do mobOf[e] = KH2Sora.MobOf(e) end
	local still = 0
	for _ in pairs(later or {}) do still = still + 1 end
	L("town come area=%s group=%d set=%s n=%d%s", u.key, g.id, g.set, #out, still > 0 and " later=" .. still or "")
	local which = {}
	for i, p in ipairs(places) do which[i] = p[3] end
	return out, still > 0 and later or nil, which
end

local function noHp(ent) -- beaten by nobody's hand, a barrel, or by one who has left the server: its HP say it
	local mob, M = mobOf[ent], KH2Sora.MobShare and KH2Sora.MobShare.M
	return mob ~= nil and mob.run ~= nil and M ~= nil and M.MobRun.hp(mob) <= 0
end
local RULES = {
	beaten = noHp,
	area = function(n)
		local key = stands[n].key
		if not keys[key] then
			local t = KH2Sora.GenLoad:read(GEN .. key .. ".lua", { once = true })
			keys[key] = MobTown.read(t or {})
			if not t and not lacks.all then lacks.all = #(file.Find(GEN .. "*.lua", "LUA") or {}) == 0 and 1 or 2 end -- (many areas have none in KH2)
			if lacks.all == 1 then once("none", "town: no groups of enemies in this server's build (run Setup again)") end
		end
		return key, keys[key]
	end,
	come = come,
	others = function() return KH2Sora.TownWorld and #KH2Sora.TownWorld.list - 1 or 0 end,
	leave = function(n, members)
		L("town left area=%d n=%d", n, #members)
		for _, e in ipairs(members) do KH2Sora.MobRemove(e, "now") end
	end,
}

local function people()
	local out = {}
	stands = {}
	for _, p in ipairs(player.GetAll()) do
		if p:Alive() and not KH2Sora.TownPlain(p) and not KH2Sora.TownArenaUp(p) then
			local u = areaOf(p)
			local q = p:GetPos() - u.base
			local comes = KH2Sora.TownPassing(p) or nil
			stands[u.area] = u
			out[#out + 1] = { id = p, n = u.area, x = q.x, y = q.y, z = q.z, comes = comes,
				may = not comes and not (KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0) and KH2Sora.TownTools.walks(p) and not p:InVehicle() and not KH2Sora.MobSpares(p) }
		end
	end
	return out
end

-- ------------------------------------------------------------------ on and off
local function clear() -- nobody in any area: all of ours go
	local was = st
	st = nil
	if was then MobTown.step(was, CurTime(), {}, RULES) end
end
local function stop()
	hook.Remove("Think", HOOK)
	hook.Remove("KH2Sora.MobGone", HOOK)
	clear()
	mobOf = setmetatable({}, { __mode = "k" }) -- (its values know their own keys: weak or not, they would stay)
end
local function think()
	if not yes("kh2sora_feature_enemies") then return clear() end
	if not st then st, keys, lacks, told = MobTown.new(), {}, {}, {} end
	local ok, err = pcall(function() MobTown.step(st, CurTime(), people(), RULES) end)
	if ok then return end
	L("ERROR town: %s", tostring(err))
	pcall(back)
	pcall(stop)
end
local function gone(ent, _, by)
	local beaten = by ~= nil or noHp(ent)
	mobOf[ent] = nil
	if not st then return end
	local g, n, over = MobTown.gone(st, ent, beaten)
	if over == "beaten" and stands[n] then L("town beaten area=%s group=%d", stands[n].key, g.id) end
end
local function look(on)
	stop()
	if not on or not home then return end
	hook.Add("KH2Sora.MobGone", HOOK, gone)
	hook.Add("Think", HOOK, think)
end
function KH2Sora.MobTown(up)
	home = up
	look(yes("kh2sora_town_enemies"))
end
cvars.AddChangeCallback("kh2sora_town_enemies", function(_, _, new) look(tonumber(new) == 1) end, HOOK)
