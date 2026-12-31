-- The rooms of Data Saix, Xaldin and Larxene in a whole call on a server (sv_boss.lua, sv_ring.lua, core/boss_<name>.lua; four members plan, X4): KH2's walls where the map has the ground for them, a
-- circle where it has not; where the fighters stand, are kept and come in from; the places of his script inside the room. Made-up rooms, scripts and numbers, no KH2 data; the player's own tables:
-- KH2SORA_ROOMS_GEN=<a build's lua/kh2sora/gen folder>.
setfenv(1, require("lib.svboss_stub"))
local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
local BossGen, Ring, Units = require("kh2sora.core.bossgen"), require("kh2sora.core.ring"), require("kh2sora.core.units")
local U, CM = Units.khcm_to_u, Units.u_to_khcm
local own = { saix = require("kh2sora.core.boss_saix"), xaldin = require("kh2sora.core.boss_xaldin"), larxene = require("kh2sora.core.boss_larxene") }
local function round(r) local t = {} for i = 1, 72 do t[i] = r end return t end
local function box(w, l) return { { w, l }, { w, -l }, { -w, -l }, { -w, l } } end -- { left, ahead }
local ROOMS = {
	saix = { edge = round(1400), walls = box(1200, 1400), cam = round(2000) },
	xaldin = { edge = round(700), walls = box(770, 2550), cam = round(2600), camera = { low = box(750, 2540), high = box(1400, 2560), from = 160 } },
	larxene = { edge = round(845), cam = round(1250) },
}
local rooms, F = ROOMS, nil
for name in pairs(own) do cv["kh2sora_feature_" .. name] = "1" end
cv.kh2sora_feature_bosses, cv.kh2sora_debug_boss, cv.kh2sora_boss_visit, cv.kh2sora_boss_ring = "1", "1", "0", "500"
KH2Sora.GenLoad = { read = function(_, rel) local n = rel:match("arena_(%w+)%.lua$"); return n and rooms[n] and { v = 1, [n] = rooms[n] } or nil end, ready = function() end, when = function() end }
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()

local function def(name)
	local d = BossTest.def()
	d.name, d.label = name, BossGen.LABELS[name]
	d.bdx = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "halt" }, { "b", "main" } }, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	d.modes, d.ring, d.stop, d.stop_self = { data = true }, BossGen.RING[name], BossGen.STOP[name], true
	d.start = { len = 1, shots = {} } -- (its scene decides that they are put in their places)
	d.start_at = BossGen.START[name]
	own[name].def(d, {})
	d.kin_frame, d.kin, d.wired, d.proxied = nil, nil, nil, nil
	d.glue = function() return { start = function(f) F = f end } end
	return d
end
local real -- sv_ring.lua's own, once it is there
local function spawn(name, n, room, places)
	for _, e in ipairs(made) do if not e.removed then e:Remove() end end
	KH2Sora.BossRegister(name, def(name))
	players, F = {}, nil
	for i = 1, n do
		local p = i == 1 and p1 or i == 2 and p2 or mkply(60 + i, 0, 0)
		players[i] = p
		local a = 2 * math.pi * i / n + 0.4
		p.pos, p.alive, p.hp, p.nw2, p.eye = places and places[i] or Vector(90 * math.cos(a), 90 * math.sin(a), 0), true, 100, {}, nil
	end
	if KH2Sora.RingFind then
		real = real or KH2Sora.RingFind
		KH2Sora.RingFind = function(at, _, r) if r and r > (room or 1e9) then return nil, "blocked" end return { x = 0, y = 0, z = 0, r = r or 500 } end
	end
	logs, chat, now = {}, {}, now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { name, "data" })
	return made[#made]
end
spawn("larxene", 1) -- (its files are loaded with the first)
local function no_error() check.eq(count("ERROR"), 0, has("ERROR")) end

for _, name in ipairs({ "saix", "xaldin", "larxene" }) do
	check.run(name .. ": the map has the ground: the walls of his room for everybody, all stand inside them, he too (1, 4, 8 fighters)", function()
		for _, n in ipairs({ 1, 4, 8 }) do
			local b = spawn(name, n)
			check.eq(F ~= nil, true, has("ERROR")); no_error()
			check.near(F.ring.r, U(BossGen.RING[name]), 1e-3); check.eq(F.ring.edge ~= nil, true, "his walls"); check.eq((b:GetRingEdge() or "") ~= "", true, "and every client's")
			check.near(F.room.inset, U(BossGen.EDGE[name].fighter), 1e-6); check.near(F.ring.self, U(BossGen.EDGE[name].self), 1e-6); check.eq(F.ring.stop, nil)
			local c = 0; for _ in pairs(F.ply) do c = c + 1 end; check.eq(c, n)
			for i, p in ipairs(players) do check.eq(Ring.depth(F.room, p.pos.x, p.pos.y) >= F.room.inset - 0.01, true, n .. " fighters, " .. i .. " at " .. CM(Ring.depth(F.room, p.pos.x, p.pos.y))) end
			check.eq(Ring.depth(F.ring, b:GetPos().x, b:GetPos().y) >= F.ring.self - 0.01, true, "he")
			local at = BossGen.START[name]
			local q = b:GetPos(); check.near(CM(math.sqrt((p1.pos.x - q.x) ^ 2 + (p1.pos.y - q.y) ^ 2)), at[1] + at[2], 2, "as far from each other as in KH2")
			run(b, 3); no_error()
		end
	end)
	check.run(name .. ": no ground for it: a circle, no walls, and it stops where that circle's fighters stop (1, 4, 8 fighters)", function()
		for _, n in ipairs({ 1, 4, 8 }) do
			local least = name == "saix" and U(1096) or name == "larxene" and 300 or 500
			cv.kh2sora_boss_ring = tostring(least); local rr = KH2Sora.RingRadius; KH2Sora.RingRadius = function() return least end
			local b = spawn(name, n, least + 1)
			KH2Sora.RingRadius = rr; cv.kh2sora_boss_ring = "500"
			check.eq(F ~= nil, true, has("ERROR")); check.near(F.ring.r, least, 1e-3); check.eq(F.ring.edge, nil); check.eq(b:GetRingEdge() or "", ""); no_error()
			local c = KH2Sora.RingClamp(F.room, nil, Vector(9000, 0, 0)); check.near(CM(math.sqrt(c.x ^ 2 + c.y ^ 2)), math.min(CM(least), BossGen.stop(name, CM(least))), 0.2)
			run(b, 3); no_error()
		end
	end)
end

check.run("the bridge is a hall: along it they go to its end, across it to the wall, never through; who stood beside it when he was called comes in (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local b = spawn("xaldin", n)
		local ring = Ring.wear({ x = F.ring.x, y = F.ring.y, z = F.ring.z, r = F.ring.r, ent = b }) -- what every player's own mover asks (sh_move.lua)
		local a = math.rad(b:GetRingYaw()); local ax, ay = math.cos(a), math.sin(a)
		local function walk(x, y, dx, dy, steps)
			for _ = 1, steps do
				local to = { x = x + dx, y = y + dy, z = 0 }
				local hx, hy = Ring.hold(ring, { x = x, y = y, z = 0 }, to)
				x, y = hx or to.x, hy or to.y
			end
			return x * ax + y * ay, y * ax - x * ay -- ahead, left
		end
		for s = -1, 1, 2 do
			local ahead, left = walk(0, 0, 8 * ax * s, 8 * ay * s, 400); check.near(CM(ahead) * s, 2550 - 90, 1); check.near(left, 0, 1)
			ahead, left = walk(0, 0, -8 * ay * s, 8 * ax * s, 400); check.near(CM(left) * s, 770 - 90, 1); check.near(ahead, 0, 1)
			ahead, left = walk(0, 0, 6 * ax - 5 * ay * s, 6 * ay + 5 * ax * s, 60); check.near(CM(left) * s, 770 - 90, 1); check.near(ahead, 360, 2, "along the wall he keeps his way")
			-- beside the bridge, inside the circle: he stands still and is brought in
			for _, d in ipairs({ 320, 500, 900 }) do
				local out = { ax * 100 - ay * d * s, ay * 100 + ax * d * s }
				check.eq(Ring.inside(F.ring, { x = out[1], y = out[2], z = 0 }), false)
				ahead, left = walk(out[1], out[2], 0, 0, 400); check.near(CM(left) * s, 770 - 90, 1, "from " .. d)
			end
		end
	end
end)

check.run("the way of the dragon, 250 beside the middle from 1800 to 1800 ahead: inside the walls by his own body, however the fight lies", function()
	local X = require("kh2sora.core.xaldin")
	for k = 0, 11 do
		local a = k * math.pi / 6 + 0.1
		spawn("xaldin", 1, nil, { Vector(90 * math.cos(a), 90 * math.sin(a), 0) })
		local dir = math.atan2(-math.sin(a), math.cos(a))
		for z = -1800, 1800, 200 do
			local x, _, zz = X.fight(dir, 250, 0, z)
			local gx, gy = Ring.to_gmod(F.ring, x, 0, zz)
			check.eq(Ring.depth(F.ring, gx, gy) >= F.ring.self, true, ("%d %d: %.0f"):format(k, z, CM(Ring.depth(F.ring, gx, gy))))
		end
	end
end)

check.run("the moon he calls to lies ahead and to the left in his room as everybody sees it, however the fight lies", function()
	for k = 0, 11 do
		local a = k * math.pi / 6 + 0.1
		local b = spawn("saix", 1, nil, { Vector(90 * math.cos(a), 90 * math.sin(a), 0) })
		local x, y, z = own.saix.moon(math.atan2(-math.sin(a), math.cos(a)))
		local gx, gy = Ring.to_gmod(F.ring, x, y, z)
		local yaw = math.rad(b:GetRingYaw()); local c, s = math.cos(yaw), math.sin(yaw)
		local dx, dy = gx - F.ring.x, gy - F.ring.y
		check.near(CM(dx * c + dy * s) / 49600, 1, 1e-3, "ahead"); check.near(CM(dy * c - dx * s) / 35000, 1, 1e-3, "left (arena `moon`)")
	end
end)

local G = os.getenv("KH2SORA_ROOMS_GEN")
if G then
	check.run("REAL: the player's own rooms: all of that with KH2's walls", function()
		rooms = {}
		for name in pairs(own) do rooms[name] = dofile(G .. "/arena_" .. name .. ".lua")[name] end
		assert(loadfile("addon/kh2sora/lua/kh2sora/sv_ring.lua"))(); real = nil
		for name in pairs(own) do
			for k = 0, 7 do
				local pl = {}
				for i = 1, 8 do local a = k + i * math.pi / 4; pl[i] = Vector(90 * math.cos(a), 90 * math.sin(a), 0) end
				local b = spawn(name, 8, nil, pl)
				check.eq(F.ring.edge ~= nil, true, name); no_error()
				for i, p in ipairs(players) do check.eq(Ring.depth(F.room, p.pos.x, p.pos.y) >= F.room.inset - 0.02, true, name .. " " .. i) end
				check.eq(Ring.depth(F.ring, b:GetPos().x, b:GetPos().y) >= F.ring.self - 0.02, true, name)
				check.eq(CM(F.ring.edge.least) >= BossGen.STOP[name] + 89, true, name .. " STOP lies in the walls"); check.eq(CM(F.ring.edge.most) <= BossGen.RING[name] + 1, true)
			end
		end
		rooms = ROOMS
	end)
end
