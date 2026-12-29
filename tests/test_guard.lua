-- Tests for core/guard.lua (guard task 1).
local check = require("lib.check")
local Guard = require("kh2sora.core.guard")
local D = Guard.DMG

check.run("window_edges", function()
	check.eq(Guard.window("guard", 5), nil, "guard 5")
	check.eq(Guard.window("guard", 6), "window", "guard 6")
	check.eq(Guard.window("guard", 36), "window", "guard 36")
	check.eq(Guard.window("guard", 37), nil, "guard 37: the end is out")
	check.eq(Guard.window("reflect", 0), "reflect", "reflect 0")
	check.eq(Guard.window("reflect", 39), "reflect", "reflect 39")
	check.eq(Guard.window("reflect", 40), nil, "reflect 40: the end is out")
end)

check.run("blockable_types", function()
	for _, t in ipairs({ D.CLUB, D.BULLET, D.SLASH, D.CRUSH }) do
		local ok = Guard.blockable(t, true)
		check.eq(ok, true, "type " .. t)
	end
	for _, t in ipairs({ D.BLAST, D.BURN, D.FALL, D.DROWN }) do
		local ok, why = Guard.blockable(t, true)
		check.eq(ok, false, "type " .. t)
		check.eq(why, "unblockable", "why " .. t)
	end
	local ok, why = Guard.blockable(D.BULLET, false)
	check.eq(ok, false, "nosource")
	check.eq(why, "nosource", "nosource why")
	ok, why = Guard.blockable(bit.bor(D.BULLET, D.BLAST), true)
	check.eq(ok, false, "bullet|blast")
	check.eq(why, "unblockable", "bullet|blast why")
end)

check.run("front", function()
	local function at(deg)
		local a = math.rad(deg)
		return { x = math.sin(a) * 100, y = math.cos(a) * 100 }
	end
	local o = { x = 0, y = 0 }
	check.eq(Guard.in_front(0, o, at(180), 180), true, "a 180 deg row = all round")
	check.eq(Guard.in_front(0, o, at(60), 45), false, "an own cone")
	check.eq(Guard.in_front(0, o, at(0)), true, "0")
	-- DATA atkp 161 Range 120 = degrees to each side (EXE; guesses2-ghidra 10)
	for _, d in ipairs({ 91, 100, 119, -91, -119 }) do check.eq(Guard.in_front(0, o, at(d)), true, tostring(d)) end
	for _, d in ipairs({ 121, 130, -121, -130 }) do check.eq(Guard.in_front(0, o, at(d)), false, tostring(d)) end
	check.eq(Guard.in_front(0, o, at(180)), false, "180")
	-- facing rotated: yaw pi/2 faces +x
	check.eq(Guard.in_front(math.pi / 2, o, { x = 50, y = 0 }), true, "yaw 90 faces +x")
	check.eq(Guard.in_front(math.pi / 2, o, { x = -50, y = 0 }), false, "yaw 90 behind")
end)

check.run("slide", function()
	local sum = 0
	for g = 0, 68, 2 do sum = sum + Guard.slide_step(g) end
	check.near(sum, 20 * (1 - 0.9 ^ 70) / 0.1, 0.01, "70 GFR total")
	check.near(Guard.slide_step(0), 20 + 18, 1e-9, "first step")
end)

-- ---------------------------------------------------------------- guard task 4: the server's block decision
-- Sora at the origin facing KH yaw 0 (forward = +y on the {x, y} ground plane); a source ahead / behind.
local AHEAD, BEHIND = { x = 0, y = 100 }, { x = 0, y = -100 }
local function at(deg) -- a source deg off his facing (+ = towards +x)
	local a = math.rad(deg)
	return { x = math.sin(a) * 100, y = math.cos(a) * 100 }
end
local function st(mode, gfr, inv)
	return { mode = mode, gfr = gfr, inv = inv or 0, face = 0, pos = { x = 0, y = 0 } }
end
local function hit(t, src, has)
	return { type = t, has_source = has ~= false, src = src }
end

check.run("decide_window_front", function()
	local r, kind, why = Guard.decide(st("guard", 10), hit(D.BULLET, AHEAD))
	check.eq(r, "block", "result")
	check.eq(kind, "window", "kind")
	check.eq(why, nil, "why")
end)

check.run("decide_window_back", function()
	local r, kind, why = Guard.decide(st("guard", 10), hit(D.BULLET, BEHIND))
	check.eq(r, "pass", "result")
	check.eq(kind, nil, "kind")
	check.eq(why, "back", "why")
end)

check.run("decide_window_cone", function()
	for _, deg in ipairs({ 100, -100, 119, -119 }) do
		local r, kind = Guard.decide(st("guard", 10), hit(D.SLASH, at(deg)))
		check.eq(r, "block", "guard at " .. deg)
		check.eq(kind, "window")
	end
	for _, deg in ipairs({ 121, -121, 130, -130 }) do
		local r, _, why = Guard.decide(st("guard", 10), hit(D.SLASH, at(deg)))
		check.eq(r, "pass", "guard at " .. deg)
		check.eq(why, "back")
	end
end)

check.run("decide_unblockable", function()
	local r, _, why = Guard.decide(st("guard", 10), hit(D.BLAST, AHEAD))
	check.eq(r, "pass", "blast")
	check.eq(why, "unblockable", "blast why")
	r, _, why = Guard.decide(st("guard", 10), hit(D.BULLET, nil, false))
	check.eq(r, "pass", "nosource")
	check.eq(why, "nosource", "nosource why")
	-- fix round 1: in the 80 invulnerable frames every hit with a real source is taken away, any type, any side
	local kind
	r, kind = Guard.decide(st("reflect", 50, 40), hit(D.BURN, BEHIND))
	check.eq(r, "block", "burn from a source in inv")
	check.eq(kind, "invuln", "burn in inv kind")
	r, kind = Guard.decide(st("idle", 0, 2), hit(D.BLAST, AHEAD))
	check.eq(kind, "invuln", "blast in inv")
	-- no source (world / trigger_hurt): still passes in the 80 frames
	r, _, why = Guard.decide(st("reflect", 50, 40), hit(D.GENERIC, nil, false))
	check.eq(r, "pass", "nosource in inv")
	check.eq(why, "nosource", "nosource in inv why")
	-- after the 80 frames (inv 0): back to normal
	r, _, why = Guard.decide(st("idle", 0, 0), hit(D.BLAST, AHEAD))
	check.eq(why, "unblockable", "blast after inv")
end)

check.run("decide_reflect_window", function()
	local r, kind = Guard.decide(st("reflect", 0, 80), hit(D.CLUB, AHEAD))
	check.eq(r, "block", "reflect 0")
	check.eq(kind, "reflect", "reflect 0 kind") -- the Reflect window wins over the 80 frames (Loco's order)
	r, kind = Guard.decide(st("reflect", 39, 0), hit(D.CLUB, AHEAD))
	check.eq(kind, "reflect", "reflect 39")
	-- DATA atkp 162 Range 180: all round, no front test (guesses2-ghidra 10)
	for _, deg in ipairs({ 100, 130, 180, -130 }) do
		r, kind = Guard.decide(st("reflect", 10, 70), hit(D.CLUB, at(deg)))
		check.eq(r, "block", "reflect at " .. deg)
		check.eq(kind, "reflect", "kind at " .. deg)
		check.eq(Guard.repels(kind, D.CLUB, false), true)
	end
end)

check.run("decide_invuln_any_side", function()
	for _, src in ipairs({ AHEAD, BEHIND, { x = 100, y = 0 } }) do
		local r, kind = Guard.decide(st("idle", 0, 30), hit(D.SLASH, src))
		check.eq(r, "block", "invuln result")
		check.eq(kind, "invuln", "invuln kind")
	end
	-- reflect past its window, inv left: invuln, any side
	local r, kind = Guard.decide(st("reflect", 44, 2), hit(D.BULLET, BEHIND))
	check.eq(r, "block", "reflect 44 inv 2")
	check.eq(kind, "invuln", "reflect 44 inv 2 kind")
end)

check.run("decide_nowindow", function()
	local r, kind, why = Guard.decide(st("guard", 40), hit(D.BULLET, AHEAD))
	check.eq(r, "pass", "guard 40")
	check.eq(kind, nil, "guard 40 kind")
	check.eq(why, "nowindow", "guard 40 why")
	r, _, why = Guard.decide(st("guard", 4), hit(D.BULLET, AHEAD))
	check.eq(why, "nowindow", "guard 4 (before the window)")
	r, _, why = Guard.decide(st("idle", 0), hit(D.BULLET, AHEAD))
	check.eq(why, "nowindow", "idle")
	r, _, why = Guard.decide(st("guard", nil), hit(D.BULLET, AHEAD)) -- no GFR (no Loco state yet): no error
	check.eq(why, "nowindow", "gfr nil")
	r, _, why = Guard.decide(st("reflect", 40), hit(D.BULLET, AHEAD))
	check.eq(why, "nowindow", "reflect 40 inv 0")
	local a = st("fall", 10)
	a.air = true
	r, _, why = Guard.decide(a, hit(D.BULLET, AHEAD))
	check.eq(r, "pass", "air")
	check.eq(why, "air", "air why")
end)

check.run("pellets", function()
	-- a shotgun: 7 pellets in one tick, the state unchanged between them (the block applies on the next move step)
	local s = st("guard", 20)
	local blocks, queued, last = 0, 0, nil
	for _ = 1, 7 do
		local r, kind = Guard.decide(s, hit(bit.bor(D.BULLET, D.BUCKSHOT), AHEAD))
		if r == "block" then blocks = blocks + 1 end
		if Guard.should_queue(kind, 100, last, false) then
			queued = queued + 1
			last = 100
		end
	end
	check.eq(blocks, 7, "every pellet blocked")
	check.eq(queued, 1, "one Reflect queued")
	-- the next tick with the first one still pending (no move step yet): not queued again (no doubled 80 frames)
	check.eq(Guard.should_queue("window", 101, 100, true), false, "pending")
	check.eq(Guard.should_queue("window", 101, 100, false), true, "next tick, applied")
	-- only a window block starts a Reflect; reflect / invuln blocks change nothing in the Loco
	check.eq(Guard.should_queue("reflect", 5, nil, false), false, "reflect")
	check.eq(Guard.should_queue("invuln", 5, nil, false), false, "invuln")
	check.eq(Guard.should_queue(nil, 5, nil, false), false, "pass")
end)

check.run("repels", function()
	check.eq(Guard.repels("window", D.CLUB, false), true, "club window")
	check.eq(Guard.repels("reflect", D.SLASH, false), true, "slash reflect")
	check.eq(Guard.repels("window", D.BULLET, false), false, "bullet")
	check.eq(Guard.repels("window", D.CRUSH, false), false, "thrown prop")
	check.eq(Guard.repels("window", 256, true), true, "a combo swing (any type, e.g. stunstick shock)")
	check.eq(Guard.repels("invuln", D.CLUB, false), false, "invuln: the hit just does not land")
	check.eq(Guard.repels(nil, D.CLUB, true), false, "pass")
end)

-- guesses2-ghidra 10: a swing's Power-0 Type-2 windows (state.deflect = their atkp ids, file order). DATA atkp 161: Range 120,
-- RefactSelf 1 (the full Guard deflect: kind "window"); 162: Range 180, RefactSelf 2 (spark only: kind "deflect").
local function dst(...)
	local s = st("attack", 20)
	if select("#", ...) > 0 then s.deflect = { ... } end
	return s
end

check.run("deflect_162_all_round", function()
	for _, deg in ipairs({ 0, 100, -100, 130, 180 }) do
		local r, kind, why, row = Guard.decide(dst(162), hit(D.SLASH, at(deg)))
		check.eq(r, "block", "162 at " .. deg)
		check.eq(kind, "deflect", "spark only at " .. deg)
		check.eq(why, nil)
		check.eq(row, 162)
	end
end)

check.run("deflect_161_is_the_guard_deflect", function()
	for _, deg in ipairs({ 0, 100, -100, 119, -119 }) do
		local r, kind, _, row = Guard.decide(dst(161), hit(D.SLASH, at(deg)))
		check.eq(r, "block", "161 at " .. deg)
		check.eq(kind, "window", "the full deflect at " .. deg)
		check.eq(row, 161)
	end
	for _, deg in ipairs({ 121, -121, 130, 180 }) do
		local r, kind, why = Guard.decide(dst(161), hit(D.SLASH, at(deg)))
		check.eq(r, "pass", "161 at " .. deg)
		check.eq(kind, nil)
		check.eq(why, "back")
	end
	check.eq(Guard.should_queue("window", 1, 0, false), true, "queued: A321 cut in, 80 frames")
end)

check.run("deflect_both_rows", function() -- Flash Step GFR 22 holds both
	local _, kind, _, row = Guard.decide(dst(162, 161), hit(D.SLASH, at(0)))
	check.eq(kind, "deflect", "file order: 162 first")
	check.eq(row, 162)
	_, kind, _, row = Guard.decide(dst(161, 162), hit(D.SLASH, at(180)))
	check.eq(kind, "deflect", "161 does not reach behind, 162 does")
	check.eq(row, 162)
end)

check.run("deflect_rules", function()
	check.eq(Guard.repels("deflect", D.SLASH, false), true, "slash repels")
	check.eq(Guard.repels("deflect", D.BULLET, false), false, "a bullet repels nothing")
	check.eq(Guard.repels("deflect", D.BULLET, true), true, "a combo swing repels")
	for _, row in ipairs({ 161, 162 }) do
		local r, _, why = Guard.decide(dst(row), hit(D.BLAST, AHEAD))
		check.eq(r, "pass", "blast"); check.eq(why, "unblockable")
	end
	local r, _, why = Guard.decide(dst(), hit(D.SLASH, AHEAD))
	check.eq(r, "pass", "no window"); check.eq(why, "nowindow")
	local s = dst(162)
	s.inv = 10
	local _, kind = Guard.decide(s, hit(D.SLASH, AHEAD))
	check.eq(kind, "deflect", "80 frames left: the attacks still meet (EXE asks nothing about them)")
	s = st("guard", 10, 40)
	_, kind = Guard.decide(s, hit(D.SLASH, AHEAD)); check.eq(kind, "window", "a Guard put up again inside the 80 frames blocks in full")
	_, kind = Guard.decide(s, hit(D.SLASH, BEHIND)); check.eq(kind, "invuln", "from behind: the 80 frames")
	_, kind = Guard.decide(st("guard", 45, 40), hit(D.SLASH, AHEAD)); check.eq(kind, "invuln", "after its window: the 80 frames")
	check.eq(Guard.should_queue("deflect", 1, 0, false), false, "no Reflect / 80 frames / BlockSeq")
end)

-- abila guard review I1: a full deflect queued but not yet taken by the move step (state.queued = KH frames of its 80 left)
check.run("queued_block_protects", function()
	for _, base in ipairs({ st("guard", 10), dst(161) }) do
		base.queued = 80
		local _, kind = Guard.decide(base, hit(D.SLASH, AHEAD))
		check.eq(kind, "window", "a front hit as before (it still repels)")
		for _, h in ipairs({ hit(D.SLASH, BEHIND), hit(D.BLAST, AHEAD), hit(D.BURN, BEHIND) }) do
			local r
			r, kind = Guard.decide(base, h)
			check.eq(r, "block"); check.eq(kind, "invuln")
		end
		local r, _, why = Guard.decide(base, hit(D.GENERIC, nil, false))
		check.eq(r, "pass", "no source"); check.eq(why, "nosource")
		base.queued = 0
		check.eq(Guard.decide(base, hit(D.SLASH, BEHIND)), "pass", "nothing queued")
	end
end)

check.run("should_spark", function()
	check.eq(Guard.should_spark("deflect", 5, nil), true)
	check.eq(Guard.should_spark("deflect", 5, 5), false, "once a tick (pellets)")
	check.eq(Guard.should_spark("deflect", 6, 5), true)
	check.eq(Guard.should_spark("window", 5, nil), false, "the Guard spark comes with BlockSeq")
	check.eq(Guard.should_spark("reflect", 5, nil), true, "a hit in A321's own window: atkp 162 too")
	check.eq(Guard.should_spark("reflect", 5, 5), false, "once a tick")
	check.eq(Guard.should_spark("invuln", 5, nil), false)
	check.eq(Guard.should_spark(nil, 5, nil), false)
end)

-- limit task 7: Limit's Guard window (1..35), base and other forms unchanged
check.run("limit_guard_window", function()
	for g, w in pairs({ [0] = false, [1] = "window", [34] = "window", [35] = false }) do
		check.eq(Guard.window("guard", g, 3) or false, w, "limit " .. g)
	end
	for _, f in ipairs({ 0, 1, 4 }) do
		check.eq(Guard.window("guard", 5, f), nil); check.eq(Guard.window("guard", 6, f), "window"); check.eq(Guard.window("guard", 36, f), "window"); check.eq(Guard.window("guard", 37, f), nil)
	end
	check.eq(Guard.window("guard", 6), "window")
end)

-- EXE (attack type against attack type, EXE; read again in the user's Epic exe: table +EXE, test +EXE): Type 0
-- meets 0 / 2 / 3, Type 1 meets 3 only, Type 2 (161 / 162: the Guard, Reflect and deflect windows) meets 0 only.
check.run("a_type_1_attack_goes_through_every_guard_window", function()
	local function hit1(inv, o, magic)
		local st = { mode = "guard", gfr = 10, inv = inv or 0, face = 0, pos = { x = 0, y = 0 } }
		for k, v in pairs(o or {}) do st[k] = v end
		return Guard.decide(st, { type = D.CLUB, has_source = true, src = { x = 0, y = 100 }, magic = magic })
	end
	for _, o in ipairs({ {}, { mode = "reflect", gfr = 2 }, { mode = "attack", deflect = { 161, 162 } } }) do
		check.eq((hit1(0, o)), "block", "a Type 0 swing is blocked")
		local r, kind, why = hit1(0, o, true)
		check.eq(r, "pass"); check.eq(kind, nil); check.eq(why, "magic")
		r, kind = hit1(5, o, true)
		check.eq(r, "block"); check.eq(kind, "invuln", "the 80 frames refuse it (+0xD70)")
		o.queued = 80
		r, kind = hit1(0, o, true)
		check.eq(r, "block"); check.eq(kind, "invuln", "also before the move step took them")
	end
end)

-- EXE (attack type against attack type, EXE): all of Sora's spells are Type 1 and meet only Type 3; the Guard's and
-- the deflects' rows 161 / 162 are Type 2. Only +0xD70 (the 80 frames) refuses them.
check.run("a spell goes through every Guard window", function()
	local function spell(inv, o)
		local st = { mode = "guard", gfr = 10, inv = inv or 0, face = 0, pos = { x = 0, y = 0 } }
		for k, v in pairs(o or {}) do st[k] = v end
		return Guard.decide(st, { type = 0, has_source = true, src = { x = 0, y = 100 }, magic = true })
	end
	for _, o in ipairs({ {}, { mode = "reflect", gfr = 2 }, { mode = "attack", deflect = { 161, 162 } }, { mode = "run", gfr = 0 } }) do
		local r, kind, why = spell(0, o)
		check.eq(r, "pass"); check.eq(kind, nil); check.eq(why, "magic")
		r, kind = spell(5, o)
		check.eq(r, "block"); check.eq(kind, "invuln", "the 80 frames refuse it")
		o.queued = 80
		r, kind = spell(0, o)
		check.eq(r, "block"); check.eq(kind, "invuln", "also before the move step took them")
	end
end)

-- KH2's rule when two attacks meet, for the owner of the first (EXE): his own RefactSelf, the other's RefactOther
check.run("clash: RefactSelf / RefactOther", function()
	for _, c in ipairs({ { 0, 0, false, "rebound" }, { 0, 0, true, "rebound" }, { 2, 0, false, "spark" }, { 2, 0, true, "spark" },
		{ 0, 2, false, "spark" }, { 1, 0, false, "deflect" }, { 1, 0, true, "rebound" }, { 0, 1, false, "deflect" }, { 0, 1, true, "rebound" } }) do
		check.eq(Guard.clash(c[1], c[2], c[3]), c[4], c[1] .. " " .. c[2] .. " air " .. tostring(c[3]))
	end
	check.eq(Guard.clash(nil, 0, false), nil, "a build without the columns: no rule")
end)
