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

-- KH2's own way from a row's first value to its last one (EXE): two numbers of the row itself. Only for the groups that ask for it: the bosses' command signs
local function sign(a, b, linear) -- a side of the triangle as DATA tt0field 'fiel' 58 has it: pivot 50 -> 300 and seen -> gone in 32 frames
	local r = {}; for i = 1, 37 do r[i] = 0 end
	r[1], r[2], r[3], r[4] = (linear and 1 or 0) + 0x59910 - 0x10, 0, 0, 32
	r[11], r[12] = 50, 300
	for i = 19, 24 do r[i] = 1 end
	r[26], r[28] = a, b
	r[35], r[36], r[37] = 1, 0x8000f000, 0x0000f000
	return { v = 1, sheets = { mark = { file = "x", w = 64, h = 64 } }, seqs = { mark = { sprites = { [0] = { 0, 0, 8, 2, 0, 0, 0x80808080, 0x80808080, 0x80808080, 0x80808080 } },
		parts = { [0] = { -4, -1, 4, 1, 0 } }, sgroups = { [0] = { 0, 1 } }, anims = { [0] = r, [1] = { unpack(r) } }, agroups = { [58] = { 0, 1, 1, 0, 0, 0 }, [5] = { 1, 1, 1, 0, 0, 0 } } } } }
end
local function foot(d, ag, f) local q = HudSeq.quads(d, "mark", ag, f)[1]; return (q.y[1] + q.y[3]) / 2, q.c[1][4] end
check.run("a group that asks for it: KH2's own curve, by its row's two numbers; every other group as before, also of the same art", function()
	for _, c in ipairs({ { 1, 1, 0.875 }, { 0, 0, 0.125 }, { 0, 1, 0.5 }, { 0.302839, 0.425867, 0.125 + 0.375 * (0.302839 + 0.425867) } }) do
		local d = sign(c[1], c[2]); HudSeq.exact(d, "mark", 58)
		local y, al = foot(d, 58, 16); near(y, 50 + 250 * c[3], "half of the time: " .. c[3]); near(al, 0.5 * 0 + (1 - c[3]) * 1, "its colour goes the same way")
		near((foot(d, 58, 0)), 50); near((foot(d, 58, 32)), 300)
		near((foot(d, 5, 16)), 175, "the other group: the sine as ever"); near((foot(d, 5, 8)), 50 + 250 * (math.sin(-math.pi / 4) + 1) / 2)
	end
	local d = sign(1, 1, true); HudSeq.exact(d, "mark", 58); near((foot(d, 58, 16)), 175, "a linear row stays linear")
	d = sign(nil, nil); HudSeq.exact(d, "mark", 58); near((foot(d, 58, 16)), 175, "a build without the two numbers")
	d = sign(1, 1); near((foot(d, 58, 16)), 175); HudSeq.exact(d, "mark", 58); near((foot(d, 58, 16)), 50 + 250 * 0.875, "asked for after a picture was drawn: no old one is kept")
	HudSeq.exact(d, "mark", 999); HudSeq.exact(d, "nothing", 58); HudSeq.exact(nil, "mark", 58)
end)
check.run("ends: where one animation follows another, one of them is drawn, not both (EXE, flag 0x8000; D-BOSS-631)", function()
	local function row(fl, a, b) return { fl, 0, a, b, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0x80808080, 0x80808080 } end
	local function art(fl)
		return { v = 1, sheets = { mark = { file = "x", w = 64, h = 64 } }, seqs = { mark = { sprites = { [0] = { 0, 0, 8, 2, 0, 0, 0x80808080, 0x80808080, 0x80808080, 0x80808080 } },
			parts = { [0] = { -4, -1, 4, 1, 0 } }, sgroups = { [0] = { 0, 1 } }, anims = { [0] = row(fl, 0, 15), [1] = row(fl, 15, 30), [2] = row(fl, 30, 45) }, agroups = { [10] = { 0, 3, 0, 0, 15, 0 } } } } }
	end
	local d = art(0x7001 + 0x8000)
	check.eq(#HudSeq.quads(d, "mark", 10, 15), 2, "not asked for: as before")
	HudSeq.ends(d, "mark", 10)
	for f = 0, 45 do check.eq(#HudSeq.quads(d, "mark", 10, f), 1, "frame " .. f) end
	d = art(0x7001); HudSeq.ends(d, "mark", 10); check.eq(#HudSeq.quads(d, "mark", 10, 15), 2, "a row without the flag")
	HudSeq.ends(d, "mark", 99); HudSeq.ends(nil, "mark", 10)
end)
check.run("asked for in one file, drawn by another: Garry's Mod's include gives each its own copy of this module", function()
	local name = "kh2sora.core.hudseq"
	package.loaded[name] = nil
	local drawer = require(name)
	package.loaded[name] = HudSeq
	check.eq(drawer ~= HudSeq, true)
	local d = sign(1, 1); HudSeq.exact(d, "mark", 58)
	local q = drawer.quads(d, "mark", 58, 16)[1]; near((q.y[1] + q.y[3]) / 2, 50 + 250 * 0.875, "cl_bosshud.lua asks, cl_hud.lua draws")
end)
check.run("the bosses' sign as KH2's footage has it: 60 frames a second, half of the HUD's size", function()
	local d = sign(1, 1); HudSeq.exact(d, "mark", 58)
	local unit = require("kh2sora.core.hudlayout").frame(1280, 720).unit * 0.5
	-- FOOTAGE, px from its middle to its foot at 1280 x 720, 30 pictures a second: Sephiroth's Block twice (PS3), Reversal (PS4)
	for name, px in pairs({ block1 = { 46, 80, 118, 146, 176, 200, 204, 236 }, block2 = { 34, 76, 104, 130, 156, 173, 195, 208 }, reversal = { 58, 94, 126, 158, 180, 191 } }) do
		local best = 1e9
		for p = -1, 2, 0.125 do
			local e = 0
			for i, r in ipairs(px) do local f = math.max(0, p + 2 * (i - 1)); local lo = math.floor(f); local a, b = (foot(d, 58, lo)), (foot(d, 58, math.min(32, lo + 1)))
				e = e + ((a + (b - a) * (f - lo)) * unit - r) ^ 2 end
			best = math.min(best, math.sqrt(e / #px))
		end
		check.eq(best < 12.5, true, name .. ": " .. best .. " px off")
	end
end)
