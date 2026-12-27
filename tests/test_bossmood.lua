-- core/bossmood.lua (Sephiroth plan Task 19): the feeling extras, pure. How near his end is, what that does to the song and the room, when the black feathers fall, the entrance camera's way.
local check = require("lib.check")
local Mood, U = require("kh2sora.core.bossmood"), require("kh2sora.core.units")
local cm = U.khcm_to_u

check.run("the level: 0 down to 15 % of his HP, 1 from 5 % on, even between; a fight without HP yet: 0", function()
	check.eq(Mood.level(3000, 3000), 0); check.eq(Mood.level(450, 3000), 0); check.near(Mood.level(300, 3000), 0.5, 1e-9); check.eq(Mood.level(150, 3000), 1); check.eq(Mood.level(1, 3000), 1); check.eq(Mood.level(0, 3000), 1, "beaten: his end scene")
	check.eq(Mood.level(0, 0), 0); check.eq(Mood.level(nil, nil), 0)
end)

check.run("it goes over slowly, there and back (heals), and never past the goal; another fight begins at 0", function()
	local st = Mood.new()
	check.eq(Mood.step(st, "a", 0, 10), 0, "the first picture: there at once from nothing")
	check.eq(Mood.step(st, "a", 1, 10), 0); check.near(Mood.step(st, "a", 1, 10 + Mood.SLOW / 2), 0.5, 1e-9); check.eq(Mood.step(st, "a", 1, 30), 1)
	check.near(Mood.step(st, "a", 0.2, 30 + Mood.SLOW / 2), 0.5, 1e-9, "he was healed"); check.near(Mood.step(st, "a", 0.2, 50), 0.2, 1e-9)
	Mood.step(st, "a", 1, 99); check.eq(Mood.step(st, "b", 0, 99.1), 0, "a new fight"); check.eq(Mood.step(st, "b", 0, 5), 0, "a clock that went back")
end)

check.run("the song: 15 % louder at the end than before, and at no moment louder than the player's own volume", function()
	check.near(Mood.song(1) / Mood.song(0), 1.15, 1e-9); check.eq(Mood.song(1), 1)
	for l = 0, 1, 0.05 do check.eq(Mood.song(l) <= 1 and Mood.song(l) > 0.85, true) end
end)

check.run("the room: up to 15 % darker", function() check.eq(Mood.room(0), 1); check.near(Mood.room(0.5), 0.925, 1e-9); check.near(Mood.room(1), 0.85, 1e-9) end)

check.run("the setting: 0 neither, 1 both, 2 the song, 3 the room; anything odd: neither", function()
	for v, want in pairs({ ["0"] = "--", ["1"] = "SR", ["2"] = "S-", ["3"] = "-R", ["1.0"] = "SR", x = "--", ["7"] = "--", [""] = "--" }) do
		local s, r = Mood.choice(v); check.eq((s and "S" or "-") .. (r and "R" or "-"), want, v)
	end
end)

check.run("feathers: once as his start scene begins, once in his end scene; those of the end are well on their way when the picture stands still; who joins late has none", function()
	local m = {}
	check.eq(Mood.feathers(m, 9.9, 10, nil), nil); check.eq(Mood.feathers(m, 10.01, 10, nil), 10); check.eq(Mood.feathers(m, 10.02, 10, nil), nil)
	check.near(Mood.feathers(m, 200, 10, 200), 200 - Mood.AHEAD / 60, 1e-9); check.eq(Mood.feathers(m, 200.1, 10, 200), nil)
	check.eq(Mood.feathers(m, 300, 300, nil), 300, "the next fight of the same one")
	check.eq(Mood.feathers({}, 15, 10, nil), nil, "5 s after the start"); check.eq(Mood.feathers({}, 15, 10, 12), nil); check.eq(Mood.feathers({}, 15, 0, nil), nil, "no start scene: a watcher")
	check.eq(Mood.feathers({}, 15, 0, { t0 = 15 }), nil, "he has won: no end scene of his")
end)

-- a made-up stance: he looks along +x, the hilt by his head, the blade down to one side and forward
local P = { hilt = { x = cm(40), y = cm(-25), z = cm(190) }, tip = { x = cm(140), y = cm(300), z = cm(50) }, face = { x = cm(14), y = 0, z = cm(190) }, front = { x = 1, y = 0 } }
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end
local function off_blade(e) -- how far from the blade's line
	local d = { x = P.tip.x - P.hilt.x, y = P.tip.y - P.hilt.y, z = P.tip.z - P.hilt.z }
	local n = d.x ^ 2 + d.y ^ 2 + d.z ^ 2
	local k = math.max(0, math.min(1, ((e.x - P.hilt.x) * d.x + (e.y - P.hilt.y) * d.y + (e.z - P.hilt.z) * d.z) / n))
	return dist(e, { x = P.hilt.x + d.x * k, y = P.hilt.y + d.y * k, z = P.hilt.z + d.z * k })
end

check.run("the entrance: from the sword's point, looking up along it to the hilt, on to his face from the front; never through the blade, no jump", function()
	local e, l = Mood.entrance(0, P)
	check.eq(dist(e, P.tip) < cm(40), true, "by the point"); check.near(dist(l, P.hilt), 0, 1e-9)
	local last = e
	for f = 0, 1, 1 / 240 do
		e, l = Mood.entrance(f, P)
		check.eq(off_blade(e) > cm(20), true, "off the blade at " .. f); check.eq(dist(e, last) < cm(6), true, "no jump at " .. f); check.eq(dist(e, l) > cm(60), true); check.eq(e.z >= last.z - 1e-6 or f > 0.6, true, "upwards")
		last = e
	end
	check.near(dist(l, P.face), 0, 1e-9); check.near(e.x - P.face.x, cm(Mood.FACE), 1e-6, "before him"); check.near(e.y, P.face.y, 1e-6)
	local a = Mood.entrance(Mood.REST, P); check.near(dist(a, e), 0, 1e-9, "it rests on his face to the end")
end)

check.run("only a boss with a row has any of it: Roxas and Axel stay as they are", function()
	local G = require("kh2sora.core.bossgen")
	check.eq(G.FEELING.roxas, nil); check.eq(G.FEELING.axel, nil)
	local r = G.FEELING.sephiroth; check.eq(r.feathers, 1); check.eq(r.sword, "b382"); check.eq(r.reach, 368); check.eq(r.face, "b230")
end)
