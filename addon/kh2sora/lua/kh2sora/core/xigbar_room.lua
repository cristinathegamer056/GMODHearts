-- Data Xigbar's changing room (four members plan, G2): who stands where when the shape changes. Pure; the server's half is sv_xigbar_room.lua. All places here: boss space (core/ring.lua), cm.
-- Under GMod: include("kh2sora/core/xigbar_room.lua"); LuaJIT: require("kh2sora.core.xigbar_room").
--   Room.spots(party, dir) -> { { x, z }, .. }      gen/arena_xigbar.lua `party` ({ left, up, ahead }: Sora's place first, his two friends', then ours), as this fight lies
--   Room.order(ids, who) -> { id, .. }              who (the one he aims at) first: Sora's place is his
--   Room.carry(body, spots, ids, stand, him) -> { [id] = { x, z, at } }, { id, .. }      a place for each: body = the ring with a fighter's inset; the first free spot, else the nearest free
--       place round Sora's. stand(id, x, z) -> at | nil: can he stand there (the glue's: props, the map's floor). him = { x, z }, the boss. The second list: who found none
--   Room.mark(ring, stop, x, y, z) -> x, y, z       KH2's mark for him, inside the walls he meets (ring.self); a ring without an edge: no farther out than stop
--   Room.follow(ctx, lines, ring, stop, change)     his script's marks (obj_set_pos in lines = { from, to }) through Room.mark, on the floor that is there by then: change() before each of them,
--       for the script shows the new shape and puts everybody on it within one frame
local Units, Ring
if include then Units, Ring = include("kh2sora/core/units.lua"), include("kh2sora/core/ring.lua") else Units, Ring = require("kh2sora.core.units"), require("kh2sora.core.ring") end
local Room = {}

Room.GAP = 100 -- cm between two fighters. DATA B_EX140_LV99.bdx L16519 to L17217: his friends stand 100 beside Sora
local LEAST = 0.85 -- of GAP: two whom a wall has pressed nearer to each other (ours; a player is 81 cm wide)
local HIM = 250 -- cm from him, for a place that is not KH2's (ours; KH2's nearest is 250, the square)
local FAR = 16 -- steps of half a GAP that are looked round (ours: 8 m; the shapes are 6 m deep and more)

function Room.spots(party, dir)
	local out = {}
	for i, p in ipairs(party or {}) do
		local x, _, z = Ring.turned(dir, -p[1], 0, p[3])
		out[i] = { x = x, z = z }
	end
	return out
end

function Room.order(ids, who)
	local out = {}
	for _, id in ipairs(ids) do table.insert(out, id == who and 1 or #out + 1, id) end
	return out
end

local function drawn_in(ring, x, z) -- (Ring.clamp keeps ring.inset)
	local gx, gy = Ring.to_gmod(ring, x, 0, z)
	local c = Ring.clamp(ring, nil, { x = gx, y = gy, z = ring.z })
	local rx, _, rz = Ring.from_gmod(ring, c.x, c.y, c.z)
	return rx, rz
end

local steps
local function around() -- the nearest first
	if steps then return steps end
	steps = {}
	for a = -FAR, FAR do for b = -FAR, FAR do steps[#steps + 1] = { a * Room.GAP / 2, b * Room.GAP / 2, a * a + b * b } end end
	table.sort(steps, function(p, q)
		if p[3] ~= q[3] then return p[3] < q[3] end
		if p[1] ~= q[1] then return p[1] < q[1] end
		return p[2] < q[2]
	end)
	return steps
end

function Room.carry(body, spots, ids, stand, him)
	local got, lost, taken, used = {}, {}, {}, {}
	local function free(x, z)
		for _, p in ipairs(taken) do if (p.x - x) ^ 2 + (p.z - z) ^ 2 < (LEAST * Room.GAP) ^ 2 then return false end end
		return true
	end
	local function try(id, x, z, away)
		x, z = drawn_in(body, x, z)
		if not free(x, z) or away and (x - him.x) ^ 2 + (z - him.z) ^ 2 < HIM ^ 2 then return false end
		local at = stand(id, x, z)
		if not at then return false end
		got[id] = { x = x, z = z, at = at }
		taken[#taken + 1] = got[id]
		return true
	end
	for _, id in ipairs(ids) do
		local done = false
		for i, s in ipairs(spots) do
			if not used[i] and not done and try(id, s.x, s.z) then used[i], done = true, true end
		end
		if not done and spots[1] then
			local x, z = drawn_in(body, spots[1].x, spots[1].z)
			for _, s in ipairs(around()) do
				if try(id, x + s[1], z + s[2], true) then done = true break end
			end
		end
		if not done then lost[#lost + 1] = id end
	end
	return got, lost
end

local own = {}
function Room.mark(ring, stop, x, y, z)
	if ring.edge then
		own.x, own.y, own.z, own.r, own.edge, own.c, own.s, own.inset = ring.x, ring.y, ring.z, ring.r, ring.edge, ring.c, ring.s, ring.self
		local mx, mz = drawn_in(own, x, z)
		return mx, y, mz
	end
	local d = math.sqrt(x * x + z * z)
	if stop and d > stop then x, z = x * stop / d, z * stop / d end
	return x, y, z
end

function Room.follow(ctx, lines, ring, stop, change)
	local placed = ctx.placed
	function ctx.placed(pc, x, y, z)
		x, y, z = placed(pc, x, y, z)
		if not (pc and pc >= lines[1] and pc < lines[2]) then return x, y, z end
		change()
		return Room.mark(ring, stop, x, y, z)
	end
end

return Room
