-- The pure parts of Sora's server hits (phase 3 task 9; glue = sv_combat.lua, sv_react.lua). No GMod globals.
-- Under GMod: local Strike = include("kh2sora/core/strike.lua"). Units KH cm, GFR.
--   Strike.step_range(before, after) -> name, f0, f1, started | nil
--       before / after = {atk, swing, gfr} of Loco's state around one Loco.step. The step's blade GFR for Blade.step are
--       f0 + 1 .. f1: the same swing -> (before.gfr, after.gfr]; a new swing (the counter moved: also a chained one) ->
--       (-1, after.gfr], i.e. from its GFR 0 (Attack's begin sets gfr 0 on the start step). nil = no swing after the step.
--   Strike.motion_range(m, before, after, len, loop) -> m, started, { { f0, f1, off }, ... }   (final task 6: a motion that is no swing)
--       before / after = { motion, mseq, gfr } (Loco's mode GFR); m = what the last call returned (nil at first): { name, mseq, g0 } with
--       g0 = the mode GFR the motion began at (a lean starts inside the glide). Frames f0 + 1 .. f1 of the motion, looped; off + frame = the
--       attack's own unlooped clock (the repeat hits' timer). started = another motion or a new start of it = a new attack;
--       but a lean in the glide (glide / glide_l / glide_r inside one start) goes on with the same attack and clock: KH2 keeps an attack
--       while the next motion's window has the same row and group (EXE; a motion change runs the new motion's ranges at once,
--       EXE, so there is no frame between), and the three have one window (DATA W_EX010_ULTF, atkp 1281 / 1282 over all of it)
--   Strike.damage(row, is_sora, scale, attack, sup) -> kh2, gmod, info   row = an atkp row {power, stat?}; Str = Damage.sora_str(attack),
--       with stat 1 (the spells' rows, gen/magic.lua) Damage.sora_mag(attack): attack = the Keyblade's Magic then; Def = Sora's
--       (Params.soraDef) for a Sora target, else 0 (GUESS: GMod entities have no KH2 Def); gmod = Damage.to_gmod.
--       sup (support_a task 4; nil = none, info nil) = { lim = Support.attack_limits of the attacker, d74 = his combo count,
--       defUp, hp, max = the victim Sora's Defender sum and health }: Defender on the Def, then Combo Boost / Air Combo Boost on
--       the KH2 damage (core/support.lua). info = { pct, base = the damage before the Boost, def = the Def with Defender | nil }
--       sup.elem (nil = none) = the element Boost, handed on to Strike.boosts, which runs it before the Combo Boost
--   Strike.boosts(kh2, bits, sup, elem) -> kh2, info   (bossboost work) the attacker's steps after the base damage, KH2's order (EXE
--       EXE): elem(kh2) = the element Boost (nil = none), then Combo Boost / Air Combo Boost from sup (nil = none, info nil;
--       bits = the row's `boost`). Strike.damage and the boss path (sv_boss.lua through sv_combat.lua's closure) share it
--   Strike.pierces(row) -> true | nil   an atkp row of Type 1: no Guard stops it (core/guard.lua magic; EXE)
--   Strike.enclose(spheres) -> c, r | nil   one sphere around every {c, r} (the ents.FindInSphere query)
--   Strike.drive_new(plan) -> drive | nil   plan = React.plan's; drive = {kind, path = {{h, v}}, i, acc, done}
--       push: h = React.push_path's cm per step, v = 0; blow: React.blow_path's {dxz, dy}
--   Strike.drive_take(drive, dt) -> { {h, v} }   the steps due after dt seconds more: one per physStep GFR (2 GFR =
--       1/30 s, the pace Sora's own push / blow run at in Loco); drive.done once the path is used up
--       A catch (master review I2): drive_new(plan, rnd) rolls its hold radius; one entry per step due, never done by itself
--   Strike.first_speed(plan) -> h, v   cm per GFR of the path's first step (props' AddVelocity, the death force; GUESS use)
local Damage, React, Params, Clock, Support
if include then
	Damage = include("kh2sora/core/damage.lua")
	React = include("kh2sora/core/react.lua")
	Params = include("kh2sora/core/params.lua")
	Clock = include("kh2sora/core/clock.lua")
	Support = include("kh2sora/core/support.lua")
	assert(Damage and React and Params and Clock and Support, "kh2sora: strike.lua deps failed to load")
else
	Damage = require("kh2sora.core.damage")
	React = require("kh2sora.core.react")
	Params = require("kh2sora.core.params")
	Clock = require("kh2sora.core.clock")
	Support = require("kh2sora.core.support")
end

local Strike = {}

local GFR_S = Clock.GFR_PER_SECOND

function Strike.step_range(b, a)
	if not a or not a.atk then return nil end
	if b and b.atk == a.atk and b.swing == a.swing then
		return a.atk, b.gfr, a.gfr, false
	end
	return a.atk, -1, a.gfr, true
end

local ONE_ATTACK = { glide = "glide", glide_l = "glide", glide_r = "glide" }

function Strike.motion_range(m, b, a, len, loop)
	local started = not m or m.name ~= a.motion or m.mseq ~= a.mseq
	local g = -1 -- the last frame done, on the motion's unlooped clock
	if started then
		local within = b ~= nil and b.mseq == a.mseq
		local g0 = within and b.gfr or 0
		if m and m.mseq == a.mseq and ONE_ATTACK[a.motion] and ONE_ATTACK[a.motion] == ONE_ATTACK[m.name] then
			started = false
			m.name, m.g0, m.base = a.motion, g0, g0 - m.first
		else
			m = { name = a.motion, mseq = a.mseq, g0 = g0, first = g0, base = 0 } -- first = where the attack began, base = g0 since then
		end
	elseif b then
		g = b.gfr - m.g0
	end
	local to, out = a.gfr - m.g0, {}
	if not loop then
		to = math.min(to, len)
	end
	while g < to do
		-- one run of frames without a loop point in it
		local off = 0
		if loop and g + 1 >= len then
			local span = len - loop
			off = span * (math.floor((g + 1 - loop) / span))
		end
		local e = loop and math.min(to, off + len - 1) or to
		out[#out + 1] = { g - off, e - off, off + m.base }
		g = e
	end
	return m, started, out
end

-- attack = his Keyblades' summed Attack (Forms.attack), nil = the main one; a row with stat 1 (a spell): the held Keyblade's Magic
function Strike.damage(row, is_sora, scale, attack, sup)
	local def = is_sora and Params.soraDef.value or 0 -- GUESS: Def 0 for GMod entities
	local stat = row.stat == 1 and Damage.sora_mag(attack) or Damage.sora_str(attack) + (row.str_add or 0) -- attack = the Keyblade's Magic then; DATA atkp CriticalAdjust 1 = Magic (wisdom task 8); str_add: Berserk Charge (core/mpabil.lua)
	local info
	if sup then
		info = {}
		local d = is_sora and Support.defender_def(def, sup.hp, sup.max, sup.defUp) or def
		if d ~= def then def, info.def = d, d end
	end
	local kh2 = Damage.kh2(row.power or 0, stat, def)
	if sup then
		local b
		kh2, b = Strike.boosts(kh2, row.boost, sup, sup.elem)
		info.base, info.pct = b.base, b.pct
	end
	return kh2, Damage.to_gmod(kh2, scale), info
end

-- bossboost work: the attacker's steps after the base damage (and the victim's resistance), the same for every victim (EXE
-- EXE, one function for all): the element Boost first (elem, magic 2 task 7: ceil(pct x d / 100)), then Combo Boost /
-- Air Combo Boost (support_a task 4: d + ceil(n x pct x d / 100)); the order changes the rounding. Victim steps (Damage Control)
-- come after, on the victim's side
function Strike.boosts(kh2, bits, sup, elem)
	if elem then kh2 = elem(kh2) end
	if not sup then return kh2, nil end
	local info = { base = kh2 }
	kh2, info.pct = Support.boost(kh2, bits, sup.d74, sup.lim)
	return kh2, info
end

function Strike.pierces(row)
	return row and row.type == 1 or nil
end

function Strike.enclose(spheres)
	local n = #spheres
	if n == 0 then return nil end
	local c = { x = 0, y = 0, z = 0 }
	for _, s in ipairs(spheres) do
		c.x, c.y, c.z = c.x + s.c.x, c.y + s.c.y, c.z + s.c.z
	end
	c.x, c.y, c.z = c.x / n, c.y / n, c.z / n
	local r = 0
	for _, s in ipairs(spheres) do
		local dx, dy, dz = s.c.x - c.x, s.c.y - c.y, s.c.z - c.z
		local d = math.sqrt(dx * dx + dy * dy + dz * dz) + s.r
		if d > r then r = d end
	end
	return c, r
end

local function path_of(plan)
	if not plan then return nil end
	local out = {}
	if plan.kind == "push" then
		for i, d in ipairs(React.push_path(plan.power)) do out[i] = { h = d, v = 0 } end
	elseif plan.kind == "blow" then
		for i, p in ipairs(React.blow_path(plan.up, plan.out, nil, nil, plan.drop)) do out[i] = { h = p[1], v = p[2] } end
	else
		return nil
	end
	return out
end

function Strike.drive_new(plan, rnd)
	if plan and plan.kind == "catch" then -- master review I2: no path; the caller moves him and ends it
		return { kind = "catch", hold = React.catch_hold(plan, rnd or 0), swirl = plan.swirl, acc = 0, done = false }
	end
	local path = path_of(plan)
	if not path or #path == 0 then return nil end
	return { kind = plan.kind, path = path, i = 1, acc = 0, done = false }
end

function Strike.drive_take(d, dt)
	local out = {}
	if d.done then return out end
	local step_s = Params.physStep.value / GFR_S
	d.acc = d.acc + dt
	if d.kind == "catch" then
		while d.acc >= step_s - 1e-9 do
			out[#out + 1] = d
			d.acc = d.acc - step_s
		end
		return out
	end
	while d.acc >= step_s - 1e-9 and d.i <= #d.path do
		out[#out + 1] = d.path[d.i]
		d.i = d.i + 1
		d.acc = d.acc - step_s
	end
	if d.i > #d.path then d.done = true end
	return out
end

function Strike.first_speed(plan)
	local path = path_of(plan)
	if not path or #path == 0 then return 0, 0 end
	local step = Params.physStep.value
	return path[1].h / step, path[1].v / step
end

return Strike
