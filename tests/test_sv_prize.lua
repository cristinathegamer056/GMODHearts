-- The orbs a beaten Heartless or Nobody leaves (sv_prize.lua), with the real sv_drive.lua, sv_mp.lua, entities/kh2sora_driveorb.lua and cl_orbs.lua under small GMod
-- stubs: which orbs come and where, who gets them, what they give, 256 at most, a build without the rows. All rows here are made up.
local check = require("lib.check")
local VM = {} VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, b) if type(a) == "number" then a, b = b, a end return V(a.x * b, a.y * b, a.z * b) end
function VM:Dot(o) return self.x * o.x + self.y * o.y + self.z * o.z end
function VM:LengthSqr() return self:Dot(self) end
function VM:DistToSqr(o) return (self - o):LengthSqr() end

local now, tick, dt = 100, 0, 1 / 66
local ROOF -- u: a ceiling
local cv, players, hooks, callbacks, logs, all = {}, {}, {}, {}, {}, {}
local function reset()
	for k in pairs(cv) do cv[k] = nil end
	cv.kh2sora_feature_drive, cv.kh2sora_feature_enemies, cv.kh2sora_feature_magic = 1, 1, 1
	cv.kh2sora_mp_max, cv.kh2sora_drive_max, cv.kh2sora_hp_scale = 100, 9, 5
	for _, e in ipairs(all) do e.valid = false end
	players, logs, all, ROOF = {}, {}, {}, nil
end
reset()
_G.SERVER, _G.CLIENT = true, false
_G.Vector, _G.isvector = V, function(v) return getmetatable(v) == VM end
_G.IsValid = function(e) return type(e) == "table" and e.valid ~= false end
_G.CurTime, _G.RealTime = function() return now end, function() return now end
_G.engine = { TickInterval = function() return dt end, TickCount = function() return tick end }
_G.player = { GetAll = function() return players end }
_G.GetConVar = function(n)
	return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetInt = function() return math.floor(cv[n] or 0) end, GetFloat = function() return cv[n] or 0 end }
end
_G.AddCSLuaFile, _G.concommand = function() end, { Add = function() end }
_G.cvars = { AddChangeCallback = function(n, fn) callbacks[n] = callbacks[n] or {}; table.insert(callbacks[n], fn) end }
_G.net = { Receive = function() end }
_G.hook = { Add = function(ev, n, fn) hooks[ev .. "/" .. n] = fn end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local function trace(t) -- a floor at z = 0, perhaps a roof
	local a, b = t.start, t.endpos
	local best, n = 1, nil
	if b.z < 0 and a.z > 0 then best, n = a.z / (a.z - b.z), V(0, 0, 1) end
	if ROOF and b.z > ROOF and a.z < ROOF then best, n = (ROOF - a.z) / (b.z - a.z), V(0, 0, -1) end
	return { Hit = n ~= nil, StartSolid = a.z < 0, Fraction = best, HitPos = a + (b - a) * best, HitNormal = n or V() }
end
_G.util = { TraceLine = trace, AddNetworkString = function() end }

local rows, reads = nil, 0
local fights = {}
_G.KH2Sora = {
	IsSora = function(e) return e ~= nil and e.sora == true end,
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	GenLoad = { read = function(_, rel) check.eq(rel, "kh2sora/gen/prize.lua"); reads = reads + 1; return rows and { v = 1, rows = rows } or nil end },
	MobFight = function(e) return fights[e] end,
	DownT0 = function(p) return p.down and 1 or 0 end,
}
local NAMES = { "Big", "Sort", "Taker", "TookAt", "Ends", "Landed", "From", "Speed", "Start", "Step", "Lies" }
local function nw(e)
	for _, k in ipairs(NAMES) do
		e["Get" .. k] = function(s) return s["_" .. k] end
		e["Set" .. k] = function(s, v) s["_" .. k] = v end
	end
	e._Big, e._Sort, e._TookAt, e._Ends, e._Landed, e._From, e._Speed, e._Start, e._Step, e._Lies = false, 0, 0, 0, 0, V(), V(), 0, 0, false
	return e
end
local function class(client)
	_G.CLIENT, _G.SERVER, _G.ENT = client, not client, {}
	_G.Material, _G.Color = function() end, function(r, g, b) return { r = r, g = g, b = b } end
	dofile("addon/kh2sora/lua/entities/kh2sora_driveorb.lua")
	_G.CLIENT, _G.SERVER = false, true
	return _G.ENT
end
local Server, id = class(false), 0
local function entity(c)
	id = id + 1
	local e = nw(setmetatable({ valid = true, id = id }, { __index = c }))
	e.GetPos, e.SetPos, e.EntIndex = function(s) return s.pos end, function(s, p) s.pos = p end, function(s) return s.id end
	e.GetClass, e.IsDormant, e.Remove = function() return "kh2sora_driveorb" end, function() return false end, function(s) s.valid = false end
	for _, k in ipairs({ "SetModel", "SetMoveType", "SetSolid", "SetCollisionGroup", "DrawShadow", "NextThink", "SetRenderBounds" }) do e[k] = function() end end
	return e
end
_G.ents = {
	Create = function(c)
		check.eq(c, "kh2sora_driveorb")
		local e = entity(Server)
		e.Spawn = function(s) s.born = s.pos; s:Initialize() end
		all[#all + 1] = e
		return e
	end,
	FindByClass = function() local t = {}; for _, e in ipairs(all) do if e.valid then t[#t + 1] = e end end return t end,
}
dofile("addon/kh2sora/lua/kh2sora/sv_mp.lua")
dofile("addon/kh2sora/lua/kh2sora/sv_drive.lua")
local function loadPrize() dofile("addon/kh2sora/lua/kh2sora/sv_prize.lua") end
loadPrize()
local Orbs, Drive, Params = require("kh2sora.core.orbs"), require("kh2sora.core.drive"), require("kh2sora.core.params")

local function sora(x, y, hp, form)
	id = id + 1
	local p = { sora = true, valid = true, id = id, hp = hp or 50, max = 100, form = form or 0, pos = V(x, y, 0) }
	p.Alive = function(s) return not s.dead end
	p.GetPos, p.EntIndex, p.GetKS_form = function(s) return s.pos end, function(s) return s.id end, function(s) return s.form end
	p.Health, p.GetMaxHealth, p.SetHealth = function(s) return s.hp end, function(s) return s.max end, function(s, v) s.hp = v end
	p.IsPlayer = function() return true end
	p.nw = {}
	for _, k in ipairs({ "SetNW2Int", "SetNW2Float", "SetNW2Bool" }) do p[k] = function(s, n, v) s.nw[n] = v end end
	players[#players + 1] = p
	return p
end
local function run(s)
	for _ = 1, math.floor(s / dt + 0.5) do
		tick, now = tick + 1, now + dt
		for _, e in ipairs(all) do if e.valid then e:Think() end end
	end
end
local function count(sort, big)
	local n = 0
	for _, e in ipairs(all) do if e.valid and not e.taken and e._Sort == sort and (big == nil or e._Big == big) then n = n + 1 end end
	return n
end
local function said(what) local n = 0; for _, l in ipairs(logs) do if l:find(what, 1, true) then n = n + 1 end end return n end
local function enemy(x, y, z)
	return { valid = true, kh2sora_boss = true, kh2sora_mob = true, GetPos = function() return V(x, y, z) end, GetBossName = function() return "shadow" end,
		HULL_MIN = V(-16, -16, 0), HULL_MAX = V(16, 16, 72), OBBMins = function() return V(-16, -16, 0) end, OBBMaxs = function() return V(16, 16, 72) end }
end
local function event(e, ev) return hooks["KH2Sora.MobEvent/kh2sora_prize"](e, {}, ev, now) end

rows = { [1] = { 2, 1, 0, 0, 0, 0 }, [2] = { 0, 0, 3, 1, 0, 0 }, [3] = { 1, 0, 1, 0, 1, 1 }, [4] = { 0, 0, 0, 0, 0, 0 }, [5] = { 200, 0, 100, 0, 0, 0 }, [72] = { 0, 1, 0, 0, 0, 0 } }

check.run("a row: its orbs, of each kind, at that place; a row nobody has is 72; the rows are read once", function()
	reset()
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 1, nil), 3); check.eq(count(Orbs.HP, false), 2); check.eq(count(Orbs.HP, true), 1)
	check.eq(all[1].born.z, 50)
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 2, nil), 4); check.eq(count(Orbs.MP, false), 3); check.eq(count(Orbs.MP, true), 1)
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 3, nil), 4); check.eq(count(Orbs.DRIVE, false), 1); check.eq(count(Orbs.DRIVE, true), 1)
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 4, nil), 0)
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 999, nil), 1); check.eq(count(Orbs.HP, true), 2)
	check.eq(reads, 1)
end)

check.run("the event: from its lock-on part, under a roof from the roof; it may be gone right after; other events are not ours", function()
	reset()
	local e, by = enemy(10, 20, 0), sora(500, 0)
	fights[e] = { killer = by }
	check.eq(event(e, { "shout", 3, 1 }), nil); check.eq(#all, 0)
	check.eq(event(e, { "prize", 1 }), nil, "a hook that answers would stop the others"); check.eq(#all, 3)
	check.eq(all[1].born.x, 10); check.eq(all[1].born.y, 20); check.near(all[1].born.z, 57 / 2.54, 0.01)
	check.eq(said("by=" .. by.id), 1)
	e.valid, fights[e] = false, nil
	run(1); check.eq(count(Orbs.HP) , 3)
	reset(); ROOF = 10
	event(enemy(0, 0, 0), { "prize", 1 }); check.eq(#all, 3); check.near(all[1].born.z, 10, 0.01); check.eq(said("by=0"), 1, "nobody beat it")
end)

check.run("an error costs one line, not the hook chain", function()
	reset()
	event({ valid = true }, { "prize", 1 })
	check.eq(said("MOB ERROR prize"), 1)
end)

check.run("HP: KH2's points through the health scale, never over the maximum; a full one takes it for nothing", function()
	reset()
	local p = sora(0, 0, 50)
	check.eq(KH2Sora.PrizeTake(p, Orbs.HP, false), 5); check.eq(p.hp, 55)
	check.eq(KH2Sora.PrizeTake(p, Orbs.HP, true), 25); check.eq(p.hp, 80)
	check.eq(KH2Sora.PrizeTake(p, Orbs.HP, true), 20); check.eq(p.hp, 100)
	check.eq(KH2Sora.PrizeTake(p, Orbs.HP, true), 0); check.eq(p.hp, 100)
	p.hp = 130; check.eq(KH2Sora.PrizeTake(p, Orbs.HP, true), 0); check.eq(p.hp, 130, "more than his maximum (another addon): it stays")
	p.hp, cv.kh2sora_hp_scale = 1, 0.1; check.eq(KH2Sora.PrizeTake(p, Orbs.HP, false), 1, "at least 1")
	p.sora = false; check.eq(KH2Sora.PrizeTake(p, Orbs.HP, false), 0)
	reset()
	p = sora(0, 0, 100)
	KH2Sora.PrizeDrop(V(0, 0, 5), 1, p)
	for _, e in ipairs(all) do e.orb.vx, e.orb.vz = 0, 0 end
	run(5)
	check.eq(#ents.FindByClass(), 0, "taken all the same"); check.eq(p.hp, 100)
end)

check.run("MP: his pool; while MP Charge runs 12 GFR of it a point, and its end is a full pool; MP off: none come", function()
	reset()
	local p = sora(0, 0)
	local m = KH2Sora.MPOf(p)
	KH2Sora.MPSet(p, 95)
	check.eq(KH2Sora.PrizeTake(p, Orbs.MP, false), 1); check.eq(m.mp, 96); check.eq(p.nw.kh2sora_mp, 96, "the clients hear of it")
	check.eq(KH2Sora.PrizeTake(p, Orbs.MP, true), 3); check.eq(KH2Sora.PrizeTake(p, Orbs.MP, true), 1); check.eq(m.mp, 100)
	check.eq(KH2Sora.PrizeTake(p, Orbs.MP, true), 0)
	KH2Sora.MPSpend(p, 255, "test")
	local left = m.charge
	KH2Sora.PrizeTake(p, Orbs.MP, false); check.eq(m.charge, left - 12); check.eq(m.mp, 0, "no MP before its end")
	KH2Sora.PrizeTake(p, Orbs.MP, true); check.eq(m.charge, left - 48)
	KH2Sora.MPPause(p, true); KH2Sora.PrizeTake(p, Orbs.MP, false); check.eq(m.charge, left - 60, "a running Limit stops the clock, not the orb")
	KH2Sora.MPPause(p, nil)
	m.charge = 30
	KH2Sora.PrizeTake(p, Orbs.MP, true); check.eq(m.charge, 0); check.eq(m.mp, 100); check.eq(p.nw.kh2sora_mpcharge, 0); check.eq(said("MP charge done"), 1)
	cv.kh2sora_feature_magic = 0
	check.eq(KH2Sora.PrizeTake(p, Orbs.MP, false), 0)
	check.eq(KH2Sora.PrizeDrop(V(), 2, p), 0); check.eq(KH2Sora.PrizeDrop(V(), 1, p), 3)
end)

check.run("Drive: the way of every Drive orb", function()
	reset()
	local p = sora(0, 0)
	check.eq(KH2Sora.PrizeTake(p, Orbs.DRIVE, true), 3); check.eq(p.kh2sora_drive.pts, 3)
end)

for _, n in ipairs({ 1, 4, 8 }) do
	check.run(n .. " Soras round one place: each orb is paid once, to one", function()
		reset()
		math.randomseed(n)
		for i = 1, n do local a = i * 2 * math.pi / n; sora(math.cos(a) * 30, math.sin(a) * 30, 10) end
		KH2Sora.PrizeDrop(V(0, 0, 5), 3, players[1]) -- one small HP, one small MP, a small and a big Drive
		for _, p in ipairs(players) do KH2Sora.MPSet(p, 0) end
		local paid, real = {}, KH2Sora.PrizeTake
		for _, e in ipairs(all) do e.orb.vx, e.orb.vz = 0, 0 end
		KH2Sora.PrizeTake = function(p, sort, big) paid[#paid + 1] = sort; return real(p, sort, big) end
		run(5)
		KH2Sora.PrizeTake = real
		local hp, mp, dr = 0, 0, 0
		for _, p in ipairs(players) do hp, mp, dr = hp + p.hp - 10, mp + KH2Sora.MPOf(p).mp, dr + (p.kh2sora_drive and p.kh2sora_drive.pts or 0) end
		check.eq(hp, 5); check.eq(mp, 1); check.eq(dr, 4); check.eq(#ents.FindByClass(), 0); check.eq(#paid, 2, "HP and MP; Drive has its old way")
	end)
end

check.run("Anti Form and one who lies beaten walk over HP orbs; the next one gets them; Anti takes MP", function()
	reset()
	local anti, down = sora(5, 0, 10, 6), sora(0, 5, 10)
	down.down = true
	KH2Sora.PrizeDrop(V(0, 0, 5), 1, anti)
	for _, e in ipairs(all) do e.orb.vx, e.orb.vz = 0, 0 end
	run(5); check.eq(count(Orbs.HP), 3); check.eq(anti.hp + down.hp, 20)
	local p = sora(30, 0, 10)
	run(1); check.eq(count(Orbs.HP), 0); check.eq(p.hp, 10 + 5 + 5 + 25)
	KH2Sora.MPSet(anti, 0); players = { anti }
	KH2Sora.PrizeDrop(V(0, 0, 5), 2, anti)
	for _, e in ipairs(all) do if e.valid then e.orb.vx, e.orb.vz = 0, 0 end end
	run(5); check.eq(KH2Sora.MPOf(anti).mp, 6)
end)

check.run("256 in all, whatever their kind", function()
	reset()
	KH2Sora.OrbDrop(V(0, 0, 50), 10, 0, "npc", 1)
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 5, nil), 246); check.eq(count(Orbs.HP), 200); check.eq(count(Orbs.MP), 46)
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 1, nil), 0); check.eq(KH2Sora.OrbDrop(V(0, 0, 50), 1, 0, "npc", 1), 0)
	reset()
end)

check.run("the switches: each kind goes with its own", function()
	reset()
	KH2Sora.PrizeDrop(V(0, 0, 50), 3, nil)
	cv.kh2sora_feature_drive = 0
	for _, fn in ipairs(callbacks.kh2sora_feature_drive) do fn(nil, 1, 0) end
	check.eq(count(Orbs.DRIVE), 0); check.eq(count(Orbs.HP), 1); check.eq(count(Orbs.MP), 1)
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 3, nil), 2, "Drive Forms off: no Drive orbs")
	cv.kh2sora_feature_enemies = 0
	run(dt); check.eq(#ents.FindByClass(), 0)
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 1, nil), 0)
	reset()
	KH2Sora.PrizeDrop(V(0, 0, 50), 3, nil)
	cv.kh2sora_feature_magic = 0
	run(dt); check.eq(count(Orbs.MP), 0); check.eq(count(Orbs.HP), 1); check.eq(count(Orbs.DRIVE), 2)
end)

check.run("a build without the rows: Drive orbs only, one line", function()
	reset()
	local keep = rows
	rows = nil
	loadPrize()
	check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 1, nil), 2); check.eq(KH2Sora.PrizeDrop(V(0, 0, 50), 2, nil), 2)
	check.eq(count(Orbs.DRIVE, false), 4); check.eq(#all, 4)
	check.eq(said("no gen/prize.lua"), 1)
	rows = keep
	loadPrize()
end)

check.run("the player's own build, if its folder is named: rows of six, and row 72", function()
	local dir = os.getenv("KH2SORA_MOB_GEN")
	local f = dir and loadfile(dir .. "/prize.lua")
	if not f then print("SKIP no prize.lua in KH2SORA_MOB_GEN"); return end
	local t, n = f(), 0
	for _, r in pairs(t.rows) do n = n + 1; check.eq(#r, 6) end
	check.eq(n > 100, true); check.eq(t.rows[72] ~= nil, true)
end)

-- ---------------------------------------------------------------- the client
local Client = class(true)
_G.CLIENT = true
local sounds, glows, drawn, have = {}, {}, nil, {}
KH2Sora.Sound = { play_effect = function(_, elem) sounds[#sounds + 1] = elem end }
KH2Sora.FX = { elem = function(n) return have[n] end, body = function(_, elem) glows[#glows + 1] = elem end, draw = function(l) drawn = l end }
_G.EyePos, _G.EyeAngles = function() return V(-100, 0, 0) end, function() return { Forward = function() return V(1, 0, 0) end } end
dofile("addon/kh2sora/lua/kh2sora/cl_orbs.lua")
_G.CLIENT = false
local function seen(x, sort, big)
	local e = entity(Client)
	e.pos, e._From, e._Start, e._Lies, e._Ends, e._Sort, e._Big = V(x), V(x), now, true, now + 10, sort, big or false
	e:Initialize(); e:Think()
	return e
end
local function look(small, big, frames) local f = {}; for i = 1, frames do f[i] = { batches = {} } end return { small = small, big = big, frames = f } end

check.run("client: each kind has its own look, size and height; what this build lacks is a coloured glow", function()
	reset()
	have = { orb = look(0.9, 1.7, 48), hporb = look(0.7, 1.5, 48), mporb = look(0.5, 0.8, 40) }
	local a, b, c = seen(0, Orbs.HP, true), seen(10, Orbs.MP), seen(20, Orbs.DRIVE)
	drawn = nil; KH2Sora.DrawOrbs()
	check.eq(#drawn, 3)
	check.eq(drawn[1].elem, "orb"); check.eq(drawn[2].elem, "mporb"); check.eq(drawn[3].elem, "hporb")
	check.eq(drawn[3].scale, 1.5); check.eq(drawn[2].scale, 0.5); check.eq(drawn[2].inst.e, have.mporb); check.eq(drawn[2].frame < 40, true)
	check.near(drawn[3].pos.z, 27 / 2.54, 1e-6); check.near(drawn[2].pos.z, 16 / 2.54, 1e-6)
	local cols = {}
	_G.render = { SetMaterial = function() end, DrawSprite = function(_, _, _, col) cols[#cols + 1] = col end }
	for _, e in ipairs({ a, b, c }) do e:Draw() end
	check.eq(#cols, 0)
	have = { orb = have.orb }
	drawn = nil; KH2Sora.DrawOrbs(); check.eq(#drawn, 1); check.eq(drawn[1].elem, "orb")
	for _, e in ipairs({ a, b, c }) do e:Draw() end
	check.eq(#cols, 4, "two sprites each for HP and MP")
	check.eq(cols[1].g > cols[1].b, true, "HP green"); check.eq(cols[3].b > cols[3].r, true, "MP blue")
	for _, e in ipairs({ a, b, c }) do e.valid = false end
	KH2Sora.DrawOrbs()
end)

check.run("client: each kind's own sounds, one glow for all", function()
	sounds, glows = {}, {}
	local p = sora(0, 0)
	for _, s in ipairs({ Orbs.HP, Orbs.MP, Orbs.DRIVE }) do
		local e = seen(0, s)
		now = now + 0.05; e._Landed, e._Step = 1, 3; e:Think()
		now = now + 0.11; e:Think()
		e._Taker, e._TookAt = p, now; e:Think()
		e.valid = false
	end
	check.eq(table.concat(sounds, " "), "hporb_land hporb_get mporb_land mporb_get orb_land orb_get")
	check.eq(glows[1], "orbglow")
end)
