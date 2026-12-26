-- core/townpack.lua: a file that is damaged, cut short, of another build or of another kind says so in one line and never an error; the numbers themselves:
-- builder/tests/test_gmod_townpack.py (LuaJIT reads what the builder wrote). Blocks here are not compressed: unpack hands them back.
local check = require("lib.check")
local Pack, G = require("kh2sora.core.townpack"), require("kh2sora.core.genload")

local function le(v, n) local t = {} for i = 1, n do t[i] = string.char(v % 256) v = math.floor(v / 256) end return table.concat(t) end
local function rows(list, wide, numbers) -- one list
	local out, at = { le(list, 2), le(#wide, 1), le(#numbers / #wide, 4) }, 0
	for _, w in ipairs(wide) do out[#out + 1] = le(w, 1) end
	for _, v in ipairs(numbers) do local w = wide[at % #wide + 1] out[#out + 1] = le(v + 2 ^ (8 * w - 1), w) at = at + 1 end
	return table.concat(out)
end
local function file(blocks, key, sum, change)
	local head = { "KTP1", le(#key, 1), key, le(#sum, 1), sum, le(#blocks, 2) }
	for i, b in ipairs(blocks) do head[#head + 1] = le(#b, 4) .. le(change and change.long and i == 2 and #b + 1 or #b, 4) .. G.hash(b) end
	return table.concat(head) .. table.concat(blocks)
end
local NUMBERS = { 1, -2, 300, -4, 5, -30000, 127, -128, 32767 }
local BLOCKS = { rows(1, { 1, 1, 2 }, NUMBERS) .. rows(7, { 6 }, { -2 ^ 46, 0, 2 ^ 46 }), rows(1, { 3, 4, 5 }, { -8388608, 2 ^ 31 - 1, -2 ^ 39 }) }
local function same(b) return b end

check.run("whole: every number, a rest between unpacking and reading", function()
	local b, order = file(BLOCKS, "tt99", "abc"), {}
	local at = assert(Pack.open(b, "tt99", "abc", 2))
	local p = assert(Pack.part(b, at, 1, function(x) order[#order + 1] = "unpack" return x end, G.hash, function() order[#order + 1] = "rest" end))
	check.eq(table.concat(order, " "), "unpack rest") check.eq(#p, 2) check.eq(p[1][1], 1) check.eq(table.concat(p[1][2], " "), table.concat(NUMBERS, " "))
	check.eq(p[2][1], 7) check.eq(p[2][2][1], -2 ^ 46) check.eq(p[2][2][2], 0) check.eq(p[2][2][3], 2 ^ 46)
	p = assert(Pack.part(b, at, 2, same, G.hash)) check.eq(p[1][2][1], -8388608) check.eq(p[1][2][2], 2 ^ 31 - 1) check.eq(p[1][2][3], -2 ^ 39)
	check.eq(Pack.part(b, at, 3, same, G.hash), nil)
end)

check.run("not whole: one line that says what", function()
	local b = file(BLOCKS, "tt99", "abc")
	local function why(x, key, sum, n) local got, w = Pack.open(x, key or "tt99", sum or "abc", n or 2) check.eq(got, nil) return w end
	check.eq(why(nil), "its file is not there") check.eq(why(""), "its file is not there") check.eq(why("return {}"), "its file is of another kind")
	check.eq(why(b, "tt98"), "its file is of another build") check.eq(why(b, nil, "abd"), "its file is of another build") check.eq(why(b, nil, nil, 3), "its file is of another build")
	for long = 1, #b - 1 do local w = why(b:sub(1, long)) check.eq(type(w) == "string" and w:find("^its file") ~= nil, true, long) end
	check.eq(why(b .. "x"), "its file is cut short")
end)

check.run("any one byte that is another one is found, before anything is unpacked", function()
	local b = file(BLOCKS, "tt99", "abc")
	for i = 1, #b do
		local x, unpacked = b:sub(1, i - 1) .. string.char((b:byte(i) + 1) % 256) .. b:sub(i + 1), 0
		local at = Pack.open(x, "tt99", "abc", 2)
		local good = at and true or false
		for k = 1, at and 2 or 0 do
			local p, why = Pack.part(x, at, k, function(y) unpacked = unpacked + 1 return y end, G.hash)
			if not p then good = false check.eq(why:find("part " .. k, 1, true), 1) end
		end
		check.eq(good, false, i) check.eq(unpacked <= 2, true)
	end
end)

check.run("the game cannot unpack it, or it unpacks to nonsense", function()
	local b = file(BLOCKS, "tt99", "abc") local at = Pack.open(b, "tt99", "abc", 2)
	for _, bad in ipairs({ function() return nil end, function() return "" end, function(x) return x .. "x" end, function() return false end }) do
		local p, why = Pack.part(b, at, 1, bad, G.hash) check.eq(p, nil) check.eq(why, "part 1 cannot be unpacked")
	end
	for _, raw in ipairs({ ("\255"):rep(#BLOCKS[1]), ("\0"):rep(#BLOCKS[1]), ("\9"):rep(#BLOCKS[1]) }) do
		local p, why = Pack.part(b, at, 1, function() return raw end, G.hash) check.eq(p, nil) check.eq(why, "part 1 is broken")
	end
end)
