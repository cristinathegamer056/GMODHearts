-- Tests for core/glyph.lua (HUD H2 task 9): which button glyph the Reaction slot shows.
local check = require("lib.check")
local Glyph = require("kh2sora.core.glyph")
local Btn = require("kh2sora.core.buttons")
local B = dofile("tests/fixtures/hud_fake.lua").icons.buttons

check.run("test_glyph_device", function()
	check.eq(Glyph.device("pad", "Xbox Wireless Controller"), "xbox", "xbox")
	check.eq(Glyph.device("pad", "XInput Controller #1"), "xbox", "xinput")
	check.eq(Glyph.device("pad", "DualSense Wireless Controller"), "ps", "dualsense")
	check.eq(Glyph.device("pad", nil), "ps", "no name")
	check.eq(Glyph.device("live", "xbox"), "xbox", "a live test pad")
	check.eq(Glyph.device("keyboard", "Xbox Wireless Controller"), "kb", "keyboard")
	check.eq(Glyph.device(nil, nil), "kb", "nothing yet")
end)

check.run("test_glyph_cells", function()
	local jp, west = Btn.roles("jp"), Btn.roles("west")
	check.eq(Glyph.cell(B, "ps", "triangle", jp), 67, "PS triangle")
	check.eq(Glyph.cell(B, "xbox", "triangle", jp), 34, "Xbox Y")
	check.eq(Glyph.cell(B, "ps", "confirm", jp), 70, "jp confirm = circle")
	check.eq(Glyph.cell(B, "xbox", "confirm", west), 35, "west confirm = A")
	check.eq(Glyph.cell(B, "xbox", "cancel", west), 37, "west cancel = B")
	check.eq(Glyph.cell(B, "kb", "triangle", jp), nil, "keyboard: no pad glyph")
	check.eq(Glyph.cell(B, "ps", "nope", jp), nil, "unknown role")
end)

check.run("test_glyph_key", function() -- KH2 PC's own key caps in the icon sheet
	check.eq(Glyph.key_cell("a"), 111, "A"); check.eq(Glyph.key_cell("E"), 115, "E"); check.eq(Glyph.key_cell("z"), 136, "Z")
	check.eq(Glyph.key_cell("MOUSE3"), nil, "no cap: drawn as text"); check.eq(Glyph.key_cell(nil), nil, "unbound")
end)

check.run("test_glyph_slots", function()
	local B = { xb_x = 36, xb_y = 34, ps_circle = 70, ps_cross = 68, ps_square = 69, ps_triangle = 67, xb_a = 35, xb_b = 37 }
	local G = require("kh2sora.core.glyph")
	for i, w in ipairs({ 67, 69, 68, 70 }) do check.eq(G.slot_cell(B, "ps", i), w) end
	for i, w in ipairs({ 34, 36, 35, 37 }) do check.eq(G.slot_cell(B, "xbox", i), w) end
	check.eq(G.slot_cell(B, "kb", 1), nil); check.eq(G.slot_cell(B, "ps", 5), nil)
end)

check.run("test_glyph_text_codes", function() -- "Use e8 and push de to sprint": e8 = the left stick, de = Square
	local r = Btn.roles and Btn.roles("western") or nil
	check.eq(Glyph.text_cells(B, "ps", 0xde, r)[1], 69); check.eq(Glyph.text_cells(B, "xbox", 0xde, r)[1], 36); check.eq(Glyph.text_cells(B, "kb", 0xde, r)[1], 137)
	check.eq(Glyph.text_cells(B, "ps", 0xe8, r)[1], 78); check.eq(#Glyph.text_cells(B, "kb", 0xe8, r), 4)
end)
