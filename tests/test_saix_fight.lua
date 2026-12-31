-- Data Saix's whole fight with his own script (tests/lib/saix_sim.lua): KH2SORA_SAIX_GEN = a build's gen/boss_saix.lua, never in git. Without it: skipped, one line.
local check = require("lib.check")
local path = os.getenv("KH2SORA_SAIX_GEN")
check.run("the fighters of this simulation press what his claymore offers", function()
	local C, all = require("lib.saix_sim").COMMANDS, require("kh2sora.core.bossgen").RC_ALL.saix
	for cmd in pairs(all) do check.eq(C[cmd], true) end
	check.eq(C[658] and C[659], true)
end)
if not path then print("SKIP Saix's own script: KH2SORA_SAIX_GEN not set") return end
local Saix = require("lib.saix_sim")
local FRAMES = 6000 -- (whole fights of 15,000: the scratch runs of the plan)

local function fine(s, what)
	check.eq(s.missing, "", what .. ": every call answered"); check.eq(s.stuck, nil, what)
	for _, l in ipairs(s.log) do check.eq(l:find("ERROR") == nil, true, what .. ": " .. l) end
	check.eq(s.kin <= 8, true, what .. ": claymores " .. s.kin)
	check.eq(s.longest < 600, true, what .. ": nobody is held for good: " .. s.longest)
end

check.run("REAL his fight goes on with 1, 4 and 8, whether they press, never press, or whoever has the claymore goes down", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local def = Saix.def(path)
		local s = Saix.fight(def, { seed = 10 + n, n = n, mode = "data", frames = FRAMES, who = "all" }); fine(s, "all " .. n)
		check.eq((s.rc[493] or 0) > 0 and (s.rc[658] or 0) > 0 and (s.rc[659] or 0) > 0, true, "Berserk, Eclipse, Magna Storm")
		check.eq(s.rc[659] >= s.rc[493] - 1, true, "whoever takes it keeps it, however many are there: " .. s.rc[493] .. " taken, " .. s.rc[659] .. " to the end")
		check.eq((s.own[1223] or 0) > 0 and (s.own[1301] or 0) > 0 and (s.own[1302] or 0) > 0, true, "each of them hits him")
		s = Saix.fight(def, { seed = 20 + n, n = n, mode = "data", frames = FRAMES, who = "none" }); fine(s, "none " .. n)
		check.eq(s.full > 0, true, "he raged"); check.eq(s.carried, 0)
		s = Saix.fight(def, { seed = 30 + n, n = n, mode = "data", frames = FRAMES, who = "all", loss = 60 }); fine(s, "loss " .. n)
	end
end)
check.run("REAL his script has the moon's place once, and takes a turned one", function()
	local def = Saix.def(path)
	for _, d in ipairs({ 0, 1, math.pi }) do local b = def.prog(def.bdx, d); check.eq(b ~= nil and #b, #def.bdx) end
end)
check.run("REAL his start scene (D-BOSS-472): he moves from the first picture on in motion 0, with the calm face and one claymore, until he walks off at 230", function()
	local Sim, Draw = require("lib.axel_sim"), require("kh2sora.core.bossdraw")
	local def = Saix.def(path)
	local s = Sim.new(def, { seed = 1, n = 1, mode = "data" })
	local function off(sp, hide)
		local o = {}
		for _, q in ipairs(Draw.switched(sp, hide)) do if not q.on then o[#o + 1] = q.model:match("_2$") and "claymore" .. q.bodygroup or "face" .. q.bodygroup end end
		table.sort(o)
		return table.concat(o, ",")
	end
	local told = {}
	for f = 1, 320 do
		s:step()
		for _, e in ipairs(s.events) do if e[1] == "gauge" then told[#told + 1] = { f, e[2] } end end
		if f < 230 then
			local d = Draw.now(s.boss)
			check.eq(d and d.slot, 0, "frame " .. f)
			check.near(d.frame, f, 1.01, "frame " .. f)
			check.eq(off(def.scaleparts, d.hide), "claymore3,face2", "his raging face and the claymore's other look are off, frame " .. f)
		end
	end
	-- his script waits for the scene's end (L1693), then empties the gauge and fills it while he stands in motion 0 (FOOTAGE AP: nothing in it as the HUD comes in)
	check.near(told[1][1], def.start.len + 8 + 1, 1, "the gauge begins with the fight: his script is 8 GFR ahead of the scene (D-BOSS-492)"); check.near(told[1][2], 0, 0.2); check.eq(told[#told][2] < 5, true)
end)
