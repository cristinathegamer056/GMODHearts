-- core/ehud.lua (HUD H3 task 19): who shows KH2's enemy HP bar, the bar and the pips from GMod health, the ghost's
-- length, when the server sends
local check = require("lib.check")
local Ehud = require("kh2sora.core.ehud")

local function view(...) -- view(max, hp1, hp2, ...): the same target's health one after the other
	local a, st = { ... }, {}
	for i = 2, #a do Ehud.track(st, 5, a[i], a[1]) end
	return Ehud.view(st, {}), st
end

check.run("test_ehud_kind", function()
	local function ent(p, n, nb) return { IsPlayer = function() return p end, IsNPC = function() return n end, IsNextBot = nb ~= nil and function() return nb end or nil } end
	local m = ent(false, false, false); m.kh2sora_boss, m.kh2sora_mob = true, true; check.eq(Ehud.kind(m), "npc", "a Heartless has the enemy bar")
	check.eq(Ehud.kind(ent(true, false)), "player"); check.eq(Ehud.kind(ent(false, true)), "npc")
	check.eq(Ehud.kind(ent(false, false, true)), "nextbot"); check.eq(Ehud.kind(ent(false, false, false)), "other"); check.eq(Ehud.kind(ent(false, false)), "other")
end)
check.run("test_ehud_shows", function()
	check.eq(Ehud.shows("npc", false, false), true); check.eq(Ehud.shows("nextbot", false, false), true)
	check.eq(Ehud.shows("player", false, false), false, "pvp off"); check.eq(Ehud.shows("player", true, false), true, "pvp on")
	check.eq(Ehud.shows("player", false, true), true, "duel"); check.eq(Ehud.shows("other", true, true), false, "prop")
end)
check.run("test_ehud_bar_small", function() -- zombie 50 HP
	local b = view(50, 50)
	check.eq(b.len, 50, "1 unit per HP"); check.eq(b.bars, 1); check.eq(b.pips, 0); check.eq(b.fill, 50); check.eq(b.second, false); check.eq(b.ghost, nil)
	check.eq(view(50, 20).fill, 20)
	check.eq(view(5, 5).len, 5, "no minimum length")
end)
check.run("test_ehud_bar_guard", function() -- antlion guard 500 HP: 100 + 200 + 200
	local b = view(500, 500)
	check.eq(b.bars, 3); check.eq(b.len, 100, "top bar"); check.eq(b.fill, 100); check.eq(b.pips, 2); check.eq(b.pips_on, 2); check.eq(b.second, true)
	b = view(500, 350)
	check.eq(b.len, 200, "full frame"); check.eq(b.fill, 150); check.eq(b.pips, 2); check.eq(b.pips_on, 1); check.eq(b.second, false)
	check.eq(view(500, 400).fill, 200, "edge 400"); check.eq(view(500, 401).fill, 1, "edge 401"); check.eq(view(500, 401).len, 100)
	check.eq(view(500, 200).pips_on, 0, "last bar"); check.eq(view(500, 200).fill, 200)
	check.eq(view(200, 200).bars, 1, "200 = one bar"); check.eq(view(201, 201).len, 1); check.eq(view(201, 201).pips, 1)
end)
check.run("test_ehud_zero_max", function()
	local b = view(0, 40); check.eq(b.fill, 40); check.eq(b.len, 40); check.eq(b.bars, 1)
	b = view(0, 40, 30); check.eq(b.len, 40, "the highest health seen stays the max"); check.eq(b.fill, 30); check.eq(b.ghost, 40)
	b = view(0, 0); check.eq(b.fill, 0); check.eq(b.len, 1)
end)
check.run("test_ehud_over_max", function() check.eq(view(50, 80).fill, 50); check.eq(view(50, 80, 60).ghost, nil, "no change on the bar") end)
check.run("test_ehud_pip_cap", function()
	local b = view(5000, 5000); check.eq(b.pips, 16); check.eq(b.pips_on, 16); check.eq(b.bars, 25)
	check.eq(view(5000, 5000, 4700).pips_lost, 16, "a lost bar past the cap is not drawn")
end)
check.run("test_ehud_boss_fit", function() -- (decided, 2026-12-29: "is sephiroths health not lowering?": two fighters, 4950 HP = 25 bars)
	local function boss(max, ...)
		local st = {}
		Ehud.track(st, 1, max, max)
		for _, hp in ipairs({ ... }) do Ehud.track(st, 1, hp, max) end
		return Ehud.view(st, {}, true)
	end
	local b = boss(4950); check.eq(b.pips, 16); check.eq(b.pips_on, 16); check.eq(b.len, 200); check.eq(b.fill, 200)
	b = boss(4950, 4650); check.eq(b.pips_on, 15, "the first bar and a half lost are seen"); check.eq(b.pips_lost, 16)
	for _, max in ipairs({ 4950, 6900, 8850 }) do -- two, three, four fighters
		local last, seen = 16, 0
		for hp = max, 0, -100 do
			local on = boss(max, hp).pips_on
			check.eq(on == last or on == last - 1, true, "one after another"); if on ~= last then seen = seen + 1 end
			last = on
		end
		check.eq(last, 0); check.eq(seen, 16)
		check.eq(boss(max, 1).fill, 1, "still alive: something is left"); check.eq(boss(max, 0).fill, 0)
	end
	for hp = 3000, 0, -50 do -- alone: KH2's own, nothing changed
		local x, st = boss(3000, hp), {}
		Ehud.track(st, 1, 3000, 3000); Ehud.track(st, 1, hp, 3000)
		local y = Ehud.view(st, {})
		for k, v in pairs(y) do check.eq(x[k], v, k) end
	end
end)
check.run("test_ehud_dead", function()
	local b = view(50, 50, 0); check.eq(b.fill, 0); check.eq(b.pips_on, 0); check.eq(b.ghost, 50)
	check.eq(view(50, -12).fill, 0, "below 0")
end)
check.run("test_ehud_ghost", function()
	check.eq(view(50, 50, 25).ghost, 50, "HP before the hit")
	local b, st = view(50, 50, 40, 30); check.eq(b.ghost, 40, "every hit restarts it")
	Ehud.ghost_end(st); check.eq(Ehud.view(st, {}).ghost, nil)
	b = view(500, 410, 390); check.eq(b.ghost, 200, "crossed into the next bar"); check.eq(b.pips_on, 1); check.eq(b.pips_lost, 2, "pip 2 was lost")
	b = view(500, 390, 350); check.eq(b.ghost, 190); check.eq(b.pips_lost, 1, "none lost")
	b = view(500, 500, 100); check.eq(b.pips_on, 0); check.eq(b.pips_lost, 2, "two at once")
	check.eq(view(50, 50, 20, 35).ghost, nil, "a heal clears it")
end)
check.run("test_ehud_track", function()
	local st = {}
	check.eq(Ehud.track(st, 5, 50, 50), "new"); check.eq(Ehud.track(st, 5, 50, 50), nil); check.eq(Ehud.track(st, 5, 25, 50), "hit")
	check.eq(Ehud.track(st, 5, 30, 50), "heal"); check.eq(Ehud.track(st, 5, 30, 60), "max")
	Ehud.track(st, 5, 20, 60); check.eq(Ehud.track(st, 7, 10, 60), "new")
	check.eq(Ehud.view(st, {}).ghost, nil, "test_ehud_switch_resets: no ghost from the old target")
	Ehud.reset(st); check.eq(st.id, nil); check.eq(Ehud.track(st, 7, 5, 60), "new", "shown again: no ghost"); check.eq(Ehud.view(st, {}).ghost, nil)
end)
check.run("test_ehud_should_send", function()
	local last = { id = 5, hp = 50, max = 50, t = 0 }
	check.eq(Ehud.should_send(last, 0.05, 5, 40, 50), false, "too soon"); check.eq(Ehud.should_send(last, 0.101, 5, 40, 50), true)
	check.eq(Ehud.should_send(last, 0.5, 5, 50, 50), false, "no change"); check.eq(Ehud.should_send(last, 0.5, 5, 50, 60), true, "max")
	check.eq(Ehud.should_send(last, 0.01, 0, 0, 0), true, "gone: at once"); check.eq(Ehud.should_send(last, 0.01, 7, 30, 30), true, "switch: at once")
	check.eq(Ehud.should_send({ id = 0, hp = 0, max = 0, t = 0 }, 9, 0, 0, 0), false, "nothing locked: nothing sent")
end)

check.run("test_ehud_seen", function() -- the max the bar shows: what the entity reports, or the highest health seen if that is more
	local r = {}
	check.eq(Ehud.seen(r, 0, 0), 0, "reports nothing: no bar"); check.eq(Ehud.seen(r, 40, 0), 40); check.eq(Ehud.seen(r, 10, 0), 40); check.eq(Ehud.seen(r, 0, 0), 40, "its death")
	r = {}; check.eq(Ehud.seen(r, 1000, 100), 1000, "SetHealth alone"); check.eq(Ehud.seen(r, 990, 100), 1000, "moves from the first hit"); check.eq(Ehud.seen(r, 50, 100), 1000)
	check.eq(Ehud.seen(r, 50, 300), 300, "a new max starts again"); check.eq(Ehud.seen(r, 0, 300), 300); r = {}
	Ehud.seen(r, 150, 100); Ehud.seen(r, 0, 100); check.eq(Ehud.seen(r, 100, 100), 100, "alive again: forgotten")
	r = {}; check.eq(Ehud.seen(r, 50, 100), 100); check.eq(Ehud.seen(r, -5, 100), 100)
end)
