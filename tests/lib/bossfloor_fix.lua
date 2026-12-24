-- A made-up boss with a burning floor (Data Axel plan Task 10), for tests/test_bossfloor.lua and tests/test_sv_boss_axel.lua: our own script and numbers. It keeps the
-- fire's record as Axel's does (core/bossgen.lua FLOOR.axel): work word 404 -> the record; +64 its state, +68 lit, +76 / +80 the two loops' handles.
--   F.def({ at = 31, off = nil }) -> def     lit in KH2 frame 1; the disc (element 11) and element 12 begin in frame `at`; put out in frame `off` as KH2 does it:
--       the disc fades over 1 GFR, 12 plays its end (TAIL GFR), and only then are the record's words cleared
local F = { TAIL = 30, WORD = 404, REC = 416 }
function F.def(o)
	local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
	local R = F.REC
	local function set(w, v) return { "push", v }, { "pop.wp", w } end
	local code = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "push.wp", R }, { "pop.wp", F.WORD },
		{ "push", "fire" }, { "push", 0 }, { "syscall", 2, 20 }, { "drop" }, { "ret" }, "main", { "halt" }, { "b", "main" }, "fire", { "pop.wp", 12 } } -- (a thread of its own, as Axel's)
	local function add(...) for _, c in ipairs({ ... }) do code[#code + 1] = c end end
	local function wait(n, label) -- n frames
		add(set(8, n)); add(label, { "halt" }, { "push.d.wp", 8 }, { "push", 1 }, { "sub" }, { "pop.wp", 8 }, { "push.d.wp", 8 }, { "bnez", label })
	end
	add(set(R + 64, 1)); add(set(R + 68, 1))
	if o.at > 1 then wait(o.at - 1, "w1") end
	for i, id in ipairs({ 11, 12 }) do add({ "push.wp", 0 }, { "push", id }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 21 }, { "pop.wp", R + 72 + 4 * i }) end
	if o.off then
		wait(o.off - o.at, "w2")
		add({ "push.d.wp", R + 76 }, { "push.s", 1 }, { "push", 0 }, { "syscall", 0, 52 }, { "push.d.wp", R + 80 }, { "syscall", 0, 44 })
		wait(F.TAIL, "w3")
		add(set(R + 76, 0)); add(set(R + 80, 0)); add(set(R + 68, 0))
	end
	add("stay", { "halt" }, { "b", "stay" })
	local def = BossTest.def()
	def.name, def.label = "axel", "Floor test"
	def.bdx = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 512 })
	def.motions = { [0] = { len = 900, loop_top = 0 } }
	local function row(total, tail) return { loop = true, total = total, tail = tail, bound = false, bone = 0, flags = 0, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 0 } end
	def.fx = { el = { [11] = row(120, 90), [12] = row(40, F.TAIL) } }
	def.captures = {}
	for slot, len in pairs({ [252] = 74, [254] = 200, [255] = 180 }) do def.captures[slot] = { len = len, loop_top = len, rg = { { 27, 0, -1, {} } } } end -- (nothing can hit him in them)
	def.floor = require("kh2sora.core.bossgen").FLOOR.axel
	return def
end
return F
