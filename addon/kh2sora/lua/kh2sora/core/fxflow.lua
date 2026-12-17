-- Form effects drawn between KH2's steps (fxsmooth job, kh2sora_fx_smooth): which vertex of one recorded frame is which vertex of
-- the next, and what of it may be blended. Pure, no GMod globals. Drawing only: KH2's own steps stay the truth.
-- Under GMod: local FxFlow = include("kh2sora/core/fxflow.lua").
-- KH2 steps its particles at 30 Hz, each particle group from its own start (EXE); the packs hold 60 frames a second, so a
-- group's values stand for two frames, some groups changing on the odd frames and some on the even ones (measured: one element often
-- holds both, and a dot's place can change on one and its size on the other). So the step is found per triangle and per value group.
-- The next step is already known (a recording), so nothing is delayed: on the frame where KH2 shows a step the same values are
-- shown, and from there they run to the next step's, reached when KH2 shows it.
--   FxFlow.build(E, pause) -> st   E = a packed element (core/fxpack.lua). Gives its batches b.tp / b.tc = the packed strings of where every
--       vertex of b goes (the same 10 + 8 bytes; the same string as a later frame's where nothing was born or died) and b.tk =
--       one byte per triangle (or one number when they are all the same): place + 4 x offset + 16 x colour + 64 x uv, each 0 =
--       stays, 1 = the first half of a step (0 -> 1/2), 2 = the second half (1/2 -> 1), 3 = a step of one frame (0 -> 1).
--       b.tk nil = the batch only steps. E.flow = true at the end; pause() is called often (a coroutine's yield). st = counts
--       { tris, paired, moved, blended, bytes = the new strings } for the tests and the tools; E.bytes grows by bytes.
--   FxFlow.packed(e) -> E   a plain element of gen/fx.lua (the sparks) in the packed form, made once
--   FxFlow.W = { [class] = { from, slope } }: the weight in a frame = from + slope x (the frame's fraction)
-- A triangle has a partner only when its group (same texture and blend) goes on, the order of the triangles is kept, its texture
-- triangle has the same shape and it lies where its own last step or the limit says. No partner = born or dying: it steps.
-- Ours (no KH2 source): the limits below. A picture of a flipbook, a sprite that changes size more than 2 x in a step (KH2's
-- twinkle) and a texture jump are never blended.
local byte, char, floor, abs, sqrt = string.byte, string.char, math.floor, math.abs, math.sqrt
local concat, unpack = table.concat, unpack or table.unpack

local FxFlow = {}
FxFlow.W = { [0] = { 0, 0 }, { 0, 0.5 }, { 0.5, 0.5 }, { 0, 1 } }

local FAR = 160      -- cm a step, the longest move of a triangle whose last step is not known (DATA fxrec: the rings' 140)
local GAP = 80       -- cm, what a birth or a death costs against a move when the triangles are lined up
local NEAR = 25      -- cm, surely the same triangle
local CELLS = 60000  -- the largest line-up table; longer lists go by runs
local UV_SHAPE = 0.012
local UV_SPRITE, UV_MESH = 0.2, 0.45 -- the fastest texture scroll a step

-- ---- a batch as numbers ----
-- pos[i * 5 + 1 ..] = x, y, z, ox, oy; col[i * 6 + 1 ..] = u, v, r, g, b, a (i16 / u8); kept per packed string while in use
local function read_pos(p, n, pause)
	local t, o = {}, 0
	for i = 0, n - 1 do
		local a1, a2, a3, a4, a5, a6, a7, a8, a9, a10 = byte(p, i * 10 + 1, i * 10 + 10)
		a1, a3, a5, a7, a9 = a1 + a2 * 256, a3 + a4 * 256, a5 + a6 * 256, a7 + a8 * 256, a9 + a10 * 256
		if a1 >= 32768 then a1 = a1 - 65536 end
		if a3 >= 32768 then a3 = a3 - 65536 end
		if a5 >= 32768 then a5 = a5 - 65536 end
		if a7 >= 32768 then a7 = a7 - 65536 end
		if a9 >= 32768 then a9 = a9 - 65536 end
		t[o + 1], t[o + 2], t[o + 3], t[o + 4], t[o + 5] = a1, a3, a5, a7, a9
		o = o + 5
		if i % 512 == 511 then pause() end
	end
	return t
end

local function read_col(c, n, pause)
	local t, o = {}, 0
	for i = 0, n - 1 do
		local a1, a2, a3, a4, r, g, b, a = byte(c, i * 8 + 1, i * 8 + 8)
		a1, a3 = a1 + a2 * 256, a3 + a4 * 256
		if a1 >= 32768 then a1 = a1 - 65536 end
		if a3 >= 32768 then a3 = a3 - 65536 end
		t[o + 1], t[o + 2], t[o + 3], t[o + 4], t[o + 5], t[o + 6] = a1, a3, r, g, b, a
		o = o + 6
		if i % 512 == 511 then pause() end
	end
	return t
end

-- the batches of a frame that follow each other with one texture and blend are one list (the recording cuts it where the billboard flag
-- changes, so the cut moves from step to step): { tex, blend, flags = without that bit, n, p, c, q, bill, parts = { batch... } }
local function groups(frame)
	local out, g = {}, nil
	for _, b in ipairs(frame.batches) do
		local fl = b.flags or 0
		local bill = fl % 2
		if g and g.tex == b.tex and g.blend == b.blend and g.flags == fl - bill then
			g.n, g.p, g.c = g.n + b.n, g.p .. b.p, g.c .. b.c
			g.bill = math.max(g.bill, bill)
			g.parts[#g.parts + 1] = b
		else
			g = { tex = b.tex, blend = b.blend, flags = fl - bill, n = b.n, p = b.p or "", c = b.c or "", q = b.q, bill = bill, parts = { b } }
			out[#out + 1] = g
		end
	end
	return out
end

-- view of a group: { b, m = triangles, pos, col, quads, sprite }
local function view(b, prev, pause)
	local v = { b = b, m = floor(b.n / 3) }
	for _, w in ipairs(prev) do -- the same string as a frame before: the same numbers
		if w.b.p == b.p then v.pos, v.sprite = w.pos, w.sprite end
		if w.b.c == b.c then v.col = w.col end
		if v.pos and v.col and w.b.p == b.p and w.b.c == b.c then v.quads = w.quads end
	end
	v.pos = v.pos or read_pos(b.p, b.n, pause)
	v.col = v.col or read_col(b.c, b.n, pause)
	if v.sprite == nil then
		v.sprite = false
		if b.bill == 1 then
			for i = 0, b.n - 1 do
				if v.pos[i * 5 + 4] ~= 0 or v.pos[i * 5 + 5] ~= 0 then v.sprite = true break end
			end
		end
	end
	if v.quads == nil then -- every pair of triangles is one quad (two shared corners)
		v.quads = b.n % 6 == 0
		local pos, col = v.pos, v.col
		for q = 0, (v.quads and b.n / 6 or 0) - 1 do
			local shared = 0
			for i = q * 6 + 3, q * 6 + 5 do
				for j = q * 6, q * 6 + 2 do
					local a, c, d, e = i * 5, j * 5, i * 6, j * 6
					if pos[a + 1] == pos[c + 1] and pos[a + 2] == pos[c + 2] and pos[a + 3] == pos[c + 3] and pos[a + 4] == pos[c + 4]
						and pos[a + 5] == pos[c + 5] and col[d + 1] == col[e + 1] and col[d + 2] == col[e + 2] then
						shared = shared + 1
						break
					end
				end
			end
			if shared < 2 then v.quads = false break end
		end
	end
	return v
end

-- ---- lining up ----
-- which group of the next frame goes on from each batch: the same texture / blend / flags in order, the likest vertex counts
local function pair_batches(A, B)
	local na, nb, best, from = #A, #B, {}, {}
	for i = 0, na do best[i] = { [0] = 0 } from[i] = {} end
	for j = 0, nb do best[0][j] = 0 end
	for i = 1, na do
		for j = 1, nb do
			local a, b, s, w = A[i], B[j], best[i - 1][j], 1
			if best[i][j - 1] > s then s, w = best[i][j - 1], 2 end
			if a.tex == b.tex and a.blend == b.blend and a.flags == b.flags then
				local hi = math.max(a.n, b.n, 1)
				local k = best[i - 1][j - 1] + 2 - abs(a.n - b.n) / hi + (a.p == b.p and 0.5 or 0)
				if k > s then s, w = k, 3 end
			end
			best[i][j], from[i][j] = s, w
		end
	end
	local out, i, j = {}, na, nb
	while i > 0 and j > 0 do
		local w = from[i][j]
		if w == 3 then
			out[i] = j
			i, j = i - 1, j - 1
		elseif w == 1 then i = i - 1 else j = j - 1 end
	end
	return out
end

local INF = 1e9
local best, take = {}, {} -- the line-up table (reused)

-- map[i] = the triangle of B (1-based) that triangle i of A becomes, 0 = none; true = every one its own number.
-- vel = the last step of A's triangles {x, y, z, ...} (pack units) or nil
local function pair_tris(A, B, q, vel, pause)
	if A.m == 0 or B.m == 0 then return nil end
	if A.b.p == B.b.p and A.b.c == B.b.c then return true end
	local cell = (A.quads and B.quads) and 2 or 1
	local n, m = A.m / cell, B.m / cell
	local ap, bp, ac, bc, qp, qu = A.pos, B.pos, A.col, B.col, q[1], q[3]
	local lim = UV_SHAPE / qu
	local same = n == m
	-- the cost of i -> j (0-based cells): INF = another picture, else cm away from where it should be
	local function cost(i, j)
		local a, b = i * cell * 18, j * cell * 18
		for k = 6, 12, 6 do -- the texture triangle's shape
			if abs((ac[a + k + 1] - ac[a + 1]) - (bc[b + k + 1] - bc[b + 1])) > lim
				or abs((ac[a + k + 2] - ac[a + 2]) - (bc[b + k + 2] - bc[b + 2])) > lim then return INF end
		end
		a, b = i * cell * 15, j * cell * 15
		local x = (bp[b + 1] - ap[a + 1] + bp[b + 6] - ap[a + 6] + bp[b + 11] - ap[a + 11]) / 3
		local y = (bp[b + 2] - ap[a + 2] + bp[b + 7] - ap[a + 7] + bp[b + 12] - ap[a + 12]) / 3
		local z = (bp[b + 3] - ap[a + 3] + bp[b + 8] - ap[a + 8] + bp[b + 13] - ap[a + 13]) / 3
		local d = sqrt(x * x + y * y + z * z) * qp
		local o = i * cell * 3
		if vel and vel[o + 1] and d > 0 then
			x, y, z = x - vel[o + 1], y - vel[o + 2], z - vel[o + 3]
			d = math.min(d, sqrt(x * x + y * y + z * z) * qp)
		end
		return d
	end
	local map, n0, m0 = {}, n, m
	for i = 1, A.m do map[i] = 0 end
	local function put(i, j)
		for c = 1, cell do map[i * cell + c] = j * cell + c end
	end
	-- a solid shape with every triangle still there: its own numbers
	if same then
		local ok, sum, worst = true, 0, 0
		for i = 0, n - 1 do
			local c = cost(i, i)
			if c >= INF then ok = false break end
			sum, worst = sum + c, math.max(worst, c)
			if i % 64 == 63 then pause() end
		end
		if ok and (not A.sprite or worst <= NEAR or sum / n <= NEAR and worst <= GAP) and worst <= 3 * FAR then return true end
	end
	-- the surely equal ends
	local lo = 0
	while lo < n and lo < m and cost(lo, lo) <= NEAR do
		put(lo, lo)
		lo = lo + 1
		if lo % 64 == 63 then pause() end
	end
	while n > lo and m > lo and cost(n - 1, m - 1) <= NEAR do
		put(n - 1, m - 1)
		n, m = n - 1, m - 1
		if n % 64 == 63 then pause() end
	end
	local w, h = m - lo, n - lo
	if w > 0 and h > 0 and w * h <= CELLS then
		local s = w + 1
		for j = 0, w do best[j] = j * GAP end
		for i = 1, h do
			best[i * s] = i * GAP
			for j = 1, w do
				local k = i * s + j
				local b, t = best[k - s] + GAP, 1
				if best[k - 1] + GAP < b then b, t = best[k - 1] + GAP, 2 end
				local c = cost(lo + i - 1, lo + j - 1)
				if c <= FAR and best[k - s - 1] + c < b then b, t = best[k - s - 1] + c, 3 end
				best[k], take[k] = b, t
			end
			if i * w % 128 < w then pause() end
		end
		local i, j = h, w
		while i > 0 and j > 0 do
			local t = take[i * s + j]
			if t == 3 then
				put(lo + i - 1, lo + j - 1)
				i, j = i - 1, j - 1
			elseif t == 1 then i = i - 1 else j = j - 1 end
		end
	elseif w > 0 and h > 0 then -- a long list: run by run, the smallest jump after which three in a row fit
		local i, j, work = lo, lo, 0
		local function fits(a, b)
			for k = 0, 2 do
				if a + k < n and b + k < m and cost(a + k, b + k) > FAR / 2 then return false end
			end
			return a < n and b < m
		end
		while i < n and j < m do
			if cost(i, j) <= FAR / 2 then
				put(i, j)
				i, j = i + 1, j + 1
			else
				local found = false
				for sum = 1, 48 do
					for a = 0, sum do
						if fits(i + a, j + sum - a) then i, j, found = i + a, j + sum - a, true break end
					end
					work = work + sum
					if work > 64 then work = 0 pause() end
					if found then break end
				end
				if not found then i, j = i + 1, j + 1 end
			end
			work = work + 1
			if work > 64 then work = 0 pause() end
		end
	end
	-- far off beside the rest of its group: a dying one lined up with a new one
	local costs, k = {}, 0
	for i = 1, A.m, cell do
		if map[i] > 0 then k = k + 1 costs[k] = cost((i - 1) / cell, (map[i] - 1) / cell) end
	end
	table.sort(costs)
	local usual = 4 * (costs[math.ceil(k / 2)] or 0)
	for i = 1, A.m, cell do
		local c = map[i] > 0 and cost((i - 1) / cell, (map[i] - 1) / cell) or 0
		if c > 2 * NEAR and c > usual then
			for o = 0, cell - 1 do map[i + o] = 0 end
		end
	end
	pause()
	local all = n0 == m0
	for i = 1, A.m do
		if map[i] ~= i then all = false break end
	end
	return all or map
end

-- ---- what is blended ----
local PLACE, OFFSET, COLOUR, UV = 1, 2, 3, 4
local MUL = { 1, 4, 16, 64 }

local function go(map, i)
	if map == nil then return 0 end
	if map == true then return i end
	return map[i]
end

-- does value group g of triangle i of A differ from triangle j of B
local function differs(g, A, i, B, j)
	local a, b, s, f, t
	if g <= OFFSET then
		a, b, s = A.pos, B.pos, 5
		if g == PLACE then f, t = 1, 3 else f, t = 4, 5 end
		if a == b and i == j then return false end
	else
		a, b, s = A.col, B.col, 6
		if g == COLOUR then f, t = 3, 6 else f, t = 1, 2 end
		if a == b and i == j then return false end
	end
	for v = 0, 2 do
		local x, y = ((i - 1) * 3 + v) * s, ((j - 1) * 3 + v) * s
		for k = f, t do
			if a[x + k] ~= b[y + k] then return true end
		end
	end
	return false
end

-- may it run from i of A to j of B in one step; uv: last = { du, dv } its step before. -> bool, du, dv (uv: what is added)
local function may(g, A, i, B, j, q, last)
	if g == COLOUR then return true end
	local a, b = (i - 1) * 15, (j - 1) * 15
	if g == PLACE then
		local x, y, z = B.pos[b + 1] - A.pos[a + 1], B.pos[b + 2] - A.pos[a + 2], B.pos[b + 3] - A.pos[a + 3]
		return sqrt(x * x + y * y + z * z) * q[1] <= 3 * FAR
	elseif g == OFFSET then
		local sa, sb, dot = 0, 0, 0
		for v = 0, 10, 5 do
			local ax, ay, bx, by = A.pos[a + v + 4], A.pos[a + v + 5], B.pos[b + v + 4], B.pos[b + v + 5]
			sa, sb, dot = sa + ax * ax + ay * ay, sb + bx * bx + by * by, dot + ax * bx + ay * by
		end
		if A.b.bill ~= 1 or B.b.bill ~= 1 or sa <= 0 or sb <= 0 then return false end
		return sb <= 4 * sa and sa <= 4 * sb and dot > 0.5 * sqrt(sa * sb)
	end
	if not last then return false end
	local qu = q[3]
	local du, dv = (B.col[(j - 1) * 18 + 1] - A.col[(i - 1) * 18 + 1]) * qu, (B.col[(j - 1) * 18 + 2] - A.col[(i - 1) * 18 + 2]) * qu
	du, dv = du - floor(du + 0.5), dv - floor(dv + 0.5) -- the texture repeats: the short way
	local d, e = math.max(abs(du), abs(dv)), math.max(abs(du - last[1]), abs(dv - last[2]))
	if d > (A.sprite and UV_SPRITE or UV_MESH) or e > 0.35 * d + 0.004 then return false end
	if abs(d - 0.125) < 0.006 and e < 0.002 then return false end -- the pictures of an 8 x 8 sheet, one a step
	return true, du, dv
end

local function u16c(v) return v % 256, floor(v / 256) % 256 end

-- the string forms of T (arrays of numbers), RUN vertices a piece
local RUN = 100
local buf = {}
local function pack_pos(t, n, pause)
	local parts = {}
	for from = 0, n - 1, RUN do
		local o = 0
		for i = from, math.min(from + RUN, n) - 1 do
			for k = 1, 5 do
				buf[o + 1], buf[o + 2] = u16c(t[i * 5 + k])
				o = o + 2
			end
		end
		parts[#parts + 1] = char(unpack(buf, 1, o))
		pause()
	end
	return concat(parts)
end
local function pack_col(t, n, pause)
	local parts = {}
	for from = 0, n - 1, RUN do
		local o = 0
		for i = from, math.min(from + RUN, n) - 1 do
			local k = i * 6
			buf[o + 1], buf[o + 2] = u16c(t[k + 1])
			buf[o + 3], buf[o + 4] = u16c(t[k + 2])
			buf[o + 5], buf[o + 6], buf[o + 7], buf[o + 8] = t[k + 3], t[k + 4], t[k + 5], t[k + 6]
			o = o + 8
		end
		parts[#parts + 1] = char(unpack(buf, 1, o))
		pause()
	end
	return concat(parts)
end

local function nothing() end

-- where the triangles of batch V go: N / M = the next frame's batch and the map to it, N2 / M2 the one after, P / Mi = the frame
-- before and the map back to it; uvl = V's last texture steps { [i] = { du, dv } }
local function flow_batch(V, N, M, N2, M2, P, Mi, uvl, q, st, pause)
	local b, m = V.b, V.m
	st.tris = st.tris + m
	if not N or M == nil then return end
	local tp, tc, ks, any = nil, nil, {}, false
	local useP, useC = nil, nil -- the one string every triangle's values come from, false = none
	for i = 1, m do
		local j = go(M, i)
		local key = 0
		if j > 0 then
			st.paired = st.paired + 1
			local j2 = N2 and go(M2, j) or 0
			local p = P and Mi and go(Mi, i) or 0
			for g = 1, 4 do
				local to, at, cls = nil, 0, 0
				if differs(g, V, i, N, j) then
					to, at = N, j
					cls = (p > 0 and not differs(g, V, i, P, p)) and 2 or 3
				elseif j2 > 0 and differs(g, V, i, N2, j2) then
					to, at, cls = N2, j2, 1
				end
				if to then
					st.moved = st.moved + 1
					local ok, du, dv = may(g, V, i, to, at, q, g == UV and uvl[i] or nil)
					if ok and g == UV then -- A + the short way, in the pack's numbers
						for v = 0, 2 do
							for k = 1, 2 do
								local w = V.col[((i - 1) * 3 + v) * 6 + k] + floor((k == 1 and du or dv) / q[3] + 0.5)
								if w < -32768 or w > 32767 then ok = false end
							end
						end
					end
					if ok then
						st.blended = st.blended + 1
						any = true
						key = key + cls * MUL[g]
						local x, y = (i - 1) * 3, (at - 1) * 3
						if g <= OFFSET then
							if not tp then tp = {} for k = 1, b.n * 5 do tp[k] = V.pos[k] end end
							for v = 0, 2 do
								for k = g == PLACE and 1 or 4, g == PLACE and 3 or 5 do tp[(x + v) * 5 + k] = to.pos[(y + v) * 5 + k] end
							end
						else
							if not tc then tc = {} for k = 1, b.n * 6 do tc[k] = V.col[k] end end
							for v = 0, 2 do
								if g == COLOUR then
									for k = 3, 6 do tc[(x + v) * 6 + k] = to.col[(y + v) * 6 + k] end
								else
									tc[(x + v) * 6 + 1] = V.col[(x + v) * 6 + 1] + floor(du / q[3] + 0.5)
									tc[(x + v) * 6 + 2] = V.col[(x + v) * 6 + 2] + floor(dv / q[3] + 0.5)
								end
							end
						end
					end
				end
			end
		end
		ks[i] = key
		if i % 64 == 0 then pause() end
	end
	if not any then return end
	local gp = tp and pack_pos(tp, b.n, pause) or b.p
	local gc = tc and pack_col(tc, b.n, pause) or b.c
	if gp ~= b.p and not (N.b.p == gp) then st.bytes = st.bytes + #gp end
	if gc ~= b.c and not (N.b.c == gc) then st.bytes = st.bytes + #gc end
	local at = 0 -- triangles before this part
	for _, part in ipairs(b.parts) do
		local k = floor(part.n / 3)
		if #b.parts == 1 then
			part.tp, part.tc = gp, gc
		else
			part.tp, part.tc = gp:sub(at * 30 + 1, at * 30 + part.n * 10), gc:sub(at * 24 + 1, at * 24 + part.n * 8)
		end
		local same, parts = true, {}
		for i = at + 2, at + k do if ks[i] ~= ks[at + 1] then same = false break end end
		if same then
			part.tk = ks[at + 1] or 0
		else
			for from = at + 1, at + k, RUN do parts[#parts + 1] = char(unpack(ks, from, math.min(from + RUN - 1, at + k))) end
			part.tk = concat(parts)
		end
		if part.tk == 0 then part.tp, part.tc, part.tk = nil, nil, nil end
		at = at + k
	end
end

-- the map back (B's triangle -> A's); true stays true
local function inverse(map, m)
	if map == nil or map == true then return map end
	local inv = {}
	for j = 1, m do inv[j] = 0 end
	for i = 1, #map do if map[i] > 0 then inv[map[i]] = i end end
	return inv
end

function FxFlow.build(E, pause)
	pause = pause or nothing
	local st = { tris = 0, paired = 0, moved = 0, blended = 0, bytes = 0 }
	local frames = E.frames
	-- per frame: v = views, to = batch -> batch of the next frame, map = the triangle maps, back = { batch before, map back },
	-- vel = the last step but one of every triangle (its group steps every second frame), uvl = its last texture step
	local win = {}
	local function views(f, prev)
		local out = { v = {}, back = {} }
		out.g = groups(frames[f])
		for j, b in ipairs(out.g) do out.v[j] = view(b, prev and prev.v or {}, pause) end
		return out
	end
	-- the maps from frame f to f + 1, and what f + 1's triangles did on the way
	local function link(f)
		local A, B = win[f], win[f + 1]
		A.to, A.map = pair_batches(A.g, B.g), {}
		for j, k in pairs(A.to) do
			local a, b = A.v[j], B.v[k]
			local q = a.b.q
			local map = pair_tris(a, b, q, a.vel, pause)
			A.map[j] = map
			if map then
				local inv = inverse(map, b.m)
				B.back[k] = { j, inv }
				b.vel, b.uvl, b.mov = {}, {}, {}
				for t = 1, b.m do
					local i = go(inv, t)
					if i > 0 then
						local o, x, y = (t - 1) * 3, (i - 1) * 15, (t - 1) * 15
						local dx, dy, dz = b.pos[y + 1] - a.pos[x + 1], b.pos[y + 2] - a.pos[x + 2], b.pos[y + 3] - a.pos[x + 3]
						local l = (i - 1) * 3
						local mv = a.mov
						-- the step two frames ago (this frame's own parity); a.mov = the step into A
						if mv and mv[l + 1] then b.vel[o + 1], b.vel[o + 2], b.vel[o + 3] = mv[l + 1], mv[l + 2], mv[l + 3] end
						b.mov[o + 1], b.mov[o + 2], b.mov[o + 3] = dx, dy, dz
						local du, dv = (b.col[(t - 1) * 18 + 1] - a.col[(i - 1) * 18 + 1]) * q[3], (b.col[(t - 1) * 18 + 2] - a.col[(i - 1) * 18 + 2]) * q[3]
						if du ~= 0 or dv ~= 0 then
							b.uvl[t] = { du - floor(du + 0.5), dv - floor(dv + 0.5) }
						else
							b.uvl[t] = a.uvl and a.uvl[i] or nil
						end
					end
					if t % 64 == 0 then pause() end
				end
			end
		end
	end
	local n = #frames
	if n > 0 then win[1] = views(1) end
	if n > 1 then
		win[2] = views(2, win[1])
		link(1)
	end
	for f = 1, n - 1 do
		if f + 2 <= n then
			win[f + 2] = views(f + 2, win[f + 1])
			link(f + 1)
		end
		local A, B, C = win[f], win[f + 1], win[f + 2]
		for j, V in ipairs(A.v) do
			local k = A.to[j]
			local k2 = k and B.to and B.to[k]
			local back = A.back[j]
			flow_batch(V, k and B.v[k], k and A.map[j], k2 and C and C.v[k2], k2 and B.map[k], back and win[f - 1] and win[f - 1].v[back[1]],
				back and back[2], V.uvl or {}, V.b.q, st, pause)
		end
		win[f - 1] = nil
		pause()
	end
	E.flow = true
	E.bytes = (E.bytes or 0) + st.bytes
	return st
end

-- FxFlow.packed(e) -> E: gen/fx.lua's plain element (verts tables) in the packed form (kept as e.packed), so that the shared sparks
-- can have a flow too; steps of 1 / 32767 of the element's largest value
function FxFlow.packed(e)
	if e.packed then return e.packed end
	local mp, mo, mu = 1e-6, 1e-6, 1e-6
	for _, f in ipairs(e.frames) do
		for _, b in ipairs(f.batches) do
			for i = 0, floor(#b.verts / 11) - 1 do
				local v, k = b.verts, i * 11
				mp = math.max(mp, abs(v[k + 1]), abs(v[k + 2]), abs(v[k + 3]))
				mo = math.max(mo, abs(v[k + 4]), abs(v[k + 5]))
				mu = math.max(mu, abs(v[k + 6]), abs(v[k + 7]))
			end
		end
	end
	local q = { mp / 32767, mo / 32767, mu / 32767 }
	local E = { bound = e.bound, loop = e.loop, frames = {} }
	for f, fr in ipairs(e.frames) do
		local bs = {}
		for j, b in ipairs(fr.batches) do
			local n, v, p, c = floor(#b.verts / 33) * 3, b.verts, {}, {}
			local function r(x, s) return floor(x / s + 0.5) end
			for i = 0, n - 1 do
				local k, a, o = i * 11, i * 5, i * 6
				p[a + 1], p[a + 2], p[a + 3] = r(v[k + 1], q[1]), r(v[k + 2], q[1]), r(v[k + 3], q[1])
				p[a + 4], p[a + 5] = r(v[k + 4], q[2]), r(v[k + 5], q[2])
				c[o + 1], c[o + 2] = r(v[k + 6], q[3]), r(v[k + 7], q[3])
				for g = 3, 6 do c[o + g] = math.max(0, math.min(255, floor(v[k + 5 + g] + 0.5))) end
			end
			bs[j] = { tex = b.tex, blend = b.blend, flags = b.flags, n = n, p = pack_pos(p, n, nothing), c = pack_col(c, n, nothing), q = q }
		end
		E.frames[f] = { batches = bs }
	end
	e.packed = E
	return E
end

return FxFlow
