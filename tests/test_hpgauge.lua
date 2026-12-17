-- Tests for core/hpgauge.lua: GMod health -> KH2's HP ring + bar (EXE), ghost, low HP
-- (our notes section 5).
local check = require("lib.check")
local HpGauge = require("kh2sora.core.hpgauge")
local Params = require("kh2sora.core.params")

local function near(a, b, msg) check.near(a, b, 0.001, msg or tostring(b)) end

check.run("test_hpgauge_rates", function() -- 4.5 deg per KH2 HP up to 60, then 3.0 units of bar per HP
	near(math.deg(HpGauge.span(20)), 90, "20 HP: a quarter ring"); check.eq(HpGauge.bar(20), 0, "no bar")
	near(math.deg(HpGauge.span(60)), 270, "60 HP: the whole ring"); check.eq(HpGauge.bar(60), 0, "no bar yet")
	near(math.deg(HpGauge.span(90)), 270, "ring stays"); near(HpGauge.bar(90), 90); near(HpGauge.bar(120), 180)
	check.eq(HpGauge.span(-3), 0, "negative"); check.eq(HpGauge.bar(-3), 0, "negative bar")
end)
check.run("test_hpgauge_default", function() -- GMod 100/100, hp_scale 5 -> KH2 20
	local g = HpGauge.layout(100, 100, 5)
	near(g.kh2max, 20); near(g.back, 20); near(g.fill, 20); check.eq(g.low, false, "low")
end)
check.run("test_hpgauge_fill_is_hp", function() -- the fill is a length per HP, not a share of a fixed gauge
	near(HpGauge.layout(50, 100, 5).fill, 10); near(HpGauge.layout(50, 600, 5).fill, 10); near(HpGauge.layout(50, 600, 5).back, 120)
end)
check.run("test_hpgauge_low", function() -- KH2 HP <= max / 4 rounded down; dead is not low
	check.eq(HpGauge.layout(25, 100, 5).low, true, "5 of 20"); check.eq(HpGauge.layout(26, 100, 5).low, false, "5.2 of 20")
	check.eq(HpGauge.layout(25, 115, 5).low, true, "23 / 4 = 5"); check.eq(HpGauge.layout(28, 115, 5).low, false, "5.6 of 23")
	check.eq(HpGauge.layout(0, 100, 5).low, false, "dead")
end)
check.run("test_hpgauge_cap", function() -- ours: a huge GMod max stops at 120 KH2 HP, the fill is then its share
	local g = HpGauge.layout(1000, 2000, 5)
	near(g.kh2max, 400); near(g.back, 120); near(g.fill, 60)
end)
check.run("test_hpgauge_over_max", function() near(HpGauge.layout(200, 100, 5).fill, 20) end)
check.run("test_hpgauge_zero_max", function()
	local g = HpGauge.layout(0, 0, 5); check.eq(g.back, 0, "t"); check.eq(g.low, false, "l"); check.eq(g.fill, 0, "f")
	g = HpGauge.layout(-5, 100, 5); check.eq(g.fill, 0, "negative hp")
	g = HpGauge.layout(50, 100, 0); check.eq(g.fill == g.fill, true, "hp_scale 0: no NaN")
end)
check.run("test_hpgauge_ghost", function() -- fixed length = max(before, now), its clock restarts on each change
	local gh = HpGauge.ghost_new()
	check.eq(HpGauge.ghost_step(gh, 20, 20, 1), nil, "none at first")
	local len, f = HpGauge.ghost_step(gh, 15, 20, 1)
	check.eq(len, 20, "a hit: the HP before it"); check.eq(f, 0, "frame 0")
	for _ = 1, 59 do len, f = HpGauge.ghost_step(gh, 15, 20, 1) end
	check.eq(len, 20, "never drains"); check.eq(f, 59, "its clock runs")
	len, f = HpGauge.ghost_step(gh, 8, 20, 1)
	check.eq(len, 15, "a second hit: the HP just before it"); check.eq(f, 0, "again")
	len, f = HpGauge.ghost_step(gh, 12, 20, 1)
	check.eq(len, 12, "a heal: as long as the green"); check.eq(f, 0, "again")
end)
check.run("test_hpgauge_ghost_max", function() -- another max (or a cap): no ghost from lengths of another scale
	local gh = HpGauge.ghost_new(); HpGauge.ghost_step(gh, 60, 60, 1)
	check.eq(HpGauge.ghost_step(gh, 20, 20, 1), nil, "none")
	check.eq(HpGauge.ghost_step(gh, 10, 20, 1), 20, "the next hit")
end)
check.run("test_hpgauge_ghost_end", function() -- M1: past its last frame it is dropped, the next change makes a new one
	local gh = HpGauge.ghost_new(); HpGauge.ghost_step(gh, 20, 20, 1); HpGauge.ghost_step(gh, 15, 20, 1)
	HpGauge.ghost_end(gh)
	check.eq(HpGauge.ghost_step(gh, 15, 20, 1), nil, "gone"); check.eq(HpGauge.ghost_step(gh, 9, 20, 1), 15, "a new hit")
end)
check.run("test_hpgauge_reset", function()
	local gh = HpGauge.ghost_new(); HpGauge.ghost_step(gh, 50, 60, 1); HpGauge.ghost_step(gh, 40, 60, 1); HpGauge.ghost_reset(gh)
	check.eq(HpGauge.ghost_step(gh, 20, 60, 1), nil, "no stale ghost")
end)
check.run("test_hpgauge_params", function()
	for _, k in ipairs({ "hudHpDeg", "hudHpRing", "hudHpPx", "hudHpCapKh2", "hudLowDiv", "hudHpAg" }) do
		local r = Params[k]
		check.eq(type(r), "table", k)
		check.eq(type(r.src) == "string" and (r.src:match("^EXE") or r.src:match("^DATA") or r.src:match("^PUBLIC")
			or r.src:match("^GUESS")) ~= nil, true, k .. " src tag")
	end
end)
check.run("test_hpgauge_layout_reuse", function() -- review important 1
	local out = {}
	local g = HpGauge.layout(50, 100, 5, out)
	check.eq(rawequal(g, out), true, "fills out")
	HpGauge.layout(0, 0, 5, out)
	check.eq(out.back, 0, "zero max overwrites"); check.eq(out.low, false, "low")
end)
