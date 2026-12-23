-- core/soradown.lua: the times of KH2's game over event as it runs on real time (D-BOSS-80): the numbers of the file against the recordings
local check = require("lib.check")
local D = require("kh2sora.core.soradown")

check.run("the game's speed: 4 event frames, then a tenth, no way back to normal speed", function()
	check.eq(D.scale(0), 1); check.eq(D.scale(7.9), 1); check.eq(D.scale(8), 0.1); check.eq(D.scale(400), 0.1)
	check.eq(D.game(-3), 0); check.eq(D.game(8), 8); check.near(D.game(18), 9, 1e-9)
	local sum = 0
	for g = 0, 251 do sum = sum + D.scale(g) end
	check.near(D.game(252), sum, 1e-6)
end)

check.run("the white: from 2.2 s in 100 GFR (PUBLIC, five deaths), he dies under it, KH2's screen comes at 4.2 s", function()
	check.eq(D.WHITE.full - D.WHITE.from, 100, "DATA: the event's fade")
	check.eq(D.WHITE.from / 60, 2.2)
	check.eq(D.DIE > D.WHITE.full and D.DIE < D.END, true)
	check.near(D.END / 60, 4.2, 1e-9)
	-- the file's frame 11 on the slowed clock: later than the recordings by a few GFR only (the turn from 1 to 0.1 takes a moment there)
	check.eq(math.abs((8 + (11 - 4) * 2 / 0.1) - D.WHITE.from) <= 18, true)
end)

check.run("a hit that takes the last HP", function()
	check.eq(D.deadly(9, 10), false); check.eq(D.deadly(10, 10), true); check.eq(D.deadly(40, 1), true); check.eq(D.deadly(0, 1), false)
end)

check.run("he wants to go on: a press made from the full white on, not one still held from before", function()
	local m = {}
	check.eq(D.press(m, true, 0), false); check.eq(D.press(m, true, 90), false, "still held")
	check.eq(D.press(m, true, 233), false, "still held")
	check.eq(D.press(m, false, 234), false); check.eq(D.press(m, true, 235), true)
	m = {}
	check.eq(D.press(m, false, 0), false); check.eq(D.press(m, true, 231), false, "not yet all white")
	check.eq(D.press(m, true, 233), false, "let go first"); check.eq(D.press(m, false, 234), false); check.eq(D.press(m, true, 235), true)
	check.eq(D.WAIT, D.WHITE.full); check.eq(D.WAIT < D.DIE, true)
end)

check.run("his boss in the slow part: which of his frames ends when, and where he is in between", function()
	check.eq(D.frames(8), 8); check.eq(D.frames(9), 9, "begun"); check.eq(D.frames(18), 9); check.eq(D.frames(19), 10)
	check.eq(D.at(5), 5); check.eq(D.at(8), 8); check.eq(D.at(9), 18); check.eq(D.at(10), 28)
	check.eq(D.part(8), 1); check.near(D.part(9), 0.1, 1e-9); check.near(D.part(13), 0.5, 1e-9); check.eq(D.part(18), 1)
end)
