-- Tests for core/duelprompt.lua (duel plan task 4): which Sora the "Duel!" prompt offers.
-- KH frame (core/movemath.lua from_gmod): x, y = up, z; yaw = atan2(x, z) (yaw 0 faces +z).
local check = require("lib.check")
local DP = require("kh2sora.core.duelprompt")

local ME = { x = 0, y = 0, z = 0, yaw = 0 } -- faces +z

check.run("test_duelprompt_none_out_of_range", function()
	check.eq(DP.pick(ME, { { x = 0, y = 0, z = 251 } }, 250, 150), nil)
	check.eq(DP.pick(ME, {}, 250, 150), nil)
	check.eq(DP.pick(ME, { { x = 0, y = 0, z = 250 } }, 250, 150), 1) -- the edge counts
end)

check.run("test_duelprompt_none_height", function()
	check.eq(DP.pick(ME, { { x = 0, y = 150, z = 100 } }, 250, 150), nil)
	check.eq(DP.pick(ME, { { x = 0, y = -150, z = 100 } }, 250, 150), nil)
	check.eq(DP.pick(ME, { { x = 0, y = 149, z = 100 } }, 250, 150), 1)
end)

check.run("test_duelprompt_nearer_facing_wins", function()
	-- 1: nearer but behind; 2: farther, straight ahead; 3: out of range ahead
	local others = { { x = 0, y = 0, z = -50 }, { x = 10, y = 0, z = 200 }, { x = 0, y = 0, z = 400 } }
	check.eq(DP.pick(ME, others, 250, 150), 2)
	-- turned to face -z: the one behind is now in front
	check.eq(DP.pick({ x = 0, y = 0, z = 0, yaw = math.pi }, others, 250, 150), 1)
end)

check.run("test_duelprompt_angle_tie_nearer", function()
	local others = { { x = 0, y = 0, z = 200 }, { x = 0, y = 0, z = 80 }, { x = 0, y = 0, z = 120 } }
	check.eq(DP.pick(ME, others, 250, 150), 2)
end)

check.run("test_duelprompt_same_spot", function()
	-- someone standing exactly on me: angle 0, distance 0, no error
	check.eq(DP.pick(ME, { { x = 0, y = 0, z = 0 } }, 250, 150), 1)
end)

check.run("test_duelprompt_cooldown_skips", function()
	-- task 5 (spec 6.2): a row the server says is in the pair cooldown (cool_until > now) is never offered
	local others = { { x = 0, y = 0, z = 100, cool_until = 20 }, { x = 30, y = 0, z = 200 } }
	check.eq(DP.pick(ME, others, 250, 150, 10), 2)
	check.eq(DP.pick(ME, { others[1] }, 250, 150, 10), nil)
	check.eq(DP.pick(ME, others, 250, 150, 20), 1) -- cooldown over at its end time
	check.eq(DP.pick(ME, others, 250, 150), 1) -- no now: no cooldown check (old callers)
end)

check.run("test_duelprompt_usable_class", function()
	-- task 5: what GMod's +use acts on keeps E (cl_reaction.lua E rule)
	local U = DP.usable_class
	check.eq(U("func_door", false, false), true)
	check.eq(U("func_healthcharger", false, false), true)
	check.eq(U("func_recharge", false, false), true)
	check.eq(U("item_healthcharger", false, false), true)
	check.eq(U("item_suitcharger", false, false), true)
	check.eq(U("prop_physics", false, false), true)
	check.eq(U("prop_door_rotating", false, false), true)
	check.eq(U("gmod_button", false, false), true)
	check.eq(U("npc_citizen", true, false), true) -- usable NPCs (follow)
	check.eq(U("my_sent", false, true), true) -- a SENT with Use (own or inherited)
	check.eq(U("my_sent", false, false), false)
	check.eq(U("worldspawn", false, false), false)
	check.eq(U("gmod_hands", false, false), false)
	check.eq(U("", false, false), false)
end)
