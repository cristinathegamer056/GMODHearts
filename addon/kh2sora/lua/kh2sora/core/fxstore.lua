-- What core/fxflow.lua has worked out for an element (seconds of work for a whole fight), as a text for a file, and back. Pure; cl_fxstore.lua is the glue.
-- Under GMod: include("kh2sora/core/fxstore.lua"); LuaJIT: require("kh2sora.core.fxstore").
--   Store.key(E, crc, pause) -> number    of all the element holds (places, colours, flags, order): crc(text) -> a number (GMod: util.CRC). Another build's or a
--       changed pack's element has another key
--   Store.write(E, key, crc, pause) -> text | nil, why     E has its flow. nil: "cut" = frames of it are gone (core/bossfxload.lua)
--   Store.read(E, s, key, crc, pause) -> true | nil, why    gives E the flow in s, just as FxFlow.build would. nil: E is as before; why = "old" (other rules or another
--       element), "broken" (length, checksum, a number that cannot be), "cut"
--   Store.same(A, B) -> true | nil, where      two elements with the same flow (tests; kh2sora_test_fxstore)
--   Store.bare(E) -> E without its flow, its strings shared
-- Text: "KFF1" u16 FxFlow.RULES u32 key u32 length of the rest u32 crc of the rest | u32 E's bytes for its flow, u32 records, then a record for every batch that
-- moves: u16 frame, u8 batch, tk (u8 0 + u8, or u8 1 + a byte a triangle), twice (the next frame, the one after) u8 where: 0 nowhere, 1 a batch of it, 2 a whole
-- group of it (FxFlow.groups); + u8 which; j (u8 0 + i32, or u8 1 + two bytes a triangle)
local FxFlow = include and include("kh2sora/core/fxflow.lua") or require("kh2sora.core.fxflow")
local byte, char, sub, floor = string.byte, string.char, string.sub, math.floor

local Store = {}
local MAGIC, HEAD = "KFF1", 18
local FIELDS = { "tk", "n1p", "n1c", "n1f", "j1", "n2p", "n2c", "n2f", "j2" }

local function u16(v) return char(v % 256, floor(v / 256) % 256) end
local function u32(v)
	v = v % 4294967296
	return char(v % 256, floor(v / 256) % 256, floor(v / 65536) % 256, floor(v / 16777216))
end
local function r16(s, q) local a, b = byte(s, q, q + 1) return a + b * 256 end
local function r32(s, q) local a, b, c, d = byte(s, q, q + 3) return a + b * 256 + c * 65536 + d * 16777216 end
local function nothing() end

function Store.key(E, crc, pause)
	pause = pause or nothing
	local seen, out, last = {}, {}, nil
	local function of(s)
		if not s then return "-" end
		local k = seen[s]
		if not k then
			k = tostring(crc(s))
			seen[s] = k
			pause()
		end
		return k
	end
	for f, fr in ipairs(E.frames) do
		local l = {}
		for j, b in ipairs(fr.batches) do
			local push = b.push
			if type(push) == "table" then push = table.concat(push, ",") end
			l[j] = ("%s %s %s %d %s %s %s %s %.9g %.9g %.9g %s"):format(tostring(b.tex), tostring(b.blend), tostring(b.flags), b.n, of(b.p), of(b.c), of(b.a), of(b.f), b.q[1], b.q[2], b.q[3],
				tostring(push))
		end
		local t = table.concat(l, "|")
		out[f] = t == last and "=" or t
		last = t
		if f % 32 == 0 then pause() end
	end
	return tonumber(crc(table.concat(out, "\n"))) % 4294967296
end

-- where the strings p, c, f lie in a frame -> 1, batch | 2, group | nil
local function find(frame, groups, p, c, f)
	for k, b in ipairs(frame.batches) do if b.p == p and b.c == c and b.f == f then return 1, k end end
	for k, g in ipairs(groups()) do if g.p == p and g.c == c and g.f == f then return 2, k end end
end
local function whole(E) return E.count == nil or #E.frames == E.count end
local function grouped(E) -- a frame's groups, kept for the last few asked for
	local list = {}
	return function(f)
		if not list[f] then
			for k in pairs(list) do if k < f - 2 or k > f + 2 then list[k] = nil end end
			list[f] = FxFlow.groups(E.frames[f])
		end
		return list[f]
	end
end

function Store.write(E, key, crc, pause)
	pause = pause or nothing
	if not whole(E) then return nil, "cut" end
	local out, n, groups, count = {}, 0, grouped(E), #E.frames
	for f = 1, count do
		if #E.frames ~= count then return nil, "cut" end
		for j, b in ipairs(E.frames[f].batches) do
			if b.tk then
				n = n + 1
				local tk = b.tk
				out[#out + 1] = u16(f) .. char(j) .. (type(tk) == "string" and "\1" .. tk or "\0" .. char(tk))
				for s = 1, 2 do
					local p, c, d, at = b["n" .. s .. "p"], b["n" .. s .. "c"], b["n" .. s .. "f"], b["j" .. s]
					if not p then
						out[#out + 1] = "\0"
					else
						local to = E.frames[f + s]
						local kind, k = nil, nil
						if to then kind, k = find(to, function() return groups(f + s) end, p, c, d) end
						if not kind then return nil, "lost" end
						out[#out + 1] = char(kind, k) .. (type(at) == "string" and "\1" .. at or "\0" .. u32(at))
					end
				end
				pause()
			end
		end
	end
	if #E.frames ~= count then return nil, "cut" end
	local rest = u32(E.flowBytes or 0) .. u32(n) .. table.concat(out)
	return MAGIC .. u16(FxFlow.RULES) .. u32(key) .. u32(#rest) .. u32(tonumber(crc(rest))) .. rest
end

function Store.read(E, s, key, crc, pause)
	pause = pause or nothing
	if type(s) ~= "string" or #s < HEAD + 8 or sub(s, 1, 4) ~= MAGIC then return nil, "broken" end
	if r16(s, 5) ~= FxFlow.RULES or r32(s, 7) ~= key then return nil, "old" end
	local rest = sub(s, HEAD + 1)
	if r32(s, 11) ~= #rest or r32(s, 15) ~= tonumber(crc(rest)) % 4294967296 then return nil, "broken" end
	pause()
	if E.flow or not whole(E) then return nil, "cut" end
	local q, count, groups, set = 9, #E.frames, grouped(E), {}
	local size = #rest
	for _ = 1, r32(rest, 5) do
		if #E.frames ~= count or E.flow then return nil, "cut" end
		if q + 4 > size then return nil, "broken" end
		local f, j, kind = r16(rest, q), byte(rest, q + 2, q + 3)
		local b = E.frames[f] and E.frames[f].batches[j]
		if not b then return nil, "broken" end
		local tris = floor(b.n / 3)
		local r = { b }
		q = q + 4
		if kind == 1 then r[2], q = sub(rest, q, q + tris - 1), q + tris else r[2], q = byte(rest, q), q + 1 end
		for i = 1, 2 do
			local where = byte(rest, q)
			q = q + 1
			if where ~= 0 then
				local k, many = byte(rest, q, q + 1)
				local to = E.frames[f + i]
				local from = to and k and (where == 1 and to.batches[k] or where == 2 and groups(f + i)[k])
				if not from then return nil, "broken" end
				q = q + 2
				local o = i * 4 - 1
				r[o], r[o + 1], r[o + 2] = from.p, from.c, from.f or false
				if many == 1 then
					r[o + 3], q = sub(rest, q, q + 2 * tris - 1), q + 2 * tris
				else
					if q + 3 > size then return nil, "broken" end
					local v = r32(rest, q)
					r[o + 3], q = v >= 2147483648 and v - 4294967296 or v, q + 4
				end
			end
		end
		if q > size + 1 then return nil, "broken" end
		set[#set + 1] = r
		pause()
	end
	if q ~= size + 1 then return nil, "broken" end
	if #E.frames ~= count or E.flow then return nil, "cut" end
	for _, r in ipairs(set) do -- (all at once: a drawn frame never sees half of it)
		local b = r[1]
		b.tk, b.n1p, b.n1c, b.n1f, b.j1 = r[2], r[3], r[4], r[5] or nil, r[6]
		b.n2p, b.n2c, b.n2f, b.j2 = r[7], r[8], r[9] or nil, r[10]
	end
	E.flowBytes = r32(rest, 1)
	E.flow, E.bytes = true, (E.bytes or 0) + E.flowBytes
	return true
end

function Store.same(A, B)
	if #A.frames ~= #B.frames then return nil, "frames" end
	for f, fr in ipairs(A.frames) do
		for j, a in ipairs(fr.batches) do
			local b = B.frames[f].batches[j]
			for _, k in ipairs(FIELDS) do if not b or a[k] ~= b[k] then return nil, ("frame %d batch %d %s"):format(f, j, k) end end
		end
	end
	if A.bytes ~= B.bytes then return nil, "bytes" end
	return true
end

function Store.bare(E)
	local o = {}
	for k, v in pairs(E) do o[k] = v end
	o.bytes, o.flow, o.flowBytes, o.frames = (E.bytes or 0) - (E.flowBytes or 0), nil, nil, {}
	for f, fr in ipairs(E.frames) do
		local l = {}
		for j, b in ipairs(fr.batches) do
			local c = {}
			for k, v in pairs(b) do c[k] = v end
			for _, k in ipairs(FIELDS) do c[k] = nil end
			l[j] = c
		end
		o.frames[f] = { batches = l }
	end
	return o
end

return Store
