-- core/trinity.lua: Trinity Limit for Sora alone (our notes T1). The hit windows are made up (the real ones come
-- with the player's build), everything else runs on the numbers of the core.
local check = require("lib.check")
local Trinity = require("kh2sora.core.trinity")
local MP = require("kh2sora.core.mp")

-- ---------------------------------------------------------------- may he
local function ready(t)
	local s = { on = true, ability = true, data = true, battle = true, free = true, form = 0 }
	for k, v in pairs(t or {}) do s[k] = v end
	return s
end
local function why(t) local ok, w = Trinity.can(ready(t)); check.eq(ok, nil); return w end

check.run("trinity_can", function()
	local ok, w = Trinity.can(ready()); check.eq(ok, true); check.eq(w, nil)
	check.eq(Trinity.can(ready({ form = false })), true, "no form at all")
end)

check.run("trinity_refused_with_a_reason", function()
	check.eq(why({ duel = true }), "duel", "off in duels")
	for form = 1, 6 do check.eq(why({ form = form }), "form", "Drive Form " .. form) end
	check.eq(why({ charging = true }), "charge"); check.eq(why({ battle = false }), "battle")
	check.eq(why({ on = false }), "off"); check.eq(why({ ability = false }), "ability"); check.eq(why({ data = false }), "nodata", "an old build")
	check.eq(why({ queued = true }), "queue"); check.eq(why({ running = true }), "limit"); check.eq(why({ over = true }), "over"); check.eq(why({ free = false }), "busy")
end)

check.run("trinity_refused_when_nothing_is_known", function()
	for _, s in ipairs({ {}, { on = true }, { on = true, ability = true }, { on = true, ability = true, data = true }, { on = true, ability = true, data = true, battle = true } }) do
		check.eq((Trinity.can(s)), nil)
	end
	local ok, w = Trinity.can(nil); check.eq(ok, nil); check.eq(w, "off", "the switch is missing")
end)

check.run("trinity_costs_all_mp", function()
	local m = MP.new(100)
	check.eq(Trinity.can(ready({ charging = MP.charging(m) })), true)
	check.eq(MP.spend(m, Trinity.COST), true, "MP Charge starts at once"); check.eq(m.mp, 0)
	check.eq(why({ charging = MP.charging(m) }), "charge")
	MP.set(m, 0); check.eq(Trinity.can(ready({ charging = MP.charging(m) })), true, "0 MP without MP Charge: it goes")
	check.eq(MP.below(m, Trinity.COST, true), true, "orange")
	MP.set(m, 100); check.eq(MP.below(m, Trinity.COST, true), true, "KH2 compares with 255: orange below that"); check.eq(MP.below(MP.new(999), Trinity.COST, true), false)
	check.eq(MP.below(m, MP.ALL), false, "Cure as before")
end)

-- ---------------------------------------------------------------- the course
-- plays it: Break as soon as it is there (brk), n = steps at most -> st, how many Breaks, GFR in all
local function play(boost, dt, brk, late)
	local st, n, t, wait = Trinity.start(nil, boost), 0, 0, 0
	while st.live and t < 5000 do
		wait = Trinity.offer(st) and wait + dt or 0
		Trinity.tick(st, { brk = brk and wait > (late or 0) }, dt)
		t = t + dt
		if st.ev.brk then n = n + 1 end
	end
	return st, n, t
end

check.run("trinity_one_break_two_with_combination_boost", function()
	for _, dt in ipairs({ 1, 0.5, 2, 60 / 66, 60 / 33, 6 }) do
		local st, n = play(false, dt, true); check.eq(n, 1, "without, step " .. dt); check.eq(st.live, false); check.eq(st.pass, 2)
		st, n = play(true, dt, true); check.eq(n, 2, "with, step " .. dt); check.eq(st.pass, 3)
	end
end)

check.run("trinity_clock_stands_still_until_120", function()
	local st = Trinity.start(nil, false)
	for _ = 1, 120 do Trinity.tick(st, {}, 1) end
	check.eq(st.gfr, 120); check.eq(st.time, 180, "all of it is left"); check.eq(Trinity.left(st), 1)
	Trinity.tick(st, {}, 1); check.near(st.time, 179, 1e-9)
	st = Trinity.start(nil, true); Trinity.tick(st, {}, 130); check.near(st.time, 172, 1e-9, "a step over the edge counts its part after it, x 0.8")
	st = Trinity.start(nil, false); for _ = 1, 215 do Trinity.tick(st, {}, 1) end; check.near(st.time, 85, 1e-9); check.near(Trinity.left(st), 85 / 180, 1e-9)
	Trinity.tick(st, { brk = true }, 1); check.eq(st.gfr, 0); local t = st.time
	for _ = 1, 120 do Trinity.tick(st, {}, 1) end; check.near(st.time, t, 1e-9, "again in the second pass")
end)

check.run("trinity_break_window", function()
	local st = Trinity.start(nil, false)
	for _ = 1, 214 do Trinity.tick(st, {}, 1); check.eq(Trinity.offer(st), false) end
	Trinity.tick(st, { brk = true }, 0.5); check.eq(st.ev.lost, true, "too early: the press is lost, nothing is kept"); check.eq(st.ev.brk, nil)
	Trinity.tick(st, {}, 0.5); check.eq(Trinity.offer(st), true, "from 215"); check.eq(st.ev.lost, nil, "ev is of this step only")
	Trinity.tick(st, { brk = true }, 1); check.eq(st.ev.brk, true); check.eq(st.pass, 2)
end)

check.run("trinity_break_after_the_motion", function()
	local st = Trinity.start(nil, false)
	for _ = 1, 222 do Trinity.tick(st, {}, 1) end
	check.eq(st.live, true); check.eq(st.gap, true, "the motion is over, the time is not"); check.eq(st.ev.gap, true); check.eq(Trinity.offer(st), true)
	for _ = 1, 50 do Trinity.tick(st, {}, 1); check.eq(st.ev.gap, nil, "said once"); check.eq(st.ev.ran, nil, "no motion, no hits") end; check.eq(st.live, true); check.near(st.time, 28, 1e-9)
	Trinity.tick(st, { brk = true }, 1); check.eq(st.ev.brk, true); check.eq(st.gap, nil); check.eq(st.gfr, 0); check.eq(st.live, true)
	-- a late press with Combination Boost costs the second Break
	local _, n = play(true, 1, true, 60); check.eq(n, 1)
end)

check.run("trinity_ends", function()
	local st, n, t = play(false, 1, false); check.eq(n, 0); check.eq(st.ev.ended, "done"); check.eq(t, 300, "120 + the 180 of the clock, without a Break")
	-- time 0 in the middle of a pass: that pass goes on to its end
	st = Trinity.start(nil, false); Trinity.tick(st, {}, 215); Trinity.tick(st, { brk = true }, 1)
	Trinity.tick(st, {}, 210); check.eq(st.time, 0); check.eq(st.live, true)
	Trinity.tick(st, { brk = true }, 6); check.eq(st.ev.lost, true, "no time: no Break"); check.eq(st.live, true); check.eq(st.gfr, 216)
	check.eq(Trinity.tick(st, {}, 6), false); check.eq(st.ev.ended, "done")
	check.eq(Trinity.tick(st, { brk = true }, 1), false, "over is over"); check.eq(st.ev.ended, nil, "said once"); check.eq(st.ev.brk, nil)
end)

check.run("trinity_stop", function()
	local st = Trinity.start(nil, true)
	Trinity.tick(st, {}, 50); Trinity.tick(st, { stop = true }, 1); check.eq(st.ev.stop, true); check.eq(st.live, true, "the running motion ends normally")
	Trinity.tick(st, { stop = true }, 1); check.eq(st.ev.stop, nil, "once")
	Trinity.tick(st, {}, 164); check.eq(st.gfr, 216); check.eq(Trinity.offer(st), false)
	Trinity.tick(st, { brk = true }, 1); check.eq(st.ev.brk, nil, "no more Break"); check.eq(st.pass, 1)
	check.eq(Trinity.tick(st, {}, 5), false); check.eq(st.ev.ended, "stop")
	st = Trinity.start(nil, false); Trinity.tick(st, {}, 230); check.eq(st.gap, true)
	check.eq(Trinity.tick(st, { stop = true }, 1), false, "between two passes: at once"); check.eq(st.ev.ended, "stop")
	st = Trinity.start(nil, false); Trinity.tick(st, {}, 216); Trinity.tick(st, { stop = true, brk = true }, 1); check.eq(st.ev.brk, nil, "both at once: Stop"); check.eq(st.stopped, true)
end)

check.run("trinity_cut", function()
	local st = Trinity.start({ id = 5 }, false); Trinity.tick(st, {}, 60)
	check.eq(Trinity.tick(st, { cut = "dead", brk = true }, 1), false); check.eq(st.ev.ended, "dead"); check.eq(st.live, false); check.eq(st.id, nil); check.eq(st.time > 0, true); check.eq(Trinity.left(st), 0, "no gauge after it")
end)

-- ---------------------------------------------------------------- where to
local function foe(id, x, z, t)
	local c = { id = id, x = x, y = 80, z = z, r = 30, h = 80, alive = true, kind = "npc" }
	for k, v in pairs(t or {}) do c[k] = v end
	return c
end
local HERE = { x = 0, y = 0, z = 0 }
local function open(_, to) return to.x, to.y, to.z end

check.run("trinity_warp_target", function()
	local p = Trinity.warp({ target = foe(7, 0, 600), list = { foe(1, 100, 0) }, yaw = 1 }, HERE, open)
	check.eq(p.id, 7, "his own target, not the nearest"); check.near(p.z, 455.1, 0.1, "120 cm before its body, measured from his feet"); check.near(p.x, 0, 1e-6); check.near(p.y, 0, 1e-6)
	check.near(p.yaw, 0, 1e-9); check.eq(p.stopped, false)
	p = Trinity.warp({ target = foe(7, 600, 0), yaw = 0 }, HERE, open); check.near(p.yaw, math.pi / 2, 1e-9); check.near(p.x, 455.1, 0.1)
	p = Trinity.warp({ target = foe(7, 0, 5000), yaw = 0 }, HERE, open); check.eq(p.id, 7, "a target he has is not measured")
	p = Trinity.warp({ target = foe(7, 0, 60), yaw = 0 }, HERE, open); check.near(p.z, -64.7, 0.1, "too near: backwards")
	p = Trinity.warp({ target = foe(7, 0, 0), yaw = 0.5 }, HERE, open); check.eq(p.z, 0, "in the same place: he stays"); check.eq(p.yaw, 0.5)
	p = Trinity.warp({ target = foe(7, 0, 300, { y = 480 }), yaw = 0 }, HERE, open); check.eq(p.y > 100, true, "in the air: up to it"); check.near(p.z / p.y, 300 / 400, 1e-6)
	-- a boss's part to aim at sits higher over his place than its own half height (core/actor.lua: Sephiroth up 141, h 100): on level ground Sora stays on it
	p = Trinity.warp({ target = foe(7, 0, 600, { y = 141, h = 100, up = 141 }), yaw = 0 }, HERE, open); check.near(p.y, 0, 1e-9, "from place to place: level"); check.eq(p.z > 400, true)
	p = Trinity.warp({ target = foe(7, 0, 600, { y = 241, h = 100, up = 141 }), yaw = 0 }, HERE, open); check.near(p.y / p.z, 100 / 600, 1e-9, "he floats 100")
end)

check.run("trinity_warp_nearest", function()
	local list = { foe(1, 0, 900), foe(2, 500, 0), foe(3, 200, 0, { alive = false }), foe(4, 100, 0, { kind = "prop" }), foe(5, 90, 0, { noauto = true }) }
	check.eq(Trinity.warp({ list = list, yaw = 0 }, HERE, open).id, 2)
	check.eq(Trinity.warp({ target = foe(7, 0, 100, { alive = false }), list = list, yaw = 0 }, HERE, open).id, 2, "his target is dead: the nearest")
	check.eq(Trinity.warp({ list = { foe(1, 0, 1000) }, yaw = 0 }, HERE, open).id, 1); check.eq(Trinity.warp({ list = { foe(1, 0, 1001) }, yaw = 0 }, HERE, open).id, nil, "farther than 1000")
	check.eq(Trinity.warp({ list = { foe(1, 0, 900, { y = 900 }) }, yaw = 0 }, HERE, open).id, 1, "heights do not count")
	check.eq(Trinity.warp({ list = { foe(9, 0, 400), foe(8, 400, 0) }, yaw = 0 }, HERE, open).id, 8, "as far: the lower number, the same in both realms")
end)

check.run("trinity_warp_nobody", function()
	for _, aim in ipairs({ { yaw = 0.7 }, { list = {}, yaw = 0.7 }, { target = false, list = {}, yaw = 0.7 } }) do
		local p = Trinity.warp(aim, { x = 3, y = 4, z = 5 }, function() error("nothing to ask") end)
		check.eq(p.id, nil); check.eq(p.x, 3); check.eq(p.y, 4); check.eq(p.z, 5); check.eq(p.yaw, 0.7, "forwards"); check.eq(p.stopped, false)
	end
	local st = Trinity.start(Trinity.warp({ yaw = 0 }, HERE, open), false); check.eq(st.id, nil); local _, n = play(false, 1, true); check.eq(n, 1, "the whole course all the same")
end)

check.run("trinity_warp_wall", function()
	local asked
	local function wall(from, to) asked = { from.z, to.z }; return to.x, to.y, math.min(to.z, 200) end
	local p = Trinity.warp({ target = foe(7, 0, 600), yaw = 0 }, HERE, wall)
	check.eq(asked[1], 0); check.near(asked[2], 455.1, 0.1); check.eq(p.z, 200, "before the wall, not behind it"); check.eq(p.stopped, true); check.eq(p.id, 7); check.near(p.yaw, 0, 1e-9, "he looks at it")
	p = Trinity.warp({ target = foe(7, 0, 600), yaw = 0 }, HERE, function() return nil end); check.eq(p.z, 0, "no way at all: he stays"); check.eq(p.stopped, true)
end)

-- ---------------------------------------------------------------- towards it, while it runs
check.run("trinity_home", function()
	local c = foe(7, 0, 600)
	local st = Trinity.start({ id = 7 }, false)
	local m, yaw = Trinity.home(st, HERE, c, 1); check.eq(m.z, 0, "GFR 0 is the warp's"); check.eq(yaw, nil)
	Trinity.tick(st, {}, 10)
	m, yaw = Trinity.home(st, HERE, c, 1); check.near(math.sqrt(m.x ^ 2 + m.y ^ 2 + m.z ^ 2), 30, 1e-6, "far: 30 cm a GFR"); check.near(yaw, 0, 1e-9)
	m = Trinity.home(st, HERE, c, 2); check.near(math.sqrt(m.x ^ 2 + m.y ^ 2 + m.z ^ 2), 60, 1e-6)
	m, yaw = Trinity.home(st, HERE, foe(7, 100, 0, { y = 300 }), 1); check.near(m.x, 30 * 100 / math.sqrt(100 ^ 2 + 215 ^ 2), 1e-6, "far above: also up"); check.near(yaw, math.pi / 2, 1e-9)
	m = Trinity.home(st, HERE, foe(7, 0, 100), 1); check.near(m.z, 20, 1e-9, "near: 20"); check.eq(m.y, 0, "and level"); m = Trinity.home(st, HERE, foe(7, 0, 5), 1); check.near(m.z, 5, 1e-9, "no farther than it is")
	Trinity.tick(st, {}, 130); m, yaw = Trinity.home(st, HERE, c, 1); check.eq(m.z, 0, "140: neither"); check.eq(yaw, nil)
	Trinity.tick(st, {}, 25); m = Trinity.home(st, HERE, c, 1); check.near(m.z, 20, 1e-9, "the lunge: 20, level, however far"); check.eq(m.y, 0)
	Trinity.tick(st, {}, 40); m = Trinity.home(st, HERE, c, 1); check.eq(m.z, 0)
end)

check.run("trinity_home_edges", function()
	local c = foe(7, 0, 600)
	local function at(gfr, to) local st = Trinity.start({ id = 7 }, false); Trinity.tick(st, {}, gfr); return Trinity.home(st, HERE, to or c, 1).z end
	check.eq(at(133) > 20, true, "to 134"); check.eq(at(134), 0); check.eq(at(159), 0); check.near(at(160), 20, 1e-9, "160 to 198"); check.near(at(197), 20, 1e-9); check.eq(at(198), 0)
	-- farther than 150 from his bone (85 up) to its body: straight at it with 30, nearer: level with 20
	local function ball(gap) return foe(7, 0, gap + 30, { y = 85, h = 30 }) end
	check.near(at(10, ball(151)), 30, 1e-9); check.near(at(10, ball(149)), 20, 1e-9)
	local st = Trinity.start(Trinity.warp({ yaw = 0 }, HERE, open), false); Trinity.tick(st, {}, 10)
	local m = Trinity.home(st, { x = 0, y = 0, z = 900 }, nil, 1); check.near(m.z, -20, 1e-9, "nobody: back with 20, however far"); check.eq(m.y, 0)
end)

check.run("trinity_target_gone_in_the_middle", function()
	for _, gone in ipairs({ false, foe(7, 0, 700, { alive = false }), foe(7, 0, 700, { ent = { IsValid = function() return false end } }) }) do
		local st = Trinity.start({ id = 7 }, false); Trinity.tick(st, {}, 10)
		Trinity.home(st, HERE, foe(7, 0, 600), 1); check.eq(st.id, 7)
		local m = Trinity.home(st, HERE, gone or nil, 1); check.eq(st.id, nil, "nobody"); check.eq(m.z > 0, true, "on to its last place")
		local m2, yaw = Trinity.home(st, { x = 0, y = 0, z = 595 }, gone or nil, 1); check.near(m2.z, 5, 1e-9); check.eq(yaw, nil, "there he keeps his way of looking")
		Trinity.home(st, HERE, foe(7, 900, 0), 1); check.eq(st.id, nil, "one who comes back is not taken again in this pass")
		while not Trinity.offer(st) do check.eq(Trinity.tick(st, {}, 1), true, "the motion goes on") end
		-- the Break looks for a new one
		Trinity.tick(st, { brk = true, place = function() return Trinity.warp({ list = { foe(9, 0, 500) }, yaw = 0 }, HERE, open) end }, 1)
		check.eq(st.id, 9); check.near(st.ev.warp.z, 356.0, 0.1)
	end
end)

check.run("trinity_nobody_from_the_start", function()
	local st = Trinity.start(Trinity.warp({ yaw = 0 }, HERE, open), false); Trinity.tick(st, {}, 10)
	local m, yaw = Trinity.home(st, { x = 0, y = 0, z = 50 }, nil, 1); check.near(m.z, -20, 1e-9, "held at the place he began"); check.eq(yaw, nil)
	st = Trinity.start(nil, false); Trinity.tick(st, {}, 10); m = Trinity.home(st, HERE, nil, 1); check.eq(m.x, 0); check.eq(m.z, 0)
end)

-- ---------------------------------------------------------------- the hits (made-up windows: ten, one from GFR 0)
local WIN = {}
for i = 1, 10 do WIN[i] = { (i - 1) * 20, (i - 1) * 20 + 8, 900 + i, 3, 10 * i, i } end

check.run("trinity_hits", function()
	check.eq(#Trinity.hits(0, 222), 0, "no build with them: none, and no error")
	Trinity.set_data(WIN)
	check.eq(#Trinity.hits(0, 222), 10, "ten")
	local first = {}
	for g = 0, 221 do for _, h in ipairs(Trinity.hits(g, g + 1)) do first[h.n] = first[h.n] or g; check.eq(g < h.stop, true); check.eq(h.atkp, 900 + h.n) end end
	for i = 1, 10 do check.eq(first[i], (i - 1) * 20, "hit " .. i) end
	check.eq(#Trinity.hits(8, 20), 0, "ends excluded"); check.eq(Trinity.hits(7.5, 8.5)[1].n, 1); check.eq(#Trinity.hits(5, 5), 0, "no time, no hit"); check.eq(#Trinity.hits(6, 45), 3, "a long step loses none")
	Trinity.set_data({ { start = 200, stop = -1, atkp = 5 }, { 4, 6, 7 } }); check.eq(Trinity.hits(221, 222)[1].atkp, 5, "to the end"); check.eq(Trinity.hits(0, 222)[1].atkp, 7, "in the order they come")
	Trinity.set_data(WIN)
end)

check.run("trinity_every_pass_has_all_hits", function()
	for _, dt in ipairs({ 1, 2, 60 / 66, 7 }) do
		local st, seen, n = Trinity.start(nil, true), {}, 0
		while st.live do
			Trinity.tick(st, { brk = true }, dt)
			local r, pass = st.ev.ran, st.ev.brk and st.pass - 1 or st.pass
			if r then for _, h in ipairs(Trinity.hits(r[1], r[2])) do local k = pass * 100 + h.n; if not seen[k] then seen[k], n = true, n + 1 end end end
		end
		check.eq(n, 30, "three passes, step " .. dt)
	end
	Trinity.set_data(nil); check.eq(#Trinity.hits(0, 222), 0)
end)

check.run("trinity_three_at_once", function() -- several players: nothing is shared
	local a, b, c = Trinity.start({ id = 1 }, false), Trinity.start({ id = 1 }, true), Trinity.start(nil, false)
	Trinity.tick(a, {}, 215); Trinity.tick(b, {}, 50); Trinity.tick(c, { stop = true }, 1)
	Trinity.tick(a, { brk = true }, 1); check.eq(a.pass, 2); check.eq(b.pass, 1); check.eq(b.gfr, 50); check.eq(b.stopped, nil); check.eq(b.time, 180); check.eq(c.stopped, true)
end)
