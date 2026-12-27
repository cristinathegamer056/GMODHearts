-- D-DF-21: Valor Form's condition moves (Square) from his own rows, no ability asked: EXE; DATA ptya pointer 2
local check = require("lib.check")
local Sora = require("lib.form_square")
local function swing(gfr) return Sora.new(1):attack():to(gfr) end
local function plays(o) return (o.s.mode == "attack" or o.s.mode == "airattack") and o.s.atk or o.s.mode end

check.run("valor_square_ground: in the window after a swing that hit = Id 12, B304; a plain swing of the combo", function()
	local o = swing(38); check.eq(plays(o), "a300"); o:square()
	check.eq(plays(o), "a304"); check.eq(o.s.ev.pick, 11, "row Id 12, not the finisher's 3"); check.eq(o.s.d74, 2); check.eq(o.s.d75, 1); check.eq(o.s.ev.cabil, nil)
	o:to(80):attack(); check.eq(plays(o), "a304", "one finisher step a combo: nothing follows in its window"); o:to(110); for _ = 1, 3 do o:step() end; check.eq(o.s.mode, "idle")
end)
check.run("valor_square_refused: too early, after a miss, and at the finisher's turn", function()
	check.eq(plays(swing(30):square()), "a300")
	for _, l in ipairs({ false, Sora.master }) do
		local o = Sora.new(1); o.opt = { connected = false, form_limits = l and { [1] = l } or nil }
		check.eq(plays(o:attack():to(40):square()), "a300", "Combo Master is not asked here")
	end
	local o = swing(38); o.s.d74 = 4; check.eq(plays(o:square()), "a300", "Combo Plus: 4 swings, then the finisher is due")
	o = swing(38); o.s.d74 = 3; check.eq(plays(o:square()), "a304")
end)
check.run("valor_square_air: Id 38, B332, in the window of an air swing", function()
	local o = Sora.new(1):jump(); o:attack(); check.eq(plays(o), "a330"); o:to(26):square()
	check.eq(plays(o), "a332"); check.eq(o.s.mode, "airattack"); check.eq(o.s.ev.pick, 12); check.eq(o.s.d74, 2)
end)
check.run("valor_square_blow: Id 40, B331, from the recovery's time on; jump asks the recovery first; a new combo; no Keyblade out: nothing", function()
	check.eq(plays(Sora.new(1):blow(12):square()), "blow", "before GFR 16")
	local o = Sora.new(1):blow(18):square(); check.eq(plays(o), "a331"); check.eq(o.s.mode, "airattack"); check.eq(o.s.ev.pick, 13); check.eq(o.s.d74, 1); check.eq(o.s.adodge_ok, false)
	check.eq(o.s.arc.h, 100, "no target: ptya Jump")
	check.eq(plays(Sora.new(1):blow(18):square({ jump_pressed = true, aerialrec = true })), "airrecover")
	check.eq(plays(Sora.new(1):blow(18):square({ combo_ctx = "none" })), "blow")
end)
check.run("valor_square_standing: his own Square (B330) as before", function()
	local o = Sora.new(1):step():square(); check.eq(plays(o), "a330"); check.eq(o.s.ev.pick, 14)
end)
check.run("valor_square_wall: B304 out of the wall rebound from GFR 16 on, a miss or not; nothing out of the one in the air", function()
	local function at(g) local o = Sora.new(1); o:attack({ connected = false }):to(12, { connected = false }):wall(g - 2); return o:square({ connected = "none" }) end
	check.eq(at(14).s.mode, "wall"); local o = at(16); check.eq(plays(o), "a304"); check.eq(o.s.d74, 1); check.eq(plays(at(44)), "a304")
	o = Sora.new(1):jump(); o:attack():wall(20); check.eq(o.s.mode, "airwall"); check.eq(o:square({ connected = "none" }).s.mode, "airwall")
end)
