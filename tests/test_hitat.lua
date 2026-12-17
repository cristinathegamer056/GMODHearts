-- Tests for core/hitat.lua (the live test command kh2sora_dbg_hitat: one hit from an exact angle at an exact motion GFR).
local check = require("lib.check")
local HitAt = require("kh2sora.core.hitat")

check.run("hitat_parse", function()
	local q = HitAt.parse({ "human2", "-110", "guard", "10", "human3" })
	check.eq(q.who, "human2"); check.eq(q.deg, -110); check.eq(q.what, "guard"); check.eq(q.gfr, 10); check.eq(q.from, "human3")
	check.eq(q.dist, 55); check.eq(q.dtype, 4, "DMG_SLASH"); check.eq(q.dmg, 10)
	q = HitAt.parse({ "host", "0", "a314", "20", "npc_zombie", "80", "64", "5" })
	check.eq(q.dist, 80); check.eq(q.dtype, 64); check.eq(q.dmg, 5)
	check.eq(HitAt.parse({ "human2", "x", "guard", "10", "human3" }), nil)
	check.eq(HitAt.parse({ "human2", "0", "guard", "10" }), nil, "no attacker")
end)

check.run("hitat_due", function()
	local q = HitAt.parse({ "human2", "0", "a318", "23", "human3" })
	check.eq(HitAt.due(q, "attack", "a318", 21), false, "early")
	check.eq(HitAt.due(q, "attack", "a318", 23), true)
	check.eq(HitAt.due(q, "attack", "a318", 25), true, "a 2-GFR step over it")
	check.eq(HitAt.due(q, "attack", "a318", 26), false, "too late: waits for the next one")
	check.eq(HitAt.due(q, "attack", "a300", 23), false, "another swing")
	check.eq(HitAt.due(q, "idle", "a318", 23), false, "a swing name left over outside the attack")
	q = HitAt.parse({ "human2", "0", "reflect", "10", "human3" })
	check.eq(HitAt.due(q, "reflect", nil, 10), true)
	check.eq(HitAt.due(q, "guard", nil, 10), false)
	check.eq(HitAt.due(q, nil, nil, nil), false, "no Loco state")
end)

-- abila guard review: the same-tick option and the switch off
local function q(who, what, gfr, tick, with)
	return { who = who, what = what, gfr = gfr, tick = tick, with = with }
end
check.run("hitat_step", function()
	local at = { a = { "guard", nil, 12 }, b = { "idle", nil, 0 } }
	local log = {}
	local function state(e) local s = at[e.who]; return s[1], s[2], s[3] end
	local function fire(e) log[#log + 1] = e.n end
	local l = { q("a", "guard", 12, 0), q("a", "guard", 12, 0, true), q("a", "guard", 12, 0), q("b", "guard", 12, 0) }
	for i, e in ipairs(l) do e.n = i end
	local keep, missed = HitAt.step(l, 1, true, state, fire)
	check.eq(table.concat(log, ","), "1,2", "the pair in one tick; the next single one waits")
	check.eq(#keep, 2); check.eq(#missed, 0)
	keep, missed = HitAt.step(keep, 2, true, state, fire)
	check.eq(table.concat(log, ","), "1,2,3")
	keep, missed = HitAt.step(keep, 401, true, state, fire)
	check.eq(#keep, 0); check.eq(#missed, 1, "b never guarded")
	-- a `with` hit never fires alone: its first hit missed, so does it
	l = { q("a", "a318", 22, 0), q("a", "guard", 12, 0, true) }
	log = {}
	keep = HitAt.step(l, 1, true, state, fire)
	check.eq(#log, 0); check.eq(#keep, 2)
end)

check.run("hitat_step_off", function() -- M2: kh2sora_debug_tools 0 drops what is armed
	local n = 0
	local keep, missed = HitAt.step({ q("a", "guard", 12, 0) }, 1, false, function() return "guard", nil, 12 end, function() n = n + 1 end)
	check.eq(#keep, 0); check.eq(n, 0); check.eq(#missed, 0)
end)

check.run("hitat_parse_with", function()
	local a = { "human2", "150", "guard", "12", "human3", "55", "64", "10", "with" }
	check.eq(HitAt.parse(a).with, true); check.eq(HitAt.parse(a).dtype, 64)
	a[9] = nil
	check.eq(HitAt.parse(a).with, false)
end)

check.run("hitat_spot", function()
	local x, y, yaw = HitAt.spot(100, 200, 90, 0, 50) -- faces +y
	check.near(x, 100, 1e-9); check.near(y, 250, 1e-9); check.near(yaw, 270, 1e-9, "faces him")
	x, y = HitAt.spot(0, 0, 0, 130, 10)
	check.near(math.deg(math.atan2(y, x)), 130, 1e-9, "deg off the facing")
end)
