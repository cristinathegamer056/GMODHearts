-- core/fxshare.lua: a batch drawn from a shared mesh with a matrix stands where the batch built corner by corner would (core/fxplay.lua). Made-up batches.
local check = require("lib.check")
local Share, FX = require("kh2sora.core.fxshare"), require("kh2sora.core.fxplay")

local function batch(seed, t)
	local p, c = {}, {}
	for i = 1, 30 do p[i] = string.char((i * 97 + seed) % 256) end
	for i = 1, 24 do c[i] = string.char((i * 61 + seed) % 256) end
	local b = { tex = "t", blend = 0, flags = 0, n = 3, p = table.concat(p), c = table.concat(c), q = { 0.07, 0.019, 1 / 65536 } }
	for k, v in pairs(t or {}) do b[k] = v end
	return b
end
local function at(m, x, y, z) return m[1] * x + m[2] * y + m[3] * z + m[4], m[5] * x + m[6] * y + m[7] * z + m[8], m[9] * x + m[10] * y + m[11] * z + m[12] end
local RIGHT, UP, O = { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }, { x = 0, y = 0, z = 0 }
local A0 = FX.axes({}, 0)

check.run("the mesh with its matrix = the corners built one by one: any turn, size, and on a slope", function()
	local slope = { x = { x = 0.8, y = 0.1, z = 0.2 }, y = { x = -0.1, y = 0.9, z = 0.3 }, z = { x = 0.2, y = -0.3, z = 1.1 } }
	local one, two = {}, {}
	for _, r in ipairs({ { 0, 1 }, { 33, 1 }, { -120, 0.3 }, { 200, 2.5 }, { 10, 1.5, slope } }) do
		local pos, b = { x = 120, y = -45, z = 8 }, batch(13)
		FX.build_batch(one, b, O, 0, RIGHT, UP)
		FX.build_batch(two, b, pos, r[1], RIGHT, UP, nil, 1, r[2], r[3])
		local m = { Share.matrix(FX.axes({}, r[1], r[3]), A0, pos, r[2], 1) }
		for i = 0, 18, 9 do
			local x, y, z = at(m, one[i + 1], one[i + 2], one[i + 3])
			check.near(x, two[i + 1], 1e-4); check.near(y, two[i + 2], 1e-4); check.near(z, two[i + 3], 1e-4)
			for k = 4, 9 do check.eq(one[i + k], two[i + k]) end
		end
	end
end)

check.run("nearer: every corner stays on its line from the eye, and the copy's middle comes as far as KH2 says", function()
	local eye, fwd, pos, b = { x = -300, y = 20, z = 60 }, { x = 1, y = 0, z = 0 }, { x = 200, y = 40, z = 0 }, batch(77)
	local k = Share.near(pos, eye, fwd, -100)
	check.near((pos.x - eye.x) * k, (pos.x - eye.x) - 100 / 2.54, 1e-9)
	local one, far, m = {}, { Share.matrix(FX.axes({}, 50), A0, pos, 1, 1) }, { Share.matrix(FX.axes({}, 50), A0, pos, 1, k, eye) }
	FX.build_batch(one, b, O, 0, RIGHT, UP)
	for i = 0, 18, 9 do
		local x, y, z = at(far, one[i + 1], one[i + 2], one[i + 3])
		local u, v, w = at(m, one[i + 1], one[i + 2], one[i + 3])
		check.near((y - eye.y) / (x - eye.x), (v - eye.y) / (u - eye.x), 1e-6); check.near((z - eye.z) / (x - eye.x), (w - eye.z) / (u - eye.x), 1e-6)
	end
	check.eq(Share.near({ x = eye.x + 50, y = 0, z = 0 }, eye, fwd, -100), 1, "the eye stands in it"); check.eq(Share.near({ x = -900, y = 0, z = 0 }, eye, fwd, -100), 1, "behind him")
end)

check.run("what cannot be shared goes the old way", function()
	check.eq(Share.fits(batch(1)), true); check.eq(Share.fits(batch(1), 0.5), false, "fading")
	for _, t in ipairs({ { flags = 1 }, { flags = 5 }, { flags = 8 }, { a = "x" }, { f = "x" } }) do check.eq(Share.fits(batch(1, t)), false) end
	check.eq(Share.fits(batch(1, { flags = 2 })), true); check.eq(Share.fits(batch(1, { flags = 4 })), true, "on the ground: its slope is in the matrix")
	local plain = batch(1); plain.p = nil; check.eq(Share.fits(plain), false, "gen/fx.lua's own batches")
end)

check.run("one mesh for equal batches; another picture or other colours: its own; not over the limit; gone when nobody asks", function()
	local S, freed = Share.store(), 0
	local function free() freed = freed + 1 end
	local a, same, other = batch(5), batch(5), batch(6)
	local e = Share.get(S, a, "m", 0)
	check.eq(e.want, true); e.mesh, e.want = "mesh", nil
	check.eq(Share.get(S, same, "m", 1), e, "KH2's second frame of a step"); check.eq(Share.get(S, a, "m2", 1) ~= e, true); check.eq(Share.get(S, other, "m", 1) ~= e, true)
	check.eq(S.v, 9)
	local was = Share.MAX; Share.MAX = 10
	check.eq(Share.get(S, batch(7), "m", 1), nil, "full"); check.eq(Share.get(S, a, "m", 1), e); Share.MAX = was
	local bad = Share.get(S, other, "m", 2); Share.fail(S, bad, free); check.eq(Share.get(S, other, "m", 2), nil, "not tried again"); check.eq(S.v, 6)
	Share.sweep(S, 3, free); check.eq(freed, 0); Share.sweep(S, 20, free); check.eq(freed, 1); check.eq(S.v, 0); check.eq(next(S.list), nil)
	Share.get(S, a, "m", 21).mesh = "x"; Share.clear(S, free); check.eq(freed, 2); check.eq(S.v, 0)
end)

check.run("no garbage for a copy that is drawn (24 KB each was a pause every three seconds)", function()
	local pos, eye, fwd, t, q = { x = 1, y = 2, z = 3 }, { x = -100, y = 0, z = 0 }, { x = 1, y = 0, z = 0 }, {}, 0
	local function one(i) local a, _, _, _, _, _, _, _, _, _, _, z = Share.matrix(FX.axes(t, i), A0, pos, 1.5, Share.near(pos, eye, fwd, -40), eye); q = q + a + z end
	for i = 1, 50 do one(i) end
	collectgarbage(); collectgarbage("stop")
	local k = collectgarbage("count")
	for i = 1, 1000 do one(i) end
	k = collectgarbage("count") - k; collectgarbage("restart")
	check.eq(k < 40, true, k .. " KB for 1000")
end)
