-- The burning floor (core/bossfloor.lua, core/bossrun.lua; Data Axel plan Task 10): who loses how much, with a made-up boss (tests/lib/bossfloor_fix.lua).
-- The health itself and the server's side: tests/test_sv_boss_axel.lua; the fire on a client: tests/test_cl_bossfx.lua. REAL, at the end: KH2SORA_AXEL_GEN = a build's
-- gen/boss_axel.lua (PC or PS2, never git); without it SKIP.
local check = require("lib.check")
local Fix = require("lib.bossfloor_fix")
local BdxCall = require("kh2sora.core.bdxcall")
for _, m in ipairs({ "math", "obj", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m) end
local BossRun, BossFight, BossObj = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj")
local BossFloor, BossGen = require("kh2sora.core.bossfloor"), require("kh2sora.core.bossgen")
local Ring, BossTest = require("kh2sora.core.ring"), require("kh2sora.core.bosstest")

-- n fighters round the middle; o = { at, off, y = their height (down), star = f(id), def } -> run, lost(frames, each) -> { [id] = KH2 HP }
local function setup(n, o)
	o = o or {}
	local ids = {}
	for i = 1, n do ids[i] = i end
	local def = o.def or Fix.def({ at = o.at or 1, off = o.off })
	local run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", level = 99, fighters = ids, rng = 7, star = o.star, registry = BdxCall,
		world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }), pos = function(id) return 300 * math.sin(id), o.y or 0, 300 * math.cos(id) end })
	return run, function(frames, each)
		local t = {}
		for i = 1, n do t[i] = 0 end
		for f = 1, frames do
			BossRun.frame(run)
			for id, k in pairs(run.floor_due or {}) do t[id] = t[id] + k end
			BossRun.end_frame(run)
			if each then each(f) end
		end
		return t
	end
end
local function all(t, lo, hi, what) for id, v in ipairs(t) do check.eq(v >= lo and v <= hi, true, ("%s: fighter %d of %d lost %g"):format(what, id, #t, v)) end end

check.run("600 frames of fire: 59 or 60 KH2 HP from each of 1, 4 and 8 fighters, on the floor and in the air; one HP at a time", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, y in ipairs({ 0, -400 }) do
			local run, lost = setup(n, { y = y })
			all(lost(600, function()
				check.eq(run.floor_on, true)
				for _, k in pairs(run.floor_due or {}) do check.eq(k, 1) end
			end), 59, 60, "y " .. y)
		end
	end
end)

check.run("no fire, no loss: a boss without a floor; the 30 GFR between the lighting and the disc; it begins on the disc's own frame", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run, lost = setup(n, { def = BossTest.def() })
		all(lost(600), 0, 0, "no floor"); check.eq(run.floor_on, false)
		run, lost = setup(n, { at = 31 })
		all(lost(30, function(f) check.eq(run.floor_on, false, "frame " .. f) end), 0, 0, "before the disc")
		lost(1); check.eq(run.floor_on, true, "the disc's frame")
		all(lost(600), 59, 60, "after it")
	end
end)

-- DATA his script: while it is put out the record still says "lit" until element 12 has played its end, but the part that takes HP does not run any more
check.run("put out: over on the frame the disc fades, though the record says lit for 30 GFR more", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run, lost = setup(n, { at = 1, off = 101 })
		all(lost(100), 9, 10, "lit"); check.eq(run.floor_on, true)
		local word = require("kh2sora.core.bdxvm").WORK + Fix.REC + 68
		all(lost(20, function(f) check.eq(run.floor_on, false, "frame " .. f); check.eq(run.vm.mem[word], 1, "the record") end), 0, 0, "its end")
		all(lost(300), 0, 0, "out")
	end
end)

check.run("nothing can hurt him now (a roll, Guard's frames, Reflect, the start scene): 0, only for him, and his counter goes on where it was", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local star = {}
		local run, lost = setup(n, { star = function(id) return star[id] == true end })
		lost(8) -- (0.8 each)
		for id = 1, n do star[id] = id % 2 == 1 end
		local t = lost(200)
		for id = 1, n do check.eq(id % 2 == 1 and t[id] == 0 or id % 2 == 0 and t[id] >= 19, true, "fighter " .. id .. ": " .. t[id]) end
		star = {}
		t = lost(3); check.eq(t[1], 1, "1.1 with the 0.8 from before")
		check.eq(run.floor_on, true)
	end
end)

check.run("held in each of the three captures: 0 for him, the others burn on; free again he burns", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for slot, len in pairs({ [252] = 74, [254] = 200, [255] = 180 }) do
			local run, lost = setup(n)
			lost(5)
			BossObj.capture(run.world.obj(BossFight.handle(run.fight, 1)), slot, 0, 1)
			local t = lost(len - 2)
			check.eq(BossRun.holds(run)[1] ~= nil, true, "held"); check.eq(t[1], 0, "in " .. slot)
			for id = 2, n do check.eq(t[id] >= math.floor((len - 2) / 10) - 1, true, slot .. ": the others") end
			lost(5); check.eq(BossRun.holds(run)[1], nil); t = lost(100); check.eq(t[1] >= 9, true, "free: " .. t[1])
		end
	end
end)

check.run("out of the fight: nothing any more, the others go on; the last one out: nobody; he is beaten: nothing", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run, lost = setup(n)
		lost(5); BossRun.out(run, 1, "dead")
		local t = lost(100)
		check.eq(t[1], 0); for id = 2, n do check.eq(t[id] >= 9, true) end
		for id = 2, n do BossRun.out(run, id, "left") end
		all(lost(50), 0, 0, "all out")
		run, lost = setup(n); lost(15); run.dead = true; all(lost(20), 0, 0, "beaten"); check.eq(run.floor_on, false)
	end
end)

check.run("step: over 1 the whole part is due and the rest stays (KH2: more than 1, not 1)", function()
	local st = BossFloor.new()
	local function s(k) return BossFloor.step(st, { "a", "b" }, function(id) return id == "b" end, k) or {} end
	check.eq(s(0.5).a, nil); check.eq(s(0.5).a, nil, "exactly 1"); check.eq(s(0.25).a, 1); check.eq(s(0.5).a, nil); check.eq(s(2.5).a, 3, "3.25"); check.eq(s(1).a, 1); check.eq(st.b, nil, "a star's does not move")
	check.eq(pcall(BossFloor.step, st, { "a" }, function() return false end), false, "how much is no guess of ours")
end)

local function burn(hp, n, scale, times)
	local rest, sum, lost = 0, 0, nil
	for _ = 1, times do hp, rest, lost = BossFloor.take(hp, n, scale, rest); sum = sum + lost; check.eq(hp % 1, 0, "health is a whole number"); check.eq(rest >= 0 and rest < 1, true) end
	return hp, sum, rest
end
check.run("take: kh2sora_hp_scale exactly, whatever its size; it ends at KH2's 1 HP and never kills; who has less stays", function()
	for _, c in ipairs({ { 0.5, 100, 60, 70 }, { 0.5, 100, 59, 71 }, { 0.1, 100, 60, 94 }, { 0.3, 100, 60, 82 }, { 1, 100, 60, 40 }, { 1.5, 200, 60, 110 }, { 3, 300, 60, 120 } }) do
		local hp, sum, rest = burn(c[2], 1, c[1], c[3])
		check.eq(hp, c[4], "scale " .. c[1]); check.near(sum, c[1] * c[3], 1e-6, "what he lost, exactly"); check.near(c[2] - hp + rest, sum, 1e-6)
	end
	for _, c in ipairs({ { 0.1, 1 }, { 0.5, 1 }, { 1, 1 }, { 1.5, 1 }, { 2, 2 }, { 3, 3 } }) do
		local hp, sum = burn(100, 1, c[1], 2000)
		check.eq(hp, c[2], "scale " .. c[1]); check.near(sum, 100 - c[2], 1e-6, "not more than he had")
		check.eq(burn(100, 7, c[1], 2000), c[2], "several at once"); check.eq(BossFloor.one(c[1]), c[2])
	end
	check.eq(burn(2, 1, 3, 10), 2, "less than KH2's 1 HP: stays"); check.eq(burn(1, 1, 3, 10), 1); check.eq(burn(0, 1, 1, 10), 0, "dead stays dead")
	local hp, rest, lost = BossFloor.take(1, 1, 1, 0.5); check.eq(hp, 1); check.eq(rest, 0); check.eq(lost, 0)
end)

check.run("the table: only Axel has a floor, and it is in his def", function()
	for _, name in ipairs(BossGen.LIST) do check.eq(BossGen.FLOOR[name] ~= nil, name == "axel") end
	local F = BossGen.FLOOR.axel
	check.eq(F.word, 404); check.eq(F.step, 0.1); check.eq(table.concat(F.loops, ","), "11,12")
	local t = { v = 1, ai = "x", motions = {}, fx = { el = {} } }
	check.eq(BossGen.def("axel", t).floor, F); check.eq(BossGen.def("roxas", t).floor, nil)
end)

local REAL = os.getenv("KH2SORA_AXEL_GEN")
if not REAL then print("SKIP the real floor: KH2SORA_AXEL_GEN is not set") return end
local Sim = require("lib.axel_sim")
local def = assert(BossGen.def("axel", dofile(REAL)))

-- on and off, against his own effects: the disc's start and its fade (element 11)
check.run("REAL: on at the first 207, off at Clear Light's end, on again after atk_prison; 6 HP a second, none while he is held", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for seed = 1, n == 1 and 10 or 3 do
			local w = n .. " fighters, seed " .. seed .. ": "
			local s = Sim.new(def, { n = n, seed = seed, damage = 0, press = { [444] = true, [490] = true, [443] = true } })
			local was, edges, lost, burning, held, disc = false, {}, {}, 0, 0, nil
			for id = 1, n do lost[id] = 0 end
			local function look(t)
				local r = t.run
				for _, e in ipairs(t.events) do
					check.eq(e[1] ~= "hp", true, w .. "his own script takes nothing: a fighter has no sheet here, and we would take it twice")
					if e.id == 11 and e[1] == "fx" then disc = { "on", t.f } elseif e.id == 11 and e[1] == "fx_fade" then disc = { "off", t.f } end
				end
				if r.floor_on ~= was then
					was = r.floor_on
					edges[#edges + 1] = { was and "on" or "off", t.f, t.boss.act, t.boss.motion.slot }
					if not was then -- his script puts it out and starts his next act; the fire's own thread hears of it a frame later
						local a, b = t.acts[#t.acts - 1], t.acts[#t.acts]
						check.eq(a[2] .. " " .. b[2], "rc_clear_light knock_down", w); check.eq(b[1], t.f - 1, w .. "at its end")
					end
					check.eq(disc and disc[1], was and "on" or "off", w .. t.f); check.eq(disc[2], t.f, w .. "the disc's own frame")
				end
				if r.floor_on then burning = burning + 1 end
				for id, k in pairs(r.floor_due or {}) do
					lost[id] = lost[id] + k
					check.eq(BossRun.holds(r)[id] == nil or BossRun.holds(r)[id].t <= 1, true, w .. "held")
				end
				if next(BossRun.holds(r)) then held = held + 1 end
			end
			s:play(20000, function(t) if t.f > 0 then look(t) end return #edges >= 2 end)
			check.eq(edges[1] and edges[1][1], "on", w); check.eq(edges[1][4], 207, w .. "slot"); check.eq(edges[2] and edges[2][1], "off", w);
			check.eq(held > 0, true, w)
			for id = 1, n do check.eq(lost[id] <= burning / 10 + 1 and lost[id] > 0, true, w .. id .. " lost " .. lost[id] .. " in " .. burning) end
			local before = {}
			for id = 1, n do before[id] = lost[id] end
			s.o.attack = function() return false end
			s:hp(3400); s:strike(1, 900, { react = 3, ks1 = 50, kills = false }) -- (under 75 %)
			s:play(20000, function(t)
				look(t)
				if #edges < 3 then for id = 1, n do check.eq(lost[id], before[id], w .. "nothing while it is out") end end
				return #edges >= 3
			end)
			check.eq(edges[3] and edges[3][1], "on", w); check.eq(edges[3][3], "atk_prison", w)
			if seed == 1 then print(("REAL floor, %d fighters: on at %d (slot %d), off at %d (%s), on at %d (%s)"):format(n, edges[1][2], edges[1][4], edges[2][2], edges[2][3], edges[3][2], edges[3][3])) end
		end
	end
end)
