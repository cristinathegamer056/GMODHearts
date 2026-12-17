-- Tests for core/drivegauge.lua (HUD H1 task 5): KH2's Drive plate state from stage 1's networked values
-- (DrivePts: 100 a bar; FormLeft / FormTotal: GFR; kh2sora_drive_max: bars).
local check = require("lib.check")
local DG = require("kh2sora.core.drivegauge")

local function near(a, b, msg) check.near(a, b, 1e-3, msg or tostring(b)) end

check.run("test_drivegauge_partial", function()
	local v = DG.view(150, 9, 0, 0)
	check.eq(v.form, false, "base"); check.eq(v.bars, 1, "bars"); check.eq(v.fill_pts, 50, "fill"); near(v.angle, 0.2007)
	check.eq(v.full, false, "full")
end)
check.run("test_drivegauge_exact_bar", function()
	local v = DG.view(300, 9, 0, 0)
	check.eq(v.bars, 3, "bars"); check.eq(v.fill_pts, 0, "fill")
	local st = {}
	DG.track(st, DG.view(299, 9, 0, 0))
	local ev = DG.track(st, v)
	check.eq(ev.digit, true, "digit"); check.eq(ev.barup, true, "barup"); check.eq(DG.evstr(ev), "digit,barup", "str")
end)
check.run("test_drivegauge_full", function()
	local v = DG.view(900, 9, 0, 0)
	check.eq(v.full, true, "full"); near(v.angle, 0.8028)
	local st = {}
	local ev = DG.track(st, DG.view(850, 9, 0, 0))
	check.eq(ev.intro, true, "first view = intro")
	ev = DG.track(st, v)
	check.eq(ev.full_on, true, "full_on"); check.eq(ev.barup, true, "barup 8 -> 9")
	ev = DG.track(st, v)
	check.eq(ev.full_on, nil, "not again"); check.eq(DG.evstr(ev), "-", "nothing")
end)
check.run("test_drivegauge_max_lowered", function()
	local st = {}
	DG.track(st, DG.view(600, 9, 0, 0))
	local ev = DG.track(st, DG.view(300, 3, 0, 0))
	check.eq(ev.digit, true, "digit"); check.eq(ev.full_on, true, "full_on"); check.eq(ev.barup, nil, "no barup")
	check.eq(DG.view(600, 3, 0, 0).bars, 3, "bars clamped to the gauge")
end)
check.run("test_drivegauge_form", function()
	local v = DG.view(0, 9, 1500, 1800)
	check.eq(v.form, true, "form"); check.eq(v.bars, 3, "bars"); near(v.fill_pts, 50); check.eq(v.full, false, "full")
end)
check.run("test_drivegauge_form_empty", function()
	local st = {}
	DG.track(st, DG.view(0, 9, 600, 1800))
	local v = DG.view(0, 9, 0, 1800)
	check.eq(v.bars, 0, "bars"); check.eq(v.angle, 0, "angle")
	DG.track(st, v)
	local ev = DG.track(st, DG.view(250, 9, 0, 0))
	check.eq(ev.mode, true, "mode"); check.eq(ev.barup, nil, "no barup on a mode switch"); check.eq(ev.full_on, nil, "x")
end)
check.run("test_drivegauge_loss", function()
	local st = {}
	DG.track(st, DG.view(300, 9, 0, 0))
	local ev = DG.track(st, DG.view(200, 9, 0, 0))
	check.eq(ev.digit, true, "digit"); check.eq(ev.barup, nil, "no barup")
end)
check.run("test_drivegauge_reset", function()
	local st = {}
	DG.track(st, DG.view(300, 9, 0, 0))
	DG.reset(st)
	check.eq(DG.track(st, DG.view(300, 9, 0, 0)).intro, true, "intro again after a reset")
end)

check.run("test_drivegauge_reuse", function() -- review important 1: out tables reused, no new table per frame
	local out, ev = {}, {}
	local v = DG.view(150, 9, 0, 0, out)
	check.eq(rawequal(v, out), true, "view fills out")
	check.eq(v.bars, 1, "bars")
	DG.view(900, 9, 0, 0, out)
	check.eq(out.full, true, "full")
	DG.view(150, 9, 0, 0, out)
	check.eq(out.full, false, "old field overwritten")
	local st = {}
	local e = DG.track(st, out, ev)
	check.eq(rawequal(e, ev), true, "track fills ev")
	check.eq(e.intro, true, "intro")
	check.eq(DG.any(e), true, "any")
	DG.track(st, out, ev)
	check.eq(ev.intro, nil, "cleared")
	check.eq(DG.any(ev), false, "nothing")
	near(DG.view(50, 9, 0, 0, nil, 0.01).angle, 0.5, "rad from the bake piece")
end)

-- KH2's own form gauge (view's fg; EXE): the digit counts the full bars behind the running one
local function fv(left, total) return DG.view(0, 9, left, total, nil, nil, true) end
check.run("test_drivegauge_kh2form", function()
	local RAD23 = math.rad(23)
	for bars = 3, 9 do -- form LV 1..7 (Anti: 6)
		local v = fv(bars * 600, bars * 600)
		check.eq(v.form, true); check.eq(v.bars, bars - 1, "full: one bar runs"); check.near(v.angle, RAD23, 1e-4, "and it is whole")
		check.eq(v.full, false, "no full glow")
		v = fv(bars * 600 - 1, bars * 600)
		check.eq(v.bars, bars - 1); check.near(v.angle, RAD23 * 599 / 600, 1e-4)
	end
	local v = fv(1500, 1800)
	check.eq(v.bars, 2); check.near(v.angle, RAD23 / 2, 1e-4); near(v.fill_pts, 50)
	v = fv(1200, 1800)
	check.eq(v.bars, 2, "exactly two bars left"); check.eq(v.angle, 0, "KH2 shows the empty bar for that frame")
	v = fv(1199.5, 1800)
	check.eq(v.bars, 1, "whole frames only"); check.near(v.angle, RAD23 * 599 / 600, 1e-4)
	v = fv(0, 1800); check.eq(v.bars, 0); check.eq(v.angle, 0)
	v = fv(-3, 1800); check.eq(v.bars, 0); check.eq(v.angle, 0)
	v = fv(9999, 1800); check.eq(v.bars, 2, "never over the gauge"); check.near(v.angle, RAD23, 1e-4)
	v = fv(5, 10); check.eq(v.bars, 0, "a short total (debug) is one bar"); check.near(v.angle, RAD23 / 2, 1e-4)
	v = DG.view(250, 9, 0, 0, nil, nil, true); check.eq(v.form, false); check.eq(v.bars, 2, "base: as ever"); check.eq(v.fill_pts, 50)
	near(DG.view(0, 9, 300, 600, nil, 0.01, true).angle, 0.5, "rad from the bake piece")
end)
check.run("test_drivegauge_kh2form_moves", function() -- time, a hit (down) and an orb (up) in a form: the digit only
	local st = {}
	DG.track(st, DG.view(900, 9, 0, 0, nil, nil, true))
	local ev = DG.track(st, fv(1800, 1800))
	check.eq(DG.evstr(ev), "mode,digit")
	check.eq(DG.evstr(DG.track(st, fv(1799, 1800))), "-")
	check.eq(DG.evstr(DG.track(st, fv(1190, 1800))), "digit", "a bar gone")
	check.eq(DG.evstr(DG.track(st, fv(1250, 1800))), "digit", "an orb brings it back: no burst, no sound")
	check.eq(DG.evstr(DG.track(st, DG.view(600, 9, 0, 0, nil, nil, true))), "mode,digit,barup,full_off", "Revert (it was full before the Drive): now the orb's burst")
end)
check.run("test_drivegauge_players", function() -- the server's gauges (core/drive.lua), three players, battle and field
	local Drive = require("kh2sora.core.drive")
	local g = {}
	for i, lv in ipairs({ 1, 4, 7 }) do g[i] = Drive.new(9); Drive.enter(g[i], 1, lv) end
	for _ = 1, 660 do Drive.tick(g[1], 1, true); Drive.tick(g[2], 1, false) end
	local function show(i) local v = fv(g[i].left, g[i].total); return v.bars, v.fill_pts end
	local b, f = show(1); check.eq(b, 1, "battle: 660 of 1800"); near(f, 90)
	b, f = show(2); check.eq(b, 5, "field: half of it, 330 of 3600"); near(f, 45)
	b, f = show(3); check.eq(b, 8); near(f, 100)
	Drive.revert(g[1])
	check.eq(fv(g[1].left, g[1].total).form, false); check.eq(show(2), 5, "the others keep theirs")
end)

-- KH2 remembers a rise of the digit in a form too (one flag, EXE) and only its base tick clears it (EXE)
check.run("test_drivegauge_rise_kept", function()
	local function base(pts) return DG.view(pts, 9, 0, 0, nil, nil, true) end
	local st = {}
	local function go(v) local e = DG.track(st, v, {}); return DG.evstr(e), e.bar_sound == true, e.full_sound == true end
	local function is(v, str, bar, full, msg) local s, b, f = go(v); check.eq(s, str, msg); check.eq(b, bar, msg .. ": bar sound"); check.eq(f, full, msg .. ": full sound") end
	is(base(350), "intro", false, false, "first")
	is(fv(1800, 1800), "mode,digit", false, false, "Drive: the form's digit is new, no rise")
	is(fv(1100, 1800), "digit", false, false, "down")
	is(fv(1250, 1800), "digit", false, false, "an orb: up, nothing shown in the form")
	is(fv(0, 1800), "digit", false, false, "empty")
	is(base(50), "mode,digit,barup", true, false, "Revert: the burst and its sound now")
	is(base(60), "-", false, false, "once")
	is(fv(1800, 1800), "mode,digit", false, false, "the second Drive: 2 is more than the 0 the last form ended with")
	is(base(60), "mode,digit,barup", true, false, "so its Revert bursts without an orb")
	is(fv(1800, 1800), "mode,digit", false, false, "third"); is(base(60), "mode,digit", false, false, "left at 2, come back to 2: no rise")
	is(base(160), "digit,barup", true, false, "a bar in the base gauge")
	is(base(900), "digit,barup,full_on", false, true, "full: KH2 plays only the full sound")
	is(fv(1800, 1800), "mode,digit", false, false, "from a full gauge"); is(fv(600, 1800), "digit", false, false, "down"); is(fv(1300, 1800), "digit", false, false, "up")
	is(base(900), "mode,digit,barup", false, false, "still full after the Revert: the burst, no sound")
	is(base(300), "digit,full_off", false, false, "spent"); is(base(350), "-", false, false, "still")
	is(DG.view(300, 3, 0, 0), "full_on", false, false, "a lower max fills it: no rise, no sound")
	DG.reset(st); is(fv(1800, 1800), "intro", false, false, "reset"); is(base(900), "mode,digit,full_on", false, false, "no memory from before")
end)
