-- Rising Sun whole, by KH2's own script on the real server files: 300, then 427 four times (swarm study 7.4; FOOTAGE 17). KH2SORA_MOB_GEN = a folder of the build's gen tables
-- (boss_knight.lua); without it nothing is played. Nothing of them is kept or printed here but counts. The hand-made one: tests/test_sv_mobsun.lua
local dir = os.getenv("KH2SORA_MOB_GEN")
setfenv(1, require("lib.svboss_stub"))
cv.kh2sora_feature_enemies, cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "1", "20", "500", "-1", "1"
local World = require("lib.flyworld")
World.install(Vector)
_G.hook.Run = function(ev) if ev == "PlayerShouldTakeDamage" then return true end end
for i = 3, 8 do mkply(i, 0, 0) end
local all = {}
for i, p in ipairs(players) do all[i] = World.human(p); p.TakeDamageInfo = function() end end
KH2Sora.InAir = function(p) return p.pos.z > 1 end
World.ents()
include("kh2sora/sv_ring.lua")
for _, f in ipairs({ "sv_mob", "sv_mobhit", "sv_mobrc" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
local MobGen = require("kh2sora.core.mobgen")
local file = dir and loadfile(dir .. "/boss_knight.lua")
if not file then
	check.run("no build here: not played", function() check.eq(true, true) end)
	return
end
KH2Sora.MobRegister("knight", assert(MobGen.def("knight", setfenv(file, {})())))

local function cap(p) return p.nw2.kh2sora_cap or 0 end
local offer, fx = {}, 0
local holdFrame = KH2Sora.MobHoldFrame
function KH2Sora.MobHoldFrame(f, evs, ft)
	for _, e in ipairs(evs) do if e[1] == "fx_bind_other" and e[2] == 17 then fx = fx + 1 end end
	return holdFrame(f, evs, ft)
end
local function step()
	now = now + 1 / 60
	hooks["Tick/kh2sora_mobhit"](); hooks["Tick/kh2sora_mobattack"]()
	hooks["Think/kh2sora_mob"](); hooks["Think/kh2sora_mobrc"]()
	for _, m in ipairs(sent) do if m.name == "kh2sora_boss_offer" and m.to then offer[m.to] = m.u[1] end end
	sent = {}
end
local function press(p, cmd) inmsg = { cmd, 0 }; recv.kh2sora_boss_cmd(nil, p) end
local HURT = 140 -- DATA M_EX760.mset: a hurt motion in which its group 4 offers 300
-- n players, each beside a knight of his own that offers it, more knights further on -> what each of them did
local function play(n, more, solids, each)
	cbs.kh2sora_feature_enemies(nil, nil, "0"); now = now + 1
	World.solids = solids or {}
	while players[1] do table.remove(players) end
	sent, logs, offer, fx = {}, {}, {}, 0
	local own, out = {}, {}
	for i = 1, n do
		local p = all[i]
		p.nw2, p.alive, p.sora, p.pos, p.yaw, p.lock = {}, true, true, Vector(60, 400 * (i - 1), 0), 180, nil
		players[i] = p
		own[i] = assert(KH2Sora.MobSpawn("knight", Vector(0, 400 * (i - 1), 0), 0, p1))
		out[i] = { dives = {}, presses = 0, high = 0, far = 0, ends = nil }
	end
	local others = {}
	for j = 1, more do others[j] = assert(KH2Sora.MobSpawn("knight", Vector(420 + 60 * (j % 3), 130 * (j - 1), 0), 180, p1)) end
	local M = KH2Sora.BossShare.load()
	for t = 1, 700 do
		if t == 100 then
			for i, e in ipairs(own) do
				local b = KH2Sora.MobOf(e).run.boss
				all[i].pos = e:GetPos() + Vector(60, 0, 0) -- (it has walked since)
				M.BossObj.act_clear(b); M.BossObj.motion_start(b, HURT, 0, 0)
			end
		end
		step()
		for i = 1, n do
			local p, o = all[i], out[i]
			check.eq(World.inside(p), nil, "never in something solid")
			if t > 100 and (offer[p] or 0) > 0 and not o.ends then
				if offer[p] == 427 then o.presses = o.presses + 1 end
				if not o.began then o.began = t end
				press(p, offer[p])
				offer[p] = 0
			end
			if cap(p) == 253 and o.last ~= 253 then o.dives[#o.dives + 1] = t end
			if o.last and o.last ~= 0 and cap(p) == 0 and not o.ends then o.ends, o.z = t, p.pos.z end
			o.last = cap(p)
			o.high = math.max(o.high, p.pos.z)
		end
		if each then each(t, out, own, others, M) end
	end
	for _, l in ipairs(logs) do if l:find("ERROR") or l:find("UNKNOWN") then check.eq(l, nil) end end
	return out, own, others, M
end
local function whole(o, what)
	check.eq(o.presses, 4, what .. ": 427 four times"); check.eq(#o.dives, 5, what .. ": five dives")
	check.near(o.dives[1] - o.began, 38, 8, what .. ": about 0.6 s to the first (FOOTAGE)")
	-- (a dive is 18 frames, or a few with nobody ahead, and the next is offered from 30 on: DATA. FOOTAGE: 0.8 to 0.95 s, with a hand that needs its time)
	for k = 2, 5 do local d = o.dives[k] - o.dives[k - 1]; check.eq(d >= 33 and d <= 56, true, what .. ": from one to the next " .. d) end
	check.eq(o.ends ~= nil, true, what .. ": over"); check.eq(o.z > 20, true, what .. ": in the air")
end

for _, n in ipairs({ 1, 4, 8 }) do
	check.run(n .. " players at once, others there: 300, then 427 four times in one hold, the first ones dying on the way", function()
		local out, own = play(n, 6)
		for i = 1, n do whole(out[i], "player " .. i) end
		check.eq(fx, 5 * n, "KH2's effect on him in each dive")
		check.eq(next(KH2Sora.MobShare.mobs) == nil or KH2Sora.MobHolding(all[1]) == nil, true)
	end)
end
check.run("nobody left after the first dive: it goes on all the same, and nothing of the knight stays", function()
	local out, own = play(1, 0, nil, function(t, o, own)
		if o[1].dives[1] == t then KH2Sora.BossTakeHit(own[1], p1, { power = 1e6, react = 3, ks1 = 100, ks2 = 0, type = 0, refself = 1 }, nil, nil, nil, 1, 1) end
	end)
	whole(out[1], "alone"); check.eq(next(KH2Sora.MobShare.mobs), nil); check.eq(IsValid(own[1]), false)
end)
check.run("the one he is locked on to first, wherever it stands", function()
	for _, y in ipairs({ -600, 600 }) do
		local target, yaw
		play(1, 0, nil, function(t, o, own)
			if t == 101 then target = assert(KH2Sora.MobSpawn("knight", Vector(200, y, 0), 0, p1)); assert(KH2Sora.MobSpawn("knight", Vector(500, -y / 3, 0), 0, p1)); p1.lock = target end
			if o[1].dives[1] == t - 1 then local d = target:GetPos() - p1.pos; yaw = (math.deg(math.atan2(d.y, d.x)) - p1.yaw + 180) % 360 - 180 end
		end)
		check.near(yaw, 0, 12)
	end
end)
check.run("walls and a roof round him: all five, never through", function()
	local out = play(1, 2, { { 700, -900, 0, 710, 900, 400 }, { -400, -900, 0, -390, 900, 400 }, { -400, -910, 0, 710, -900, 400 }, { -400, 900, 0, 710, 910, 400 }, { -400, -910, 130, 710, 910, 140 } })
	check.eq(out[1].presses, 4); check.eq(#out[1].dives, 5); check.eq(out[1].high <= 130 - 72 + 0.1, true)
	check.eq(p1.pos.x > -400 and p1.pos.x < 700 and math.abs(p1.pos.y) < 900, true)
end)
