-- Tests for core/padgate.lua (HUD H4 task 17): while the ability screen is open the game sees an idle pad; a button that is
-- down when it closes stays out until it is released (Gate.release, from the source that is really held).
local check = require("lib.check")
local Gate = require("kh2sora.core.padgate")

check.run("test_padgate", function()
	local g = Gate.new()
	local pad = { lx = 1, ly = 0.5, rx = 0.2, ry = 0, l2 = 1, r2 = 1, buttons = 0x3 }
	check.eq(Gate.pad(g, pad), pad, "never opened: the very same table (main)"); check.eq(Gate.pad(g, nil), nil, "no pad")
	Gate.open(g)
	local p = Gate.pad(g, pad); check.eq(p.buttons, 0, "open: no buttons"); check.eq(p.lx, 0, "no stick"); check.eq(p.r2, 0, "no trigger"); check.eq(pad.lx, 1, "the real one is not touched")
	Gate.close(g, 0x3)
	check.eq(Gate.pad(g, pad).buttons, 0, "held at the close"); check.eq(Gate.pad(g, pad).lx, 1, "the stick is back")
	local idle = { buttons = 0 }; Gate.pad(g, idle); check.eq(Gate.held(g, 0x3), 0, "an idle real pad beside live input does not let go")
	pad.buttons = 0x7; check.eq(Gate.pad(g, pad).buttons, 0x4, "a new one passes"); pad.buttons = 0x2; Gate.release(g, 0x2); check.eq(Gate.pad(g, pad).buttons, 0, "the other still held")
	pad.buttons = 0x1; check.eq(Gate.pad(g, pad).buttons, 0x1, "pressed again"); pad.buttons = 0; Gate.release(g, 0); check.eq(Gate.pad(g, pad), pad, "all let go: main again")
end)
check.run("test_padgate_live", function()
	local g = Gate.new()
	check.eq(Gate.press(g, 0x9), 0x9, "passes"); Gate.open(g); check.eq(Gate.press(g, 0x9), 0, "open"); Gate.close(g, 0x1); check.eq(Gate.press(g, 0x9), 0x8, "held ones out")
end)
