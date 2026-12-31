-- Data Larxene through sv_boss.lua under the stubs of tests/lib/svboss_stub.lua: her switch and button, a fight on a map without her room, and her own whole script to the end scene.
-- Without KH2SORA_LARXENE_GEN (= a build's gen/boss_larxene.lua, PC or PS2, never in git) only the first part runs.
setfenv(1, require("lib.svboss_stub"))
local BossGen, BossKin, BossCmd = require("kh2sora.core.bossgen"), require("kh2sora.core.bosskin"), require("kh2sora.core.bosscmd")
cv.kh2sora_feature_bosses, cv.kh2sora_debug_boss, cv.kh2sora_boss_visit = "1", "1", "0"
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()

local function live() local l = {}; for _, e in ipairs(made) do if not e.removed then l[#l + 1] = e end end return l end
local function circle(n)
	players = {}
	for i = 1, n do
		local p = i == 1 and p1 or i == 2 and p2 or mkply(60 + i, 0, 0)
		players[i] = p
		local a = 2 * math.pi * i / n
		p.pos, p.alive, p.hp, p.nw2 = Vector(150 * math.cos(a), 150 * math.sin(a), 0), true, 100, {}
	end
	logs, sent, made = {}, {}, {}
	now = now + 5
end
local function no_error() check.eq(count("ERROR"), 0, has("ERROR")) end

check.run("her switch: off (the default) nobody can call her, on she stands in the list, off in a fight: gone", function()
	local K = require("lib.bosskin_fix")
	local def = K.def({}); def.name, def.label, def.model = "larxene", "Larxene", "models/kin.mdl"
	KH2Sora.BossRegister("larxene", def)
	circle(4)
	cmds.kh2sora_boss_spawn(p1, nil, { "larxene", "data" }); check.eq(#made, 0, "off")
	cv.kh2sora_feature_larxene = "1"; cbs.kh2sora_feature_larxene(nil, nil, "1")
	KH2Sora.BossRegister("larxene", def)
	now = now + 5; cmds.kh2sora_boss_spawn(p1, nil, { "larxene", "data" }); check.eq(#live(), 1, table.concat(logs, " | "))
	run(made[1], 5); no_error()
	cbs.kh2sora_feature_larxene(nil, nil, "0"); check.eq(#live(), 0); no_error()
end)

check.run("no room for her whole ring: the host's smaller one (1, 4, 8 fighters); the host's is no smaller: asked once, and the refusal may name one that fits", function()
	local K, Units = require("lib.bosskin_fix"), require("kh2sora.core.units")
	local find, radius, asked, room, host = KH2Sora.RingFind, KH2Sora.RingRadius, {}, 300, 250
	KH2Sora.RingRadius = function() return host end
	KH2Sora.RingFind = function(at, _, r, quiet, hosts)
		asked[#asked + 1] = { r, quiet and true or false, hosts and true or false }
		if r > room then return nil, "uneven" end
		return { x = at.x, y = at.y, z = at.z, r = r }
	end
	cv.kh2sora_feature_larxene = "1"; cbs.kh2sora_feature_larxene(nil, nil, "1")
	local whole = Units.khcm_to_u(850)
	local function call(n)
		local def = K.def({}); def.name, def.label, def.model = "larxene", "Larxene", "models/kin.mdl"
		def.ring, def.ring_less = 850, BossGen.def("larxene", { v = 1, ai = "x", motions = { [0] = { len = 10, loop_top = 0 } }, fx = { el = {} }, sheets = {} }).ring_less
		KH2Sora.BossRegister("larxene", def)
		circle(n); asked = {}
		cmds.kh2sora_boss_spawn(p1, nil, { "larxene", "data" })
		return live()[1]
	end
	for _, n in ipairs({ 1, 4, 8 }) do
		local b = call(n); check.eq(b ~= nil, true, n .. ": refused"); check.eq(#asked, 2)
		check.near(asked[1][1], whole, 1e-6); check.eq(asked[1][2], true, "no line for the first"); check.near(asked[2][1], 250, 1e-6); check.eq(asked[2][2], false)
		if b then check.near(b.nw.RingR, 250, 1e-3); run(b, 5); no_error() end
		cbs.kh2sora_feature_larxene(nil, nil, "0"); cbs.kh2sora_feature_larxene(nil, nil, "1")
	end
	host = 500
	check.eq(call(1), nil); check.eq(#asked, 1, "the same size is not looked for twice"); check.near(asked[1][1], whole, 1e-6)
	check.eq(asked[1][2], false, "he is told"); check.eq(asked[1][3], true, "the setting would help")
	room = 1e9; check.eq(call(1) ~= nil, true); check.eq(#asked, 1)
	cbs.kh2sora_feature_larxene(nil, nil, "0"); no_error()
	KH2Sora.RingFind, KH2Sora.RingRadius = find, radius
end)

local path = os.getenv("KH2SORA_LARXENE_GEN")
if not path or path == "" then print("SKIP her own script on the server: KH2SORA_LARXENE_GEN is not set") return end

-- they stand beside one of her bodies each and swing at it; the fifth swing is a finisher; half of the Merges are pressed. -> what was seen
local function fight(n, ends)
	circle(n)
	local seen, swing, F = { most = 0, merge = 0, cam = 0, held = 0 }, {}, nil
	local def = BossGen.def("larxene", assert(loadfile(path))())
	def.model = "models/kin.mdl"
	def.glue = function() return { start = function(f) F = f end } end
	cv.kh2sora_feature_larxene = "1"; cbs.kh2sora_feature_larxene(nil, nil, "1")
	KH2Sora.BossRegister("larxene", def)
	cmds.kh2sora_boss_spawn(p1, nil, { "larxene", "data" })
	check.eq(#live(), 1, table.concat(logs, " | "))
	for f = 1, 60 * 420 do
		if F.run.dead then break end
		local l = {}
		for _, e in ipairs(live()) do if e.nw.Fade and e.nw.Fade % 2 == 0 and not e.notsolid then l[#l + 1] = e end end
		seen.most = math.max(seen.most, #l)
		for i, p in ipairs(players) do
			p.hp = 100
			local e = l[(i + math.floor(f / 500)) % math.max(1, #l) + 1]
			if e and p.alive and next(F.hold or {}) == nil then
				local x, y = e.pos.x + 40 * math.cos(i) - e.nw.RingX, e.pos.y + 40 * math.sin(i) - e.nw.RingY
				local d = math.sqrt(x * x + y * y)
				if d > 260 then x, y = x / d * 260, y / d * 260 end -- (nobody leaves the ring here)
				p.pos = Vector(e.nw.RingX + x, e.nw.RingY + y, e.nw.RingZ)
				if f > 300 and (f + i * 9) % 40 == 0 then
					swing[i] = (swing[i] or 0) + 1
					local last = swing[i] % 5 == 0
					KH2Sora.BossTakeHit(e, p, { power = (last and 150 or 90) * math.max(1, n / 2), react = last and 7 or 3, revenge = 10, reaction = last and 7 or 3 }, nil, 0)
				end
			end
			if not F.run.dead and BossCmd.view(F.run.fight, p.id) == 682 and f % 10 == 0 then
				if require("kh2sora.core.bossrun").press(F.run, p.id, 682, 0) then seen.merge = seen.merge + 1 end
			end
			if (p.nw2.kh2sora_cam or ""):find("00") then seen.cam = seen.cam + 1 end
		end
		if ends and next(F.hold or {}) and not seen.gone then
			seen.held = seen.held + 1
			if seen.held == 60 then for i, p in ipairs(players) do if F.hold[p.id] then seen.gone = i; falls(p) end end end
		end
		now = now + 1 / 60
		for _, e in ipairs(live()) do e:Think() end
		if count("ERROR") > 0 then break end
	end
	no_error()
	seen.dead = F.run.dead; seen.F = F
	return seen
end
check.run("REAL a whole fight on a map without her room: her bodies are entities, one bar, one end scene, nothing stays (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local s = fight(n)
		check.eq(s.dead, true, "beaten " .. n); check.eq(s.most >= 2 and s.most <= 5, true, "bodies " .. s.most)
		if s.merge > 0 then check.eq(s.cam > 0, true, "Merge's camera") end
		run(s.F.ent, 1); check.eq(count("^BOSS won by=") , 1)
		for _ = 1, 60 * 20 do now = now + 1 / 60; for _, e in ipairs(live()) do e:Think() end end
		check.eq(#live(), 0, "all gone"); no_error()
		print(("REAL %d fighters: bodies %d, Merge %d"):format(n, s.most, s.merge))
	end
end)
check.run("REAL who is held in Merge goes down: he is free, the others win (4 fighters)", function()
	for _ = 1, 4 do
		local s = fight(4, true)
		check.eq(s.dead, true)
		if s.gone then check.eq((s.F.hold or {})[players[s.gone].id], nil); print("REAL held one down: yes"); return end
		run(s.F.ent, 60 * 15)
	end
	print("REAL held one down: no Merge came")
end)
