-- D-WF-16: Wisdom Form's one condition move (Square in a blow) from his own rows: EXE; DATA ptya pointer 3 Id 40 = C330, no Id 12 / 38
local check = require("lib.check")
local Sora = require("lib.form_square")
check.run("wisdom_square_blow: C330 out of a blow, shots and all, from the recovery's time on", function()
	check.eq(Sora.new(2):blow(12):square().s.mode, "blow", "before GFR 16")
	local o = Sora.new(2):blow(18):square(); check.eq(o.s.mode, "airattack"); check.eq(o.s.atk, "a330"); check.eq(o.s.ev.pick, 4, "row Id 40, not the air default's 3")
	check.eq(o.s.arc.h, 14); check.eq(o.s.d74, 1)
	local aim = { dx = 0, dz = 300, dy = 80, dist = 300, radius = 20 }
	o = Sora.new(2):blow(18):square({ combo_ctx = { targets = {}, aim = aim } }); check.eq(o.s.arc.h, 80, "up to a target within 14..114")
end)
check.run("wisdom_square_combo: he has no row for Square in a combo", function()
	local o = Sora.new(2):attack():to(40):square(); check.eq(o.s.atk, "a300"); check.eq(o.s.d74, 1)
end)
