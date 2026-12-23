-- Tests for core/drawsmooth.lua (s7 combo-smooth): Sora's drawn facing between physics steps, and the motion time /
-- facing between server ticks on the client.
local check = require("lib.check")
local DS = require("kh2sora.core.drawsmooth")

local TICK = 1 / 66 -- GMod's default tick (PUBLIC: -tickrate 66)

check.run("drawsmooth: step yaw = the origin's rule, from the yaw before the last step to the yaw now", function()
	check.near(DS.step_yaw(10, 40, 0, 2), 10, 1e-9, "just stepped: the previous step's yaw")
	check.near(DS.step_yaw(10, 40, 1, 2), 25, 1e-9, "half way")
	check.near(DS.step_yaw(10, 40, 2, 2), 40, 1e-9)
	check.near(DS.step_yaw(10, 40, 5, 2), 40, 1e-9, "clamped")
	check.near(DS.step_yaw(170, -170, 1, 2), 180, 1e-9, "the short way round")
	check.near(DS.step_yaw(-170, 170, 1, 2) % 360, 180, 1e-9)
end)

check.run("drawsmooth: angle lerp the short way", function()
	check.near(DS.lerp_angle(350, 10, 0.5) % 360, 0, 1e-9)
	check.near(DS.lerp_angle(0, 90, 0.25), 22.5, 1e-9)
end)

-- the client sees the motion time t (GFR) change once per tick (60 GFR/s over 66 ticks/s) and renders at `fps`;
-- returns per-frame advances of the drawn t (raw = the tick value as it is, smooth = DS)
local function sim(fps, secs)
	local st = DS.new()
	local raw, sm = {}, {}
	local lastRaw, lastSm
	local f = 0
	while f / fps < secs do
		local now = f / fps
		local tick = math.floor(now / TICK)
		local t = tick * TICK * 60
		local dt = DS.sample(st, now, "a300", t, 0, TICK)
		if lastRaw then
			raw[#raw + 1] = t - lastRaw
			sm[#sm + 1] = dt - lastSm
		end
		lastRaw, lastSm = t, dt
		f = f + 1
	end
	return raw, sm
end

local function spread(xs, want)
	local lo, hi = math.huge, -math.huge
	for i = 20, #xs do -- after the first ticks
		local r = xs[i] / want
		if r < lo then lo = r end
		if r > hi then hi = r end
	end
	return lo, hi
end

check.run("drawsmooth: 144 fps on a 66 tick: the raw time stalls and jumps, the smoothed one advances evenly", function()
	local raw, sm = sim(144, 1)
	local want = 60 / 144
	local rlo, rhi = spread(raw, want)
	local slo, shi = spread(sm, want)
	print(string.format("  144 fps: raw advance/frame %.2f..%.2f x ideal, smoothed %.2f..%.2f", rlo, rhi, slo, shi))
	check.eq(rlo, 0, "raw: frames with no advance")
	check.eq(rhi > 2, true, "raw: a whole tick in one frame")
	check.eq(slo > 0.6 and shi < 1.5, true, "smoothed within 0.6..1.5 x the ideal per frame")
end)

check.run("drawsmooth: 60 fps on a 66 tick: raw doubles a frame now and then, smoothed even", function()
	local raw, sm = sim(60, 1)
	local want = 1
	local rlo, rhi = spread(raw, want)
	local slo, shi = spread(sm, want)
	print(string.format("  60 fps: raw advance/frame %.2f..%.2f x ideal, smoothed %.2f..%.2f", rlo, rhi, slo, shi))
	check.eq(rhi > 1.5, true, "raw: two ticks in one frame")
	check.eq(slo > 0.6 and shi < 1.5, true)
end)

check.run("drawsmooth: a new motion starts from 0 and catches up, never negative", function()
	local st = DS.new()
	DS.sample(st, 0, "a300", 30, 0, TICK)
	local t = DS.sample(st, 0.001, "a302", 0.9, 0, TICK)
	check.eq(t >= 0 and t <= 0.9, true)
	local t2 = DS.sample(st, 0.001 + TICK, "a302", 0.9, 0, TICK)
	check.near(t2, 0.9, 1e-9, "a whole tick later: the tick's value")
end)

check.run("drawsmooth: the same motion restarting (t back) or a big jump is drawn at once", function()
	local st = DS.new()
	DS.sample(st, 0, "a330", 40, 0, TICK)
	check.near(DS.sample(st, 0.001, "a330", 1, 0, TICK), 1, 1e-9, "restart")
	DS.sample(st, 0.002, "a330", 2, 0, TICK)
	check.near(DS.sample(st, 0.003, "a330", 40, 0, TICK), 40, 1e-9, "a jump of more than DS.SNAP_GFR")
end)

check.run("drawsmooth: the facing ramps over one tick from where it was drawn", function()
	local st = DS.new()
	DS.sample(st, 0, "idle", 0, 0, TICK)
	DS.sample(st, TICK, "idle", 1, 30, TICK)
	local _, y = DS.sample(st, TICK * 1.5, "idle", 1, 30, TICK)
	check.near(y, 15, 1e-6, "half a tick later: half way")
	local _, y2 = DS.sample(st, TICK * 2, "idle", 1, 30, TICK)
	check.near(y2, 30, 1e-6)
	DS.sample(st, TICK * 2.5, "idle", 2, 330, TICK) -- 30 -> -30 the short way
	local _, y3 = DS.sample(st, TICK * 3, "idle", 2, 330, TICK)
	check.near(y3 % 360, 0, 1e-6)
end)

-- combofix (D1): DS.draw, the drawn clock locked to the engine's tick clock. The engine model is the one measured on g1
-- (tools/drawclock.py, combofix report): the client renders at real time `now`; CurTime = now (+ a constant); the
-- tick it shows is floor(CurTime / TI) and the NetworkVars hold THAT tick's values; the engine draws the origin at
-- CurTime / TI - 1 ticks (one tick behind). Motion time per tick = 60 x TI GFR (core/clock.lua).
local TI = 0.015          -- s, gm_construct's tick (66.67/s) as measured
local TG = TI * 60        -- GFR per tick

-- a scripted mode clock: segs = { {key, from_tick, raw_at_from}, ... } (raw grows TG per tick within a segment)
local function value_at(segs, tick)
	local cur = segs[1]
	for _, s in ipairs(segs) do
		if tick >= s[2] then cur = s end
	end
	return cur[1], cur[3] + (tick - cur[2]) * TG
end

-- renders frames at the given frame times (s); returns { now, key, t, yaw } per frame
local function render(segs, times, yawf)
	local st = DS.new()
	local out = {}
	for _, now in ipairs(times) do
		local tick = math.floor(now / TI + 1e-9)
		local key, raw = value_at(segs, tick)
		local y = yawf and yawf(tick) or 0
		local t, yaw, info = DS.draw(st, now / TI - 1, tick, key, raw, y, TG, { key = key })
		out[#out + 1] = { now = now, key = info.key, t = t, yaw = yaw, raw = raw, rkey = key }
	end
	return out
end

local function frames(fps, secs, t0, jitter)
	local ts, now = {}, t0 or 1
	local i = 0
	while now < (t0 or 1) + secs do
		ts[#ts + 1] = now
		i = i + 1
		local dt = 1 / fps
		if jitter then dt = dt * (1 + jitter * math.sin(i * 1.7)) end
		now = now + dt
	end
	return ts
end

-- the drawn time as one clock across cuts: the old key's time until the cut, then end_of_old + new time
local function continuous(out, ends)
	local base, prevKey, res = 0, nil, {}
	for _, f in ipairs(out) do
		if prevKey and f.key ~= prevKey then base = base + ends[prevKey] end
		prevKey = f.key
		res[#res + 1] = base + f.t
	end
	return res
end

for _, fps in ipairs({ 60, 144, 300 }) do
	check.run(("drawclock: %d fps, steady motion: exactly 60 GFR/s of real time on every frame"):format(fps), function()
		local out = render({ { "a302", 0, 0 } }, frames(fps, 1, 1 + 0.0031, 0.3))
		for i = 2, #out do
			local dt = out[i].now - out[i - 1].now
			check.near(out[i].t - out[i - 1].t, 60 * dt, 1e-6, "frame " .. i)
			check.eq(out[i].t <= out[i].raw + 1e-9, true, "never past the tick value")
		end
	end)
	check.run(("drawclock: %d fps, chain cut a300 -> a302: old swing to its cut, new from frame 0, no stall"):format(fps), function()
		-- a300 reaches GFR 28 at tick 100 (raw 28 there), a302 shows raw 0.9 at tick 101 (it began at tick 100)
		local segs = { { "a300", 69, 28 - 31 * TG }, { "a302", 101, TG } }
		local out = render(segs, frames(fps, 0.3, 1.4 + 0.0007, 0.2))
		local c = continuous(out, { a300 = 28 })
		local seenNew = false
		for i = 2, #out do
			local dt = out[i].now - out[i - 1].now
			check.near(c[i] - c[i - 1], 60 * dt, 1e-6, "frame " .. i .. " " .. out[i].key)
			if out[i].key == "a302" and not seenNew then
				seenNew = true
				check.eq(out[i].t >= 0 and out[i].t < 60 * dt + 1e-9, true, "first a302 frame within one frame of 0")
				check.near(out[i].now / TI - 1, 100 + out[i].t / TG, 1e-6, "drawn when the render time passed the cut")
			end
			if out[i].key == "a300" then check.eq(out[i].t <= 28 + 1e-9, true, "old swing never past its cut") end
		end
		check.eq(seenNew, true)
	end)
end

check.run("drawclock: idle -> a300 mid-tick (raw 0.1 at its first tick): starts at 0 when due, idle until then", function()
	local segs = { { "idle", 0, 100 }, { "a300", 101, 0.1 } } -- a300 began at tick 101 - 0.1 / TG
	local out = render(segs, frames(144, 0.2, 1.45, 0))
	local S = 101 - 0.1 / TG
	for i, f in ipairs(out) do
		local r = f.now / TI - 1
		if r < S then
			check.eq(f.key, "idle", "frame " .. i)
		else
			check.eq(f.key, "a300", "frame " .. i)
			check.near(f.t, (r - S) * TG, 1e-6)
		end
	end
end)

check.run("drawclock: the same motion restarting (time back) is a cut too; render ahead of the data never runs ahead", function()
	local st = DS.new()
	DS.draw(st, 9.5, 10, "jump", 30, 0, TG)
	local t = DS.draw(st, 10.2, 11, "jump", 0.45, 0, TG) -- restarted at tick 10.5
	check.near(t, 30 + 0.2 * TG, 1e-9, "before the restart: the old run, extrapolated")
	t = DS.draw(st, 10.6, 11, "jump", 0.45, 0, TG)
	check.near(t, 0.1 * TG, 1e-9, "after: the new run from 0")
	t = DS.draw(st, 12.5, 11, "jump", 0.45, 0, TG) -- no newer tick yet (a late value): hold at the tick value
	check.near(t, 0.45, 1e-9)
	local _, _, info = DS.draw(st, 12.6, 11, "jump", 0.45, 0, TG, "x")
	check.eq(info, "x")
end)

check.run("drawclock: the very first value: drawn from its tick on, never below 0", function()
	local st = DS.new()
	check.near(DS.draw(st, 99.5, 100, "a300", 0.2, 0, TG), 0, 1e-9)
	check.near(DS.draw(st, 99.9, 100, "a300", 0.2, 0, TG), 0.2 - 0.1 * TG, 1e-9)
end)

check.run("drawclock: the facing between the last two tick values at the render time (the origin's rule)", function()
	local st = DS.new()
	DS.draw(st, 9, 10, "run", 5, 10, TG)
	local _, y = DS.draw(st, 10.25, 11, "run", 5 + TG, 30, TG)
	check.near(y, 15, 1e-9, "a quarter into tick 10 -> 11")
	_, y = DS.draw(st, 11.5, 12, "run", 5 + 2 * TG, -30, TG) -- 30 -> -30 the short way
	check.near(y, 0, 1e-9)
	_, y = DS.draw(st, 12.5, 13, "run", 5 + 3 * TG, 150, TG) -- a jump of more than DS.SNAP_DEG: at once
	check.near(y, 150, 1e-9)
	-- two ticks in one frame (60 fps): tick 15 seen after 13, the render time between 14 and 15
	_, y = DS.draw(st, 14.5, 15, "run", 5 + 5 * TG, 170, TG)
	check.near(y, 150 + 20 * 0.75, 1e-9, "between the values of ticks 13 and 15")
end)

check.run("drawclock: a value seen twice in one tick (prediction re-run) replaces the tick's value", function()
	local st = DS.new()
	DS.draw(st, 9.5, 10, "run", 5, 0, TG)
	DS.draw(st, 10.2, 11, "run", 5 + TG, 10, TG)
	local t, y = DS.draw(st, 10.5, 11, "run", 5 + TG + 0.01, 20, TG)
	check.near(t, 5 + TG + 0.01 - 0.5 * TG, 1e-9)
	check.near(y, 10, 1e-9)
end)

-- combofix D1 fix round 1 (review I1): a value from a slightly OLDER tick (a call from inside a client prediction
-- re-run) is ignored, not a reset: the cut history and the drawn time stand
check.run("drawclock: an older tick's value (prediction re-run) is ignored; only a big step back resets", function()
	local st = DS.new()
	DS.draw(st, 999.5, 1000, "a300", 28, 0, TG)
	local t0 = DS.draw(st, 999.6, 1001, "a302", TG, 10, TG) -- a302 began at tick 1000: still a300 at 999.6
	check.near(t0, 28 - 0.4 * TG, 1e-9)
	local t1, y1, i1 = DS.draw(st, 999.7, 998, "a300", 26.2, 0, TG, "stale") -- a re-run of tick 998
	check.near(t1, 28 - 0.3 * TG, 1e-9, "the cut history survived: a300 on to its cut")
	check.eq(i1 == "stale", false, "the stale value is not drawn")
	local t2, y2 = DS.draw(st, 1000.25, 1001, "a302", TG, 10, TG)
	check.near(t2, 0.25 * TG, 1e-9, "after the cut: a302 from frame 0")
	check.near(y2, 2.5, 1e-9, "facing between ticks 1000 and 1001")
	-- a big step back (a new map / reconnect): start over from that value
	local t4, _, i4 = DS.draw(st, 9.5, 10, "idle", 3, 0, TG, "fresh")
	check.near(t4, 3 - 0.5 * TG, 1e-9)
	check.eq(i4, "fresh")
end)

check.run("drawclock: a key change on a same-tick re-run is a cut from the previous tick's value", function()
	local st = DS.new()
	DS.draw(st, 9.5, 10, "a300", 27.1, 0, TG)
	DS.draw(st, 10.2, 11, "a300", 28, 0, TG, "old")
	local t, _, info = DS.draw(st, 10.3, 11, "a302", 0.45, 0, TG, "new") -- corrected: a302 began at tick 10.5
	check.near(t, 27.1 + 0.3 * TG, 1e-9, "before the cut: the old swing from tick 10's value")
	t, _, info = DS.draw(st, 10.7, 11, "a302", 0.45, 0, TG, "new")
	check.near(t, 0.2 * TG, 1e-9)
	check.eq(info, "new")
end)

-- fix round 1, measured on predicted MP clients (drawclock_mp.live, 20 / 33 / 66 tick, fakelag): the predicted value can
-- step back a tick or three (a misprediction / clock correction) or stay the same past a tick edge (the value one frame
-- late). Neither is a restart: the drawn time holds at the newest value, never goes back.
check.run("drawclock: a same-motion value a few ticks back (not a fresh start) is ignored: hold, no rewind", function()
	local st = DS.new()
	DS.draw(st, 99.5, 100, "idle", 300, 0, TG)
	local t1 = DS.draw(st, 100.5, 101, "idle", 300 + TG, 0, TG)
	check.near(t1, 300 + 0.5 * TG, 1e-9)
	local t2 = DS.draw(st, 100.9, 102, "idle", 300 - 2 * TG, 0, TG) -- corrected 3 ticks back
	check.eq(t2 >= t1, true, "no rewind")
	check.eq(t2 <= 300 + TG + 1e-9, true, "never past the newest value")
	local t3 = DS.draw(st, 101.6, 104, "idle", 300 + 0.5 * TG, 0, TG) -- still behind the newest
	check.eq(t3 >= t2 and t3 <= 300 + TG + 1e-9, true)
	local t4 = DS.draw(st, 102.5, 105, "idle", 300 + 3 * TG, 0, TG) -- newer again, but the clock is behind the drawn
	check.near(t4, 300 + TG, 1e-9, "held, not back")
	local t4b = DS.draw(st, 103.5, 106, "idle", 300 + 4 * TG, 0, TG) -- caught up: on the clock
	check.near(t4b, 300 + 4 * TG - 2.5 * TG, 1e-9)
	-- a FRESH start of the same motion (raw near 0) is still a restart cut
	DS.draw(st, 103.5, 106, "idle", 0.5, 0, TG)
	local t5, _, _ = DS.draw(st, 105.9, 106, "idle", 0.5, 0, TG)
	check.near(t5, 0.5 - 0.1 * TG, 1e-9)
end)

check.run("drawclock: the same value on a newer tick (the value a frame late) keeps its tick: no rewind", function()
	local st = DS.new()
	DS.draw(st, 99.5, 100, "idle", 300, 0, TG)
	local t1 = DS.draw(st, 99.99, 100, "idle", 300, 0, TG)
	local t2 = DS.draw(st, 100.1, 101, "idle", 300, 0, TG) -- tick 101 already, value still tick 100's
	check.eq(t2 >= t1 - 1e-9, true, "no rewind")
	check.near(t2, 300, 1e-9, "held at the value")
	local t3 = DS.draw(st, 100.2, 101, "idle", 300 + TG, 0, TG) -- tick 101's value arrives
	check.near(t3, 300 + TG - 0.8 * TG, 1e-9)
end)

-- fix round 2 (re-review N1): a restart of the SAME motion (a re-hit flinch, a re-roll, a300 -> a300) moves the mode
-- start counter KS_mseq (core/loco.lua Loco.next_seq). With seq the restart is always a cut, however late it is seen
-- (a predicted client sees a server hit one round trip in: at 100 ms ping >= 6 GFR into the new flinch)
check.run("drawclock: a re-hit flinch seen late (new seq, raw 6 < 20) is a cut, no hold", function()
	local st = DS.new()
	DS.draw(st, 99.5, 100, "flinch:flinch_f", 20, 0, TG, "first", 5)
	local t0 = DS.draw(st, 99.9, 100, "flinch:flinch_f", 20, 0, TG, "first", 5)
	check.near(t0, 20 - 0.1 * TG, 1e-9)
	local t1, _, i1 = DS.draw(st, 106, 107, "flinch:flinch_f", 6, 0, TG, "second", 6)
	check.near(t1, 6 - TG, 1e-9, "the new flinch on its own clock (its start was before the render time)")
	check.eq(i1, "second")
	local t2 = DS.draw(st, 106.5, 107, "flinch:flinch_f", 6, 0, TG, "second", 6)
	check.near(t2, 6 - 0.5 * TG, 1e-9, "and runs on at 60 GFR/s")
	-- the fallback without seq (a server without KS_mseq): the same case is read as a stale correction (hold)
	local fb = DS.new()
	DS.draw(fb, 99.9, 100, "flinch:flinch_f", 20, 0, TG, "first")
	local tf, _, inf = DS.draw(fb, 106, 107, "flinch:flinch_f", 6, 0, TG, "second")
	check.eq(inf, "first", "fallback: held on the old run (the raw rule's known limit)")
	check.eq(tf >= 20 - 0.1 * TG - 1e-9, true)
end)

check.run("drawclock: a re-roll seen late is a cut; a same-seq value near 0 is a correction, not a cut", function()
	local st = DS.new()
	DS.draw(st, 49.5, 50, "roll:nil", 14, 0, TG, "r1", 9)
	local t1, _, i1 = DS.draw(st, 54.5, 55, "roll:nil", 5, 0, TG, "r2", 10) -- seen 5+ GFR in
	check.near(t1, 5 - 0.5 * TG, 1e-9)
	check.eq(i1, "r2")
	local t2 = DS.draw(st, 55.5, 56, "roll:nil", 5 + TG, 0, TG, "r2", 10)
	check.near(t2, 5 + 0.5 * TG, 1e-9)
	-- the same run (seq 10) corrected back to near frame 0: a correction (held), not a restart
	local t3, _, i3 = DS.draw(st, 55.9, 57, "roll:nil", 0.5, 0, TG, "r2c", 10)
	check.eq(t3 >= t2 - 1e-9, true, "no rewind")
	check.eq(i3, "r2", "the corrected value is not drawn")
end)

check.run("drawclock: a300 -> a300 (a new swing, same motion number, new seq) is a cut at its start", function()
	local st = DS.new()
	DS.draw(st, 9.5, 10, "attack:a300", 27.1, 0, TG, "old", 3)
	local t, _, info = DS.draw(st, 10.2, 11, "attack:a300", 0.45, 0, TG, "new", 4) -- began at tick 10.5
	check.near(t, 27.1 + 0.2 * TG, 1e-9, "before the cut: the old swing runs on")
	check.eq(info, "old")
	t, _, info = DS.draw(st, 10.7, 11, "attack:a300", 0.45, 0, TG, "new", 4)
	check.near(t, 0.2 * TG, 1e-9, "after the cut: the new swing from frame 0")
	check.eq(info, "new")
end)

-- fix round 2 (re-review N2): only a few ticks back is jitter (ignored); a bigger step back (a client clock snap-back)
-- starts over at once instead of drawing nothing new for up to DS.back_reset_ticks(tick_gfr) ticks (0.1 s, round 3)
check.run("drawclock: older tick within the back-reset window ignored, beyond it a reset (counted)", function()
	local n = DS.back_reset_ticks(TG)
	check.eq(n >= 2 and n <= 8, true, "a few ticks only")
	local st = DS.new()
	DS.draw(st, 999.5, 1000, "run:nil", 50, 0, TG, "now", 1)
	local t1, _, i1 = DS.draw(st, 999.6, 1000 - (n - 1), "attack:a300", 1, 0, TG, "jitter", 2)
	check.eq(i1, "now", "a few ticks back: ignored")
	check.eq(st.stale, 1)
	check.near(t1, 50 - 0.4 * TG, 1e-9)
	local t2, _, i2 = DS.draw(st, 1000 - 67.5, 1000 - 66, "attack:a300", 5, 0, TG, "snap", 2) -- ~1 s snap-back
	check.eq(i2, "snap", "a snap-back: the new value drawn at once")
	check.eq(st.resets, 1)
	check.near(t2, 5 - 1.5 * TG, 1e-9)
end)

-- fix round 3 (re-review Minor 1): the back-reset window is a time (DS.BACK_RESET_S, 0.1 s), not a tick count, so a
-- low tick rate does not hold a snap-back for longer
check.run("drawclock: back-reset window = ceil(0.1 s / tick) ticks, at least 2", function()
	check.eq(DS.back_reset_ticks(60 / 66), 7, "66 tick: 0.1 s = 6.6 ticks")
	check.eq(DS.back_reset_ticks(0.9), 7, "singleplayer 0.015 s")
	check.eq(DS.back_reset_ticks(60 / 33), 4, "33 tick")
	check.eq(DS.back_reset_ticks(3), 2, "20 tick: 2")
	check.eq(DS.back_reset_ticks(60 / 10), 2, "10 tick: the minimum 2")
	-- at 20 tick a 3-tick snap-back (0.15 s) is a reset, not a hold
	local st = DS.new()
	DS.draw(st, 999.5, 1000, "idle:nil#1", 50, 0, 3, "a", nil)
	DS.draw(st, 996.6, 997, "run:nil#2", 1, 0, 3, "b", nil)
	check.eq(st.resets, 1)
	check.eq(st.stale or 0, 0)
end)

-- fix round 3 (our polish): a small clock snap-back inside the same run of a motion (the tick data corrected back a
-- few ticks with it) holds the drawn pose until the clock catches up, at most DS.SNAP_HOLD_S (70 ms); a bigger one
-- still steps back at once (the reset as before)
check.run("drawclock: small snap-back in the same run holds (<= 70 ms), bigger steps back", function()
	local st = DS.new()
	DS.draw(st, 999.5, 1000, "attack:a300", 30, 0, TG, "a", 3)
	local t0 = DS.draw(st, 999.6, 1000, "attack:a300", 30, 0, TG, "a", 3)
	check.near(t0, 30 - 0.4 * TG, 1e-9)
	-- the clock goes back 10 ticks, the run's value 3 ticks: drawn would step back 3.0 ticks of motion (2.7 GFR)
	local t1, _, i1 = DS.draw(st, 989.6, 990, "attack:a300", 30 - 3 * TG, 0, TG, "a2", 3)
	check.eq(st.resets, 1)
	check.eq(st.snap_holds, 1)
	check.near(t1, t0, 1e-9, "held, not stepped back")
	check.eq(i1, "a2")
	-- 2.9 ticks of render time later still held, then it runs on from the held frame at the clock's rate
	local t2 = DS.draw(st, 989.6 + 2.9, 992, "attack:a300", 30 - TG, 0, TG, "a2", 3)
	check.near(t2, t0, 1e-9, "still held")
	local t3 = DS.draw(st, 989.6 + 3.1, 993, "attack:a300", 30, 0, TG, "a2", 3)
	check.near(t3, t0 + 0.1 * TG, 1e-9, "caught up: runs on")
	check.eq((3.0 * TG) / 60 <= DS.SNAP_HOLD_S + 1e-9, true, "this hold is within 70 ms")
	-- a big snap-back (the run's value 80 GFR back) steps back at once
	local t4 = DS.draw(st, 900.6, 901, "attack:a300", 10, 0, TG, "big", 3)
	check.eq(st.resets, 2)
	check.eq(st.snap_holds, 1, "not held")
	check.near(t4, 10 - 0.4 * TG, 1e-9)
	-- a snap-back that also changes the motion (a new seq) is a reset, never a hold
	DS.draw(st, 901.6, 902, "attack:a300", 11, 0, TG, "big", 3)
	local t5, _, i5 = DS.draw(st, 891.6, 892, "attack:a302", 2, 0, TG, "new", 4)
	check.eq(st.resets, 3)
	check.eq(st.snap_holds, 1)
	check.near(t5, 2 - 0.4 * TG, 1e-9)
	check.eq(i5, "new")
end)

-- the hold limit: a step back just over 70 ms of motion is not held
check.run("drawclock: snap-back just over DS.SNAP_HOLD_S steps back", function()
	local st = DS.new()
	DS.draw(st, 999.5, 1000, "idle:nil", 100, 0, TG, "a", 5)
	local lim = DS.SNAP_HOLD_S * 60 -- GFR
	local t1 = DS.draw(st, 989.5, 990, "idle:nil", 100 - lim - 0.1, 0, TG, "b", 5)
	check.eq(st.snap_holds or 0, 0)
	check.near(t1, 100 - lim - 0.1 - 0.5 * TG, 1e-9)
	local st2 = DS.new()
	DS.draw(st2, 999.5, 1000, "idle:nil", 100, 0, TG, "a", 5)
	local t2 = DS.draw(st2, 989.5, 990, "idle:nil", 100 - lim + 0.1, 0, TG, "b", 5)
	check.eq(st2.snap_holds, 1)
	check.near(t2, 100 - 0.5 * TG, 1e-9)
end)

-- D-BOSS-71: Sora in the end scene of a beaten boss: his clock stands, runs, then runs at a tenth
check.run("a clock that stands and crawls: drawn even, at the render time, at every frame rate", function()
	local BossFinish = require("kh2sora.core.bossfinish")
	local T0 = 100
	local first = math.ceil(T0 / TI) -- the tick his clock is told of it
	local raws, rates = {}, {} -- what each tick ran, as sh_move.lua does
	raws[first - 100] = 0
	for k = first - 99, first + 700 do
		rates[k] = k >= first and BossFinish.tick(T0, k * TI, TI) or nil
		raws[k] = raws[k - 1] + (rates[k] or TG)
	end
	local function clock(t) local k = math.floor(t / TI + 1e-4); return raws[k - 1] + (raws[k] - raws[k - 1]) * (t / TI - k) end
	for _, fps in ipairs({ 30, 60, 100, 144, 300 }) do
		for _, kq in ipairs({ false, true }) do
			local st, stand, n, off = DS.new(), 0, 0, 0
			local last
			for f = math.floor(-0.4 * fps), 9 * fps do
				local t = T0 + f / fps
				local tick = math.floor(t / TI + 1e-4)
				local raw = raws[tick]
				local d = DS.draw(st, t / TI - 1, tick, "a", kq and raw + 1 or raw, 0, TG, nil, 1, kq, rates[tick])
				if kq then d = d - 1 end
				off = math.max(off, math.abs(d - clock(t)))
				if last and (t - T0) * 60 > 130 then n = n + 1; if d - last < 0.5 * 6 / fps then stand = stand + 1 end end
				if last then check.eq(d >= last - 1e-9, true, "never back") end
				last = d
			end
			check.eq(stand, 0, fps .. " fps: frames that stood in the slow part, of " .. n)
			check.eq(off < 0.35, true, fps .. " fps: off the clock by " .. off)
		end
	end
end)

check.run("a motion that began just before its clock stops does not go back to its first frame", function()
	local st, last = DS.new(), 0
	DS.draw(st, 99.5, 100, "a", 30, 0, TG, nil, 1, true)
	local seen
	for i = 0, 40 do
		local tick = 101 + math.floor(i / 2)
		local run = math.min(tick - 100, 4) -- four ticks, then it stands
		local raw = run * TG
		local d = DS.draw(st, tick - 1 + (i % 2) / 2, tick, "b", raw < 1 and 2 * raw or raw + 1, 0, TG, nil, 2, true, tick > 104 and 0 or nil)
		if seen then check.eq(d >= last, true, "never back: " .. d) end
		seen, last = d > 0, d
	end
	check.eq(last > 2, true)
end)
