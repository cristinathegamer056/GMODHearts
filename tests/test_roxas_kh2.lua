-- Data Roxas exactly as KH2 where our released fight was not (Data Axel plan Task 12b; user, 2026-12-23): his take-back and his clash wait while nothing can hurt Sora
-- (obj_is_star), and Reversal pulls the held Sora round him. His own script, opt-in: KH2SORA_GEN = a build's lua/kh2sora/gen/boss_roxas.lua (PC or PS2, never git); without it SKIP.
-- The bodies' push with made-up numbers: tests/test_bosschain.lua; how far fighters go: test_bossgen, test_bosstarget, test_sv_boss; the camera: test_evcam.
local check = require("lib.check")
local GEN = os.getenv("KH2SORA_GEN")
check.run("Roxas has no table of his own any more that keeps KH2's rules from him", function()
	local G = require("kh2sora.core.bossgen")
	check.eq(G.NO_STAR, nil); check.eq(G.HELD_STILL, nil)
end)
if not GEN then print("SKIP his take-back and Reversal: KH2SORA_GEN is not set") return end

local Sim = require("lib.axel_sim")
local BossRun, BossObj, BossFight = require("kh2sora.core.bossrun"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossfight")
local def = assert(require("kh2sora.core.bossgen").def("roxas", dofile(GEN)))
local TAKE, CLASH, PULL_L, PULL_R = 246, 241, 252, 255

-- a fight of n who do not swing, up to a moment when he is about to begin something: a slide, nobody held
local function calm(n, seed, press)
	local s = Sim.new(def, { n = n, seed = seed, damage = 1, press = press, attack = function() return false end, answer = function() return "invuln" end })
	s.walk = function(self, holds) -- (those who are free stay where they are; the held one goes with the script)
		for id, p in ipairs(self.who) do
			local h = holds[id]
			p.star = math.max(0, p.star - 1)
			if h and h.place then p.x, p.z, p.yaw = h.place.x, h.place.z, h.place.yaw end
		end
	end
	s:play(3000, function() return s.f > 600 and (s.boss.act or ""):find("^slide_") ~= nil and not next(BossRun.holds(s.run)) and not BossObj.is_air(s.boss) end)
	return s
end
local function begun(s, slot, from) for _, a in ipairs(s.slots) do if a[1] > from and a[2] == slot then return a[1] end end end

check.run("take-back and clash: not while nothing can hurt the one he aims at, at the first try after it; a friend's roll changes nothing; 1, 4 and 8 fighters, 5 seeds", function()
	for _, c in ipairs({ { "atk_torikaeshi", TAKE }, { "atk_duelbaut_a", CLASH } }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			for seed = 1, 5 do
				local w = ("%s, %d fighters, seed %d: "):format(c[1], n, seed)
				local function try(star) -- star(s, id) -> is he untouchable in this frame
					local s = calm(n, seed)
					local from, first = s.f, nil -- first = the first try that counted: he may begin an act, and nothing protects the one he aims at
					local aim = BossFight.pick_target(s.fight)
					for _ = 1, 300 do
						local f = s.f - from
						for id = 1, n do s.who[id].star = star(f, id, aim) and 2 or 0 end
						if not begun(s, c[2], from) and f % 5 == 0 and not BossObj.is_air(s.boss) and BossObj.act_start(s.boss, c[1]) then
							s.fight.pick, s.fight.pick_th = aim, s.boss.act_th
							if not star(f, aim, aim) then first = first or f end
						end
						s:step()
						if begun(s, c[2], from) then break end
					end
					check.eq(#s.log, 0, w .. tostring(s.log[1]))
					local b = begun(s, c[2], from)
					return b and b - from, first
				end
				local free, first = try(function() return false end)
				check.eq(free ~= nil and free - first <= 1, true, w .. "nobody rolls: at the first try")
				check.eq(try(function(_, id, aim) return id ~= aim end), free, w .. "the others roll")
				check.eq(try(function(_, id, aim) return id == aim end), nil, w .. "he rolls all the time")
				local late, first2 = try(function(f, id, aim) return id == aim and f < 60 end)
				check.eq(late ~= nil and first2 >= 60 and late - first2 <= 1, true, ("%sover after 60: at %s, the first free try %s"):format(w, tostring(late), tostring(first2)))
			end
		end
	end
end)

check.run("he himself stops at 1156 cm as Sora does (EXE, his mover's kind 1; his script never sets flag 0): pushed, in his own acts, in the air; not while he hangs on Sora nor where his script puts him", function()
	local s, far, n = calm(1, 1), 0, 0
	local o = s.boss
	o.pos.x, o.pos.z = 1150, 0
	for _ = 1, 40 do BossObj.shove(o, 10, 0); s:step(); far = math.max(far, s:dist()) end
	check.eq(far <= 1156.01 and far > 1150, true, "pushed: " .. far)
	-- fights at the rim: Sora stands there, he comes with every act he has
	far = 0
	for seed = 1, 6 do
		s = Sim.new(def, { seed = seed, damage = 1, press = { [675] = true }, attack = function(t) return t.f % 1500 < 250 end, answer = function() return "invuln" end,
			goal = function(t) local a = t.f / 500; return 1150 * math.sin(a), 1150 * math.cos(a) end })
		s:play(6000, function() if not s.boss.attach then far = math.max(far, s:dist()); if s:dist() > 1155.5 then n = n + 1 end end end)
		check.eq(#s.log, 0, tostring(s.log[1]))
	end
	check.eq(far <= 1156.01 and n > 50, true, ("in a fight: at most %.2f, at the wall in %d frames"):format(far, n))
	-- attached: his place is Sora's (KH2: no mover runs)
	s = calm(1, 1); o = s.boss
	BossObj.act_start(o, "atk_torikaeshi"); s:play(5)
	local p = s.run.world.obj(BossFight.handle(s.fight, 1))
	check.eq(o.attach ~= nil, true); p.pos.x, p.pos.z = 1200, 0; s:play(1); check.near(s:dist(), 1200, 1, "on Sora")
	-- put farther out he is not snapped back (ours: he only comes in)
	s = calm(1, 1); s.boss.pos.x, s.boss.pos.z = 1200, 0; s:play(1); check.eq(s:dist() > 1156 and s:dist() <= 1200.01, true, "put there: " .. s:dist())
end)

-- a take-back from which Reversal is pressed -> s, who; from the frame in which the pull begins
local function reversal(n, seed)
	local s = calm(n, seed, { [675] = true })
	local who
	s:play(400, function()
		if not next(BossRun.holds(s.run)) and s.f % 5 == 0 and not BossObj.is_air(s.boss) then BossObj.act_start(s.boss, "atk_torikaeshi") end
		for id, h in pairs(BossRun.holds(s.run)) do if h.slot == PULL_L or h.slot == PULL_R then who = id end end
		return who ~= nil
	end)
	check.eq(who ~= nil, true, n .. ", seed " .. seed .. ": no Reversal")
	return s, who
end
-- The End and Reversal are for the one he holds (D-BOSS-94, D-BOSS-212): not for a friend who stands nearer (after GFR 124 of the clash he is 7.4 m from the held one) nor for who hit him last
check.run("a used command's act is about the one who used it: on whom he hangs, whom he aims at; 4 and 8 fighters, a friend nearer or the last hitter, 0, 8, 27 and 42 frames late", function()
	local BossCmd = require("kh2sora.core.bosscmd")
	for _, c in ipairs({ { 672, "atk_duelbaut_a", "rc_duelbaut" }, { 675, "atk_torikaeshi", "rc_slideturn" } }) do
		for _, n in ipairs({ 4, 8 }) do
			for _, how in ipairs({ "nearer", "last" }) do
				for _, late in ipairs({ 0, 8, 27, 42 }) do
					for seed = 1, 6 do
						local w = ("%d, %d fighters, a friend %s, %d frames late, seed %d: "):format(c[1], n, how, late, seed)
						local s, me = calm(n, seed), nil
						local walk = s.walk
						s.walk = function(self, holds)
							walk(self, holds)
							for id, p in ipairs(self.who) do
								if me and id ~= me then
									local r = how == "nearer" and 100 or 900
									p.x, p.z = self.boss.pos.x + r * math.sin(id * 2.1), self.boss.pos.z + r * math.cos(id * 2.1)
								end
							end
						end
						BossObj.act_start(s.boss, c[2]); s:play(3); me = next(BossRun.holds(s.run))
						check.eq(me ~= nil, true, w .. "held")
						local last, slot
						s:play(300, function()
							local v = { BossCmd.view(s.fight, me) }
							for i = 1, 5 do if v[i] == c[1] then last, slot = s.f, i - 1 end end
							return last and s.f >= last + late
						end)
						if how == "last" then BossRun.hit_boss(s.run, me % n + 1, 1, 0, 0, {}) end
						check.eq(BossRun.press(s.run, me, c[1], slot, 42), true, w .. "taken"); s:play(2)
						check.eq(s.boss.act, c[3], w)
						for _ = 1, 25 do
							check.eq(BossFight.pick_target(s.fight), me, w .. "whom he aims at"); BossFight.repick(s.fight)
							if c[1] == 672 then check.eq(s.boss.attach and BossFight.id_of(s.fight, s.boss.attach[1]), me, w .. "on whom he hangs") end
							s:play(1)
						end
						-- when it is over rule 7 picks again
						s:play(400, function() return next(BossRun.holds(s.run)) == nil end)
						s:play(2); BossFight.repick(s.fight)
						if how == "nearer" then s:play(1); check.eq(BossFight.pick_target(s.fight) ~= me, true, w .. "after it the nearest") end
						check.eq(#s.log, 0, w .. tostring(s.log[1]))
					end
				end
			end
		end
	end
end)

local function dist(ax, az, bx, bz) return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2) end

check.run("Reversal: pushed apart 75 / 15 cm, then 50 cm a GFR, x 0.83 each, for 30 GFR, round him and toward 150 cm; he looks at Roxas; nobody else moves; 1, 4 and 8 fighters, 10 seeds", function()
	local far, farthest = 0, 0
	for _, n in ipairs({ 1, 4, 8 }) do
		for seed = 1, 10 do
			local w = ("%d fighters, seed %d: "):format(n, seed)
			local s, who = reversal(n, seed)
			local others = {}
			for id = 1, n do others[id] = { s.who[id].x, s.who[id].z } end
			local o, p = s.boss.pos, BossRun.holds(s.run)[who].place
			local x0, z0 = o.x + 15, o.z -- (where both stood)
			local slot = BossRun.holds(s.run)[who].slot
			local speed, x, z = 50, x0 + 75, z0
			for g = 0, 39 do
				local h = BossRun.holds(s.run)[who]
				check.eq(h ~= nil and h.slot, slot, w .. "held, GFR " .. g)
				if g == 0 then -- (the script's thread began with the press: its first step has no direction yet)
					check.near(h.place.x, x, 1e-2, w .. "pushed"); check.near(h.place.z, z, 1e-2, w); check.near(o.x, x0 - 15, 1e-2)
				else
					local d = dist(h.place.x, h.place.z, x, z)
					speed = 50 * 0.83 ^ g
					check.near(d, g < 30 and speed or 0, 0.02, w .. "his step in GFR " .. g)
					if g < 30 then -- the way his script says: from Roxas, turned by 15 degrees, a tenth nearer to 150 cm
						local vx, vz = x - o.x, z - o.z
						local r = math.sqrt(vx * vx + vz * vz)
						local a = math.atan2(vx, vz) + (slot == PULL_L and -1 or 1) * math.rad(15)
						local k = 150 + (r - 150) * 0.9
						local tx, tz = o.x + k * math.sin(a) - x, o.z + k * math.cos(a) - z
						local l = math.sqrt(tx * tx + tz * tz)
						check.near((h.place.x - x) * tx / l + (h.place.z - z) * tz / l, speed, 0.02, w .. "which way, GFR " .. g)
						check.near(math.cos(h.place.yaw - math.atan2(-vx, -vz)), 1, 1e-4, w .. "he looks at him, GFR " .. g)
					end
				end
				x, z = h.place.x, h.place.z
				s:step()
				if g < 39 and not BossRun.holds(s.run)[who] then check.eq(g >= 38, true, w .. "free at " .. g); break end
			end
			local go = dist(x, z, x0, z0)
			far, farthest = far + go, math.max(farthest, go)
			s:play(5); check.eq(BossRun.holds(s.run)[who], nil, w .. "free at its end")
			for id = 1, n do if id ~= who then check.eq(dist(s.who[id].x, s.who[id].z, others[id][1], others[id][2]) < 1e-6, true, w .. "a friend moved") end end
			check.eq(#s.log, 0, w .. tostring(s.log[1]))
		end
	end
	print(("REAL Reversal: 30 of them, Sora ends %.0f cm from where it began on average, %.0f at most"):format(far / 30, farthest))
end)

check.run("Reversal beside a wall and at the end of the room: the glue's step is asked every GFR and the pull ends there; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, what in ipairs({ "wall", "edge" }) do
			local s = calm(n, 3, { [675] = true })
			local wall, asked = nil, 0
			s.run.held_step = function(_, x, _, z, tx, ty, tz)
				wall, asked = wall or (what == "wall" and { x + 30 } or { math.sqrt(x * x + z * z) + 20 }), asked + 1
				if what == "wall" then return math.min(tx, wall[1]), ty, tz end
				local d = math.sqrt(tx * tx + tz * tz)
				local k = d > wall[1] and wall[1] / d or 1
				return tx * k, ty, tz * k
			end
			BossObj.act_start(s.boss, "atk_torikaeshi")
			s:play(160, function()
				for _, h in pairs(BossRun.holds(s.run)) do
					if wall and h.place then check.eq((what == "wall" and h.place.x or math.sqrt(h.place.x ^ 2 + h.place.z ^ 2)) <= wall[1] + 1e-3, true, n .. ": over the " .. what) end
				end
			end)
			check.eq(asked >= 30, true, n .. " " .. what .. ": " .. asked)
		end
	end
end)

check.run("the take-back itself and the clash with The End are as they were: he hangs on Sora and neither is pushed or pulled; 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, act in ipairs({ "atk_torikaeshi", "atk_duelbaut_a" }) do
			for seed = 1, 3 do
				local s, k, moved = calm(n, seed), 0, 0
				BossObj.act_start(s.boss, act)
				local at
				s:play(400, function()
					for id, h in pairs(BossRun.holds(s.run)) do
						if h.place then
							at = at or { id, h.place.x, h.place.z }
							k = k + 1; moved = math.max(moved, dist(h.place.x, h.place.z, at[2], at[3]))
						end
					end
					return at ~= nil and next(BossRun.holds(s.run)) == nil
				end)
				check.eq(k > 100, true, act .. ": held " .. k); check.eq(moved < 1e-6, true, act .. ": moved " .. moved)
			end
		end
	end
end)
