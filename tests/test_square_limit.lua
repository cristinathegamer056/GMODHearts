-- D-LIM-22: Limit Form's condition moves from his own rows: EXE (Id 12 = K322, his Guard), EXE (Id 39 = K303 out of a Reflect);
-- DATA ptya pointer 66, both Ability 0
local check = require("lib.check")
local Sora = require("lib.form_square")
check.run("limit_square_combo: Square in the window after a swing that hit = the Guard, also with the stick moved", function()
	for _, stick in ipairs({ false, true }) do
		local o = Sora.new(3):attack():to(24); check.eq(o.s.atk, "a300")
		o:square({ stick = stick and { x = 0, y = 1 } or nil, roll_level = 3 })
		check.eq(o.s.mode, "guard"); check.eq(o.s.gfr, 0); check.eq(o.s.atk, nil); check.eq(o.s.ev.guard_start, true)
		o:step({ block = { seq = 1, dir = { x = 0, y = -1 } } }); check.eq(o.s.mode, "reflect", "it blocks as any Guard")
	end
end)
check.run("limit_square_refused: early, after a miss, a finisher due, the Guard switched off on this server", function()
	local function at(g, t, d74) local o = Sora.new(3); o.opt = t or {}; o:attack():to(g); o.s.d74 = d74 or o.s.d74; return o:square().s.mode end
	check.eq(at(20), "attack"); check.eq(at(24, { connected = false }), "attack"); check.eq(at(24, nil, 3), "attack"); check.eq(at(24, { guard_on = false }), "attack"); check.eq(at(24, nil, 2), "guard")
end)
check.run("limit_reflect_attack: Attack in the free part of a Reflect = Id 39, K303", function()
	for _, g in ipairs({ 36, 40, 60 }) do
		local o = Sora.new(3):step():square(); check.eq(o.s.mode, "guard")
		o:step({ block = { seq = 1, dir = { x = 0, y = -1 } } }); check.eq(o.s.mode, "reflect"); o:to(g):attack({ connected = false })
		if g == 36 then check.eq(o.s.mode, "reflect", "not before GFR 40") else
			check.eq(o.s.atk, "a303"); check.eq(o.s.ev.pick, 15); check.eq(o.s.d74, 1); check.eq(o.s.d75, 1); check.eq(o.s.ev.cabil, nil)
		end
	end
end)
check.run("limit_square_wall: the Guard out of the wall rebound from GFR 16 on", function()
	local function at(g, t) local o = Sora.new(3); o:attack():to(12):wall(g - 2); local k = { connected = "none", stick = { x = 0, y = 1 } }; for a, b in pairs(t or {}) do k[a] = b end; return o:square(k) end
	check.eq(at(14).s.mode, "wall"); local o = at(16); check.eq(o.s.mode, "guard"); check.eq(o.s.gfr, 0); check.eq(o.s.push.v, 0); check.eq(at(16, { guard_on = false }).s.mode, "wall")
end)
