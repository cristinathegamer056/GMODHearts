-- Tests for core/sndvoice.lua: KH2 weighted voice pick (EXE) and priority override (EXE).
local check = require("lib.check")
local SV = require("kh2sora.core.sndvoice")

local sounds = { files = { a = { dur = 1.0 }, b = { dur = 2.0 }, c = { dur = 0.5 } } }
local function row(pri, ...) return { pri = pri, choices = { ... } } end
local function fixed(v) return function() return v end end

check.run("all-zero weights pick uniformly", function()
	local r = row(1, { "a", 0 }, { "b", 0 }, { "c", 0 })
	local got = {}
	for v = 1, 3 do got[v] = SV.play(SV.new(), r, sounds, 0, fixed(v)) end
	check.eq(got[1], "a"); check.eq(got[2], "b"); check.eq(got[3], "c")
end)

check.run("weights 100/0/0 pick the first", function()
	local r = row(1, { "a", 100 }, { "b", 0 }, { "c", 0 })
	check.eq(SV.play(SV.new(), r, sounds, 0, fixed(1)), "a")
	check.eq(SV.play(SV.new(), r, sounds, 0, fixed(100)), "a")
end)

check.run("silent choice returns nil and leaves busy unchanged", function()
	local s = SV.new()
	check.eq(SV.play(s, row(1, { false, 100 }), sounds, 5, fixed(1)), nil)
	check.eq(s.busy_until, 0); check.eq(s.pri, 0)
end)

check.run("pri 1 while pri 3 plays returns nil", function()
	local s = SV.new()
	check.eq(SV.play(s, row(3, { "b", 0 }), sounds, 0, fixed(1)), "b")
	check.eq(SV.play(s, row(1, { "a", 0 }), sounds, 1, fixed(1)), nil)
	check.eq(s.busy_until, 2.0)
end)

check.run("pri 3 while pri 1 plays plays", function()
	local s = SV.new()
	SV.play(s, row(1, { "b", 0 }), sounds, 0, fixed(1))
	check.eq(SV.play(s, row(3, { "a", 0 }), sounds, 1, fixed(1)), "a")
	check.eq(s.pri, 3); check.eq(s.busy_until, 2.0)
end)

check.run("equal pri overrides", function()
	local s = SV.new()
	SV.play(s, row(1, { "b", 0 }), sounds, 0, fixed(1))
	check.eq(SV.play(s, row(1, { "c", 0 }), sounds, 1, fixed(1)), "c")
end)

check.run("after dur ends anything plays", function()
	local s = SV.new()
	SV.play(s, row(3, { "b", 0 }), sounds, 0, fixed(1))
	check.eq(SV.play(s, row(1, { "a", 0 }), sounds, 2.0, fixed(1)), "a")
end)

check.run("the same clip may repeat", function()
	local s = SV.new()
	local r = row(1, { "a", 0 })
	check.eq(SV.play(s, r, sounds, 0, fixed(1)), "a")
	check.eq(SV.play(s, r, sounds, 1.0, fixed(1)), "a")
end)
