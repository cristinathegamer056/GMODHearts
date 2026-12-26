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
				check.eq(ids(c), "200"); check.eq(by[200], b); check.eq(c[1].kind, "boss"); check.eq(c[1].alive, true)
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
