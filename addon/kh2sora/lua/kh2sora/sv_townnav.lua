-- Twilight Town: the walkable areas for NextBots, made when the ground stands (core/townnav.lua counts them out). Server only.
--   KH2Sora.TownNav(t[, at[, more]]) -> bool     more = { { t, at }, .. } the other areas that stand (sv_townload.lua), nil: none. t = the area's ground table, at = { x, y, z } where the area stands (none: 0, 0, 0). true = they stand or will soon.
--       The same t and at again (clean up everything): nothing is done. Another t (another day): the old ones go, the new ones come. nil: they go
-- Only on our own map, only while it has no navmesh of anybody else, and never saved: the engine forgets them with the map.
-- The call itself does nothing but start: the work is done in Think, at most BUDGET s a tick, and the hook is gone when it is done.
-- Log: "TOWN nav areas= links= ms= ticks= wrong=" (wrong = links the engine did not put on the side where they are) | "TOWN nav none why=" | "TOWN nav off"
if not SERVER then return end
KH2Sora = KH2Sora or {}

local TownNav = include("kh2sora/core/townnav.lua")
assert(TownNav, "kh2sora: kh2sora/core/townnav.lua did not load")

local MAP = "gm_twilight_town" -- core/town.lua Town.MAP
local BUDGET = 0.002 -- s of a tick (ours: at 66 ticks a second a tick has 0.015)
local HOOK = "kh2sora_townnav"
local NORTH_EAST, SOUTH_WEST = 1, 3 -- GMod's NavCorner: north = -y, east = +x

local S = KH2Sora.TownNavState or { mine = {}, made = {} } -- (kept over a Lua refresh) mine = our areas, made = the numbers of all we ever made on this map; t, at = what they are of
KH2Sora.TownNavState = S

local function others() -- is there a navmesh that is not ours? (not navmesh.IsLoaded(): it may say yes because of our own areas)
	for _, a in ipairs(navmesh.GetAllNavAreas()) do
		if not S.made[a:GetID()] then return true end
	end
	return false
end

local function clear(rest)
	while #S.mine > 0 do
		local a = table.remove(S.mine)
		if a:IsValid() then a:Remove() end
		rest()
	end
end

local function join(areas, links, t, at, rest) -- another area's behind them
	local a, l, why = TownNav.areas(t, rest)
	if why then return KH2Sora.Log("TOWN nav: %s: none there (%s)", tostring(t.key), why) end
	local n = #areas
	for i, q in ipairs(a) do
		q.at = at
		areas[n + i] = q
	end
	for _, q in ipairs(l) do links[#links + 1] = { q[1] + n, q[2] + n, q[3] } end
end

local function make(t, at, rest, more) -- -> areas, links, wrong | nil, why
	if others() then clear(rest) return nil, "navmesh" end
	local areas, links, why = TownNav.areas(t, rest)
	for _, m in ipairs(not why and more or {}) do join(areas, links, m.t, m.at, rest) end
	clear(rest) -- the old day's stay until the new ones are counted out
	if why then return nil, why end
	if others() then return nil, "navmesh" end -- somebody made one meanwhile
	local made, n, joined, wrong = {}, 0, 0, 0
	for i, a in ipairs(areas) do
		local o = a.at or at
		local x, y, z = o[1], o[2], o[3]
		local o = navmesh.CreateNavArea(Vector(a[1] + x, a[2] + y, a[5] + z), Vector(a[3] + x, a[4] + y, a[8] + z))
		if o then
			made[i], n = o, n + 1
			S.mine[n], S.made[o:GetID()] = o, true
			o:SetCorner(NORTH_EAST, Vector(a[3] + x, a[2] + y, a[6] + z))
			o:SetCorner(SOUTH_WEST, Vector(a[1] + x, a[4] + y, a[7] + z))
		end
		rest()
	end
	for _, l in ipairs(links) do
		local a, b = made[l[1]], made[l[2]]
		if a and b and a:IsValid() and b:IsValid() then
			a:ConnectTo(b)
			joined = joined + 1
			if not a:IsConnectedAtSide(b, l[3]) then wrong = wrong + 1 end
		end
		rest()
	end
	return n, joined, wrong
end

local function start(work, done) -- work(rest) in pieces; done(ok, ms, ticks, what work gave back ..)
	local co, t0, spent, ticks = coroutine.create(work), 0, 0, 0
	local function rest()
		if SysTime() - t0 > BUDGET then coroutine.yield() end
	end
	hook.Add("Think", HOOK, function()
		t0, ticks = SysTime(), ticks + 1
		local ok, a, b, c = coroutine.resume(co, rest)
		spent = spent + SysTime() - t0
		if ok and coroutine.status(co) ~= "dead" then return end
		hook.Remove("Think", HOOK)
		done(ok, spent * 1000, ticks, a, b, c)
	end)
end

local function off(quiet)
	S.t, S.at, S.more = nil, nil, nil
	start(clear, function(ok, _, _, why)
		if not ok then S.mine = {}; KH2Sora.Log("TOWN nav error: %s", tostring(why)) elseif not quiet then KH2Sora.Log("TOWN nav off") end
	end)
end

local function same(a, b)
	if #(a or {}) ~= #(b or {}) then return false end
	for i, m in ipairs(a or {}) do
		for k = 1, 3 do if m.at[k] ~= b[i].at[k] then return false end end
		if m.t ~= b[i].t then return false end
	end
	return true
end

function KH2Sora.TownNav(t, at, more)
	if string.lower(game.GetMap()) ~= MAP then return false end
	if not t then
		if S.t or #S.mine > 0 then off() end
		return false
	end
	at = at or { 0, 0, 0 }
	local s = S.at
	if S.t == t and s[1] == at[1] and s[2] == at[2] and s[3] == at[3] and same(S.more, more) and (not S.mine[1] or S.mine[1]:IsValid()) then return true end
	S.t, S.at, S.more = t, { at[1], at[2], at[3] }, more
	start(function(rest) return make(t, S.at, rest, more) end, function(ok, ms, ticks, n, links, wrong)
		if ok and n then return KH2Sora.Log("TOWN nav areas=%d links=%d ms=%.1f ticks=%d wrong=%d", n, links, ms, ticks, wrong) end
		if ok then
			S.t, S.at, S.more = nil, nil, nil
			return KH2Sora.Log("TOWN nav none why=%s", links)
		end
		KH2Sora.Log("TOWN nav error: %s", tostring(n))
		off(true) -- no half navmesh
	end)
	return true
end
