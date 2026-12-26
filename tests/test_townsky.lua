-- core/townsky.lua: a figure's colour by the ground, and the haze's numbers. A made-up square, nothing of KH2.
local check = require("lib.check")
local Sky = require("kh2sora.core.townsky")

local function flat(c, x0, y0, x1, y1, z) return { c, x0, y0, z, x1, y0, z, x1, y1, z, x0, y1, z } end -- seen from above: counterclockwise
local SQUARE = { flat(1, 0, 0, 100, 100, -4), flat(4, 20, 20, 40, 40, 18), flat(7, 0, 0, 100, 100, 300), { 2, -100, 0, -4, 0, 0, -4, 0, 100, -4 } }
local LIGHT = {}
for i = 0, 15 do LIGHT[i + 1] = { 100 + i, 90, 80, 60 } end

check.run("the face under his feet, the nearest one below", function()
	local f = Sky.faces(SQUARE)
	check.eq(Sky.number(f, 50, 50, 0), 1) check.eq(Sky.number(f, 30, 30, 18), 4, "on the bench") check.eq(Sky.number(f, 30, 30, 0), 1, "below it")
	check.eq(Sky.number(f, 30, 30, 90), 4, "in a jump over it") check.eq(Sky.number(f, 50, 50, 290), 1, "under the roof") check.eq(Sky.number(f, 50, 50, 340), 7, "on the roof")
	check.eq(Sky.number(f, -10, 50, 0), 2, "three corners") check.eq(Sky.number(f, -90, 90, 0), nil, "beside them") check.eq(Sky.number(f, 500, 50, 0), nil, "beside all")
end)
check.run("the level of who stands over a face, for the shadows; a table without levels, or with other ones: 0", function()
	local function at(levels, ...) local n, l = Sky.number(Sky.faces(SQUARE, levels), ...) return tostring(n) .. " " .. tostring(l) end
	check.eq(at({ 0, 2, 0, 1 }, 30, 30, 18), "4 2") check.eq(at({ 0, 2, 0, 1 }, 30, 30, 0), "1 0") check.eq(at({ 0, 2, 0, 1 }, -10, 50, 0), "2 1") check.eq(at({ 0, 2, 0, 1 }, 500, 50, 0), "nil 0", "over none")
	check.eq(at(nil, 30, 30, 18), "4 0") check.eq(at({ 0, 2 }, 30, 30, 18), "4 0", "another ground's") check.eq(at({ 0, "x", 0, 1 }, 30, 30, 18), "4 0")
end)
check.run("a figure that stands a hair too low still has it", function()
	local f = Sky.faces(SQUARE)
	check.eq(Sky.number(f, 30, 30, 17.9), 4) check.eq(Sky.number(f, 50, 50, -4.1), 1) check.eq(Sky.number(f, 50, 50, -9), nil)
end)
check.run("on the line between two faces: one of them", function()
	check.eq(Sky.number(Sky.faces({ flat(3, 0, 0, 10, 10, 0), flat(3, 10, 0, 20, 10, 0) }), 10, 5, 0), 3)
end)
check.run("a slope: its height where he stands", function()
	local f = Sky.faces({ { 5, 0, 0, 0, 100, 0, 100, 100, 100, 100, 0, 100, 0 } })
	check.eq(Sky.number(f, 80, 50, 81), 5) check.eq(Sky.number(f, 80, 50, 70), nil, "inside the slope")
end)
check.run("walls, broken rows and an old table's rows do no harm", function()
	local f = Sky.faces({ { 1, 0, 0, 0, 10, 0, 0, 10, 0, 50, 0, 0, 50 }, { 1, 0, 0 }, "x", { 1, 0, 0, 0, 0 / 0, 0, 0, 10, 10, 0 }, { 1, 0, 0, 0, 5, 0, 0, 10, 0, 0 } })
	check.eq(#f, 0) check.eq(#Sky.faces(nil), 0)
	check.eq(Sky.colour(LIGHT, 1009), LIGHT[1], "a number that is none of the 16") check.eq(Sky.colour(LIGHT, nil), LIGHT[1], "no face: the first") check.eq(Sky.colour(LIGHT, 4), LIGHT[5])
end)
check.run("16 colours or none", function()
	check.eq(Sky.light(LIGHT), true) check.eq(Sky.light(nil), false) check.eq(Sky.light({ { 1, 2, 3, 4 } }), false)
	local t = {}
	for i = 1, 16 do t[i] = { 1, 2, i == 9 and "x" or 3, 4 } end
	check.eq(Sky.light(t), false)
end)
check.run("eased: 16 of 128 a KH2 frame and colour, never past it", function()
	local c = { 141, 123, 111 }
	Sky.ease(c, { 100, 91, 111, 40 }, 1) check.eq(table.concat(c, " "), "125 107 111")
	Sky.ease(c, { 100, 91, 111, 40 }, 1) check.eq(table.concat(c, " "), "109 91 111")
	Sky.ease(c, { 100, 91, 111, 40 }, 0.25) check.eq(table.concat(c, " "), "105 91 111")
	Sky.ease(c, { 100, 91, 111, 40 }, 9) check.eq(table.concat(c, " "), "100 91 111")
	Sky.ease(c, { 200, 91, 111, 40 }, 2) check.eq(table.concat(c, " "), "132 91 111")
	c = { 100, 91, 111, 65 } Sky.ease(c, { 100, 91, 111, 40 }, 1) check.eq(table.concat(c, " "), "100 91 111 49", "how dark his shadow is, too")
end)
check.run("the haze: it grows as if all were haze at the far end, and stops at the least that is kept", function()
	local h = Sky.haze({ r = 10, g = 20, b = 30, near = 100, far = 1100, ends = { 204, 255 } })
	check.eq(h.near, 100) check.eq(h.far, 1100) check.near(h.most, 0.2, 1e-9) check.eq(h.r + h.g + h.b, 60)
end)
check.run("a room whose haze lies on all things, however near: an even veil and, over it, the engine's haze give KH2's numbers at every depth", function()
	for _, e in ipairs({ { 100, 150 }, { 0, 170 }, { 200, 255 }, { 150, 150 }, { 180, 150 } }) do
		local h = Sky.haze({ r = 10, g = 20, b = 30, near = 100, far = 1100, ends = e })
		check.eq(h.veil > 0, e[2] < 255)
		for d = 0, 2000, 50 do
			local kh2 = math.max(math.min(e[1], e[2]) / 255, math.min(e[2] / 255, (1100 - d) / 1000))
			local ours = 1 - math.min(h.most, math.max(0, (d - h.near) / (h.far - h.near)))
			check.near(ours * (1 - h.veil), kh2, 1e-9, e[1] .. " " .. e[2] .. " at " .. d)
		end
	end
	check.eq(Sky.haze({ r = 10, g = 20, b = 30, near = 100, far = 1100, ends = { 200, 254.9999 } }).near, 100, "255 but for the rounding: no veil")
	check.eq(Sky.haze({ r = 10, g = 20, b = 30, near = 100, far = 1100, ends = { 0, -3 } }).veil, 1)
end)
check.run("no haze: numbers that say none, that are missing or broken", function()
	local function t(o)
		local h = { r = 10, g = 20, b = 30, near = 0, far = 1000, ends = { 200, 255 } }
		for k, v in pairs(o) do h[k] = v end
		return Sky.haze(h)
	end
	check.eq(t({}) ~= nil, true) check.eq(t({ ends = { 255, 255 } }), nil) check.eq(t({ far = 0 }), nil) check.eq(t({ ends = false }), nil) check.eq(t({ ends = { 200 } }), nil)
	check.eq(t({ r = "x" }), nil) check.eq(t({ near = 0 / 0 }), nil) check.eq(t({ far = math.huge }), nil) check.eq(Sky.haze(nil), nil)
	check.near(t({ ends = { -5, 255 } }).most, 1, 0)
end)

check.run("two areas' haze as one: every number on the way between them; an area without one is a haze that covers nothing", function()
	local a, b = { r = 100, g = 50, b = 0, near = 0, far = 1000, most = 0.2 }, { r = 0, g = 0, b = 40, near = 200, far = 600, most = 0.6 }
	local m = Sky.mix(a, b, 0.25) -- (how fast it grows is mixed, 1 / 1000 and 1 / 400: so at each depth what lies between the two)
	for _, d in ipairs({ 200, 300, 500, 600 }) do check.near((d - m.near) / (m.far - m.near), 0.75 * d / 1000 + 0.25 * (d - 200) / 400, 1e-9, d) end
	check.near(m.most, 0.3, 1e-9) local s = 0.75 / 1000 / (0.75 / 1000 + 0.25 / 400) check.near(m.r, 100 * s, 1e-9, "the colour of whose haze there is more of") check.near(m.b, 40 * (1 - s), 1e-9)
	local thin = { r = 200, g = 0, b = 0, near = 0, far = 100000, most = 0.6 } local half = Sky.mix(a, thin, 0.5) check.near(half.far, 2 / (1 / 1000 + 1 / 100000), 1e-6, "one that has almost none: half as thick, not none at once")
	check.eq(Sky.mix(a, b, 0), a) check.eq(Sky.mix(a, nil, 0), a) check.eq(Sky.mix(nil, nil, 0.5), nil) check.eq(Sky.mix(nil, b, 0), nil)
	m = Sky.mix(a, nil, 0.5) check.near(m.most, 0.1, 1e-9) check.eq(m.far, 1000) check.eq(m.r, 100)
	m = Sky.mix(nil, b, 0.5) check.near(m.most, 0.3, 1e-9) check.eq(m.near, 200) check.eq(m.b, 40)
	check.eq(a.r == 100 and b.r == 0, true, "the areas' own stay") local keep = {} check.eq(Sky.mix(a, b, 0.5, keep), keep)
end)

check.run("the haze as Garry's Mod draws it (it squares its share) is KH2's", function()
	local worst = 0
	local function drawn(h, d) local from, to, most = Sky.engine(h) return math.max(0, math.min((d - from) / (to - from), most)) ^ 2 end
	for _, h in ipairs({ { near = 0, far = 11811, most = 0.25 }, { near = 334.6, far = 1368.1, most = 0.374 }, { near = 0, far = 1122, most = 0.243 }, { near = 100, far = 900, most = 1 } }) do
		for d = 0, 12000, 10 do
			local kh2 = math.max(0, math.min((d - h.near) / (h.far - h.near), h.most))
			worst = math.max(worst, math.abs(drawn(h, d) - kh2) / h.most)
		end
		check.near(drawn(h, 1e6), h.most, 1e-9, "far off: as much as KH2 has, no more")
	end
	check.eq(worst < 0.0691, true, tostring(worst))
	for _, h in ipairs({ { near = 1968, far = 393701, most = 1 }, { near = 393.7, far = 39370, most = 1 } }) do -- (a haze that ends far outside the area)
		local from, to, most = Sky.engine(h, 10000)
		for d = 0, 10000, 100 do
			check.near(math.max(0, math.min((d - from) / (to - from), most)) ^ 2, math.max(0, (d - h.near) / (h.far - h.near)), 0.0175)
		end
	end
	local _, _, none = Sky.engine({ near = 500, far = 900, most = 1 }, 400) check.eq(none, 0, "it begins where nobody sees")
	local from, to, most = Sky.engine({ near = 5, far = 10, most = 0 }) check.eq(from == 5 and to == 10 and most == 0, true)
end)
