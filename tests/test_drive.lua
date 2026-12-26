-- Tests for core/drive.lua (drive task 4): the Drive gauge and the form gauge.
local check = require("lib.check")
local Drive = require("kh2sora.core.drive")

local function with(pts, max)
	local g = Drive.new(max or 9)
	g.pts = pts
	return g
end
local FREE = { grounded = true, free = true, mode = "idle" }

check.run("test_drive_new", function()
	local g = Drive.new(9)
	check.eq(g.pts, 0, "starts empty"); check.eq(g.max, 9, "max"); check.eq(g.form, 0, "form")
	check.eq(Drive.new(1).max, 3, "min 3"); check.eq(Drive.new(20).max, 9, "cap 9")
end)
check.run("test_drive_gain_truncates", function()
	local g = with(0)
	check.eq(Drive.hit_points(4), 3, "4 x 0.75"); check.eq(Drive.hit_points(4, true), 4, "boss")
	check.eq(Drive.gain(g, Drive.hit_points(4), false), 3, "+3")
	check.eq(Drive.gain(g, Drive.hit_points(3), false), 2, "2.25 -> 2")
	check.eq(Drive.gain(g, 3, true), 6, "mp x2")
	check.eq(Drive.gain(g, Drive.hit_points(1), false), 0, "0.75 -> 0")
	check.eq(g.pts, 11, "sum")
end)
check.run("test_drive_gain_caps", function()
	local g = with(899)
	check.eq(Drive.gain(g, 3, false), 1, "added capped")
	check.eq(g.pts, 900, "cap"); check.eq(Drive.full(g), true, "full")
end)
check.run("test_drive_spend_exact", function()
	local g = with(300)
	check.eq(Drive.request_ok(g, 3, FREE), true, "ok")
	Drive.spend(g, 3)
	check.eq(g.pts, 0, "spent"); check.eq(g.pending, true, "pending")
	local h = with(299)
	local ok, why = Drive.request_ok(h, 3, FREE)
	check.eq(ok, nil, "refused"); check.eq(why, "bars", "why")
end)
check.run("test_drive_spend_full", function()
	local g = with(900); Drive.spend(g, 3)
	check.eq(g.pts, 600, "900 -> 600")
end)
check.run("test_drive_no_gain_in_form", function()
	local g = with(100); Drive.enter(g, 1, 1)
	check.eq(Drive.gain(g, 5, false), 0, "in form"); check.eq(g.pts, 100, "unchanged")
	local p = with(900 - 300); p.pending = true
	check.eq(Drive.gain(p, 5, false), 0, "pending")
end)
check.run("test_drive_request_ok_states", function()
	local g = with(900)
	check.eq(Drive.request_ok(g, 3, FREE), true, "free")
	-- KH2 asks the motion only (EXE, DATA cmd 4 flags 0x8111: the same gate as Revert's 0x8131), never the floor (D-DF-4)
	local ok, why = Drive.request_ok(g, 3, { grounded = false, free = false, cmd = true })
	check.eq(ok, true, "in the air, in a swing: the motion takes a command")
	ok, why = Drive.request_ok(g, 3, { grounded = true, free = true, cmd = false })
	check.eq(ok, nil); check.eq(why, "busy", "the motion does not")
	g.form = 1
	ok, why = Drive.request_ok(g, 3, FREE)
	check.eq(ok, nil, "form"); check.eq(why, "form", "form why")
	g.form = 0; g.pending = true
	check.eq(select(2, Drive.request_ok(g, 3, FREE)), "form", "pending")
end)
check.run("test_drive_form_bars", function()
	local g = Drive.new(9)
	Drive.enter(g, 1, 1)
	check.eq(g.left, 1800, "lv1"); check.eq(g.total, 1800, "total"); check.eq(g.form, 1, "form")
	Drive.enter(g, 1, 7)
	check.eq(g.left, 5400, "lv7")
	g.pending = true; Drive.enter(g, 1, 1); check.eq(g.pending, nil, "pending cleared")
end)
check.run("test_drive_tick_rates", function()
	local g = Drive.new(9); Drive.enter(g, 1, 1)
	Drive.tick(g, 2, true); check.eq(g.left, 1798, "battle")
	Drive.tick(g, 2, false); check.eq(g.left, 1797, "relax")
end)
check.run("test_drive_form_empty_once", function()
	local g = Drive.new(9); Drive.enter(g, 1, 1); g.left = 1
	check.eq(Drive.tick(g, 2, true), true, "first")
	check.eq(Drive.tick(g, 2, true), false, "second")
	local h = Drive.new(9)
	check.eq(Drive.tick(h, 2, true), false, "no form")
end)
check.run("test_drive_revert", function()
	local g = with(500); Drive.enter(g, 1, 3); g.pending = true
	Drive.revert(g)
	check.eq(g.form, 0, "form"); check.eq(g.left, 0, "left"); check.eq(g.total, 0, "total")
	check.eq(g.pending, nil, "pending"); check.eq(g.pts, 500, "points kept")
	check.eq(Drive.gain(g, 5, false), 5, "gain again")
end)
check.run("test_drive_max_change", function()
	local g = with(900, 9)
	Drive.set_max(g, 3)
	check.eq(g.pts, 300, "clamped"); check.eq(Drive.full(g), true, "full")
	Drive.set_max(g, 9)
	check.eq(g.pts, 300, "kept"); check.eq(Drive.full(g), false, "not full")
	Drive.set_max(g, 2); check.eq(g.max, 3, "min")
	Drive.set_max(g, 12); check.eq(g.max, 9, "cap")
end)
check.run("test_drive_orb_gain", function()
	local g = with(0)
	check.eq(Drive.gain(g, 3, false), 3, "orb")
end)
check.run("test_drive_form_level_change_mid", function()
	local g = Drive.new(9); g.pts = 400; Drive.enter(g, 1, 1)
	check.eq(g.total, 1800, "entered at lv 1")
	-- the caller's level becomes 7 here: every gauge operation after entry must keep the entry value
	Drive.tick(g, 100, true)
	Drive.set_max(g, 5)
	Drive.gain(g, 5, false)
	Drive.request_ok(g, 3, FREE)
	Drive.tick(g, 100, false)
	check.eq(g.total, 1800, "total fixed at entry (lv 7 would be 5400)")
	check.eq(g.left, 1800 - 100 - 50, "left only drained by ticks")
	check.eq(g.form, 1, "still in form")
	local h = Drive.new(9); Drive.enter(h, 1, 7)
	check.eq(h.total, 5400, "a new entry at lv 7 differs")
end)
check.run("test_drive_request_double", function()
	check.eq(Drive.queue_free(3, 2), false, "unapplied")
	check.eq(Drive.queue_free(3, 3), true, "applied")
end)

-- drive task 6 (R3): the server follows each Loco step's events: every form end the step owns resets the gauge state
check.run("test_drive_follow", function()
	local g = with(900); Drive.spend(g, 3); Drive.enter(g, 1, 1)
	check.eq(Drive.follow(g, {}), nil, "nothing")
	check.eq(g.form, 1)
	for _, why in ipairs({ "queue", "off" }) do
		local h = with(900); Drive.spend(h, 3); Drive.enter(h, 1, 3)
		check.eq(Drive.follow(h, { revert = why }), why)
		check.eq(h.form, 0, why); check.eq(h.left, 0, why); check.eq(h.total, 0, why); check.eq(h.pending, nil, why)
		check.eq(h.pts, 600, "points kept " .. why)
		check.eq(Drive.gain(h, 3, false), 3, "the gauge fills again after a revert (" .. why .. ")")
	end
	-- a Drive the step refused (the state changed after the server's check): the spend is refunded, pending cleared
	for _, why in ipairs({ "air", "busy" }) do
		local r = with(850); Drive.spend(r, 3)
		check.eq(r.pts, 550)
		check.eq(Drive.follow(r, { drive_refused = why }), "refused")
		check.eq(r.pts, 850, "refunded exactly " .. why)
		check.eq(r.pending, nil, why); check.eq(r.pending_cost, nil, why); check.eq(r.form, 0, why)
		check.eq(Drive.follow(r, { drive_refused = why }), nil, "no second refund " .. why); check.eq(r.pts, 850)
	end
	-- the refund never passes the gauge size (kh2sora_drive_max lowered meanwhile)
	local m = with(900); Drive.spend(m, 3); Drive.set_max(m, 4)
	check.eq(m.pts, 400, "clamped by set_max")
	Drive.follow(m, { drive_refused = "air" })
	check.eq(m.pts, 400, "refund clamped to 4 bars")
	-- an accepted Drive is not refunded: enter, then a revert
	local a = with(900); Drive.spend(a, 3); Drive.enter(a, 1, 1)
	check.eq(a.pending_cost, nil)
	Drive.follow(a, { revert = "queue" }); check.eq(a.pts, 600, "no refund after entry")
	Drive.follow(a, { drive_refused = "air" }); check.eq(a.pts, 600, "refusal with nothing pending")
	-- "pending" (a second request during the drive-in) keeps the drive-in's spend
	local p = with(900); Drive.spend(p, 3)
	check.eq(Drive.follow(p, { drive_refused = "pending" }), nil)
	check.eq(p.pending, true)
	check.eq(Drive.follow(p, nil), nil, "no events")
end)

-- drive task 7: a Drive the step refuses as "form" (the step already in a form the server's gauge did not know of) gives
-- the spend back like "air" / "busy"; "noform" (a Revert) never had a spend; "pending" keeps the drive-in's
check.run("test_drive_follow_form_refund", function()
	local r = with(700); Drive.spend(r, 3)
	check.eq(Drive.follow(r, { drive_refused = "form" }), "refused")
	check.eq(r.pts, 700, "refunded"); check.eq(r.pending, nil)
	local n = with(700)
	check.eq(Drive.follow(n, { drive_refused = "noform" }), nil, "nothing pending, nothing back")
	check.eq(n.pts, 700)
end)

-- drive task 7: the server's request check (sv_drive.lua) as pure logic. op 1 = Drive (form), 2 = Revert.
-- c = { st = Loco.drive_state, seq = DriveSeq, done = KS_drive_done, data = the form's gen data loaded }
check.run("test_drive_decide", function()
	local function c(t)
		local o = { st = FREE, seq = 4, done = 4, data = true }
		for k, v in pairs(t or {}) do o[k] = v end
		return o
	end
	local g = with(300)
	check.eq(Drive.decide(g, 1, 1, c()), true, "exactly the cost")
	check.eq(select(2, Drive.decide(g, 1, 1, c({ seq = 5 }))), "queue", "one queue entry at a time")
	check.eq(select(2, Drive.decide(g, 1, 1, c({ data = false }))), "nodata")
	check.eq(select(2, Drive.decide(g, 1, 9, c())), "badform", "unknown form")
	check.eq(select(2, Drive.decide(g, 3, 1, c())), "badop")
	check.eq(select(2, Drive.decide(g, 1, 1, c({ over = true }))), "over", "D-HUD-65: the fight is decided")
	check.eq(select(2, Drive.decide(g, 1, 1, c({ st = { grounded = false, free = false, cmd = true } }))), nil, "in the air")
	check.eq(select(2, Drive.decide(g, 1, 1, c({ st = { grounded = true, free = false, cmd = false } }))), "busy")
	check.eq(select(2, Drive.decide(with(299), 1, 1, c())), "bars")
	check.eq(select(2, Drive.decide(g, 2, 0, c())), "noform", "Revert with no form")
	-- two requests in one tick (Review Focus 5): the first is queued (spend + seq + 1), the second sees the queue busy
	local ok = Drive.decide(g, 1, 1, c())
	check.eq(ok, true); Drive.spend(g, 3)
	check.eq(select(2, Drive.decide(g, 1, 1, c({ seq = 5, done = 4 }))), "queue")
	-- taken by Move but not entered yet (drive-in): pending -> "form"; a Revert then has no form yet
	check.eq(select(2, Drive.decide(g, 1, 1, c({ seq = 5, done = 5 }))), "form")
	check.eq(select(2, Drive.decide(g, 2, 0, c({ seq = 5, done = 5 }))), "noform", "no Revert during the drive-in")
	Drive.enter(g, 1, 1)
	check.eq(Drive.decide(g, 2, 0, c({ seq = 5, done = 5 })), true, "Revert in the form")
	check.eq(g.pts, 0, "a check spends nothing")
end)

-- drive task 7: the server's refund of a Drive still in the queue when the form ends outside a step (death / off)
check.run("test_drive_refund", function()
	local g = with(450); Drive.spend(g, 3)
	check.eq(Drive.cap(g), 900)
	check.eq(Drive.refund(g), 300); check.eq(g.pts, 450); check.eq(g.pending, nil)
	check.eq(Drive.refund(g), 0, "once")
	local e = with(900); Drive.spend(e, 3); Drive.enter(e, 1, 1)
	check.eq(Drive.refund(e), 0, "an entered form keeps its spend"); check.eq(e.form, 0)
end)

-- drive task 7 fix 1: only a hit on a living target fills the gauge (EXE: enemies), never a prop
check.run("test_drive_fills_living_only", function()
	for _, k in ipairs({ "npc", "nextbot", "player", "sora" }) do check.eq(Drive.fills(k), true, k) end
	for _, k in ipairs({ "prop", "world", "other", "self" }) do check.eq(Drive.fills(k), false, k) end
	check.eq(Drive.fills(nil), false, "nil")
end)

-- master task 1: a form row whose feature is off is refused "off" (after badform, before nodata)
check.run("test_drive_decide_off", function()
	local g = with(900)
	local c = { st = FREE, seq = 4, done = 4, data = true, enabled = false }
	local ok, why = Drive.decide(g, 1, 1, c)
	check.eq(ok, nil); check.eq(why, "off")
	c.enabled = nil
	check.eq(Drive.decide(g, 1, 1, c), true, "enabled nil = stage 1 (on)")
	check.eq(select(2, Drive.decide(g, 1, 9, { st = c.st, seq = 4, done = 4, data = true, enabled = false })), "badform",
		"badform first")
end)

check.run("test_drive_orb_in_form", function()
	-- EXE state 2: an orb taken in a form gives form time, points x sstm ChangeTimeAddRate (12 GFR), at most full
	local g = Drive.new(9)
	check.eq(Drive.gain_form(g, 5), 0, "base form: none")
	Drive.enter(g, 4, 1)
	check.eq(Drive.gain_form(g, 5), 0, "full")
	g.left = 100
	check.eq(Drive.gain_form(g, 5), 60); check.eq(g.left, 160); check.eq(g.pts, 0, "never Drive points")
	g.left = g.total - 10
	check.eq(Drive.gain_form(g, 1), 10); check.eq(g.left, g.total)
	g.left = 0
	check.eq(Drive.gain_form(g, 5), 60, "empty, the Revert not taken yet: it fills again (EXE only clamps)")
end)

check.run("test_drive_follow_off_refund", function()
	local g = Drive.new(9); g.pts = 400
	Drive.spend(g, 4)
	check.eq(Drive.follow(g, { drive_refused = "off" }), "refused"); check.eq(g.pts, 400); check.eq(g.pending, nil)
end)

-- ---------------------------------------------------------------- D-MF-14: a landed hit in a form costs form time
check.run("test_drive_hit_costs_form_time", function()
	-- EXE state 2: -(atkp DriveDrain x ChangeTimeSubRate 15), x ChangeTimeEnemy 0.2 on a ZAKO (ordinary enemy)
	local g = Drive.new(9)
	check.eq(Drive.hit_form(g, 4), 0, "base form: none")
	Drive.enter(g, 1, 1)
	check.near(Drive.hit_form(g, 4), 12, 1e-9); check.near(g.left, g.total - 12, 1e-9)
	check.near(Drive.hit_form(g, 4, true), 60, 1e-9, "a boss: the whole cost")
	check.eq(Drive.hit_form(g, 0), 0, "a row with DriveDrain 0")
	check.eq(g.pts, 0, "the Drive gauge is not touched")
	g.left = 5
	check.near(Drive.hit_form(g, 4), 5, 1e-9, "stops at 0 (EXE)"); check.eq(g.left, 0)
	check.eq(Drive.empty(g), true); check.eq(g.form, 1, "still in the form")
	check.eq(Drive.hit_form(g, 4), 0)
	Drive.gain_form(g, 1)
	check.eq(Drive.empty(g), false, "an orb before the Revert keeps the form")
end)

check.run("test_drive_tick_stops_at_zero", function()
	local g = Drive.new(9)
	check.eq(Drive.empty(g), false, "no form")
	Drive.enter(g, 1, 1); g.left = 0.4
	check.eq(Drive.tick(g, 1, true), true); check.eq(g.left, 0)
end)

check.run("test_drive_decide_revert_gate", function()
	local g = Drive.new(9)
	local c = { st = { grounded = true, free = false, cmd = false }, seq = 3, done = 3 }
	local ok, why = Drive.decide(g, 2, 0, c)
	check.eq(ok, nil); check.eq(why, "noform", "before the gate")
	Drive.enter(g, 1, 1)
	ok, why = Drive.decide(g, 2, 0, c)
	check.eq(ok, nil); check.eq(why, "busy", "a move's first GFR (D-DF-17)")
	c.st.cmd = true
	check.eq(Drive.decide(g, 2, 0, c), true, "range 14: in mid-swing, in the air too")
	c.st.cmd = nil
	check.eq(Drive.decide(g, 2, 0, c), true, "no movement state: never held back")
end)

-- ---------------------------------------------------------------- anti task 4
check.run("anti_spend_whole_gauge", function()
	local g = Drive.new(9)
	g.pts = 450; Drive.spend(g, 9)
	check.eq(g.pts, 0, "the part bar goes too (EXE)"); check.eq(g.pending_cost, 450); check.eq(g.pending, true)
	g = Drive.new(9); g.pts = 900; Drive.spend(g, 9)
	check.eq(g.pts, 0); check.eq(g.pending_cost, 900)
	g = Drive.new(9); g.pts = 950 - 50; g.pts = 899; Drive.spend(g, 9)
	check.eq(g.pts, 0, "8 bars + 99"); check.eq(g.pending_cost, 899)
end)

check.run("spend_every_paid_drive_as_before", function()
	for max = 3, 9 do
		for cost = 3, math.min(max, 5) do
			for pts = cost * 100, max * 100 do
				local g = Drive.new(max); g.pts = pts; Drive.spend(g, cost)
				if g.pts ~= pts - cost * 100 or g.pending_cost ~= cost * 100 then
					error(string.format("max %d cost %d pts %d -> %d", max, cost, pts, g.pts))
				end
			end
		end
	end
end)

check.run("anti_refund_whole", function()
	local g = Drive.new(9); g.pts = 450; Drive.spend(g, 9)
	check.eq(Drive.refund(g), 450); check.eq(g.pts, 450, "the part bar is back too")
	Drive.spend(g, 9)
	check.eq(Drive.follow(g, { drive_refused = "air" }), "refused"); check.eq(g.pts, 450); check.eq(g.pending, nil)
end)

check.run("anti_bars_6", function()
	local g = Drive.new(9)
	Drive.enter(g, 6, 7)
	check.eq(g.total, 3600, "6 bars whatever the level (EXE)"); check.eq(g.left, 3600); check.eq(g.form, 6)
	Drive.enter(g, 6); check.eq(g.total, 3600, "no level at all")
	Drive.enter(g, 1, 7); check.eq(g.total, 5400, "Valor LV7 as before")
end)

check.run("anti_gain_negated", function()
	local g = Drive.new(9); Drive.enter(g, 6); g.left = 600
	check.eq(Drive.gain_form(g, 3), -36, "an orb costs time (EXE)"); check.eq(g.left, 564)
	g.left = 10
	check.eq(Drive.gain_form(g, 3), -10); check.eq(g.left, 0, "not under 0"); check.eq(Drive.empty(g), true)
	check.eq(Drive.hit_form(g, 4), 0)
	g.left = 600; check.eq(Drive.hit_form(g, 4), 12, "a hit costs as in every form"); check.eq(g.left, 588)
	g = Drive.new(9); Drive.enter(g, 1, 1); g.left = 600
	check.eq(Drive.gain_form(g, 3), 36, "Valor gains"); check.eq(g.left, 636)
end)

check.run("decide_anti_menu", function()
	local g = Drive.new(9); g.pts = 900
	local c = { st = { grounded = true, free = true, cmd = true }, seq = 0, done = 0, data = true, enabled = true, battle = true }
	local ok, why = Drive.decide(g, 1, 6, c)
	check.eq(ok, nil); check.eq(why, "nomenu", "never by request"); check.eq(g.pts, 900)
	c.enabled = false; check.eq(select(2, Drive.decide(g, 1, 6, c)), "nomenu")
	check.eq(Drive.decide(g, 1, 1, c) == nil, true, "off first"); c.enabled = true
	check.eq(Drive.decide(g, 1, 1, c), true)
end)

check.run("decide_anti_revert", function()
	local g = Drive.new(9); Drive.enter(g, 6)
	local c = { st = { grounded = true, free = true, cmd = true }, seq = 0, done = 0, battle = true }
	check.eq(select(2, Drive.decide(g, 2, 0, c)), "anti", "no Revert in battle (EXE)")
	c.st.cmd = false; check.eq(select(2, Drive.decide(g, 2, 0, c)), "anti", "the grey row comes before the motion's gate")
	c.battle = false; check.eq(select(2, Drive.decide(g, 2, 0, c)), "busy")
	c.st.cmd = true; check.eq(Drive.decide(g, 2, 0, c), true, "out of battle")
	Drive.enter(g, 1, 1); c.battle = true
	check.eq(Drive.decide(g, 2, 0, c), true, "Valor reverts in battle")
end)

-- ---------------------------------------------------------------- Anti Form in the Drive list (decided, 2026-12-26)
check.run("decide_anti_picked: with the wish and the switch it is asked like any form, for 3 bars; the reasons in the old order", function()
	local g = Drive.new(9); g.pts = 300
	local c = { st = { cmd = true }, seq = 0, done = 0, data = true, enabled = true, battle = true, pick = true }
	check.eq(Drive.decide(g, 1, 6, c), true, "3 bars pay it")
	g.pts = 299; check.eq(select(2, Drive.decide(g, 1, 6, c)), "bars")
	c.st.cmd = false; check.eq(select(2, Drive.decide(g, 1, 6, c)), "busy"); c.over = true; check.eq(select(2, Drive.decide(g, 1, 6, c)), "over")
	c.data = false; check.eq(select(2, Drive.decide(g, 1, 6, c)), "nodata"); c.enabled = false; check.eq(select(2, Drive.decide(g, 1, 6, c)), "off")
	c.pick = false; check.eq(select(2, Drive.decide(g, 1, 6, c)), "nomenu")
end)

check.run("decide_anti_picked_revert: his own choice goes back in a fight too, through the motion's gate as every form; the mark ends with the form", function()
	local g = Drive.new(9); g.pts = 750; Drive.spend(g, 3, true)
	check.eq(g.pts, 450); check.eq(g.chosen, true); Drive.enter(g, 6); check.eq(g.chosen, true); check.eq(g.total, 3600, "as long as any Anti Form")
	local c = { st = { cmd = true }, seq = 0, done = 0, battle = true }
	check.eq(Drive.decide(g, 2, 0, c), true); c.st.cmd = false; check.eq(select(2, Drive.decide(g, 2, 0, c)), "busy"); c.st.cmd = true
	Drive.follow(g, { revert = "queue" }); check.eq(g.chosen, nil)
	g.pts = 900; Drive.spend(g, 9); Drive.enter(g, 6); check.eq(g.chosen, nil); check.eq(select(2, Drive.decide(g, 2, 0, c)), "anti", "a surprise: KH2's rule")
	Drive.revert(g); g.pts = 340; Drive.spend(g, 3, true); check.eq(Drive.refund(g), 300); check.eq(g.pts, 340); check.eq(g.chosen, nil)
end)
