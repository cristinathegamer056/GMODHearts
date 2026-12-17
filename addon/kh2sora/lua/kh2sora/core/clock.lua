-- Frame clock: converts real seconds into whole KH2 game frames (GFR, 60 per second), keeping the remainder.
-- Pure: no GMod globals. Under GMod: local Clock = include("kh2sora/core/clock.lua").
-- Under LuaJIT tests: require("kh2sora.core.clock").
local Clock = {}

Clock.GFR_PER_SECOND = 60 -- PUBLIC: KH2 logic runs at 60 GFR/s

-- Float guard: a frac within EPS below a whole frame counts as that frame, so 60 steps of exactly 1/60 s give 60
-- and accumulated rounding error cannot hold a frame back. Far below any real dt (1e-9 GFR = 1.7e-11 s).
local EPS = 1e-9

local MAX_DT = 3600 -- seconds; anything larger is a bad timestamp, not a frame

function Clock.new()
	return { frac = 0 }
end

-- Adds dt_seconds to the clock; returns the integer number of GFR that became due. frac stays in [0, 1).
-- A negative, NaN, infinite or absurd (> MAX_DT) dt returns 0 and leaves the clock unchanged.
function Clock.advance(clock, dt_seconds)
	if type(dt_seconds) ~= "number" or dt_seconds ~= dt_seconds or dt_seconds < 0 or dt_seconds > MAX_DT then
		return 0
	end
	local f = clock.frac + dt_seconds * Clock.GFR_PER_SECOND
	local steps = math.floor(f + EPS)
	f = f - steps
	if f < 0 then f = 0 end -- the EPS snap can leave -tiny
	clock.frac = f
	return steps
end

-- D4 (kh2sora_feature_chaintime): KH2's motion clock shows a new motion at GFR 0 for one frame, then 2, 3, 4 (EXE
-- EXE: f == 0 and f + dt == 1 -> 2). Clock.kh2(e): the clock after e frames of real time since the motion began,
-- drawn continuously (twice the rate over the first frame, so frame 1 = 2 as KH2; e + 1 after it). Clock.kh2_inv: back.
function Clock.kh2(e)
	if e < 1 then return 2 * e end
	return e + 1
end
function Clock.kh2_inv(k)
	if k < 2 then return k / 2 end
	return k - 1
end
-- D-C1 (with kh2sora_feature_chaintime): the clock as drawn: KH2 shows a new motion at GFR 0 for the whole first frame,
-- then 2 (EXE); a KH2 clock value under 2 (Clock.kh2 of less than one frame) is drawn as 0
function Clock.kh2_shown(k)
	if k < 2 then return 0 end
	return k
end
-- the motion time a Loco state shows between its steps: gfr (the motion clock on the last step, core/loco.lua) and the
-- GFR since then (0..2). A motion at its GFR 0 (begun on that step) runs 0 -> 2 over its first frame (Clock.kh2).
function Clock.motion_time(gfr, since)
	if gfr == 0 then return Clock.kh2(since) end
	return gfr + since
end

return Clock
