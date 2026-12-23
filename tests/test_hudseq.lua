-- Tests for core/hudseq.lua (HUD H1 task 3): KH2's 2D sequence player on the made-up fixture.
local check = require("lib.check")
local HudSeq = require("kh2sora.core.hudseq")
local fake = dofile("tests/fixtures/hud_fake.lua")

local function near(a, b, msg) check.near(a, b, 1e-4, msg or tostring(b)) end

check.run("test_hudseq_loop", function() -- ag 0: frames 0..9, loops from 4 (wrap into 4..9)
	local st = HudSeq.new(0)
	check.eq(HudSeq.length(fake, "gauge", 0), 10, "n")
	HudSeq.advance(st, 3 / 60); check.eq(HudSeq.frame(fake, "gauge", st), 3, "t 3")
	HudSeq.advance(st, 9 / 60); check.eq(HudSeq.frame(fake, "gauge", st), 6, "t 12")
	check.eq(st.done, false, "a loop never ends")
end)

check.run("test_hudseq_once", function() -- ag 1: noloop, frames 0..10: holds the last frame
	local st = HudSeq.new(1)
	HudSeq.advance(st, 50 / 60)
	check.eq(HudSeq.frame(fake, "gauge", st), 10, "held")
	check.eq(st.done, true, "done")
	local lp = HudSeq.new(0, true) -- once forced on a looping group: hold at n - 1
	HudSeq.advance(lp, 50 / 60)
	check.eq(HudSeq.frame(fake, "gauge", lp), 9, "forced once")
	check.eq(lp.done, true, "forced once done")
end)

check.run("test_hudseq_alpha", function() -- ag 1 anim 1: colour alpha 0 -> 1 linear over f 0..10, sprite alpha 0.5
	local q = HudSeq.quads(fake, "gauge", 1, 5)
	check.eq(#q, 2, "anims 1 + 2 draw sg 1 each")
	near(q[1].c[1][4], 0.25, "half of the sprite's 0.5")
	near(q[1].c[1][1], 1, "red stays 1")
	check.eq(q[1].blend, 0, "normal")
	check.eq(q[2].blend, 1, "additive")
	near(HudSeq.quads(fake, "gauge", 1, 0)[1].c[1][4], 0, "f 0 alpha 0")
end)

check.run("test_hudseq_quads_uv", function() -- ag 0 f 0: sg 0 (parts 0, 1) translated by (10, 20); anchor there
	local q, anchor = HudSeq.quads(fake, "gauge", 0, 0)
	check.eq(#q, 2, "two parts")
	local a = q[1] -- part 0 {-4, -4, 0, 0} sprite 0 {0, 0, 4, 4}; corners TL TR BL BR
	near(a.x[1], 6); near(a.x[2], 10); near(a.x[3], 6); near(a.x[4], 10)
	near(a.y[1], 16); near(a.y[2], 16); near(a.y[3], 20); near(a.y[4], 20)
	check.eq(a.u0, 0, "u0"); check.eq(a.v0, 0, "v0"); check.eq(a.u1, 4, "u1"); check.eq(a.v1, 4, "v1")
	check.eq(q[2].u0, 4, "sprite 1 u0"); check.eq(q[2].u1, 12, "sprite 1 u1")
	check.eq(anchor ~= nil, true, "active anim gives the anchor")
	near(anchor.x, 10); near(anchor.y, 20)
	local none = HudSeq.quads(fake, "gauge", 0, 99)
	check.eq(#none, 0, "past every anim's range: nothing (the caller picks the frame)")
end)

check.run("test_hudseq_first_anchor", function() -- DATA wi0 ag 74: row (2, 0) and icon (138, 0) both active; the words go with the row
	local t = dofile("tests/fixtures/hud_fake.lua")
	local b = t.seqs.gauge.anims[2]
	local g = t.seqs.gauge.agroups[1]
	local a = t.seqs.gauge.anims[g[1]]
	a[1], a[5], a[6] = 0x33, 2, 2
	b[1], b[5], b[6], b[3], b[4] = 0x33, 138, 138, 0, 10
	local _, an = HudSeq.quads(t, "gauge", 1, 5)
	near(an.x, 2, "the first active animation's")
end)

check.run("test_hudseq_rotate_scale", function()
	local t = dofile("tests/fixtures/hud_fake.lua")
	local a = t.seqs.gauge.anims[0]
	a[1] = 0x13 -- linear, active, no bounce (rotation on, scale on)
	a[17], a[18] = math.pi / 2, math.pi / 2
	a[19], a[20] = 2, 2
	local q = HudSeq.quads(t, "gauge", 0, 0)
	-- part 1 {0, 0, 8, 8}: TR corner (8, 0) x2 = (16, 0), turned by rz: (0, -16), + (10, 20)
	near(q[2].x[2], 10); near(q[2].y[2], 4)
end)

check.run("test_hudseq_restart", function()
	local st = HudSeq.new(1)
	HudSeq.advance(st, 50 / 60); HudSeq.frame(fake, "gauge", st)
	HudSeq.restart(st)
	check.eq(st.t, 0, "t"); check.eq(st.done, false, "done")
	HudSeq.restart(st, 0)
	check.eq(st.ag, 0, "new group")
	check.eq(#HudSeq.quads(fake, "gauge", 77, 0), 0, "unknown group: nothing")
end)

check.run("test_hudseq_memo", function() -- review important 1: the same (seq, ag, frame) allocates nothing new
	local t = dofile("tests/fixtures/hud_fake.lua")
	local q1, a1 = HudSeq.quads(t, "gauge", 0, 3)
	local q2, a2 = HudSeq.quads(t, "gauge", 0, 3)
	check.eq(rawequal(q1, q2), true, "same quad list")
	check.eq(rawequal(q1[1], q2[1]), true, "same quad table")
	check.eq(rawequal(a1, a2), true, "same anchor")
	local q3 = HudSeq.quads(t, "gauge", 0, 4)
	check.eq(rawequal(q1, q3), false, "another frame: its own list")
	local q4 = HudSeq.quads(t, "gauge", 0, 3.5)
	check.eq(rawequal(q1, q4), false, "a fractional frame is not cached as frame 3")
end)

check.run("test_hudseq_tint", function() -- the colour of the group's animation at a frame (the HP ghost / low loop)
	local c = HudSeq.tint(fake, "gauge", 1, 5)
	near(c[1], 1, "r"); near(c[4], 0.5, "alpha 0 -> 1 halfway")
	check.eq(rawequal(c, HudSeq.tint(fake, "gauge", 1, 5)), true, "memoised")
	check.eq(HudSeq.tint(fake, "gauge", 1, 50), nil, "past the last animation: nothing")
	check.eq(HudSeq.tint(fake, "gauge", 77, 0), nil, "no such group")
	collectgarbage(); local k = collectgarbage("count")
	for f = 100, 20000 do HudSeq.tint(fake, "gauge", 1, f) end
	collectgarbage(); check.eq(collectgarbage("count") - k < 1, true, "M1: frames without a colour are not stored")
end)

-- menu looks task 5: some looks have very long loops (DATA lk0 title 6001 frames: 38 MB when every frame was kept)
local function long(n) -- ag 0 = one animation over n frames, moving 1 unit a frame
	local t = dofile("tests/fixtures/hud_fake.lua")
	local a = t.seqs.gauge.anims[0]
	a[4], a[6] = n - 1, a[5] + n - 1
	for i = 1, #t.seqs.gauge.anims do t.seqs.gauge.anims[i][4] = math.min(t.seqs.gauge.anims[i][4], n - 1) end
	t.seqs.gauge.agroups[0][5], t.seqs.gauge.agroups[0][6] = 0, 0
	return t
end

check.run("test_hudseq_long_loop_memory", function()
	local t = long(6001)
	for f = 0, 500 do HudSeq.quads(t, "gauge", 0, f) end -- warm (LuaJIT's own compiled code counts too)
	collectgarbage(); collectgarbage()
	local k0 = collectgarbage("count")
	for f = 0, 6000 do HudSeq.quads(t, "gauge", 0, f) end
	collectgarbage(); collectgarbage()
	local kept = collectgarbage("count") - k0
	check.eq(kept < 300, true, string.format("%.0f KB kept after the whole loop", kept)) -- every frame kept = MBs; LuaJIT code alone varies up to about 100 KB
	collectgarbage("stop")
	k0 = collectgarbage("count")
	for f = 0, 600 do HudSeq.quads(t, "gauge", 0, f) end
	local made = (collectgarbage("count") - k0) / 601
	collectgarbage("restart")
	check.eq(made < 0.25, true, string.format("%.3f KB of new tables a frame", made))
end)

check.run("test_hudseq_long_loop_right", function() -- a reused table holds the new frame, and says so (gen)
	local t, u = long(1000), long(1000)
	local got, gen = {}, {}
	for f = 0, 40 do
		local q, an = HudSeq.quads(t, "gauge", 0, f)
		for i = 1, #q do
			check.eq(gen[q[i]] ~= q[i].gen, true, "a rewritten quad has another gen")
			gen[q[i]] = q[i].gen
		end
		got[f] = { q[1].x[1], q[1].y[4], q[1].c[1][4], q[1].u1, #q, an.x }
	end
	for f = 40, 0, -1 do
		local q, an = HudSeq.quads(u, "gauge", 0, f)
		for i, v in ipairs({ q[1].x[1], q[1].y[4], q[1].c[1][4], q[1].u1, #q, an.x }) do near(v, got[f][i], "f " .. f .. " value " .. i) end
	end
	local a, b = HudSeq.quads(t, "gauge", 0, 7), HudSeq.quads(t, "gauge", 0, 8) -- two of its frames in one picture
	check.eq(a[1].x[1] ~= b[1].x[1], true, "both stay whole"); near(a[1].x[1], got[7][1])
end)

check.run("test_seq_still_keeps_no_frames", function()
	local Stub = require("lib.hud_stub")
	local low, bakes = math.huge, {} -- the lowest of three (LuaJIT's own memory counts too when it compiles meanwhile), each on a bake of its own
	for i = 1, 3 do
		local T = dofile("tests/fixtures/hud_fake.lua")
		bakes[i] = T -- (or an old one going would hide what a new one keeps)
		Stub.add_ag(T, 9, { f1 = 99 }); Stub.add_ag(T, 10, { f1 = 99, c1 = 0x80404040 }); Stub.add_ag(T, 11, { f1 = 500 })
		collectgarbage(); collectgarbage(); local k = collectgarbage("count")
		check.eq(HudSeq.still(T, "gauge", 9), true); check.eq(HudSeq.still(T, "gauge", 10), false); check.eq(HudSeq.still(T, "gauge", 11), false, "too long: not asked")
		collectgarbage(); collectgarbage()
		low = math.min(low, collectgarbage("count") - k)
	end
	check.eq(low < 40, true, ("%.1f KB kept"):format(low))
end)
