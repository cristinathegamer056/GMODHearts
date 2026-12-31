-- plan 3 Task 4: the boss's hits on the fighters. core/bosshits.lua (the row, KH2's damage, the bracket), the damage
-- records of his trigger 6 (carry 2), and the whole path under small GMod stubs: sv_boss.lua's fight -> the fighter's
-- TakeDamageInfo -> sv_hurt.lua's EntityTakeDamage hook (Guard, the hurt mapping) -> health -> PlayerDeath -> out.
-- Made-up rows and a hand-made boss script (core/bosstest.lua); no KH2 data. Several fighters (servers have 3+ players).
local check = require("lib.check")
local BossHits = require("kh2sora.core.bosshits")

-- ---------------------------------------------------------------- the pure rules
check.run("the row: (Id, SubId) as KH2 looks it up; no such sub = the id's top row; no id = nil", function()
	local atkp = { [1971] = { power = 150, sub = 0, subs = { [0] = { power = 150 }, [1] = { power = 50 } } } }
	check.eq(BossHits.row(atkp, 1971, 1).power, 50)
	check.eq(BossHits.row(atkp, 1971, 0).power, 150)
	check.eq(BossHits.row(atkp, 1971, 7).power, 150)
	check.eq(BossHits.row(atkp, 1971, nil).power, 150)
	check.eq(BossHits.row(atkp, 5, 0), nil)
end)

check.run("damage = row power x boss Strength vs the fighter's Sora-level Defense (EXE: clamps, ceil)", function()
	-- Story Roxas' level 49 row shape (lvpm: Strength 45, MaxStrength 16, MinStrength 5; made-up here)
	local boss = { str = 45, max = 16, min = 5 }
	check.eq(BossHits.damage(100, boss, 12), 16, "45 - 12 = 33, cut to MaxStrength 16")
	check.eq(BossHits.damage(150, boss, 40), 8, "45 - 40 = 5 = MinStrength: ceil(150 x 5 / 100)")
	check.eq(BossHits.damage(150, boss, 44), 8, "under MinStrength: raised to 5")
	check.eq(BossHits.damage(100, { str = 45, max = 40, min = 0 }, 12), 33, "no cut")
	check.eq(BossHits.damage(33, { str = 45, max = 40, min = 0 }, 12), 11, "ceil(33 x 33 / 100) = ceil(10.89)")
	check.eq(BossHits.damage(0, boss, 12), 0, "Power 0 = no damage")
	check.eq(BossHits.damage(100, { str = 10, max = 40, min = 0 }, 12), 0, "stat <= 0 = none")
end)

check.run("the bracket: react / ks from the row, Type 1 = unguardable", function()
	local b = BossHits.bracket("E", { react = 4, ks1 = 10, ks2 = 50, type = 1 }, { x = 1 })
	check.eq(b.ent, "E"); check.eq(b.react, 4); check.eq(b.ks1, 10); check.eq(b.ks2, 50)
	check.eq(b.unguardable, true); check.eq(b.pos.x, 1)
	check.eq(BossHits.bracket("E", { type = 0 }).unguardable, false)
end)

-- ---------------------------------------------------------------- carry 2: one damage record per live trigger 6
check.run("four fighters' hits: each trigger 6 that waits keeps its own damage record", function()
	local BdxVM = require("kh2sora.core.bdxvm")
	local BdxCall = require("kh2sora.core.bdxcall")
	require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
	require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
	local Battle = require("kh2sora.core.bdxcall.battle")
	local BossRun = require("kh2sora.core.bossrun")
	local Ring = require("kh2sora.core.ring")
	local A = require("lib.bdxasm")
	-- trigger 6: keep the record, wait a frame (halt), then add its reaction byte's group test to W[0] and count in W[4]
	local bytes = A.asm({
		"init", { "pop.sp", 0 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"dmg", { "pop.sp", 0 }, { "halt" }, { "push.d.sp", 0 }, { "syscall", 2, 8 }, { "push.d.wp", 0 }, { "add" },
		{ "pop.wp", 0 }, { "push.d.wp", 4 }, { "push", 1 }, { "add" }, { "pop.wp", 4 }, { "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [6] = "dmg" }, work = 64 })
	local run = BossRun.new({ bytes = bytes, def = {}, mode = "story", level = 49, fighters = { 1, 2, 3, 4 }, rng = 7,
		pos = function() return 0, 0, 600 end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) })
	local W = BdxVM.WORK
	-- in one frame: two hits with a reaction (4), two without (0); every trigger waits past the frame
	BossRun.hit_boss(run, 1, 1, 0, 4)
	BossRun.hit_boss(run, 2, 1, 0, 0)
	BossRun.hit_boss(run, 3, 1, 0, 4)
	BossRun.hit_boss(run, 4, 1, 0, 0)
	local recs = {}
	for _, a in pairs(run.dmg.live) do recs[a] = true end
	local n = 0
	for _ in pairs(recs) do n = n + 1 end
	check.eq(n, 4, "four records in use at once")
	BossRun.frame(run)
	check.eq(BdxVM.peek(run.vm, W + 4), 4, "all four ran on")
	check.eq(BdxVM.peek(run.vm, W + 0), 2, "each read its own record: two reactions (a shared record = the last hit's 0 four times)")
	local live = 0
	for _ in pairs(run.dmg.live) do live = live + 1 end
	check.eq(live, 0, "the ended triggers gave their records back")
	BossRun.hit_boss(run, 1, 1, 0, 4)
	local first
	for _, a in pairs(run.dmg.live) do first = a end
	check.eq(first, Battle.DMG, "a freed record is used again (the first one = Battle.DMG)")
end)

-- ---------------------------------------------------------------- plan 4 Task 6: a stopped hit's report
-- KH2: a Guard / Reflect / deflect window (atkp 161 / 162, Type 2) and the Reflect spell / Aerial Recovery bubble (Type 3)
-- are attacks; two attacks that meet (EXE, table EXE) each run EXE: flag 0x200 + the
-- reflecter (+0x90 = the other attack's owner), unless the attack's own row has RefactSelf (atkp +0x13) 2. Leaf Bracer and
-- invulnerable frames are no attack. Every stop (refused hits too: EXE marks the
-- fighter before the refuse test +0xB8 = EXE) marks the attack on that fighter.
check.run("Task 6: report_block of a SCRIPT attack: a Guard / Reflect / deflect / barrier / bubble stop reflects it (four fighters)", function()
	local BossRun = require("kh2sora.core.bossrun")
	local BossFight = require("kh2sora.core.bossfight")
	local atkp = { [7] = { refself = 0, type = 0 }, [8] = { refself = 2, type = 0 }, [9] = { refself = 1, type = 0 } }
	local function mk()
		local fight = BossFight.new({ fighters = { 1, 2, 3, 4 }, pos = function() return 0, 0, 0 end })
		return { fight = fight, def_tables = { atkp = atkp } }
	end
	local function atk(row) return { handle = 0x500, atkp_row = row, sub = 0, flags = 0x100, reflecter = 0, callback = { entry = 77, arg = 1 } } end
	for _, kind in ipairs({ "window", "reflect", "deflect", "barrier", "aerial" }) do
		local run = mk()
		local r = atk(7)
		local got = BossRun.report_block(run, r, 3, {}, kind)
		check.eq(got, true, kind .. ": reflected")
		check.eq(math.floor(r.flags / 0x200) % 2, 1, kind .. ": flag 0x200 (attack_is_reflect)")
		check.eq(r.reflecter, BossFight.handle(run.fight, 3), kind .. ": the reflecter = fighter 3's handle (attack_reflecter)")
		check.eq(math.floor(r.flags / 2) % 2, 0, kind .. ": no hit flag 2")
		check.eq(r.hit_ids and r.hit_ids[3], true, kind .. ": marked on fighter 3")
		check.eq(r.hit_ids[1] or r.hit_ids[2] or r.hit_ids[4] or false, false, kind .. ": not on the others")
		check.eq(run.cbn, nil, kind .. ": no hit callback (+0x98 is a body hit's; a clash runs +0xA4)")
	end
	local r9 = atk(9) -- RefactSelf 1 reflects too (only 2 does not)
	check.eq(BossRun.report_block(mk(), r9, 2, {}, "window"), true)
	for _, kind in ipairs({ "leaf", "invuln" }) do
		local run = mk()
		local r = atk(7)
		r.callback = nil -- (no VM here: the callback itself is the sv test below)
		check.eq(BossRun.report_block(run, r, 3, {}, kind), false, kind .. ": no attack, no reflect")
		check.eq(math.floor(r.flags / 0x200) % 2, 0, kind .. ": no flag 0x200")
		check.eq(r.hit_ids and r.hit_ids[3], true, kind .. ": still marked (EXE before the refuse)")
	end
	-- fix round 1: a refused hit is a hit for the attack: EXE sets flag 2 before the refuse (+0xC0)
	local ri = atk(7); ri.callback = nil
	BossRun.report_block(mk(), ri, 3, {}, "invuln")
	check.eq(math.floor(ri.flags / 2) % 2, 1, "invuln: flag 2 (attack_is_hit)")
	local rl = atk(7); rl.callback = nil
	BossRun.report_block(mk(), rl, 3, {}, "leaf")
	check.eq(math.floor(rl.flags / 2) % 2, 0, "leaf: no flag 2 (GUESS: its path through +0xB8 not traced)")
	local run = mk()
	local r = atk(8) -- RefactSelf 2 (Roxas' thrown Keyblade 1863: DATA) never takes the flag
	check.eq(BossRun.report_block(run, r, 3, {}, "window"), false)
	check.eq(r.flags, 0x100); check.eq(r.reflecter, 0)
	check.eq(r.hit_ids[3], true, "marked")
	r = atk(99) -- no row (an older gen): nothing to read, no reflect
	check.eq(BossRun.report_block(mk(), r, 3, {}, "window"), false)
	run = mk()
	BossFight.out(run.fight, 4, "dead")
	r = atk(7)
	check.eq(BossRun.report_block(run, r, 4, {}, "window"), false, "an out fighter reflects nothing (rule 5)")
end)

-- ---------------------------------------------------------------- fix round 1: his motion-window attacks
-- KH2's range triggers 10 [atkp, part] / 33 [atkp, part, n] of his motions (DATA B_EX390.mset) open an attack while the
-- motion's frame is in start <= f < end (EXE); its shapes are his model's collision rows of that
-- part (DATA B_EX390.mdlx). The gen gives each motion row `hits` (builder/gmod/bossdata.py). Made-up windows and rows here.
check.run("the n-th hit's SubId: the last row whose SubId low byte <= n (EXE; Switch not in the gen)", function()
	local atkp = { [7] = { power = 1, subs = { [0] = { power = 1 }, [2] = { power = 2 }, [5] = { power = 5 } } }, [8] = { power = 9 } }
	check.eq(BossHits.rehit_sub(atkp, 7, 0), 0)
	check.eq(BossHits.rehit_sub(atkp, 7, 1), 0)
	check.eq(BossHits.rehit_sub(atkp, 7, 2), 2)
	check.eq(BossHits.rehit_sub(atkp, 7, 4), 2)
	check.eq(BossHits.rehit_sub(atkp, 7, 9), 5)
	check.eq(BossHits.rehit_sub(atkp, 8, 3), 0, "no subs: SubId 0")
end)

local function wrun(motions, atkp, ids, at)
	local BdxCall = require("kh2sora.core.bdxcall")
	require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
	require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
	local BossRun = require("kh2sora.core.bossrun")
	local Ring = require("kh2sora.core.ring")
	local A = require("lib.bdxasm")
	-- init: sysobj_motion_start(his handle, 201, blend 0) (EXE); main waits
	local bytes = A.asm({
		"init", { "pop.wp", 4 }, { "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	return BossRun.new({ bytes = bytes, def = { motions = motions, tables = { atkp = atkp } }, mode = "story", level = 49,
		fighters = ids, rng = 7, pos = function(id) local p = at[id]; if p then return p[1], p[2], p[3] end end,
		registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }) }), BossRun
end
-- runs n frames; per frame: the motion frame and the fighters hit (each reported as a hit)
local function play(run, BossRun, n)
	local out = {}
	for _ = 1, n do
		BossRun.frame(run)
		local f = math.floor(run.boss.motion.t)
		for _, h in ipairs(BossRun.hits(run)) do
			out[#out + 1] = { f = f, id = h.id, sub = h.sub, row = h.row, pos = h.pos }
			BossRun.report_hit(run, h.r, h.id, h)
		end
		BossRun.end_frame(run)
	end
	return out
end
local function ball(x, y, z, r) return { kind = 3, r = r, h = r, at = { x, y, z } } end

check.run("a p201 window hits a fighter only inside its GFR range (three fighters, once per window, again next loop)", function()
	-- a 40-GFR loop (over the 30 safe GFR of a hit); window 10 <= f < 14; a ball 60 cm, 100 cm in front of his feet, 50 cm up (entity row, bone 0x4000)
	local motions = { [201] = { len = 40, loop_top = 0, hits = { { start = 10, stop = 14, atkp = 5, group = 4, n = -1,
		shapes = { ball(0, 50, 100, 60) } } } } }
	local atkp = { [5] = { power = 10, react = 4, type = 0 } }
	-- he faces +z (yaw 0): 1 in front, 2 behind, 3 in front 40 cm to the side
	local run, BossRun = wrun(motions, atkp, { 1, 2, 3 }, { [1] = { 0, 0, 100 }, [2] = { 0, 0, -300 }, [3] = { 40, 0, 100 } })
	local hits = play(run, BossRun, 85)
	local by = {}
	for _, h in ipairs(hits) do
		check.eq(h.f >= 10 and h.f < 14, true, "frame " .. h.f .. " is in the window")
		check.eq(h.row, 5); check.eq(h.sub, 0)
		by[h.id] = (by[h.id] or 0) + 1
	end
	check.eq(by[1], 2, "fighter 1: once per loop (85 frames = two windows)")
	check.eq(by[3], 2)
	check.eq(by[2], nil, "behind him: never")
	check.near(hits[1].pos[3], 100, 1e-6, "the touching shape's place")
	check.near(hits[1].pos[2], -50, 1e-6, "50 cm up = y -50 (y down)")
	-- out of the window there is no live motion attack
	for _ = 1, 30 do
		BossRun.frame(run)
		local f = math.floor(run.boss.motion.t)
		local n = 0
		for _, r in ipairs(require("kh2sora.core.bossfight").attacks_live(run.fight)) do if r.motion then n = n + 1 end end
		check.eq(n, (f >= 10 and f < 14) and 1 or 0, "frame " .. f)
		BossRun.end_frame(run)
	end
end)

check.run("a window row with Interval hits again after it, with the n-th SubId (EXE)", function()
	local motions = { [201] = { len = 60, loop_top = 60, hits = { { start = 10, stop = 20, atkp = 5, group = 4, n = -1,
		shapes = { ball(0, 50, 100, 60) } } } } }
	local atkp = { [5] = { power = 10, interval = 4, subs = { [0] = { power = 10, interval = 4 }, [1] = { power = 5, interval = 4 } } } }
	local run, BossRun = wrun(motions, atkp, { 1, 2, 3 }, { [1] = { 0, 0, 100 }, [2] = { 10, 0, 100 }, [3] = { -10, 0, 100 } })
	local hits = play(run, BossRun, 40)
	local f1 = {}
	for _, h in ipairs(hits) do if h.id == 1 then f1[#f1 + 1] = h.f .. ":" .. h.sub end end
	check.eq(table.concat(f1, " "), "10:0 14:1 18:1")
	check.eq(#hits, 9, "each of the three fighters: 3 hits")
end)

-- Hit groups (fix round 1, M4; EXE). Every attack has its own
-- mark on a fighter AND a group: its row's ComboGroup (DATA atkp +0x2C) if not 0, else the last attack's group for a range 33
-- whose third value is above 0, else a new one (range 10; frame trigger 25 makes the "last" one new). A fighter just hit is
-- safe from every OTHER group for 30 GFR, which do not run while he plays a hurt motion; a refused attack is spent on him.
-- The n of the SubId counts the hits of one group in a row.
local function at_feet(start, stop, atkp, n) return { start = start, stop = stop, atkp = atkp, group = atkp, n = n, shapes = { ball(0, 50, 0, 200) } } end
local THREE = { [1] = { 0, 0, 100 }, [2] = { 5, 0, 100 }, [3] = { -5, 0, 100 } }
local function groups(hits, atkp, opt)
	opt = opt or {}
	local run, BossRun = wrun({ [201] = { len = 120, loop_top = 120, hits = hits, ft = opt.ft } }, atkp, { 1, 2, 3 }, THREE)
	run.hurting = opt.hurting
	local by = { {}, {}, {} }
	for _, h in ipairs(play(run, BossRun, 100)) do local t = by[h.id]; t[#t + 1] = h.f .. ":" .. h.row .. "." .. h.sub end
	for i = 1, 3 do by[i] = table.concat(by[i], " ") end
	return by, run
end

check.run("M4: two range-10 windows at the same time are two groups: each fighter is hit by one, safe from the other", function()
	local by = groups({ at_feet(10, 20, 5, -1), at_feet(12, 20, 6, -1) }, { [5] = { power = 10 }, [6] = { power = 20 } })
	for i = 1, 3 do check.eq(by[i], "10:5.0", "fighter " .. i) end
end)

check.run("M4: a third value above 0 joins the last attack's group: both hit, the second with the next SubId", function()
	local atkp = { [5] = { power = 10 }, [6] = { power = 100, subs = { [0] = { power = 100 }, [1] = { power = 25 } } } }
	for _, n in ipairs({ 1, 7 }) do -- (any value: it is no group number)
		check.eq(groups({ at_feet(10, 20, 5, -1), at_feet(12, 20, 6, n) }, atkp)[2], "10:5.0 12:6.1")
	end
	-- range 33 with 0: a new one
	check.eq(groups({ at_feet(10, 20, 5, -1), at_feet(12, 20, 6, 0) }, atkp)[2], "10:5.0")
	-- frame trigger 25 between them: a new one too
	check.eq(groups({ at_feet(10, 20, 5, -1), at_feet(12, 20, 6, 1) }, atkp, { ft = { { 25, 11, {} } } })[2], "10:5.0")
end)

check.run("M4: rows with one ComboGroup hit side by side (his 208 / 210: both hands), 255 always hits", function()
	local w = { at_feet(10, 20, 5, -1), at_feet(12, 20, 6, -1) }
	check.eq(groups(w, { [5] = { power = 10, cgroup = 51 }, [6] = { power = 20, cgroup = 51 } })[1], "10:5.0 12:6.0")
	check.eq(groups(w, { [5] = { power = 10, cgroup = 51 }, [6] = { power = 20, cgroup = 52 } })[1], "10:5.0")
	check.eq(groups(w, { [5] = { power = 10 }, [6] = { power = 20, cgroup = 255 } })[1], "10:5.0 12:6.0")
end)

check.run("M4: safe for 30 GFR after the hit; the time stands still while he plays a hurt motion, for each fighter alone", function()
	local atkp = { [5] = { power = 10 }, [6] = { power = 20 } }
	check.eq(groups({ at_feet(10, 12, 5, -1), at_feet(39, 41, 6, -1) }, atkp)[1], "10:5.0", "29 GFR later: refused, and spent")
	check.eq(groups({ at_feet(10, 12, 5, -1), at_feet(41, 43, 6, -1) }, atkp)[1], "10:5.0 41:6.0")
	local t = 0
	local by = groups({ at_feet(10, 12, 5, -1), at_feet(45, 47, 6, -1) }, atkp, { hurting = function(id)
		if id == 1 then t = t + 1 end
		return id == 1 and t > 12 and t <= 32
	end })
	check.eq(by[1], "10:5.0", "20 GFR of a flinch: still safe"); check.eq(by[2], "10:5.0 45:6.0"); check.eq(by[3], by[2])
end)

check.run("M4: script attacks: one group hits again with every attack, two groups do not within 30 GFR; the mark is each attack's own", function()
	for _, c in ipairs({ { 9, 9, 2 }, { 9, 10, 1 }, { -1, -1, 1 } }) do
		local run, BossRun = wrun({ [201] = { len = 60 } }, { [5] = { power = 10, type = 1 } }, { 1, 2, 3 }, THREE)
		local Battle = require("kh2sora.core.bdxcall.battle")
		local call = require("kh2sora.core.bdxcall").get(2, 10).fn
		for i = 1, 2 do
			local h = call(run.vm, { run.boss.handle, 5, c[i], 0 }, run.ctx)[1]
			run.fight.attacks[h].shape.pos, run.fight.attacks[h].shape.r = { 0, -50, 0 }, 200
			run.fight.attacks[h].shape.r2 = 200
		end
		local n = 0
		for _, h in ipairs(play(run, BossRun, 10)) do if h.id == 2 then n = n + 1 end end
		check.eq(n, c[3], "groups " .. c[1] .. " and " .. c[2])
	end
end)

check.run("a bone row follows its per-GFR track (his drawn body), turned by his yaw", function()
	local tr = {}
	for g = 10, 13 do tr[g] = { 0, 50, 100 + 200 * (g - 10) } end -- the hand sweeps forward 2 m a frame
	local motions = { [201] = { len = 60, loop_top = 60, hits = { { start = 10, stop = 14, atkp = 5, group = 4, n = -1,
		shapes = { { kind = 3, r = 40, h = 40, track = tr } } } } } }
	local run, BossRun = wrun(motions, { [5] = { power = 10 } }, { 1, 2, 3 },
		{ [1] = { 0, 0, 500 }, [2] = { 0, 0, 300 }, [3] = { 0, 0, 900 } })
	local hits = play(run, BossRun, 30)
	local f = {}
	for _, h in ipairs(hits) do f[h.id] = h.f end
	check.eq(f[1], 12); check.eq(f[2], 11); check.eq(f[3], nil, "past the track's end")
	-- yaw pi/2: his forward is +x
	run, BossRun = wrun(motions, { [5] = { power = 10 } }, { 1, 2, 3 }, { [1] = { 500, 0, 0 }, [2] = { 0, 0, 500 }, [3] = { -500, 0, 0 } })
	require("kh2sora.core.bossobj").set_yaw(run.boss, math.pi / 2)
	hits = play(run, BossRun, 30)
	check.eq(#hits, 1); check.eq(hits[1].id, 1)
end)

check.run("an upright ellipsoid row: wide and flat (EXE shape 0; the test vs the fighter's body GUESS)", function()
	local BossRun = require("kh2sora.core.bossrun")
	local e = { pos = { 0, -20, 0 }, r = 300, h = 20 }
	check.eq(BossRun.touch(e, 250, 0, 0), true, "250 cm out, on the floor")
	check.eq(BossRun.touch(e, 0, -300, 0), false, "3 m above it (feet at y -300)")
	check.eq(BossRun.touch(e, 400, 0, 0), false)
end)

-- ---------------------------------------------------------------- the whole path (GMod stubs)
local logs, chat, g2, cmds, hooks, cbs, nets = {}, {}, {}, {}, {}, {}, {}
local cv = {
	kh2sora_feature_bosses = "1", kh2sora_boss_admins = "0", kh2sora_boss_level = "49", kh2sora_sora_level = "50", kh2sora_sora_level_data = "99", kh2sora_power_boosts = "0",
	kh2sora_boss_ring = "900", kh2sora_boss_max = "8", kh2sora_debug_boss = "1", kh2sora_debug_tools = "1", kh2sora_hp_scale = "1",
	kh2sora_feature_hurt = "1", kh2sora_feature_guard = "1", kh2sora_debug_move = "1",
}
local function cvar(n)
	return {
		GetBool = function() return tonumber(cv[n]) ~= nil and tonumber(cv[n]) ~= 0 end,
		GetInt = function() return math.floor(tonumber(cv[n]) or 0) end,
		GetFloat = function() return tonumber(cv[n]) or 0 end,
		GetString = function() return cv[n] end,
	}
end
_G.GetConVar = function(n) return cv[n] and cvar(n) or nil end
_G.SERVER, _G.CLIENT = true, false
local tick = 1
_G.engine = { TickCount = function() return tick end, TickInterval = function() return 1 / 60 end }
local soralevel = { v = 2, hp = 120, lv = {}, hpl = {} }
-- boss fix wave A1: HP 100 at every level (= the stub players' 100 at kh2sora_hp_scale 1: the damage tests see no change)
for l = 1, 99 do soralevel.lv[l] = { str = 30, mag = 20, def = 12 }; soralevel.hpl[l] = 90 end
_G.KH2Sora = {
	Say = function(p, l) p:ChatPrint(l) end,
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	IsDead = function() return false end,
	ReactStart = function() end,
	CanHitPlayer = function() return false end,
	GenLoad = { read = function(_, p) if p == "kh2sora/gen/soralevel.lua" then return soralevel end end },
}
_G.SetGlobal2String = function(k, v) g2[k] = v end
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.cvars = { AddChangeCallback = function(n, fn) cbs[n] = fn end }
_G.game = { SinglePlayer = function() return false end }
_G.FrameTime = function() return 1 / 60 end
local now = 0
_G.CurTime = function() return now end
_G.AddCSLuaFile = function() end
_G.MASK_PLAYERSOLID, _G.MASK_SOLID_BRUSHONLY, _G.MOVETYPE_NONE, _G.SOLID_BBOX, _G.COLLISION_GROUP_NPC, _G.SIMPLE_USE, _G.DMG_SLASH = 1, 2, 0, 2, 9, 3, 4
_G.MOVETYPE_VPHYSICS = 6
_G.include = function(p) return assert(loadfile("addon/kh2sora/lua/" .. p))() end
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()

local V = {}
V.__index = V
local function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, k) if type(a) == "number" then a, k = k, a end; return Vector(a.x * k, a.y * k, a.z * k) end
V.__unm = function(a) return Vector(-a.x, -a.y, -a.z) end
function V:DistToSqr(b) local d = self - b; return d.x * d.x + d.y * d.y + d.z * d.z end
function V:Length() return math.sqrt(self.x * self.x + self.y * self.y + self.z * self.z) end
function V:IsZero() return self.x == 0 and self.y == 0 and self.z == 0 end
_G.Vector = Vector
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.util = {
	TraceLine = function(t)
		local hit = (t.start.z >= 0) ~= (t.endpos.z >= 0) or t.endpos.z == 0
		return { Hit = hit, StartSolid = false, HitPos = Vector(t.start.x, t.start.y, 0), HitNormal = Vector(0, 0, 1) }
	end,
	TraceHull = function() return { Hit = false, StartSolid = false } end,
	AddNetworkString = function(n) nets[n] = true end,
}
_G.net = { WriteFloat = function() end, Start = function() end, WriteUInt = function() end, WriteString = function() end, Broadcast = function() end,
	Send = function() end, Receive = function() end, ReadUInt = function() return 0 end } -- plan 3 Task 5: offers / presses
_G.NULL = _G.NULL or { removed = true }

local Pack = require("kh2sora.core.loco_pack")
local players = {}
local function mkply(id, x, y, yaw)
	local p = { id = id, pos = Vector(x, y, 0), alive = true, sora = true, admin = false, health = 100, yaw = yaw or 0,
		mode = Pack.mode_id("idle"), gfr = 0, inv = 0, bseq = 0, bdone = 0, hseq = 0, iframes = 0, react = nil, removed = false }
	function p:UserID() return self.id end
	function p:GetPos() return self.pos end
	function p:SetPos(v) self.pos = v end
	function p:Alive() return self.alive end
	function p:IsAdmin() return self.admin end
	function p:IsListenServerHost() return self.id == 1 end
	function p:IsPlayer() return true end
	function p:SetNW2Entity() end -- plan 3 Task 5 (sv_boss.lua: the boss a fighter fights)
	function p:SetNW2String() end -- (Data Axel plan Task 20: the start scene's length and his place)
	function p:SetNW2Float(k, v) self.nw2f = self.nw2f or {}; self.nw2f[k] = v end -- D-BOSS-32: the intro camera's start
	function p:GetNW2Float(k, d) return self.nw2f and self.nw2f[k] or d end
	function p:IsNPC() return false end
	function p:IsNextBot() return false end
	function p:IsWorld() return false end
	function p:IsWeapon() return false end
	function p:GetClass() return "player" end
	function p:ChatPrint(s) chat[#chat + 1] = self.id .. ": " .. s end
	function p:GetEyeTrace() return { HitPos = Vector(0, 0, 0) } end
	function p:GetForward() return Vector(1, 0, 0) end
	function p:GetVelocity() return Vector(0, 0, 0) end
	function p:SetVelocity() end
	function p:WorldSpaceCenter() return self.pos + Vector(0, 0, 36) end
	function p:GetYaw() return self.yaw end
	function p:GetMode() return self.mode end
	function p:GetModeGFR() return self.gfr end
	function p:GetKS_guard_inv() return self.inv end
	function p:GetKS_block_done() return self.bdone end
	function p:GetBlockSeq() return self.bseq end
	function p:SetBlockSeq(v) self.bseq = v end
	function p:SetBlockDir(v) self.bdir = v end
	function p:GetKS_iframes() return self.iframes end
	function p:GetHitSeq() return self.hseq end
	function p:SetHitSeq(v) self.hseq = v end
	function p:SetHitReact(v) self.react = v end
	function p:SetHitKs1(v) self.ks1 = v end
	function p:SetHitKs2(v) self.ks2 = v end
	function p:SetHitDir(v) self.hdir = v end
	function p:Health() return self.health end
	function p:GetMaxHealth() return self.maxh or 100 end
	function p:SetMaxHealth(n) self.maxh = n end -- boss fix wave A1
	function p:SetHealth(n) self.health = n end
	-- GMod: EntityTakeDamage hooks first (sv_hurt.lua: true = taken away), then the health; 0 = dead (PlayerDeath)
	function p:TakeDamageInfo(d)
		local r = hooks["EntityTakeDamage/kh2sora_hurt"](self, d)
		if r == true then return end
		self.health = self.health - d:GetDamage()
		if self.health <= 0 and self.alive then
			self.alive = false
			hooks["PlayerDeath/kh2sora_boss"](self)
		end
	end
	players[#players + 1] = p
	return p
end
_G.player = { GetAll = function() return players end, GetHumans = function() return players end, GetBots = function() return {} end }
_G.Player = function(id) for _, p in ipairs(players) do if p.id == id then return p end end end
_G.DamageInfo = function()
	local d = { force = Vector(0, 0, 0), dpos = Vector(0, 0, 0) }
	function d:SetAttacker(a) self.att = a end
	function d:SetInflictor(a) self.inf = a end
	function d:SetDamageType(t) self.type = t end
	function d:SetDamage(n) self.dmg = n end
	function d:SetDamagePosition(v) self.dpos = v end
	function d:GetAttacker() return self.att end
	function d:GetInflictor() return self.inf or self.att end
	function d:GetDamageType() return self.type or 0 end
	function d:GetDamage() return self.dmg or 0 end
	function d:GetDamageForce() return self.force end
	function d:GetDamagePosition() return self.dpos end
	return d
end
KH2Sora.IsSora = function(p) return p.sora == true end

_G.ENT = {}
assert(loadfile("addon/kh2sora/lua/entities/kh2sora_boss.lua"))()
local ENT = _G.ENT
local made = {}
_G.ents = { Create = function()
	local e = { pos = Vector(), removed = false }
	for k, f in pairs(ENT) do e[k] = f end
	function e:SetPos(v) self.pos = v end
	function e:SetNW2Vector() end -- plan 5 Task 5: the ring's centre
	function e:SetNW2Float() end -- bosstarget: the ring's radius
	function e:GetPos() return self.pos end
	function e:SetModel(m) self.model = m end
	function e:SetAngles(a) self.ang = a end
	function e:Spawn() self:Initialize() end
	function e:Remove() self.removed = true; for k, fn in pairs(hooks) do if k:find("^EntityRemoved/") then fn(self) end end end
	function e:NextThink() end
	function e:IsWorld() return false end
	function e:IsPlayer() return false end
	function e:IsNPC() return false end
	function e:IsNextBot() return false end
	function e:IsWeapon() return false end
	function e:EntIndex() return 87 end
	function e:GetClass() return "kh2sora_boss" end
	for _, n in ipairs({ "SetMoveType", "SetSolid", "SetCollisionBounds", "SetCollisionGroup", "SetUseType" }) do e[n] = function() end end
	e.nw = {}
	function e:NetworkVar(_, _, n)
		self["Set" .. n] = function(s, v) s.nw[n] = v end
		self["Get" .. n] = function(s) return s.nw[n] end
	end
	if e.SetupDataTables then e:SetupDataTables() end
	made[#made + 1] = e
	return e
end }

assert(loadfile("addon/kh2sora/lua/kh2sora/sv_hurt.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
local rawSpawn = cmds.kh2sora_boss_spawn
local function spawn(p, name) now = now + 2; return rawSpawn(p, nil, { name, "story" }) end
local function has(pat) for _, l in ipairs(logs) do if l:find(pat) then return l end end end
local function count(pat) local n = 0; for _, l in ipairs(logs) do if l:find(pat) then n = n + 1 end end; return n end

-- the hand-made boss with our own rows: it swings its 150 cm ball at its own spot every 2 s (core/bosstest.lua)
local BossTest = require("kh2sora.core.bosstest")
local function register(name, row)
	local def = BossTest.def()
	def.name, def.label = name, name
	def.tables.atkp = { [BossTest.ATKP] = row }
	for l = 1, 99 do def.tables.lv[l] = { 100, 45, 26, 16, 5 } end -- HP %, Strength 45, Defense 26, MaxStrength 16, Min 5 (ours)
	KH2Sora.BossRegister(name, def)
end
register("t0", { power = 100, react = 4, ks1 = 10, ks2 = 50, type = 0, revenge = 0 })
register("t1", { power = 100, react = 3, ks1 = 75, ks2 = 0, type = 1, revenge = 0 })

-- three fighters around the ring's centre, 30 u (76 cm) out: inside his ball, he does not walk (NEAR 120 cm)
local a, b, c = mkply(1, 30, 0, 180), mkply(2, -30, 0, 0), mkply(3, 0, 30, -90)
local function fresh()
	cmds.kh2sora_dbg_boss_end(a)
	for _, p in ipairs(players) do
		p.alive, p.health, p.hseq, p.bseq, p.bdone, p.react, p.mode, p.gfr, p.inv = true, 100, 0, 0, 0, nil, Pack.mode_id("idle"), 0, 0
	end
	a.pos, b.pos, c.pos = Vector(30, 0, 0), Vector(-30, 0, 0), Vector(0, 30, 0)
	logs = {}
end
local function swing(boss) -- to just past his first swing (frame 120)
	for _ = 1, 125 do now = now + 1 / 60; tick = tick + 1; boss:Think() end
end

check.run("an attack row's reaction id reaches HurtTake as KH2 react (three fighters, one hit each)", function()
	fresh()
	spawn(a, "t0")
	local boss = made[#made]
	check.eq(boss.removed, false, table.concat(logs, " | "))
	check.eq(has("^BOSS fight fighters=1,2,3 ") ~= nil, true)
	swing(boss)
	for _, p in ipairs({ a, b, c }) do
		check.eq(p.hseq, 1, "fighter " .. p.id .. " hit once")
		check.eq(p.react, 4, "atkp EnemyReaction 4, not a GMod damage-type guess")
		check.eq(p.ks1, 10); check.eq(p.ks2, 50)
	end
	check.eq(count("^BOSS atk %d row=1 "), 3)
	check.eq(KH2Sora.BossAtk, nil, "bracket closed")
end)

check.run("damage = row power x boss Strength vs the fighter's Sora-level Defense", function()
	-- Sora level 50 here: Defense 12 (the soralevel stub); his sheet: Strength 45, MaxStrength 16, MinStrength 5
	local want = BossHits.damage(100, { str = 45, max = 16, min = 5 }, 12)
	check.eq(want, 16, "45 - 12 = 33 cut to his MaxStrength")
	for _, p in ipairs({ a, b, c }) do check.eq(p.health, 100 - want, "fighter " .. p.id) end
	check.eq(has("^BOSS atk 1 row=1 sub=0 kh2=16 gmod=16") ~= nil, true, table.concat(logs, " | "))
	check.eq(has("^BOSS soralevel level=50 str=30 def=12") ~= nil, true)
end)

check.run("Guard blocks a guardable row, not an unguardable one (atkp Type 1, DATA / EXE)", function()
	fresh()
	spawn(a, "t0")
	local boss = made[#made]
	-- fighter a guards, facing the boss (GMod yaw 180 = -x: the boss is at the centre, a at +x); its window 6..37
	a.mode, a.gfr = Pack.mode_id("guard"), 10
	local function hold() a.gfr = 10 end
	for _ = 1, 125 do now = now + 1 / 60; tick = tick + 1; hold(); boss:Think() end
	check.eq(a.hseq, 0, "a: blocked, no hurt reaction")
	check.eq(a.health, 100, "a: no damage")
	check.eq(a.bseq, 1, "a: the Reflect queued (Guard's window)")
	check.eq(b.hseq, 1, "b: hit"); check.eq(c.hseq, 1, "c: hit")
	check.eq(b.health < 100, true)
	check.eq(has("^GUARD block kind=window") ~= nil, true, table.concat(logs, " | "))
	check.eq(has("^BOSS atk 1 row=1 .*blocked=window") ~= nil, true, table.concat(logs, " | "))
	-- the Type 1 row: the same Guard does not stop it
	fresh()
	spawn(a, "t1")
	boss = made[#made]
	a.mode, a.gfr = Pack.mode_id("guard"), 10
	for _ = 1, 125 do now = now + 1 / 60; tick = tick + 1; hold(); boss:Think() end
	check.eq(a.hseq, 1, "a: hit through the Guard")
	check.eq(a.react, 3)
	check.eq(a.health < 100, true)
	check.eq(a.bseq, 0, "no Reflect")
	check.eq(has("^GUARD pass why=magic") ~= nil, true, table.concat(logs, " | "))
end)

check.run("a guard from behind does not block (the attack's place, not the fighter's own)", function()
	fresh()
	spawn(a, "t0")
	local boss = made[#made]
	a.mode, a.yaw = Pack.mode_id("guard"), 0 -- facing away from the boss
	for _ = 1, 125 do now = now + 1 / 60; tick = tick + 1; a.gfr = 10; boss:Think() end
	check.eq(a.hseq, 1, "hit in the back")
	a.yaw = 180
end)

check.run("a knocked-out fighter is BossFight.out(..., 'dead'); the others fight on; all out = lost", function()
	fresh()
	spawn(a, "t0")
	local boss = made[#made]
	a.health = 10 -- 16 kills
	swing(boss)
	check.eq(a.alive, false)
	check.eq(has("^BOSS out 1 dead$") ~= nil, true, table.concat(logs, " | "))
	check.eq(boss.removed, false, "b and c fight on")
	check.eq(KH2Sora.BossCanHit(a, boss), false, "out is final")
	check.eq(KH2Sora.BossCanHit(b, boss), true)
	b.health, c.health = 10, 10
	for _ = 1, 125 do now = now + 1 / 60; tick = tick + 1; boss:Think() end
	check.eq(has("^BOSS out 2 dead$") ~= nil, true)
	check.eq(has("^BOSS out 3 dead$") ~= nil, true)
	check.eq(has("^BOSS lost$") ~= nil, true)
	local struck = count("^BOSS atk ")
	check.eq(boss.removed, false, "D-BOSS-47: he stays until the game over screen would come")
	for _ = 1, 260 do now = now + 1 / 60; tick = tick + 1; if not boss.removed then boss:Think() end end
	check.eq(boss.removed, true)
	check.eq(count("^BOSS atk "), struck, "his attacks meet nobody any more")
	check.eq(count("^BOSS atk 1 "), 1, "a dead fighter is never hit again")
end)

check.run("a Type 0 window row is blocked by Guard in front; the others are hit (motion window, three fighters)", function()
	local A = require("lib.bdxasm")
	local def = BossTest.def()
	def.name, def.label = "tw", "tw"
	def.bdx = A.asm({
		"init", { "pop.wp", 4 },
		{ "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, -- btlobj_set_sheet(obj, 1, 0)
		{ "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" }, -- motion 201
		"main", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.tables.atkp = { [9] = { power = 100, react = 4, ks1 = 10, ks2 = 50, type = 0 } }
	for l = 1, 99 do def.tables.lv[l] = { 100, 45, 26, 16, 5 } end
	-- a 60-GFR loop, window 20 <= f < 24: a 150 cm ball at his feet (made up)
	def.motions = { [201] = { len = 60, loop_top = 0, hits = { { start = 20, stop = 24, atkp = 9, group = 4, n = -1,
		shapes = { { kind = 3, r = 150, h = 150, at = { 0, 0, 0 } } } } } } }
	KH2Sora.BossRegister("tw", def)
	fresh()
	spawn(a, "tw")
	local boss = made[#made]
	check.eq(boss.removed, false, table.concat(logs, " | "))
	a.mode = Pack.mode_id("guard")
	for _ = 1, 40 do now = now + 1 / 60; tick = tick + 1; a.gfr = 10; boss:Think() end
	check.eq(a.hseq, 0, "a: blocked")
	check.eq(a.health, 100)
	check.eq(a.bseq, 1, "a: Reflect queued")
	check.eq(b.hseq, 1); check.eq(c.hseq, 1)
	check.eq(b.react, 4)
	check.eq(b.health, 84, "16: the same damage path as his script's attacks")
	check.eq(has("^BOSS atk 1 row=9 sub=0 .*blocked=window") ~= nil, true, table.concat(logs, " | "))
	check.eq(count("^BOSS atk "), 3, "one hit each in the window")
end)

-- D-BOSS-37: the whole path with the real Guard (sv_hurt.lua -> report_block): the swing of "tw" with a row that has a reaction (his 1820's
-- shape: RefactSelf 0, ReflectedMotion 140; numbers made up)
local function staggerBoss(name, refself)
	local A = require("lib.bdxasm")
	local def = BossTest.def()
	def.name, def.label = name, name
	def.bdx = A.asm({
		"init", { "pop.wp", 4 },
		{ "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.tables.atkp = { [9] = { power = 100, react = 4, ks1 = 10, ks2 = 50, type = 0, refself = refself, refother = 0, refmotion = 140 } }
	for l = 1, 99 do def.tables.lv[l] = { 100, 45, 26, 16, 5 } end
	def.motions = { [0] = { len = 60, loop_top = 0 }, [10] = { len = 58, loop_top = 58 }, [12] = { len = 58, loop_top = 58 },
		[140] = { len = 188, loop_top = 188 }, [201] = { len = 60, loop_top = 0, rg = { { 36, 0, -1, { 1 } } }, hits = {
			{ start = 20, stop = 24, atkp = 9, group = 4, n = -1, shapes = { { kind = 3, r = 150, h = 150, at = { 0, 0, 0 } } } } } } }
	def.motions_exact, def.btl_bits = true, 2
	def.patn, def.patn_order = { [1] = { [4] = 0, [5] = 0 } }, { 1 }
	KH2Sora.BossRegister(name, def)
end
staggerBoss("ts0", 0); staggerBoss("ts2", 2)
check.run("a real Guard staggers him: spark + Reflect for the guarder, b hit by the same swing, c's hit lands in that moment", function()
	fresh()
	spawn(a, "ts0")
	local boss = made[#made]
	a.mode, c.pos = Pack.mode_id("guard"), Vector(0, 300, 0) -- c stands outside the swing
	local hitAt
	for i = 1, 40 do
		now = now + 1 / 60; tick = tick + 1; a.gfr = 10; boss:Think()
		if not hitAt and has("^BOSS stagger by=1 row=9 slot=140") then hitAt = i; KH2Sora.BossTakeHit(boss, c, { power = 100, react = 3, ks1 = 75, ks2 = 0, stat = 1 }, 20, 0) end
	end
	check.eq(hitAt ~= nil, true, table.concat(logs, " | "))
	check.eq(a.health, 100, "a: blocked"); check.eq(a.bseq, 1, "a: one block (its spark and sound: BlockSeq -> cl_fx.lua system.11, SE)")
	check.eq(b.hseq, 1, "b: hit by the same swing"); check.eq(c.hseq, 0)
	check.eq(has("^BOSS motion slot=1[02] ") ~= nil, true, "c's hit makes him flinch: he is open")
	check.eq(has("^BOSS atk 1 row=9 .*blocked=window reflected") ~= nil, true)
	check.eq(count("^BOSS atk "), 2, "the swing ends with the stagger: its next loop hits nobody")
end)
check.run("RefactSelf 2: the same Guard only stops it (his first spin): he goes on, the next loop comes", function()
	fresh()
	spawn(a, "ts2")
	local boss = made[#made]
	a.mode = Pack.mode_id("guard")
	for _ = 1, 100 do now = now + 1 / 60; tick = tick + 1; a.gfr = 10; boss:Think() end
	check.eq(count("^BOSS stagger"), 0); check.eq(a.bseq >= 1, true); check.eq(count("^BOSS atk [23] "), 2 * math.floor((100 + 60 - 20) / 60), "b and c: hit in every loop")
end)

-- plan 4 Task 6: a script attack that waits for attack_is_reflect, as his thrown-Keyblade helper does (B_EX390 script
-- L14223..L14361: is_reflect -> attack_reflecter -> attack_free -> a new attack flying back). Ours (made up): at frame 100 a
-- 150 cm ball at his feet (row 7, live until reflected); each frame, if attack_is_reflect: W20 = attack_reflecter, free
-- it, and a reflecter != 0 makes the new attack row 8 (log "boss attack new <h> atkp 8").
local function reflectBoss(name, row)
	local A = require("lib.bdxasm")
	local def = BossTest.def()
	def.name, def.label = name, name
	def.bdx = A.asm({
		"init", { "pop.wp", 4 },
		{ "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, -- btlobj_set_sheet(obj, 1, 0)
		"main",
		{ "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 },
		{ "push.d.wp", 8 }, { "push", 100 }, { "sub" }, { "bnez", "live" },
		{ "push.wp", 0 }, { "push", 7 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 12 }, -- attack_new
		{ "push.d.wp", 12 }, { "push.s", 150 }, { "push.s", 0 }, { "syscall", 2, 11 }, -- attack_set_radius
		{ "push.wp", 0 }, { "syscall", 1, 147 }, { "memcpy.wp", 16, 48 }, -- obj_pos
		{ "push.d.wp", 12 }, { "push.wp", 48 }, { "syscall", 2, 12 }, -- attack_set_pos
		{ "push.d.wp", 12 }, { "push", "hitcb" }, { "push", 0 }, { "syscall", 2, 38 }, -- attack_set_hit_callback
		"live",
		{ "push.d.wp", 12 }, { "beqz", "wait" },
		{ "push.d.wp", 12 }, { "syscall", 2, 39 }, { "beqz", "wait" }, -- attack_is_reflect
		{ "push.d.wp", 12 }, { "syscall", 2, 44 }, { "pop.wp", 20 }, -- attack_reflecter
		{ "push.d.wp", 12 }, { "syscall", 2, 13 }, { "push", 0 }, { "pop.wp", 12 }, -- attack_free
		{ "push.d.wp", 20 }, { "beqz", "wait" },
		{ "push.wp", 0 }, { "push", 8 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 24 }, -- flies back
		"wait",
		{ "halt" }, { "b", "main" },
		"hitcb", { "pop.sp", 0 }, -- the hit callback (fix round 1): one "boss attack new <h> atkp 9" line per call
		{ "push.wp", 0 }, { "push", 9 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 28 }, { "ret" },
	}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.tables.atkp = { [7] = row, [8] = { power = 0, type = 0, refself = 2 }, [9] = { power = 0, type = 0, refself = 2 } }
	for l = 1, 99 do def.tables.lv[l] = { 100, 45, 26, 16, 5 } end
	KH2Sora.BossRegister(name, def)
end
reflectBoss("tr0", { power = 100, react = 4, ks1 = 10, ks2 = 50, type = 0, refself = 0 })
reflectBoss("tr2", { power = 100, react = 4, ks1 = 10, ks2 = 50, type = 0, refself = 2 })
local function run(boss, frames, each)
	for _ = 1, frames do now = now + 1 / 60; tick = tick + 1; if each then each() end; boss:Think() end
end

check.run("Task 6: a Guard against a SCRIPT attack reflects it: the script's reflect branch runs (three fighters)", function()
	fresh()
	spawn(a, "tr0")
	local boss = made[#made]
	check.eq(boss.removed, false, table.concat(logs, " | "))
	a.mode = Pack.mode_id("guard")
	run(boss, 110, function() a.gfr = 10 end)
	check.eq(a.hseq, 0, "a: blocked"); check.eq(a.health, 100)
	check.eq(b.hseq, 1, "b: hit"); check.eq(c.hseq, 1, "c: hit")
	check.eq(has("^BOSS atk %d row=7 .*blocked=window reflected") ~= nil, true, table.concat(logs, " | "))
	check.eq(count("^boss attack new %d+ atkp 8$"), 1, "attack_is_reflect + attack_reflecter: the branch ran once")
end)

check.run("Task 6: a row with RefactSelf 2 is blocked but not reflected (DATA: his thrown Keyblade 1863)", function()
	fresh()
	spawn(a, "tr2")
	local boss = made[#made]
	a.mode = Pack.mode_id("guard")
	run(boss, 110, function() a.gfr = 10 end)
	check.eq(a.hseq, 0, "a: blocked")
	check.eq(has("^BOSS atk %d row=7 .*blocked=window$") ~= nil, true, table.concat(logs, " | "))
	check.eq(count("^boss attack new %d+ atkp 8$"), 0, "no reflect branch")
end)

check.run("Task 6: a roll's invulnerable frames mark the attack: it does not land after the roll (EXE, three fighters)", function()
	fresh()
	spawn(a, "tr2")
	local boss = made[#made]
	a.iframes = 30
	run(boss, 102) -- the attack opens at frame 100: a is rolling
	check.eq(a.hseq, 0, "a: refused"); check.eq(a.health, 100)
	check.eq(has("^BOSS atk %d row=7 .*blocked=invuln$") ~= nil, true, table.concat(logs, " | "))
	a.iframes = 0
	run(boss, 60) -- the attack stays live and still touches a
	check.eq(a.hseq, 0, "a: no later frame of the same attack lands (Interval 0)")
	check.eq(b.hseq, 1); check.eq(c.hseq, 1)
	check.eq(count("^boss attack new %d+ atkp 8$"), 0, "no attack, no reflect")
	-- fix round 1: KH2 runs the hit callback for the refused hit too (EXE, no test on the refuse)
	check.eq(count("^boss attack new %d+ atkp 9$"), 3, "callback for b, c and a's refused hit")
	a.iframes = 0
end)

check.run("Task 6 fix 1: a Guard stop (a clash) runs no hit callback; the hits on the others do (three fighters)", function()
	fresh()
	spawn(a, "tr2")
	local boss = made[#made]
	a.mode = Pack.mode_id("guard")
	run(boss, 110, function() a.gfr = 10 end)
	check.eq(a.hseq, 0, "a: blocked")
	check.eq(count("^boss attack new %d+ atkp 9$"), 2, "b and c only: a clash never reaches EXE")
end)

-- boss fix wave A1 (user 2026-12-21 "Bonus HP up to that point"; core/bosshp.lua, D-BOSS-13): the Sora level's KH2 HP is
-- every fighter's max health for the fight (x kh2sora_hp_scale 1 x kh2sora_hp_max 100 / 100 here), put back on every
-- way out. Level 20's HP here: 60 (made up: 50 of the table + the 10 he won as Roxas). a has Sora's HP (sv_combat's ApplySoraHp: back = soraHp 20 x 1), the
-- others had their own 100.
local d = mkply(4, 0, -30, 90)
local function hpFresh()
	fresh()
	cv.kh2sora_sora_level = "20"
	soralevel.hpl[20] = 50
	d.pos = Vector(0, -30, 0)
	for _, p in ipairs(players) do p.maxh, p.health, p.kh2sora_hp, p.kh2sora_bosshp, p.sora = 100, 100, nil, nil, true end
	for _, p in ipairs(players) do -- the ring's push-out of a player who is out (sv_ring.lua) needs his box
		p.OBBMins = p.OBBMins or function() return Vector(-16, -16, 0) end
		p.OBBMaxs = p.OBBMaxs or function() return Vector(16, 16, 72) end
	end
	a.kh2sora_hp = true
end
local function applied(n)
	check.eq(has("^BOSS soralevel level=20 str=30 def=12 hp=60 max=60$") ~= nil, true, table.concat(logs, " | "))
	for i = 1, n do
		local p = players[i]
		check.eq(p.maxh, 60, "fighter " .. p.id .. " max"); check.eq(p.health, 60, "full stays full")
		check.eq(p.kh2sora_bosshp, true)
	end
end

check.run("A1: 4 fighters get level 20's HP; out dead / model / ring / left each put one back; all out = lost", function()
	hpFresh()
	spawn(a, "t0")
	local boss = made[#made]
	check.eq(has("^BOSS fight fighters=1,2,3,4 ") ~= nil, true, table.concat(logs, " | "))
	applied(4)
	a.health, a.alive = 0, false
	hooks["PlayerDeath/kh2sora_boss"](a) -- dead
	check.eq(a.maxh, 20, "Sora's HP: his normal max now (soraHp 20 x 1 x 100 / 100)"); check.eq(a.health, 0)
	check.eq(a.kh2sora_bosshp, nil)
	b.sora = false -- model
	boss:Think()
	check.eq(has("^BOSS out 2 model$") ~= nil, true)
	check.eq(b.maxh, 100); check.eq(b.health, 100, "60 of 60 -> 100 of 100")
	c.health = 30
	c.pos = Vector(5000, 0, 0) -- ring
	boss:Think()
	check.eq(has("^BOSS out 3 ring$") ~= nil, true, table.concat(logs, " | "))
	check.eq(c.maxh, 100); check.eq(c.health, 50, "his share")
	hooks["PlayerDisconnected/kh2sora_boss"](d) -- left
	check.eq(has("^BOSS out 4 left$") ~= nil, true)
	check.eq(d.maxh, 100)
	boss:Think()
	check.eq(has("^BOSS lost$") ~= nil, true)
	check.eq(has("^BOSS sorahp back 1 max=20$") ~= nil, true)
	check.eq(count("^BOSS sorahp back "), 4, "each once")
	check.eq(boss.removed, true)
end)

local function ends(name, fn)
	check.run("A1: " .. name .. ": every fighter still in gets his max back", function()
		hpFresh()
		spawn(a, "t0")
		local boss = made[#made]
		check.eq(boss.removed, false, table.concat(logs, " | "))
		applied(4)
		b.health = 30
		fn(boss)
		check.eq(boss.removed or has("^BOSS won") ~= nil, true, table.concat(logs, " | "))
		check.eq(a.maxh, 20); check.eq(b.maxh, 100); check.eq(c.maxh, 100); check.eq(d.maxh, 100)
		check.eq(b.health, 50)
		check.eq(count("^BOSS sorahp back "), 4, table.concat(logs, " | "))
		for _, p in ipairs(players) do check.eq(p.kh2sora_bosshp, nil) end
	end)
end
ends("won", function(boss)
	for _ = 1, 50 do
		if has("^BOSS won") then break end
		KH2Sora.BossTakeHit(boss, c, { power = 50000 }, nil, 0)
		now = now + 1 / 60; tick = tick + 1; boss:Think()
	end
	check.eq(has("^BOSS won by=3") ~= nil, true)
	for _ = 1, 700 do if boss.removed then break end now = now + 1 / 60; tick = tick + 1; boss:Think() end -- (his end scene)
end)
ends("error", function(boss)
	local real = a.GetPos
	a.GetPos = function() error("engine call broke") end
	boss:Think()
	a.GetPos = real
	check.eq(has("^BOSS ERROR .*engine call broke") ~= nil, true)
end)
ends("switch off", function()
	cv.kh2sora_feature_bosses = "0"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "1", "0")
	cv.kh2sora_feature_bosses = "1"
	check.eq(has("^BOSS removed %(switch off%)$") ~= nil, true)
end)
ends("ended by the debug command", function() cmds.kh2sora_dbg_boss_end(a) end)
ends("entity removed", function(boss) boss:Remove() end)

-- the live look (2026-12-22): the HP ring jumped from the fight's to Sora's own at the last blow, in both endings
local function winNow(boss)
	for _ = 1, 50 do
		if has("^BOSS won") then break end
		KH2Sora.BossTakeHit(boss, c, { power = 50000 }, nil, 0)
		now = now + 1 / 60; tick = tick + 1; boss:Think()
	end
	check.eq(has("^BOSS won by=3") ~= nil, true); check.eq(has("^BOSS ERROR"), nil)
end
check.run("A1: his end scene: the fighters still in keep the fight's max till it is over for them, one who was out has his own back", function()
	hpFresh()
	spawn(a, "t0")
	local boss = made[#made]
	hooks["PlayerDisconnected/kh2sora_boss"](d)
	winNow(boss)
	check.eq(d.maxh, 100)
	for _, p in ipairs({ a, b, c }) do check.eq(p.maxh, 60, "fighter " .. p.id); check.eq(p.kh2sora_bosshp, true) end
	for _ = 1, 300 do now = now + 1 / 60; tick = tick + 1; boss:Think() end
	check.eq(a.maxh, 60, "still, at 300 GFR"); b.health = 30
	hooks["PlayerSpawn/kh2sora_boss_finish"](b); check.eq(b.maxh, 100, "a new life"); check.eq(b.health, 50)
	c.health, c.alive = 0, false; hooks["PlayerDeath/kh2sora_boss_finish"](c); check.eq(c.maxh, 100); check.eq(c.health, 0)
	for _ = 1, 400 do if boss.removed then break end now = now + 1 / 60; tick = tick + 1; boss:Think() end
	check.eq(boss.removed, true); check.eq(a.maxh, 20, "with the white"); check.eq(a.kh2sora_bosshp, nil)
	check.eq(count("^BOSS sorahp back "), 4, "each once")
end)
check.run("A1: every way out of his end scene gives it back: cleanup, switch, a new fight (which takes it anew)", function()
	for _, how in ipairs({ "cleanup", "off", "new" }) do
		hpFresh()
		spawn(a, "t0")
		local boss = made[#made]
		winNow(boss)
		check.eq(a.maxh, 60, how)
		if how == "cleanup" then boss:Remove()
		elseif how == "off" then cv.kh2sora_feature_bosses = "0"; cbs.kh2sora_feature_bosses("kh2sora_feature_bosses", "1", "0"); cv.kh2sora_feature_bosses = "1"
		else
			spawn(a, "t0"); check.eq(a.maxh, 60); check.eq(count("^BOSS sorahp back "), 4)
			for _ = 1, 700 do if boss.removed then break end now = now + 1 / 60; boss:Think() end
			check.eq(a.maxh, 60, "the old scene's end leaves the new fight alone")
			cmds.kh2sora_dbg_boss_end(a)
		end
		check.eq(a.maxh, 20, how); check.eq(b.maxh, 100, how)
	end
end)
check.run("A1: beaten (sv_soradown.lua BossDown): the fight's max till GMod's death, also when the fight ends meanwhile; the others at its end", function()
	for _, how in ipairs({ "PlayerDeath", "PlayerSilentDeath", "PlayerSpawn", "PlayerDisconnected" }) do
		hpFresh()
		spawn(a, "t0")
		KH2Sora.BossDown(a)
		check.eq(has("^BOSS out 1 dead$") ~= nil, true); check.eq(a.maxh, 60); check.eq(a.kh2sora_bosshp, true)
		cmds.kh2sora_dbg_boss_end(a)
		check.eq(b.maxh, 100); check.eq(a.maxh, 60, "he lies there still")
		hooks[how .. "/kh2sora_boss_finish"](a)
		check.eq(a.maxh, 20, how); check.eq(a.kh2sora_bosshp, nil); check.eq(count("^BOSS sorahp back "), 4)
	end
end)

check.run("A1: a host who changes kh2sora_hp_scale during the fight: the put-back uses the new Sora max", function()
	hpFresh()
	spawn(a, "t0")
	applied(4)
	cv.kh2sora_hp_scale = "5"
	cmds.kh2sora_dbg_boss_end(a)
	cv.kh2sora_hp_scale = "1"
	check.eq(a.maxh, 100, "20 x 5"); check.eq(a.health, 100)
	check.eq(b.maxh, 100, "never had Sora's HP: his own 100")
end)

check.run("A1: no Sora level table (an older build): nobody's max health changes", function()
	hpFresh()
	local keep = soralevel.lv
	soralevel.lv = nil -- SoraLevel.stats -> nil
	spawn(a, "t0")
	soralevel.lv = keep
	check.eq(has("^BOSS soralevel") == nil, true)
	for _, p in ipairs(players) do check.eq(p.maxh, 100); check.eq(p.kh2sora_bosshp, nil) end
	cmds.kh2sora_dbg_boss_end(a)
	cv.kh2sora_sora_level = "50"
end)

-- plan 4 Task 9 (D-BOSS-13): a Data fight has its own Sora level (kh2sora_sora_level_data, default 99), Story keeps
-- kh2sora_sora_level. The fake table: level 99 = Str 90 / Def 50 / HP 150, level 20 = Str 30 / Def 12 / HP 60.
local function dataSpawn(p, name, mode) now = now + 2; return rawSpawn(p, nil, { name, mode }) end
check.run("Task 9: a Data fight uses kh2sora_sora_level_data (99) for Str / Def / HP; Story is unchanged (level 50)", function()
	local keep99, keepHp = soralevel.lv[99], soralevel.hpl[99]
	soralevel.lv[99], soralevel.hpl[99] = { str = 90, mag = 80, def = 50 }, 140
	for _, p in ipairs(players) do p.maxh, p.health, p.kh2sora_hp, p.kh2sora_bosshp = 100, 100, nil, nil end
	fresh()
	cv.kh2sora_sora_level, cv.kh2sora_sora_level_data = "50", "99"
	dataSpawn(a, "t0", "data")
	check.eq(has("^BOSS soralevel level=99 str=90 def=50 hp=150 max=150$") ~= nil, true, table.concat(logs, " | "))
	check.eq(a.maxh, 150); check.eq(b.maxh, 150); check.eq(c.maxh, 150)
	local boss = made[#made]
	-- the boss's hit on a fighter uses the level 99 Defense: fewer HP lost than at level 50 (Def 12)
	swing(boss)
	local lostData = 100 - 100 * (a.health / a.maxh) -- share of max health lost
	cmds.kh2sora_dbg_boss_end(a)
	fresh()
	for _, p in ipairs(players) do p.maxh, p.health = 100, 100 end
	dataSpawn(a, "t0", "story")
	check.eq(has("^BOSS soralevel level=50 str=30 def=12 hp=100 max=100$") ~= nil, true, table.concat(logs, " | "))
	check.eq(a.maxh, 100)
	local boss2 = made[#made]
	swing(boss2)
	local lostStory = 100 - 100 * (a.health / a.maxh)
	check.eq(lostData < lostStory, true, "Data: Def 50 hurts less than Def 12 (" .. lostData .. " vs " .. lostStory .. ")")
	cmds.kh2sora_dbg_boss_end(a)
	soralevel.lv[99], soralevel.hpl[99] = keep99, keepHp
	cv.kh2sora_sora_level_data = "99"
end)

-- D-BOSS-38 (user 2026-12-22: "Ribbons, like the video"; Story "Armor there too"): Sora counts as wearing real KH2 armour in a boss
-- fight. The numbers are Roxas' (level rows 99 and 49) and a Sora's of that fight (Defense 53, HP 120; Defense 28, HP 100)
local FIGHT = {
	data = { lv = { 181, 86, 51, 30, 10 }, str = 86, max = 30, min = 10, def = 53, worn = 69, general = 47, hp = 120, level = 99,
		line = "^BOSS armour def=69 general=47%% %(1 Grand Ribbon, 3 Ribbon%)$" },
	story = { lv = { 99, 45, 26, 16, 5 }, str = 45, max = 16, min = 5, def = 28, worn = 38, general = 100, hp = 100, level = 50,
		line = "^BOSS armour def=38 general=100%% %(1 Power Band, 1 Protect Belt, 1 Gaia Belt%)$" },
}
local HITS = { -- power; Data HP before, after; Story HP before, after (his attacks: our notes)
	{ 150, 45, 12, 24, 11, "the spin's first hit" }, { 25, 8, 2, 4, 2, "its middle hits, the long combo's later ones" }, { 50, 15, 4, 8, 4, "its last" },
	{ 100, 30, 8, 16, 7, "a swing, an orb, a pillar" }, { 200, 60, 16, 32, 14, "the charge" }, { 250, 75, 20, 40, 18, "the clash, the recapture" },
}
check.run("the host's Power Boosts make the fight's Sora stronger, Data and Story, at once", function()
	for _, mode in ipairs({ "data", "story" }) do
		fresh(); cv.kh2sora_power_boosts = "0"
		dataSpawn(a, "t0", mode)
		local boss = made[#made]
		local function dmg()
			logs = {}; KH2Sora.BossTakeHit(boss, a, { power = 1000 }, 3, 0)
			return tonumber((has("^BOSS hit by=1 ") or ""):match("dmg=(%d+)"))
		end
		cv.kh2sora_debug_boss = "1"
		check.eq(dmg(), 70, "30 + 3 - 26"); cv.kh2sora_power_boosts = "7"; check.eq(dmg(), 140)
		cmds.kh2sora_dbg_boss_end(a)
	end
	cv.kh2sora_power_boosts = "0"
end)

check.run("a Data fight at a low level: one plain line, for him who may change it and for him who may not; none in Story, at 99, or when he stands nearly as many blows", function()
	local keep, keepHp, keepAttack = soralevel.lv, soralevel.hpl, KH2Sora.HeldRow
	soralevel.lv, soralevel.hpl = {}, {}
	for l = 1, 99 do soralevel.lv[l] = { str = 90, mag = 80, def = l < 60 and 2 or 53 }; soralevel.hpl[l] = l < 60 and 10 or 110 end -- strong hits: only his health is low
	for _, c in ipairs({ { 1, "data", a, 1, "You can raise the level in the settings." }, { 1, "data", b, 1, "The host can raise the level." }, { 99, "data", a, 0 }, { 60, "data", a, 0 }, { 1, "story", a, 0 } }) do
		cv.kh2sora_sora_level_data = tostring(c[1])
		fresh(); chat = {}
		dataSpawn(c[3], "t0", c[2]); check.eq(#chat, c[4], c[1] .. " " .. c[2] .. ": " .. table.concat(chat, " | "))
		if c[5] then check.eq(chat[1], c[3].id .. ": Sora is only level 1 in Data fights, with little health and Defense: Data t0 beats him with a few hits. " .. c[5]) end
		cmds.kh2sora_dbg_boss_end(a)
	end
	cv.kh2sora_sora_level_data = "99"; soralevel.lv, soralevel.hpl = keep, keepHp
end)

-- a boss who strikes himself for the nearest fighter with the attack rows 1839 (a reaction command's: boost 4) and 5, once each
check.run("Reaction Boost: half as much again on a reaction command's row, from Sora's level 33 on; not on another row", function()
	local A = require("lib.bdxasm")
	local function strike(row)
		return { "push.d.wp", 8 }, { "push", row }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 28 },
			{ "push.d.wp", 28 }, { "push.wp", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 2, 17 }
	end
	local code = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "syscall", 1, 3 }, { "pop.wp", 8 } }
	for _, r in ipairs({ 1839, 5 }) do for _, i in ipairs({ strike(r) }) do code[#code + 1] = i end end
	for _, i in ipairs({ "wait", { "halt" }, { "b", "wait" } }) do code[#code + 1] = i end
	local def = BossTest.def()
	def.name, def.label, def.bdx = "rb", "rb", A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.tables.atkp = { [1839] = { power = 100, react = 0, revenge = 0, boost = 4 }, [5] = { power = 100, react = 0, revenge = 0, boost = 0 } }
	for l = 1, 99 do def.tables.lv[l] = { 100, 45, 26, 16, 5 } end
	KH2Sora.BossRegister("rb", def)
	for lv, want in pairs({ [99] = 11, [33] = 11, [32] = 7 }) do -- 30 + 3 - 26 = 7, + ceil(3.5)
		fresh(); cv.kh2sora_sora_level_data = tostring(lv)
		dataSpawn(a, "rb", "data")
		local boss = made[#made]
		for _ = 1, 5 do now = now + 1 / 60; tick = tick + 1; boss:Think() end
		local got = {}
		for _, l in ipairs(logs) do got[#got + 1] = tonumber(l:match("^BOSS hit by=%d dmg=(%d+) %(mod rc%)")) end
		check.eq(table.concat(got, " "), want .. " 7", "level " .. lv .. ": " .. table.concat(logs, " | "))
		cmds.kh2sora_dbg_boss_end(a)
	end
	cv.kh2sora_sora_level_data = "99"
end)

check.run("D-BOSS-38: worn armour: Defense added, the general resistance item by item in slot order, each step rounded up (EXE)", function()
	for mode, F in pairs(FIGHT) do
		local def, general = BossHits.worn(mode, F.def)
		check.eq(def, F.worn, mode); check.eq(general, F.general, mode)
		for _, r in ipairs(HITS) do
			local was, is = r[mode == "data" and 2 or 4], r[mode == "data" and 3 or 5]
			check.eq(BossHits.damage(r[1], F, F.def), was, mode .. ", " .. r[6] .. ": before")
			check.eq(BossHits.damage(r[1], F, def, general), is, mode .. ", " .. r[6] .. ": after")
		end
	end
	local d, g = BossHits.worn(nil, 28)
	check.eq(d, 28); check.eq(g, 100)
	-- the order matters: the Grand Ribbon in the last slot is 48 % = 9 a blow, not the video's 8
	local set = BossHits.ARMOUR.data
	BossHits.ARMOUR.data = { set[2], set[1] }
	d, g = BossHits.worn("data", 53)
	BossHits.ARMOUR.data = set
	check.eq(g, 48); check.eq(BossHits.damage(100, FIGHT.data, d, g), 9)
	-- his MinStrength holds the Defense, not the resistance
	check.eq(BossHits.damage(100, FIGHT.data, 99), 10); check.eq(BossHits.damage(100, FIGHT.data, 99, 47), 5)
	check.eq(BossHits.damage(1, FIGHT.data, 69, 47), 1, "rounded up: never nothing")
end)

check.run("D-BOSS-38: the whole path in both fights; an NPC's, a player's and a duel opponent's hits are as before", function()
	local keep = {}
	for _, l in ipairs({ 49, 50, 99 }) do keep[l] = { soralevel.lv[l], soralevel.hpl[l] } end
	soralevel.lv[99], soralevel.hpl[99] = { str = 52, mag = 54, def = 53 }, 110 -- a build's own numbers: 110 at 50 and 99, 90 at 49
	soralevel.hpl[49] = 90
	soralevel.lv[50], soralevel.hpl[50] = { str = 28, mag = 30, def = 28 }, 110
	cv.kh2sora_sora_level, cv.kh2sora_sora_level_data = "50", "99"
	local function other(dealer) -- 20 HP
		local d = _G.DamageInfo()
		d:SetAttacker(dealer); d:SetInflictor(dealer); d:SetDamageType(128); d:SetDamage(20)
		b.health = 100
		b:TakeDamageInfo(d)
		return 100 - b.health
	end
	local npc = { IsPlayer = function() return false end, IsNPC = function() return true end, IsNextBot = function() return false end, IsWorld = function() return false end,
		IsWeapon = function() return false end, GetPos = function() return Vector(60, 0, 0) end, GetClass = function() return "npc_x" end, GetOwner = function() end }
	local duel0 = KH2Sora.DuelCanHit
	local function duel(on) KH2Sora.DuelCanHit = function(x, y) return on and (x == a and y == b or x == b and y == a) end end
	fresh(); duel(false)
	local npc0, ply0 = other(npc), other(a)
	duel(true)
	local duel_0 = other(a)
	check.eq(duel_0 > 0, true)
	for _, r in ipairs(HITS) do
		local def = BossTest.def()
		def.name, def.label = "armour" .. r[1], "armour"
		def.tables.atkp = { [BossTest.ATKP] = { power = r[1], react = 4, ks1 = 10, ks2 = 50, type = 0, revenge = 0 } }
		for mode, F in pairs(FIGHT) do
			for l = 1, 99 do def.tables.lv[l] = F.lv end
			KH2Sora.BossRegister(def.name, def)
			fresh()
			for _, p in ipairs(players) do p.maxh, p.health, p.kh2sora_hp, p.kh2sora_bosshp = 100, 100, nil, nil end
			dataSpawn(a, def.name, mode)
			check.eq(has(F.line) ~= nil, true, table.concat(logs, " | "))
			local full = a.health
			check.eq(full, F.hp)
			swing(made[#made])
			check.eq(full - a.health, r[mode == "data" and 3 or 5], mode .. ", " .. r[6])
			duel(false)
			check.eq(other(npc), npc0, "an NPC's hit"); check.eq(other(a), ply0, "a player's hit")
			duel(true)
			check.eq(other(a), duel_0, "my duel opponent's hit")
			cmds.kh2sora_dbg_boss_end(a)
		end
	end
	KH2Sora.DuelCanHit = duel0
	for l, k in pairs(keep) do soralevel.lv[l], soralevel.hpl[l] = k[1], k[2] end
	-- and the damage of a Keyblade's swing (NPCs, duels, PvP: core/strike.lua, core/damage.lua) knows nothing of it
	for _, f in ipairs({ "sv_combat.lua", "sv_hurt.lua", "sv_magic.lua", "sv_limit.lua", "sv_duel.lua", "core/strike.lua", "core/damage.lua" }) do
		local h = io.open("addon/kh2sora/lua/kh2sora/" .. f, "rb")
		if h then check.eq(h:read("*a"):find("BossHits", 1, true), nil, f); h:close() end
	end
end)

check.run("Task 9: a weak Sora at a Data spawn gets the chat line once; a strong one and a Story spawn get none", function()
	fresh()
	cv.kh2sora_sora_level, cv.kh2sora_sora_level_data = "50", "20" -- Str 30 + 3 - Def 26 (the test boss) = 7 < 10
	soralevel.lv[99] = { str = 90, mag = 80, def = 50 }
	chat = {}
	dataSpawn(a, "t0", "data")
	local n = 0
	for _, l in ipairs(chat) do if l:find("needs a stronger Sora", 1, true) then n = n + 1 end end
	check.eq(n, 1, table.concat(chat, " | "))
	check.eq(chat[#chat], "1: Data t0 needs a stronger Sora: raise Sora's level for Data fights in the settings.")
	cmds.kh2sora_dbg_boss_end(a)
	fresh(); chat = {}
	dataSpawn(b, "t0", "data") -- not the host: he cannot change it himself
	check.eq(chat[#chat], "2: Data t0 needs a stronger Sora. Ask the host to raise Sora's level for Data fights."); check.eq(#chat, 1)
	cmds.kh2sora_dbg_boss_end(a)
	b.admin = true; fresh(); chat = {}
	dataSpawn(b, "t0", "data"); check.eq(chat[#chat], "2: Data t0 needs a stronger Sora: raise Sora's level for Data fights in the settings.", "an admin may")
	cmds.kh2sora_dbg_boss_end(a); b.admin = false
	fresh(); chat = {}
	dataSpawn(a, "t0", "story") -- Story: the line is for Data fights
	check.eq(#chat, 0, table.concat(chat, " | "))
	cmds.kh2sora_dbg_boss_end(a)
	cv.kh2sora_sora_level, cv.kh2sora_sora_level_data = "50", "99"
	soralevel.lv[99] = { str = 90, mag = 80, def = 50 }
	fresh(); chat = {}
	dataSpawn(a, "t0", "data") -- level 99: Str 90 + 3 - 26 = 67: no line
	check.eq(#chat, 0, table.concat(chat, " | "))
	cmds.kh2sora_dbg_boss_end(a)
	-- level 99, the maximum: never the level; each fighter whose Keyblade is weak is told about his own, with the numbers
	soralevel.lv[99] = { str = 27, mag = 20, def = 12 } -- 27 + 3 - 26 = 4, with +7: 8
	local rows = { [a] = { set = "00", name = "Kingdom Key", str = 3 }, [b] = { set = "g0", name = "Fenrir", str = 7 }, [c] = { set = "00", name = "Kingdom Key", str = 3 } }
	local kb, lock = true, cv.kh2sora_keyblade_lock
	KH2Sora.KbOn, KH2Sora.HeldRow = function() return kb end, function(p) return rows[p] end
	KH2Sora.KbPickList = function() return { rows[a], rows[b] } end
	fresh(); chat = {}
	dataSpawn(a, "t0", "data")
	check.eq(#chat, 2, table.concat(chat, " | "))
	check.eq(chat[1]:match("^%d: (.*)"), "Data t0 has a high Defense: your Kingdom Key (Strength +3) does little to him. Fenrir (+7) does about twice as much.")
	for _, l in ipairs(chat) do check.eq(l:find("level", 1, true), nil, l) end
	cmds.kh2sora_dbg_boss_end(a)
	for _, how in ipairs({ "lock", "off" }) do
		if how == "lock" then cv.kh2sora_keyblade_lock = "1" else cv.kh2sora_keyblade_lock, kb = lock, false end
		fresh(); chat = {}
		dataSpawn(a, "t0", "data"); check.eq(#chat, 0, how .. ": nothing he could do: " .. table.concat(chat, " | "))
		cmds.kh2sora_dbg_boss_end(a)
	end
	KH2Sora.KbOn, KH2Sora.HeldRow, KH2Sora.KbPickList, cv.kh2sora_keyblade_lock = nil, nil, nil, lock
	soralevel.lv[99] = { str = 30, mag = 20, def = 12 }
end)

-- Anim fix 2026-12-21: his dive (slot 204, looping 26..34, attack range 23..-1) now lasts as long as KH2's
check.run("a window that is open on both sides of the loop's wrap stays one attack: hit once, or again by its Interval only", function()
	local motions = { [201] = { len = 34, loop_top = 26, hits = { { start = 23, stop = -1, atkp = 5, group = 4, n = -1,
		shapes = { ball(0, 50, 0, 200) } } } } }
	local at = { [1] = { 0, 0, 100 }, [2] = { 0, 0, -100 }, [3] = { 0, 0, 900 } }
	local run, BossRun = wrun(motions, { [5] = { power = 10, react = 4, type = 0, interval = 0 } }, { 1, 2, 3 }, at)
	local by = { 0, 0, 0 }
	for _, h in ipairs(play(run, BossRun, 90)) do by[h.id] = by[h.id] + 1 end
	check.eq(by[1], 1); check.eq(by[2], 1); check.eq(by[3], 0) -- (EXE: on in the last frame too = the same attack)
	run = wrun(motions, { [5] = { power = 10, react = 4, type = 0, interval = 20 } }, { 1, 2, 3 }, at)
	local f1 = {}
	for i = 1, 90 do
		for _, h in ipairs(play(run, BossRun, 1)) do if h.id == 1 then f1[#f1 + 1] = i end end
	end
	check.eq(#f1, 4, "every 20 GFR in about 68: " .. table.concat(f1, ","))
	check.eq(f1[2] - f1[1], 20)
end)

check.run("a fighter held in a capture motion with range 27 on cannot be hit (obj+0x18C bit 22, EXE); the others can", function()
	local motions = { [201] = { len = 60, loop_top = 60, hits = { { start = 5, stop = 50, atkp = 5, group = 4, n = -1,
		shapes = { ball(0, 50, 0, 300) } } } } }
	local at = { [1] = { 0, 0, 100 }, [2] = { 0, 0, -100 }, [3] = { 100, 0, 0 } }
	local run, BossRun = wrun(motions, { [5] = { power = 10, react = 4, type = 0, interval = 10 } }, { 1, 2, 3 }, at)
	local BossObj, BossFight = require("kh2sora.core.bossobj"), require("kh2sora.core.bossfight")
	local p = run.world.obj(BossFight.handle(run.fight, 2))
	p.motions = { [253] = { len = 60, loop_top = 60, rg = { { 27, 0, 20, {} } } } }
	BossObj.capture(p, 253, 0, 1)
	local first = {}
	for i = 1, 40 do for _, h in ipairs(play(run, BossRun, 1)) do first[h.id] = first[h.id] or i end end
	check.eq(first[1] ~= nil and first[1] < 10, true); check.eq(first[3] ~= nil and first[3] < 10, true)
	check.eq(first[2] ~= nil and first[2] >= 20, true, "only after the range: " .. tostring(first[2]))
end)

check.run("a hit on one a boss holds (sv_hurt.lua): the hold ends before the blow is queued; range 27: no damage, no reaction; a push stays (D-BOSS-21)", function()
	fresh()
	local real, asked, state = KH2Sora.BossHitHeld, {}, nil
	KH2Sora.BossHitHeld = function(p, stays)
		asked[#asked + 1] = (stays and "stays" or "goes") .. p.hseq
		if state == "refused" then return state end
		return stays and "held" or "free"
	end
	local att = made[#made]
	local function blow(react)
		local d = DamageInfo()
		d:SetAttacker(att); d:SetInflictor(att); d:SetDamageType(4); d:SetDamage(8)
		KH2Sora.BossAtk = { ent = att, react = react, ks1 = 50, ks2 = 10, dtype = 0 }
		a:TakeDamageInfo(d)
		local ba = KH2Sora.BossAtk
		KH2Sora.BossAtk = nil
		return ba
	end
	blow(4)
	check.eq(table.concat(asked, ","), "stays0,goes0", "let go, then queued"); check.eq(a.hseq, 1); check.eq(a.react, 4); check.eq(a.health, 92)
	asked = {}; blow(1)
	check.eq(table.concat(asked, ","), "stays1", "a push has no motion"); check.eq(a.health, 84)
	state, asked = "refused", {}
	local ba = blow(4)
	check.eq(a.hseq, 2); check.eq(a.health, 84); check.eq(ba.refused, true, "a hit for his attack, as invulnerable frames")
	state = nil
	-- one who carries the boss's weapon keeps it (KH2Sora.BossHeldHit, org4 S2): the harm alone, nothing queued, the hold not touched
	local held = KH2Sora.BossHeldHit
	local got; KH2Sora.BossHeldHit = function(p, hit, dx, dy) got = { p, hit.react, math.sqrt(dx * dx + dy * dy) }; return true end
	asked = {}; blow(4)
	check.eq(got[1], a); check.eq(got[2], 4); check.near(got[3], 1, 1e-3); check.eq(table.concat(asked, ","), "stays2"); check.eq(a.hseq, 2); check.eq(a.health, 76)
	KH2Sora.BossHeldHit = function() return false end
	asked = {}; blow(4); check.eq(table.concat(asked, ","), "stays2,goes2"); check.eq(a.hseq, 3)
	KH2Sora.BossHeldHit = held
	-- D-BOSS-494: one who runs into him brings both places of the frame: away from there, wherever he is drawn
	local way; local queue = KH2Sora.QueueHit
	KH2Sora.QueueHit = function(p, hit, dx, dy) way = { dx, dy } return queue(p, hit, dx, dy) end
	local d = DamageInfo(); d:SetAttacker(att); d:SetInflictor(att); d:SetDamageType(4); d:SetDamage(0.5)
	KH2Sora.BossAtk = { ent = att, react = 3, ks1 = 50, ks2 = 10, dtype = 0, from = Vector(1000, 0, 0), to = Vector(1000, 30, 0) }
	a:TakeDamageInfo(d); KH2Sora.BossAtk, KH2Sora.QueueHit = nil, queue
	check.near(way[1], 0, 1e-6); check.eq(way[2] > 0, true)
	KH2Sora.BossHitHeld = real
end)

check.run("kh2sora_dbg_boss_round: round the ring's real middle, thrown ones come back to their spot, who is out counts no more, off", function()
	_G.hook.Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end
	local HOOK = "Tick/kh2sora_dbg_boss_round"
	for _, p in ipairs(players) do
		p.SetLocalVelocity, p.IsBot = function() end, function() return false end
		p.SetEyeAngles, p.EyeAngles = function(s, v) s.eye = v end, function(s) return s.eye end
		p.OBBMins, p.OBBMaxs = function() return Vector(-16, -16, 0) end, function() return Vector(16, 16, 72) end
	end
	local air = {}
	KH2Sora.InAir = function(p) return air[p] == true end
	local function secs(n) for _ = 1, 60 * n + 1 do now = now + 1 / 60; if hooks[HOOK] then hooks[HOOK]() end end end
	fresh(); logs = {}
	cmds.kh2sora_dbg_boss_round(a, nil, { "300" }); check.eq(has("BOSS no fight") ~= nil, true); check.eq(hooks[HOOK], nil)
	spawn(a, "t0"); logs = {}
	for _, bad in ipairs({ { "x" }, { "300", "0" }, { "99999" } }) do cmds.kh2sora_dbg_boss_round(a, nil, bad) end
	check.eq(count("BOSS ERROR"), 3); check.eq(hooks[HOOK], nil)
	cmds.kh2sora_dbg_boss_round(a, nil, { "300", "9000" })
	local n = #players
	local x, y = has("dbg round cm=300 mid="):match("mid=(%-?%d+),(%-?%d+) n=" .. n)
	x, y = tonumber(x), tonumber(y)
	for _, p in ipairs(players) do
		check.near(math.sqrt((p.pos.x - x) ^ 2 + (p.pos.y - y) ^ 2), 300 / 2.54, 1); check.eq(p.health, 9000)
		check.near(math.sin(math.rad(p.eye.y)) * 300 / 2.54, y - p.pos.y, 1, "he looks at the middle")
	end
	check.near(a.pos.x, x, 1); check.eq(a.pos.y > y, true, "the first on the +y side")
	secs(1); check.eq(has(("in=%d there=%d floor=%d back=0"):format(n, n, n)) ~= nil, true, table.concat(logs, " | "))
	local bx, by = b.pos.x, b.pos.y
	b.pos, b.health, air[b], logs = Vector(bx + 60, by, 50), 5, true, {}
	secs(1)
	check.near(b.pos.x, bx, 0.01); check.near(b.pos.y, by, 0.01); check.eq(b.pos.z, 50, "his height stays his"); check.eq(b.health, 9000)
	check.eq(has(("in=%d there=%d floor=%d back=1"):format(n, n - 1, n - 1)) ~= nil, true, table.concat(logs, " | "))
	c.alive = false; hooks["PlayerDeath/kh2sora_boss"](c); c.pos, logs = Vector(1, 2, 0), {}
	secs(1); check.eq(has(("in=%d there=%d"):format(n - 1, n - 1)) ~= nil, true, table.concat(logs, " | ")); check.eq(c.pos.x, 1, "out: left alone")
	cmds.kh2sora_dbg_boss_round(a, nil, { "off" }); check.eq(hooks[HOOK], nil)
	cmds.kh2sora_dbg_boss_round(a, nil, { "300" }); check.eq(hooks[HOOK] ~= nil, true)
	cmds.kh2sora_dbg_boss_end(a); hooks[HOOK](); check.eq(hooks[HOOK], nil, "over with the fight")
	KH2Sora.InAir = nil; for _, p in ipairs(players) do p.maxh = nil end; fresh()
end)
