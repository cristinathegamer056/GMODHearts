-- FIXTURE for the HUD H1 game-side tests (test_huddata / test_hudseq): a gen/hud.lua in the REAL shape
-- (builder/gmod/huddata.py docstring: 0-based seq arrays, rows in cols order) with MADE-UP numbers: no KH2 rects, ids
-- or text. Sheet "gauge": 3 sprites, 3 parts, 2 sprite groups, 3 animations, 2 animation groups; sheet "face".
-- dofile() it for a fresh copy (tests edit it).
local C = 0x80808080 -- KH2 colour 1.0 (0xAABBGGRR, 0x80 = 1.0)

-- an animation row (cols.anim order) from named fields; defaults = a still, linear, no-bounce, no-rotate frame
local function anim(o)
	return {
		o.flags or 0x31, o.sg or 0, o.f0 or 0, o.f1 or 9,
		o.tx0 or 0, o.tx1 or o.tx0 or 0, o.ty0 or 0, o.ty1 or o.ty0 or 0,
		o.px0 or 0, o.px1 or o.px0 or 0, o.py0 or 0, o.py1 or o.py0 or 0,
		0, 0, 0, 0, o.rz0 or 0, o.rz1 or o.rz0 or 0,
		o.sc0 or 1, o.sc1 or o.sc0 or 1, 1, 1, 1, 1,
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		o.blend or 0, o.col0 or C, o.col1 or o.col0 or C,
	}
end

-- made-up advances: every cell 10, KH2's "i" (code 0xa2) 4
local font_widths = {}
for i = 0, 223 do font_widths[i] = 10 end
font_widths[0xa2 - 32] = 4

local T = {
	v = 1,
	cols = {
		agroup = { "first", "count", "noloop", "unk06", "loop0", "loop1", "light_x", "text_y", "text_scale", "ui_pad", "text_x" },
		anim = { "flags", "sg", "f0", "f1", "tx0", "tx1", "ty0", "ty1", "px0", "px1", "py0", "py1", "rx0", "rx1", "ry0",
			"ry1", "rz0", "rz1", "sc0", "sc1", "sx0", "sx1", "sy0", "sy1", "cx0", "cy0", "cx1", "cy1", "bx0", "bx1", "by0",
			"by1", "bxn", "byn", "blend", "col0", "col1" },
		lgroup = { "first", "count" },
		part = { "left", "top", "right", "bottom", "sprite" },
		prop = { "tex", "seq", "ag", "show", "x", "y" },
		sgroup = { "first", "count" },
		sprite = { "left", "top", "right", "bottom", "u_scroll", "v_scroll", "col_l", "col_t", "col_r", "col_b" },
	},
	sheets = {
		gauge = { mat = "kh2sora/hud/gauge", w = 64, h = 32, tw = 64, th = 32, ps2w = 32, ps2h = 16, scale = 2,
			src = "GUESS made-up fixture" },
		-- HUD H2 (hud task 9): the command menu, font and icon sheets
		command = { mat = "kh2sora/hud/command", w = 64, h = 32, tw = 64, th = 32, ps2w = 32, ps2h = 16, scale = 2,
			src = "GUESS made-up fixture" },
		font = { mat = "kh2sora/hud/font", w = 64, h = 64, tw = 64, th = 64, scale = 2, src = "GUESS made-up fixture" },
		icon = { mat = "kh2sora/hud/icon", w = 64, h = 64, tw = 64, th = 64, scale = 2, src = "GUESS made-up fixture" },
		face = { mat = "kh2sora/hud/face", w = 8, h = 8, tw = 8, th = 8, scale = 1, src = "GUESS made-up fixture" },
	},
	seqs = {
		gauge = {
			sheet = "gauge",
			sprites = { [0] = { 0, 0, 4, 4, 0, 0, C, C, C, C }, { 4, 0, 12, 8, 0, 0, C, C, C, C },
				{ 12, 0, 12, 8, 0, 0, 0x40808080, 0x40808080, 0x40808080, 0x40808080 } },
			parts = { [0] = { -4, -4, 0, 0, 0 }, { 0, 0, 8, 8, 1 }, { -10, 0, 0, 8, 2 } },
			sgroups = { [0] = { 0, 2 }, { 2, 1 } },
			anims = {
				[0] = anim({ flags = 0x33, sg = 0, f0 = 0, f1 = 9, tx0 = 10, ty0 = 20 }), -- linear, active (anchor)
				anim({ flags = 0x31, sg = 1, f0 = 0, f1 = 10, col0 = 0x00808080, col1 = 0x80808080 }), -- alpha 0 -> 1
				anim({ flags = 0x31, sg = 1, f0 = 0, f1 = 9, blend = 1 }),
			},
			-- ag 0: 10 frames (f 0..9), loops from 4; ag 1: once (noloop), frames 0..10
			agroups = { [0] = { 0, 1, 0, 0, 4, 0, 52, -2, 0, 0, 0 }, { 1, 2, 1, 0, 0, 0, 0, 0, 0, 0, 0 } },
		},
	},
	font = { sheet = "font", cols = 28, cell = { 18, 24 }, first = 32, widths = font_widths, src = "GUESS made-up fixture" },
	icons = { sheet = "icon", cols = 21, cell = { 24, 24 }, buttons = { ps_triangle = 67, ps_cross = 68, ps_square = 69,
		ps_circle = 70, xb_y = 34, xb_a = 35, xb_x = 36, xb_b = 37 }, src = "GUESS made-up fixture" },
	pieces = {
		cmenu = { sheet = "command", ag_back = 0, x = 28, y = 322, row_step = 22, sel_dx = 8, ag_title = 0, title_y0 = 388,
			row_y0 = 410, ag_row = 0, ag_row_last = 0, ag_row_sel = 0, ag_icon_frame = 0, ag_cursor = 0, label_dx = 10,
			page_dx = 16, src = "GUESS fixture" },
		rcslot = { sheet = "command", ag_offered = 0, ag_flash = 1, x = 36, y0 = 377, row_step = 22, src = "GUESS fixture" },
		frame = { w = 512, h = 416, unit_per_screen_h = 448, wide_shift_right = 85, wide_shift_left = -85, src = "GUESS fixture" },
		hp = { sheet = "gauge", x = 455, y = 355, ring_sg = { 0, 1, 0, 1 }, ghost_sg = { 0, 1 }, disc_sprite = 0,
			rim_sprite = 1, src = "GUESS fixture" },
		drive = { sheet = "gauge", ag_intro = 1, ag_idle = 0, ag_fill = 0, ag_digit0 = 0, ag_barup = 1, ag_full = 0,
			digit_dx = 5, digit_dy = -1, mask_w = 5, mask_h = 12, mask_dx = 5, mask_dy = 10, rad_per_point = 0.01,
			src = "GUESS fixture" },
	},
	labels = {
		cmd_attack = { msg = 1, codes = { 0x2e, 0x9a }, text = "Aa" }, cmd_magic = { msg = 2, codes = { 0x2e }, text = "A" },
		cmd_items = { msg = 3, codes = { 0x2e }, text = "A" }, cmd_drive = { msg = 4, codes = { 0x2e }, text = "A" },
		form_revert = { msg = 5, codes = { 0x2e }, text = "A" }, form_valor = { msg = 6, codes = { 0x2e }, text = "A" },
	},
	counts = { sheets = 2, sprites = 3, groups = 2, sprite_groups = 2, labels = 0, abilities = 0 },
}

T.seqs.command = { sheet = "command" } -- the gauge's made-up rows
for k, v in pairs(T.seqs.gauge) do if k ~= "sheet" then T.seqs.command[k] = v end end

-- HUD H4 (the ability screen): made-up costs 1..5 in a made-up order; every group of the page = the gauge's ag 0
T.sheets.camp = { mat = "kh2sora/hud/camp", w = 64, h = 64, tw = 64, th = 64, ps2w = 32, ps2h = 32, scale = 2, src = "GUESS fixture" }
T.seqs.camp1 = { sheet = "camp" }
for k, v in pairs(T.seqs.gauge) do if k ~= "sheet" then T.seqs.camp1[k] = v end end
T.seqs.camp1.agroups = {}
for i = 0, 300 do T.seqs.camp1.agroups[i] = T.seqs.gauge.agroups[0] end
T.pieces.abil = { sheet = "camp", rows = 9, head_ags = { action = 276, growth = 278, support = 280, weapons = 283 },
	row_ags = { action = 248, growth = 252, support = 262, weapons = 265 }, ap_box_ags = { 272, 273, 274 },
	switch_ags = { 237, 238, 239 }, help_x = 150, help_y = 352, src = "GUESS fixture" }
T.abilities = {}
for i, item in ipairs({ 560, 272, 270, 269, 265, 264, 559, 263, 262, 94, 95, 96, 97, 564, 565, 566, 567, 162, 163, 0x189, 0x18A,
	539, 158, 102, 103, 104, 105,
	137, 267, 271, 268, 273, 561, -- abilities_c
	390, 391, 414, 542, 415, 416, 266, 562, 411, 395, 402, 408, 409, 410, 412, 413, 421, 422, 98, 99, 100, 101,
	198, 400 }) do
	T.abilities[i] = { item = item, cat = 0, cat_name = "support", ap = i % 5 + 1, name = "item" .. item .. "_name",
		desc = "item" .. item .. "_desc" }
	T.labels["item" .. item .. "_name"] = { msg = 100 + i, codes = { 0x2e }, text = "Name " .. item }
	T.labels["item" .. item .. "_desc"] = { msg = 200 + i, codes = { 0x2e }, text = "Desc {09}{e8}" .. item .. "{4f}" }
end
for i, k in ipairs({ "camp_abilities", "abil_action", "abil_growth", "abil_support", "abil_weapons", "abil_none",
	"abil_dont_equip", "abil_equip", "abil_help_dont_equip", "abil_help_equip", "abil_switch", "stat_ap" }) do
	T.labels[k] = { msg = 300 + i, codes = { 0x2e }, text = k }
end
return T
