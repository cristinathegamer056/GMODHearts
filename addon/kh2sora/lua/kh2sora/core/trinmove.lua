-- Trinity Limit in the move state (mode "trinity"), round Loco's whole step: the rules and the way are core/trinity.lua's, here they meet the feet, the clock and the networked state. Pure,
-- no GMod globals. Under GMod: include("kh2sora/core/trinmove.lua") ; made whole by core/loco.lua (TrinMove.L = its own helpers). Plan our notes T4.
--   TrinMove.step(step0, s, input, world) -> req       only while he is in it or input.trinity asks. input.trinity (sh_trinity.lua) =
--     { ask = the Limit row was chosen (he is in it: "Stop") | nil, brk = Triangle was pressed, why = a word of Trinity.can without "busy": not now | nil,
--       cut = why it ends at once ("off" | "weapon" | "duel" | "form") | nil, boost = Combination Boost, me = his feet before the step { x, y, z } KH cm,
--       row = fn(id) -> the target's row now | nil, place = fn() -> Trinity.warp's place, with what the mover needs of its own in it }
--   req.warp = that place: the mover puts him there at once and draws no way ; req.move, req.air as every step's
--   s.trin = Trinity's st while he is in it, else nil ; s.atk = "a870" while the motion plays, nil in a gap (it is over, Break is still there)
--   s.ev: trin_start, trin_brk, trin_stop, trin_gap, trin_end = "done" | "stop" | the cut's word, trin_refused = why
--   Every pass, a Break's too, is a swing of its own (s.swing, s.mseq): sv_combat.lua takes a target once per window and swing (core/rehit.lua)
--   TrinMove.pack(s, o), TrinMove.unpack(f, s)   core/loco_pack.lua: st as numbers in fields nothing else needs meanwhile (no Lua table, no fraction lost but to 32 bits)
--   TrinMove.lose(KS_d75) -> KS_d75              no target and no place of one any more: he stays where he is until a Break
--   TrinMove.brk(f) -> bool                      "Break" is on the screen: from GFR 215 of the first pass to the end of the last motion (FOOTAGE: it stays through the next pass)
--   TrinMove.left(f) -> 0..1, TrinMove.stops(f) -> bool     the gauge ; the row is "Stop" (else a dark "Limit"). f = { mode = its name, gfr, atk, d74, d75, bmin }, the networked ones
local Trinity
if include then
	Trinity = include("kh2sora/core/trinity.lua")
	assert(Trinity, "kh2sora: trinity.lua failed to load")
else
	Trinity = require("kh2sora.core.trinity")
end

local TrinMove = { MODE = "trinity", MOTION = "a870", L = nil, Trinity = Trinity }
local MODE, MOTION, FROM = TrinMove.MODE, TrinMove.MOTION, Trinity.FROM
local STEP = 2 -- GFR of one step: as Params physStep (tests/test_trinity_move.lua holds them together)
local GAP, STOPPED, BOOST, SPOT, AT, ID = 1, 2, 4, 8, 16, 32 -- bits of KS_d75 meanwhile

-- ---------------------------------------------------------------- the state as numbers
function TrinMove.pack(s, o)
	local st, at = s.trin, s.trin.at
	o.d74 = st.pass
	o.d75 = (st.gap and GAP or 0) + (st.stopped and STOPPED or 0) + (st.rate ~= 1 and BOOST or 0) + (at and at.spot and SPOT or 0) + (at and AT or 0) + (st.id and ID or 0)
	o.cmd_lock = st.id or 0
	o.bmin = st.time
	o.bdx, o.bvy, o.bdz = at and at.x or 0, at and at.y or 0, at and at.z or 0
	o.bvxz, o.push_v = at and at.r or 0, at and at.h or 0
end
function TrinMove.unpack(f, s)
	local b = f.d75 or 0
	local function has(k) return math.floor(b / k) % 2 == 1 end
	local st = { live = true, pass = f.d74 or 1, time = f.bmin or 0, rate = has(BOOST) and Trinity.BOOST or 1, ev = {}, stopped = has(STOPPED) or nil, gap = has(GAP) or nil }
	st.gfr = st.gap and Trinity.FRAMES or f.gfr or 0
	if has(ID) then st.id = f.cmd_lock end
	if has(AT) then st.at = { id = st.id, x = f.bdx, y = f.bvy, z = f.bdz, spot = has(SPOT) or nil, r = not has(SPOT) and f.bvxz or nil, h = not has(SPOT) and f.push_v or nil } end
	s.trin = st
	s.d74, s.d75, s.cmd_lock, s.push.v = 0, 0, 0, 0
	s.blow.vxz, s.blow.vy, s.blow.minxz, s.bdir.x, s.bdir.z = 0, 0, 0, 0, 0
end
function TrinMove.lose(b) return b % AT end -- KS_d75 without a target and its last place
function TrinMove.brk(f)
	if f.mode ~= MODE or f.d75 % (2 * STOPPED) >= STOPPED or f.d75 % 2 == GAP and f.bmin <= 0 then return false end
	return f.d74 > 1 or f.d75 % 2 == GAP or f.gfr >= FROM and f.bmin > 0
end
function TrinMove.left(f) return f.mode == MODE and math.max(0, math.min(1, f.bmin / Trinity.TIME)) or 0 end
function TrinMove.stops(f) return f.mode == MODE and f.bmin > 0 and f.d75 % (2 * STOPPED) < STOPPED end

-- ---------------------------------------------------------------- the step
local function pass(s, place) -- the motion from its first frame, at `place`
	local L = TrinMove.L
	s.atk, s.gfr, s.anim = MOTION, 0, nil
	s.swing = (s.swing or 0) + 1
	s.mseq = L.next_seq(s)
	s.connected = false
	s.ev.swing_start = true
	if place and place.yaw then s.yaw = place.yaw end
	s.released = false -- (meanwhile: he falls, from s.arc)
end
local function request(s, x, y, z, air, place)
	s.want_yaw, s.gun_face = s.yaw, s.yaw
	s.vel.x, s.vel.y, s.vel.z = x / STEP, y / STEP, z / STEP
	return { move = { x = x, y = y, z = z }, anim = s.atk or MODE, air = air, warp = place }
end
local function start(s, t)
	local L = TrinMove.L
	local place = t.place()
	L.set_mode(s, MODE) -- (a swing it cuts ends as any)
	s.trin = Trinity.start(place, t.boost)
	s.gest, s.gest_out = nil, nil
	s.held, s.released, s.no_steer, s.land_age, s.ceiling_hit, s.last_drop, s.takeoff = false, false, 0, -1, false, 0, 0
	s.roll_air, s.blow_air, s.hjump, s.jump_seq, s.bank, s.spin_yaw, s.hang_off = false, false, false, "jump", nil, 0, false
	s.d74, s.d75, s.cmd_lock, s.push.v, s.adodge_ok = 0, 0, 0, 0, false
	s.iframes = 2 * STEP
	pass(s, place)
	s.ev.trin_start = place
	return request(s, 0, 0, 0, true, place)
end
local function finish(s, why, floor, y) -- y = his height now: the fall goes on, or begins there
	local L = TrinMove.L
	if not floor and not s.released then L.arc_start(s, 0, y) end
	s.released = false
	L.set_mode(s, floor and "idle" or "fall")
	s.trin, s.atk, s.iframes = nil, nil, 0
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	s.ev.trin_end = why
end

-- presses, hits and the server's requests that come while he is in it: none of them does anything, none waits for its end
local function swallow(s, input)
	local q, b = input.drive, input.block
	if input.hit then s.hit_result = false end
	if b and b.seq ~= nil then s.block_done = b.seq end
	if q and q.seq ~= nil and q.seq ~= (s.drive_done or 0) then
		s.drive_done = q.seq
		s.ev[(q.form or 0) >= TrinMove.L.LIMIT_REQ and "limit_refused" or "drive_refused"] = "busy"
	end
end

function TrinMove.step(step0, s, input, world)
	local L, t = TrinMove.L, input and input.trinity
	input = input or {}
	local st = s.trin
	if not st then
		local b, q = input.block, input.drive
		local why = t.why or (input.hit or b and b.seq ~= nil and b.seq ~= (s.block_done or 0) or q and q.seq ~= nil and q.seq ~= (s.drive_done or 0) or not L.free(s)) and "busy"
		if why then
			local req = step0(s, input, world)
			s.ev.trin_refused = why
			return req
		end
		s.ev, s.hit_result, s.block_result = {}, nil, nil
		s.y = s.y + (world and world.got_dz or 0)
		return start(s, t)
	end
	local cut = not t and "off" or t.cut
	local w = world or L.GROUND
	if cut then -- the rest of this step is that of who falls or stands there
		s.ev = {}
		finish(s, cut, w.on_ground, s.y + (w.got_dz or 0))
		local req = step0(s, input, world)
		s.ev.trin_end = cut
		return req
	end
	s.ev, s.hit_result, s.block_result = {}, nil, nil
	s.y = s.y + (w.got_dz or 0)
	s.guard_inv = math.max(0, (s.guard_inv or 0) - STEP)
	swallow(s, input)
	local dt = STEP + (not st.gap and input.kh2clock and s.gfr == 0 and L.P("firstFrameSkip") or 0)
	local me = t.me
	local home, yaw = Trinity.home(st, me, st.id and t.row(st.id) or nil, dt)
	if yaw then s.yaw = yaw end
	local g0, wasGap, x, y, z = st.gfr, st.gap, home.x, home.y, home.z
	local live = Trinity.tick(st, { brk = t.brk, stop = t.ask, place = t.place }, dt)
	local ev = st.ev
	if ev.stop then s.ev.trin_stop = true end
	if ev.brk then
		s.iframes = 2 * STEP
		pass(s, ev.warp)
		s.ev.trin_brk = ev.warp
		return request(s, 0, 0, 0, true, ev.warp)
	end
	local floor = w.on_ground
	if not wasGap then
		s.gfr = st.gfr
		local rx, rz = L.step_root(s, L.root(MOTION), g0, st.gfr)
		x, y, z = x + rx, y + L.root_rise(L.root(MOTION), g0, st.gfr), z + rz
	else s.gfr = math.min(s.gfr + STEP, 60000) end
	local falls = g0 >= FROM or wasGap -- DATA zz A870 range 3 (no gravity) 0 .. 215 ; its script's gravity 0.7 of GFR 160 .. 198 lies inside that: nothing to see of it (GUESS)
	if falls and not floor then
		if not s.released then L.arc_start(s, 0, s.y) s.released = true end
		s.air = s.air + dt
		y = L.arc_at(s.arc, s.air) - s.y
	elseif falls then s.released, y = false, 0 end
	if not live then
		finish(s, ev.ended, floor, s.y)
		s.vel.y = y / STEP
		return { move = { x = x, y = y, z = z }, anim = s.mode, air = not floor }
	end
	if ev.gap then -- the motion is over, KH2 lets him fall or stand
		s.atk, s.gfr = nil, 0
		s.mseq = L.next_seq(s)
		s.ev.trin_gap, s.ev.swing_end = true, true
	end
	s.iframes = 2 * STEP
	return request(s, x, y, z, not (falls and floor))
end

return TrinMove
