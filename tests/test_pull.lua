-- The pull of Sephiroth's fire pillars: core/pull.lua, his script's calls for it (core/bdxcall/seph.lua), when it runs (core/bossrun.lua pull_due). Made-up scripts; REAL: KH2SORA_SEPH_GEN, else SKIP.
local check = require("lib.check")
local F = require("lib.seph_fix")
local Pull = require("kh2sora.core.pull")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
local BossRun, BossGen = require("kh2sora.core.bossrun"), require("kh2sora.core.bossgen")
local W, f2b = F.W, BdxVM.f2b
local HIS = BossGen.PULL.sephiroth
local function v(o) local r = { x = 0, z = 0 }; for k, x in pairs(HIS) do r[k] = x end for k, x in pairs(o or {}) do r[k] = x end return r end

check.run("6 cm a GFR towards him from 350 cm on, nothing at 250, outwards inside, nothing from 2,000 on", function()
	local dx, dz = Pull.step(v(), 1000, 0, 100, 1); check.near(dx, -6, 1e-9); check.near(dz, 0, 1e-9)
	check.near((Pull.step(v(), 350, 0, 100, 1)), -6, 1e-9); check.near((Pull.step(v(), 300, 0, 100, 1)), -3, 1e-9)
	check.near((Pull.step(v(), 250, 0, 100, 1)), 0, 1e-9); check.near((Pull.step(v(), 200, 0, 100, 1)), 3, 1e-9); check.near((Pull.step(v(), 100, 0, 100, 1)), 6, 1e-9)
	check.near((Pull.step(v(), 1999, 0, 100, 1)), -6, 1e-9); check.eq((Pull.step(v(), 2000, 0, 100, 1)), 0); check.eq((Pull.step(v(), 2001, 0, 100, 1)), 0)
	dx, dz = Pull.step(v({ x = 100, z = 200 }), 100, -800, 100, 2); check.near(dx, 0, 1e-9); check.near(dz, 12, 1e-9)
	dx, dz = Pull.step(v(), 300, 400, 100, 1); check.near(dx, -3.6, 1e-9); check.near(dz, -4.8, 1e-9)
	dx, dz = Pull.step(v(), 0, 0, 100, 1); check.eq(dx, 0); check.eq(dz, 0)
end)

check.run("weight 0: not pulled; else the one speed whatever the weight (EXE: least = most = speed); a reach of 0 has no end", function()
	check.eq((Pull.step(v(), 1000, 0, 0, 1)), 0); check.near((Pull.step(v(), 1000, 0, 500, 1)), -6, 1e-9); check.near((Pull.step(v(), 1000, 0, 20, 1)), -6, 1e-9)
	check.near((Pull.step(v({ reach = 0 }), 9000, 0, 100, 1)), -6, 1e-9)
end)

check.run("who runs straight away at KH2's 8 cm a GFR gets out of the pillars; who stands is drawn to 250 cm and stays there", function()
	local x = 400
	for _ = 1, 100 do x = x + 8 + (Pull.step(v(), x, 0, 100, 1)) end
	check.eq(x > 560, true, x)
	x = 1200
	for _ = 1, 600 do x = x + (Pull.step(v(), x, 0, 100, 1)) end
	check.near(x, 250, 1)
	x = 60
	for _ = 1, 600 do x = x + (Pull.step(v(), x, 0, 100, 1)) end
	check.near(x, 250, 1)
end)

check.run("Pull.on: from its beginning on, for its length; 0 = none", function()
	check.eq(Pull.on(0, 5, 2), false); check.eq(Pull.on(5, 4.99, 2), false); check.eq(Pull.on(5, 5, 2), true); check.eq(Pull.on(5, 6.99, 2), true); check.eq(Pull.on(5, 7.01, 2), false)
end)

check.run("his script's calls make it, change it and end it; two at once and a handle that is gone do no harm", function()
	local t = F.run({}, {})
	local h = F.call(t, 2, 77, { F.vec(t, W + 300, 10, -20, 30), f2b(6) })
	local r = t.fight.vacuums[h]
	check.eq(r.x, 10); check.eq(r.z, 30); check.eq(r.speed, 6); check.eq(r.near, 100); check.near(r.rate, 0.01, 1e-7); check.eq(r.reach, 0)
	F.call(t, 2, 82, { h, 0 }); F.call(t, 2, 83, { h, f2b(250) }); F.call(t, 2, 79, { h, 3 }); F.call(t, 2, 84, { h, f2b(0.02) }); F.call(t, 7, 32, { h, f2b(2000) })
	check.eq(r.near, 250); check.near(r.rate, 0.02, 1e-7); check.eq(r.reach, 2000); check.eq(r.ignore[3], true)
	check.eq(BossRun.pull(t.run), r)
	local h2 = F.call(t, 2, 77, { W + 300, f2b(6) }); check.eq(h2 ~= h, true)
	F.call(t, 2, 78, { h }); check.eq(BossRun.pull(t.run), t.fight.vacuums[h2]); F.call(t, 2, 78, { h2 }); F.call(t, 2, 78, { h }); F.call(t, 2, 78, { 0 }); F.call(t, 2, 83, { h, 0 })
	check.eq(BossRun.pull(t.run), nil)
end)

check.run("beaten, all out, gone: no pull", function()
	for _, how in ipairs({ "dead", "leaving", "left", "out" }) do
		local t = F.run({}, {})
		F.call(t, 2, 77, { F.vec(t, W + 300, 0, 0, 0), f2b(6) }); check.eq(BossRun.pull(t.run) ~= nil, true)
		if how == "left" then t.boss.left = true elseif how == "out" then BossRun.out(t.run, 1, "dead") else t.run[how] = true end
		check.eq(BossRun.pull(t.run), nil, how)
	end
end)

check.run("it is known before it begins: from the start of the motion before it, so that every player's own machine begins at that very moment", function()
	local t = F.run({}, { edit = function(d) d.motions[HIS.slot] = { len = 52, loop_top = 36 }; d.pull = HIS end })
	t.boss.pos.x, t.boss.pos.z = 40, 50
	check.eq(BossRun.pull_due(t.run), nil)
	F.call(t, 1, 11, { t.boss.handle, HIS.slot, 0 })
	local x, z, n = BossRun.pull_due(t.run); check.eq(x, 40); check.eq(z, 50); check.eq(n, HIS.at)
	t.step(10); x, z, n = BossRun.pull_due(t.run); check.near(n, HIS.at - 10, 1.01) -- (KH2's first step goes from 0 to 2)
	t.step(HIS.at - 9); x, z, n = BossRun.pull_due(t.run); check.eq(n <= 0, true)
	F.call(t, 1, 11, { t.boss.handle, 0, 0 }); check.eq(BossRun.pull_due(t.run), nil, "cut short before it began")
	F.call(t, 2, 77, { F.vec(t, W + 300, 1, 2, 3), f2b(6) }); x, z, n = BossRun.pull_due(t.run); check.eq(x, 1); check.eq(z, 3); check.eq(n, 0)
	t.run.dead = true; check.eq(BossRun.pull_due(t.run), nil)
	t = F.run({}, { edit = function(d) d.motions[HIS.slot] = { len = 52, loop_top = 36 } end }); F.call(t, 1, 11, { t.boss.handle, HIS.slot, 0 }); check.eq(BossRun.pull_due(t.run), nil, "a boss without a row")
end)

local real = F.real()
if real then
	local BossObj = require("kh2sora.core.bossobj")
	check.run("REAL: nothing of his script is without an answer", function()
		local l = BdxCall.missing(BdxVM.load(real.bdx)); check.eq(#l, 0, table.concat(l, ", "))
	end)
	check.run("REAL: the pull begins and ends on the frames BossGen.PULL names, with the numbers it names", function()
		local t = F.start(real, { at = { { 600, 0 } } })
		t.step(300)
		BossObj.act_engine(t.boss, "atk_faiga_wall")
		local start, from, to
		for f = 1, 600 do
			t.step(1)
			if t.boss.motion.slot == HIS.slot then start = start or f end
			local r = BossRun.pull(t.run)
			if r then
				from, to = from or f, f
				check.eq(r.speed, HIS.speed); check.eq(r.near, HIS.near); check.near(r.rate, HIS.rate, 1e-7); check.eq(r.reach, HIS.reach)
			elseif from then break end
		end
		print(("REAL pull: motion %d from frame %d, pull %d to %d"):format(HIS.slot, start, from, to))
		check.eq(from - start, HIS.at, "at"); check.eq(to - from + 1, HIS.len, "len")
	end)
else print("SKIP REAL (KH2SORA_SEPH_GEN)") end
