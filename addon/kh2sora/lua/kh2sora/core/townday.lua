-- Twilight Town: another day's ground comes up in place of the one that stands (plan 2026-12-24, Task 12): what becomes of the players and things on it.
-- Pure: no GMod globals (tests/test_townday.lua); sv_town.lua asks it. From the two tables alone (core/town.lua): the engine knows a new solid only a tick
-- later, and to a trace a stage is hollow: what lies wholly inside touches no face of it. All numbers are ours; lengths in GMod units, places in the area's axes.
--   Day.fresh(was, now) -> faces     the body faces of now that was does not have
--   Day.settle(was, now, bodies) -> { [i] = what }
--       bodies[i] = { lo, hi = its box, person = a player or NPC, group = things tied together share one }
--       what   = { up = u to lift it by } | { x, y = a step aside } (persons) | { away = true }: no place near, it has to go somewhere else
--                | { loose = true }: the ground under it has gone (a sleeping thing stays in the air until it is woken). nil: nothing to do
-- Up: whoever stands inside new ground or under it, onto it. What is tied together goes as one, what stands on a lifted thing goes with it
local Town
if include then Town = include("kh2sora/core/town.lua") else Town = require("kh2sora.core.town") end
local Day = {}

local REACH = 128 -- u: higher ground than that is a house, not a stage
local HAIR, HEAD = 2, 1 -- u the box may stand in a face, at its sides and foot, at its top: the engine's own places are not exact
local OVER = 1 -- u left between the ground and what is put on it
local SKY = 8192 -- u
local FLOOR = 0.7 -- PUBLIC: a floor's normal
local HOLDS = 24 -- u: so far under him there is ground, or it is an edge he would hang on
local STEPS, WAYS = { 8, 16, 24, 32 }, { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
local PASSES = 12 -- a lifted thing lifts the next one: a tower has no more floors than that

local function key(f)
	local k = {}
	for i = 2, #f do k[i - 1] = math.floor(f[i] * 10 + 0.5) end
	return table.concat(k, " ")
end
function Day.fresh(was, now)
	local had, out = {}, {}
	for _, f in ipairs(was.body) do had[key(f)] = true end
	for _, f in ipairs(now.body) do if not had[key(f)] then out[#out + 1] = f end end
	return out
end

local function inner(b, dx, dy, dz) -- the box, moved, less what may stand in a face
	local lo, hi = {}, {}
	for a = 1, 3 do
		local d, size = a == 1 and dx or a == 2 and dy or dz, b.hi[a] - b.lo[a]
		lo[a] = b.lo[a] + d + math.min(HAIR, size / 4)
		hi[a] = b.hi[a] + d - math.min(a == 3 and HEAD or HAIR, size / 4)
	end
	return lo, hi
end
local function cut(faces, lo, hi)
	for _, f in ipairs(faces) do if Town.reaches(f, lo, hi) then return true end end
	return false
end

function Day.settle(was, now, bodies)
	local new, gone = Day.fresh(was, now), Day.fresh(now, was)
	local soup, old, whole = Town.soup({ body = new }, "body"), Town.soup({ body = gone }, "body"), Town.soup(now, "body")
	local tops = {}
	for i, f in ipairs(new) do
		tops[i] = { x0 = math.huge, y0 = math.huge, x1 = -math.huge, y1 = -math.huge, z = -math.huge }
		local t = tops[i]
		for k = 2, #f, 3 do
			t.x0, t.x1, t.y0, t.y1, t.z = math.min(t.x0, f[k]), math.max(t.x1, f[k]), math.min(t.y0, f[k + 1]), math.max(t.y1, f[k + 1]), math.max(t.z, f[k + 2])
		end
	end

	-- in new ground: a face of it reaches into the box, or the first face over his foot is new ground seen from below
	local function inside(b, dx, dy, dz)
		local lo, hi = inner(b, dx, dy, dz)
		if cut(new, lo, hi) then return true end
		local x, y = (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2
		local d, _, _, _, nz = Town.ray(soup, x, y, lo[3], 0, 0, SKY)
		if not d or nz <= 0 then return false end
		return Town.ray(whole, x, y, lo[3], 0, 0, SKY) >= d - 1e-6
	end
	local function stands(b, dx, dy, dz) -- a person: free of all ground, and some under his middle
		if inside(b, dx, dy, dz) or cut(now.body, inner(b, dx, dy, dz)) then return false end
		local d, _, _, _, nz = Town.ray(whole, (b.lo[1] + b.hi[1]) / 2 + dx, (b.lo[2] + b.hi[2]) / 2 + dy, b.lo[3] + dz + HAIR, 0, 0, -(HOLDS + HAIR))
		return d ~= nil and nz >= FLOOR
	end

	local function higher(b, dz) -- the lowest lift over dz that brings it out, or nil
		local lo, hi = inner(b, 0, 0, dz)
		local list = {}
		for _, t in ipairs(tops) do
			if t.x0 < hi[1] and t.x1 > lo[1] and t.y0 < hi[2] and t.y1 > lo[2] and t.z > lo[3] and t.z <= lo[3] + REACH then list[#list + 1] = t.z end
		end
		for i = 0, 4 do -- (a slope: where its corners and its middle meet it)
			local x, y = i == 0 and (lo[1] + hi[1]) / 2 or i % 2 == 1 and lo[1] or hi[1], i == 0 and (lo[2] + hi[2]) / 2 or i <= 2 and lo[2] or hi[2]
			local d = Town.ray(soup, x, y, lo[3] + REACH, 0, 0, -REACH)
			if d then list[#list + 1] = lo[3] + REACH * (1 - d) end
		end
		table.sort(list)
		for _, z in ipairs(list) do
			local up = z + OVER - b.lo[3]
			if up > dz and (b.person and stands(b, 0, 0, up) or not b.person and not inside(b, 0, 0, up)) then return up end
		end
		return nil
	end
	local function aside(b)
		local x, y, z = (b.lo[1] + b.hi[1]) / 2, (b.lo[2] + b.hi[2]) / 2, (b.lo[3] + b.hi[3]) / 2
		for _, s in ipairs(STEPS) do
			for _, w in ipairs(WAYS) do
				local dx, dy = w[1] * s, w[2] * s
				if stands(b, dx, dy, 0) and not Town.ray(whole, x, y, z, dx, dy, 0) and not Town.ray(whole, x, y, b.lo[3] + HAIR, dx, dy, 0) then return dx, dy end
			end
		end
		return nil
	end

	local out, up, groups = {}, {}, {}
	for i, b in ipairs(bodies) do
		if b.group then
			groups[b.group] = groups[b.group] or {}
			table.insert(groups[b.group], i)
		end
	end
	local moved = {} -- those whose riders are to be looked at
	local function set(i, dz)
		for _, j in ipairs(bodies[i].group and groups[bodies[i].group] or { i }) do
			if dz > (up[j] or 0) then up[j], moved[j] = dz, true end
		end
	end
	local function away(i)
		for _, j in ipairs(bodies[i].group and groups[bodies[i].group] or { i }) do out[j], up[j], moved[j] = { away = true }, nil, nil end
	end
	local function look(i)
		local b = bodies[i]
		if out[i] or not inside(b, 0, 0, up[i] or 0) then return end
		local dz = higher(b, up[i] or 0)
		if dz then return set(i, dz) end
		if b.person and not up[i] then
			local dx, dy = aside(b)
			if dx then out[i] = { x = dx, y = dy } return end
		end
		away(i)
	end
	for i in ipairs(bodies) do look(i) end
	for _ = 1, PASSES do
		if not next(moved) then break end
		local now_ = moved
		moved = {}
		for i in pairs(now_) do
			local a = bodies[i]
			for j, b in ipairs(bodies) do
				if j ~= i and not out[j] and not (a.group and a.group == b.group) and b.lo[3] >= a.hi[3] - 4 and b.lo[1] < a.hi[1] and b.hi[1] > a.lo[1] and b.lo[2] < a.hi[2] and b.hi[2] > a.lo[2] then
					set(j, math.min(up[i] or 0, (up[i] or 0) + a.hi[3] - b.lo[3]))
				end
			end
		end
		for i in pairs(moved) do look(i) end
	end
	for i, dz in pairs(up) do out[i] = out[i] or { up = dz } end
	if #gone > 0 then
		for i, b in ipairs(bodies) do
			if not out[i] then
				local lo, hi = inner(b, 0, 0, 0)
				local under = Town.ray(old, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, lo[3], 0, 0, -8)
				lo[3] = b.lo[3] - 4
				if under or cut(gone, lo, hi) then out[i] = { loose = true } end
			end
		end
	end
	return out
end

return Day
