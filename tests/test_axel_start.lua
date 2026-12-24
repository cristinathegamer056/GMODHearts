-- KH2's start scene on a build of the player's own (Data Axel plan Task 20): the event in either boss's gen, and Axel's script beside it. Opt-in: KH2SORA_AXEL_GEN =
-- a build's lua/kh2sora/gen/boss_axel.lua (PC or PS2, never git), with boss_roxas.lua beside it. Without it one SKIP line.
local check = require("lib.check")
local Sim = require("lib.axel_sim")

check.run("the made-up fighters begin on the start places when the boss has them", function()
	local def = require("kh2sora.core.bosstest").def()
	def.start_at = { 165, 185 }
	local s = Sim.new(def, { n = 8 })
	for _, p in ipairs(s.who) do check.near(math.sqrt((p.x - s.boss.pos.x) ^ 2 + (p.z - s.boss.pos.z) ^ 2), 350, 1e-6) end
	check.near(s.who[1].z, 185, 1e-6); check.near(s.boss.pos.z, -165, 1e-6)
end)

local REAL = os.getenv("KH2SORA_AXEL_GEN")
if not REAL or REAL == "" then print("SKIP the start scene of a build: KH2SORA_AXEL_GEN is not set") return end
local BossGen, I, EvCam, Fight = require("kh2sora.core.bossgen"), require("kh2sora.core.bossintro"), require("kh2sora.core.evcam"), require("kh2sora.core.bossfight")
local U = require("kh2sora.core.units")
local defs = {}
for _, name in ipairs({ "axel", "roxas" }) do defs[name] = assert(BossGen.def(name, dofile((REAL:gsub("boss_axel%.lua$", "boss_" .. name .. ".lua"))))) end
local CUTS = { 78, 118, 156, 200, 242 }

check.run("both: 300 GFR, six shots, the cuts on their pictures, the fades with three of them, KH2's own camera at the end", function()
	for name, d in pairs(defs) do
		local s = assert(d.start, name .. ": no start scene in this build")
		check.near(I.len(s), 5, 1e-9); check.eq(s.home, 282); check.eq(s.smear, 280); check.eq(#d.start_at, 2)
		for i, c in ipairs(CUTS) do
			local a, b = I.part(s, I.clock(s, c - 0.01)), I.part(s, I.clock(s, c + 0.12))
			check.eq(a ~= b, true, name .. " cut at " .. c); check.eq(I.part(s, I.clock(s, (CUTS[i + 1] or 282) - 0.01)), b, "no other before the next")
			check.eq((I.fade(s, c)), (c == 118 or c == 156) and 0 or 1)
		end
		-- (the event's own last picture: 4.2 m behind him, 2.51 m up, looking at 1.7 m)
		local v = EvCam.view(s, 300, { x = 0, y = 0, z = 0 }, 0)
		check.near(v.eye.x, U.khcm_to_u(-420), 0.05); check.near(v.eye.z, U.khcm_to_u(251.2), 0.05); check.near(v.look.x, 0, 0.05); check.near(v.look.z, U.khcm_to_u(170), 0.05)
	end
end)

check.run("the shots look at who they are for, whoever of 8 it is: he is 350 cm ahead of each", function()
	for name, d in pairs(defs) do
		local function look(g) local v = EvCam.at(d.start, I.clock(d.start, g)); return math.sqrt(v[4] ^ 2 + v[6] ^ 2), math.sqrt(v[4] ^ 2 + (v[6] - 350) ^ 2) end
		for g, who in pairs({ [170] = "he", [190] = "he", [250] = "he", [210] = "Sora", [230] = "Sora" }) do
			local sora, he = look(g); check.eq(who == "he" and he < 110 or who == "Sora" and sora < 110, true, ("%s %d: %.0f / %.0f"):format(name, g, sora, he))
		end
	end
end)

-- KH2's picture is 41.5 degrees high; at 4:3 (the narrowest) a point is in it when both its places are within -1 .. 1. In the frame of the shots: x his left, z ahead
local function seen(v, x, y, z)
	local f, r, u = { v[4] - v[1], v[5] - v[2], v[6] - v[3] }, nil, nil
	local function unit(a) local l = math.sqrt(a[1] ^ 2 + a[2] ^ 2 + a[3] ^ 2); return { a[1] / l, a[2] / l, a[3] / l } end
	local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
	f = unit(f); r = unit({ -f[3], 0, f[1] })
	u = { r[2] * f[3] - r[3] * f[2], r[3] * f[1] - r[1] * f[3], r[1] * f[2] - r[2] * f[1] }
	local p, t = { x - v[1], y - v[2], z - v[3] }, math.tan(math.rad(v[8]) / 2)
	local d = dot(p, f)
	return d > 0 and math.abs(dot(p, r) / d / t) < 4 / 3 and math.abs(dot(p, u) / d / t) < 1
end
check.run("the first shot has the boss and all of 1, 4 and 8 in the caller's picture, head to foot; no friend within 1 m of the camera before the last shot, whose flight past his shoulder passes the next one at 32 cm", function()
	for name, d in pairs(defs) do
		local at, spots = d.start_at, I.spots(d.start_at, 0)
		for _, n in ipairs({ 1, 4, 8 }) do
			for g = 0, 281, 1 do
				local v = EvCam.at(d.start, I.clock(d.start, g))
				if g > 0 and g < 78 then check.eq(seen(v, 0, 5, 350) and seen(v, 0, 185, 350), true, name .. ": the boss") end
				for i = 1, n do
					local x, z = -spots[i].x, at[2] - spots[i].z
					if g > 0 and g < 78 then check.eq(seen(v, x, 5, z) and seen(v, x, 165, z), true, ("%s: fighter %d of %d at %d"):format(name, i, n, g)) end
					if i > 1 then check.eq(math.sqrt((v[1] - x) ^ 2 + (v[3] - z) ^ 2) > (g < 242 and 100 or 30), true, ("%s: fighter %d at %d"):format(name, i, g)) end
				end
			end
			for i = 1, n do check.eq(math.sqrt(spots[i].x ^ 2 + spots[i].z ^ 2) < 607, true) end
		end
	end
end)

check.run("Axel: voice 28 at 72, the whirl (207) at 242, and his lighting blow meets nobody on the start places, before 300 or after; 1, 4 and 8", function()
	local def = defs.axel
	for _, n in ipairs({ 1, 4, 8 }) do
		for seed = 1, 3 do
			local first, lit, voice = nil, nil, nil
			local s = Sim.new(def, { n = n, seed = seed, attack = function() return false end, goal = function(s, id) return s.who[id].x, s.who[id].z end,
				answer = function(s, h) first = first or s.f - 1; check.eq(h.row ~= 1984, true, "the lighting"); return "hurt" end })
			check.near(s.boss.pos.z, -165, 1e-6); check.near(s.boss.pos.x, 0, 1e-6)
			for _ = 1, 420 do
				s:step()
				for _, e in ipairs(s.events) do if e[1] == "voice" and not voice then voice = { s.f - 1, e[2] } end end
				for _, r in ipairs(Fight.attacks_live(s.fight)) do if r.atkp_row == 1984 then lit = lit or s.f - 1 end end
				if s.f == 242 then check.near(s.boss.pos.z, -165, 1e-3, "he has not moved") end
			end
			check.eq(voice[1] .. ":" .. voice[2], "72:28"); check.eq(s.slots[2][1] - 1 .. ":" .. s.slots[2][2], "242:207")
			check.eq(lit ~= nil and lit > 242 and lit < 300, true, "it begins in the scene: " .. tostring(lit)); check.eq(first == nil or first >= 300, true)
		end
	end
end)
