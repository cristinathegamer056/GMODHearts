local check = require("lib.check")
local F = require("kh2sora.core.face")
local blink = { { 0, 2, 2, 4 }, { 0, 6, 6, 5 }, { 1, 30, 240, 0 }, { 2, 0, 0, -3 } }
local B = { eyes = { dfl = 1, slot = { [0] = 0, [68] = 2 }, script = { { { 1, 2, 2, 0 }, { 2, 0, 0, -1 } }, blink, { { 0, 2, 2, 11 }, { 2, 0, 0, -1 } } } },
	mouth = { dfl = 0, slot = { [76] = 1 }, script = { { { 1, 2, 2, 0 }, { 3, 0, 0, 0 } }, { { 0, 2, 2, 7 }, { 2, 0, 0, -1 } } } },
	motion = { a300 = { { 0, 18, 76 }, { 0, 45, 68 } }, long = { { 5, -1, 68 } } } }
local function low(a) return a end
check.run("test_face_slots", function()
	local e, m = F.slots(B, "a300", 0); check.eq(e, 2); check.eq(m, 1)
	e, m = F.slots(B, "a300", 18); check.eq(e, 2); check.eq(m, 0, "its range is over: the default")
	e, m = F.slots(B, "a300", 45); check.eq(e, 1); check.eq(m, 0)
	check.eq(F.slots(B, "long", 4), 1); check.eq(F.slots(B, "long", 999), 2, "to the end"); check.eq(F.slots(B, "idle", 0), 1, "no rows: the blink")
end)
check.run("test_face_blink", function()
	local st, seen = {}, {}
	for i = 0, 45 do seen[i] = F.step(st, B.eyes, 1, i == 0 and 0 or 1, low) or "skin" end
	check.eq(seen[0], 4); check.eq(seen[1], 4); check.eq(seen[2], 5); check.eq(seen[7], 5); check.eq(seen[8], "skin"); check.eq(seen[37], "skin")
	check.eq(seen[38], 4, "again after 30"); check.eq(seen[40], 5)
end)
check.run("test_face_fixed_and_stop", function()
	local st = {}
	for _ = 1, 9 do check.eq(F.step(st, B.eyes, 2, 1.3, low), 11) end
	check.eq(F.step(st, B.eyes, 1, 1, low), 4, "another script starts at once")
	local m = {}
	for _ = 1, 9 do check.eq(F.step(m, B.mouth, 0, 5, low), nil) end
	check.eq(F.step({}, B.eyes, 99, 1, low), nil, "no such script")
end)
check.run("test_face_long_gap", function() -- a frame of 5 s: no endless loop, and it goes on
	local st = {}
	F.step(st, B.eyes, 1, 0, low); F.step(st, B.eyes, 1, 300, low)
	local n = 0
	for _ = 1, 200 do if F.step(st, B.eyes, 1, 1, low) then n = n + 1 end end
	check.eq(n > 5, true)
end)
