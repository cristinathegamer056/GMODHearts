-- What many Heartless and Nobodies cost the server, offline: KH2's own scripts on the real server files (sv_mob.lua, sv_mobhit.lua, sv_mobrc.lua, sv_boss.lua), GMod a cheap
-- stub (tests/lib/svboss_stub.lua, its slow parts put aside here). So it is the time of our Lua alone: traces, the wire and the entity's own calls cost next to nothing
-- here and must be measured in the game (tests/live/mobs_cost_new.live; the pictures: mobs_bench_cl.lua). One at a time, with nothing else running; the median of several runs.
--   luajit tools/mobs_bench.lua <kind[+kind..]> <enemies> <players> <ticks> [mode] [out]      (cwd = repo root)
--   KH2SORA_MOB_GEN = folders of gen tables, ";" between them (boss_shadow.lua ..)
--   mode  time (nothing given): "BENCH <kinds> n= p= jit= ms= p50= p99= kb= calls=": ms a tick (mean, middle, slowest 1 %), KB of garbage a tick, traces a tick
--         same: writes all that leaves the server (messages, places, the values on the entities and players, log lines) to out, tick by tick: the guard for changes that
--         may cost less and must change nothing. KH2-derived: never in git
--         work: "WORK .. ops=": LuaJIT's own instructions a tick, by its interpreter. No clock, so the same on a busy PC and in every run: to compare two versions by.
--         What the engine's and LuaJIT's own functions and the garbage collector take is not in it
--         It runs without the compiler: a change that LuaJIT cannot digest looks good here and is dearer in truth (2026-12-28: once). Always the time mode too
--         prof: LuaJIT's own profiler by line (out = f: by function, f2: with its caller, whole: with all it calls)
-- A tick is 15 ms, as a server's; the players walk round among them and one strikes now and then (without taking HP) and presses what he is offered. One that leaves is put there anew.
package.path = "addon/kh2sora/lua/?.lua;addon/kh2sora/lua/?/init.lua;tests/?.lua;" .. package.path
local kinds, N, P, TICKS, mode, out = arg[1], tonumber(arg[2]), tonumber(arg[3]), tonumber(arg[4]), arg[5] or "time", arg[6]
local gens = os.getenv("KH2SORA_MOB_GEN")
if not (kinds and N and P and TICKS and gens) then io.stderr:write("mobs_bench: <kind[+kind]> <enemies> <players> <ticks> [time|work|same|prof] [out], KH2SORA_MOB_GEN\n"); os.exit(2) end
local STEP, WARM = 0.015, 1200
jit.opt.start("maxtrace=4000", "maxmcode=8192") -- (core/fastcode.lua, as the game has it)
setfenv(1, require("lib.svboss_stub"))

-- entities in the order they were made, whatever address their table has (pairs() of the addon's files): the same run gives the same bytes
if mode == "same" or mode == "work" then
	local real, nr = pairs, setmetatable({}, { __mode = "k" })
	bench_nr = nr
	_G.pairs = function(t)
		local k = real(t)(t)
		if type(k) ~= "table" then return real(t) end
		local l = {}
		for key in real(t) do l[#l + 1] = key end
		table.sort(l, function(a, b) return (nr[a] or nr[a.ent] or 0) < (nr[b] or nr[b.ent] or 0) end)
		local i = 0
		return function() repeat i = i + 1 until l[i] == nil or t[l[i]] ~= nil return l[i], l[i] and t[l[i]] end
	end
end
for k, v in pairs({ kh2sora_feature_enemies = "1", kh2sora_enemy_level = "50", kh2sora_enemy_limit = "9999", kh2sora_enemy_admins = "-1", kh2sora_enemy_difficulty = "1", kh2sora_debug_boss = "0" }) do cv[k] = v end
do local real = _G.GetConVar -- (the engine's answer is a number at once)
	local known = {}
	_G.GetConVar = function(n)
		if known[n] == nil then
			local c = real(n)
			if c then local b, i, fl, s = c:GetBool(), c:GetInt(), c:GetFloat(), c:GetString()
				c = { GetBool = function() return b end, GetInt = function() return i end, GetFloat = function() return fl end, GetString = function() return s end } end
			known[n] = c or false
		end
		return known[n] or nil
	end
end
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.bit = require("bit")
_G.engine = { TickInterval = function() return STEP end, TickCount = function() return math.floor(now / STEP + 0.5) end }
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
_G.FrameTime = function() return STEP end
_G.hook.Run = function(ev) if ev == "PlayerShouldTakeDamage" then return true end end
function V:DistToSqr(b) local x, y, z = self.x - b.x, self.y - b.y, self.z - b.z; return x * x + y * y + z * z end
local traces = 0
local UP, flat, free = Vector(0, 0, 1), {}, {}
_G.util.TraceLine = function(t)
	traces = traces + 1
	local s, e = t.start, t.endpos
	local r = t.output or {}
	r.Hit, r.StartSolid, r.HitNormal = (s.z >= 0) ~= (e.z >= 0) or e.z == 0, false, UP
	local at = r.HitPos or Vector()
	at.x, at.y, at.z = s.x, s.y, 0
	r.HitPos = at
	return r
end
_G.util.TraceHull = function(t)
	traces = traces + 1
	local s, e, r = t.start, t.endpos, t.output or {}
	r.Hit, r.StartSolid, r.Fraction, r.HitPos, r.HitNormal = not t.ignoreworld and s.z >= 0 and e.z < 0, false, 1, e, UP
	return r
end
for i = 3, P do mkply(i, 0, 0) end
while players[P + 1] do table.remove(players) end
for _, p in ipairs(players) do
	p.IsFlagSet, p.GetObserverMode, p.InVehicle = function() return false end, function() return 0 end, function() return false end
	p.Health, p.Armor = function() return 100 end, function() return 0 end
	p.TakeDamageInfo = function(s, d) s.took = (s.took or 0) + 1 end
end
KH2Sora.InAir = function() return false end
local create, nMade = _G.ents.Create, 0
_G.ents.Create = function(c)
	made = {}
	local e = create(c)
	nMade = nMade + 1
	local id = 100 + nMade
	for _, n in ipairs({ "SetHealth", "SetMaxHealth", "SetNoDraw", "AddEffects", "RemoveEffects" }) do e[n] = function() end end
	function e:EntIndex() return id end
	function e:SetPos(v) local p = self.pos; p.x, p.y, p.z = v.x, v.y, v.z end -- (as the engine: it copies)
	function e:SetAngles(a) self.yaw = a.y end
	function e:SetNW2Bool(k, v) self.nw2 = self.nw2 or {}; self.nw2[k] = v end
	if bench_nr then bench_nr[e] = id end
	return e
end
if mode ~= "same" then
	local no, m = function() end, { w = {}, u = {}, lines = {} }
	for k, f in pairs(_G.net) do if type(f) == "function" and k ~= "Receive" then _G.net[k] = no end end
end
include("kh2sora/sv_ring.lua")
for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobrc" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
local MobGen, names = require("kh2sora.core.mobgen"), {}
for k in kinds:gmatch("[^+]+") do
	local gen
	for dir in gens:gmatch("[^;]+") do gen = gen or loadfile(dir .. "/boss_" .. k .. ".lua") end
	KH2Sora.MobRegister(k, assert(MobGen.def(k, setfenv(assert(gen, "no gen of " .. k), {})())), MobGen.ROWS[k])
	names[#names + 1] = k
end
math.randomseed(7)
local list, back = {}, 0
local function put(i)
	local a, r = i * 2.4, 150 + 60 * math.sqrt(i)
	list[i] = assert(KH2Sora.MobSpawn(names[(i - 1) % #names + 1], Vector(r * math.cos(a), r * math.sin(a), 0), a * 57, players[1]))
end
for i = 1, N do put(i) end
local BLOW = { power = 0, react = 3, ks1 = 50, ks2 = 0, type = 0, refself = 1 }
local order = { "Tick/kh2sora_mobhit", "Tick/kh2sora_mobattack", "Think/kh2sora_mob", "Think/kh2sora_mobrc" }
local h1, h2, h3, h4 = hooks[order[1]], hooks[order[2]], hooks[order[3]], hooks[order[4]]
local t, pressed, BossCmd = 0, 0, require("kh2sora.core.bosscmd")
local function world() -- what the players do; not counted
	t = t + 1
	now = now + STEP
	for i, p in ipairs(players) do
		local a = t / 260 + i * 1.6
		local r = 200 + 90 * math.sin(t / 170 + i)
		if (p.nw2.kh2sora_cap or 0) == 0 then
			p.pos = Vector(r * math.cos(a), r * math.sin(a), 0)
			p.yaw = (a * 57.3 + 180) % 360
		end
		p.hurt = {}
	end
	for i = 1, N do if not IsValid(list[i]) then back = back + 1; put(i) end end
	if t % 45 == 0 then
		local p = players[(t / 45) % P + 1]
		local e = list[(t / 45) % N + 1]
		if e:GetPos():DistToSqr(p.pos) < 300 * 300 then KH2Sora.MobTakeHit(e, p, BLOW, nil, 0) end
	end
	if t % 30 == 0 then -- he presses what he is offered
		local p = players[(t / 30) % P + 1]
		local e = p.nw2.kh2sora_mob
		local f = IsValid(e) and KH2Sora.MobFight(e)
		if f then
			local v = { BossCmd.view(f.run.fight, p.id) }
			for s = 1, #v do if v[s] ~= 0 and not BossCmd.NOTHING[v[s]] then pressed = pressed + 1; KH2Sora.MobPress(p, v[s], s - 1) break end end
		end
	end
	if #sent > 400 then for i = #sent, 1, -1 do sent[i] = nil end end
end
local function tick() if h1 then h1() end if h2 then h2() end h3() if h4 then h4() end end

if mode == "same" then
	local fh = assert(io.open(out, "wb"))
	local function text(v)
		if type(v) == "number" then return ("%.14g"):format(v) end
		if type(v) ~= "table" then return tostring(v) end
		if v.EntIndex then return "#" .. v:EntIndex() end
		if v.removed then return "NULL" end
		local ks, l = {}, {}
		for k in pairs(v) do ks[#ks + 1] = k end
		table.sort(ks, function(a, b) if type(a) == type(b) then return a < b end return type(a) == "number" end)
		for _, k in ipairs(ks) do l[#l + 1] = tostring(k) .. "=" .. text(v[k]) end
		return "(" .. table.concat(l, " ") .. ")"
	end
	local real = tostring
	for _ = 1, TICKS do
		world()
		sent, logs = {}, {}
		tick()
		fh:write("T ", t, "\n")
		for _, m in ipairs(sent) do fh:write(" S ", text(m), "\n") end
		for _, l in ipairs(logs) do fh:write(" L ", l, "\n") end
		for i = 1, N do local e = list[i]; fh:write(" E ", e:EntIndex(), " ", text(e.pos), " ", text(e.yaw), " ", text(e.nw), " ", text(e.nw2), " ", text(e.notsolid), "\n") end
		for _, p in ipairs(players) do fh:write(" P ", text(p.nw2), " ", text(p.took), " ", text(p.pos), "\n") end
	end
	fh:write("dice ", math.random(), " traces ", traces, "\n")
	fh:close()
	print(("SAME %s n=%d p=%d ticks=%d back=%d press=%d"):format(kinds, N, P, TICKS, back, pressed))
	return
end
if mode == "work" then
	jit.off(); jit.flush()
	local n = 0
	for _ = 1, 100 do world(); tick() end
	for _ = 1, TICKS do
		world()
		debug.sethook(function() n = n + 1 end, "", 100)
		tick()
		debug.sethook()
	end
	print(("WORK %s n=%d p=%d ops=%.0f"):format(kinds, N, P, n * 100 / TICKS))
	return
end
for _ = 1, WARM do world(); tick() end
local seen, samples, prof = {}, 0, mode == "prof" and require("jit.profile") or nil
if prof then prof.start((out or "l"):sub(1, 1) .. "i1", function(th, n)
	if out == "whole" then -- each function with all that it calls
		local was = {}
		for w in prof.dumpstack(th, "FZ;", 60):gmatch("[^;]+") do
			w = w:gsub("addon/kh2sora/lua/kh2sora/", "")
			if not was[w] then was[w] = true; seen[w] = (seen[w] or 0) + n end
		end
		samples = samples + n
		return
	end
	local s = prof.dumpstack(th, out == "f2" and "FZ;" or out == "f" and "F" or "pl", out == "f2" and 2 or 1):gsub("addon/kh2sora/lua/kh2sora/", "")
	seen[s], samples = (seen[s] or 0) + n, samples + n
end) end
local ms, sum = {}, 0
traces = 0
collectgarbage(); collectgarbage()
local clock = os.clock
do local ffi = require("ffi") -- (os.clock has steps of a ms here)
	pcall(ffi.cdef, "int QueryPerformanceCounter(int64_t *); int QueryPerformanceFrequency(int64_t *);")
	local c, f = ffi.new("int64_t[1]"), ffi.new("int64_t[1]")
	if pcall(function() ffi.C.QueryPerformanceFrequency(f) end) then
		local per = tonumber(f[0])
		clock = function() ffi.C.QueryPerformanceCounter(c); return tonumber(c[0]) / per end
	end
end
local kb, kbn = 0, 0
for i = 1, TICKS do
	world()
	local g, a = collectgarbage("count"), clock()
	tick()
	local d, up = (clock() - a) * 1000, collectgarbage("count") - g
	ms[i], sum = d, sum + d
	if up >= 0 then kb, kbn = kb + up, kbn + 1 end
end
if prof then
	prof.stop()
	local l = {}
	for k, n in pairs(seen) do l[#l + 1] = { k, n } end
	table.sort(l, function(a, b) return a[2] > b[2] end)
	for i = 1, math.min(60, #l) do print(("%5.1f %%  %s"):format(l[i][2] / samples * 100, l[i][1])) end
end
table.sort(ms)
print(("BENCH %s n=%d p=%d jit=%s ms=%.3f p50=%.3f p99=%.3f kb=%.1f traces=%.1f back=%d press=%d"):format(kinds, N, P, jit.status() and "on" or "off", sum / TICKS, ms[math.ceil(TICKS / 2)], ms[math.ceil(TICKS * 0.99)], kb / math.max(kbn, 1), traces / TICKS, back, pressed))
