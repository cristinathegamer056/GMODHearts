-- core/shortcut.lua (magic task 9): L1 + a face button = a spell shortcut, and what the rest of the input no longer sees.
local check = require("lib.check")
local S = require("kh2sora.core.shortcut")
local L1, X, O, SQ, TRI, UP = 0x10, 1, 2, 4, 8, 0x1000

local function st(o)
	local s = { l1 = true, fresh = true, keyblade = true, feature = true }
	for k, v in pairs(o) do s[k] = v end
	return s
end
local function eq(o, slot, consumed, what)
	local a, b = S.route(st(o))
	check.eq(a, slot, what); check.eq(b, consumed, what .. " consumed")
end

check.run("shortcut_routing", function()
	eq({ face = "tri" }, 1, true, "triangle"); eq({ face = "sq" }, 2, true, "square")
	eq({ face = "x" }, 3, true, "cross"); eq({ face = "o" }, 4, true, "circle")
	eq({ face = "x", l1 = false }, nil, false, "x alone")
	eq({ face = "sq", gun_out = true, keyblade = false }, nil, false, "a gun out: L1 reloads")
	eq({ face = "sq", gun_out = true }, nil, false, "gun_out alone"); eq({ face = "sq", keyblade = false }, nil, false, "no Keyblade")
	eq({ face = "tri", picker_open = true }, nil, false, "stage 1's picker has the buttons")
	eq({ face = "tri", duel_top = true }, 1, true, "over a duel slot")
	eq({ face = "tri", feature = false }, nil, false, "feature 0"); eq({ face = "x", fresh = false }, nil, false, "held before")
	eq({}, nil, false, "no button")
end)

check.run("shortcut_step", function()
	local L, slot, strip = S.new(), nil, nil
	local on = st({})
	slot, strip = S.step(L, L1, 0, on, true); check.eq(slot, nil); check.eq(strip, 0)
	slot, strip = S.step(L, L1 + X, 0, on, false); check.eq(slot, nil, "a scratch command casts nothing"); check.eq(strip, X, "but hides it")
	slot, strip = S.step(L, L1 + X, 0, on, true); check.eq(slot, 3); check.eq(strip, X)
	slot, strip = S.step(L, L1 + X, 0, on, true); check.eq(slot, nil, "one press, one cast"); check.eq(strip, X)
	slot, strip = S.step(L, X, 0, on, true); check.eq(slot, nil); check.eq(strip, X, "L1 let go first: the jump stays hidden")
	slot, strip = S.step(L, 0, 0, on, true); check.eq(strip, 0)
	slot, strip = S.step(L, X, 0, on, true); check.eq(slot, nil); check.eq(strip, 0, "a jump again")
	slot, strip = S.step(L, X + L1, 0, on, true); check.eq(slot, nil); check.eq(strip, 0, "held before L1: goes on")
	slot, strip = S.step(L, X + L1 + O, 0, on, true); check.eq(slot, 4); check.eq(strip, O, "only the new one")
end)

check.run("shortcut_step: short live presses, two at once, other buttons", function()
	local L, on = S.new(), st({})
	local slot, strip = S.step(L, L1, TRI, on, true); check.eq(slot, 1); check.eq(strip, TRI)
	slot, strip = S.step(L, L1, 0, on, true); check.eq(slot, nil); check.eq(strip, 0, "it was never held")
	slot, strip = S.step(L, 0, L1 + SQ, on, true); check.eq(slot, 2, "L1 in the press file too"); check.eq(strip, SQ)
	slot, strip = S.step(L, L1 + TRI + O, 0, on, true); check.eq(slot, 1, "one a command"); check.eq(strip, TRI + O)
	slot, strip = S.step(L, L1 + UP + TRI + O, 0, on, true); check.eq(slot, nil); check.eq(strip, TRI + O, "the D-pad is not ours")
end)

check.run("shortcut_step: off", function()
	local L = S.new()
	for _, o in ipairs({ { feature = false }, { keyblade = false }, { picker_open = true } }) do
		local slot, strip = S.step(S.new(), L1 + X, X, st(o), true)
		check.eq(slot, nil); check.eq(strip, 0)
	end
	S.step(L, L1 + X, 0, st({}), true)
	local slot, strip = S.step(L, L1 + X, 0, st({ keyblade = false }), true)
	check.eq(slot, nil); check.eq(strip, X, "hidden until it is let go, also with the Keyblade put away")
	slot, strip = S.step(L, 0, 0, st({ keyblade = false }), true); check.eq(strip, 0)
	slot = S.step(L, X + L1, 0, st({ feature = false }), true)
	slot = S.step(L, X + L1, 0, st({}), true); check.eq(slot, nil, "held when it comes on: no press")
end)
