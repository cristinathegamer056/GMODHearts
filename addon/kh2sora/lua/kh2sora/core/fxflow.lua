-- Form effects drawn between KH2's steps (fxsmooth job, kh2sora_fx_smooth): which vertex of one recorded frame is which vertex of
-- the next, and what of it may be blended. Pure, no GMod globals. Drawing only: KH2's own steps stay the truth.
-- Under GMod: local FxFlow = include("kh2sora/core/fxflow.lua").
-- KH2 steps its particles at 30 Hz, each particle group from its own start (EXE); the packs hold 60 frames a second, so a
-- group's values stand for two frames, some groups changing on the odd frames and some on the even ones (measured: one element often
-- holds both, and a dot's place can change on one and its size on the other). So the step is found per triangle and per value group.
-- The next step is already known (a recording), so nothing is delayed: on the frame where KH2 shows a step the same values are
-- shown, and from there they run to the next step's, reached when KH2 shows it.
--   FxFlow.build(E, pause) -> st   E = a packed element (core/fxpack.lua). Gives its batches where every triangle of b goes: b.tk =
--       one byte per triangle (or one number when they are all the same): place + 4 x offset + 16 x colour + 64 x uv, each 0 =
--       stays, 1 = the first half of a step (0 -> 1/2), 2 = the second half (1/2 -> 1), 3 = a step of one frame (0 -> 1); and
--       whose values it runs to: b.n1p / b.n1c (classes 2, 3) and b.n2p / b.n2c (class 1) = the packed strings of the next frame, of
--       the one after it (their own, not copies: a flow holds 1 to 5 bytes a triangle), b.j1 / b.j2 = which triangle in them: a number
--       = this one's + that, or two bytes each. uv: the short way of its first corner's step, for all three.
--       b.tk nil = the batch only steps. E.flow = true at the end; pause() is called often (a coroutine's yield). st = counts
--       { tris, paired, moved, blended, bytes = the new strings } for the tests and the tools; E.bytes grows by bytes.
--       -> false, "cut": E.flow was set by somebody else, before or during the work (core/bossfxload.lua takes the late frames of
--       a large element away, E is no whole one any more): what is not done yet plays in KH2's steps.
--   FxFlow.packed(e) -> E   a plain element of gen/fx.lua (the sparks) in the packed form, made once
--   FxFlow.W = { [class] = { from, slope } }: the weight in a frame = from + slope x (the frame's fraction)
-- A triangle has a partner only when its group (same texture and blend) goes on, the order of the triangles is kept, its texture
-- triangle has the same shape and it lies where its own last step or the limit says. No partner = born or dying: it steps.
-- Ours (no KH2 source): the limits below. A picture of a flipbook, a sprite that changes size more than 2 x in a step (KH2's
-- twinkle) and a texture jump are never blended.
local byte, char, floor, abs, sqrt = string.byte, string.char, math.floor, math.abs, math.sqrt
local concat, unpack = table.concat, unpack or table.unpack

local FxFlow = {}
-- raise it with EVERY change of what comes out of FxFlow.build: what players' PCs have kept of the old rules is thrown away then (core/fxstore.lua;
-- tests/test_fxstore.lua fails when this file has changed and the number has not been looked at)
FxFlow.RULES = 1
FxFlow.W = { [0] = { 0, 0 }, { 0, 0.5 }, { 0.5, 0.5 }, { 0, 1 } }

local FAR = 160      -- cm a step, the longest move of a triangle whose last step is not known (DATA fxrec: the rings' 140)
local GAP = 80       -- cm, what a birth or a death costs against a move when the triangles are lined up
local NEAR = 25      -- cm, surely the same triangle
local CELLS = 60000  -- the largest line-up table; longer lists go by runs
local UV_SHAPE = 0.012
local LONG = 16      -- triangles: a longer piece (a trail) may lose or gain some at its ends
local UV_SPRITE, UV_MESH = 0.2, 0.45 -- the fastest texture scroll a step

-- ---- a batch as numbers ----
-- pos[i * 5 + 1 ..] = x, y, z, ox, oy; col[i * 6 + 1 ..] = u, v, r, g, b, a (i16 / u8); kept per packed string while in use
-- W = a build's own store of tables: the ones of a frame that is through are filled again for the next (a large element: 550 MB of
-- tables before, all garbage). What is taken from it holds old values: write every value, or false
local function fresh(W)
	local n = #W
	local t = W[n]
	if not t then return {} end
	W[n] = nil
	return t
end
local function read_pos(p, n, pause, W)
	local t, o = fresh(W), 0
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

local function read_col(c, n, pause, W)
	local t, o = fresh(W), 0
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
		if b.a then fl = fl - 128 end -- (its ages come and go: still the same group)
		if g and g.tex == b.tex and g.blend == b.blend and g.flags == fl - bill and g.push == b.push then
			g.n, g.p, g.c = g.n + b.n, g.p .. b.p, g.c .. b.c
			g.bill = math.max(g.bill, bill)
			g.parts[#g.parts + 1] = b
			g.deep = g.deep or b.f ~= nil
		else
			g = { tex = b.tex, blend = b.blend, flags = fl - bill, n = b.n, p = b.p or "", c = b.c or "", q = b.q, bill = bill, push = b.push, deep = b.f ~= nil, parts = { b } }
			out[#out + 1] = g
		end
	end
	for _, x in ipairs(out) do
		if x.deep then -- its corners' ways forward (core/fxpack.lua f), 0 where a part has none
			local s = {}
			for i, b in ipairs(x.parts) do s[i] = b.f or string.rep("\0", 2 * b.n) end
			x.f = concat(s)
		end
	end
	return out
end

FxFlow.groups = groups -- (core/fxstore.lua)

-- The pieces of a group: triangles in a row of which each has a corner in common with the ones before it (his defeat's lightning, a ring, a ball). KH2 moves a piece as one, so it runs as one here or steps: triangle by triangle, most of a bolt's glow ran to its next shape while a part of
-- it stood, with a straight edge between them, seen in slow motion. ends[first triangle] = the last one | nil: every triangle for itself (a ribbon, which has its own rule)
local sub = string.sub
local function pieces(v, pause)
	local b = v.b
	if floor(b.flags / 8) % 2 == 1 then return nil end
	local ends, seen, first, p, f = {}, {}, 1, b.p, b.f
	for t = 1, v.m do
		local o = (t - 1) * 30
		local k1, k2, k3 = sub(p, o + 1, o + 10), sub(p, o + 11, o + 20), sub(p, o + 21, o + 30)
		if f then
			o = (t - 1) * 6
			k1, k2, k3 = k1 .. sub(f, o + 1, o + 2), k2 .. sub(f, o + 3, o + 4), k3 .. sub(f, o + 5, o + 6)
		end
		if not (seen[k1] == first or seen[k2] == first or seen[k3] == first) then
			if t > 1 then ends[first] = t - 1 end
			first = t
		end
		seen[k1], seen[k2], seen[k3] = first, first, first
		if t % 64 == 0 then pause() end
	end
	if v.m > 0 then ends[first] = v.m end
	return ends
end

-- view of a group: { b, m = triangles, pos, col, quads, sprite }
local function view(b, prev, pause, W)
	local v = { b = b, m = floor(b.n / 3) }
	for _, w in ipairs(prev) do -- the same string as a frame before: the same numbers
		if w.b.p == b.p then
			v.pos, v.sprite = w.pos, w.sprite
			if w.b.f == b.f then v.ends = w.ends end
		end
		if w.b.c == b.c then v.col = w.col end
		if v.pos and v.col and w.b.p == b.p and w.b.c == b.c then v.quads = w.quads end
	end
	v.pos = v.pos or read_pos(b.p, b.n, pause, W)
	v.ends = v.ends or pieces(v, pause)
	v.col = v.col or read_col(b.c, b.n, pause, W)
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
	-- a piece goes to a piece: one whose triangles were lined up with parts of another one (a dying light with the new one behind it) has no partner
	if A.ends and B.ends then
		local s = 1
		while s <= A.m do
			local e, shift, ok = A.ends[s], nil, true
			for i = s, e do
				if map[i] > 0 then
					shift = shift or map[i] - i
					if map[i] - i ~= shift then ok = false break end
				elseif e - s < LONG then ok = false break end
			end
			if ok and e - s < LONG and B.ends[s + shift] ~= e + shift then ok = false end
			if not ok then for i = s, e do map[i] = 0 end end
			s = e + 1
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

-- the same for the way forward of a mesh with a depth of its own
local function deeper(A, i, B, j)
	local a, b = A.b.f, B.b.f
	if not (a and b) then return a ~= b end
	for k = 1, 6 do if byte(a, (i - 1) * 6 + k) ~= byte(b, (j - 1) * 6 + k) then return true end end
	return false
end

-- may it run from i of A to j of B in one step; uv: lu, lv = its step before (lu nil / false = none). -> bool, du, dv (uv: what is added)
local function may(g, A, i, B, j, q, lu, lv)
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
	if not lu then return false end
	local qu = q[3]
	local du, dv = (B.col[(j - 1) * 18 + 1] - A.col[(i - 1) * 18 + 1]) * qu, (B.col[(j - 1) * 18 + 2] - A.col[(i - 1) * 18 + 2]) * qu
	du, dv = du - floor(du + 0.5), dv - floor(dv + 0.5) -- the texture repeats: the short way
	local d, e = math.max(abs(du), abs(dv)), math.max(abs(du - lu), abs(dv - lv))
	if d > (A.sprite and UV_SPRITE or UV_MESH) or e > 0.35 * d + 0.004 then return false end
	if abs(d - 0.125) < 0.006 and e < 0.002 then return false end -- the pictures of an 8 x 8 sheet, one a step
	return true, du, dv
end

-- A mesh that faces the camera (it has a depth of its own: the Drive's ball) goes on as ONE piece or steps as KH2 does: with each triangle asked for
-- itself some ran and their neighbours stood, and it had holes with hard edges. It goes on when no corner turns by more than TURN (cosine) or
-- changes its distance more than 2 x: a chord through a wider turn would make it smaller half way
local TURN = 0.95
local function whole(A, B, map, pause)
	local f, g, m = A.b.f, B.b.f, A.m
	if not (f and g and map) or A.m ~= B.m then return false end
	local ap, bp = A.pos, B.pos
	for i = 1, m do
		local j = go(map, i)
		if j == 0 then return false end
		for v = 0, 2 do
			local s, t = (i - 1) * 3 + v, (j - 1) * 3 + v
			local z1, h1, z2, h2 = byte(f, s * 2 + 1), byte(f, s * 2 + 2), byte(g, t * 2 + 1), byte(g, t * 2 + 2)
			z1, z2 = z1 + ((h1 + 128) % 256 - 128) * 256, z2 + ((h2 + 128) % 256 - 128) * 256
			local ax, ay, bx, by = ap[s * 5 + 4], ap[s * 5 + 5], bp[t * 5 + 4], bp[t * 5 + 5]
			local a, b = ax * ax + ay * ay + z1 * z1, bx * bx + by * by + z2 * z2
			if a > 4 * b or b > 4 * a or ax * bx + ay * by + z1 * z2 < TURN * sqrt(a * b) then return false end
		end
		if i % 64 == 0 then pause() end
	end
	return true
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

-- triangles at + 1 .. at + k run to the triangles js[] of group G -> the strings they are read from, and where in them: a number
-- (partner = own number + it) or two bytes a triangle (0-based). nil = none of them asks. The strings are the other frame's own
-- (nothing is copied), but where they lie in several of its batches: then the list of all of them, made once
local function partner(G, js, at, k, st)
	local lo, hi, step = nil, nil, nil
	for i = at + 1, at + k do
		local j = js[i]
		if j > 0 then
			lo, hi = math.min(lo or j, j), math.max(hi or j, j)
			local d = j - i
			if step == nil then step = d elseif step ~= d then step = false end
		end
	end
	if not lo then return nil end
	local from, p, c, f = 0, nil, nil, nil -- the triangles before the batch they lie in
	for _, part in ipairs(G.b.parts) do
		local n = floor(part.n / 3)
		if lo > from and hi <= from + n then p, c, f = part.p, part.c, part.f break end
		from = from + n
	end
	if not p then
		p, c, f, from = G.b.p, G.b.c, G.b.f, 0
		if not G.b.held then G.b.held, st.bytes = true, st.bytes + #p + #c end
	end
	if step then return p, c, step + at - from, f end
	local parts, o = {}, 0
	for i = at + 1, at + k do
		buf[o + 1], buf[o + 2] = u16c(math.max(0, js[i] - 1 - from))
		o = o + 2
		if o == 2 * RUN or i == at + k then
			parts[#parts + 1] = char(unpack(buf, 1, o))
			o = 0
		end
	end
	st.bytes = st.bytes + 2 * k
	return p, c, concat(parts), f
end

-- where the triangles of batch V go: N / M = the next frame's batch and the map to it, N2 / M2 the one after, P / Mi = the frame
-- before and the map back to it; uvl = V's last texture steps { du, dv of triangle 1, 2 .. (false = none) }. W = this build's own tables, used again
-- (core/fxplay.lua build_between) a triangle's class 1 value groups run to its partner in N2, 2 and 3 to the one in N
local function flow_batch(V, N, M, N2, M2, P, Mi, uvl, q, st, pause, W)
	local b, m = V.b, V.m
	st.tris = st.tris + m
	if not N or M == nil or m > 65535 then return end
	local one, two = nil, nil -- a mesh with a depth: may all of it run to N, to N2
	if b.f then
		one = whole(V, N, M, pause)
		two = false
		if one and N2 and M2 then
			local M3 = M2
			if M ~= true or M2 ~= true then
				M3 = {}
				for i = 1, m do local j = go(M, i) M3[i] = j > 0 and go(M2, j) or 0 end
			end
			two = whole(V, N2, M3, pause)
		end
	end
	local ks, j1, j2, any = W.ks, W.j1, W.j2, false -- key; partner in N, in N2 (1-based in its group), 0 = not asked
	local uvs = W.uvs
	-- one value group of the triangles s .. e (a piece): where to and in which class; 0 = it steps. All of them, or none
	local function decide(g, s, e)
		local deep = g == OFFSET and one ~= nil
		local toN, late, toN2 = false, false, false
		for i = s, e do
			local j = go(M, i)
			if j > 0 then
				if differs(g, V, i, N, j) or deep and deeper(V, i, N, j) then
					toN = true
				elseif not toN and not toN2 and N2 then
					local k = go(M2, j)
					toN2 = k > 0 and (differs(g, V, i, N2, k) or deep and deeper(V, i, N2, k))
				end
				if not late then
					local p = P and Mi and go(Mi, i) or 0
					late = p == 0 or differs(g, V, i, P, p) or deep and deeper(V, i, P, p)
				end
			end
		end
		if not toN and not toN2 then return 0 end
		local ok = true
		for i = s, e do
			local j = go(M, i)
			local to, at = N, j
			if not toN then to, at = N2, j > 0 and go(M2, j) or 0 end
			if j > 0 and at > 0 and (differs(g, V, i, to, at) or deep and deeper(V, i, to, at)) then
				st.moved = st.moved + 1
				if ok then
					local fine, du, dv = may(g, V, i, to, at, q, g == UV and uvl[i * 2 - 1], uvl[i * 2])
					if deep then fine = toN and one or not toN and two end
					if fine and g == UV then -- A + the short way, in the pack's numbers
						local au, av = floor(du / q[3] + 0.5), floor(dv / q[3] + 0.5)
						for v = 0, 2 do
							local o = ((i - 1) * 3 + v) * 6
							local x, y = V.col[o + 1] + au, V.col[o + 2] + av
							if x < -32768 or x > 32767 or y < -32768 or y > 32767 then fine = false end
						end
					end
					ok = fine and true or false
				end
			end
		end
		return not ok and 0 or not toN and 1 or late and 3 or 2
	end
	local s = 1
	while s <= m do
		local e = V.ends and V.ends[s] or s
		for g = 1, 4 do uvs[g] = decide(g, s, e) end
		for i = s, e do
			local j = go(M, i)
			local key, a1, a2 = 0, 0, 0
			if j > 0 then
				st.paired = st.paired + 1
				local to2 = N2 and go(M2, j) or 0
				for g = 1, 4 do
					local cls = uvs[g]
					local to, at = N, j
					if cls == 1 then to, at = N2, to2 end
					if cls > 0 and at > 0 and (differs(g, V, i, to, at) or g == OFFSET and one ~= nil and deeper(V, i, to, at)) then
						st.blended = st.blended + 1
						any = true
						key = key + cls * MUL[g]
						if cls == 1 then a2 = at else a1 = at end
					end
				end
			end
			ks[i], j1[i], j2[i] = key, a1, a2
			if i % 64 == 0 then pause() end
		end
		s = e + 1
	end
	if not any then return end
	local at = 0 -- triangles before this part
	for _, part in ipairs(b.parts) do
		local k = floor(part.n / 3)
		local same = true
		for i = at + 2, at + k do if ks[i] ~= ks[at + 1] then same = false break end end
		if same then
			part.tk = k > 0 and ks[at + 1] or 0
		else
			local parts = {}
			for from = at + 1, at + k, RUN do parts[#parts + 1] = char(unpack(ks, from, math.min(from + RUN - 1, at + k))) end
			part.tk = concat(parts)
			st.bytes = st.bytes + k
		end
		if part.tk == 0 then
			part.tk = nil
		else
			part.n1p, part.n1c, part.j1, part.n1f = partner(N, j1, at, k, st)
			part.n2p, part.n2c, part.j2, part.n2f = partner(N2, j2, at, k, st)
		end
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
	local NONE = {}
	if E.flow then return false, "cut" end
	local st = { tris = 0, paired = 0, moved = 0, blended = 0, bytes = 0 }
	local W = { ks = {}, j1 = {}, j2 = {}, uvs = {} }
	local frames = E.frames
	-- per frame: v = views, to = batch -> batch of the next frame, map = the triangle maps, back = { batch before, map back },
	-- vel = the last step but one of every triangle (its group steps every second frame), uvl = its last texture step
	local win = {}
	local function views(f, prev)
		local out = { v = {}, back = {} }
		out.g = groups(frames[f])
		for j, b in ipairs(out.g) do out.v[j] = view(b, prev and prev.v or {}, pause, W) end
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
				b.vel, b.uvl, b.mov = fresh(W), fresh(W), fresh(W)
				for t = 1, b.m do
					local i = go(inv, t)
					b.vel[t * 3 - 2], b.mov[t * 3 - 2], b.uvl[t * 2 - 1] = false, false, false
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
							b.uvl[t * 2 - 1], b.uvl[t * 2] = du - floor(du + 0.5), dv - floor(dv + 0.5)
						elseif a.uvl then
							b.uvl[t * 2 - 1], b.uvl[t * 2] = a.uvl[i * 2 - 1], a.uvl[i * 2]
						end
					end
					if t % 64 == 0 then pause() end
				end
			end
		end
	end
	local n = #frames
	if n > 0 then win[1] = views(1) end
	if E.flow then return false, "cut" end -- (looked at after every pause, before a frame is read)
	if n > 1 then
		win[2] = views(2, win[1])
		link(1)
	end
	for f = 1, n - 1 do
		if E.flow then return false, "cut" end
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
				back and back[2], V.uvl or {}, V.b.q, st, pause, W)
		end
		for _, v in ipairs(win[f - 1] and win[f - 1].v or NONE) do -- through: its tables again, but those a later frame looks at too
			local pos, col = v.pos, v.col
			for g = f, f + 2 do
				for _, w in ipairs(win[g] and win[g].v or NONE) do
					if w.pos == pos then pos = nil end
					if w.col == col then col = nil end
				end
			end
			for _, w in ipairs(win[f - 1].v) do -- (each once)
				if w ~= v and w.pos == pos then w.pos = nil end
				if w ~= v and w.col == col then w.col = nil end
			end
			W[#W + 1] = pos
			W[#W + 1] = col
			if v.vel then W[#W + 1], W[#W + 2], W[#W + 3] = v.vel, v.uvl, v.mov end
			v.pos, v.col, v.vel, v.uvl, v.mov = nil, nil, nil, nil, nil
		end
		win[f - 1] = nil
		pause()
	end
	E.flow = true
	E.bytes, E.flowBytes = (E.bytes or 0) + st.bytes, st.bytes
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
			bs[j] = { tex = b.tex, blend = b.blend, flags = b.flags, n = n, p = pack_pos(p, n, nothing), c = pack_col(c, n, nothing), q = q, push = b.push }
		end
		E.frames[f] = { batches = bs }
	end
	e.packed = E
	return E
end

return FxFlow
