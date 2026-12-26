-- core/townfx.lua: a round of drops without a seam, broken tables, the sun's light in the lens
local check = require("lib.check")
local Fx = require("kh2sora.core.townfx")

local function key(step, x, a) return { step, x, 0, 0, -1, 1, 1, 1, -1, -1, 0, 0, 1, 1, 255, 255, 255, a } end
local function round(len, ...) -- { born, { step, x, a }, .. }
	local l = { len = len, drops = {}, tris = {} }
	for _, d in ipairs({ ... }) do
		l.drops[#l.drops + 1], l.drops[#l.drops + 2] = d[1], #d - 1
		for i = 2, #d do for _, n in ipairs(key(unpack(d[i]))) do l.tris[#l.tris + 1] = n end end
	end
	return l
end
local function at(o, step)
	local out = {}
	Fx.each(o, step, function(_, x, _, _, _, _, _, a) out[#out + 1] = ("%g:%g"):format(x, a) end)
	return table.concat(out, " ")
end

check.run("a drop lives from its birth on, straight lines between its keys, and on through the round's end", function()
	local o = Fx.round(round(10, { 7, { 0, 0, 0 }, { 2, 20, 200 }, { 4, 100, 0 } }))
	check.eq(at(o, 6), "") check.eq(at(o, 7), "0:0") check.eq(at(o, 8), "10:100") check.eq(at(o, 8.5), "15:150") check.eq(at(o, 9), "20:200")
	check.eq(at(o, 10), "60:100") check.eq(at(o, 11), "100:0") check.eq(at(o, 11.9), "100:0", "its last step is whole") check.eq(at(o, 12), "")
	check.eq(at(o, 17), "0:0") check.eq(at(o, 1e6 + 9), "20:200") check.eq(at(o, 8), "10:100", "time may also go back")
end)

check.run("a life as long as the round: always there, and no jump but its own", function()
	local o = Fx.round(round(8, { 3, { 0, 0, 0 }, { 7, 70, 0 } }, { 0, { 0, 5, 9 } }))
	for s = 0, 40, 0.25 do check.eq(#at(o, s) > 0, true) end
	check.eq(at(o, 8), "50:0 5:9") check.eq(at(o, 9), "60:0")
end)

check.run("what is broken is said, never drawn", function()
	local good = round(8, { 3, { 0, 0, 0 }, { 5, 70, 0 } })
	check.eq(Fx.round(good) ~= nil, true)
	local function bad(f) local l = round(8, { 3, { 0, 0, 0 }, { 5, 70, 0 } }) f(l) local o, why = Fx.round(l) check.eq(o, nil) check.eq(type(why), "string") end
	bad(function(l) l.tris = nil end) bad(function(l) l.drops = nil end) bad(function(l) l.len = 0 end) bad(function(l) l.len = 5 end) bad(function(l) l.drops[1] = 8 end)
	bad(function(l) l.drops[2] = 3 end) bad(function(l) l.drops[2] = 1 end) bad(function(l) l.tris[4] = "x" end) bad(function(l) l.tris[5] = 0 / 0 end) bad(function(l) l.tris[19] = 0 end)
	bad(function(l) l.drops[3] = 1 end) bad(function(l) l.drops = {} end)
end)

check.run("KH2's steps, or smooth", function() check.eq(Fx.step(2.05, false), 61) check.near(Fx.step(2.05, true), 61.5, 1e-9) check.eq(Fx.step(0.1, false), 3) end)

check.run("the light in the lens: weaker beside the view's middle and far away, wider and lower as KH2's", function()
	local far, wide = 1000, 800
	local s, w, h = Fx.lens(400, 1, far, wide) check.near(s, 0.6, 1e-9) check.eq(w, 1) check.eq(h, 1)
	s, w, h = Fx.lens(400, 0.8, far, wide) -- 240 beside the middle
	check.near(s, (1 - 0.2 / 0.6) * 0.6 * 0.7, 1e-9) check.near(w, 1.3, 1e-9) check.near(h, 0.7, 1e-9)
	check.eq(Fx.lens(400, -1, far, wide), 0) check.eq(Fx.lens(400, 0.39, far, wide), 0) check.eq(Fx.lens(1000, 1, far, wide), 0) check.eq(Fx.lens(900, 0.45, far, wide), 0)
end)

check.run("shapes that face the eye: what is right, up and away for the view, for an upright one, and turned round", function()
	-- looks along +x: right is -y
	local m = { Fx.basis("eye", 0, 1, 0, 0, 0, -1, 0, 0, 0, 1) }
	check.eq(table.concat(m, " "), "0 0 1 -1 0 0 0 1 0", "columns: right, up, away")
	m = { Fx.basis("eye", math.pi / 2, 1, 0, 0, 0, -1, 0, 0, 0, 1) }
	check.near(m[7], 1, 1e-9, "a quarter counterclockwise: what was right is up") check.near(m[4], 0, 1e-9) check.near(m[5], 1, 1e-9, "what was up is left")
	local s = math.sqrt(0.5)
	m = { Fx.basis("up", 0, s, 0, -s, 0, -1, 0, s, 0, s) } -- looks down by 45 degrees
	check.near(m[4], -1, 1e-9) check.near(m[8], 1, 1e-9, "it stands upright") check.near(m[2], 0, 1e-9) check.near(m[3], 1, 1e-9) check.near(m[9], 0, 1e-9)
	m = { Fx.basis("up", 0, 0, 0, -1, 0, -1, 0, 1, 0, 0) } -- straight down
	check.near(m[4], -1, 1e-9, "the view's own right then") check.near(m[8], 1, 1e-9)
	check.eq(table.concat({ Fx.basis("still", 0) }, " "), "1 0 0 0 1 0 0 0 1")
end)
check.run("a face's table: whole, or why not", function()
	local function face() local t = {} for i = 1, 27 do t[i] = i end return { mat = "m", how = "sub", face = "eye", at = { 1, 2, 3 }, turn = 0.1, u = 0, v = 0.5, tris = t } end
	check.eq(Fx.face(face()), nil) local s = face() s.face, s.at, s.turn, s.u, s.v = "still", nil, nil, nil, nil check.eq(Fx.face(s), nil)
	for _, f in ipairs({ function(l) l.how = "solid" end, function(l) l.face = "x" end, function(l) l.at = nil end, function(l) l.at[2] = 0 / 0 end, function(l) l.turn = "x" end, function(l) l.v = nil end,
		function(l) l.tris = {} end, function(l) l.tris[28] = 1 end, function(l) l.tris[4] = 0 / 0 end, function(l) l.tris[4] = "x" end }) do
		local l = face() f(l) check.eq(type(Fx.face(l)), "string")
	end
end)
