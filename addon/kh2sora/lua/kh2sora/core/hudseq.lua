-- KH2's 2D sequence player (HUD plan H1 task 3). Pure: no GMod globals. Under GMod:
-- local HudSeq = include("kh2sora/core/hudseq.lua"). Reads the bake only through core/huddata.lua.
--
-- The animation maths is a Lua port of OpenKH's SequenceRenderer (Apache-2.0, https://github.com/OpenKH/OpenKh:
-- OpenKh.Engine/Renders/SequenceRenderer.cs, PUBLIC) as Dusklight's core/kh2seq.cpp draw_group / draw_anim_ /
-- draw_frame_ carry it (Dusklight Hearts, read-only reference; MIT notice there). Flags (OpenKh.Kh2/Sequence.cs):
-- 0x1 linear (else sine ease), 0x2 active (gives the child anchor), 0x10 no bounce, 0x20 no rotation, 0x40 no scale,
-- 0x80 colour = start only, 0x400 no colour, 0x1000 translation = start only, 0x4000 no pivot.
-- Frame rule (plan H1; Kairi sora_hud.c dr_frame, GUESS-light): n = the group's last FrameEnd + 1; a looping group
-- plays 0..n-1 then wraps into loop0 .. (loop1 or n) - 1; a one-shot (noloop, or `once`) holds n - 1 and is `done`.
-- Clock: KH2 frames at 60 Hz (KH2's HUD clock; GUESS-light: Kairi "wall time x 60").
--
--   HudSeq.new(ag, once) -> st = { ag, t (KH2 frames since start), once, done }
--   HudSeq.advance(st, dt_seconds)        HudSeq.restart(st [, ag])
--   HudSeq.length(data, seq, ag) -> n     HudSeq.frame(data, seq, st) -> f (sets st.done)
--   HudSeq.tint(data, seq, ag, f) -> {r, g, b, a} | nil: the colour of the animation running at f (memoised: read only)
--   HudSeq.quads(data, seq, ag, f) -> quads, anchor (memoised per whole frame: the same tables each call, read only). Of a
--     group longer than KEEP_ALL frames only the newest KEEP_FEW frames are kept and their tables are written over (the
--     looks' loops go up to 6001 frames, 38 MB): use them at once, and quad.gen changes whenever a quad was rewritten
--     quad = { x = {4}, y = {4} (corners TL TR BL BR, group-local units: KH2 frame units from the group's origin),
--              u0, v0, u1, v1 (sprite rect in PS2 px of the sheet, + its u / v scroll at f), c = { {r,g,b,a} x4 }
--              (1.0 = KH2 0x80, may exceed 1), blend (0 normal, 1 additive, 2 subtract) }
--     anchor = { x, y, c = {r,g,b,a} } of the group's active (0x2) animation at f (OpenKH's child context), or nil. Two active
--     at once: the first (GUESS; of all groups we draw only wi0's ag 74 has two places: its row, its icon 136 units right)
local HudData
if include then
	HudData = include("kh2sora/core/huddata.lua")
else
	HudData = require("kh2sora.core.huddata")
end

local HudSeq = {}

local F_LINEAR, F_ACTIVE, F_NO_BOUNCE, F_NO_ROTATE, F_NO_SCALE = 0x1, 0x2, 0x10, 0x20, 0x40
local F_NOT_LAST = 0x8000 -- not shown on its last frame, where the next one begins (EXE; HudSeq.ends)
local F_COLOR_START, F_NO_COLOR, F_TRANS_START, F_NO_PIVOT = 0x80, 0x400, 0x1000, 0x4000

-- anim row columns (HudData.COLS.anim)
local A_FLAGS, A_SG, A_F0, A_F1 = 1, 2, 3, 4
local A_TX0, A_TX1, A_TY0, A_TY1, A_PX0, A_PX1, A_PY0, A_PY1 = 5, 6, 7, 8, 9, 10, 11, 12
local A_RX0, A_RX1, A_RY0, A_RY1, A_RZ0, A_RZ1 = 13, 14, 15, 16, 17, 18
local A_SC0, A_SC1, A_SX0, A_SX1, A_SY0, A_SY1 = 19, 20, 21, 22, 23, 24
local A_EA, A_EB = 26, 28 -- the way from the first value to the last one (HudSeq.exact)
local A_BX0, A_BX1, A_BY0, A_BY1, A_BXN, A_BYN = 29, 30, 31, 32, 33, 34
local A_BLEND, A_COL0, A_COL1 = 35, 36, 37
-- agroup row columns
local G_NOLOOP, G_LOOP0, G_LOOP1 = 3, 5, 6

local band = (bit and bit.band) or function(a, b) -- LuaJIT / GMod have bit; plain 5.3 fallback
	local r, p = 0, 1
	while a > 0 and b > 0 do
		if a % 2 == 1 and b % 2 == 1 then r = r + p end
		a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
	end
	return r
end

local function has(fl, f) return band(fl, f) ~= 0 end

-- 0xAABBGGRR -> {r, g, b, a}, 0x80 = 1.0 (into o when given)
local function col(c, o)
	c = tonumber(c) or 0
	local r = c % 256
	local g = math.floor(c / 256) % 256
	local b = math.floor(c / 65536) % 256
	local a = math.floor(c / 16777216) % 256
	o = o or {}
	o[1], o[2], o[3], o[4] = r / 128, g / 128, b / 128, a / 128
	return o
end

local function lerp(m, a, b) return a * (1 - m) + b * m end

function HudSeq.new(ag, once)
	return { ag = ag, t = 0, once = once and true or false, done = false }
end

function HudSeq.advance(st, dt)
	st.t = st.t + (tonumber(dt) or 0) * 60
end

function HudSeq.restart(st, ag)
	if ag ~= nil then st.ag = ag end
	st.t, st.done = 0, false
end

function HudSeq.strength(c) return math.floor(c / 16777216) % 256 / 128 end -- a colour's alpha (1.0 = KH2 0x80)

function HudSeq.length(data, seq, ag)
	local anims = HudData.anims(data, seq, ag)
	if not anims then return 0 end
	local m = -1
	for _, a in ipairs(anims) do
		if a[A_F1] > m then m = a[A_F1] end
	end
	return m + 1
end

function HudSeq.frame(data, seq, st)
	local g = HudData.agroup(data, seq, st.ag)
	local n = HudSeq.length(data, seq, st.ag)
	local f = math.floor(st.t)
	if f < 0 then f = 0 end
	if not g or n <= 0 then
		st.done = true
		return 0
	end
	if st.once or g[G_NOLOOP] ~= 0 then
		if f >= n - 1 then
			st.done = true
			return n - 1
		end
		return f
	end
	local lo, hi = g[G_LOOP0], (g[G_LOOP1] ~= 0) and g[G_LOOP1] or n
	if f < hi then return f end
	if hi <= lo then return lo end
	return lo + (f - lo) % (hi - lo)
end

local free = {} -- quads of frames no longer kept, written over by part()
local function newQuad()
	local n = #free
	local q = free[n]
	if not q then return { x = {}, y = {}, c = { {}, {}, {}, {} }, gen = 0 } end
	free[n] = nil
	q.gen = q.gen + 1
	return q
end

-- scratch tables (nothing here is kept: no garbage per frame)
local VX, VY, SC, K0, K1 = {}, {}, {}, {}, {}

-- one sprite part under the animation context c (OpenKH SequenceRenderer.DrawFrame)
local function part(data, seq, c, p, out)
	local s = HudData.sprite(data, seq, p[5])
	if not s then return end
	local L, T = p[1], p[2]
	local W, H = p[3] - p[1], p[4] - p[2]
	local vx, vy = VX, VY
	vx[1], vx[2], vx[3], vx[4] = L, L + W, L, L + W
	vy[1], vy[2], vy[3], vy[4] = T, T, T + H, T + H
	local cx, cy = math.cos(-c.rx), math.cos(-c.ry)
	local cz, sz = math.cos(-c.rz), math.sin(-c.rz)
	local q = newQuad()
	q.blend = c.blend
	for i = 1, 4 do
		local x = (vx[i] + c.pivx) * c.sx
		local y = (vy[i] + c.pivy) * c.sy
		y = y * cx
		x = x * cy
		q.x[i] = x * cz - y * sz + c.px
		q.y[i] = x * sz + y * cz + c.py
	end
	local hs = (s[5] ~= 0) and s[5] * c.gframe or 0
	local vs = (s[6] ~= 0) and s[6] * c.gframe or 0
	q.u0, q.u1, q.v0, q.v1 = s[1] + hs, s[3] + hs, s[2] + vs, s[4] + vs
	for i = 1, 4 do
		local k, o = col(s[6 + i], SC), q.c[i]
		o[1], o[2], o[3], o[4] = k[1] * c.col[1], k[2] * c.col[2], k[3] * c.col[3], k[4] * c.col[4]
	end
	q.sprite, q.steps, q.tint = p[5], c.gframe, c.tint -- for HudDraw.light: which sprite, the group's step, the animation's first colour as in the file, its strength now
	q.ta = c.col[4]
	out[#out + 1] = q
end

-- KH2's own curve (EXE, words 0x19 and 0x1B of the row, float): with t = the plain share and u = 1 - t,
-- 1 - (u^3 + 3 u^2 t (1 - a) + 3 u t^2 (1 - b)). a = b = 1: off at once, slower and slower (1 - u^3); 0 and 0: t^3. The sine below is OpenKH's guess: the HUD was made and tried with
-- it, so only a group that is asked for here (the command signs over bosses and enemies: user, 2026-12-26, "Yes, exactly like KH2") goes KH2's way
-- The note is on the row itself (row.exact): each file that includes this one has a copy of its own of everything here, the art is one for all
-- how far an animation is at frame f: the plain share, the eased one
local function progress(a, f)
	local span = a[A_F1] - a[A_F0]
	local delta = span ~= 0 and (f - a[A_F0]) / span or 0 -- OpenKH: NaN for a 1-frame anim; 0 here
	local ea, eb = a[A_EA], a[A_EB]
	if a.exact and ea and eb and not has(a[A_FLAGS], F_LINEAR) then
		local u = 1 - delta
		return delta, 1 - (u * u * u + 3 * u * u * delta * (1 - ea) + 3 * u * delta * delta * (1 - eb))
	end
	return delta, has(a[A_FLAGS], F_LINEAR) and delta or (math.sin(delta * math.pi - math.pi / 2) + 1) / 2
end

-- an animation's own colour at frame f, into o
local function animColor(a, f, o)
	local fl = a[A_FLAGS]
	if has(fl, F_NO_COLOR) then
		o[1], o[2], o[3], o[4] = 1, 1, 1, 1
		return o
	end
	local k0 = col(a[A_COL0], o)
	if has(fl, F_COLOR_START) then return k0 end
	local k1 = col(a[A_COL1], K1)
	local _, t = progress(a, f)
	for j = 1, 4 do k0[j] = lerp(t, k0[j], k1[j]) end
	return k0
end

local CTX = { col = {} } -- the animation's context: anim() fills every field
-- one animation at the group's frame (OpenKH SequenceRenderer.DrawAnimation)
local function anim(data, seq, parent, a, out, anchor)
	local f = parent.frame
	if f < a[A_F0] or f > a[A_F1] then return anchor end
	local fl = a[A_FLAGS]
	if a.ends and f == a[A_F1] then return anchor end
	local delta, t = progress(a, f)
	local c = CTX
	c.gframe, c.px, c.py, c.pivx, c.pivy = parent.gframe, parent.px, parent.py, parent.pivx, parent.pivy
	c.sx, c.sy, c.rx, c.ry, c.rz = parent.sx, parent.sy, parent.rx, parent.ry, parent.rz
	for j = 1, 4 do c.col[j] = parent.col[j] end
	c.blend = a[A_BLEND]
	local tx, ty = lerp(t, a[A_TX0], a[A_TX1]), lerp(t, a[A_TY0], a[A_TY1])
	if not has(fl, F_TRANS_START) then
		c.px, c.py = c.px + tx, c.py + ty
	else
		c.px, c.py = c.px + a[A_TX0], c.py + a[A_TY0]
	end
	if not has(fl, F_NO_SCALE) then
		local sc = lerp(t, a[A_SC0], a[A_SC1])
		c.sx = sc * lerp(t, a[A_SX0], a[A_SX1])
		c.sy = sc * lerp(t, a[A_SY0], a[A_SY1])
	else
		c.sx, c.sy = 1, 1
	end
	local k = animColor(a, f, K0)
	for j = 1, 4 do c.col[j] = c.col[j] * k[j] end
	c.tint = has(fl, F_NO_COLOR) and 0x80808080 or a[A_COL0]
	if not has(fl, F_NO_ROTATE) then
		c.rx = lerp(t, a[A_RX0], a[A_RX1])
		c.ry = lerp(t, a[A_RY0], a[A_RY1])
		c.rz = lerp(t, a[A_RZ0], a[A_RZ1])
	end
	if not has(fl, F_NO_PIVOT) then
		c.pivx = c.pivx + lerp(t, a[A_PX0], a[A_PX1])
		c.pivy = c.pivy + lerp(t, a[A_PY0], a[A_PY1])
	end
	if not has(fl, F_NO_BOUNCE) then
		local bx = math.sin(lerp(delta * a[A_BXN], 0, math.pi))
		local by = math.sin(lerp(delta * a[A_BYN], 0, math.pi))
		c.px = c.px + bx * lerp(t, a[A_BX0], a[A_BX1])
		c.py = c.py + by * lerp(t, a[A_BY0], a[A_BY1])
	end
	if anchor == nil and has(fl, F_ACTIVE) then
		local ax, ay = c.px + c.pivx, c.py + c.pivy
		if has(fl, F_TRANS_START) then ax, ay = ax + tx - a[A_TX0], ay + ty - a[A_TY0] end
		anchor = parent.an
		anchor.x, anchor.y = ax, ay
		for j = 1, 4 do anchor.c[j] = c.col[j] end
	end
	for _, p in ipairs(HudData.sgroup(data, seq, a[A_SG]) or {}) do part(data, seq, c, p, out) end
	return anchor
end

-- memo: quads per bake / seq / ag / whole frame (the bake is static; frames from HudSeq.frame are whole numbers),
-- so a second draw of the same state returns the same tables (do not edit them). Weak per bake: a dropped look's frames go.
local KEEP_ALL, KEEP_FEW = 128, 4 -- frames a group may have to keep them all / the frames kept of a longer one
local qcache = setmetatable({}, { __mode = "k" })

local PARENT = { gframe = 0, frame = 0, px = 0, py = 0, pivx = 0, pivy = 0, sx = 1, sy = 1, rx = 0, ry = 0, rz = 0,
	col = { 1, 1, 1, 1 } }
local function build(data, seq, ag, f, out, an) -- out / an: the tables to fill
	out = out or {}
	local anims = HudData.anims(data, seq, ag)
	if not anims then return out, nil end
	local ctx = PARENT
	ctx.gframe, ctx.frame, ctx.an = f, f, an or { c = {} }
	local anchor = nil
	for _, a in ipairs(anims) do anchor = anim(data, seq, ctx, a, out, anchor) end
	return out, anchor
end

-- HudSeq.exact(data, seq, ag): this group goes KH2's own way from now on (its rows: progress). Before its first picture: only what this copy of the file kept is forgotten
-- HudSeq.ends(data, seq, ag): in this group an animation is not shown on its last frame when its row says so (0x8000) and another one begins there. Without it two of them are drawn there, and added light is
-- twice as bright for one frame (Saix's glow, D-BOSS-631). Asked for by group, as the HUD was made and tried without
local function mark(data, seq, ag, what, which)
	local rows = type(data) == "table" and HudData.anims(data, seq, ag) or nil
	if not rows then return end
	for _, a in ipairs(rows) do a[what] = not which or which(a, rows) end
	local kept = qcache[data] and qcache[data][seq]
	if kept then kept[ag] = nil end
end
function HudSeq.exact(data, seq, ag) mark(data, seq, ag, "exact") end
local function followed(a, rows)
	for _, b in ipairs(rows) do
		if has(a[A_FLAGS], F_NOT_LAST) and b[A_F0] == a[A_F1] and b[A_F1] > a[A_F1] then return true end
	end
	return false
end
function HudSeq.ends(data, seq, ag) mark(data, seq, ag, "ends", followed) end

function HudSeq.quads(data, seq, ag, f)
	if type(data) ~= "table" or f ~= math.floor(f) then return build(data, seq, ag, f) end
	local a = qcache[data]
	if not a then a = {}; qcache[data] = a end
	local b = a[seq]
	if not b then b = {}; a[seq] = b end
	local c = b[ag]
	if not c then
		c = { few = HudSeq.length(data, seq, ag) > KEEP_ALL and { at = 0 } or nil }
		b[ag] = c
	end
	local e = c[f]
	if e then return e[1], e[2] end
	local few = c.few
	if few then -- the oldest kept frame makes room
		few.at = few.at % KEEP_FEW + 1
		local old = few[few.at]
		few[few.at] = f
		e = old and c[old]
		if e then
			c[old] = nil
			local out = e[1]
			for i = #out, 1, -1 do
				free[#free + 1] = out[i]
				out[i] = nil
			end
		end
	end
	e = e or { {}, nil, { c = {} } } -- quads, anchor (or nil), the anchor's own table
	local _, anchor = build(data, seq, ag, f, e[1], e[3])
	e[2] = anchor
	c[f] = e
	return e[1], e[2]
end

-- HudSeq.look_through(data, seq [, ags]): still() of all groups (or of the list ags) now, so that no picture has to wait for it (2 ms for one)
-- HudSeq.still(data, seq, ag) -> true: every frame of the group looks the same (memoised; not asked of a group longer than KEEP_ALL frames: false)
local scache = setmetatable({}, { __mode = "k" })
local function alike(a, b)
	if a.blend ~= b.blend or a.u0 ~= b.u0 or a.v0 ~= b.v0 or a.u1 ~= b.u1 or a.v1 ~= b.v1 then return false end
	for i = 1, 4 do
		if a.x[i] ~= b.x[i] or a.y[i] ~= b.y[i] then return false end
		for k = 1, 4 do if a.c[i][k] ~= b.c[i][k] then return false end end
	end
	return true
end
local seen, seenAn = {}, { c = {} } -- one frame at a time, written over: none of them is kept
local function giveBack(t)
	for i = #t, 1, -1 do
		free[#free + 1] = t[i]
		t[i] = nil
	end
end
local function forget() giveBack(seen) end
local function stillNow(data, seq, ag, n)
	local q0, a0 = HudSeq.quads(data, seq, ag, 0)
	for f = 1, n - 1 do
		forget()
		local q, a = build(data, seq, ag, f, seen, seenAn)
		if #q ~= #q0 or (a == nil) ~= (a0 == nil) then return false end
		if a and (a.x ~= a0.x or a.y ~= a0.y or a.c[1] ~= a0.c[1] or a.c[2] ~= a0.c[2] or a.c[3] ~= a0.c[3] or a.c[4] ~= a0.c[4]) then return false end
		for i = 1, #q do if not alike(q[i], q0[i]) then return false end end
	end
	return true
end
local looked = 0
function HudSeq.looked() return looked end -- how many groups were looked through so far (tests)
function HudSeq.still(data, seq, ag)
	local a = scache[data]
	if not a then a = {}; scache[data] = a end
	local b = a[seq]
	if not b then b = {}; a[seq] = b end
	if b[ag] == nil then
		local n = HudSeq.length(data, seq, ag)
		looked = looked + 1
		b[ag] = n > 0 and n <= KEEP_ALL and stillNow(data, seq, ag, n)
		forget()
	end
	return b[ag]
end

-- HudSeq.learn(data, seq, ag): finds out which frames of the group look exactly like an earlier one (a digit of 301 frames: 21 pictures). Up to a few
-- ms: to be called while nothing waits for it (cl_hud.lua). HudSeq.first(data, seq, ag, f) -> that earlier frame, else (or not learned yet) f
local fcache = setmetatable({}, { __mode = "k" })
local floor = math.floor
local MOST = 1024 -- frames; a longer loop is not learned
local twin, twinAn = {}, { c = {} }
-- a way from a number to the same number is not quite that number (rounding, 1e-16): equal = to a millionth of a unit / of a colour
local TINY = 1e-6
local function near(x, y) return x - y < TINY and y - x < TINY end
local function twinQuad(a, b)
	if a.blend ~= b.blend or not (near(a.u0, b.u0) and near(a.v0, b.v0) and near(a.u1, b.u1) and near(a.v1, b.v1)) then return false end
	for i = 1, 4 do
		if not (near(a.x[i], b.x[i]) and near(a.y[i], b.y[i])) then return false end
		for k = 1, 4 do if not near(a.c[i][k], b.c[i][k]) then return false end end
	end
	return true
end
local function sum(q, a) -- equal frames have equal sums (all but a few at a rounding's edge: they count as different); the rest is compared
	local s, w = #q, 1
	local function add(x) w = (w * 1.6180339887 + 0.137) % 7.3 s = s + floor(x * 1e5 + 0.5) * floor(1 + w * 1000) end
	for i = 1, #q do
		local p = q[i]
		add(p.u0); add(p.v0); add(p.u1); add(p.v1); add(p.blend)
		for k = 1, 4 do
			local c = p.c[k]
			add(p.x[k]); add(p.y[k]); add(c[1]); add(c[2]); add(c[3]); add(c[4])
		end
	end
	if a then add(a.x); add(a.y); add(a.c[1]); add(a.c[2]); add(a.c[3]); add(a.c[4]) end
	return s
end
local function sameFrame(q, a, r, b)
	if #q ~= #r or (a == nil) ~= (b == nil) then return false end
	if a and not (near(a.x, b.x) and near(a.y, b.y) and near(a.c[1], b.c[1]) and near(a.c[2], b.c[2]) and near(a.c[3], b.c[3]) and near(a.c[4], b.c[4])) then
		return false
	end
	for i = 1, #q do if not twinQuad(q[i], r[i]) then return false end end
	return true
end
function HudSeq.learn(data, seq, ag)
	local a = fcache[data]
	if not a then a = {}; fcache[data] = a end
	local b = a[seq]
	if not b then b = {}; a[seq] = b end
	if b[ag] ~= nil then return end
	b[ag] = false
	local n = HudSeq.length(data, seq, ag)
	if n < 2 or n > MOST then return end
	local by, map, any = {}, {}, false
	for f = 0, n - 1 do
		giveBack(seen)
		local _, an = build(data, seq, ag, f, seen, seenAn)
		local s = sum(seen, an)
		local g = by[s]
		if g then
			giveBack(twin)
			local _, bn = build(data, seq, ag, g, twin, twinAn)
			if sameFrame(seen, an, twin, bn) then map[f], any = g, true end
		else
			by[s] = f
		end
	end
	giveBack(seen); giveBack(twin)
	if any then b[ag] = map end
end
function HudSeq.first(data, seq, ag, f)
	local t = fcache[data]
	t = t and t[seq]
	t = t and t[ag]
	return t and t[f] or f
end

-- What scrolls (a menu's smoke, flames, running signs; D-BOSS-521). quads() keeps the sprite where it is, but for a hair; who wants it to run asks here:
--   HudSeq.runs(data, seq, ag) -> true: a sprite of the group scrolls (memoised)
--   HudSeq.shift(sheet, s, clock) -> du, dv (sheet px, 0 to pu / pv), pu, pv: how far sprite row s has come within its own rectangle, pu x pv px. EXE
--     EXE to EXE: scroll x clock x the sheet's size, in whole 1/16 px, GS CLAMP 3 = repeated within the sprite. clock = frames since the
--     animation's start: it does not go back when the animation loops (EXE)
--   HudSeq.layers(data, seq, ag, f) -> { key, an, { from, to } | { quad, .. } .. } (memoised, read only): the group's quads in KH2's order, those that stand still as
--     their numbers in quads(), those that scroll as copies, u / v without any scroll. key = an earlier frame whose still quads are the same (else f), an = the anchor
local function scrolls(s) return s[5] ~= 0 or s[6] ~= 0 end
local rcache, lcache = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local function slot(c, data, seq)
	local a = c[data]
	if not a then a = {}; c[data] = a end
	local b = a[seq]
	if not b then b = {}; a[seq] = b end
	return b
end
function HudSeq.runs(data, seq, ag)
	local c = slot(rcache, data, seq)
	if c[ag] == nil then
		c[ag] = false
		for _, a in ipairs(HudData.anims(data, seq, ag) or {}) do
			for _, p in ipairs(HudData.sgroup(data, seq, a[A_SG]) or {}) do
				local s = HudData.sprite(data, seq, p[5])
				if s and scrolls(s) then c[ag] = true end
			end
		end
	end
	return c[ag]
end

local function way(scroll, clock, size, p)
	local n = scroll * clock * size * 16
	return (n < 0 and math.ceil(n) or math.floor(n)) / 16 % p
end
function HudSeq.shift(sheet, s, clock)
	local sc = sheet.scale or 1
	local pu, pv = math.ceil(s[3]) - math.floor(s[1]) + 1, math.ceil(s[4]) - math.floor(s[2]) + 1
	return way(s[5], clock, sheet.ps2w or sheet.tw / sc, pu), way(s[6], clock, sheet.ps2h or sheet.th / sc, pv), pu, pv
end

local function copyOf(q, s)
	local o = { x = {}, y = {}, c = {}, blend = q.blend, sprite = q.sprite, u0 = s[1], v0 = s[2], u1 = s[3], v1 = s[4] }
	for i = 1, 4 do
		local c = q.c[i]
		o.x[i], o.y[i], o.c[i] = q.x[i], q.y[i], { c[1], c[2], c[3], c[4] }
	end
	return o
end
function HudSeq.layers(data, seq, ag, f)
	local b = slot(lcache, data, seq)
	local c = b[ag]
	if not c then c = {}; b[ag] = c end
	local e = c[f]
	if e then return e end
	local qs, an = HudSeq.quads(data, seq, ag, f)
	local ref = c.ref -- (of a group whose frames are all kept)
	local same = ref ~= nil and #ref == #qs
	e = { key = f, an = an and { x = an.x, y = an.y, c = { an.c[1], an.c[2], an.c[3], an.c[4] } } }
	local last
	for i = 1, #qs do
		local q = qs[i]
		local s = HudData.sprite(data, seq, q.sprite)
		if scrolls(s) then
			if not (last and last[1] and type(last[1]) == "table") then last = {}; e[#e + 1] = last end
			local o = copyOf(q, s)
			local seen = c.quad and c.quad[i]
			if seen and twinQuad(seen, o) then o = seen elseif not seen then c.quad = c.quad or {}; c.quad[i] = o end
			last[#last + 1] = o
			same = same and ref[i].sprite == q.sprite
		else
			if not (last and type(last[1]) == "number") then last = { i, i }; e[#e + 1] = last end
			last[2] = i
			same = same and twinQuad(ref[i], q)
		end
	end
	if same then e.key = c.at elseif not ref and HudSeq.length(data, seq, ag) <= KEEP_ALL then c.ref, c.at = qs, f end
	c[f] = e
	return e
end

function HudSeq.look_through(data, seq, ags)
	if ags then
		for _, ag in ipairs(ags) do HudSeq.still(data, seq, ag) end
		return
	end
	local q = data.seqs[seq]
	for ag in pairs(q and q.agroups or {}) do HudSeq.still(data, seq, ag) end
end

-- the colour of the group's first animation running at whole frame f (the sprite's own colour left out), memoised
local tcache = setmetatable({}, { __mode = "k" })
function HudSeq.tint(data, seq, ag, f)
	local a = tcache[data]
	if not a then a = {}; tcache[data] = a end
	local b = a[seq]
	if not b then b = {}; a[seq] = b end
	local c = b[ag]
	if not c then c = {}; b[ag] = c end
	local e = c[f]
	if e then return e end
	for _, r in ipairs(HudData.anims(data, seq, ag) or {}) do
		if f >= r[A_F0] and f <= r[A_F1] then
			c[f] = animColor(r, f, {})
			return c[f]
		end
	end
	return nil -- not stored: a caller's clock may run on past the last frame
end

return HudSeq
