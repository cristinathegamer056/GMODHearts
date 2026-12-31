-- KH2's Trinity Limit for Sora alone (cmd 620, "Trinity") as pure logic. No GMod globals. The glue: core/trinmove.lua, sh_trinity.lua, sv_trinity.lua ; the screen: cl_trinity.lua.
-- Under GMod: local Trinity = include("kh2sora/core/trinity.lua"). Plan our notes. "zz" = KH2's limit/fm/trinity_zz.bar.
-- Lengths KH cm, times GFR, y up, yaw = atan2(x, z), as core/target.lua; its candidate rows are the targets here.
--
-- One motion (222 GFR) again and again: warp to the target, ten hits; from GFR 215 on Triangle is "Break": the motion once more, with a fresh look for a
-- target. The Limit row is "Stop" meanwhile. The clock (180) stands still in GFR 0..120 of each pass: one Break; Combination Boost slows it (x 0.8): two.
-- A pass that is over with time left does not end the Limit: Break is there until the clock is at 0 (st.gap). He cannot be hurt while st.live
-- (the Limit object's own flag: EXE), the gaps too.
--
--   Trinity.can(s) -> true | nil, why      s = { on = the switch, ability = item 198 is on, data = this build has the motion, queued, running = a Limit runs,
--     over = the fight is decided, duel, form = his Drive Form (0, false, nil = none), battle = in battle, charging = MP Charge, free = he is free or in a
--     swing's combo window (EXE) }. why, in this order: queue, off, ability, nodata, limit, over, duel, form, battle, charge, busy (core/limit.lua's words).
--     In the air too (DATA cmd 620: no "not in the air" bit), without a target too, at 0 MP too (EXE)
--   Trinity.warp(aim, from, clear) -> place    aim = { target = his row (lock-on, else the automatic one) | nil, list = rows, yaw = his }, from = his feet:
--     the target, else the nearest within 1000 cm, else on the spot. clear(from, to) -> x, y, z    how far he comes: walls and the ring's edge (the glue's)
--     place = { id | nil, at = the row, x, y, z = his feet, yaw, stopped = something was in the way }
--   Trinity.start(place | nil, boost) -> st     boost = Combination Boost is on. st = { live, gfr, pass, time, rate, id = his target | nil, gap, stopped, ev }
--   Trinity.tick(st, input, dt) -> live         input = { brk = Break pressed, stop = Stop chosen, cut = why it ends now (dead ..), place = fn() -> place,
--     asked at a Break }. st.ev, of this step only: ran = { from, to } GFR for Trinity.hits (before a Break's new start), brk, warp = the Break's place, stop,
--     gap = the motion is over and the time is not, lost = a press with nothing to press, ended = "done" | "stop" | cut
--   Trinity.offer(st) -> bool                   Break would do something now
--   Trinity.left(st) -> 0..1                    the time gauge (full = 180: DATA zz "gage")
--   Trinity.home(st, me, c, dt) -> move, yaw | nil     before each tick: me = his feet, c = the target's row now | nil. move = { x, y, z } for this step beside the
--     motion's own way, yaw = where to turn. A target that is gone is forgotten until the next Break; he goes on to where it was last
--   Trinity.set_data(wins | nil)                the ten hit windows of the player's own build (T3): { start, stop, atkp, group, power, n } or by those names,
--     stop -1 = to the end
--   Trinity.hits(gfr_from, gfr_to) -> { { n = 1.., start, stop, atkp, group } .. }     the windows on in from <= gfr < to (a <= gfr < b: EXE)
local Target, Params
if include then
	Target, Params = include("kh2sora/core/target.lua"), include("kh2sora/core/params.lua")
	assert(Target and Params, "kh2sora: trinity.lua: a core file did not load")
else
	Target, Params = require("kh2sora.core.target"), require("kh2sora.core.params")
end

local Trinity = {}

Trinity.CMD, Trinity.BREAK, Trinity.STOP = 620, 621, 628 -- DATA 03system cmd
Trinity.COST = 255 -- DATA 03system cmd 620 Cost = MP.ALL
Trinity.TIME = 180 -- DATA 03system cmd 620 Time (EXE)
Trinity.BOOST = 0.8 -- Combination Boost: EXE case 400
Trinity.FRAMES = 222 -- DATA zz A870 length
Trinity.STILL = 120 -- DATA zz A870 range 45 from 0 (EXE)
Trinity.FROM = 215 -- DATA zz A870 range 2 to the end
local HOME_END = 134 -- DATA zz A870 range 16 from 0
local LUNGE_A, LUNGE_B = 160, 198 -- DATA zz A870 range 17
local SEARCH = 1000 -- DATA zz script
local BEFORE = 120 -- DATA zz script
local FAR, FAR_SPEED, NEAR_SPEED = 150, 30, 20 -- cm, cm / GFR, cm / GFR: DATA zz script
Trinity.FAR = FAR
local BODY_UP = Params.cureRingUp.value -- the script measures from his bone 0x4001: 85 above his root

function Trinity.can(s)
	s = s or {}
	if s.queued then return nil, "queue" end
	if not s.on then return nil, "off" end
	if not s.ability then return nil, "ability" end -- DATA 00battle limt 19
	if not s.data then return nil, "nodata" end
	if s.running then return nil, "limit" end
	if s.over then return nil, "over" end
	if s.duel then return nil, "duel" end -- ours: the user, 2026-12-29
	if s.form and s.form ~= 0 then return nil, "form" end -- DATA 03system cmd 81 DisableForm
	if not s.battle then return nil, "battle" end -- EXE
	if s.charging then return nil, "charge" end -- EXE
	if not s.free then return nil, "busy" end
	return true
end

-- ---------------------------------------------------------------- where to
-- from a point to a body's surface (EXE, kind 0: r sideways, h up and down)
local function surface(c, x, y, z)
	local dx, dy, dz = c.x - x, c.y - y, c.z - z
	local r, h = c.r or Params.tgtR.value, c.h or Params.tgtUp.value
	if r > 0 and h > 0 then
		local sy = dy * r / h
		local l = math.sqrt(dx * dx + sy * sy + dz * dz)
		local k = l > 0 and (l - r) / l or 0
		dx, dy, dz = dx * k, dy * k, dz * k
	end
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- the script's searcher: the nearest, heights left out (EXE). As far: the lower id, so both realms take the same (ours)
local function nearest(list, from)
	local best, bd
	for _, c in ipairs(list or {}) do
		if Target.usable(c) and not c.noauto then
			local d = math.sqrt((c.x - from.x) ^ 2 + (c.z - from.z) ^ 2)
			if d <= SEARCH and (not best or d < bd or d == bd and c.id < best.id) then best, bd = c, d end
		end
	end
	return best
end

function Trinity.warp(aim, from, clear)
	local c = Target.usable(aim.target) and aim.target or nearest(aim.list, from)
	local p = { x = from.x, y = from.y, z = from.z, yaw = aim.yaw, stopped = false }
	if not c then
		p.at = { x = from.x, y = from.y, z = from.z, spot = true }
		return p
	end
	p.id, p.at = c.id, c
	-- from his place toward its place (the object's own: trap_obj_pos), as far as its body is away less 120: nearer than that = backwards
	local dx, dy, dz = c.x - from.x, c.y - (c.up or c.h or Params.tgtUp.value) - from.y, c.z - from.z
	local l = math.sqrt(dx * dx + dy * dy + dz * dz)
	if l < 1e-6 then return p end
	if dx * dx + dz * dz > 1e-12 then p.yaw = math.atan2(dx, dz) end
	local k = (surface(c, from.x, from.y, from.z) - BEFORE) / l
	local to = { x = from.x + dx * k, y = from.y + dy * k, z = from.z + dz * k }
	local x, y, z = clear(from, to)
	if x then p.x, p.y, p.z = x, y, z end
	p.stopped = not x or (x - to.x) ^ 2 + (y - to.y) ^ 2 + (z - to.z) ^ 2 > 1e-4
	return p
end

-- ---------------------------------------------------------------- the course
local function pass(st, place)
	st.gfr, st.gap = 0, nil
	st.id, st.at = place and place.id, place and place.at
end

function Trinity.start(place, boost)
	local st = { live = true, pass = 1, time = Trinity.TIME, rate = boost and Trinity.BOOST or 1, ev = {} }
	pass(st, place)
	return st
end

-- (the script's own limit, five Breaks, is never reached)
function Trinity.offer(st)
	return st.live and not st.stopped and st.time > 0 and (st.gap or st.gfr >= Trinity.FROM) or false
end

function Trinity.left(st) return st.live and st.time / Trinity.TIME or 0 end

local function over(st, why)
	st.live, st.id, st.at, st.gap = false, nil, nil, nil
	st.ev.ended = why
	return false
end

function Trinity.tick(st, input, dt)
	local ev = {}
	st.ev = ev
	if not st.live then return false end
	if input.cut then return over(st, input.cut) end
	local counts = dt
	if not st.gap then
		local g = st.gfr
		st.gfr = math.min(Trinity.FRAMES, g + dt)
		ev.ran = { g, st.gfr }
		counts = dt - math.max(0, math.min(st.gfr, Trinity.STILL) - g)
		if st.gfr >= Trinity.FRAMES then st.gap, ev.gap = true, true end
	end
	st.time = math.max(0, st.time - counts * st.rate)
	if input.stop and not st.stopped then st.stopped, ev.stop = true, true end
	if input.brk then
		if Trinity.offer(st) then
			local place = input.place and input.place() or nil
			pass(st, place)
			st.pass = st.pass + 1
			ev.brk, ev.warp, ev.gap = true, place, nil
			return true
		end
		ev.lost = true
	end
	if st.gap and (st.stopped or st.time <= 0) then
		ev.gap = nil
		return over(st, st.stopped and "stop" or "done")
	end
	return true
end

-- ---------------------------------------------------------------- towards it
function Trinity.home(st, me, c, dt)
	local move, g = { x = 0, y = 0, z = 0 }, st.gfr
	if st.id then
		if Target.usable(c) and c.id == st.id then st.at = c else st.id = nil end
	end
	local first, lunge = g > 0 and g < HOME_END, g >= LUNGE_A and g < LUNGE_B
	local at = st.at
	if not st.live or st.gap or not at or not (first or lunge) then return move, nil end
	local x, y, z = at.x - me.x, at.y - (me.y + BODY_UP), at.z - me.z
	local flat = math.sqrt(x * x + z * z)
	local yaw = flat > 1e-6 and math.atan2(x, z) or nil
	-- (KH2 keeps the last distance to a target that is gone; here it is the one to its last place, so he does not run past it)
	local d = first and not at.spot and surface(at, me.x, me.y + BODY_UP, me.z) or 0
	if d > FAR then
		local k = math.min(d, FAR_SPEED * dt) / math.sqrt(x * x + y * y + z * z)
		move.x, move.y, move.z = x * k, y * k, z * k
		return move, yaw
	end
	if flat > 0 then
		local k = math.min(flat, NEAR_SPEED * dt) / flat
		move.x, move.z = x * k, z * k
	end
	return move, st.id and yaw or nil
end

-- ---------------------------------------------------------------- the hits
local WINS = {}
function Trinity.set_data(wins)
	WINS = {}
	for i, w in ipairs(wins or {}) do
		local stop = w.stop or w[2]
		WINS[i] = { start = w.start or w[1], stop = stop < 0 and Trinity.FRAMES or stop, atkp = w.atkp or w[3], group = w.group or w[4] }
	end
	table.sort(WINS, function(a, b) return a.start < b.start end)
	for i, w in ipairs(WINS) do w.n = i end
end

function Trinity.hits(from, to)
	local out = {}
	if to <= from then return out end
	for _, w in ipairs(WINS) do
		if w.start < to and w.stop > from then out[#out + 1] = w end
	end
	return out
end

return Trinity
