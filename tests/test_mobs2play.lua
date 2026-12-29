-- The eight later Heartless and Nobodies, whole fights with KH2's own scripts on the real server files (sv_mob.lua, sv_mobhit.lua, sv_mobrc.lua, sv_boss.lua): only GMod is a stub
-- (tests/lib/svboss_stub.lua: a flat floor, no walls). KH2SORA_MOB_GEN = a folder of the build's gen tables (boss_largebody.lua ...); without it only the
-- hand-made enemy plays. Nothing of them is
-- kept or printed here but counts. KH2SORA_MOB_SEEDS = fights of each sort (3).
local dir = os.getenv("KH2SORA_MOB_GEN")
setfenv(1, require("lib.svboss_stub"))
cv.kh2sora_feature_enemies, cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "1", "20", "500", "-1", "1"
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.bit = require("bit")
_G.engine = { TickInterval = function() return 1 / 60 end, TickCount = function() return math.floor(now * 60 + 0.5) end }
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
_G.hook.Run = function(ev) if ev == "PlayerShouldTakeDamage" then return true end end
mkply(3, 0, 0); mkply(4, 0, 0)
local all = {}
for i, p in ipairs(players) do
	all[i] = p
	p.IsFlagSet, p.GetObserverMode, p.InVehicle = function() return false end, function() return 0 end, function() return false end
	p.Health, p.Armor = function() return 100 end, function() return 0 end
	p.TakeDamageInfo = function(s)
		local a = KH2Sora.BossAtk
		if a and s.guards then a.blocked = "window"; s.blocks = s.blocks + 1 else s.got = s.got + 1 end
	end
end
KH2Sora.InAir = function() return false end
local create = _G.ents.Create
_G.ents.Create = function(c)
	local e = create(c)
	for _, n in ipairs({ "SetHealth", "SetMaxHealth", "SetNoDraw" }) do e[n] = function() end end
	e.SetNW2Bool = function(s, k, v) s[k] = v end
	return e
end
include("kh2sora/sv_ring.lua")
for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobrc" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
local MobGen = require("kh2sora.core.mobgen")
local SLASH = { power = 1, react = 3, ks1 = 100, ks2 = 0, type = 0, refself = 1 }
local BLOW = { power = 1, react = 4, ks1 = 150, ks2 = 60, type = 0, refself = 1 }
local SEEDS = tonumber(os.getenv("KH2SORA_MOB_SEEDS") or 3)
local FIGHT, PEACE, END = 5400, 900, 3000 -- KH2 frames: the fight, its first part in which nobody strikes, the longest way out

local function cap(p) return p.nw2.kh2sora_cap or 0 end
local function step()
	now = now + 1 / 60
	hooks["Tick/kh2sora_mobhit"](); hooks["Tick/kh2sora_mobattack"]()
	hooks["Think/kh2sora_mob"](); hooks["Think/kh2sora_mobrc"]()
end
-- how = { players, enemies, guard, press, late = the Samurai's duel is lost }; -> what happened
local function fight(name, seed, how)
	cbs.kh2sora_feature_enemies(nil, nil, "0"); now = now + 1
	while players[1] do table.remove(players) end
	for i, p in ipairs(all) do
		p.nw2, p.got, p.blocks, p.guards, p.alive, p.sora, p.pos = {}, 0, 0, false, true, true, Vector(150 * math.cos(i * 2), 150 * math.sin(i * 2), 0)
		if i <= how.players then players[i] = p end
	end
	sent, logs = {}, {}
	math.randomseed(seed)
	local out = { got = 0, blocks = 0, hurt = 0, presses = {}, holds = 0, errors = {}, stuck = 0, still = 0, dull = 0 }
	local es, hp = {}, {}
	for j = 1, how.enemies do
		local e, why = KH2Sora.MobSpawn(name, Vector(120 * (j - 1), 0, 0), 90 * j, p1); assert(e, why)
		es[j] = e; hp[j] = KH2Sora.BossShare.load().MobRun.hp(KH2Sora.MobOf(e))
	end
	local M = KH2Sora.BossShare.load()
	local last, since, offer = {}, {}, {}
	local first = seed % 2 == 1 and PEACE + 300 or 0 -- (every other fight the first blows land before anybody presses: one Rising Sun kills the Knight long before them)
	local function frame(n)
		for i, p in ipairs(players) do
			local e = es[(i - 1) % #es + 1]
			if IsValid(e) and cap(p) == 0 and n % 700 < 400 then -- (then he stands a while)
				local r, w = 90 + 80 * math.sin(n / 170 + i), n / 260 + i * 1.6 -- u: round it, now near, now farther
				if name == "largebody" and n % 2400 > 1500 then r = r + 250 end -- (it slides at who is far)
				local to = e:GetPos() + Vector(r * math.cos(w), r * math.sin(w), 0)
				local d = to - p.pos; d.z = 0
				local l = math.sqrt(d.x * d.x + d.y * d.y)
				if l > 5 then d = d * (5 / l) end -- (5 u a frame: he runs)
				p.pos = Vector(p.pos.x + d.x, p.pos.y + d.y, 0)
				p.yaw = math.deg(math.atan2(e:GetPos().y - p.pos.y, e:GetPos().x - p.pos.x))
			end
			p.guards = how.guard and n % 240 < 160
			if cap(p) ~= 0 and (last[i] or 0) == 0 then out.holds = out.holds + 1 end
			if cap(p) ~= (last[i] or 0) then last[i], since[i] = cap(p), n end
			if cap(p) ~= 0 and n - since[i] > 900 then out.stuck = out.stuck + 1 end
		end
		step()
		for i = #sent, 1, -1 do local m = sent[i]; if m.name == "kh2sora_boss_offer" and m.to then offer[m.to] = m.u end sent[i] = nil end
		if how.press and n > first and n % 5 == 0 then
			for _, p in ipairs(players) do
				for slot = 0, 4 do
					local c = offer[p] and offer[p][slot + 1] or 0
					if type(c) == "number" and c > 0 and c ~= 104 and not (how.late and c == 302) and require("kh2sora.core.bosscmd").NAME[c] then
						inmsg = { c, slot }; recv.kh2sora_boss_cmd(nil, p); out.presses[c] = (out.presses[c] or 0) + 1
						break
					end
				end
			end
		end
	end
	local seen, weak, same, from = {}, {}, {}, {}
	for n = 1, FIGHT do
		frame(n)
		for j, e in ipairs(es) do
			local mob = KH2Sora.MobOf(e)
			if mob then
				seen[j] = seen[j] or M.MobRun.state(mob) == "on"
				if n > PEACE and n % 60 == 0 and n % 900 < 300 then
					local p = players[(j - 1) % #players + 1]
					if n > FIGHT * 0.6 and not weak[j] then weak[j] = true; M.BdxVM.poke(mob.run.vm, mob.run.fight.sheet_addr, math.floor(hp[j] * 0.3)) end -- (the Large Body is angry under 40 %)
					local was = M.MobRun.hp(mob); KH2Sora.BossTakeHit(e, p, n % 900 == 240 and BLOW or SLASH, nil, nil, nil, 1, 1)
					if KH2Sora.MobOf(e) and M.MobRun.hp(mob) < was then out.hurt = out.hurt + 1 end
				end
				if n == PEACE then out.unhurt = (out.unhurt or 0) + (M.MobRun.hp(mob) == hp[j] and 1 or 0) end
				if mob.frozen then out.still = out.still + 1 end
				local o = mob.run.boss -- (one that hangs in one motion and at one place for good: the Hook Bat after its Bat Cry did)
				local now1 = ("%s %.0f %.0f %.0f"):format(tostring(o.motion.slot), o.pos.x, o.pos.y, o.pos.z)
				if now1 ~= same[j] then same[j], from[j] = now1, n end
				out.dull = math.max(out.dull, n - from[j])
			end
		end
	end
	out.appeared = #seen == #es
	for i, p in ipairs(players) do out.got, out.blocks = out.got + p.got, out.blocks + p.blocks end
	-- now it is beaten: blows until one that kills lands
	local left = {}
	for n = 1, END do
		frame(FIGHT + n)
		local some = false
		for j, e in ipairs(es) do
			local mob = KH2Sora.MobOf(e)
			if mob then
				some = true
				if n % 10 == 0 and M.MobRun.state(mob) == "on" then KH2Sora.BossTakeHit(e, players[1], { power = 1e6, react = 3, ks1 = 100, ks2 = 0, type = 0, refself = 1 }, nil, nil, nil, 1, 1) end
			elseif not left[j] then left[j] = n end
		end
		if not some then break end
	end
	out.gone = 0
	for _, e in ipairs(es) do if not IsValid(e) and KH2Sora.MobOf(e) == nil then out.gone = out.gone + 1 end end
	for _ = 1, 5 do step() end
	for _, p in ipairs(players) do if cap(p) ~= 0 then out.stuck = out.stuck + 1 end end
	for _, l in ipairs(logs) do if l:find("ERROR") or l:find("CALL") or l:find("STEP") or l:find("UNKNOWN") then out.errors[#out.errors + 1] = l end end
	return out
end

check.run("the play itself, with the hand-made enemy: it appears, is hit, dies and is gone", function()
	local def, row = require("kh2sora.core.bosstest").mob()
	def.motions, def.motions_exact, def.btl_bits = {}, true, 2
	for _, s in ipairs({ 0, 1, 4, 5, 10, 12, 14, 15, 16, 18, 20, 21 }) do def.motions[s] = { len = 40, loop_top = s == 0 and 0 or 40 } end
	def.patn, def.patn_order = { [5] = { [4] = 0 } }, { 5 }
	def.tables.atkp = { [1] = { power = 10, react = 3, ks1 = 100, ks2 = 0 } }
	KH2Sora.MobRegister("test", def, row)
	local r = fight("test", 1, { players = 2, enemies = 2, press = true })
	check.eq(r.appeared, true); check.eq(r.gone, 2); check.eq(r.hurt > 0, true); check.eq(#r.errors, 0, r.errors[1]); check.eq(r.stuck, 0)
end)
if not dir then print("SKIP the real scripts (KH2SORA_MOB_GEN is not set)"); return end

local WAYS = { { "1 player", { players = 1, enemies = 1 } }, { "1 player who guards and presses", { players = 1, enemies = 1, guard = true, press = true } },
	{ "4 players who are late for The End, 3 enemies", { players = 4, enemies = 3, press = true, late = true } }, { "4 players who guard, 3 enemies", { players = 4, enemies = 3, guard = true, press = true } } }
for _, name in ipairs({ "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer" }) do
	local file = loadfile(dir .. "/boss_" .. name .. ".lua")
	if not file then print("SKIP " .. name .. " (no table)") else
		local def, why = MobGen.def(name, setfenv(file, {})())
		assert(def, why)
		KH2Sora.MobRegister(name, def)
		for _, w in ipairs(WAYS) do
			check.run("real " .. name .. ", " .. w[1] .. ": it appears, strikes, is hit, dies and is gone; nobody stays held", function()
				local got, blocks, hurt, holds, presses, still, dull = 0, 0, 0, 0, {}, 0, 0
				for seed = 1, SEEDS do
					local r = fight(name, seed, w[2])
					check.eq(r.appeared, true, "appears"); check.eq(r.gone, w[2].enemies, "gone"); check.eq(r.stuck, 0, "held too long")
					check.eq(#r.errors, 0, r.errors[1])
					got, blocks, hurt, holds, still = got + r.got, blocks + r.blocks, hurt + r.hurt, holds + r.holds, still + r.still
					dull = math.max(dull, r.dull); check.eq(r.dull < 900, true, "it goes on: " .. r.dull .. " frames in one motion at one place")
					for c, n in pairs(r.presses) do presses[c] = (presses[c] or 0) + n end
				end
				local s = {}
				for c, n in pairs(presses) do s[#s + 1] = ("%s x%d"):format(require("kh2sora.core.bosscmd").NAME[c], n) end
				table.sort(s)
				print(("  %s, %s: struck %d, blocked %d, was hurt %d, held %d, frames another stood still %d, longest at one place in one motion %d; pressed: %s"):format(name, w[1], got, blocks, hurt, holds, still, dull, table.concat(s, ", ")))
				check.eq(got + blocks + holds > 0, true, "strikes somebody"); check.eq(hurt > 0, true, "is hit")
			end)
		end
	end
end
