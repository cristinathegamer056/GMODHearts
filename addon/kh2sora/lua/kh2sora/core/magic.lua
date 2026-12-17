-- KH2's Magic command (magic task 5): a spell's camp state, the shortcut list, the command gate, the cast motion pick. Pure: no
-- entities, no time. Under GMod: local Magic = include("kh2sora/core/magic.lua"). Data: gen/magic.lua (magic task 4).
--   Magic.set_data(gen | nil) ; Magic.has_data() -> bool     nil / another version = no data (no spell can be cast)
--   Magic.set_combo(Combo)              the core/combo.lua instance with the data (under GMod each include() returns a new table, so this
--       file's own include has none: every press was refused as 'gate'; found by tests/test_sh_move_cast.lua). core/loco.lua calls it
--   Magic.SPELLS                        stage 1: fire, blizzard, thunder, cure ; Magic.ALL = those + magnet, reflect (magic 2)
--   Magic.spells(two) -> the list       two = kh2sora_feature_magic2: every function below with a `two` knows Magnet and Reflect only
--       with it (nil / false = exactly stage 1: an unknown name, no press id)
--   Magic.cost(spell) -> n | nil        DATA 03system cmd Cost; MP.ALL (255) = all the MP
--   Magic.entry_state(mp, charging, spell) -> 0 | 2 | 5   the menu entry: 5 = greyed, MP Charge runs; 2 = the MP is below the
--       cost (still castable: KH2's per-spell camp switch is off by default, EXE); Cure is never 2. EXE
--   Magic.shortcuts(str, two) -> { s1, s2, s3, s4 }   kh2sora_magic_shortcuts "fire,blizzard,thunder,cure"; an empty part, "none" or
--       an unknown name = nil (no spell); a string with no spell name that is not all empty / none (or "" / nil) = the default
--   Magic.name(spell, level) -> "Fire" | "Fira" | "Firaga" ..    DATA sys.bar 1288-1299
--   Magic.cast_slot(list, id, two) -> spell | nil    id = what a press carries: 1..4 a shortcut slot (the player's own list), 5..8 (10) a spell
--       itself (Magic.ALL: the command menu's Magic page, whatever the shortcuts are)
--   Magic.impulse(id) -> the usercmd impulse 241..248 ; Magic.latch(impulse, two) -> id | 0 (anything else)    (GMod uses none of them)
--       A press's commands and how they count once: core/presshold.lua (sender cl_input.lua, sh_move.lua magicInput)
--   Magic.direct(spell, two) -> id 5..8 (10) | nil
--   In a Drive Form (kh2sora_feature_formmagic; gen/magic.lua `forms`): every function below with a last `form` reads that form's own cast
--       motions, frames and magi rows; nil / 0 = base Sora. Wisdom 2, Master 4, Final 5 cast, the others never (DATA 03system cmd 2)
--   Magic.casts(form, on) -> bool       may this form cast: on (the switch) and the build has its data ; base Sora: always
--   Magic.refuse(ctx) -> why | nil      ctx = { on, two, form, formmagic, charging, spell, busy }; in this order: off, nodata, form (a Drive
--       Form that does not cast: Magic.casts), charge, noslot, nodata (the spell is not castable), busy (the caller's: hurt, guard, roll, drive-in)
--   Magic.castable(spell, form) -> bool       it has its cost and every motion of it has a length, a cast frame and a gen/combat.lua row
--       (else a cast would never end or never fire: review I2)
--   Magic.over(motion, gfr, form) -> bool     the motion's length is reached: a cast ends here at the latest. Without a row here Combo's row
--       ends it; without both it is over at once
--   Magic.gate(cs, ctx) -> ok, finisher | false, "gate"   KH2's command gate EXE, asked with hit = 1 (EXE,
--       Execute 2): a spell follows a swing that hit nothing too. ctx = { air, motion, gfr, form, own, limits, berserk_charge }. Counts
--       in the combo like a swing. Finisher (EXE): the playing motion's range 50 is open, or the count after the
--       press reaches the limit (air: comboAir); never with Berserk Charge while MP Charge runs (ctx.berserk_charge: later stage)
--   Magic.pick(spell, air, finisher, self) -> { motion = "m0NN", index_add, voice, fin } | nil   EXE: in the air the air
--       motion, the finisher ignored; on the ground a finisher plays the finish motion (its voice, magi index + 1) when the spell
--       has one; self (the target is Sora himself: Cure) takes the self voice
--   Magic.index(level, fin, form) -> level x 2 - 2 + (fin and 1)    + 10 Wisdom, 20 Master (never + 1: his script plays the normal row),
--       30 Final (EXE); level 1..3
--   Magic.row(spell, level, fin, form) -> magi row | nil            31 numbers, [1] = KH2's +0
--   Magic.window(motion, gfr, form) -> bool   the motion's range 35: the combo window of a clip two motions share (EXE case
--       0x23 compares its param with the PLAYING motion id, EXE): Fire from 60, Thunder from 42, for any press
--   Magic.cast_frame(motion, form) the first one ; Magic.cast_frames(motion, form) -> { gfr, .. } | nil all (Final's Blizzard finisher: five)
--   Magic.tips(motion, form) -> { [cast GFR] = {left, up, ahead} }, the left Keyblade's | nil    where a form's Keyblades end at the shot
--   Magic.spell_of(motion) ; Magic.turn_target(motion, gfr, form) -> deg | nil (range 22: turn to the
--       spell's target, EXE; nil for Cure: its target is Sora himself)
--   Magic.motion(name) -> { spell, fin, air } | nil ; Magic.is_air(name) -> bool   (is_air also without data: each spell's
--       three motions are ground, finish, air in a row from 56, DATA 03system magc: 58 / 61 / 64 / 67 / 70 / 73)
local Combo, MP, Params
if include then
	Combo = include("kh2sora/core/combo.lua")
	MP = include("kh2sora/core/mp.lua")
	Params = include("kh2sora/core/params.lua")
	assert(Combo and MP and Params, "kh2sora: magic.lua deps failed to load")
else
	Combo = require("kh2sora.core.combo")
	MP = require("kh2sora.core.mp")
	Params = require("kh2sora.core.params")
end

local Magic = {}

local VERSION = 1
Magic.SPELLS = { "fire", "blizzard", "thunder", "cure" }
Magic.ALL = { "fire", "blizzard", "thunder", "cure", "magnet", "reflect" } -- (the press ids: never another order)
Magic.LEVELS = 3
-- GUESS (Kairi's order): which face button has which spell; the player sets his own
Magic.DEFAULT_SHORTCUTS = "fire,blizzard,thunder,cure"

local KNOWN = {}
for _, s in ipairs(Magic.ALL) do KNOWN[s] = true end
local STAGE2 = { magnet = true, reflect = true }

function Magic.spells(two) return two and Magic.ALL or Magic.SPELLS end
function Magic.known(spell, two) return KNOWN[spell or ""] == true and (two or not STAGE2[spell]) and true or false end

local D = nil
local SPELL_OF = {} -- motion name -> { spell, fin, air }

local function mname(id)
	return string.format("m%03d", id)
end

function Magic.set_data(gen)
	D, SPELL_OF = nil, {}
	if type(gen) ~= "table" or gen.v ~= VERSION or type(gen.spells) ~= "table" then return end
	D = gen
	for _, s in ipairs(Magic.ALL) do
		local r = gen.spells[s]
		if r then
			for _, k in ipairs({ "ground", "finish", "air" }) do
				if r[k] then SPELL_OF[mname(r[k])] = { spell = s, fin = k == "finish", air = k == "air" } end
			end
		end
	end
end

local GROUP = { [2] = 10, [4] = 20, [5] = 30 } -- EXE
local ONE_ROW = { [4] = true } -- DATA .mag MAGIC_START: Master's index is rounded down to the normal row
local function form_of(form) return D and form and D.forms and D.forms[form] or nil end
function Magic.casts(form, on)
	if (form or 0) == 0 then return true end
	return on and GROUP[form] ~= nil and form_of(form) ~= nil or false
end

function Magic.set_combo(c) Combo = c end

function Magic.has_data() return D ~= nil end
function Magic.data() return D end

local function spell_row(spell)
	return D and spell and KNOWN[spell] and D.spells[spell] or nil
end

function Magic.cost(spell)
	local r = spell_row(spell)
	return r and r.cost or nil
end

function Magic.entry_state(mp, charging, spell)
	if charging then return 5 end
	local cost = Magic.cost(spell)
	if cost and cost ~= MP.ALL and mp < cost then return 2 end
	return 0
end

function Magic.shortcuts(str, two)
	local out, good, bad, n = {}, false, false, 0
	for part in (tostring(str or "") .. ","):gmatch("([^,]*),") do
		n = n + 1
		if n > 4 then break end
		part = string.lower(part):gsub("%s", "")
		if Magic.known(part, two) then
			out[n], good = part, true
		elseif part == "none" then
			good = true
		elseif part ~= "" then
			bad = true
		end
	end
	if not good and (bad or n <= 1) then return Magic.shortcuts(Magic.DEFAULT_SHORTCUTS, two) end
	return out
end

local NAMES = { fire = { "Fire", "Fira", "Firaga" }, blizzard = { "Blizzard", "Blizzara", "Blizzaga" },
	thunder = { "Thunder", "Thundara", "Thundaga" }, cure = { "Cure", "Cura", "Curaga" },
	magnet = { "Magnet", "Magnera", "Magnega" }, reflect = { "Reflect", "Reflera", "Reflega" } }
function Magic.name(spell, lv)
	local n = NAMES[spell]
	return n and n[math.max(1, math.min(Magic.LEVELS, math.floor(lv or 1)))] or tostring(spell)
end

local SLOTS = 4
function Magic.cast_slot(list, id, two)
	if not id then return nil end
	if id > SLOTS then return Magic.spells(two)[id - SLOTS] end
	return list and list[id] or nil
end
local IMPULSE = 240 -- ours
function Magic.impulse(id) return IMPULSE + id end
function Magic.latch(impulse, two)
	local id = (tonumber(impulse) or 0) - IMPULSE
	return id >= 1 and id <= SLOTS + #Magic.spells(two) and id % 1 == 0 and id or 0
end
function Magic.direct(spell, two)
	for i, s in ipairs(Magic.spells(two)) do
		if s == spell then return SLOTS + i end
	end
	return nil
end

local function motion_row(motion, form)
	local t = D and motion and (form or 0) ~= 0 and (form_of(form) or {}) or D
	return t and t.motions and motion and t.motions[motion] or nil
end

function Magic.castable(spell, form)
	local r = spell_row(spell)
	if not (r and r.cost and r.ground and r.air) then return false end
	for _, id in ipairs({ r.ground, r.air, r.finish }) do -- (Cure has no finish motion: nil, the list ends there)
		local name = mname(id)
		local m = motion_row(name, form)
		if not (m and m.len and m.cast and m.cast < m.len and Combo.can_end(name, form)) then return false end
	end
	return true
end

function Magic.refuse(ctx)
	if not ctx.on then return "off" end
	if not D then return "nodata" end
	if not Magic.casts(ctx.form, ctx.formmagic) then return "form" end
	if ctx.charging then return "charge" end
	if not Magic.known(ctx.spell, ctx.two) then return "noslot" end
	if not Magic.castable(ctx.spell, ctx.form) then return "nodata" end
	if ctx.busy then return "busy" end
	return nil
end

function Magic.gate(cs, ctx)
	local info = Combo.gate(cs, { motion = ctx.motion, gfr = ctx.gfr, form = ctx.form, own = ctx.own, limits = ctx.limits, connected = true,
		window35 = Magic.window(ctx.motion, ctx.gfr or 0, ctx.form) })
	if not info then return false, "gate" end
	if ctx.berserk_charge then return true, false end
	local lim = ctx.limits
	local max
	if ctx.air then
		max = lim and lim.comboAir or Params.comboAir.value
	else
		max = lim and lim.comboGround or Params.comboGround.value
	end
	return true, info.allow_finisher or cs.d74 >= max
end

function Magic.pick(spell, air, finisher, self)
	local r = spell_row(spell)
	if not r then return nil end
	local voice = self and r.voice_self or r.voice
	if air then return { motion = mname(r.air), index_add = 0, voice = voice, fin = false } end
	if finisher and r.finish then
		return { motion = mname(r.finish), index_add = 1, voice = r.voice_fin or voice, fin = true }
	end
	return { motion = mname(r.ground), index_add = 0, voice = voice, fin = false }
end

function Magic.index(level, fin, form)
	level = math.max(1, math.min(Magic.LEVELS, math.floor(tonumber(level) or 1)))
	return (GROUP[form] or 0) + level * 2 - 2 + (fin and not ONE_ROW[form] and 1 or 0)
end

function Magic.row(spell, level, fin, form)
	local t = spell_row(spell) and ((form or 0) == 0 and D or form_of(form))
	return t and t.magi and t.magi[Magic.index(level, fin, form)] or nil
end

-- a <= gfr < b (EXE); an end at the motion's last frame = to the end (as Combo's ranges)
local function inside(r, gfr, len)
	return r ~= nil and gfr >= r[1] and (gfr < r[2] or r[2] >= len - 1)
end

function Magic.window(motion, gfr, form)
	local m = motion_row(motion, form)
	return m ~= nil and inside(m.recast, gfr, m.len)
end

function Magic.over(motion, gfr, form)
	local m = motion_row(motion, form)
	if m and m.len then return gfr >= m.len end
	return not Combo.can_end(motion, form)
end

function Magic.turn_target(motion, gfr, form)
	if Magic.spell_of(motion) == "cure" then return nil end
	local m = motion_row(motion, form)
	return m and inside(m.turn_target, gfr, m.len) and m.turn_target[3] or nil
end

function Magic.cast_frames(motion, form)
	local m = motion_row(motion, form)
	return m and (m.casts or m.cast and { m.cast }) or nil
end
function Magic.cast_frame(motion, form)
	local l = Magic.cast_frames(motion, form)
	return l and l[1] or nil
end

function Magic.tips(motion, form)
	local m = motion_row(motion, form)
	if m then return m.tip, m.tipl end
end

function Magic.spell_of(motion)
	local m = Magic.motion(motion)
	return m and m.spell or nil
end

function Magic.motion(motion)
	return motion and SPELL_OF[motion] or nil
end

function Magic.is_air(motion)
	local n = motion and tonumber(string.match(motion, "^m(%d%d%d)$"))
	return n ~= nil and n >= 56 and n <= 73 and (n - 56) % 3 == 2
end

return Magic
