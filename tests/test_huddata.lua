-- Tests for core/huddata.lua (HUD H1 task 1): the gen/hud.lua check and its accessors, on the made-up fixture.
local check = require("lib.check")
local HudData = require("kh2sora.core.huddata")
local fake = dofile("tests/fixtures/hud_fake.lua")

check.run("test_huddata_ok", function()
	local ok, why = HudData.check(fake)
	check.eq(ok, true, why)
	check.eq(HudData.sprite(fake, "gauge", 1)[3] > 0, true, "rect")
	check.eq(HudData.sprite(fake, "gauge", 0)[1], 0, "0-based sprite ids")
	check.eq(HudData.agroup(fake, "gauge", 1) ~= nil, true, "ag 1")
	check.eq(#HudData.anims(fake, "gauge", 1), 2, "ag 1 anims")
	check.eq(#HudData.sgroup(fake, "gauge", 0), 2, "sg 0 parts")
	check.eq(HudData.sgroup(fake, "gauge", 1)[1][5], 2, "sg 1 part sprite")
	local x, y = HudData.anchor(fake, "orb")
	check.eq(x, 455, "x")
	check.eq(y, 355, "y")
	check.eq(HudData.piece(fake, "drive").ag_idle, 0, "piece")
	check.eq(HudData.sheet(fake, "gauge").scale, 2, "seq -> sheet")
end)

check.run("test_huddata_missing", function()
	check.eq(select(2, HudData.check(nil)), "not a table", "nil")
	check.eq(select(2, HudData.check({ v = 9 })), "version 9", "v")
	local t = dofile("tests/fixtures/hud_fake.lua")
	t.sheets.face = nil
	check.eq(select(2, HudData.check(t)), "sheet face", "face")
	t = dofile("tests/fixtures/hud_fake.lua")
	t.seqs.gauge.sprites = nil
	check.eq(select(2, HudData.check(t)), "sprites gauge", "sprites")
	t = dofile("tests/fixtures/hud_fake.lua")
	t.seqs.gauge.agroups = {}
	check.eq(select(2, HudData.check(t)), "agroups gauge", "agroups")
	t = dofile("tests/fixtures/hud_fake.lua")
	t.cols.anim[3] = "frame_start"
	check.eq(select(2, HudData.check(t)), "cols anim", "column order changed")
	t = dofile("tests/fixtures/hud_fake.lua")
	t.pieces.drive = nil
	check.eq(select(2, HudData.check(t)), "pieces drive", "pieces")
	check.eq(HudData.sprite(fake, "gauge", 999), nil, "unknown id")
	check.eq(HudData.sprite(fake, "nope", 1), nil, "unknown seq")
	check.eq(HudData.agroup(fake, "gauge", -1), nil, "negative ag")
	check.eq(HudData.anchor(fake, "nope"), nil, "unknown anchor")
end)

check.run("test_huddata_piece_fields", function() -- review minor 1: every field cl_hud indexes, else the fallback
	local function why(edit)
		local t = dofile("tests/fixtures/hud_fake.lua")
		edit(t)
		return select(2, HudData.check(t))
	end
	check.eq(why(function(t) t.pieces.hp.ring_sg = { 0, 1 } end), "pieces hp.ring_sg", "ring_sg needs 4")
	check.eq(why(function(t) t.pieces.hp.ghost_sg = nil end), "pieces hp.ghost_sg", "ghost_sg")
	check.eq(why(function(t) t.pieces.hp.x = "a" end), "pieces hp.x", "x")
	check.eq(why(function(t) t.pieces.hp.disc_sprite = nil end), "pieces hp.disc_sprite", "disc")
	check.eq(why(function(t) t.pieces.drive.ag_fill = nil end), "pieces drive.ag_fill", "ag_fill")
	check.eq(why(function(t) t.pieces.drive.mask_h = nil end), "pieces drive.mask_h", "mask_h")
	check.eq(why(function(t) t.pieces.drive.rad_per_point = nil end), "pieces drive.rad_per_point", "rad")
	check.eq(why(function(t) t.sheets.face.scale = 0 end), "sheet face", "face scale 0 (cl_hud divides by it)")
	check.eq(why(function(t) t.sheets.gauge.tw = 0 end), "sheet gauge", "tw 0")
end)

check.run("test_huddata_memo", function() -- review important 1: static bake rows, no new arrays per frame
	local t = dofile("tests/fixtures/hud_fake.lua")
	local a1, a2 = HudData.sgroup(t, "gauge", 0), HudData.sgroup(t, "gauge", 0)
	check.eq(rawequal(a1, a2), true, "sgroup same table")
	check.eq(rawequal(HudData.anims(t, "gauge", 1), HudData.anims(t, "gauge", 1)), true, "anims same table")
	check.eq(#HudData.anims(t, "gauge", 1), 2, "still 2")
	local u = dofile("tests/fixtures/hud_fake.lua")
	check.eq(rawequal(HudData.sgroup(u, "gauge", 0), a1), false, "another bake: its own cache")
end)

check.run("test_huddata_h2", function() -- HUD H2 task 9: what the command menu needs on top of H1's check
	local function why(edit)
		local t = dofile("tests/fixtures/hud_fake.lua")
		if edit then edit(t) end
		local h1 = HudData.check(t)
		return select(2, HudData.check(t, 2)), h1
	end
	check.eq(HudData.check(fake, 2), true, "fixture has H2")
	local w, h1 = why(function(t) t.sheets.command = nil end)
	check.eq(w, "sheet command", "command"); check.eq(h1, true, "H1's gauges still fine without it")
	check.eq(why(function(t) t.sheets.font.tw = nil end), "sheet font", "font sheet")
	check.eq(why(function(t) t.sheets.icon = nil end), "sheet icon", "icon sheet")
	check.eq(why(function(t) t.seqs.command = nil end), "sprites command", "seq")
	check.eq(why(function(t) t.pieces.cmenu.row_step = nil end), "pieces cmenu.row_step", "row_step")
	check.eq(why(function(t) t.pieces.rcslot = nil end), "pieces rcslot", "rcslot")
	check.eq(why(function(t) t.font.widths = {} end), "font widths", "widths")
	check.eq(why(function(t) t.font.cell = nil end), "font cell", "font cell")
	check.eq(why(function(t) t.icons.buttons = nil end), "icons buttons", "buttons")
	check.eq(why(function(t) t.labels.cmd_drive = nil end), "label cmd_drive", "label")
	check.eq(why(function(t) t.labels.form_valor.codes = {} end), "label form_valor", "empty label")
	check.eq(select(2, HudData.check(nil, 2)), "not a table", "nil")
end)

check.run("test_huddata_abil", function() -- HUD H4 task 14
	local Abil = require("kh2sora.core.abil")
	local a = HudData.abil(fake, 269)
	check.eq(a.ap, 5, "the fixture's cost"); check.eq(a.order, 4, "its place in the list"); check.eq(a.name, "item269_name", "label")
	check.eq(HudData.abil(fake, 1), nil, "no such row"); check.eq(HudData.abil(nil, 1), nil, "no bake")
	local ok, why = HudData.check(fake, 4); check.eq(ok, true, why)
	local t = dofile("tests/fixtures/hud_fake.lua")
	table.remove(t.abilities, 1)
	check.eq(select(2, HudData.check(t, 4)), "abil 560", "a missing ability row")
	check.eq(HudData.check(t), true, "H1's gauges do not care"); check.eq(HudData.check(t, 2), true, "nor the command menu")
	t = dofile("tests/fixtures/hud_fake.lua"); t.pieces.abil.row_ags.growth = nil
	check.eq(select(2, HudData.check(t, 4)), "pieces abil.row_ags", "page groups")
	t = dofile("tests/fixtures/hud_fake.lua"); t.labels.abil_equip = nil
	check.eq(select(2, HudData.check(t, 4)), "label abil_equip", "labels")
	t = dofile("tests/fixtures/hud_fake.lua"); t.abilities = nil
	check.eq(select(2, HudData.check(t, 4)), "abil " .. Abil.item(Abil.menu_names()[1], 0), "no list at all")
	local x = HudData.abil_costs(fake); check.eq(x[269].ap, 5, "the server keeps only the costs"); check.eq(x[269].name, nil, "no texts")
	local real = os.getenv("KH2SORA_HUD_GEN") -- a real local build: its ids
	if real then
		local r = dofile(real); local ok4, w4 = HudData.check(r, 4); check.eq(ok4, true, w4)
		for _, n in ipairs(Abil.menu_names()) do
			for lv = 1, Abil.DEFS[n].items and 4 or 1 do
				local row = HudData.abil(r, Abil.item(n, lv)); check.eq(row.ap > 0, true, n .. " AP"); check.eq(row.cat, Abil.DEFS[n].cat, n .. " category")
			end
		end
	end
end)

check.run("test_huddata_check_look", function() -- menu looks task 4: gen/looks/<key>.lua before it is drawn
	local function why(edit, groups)
		local t = dofile("tests/fixtures/look_ref.lua")
		edit(t)
		return select(2, HudData.check_look(t, groups or { 0 }))
	end
	check.eq(HudData.check_look(dofile("tests/fixtures/look_ref.lua"), { 0 }), true, "the builder's shape")
	check.eq(why(function(t) t.seqs.command = nil end), "sprites command", "no sequence")
	check.eq(why(function(t) t.v = 2 end), "version 2", "version")
	check.eq(why(function(t) t.sheets.command.mat = nil end), "sheet command", "no picture")
	check.eq(why(function(t) t.sheets.command.tw = 0 end), "sheet command", "no width")
	check.eq(why(function(t) t.sheets.command.scale = 0 end), "sheet command", "scale 0")
	check.eq(why(function(t) t.seqs.command.parts = nil end), "parts command", "parts")
	check.eq(why(function(t) t.seqs.command.sheet = "gauge" end), "sheet gauge", "its picture is another")
	check.eq(why(function() end, { 0, 6 }), "agroup 6", "a group the menu draws")
	check.eq(select(2, HudData.check_look(nil, {})), "not a table", "nil")
end)

-- The PS2 disc's prompt on an enemy (Reversal) has the button and "PUSH!" inside its burst, the PC's has "PUSH!" as a group of its own and no
-- button: HudData.split_prompt makes the first as the second
check.run("split_prompt", function()
	local C = 0x80808080
	local function anim(sg, f0, f1, ty, sc) local a = { 0x7031, sg, f0, f1, 0, 0, ty, ty } for i = 9, 18 do a[i] = 0 end for i = 19, 24 do a[i] = 1 end a[19], a[20] = sc, sc for i = 25, 35 do a[i] = 0 end a[36], a[37] = C, C return a end
	local GLOW, BUTTON, PUSH, STAR = 0, 1, 2, 3
	local function disc()
		return { seqs = { mark = { sheet = "mark", sprites = {}, parts = {}, sgroups = {},
			anims = { [0] = anim(GLOW, 0, 156, 4, 7), anim(BUTTON, 0, 156, 0, 1.5), anim(PUSH, 12, 156, 30, 2), anim(PUSH, 0, 12, 30, 2), anim(STAR, 84, 156, 0, 1.5), anim(GLOW, 0, 9, 4, 7), anim(BUTTON, 0, 9, 0, 1.5) },
			agroups = { [57] = { 5, 2, 1, 997, 0, 0 }, [58] = { 0, 5, 0, 737, 84, 0 } } } } }
	end
	local M = { on = 58, off = 57, push = 77 }
	local function sgs(t, ag) local o = {} for _, a in ipairs(HudData.anims(t, "mark", ag)) do o[#o + 1] = a[2] end return table.concat(o, " ") end
	local t = disc()
	check.eq(HudData.split_prompt(t, "mark", M, 0.5), true)
	check.eq(sgs(t, 58), "0 3"); check.eq(sgs(t, 57), "0"); check.eq(sgs(t, 77), "2 2")
	local p = HudData.anims(t, "mark", 77)
	check.eq(p[1][19], 1, "drawn in the HUD's size, the burst in half: half of its own"); check.eq(p[1][20], 1); check.eq(p[1][7], 30, "at the PC's place")
	check.eq(p[1][3], 12); check.eq(p[2][4], 12)
	local g = HudData.agroup(t, "mark", 77); check.eq(g[5], 84, "the burst's loop"); check.eq(g[3], 0)
	check.eq(HudData.agroup(t, "mark", 57)[3], 1)
	check.eq(HudData.split_prompt(t, "mark", M, 0.5), false, "done already, or a PC's: left alone"); check.eq(sgs(t, 58), "0 3")
	t = disc(); t.seqs.mark.agroups[57] = nil; check.eq(HudData.split_prompt(t, "mark", M, 0.5), false); check.eq(sgs(t, 58), "0 1 2 2 3", "not as read: untouched")
	t = disc(); t.seqs.mark.anims[2][7], t.seqs.mark.anims[2][8], t.seqs.mark.anims[3][7], t.seqs.mark.anims[3][8] = 0, 0, 0, 0
	check.eq(HudData.split_prompt(t, "mark", M, 0.5), false); check.eq(sgs(t, 58), "0 1 2 2 3")
	check.eq(HudData.split_prompt({}, "mark", M, 0.5), false); check.eq(HudData.split_prompt(nil, "mark", M, 0.5), false)
end)
