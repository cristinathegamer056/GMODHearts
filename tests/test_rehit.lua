-- Tests for core/rehit.lua (aircombo2 task 4): KH2's per-target hit timers (4 slots) and the SubId rows of a repeat hit.
-- Rule: EXE (Dusklight abilair 8.1); the timer runs 1 per swing GFR (GUESS, spec). Rows:
-- tests/fixtures/combat_ref.lua atkp 909 / 915 / 1131 / 1882 (DATA 00battle atkp via research air-finishers.md 3).
-- Expected hit GFRs: research air-finishers.md 3 "Most hits possible in one swing if contact holds".
local check = require("lib.check")
local Rehit = require("kh2sora.core.rehit")
local Params = require("kh2sora.core.params")
local atkp = require("fixtures.combat_ref").atkp

-- one still target touched by every GFR of the window; Loco steps of 2 GFR (f0 = 0, 2, 4 ... covering f0+1..f0+2) up to
-- the window's end (not in it: EXE); per step the first g Rehit.can allows lands. Returns the hit GFRs and SubIds.
local function sim(win, atk)
	local book, key = Rehit.new(), "1:1:1"
	local gs, subs = {}, {}
	local f0 = 0
	while f0 < win[2] do
		for g = f0 + 1, f0 + 2 do
			if g >= win[1] and g < win[2] then
				local n = Rehit.can(book, key, g)
				if n then
					local row, sub = Rehit.row(atk, n)
					Rehit.land(book, key, g, row.interval or 0)
					gs[#gs + 1], subs[#subs + 1] = g, sub
					break
				end
			end
		end
		f0 = f0 + 2
	end
	return gs, subs
end

local function eqlist(got, want, what)
	check.eq(#got, #want, what .. " count")
	for i = 1, #want do check.eq(got[i], want[i], what .. "[" .. i .. "]") end
end

check.run("test_sweep_hits", function()
	local g, s = sim({ 4, 40 }, atkp[909])
	eqlist(g, { 4, 14, 28 }, "sweep gfr")
	eqlist(s, { 0, 1, 1 }, "sweep sub")
end)

check.run("test_spiral_hits", function()
	eqlist((sim({ 14, 55 }, atkp[1131])), { 14, 26, 40, 54 }, "spiral gfr")
end)

check.run("test_dive_hits", function()
	eqlist((sim({ 8, 48 }, atkp[1882])), { 8, 16, 24, 32, 40 }, "dive gfr: five, GFR 48 is out")
end)

check.run("test_finish_once", function()
	eqlist((sim({ 18, 31 }, atkp[915])), { 18 }, "finish gfr (Interval 0)")
end)

check.run("test_row_pick", function()
	check.eq(Rehit.row(atkp[909], 0).power, 65, "n 0 -> SubId 0")
	check.eq(Rehit.row(atkp[909], 1).power, 25, "n 1 -> SubId 1")
	check.eq(Rehit.row(atkp[909], 5).power, 25, "n 5 -> SubId min(5, last) = 1")
	local plain = { power = 100, react = 3 }
	check.eq(Rehit.row(plain, 0), plain, "no subs -> itself")
	check.eq(Rehit.row(plain, 3), plain, "no subs, n 3 -> itself")
	check.eq(select(2, Rehit.row(atkp[909], 5)), 1, "index returned: min(5, last)")
	check.eq(select(2, Rehit.row(plain, 3)), 0, "no subs -> index 0")
	check.eq(select(2, Rehit.row({ subs = {} }, 2)), 0, "empty subs -> index 0")
end)

check.run("test_rehit_first_and_timer", function()
	local b = Rehit.new()
	check.eq(Rehit.can(b, "k", 4), 0, "first")
	Rehit.land(b, "k", 4, 10)
	check.eq(Rehit.can(b, "k", 13), nil, "timer runs")
	check.eq(Rehit.can(b, "k", 14), 1, "timer out at g + interval")
	check.eq(Rehit.can(b, "other", 5), 0, "another key: its own slot")
end)

-- master review I3 (EXE): every landed hit sets the attack's own "has hit" mark; only a row with
-- Interval > 0 takes one of the 4 timer slots, and the mark goes when that timer ends. A full table stores nothing.
check.run("test_rehit_full_table_stores_nothing", function()
	check.eq(Params.rehitSlots.value, 4, "4 slots")
	local b = Rehit.new()
	for i = 1, 5 do
		check.eq(Rehit.can(b, "k" .. i, 10), 0, "k" .. i .. " first")
		Rehit.land(b, "k" .. i, 10, 20, 100)
	end
	for i = 1, 4 do check.eq(Rehit.can(b, "k" .. i, 30), 1, "k" .. i .. ": its timer ran out") end
	check.eq(Rehit.can(b, "k5", 1000), nil, "k5 found no slot: never again")
end)

check.run("test_rehit_interval0_takes_no_slot", function()
	local b = Rehit.new()
	for i = 1, 9 do Rehit.land(b, "z" .. i, 10, 0, 100) end
	Rehit.land(b, "spin", 10, 20, 100)
	check.eq(Rehit.can(b, "spin", 30), 1, "nine Interval-0 hits left every slot free")
	for i = 1, 9 do check.eq(Rehit.can(b, "z" .. i, 500), nil, "z" .. i .. " never again") end
end)

check.run("test_rehit_slot_frees_on_the_clock", function()
	-- four swings were cut: their own GFR stopped, the target's timers did not
	local b = Rehit.new()
	for i = 1, 4 do Rehit.land(b, "cut" .. i, 10, 20, 100) end
	Rehit.land(b, "late", 5, 20, 119)
	check.eq(Rehit.can(b, "late", 25), nil, "GFR 119: all four still run")
	local c = Rehit.new()
	for i = 1, 4 do Rehit.land(c, "cut" .. i, 10, 20, 100) end
	Rehit.land(c, "late", 5, 20, 120)
	check.eq(Rehit.can(c, "late", 24), nil, "its own timer")
	check.eq(Rehit.can(c, "late", 25), 1, "GFR 120: a freed slot took it")
end)

check.run("test_rehit_three_spins", function()
	-- three Masters' D334 (atkp 1100, GFR 20..210, Interval 20) on one target, started 7 GFR apart, while
	-- each also landed Interval-0 windows on it and a fourth player keeps hitting it: 10 hits each, never more
	local b, hits = Rehit.new(), { 0, 0, 0 }
	for now = 0, 300 do
		for p = 1, 3 do
			local g = now - 7 * p
			if g == 1 or g == 2 then Rehit.land(b, p .. ":w" .. g, g, 0, now) end
			if p == 1 and now % 15 == 0 then Rehit.land(b, "combo" .. now, 8, 0, now) end
			if g >= 20 and g <= 210 and Rehit.can(b, "spin" .. p, g) then
				Rehit.land(b, "spin" .. p, g, 20, now)
				hits[p] = hits[p] + 1
			end
		end
	end
	for p = 1, 3 do check.eq(hits[p], 10, "player " .. p) end
end)

check.run("test_rehit_old_marks_pruned", function()
	local b = Rehit.new()
	for i = 1, 500 do Rehit.land(b, "s" .. i, 1, 0, i * 100) end
	local n = 0
	for _ in pairs(b.hit) do n = n + 1 end
	check.eq(n <= 130, true, "a long fight does not grow the book without end: " .. n)
	check.eq(Rehit.can(b, "s500", 9), nil, "the newest stay")
end)

check.run("test_rehit_new_serial", function()
	-- Review Focus 4: a Loco reset restarts the swing number; the serial in the key does not
	local b = Rehit.new()
	Rehit.land(b, "1:7:1", 18, 0)
	check.eq(Rehit.can(b, "1:7:1", 20), nil, "old swing: Interval 0, no more hits")
	check.eq(Rehit.can(b, "1:8:1", 2), 0, "next serial, same swing number: a first hit")
end)

-- finalair: a Keyblade that hits while its owner casts, and the spell, are two attack groups on one target (EXE)
check.run("test_rehit_groups_meet", function()
	local st = { group = "fire", n = 2 }
	check.eq(Rehit.meet(st, "kb", 100, false), true); check.eq(st.group, "kb"); check.eq(st.n, 1, "the count starts again"); check.eq(st.till, nil, "only a player")
	check.eq(Rehit.meet(st, "kb", 110, false), true); check.eq(st.n, 2)
	local p = {}
	check.eq(Rehit.meet(p, "right", 100, true), true); check.eq(Rehit.meet(p, "left", 100, true), false, "in the same moment: one hit")
	check.eq(p.group, "right"); check.eq(p.n, 1); check.eq(Rehit.meet(p, "left", 129, true), false)
	check.eq(Rehit.meet(p, "right", 122, true), true, "its own next one"); check.eq(Rehit.meet(p, "left", 151, true), false, "30 GFR from there")
	check.eq(Rehit.meet(p, "left", 152, true), true)
end)

-- two attacks for one window (EXE: core/rehit.lua twins)
check.run("test_rehit_twins", function()
	local T = Rehit.twins({ { 47, 60, 2033, 4 }, { 60, 73, 2034, 4 } })
	check.eq(T[1], nil); check.eq(T[2], true)
	T = Rehit.twins({ { 60, 73, 2034, 4 }, { 47, 60, 2033, 4 } }); check.eq(T[1], true, "the list's order does not count"); check.eq(T[2], nil)
	check.eq(next(Rehit.twins({ { 10, 20, 1, 4 }, { 20, 30, 2, 5 } })), nil, "another part")
	check.eq(next(Rehit.twins({ { 10, 20, 1, 4 }, { 24, 30, 2, 4 } })), nil, "it does not touch (917)")
	check.eq(next(Rehit.twins({ { 10, 20, 1, 4 }, { 20, 30, 1, 4 } })), nil, "the same attack goes on")
	check.eq(next(Rehit.twins({ { 10, 20, 1, 4 }, { 20, 21, 2, 4 } })), nil, "over before the next frame")
	check.eq(next(Rehit.twins({ { 10, -1, 1, 4 }, { 20, 30, 2, 4 } })), nil)
	check.eq(Rehit.twins({ { start = 47, stop = 60, atkp = 1, group = 4 }, { start = 60, stop = -1, atkp = 2, group = 4 } })[2], true, "a boss gen's window, open to the end")
	check.eq(Rehit.copies({ start = 60, twin = true }, 60), 1, "the second one is a frame younger"); check.eq(Rehit.copies({ start = 60, twin = true }, 61), 2)
	check.eq(Rehit.copies({ start = 60 }, 70), 1)
end)
check.run("test_rehit_key_userid", function()
	-- task 4 project decision: the key's attacker part is the player's UserID (unique per connection), not the EntIndex a
	-- reconnecting player gets back with a serial that starts over: the old record must not block the new player
	check.eq(Rehit.key(12, 7, 2), "12:7:2", "UserID:serial:window")
	local b = Rehit.new()
	Rehit.land(b, Rehit.key(12, 1, 1), 18, 0)                              -- old connection (EntIndex 1, UserID 12)
	check.eq(Rehit.can(b, Rehit.key(12, 1, 1), 20), nil, "old player: Interval 0, held")
	check.eq(Rehit.can(b, Rehit.key(13, 1, 1), 2), 0, "reconnected on the same slot, serial 1 again: a first hit")
end)
