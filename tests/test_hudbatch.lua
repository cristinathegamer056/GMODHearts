-- core/hudbatch.lua: HUD polygons gathered into few draws, the picture unchanged.
local check = require("lib.check")
local HB = require("kh2sora.core.hudbatch")

local function poly(n, x)
	local p = {}
	for i = 1, n do p[i] = { x = (x or 0) + i, y = i * 10, u = i / 10, v = i / 100 } end
	return p
end
local function at(x) return { { x = x, y = 0, u = 0, v = 0 }, { x = x + 1, y = 0, u = 1, v = 0 }, { x = x + 1, y = 1, u = 1, v = 1 }, { x = x, y = 1, u = 0, v = 1 } } end
local function runs(b)
	local o = {}
	for i = 1, b.n do o[i] = b[i].mat .. b[i].blend .. "x" .. b[i].times .. ":" .. b[i].n end
	return table.concat(o, " ")
end

check.run("test_batch_order", function()
	local b = HB.new()
	local function add(mat, blend, times) HB.add(b, mat, blend, poly(4), 255, 255, 255, 255, times) end
	add("a", 0); add("a", 0); check.eq(runs(b), "a0x1:2", "neighbours go together")
	add("a", 1); add("a", 1, 3); add("a", 1); add("a", 1, 3)
	check.eq(runs(b), "a0x1:2 a1x1:2 a1x3:2", "added light: any order, one run per number of passes")
	add("a", 0); add("a", 1)
	check.eq(runs(b), "a0x1:2 a1x1:2 a1x3:2 a0x1:1 a1x1:1", "never across something drawn over it")
	add("b", 1); add("a", 1); check.eq(runs(b), "a0x1:2 a1x1:2 a1x3:2 a0x1:1 a1x1:2 b1x1:1", "per sheet")
	add("b", 0); add("a", 0); add("b", 0); check.eq(runs(b):sub(-21), " b0x1:1 a0x1:1 b0x1:1", "normal polygons keep KH2's order")
	add("a", 2); add("a", 1); add("a", 2); check.eq(runs(b):sub(-21), " a2x1:1 a1x1:1 a2x1:1", "subtracting too")
	local r1, v1 = b[1], b[1].v
	HB.reset(b); check.eq(b.n, 0); add("b", 1)
	check.eq(runs(b), "b1x1:1"); check.eq(b[1] == r1 and b[1].v == v1, true, "tables used again")
end)

check.run("test_batch_apart", function() -- a row of pips: each normal, then brightened; side by side nothing is under anything
	local b = HB.new()
	for i = 0, 15 do HB.add(b, "a", 0, at(i), 255, 255, 255, 255); HB.add(b, "a", 1, at(i), 255, 255, 255, 255, 2) end
	check.eq(runs(b), "a0x1:16 a1x2:16")
	HB.add(b, "a", 0, at(3.5), 255, 255, 255, 255); check.eq(runs(b), "a0x1:16 a1x2:16 a0x1:1", "this one lies over two")
	HB.add(b, "a", 1, at(9), 255, 255, 255, 255, 2); check.eq(runs(b), "a0x1:16 a1x2:17 a0x1:1", "apart from it")
	HB.add(b, "a", 1, at(4), 255, 255, 255, 255, 2); check.eq(runs(b), "a0x1:16 a1x2:17 a0x1:1 a1x2:1", "over it")
	HB.add(b, "b", 0, at(40), 255, 255, 255, 255); HB.add(b, "a", 0, at(60), 255, 255, 255, 255)
	check.eq(runs(b), "a0x1:16 a1x2:17 a0x1:2 a1x2:1 b0x1:1", "another sheet between")
end)

check.run("test_batch_flat", function()
	local b = HB.new()
	HB.reset(b, true)
	HB.add(b, "a", 1, poly(4), 255, 255, 255, 255, 3); HB.add(b, "a", 1, poly(5), 255, 255, 255, 255)
	check.eq(runs(b), "a1x1:5", "one draw")
	HB.reset(b); HB.add(b, "a", 1, poly(4), 255, 255, 255, 255, 3); check.eq(runs(b), "a1x3:1")
end)

check.run("test_batch_fan", function()
	local b = HB.new()
	for _, n in ipairs({ 3, 4, 5, 6, 7 }) do
		HB.reset(b); HB.add(b, "a", 0, poly(n), 1, 2, 3, 4)
		local tris, v = {}, b[1].v -- a quad is drawn as the corners 1 2 3 and 1 3 4
		for q = 0, b[1].n - 1 do
			local function c(i) return v[q * 32 + (i - 1) * 8 + 1] end
			if c(2) ~= c(3) then tris[#tris + 1] = c(1) .. c(2) .. c(3) end
			if c(3) ~= c(4) then tris[#tris + 1] = c(1) .. c(3) .. c(4) end
		end
		local want = {}
		for i = 2, n - 1 do want[#want + 1] = "1" .. i .. (i + 1) end
		check.eq(table.concat(tris, " "), table.concat(want, " "), "DrawPoly's fan of " .. n)
	end
	local v = b[1].v
	check.eq(v[2], 10); check.eq(v[3], 0.1); check.eq(v[4], 0.01); check.eq(table.concat({ v[5], v[6], v[7], v[8] }, " "), "1 2 3 4")
	HB.reset(b); HB.add(b, "a", 0, poly(2), 9, 9, 9, 255); check.eq(b.n, 0, "no polygon")
end)

check.run("test_batch_faint", function()
	local b = HB.new()
	check.eq(HB.faint(1, 0, 0, 254), true, "under one step of 255"); check.eq(HB.faint(2, 0, 0, 255), false)
	check.eq(HB.faint(1, 1, 1, 254, 2), false, "two passes together are seen"); check.eq(HB.faint(255, 255, 255, 1), false, "a bright one")
	HB.add(b, "a", 1, poly(4), 0, 0, 0, 255); HB.add(b, "a", 2, poly(4), 0, 0, 0, 255); check.eq(b.n, 0)
	HB.add(b, "a", 0, poly(4), 0, 0, 0, 255); check.eq(b.n, 1, "black drawn normally is seen")
	HB.add(b, "a", 0, poly(4), 255, 0, 0, 0); check.eq(b[1].n, 1, "no alpha, nothing")
end)

check.run("test_batch_limit", function()
	local b, p = HB.new(), poly(4)
	for _ = 1, 5401 do HB.add(b, "a", 0, p, 1, 1, 1, 255) end
	check.eq(runs(b), "a0x1:5400 a0x1:1", "six indices a quad, at most 32768")
end)
