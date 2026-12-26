-- core/townload.lua: the rules of a town of many areas (doors draft 2026-12-24). All places made up, nothing of KH2.
local check = require("lib.check")
local Load = require("kh2sora.core.townload")

-- four squares in a row, 1000 u wide, 4000 u apart: a - b - c - d. Each way in lies at its side's middle
local function area(n, x, o)
	o = o or {}
	local t = { entries = o.entries or {}, exits = o.exits or {} }
	return { n = n, key = "tt0" .. n, nums = { n }, at = { x, 0, 0 }, lo = { x - 500, -500, 0 }, hi = { x + 500, 500, 300 }, t = not o.blank and t or nil }
end
-- exits: { to, x, y, z, yaw, across, along, up } ; yaw 90: the way out goes along x
local function east(to) return { to, 480, 0, 60, 90, 80, 30, 60 } end
local function west(to) return { to, -480, 0, 60, 270, 80, 30, 60 } end
local function row()
	return Load.world({
		area(1, 0, { exits = { east(2), { 9, 0, 480, 60, 0, 80, 30, 60 } }, entries = { { 0, 380, 0, 0, 180 } } }),
		area(2, 4000, { exits = { west(1), east(3) }, entries = { { 0, 380, 0, 0, 180 }, { 1, -380, 0, 0, 0 } } }),
		area(3, 8000, { exits = { west(2), east(4) }, entries = { { 0, 380, 0, 0, 180 }, { 1, -380, 0, 0, 0 } } }),
		area(4, 12000, { exits = { west(3) }, entries = { { 1, -380, 0, 0, 0 } } }),
	})
end
local function list(t) return table.concat(t, " ") end

check.run("the doors: an exit leads to the area with its number, one arrives by the entry beside the way back; one to an area that does not stand leads nowhere", function()
	local w = row()
	check.eq(#w.list, 4) check.eq(w.keys.tt03, true)
	local d = Load.door(w, 1, 480, 0, 0)
	check.eq(d.to, 2) check.eq(d.at[1], 4000 - 380) check.eq(d.at[2], 0) check.eq(d.yaw, 0)
	check.eq(Load.door(w, 2, 4480, 0, 0).to, 3) check.eq(Load.door(w, 2, 3520, 0, 0).to, 1)
	check.eq(Load.door(w, 1, 0, 480, 0), nil, "area 9 does not stand")
	-- the box: 30 along the way, 80 across, by the feet
	check.eq(Load.door(w, 1, 440, 0, 0), nil) check.eq(Load.door(w, 1, 455, 75, 0) ~= nil, true) check.eq(Load.door(w, 1, 480, 90, 0), nil)
	check.eq(Load.door(w, 1, 480, 0, 200), nil) check.eq(Load.door(w, 1, 480, 0, -4) ~= nil, true, "the map's plain floor lies 4 u under it")
end)

check.run("an exit names the entry one comes in by: that one, the first of its number (KH2's own Sora), not the nearest; two doors between two areas do not change places", function()
	local function out(y, door) return { 2, 480, y, 60, 90, 80, 30, 60, door } end
	local function back(y, door) return { 1, -480, y, 60, 270, 80, 30, 60, door } end
	-- (door 0 and 1 lie crosswise in the other area's file; the party stands nearer to the door than Sora)
	local w = Load.world({ area(1, 0, { exits = { out(-200, 1), out(200, 0) }, entries = { { 1, 300, -200, 0, 180 }, { 0, 300, 200, 0, 180 } } }),
		area(2, 4000, { exits = { back(200, 1), back(-200, 0) }, entries = { { 0, -300, -200, 0, 0 }, { 0, -380, -240, 0, 5 }, { 1, -300, 200, 0, 0 }, { 1, -380, 240, 0, 5 } } }) })
	local d = Load.door(w, 1, 480, -200, 0) check.eq(d.at[1], 3700) check.eq(d.at[2], 200) check.eq(d.yaw, 0)
	d = Load.door(w, 1, 480, 200, 0) check.eq(d.at[1], 3700) check.eq(d.at[2], -200)
	d = Load.door(w, 2, 3520, 200, 0) check.eq(d.at[1], 300) check.eq(d.at[2], -200)
	-- an entry that is not there (a table that names nonsense): beside the way back, as an older table that names none
	w = Load.world({ area(1, 0, { exits = { out(0, 7) } }), area(2, 4000, { exits = { back(0, 0) }, entries = { { 0, 0, 0, 0, 0 }, { 1, -380, 0, 0, 0 } } }) })
	check.eq(Load.door(w, 1, 480, 0, 0).at[1], 3620)
end)

check.run("a door of ours: only for who presses, a way like any other for the pictures; an area that does not stand has none", function()
	local rows = function(more) local r = { area(1, 0, { entries = { { 0, 0, 0, 0, 0 } } }), area(2, 4000, { entries = { { 0, 0, 0, 0, 0 } } }) } r[#r + 1] = more return r end
	local own = { { from = 1, to = 2, text = "Enter", box = { 400, 0, 36, 90, 22, 18, 36 }, come = { -300, 50, 0, 10 } }, { from = 2, to = 1, text = "Leave", box = { -350, 50, 36, 90, 22, 18, 36 }, come = { 350, 0, 0, 180 } },
		{ from = 1, to = 7, text = "Enter", box = { 0, 0, 36, 90, 22, 18, 36 }, come = { 0, 0, 0, 0 } } }
	local w = Load.world(rows(), own)
	check.eq(Load.door(w, 1, 400, 0, 0), nil, "nobody walks into it")
	local d = Load.door(w, 1, 400, 0, 0, true) check.eq(d.to, 2) check.eq(d.press, "Enter") check.eq(list(d.at), "3700 50 0") check.eq(d.yaw, 10)
	check.eq(Load.door(w, 1, 380, 0, 0, true), nil, "who passes by") check.eq(Load.door(w, 1, 400, 24, 0, true), nil) check.eq(Load.door(w, 1, 0, 0, 0, true), nil, "area 7 does not stand")
	check.eq(Load.door(w, 2, d.at[1], d.at[2], 0, true), nil, "he steps out beside the way back, not into it") check.eq(Load.door(w, 2, 3650, 50, 0, true).to, 1)
	check.eq(w.hops[1][2], 1) check.eq(list(Load.hold(Load.new(), w, 1, 300, 0, 0, 0)), "1 2", "the picture behind it is made ready")
	check.eq(#Load.world(rows())[1].doors, 0)
	check.eq(Load.door(row(), 1, 480, 0, 0, true), nil, "KH2's doors ask for no button")
end)

check.run("in which area something is: its box; in none: the nearest; high over one: that one", function()
	local w = row()
	check.eq(Load.where(w, 0, 0, 10), 1) check.eq(Load.where(w, 4100, 0, 10), 2) check.eq(Load.where(w, 900, 0, 0), 1) check.eq(Load.where(w, 0, 0, 2000), 1) check.eq(Load.where(w, 8000, 0, -900), 3)
	check.eq(Load.where(Load.world({}), 0, 0, 0), nil)
end)

check.run("two boxes in each other: where he was counts; at a passage its middle, whoever asks", function()
	local w = Load.world({ area(1, 0), area(2, 900) })
	check.eq(Load.where(w, 450, 0, 0, 1), 1) check.eq(Load.where(w, 450, 0, 0, 2), 2) check.eq(Load.where(w, 600, 0, 0, 1), 2) check.eq(Load.where(w, 300, 0, 0, 2), 1)
	Load.link(w, 1, 2, function(x) return x > 450 end, function(x) return math.abs(x - 450) < 30 end)
	check.eq(Load.where(w, 440, 0, 0, 2), 1) check.eq(Load.where(w, 460, 0, 0, 1), 2)
	-- what belongs to the area that is not drawn; in the passage both do
	check.eq(Load.unseen(w, 1, 0, 0, 0), false) check.eq(Load.unseen(w, 1, 900, 0, 0), true) check.eq(Load.unseen(w, 1, 470, 0, 0), false) check.eq(Load.unseen(w, 1, 490, 0, 0), true)
	check.eq(Load.unseen(w, 2, 0, 0, 0), true) check.eq(Load.unseen(w, 2, 430, 0, 0), false)
end)

check.run("a passage one walks through: no fade there, and it counts as a door for what is built", function()
	local w = Load.world({ area(1, 0, { exits = { east(2) }, entries = { { 0, 0, 0, 0, 0 } } }), area(2, 900, { exits = { west(1) }, entries = { { 0, 0, 0, 0, 0 } } }) })
	check.eq(Load.door(w, 1, 480, 0, 0) ~= nil, true)
	Load.link(w, 1, 2, function(x) return x > 450 end, function() return false end)
	check.eq(Load.door(w, 1, 480, 0, 0), nil) check.eq(Load.door(w, 2, 420, 0, 0), nil) check.eq(w.hops[1][2], 1)
end)

check.run("how many doors away; an area nobody has a door to is far", function()
	local w = row()
	check.eq(w.hops[1][1], 0) check.eq(w.hops[1][2], 1) check.eq(w.hops[1][4], 3) check.eq(w.hops[4][1], 3)
	w = Load.world({ area(1, 0, { exits = { east(2) } }), area(2, 4000, { blank = true }), area(3, 8000, {}) })
	check.eq(w.hops[2][1], 1, "a door counts both ways, also when this PC has only one side's table") check.eq(w.hops[1][3], math.huge)
end)

check.run("what is held: the camera's area, a neighbour from 1,000 u before its door; gone after 30 s two doors away", function()
	local w, st = row(), Load.new()
	local function hold(cam, x, now, also) local a, b = Load.hold(st, w, cam, x, 0, 60, now, also) return list(a), list(b) end
	check.eq(hold(1, -530, 0), "1", "1,010 u before the door")
	check.eq(hold(1, -510, 1), "1 2")
	check.eq(hold(1, -530, 2), "1 2", "a neighbour stays")
	check.eq(hold(2, 4000, 3), "2 1 3", "both doors are near; its own first")
	local a = hold(3, 8000, 4) check.eq(a, "3 2 4 1", "1 is two doors away now")
	local b, gone = hold(3, 8000, 33.9) check.eq(gone, "")
	b, gone = hold(3, 8000, 34) check.eq(gone, "1") check.eq(b, "3 2 4")
	-- one comes back in time: the count begins anew
	hold(4, 12000, 40) hold(3, 8000, 60) hold(4, 12000, 61) b, gone = hold(4, 12000, 75) check.eq(gone, "") b, gone = hold(4, 12000, 91) check.eq(gone, "2")
	-- where the server sends him is built next, however far it is, and stays
	b, gone = hold(4, 12000, 200, 1) check.eq(b, "4 1 3") b, gone = hold(4, 12000, 300, 1) check.eq(gone, "")
end)

check.run("an area whose ground this PC has not is never held, not even around the camera", function()
	local w, st = Load.world({ area(1, 0, { exits = { east(2) } }), area(2, 4000, { blank = true }) }), Load.new()
	check.eq(list((Load.hold(st, w, 1, 400, 0, 60, 0))), "1") check.eq(list((Load.hold(st, w, 2, 4000, 0, 60, 0))), "1")
end)

check.run("which picture is shown: the camera's area when it is there; flying: the old one so long; after a jump: dark; 3 s at most, then plain colours", function()
	local st = Load.new()
	local function view(n, ready, jumped, now) local a, dark, late = Load.view(st, n, ready, jumped, now) return a .. (dark and " dark" or "") .. (late and " late" or "") end
	check.eq(view(1, false, false, 0), "1", "the first one: as the Sandlot alone, the map's floor until it is there") check.eq(view(1, false, false, 9), "1")
	check.eq(view(1, true, false, 10), "1")
	check.eq(view(2, false, false, 11), "1") check.eq(view(2, true, false, 12), "2")
	check.eq(view(3, false, true, 20), "2 dark") check.eq(view(3, false, false, 22.9), "2 dark") check.eq(view(3, false, false, 23), "3 late") check.eq(view(3, false, false, 30), "3 late") check.eq(view(3, true, false, 31), "3")
	check.eq(view(1, false, false, 40), "3") check.eq(view(1, false, false, 43), "1 late")
	check.eq(view(2, true, true, 50), "2", "there already: no moment of dark")
end)

check.run("the way through a door: out, moved in the dark, back when the picture is there, 3 s at most; ready before that counts from the first dark tick", function()
	local g = Load.go({ to = 2 }, 100)
	check.eq(Load.step(g, 100 + Load.OUT - 0.01, true), nil) check.eq(Load.step(g, 100 + Load.OUT, true), "move")
	local t = 100 + Load.OUT
	check.eq(Load.step(g, t + 1, false), nil) check.eq(Load.step(g, t + 1.5, true), "in") check.eq(g.late, false)
	check.eq(Load.step(g, t + 1.5 + Load.IN - 0.01, true), nil) check.eq(Load.step(g, t + 1.5 + Load.IN, true), "end")
	g = Load.go({ to = 2 }, 0) Load.step(g, Load.OUT, false) check.eq(Load.step(g, Load.OUT + Load.MOST - 0.01, false), nil) check.eq(Load.step(g, Load.OUT + Load.MOST, false), "in") check.eq(g.late, true)
end)

check.run("how dark the screen is: out and in take their time, a jump is dark at once", function()
	check.near(Load.veil(0, true, false, Load.OUT / 2), 0.5, 1e-9) check.eq(Load.veil(0.9, true, false, 1), 1) check.eq(Load.veil(0, true, true, 0), 1)
	check.near(Load.veil(1, false, false, Load.IN / 4), 0.75, 1e-9) check.eq(Load.veil(0.1, false, false, 1), 0)
end)

check.run("a picture that is built anew: dark by the server's word, or at once when the old one is gone; MOST s at most, for each change anew", function()
	local f = {}
	local function at(now, key, how, here) local a, b, c = Load.fade(f, now, key, how, here) return (a and "dark" or "light") .. (b and " once" or "") .. (c and " late" or "") end
	check.eq(at(0, nil, nil), "light") check.eq(at(1, "a", "comes"), "dark once", "the first one") check.eq(at(2, "a", "comes"), "dark once") check.eq(at(3, "a", "there"), "light")
	Load.call(f, "b", 10) check.eq(at(10, "a", "there"), "dark") check.eq(at(10.6, nil, nil), "dark", "between two grounds") check.eq(at(10.7, "b", "comes"), "dark once") check.eq(at(11, "b", "there"), "light")
	Load.call(f, "a", 20) Load.call(f, nil, 20.2) check.eq(at(20.2, "b", "there"), "light", "taken back")
	Load.call(f, "a", 30) check.eq(at(30, "b", "there"), "dark") check.eq(at(30 + Load.OUT + Load.MOST, "b", "there"), "light", "it never came") check.eq(at(40, "a", "comes"), "dark once", "and then it does")
	check.eq(at(40 + Load.MOST, "a", "comes"), "light late") check.eq(at(50, "a", "comes"), "light late", "it does not get dark again") check.eq(at(51, "a", "there"), "light")
	Load.call(f, "b", 60) at(60, "a", "there") check.eq(at(60.6, "b", "comes"), "dark once") check.eq(at(60 + Load.OUT + Load.MOST, "b", "comes"), "light late", "one count for the whole change")
	at(70, "b", "there") Load.call(f, "a", 80) at(80, "b", "there") at(80.6, "a", "comes") Load.call(f, "b", 83) check.eq(at(83, "a", "comes"), "dark once") check.eq(at(83.6, "b", "comes"), "dark once") check.eq(at(83.4 + Load.MOST, "b", "comes"), "dark once", "the second change has its own")
	f = {} Load.call(f, "b", 0) check.eq(at(0, "a", nil), "light", "without a picture there is nothing to hide") check.eq(at(0.1, "a", "there", false), "light", "another area is in front of him") check.eq(at(0.2, "a", "there"), "dark") check.eq(at(0.6, "b", nil), "light", "his PC has not that ground: the sign")
	check.eq(Load.LEAD > Load.OUT, true, "the ground waits until it is dark")
end)

check.run("a ray asks only areas its way touches", function()
	local p = row()[2]
	check.eq(Load.touches(p, 0, 0, 50, 9000, 0, 50), true) check.eq(Load.touches(p, 0, 0, 50, 3000, 0, 50), false) check.eq(Load.touches(p, 0, 900, 50, 9000, 900, 50), false)
	check.eq(Load.touches(p, 4000, 0, 900, 4000, 0, -900), true) check.eq(Load.touches(p, 4000, 0, 50, 4000, 0, 50), true) check.eq(Load.touches(p, 4000, 0, 900, 4000, 0, 800), false)
end)

check.run("the walls at the ways out: open, closed for all, closed for him alone", function()
	local w = Load.world({ area(1, 0, { exits = { east(2), west(3), { 9, 0, 480, 60, 0, 80, 30, 60 } } }), area(2, 4000), area(3, 8000, { blank = true }) })
	local function wall(x, y) return { "x", x, y - 50, 0, x, y + 50, 0, x, y, 100 } end
	local a, b, c, g = wall(490, 0), wall(-490, 0), { "x", -50, 490, 0, 50, 490, 0, 0, 490, 100 }, { "g", 0, 0, 0, 9, 0, 0, 0, 9, 0 }
	local shut, his = Load.shut(w, 1, { a, b, c, g })
	check.eq(#shut, 1) check.eq(shut[1], c) check.eq(#his, 1) check.eq(his[1], b)
end)

check.run("a way out with no wall of its own in the box (a train's door in the platform's long wall): the box's middle stands for it, so that somebody reads why it is shut", function()
	local w = Load.world({ area(1, 100, { exits = { { 9, 300, 0, 60, 90, 80, 30, 60 }, east(2), west(3) } }), area(2, 4000), area(3, 8000, { blank = true }) })
	local shut, his = Load.shut(w, 1, { { "w", 490, -50, 0, 490, 50, 0, 490, 0, 100 } })
	check.eq(#shut, 1) check.eq(#his, 1)
	local lo, hi = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }
	check.eq(shut[1][1], "x") check.eq(#shut[1], 13)
	for i = 2, 13 do local a = (i - 2) % 3 + 1 lo[a], hi[a] = math.min(lo[a], shut[1][i]), math.max(hi[a], shut[1][i]) end
	for a, v in ipairs({ { 300, 300 }, { -80, 80 }, { 0, 120 } }) do check.near(lo[a], v[1], 1e-6) check.near(hi[a], v[2], 1e-6) end
	check.near(his[1][2], -480, 1e-6)
	-- two that lie in one place (the Sandlot's two days) are one
	w = Load.world({ area(1, 0, { exits = { { 8, 480, 0, 60, 90, 80, 30, 60 }, { 9, 480, 0, 60, 90, 80, 30, 60 } } }) }) check.eq(#Load.shut(w, 1, {}), 1)
end)

check.run("a box in the server's words and back; nonsense is nothing", function()
	local s = Load.words({ 10, 0, 5 }, { -500.4, -500, 0.2 }, { 500.6, 500, 300 })
	check.eq(s, "-491 -500 5 511 500 305")
	local lo, hi = Load.box(s) check.eq(lo[1], -491) check.eq(hi[3], 305)
	for _, bad in ipairs({ "", "1 2 3", "a b c d e f", "1 2 3 4 5 x" }) do check.eq(Load.box(bad), nil, bad) end
end)

check.run("nothing is made anew each tick: the questions of a player, a picture, a thing", function()
	local w, st = row(), Load.new()
	Load.hold(st, w, 2, 4000, 0, 60, 0)
	collectgarbage() collectgarbage("stop")
	local k = collectgarbage("count")
	for i = 1, 2000 do Load.where(w, i, 0, 0, 1) Load.unseen(w, 1, i, 0, 0) Load.door(w, 1, 0, i, 0) Load.hold(st, w, 2, 4000, 0, 60, 1) end
	local grown = collectgarbage("count") - k
	collectgarbage("restart")
	check.eq(grown < 64, true, grown .. " KB") -- (LuaJIT's own traces)
end)

check.run("the area behind a passage is built earlier than it is drawn: one sees it from afar", function()
	local function row(n, x, to, ex) return { n = n, key = "k" .. n, nums = { n }, at = { x, 0, 0 }, lo = { x - 2000, -500, -100 }, hi = { x + 2000, 500, 300 }, t = { entries = { { 0, 0, 0, 0, 0 } }, exits = { { to, ex, 0, 0, 90, 50, 10, 50 } } } } end
	for _, walk in ipairs({ false, true }) do
		local w = Load.world({ row(1, 0, 2, 1900), row(2, 4000, 1, -1900) })
		if walk then Load.link(w, 1, 2, function(x) return x > 2000 end, function() return false end) end
		local function n(x) return #Load.hold(Load.new(), w, 1, x, 0, 0, 0) end
		check.eq(n(1900 - Load.NEAR), 2) check.eq(n(1900 - Load.NEAR - 50), walk and 2 or 1) check.eq(n(1900 - Load.EARLY), walk and 2 or 1) check.eq(n(1900 - Load.EARLY - 5), 1)
	end
	check.eq(Load.EARLY >= 1500, true)
end)
