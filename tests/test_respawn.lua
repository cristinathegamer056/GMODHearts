-- Any controller button respawns a dead Sora (user 2026-12-16): core/respawn.lua
local check = require("lib.check")
local R = require("kh2sora.core.respawn")
local X, SQ = 1, 4

local function run(st, list) -- { dead, held, now }, ... -> "0101.."
	local out = {}
	for _, c in ipairs(list) do out[#out + 1] = R.step(st, c[1], c[2], c[3]) and "1" or "0" end
	return table.concat(out)
end

check.run("respawn_any_button", function()
	for _, b in ipairs({ X, SQ, 0x1000 }) do
		check.eq(run(R.new(), { { true, 0, 5 }, { true, 0, 6.2 }, { true, b, 6.3 }, { true, b, 6.4 }, { true, 0, 6.5 }, { true, 0, 6.6 } }), "001010",
			"new key presses until he lives (GMod reads a press, and refuses it for 2 s)")
	end
end)
check.run("respawn_gives_up", function()
	local st = R.new()
	check.eq(run(st, { { true, 0, 5 }, { true, X, 7 }, { true, 0, 7.1 }, { true, 0, 11 }, { true, 0, 11.1 }, { true, 0, 11.2 } }), "010100", "4 s: the dead may have to wait for a round")
	check.eq(run(st, { { true, X, 60 }, { true, 0, 60.1 }, { true, 0, 60.2 } }), "101", "a new press tries again")
end)
check.run("respawn_alive_nothing", function()
	local st = R.new()
	check.eq(run(st, { { true, 0, 5 }, { true, X, 7 }, { false, X, 7.1 }, { false, 0, 7.2 }, { false, X, 7.3 } }), "01000")
	check.eq(run(st, { { true, X, 9 }, { true, X, 11 } }), "00", "a button held since before the death is no press")
	check.eq(run(st, { { true, 0, 11.1 }, { true, X, 11.2 } }), "01", "let go and pressed again")
end)
check.run("respawn_not_while_mashing", function()
	check.eq(run(R.new(), { { true, 0, 5 }, { true, X, 5.2 }, { true, 0, 5.4 }, { true, 0, 7 } }), "0000", "the fight's last presses do not count")
	check.eq(run(R.new(), { { true, 0, 5 }, { true, X, 5.5 }, { true, X, 6.5 } }), "000", "nor one held on from then")
end)
check.run("respawn_beaten_by_a_boss", function() -- D-BOSS-80: counted from the full white (the caller's wait)
	local st, w = R.new(), 2.2
	check.eq(R.step(st, true, 0, 5, w), false); check.eq(R.step(st, true, X, 6.5, w), false); check.eq(R.step(st, true, X, 7.3, w), false, "held since before")
	check.eq(R.step(st, true, 0, 7.4, w), false); check.eq(R.step(st, true, X, 7.5, w), true)
end)
