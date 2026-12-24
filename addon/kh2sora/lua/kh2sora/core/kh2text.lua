-- KH2 sys-font text layout (HUD plan H2 task 9). Pure: no GMod globals. Under GMod:
-- local KH2Text = include("kh2sora/core/kh2text.lua"). The font is the bake's `font` (builder/gmod/huddata.py): cells in
-- rows of `cols`, the first cell = KH2 text code `first` (32), widths[0..] = one advance per cell (DATA fontinfo.bar).
-- KH2 text is not ASCII: codes as OpenKh's international text table (PUBLIC; builder/hud/kh2hud.py kh2_text), the
-- punctuation / accent cells as they sit in the font sheet (DATA fontimage.bar, read off the bake's own sheet).
--   KH2Text.layout(font, text [, max_w]) -> { glyphs = { { code, x, cell } | { code, x, missing = true, text } }, w, clipped }
--     text = a UTF-8 string (player names, Reaction texts) or an array of KH2 codes (a bake label's `codes`); units =
--     PS2 px of the font. A character KH2's font lacks = missing (text = its UTF-8 bytes: draw it with another font) and
--     takes MISSING x the cell width. Stops before max_w, then clipped = true.
--   KH2Text.fit(font, text, max_w, min_sx) -> layout, sx: squeezed to sx (>= min_sx) to fit max_w, clipped past that
--   KH2Text.codes(s) -> { code .. }   a UTF-8 string as KH2 codes, "\n" = KH2's own line break; what the font lacks = "?"
local KH2Text = {}

KH2Text.SPACE = 6 -- GUESS: hudbake SORA_CMD_SPACE (Dusklight / Kairi): code 0x01 has no cell and no advance in fontinfo
KH2Text.MISSING = 0.6 -- GUESS: a fallback glyph's advance / the cell width
local C_SPACE, C_NEWLINE = 0x01, 0x02

local MAP = {}
for i = 0, 25 do MAP[65 + i], MAP[97 + i] = 0x2e + i, 0x9a + i end
for i = 0, 9 do MAP[48 + i] = 0x90 + i end
for cp, c in pairs({ [0x20] = C_SPACE, [0xa0] = C_SPACE, [0x0a] = C_NEWLINE, [0x2b] = 0x2b, [0x21] = 0x48, [0x3f] = 0x49,
	[0x25] = 0x4a, [0x2f] = 0x4b, [0x2e] = 0x4f, [0x2c] = 0x50, [0x3b] = 0x51, [0x3a] = 0x52, [0x2026] = 0x53,
	[0x2013] = 0x54, [0x2014] = 0x55, [0x7e] = 0x56, [0x28] = 0x5a, [0x29] = 0x5b, [0x5b] = 0x62, [0x5d] = 0x63,
	[0x3c] = 0x64, [0x3e] = 0x65, [0x2d] = 0x66, [0x26] = 0x86, [0x23] = 0x87, [0x27] = 0xee, [0x2019] = 0xec,
	[0x2018] = 0xeb, [0x22] = 0xed, [0x201c] = 0xe9, [0x201d] = 0xea, [0x2192] = 0xf9, [0x2190] = 0xfa,
	[0x2191] = 0xfb, [0x2193] = 0xfc, [0xb7] = 0xfd, [0x2605] = 0xef, [0x2606] = 0xf0,
	-- accents, in the sheet's order
	[0x152] = 0xb4, [0x153] = 0xb5, [0xdf] = 0xb6, [0xe0] = 0xb7, [0xe1] = 0xb8, [0xe2] = 0xb9, [0xe4] = 0xba,
	[0xe8] = 0xbb, [0xe9] = 0xbc, [0xea] = 0xbd, [0xeb] = 0xbe, [0xec] = 0xbf, [0xed] = 0xc0, [0xee] = 0xc1, [0xef] = 0xc2,
	[0xf1] = 0xc3, [0xf2] = 0xc4, [0xf3] = 0xc5, [0xf4] = 0xc6, [0xf6] = 0xc7, [0xf9] = 0xc8, [0xfa] = 0xc9, [0xfb] = 0xca,
	[0xfc] = 0xcb, [0xc0] = 0xd0, [0xc1] = 0xd1, [0xc2] = 0xd2, [0xc4] = 0xd3, [0xc8] = 0xd4, [0xc9] = 0xd5, [0xca] = 0xd6,
	[0xcb] = 0xd7, [0xcc] = 0xd8, [0xcd] = 0xd9, [0xce] = 0xda, [0xcf] = 0xdb, [0xd1] = 0xdc, [0xd2] = 0xdd, [0xd3] = 0xde,
	[0xd4] = 0xdf, [0xd6] = 0xe0, [0xd9] = 0xe1, [0xda] = 0xe2, [0xdb] = 0xe3, [0xdc] = 0xe4, [0xa1] = 0xe5, [0xbf] = 0xe6,
	[0xc7] = 0xe7, [0xe7] = 0xe8 }) do MAP[cp] = c end

-- the code point at byte i of s and its length; a broken sequence = that one byte, code point nil
local function utf8at(s, i)
	local b = s:byte(i)
	if b < 0x80 then return b, 1 end
	local n = (b >= 0xf0 and b < 0xf8) and 4 or (b >= 0xe0 and b < 0xf0) and 3 or (b >= 0xc2 and b < 0xe0) and 2 or nil
	if not n then return nil, 1 end
	local cp = b % 2 ^ (7 - n)
	for k = 1, n - 1 do
		local c = s:byte(i + k)
		if not c or c < 0x80 or c > 0xbf then return nil, 1 end
		cp = cp * 64 + c - 0x80
	end
	return cp, n
end

function KH2Text.codes(s)
	local out, i = {}, 1
	while i <= #s do
		local cp, step = utf8at(s, i)
		out[#out + 1] = cp and MAP[cp] or 0x49
		i = i + step
	end
	return out
end

function KH2Text.layout(font, text, max_w)
	local out = { glyphs = {}, w = 0, clipped = false }
	local isStr = type(text) == "string"
	local i, n = 1, (isStr or type(text) == "table") and #text or 0
	while i <= n do
		local code, step, raw = nil, 1, nil
		if isStr then
			local cp
			cp, step = utf8at(text, i)
			code = cp and MAP[cp]
			raw = text:sub(i, i + step - 1)
		else
			code = text[i]
		end
		i = i + step
		local g, adv
		if code == C_SPACE or code == C_NEWLINE then
			adv = KH2Text.SPACE
		else
			local w = code and font.widths[code - font.first]
			if w then
				g, adv = { code = code, x = out.w, cell = code - font.first }, w
			else
				g, adv = { code = code or 0, x = out.w, missing = true, text = raw }, KH2Text.MISSING * font.cell[1]
			end
		end
		if max_w and out.w + adv > max_w + 1e-6 then
			out.clipped = true
			break
		end
		if g then out.glyphs[#out.glyphs + 1] = g end
		out.w = out.w + adv
	end
	return out
end

function KH2Text.fit(font, text, max_w, min_sx)
	local l = KH2Text.layout(font, text)
	if l.w <= max_w then return l, 1 end
	local sx = math.max(min_sx, max_w / l.w)
	return KH2Text.layout(font, text, max_w / sx), sx
end

-- KH2Text.passes(r, g, b) -> { base, [additive, ...], full = { r, g, b } }: how to draw a KH2 text colour (0x80 = 1.0, the font's pixels
-- are 50% grey) with vertex colours up to 1.0. The first pass is blended, the others are added. The screen adds in LINEAR light
-- (live, menu looks: one pass of "what is over 1.0" gave 159 for KH2's 0xe6, as that sum says), so what is missing is worked out there
-- and shared out over as many equal passes as it needs. full = the colour itself, 0 .. 1 (for GMod's white font).
local function lin(v) return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
local function gamma(v) return v <= 0.0031308 and v * 12.92 or 1.055 * v ^ (1 / 2.4) - 0.055 end
local GREY = 0.5
function KH2Text.passes(r, g, b)
	local want = { r / 256, g / 256, b / 256 }
	local out, left, most = { { 0, 0, 0, 1 }, full = want }, {}, 0
	for k = 1, 3 do
		out[1][k] = math.min(1, want[k] / GREY)
		left[k] = math.max(0, lin(want[k]) - lin(GREY))
		most = math.max(most, left[k])
	end
	local n = math.ceil(most / lin(GREY))
	for i = 1, n do
		out[i + 1] = { 0, 0, 0, 1 }
		for k = 1, 3 do out[i + 1][k] = math.min(1, gamma(left[k] / n) / GREY) end
	end
	return out
end

-- KH2Text.lit(r, g, b) -> the same passes for a colour with 1.0 = 0x80, as the sprites have it (at most 0xFF: KH2's vertex colours are
-- 8 bits). Kept per colour, so a flashing part makes no new tables. Meant for 50% grey pixels, but a power-law gamma makes the sum
-- about right for every pixel. Drawn by KH2Sora.HudDraw.lit (cl_hud.lua), the one way to draw a HUD colour over 1.0.
local memo, kept = {}, 0
local function byte(v) return math.floor(math.max(0, math.min(255, v * 128)) + 0.5) end
function KH2Text.lit(r, g, b)
	r, g, b = byte(r), byte(g), byte(b)
	local key = (r * 256 + g) * 256 + b
	local p = memo[key]
	if not p then
		if kept >= 1024 then memo, kept = {}, 0 end
		p = KH2Text.passes(r, g, b)
		memo[key], kept = p, kept + 1
	end
	return p
end

return KH2Text
