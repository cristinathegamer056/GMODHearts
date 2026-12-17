-- Tests for core/guardclang.lua (sndfix2): the Guard clang fallback in cl_sound.lua (plays the Guard spark's own sound
-- sys11 only when cl_fx.lua will not) and the reworded Reflect sound log line. Made-up keys only.
local check = require("lib.check")
local GuardClang = require("kh2sora.core.guardclang")

check.run("guardclang_elem_is_the_guard_spark", function()
	check.eq(GuardClang.ELEM, "sys11")
end)

check.run("guardclang_fires_only_when_cl_fx_will_not", function()
	-- feature on, cl_fx will not play the spark: a rise fires
	local fire, keep = GuardClang.step(3, 4, false, true, false)
	check.eq(fire, true, "rise, fx silent")
	check.eq(keep, 4)
	-- cl_fx plays it: never twice
	fire, keep = GuardClang.step(3, 4, false, true, true)
	check.eq(fire, false, "rise, fx plays it")
	check.eq(keep, 4, "the value is still kept: a later fx-off rise is not a burst")
	-- feature off: silent (exactly main), value kept
	fire, keep = GuardClang.step(3, 4, false, false, false)
	check.eq(fire, false, "feature 0")
	check.eq(keep, 4)
end)

check.run("guardclang_first_sight_and_dormant_never_fire", function()
	local fire, keep = GuardClang.step(nil, 9, false, true, false)
	check.eq(fire, false, "first sight")
	check.eq(keep, 9)
	fire, keep = GuardClang.step(3, 9, true, true, false)
	check.eq(fire, false, "dormant")
	check.eq(keep, nil, "dormant: the next sight is a first sight")
	fire = GuardClang.step(4, 4, false, true, false)
	check.eq(fire, false, "no rise")
end)

check.run("guardclang_reflect_line_reports_the_sys11_key", function()
	check.eq(GuardClang.reflect_line({ effects = { sys11 = "se/se000.win32.scd#1" }, motions = { reflect = {} } }),
		"SOUND reflect = guard spark sys11 key=se/se000.win32.scd#1")
	check.eq(GuardClang.reflect_line({ effects = {}, motions = { reflect = {} } }),
		"SOUND reflect = guard spark sys11 key=none")
	check.eq(GuardClang.reflect_line({ motions = {} }),
		"SOUND reflect = guard spark sys11 key=none (motion reflect not in this build: rebuild with Convert-Sora)")
end)
