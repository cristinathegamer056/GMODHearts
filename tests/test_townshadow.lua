-- core/townshadow.lua: the ground under the town's shadows, whose, how often (D-TOWN-12). A made-up square, nothing of KH2.
--   KH2SORA_TOWN_SHADE=<file that returns { shade = .. }>   also a player's own ground (never in git); without it that test says SKIP
local check = require("lib.check")
local T = require("kh2sora.core.townshadow")
local U = 32
local function flat(level, x0, y0, x1, y1, z)
	return { level, x0 * U, y0 * U, z * U, x1 * U, y0 * U, z * U, x1 * U, y1 * U, z * U }, { level, x0 * U, y0 * U, z * U, x1 * U, y1 * U, z * U, x0 * U, y1 * U, z * U }
end
local function ground(...)
	local t = {}
	for _, r in ipairs({ ... }) do local a, b = flat(unpack(r)) t[#t + 1] = a t[#t + 1] = b end
	return T.ground(t)
end
-- a street, a patch on it, a bench of 18 u (level 2), a stage of 35 u (level 3) with two steps (1, 2)
local function town()
	return ground({ 0, -500, -500, 500, 500, 0 }, { 0, -100, -100, 0, 0, 0.1875 }, { 2, 60, -40, 90, 40, 18 }, { 3, 200, -200, 400, 200, 35 }, { 1, 180, -20, 200, 0, 10 }, { 2, 190, 0, 200, 20, 20 })
end
local PAGE = { u = 0, v = 0, w = 1 }
local function lay(G, x, y, half, z, level, q)
	local out = {}
	local n = T.lay(G, x, y, half, z - 118, z + 72, level or 0, q or PAGE, 77, out, 0)
	check.eq(n % 18, 0, "whole triangles") check.eq(#out, n)
	local t, sum = {}, {}
	for i = 1, n, 18 do
		local a, b, c = { unpack(out, i, i + 5) }, { unpack(out, i + 6, i + 11) }, { unpack(out, i + 12, i + 17) }
		t[#t + 1] = { a, b, c }
		local z_ = ("%.2f"):format(a[3] - T.LIFT)
		sum[z_] = (sum[z_] or 0) + math.abs((b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1])) / 2
	end
	return sum, t
end
local function text(sum) local k = {} for z, a in pairs(sum) do k[#k + 1] = ("%s:%.0f"):format(z, a) end table.sort(k) return table.concat(k, " ") end

check.run("the ground under his feet: the highest that is not over them; a step up counts; none beside it", function()
	local G = town()
	check.eq(T.floor(G, 30, 30, 0), 0) check.near(T.floor(G, -50, -50, 0), 0.1875, 1e-9, "the patch") check.eq(T.floor(G, 75, 0, 18), 18, "on the bench")
	check.eq(T.floor(G, 75, 0, 0), 0, "beside it, half in it: the street") check.eq(T.floor(G, 75, 0, 90), 18, "a jump over it") check.eq(T.floor(G, 30, 30, -4), 0, "a player without the build")
	check.eq(T.floor(G, 300, 0, 35), 35) check.eq(T.floor(G, 700, 0, 0), nil) check.eq(T.floor(G, 30, 30, -40), nil, "under all of it")
end)
check.run("on a slope", function()
	local G = T.ground({ { 0, 0, 0, 0, 100 * U, 0, 50 * U, 100 * U, 100 * U, 50 * U }, { 0, 0, 0, 0, 100 * U, 100 * U, 50 * U, 0, 100 * U, 0 } })
	check.near(T.floor(G, 40, 50, 25), 20, 1e-9)
	local _, t = lay(G, 50, 50, 20, 25)
	for _, c in ipairs(t) do for _, p in ipairs(c) do check.near(p[3], p[1] / 2 + T.LIFT, 1e-6) end end
end)
check.run("a shadow covers its square once, cut exactly at its edge", function()
	local sum, t = lay(town(), 30, 200, 50, 0)
	check.eq(text(sum), "0.00:10000")
	for _, c in ipairs(t) do for _, p in ipairs(c) do
		check.eq(p[1] >= -20 and p[1] <= 80 and p[2] >= 150 and p[2] <= 250 and p[6] == 77, true)
	end end
	check.eq(text(lay(town(), 490, 490, 50, 0)), "0.00:3600", "at the end of the ground") check.eq(text(lay(town(), 900, 0, 50, 0)), "")
end)
check.run("the way round on its page: as the arena's floor", function()
	local Arena = require("kh2sora.core.arena")
	local want = {}
	Arena.patch({ flat = true, level = 0 }, 30, 200, 50, function(x, y, _, u, v) want[x .. " " .. y] = ("%.4f %.4f"):format(0.25 + u * 0.125, 0.5 + v * 0.125) end)
	local _, t = lay(town(), 30, 200, 50, 0, 0, { u = 0.25, v = 0.5, w = 0.125 })
	local n = 0
	for _, c in ipairs(t) do for _, p in ipairs(c) do local w = want[p[1] .. " " .. p[2]] if w then n = n + 1 check.eq(("%.4f %.4f"):format(p[4], p[5]), w) end end end
	check.eq(n >= 4, true)
end)
check.run("levels: beside the bench none on it, on the bench none on the street; the stage and its steps", function()
	local G = town()
	check.eq(text(lay(G, 50, 0, 20, 0, 0)), "0.00:1600", "beside it") check.eq(text(lay(G, 60, 0, 20, 18, 2)), "18.00:800", "on its edge")
	check.eq(text(lay(G, 200, 0, 20, 0, 0)), "0.00:1600 10.00:400", "before the stage: the first step, not the second, not the stage")
	check.eq(text(lay(G, 200, 0, 20, 35, 3)), "20.00:200 35.00:800", "on its edge: never on the street below")
end)
check.run("not on ground far under him or over his head", function()
	local G = ground({ 0, -100, -100, 100, 100, 0 }, { 0, -100, -100, 100, 100, 200 })
	check.eq(text(lay(G, 0, 0, 20, 200)), "200.00:1600") check.eq(text(lay(G, 0, 0, 20, 0)), "0.00:1600") check.eq(text(lay(G, 0, 0, 20, 100)), "0.00:1600")
end)
check.run("the lift is less than KH2's patches lie over the street, so the street under one gets none through it", function() check.eq(T.LIFT < 6 / 32 and T.LIFT > 0, true) end)
check.run("a broken table", function()
	check.eq(T.ground(nil), nil) check.eq(T.ground({}), nil) check.eq(T.ground("x"), nil)
	check.eq(T.ground({ { 0, 1, 2 }, "x", { 0, 0, 0, 0, 0 / 0, 0, 0, 9, 9, 0 }, { 0, 0, 0, 0, 9, 9, 0, 18, 18, 0 }, { 0, 0, 0, 0, 1e9, 0, 0, 9, 9, 0 } }), nil)
	local a = flat(0, 0, 0, 10, 10, 0) check.eq(#T.ground({ "x", a }).tri, 1)
end)
check.run("what can be on the screen", function()
	local function seen(x, y, z, r) return T.seen(0, 0, 64, 1, 0, 0, x, y, z, r or 0) end
	check.eq(seen(100, 0, 0), true) check.eq(seen(-100, 0, 64), false) check.eq(seen(-100, 0, 64, 110), true, "he stands behind the eye, his shadow reaches before it") check.eq(seen(-300, 0, 64, 110), false)
	check.eq(seen(100, 170, 64), true, "a view of 110 degrees") check.eq(seen(10, 300, 64, 110), false)
	-- never wrong: every corner of a GMod screen (view 100, 16:9)
	local w = math.tan(math.rad(50)) * (16 / 9) / (4 / 3)
	for _, s in ipairs({ { w, w * 9 / 16 }, { -w, w * 9 / 16 }, { w, 0 }, { 0, -w * 9 / 16 } }) do check.eq(seen(200, 200 * s[1], 64 + 200 * s[2]), true) end
end)
check.run("whose: figures before things, the nearest first, not more than the page takes", function()
	local t = { { d = 10, thing = true, id = "crate" }, { d = 500, id = "far" }, { d = 20, id = "near" } }
	T.pick(t) check.eq(t[1].id .. t[2].id .. t[3].id, "nearfarcrate")
	t = {} for i = 1, 90 do t[i] = { d = 100 - i, thing = i > 70 } end
	T.pick(t) check.eq(#t, T.MOST) check.eq(t[1].d, 30) for _, p in ipairs(t) do check.eq(p.thing, false) end
end)
check.run("how often: near ones each picture, far ones less, still ones once a second; nobody is forgotten in a crowd", function()
	local function due(o, now) o = { o } return T.due(o, now) == 1 and o[1].due end
	check.eq(due({ d = 100, made = 1 }, 1.004), true) check.eq(due({ d = 400, made = 1 }, 1.016), false) check.eq(due({ d = 400, made = 1 }, 1.034), true)
	check.eq(due({ d = 700, made = 1 }, 1.05), false) check.eq(due({ d = 700, made = 1 }, 1.067), true) check.eq(due({ d = 700 }, 1), true, "never yet")
	check.eq(due({ d = 100, made = 1, still = true }, 1.9), false) check.eq(due({ d = 100, made = 1, still = true }, 2), true)
	local crowd, worst, most = {}, 0, 0
	for i = 1, T.MOST do crowd[i] = { d = i * 9 } end
	for f = 1, 240 do
		local now = f / 60
		local n = T.due(crowd, now) most = math.max(most, n)
		for _, p in ipairs(crowd) do if p.due then p.made = now end if f > 60 then worst = math.max(worst, now - p.made) end end
	end
	check.eq(most, T.DRAWS) check.eq(worst <= 3 / 60 + 1e-9, true, "32 near ones: 20 times a second each, waited " .. worst)
end)
check.run("a mixed crowd at 60 pictures a second: the far ones are not left waiting for the near ones", function()
	for _, c in ipairs({ { 10, 8, 8 }, { 12, 7, 7 }, { 20, 3, 3 }, { 10, 10, 12 } }) do
		local crowd, worst = {}, { [100] = 0, [400] = 0, [700] = 0 }
		for k, d in ipairs({ 100, 400, 700 }) do for _ = 1, c[k] do crowd[#crowd + 1] = { d = d } end end
		for f = 1, 600 do
			local now = f / 60
			check.eq(T.due(crowd, now) <= T.DRAWS, true)
			for _, p in ipairs(crowd) do
				if p.due then
					if f > 60 then worst[p.d] = math.max(worst[p.d], now - p.made) end
					p.made = now
				end
			end
		end
		local what = ("%d %d %d: near %.3f middle %.3f far %.3f s"):format(c[1], c[2], c[3], worst[100], worst[400], worst[700])
		check.eq(worst[100] <= 0.0501 and worst[400] <= 0.1335 and worst[700] <= 0.1335, true, what)
	end
end)
local path = os.getenv("KH2SORA_TOWN_SHADE")
if not path then print("SKIP test_townshadow: a player's own ground (KH2SORA_TOWN_SHADE)") else
	check.run("a player's own ground: figures all over the square; each point is dark once; cost", function()
		local s = dofile(path).shade
		local G = assert(T.ground(s.faces))
		local out, corners, worst = {}, 0, 0
		local t0, n, bare = os.clock(), 0, 0
		for r = 1, 20 do
			for x = -560, 560, 40 do for y = -560, 560, 40 do
				local z = T.floor(G, x, y, 5)
				if z then
					local c = T.lay(G, x, y, 76, z - 118, z + 72, 0, PAGE, 1, out, 0) / 6
					n, corners, worst = n + 1, corners + c, math.max(worst, c)
				else bare = bare + 1 end
			end end
		end
		local us = (os.clock() - t0) / n * 1e6
		collectgarbage() collectgarbage("stop")
		local kb = collectgarbage("count") for _ = 1, 1000 do T.lay(G, 0, 0, 76, -118, 72, 0, PAGE, 1, out, 0) end kb = (collectgarbage("count") - kb) / 1000 collectgarbage("restart")
		print(("     %d places (%d without ground), a shadow: %.0f corners, at most %d; %.1f us, %.2f KB"):format(n / 20, bare / 20, corners / n, worst, us, kb))
		check.eq(worst < 900, true) check.eq(kb < 0.5, true, "garbage")
	end)
end

check.run("two grounds: each up to a line, and the second one's triangles in the first one's axes; together as one ground", function()
	local G = T.ground({ { 0, -32000, -32000, 0, 32000, -32000, 0, 32000, 32000, 0 }, { 0, -32000, -32000, 0, 32000, 32000, 0, -32000, 32000, 0 } })
	local q = { u = 0, v = 0, w = 1 }
	local function area(out, n) local s = 0 for i = 0, n - 18, 18 do s = s + math.abs((out[i + 7] - out[i + 1]) * (out[i + 14] - out[i + 2]) - (out[i + 13] - out[i + 1]) * (out[i + 8] - out[i + 2])) / 2 end return s end
	local out = {}
	local n = T.lay(G, 3, 0, 10, -50, 50, 0, q, 9, out, 0, { 0, 0, 0, 1, 0, 5 })
	check.near(area(out, n), 12 * 20, 1e-6) for i = 1, n, 6 do check.eq(out[i] <= 5 + 1e-9, true) end
	local m = T.lay(G, 3 - 500, 40, 10, -50, 50, 0, q, 9, out, n, { 500, -40, 7, -1, 0, 495 })
	check.near(area(out, m), 400, 1e-6) for i = n + 1, m, 6 do check.eq(out[i] >= 5 - 1e-9, true) check.near(out[i + 2], 7 + T.LIFT, 1e-9) check.near(out[i + 3], (10 - out[i + 1]) / 20, 1e-9) end
	check.eq(T.lay(G, 3, 0, 10, -50, 50, 0, q, 9, out, 0, { 0, 0, 0, 1, 0, -20 }), 0, "nothing of it on this side")
end)
