-- KH2's Beginner / Standard / Proud / Critical on a hit (core/difficulty.lua; EXE)
local check = require("lib.check")
local D = require("kh2sora.core.difficulty")

check.run("the four in KH2's order; Standard leaves every number as it is", function()
	local n = {}
	for i, r in ipairs(D.LIST) do n[i] = r.label end
	check.eq(table.concat(n, " "), "Beginner Standard Proud Critical")
	check.eq(D.STANDARD, 1)
	for _, k in ipairs({ -3, 0, 1, 7, 12.5, 9999 }) do check.eq(D.on_player(k, 1), k); check.eq(D.on_enemy(k, 1), k) end
end)

check.run("an enemy's hit on a player: 50 / 100 / 200 / 400 %, a part counts as one more", function()
	local function at(k) local t = {} for d = 0, 3 do t[#t + 1] = D.on_player(k, d) end return table.concat(t, " ") end
	check.eq(at(10), "5 10 20 40"); check.eq(at(7), "4 7 14 28"); check.eq(at(1), "1 1 2 4"); check.eq(at(0), "0 0 0 0", "no damage stays none")
end)

check.run("a player's hit on an enemy: 150 / 100 / 100 / 125 %", function()
	local function at(k) local t = {} for d = 0, 3 do t[#t + 1] = D.on_enemy(k, d) end return table.concat(t, " ") end
	check.eq(at(10), "15 10 10 13"); check.eq(at(4), "6 4 4 5"); check.eq(at(1), "2 1 1 2")
end)

check.run("Critical is the hardest: as many hits as at the end of KH2's (200 % on 60 HP), here on Sora's 120", function()
	local function hits(hp, blow) return math.ceil(hp / blow) end
	for _, k in ipairs({ 2, 5, 8 }) do
		check.eq(hits(120, D.on_player(k, 3)), hits(60, 2 * k), "a blow of " .. k)
		check.eq(D.on_player(k, 3) > D.on_player(k, 2), true)
	end
end)

check.run("a setting that is none of the four is Standard", function()
	for _, v in ipairs({ -1, 4, 1.5, "x", "" }) do check.eq(D.clean(v), 1, tostring(v)) end
	check.eq(D.clean(nil), 1); check.eq(D.clean("3"), 3); check.eq(D.on_player(10, nil), 10)
end)
