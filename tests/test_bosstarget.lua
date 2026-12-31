-- A boss is a target for the fighters of his fight (our notes, user 2026-12-21: "You cannot lock on to him either"). The real sh_target.lua
-- and core/target.lua with the entity as it is (lib/boss_stub.lua: no NPC, no NextBot, no player), both realms, 1, 3 and 4 fighters.
local check = require("lib.check")
local Boss = require("lib.boss_stub")
local Actor = require("kh2sora.core.actor")
local Target = require("kh2sora.core.target")
local VM = {} VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
_G.Vector, _G.NULL = V, { valid = false }

local function load(server)
	_G.SERVER, _G.CLIENT = server, not server
	_G.IsValid = function(e) return e ~= nil and e ~= false and e.valid == true end
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.GetConVar = function() return { GetBool = function() return false end, GetInt = function() return 12 end } end
	_G.ents = { list = {}, FindInSphere = function(c, r)
		local out = {}
		for _, e in ipairs(_G.ents.list) do
			local d = e:GetPos() - c
			if d.x * d.x + d.y * d.y + d.z * d.z <= r * r then out[#out + 1] = e end
		end
		return out
	end }
	_G.KH2Sora = { DuelCanHit = function() return false end }
	local was = _G.hook
	_G.hook = was or { Add = function() end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/sh_target.lua"))()
	_G.hook = was
	-- (whom the engine is asked for at all: tests/test_target_bodies.lua; here always everybody)
	_G.KH2Sora.MayTarget = function(_, pos, r) return ents.FindInSphere(pos, r) end
	_G.KH2Sora.NobodyFor = function() return false end
	return _G.KH2Sora
end
local function player(id, x, y)
	local p = { valid = true, id = id, pos = V(x, y, 0) }
	function p:EntIndex() return id end
	function p:UserID() return id end
	function p:GetPos() return self.pos end
	function p:IsPlayer() return true end
	function p:IsNPC() return false end
	function p:IsNextBot() return false end
	function p:Alive() return true end
	function p:GetNW2Entity() return NULL end
	return p
end
local function ids(c) local t = {} for i, r in ipairs(c) do t[i] = r.id end return table.concat(t, ",") end

for _, n in ipairs({ 1, 3, 4 }) do
	for _, server in ipairs({ true, false }) do
		check.run(("%d fighter(s), %s: he is a candidate, the auto target and the lock for each; not for a watcher"):format(n, server and "server" or "client"), function()
			local K = load(server)
			local b = Boss.new(V, { pos = V(80, 0, 0) })
			local fs = {}
			for i = 1, n do fs[i] = player(i, 0, (i - 2) * 30) end
			Boss.fight(b, fs)
			local watcher = player(9, 0, 0)
			_G.ents.list = { b, watcher }
			for _, p in ipairs(fs) do _G.ents.list[#_G.ents.list + 1] = p end
			K.BossCanHit = server and function(p, e) return e == b and p ~= watcher and not p.out end or nil
			for _, p in ipairs(fs) do
				local c, by = K.TargetCands(p, p.pos)
				check.eq(ids(c), "200"); check.eq(by[200], b); check.eq(c[1].kind, "boss"); check.eq(c[1].alive, true); check.near(c[1].y - c[1].up, 0, 1e-6, "his place, on the floor (core/trinity.lua's warp)")
				local s = K.TargetSora(p.pos)
				check.eq(Target.auto(c, s, math.atan2(c[1].x - s.x, c[1].z - s.z)), 200)
				local st = { id = nil }
				check.eq(Target.lock_toggle(st, c, nil, s), 200, "the button"); check.eq(Target.keep(st, c, s), true)
				local ctx = Target.combo_ctx(c, s, 0, 200)
				check.eq(ctx.lock, 1, "the combo's target: swings turn and home to him")
				check.eq(K.TargetRow(p, b).id, 200); check.eq(K.BossOf(p), b)
			end
			check.eq(#K.TargetCands(watcher, watcher.pos), 0, "a watcher"); check.eq(K.TargetRow(watcher, b), nil); check.eq(K.BossOf(watcher), nil)
			if server then fs[1].out = true; check.eq(K.TargetRow(fs[1], b), nil, "out of the fight"); check.eq(K.BossOf(fs[1]), nil) end
			fs[1].bossent = NULL
			check.eq(#K.TargetCands(fs[1], fs[1].pos), 0, "the fight is over (sv_boss.lua clears it at HP 0)")
			b.valid = false; check.eq(K.BossOf(fs[n]), nil, "gone")
		end)
	end
end

check.run("the row is KH2's lock-on part, not GMod's box: r 35, half height 60, 72 cm up; it goes where his body is drawn", function()
	local K = load(true)
	local b, p = Boss.new(V, { pos = V(80, 0, 0), yaw = 90 }), player(1, 0, 0)
	Boss.fight(b, { p })
	local r = K.TargetRow(p, b)
	check.eq(r.r, 35); check.eq(r.h, 60); check.near(r.y, 72, 1e-6)
	b.mn, b.mx = V(84, -16, 400), V(116, 16, 472)
	local r2 = K.TargetRow(p, b)
	check.near(r2.y, 72 + 400 * 2.54, 0.01); check.near(math.abs(r2.x - r.x) + math.abs(r2.z - r.z), 100 * 2.54, 0.01)
end)

check.run("the client works with his newest networked place, not the drawn one; the ring of the fight is the fighter's", function()
	local K = load(false)
	local b, p = Boss.new(V, { pos = V(80, 0, 0), net = V(120, 30, 0), ring = V(5, 6, 7), ringr = 500 }), player(1, 0, 0)
	Boss.fight(b, { p })
	local r, M = K.TargetRow(p, b), require("kh2sora.core.movemath")
	local k = M.from_gmod(120, 30, 72 / 2.54)
	check.near(r.x, k.x, 1e-6); check.near(r.y, k.y, 1e-6); check.near(r.z, k.z, 1e-6)
	local g = K.BossRing(p)
	check.eq(g.x, 5); check.eq(g.y, 6); check.eq(g.r, 500)
	check.near(g.stop, 1156 / 2.54, 1e-6, "Roxas: before his room's wall"); check.eq(g.cam, nil)
	for _, u in ipairs({ 200, 1000, 3000 }) do b.ringr = u; check.near(K.BossRing(p).stop, u - 114 / 2.54, 1e-6, "a host's ring of " .. u) end
	b.ringr = 500; b.name = "test"; check.eq(K.BossRing(p).stop, nil, "a boss without a row: the edge")
	b.name = "axel"; g = K.BossRing(p); check.near(g.stop, 607 / 2.54, 1e-6); check.near(g.cam, 675 / 2.54, 1e-6); check.eq(g.r, 500); check.eq(g.ent, b)
	check.eq(K.BossRing(player(9, 0, 0)), nil, "a watcher"); b.ringr = 0; check.eq(K.BossRing(p), nil, "not here yet")
end)

check.run("his script's switches: no lock-on drops a lock and the auto target; flag 3 the auto target alone", function()
	local K = load(true)
	local b, p = Boss.new(V, { pos = V(80, 0, 0) }), player(1, 0, 0)
	Boss.fight(b, { p })
	local s, st = K.TargetSora(p.pos), { id = 200 }
	_G.ents.list = { b }
	b.bits = Actor.NOLOCK
	check.eq(Target.keep(st, (K.TargetCands(p, p.pos, b)), s), false); check.eq(K.BossOf(p), b, "still his boss: the battle stance stays")
	b.bits = Actor.NOAUTO
	local c = K.TargetCands(p, p.pos)
	local face = math.atan2(c[1].x - s.x, c[1].z - s.z)
	check.eq(Target.auto(c, s, face), nil); check.eq(Target.auto(c, s, face, 200, 30, true), nil, "held or not (EXE asks EXE)")
	check.eq(Target.lock_toggle({}, c, nil, s), 200); check.eq(Target.keep(st, c, s), true)
	b.bits = 0; check.eq(Target.auto(K.TargetCands(p, p.pos), s, face), 200)
end)

check.run("attached to a fighter he holds: no target for that one (EXE), as before for the others", function()
	for _, n in ipairs({ 1, 3 }) do
		for _, server in ipairs({ true, false }) do
			local K = load(server)
			local b, fs = Boss.new(V, { pos = V(80, 0, 0), bits = Actor.FIXED }), {}
			for i = 1, n do
				fs[i] = player(i, 0, i * 30)
				fs[i].GetNW2Int = function(_, k, d) return k == "kh2sora_cap" and i == 1 and 253 or d end
			end
			Boss.fight(b, fs); _G.ents.list = { b }
			for i, p in ipairs(fs) do
				check.eq(#K.TargetCands(p, p.pos, b), i == 1 and 0 or 1); check.eq(K.TargetRow(p, b) == nil, i == 1); check.eq(K.BossOf(p), b)
			end
		end
	end
end)

check.run("a boss is never dead to GMod's health (his HP is his script's)", function()
	local K = load(true)
	check.eq(K.IsDead(Boss.new(V, { pos = V(), GetMaxHealth = function() return 100 end })), false)
	check.eq(K.IsDead(Boss.new(V, { pos = V(), kh2sora_done = true })), true, "beaten: sv_boss.lua's word")
	check.eq(require("kh2sora.core.bstance").is_enemy("boss", nil), true)
end)

-- org4 lane W: a boss of several bodies
check.run("each body of his fight is a target: candidate, lock, switch between them; not for a watcher, nor one of another ring", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, server in ipairs({ true, false }) do
			local K = load(server)
			local ring = V(0, 0, 0)
			local a, b = Boss.new(V, { pos = V(80, 0, 0), ring = ring, ringr = 900 }), Boss.new(V, { pos = V(120, 60, 0), index = 201, no = 1, ring = ring, ringr = 900 })
			local far = Boss.new(V, { pos = V(90, 0, 0), index = 202, no = 1, ring = V(5000, 0, 0), ringr = 900 })
			local fs = {}
			for i = 1, n do fs[i] = player(i, 0, (i - 2) * 10) end
			Boss.fight(a, fs)
			local watcher = player(99, 0, 0)
			_G.ents.list = { a, b, far, watcher }
			K.BossCanHit = server and function(p, e) return (e == a or e == b) and p ~= watcher end or nil
			for _, p in ipairs(fs) do
				local c = K.TargetCands(p, p.pos); check.eq(ids(c), "200,201")
				local s = K.TargetSora(p.pos)
				check.eq(Target.switch(c, 200, 1, s) or Target.switch(c, 200, -1, s), 201)
				check.eq(K.BossBody(p, b), true); check.eq(K.BossBody(p, far), false)
			end
			check.eq(#K.TargetCands(watcher, watcher.pos), 0); check.eq(K.BossBody(watcher, b), false)
		end
	end
end)

check.run("the locked body is gone: the nearest other; none there, or it is only too far away: no lock; one boss alone: as before", function()
	local K = load(false)
	local ring = V(0, 0, 0)
	local function body(no, x) return Boss.new(V, { pos = V(x, 0, 0), index = 200 + no, no = no, ring = ring, ringr = 900 }) end
	local a, b, c, p = body(0, 80), body(1, 60), body(2, 200), player(1, 0, 0)
	Boss.fight(a, { p }); _G.ents.list = { a, b, c }
	local s = K.TargetSora(p.pos)
	local function nxt(was) return K.LockNext(p, was, (K.TargetCands(p, p.pos)), s) end
	check.eq(nxt(b), nil, "still there: only his distance")
	b.bits = Actor.NOLOCK + Actor.NOAUTO + Actor.NOBODY; check.eq(nxt(b), 200)
	a.bits = Actor.NOLOCK; check.eq(nxt(a), 202); c.bits = Actor.NOLOCK; check.eq(nxt(a), nil)
	_G.ents.list = { a }; check.eq(nxt(a), nil); check.eq(nxt(NULL), nil); check.eq(nxt(player(2, 0, 0)), nil)
end)

-- EXE: the lock-on's 1200 and its 1500 cm are not asked for an object whose +0x6C8 has bit 10, and only the class of 00objentry type 3 has it
-- (made by EXE case 3 -> EXE). DATA 00objentry: 2402, 2501, 2502, 2507 are of type 3. FOOTAGE: Xaldin's dragon, the mark stays on him high over the wall
check.run("D-BOSS-672: the four new bosses are locked on to from any distance and a lock does not end by distance; the bosses that are out keep 1200 / 1500", function()
	for _, server in ipairs({ true, false }) do
		for _, n in ipairs({ "saix", "xaldin", "xigbar", "larxene", "roxas", "axel", "sephiroth" }) do
			local new = n == "saix" or n == "xaldin" or n == "xigbar" or n == "larxene"
			local K = load(server)
			local b, p = Boss.new(V, { pos = V(1000, 0, 0) }), player(1, 0, 0)
			b.name = n; Boss.fight(b, { p }); _G.ents.list = {} -- (outside the sphere that is asked for: 2540 cm off)
			local s = K.TargetSora(p.pos)
			check.eq(Target.lock_toggle({}, (K.TargetCands(p, p.pos)), nil, s), new and 200 or nil, n)
			check.eq(Target.keep({ id = 200 }, (K.TargetCands(p, p.pos, b)), s), new, n)
			check.eq(Target.auto(K.TargetCands(p, p.pos), s, 0), nil, n .. ": the auto target has its own reach")
			b.bits = Actor.NOLOCK; check.eq(Target.keep({ id = 200 }, (K.TargetCands(p, p.pos, b)), s), false, n .. ": gone is gone")
			check.eq(#K.TargetCands(player(9, 0, 0), p.pos), 0, "a watcher")
		end
	end
	local a, c = { id = 1, x = 0, y = 70, z = 500, r = 10 }, { id = 2, x = 3000, y = 70, z = 500, r = 10, afar = true }
	check.eq(Target.switch({ a, c }, 1, 1, { x = 0, y = 0, z = 0 }), 2); c.afar = nil; check.eq(Target.switch({ a, c }, 1, 1, { x = 0, y = 0, z = 0 }), nil)
end)
