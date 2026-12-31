-- core/bossfade.lua: the parts of a boss that his motions fade one by one. Made-up motions and numbers (no KH2 data).
local check = require("lib.check")
local F = require("kh2sora.core.bossfade")
local OUT, IN = F.OUT, F.IN
local rows = {
	a = { len = 60, loop_top = 60, ft = { { OUT, 30, { 2, 6 } }, { OUT, 40, { 3, 6 } } } },
	b = { len = 40, loop_top = 40, ft = { { IN, 0, { 3, 4 } }, { OUT, 20, { 3, 0 } } } },
	c = { len = 20, loop_top = 20, ft = { { IN, 0, { 1, 0 } }, { IN, 0, { 2, 0 } }, { IN, 0, { 3, 0 } } } },
	d = { len = 20, loop_top = 0, ft = {} },
}
local function rec(slot, from, f0, speed) return { slot = slot, from = from, f0 = f0 or 1, speed = speed or 1 } end
local function al(st, t) local l = {}; for i = 1, 3 do l[i] = ("%.2f"):format(F.alpha(st, i, t)) end return table.concat(l, " ") end

check.run("one by one, over as many frames as the trigger says, at any frame rate; what is out stays out over the next motions", function()
	for _, fps in ipairs({ 30, 60, 144 }) do
		local st = F.new(rows.a, 3)
		local r, b, d, c = rec("a", 10), rec("b", 11), rec("d", 12), rec("c", 13)
		local function draw(rc, row, from, to)
			local t = from
			while t <= to do F.step(st, rc, row, math.min(1 + (t - rc.from) * 60, row.len), t); t = t + 1 / fps end
		end
		draw(r, rows.a, 10, 10.45); check.eq(al(st, 10.45), "1.00 1.00 1.00", fps)
		draw(r, rows.a, 10.45, 10.60); check.eq(al(st, 10 + 32 / 60), "1.00 0.50 1.00", "the middle of the second's")
		draw(r, rows.a, 10.60, 10.99); check.eq(al(st, 10.99), "1.00 0.00 0.00")
		draw(b, rows.b, 11, 11.2); check.eq(al(st, 11.2), "1.00 0.00 1.00", "only the one that comes back")
		draw(b, rows.b, 11.2, 11.6); check.eq(al(st, 11.6), "1.00 0.00 0.00", "0 frames: at once")
		draw(d, rows.d, 12, 12.9); check.eq(al(st, 12.9), "1.00 0.00 0.00", "a motion that says nothing of them")
		draw(c, rows.c, 13, 13.1); check.eq(al(st, 13.1), "1.00 1.00 1.00")
	end
end)

check.run("a picture that comes late misses nothing: what the last motion had still to do is done", function()
	local st = F.new(rows.a, 3)
	F.step(st, rec("a", 0), rows.a, 5, 5 / 60)
	F.step(st, rec("d", 1), rows.d, 2, 1 + 2 / 60)
	check.eq(al(st, 1.1), "1.00 0.00 0.00")
	st = F.new(rows.a, 3)
	F.step(st, rec("a", 0), rows.a, 5, 5 / 60)
	F.step(st, rec("d", 35 / 60), rows.d, 2, 0.7)
	check.eq(al(st, 2), "1.00 0.00 1.00", "cut before the third's: it stays")
end)

check.run("his clock set right in the middle of a motion does not start its fades again", function()
	local st = F.new(rows.b, 3)
	F.step(st, rec("b", 0), rows.b, 30, 0.5)
	check.eq(al(st, 0.6), "0.00 0.00 0.00", "seen first in a motion that brings one back: the others are out")
	F.step(st, rec("b", 0.6, 36), rows.b, 37, 0.62)
	check.eq(al(st, 0.7), "0.00 0.00 0.00")
end)

check.run("what is seen alike goes together, what is gone is in no group", function()
	local st = F.new(rows.a, 3)
	check.eq(#F.groups(st, 0), 1)
	F.step(st, rec("a", 0), rows.a, 44, 43 / 60)
	local g = F.groups(st, 42 / 60)
	check.eq(#g, 2); check.eq(g[1].a, 1); check.eq(g[1].parts[1], true); check.eq(g[1].parts[2], nil); check.eq(g[2].parts[3], true); check.eq(g[2].a > 0 and g[2].a < 1, true)
end)

check.run("a held player is gone from the middle of his fade on, and back with the next half", function()
	local leap, land = { ft = { { 23, 16, { 8 } } } }, { ft = { { 24, 0, { 0 } } } }
	check.eq(F.gone(leap, 19.9), false); check.eq(F.gone(leap, 20), true); check.eq(F.gone(land, 0), false); check.eq(F.gone(nil, 3), false)
end)
