-- Tests for core/wephide.lua: GMod's world model of Sora's active weapon stays hidden (our notes "weapon drawn after
-- a switch"). Player:DrawWorldModel(false) only sets EF_NODRAW on the weapon out at that moment and the next weapon's
-- Deploy clears it (measured s6 on g2), so the hide must be re-applied per weapon, not only when Sora starts.
local check = require("lib.check")
local WH = require("kh2sora.core.wephide")

check.run("become: the active weapon is hidden once", function()
	local st = {}
	check.eq(WH.step(st, true, 10, true), "hide")
	check.eq(WH.step(st, true, 10, false), nil)
	check.eq(WH.step(st, true, 10, false), nil)
end)

check.run("switch / pickup: the new weapon is hidden too", function()
	local st = {}
	WH.step(st, true, 10, true)
	check.eq(WH.step(st, true, 11, true), "hide")     -- crowbar
	check.eq(WH.step(st, true, 11, false), nil)
	check.eq(WH.step(st, true, 12, true), "hide")     -- pistol
	check.eq(WH.step(st, true, 10, true), "hide")     -- back to the first weapon: its Deploy cleared the flag again
end)

check.run("same weapon drawn again (re-deploy, respawn, engine reset): hidden again", function()
	local st = {}
	WH.step(st, true, 10, true)
	check.eq(WH.step(st, true, 10, true), "hide")
end)

check.run("no weapon: nothing to do, then a weapon given: hidden", function()
	local st = {}
	check.eq(WH.step(st, true, nil, false), nil)
	check.eq(WH.step(st, true, 20, true), "hide")
end)

check.run("not Sora any more: shown once (only if we hid something), then left alone", function()
	local st = {}
	check.eq(WH.step(st, false, 10, true), nil)       -- never hidden: GMod's own state is untouched
	WH.step(st, true, 10, true)
	check.eq(WH.step(st, false, 10, false), "show")
	check.eq(WH.step(st, false, 10, true), nil)
	check.eq(WH.step(st, false, 11, false), nil)      -- a holstered weapon's own nodraw is GMod's business
	check.eq(WH.step(st, true, 11, true), "hide")     -- become again
end)
