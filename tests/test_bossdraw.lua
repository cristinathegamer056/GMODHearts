-- Tests for core/bossdraw.lua (plan 3 Task 3): what a client needs to draw the boss (motion slot + set, the frame on the
-- actor clock, the parts KH2 scales to zero, the soft bone scale) and when the server sends a new motion record.
local check = require("lib.check")
local BossDraw = require("kh2sora.core.bossdraw")
local BossObj = require("kh2sora.core.bossobj")

-- a gen-shaped def (builder/gmod/bossdata.py): set 1 slots 0 / 201, the hooked set 161 with its own 0 and a `same` 1
local function def()
	return {
		motions = { [0] = { len = 212, loop_top = 0 }, [1] = { len = 76, loop_top = 0 }, [201] = { len = 266, loop_top = 266 } },
		motion_sets = { [161] = { [0] = { len = 78, loop_top = 18 }, [1] = { len = 76, loop_top = 0, same = true } } },
	}
end

check.run("test_bossdraw_entry_and_sequence", function()
	local d = def()
	local m, set = BossDraw.entry(d, 0, nil)
	check.eq(m.len, 212); check.eq(set, 1)
	m, set = BossDraw.entry(d, 0, 161)
	check.eq(m.len, 78, "the hooked set first"); check.eq(set, 161)
	m, set = BossDraw.entry(d, 1, 161)
	check.eq(set, 1, "a `same` slot draws set 1's sequence")
	m, set = BossDraw.entry(d, 201, 161)
	check.eq(m.len, 266, "not in the hooked set: set 1"); check.eq(set, 1)
	check.eq(BossDraw.entry(d, 44, 161), nil, "in neither set")
	check.eq(BossDraw.seq(0, 1), "p000"); check.eq(BossDraw.seq(0, 161), "p000_161"); check.eq(BossDraw.seq(212, 161), "p212_161")
end)

check.run("test_bossdraw_now_from_the_object", function()
	local o = BossObj.new(def())
	check.eq(BossDraw.now(o), nil, "no motion yet")
	BossObj.motion_start(o, 201, 0, 0)
	local st = BossDraw.now(o)
	check.eq(st.slot, 201); check.eq(st.set, 1); check.eq(st.speed, 1)
	check.eq(st.frame, 1, "KH2's frame 0 at speed 1 is drawn as 1 (its first step lands on 2, fix round 1)")
	o.motion.hook = 161
	BossObj.motion_start(o, 0, 10, 5) -- a blend: KH2 runs t 2 -> 10 first, the new motion waits at its start frame
	st = BossDraw.now(o)
	check.eq(st.set, 161); check.eq(st.frame, 5, "held at the start frame during the blend"); check.eq(st.speed, 0)
	o.motion.speed = 0.5
	o.motion.blend = 0; o.motion.t = 30
	st = BossDraw.now(o)
	check.eq(st.frame, 30); check.eq(st.speed, 0.5)
end)

check.run("test_bossdraw_anchor_only_on_a_change", function()
	local d = def()
	local st = { slot = 201, set = 1, frame = 0, speed = 1 }
	local rec = BossDraw.anchor(d, nil, st, 10)
	check.eq(rec.slot, 201); check.eq(rec.start, 10); check.eq(rec.f0, 0)
	-- one KH2 frame later the motion moved 2 (EXE: 0 -> 2), the clock said 1: off by 1 -> a new record
	local r2 = BossDraw.anchor(d, rec, { slot = 201, set = 1, frame = 2, speed = 1 }, 10 + 1 / 60)
	check.eq(r2 ~= nil, true, "re-anchored"); check.eq(r2.f0, 2)
	-- then it runs with the clock: no record
	check.eq(BossDraw.anchor(d, r2, { slot = 201, set = 1, frame = 62, speed = 1 }, 11 + 1 / 60), nil)
	check.eq(BossDraw.anchor(d, r2, { slot = 201, set = 1, frame = 62.3, speed = 1 }, 11 + 1 / 60), nil, "under TOL")
	-- a loop seam: 0 loops whole (212 -> 0); the clock and the object agree across it
	local r0 = BossDraw.anchor(d, nil, { slot = 0, set = 1, frame = 211.8, speed = 1 }, 20)
	check.eq(BossDraw.anchor(d, r0, { slot = 0, set = 1, frame = 0.2, speed = 1 }, 20 + 0.4 / 60), nil, "across the seam")
	check.eq(BossDraw.anchor(d, r0, { slot = 0, set = 161, frame = 0.2, speed = 1 }, 20 + 0.4 / 60) ~= nil, true, "set change")
	check.eq(BossDraw.anchor(d, r0, { slot = 0, set = 1, frame = 0.2, speed = 0.5 }, 20 + 0.4 / 60) ~= nil, true, "speed change")
	check.eq(BossDraw.anchor(d, r0, nil, 21), nil, "no motion: the record stays")
end)

check.run("test_bossdraw_frame_on_the_client", function()
	local d = def()
	local rec = { slot = 0, set = 161, start = 10, f0 = 0, speed = 1 }
	local f, m = BossDraw.frame(d, rec, 11)
	check.near(f, 60, 1e-9); check.eq(m.len, 78)
	check.near(BossDraw.frame(d, rec, 12), 18 + (120 - 78) % 60, 1e-9, "wraps to loop_top 18")
	check.eq(BossDraw.frame(d, { slot = 44, set = 1, start = 10, f0 = 0, speed = 1 }, 11), nil, "unknown slot")
end)

-- scaleparts (builder/gmod/actor.py): events = {[slot] = {[GFR] = {{id, on}, ..}}}, set 2's under sets[161]
local SP = {
	groups = { [1] = { name = "hide1", model = "boss/roxas", part = 1, bodygroup = 1 } },
	events = { [0] = { [0] = { { 1, true } } }, [201] = { [0] = { { 1, true } }, [100] = { { 1, false } }, [120] = { { 1, true } } } },
	soft = { [201] = { b212 = { min = 0.0031, max = 1.129, frames = { { 175, 177 } }, f = { 1, 1, 1, 0.5, 1, 1, 0.25, 1, 1 } } } },
	sets = { [161] = { events = { [0] = { [0] = { { 1, false } } } }, soft = {} } },
}
SP.soft[201].b212.from = 175

check.run("test_bossdraw_parts_from_the_events", function()
	check.eq(BossDraw.parts(SP, 0, 1, 50)[1], true, "set 1 p000: shown")
	check.eq(BossDraw.parts(SP, 0, 161, 50)[1], false, "set 2's own p000: hidden")
	check.eq(BossDraw.parts(SP, 201, 1, 99.9)[1], true)
	check.eq(BossDraw.parts(SP, 201, 1, 100)[1], false, "off from GFR 100")
	check.eq(BossDraw.parts(SP, 201, 1, 130)[1], true, "back at 120")
	check.eq(BossDraw.parts(SP, 7, 1, 0)[1], true, "a slot with no events: every group shown")
	check.eq(BossDraw.parts(nil, 0, 1, 0)[1], nil, "no scaleparts: nothing")
end)

check.run("test_bossdraw_soft_scale_per_frame", function()
	local s = BossDraw.soft(SP, 201, 1, 176.5)
	check.near(s.b212[1], 0.375, 1e-9, "between 176 (0.5) and 177 (0.25)")
	check.near(s.b212[2], 1, 1e-9)
	check.eq(BossDraw.soft(SP, 201, 1, 170).b212, nil, "before its keys: none (the bone is reset)")
	check.near(BossDraw.soft(SP, 201, 1, 177.5).b212[1], 0.25, 1e-9, "the last key holds to the next frame")
	check.eq(next(BossDraw.soft(SP, 0, 1, 10)), nil, "no soft bones in p000")
end)

check.run("test_bossdraw_no_motion_freezes", function()
	local d = def()
	d.motions_exact = true
	local o = BossObj.new(d)
	BossObj.motion_start(o, 201, 0, 0)
	for _ = 1, 10 do BossObj.tick(o, 1) end
	BossObj.motion_start(o, 44, 0, 0)
	local st = BossDraw.now(o)
	check.eq(st.slot, 201); check.eq(st.speed, 0, "held where it stopped"); check.near(st.frame, o.motion.t, 1e-9)
end)

-- Fix round 1: KH2's first step from 0 lands on 2 (EXE), so frame 0 at speed 1 is drawn as 1 (continuous
-- 0 -> 2 over the first frame, as core/clock.lua Clock.kh2): the record then fits the next frame and is not sent again
check.run("test_bossdraw_first_step_needs_one_record", function()
	local d = def()
	local o = BossObj.new(d)
	BossObj.motion_start(o, 201, 0, 0)
	local rec = BossDraw.anchor(d, nil, BossDraw.now(o), 10)
	check.eq(rec.f0, 1, "drawn 1 for KH2's 0")
	for k = 1, 5 do
		BossObj.tick(o, 1)
		check.eq(BossDraw.anchor(d, rec, BossDraw.now(o), 10 + k / 60), nil, "frame " .. k .. ": no new record")
	end
	check.near(o.motion.t, 6, 1e-9)
end)

-- D-BOSS-56: his script hides his Keyblades (obj_hide_part 1 and 2) when Sora has them; no motion may show them again
check.run("hidden parts go with the record, whatever the motion says of them", function()
	local d = def()
	local o = BossObj.new(d)
	BossObj.motion_start(o, 201, 0, 0)
	local rec = BossDraw.anchor(d, nil, BossDraw.now(o), 10)
	check.eq(rec.hide, 0)
	o.parts_hidden[1], o.parts_hidden[2] = true, true
	local r2 = BossDraw.anchor(d, rec, BossDraw.now(o), 10)
	check.eq(r2 ~= nil and r2.hide, 1, "the same motion: a new record for it"); check.eq(BossDraw.anchor(d, r2, BossDraw.now(o), 10), nil, "once")
	o.parts_hidden[1], o.parts_hidden[2] = nil, nil
	check.eq(BossDraw.anchor(d, r2, BossDraw.now(o), 10).hide, 0)
	local sp = { groups = { [1] = {} }, events = { [201] = { [0] = { { 1, true } }, [5] = { { 1, true } } } } }
	check.eq(BossDraw.parts(sp, 201, 1, 9)[1], true); check.eq(BossDraw.parts(sp, 201, 1, 9, 1)[1], false); check.eq(BossDraw.parts(sp, 201, 1, 9, 0)[1], true)
end)

-- Fix round 1: a slot in neither set during a blend holds the blend's start frame (m.t is the blend counter then)
check.run("test_bossdraw_no_motion_in_a_blend", function()
	local d = def()
	d.motions_exact = true
	local o = BossObj.new(d)
	BossObj.motion_start(o, 201, 10, 40)
	BossObj.tick(o, 1); BossObj.tick(o, 1)
	BossObj.motion_start(o, 44, 0, 0)
	local st = BossDraw.now(o)
	check.eq(st.frame, 40, "the held start frame, not the blend counter " .. o.motion.t); check.eq(st.speed, 0)
end)

-- plan 3 Task 7: the sync probe line (tools/actor_sync.py), the same on the server and each client: the frame at the mark
-- from the record, the slot's loop span (len - loop_top; 0 = no loop), the place given
check.run("Task 7: BossDraw.probe: ACTOR line at a mark (frame from the record, span, place)", function()
	local d = def()
	local rec = { slot = 0, set = 1, start = 10, f0 = 0, speed = 1 }
	check.eq(BossDraw.probe("sv", 42, d, rec, 11, 1, 2, 3),
		"ACTOR side=sv ent=42 owner=0 slot=0 frame=60.0 pos=1.0,2.0,3.0 t=11.00 span=212")
	local r2 = { slot = 201, set = 1, start = 10, f0 = 5, speed = 0.5 }
	check.eq(BossDraw.probe("cl", 42, d, r2, 12, 0, 0, 0),
		"ACTOR side=cl ent=42 owner=0 slot=201 frame=65.0 pos=0.0,0.0,0.0 t=12.00 span=0")
	check.eq(BossDraw.probe("cl", 42, d, nil, 12, 0, 0, 0), nil)
end)

-- D-BOSS-563: Larxene's new bodies were seen for two or three pictures before their portal
check.run("a fade of one frame shows no part of itself: a new body made unseen is never seen, one told again to go stays gone, one that was there goes with that frame", function()
	local out, back, q = BossDraw.fade_code(0, 0), BossDraw.fade_code(1, 0), {}
	BossDraw.fades(q, 100, out)
	for _, g in ipairs({ -2, -0.5, 0, 0.4, 1, 3 }) do check.eq(BossDraw.alpha(q, 100 + g / 60), 0, "new, frame " .. g) end
	BossDraw.fades(q, 101, out)
	for g = -1, 2, 0.25 do check.eq(BossDraw.alpha(q, 101 + g / 60), 0, "again, frame " .. g) end
	BossDraw.fades(q, 102, back)
	for g = -1, 2, 0.25 do check.eq(BossDraw.alpha(q, 102 + g / 60), g < 1 and 0 or 1, "in, frame " .. g) end
	q = {}; BossDraw.fades(q, 0, 0); BossDraw.alpha(q, 50); BossDraw.fades(q, 100, out)
	for g = -1, 2, 0.25 do check.eq(BossDraw.alpha(q, 100 + g / 60), g < 1 and 1 or 0, "he was there, frame " .. g) end
end)

-- plan 4 Task 3 (blend-turn.md A / Fix 2): KH2 cross-fades a blended start (blend b > 2, EXE) from a frozen
-- snapshot of the old pose (+0x120, EXE) to the new motion held at its start frame (+0x128), weight t / b for
-- t = 2 .. b (EXE). The client draws it with the model's fade-in variant: p<slot>[_set]_b8 /
-- _b16 (builder/gmod/qc.py BLENDS), so the record carries the start's blend for the motion's whole life
check.run("Task 3: BossDraw.seq picks the blend variant", function()
	check.eq(BossDraw.seq(202, 1, 0), "p202", "a cut")
	check.eq(BossDraw.seq(202, 1, nil), "p202", "no blend given")
	check.eq(BossDraw.seq(202, 1, 2), "p202", "<= 2 is a cut (EXE = 2.0)")
	check.eq(BossDraw.seq(202, 1, 8), "p202_b8")
	check.eq(BossDraw.seq(202, nil, 8), "p202_b8")
	check.eq(BossDraw.seq(212, 161, 8), "p212_161_b8", "the hooked set's own motion")
	check.eq(BossDraw.seq(202, 1, 3), "p202_b8"); check.eq(BossDraw.seq(202, 1, 12), "p202_b8")
	check.eq(BossDraw.seq(202, 1, 13), "p202_b16"); check.eq(BossDraw.seq(202, 1, 16), "p202_b16")
	check.eq(BossDraw.seq(0, 161, 16), "p000_161_b16")
end)

check.run("Task 3: the object keeps the start's blend; BossDraw.now carries it", function()
	local o = BossObj.new(def())
	BossObj.motion_start(o, 201, 8, 0)
	check.eq(o.motion.blend0, 8)
	local st = BossDraw.now(o)
	check.eq(st.blend, 8); check.eq(st.speed, 0, "held at the start frame while KH2 fades")
	BossObj.tick(o, 1) -- the start frame (fresh)
	for _ = 1, 6 do BossObj.tick(o, 1) end -- t 2 -> 8: the blend is over
	st = BossDraw.now(o)
	check.eq(o.motion.blend, 0, "the blend counter is done"); check.eq(st.speed, 1)
	check.eq(st.blend, 8, "the motion keeps its start's blend (the sequence must not change mid-fade)")
	BossObj.motion_start(o, 0, 0, 0)
	check.eq(BossDraw.now(o).blend, 0, "a cut")
	BossObj.motion_start(o, 0, 2, 0)
	check.eq(BossDraw.now(o).blend, 0, "blend 2 is a cut too")
	BossObj.motion_start(o, 1, 16, 0)
	check.eq(BossDraw.now(o).blend, 16)
end)

check.run("Task 3: the record carries the blend; the continuation keeps it; a blend change re-anchors", function()
	local d = def()
	local o = BossObj.new(d)
	BossObj.motion_start(o, 0, 0, 0)
	BossObj.tick(o, 1)
	local rec = BossDraw.anchor(d, nil, BossDraw.now(o), 10)
	check.eq(rec.blend, 0)
	BossObj.motion_start(o, 201, 8, 0) -- a blended start (202-style)
	local recs, t = {}, 10
	rec = BossDraw.anchor(d, rec, BossDraw.now(o), t); recs[1] = rec -- (the script starts it after the frame's tick)
	for k = 1, 12 do
		t = 10 + k / 60
		BossObj.tick(o, 1) -- as sv_boss.lua: the KH2 frame, then its record
		local r = BossDraw.anchor(d, rec, BossDraw.now(o), t)
		if r then rec = r; recs[#recs + 1] = r end
	end
	check.eq(#recs, 2, "the held start, then the continuation")
	check.eq(recs[1].slot, 201); check.eq(recs[1].speed, 0); check.eq(recs[1].blend, 8)
	check.eq(recs[2].speed, 1); check.eq(recs[2].blend, 8, "the continuation keeps _b8")
	check.near(recs[2].start - recs[1].start, 6 / 60, 1e-9, "KH2's fade: (b - 2) / 60 = 0.1 s for b = 8")
	-- the same slot / set / speed, only the blend differs (another start of the same motion): a new record
	local r3 = BossDraw.anchor(d, { slot = 201, set = 1, start = 20, f0 = 1, speed = 1, blend = 0 },
		{ slot = 201, set = 1, frame = 1, speed = 1, blend = 8 }, 20)
	check.eq(r3 ~= nil and r3.blend, 8)
end)

-- Bodies whose switched parts are bodygroups (gen scaleparts.parts: Xigbar's 18 guns, arms ..): each part goes by itself
check.run("a body with switched parts: the record says which are off, each a bodygroup of its model; all of it hidden: all off", function()
	local SW = { models = { "boss/x", "boss/x_2" }, parts = { [0] = { { model = "boss/x", part = 1, bodygroup = 0 }, { model = "boss/x_2", part = 2, bodygroup = 0 } }, [1] = { { model = "boss/x", part = 1, bodygroup = 1 } },
		[18] = { { model = "boss/x", part = 1, bodygroup = 18 } } } }
	local d = def(); d.parts = SW.parts
	local o = BossObj.new(d)
	check.eq(o.def.parts, SW.parts)
	BossObj.motion_start(o, 201, 0, 0)
	local function hide() return BossDraw.now(o).hide end
	check.eq(hide(), 0)
	local a = BossDraw.switched(SW, 0); check.eq(#a, 4); for _, r in ipairs(a) do check.eq(r.on, true) end
	o.parts_hidden[1] = true; local one = hide(); o.parts_hidden[18] = true; local two = hide()
	check.eq(one ~= 0 and one ~= 1 and two ~= one, true); check.eq(two < 2 ^ 31, true, "a NetworkVar Int")
	local function off(h) local l = {}; for _, r in ipairs(BossDraw.switched(SW, h)) do if not r.on then l[#l + 1] = r.model .. ":" .. r.part .. "/" .. r.bodygroup end end table.sort(l); return table.concat(l, " ") end
	check.eq(off(one), "boss/x:1/1"); check.eq(off(two), "boss/x:1/1 boss/x:1/18")
	check.eq(BossDraw.parts({ groups = { [1] = {} } }, 0, 1, 0, two)[1], true, "a part off is not all of him")
	o.parts_hidden[1], o.parts_hidden[18], o.hidden = nil, nil, true
	check.eq(off(hide()), "boss/x:1/0 boss/x:1/1 boss/x:1/18 boss/x_2:2/0")
	o.hidden = false; check.eq(hide(), 0); check.eq(BossDraw.switched({}, 1), nil, "a body without: nothing")
end)
