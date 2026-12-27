-- Data Axel's whole fight, offline (Data Axel plan Task 8): his own script, rows and motions through core/bossrun.lua, one made-up fighter
-- (tests/lib/axel_sim.lua), seeds 1 to 20. Opt-in: KH2SORA_AXEL_GEN = a build's lua/kh2sora/gen/boss_axel.lua (PC or PS2, never git); without it SKIP. About
-- 80 s a gen.
-- The default fighter plays well: he goes to the middle while he dives, where Burst Frontier is offered, and stops hitting to press what is offered. So
-- these fights say that he can be beaten and how, not how hard he is.
local check = require("lib.check")
local Sim = require("lib.axel_sim")
local BossTest = require("kh2sora.core.bosstest")
local BossCmd = require("kh2sora.core.bosscmd")
local BossRun = require("kh2sora.core.bossrun")

check.run("the made-up fighters play against a made-up boss: he moves, is hit, and is beaten", function()
	local def = BossTest.def()
	local s = Sim.new(def, { seed = 1, damage = 60, goal = function(t) return t.boss.pos.x, t.boss.pos.z + 100 end })
	check.eq(s:play(6000), "won"); check.eq(s.dealt > 0, true); check.eq(#s.log, 0, s.log[1])
end)

local REAL = os.getenv("KH2SORA_AXEL_GEN")
if not REAL then print("SKIP Data Axel's fight: KH2SORA_AXEL_GEN is not set") return end

local def = assert(require("kh2sora.core.bossgen").def("axel", dofile(REAL)))
local SEEDS = 20
local ALL = { [444] = true, [490] = true, [443] = true }
local function never() return false end
local function each(fn) for seed = 1, SEEDS do fn(seed, "seed " .. seed .. ": ") end end
local function new(seed, o) o.seed = seed; return Sim.new(def, o) end
-- the state of his fight that no test may ever see broken
local function sound(s, w)
	for _, l in ipairs(s.log) do error(w .. l, 2) end
	check.eq(s.far <= 700.01, true, w .. "he left the ring: " .. s.far)
	check.eq((s.leapt or 0) < 1099, true, w .. "past his flames: " .. (s.leapt or 0))
end
local function count(l, k, v) local n = 0; for _, e in ipairs(l) do if e[k] == v then n = n + 1 end end return n end
-- the acts from frame f on, those that end in the frame they begin are not in it
local function after(s, f) local l = {}; for _, a in ipairs(s.acts) do if a[1] > f then l[#l + 1] = a[2] end end return l end
-- how many GFR after frame f that act began | nil
local function begins(s, name, f) for _, a in ipairs(s.acts) do if a[1] > f and a[2] == name then return a[1] - f end end end
local FLINCHED = 60 -- GFR: his flinch, which an act waits for; a hit in the last part of an armoured move: less
-- the whole chain without taking HP: he is hit until he breaks out and dives; at the end the floor is out
local function chain(s, w)
	local o = s.o
	local dmg, press, att = o.damage, o.press, o.attack
	o.damage, o.press, o.attack = 0, ALL, nil
	s:play(9000, function() return not s:fire() end)
	check.eq(s:fire(), false, w .. "the floor is out")
	o.damage, o.press, o.attack = dmg, press, att
end
local FLINCH = { react = 3, ks1 = 50, kills = false }
local LAST = { react = 7, ks1 = 3, ks2 = 45, kills = true }

check.run("start: he stands 242 GFR, then 207; nobody can beat him from the first frame on; the first attack is a slice or a burst", function()
	local first = {}
	each(function(seed, w)
		local s = new(seed, { attack = never })
		check.eq(s:fire(), true, w .. "before the first frame")
		s:play(420, function() check.eq(s:fire(), true, w .. s.f); return #s.acts > 1 end)
		check.eq(s.slots[1][2], 0, w); check.eq(s.slots[2][2], 207, w); check.eq(s.slots[2][1] - s.slots[1][1], 242, w)
		local a = s.acts[2][2]
		check.eq(a == "atk_slice" or a == "atk_burst", true, w .. a)
		first[a] = (first[a] or 0) + 1
	end)
	check.eq((first.atk_slice or 0) > 2 and (first.atk_burst or 0) > 2, true, "both are seen")
end)

check.run("his line at the start: a hit in the middle of it, and his mouth stops with the act; without one it stops after 96 GFR", function()
	local function line(at)
		local s, on, off = new(1, { attack = never })
		for _ = 1, 400 do
			if s.f == at then s:strike(1, 0, FLINCH) end
			s:step()
			for _, e in ipairs(s.events) do
				if e[1] == "face" and e[2] == 33 then if e[3] then on = on or s.f else off = off or s.f end end
			end
		end
		return on, off, s
	end
	local on, off = line(nil)
	check.eq(off - on, 96)
	for _, k in ipairs({ 1, 28, 48 }) do
		local on2, off2, s = line(on + k)
		check.eq(on2, on); check.eq(off2 ~= nil and off2 < off, true, "a hit " .. k .. " GFR into it: off at " .. tostring(off2) .. ", acts " .. tostring(s.acts[2] and s.acts[2][2]))
	end
end)

check.run("winnable: who presses all three puts the floor out in every seed and beats him with a finisher", function()
	local pressed, met = 0, 0
	each(function(seed, w)
		local s = new(seed, { press = ALL })
		local out = false
		local st = s:play(30000, function() out = out or not s:fire(); return false end)
		sound(s, w)
		check.eq(st, "won", w .. s.f .. " frames"); check.eq(out, true, w)
		check.eq(s.last, true, w .. "the last blow was a finisher"); check.eq(s:fire(), false, w)
		pressed, met = pressed + count(s.presses, 3, 444), met + count(s.blades, 3, 2034) / 2 -- (it lands twice, D-BOSS-216)
		check.eq(count(s.presses, 3, 490) >= 1 and count(s.presses, 3, 443) >= 1, true, w)
	end)
	print(("REAL winnable: 444 pressed %d times, row 2034 met him %d times"):format(pressed, met))
	check.eq(met / pressed >= 19 / 20 and pressed >= 20, true, met .. " of " .. pressed)
end)

check.run("not winnable while the floor burns, from the start and after a relighting: 1 HP, and he fights on; a plain swing never takes the last HP", function()
	each(function(seed, w)
		local s = new(seed, { damage = 100 })
		local function burn(what)
			s:play(20000, function() return s:hp() == 1 end)
			check.eq(s:hp(), 1, w .. what); check.eq(s:fire(), true, w .. what)
			local n = #s.acts
			s:play(600)
			for i = 1, 10 do
				s:play(1000, function() return s:res() > 0 end)
				local _, spared = s:strike(1, 500, LAST)
				check.eq(spared, true, w .. what .. ", finisher " .. i); check.eq(s:hp(), 1)
				s:play(30)
			end
			check.eq(s:play(1), "on", w .. what); check.eq(#s.acts > n, true, w .. what .. ": he fights on")
		end
		burn("the first fire")
		chain(s, w)
		s.o.attack = never
		s:hp(3400); s:strike(1, 900, FLINCH) -- (under 75 %; by now he may be past that line: then he relights it after 8 rounds)
		s:play(20000, function() return s:fire() end)
		check.eq(s:fire(), true, w .. "lit again")
		s.o.attack = nil
		burn("the second fire")
		sound(s, w)
	end)
	local s = new(3, {})
	chain(s, ""); s.o.attack = never; s:hp(20)
	local _, spared = s:strike(1, 500, FLINCH); check.eq(spared, true); check.eq(s:hp(), 1, "a swing that is no finisher")
	s:strike(1, 500, LAST); check.eq(s:play(1), "won")
end)

check.run("the short fight: combo, break-out, dive, Burst Frontier, combo, eight times, Overtaker left alone seven times: beaten without one storm", function()
	each(function(seed, w)
		local function dives(t) return count(t.presses, 3, 444) end
		local s = new(seed, { damage = 45,
			press = { [444] = true, [490] = function(t) return dives(t) >= 8 end, [443] = true } })
		check.eq(s:play(30000), "won", w); sound(s, w)
		check.eq(dives(s), 8, w .. "dives"); check.eq(count(s.presses, 3, 490), 1, w); check.eq(s:act("atk_disorder"), 0, w .. "storms")
		check.eq(s:act("atk_prison"), 0, w .. "nor a second lighting"); check.eq(s.f < 90 * 60, true, w .. s.f .. " frames")
	end)
end)

check.run("under 75 % with the floor out he lights it again; with the floor on he does not", function()
	each(function(seed, w)
		for _, lit in ipairs({ false, true }) do
			local s = new(seed, {})
			if lit then s:play(400) else chain(s, w); s:play(20, function() return s.boss.act == "knock_down" end) end
			s.o.attack = never
			s:play(400, function() return s.boss.act ~= "knock_down" and s:res() > 0 end)
			s:hp(2551); s:strike(1, 1, FLINCH); s:play(30); check.eq(s:act("atk_prison"), 0, w .. "at 2550, not under it")
			s:play(1000, function() return s:res() > 0 end)
			local f = s.f
			s:hp(2550); s:strike(1, 1, FLINCH)
			s:play(lit and 1500 or 300, function() return s:act("atk_prison") > 0 end)
			local l = after(s, f)
			if lit then check.eq(s:act("atk_prison"), 0, w .. "it burns: nothing to light")
			else
				check.eq(l[#l], "atk_prison", w .. table.concat(l, " ")); check.eq(s:fire(), true, w)
				local at = begins(s, "atk_prison", f)
				check.eq(at <= FLINCHED, true, w .. "at once: after " .. at .. " GFR")
				for i = 1, #l - 1 do check.eq(l[i], "mode_battle_boss", w .. "nothing before it") end
			end
			sound(s, w)
		end
	end)
end)

check.run("under 40 %: the storm at once, then the floor if it is out", function()
	local hurt = 0
	each(function(seed, w)
		for _, lit in ipairs({ false, true }) do
			local s = new(seed, {})
			s:play(400); s.o.attack = never
			s:play(400, function() return s:res() > 0 end)
			s:hp(2500); s:strike(1, 1, FLINCH); s:play(60) -- (75 %, while it burns)
			if not lit then chain(s, w); s.o.attack = never end
			s:play(400, function() return s.boss.act ~= "knock_down" and s:res() > 0 end)
			s:hp(1360)
			local f = s.f
			s:strike(1, 1, FLINCH)
			local moved = s.boss.motion.slot >= 10 and s.boss.motion.slot < 40
			s:play(800, function() return #after(s, f) > 0 and s.boss.act ~= "mode_battle_boss" and s.boss.act ~= "atk_disorder" end)
			local l = after(s, f)
			local at = begins(s, "atk_disorder", f)
			check.eq(at ~= nil and at <= FLINCHED, true, w .. "at once: after " .. tostring(at) .. " GFR")
			if moved then hurt = hurt + 1; check.eq(begins(s, "mode_battle_boss", f), 1, w .. "the hit moves him: he thinks anew at once") end
			while l[1] == "mode_battle_boss" do table.remove(l, 1) end
			check.eq(l[1], "atk_disorder", w .. table.concat(l, " "))
			check.eq(l[2] == "atk_prison", not lit, w .. table.concat(l, " "))
			check.eq(s:fire(), true, w)
			sound(s, w)
		end
	end)
	check.eq(hurt >= SEEDS, true, "hits that moved him: " .. hurt)
end)

-- his dives from now on, one list an act: { act, wait .. } (wait = GFR from his place in the wall to his start out of it)
local function dives(s, frames, stop)
	local out, n, at = {}, #s.acts, nil
	s:play(frames, function()
		if #s.acts > n then
			n = #s.acts
			local a = s.acts[n][2]
			if a:find("^atk_assault") then out[#out + 1] = { a } else at = nil end
		end
		for _, e in ipairs(s.events or {}) do
			if e[1] == "fx_pos" and e.id == 14 then at = s.f elseif e[1] == "fx_pos" and e.id == 15 and at then local l = out[#out]; l[#l + 1], at = s.f - at, nil end
		end
		return stop and stop(out)
	end)
	return out
end

check.run("an act of dives: 1, 3 and 5 by phase, waits 60, 60 and 30 GFR; the break-out on fire is always one dive (its wait: 60, 30, 30)", function()
	local seen = { 0, 0, 0 }
	each(function(seed, w)
		for phase, hp in ipairs({ 3400, 2000, 1000 }) do
			local s = new(seed, { answer = function() return "invuln" end })
			if phase > 1 then
				s:play(400); s.o.attack = never
				s:play(400, function() return s:res() > 0 end)
				s:hp(hp); s:strike(1, 1, FLINCH); s:play(200) -- (what he does first in a new phase comes while it burns: no second lighting)
				if phase == 3 then s:play(900, function() return s:res() > 0 end); s:strike(1, 1, FLINCH); s:play(900) end
				chain(s, w)
			end
			s.o.attack = never
			local n = ({ 1, 3, 5 })[phase]
			local l
			for _ = 1, 8 do -- (phase 3: the third round of six, and after eight the floor burns again: it may take another Clear Light)
				if phase > 1 and s:fire() then chain(s, w); s.o.attack = never end
				l = dives(s, 6000, function(t) return #t > 1 or phase > 1 and s:fire() end)[1]
				if l then break end
			end
			check.eq(l ~= nil and l[1], "atk_assault", w .. "phase " .. phase)
			check.eq(#l - 1, n, w .. "phase " .. phase .. ": how many")
			for i = 2, #l do check.eq(l[i], n == 5 and 30 or 60, w .. "phase " .. phase .. ": the wait") end
			seen[phase] = seen[phase] + 1
			sound(s, w)
		end
	end)
	check.eq(seen[3], SEEDS)
	each(function(seed, w)
		for phase, hp in ipairs({ 3400, 2000, 1000 }) do
			local s = new(seed, { damage = 0 })
			s:play(330); s:hp(hp)
			local l, n = dives(s, 12000, function(t) return #t > 3 end), 0
			for i, a in ipairs(l) do
				if a[1] == "atk_assault_revenge" and i < #l then
					n = n + 1
					check.eq(#a - 1, 1, w .. "phase " .. phase .. ": one dive"); check.eq(a[2], phase == 1 and 60 or 30, w .. "phase " .. phase)
				end
			end
			check.eq(n >= 2, true, w .. "phase " .. phase .. ": break-outs " .. n); check.eq(s:act("atk_burst_revenge"), 0, w .. "never the burst on fire"); check.eq(s:fire(), true)
			sound(s, w)
		end
	end)
end)

check.run("no damage while he is gone, farther than 550 cm out, nor in the storm; a fire hit never does anything", function()
	each(function(seed, w)
		local s = new(seed, {})
		s:play(400); s.o.attack = never
		local gone, storm, open = 0, 0, 0
		local function look(frames)
			s:play(frames, function()
				local a = s.boss.act or ""
				s:hp(1300)
				s:strike(1, 100, { el = 1, react = 3 }); check.eq(s:hp(), 1300, w .. "fire, in " .. a)
				local away = a:find("^atk_assault") and s:dist() > 550
				if away or a == "atk_disorder" then
					s:strike(1, 100, { react = 3 }); check.eq(s:hp(), 1300, w .. a .. " at " .. s:dist())
					if away then gone = gone + 1 else storm = storm + 1 end
				elseif s:res() > 0 then open = open + 1 end
			end)
		end
		look(2500)
		s.o.attack, s.o.damage = nil, 0 -- (hit him to a break-out)
		for _ = 1, 10 do if gone < 60 or storm < 300 then look(1000) end end
		check.eq(gone > 60 and storm > 300 and open > 500, true, w .. gone .. " " .. storm .. " " .. open)
	end)
end)

check.run("a slice stopped by Guard or Reflect: slot 140, and his answer, row 493, at 140 to 162 of it", function()
	for _, how in ipairs({ "window", "reflect", "barrier" }) do
		local n = 0
		each(function(seed, w)
			local stops, hits = 0, 0
			local s = new(seed, { attack = never, goal = function(t) if t.boss.motion.slot == 140 then return t.boss.pos.x, t.boss.pos.z end end, answer = function(t, h)
				if h.row == 1982 then stops = stops + 1; return how end
				if h.row == 493 then
					hits = hits + 1
					local m = t.boss.motion
					check.eq(m.slot, 140, w); check.eq(m.t >= 140 and m.t < 162, true, w .. "at " .. m.t)
				end
				return "invuln"
			end })
			s:play(3000, function() return stops > 0 end)
			if stops > 0 then
				n = n + 1
				check.eq(s:play(1), "on"); check.eq(s.boss.motion.slot, 140, w .. how)
				local r, n0 = s.f, #s.acts
				s:play(215); check.eq(s.f - r, 215); check.eq(hits, 1, w .. how .. ": the answer")
				s:play(120); check.eq(#s.acts > n0, true, w .. "he goes on")
			end
			sound(s, w)
		end)
		check.eq(n, SEEDS, how)
	end
end)

-- (more than one: nothing here says that they can beat him, only that his script runs: his chain with friends is in tests/test_bosschain.lua)
check.run("6,000 frames, left alone, fought and with every command used, by one, four and eight: no step limit, no error, inside 700 cm, no thread that stays", function()
	for _, c in ipairs({ { 1, { attack = never } }, { 1, { press = ALL, damage = 0 } }, { 4, { press = ALL, damage = 0 } }, { 8, { press = ALL, damage = 0 } } }) do
		for seed = 1, c[1] == 1 and SEEDS or 4 do
			local w = c[1] .. " fighters, seed " .. seed .. ": "
			local o = { n = c[1] }
			for k, v in pairs(c[2]) do o[k] = v end
			local s, most = new(seed, o), 0
			s:play(6000, function() most = math.max(most, s.run.vm.nctx or 0) end)
			check.eq(s.f, 6000, w); sound(s, w)
			-- (his own 16; near the wall a watcher and up to five columns for each fighter: with the fire out, which several reach since Task 12, he fights there)
			check.eq(most <= math.max(32, 16 + 6 * c[1]), true, w .. most .. " threads at once")
		end
	end
end)

check.run("the high dive comes from 350 cm up and ends on the floor, where its ring starts; the low one stays low", function()
	local high, low, rings, offers = 0, 0, 0, 0
	for i, n in ipairs({ 1, 1, 4, 8 }) do
		local seed = i
		local s, was, top, offered = new(seed, { n = n }), nil, nil, nil
		s:play(6000, function()
			local b = s.boss
			if b.motion.slot == 210 and was ~= 210 then high = high + 1; top = 0; check.near(b.pos.y, -350, 1e-3, "seed " .. seed .. " frame " .. s.f) end
			if b.motion.slot == 209 and was ~= 209 then low = low + 1; check.near(b.pos.y, 0, 1, "low") end
			if b.motion.slot == 210 and was ~= 210 then offered = nil end
			if b.motion.slot == 210 then
				for _, id in ipairs(s.ids) do if not offered and (BossCmd.view(s.fight, id)) == 444 then offered = b.motion.t; offers = offers + 1; check.eq(offered <= 2, true, "Burst Frontier from its first frames: " .. offered) end end
				top = math.min(top, b.pos.y)
				for _, e in ipairs(s.events) do if (e.id or e[2]) == 26 then rings = rings + 1; check.near(b.pos.y, 0, 1, "the ring lies on the floor") end end
			end
			if was == 210 and b.motion.slot ~= 210 then check.near(top, -386.5, 1); check.near(b.pos.y, 0, 1e-3) end
			was = b.motion.slot
			return false
		end)
		sound(s, "seed " .. seed .. ": ")
	end
	check.eq(high > 5 and low > 5, true, high .. " high, " .. low .. " low"); check.eq(rings >= high - 4, true, rings .. " rings"); check.eq(offers > high / 2, true, offers .. " offers")
	print(("REAL high dives: %d from 350 cm, %d rings on the floor, Burst Frontier offered in %d; %d low ones (1, 4 and 8 fighters)"):format(high, rings, offers, low))
end)

-- D-BOSS-94 with his commands (Task 13): what a player still saw counts, though it is over on the server when his press comes. Overtaker's 71 GFR end because he
-- breaks out, and a press is never taken into his next motion: that one must be pressed a ping earlier. waits: the news and the press each held back by a ping (tests/test_bosscmd.lua);
-- Clear Light has 27 GFR from its end to that of the hold, so with 200 ms and both waits its last frames are lost
check.run("late: Burst Frontier and Clear Light pressed in the last frame a player sees them are taken with 30, 60, 120 and 200 ms, news and press held back or not; Overtaker's end is his break-out: 1, 4 and 8", function()
	for _, cmd in ipairs({ 444, 490, 443 }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			for i, c in ipairs({ { 0.03, 2 }, { 0.06, 2 }, { 0.12, 0 }, { 0.12, 2 }, { 0.2, 0 }, { 0.2, 2 } }) do
				local ping, late = c[1], math.ceil((1 + c[2]) * c[1] * 60) + 3 -- (3: a tick, a picture, a packet)
				local w = ("%d, %d fighters, %d ms, %d waits: "):format(cmd, n, ping * 1000, c[2])
				local press = { [444] = true, [490] = true, [443] = true }
				press[cmd] = nil
				local s = new(3 * n + i, { n = n, press = press, damage = 5, answer = function() return "invuln" end })
				local who, last
				s:play(12000, function()
					for _, id in ipairs(s.ids) do
						if BossCmd.view(s.fight, id) == cmd then who = who or id; if who == id then last = s.f end end
					end
					return last and s.f >= last + late
				end)
				check.eq(last ~= nil, true, w .. "offered"); check.eq((BossCmd.view(s.fight, who)), 0, w .. "gone here")
				check.eq(BossRun.press(s.run, who, cmd, BossCmd.RC, BossCmd.late_frames(ping)), cmd == 444 or cmd == 443 and late <= 27, w .. "taken")
				if cmd == 490 then check.eq((s.boss.act or ""):find("revenge") ~= nil, true, w .. tostring(s.boss.act)) end
				sound(s, w)
			end
		end
	end
end)

-- the dark of his storm (cl_bossdim.lua keeps it for the end scene and the game over: BossGen.LIGHT_STAYS): the record that puts it out has to come, or it would stay
check.run("beaten in his storm: its light goes out in 30 GFR, told in the frame of the last blow", function()
	local BossObj, BossFinish = require("kh2sora.core.bossobj"), require("kh2sora.core.bossfinish")
	local s, lit = new(1, { damage = 0 }), nil
	local function lights(evs) for _, e in ipairs(evs or {}) do if e[1] == "light" then if e[2] == "fade" then check.eq(e[3], 30); lit = nil else check.eq(e[2], 80); lit = e.n end end end end
	for _ = 1, 400 do s:step() end
	BossObj.act_engine(s.boss, "atk_disorder")
	for _ = 1, 100 do s:step(); lights(s.events) end
	check.eq(lit ~= nil, true, "his storm is on")
	BossObj.drain(s.boss); s.run.dead_act = BossObj.act_engine(s.boss, BossRun.DEAD_ACT)
	BossFinish.start(s.run, s.f / 60, { BossObj = BossObj, BossRun = BossRun }); lights(BossObj.drain(s.boss))
	check.eq(lit, nil)
end)
