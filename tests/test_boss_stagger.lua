-- A guarded swing of his (user's study 2026-12-21: guarding the last charge of atk_tate staggers him). When his motion
-- window attack meets a Guard / Reflect / deflect window, the Reflect barrier or the Aerial Recovery bubble, KH2 asks his
-- object class (EXE -> vtable +0xD0 = EXE), which reads only HIS row: RefactSelf 2 = nothing; else, once
-- an attack: ReflectedMotion (with the ReflectHitBack push, -1 = 50) ends the act, and ReflectAction starts an act by
-- name. Made-up script, motions and rows here (lib/bdxasm.lua): no KH2 data. Opt-in, a real build's table:
-- KH2SORA_GEN = gen/boss_roxas.lua (never git).
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BossObj = require("kh2sora.core.bossobj")
local BossFight = require("kh2sora.core.bossfight")
local BossGen = require("kh2sora.core.bossgen")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
local BossRun = require("kh2sora.core.bossrun")
local BossTest = require("kh2sora.core.bosstest")
local Ring = require("kh2sora.core.ring")
local A = require("lib.bdxasm")

local BALL = { { kind = 3, r = 400, h = 400, at = { 0, 0, 0 } } }
local FT8 = { { 0x1C, 8, {} } }
local function motions()
	return {
		[0] = { len = 60, loop_top = 0 }, [4] = { len = 60, loop_top = 0 },
		[10] = { len = 58, loop_top = 58, ft = FT8 }, [12] = { len = 58, loop_top = 58, ft = FT8 },
		-- his stagger: open to GFR 135, then armour (range 36 bit 1)
		[140] = { len = 188, loop_top = 188, rg = { { 36, 135, -1, { 1 } } } },
		-- the swing: armoured to 240, a first beat (row 1822), then the charge (rows 1820 / 1821 at once)
		[201] = { len = 266, loop_top = 266, rg = { { 36, 0, 240, { 1 } } }, hits = {
			{ start = 32, stop = 39, atkp = 1822, group = 4, n = -1, shapes = BALL },
			{ start = 206, stop = 217, atkp = 1820, group = 20, n = 8, shapes = BALL },
			{ start = 206, stop = 217, atkp = 1821, group = 21, n = 8, shapes = BALL } } },
		[202] = { len = 40, loop_top = 40 },
	}
end
local function atkp()
	local ch = { power = 200, react = 4, ks1 = 10, ks2 = 200, type = 0, refself = 0, refother = 0, refmotion = 140 }
	return { [1822] = { power = 100, react = 3, ks1 = 75, ks2 = 0, type = 0, refself = 2, refother = 1, refmotion = 0 }, [1820] = ch, [1821] = ch,
		[7] = { power = 100, react = 3, type = 0, refself = 0, refmotion = 140 } }
end

local function wait(n, l)
	return { "push", n }, { "pop.wp", 12 }, l, { "halt" }, { "push.d.wp", 12 }, { "push", 1 }, { "sub" }, { "dup" },
		{ "pop.wp", 12 }, { "bnez", l }
end
local function code(...)
	local out = {}
	for _, x in ipairs({ ... }) do
		if type(x) == "table" and type(x[1]) == "table" then for _, y in ipairs(x) do out[#out + 1] = y end else out[#out + 1] = x end
	end
	return out
end
local function mstart(slot) return { { "push.d.wp", 4 }, { "push", slot }, { "push.s", 0 }, { "syscall", 1, 11 } } end
local function count(off) return { { "push.d.wp", off }, { "push", 1 }, { "add" }, { "pop.wp", off } } end
local NAMES = { "atk", "mode_revenge", "queued" }
local AT = { { 0, 0, 200 }, { 173, 0, -100 }, { -173, 0, -100 }, { 0, 0, -200 } } -- 4 fighters 200 cm around him (KH2 cm)
local SWING = 201

-- W+8 = the act atk ran, W+16 mode_revenge, W+20 queued, W+24 atk's on_end
local function setup(opt)
	opt = opt or {}
	local bytes, labels = A.asm(code(
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"atk", { "pop.sp", 0 }, count(8), mstart(SWING), { wait(266, "a_w") }, { "ret" },
		"atk_end", { "pop.sp", 0 }, count(24), { "ret" },
		"mode_revenge", { "pop.sp", 0 }, count(16), mstart(202), { wait(40, "r_w") }, { "ret" },
		"queued", { "pop.sp", 0 }, count(20), { "ret" }
	), { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	local def = BossTest.def()
	def.motions, def.motions_exact, def.btl_bits = motions(), true, 2
	def.patn = { [1] = {} }; for _, k in ipairs({ 3, 4, 6, 7 }) do def.patn[1][k + 1] = 0 end
	def.patn_order = { 1 }
	def.tables.atkp = atkp()
	def.reflect = opt.reflect or BossGen.REFLECT.roxas
	if opt.edit then opt.edit(def) end
	local logs = {}
	local run = BossRun.new({ bytes = bytes, def = def, mode = "story", level = 49, fighters = { 1, 2, 3, 4 }, rng = 7,
		pos = function(id) local p = AT[id]; return p[1], p[2], p[3] end, log = function(l) logs[#logs + 1] = l end,
		registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 2000 }) })
	local o = run.boss
	o.vm, o.script_obj, o.act_table, o.acts = run.vm, o.handle, 1, {}
	for _, n in ipairs(NAMES) do
		o.acts[n] = { name = n, entry = labels[n], on_end = n == "atk" and labels.atk_end or 0, on_start = 0, prio = 100,
			flags = n == "atk" and opt.locked and 3 or 1, args = { 0, 0, 0, 0, 0, 0 } }
	end
	BossObj.act_start(o, "atk")
	return run, o, logs
end
local function peek(run, off) return BdxVM.peek(run.vm, BdxVM.WORK + off) end
-- n frames as the glue runs them (sv_boss.lua think): stop(id, row) -> the kind that stopped it, nil = it hits.
-- -> the hits that landed { f, id, row }, the reflected ones
local function play(run, n, stop)
	local hit, refl = {}, {}
	for _ = 1, n do
		BossRun.frame(run)
		for _, h in ipairs(BossRun.hits(run)) do
			local k = stop and stop(h.id, h.row)
			local e = { f = math.floor(run.boss.motion.t), id = h.id, row = h.row }
			if k then if BossRun.report_block(run, h.r, h.id, h, k) then refl[#refl + 1] = e end
			else BossRun.report_hit(run, h.r, h.id, h); hit[#hit + 1] = e end
		end
		BossRun.end_frame(run)
	end
	return hit, refl
end
local function until_slot(run, slot, max, stop)
	for i = 1, max do play(run, 1, stop); if run.boss.motion.slot == slot then return i end end
	return nil
end
local function charge(id) return function(i, row) return i == id and row ~= 1822 and "window" or nil end end
local function nlog(logs, pat) local n = 0; for _, l in ipairs(logs) do if l:find(pat) then n = n + 1 end end return n end

check.run("a guarded charge staggers him: motion 140, pushed back, the attack's act ended, no window left (4 fighters)", function()
	local run, o, logs = setup()
	check.eq(until_slot(run, 140, 300, charge(1)) ~= nil, true, "he staggers")
	check.eq(o.motion.push[1].slot, 0, "then idle (EXE slot 0)")
	check.eq(peek(run, 24), 1, "atk's on_end ran (EXE)")
	check.eq(o.act, "mode_revenge", "ReflectAction's act is his act now (EXE)")
	check.eq(nlog(logs, "BOSS stagger by=1 row=182%d slot=140 act=mode_revenge"), 1, "one line")
	local z0 = o.pos.z
	local hit = play(run, 100, nil)
	check.eq(#hit, 0, "the charge is over: nobody is hit by it any more")
	-- 50 x 0.1 cm per GFR, x 0.9 a frame, stops below 1.0 (EXE default 50, EXE): 16 steps
	local want, v = 0, 5
	while v >= 1 do want = want + v; v = v * 0.9 end
	check.near(z0 - o.pos.z, want, 0.5, "pushed straight back along his own facing (he faces +z)")
end)

check.run("ReflectAction's act waits for the stagger's end; then it runs (act interrupt, EXE: slots 140..150)", function()
	local run, o = setup()
	until_slot(run, 140, 300, charge(1))
	play(run, 187)
	check.eq(o.motion.slot, 140); check.eq(peek(run, 16) or 0, 0, "it waits")
	play(run, 4)
	check.eq(peek(run, 16), 1, "it runs once he is out of it"); check.eq(o.motion.slot, 202)
end)

check.run("he is open for 135 GFR: a hit makes him flinch, his act waits on; armour after that", function()
	local run, o = setup()
	until_slot(run, 140, 300, charge(1))
	play(run, 100)
	BossRun.hit_boss(run, 2, 1, 0, 3, { ks1 = 75, ks2 = 0 })
	check.eq(BossObj.hurt_slot(o.motion.slot), true, "flinch"); check.eq(peek(run, 16) or 0, 0)
	play(run, 70)
	check.eq(peek(run, 16), 1, "after the flinch: mode_revenge")
	run, o = setup()
	until_slot(run, 140, 300, charge(1))
	play(run, 140)
	BossRun.hit_boss(run, 2, 1, 0, 3, { ks1 = 75, ks2 = 0 })
	check.eq(o.motion.slot, 140, "armoured from 135")
end)

check.run("every stop that is a KH2 attack staggers him (what he met is not looked at); a roll and Leaf Bracer do not", function()
	for _, k in ipairs({ "window", "reflect", "deflect", "barrier", "aerial" }) do
		local run = setup()
		check.eq(until_slot(run, 140, 230, function(id, row) return id == 3 and row ~= 1822 and k or nil end) ~= nil, true, k)
	end
	for _, k in ipairs({ "invuln", "leaf" }) do
		local run = setup()
		check.eq(until_slot(run, 140, 230, function(id, row) return id == 3 and row ~= 1822 and k or nil end), nil, k)
	end
end)

check.run("RefactSelf 2 (his first beats, his first spin): he goes on, not staggered", function()
	local run, o, logs = setup()
	local hit = play(run, 100, function(id) return id == 1 and "window" or nil end)
	check.eq(#hit, 3, "the other three are hit"); check.eq(o.motion.slot, SWING); check.eq(o.act, "atk")
	check.eq(nlog(logs, "BOSS stagger"), 0)
end)

check.run("two guard the same swing: one stagger; a third is still hit by it in that frame", function()
	local run, o, logs = setup()
	local n
	for _ = 1, 300 do
		local hit = play(run, 1, function(id, row) return row ~= 1822 and id <= 2 and "window" or nil end)
		if o.motion.slot == 140 then n = 0; for _, h in ipairs(hit) do n = n + (h.id == 3 and 1 or h.id == 4 and 10 or 100) end break end
	end
	check.eq(n, 22, "3 and 4 were in the swing (each by both of his hands), nobody else")
	check.eq(nlog(logs, "BOSS stagger"), 1); check.eq(o.motion.n, 2, "one start of the stagger")
	check.eq(#play(run, 60), 0)
end)

check.run("hit by a third fighter in the very moment: he flinches out of the stagger and ReflectAction still comes", function()
	local run, o = setup()
	until_slot(run, 140, 300, charge(1))
	BossRun.hit_boss(run, 3, 1, 0, 3, { ks1 = 75, ks2 = 0 })
	check.eq(BossObj.hurt_slot(o.motion.slot), true)
	play(run, 70)
	check.eq(peek(run, 16), 1); check.eq(peek(run, 24), 1, "the swing's act ended once")
end)

check.run("nothing for an out fighter's Guard, nor once he is beaten", function()
	local run, o = setup()
	play(run, 208, charge(9))
	local r = { motion = true, key = "x", g = 0, atkp_row = 1820, sub = 0, flags = 0x101, mn = o.motion.n }
	BossFight.out(run.fight, 4, "dead")
	check.eq(BossRun.report_block(run, r, 4, {}, "window"), false, "out")
	run.dead = true
	check.eq(BossRun.report_block(run, r, 1, {}, "window"), false, "beaten"); check.eq(o.motion.slot, SWING)
	run.dead = nil
	r.mn = o.motion.n - 1
	check.eq(BossRun.report_block(run, r, 1, {}, "window"), false, "a window of a motion he already left"); check.eq(o.motion.slot, SWING)
	r.mn = o.motion.n
	check.eq(BossRun.report_block(run, r, 1, {}, "window"), true); check.eq(o.motion.slot, 140)
end)

check.run("a script attack's stop does not stagger him (flag 0x100: EXE skips the owner call)", function()
	local run, o = setup()
	play(run, 50)
	BossRun.report_block(run, { handle = 1, atkp_row = 7, sub = 0, flags = 0x100, reflecter = 0 }, 1, {}, "barrier")
	check.eq(o.motion.slot, SWING); check.eq(o.act, "atk")
end)

check.run("a locked act (act flag 2, obj act machine +0x12C bit 0) keeps going; the motion is the stagger's", function()
	local run, o = setup({ locked = true })
	until_slot(run, 140, 300, charge(1))
	check.eq(o.motion.slot, 140); check.eq(o.act, "atk"); check.eq(peek(run, 24) or 0, 0)
end)

check.run("no ReflectAction (another boss's row): the act and its queue end, no act starts", function()
	local run, o = setup({ reflect = {} })
	BossObj.act_push(o, "queued")
	check.eq(until_slot(run, 140, 230, charge(1)) ~= nil, true)
	check.eq(o.act, nil); check.eq(#o.act_queue, 0); check.eq(peek(run, 24), 1)
end)

check.run("no ReflectedMotion, an old gen without the columns, a boss without real motions: as before, he goes on", function()
	for _, edit in ipairs({
		function(d) d.reflect = {}; for _, r in pairs(d.tables.atkp) do r.refmotion = 0 end end,
		function(d) for _, r in pairs(d.tables.atkp) do r.refself, r.refmotion = nil, nil end end,
		function(d) d.motions_exact = nil end }) do
		local run, o = setup({ edit = edit })
		play(run, 230, charge(1))
		check.eq(o.motion.slot, SWING); check.eq(o.act, "atk")
	end
end)

check.run("in the air: the motion, then motion 4, and a hop back (EXE's air branch, EXE)", function()
	local run, o = setup({ edit = function(d) d.motions[201].rg[2] = { 3, 0, -1, {} } end })
	until_slot(run, 140, 300, charge(1))
	check.eq(o.motion.push[1].slot, 4)
	local y0, z0, top = o.pos.y, o.pos.z, 0
	for _ = 1, 40 do play(run, 1); top = math.max(top, y0 - o.pos.y) end
	check.eq(top > 5, true, "he hops: " .. top); check.eq(o.pos.z < z0 - 1, true, "away from where he faces")
end)

check.run("BossGen.def hands Roxas' ReflectHitBack / ReflectAction to the fight; another boss has none", function()
	local function g() return { v = 1, ai = "x", motions = motions(), atkp = atkp(), fx = { el = {} } } end
	local d = assert(BossGen.def("roxas", g()))
	check.eq(d.reflect[1820].act, "mode_revenge"); check.eq(d.reflect[1821].act, "mode_revenge"); check.eq(d.reflect[1820].push, -1)
	check.eq(assert(BossGen.def("other", g())).reflect, nil)
end)

-- his real tables: which of his window attacks have a reaction when they are stopped
local path = os.getenv("KH2SORA_GEN")
if path then
	check.run("his real table: of his window rows only 1820 / 1821 are not RefactSelf 2, both with ReflectedMotion 140", function()
		local t = dofile(path)
		local got = {}
		local function add(ms) for _, m in pairs(ms) do for _, h in ipairs(m.hits or {}) do
			local a = t.atkp[h.atkp]
			for _, s in pairs(a and a.subs or {}) do if s.refself ~= 2 then got[h.atkp] = s.refmotion end end
		end end end
		add(t.motions); for _, ms in pairs(t.motion_sets or {}) do add(ms) end
		local ids = {}; for id in pairs(got) do ids[#ids + 1] = id end; table.sort(ids)
		check.eq(table.concat(ids, ","), "1820,1821"); check.eq(got[1820], 140); check.eq(got[1821], 140)
		check.eq(t.motions[140] ~= nil, true)
	end)
end
