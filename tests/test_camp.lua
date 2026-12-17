-- Tests for core/camp.lua (HUD H4 task 17): KH2's camp-menu nodes -> sprites and texts; layout numbers of a made-up bake.
local check = require("lib.check")
local Camp = require("kh2sora.core.camp")
local KH2Text = require("kh2sora.core.kh2text")

-- ag 0: anchor at (10, 20), 5 frames, light_x 100, text_y -4, text_scale 22, ui_pad 8, text_x 30; ag 1: a one-shot of 4; ag 2: grey anchor
local function anim(f1, x, y, c)
	return { 1 + 2 + 0x10 + 0x20 + 0x40 + 0x4000, 0, 0, f1, x, x, y, y, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0,
		0, c, c }
end
local W = 0x80808080
local data = { sheets = { s = {} }, seqs = { c = { sheet = "s", sprites = {}, parts = {}, sgroups = { [0] = { 0, 0 } },
	anims = { [0] = anim(4, 10, 20, W), [1] = anim(3, 0, 0, W), [2] = anim(4, 1, 2, 0x80404040) },
	agroups = { [0] = { 0, 1, 0, 0, 0, 0, 100, -4, 22, 8, 30 }, [1] = { 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0 }, [2] = { 2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0 } } } },
	layouts = { camp = { groups = { [0] = { 0, 2 } }, props = { [0] = { 0, 1, 0, 0, 5, 6 }, [1] = { 0, 1, 1, 3, 7, 8 } } } },
	font = { cell = { 18, 24 }, cols = 28, first = 32, widths = {} } }
for i = 0, 255 do data.font.widths[i] = 10 end

local function run(nodes, age)
	local ops = {}
	Camp.draw(data, "c", nodes, age or 0, function(op) ops[#ops + 1] = op end)
	return ops
end
local function texts(ops) local o = {}; for _, op in ipairs(ops) do if op.text then o[#o + 1] = op end end; return o end

check.run("test_camp_wx", function() -- a group narrower than it is (the AP bar); what hangs on it is not
	local o = run({ { loop = 0, wx = 0.25, kids = { { loop = 2 } } } }, 0)
	check.eq(o[1].wx, 0.25, "passed on"); check.eq(o[2].wx, nil, "its kid"); check.eq(o[2].x, 10, "at the anchor")
end)

check.run("test_camp_start_then_loop", function()
	local n = { { x = 3, y = 4, start = 1, loop = 0 } }
	check.eq(run(n, 0)[1].ag, 1, "opens"); check.eq(run(n, 0)[1].x, 3, "x"); check.eq(run(n, 2)[1].f, 2, "its frame")
	check.eq(run(n, 3)[1].ag, 0, "then loops"); check.eq(run(n, 5)[1].f, 2, "from its first frame"); check.eq(run(n, 8)[1].f, 0, "round")
	check.eq(run({ { loop = 2, age = 1 } }, 8)[1].f, 1, "a node's own age")
end)

check.run("test_camp_text_place", function()
	local t = texts(run({ { x = 100, y = 50, loop = 0, text = { 0x2e, 0x2e } } }))[1]
	check.near(t.x, 100 + 10 + 30, 1e-6, "the anchor + text_x"); check.near(t.y, 50 + 20 - 4, 1e-6, "+ text_y"); check.near(t.sy, 0.7, 1e-6, "root scale")
	check.near(t.sx, 0.7 * 0.85, 1e-6, "narrow"); check.eq(t.c[1], 1, "colour")
	t = texts(run({ { loop = 0, text = { 0x2e, 0x2e }, right = true } }))[1]
	check.near(t.x, 10 + 100 - 20 * 0.7 * 0.85, 1e-6, "KH2's text mode 1: ends at the anchor + light_x")
	local w; Camp.draw(data, "c", { { loop = 0, text = { 0x09, 0xe8 }, right = true } }, 0, function(op) if op.text then w = op end end, function() return { 1, 2 } end)
	check.near(w.x, 110 - 48 * 0.7 * 0.85, 1e-6, "its buttons count too")
	t = texts(run({ { loop = 2, text = { 0x2e } } }))[1]; check.eq(t.c[1], 0.5, "the group's colour")
	t = texts(run({ { loop = 2, text = { 0x2e }, white = true } }))[1]; check.eq(t.c[1], Camp.WHITE, "ignored")
	t = texts(run({ { loop = 0, text = { 0x2e }, text_tx = true } }))[1]; check.near(t.x, 10, 1e-6, "no text_x")
end)

check.run("test_camp_kids", function()
	local ops = run({ { x = 100, loop = 0, kids = { { loop = 2, y = 26, text = { 0x2e } }, { loop = 1, index = 2 } } } })
	check.near(ops[2].x, 110, 1e-6, "a child sits on its parent's anchor"); check.near(ops[2].y, 46, 1e-6, "+ its own y")
	check.near(texts(ops)[1].sy, 1, 1e-6, "the parent's text_scale / 22"); check.near(ops[4].y, 20 + 8 * 2, 1e-6, "ui_pad per index")
	ops = run({ { x = 100, loop = 0, no_child_tx = true, kids = { { loop = 2 } } } }); check.near(ops[2].x, 0, 1e-6, "keeps the parent's x")
	ops = run({ { x = 100, loop = 0, stack_h = true, kids = { { loop = 2 }, { loop = 2 } } } }); check.near(ops[3].x - ops[2].x, 100, 1e-6, "side by side")
	ops = run({ { x = 100, loop = 0, hidden = true, kids = { { loop = 2 } } } }); check.eq(#ops, 1, "hidden: only the child"); check.near(ops[1].x, 110, 1e-6, "in its place")
	ops = run({ { loop = 0, index = 2, stack_x = true } }); check.near(ops[1].x, 60, 1e-6, "a stacked root: text_x apart")
end)

check.run("test_camp_layout", function()
	local ops = {}
	Camp.layout(data, "c", "camp", 0, 2, function(op) ops[#ops + 1] = op end); check.eq(#ops, 1, "the second starts at 3"); check.eq(ops[1].x, 5, "x")
	ops = {}; Camp.layout(data, "c", "camp", 0, 4, function(op) ops[#ops + 1] = op end); check.eq(ops[2].f, 1, "its own clock")
	check.eq(Camp.layout_length(data, "c", "camp", 0), 7, "the longest: 3 + 4"); Camp.layout(data, "c", "camp", 9, 0, error)
end)

check.run("test_camp_text_lines", function()
	local l = Camp.text(data.font, { 0x2e, 0x09, 0xe8, 0x2e, 0x02, 0x07, 1, 2, 3, 4, 0x2e, 0x01, 0x2e }, function(c) return c == 0xe8 and { 69, 70 } or nil end)
	check.eq(#l, 6, "four letters, two icon cells"); check.eq(l[2].icon, 69, "the button"); check.near(l[4].x, 10 + 2 * 24, 1e-6, "after both")
	check.eq(l[5].y, 24, "new line"); check.eq(l[5].x, 0, "from the left; the 07 code's bytes are skipped"); check.near(l[6].x, 10 + KH2Text.SPACE, 1e-6, "space")
	check.eq(l.h, 48, "two lines"); check.near(l.w, 10 + 48 + 10, 1e-6, "the widest")
	check.eq(#Camp.text(data.font, "Ab 1"), 3, "plain text"); check.eq(#Camp.text(data.font, { 0x09, 0x99 }), 0, "an unknown icon draws nothing")
end)
