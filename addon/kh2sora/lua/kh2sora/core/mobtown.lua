-- Heartless and Nobodies: KH2's own groups in Twilight Town: when one comes and when it goes (plan 2026-12-26 heartless-nobodies, T10). Pure; the glue: sv_mobtown.lua.
-- Under GMod: include("kh2sora/core/mobtown.lua"); LuaJIT: require. Lengths in u, places in the area's own axes.
--   MobTown.read(t) -> sets              t = an area's gen/mobs/<key>.lua; its `mobs` (builder/town/mobs.py has the fields) as { { name, groups = { group, .. } }, .. }, in KH2's order of visits.
--                                        A table without them, or a group that is not whole: left out
--                                        group = { id, set, boxes, list = { { kind, x, y, z, yaw, delay in KH2 frames }, .. } }
--   MobTown.inside(group, x, y, z) -> bool     feet in one of its boxes (EXE a box, EXE a cylinder)
--   MobTown.room(costs, more, limit) -> bool   is there room for all of these (core/mobcap.lua)
--   MobTown.fitting(costs, more, limit) -> { i, .. }     which of these have room, asked one after the other: one that has none does not keep the next out (KH2's way, EXE)
--   MobTown.new() -> st
--   MobTown.step(st, now, players, o)    each tick. players = { { id, n = the area he is in, x, y, z, may = his feet count for a box, comes = true: he is still in a door's dark }, .. }: all living ones
--       o.area(n) -> key, sets           which ground stands there now, and its groups
--       o.come(n, group, rest, dead) -> members, rest | nil, which     let it come (rest = nil: all of it) without those in dead ({ [i] = true }: beaten before; nil: none): a list of
--                                        whatever the caller has for each, who is still to come ({ [i] = true }; nil: nobody), and each one's number in the group's list
--                                        | nil, why: not now; why = "never": not in this visit
--       o.others() -> how many other areas stand in this town
--       o.beaten(member) -> bool         has it no HP left: one whose end is still being played when the last player goes is beaten
--       o.leave(n, members)              these go at once (they are forgotten here already)
--   MobTown.gone(st, member, beaten) -> group, area | nil, nil, over      one of them is not there any more; over = "beaten" | "away": the last of its group, and nobody of it is still to come
-- A visit = as long as somebody living is in the area. It has one of the area's sets: KH2 has one on at a time, by the day of its story; ours takes the next one each visit (D-MOB-87).
-- A group comes once in it. Who is beaten stays away until three other areas have been entered since the last one left this one (KH2: a room remembers the beaten ones until three other
-- rooms have been entered, one that is entered twice counts once; EXE); the others of its group are there again at the next visit. A town with fewer areas: all the
-- others it has. The last of a group removed, not beaten: those not beaten come again once its boxes have been empty. One that comes in parts (it costs more than the limit by itself):
-- the others are asked for as long as somebody is in a box.
--   MobTown.story(set) -> { [flag] = true } | nil      what of KH2's story has happened when this set is on, for the scripts that ask (core/bdxcall/mob.lua 0,15): in the days as
--       Roxas the Dusk and the Creeper leave other orbs. The late set (b_21) is long after them: nil = as one that is called by hand
local MobCap
if include then MobCap = include("kh2sora/core/mobcap.lua") else MobCap = require("kh2sora.core.mobcap") end
local MobTown = {}

MobTown.CAME = 3 -- s: so long somebody has "just come in" (ours, GUESS)
MobTown.NEAR = 118 -- u: 3 m round him no enemy appears then (ours, GUESS)
MobTown.ROOMS = 3 -- other areas entered until the beaten ones are back (EXE with the depth 3 of its caller EXE; an area's program may set another: DATA, not modelled)
MobTown.STORY = { [2267] = true, [2091] = true } -- DATA M_EX990.bdx: 2267 without 2256 = the days as Roxas; then 2091 -> przt row 119, four small HP orbs (2122 -> 120: the same orbs). M_EX880.bdx asks 2267 and 2256 alone -> row 121
MobTown.LATE = { b_21 = true } -- DATA ard/us/tt*.ard: the Dancers, Samurai and Berserkers of the end stand in it
MobTown.AGAIN = 0.5 -- s until a group that had no room is tried again (ours)

function MobTown.story(set) if MobTown.LATE[set] then return nil end return MobTown.STORY end

local function numbers(t, from, to)
	if type(t) ~= "table" then return false end
	for i = from, to do
		local v = t[i]
		if type(v) ~= "number" or v ~= v or math.abs(v) > 65536 then return false end
	end
	return true
end
local function whole(g)
	if type(g) ~= "table" or type(g.set) ~= "string" or type(g.id) ~= "number" or not numbers(g.box, 1, 7) then return nil end
	if type(g.list) ~= "table" or #g.list == 0 then return nil end
	local out = { id = g.id, set = g.set, boxes = { g.box }, list = g.list }
	for _, b in ipairs(type(g.more) == "table" and g.more or {}) do
		if not numbers(b, 1, 7) then return nil end
		out.boxes[#out.boxes + 1] = b
	end
	for _, m in ipairs(g.list) do if type(m) ~= "table" or type(m[1]) ~= "string" or not numbers(m, 2, 6) then return nil end end
	return out
end
function MobTown.read(t)
	local sets, by = {}, {}
	for _, row in ipairs(type(t.mobs) == "table" and t.mobs or {}) do
		local g = whole(row)
		if g then
			local s = by[g.set]
			if not s then s = { name = g.set, groups = {} }; by[g.set] = s; sets[#sets + 1] = s end
			s.groups[#s.groups + 1] = g
		end
	end
	return sets
end

function MobTown.inside(g, x, y, z)
	for _, b in ipairs(g.boxes) do
		local a = math.rad(b[4])
		local c, s, dx, dy = math.cos(a), math.sin(a), x - b[1], y - b[2]
		local u, v = math.abs(dx * c + dy * s), math.abs(dy * c - dx * s)
		if math.abs(z - b[3]) <= b[7] then
			if b[8] == 1 then
				if (u / b[5]) ^ 2 + (v / b[6]) ^ 2 <= 1 then return true end
			elseif u <= b[5] and v <= b[6] then return true end
		end
	end
	return false
end

function MobTown.room(costs, more, limit)
	local all = {}
	for i, c in ipairs(costs) do all[i] = c end
	for _, c in ipairs(more) do
		if not MobCap.may(all, c, limit) then return false end
		all[#all + 1] = c
	end
	return true
end

function MobTown.fitting(costs, more, limit)
	local all, out = {}, {}
	for i, c in ipairs(costs) do all[i] = c end
	for i, c in ipairs(more) do
		if MobCap.may(all, c, limit) then all[#all + 1] = c; out[#out + 1] = i end
	end
	return out
end

-- rooms[key] = { n, dead = { [group's id] = { [i] = true } }, since = { [n] = true }, count }: the beaten ones of an area, and which others have been entered since it was left
-- visits[n] = { key, set, groups = { { g, at = nil | "here" | "beaten" | "away" | "never", again, members, left, lost, rest } } } ; of[member] = its group's record ; who[id] = { n, since } ; turn[key] = which set it had last
function MobTown.new() return { visits = {}, of = {}, who = {}, turn = {}, rooms = {} } end

local function mark(st, r, member) -- it is beaten: its room remembers it
	local room = st.rooms[r.key]
	if not room then room = { n = r.n, dead = {}, since = {}, count = 0 }; st.rooms[r.key] = room end
	local d = room.dead[r.g.id]
	if not d then d = {}; room.dead[r.g.id] = d end
	d[r.index[member]] = true
end

local function close(st, n, o)
	local v, out = st.visits[n], {}
	st.visits[n] = nil
	for _, r in ipairs(v.groups) do
		for _, m in ipairs(r.members or {}) do
			if st.of[m] == r then
				if o.beaten and o.beaten(m) then mark(st, r, m) end
				st.of[m] = nil
				out[#out + 1] = m
			end
		end
	end
	if #out > 0 then o.leave(n, out) end
end

local function near(g, players, who, n, now)
	for _, p in ipairs(players) do
		if p.n == n and now - who[p.id].since < MobTown.CAME then
			for _, m in ipairs(g.list) do
				if (m[2] - p.x) ^ 2 + (m[3] - p.y) ^ 2 + (m[4] - p.z) ^ 2 < MobTown.NEAR ^ 2 then return true end
			end
		end
	end
	return false
end

function MobTown.step(st, now, players, o)
	local who, on, list, went = {}, {}, {}, {}
	for _, p in ipairs(players) do
		local w = st.who[p.id]
		if not w or w.n ~= p.n then went[p.n] = true end
		if not w or w.n ~= p.n or p.comes then w = { n = p.n, since = now } end
		who[p.id] = w
		if not on[p.n] then on[p.n] = true; list[#list + 1] = p.n end
	end
	st.who = who
	local over = {}
	for n in pairs(st.visits) do if not on[n] then over[#over + 1] = n end end
	for _, n in ipairs(over) do close(st, n, o) end
	for key, r in pairs(st.rooms) do
		if on[r.n] then
			if r.count > 0 then r.since, r.count = {}, 0 end
		else
			for n in pairs(went) do if n ~= r.n and not r.since[n] then r.since[n] = true; r.count = r.count + 1 end end
			if r.count >= math.min(MobTown.ROOMS, o.others()) then st.rooms[key] = nil end
		end
	end
	table.sort(list)
	for _, n in ipairs(list) do
		local key, sets = o.area(n)
		local v = st.visits[n]
		if v and v.key ~= key then close(st, n, o); v = nil end
		if not v then
			v = { key = key, groups = {} }
			st.visits[n] = v
			if #sets > 0 then
				st.turn[key] = (st.turn[key] or 0) % #sets + 1
				for i, g in ipairs(sets[st.turn[key]].groups) do v.groups[i] = { g = g, n = n, key = key } end
			end
		end
		local room = st.rooms[key]
		for _, r in ipairs(v.groups) do
			local dead = room and room.dead[r.g.id]
			if r.at == nil and dead then
				local all = true
				for i in ipairs(r.g.list) do all = all and dead[i] end
				if all then r.at = "beaten" end
			end
			if r.at == nil or r.at == "away" or r.rest then
				local within = false
				for _, p in ipairs(players) do within = within or p.n == n and p.may and MobTown.inside(r.g, p.x, p.y, p.z) end
				if r.at == "away" then
					if not within then r.at = nil end
				elseif within and now >= (r.again or 0) and not near(r.g, players, who, n, now) then
					local members, more, which = o.come(n, r.g, r.rest, dead)
					if members then
						if r.at == nil then r.at, r.members, r.index, r.left, r.lost = "here", {}, {}, 0, 0 end
						for k, m in ipairs(members) do st.of[m] = r; r.index[m] = which[k]; r.members[#r.members + 1] = m end
						r.left, r.rest, r.again = r.left + #members, more, now + MobTown.AGAIN
					elseif more == "never" then
						if r.at == nil then r.at = more elseif r.left == 0 then r.at = "beaten" end
						r.rest = nil
					else r.again = now + MobTown.AGAIN end
				end
			end
		end
	end
end

function MobTown.gone(st, member, beaten)
	local r = st.of[member]
	if not r then return nil end
	st.of[member] = nil
	r.left = r.left - 1
	if beaten then mark(st, r, member) else r.lost = r.lost + 1 end
	if r.left > 0 or r.rest and r.lost == 0 then return r.g, r.n end
	r.at, r.members, r.again, r.rest = r.lost == 0 and "beaten" or "away", nil, nil, nil
	r.index = nil
	return r.g, r.n, r.at
end

return MobTown
