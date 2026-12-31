-- KH2 Drive form effect packs (formfx job): the reader of data_static/kh2sora/fx/<pack>.dat (format: builder/gmod/fxpack.py
-- docstring, "KFX1"). Pure: no GMod globals; the caller reads the file and gives the LZMA decompressor.
-- Under GMod: local FxPack = include("kh2sora/core/fxpack.lua"); tests: require("kh2sora.core.fxpack").
--   FxPack.index(s, size) -> idx | nil, err      s = the pack file's bytes (file.Read(path, "GAME"): binary-safe)
--       idx = { version = 1, names = { "valor.0", ... } (pack order), entries = { [name] = { off, len, method, raw } } }
--       size (fxsmooth, optional) = the file's length when s is only its beginning; "more" as the error = s ends inside the index
--   FxPack.payload(s, ent, decompress, pause) -> bytes | nil, err   method 0 = stored; method 1 = LZMA: decompress(block) must
--       return the raw bytes (GMod: util.Decompress); method 2 = { u32 length, LZMA block } chunks of 512 KB raw, pause()
--       after each; the length is checked against ent.raw
--   FxPack.decode(p) -> E | nil, err   one element as core/fxplay.lua plays it:
--       E = { bound = true|nil, loop = true|nil, bone = n, recorded = n|nil,
--             frames = { { batches = { { tex = "fx3"|nil, blend = 0|1|2|3|4, flags = n, n = vertices, p = string, c = string, q = Q } } } } }
--       flags = the recording's (1 a billboard) + 16 = drawn over everything, 32 = only what faces the eye (cl_fx.lua); E.over = true when a frame so far has such a batch
--       PACKED (memory; gen/fx.lua's elements keep their plain `verts` tables): p = 10 bytes per vertex (x,y,z,ox,oy as
--       little endian u16, two's complement), c = 8 bytes per vertex (u,v u16, r,g,b,a); Q = { positions, offsets, uv } cm (1)
--       per step, one table per element. Lua keeps equal strings once, so the recording's repeated frames (every frame is
--       there twice) and unchanged colours cost nothing: 131 -> 8 bytes of memory per recorded vertex (measured, all seven forms).
--       up = {x,y,z} (D-BOSS-85): the axis its upright batches (flag 4) turn about, their oy is then the way FORWARD (core/fxplay.lua
--       turned); a pack from before has none and is drawn as before
--       f = 2 bytes a vertex (i16, in the offsets' step): how far a plain billboard's corner goes away from the camera (FX.draw_batch, D-BOSS-87) | nil
--       a (batch flag 128) = 1 byte a vertex: how long it has been left behind, in quarters of a 60 Hz frame (core/fxplay.lua left_behind); E.aged =
--       some batch has it. b.per = 2: these are halves (element flag 64, D-BOSS-271) | nil. A ribbon (batch flag 8): x,y,z = its line, ox = the width across its way (signed), oy = 0 (FX.draw_batch)
--   FxPack.verts(b) -> { x,y,z, ox,oy, u,v, r,g,b,a, ... }   a packed batch as gen/fx.lua's flat table (tests, tools)
--   FxPack.decode(p, pause, every): pause() is called about every `every` values (SLICE) so a coroutine can stop in the
--       middle (master review I5: master.20 alone holds about 0.8 M vertices); nil = in one go
--   FxPack.element(s, name, decompress, idx, pause, every) -> E | nil, err   index (or the given idx) + payload + decode;
--       pause also runs after the decompress (a block is one uncut call: at most 512 KB raw)
--       pause(E) gets the element as far as it is: E.frames holds the whole frames so far, E.count how many there will be, E.bytes
--       fxsmooth: s may also be a function (offset, length) -> bytes (a file read piece by piece, needs idx), and the chunks of method 2
--       are decompressed one by one as the decode comes to them: the whole payload (14 MB for master.20) is never one string.
--       E.bytes = the size of the strings the element holds (what it costs in memory, about)
-- Values: x,y,z,ox,oy,u,v = i16 * q / 65536 (q per element: positions / offsets / uv), colours exact 0..255; a delta batch
-- (mode 1) adds to the same batch of the previous frame mod 65536 (DATA layout: builder/gmod/fxpack.py).
local byte, sub, char, rep = string.byte, string.sub, string.char, string.rep
local concat, unpack = table.concat, unpack or table.unpack
local floor = math.floor

local FxPack = {}
local MAGIC = "KFX1"
local Q_ONE = 65536
local SLICE = 4096 -- values (i16 or colour quads) between two pauses: well under 1 ms (ours)

local function u16(s, q)
	local a, b = byte(s, q, q + 1)
	return a + b * 256
end

local function i16(s, q)
	local v = u16(s, q)
	if v >= 32768 then v = v - 65536 end
	return v
end

local function u32(s, q)
	local a, b, c, d = byte(s, q, q + 3)
	return a + b * 256 + c * 65536 + d * 16777216
end

function FxPack.index(s, size)
	if type(s) ~= "string" or sub(s, 1, 4) ~= MAGIC then return nil, "not a KFX1 pack" end
	local version, n = u16(s, 5), u16(s, 7)
	if version ~= 1 then return nil, "pack version " .. version end
	local q = 9
	local idx = { version = version, names = {}, entries = {} }
	for i = 1, n do
		local ln = byte(s, q)
		if not ln or q + ln + 13 > #s then return nil, size and #s < size and "more" or "truncated index" end
		local name = sub(s, q + 1, q + ln)
		q = q + 1 + ln
		local e = { off = u32(s, q), len = u32(s, q + 4), method = byte(s, q + 8), raw = u32(s, q + 9) }
		q = q + 13
		if e.off + e.len > (size or #s) then return nil, "truncated block " .. name end
		idx.names[i] = name
		idx.entries[name] = e
	end
	return idx
end

-- the chunks of a method 2 block one by one: more() -> raw bytes | nil (the end) ; nil, err
local function chunks(read, ent, decompress)
	local q, raw = 0, 0
	return function()
		if q >= ent.len then
			if raw ~= ent.raw then return nil, "length " .. raw .. " ~= " .. ent.raw end
			return nil
		end
		local h = q + 4 <= ent.len and read(ent.off + q, 4)
		if type(h) ~= "string" or #h < 4 then return nil, "truncated chunk" end
		local ln = u32(h, 1)
		local b = q + 4 + ln <= ent.len and read(ent.off + q + 4, ln)
		if type(b) ~= "string" or #b < ln then return nil, "truncated chunk" end
		q = q + 4 + ln
		local c = decompress(b)
		if type(c) ~= "string" then return nil, "decompress failed" end
		raw = raw + #c
		return c
	end
end

function FxPack.payload(s, ent, decompress, pause)
	local b = sub(s, ent.off + 1, ent.off + ent.len)
	if ent.method == 1 then
		if not decompress then return nil, "LZMA block and no decompressor" end
		b = decompress(b)
		if type(b) ~= "string" then return nil, "decompress failed" end
	elseif ent.method == 2 then
		if not decompress then return nil, "LZMA block and no decompressor" end
		local q, parts = 1, {}
		while q <= #b do
			if q + 3 > #b then return nil, "truncated chunk" end
			local ln = u32(b, q)
			if q + 3 + ln > #b then return nil, "truncated chunk" end
			local c = decompress(sub(b, q + 4, q + 3 + ln))
			if type(c) ~= "string" then return nil, "decompress failed" end
			parts[#parts + 1] = c
			q = q + 4 + ln
			if pause then pause() end
		end
		b = table.concat(parts)
	elseif ent.method ~= 0 then
		return nil, "unknown method " .. tostring(ent.method)
	end
	if #b ~= ent.raw then return nil, "length " .. #b .. " ~= " .. ent.raw end
	return b
end

-- planes -> the packed strings, RUN vertices per piece (string.char takes all their bytes at once)
local RUN = 400
local out = {} -- reused
local function pack_pos(pl, n, did)
	local parts, np = {}, 0
	local px, py, pz, pox, poy = pl[1], pl[2], pl[3], pl[4], pl[5]
	for from = 1, n, RUN do
		local to, o = math.min(from + RUN - 1, n), 0
		for i = from, to do
			local x, y, z, ox, oy = px[i], py[i], pz[i], pox[i], poy[i]
			out[o + 1], out[o + 2] = x % 256, floor(x / 256)
			out[o + 3], out[o + 4] = y % 256, floor(y / 256)
			out[o + 5], out[o + 6] = z % 256, floor(z / 256)
			out[o + 7], out[o + 8] = ox % 256, floor(ox / 256)
			out[o + 9], out[o + 10] = oy % 256, floor(oy / 256)
			o = o + 10
		end
		local s = char(unpack(out, 1, o))
		did(3 * RUN)
		if n <= RUN then return s end
		np = np + 1
		parts[np] = s
	end
	return concat(parts)
end

local function pack_uvc(pl, col, n, did)
	local parts, np = {}, 0
	local pu, pv = pl[6], pl[7]
	for from = 1, n, RUN do
		local to, o = math.min(from + RUN - 1, n), 0
		for i = from, to do
			local u, v = pu[i], pv[i]
			out[o + 1], out[o + 2] = u % 256, floor(u / 256)
			out[o + 3], out[o + 4] = v % 256, floor(v / 256)
			out[o + 5], out[o + 6], out[o + 7], out[o + 8] = byte(col, i), byte(col, n + i), byte(col, 2 * n + i), byte(col, 3 * n + i)
			o = o + 8
		end
		local s = char(unpack(out, 1, o))
		did(3 * RUN)
		if n <= RUN then return s end
		np = np + 1
		parts[np] = s
	end
	return concat(parts)
end

function FxPack.decode(p, pause, every, more)
	every = every or SLICE
	-- are the k bytes of s from a all zero? (Lua keeps equal strings once: cut out of s they are the string kept here, nothing new. The
	-- looks at a few of them first spare the cut for most that changed)
	local zeros = {}
	local function all_zero(s, a, k)
		for i = 0, k - 1, math.max(1, floor(k / 16)) do if byte(s, a + i) ~= 0 then return false end end
		local z = zeros[k]
		if not z then
			z = rep("\0", k)
			zeros[k] = z
		end
		return sub(s, a, a + k - 1) == z
	end
	local q, held, fail = 1, 0, nil
	local E -- given to pause: a boss's large effects play while they are decoded (core/bossfxload.lua)
	-- the next k bytes from q are in p. A chunk is read where it lies; only what lies across two of them is joined (np, nq = the
	-- chunk that goes on behind such a piece)
	local np, nq
	local function fill(k)
		if q + k - 1 <= #p then return true end
		if np and q > #p then
			p, q, np = np, nq, nil
			if q + k - 1 <= #p then return true end
		end
		local rest = sub(p, q)
		while #rest < k do
			local c, at = np, nq
			np = nil
			if not c then
				if not more then break end
				local err
				c, err = more()
				if not c then
					more, fail = nil, err
					break
				end
				at = 1
				if pause then
					p, q = rest, 1
					pause(E)
				end
			end
			local need = k - #rest
			if #c - at + 1 <= need then
				rest = rest .. sub(c, at)
			elseif need == k then -- nothing left of the last one
				p, q = c, at
				return true
			else
				rest, np, nq = rest .. sub(c, at, at + need - 1), c, at + need
			end
		end
		p, q = rest, 1
		return #p >= k
	end
	if more then
		p = ""
		fill(18)
		if fail then return nil, fail end
	end
	local work = 0
	local function did(k)
		work = work + k
		if pause and work >= every then
			work = 0
			pause(E)
		end
	end
	if type(p) ~= "string" or #p < 18 then return nil, "short payload" end
	local flags = byte(p, 1)
	local bone = i16(p, 2)
	local nf = u16(p, 4)
	q = 6
	E = { bone = bone, frames = {}, count = nf }
	if flags % 2 == 1 then E.bound = true end
	if floor(flags / 2) % 2 == 1 then E.loop = true end
	if floor(flags / 8) % 2 == 1 then E.aged = true end
	local per = floor(flags / 64) % 2 == 1 and 2 or nil
	if floor(flags / 32) % 2 == 1 then E.half = true end -- KH2's own colours, 128 = full (cl_fx.lua matFor)
	if floor(flags / 4) % 2 == 1 then
		E.recorded = u16(p, q)
		q = q + 2
	end
	if floor(flags / 16) % 2 == 1 then
		if not fill(19) then return nil, fail or "short payload" end
		E.up = { x = i16(p, q) / 32767, y = i16(p, q + 2) / 32767, z = i16(p, q + 4) / 32767 }
		q = q + 6
	end
	local qp, qo, qu = u32(p, q) / Q_ONE, u32(p, q + 4) / Q_ONE, u32(p, q + 8) / Q_ONE
	q = q + 12
	local nt = byte(p, q)
	q = q + 1
	local texs = {}
	for i = 1, nt do
		local ln = fill(1) and byte(p, q) or 0
		if not fill(1 + ln) then return nil, fail or "short payload" end
		texs[i] = sub(p, q + 1, q + ln)
		q = q + 1 + ln
	end
	local scale = { qp, qo, qu }
	-- st[j] = batch j of the previous frame: n, pl = its 7 planes as numbers (the arrays are reused), p / c its packed strings,
	-- col = its raw colour bytes. Nothing of it stays after the decode.
	local st, shifts = {}, {}
	for f = 1, nf do
		if not fill(2) then return nil, fail or "truncated frame " .. f end
		local nb = u16(p, q)
		q = q + 2
		local batches = {}
		for j = 1, nb do
			if not fill(8) then return nil, fail or "truncated frame " .. f end
			local ti, bl, fl = byte(p, q, q + 2)
			local n = u32(p, q + 3)
			local mode, push = byte(p, q + 7), nil
			q = q + 8
			local deep = mode >= 8
			if deep then mode = mode - 8 end
			if mode >= 4 then -- or shifted so along the owner's axes
				if not fill(6) then return nil, fail or "truncated frame " .. f end
				local key = sub(p, q, q + 5)
				push = shifts[key]
				if not push then
					push = {}
					for k = 1, 3 do
						local w = u16(p, q + 2 * k - 2)
						push[k] = w >= 32768 and w - 65536 or w
					end
					shifts[key] = push
				end
				mode, q = mode - 4, q + 6
			elseif mode >= 2 then -- how much further from the eye it counts in depth, cm
				if not fill(1) then return nil, fail or "truncated frame " .. f end
				push, mode, q = byte(p, q), mode - 2, q + 1
				if push > 127 then push = push - 256 end
			end
			local aged = floor(fl / 128) % 2 == 1
			if not fill(((aged and 19 or 18) + (deep and 2 or 0)) * n) then return nil, fail or "truncated frame " .. f end
			local e = st[j]
			local delta = mode == 1
			if delta and not (e and e.n == n) then return nil, "delta batch without its previous batch" end
			if not e then
				e = { pl = { {}, {}, {}, {}, {}, {}, {} } }
				st[j] = e
			end
			-- a delta of only zeros = unchanged
			local newp = not (delta and all_zero(p, q, 10 * n))
			local newuv = not (delta and all_zero(p, q + 10 * n, 4 * n))
			local col = sub(p, q + 14 * n, q + 18 * n - 1)
			for k = newp and 1 or 6, newuv and 7 or 5 do
				local pl, o = e.pl[k], q + 2 * n * (k - 1) - 2
				for from = 1, n, every do -- in slices
					local to = math.min(from + every - 1, n)
					for i = from, to do
						local lo, hi = byte(p, o + 2 * i, o + 2 * i + 1)
						local w = lo + hi * 256
						if delta then w = (w + pl[i]) % 65536 end
						pl[i] = w
					end
					did(to - from + 1)
				end
			end
			if newp then
				e.p = pack_pos(e.pl, n, did)
				held = held + #e.p
			end
			if newuv or col ~= e.col then
				e.c = pack_uvc(e.pl, col, n, did)
				held = held + #e.c
			end
			e.n, e.col = n, col
			did(1)
			q = q + 18 * n
			local a
			if aged then
				a = sub(p, q, q + n - 1)
				q = q + n
				if a ~= e.a then held = held + n end
			end
			e.a = a
			local deeper
			if deep then
				deeper = sub(p, q, q + 2 * n - 1)
				q = q + 2 * n
				if deeper ~= e.f then held = held + 2 * n end
			end
			e.f = deeper
			if floor(fl / 16) % 2 == 1 then E.over = true end
			batches[j] = { tex = ti ~= 255 and texs[ti + 1] or nil, blend = bl, flags = fl, n = n, p = e.p, c = e.c, a = a, per = a and per, f = deeper, q = scale, push = push }
		end
		for j = nb + 1, #st do st[j].n = nil end -- not in this frame: no delta may follow it
		E.frames[f] = { batches = batches }
		E.bytes = held
	end
	if more then -- the end: the length is checked there
		local c, err = more()
		if c or err then return nil, err or "data after the last frame" end
	end
	E.bytes = held
	return E
end

function FxPack.verts(b)
	local v, qp, qo, qu = {}, b.q[1], b.q[2], b.q[3]
	local sc = { qp, qp, qp, qo, qo, qu, qu }
	for i = 0, b.n - 1 do
		for k = 1, 7 do
			local w
			if k <= 5 then w = i16(b.p, i * 10 + 2 * k - 1) else w = i16(b.c, i * 8 + 2 * (k - 5) - 1) end
			v[#v + 1] = w * sc[k]
		end
		for k = 5, 8 do v[#v + 1] = byte(b.c, i * 8 + k) end
	end
	return v
end

function FxPack.element(s, name, decompress, idx, pause, every)
	local err
	if not idx then
		idx, err = FxPack.index(type(s) == "string" and s or "")
		if not idx then return nil, err end
	end
	local ent = idx.entries[name]
	if not ent then return nil, "no element " .. tostring(name) end
	local read = s
	if type(s) == "string" then read = function(off, len) return sub(s, off + 1, off + len) end end
	if ent.method == 2 and decompress then return FxPack.decode("", pause, every, chunks(read, ent, decompress)) end
	if type(s) ~= "string" then
		s = read(ent.off, ent.len)
		if type(s) ~= "string" or #s < ent.len then return nil, "truncated block" end
		ent = { off = 0, len = ent.len, method = ent.method, raw = ent.raw }
		if pause then pause() end
	end
	local p
	p, err = FxPack.payload(s, ent, decompress, pause)
	if not p then return nil, err end
	if pause then pause() end
	return FxPack.decode(p, pause, every)
end

return FxPack
