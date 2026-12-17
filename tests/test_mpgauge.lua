-- core/mpgauge.lua (MP bar plan task 1): KH2's MP bar from the networked MP, max and MP Charge
local check = require("lib.check")
local MpGauge = require("kh2sora.core.mpgauge")

local function v(...) return MpGauge.view(...) end

check.run("test_mpgauge_view", function()
	local a = v(100, 100, 0); check.eq(a.charging, false); check.eq(a.len, 100, "1 unit per MP"); check.eq(a.fill, 100)
	a = v(37, 100, 0); check.eq(a.fill, 37); check.eq(v(0, 100, 0).fill, 0)
	a = v(120, 120, 0); check.eq(a.len, 120, "grows with max MP"); a = v(5, 10, 0); check.eq(a.len, 10); check.eq(a.fill, 5)
	a = v(200, 200, 0); check.eq(a.len, 200); a = v(999, 999, 0); check.eq(a.len, 200, "cap"); check.eq(a.fill, 200)
	check.near(v(500, 1000, 0).fill, 100, 1e-9, "past the cap: the share")
	check.eq(v(150, 100, 0).fill, 100, "above max for a tick"); check.eq(v(-5, 100, 0).fill, 0)
end)
check.run("test_mpgauge_charge", function()
	local a = v(0, 120, 1); check.eq(a.charging, true); check.eq(a.len, 100, "100 whatever max is"); check.eq(a.fill, 100, "starts full")
	check.near(v(0, 120, 0.25).fill, 25, 1e-9, "drains"); check.near(v(0, 120, 0.005).fill, 0.5, 1e-9); check.eq(v(0, 120, 1.5).fill, 100)
	local out = {}; check.eq(v(0, 100, 0.5, out), out, "out reused")
end)
check.run("test_mpgauge_track", function()
	local st = {}
	check.eq(MpGauge.track(st, false), true, "first"); check.eq(MpGauge.track(st, false), false); check.eq(MpGauge.track(st, true), true, "charge")
	check.eq(MpGauge.track(st, true), false); check.eq(MpGauge.track(st, false), true, "full again"); MpGauge.reset(st); check.eq(MpGauge.track(st, false), true, "the pool came back")
end)
