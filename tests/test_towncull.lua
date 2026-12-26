-- core/towncull.lua: which of the town's lists cannot be on the screen. Made-up boxes and views, nothing of KH2.
local check = require("lib.check")
local Cull = require("kh2sora.core.towncull")

local rad = math.rad
local function v3(x, y, z) return { x = x, y = y, z = z } end
-- the engine's axes of a view (Source: pitch down +, roll to the right +)
local function axes(p, y, r)
	local sp, cp, sy, cy, sr, cr = math.sin(rad(p)), math.cos(rad(p)), math.sin(rad(y)), math.cos(rad(y)), math.sin(rad(r)), math.cos(rad(r))
	return v3(cp * cy, cp * sy, -sp), v3(-sr * sp * cy + cr * sy, -sr * sp * sy - cr * cy, -sr * cp), v3(cr * sp * cy + sr * sy, cr * sp * sy - sr * cy, cr * cp)
end
local function box(x, y, z, a, b, c)
	local o = Cull.box()
	Cull.grow(o, x - a, y - b, z - c) Cull.grow(o, x + a, y + b, z + c)
	return o
end
local function group(...)
	local g = Cull.group()
	for _, b in ipairs({ ... }) do Cull.add(g, b) end
	return g
end
local function setup(more)
	local s = { origin = v3(1, 2, 3), angles = { p = 10, y = 20, r = 0 }, fov = 90, aspect = 16 / 9, width = 1920, height = 1080 }
	for k, v in pairs(more or {}) do s[k] = v end
	return s
end
local function near(a, b, what) check.eq(math.abs(a - b) < 1e-6, true, (what or "") .. " " .. tostring(a) .. " " .. tostring(b)) end

check.run("the view's sides from what the engine says of this pass", function()
	local e, a = v3(1, 2, 3), { p = 10, y = 20, r = 0 }
	local h, v = Cull.sides(setup(), e, a)
	near(h, 1, "90 degrees across") near(v, 9 / 16)
	h, v = Cull.sides(setup({ aspect = 0 }), e, a)
	near(v, 9 / 16, "no shape given: the picture's own")
	h = Cull.sides(setup({ fov = 20 }), e, a) near(h, math.tan(rad(10)), "zoom")
	h = Cull.sides(setup({ angles = { p = 10, y = 380, r = -360 } }), e, a) near(h, 1, "whole turns")
	check.eq(Cull.sides(setup({ ortho = { left = -5 } }), e, a), "all", "no point he looks from: nothing is left out")
end)
check.run("another pass than the one it speaks of, or nonsense: no answer", function()
	local e, a = v3(1, 2, 3), { p = 10, y = 20, r = 0 }
	check.eq(Cull.sides(nil, e, a), nil)
	for _, more in ipairs({ { origin = v3(1, 2, 4) }, { angles = { p = 10, y = 21, r = 0 } }, { angles = { p = 10, y = 20, r = 5 } }, { angles = { p = -10, y = 20, r = 0 } }, { fov = 0 }, { fov = 179 }, { fov = 0 / 0 }, { fov = "x" }, { aspect = -1 },
		{ offcenter = { left = 0 } }, { origin = false }, { aspect = 0, width = 0 } }) do
		check.eq(Cull.sides(setup(more), e, a), nil)
	end
end)
check.run("water shows the same view from below: same sides ; other mirrors: no answer", function()
	local s = setup({ angles = { p = 10, y = 20, r = 3 } })
	near(Cull.sides(s, v3(1, 2, -40), { p = -10, y = 20, r = -3 }), 1)
	check.eq(Cull.sides(s, v3(1, 9, -40), { p = -10, y = 20, r = -3 }), nil) check.eq(Cull.sides(s, v3(1, 2, -40), { p = 10, y = 20, r = 3 }), nil)
end)

check.run("left, right, over, under and behind are out ; what the edge cuts, what he stands in and what is all round him are in", function()
	local f, r, u = axes(0, 0, 0) -- looks along +x, +y is left
	local L = { ahead = box(500, 0, 0, 5, 5, 5), left = box(500, 700, 0, 5, 5, 5), right = box(500, -700, 0, 5, 5, 5), over = box(500, 0, 400, 5, 5, 5), under = box(500, 0, -400, 5, 5, 5), behind = box(-500, 0, 0, 5, 5, 5),
		edge = box(500, 520, 0, 5, 30, 5), inside = box(0, 0, 0, 5, 5, 5), round = box(0, 0, 0, 9000, 9000, 9000), wall = box(400, 0, 0, 1, 9000, 1) }
	local g = {}
	for _, b in pairs(L) do g[#g + 1] = group(b) end
	Cull.finish(g)
	local cells, lists = Cull.mark(g, 1, 9 / 16, 0, 0, 0, f, r, u)
	for k, b in pairs(L) do check.eq(b.seen, k == "ahead" or k == "edge" or k == "inside" or k == "round" or k == "wall", k) end
	check.eq(cells, 5) check.eq(lists, 5)
end)
check.run("a group that is out takes its lists with it, one that is all in is not asked again", function()
	local f, r, u = axes(0, 0, 0)
	local a, b, c, d = box(500, 0, 0, 5, 5, 5), box(500, 9, 0, 5, 5, 5), box(-500, 0, 0, 5, 5, 5), box(-500, 9, 0, 5, 5, 5)
	local g = { group(a, b), group(c, d) }
	Cull.finish(g) Cull.mark(g, 1, 1, 0, 0, 0, f, r, u)
	check.eq(a.seen and b.seen and not c.seen and not d.seen and g[1].seen and not g[2].seen, true)
	Cull.all(g) check.eq(c.seen and d.seen and g[2].seen, true)
	local cells, lists = Cull.behind(g, 0, 0, 0, f)
	check.eq(cells, 1) check.eq(lists, 2) check.eq(a.seen and not c.seen, true, "as it was before: whole groups, behind the eye")
end)

-- the proof: whatever point of a box the picture would show, that box is in
check.run("20,000 boxes in 400 views, rolled, zoomed, high and wide: no point that is on the screen lies in a box left out ; and enough are left out", function()
	local seed = 1
	local function rnd(a, b) seed = (seed * 16807) % 2147483647 return a + (b - a) * seed / 2147483647 end
	local out, all, wrong, shown = 0, 0, 0, 0
	for _ = 1, 400 do
		local f, r, u = axes(rnd(-89, 89), rnd(-180, 180), rnd(-1, 1) > 0 and rnd(-60, 60) or 0)
		local h = math.tan(rad(rnd(5, 70)))
		local v = h / rnd(0.5, 2.5)
		local ex, ey, ez = rnd(-1500, 1500), rnd(-1500, 1500), rnd(0, 500)
		local g, boxes = {}, {}
		for k = 1, 10 do
			g[k] = Cull.group()
			local x, y, z, w = rnd(-3000, 3000), rnd(-3000, 3000), rnd(-200, 1500), rnd(10, 900)
			for _ = 1, 5 do
				local b = box(x + rnd(-w, w), y + rnd(-w, w), z + rnd(-w, w), rnd(0, w), rnd(0, w), rnd(0, w))
				Cull.add(g[k], b) boxes[#boxes + 1] = b
			end
		end
		Cull.finish(g) Cull.mark(g, h, v, ex, ey, ez, f, r, u)
		for _, b in ipairs(boxes) do
			all = all + 1
			if not b.seen then out = out + 1 end
			for _ = 1, 60 do
				local x, y, z = rnd(b.lo[1], b.hi[1]) - ex, rnd(b.lo[2], b.hi[2]) - ey, rnd(b.lo[3], b.hi[3]) - ez
				local d = x * f.x + y * f.y + z * f.z
				if d > 0 and math.abs(x * r.x + y * r.y + z * r.z) <= d * h and math.abs(x * u.x + y * u.y + z * u.z) <= d * v then
					shown = shown + 1
					if not b.seen then wrong = wrong + 1 end
				end
			end
		end
	end
	check.eq(wrong, 0) check.eq(shown > 50000, true, shown) check.eq(out / all > 0.4, true, out / all)
end)
