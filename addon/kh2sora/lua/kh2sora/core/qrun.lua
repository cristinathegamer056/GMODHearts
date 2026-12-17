-- KH2's Quick Run (growth 3, the exe's "air slide"; A150 = motion 203, A151 = 204; wisdom task 6): the pure rules. The state machine
-- part is Loco's modes `qrun` / `qrun_end`. Under GMod: local QRun = include("kh2sora/core/qrun.lua").
--   QRun.order(ctx) -> "square" | "roll" | "qrun" | nil   what a Square press is, in KH2's order (EXE):
--     ctx = { stick = bool (active), square = bool (the form has a ptya row Id 11: base Guard, Valor B330), roll_level, roll_motion = bool,
--     qrun_level }. 1: stick at rest and a row 11 -> it. 2: Dodge Roll. 3: Quick Run, which does not test the stick: Wisdom has no row
--     11 and no roll motion, so every press there is a Quick Run. (Before these the exe resets the combo in a free range - the next swing
--     starts a new one anyway - and asks the Pride Lands dash, Glide and the ptya specials 0x25 / 0x0C / 0x26, none of them in here.)
--   QRun.row(level) -> { time, speed, brake, stop, iframes } | nil   DATA fmab rows 0..3
--   QRun.start(s, yaw, level)   yaw = the stick's world direction; with the stick at rest the wanted yaw (+0x7A8): the caller picks
--   QRun.tick(s, held, level) -> nil | "release" | "time" | "end"   once per step after the motion clock: qrun -> qrun_end when Square is up
--     or the timer is over (EXE), "end" = A151 is over (the caller leaves the mode)
--   QRun.physics(s, level) -> dx, dz   the step's move: v x brake, then v x step (EXE)
--   QRun.hold(s) -> bool   range 3 NO_GRAVITY on the current GFR (all of A150, A151 0..28): no walk-off, no fall
--   QRun.from_roll(s, g_prev, held, level) -> bool   A180's frame trigger 34 at GFR 10 is on this step and Square is still held
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local QRun = {}
QRun.MODES = { qrun = true, qrun_end = true }

local function P(k)
	return Params[k].value
end

function QRun.row(level)
	level = tonumber(level)
	if not level or level < 1 then return nil end
	local i = math.min(4, math.floor(level))
	return { time = P("qrunTime")[i], speed = P("qrunSpeed")[i], brake = P("qrunBrake")[i], stop = P("qrunStopBrake"), iframes = P("qrunIframes")[i] }
end

function QRun.order(ctx)
	if not ctx.stick and ctx.square then return "square" end
	if (ctx.roll_level or 0) >= 1 and ctx.roll_motion then return "roll" end
	if (ctx.qrun_level or 0) >= 1 then return "qrun" end
	return nil
end

local function enter(s, mode)
	s.mode, s.gfr, s.anim = mode, 0, nil
	s.mseq = ((s.mseq or 0) + 1) % 65536 -- = core/loco.lua Loco.next_seq
end

function QRun.start(s, yaw, level)
	local r = QRun.row(level)
	enter(s, "qrun")
	s.yaw, s.want_yaw = yaw, yaw
	s.vel.x, s.vel.y, s.vel.z = math.sin(yaw) * r.speed, 0, math.cos(yaw) * r.speed
	s.iframes = math.max(s.iframes or 0, r.iframes) -- EXE (GUESS: a roll's longer rest stays, Kairi sora_qrun.h)
	s.roll_air = false
	s.push.v = 0
	s.land_age, s.takeoff, s.no_steer = -1, 0, 0
	s.held, s.released, s.ceiling_hit = false, false, false
	s.ev.qrun_start = level
end

function QRun.tick(s, held, level)
	if s.mode == "qrun" then
		-- GFR 0 = the press's own step: the timer has not run yet
		local why = s.gfr > 0 and ((not held and "release") or (s.gfr >= QRun.row(level).time and "time")) or nil
		if why then
			enter(s, "qrun_end")
			s.ev.qrun_end = why
		end
		return why
	end
	return s.gfr >= P("qrunEndFrames") and "end" or nil
end

function QRun.physics(s, level)
	local r, step = QRun.row(level), P("physStep")
	local b = s.mode == "qrun" and r.brake or r.stop
	s.vel.x, s.vel.y, s.vel.z = s.vel.x * b, 0, s.vel.z * b
	return s.vel.x * step, s.vel.z * step
end

function QRun.hold(s)
	return s.mode == "qrun" or (s.mode == "qrun_end" and s.gfr < P("qrunHoldEnd"))
end

function QRun.from_roll(s, g_prev, held, level)
	local f = P("qrunFromRoll")
	return s.mode == "roll" and held and (level or 0) >= 1 and g_prev < f and s.gfr >= f and not s.roll_air or false
end

return QRun
