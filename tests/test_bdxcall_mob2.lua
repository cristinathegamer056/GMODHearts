-- The engine calls that the second eight enemies bring (core/bdxcall/mob.lua, battle.lua, obj.lua) and what several machines share. A made-up script (core/bosstest.lua) and made-up
-- numbers, no KH2 data. Their real scripts, only with KH2SORA_MOB_KITS = a folder with <kind>.lua as tools/bdx_mobtrace.lua takes them (SKIP without it).
local check = require("lib.check")
local BdxVM, BdxCall, BdxMath = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall"), require("kh2sora.core.bdxcall.math")
for _, g in ipairs({ "math", "obj", "battle", "world", "seph", "mob" }) do require("kh2sora.core.bdxcall." .. g).install(BdxCall) end
local Battle = require("kh2sora.core.bdxcall.battle")
local MobRun, MobGen, MobWorld, MobRows = require("kh2sora.core.mobrun"), require("kh2sora.core.mobgen"), require("kh2sora.core.mobworld"), require("kh2sora.core.mobrows")
local BossTest, BossFight, BossObj, BossFx = require("kh2sora.core.bosstest"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossfx")
local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke
local def, row = BossTest.mob()
MobGen.adopt("test", def, row)
MobRows.ROWS.test, MobRows.ROWS.test2 = row, { sheet = 2 } -- (a kind is known by its sheet)
local REC, REC2, V, V2, NAME, S = 0x300, 0x320, 0x340, 0x360, 0x380, 0x400 -- script memory

local function make(n, world)
	local at, ids = {}, {}
	for i = 1, n do at[i] = { 100 * i, 0, 0 }; ids[i] = i end
	local m = MobRun.new({ def = def, level = 1, ids = ids, rng = 7, registry = BdxCall, world = world or (MobWorld.new({ x = 0, y = 0, z = 0 })),
		pos = function(id) local p = at[id]; if p then return p[1], p[2], p[3] end end })
	local t = { m = m, vm = m.run.vm, o = m.run.boss, fight = m.run.fight, ctx = m.run.ctx, at = at }
	poke(t.vm, REC + 4, t.o.handle)
	t.o.def.motions_exact = true
	function t.call(set, id, args, th) return (BdxCall.get(set, id).fn(t.vm, args, t.ctx, th or {}) or {})[1] end
	function t.vec(x, y, z, w, a) a = a or V; for i, v in ipairs({ x, y, z, w or 1 }) do poke(t.vm, a + 4 * i - 4, f2b(v)) end return a end
	function t.get(a) return b2f(peek(t.vm, a)), b2f(peek(t.vm, a + 4)), b2f(peek(t.vm, a + 8)) end
	function t.ev(kind) local out = {}; for _, e in ipairs(t.o.events) do if e[1] == kind then out[#out + 1] = e end end return out end
	function t.fighter(i, a) local h = BossFight.handle(t.fight, i); poke(t.vm, (a or REC2) + 4, h); return h, t.ctx.world.obj(h) end
	function t.after() for _, fn in ipairs(t.vm.after or {}) do fn(t.vm) end end -- the end of the slice the calls came in
	function t.boss() t.ctx.world = setmetatable({ mob = false }, { __index = t.ctx.world }) end -- as if it were one
	t.o.events = {}
	return t
end
local function str(t, s)
	s = s .. ("\0"):rep(8 - #s % 4)
	for i = 0, #s - 4, 4 do local a, b, c, d = s:byte(i + 1, i + 4); poke(t.vm, NAME + i, a + 256 * b + 65536 * c + 16777216 * d) end
	return NAME
end

check.run("each of the calls is there, with where it comes from", function()
	for _, c in ipairs({ { 0, 60 }, { 1, 24 }, { 1, 59 }, { 1, 91 }, { 1, 97 }, { 1, 99 }, { 1, 124 }, { 1, 129 }, { 1, 130 }, { 1, 161 }, { 1, 165 }, { 1, 167 }, { 1, 191 }, { 1, 213 }, { 1, 324 },
		{ 2, 1 }, { 2, 2 }, { 2, 3 }, { 2, 24 }, { 2, 61 }, { 2, 64 }, { 2, 85 }, { 6, 3 }, { 6, 4 }, { 6, 5 }, { 6, 8 }, { 6, 24 }, { 6, 46 }, { 6, 47 } }) do
		local r = BdxCall.get(c[1], c[2])
		check.eq(r ~= nil and r.tag:find(check.EXE) ~= nil, true, c[1] .. "," .. c[2])
	end
end)

check.run("a kind that flies for good says so, by its row; another kind and a boss do not", function()
	local t = make(1)
	check.eq(t.call(1, 124, { REC }), 0)
	row.fly = true
	check.eq(t.call(1, 124, { REC }), 1)
	t.fighter(1); check.eq(t.call(1, 124, { REC2 }), 0, "a player")
	t.boss(); check.eq(t.call(1, 124, { REC }), 0, "a boss")
	row.fly = nil
end)

check.run("the part number: by the kind's sheet", function()
	local t = make(1)
	check.eq(t.call(1, 213, { REC }), 0)
	for sheet, part in pairs({ [56] = 1006, [81] = 1039 }) do
		row.sheet, t.fight.sheet_row = sheet, sheet; check.eq(t.call(1, 213, { REC }), part)
	end
	row.sheet = 1
end)

check.run("is_fly: its fly action, or range 24 of its motion", function()
	local t = make(1)
	check.eq(t.call(1, 59, { REC }), 0)
	t.o.flying = { k = 0, vy = 0 }; check.eq(t.call(1, 59, { REC }), 1)
	t.o.flying = nil; t.o.motion.on[24] = true; check.eq(t.call(1, 59, { REC }), 1)
	check.eq(t.call(1, 59, { 0 }), 0)
end)

check.run("float_height: how far over the floor, below 0; no floor: 0", function()
	local w = MobWorld.new({ x = 0, y = 0, z = 0 })
	local t = make(1, w)
	t.o.pos.y = -120
	check.near(b2f(t.call(1, 99, { REC })), -120, 1e-3)
	t.o.pos.y = 0; check.eq(b2f(t.call(1, 99, { REC })), 0)
	w.ground = function() end; t.o.pos.y = -50; check.eq(b2f(t.call(1, 99, { REC })), 0)
end)

check.run("star: an enemy's own by its clock; a player's is told to the glue", function()
	local t = make(4)
	t.o.clock = 100
	t.call(1, 91, { REC, f2b(30) })
	check.eq(t.call(1, 225, { REC }), 1)
	t.o.clock = 129; check.eq(t.call(1, 225, { REC }), 1)
	t.o.clock = 130; check.eq(t.call(1, 225, { REC }), 0)
	t.call(1, 91, { REC, f2b(30) }); t.call(1, 91, { REC, f2b(0) }); check.eq(t.call(1, 225, { REC }), 0, "0 ends it")
	t.fighter(3); t.call(1, 91, { REC2, f2b(12) })
	check.eq(t.ev("star")[1][2], 12); check.eq(t.ev("star")[1].id, 3)
end)

check.run("spec: the turn the script writes there counts from the end of its slice on", function()
	local t = make(1)
	local at = t.call(1, 97, { REC })
	check.near(b2f(peek(t.vm, at)), 2, 0); check.near(b2f(peek(t.vm, at + 4)), 8, 0); check.near(b2f(peek(t.vm, at + 8)), 160, 0); check.near(b2f(peek(t.vm, at + 16)), 16, 0)
	check.near(b2f(peek(t.vm, at + 12)), BossObj.DEFAULT_TURN, 1e-6)
	t.after(); check.near(t.o.turn_speed, BossObj.DEFAULT_TURN, 1e-6, "nothing written: as it was")
	poke(t.vm, at + 12, f2b(0.05)); t.after()
	check.near(t.o.turn_speed, 0.05, 1e-6)
	t.o.turn_speed = 0.1; t.after(); check.near(t.o.turn_speed, 0.1, 1e-6, "once")
	check.eq(t.call(1, 97, { REC }), at); check.near(b2f(peek(t.vm, at + 12)), 0.1, 1e-6)
	check.eq(t.call(1, 97, { 0 }) ~= 0, true, "nobody's: somewhere harmless")
end)

check.run("blow: off along the vector at its w, up at its y, without a motion", function()
	local t = make(1)
	local n = t.o.motion.n
	t.call(1, 129, { REC, t.vec(3, 100, 4, 10) })
	check.near(t.o.vel[1], 6, 1e-5); check.near(t.o.vel[2], 8, 1e-5); check.eq(t.o.blow ~= nil, true); check.eq(t.o.motion.n, n)
	t.call(1, 129, { REC, t.vec(0, 100, 0, 10) }); check.eq(t.o.vel[1], 0, "straight up"); check.eq(t.o.vel[2], 0)
end)

check.run("cmp: 0 = the same one", function()
	local t = make(2)
	check.eq(t.call(1, 130, { REC, REC }), 0)
	t.fighter(1); check.eq(t.call(1, 130, { REC, REC2 }) ~= 0, true)
	poke(t.vm, REC2 + 4, t.o.handle); check.eq(t.call(1, 130, { REC, REC2 }), 0, "two records of one")
	check.eq(t.call(1, 130, { 0, REC2 }), 0)
end)

check.run("pattern_reset: that bit off", function()
	local t = make(1)
	t.o.patterns = 2 + 8
	t.call(1, 324, { REC, 3 }); check.eq(t.o.patterns, 2)
end)

check.run("act_start_pri: only over an act that is worth no more", function()
	local t = make(1)
	local o = t.o
	o.acts = { low = { name = "low", prio = 10, flags = 0, entry = o.acts.dead and o.acts.dead.entry or 0, on_end = 0, on_start = 0, args = {} } }
	local started = {}
	t.ctx.act_start = function(_, name) started[#started + 1] = name end
	o.act_prio = 11; t.call(1, 167, { REC, str(t, "low") }); check.eq(#started, 0)
	o.act_prio = 10; t.call(1, 167, { REC, NAME }); check.eq(started[1], "low")
	o.act_lock = true; t.call(1, 167, { REC, NAME }); check.eq(#started, 1, "locked"); o.act_lock = false
	t.call(1, 167, { REC, str(t, "none") }); t.call(1, 167, { 0, NAME }); check.eq(#started, 1)
end)

check.run("a player on it: carried from the attach on, let go by a detach or when its own motion has no range 13 any more", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = make(n)
		local _, p = t.fighter(n)
		check.eq(t.call(1, 161, { REC2 }), 0)
		t.o.motion.rg = { { 13, 0, 50, {} } }; t.o.motion.slot = 3; t.o.motion.t = 10
		t.call(1, 18, { REC2, REC, 16386, 1, 0, 0 })
		local e = t.ev("carry")[1]
		check.eq(e[2], true); check.eq(e[3], 16386); check.eq(e.id, n)
		check.eq(t.call(1, 161, { REC2 }), 1); check.eq(#t.ev("carry"), 1)
		t.o.motion.t = 50
		check.eq(t.call(1, 161, { REC2 }), 0, "its motion lets go"); check.eq(p.attach, nil)
		e = t.ev("carry")[2]; check.eq(e[2], false); check.eq(e[3], 16386); check.eq(e.id, n)
		t.call(1, 18, { REC2, REC, 5, 0, 0, 0 }); check.eq(t.call(1, 161, { REC2 }), 1, "one without the flag stays")
		t.call(1, 102, { REC2 }); check.eq(t.ev("carry")[4][2], false); t.call(1, 102, { REC2 }); check.eq(#t.ev("carry"), 4, "once")
	end
end)
check.run("it on a player, and a boss's player on him: no carry", function()
	local t = make(1)
	t.fighter(1); t.call(1, 18, { REC, REC2, 1, 1, 0, 0 }); t.call(1, 102, { REC })
	t.boss(); t.call(1, 18, { REC2, REC, 1, 1, 0, 0 }); t.call(1, 102, { REC2 })
	check.eq(#t.ev("carry"), 0)
end)

check.run("bg_press: what the map took from its last way, without the height", function()
	local t = make(1)
	t.o.wish_move, t.o.moved = { 10, 5, 0 }, { 2, 0, 1 }
	local x, y, z = t.get(t.call(6, 24, { REC }))
	check.eq(x, -8); check.eq(y, 0); check.eq(z, 1)
	t.o.warp_now = true; x = t.get(t.call(6, 24, { REC })); check.eq(x, 0, "a warp is no wall")
end)

check.run("the duel's freeze: told once, with whose it is; and once that it is over", function()
	local t = make(4)
	t.fighter(2)
	for _ = 1, 3 do t.call(6, 46, { REC2, 5, 0, REC }) end
	check.eq(#t.ev("freeze"), 1); check.eq(t.ev("freeze")[1][2], true); check.eq(t.ev("freeze")[1].id, 2)
	t.call(6, 47, { 5 }); t.call(6, 47, { 5 }); check.eq(#t.ev("freeze"), 2); check.eq(t.ev("freeze")[2][2], false)
	t.call(6, 46, { REC, 5, 0, REC2 }); check.eq(t.ev("freeze")[3].id, 2, "either way round")
end)

check.run("one row of the menu: told, and handed on as the script says it, with its count, when somebody takes it; the reaction is KH2's row 1, the menu's are 3 to 6, Attack's own 0", function()
	local t, got = make(1), {}
	local h = t.fighter(1)
	t.call(1, 165, { 1, 372, REC, 1 }); check.eq(t.ev("cmd_over")[1][2], 0); check.eq(t.ev("cmd_over")[1][3], 372); check.eq(t.ev("cmd_over")[1][4], t.o.handle)
	t.ctx.cmd = function(slot, cmd, count, who) got = { slot, cmd, count, who } end
	t.call(1, 165, { 4, 7, REC, 1 }, { hook_on = h }); check.eq(table.concat(got, " "), ("4 7 1 %d"):format(h)); check.eq(t.ev("cmd_over")[2][2], 2)
	t.call(1, 165, { 0, 9, REC, 6 }, { hook_on = h }); check.eq(table.concat(got, " "), ("0 9 6 %d"):format(h)); check.eq(t.ev("cmd_over")[3][2], 5); check.eq(t.ev("cmd_over")[3][5], 6)
	got = {}; t.call(1, 165, { 2, 7, REC, 1 }); check.eq(#got, 0)
end)

-- ------------------------------------------------------------------ hits its script answers itself
local function damage(t, more) return (Battle.damage_rec(t.vm, 3, nil, t.o, nil, 77, more)) end
check.run("the damage record: element, own kind and the struck part's number", function()
	local t = make(1)
	local d = damage(t)
	check.eq(t.call(2, 85, { d }), 0); check.eq(t.call(2, 64, { d }), 3); check.eq(t.call(2, 45, { d }), 77)
	d = damage(t, { elem = 2, arg = 1, dir = { 0, 1 } })
	check.eq(t.call(2, 85, { d }), 2); check.eq(t.call(2, 45, { d }), 77, "the row's number beside it"); check.eq(peek(t.vm, d + 0x24) % 256, 1); check.eq(select(3, t.get(d)), 1)
	d = damage(t); check.eq(t.call(2, 85, { d }), 0, "the next one has none of it"); check.eq(peek(t.vm, d + 0x24) % 256, 0); check.eq(select(3, t.get(d)), 0)
end)

check.run("its own answers to a hit: a blow, a flinch, a push; each says it is done", function()
	local t = make(1)
	local o, got = t.o, nil
	o.motions = { [5] = { len = 30, loop_top = 30 }, [6] = { len = 30, loop_top = 30 }, [10] = { len = 30, loop_top = 30 }, [0] = { len = 30, loop_top = 0 } }
	BossObj.set_dir(o, 0, 0, 1)
	local d = damage(t, { dir = { 0, -1 } }) -- at its face
	t.call(2, 1, { REC, d, 5, 6, f2b(40), f2b(12) })
	check.eq(o.motion.slot, 5); check.near(o.dirv[3], 1, 1e-6, "still to the hit"); check.near(o.vel[2], -12, 1e-5); check.eq(o.blow ~= nil, true)
	check.eq(peek(t.vm, d + 0x18) % 2, 1)
	d = damage(t, { dir = { 1, 0.5 } }) -- from behind: it turns away
	t.call(2, 1, { REC, d, 5, 6, f2b(40), f2b(12) })
	check.eq(o.motion.slot, 6); check.near(o.dirv[1], 1 / math.sqrt(1.25), 1e-5)
	local hurt = BossObj.hurt
	BossObj.hurt = function(_, r) got = r end
	d = damage(t, { arg = 1, dir = { 0, 1 } }); t.call(2, 2, { REC, d, f2b(100) })
	check.eq(got.kind, 3); check.eq(got.raw, 3); check.eq(got.arg, 1); check.eq(got.ks1, 100); check.near(got.dir[2], 1, 1e-6); check.eq(peek(t.vm, d + 0x18) % 2, 1)
	d = damage(t); t.fight.last_hitter = 1; o.pos.x, o.pos.z = 0, 0; t.at[1] = { 50, 0, 0 }
	t.call(2, 3, { REC, d, f2b(60) })
	check.eq(got.kind, 1); check.eq(got.ks1, 60); check.near(got.dir[1], -1, 1e-6, "no way in the record: from who hit it"); check.eq(peek(t.vm, d + 0x18) % 2, 1)
	BossObj.hurt = hurt
	t.call(2, 1, { 0, d, 5, 6, 0, 0 }); t.call(2, 2, { REC, 0, 0 })
end)

check.run("an attack's owner; a swing the glue tells about has one too, and touches nobody", function()
	local t = make(4)
	local a = t.call(2, 10, { REC, 13, -1, 0 })
	check.eq(t.call(2, 24, { a }), t.o.handle); check.eq(t.call(2, 24, { 0 }), 0)
	local s = Battle.swing(t.fight, 3, 122)
	check.eq(t.call(2, 24, { s }), BossFight.handle(t.fight, 3)); check.eq(t.call(2, 25, { s }), 122)
	check.eq(#BossFight.attacks_live(t.fight), 1)
	for i = 1, 8 do Battle.swing(t.fight, 1, i) end
	check.eq(t.call(2, 25, { s }), 8, "the last eight are kept"); check.eq(Battle.swing(t.fight, 99, 1), 0)
end)

check.run("a shock wave goes where its effect goes and ends with it", function()
	local t = make(1)
	local o = t.o
	o.fx = { [900] = { id = 1, age = 0, row = { total = 20 }, pos = { 10, 0, 0 } } }
	o.pos.x = 5
	local a = t.call(2, 10, { REC, 13, -1, 0 })
	t.call(2, 61, { a, 900 })
	local r = t.fight.attacks[a]
	check.eq(r.shape.pos[1], 10)
	o.fx[900].pos = { 40, 0, 0 }; Battle.follow(t.fight, o)
	check.eq(r.shape.pos[1], 40); check.eq(r.shape.from[1], 10, "from where it was"); check.eq(math.floor(r.flags / 4) % 2, 1, "moved")
	Battle.follow(t.fight, o); check.eq(math.floor(r.flags / 4) % 2, 0)
	o.fx[900].age = 20; Battle.follow(t.fight, o); check.eq(#BossFight.attacks_live(t.fight), 0)
	local b = t.call(2, 10, { REC, 13, -1, 0 }); t.call(2, 61, { b, 901 }); Battle.follow(t.fight, o)
	check.eq(#BossFight.attacks_live(t.fight), 1, "no such effect: an attack of its own")
	o.fx[902] = { id = 1, age = 0, row = { total = 20 }, fresh = "his" }; t.call(2, 61, { b, 902 }); check.eq(t.fight.attacks[b].shape.pos[1], 5, "not placed yet: at its own place")
end)

check.run("an attack in a player's hand: told once, when the slice is over, with place, size and how it grows", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = make(n)
		t.fighter(n)
		local a = t.call(2, 10, { REC2, 619, -1, 0 })
		t.after(); check.eq(#t.ev("pattack"), 0, "not said where yet")
		t.call(2, 12, { a, t.vec(1, 2, 3) }); t.call(2, 11, { a, f2b(450), f2b(50) }); t.call(2, 62, { a, f2b(36), f2b(10), f2b(50) })
		t.after(); t.after()
		local e = t.ev("pattack")
		check.eq(#e, 1); e = e[1]
		check.eq(("%g %g %g %g %g"):format(e[2], e[3], e[4], e[5], e[6]), "619 450 1 2 3"); check.eq(e.id, n); check.eq(e.h, 50); check.eq(e.frames, 36); check.eq(e.r0, 10)
		local b = t.call(2, 10, { REC, 20, -1, 0 }); t.call(2, 12, { b, V }); t.call(2, 11, { b, f2b(5), 0 }); t.after(); check.eq(#t.ev("pattack"), 1, "its own is none")
	end
end)

-- ------------------------------------------------------------------ whom a player aims at; the search
check.run("a player's own target is this enemy, whoever else is there (Guard's thread asks him)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = make(n)
		for i = 1, n do
			t.fighter(i)
			local at = t.call(2, 23, { REC2 })
			check.eq(peek(t.vm, at), t.o.handle, i); check.eq(t.call(1, 140, { at }), 1)
		end
		check.eq(peek(t.vm, t.call(2, 23, { REC })), BossFight.handle(t.fight, 1), "and its own a player")
		t.o.left = true; t.fighter(1); check.eq(peek(t.vm, t.call(2, 23, { REC2 })), 0)
	end
end)

local function other(x, z, more)
	local o = BossObj.new({ handle = 0x7F000000, motions = {} })
	o.pos.x, o.pos.z = x, z
	for k, v in pairs(more or {}) do o[k] = v end
	return o
end
check.run("the searcher: the nearest it does not remember yet; the others come with handles of their own", function()
	local t = make(1)
	local near, far = other(0, 300), other(0, 600)
	t.o.pos.z = 100
	t.ctx.others = function(x, _, _, r) check.eq(x, 0); check.eq(r, 1000); return { far, t.o, near } end
	t.call(6, 3, { S, 2 })
	check.eq(peek(t.vm, S), 2); check.eq(b2f(peek(t.vm, S + 0x14)), 1000)
	local function find(nr, keep) t.call(6, 5, { S, V2, t.vec(0, 0, 0), t.vec(0, 0, 1, 1, S + 0x100), nr or 1, 1, keep or 1 }); return peek(t.vm, V2) end
	check.eq(find(), t.o.handle)
	local h = find(); check.eq(h ~= 0 and h ~= t.o.handle, true)
	check.eq(b2f(peek(t.vm, t.call(1, 120, { V2 }) + 8)), 300, "it is the near one, and can be asked where it is"); check.eq(peek(t.vm, h + 4), h, "a record of its own")
	local g = find(); check.eq(g ~= h and g ~= 0, true); check.eq(peek(t.vm, S + 8), 2, "a full list")
	check.eq(find(), t.o.handle, "the oldest is forgotten")
	t.call(6, 4, { S }); check.eq(peek(t.vm, S + 8), 0); check.eq(find(0, 0), g, "the farthest; not kept"); check.eq(peek(t.vm, S + 8), 0)
	poke(t.vm, REC2 + 4, h); t.call(6, 8, { S, REC2 }); t.call(6, 8, { S, REC2 }); check.eq(peek(t.vm, S + 8), 1, "once")
	near.left = true; t.call(6, 11, { V2, REC2, V }); check.eq(peek(t.vm, V2), 0, "gone")
	far.pos.z = 2000; t.call(6, 4, { S }); find(); check.eq(find(), 0, "too far")
end)
check.run("the searcher looks as far aside as it is told, and past those that cannot be aimed at", function()
	local t = make(1)
	t.o.left = nil; BossObj.set_flag(t.o, 5)
	local a, b = other(300, 0), other(0, -200, { attach = { 1 } })
	t.ctx.others = function() return { a, b } end
	t.call(6, 3, { S, 4 })
	local function find() t.call(6, 5, { S, V2, t.vec(0, 0, 0), t.vec(0, 0, 1, 1, S + 0x100), 1, 1, 0 }); return peek(t.vm, V2) end
	poke(t.vm, S + 0x18, f2b(1)); check.eq(find(), 0)
	poke(t.vm, S + 0x18, f2b(1.6)); check.eq(find() ~= 0, true)
	t.ctx.others = nil; check.eq(find(), 0, "nobody to ask: nobody")
end)
check.run("whom a player is locked on to: the enemy at that place", function()
	local t = make(2)
	local b = other(0, 500)
	t.ctx.others = function() return { b } end
	local lock
	t.fight.lock = function(id) if id == 2 and lock then return lock[1], lock[2], lock[3] end end
	t.fighter(2)
	check.eq(peek(t.vm, t.call(1, 191, { REC2 })), 0)
	lock = { BossObj.aim(t.o) }; check.eq(peek(t.vm, t.call(1, 191, { REC2 })), t.o.handle)
	lock = { BossObj.aim(b) }; local at = t.call(1, 191, { REC2 }); check.eq(peek(t.vm, at) ~= 0 and peek(t.vm, at) ~= t.o.handle, true); check.eq(t.call(1, 140, { at }), 1)
	lock = { 0, 0, 9000 }; check.eq(peek(t.vm, t.call(1, 191, { REC2 })), 0)
end)

-- ------------------------------------------------------------------ one memory for a kind
check.run("teamwork: one block for all of a kind, each with a machine of its own; without it, each for itself", function()
	local kinds, asked = {}, nil
	local function team(kind) asked = kind; kinds[kind] = kinds[kind] or {}; return kinds[kind] end
	local a, b, c = make(1), make(4), make(1)
	c.ctx.teamwork = nil -- (core/mobrun.lua gives each of them one)
	a.ctx.teamwork, b.ctx.teamwork = team, team
	local at = a.call(2, 21, { 12, 20 })
	check.eq(asked, "test"); check.eq(peek(a.vm, at) % 256, 0, "new: 0")
	poke(a.vm, at + 12, 3)
	check.eq(b.call(2, 21, { 12, 20 }), at); check.eq(peek(b.vm, at) % 256, 1, "it was there"); check.eq(peek(b.vm, at + 12), 3)
	poke(b.vm, at + 12, 4); check.eq(peek(a.vm, at + 12), 4)
	check.eq(b.call(2, 21, { 18, 20 }) >= at + 21, true, "another block"); check.eq(a.call(2, 21, { 12, 20 }), at)
	local own = c.call(2, 21, { 12, 20 }); poke(c.vm, own + 12, 9); check.eq(peek(a.vm, at + 12), 4); check.eq(c.vm.shared, nil)
	local d = make(1); d.fight.sheet_row, d.ctx.teamwork = 2, team
	d.call(2, 21, { 12, 20 }); check.eq(asked, "test2"); check.eq(peek(d.vm, at + 12), 0, "another kind: a block of its own")
	poke(a.vm, 0x500, 1); check.eq(peek(b.vm, 0x500), 0, "only the blocks")
end)

local dir = os.getenv("KH2SORA_MOB_KITS")
if dir then
	check.run("every call of the eight real scripts is there", function()
		for _, n in ipairs({ "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer" }) do
			local kit = dofile(dir .. "/" .. n .. ".lua")
			local f = assert(io.open(kit.bdx, "rb")); local s = f:read("*a"); f:close()
			check.eq(table.concat(BdxCall.missing(BdxVM.load(s)), ", "), "", n)
		end
	end)
else print("SKIP the eight real scripts (set KH2SORA_MOB_KITS)") end
