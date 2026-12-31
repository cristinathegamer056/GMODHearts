-- Data Xigbar on the plain floor (four members plan, G1): his rows, the calls of later stages that answer harmlessly, shots that go back to him, his arms' portals, KH2's places turned with the
-- fight. Scripts and numbers of our own (tests/lib/seph_fix.lua); his real script only with KH2SORA_XIGBAR_GEN = a build's gen/boss_xigbar.lua (never in git)
local check = require("lib.check")
local Room = require("kh2sora.core.xigbar_room")
local F = require("lib.seph_fix")
require("kh2sora.core.bdxcall.org")
local Calls = require("kh2sora.core.bdxcall.xigbar")
local BdxVM, BdxCall, BossGen = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall"), require("kh2sora.core.bossgen")
local BossRun, BossFight, BossObj, BossDraw = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossdraw")
local BossKin, Ring, Xigbar = require("kh2sora.core.bosskin"), require("kh2sora.core.ring"), require("kh2sora.core.boss_xigbar")
local W, f2b = F.W, BdxVM.f2b
local REC, V = W + 400, W + 300
local function circle(n) local at = {}; for i = 1, n do at[i] = { 300 * math.cos(i), 300 * math.sin(i) } end return at end
local function gen() return { v = 1, ai = "x", motions = { [0] = { len = 10, loop_top = 0 } }, fx = { el = {} }, sheets = {} } end

check.run("his rows: the room's size and a smaller one for a map without that much ground; where he stops himself; his arms are a body of his script with a sheet of its own", function()
	local d = BossGen.def("xigbar", gen())
	check.eq(d.ring, 1800); check.eq(d.ring_less, 780); check.eq(d.stop, 690); check.eq(d.stop_self, true); check.eq(d.leap, 2000)
	check.eq(BossGen.stop("xigbar", 709), 690)
	local k = d.kin[2501]
	check.eq(k.name, "xigbar"); check.eq(k.sheet, "own"); check.eq(k.motions, nil, "his own script and motions")
	check.eq(d.returns, true); check.eq(d.bg_rows[1202], true);
	for _, n in ipairs({ "roxas", "axel", "sephiroth", "saix", "xaldin", "larxene" }) do
		local o = BossGen.def(n, gen()); check.eq(o.returns, nil, n); check.eq(o.instead, nil, n); check.eq(o.places, nil, n)
		check.eq(o.ring_less, ({ saix = 1096, xaldin = true, larxene = true })[n], n .. ": his own word on a small map, or none")
	end
end)

-- D-BOSS-544: a shot `row` that starts at (0, y, 0) and goes (30, dy, 0) a GFR until his script's test says that it met something -> GFR, how low it came
local function flown(row, y, dy, o)
	o = o or {}
	o.edit = function(d)
		d.tables.atkp[row] = { power = 25, type = 0, react = 3, flags = 1, effect = o.effect }
		local b = BossGen.def("xigbar", gen())
		d.bg_rows, d.bg_shows = b.bg_rows, not o.published and b.bg_shows or nil
	end
	o.at = { { 5000, 5000 } }
	local t = F.run({ { "push.s", y }, { "pop.wp", 20 }, { "push.s", 1 }, { "pop.wp", 28 }, { "push.wp", 0 }, { "push", row }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 60 },
		{ "push.d.wp", 60 }, { "push.s", 50 }, { "push.s", 0 }, { "syscall", 2, 11 },
		"fly", { "push.d.wp", 60 }, { "syscall", 2, 14 }, { "bnez", "met" }, { "push.d.wp", 60 }, { "push.wp", 16 }, { "syscall", 2, 12 },
		{ "push.d.wp", 16 }, { "push.s", 30 }, { "add.s" }, { "pop.wp", 16 }, { "push.d.wp", 20 }, { "push.s", dy }, { "add.s" }, { "pop.wp", 20 }, { "halt" }, { "b", "fly" },
		"met", { "push", 1 }, { "pop.wp", 64 }, { "push.d.wp", 60 }, { "syscall", 2, 13 } }, o)
	local n = 0
	while t.word(64) == 0 and n < 180 do t.step(1); n = n + 1 end
	return n, t.fl(20), t
end

check.run("D-BOSS-544: a red shot that misses is over where it meets the floor, and so is one sent back; it does not go under it", function()
	for _, row in ipairs({ 1200, 1201, 1319, 1320, 1204, 1705 }) do
		local n, y = flown(row, -350, 40)
		check.eq(n < 13, true, row .. ": over after " .. n .. " GFR"); check.eq(y < 90, true, row .. ": as low as " .. y)
	end
	check.eq(flown(1200, -350, 0), 180, "over the floor it flies on")
end)

-- EXE (Epic EXE to EXE): key 0x100 on a floor, 2 elsewhere, of the attack's effect file, at the place, turned to what it met (EXE)
check.run("D-BOSS-567: where a shot meets the map it says so once: its EffectOnHit, the place, and which way the ground or the wall looks", function()
	local function said(t) return t.ev("hit_bg") end
	local function eff(o) o = o or {}; o.effect = 2; return o end
	local n, y, t = flown(1200, -350, 40, eff())
	local e = said(t)
	check.eq(#e, 1); check.eq(e[1][2], 2); check.near(e[1][4], 0, 1e-3); check.near(e[1][6], math.pi / 2, 1e-6, "on its back"); check.eq(e[1][8], true)
	local function wall(a, b) if a.x < 300 and b.x >= 300 then return true, { x = 300, y = a.y, z = 0 }, { x = -1, y = 0, z = 0 } end return false end
	n, y, t = flown(1200, -350, 0, eff({ world = { line = wall } }))
	e = said(t)
	check.eq(#e, 1); check.near(e[1][3], 300, 1e-3); check.near(e[1][6], 0, 1e-6); check.near(e[1][7], -math.pi / 2, 1e-6); check.eq(e[1][8], false)
	n, y, t = flown(1200, -350, 40); check.eq(#said(t), 0, "EffectOnHit 0: nothing")
	n, y, t = flown(1200, -350, 40, eff({ published = true })); check.eq(#said(t), 0, "a boss that is out: as he was")
	check.eq(BossGen.def("xaldin", gen()).bg_shows, true)
	for _, k in ipairs({ "roxas", "axel", "sephiroth" }) do check.eq(BossGen.def(k, gen()).bg_shows, nil, k) end
end)

check.run("D-BOSS-544: a wall ends a red shot; the scope's shots come from beyond the map's walls (his ledge), so only a floor ends those", function()
	local function wall(a, b) if a.x < 300 and b.x >= 300 then return true, { x = 300, y = a.y, z = 0 }, { x = -1, y = 0, z = 0 } end return false end
	for _, row in ipairs({ 1200, 1201, 1319 }) do check.eq(flown(row, -350, 0, { world = { line = wall } }) < 15, true, row) end
	for _, row in ipairs({ 1204, 1705 }) do
		check.eq(flown(row, -350, 0, { world = { line = wall } }), 180, row)
		check.eq(flown(row, -350, 0, { world = { line = function(a) return true, a, nil, true end } }), 180, row .. ": begun inside something")
	end
end)

check.run("the calls of the scope and of Warp Snipe answer without one, and change nothing (what they do: tests/test_xigbar_snipe.lua)", function()
	for _, c in ipairs({ { 1, 36 }, { 1, 37 } }) do
		local r = BdxCall.get(c[1], c[2])
		check.eq(r ~= nil, true, c[1] .. "," .. c[2]); check.eq(r.tag, "GUESS")
	end
	local t = F.run({}, {})
	local n = #t.boss.events
	F.call(t, 1, 37, { 5 }); check.eq(t.fight.bg[5], true); F.call(t, 1, 36, { 5 }); check.eq(t.fight.bg[5], nil)
	check.eq(#t.boss.events, n + 2, "said once each, for the rooms' task")
	check.eq(F.call(t, 1, 166, { V }), 0); check.eq(F.call(t, 2, 52, { 0 }), 0, "nobody took a shot");
	local x, y = F.get(t, F.call(t, 1, 316, { V })); check.eq(x == x and y == y, true)
	for _, c in ipairs({ { 1, 305 }, { 1, 306 } }) do local a, b, d = F.get(t, F.call(t, c[1], c[2], {})); check.eq(a == a and b == b and d == d, true) end
	for _, c in ipairs({ { 1, 281, { REC, 200 } }, { 1, 283, {} }, { 1, 290, { 0, 3 } }, { 1, 312, { 0 } }, { 1, 313, { 0 } }, { 1, 314, { V } }, { 1, 315, { 0, 0, 0 } }, { 2, 51, { 0, REC, 492, 150, 0 } }, { 7, 34, { 0, REC } } }) do F.call(t, c[1], c[2], c[3]) end
	check.eq(#t.boss.events, n + 2)
end)

check.run("his script shows another piece of the map: the shape's number of ours, said once; hidden pieces and his unseen walls say nothing", function()
	local t = F.run({}, {})
	local st = require("kh2sora.core.xigbar_link").state(t.fight)
	local function said() local l = {}; for _, e in ipairs(BossObj.drain(t.boss)) do if e[1] == "shape" then l[#l + 1] = e[2] end end return table.concat(l, " ") end
	said()
	for _, n in ipairs({ 2, 3, 4, 7 }) do F.call(t, 1, 36, { n }) end
	check.eq(said(), ""); F.call(t, 1, 37, { 7 }); F.call(t, 1, 36, { 8 }); check.eq(said(), "2"); check.eq(st.shape, 2)
	F.call(t, 1, 37, { 2 }); F.call(t, 1, 37, { 8 }); F.call(t, 1, 36, { 7 }); check.eq(said(), "0"); check.eq(st.shape, 0)
end)

-- a shot of the fighter `who`, as his script makes one when his own was sent back
local function back(t, who, x, z)
	F.rec(t, REC, t.h(who))
	local a = F.call(t, 2, 10, { REC, 1319, -1, 0 })
	F.call(t, 2, 11, { a, f2b(20), 0 }); F.call(t, 2, 12, { a, F.vec(t, V, x, -100, z) })
	return a
end
local function rows(d) d.tables.atkp[1319] = { power = 50, react = 3, refself = 0 } end
check.run("a shot sent back is the hit of who sent it, on him, once; his script hears of it. Only a boss with `returns` (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = F.run({}, { at = circle(n), edit = function(d) rows(d); d.returns = true end })
		t.step(2)
		check.eq(BossRun.thrown(t.run), false)
		local a = back(t, n, 500, 500)
		check.eq(BossRun.thrown(t.run), true); check.eq(#BossRun.thrown_hits(t.run), 0, "still on its way")
		local p = t.boss.pos
		F.call(t, 2, 12, { a, F.vec(t, V, p.x, p.y - 100, p.z) })
		local h = BossRun.thrown_hits(t.run)
		check.eq(#h, 1); check.eq(h[1].id, n); check.eq(h[1].row, 1319)
		check.eq(#BossRun.thrown_hits(t.run), 0, "once")
		check.eq(#BossRun.hits(t.run), 0, "nobody's own shot hurts the friends")
	end
	local t = F.run({}, { edit = rows })
	t.step(2); back(t, 1, 0, 0); check.eq(BossRun.thrown(t.run), false)
end)
check.run("who sends it back: the target of its flight is he, whoever else is there; without `returns` as ever", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = F.run({}, { at = circle(n), edit = function(d) d.returns = true end })
		t.step(1)
		for i = 1, n do
			F.rec(t, REC, t.h(i))
			check.eq(BdxVM.peek(t.vm, F.call(t, 2, 23, { REC })), t.boss.handle)
		end
		F.rec(t, REC, t.boss.handle); check.eq(BdxVM.peek(t.vm, F.call(t, 2, 23, { REC })) ~= t.boss.handle, true, "his own: a fighter")
	end
	local t = F.run({}, { at = circle(4) }); t.step(1); F.rec(t, REC, t.h(2)); check.eq(BdxVM.peek(t.vm, F.call(t, 2, 23, { REC })) ~= t.boss.handle, true)
end)

check.run("obj_is_culling: what the glue says of his target's view; without it he is always in the picture", function()
	local t = F.run({}, {})
	F.rec(t, REC, t.boss.handle)
	check.eq(F.call(t, 1, 56, { REC }), 0)
	local asked; t.run.ctx.culled = function(o) asked = o; return true end
	check.eq(F.call(t, 1, 56, { REC }), 1); check.eq(asked, t.boss)
	t.run.ctx.culled = function() return false end; check.eq(F.call(t, 1, 56, { REC }), 0)
end)

check.run("Xigbar.sees: in the picture of one who looks that way, not behind him; turned with his view, up and down too", function()
	local see = Xigbar.sees
	check.eq(see(0, 0, 0, 0, 0, 500, 0, 0), true); check.eq(see(0, 0, 0, 0, 0, -900, 0, 0), false, "behind him and his camera")
	check.eq(see(0, 0, 0, 90, 0, 0, 500, 0), true); check.eq(see(0, 0, 0, 90, 0, 0, -900, 0), false)
	check.eq(see(0, 0, 0, 0, 0, 100, 900, 0), false, "far to the side"); check.eq(see(0, 0, 0, 0, 0, 100, -900, 0), false)
	check.eq(see(0, 0, 0, 0, 0, 200, 0, 900), false, "high over him"); check.eq(see(0, 0, 0, 0, -60, 200, 0, 700), true, "he looks up")
	check.eq(see(0, 0, 0, 0, 0, -20, 0, 0), true, "between him and the camera behind him")
end)

check.run("a bone of his whose way the build knows: a point and a way along its x axis, turned with him; an effect on it starts at its muzzle", function()
	local t = F.run({}, { edit = function(d)
		local k = { [0] = 10, 20, 30, 0, 0, 1 }; for f = 1, 200 do for i = 0, 5 do k[6 * f + i] = k[i] end end
		d.motions[0].bones = { [235] = k }; d.fx.el[91] = { loop = false, total = 40, bone = 235, off = { 72, 0, 0 }, flags = 3 }
	end })
	BossObj.motion_start(t.boss, 0, 0, 0)
	F.rec(t, REC, t.boss.handle)
	for _, yaw in ipairs({ 0, 1.2 }) do
		BossObj.set_yaw(t.boss, yaw)
		local fx, _, fz = math.sin(yaw), 0, math.cos(yaw)
		local x, y, z = F.get(t, F.call(t, 1, 83, { REC, 235, F.vec(t, V, 1, 0, 0, 0) })); check.near(x, fx, 1e-3); check.near(y, 0, 1e-3); check.near(z, fz, 1e-3)
		local h = require("kh2sora.core.bossfx").start(t.boss, 91, "bind"); require("kh2sora.core.bossfx").age(t.boss, 1)
		local p = t.boss.fx[h].pos
		check.near((p[1] - t.boss.pos.x) * fx + (p[3] - t.boss.pos.z) * fz, 30 + 72, 1e-3, "ahead"); check.near(p[2], t.boss.pos.y - 20, 1e-3)
	end
end)

check.run("KH2's places of the room lie as the fight does, and where the changed floor is not there no farther out than he may walk; what his script reckons from where he is stays", function()
	local function at(dir, pc, x, y, z)
		local t = F.run({}, { dir = dir, edit = function(d) d.places = { { 100, 200 }, { 300, 400 } }; d.stop = 690 end })
		Room.follow(t.run.ctx, t.def.places[1], { x = 0, y = 0, z = 0, r = 709 }, t.def.stop, function() end)
		F.rec(t, REC, t.boss.handle)
		F.call(t, 1, 148, { REC, F.vec(t, V, x, y, z) }, { pc = pc })
		local p = t.boss.pos
		return p.x, p.y, p.z
	end
	for _, dir in ipairs({ 0, 1.1, -2.5 }) do
		local x, y, z = at(dir, 150, 100, -200, 300)
		local wx, wy, wz = Ring.turned(dir, 100, -200, 300)
		check.near(x, wx, 0.01); check.near(y, wy, 0.01); check.near(z, wz, 0.01)
		x, y, z = at(dir, 150, 1200, -200, 150)
		check.near(math.sqrt(x * x + z * z), 690, 0.01); check.near(y, -200, 0.01)
		wx, _, wz = Ring.turned(dir, 1200, 0, 150); check.near(x / z, wx / wz, 1e-4, "in that direction")
		x, y, z = at(dir, 350, 0, -800, 1900); check.near(math.sqrt(x * x + z * z), 1900, 0.01, "his ledge")
		x, y, z = at(dir, 250, 100, -200, 300); check.eq(x, 100); check.eq(y, -200); check.eq(z, 300)
	end
end)

check.run("bg_get_random_pos where the ring has not KH2's walls: no place behind them; a ring with their line needs none of it", function()
	for _, dir in ipairs({ 0, 3 }) do
		local t = F.run({}, { edit = function(d) d.walls = 780 end })
		for i = 1, 60 do
			local x, _, z = F.get(t, F.call(t, 1, 247, { F.vec(t, V, 600 * math.sin(dir + i), -100, 600 * math.cos(dir + i)), f2b(400), f2b(600) }))
			check.eq(x * x + z * z <= 780 ^ 2, true, x .. " " .. z)
		end
	end
	check.eq(F.run({}, {}).run.ctx.walls, nil)
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 600 }); w.edged = true
	check.eq(F.run({}, { world = w, edit = function(d) d.walls = 780 end }).run.ctx.walls, nil)
end)

check.run("an act that is not there yet: another one in its place", function()
	local t = F.run({}, { edit = function(d) d.instead = { scope_start = "again" } end })
	t.boss.vm, t.boss.acts = t.boss.vm or t.vm, nil
	local got
	local keep = BossObj.act_start; BossObj.act_start = function(_, n) got = n; return true end
	t.run.ctx.act_start(t.boss, "scope_start", {}); check.eq(got, "again"); t.run.ctx.act_start(t.boss, "atk_shot", {}); check.eq(got, "atk_shot")
	BossObj.act_start = keep
	check.eq(F.run({}, {}).run.ctx.act_start, nil)
end)

check.run("what his script writes into a fighter's object (16 bytes at +32) is not in anybody else's record", function()
	local t = F.run({}, { at = circle(8) })
	for i = 1, 8 do for k = 32, 44, 4 do BdxVM.poke(t.vm, t.h(i) + k, 0) end end
	for i = 1, 8 do check.eq(BdxVM.peek(t.vm, t.h(i) + 4), t.h(i), i) end
end)

------------------------------------------------------------------ his real script
local path = os.getenv("KH2SORA_XIGBAR_GEN")
local real = path and path ~= "" and dofile(path) or nil
check.run("nothing hits him while his flag 8 is on (the change of the room and the way back): no damage, no reaction, but the karma of it; the others' flag 8 is not asked", function()
	for _, mine in ipairs({ true, false }) do
		local t = F.run({}, { edit = function(d) d.shield_flag = mine and BossGen.def("xigbar", gen()).shield_flag or nil end })
		t.step(2); BossObj.set_flag(t.boss, 8)
		local a = t.fight.sheet_addr
		local before, karma = BdxVM.peek(t.vm, a), t.fight.karma or 0
		local ok, _, safe = BossRun.hit_boss(t.run, 1, 10, 5, 3, {})
		check.eq(ok, not mine); check.eq(safe, mine and "safe" or nil); check.eq(BdxVM.peek(t.vm, a), mine and before or before - 10); check.near(t.fight.karma - karma, 5, 1e-6)
		BossObj.reset_flag(t.boss, 8); check.eq((BossRun.hit_boss(t.run, 1, 10, 5, 3, {})), true)
	end
end)

check.run("the break-out check that another fighter's hit left due does not cut off the change either (it would leave him with flag 8 for good); with the flag off it comes, a boss without shield_flag is not asked", function()
	local was, n = BossFight.revenge_check, 0
	BossFight.revenge_check = function() n = n + 1 return false end
	local ok, err = pcall(function()
		for _, c in ipairs({ { true, true, 0 }, { true, false, 1 }, { false, true, 1 } }) do
			local t = F.run({}, { edit = function(d) d.shield_flag = c[1] or nil; d.motions[10] = { len = 200 } end })
			t.step(2); n = 0
			BossObj.motion_start(t.boss, 10, 0); t.boss.acts = t.boss.acts or {}; t.boss.acts[BossFight.REVENGE] = {}
			t.boss.hurt_due = { at = (t.boss.clock or 0) + 1, by = 1 }
			if c[2] then BossObj.set_flag(t.boss, 8) end
			t.step(4); check.eq(n, c[3], tostring(c[1]) .. " " .. tostring(c[2]))
		end
	end)
	BossFight.revenge_check = was
	if not ok then error(err, 0) end
end)

local function fight(n, o)
	o = o or {}
	local def = assert(BossGen.def("xigbar", real))
	local t = { at = circle(n), acts = {}, sent = 0, log = {} }
	local ids = {}; for i = 1, n do ids[i] = i end
	t.run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", level = 99, fighters = ids, rng = o.seed or 3, registry = BdxCall, dir = o.dir, world = Ring.world({ x = 0, y = 0, z = 0, r = 709, stop = 272 }),
		pos = function(id) local p = t.at[id]; return p[1], p[3] or 0, p[2] end,
		log = function(l) if l:find("^BDX") and not l:find("guess") and not l:find("^BDX say") or l:find("^CALL") then t.log[#t.log + 1] = l end end })
	if o.culled ~= nil then t.run.ctx.culled = function() return o.culled end end
	function t.go(frames, how, each)
		for f = 1, frames do
			BossRun.begin_tick(t.run); BossRun.frame(t.run)
			for _, h in ipairs(BossRun.hits(t.run)) do
				local k = how and how(h)
				if k then if BossRun.report_block(t.run, h.r, h.id, h, k) then t.sent = t.sent + 1 end else BossRun.report_hit(t.run, h.r, h.id, h) end
			end
			for _, h in ipairs(BossRun.thrown_hits(t.run)) do
				t.met = t.met or {}; t.met[h.row] = (t.met[h.row] or 0) + 1; t.by = h.id
				BossRun.hit_boss(t.run, h.id, 1, 1, 3, { atkp = h.row, h = t.run.boss.handle })
			end
			if each and each(f) then break end
			BossRun.end_frame(t.run)
			local a = t.run.boss.act; if a then t.acts[a] = (t.acts[a] or 0) + 1 end
		end
		return t
	end
	return t
end
if not real then print("SKIP his real script: KH2SORA_XIGBAR_GEN is not set") return end

check.run("REAL: his script asks for nothing that has no answer", function()
	check.eq(table.concat(BdxCall.missing(BdxVM.load(real.ai)), " "), "")
end)
check.run("REAL: he is out of his target's picture: his arms come through a portal and shoot; seen again: he shoots himself. The arms are gone afterwards (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t, most = fight(n, { culled = true }), 0
		local slots = {}
		t.go(2500, nil, function() local l = BossKin.list(t.run.kin); most = math.max(most, #l); for _, e in ipairs(l) do slots[e.o.motion.slot] = true; if not e.lead then check.eq(e.full, false) end end end)
		check.eq(most, 2, "never more than one pair"); check.eq(slots[211], true, "he holds his arms in"); check.eq(slots[212] or slots[213], true); check.eq(slots[221] or slots[222] or slots[223], nil)
		check.eq(#t.log, 0, table.concat(t.log, " | "))
		local u, two = fight(n, { culled = false }), 0
		u.go(2500, nil, function() two = math.max(two, #BossKin.list(u.run.kin)) end); check.eq(two, 1)
	end
end)
check.run("REAL: Guard and Reflect send his shots back (Type 0), they fly to him and stun him, whoever of the many it was; after six he answers", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, kind in ipairs({ "window", "barrier" }) do
			local t = fight(n, { culled = false })
			t.go(4000, function(h) return h.row ~= 1202 and kind or nil end, function() return t.met and (t.met[1319] or 0) >= 6 and t.acts.reflect_counter end)
			check.eq(t.sent > 5, true, kind .. " " .. t.sent); check.eq(t.met ~= nil and t.met[1319] >= 6, true, "they reach him")
			check.eq(t.acts.reflect_counter ~= nil, true); check.eq(#t.log, 0, table.concat(t.log, " | "))
		end
	end
end)
check.run("REAL: the marks of his changed rooms are turned with the fight and, in a build without them, stay on the plain floor (his scope's ledge is none of them)", function()
	for _, dir in ipairs({ 0, 2 }) do
		local t, seen = fight(1, { dir = dir }), 0
		Room.follow(t.run.ctx, BossGen.def("xigbar", real).places[1], { x = 0, y = 0, z = 0, r = 709 }, 690, function() end) -- (a build without his rooms: sv_xigbar_room.lua)
		t.go(3000, nil, function() local p = t.run.boss.pos; if t.run.boss.act == "change_space" then seen = seen + 1 end; if tostring(t.run.boss.act):find("^scope") then return end; check.eq(p.x * p.x + p.z * p.z <= 782 ^ 2, true, "out of reach " .. p.x .. " " .. p.z) end)
		check.eq(seen > 0, true)
	end
end)
