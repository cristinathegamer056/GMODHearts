-- One ordinary enemy and many of them (core/mobrun.lua) with the hand-made script (core/bosstest.lua). Our own bytes and numbers, no KH2 data.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
for _, g in ipairs({ "math", "obj", "battle", "world", "mob" }) do require("kh2sora.core.bdxcall." .. g).install(BdxCall) end
local MobRun, MobGen = require("kh2sora.core.mobrun"), require("kh2sora.core.mobgen")
local MobWorld, MobTalk = require("kh2sora.core.mobworld"), require("kh2sora.core.mobtalk")
local BossTest, BossRun, BossFight = require("kh2sora.core.bosstest"), require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight")
local BossObj = require("kh2sora.core.bossobj")

local def, row = BossTest.mob()
MobGen.adopt("test", def, row)
local pos = {}
local function make(ids, seed, tgt)
	return MobRun.new({ tgt = tgt, def = def, level = 1, ids = ids, rng = seed or 7, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })),
		pos = function(id) local p = pos[id]; if p then return p[1], p[2], p[3] end end })
end
local function step(mob, n, each)
	for _ = 1, n do
		MobRun.frame(mob)
		for _, h in ipairs(MobRun.hits(mob)) do BossRun.report_hit(mob.run, h.r, h.id, h); if each then each(h) end end
		BossRun.end_frame(mob.run)
	end
end
local HIT = { power = 100, react = 0 }

for _, many in ipairs({ { 1, 1 }, { 6, 4 }, { 20, 8 } }) do
	check.run(many[1] .. " enemies, " .. many[2] .. " players: each walks to one and hits, all by themselves", function()
		local ids, mobs, struck = {}, {}, {}
		pos = {}
		for i = 1, many[2] do ids[i] = i; pos[i] = { 300 * math.cos(i), 0, 300 * math.sin(i) } end
		for i = 1, many[1] do mobs[i] = make(ids, i) end
		for i, m in ipairs(mobs) do step(m, 260, function() struck[i] = true end) end
		for i, m in ipairs(mobs) do check.eq(struck[i], true, "enemy " .. i); check.eq(MobRun.state(m), "on"); check.eq(select(2, MobRun.hp(m)), 1000, "HP the same with " .. many[2]) end
	end)
end

check.run("who was hit by one is safe from all the others for 30 frames (EXE: the record is his, +0xC98), while he is not in a hurt motion", function()
	local function run(tgt, hurt)
		pos = { { 0, 0, 100 } }
		local mobs, all = {}, {}
		for i = 1, 3 do mobs[i] = make({ 1 }, i, tgt) end
		for n = 1, 900 do
			if tgt then BossRun.age_targets(tgt, 1, function() return hurt end) end
			for i, m in ipairs(mobs) do step(m, 1, function() all[#all + 1] = { n, i } end) end
		end
		local least = 9999
		for i, h in ipairs(all) do if i > 1 then least = math.min(least, h[1] - all[i - 1][1]) end end
		return least, #all
	end
	local least = run(nil)
	check.eq(least < 30, true, "each for itself: " .. least)
	local few, n = run({})
	check.eq(few >= 30, true, "one record: " .. few); check.eq(n > 3, true, "they go on: " .. n);
	check.eq(select(2, run({}, true)), 1, "the 30 wait while a hurt motion runs: no other attack")
end)

check.run("nobody there at first: it stands and lives; one who comes later is found and hit; gone, he is forgotten", function()
	pos = {}
	local m, who = make({}), {}
	step(m, 100)
	check.eq(MobRun.state(m), "on", "nobody left is no end"); check.eq(m.run.boss.pos.x, 0)
	pos[5] = { 0, 0, 500 }
	MobRun.players(m, { 5 })
	step(m, 300, function(h) who[h.id] = (who[h.id] or 0) + 1 end)
	check.eq(who[5] ~= nil, true, "hit"); check.eq(m.run.boss.pos.z > 300, true, "walked: " .. m.run.boss.pos.z)
	MobRun.players(m, {})
	who = {}
	step(m, 200, function(h) who[h.id] = true end)
	check.eq(next(who), nil); check.eq(BossFight.pick_target(m.run.fight), nil)
end)

check.run("handles: a new player gets one never used, one who comes back his own", function()
	pos = { { 0, 0, 100 }, { 0, 0, 200 }, { 0, 0, 300 } }
	local m = make({ 1 })
	local F = m.run.fight
	local h1 = BossFight.handle(F, 1)
	MobRun.players(m, { 2 })
	local h2 = BossFight.handle(F, 2)
	MobRun.players(m, { 3, 1 })
	local h3 = BossFight.handle(F, 3)
	check.eq(BossFight.handle(F, 1), h1); check.eq(h1 ~= h2 and h2 ~= h3 and h1 ~= h3, true)
	check.eq(BdxVM.peek(m.run.vm, h3 + 4), h3, "his record is itself"); check.eq(BossFight.id_of(F, h3), 3)
	check.eq(BossFight.is_in(F, 2), false)
end)

check.run("a boss's fight stays closed, and his HP grow with the fighters", function()
	pos = { { 0, 0, 100 }, { 0, 0, 200 } }
	local run = BossRun.new({ bytes = BossTest.bytes(), def = BossTest.def(), mode = "story", level = 1, fighters = { 1, 2 }, rng = 1, registry = BdxCall,
		pos = function(id) local p = pos[id]; if p then return p[1], p[2], p[3] end end, world = (MobWorld.new({ x = 0, y = 0, z = 0 })) })
	check.eq((BossRun.join(run, 3)), false); check.eq(BdxVM.peek(run.vm, run.fight.sheet_addr + 4), 1650)
	BossRun.out(run, 1, "dead"); BossRun.out(run, 2, "dead")
	check.eq(BossRun.state(run), "lost")
end)

check.run("beaten: dying while its own act runs, no hit from it or on it, then gone; killed once", function()
	pos = { { 0, 0, 100 } }
	local m = make({ 1 })
	step(m, 119)
	check.eq(MobRun.hit(m, 1, 999, HIT), false); check.eq((MobRun.hp(m)), 1)
	check.eq(MobRun.hit(m, 1, 5, HIT), true); check.eq(MobRun.state(m), "dying"); check.eq((MobRun.hp(m)), 0)
	check.eq(MobRun.hit(m, 1, 5, HIT), false, "only once")
	local n = 0
	while MobRun.state(m) == "dying" and n < 1000 do step(m, 1, function() error("it hit somebody") end); n = n + 1 end
	check.eq(MobRun.state(m), "gone"); check.eq(n >= BossTest.DEAD and n <= BossTest.DEAD + 2, true, n .. " frames")
	check.eq(#MobRun.frame(m), 0)
end)

check.run("a hit by one it does not know joins him; one by nobody takes HP alone, and kills", function()
	pos = { { 0, 0, 100 }, { 0, 0, 200 } }
	local m = make({ 1 })
	MobRun.hit(m, 2, 10, HIT)
	check.eq(BossFight.is_in(m.run.fight, 2), true); check.eq(m.run.fight.last_hitter, 2)
	check.eq(MobRun.hit(m, nil, 100), false); check.eq((MobRun.hp(m)), 890); check.eq(m.run.fight.last_hitter, 2)
	check.eq(MobRun.hit(m, nil, 0), false)
	check.eq(MobRun.hit(m, nil, 5000), true); check.eq(MobRun.state(m), "dying")
end)

check.run("no act of its own for the end: gone at once", function()
	pos = { { 0, 0, 100 } }
	local d = BossTest.def()
	MobGen.adopt("test", d, row)
	local m = MobRun.new({ def = d, level = 1, ids = { 1 }, rng = 1, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })), pos = function() return 0, 0, 100 end })
	check.eq(MobRun.hit(m, 1, 5000, HIT), true); check.eq(MobRun.state(m), "gone")
end)

check.run("a call of another: after the delay its script is asked, once; an act without a callback for calls does not start", function()
	pos = { { 0, 0, 100 } }
	local m, was, asked = make({ 1 }), BossObj.on_call, {}
	BossObj.on_call = function(o, act) asked[#asked + 1] = act; return was(o, act) end
	MobRun.listen(m, "dead", 3); MobRun.listen(m, "dance", 0)
	step(m, 3); check.eq(table.concat(asked, " "), "dance")
	step(m, 5); check.eq(table.concat(asked, " "), "dance dead"); check.eq(m.run.boss.act, nil)
	BossObj.on_call = was
end)

check.run("the world: a flat floor without a wall far out, and no step without a place; the shout queue is taken empty", function()
	local w = MobWorld.new({ x = 0, y = 0, z = 0 })
	check.eq(w.ground(90000, -50, 0), 0); check.eq((w.step({}, {}, 10, 5, 5)), 0)
	check.eq((w.move({ pos = { x = 90000, y = 0, z = 0 } }, 50, 0, 0)), 90050)
	local q = MobTalk.new()
	MobTalk.push(q, {}, "all_revenge", 30)
	check.eq(#MobTalk.due(q, {}, math.random), 0); check.eq(#q, 0)
end)
