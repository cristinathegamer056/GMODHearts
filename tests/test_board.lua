-- core/board.lua: the numbers and names on which the skateboard's parts agree (our notes). Its rules: tests/test_board_rules.lua (to come).
local check = require("lib.check")
local Board = require("kh2sora.core.board")
local Pack = require("kh2sora.core.loco_pack")
local Costume = require("kh2sora.core.costume")
local Params = require("kh2sora.core.params")

check.run("every mode has its motion, every motion its mode, and no name is on foot already", function()
	local n, ids = 0, {}
	for i, m in ipairs(Board.MODES) do
		local r = Board.MOTION[m]
		check.eq(r ~= nil, true, m)
		check.eq(ids[r.id], nil, m .. ": a number twice") ids[r.id] = true
		check.eq(r.loop == nil or r.loop < r.frames, true, m) check.eq(r.free < r.frames, true, m)
		check.eq(r.at == "ground" or r.at == "air" or r.at == "rail", true, m)
		check.eq(Board.is(m), true)
		-- either not there yet, or all of them in this order
		local first = Pack.mode_id(Board.MODES[1])
		check.eq(Pack.mode_id(m), first == 0 and 0 or first + i - 1, m .. " in loco_pack.lua")
	end
	for m in pairs(Board.MOTION) do n = n + 1 check.eq(m:match("^board_%l+$"), m) end
	check.eq(n, #Board.MODES)
	for _, m in ipairs({ "idle", "run", "jump", "glide", "leap", "flinch" }) do check.eq(Board.is(m), false, m) end
end)

check.run("KH2's own words about it: 12 m/s, 14.4 on a rail, half the speed after 1.5 s, 0.72 s up", function()
	check.near(Board.FAST.speed * 60, 1200, 1e-9) check.near(Board.RAIL.speed * 60, 1440, 1e-9)
	check.near(math.log(0.5) / math.log(Board.ROLL) * 2 / 60, 1.5, 0.05)
	check.near(math.sqrt(2 * Board.JUMP / Params.gravity.value) / 60, 0.72, 0.01)
	check.near(math.deg(Board.FAST.turn), 7.5, 1e-3) check.near(math.deg(Board.PUSH.turn), 6, 1e-3) check.near(math.deg(Board.BRAKE_AT), 20, 1e-3)
end)

check.run("menus: three commands each, their motions fit the place", function()
	for at, rows in pairs(Board.MENU) do
		check.eq(#rows, 3, at)
		for i, b in ipairs({ "attack", "jump", "square" }) do check.eq(rows[i][1], b, at) end
		for _, r in ipairs(rows) do check.eq(r[3] == nil or Board.MOTION[r[3]] ~= nil, true, r[2]) end
	end
	for m in pairs(Board.LIFT) do check.eq(Board.MOTION[m].at, "air") end
end)

check.run("decks: eight, by costume until one chooses; what the build lacks = Twilight Town's", function()
	check.eq(#Board.DECKS, 8)
	check.eq(Board.deck("auto", "none", false), "sora") check.eq(Board.deck("auto", "none", true), "roxas")
	for key in pairs(Board.WEAR) do check.eq(Costume.clean(key), key) end
	check.eq(Board.deck("auto", "tr", false), "tr") check.eq(Board.deck("auto", "wi", false), "wi") check.eq(Board.deck("auto", "xm", false), "nm")
	check.eq(Board.deck("ca", "tr", false), "ca") check.eq(Board.deck("nonsense", "tr", false), "tr") check.eq(Board.deck(nil, nil, nil), "sora")
	check.eq(Board.deck("ca", "none", false, function(k) return k ~= "ca" end), "sora")
	check.eq(Board.SKIN.sora, 0) check.eq(Board.SKIN.tr, 7)
end)

check.run("fades: only those the models have", function()
	local ok = { [0] = true, [4] = true, [8] = true, [16] = true }
	for _, a in ipairs(Board.MODES) do for _, b in ipairs(Board.MODES) do check.eq(ok[Board.blend(a, b)], true, a .. " " .. b) end end
	check.eq(Board.blend("run", "board_idle"), 0) check.eq(Board.blend("board_push", "board_roll"), 4) check.eq(Board.blend("board_roll", "board_leana"), 16)
	check.eq(Board.blend("board_roll", "board_jump"), 0) check.eq(Board.blend("board_jump", "board_fall"), 8) check.eq(Board.blend("board_roll", "board_idle"), 8)
	check.eq(Board.blend("board_grind", "board_stand"), 8) check.eq(Board.blend("board_land", "board_roll"), 16)
end)

check.run("Hop On: his feet d from the board's middle, z over its ground (u): KH2's two eggs touch", function()
	local function far(z, slack) local lo, hi = 0, 100 for _ = 1, 40 do local m = (lo + hi) / 2 if Board.hop(m, z, slack) then lo = m else hi = m end end return lo end
	check.near(far(0), 32.7, 0.05, "on the same ground") check.near(far(45 / 2.54), 25.6, 0.05, "45 cm higher") check.near(far(0, 10), 42.7, 0.05, "his own way since he pressed")
	check.eq(far(33), 0, "over it") check.eq(Board.hop(0, 32.3) ~= nil, true) check.eq(Board.hop(0, 32.6), nil) check.eq(Board.hop(0, -50.1) ~= nil, true) check.eq(Board.hop(0, -50.4), nil)
	check.eq(Board.hop(5, 0) < Board.hop(6, 0), true, "how near, to choose between several") check.eq(Board.REACH, nil)
end)
