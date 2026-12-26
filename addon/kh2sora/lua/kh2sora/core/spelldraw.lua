-- What a client draws and plays for one spell (magic task 9). Pure. Under GMod: local SpellDraw = include("kh2sora/core/spelldraw.lua").
-- From a ring slot (core/spells.lua unpack) and the spell's elements in gen/fxdrive.lua `magic[spell][tier]` (the packs of the .mag files).
--   SpellDraw.plan(kind, lv, air, row, idx, motion) -> list | nil     row = the magi record (Spells.Magic.row), idx = gen/fxdrive.lua,
--       motion = the cast motion seen ("m056") | nil = the ground one. nil = no elements for it. Each entry:
--       { elem, at, up = cm to raise it, t0 = its frame 0 in GFR from the shot, scale = its size follows SpellDraw.scale, fade = GFR its fade-out starts | nil, fade_len, follow }
--       at = "tip" (the Keyblade's tip, bone word 0x4003: EXE) | "feet" | "centre" (0x4009: 105 cm over his root) | "shot" (the flying shard) |
--       "point" (the spell's point); follow = it stays on him
--       up: a recording holds the element's own offset T; where the script then puts the element somewhere (trap_effect_set_pos, EXE
--       EXE) that replaces T: the place less T.
--   SpellDraw.flash(kind, lv, air, idx) ; SpellDraw.burst(kind, lv, tier, row, idx) -> one such entry | nil   Reflect's parts that come
--       with the ring string's count / burst: a blocked hit's flash (t0 nil: now; one at a time, Params.reflectFlash GFR), the burst
--   SpellDraw.event(kind, lv, air, tier | nil) -> its element's name (for the sound, with or without a build); tier nil = the flash
--   SpellDraw.scale(o, row, gfr) -> 0..1   the size of Magnet's sphere
--   SpellDraw.names(kind, lv, idx, motion) -> element names to decode (both air and ground ones)
--   SpellDraw.sounds(kind, lv, air) -> { { elem, point = at the spell's point, not on him } }   the elements of the shot, for their own
--       sounds (they play without the packs too)
--   SpellDraw.shot(o, row, gfr) -> pos | nil     the Blizzard shard at a (fractional) GFR; nil = over (its life or o.stop)
--   SpellDraw.life(kind, row) -> GFR the object lives ; SpellDraw.late(o, row, age) -> bool   too old to start drawing
--   SpellDraw.friend(lv) -> name    Cure's element 4: on everyone else it healed (DATA CURE_n.mag; bone word 0x4009 as 3)
--   SpellDraw.glow_sound(kind, lv) -> name | nil  the cast glow's element (its sound starts with the cast motion); Reflect has none
--   Drive Forms (formmagic): plan, sounds take `sim`, this client's own Spells.spawn object of a form's spell (its parts / points), last; names,
--       event, flash, burst, glow_sound the form. SpellDraw.Magic = the glue's core/magic.lua (with its data: the glow asks for the cast frame). nil = base Sora. More places: "tipl" (the left Keyblade's tip, bone word 0x4004); entry.part = the
--       shard it follows; entry.pos = the bolt's own point. Glow: the recorded tail nearest to the form's cast frame (ours)
--   Their elements (the same scripts): Fire 6 / 7 (ground / air: Wisdom's finisher, Master, Final's finisher), Final 10 and 8 + 9 (finisher 11 + 12)
--       at his two Keyblades, no glow in Wisdom and Final; Blizzard 7 = 1 at the left one; Reflect 12 / 13 on the ground in Wisdom and Final, bursts 14..16
-- Rules (DATA magic/<SPELL>_1.mag scripts, base Sora): the cast glow (element 0) runs from the motion's start and ends at the shot, where
--   element 1 starts on it. With the shot: Fire 2 (ground) / 5 (air) on him; Blizzard 2 = the shard, fading over its last 12 GFR; Thunder
--   2 (a floor under the point) / 3 (in the air) at the point; Cure 2 at his place, 3 on him. Fire 3, 4 and Blizzard 3..6, Thunder 4 =
--   hit effects (not drawn yet: our notes), the rest = the Drive Forms' (Fire 6, 7, Blizzard 7).
--   Magnet (magic 2; DATA MAGNET_n.mag): with the shot 1 at the Keyblade and 2 at the centre; 16 GFR later 3, the sphere, 1 cm over it,
--   growing and shrinking with SpellDraw.scale; 4 there when the pull ends. 5 / 6 are never started. Reflect (DATA REFLECT_n.mag), all on
--   Sora: the barrier 0 (2 when cast in the air), the flash 1 / 3 when the count rises and none is alive, 4 / 5 / 6 = burst tier 1 / 2 / 3.
local SpellDraw = {}

local sin, cos = math.sin, math.cos
local GROUND = { fire = "m056", blizzard = "m059", thunder = "m062", cure = "m065", magnet = "m068" } -- DATA 03system magc
local FADE = 12 -- GFR (DATA BLIZZARD_n.mag)
local LATE = 60 -- GFR after its end: nothing of it would be seen (ours)

local Params = include and include("kh2sora/core/params.lua") or require("kh2sora.core.params")
local LEAD, LIFE = Params.magnetLead.value, Params.reflectLife.value
local function pullEnd(row) return LEAD + row[17] + row[18] end

-- DATA the PAX elements' own offsets (cm up) in the recordings: CURE_1..3.mag element 2, THUNDER_n.mag element 2
local ring = Params.cureRingUp.value
local FX_UP = { Params.magnetFxUp.value, Params.magnetFxUp.value, Params.magnetFxUp.value }
local CURE_UP, FLOOR_UP = { ring - 78.48, ring - 78.97, ring }, { -8.93, -8.93, -8.93 }

-- the shot's elements of a spell: { id, at, follow, up = by level }
local PARTS = {
	fire = { { 1, "tip", true }, { 2, "feet", true, air = false }, { 5, "feet", true, air = true } },
	blizzard = { { 1, "tip", true }, { 2, "shot", false } },
	thunder = { { 1, "tip", true }, { 2, "point", false, air = false, up = FLOOR_UP }, { 3, "point", false, air = true } },
	cure = { { 1, "tip", true }, { 2, "feet", false, up = CURE_UP }, { 3, "centre", true } },
	magnet = { { 1, "tip", true }, { 2, "point", false }, { 3, "point", false, up = FX_UP, t0 = function() return LEAD end, scale = true },
		{ 4, "point", false, up = FX_UP, t0 = pullEnd } },
	reflect = { { 0, "feet", true, air = false }, { 2, "feet", true, air = true } },
}
local EVENTS = { reflect = { 1, 3, 4, 5, 6 } } -- the flash on the ground / in the air, the three bursts
local WISDOM, MASTER, FINAL = 2, 4, 5
local FORM_IDS = { fire = { 6, 7, 8, 9, 10, 11, 12 }, blizzard = { 7 }, reflect = { 12, 13, 14, 15, 16 } }
local function base(kind, air)
	local out = {}
	for _, p in ipairs(PARTS[kind] or {}) do
		if p.air == nil or p.air == (air and true or false) then out[#out + 1] = p end
	end
	return out
end
local FORM = {}
function FORM.fire(air, s)
	local out = base("fire", air)
	if s.fin or s.form == MASTER then out[#out + 1] = { air and 7 or 6, "feet", true } end
	if s.form == FINAL then
		out[#out + 1] = { 10, "feet", true }
		out[#out + 1] = { s.fin and 11 or 8, "tip", true }
		out[#out + 1] = { s.fin and 12 or 9, "tipl", true }
	end
	return out
end
function FORM.blizzard(_, s)
	local out, r, l = {}, false, false
	for i, p in ipairs(s.parts) do
		if p.left then l = true else r = true end
		out[#out + 1] = { 2, "shot", false, part = i }
	end
	if l then table.insert(out, 1, { 7, "tipl", true }) end
	if r then table.insert(out, 1, { 1, "tip", true }) end
	return out
end
function FORM.thunder(_, s)
	local out = { PARTS.thunder[1] }
	for _, b in ipairs(s.points or {}) do
		local d = b.delay
		out[#out + 1] = { b.air and 3 or 2, "point", false, up = not b.air and FLOOR_UP or nil, t0 = d > 0 and function() return d end or nil, pos = b.pos }
	end
	return out
end
function FORM.reflect(air, s)
	if air or s.form == MASTER then return base("reflect", air) end
	return { { 12, "feet", true } }
end
local function elements(kind, air, sim)
	if sim and FORM[kind] then return FORM[kind](air, sim) end
	return base(kind, air)
end
local function name(kind, lv, id) return kind .. "_" .. lv .. "." .. id end

local function set(idx, kind, lv)
	local m = idx and idx.magic and idx.magic[kind] and idx.magic[kind][lv]
	return m and m.elements and m or nil
end
local function glow(m, kind, motion)
	local id = tonumber(string.match(motion or GROUND[kind] or "", "^m(%d+)$") or "")
	return id and m.glow and m.glow[id] or nil
end
local function form_glow(m, kind, motion, form)
	if kind == "fire" and form ~= MASTER then return nil end
	local Magic = SpellDraw.Magic
	local want, best, off = Magic and Magic.cast_frame(motion or GROUND[kind], form), nil, nil
	for _, n in pairs(want and m.glow or {}) do
		local d = math.abs(tonumber(string.match(n, "~(%d+)$") or 0) - want)
		if not off or d < off or (d == off and n < best) then best, off = n, d end
	end
	return best
end

function SpellDraw.plan(kind, lv, air, row, idx, motion, sim)
	local m = set(idx, kind, lv)
	if not m or not row then return nil end
	local have, out = {}, {}
	for _, n in ipairs(m.elements) do have[n] = true end
	local g
	if not sim then g = glow(m, kind, motion) elseif sim.shot == 1 then g = form_glow(m, kind, motion, sim.form) end
	if g then out[1] = { elem = g, at = "tip", t0 = -tonumber(string.match(g, "~(%d+)$") or 0), follow = true } end
	for _, p in ipairs(elements(kind, air, sim)) do
		local n, fades = name(kind, lv, p[1]), p[2] == "shot"
		if have[n] then
			out[#out + 1] = { elem = n, at = p[2], up = p.up and p.up[lv] or 0, t0 = p.t0 and p.t0(row) or 0, follow = p[3], scale = p.scale, fade = fades and row[5] - FADE or nil, fade_len = fades and FADE or nil, part = p.part, pos = p.pos }
		end
	end
	return #out > 0 and out or nil
end

function SpellDraw.names(kind, lv, idx, motion, form)
	if form == 0 then form = nil end
	local m, out = set(idx, kind, lv), {}
	if not m then return out end
	if form then out[1] = form_glow(m, kind, motion, form) else out[1] = glow(m, kind, motion) end
	local ids = {}
	for _, p in ipairs(PARTS[kind]) do ids[#ids + 1] = p[1] end
	for _, i in ipairs(EVENTS[kind] or {}) do ids[#ids + 1] = i end
	for _, i in ipairs(form and FORM_IDS[kind] or {}) do ids[#ids + 1] = i end
	for _, i in ipairs(ids) do
		local n = name(kind, lv, i)
		for _, e in ipairs(m.elements) do
			if e == n then out[#out + 1] = n end
		end
	end
	return out
end

local function event_id(kind, i, form)
	local id = EVENTS[kind][i]
	if (form or 0) == 0 then return id end
	if i > 2 then return id + 10 end
	return i == 1 and form ~= MASTER and 13 or id
end
local function event(kind, lv, i, t0, idx, form)
	local m = set(idx, kind, lv)
	local n = name(kind, lv, event_id(kind, i, form))
	for _, e in ipairs(m and m.elements or {}) do
		if e == n then return { elem = n, at = "feet", up = 0, t0 = t0, follow = true } end
	end
	return nil
end
function SpellDraw.event(kind, lv, air, tier, form) return name(kind, lv, event_id(kind, tier and 2 + tier or air and 2 or 1, form)) end
function SpellDraw.flash(kind, lv, air, idx, form) return event(kind, lv, air and 2 or 1, nil, idx, form) end
function SpellDraw.burst(kind, lv, tier, _, idx, form) return event(kind, lv, 2 + tier, LIFE, idx, form) end

function SpellDraw.scale(o, row, gfr)
	local g, n = gfr - LEAD, pullEnd(row)
	if g < 0 then return 0 end
	local t = g < row[17] and g / row[17] or gfr < n and 1 or math.max(0, 1 - (gfr - n) / row[19])
	return (sin((t - 0.5) * math.pi) + 1) * 0.5 -- DATA MAGNET_n.mag script
end

function SpellDraw.sounds(kind, lv, air, sim)
	local out, shard = {}, false
	for _, p in ipairs(elements(kind, air, sim)) do
		if not (p[2] == "shot" and shard) then -- several shards at once: their sound once (ours)
			out[#out + 1] = { elem = name(kind, lv, p[1]), point = p[2] == "point", t0 = p.t0, pos = p.pos }
			shard = shard or p[2] == "shot"
		end
	end
	return out
end

function SpellDraw.life(kind, row)
	if kind == "fire" then local f = Params.fireTime.value return row[3] == f[1] and f[2] or row[3] end
	if kind == "blizzard" then return row[5] end
	if kind == "thunder" then return row[13] + row[14] end
	if kind == "magnet" then return pullEnd(row) + row[19] end
	if kind == "reflect" then return LIFE + row[22] + row[23] end
	return 0
end

function SpellDraw.shot(o, row, gfr)
	if gfr < 0 then gfr = 0 end
	if gfr >= row[5] or (o.stop and gfr >= o.stop) then return nil end
	local d = gfr * row[6]
	return { x = o.pos.x + sin(o.yaw) * d, y = o.pos.y, z = o.pos.z + cos(o.yaw) * d }
end

function SpellDraw.late(o, row, age)
	local last = o.points and o.points[#o.points].delay or 0
	return age > SpellDraw.life(o.kind, row) + last + LATE
end

function SpellDraw.glow_sound(kind, lv, form) return kind ~= "reflect" and not (kind == "fire" and (form == WISDOM or form == FINAL)) and kind .. "_" .. lv .. ".0" or nil end

function SpellDraw.friend(lv) return name("cure", lv, 4) end

return SpellDraw
