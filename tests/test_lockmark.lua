-- s9 (wish: KH2's own lock-on cursor): core/lockmark.lua, when the marks come, stay and go
local check = require("lib.check")
local M = require("kh2sora.core.lockmark")

local function look(ms) return string.format("%s:%d %s:%d", ms[1].mode or "-", ms[1].seq.ag, ms[2].mode or "-", ms[2].seq.ag) end

check.run("lockmark_auto_to_lock", function()
	local ms, a, b = M.new(), {}, {}
	M.step(ms, "none", nil, 0.1); check.eq(look(ms), "-:5 -:27")
	M.step(ms, "auto", a, 0.1); check.eq(look(ms), "on:5 -:27"); check.eq(ms[1].seq.t, 0)
	M.step(ms, "auto", a, 0.1); check.eq(ms[1].seq.t > 5, true, "it runs on")
	M.step(ms, "lock", a, 0.1); check.eq(look(ms), "off:4 on:27", "the yellow one goes while the blue one comes"); check.eq(ms[1].seq.t, 0)
	M.step(ms, "lock", b, 0.1); check.eq(ms[2].ent, b); check.eq(ms[2].seq.t, 0, "a new target: it comes again")
	M.step(ms, "none", nil, 0.1); check.eq(look(ms), "off:4 off:26"); check.eq(ms[2].ent, b, "it goes where it was")
	check.eq(M.over(ms[2]), false); ms[2].seq.done = true; check.eq(M.over(ms[2]), true)
	M.reset(ms); check.eq(look(ms), "-:4 -:26"); M.step(ms, "none", nil, 0.1); check.eq(ms[1].mode, nil)
end)
