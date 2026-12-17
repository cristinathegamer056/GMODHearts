-- Tests for core/standin.lua (release plan Task 2): a Sora player whose model this PC lacks is drawn as a stock model.
local check = require("lib.check")
local StandIn = require("kh2sora.core.standin")

check.run("standin_need: feature on and the player's model not on this PC", function()
	check.eq(StandIn.need(true, false), true)
	check.eq(StandIn.need(true, true), false, "the model is here: Sora as usual")
	check.eq(StandIn.need(false, false), false, "feature off: main (ERROR model)")
	check.eq(StandIn.need(false, true), false)
end)

check.run("standin_pick: the ConVar's model when this PC has it, else Kleiner", function()
	local have = { ["models/player/alyx.mdl"] = true, [StandIn.DEFAULT] = true }
	local function valid(m) return have[m] == true end
	check.eq(StandIn.DEFAULT, "models/player/kleiner.mdl")
	check.eq(StandIn.pick("models/player/alyx.mdl", valid), "models/player/alyx.mdl")
	check.eq(StandIn.pick("models/player/notinstalled.mdl", valid), StandIn.DEFAULT, "custom pick not installed")
	check.eq(StandIn.pick("", valid), StandIn.DEFAULT)
	check.eq(StandIn.pick(nil, valid), StandIn.DEFAULT)
end)

check.run("standin_seq: each Loco mode gives a stock sequence; dead gives none", function()
	local walkU, runU = StandIn.speeds()
	check.eq(walkU > 0 and runU > walkU, true, "walk / run speeds in GMod u/s from core/units + params")
	check.eq((StandIn.seq({ mode = "idle", speed_u = 0, on_ground = true })), "idle_all_01")
	check.eq((StandIn.seq({ mode = "walk", speed_u = walkU, on_ground = true })), "walk_all")
	check.eq((StandIn.seq({ mode = "run", speed_u = runU, on_ground = true })), "run_all_01")
	check.eq((StandIn.seq({ mode = "jump", speed_u = 0, on_ground = false })), StandIn.JUMP)
	check.eq((StandIn.seq({ mode = "fall", speed_u = runU, on_ground = false })), StandIn.JUMP)
	check.eq((StandIn.seq({ mode = "airattack", speed_u = 0, on_ground = false })), StandIn.JUMP)
	check.eq((StandIn.seq({ mode = "cast", speed_u = 0, on_ground = true, air_cast = true })), StandIn.JUMP, "an air cast (M7)")
	check.eq((StandIn.seq({ mode = "cast", speed_u = 0, on_ground = true })), "idle_all_01")
	-- swings, guard, roll, flinch: by speed on the ground
	check.eq((StandIn.seq({ mode = "attack", speed_u = 0, on_ground = true })), "idle_all_01")
	check.eq((StandIn.seq({ mode = "roll", speed_u = runU * 1.5, on_ground = true })), "run_all_01")
	check.eq((StandIn.seq({ mode = "guard", speed_u = 0, on_ground = true })), "idle_all_01")
	check.eq((StandIn.seq({ mode = "attack", speed_u = walkU, on_ground = true })), "walk_all")
	check.eq((StandIn.seq({ mode = nil, speed_u = 0, on_ground = true })), "idle_all_01", "no Loco state yet")
	check.eq(StandIn.seq({ mode = "idle", speed_u = 0, on_ground = true, dead = true }), nil, "dead: none")
	for _, m in ipairs({ "idle", "walk", "run", "jump", "fall", "land", "roll", "flinch", "airflinch", "blow",
		"blowland", "attack", "airattack", "guard", "reflect", "wall", "airwall", "airrecover", "drive", "entry" }) do
		local n, rate = StandIn.seq({ mode = m, speed_u = 0, on_ground = true })
		check.eq(type(n), "string", m)
		check.eq(rate > 0, true, m .. " rate")
	end
	local _, r = StandIn.seq({ mode = "run", speed_u = runU * 2, on_ground = true })
	check.eq(r <= 2, true, "rate capped")
end)
