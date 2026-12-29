-- Many players against all the later enemies at once, with KH2's own scripts on the server's real files (as tests/test_mobs2play.lua: only GMod is a stub, no walls): they press
-- whatever they are offered, die, come back, leave the server and join in the middle of holds, and enemies are taken away while they hold somebody. After every tick: nobody is held by two,
-- no enemy holds two, what a player is told is what the server knows, nobody stays held or still for good, no error.
-- KH2SORA_MOB_GEN = a folder of the build's gen tables; without it nothing is tested. KH2SORA_MOB_SEEDS = how many fights (1; about a minute). Counts alone are printed.
-- Fight number k has its own dice, its own order of all tables (tests/lib/fixed_order.lua), its own ids and clock, so it goes the same way each time and by itself:
-- KH2SORA_MOB_FROM = the first k (1), KH2SORA_MOB_ONLY = a part of a fight's name. A failure says how to have it again; "way" = a sum over every message sent.
local dir = os.getenv("KH2SORA_MOB_GEN")
local Order = require("lib.fixed_order")
setfenv(1, require("lib.svboss_stub"))
cv.kh2sora_feature_enemies, cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "1", "20", "500", "-1", "1"
cv.kh2sora_debug_boss = "0" -- (with it every event goes out as text too)
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.bit = require("bit")
_G.engine = { TickInterval = function() return 1 / 60 end, TickCount = function() return math.floor(now * 60 + 0.5) end }
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
_G.hook.Run = function(ev) if ev == "PlayerShouldTakeDamage" then return true end end
local function real(p)
	p.IsFlagSet, p.GetObserverMode, p.InVehicle = function() return false end, function() return 0 end, function() return false end
	p.Health, p.Armor = function() return 100 end, function() return 0 end
	p.TakeDamageInfo = function(s)
		local a = KH2Sora.BossAtk
		if a and s.guards then a.blocked = "window"; s.blocks = s.blocks + 1 else s.got = s.got + 1 end
	end
	p.got, p.blocks = 0, 0
	return p
end
KH2Sora.InAir = function() return false end
local create = _G.ents.Create
_G.ents.Create = function(c)
	local e = Order.made(create(c))
	for _, n in ipairs({ "SetHealth", "SetMaxHealth", "SetNoDraw" }) do e[n] = function() end end
	e.SetNW2Bool = function(s, k, v) s[k] = v end
	return e
end
include("kh2sora/sv_ring.lua")
for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobrc" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
local MobGen = require("kh2sora.core.mobgen")
local SLASH = { power = 1, react = 3, ks1 = 100, ks2 = 0, type = 0, refself = 1 }
local BLOW = { power = 1, react = 4, ks1 = 150, ks2 = 60, type = 0, refself = 1 }
local FROM, ONLY = tonumber(os.getenv("KH2SORA_MOB_FROM") or 1), os.getenv("KH2SORA_MOB_ONLY")
local SEEDS, LONG = tonumber(os.getenv("KH2SORA_MOB_SEEDS") or 1), 7200 -- fights; KH2 frames of each
local KINDS = { "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer" }
check.run("a client is told of an enemy before the farthest command reaches him (Large Body's Guard, 1736 cm); also without the build's tables", function() check.eq(require("kh2sora.core.mobrc").NEAR > 1736, true) end)
if not dir then print("SKIP the real scripts (KH2SORA_MOB_GEN is not set)"); return end
local there = {}
for _, name in ipairs(KINDS) do
	local file = loadfile(dir .. "/boss_" .. name .. ".lua")
	if file then
		KH2Sora.MobRegister(name, assert(MobGen.def(name, setfenv(file, {})())))
		there[#there + 1] = name
	else print("SKIP " .. name .. ": not in this build") end
end

local nextId = 10
local function cap(p) return p.nw2.kh2sora_cap or 0 end
local function hook_all(ev, p) for k, f in pairs(hooks) do if k:find("^" .. ev .. "/") then f(p) end end end
local function joins()
	nextId = nextId + 1
	local p = Order.made(real(mkply(nextId, math.random(-300, 300), math.random(-300, 300))))
	hook_all("PlayerSpawn", p)
	return p
end
local function step()
	now = now + 1 / 60
	hooks["Tick/kh2sora_mobhit"](); hooks["Tick/kh2sora_mobattack"]()
	hooks["Think/kh2sora_mob"](); hooks["Think/kh2sora_mobrc"]()
end
local function fight(k, kinds, n, nth)
	cbs.kh2sora_feature_enemies(nil, nil, "0"); now = now + 1; hooks["Think/kh2sora_mob"](); hooks["Think/kh2sora_mobrc"]()
	while players[1] do table.remove(players).removed = true end
	hooks["Think/kh2sora_mobrc"]() -- (the last fight's players are forgotten)
	Order.use(k); math.randomseed(100 * k + n)
	now, nextId = (nth * 1000 + k) * 1000, (nth * 100 + k) * 100
	sent, logs = {}, {}
	for _ = 1, n do joins() end
	local M = KH2Sora.BossShare.load()
	local out = { holds = 0, died = 0, left = 0, taken = 0, moved = 0, way = 0, msgs = 0, fx = 0, offers = 0, bad = {} }
	local function bad(fmt, ...) if #out.bad < 5 then out.bad[#out.bad + 1] = fmt:format(...) end end
	local es, offer, since, last, still, wrong = {}, {}, {}, {}, {}, {}
	for t = 1, LONG do
		-- the enemies: always as many
		for j = 1, #kinds do
			if not IsValid(es[j]) then
				local e = KH2Sora.MobSpawn(kinds[j], Vector(math.random(-400, 400), math.random(-400, 400), 0), math.random(0, 359))
				es[j] = e
			end
		end
		for i = #players, 1, -1 do
			local p = players[i]
			if cap(p) == 0 and p.alive then
				local e = es[(p.id + math.floor(t / 400)) % #es + 1]
				if IsValid(e) and t % 500 < 380 then
					local d = e:GetPos() - p.pos; d.z = 0
					local l = math.sqrt(d.x * d.x + d.y * d.y)
					local keep = 60 + 60 * math.sin(t / 90 + p.id)
					if math.abs(l - keep) > 6 then d = d * ((l > keep and 5 or -5) / math.max(l, 1)); p.pos = Vector(p.pos.x + d.x, p.pos.y + d.y, 0) end
					p.yaw = math.deg(math.atan2(e:GetPos().y - p.pos.y, e:GetPos().x - p.pos.x))
				end
				p.guards = (t + p.id * 50) % 240 < 120
			end
			local r = math.random()
			local often = cap(p) ~= 0 and 0.004 or 0.0002 -- (mostly in a hold)
			if r < often then
				out.died = out.died + 1; p.alive = false; hook_all("PlayerDeath", p); p.up = t + 90
				if cap(p) ~= 0 then bad("%d dead and held (%d)", p.id, t) end
			elseif r < often * 1.5 then
				out.left = out.left + 1; hook_all("PlayerDisconnected", p); p.removed = true; table.remove(players, i); joins()
			elseif r < often * 2 then
				local f = KH2Sora.MobHolding(p)
				if f then
					out.taken = out.taken + 1
					if r < often * 1.75 then f.ent:Remove() else KH2Sora.MobRemove(f.ent, "leave") end
				end
			elseif r < often * 2.2 then out.moved = out.moved + 1; p.pos = Vector(2500, 2500, 0); if cap(p) == 0 then p.pos = Vector(p.pos.x, p.pos.y, 0) end end
			if not p.alive and p.up and t >= p.up then p.up = nil; p.alive = true; p.pos = Vector(math.random(-300, 300), 300, 0); hook_all("PlayerSpawn", p) end
			-- two of three swing now and then
			if p.alive and cap(p) == 0 and p.id % 3 ~= 0 and t % 40 == p.id % 40 then
				for _, e in ipairs(es) do if IsValid(e) and (e:GetPos() - p.pos):LengthSqr() < 110 ^ 2 then KH2Sora.BossTakeHit(e, p, t % 200 < 40 and BLOW or SLASH, nil, nil, nil, 1, 1) break end end
			end
		end
		step()
		for i = #sent, 1, -1 do
			local m = sent[i]
			if m.name == "kh2sora_boss_offer" and m.to then offer[m.to] = m.u; out.offers = out.offers + 1 end
			if m.name == "kh2sora_boss_fx" then out.fx = out.fx + 1 end
			out.msgs = out.msgs + 1; sent[i] = nil
			local x = (m.to and type(m.to) == "table" and m.to.id or 0) + t
			for _, u in ipairs(m.u or {}) do x = (x * 31 + (tonumber(u) or 0)) % 1000003 end
			out.way = (out.way * 131 + x + #m.name) % 1000003
		end
		-- who holds whom
		local by = {}
		for ent in pairs(KH2Sora.Mobs(true)) do
			local f, k = KH2Sora.MobFight(ent), 0
			for id in pairs(M.BossRun.holds(f.run)) do
				k = k + 1
				if by[id] then bad("%d is held by two: %s, %s (%d)", id, by[id].name, f.name, t) end
				by[id] = f
			end
			if k > 1 then bad("%s holds %d (%d)", f.name, k, t) end
			local s = f.mob.frozen
			still[f] = s and (still[f] or 0) + 1 or nil
			if (still[f] or 0) > 1500 then bad("%s stands still for good (%d)", f.name, t); still[f] = 0 end
		end
		for _, p in ipairs(players) do
			local c, f = cap(p), by[p.id]
			if (c ~= 0) ~= (f ~= nil) then bad("%d is told %d, the server has %s (%d)", p.id, c, f and f.name or "nothing", t) end
			if c ~= 0 and KH2Sora.MobHolding(p) ~= f then bad("%d another enemy than told (%d)", p.id, t) end
			if c ~= (last[p] or 0) then if c ~= 0 and (last[p] or 0) == 0 then out.holds = out.holds + 1 end; last[p], since[p] = c, t end
			if c ~= 0 and t - since[p] > 900 then bad("%d is held for good (%d)", p.id, t); since[p] = t end
			local cmd, e = offer[p] and offer[p][1] or 0, p.nw2.kh2sora_mob
			if cmd ~= 0 and c == 0 then
				if not IsValid(e) then bad("%d has a command and no enemy (%d)", p.id, t)
				elseif KH2Sora.MobFight(e) then
					local d = math.sqrt((e:GetPos() - p.pos):LengthSqr())
					if d > 740 then bad("%d has command %d of a %s %d u away (%d)", p.id, cmd, KH2Sora.MobFight(e).name, d, t) end -- (1770 cm: the farthest a shape reaches, and what they go meanwhile)
				end
			end
			-- what stands on his screen is what his enemy offers him now, all five of it
			local g = IsValid(e) and KH2Sora.MobFight(e)
			local is = g and p.alive and M.BossCmd.key(g.run.fight, p.id) or "0,0,0,0,0"
			local seen = offer[p] and table.concat(offer[p], ",", 1, 5) or "0,0,0,0,0"
			if seen ~= "0,0,0,0,0" and seen ~= is then
				wrong[p] = (wrong[p] or 0) + 1
				if wrong[p] == 3 then bad("%d sees %s, there is %s (%d)", p.id, seen, is, t) end
			else wrong[p] = nil end
			if not p.alive and cmd ~= 0 and t % 10 == 0 then bad("%d is dead and has command %d (%d)", p.id, cmd, t) end
			for slot = 0, 4 do
				local o = offer[p] and offer[p][slot + 1] or 0
				if type(o) == "number" and o > 0 and o ~= 104 and (t + p.id) % 7 < 2 then inmsg = { o, slot }; recv.kh2sora_boss_cmd(nil, p) break end
			end
		end
	end
	for _, l in ipairs(logs) do if l:find("ERROR") or l:find("UNKNOWN") then bad("%s", l) end end
	return out
end

local nth = 0
local function run(what, kinds, n)
	nth = nth + 1
	local mine = nth
	if ONLY and not what:find(ONLY, 1, true) then return end
	check.run(what, function()
		for k = FROM, FROM + SEEDS - 1 do
			Order.loose = 0
			local o = fight(k, kinds, n, mine)
			print(("  %s, fight %d: %d holds, %d died, %d left, %d enemies taken away in a hold; messages a second %.0f (effects %.0f, commands %.1f); way %d"):format(what, k, o.holds, o.died,
				o.left, o.taken, o.msgs / LONG * 60, o.fx / LONG * 60, o.offers / LONG * 60, o.way))
			check.eq(#o.bad, 0, ('again: KH2SORA_MOB_FROM=%d KH2SORA_MOB_ONLY="%s": %s'):format(k, what, table.concat(o.bad, " | ")))
			check.eq(Order.loose, 0, "tables met in no fixed order")
		end
	end)
end
check.run("every command is known to his client before it can come: no shape reaches farther than MobRc.NEAR", function()
	local far = require("kh2sora.core.mobrc").NEAR
	for _, name in ipairs(there) do
		for _, r in ipairs(setfenv(loadfile(dir .. "/boss_" .. name .. ".lua"), {})().reactions or {}) do
			check.eq((r.r or 0) + 30 + math.sqrt((r.x or 0) ^ 2 + (r.z or 0) ^ 2) <= far, true, name .. " " .. tostring(r.cmd))
		end
	end
end)
if #there > 1 then run("one of each kind, four players", there, 4); run("two of each kind, eight players", (function() local l = {}; for i = 1, 2 * #there do l[i] = there[(i - 1) % #there + 1] end return l end)(), 8) end
for _, name in ipairs(there) do
	if name ~= "creeper" and name ~= "knocker" then run("three " .. name .. ", four players", { name, name, name }, 4) end -- (those two hold nobody)
end
