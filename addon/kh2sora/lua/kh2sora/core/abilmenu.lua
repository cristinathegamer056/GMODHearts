-- KH2's ability screen as pure rules (HUD H4 task 15; plan our notes). No GMod
-- globals. Under GMod: local AbilMenu = include("kh2sora/core/abilmenu.lua"). The server applies it (sv_abil.lua), the
-- client's page asks it first (cl_abilmenu.lua), both realms read the result (sh_abil.lua).
--   ctx = { cost = fn(name) -> AP | nil (the bake's, DATA 03system), ap_max, level = fn(name) -> growth level 0..4, other
--     abilities 1, or 0 while their feature is off }. Level 0 = no row, no AP, no request; what is equipped stays so.
--   lo (a loadout) = { set = { [name] = copies; growth 0 | 1 }, order = { name .. } one entry per equipped copy }
--   AbilMenu.new_loadout(set) -> lo           from the starting set (the ConVars); growth is on unless set[name] is 0
--   AbilMenu.start(set, ctx) -> lo   the same, but only what fits, in Abil.START's order: too dear = left out, a cheaper one after it may still come
--   AbilMenu.used(lo, ctx) -> AP
--   AbilMenu.rows(lo, ctx, order_of) -> { { name, copy, on, cost, cat, grey } .. } one row per copy, by category (Action,
--     Growth, Support) then order_of(name) = 03system's place; grey = off and too dear (KH2 greys it)
--   AbilMenu.request(lo, { name, on }, ctx) -> ok, why: "unknown" | "nocost" | "level0" (growth) | "off" (feature) | "max" |
--     "none" | "ap". KH2's rule: used + cost <= AP max (EXE via Kairi sora_camp_abil.h:146).
--     Off takes the last copy out
--   AbilMenu.load(lo, { { name, copies } .. }, ctx) -> copies kept   the list replaces the loadout, in order, what fits; a
--     growth ability it does not name is on when it fits; one it names as on has its place kept, wherever it stands
--   AbilMenu.lost(had, set, level) -> { name .. }   what counts now (level) and is on in fewer copies than in had
--   AbilMenu.trim(lo, ctx, fresh) -> { names taken out }   until it fits: first what is in fresh = { [name] = true } (rows that
--     did not count before: they start switched off, what he equipped stays; ours), then from the end of the equip order (GUESS: Kairi),
--     the growth abilities, what he moves with, after everything else (ours)
--   AbilMenu.encode(lo) -> "163=2,560=1,564=0"   item id = copies in equip order, growth off = 0 (NW2String and file)
--   AbilMenu.decode(s) -> set, list | nil        nil = empty, malformed or too long; unknown ids dropped, copies capped
--   AbilMenu.save(s, name, n, up, has) -> s   the player's saved string after a pick of his was answered with n copies: up = at
--     least n, else at most n; everything else (ids this build does not know, what this server cut) stays saved. up with has = his set on this server: what it
--     cut (fewer copies than saved) moves behind the pick, so the next load there cannot push the pick out
--   AbilMenu.names(lo) -> the same with names (logs)
--   AbilMenu.effective(on, s, convar_set) -> set   a table of the caller's own: his loadout, or the ConVars
--   AbilMenu.growth_on(set, name) -> bool
local Abil
if include then
	Abil = include("kh2sora/core/abil.lua")
else
	Abil = require("kh2sora.core.abil")
end

local AbilMenu = {}

AbilMenu.MAX_STRING = 400 -- a loadout string longer than this is junk (ours)

local function def(name)
	local d = name ~= nil and Abil.DEFS[name]
	return d and d.cat and d or nil
end
local function maxOf(d) return d.growth and 1 or d.max or 1 end

function AbilMenu.growth_on(set, name) return (set or {})[name] ~= 0 end

local function add(lo, name)
	lo.set[name] = (lo.set[name] or 0) + 1
	lo.order[#lo.order + 1] = name
end

local function take(lo, i)
	local name = table.remove(lo.order, i)
	lo.set[name] = lo.set[name] - 1
	if lo.set[name] == 0 and not Abil.DEFS[name].growth then lo.set[name] = nil end
	return name
end

function AbilMenu.new_loadout(set)
	local lo = { set = {}, order = {} }
	for _, name in ipairs(Abil.menu_names()) do
		local d = Abil.DEFS[name]
		local n = tonumber((set or {})[name]) or (d.growth and 1 or 0)
		if d.growth then lo.set[name] = 0 end
		for _ = 1, math.min(math.floor(n), maxOf(d)) do add(lo, name) end
	end
	return lo
end

local startOrder
function AbilMenu.start(set, ctx)
	if not startOrder then
		local seen = {}
		startOrder = {}
		for _, l in ipairs({ Abil.START, Abil.menu_names() }) do
			for _, name in ipairs(l) do if not seen[name] then seen[name] = true; startOrder[#startOrder + 1] = name end end
		end
	end
	local want, list = AbilMenu.new_loadout(set), {}
	for _, name in ipairs(startOrder) do list[#list + 1] = { name, want.set[name] or 0 } end
	local lo = { set = {}, order = {} }
	AbilMenu.load(lo, list, ctx)
	return lo
end

function AbilMenu.lost(had, set, level)
	local out = {}
	for _, name in ipairs(Abil.menu_names()) do
		if (level(name) or 0) > 0 and (set[name] or 0) < math.min(had[name] or 0, maxOf(Abil.DEFS[name])) then out[#out + 1] = name end
	end
	return out
end

-- what one copy costs now; nil = it does not count (no row)
local function counts(name, ctx)
	if (ctx.level(name) or 0) <= 0 then return nil end
	return ctx.cost(name)
end

function AbilMenu.used(lo, ctx)
	local n = 0
	for _, name in ipairs(lo.order) do n = n + (counts(name, ctx) or 0) end
	return n
end

function AbilMenu.rows(lo, ctx, order_of)
	local rank, out = {}, {}
	for i, c in ipairs(Abil.MENU_ORDER) do rank[c] = i end
	local used = AbilMenu.used(lo, ctx)
	for _, name in ipairs(Abil.menu_names()) do
		local d, cost = Abil.DEFS[name], counts(name, ctx)
		for k = 1, cost and maxOf(d) or 0 do
			local on = k <= (lo.set[name] or 0)
			out[#out + 1] = { name = name, copy = k, on = on, cost = cost, cat = d.cat, grey = not on and used + cost > ctx.ap_max }
		end
	end
	table.sort(out, function(a, b)
		if a.cat ~= b.cat then return rank[a.cat] < rank[b.cat] end
		if a.name == b.name then return a.copy < b.copy end
		local oa, ob = order_of(a.name) or 0, order_of(b.name) or 0
		if oa ~= ob then return oa < ob end
		return a.name < b.name
	end)
	return out
end

function AbilMenu.request(lo, req, ctx)
	local name = req.name
	local d = def(name)
	if not d then return false, "unknown" end
	if (ctx.level(name) or 0) <= 0 then return false, d.growth and "level0" or "off" end
	local cost = ctx.cost(name)
	if not cost then return false, "nocost" end
	local n = lo.set[name] or 0
	if req.on then
		if n >= maxOf(d) then return false, "max" end
		if AbilMenu.used(lo, ctx) + cost > ctx.ap_max then return false, "ap" end
		add(lo, name)
		return true
	end
	if n <= 0 then return false, "none" end
	for i = #lo.order, 1, -1 do
		if lo.order[i] == name then
			take(lo, i)
			break
		end
	end
	return true
end

function AbilMenu.load(lo, list, ctx)
	lo.set, lo.order = {}, {}
	local said, kept = {}, 0
	for _, name in ipairs(Abil.menu_names()) do
		if Abil.DEFS[name].growth then lo.set[name] = 0 end
	end
	-- a copy that does not count now (feature off, growth not learned) is kept for later: it costs nothing
	local function one(name)
		local d = def(name)
		if d and (ctx.level(name) or 0) <= 0 and (lo.set[name] or 0) < maxOf(d) then
			add(lo, name)
			return true
		end
		return (AbilMenu.request(lo, { name = name, on = true }, ctx))
	end
	local kept4 = 0 -- AP of the growth abilities the list still has to come to
	local function growthCost(e)
		local d = type(e) == "table" and def(e[1])
		return d and d.growth and (tonumber(e[2]) or 0) >= 1 and counts(e[1], ctx) or 0
	end
	for _, e in ipairs(list or {}) do kept4 = kept4 + growthCost(e) end
	for _, e in ipairs(list or {}) do
		local name = type(e) == "table" and e[1]
		local d = def(name)
		if d then
			said[name] = true
			kept4 = kept4 - growthCost(e)
			for _ = 1, math.min(math.floor(tonumber(e[2]) or 0), maxOf(d)) do
				if (d.growth or AbilMenu.used(lo, ctx) + (counts(name, ctx) or 0) + kept4 <= ctx.ap_max) and one(name) then kept = kept + 1 end
			end
		end
	end
	for _, name in ipairs(Abil.menu_names()) do
		if Abil.DEFS[name].growth and not said[name] then one(name) end
	end
	return kept
end

function AbilMenu.trim(lo, ctx, fresh)
	local gone = {}
	local function pass(only, growth)
		local i = #lo.order
		while i >= 1 and AbilMenu.used(lo, ctx) > ctx.ap_max do
			local name = lo.order[i]
			if (not only or only[name]) and (growth or not Abil.DEFS[name].growth) and (counts(name, ctx) or 0) > 0 then gone[#gone + 1] = take(lo, i) end
			i = i - 1
		end
	end
	if fresh then pass(fresh, true) end
	pass()
	pass(nil, true)
	return gone
end

local function join(lo, key)
	local out, seen = {}, {}
	for _, name in ipairs(lo.order) do
		if not seen[name] then
			seen[name] = true
			out[#out + 1] = key(name) .. "=" .. lo.set[name]
		end
	end
	for _, name in ipairs(Abil.menu_names()) do
		if Abil.DEFS[name].growth and lo.set[name] == 0 then out[#out + 1] = key(name) .. "=0" end
	end
	return table.concat(out, ",")
end

function AbilMenu.encode(lo) return join(lo, Abil.item) end
function AbilMenu.names(lo) return join(lo, tostring) end

function AbilMenu.decode(s)
	if type(s) ~= "string" or s == "" or #s > AbilMenu.MAX_STRING then return nil end
	local set, list = {}, {}
	for pair in (s .. ","):gmatch("([^,]*),") do
		local id, n = pair:match("^(%d+)=(%d+)$")
		if not id then return nil end
		local name = Abil.by_item(tonumber(id))
		if name and not set[name] then
			n = math.min(tonumber(n), maxOf(Abil.DEFS[name]))
			set[name] = n
			list[#list + 1] = { name, n }
		end
	end
	return set, list
end

function AbilMenu.save(s, name, n, up, has)
	local d, out, seen = def(name), {}, false
	if not d then return s end
	local function put(id, had)
		seen = true
		n = up and math.max(n, had) or math.min(n, had)
		if n > 0 or d.growth then out[#out + 1] = id .. "=" .. n end
	end
	for id, c in s:gmatch("(%d+)=(%d+)") do
		if Abil.by_item(tonumber(id)) ~= name then
			out[#out + 1] = id .. "=" .. c
		elseif not seen then
			put(id, math.min(tonumber(c), maxOf(d)))
		end
	end
	if not seen then put(Abil.item(name), d.growth and not up and 1 or 0) end
	if up and has then
		local full, cut = {}, {}
		for _, e in ipairs(out) do
			local id, c = e:match("(%d+)=(%d+)")
			local other = Abil.by_item(tonumber(id))
			local t = other and (has[other] or 0) < math.min(tonumber(c), maxOf(Abil.DEFS[other])) and cut or full
			if t == cut and other == name then table.insert(cut, 1, e) else t[#t + 1] = e end
		end
		for _, e in ipairs(cut) do full[#full + 1] = e end
		out = full
	end
	return table.concat(out, ",")
end

local lastSet = {} -- the decoded strings (a few players' loadouts; read every Move)
local lastN = 0
-- the same set, not a copy: only to be read (every tick: sh_abil.lua)
function AbilMenu.look(on, s, convar_set)
	if not on or not s or s == "" then return convar_set end
	local set = lastSet[s]
	if set == nil then
		if lastN >= 64 then lastSet, lastN = {}, 0 end
		set = AbilMenu.decode(s) or false
		lastSet[s], lastN = set, lastN + 1
	end
	return set or convar_set
end

function AbilMenu.effective(on, s, convar_set)
	local set = AbilMenu.look(on, s, convar_set)
	if set == nil or set == convar_set then return convar_set end
	local out = {}
	for k, v in pairs(set) do out[k] = v end
	return out
end

return AbilMenu
