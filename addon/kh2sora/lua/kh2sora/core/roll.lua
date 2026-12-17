-- KH2 Dodge Roll (A180, Ref 6.2): the pure rules. The state machine part is Loco's `roll` mode.
-- Under GMod: local Roll = include("kh2sora/core/roll.lua").
--   Roll.can_start(state, input, level) -> bool
--     level >= 1 (0 = vanilla fresh Sora: no roll); grounded and in the free range: mode idle / walk / run, Land from
--     GFR 12 (landNoActionEnd = 11), a roll from GFR 36 (rollFreeFrom); the stick is active by the same dead-zone test
--     Loco uses to leave idle (Stick.speed > 0: a drifting stick does nothing; Square with a neutral stick is Guard, phase 4).
--     Also from the Guard's free frame (GFR 52) and the Reflect's (GFR 40): Roll.guard_free(state).
--   Roll.free(state) -> bool          the mode / GFR part of can_start alone (guard task 3: the Guard's gate uses it)
--   Roll.start(state, input, level)   yaw = cam_yaw + stick dir (no steering afterwards), gfr 0, iframes by level
--   Roll.step_move(gfr, root) -> cm   forward root-motion of one 2-GFR step: root.z[gfr + 2] - root.z[gfr], clamped at the
--                                      table end (root = the `roll` track of gen/rootmotion.lua, z indexed by GFR, [0] = 0)
local Params, Stick, Items, Forms
if include then
	Params = include("kh2sora/core/params.lua")
	Stick = include("kh2sora/core/stick.lua")
	Items = include("kh2sora/core/items.lua")
	Forms = include("kh2sora/core/forms.lua")
else
	Params = require("kh2sora.core.params")
	Stick = require("kh2sora.core.stick")
	Items = require("kh2sora.core.items")
	Forms = require("kh2sora.core.forms")
end

local PI = math.pi
local Roll = {}

local function P(k)
	return Params[k].value
end

local function wrap(a)
	while a > PI do a = a - 2 * PI end
	while a < -PI do a = a + 2 * PI end
	return a
end

-- the ConVar value as a level: an integer 0..4 (nil / NaN / junk = 0)
function Roll.clamp_level(n)
	n = tonumber(n)
	if not n or n ~= n then return 0 end
	return math.max(0, math.min(4, math.floor(n)))
end

function Roll.can_start(s, input, level)
	if not level or level < 1 then
		return false
	end
	local stick = input and input.stick
	if not stick or Stick.speed(stick) <= 0 then
		return false
	end
	return Roll.free(s)
end

-- the grounded free range a roll (and the Guard, core/loco.lua) may start from; no stick / level test
function Roll.free(s)
	local m = s.mode
	if m == "idle" or m == "walk" or m == "run" then
		return true
	elseif m == "land" then
		return s.gfr > P("landNoActionEnd")
	elseif m == "roll" then
		return s.gfr >= P("rollFreeFrom")
	elseif m == "flinch" then -- the hurt free ranges: the same step the jump is accepted (Loco pre, Ref 8.2 / 8.4)
		return s.gfr >= P("flinchFreeFrom")
	elseif m == "blowland" then
		return s.gfr >= P("blowLandFreeFrom")
	end
	return Roll.guard_free(s)
end

-- guard task 3: the Guard / Reflect free frames (BLEND_TO_IDLE, guardFreeFrom 52 / reflectFreeFrom 40). Before them no
-- roll, jump, attack or new Guard is taken (no ALLOW_MOVEMENT / ALLOW_COMBO range; Dusklight guard.hpp).
function Roll.guard_free(s)
	if s.mode == "guard" then
		return s.gfr >= (Forms.param(s.form, "guardFreeFrom") or P("guardFreeFrom")) -- limit task 7: Limit's Guard from 35
	elseif s.mode == "reflect" then
		return s.gfr >= P("reflectFreeFrom")
	elseif s.mode == "wall" then -- fx plan task 6: A320's free range (range 2 from 40)
		local row = Roll.wall_row and Roll.wall_row(s) -- formroot: the form's own (core/loco.lua); no free_from = none before its end
		return s.gfr >= (row and (row.free_from or row.frames) or P("wallFreeFrom"))
	elseif s.mode == "item" then -- items task 3: A110's range 2 from 36; Final's E110 has none (its end, 50)
		return s.gfr >= Items.free_from(Forms.name(s.form or 0))
	end
	return false
end

function Roll.start(s, input, level)
	local yaw = wrap((input.cam_yaw or 0) + (input.stick and input.stick.dir or 0))
	s.mode, s.gfr = "roll", 0
	s.mseq = ((s.mseq or 0) + 1) % 65536 -- = core/loco.lua Loco.next_seq: a new roll is a new motion instance
	s.yaw, s.want_yaw = yaw, yaw
	s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	s.iframes = P("rollIframes")[level]
	s.roll_air = false
	s.push.v = 0 -- a roll out of a flinch leaves its push
	s.land_age, s.takeoff, s.no_steer = -1, 0, 0
	s.held, s.released, s.ceiling_hit = false, false, false
	s.ev.roll_start = true
end

function Roll.step_move(gfr, root, b)
	local z = root and root.z
	if not z then
		return 0
	end
	local last = #z -- z[0] is not counted by #
	local a = math.min(gfr, last)
	b = math.min(b or (gfr + P("physStep")), last)
	return z[b] - z[a]
end

return Roll
