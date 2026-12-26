-- Twilight Town's pictures: the numbers of an area's lists, packed (builder/gmod/townpack.py writes them, each player's own build; data_static/kh2sora/town/<key>.dat; as text
-- they were ten times as large). Pure: no GMod globals (tests/test_townpack.lua). Read by cl_town.lua, a part at a time, as the parts in Lua of an older build (core/town.lua Town.whole).
--   Pack.open(b, key, sum, n) -> blocks | nil, why     b = the whole file; key, sum, n = what the area's head says of itself. blocks[i] = { from, to, bytes unpacked, mark }
--   Pack.part(b, blocks, i, unpack, hash, rest) -> { v, key, sum, part, tris = { { list, { numbers } }, .. } } | nil, why
--                                                      unpack = util.Decompress, hash = GenLoad.hash ; rest() between unpacking and reading: two pieces of a frame's work
-- The file: "KTP1", u8 long + key, u8 long + sum, u16 n, n x { u32 bytes, u32 unpacked, 8 letters: GenLoad.hash of the block }, then the blocks (LZMA as util.Compress makes it).
-- A block: rows of one list after the other: u16 list, u8 columns, u32 rows, columns x u8 = the bytes of each, then row by row its numbers, low byte first, counted from
-- -128, -32768 .. (so no number needs a sign of its own). All numbers are whole
local Pack = {}

local byte, sub = string.byte, string.sub
local MAGIC, MOST, WIDE, COLUMNS = "KTP1", 200, 6, 32 -- parts, bytes of a number, columns: more = a broken file

local function u16(b, at) local x, y = byte(b, at, at + 1) return x + y * 256 end
local function u32(b, at) local x, y, z, w = byte(b, at, at + 3) return x + y * 256 + z * 65536 + w * 16777216 end

local function open(b, key, sum, n)
	if type(b) ~= "string" or #b == 0 then error("its file is not there", 0) end
	if sub(b, 1, 4) ~= MAGIC then error("its file is of another kind", 0) end
	local at = 5
	for _, want in ipairs({ key, sum }) do
		local long = byte(b, at)
		if sub(b, at + 1, at + long) ~= want then error("its file is of another build", 0) end
		at = at + 1 + long
	end
	if u16(b, at) ~= n or n > MOST then error("its file is of another build", 0) end
	at = at + 2
	local out, from = {}, at + 16 * n
	for i = 1, n do
		local bytes = u32(b, at)
		out[i] = { from, from + bytes - 1, u32(b, at + 4), sub(b, at + 8, at + 15) }
		at, from = at + 16, from + bytes
	end
	if from - 1 ~= #b then error("its file is cut short", 0) end
	return out
end
function Pack.open(b, key, sum, n)
	local ok, r = pcall(open, b, key, sum, n)
	if ok then return r end
	return nil, type(r) == "string" and r:find("^its file") and r or "its file is broken"
end

-- one column of a list: a number every `step` places of out, from k to last ; its bytes every `long` bytes, from at on. A loop of its own for each width
local COLUMN = {
	function(b, at, long, out, k, step, last)
		for i = k, last, step do out[i] = byte(b, at) - 128 at = at + long end
	end,
	function(b, at, long, out, k, step, last)
		for i = k, last, step do
			local x, y = byte(b, at, at + 1)
			out[i] = x + y * 256 - 32768
			at = at + long
		end
	end,
	function(b, at, long, out, k, step, last)
		for i = k, last, step do
			local x, y, z = byte(b, at, at + 2)
			out[i] = x + y * 256 + z * 65536 - 8388608
			at = at + long
		end
	end,
}
for w = 4, WIDE do
	local zero = 2 ^ (8 * w - 1)
	COLUMN[w] = function(b, at, long, out, k, step, last)
		for i = k, last, step do
			local v = 0
			for a = at + w - 1, at, -1 do v = v * 256 + byte(b, a) end
			out[i] = v - zero
			at = at + long
		end
	end
end

local function lists(b)
	local out, at = {}, 1
	while at <= #b do
		local list, columns, n = u16(b, at), byte(b, at + 2), u32(b, at + 3)
		at = at + 7
		if columns < 1 or columns > COLUMNS then error("columns") end
		local wide, long = { byte(b, at, at + columns - 1) }, 0
		for c = 1, columns do
			if wide[c] < 1 or wide[c] > WIDE then error("width") end
			long = long + wide[c]
		end
		at = at + columns
		if at + long * n - 1 > #b then error("rows") end
		local t, last, from = {}, n * columns, at
		for i = 1, last do t[i] = 0 end -- (else what is filled column by column is no list)
		for c = 1, columns do
			COLUMN[wide[c]](b, from, long, t, c, columns, last)
			from = from + wide[c]
		end
		at = at + long * n
		out[#out + 1] = { list, t }
	end
	return out
end

function Pack.part(b, blocks, i, unpack, hash, rest)
	local k = blocks[i]
	if not k then return nil, "part " .. tostring(i) .. " is not there" end
	local packed = sub(b, k[1], k[2])
	if hash(packed) ~= k[4] then return nil, ("part %d is damaged"):format(i) end
	local raw = unpack(packed)
	if type(raw) ~= "string" or #raw ~= k[3] then return nil, ("part %d cannot be unpacked"):format(i) end
	if rest then rest() end
	local ok, t = pcall(lists, raw)
	if not ok then return nil, ("part %d is broken"):format(i) end
	return t
end

return Pack
