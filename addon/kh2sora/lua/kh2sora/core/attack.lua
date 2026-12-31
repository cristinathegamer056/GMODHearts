-- KH2 base Sora's swings: the pure parts Loco's `attack` / `airattack` modes use (phase 3 task 4). No GMod globals.
-- Under GMod: local Attack = include("kh2sora/core/attack.lua").
-- Ref = Dusklight Hearts KH2 notes. Port of kairiphys.cpp attack_start_air (600-617) with the
-- KH2 rules of Ref 7.1 / 7.2 / 18.1 / 19 (KH2 wins where they differ).
--   Attack.motion_id(name) -> KH2 motion number (A300 = 151 .. A329 = 180, A330 = 181 ..; 0 = none) (Ref 28.4 header)
--   Attack.motion_name(id) -> "a300" .. | nil                      (the lowercase gen / Combo key)
--       The magic cast motions (magic task 4; DATA 00battle magc) keep their KH2 number: "m056" = 56 .. "m073" = 73.
--   Attack.start_ground(s, entry)   mode attack, GFR 0, no facing snap and no lunge (Ref 7.1: base ground entries have
--                                   speed 0 and no range 24: root motion only; EXE)
--   Attack.start_air(s, entry, tgt[, jh]) -> h, v   mode airattack: the jump arc restarts (EXE) from s.y.
--       tgt = { dx, dz, dist, dy, radius } or nil. dx / dz = horizontal vector to the target (KH cm), dist = its length
--       (centre to centre, nil = from dx / dz), dy = the target's height ABOVE Sora's part centre (up = positive), radius =
--       the target part's radius. No target: h = Jump, v = SpeedMax along the facing. Target: h = clamp(dy, JumpMin,
--       JumpMax), v = clamp((dist - (radius + soraPartR) + DistAdjust) / T(h), SpeedMin, SpeedMax) toward it (Ref 7.2 /
--       19, EXE, radii EXE, T = EXE). v is cm/GFR; SpeedMin -8 = pulled back.
--   Attack.turn(s, deg, tgt_yaw, tgt_dist) -> yaw, turned   ONE GFR of a range 22 / 28 window: at most
--       deg x turnStepMul x pi/180 toward tgt_yaw; none when tgt_dist <= turnNear (EXE, called
--       per GFR by the motion's range handler EXE: our notes). Pure: the
--       caller writes s.yaw and s.want_yaw (the window writes wanted = body, Ref 7.1).
--   Attack.snap(s, deg, tgt_yaw) -> yaw   frame trigger 21 TURN_TO_LOCK @ GFR 0 (aircombo1 task 3): at most deg degrees
--       toward tgt_yaw, wrapped (360 = at once; no turnNear / turnStepMul: a one-shot, not the per-GFR window). Pure: Loco
--       writes s.yaw / s.want_yaw and s.ev.snap. A332 = 360 (DATA bake slots.txt trigger 21 @0; EXE case 0x15
--       -> EXE: KH2 turns him to the hard lock or, without one, the auto target). Ours: Loco snaps only with a lock
--       (our notes D-AC1-2, D-FB-2; fbguard read the trigger 2026-12-19).
--   Attack.step_root(s, root) -> dx, dz, dyaw, dy   one 2-GFR step of the motion's root (track of gen/rootmotion.lua, indexed by
--       GFR, cumulative): [s.gfr, s.gfr + 2] clamped at the table end. The root yaw delta (KH2 model frame) is
--       subtracted from s.yaw and s.want_yaw first, then the z / x delta is rotated into the world by (s.yaw + the
--       root's own yaw so far) (Ref
--       18.1, EXE: body yaw + pi - the motion's root yaw; KH2's pi is its model axes). Missing x / yaw = 0
--       (a332 / a333 / guard: a yaw-only row since aircombo1 task 4, z / x / y all 0; Loco reads a332 / a333 only with
--       kh2sora_feature_aircombo and never the guard row: project decision, vanilla's Guard does not spin). dyaw = the root
--       yaw delta it subtracted, dy = the root's rise (formroot: only Valor's A303 has one) (0 with no root): Loco sums it for A332 / A333 to rewind it on a cut (final review fix 4).
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local PI = math.pi
local sin, cos, sqrt, atan2 = math.sin, math.cos, math.sqrt, math.atan2

local Attack = {}

local function P(k)
	return Params[k].value
end

local function wrap(a)
	while a > PI do a = a - 2 * PI end
	while a < -PI do a = a + 2 * PI end
	return a
end

local CAST_LO, CAST_HI = 56, 73 -- DATA 00battle magc: Fire 56 .. Reflect 73
-- limit task 7: the Limit motions (first id, count, first K number; DATA P_EX100_KH1F.mset slots 844..992 = id x 4)
local LIMIT_RUNS = { { 211, 3, 400 }, { 221, 7, 410 }, { 231, 4, 420 }, { 241, 8, 430 } }
-- "k401" -> 212 | nil / 212 -> "k401" | nil (core/combo.lua uses them too)
function Attack.limit_id(name)
	local k = name and tonumber(string.match(name, "^[Kk](4%d%d)$"))
	for _, r in ipairs(k and LIMIT_RUNS or {}) do
		if k >= r[3] and k < r[3] + r[2] then return r[1] + k - r[3] end
	end
	return nil
end
function Attack.limit_name(id)
	for _, r in ipairs(id and id >= 211 and LIMIT_RUNS or {}) do
		if id >= r[1] and id < r[1] + r[2] then return "k" .. (r[3] + id - r[1]) end
	end
	return nil
end

function Attack.motion_id(name)
	local m = name and tonumber(string.match(name, "^[Mm](%d%d%d)$"))
	if m and m >= CAST_LO and m <= CAST_HI then
		return m
	end
	local k = Attack.limit_id(name)
	if k then return k end
	local n = name and tonumber(string.match(name, "^[Aa](%d+)$"))
	if not n then
		return 0
	elseif n >= 330 then
		return 181 + n - 330
	end
	return 151 + n - 300
end

function Attack.motion_name(id)
	if not id or id <= 0 then
		return nil
	elseif id >= CAST_LO and id <= CAST_HI then
		return string.format("m%03d", id)
	elseif id >= 181 then
		local k = Attack.limit_name(id)
		if k then return k end
		return "a" .. (330 + id - 181)
	end
	return "a" .. (300 + id - 151)
end

-- the swing start common to both (kairiphys swing(): +0x120 bit 25 cleared at the start, EXE)
local function begin(s, entry, mode)
	s.mode, s.gfr = mode, 0
	s.mseq = ((s.mseq or 0) + 1) % 65536 -- = core/loco.lua Loco.next_seq (loco requires this file, not the reverse)
	s.anim = nil
	s.atk = string.lower(entry.name)
	s.swing = (s.swing or 0) + 1
	s.connected = false
	s.takeoff, s.no_steer, s.land_age = 0, 0, -1
	s.held, s.released, s.ceiling_hit = false, false, false
	s.roll_air = false
	s.ev.swing_start = true
end

Attack.begin = begin -- limit task 7: core/limit.lua starts its motions with it

-- keep (wisdom task 5): the motion keeps momentum (range 42): the speed he had goes on
function Attack.start_ground(s, entry, keep)
	begin(s, entry, "attack")
	if keep then
		s.vel.y = 0
		return
	end
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
end

-- T = sqrt(2h / G) (EXE; the same as Loco.apex_gfr, kept here so attack.lua does not need loco.lua)
local function apex(h)
	return h > 0 and sqrt(2 * h / P("gravity")) or 0
end
Attack.apex = apex

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

-- entry.leap (ptya flag bit 1): JumpMax grows by his jump height, jh (cm, nil = Params) (EXE). Ours: only at one of the four new bosses
-- (tgt.leap, sh_target.lua TargetAim); at everybody else JumpMax alone, as it always was here (D-BOSS-548)
function Attack.start_air(s, entry, tgt, jh)
	local h, v, dx, dz
	if not tgt then
		h, v = entry.jump, entry.smax
		dx, dz = sin(s.yaw), cos(s.yaw)
	else
		h = clamp(tgt.dy or 0, entry.jmin, entry.jmax + (entry.leap and tgt.leap and (jh or P("jumpHeight")) or 0))
		local d = tgt.dist or sqrt(tgt.dx * tgt.dx + tgt.dz * tgt.dz)
		local hn = sqrt(tgt.dx * tgt.dx + tgt.dz * tgt.dz)
		if hn > 0 then
			dx, dz = tgt.dx / hn, tgt.dz / hn
		else
			dx, dz = sin(s.yaw), cos(s.yaw)
		end
		local T = apex(h)
		v = T > 0 and (d - ((tgt.radius or 0) + P("soraPartR")) + entry.distadj) / T or entry.smax
		v = clamp(v, entry.smin, entry.smax)
	end
	begin(s, entry, "airattack")
	s.arc = { h = h, apex = apex(h), base = s.y }
	s.air = 0
	s.vel.x, s.vel.y, s.vel.z = dx * v, 0, dz * v
	return h, v
end

-- Ours (D-GC-11, D-GC-12): is he in a slash that goes to its target, and is it not over yet?
function Attack.carries(s)
	local stop = s.mode == "airattack" and (s.atk == "a321" and P("slashCarryEnd") or s.atk == "a342" and P("hslashEnd"))
	return stop and s.gfr < stop or false
end
-- Ours (the user's wish, D-GC-12: both hits of Horizontal Slash land): KH2's own way (nil) while the blade meets the target; when it would go over,
-- under or past it, he follows, only as far as is missing
function Attack.follow(aim, d, gap, step)
	local mid = (aim.dy or 0) + P("soraPartUp") -- the target's middle over his soles
	local up = mid < P("hslashLow") and mid - P("hslashLow") or mid > P("hslashHigh") and mid - P("hslashHigh") or 0
	gap = math.max(gap - P("hslashSlack"), 0)
	if gap == 0 and up == 0 or gap > P("hslashReach") or math.abs(up) > P("hslashReach") then return nil end
	local k, cap = P("slashEase") * step / 2, P("slashStep") * step / 2
	local go = math.min(gap * k, cap)
	if d < 1e-3 then return 0, clamp(up * k, -cap, cap), 0 end
	return aim.dx / d * go, clamp(up * k, -cap, cap), aim.dz / d * go
end

-- Ours (the user's wish, D-GC-11: every hit of Retaliating Slash lands): from a throw a321 carries him to his target while it is within reach, and
-- goes with it till the slam is over. aim = the target of now (Loco input.combo_ctx.aim); no memory: client and server do the same.
--   -> x, y, z KH cm for a step of `step` GFR | nil (another swing, no target, out of reach, the slam is over)
function Attack.carry(s, aim, step)
	if not aim or not Attack.carries(s) then return nil end
	local d = sqrt(aim.dx * aim.dx + aim.dz * aim.dz)
	local gap = d - ((aim.radius or 0) + P("slashGap"))
	if s.atk == "a342" then return Attack.follow(aim, d, gap, step) end
	local up = (aim.dy or 0) + P("soraPartUp") - (s.gfr < P("slashSlam") and P("slashSpinUp") or P("slashSlamUp"))
	if gap > P("slashReach") or math.abs(up) > P("slashReachUp") then return nil end
	local k, cap = P("slashEase") * step / 2, P("slashStep") * step / 2
	local go = gap > 0 and math.min(gap * k, cap) or 0
	local y = clamp(up * k, -cap, cap)
	if d < 1e-3 then return 0, y, 0 end
	return aim.dx / d * go, y, aim.dz / d * go
end

function Attack.snap(s, deg, tgt_yaw)
	if not deg or not tgt_yaw then
		return s.yaw
	end
	local rate = deg * PI / 180
	local d = wrap(tgt_yaw - s.yaw)
	if d > rate then d = rate elseif d < -rate then d = -rate end
	return wrap(s.yaw + d)
end

function Attack.turn(s, deg, tgt_yaw, tgt_dist)
	if not deg or not tgt_yaw or (tgt_dist or 0) <= P("turnNear") then
		return s.yaw, false
	end
	local rate = deg * P("turnStepMul") * PI / 180
	local d = wrap(tgt_yaw - s.yaw)
	if d > rate then d = rate elseif d < -rate then d = -rate end
	return wrap(s.yaw + d), true
end

local function at(t, g)
	if not t then return 0 end
	local last = #t -- [0] is not counted by #
	return t[math.min(g, last)] or 0
end

-- anti task 6: the rise of a root track from GFR a to b (no y row = 0)
function Attack.root_rise(root, a, b)
	return root and root.y and at(root.y, b) - at(root.y, a) or 0
end

function Attack.step_root(s, root, a, b)
	if not root then
		return 0, 0, 0, 0
	end
	a = a or s.gfr
	b = b or (s.gfr + P("physStep"))
	local dyaw = at(root.yaw, b) - at(root.yaw, a)
	-- the root yaw is in KH2's model frame (+ = toward model +x = Sora's left), Loco's yaw turns + clockwise (his
	-- right): subtracted (EXE body yaw + pi - root yaw). Adding it spun A303 / A304 the wrong way
	-- (landing-visual.md result 2: DATA -352 deg = a right turn on KH2's screen)
	if dyaw ~= 0 then
		s.yaw = wrap(s.yaw - dyaw)
		s.want_yaw = wrap(s.want_yaw - dyaw)
	end
	local mz, mx = at(root.z, b) - at(root.z, a), at(root.x, b) - at(root.x, a)
	local base = s.yaw + at(root.yaw, b) -- the facing before the motion's root yaw: the move stays along it
	local c, sn = cos(base), sin(base)
	-- model +z = the facing (sin, cos); model +x = Sora's LEFT = the yaw - pi/2 direction (-cos, sin) (review-spin M1:
	-- it was mapped onto (cos, -sin), his right; every x track is 0 in gen/rootmotion, so nothing moved by it)
	return mz * sn - mx * c, mz * c + mx * sn, dyaw, at(root.y, b) - at(root.y, a)
end

-- formroot: how far the motion's root yaw is at frame f past frame a (the body yaw is that much LOWER there: step_root subtracts)
function Attack.root_yaw(root, a, f)
	if not root then return 0 end
	return at(root.yaw, math.max(0, f)) - at(root.yaw, a)
end

-- (atan2 kept local for callers that build tgt_yaw the same way: atan2(dx, dz), Loco's yaw convention)
Attack.yaw_of = function(dx, dz) return atan2(dx, dz) end

return Attack
