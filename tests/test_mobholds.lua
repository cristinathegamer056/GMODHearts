-- An ordinary enemy's holds (core/bossrun.lua, core/mobrun.lua, core/mobrc.lua; plan 2026-12-28 more-enemies, "holds"): a command offered inside a hold, a grab that carries the
-- player, the enemy as his weapon, one hold a player over all enemies, who stands still for a duel. Hand-made scripts and numbers, no KH2 data.
local check = require("lib.check")
local BdxCall = require("kh2sora.core.bdxcall")
for _, g in ipairs({ "math", "obj", "battle", "world", "mob" }) do require("kh2sora.core.bdxcall." .. g).install(BdxCall) end
local MobRun, MobGen, MobWorld = require("kh2sora.core.mobrun"), require("kh2sora.core.mobgen"), require("kh2sora.core.mobworld")
local BossTest, BossRun, BossCmd, BossFight = require("kh2sora.core.bosstest"), require("kh2sora.core.bossrun"), require("kh2sora.core.bosscmd"), require("kh2sora.core.bossfight")
local BossObj, BdxVM, MobRc = require("kh2sora.core.bossobj"), require("kh2sora.core.bdxvm"), require("kh2sora.core.mobrc")
local A = require("lib.bdxasm")

-- core/bossobj.lua's side of range 20, where it does not have it yet: o.offer_in = the commands his motion offers now
local tick = BossObj.capture_tick
BossObj.capture_tick = function(o)
	tick(o)
	if not o.capture or o.offer_in then return end
	local f, m = nil, o.motion
	f = math.floor(m.blend > 0 and m.t0_gfr or m.t)
	for _, r in ipairs(m.rg or {}) do if r[1] == 20 and f >= r[2] and (r[3] < 0 or f < r[3]) then rawset(o, "offer_now", r[4]) end end
	o.offer_in, o.offer_now = o.offer_now, nil
end
local inner = BossRun.inner_offers
BossRun.inner_offers = function(run) inner(run); for _, p in pairs(run.proxies) do p.offer_in = nil end end

-- the enemy stands in 201, whose group 5 has command 900 round it. A press n: whoever pressed goes into motion n - 647 (900: 253, 901: 254, 902: 255)
-- grab: he hangs on it in 252 while it plays 203. ride: it hangs on him in 252 while it plays 241
local TURN = 900
local function kind(o)
	o = o or {}
	local def, row = BossTest.mob()
	local s = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"react", { "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 } }
	local function add(l) for _, v in ipairs(l) do s[#s + 1] = v end end
	if o.grab then
		add({ { "push.d.sp", 8 }, { "push.wp", 0 }, { "push", 16386 }, { "push", 1 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 18 },
			{ "push.d.wp", 4 }, { "push", 203 }, { "push.s", 0 }, { "syscall", 1, 11 } })
	elseif o.ride then
		add({ { "push.wp", 0 }, { "push.d.sp", 8 }, { "push", 16386 }, { "push", 1 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 18 },
			{ "push.d.wp", 4 }, { "push", 241 }, { "push.s", 0 }, { "syscall", 1, 11 } })
	end
	add({ { "push.wp", 0 }, { "push.d.sp", 8 } })
	if o.grab or o.ride then add({ { "push", 252 } }) else add({ { "push.d.sp", 4 }, { "push", 647 }, { "sub" } }) end
	add({ { "push.s", 0 }, { "syscall", 1, 29 }, { "drop" }, { "ret" } })
	def.bdx = A.asm(s, { triggers = { [0] = "init", [1] = "main", [11] = "react" }, work = 0x80 })
	local function line(n, x, z) local r = { x = {}, y = {}, z = {}, yaw = {} }; for i = 0, n do r.x[i], r.y[i], r.z[i], r.yaw[i] = x * i / n, 0, z * i / n, 0 end; return r end
	def.motions = { [0] = { len = 100, loop_top = 0 }, [201] = { len = 3000, loop_top = 3000, rg = { { 4, 0, -1, { 5 } } } },
		[203] = { len = 60, loop_top = 60, rg = { { 13, 0, 40, {} } }, root = line(60, 300, 0) },
		[241] = { len = 60, loop_top = 60, rg = {}, hits = { { atkp = 377, start = 0, stop = 56, n = 0, shapes = { { kind = 1, r = 60, at = { 0, 0, 0 } } } } } } }
	def.captures = o.captures or { [252] = { len = 50, loop_top = 50, rg = { { 27, 0, 20, {} }, { 13, 0, -1, {} } }, root = line(50, 360, 0) },
		[253] = { len = 30, loop_top = 30, rg = { { 20, 0, -1, { 901 } }, { 26, 0, -1, { o.names or 0 } } } },
		[254] = { len = 40, loop_top = 40, rg = { { 20, 20, -1, { 902 } } } }, [255] = { len = 20, loop_top = 20 } }
	def.reactions = { { bone = 16384, cmd = o.cmd or TURN, group = 5, shape = 0, r = 250, h = 100, ph = 0, x = 0, y = 0, z = 0 } }
	def.tables.cmd = { [TURN] = { flags = 0 }, [901] = { flags = o.gate and 64 or 0, require = 900 }, [902] = { flags = 0 } }
	def.tables.atkp = def.tables.atkp or {}
	def.tables.atkp[377] = { power = 100, react = 9, type = 1, interval = 16, refself = 2 }
	row.cmds = { [o.cmd or TURN] = "Turn" }
	return MobGen.adopt("hold", def, row)
end
local pos, star, step_of, mobs, no
local function put(ids, x, z, def)
	local m = { x = x, z = z }
	m.mob = MobRun.new({ def = def or kind(), level = 1, ids = ids, rng = 7, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })),
		pos = function(id) local p = pos[id]; if p then return p[1] - x, p[2], p[3] - z end end, star = function(id) return star[id] == true end,
		held_step = function(id, a, b, c, tx, ty, tz) if step_of then return step_of(a, b, c, tx, ty, tz) end return tx, ty, tz end,
		taken = function(id) if no and no[id] then return true end return MobRc.taken(mobs, m, id) end })
	m.run = m.mob.run
	mobs["e" .. x .. "," .. z] = m
	return m
end
local function step(n) for _ = 1, n or 1 do for _, m in pairs(mobs) do MobRun.frame(m.mob); BossRun.end_frame(m.run) end end end
local function new() pos, star, step_of, mobs, no = {}, {}, nil, {}, nil end
local function ids(n) local t = {}; for i = 1, n do t[i] = i end; return t end
local function slot(m, id) local h = BossRun.holds(m.run)[id]; return h and h.slot or 0 end
local function react(m, id, cmd) BdxVM.trigger(m.run.vm, BossRun.KEY_REACTION, { BossFight.handle(m.run.fight, id), cmd or TURN, BossRun.AIM }, BossRun.STEPS) end

for _, n in ipairs({ 1, 4, 8 }) do
	check.run(n .. " players: the next commands inside a hold are the held one's alone, and his press goes on in the same hold", function()
		new()
		for i = 1, n do pos[i] = { 100 * math.cos(i), 0, 100 * math.sin(i) } end
		local m = put(ids(n), 0, 0); step(2)
		local e = next(mobs)
		check.eq(MobRc.press(mobs, 1, e, TURN), true); step(2)
		check.eq(slot(m, 1), 253)
		local o = MobRc.offers(mobs, ids(n))
		check.eq(o[1][2], 901, "offered inside the hold"); check.eq(o[1].held, true)
		for i = 2, n do check.eq(o[i], nil, "a friend has nothing"); check.eq(select(2, MobRc.press(mobs, i, e, 901)), "taken") end
		check.eq(MobRc.press(mobs, 1, e, 901), true); step(2)
		check.eq(slot(m, 1), 254); check.eq(MobRc.offers(mobs, { 1 })[1][2], 0, "not yet: from frame 20 on")
		step(20)
		check.eq(MobRc.offers(mobs, { 1 })[1][2], 902); check.eq(MobRc.press(mobs, 1, e, 902), true); step(2)
		check.eq(slot(m, 1), 255); step(30)
		check.eq(slot(m, 1), 0); check.eq(MobRc.owner(m), nil, "over: free for everybody")
	end)
end

check.run("not pressed: the hold ends with its motion", function()
	new(); pos[1] = { 100, 0, 0 }
	local m = put({ 1 }, 0, 0); step(2)
	MobRc.press(mobs, 1, next(mobs), TURN); step(40)
	check.eq(slot(m, 1), 0)
end)

check.run("a command with KH2's gate (Flags bit 6) only while his motion names the one it needs", function()
	new(); pos[1] = { 100, 0, 0 }
	put({ 1 }, 0, 0, kind({ gate = true })); step(2)
	MobRc.press(mobs, 1, next(mobs), TURN); step(3)
	check.eq(MobRc.offers(mobs, { 1 })[1][2], 0)
	new(); pos[1] = { 100, 0, 0 }
	put({ 1 }, 0, 0, kind({ gate = true, names = 900 })); step(2)
	MobRc.press(mobs, 1, next(mobs), TURN); step(3)
	check.eq(MobRc.offers(mobs, { 1 })[1][2], 901)
end)

check.run("a build without Sora's half: no offer, no error", function()
	new(); pos[1] = { 100, 0, 0 }
	put({ 1 }, 0, 0, kind({ cmd = 35, captures = {} })); step(3)
	check.eq(MobRc.offers(mobs, { 1 })[1], nil)
	new(); pos[1] = { 100, 0, 0 }
	put({ 1 }, 0, 0, kind({ cmd = 35 })); step(3)
	check.eq(MobRc.offers(mobs, { 1 })[1][2], 35)
end)

check.run("the same for every command of the eight later kinds, on the enemy and inside a hold; with those motions there it is offered", function()
	for _, name in ipairs({ "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer" }) do
		for cmd in pairs(MobGen.ROWS[name].cmds) do
			local need = BossCmd.NEEDS[cmd]
			check.eq(need ~= nil, true, name .. " " .. cmd .. ": which motions does it need")
			for lacks = 0, #need do -- (0: all are there)
				new(); pos[1] = { 100, 0, 0 }
				local c = {}
				for i, slot in ipairs(need) do if i ~= lacks then c[slot] = { len = 50, loop_top = 50 } end end
				put({ 1 }, 0, 0, kind({ cmd = cmd, captures = c })); step(3)
				local o = MobRc.offers(mobs, { 1 })[1]
				check.eq(o and o[2], lacks == 0 and cmd or nil, name .. " " .. cmd .. " " .. lacks)
			end
		end
	end
	for _, has in ipairs({ false, true }) do -- (Rising Sun again: offered in 254, begins with 253)
		new(); pos[1] = { 100, 0, 0 }
		local m = put({ 1 }, 0, 0, kind({ captures = { [253] = { len = 30, loop_top = 30, rg = { { 20, 0, -1, { 427 } } } }, [254] = { len = 30, loop_top = 30 } } })); step(2)
		MobRc.press(mobs, 1, next(mobs), TURN); step(1)
		if not has then m.run.captures = {} end
		step(2)
		check.eq(slot(m, 1), 253); check.eq(MobRc.offers(mobs, { 1 })[1][2], has and 427 or 0)
	end
end)

check.run("a motion that turns him to it at its very first frame (Large Body's Guard: 252, frame trigger 15 {360} at 0) does so in the first hold too", function()
	for _, at in ipairs({ { 100, 0 }, { -100, 0 }, { 0, -100 }, { 0, 100 } }) do
		new(); pos[1] = { at[1], 0, at[2] }
		local m = put({ 1 }, 0, 0, kind({ captures = { [253] = { len = 50, loop_top = 50, ft = { { 15, 0, { 360 } } } } } })); step(2)
		check.eq(MobRc.press(mobs, 1, next(mobs), TURN), true); step(1)
		check.eq(slot(m, 1), 253)
		local p = m.run.proxies[BossFight.handle(m.run.fight, 1)]
		local f, d = BossObj.facing(p), math.sqrt(p.pos.x ^ 2 + p.pos.z ^ 2)
		check.near(math.sin(f), -p.pos.x / d, 1e-3, "he looks at it"); check.near(math.cos(f), -p.pos.z / d, 1e-3)
	end
end)

check.run("a turn by range 22 from frame 0 has its first step at the first frame of a hold: Large Body's Full Swing pressed by itself (255, 0 to 12 {15})", function()
	local o = BossObj.new({ motions = { [255] = { len = 50, loop_top = 50, rg = { { 22, 0, 12, { 15 } } } } } })
	o.btl_bits, o.pos.x, o.pos.z = 2, 100, 0
	o.aim = function() if o.capture then return 0, 0 end end
	local was = BossObj.facing(o)
	BossObj.capture(o, 255, 0, 1)
	check.near(math.abs(BossObj.facing(o) - was), math.rad(15) * BossObj.TURN_K, 1e-6)
end)

check.run("Bat Cry: a whole turn by range 22 from frame 0 (252, 0 to 8 {360}) is done at its first frame, also through a blend", function()
	for _, at in ipairs({ { 100, 0 }, { -100, 0 }, { 0, -100 }, { 0, 100 } }) do
		for _, blend in ipairs({ 0, 6 }) do
			local o = BossObj.new({ motions = { [252] = { len = 50, loop_top = 50, rg = { { 22, 0, 8, { 360 } } } } } })
			o.btl_bits, o.pos.x, o.pos.z = 2, at[1], at[2]
			o.aim = function() if o.capture then return 0, 0 end end
			BossObj.capture(o, 252, blend, 1)
			check.near(math.sin(BossObj.facing(o)), -at[1] / 100, 1e-3); check.near(math.cos(BossObj.facing(o)), -at[2] / 100, 1e-3)
		end
	end
end)

check.run("the next command of a hold begins where the root of the last motion has taken him (Kickback 254, 620 cm in 115 frames, then Full Swing 255)", function()
	for _, dir in ipairs({ 0, 1, -2.5 }) do
		new(); pos[1] = { 0, 0, 100 }
		local root = { x = {}, y = {}, z = {}, yaw = {} }
		for i = 0, 40 do root.x[i], root.y[i], root.z[i], root.yaw[i] = 0, 0, 10 * i, 0 end
		local m = put({ 1 }, 0, 0, kind({ captures = { [253] = { len = 40, loop_top = 40, rg = { { 20, 0, -1, { 901 } }, { 27, 0, -1, {} } }, root = root }, [254] = { len = 40, loop_top = 40 } } })); step(2)
		m.run.boss.pos.x = 3000 -- (out of his way)
		MobRc.press(mobs, 1, next(mobs), TURN); step(1)
		local p = m.run.proxies[BossFight.handle(m.run.fight, 1)]
		BossObj.set_yaw(p, dir); p.pinned = true
		step(20)
		local k, x, z = p.motion.t, p.pos.x, p.pos.z
		check.eq(slot(m, 1), 253); check.eq(k > 10, true)
		react(m, 1, 901); step(1)
		check.eq(slot(m, 1), 254)
		local at = BossRun.holds(m.run)[1].place
		check.eq(at ~= nil, true)
		check.near(at.x, x + 10 * k * math.sin(dir), 10.5); check.near(at.z, z + 10 * k * math.cos(dir), 10.5)
	end
end)

check.run("a grab: he stands where it began, not where its own root goes, until its motion lets go; then his motion runs out", function()
	new(); pos[1] = { 60, 0, 40 }
	local m = put({ 1 }, 0, 0, kind({ grab = true })); step(2)
	react(m, 1); step(1)
	local first = BossRun.holds(m.run)[1].place
	local at = { first.x, first.z } -- (within what the bodies had pushed)
	check.near(at[1], 0, 3); check.near(at[2], 0, 3)
	local p = m.run.proxies[BossFight.handle(m.run.fight, 1)]
	check.eq(slot(m, 1), 252); check.eq(p.attach ~= nil, true)
	check.eq(m.run.fight.used, 1, "its player from now on")
	step(20)
	local h = BossRun.holds(m.run)[1]
	check.eq(math.abs(m.run.boss.pos.x) > 50, true, "it goes with its own root")
	check.near(h.place.x, at[1], 1e-6); check.near(h.place.z, at[2], 1e-6)
	step(25)
	check.eq(p.attach, nil, "no range 13 any more"); check.eq(slot(m, 1), 252, "his motion runs on")
	step(20)
	check.eq(slot(m, 1), 0)
	local l = BossRun.left(m.run, 1)
	check.near(math.abs(l.x - at[1]), 360, 1e-6, "where his root took him"); check.near(l.z, at[2], 1e-6); check.eq(l.high, 0)
end)

check.run("a grab at a wall: he stays on this side of it, also when he is let go", function()
	new(); pos[1] = { 60, 0, 0 }
	step_of = function(_, _, _, tx, ty, tz) return math.max(-100, math.min(100, tx)), ty, tz end
	local m = put({ 1 }, 0, 0, kind({ grab = true })); step(2)
	react(m, 1); step(30)
	local h = BossRun.holds(m.run)[1]
	local p = m.run.proxies[BossFight.handle(m.run.fight, 1)]
	local r = p.motion.root
	check.near(math.abs(h.place.x - BossObj.root_at(r, p.motion.t) + h.off.x), 100, 1e-6)
	step(40)
	check.near(math.abs(BossRun.left(m.run, 1).x), 100, 1e-6)
end)

check.run("a grab broken by a hit: he is let go where it has taken him", function()
	new(); pos[1] = { 60, 0, 0 }
	local m = put({ 1 }, 0, 0, kind({ grab = true })); step(2)
	react(m, 1); step(26)
	check.eq(BossRun.let_go(m.run, 1), true)
	check.eq(math.abs(BossRun.left(m.run, 1).x) > 150, true); check.eq(slot(m, 1), 0)
	step(3); check.eq(m.run.fight.used, nil)
end)

-- DATA M_EX930.mset 203: its blow (atkp 88) comes when it has let go, 94 to 100, about 3.8 m from where the grab began. The real player stands still until the hold is over
check.run("a grab's blow meets him where the grab has taken him, not where the real player waits; whoever stands there now is met too", function()
	new(); pos[1], pos[2], pos[3] = { 60, 0, 0 }, { 80, 0, 0 }, { -250, 0, 0 }
	local def = kind({ grab = true })
	def.motions[203].hits = { { atkp = 88, start = 40, stop = 46, n = 0, shapes = { { kind = 1, r = 80, at = { 0, 0, 0 } } } } }
	def.tables.atkp[88] = { power = 200, react = 4, type = 0, interval = 0, refself = 2 }
	local m = put({ 1, 2, 3 }, 0, 0, def); step(2)
	react(m, 1)
	local met, at = {}, nil
	for k = 1, 60 do
		MobRun.frame(m.mob)
		for _, h in ipairs(MobRun.hits(m.mob)) do met[h.id] = (met[h.id] or 0) + 1; at = at or k; BossRun.report_hit(m.run, h.r, h.id, h); if h.id == 1 then BossRun.let_go(m.run, 1) end end
		BossRun.end_frame(m.run)
	end
	check.eq(met[1], 1, "the one it threw"); check.eq(met[2], nil, "one who stands where it began"); check.eq(met[3], 1, "one who stands there")
	check.near(at, 41, 2)
	check.eq(math.abs(BossRun.left(m.run, 1).x) > 280, true, "and from there he flies")
end)

check.run("the one it carries dies or leaves: nobody is held, nothing hangs on it", function()
	new(); pos[1], pos[2] = { 60, 0, 0 }, { 0, 0, 900 }
	local m = put({ 1, 2 }, 0, 0, kind({ grab = true })); step(2)
	react(m, 1); step(10)
	MobRun.players(m.mob, { 2 }); step(1)
	check.eq(slot(m, 1), 0); check.eq(BossRun.holding(m.run), nil)
	check.eq(m.run.proxies[BossFight.handle(m.run.fight, 1)].attach, nil); check.eq(m.run.fight.used, nil)
end)

for _, n in ipairs({ 1, 4, 8 }) do
	check.run(n .. " enemies more: one hold a player", function()
		new(); pos[1] = { 60, 0, 0 }
		local m, o = put({ 1 }, 0, 0, kind({ grab = true })), {}
		for i = 1, n do o[i] = put({ 1 }, 10 * i, 5, kind({ grab = true })) end
		step(2); react(m, 1); step(1)
		for i = 1, n do
			react(o[i], 1); step(1)
			check.eq(slot(o[i], 1), 0)
			local p = o[i].run.world.obj(BossFight.handle(o[i].run.fight, 1))
			check.eq(p.taken, true); check.eq(p.attach, nil)
			check.eq(o[i].run.ctx.star(p.handle), m.run.ctx.star(BossFight.handle(m.run.fight, 1)), "untouchable for all of them alike")
		end
		check.eq(slot(m, 1), 252, "the first keeps him"); check.eq(m.run.world.obj(BossFight.handle(m.run.fight, 1)).taken, nil)
		step(60); react(o[1], 1); step(1)
		check.eq(slot(o[1], 1), 252, "free again: anybody may")
	end)
end

check.run("one who cannot be held (no Sora) is not", function()
	new(); pos[1], no = { 60, 0, 0 }, { true }
	local m = put({ 1 }, 0, 0, kind({ grab = true })); step(2); react(m, 1); step(2)
	check.eq(slot(m, 1), 0); check.eq(m.run.ctx.star(BossFight.handle(m.run.fight, 1)), false, "and can be hit as ever")
end)

check.run("it hangs on the one it holds: his weapon against the others, nobody's blow on a player", function()
	new(); pos[1], pos[2] = { 0, 0, 0 }, { 20, 0, 0 }
	local m = put({ 1, 2 }, 0, 0, kind({ ride = true })); step(2)
	check.eq(BossRun.blade_held(m.run), false)
	react(m, 1); m.run.ent = "itself"
	local balls, got = { { x = 0, y = 0, z = 0, r = 30 } }, {}
	for f = 1, 54 do -- (his motion, and with it the attach, is over at 50)
		MobRun.frame(m.mob)
		check.eq(#MobRun.hits(m.mob), 0, "no player")
		if f == 2 then check.eq(BossRun.blade_held(m.run), true) end
		check.eq(#BossRun.capture_hits(m.run, balls, "itself"), 0)
		for _, h in ipairs(BossRun.capture_hits(m.run, balls, "other")) do got[#got + 1] = f; check.eq(h.id, 1); check.eq(h.row, 377); check.eq(h.ball, 1); check.eq(h.own, true) end
		BossRun.end_frame(m.run)
	end
	check.eq(m.run.boss.attach, nil); check.eq(#got, 4, "every 16 frames"); check.eq(got[2] - got[1], 16)
	BossObj.motion_start(m.run.boss, 201, 0, 0); step(1); check.eq(BossRun.blade_held(m.run), false, "another motion: it is an enemy again")
end)

check.run("a Guard stops its blow: its act's callback hears it first, with the attack that did it; then it staggers", function()
	new(); pos[1] = { 0, 0, 0 }
	local def = kind({ ride = true })
	def.captures = {}
	def.tables.atkp[377].refself, def.tables.atkp[377].refmotion = 0, 140
	def.motions[140] = { len = 50, loop_top = 50 }
	local m = put({ 1 }, 0, 0, def); step(1)
	BossObj.motion_start(m.run.boss, 241, 0, 0); step(1); MobRun.frame(m.mob)
	local r = BossFight.attacks_live(m.run.fight)[1]
	local struck, reflected, heard = BossObj.struck, BossObj.reflected, {}
	BossObj.struck = function() end
	BossObj.reflected = function(o, by)
		if by.other then
			check.eq(by.mine, r.handle)
			local a = m.run.fight.attacks[by.other]
			heard[#heard + 1] = "callback " .. a.atkp_row .. " " .. a.owner_fighter .. " in " .. o.motion.slot
			return true
		end
		heard[#heard + 1] = "stagger " .. by.slot
		return true
	end
	local ok, err = pcall(BossRun.report_block, m.run, r, 1, { interval = 0, by = { id = 1, atkp = 122 } }, "window")
	BossObj.struck, BossObj.reflected = struck, reflected
	check.eq(ok, true, err); check.eq(table.concat(heard, ", "), "callback 122 1 in 241, stagger 140")
	BossRun.end_frame(m.run)
	for _, a in pairs(m.run.fight.attacks) do check.eq(a.atkp_row ~= 122, true, "that attack is over with the frame") end
end)

check.run("a script says that it has dealt with a hit itself: run.hit_done", function()
	new(); pos[1] = { 0, 0, 0 }
	local m = put({ 1 }, 0, 0); step(1)
	MobRun.hit(m.mob, 1, 1, {}); check.eq(m.run.hit_done, false)
end)

check.run("teamwork: one table for a kind, over all enemies; a new one when all of them are gone", function()
	new()
	local a, b, c = put({}, 0, 0), put({}, 1, 0), put({}, 2, 0)
	local t = a.run.ctx.teamwork("knight"); t.n = 3
	check.eq(b.run.ctx.teamwork("knight"), t); check.eq(a.run.ctx.teamwork("raw") ~= t, true)
	MobRun.forget(a.mob); check.eq(c.run.ctx.teamwork("knight"), t)
	MobRun.forget(b.mob); c.mob.gone = true
	check.eq(put({}, 3, 0).run.ctx.teamwork("knight").n, nil)
end)

check.run("the others near a place: nearest first, in its own space, each with a handle of its own", function()
	new()
	local far = BossObj.new({}); local near = BossObj.new({})
	local at = { [far] = { 200, 0, 0 }, [near] = { 50, 0, 10 } }
	local def = kind()
	local mob = MobRun.new({ def = def, level = 1, ids = {}, rng = 1, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })), pos = function() end,
		others = function()
			local l = {}
			for _, o in ipairs({ near, far }) do if at[o] then l[#l + 1] = { key = o, obj = o, place = function() if at[o] then return at[o][1], at[o][2], at[o][3], 1 end end } end end
			return l
		end })
	local l = mob.run.ctx.others(0, 0, 0, 500)
	check.eq(#l, 2); check.eq(l[1].pos.x, 50); check.eq(l[1].handle ~= l[2].handle, true); check.eq(l[1].motion, near.motion)
	check.eq(BdxVM.peek(mob.run.vm, l[1].handle + 4), l[1].handle)
	check.eq(mob.run.ctx.others(0, 0, 0, 500)[1].handle, l[1].handle, "the same one, the same handle")
	at[near][1] = 70; check.eq(mob.run.world.obj(l[1].handle).pos.x, 70, "as it is now")
	check.eq(l[1].pos.x, 70); check.eq(l[1].dir, 1); check.near(l[1].dirv[1], math.sin(1), 1e-9)
	at[near] = nil; check.eq(l[1].left, true); check.eq(mob.run.world.obj(l[1].handle), nil, "gone")
	check.eq(#put({}, 0, 0).run.ctx.others(0, 0, 0, 1e9), 0, "alone: nobody")
end)

check.run("standing still: no frame, no blow, its motion stops; then it goes on from there", function()
	new(); pos[1] = { 0, 0, 0 }
	local m = put({ 1 }, 0, 0); step(5)
	local t, n = m.run.boss.motion.t, m.run.frames
	MobRun.still(m.mob, true); MobRun.still(m.mob, true); step(30)
	check.eq(m.run.boss.motion.t, t); check.eq(m.run.frames, n); check.eq(m.run.boss.motion.speed, 0); check.eq(#MobRun.hits(m.mob), 0)
	MobRun.still(m.mob, false); step(1); check.eq(m.run.boss.motion.speed, 1); check.eq(m.run.boss.motion.t, t + 1)
end)

for _, n in ipairs({ 1, 4, 8 }) do
	check.run("a duel with " .. n .. " players: who stands still", function()
		new(); pos[1] = { 100, 0, 0 }
		for i = 2, n do pos[i] = { 3000 + 100 * i, 0, 0 } end
		local s, mine = put(ids(n), 0, 0), put(ids(n), 150, 0)
		local theirs = n > 1 and put(ids(n), 3000 + 100 * n, 0) or nil
		step(2)
		for _, m in pairs(mobs) do BossFight.pick_target(m.run.fight, 0) end
		for _, v in pairs(MobRc.stills(mobs)) do check.eq(v, false, "no duel") end
		MobRc.press(mobs, 1, "e0,0", TURN); step(1)
		check.eq(BossRun.holding(s.run), 1); s.duel = { id = 1, at = s.run.frames }
		local out = MobRc.stills(mobs)
		check.eq(out["e0,0"], false, "the two of them go on"); check.eq(out["e150,0"], true, "it aims at him alone")
		if theirs then
			check.eq(out["e" .. theirs.x .. ",0"], false, "a friend's fight goes on")
			MobRun.hit(mine.mob, 2, 1, {}); check.eq(MobRc.stills(mobs)["e150,0"], false, "a friend strikes it: it is his now")
		end
		for _ = 1, 100 do step(1); MobRc.stills(mobs) end
		check.eq(s.duel ~= nil, true, "its script has the last word (what follows the hold belongs to it)"); step(MobRc.DUEL_LEFT)
		for _, v in pairs(MobRc.stills(mobs)) do check.eq(v, false, "the hold is over: so is the duel") end
		check.eq(s.duel, nil)
	end)
end

check.run("in a duel nothing hurts either of the two; the lost duel's blow is for him alone", function()
	new(); pos[1], pos[2] = { 0, 0, 0 }, { 10, 0, 0 }
	local m = put({ 1, 2 }, 0, 0); step(2)
	MobRc.press(mobs, 2, next(mobs), TURN); step(1)
	check.eq(BossRun.untouchable(m.run, 2), false)
	BossObj.set_flag(m.run.boss, 8); BossObj.set_flag(m.run.proxies[BossFight.handle(m.run.fight, 2)], 8)
	check.eq(BossRun.untouchable(m.run, 2), true)
	local hp = MobRun.hp(m.mob); MobRun.hit(m.mob, 1, 1, {}); check.eq(MobRun.hp(m.mob), hp)
	step(40); MobRun.hit(m.mob, 1, 1, {}); check.eq(MobRun.hp(m.mob), hp - 1, "over: as ever")
	m.run.fight.attacks[77] = { handle = 77, atkp_row = 618, sub = 0, flags = 0x100, owner = m.run.boss.handle, shape = { pos = { 0, 0, 0 }, r = 450 } }
	local l = MobRun.hits(m.mob)
	check.eq(#l, 1); check.eq(l[1].id, 2)
end)
