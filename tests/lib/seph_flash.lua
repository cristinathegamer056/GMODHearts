-- A made-up boss with Sephiroth's Flash (tests/test_bossflash.lua, tests/test_sv_boss_seph.lua): our own script, written after the rules of his (DATA his script L51, L196 to L427, L10598).
--   Made.def([auto]) -> def    acts "fl" (the Flash), "rc" (bounced off a Block), "ar" (after the launcher); Made.WORD = the work word "Block was pressed"
local F = require("lib.seph_fix")
local BossGen = require("kh2sora.core.bossgen")
local W = F.W
local ACTS, NAME = W + 8192, { flash = W + 480, rc = W + 484, air = W + 488 }
local WORD, REC, PL = 72, 76, 96 -- his word, his object record (+4 = 80), a record for "the player"

local code
local function add(...) for _, c in ipairs({ ... }) do code[#code + 1] = c end end
local function player() add({ "syscall", 1, 3 }, { "pop.sp", 68 }) end -- (its record at sp + 64)
-- auto: he begins the Flash himself after so many frames
local function made(auto)
	local init = { { "push.d.wp", 4 }, { "pop.wp", REC + 4 }, { "push", 0x6C66 }, { "pop.wp", 480 }, { "push", 0x6372 }, { "pop.wp", 484 }, { "push", 0x7261 }, { "pop.wp", 488 }, { "push", ACTS }, { "syscall", 1, 5 }, { "push.wp", REC }, { "push", ACTS }, { "syscall", 1, 7 } }
	for _, a in ipairs({ "flash", "rc", "air" }) do
		for _, c in ipairs({ { "push", ACTS }, { "push", NAME[a] }, { "push", 200 }, { "push", a }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 6 } }) do init[#init + 1] = c end
	end
	code = {}
	-- REACTION: his word on, a watcher that takes it away again when the capture is over, capture 252
	add("react", { "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 }, { "push", 1 }, { "pop.wp", WORD }, { "push.wp", REC }, { "push.d.sp", 8 }, { "push", 252 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "drop" },
		{ "push", "watch" }, { "push.wp", REC }, { "syscall", 2, 20 }, { "drop" }, { "push.d.sp", 8 }, { "push.d.pop", 4 }, { "push", 0 }, { "push.s", 0 }, { "syscall", 1, 13 }, { "ret" })
	add("watch", { "drop" }); player(); add({ "push.sp", 64 }, { "syscall", 1, 238 }, { "pop.sp", 4 }, "w1"); player()
	add({ "push.sp", 64 }, { "syscall", 1, 238 }, { "push.d.sp", 4 }, { "sub" }, { "bnez", "w2" }, { "halt" }, { "b", "w1" }, "w2", { "push", 0 }, { "pop.wp", WORD }, { "ret" })
	-- HIT: 1353 -> his word on: the act "rc"; off: capture 254, the camera on him, a hook, thread "blows". 1145: the act "air"
	add("hit", { "pop.sp", 0 }, { "pop.sp", 4 }, { "push.d.sp", 0 }, { "syscall", 2, 25 }, { "push", 1145 }, { "sub" }, { "bnez", "h1" }, { "push.wp", REC }, { "push", NAME.air }, { "syscall", 1, 8 }, { "ret" },
		"h1", { "push.d.sp", 0 }, { "syscall", 2, 25 }, { "push", 1353 }, { "sub" }, { "bnez", "h9" }, { "push.d.wp", WORD }, { "beqz", "h2" }, { "push.wp", REC }, { "push", NAME.rc }, { "syscall", 1, 8 }, { "ret" },
		"h2", { "push.d.sp", 4 }, { "syscall", 1, 225 }, { "bnez", "h9" }, { "push.wp", REC }, { "push.d.sp", 4 }, { "push", 254 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 92 }, { "push.wp", REC }, { "syscall", 1, 207 },
		{ "push.d.sp", 4 }, { "push", "hook" }, { "push", 0 }, { "syscall", 1, 112 }, { "push", "blows" }, { "push.wp", REC }, { "syscall", 2, 20 }, { "drop" }, "h9", { "ret" })
	add("hook", { "drop" }, { "push.s", 1 }, { "syscall", 0, 31 }, { "halt" }, { "push.s", 1 }, { "syscall", 0, 32 }); player(); add({ "push.sp", 64 }, { "syscall", 1, 238 }, { "pop.sp", 4 }, "k1"); player()
	add({ "push.sp", 64 }, { "syscall", 1, 238 }, { "push.d.sp", 4 }, { "sub" }, { "bnez", "k2" }, { "halt" }, { "b", "k1" }, "k2"); player(); add({ "push.sp", 64 }, { "syscall", 1, 95 }, { "ret" })
	-- blows of 1354 on "the player", from 30 frames on, 50 long
	add("blows", { "drop" }, { "push.wp", REC }, { "push", 1354 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.sp", 0 }, { "push.d.sp", 0 }, { "push.s", 100 }, { "push.s", 0 }, { "syscall", 2, 11 },
		{ "push", 30 }, { "pop.sp", 12 }, "s1", { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", "s1" }, { "push", 50 }, { "pop.sp", 12 }, "s2"); player()
	add({ "push.d.sp", 0 }, { "push.sp", 64 }, { "syscall", 1, 147 }, { "syscall", 2, 12 }, { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", "s2" }, { "push.d.sp", 0 }, { "syscall", 2, 13 }, { "ret" })
	add("flash", { "drop" }, { "push.d.wp", 4 }, { "push", 204 }, { "push.s", 0 }, { "syscall", 1, 11 }, "f1", { "syscall", 1, 3 }, { "drop" }, { "halt" }, { "b", "f1" })
	add("rc", { "drop" }, { "push.s", 1 }, { "syscall", 0, 31 }); player(); add({ "push.wp", REC }, { "push.sp", 64 }, { "push", 253 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "drop" }, { "push.wp", REC }, { "syscall", 1, 207 }, { "halt" }, { "push.s", 1 }, { "syscall", 0, 32 })
	player(); add({ "push.d.sp", 68 }, { "push", 0 }, { "push.s", 0 }, { "syscall", 1, 13 }, "r1"); player(); add({ "push.d.sp", 68 }, { "pop.wp", 88 }, { "halt" }, { "b", "r1" })
	add("air", { "drop" }, "i1"); player(); add({ "push.d.sp", 68 }, { "pop.wp", 88 }, { "halt" }, { "b", "i1" })
	local main = {}
	if auto then main = { { "push", auto }, { "pop.sp", 12 }, "m1", { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", "m1" }, { "push.wp", REC }, { "push", NAME.flash }, { "syscall", 1, 8 } } end
	return F.def(main, { init = init, more = code, triggers = { [11] = "react", [15] = "hit" }, edit = function(d)
		for id, r in pairs({ [1353] = { power = 100, react = 0, interval = 0, cgroup = 23, type = 1 }, [1354] = { power = 25, react = 4, interval = 4, cgroup = 23, type = 0 }, [1145] = { power = 25, react = 4, interval = 0, cgroup = 19, type = 0 } }) do
			r.flags, r.refself, r.sub, r.subs = 0, 2, 0, {}; d.tables.atkp[id] = r
		end
		d.tables.cmd[664] = { flags = 47383, require = 0 }
		d.reactions = { { group = 3, cmd = 664, shape = 3, bone = 16384, x = 0, y = 0, z = 0, ph = 170, r = 3000, h = 3000 } }
		local ball = { kind = 3, at = { 0, 100, 0 }, r = 500 }
		d.motions[204] = { len = 188, loop_top = 188, rg = { { 4, 19, 49, { 3 } } }, hits = { { atkp = 1353, group = 2, start = 49, stop = 57, shapes = { ball } } } }
		d.motions[202] = { len = 60, loop_top = 60, hits = { { atkp = 1145, group = 2, start = 20, stop = 30, shapes = { ball } } } }
		d.captures = { [252] = { len = 84, loop_top = 12, rg = { { 27, 0, -1, {} } } }, [253] = { len = 80, loop_top = 80, rg = { { 27, 0, -1, {} } }, key = { guard = { { start = 0, stop = -1, shapes = { { kind = 3, at = { 0, 100, 40 }, r = 30 } } } } } }, [254] = { len = 72, loop_top = 32, rg = { { 3, 0, -1, {} } } } }
		d.own_words, d.rc_all, d.blocked, d.held_met = BossGen.OWN_WORDS.sephiroth, BossGen.RC_ALL.sephiroth, BossGen.BLOCKED.sephiroth, true
		d.max_ctx = 160
	end })
end

return { def = made, WORD = WORD }
