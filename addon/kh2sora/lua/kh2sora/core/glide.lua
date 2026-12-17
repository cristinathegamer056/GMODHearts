-- KH2's Glide (growth ability 3; ACTION 17 hover / 18 glide): its numbers and rules, pure (final task 4). core/loco.lua runs the modes.
-- Under GMod: local Glide = include("kh2sora/core/glide.lua"). Units: KH cm, GFR; a physics step = 2 GFR.
--   Glide.level(form, lvs, on) -> 0..4   Final: its fmlv Growth; base Sora: that - 1; other forms 0 (Forms.growth_level)
--   Glide.can_start(mode, gfr, form, level, floor) -> true | false, why   Square pressed in the air (EXE): a motion with
--     range 0 / 1 / 2 on this frame (EXE: jump A003 from 8, Final's E003 from 24; fall; Aerial Dodge from 4; Aerial Recovery
--     from 24), a level, and the floor MORE than GlideStartHeight below; why "mode" | "level" | "low"
--   Glide.ends(held, floor) -> "release" | "floor" | nil   the button let go / the floor nearer than GlideEndHeight (EXE)
--   Glide.speed(v, level) -> v   one step: (1 - accel) x GlideSpeed + accel x v, along the facing (EXE)
--   Glide.sink(floor, level) -> cm per GFR down   (height - FallHeight) x FallRatio, at most FallMax (EXE via Kairi). Below
--     FallHeight 0
--   Glide.bank(yaw, want, stick) -> "l" | "r" | nil   the stick more than acos 0.98 off the facing (EXE: sin(want - yaw) > 0 =
--     motion 206, slot 826, else 207, slot 830). Named by the slot, NOT by the turn: glide_l lifts his left side, so it is the lean of a
--     turn to the right (yaws as core/movemath.lua: larger = to the right)
--   Glide.MODES = { glide, hover } (Loco's modes);  Glide.motion(mode, bank) -> "glide" | "glide_l" | "glide_r" | "hover"
-- floor = cm from his feet to the floor below, nil = none found = height 0, as KH2: no start, and a glide ends.
local Params, Forms
if include then
	Params = include("kh2sora/core/params.lua")
	Forms = include("kh2sora/core/forms.lua")
else
	Params = require("kh2sora.core.params")
	Forms = require("kh2sora.core.forms")
end

local Glide = {}
Glide.MODES = { glide = true, hover = true }

-- the Params row with the first GFR of range 0 / 1 / 2 (the form's own where it has one); 0 = all of it
local START = { jump = "takeoffNoIntent", fall = 0, adodge = "airDodgeFree", airrecover = "aerialRecAirFrom" }

local function row(key, level)
	local t = Params[key].value
	return t[math.max(1, math.min(level, #t))]
end

function Glide.level(form, lvs, on)
	return Forms.growth_level("glide", form, lvs, on)
end

function Glide.can_start(mode, gfr, form, level, floor)
	local from = START[mode]
	if not from then return false, "mode" end
	if from ~= 0 and gfr < (Forms.param(form, from) or Params[from].value) then return false, "mode" end
	if level < 1 then return false, "level" end
	if (floor or 0) <= row("glideStartHeight", level) then return false, "low" end
	return true
end

function Glide.ends(held, floor)
	if not held then return "release" end
	if (floor or 0) < Params.glideEndHeight.value then return "floor" end
	return nil
end

function Glide.speed(v, level)
	local a = row("glideAccel", level)
	return (1 - a) * row("glideSpeed", level) + a * v
end

function Glide.sink(floor, level)
	local d = (floor or 0) - row("glideFallHeight", level)
	if d <= 0 then return 0 end
	return math.min(d * row("glideFallRatio", level), row("glideFallMax", level))
end

function Glide.bank(yaw, want, stick)
	if not stick then return nil end
	local d = want - yaw
	if math.cos(d) >= Params.glideBankCos.value then return nil end
	return math.sin(d) > 0 and "l" or "r"
end

function Glide.motion(mode, bank)
	if mode == "glide" and bank then return "glide_" .. bank end
	return mode
end

return Glide
