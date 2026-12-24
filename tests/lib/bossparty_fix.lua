-- A made-up boss whose script does something for "the player" in threads of its own (Data Axel plan Task 11), for tests/test_bossparty.lua and tests/test_sv_boss_axel.lua:
-- our own script, written after the rules of Axel's column watcher, columns, landing ring and lighting burst (DATA his script, core/bossgen.lua EACH).
--   F.def({ watch = true, ring = frame, burst = frame, strike = frame, party = true }) -> def    what runs, and from which frame on:
--       watch   the watcher, from the start: a column at 670 cm towards the player while he is over 380 cm out, a star no, the boss in a hurt motion no, 30 GFR between two
--       ring    from 1.6 m to 5 m, 23 cm a GFR, 20 GFR long, round the middle; it hits by attack_strike only
--       burst   r 100, half height 500 in the middle from GFR 20 on, 40 long
--       strike  one attack_strike a frame on "the player" for 5 frames, from a thread that is not one fighter's
--       party   the main thread writes sysobj_party(0), (1), (2) and sysobj_player() to work words F.PARTY ..
--   F.starts(run) -> how many threads of each kind were ever started, by their label
local F = { PARTY = 64 }
F.ROWS = { ring = 1991, column = 1993, burst = 1984, strike = 1839 }

local code
local function add(...) for _, c in ipairs({ ... }) do code[#code + 1] = c end end
local function me(n) return { "push.d.sp", 0 }, { "push.d.pop", n } end
-- a record of `size` bytes (his object in it, a copy of his target at +48, the thread at +52) and its thread; fill() writes into the record (frame slot 0) AFTER the start
local function start(size, entry, fill)
	add({ "push.d.sp", 0 }, { "pop.sp", 4 }, { "push", size }, { "syscall", 0, 47 }, { "pop.sp", 0 }, { "push.d.wp", 4 }, { "pop.sp.d", 4 })
	add({ "push.wp", 0 }, { "syscall", 2, 23 }, { "syscall", 1, 131 }, { "pop.sp.d", 48 })
	add({ "push", entry }, { "push.d.sp", 0 }, { "syscall", 2, 20 }, { "pop.sp.d", 52 })
	if fill then fill() end
	add({ "push.d.sp", 4 }, { "pop.sp", 0 })
end
local function wait(n, label)
	add({ "push", n }, { "pop.sp", 12 }, label, { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", label })
end
local function free(atk) -- the attack, the target copy, the record: the thread's end
	add(me(atk)); add({ "syscall", 2, 13 }); add(me(48)); add({ "syscall", 1, 132 }, { "push.d.sp", 0 }, { "syscall", 0, 48 }, { "ret" })
end
local function attack(row, at) add({ "push.d.sp", 0 }, { "push", row }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.sp.d", at }) end

local function script(o)
	code = {}
	add("init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 })
	if o.watch then start(76, "watch", function() add({ "push", 1 }, { "pop.sp.d", 64 }) end) end
	add({ "ret" }, "main", { "push.d.wp", 8 }, { "push", 1 }, { "add" }, { "pop.wp", 8 })
	for _, k in ipairs({ "ring", "burst", "strike" }) do
		if o[k] then
			add({ "push.d.wp", 8 }, { "push", o[k] }, { "sub" }, { "bnez", "no" .. k })
			start(96, k, k == "ring" and function() add({ "push", 77 }, { "pop.sp.d", 16 }) end or nil)
			add("no" .. k)
		end
	end
	if o.party then
		for i = 0, 2 do add({ "push", i }, { "syscall", 1, 93 }, { "pop.wp", F.PARTY + 4 * i }) end
		add({ "syscall", 1, 3 }, { "pop.wp", F.PARTY + 12 })
	end
	add({ "halt" }, { "b", "main" })

	add("watch", { "pop.sp", 0 }, "w1", { "push.d.sp", 8 }, { "beqz", "w2" }, { "push.d.sp", 8 }, { "push", 1 }, { "sub" }, { "pop.sp", 8 }, "w2",
		{ "push.d.sp", 0 }, { "syscall", 6, 63 }, { "beqz", "w3" }, { "push", 30 }, { "pop.sp", 8 }, "w3", { "push.d.sp", 8 }, { "bnez", "w9" })
	add(me(64)); add({ "beqz", "w9" }, { "syscall", 1, 3 }, { "pop.sp", 20 }, { "push.d.sp", 20 }, { "syscall", 1, 94 }, { "beqz", "w9" },
		{ "push.sp", 16 }, { "syscall", 1, 225 }, { "bnez", "w9" }, { "push.sp", 16 }, { "syscall", 1, 147 }, { "memcpy.sp", 16, 32 },
		{ "push.sp", 32 }, { "syscall", 0, 6 }, { "push.s", 380 }, { "sub.s" }, { "sgtz.s" }, { "beqz", "w9" },
		{ "push.s", 0 }, { "pop.sp", 36 }, { "push.sp", 32 }, { "syscall", 0, 7 }, { "drop" }, { "push.sp", 32 }, { "push.s", 670 }, { "syscall", 0, 36 }, { "memcpy.sp", 16, 32 })
	start(96, "column", function() add({ "push.sp", 32 }, { "memcpy.sp.d", 16, 64 }) end)
	add({ "push", 30 }, { "pop.sp", 8 }, "w9", { "halt" }, { "b", "w1" })

	for _, k in ipairs({ "column", "burst" }) do -- (the burst's place is the record's 0, 0, 0)
		add(k, { "pop.sp", 0 }); wait(20, k .. "1"); attack(F.ROWS[k], 80)
		add(me(80)); add({ "push.s", 100 }, { "push.s", 500 }, { "syscall", 2, 11 })
		add(me(80)); add({ "push.d.sp", 0 }, { "push", 64 }, { "add" }, { "syscall", 2, 12 })
		wait(k == "column" and 60 or 40, k .. "2"); free(80)
	end

	add("ring", { "pop.sp", 0 }); attack(F.ROWS.ring, 64)
	add(me(16)); add({ "push.d.wp", F.PARTY + 16 }, { "add" }, { "pop.wp", F.PARTY + 16 }) -- (what the starter wrote after the start: summed over the threads)
	add(me(64)); add({ "push.sp", 64 }, { "syscall", 2, 12 }, { "push.s", 160 }, { "pop.sp", 8 }, { "push", 20 }, { "pop.sp", 12 }, "r1", { "push", 0 }, { "pop.sp", 24 },
		"r2", { "push.d.sp", 24 }, { "syscall", 1, 93 }, { "pop.sp", 20 }, { "push.d.sp", 20 }, { "syscall", 1, 94 }, { "beqz", "r8" },
		{ "push.sp", 16 }, { "syscall", 1, 60 }, { "bnez", "r8" })
	add(me(64)); add({ "push.sp", 16 }, { "syscall", 2, 18 }, { "beqz", "r8" }, { "push.sp", 16 }, { "syscall", 1, 147 }, { "memcpy.sp", 16, 32 },
		{ "push.s", 0 }, { "pop.sp", 36 }, { "push.sp", 32 }, { "syscall", 0, 6 }, { "pop.sp", 48 },
		{ "push.d.sp", 48 }, { "push.d.sp", 8 }, { "sub.s" }, { "sgtz.s" }, { "bnez", "r8" },
		{ "push.d.sp", 48 }, { "push.d.sp", 8 }, { "sub.s" }, { "push.s", 100 }, { "add.s" }, { "sltz.s" }, { "bnez", "r8" })
	add(me(64)); add({ "push.sp", 16 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 17 },
		"r8", { "push.d.sp", 24 }, { "push", 1 }, { "add" }, { "dup" }, { "pop.sp", 24 }, { "push", 3 }, { "sub" }, { "bnez", "r2" }, { "halt" },
		{ "push.d.sp", 8 }, { "push.s", 23 }, { "add.s" }, { "dup" }, { "pop.sp", 8 }, { "push.s", 500 }, { "sub.s" }, { "sgtz.s" }, { "beqz", "r9" }, { "push.s", 500 }, { "pop.sp", 8 },
		"r9", { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", "r1" })
	free(64)

	add("strike", { "pop.sp", 0 }); attack(F.ROWS.strike, 64)
	for i = 1, 5 do add({ "syscall", 1, 3 }, { "pop.sp", 20 }); add(me(64)); add({ "push.sp", 16 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 17 }, { "halt" }) end
	free(64)
	return code
end

function F.def(o)
	local def = require("kh2sora.core.bosstest").def()
	def.name, def.label = "party", "Party test"
	local labels
	def.bdx, labels = require("lib.bdxasm").asm(script(o), { triggers = { [0] = "init", [1] = "main" }, work = 256 })
	def.motions = { [0] = { len = 900, loop_top = 0 }, [10] = { len = 15 } }
	for _, r in pairs(F.ROWS) do def.tables.atkp[r] = { power = 100, react = 3, ks1 = 0, ks2 = 0 } end
	def.each = { [labels.watch] = { size = 76 }, [labels.ring] = { size = 96, own = true } }
	def.max_ctx, def.captures, F.labels = 160, { [252] = { len = 74, loop_top = 74, rg = { { 27, 0, -1, {} } } } }, labels
	return def
end
return F
