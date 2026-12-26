-- Stand-in model (release plan Task 2, project decision): a player whose PC has no GMODHearts build sees every Sora
-- player as a stock GMod player model instead of ERROR models. Pure: no GMod globals. Under GMod:
-- local StandIn = include("kh2sora/core/standin.lua") (cl_standin.lua draws it). Under LuaJIT tests:
-- require("kh2sora.core.standin").
--   StandIn.DEFAULT = "models/player/kleiner.mdl" (decision 1; ConVar kh2sora_standin_model picks another)
--   StandIn.need(on, model_valid) -> bool   on = kh2sora_feature_standin; model_valid = the player's model is on THIS PC
--   StandIn.pick(cvar_model, valid) -> model   the ConVar's model if valid(model), else DEFAULT
--   StandIn.speeds() -> walk_u, run_u   KH2's WalkSpeed / RunSpeed (core/params.lua, DATA 03system.bin) in GMod u/s
--   StandIn.seq(st) -> name, rate | nil   st = { mode (Loco's packed mode name or nil), speed_u (horizontal u/s),
--     on_ground, dead, air_cast (mode cast with an air motion: Magic.is_air) }: air modes -> StandIn.JUMP; idle / walk / run as named; every other ground mode (swings, guard,
--     roll, flinch, drive ...) by speed: < half WalkSpeed idle, < the walk / run midpoint walk, else run; dead -> nil.
--     rate = speed / the sequence's own KH2 speed (walk / run), 0.5..2; 1 for idle / jump.
--   Sequence names: the stock GMod player animations (PUBLIC, garrysmod m_anm.mdl, all stock player models share it;
--   checked on Kleiner in game: release task 2 step 4). No KH2 number here except the two speeds (tagged in params).
local Units, Params
if include then
	Units = include("kh2sora/core/units.lua")
	Params = include("kh2sora/core/params.lua")
else
	Units = require("kh2sora.core.units")
	Params = require("kh2sora.core.params")
end

local StandIn = {}

StandIn.DEFAULT = "models/player/kleiner.mdl"
StandIn.IDLE, StandIn.WALK, StandIn.RUN = "idle_all_01", "walk_all", "run_all_01"
StandIn.JUMP = "jump_dual" -- seen on Kleiner in game (legs tucked; cl_standin.lua falls back to IDLE when a name is missing)

local GFR_PER_S = 60
local AIR = { jump = true, fall = true, airattack = true, airflinch = true, blow = true, airwall = true,
	airrecover = true, hang = true, climb = true, leap = true, leapon = true }

function StandIn.need(on, model_valid)
	return on == true and not model_valid
end

function StandIn.pick(m, valid)
	if type(m) == "string" and m ~= "" and valid(m) then return m end
	return StandIn.DEFAULT
end

function StandIn.speeds()
	return Units.khcm_to_u(Params.walkSpeed.value * GFR_PER_S), Units.khcm_to_u(Params.runSpeed.value * GFR_PER_S)
end

local function clamp(x, a, b) return x < a and a or (x > b and b or x) end

function StandIn.seq(st)
	if st.dead then return nil end
	local walkU, runU = StandIn.speeds()
	local m, v = st.mode, st.speed_u or 0
	if AIR[m] or st.air_cast or (m ~= "land" and m ~= "blowland" and st.on_ground == false) then return StandIn.JUMP, 1 end
	local kind
	if m == "idle" or m == "walk" or m == "run" then
		kind = m
	elseif v < walkU * 0.5 then
		kind = "idle"
	elseif v < (walkU + runU) * 0.5 then
		kind = "walk"
	else
		kind = "run"
	end
	if kind == "idle" then return StandIn.IDLE, 1 end
	if kind == "walk" then return StandIn.WALK, clamp(v / walkU, 0.5, 2) end
	return StandIn.RUN, clamp(v / runU, 0.5, 2)
end

return StandIn
