-- core/evtrail.lua (D-BOSS-162, D-BOSS-478): the trail at the end of a boss's start scene, KH2's cone on the screen
local check = require("lib.check")
local T = require("kh2sora.core.evtrail")
local function trail()
	local steps = {}
	for i = 1, 24 do steps[i] = { -0.1, i > 22 and 0 or 0.5 } end
	return { sides = 4, across = -0.8, into = -0.6, rings = { { 1, 5, 0 }, { 2, 4, 1 }, { 4, 2, 1 }, { 5, 0.1, 1 } }, steps = steps }
end

check.run("which of KH2's frames it is in, and from when the picture is kept", function()
	local s = { smear = 280, trail = trail() }
	check.eq(T.step(s, 277.9), nil); check.eq(T.step(s, 278), -2); check.eq(T.step(s, 280), 0); check.eq(T.step(s, 280.99), 0); check.eq(T.step(s, 303.5), 23); check.eq(T.step(s, 304), nil)
	check.eq(T.step({ trail = trail() }, 280), nil); check.eq(T.step({ smear = 280 }, 285), nil)
end)

check.run("a build's trail that is damaged is none", function()
	check.eq(T.good(trail()), true); check.eq(T.good(nil), false); check.eq(T.good({}), false)
	for _, f in ipairs({ function(t) t.rings[2][2] = 0 end, function(t) t.steps[3] = { 1 } end, function(t) t.sides = 2 end, function(t) t.across = "x" end, function(t) t.rings = { t.rings[1] } end,
		function(t) t.rings[1][1] = 0 / 0 end, function(t) t.steps = {} end }) do
		local t = trail(); f(t); check.eq(T.good(t), false)
	end
end)

check.run("the alpha: (2 - a) a of vertex x colour (EXE), over several of KH2's frames as often", function()
	check.near(T.alpha(1, 0.875, 1), 0.984375, 1e-9); check.near(T.alpha(0.5, 0.875, 1), (2 - 0.4375) * 0.4375, 1e-9)
	check.near(T.alpha(0.5, 0.875, 2), ((2 - 0.4375) * 0.4375) ^ 2, 1e-9); check.eq(T.alpha(0, 1, 1), 0)
end)

check.run("the light a marked place gets on top: the glow adds the picture before once a frame of KH2's, so it doubles", function()
	check.near(T.light(0.9, 1), 0.9, 1e-9); check.near(T.light(0.81, 2), 3 * 0.81, 1e-9)
end)

check.run("a round hole on every screen: places in pixels, where they take the picture from, and nothing beyond the screen", function()
	local out = {}
	local n = T.mesh(out, trail(), 0, 0.5, 1000, 500, 1) -- tan of half the angle up = 0.5: at r 1, 5 ahead = 0.4 of half the height = 100 pixels
	check.eq(n % 3, 0); check.eq(#out >= n, true)
	local least, most = 1e9, 0
	for i = 1, n do
		local c = out[i]
		local r = math.sqrt((c[1] - 500) ^ 2 + (c[2] - 250) ^ 2)
		least, most = math.min(least, r), math.max(most, r)
		check.eq(c[3] >= 0 and c[3] <= 1 and c[4] >= 0 and c[4] <= 1, true)
		if r < 101 then check.eq(c[5], 0) end
	end
	check.near(least, 100, 1e-6)
	check.eq(n, 2 * 4 * 6, "the last ring begins at r 2 x 500 = past the corner: left out")
	-- the first corner right of the middle: push -0.1 -> r 1 + -0.1 x -0.8 x -0.6 = 0.952, 5 + 0.06 ahead
	local seen
	for i = 1, n do local c = out[i]; if math.abs(c[1] - 600) < 1e-6 and math.abs(c[2] - 250) < 1e-6 then seen = c end end
	check.near(seen[3], 0.5 + 0.952 / 5.06 / 0.5 * 250 / 1000, 1e-9); check.near(seen[4], 0.5, 1e-9)
end)
