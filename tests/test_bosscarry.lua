-- A body of the boss's fight that a fighter carries (core/bossrun.lua header; Saix's claymore): its windows are his blows, its commands his alone, he walks by his own stick, a push
-- does not take it from him, and it all ends with the hold. Made-up scripts and numbers (tests/lib/bosskin_fix.lua), no KH2 data.
local check = require("lib.check")
local F = require("lib.bosskin_fix")
local BdxVM = require("kh2sora.core.bdxvm")
local BossKin, BossRun = require("kh2sora.core.bosskin"), require("kh2sora.core.bossrun")
local BossFight, BossObj, BossCmd = require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bosscmd")
local REC, VEC, WISH = F.W + 300, F.W + 320, F.W + 340

-- the weapon's motion 0 has a window of row 100 (r 60, 100 before it), its hold 253 lasts 20 GFR
local function weapon(def)
	local g = def.kin[F.GEAR]
	g.motions[0] = { len = 200, loop_top = 0, hits = { { start = 0, stop = -1, atkp = 100, group = 1, n = -1, shapes = { { kind = 3, r = 60, at = { 0, 0, 100 } } } } } }
	g.reactions = { { group = 0, cmd = 493, shape = 3, bone = 16384, x = 0, y = 0, z = 0, ph = 0, r = 300, h = 0 } }
end
-- fighter `id` has taken it -> the weapon's handle, its view, his handle, his proxy
local function take(t, id, slot)
	local g = t.add(0, F.GEAR)
	t.step(1)
	local h, V = BossFight.handle(t.run.fight, id), t.view(g)
	BdxVM.poke(V.vm, REC + 4, g)
	check.eq(t.call(g, 1, 29, g, h, slot or 253, 0) > 0, true)
	BdxVM.poke(V.vm, VEC + 4, h)
	t.call(g, 1, 18, REC, VEC, 5, 0, 0, 0) -- (obj_attach: into his hand)
	return g, V, h, t.run.proxies[h]
end
local function no_error(t) for _, l in ipairs(t.log) do check.eq((l:find("sheet row") or l:find("fighter out")) ~= nil, true, l) end end
local function all_hits(t) local l = {}; for _, h in ipairs(BossRun.hits(t.run)) do l[#l + 1] = h.id end table.sort(l); return table.concat(l, ",") end

check.run("lying there it strikes the fighters; in somebody's hand it strikes the boss, for him, once a window, and no fighter (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local at = {}
		for i = 1, n do at[i] = { 0, 100 } end
		local t = F.fight({ at = at, edit = weapon })
		local g = t.add(0, F.GEAR); t.step(1)
		local o = BossKin.obj(t.K, g)
		o.pos.x, o.pos.z = 0, 0; BossObj.set_yaw(o, 0); BossObj.motion_start(o, 0, 0); t.step(1)
		check.eq(#BossRun.hits(t.run), n, "nobody has it"); BossKin.leave(t.K, g)
		local _, V = take(t, n)
		check.eq(BossRun.carried(t.run, V), n)
		t.at[n] = { 0, 0 }; t.run.boss.pos.x, t.run.boss.pos.z = 0, 100
		BossObj.motion_start(V.boss, 0, 0); t.step(1)
		check.eq(all_hits(t), "", "no fighter")
		check.eq(BossRun.blade_held(t.run), true)
		local w = BossRun.capture_hits(t.run)
		check.eq(#w, 1); check.eq(w[1].id, n); check.eq(w[1].row, 100); check.eq(w[1].own, true, "the enemy's window")
		t.step(1); check.eq(#BossRun.capture_hits(t.run), 0, "once a window")
		no_error(t)
	end
end)

check.run("its commands are offered to him who has it alone, wherever the nearest stands", function()
	local t = F.fight({ at = { { 10, 0 }, { 200, 0 }, { 0, 10 }, { 10, 10 } }, edit = weapon })
	local _, V = take(t, 2)
	t.step(2)
	check.eq((BossCmd.view(t.run.fight, 2)), 493)
	for _, i in ipairs({ 1, 3, 4 }) do check.eq((BossCmd.view(t.run.fight, i)) == 493, false, "fighter " .. i) end
	check.eq(BossFight.id_of(t.run.fight, t.call(V.h, 1, 3)), 2, "the player of its script")
end)

-- seen in the game with four: its script looks at "the player's" motion in the frame of the press; it was another one's, so it left at once (7 of 9 presses)
check.run("from the very frame he takes it its script's player is he, also when the hold is over (it gives his flags back then); the boss's own player is not", function()
	local t = F.fight({ at = { { 10, 0 }, { 200, 0 }, { 0, 10 }, { 10, 10 } }, edit = weapon })
	t.step(2)
	local _, V, h = take(t, 2)
	check.eq(t.call(V.h, 1, 3), h, "at once")
	check.eq(t.call(V.h, 1, 238, h) > 0, true)
	local p = t.run.proxies[h]
	p.capture = false
	check.eq(t.call(V.h, 1, 3), h, "after it")
	check.eq(t.call(t.run.boss.handle, 1, 3) ~= h, true, "he aims at whom he did")
	local V2, h2 = select(2, take(t, 3))
	check.eq(t.call(V2.h, 1, 3), h2, "another one, another hand"); check.eq(t.call(V.h, 1, 3), h)
end)

check.run("whoever has it goes down or leaves: at once nobody's, no hit is his any more, the next takes it (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, why in ipairs({ "dead", "left" }) do
			local at = {}
			for i = 1, n do at[i] = { 50 * i, 0 } end
			local t = F.fight({ at = at, edit = weapon })
			local g, V = take(t, n); t.step(2)
			BossRun.out(t.run, n, why); t.at[n] = nil
			check.eq(BossRun.carried(t.run, V), nil); check.eq(BossRun.blade_held(t.run), false); check.eq(next(BossRun.holds(t.run)), nil)
			t.step(5); no_error(t)
			if n > 1 then
				check.eq(t.call(g, 1, 29, g, BossFight.handle(t.run.fight, 1), 253, 0) > 0, true)
				BdxVM.poke(V.vm, VEC + 4, BossFight.handle(t.run.fight, 1)); t.call(g, 1, 18, REC, VEC, 5, 0, 0, 0)
				check.eq(BossRun.carried(t.run, V), 1)
			end
		end
	end
end)

check.run("a blow: a flinch only pushes him, he keeps it; one that throws him takes it away; who holds none is asked for nothing (EXE)", function()
	local t = F.fight({ at = { { 0, 0 }, { 100, 0 } }, edit = weapon })
	local _, V, _, p = take(t, 1); t.step(1)
	check.eq(BossRun.held_hit(t.run, 2, 1, 200, 1, 0), false, "he has nothing")
	local Hurt = require("kh2sora.core.hurt")
	local flinch, blow
	for r = 0, 40 do if Hurt.class(r) == 1 then flinch = flinch or r elseif Hurt.class(r) >= 2 then blow = blow or r end end
	check.eq(BossRun.held_hit(t.run, 1, blow, 200, 1, 0), false)
	check.eq(BossRun.held_hit(t.run, 1, flinch, 200, 3, 0), true); check.eq(BossRun.carried(t.run, V), 1)
	check.eq(p.kick.x, 1); local v = p.kick.v; check.eq(v > 1, true)
	t.step(1); check.near(p.kick.v, v * BossObj.KNOCK_DECAY, 1e-9)
	p.kick.v = BossObj.KNOCK_MIN; t.step(1); check.eq(p.kick, nil, "it runs out")
	BossRun.held_hit(t.run, 1, flinch, -200, 1, 0); check.eq(p.kick.x, -1, "a blow that pulls: the way turns round")
	-- the words of his motion turn a throw into a push
	t.run.boss.def.patn, t.run.boss.def.patn_order = { [10] = {} }, { 10 }
	t.run.boss.def.patn[10][blow + 1] = flinch
	p.motion.rg = { { 36, 0, -1, { 10 } } }
	check.eq(BossRun.held_hit(t.run, 1, blow, 200, 0, 1), true); check.eq(p.kick.z, 1)
end)

check.run("his stick stands in his record while the script has him float, and is nought again after it; the others' stay as they were", function()
	local t = F.fight({ at = { { 0, 0 }, { 100, 0 } }, edit = weapon, stick = function(id) return 0.6, 0.8, id == 1 and 0.5 or 1 end })
	local g, V, h, p = take(t, 1)
	local function rec(q, i) return BdxVM.b2f(BdxVM.peek(V.vm, q + 12 + 4 * i)) end
	t.step(1); check.eq(BdxVM.peek(V.vm, h + 16), 0, "not floating")
	for i, v in ipairs({ 0, 0, 1, 0 }) do BdxVM.poke(V.vm, WISH + 4 * i - 4, BdxVM.f2b(v)) end
	t.call(g, 1, 73, VEC, WISH, BdxVM.f2b(0.7)); check.eq(p.hover ~= nil, true)
	t.step(1); check.near(rec(h, 1), 0.6, 1e-6); check.near(rec(h, 3), 0.8, 1e-6); check.near(rec(h, 4), 0.5, 1e-6)
	local h2 = BossFight.handle(t.run.fight, 2)
	check.eq(h2 - h >= 32, true, "room for it"); check.eq(BdxVM.peek(V.vm, h2 + 4), h2, "the next one's handle is whole"); check.eq(rec(h2, 4), 0)
	p.hover = nil; t.step(1); check.eq(rec(h, 4), 0); check.eq(p.stuck, nil)
end)

-- D-BOSS-550. EXE (does he turn with his own way?) -> EXE: range 47 of his motion lets him, range 41 leaves him the stick (EXE clears it
-- where ranges 0, 1, 2 and 41 are off). DATA B_EX220_LV99.mset: 252 has 41 and 47 from its first frame, 253 and 254 neither
check.run("D-BOSS-550: whoever carries it turns to where his stick points while he floats, by his own turning speed; let go he goes on to the last way; in the strike the script's wish alone (1, 3, 8 fighters)", function()
	local wrap = require("kh2sora.core.bdxcall.math").wrap
	for _, n in ipairs({ 1, 3, 8 }) do
		local at, sx, sz, sw = {}, 1, 0, 1
		for i = 1, n do at[i] = { 0, 200 * (i - 1) } end
		local t = F.fight({ at = at, edit = function(def) weapon(def); def.kin[F.GEAR].captures[253].len = 2000 end, stick = function(id) if id == n then return sx, sz, sw end return -1, 0, 1 end })
		t.run.boss.pos.x = -3000 -- (nobody in his way)
		local g, V, h, p = take(t, n)
		BossObj.set_yaw(p, 0)
		for i, v in ipairs({ 0, 0, 1, 0 }) do BdxVM.poke(V.vm, WISH + 4 * i - 4, BdxVM.f2b(v)) end
		BdxVM.poke(V.vm, REC + 4, h)
		local function range(...) p.motion.rg = {}; for _, r in ipairs({ ... }) do p.motion.rg[#p.motion.rg + 1] = { r, 0, -1, {} } end end
		t.call(g, 1, 73, REC, WISH, BdxVM.f2b(0.7)); check.eq(p.hover ~= nil, true)
		local rate = require("kh2sora.core.params").turnSpeed.value
		local function frame(walk) -- what his script does in 252: sets him going by the wish in his record
			range(41, 47)
			if walk then t.call(g, 1, 111, REC, h + 16, BdxVM.f2b(30)) end
			local was = p.dir; t.step(1); return wrap(p.dir - was)
		end
		frame(false); check.near(p.dir, 0, 1e-6, "no way asked for: he looks where he did")
		check.near(frame(true), rate, 1e-6, "by his own speed"); frame(true)
		local d = p.dir; check.eq(d > rate * 1.5 and d < math.pi / 2, true)
		sw = 0; frame(false); check.near(p.dir, d + rate, 1e-6, "let go: on to the last way")
		for _ = 1, 30 do frame(false) end; check.near(p.dir, math.pi / 2, 1e-6)
		sx, sz, sw = 0, -1, 1
		for _ = 1, 30 do frame(true) end; check.near(math.abs(p.dir), math.pi, 1e-6, "round again")
		local place = BossRun.holds(t.run)[n].place
		check.near(math.abs(place.yaw), math.pi, 1e-6, "told to the server"); check.near(V.boss.attach_face, p.dir, 1e-6, "what he carries goes with him")
		for i = 1, n - 1 do check.eq(BossRun.holds(t.run)[i], nil) end
		-- range 41 without 47 holds him as he looks
		range(41); sx, sz = 1, 0; t.step(1)
		local held = p.dir
		range(41); t.call(g, 1, 111, REC, h + 16, BdxVM.f2b(30)); t.step(1); check.near(p.dir, held, 1e-6, "range 41 alone")
		-- Eclipse, Magna Storm: obj_idle, then one obj_wish_dir (WISH: straight ahead); the stick is nobody's
		t.call(g, 1, 74, REC); t.call(g, 1, 4, REC, WISH)
		for _ = 1, 30 do range(3, 13); t.step(1) end
		check.near(p.dir, 0, 1e-6, "to him it is meant for, whatever the stick says")
		no_error(t)
	end
end)

check.run("one object, one hook: the new one ends the old, whichever script began it (EXE)", function()
	local t = F.fight({ at = { { 0, 0 } }, edit = weapon })
	local g, V, h = take(t, 1)
	local function hooks() local n = 0; for _, th in ipairs(V.vm.threads) do if th.hook_on == h then n = n + 1 end end return n end
	BdxVM.poke(V.vm, REC + 4, h)
	t.call(g, 1, 112, REC, F.LOWN.ever, 0); t.step(1); check.eq(hooks(), 1)
	t.call(g, 1, 112, REC, F.LOWN.ever, 0); t.step(1); check.eq(hooks(), 1)
	BdxVM.poke(V.vm, REC + 4, g); t.call(g, 1, 112, REC, F.LOWN.ever, 0); t.step(1)
	check.eq(hooks(), 1, "another object's is its own")
end)

check.run("what he carries is where the root of his hold has him, once; his next hold begins there too, and what is cut short ends there", function()
	local function track(up, ahead) -- (up and ahead by frame 10, then still; the build's shape: 0-based, by the GFR)
		local r = { x = {}, y = {}, z = {}, yaw = {} }
		for f = 0, 20 do r.x[f], r.y[f], r.z[f], r.yaw[f] = 0, up * math.min(f, 10) / 10, ahead * math.min(f, 10) / 10, 0 end
		return r
	end
	local t = F.fight({ at = { { 0, 0 } }, edit = function(def)
		weapon(def)
		def.kin[F.GEAR].captures[242] = { len = 20, loop_top = -1, root = track(30, 40) }
		def.kin[F.GEAR].captures[243] = { len = 20, loop_top = -1, root = track(0, 100) }
		def.kin[F.GEAR].motions[5] = { len = 20, loop_top = -1, root = track(30, 40) } -- the weapon's own half has the same way in it (DATA)
	end })
	t.run.boss.pos.z = -2000 -- (not in his way)
	local g, V, h, p = take(t, 1, 242)
	BossObj.set_yaw(p, 0); BossObj.motion_start(V.boss, 5, 0)
	t.step(12)
	check.near(p.pos.x, 0, 1e-6, "he himself stays until it is over")
	check.near(V.boss.pos.z, 40, 1e-3, "ahead, once"); check.near(V.boss.pos.y, -30, 1e-3, "up")
	check.eq(t.call(g, 1, 29, g, h, 243, 0) > 0, true)
	check.near(p.pos.z, 40, 1e-3); check.near(p.pos.y, -30, 1e-3, "from there on, in the air")
	t.step(5); check.eq(p.pos.z >= 40, true)
	BossRun.let_go(t.run, 1)
	check.eq(p.pos.z > 60, true, "cut short: where its motion had him: " .. p.pos.z)
end)

check.run("a fighter's guard on his window: his act hears of it, and turns to the one who guarded (DATA B_EX160_LV99.bdx L5702)", function()
	local t = F.fight({ at = { { 100, 0 }, { 300, 0 }, { 0, 300 }, { 0, -300 } }, edit = weapon })
	local o, heard = t.run.boss, nil
	o.act_row = { args = { 0, 0, 0, 0, 0, 0 } }; o.act_th = {}
	check.eq(BossObj.hears_met(o), false)
	o.act_row.args[6] = 77; check.eq(BossObj.hears_met(o), true)
	o.act_th = nil; check.eq(BossObj.hears_met(o), false, "none runs"); o.act_th = {}
	local real = BossObj.reflected
	BossObj.reflected = function(b, r) if b == o then heard = { BossFight.id_of(t.run.fight, BossFight.handle(t.run.fight, t.run.fight.used)), r.mine }; o.act_th = { "answer" } end end
	local r = { handle = 4242, atkp_row = 100, motion = true, body = o.handle, key = "k", group = 1, shapes = {}, serial = 1 }
	BossRun.report_block(t.run, r, 3, { id = 3, r = r, row = 100 }, "window")
	BossObj.reflected = real
	check.eq(heard and heard[1], 3); check.eq(heard[2], 4242)
	check.eq(t.run.fight.face and t.run.fight.face.id, 3); check.eq(t.run.fight.used, nil)
end)

check.run("a point on a bone his own file knows (def.points): the frame that is reached, turned with him; none = as before", function()
	local t = F.fight({ at = { { 100, 0 } } })
	local o = t.run.boss
	BossObj.motion_start(o, 3, 0); BossObj.set_yaw(o, 0); o.pos.x, o.pos.y, o.pos.z = 10, 0, 20
	check.eq(BossObj.fixed_point(o, 379), nil)
	o.def.points = { [379] = { [3] = { { 5, 1, 2, 3 }, { 20, 0, 0, 100 } } } }
	local x, y, z = BossObj.fixed_point(o, 379)
	check.near(y, -2, 1e-6); check.near(math.abs(z - 20), 3, 1e-6)
	local s = z - 20 > 0 and 1 or -1
	check.eq(s, 1, "ahead of him")
	o.motion.t = 19; x, y, z = BossObj.fixed_point(o, 379); check.near(z, 120, 1e-6)
	BossObj.set_yaw(o, math.pi / 2); x, y, z = BossObj.fixed_point(o, 379); check.near(x, 110, 1e-6); check.near(z, 20, 1e-6)
	check.eq(BossObj.fixed_point(o, 1), nil)
end)

check.run("his own file's word against a press (def.refuse), and his script as the fight lies (def.prog)", function()
	local no, seen = true, nil
	local t = F.fight({ at = { { 10, 0 } }, edit = function(def)
		weapon(def)
		def.refuse = function(run, id, cmd) return no and "taken:" .. id .. ":" .. cmd or nil end
		def.prog = function(bytes, dir) seen = dir; return nil end
	end })
	check.eq(seen ~= nil, true)
	t.call(t.run.boss.handle, 1, 3); t.step(2)
	check.eq((BossCmd.view(t.run.fight, 1)), 682)
	local ok, why = BossRun.press(t.run, 1, 682); check.eq(ok, false); check.eq(why, "taken:1:682")
	no = false; check.eq((BossRun.press(t.run, 1, 682)), true)
end)

check.run("the damage record names the way of the blow for him whose script reads it (def.hit_dir; DATA B_EX160_LV99.bdx L1213)", function()
	local t = F.fight({ at = { { 300, 0 } }, edit = function(def) weapon(def); def.hit_dir = true end })
	local Battle, was, got = require("kh2sora.core.bdxcall.battle"), nil, nil
	was = Battle.damage_rec
	Battle.damage_rec = function(vm, r, a, o, im, atk, x) got = x and x.dir; return was(vm, r, a, o, im, atk, x) end
	BossRun.hit_boss(t.run, 1, 10, 0, 1)
	Battle.damage_rec = was
	check.near(got and got[1] or 0, -1, 1e-6, "from the fighter to him"); check.near(got[2], 0, 1e-6)
end)
