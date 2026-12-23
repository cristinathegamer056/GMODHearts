-- The clock of an animated actor that is not a player (summon plan task 2): its frame comes from server time alone, so every
-- client (a late one too) shows the same pose, and the pose is sampled at the time its place is drawn at (core/bossclock.lua).
-- Pure: no GMod globals (tests/test_actorclock.lua). Times in seconds of server CurTime, frames in GFR (60 a second).
--   frame(t_now, t_start, len, loop_from, speed, f0)  f0 (default 0) before the start; then f0 + GFR x speed (default 1)
--                                          per second; held at len without a loop, else len wraps to loop_from (plan 3 Task 3:
--                                          the boss's motion, which the script can slow / stop, re-anchored by the server)
--   pick(cur, prev, t)                     the slot record {slot, start} that applies at t (NetworkVars are not interpolated:
--                                          a new slot is known ~0.1 s before the drawn time reaches its start)
--   pick_list(recs, t)                     the same over a list of records (oldest first; plan 3 Task 3 fix round 1: two
--                                          records one frame apart must not drop the one before them): the newest whose
--                                          start <= t, else the oldest
-- The sync probe (the ACTOR lines, tools/actor_sync.py) compares sides at the same server times, the marks (whole `step`s):
--   mark(t0, t1, step)                     the one mark in (t0, t1], nil for none or for a hitch over several
--   mix(a, b, t0, t1, t)                   the value at t between two drawn ones
--   back(f, dt, len, loop_from, elapsed)   the frame dt s before drawn frame f of a looping slot, elapsed GFR after its start
local A = {}

A.GFR = 60 -- KH2 runs 60 frames a second

function A.frame(t_now, t_start, len, loop_from, speed, f0)
	f0 = f0 or 0
	if t_now <= t_start then return f0 end
	local g = f0 + (t_now - t_start) * A.GFR * (speed or 1)
	if g < len then return g end
	local span = loop_from and len - loop_from or 0
	if span <= 0 then return len end
	return loop_from + (g - len) % span
end

function A.pick(cur, prev, t)
	if prev and t < cur.start then return prev end
	return cur
end

function A.pick_list(recs, t)
	for i = #recs, 1, -1 do
		if recs[i].start <= t then return recs[i] end
	end
	return recs[1]
end

function A.mark(t0, t1, step)
	local g = math.floor(t1 / step) * step
	if g <= t0 or g - step > t0 then return nil end
	return g
end

function A.mix(a, b, t0, t1, t)
	if t1 <= t0 then return b end
	return a + (b - a) * (t - t0) / (t1 - t0)
end

function A.back(f, dt, len, loop_from, elapsed)
	local g = f - dt * A.GFR
	if g < loop_from and elapsed and elapsed >= len then g = g + (len - loop_from) end
	return math.max(0, g)
end

return A
