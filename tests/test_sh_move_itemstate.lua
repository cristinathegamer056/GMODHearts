-- KH2Sora.ItemStateOf (sh_move.lua): the Items row asks it every drawn frame, so it makes no garbage, and it must still give exactly
-- what Loco.item_state gives for the whole networked state, in every mode and around every free frame.
local check = require("lib.check")
local H = require("lib.move_harness")
local Loco = require("kh2sora.core.loco")
local Pack = require("kh2sora.core.loco_pack")

check.run("test_sh_move_itemstate", function()
	local r = H.realm({ server = false })
	local p, of = r.ply, r.env.KH2Sora.ItemStateOf
	local n, seen = 0, {}
	for id = 0, 60 do
		if id > 0 and not Pack.mode_name(id) then break end
		for gfr = 0, 70 do
			for v = 0, 9 do
				local takeoff, air, lock, form = v == 1 and 2 or 0, v == 2, v == 3 and 4 or 0, v > 3 and v - 3 or 0
				p:SetMode(id); p:SetModeGFR(gfr); p:SetKS_takeoff(takeoff); p:SetKS_roll_air(air); p:SetKS_cmd_lock(lock); p:SetKS_form(form)
				local g0, b0 = Loco.item_state(Pack.unpack({ mode = id, gfr = gfr, takeoff = takeoff, roll_air = air, cmd_lock = lock, form = form }))
				local g, b = of(p)
				if g ~= g0 or b ~= b0 then error(string.format("mode %s gfr %d v%d: %s %s, not %s %s", tostring(Pack.mode_name(id)), gfr, v, tostring(g), tostring(b), tostring(g0), tostring(b0))) end
				n = n + 1; seen[tostring(g) .. tostring(b)] = true
			end
		end
	end
	check.eq(n >= 22 * 710, true, "every mode"); check.eq(seen.truefalse and seen.truetrue and seen.falsetrue, true, "all answers met")
	collectgarbage(); collectgarbage("stop")
	local k0 = collectgarbage("count")
	for _ = 1, 1000 do of(p) end
	local kb = (collectgarbage("count") - k0) / 1000; collectgarbage("restart")
	check.eq(kb < 0.02, true, string.format("%.3f KB a call", kb))
end)
