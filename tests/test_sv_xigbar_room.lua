-- sv_xigbar_room.lua under the whole server (tests/lib/svboss_stub.lua): Data Xigbar's script shows another piece of the map, and the fight's walls, every fighter, their screens and their safety
-- follow (four members plan, G2). Made-up script, rooms and numbers, no KH2 data.
setfenv(1, require("lib.svboss_stub"))
local A = require("lib.bdxasm")
local Units = require("kh2sora.core.units")
local U, cm = Units.khcm_to_u, Units.u_to_khcm
local BdxVM, BossFight, Room = require("kh2sora.core.bdxvm"), require("kh2sora.core.bossfight"), require("kh2sora.core.ring")
local X = require("lib.xigbar_fix")
local bytes = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "halt" }, { "b", "main" } }, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
local hp, lv = {}, {}
for i = 1, 32 do hp[i] = 1000 end
for l = 1, 99 do lv[l] = { 100, 30, 10, 0, 0, 0 } end
local run, reg, extra = nil, nil, {}
-- o = { n fighters, big = the map has room for so many cm, arena = his arena table, seen = who has KH2's arena on }
local function fight(o)
	local n = o.n or 1
	_G.file = { Exists = function(rel) return rel == "kh2sora/gen/boss_xigbar.lua" end }
	_G.include = function(p)
		if p:find("gen/boss_", 1, true) then
			local sheet = { id = 1, level = 99, hp = hp, w44 = 0, w46 = 0, elem = { 100, 100, 100, 100, 100, 100, 100 } }
			return { v = 1, name = "xigbar", ai = bytes, motions = { [0] = { len = 200, loop_top = 0 } }, lv = lv, fx = { el = {} }, sheets = { data = sheet, story = sheet }, atkp = {} }
		end
		local m = assert(loadfile("addon/kh2sora/lua/" .. p))()
		if p == "kh2sora/core/bossrun.lua" then local new = m.new; m.new = function(a) reg = a.registry; run = new(a); return run end end
		if p == "kh2sora/sv_ring.lua" and o.big then
			local find = KH2Sora.RingFind
			KH2Sora.RingFind = function(at, ply, r, quiet) if r and r > U(o.big) then return nil, "small" end return find(at, ply, r, quiet) end
		end
		return m
	end
	local arena = o.arena == nil and X.room() or o.arena or nil
	if arena then arena.xigbar.shapes[1].line = { 1650, 760, -1650, 760, -1650, -760, 1650, -760 } end
	KH2Sora.GenLoad = { read = function(_, rel) return rel:find("arena_xigbar") and arena or nil end }
	cv.kh2sora_feature_bosses, cv.kh2sora_feature_xigbar, cv.kh2sora_debug_tools = "1", "1", "0"
	logs, chat, players = {}, {}, {}
	for i = 1, n do
		local p = i == 1 and p1 or i == 2 and p2 or extra[i]
		if not p then p = mkply(80 + i, 0, 0); extra[i] = p; players[#players] = nil end
		players[i] = p
		p.pos, p.alive, p.nw2, p.yaw, p.eye, p.mode = Vector(100 * math.cos(i), 100 * math.sin(i), 0), true, {}, 0, nil, nil
		p.info = { kh2sora_boss_arena = o.seen and not o.seen[i] and 0 or 1 }
		p.GetNW2Entity = function(q, k) return q.nw2[k] end
	end
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "xigbar", "data" })
	local e = made[#made]
	local t = { e = e, ids = run.fight.ids }
	function t.call(a, b, args, pc) return (reg.get(a, b).fn(run.vm, args, run.ctx, { pc = pc }) or {})[1] end
	function t.tick(k) for _ = 1, k or 1 do now = now + 1 / 60; e:Think() end end
	function t.show(bg) for _, g in ipairs({ 2, 3, 4, 7, 6 }) do if g ~= bg then t.call(1, 36, { g }) end end t.call(1, 37, { bg }) end
	function t.ring() return Room.wear({ x = e.nw.RingX, y = e.nw.RingY, z = e.nw.RingZ, r = e.nw.RingR, ent = e }) end -- (as every client reads it)
	function t.target() return Player(BossFight.pick_target(run.fight, run.fight.now)) end
	return t
end
local function no_error() check.eq(count("ERROR"), 0, has("ERROR") or table.concat(logs, " | ")) end
local function places() local l = {}; for i, p in ipairs(players) do l[i] = p.pos end return l end

check.run("another shape: walls for everybody, and all are carried along onto its floor, turned to him, camera behind them (1, 4, 8)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = fight({ n = n }); t.tick(3)
		local who = t.target()
		t.show(4); t.tick()
		local r = t.ring()
		check.eq(r.shape, 1); no_error()
		for i, p in ipairs(players) do
			check.eq(cm(Room.depth(r, p.pos.x, p.pos.y)) >= 89, true, n .. ": " .. i .. " at " .. cm(Room.depth(r, p.pos.x, p.pos.y)))
			for j = 1, i - 1 do check.eq(p.pos:DistToSqr(players[j].pos) > 32 ^ 2, true, i .. " in " .. j) end
			local d = t.e:GetPos() - p.pos
			check.near(BD_delta(math.deg(math.atan2(d.y, d.x)), p.yaw), 0, 1, "he looks at him"); check.near(p.nw2.kh2sora_camreset, now, 0.05)
		end
		local a = math.rad(t.e.nw.RingYaw)
		local x, y = who.pos.x - r.x, who.pos.y - r.y
		check.near(x * math.cos(a) + y * math.sin(a), U(500), 0.5, "the one he aims at: Sora's place"); check.near(y * math.cos(a) - x * math.sin(a), 0, 0.5)
		-- and back: the plain floor holds all of them where they are
		local was = places(); t.show(2); t.tick(); check.eq(t.ring().shape, 0)
		for i, p in ipairs(players) do check.near(p.pos.x, was[i].x, 0.01); check.near(p.pos.y, was[i].y, 0.01) end
		no_error()
	end
end)
check.run("no free place for one: he stays, but out of the hole and inside the walls; one line; the others are carried", function()
	for _, from in ipairs({ { 0, 0 }, { 1500, 900 } }) do -- (in the hole; past the new walls)
		local t = fight({ n = 3 }); t.tick(3)
		local p, stand = nil, KH2Sora.RingStand
		for _, q in ipairs(players) do if q ~= t.target() then p = q end end
		KH2Sora.RingStand = function(r, q, ...) if q == p then return nil end return stand(r, q, ...) end
		local a, x, y = math.rad(t.e.nw.RingYaw), U(from[1]), U(from[2])
		p.pos = Vector(t.e.nw.RingX + x * math.cos(a) - y * math.sin(a), t.e.nw.RingY + x * math.sin(a) + y * math.cos(a), 0)
		local who = t.target(); t.show(4); t.tick()
		local r = t.ring()
		check.eq(count("xigbar: no free place " .. p.id), 1); check.eq(cm(Room.depth(r, p.pos.x, p.pos.y)) >= 89, true, cm(Room.depth(r, p.pos.x, p.pos.y)))
		check.near(who.pos:DistToSqr(Vector(r.x, r.y, 0)), U(500) ^ 2, 5); no_error()
	end
end)
check.run("one in a vehicle is out of it before he is carried", function()
	local t = fight({ n = 2 }); t.tick(3)
	local p, order = players[2], {}
	local set = p.SetPos
	p.InVehicle, p.ExitVehicle = function() return #order == 0 end, function() order[#order + 1] = "out" end
	p.SetPos = function(q, v) order[#order + 1] = "put"; set(q, v) end
	t.show(4); t.tick(); p.InVehicle, p.ExitVehicle, p.SetPos = nil, nil, set
	check.eq(order[1], "out"); check.eq(order[2], "put"); no_error()
end)
check.run("one in the middle of a Drive Form's change gets his gauge back and stands at rest, each once; the plain floor cuts nobody", function()
	local t = fight({ n = 3 }); t.tick(3)
	local cut, was = {}, KH2Sora.DriveCut
	KH2Sora.DriveCut = function(p) cut[#cut + 1] = p end
	local ok, err = pcall(function()
		t.show(4); t.tick(); check.eq(#cut, 3)
		for _, p in ipairs(players) do local n = 0; for _, q in ipairs(cut) do if q == p then n = n + 1 end end; check.eq(n, 1) end
		t.show(2); t.tick(); check.eq(#cut, 3); no_error()
	end)
	KH2Sora.DriveCut = was
	if not ok then error(err, 0) end
end)
check.run("those in the middle of Trinity or of a Limit of Limit Form when the room changes: carried as all, that is over at once, their MP goes on, the form stays (1, 4, 8)", function()
	local Pack = require("kh2sora.core.loco_pack")
	local get, step, limit, pause = KH2Sora.MPOf, KH2Sora.MPSpend, KH2Sora.LimitStale, KH2Sora.MPPause
	local paused = {}
	KH2Sora.MPOf, KH2Sora.MPSpend, KH2Sora.MPPause = function() return { mp = 0 } end, function() end, function(p, on) paused[p] = on or nil end
	local eng = rawget(_G, "engine"); _G.engine = { TickCount = function() return math.floor(now * 66) end, TickInterval = function() return 1 / 66 end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_trinity.lua"))()
	local tick = hooks["Tick/kh2sora_trinity"]
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = fight({ n = n }); t.tick(3)
		for i, p in ipairs(players) do
			p.mode, p.form = Pack.mode_id(i % 2 == 1 and "trinity" or "limit"), i % 2 == 1 and 0 or 3
			p.GetMode, p.SetMode, p.GetKS_form = function(q) return q.mode end, function(q, m) q.mode = m end, function(q) return q.form end
			if i % 2 == 1 then KH2Sora.TrinityStep(p, { ev = { trin_start = {} } }); check.eq(paused[p], true); check.eq(KH2Sora.TrinityHolds(p), true) end
		end
		tick(); check.eq(count("TRINITY end"), 0)
		t.show(4); t.tick(); tick()
		for i, p in ipairs(players) do
			check.eq(p.mode, 0); check.eq(p.kh2sora_held_form, i % 2 == 1 and 0 or 3); check.eq(cm(Room.depth(t.ring(), p.pos.x, p.pos.y)) >= 89, true)
			check.eq(paused[p], nil); check.eq(KH2Sora.TrinityHolds(p), false); p.kh2sora_held_form = nil
		end
		check.eq(count("TRINITY end"), math.ceil(n / 2)); check.eq(count("why=reset"), math.ceil(n / 2)); no_error()
		for _, p in ipairs(players) do p.mode, p.form, p.GetMode, p.SetMode, p.GetKS_form = nil, nil, nil, nil, nil end
	end
	KH2Sora.MPOf, KH2Sora.MPSpend, KH2Sora.LimitStale, KH2Sora.MPPause, KH2Sora.TrinityHolds, KH2Sora.TrinityStep, KH2Sora.TrinityStale = get, step, limit, pause, nil, nil, nil; _G.engine = eng
end)
check.run("one who is out is left alone; one who leaves as it changes is no error", function()
	local t = fight({ n = 4 }); t.tick(3)
	falls(players[3]); local at = players[3].pos
	players[4].removed = true
	t.show(4); t.tick(2)
	check.eq(players[3].pos, at); no_error(); players[4].removed = nil
end)
check.run("the holes are walls while somebody of the fight sees KH2's room; on the normal map alone only the size changes", function()
	local t = fight({ n = 2, seen = { false, false } }); t.tick(3); t.show(4); t.tick(); check.eq(t.ring().edge.n, 4); check.eq(t.ring().shape, 1)
	t = fight({ n = 2, seen = { false, true } }); t.tick(3); t.show(4); t.tick(); check.eq(t.ring().edge.n, 8)
	t = fight({ n = 1, seen = { false }, big = 900 }); t.tick(3); t.show(4); t.tick(); check.eq(t.ring().edge.outer, t.ring().edge.n); no_error()
end)
check.run("a map with room for the small ring alone: the shape as far as it reaches, all on it; and back to all of the ring", function()
	for _, n in ipairs({ 1, 8 }) do
		local t = fight({ n = n, big = 900 }); t.tick(3); check.eq(t.ring().edge, nil, "as before: a circle")
		t.show(4); t.tick(); local r = t.ring()
		check.eq(r.shape, 1); check.eq(r.edge.most <= U(780.2), true)
		for i, p in ipairs(players) do check.eq(cm(Room.depth(r, p.pos.x, p.pos.y)) >= 89, true, i) end
		t.show(2); t.tick(); check.eq(t.ring().shape, 0); check.eq(t.ring().edge.most > U(770), true); no_error()
	end
end)
check.run("a build without his rooms, or without this shape: the old floor, nobody is moved, one line and no error", function()
	for _, arena in ipairs({ false, X.room() }) do
		local t = fight({ n = 2, arena = arena }); t.tick(3)
		local was = places(); t.show(3); t.tick(); t.show(2); t.tick(); t.show(3); t.tick()
		for i, p in ipairs(players) do check.near(p.pos.x, was[i].x, 0.01); check.near(p.pos.y, was[i].y, 0.01) end
		check.eq(count("xigbar: shape 3 is not in this build"), 1); no_error()
	end
end)
check.run("while his script has him and Sora out of reach (his flag 8) nothing of his hurts any fighter; afterwards again", function()
	local t = fight({ n = 4 }); t.tick(3)
	local h = run.boss.handle
	require("kh2sora.core.bossobj").set_flag(run.boss, 8); t.tick(2)
	for _, id in ipairs(t.ids) do check.eq(require("kh2sora.core.bossrun").untouchable(run, id), true) end
	require("kh2sora.core.bossobj").reset_flag(run.boss, 8); t.tick(2)
	for _, id in ipairs(t.ids) do check.eq(require("kh2sora.core.bossrun").untouchable(run, id), false) end
	check.eq(h ~= nil, true); no_error()
end)
check.run("the white with which the plain floor comes back is on every fighter's screen, and goes again; not on that of one who is out", function()
	local t = fight({ n = 4 }); t.tick(3); falls(players[4])
	t.call(0, 31, { BdxVM.f2b(10) }); t.tick()
	for i = 1, 3 do check.near(players[i].nw2.kh2sora_capwo, now, 0.05); check.eq(players[i].nw2.kh2sora_capwon, 10); check.eq(players[i].nw2.kh2sora_capwi, 0) end
	check.eq((players[4].nw2.kh2sora_capwo or 0) > 0, false)
	t.tick(9); t.call(0, 32, { BdxVM.f2b(30) }); t.tick()
	for i = 1, 3 do check.near(players[i].nw2.kh2sora_capwi, now, 0.05); check.eq(players[i].nw2.kh2sora_capwin, 30) end
	no_error()
end)
check.run("one whom his script still holds is let go and stands on the new floor too", function()
	local t = fight({ n = 2 }); t.tick(5); t.show(4); t.tick(2)
	local at = Player(t.ids[2]).pos -- (not held: his place)
	t = fight({ n = 2 }); t.tick(3)
	local id = t.ids[2]; local p = run.world.obj(BossFight.handle(run.fight, id))
	local function flat(v) return setmetatable({}, { __index = function() return v end }) end
	p.motions = { [253] = { len = 200, loop_top = 0, root = { x = flat(0), y = flat(0), z = flat(-300), yaw = flat(0) } } }; require("kh2sora.core.bossobj").capture(p, 253, 0)
	p.carried = p.capture_n -- (he has been taken somewhere, as in a grab)
	t.tick(2); check.eq(p.capture and true, true); check.eq(Player(id).nw2.kh2sora_cap ~= 0, true)
	t.show(4); t.tick(2)
	local r, q = t.ring(), Player(id)
	check.near(q.pos.x, at.x, 0.5, "on his place of the new floor, not where the hold's motion would leave him"); check.near(q.pos.y, at.y, 0.5)
	check.eq(p.capture or false, false); check.eq(q.nw2.kh2sora_cap, 0); check.eq(cm(Room.depth(r, q.pos.x, q.pos.y)) >= 85, true); no_error()
end)

-- D-BOSS-502. DATA B_EX140_LV99.bdx L16281, L17502: his script starts 50 as "the player" is taken away and 51 as they arrive, on that one; all of ours are taken along
check.run("the ball of a room change is round every fighter who is taken along, one each; his other effects on the one he means stay one (1, 4, 8)", function()
	local FxNet = require("kh2sora.core.bossfxnet")
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = fight({ n = n }); t.tick(3)
		for i, p in ipairs(players) do p.EntIndex = function() return 300 + i end end
		local who = t.target()
		if n == 8 then players[8].alive = false; t.tick() end
		local h; for k, id in pairs(run.fight.by_handle) do if Player(id) == who then h = k end end
		local from, FX0 = #sent, require("kh2sora.core.bossobj").FX0
		for k, id in ipairs({ 50, 51, 70 }) do local e = run.boss.events; e[#e + 1] = { "fx_bind_other", id, h, 1, 0, handle = FX0 + 16 * (40 + k), id = id } end
		t.tick(2)
		local got, handles, twice = { [50] = {}, [51] = {}, [70] = {} }, {}, false
		for i = from + 1, #sent do
			if sent[i].name == "kh2sora_boss_fx" then
				local at = 0
				local function nxt() at = at + 1; return sent[i].w[at] end
				local _, recs = FxNet.read({ UInt = nxt, Float = nxt, Bool = nxt })
				for _, r in ipairs(recs) do
					if got[r.id] then got[r.id][#got[r.id] + 1] = r.ent; twice = twice or handles[r.handle] or false; handles[r.handle] = true end
				end
			end
		end
		local all = {}
		for i, p in ipairs(players) do if p.alive then all[#all + 1] = 300 + i end end
		for _, id in ipairs({ 50, 51 }) do table.sort(got[id]); check.eq(table.concat(got[id], " "), table.concat(all, " "), n .. ": " .. id) end
		check.eq(#got[70], 1); check.eq(got[70][1], who:EntIndex()); check.eq(twice, false, "each its own handle"); no_error()
		for _, p in ipairs(players) do p.EntIndex = nil end
	end
end)
