-- Anim fix 2026-12-21 (D-BOSS-33): what KH2 runs from his motion data that we dropped: the turns to his target (range 22,
-- frame trigger 15), the take-off (trigger 0), no control (range 9), the hang and the landing of a leap, the blow's
-- flight, and the frame's order. Rules: EXE. Made-up motions and
-- scripts (core/bdxasm.lua): no KH2 data.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
local Battle = require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
local BossObj = require("kh2sora.core.bossobj")
local BossRun = require("kh2sora.core.bossrun")
local BossFight = require("kh2sora.core.bossfight")
local BossTest = require("kh2sora.core.bosstest")
local Ring = require("kh2sora.core.ring")
local A = require("lib.bdxasm")

local EPS = 1e-6
local rad = math.rad

-- ------------------------------------------------------------------ 1: range 22, frame trigger 15
local function turner(rg, ft, at)
	local o = BossObj.new({ btl_bits = 2, motions = { [201] = { len = 266, loop_top = 266, rg = rg, ft = ft } } })
	o.aim = function() return at[1], at[2] end
	return o
end

check.run("range 22 [4]: he turns to his target by 8 degrees a frame while it is on, not after", function()
	local o = turner({ { 22, 61, 170, { 4 } } }, nil, { 500, 0 }) -- target at +x = 90 deg
	BossObj.motion_start(o, 201, 0, 60)
	local yaw = {}
	for f = 1, 13 do BossObj.tick(o, 1); yaw[f] = math.deg(o.dir) end
	check.near(yaw[2] - yaw[1], 8, 1e-3, "4 x 2 deg per frame (EXE)")
	check.near(yaw[13], 90, 1e-3, "on the target within 13 frames")
	BossObj.motion_start(o, 201, 0, 200)
	BossObj.set_yaw(o, 0)
	for _ = 1, 5 do BossObj.tick(o, 1) end
	check.near(o.dir, 0, EPS, "no turn at GFR 200")
end)

check.run("range 22 [0]: at his own rate; nearer than 50 cm (EXE), without a target or without battle bit 1: no turn", function()
	local rg = { { 22, 0, -1, { 0 } } }
	local o = turner(rg, nil, { 500, 0 })
	BossObj.motion_start(o, 201, 0, 10)
	local y0 = o.dir
	BossObj.tick(o, 1)
	check.near(o.dir - y0, BossObj.DEFAULT_TURN * 2, EPS)
	for _, c in ipairs({ { at = { 49, 0 } }, { at = {} }, { at = { 500, 0 }, bits = 0 } }) do
		local p = turner(rg, nil, c.at)
		if c.bits then p.btl_bits = c.bits end
		BossObj.motion_start(p, 201, 0, 10)
		for _ = 1, 3 do BossObj.tick(p, 1) end
		check.near(p.dir, 0, EPS)
	end
end)

check.run("range 22 while a blend holds the start frame: KH2 tests the start frame, so he turns already", function()
	local o = turner({ { 22, 0, 60, { 4 } } }, nil, { 500, 0 })
	BossObj.motion_start(o, 201, 8, 0)
	for _ = 1, 3 do BossObj.tick(o, 1) end
	check.eq(o.motion.blend > 0, true)
	check.eq(math.deg(o.dir) > 15, true, "yaw " .. math.deg(o.dir))
end)

-- 3 fighters; the script picks nobody itself: his own target record (obj+0xBF8, btlobj_target) decides
local AT = { { 0, 0, 300 }, { 600, 0, 0 }, { -600, 0, -600 } }
local function fight(motions, opt)
	opt = opt or {}
	local def = BossTest.def()
	local bytes = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "ret" } }, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	def.bdx, def.motions, def.motions_exact, def.btl_bits, def.captures = bytes, motions, true, 2, opt.captures
	local at = {}
	for i, p in ipairs(AT) do at[i] = { p[1], p[2], p[3] } end
	local logs = {}
	local run = BossRun.new({ bytes = bytes, def = def, mode = "story", level = 49, fighters = { 1, 2, 3 }, rng = 7,
		pos = function(id) local p = at[id]; if p then return p[1], p[2], p[3] end end, registry = BdxCall,
		world = Ring.world({ x = 0, y = 0, z = 0, r = opt.r or 2000 }), log = function(l) logs[#logs + 1] = l end })
	return run, run.boss, at, logs
end
local function frames(run, n) for _ = 1, n do BossRun.frame(run); BossRun.end_frame(run) end end
local function bearing(o, p) return math.deg(math.atan2(p[1] - o.pos.x, p[3] - o.pos.z)) end

check.run("several fighters: he turns to the one his script's btlobj_target answers, and to the next when that one is out", function()
	local run, o, at = fight({ [0] = { len = 60 }, [201] = { len = 266, loop_top = 266, rg = { { 22, 0, -1, { 4 } } } } })
	run.fight.last_hitter = 2
	run.fight.pick_seed = 1 -- (whoever the dice say: the record and the turn must agree)
	BossObj.motion_start(o, 201, 0, 0)
	frames(run, 40)
	local t = Battle.own_target(run.vm, run.ctx, o.handle)
	local id = BossFight.id_of(run.fight, BdxVM.peek(run.vm, t))
	check.near(math.deg(o.dir), bearing(o, at[id]), 1e-3, "faces fighter " .. tostring(id))
	BossRun.out(run, id, "dead")
	frames(run, 40)
	local id2 = BossFight.id_of(run.fight, BdxVM.peek(run.vm, t))
	check.eq(id2 ~= id and id2 ~= nil, true, "another one now")
	check.near(math.deg(o.dir), bearing(o, at[id2]), 1e-3)
end)

check.run("frame trigger 15 [0]: he faces his target at once on that frame (EXE: the wish; his own rate turns him)", function()
	local o = turner(nil, { { 15, 0, { 0 } } }, { 500, 0 })
	BossObj.motion_start(o, 201, 0, 0)
	BossObj.tick(o, 1)
	check.near(o.wish_dir, rad(90), 1e-3, "obj+0x7A8")
	for _ = 1, 8 do BossObj.tick(o, 1) end
	check.near(math.deg(o.dir), 90, 1e-3, "8 frames x 11.25 deg")
end)

check.run("obj_wish_dir turns him by 11.25 deg a frame until he looks there (EXE); set_dir ends it; a turning root keeps it", function()
	local o = BossObj.new({ motions = { [1] = { len = 60 } } })
	BossObj.motion_start(o, 1, 0)
	o.wish_dir = rad(30)
	BossObj.tick(o, 1); check.near(math.deg(o.dir), 11.25, 1e-3)
	BossObj.tick(o, 1); BossObj.tick(o, 1); check.near(math.deg(o.dir), 30, 1e-3)
	o.wish_dir = rad(-90)
	BossObj.set_dir(o, 0, 0, 1)
	BossObj.tick(o, 1); check.near(o.dir, 0, EPS)
	BossObj.set_xyzrot(o, 0, 1, 0); o.wish_dir = 0
	BossObj.tick(o, 1); check.near(o.dir, 1, EPS, "rotation mode: none")
end)

-- ------------------------------------------------------------------ 2 + 4: the frame's order, leaps, no control
-- A small script with one act per case. The leap is shaped like a KH2 leap attack: obj_hop with a chain, wait for the
-- take-off, wait for the top, obj_idle (the hang, range 30), then steer down until he is no longer in the air; the act's
-- land callback plays the landing. W+4 his handle, W+12 a counter.
local S = BdxVM.SCRATCH + 0x380000
local NAMES = { "leap", "count", "stuck", "waiter", "longfall" }
local V = S + 0x200 -- vectors
local function name(i) return S + 32 * (i - 1) end
local function sys(set, n, ...)
	local out = {}
	for _, a in ipairs({ ... }) do out[#out + 1] = type(a) == "table" and a or { "push", a } end
	out[#out + 1] = { "syscall", set, n }
	return out
end
local ME = { "push.d.wp", 4 }
local function flat(...)
	local out = {}
	for _, x in ipairs({ ... }) do
		if type(x) == "table" and type(x[1]) == "table" then for _, y in ipairs(x) do out[#out + 1] = y end else out[#out + 1] = x end
	end
	return out
end
local function slot_is(s) return { ME, { "syscall", 1, 15 }, { "push", s }, { "sub" }, { "seqz" } } end
local function hop(slot, blend, chain) return sys(1, 156, ME, V, { "push.s", 15 }, { "push.s", 0.01 }, slot, { "push.s", blend }, chain) end
local bytes, labels = A.asm(flat(
	"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
	"main", { "ret" },
	-- leap
	"leap", { "pop.sp", 0 }, hop(203, 8, 1),
	"l1", ME, { "syscall", 1, 57 }, { "seqz" }, slot_is(203), { "land" }, { "beqz", "l2" }, { "halt" }, { "b", "l1" },
	"l2", slot_is(203), { "beqz", "l3" }, { "halt" }, { "b", "l2" }, -- (his script waits for the top; the chain ends 203 before)
	"l3", sys(1, 74, ME), sys(1, 12, ME, 204, { "push.s", 0 }),
	"l4", ME, { "syscall", 1, 63 }, { "bnez", "l5" }, { "halt" }, { "b", "l4" },
	"l5", slot_is(204), ME, { "syscall", 1, 60 }, { "land" }, { "beqz", "l6" },
	sys(1, 111, ME, V + 16, { "push.s", 40 }), { "halt" }, { "b", "l5" },
	"l6", slot_is(205), { "beqz", "l7" }, ME, { "syscall", 1, 14 }, { "bnez", "l7" }, { "halt" }, { "b", "l6" }, "l7", { "ret" },
	"land", { "pop.sp", 0 }, sys(1, 74, ME), sys(1, 66, ME), sys(1, 12, ME, 205, { "push.s", 0 }), sys(1, 13, ME, 0, { "push.s", 8 }), { "ret" },
	-- count: how many times the act runs from the start of motion 2 until it sees its end
	"count", { "pop.sp", 0 }, sys(1, 11, ME, 2, { "push.s", 0 }),
	"c1", { "halt" }, { "push.d.wp", 12 }, { "push", 1 }, { "add" }, { "pop.wp", 12 }, ME, { "syscall", 1, 14 }, { "beqz", "c1" }, { "ret" },
	-- stuck: a leap whose motion (2) has no take-off trigger
	"stuck", { "pop.sp", 0 }, hop(2, 0, 0), "s1", ME, { "syscall", 1, 14 }, { "bnez", "s2" }, { "halt" }, { "b", "s1" }, "s2", { "ret" },
	-- waiter: waits (flag 1 clear) for the ground and for control
	"waiter", { "pop.sp", 0 }, { "push", 1 }, { "pop.wp", 12 }, sys(1, 11, ME, 2, { "push.s", 0 }), { "ret" },
	-- longfall: a fall from where he is
	"longfall", { "pop.sp", 0 }, sys(1, 128, ME, { "push.s", 0 }), { "ret" }
), { triggers = { [0] = "init", [1] = "main" }, work = 64 })

local FLOOR = { { 9, 0, -1, {} } }
local function leaps()
	return { [0] = { len = 60, loop_top = 0 }, [2] = { len = 6, loop_top = 6 }, [4] = { len = 38, loop_top = 14 }, [5] = { len = 36, loop_top = 36, rg = FLOOR },
		[10] = { len = 20, loop_top = 20 }, [12] = { len = 20, loop_top = 20 }, [14] = { len = 36, loop_top = 36 }, [15] = { len = 36, loop_top = 36 }, [16] = { len = 28, loop_top = 8 }, [17] = { len = 80, loop_top = 80 },
		[18] = { len = 28, loop_top = 8 }, [19] = { len = 80, loop_top = 80 },
		[203] = { len = 30, loop_top = 16, ft = { { 0, 15, {} } }, rg = { { 9, 0, 16, {} } } },
		[204] = { len = 34, loop_top = 26, rg = { { 30, 0, -1, {} } } }, [205] = { len = 60, loop_top = 60, rg = FLOOR } }
end
local function leaper(opt)
	local def = BossTest.def()
	def.bdx, def.motions, def.motions_exact, def.btl_bits = bytes, leaps(), true, 2
	local at = {}
	for i, p in ipairs(AT) do at[i] = { p[1], p[2], p[3] } end
	local run = BossRun.new({ bytes = bytes, def = def, mode = "story", level = 49, fighters = { 1, 2, 3 }, rng = 7,
		pos = function(id) local p = at[id]; if p then return p[1], p[2], p[3] end end, registry = BdxCall,
		world = Ring.world({ x = 0, y = 0, z = 0, r = opt and opt.r or 2000 }, opt and opt.trace) })
	local o = run.boss
	for i, n in ipairs(NAMES) do
		for k = 1, #n do BossFight.poke8(run.vm, name(i) + k - 1, n:byte(k)) end
		BossFight.poke8(run.vm, name(i) + #n, 0)
	end
	local v = { 0, 350, 0, 1, 0, 1, 0, 1 }
	for i, x in ipairs(v) do BdxVM.poke(run.vm, V + 4 * (i - 1), BdxVM.f2b(x)) end
	o.vm, o.script_obj, o.act_table, o.acts = run.vm, o.handle, 1, {}
	for _, n in ipairs(NAMES) do
		o.acts[n] = { name = n, entry = labels[n], on_end = 0, on_start = 0, prio = 100, flags = n == "waiter" and 0 or 1,
			args = { 0, n == "leap" and labels.land or 0, 0, 0, 0, 0 } }
	end
	BossObj.motion_start(o, 0, 0)
	frames(run, 2)
	return run, o
end
-- frames until pred, at most `most` (nil = never)
local function until_(run, most, pred)
	for f = 1, most do frames(run, 1); if pred() then return f end end
end

check.run("order (EXE): the act sees the end of its motion in the frame it ends: tick, script, mover", function()
	local run, o = leaper()
	BossObj.act_push(o, "count")
	frames(run, 20)
	check.eq(o.act, nil)
	-- started in frame 0 at t 0; then t = 2, 3, 4, 5, 6 = the end
	check.eq(BdxVM.peek(run.vm, BdxVM.WORK + 12), 5)
end)

check.run("a leap: he stays on the floor until the motion's take-off trigger, hangs near the top, dives, lands once", function()
	local run, o = leaper()
	BossObj.act_push(o, "leap")
	local slots, up_at, top, hang = {}, nil, 0, {}
	local len
	for f = 1, 300 do
		frames(run, 1)
		local s = o.motion.slot
		if slots[#slots] ~= s then slots[#slots + 1] = s end
		if o.pos.y < -EPS and not up_at then up_at = { slot = s, t = o.motion.t } end
		top = math.max(top, -o.pos.y)
		if s == 204 and o.motion.t < 26 and o.act == "leap" and not o.hop then hang[#hang + 1] = o.pos.y end
		if not o.act then len = f; break end
	end
	check.eq(table.concat(slots, " "), "203 204 205 0")
	check.eq(up_at.slot, 203); check.near(up_at.t, 15, 1, "off the floor at trigger 0 (GFR 15)")
	check.eq(top > 250 and top <= 351, true, "top " .. top)
	check.near(hang[2], hang[#hang], EPS, "obj_idle ends the hop; range 30 holds him")
	check.eq(o.pos.y, 0); check.eq(o.air, false)
	check.eq(len > 100 and len < 160, true, "length " .. tostring(len))
end)

check.run("a leap whose motion has no take-off trigger: he stays on the floor and the act ends (no hang)", function()
	local run, o = leaper()
	BossObj.act_push(o, "stuck")
	local n = until_(run, 60, function() return o.act == nil end)
	check.eq(n ~= nil, true); check.eq(o.pos.y, 0); check.eq(BossObj.is_air(o), false)
end)

check.run("obj_is_air: an air action, range 3 / 30, range 24 or flying; the rest of the frame a float ends in (EXE)", function()
	local o = BossObj.new({ motions = { [1] = { len = 9 }, [3] = { len = 9, rg = { { 3, 0, -1, {} } } }, [24] = { len = 9, rg = { { 24, 0, -1, {} } } } } })
	BossObj.motion_start(o, 1, 0)
	check.eq(BossObj.is_air(o), false)
	BossObj.motion_start(o, 24, 0); check.eq(BossObj.is_air(o), true); check.eq(BossObj.in_air(o), false)
	BossObj.motion_start(o, 3, 0); check.eq(BossObj.in_air(o), true)
	BossObj.begin(o, 1); BossObj.motion_start(o, 1, 0)
	check.eq(BossObj.in_air(o), true, "obj+0x120 bit 23")
	BossObj.begin(o, 1); check.eq(BossObj.in_air(o), false)
	BossObj.fly(o, 1, 0, 0, 5, 0.9); check.eq(BossObj.is_air(o), true); check.eq(BossObj.in_air(o), false)
end)

check.run("range 9: an act queued in the air starts only when the landing motion is over (EXE)", function()
	local run, o = leaper()
	o.pos.y = -200
	BossObj.act_push(o, "longfall")
	frames(run, 1)
	BossObj.act_push(o, "waiter")
	local early
	local n = until_(run, 200, function()
		if BdxVM.peek(run.vm, BdxVM.WORK + 12) == 1 then return true end
		if o.motion.slot == 5 then early = o.motion.t end
	end)
	check.eq(n ~= nil, true)
	check.near(early, 35, 1, "motion 5 played to its end before it")
	check.eq(o.pos.y, 0)
end)

check.run("obj_jump / obj_flyjump are armed too: y > 0 rises that high from trigger 0 on, sideways by v.w", function()
	for _, call in ipairs({ 55, 168 }) do
		local run, o = leaper()
		for i, x in ipairs({ 1, 50, 0, 6 }) do BdxVM.poke(run.vm, V + 4 * (i - 1), BdxVM.f2b(x)) end
		BdxCall.table(run.ctx)[1][call](run.vm, { o.handle, V, 203, 0, 0 })
		frames(run, 13); check.eq(o.pos.y, 0); check.eq(o.air, false)
		local top = 0
		until_(run, 80, function() top = math.max(top, -o.pos.y); return o.motion.slot == 5 end)
		check.eq(top > 40 and top <= 50.1, true, "top " .. top)
		check.eq(o.pos.x > 50, true, "x " .. o.pos.x)
		check.eq(o.air, false)
	end
end)

check.run("a float that ends inside a fall: he goes on from his height and speed, no jump down (EXE)", function()
	local o = BossObj.new({ motions = { [1] = { len = 60, rg = { { 3, 5, 30, {} } } } }, pos = { 0, -500, 0 } })
	BossObj.motion_start(o, 1, 0)
	BossObj.sysjump(o, 0)
	local y, big = o.pos.y, 0
	for _ = 1, 34 do BossObj.tick(o, 1); big = math.max(big, o.pos.y - y); y = o.pos.y end
	check.eq(big < 5, true, "largest step " .. big)
	check.eq(o.pos.y > -490, true, "falling again")
end)

check.run("the fall speed is capped at 16 cm / GFR (obj+0x138)", function()
	local o = BossObj.new({ motions = { [1] = { len = 60 } }, pos = { 0, -9000, 0 } })
	BossObj.motion_start(o, 1, 0)
	BossObj.sysjump(o, 0)
	for _ = 1, 100 do BossObj.tick(o, 1) end
	check.near(o.moved[2], 16, EPS)
end)

check.run("a hit, the clash's motion and death in the middle of a leap: nothing hangs, he comes down, the acts go on", function()
	for _, at in ipairs({ 5, 18, 24, 40, 60, 75 }) do
		for _, what in ipairs({ "flinch", "motion", "dead" }) do
			local run, o = leaper()
			BossObj.act_push(o, "leap")
			frames(run, at)
			if what == "flinch" then BossRun.hit_boss(run, 1, 1, 0, 3, { ks1 = 0 })
			elseif what == "motion" then BossObj.act_start(o, "count")
			else o.acts.dead = { name = "dead", entry = labels.count, on_end = 0, on_start = 0, prio = 300, flags = 3, args = {} }
				BossObj.act_engine(o, "dead") end
			local n = until_(run, 400, function() return o.act == nil and not BossObj.is_air(o) end)
			check.eq(n ~= nil, true, what .. " at " .. at .. ": act " .. tostring(o.act) .. " slot " .. o.motion.slot .. " y " .. o.pos.y)
			check.eq(o.pos.y, 0, what .. " at " .. at)
		end
	end
end)

-- ------------------------------------------------------------------ 3: the blow, the default push, the air flinch
local FIN = { ks1 = 3, ks2 = 45 } -- the strengths of a ground finisher (up, out)
-- his hurt state: x and height per frame until the landing motion
local function flight(o, run, most)
	local r = { top = 0 }
	for f = 1, most or 200 do
		frames(run, 1)
		r.top = math.max(r.top, -o.pos.y)
		if not o.air then r.n, r.slot = f, o.motion.slot; break end
	end
	return r
end

check.run("a finisher throws him: 16 GFR in the air, about 300 cm along the hit, then slot + 1, then idle (Sora's blow model)", function()
	local Hurt, P = require("kh2sora.core.hurt"), require("kh2sora.core.params")
	for _, c in ipairs({ { front = true, 16 }, { front = false, 18 } }) do
		local run, o = leaper() -- fighter 1 stands 300 cm in front of him (+z)
		if not c.front then BossObj.set_yaw(o, math.pi) end
		BossRun.hit_boss(run, 1, 1, 0, 7, FIN)
		check.eq(o.motion.slot, c[1]); check.eq(o.air, true)
		local r = flight(o, run)
		-- the same numbers as core/hurt.lua's own model, step by step
		local b = Hurt.blow_start(Hurt.blow_speeds(3, 45))
		repeat Hurt.blow_step(b, BossObj.FALL_G, P.fallMax.value) until b.y <= 0
		check.eq(r.n, b.frames, "frames in the air"); check.near(-o.pos.z, b.x, 1e-3, "distance"); check.near(b.x, 300, 5)
		check.eq(r.slot, c[1] + 1); check.eq(o.pos.y, 0); check.eq(o.motion.push[1].slot, 0)
		check.near(math.deg(math.abs(o.dir)), c.front and 0 or 180, 1e-3)
		check.eq(until_(run, 100, function() return o.motion.slot == 0 end) ~= nil, true)
	end
end)

check.run("both strengths 0, or a kind a pattern made: the system's blow (24 up, 40 out)", function()
	local function dist(kind, h)
		local run, o = leaper()
		BossRun.hit_boss(run, 1, 1, 0, kind, h)
		local r = flight(o, run)
		return -o.pos.z, r.top
	end
	local x, top = dist(4, { ks1 = 0, ks2 = 0 })
	local x2 = dist(4, { ks1 = 32767, ks2 = 32767 })
	check.near(x, x2, 1e-6); check.eq(top > 100, true, "top " .. top)
end)

check.run("strength 32767 = the system's push 200 (HitBackSmall), about 190 cm; 125 about 116 cm; 0 none", function()
	for _, c in ipairs({ { 32767, 185, 195 }, { 125, 110, 120 }, { 0, 0, 0 } }) do
		local run, o = leaper()
		BossRun.hit_boss(run, 1, 1, 0, 3, { ks1 = c[1], ks2 = 0 })
		check.eq(BossObj.hurt_slot(o.motion.slot), true); check.eq(o.air, false)
		frames(run, 60)
		check.eq(-o.pos.z >= c[2] and -o.pos.z <= c[3], true, c[1] .. ": " .. -o.pos.z)
	end
end)

check.run("a flinch hit in the air (a leap, a float of range 3): 14 / 15, he hops 50 cm away from the hit and lands on motion 5", function()
	for _, float in ipairs({ false, true }) do
		local run, o = leaper()
		if float then
			o.motions[216] = { len = 60, loop_top = 0, rg = { { 3, 0, -1, {} } } }
			o.pos.y = -300
			BossObj.motion_start(o, 216, 0, 0)
			frames(run, 5)
			check.eq(o.pos.y, -300)
		else BossObj.act_push(o, "leap"); frames(run, 28) end
		local y = o.pos.y
		BossRun.hit_boss(run, 1, 1, 0, 3, { ks1 = 200, ks2 = 0 })
		check.eq(o.motion.slot, 14)
		local top = 0
		local n = until_(run, 200, function() top = math.max(top, y - o.pos.y); return o.motion.slot == (float and 5 or 205) end)
		check.eq(n ~= nil, true, "lands on 5, or on what his act's land callback plays")
		check.near(top, 50, 1.5); check.eq(-o.pos.z > 100, true, "9.6 cm a GFR out: " .. -o.pos.z) -- 200 x 0.048
		check.eq(o.pos.y, 0)
	end
end)

check.run("armour (range 36), immunity and rate byte 0 (kind 0) stop the blow", function()
	local run, o = leaper()
	o.motions[202] = { len = 60, loop_top = 60, rg = { { 36, 0, -1, { 1 } } } }
	local keep = {}; for k = 1, 31 do keep[k] = 255 end; keep[7 + 1] = 0
	o.patn, o.patn_order = { [1] = keep }, { 1 }
	BossObj.motion_start(o, 202, 0, 0)
	BossRun.hit_boss(run, 1, 1, 0, 7, FIN)
	check.eq(o.motion.slot, 202); check.eq(o.air, false)
	BossObj.motion_start(o, 0, 0, 0)
	BossRun.hit_boss(run, 1, 1, 0, 7, { ks1 = 3, ks2 = 45, immune = true })
	check.eq(o.motion.slot, 0); check.eq(o.air, false)
end)

check.run("3 fighters throw him around for a minute: he stays in the ring, always comes down, the acts run again after", function()
	local run, o = leaper({ r = 500 })
	local n = 0
	for f = 1, 3600 do
		frames(run, 1)
		if f % 25 == 0 and o.pos.y > -200 then n = n + 1; BossRun.hit_boss(run, n % 3 + 1, 0, 0, n % 2 == 0 and 7 or 3, n % 4 == 0 and { ks1 = 10, ks2 = 80 } or FIN) end
		local r = math.sqrt(o.pos.x ^ 2 + o.pos.z ^ 2)
		if r > 1270.1 or o.pos.y > 1e-6 then check.eq(r, "in the ring, over the floor") end
	end
	check.eq(until_(run, 300, function() return not o.air and not BossObj.hurt_slot(o.motion.slot) end) ~= nil, true, "slot " .. o.motion.slot .. " air " .. tostring(o.air) .. " y " .. o.pos.y)
	BossObj.act_push(o, "waiter"); frames(run, 40) -- (motion 5 has no control)
	check.eq(BdxVM.peek(run.vm, BdxVM.WORK + 12), 1)
end)

check.run("a blow's karma check belongs to its flight: no break-out in the landing motion that KH2's 16 / 18 never reached", function()
	local run, o = leaper()
	o.motions[16].ft = { { 0x1C, 20, {} } }
	o.acts.revenge = { name = "revenge", entry = labels.count, on_end = 0, on_start = 0, prio = 300, flags = 1, args = {} }
	BossRun.hit_boss(run, 1, 1, 500, 7, FIN)
	for _ = 1, 60 do frames(run, 1); check.eq(o.act, nil) end
end)

-- ------------------------------------------------------------------ fix round 1, I1: ceilings
-- a map line like GMod's: the ground's top at z 0, and one solid from z0 to z1 (u); a start inside a solid hits at once,
-- there, StartSolid
local function roomed(z0, z1)
	return function(ax, ay, az, bx, by, bz)
		if az < 0 or az > z0 and az < z1 then return true, ax, ay, az, 0, 0, 0, true end
		local best, n
		local function plane(h, side) -- side 1: its top, met going down; -1: its underside, going up
			if (az - h) * side >= 0 and (bz - h) * side < 0 then
				local t = (az - h) / (az - bz)
				if not best or t < best then best, n = t, side end
			end
		end
		plane(0, 1); plane(z1, 1); plane(z0, -1)
		if not best then return false end
		return true, ax + (bx - ax) * best, ay + (by - ay) * best, az + (bz - az) * best, 0, 0, n, false
	end
end
local ROOMS = { { "a slab at 128 u", 128, 144 }, { "a thin slab at 100 u", 100, 104 }, { "solid rock from 128 u", 128, 1e5 }, { "rock at 70 u", 70, 1e5 } }
local U = 2.54 -- cm in a unit (core/units.lua)

check.run("I1: under a low ceiling every way up stops below it with his head and comes down on the floor: leap, blow, jumps, fly, root", function()
	local rise = { x = {}, y = {}, z = {}, yaw = {} }
	for g = 0, 60 do rise.x[g], rise.y[g], rise.z[g], rise.yaw[g] = 0, 6 * g, 0, 0 end -- 360 cm up, as his 206
	local ways = {
		leap = function(run, o) BossObj.act_push(o, "leap") end,
		blow = function(run, o) BossRun.hit_boss(run, 1, 1, 0, 4, { ks1 = 0, ks2 = 0 }) end,
		fly = function(run, o) BossObj.motion_start(o, 208, 0); BossObj.fly(o, 0, -1, 0, 20, 1) end,
		root = function(run, o) BossObj.motion_start(o, 206, 0) end,
	}
	for n, call in pairs({ jump = 55, flyjump = 168 }) do
		ways[n] = function(run, o)
			for i, x in ipairs({ 1, 300, 0, 4 }) do BdxVM.poke(run.vm, V + 4 * (i - 1), BdxVM.f2b(x)) end
			BdxCall.table(run.ctx)[1][call](run.vm, { o.handle, V, 203, 0, 0 })
		end
	end
	for _, room in ipairs(ROOMS) do
		local free = math.max(0, room[2] * U - Ring.HEAD)
		for n, go in pairs(ways) do
			local msg = n .. ", " .. room[1]
			local run, o = leaper({ trace = roomed(room[2], room[3]) })
			o.motions[208] = { len = 60, loop_top = 60, rg = { { 24, 0, -1, {} } } }
			o.motions[206] = { len = 60, loop_top = 60, rg = { { 3, 0, -1, {} } }, root = rise }
			go(run, o)
			local top = 0
			for f = 1, 70 do frames(run, 1); top = math.max(top, -o.pos.y) end
			check.eq(top <= free + 0.01, true, msg .. ": top " .. top .. " of " .. free)
			if free > 100 then check.eq(top > 100, true, msg .. ": he does rise: " .. top) end
			if n == "fly" or n == "root" then BossObj.motion_start(o, 4, 0); BossObj.sysjump(o, 0) end -- his script lets go
			local n2 = until_(run, 260, function() return o.act == nil and not BossObj.is_air(o) and not BossObj.hurt_slot(o.motion.slot) end)
			check.eq(n2 ~= nil, true, msg .. ": act " .. tostring(o.act) .. " slot " .. o.motion.slot .. " y " .. o.pos.y)
			check.near(o.pos.y, 0, 0.01, msg .. ": on the floor")
		end
	end
end)

check.run("I1: a jump that meets the ceiling falls at once (sstm CeilingStop), it does not hang there until its curve comes back", function()
	local function air(trace)
		local run, o = leaper({ trace = trace })
		for i, x in ipairs({ 0, 900, 1, 0 }) do BdxVM.poke(run.vm, V + 4 * (i - 1), BdxVM.f2b(x)) end
		BdxCall.table(run.ctx)[1][55](run.vm, { o.handle, V, 203, 0, 0 })
		local up, stuck = 0, 0
		for f = 1, 200 do
			local y = o.pos.y
			frames(run, 1)
			if o.air then up = up + 1; if o.pos.y == y then stuck = stuck + 1 end elseif up > 0 then break end
		end
		return up, stuck
	end
	local free, low = air(nil), nil
	local up, stuck = air(roomed(128, 144))
	check.eq(up < 50 and free > 110, true, "in the air " .. up .. ", without a ceiling " .. free)
	check.eq(stuck <= 8, true, "at the ceiling " .. stuck)
end)

check.run("I1: the fall's curve moves with what stopped him (obj+0xF8, EXE): no jump back to it afterwards", function()
	local o = BossObj.new({ motions = { [1] = { len = 60 } }, pos = { 0, -500, 0 } })
	BossObj.motion_start(o, 1, 0)
	BossObj.sysjump(o, 0)
	local hold = true
	local world = { move = function(b, dx, dy, dz) return b.pos.x + dx, b.pos.y + (hold and 0 or dy), b.pos.z + dz end }
	for _ = 1, 20 do BossObj.tick(o, 1, world) end
	check.eq(o.pos.y, -500)
	hold = false
	local y, big = o.pos.y, 0
	for _ = 1, 4 do BossObj.tick(o, 1, world); big = math.max(big, o.pos.y - y); y = o.pos.y end
	check.eq(big < 13, true, "largest step " .. big) -- g x 22..26 GFR = 9 to 10.6 cm
end)

check.run("fix round 1, M2: a motion a hit starts stands at its start in the next frame (hits run after the update, task 21000); a landing's does not", function()
	local run, o = leaper()
	BossRun.hit_boss(run, 1, 1, 0, 3, { ks1 = 0 })
	check.eq(o.motion.slot, 10)
	frames(run, 1); check.eq(o.motion.t, 0); frames(run, 1); check.eq(o.motion.t, 2)
	BossObj.motion_start(o, 0, 0); o.pos.y = -30; BossObj.sysjump(o, 0)
	until_(run, 40, function() return o.motion.slot == 5 end)
	check.eq(o.motion.t, 0); frames(run, 1); check.eq(o.motion.t, 2) -- started inside the update: EXE clears it at once
end)

check.run("fix round 1, M3: a new leap or fall ends what the last float left behind (EXE: obj+0x120 bits 23 / 24)", function()
	local o = BossObj.new({ motions = { [1] = { len = 60 }, [3] = { len = 60, rg = { { 3, 0, -1, {} } } } }, pos = { 0, -500, 0 } })
	BossObj.motion_start(o, 3, 0)
	BossObj.tick(o, 1)
	BossObj.begin(o, 1); BossObj.motion_start(o, 1, 0)
	o.moved = { 0, 9, 0 }
	BossObj.sysjump(o, 0)
	check.eq(o.was_float, false)
	local t0 = o.fall.t
	BossObj.action_update(o)
	check.eq(o.fall.t, t0, "the fall starts from rest, not from the float's last speed")
end)

-- D-BOSS-47: he has beaten them all (BossRun.leave): what he does ends, nothing new begins, then he stands
check.run("leave: a walk stops into idle, a motion that ends plays to its end first, a flinch keeps its own idle; in the air he lands first", function()
	local M = { [0] = { len = 60, loop_top = 0 }, [1] = { len = 40, loop_top = 0 }, [50] = { len = 30, loop_top = 30 }, [10] = { len = 20, loop_top = 20 } }
	local function go(start)
		local run, o = fight(M)
		frames(run, 3); start(o); frames(run, 5)
		BossRun.leave(run, 2, 10, 0, 20)
		return run, o
	end
	local run, o = go(function(b) BossObj.motion_start(b, 1, 0, 0) end)
	frames(run, 1); check.eq(o.motion.slot, 0, "the walk stops"); check.eq(o.motion.blend0, BossRun.STAND_BLEND)
	run, o = go(function(b) BossObj.motion_start(b, 50, 0, 0) end)
	frames(run, 15); check.eq(o.motion.slot, 50, "not cut"); frames(run, 20); check.eq(o.motion.slot, 0)
	run, o = go(function(b) BossObj.motion_start(b, 10, 0, 0); BossObj.motion_push(b, 0, 0, 0) end)
	frames(run, 8); check.eq(#o.motion.push, 1, "one idle waits, not two"); frames(run, 20); check.eq(o.motion.slot, 0)
	run, o = go(function(b) BossObj.motion_start(b, 1, 0, 0) end)
	run.stands = nil; o.air = true; local real = BossObj.is_air; BossObj.is_air = function() return true end
	frames(run, 5); check.eq(o.motion.slot, 1, "not in the air"); BossObj.is_air = real
end)

check.run("leave: no act begins any more, and the running one goes on; he still aims at the one who fell last, nobody else", function()
	local run, o = fight({ [0] = { len = 60, loop_top = 0 } })
	frames(run, 3)
	o.acts = { x = { name = "x", entry = 0, on_end = 0, on_start = 0, prio = 0, flags = 0, args = {} } }
	for id = 1, 3 do BossRun.out(run, id, "dead") end
	check.eq(BossFight.pick_target(run.fight), nil)
	BossRun.leave(run, 2, 10, 0, 20)
	check.eq(BossObj.act_push(o, "x"), true, "taken, so that his script does not wait for it"); check.eq(#o.act_queue, 0)
	check.eq(BossObj.act_start(o, "x"), true); check.eq(o.act, nil)
	o.act_lock = true; check.eq(BossObj.act_start(o, "x"), false, "a locked act is not ended by it either"); o.act_lock = false
	check.eq(BossFight.pick_target(run.fight), 2); check.eq((BossFight.where(run.fight, 2)), 10); check.eq(BossFight.where(run.fight, 1), nil)
	check.eq(BossFight.state(run.fight), "lost"); check.eq(BossFight.is_in(run.fight, 2), false)
end)

-- Data Axel plan Task 7: frame trigger 7 [a, b] -> his script's trigger 17 with (his handle, a, b) (EXE case 7 -> EXE key 0x11)
local function slowRun(n, ft, code, blend)
	local def, ids = BossTest.def(), {}
	for i = 1, n do ids[i] = i end
	def.bdx = A.asm(code or { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "ret" },
		"cb", { "pop.wp", 20 }, { "pop.wp", 16 }, { "pop.wp", 12 }, { "push.d.wp", 24 }, { "push", 1 }, { "add" }, { "pop.wp", 24 }, -- b, a, his handle; how many
		{ "push.d.wp", 16 }, { "bnez", "one" }, { "push.wp", 0 }, { "push.s", 0.3 }, { "syscall", 1, 107 }, { "ret" },
		"one", { "push.wp", 0 }, { "push.s", 1 }, { "syscall", 1, 107 }, { "ret" } },
		{ triggers = { [0] = "init", [1] = "main", [17] = not code and "cb" or nil }, work = 64 })
	def.motions, def.motions_exact = { [216] = { len = 176, loop_top = 176, ft = ft } }, true
	local run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", fighters = ids, rng = 7, registry = BdxCall, pos = function(id) return 100 * id, 0, 300 end })
	BossObj.motion_start(run.boss, 216, blend or 0, 0)
	return run
end
local SLOW = { { 7, 72, { 0, 5 } }, { 7, 92, { 1 } } }

check.run("the storm's slow part: frame triggers 7 at 72 and 92, speed 0.3 and 1: from GFR 20 to 78 it takes 72 GFR = 1.20 s (FOOTAGE), 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run = slowRun(n, SLOW)
		local o, at20, at78, at92 = run.boss, nil, nil, nil
		for f = 1, 300 do
			BossRun.frame(run)
			if o.motion.ended then break end
			at20 = at20 or o.motion.t >= 20 and f or nil
			at78 = at78 or o.motion.t >= 78 and f or nil
			at92 = at92 or o.motion.t >= 92 and f or nil
		end
		check.eq(at78 - at20, 72, n .. " fighters")
		check.eq(at92 - at78, 47, "slow until 92"); check.eq(o.motion.speed, 1, "then as before")
		local W = BdxVM.WORK
		check.eq(BdxVM.peek(run.vm, W + 24), 2, "each once"); check.eq(BdxVM.peek(run.vm, W + 12), o.handle)
		check.eq(BdxVM.peek(run.vm, W + 16), 1, "a"); check.eq(BdxVM.peek(run.vm, W + 20), 0, "a row without b: 0")
	end
end)

check.run("frame trigger 7: b goes with it; at a blend's end; a boss without trigger 17 plays on; one on frame 0", function()
	local W = BdxVM.WORK
	local run = slowRun(1, { { 7, 3, { 0, 5 } } }, nil, 8)
	for _ = 1, 6 do BossRun.frame(run) end
	check.eq(BdxVM.peek(run.vm, W + 24), 0, "not in the blend")
	for _ = 1, 6 do BossRun.frame(run) end
	check.eq(BdxVM.peek(run.vm, W + 24), 1); check.eq(BdxVM.peek(run.vm, W + 20), 5)
	run = slowRun(1, { { 7, 0, { 1, 9 } } })
	check.eq(BdxVM.peek(run.vm, W + 20), 9, "the motion's first frame: at once")
	run = slowRun(1, SLOW, { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "ret" } })
	for _ = 1, 100 do BossRun.frame(run) end
	check.eq(run.boss.motion.speed, 1); check.eq(run.boss.motion.t > 100, true)
end)

check.run("the slow part is drawn slow: a new record at each change of speed, and none of them starts the motion again", function()
	local BossDraw = require("kh2sora.core.bossdraw")
	local run, rec, l = slowRun(1, SLOW), nil, {}
	for f = 1, 200 do
		BossRun.frame(run)
		if run.boss.motion.ended then break end
		local r = BossDraw.anchor(run.boss.def, rec, BossDraw.now(run.boss), f / 60)
		if r then rec = r; l[#l + 1] = ("%.1f@%.0f"):format(r.speed, r.f0) end
	end
	check.eq(table.concat(l, " "), "1.0@2 0.3@72 1.0@92")
end)
