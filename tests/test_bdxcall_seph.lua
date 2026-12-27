-- The engine calls only Sephiroth's script names (core/bdxcall/seph.lua), and his attacks against the map (core/bossrun.lua attack_map). Made-up scripts (tests/lib/seph_fix.lua).
local check = require("lib.check")
local F = require("lib.seph_fix")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
local BossRun, BossFight, BossObj, BossGen, Ring = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossgen"), require("kh2sora.core.ring")
local W, f2b = F.W, BdxVM.f2b
local V, REC = W + 300, W + 400
local function atk(row, flags) return { power = 25, react = 4, flags = flags or 0, refself = 2, type = 1, sub = 0, subs = {} } end

check.run("each of the calls is there, with where it comes from", function()
	for _, c in ipairs({ { 1, 95 }, { 1, 179 }, { 1, 180 }, { 1, 248 }, { 1, 309 }, { 1, 353 }, { 2, 15 }, { 2, 42 }, { 2, 67 } }) do
		local r = BdxCall.get(c[1], c[2])
		check.eq(r ~= nil, true, c[1] .. "," .. c[2])
		check.eq(r.tag:find(check.EXE) ~= nil, true, r.tag)
	end
end)

check.run("sysobj_is_player: every fighter, also one who is out; nobody else", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at = {}; for i = 1, n do at[i] = { 300 * i, 0 } end
		local t = F.run({}, { at = at })
		for id = 1, n do check.eq(F.call(t, 1, 309, { t.h(id) }), 1) end
		BossRun.out(t.run, n, "dead"); check.eq(F.call(t, 1, 309, { t.h(n) }), 1, "KH2 asks what he is")
		check.eq(F.call(t, 1, 309, { t.boss.handle }), 0); check.eq(F.call(t, 1, 309, { 0 }), 0)
	end
end)

check.run("out of the hold into a jump, MP Charge: an event with whose; the motions to fall and land with are kept until he is held again", function()
	local t = F.run({}, { at = { { 300, 0 }, { 0, 300 } }, edit = function(d) d.captures[254] = { len = 20, loop_top = 20 } end })
	F.rec(t, REC, t.h(2))
	F.call(t, 1, 58, { REC, F.vec(t, V, 0, 0, 0), 0 }) -- obj_fly
	check.eq(F.call(t, 1, 60, { REC }), 1, "he flies")
	F.call(t, 1, 95, { REC }); F.call(t, 1, 179, { REC, 4 }); F.call(t, 1, 180, { REC, 5 }); F.call(t, 1, 353, { REC, f2b(1) })
	check.eq(F.call(t, 1, 60, { REC }), 0, "from now on the glue says whether he is in the air")
	local p = t.run.world.obj(t.h(2))
	check.eq(p.fall_slot, 4); check.eq(p.land_slot, 5)
	t.step(1)
	local a, b = t.ev("fly_to_jump")[1], t.ev("mpdrive")[1]
	check.eq(a[2], 2); check.eq(b[2], 2); check.eq(b[3], 1)
	F.call(t, 1, 29, { W, REC, 254, 0 }); check.eq(p.fall_slot, nil); check.eq(p.land_slot, nil)
	t.evs = {}
	F.rec(t, REC, t.boss.handle); F.call(t, 1, 95, { REC }); F.call(t, 1, 353, { REC, f2b(1) }); F.rec(t, REC, 0); F.call(t, 1, 95, { REC }); t.step(1)
	check.eq(#t.ev("fly_to_jump") + #t.ev("mpdrive"), 0, "nobody's")
end)

check.run("a random place round a point between two heights: h is taken off y (y down: -100 = 1 m lower), KH2's own dice, only where the way is clear", function()
	local t = F.run({}, {})
	local seen = {}
	for _ = 1, 40 do
		local a = F.call(t, 1, 248, { F.vec(t, V, 100, -300, 50), f2b(200), f2b(300), f2b(-100), f2b(-100) })
		local x, y, z = F.get(t, a)
		local d = math.sqrt((x - 100) ^ 2 + (z - 50) ^ 2)
		check.eq(d >= 199.9 and d <= 300.1, true, d); check.near(y, -200, 1e-3)
		seen[math.floor(math.deg(math.atan2(x - 100, z - 50)) / 45)] = true
	end
	local n = 0; for _ in pairs(seen) do n = n + 1 end
	check.eq(n, 8, "all round")
	local lo, hi = 1e9, -1e9
	for _ = 1, 60 do local _, y = F.get(t, F.call(t, 1, 248, { F.vec(t, V, 0, 0, 0), f2b(200), f2b(300), f2b(100), f2b(400) })); lo, hi = math.min(lo, y), math.max(hi, y) end
	check.eq(lo >= -400 and hi <= -100 and hi - lo > 200, true, lo .. " " .. hi)
	-- walls on one side: never there; everywhere: the point itself
	t = F.run({}, { world = { line = function(a, b) return b.x > 0 end } })
	for _ = 1, 30 do check.eq((F.get(t, F.call(t, 1, 248, { F.vec(t, V, 0, 0, 0), f2b(200), f2b(300), 0, 0 }))) <= 1e-3, true) end
	t = F.run({}, { world = { line = function() return true end } })
	local x, y, z = F.get(t, F.call(t, 1, 248, { F.vec(t, V, 7, -8, 9), f2b(200), f2b(300), 0, 0 }))
	check.eq(x, 7); check.eq(y, -8); check.eq(z, 9)
end)

check.run("a new number for the hits of one group: one up each time, from 0x100 again after 0x10000000; each fight has its own", function()
	local t = F.run({}, {})
	local a = F.call(t, 2, 67, {})
	check.eq(F.call(t, 2, 67, {}), a + 1); check.eq(a > 255, true, "never a row's own group")
	t.fight.combo_group = 0x10000000; check.eq(F.call(t, 2, 67, {}), 0x100)
	check.eq(F.call(F.run({}, {}), 2, 67, {}), a)
end)

check.run("damage_exec_reaction: the reaction counts as done (EXE returns at once), so the act the script starts is not cut by a flinch; the HP is off all the same", function()
	for _, done in ipairs({ false, true }) do
		local t = F.run({}, { triggers = { [6] = "hurt" }, more = { "hurt", { "pop.sp", 0 }, { "push.d.sp", 0 }, { "syscall", 2, done and 15 or 8 }, { done and "halt" or "drop" }, { "ret" } },
			edit = function(d) for _, s in ipairs({ 10, 11, 12, 13 }) do d.motions[s] = { len = 30, loop_top = 30 } end end })
		t.step(3); check.eq(BossRun.hit_boss(t.run, 1, 10, 0, 3, {}), true)
		check.eq(BdxVM.peek(t.vm, t.fight.sheet_addr), 990)
		check.eq(BossObj.hurt_slot(t.boss.motion.slot), not done, done and "no flinch" or "a flinch")
	end
end)

-- a ball that starts at (x, y, z) and goes (dx, dy, dz) a GFR; W + 64 = 1 when it met the map, W + 80 .. = where
local function falling(row, x, y, z, dx, dy, dz)
	return { { "push.s", x }, { "pop.wp", 16 }, { "push.s", y }, { "pop.wp", 20 }, { "push.s", z }, { "pop.wp", 24 }, { "push.s", 1 }, { "pop.wp", 28 },
		{ "push.wp", 0 }, { "push", row }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 60 }, { "push.d.wp", 60 }, { "push.s", 100 }, { "push.s", 0 }, { "syscall", 2, 11 },
		"fall", { "push.d.wp", 60 }, { "syscall", 2, 29 }, { "bnez", "met" }, { "push.d.wp", 60 }, { "push.wp", 16 }, { "syscall", 2, 12 },
		{ "push.d.wp", 16 }, { "push.s", dx }, { "add.s" }, { "pop.wp", 16 }, { "push.d.wp", 20 }, { "push.s", dy }, { "add.s" }, { "pop.wp", 20 }, { "push.d.wp", 24 }, { "push.s", dz }, { "add.s" }, { "pop.wp", 24 },
		{ "halt" }, { "b", "fall" },
		"met", { "push", 1 }, { "pop.wp", 64 }, { "push.d.wp", 60 }, { "syscall", 2, 42 }, { "memcpy.wp", 16, 80 }, { "push.d.wp", 60 }, { "syscall", 2, 13 } }
end
local function meteor(row, y, dy, o)
	o = o or {}
	o.edit = function(d) d.tables.atkp[row] = atk(row, o.flags or 1); d.bg_rows = { [1635] = true } end
	o.at = { { 5000, 0 } }
	local t = F.run(falling(row, 200, y, 100, 3, dy, 0), o)
	local n = 0
	while t.word(64) == 0 and n < 200 do t.step(1); n = n + 1 end
	return t, n
end

check.run("a meteor of 30 to 80 cm a GFR bursts on the floor, at y 0, and never goes through; the frame after", function()
	for _, dy in ipairs({ 30, 37, 55, 80 }) do
		local t, n = meteor(1635, -1234, dy)
		check.eq(t.word(64), 1, "burst"); check.near(t.fl(84), 0, 1e-3); check.near(t.fl(80), 200 + 3 * 1234 / dy, 1e-2); check.near(t.fl(88), 100, 1e-3)
		check.eq(n, math.ceil(1234 / dy) + 1)
		check.eq(#t.log, 0, t.log[1])
	end
end)

check.run("under a roof 4 m up it bursts at the roof; slower than 2 cm a GFR nothing is asked (EXE flag 4)", function()
	local function roof(a, b, y) if a.y < y and b.y >= y then local k = (y - a.y) / (b.y - a.y); return true, { x = a.x + (b.x - a.x) * k, y = y, z = a.z + (b.z - a.z) * k }, { x = 0, y = -1, z = 0 } end return false end
	local t = meteor(1635, -1234, 40, { world = { line = function(a, b) return roof(a, b, -400) end } })
	check.eq(t.word(64), 1); check.near(t.fl(84), -400, 1e-3)
	local asked = 0
	t = meteor(1635, -1234, 1, { world = { line = function() asked = asked + 1 return false end } })
	check.eq(asked, 201 - 1, "(3 cm sideways: asked)")
end)

check.run("asked only for the rows named for him, and only a row whose Flags have bit 0", function()
	check.eq(BossGen.BG_ROWS.sephiroth[1635], true); check.eq(BossGen.BG_ROWS.roxas, nil); check.eq(BossGen.BG_ROWS.axel, nil)
	check.eq(meteor(1637, -300, 40).word(64), 0); check.eq(meteor(1635, -300, 40, { flags = 0 }).word(64), 0)
end)

check.run("a target on a fighter is 70 cm over his feet for this boss (DATA P_EX100.mdlx collision row 3), at his feet for the others, as before", function()
	for _, up in ipairs({ BossGen.AIM_UP.sephiroth, false }) do
		local t = F.run({}, { at = { { 300, 40, -5 } }, edit = function(d) d.aim_up = up or nil end })
		F.call(t, 1, 160, { W + 200, F.rec(t, REC, t.h(1)) })
		local x, y, z = F.get(t, F.call(t, 1, 120, { W + 200 }))
		check.eq(x, 300); check.eq(z, 40); check.eq(y, up and -75 or -5)
	end
	check.eq(BossGen.AIM_UP.roxas, nil); check.eq(BossGen.AIM_UP.axel, nil)
end)

-- DATA N_HB630.mset 252 and 253, entry "0011": the Keyblade's own half guards all through (atkp 1719); EXE: a spark on its ball, on the blow's side
check.run("a blow on one who parries: where it meets the ball round his Keyblade; out of the window, let go, or a motion without that half: nothing", function()
	local track = {}; for f = 0, 20 do track[f] = { 10, 90, 40 } end -- his own frame: 10 to his left, 90 up, 40 ahead
	local t = F.run({}, { at = { { 300, 0 }, { 0, 300 } }, edit = function(d)
		d.captures[253] = { len = 20, loop_top = 20, key = { guard = { { start = 0, stop = 5, atkp = 1719, shapes = { { kind = 3, r = 130, track = track } } } } } }
		d.captures[254] = { len = 20, loop_top = 20 }
	end })
	check.eq(BossRun.parry(t.run, 2, { 0, -90, 0 }), nil, "not held")
	F.rec(t, REC, t.h(2)); F.call(t, 1, 29, { W, REC, 253, 0 })
	local p = t.run.world.obj(t.h(2))
	local sn, cs = math.sin(BossObj.facing(p)), math.cos(BossObj.facing(p))
	local c = { p.pos.x + 40 * sn - 10 * cs, p.pos.y - 90, p.pos.z + 40 * cs + 10 * sn }
	local q = BossRun.parry(t.run, 2, { c[1], c[2], c[3] + 500 })
	check.near(q[1], c[1], 1e-6); check.near(q[2], c[2], 1e-6); check.near(q[3], c[3] + 130, 1e-6)
	q = BossRun.parry(t.run, 2, { c[1] - 3, c[2] + 4, c[3] })
	check.near(q[1], c[1] - 78, 1e-6); check.near(q[2], c[2] + 104, 1e-6, "from inside it too")
	check.eq(BossRun.parry(t.run, 2, nil), nil); check.eq(BossRun.parry(t.run, 1, c), nil, "the other one is not held")
	t.step(7); check.eq(BossRun.parry(t.run, 2, c), nil, "his guard is over")
	F.call(t, 1, 29, { W, REC, 254, 0 }); check.eq(BossRun.parry(t.run, 2, c), nil)
end)
