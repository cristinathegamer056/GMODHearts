-- Plan 4 Task 1 (Roxas fight feel): KH2's hit reaction pipeline on the boss. A hit's reaction kind is rewritten by the
-- object's reaction patterns (DATA 00battle patn, EXE; pattern bits from motion range 36 / 37, EXE
-- EXE case 0x24 / 0x25, and the script's obj_pattern_enable), then the battle class plays a hurt motion (EXE
-- EXE: group 3 -> slots 10..13 by EXE / table EXE, in the air 14 / 15 EXE, group 4 ->
-- 16 front / 18 behind), the act machine pauses while it plays (obj+0x6C8 bit 1, EXE) and so does the karma
-- drain (EXE); the break-out check (frame trigger 0x1C) lives in the hurt motions. Made-up script, motion rows
-- and pattern rows (core/bdxasm.lua): no KH2 data. 3 fighters where fighters matter.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BossObj = require("kh2sora.core.bossobj")
local BossFight = require("kh2sora.core.bossfight")
local BossGen = require("kh2sora.core.bossgen")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
local Battle = require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
local BossRun = require("kh2sora.core.bossrun")
local BossTest = require("kh2sora.core.bosstest")
local Ring = require("kh2sora.core.ring")
local A = require("lib.bdxasm")
local bit = bit or require("bit")

-- made-up pattern rows (file order, as the gen has them: {bit, map[kind + 1]}, 255 = keep): bit 3 first, then bit 1
local function row(bit_n, zero)
	local m = {}
	for k = 0, 30 do m[k + 1] = 255 end
	for _, k in ipairs(zero) do m[k + 1] = 0 end
	return { bit_n, m }
end
local PATN_ROWS = { row(3, { 3, 4 }), row(1, { 3, 4, 6, 7 }) }

local FT8 = { { 0x1C, 8, {} } }
local function motions()
	return {
		[0] = { len = 60, loop_top = 0 },
		[10] = { len = 58, loop_top = 58, ft = FT8 }, [11] = { len = 58, loop_top = 58, ft = FT8 },
		[12] = { len = 58, loop_top = 58, ft = FT8 }, [13] = { len = 58, loop_top = 58, ft = FT8 },
		[14] = { len = 36, loop_top = 36, ft = FT8 }, [15] = { len = 36, loop_top = 36, ft = FT8 },
		[16] = { len = 28, loop_top = 8, ft = { { 0x1C, 20, {} } } }, [18] = { len = 28, loop_top = 8, ft = { { 0x1C, 20, {} } } },
		[17] = { len = 80, loop_top = 80 }, [19] = { len = 80, loop_top = 80 },
		[201] = { len = 266, loop_top = 266, rg = { { 36, 0, 240, { 1 } } } }, -- armored GFR 0..239
		[202] = { len = 40, loop_top = 40, rg = { { 36, 0, -1, { 1 } } } },
		[203] = { len = 60, loop_top = 60, rg = { { 36, 0, -1, { 1 } } } },
		-- fix round 1: the clash, The End, Reversal and its follow-up (no range 36, as his), the death motion
		[241] = { len = 210, loop_top = 210 }, [242] = { len = 120, loop_top = 120 }, [246] = { len = 170, loop_top = 170 },
		[247] = { len = 60, loop_top = 60 }, [131] = { len = 58, loop_top = 58 }, [132] = { len = 36, loop_top = 36 },
	}
end

-- the gen-shaped table -> BossGen.def (btl_bits and patn reach the def)
local function gen(extra)
	local t = { v = 1, ai = "x", motions = motions(), btl_bits = 2, patn = PATN_ROWS,
		fx = { el = {} } } -- plan 5 Task 1: every gen has an element table (none of them used here)
	for k, v in pairs(extra or {}) do t[k] = v end
	return t
end

check.run("BossGen.def: btl_bits and the patn rows (file order) reach the def", function()
	local def = assert(BossGen.def("roxas", gen()))
	check.eq(def.btl_bits, 2)
	check.eq(def.patn[1][3 + 1], 0, "bit 1 maps kind 3 to 0")
	check.eq(def.patn[1][1 + 1], nil, "255 = keep")
	check.eq(def.patn_order[1], 3); check.eq(def.patn_order[2], 1)
	local old = assert(BossGen.def("roxas", gen({ btl_bits = false, patn = false })))
	check.eq(old.btl_bits, 0, "an old gen: no bits"); check.eq(#old.patn_order, 0)
end)

local W = BdxVM.WORK
local S = BdxVM.SCRATCH + 0x380000 -- act names (C strings) for the script
local NAMES = { "idle", "atk_a", "mode_revenge", "atk_c", "revenge", "atk_duelbaut_a", "dead" }
local function wait(n, l)
	return { "push", n }, { "pop.wp", 12 }, l, { "halt" }, { "push.d.wp", 12 }, { "push", 1 }, { "sub" }, { "dup" },
		{ "pop.wp", 12 }, { "bnez", l }
end
local function cat(...)
	local out = {}
	for _, x in ipairs({ ... }) do
		if type(x) == "table" and type(x[1]) == "table" or (type(x) == "table" and x.many) then
			for _, y in ipairs(x) do out[#out + 1] = y end
		else out[#out + 1] = x end
	end
	return out
end
local function many(...) local t = { ... }; t.many = true; return t end
local function name(i) return S + 32 * (i - 1) end
local function inc(off) return many({ "push.d.wp", off }, { "push", 1 }, { "add" }, { "pop.wp", off }) end
local function mstart(slot) return many({ "push.d.wp", 4 }, { "push", slot }, { "push.s", 0 }, { "syscall", 1, 11 }) end
local function actcall(id, which) return many({ "push.d.wp", 4 }, { "push", name(which) }, { "syscall", 1, id }) end

-- his script: OBJ_INIT keeps his handle (W+4) and sets sheet 1; OBJ_MAIN starts "idle" when no act runs; the damage
-- trigger (6) starts "mode_revenge" on a reaction hit (damage_is_reaction), as Roxas' OBJ_DAMAGE does. Counters: W+8
-- mode_revenge's thread ran, W+16 revenge, W+20 atk_a.
local function script()
	return A.asm(cat(
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 4 }, { "syscall", 1, 10 }, { "bnez", "m_skip" }, actcall(8, 1), "m_skip", { "halt" }, { "b", "main" },
		"dmg", { "pop.sp", 0 }, { "push.d.sp", 0 }, { "syscall", 2, 8 }, { "beqz", "d_done" }, actcall(8, 3), "d_done", { "ret" },
		"idle", { "pop.sp", 0 }, mstart(0), many(wait(30, "i_w")), actcall(9, 2), { "ret" },
		"atk_a", { "pop.sp", 0 }, inc(20), mstart(201), many(wait(266, "a_w")), { "ret" },
		"mode_revenge", { "pop.sp", 0 }, inc(8), actcall(9, 4), { "ret" },
		"atk_c", { "pop.sp", 0 }, mstart(202), many(wait(40, "c_w")), { "ret" },
		"revenge", { "pop.sp", 0 }, inc(16), mstart(203), many(wait(60, "r_w")), { "ret" },
		"atk_duelbaut_a", { "pop.sp", 0 }, mstart(241), many(wait(210, "u_w")), { "ret" },
		"dead", { "pop.sp", 0 }, inc(24), { "push.d.sp", 0 }, { "syscall", 1, 60 }, { "beqz", "x_g" }, -- obj_is_air (DATA L35318)
		mstart(132), { "b", "x_f" }, "x_g", mstart(131),
		"x_f", { "push.s", 1 }, { "pop.wp", 44 }, { "push.d.wp", 4 }, { "push.wp", 32 }, { "push.s", 0 }, { "syscall", 1, 58 }, -- obj_fly(h, (0, 0, 0, 1), 0) (L35387)
		many(wait(58, "x_w")), { "ret" }
	), { triggers = { [0] = "init", [1] = "main", [6] = "dmg" }, work = 64 })
end

local AT = { { 0, 0, 200 }, { 173, 0, -100 }, { -173, 0, -100 }, { 200, 0, 0 }, { -200, 0, 0 }, { 0, 0, -200 }, { 141, 0, 141 }, { -141, 0, 141 } } -- 200 cm around him (KH2 cm)
local function setup(opt)
	opt = opt or {}
	local bytes, labels = script()
	local def = BossTest.def()
	def.bdx, def.motions, def.motions_exact = bytes, motions(), true
	local g = assert(BossGen.def("roxas", gen()))
	if not opt.vanilla_off then def.btl_bits, def.patn, def.patn_order = g.btl_bits, g.patn, g.patn_order end
	if not opt.no_clash then def.clash_slot = g.clash_slot end -- final fix wave item 4: Roxas' (B_EX390) only
	if not opt.no_rc then def.rc_slots, def.the_end = g.rc_slots, g.the_end end -- Data Axel plan Task 3: his too
	local ids = {}
	for i = 1, opt.n or 3 do ids[i] = i end
	local run = BossRun.new({ bytes = bytes, def = def, mode = "story", level = 49, fighters = ids, rng = 7,
		pos = function(id) local p = AT[id]; if p then return p[1], p[2], p[3] end end,
		registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 2000 }) })
	for i, n in ipairs(NAMES) do
		for k = 1, #n do BossFight.poke8(run.vm, name(i) + k - 1, n:byte(k)) end
		BossFight.poke8(run.vm, name(i) + #n, 0)
	end
	local o = run.boss
	o.vm, o.script_obj, o.act_table = run.vm, o.handle, 1
	o.acts = {}
	local prio, flags = { revenge = 300, dead = 300 }, { dead = 3 } -- dead: prio 300 flags 3 as his (DATA L1715 0x3012C)
	for _, n in ipairs(NAMES) do
		o.acts[n] = { name = n, entry = labels[n], on_end = 0, on_start = 0, prio = prio[n] or 100, flags = flags[n] or 1,
			args = { 0, 0, 0, 0, 0, 0 } }
	end
	return run, o
end
local function frames(run, n) for _ = 1, n do BossRun.frame(run); BossRun.end_frame(run) end end
local function peek(run, off) return BdxVM.peek(run.vm, W + off) end

check.run("armored: hit at slot 201 GFR 50 does not start mode_revenge_boss (karma still rises)", function()
	local run, o = setup()
	frames(run, 32) -- idle 30 frames, then atk_a starts motion 201
	check.eq(o.act, "atk_a"); check.eq(o.motion.slot, 201)
	frames(run, 50)
	check.eq(math.floor(o.motion.t) >= 48 and math.floor(o.motion.t) <= 52, true, "about GFR 50: " .. o.motion.t)
	check.eq(o.d14, 2, "range 36 [1] -> obj+0xD14 bit 1 (btl_bits 2)")
	local k0 = run.fight.karma
	check.eq(BossRun.hit_boss(run, 1, 5, 10, 3), true)
	check.eq(run.fight.karma, k0 + 10, "karma still rises")
	check.eq(o.act, "atk_a", "no counter: patn turned reaction 3 into 0")
	check.eq(o.motion.slot, 201, "no hurt motion")
	check.eq(BdxVM.peek(run.vm, Battle.DMG + 0x24), 0x03000000, "+0x26 = 0 (rewritten), +0x27 = 3 (the hit's own)")
	frames(run, 5)
	check.eq(o.act, "atk_a")
end)

check.run("open: hit at slot 0 starts slot 10 or 11 and queues rvg_*; the act thread waits for the hurt motion", function()
	local run, o = setup()
	frames(run, 10)
	check.eq(o.act, "idle"); check.eq(o.motion.slot, 0)
	BossRun.hit_boss(run, 1, 5, 10, 3, { ks1 = 0 }) -- fighter 1 stands in front of him (+z, his facing)
	check.eq(o.motion.slot == 10 or o.motion.slot == 11, true, "a front flinch: " .. o.motion.slot)
	check.eq(o.act, "mode_revenge", "the script's counter mode started")
	check.eq(o.motion.push[1] and o.motion.push[1].slot, 0, "idle pushed after the flinch (EXE)")
	local ran
	for f = 1, 70 do
		frames(run, 1)
		if peek(run, 8) > 0 and not ran then ran = f end
	end
	check.eq(ran ~= nil, true, "the counter mode ran")
	check.eq(ran >= 57, true, "not before the 58-GFR flinch ended: frame " .. tostring(ran))
	check.eq(peek(run, 8), 1)
	-- from behind: slot 12 / 13
	local run2, o2 = setup()
	frames(run2, 10)
	BossObj.set_yaw(o2, math.pi) -- turn his back to fighter 1
	BossRun.hit_boss(run2, 1, 5, 10, 3)
	check.eq(o2.motion.slot == 12 or o2.motion.slot == 13, true, "a back flinch: " .. o2.motion.slot)
end)

check.run("break-out: karma >= limit and a flinch reaches GFR 8 -> act revenge starts", function()
	local run, o = setup()
	frames(run, 10)
	BossRun.hit_boss(run, 1, 5, 120, 3) -- karma 120 >= 100
	check.eq(o.motion.slot == 10 or o.motion.slot == 11, true)
	local at
	for f = 1, 12 do
		frames(run, 1)
		if o.act == "revenge" and not at then at = f end
	end
	check.eq(at ~= nil, true, "revenge started")
	check.eq(at == 8, true, "at hurt GFR 8 (a hit comes after the frame: the next one shows its start): frame " .. tostring(at))
	check.eq(peek(run, 16), 1, "its thread runs inside the flinch (priority 300)")
	-- under the limit: the flinch passes GFR 8, nothing starts
	local r2, o2 = setup()
	frames(r2, 10)
	BossRun.hit_boss(r2, 1, 5, 30, 3)
	frames(r2, 20)
	check.eq(o2.act ~= "revenge", true)
end)

check.run("no karma drain while slot 10 plays (act below priority 300); it drains again after", function()
	local run, o = setup()
	frames(run, 10)
	BossRun.hit_boss(run, 1, 5, 50, 3)
	check.eq(o.motion.slot == 10 or o.motion.slot == 11, true)
	frames(run, 30)
	check.eq(run.fight.karma, 50, "paused: " .. run.fight.karma)
	frames(run, 40) -- the flinch ended at 58: the act runs, the meter drains
	check.eq(run.fight.karma < 50, true, "drains after: " .. run.fight.karma)
end)

check.run("knockback: a flinch slides him along the hit by atkp ks1 (EXE: 0.1 x ks1, x 0.9 per frame)", function()
	local run, o = setup()
	frames(run, 10)
	local z0 = o.pos.z
	BossRun.hit_boss(run, 1, 5, 10, 3, { ks1 = 100 }) -- fighter 1 at +z: pushed toward -z
	check.near(o.knock, 10, 1e-6, "obj+0xD30 = (ks1 + 0) x 0.1")
	frames(run, 1)
	check.near(z0 - o.pos.z, 10, 1e-3, "first frame 10 cm")
	frames(run, 40)
	check.eq(o.knock, 0, "stops below 1.0")
	check.near(z0 - o.pos.z, 10 * (1 - 0.9 ^ 22) / 0.1, 0.5, "the decayed sum")
end)

-- one fight: 3 fighters take turns, one hit every 6 GFR for 600 GFR (every 5th hit of a fighter a finisher, kind 4)
local function brawl(opt)
	local run, o = setup(opt)
	frames(run, 35)
	local last, ended, gaps, starts, breakouts = o.act, nil, {}, {}, 0
	local n = { 0, 0, 0 }
	for f = 1, 600 do
		frames(run, 1)
		if f % 6 == 0 then
			local id = (f / 6) % 3 + 1
			n[id] = n[id] + 1
			local fin = n[id] % 5 == 0
			BossRun.hit_boss(run, id, 1, fin and 4 or 2, fin and 4 or 3, { ks1 = 0 })
		end
		local a = o.act
		if a ~= last then
			local atk = a and (a:match("^atk_") or a == "revenge")
			if a == "revenge" then breakouts = breakouts + 1 end
			if atk then
				starts[#starts + 1] = f
				if ended then gaps[#gaps + 1] = f - ended; ended = nil end
			end
			if last and (last:match("^atk_") or last == "revenge") and not atk then ended = f end
			last = a
		end
	end
	table.sort(gaps)
	return { breakouts = breakouts, median = gaps[math.max(1, math.floor(#gaps / 2))] or -1, n = #gaps, starts = #starts }
end

check.run("3 fighters, hits 6 GFR apart for 600 GFR: >= 1 break-out and median gap between his attack acts > 20 GFR", function()
	local r = brawl()
	check.eq(r.breakouts >= 1, true, "break-outs " .. r.breakouts)
	check.eq(r.median > 20, true, ("median gap %d (n %d, starts %d)"):format(r.median, r.n, r.starts))
end)

-- BossObj.hurt alone (EXE): rec = {kind (+0x26 after the patterns), raw (+0x27), arg (+0x24: the struck body
-- row's argument), ks1, dir = {x, z} (the hit's direction), by}
local function obj(extra)
	local def = { motions = motions(), motions_exact = true, btl_bits = 2 }
	for k, v in pairs(extra or {}) do def[k] = v end
	return BossObj.new(def)
end
check.run("group 4 from behind starts slot 18, from the front 16; in the air 14 / 15; a missing slot falls back to slot ^ 1", function()
	local o = obj() -- facing +z
	check.eq(BossObj.hurt(o, { kind = 4, raw = 4, dir = { 0, -1 } }, true), 16, "front: the hit comes toward his face")
	check.near(o.dir, 0, 1e-6, "16 faces the attacker (EXE with -dir)")
	check.eq(BossObj.hurt(o, { kind = 4, raw = 4, dir = { 0, 1 } }, false), 18, "behind")
	check.near(math.abs(o.dir), 0, 1e-6, "18 faces along the hit")
	BossObj.set_yaw(o, 0)
	check.eq(o.air, true, "the blow throws him"); BossObj.idle(o)
	check.eq(BossObj.hurt(o, { kind = 3, raw = 3, arg = 0, dir = { 0, -1 } }, true), 10)
	check.eq(BossObj.hurt(o, { kind = 3, raw = 3, arg = 1, dir = { 0, -1 } }, true), 11, "+0x24 not 0/2..5: the odd slot")
	check.eq(BossObj.hurt(o, { kind = 3, raw = 3, arg = 0, dir = { 0, 1 } }, false), 12)
	o.air = true
	check.eq(BossObj.hurt(o, { kind = 3, raw = 3, dir = { 0, -1 } }, true), 14, "air, front")
	check.eq(BossObj.hurt(o, { kind = 3, raw = 3, dir = { 0, 1 } }, false), 15, "air, behind")
	check.eq(o.motion.push[1].slot, 4, "the air flinch pushes motion 4 (EXE argument)")
	o.air = false
	local m = motions(); m[10] = nil
	local o2 = obj({ motions = m })
	check.eq(BossObj.hurt(o2, { kind = 3, raw = 3, arg = 0, dir = { 0, -1 } }, true), 11, "slot 10 missing -> 11 (EXE)")
	check.eq(BossObj.hurt(o, { kind = 0, raw = 3, dir = { 0, -1 } }, true), nil, "kind 0: no hurt motion")
end)

check.run("patn rewrite (EXE): (D14 | patterns) & ~D18, rows in file order, 255 keeps", function()
	local g = assert(BossGen.def("roxas", gen()))
	local o = obj({ patn = g.patn, patn_order = g.patn_order })
	check.eq(BossObj.patn_rewrite(o, 3), 3, "no bits: as hit")
	o.d14 = 2
	check.eq(BossObj.patn_rewrite(o, 3), 0); check.eq(BossObj.patn_rewrite(o, 6), 0); check.eq(BossObj.patn_rewrite(o, 12), 12)
	o.d18 = 2
	check.eq(BossObj.patn_rewrite(o, 3), 3, "D18 masks the bit")
	o.d14, o.d18, o.patterns = 0, 0, 8 -- the script's obj_pattern_enable(3)
	check.eq(BossObj.patn_rewrite(o, 4), 0); check.eq(BossObj.patn_rewrite(o, 6), 6)
end)

-- ------------------------------------------------------------------ fix round 1
local BossCmd = require("kh2sora.core.bosscmd")
local BossFinish = require("kh2sora.core.bossfinish")

check.run("clash 241: fighter A captured, B hits -> act stays atk_duelbaut_a, 672 offer stays, karma adds (EXE)", function()
	local run, o = setup()
	frames(run, 10)
	check.eq(BossObj.act_start(o, "atk_duelbaut_a"), true)
	frames(run, 2)
	check.eq(o.motion.slot, 241)
	local fight = run.fight
	fight.captured = BossFight.handle(fight, 1) -- A
	BossCmd.top(fight, 1, { 672, 104, 104, 104 })
	local k0, hp0 = fight.karma, BdxVM.peek(run.vm, fight.sheet_addr)
	for _, id in ipairs({ 2, 3, 2 }) do BossRun.hit_boss(run, id, 5, 10, 3) end
	BossRun.hit_boss(run, 2, 5, 10, 4)
	check.eq(o.act, "atk_duelbaut_a", "no counter mode"); check.eq(o.motion.slot, 241, "no flinch / blow")
	check.eq(fight.karma, k0 + 40, "karma adds (EXE runs before the handler)")
	check.eq(BdxVM.peek(run.vm, fight.sheet_addr), hp0 - 20, "damage lands (EXE runs before the 241 test)")
	local _, t1 = BossCmd.view(fight, 1)
	check.eq(t1, 672, "The End still offered to A")
	BossRun.hit_boss(run, 1, 5, 10, 3)
	check.eq(o.motion.slot, 241, "A's own hit too: any player's hit during 241 skips (EXE)")
	frames(run, 3)
	check.eq(o.act, "atk_duelbaut_a")
end)

for _, slot in ipairs({ 242, 246, 247 }) do
	check.run("slot " .. slot .. ": A involved, B hits -> motion and act untouched; A's own hit flinches as before (ours, MP)", function()
		local run, o = setup()
		frames(run, 34)
		check.eq(o.act, "atk_a")
		BossObj.motion_start(o, slot, 0)
		frames(run, 2)
		local fight = run.fight
		if slot == 242 then fight.captured = BossFight.handle(fight, 1) else BossCmd.offer(fight, 1, 675, BossCmd.RC) end
		fight.pick = 1
		local k0 = fight.karma
		BossRun.hit_boss(run, 2, 5, 10, 3); BossRun.hit_boss(run, 3, 5, 10, 4)
		check.eq(o.motion.slot, slot); check.eq(o.act, "atk_a")
		check.eq(fight.karma, k0 + 20, "karma adds")
		BossRun.hit_boss(run, 1, 5, 10, 3)
		check.eq(o.motion.slot == 10 or o.motion.slot == 11, true, "A's hit: KH2's flinch " .. o.motion.slot)
		check.eq(o.act, "mode_revenge")
	end)
end

-- ------------------------------------------------------------------ final fix wave (items 2-4)
check.run("242: rule 7's pick is not involved in The End; only the captured one and an offer holder (3 fighters)", function()
	local run, o = setup()
	frames(run, 34)
	BossObj.motion_start(o, 242, 0)
	frames(run, 2)
	local fight = run.fight
	fight.captured = BossFight.handle(fight, 1) -- A captured
	BossCmd.offer(fight, 3, 675, BossCmd.RC) -- C holds an offer (made-up)
	fight.pick = 2 -- B: the act start's re-roll landed on the last hitter
	BossRun.hit_boss(run, 2, 5, 10, 3)
	check.eq(o.motion.slot, 242, "B (the pick only) skips: no flinch out of The End"); check.eq(o.act, "atk_a")
	check.eq(BossRun.hit_skips(run, 3), nil, "C (an offer holder) is involved")
	check.eq(BossRun.hit_skips(run, 1), nil, "A (captured) is involved")
end)

for _, slot in ipairs({ 246, 247 }) do
	check.run("slot " .. slot .. ": rule 7's pick still counts (3 fighters)", function()
		local run, o = setup()
		frames(run, 34)
		BossObj.motion_start(o, slot, 0)
		frames(run, 2)
		local fight = run.fight
		BossCmd.offer(fight, 1, 675, BossCmd.RC)
		fight.pick = 2
		check.eq(BossRun.hit_skips(run, 2), nil, "the pick is involved")
		check.eq(BossRun.hit_skips(run, 3), "rc", "the third is not")
	end)
end

for _, slot in ipairs({ 242, 246, 247 }) do
	check.run("slot " .. slot .. ": one fighter left in -> never 'rc' (single-player KH2 skips nothing)", function()
		local run, o = setup()
		frames(run, 34)
		BossRun.out(run, 2, "dead"); BossRun.out(run, 3, "left")
		BossObj.motion_start(o, slot, 0)
		frames(run, 2)
		local fight = run.fight
		fight.captured, fight.pick = nil, nil -- nobody captured, no offer, no pick: A is "not involved"
		check.eq(BossRun.hit_skips(run, 1), nil, "the only fighter's hit is never skipped")
		BossRun.hit_boss(run, 1, 5, 10, 3)
		check.eq(BossObj.hurt_slot(o.motion.slot), true, "A's hit flinches " .. o.motion.slot)
	end)
end

check.run("a boss without rc_slots (Axel's 242 is his Clear Light): every hit in 242 / 246 / 247 counts, whoever hits", function()
	-- 1, 4 and 8 fighters, each of them hits; Roxas beside it: only the one with the offer moves him
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, slot in ipairs({ 242, 246, 247 }) do
			for id = 1, n do
				for _, no_rc in ipairs({ true, false }) do
					local run, o = setup({ no_rc = no_rc, n = n })
					frames(run, 34)
					BossObj.motion_start(o, slot, 0)
					frames(run, 2)
					BossCmd.offer(run.fight, 1, 675, BossCmd.RC); run.fight.pick = 1
					local what = ("%s, %d fighters, slot %d, hit by %d"):format(no_rc and "Axel" or "Roxas", n, slot, id)
					local free = no_rc or id == 1
					check.eq(BossRun.hit_skips(run, id), not free and "rc" or nil, what)
					BossRun.hit_boss(run, id, 5, 10, 3)
					if free then check.eq(BossObj.hurt_slot(o.motion.slot), true, what .. ": flinches") else check.eq(o.motion.slot, slot, what .. ": goes on") end
				end
			end
		end
	end
end)

check.run("the clash skip is Roxas' (def.clash_slot) only: another boss's 241 is an ordinary motion", function()
	check.eq(assert(BossGen.def("roxas", gen())).clash_slot, 241, "B_EX390 (EXE)")
	check.eq(assert(BossGen.def("other", gen())).clash_slot, nil, "any other boss: none")
	check.eq(assert(BossGen.def("roxas", gen())).clash_rows, BossGen.CLASH_ROWS.roxas); check.eq(assert(BossGen.def("other", gen())).clash_rows, nil)
	local run, o = setup({ no_clash = true })
	frames(run, 10)
	check.eq(BossObj.act_start(o, "atk_duelbaut_a"), true)
	frames(run, 2)
	check.eq(o.motion.slot, 241)
	check.eq(BossRun.hit_skips(run, 2), nil, "no clash skip without clash_slot")
	BossRun.hit_boss(run, 2, 5, 10, 3)
	check.eq(BossObj.hurt_slot(o.motion.slot), true, "B's hit flinches " .. o.motion.slot)
end)

-- D-BOSS-72. EXE: the blow's reaction (class method +0xC8, EXE) comes after the death routine started the act "dead" (inside
-- EXE); the act's own code runs later, so a finisher that throws him has him in the air there: motion 132 (PUBLIC: both videos)
check.run("a killing blow throws him first: his act dead plays the air motion and hangs him there; a light one the ground motion", function()
	for _, c in ipairs({ { 4, 132, true }, { 3, 131, false } }) do
		local run, o = setup()
		frames(run, 10)
		o.dirv = { 0, 0, -1 }
		BossRun.hit_boss(run, 2, 1000000, 10, c[1])
		check.eq(run.dead, true); check.eq(o.act, "dead")
		local y = o.pos.y
		local fin = BossFinish.start(run, 0)
		check.eq(o.motion.slot, c[2], "kind " .. c[1])
		check.eq(o.blow == nil, true, "the act's fly ends the throw")
		BossFinish.advance(fin, 300 / 60)
		if c[3] then check.near(o.pos.y, y, 0.01, "he hangs (his script's own obj_fly without a speed)") end
	end
end)

check.run("a killing hit during an earlier flinch (GFR 3): dead (prio 300) runs its first slice, motion 131 over the flinch", function()
	local run, o = setup()
	frames(run, 10)
	BossRun.hit_boss(run, 1, 5, 10, 3)
	frames(run, 3)
	check.eq(BossObj.hurt_slot(o.motion.slot), true)
	BossRun.hit_boss(run, 2, 1000000, 10, 3)
	check.eq(run.dead, true); check.eq(o.act, "dead")
	check.eq(BossObj.interrupts(o), true, "the flinch still plays at the kill")
	BossFinish.start(run, 0)
	check.eq(peek(run, 24), 1, "the dead act's first slice ran (priority 300: no interrupt)")
	check.eq(o.motion.slot, 131, "the death motion replaced the flinch")
end)

check.run("one fighter (KH2): the same fighter's restart before GFR 8 resets the 0x1C check", function()
	local run, o = setup()
	frames(run, 10)
	BossRun.hit_boss(run, 1, 5, 120, 3)
	frames(run, 5)
	BossRun.hit_boss(run, 1, 5, 0, 3) -- A again at flinch GFR 5
	local at
	for f = 1, 12 do frames(run, 1); if o.act == "revenge" and not at then at = f end end
	check.eq(at, 8, "GFR 8 after the restart, not 3 (the first flinch's GFR 8)")
	-- A, B, A: A's second hit is A's own restart: resets as KH2 (ours: the carry belongs to A's flinch only)
	local r2, o2 = setup()
	frames(r2, 10)
	BossRun.hit_boss(r2, 1, 5, 120, 3); frames(r2, 3)
	BossRun.hit_boss(r2, 2, 5, 0, 3); frames(r2, 3)
	BossRun.hit_boss(r2, 1, 5, 0, 3)
	local at2
	for f = 1, 12 do frames(r2, 1); if o2.act == "revenge" and not at2 then at2 = f end end
	check.eq(at2, 8, "A, B, A: due again 8 after A's own restart")
end)

check.run("a blow 16 -> 17 -> idle gives the act machine back", function()
	local run, o = setup()
	frames(run, 10)
	BossRun.hit_boss(run, 1, 5, 10, 4)
	check.eq(o.motion.slot, 16)
	local seen, back = {}, nil
	for f = 1, 140 do
		frames(run, 1)
		seen[o.motion.slot] = seen[o.motion.slot] or f
		if peek(run, 8) > 0 and not back then back = f end
	end
	check.eq(seen[17] ~= nil, true, "17")
	-- in the frame 17 ends idle starts in his motion's tick and the act runs after it: it may replace idle at once
	check.eq(back ~= nil and back >= seen[17] + 78, true, "the act runs once 17 is over: " .. tostring(back))
end)

-- plan 4 Task 7b fix round 1 (review minor 3): EXE: attached (EXE) and the kind's group
-- (EXE) & ~2 != 0 -> EXE (the attach is dropped) before the reaction's switch; group 0 / 2 keep it
check.run("T7b fix: a hurt reaction of group 1 / 3 / 4 drops his attach; group 2 (flinch) and 0 keep it", function()
	for _, c in ipairs({ { 4, true }, { 3, true }, { 1, true }, { 2, false } }) do
		local o = obj()
		o.attach, o.attach_local = { 0x5000, 16386, 1, 0, 0 }, { 0, 0, 0, 0 }
		BossObj.hurt(o, { kind = c[1], raw = c[1], arg = 0, dir = { 0, -1 } }, true)
		local g = BossObj.REACT_GROUP[c[1]] or c[1]
		check.eq(o.attach == nil, c[2], "kind " .. c[1] .. " (group " .. g .. ")")
	end
end)

-- EXE: resA x resB == 0 (EXE) sets the record's flag 4 and its kind +0x26 to 0. EXE adds the
-- karma without a test; EXE still runs trigger 6; EXE leaves a flagged record alone; EXE group 0 = nothing
check.run("immune hit: karma and trigger 6 yes, no reaction, no flinch; the patterns cannot bring it back (3 fighters)", function()
	local run, o = setup()
	frames(run, 10)
	o.patn, o.patn_order, o.patterns = { [1] = { [1] = 4, [4] = 4 } }, { 1 }, 2 -- a made-up row: kinds 0 and 3 -> 4 (a blow)
	local n, trig = 0, BdxVM.trigger
	BdxVM.trigger = function(vm, key, ...) if key == BossRun.KEY_DAMAGE then n = n + 1 end; return trig(vm, key, ...) end
	local ok, err = pcall(function()
		for id = 1, 3 do
			check.eq(BossRun.hit_boss(run, id, 0, 10, 3, { ks1 = 100, immune = true }), true)
			check.eq(run.fight.karma, 10 * id); check.eq(run.fight.last_hitter, id)
			check.eq(n, id, "trigger 6 runs")
			check.eq(BdxVM.peek(run.vm, Battle.DMG + 0x24), 0x03000000, "+0x26 = 0, +0x27 = the row's own")
			check.eq(bit.band(BdxVM.peek(run.vm, Battle.DMG + 0x18), 4), 4, "flag 4")
			check.eq(o.act, "idle", "no counter"); check.eq(o.motion.slot, 0, "no hurt motion")
			check.eq((o.knock or 0), 0, "no knock-back")
		end
		-- 0 damage alone (Power 0) is not the flag: the reaction happens
		BossRun.hit_boss(run, 2, 0, 0, 3, { ks1 = 0 })
		check.eq(o.motion.slot ~= 0, true, "an ordinary 0-damage hit still reacts")
	end)
	BdxVM.trigger = trig
	assert(ok, err)
end)
