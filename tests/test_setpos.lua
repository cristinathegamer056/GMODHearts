-- sv_setpos.lua: a server SetPos (map teleport, admin goto) of a Sora whose commands are late. Measured in all 3-copy logs (2026-12-15):
-- with a command of his in that tick 0 of 3428 lost; without one 64 of 529: the engine's physics step put him back on the old place.
-- The real file here; the frame (Tick, commands, Thinks, physics, event queue) and the engine's undo are made up.
local check = require("lib.check")
local function vec(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end
local function frame(o) -- o.cmd[t] = a command in tick t; o.tick / o.think / o.late (t, p) = other code; o.undo = the engine undoes it
	local hooks, sents, tc, logs = {}, {}, 0, 0
	local p = { valid = true, pos = vec(), mt = 2, sora = true }
	function p:IsValid() return true end
	function p:GetPos() return self.pos end
	CALLS = {}
	ENGINE = function(s, v, ...) CALLS[#CALLS + 1] = { n = select("#", ...) + 2, s, v, ... } s.pos = v return "r1", nil, "r3" end
	ENT, PLY = { SetPos = ENGINE }, {}
	FindMetaTable = function(n) return n == "Player" and PLY or ENT end
	setmetatable(p, { __index = function(_, k) local v = PLY[k] if v ~= nil then return v end return ENT[k] end }) -- GMod's extensions/player.lua
	if o.before then o.before() end
	p.IsPlayer = function() return true end
	function p:Alive() return true end
	function p:InVehicle() return o.seat == true end
	function p:GetMoveType() return self.mt end
	function p:GetParent() return nil end
	function p:EntIndex() return 2 end
	local ent
	SERVER, CLIENT, MOVETYPE_WALK = true, false, 2
	IsValid = function(e) return type(e) == "table" and e.valid == true end
	engine = { TickCount = function() return tc end }
	CurTime = function() return tc * 0.015 end
	hook = { Add = function(e, _, f) hooks[e] = f end }
	player = { GetAll = function() return { p } end }
	scripted_ents = { Register = function(t, n) sents[n] = t end }
	ents = { Create = function(n)
		ent = setmetatable({ valid = true, Spawn = function() end, NextThink = function() end, Fire = function(s) s.due = true end }, { __index = sents[n] })
		return ent end }
	KH2Sora = { IsSora = function(q) return q.sora end, Log = function() logs = logs + 1 end }
	dofile("addon/kh2sora/lua/kh2sora/sv_setpos.lua")
	local seen = {}
	local target = p.pos -- where his last command left him: the engine's aim for his shadow
	for t = 1, o.n or 12 do
		tc = t
		if o.refresh == t then dofile("addon/kh2sora/lua/kh2sora/sv_setpos.lua") end
		if o.tick then o.tick(t, p) end
		hooks.Tick()
		if o.cmd == nil or o.cmd[t] then
			if o.walk then p.pos = vec(p.pos.x + o.walk, p.pos.y, p.pos.z) end
			target = p.pos
			hooks.PlayerPostThink(p)
		end
		if o.think then o.think(t, p) end
		if ent then ent:Think() end
		if o.think2 then o.think2(t, p) end -- an entity that thinks after ours
		if o.lift then p.pos = vec(p.pos.x, p.pos.y, p.pos.z + o.lift) end
		if o.behind and t == o.behind then p.pos = vec(p.pos.x - 15) end -- the shadow lags: 15 u behind his own place
		if o.undo and t ~= o.behind and target ~= p.pos then p.pos = target end
		if ent and ent.due then ent.due = false ent:AcceptInput("kh2sora_setpos") end
		if o.late then o.late(t, p) end
		seen[t] = p.pos
	end
	return seen, logs, p
end
local function at(t, v) return function(n, p) if n == t then p:SetPos(v) end end end
local FAR = vec(500, 100, 0)
local late = { true, true, true, false, false, false, false, true, true, true, true, true }

check.run("no command in that tick and the engine undoes it: he is at the new place in every snapshot, and stays", function()
	for _, where in ipairs({ "tick", "think", "think2", "late" }) do
		local seen, logs = frame({ cmd = late, undo = true, [where] = at(4, FAR) })
		for t = 4, 12 do check.eq(seen[t].x, 500, where .. " tick " .. t) end
		check.eq(logs, 1, where .. ": said once")
	end
end)
check.run("from an entity's Think right after his command, undone by the engine: kept too", function()
	local seen, logs = frame({ undo = true, think = at(4, FAR) })
	check.eq(seen[4].x, 500); check.eq(seen[12].x, 500); check.eq(logs, 1)
	check.eq(frame({ undo = true, think2 = at(4, FAR) })[12].x, 500)
end)
local PATH = "addon/kh2sora/lua/kh2sora/sv_setpos.lua"
check.run("only players: an entity's SetPos stays the engine's own", function()
	local _, _, p = frame({ n = 1 })
	check.eq(ENT.SetPos, ENGINE); check.eq(p.SetPos ~= ENGINE, true)
end)
check.run("other addons: arguments, return values, one call; a wrap of theirs before, after, on Entity, and a Lua refresh", function()
	local log, player0
	local function wrap(t, name) local was = t.SetPos or ENT.SetPos t.SetPos = function(...) log[#log + 1] = name return was(...) end end
	local _, _, p = frame({ n = 2, before = function() wrap(PLY, "before") end })
	local function call()
		log, CALLS = {}, {}
		local a, b, c = p:SetPos(vec(7), "x", nil, 5)
		check.eq(a, "r1"); check.eq(b, nil); check.eq(c, "r3"); check.eq(p.pos.x, 7)
		check.eq(#CALLS, 1, "the engine's once"); check.eq(CALLS[1].n, 5); check.eq(CALLS[1][3], "x"); check.eq(CALLS[1][5], 5)
		return table.concat(log, " ")
	end
	log = {}
	check.eq(call(), "before")
	wrap(PLY, "after") check.eq(call(), "after before")
	dofile(PATH) dofile(PATH) check.eq(call(), "after before", "refreshed twice")
	local _, _, q = frame({ n = 2 })
	p = q
	wrap(ENT, "entity") check.eq(call(), "entity", "a wrap on Entity after ours")
	local ours = PLY.SetPos
	dofile(PATH) check.eq(PLY.SetPos, ours, "no second wrap")
end)
check.run("after a refresh the new file's rule is asked", function()
	local seen = frame({ n = 12, cmd = late, undo = true, refresh = 3, think2 = at(4, FAR) })
	check.eq(seen[4].x, 500); check.eq(seen[12].x, 500)
end)
check.run("an error in our part never stops the teleport, and is said once", function()
	local _, logs, p = frame({ n = 2 })
	local n0 = 0
	KH2Sora.Log = function() n0 = n0 + 1 end
	KH2Sora.IsSora = function() error("broken") end
	p:SetPos(vec(9)) p:SetPos(vec(11))
	check.eq(p.pos.x, 11); check.eq(n0, 1)
end)
check.run("his shadow lagged 15 u behind him just before: undone onto his last command's place, kept all the same", function()
	local seen, logs = frame({ cmd = late, walk = 18, undo = true, behind = 3, tick = at(4, FAR) })
	for t = 4, 7 do check.eq(seen[t].x, 500, "tick " .. t) end
	check.eq(logs, 1)
end)
check.run("also a short one (12 u)", function()
	check.eq(frame({ cmd = late, undo = true, tick = at(4, vec(12)) })[12].x, 12)
end)
check.run("with his command in that tick, or no undo: nothing to do", function()
	local seen, logs = frame({ undo = true, tick = at(4, FAR) })
	check.eq(seen[12].x, 500); check.eq(logs, 0)
	seen, logs = frame({ cmd = late, tick = at(4, FAR) })
	check.eq(seen[12].x, 500); check.eq(logs, 0)
end)
check.run("a second teleport before his next command wins, also one back to the first place", function()
	check.eq(frame({ cmd = late, undo = true, tick = function(t, p) at(4, FAR)(t, p) at(6, vec(900))(t, p) end })[12].x, 900)
	check.eq(frame({ cmd = late, undo = true, tick = function(t, p) at(4, FAR)(t, p) at(6, vec(0.1))(t, p) end })[12].x < 1, true)
end)
check.run("walking with late commands, a lift, small nudges: never touched", function()
	local seen, logs = frame({ cmd = { true, false, true, true, false, true, true, false, false, true, true, true }, walk = 18 })
	check.eq(seen[12].x, 8 * 18); check.eq(logs, 0)
	seen, logs = frame({ cmd = late, lift = 6 })
	check.eq(seen[12].z, 72); check.eq(logs, 0)
	seen, logs = frame({ cmd = late, undo = true, tick = at(4, vec(2)) })
	check.eq(logs, 0)
end)
check.run("in a seat, in noclip, not Sora: not ours", function()
	for _, o in ipairs({ { seat = true }, { mt = 8 }, { sora = false } }) do
		local _, logs = frame({ cmd = late, undo = true, seat = o.seat, tick = function(t, p) if o.mt then p.mt = o.mt end if o.sora == false then p.sora = false end at(4, FAR)(t, p) end })
		check.eq(logs, 0)
	end
end)
