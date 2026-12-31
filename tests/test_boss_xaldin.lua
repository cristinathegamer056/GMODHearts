-- Data Xaldin (four members plan X1 to X3): core/boss_xaldin.lua, core/xaldin.lua, and what core/bossrun.lua, core/bossobj.lua do for his Jump. Made-up script, motions and numbers (no KH2
-- data); his own whole script runs offline outside git. Boss space: KH cm, y down.
local check = require("lib.check")
local A = require("lib.bdxasm")
local function core(n) return require("kh2sora.core." .. n) end
local BdxVM, BdxCall, BossObj, BossFight, BossRun, BossCmd = core("bdxvm"), core("bdxcall"), core("bossobj"), core("bossfight"), core("bossrun"), core("bosscmd")
local Ring, BossGen, BossPage, Xaldin = core("ring"), core("bossgen"), core("bosspage"), core("xaldin")
for _, g in ipairs({ "math", "obj", "battle", "world", "seph", "org", "mob" }) do core("bdxcall." .. g) end
local W, f2b, b2f = BdxVM.WORK, BdxVM.f2b, BdxVM.b2f
local LEARN, JUMP, STOCK = 649, 647, 40 -- STOCK: the word his script keeps them in, here
local own = require("kh2sora.core.boss_xaldin")

-- init, main; 6 a hit: W32 = the attack's row; 11: Learn = one more in the presser's own block, Jump = one less; 16: W12 + 1, W16 = the object, W20 = the element, W24 = its effect
local function script()
	return A.asm({
		"init", { "pop.wp", 4 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"react", { "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 },
		{ "push", 1 }, { "push", 8 }, { "syscall", 2, 21 }, { "pop.wp", STOCK },
		{ "push.d.sp", 4 }, { "push", JUMP }, { "sub" }, { "bnez", "more" },
		{ "push.d.wp", STOCK }, { "pop.wp", 60 }, { "ret" },
		"more", { "push.d.wp", STOCK }, { "pop.wp", 64 }, { "ret" },
		"fx", { "pop.wp", 16 }, { "pop.wp", 20 }, { "pop.wp", 24 }, { "push.d.wp", 12 }, { "push", 1 }, { "add" }, { "pop.wp", 12 }, { "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [11] = "react", [16] = "fx" }, work = 256 })
end
local function line(n, f) local t = {}; for i = 0, n do t[i] = f(i) end return t end
local ZERO = line(20, function() return 0 end)
-- his halves of the leap, 20 frames each: up 100; a pose; down 200 and 60 ahead, the blow from frame 5 on, the next Jump from 10 on, the wave at 15
local function caps()
	local all = { { 3, 0, -1, {} }, { 27, 0, -1, {} } }
	return {
		[252] = { len = 20, loop_top = 20, name = "a", rg = all, root = { x = ZERO, y = line(20, function(i) return 5 * i end), z = ZERO, yaw = ZERO } },
		[254] = { len = 2, loop_top = 0, name = "c", rg = all },
		[253] = { len = 20, loop_top = 20, name = "b", rg = { all[1], { 27, 0, 12, {} }, { 26, 10, -1, { JUMP } } }, ft = { { 1, 15, { 14 } } },
			root = { x = ZERO, y = line(20, function(i) return -10 * i end), z = line(20, function(i) return 3 * i end), yaw = ZERO },
			blade = { { start = 5, stop = 8, atkp = 581, shapes = { { kind = 3, r = 90, track = { [5] = { 0, -50, 15 }, [6] = { 0, -60, 18 }, [7] = { 0, -70, 21 } } } } },
				{ start = 5, stop = 8, atkp = 162, shapes = { { kind = 3, r = 500, at = { 0, 0, 0 } } } } } },
	}
end
local function mkdef()
	local def = { name = "xaldin", captures = caps(), own_words = { STOCK }, rc_all = { [LEARN] = true, [JUMP] = true }, reactions = { { group = 0, cmd = LEARN, shape = 3, bone = 16384, x = 0, y = 0, z = 0, ph = 0, r = 300, h = 300 } },
		groups0 = 1, tables = { atkp = { [581] = { power = 100, react = 11, flags = 32 }, [162] = { power = 0 }, [582] = { power = 50, react = 11 } },
			cmd = { [JUMP] = { flags = 64, require = JUMP } } },
		fx = { el = { [14] = { total = 60, delay = 1, flags = 7, off = { 0, -20, 0 }, bone = 16384 } } } }
	own.def(def)
	return def
end
local function make(n, o)
	o = o or {}
	local at, ids = {}, {}
	for i = 1, n do ids[i] = i; at[i] = { 100 + 50 * i, 0, 0 } end
	local run = BossRun.new({ bytes = script(), def = mkdef(), mode = "data", level = 99, fighters = ids, rng = 5, dir = o.dir,
		pos = function(id) local p = at[id]; return p[1], p[2], p[3] end, registry = BdxCall, held_step = o.step or function(_, _, _, _, x, y, z) return x, math.min(y, 0), z end,
		lock = o.lock, world = Ring.world({ x = 0, y = 0, z = 0, r = 5000 }) })
	local t = { run = run, at = at, vm = run.vm }
	function t.h(id) return BossFight.handle(run.fight, id) end
	function t.p(id) return run.proxies[t.h(id)] end
	function t.call(set, id, th, ...) return (run.vm.calls[set][id](run.vm, { ... }, th or {}) or {})[1] end
	function t.vec(x, y, z) t.tmp = t.tmp or core("bdxcall.math").alloc(run.vm, 16); for i, v in ipairs({ x, y, z, 1 }) do BdxVM.poke(run.vm, t.tmp + 4 * i - 4, f2b(v)) end return t.tmp end
	function t.read(a) return b2f(BdxVM.peek(run.vm, a)), b2f(BdxVM.peek(run.vm, a + 4)), b2f(BdxVM.peek(run.vm, a + 8)) end
	function t.frame(k) for _ = 1, k or 1 do t.evs = BossRun.frame(run); t.hits = BossRun.capture_hits(run, nil); BossRun.end_frame(run) end end
	function t.capture(id, slot) return t.call(1, 29, nil, run.boss.handle, t.h(id), slot, 0) end
	-- his script's hook: 254 and 253 in one frame, put where he is, sent to x, y, z at once
	function t.over(id, x, y, z)
		t.capture(id, 254)
		local px, py, pz = t.read(t.call(1, 147, nil, t.h(id)))
		t.call(1, 217, nil, t.h(id), t.vec(px, py, pz))
		local dx, dy, dz = x - px, y - py, z - pz
		t.call(1, 111, nil, t.h(id), t.vec(dx, dy, dz), f2b(math.sqrt(dx * dx + dy * dy + dz * dz)))
		t.capture(id, 253); t.call(1, 13, nil, t.h(id), 4, f2b(8))
	end
	return t
end
local function body(t, id) return BossRun.body_at(t.run, id) end

-- ---------------------------------------------------------------- his rows
check.run("behind his own switch, a Data fight alone; his room, his Jumps for everybody", function()
	check.eq(BossGen.FEATURE.xaldin, "kh2sora_feature_xaldin"); check.eq(BossGen.MODES.xaldin.story, nil); check.eq(BossGen.MODES.xaldin.data, true)
	check.eq(BossGen.RING.xaldin, 2685); check.eq(BossGen.STOP.xaldin, 679); check.eq(BossGen.STOP_SELF.xaldin, true); check.eq(BossGen.CAMERA.xaldin, 2904)
	check.eq(BossGen.START.xaldin[1], 400); check.eq(BossGen.START.xaldin[2], -50); check.eq(BossGen.EDGE.xaldin.fighter, 90); check.eq(BossGen.EDGE.xaldin.self, 130)
	check.eq(BossGen.RC_ALL.xaldin[LEARN], true); check.eq(BossGen.BG_ROWS.xaldin[1981], true)
	check.eq(BossGen.stop("xaldin", 1270), 679, "in a host's smaller ring too")
	check.eq(BossGen.def("xaldin", nil), nil, "a build from before him: no fight, no error")
end)
check.run("the menu says how to break the wind; nobody else's page changes", function()
	check.eq(BossPage.tip("xaldin"):find("Learn") ~= nil and BossPage.tip("xaldin"):find("Jump") ~= nil, true); check.eq(BossPage.tip("roxas"), nil); check.eq(BossPage.help("roxas"), BossPage.HELP)
	check.eq(BossPage.help("xaldin"):find("Learn") ~= nil, true)
end)
check.run("his half of Jump: a ball without Power is no blow", function() check.eq(#mkdef().captures[253].blade, 1) end)

-- ---------------------------------------------------------------- Learn and the stock
check.run("Learn is for everybody near a lance; each keeps his own Jumps (1, 4, 8)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = make(n)
		if n > 1 then t.at[n][1] = 2000 end
		t.frame(2)
		for id = 1, n do check.eq((BossCmd.view(t.run.fight, id)), (n == 1 or id < n) and 100 + 50 * id <= 300 and LEARN or 0, n .. ": " .. id) end
		check.eq(BossRun.press(t.run, 1, LEARN, 0), true); check.eq(t.run.fight.used, nil, "he goes on with whom he was after")
		local a = BdxVM.peek(t.vm, W + 64)
		if n >= 4 then
			check.eq(BossRun.press(t.run, 2, LEARN, 0), true)
			local b = BdxVM.peek(t.vm, W + 64)
			check.eq(a ~= 0 and b ~= 0 and a ~= b, true, "two blocks")
			t.frame(1); BossRun.press(t.run, 1, LEARN, 0); check.eq(BdxVM.peek(t.vm, W + 64), a, "and again his own")
		end
	end
end)

-- ---------------------------------------------------------------- the leap
check.run("he goes up, waits at the top as long as the script needs, is over the target in one frame and comes down where the floor is", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = make(n)
		t.run.boss.pos.x = 3000 -- (his body would push whoever lands on him)
		check.eq(t.capture(n, 252) ~= 0, true); t.frame(12)
		local x, y, z = body(t, n)
		check.near(x, 100 + 50 * n, 0.01); check.eq(y < -40, true, "on the way up"); check.near(z, 0, 0.01)
		t.frame(20)
		check.eq(t.p(n).capture, true, "the end of it holds"); check.eq(t.p(n).motion.ended, true); check.near(select(2, body(t, n)), -100, 0.01)
		check.eq(BossRun.untouchable(t.run, n), true)
		t.over(n, 0, -300, 0); t.frame(1)
		x, y, z = body(t, n); check.near(x, 0, 0.5); check.near(y, -300, 0.5); check.near(z, 0, 0.5)
		local h = BossRun.holds(t.run)[n]
		check.eq(h.watch, true, "the camera of Jump looks at him (DATA cmd 647, CmdCamera 3)")
		check.eq(h.slot, 253); check.eq(h.place.walk, false, "a cut, not a way"); check.eq(h.place.fly, true)
		local low = -1e9
		for _ = 1, 18 do t.frame(1); local _, now = body(t, n); low = math.max(low, now) end
		check.near(low, -110, 12, "down by the motion's own way"); check.eq(low <= 0, true)
		t.frame(4); check.eq(t.p(n).capture, false)
		local l = BossRun.left(t.run, n)
		check.eq(l.air, true); check.near(l.y, -100, 1); check.near(l.z, 60, 1)
		for id = 1, n - 1 do check.eq(BossRun.holds(t.run)[id], nil, "nobody else") end
	end
end)
check.run("what the world stops stops him: a low roof, a wall on the way, the floor", function()
	local t = make(1, { step = function(_, _, _, _, x, y, z) return math.max(x, 60), math.max(-150, math.min(y, 0)), z end })
	t.capture(1, 252); t.frame(21); t.over(1, 0, -300, 0); t.frame(1)
	local x, y = body(t, 1); check.near(x, 60, 0.01, "at the wall"); check.near(y, -150, 0.01, "under the roof")
	t.frame(19); check.near(select(2, body(t, 1)), 0, 0.01, "on the floor, not under it")
	local l = make(1, { step = function(_, _, _, _, x, _, z) return x, 0, z end }); l.capture(1, 252); l.frame(15); check.near(select(2, body(l, 1)), 0, 0.01, "no room over him at all")
end)
check.run("the blow is his, where the world has him; a script that dies lets him go", function()
	local t = make(4)
	t.capture(2, 252); t.frame(21); t.over(2, 0, -50, 0)
	local n = 0
	for _ = 1, 10 do t.frame(1); for _, h in ipairs(t.hits) do n = n + 1; check.eq(h.id, 2); check.eq(h.row, 581) end end
	check.eq(n, 1)
	t = make(1); t.capture(1, 252); t.frame(20 + BossObj.LEAP_WAIT + 3); check.eq(t.p(1).capture, false); check.eq(BossRun.left(t.run, 1).air, true)
end)
check.run("hit out of it, out of the fight in it: free, no error, he falls from where he was", function()
	local t = make(4)
	t.capture(1, 252); t.frame(12); local y = select(2, body(t, 1))
	BossRun.let_go(t.run, 1); check.near(BossRun.left(t.run, 1).y, y, 0.01); t.frame(5); check.eq(BossRun.holds(t.run)[1], nil)
	t.capture(2, 252); t.frame(5); BossRun.out(t.run, 2, "dead"); t.frame(40); check.eq(BossRun.holds(t.run)[2], nil); check.eq(BossRun.state(t.run), "on")
end)
check.run("the next Jump out of a Jump only from where the motion says so; free: at once; Learn is never held back", function()
	local t = make(1)
	local function say() t.run.ctx.cmd(0, JUMP, 3, t.h(1)) end
	say(); check.eq(BossRun.press(t.run, 1, JUMP, BossCmd.ATTACK), true)
	t.capture(1, 252); t.frame(5); say(); check.eq(select(2, BossRun.press(t.run, 1, JUMP, BossCmd.ATTACK)), "held")
	check.eq((BossCmd.attack(t.run.fight, 1)), JUMP, "it stays on his screen")
	t.frame(16); t.over(1, 0, -300, 0); t.frame(8); say(); check.eq(select(2, BossRun.press(t.run, 1, JUMP, BossCmd.ATTACK)), "held")
	t.frame(4); say(); check.eq(BossRun.press(t.run, 1, JUMP, BossCmd.ATTACK), true)
	check.eq(Xaldin.refuse(t.run, 1, LEARN), nil)
end)
check.run("the wave of the landing: his script hears of it with that fighter's object and an effect to hang the attack on; it meets him as that fighter's", function()
	local t = make(4)
	t.capture(3, 252); t.frame(21); t.over(3, 0, -220, 0); t.frame(17)
	check.eq(BdxVM.peek(t.vm, W + 12), 1)
	local got = { [BdxVM.peek(t.vm, W + 16)] = true, [BdxVM.peek(t.vm, W + 20)] = true, [BdxVM.peek(t.vm, W + 24)] = true }
	check.eq(got[t.h(3)], true); check.eq(got[14], true)
	local fx; for h, e in pairs(t.run.boss.fx or {}) do if e.id == 14 then fx = h; check.eq(e.pos[2] < 0, true) end end
	check.eq(fx ~= nil and got[fx], true)
	check.eq(BossRun.thrown(t.run), false, "nothing made: nothing thrown")
	-- his script then (OBJ_ANMATR_EFFECT): attack_new for that player, attack_set_effect, attack_set_radius
	local a = t.call(2, 10, { fighter = 3 }, t.h(3), 582, -1, 0)
	t.call(2, 61, nil, a, fx); t.call(2, 11, nil, a, f2b(480), f2b(80))
	t.run.boss.pos.x = 200; t.frame(1)
	check.eq(BossRun.thrown(t.run), true)
	local l = BossRun.thrown_hits(t.run); check.eq(#l, 1); check.eq(l[1].id, 3); check.eq(l[1].row, 582)
	check.eq(#BossRun.hits(t.run), 0, "it hurts none of his friends")
	t.frame(70); check.eq(BossRun.thrown(t.run), false, "over with its effect")
end)

-- ---------------------------------------------------------------- the room turned as the fight lies
check.run("one function turns his room's places: the way to him is the room's -z, and back is back, however the fight lies", function()
	for _, dir in ipairs({ 0, 0.7, math.pi / 2, -2.5, math.pi }) do
		local x, y, z = Xaldin.fight(dir, 0, 0, -400)
		local a, _, c = Ring.turned(dir, 0, 0, 400); check.near(x, a, 1e-6); check.near(z, c, 1e-6); check.near(y, 0, 1e-9)
		x, y, z = Xaldin.fight(dir, 250, -50, 1800)
		a, _, c = Ring.turned(dir, -250, -50, -1800); check.near(x, a, 1e-6); check.near(z, c, 1e-6); check.near(y, -50, 1e-9)
		x, y, z = Xaldin.room(dir, x, y, z); check.near(x, 250, 1e-6); check.near(y, -50, 1e-6); check.near(z, 1800, 1e-6)
	end
end)
check.run("the dragon goes by the room's axes, in its own act and motions only", function()
	local dir = 0.7
	local t = make(1, { dir = dir })
	local o = t.run.boss
	local th = {}
	o.act_th = th
	for slot in pairs(Xaldin.DRAGON) do
		o.motion.slot = slot
		t.call(1, 148, th, o.handle, t.vec(250, -50, 900))
		local x, _, z = Xaldin.fight(dir, 250, -50, 900); check.near(o.pos.x, x, 1e-3); check.near(o.pos.z, z, 1e-3); check.near(o.pos.y, -50, 1e-3)
		local a, b, c = t.read(t.call(1, 147, th, o.handle)); check.near(a, 250, 1e-2); check.near(b, -50, 1e-3); check.near(c, 900, 1e-2)
		t.call(1, 79, th, o.handle, t.vec(0, 0, 1))
		local dx, _, dz = Xaldin.fight(dir, 0, 0, 1); check.near(math.sin(o.dir), dx, 1e-3); check.near(math.cos(o.dir), dz, 1e-3)
		t.call(1, 111, th, o.handle, t.vec(0, 0, -1), f2b(20)); check.near(o.movement.x, -dx, 1e-3); check.near(o.movement.z, -dz, 1e-3)
		t.call(1, 148, {}, o.handle, t.vec(10, 0, 20)); check.near(o.pos.x, 10, 1e-3, "another thread's place is a place of the fight")
	end
	o.motion.slot = 207; t.call(1, 148, th, o.handle, t.vec(10, 0, 20)); check.near(o.pos.x, 10, 1e-3, "and so is one of another motion")
end)
check.run("its wings push everyone they hit along the room, each once; one who jumps is moved by his hold", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = make(n, { dir = 0.7 })
		t.frame(1)
		for id = 1, n do t.run.world.obj(t.h(id)); t.call(1, 89, { fighter = id }, t.h(id), t.vec(0, 0, -1), f2b(60)) end
		local seen, x, _, z = 0, Xaldin.fight(0.7, 0, 0, -60)
		for _, e in ipairs(BossObj.drain(t.run.boss)) do if e[1] == "push" then seen = seen + 1; check.near(e[2], x, 1e-3); check.near(e[4], z, 1e-3); check.eq(e.who, seen) end end
		check.eq(seen, n)
	end
end)
check.run("whom he is locked on to", function()
	local t = make(2, { lock = function(id) if id == 1 then return 10, -90, 20 end end })
	t.frame(1)
	check.eq(t.call(1, 191, nil, t.h(1)) ~= t.call(1, 191, nil, t.h(2)), true)
end)
-- D-BOSS-635: what his act "atk_jump" says in motion 220, each frame: the way to whom he aims at, 10 cm a frame along it, facing it
local function sky(slot, walk)
	local t = make(1)
	t.frame(1)
	local o = t.run.boss
	local th = { fake = true }
	local turns, far, yaw = 0, 0, nil
	t.at[1] = { 303, 0, 4 }
	for i = 1, 240 do
		if walk then t.at[1][1] = t.at[1][1] + walk end
		o.act_th, o.motion.slot = th, slot
		local x, z = t.at[1][1] - o.pos.x, t.at[1][3] - o.pos.z
		local l = math.sqrt(x * x + z * z)
		if l > 0 then x, z = x / l, z / l end
		t.call(1, 111, th, o.handle, t.vec(x, 0, z), f2b(10))
		t.call(1, 79, th, o.handle, t.vec(x, 0, z))
		BossObj.move(o, 1, t.run.world)
		o.act_th = nil
		if yaw and math.cos(o.dir - yaw) < 0 then turns = turns + 1 end
		yaw = o.dir
		if i > 120 then far = math.max(far, math.sqrt((t.at[1][1] - o.pos.x) ^ 2 + (t.at[1][3] - o.pos.z) ^ 2)) end
	end
	return turns, far, o
end
check.run("in the sky he stops over whom he aims at, and does not turn round again and again", function()
	local turns, far = sky(220)
	check.eq(turns, 0); check.near(far, 0, 1)
	local n, d, o = sky(220, 4)
	check.eq(n <= 1, true, "one who walks: " .. n); check.eq(d < 21, true, "he stays over them"); check.near(math.sin(o.dir), 1, 0.05, "and faces the way they go")
	check.eq(sky(219) > 20, true, "his other motions are his script's")
end)

-- ---------------------------------------------------------------- his own script (KH2-derived gen tables, never in git)
local GEN = os.getenv("KH2SORA_XALDIN_GEN")
if not GEN then return print("SKIP REAL (KH2SORA_XALDIN_GEN)") end
local function real(n, seed)
	local def = assert(BossGen.def("xaldin", dofile(GEN)))
	local at, ids = {}, {}
	for i = 1, n do ids[i] = i; at[i] = { 300 * math.sin(i * 2), 0, 300 * math.cos(i * 2) } end
	local run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", level = 99, fighters = ids, rng = seed or 3, dir = 0.7,
		pos = function(id) local p = at[id]; return p[1], p[2], p[3] end, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 2685 / 2.54, stop = 679 / 2.54 }) })
	local t = { run = run, at = at }
	function t.armour() return BdxVM.peek(run.vm, W) end -- DATA his script: W0 = its thread
	function t.frame() BossRun.begin_tick(run); BossRun.frame(run); for _, h in ipairs(BossRun.hits(run)) do BossRun.report_hit(run, h.r, h.id, h) end BossRun.end_frame(run) end
	function t.rate() return BossFight.peek8(run.vm, run.fight.sheet_addr + 0x1AE) end
	function t.hp(v) if v then BdxVM.poke(run.vm, run.fight.sheet_addr, v) end return BdxVM.peek(run.vm, run.fight.sheet_addr) end
	function t.hit(id, row, dmg, react) return BossRun.hit_boss(run, id, dmg or 5, 0, react or 11, { arg = 0, ks1 = 0, ks2 = 0, atkp = row, kills = row ~= nil }) end
	function t.till(f, max) for i = 1, max or 20000 do if f() then return i end t.frame() end error("never") end
	t.till(function() return t.armour() ~= 0 and t.run.boss.motion.slot ~= 203 and not BossObj.check_flag(run.boss, 3) and not run.boss.motion.on[27] end)
	t.frame()
	return t
end
check.run("REAL: the wind takes all but 1 % of every hit and keeps his last HP, the same for 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = real(n)
		check.eq(t.rate(), 1, n .. " fighters")
		t.hit(1, nil, 5, 3); check.eq(t.armour() ~= 0, true, "the Keyblade does not break it")
		t.hp(1000); t.hit(1, nil, 99999, 4); check.eq(t.hp(), 1); check.eq(BossRun.state(t.run), "on")
		t.hp(1000); t.hit(1, 581, 99999); check.eq(t.hp(), 1, "nor does the Jump that breaks it take it")
	end
end)
check.run("REAL: any fighter's Jump breaks it for all, blow or wave; hits count in full from the next frame on", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, row in ipairs({ 581, 582 }) do
			local t = real(n)
			t.hit(n, row); t.frame(); check.eq(t.armour(), 0, n .. " " .. row); check.eq(t.rate(), 100)
		end
	end
end)
check.run("REAL: not while he makes it (203), nor at the start of 214: its pattern takes the Jump's kind away", function()
	local t = real(4)
	t.till(function() return t.run.boss.motion.slot == 203 and t.armour() ~= 0 and t.run.boss.motion.t < 40 and t.run.boss.motion.t > 10 end, 60000)
	local a = t.armour(); t.hit(2, 581); check.eq(t.armour(), a); t.frame(); check.eq(t.armour(), a)
end)
check.run("REAL: a Jump that takes him over a phase line does not end it; the next phase's first act does", function()
	local t = real(1)
	t.hp(math.floor(3400 * 0.75) + 3); t.hit(1, 581, 50)
	local a = t.armour(); check.eq(a ~= 0, true, "still there")
	check.eq(t.till(function() return t.armour() ~= a end, 3000) > 1, true)
end)
check.run("REAL: left alone it is over after 60 s", function()
	local t = real(1)
	t.till(function() return t.run.boss.motion.slot == 203 end, 60000); local a = t.armour()
	t.till(function() return t.armour() ~= a and t.armour() ~= 0 end); a = t.armour()
	BossRun.leave(t.run) -- (he begins nothing more, so nothing makes it anew)
	local n = t.till(function() return t.armour() ~= a or t.rate() ~= 1 end, 4000)
	print("REAL wind: " .. n .. " frames"); check.near(n, 3600, 60)
end)
check.run("REAL: the dragon: every thing he does in it is in the room, however the fight lies", function()
	local t = real(1)
	t.hp(math.floor(3400 * 0.44)); t.hit(1, nil, 5, 4)
	local k = 0
	t.till(function() k = k + 1; if k % 300 == 0 then t.hit(1, 581, 1) end return t.run.boss.motion.slot == 209 end, 60000)
	local o, far = t.run.boss, 0
	while o.motion.slot == 209 do
		local x, _, z = Xaldin.room(0.7, o.pos.x, o.pos.y, o.pos.z)
		far = math.max(far, math.abs(x - 250)); check.eq(math.abs(z) <= 1801, true)
		t.frame()
	end
	print(("REAL dragon: %.1f cm off its line"):format(far)); check.eq(far < 130, true)
end)
check.run("REAL: his Jump: up in the sky over a player who takes one step he turns to them once at most (D-BOSS-635)", function()
	for _, step in ipairs({ 3, 13, 33, 105 }) do
		local t = real(1)
		local o = t.run.boss
		t.till(function() BossObj.act_start(o, "atk_jump"); return o.act == "atk_jump" end)
		t.till(function() return o.motion.slot == 220 end)
		for _ = 1, 10 do t.frame() end
		t.at[1][1] = t.at[1][1] + step
		local n, yaw = 0, o.dir
		while o.motion.slot == 220 do
			t.frame()
			if math.cos(o.dir - yaw) < 0.5 then n = n + 1 end
			yaw = o.dir
		end
		check.eq(n <= 1, true, step .. " cm: " .. n); check.near(o.pos.x, t.at[1][1], 1)
	end
end)
