-- Tests for core/kh2text.lua (HUD H2 task 9): KH2 sys-font layout on the made-up fixture font.
local check = require("lib.check")
local T = require("kh2sora.core.kh2text")
local fake = dofile("tests/fixtures/hud_fake.lua")

check.run("test_kh2text_widths", function()
	local l = T.layout(fake.font, "Ai")
	check.eq(l.w, 14, "A 10 + i 4")
	check.eq(#l.glyphs, 2, "two glyphs")
	check.eq(l.glyphs[1].x, 0, "A x")
	check.eq(l.glyphs[2].x, 10, "i x")
	check.eq(l.glyphs[1].code, 0x2e, "A = KH2 code 0x2e")
	check.eq(l.glyphs[1].cell, 14, "cell = code - first")
	check.eq(l.clipped, false, "fits")
end)

check.run("test_kh2text_codes", function() -- a bake label's own bytes, with KH2's space (0x01: an advance, no glyph)
	local l = T.layout(fake.font, { 0x2e, 0x01, 0x9a })
	check.eq(#l.glyphs, 2, "space draws nothing")
	check.eq(l.glyphs[2].x, 10 + T.SPACE, "after the space")
	local s = T.layout(fake.font, "A a")
	check.eq(s.glyphs[2].x, l.glyphs[2].x, "string and codes agree")
	check.eq(s.glyphs[2].code, 0x9a, "a")
end)

check.run("test_kh2text_map", function()
	local function code(s) return T.layout(fake.font, s).glyphs[1].code end
	check.eq(code("0"), 0x90, "0"); check.eq(code("9"), 0x99, "9"); check.eq(code("Z"), 0x47, "Z"); check.eq(code("z"), 0xb3, "z")
	check.eq(code("!"), 0x48, "!"); check.eq(code("/"), 0x4b, "/"); check.eq(code("'"), 0xee, "'")
	check.eq(code("\195\169"), 0xbc, "e acute"); check.eq(code("\226\134\147"), 0xfc, "down arrow")
	check.eq(code("\226\128\148"), 0x55, "em dash")
end)

check.run("test_kh2text_missing_glyph", function()
	local l = T.layout(fake.font, "A\227\129\130i") -- U+3042
	check.eq(#l.glyphs, 3, "layout continues")
	check.eq(l.glyphs[2].missing, true, "missing")
	check.eq(l.glyphs[2].text, "\227\129\130", "its own UTF-8 text for the fallback font")
	check.eq(l.glyphs[2].cell, nil, "no cell")
	check.eq(l.glyphs[3].code, 0xa2, "i after it")
	check.eq(l.glyphs[3].x > l.glyphs[2].x, true, "it has a width")
	check.eq(T.layout(fake.font, { 0x3042 }).glyphs[1].missing, true, "a code outside the table")
	check.eq(T.layout(fake.font, "\255\254A").glyphs[3].code, 0x2e, "broken UTF-8 does not stop it")
	check.eq(T.layout(fake.font, "").w, 0, "empty")
	check.eq(T.layout(fake.font, nil).w, 0, "nil")
end)

check.run("test_kh2text_clip", function()
	local l = T.layout(fake.font, string.rep("A", 12), 50)
	check.eq(#l.glyphs, 5, "5 x 10")
	check.eq(l.w, 50, "w")
	check.eq(l.clipped, true, "clipped")
	check.eq(T.layout(fake.font, "AAAAA", 50).clipped, false, "exactly fits")
end)

check.run("test_kh2text_fit", function() -- long names: squeezed first, then clipped
	local l, sx = T.fit(fake.font, "AAAA", 100, 0.5)
	check.eq(sx, 1, "fits"); check.eq(l.clipped, false, "whole")
	l, sx = T.fit(fake.font, string.rep("A", 16), 100, 0.5)
	check.eq(sx, 100 / 160, "squeezed"); check.eq(#l.glyphs, 16, "whole text")
	l, sx = T.fit(fake.font, string.rep("A", 40), 100, 0.5)
	check.eq(sx, 0.5, "no further"); check.eq(#l.glyphs, 20, "then clipped"); check.eq(l.clipped, true, "clipped")
end)

check.run("test_kh2text_passes", function() -- the screen adds light in linear space: the passes must sum up to KH2's colour there
	local function lin(v) return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
	local GREY = 0.5 -- the font's own pixels
	for _, c in ipairs({ { 0xb4, 0xb4, 0xb4 }, { 0xe6, 0xe6, 0xe6 }, { 0xff, 0xa7, 0 }, { 0xb7, 0x79, 0 }, { 0x96, 0x96, 0x96 }, { 0x64, 0x64, 0x64 } }) do
		local p = T.passes(c[1], c[2], c[3])
		for k = 1, 3 do
			local sum = 0
			for _, col in ipairs(p) do
				check.eq(col[k] >= 0 and col[k] <= 1, true, "a colour GMod takes"); check.eq(col[4], 1, "alpha")
				sum = sum + lin(GREY * col[k])
			end
			check.near(sum, lin(c[k] / 256), 0.003, string.format("%02x channel %d", c[k], k))
		end
	end
	check.eq(#T.passes(0x64, 0x64, 0x64), 1, "greyed: one pass")
	check.eq(#T.passes(0xe6, 0xe6, 0xe6), 4, "selected: the base and three on top")
end)

check.run("test_kh2text_lit", function() -- the same passes for any HUD colour (1.0 = 0x80), kept
	local a = T.lit(255 / 128, 240 / 128, 0); local b = T.passes(255, 240, 0)
	check.eq(#a, #b, "passes' own numbers"); for i = 1, #a do for k = 1, 3 do check.eq(a[i][k], b[i][k], "pass " .. i) end end
	check.eq(T.lit(255 / 128, 240 / 128, 0), a, "kept: the same table"); check.eq(T.lit(3.97, 1.88, 0)[1][1], 1, "over 0xFF"); check.eq(#T.lit(3.97, 3.97, 3.97), #T.passes(255, 255, 255), "a vertex colour is 8 bits: 0xFF at most")
	check.eq(#T.lit(0.5, 0.2, 1), 1, "not over 1.0: one pass"); check.near(T.lit(0.5, 0.2, 1)[1][1], 0.5, 0.004, "its own colour"); check.eq(#T.lit(-1, 0, 0), 1, "below 0")
	for i = 1, 2000 do T.lit(i % 250 / 128, i % 97 / 128, 1) end; check.eq(#T.lit(255 / 128, 240 / 128, 0), #a, "a full memo starts again")
end)
