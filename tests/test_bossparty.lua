-- What a boss's script does for "the player", done for every fighter (core/bossparty.lua, core/bossrun.lua, core/bdxcall; Data Axel plan Task 11): the fire columns,
-- the landing ring, the lighting burst, attack_strike on a fighter. First with a made-up script (tests/lib/bossparty_fix.lua), then REAL: KH2SORA_AXEL_GEN = a build's
-- gen/boss_axel.lua (PC or PS2, never git); without it SKIP.
local check = require("lib.check")
local Fix = require("lib.bossparty_fix")
local BdxCall, BdxVM = require("kh2sora.core.bdxcall"), require("kh2sora.core.bdxvm")
for _, m in ipairs({ "math", "obj", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m) end
local BossRun, BossFight, BossObj, BossGen = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossgen")
local Ring = require("kh2sora.core.ring")
local W = BdxVM.WORK
local ROW = Fix.ROWS

-- fighters at { {x, z[, y]} .. }; o = the script's parts (Fix.def) + star(id), air(id) -> t = { run, at, log, step(n[, each]) -> hits, on(row) -> live attacks of that row }
-- each hit = { f, id, row }; how = what becomes of one ("hit", or a report_block kind)
local function setup(at, o)
	local t = { at = at, hits = {}, f = 0, log = {}, how = "hit" }
	local ids = {}
	for i = 1, #at do ids[i] = i end
	local def = Fix.def(o)
	if o.edit then o.edit(def) end
	t.run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", level = 99, fighters = ids, rng = 7, star = o.star, air = o.air, registry = BdxCall,
		world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }), pos = function(id) return at[id][1], at[id][3] or 0, at[id][2] end,
		log = function(l) if l:find("^BDX") and not l:find("guess") or l:find("^CALL") then t.log[#t.log + 1] = l end end })
	t.fight, t.boss = t.run.fight, t.run.boss
	function t.h(id) return BossFight.handle(t.fight, id) end
	function t.step(n, each)
		local from = #t.hits
		for _ = 1, n do
			t.f = t.f + 1
			BossRun.begin_tick(t.run)
			BossRun.frame(t.run)
			for _, h in ipairs(BossRun.hits(t.run)) do
				t.hits[#t.hits + 1] = { f = t.f, id = h.id, row = h.row, pos = h.pos }
				if t.how == "hit" then BossRun.report_hit(t.run, h.r, h.id, h) else BossRun.report_block(t.run, h.r, h.id, h, t.how) end
			end
			BossRun.end_frame(t.run)
			if each then each(t.f) end
		end
		local l = {}
		for i = from + 1, #t.hits do l[#l + 1] = t.hits[i] end
		return l
	end
	-- the attacks of that row that began in the frames stepped by now, in order: { f, x, z }
	function t.watch(row)
		local l, seen = {}, {}
		return l, function(f)
			local hs = {}
			for h, r in pairs(t.fight.attacks) do if r.atkp_row == row and not seen[h] then hs[#hs + 1] = h end end
			table.sort(hs)
			for _, h in ipairs(hs) do
				local r = t.fight.attacks[h]
				seen[h] = true; l[#l + 1] = { f = f, x = r.shape.pos[1], z = r.shape.pos[3], r = r }
			end
		end
	end
	return t
end
-- n fighters on a circle, the first at angle a
local function circle(n, r, a) local l = {}; for i = 1, n do local b = (a or 0) + 2 * math.pi * (i - 1) / n; l[i] = { r * math.sin(b), r * math.cos(b) } end return l end
local function count(l, k, v) local n = 0; for _, e in ipairs(l) do if e[k] == v then n = n + 1 end end return n end
local function live(run) return BdxVM.live(run.vm) end
-- the columns' hits on one fighter: never two within his 30 safe GFR (EXE), however many columns he stands in -> how many he took
local function apart(l, id)
	local last, k = nil, 0
	for _, h in ipairs(l) do
		if h.row == ROW.column and h.id == id then check.eq(last == nil or h.f - last >= 30, true, ("fighter %d hit at %d and %d"):format(id, last or 0, h.f)); last, k = h.f, k + 1 end
	end
	return k
end

-- ---------------------------------------------------------------- attack_strike, attack_is_strike
check.run("attack_strike on a fighter hurts him once, at the attack's row; five strikes of one attack are one hit; nobody else is hurt", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = setup(circle(n, 300), { strike = 3 })
		local l = t.step(20)
		check.eq(#l, 1, n .. " fighters"); check.eq(l[1].row, ROW.strike); check.eq(l[1].id, t.fight.pick)
		check.eq(#BossRun.boss_strikes(t.run), 0); check.eq(#t.log, 0, t.log[1])
	end
end)

check.run("a strike on one who is out, or held where nothing can hit him, does nothing; stopped by a roll it is spent", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = setup(circle(n, 300), {})
		local function strike(id, row)
			t.fight.atk_n = (t.fight.atk_n or 0) + 1
			local r = { handle = -t.fight.atk_n, atkp_row = row or ROW.strike, sub = 0, group = -1, flags = 0x100, owner = t.boss.handle, shape = { r = 0 }, reflecter = 0 }
			t.fight.strikes[#t.fight.strikes + 1] = { atk = r, who = id, handle = t.h(id), a = 1, b = 0 }
			return r
		end
		local function hits() local l = BossRun.hits(t.run); for _, h in ipairs(l) do BossRun.report_hit(t.run, h.r, h.id, h) end BossRun.end_frame(t.run); return #l end
		strike(1); check.eq(hits(), 1); check.eq(hits(), 0, "the frame's strikes are gone with it")
		t.run.tgt = nil
		local r = strike(1); check.eq(hits(), 1)
		t.run.tgt = nil
		for i = 1, 2 do t.fight.strikes[i] = { atk = { handle = -99, atkp_row = ROW.strike, sub = 0, flags = 0x100, shape = { r = 0 } }, who = 1, handle = t.h(1) } end
		t.fight.strikes[2].atk = t.fight.strikes[1].atk; check.eq(hits(), 1, "twice in one frame")
		t.run.tgt = nil
		t.fight.strikes[1] = { atk = r, who = 1, handle = t.h(1) }; check.eq(hits(), 0, "the same attack again")
		-- another group's attack within his 30 safe GFR: refused, and spent (EXE)
		strike(1); check.eq(hits(), 1)
		r = strike(1); check.eq(hits(), 0); check.eq(r.hit_ids[1], true)
		t.run.tgt = nil
		BossObj.capture(t.run.world.obj(t.h(1)), 252, 0, 1); BossRun.frame(t.run)
		check.eq(BossRun.untouchable(t.run, 1), true); strike(1); check.eq(hits(), 0, "held")
		if n > 1 then strike(2); check.eq(hits(), 1); strike(2); BossRun.out(t.run, 2, "dead"); check.eq(hits(), 0, "out") end
	end
end)

check.run("attack_is_strike: may it hit him now, without counting it; nothing of his own is a target", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = setup(circle(n, 300), {})
		local vm, ctx, fn = t.run.vm, t.run.ctx, assert(BdxCall.get(2, 18), "2,18 has no answer").fn
		local atk = BdxCall.get(2, 10).fn(vm, { W, ROW.ring, -1, 0 }, ctx, {})[1]
		local rec = W + 200
		local function ask(h, a) BdxVM.poke(vm, rec + 4, h); return fn(vm, { a or atk, rec }, ctx, {})[1] end
		for id = 1, n do check.eq(ask(t.h(id)), 1); check.eq(ask(t.h(id)), 1, "asking counts nothing") end
		check.eq(ask(t.boss.handle), 0, "its owner"); check.eq(ask(0), 0); check.eq(ask(t.h(1), 5), 0, "no such attack")
		BdxCall.get(2, 17).fn(vm, { atk, rec, 1, 0 }, ctx, {}) -- (the record holds nobody)
		ask(t.h(1)); BdxCall.get(2, 17).fn(vm, { atk, rec, 1, 0 }, ctx, {})
		check.eq(ask(t.h(1)), 0, "struck in this frame"); if n > 1 then check.eq(ask(t.h(2)), 1) end
		for _, h in ipairs(BossRun.hits(t.run)) do BossRun.report_hit(t.run, h.r, h.id, h) end
		BossRun.end_frame(t.run)
		check.eq(ask(t.h(1)), 0, "it has hit him")
		-- KH2 asks for the mark only, not for the 30 safe GFR after another attack's hit (EXE)
		local other = BdxCall.get(2, 10).fn(vm, { W, ROW.ring, -1, 0 }, ctx, {})[1]
		check.eq(t.run.tgt[1].safe, BossRun.SAFE); check.eq(ask(t.h(1), other), 1, "another attack")
		BossObj.capture(t.run.world.obj(t.h(1)), 252, 0, 1); BossRun.frame(t.run); check.eq(ask(t.h(1), other), 0, "held")
		if n > 1 then BossRun.out(t.run, 2, "left"); check.eq(ask(t.h(2), other), 0, "out") end
	end
end)

-- ---------------------------------------------------------------- the player and the party
check.run("sysobj_party: 0 = the held pick, 1 and 2 = nobody; while he holds one it is that one, whoever is nearer", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at = circle(n, 300); at[1] = { 100, 0 }
		local t = setup(at, { party = true })
		local function party(i) return t.run.vm.mem[W + Fix.PARTY + 4 * i] end
		t.step(2)
		check.eq(party(0), t.h(1), "the nearest"); check.eq(party(3), t.h(1)); check.eq(party(1), 0); check.eq(party(2), 0)
		BossObj.capture(t.run.world.obj(t.h(n)), 252, 0, 1); t.fight.captured = t.h(n)
		t.step(2); check.eq(party(0), t.h(n), "the held one")
		t.step(80); check.eq(party(0), t.h(1), "free again")
		for id = 1, n do BossRun.out(t.run, id, "dead") end
		local vm = t.run.vm
		check.eq(BdxCall.get(1, 93).fn(vm, { 0 }, t.run.ctx, {})[1], 0, "all out")
	end
end)

-- ---------------------------------------------------------------- the columns
check.run("a column: none at 379 cm, one at 381, at 670 cm in his direction, the next 30 GFR later", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = setup(circle(n, 379, 0.3), { watch = true })
		local l, each = t.watch(ROW.column)
		t.step(200, each); check.eq(#l, 0, "379 cm")
		t = setup(circle(n, 381, 0.3), { watch = true })
		l, each = t.watch(ROW.column)
		t.step(121, each)
		check.eq(#l, 4 * n, n .. " fighters")
		for i, c in ipairs(l) do
			local id = (i - 1) % n + 1
			check.near(c.x, t.at[id][1] / 381 * 670, 0.01, "column " .. i); check.near(c.z, t.at[id][2] / 381 * 670, 0.01)
			if i > n then check.eq(c.f - l[i - n].f, 30) end
		end
		check.eq(#t.log, 0, t.log[1])
	end
end)

check.run("no column while the boss is in a hurt motion, nor for 30 GFR after it; none for a star, and only for him none", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local star = {}
		local t = setup(circle(n, 500), { watch = true, star = function(id) return star[id] == true end })
		local l, each = t.watch(ROW.column)
		BossObj.motion_start(t.boss, 10, 0)
		t.step(10, each); check.eq(BossObj.hurt_now(t.boss), true)
		BossObj.motion_start(t.boss, 0, 0)
		t.step(38, each); check.eq(#l, 0); t.step(20, each); check.eq(#l, n)
		star[1] = true
		t.step(60, each); local was = #l
		t.step(120, each); check.eq(#l - was, 4 * (n - 1), "the others")
	end
end)

check.run("one goes out: no more for him, the others' go on; all out: none", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, who in ipairs({ 1, n }) do -- (the first one's is KH2's own thread)
			local t = setup(circle(n, 500), { watch = true })
			local l, each = t.watch(ROW.column)
			t.step(60, each)
			BossRun.out(t.run, who, "dead")
			t.step(25, each); local was = #l -- (one that has begun comes out)
			t.step(120, each); check.eq(#l - was, 4 * (n - 1))
			for i = was + 1, #l do check.eq(math.abs(l[i].x - t.at[who][1] * 1.34) + math.abs(l[i].z - t.at[who][2] * 1.34) > 1, true, "not his") end
			for id = 1, n do BossRun.out(t.run, id, "left") end
			t.step(25, each); was = #l; t.step(120, each); check.eq(#l, was, "nobody left")
		end
	end
end)

check.run("a column hits whoever stands in it, once each, also one it was not for; a new one hits him again", function()
	local t = setup({ { 0, 640 }, { 60, 640 }, { 300, 0 }, { 0, -300 } }, { watch = true })
	t.step(21, function() end)
	local l = t.step(20)
	check.eq(count(l, "id", 1) >= 1, true); check.eq(count(l, "id", 2) >= 1, true, "a friend beside him"); check.eq(count(l, "id", 3) + count(l, "id", 4), 0)
	t.step(300); check.eq(apart(t.hits, 1) > 3 and apart(t.hits, 2) > 3, true, "again and again, two columns each time")
	t = setup({ { 0, 640 }, { 0, 300 }, { 300, 0 }, { 0, -300 } }, { watch = true }) -- (only the first one's comes)
	t.at[1] = { 0, 640 }; t.step(5); t.at[2], t.at[1] = { 0, 640 }, { 0, 200 }
	l = t.step(60)
	check.eq(count(l, "id", 2) >= 1, true, "it was the first one's column"); check.eq(count(l, "id", 1), 0)
end)

check.run("a column is no attack of his act: he keeps the fighter he aims at", function()
	for _, n in ipairs({ 4, 8 }) do
		local at = circle(n, 500)
		local t = setup(at, { watch = true })
		t.step(3); t.fight.last_hitter = n
		BossFight.pick_target(t.fight)
		t.fight.pick = 2
		t.step(200, function() check.eq(t.fight.pick, 2); check.eq(t.fight.need_pick, false) end)
	end
end)

-- ---------------------------------------------------------------- the ring and the burst
check.run("the ring: from 1.6 m to 5 m, 23 cm a GFR; on the floor once, in the air not", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local up = {}
		local t = setup(circle(n, 300), { ring = 3, air = function(id) return up[id] == true end })
		local l = t.step(40)
		check.eq(#l, n); for id = 1, n do check.eq(count(l, "id", id), 1, "fighter " .. id) end
		for _, h in ipairs(l) do check.eq(h.row, ROW.ring); check.near(h.pos[1], 0, 0.01); check.eq(h.f, l[1].f) end
		check.eq(l[1].f, 3 + 7, "160 + 23 x 7 = 321 is the first over 300")
		check.eq(t.run.vm.mem[W + Fix.PARTY + 16], 77 * n, "each has what the starter wrote after the start")
		up[1] = true; if n > 1 then up[n] = true end
		t = setup(circle(n, 300), { ring = 3, air = function(id) return up[id] == true end })
		l = t.step(40); check.eq(#l, n == 1 and 0 or n - 2, "in the air")
	end
end)

check.run("8 fighters at 2 to 4.5 m: all 8, once each, the nearer one first; one within 60 cm of the middle and one beyond 5 m: not by the ring's edge", function()
	local at = {}
	for i = 1, 8 do local r, a = 200 + 250 * (i - 1) / 7, i * 2.1; at[i] = { r * math.sin(a), r * math.cos(a) } end
	local t = setup(at, { ring = 3 })
	local l = t.step(40)
	check.eq(#l, 8); for i, h in ipairs(l) do check.eq(h.id, i) end
	t = setup({ { 0, 50 }, { 0, 505 }, { 0, 499 }, { 59, 0 } }, { ring = 3 })
	l = t.step(40); check.eq(#l, 1); check.eq(l[1].id, 3)
end)

check.run("the ring's attack meets only the one its thread is for: who stands in the very middle is hit by his own alone", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at = {}
		for i = 1, n do at[i] = { 5, 0 } end
		local t = setup(at, { ring = 3 })
		local rings, each = t.watch(ROW.ring)
		local l = t.step(60, each)
		check.eq(#l, n); for id = 1, n do check.eq(count(l, "id", id), 1) end
		check.eq(#rings, n)
		for id, r in ipairs(rings) do
			local met = {}
			for who in pairs(r.r.hit_ids) do met[#met + 1] = who end
			check.eq(table.concat(met, ","), tostring(id), "ring " .. id .. " is spent on")
		end
	end
end)

check.run("a guard on the ring: spent for him, the others are hit; one who is out when it begins has none", function()
	local t = setup(circle(4, 300), { ring = 3 })
	t.how = "window"; check.eq(#t.step(40), 4)
	t = setup(circle(4, 300), { ring = 3 })
	BossRun.out(t.run, 1, "dead"); local l = t.step(40)
	check.eq(#l, 3); check.eq(count(l, "id", 1), 0)
end)

check.run("the lighting burst hits every fighter within a metre of the middle, once", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = setup(circle(n, 90), { burst = 3 })
		local l = t.step(80); check.eq(#l, n); for id = 1, n do check.eq(count(l, "id", id), 1) end
		check.eq(#setup(circle(n, 140), { burst = 3 }).step(80), 0, "140 cm")
	end
end)

-- ---------------------------------------------------------------- threads and memory
check.run("8 fighters at 600 cm for 3,600 frames: no refused context, no limit, nothing grows; every record and target goes back", function()
	local t = setup(circle(8, 600), { watch = true, ring = 30 })
	local at600, top
	t.step(3600, function(f) if f == 600 then at600, top = live(t.run), t.run.vm.bdx_heap.top end end)
	check.eq(#t.log, 0, t.log[1]); check.eq(t.run.vm.refused, 0); check.eq(live(t.run) <= at600, true, live(t.run) .. " after " .. at600)
	check.eq(t.run.vm.bdx_heap.top, top, "memory")
	local held, free = 0, #t.run.vm.bdx_tpool.free
	for _ in pairs(t.run.vm.bdx_heap.size) do held = held + 1 end
	check.eq((t.run.vm.bdx_tpool.top - require("kh2sora.core.bdxcall.battle").TPOOL) / 16 - free, held, "a target a record")
end)

check.run("over the cap a copy is left out, and its record and target go back; the cap is the boss's own", function()
	local t = setup(circle(8, 300), { watch = true, edit = function(d) d.max_ctx = 5 end })
	check.eq(t.run.vm.max_ctx, 5); t.step(1)
	check.eq(t.run.vm.refused >= 1, true); check.eq(#t.log, 1); check.eq(t.log[1]:find("^BDX context cap 5") ~= nil, true)
	local held = 0
	for _ in pairs(t.run.vm.bdx_heap.size) do held = held + 1 end
	check.eq(held, 4, "main and 4 watchers")
	check.eq(setup(circle(1, 600), { edit = function(d) d.max_ctx = nil end }).run.vm.max_ctx, BdxVM.MAX_CTX)
end)

check.run("a boss without such threads: one for the player, as ever; the tables name Axel and Sephiroth", function()
	local t = setup(circle(4, 500), { watch = true, edit = function(d) d.each = nil end })
	local l, each = t.watch(ROW.column)
	t.step(55, each); check.eq(#l, 2)
	for _, name in ipairs({ "roxas", "axel", "sephiroth" }) do check.eq(BossGen.EACH[name] ~= nil, name ~= "roxas"); check.eq(BossGen.MAX_CTX[name] ~= nil, name ~= "roxas") end
	local E = BossGen.EACH.axel
	check.eq(E[13653].size, 76); check.eq(E[13653].own, nil); check.eq(E[1964].size, 68); check.eq(E[1964].own, true); check.eq(BossGen.MAX_CTX.axel, 160)
	local g = { v = 1, ai = "x", motions = {}, fx = { el = {} } }
	check.eq(BossGen.def("axel", g).each, E); check.eq(BossGen.def("axel", g).max_ctx, 160)
	check.eq(BossGen.def("roxas", g).each, nil); check.eq(BossGen.def("roxas", g).max_ctx, nil)
end)

local REAL = os.getenv("KH2SORA_AXEL_GEN")
if not REAL then print("SKIP the real columns and ring: KH2SORA_AXEL_GEN is not set") return end
local Sim, BossFx = require("lib.axel_sim"), require("kh2sora.core.bossfx")
local def = assert(BossGen.def("axel", dofile(REAL)))
local COLUMN, RING = 47, 26 -- his elements

-- n fighters who stay at at[id] = { x, z } and never swing; what meets them is told to his script and has no other effect -> s; s.col = the columns { f, x, z },
-- s.got = the hits { f, id, row }
local function stand(at, o)
	o = o or {}
	local s = Sim.new(def, { n = #at, seed = o.seed or 1, attack = function() return false end, air = o.air })
	for id, p in ipairs(at) do s.who[id].x, s.who[id].z = p[1], p[2] end
	s.boss.pos.x, s.boss.pos.z = 0, 0 -- (a build with the start scene has him begin at KH2's place, 165 cm off: these tests are about distances from the middle)
	s.walk = function() end
	s.col, s.got, s.at = {}, {}, at
	s.meet = function(_, h) s.got[#s.got + 1] = { f = s.f, id = h.id, row = h.row }; BossRun.report_hit(s.run, h.r, h.id, h) end
	local step, open = s.step, {}
	s.step = function(self)
		local r = step(self)
		for _, e in ipairs(self.events) do
			if e.id == COLUMN and e[1] == "fx" then open[e.handle] = { f = self.f }; self.col[#self.col + 1] = open[e.handle]
			elseif e.id == COLUMN and e[1] == "fx_set_pos" and open[e.handle] then open[e.handle].x, open[e.handle].z = e[3], e[5] end
		end
		return r
	end
	return s
end
local function sound(s) check.eq(#s.log, 0, s.log[1]); check.eq(s.run.vm.refused, 0) end
local function columns_of(s, id) -- those in that fighter's direction
	local p, l = s.at[id], {}
	local d = math.sqrt(p[1] ^ 2 + p[2] ^ 2)
	for _, c in ipairs(s.col) do if math.abs(c.x - p[1] / d * 670) < 0.1 and math.abs(c.z - p[2] / d * 670) < 0.1 then l[#l + 1] = c end end
	return l
end

check.run("REAL columns: none at 379 cm, at 381 one for each at 670 cm his way, 30 GFR apart, floor on and off; four sides, four columns", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local s = stand(circle(n, 379, 0.3)); s:play(900); check.eq(#s.col, 0, "379 cm"); sound(s)
		for _, lit in ipairs({ true, false }) do
			s = stand(circle(n, 381, 0.3))
			s:play(400)
			if not lit then BdxVM.poke(s.run.vm, BdxVM.peek(s.run.vm, W + BossGen.FLOOR.axel.word) + 64, 2); s:play(40) end
			local from = #s.col
			s:play(300)
			check.eq(s.run.floor_on, lit, "the floor")
			check.eq(#s.col - from, 10 * n, n .. " fighters, floor " .. tostring(lit))
			for id = 1, n do
				local l = columns_of(s, id)
				check.eq(#l * n, #s.col, "fighter " .. id)
				for i = 2, #l do check.eq(l[i].f - l[i - 1].f, 30) end
			end
			sound(s)
		end
	end
end)

check.run("REAL columns: none while he is in a hurt motion and 30 GFR after; none for a star; one goes out: the others' go on", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local s = stand(circle(n, 500, 0.3))
		s:play(400)
		local from
		s:play(1000, function() -- (some of his moves have armour)
			if s:res() > 0 then s:strike(1, 10, { react = 3, ks1 = 50, kills = false }) end
			return BossObj.hurt_now(s.boss)
		end)
		check.eq(BossObj.hurt_now(s.boss), true, "he is hurt")
		s:play(1); from = #s.col
		local k = 0
		while BossObj.hurt_now(s.boss) do s:play(1); k = k + 1 end
		check.eq(k > 3, true); s:play(28); check.eq(#s.col, from, "none"); s:play(3); check.eq(#s.col, from + n, "then again")
		s.who[1].star = 1
		s:play(30); from = #s.col; s:play(90); check.eq(#s.col - from, 3 * (n - 1), "a star")
		s.who[1].star = 0; s:play(40)
		BossRun.out(s.run, n, "dead"); s:play(2); from = #s.col; s:play(90); check.eq(#s.col - from, 3 * (n - 1), "out")
		if n > 1 then BossRun.out(s.run, 1, "left"); s:play(2); from = #s.col; s:play(90); check.eq(#s.col - from, 3 * (n - 2), "the first one out too") end
		sound(s)
	end
end)

check.run("REAL: a column hits its fighter at the wall and the friend beside him, not the one in the middle", function()
	local s = stand({ { 0, 640 }, { 40, 640 }, { 0, -200 }, { 200, 0 } })
	s:play(500)
	local n = {}
	for _, h in ipairs(s.got) do if h.row == 1993 then n[h.id] = (n[h.id] or 0) + 1 end end
	check.eq((n[1] or 0) > 2 and (n[2] or 0) > 2, true); check.eq(apart(s.got, 1), n[1]); check.eq(apart(s.got, 2), n[2]); check.eq(n[3], nil); check.eq(n[4], nil); sound(s)
end)

-- the ring of the high dive, begun as his motion 210 begins it: his element 26 and trigger 16
local function ring(s)
	local h = BossFx.start(s.boss, RING, "motion")
	check.eq(h ~= 0, true); s.boss.on_anmatr(RING, h)
	s.got = {}
	s:play(30)
	local l = {}
	for _, h2 in ipairs(s.got) do if h2.row == 1991 then l[#l + 1] = h2 end end
	return l
end
check.run("REAL ring 1991: on the floor 3 m away once, in the air not; 8 fighters at 2 to 4.5 m: all 8, once each", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, up in ipairs({ false, true }) do
			local s = stand(circle(n, 300), { air = function(id) return up and id == 1 end })
			s:play(100); check.near(s:dist(), 0, 1, "he stands in the middle")
			local l = ring(s)
			check.eq(#l, up and n - 1 or n); for id = up and 2 or 1, n do check.eq(count(l, "id", id), 1) end
			sound(s)
		end
	end
	local at = {}
	for i = 1, 8 do local r, a = 200 + 250 * (i - 1) / 7, i * 2.1; at[i] = { r * math.sin(a), r * math.cos(a) } end
	local s = stand(at); s:play(100)
	local l = ring(s)
	check.eq(#l, 8); for i, h in ipairs(l) do check.eq(h.id, i, "the nearer one first"); if i > 1 then check.eq(h.f >= l[i - 1].f, true) end end
	print(("REAL ring: 2 m at GFR %d, 4.5 m at %d"):format(l[1].f - 100, l[8].f - 100))
end)

check.run("REAL: his own high dives have the ring; the lighting burst 1984 hits all within a metre of the middle, once each", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local s = stand(circle(n, 90)); s:play(370)
		local l = {}
		for _, h in ipairs(s.got) do if h.row == 1984 then l[#l + 1] = h end end
		for id = 1, n do check.eq(count(l, "id", id) >= 1, true, "burst: fighter " .. id) end
		sound(s)
	end
	local rings, dives = 0, 0
	for seed = 1, 6 do
		local s = stand(circle(8, 350), { seed = seed })
		s:play(6000)
		for _, a in ipairs(s.slots) do if a[2] == 210 then dives = dives + 1 end end
		rings = rings + count(s.got, "row", 1991); sound(s)
	end
	print(("REAL: %d high dives, their rings hit %d times (8 fighters standing at 3.5 m)"):format(dives, rings))
	check.eq(dives > 0 and rings > 0, true)
end)

-- (what he does himself comes and goes, eight rings with a high dive: so the fewest threads of a stretch are compared, which one that stays would raise for good)
check.run("REAL: 8 fighters at 600 cm for 3,600 frames: no refused context, no limit, no thread that stays", function()
	for seed = 1, 6 do
		local s, at, most, steps, early, late = stand(circle(8, 600), { seed = seed }), {}, 0, 0, 1e9, 1e9
		s:play(3600, function()
			local k = live(s.run)
			at[s.f] = k
			most, steps = math.max(most, k), math.max(steps, BossRun.TICK_STEPS - (s.run.vm.budget or BossRun.TICK_STEPS))
			return false
		end)
		at[3600] = live(s.run)
		for f = 301, 600 do early, late = math.min(early, at[f]), math.min(late, at[f + 3000]) end
		check.eq(s.f, 3600); sound(s)
		for id = 1, 8 do check.eq(apart(s.got, id) > 20, true, "fighter " .. id .. ": his column again and again, never two hits within 30 GFR") end
		print(("REAL 8 at 600 cm, seed %d: at most %d threads; %d at frame 600, %d at 3600; the fewest %d and %d; %d columns; at most %d steps a frame"):format(seed, most, at[600], at[3600], early, late, #s.col, steps))
		check.eq(late <= early, true, late .. " after " .. early); check.eq(most <= BossGen.MAX_CTX.axel, true)
		check.eq(steps * BossRun.MAX_FRAMES < BossRun.TICK_STEPS, true, "a tick's steps")
	end
end)
