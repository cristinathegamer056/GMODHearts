-- "Become Sora" is remembered (user 2026-12-16): core/remember.lua
local check = require("lib.check")
local R = require("kh2sora.core.remember")
local function go(st, list)
	local out = {}
	for _, c in ipairs(list) do out[#out + 1] = R.step(st, c[1], c[2], c[3]) or "-" end
	return table.concat(out, " ")
end
check.run("remember_next_game", function()
	check.eq(go(R.new(false), { { false, true, 1 }, { false, true, 2 }, { true, true, 3 }, { true, true, 4 } }), "- - save1 -")
	check.eq(go(R.new(true), { { false, true, 1 }, { true, true, 2 }, { true, true, 3 } }), "become - -", "the next game: on by itself, once")
	check.eq(go(R.new(true), { { true, true, 1 }, { true, true, 2 } }), "- -", "already Sora")
end)
check.run("remember_switched_off", function()
	check.eq(go(R.new(true), { { true, true, 1 }, { false, true, 2 }, { false, true, 3 }, { false, true, 4.1 }, { false, true, 9 } }), "- - - save0 -")
end)
check.run("remember_no_switch", function()
	check.eq(go(R.new(true), { { true, true, 1 }, { false, false, 2 }, { false, false, 9 }, { false, true, 10 }, { true, true, 11 } }), "- - - - -", "a death")
	check.eq(go(R.new(true), { { false, true, 1 }, { false, true, 5 }, { false, true, 50 } }), "become - -", "a server that refuses: still remembered")
end)
