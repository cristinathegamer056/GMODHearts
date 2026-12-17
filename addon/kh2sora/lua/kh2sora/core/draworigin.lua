-- The local Sora's drawn origin and facing from our own clock (combofix drawn-origin fix (b) / (c),
-- kh2sora_feature_draworigin). Pure: no GMod globals. Under GMod: local DO = include("kh2sora/core/draworigin.lua").
--
-- The engine draws the local player's origin by its own interpolation, and when a frame's render time falls after the
-- newest tick it extrapolates along the last tick's motion: up to 0.23 tick past every origin the server computed
-- (0.10-0.32 u at a302 -> A304's still frames, single player and predicted MP: landing-drawnorigin.md section 3), then
-- snaps back. The pose and the facing are already drawn on the drawn clock (core/drawsmooth.lua DS.draw: render time
-- r = c - 1 ticks, the newest value belonging to tick floor(c)). This module draws the origin on that same clock:
--   DO.push(st, tick, x, y, z, yaw[, corner]): the newest tick value (Sora's DrawPos = the mover's end-of-tick origin,
--     and his drawn facing), once per frame; the same tick again replaces its value. corner = { tick, x, y, z[, yaw] }:
--     where the mover's last physics step began (StepPrev, at tick - ClockFrac / tick GFR). Used only when ticks were
--     skipped (no frame saw them: every ~10th tick at 60 fps) and it lies between the last kept tick and this one: the
--     mover's drawn path is straight within a step, so the corner puts the skipped ticks back on it exactly.
--   DO.at(st, r): the value at render time r, linear between the two kept ticks around r; never past the newest tick
--     (held there: past = true), never before the oldest kept one.
--   DO.other(st, now, key, t, x, y, z, tick_s) -> x, y, z   ANOTHER player's Sora (decided s9: "a small delay when hitting the other
--     player", then his high jump): the engine draws his origin 0.1 s late and more (cl_interp) while his pose, the spark and the
--     sound are at once. Here: his own newest places (DrawPos), drawn about a tick and a half behind, linear between them, never past
--     the newest. key, t = his mode's start (KS_mseq) and its GFR (ModeGFR + ClockFrac): his own clock, which spaces the places as he moved them however
--     unevenly they arrive; on a bad line the delay grows to what the arrivals need (up to LATE_MAX).
-- The facing is blended with the same fraction as the origin (fix (c): the facing and the origin from one tick time).
local DO = {}

DO.HIST = 6      -- values kept (ticks and corners): r = c - 1 is always within the last two; the rest covers a late frame
DO.JUMP_U = 64   -- GUESS: u; a step between two ticks longer than this = a teleport / reset: not drawn through
DO.SNAP_DEG = 120 -- GUESS: = drawsmooth DS.SNAP_DEG: a facing jump larger than any per-tick turn is not turned through

local function wrap(d)
	d = d % 360
	if d > 180 then d = d - 360 end
	return d
end

DO.KEEP = 40       -- places kept of another Sora
DO.LATE_MAX = 0.1  -- s: never later than the engine's own (cl_interp 0.1)
DO.GAP = 0.25      -- s: no new place for this long = start again

function DO.other(st, now, key, t, x, y, z, tick_s)
	local h = st.o
	local last = h and h[#h]
	if not last or now - st.arr > DO.GAP or now < st.arr then
		st.o, st.arr, st.off, st.late, st.lag, st.key, st.t, st.now = { { u = 0, x = x, y = y, z = z } }, now, now, 0, tick_s, key, t, now
		return x, y, z
	end
	local dt = now - st.now
	st.now = now
	if key ~= st.key or t ~= st.t or x ~= last.x or y ~= last.y or z ~= last.z then
		local step = key == st.key and (t - st.t) / 60 or 0 -- 60 GFR a second
		-- a new mode: the whole ticks that fit his clock so far (never biased, or every later place would count as late)
		if step <= 0 or step > DO.GAP then step = tick_s * math.max(1, math.floor((now - st.off - last.u) / tick_s + 0.5)) end
		local dx, dy, dz = x - last.x, y - last.y, z - last.z
		if dx * dx + dy * dy + dz * dz > DO.JUMP_U * DO.JUMP_U then for i = #h, 1, -1 do h[i] = nil end end -- a teleport: not drawn through
		local u = last.u + step
		h[#h + 1] = { u = u, x = x, y = y, z = z }
		if #h > DO.KEEP then table.remove(h, 1) end
		st.key, st.t = key, t
		-- off = now minus his clock for the places that came soonest; late = how much later the others come
		local d = now - u
		if math.abs(d - st.off) > DO.GAP then st.off, st.late = d, 0 end
		st.off = math.min(d, st.off + (now - st.arr) * 0.02)
		st.off = math.max(st.off, d - DO.LATE_MAX + tick_s) -- a server slower than real time: follow it, no reset that throws him back
		st.late = math.max(d - st.off, st.late - (now - st.arr) * 0.03)
		st.arr = now
	end
	local want = math.min(tick_s + st.late, DO.LATE_MAX)
	local m = dt * 0.2 -- the delay itself changes slowly: he is drawn at most a fifth slower / faster for it
	st.lag = st.lag + math.max(-m, math.min(m, want - st.lag))
	local r = now - st.off - st.lag
	for i = #h, 1, -1 do
		local a, b = h[i], h[i + 1]
		if a.u <= r or i == 1 then
			if not b or r <= a.u then return a.x, a.y, a.z end
			local k = (r - a.u) / (b.u - a.u)
			return a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k, a.z + (b.z - a.z) * k
		end
	end
end

function DO.new()
	return { h = {} }
end

function DO.push(st, tick, x, y, z, yaw, corner)
	local h = st.h
	local last = h[#h]
	if last and tick == last.tick then
		last.x, last.y, last.z, last.yaw = x, y, z, yaw
		return
	end
	if last then
		local dx, dy, dz = x - last.x, y - last.y, z - last.z
		if tick < last.tick or dx * dx + dy * dy + dz * dz > DO.JUMP_U * DO.JUMP_U then
			for i = #h, 1, -1 do h[i] = nil end
			st.resets = (st.resets or 0) + 1
		end
	end
	last = h[#h]
	if corner and last and tick - last.tick > 1 and corner.tick > last.tick and corner.tick < tick then
		local cy = corner.yaw
		if cy == nil then -- the facing there: blended by time between the two ticks
			local d = (yaw - last.yaw) % 360
			if d > 180 then d = d - 360 end
			cy = math.abs(d) > DO.SNAP_DEG and yaw or last.yaw + d * (corner.tick - last.tick) / (tick - last.tick)
		end
		h[#h + 1] = { tick = corner.tick, x = corner.x, y = corner.y, z = corner.z, yaw = cy }
	end
	h[#h + 1] = { tick = tick, x = x, y = y, z = z, yaw = yaw }
	while #h > DO.HIST do table.remove(h, 1) end
end

local function blend(a, b, f)
	local dy = wrap(b.yaw - a.yaw)
	local yaw = math.abs(dy) > DO.SNAP_DEG and b.yaw or a.yaw + dy * f
	return a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f, a.z + (b.z - a.z) * f, yaw
end

function DO.at(st, r)
	local h = st.h
	local n = #h
	if n == 0 then return nil end
	local b = h[n]
	if r >= b.tick then return b.x, b.y, b.z, b.yaw, r > b.tick end
	if r <= h[1].tick then
		local a = h[1]
		return a.x, a.y, a.z, a.yaw, false
	end
	for i = n - 1, 1, -1 do
		local a = h[i]
		if r >= a.tick then
			local nb = h[i + 1]
			local x, y, z, yaw = blend(a, nb, (r - a.tick) / (nb.tick - a.tick))
			return x, y, z, yaw, false
		end
	end
end

return DO
