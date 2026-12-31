-- How a boss is drawn (plan 3 Task 3): the server sends a motion record only when the drawn motion changes; every client
-- turns it into the same pose from server time (core/actorclock.lua). Pure: no GMod globals (tests/test_bossdraw.lua).
-- Under GMod: include("kh2sora/core/bossdraw.lua"); LuaJIT: require("kh2sora.core.bossdraw").
--
-- def = a boss def / gen table (builder/gmod/bossdata.py): motions = {[slot] = {len, loop_top}}, motion_sets = {[set] =
--   {[slot] = {len, loop_top, same}}} (the hooked set is looked up first, EXE; `same` = the slot is set 1's
--   motion: drawn with set 1's sequence). Sequences (builder/gmod/actor.py seq_name): p<slot> (set 1), p<slot>_<set>.
--   BossDraw.entry(def, slot, hook) -> motion row, set drawn (1 or the hook) | nil (a slot in neither set)
--   BossDraw.seq(slot, set, blend) -> sequence name: p<slot>[_<set>] for a cut (blend <= 2, EXE), its
--     fade-in variant ..._b8 for a blend of 3..12 and ..._b16 above 12 (builder/gmod/qc.py BLENDS: fadein 8 / 16 GFR)
--   BossDraw.exact(blend) -> true when the variant's fade is the blend's own length (0, 8, 16); else the nearest is drawn
--   BossDraw.now(o) -> {slot, set, frame, speed, blend} | nil   the drawn motion of a core/bossobj.lua object. During a
--     blend (t runs from 2 to b, EXE) the new motion is held at its start frame (speed 0), as KH2's +0x128
--     (EXE); blend = the start's blend (m.blend0) for the motion's whole life, so the client draws the fade-in
--     variant and Source cross-fades from the old pose frozen at its last cycle (playback rate 0) = KH2's +0x120 snapshot,
--     EXE weight t / b (D-BOSS-17: Source's fade 0 -> 1 over 8 / 60 s, KH2's 2/8 -> 1 over 6 / 60 s). A slot in neither set (m.none,
--     core/bossobj.lua motion_start): the old motion held where it stopped (in a blend: its start frame). Frame 0 at
--     speed 1 is given as 1 (KH2's 0 -> 2 first step drawn continuously: one record per motion start, not two)
--   BossDraw.anchor(def, rec, st, t) -> new record | nil   rec = the last record sent {slot, set, start (server s), f0,
--     speed, blend, hide}; hide = 1 while his script hides parts of him (o.parts_hidden: obj_hide_part, EXE) or all of it (o.hidden: obj_hide), else 0; st = BossDraw.now at server time t. A new record when there was none, the slot / set / speed / blend changed, or
--     the clock's frame at t is more than TOL off the object's (a restart, a jump, KH2's 0 -> 2 first step).
--   BossDraw.frame(def, rec, t) -> frame, motion row | nil   the frame to draw at time t (the client's drawn time)
--   BossDraw.probe(side, ent, def, rec, t, x, y, z) -> "ACTOR ..." line | nil   the sync probe at mark t (Task 7)
--   BossDraw.parts(sp, slot, set, frame[, hide[, into]]) -> {[group id] = on}   scaleparts.events (a part KH2 scales to zero); hide = 1: all off
--     (D-BOSS-56. Roxas' script hides parts 1 and 2 together, his two Keyblades, and they are his only group: DATA)
--   BossDraw.switched(sp, hide) -> { { model, part, bodygroup, on } .. } | nil   the parts a script switches, where the build made each a bodygroup (scaleparts.parts[n], builder/gmod/actor.py):
--     hide is then 0, 1 = all of him, or a bit 2^(n + 1) for each part n that is off (n < 30), so what is off goes with the motion record and its time. bodygroup in it: its number; 0 of a bodygroup = shown, 1 = off
--   (into, keep: the asker's own table, filled anew and given back: many enemies ask in every picture. Nothing given: a new one)
--   BossDraw.soft(sp, slot, set, frame[, keep]) -> {[b<bone>] = {x, y, z}}   scaleparts.soft[slot][bone].f: per-frame
--     ManipulateBoneScale factors from GFR `from` (builder/gmod/actor.py; D-T7-1 as Sora's scalekeys.lua), lerped
--   Facing snaps (plan 4 Task 8, D-BOSS-25): KH2 sets the yaw at once on the frame of set_dir / xyzrot (EXE,
--   EXE) and turn_dir steps at most rate x 2 a frame (EXE: 0.069813 x 2 = 8 deg). A snap is marked on its frame
--   (sv_boss.lua sendPlace, core/bossclock.lua) and drawn at once:
--   BossDraw.yaw_delta(a, b) -> b - a in degrees, wrapped to [-180, 180)
--   BossDraw.yaw_snap(a, b) -> true when one KH2 frame turned more than YAW_SNAP (only set_dir / xyzrot can)
local Clock
if include then Clock = include("kh2sora/core/actorclock.lua") else Clock = require("kh2sora.core.actorclock") end

local BossDraw = {}

BossDraw.TOL = 0.5 -- GFR: a drawn frame this far from the object's is sent again (ours)

function BossDraw.entry(def, slot, hook)
	if type(def) ~= "table" or type(slot) ~= "number" or slot < 0 then return nil end
	local s = hook and def.motion_sets and def.motion_sets[hook]
	local m = s and s[slot]
	if m then return m, m.same and 1 or hook end
	m = def.motions and def.motions[slot]
	if m then return m, 1 end
	return nil
end

BossDraw.BLEND_MIN = 2.0 -- a blend at or below this is a cut (EXE = 2.0; core/bossobj.lua)
BossDraw.B8_MAX = 12 -- ours: a blend up to this draws _b8, above it _b16 (the nearer of the two baked fades)

function BossDraw.seq(slot, set, blend)
	local name
	if set == 1 or not set then name = ("p%03d"):format(slot) else name = ("p%03d_%d"):format(slot, set) end
	blend = blend or 0
	if blend <= BossDraw.BLEND_MIN then return name end
	return name .. (blend > BossDraw.B8_MAX and "_b16" or "_b8")
end

function BossDraw.exact(blend)
	blend = blend or 0
	return blend <= BossDraw.BLEND_MIN or blend == 8 or blend == 16
end

local function hidden(o)
	local off, sw = o.parts_hidden, o.def and o.def.parts
	if o.hidden then return 1 end
	if not sw then return next(off or {}) ~= nil and 1 or 0 end
	local h = 0
	for n in pairs(off or {}) do if sw[n] then h = h + 2 ^ (n + 1) end end
	return h
end
function BossDraw.switched(sp, hide)
	if type(sp) ~= "table" or not sp.parts then return nil end
	hide = hide or 0
	local out = {}
	for n, l in pairs(sp.parts) do
		local on = hide ~= 1 and math.floor(hide / 2 ^ (n + 1)) % 2 == 0
		for _, r in ipairs(l) do out[#out + 1] = { model = r.model, part = r.part, bodygroup = r.bodygroup, on = on } end
	end
	return out
end

function BossDraw.now(o)
	local m = o and o.motion
	if not m or m.slot < 0 then return nil end
	local _, set = BossDraw.entry(o.def, m.slot, m.hook)
	-- during a blend m.t is the blend counter: the motion's own frame is its start frame, held
	local frame, speed = m.t, m.speed
	if m.blend > 0 then frame, speed = m.t0_gfr, 0
	-- KH2's first step from 0 lands on 2 (EXE: t 0 + 1 = 1 -> 2): frame 0 at speed 1 is drawn as 1, so the
	-- clock (continuous 0 -> 2 over that frame, as core/clock.lua Clock.kh2) fits the next frames with ONE record
	elseif frame == 0 and speed == 1 then frame = 1 end
	if m.none then speed = 0 end -- stopped (no motion): held where it was
	return { slot = m.slot, set = set or 1, frame = frame, speed = speed, blend = m.blend0 or 0,
		hide = hidden(o) }
end

-- the row the drawn set uses (set 1's for a `same` slot: the same numbers)
local function row(def, slot, set)
	if set ~= 1 then
		local s = def.motion_sets and def.motion_sets[set]
		if s and s[slot] then return s[slot] end
	end
	return def.motions and def.motions[slot]
end

function BossDraw.anchor(def, rec, st, t)
	if not st then return nil end
	local fresh = { slot = st.slot, set = st.set, start = t, f0 = st.frame, speed = st.speed, blend = st.blend or 0, hide = st.hide or 0 }
	if not rec or rec.slot ~= st.slot or rec.set ~= st.set or rec.speed ~= st.speed
		or (rec.blend or 0) ~= (st.blend or 0) or (rec.hide or 0) ~= (st.hide or 0) then return fresh end
	local m = row(def, st.slot, st.set)
	if not m then return nil end -- not drawn from a row: nothing to correct
	local f = Clock.frame(t, rec.start, m.len, m.loop_top, rec.speed, rec.f0)
	local d = math.abs(f - st.frame)
	local span = m.len - (m.loop_top or 0)
	if span > 0 and f >= m.loop_top and st.frame >= m.loop_top then d = math.min(d, span - d) end -- across the seam
	if d > BossDraw.TOL then return fresh end
	return nil
end

function BossDraw.frame(def, rec, t)
	if not rec then return nil end
	local m = row(def, rec.slot, rec.set)
	if not m then return nil end
	return Clock.frame(t, rec.start, m.len, m.loop_top, rec.speed, rec.f0), m
end

local function setOf(sp, set)
	if set == 1 or not set then return sp.events, sp.soft end
	local s = sp.sets and sp.sets[set] or {}
	return s.events, s.soft
end

-- plan 3 Task 7: the sync probe (tools/actor_sync.py): one side's line at a mark t (server seconds), frame from the record
-- at t, span = the slot's loop span (len - loop_top; 0 = no loop), x y z = his place at t (GMod u)
function BossDraw.probe(side, ent, def, rec, t, x, y, z)
	local f, m = BossDraw.frame(def, rec, t)
	if not f then return nil end
	local span = (m.loop_top and m.loop_top < m.len) and (m.len - m.loop_top) or 0
	return ("ACTOR side=%s ent=%d owner=0 slot=%d frame=%.1f pos=%.1f,%.1f,%.1f t=%.2f span=%d"):format(side, ent, rec.slot,
		f, x, y, z, t, span)
end

local whens = setmetatable({}, { __mode = "k" }) -- a slot's events -> their frames in order
function BossDraw.parts(sp, slot, set, frame, hide, into)
	local on = into or {}
	for id in pairs(on) do on[id] = nil end
	if type(sp) ~= "table" then return on end
	for id in pairs(sp.groups or {}) do on[id] = hide ~= 1 end
	if hide == 1 then return on end
	local ev = setOf(sp, set)
	ev = ev and ev[slot]
	if not ev then return on end
	local g = math.floor(frame)
	local keys = whens[ev]
	if not keys then
		keys = {}
		for f in pairs(ev) do keys[#keys + 1] = f end
		table.sort(keys)
		whens[ev] = keys
	end
	for _, f in ipairs(keys) do
		if f > g then break end
		for _, e in ipairs(ev[f]) do on[e[1]] = e[2] and true or false end
	end
	return on
end

function BossDraw.soft(sp, slot, set, frame, keep)
	local out, rows
	if not keep then out = {} else
		out, rows = keep.out, keep.rows
		if not out then out, rows = {}, {}; keep.out, keep.rows = out, rows end
		for b in pairs(out) do out[b] = nil end
	end
	if type(sp) ~= "table" then return out end
	local _, soft = setOf(sp, set)
	soft = soft and soft[slot]
	if not soft then return out end
	for b, r in pairs(soft) do
		local a = r.f
		if a and #a >= 3 then
			local n = math.floor(#a / 3)
			local x = frame - (r.from or 0)
			local i = math.floor(x)
			if i >= 0 and i < n then
				local w = x - i
				local j = i + 1 < n and i + 1 or i
				local i0, i1 = 3 * i, 3 * j
				local v = rows and rows[b]
				if not v then
					v = { 0, 0, 0 }
					if rows then rows[b] = v end
				end
				local x0, y0, z0 = a[i0 + 1], a[i0 + 2], a[i0 + 3]
				v[1], v[2], v[3] = x0 + (a[i1 + 1] - x0) * w, y0 + (a[i1 + 2] - y0) * w, z0 + (a[i1 + 3] - z0) * w
				out[b] = v
			end
		end
	end
	return out
end

-- ------------------------------------------------------------------ facing snaps (plan 4 Task 8)
BossDraw.YAW_SNAP = 24 -- deg in one KH2 frame: ours, just over the fastest turn (EXE: his own rate 11.25 x 2 = 22.5)

function BossDraw.yaw_delta(a, b) return (b - a + 180) % 360 - 180 end

function BossDraw.yaw_snap(a, b) return math.abs(BossDraw.yaw_delta(a, b)) > BossDraw.YAW_SNAP end

-- His fade as the server tells it (NetworkVars FadeT = the server time it begins, Fade = GFR x 2, + 1 when he goes; 0 = he is there): the same way as
-- BossObj.fade, at any time -> 0 .. 1. BossDraw.fades(q, at, code, snap) keeps the ones seen, the newest last; BossDraw.alpha(q, t) asks the one that is on at t
function BossDraw.fade_code(to, frames) return math.max(1, math.floor(frames + 0.5)) * 2 + (to <= 0 and 1 or 0) end
function BossDraw.fades(q, at, code, snap)
	local l = q[#q]
	if l and l.at == at and l.code == code then return q end
	q[#q + 1] = { at = at, code = code, t = snap and snap(at) or at }
	if #q > 4 then table.remove(q, 1) end
	return q
end
local function gone(f) return f.code > 0 and f.code % 2 == 1 and 0 or 1 end -- how he is once it is over
function BossDraw.alpha(q, t)
	while q[2] and q[2].t <= t do q.was = gone(table.remove(q, 1)) end
	local f = q[1]
	if not f or f.code <= 0 then return 1 end
	local n = math.floor(f.code / 2)
	local g = (t - f.t) * 60
	-- one frame: his object has taken it before KH2 draws him again, so no picture shows a part of it: as he was, then as he is. A body whose first word it is (Larxene's others, made unseen) was never otherwise
	if n <= 1 then return g < 1 - 1e-3 and q.was or gone(f) end
	local k = math.max(0, math.min(1, g / n))
	return f.code % 2 == 1 and 1 - k or k
end

return BossDraw
