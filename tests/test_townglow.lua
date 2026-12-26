-- core/townglow.lua: KH2's glow, its numbers (D-TOWN-13)
local check = require("lib.check")
local G = require("kh2sora.core.townglow")

check.run("the small picture is a quarter of the screen, whole pixels; a tiny screen has none", function()
	local w, h = G.size(1920, 1080) check.eq(w, 480) check.eq(h, 270)
	w, h = G.size(1366, 768) check.eq(w, 341) check.eq(h, 192)
	check.eq(G.size(40, 1080), nil) check.eq(G.size(1920, 40), nil)
end)

check.run("twelve steps, across and down by turns", function()
	check.eq(#G.STEPS, 12)
	for i, s in ipairs(G.STEPS) do
		local a, b = i % 2 == 1 and 1 or 3, i % 2 == 1 and 3 or 1
		check.eq(s[b] == 1 and s[b + 1] == 0, true, "one way at a time") check.eq(s[a] ~= 1 or s[a + 1] ~= 0, true, "it does something")
	end
end)

check.run("KH2's moves: 1, -1, 2, -2 of its pixels, then up to 3 from one side and from the other", function()
	local function at(i, x) return (x - (G.STEPS[i][1] * x + G.STEPS[i][2])) * 128 end -- how far the picture went to the right there
	for i, by in ipairs({ 1, -1, 2, -2 }) do check.near(at(i * 2 - 1, 0), by, 1e-9) check.near(at(i * 2 - 1, 1), by, 1e-9) end
	check.near(at(9, 0), 0, 1e-9) check.near(at(9, 1), 3, 1e-9) check.near(at(11, 0), -3, 1e-9) check.near(at(11, 1), 0, 1e-9)
	check.near(G.STEPS[2][4] * 104, -1, 1e-9, "down in KH2's lines")
end)

check.run("no light is lost and the glow stays where it is", function()
	-- a line of light through the six steps across: its sum, its middle and its width (the variance of a half step by s is s x s / 4)
	local n, a = 512, {}
	for i = 0, n - 1 do a[i] = i == 256 and 1 or 0 end
	for k = 1, 11, 2 do
		local s, b = G.STEPS[k], {}
		for i = 0, n - 1 do b[i] = a[i] / 2 end
		for i = 0, n - 1 do
			local p = (s[1] * ((i + 0.5) / n) + s[2]) * n - 0.5
			local f = math.floor(p)
			b[i] = b[i] + ((a[f] or 0) * (1 - (p - f)) + (a[f + 1] or 0) * (p - f)) / 2
		end
		a = b
	end
	local sum, mid, var = 0, 0, 0
	for i = 0, n - 1 do sum, mid = sum + a[i], mid + a[i] * i end
	mid = mid / sum
	for i = 0, n - 1 do var = var + a[i] * (i - mid) ^ 2 end
	check.near(sum, 1, 0.03) check.near(mid / 4, 64, 0.1) check.near((var / sum) ^ 0.5 / 4, 1.95, 0.15, "in KH2's pixels")
end)

check.run("which rooms have it: the builder's word; without one: yes", function()
	check.eq(G.has({ glow = { on = false } }), false) check.eq(G.has({ glow = { on = true } }), true) check.eq(G.has({}), true) check.eq(G.has({ glow = "x" }), true)
end)
