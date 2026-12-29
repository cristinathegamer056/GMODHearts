-- The Keyblade ribbon (FX plan task 4): KH2's pppRyjDrawShipolyBone, the "kiseki" element 10 of W_EX010. Pure, no GMod
-- globals. Under GMod: local Trail = include("kh2sora/core/trail.lua"). Rules: research B section 1 (our notes).
--   Trail.new() -> ribbon
--   Trail.update(ribbon, motionKey, gfr, base, axis, now, window)   every drawn frame. motionKey = motion + KS_mseq (a
--       same-motion restart is a new key); gfr = the drawn motion frame (fractional ok); base = the Keyblade bone origin,
--       axis = unit vector along the blade (KH2 bone 2 -X), both GMod world {x,y,z} (a GMod Vector works too); now in
--       seconds; window = the motion's `trail` list from gen/blade.lua, { {start, stop}, ... } in GFR, start inside, stop out (-1 = open).
--       A new key, a new window, or gfr outside every window empties the ribbon.
--       tail = the look of its steps after the window (gen kiseki.tail: DATA element 10's own programs after their loop): it stays that long,
--       still on the blade; nil = gone on the first frame past the window. Trail.look(ribbon, loop, tail) = the look now
--   Trail.samples(ribbon) -> { {inner, outer}, ... }   the live samples, newest first (after the first-fill trim).
--   Trail.strip(ribbon, segs) -> { {inner, outer, alpha, u}, ... }   segs + 1 points on a natural cubic spline through
--       the samples, newest first; {} with fewer than 2 samples (nothing to draw). Geometry only: no colour, no drawing.
--       strip(ribbon, segs, into): the points are written into that table (filled again by the next call: a draw makes no garbage)
--   ribbon.commits = samples committed since the trail started (read by the tests).
-- KH2 (EXE init, EXE draw, EXE spline, EXE 30 Hz step; DATA element 10 command):
--   * ring of N = trailSamples (A, B) pairs, pre-filled with the first pose;
--   * every drawn frame the head is rewritten from the drawn blade (60 Hz head);
--   * the ring advances (a sample is committed) after the draw of the effect's step frame: once per 2 game frames on
--     the trail's own clock (30 Hz body);
--   * while the ring is in its first fill, identical samples at the old end are left out, so it grows from nothing;
--   * alpha 1 at the newest end -> 0 at the oldest, u along the length, no width taper; no timer;
--   * at the window's close the effect gets loop_end (EXE) and plays out: 3 or 4 steps of 2 GFR, weaker each (DATA).
-- Here: game frame f = (now - t0) * 60 from the trail's first update in the window; step frames are s = 1, 3, 5 ...
-- A committed sample is the blade at the step frame's start, s / 60 s after t0, lerped between the two draws around
-- it (so the ribbon is the same at 60, 144 or 300 fps); it lands on the first update with floor(f) > s (KH2 advances
-- after the step frame's draw). GUESS: the phase. KH2's accumulator (+0xB0) starts at the effect's creation and steps
-- when it reaches 2.0, so the first step is the creation's 2nd frame (s = 1); the exact start value was not read
-- (footage: the first body change of the A300 take lands on an odd frame, research B 1.5).
-- GUESS: the start. Here the ribbon shows 1 frame after the window opens (2 samples on the 2nd update); the footage
-- shows it 2 frames after (research B 1.5, take_live2 2361 for a window from 2359): KH2 probably creates the effect one
-- weapon update after the range bit is set (EXE). Not copied.
-- Window: KH2 runs a range while start <= frame < end (EXE), per whole GFR: {13, 23} = motion frames 13..22, the drawn
-- gfr is tested as floor(gfr) (22.9 is inside, 23 is not), as the hit windows (core/blade.lua).
-- Gaps: KH2 ends the effect when the weapon is hidden (EXE with EXE). Here an update more than
-- 0.25 s (15 game frames) after the previous one (or one going back in time) restarts the trail from the current pose,
-- and one update commits at most trailSamples samples. GUESS (not KH2): 0.25 s is above any normal frame time (20 fps
-- still draws the ribbon) and below a visible stall.
-- KH2's u runs 1/256 .. 255/256 (4.12 fixed 0x10 .. 0xFF0); here 0 .. 1 (the drawing side may inset).
local Params
local Units
if include then
	Params = include("kh2sora/core/params.lua")
	Units = include("kh2sora/core/units.lua")
else
	Params = require("kh2sora.core.params")
	Units = require("kh2sora.core.units")
end

local floor = math.floor

local Trail = {}

local GAME_HZ = 60 -- game frames (GFR) per second: frame step 1.0 per 60 Hz frame (EXE)
local STEP = 2 -- game frames per effect step = per ring advance: accumulator steps at 2.0 (EXE), ring
--                advances only on step frames (EXE)
local MAX_GAP = 15 -- game frames (0.25 s) between updates before the trail restarts (GUESS, see the header)
local EPS = 1e-6

-- keyblades task 8: span = { inner, outer (KH cm from the blade bone along the blade), samples } of the drawn Keyblade
-- (Keyblades.trail), nil = Params (the Kingdom Key: 13.7 / 78.1 / 8)
function Trail.new(span)
	return { active = false, commits = 0, ring = {}, span = span }
end

local function in_window(window, gfr)
	if not window or not gfr then return nil end
	local g = floor(gfr + EPS) -- whole motion frame (range triggers act per GFR)
	for i, w in ipairs(window) do
		if g >= w[1] and (g < w[2] or w[2] < 0) then return i end -- stop -1 = open, to the motion's end (DATA mset range 12: Final's jump, the glides)
	end
	return nil
end

local function samples_of(r)
	return r.span and r.span.samples or Params.trailSamples.value
end

local function pose(r, base, axis)
	local sp = r.span
	local di = Units.khcm_to_u(sp and sp.inner or Params.trailInner.value)
	local do_ = Units.khcm_to_u(sp and sp.outer or Params.trailOuter.value)
	return {
		inner = { x = base.x + axis.x * di, y = base.y + axis.y * di, z = base.z + axis.z * di },
		outer = { x = base.x + axis.x * do_, y = base.y + axis.y * do_, z = base.z + axis.z * do_ },
	}
end

local function lerp3(a, b, w)
	return { x = a.x + (b.x - a.x) * w, y = a.y + (b.y - a.y) * w, z = a.z + (b.z - a.z) * w }
end

local function lerp_pose(a, b, w)
	if w >= 1 then return b end
	if w <= 0 then return a end
	return { inner = lerp3(a.inner, b.inner, w), outer = lerp3(a.outer, b.outer, w) }
end

local function reset(r)
	r.active, r.key, r.widx, r.commits, r.ring, r.snaps, r.prevF, r.ended = false, nil, nil, 0, {}, {}, nil, nil
end

-- another Keyblade's span: the ribbon restarts (never one ribbon between two blades). Call it before update; the same span = nothing
function Trail.set_span(r, span)
	local a, b = r.span, span
	if a == b or (a and b and a.inner == b.inner and a.outer == b.outer and a.samples == b.samples) then return end
	reset(r)
	r.span = span
end

local function start(r, key, widx, now, p)
	reset(r)
	r.active, r.key, r.widx, r.t0, r.prevF = true, key, widx, now, 0
	for i = 1, samples_of(r) do r.ring[i] = p end -- pre-filled with the first pose (EXE)
end

-- the trail's look now: the loop's, after its end tail[step] (KH2 steps its colour every 2 GFR; the first frame is still the loop's)
function Trail.look(r, loop, tail)
	local i = r.ended and floor(((r.prevF or 0) - r.ended + 1 + EPS) / STEP) or 0
	return i > 0 and tail and tail[i] or loop
end

function Trail.update(r, key, gfr, base, axis, now, window, tail)
	local widx = in_window(window, gfr)
	if not widx then
		if not r.active or not tail or #tail == 0 then return reset(r) end
		local f = (now - r.t0) * GAME_HZ
		if not r.ended then r.ended = f end
		if floor((f - r.ended + 1 + EPS) / STEP) > #tail then return reset(r) end
		key, widx = r.key, r.widx -- it plays out on the blade, whatever he does now
	elseif r.ended then
		reset(r) -- a new one (KH2 has the old one's rest beside it: one ribbon a hand here)
	end
	local p = pose(r, base, axis)
	if not r.active or key ~= r.key or widx ~= r.widx then
		start(r, key, widx, now, p)
		return
	end
	local f = (now - r.t0) * GAME_HZ
	local prevF = r.prevF
	if f - prevF > MAX_GAP + EPS or f < prevF then
		start(r, key, widx, now, p) -- a gap: grow from nothing again from here
		return
	end
	local ring, snaps = r.ring, r.snaps
	-- the blade at each step frame's start crossed since the last update, lerped between the two draws around it
	local s = floor(prevF + EPS)
	if s % STEP == 0 then s = s + 1 end -- step frames are odd (s = 1, 3, 5 ...)
	if s <= prevF + EPS then s = s + STEP end
	while s <= f + EPS do
		snaps[s] = lerp_pose(ring[1], p, f > prevF and (s - prevF) / (f - prevF) or 1)
		s = s + STEP
	end
	-- commits owed for the step frames below the current frame (the ring advances after the step frame's draw)
	local k = floor(f + EPS)
	local n = 0
	while STEP * r.commits + 1 < k and n < samples_of(r) do
		local st = STEP * r.commits + 1
		local sample = snaps[st] or ring[1]
		snaps[st] = nil
		ring[#ring] = nil
		table.insert(ring, 2, sample)
		r.commits = r.commits + 1
		n = n + 1
	end
	ring[1] = p -- the head follows the drawn blade every frame
	r.prevF = f
end

local function same(a, b)
	return a.inner.x == b.inner.x and a.inner.y == b.inner.y and a.inner.z == b.inner.z
		and a.outer.x == b.outer.x and a.outer.y == b.outer.y and a.outer.z == b.outer.z
end

-- how many of the ring's samples are live
local function live(r)
	if not r.active then return 0 end
	local ring, n = r.ring, #r.ring
	-- first fill (until the ring has wrapped once): identical samples at the old end are left out
	if r.commits < #ring then
		while n > 1 and same(ring[n], ring[n - 1]) do n = n - 1 end
	end
	return n
end

function Trail.samples(r)
	local out, ring = {}, r.ring
	for i = 1, live(r) do out[i] = ring[i] end
	return out
end

-- Natural cubic spline second derivatives m[1..n] for values y[1..n] at uniform knots 0..n-1 (Thomas algorithm).
local c, d = {}, {} -- (reused, as all the numbers of a strip)
local function spline_m(y, n, m)
	for i = 1, n do m[i] = 0 end
	if n < 3 then return m end
	-- rows i = 2..n-1: m[i-1] + 4 m[i] + m[i+1] = 6 (y[i+1] - 2 y[i] + y[i-1]); m[1] = m[n] = 0
	c[1], d[1] = 0, 0
	for i = 2, n - 1 do
		local rhs = 6 * (y[i + 1] - 2 * y[i] + y[i - 1])
		local den = 4 - c[i - 1]
		c[i] = 1 / den
		d[i] = (rhs - d[i - 1]) / den
	end
	for i = n - 1, 2, -1 do m[i] = d[i] - c[i] * m[i + 1] end
	return m
end

local function spline_at(y, m, n, t)
	local j = floor(t)
	if j >= n - 1 then j = n - 2 end
	if j < 0 then j = 0 end
	local a = t - j
	local b = 1 - a
	local i = j + 1
	return b * y[i] + a * y[i + 1] + ((b * b * b - b) * m[i] + (a * a * a - a) * m[i + 1]) / 6
end

local COORDS = { { "inner", "x" }, { "inner", "y" }, { "inner", "z" }, { "outer", "x" }, { "outer", "y" }, { "outer", "z" } }
local YS, MS, NOTHING = { {}, {}, {}, {}, {}, {} }, { {}, {}, {}, {}, {}, {} }, {}

function Trail.strip(r, segs, into)
	segs = segs or 64 -- GUESS: KH2's ribbon mesh (DPX shape 4) segment count M was not decoded; the fxbake comment says 64
	local s, n = r.ring, live(r)
	if n < 2 or segs < 1 then return into and NOTHING or {} end
	for ci, k in ipairs(COORDS) do
		local y = YS[ci]
		for i = 1, n do y[i] = s[i][k[1]][k[2]] end
		spline_m(y, n, MS[ci])
	end
	local out = into or {}
	for i = 0, segs do
		local f = i / segs
		local t = f * (n - 1)
		local p = out[i + 1]
		if not p then
			p = { inner = {}, outer = {} }
			out[i + 1] = p
		end
		local a, b = p.inner, p.outer
		a.x, a.y, a.z = spline_at(YS[1], MS[1], n, t), spline_at(YS[2], MS[2], n, t), spline_at(YS[3], MS[3], n, t)
		b.x, b.y, b.z = spline_at(YS[4], MS[4], n, t), spline_at(YS[5], MS[5], n, t), spline_at(YS[6], MS[6], n, t)
		p.alpha, p.u = 1 - f, f
	end
	for i = #out, segs + 2, -1 do out[i] = nil end
	return out
end

return Trail
