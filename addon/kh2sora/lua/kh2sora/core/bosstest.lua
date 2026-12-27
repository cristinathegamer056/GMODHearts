-- The hand-made boss for tests (plan 2 Task 7): a tiny AI script of our own (no KH2 bytes) that walks to the fighter
-- it targets and swings a fake attack every 2 s, plus made-up tables for it. Pure. Under GMod: include(this)
-- (sv_boss.lua's kh2sora_dbg_boss_testscript registers it as the boss "test"); LuaJIT: require("kh2sora.core.bosstest").
-- Every number here is OURS (a test boss), not KH2's: GUESS by definition, never used for a real member.
--
-- The script (core/bdxasm.lua; work memory W<n> = byte n):
--   trigger 0 (OBJ_INIT): the handle it gets -> W4 (our object record is W0: the handle at +4, as Roxas keeps his);
--     btlobj_set_sheet(obj, row 1, 0)
--   trigger 1 (OBJ_MAIN), every frame: W16 = btlobj_target(obj) (the boss's own target record: rule 7's held pick),
--     W32 = target_pos, W48 = obj_pos, W64 = W32 - W48; obj_turn_dir(obj, W64, TURN); obj_move_request(obj, W64,
--     SPEED) unless within NEAR; W8 counts frames: at HOLD frames after a swing attack_free(W12); every EVERY frames
--     attack_new(obj, ATKP, -1, 0) -> W12, radius RADIUS, at the boss's position, then target_search(W16, obj, 0) (a
--     new pick for the next swing: rule 7's "new pick before each attack")
--   BossTest.mob() -> def, row     the same script as an ordinary enemy (core/mobrun.lua; kh2sora_dbg_mob): with an act "dead" that waits DEAD frames and
--     takes it away, and a row for MobGen.adopt (cost 8, as a Shadow)
local A
if include then A = include("kh2sora/core/bdxasm.lua") else A = require("kh2sora.core.bdxasm") end

local BossTest = {}

BossTest.NEAR = 120 -- cm: stops this close to the target (ours)
BossTest.SPEED = 6 -- cm per frame (ours: 3.6 m/s)
BossTest.TURN = 0.1 -- turn rate (x 2 per frame, core/bossobj.lua)
BossTest.EVERY = 120 -- frames between swings (2 s)
BossTest.HOLD = 10 -- frames a swing's attack stays live
BossTest.RADIUS = 150 -- cm, the swing's ball
BossTest.DEAD = 30 -- frames from HP 0 until the enemy is gone
BossTest.ATKP = 1 -- the fake atkp row
BossTest.MODEL = "models/player/combine_super_soldier.mdl" -- a stock GMod model: the test boss has no body of its own

local function src(mob)
	local T = BossTest
	local out = {
		"init",
		{ "pop.wp", 4 },
		{ "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, -- btlobj_set_sheet(obj, 1, 0)
	}
	local function add(l) for _, v in ipairs(l) do out[#out + 1] = v end end
	if mob then add({
		{ "push", 0x64616564 }, { "pop.wp", 0x80 }, { "push", 0 }, { "pop.wp", 0x84 }, -- "dead"
		{ "push.wp", 0x90 }, { "syscall", 1, 5 }, -- act_table_init
		{ "push.wp", 0x90 }, { "push.wp", 0x80 }, { "push", 196908 }, { "push", "dead" },
		{ "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 6 }, -- act_table_add
		{ "push.wp", 0 }, { "push.wp", 0x90 }, { "syscall", 1, 7 }, -- obj_set_act_table
	}) end
	add({
		{ "ret" },
		"main",
		{ "push.wp", 0 }, { "syscall", 2, 23 }, { "pop.wp", 16 }, -- btlobj_target(obj)
		{ "push.d.wp", 16 }, { "syscall", 1, 120 }, { "memcpy.wp", 16, 32 }, -- target_pos
		{ "push.wp", 0 }, { "syscall", 1, 147 }, { "memcpy.wp", 16, 48 }, -- obj_pos
		{ "push.wp", 32 }, { "push.wp", 48 }, { "syscall", 0, 5 }, { "memcpy.wp", 16, 64 }, -- vector_sub
		{ "push.wp", 0 }, { "push.wp", 64 }, { "push.s", T.TURN }, { "syscall", 1, 80 }, { "drop" }, -- obj_turn_dir
		{ "push.wp", 64 }, { "syscall", 0, 6 }, { "push.s", T.NEAR }, { "sub.s" }, { "sltz.s" }, { "bnez", "still" },
		{ "push.wp", 0 }, { "push.wp", 64 }, { "push.s", T.SPEED }, { "syscall", 1, 89 }, -- obj_move_request
		"still",
		{ "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 },
		{ "push.d.wp", 8 }, { "push", T.HOLD }, { "sub" }, { "bnez", "nofree" },
		{ "push.d.wp", 12 }, { "beqz", "nofree" },
		{ "push.d.wp", 12 }, { "syscall", 2, 13 }, { "push", 0 }, { "pop.wp", 12 }, -- attack_free
		"nofree",
		{ "push.d.wp", 8 }, { "push", T.EVERY }, { "sub" }, { "bnez", "wait" },
		{ "push", 0 }, { "pop.wp", 8 },
		{ "push.wp", 0 }, { "push", T.ATKP }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 12 }, -- attack_new
		{ "push.d.wp", 12 }, { "push.s", T.RADIUS }, { "push.s", 0 }, { "syscall", 2, 11 }, -- attack_set_radius
		{ "push.d.wp", 12 }, { "push.wp", 48 }, { "syscall", 2, 12 }, -- attack_set_pos
		{ "push.d.wp", 16 }, { "push.wp", 0 }, { "push", 0 }, { "syscall", 1, 121 }, -- target_search
		"wait",
		{ "halt" }, { "b", "main" },
	})
	if mob then
		add({ "dead", { "drop" } })
		for _ = 1, T.DEAD do out[#out + 1] = { "halt" } end
		add({ { "push.wp", 0 }, { "syscall", 1, 28 }, { "ret" } }) -- obj_leave
	end
	return out
end

function BossTest.bytes(mob)
	return (A.asm(src(mob), { triggers = { [0] = "init", [1] = "main" }, work = mob and 0x400 or 128 }))
end

-- the def sv_boss.lua registers (the shape every boss def has: plan 3's gen/boss_<name>.lua fills the same fields)
function BossTest.def()
	local hp = {}
	for i = 1, 32 do hp[i] = 0 end
	hp[1] = 1000
	local lv = {}
	for l = 1, 99 do lv[l] = { 100, 30, 10, 999, 1 } end -- HP %, Strength, Defense, MaxStrength, MinStrength (ours: no cut)
	return {
		name = "test", label = "Test boss", model = BossTest.MODEL, bdx = BossTest.bytes(),
		tables = {
			enmp = { [1] = { level = 0, hp = hp, w44 = 0, w46 = 0, elem = { 100, 100, 100, 100, 100, 100, 100 } } },
			lv = lv,
			atkp = { [BossTest.ATKP] = { power = 10, effect = 3, react = 3, ks1 = 32767, ks2 = 32767, revenge = 10 } },
		},
		motions = {}, default_len = 60,
	}
end

function BossTest.mob()
	local def = BossTest.def()
	def.bdx = BossTest.bytes(true)
	return def, { label = "Test enemy", side = "heartless", sheet = 1, cost = 8, cmds = {} }
end

return BossTest
