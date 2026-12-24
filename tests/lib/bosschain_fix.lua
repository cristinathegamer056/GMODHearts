-- A made-up boss with a chain of three reaction commands (Data Axel plan Task 12), for tests/test_bosschain.lua and tests/test_sv_boss_axel.lua: our own script, written after the
-- rules of Axel's (444 -> held in 252, the blade 2034 throws him and opens group 20 -> 490, held in 254, he hangs on the held one -> 443 -> held in 255 -> he can be beaten,
-- he stands dazed). Every other hit shuts group 20, and one that moves him ends what he does.
--   F.def() -> def           acts: revenge (the break-out: a dive again), dive (444 on, 60 GFR, then the next one), idle_after_rc, rc_run_up, rc_clear_light, knock_down
--   F.words(run) -> { hits = the hits his damage trigger was told of, dives }
local F = {}
local ACTS = { "revenge", "dive", "idle_after_rc", "rc_run_up", "rc_clear_light", "knock_down" }
local STR, TABLE = 256, 1024 -- work words: the names, the act table
local HIM, CMD, HITS, DIVES = 8, 12, 16, 20

local code, name_at
local function add(...) for _, c in ipairs({ ... }) do code[#code + 1] = c end end
local function act(n) return { "push.wp", 0 }, { "push.wp", name_at[n] }, { "syscall", 1, 8 } end
local function group(n, call) return { "push.wp", 0 }, { "push", n }, { "syscall", 1, call } end
local function motion(slot) return { "push.d.wp", 4 }, { "push", slot }, { "push.s", 0 }, { "syscall", 1, 11 } end
local function while_slot(slot, label) add(label, { "halt" }, { "push.d.wp", 4 }, { "syscall", 1, 15 }, { "push", slot }, { "sub" }, { "beqz", label }) end
local function count(w) return { "push.d.wp", w }, { "push", 1 }, { "add" }, { "pop.wp", w } end
local function hang() -- obj_attach to "the player"; motion_push(0)
	return { "push.wp", 0 }, { "syscall", 1, 3 }, { "push", 16386 }, { "push", 1 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 18 }
end
-- as his script does before it captures: camera_watch (444), the room's camera "00" / "10" (490, 443)
local CAM = { [444] = { { "push.wp", 0 }, { "syscall", 1, 207 } } }
for cmd, name in pairs({ [490] = 0x3030, [443] = 0x3031 }) do CAM[cmd] = { { "push", name }, { "pop.wp", 40 }, { "push.wp", 0 }, { "push.wp", 40 }, { "syscall", 1, 164 } } end
local function rest() return { "push.d.wp", 4 }, { "push", 0 }, { "push.s", 0 }, { "syscall", 1, 13 } end

local function script(o)
	code, name_at = {}, {}
	add("init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 })
	add(group(20, 53)); add(group(9, 211))
	add({ "push.wp", TABLE }, { "syscall", 1, 5 })
	local at = STR
	for _, n in ipairs(ACTS) do
		name_at[n] = at
		for i = 1, #n + 1, 4 do
			local w = 0
			for k = 3, 0, -1 do w = w * 256 + (n:byte(i + k) or 0) end
			add({ "push", w }, { "pop.wp", at }); at = at + 4
		end
		add({ "push.wp", TABLE }, { "push.wp", name_at[n] }, { "push", (n:find("^rc_") or n == "revenge") and 65836 or 100 }, { "push", n })
		for _ = 1, 8 do add({ "push", 0 }) end
		add({ "syscall", 1, 6 })
	end
	add({ "push.wp", 0 }, { "push.wp", TABLE }, { "syscall", 1, 7 }, { "ret" })

	add("main", { "push.wp", 0 }, { "syscall", 1, 10 }, { "bnez", "busy" }); add(act("dive")); add("busy", { "halt" }, { "b", "main" })
	add("revenge", "dive"); add(group(20, 53)); add(count(DIVES)); add({ "syscall", 1, 3 }, { "drop" }); add(motion(209)); add(rest()); while_slot(209, "d1"); add({ "ret" })
	add("idle_after_rc", { "halt" }, { "syscall", 1, 3 }, { "syscall", 1, 101 }, { "bnez", "idle_after_rc" }, { "ret" })
	add("rc_run_up"); add(hang()); add(motion(241)); add(rest()); while_slot(241, "u1"); add({ "ret" })
	add("rc_clear_light"); add(hang()); add(motion(242)); add(rest()); while_slot(242, "c1"); add(group(9, 212)); add(act("knock_down")); add({ "ret" })
	add("knock_down"); add(motion(191)); add(rest()); while_slot(191, "k1"); add({ "ret" })

	add("rc", { "pop.wp", 24 }, { "pop.wp", CMD }, { "pop.wp", HIM })
	for cmd, r in pairs({ [444] = { 252, "idle_after_rc" }, [490] = { 254, "rc_run_up" }, [443] = { 255, "rc_clear_light" } }) do
		add({ "push.d.wp", CMD }, { "push", cmd }, { "sub" }, { "bnez", "no" .. cmd }); add(unpack(CAM[cmd]))
		add({ "push.wp", 0 }, { "push.d.wp", HIM }, { "push", r[1] }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 28 })
		add(act(r[2])); add({ "ret" }, "no" .. cmd)
	end
	add({ "ret" })

	add("dmg", { "pop.wp", 32 }); add(count(HITS))
	add({ "push.d.wp", 32 }, { "syscall", 2, 45 }, { "push", 2034 }, { "sub" }, { "bnez", "other" }); add(group(20, 54)); add({ "ret" })
	add("other"); add(group(20, 53)); add({ "push.d.wp", 32 }, { "syscall", 2, 8 }, { "beqz", "calm" }); add(act("dive")); add("calm", { "ret" })
	return code
end

local function row(group_n, cmd, r) return { group = group_n, cmd = cmd, shape = 3, bone = 16384, x = 0, y = 0, z = 0, ph = 100, r = r, h = r } end
function F.def()
	local def = require("kh2sora.core.bosstest").def()
	def.name, def.label = "chain", "Chain test"
	def.bdx = require("lib.bdxasm").asm(script(), { triggers = { [0] = "init", [1] = "main", [6] = "dmg", [11] = "rc" }, work = TABLE + 32 * 128 + 64 })
	def.motions_exact = true
	local m = { [0] = { len = 60, loop_top = 0 }, [191] = { len = 60 }, [209] = { len = 60, rg = { { 4, 0, -1, { 23 } } } }, [241] = { len = 100 }, [242] = { len = 90 }, [17] = { len = 20 }, [19] = { len = 20 } }
	for _, s in ipairs({ 16, 18, 20, 21 }) do m[s] = { len = 32, loop_top = 16, rg = { { 4, 0, -1, { 20 } } }, ft = { { 28, 20, {} } } } end -- (28: is his meter full?)
	for _, s in ipairs({ 10, 11, 12, 13 }) do m[s] = { len = 20 } end
	for _, r in pairs(m) do r.loop_top = r.loop_top or r.len end
	def.motions = m
	local safe = { 27, 0, -1, {} }
	def.captures = {
		[252] = { len = 40, loop_top = 40, rg = { safe }, blade = { { start = 20, stop = 23, atkp = 2034, group = 4, shapes = { { kind = 3, r = 900, h = 900, at = { 0, 90, 0 } } } } } },
		[254] = { len = 100, loop_top = 100, rg = { safe, { 13, 0, -1, {} }, { 26, 50, 80, { 490 } } } },
		[255] = { len = 90, loop_top = 90, rg = { safe, { 13, 0, -1, {} } } },
	}
	def.groups0 = 2097155 -- (0, 1, 21)
	def.reactions = { row(23, 444, 800), row(20, 490, 2800), row(21, 443, 2800) }
	def.tables.cmd = { [444] = { flags = 0, require = 0 }, [490] = { flags = 0, require = 0 }, [443] = { flags = 64, require = 490 } }
	def.tables.atkp[2034] = { power = 1, react = 17, ks1 = 30, ks2 = 5, interval = 0, flags = 0 }
	def.chain = require("kh2sora.core.bossgen").CHAIN and require("kh2sora.core.bossgen").CHAIN.axel
	return def
end
function F.words(run)
	local BdxVM = require("kh2sora.core.bdxvm")
	return { hits = BdxVM.peek(run.vm, BdxVM.WORK + HITS), dives = BdxVM.peek(run.vm, BdxVM.WORK + DIVES) }
end
return F
