-- Glue rules of the Keyblade effects (FX plan task 5), pure: which spark a hit plays, where the Guard spark sits, the
-- trail's instance key and the ribbon's quads. No GMod globals. Under GMod: local FxPick = include("kh2sora/core/fxpick.lua").
--   FxPick.effect_element(eoh) -> "hit" | "hit_finish" | nil   atkp +0x0B EffectOnHit 1 -> W_EX010 element 1 "hit",
--       2 -> element 2 "hit_finish", 0 / 3 -> nothing (EXE + DATA W_EX010.a.us records; fx-research 1.2)
--   FxPick.hit_element(motion, frame, atkp) -> elem | nil, atkpId   motion = gen/blade.lua's entry of the attacker's
--       drawn motion ({ win = { {start, stop, atkp, group, power}, ... } }), frame = its drawn GFR, atkp = gen/combat.lua
--       atkp rows (row.effect = EoH). The window holding floor(frame); else the NEAREST window (a tie: the later one).
--       The caller passes the networked motion time (ModeGFR + ClockFrac) at the message, not the drawn one (live s7: the
--       drawn frame lags it by ~0.7 GFR: atkp 147's hit read at 38.7, drawn 38.0); a remote attacker can be further off.
--       GUESS: the client reads the swing from the attacker's motion, not from the server's hit (no new traffic).
--   FxPick.hit_motion(mode_name, atk_id, name_of) -> "a300".. | nil   the attacker's swing from its netvars (p1 hit hitch)
--   FxPick.hit_window(keys, body, frame, atkp, skip0, mine) -> atkp id, is_body, row | nil   the window a hit came from (notes at it)
--   FxPick.hit_owner(flags, is_body) -> "key" | "body"   whose hit it is: KH2 takes the spark from the attack owner's effect set
--       (EXE, fx research 1.2): the Keyblade's, or Sora's (his form's) for a body volume or atkp Flags value 2
--   FxPick.form_hit(idx, formKey, eoh) -> element | nil   a form's own spark (gen/fxdrive.lua forms[form].hit)
--   FxPick.hit_spark(idx, formKey, owner, eoh, missed) -> element | nil   "key" = the Keyblade's (effect_element); "body" = the
--       form's, or base Sora's idx.bodyhit; missed = a Limit shot on a wall or an invulnerable target (limit.25; Limit plan)
--   FxPick.trail_key(motion, mseq, swing) -> string   the ribbon's instance: a new motion, mode start (KS_mseq) or swing
--       (KS_swing) is a new trail (core/trail.lua empties on a new key)
--   FxPick.guard_spot(pos, dir, faceYaw) -> {x,y,z}, yaw   the Guard spark: pos = Sora's origin (GMod), dir = BlockDir
--       (the way the blocked attack pushes him, GMod, z 0), faceYaw = his facing (GMod degrees, used when dir is 0).
--       The spark sits GUARD_OUT KH cm towards the attacker (-dir) and GUARD_UP KH cm up, turned to face the attacker.
--       GUESS (position): KH2 places it "between the two attack shapes" (EXE); those shapes
--       are not known here.
--   FxPick.guard_step(prev, seq, dormant) -> fire, keep   the Guard spark trigger from the networked BlockSeq: fires
--       only when seq rises over the value already seen; a first sight (prev nil) or a dormant Sora (keep = nil, so the
--       next sight is a first sight again) never fires, so a Sora coming into view plays no old block
--   FxPick.wall_step(prev, mseq, in_wall, dormant) -> fire, keep   the wall spark trigger (fx plan task 6) from the networked
--       mode start counter KS_mseq: fires when Sora is in the wall rebound (mode wall / airwall) and the counter moved over the
--       value already seen (a new rebound, also one right after another); a first sight (prev nil) or a dormant Sora (keep =
--       nil) never fires
--   FxPick.revert_step(prev, form, dormant) -> fire, keep   the Drive revert trigger (drive task 9) from KS_form: fires
--       when a form seen last (prev ~= 0) becomes 0; first sight / dormant as wall_step (drive start uses wall_step on mode drive)
--   FxPick.wall_yaw(normal) -> yaw   the wall spark's turn (GMod degrees) from the surface normal (x, y): the effect faces out
--       of the wall. GUESS: KH2 rotates it from the BG polygon (EXE), not traced further.
--   FxPick.tip_gap(outer, tip, axis) -> d, along, off   the ribbon's newest outer point vs the drawn Keyblade tip (live
--       check, kh2sora_debug_fx 1): distance, its part along the blade axis (tip - outer, + = the tip beyond the ribbon
--       edge) and its part off the axis (how far the ribbon edge is from the blade line)
--   FxPick.trail_quads(strip, color[, into]) -> flat verts, stride 9 (x,y,z, u,v, r,g,b,a), 4 per quad   from Trail.strip:
--       quad i = inner_i, outer_i, outer_i+1, inner_i+1; u inset to KH2's 1/256 .. 255/256 (4.12 0x10 .. 0xFF0, EXE
--       EXE); v 255/256 at the grip's edge (point A), 1/256 at the tip (EXE: 0xFF0 at the first point); colour = element 10's
--       vertex colour (DATA kh2_fx.bin); alpha = strip alpha x color[4] (its program's strength, KH2's 128 = 255; nil = 255).
--       The colour does not change while the window is open (DATA, all 24); after it: gen kiseki.tail
--   FxPick.mat_name(tex, blend, over, way) -> "kh2sora_fx_<tex|white>_<blend>[_over][_way]"   one material per (texture, blend); no texture =
--       a plain white one.
local Units
if include then
	Units = include("kh2sora/core/units.lua")
else
	Units = require("kh2sora.core.units")
end

local min = math.min
local floor, atan2, deg, sqrt = math.floor, math.atan2, math.deg, math.sqrt

local FxPick = {}

-- Guard spark place, KH cm (GUESS, see the header): chest height of base Sora and a little in front of him
FxPick.GUARD_UP = 90
FxPick.WALL_REACH = 78 -- KH cm: the Keyblade's tip from its grip (kiseki trailOuter 78.1, DATA kh2_fx.bin): the wall spark's trace length (fx plan task 6)
FxPick.GUARD_OUT = 30

local U0, U1 = 16 / 4096, 4080 / 4096 -- KH2 u 0x10 .. 0xFF0 in 4.12 fixed (EXE)
local EPS = 1e-6

-- atkp Flags value 2 = the attack's owner is Sora's body, whatever window it is in (EXE: flags & 2; DATA: the Limit finishers
-- 1861, 1867, 1879, 1889, 1895). Until finalfx this read value 4, which no row has
local FLAG_BODY = 2
local ELEMENT = { [1] = "hit", [2] = "hit_finish" }

function FxPick.effect_element(eoh)
	return ELEMENT[eoh]
end

-- fx hookup task 3. keys = { win list per hand .. }, body = the body windows' list or nil; a window { start, stop, atkp, .. }, its
-- field r = a body window in a hand's list (gen/<form>_blade.lua). skip0 = leave out the windows whose row has Power 0 (with
-- kh2sora_feature_abilities_a the server gives them no hit). A live Keyblade window wins over a live body window (GUESS: the hit
-- message does not say which one hit), then the live body window, then the nearest (a tie: the later window, the Keyblade's first).
-- mine (review I1) = mine(row) -> bool: could the hit message's sound number be this row's? With two hands live at once (Master a330,
-- a332) only such windows count, so the left hand's hit gets the left hand's spark; none such: all count, as without it. In the base,
-- Valor and Master rows no swing has two windows with one sound and different sparks (measured 2026-12-15).
function FxPick.hit_window(keys, body, frame, atkp, skip0, mine)
	if mine then
		local id, is_body, row = FxPick.hit_window(keys, body, frame, atkp, function(r) return skip0 and type(r) == "table" and r.power == 0 or not mine(r) end)
		if id then return id, is_body, row end
	end
	local skip = type(skip0) == "function" and skip0 or nil
	if not frame or type(atkp) ~= "table" then return nil end
	local g = floor(frame + EPS) -- whole GFR, as the hit windows
	local kw, kd, bw, bd -- nearest Keyblade / body window, its distance (0 = live: the first one stays)
	local function look(list, is_body)
		for _, w in ipairs(list) do
			local row = atkp[w[3]]
			local out
			if skip then out = skip(row) else out = skip0 and type(row) == "table" and row.power == 0 end
			if not out then
				local d = g < w[1] and w[1] - g or g >= w[2] and g - w[2] + 1 or 0 -- the end is out, as core/blade.lua
				if is_body or w.r then
					if not bd or (bd > 0 and d <= bd) then bw, bd = w, d end
				elseif not kd or (kd > 0 and d <= kd) then
					kw, kd = w, d
				end
			end
		end
	end
	for _, list in ipairs(keys) do look(list, false) end
	if body then look(body, true) end
	local is_body = bw ~= nil and (not kw or bd < kd)
	local w = is_body and bw or kw
	if not w then return nil end
	local row = atkp[w[3]]
	return w[3], is_body, type(row) == "table" and row or nil
end

-- abilities_b: a swing's own Keyblade windows: win without those that stand in body too (same atkp and group). gen/blade.lua lists
-- Explosion's body windows (group 19) as well; core/blade.lua gives them no sphere, so no Keyblade hit can come from them.
function FxPick.key_windows(win, body)
	if not win or not body then return win end
	local out = {}
	for _, w in ipairs(win) do
		local own = true
		for _, b in ipairs(body) do
			if b[3] == w[3] and b[4] == w[4] then own = false break end
		end
		if own then out[#out + 1] = w end
	end
	return out
end

function FxPick.hit_element(motion, frame, atkp)
	if type(motion) ~= "table" or type(motion.win) ~= "table" then return nil end
	local id, _, row = FxPick.hit_window({ motion.win }, nil, frame, atkp)
	return row and FxPick.effect_element(row.effect) or nil, id
end

-- finalfx: Final's own spark, the hits of his finisher's burst (a303: atkp 1456, 1737 = windows of his body). DATA P_EX100_ULTF.a.us element 41:
-- key word 1, mask 1 = EffectOnHit 1, as the other forms' in gen/fxdrive.lua `hit` (builder FORM_HIT), which has no row for him
local OWN_HIT = { final = { [1] = "final.41" } }
function FxPick.form_hit(idx, formKey, eoh)
	local fd = idx and idx.forms and idx.forms[formKey]
	local e = fd and eoh and (fd.hit and fd.hit[eoh] or OWN_HIT[formKey] and OWN_HIT[formKey][eoh]) or nil
	if e and not (fd.hit and fd.hit[eoh]) then -- only one this build has
		for _, n in ipairs(fd.elements or {}) do if n == e then return e end end
		return nil
	end
	return e
end

function FxPick.hit_owner(flags, is_body)
	if is_body or floor((flags or 0) / FLAG_BODY) % 2 == 1 then return "body" end
	return "key"
end

local LIMIT_MISSED = "limit.25"
function FxPick.hit_spark(idx, formKey, owner, eoh, missed)
	if owner ~= "body" then return FxPick.effect_element(eoh) end
	if not formKey then return idx and idx.bodyhit and idx.bodyhit[eoh] or nil end
	if missed and formKey == "limit" then
		local fd = idx and idx.forms and idx.forms.limit
		for _, n in ipairs(fd and fd.elements or {}) do
			if n == LIMIT_MISSED then return n end
		end
		return nil
	end
	return FxPick.form_hit(idx, formKey, eoh)
end

-- p1 hit-frame hitch: the attacker's swing motion name from its networked mode name (AnimPick.mode_name) and KS_atk,
-- as sh_anim.lua derives it; nil when it is not in a swing. name_of = Attack.motion_name. No KH2Sora.Anim call.
function FxPick.hit_motion(mode_name, atk_id, name_of)
	if (mode_name ~= "attack" and mode_name ~= "airattack" and mode_name ~= "limit" and mode_name ~= "airlimit" and mode_name ~= "trinity") or not atk_id or atk_id <= 0 then return nil end
	return name_of(atk_id)
end

function FxPick.trail_key(motion, mseq, swing)
	return tostring(motion) .. "#" .. (mseq and tostring(mseq) or "-") .. "#" .. (swing and tostring(swing) or "-")
end

function FxPick.guard_spot(pos, dir, faceYaw)
	local dx, dy = 0 - (dir.x or 0), 0 - (dir.y or 0) -- 0 - x: never -0 (atan2(-0, -1) = -180)
	local len = sqrt(dx * dx + dy * dy)
	local yaw
	if len < EPS then
		local r = math.rad(faceYaw or 0)
		dx, dy, yaw = math.cos(r), math.sin(r), faceYaw or 0
	else
		dx, dy = dx / len, dy / len
		yaw = deg(atan2(dy, dx))
	end
	local out, up = Units.khcm_to_u(FxPick.GUARD_OUT), Units.khcm_to_u(FxPick.GUARD_UP)
	return { x = pos.x + dx * out, y = pos.y + dy * out, z = pos.z + up }, yaw
end

local function put(v, n, p, u, vv, c, a)
	v[n + 1], v[n + 2], v[n + 3] = p.x, p.y, p.z
	v[n + 4], v[n + 5] = u, vv
	v[n + 6], v[n + 7], v[n + 8], v[n + 9] = c[1], c[2], c[3], a
	return n + 9
end

function FxPick.trail_quads(strip, color, into)
	local v, n, k = into or {}, 0, color[4] or 255
	for i = 1, #strip - 1 do
		local p, q = strip[i], strip[i + 1]
		local up, uq = U0 + p.u * (U1 - U0), U0 + q.u * (U1 - U0)
		local ap, aq = min(255, floor(p.alpha * k + 0.5)), min(255, floor(q.alpha * k + 0.5))
		n = put(v, n, p.inner, up, U1, color, ap)
		n = put(v, n, p.outer, up, U0, color, ap)
		n = put(v, n, q.outer, uq, U0, color, aq)
		n = put(v, n, q.inner, uq, U1, color, aq)
	end
	for i = #v, n + 1, -1 do v[i] = nil end
	return v
end

function FxPick.mat_name(tex, blend, over, way)
	return "kh2sora_fx_" .. (tex or "white") .. "_" .. tostring(blend or 0) .. (over and "_over" or "") .. (way and "_" .. way or "")
end

function FxPick.tip_gap(outer, tip, axis)
	local dx, dy, dz = tip.x - outer.x, tip.y - outer.y, tip.z - outer.z
	local d2 = dx * dx + dy * dy + dz * dz
	local along = dx * axis.x + dy * axis.y + dz * axis.z
	return math.sqrt(d2), along, math.sqrt(math.max(0, d2 - along * along))
end

function FxPick.wall_step(prev, mseq, in_wall, dormant)
	if dormant then return false, nil end
	return prev ~= nil and in_wall and mseq ~= prev or false, mseq
end

-- drive task 9: KS_form went from a form to 0 (the revert effect / sound); prev = the form seen last (nil = not seen)
function FxPick.revert_step(prev, form, dormant)
	if dormant then return false, nil end
	return prev ~= nil and prev ~= 0 and form == 0 or false, form
end

-- a rebound with no wall in the blade's reach came from below (Twilight Town marks its ground and low things for attacks too): tr = the line from his chest to
-- BELOW u under his feet at the blade's end, mark = it met such a face -> "ground" | "front" (the stage's edge) | nil
FxPick.BELOW = 72 -- u (ours): the blade reaches 15 under his feet, but he has bounced up again when the spark is drawn (live: 24 was too little)
function FxPick.from_below(tr, mark)
	if not mark or not tr or not tr.Hit or tr.StartSolid then return nil end
	local z = tr.HitNormal.z
	return z > 0.7 and "ground" or z > -0.7 and "front" or nil
end
function FxPick.wall_yaw(n)
	local x, y = n and n.x or 0, n and n.y or 0
	if x * x + y * y < EPS * EPS then return 0 end
	return deg(atan2(y, x))
end

function FxPick.guard_step(prev, seq, dormant)
	if dormant then return false, nil end
	return prev ~= nil and seq > prev, seq
end

return FxPick
