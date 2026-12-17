-- combofix chain timing (kh2sora_feature_chaintime): D4 KH2's motion clock (a new motion shows GFR 0 for one frame, then
-- 2, 3, 4 ...: EXE) and C4 an attack press read on the frame it comes, between the 2-GFR Loco steps (KH2
-- reads the pad and the ALLOW_COMBO range every frame: EXE order, EXE gate; no buffer EXE).
-- Frame model: Loco steps on even frames (0, 2, 4 ...); a press on frame F is given to the step on frame ceil(F / 2) x 2,
-- with attack_sub = 1 when F is odd (the frame between the steps). KH2 reference: the swing begun on frame f0 shows
-- clock 0 on f0 and f - f0 + 1 on later frames; a press on frame F chains when that clock >= combo_from (and the swing
-- has hit); the new swing begins on frame F.
local check = require("lib.check")
local function truthy(c, msg) check.eq(c and true or false, true, msg) end
local Loco = require("kh2sora.core.loco")
local Combo = require("kh2sora.core.combo")
local Clock = require("kh2sora.core.clock")
local DS = require("kh2sora.core.drawsmooth")
local Params = require("kh2sora.core.params")
local Stick = require("kh2sora.core.stick")
local GROUNDW = { on_ground = true, got_dz = 0, req_dz = 0 }

Combo.set_data(require("fixtures.combat_ref"))
local ROOT = require("fixtures.root_ref")
Loco.set_root(ROOT)

local function mover(B, req)
	B.x, B.z = B.x + req.move.x, B.z + req.move.z
	return { on_ground = true, got_dz = 0, req_dz = 0 }
end

-- a frame-driven Sora: run(frames, presses) steps on even frames up to `frames`; presses = { [frame] = true }
local function new(kq)
	return { s = Loco.new(0), B = { x = 0, z = 0, w = nil }, f = -2, kq = kq, log = {} }
end
local function step_to(S, frame, presses)
	-- one step on `frame` (even), with a press made on frame - 1 (sub 1) or on frame (sub 2)
	local inp = { kh2clock = S.kq, connected = true, combo_ctx = { targets = {} } }
	if presses[frame - 1] then
		inp.attack_pressed, inp.attack_sub = true, 1
	elseif presses[frame] then
		inp.attack_pressed = true
	end
	local req = Loco.step(S.s, inp, S.B.w)
	S.B.w = mover(S.B, req)
	S.f = frame
	if S.s.ev.swing_start then
		-- the frame the swing began: this step's frame, or the one before it for a press read there
		S.log[#S.log + 1] = { atk = S.s.atk, frame = S.s.ev.swing_sub and frame - 1 or frame, gfr = S.s.gfr }
	end
end
local function run(S, last, presses)
	for fr = S.f + 2, last, 2 do step_to(S, fr, presses) end
end

check.run("chaintime: Clock.kh2 / kh2_inv / motion_time (EXE)", function()
	check.eq(Clock.kh2(0), 0); check.eq(Clock.kh2(1), 2); check.eq(Clock.kh2(2), 3); check.eq(Clock.kh2(0.5), 1)
	check.eq(Clock.kh2_inv(2), 1); check.eq(Clock.kh2_inv(3), 2); check.eq(Clock.kh2_inv(1), 0.5)
	check.eq(Clock.motion_time(0, 0), 0); check.eq(Clock.motion_time(0, 1), 2); check.eq(Clock.motion_time(0, 1.5), 2.5)
	check.eq(Clock.motion_time(3, 0.4), 3.4); check.eq(Params.firstFrameSkip.value, 1)
end)

check.run("chaintime: D4 the motion clock per step: 0, 3, 5 (KH2 0, 2, 3, 4, 5); off: 0, 2, 4", function()
	local S = new(true)
	run(S, 0, { [0] = true })
	check.eq(S.s.atk, "a300"); check.eq(S.s.gfr, 0)
	run(S, 2, {}); check.eq(S.s.gfr, 3)
	run(S, 4, {}); check.eq(S.s.gfr, 5)
	local O = new(false)
	run(O, 4, { [0] = true })
	check.eq(O.s.gfr, 4)
end)

check.run("chaintime: D4 the root covers the KH2 clock: GFR 0..3 on the start step, then 3..5", function()
	local z = ROOT.a300.z
	local S = new(true)
	run(S, 0, { [0] = true })
	check.near(S.B.z, z[3] - z[0], 1e-9, "start step: GFR 0..3")
	run(S, 2, {})
	check.near(S.B.z, z[5] - z[0], 1e-9, "then 3..5")
	local O = new(false)
	run(O, 2, { [0] = true })
	check.near(O.B.z, z[4] - z[0], 1e-9, "off: 0..2, 2..4")
end)

check.run("chaintime: C4 a302 -> a304 lands on KH2's frame (clock 44 = 43 frames in), read between the steps", function()
	local S = new(true)
	-- a300 on frame 0; its clock is 23 on frame 22 (a step frame): a302 begins there
	run(S, 22, { [0] = true, [22] = true })
	check.eq(S.s.atk, "a302"); check.eq(S.log[2].frame, 22)
	-- a302's clock is 43 on frame 64 (refused: no buffer) and 44 on frame 65 (between the steps): a304 begins on 65
	run(S, 66, { [64] = true, [65] = true })
	check.eq(S.s.atk, "a304")
	check.eq(S.log[3].frame, 65, "KH2: frame 22 + 43")
	check.eq(S.s.gfr, 2, "one frame old on the step: 0 then 2")
	run(S, 68, {}); check.eq(S.s.gfr, 4)
	-- off (the step clock 0, 2, 4): a300's 23 is read on the step with GFR 24 (frame 24); a302's 44 on frame 24 + 44 = 68,
	-- where KH2 (a302 from frame 24) would chain on frame 67
	local O = new(false)
	run(O, 24, { [0] = true, [22] = true, [24] = true })
	check.eq(O.s.atk, "a302"); check.eq(O.log[2].frame, 24)
	run(O, 68, { [66] = true, [67] = true, [68] = true })
	check.eq(O.s.atk, "a304"); check.eq(O.log[3].frame, 68)
end)

check.run("chaintime: C4 a press before the window is refused on its own frame, not kept for the step", function()
	local S = new(true)
	run(S, 22, { [0] = true, [22] = true }) -- a302 from frame 22
	run(S, 64, { [63] = true }) -- frame 63 = a302 clock 42: refused
	check.eq(S.s.atk, "a302")
	run(S, 70, {})
	check.eq(S.s.atk, "a302", "no buffer: nothing chained later")
	-- a300's window 23: frame 21 = clock 22 (refused), frame 22 = 23 (accepted)
	local T = new(true)
	run(T, 22, { [0] = true, [21] = true })
	check.eq(T.s.atk, "a300")
	run(T, 24, { [23] = true }) -- frame 23 = clock 24: accepted between the steps
	check.eq(T.s.atk, "a302"); check.eq(T.log[2].frame, 23)
end)

check.run("chaintime: C4 a swing from idle on the frame between the steps", function()
	local S = new(true)
	run(S, 10, {})
	run(S, 12, { [11] = true })
	check.eq(S.s.atk, "a300"); check.eq(S.log[1].frame, 11); check.eq(S.s.gfr, 2)
	local z = ROOT.a300.z
	run(S, 14, {})
	check.near(S.B.z, z[6] - z[0], 1e-9, "its root: 0..4 on the step after the press, then 4..6")
end)

-- D-C1: KH2 shows a new motion at GFR 0 for its whole first frame, then 2 (EXE): the drawn clock holds 0 for
-- the first 1/60 s, then e + 1 (Clock.kh2_shown on a KH2 clock value: < 2 = the first frame = 0)
check.run("chaintime: D-C1 Clock.kh2_shown: 0 over the first frame, then the KH2 clock", function()
	check.eq(Clock.kh2_shown(0), 0); check.eq(Clock.kh2_shown(1), 0); check.eq(Clock.kh2_shown(1.999), 0)
	check.eq(Clock.kh2_shown(2), 2); check.eq(Clock.kh2_shown(2.35), 2.35); check.eq(Clock.kh2_shown(Clock.kh2(0.99)), 0)
	check.eq(DS.kh2_shown(1.5), 0); check.eq(DS.kh2_shown(3), 3)
end)

check.run("chaintime: DS.draw kq: a swing begun on tick 10.0 draws 0 over its first frame (D-C1), then 2, 1 GFR / GFR", function()
	local TG = 0.9
	local st = DS.new()
	DS.draw(st, 9.5, 10, "idle:nil", 100, 0, TG, "idle", 1, true)
	-- tick 11: the swing is 0.9 frames old = KH2 clock 1.8; tick 12: 1.8 frames = 2.8
	local t1, _, i1 = DS.draw(st, 10.5, 11, "attack:a300", Clock.kh2(0.9), 0, TG, "a300", 2, true)
	check.eq(i1, "a300")
	check.near(t1, 0, 1e-9, "0.45 frames in: still GFR 0 (D-C1; was 0.9)")
	-- fxjump (project decision): GFR 0 is held for 1 GFR of render time from the FIRST DRAWN frame (r 10.5): at r 11.5
	-- only 0.9 GFR of it has passed
	local t2 = DS.draw(st, 11.5, 12, "attack:a300", Clock.kh2(1.8), 0, TG, "a300", 2, true)
	check.near(t2, 0, 1e-9, "0.9 GFR after the first drawn frame: still GFR 0")
	-- r 12.0: the hold is over; drawn 0.45 GFR late (the motion time at the first drawn frame), 1.35 frames in -> 1.35
	-- - 0.45 = 0.9 + ... = KH2 clock of (12.0 - 10.5) x 0.9 = 1.35 -> 2.35
	local t3 = DS.draw(st, 12.0, 12, "attack:a300", Clock.kh2(1.8), 0, TG, "a300", 2, true)
	check.near(t3, Clock.kh2(1.35), 1e-9, "after the hold: 2.35 (delay 0.45 GFR)")
	local t4 = DS.draw(st, 11.9, 12, "attack:a300", Clock.kh2(1.8), 0, TG, "a300", 2, true)
	check.near(t4, 2.35, 1e-9, "never back within the run")
end)

-- fxjump (project decision, D-C1 as KH2 EXE): the first DRAWN frame of a new motion is GFR 0 whatever the frame's
-- phase in the tick; GFR 0 stays for 1 GFR (1/60 s) of render time, then the clock runs on with no backward step,
-- drawn at most 1 GFR late. Engine model as test_drawsmooth D1: frames at fps, tick = floor(now / TI), r = now / TI - 1.
-- The bidle -> a300 case measured on g1 (fx-firstswing.md): the press tick carries raw 2.80 (C4: 1.8 GFR into the swing).
local function swing_frames(fps, phase)
	local TI, TG = 0.015, 0.9
	local st = DS.new()
	local out = {}
	local t0 = 100 * TI + phase * TI -- the first frame of the press tick 100 lands at `phase` of it
	local now = t0 - math.ceil(3 * TI * fps) / fps -- a few ticks of bidle first (t0 on the frame grid)
	while now < t0 + 0.2 do
		local c = now / TI
		local tick = math.floor(c + 1e-9)
		local key, raw
		if tick < 100 then key, raw = "idle:bidle", 150 + (tick - 90) * TG
		else key, raw = "attack:a300", Clock.kh2(1.8 + (tick - 100) * TG) end
		local t = DS.draw(st, c - 1, tick, key, raw, 0, TG, key, key == "idle:bidle" and 7 or 8, true)
		out[#out + 1] = { r = c - 1, key = key, t = t, raw = raw, tick = tick }
		now = now + 1 / fps
	end
	return out
end

check.run("fxjump D-C1: the first drawn frame of a new motion is GFR 0 at any phase / fps, held 1 GFR, then on", function()
	for _, fps in ipairs({ 60, 144, 300 }) do
		for _, phase in ipairs({ 0.0, 0.05, 0.1, 0.11, 0.2, 0.3, 0.45, 0.7, 0.99 }) do
			local f = swing_frames(fps, phase)
			local first
			for i, x in ipairs(f) do if x.key == "attack:a300" then first = i break end end
			local tag = string.format("fps %d phase %.2f", fps, phase)
			truthy(first, tag .. ": swing seen")
			check.near(f[first].t, 0, 1e-9, tag .. ": first drawn frame = GFR 0")
			local r0, prev, left = f[first].r, 0, nil
			for i = first + 1, #f do
				local x = f[i]
				local e = (x.r - r0) * 0.9
				if e < 1 - 1e-9 then
					check.near(x.t, 0, 1e-9, tag .. ": GFR 0 held below 1 GFR of render time")
				else
					truthy(x.t >= prev - 1e-9, tag .. ": never back")
					-- the plain D-C1 clock: the motion time at the render time (never past the tick value)
					local real = Clock.kh2_inv(x.raw) - (x.tick - x.r) * 0.9
					if real > Clock.kh2_inv(x.raw) then real = Clock.kh2_inv(x.raw) end
					if not left then
						left = x.t
						truthy(x.t >= 2 - 1e-9, tag .. ": leaves 0 for 2 or more, got " .. x.t)
					end
					truthy(Clock.kh2_inv(x.t) <= real + 1e-6, tag .. ": never ahead of the plain clock")
					truthy(Clock.kh2_inv(x.t) >= real - 1 - 1e-6, tag .. ": drawn at most 1 GFR (1/60 s) late")
				end
				prev = x.t
			end
			truthy(left, tag .. ": GFR 0 left again")
		end
	end
end)

check.run("fxjump D-C1: no hold on a same-motion tick, a snap-back reset, or chaintime off", function()
	local TG = 0.9
	-- chaintime off (kq nil): unchanged (the plain clock: 0.45 at r 10.5)
	local st = DS.new()
	DS.draw(st, 9.5, 10, "idle:nil", 100, 0, TG, "idle", 1)
	check.near(DS.draw(st, 10.5, 11, "attack:a300", 0.9, 0, TG, "a300", 2), 0.45, 1e-9, "kq off: the plain clock")
	-- review M2: a snap-back far back that makes a NEW seg (a reset: step back > SNAP_HOLD_S, not a cut): drawn at the
	-- corrected time at once, no GFR 0 hold (raw 5 at tick 10, render 9.5: 5 - 0.45 = 4.55 -> KH2 5.55)
	local s2 = DS.new()
	DS.draw(s2, 49.5, 50, "attack:a302", Clock.kh2(20), 0, TG, "a302", 3, true)
	local t = DS.draw(s2, 9.5, 10, "attack:a302", Clock.kh2(5), 0, TG, "a302", 3, true)
	check.eq(s2.resets, 1, "the reset path")
	check.near(t, 5.55, 1e-9, "a new-seg reset mid-motion is drawn at once, not held at 0")
	-- the same motion on the next ticks: one hold only
	local s3 = DS.new()
	DS.draw(s3, 9.5, 10, "idle:nil", 100, 0, TG, "idle", 1, true)
	DS.draw(s3, 10.0, 11, "attack:a300", Clock.kh2(0.9), 0, TG, "a300", 2, true)
	local a = DS.draw(s3, 11.2, 12, "attack:a300", Clock.kh2(1.8), 0, TG, "a300", 2, true)
	local b = DS.draw(s3, 12.2, 13, "attack:a300", Clock.kh2(2.7), 0, TG, "a300", 2, true)
	truthy(a >= 2 and b > a, "no second hold on later ticks: " .. a .. " " .. b)
end)

-- fxjump fix round 1 (review-fxjump I1): only a FRESH cut is held (first drawn at most FIRST_HOLD_GFR + one tick in);
-- a cut first drawn well into its motion (hitch, late mseq, MP correction, a restart seen late) draws as before
check.run("fxjump I1: a cut first drawn ~10 GFR in is not held; nor a restart (mseq) first seen at 4.4", function()
	local TG = 0.9
	local st = DS.new()
	DS.draw(st, 9.5, 10, "attack:a300", Clock.kh2(20), 0, TG, "a300", 2, true)
	-- a302 at tick 11, 10 GFR in: render 10.5 -> 10 - 0.45 = 9.55 -> KH2 10.55 (main)
	check.near(DS.draw(st, 10.5, 11, "attack:a302", Clock.kh2(10), 0, TG, "a302", 3, true), 10.55, 1e-9, "no GFR 0 pop")
	check.near(DS.draw(st, 10.9, 11, "attack:a302", Clock.kh2(10), 0, TG, "a302", 3, true), 10.91, 1e-9, "runs on")
	-- the MP case (fxj_dcmp-g1 seg 3): the same flinch restarted (new mseq), first seen with KH2 raw 4.4
	local s2 = DS.new()
	DS.draw(s2, 9.5, 10, "flinch:flinch_f", Clock.kh2(20), 0, TG, "flinch", 5, true)
	local t = DS.draw(s2, 10.9, 11, "flinch:flinch_f", 4.4, 0, TG, "flinch", 6, true)
	check.near(t, Clock.kh2(Clock.kh2_inv(4.4) - 0.1 * TG), 1e-9, "a late restart: no hold (4.31)")
	local t2 = DS.draw(s2, 11.3, 12, "flinch:flinch_f", 5.3, 0, TG, "flinch", 6, true)
	truthy(t2 > t and (t2 - t) < 1, "and no jump after: " .. t .. " -> " .. t2)
	-- the edge: a cut first drawn at FIRST_HOLD_GFR + one tick (1.9) is still held
	local s3 = DS.new()
	DS.draw(s3, 9.5, 10, "idle:nil", 100, 0, TG, "idle", 1, true)
	check.near(DS.draw(s3, 11.0, 11, "attack:a300", Clock.kh2(1.9), 0, TG, "a300", 2, true), 0, 1e-9, "1.9 in: held")
end)

-- review M1: a cut in the SAME tick (the same-tick branch: a prediction re-run whose key changed) is a fresh cut too
check.run("fxjump M1: a same-tick cut first drawn 1.44 GFR in shows GFR 0", function()
	local TG = 0.9
	local st = DS.new()
	DS.draw(st, 9.5, 10, "idle:nil", 100, 0, TG, "idle", 1, true)
	DS.draw(st, 10.2, 11, "idle:nil", 100.9, 0, TG, "idle", 1, true)
	-- tick 11 again, now a300 at KH2 raw 2.8 (1.8 in): render 10.6 -> 1.8 - 0.36 = 1.44 (main: 2.44)
	check.near(DS.draw(st, 10.6, 11, "attack:a300", Clock.kh2(1.8), 0, TG, "a300", 2, true), 0, 1e-9, "held at 0")
	-- hold over 1 GFR later (render 11.72): delayed by 1 (capped) -> 1.8 + 0.72 x 0.9 - ... = KH2 of (1.44 + 1.008 - 1)
	local t = DS.draw(st, 11.72, 12, "attack:a300", Clock.kh2(2.7), 0, TG, "a300", 2, true)
	check.near(t, Clock.kh2(2.7 - 0.28 * TG - 1), 1e-9, "then 1 GFR late")
end)

-- review M3: a chained cut while the old motion is drawn late: the old one at its own delay up to the cut, never back,
-- and each new motion at most 1 GFR late
check.run("fxjump M3: a300 (held, 1 GFR late) -> a302 cut: old drawn at t - 1 to the cut, never back", function()
	local TG = 0.9
	local st = DS.new()
	DS.draw(st, 9.5, 10, "idle:nil", 100, 0, TG, "idle", 1, true)
	-- a300 first drawn 1.17 in (hD capped at 1)
	check.near(DS.draw(st, 10.3, 11, "attack:a300", Clock.kh2(1.8), 0, TG, "a300", 2, true), 0, 1e-9, "a300 held")
	local p = DS.draw(st, 12.9, 13, "attack:a300", Clock.kh2(3.6), 0, TG, "a300", 2, true)
	check.near(p, Clock.kh2(3.6 - 0.1 * TG - 1), 1e-9, "a300 1 GFR late")
	-- a302 at tick 14, 0.45 in (began at render 13.5): render 13.2 is before the cut -> the old a300, run on, 1 late
	local o = DS.draw(st, 13.2, 14, "attack:a302", Clock.kh2(0.45), 0, TG, "a302", 3, true)
	check.near(o, Clock.kh2(3.6 + 0.2 * TG - 1), 1e-9, "old a300 at t - hD")
	truthy(o >= p, "never back")
	-- render 13.7: a302's first drawn frame (0.18 in): GFR 0, held 1 GFR, then at most 1 GFR late
	check.near(DS.draw(st, 13.7, 14, "attack:a302", Clock.kh2(0.45), 0, TG, "a302", 3, true), 0, 1e-9, "a302 GFR 0")
	check.near(DS.draw(st, 14.6, 15, "attack:a302", Clock.kh2(1.35), 0, TG, "a302", 3, true), 0, 1e-9, "held 0.81")
	local n = DS.draw(st, 14.9, 15, "attack:a302", Clock.kh2(1.35), 0, TG, "a302", 3, true)
	check.near(n, Clock.kh2(1.35 - 0.1 * TG - 0.18), 1e-9, "a302 0.18 late (its own delay)")
end)

-- fix round 1 (review-D4 Important 1): a motion a hit / block / landing starts on this step is never "fresh" (its
-- first step shows the same GFR whatever Sora did on the step before)
local HIT = { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false }
check.run("chaintime fix 1: a flinch over a swing at its GFR 0 starts at 2, as over one at GFR 5", function()
	local a = new(true)
	run(a, 0, { [0] = true })
	check.eq(a.s.gfr, 0)
	local req = Loco.step(a.s, { kh2clock = true, hit = HIT }, a.B.w)
	check.eq(a.s.mode, "flinch"); check.eq(a.s.gfr, 2, "not 3: the swing's first-frame skip is not the flinch's")
	a.B.w = mover(a.B, req)
	Loco.step(a.s, { kh2clock = true }, a.B.w)
	check.eq(a.s.gfr, 4)
	local b = new(true)
	run(b, 4, { [0] = true })
	check.eq(b.s.gfr, 5)
	Loco.step(b.s, { kh2clock = true, hit = HIT }, b.B.w)
	check.eq(b.s.mode, "flinch"); check.eq(b.s.gfr, 2)
end)

check.run("chaintime fix 1: a Reflect shows 0, then 3 (KH2 0, 2, 3); over a fresh Guard too", function()
	local NEUTRAL = Stick.read(0, 0)
	local function guard()
		local s = Loco.new(0)
		Loco.step(s, { kh2clock = true }, GROUNDW)
		Loco.step(s, { kh2clock = true, stick = NEUTRAL, roll_pressed = true, roll_level = 1, guard_on = true }, GROUNDW)
		return s
	end
	local s = guard()
	check.eq(s.mode, "guard"); check.eq(s.gfr, 0)
	while s.gfr < 10 do Loco.step(s, { kh2clock = true }, GROUNDW) end
	Loco.step(s, { kh2clock = true, block = { seq = 1, dir = { x = 1, y = 0 } } }, GROUNDW)
	check.eq(s.mode, "reflect"); check.eq(s.gfr, 0)
	Loco.step(s, { kh2clock = true }, GROUNDW)
	check.eq(s.gfr, 3)
	-- a hit on the step right after a Guard began (its GFR 0): the flinch starts at 2 (no first-frame skip carried over)
	local t = guard()
	Loco.step(t, { kh2clock = true, hit = HIT }, GROUNDW)
	if t.mode == "flinch" then check.eq(t.gfr, 2) end
end)

-- fix round 1 (review-D4 Important 2): a press on the frame between the steps where the old swing ends (free) is read
-- from idle there (motion clock before the commands, Ref 25.2), not thrown away
check.run("chaintime fix 2: a press on the frame an A304 ends starts a new A300 there", function()
	local S = new(true)
	-- a300 on 0, a302 on 22, a304 on 66 (step frames: a302 clock 44 on frame 66 = 22 + 43 + 1 frame of the skip)
	run(S, 22, { [0] = true, [22] = true })
	run(S, 66, { [66] = true })
	check.eq(S.s.atk, "a304"); check.eq(S.s.gfr, 0)
	local free_at = Combo.motion_info("a304", 80).free and 80 or nil
	check.eq(free_at, 80, "fixture: a304 free at its end")
	-- a304 from frame 66: clock 79 on frame 144 (a step), 80 on frame 145 (between): a press there
	run(S, 144, {})
	check.eq(S.s.atk, "a304"); check.eq(S.s.gfr, 79)
	run(S, 146, { [145] = true })
	check.eq(S.s.mode, "attack"); check.eq(S.s.atk, "a300", "read from idle on its own frame")
	check.eq(S.log[#S.log].frame, 145); check.eq(S.s.gfr, 2)
	-- without the press: idle from that frame, and no swing
	local T = new(true)
	run(T, 22, { [0] = true, [22] = true })
	run(T, 66, { [66] = true })
	run(T, 146, {})
	check.eq(T.s.mode == "attack", false)
end)

check.run("chaintime fix 2: an unchained A300 ending on the frame between keeps its command lock (KH2 trigger 16)", function()
	local S = new(true)
	S.kq = true
	run(S, 0, { [0] = true })
	-- no hit: a fresh Sora (connected input off)
	S.s.connected = false
	local function stepc(fr, sub)
		local inp = { kh2clock = true, combo_ctx = { targets = {} } }
		if sub then inp.attack_pressed, inp.attack_sub = true, 1 end
		local req = Loco.step(S.s, inp, S.B.w); S.B.w = mover(S.B, req)
	end
	while S.s.gfr < 47 do stepc() end
	check.eq(S.s.gfr, 47)
	stepc(nil, true) -- the frame between: clock 48 = free; trigger 16 locks the command: refused
	check.eq(S.s.mode == "attack", false)
	check.eq(S.s.cmd_lock > 0, true)
end)

check.run("chaintime B3: a swing begun between the steps starts its move from that frame (the old root's tail undone)", function()
	-- P4 / landing-movement.md B3: the last a302 step moved its root over [43, 45]; a304 begins on frame 65 = a302's 44,
	-- so a302's root over [44, 45] never happened: the step's rewind takes it back (Ref 7.1 A302 fixture: 2.7875 cm/GFR)
	local S = new(true)
	run(S, 64, { [0] = true, [22] = true, [64] = true })
	check.eq(S.s.atk, "a302"); check.eq(S.s.gfr, 43)
	local inp = { kh2clock = true, connected = true, combo_ctx = { targets = {} }, attack_pressed = true, attack_sub = 1 }
	local req = Loco.step(S.s, inp, S.B.w)
	check.eq(S.s.atk, "a304")
	check.eq(type(req.rewind), "table", "a rewind on the cut step")
	check.near(req.rewind.z, -(264.4 - 219.8) / 16, 1e-6, "a302's root over [44, 45], backwards")
	check.near(req.rewind.x, 0, 1e-9)
	check.near(req.move.z, 127.0 * 4 / 36, 1e-6, "a304's own root over its frames 0, 2, 3 (to 4) as before (the fixture line)")
	-- no rewind on a step-frame press (sub 2: the old swing ran exactly to this step) nor with chaintime off
	local T = new(true)
	run(T, 64, { [0] = true, [22] = true })
	inp = { kh2clock = true, connected = true, combo_ctx = { targets = {} }, attack_pressed = true }
	req = Loco.step(T.s, inp, T.B.w)
	check.eq(T.s.atk, "a304")
	check.eq(req.rewind, nil)
	local O = new(false)
	run(O, 66, { [0] = true, [22] = true, [24] = true })
	inp = { kh2clock = false, connected = true, combo_ctx = { targets = {} }, attack_pressed = true, attack_sub = 1 }
	req = Loco.step(O.s, inp, O.B.w)
	check.eq(req.rewind, nil)
end)
