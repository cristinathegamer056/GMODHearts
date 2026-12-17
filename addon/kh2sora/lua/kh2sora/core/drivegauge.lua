-- KH2's Drive gauge plate state (HUD plan H1 task 5; spec G3) from Drive Forms stage 1's networked values: DrivePts
-- (Int, 100 a bar), FormLeft / FormTotal (Float, GFR), kh2sora_drive_max (bars). No gauge logic moves here: the server
-- (sv_drive.lua, core/drive.lua) owns the numbers; this only says what the plate shows. Pure: no GMod globals.
-- Under GMod: local DriveGauge = include("kh2sora/core/drivegauge.lua").
--   DriveGauge.view(pts, max_bars, form_left, form_total [, out [, rad [, fg]]]) -> v = { (out: reused; rad: the bake's
--     rad_per_point; fg true: KH2's own form gauge, below; else the Drive plate stands in for it, our look)
--     form     form_total > 0 (in a Drive Form),
--     bars     base: min(floor(pts / 100), max_bars); form: ceil(form_left / Params.driveTime) (GUESS),
--     full     base: bars >= max_bars; form: false,
--     fill_pts base: pts % 100; form: (form_left % driveTime) / driveTime x 100,
--     angle    Params.hudDriveRad x (full and Params.hudDriveFullPts or fill_pts)   (the SECTOR_MASK turn) }
--     fg, in a form (EXE): whole frames; bars = the full bars BEHIND the running one
--     (floor(left / per), one less at a full gauge); fill_pts = the running bar (whole at a full gauge); a bar = driveTime
--   DriveGauge.track(st, v [, out]) -> ev (out reused, cleared first; DriveGauge.any(ev) = any set) (st = {} kept by the caller; KH2's tick EXE via Kairi sora_hud.c drive_draw):
--     ev.intro   first view (plate ag 21 once, then 23; PHH EXE via Kairi)
--     ev.mode    base <-> form switch: every group set at once (digit too), no bar-up, no full sound
--     ev.digit   the bars changed (restart ag 28 + bars)
--     ev.barup   ag 22 once. KH2 keeps ONE "the digit rose" flag for both gauges (EXE: each against its own last
--                digit) and only the base tick shows and clears it (EXE). So a bar an orb brings back in a form (fg)
--                bursts after the Revert, and so does a new form whose digit starts above the one the last form ended with
--     ev.full_on / ev.full_off   (ag 20 loops while full)
--     ev.bar_sound / ev.full_sound   drive_full when a rise made it full, else drive_bar with barup unless the gauge is full
--                (and was before the form); never both
--   An intro already full, or a max lowered to the points held, draws ag 20 without a sound (no rise).
--   DriveGauge.reset(st); DriveGauge.evstr(ev) -> "intro" | "digit,barup,full_on" | "-" (log text)
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local DriveGauge = {}

local function P(k) return Params[k].value end

function DriveGauge.view(pts, max_bars, form_left, form_total, out, rad, fg)
	pts, max_bars = tonumber(pts) or 0, tonumber(max_bars) or 0
	form_left, form_total = tonumber(form_left) or 0, tonumber(form_total) or 0
	local per = P("driveBarPoints")
	local v = out or {}
	v.form = form_total > 0
	v.fg = v.form and fg and true or false
	if v.form and fg then
		local n = math.max(1, math.floor(form_total / P("driveTime") + 0.5)) -- the form's bars (core/drive.lua Drive.enter)
		local gfr = math.max(1, math.floor(form_total / n))
		local left = math.max(0, math.floor(form_left))
		v.bars = math.floor(left / gfr)
		v.full = false
		v.fill_pts = (left % gfr) / gfr * per
		if v.bars >= n then v.bars, v.fill_pts = n - 1, per end
	elseif v.form then
		local gfr = P("driveTime")
		local left = math.max(0, form_left)
		v.bars = math.ceil(left / gfr)
		v.full = false
		v.fill_pts = (left % gfr) / gfr * per
	else
		pts = math.max(0, pts)
		v.bars = math.min(math.floor(pts / per), math.max(0, max_bars))
		v.full = max_bars > 0 and v.bars >= max_bars
		v.fill_pts = pts % per
	end
	v.angle = (tonumber(rad) or P("hudDriveRad")) * (v.full and P("hudDriveFullPts") or v.fill_pts)
	return v
end

function DriveGauge.reset(st)
	st.seen, st.form, st.bars, st.glow = nil, nil, nil, nil
	st.base, st.fdigit, st.rise = nil, nil, nil
end

-- the digit against the last one of the same gauge (nil = none yet: no rise)
local function digit(st, k, bars)
	if st[k] and bars > st[k] then st.rise = true end
	st[k] = bars
end

function DriveGauge.track(st, v, out)
	local ev = out or {}
	ev.intro, ev.mode, ev.digit, ev.barup, ev.full_on, ev.full_off = nil, nil, nil, nil, nil, nil
	ev.bar_sound, ev.full_sound = nil, nil
	local first = not st.seen
	if first then
		st.seen, ev.intro = true, true
	elseif v.form ~= st.form then
		ev.mode, ev.digit = true, true
	elseif v.bars ~= st.bars then
		ev.digit = true
	end
	st.form, st.bars = v.form, v.bars
	if v.form then
		if v.fg then digit(st, "fdigit", v.bars) end
		return ev
	end
	digit(st, "base", v.bars)
	if first then
		st.glow = v.full
		return ev
	end
	if v.full and not st.glow then
		ev.full_on, ev.full_sound = true, st.rise
	elseif st.glow and not v.full then
		ev.full_off = true
	end
	st.glow = v.full
	if st.rise then
		ev.barup, ev.bar_sound = true, not v.full or nil
		st.rise = nil
	end
	return ev
end

local ORDER = { "intro", "mode", "digit", "barup", "full_on", "full_off" }

-- any event set (callers build the evstr log text only then)
function DriveGauge.any(ev)
	for _, k in ipairs(ORDER) do
		if ev[k] then return true end
	end
	return false
end

function DriveGauge.evstr(ev)
	local t = {}
	for _, k in ipairs(ORDER) do
		if ev[k] then t[#t + 1] = k end
	end
	return #t > 0 and table.concat(t, ",") or "-"
end

return DriveGauge
