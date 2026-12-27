-- Sephiroth visits who hides far away (the user's own idea, not KH2; Sephiroth plan Task 18): core/bossvisit.lua, core/bossrun.lua visit_*. First the rule alone, then a made-up boss who chooses
-- his next move as he does (main thread -> "md" -> "bt", the visit's act "up"), then REAL: his own script, KH2SORA_SEPH_GEN, else SKIP.
local check = require("lib.check")
local F = require("lib.seph_fix")
local BossRun, BossFight, BossObj, BossGen, Ring = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossgen"), require("kh2sora.core.ring")
local BdxVM = require("kh2sora.core.bdxvm")
local BossVisit = require("kh2sora.core.bossvisit")
local W = F.W

-- ------------------------------------------------------------------ the rule
local function wait(st, d, n) for _ = 1, n do BossVisit.tick(st, d, 1) end end
check.run("alone: never, however far; the last one standing neither", function()
	local st = BossVisit.new({ 1 }); wait(st, { 5000 }, 5000); check.eq(BossVisit.due(st), nil)
	st = BossVisit.new({ 1, 2 }); wait(st, { 100, 2000 }, 700); check.eq(BossVisit.due(st), 2)
	wait(st, { [2] = 2000 }, 1); check.eq(BossVisit.due(st), nil, "his friend is out"); wait(st, { [2] = 2000 }, 2000); check.eq(BossVisit.due(st), nil)
end)
check.run("four, one of them farther than 12 m: not after 599 frames, after 600 yes", function()
	local st = BossVisit.new({ 1, 2, 3, 4 }); local d = { 100, 1200, 1201, 900 }
	wait(st, d, 599); check.eq(BossVisit.due(st), nil); wait(st, d, 1); check.eq(BossVisit.due(st), 3); wait(st, d, 5000); check.eq(BossVisit.due(st), 3, "12 m to the centimetre is not far")
end)
check.run("coming nearer sets it back, going out too", function()
	local st = BossVisit.new({ 1, 2, 3 })
	wait(st, { 100, 1500, 100 }, 599); wait(st, { 100, 1200, 100 }, 1); wait(st, { 100, 1500, 100 }, 599); check.eq(BossVisit.due(st), nil); wait(st, { 100, 1500, 100 }, 1); check.eq(BossVisit.due(st), 2)
	wait(st, { 100, nil, 100 }, 1); check.eq(BossVisit.due(st), nil)
end)
check.run("hiders take turns: the one who waits longest first, in the fight's order when equal", function()
	local st, d = BossVisit.new({ 7, 3, 5 }), { [7] = 100, [3] = 1500, [5] = 1500 }
	wait(st, d, 700); check.eq(BossVisit.due(st), 3); BossVisit.went(st, 3); check.eq(BossVisit.due(st), 5); BossVisit.went(st, 5); check.eq(BossVisit.due(st), nil, "ten seconds anew")
	st = BossVisit.new({ 7, 3, 5 }); wait(st, { [7] = 100, [3] = 100, [5] = 1500 }, 1); wait(st, d, 700); check.eq(BossVisit.due(st), 5, "he waits longer")
end)
check.run("not the same one at two choices in a row; after a choice of his own he may again", function()
	local st, d = BossVisit.new({ 1, 2 }), { 100, 1500 }
	wait(st, d, 600); BossVisit.went(st, 2); wait(st, d, 600); check.eq(BossVisit.due(st), nil); BossVisit.own(st); check.eq(BossVisit.due(st), 2)
	BossVisit.clear(st); check.eq(BossVisit.due(st), nil)
end)

-- ------------------------------------------------------------------ in a fight, a made-up boss
local Made = require("lib.seph_visit")
local made, REC, SAW = Made.def, Made.REC, Made.SAW
local function live(t) local l = {}; for _, r in ipairs(BossFight.attacks_live(t.fight)) do l[#l + 1] = r.atkp_row end return table.concat(l, " ") end
local BIG = Ring.world({ x = 0, y = 0, z = 0, r = 1200 })
local function start(def, at, visit, o)
	o = o or {}; o.at, o.world = at, BIG
	o.visit = visit ~= nil and function() return visit end or nil
	local t = F.start(def, o)
	t.acts = {}
	function t:go(n) for _ = 1, n do -- every act he begins: { f, name, whom he is about }
		t.step(1, function(f)
			local th = t.boss.act_th
			if th and th ~= t.last then t.last = th; t.acts[#t.acts + 1] = { f = f, name = t.boss.act, pick = BossFight.pick_target(t.fight), hold = BossRun.holding(t.run), live = live(t) } end
		end)
	end return t end
	function t:until_up() for _ = 1, 50 do if #t.of("up") > 0 then return end t:go(1) end error("no visit") end
	function t.of(name) local l = {}; for _, a in ipairs(t.acts) do if a.name == name then l[#l + 1] = a end end return l end
	return t
end
local function quiet(t) check.eq(#t.log, 0, t.log[1]); for _, l in ipairs(t.all or {}) do check.eq(l:find("ERROR"), nil, l) end end
local HIDE = { { 300, 0 }, { 0, 300 }, { -1500, 0 }, { 300, 300 } } -- (3 hides)

check.run("the made-up boss alone does what he always does: near ones only, his own act each time", function()
	local t = start(made(), HIDE):go(2000); check.eq(#t.of("up"), 0); check.eq(#t.of("bt") > 40, true); for _, a in ipairs(t.of("bt")) do check.eq(a.pick, 1) end quiet(t)
end)
check.run("the one who hides is his target at the next choice, and that choice is the visit's act; then ten seconds anew", function()
	local t = start(made(), HIDE, true):go(599); check.eq(#t.of("up"), 0, "not before")
	t:go(46); local up = t.of("up")
	check.eq(#up, 1); check.eq(up[1].pick, 3); check.eq(up[1].f >= 600 and up[1].f <= 645, true, up[1].f)
	t:go(646); up = t.of("up"); check.eq(#up, 2); check.eq(up[2].pick, 3); check.eq(up[2].f - up[1].f >= 600, true)
	for _, a in ipairs(t.of("bt")) do check.eq(a.pick, 1, "all the others are his own") end
	quiet(t)
end)
check.run("\"the player\" of the visit's whole act is the hider, even when a friend hits him", function()
	local t = start(made(), HIDE, true):go(600); t:until_up()
	t.fight.last_hitter = 2; BossFight.repick(t.fight)
	for _ = 1, 38 do t:go(1); check.eq(t.boss.act, "up"); check.eq(t.word(SAW), t.h(3)) end
	t:go(4); check.eq(t.boss.act ~= "up", true); quiet(t)
end)
check.run("switch off, a boss without a row, one fighter: nothing", function()
	check.eq(#start(made(), HIDE, false):go(3000).of("up"), 0); check.eq(#start(made(), HIDE):go(3000).of("up"), 0)
	check.eq(#start(made({ none = true }), HIDE, true):go(3000).of("up"), 0); check.eq(#start(made(), { { 1500, 0 } }, true):go(3000).of("up"), 0)
	for _, n in ipairs({ "roxas", "axel" }) do check.eq(BossGen.VISIT[n], nil) end
end)
check.run("switch off: frame by frame the fight he has without any of this", function()
	local a, b = start(made(), HIDE, false), start(made(), HIDE)
	local function line(t) local o = t.boss; return table.concat({ tostring(o.act), o.pos.x, o.pos.z, o.dir or 0, o.motion.slot, o.motion.t, tostring(t.fight.pick), t.fight.rolls, t.word(SAW) }, " ") end
	for f = 1, 1500 do a:go(1); b:go(1); if f % 70 == 0 then for _, t in ipairs({ a, b }) do BossRun.hit_boss(t.run, 2, 1, 5, 3, { arg = 0 }) end end check.eq(line(a), line(b), f) end
end)
check.run("switched on and off in the middle of a fight: it counts from then on, and not at all", function()
	local on = false
	local t = start(made(), HIDE, true); t.run.visit_on = function() return on end
	t:go(1000); check.eq(#t.of("up"), 0); on = true; t:go(599); check.eq(#t.of("up"), 0); on = false; t:go(700); check.eq(#t.of("up"), 0); on = true; t:go(645); check.eq(#t.of("up"), 1)
end)
check.run("two hiders and eight fighters: turns, each only after his own ten seconds", function()
	local at = {}; for i = 1, 8 do at[i] = { 300 + 10 * i, 0 } end; at[4], at[7] = { -1500, 0 }, { 0, -1500 }
	local t = start(made(), at, true):go(2600); local up = t.of("up")
	check.eq(#up >= 6, true, #up); for i, a in ipairs(up) do check.eq(a.pick, i % 2 == 1 and 4 or 7) end quiet(t)
end)
check.run("while a pausing act runs nobody's time runs (he is far from all in it himself)", function()
	local t = start(made({ fl = 1000 }), HIDE, true):go(1000); check.eq(t.boss.act, "fl"); t:go(595); check.eq(#t.of("up"), 0); t:go(60); check.eq(#t.of("up"), 1)
end)
check.run("a choice that a hit makes him begin stays his own (KH2: his answer at 70 %)", function()
	local t = start(made(), HIDE, true):go(2); t.run.visit_on = function() return true end
	t:go(600 - 2); t.acts = {}
	-- from here on every choice comes from the damage trigger, before the main thread has one
	for _ = 1, 20 do t:go(30); check.eq(BossRun.hit_boss(t.run, 1, 1, 0, 3, { arg = 0 }), true) end
	for _, a in ipairs(t.acts) do if a.name == "up" then check.eq(a.f <= 645, true, "one at most, from the choice before the first hit") end end
	quiet(t)
end)
check.run("held or out: never; nobody is visited while he holds somebody", function()
	local t = start(made(), HIDE, true):go(100)
	F.call(t, 1, 29, { W + REC, F.rec(t, W + 100, t.h(3)), 252, 0 }); check.eq(BossRun.holding(t.run), 3)
	t:go(2000); check.eq(#t.of("up"), 0, "the hider himself is held")
	t = start(made(), HIDE, true):go(100); F.call(t, 1, 29, { W + REC, F.rec(t, W + 100, t.h(1)), 252, 0 }); check.eq(BossRun.holding(t.run), 1)
	t:go(2000); check.eq(#t.of("up"), 0, "a friend is held")
	t = start(made(), HIDE, true):go(590); BossRun.out(t.run, 3, "dead"); t:go(2000); check.eq(#t.of("up"), 0, "out"); quiet(t)
end)
check.run("he goes out in the middle of the visit: the act goes on with somebody else", function()
	local t = start(made(), HIDE, true):go(600); t:until_up()
	BossRun.out(t.run, 3, "left"); t:go(2); check.eq(t.boss.act, "up"); check.eq(t.word(SAW), t.h(1)); t:go(100); quiet(t)
end)

-- ------------------------------------------------------------------ his own script
local HIS = BossGen.VISIT.sephiroth
check.run("his row: the launcher, in place of his choice; no time runs in his start, Flash, Heartless Angel and Meteor", function()
	check.eq(HIS.act, "atk_upper"); check.eq(HIS.at.mode_battle_boss, true)
	for _, a in ipairs({ "battle_start", "atk_split_flash", "atk_hless_angel", "atk_meteor" }) do check.eq(HIS.pause[a], true, a) end
end)
if not F.real() then print("SKIP REAL (KH2SORA_SEPH_GEN)") return end
BIG = Ring.world({ x = 0, y = 0, z = 0, r = 1200 })
local function real(n, visit, frames, rng)
	local at = {}; for i = 1, n do at[i] = { 300, 40 * i } end
	local t = start(F.real(), at, visit, { hp = function() return 60 end, rng = rng })
	t.how = function(h) BossRun.let_go(t.run, h.id); return h.id % 2 == 0 and "window" or "hit" end
	-- all but the last keep near him, the last keeps 16 m away; his HP goes down so that all three phases come
	local max; t.near = math.huge
	for f = 1, frames do
		local b = t.boss.pos
		for i = 1, n - 1 do t.at[i] = { b.x + 200, b.z + 40 * i } end
		if t.boss.act == "atk_upper" and BossFight.pick_target(t.fight) == n then -- (he stands; where Sephiroth appears = the first frame of his motion 202)
			local p, m = t.at[n], t.boss.motion
			if m.slot == 202 and t.th ~= t.boss.act_th then t.th = t.boss.act_th; local d = math.sqrt((p[1] - b.x) ^ 2 + (p[2] - b.z) ^ 2); t.near, t.far = math.min(t.near, d), math.max(t.far or 0, d) end
		else local l = math.sqrt(b.x * b.x + b.z * b.z); local s = l > 1 and -1 / l or 0; t.at[n] = { b.x + (l > 1 and b.x * s or 1) * 1600, b.z + b.z * s * 1600 } end
		t:go(1)
		max = max or BdxVM.peek(t.vm, t.fight.sheet_addr + 4)
		local want = math.ceil(max * (1 - 0.95 * f / frames)); local hp = BdxVM.peek(t.vm, t.fight.sheet_addr)
		if f % 50 == 0 and hp > want then BossRun.hit_boss(t.run, 1, hp - want, 0, 0, { arg = 0 }) end
	end
	return t
end
check.run("REAL: he comes to the one who hides, within KH2's 2 to 3 m, in all phases, and his other moves all still come", function()
	for _, n in ipairs({ 4, 8 }) do
		local t = real(n, true, 15000, 5); local visits, last = 0, -math.huge
		for _, l in ipairs(t.all) do if l:find("BOSS visit") then visits = visits + 1 end end
		check.eq(visits >= 5, true, n .. " fighters: " .. visits); check.eq(t.near > 150 and t.far < 350, true, t.near .. " .. " .. t.far)
		for _, a in ipairs(t.of("atk_upper")) do if a.pick == n then check.eq(a.hold, nil); for _, row in ipairs({ "1353", "1354", "1697", "1635", "1637" }) do check.eq(a.live:find(row, 1, true), nil, "Flash, Angel, Meteor: over") end check.eq(a.f - last >= 600, true); last = a.f end end
		for _, a in ipairs({ "atk_split_flash", "atk_hless_angel", "atk_meteor", "atk_faiga_wall", "atk_spin_slash" }) do check.eq(#t.of(a) > 0, true, a) end
		quiet(t); print(("REAL %d fighters: %d visits in 15000 frames, he appears %.0f to %.0f cm away"):format(n, visits, t.near, t.far))
	end
end)
check.run("REAL: one fighter far away, or the switch off: no visit", function()
	for _, t in ipairs({ real(1, true, 6000, 5), real(4, false, 6000, 5) }) do for _, l in ipairs(t.all) do check.eq(l:find("BOSS visit"), nil) end end
end)
