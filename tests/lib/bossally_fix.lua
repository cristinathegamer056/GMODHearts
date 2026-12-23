-- A made-up boss with one weapon that fights for a player (tests of core/bossally.lua and sv_bossally.lua). No KH2 data.
local A = require("lib.bdxasm")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
for _, m in ipairs({ "math", "obj", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m) end
local BossRun, BossFight = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight")
local Ring = require("kh2sora.core.ring")
local W = BdxVM.WORK
local F = { spots = {}, doing = {}, out = {} } -- where each fighter stands, what he does { motion, frame, loops }, the log

-- the boss: W4 = himself (record W0), the blade made by him: record W8; "lead" writes down who "the player" is for it (record W16), what he
-- does and his form; "own" the same for his other threads (W32); mgr = the record with the "on" word (W40 -> W100, on at +64)
local BOSS, L = A.asm({
	"init", { "pop.wp", 4 }, { "push.wp", 100 }, { "pop.wp", 40 },
	{ "push", 0 }, { "push", "lead" }, { "push", 0 }, { "push", 0 }, { "syscall", 0, 9 }, { "drop" },
	{ "push", 0 }, { "push", "own" }, { "push", 0 }, { "push", 0 }, { "syscall", 0, 9 }, { "drop" },
	{ "push", 77 }, { "syscall", 1, 0 }, { "pop.wp", 12 },
	{ "push", 60 }, { "push", 48 }, { "syscall", 2, 21 }, { "pop.wp", 44 },
	{ "push.wp", 48 }, { "push", 500 }, { "syscall", 1, 210 }, { "ret" },
	"main", { "ret" },
	"lead", { "syscall", 1, 3 }, { "pop.wp", 20 }, { "push.d.wp", 20 }, { "syscall", 1, 15 }, { "pop.wp", 24 },
	{ "syscall", 6, 2 }, { "pop.wp", 28 }, { "halt" }, { "b", "lead" },
	"own", { "syscall", 1, 3 }, { "pop.wp", 36 }, { "halt" }, { "b", "own" },
	"off", { "push", 1 }, { "pop.wp", 60 }, { "ret" },
}, { triggers = { [0] = "init", [1] = "main" }, work = 256 })
-- the blade: goes where the player stands, writes down its own target; its block 60 is the boss's
local BLADE = A.asm({
	"init", { "pop.wp", 4 }, { "push", 60 }, { "push", 48 }, { "syscall", 2, 21 }, { "pop.wp", 12 }, { "ret" },
	"main", { "syscall", 1, 3 }, { "pop.wp", 20 }, { "push.wp", 0 }, { "push.wp", 16 }, { "syscall", 1, 147 }, { "syscall", 1, 148 },
	{ "push.wp", 16 }, { "syscall", 2, 23 }, { "syscall", 1, 140 }, { "pop.wp", 24 }, { "push.d.wp", 12 }, { "push.d.pop", 16 }, { "pop.wp", 28 }, { "halt" }, { "b", "main" },
}, { triggers = { [0] = "init", [1] = "main" }, work = 64 })

F.BYTES = BOSS
-- -> run, w(a) = his script's word a
function F.fight(ally)
	F.spots, F.doing, F.out = { [1] = { 0, 0, 100 }, [2] = { 300, 0, 0 } }, { [1] = { 0, 5, true }, [2] = { 151, 9, false } }, {}
	local key = { [0] = 10, 20, 30, 0, 0, 1, 11, 21, 31, 0, 1, 0 } -- 0-based, as the build writes it (bossdata.py Zero)
	local run = BossRun.new({ bytes = BOSS, mode = "data", fighters = { 1, 2 }, rng = 7, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 500 }),
		def = { part = 500, tables = { atkp = { [1959] = { power = 10, interval = 12 }, [1938] = { power = 25, interval = 0 } } },
			ally = ally ~= false and { entry = L.lead, off = L.off, word = 40, hands = { light = { id = 77, ai = BLADE, el = { [5] = { loop = true, total = 40 } },
				motions = { [0] = { len = 1, loop_top = 0, key = key, ft = { { 8, 1, { 393, 24, 0, 0 } } } } } } } } or nil },
		pos = function(id) local p = F.spots[id]; if p then return p[1], p[2], p[3] end end, face = function() return 0 end, form = function() return 3 end,
		motion = function(id) return F.doing[id][1], F.doing[id][2], F.doing[id][3] end, log = function(l) F.out[#F.out + 1] = l end })
	return run, function(a) return BdxVM.peek(run.vm, W + a) end
end
-- they are given to fighter id (v false: taken back)
function F.on(run, id, v)
	run.fight.captured = BossFight.handle(run.fight, id)
	BdxVM.poke(run.vm, W + 100 + 64, v == false and 0 or 1)
end
return F
