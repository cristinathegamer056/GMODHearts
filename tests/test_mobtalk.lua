-- Enemies that talk to each other (core/mobtalk.lua) with the hand-made script (core/bosstest.lua). Our own bytes and numbers, no KH2 data.
local check = require("lib.check")
local BdxCall = require("kh2sora.core.bdxcall")
for _, g in ipairs({ "math", "obj", "battle", "world", "mob" }) do require("kh2sora.core.bdxcall." .. g).install(BdxCall) end
local MobTalk = require("kh2sora.core.mobtalk")
local MobRun, MobGen, MobWorld = require("kh2sora.core.mobrun"), require("kh2sora.core.mobgen"), require("kh2sora.core.mobworld")
local BdxAsm = require("kh2sora.core.bdxasm")
local BossTest, BossObj = require("kh2sora.core.bosstest"), require("kh2sora.core.bossobj")

local function all() return true end
local function no_dice() error("no dice for a spread of 0") end
-- "<listener> <act> <delay>, .." in the order they come
local function said(list)
	local t = {}
	for i, d in ipairs(list) do t[i] = d[1].name .. " " .. d[2] .. " " .. d[3] end
	return table.concat(t, ", ")
end
local a, b, c = { name = "a" }, { name = "b" }, { name = "c" }

check.run("a call reaches everyone, the caller too, at once and without dice when its spread is 0", function()
	local q = MobTalk.new()
	MobTalk.push(q, a, "jump", 0)
	check.eq(said(MobTalk.due(q, { a, b, c }, no_dice, all)), "a jump 0, b jump 0, c jump 0")
end)

check.run("each call is heard once: the queue is empty after it", function()
	local q = MobTalk.new()
	MobTalk.push(q, a, "jump", 0)
	MobTalk.due(q, { a }, no_dice, all)
	check.eq(#q, 0); check.eq(said(MobTalk.due(q, { a }, no_dice, all)), "")
end)

check.run("who is not near the caller does not hear it", function()
	local q = MobTalk.new()
	MobTalk.push(q, a, "jump", 0)
	check.eq(said(MobTalk.due(q, { a, b, c }, no_dice, function(from, to) return from == a and to ~= b end)), "a jump 0, c jump 0")
end)

check.run("64 calls wait, the 65th is lost; after they were heard there is room again", function()
	local q = MobTalk.new()
	for i = 1, 65 do MobTalk.push(q, a, "n" .. i, 0) end
	local heard = MobTalk.due(q, { b }, no_dice, all)
	check.eq(#heard, 64); check.eq(heard[1][2], "n1"); check.eq(heard[64][2], "n64")
	MobTalk.push(q, a, "again", 0)
	check.eq(said(MobTalk.due(q, { b }, no_dice, all)), "b again 0")
end)

-- KH2 counts 1 down and then looks: a wait of up to 1 frame is over in the next frame, as none is (MobRun.listen's 0)
check.run("with a spread each listener throws his own dice: 0 to spread frames", function()
	local q, dice, n = MobTalk.new(), { 0, 0.25, 0.999 }, 0
	MobTalk.push(q, a, "jump", 10)
	check.eq(said(MobTalk.due(q, { a, b, c }, function() n = n + 1; return dice[n] end, all)), "a jump 0, b jump 2, c jump 9")
	check.eq(n, 3)
end)

check.run("an error while asking who is near does not come back every tick", function()
	local q = MobTalk.new()
	MobTalk.push(q, a, "jump", 0)
	check.eq(pcall(MobTalk.due, q, { b }, no_dice, function() error("gone") end), false)
	check.eq(#q, 0)
end)

-- ------------------------------------------------------------------ with whole enemies
-- a script of our own: each act of `acts` = { name (4 letters), flags } waits for ever; "jump" has a callback for calls (act_table_add argument 10) that starts
-- it, as a Dusk's and a Neoshadow's have
local function script(acts)
	local out = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "push.wp", 0x90 }, { "syscall", 1, 5 } }
	local function add(...) for _, v in ipairs({ ... }) do out[#out + 1] = v end end
	for i, act in ipairs(acts) do
		local at, n = 0x40 + 8 * i, act[1]
		add({ "push", n:byte(1) + n:byte(2) * 2 ^ 8 + n:byte(3) * 2 ^ 16 + n:byte(4) * 2 ^ 24 }, { "pop.wp", at }, { "push", 0 }, { "pop.wp", at + 4 })
		add({ "push.wp", 0x90 }, { "push.wp", at }, { "push", 100 + act[2] * 65536 }, { "push", "act" })
		for a = 5, 12 do add({ "push", a == 10 and n == "jump" and "called" or 0 }) end
		add({ "syscall", 1, 6 })
	end
	add({ "push.wp", 0 }, { "push.wp", 0x90 }, { "syscall", 1, 7 }, { "ret" })
	add("main", { "halt" }, { "b", "main" }, "act", { "drop" }, "wait", { "halt" }, { "b", "wait" })
	add("called", { "drop" }, { "drop" }, { "push.wp", 0 }, { "push.wp", 0x48 }, { "syscall", 1, 8 }, { "ret" }) -- ("jump" is the first act of a script that has it)
	return (BdxAsm.asm(out, { triggers = { [0] = "init", [1] = "main" }, work = 0x400 }))
end
local function kind(name, acts)
	local def, row = BossTest.mob()
	def.bdx = script(acts)
	return MobGen.adopt(name, def, row)
end
local jumper = kind("jumper", { { "jump", 0 }, { "busy", 2 }, { "idle", 0 }, { "dead", 0 } }) -- (its "dead" has no lock: a call must not break even that)
local stranger = kind("stranger", { { "idle", 0 }, { "dead", 3 } })
local function make(ids, def)
	return MobRun.new({ def = def or jumper, level = 1, ids = ids, rng = 7, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })),
		pos = function(id) return 200 * id, 0, 300 end })
end
local function tell(from, act, mobs)
	local q = MobTalk.new()
	MobTalk.push(q, from, act, 0)
	for _, d in ipairs(MobTalk.due(q, mobs, no_dice, all)) do MobRun.listen(d[1], d[2], d[3]) end
	for _, m in ipairs(mobs) do MobRun.frame(m) end
end

for _, players in ipairs({ 1, 4, 8 }) do
	check.run(players .. " players: all of its kind start the act in the next frame, another kind goes on", function()
		local ids = {}
		for i = 1, players do ids[i] = i end
		local x, y, z, other = make(ids), make(ids), make(ids), make(ids, stranger)
		tell(x, "jump", { x, y, z, other })
		check.eq(x.run.boss.act, "jump", "the caller"); check.eq(y.run.boss.act, "jump"); check.eq(z.run.boss.act, "jump")
		check.eq(other.run.boss.act, nil); check.eq(MobRun.state(other), "on")
	end)
end

check.run("a locked act is not broken by a call", function()
	local x, y = make({ 1 }), make({ 1 })
	BossObj.act_start(x.run.boss, "busy"); BossObj.act_start(y.run.boss, "idle")
	tell(x, "jump", { x, y })
	check.eq(x.run.boss.act, "busy"); check.eq(y.run.boss.act, "jump", "one that is not locked")
end)

check.run("a dying one hears nothing", function()
	local x, y = make({ 1 }), make({ 1 })
	MobRun.hit(y, nil, 5000)
	check.eq(MobRun.state(y), "dying")
	tell(x, "jump", { x, y })
	check.eq(x.run.boss.act, "jump"); check.eq(y.run.boss.act, "dead")
end)

-- ------------------------------------------------------------------ the real Dusk: a folder of gen tables, and the script's calls (plan T2)
local gen = os.getenv("KH2SORA_MOB_GEN")
local dusk = gen and loadfile(gen .. "/boss_dusk.lua")
if not dusk then
	print("SKIP three real Dusks: no boss_dusk.lua (KH2SORA_MOB_GEN)")
elseif not BdxCall.get(1, 90) then
	print("SKIP three real Dusks: the script's call obj_act_shout is not written yet")
else
	check.run("three real Dusks near a player: a Dusk's call startles all three, a test enemy goes on", function()
		local real = assert(MobGen.def("dusk", dusk()))
		local mobs = {}
		for i = 1, 3 do
			mobs[i] = MobRun.new({ def = real, level = 1, ids = { 1 }, rng = 7 * i, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })),
				pos = function() return 200, 0, 200 end })
		end
		mobs[4] = make({ 1 }, stranger)
		tell(mobs[1], "dusk_surprise", mobs)
		for i = 1, 3 do check.eq(mobs[i].run.boss.act, "dusk_surprise", "Dusk " .. i) end
		check.eq(mobs[4].run.boss.act, nil)
	end)
end
