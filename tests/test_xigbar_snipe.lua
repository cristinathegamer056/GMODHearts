-- Xigbar's scope, Break and Warp Snipe on the server (four members plan, G3, lane S): core/bdxcall/xigbar.lua, core/xigbar_snipe.lua, sv_xigbar_scope.lua. Scripts and numbers of our own; his real
-- script only with KH2SORA_XIGBAR_GEN = a build's gen/boss_xigbar.lua (never in git)
local check = require("lib.check")
local F, X = require("lib.seph_fix"), require("lib.xigbar_fix")
require("kh2sora.core.bdxcall.org")
local Calls = require("kh2sora.core.bdxcall.xigbar")
local BdxVM, BdxCall, BossGen = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall"), require("kh2sora.core.bossgen")
local BossRun, BossFight, BossObj, BossCmd = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bosscmd")
local Link, Snipe, Ring = require("kh2sora.core.xigbar_link"), require("kh2sora.core.xigbar_snipe"), require("kh2sora.core.ring")
local W, f2b, b2f = F.W, BdxVM.f2b, BdxVM.b2f
local REC, V = W + 400, W + 300
local function circle(n) local at = {}; for i = 1, n do at[i] = { 300 * math.cos(i), 300 * math.sin(i) } end return at end
local function fight(n, o)
	o = o or {}; o.at = circle(n)
	local t = F.run({}, o)
	t.step(1); t.st = Link.state(t.fight)
	t.id = BossFight.pick_target(t.fight)
	F.rec(t, REC, t.boss.handle)
	return t
end
local function begin(t) t.boss.act = "scope_start"; F.call(t, 1, 281, { REC, f2b(200) }) end

check.run("every call of the scope and of Warp Snipe is the game's own now", function()
	for _, c in ipairs({ { 1, 281 }, { 1, 283 }, { 1, 285 }, { 1, 290 }, { 1, 305 }, { 1, 306 }, { 1, 312 }, { 1, 313 }, { 1, 314 }, { 1, 315 }, { 1, 316 }, { 2, 51 }, { 2, 52 }, { 7, 34 }, { 1, 166 } }) do
		local tag = BdxCall.get(c[1], c[2]).tag
		check.eq(tag:find("^EXE") ~= nil, true, c[1] .. "," .. c[2] .. " " .. tag)
	end
	check.eq(BossGen.def("xigbar", { v = 1, ai = "x", motions = {}, fx = { el = {} }, sheets = {} }).instead, nil, "his scope is chosen")
end)

check.run("camera_begin_scope: the screen of whom he aims at, his for the whole view; numbers as KH2 sets them; the setters; its end (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = fight(n); begin(t)
		local s = t.st.scope
		check.eq(s.who, t.id); check.eq(s.t0, t.fight.now); check.eq(s.height, 200); check.eq(s.closeup, Link.CLOSEUP); check.eq(s.zoom, Link.ZOOM)
		F.call(t, 1, 313, { f2b(150) }); F.call(t, 1, 312, { f2b(0.4) }); F.call(t, 1, 314, { F.vec(t, V, 10, -100, 30) })
		check.eq(s.closeup, 150); check.near(s.zoom, 0.4, 1e-6); check.eq(s.at.x, 10); check.eq(s.at.y, -100); check.eq(s.at.z, 30)
		for i = 1, n do t.fight.last_hitter = i; F.call(t, 2, 10, { REC, 1204, -1, 0 }); check.eq(BossFight.pick_target(t.fight), t.id, "his own shots do not change it") end
		F.call(t, 1, 283, {}); check.eq(t.st.scope, nil)
	end
end)

check.run("camera_eye, camera_at: what the last picture had, not what was set in this frame", function()
	local t = fight(1); begin(t)
	F.call(t, 1, 313, { f2b(150) }); F.call(t, 1, 312, { f2b(0.4) }); F.call(t, 1, 314, { F.vec(t, V, 0, 0, 1000) })
	local was = t.st.eye
	t.step(1)
	local p = t.boss.pos
	F.rec(t, REC, t.boss.handle)
	F.call(t, 1, 314, { F.vec(t, V, 500, 0, 0) }) -- (set now, seen in the next picture)
	local x, y, z = F.get(t, F.call(t, 1, 306, {})); check.eq(x, 0); check.eq(z, 1000)
	local ex, ey, ez = Link.eye(p.x, p.y - 200, p.z, 0, 0, 1000, 0.4, 150)
	x, y, z = F.get(t, F.call(t, 1, 305, {})); local a = (z - was[3]) / (ez - was[3]); check.near(a, 0.0875, 0.002, "on its way there (Link.soft)")
	check.near(y - was[2], a * (ey - was[2]), 0.01); check.near(x - was[1], a * (ex - was[1]), 0.01)
	t.step(1); x, y, z = F.get(t, F.call(t, 1, 306, {})); check.eq(x, 500)
	-- the picture: what the scope looks at is its middle
	local mx, my = F.get(t, F.call(t, 1, 316, { F.vec(t, V, 500, 0, 0) })); check.near(mx, 0, 0.01); check.near(my, 0, 0.01)
	mx = F.get(t, F.call(t, 1, 316, { F.vec(t, V, 500, 0, 900) })); check.eq(math.abs(mx) > 50, true)
end)

check.run("before the scope his cut's last picture is the camera: over his shoulder, the way he looks, wherever the fight lies", function()
	for _, yaw in ipairs({ 0, 1.3, -2.5 }) do
		local key = function(v) return { { 0, 0, v } } end
		local t = fight(1, { edit = function(d) d.cams = { ["10"] = { len = 30, shots = { { 0, 30, { key(-5), key(127), key(-95), key(-2), key(104), key(24), key(0), key(41) } } } } } end })
		t.boss.act = "scope_start"; BossObj.set_yaw(t.boss, yaw); t.boss.pos.y = -800
		local ex, ey, ez = F.get(t, F.call(t, 1, 305, {})); local lx, ly, lz = F.get(t, F.call(t, 1, 306, {}))
		check.near(ey, -927, 0.01); check.near(ly, -904, 0.01)
		local dx, dz = lx - ex, lz - ez
		check.eq((dx * math.sin(yaw) + dz * math.cos(yaw)) / math.sqrt(dx * dx + dz * dz) > 0.99, true)
	end
	local t = fight(1); t.boss.act = "scope_start" -- a build without his cuts: from him to his target
	local ex, _, ez = F.get(t, F.call(t, 1, 305, {})); local lx, _, lz = F.get(t, F.call(t, 1, 306, {})); check.eq((lx - ex) ^ 2 + (lz - ez) ^ 2 > 100, true)
end)

check.run("his pictures: the scope's on that screen, the change of the room on everybody's; each goes when it is over", function()
	local t = fight(4); begin(t)
	local h = F.call(t, 1, 285, { REC, 0 }); check.eq(h ~= 0, true)
	local p = t.st.pics[h]; check.eq(p.who, t.id); check.eq(p.seq, 0)
	F.call(t, 1, 315, { h, f2b(-7.9), f2b(12.6) }); check.eq(p.x, -7); check.eq(p.y, 12)
	t.step(5); F.call(t, 1, 290, { h, 2 }); check.eq(p.seq, 2); check.eq(p.t, t.fight.now)
	for _ = 1, 400 do t.step(1); Snipe.frame(t.run) end; check.eq(t.st.pics[h], p, "it runs on")
	F.call(t, 1, 283, {}); F.call(t, 1, 290, { h, 3 })
	for _ = 1, 28 do t.step(1); Snipe.frame(t.run) end; check.eq(t.st.pics[h], p)
	for _ = 1, 4 do t.step(1); Snipe.frame(t.run) end; check.eq(t.st.pics[h], nil)
	h = F.call(t, 1, 285, { REC, 4 }); check.eq(t.st.pics[h].who, nil)
	for _ = 1, 58 do t.step(1); Snipe.frame(t.run) end; check.eq(t.st.pics[h] ~= nil, true)
	for _ = 1, 4 do t.step(1); Snipe.frame(t.run) end; check.eq(t.st.pics[h], nil)
	F.call(t, 1, 290, { 12345, 3 }); F.call(t, 1, 315, { 0, 0, 0 })
end)

check.run("a command on a shot: offered to whom he aims at, only there; the press hands his script the shot, and the shot its own record", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = fight(n)
		local a = F.call(t, 2, 10, { REC, 1202, -1, 0 })
		F.call(t, 2, 51, { a, W + 88, 492, f2b(150), 0 })
		check.eq(t.fight.attacks[a].rc.cmd, 492); check.eq(F.call(t, 2, 52, { a }), W + 88)
		local far, q = { 5000, 5000 }, t.at[t.id]
		F.call(t, 2, 12, { a, F.vec(t, V, far[1], -60, far[2]) }); t.step(1); check.eq((BossCmd.view(t.fight, t.id)), 0)
		F.call(t, 2, 12, { a, F.vec(t, V, q[1] + 100, -60, q[2]) }); t.fight.pick = t.id; t.step(1)
		for i = 1, n do check.eq((BossCmd.view(t.fight, i)), i == t.id and 492 or 0) end
		check.eq(BossRun.press(t.run, t.id, 492), true)
		check.eq(F.call(t, 1, 166, { BossRun.AIM }), a); check.eq(F.call(t, 2, 52, { F.call(t, 1, 166, { BossRun.AIM }) }), W + 88)
		F.rec(t, REC, t.h(t.id)); F.call(t, 7, 34, { a, REC }); check.eq(t.fight.attacks[a].rc.owner, t.h(t.id))
	end
	local t = fight(1); check.eq(F.call(t, 2, 52, { 0 }), 0); check.eq(F.call(t, 1, 166, { 0 }), 0); F.call(t, 2, 51, { 0, W, 492, 0, 0 }); F.call(t, 7, 34, { 0, REC })
end)

check.run("the target is out in the middle of it: the view ends at once, he goes back to the fight for the others; those play on (4, 8 fighters)", function()
	for _, n in ipairs({ 4, 8 }) do
		for _, why in ipairs({ "dead", "left", "model", "ring" }) do
			local t = fight(n); begin(t)
			F.call(t, 1, 285, { REC, 0 })
			local got; local keep = BossObj.act_start; BossObj.act_start = function(_, a) got = a; return true end
			Snipe.frame(t.run); check.eq(got, nil); check.eq(t.st.scope ~= nil, true)
			BossFight.out(t.fight, t.id, why); Snipe.frame(t.run)
			BossObj.act_start = keep
			check.eq(got, "scope_end_self"); check.eq(t.st.scope, nil); check.eq(next(t.st.pics), nil); check.eq(t.fight.fixed ~= t.id, true)
			check.eq(BossFight.pick_target(t.fight) ~= t.id, true); check.eq(BossFight.pick_target(t.fight) ~= nil, true)
			t.boss.act = "scope_end_self"; check.eq(Snipe.control(t.run), 0, "his cut and the lost controls are nobody's")
		end
	end
	local t = fight(1); begin(t); BossFight.out(t.fight, 1, "dead"); Snipe.frame(t.run); check.eq(t.st.scope, nil, "the fight is lost")
end)

check.run("a blow throws him out of the act before the view: the controls come back at once, and his script's own end of it is run", function()
	local t = fight(4); t.boss.act = "scope_start"; F.call(t, 1, 42, { 0 }); Snipe.frame(t.run)
	local got; local keep = BossObj.act_leave; BossObj.act_leave = function(_, a) got = (got or "") .. a end
	Snipe.frame(t.run); check.eq(got, nil); check.eq(t.fight.control_off[0], true)
	t.boss.act = "mode_battle_boss"; Snipe.frame(t.run); Snipe.frame(t.run); BossObj.act_leave = keep
	check.eq(got, "scope_end_self", "once"); check.eq(t.fight.control_off[0], nil); check.eq(t.fight.fixed, nil)
	t.boss.acts = {}; BossObj.act_leave(t.boss, "scope_end_self")
end)

check.run("from the act's first frame on he is one fighter's: the blows of the others take HP and nothing else, his own count as ever (4, 8 fighters)", function()
	local BossChain = require("kh2sora.core.bosschain")
	for _, n in ipairs({ 4, 8 }) do
		local t = fight(n); check.eq(BossChain.spares(t.run, 1), false)
		t.boss.act = "scope_start"; Snipe.frame(t.run); check.eq(t.fight.fixed, t.id)
		for i = 1, n do check.eq(BossChain.spares(t.run, i), i ~= t.id) end
		BossFight.out(t.fight, t.id, "left"); Snipe.frame(t.run); check.eq(t.fight.fixed ~= t.id and t.fight.fixed ~= nil, true, "in the cut: the next one's")
		t.boss.act = "atk_shot"; Snipe.frame(t.run); check.eq(t.fight.fixed, nil); check.eq(BossChain.spares(t.run, t.id), false)
	end
end)

check.run("his ledge is as far out as KH2's on a small ring too, while the scope's acts run; afterwards the ring holds him as ever", function()
	local w = Ring.world({ x = 0, y = 0, z = 0, r = 300, stop = 270, leap = 2000 / 2.54 })
	local t = F.run({}, { at = circle(1), world = w }); t.step(1)
	local function out(act) t.boss.act = act; Snipe.frame(t.run); t.boss.pos.x, t.boss.pos.y, t.boss.pos.z = 0, -800, 1900; local x, _, z = w.move(t.boss, 0, 0, 0); return math.sqrt(x * x + z * z) end
	for _, a in ipairs({ "scope_start", "scope_end_self", "scope_end_player" }) do check.near(out(a), 1900, 0.5, a) end
	check.eq(out("atk_shot") < 800, true)
end)

check.run("his cuts: on his target's screen alone, at their place as the fight lies; the controls are taken from him alone, and come back when the cut ends", function()
	for _, dir in ipairs({ 0, 2.2 }) do
		local t = fight(4, { dir = dir, edit = function(d) d.cams = { ["00"] = { len = 240, shots = {} }, ["10"] = { len = 30, shots = {} } } end })
		t.boss.act = "scope_start"
		F.call(t, 1, 42, { 0 }); F.call(t, 1, 42, { 1 })
		check.eq(Snipe.control(t.run), t.id)
		Snipe.event(t.run, { "camera", "00", "room" })
		local c = BossRun.cams(t.run)
		for i = 1, 4 do check.eq(c[i] ~= nil, i == t.id) end
		c = c[t.id]; check.eq(c.name, "00"); check.eq(c.at[1], 0); check.near(c.dir, dir, 1e-6)
		for _ = 1, 238 do t.step(1); Snipe.frame(t.run) end
		check.eq(t.fight.control_off[0], true)
		t.boss.pos.x, t.boss.pos.y = 50, -800
		Snipe.event(t.run, { "camera", "10" }); c = BossRun.cams(t.run)[t.id]; check.eq(c.name, "10"); check.eq(c.at[2], -800)
		for _ = 1, 28 do t.step(1); Snipe.frame(t.run) end; check.eq(t.fight.control_off[0], true)
		for _ = 1, 3 do t.step(1); Snipe.frame(t.run) end; check.eq(t.fight.control_off[0], nil); check.eq(t.fight.control_off[1], nil)
		t.step(1); local e = t.ev("obj_control"); check.eq(e[#e][3], true, "said to the glue")
		t.boss.act = "change_space"; check.eq(Snipe.control(t.run), nil, "a new room is everybody's")
	end
end)

check.run("his cuts name himself or nobody: one view for the scope's fighter and none for another whom he holds just then (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = fight(n, { edit = function(d) d.captures[252] = { len = 20, loop_top = 20 }; d.own_cams = BossGen.def("xigbar", { v = 1, ai = "x", motions = {}, fx = { el = {} }, sheets = {} }).own_cams end })
		t.boss.act = "scope_start"
		for i, c in ipairs({ { "00", 164 }, { "10", 157 } }) do
			local hh = BossFight.handle(t.fight, n == 1 and 1 or t.id % n + 1); local held = t.run.world.obj(hh)
			BossObj.capture(held, 252, 0, 1); t.fight.captured, t.fight.took = hh, hh
			F.rec(t, REC, t.boss.handle); BdxVM.poke(t.vm, V, c[1] == "00" and 0x3030 or 0x3031)
			F.call(t, 1, c[2], { REC, V, REC })
			for _, e in ipairs(BossRun.frame(t.run)) do Snipe.event(t.run, e) end
			local v = BossRun.cams(t.run)
			for k = 1, n do check.eq(v[k] and v[k].n, k == t.id and i or nil, c[1] .. ": " .. k) end
			check.eq(v[t.id].name, c[1]); check.eq(v[t.id].at ~= nil, true, "at its own place")
			check.eq(held.capture, true, "held all the time"); held.capture = nil
		end
	end
end)

check.run("the end cut outlasts its act: the controls stay its player's matter until it ends; a room change that has begun by then is everybody's", function()
	for _, gone in ipairs({ false, true }) do
		local t = fight(4); begin(t); F.call(t, 1, 283, {})
		if gone then BossFight.out(t.fight, t.id, "dead") end
		local who = gone and 0 or t.id
		t.boss.act = "scope_end_self"; F.call(t, 1, 42, { 0 }); Snipe.event(t.run, { "camera", "20" }); check.eq(Snipe.control(t.run), who)
		for _, a in ipairs({ "atk_shot", "reflect_counter", "change_space" }) do t.boss.act = a; t.step(1); Snipe.frame(t.run); check.eq(Snipe.control(t.run), who, a) end
		BossObj.set_flag(t.boss, 8); check.eq(Snipe.control(t.run), nil, "his script has begun the change"); BossObj.reset_flag(t.boss, 8)
		if not gone then BossFight.out(t.fight, t.id, "left"); check.eq(Snipe.control(t.run), 0, "he falls in it") end
		for _ = 1, 180 do t.step(1); Snipe.frame(t.run) end
		check.eq(t.fight.control_off[0], nil); check.eq(Snipe.control(t.run), nil)
	end
end)

check.run("the server half: what the script does reaches the target's client; over: nothing is left of it", function()
	local t = fight(4)
	local f = X.fight(4); f.run = t.run
	local h = X.hooks("sv_xigbar_scope", f)
	begin(t); F.call(t, 1, 285, { REC, 0 }); F.call(t, 1, 314, { F.vec(t, V, 0, 0, 254) })
	X.with(function() h.frame(f, 7) end)
	for i = 1, 4 do local v = Link.read(f.ply[i].nw2.kh2sora_xigview); check.eq(v ~= nil and v.scope or false, i == t.id) end
	BossFight.out(t.fight, t.id, "dead"); t.boss.acts = {}
	X.with(function() h.frame(f, 8) end)
	for i = 1, 4 do check.eq(Link.read(f.ply[i].nw2.kh2sora_xigview), nil) end
	begin(t); F.call(t, 1, 285, { REC, 4 }); Snipe.event(t.run, { "camera", "20" }); check.eq(t.st.cut_end ~= nil, true)
	X.with(function() h.over(f, "won") end); check.eq(t.st.scope, nil); check.eq(t.fight.fixed, nil); check.eq(next(t.st.pics), nil, "the white for all too"); check.eq(t.st.cut_end, nil)
end)

-- D-BOSS-543: Warp Snipe puts him in the air
local function hold(slot, rg, hangs)
	local t = F.run({}, { at = { { 200, 100 }, { -200, 100 } }, edit = function(d)
		d.hangs = hangs
		local r = { x = {}, y = {}, z = {}, yaw = {} }
		for i = 0, 20 do r.x[i], r.y[i], r.z[i], r.yaw[i] = 0, 0, i, math.pi * i / 20 end
		d.captures = { [slot] = { len = 20, loop_top = 20, name = "a", rg = rg, root = r } }
	end })
	t.step(1); F.rec(t, REC, t.boss.handle); F.rec(t, REC + 16, t.h(1))
	check.eq(F.call(t, 1, 29, { REC, REC + 16, slot, 0 }) ~= 0, true)
	F.call(t, 1, 217, { REC + 16, F.vec(t, V, 50, -395, 60) })
	return t
end
check.run("where his script puts a held one in the air he stays while his motion has range 3, and from there he falls, with the motion's root; without that range, or another boss's: as ever", function()
	local t = hold(254, { { 3, 0, -1, {} } }, true)
	for i = 1, 18 do
		t.step(1); local p = BossRun.holds(t.run)[1].place
		check.eq(p.fly, true); check.eq(p.hangs, true); check.near(p.y, -395, 1e-3); check.eq(BossRun.holds(t.run)[2], nil)
	end
	t.step(5); check.eq(BossRun.holds(t.run)[1], nil)
	local l = BossRun.left(t.run, 1); check.eq(l.air, true); check.near(l.y, -395, 1e-3); check.near((l.x - 50) ^ 2 + (l.z - 60) ^ 2 > 18 ^ 2 and 1 or 0, 1, 0)
	t = hold(254, { { 3, 0, -1, {} } }, true); t.step(6); BossFight.out(t.fight, 1, "dead"); BossRun.let_go(t.run, 1) -- cut short
	check.near(BossRun.left(t.run, 1).y, -395, 1e-3)
	for _, o in ipairs({ { {}, true }, { { { 3, 0, -1, {} } }, nil } }) do
		t = hold(254, o[1], o[2]); t.step(3)
		local p = BossRun.holds(t.run)[1].place; check.eq(p.fly or false, false); check.eq(p.hangs or false, false)
		t.step(25); local e = BossRun.left(t.run, 1); check.eq(e and e.air, nil)
	end
end)

------------------------------------------------------------------ his real script
local path = os.getenv("KH2SORA_XIGBAR_GEN")
local real = path and path ~= "" and dofile(path) or nil
if not real then print("SKIP his real script: KH2SORA_XIGBAR_GEN is not set") return end
-- he goes up to his ledge at once; press(f, t): what the target does; each(t): once a frame
local function scope(n, o)
	local def, ids = assert(BossGen.def("xigbar", real)), {}
	for i = 1, n do ids[i] = i end
	local t = { at = circle(n), log = {}, strikes = 0, f = 0, seqs = {}, cmds = {} }
	t.run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", level = 99, fighters = ids, rng = o.seed or 3, registry = BdxCall, dir = o.dir, world = Ring.world({ x = 0, y = 0, z = 0, r = 709, stop = 272 }),
		pos = function(id) local p = t.at[id]; return p[1], 0, p[2] end,
		log = function(l) if l:find("^BDX") and not l:find("guess") and not l:find("^BDX say") or l:find("^CALL") then t.log[#t.log + 1] = l end end })
	local st = Link.state(t.run.fight)
	while t.f < o.frames do
		t.f = t.f + 1
		BossRun.begin_tick(t.run)
		for _, e in ipairs(BossRun.frame(t.run)) do Snipe.event(t.run, e) end
		for _, h in ipairs(BossRun.hits(t.run)) do BossRun.report_block(t.run, h.r, h.id, h, "barrier") end
		for _, h in ipairs(BossRun.boss_strikes(t.run)) do t.strikes = t.strikes + 1; BossRun.hit_boss(t.run, h.id, 1, 1, 3, { atkp = h.row, h = t.run.boss.handle }) end
		if t.f == 60 then BossObj.act_start(t.run.boss, "scope_start"); t.t0 = t.f end
		if st.scope and not t.begun then t.begun, t.who = t.f, st.scope.who end
		if t.begun and not st.scope and not t.over then t.over, t.with = t.f, t.run.boss.act end
		for _, p in pairs(st.pics) do if p.who and p.seq ~= t.seq then t.seq = p.seq; t.seqs[#t.seqs + 1] = { p.seq, t.f - t.begun } end end
		for i = 1, n do local c = BossCmd.view(t.run.fight, i); if i == t.who then t.seen = c ~= 0 and (t.seen or 0) + 1 or 0 end; if c ~= 0 then t.cmds[c] = i; if i ~= t.who and t.begun and not t.over then t.wrong = true end; if o.press and o.press(c, t) then BossRun.press(t.run, i, c) end end end
		if o.each and o.each(t, st) then break end
		Snipe.frame(t.run); BossRun.end_frame(t.run)
	end
	check.eq(#t.log, 0, table.concat(t.log, " | "))
	return t, st
end
check.run("D-BOSS-549: Warp Snipe on a bolt that flies steeply: his script's line stops under the lid of KH2's room, 50 cm off; the bolt's own line (mask bit 16) does not know it", function()
	local t = fight(1)
	local def = BossGen.def("xigbar", { v = 1, ai = "x", motions = { [0] = { len = 10, loop_top = 0 } }, fx = { el = {} }, sheets = {}, kin = {} })
	check.eq(def.lid, 1000); check.eq(def.bolt, 254)
	t.run.vm.bdx_hits = nil
	local ctx = { world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }), walls = 780, lid = 1000 }
	local function check_line(mask, ctx)
		for i, v in ipairs({ 0, -1, 0, 1 }) do BdxVM.poke(t.run.vm, V + 4 * (i - 1), f2b(v)) end
		for i, v in ipairs({ 69, -1389, 1041, 1 }) do BdxVM.poke(t.run.vm, V + 16 + 4 * (i - 1), f2b(v)) end
		return BdxCall.get(6, 51).fn(t.run.vm, { REC, V, V + 16, mask }, ctx)[1], b2f(BdxVM.peek(t.run.vm, REC + 4)), b2f(BdxVM.peek(t.run.vm, REC + 8))
	end
	local hit, y, z = check_line(0, ctx)
	check.eq(hit, 1); check.near(y, -1000, 1e-2); check.near(z, 749.25, 0.1)
	check.eq((check_line(65536, ctx)), 0); check.eq((check_line(0, { world = ctx.world })), 0, "another boss")
end)

check.run("REAL: 4.4 s to the view; Break is open for 45 frames at 3 s and every 4.75 s after it (FOOTAGE 4.5; 0.5 to 0.8; 4.7 to 5.3); nobody presses: he gives up by himself (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = scope(n, { frames = 4000, each = function(t) return t.over end })
		check.near(t.begun - t.t0, 268, 6); check.eq(t.seqs[2][1], 2); check.eq(t.seqs[2][2], 180); check.eq(t.seqs[3][2], 225); check.eq(t.seqs[4][1], 2); check.eq(t.seqs[4][2], 465)
		check.eq(t.with, "scope_end_self"); check.eq(t.over - t.begun < 60 * 60, true); check.eq(t.wrong, nil, "the commands are his alone")
	end
end)
check.run("REAL: Break, then Warp Snipe twice: three hits on him, and he falls from his ledge (FOOTAGE, all four; pressed after 8 frames); the others see nothing of it", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, dir in ipairs({ 0, 2 }) do
			local t, st = scope(n, { frames = 2500, dir = dir, press = function(_, t) return t.seen == 8 end, each = function(t) return t.over and t.f > t.over + 400 end })
			check.eq(t.strikes, 3); check.eq(t.with, "scope_end_player"); check.eq(t.wrong, nil); check.eq(t.run.fight.fixed, nil); check.eq(next(st.pics), nil)
			check.eq(t.run.fight.control_off == nil or t.run.fight.control_off[0] == nil, true, "his controls are his again")
			check.eq(t.run.boss.act ~= "scope_end_player", true, "the fight goes on")
		end
	end
end)
check.run("REAL: who it is about is out: in the cut, while he aims, while Break is open, in the duel: the view is gone at once and he fights the others", function()
	for _, n in ipairs({ 4, 8 }) do
		for _, when in ipairs({ "cut", "aim", "break", "duel" }) do
			for _, why in ipairs({ "dead", "left", "model" }) do
				local out, acts = nil, {}
				local t, st = scope(n, { frames = 2600, press = function(c) return c ~= 491 or when == "duel" end, each = function(t, st)
					local at = when == "cut" and t.f == 200 or when == "aim" and t.begun and t.f == t.begun + 90 or when == "break" and t.begun and t.f == t.begun + 185
						or when == "duel" and BossRun.holds(t.run)[t.who] and BossRun.holds(t.run)[t.who].t > 20
					if at and not out then out = BossFight.pick_target(t.run.fight, t.f); BossFight.out(t.run.fight, out, why); t.o = t.f end
					if out and t.f > t.o + 1 and st.scope and st.scope.who == out then t.bad = true end
					if out then acts[t.run.boss.act or "-"] = true end
				end })
				check.eq(t.bad, nil, when); check.eq(out ~= nil, true, when)
				if when ~= "cut" then check.eq(t.over ~= nil, true); check.eq(t.with, "scope_end_self", when) end
				if when ~= "cut" then check.eq(acts.btl_normal or acts.atk_shot or acts.mode_battle_boss, true, when .. ": he goes on") end
			end
		end
	end
end)
check.run("REAL: each Warp Snipe of the scope has him 100 to 250 cm under the shot he meets, never on the floor (D-BOSS-543); the end is the middle of the floor (1, 4 fighters)", function()
	for _, n in ipairs({ 1, 4 }) do
		for _, dir in ipairs({ 0, 2 }) do
			local seen, meets, last, high = {}, 0, nil, 0
			scope(n, { frames = 2500, dir = dir, press = function(_, t) return t.seen == 8 end, each = function(t)
				local h = t.who and BossRun.holds(t.run)[t.who]
				local shot
				for _, k in pairs(t.run.fight.attacks) do if k.rc then shot = k.shape.pos end end
				if h and h.slot == 255 and h.place then
					check.eq(h.place.hangs, true)
					if shot and h.t >= 10 and h.t <= 13 then meets = meets + 1; local d = h.place.y - shot[2]; check.eq(d >= 100 and d <= 251, true, "under the shot by " .. d) end
					high = math.min(high, h.place.y); check.eq(h.place.y < -50, true)
				end
				if h then last = h; seen[h.slot] = true elseif last and last.slot == 256 and not seen.over then
					seen.over = true
					local l = BossRun.left(t.run, t.who); check.eq(l.air, true); check.near(l.x, 0, 25); check.near(l.z, 0, 25); check.near(l.y, -50, 1)
				end
				return seen.over
			end })
			check.eq(meets > 0, true); check.eq(seen.over, true); check.eq(high < -300, true, "the second one is higher")
		end
	end
end)
-- D-BOSS-671. His aim is pulled onto Sora's head by 0.3 a frame while Break is open (L21164) and its direction is what is left of the way (L21016); from then on it is turned from that
-- direction (vector_homing; EXE, a direction of 0 stays 0: EXE). KH2's head never stands still (DATA P_EX100.mset 0, bone 140), so there is always one.
check.run("REAL, D-BOSS-671: Sora stands still until Break has come once and moves then: the aim follows him and Break comes again and again (1, 4 fighters; also close under the ledge)", function()
	for _, n in ipairs({ 1, 4 }) do
		for _, to in ipairs({ { 300, -250 }, { 0, -640 }, { 0, 640 }, { -640, 0 } }) do
			local opens, off = 0, 0
			local t = scope(n, { frames = 4400, each = function(t, st)
				if t.begun and t.f == t.begun + 300 then local p = t.at[t.who]; p[1], p[2] = to[1], to[2] end
				if t.seqs[#t.seqs] and t.seqs[#t.seqs][1] == 2 and t.seqs[#t.seqs][2] ~= t.lastopen then t.lastopen = t.seqs[#t.seqs][2]; opens = opens + 1 end
				if t.begun and t.f == t.begun + 460 then local s, p = st.scope.at, t.at[t.who]; off = math.sqrt((s.x - p[1]) ^ 2 + (s.z - p[2]) ^ 2) end
				return t.over
			end })
			check.eq(off < 40, true, ("%d fighters, %d %d: the aim is %d cm beside him"):format(n, to[1], to[2], off))
			check.eq(opens >= 11, true, "Break came " .. opens .. " times"); check.eq(t.over ~= nil, true, "he gives up by himself")
		end
	end
end)
