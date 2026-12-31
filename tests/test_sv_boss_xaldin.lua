-- sv_boss.lua and sv_boss_xaldin.lua under the stubs of tests/lib/svboss_stub.lua: Data Xaldin's fight on a server. His script, motions and numbers here are made up (no KH2 data).
setfenv(1, require("lib.svboss_stub"))
local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
local BossObj, BossRun, BossFight, Ring = require("kh2sora.core.bossobj"), require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.ring")
local own = require("kh2sora.core.boss_xaldin")
cv.kh2sora_feature_bosses, cv.kh2sora_debug_boss, cv.kh2sora_boss_visit, cv.kh2sora_feature_xaldin = "1", "1", "0", "1"
cv.kh2sora_boss_ring = "500"
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()

local F
local function def(edit)
	local d = BossTest.def()
	d.name, d.label, d.start = "xaldin", "Xaldin", nil
	d.bdx = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "halt" }, { "b", "main" } }, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	d.captures = { [252] = { len = 20, loop_top = 20, name = "a", rg = { { 3, 0, -1, {} }, { 27, 0, -1, {} } }, root = lin(20, 0) } }
	d.captures[252].root.y = lin(20, 20).z
	d.modes = { data = true }
	own.def(d)
	d.glue = function(m, D)
		local h = assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss_xaldin.lua"))()(m, D)
		h.start = function(f) F = f end
		return h
	end
	if edit then edit(d) end
	return d
end
local function spawn(n, edit)
	for _, e in ipairs(made) do if not e.removed then e:Remove() end end
	local d = def(edit)
	KH2Sora.BossRegister("xaldin", d)
	players = {}
	for i = 1, n do
		local p = i == 1 and p1 or i == 2 and p2 or mkply(60 + i, 0, 0)
		players[i] = p
		local a = 2 * math.pi * i / n
		p.pos, p.alive, p.hp, p.nw2 = Vector(200 * math.cos(a), 200 * math.sin(a), 0), true, 100, {}
	end
	logs, chat = {}, {}
	now = now + 2
	cmds.kh2sora_boss_spawn(p1, nil, { "xaldin", "data" })
	return made[#made]
end
local function no_error() check.eq(count("ERROR"), 0, has("ERROR")) end

check.run("he is in the server's list only with his switch on", function()
	spawn(1); check.eq(g2.kh2sora_boss_list:find("xaldin=Xaldin") ~= nil, true)
	cv.kh2sora_feature_xaldin = "0"
	local kept, list = KH2Sora.BossRegister, g2.kh2sora_boss_list
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))(); KH2Sora.BossRegister("xaldin", def())
	check.eq(g2.kh2sora_boss_list:find("xaldin"), nil)
	local n = #made; logs = {}; now = now + 2; cmds.kh2sora_boss_spawn(p1, nil, { "xaldin", "data" }); check.eq(#made, n, "and cannot be called")
	cv.kh2sora_feature_xaldin = "1"
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
end)

check.run("his room is the largest: without that much space the fight starts at the host's size; without that either the usual line, and nothing is made", function()
	spawn(1) -- (its files are loaded with the first)
	local asked, find, fits, rr = {}, KH2Sora.RingFind, 600, KH2Sora.RingRadius
	KH2Sora.RingRadius = function() return 500 end
	KH2Sora.RingFind = function(at, _, r, quiet)
		asked[#asked + 1] = { r, quiet and true or false }
		if r and r > fits then return nil, "small" end
		return { x = 0, y = 0, z = 0, r = r }
	end
	local b = spawn(4, function(d) d.ring = 2685 end)
	check.eq(#asked, 2); check.eq(asked[1][1] > 1050, true); check.eq(asked[1][2], true, "no line for the first"); check.eq(asked[2][1], 500); check.eq(asked[2][2], false)
	check.eq(b.removed, false); check.near(F.ring.r, 500, 1e-6); run(b, 5); no_error()
	asked, fits = {}, 2000; spawn(1, function(d) d.ring = 2685 end); check.eq(#asked, 1, "his own size where it fits"); check.eq(F.ring.r > 1050, true)
	asked, fits = {}, 100; local n = #made; spawn(1, function(d) d.ring = 2685 end); check.eq(#asked, 2); check.eq(#made, n)
	asked, fits = {}, 100; spawn(1, function(d) d.ring, d.ring_less = 2685, nil end); check.eq(#asked, 1, "another boss's room: as before")
	KH2Sora.RingFind, KH2Sora.RingRadius = find, rr
end)

check.run("whom a player is locked on to: him, by the lock or else the camera's target; anything else: nobody (1, 4, 8)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local b = spawn(n); run(b, 2)
		local p = players[n]
		p.GetLockTarget, p.GetAutoTarget = function() return NULL end, function() return NULL end
		check.eq(F.run.fight.lock(p.id), nil)
		p.GetAutoTarget = function() return b end; check.eq(type(F.run.fight.lock(p.id)), "number")
		p.GetLockTarget = function() return { other = true } end; check.eq(F.run.fight.lock(p.id), nil)
		p.GetLockTarget = function() return b end; check.eq(type(F.run.fight.lock(p.id)), "number")
		p.GetLockTarget, p.GetAutoTarget = nil, nil
		no_error()
	end
end)

check.run("the dragon's push: everyone it hit is 60 cm farther, inside the ring, not into a wall", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local b = spawn(n); run(b, 2)
		local x0 = {}
		for i, p in ipairs(players) do x0[i] = p.pos.x; BossObj.event(F.run.boss, { "push", 0, 0, 60, who = p.id }) end
		run(b, 1)
		for i, p in ipairs(players) do check.near(math.abs(p.pos.x - x0[i]), 60 / 2.54, 1.5, n .. ": " .. i) end
		no_error()
	end
	local b = spawn(1); run(b, 1)
	local r = F.ring.r
	p1.pos = Vector(r - 2, 0, 0); BossObj.event(F.run.boss, { "push", 0, 0, 60, who = p1.id }); BossObj.event(F.run.boss, { "push", 0, 0, -60, who = 999 })
	run(b, 1); check.eq(p1.pos.x <= r + 0.01, true); no_error()
	local hull = util.TraceHull
	util.TraceHull = function(t) if t.endpos.x > 120 and t.start.x <= 120 then local k = (120 - t.start.x) / (t.endpos.x - t.start.x); return { Hit = true, StartSolid = false, Fraction = k, HitPos = Vector(120, t.start.y, t.start.z), HitNormal = Vector(-1, 0, 0) } end return hull(t) end
	p1.pos = Vector(110, 0, 0); BossObj.event(F.run.boss, { "push", 0, 0, 60, who = p1.id }); run(b, 1); check.eq(p1.pos.x <= 120.01, true, "at the wall")
	util.TraceHull = hull
end)

check.run("a Jump cut short by the end of the fight, by his leaving or his fall: free and no error", function()
	for i = 1, 3 do
		local b = spawn(4); run(b, 2)
		local p, vm = players[2], F.run.vm
		local h = BossFight.handle(F.run.fight, p.id)
		F.run.world.obj(h); F.run.world.obj(BossFight.handle(F.run.fight, p.id))
		check.eq(vm.calls[1][29](vm, { F.run.boss.handle, h, 252, 0 }, { fighter = p.id })[1] ~= 0, true)
		run(b, 12); check.eq(p.nw2.kh2sora_cap, 252)
		if i == 1 then falls(p) elseif i == 2 then
			hook.Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end
			KH2Sora.TownFade, KH2Sora.TownFadeStep = function(q, o) o.put(q); o.over(q) end, function() end -- (the dark itself: tests/test_boss_leave.lua)
			cmds.kh2sora_boss_leave(p, nil, {}); hooks["Tick/kh2sora_boss_quit"]()
		else b:Remove() end
		if i < 3 then run(b, 3) end
		check.eq((p.nw2.kh2sora_cap or 0), 0, "way " .. i); no_error(); p.alive = true
	end
end)

check.run("the wave of a Jump's landing shows nothing of its own on him: his script names the fighter for its effects, not himself; named himself, it shows his (1, 4, 8)", function()
	local N, BdxVM = require("kh2sora.core.bossfxnet"), require("kh2sora.core.bdxvm")
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, own_ in ipairs({ false, true }) do
			local b = spawn(n, function(d) d.tables = d.tables or {}; d.tables.atkp = d.tables.atkp or {}; d.tables.atkp[582] = { power = 25, react = 11, flags = 32, effect = 2, sound = -1 } end)
			run(b, 2)
			local p, vm, o = players[n], F.run.vm, F.run.boss
			local h = BossFight.handle(F.run.fight, p.id)
			F.run.world.obj(h)
			local at = require("kh2sora.core.bdxcall.math").alloc(vm, 16)
			for i, v in ipairs({ o.pos.x, o.pos.y - 80, o.pos.z }) do BdxVM.poke(vm, at + 4 * (i - 1), BdxVM.f2b(v)) end
			local function call(id, ...) return vm.calls[2][id](vm, { ... }, { fighter = p.id }) end
			local a = call(10, h, 582, -1, 0)[1]
			call(11, a, BdxVM.f2b(480), BdxVM.f2b(80)); call(12, a, at); call(22, a, own_ and o.handle or h)
			sent = {}
			run(b, 4)
			no_error(); check.eq(count("^BOSS hit by=" .. p.id .. " "), 1, "it hits him all the same")
			local shown = 0
			for _, m in ipairs(sent) do
				if m.name == "kh2sora_boss_fx" then
					local k = 0
					local function nxt() k = k + 1; return m.w[k] end
					local _, recs = N.read({ UInt = nxt, Float = nxt, Bool = nxt })
					for _, r in ipairs(recs) do if r.op == N.OP.hit then shown = shown + 1 end end
				end
			end
			check.eq(shown, own_ and 1 or 0, n .. " fighters")
		end
	end
end)

check.run("the blow of a Jump comes to his script as the player's hit with its own row, so it can break the wind (1, 4, 8)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local BossRun -- (the server's own copy of the module: include runs a file anew)
		local b = spawn(n, function(d)
			local wired = d.wired
			d.wired = function(r, o, lib) BossRun = lib.BossRun; return wired(r, o, lib) end
			d.tables = d.tables or {}; d.tables.atkp = d.tables.atkp or {}; d.tables.atkp[581] = { power = 100, react = 11, flags = 32 }
			d.captures[253] = { len = 20, loop_top = 20, name = "b", rg = { { 3, 0, -1, {} } }, blade = { { start = 2, stop = 9, atkp = 581, shapes = { { kind = 3, r = 900, at = { 0, 0, 0 } } } } } }
		end)
		run(b, 2)
		local p, vm, got, was = players[n], F.run.vm, {}, BossRun.hit_boss
		BossRun.hit_boss = function(r, id, dmg, rv, react, o, ...) got[#got + 1] = { id, o and o.atkp, react }; return was(r, id, dmg, rv, react, o, ...) end
		vm.calls[1][29](vm, { F.run.boss.handle, BossFight.handle(F.run.fight, p.id), 253, 0 }, { fighter = p.id })
		run(b, 15); BossRun.hit_boss = was
		no_error(); check.eq(#got, 1, n .. " fighters"); check.eq(got[1][1], p.id); check.eq(got[1][2], 581); check.eq(got[1][3], 11)
	end
end)
