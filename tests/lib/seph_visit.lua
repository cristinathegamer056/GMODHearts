-- A made-up boss who chooses his next move as Sephiroth does (tests/test_bossvisit.lua, tests/test_sv_boss_seph.lua): our own script, no KH2 data. His main thread starts the act "fl", then
-- "md" whenever nothing runs; "md" chooses "bt"; the visit's act is "up".
--   Made.def({ fl = frames of the first act, none = without def.visit }) -> def    Made.SAW = the work word "the player" as the act that runs hears him, Made.REC = his object's record
local F = require("lib.seph_fix")
local W = F.W
local ACTS, REC, SAW = W + 8192, 76, 96 -- (his act table, his object record, "the player" as the act that runs hears it)
local NAMES = { md = 480, bt = 484, up = 488, fl = 492 }
-- md: a target search, then "bt"; bt and up: 40 frames, then over; fl (def.visit.pause) = what he does first, o.fl frames long. A hit starts "md" too
local function made(o)
	o = o or {}
	local init = { { "push.d.wp", 4 }, { "pop.wp", REC + 4 } }
	for n, at in pairs(NAMES) do init[#init + 1] = { "push", n:byte(1) + 256 * n:byte(2) }; init[#init + 1] = { "pop.wp", at } end
	for _, c in ipairs({ { "push", ACTS }, { "syscall", 1, 5 }, { "push.wp", REC }, { "push", ACTS }, { "syscall", 1, 7 } }) do init[#init + 1] = c end
	for _, n in ipairs({ "md", "bt", "up", "fl" }) do
		for _, c in ipairs({ { "push", ACTS }, { "push", W + NAMES[n] }, { "push", 100 }, { "push", n }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 6 } }) do init[#init + 1] = c end
	end
	local function start(n) return { "push.wp", REC }, { "push", W + NAMES[n] }, { "syscall", 1, 8 } end
	local code = {}
	local function add(...) for _, c in ipairs({ ... }) do code[#code + 1] = c end end
	local function lasts(n, frames)
		add(n, { "drop" }, { "push", frames }, { "pop.sp", 12 }, n .. "1", { "syscall", 1, 3 }, { "pop.wp", SAW }, { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", n .. "1" }, { "ret" })
	end
	add("md", { "drop" }, { "push.wp", REC }, { "syscall", 2, 23 }, { "push.wp", REC }, { "push", 2 }, { "syscall", 1, 121 }); add(start("bt")); add({ "ret" })
	lasts("bt", 40); lasts("up", 40); lasts("fl", o.fl or 1)
	add("hurt", { "drop" }); add(start("md")); add({ "ret" })
	local main = { start("fl") }
	for _, c in ipairs({ "m1", { "push.wp", REC }, { "syscall", 1, 10 }, { "bnez", "m2" } }) do main[#main + 1] = c end
	for _, c in ipairs({ start("md") }) do main[#main + 1] = c end
	for _, c in ipairs({ "m2", { "halt" }, { "b", "m1" } }) do main[#main + 1] = c end
	return F.def(main, { init = init, more = code, triggers = { [6] = "hurt" }, edit = function(d)
		d.captures = { [252] = { len = 9999, loop_top = 0, rg = {} } }
		if not o.none then d.visit = { act = "up", at = { md = true }, pause = { fl = true } } end
	end })
end

return { def = made, REC = REC, SAW = SAW }
