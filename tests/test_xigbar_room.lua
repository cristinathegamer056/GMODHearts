-- core/xigbar_room.lua: who stands where when Data Xigbar's room changes its shape (four members plan, G2). Rooms of our own, no KH2 data.
local check = require("lib.check")
local Ring, Room = require("kh2sora.core.ring"), require("kh2sora.core.xigbar_room")
local X = require("lib.xigbar_fix")
local U, cm = require("kh2sora.core.units").khcm_to_u, require("kh2sora.core.units").u_to_khcm
local DIRS = { 0, 1.1, -2.5 }
-- a ring dressed as the server does it (sv_ring.lua RingRoom), and the same for a fighter's body
local function room(n, dir, clip)
	local p = Ring.plans(X.room().xigbar)[n]
	local S = Ring.room({ GetRingEdge = function() return Ring.plan_text(90, p, false, clip) end })
	local yaw = math.deg(math.pi - dir) -- (from Sora to him in GMod's axes: sv_boss.lua spawnBody)
	local ring = Ring.dress({ x = 50, y = -20, z = 5, r = U(clip or 1500), self = U(130) }, S.edge, yaw)
	return ring, Ring.dress({ x = 50, y = -20, z = 5, r = ring.r }, S.edge, yaw, S.inset), p
end
local function ids(n) local t = {}; for i = 1, n do t[i] = 10 + i end return t end
local function apart(got, least)
	for a, p in pairs(got) do for b, q in pairs(got) do if a ~= b then check.eq((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2 >= least ^ 2, true, a .. " in " .. b) end end end
end
local function on_floor(r, got, inset) for id, p in pairs(got) do local x, y = Ring.to_gmod(r, p.x, 0, p.z); check.eq(cm(Ring.depth(r, x, y)) >= inset - 0.5, true, id .. " " .. cm(Ring.depth(r, x, y))) end end

check.run("everybody on floor that is there, a body's width from walls and holes, nobody in another, the one he aims at on Sora's place; however the fight lies", function()
	for _, dir in ipairs(DIRS) do for n = 1, 8 do
		local ring, body, p = room(1, dir)
		local got, lost = Room.carry(body, Room.spots(p.party, dir), Room.order(ids(n), 10 + n), function(_, x, z) return { x, z } end, { x = 0, z = -500 })
		local c = 0; for _ in pairs(got) do c = c + 1 end
		check.eq(c, n); check.eq(#lost, 0); on_floor(ring, got, 90); apart(got, 85)
		local s = p.party[1]; local x, _, z = Ring.turned(dir, -s[1], 0, s[3])
		check.near(got[10 + n].x, x, 0.5); check.near(got[10 + n].z, z, 0.5)
	end end
end)
check.run("left is left: a place beside a hole that lies on the left alone is on the floor, its mirror image is not", function()
	for _, dir in ipairs(DIRS) do
		local gen = X.room().xigbar
		gen.shapes[2].holes = { { 500, 200, 200, 200, 200, -200, 500, -200 } } -- { left, ahead } .. : from 200 to 500 on the left
		local p = Ring.plans(gen)[1]
		local S = Ring.room({ GetRingEdge = function() return Ring.plan_text(90, p, false) end })
		local ring = Ring.dress({ x = 50, y = -20, z = 5, r = U(1500) }, S.edge, math.deg(math.pi - dir))
		local function deep(left) local s = Room.spots({ { left, 0, 0 } }, dir)[1]; return cm(Ring.depth(ring, Ring.to_gmod(ring, s.x, 0, s.z))) end
		check.eq(deep(-350) > 0, true, "right: floor"); check.eq(deep(350) < 0, true, "left: the hole")
	end
end)
check.run("a place where nobody can stand (a prop): the next free one; none at all: that fighter is named, the others stand", function()
	local _, body, p = room(1, 0.4)
	local spots = Room.spots(p.party, 0.4)
	local first = spots[1]
	local function clear(_, x, z) return (x - first.x) ^ 2 + (z - first.z) ^ 2 > 150 ^ 2 and true or nil end
	local got, lost = Room.carry(body, spots, ids(8), clear, { x = 0, z = 0 })
	check.eq(#lost, 0); for _, q in pairs(got) do check.eq(clear(nil, q.x, q.z), true) end
	on_floor(body, got, 90); apart(got, 85)
	got, lost = Room.carry(body, spots, ids(3), function(id) return id ~= 12 and true or nil end, { x = 0, z = 0 })
	check.eq(table.concat(lost, ","), "12"); check.eq(got[11] ~= nil and got[13] ~= nil, true)
end)
check.run("places KH2 has farther out than a small ring reaches: inside it, still apart, not in him", function()
	for _, dir in ipairs(DIRS) do
		local ring, body = room(0, dir, 600)
		local far = {}; for i = 1, 8 do far[i] = { 1200 + 10 * i, 0, (i - 4) * 60 } end
		local got, lost = Room.carry(body, Room.spots(far, dir), ids(8), function() return true end, { x = 0, z = 0 })
		check.eq(#lost, 0); on_floor(ring, got, 90); apart(got, 85)
		for _, q in pairs(got) do check.eq(q.x ^ 2 + q.z ^ 2 >= 200 ^ 2, true) end
	end
end)
check.run("his own mark: KH2's where the shape has it, else drawn in to where he fits; a build without the shape: as far as he walks", function()
	for _, dir in ipairs(DIRS) do
		local ring = room(1, dir)
		local x, y, z = Room.mark(ring, 690, Ring.turned(dir, 0, -200, -500))
		local wx, _, wz = Ring.turned(dir, 0, 0, -500); check.near(x, wx, 0.5); check.near(z, wz, 0.5); check.eq(y, -200)
		x, y, z = Room.mark(ring, 690, Ring.turned(dir, 1200, -200, 150))
		local gx, gy = Ring.to_gmod(ring, x, 0, z); check.near(cm(Ring.depth(ring, gx, gy)), 130, 0.5)
		x, y, z = Room.mark({ x = 0, y = 0, z = 0, r = U(780) }, 690, Ring.turned(dir, 1200, -200, 150)); check.near(math.sqrt(x * x + z * z), 690, 0.01); check.eq(y, -200)
	end
end)
check.run("the way his script puts people: the room changes at the first mark, not a frame later; his ledge and all other places stay as they are", function()
	local ring, n = room(1, 0), 0
	local ctx = { placed = function(_, x, y, z) return x, y, z end }
	Room.follow(ctx, { 100, 200 }, ring, 690, function() n = n + 1 end)
	check.eq(ctx.placed(350, 0, -800, 1900), 0); check.eq(select(3, ctx.placed(350, 0, -800, 1900)), 1900); check.eq(ctx.placed(nil, 5000, 0, 0), 5000); check.eq(n, 0)
	local x = ctx.placed(150, 1200, 0, 0); check.eq(n, 1); check.eq(x < 700, true)
end)
