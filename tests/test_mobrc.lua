-- Who is offered which enemy's reaction command, and whose press counts (core/mobrc.lua). Hand-made script and numbers, no KH2 data; the last test reads the
-- player's own gen tables from the folder KH2SORA_MOB_GEN and says SKIP without it.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local MobTalk = require("kh2sora.core.mobtalk")
local BdxCall = require("kh2sora.core.bdxcall")
for _, g in ipairs({ "math", "obj", "battle", "world", "mob" }) do require("kh2sora.core.bdxcall." .. g).install(BdxCall) end
local MobRun, MobGen, MobWorld = require("kh2sora.core.mobrun"), require("kh2sora.core.mobgen"), require("kh2sora.core.mobworld")
local BossTest, BossRun, BossCmd, BossFight = require("kh2sora.core.bosstest"), require("kh2sora.core.bossrun"), require("kh2sora.core.bosscmd"), require("kh2sora.core.bossfight")
local MobRc, MobRows = require("kh2sora.core.mobrc"), require("kh2sora.core.mobrows")
local A = require("lib.bdxasm")

-- stands in motion 201, whose group 5 has a command round it (r 250); a press puts who pressed into motion 253 (o.slow: that many frames later)
local TURN, HOLD = 900, 30
local function kind(o)
	o = o or {}
	local def, row = BossTest.mob()
	local s = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 },
		{ "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"react", { "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 } }
	if not o.deaf then for _, v in ipairs({ { "push.wp", 0 }, { "push.d.sp", 8 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "drop" } }) do s[#s + 1] = v end end
	s[#s + 1] = { "ret" }
	def.bdx = A.asm(s, { triggers = { [0] = "init", [1] = "main", [11] = "react" }, work = 0x80 })
	def.motions = { [201] = { len = 3000, loop_top = 3000, rg = { { 4, o.from or 0, o.to or -1, { 5 } } } } }
	def.captures = { [253] = { len = HOLD, loop_top = HOLD } }
	def.reactions = { { bone = 16384, cmd = TURN, group = 5, shape = 0, r = 250, h = 100, ph = 0, x = 0, y = 0, z = 0 } }
	def.tables.cmd = { [TURN] = { flags = o.flags or 0 } }
	row.cmds = { [TURN] = "Turn" }
	return MobGen.adopt("turn", def, row)
end
local pos, air, frame, mobs
local function put(ids, x, z, def)
	local m = { x = x, z = z }
	m.mob = MobRun.new({ def = def or kind(), level = 1, ids = ids, rng = 7, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })),
		air = function(id) return air[id] == true end,
		pos = function(id) local p = pos[id]; if p then return p[1] - x, p[2], p[3] - z end end })
	m.run = m.mob.run
	mobs[#mobs + 1] = m
	return m
end
local function map() local t = {}; for i, m in ipairs(mobs) do t["e" .. i] = m end; return t end
local function step(n) for _ = 1, n or 1 do for _, m in ipairs(mobs) do MobRun.frame(m.mob); BossRun.end_frame(m.run) end; frame = frame + 1 end end
local function new() pos, air, frame, mobs = {}, {}, 0, {} end
local function held(m) local t = {}; for id in pairs(BossRun.holds(m.run)) do t[#t + 1] = id end; table.sort(t); return table.concat(t, ",") end
local function ids(n) local t = {}; for i = 1, n do t[i] = i end; return t end

for _, n in ipairs({ 1, 4, 8 }) do
	check.run(n .. " in reach: everybody is offered it, who is out of reach is not", function()
		new()
		for i = 1, n do pos[i] = { 200 * math.cos(i), 0, 200 * math.sin(i) } end
		pos[n + 1] = { 0, 0, 400 }
		put(ids(n + 1), 0, 0); step(2)
		local o = MobRc.offers(map(), ids(n + 1))
		for i = 1, n do check.eq(o[i] and o[i][1], "e1"); check.eq(o[i][2], TURN) end
		check.eq(o[n + 1], nil)
	end)
end

check.run("several near: the nearest one's, however far down the list", function()
	new()
	pos[1], pos[2] = { 0, 0, 0 }, { 400, 0, 0 }
	put({ 1, 2 }, 200, 0); put({ 1, 2 }, -90, 0); put({ 1, 2 }, 420, 0); step(2)
	local o = MobRc.offers(map(), { 1, 2 })
	check.eq(o[1][1], "e2"); check.eq(o[2][1], "e3")
end)

check.run("Review Focus 1: two press in the same tick: the first has it, the other's press does nothing", function()
	new()
	pos[1], pos[2] = { 100, 0, 0 }, { -100, 0, 0 }
	local m = put({ 1, 2 }, 0, 0); step(2)
	check.eq(MobRc.press(map(), 2, "e1", TURN), true)
	local ok, why = MobRc.press(map(), 1, "e1", TURN)
	check.eq(ok, false); check.eq(why, "taken"); check.eq(held(m), "2"); check.eq(m.run.rcn, 1, "the script heard one")
	step(1)
	local o = MobRc.offers(map(), { 1, 2 })
	check.eq(o[1], nil, "his no more"); check.eq(o[2][1], "e1"); check.eq(o[2].held, true); check.eq(held(m), "2")
	check.eq(select(2, MobRc.press(map(), 1, "e1", TURN)), "taken")
	step(HOLD + 5)
	check.eq(held(m), ""); check.eq(MobRc.owner(m), nil)
	check.eq(MobRc.offers(map(), { 1, 2 })[1][1], "e1", "over: for everybody again")
end)

check.run("one player, one enemy: held by one he gets no other's, and his press there is none", function()
	new()
	pos[1] = { 0, 0, 0 }
	put({ 1 }, 150, 0); put({ 1 }, -100, 0); step(2)
	check.eq(MobRc.press(map(), 1, "e1", TURN), true); step(1)
	local o = MobRc.offers(map(), { 1 })
	check.eq(o[1][1], "e1", "the holder, though the other is nearer"); check.eq(o[1][2], 0)
	check.eq(select(2, MobRc.press(map(), 1, "e2", TURN)), "none"); check.eq(held(mobs[2]), "")
end)

check.run("eight players, eight enemies: eight at once", function()
	new()
	for i = 1, 8 do pos[i] = { 300 * i, 0, 50 } end
	for i = 1, 8 do put(ids(8), 300 * i, 0) end
	step(2)
	local o = MobRc.offers(map(), ids(8))
	for i = 1, 8 do check.eq(o[i][1], "e" .. i); check.eq(MobRc.press(map(), i, o[i][1], TURN), true) end
	step(1)
	for i = 1, 8 do check.eq(held(mobs[i]), tostring(i)) end
	step(HOLD + 5)
	for i = 1, 8 do check.eq(held(mobs[i]), "") end
end)

check.run("why not: far, none, none of that enemy", function()
	new()
	pos[1] = { 0, 0, 600 }
	put({ 1 }, 0, 0); put({ 1 }, 0, 0, kind({ from = 1000 })); step(2)
	check.eq(select(2, MobRc.press(map(), 1, "e1", TURN)), "far"); check.eq(select(2, MobRc.press(map(), 1, "e2", TURN)), "none")
	check.eq(select(2, MobRc.press(map(), 1, "e1", 901)), "none"); check.eq(select(2, MobRc.press(map(), 1, "e9", TURN)), "none")
end)

check.run("a command that has just gone still counts for who pressed it in time (D-BOSS-94)", function()
	new()
	pos[1], pos[2] = { 0, 0, 100 }, { 0, 0, 100 }
	put({ 1, 2 }, 0, 0, kind({ to = 10 })); step(14)
	check.eq(MobRc.offers(map(), { 1 })[1], nil)
	check.eq(select(2, MobRc.press(map(), 1, "e1", TURN, 0, 1)), "none"); check.eq(MobRc.press(map(), 1, "e1", TURN, 0, 12), true)
	check.eq(select(2, MobRc.press(map(), 2, "e1", TURN, 0, 12)), "taken")
end)

check.run("in the air: as the command's Flags say (bit 1: shown, not to be used)", function()
	new()
	pos[1], air[1] = { 0, 0, 100 }, true
	put({ 1 }, 0, 0, kind({ flags = 2 })); step(2)
	check.eq(MobRc.offers(map(), { 1 })[1][2], TURN); check.eq(BossRun.barred(mobs[1].run, 1), true)
	check.eq(select(2, MobRc.press(map(), 1, "e1", TURN)), "float"); check.eq(MobRc.owner(mobs[1]), nil); check.eq(mobs[1].run.fight.used, nil)
	air[1] = false; check.eq(MobRc.press(map(), 1, "e1", TURN), true)
	new()
	pos[1], air[1] = { 0, 0, 100 }, true
	put({ 1 }, 0, 0); step(2)
	check.eq(MobRc.press(map(), 1, "e1", TURN), true, "a command without that bit")
end)

check.run("a script that takes nobody after a press: the enemy is free again after WAIT frames, no second press before", function()
	new()
	pos[1], pos[2] = { 0, 0, 100 }, { 0, 0, -100 }
	put({ 1, 2 }, 0, 0, kind({ deaf = true })); step(2)
	check.eq(MobRc.press(map(), 1, "e1", TURN), true); step(2)
	check.eq(MobRc.offers(map(), { 1, 2 })[2], nil); check.eq(MobRc.offers(map(), { 1, 2 })[1][2], 0, "used: it does not come again at once")
	check.eq(select(2, MobRc.press(map(), 1, "e1", TURN)), "none"); check.eq(mobs[1].run.rcn, 1)
	step(MobRc.WAIT + 1)
	check.eq(MobRc.offers(map(), { 1, 2 })[2][2], TURN)
end)

check.run("one that is beaten, leaves, or is not there yet offers nothing; who went away holds nothing", function()
	new()
	pos[1], pos[2] = { 0, 0, 100 }, { 0, 0, -100 }
	local m = put({ 1, 2 }, 0, 0); step(2)
	m.leaves = 9; check.eq(MobRc.offers(map(), { 1 })[1], nil); check.eq(select(2, MobRc.press(map(), 1, "e1", TURN)), "none"); m.leaves = nil
	m.wake = 9; check.eq(MobRc.offers(map(), { 1 })[1], nil); m.wake = nil
	check.eq(MobRc.press(map(), 1, "e1", TURN), true); step(1)
	MobRun.players(m.mob, { 2 }); step(1)
	check.eq(MobRc.owner(m), nil); check.eq(MobRc.offers(map(), { 2 })[2][1], "e1", "the other may now")
	MobRun.hit(m.mob, 2, 100000, {})
	check.eq(MobRc.offers(map(), { 2 })[2], nil); check.eq(select(2, MobRc.press(map(), 2, "e1", TURN)), "none")
end)

check.run("beside: the nearest one that has commands at all, up to NEAR", function()
	new()
	pos[1] = { 0, 0, 0 }
	local plain = kind(); plain.reactions = nil
	put({ 1 }, 100, 0, plain); put({ 1 }, 600, 0); put({ 1 }, 900, 0); step(2)
	check.eq(MobRc.beside(map(), 1), "e2")
	pos[1] = { -5000, 0, 0 }; check.eq(MobRc.beside(map(), 1), nil)
	pos[1] = nil; check.eq(MobRc.beside(map(), 1), nil)
end)

check.run("the names: each kind's commands (core/mobrows.lua) are the slot's", function()
	for k, r in pairs(MobRows.ROWS) do for id, n in pairs(r.cmds) do check.eq(BossCmd.NAME[id], n, k) end end
	check.eq(BossCmd.NAME[69], "Reversal"); check.eq(BossCmd.NAME[24], "Reversal"); check.eq(BossCmd.NAME[34], "Cyclone"); check.eq(BossCmd.NAME[331], "Wind Dance")
	check.eq(BossCmd.NAME[675], "Reversal", "Roxas' stays")
end)

-- ---- the player's own files
local dir = os.getenv("KH2SORA_MOB_GEN")
for _, k in ipairs(MobRows.LIST) do
	-- (the Large Body offers in his slide at who is far, the Thruster when its blow was blocked: tests/test_mobs2play.lua plays both)
	local load = dir and k ~= "largebody" and k ~= "thruster" and next(MobRows.ROWS[k].cmds) and loadfile(dir .. "/boss_" .. k .. ".lua")
	if load then
		check.run("real data, " .. k .. ": its command reaches who presses, and he is free again", function()
			local def, why = MobGen.def(k, setfenv(load, {})())
			check.eq(def ~= nil, true, why)
			new()
			for i = 1, 4 do pos[i] = { 120 * math.cos(i * 1.5), 0, 120 * math.sin(i * 1.5) } end
			-- as they come to it: three together who hear each other (sv_mob.lua), and he hits them: the Soldier's kick is its revenge, the Neoshadows' common attack needs a call
			for j = 1, 3 do put(ids(4), 150 * (j - 1), 0, def) end
			local got, at, n, talk, by = nil, nil, nil, MobTalk.new(), "e1"
			math.randomseed(1)
			for i = 1, 20000 do
				local all = {}
				for j, m in ipairs(mobs) do
					all[j] = m.mob
					if i % 25 == 0 and i % 600 < 200 then MobRun.hit(m.mob, 1, 0.01, { react = 3, ks1 = 0, ks2 = 0 }) end
					for _, e in ipairs(MobRun.frame(m.mob)) do if e[1] == "shout" then MobTalk.push(talk, m.mob, e[2], e[3]) end end
					BossRun.end_frame(m.run)
				end
				for _, d in ipairs(MobTalk.due(talk, all, math.random, function() return true end)) do MobRun.listen(d[1], d[2], d[3]) end
				for id, o in pairs(MobRc.offers(map(), ids(4))) do if not got and o[2] ~= 0 and MobRc.press(map(), id, o[1], o[2]) then got, at, by = id, i, o[1] end end
				if got then break end
			end
			check.eq(got ~= nil, true, "it offered one within 20000 frames")
			for i = 1, 600 do
				step(1)
				local h = held(mobs[tonumber(by:sub(2))])
				if h ~= "" then check.eq(h, tostring(got)); n = (n or 0) + 1 elseif n and i > 60 then break end
			end
			check.eq((n or 0) > 0 and n < 600, true, "held " .. tostring(n))
			print(("  %s: offered in frame %s, held %s frames"):format(k, tostring(at), tostring(n)))
		end)
	else print("SKIP real data " .. k .. (dir and " (no table, no command, or in test_mobs2play.lua)" or " (KH2SORA_MOB_GEN not set)")) end
end
