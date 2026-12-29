-- Where the lines of the eight kinds of 2026-12-28 meet (plan 2026-12-28 more-enemies, the join of stage 1): what one core gives and another one takes. Hand-made numbers and
-- scripts, no KH2 data. Whole fights of the real scripts: tests/test_mobs2play.lua (with KH2SORA_MOB_GEN).
local check = require("lib.check")
local BdxCall = require("kh2sora.core.bdxcall")
for _, g in ipairs({ "math", "obj", "battle", "world", "seph", "mob" }) do require("kh2sora.core.bdxcall." .. g).install(BdxCall) end
local O, BdxVM, BossRun, BossFx = require("kh2sora.core.bossobj"), require("kh2sora.core.bdxvm"), require("kh2sora.core.bossrun"), require("kh2sora.core.bossfx")
local MobRun, MobGen, MobWorld, MobRows = require("kh2sora.core.mobrun"), require("kh2sora.core.mobgen"), require("kh2sora.core.mobworld"), require("kh2sora.core.mobrows")
local BossFight, BossTest, Battle = require("kh2sora.core.bossfight"), require("kh2sora.core.bosstest"), require("kh2sora.core.bdxcall.battle")
local f2b, peek, poke = BdxVM.f2b, BdxVM.peek, BdxVM.poke

local function row(len) return { len = len, loop_top = 0, rg = {}, ft = {} } end
local REC, REC2 = 0x300, 0x320
local function make(n, change)
	local def, r = BossTest.mob()
	def.motions = { [0] = row(60), [10] = row(30), [11] = row(30), [12] = row(30), [16] = row(8), [17] = row(20), [18] = row(8), [19] = row(20) }
	def.motions_exact, def.btl_bits = true, 2
	if change then change(def, r) end
	MobGen.adopt("test", def, r)
	local ids, t = {}, {}
	for i = 1, n or 1 do ids[i] = i end
	local w = MobWorld.new({ x = 0, y = 0, z = 0 }, nil, nil, nil, r)
	t.m = MobRun.new({ def = def, level = 1, ids = ids, rng = 7, registry = BdxCall, world = w, pos = function(i) return 100 * i, 0, 300 end,
		taken = function(id) return t.taken and t.taken[id] or nil end })
	t.run = t.m.run; t.o, t.vm, t.fight, t.ctx = t.run.boss, t.run.vm, t.run.fight, t.run.ctx
	poke(t.vm, REC + 4, t.o.handle)
	O.begin(t.o, 1, t.ctx.world) -- (it knows that it is an ordinary enemy)
	function t.call(set, id, args) return (BdxCall.get(set, id).fn(t.vm, args, t.ctx, {}) or {})[1] end
	function t.fighter(i) local h = BossFight.handle(t.fight, i); poke(t.vm, REC2 + 4, h); return t.ctx.world.obj(h) end
	return t
end
local function fly(d, r) r.fly = true end
local HIT = { kind = 4, raw = 4, ks1 = 20, ks2 = 40, dir = { 0, 1 } }

check.run("one that flew when it began to hang on another flies on when that is over (EXE keeps action 5 at obj+0x6A8, EXE takes it back), as it was steered", function()
	local t = make(1, fly)
	O.fly(t.o, 0, 0, 1, 10, 0.94); t.o.pos.y = -200
	local p = t.fighter(1); p.capture = true
	t.call(1, 18, { REC, REC2, 16386, 1, 0, 0 })
	check.eq(t.o.flying, nil); check.eq(t.o.attach ~= nil, true)
	p.capture = false
	O.begin(t.o, 1, t.ctx.world) -- (his motion has no range 13)
	check.eq(t.o.attach, nil); check.eq(t.o.flying ~= nil, true); check.eq(t.o.flying.k, 0.94)
	for _ = 1, 30 do O.update(t.o, 1, t.ctx.world) end
	check.eq(t.o.pos.y, -200, "it does not fall")
end)
check.run("the same by the script's own word, and by a hit: a blow then throws it as one that flies", function()
	local t = make(1, fly)
	O.fly(t.o, 0, 0, 1, 10, 0); t.fighter(1)
	t.call(1, 18, { REC, REC2, 16386, 0, 0, 0 })
	O.hurt(t.o, HIT, false)
	check.eq(t.o.attach, nil); check.eq(t.o.flying ~= nil and t.o.flying.stop ~= nil, true); check.eq(t.o.fall, nil)
	O.fly(t.o, 0, 0, 1, 10, 0)
	t.call(1, 18, { REC, REC2, 16386, 0, 0, 0 }); O.detach(t.o)
	check.eq(t.o.flying ~= nil, true)
end)
check.run("one that walks and is off the floor only by a whirl (sv_mobhit.lua says so in o.flying.own) does not fly after it, nor by a blow; one that flew has its own way of flying again", function()
	for _, own in ipairs({ false, 0.94 }) do
		local t = make(1); t.fighter(1)
		O.fly(t.o, 0, 0, 0, 0, 1); t.o.flying.own = own
		t.call(1, 18, { REC, REC2, 16386, 0, 0, 0 }); O.detach(t.o)
		check.eq(t.o.flying and t.o.flying.k, own or nil)
		O.fly(t.o, 0, 0, 0, 0, 1); t.o.flying.own = own
		O.blow(t.o, 0, 1, 10, 10)
		check.eq(t.o.flying and t.o.flying.k, own or nil); check.eq(t.o.blow ~= nil, not own)
	end
end)
check.run("one that stood, and a boss: after it as ever", function()
	local t = make(1); t.fighter(1)
	t.call(1, 18, { REC, REC2, 16386, 0, 0, 0 }); O.detach(t.o)
	check.eq(t.o.flying, nil); check.eq(t.o.attach, nil)
	t.o.mob = nil; t.ctx.world = setmetatable({ mob = false }, { __index = t.ctx.world })
	O.fly(t.o, 0, 0, 1, 10, 0); t.call(1, 18, { REC, REC2, 16386, 0, 0, 0 }); O.detach(t.o)
	check.eq(t.o.flying, nil)
end)

check.run("its guards come from the gen to the body: place, size, group; and only while their group is on", function()
	local t = make(1, function(d)
		d.guards, d.groups0 = { { bone = "b1", x = 0, y = 0, z = 0, r = 95, h = 95, group = 7, kind = 3, atkp = 210 } }, 129
		d.motions[0].guard = {}
		for i = 0, 60 do d.motions[0].guard[3 * i], d.motions[0].guard[3 * i + 1], d.motions[0].guard[3 * i + 2] = 0, 120, 40 end
	end)
	O.motion_start(t.o, 0, 0, 0)
	local g = O.guards(t.o)
	check.eq(#g, 1); check.near(g[1].y, t.o.pos.y - 120, 1e-6); check.eq(g[1].r, 95)
	t.o.shut[7] = true; check.eq(#O.guards(t.o), 0)
end)
check.run("the gen's guards survive BossGen.def", function()
	local G = require("kh2sora.core.bossgen")
	local src = io.open("addon/kh2sora/lua/kh2sora/core/bossgen.lua", "rb"):read("*a")
	check.eq(src:find("guards = type(t.guards)", 1, true) ~= nil, true); check.eq(type(G.def), "function")
end)

check.run("the damage record its script reads has the element, the struck part and the way of the hit; a boss's stays as it was", function()
	local t, seen = make(1), nil
	local real = Battle.damage_rec
	Battle.damage_rec = function(...) seen = { select(7, ...) }; return real(...) end
	MobRun.hit(t.m, 1, 1, { react = 1, element = 3 }, { arg = 2 })
	check.eq(seen[1] ~= nil, true); check.eq(seen[1].elem, 3); check.eq(seen[1].arg, 2)
	check.near(seen[1].dir[1] ^ 2 + seen[1].dir[2] ^ 2, 1, 1e-6); check.eq(seen[1].dir[2] < 0, true, "from him to it")
	MobRun.hit(t.m, 1, 1, { react = 1, element = 1, res_el = 0 }); check.eq(seen[1].elem, 0, "the row's own byte")
	t.run.mob = false
	BossRun.hit_boss(t.run, 1, 1, 0, 1, { arg = 2, elem = 3 }); check.eq(seen[1], nil)
	Battle.damage_rec = real
end)

check.run("a shock wave goes with its effect from frame to frame in the run itself, and ends with it", function()
	local t = make(1)
	local called = 0
	local real = Battle.follow
	Battle.follow = function(fight, o) called = called + 1; check.eq(o, t.o); return real(fight, o) end
	MobRun.frame(t.m); check.eq(called, 1)
	t.run.mob = false; BossRun.frame(t.run); check.eq(called, 1, "a boss has none")
	Battle.follow = real
end)

check.run("nothing hurts it while its script says so (1,91), a player's hit or anything else; then it is hit again", function()
	local t = make(1)
	local hp = MobRun.hp(t.m)
	t.call(1, 91, { REC, f2b(5) })
	check.eq(MobRun.star(t.m), true)
	MobRun.hit(t.m, 1, 3, { react = 1 }); MobRun.hit(t.m, nil, 3)
	check.eq((MobRun.hp(t.m)), hp)
	for _ = 1, 6 do MobRun.frame(t.m) end
	check.eq(MobRun.star(t.m), false)
	MobRun.hit(t.m, 1, 3, { react = 1 }); check.eq((MobRun.hp(t.m)), hp - 3)
end)

check.run("obj_motion_is_capture: a player whom another enemy holds is held", function()
	local t = make(2)
	t.taken = { [2] = true }
	t.fighter(1); check.eq(t.call(1, 101, { REC2 }), 0)
	t.fighter(2); check.eq(t.call(1, 101, { REC2 }), 1)
end)

check.run("friends about a Dusk, a Soldier, a Neoshadow: whom it aims at while it holds one is as before; the later kinds mean the one they hold", function()
	for n, r in pairs(MobRows.ROWS) do check.eq(r.free_aim == true, n == "dusk" or n == "soldier" or n == "neoshadow", n) end
	for _, free in ipairs({ true, false }) do
		local t = make(2, function(_, r) r.free_aim = free or nil end)
		t.run.held = nil
		local p = t.fighter(2); p.capture, p.capture_slot, p.capture_n = true, 0, 1
		t.fight.captured = p.handle
		MobRun.frame(t.m)
		check.eq(t.fight.used, not free and p.capture and 2 or nil)
	end
end)

check.run("rows: the Creeper's and the Knight's acts wait in range 21; who flies has KH2's ball against walls and roofs", function()
	for n, r in pairs(MobRows.ROWS) do
		check.eq(r.waits == true, n == "creeper" or n == "knight", n)
		if r.fly then check.eq(r.wall[1] .. " " .. r.wall[2], "90 115", n) end
	end
end)
