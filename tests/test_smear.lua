-- core/smear.lua (D-FX-17): KH2's two ways to smear the picture. (1) the Drive: the old picture stays in the new one; (2) soft discs of the picture
-- shifted a little round Sora (Quick Run, Reversal ..), and the Drive's lens. Pure numbers; no GMod.
local check = require("lib.check")
local S = require("kh2sora.core.smear")

-- EXE: 30 frames after the Drive begins the trail is on at once, it ends 2 frames after the drive-in motion (ours: the swap), over 20
check.run("the Drive's trail", function()
	local d = S.drive()
	local function run(n, driving, gfr) local v for _ = 1, n do v = S.step(d, driving, gfr, 1) if driving then gfr = gfr + 1 end end return v end
	check.eq(run(30, true, 0), 0, "not in the first 30 frames"); check.eq(run(5, true, 30), 1, "then whole at once"); check.eq(run(5, true, 35), 1)
	check.eq(run(2, false), 1, "2 frames after the swap"); check.near(run(10, false), 0.5, 1e-9); check.eq(run(10, false), 0); check.eq(run(50, false), 0)
	d = S.drive(); check.eq(run(10, true, 0), 0); check.eq(run(30, false), 0, "a Drive cut short before it: none")
	check.eq(S.KEEP, 0x70 / 0x80, "of the old picture, each step")
end)

-- what one KH2 screen pass looks like in the build's list: { x, y, z, right, up, radius, alpha } (cm in the owner's frame; right / up = where the
-- picture is taken from, on the camera's axes)
check.run("a disc: its middle at full strength, its rim at none, the same shift everywhere", function()
	local buf = {}
	local R, U = { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }
	local n = S.disc(buf, { x = 100, y = 0, z = 50 }, R, U, 10, -4, 20, 0.5)
	check.eq(n, 9, "its middle and eight points on the rim"); check.eq(#S.QUADS, 16); check.eq(S.POINTS, 9)
	for i = 0, n - 1 do
		local o = i * 7
		local x, y, z, sx, sy, sz, a = buf[o + 1], buf[o + 2], buf[o + 3], buf[o + 4], buf[o + 5], buf[o + 6], buf[o + 7]
		check.eq(x, 100); check.near(sx - x, 0, 1e-9); check.near(sy - y, -10, 1e-9); check.near(sz - z, -4, 1e-9)
		local r = math.sqrt(y * y + (z - 50) ^ 2)
		if i == 0 then check.near(r, 0, 1e-9); check.eq(a, 0.5) else check.near(r, 20, 1e-9); check.eq(a, 0) end
	end
end)

-- EXE: n = the corner's way out, in the camera's axes (z = into the picture); it shows the picture at corner + push x (nx nz, ny nz, nz)
check.run("the lens: a ball that shows the picture from beside it", function()
	local buf = {}
	local n = S.ball(buf, { x = 0, y = 0, z = 0 }, 80, -60, 0.4, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }, { x = 1, y = 0, z = 0 })
	check.eq(n % 3, 0); check.eq(n >= 300 and n <= 1000, true, "triangles: " .. n / 3)
	for i = 0, n - 1 do
		local o = i * 7
		local r = math.sqrt(buf[o + 1] ^ 2 + buf[o + 2] ^ 2 + buf[o + 3] ^ 2); check.near(r, 80, 1e-6)
		local nx, ny, nz = buf[o + 1] / 80, buf[o + 2] / 80, buf[o + 3] / 80 -- (looking along x)
		check.near(buf[o + 4] - buf[o + 1], -60 * nx, 1e-6); check.near(buf[o + 5] - buf[o + 2], -60 * ny * nx, 1e-6)
		check.near(buf[o + 6] - buf[o + 3], -60 * nz * nx, 1e-6); check.eq(buf[o + 7], 0.4)
	end
end)

check.run("the picture of the step before, in its own place: a disc of its own kind", function()
	local e = { p = { [1] = { 1, 2, 3, 0, 0, 149, 1 } }, n = 1 }
	local D, B, P = S.at(e, 0); check.eq(D, nil); check.eq(B, nil); check.eq(#P, 7); check.eq(select(3, S.at(e, 2)), nil)
end)

check.run("which passes of an element a moment has: KH2 steps them 30 times a second", function()
	local e = { d = { [2] = { 1, 2, 3, 4, 5, 6, 0.5, 7, 8, 9, 10, 11, 12, 0.25 } }, b = { [2] = { 0, 1, 0, 80, -60, 0.4 } }, n = 4 }
	local D, B = S.at(e, 0.4); check.eq(D, nil); check.eq(B, nil)
	D, B = S.at(e, 2.9); check.eq(#D, 14); check.eq(#B, 6); D, B = S.at(e, 3.9); check.eq(#D, 14, "both frames of a step"); check.eq(S.at(e, 4), nil)
	check.eq(S.over(e, 7.9), false); check.eq(S.over(e, 8), true)
end)
