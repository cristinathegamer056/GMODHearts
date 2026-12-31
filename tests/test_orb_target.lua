-- Sephiroth's Shadow Flare orbs as targets (sh_target.lua, entities/kh2sora_bossorb.lua), both realms. KH2 locks on to them and takes them as the auto target like any enemy: object 2322 is of type 3,
-- a ball of r 20 to aim at (DATA 00objentry, B_EX360.mdlx row 0; EXE).
local check = require("lib.check")
local Boss = require("lib.boss_stub")
local Target = require("kh2sora.core.target")
local X = require("lib.move_world")
local V = X.V

local function orb(W, b, id, x, y, z, o)
	local e = Boss.new(V, { pos = V(x, y, z), index = id, solid = 0, mn = V(-16, -16, -16), mx = V(16, 16, 16) })
	e.kh2sora_boss, e.kh2sora_orb, e.GetBoss = nil, true, function() return b end
	e.GetClass = function() return "kh2sora_bossorb" end
	for k, v in pairs(o or {}) do e[k] = v end
	W.K.Orbs[e] = true
	return e
end
local function world(server)
	local W = X.new({ server = server, cv = { kh2sora_pvp = 0, kh2sora_stance_range = 12, kh2sora_feature_combat = 1, kh2sora_feature_duel = 1 } })
	local b, p = W:boss({ pos = { 400, 0, 0 } }), {}
	for i = 1, 3 do p[i] = W:player({ pos = { 0, 20 * i, 0 } }); p[i].nw2.kh2sora_boss = i < 3 and b or nil end -- (the third only watches)
	return W, b, p
end
local function ids(l) local t = {}; for i, c in ipairs(l) do t[i] = c.id end return t end
local function has(l, id) for _, c in ipairs(l) do if c.id == id then return c end end end

check.run("candidates for the fighters of his fight, on both sides: a ball of r 20 at the newest place; not for who watches, nor for one he holds", function()
	for _, server in ipairs({ true, false }) do
		local W, b, p = world(server)
		local o = orb(W, b, 301, 60, 0, 30, { net = V(70, 0, 30) })
		W:tick()
		for i = 1, 2 do
			local l, by = W.K.TargetCands(p[i], p[i].pos)
			local c = has(l, 301); check.eq(c ~= nil, true); check.eq(by[301], o); check.eq(c.kind, "orb"); check.eq(c.r, 20); check.eq(c.h, 20); check.eq(c.alive, true)
			check.near(c.y, 30 * 2.54, 1e-6); check.eq(c.up, 0, "its place is its middle"); check.near(math.abs(c.x) + math.abs(c.z), (server and 60 or 70) * 2.54, 1e-6)
			check.eq(has(l, b:EntIndex()) ~= nil, true, "and he himself"); check.eq(W.K.TargetRow(p[i], o).id, 301)
		end
		check.eq(has(W.K.TargetCands(p[3], p[3].pos), 301), nil); check.eq(W.K.TargetRow(p[3], o), nil)
		p[1].nw2.kh2sora_cap = 254; check.eq(has(W.K.TargetCands(p[1], p[1].pos), 301), nil); p[1].nw2.kh2sora_cap = nil
		o.kh2sora_gone = true; check.eq(has(W.K.TargetCands(p[1], p[1].pos), 301), nil, "hit already")
	end
end)

check.run("the auto target takes the nearest, the button locks on to it, a flick goes from orb to orb and to him; gone: the lock ends and does not come back by itself", function()
	local W, b, p = world(true)
	local o = { orb(W, b, 301, 50, 0, 30), orb(W, b, 302, 0, 60, 30), orb(W, b, 303, 0, -60, 30) }
	W:tick()
	local pos = V(0, 0, 0)
	local l = W.K.TargetCands(p[1], pos)
	local s = W.K.TargetSora(pos)
	local c = has(l, 301)
	check.eq((Target.auto(l, s, math.atan2(c.x - s.x, c.z - s.z))), 301)
	local st = {}
	check.eq(Target.lock_toggle(st, l, 301, s), 301); check.eq(Target.keep(st, l, s), true)
	local a, z = Target.switch(l, 301, 1, s), Target.switch(l, 301, -1, s)
	check.eq((a == 302 and z == 303) or (a == 303 and z == 302), true, tostring(a) .. " " .. tostring(z))
	check.eq(Target.combo_ctx(l, s, 0, 301).lock ~= nil, true, "a swing turns to it")
	o[1].valid = false; l = W.K.TargetCands(p[1], pos, o[1]); check.eq(has(l, 301), nil); check.eq(Target.keep(st, l, s), false)
end)

check.run("nobody's body: it is not among those who push and are pushed; without orbs the candidates are as before", function()
	local W, b, p = world(true)
	W:tick(); local before = table.concat(ids(W.K.TargetCands(p[1], p[1].pos)), ",")
	local o = orb(W, b, 301, 60, 0, 30); W:tick()
	local _, others = W.K.Bodies(); for _, e in ipairs(others) do check.eq(e ~= o, true) end
	o.valid = false; check.eq(table.concat(ids(W.K.TargetCands(p[1], p[1].pos)), ","), before)
end)

check.run("alive until it is hit, whatever health the engine gives an entity that has none", function()
	for _, server in ipairs({ true, false }) do
		local W, b = world(server)
		local o = orb(W, b, 301, 60, 0, 30, { GetMaxHealth = function() return 100 end })
		check.eq(W.K.IsDead(o), false); o.kh2sora_gone = true; check.eq(W.K.IsDead(o), true)
	end
end)

check.run("a new orb does not make a client look through all entities again and again", function()
	local W, b, p = world(false)
	for _ = 1, 400 do W:tick(); W.K.Bodies() end
	local n, all = 0, W.env.ents.GetAll
	W.env.ents.GetAll = function() n = n + 1 return all() end
	local function looks(k) n = 0; for _ = 1, k do W:tick(); W.K.Bodies() end return n end
	local before = looks(60)
	W:prop({ pos = { 60, 0, 0 }, GetClass = function() return "kh2sora_bossorb" end, kh2sora_orb = true, GetBoss = function() return b end })
	local after = looks(60)
	check.eq(after <= before + 1, true, after .. " looks in 60 ticks, before " .. before)
end)

check.run("the entity: known as an orb from its class on, in the list from Initialize; a client's full update (OnRemove, no new Initialize) does not take it out", function()
	local keep = { ENT = _G.ENT, SERVER = _G.SERVER, CLIENT = _G.CLIENT, Vector = _G.Vector, AddCSLuaFile = _G.AddCSLuaFile, KH2Sora = _G.KH2Sora }
	local ok, err = pcall(function()
		_G.ENT, _G.SERVER, _G.CLIENT, _G.AddCSLuaFile, _G.KH2Sora = {}, false, true, function() end, { Orbs = setmetatable({}, { __mode = "k" }) }
		local VM = { __unm = function(a) return a end }
		_G.Vector = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
		dofile("addon/kh2sora/lua/entities/kh2sora_bossorb.lua")
		check.eq(_G.ENT.kh2sora_orb, true)
		local e = setmetatable({ SetCollisionBounds = function() end }, { __index = _G.ENT })
		e:Initialize(); check.eq(_G.KH2Sora.Orbs[e], true)
		if e.OnRemove then e:OnRemove(true) end
		check.eq(_G.KH2Sora.Orbs[e], true)
	end)
	for _, k in ipairs({ "ENT", "SERVER", "CLIENT", "Vector", "AddCSLuaFile", "KH2Sora" }) do _G[k] = keep[k] end
	if not ok then error(err, 0) end
end)
