-- KH2's camp (pause) menu pages as nodes (HUD H4 task 17). Pure: no GMod globals. Under GMod:
-- local Camp = include("kh2sora/core/camp.lua").
-- Port of OpenKH's AnimatedSequenceFactory / LayoutRenderer (Apache-2.0, https://github.com/OpenKH/OpenKh, PUBLIC) as Kairi's
-- sora_camp_seq.h carries it (cs_draw_node_, cs_draw_layout, cs_text; KH2's text mode 1 there), on core/hudseq.lua.
--   A node = { x, y, start, loop (camp groups; start plays once, then loop), age (frames since this node appeared; nil = the
--     page's; with clock = a table: the name of its field that holds the age), text (an array of KH2 codes or a UTF-8 string), kids = { node .. }, and OpenKH's flags:
--     index (stack place: x += text_x * index with stack_x), right (text ends at the anchor + light_x), text_tx (text without
--     text_x), white (text ignores the group's colour: Camp.WHITE), tint (a text colour of its own), small (text scale 0.7 whatever the parent's), no_child_tx (children
--     keep the parent's x), stack_h (each child light_x further right); hit = anything: passed on with its sprites;
--     hidden = only its children show; wx = the group's own x scale (KH2's bars), not its children's }
--   Camp.draw(data, seq, nodes, age, emit, icon, reuse)     emit(op) in drawing order (icon as for Camp.text: the width of a right text):
--     { ag, f, x, y, hit, wx }                   a group at frame f, its origin at (x, y) in KH2 frame units
--     { text, x, y, sx, sy, c = {r, g, b, a}, hit }   text's top left; sx / sy = units per font px; 1.0 = KH2 0x80
--     reuse: one table for every op, good only until emit returns (no garbage per frame). Camp.forget(): the icons are others now
--   Camp.layout(data, seq, name, i, f, emit, reuse)   layout group i at frame f;  Camp.layout_length(data, seq, name, i) -> frames
--   Camp.text(font, text, icon) -> { { x, y, cell } | { x, y, icon = cell } .., w, h } in font px; icon(code) -> { icon cells }
--     for KH2's button code 09 <code>, other control codes are skipped with their bytes
local HudData, HudSeq, KH2Text
if include then
	HudData = include("kh2sora/core/huddata.lua")
	HudSeq = include("kh2sora/core/hudseq.lua")
	KH2Text = include("kh2sora/core/kh2text.lua")
else
	HudData = require("kh2sora.core.huddata")
	HudSeq = require("kh2sora.core.hudseq")
	KH2Text = require("kh2sora.core.kh2text")
end

local Camp = {}

Camp.SCALE = 0.7   -- text scale under a group without its own (OpenKH AnimatedSequenceFactory, PUBLIC)
Camp.UNIT = 22     -- text_scale that is 1.0 (the same)
Camp.NARROW = 0.85 -- x scale (OpenKH DrawContext.GlobalScale, the same)
Camp.WHITE = 1.875 -- 0xf0 / 0x80, the camp page's white names (DATA camp1 ag 123); the font's own pixels are 50% grey
local ICON_W = 24  -- an icon cell's advance in font px (the bake's icon cell)

-- argument bytes of KH2's control codes (OpenKh Msg.cs, PUBLIC)
local ARGS = { [0x04] = 1, [0x06] = 1, [0x09] = 1, [0x0a] = 1, [0x0b] = 1, [0x0c] = 1, [0x0e] = 1, [0x16] = 1, [0x19] = 1,
	[0x1a] = 1, [0x1b] = 1, [0x1c] = 1, [0x1d] = 1, [0x1e] = 1, [0x1f] = 1, [0x12] = 2, [0x14] = 2, [0x15] = 2, [0x17] = 2,
	[0x18] = 2, [0x08] = 3, [0x07] = 4, [0x11] = 4, [0x13] = 4, [0x0f] = 5, [0x05] = 6 }

function Camp.text(font, text, icon)
	local out, x, y, w = { w = 0, h = font.cell[2] }, 0, 0, 0
	if type(text) == "string" then
		local l = KH2Text.layout(font, text)
		for _, g in ipairs(l.glyphs) do
			if g.cell then out[#out + 1] = { x = g.x, y = 0, cell = g.cell } end
		end
		out.w = l.w
		return out
	end
	local i = 1
	while i <= #text do
		local c = text[i]
		if c == 0x01 then
			x = x + KH2Text.SPACE
		elseif c == 0x02 then
			x, y = 0, y + font.cell[2]
		elseif c < 0x20 then
			if c == 0x09 then
				for _, cell in ipairs(icon and icon(text[i + 1]) or {}) do
					out[#out + 1] = { x = x, y = y, icon = cell }
					x = x + ICON_W
				end
			end
			i = i + (ARGS[c] or 0)
		else
			local cell = c - font.first
			out[#out + 1] = { x = x, y = y, cell = cell }
			x = x + (font.widths[cell] or font.cell[1])
		end
		if x > w then w = x end
		i = i + 1
	end
	out.w, out.h = w, y + font.cell[2]
	return out
end

local ST = {} -- scratch for HudSeq.frame
local function frameAt(data, seq, ag, t)
	ST.ag, ST.t, ST.once, ST.done = ag, t, false, false
	return HudSeq.frame(data, seq, ST)
end

local function frameOf(data, seq, node, age)
	local a = node.age or age
	if node.clock then a = node.clock[a] or 0 end
	a = math.max(0, math.floor(a))
	if node.start then
		local n = HudSeq.length(data, seq, node.start) - 1
		if a < n or not node.loop then return node.start, math.min(a, math.max(n, 0)) end
		a = a - n
	end
	return node.loop, frameAt(data, seq, node.loop, a)
end

local ZERO = { 0, 0, 0, 0 }
local OP, OPC, KIDS = {}, {}, {} -- reuse: the op, a white text's colour, one parent context per depth
local function op(reuse)
	if not reuse then return {} end
	for k in pairs(OP) do OP[k] = nil end
	return OP
end

-- a right text's width, once per text (no icon changes it but by Camp.forget)
local widths = setmetatable({}, { __mode = "k" })
function Camp.forget() widths = setmetatable({}, { __mode = "k" }) end
local function width(font, text, icon)
	local w = widths[text]
	if w and w[1] == font then return w[2] end
	w = { font, Camp.text(font, text, icon).w }
	widths[text] = w
	return w[2]
end

local function drawNode(data, seq, node, age, p, emit, icon, reuse, depth)
	local ag, f = frameOf(data, seq, node, age)
	local g = HudData.agroup(data, seq, ag)
	if not g then return end
	local light, text_y, scale, pad, text_x = g[7] or 0, g[8] or 0, g[9] or 0, g[10] or 0, g[11] or 0
	local index = node.index or 0
	local x = (node.x or 0) + (node.stack_x and text_x * index or 0) + p.x
	local y = (node.y or 0) + p.y
	if not node.hidden then
		local o = op(reuse)
		o.ag, o.f, o.x, o.y, o.hit, o.wx = ag, f, x, y, node.hit, node.wx
		emit(o)
	end
	local _, an = HudSeq.quads(data, seq, ag, f)
	local cx, cy, c = 0, 0, ZERO
	if an then cx, cy, c = x + an.x, y + an.y, an.c end
	if node.text then
		local ts = (p.scale == 0 or node.small) and Camp.SCALE or p.scale / Camp.UNIT
		local tx = node.text_tx and 0 or text_x
		if node.right then tx = light - (reuse and width(data.font, node.text, icon) or Camp.text(data.font, node.text, icon).w) * ts * Camp.NARROW end
		local o = op(reuse)
		o.text, o.x, o.y, o.sx, o.sy, o.hit, o.c = node.text, cx + tx, cy + text_y, ts * Camp.NARROW, ts, node.hit, node.tint or c
		if node.white and not node.tint then
			o.c = reuse and OPC or {}
			o.c[1], o.c[2], o.c[3], o.c[4] = Camp.WHITE, Camp.WHITE, Camp.WHITE, c[4]
		end
		emit(o)
	end
	if not node.kids then return end
	local k = KIDS[depth]
	if not k then k = {}; KIDS[depth] = k end
	k.x, k.y, k.scale = node.no_child_tx and p.x or cx, cy, scale
	for _, kid in ipairs(node.kids) do
		k.y = cy + pad * (kid.index or 0)
		drawNode(data, seq, kid, age, k, emit, icon, reuse, depth + 1)
		if node.stack_h then k.x = k.x + light end
	end
end

local TOP = { x = 0, y = 0, scale = 0 }
function Camp.draw(data, seq, nodes, age, emit, icon, reuse)
	for _, n in ipairs(nodes) do drawNode(data, seq, n, age, TOP, emit, icon, reuse, 1) end
end

local kept = setmetatable({}, { __mode = "k" }) -- the bake does not change
local function props(data, name, i)
	local d = kept[data]
	if not d then d = {}; kept[data] = d end
	local n = d[name]
	if not n then n = {}; d[name] = n end
	if n[i] then return n[i] end
	local L = type(data.layouts) == "table" and data.layouts[name]
	local g = L and L.groups and L.groups[i]
	local out = {}
	for k = 0, (g and g[2] or 0) - 1 do out[#out + 1] = L.props[g[1] + k] end
	n[i] = out
	return out
end

function Camp.layout(data, seq, name, i, f, emit, reuse)
	for _, p in ipairs(props(data, name, i)) do -- tex, seq, ag, show, x, y
		if f >= p[4] then
			local o = op(reuse)
			o.ag, o.f, o.x, o.y = p[3], frameAt(data, seq, p[3], f - p[4]), p[5], p[6]
			emit(o)
		end
	end
end

function Camp.layout_length(data, seq, name, i)
	local n = 0
	for _, p in ipairs(props(data, name, i)) do n = math.max(n, p[4] + HudSeq.length(data, seq, p[3])) end
	return n
end

return Camp
