-- Tests for core/enginepad.lua: the pad as Garry's Mod itself reads it (no kh2pad module: Steam Deck, Linux), turned into
-- the table the module gives.
local check = require("lib.check")
local EP = require("kh2sora.core.enginepad")

local BTN = { CROSS = 0x1, CIRCLE = 0x2, SQUARE = 0x4, TRIANGLE = 0x8, L1 = 0x10, R1 = 0x20, L3 = 0x40, R3 = 0x80, OPTIONS = 0x100, CREATE = 0x200,
	UP = 0x1000, DOWN = 0x2000, LEFT = 0x4000, RIGHT = 0x8000 }
local function axes(t) return function(i) return t[i] or 0 end end
local function down(...)
	local on = {}
	for _, c in ipairs({ ... }) do on[c] = true end
	return function(c) return on[c] == true end
end
local function read(ax, dn, linux) return EP.sample(axes(ax), dn or down(), linux or false) end

check.run("every button of the pad has the module's bit, on Windows", function()
	for code, name in pairs({ [114] = "CROSS", [115] = "CIRCLE", [116] = "SQUARE", [117] = "TRIANGLE", [118] = "L1", [119] = "R1", [120] = "CREATE",
		[122] = "L3", [123] = "R3", [146] = "UP", [147] = "RIGHT", [148] = "DOWN", [149] = "LEFT" }) do
		check.eq(read({}, down(code)).buttons, BTN[name], name)
	end
	check.eq(read({}, down(114, 119, 146)).buttons, 0x1 + 0x20 + 0x1000, "three at once")
	check.eq(read({}, down(124, 145, 150, 153, 161, 13, 107)).buttons, 0, "codes we do not know, the sticks' own keys, a key and the mouse: nothing")
end)

check.run("Linux: the two stick clicks the other way round, the rest the same", function()
	check.eq(read({}, down(122), true).buttons, BTN.R3); check.eq(read({}, down(123), true).buttons, BTN.L3)
	check.eq(read({}, down(114, 147), true).buttons, BTN.CROSS + BTN.RIGHT)
end)

check.run("Linux: which of the two axes is left / right is learnt from the game's own stick keys, whatever the header says", function()
	local st = EP.new()
	check.eq(EP.flat(st, axes({}), down(), true), 7, "until then Valve's header"); check.eq(EP.flat(st, axes({}), down(), false), 8, "Windows: seen live")
	local function five(s, ax, dn, n) local v for _ = 1, n or 5 do v = EP.flat(s, axes(ax), dn, true) end return v end
	check.eq(five(st, { [7] = 32767 }, down(156)), 7); check.eq(five(st, { [8] = -30000 }, down(157), 4), 7, "four pictures are not enough"); check.eq(five(st, { [8] = -30000 }, down(157), 1), 8, "S2_LEFT while 8 is out, the fifth: 8 it is")
	local s2 = EP.new(); five(s2, { [8] = 30000 }, down(156), 4); five(s2, { [7] = 30000 }, down(156), 1); check.eq(five(s2, { [8] = 30000 }, down(156), 4), 7, "in a row: another answer begins anew")
	s2 = EP.new(); five(s2, { [8] = 30000 }, down(156), 4); five(s2, {}, down(), 1); check.eq(five(s2, { [8] = 30000 }, down(156), 4), 7, "so does a picture without one"); check.eq(EP.flat_now(s2, true), 7, "asking learns nothing"); check.eq(EP.flat_now(st, true), 8); check.eq(EP.flat_now(st, false), 8)
	check.eq(EP.flat(st, axes({}), down(), true), 8, "and stays")
	check.eq(EP.flat(st, axes({ [7] = 30000, [8] = 30000 }), down(156, 158), true), 8, "both ways at once says nothing"); check.eq(EP.flat(st, axes({ [7] = 32767 }), down(158), true), 8, "7 out with S2_DOWN: so 8 is left / right")
	check.eq(five(EP.new(), { [7] = 32767 }, down(158)), 8)
	check.eq(EP.flat(EP.new(), axes({ [7] = 32767 }), down(156), false), 8, "never on Windows")
	check.eq(EP.sample(axes({ [8] = 32767 }), down(), true, 8).rx, 1); check.eq(EP.sample(axes({ [7] = 32767 }), down(), true, 8).ry, -1)
end)

check.run("the triggers are on or off", function()
	local s = read({}, down(154)); check.eq(s.l2, 1); check.eq(s.r2, 0); check.eq(s.buttons, 0, "no bit, as the module")
	s = read({}, down(155)); check.eq(s.l2, 0); check.eq(s.r2, 1)
end)

check.run("the sticks: -1..1, up is +1, the right one's axes by system", function()
	local s = read({ [4] = 32767, [5] = -32768, [7] = 32767, [8] = -32768 })
	check.eq(s.lx, 1); check.eq(s.ly, 1, "up"); check.eq(s.ry, -1, "Windows: 7 = up / down"); check.eq(s.rx, -1, "8 = left / right")
	s = read({ [7] = 32767, [8] = -32768 }, nil, true)
	check.eq(s.rx, 1, "Linux: 7 = left / right"); check.eq(s.ry, 1, "8 = up / down")
	-- live, 2026-12-26: the pad at 0.5 gave 0.342 left and 0.320 right: on Windows the engine takes XInput's dead zones off and stretches the rest
	s = read({ [4] = 11220, [5] = -11220, [7] = -10470, [8] = 10470 })
	for _, k in ipairs({ "lx", "ly", "rx", "ry" }) do check.near(s[k], 0.5, 0.002, "half a tilt is half, as with the module: " .. k) end
	check.near(read({ [4] = -11220 }).lx, -0.5, 0.002); check.near(read({ [4] = 16384 }, nil, true).lx, 0.5, 0.001, "Linux: as it comes")
end)

check.run("a stick at rest is nothing, and so is a value that is none", function()
	local s = read({ [4] = 2000, [5] = -2500, [7] = 900, [8] = 2600 }, nil, true)
	check.eq(s.lx, 0); check.eq(s.ly, 0); check.eq(s.rx, 0); check.eq(s.ry, 0)
	for _, v in ipairs({ 0 / 0, "x", false }) do check.eq(EP.sample(function() return v end, down(), false).lx, 0) end
	check.eq(read({}).lx, 0); check.near(read({ [4] = 1 }).lx, 0.24, 0.001, "Windows: at once behind XInput's dead zone")
	check.eq(EP.sample(function() return nil end, down(), false).ry, 0)
	check.eq(read({ [4] = 99999 }).lx, 1, "never over 1"); check.eq(read({ [4] = 1 / 0 }).lx, 1)
end)

check.run("START is always Garry's Mod's menu: the engine opens and closes it itself, whatever is bound (seen live)", function()
	check.eq(read({}, down(121, 114)).buttons, BTN.CROSS); check.eq(read({}, down(121)).buttons, 0); check.eq(read({}, down(121), true).buttons, 0)
end)

check.run("which pads count: an Xbox-type one; on Linux what the game reads at all; anything else is left alone", function()
	local function ok(found, linux) return (EP.trust(EP.new(), found, linux)) end
	check.eq(ok("1", false), true); check.eq(ok("0", false), false, "a wheel or an old joystick on Windows"); check.eq(ok(nil, false), false)
	check.eq(ok("0", true), true); check.eq(ok(nil, true), true); check.eq(ok("1", true), true)
	local st = EP.new()
	EP.trust(st, "1", true); check.eq((EP.trust(st, "0", true)), false, "it was there and went away"); check.eq((EP.trust(st, "1", true)), true, "back")
	for _, c in ipairs({ { "0", false }, { nil, false }, { "1", false } }) do check.eq(type(select(2, EP.trust(EP.new(), c[1], c[2]))), "string", "a reason for the log") end
end)

local function samp(b, lx) return { lx = lx or 0, ly = 0, rx = 0, ry = 0, l2 = 0, r2 = 0, buttons = b or 0 } end
check.run("no pad until one has been touched: a keyboard player's game stays as it was", function()
	local st = EP.new()
	check.eq(EP.step(st, samp(0), false), nil); check.eq(EP.step(st, samp(0, 0.3), false), nil, "a worn stick is no touch")
	check.eq(EP.step(st, samp(0x1), false).buttons, 0x1, "the first press counts"); check.eq(EP.step(st, samp(0), false).buttons, 0, "then it is there, idle")
	st = EP.new(); check.eq(EP.step(st, samp(0, -0.9), false).lx, -0.9, "a stick")
	st = EP.new(); local s = samp(0); s.r2 = 1; check.eq(EP.step(st, s, false).r2, 1, "a trigger")
end)

check.run("a device the game does not call an Xbox pad (Linux) counts from its first real button on, never from an axis", function()
	local st = EP.new()
	check.eq(EP.step(st, samp(0, 1), false, true), nil, "a throttle at its end"); local s = samp(0, 1); s.r2 = 1; check.eq(EP.step(st, s, false, true), nil, "nor a trigger: they rest pressed on some")
	for _, b in ipairs({ 0x40, 0x80, 0x100, 0x200 }) do check.eq(EP.step(st, samp(b, 1), false, true), nil, "nor " .. b) end
	for _, b in ipairs({ 0x1, 0x2, 0x4, 0x8, 0x10, 0x20, 0x1000, 0x2000, 0x4000, 0x8000 }) do
		st = EP.new(); check.eq(EP.step(st, samp(b), false, true).buttons, b); check.eq(EP.step(st, samp(0, 1), false, true).lx, 1, "then its sticks too")
	end
	check.eq(select(3, EP.trust(EP.new(), "1", true)), false); check.eq(select(3, EP.trust(EP.new(), "0", true)), true, "unsure"); check.eq(select(3, EP.trust(EP.new(), nil, true)), true)
end)

check.run("gone: no pad, and it has to be touched again", function()
	local st = EP.new()
	EP.step(st, samp(0x1), false); EP.lost(st)
	check.eq(EP.step(st, samp(0), false), nil)
end)

check.run("Garry's Mod's menu or another window in front: idle, and what is held then waits until it is let go", function()
	local st = EP.new()
	EP.step(st, samp(0x1), false)
	local s = samp(0x3, 1); s.r2 = 1
	local p = EP.step(st, s, true)
	check.eq(p.buttons, 0); check.eq(p.lx, 0); check.eq(p.r2, 0)
	p = EP.step(st, s, false)
	check.eq(p.buttons, 0, "the A that chose in the menu is no jump"); check.eq(p.r2, 0, "nor a trigger"); check.eq(p.lx, 1, "a stick is at once")
	check.eq(EP.step(st, samp(0x2), false).buttons, 0); check.eq(EP.step(st, samp(0x3), false).buttons, 0x1, "let go and pressed again")
	s = samp(0); EP.step(st, s, false); s = samp(0x2); s.r2 = 1; p = EP.step(st, s, false); check.eq(p.buttons, 2); check.eq(p.r2, 1)
end)

check.run("a menu open before the first touch: still no pad", function()
	local st = EP.new()
	check.eq(EP.step(st, samp(0x1), true), nil); check.eq(EP.step(st, samp(0x1), false).buttons, 0, "held since the menu")
end)

check.run("L1 held + View pressed = the settings, once; both are hidden until each is let go", function()
	local L1, VIEW, A = 0x10, 0x200, 0x1
	local function on() local st = EP.new(); EP.step(st, samp(L1), false); return st end
	local st = on()
	local p, set = EP.step(st, samp(L1 + VIEW), false); check.eq(set, true); check.eq(p.buttons, 0, "no spell list, no item menu")
	p, set = EP.step(st, samp(L1 + VIEW + A), false); check.eq(set, false, "once"); check.eq(p.buttons, A, "another button is what it was")
	p, set = EP.step(st, samp(VIEW), false); check.eq(p.buttons, 0, "L1 let go first: still no item menu"); check.eq(set, false)
	check.eq(EP.step(st, samp(0), false).buttons, 0); p, set = EP.step(st, samp(VIEW), false); check.eq(p.buttons, VIEW, "View alone: the item menu"); check.eq(set, false)
	p, set = EP.step(st, samp(VIEW + L1), false); check.eq(p.buttons, VIEW + L1, "L1 after it changes nothing"); check.eq(set, false)
	st = on(); EP.step(st, samp(L1 + VIEW), false); p = EP.step(st, samp(L1), false); check.eq(p.buttons, 0, "View let go first: the list stays away"); p, set = EP.step(st, samp(L1 + VIEW), false); check.eq(set, true, "pressed again"); check.eq(p.buttons, 0)
	st = on(); p, set = EP.step(st, samp(L1 + VIEW), true); check.eq(set, false, "in Garry's Mod's menu: nothing"); p, set = EP.step(st, samp(L1 + VIEW), false); check.eq(set, false, "nor when that closes"); check.eq(p.buttons, 0)
	p, set = EP.step(EP.new(), samp(L1 + VIEW), false); check.eq(set, true, "both in one picture")
end)

check.run("whose binds are taken: the pad's, not START, not a key's or the mouse's", function()
	for _, c in ipairs({ 114, 120, 122, 145, 146, 149, 150, 155, 161 }) do check.eq(EP.takes(c), true, c) end
	for _, c in ipairs({ 121, 113, 107, 162, 33, 0, -1 }) do check.eq(EP.takes(c), false, c) end
	check.eq(EP.takes(nil), false)
	check.eq(EP.is_pad(121), true); check.eq(EP.is_pad(33), false); check.eq(EP.is_pad(nil), false)
end)

check.run("the view after the mouse alone (Garry's Mod's own rule), without the stick's turn", function()
	local p, y = EP.mouse_view(10, 50, 100, -20, 0.022, 0.022)
	check.near(p, 9.56, 1e-6); check.near(y, 47.8, 1e-6)
	check.eq((EP.mouse_view(88, 0, 0, 1000, 0.022, 0.022)), 89, "not past straight down"); check.eq((EP.mouse_view(-88, 0, 0, -1000, 0.022, 0.022)), -89)
end)

check.run("one line a player can send us", function()
	local l = EP.raw_line(axes({ [4] = 12, [8] = -32768 }), down(114, 155), function(c) return c == 114 and "A_BUTTON" or nil end, function(c) return c == 155 and "+attack" or nil end)
	check.eq(l, "axes=12,0,0,0,-32768,0 down=114/A_BUTTON/-,155/?/+attack")
	check.eq(EP.raw_line(axes({}), down(), tostring, tostring), "axes=0,0,0,0,0,0 down=none")
	check.eq(EP.raw_line(function() return nil end, down(), tostring, tostring), "axes=?,?,?,?,?,? down=none")
end)
