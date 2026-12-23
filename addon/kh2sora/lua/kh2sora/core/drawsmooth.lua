-- Drawn motion time and facing between physics steps / server ticks (s7 combo-smooth, kh2sora_feature_drawsmooth).
-- Pure: no GMod globals. Under GMod: local DS = include("kh2sora/core/drawsmooth.lua").
--
-- Two steps, as the drawn origin already has (sh_move.lua "Drawn origin", s3):
--   1. Physics steps (30/s): Loco turns Sora 2 GFR at a time (turnSpeed 15 deg/GFR, the swings' turn windows 15-45
--      deg/GFR, A303 / A304's root yaw up to 27.8 deg/GFR: DATA). The origin is drawn between the last two step
--      positions; the facing was not: it jumped up to 30-56 deg per step. DS.step_yaw draws it between the yaw before
--      the last step and the yaw now, by the same fraction (ClockFrac / physStep).
--   2. Server ticks (66/s) vs frames: the motion time (ModeGFR + ClockFrac) and the facing are NetworkVars that change
--      once per tick; the engine draws Sora's origin between ticks, but the pose and facing stood still for 2-3 frames
--      at 144 fps and moved 2 ticks in one frame now and then at 60 fps.
--      Local player (combofix D1, DS.draw): measured on g1 (tools/drawclock.py, tests/live/drawclock.live, 60 / 144 /
--      300 fps) and on predicted multiplayer clients (drawclock_mp.live) the NetworkVars a frame sees belong to tick
--      floor(CurTime / TickInterval) (= engine.TickCount() in singleplayer; on a predicted client TickCount lags it by
--      a tick now and then), CurTime runs with real time, and the
--      engine draws the origin at CurTime / TickInterval - 1 ticks (alpha = that fraction). The mode clock is exactly
--      linear in ticks (60 x TickInterval GFR per tick, core/clock.lua), so the drawn time is that clock read at the same
--      render time as the origin: raw - (tick - render) x tick_gfr. That is 60 GFR/s of real time on every frame (KH2
--      plays every motion at 60 GFR/s, EXE), never past the tick value, never back. A cut (new key, or the
--      same key going back) began at render time tick - raw / tick_gfr: before it the old motion is drawn, run on from its
--      last value (it reached its cut frame there), after it the new one from its frame 0. The facing is drawn between
--      the last two tick values at the render time, as the origin is.
--      Other players (DS.sample, kept until D5): their values arrive per snapshot, not per tick; a 60 GFR/s clock pulled
--      (DS.TAU) onto the value extrapolated from when it was seen, minus one tick, never past it; the facing ramps over
--      one tick from where it was drawn.
--
-- API
--   DS.lerp_angle(a, b, f) -> degrees (the short way)
--   DS.step_yaw(prev, cur, clockfrac, step) -> degrees   prev = the yaw before the last step, clockfrac 0..step
--   DS.new() -> state
--   DS.draw(st, r, tick, key, raw, yaw, tick_gfr, info, seq, kq, slow) -> t_draw, yaw_draw, info_draw   (local player)
--     slow = the GFR his clock ran in this tick when that is not tick_gfr (D-BOSS-71: 0 = it stands, a tenth ..), else nil: the time between
--     two ticks runs at it. With tick_gfr there the pose stood for half the frames and jumped up to 0.4 GFR at 144 fps
--     kq = true (kh2sora_feature_chaintime): raw is KH2's motion clock with its first-frame skip (0, 2, 3 ...; D4).
--     r = the render time in ticks (UnPredictedCurTime() / TickInterval - 1), tick = the tick the values belong to
--     (floor(UnPredictedCurTime() / TickInterval)), key = the motion name, raw = its time (GFR) at that tick, yaw = the facing at that tick
--     (degrees), tick_gfr = GFR per tick, info = anything (the drawn value's info is returned: name / anim / battle).
--     seq = the mode start counter (KS_mseq: +1 on every mode start, a restart of the same mode included) or nil.
--     A value from an older tick (less than DS.back_reset_ticks(tick_gfr) back, i.e. DS.BACK_RESET_S of time: jitter)
--     is ignored (st.stale counts it); further back (a client clock snap-back) = start over (st.resets counts it). A
--     snap-back inside the same run of a motion (same key and seq) whose drawn time would step back by no more than
--     DS.SNAP_HOLD_S of motion holds the drawn pose instead until the clock catches up (st.snap_holds counts it).
--     A new seq is always a new motion run (a cut), however late it is first seen (a re-hit flinch one round trip in).
--     A same-motion value (same key and seq) that is not newer than the newest (the value a frame late past a tick
--     edge, or a predicted client's correction 1-3 ticks back, measured) is ignored. Without seq (fallback): the same
--     key going back to near frame 0 is the restart cut instead. The drawn time never goes back within one run of a
--     motion (it holds until the clock catches up).
--   DS.sample(st, now, key, t, yaw, tick_s) -> t_draw, yaw_draw   (other players)
--     now = a real clock (s), key = the motion name, t = its time (GFR), yaw = degrees. A new key starts at
--     max(0, t - one tick of GFR); the same key going back (a restart) or jumping more than DS.SNAP_GFR is drawn at
--     once; a facing change of more than DS.SNAP_DEG too.
local DS = {}

DS.SNAP_GFR = 8   -- GUESS: more than ~7 ticks of motion time in one go = a hitch or a reset, not a ramp
DS.SNAP_DEG = 120 -- GUESS: a facing jump larger than any per-tick turn (45 deg/GFR x 2 GFR) = a reset / teleport
DS.TAU = 0.1      -- GUESS: s, how fast the drawn motion clock pulls onto the tick values (DS.sample only)
DS.BACK_RESET_S = 0.1 -- GUESS: s; a value this much OLDER than the newest = the clock was set back (a client clock
                      -- snap-back, a new map / reconnect): start over at once; a smaller step back = jitter: ignored
DS.BACK_RESET_MIN = 2 -- ticks, the window's floor at low tick rates
DS.SNAP_HOLD_S = 0.07 -- our choice (s7): a snap-back that would step the drawn pose back by up to 70 ms of motion
                      -- holds it instead (the hold lasts exactly that long: the drawn clock runs at 60 GFR/s)
local EPS = 1e-6  -- GFR: a value this much below the last one = going back (a restart), not float noise
local GFR_S = 60

local function wrap(d)
	d = d % 360
	if d > 180 then d = d - 360 end
	return d
end

function DS.lerp_angle(a, b, f)
	return a + wrap(b - a) * f
end

function DS.step_yaw(prev, cur, clockfrac, step)
	local f = (clockfrac or 0) / step
	if f < 0 then f = 0 elseif f > 1 then f = 1 end
	return DS.lerp_angle(prev, cur, f)
end

function DS.new()
	return { key = nil }
end

-- DS.draw: the facing between the last two tick values (a, b) at render time r, as the engine draws the origin
local function yaw_between(st, r)
	local a, b = st.a, st.b
	if not a or b.tick <= a.tick then return b.yaw end
	local d = wrap(b.yaw - a.yaw)
	if math.abs(d) > DS.SNAP_DEG then return b.yaw end
	local f = (r - a.tick) / (b.tick - a.tick)
	if f < 0 then f = 0 elseif f > 1 then f = 1 end
	return a.yaw + d * f
end

-- the back-reset window in ticks for a tick of tick_gfr GFR: ceil(DS.BACK_RESET_S / tick), at least DS.BACK_RESET_MIN
function DS.back_reset_ticks(tick_gfr)
	local n = math.ceil(DS.BACK_RESET_S * GFR_S / tick_gfr - 1e-9)
	if n < DS.BACK_RESET_MIN then n = DS.BACK_RESET_MIN end
	return n
end

-- a same-motion value below the newest one: a fresh start of the motion (a restart cut) only if it is near its frame 0
-- (its first tick holds at most one tick of motion plus the 2-GFR physics step's remainder); otherwise an older /
-- corrected prediction of the same run (measured on predicted MP clients: 1-3 ticks back), which is not news
local function restarted(raw, b, tick_gfr)
	if b.exact then return false end -- seq known: a restart is a new seq (a key change), never a raw rule
	return raw < b.raw - EPS and raw <= 2 * tick_gfr + 2
end
local function stale(key, raw, b, tick_gfr)
	return key == b.key and raw < b.raw + EPS and not restarted(raw, b, tick_gfr)
end

local function kh2_inv(k) -- = core/clock.lua Clock.kh2_inv (drawsmooth needs no other file)
	if k < 2 then return k / 2 end
	return k - 1
end
local function kh2(e)
	if e < 1 then return 2 * e end
	return e + 1
end
-- D-C1: = core/clock.lua Clock.kh2_shown: the first frame of a new motion is drawn at GFR 0 for its whole 1/60 s, then 2
DS.FIRST_HOLD_GFR = 1 -- fxjump: GFR 0 shown for 1 GFR (1/60 s) from a new motion's first drawn frame (EXE)
function DS.kh2_shown(k)
	if k < 2 then return 0 end
	return k
end

function DS.draw(st, r, tick, key, raw, yaw, tick_gfr, info, seq, kq, slow)
	if seq ~= nil then key = key .. "#" .. tostring(seq) end
	-- kq (kh2sora_feature_chaintime, D4): raw is KH2's motion clock (0, then 2, 3 ... per frame, EXE); the
	-- clock works on the real time since the motion began (Clock.kh2_inv) and returns the KH2 clock again
	if kq then raw = kh2_inv(raw) end
	local b = st.b
	if b and tick < b.tick and b.tick - tick < DS.back_reset_ticks(tick_gfr) then
		-- an older tick's value (jitter of a few ticks): not news; draw from what is known
		st.stale = (st.stale or 0) + 1
	elseif b and tick == b.tick then
		-- the same tick again (a prediction re-run): its value replaces the tick's; a key change / restart is a cut
		if key ~= b.key or restarted(raw, b, tick_gfr) then
			st.old, st.seg = st.a, (st.seg or 0) + 1
			b.seg = st.seg
			st.cutseg = st.seg -- fxjump: a new motion (D-C1 hold on its first drawn frame)
		elseif stale(key, raw, b, tick_gfr) then
			raw = b.raw
		end
		b.key, b.raw, b.yaw, b.info, b.exact, b.rate = key, raw, yaw, info, seq ~= nil, slow
	elseif b and tick > b.tick and stale(key, raw, b, tick_gfr) then
		-- a newer tick, but the value is not newer (one frame late past the tick edge, or a correction back): the
		-- newest value keeps its tick; the drawn time holds at it rather than going back
		st.stale = (st.stale or 0) + 1
	else
		local s = { tick = tick, key = key, raw = raw, yaw = yaw, info = info, seg = st.seg or 0, exact = seq ~= nil, rate = slow }
		if not b or tick < b.tick then
			st.a, st.old = nil, nil   -- the first value, or the clock went far back (a snap-back / new map / reconnect)
			local hold = false
			if b then
				st.resets = (st.resets or 0) + 1
				-- the same run of the same motion, last drawn from it: hold (the monotonic clamp below, same seg) if the
				-- step back would be small; else a new seg (drawn at the corrected time at once)
				if key == b.key and st.last_seg == st.seg and st.last_t then
					local tn = raw - (tick - r) * tick_gfr
					if tn > raw then tn = raw end
					if st.last_t - tn <= DS.SNAP_HOLD_S * GFR_S + EPS then
						hold = true
						st.snap_holds = (st.snap_holds or 0) + 1
					end
				end
			end
			if not hold then st.seg = (st.seg or 0) + 1 end
		else
			if key ~= b.key or restarted(raw, b, tick_gfr) then
				st.old, st.seg = b, (st.seg or 0) + 1   -- a cut: b is the old motion's last value
				st.cutseg = st.seg -- fxjump: a new motion (D-C1 hold on its first drawn frame)
			end
			st.a = b
		end
		s.seg = st.seg
		st.b, b = s, s
	end
	-- the motion time at the render time: the tick value run back (or on) at tick_gfr per tick, never past it
	local rate = b.rate or tick_gfr
	local t, drawn = b.raw - (b.tick - r) * rate, b
	if t > b.raw then t = b.raw end
	if t < 0 then
		local old = st.old
		if old then
			-- the cut is still ahead of the render time: the old motion, run on from its last value
			t, drawn = old.raw + (r - old.tick) * rate, old
			if t > old.raw + (b.tick - old.tick) * rate - b.raw then
				t = old.raw + (b.tick - old.tick) * rate - b.raw -- its cut frame (float guard)
			end
			if t < 0 then t = 0 end
		else
			t = 0
		end
	end
	-- fxjump (project decision; D-C1, KH2 shows a new motion's GFR 0 for one whole frame, EXE): with kq, the
	-- FIRST DRAWN frame of a new motion (a cut, not a reset) shows GFR 0 whatever its phase in the tick, and GFR 0 stays
	-- for DS.FIRST_HOLD_GFR of render time from it. The motion is then drawn late by the time it had at that first frame,
	-- at most DS.FIRST_HOLD_GFR (1/60 s): 0 -> 2 as KH2, never back. Before: GFR 0 only if that frame came in the
	-- motion's first 1/60 s of real time, which at 144 fps after a C4 press (seen 0.9-1.3 GFR in) was ~1 start in 4
	-- (fx-firstswing.md: 2.75 u vs 6.2 u hand jump at bidle -> a300)
	local held = false
	if kq then
		if drawn == b and drawn.seg ~= st.hseg then
			st.hseg = drawn.seg
			-- fix round 1 (review-fxjump I1): only a FRESH cut (first drawn at most FIRST_HOLD_GFR + one tick in: the C4
			-- press tick is 0.9-1.8 in); one first drawn well into its motion (hitch, mode start seen late, MP correction,
			-- a restart seen late) draws as before, never a GFR 0 pop mid-motion
			if st.cutseg == drawn.seg and t <= DS.FIRST_HOLD_GFR + tick_gfr + EPS then
				st.hdone, st.hr0, st.hD = nil, r, math.min(math.max(t, 0), DS.FIRST_HOLD_GFR)
			else
				st.hr0, st.hD = nil, 0
			end
		end
		if drawn.seg == st.hseg and st.hr0 then
			held = not st.hdone and (r - st.hr0) * rate < DS.FIRST_HOLD_GFR - EPS
			if not held then st.hdone = true end -- (over once: a clock that slows down later does not bring it back)
			t = t - st.hD
			if t < 0 then t = 0 end
			-- float guard: the hold ends exactly 1 GFR in, where the delayed clock is 1 (KH2 clock 2)
			if not held and t < 1 and t > 1 - 1e-6 then t = 1 end
		end
	end
	-- never back within one run of a motion (a correction that puts the clock behind what was drawn: hold until it
	-- catches up)
	if st.last_seg == drawn.seg and t < st.last_t then t = st.last_t end
	st.last_seg, st.last_t = drawn.seg, t
	if kq then t = held and 0 or DS.kh2_shown(kh2(t)) end
	return t, yaw_between(st, r), drawn.info
end

-- DS.sample: the facing: a ramp over one tick from the facing drawn when a new tick value is seen
local function yaw_at(st, now)
	local a = (now - st.yaw_at) / st.tick
	if a < 0 then a = 0 elseif a > 1 then a = 1 end
	return DS.lerp_angle(st.yaw0, st.yaw, a)
end

function DS.sample(st, now, key, t, yaw, tick_s)
	local tick_gfr = tick_s * GFR_S
	if st.key == nil then
		st.key, st.tl, st.seen, st.td, st.last = key, t, now, t, now
		st.yaw, st.yaw0, st.yaw_at, st.tick = yaw, yaw, now, tick_s
		return t, yaw
	end
	st.tick = tick_s
	-- the motion time: a clock at 60 GFR/s locked onto the tick values (one tick behind, as the engine's origin)
	if key ~= st.key then
		st.td = t - tick_gfr       -- a new motion: from its start, one tick behind
		if st.td < 0 then st.td = 0 end
		st.seen = now
	elseif t < st.tl or t - st.tl > DS.SNAP_GFR then
		st.td, st.seen = t, now    -- the same motion restarted / a hitch: drawn at once
	elseif t ~= st.tl then
		st.seen = now
	end
	st.key, st.tl = key, t
	local dt = now - st.last
	if dt < 0 then dt = 0 end
	st.last = now
	st.td = st.td + dt * GFR_S
	local target = t + (now - st.seen) * GFR_S - tick_gfr
	if target > t then target = t end
	local k = dt / DS.TAU
	if k > 1 then k = 1 end
	st.td = st.td + (target - st.td) * k
	if st.td > t then st.td = t end
	if st.td < 0 then st.td = 0 end
	-- the facing
	if yaw ~= st.yaw then
		local dy = yaw_at(st, now)
		if math.abs(wrap(yaw - dy)) > DS.SNAP_DEG then dy = yaw end
		st.yaw0, st.yaw, st.yaw_at = dy, yaw, now
	end
	return st.td, yaw_at(st, now)
end

return DS
