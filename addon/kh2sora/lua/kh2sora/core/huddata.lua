-- KH2 HUD bake reader (HUD plan H1 task 1): checks the gen/hud.lua table builder/gmod/huddata.py writes and gives
-- the rest of the HUD its rows. Pure: no GMod globals. Under GMod: local HudData = include("kh2sora/core/huddata.lua").
--
-- The table (builder/gmod/huddata.py docstring; contract test tests/test_hudgen.lua):
--   v = 1; sheets[name] = { mat, w, h, tw, th, ps2w?, ps2h?, scale, src }; cols.<kind> = column names;
--   seqs[seq] = { sheet, sprites, parts, sgroups, anims, agroups } (0-based arrays as KH2 counts them, rows in
--   cols.<kind> order); pieces[key] = KH2 positions / ids with their src tags (builder/hud/pieces.py); counts.
-- Every later HUD piece reads the bake only through these accessors.
--   HudData.check(t) -> ok, why   why: "not a table" | "version <v>" | "cols <kind>" | "sheet <name>" |
--                                      "sprites <seq>" | "parts <seq>" | "sgroups <seq>" | "anims <seq>" |
--                                      "agroups <seq>" | "pieces <key>"
--   HudData.check(t, 2) -> ok, why   what the command menu needs (HUD H2), on top of the table / version / column checks:
--                                      + "font widths|cell" | "icons buttons" | "label <key>". Apart from check(t): a
--                                      bake without the menu's parts still draws H1's gauges
--   HudData.check_look(t, groups) -> ok, why   a command menu look (gen/looks/<key>.lua, core/menustyle.lua: v, seqs.command,
--                                      sheets.command only) that has every animation group id in groups; why as check + "agroup <id>"
--   HudData.check_face(t, name) -> ok, why   one portrait of a world costume (gen/costume/<key>.lua)
--   HudData.sprite(t, seq, id) -> row {left, top, right, bottom, u_scroll, v_scroll, col_l, col_t, col_r, col_b} | nil
--                                 (left .. bottom = the sprite's rect in PS2 px of its sheet)
--   HudData.sgroup(t, seq, sg) -> { part rows {left, top, right, bottom, sprite} } | nil (memoised: read only)
--   HudData.agroup(t, seq, ag) -> row {first, count, noloop, unk06, loop0, loop1, light_x, text_y, text_scale, ui_pad,
--                                 text_x} | nil
--   HudData.anims(t, seq, ag) -> { anim rows (cols.anim order) } | nil
--   HudData.anchor(t, key) -> x, y | nil   (KH2's 512 x 416 frame units; "orb" = pieces.hp)
--   HudData.piece(t, key) -> pieces[key] | nil
--   HudData.sheet(t, seq) -> sheets[seqs[seq].sheet] | nil
--   HudData.check(t, 4) -> ok, why   what the ability screen needs (HUD H4): the camp sheet + its sequence, pieces.abil, the
--                                      menu's font / icons, its labels and a row for every Abil menu DEF ("abil <item>")
--   HudData.abil(t, item) -> { ap, order = place in 03system's table, cat, name, desc = label keys } | nil
--   HudData.abil_costs(t) -> { [item] = { ap, order } } (what a server keeps of the bake)
--   HudData.has(t, seq, ags) -> true | false, "ag <n>"   every listed animation group is there down to its sprites (the
--                                 enemy bar, the MP bar: pieces check(t) does not ask for)
--   HudData.split_prompt(t, seq, M, k) -> true (done) | false (nothing to do: t is as it was)   M = { on, off, push } (core/bosscmd.lua MARK).
--                                 The PS2 disc has the button and "PUSH!" inside its prompt's burst `on`; the PC has "PUSH!" as the group `push`
--                                 and no button in it (DATA tt0field 'fiel' of both). This makes the first like the second: the player's own button
--                                 is drawn there. k = the burst's size against that of `push`
local Abil
if include then
	Abil = include("kh2sora/core/abil.lua")
else
	Abil = require("kh2sora.core.abil")
end
local HudData = {}

HudData.VERSION = 1
-- the sheets H1 draws from (gauge: es0field 'gaug'; face: Sora's portrait p_ex100) and the seqs / pieces it reads
HudData.REQUIRED_H1 = { "gauge", "face" }
HudData.SEQS_H1 = { "gauge" }
HudData.PIECES_H1 = { "frame", "hp", "drive" }
-- piece fields cl_hud.lua reads: 0 = a number, n = an array of n numbers (builder/hud/pieces.py PIECES)
HudData.FIELDS_H1 = {
	hp = { x = 0, y = 0, ring_sg = 4, ghost_sg = 2, disc_sprite = 0, rim_sprite = 0 },
	drive = { ag_intro = 0, ag_idle = 0, ag_fill = 0, ag_digit0 = 0, ag_barup = 0, ag_full = 0, digit_dx = 0,
		digit_dy = 0, mask_w = 0, mask_h = 0, mask_dx = 0, mask_dy = 0, rad_per_point = 0 },
}

-- the command menu (HUD H2 task 9): 'comw', the sys font, the button icons
HudData.REQUIRED_H2 = { "command", "font", "icon" }
HudData.SEQS_H2 = { "command" }
HudData.PIECES_H2 = { "cmenu", "rcslot" }
HudData.FIELDS_H2 = {
	cmenu = { ag_back = 0, x = 0, y = 0, row_step = 0, sel_dx = 0, ag_title = 0, title_y0 = 0, row_y0 = 0, ag_row = 0,
		ag_row_last = 0, ag_row_sel = 0, ag_icon_frame = 0, ag_cursor = 0, label_dx = 0, page_dx = 0 },
	rcslot = { ag_offered = 0, ag_flash = 0, x = 0, y0 = 0, row_step = 0 },
}
HudData.LABELS_H2 = { "cmd_attack", "cmd_magic", "cmd_items", "cmd_drive", "form_revert", "form_valor" }
HudData.BUTTONS_H2 = { "ps_triangle", "ps_cross", "ps_circle", "xb_y", "xb_a", "xb_b" }

-- the ability screen (HUD H4): KH2's camp menu sheet; the groups Params.campAbil names are in the same sequence
HudData.REQUIRED_H4 = { "camp", "font", "icon" }
HudData.SEQS_H4 = { "camp1" }
HudData.PIECES_H4 = { "abil" }
HudData.FIELDS_H4 = { abil = { rows = 0, help_x = 0, help_y = 0, ap_box_ags = 3, switch_ags = 3 } }
HudData.LABELS_H4 = { "camp_abilities", "abil_action", "abil_growth", "abil_support", "abil_weapons", "abil_dont_equip",
	"abil_equip", "abil_help_dont_equip", "abil_help_equip" }

-- the column orders this file reads rows by (builder/gmod/huddata.py cols; a change there must change these)
HudData.COLS = {
	sprite = { "left", "top", "right", "bottom", "u_scroll", "v_scroll", "col_l", "col_t", "col_r", "col_b" },
	part = { "left", "top", "right", "bottom", "sprite" },
	sgroup = { "first", "count" },
	anim = { "flags", "sg", "f0", "f1", "tx0", "tx1", "ty0", "ty1", "px0", "px1", "py0", "py1", "rx0", "rx1", "ry0",
		"ry1", "rz0", "rz1", "sc0", "sc1", "sx0", "sx1", "sy0", "sy1", "cx0", "cy0", "cx1", "cy1", "bx0", "bx1", "by0",
		"by1", "bxn", "byn", "blend", "col0", "col1" },
	agroup = { "first", "count", "noloop", "unk06", "loop0", "loop1", "light_x", "text_y", "text_scale", "ui_pad",
		"text_x" },
}

local function has0(a)
	return type(a) == "table" and a[0] ~= nil
end

local function colsOk(t, kind)
	local c = type(t.cols) == "table" and t.cols[kind]
	if type(c) ~= "table" then return false end
	for i, n in ipairs(HudData.COLS[kind]) do
		if c[i] ~= n then return false end
	end
	return true
end

local function cells(c)
	return type(c) == "table" and (tonumber(c[1]) or 0) > 0 and (tonumber(c[2]) or 0) > 0
end

local function labelsOk(t, keys)
	for _, k in ipairs(keys) do
		local l = type(t.labels) == "table" and t.labels[k]
		if type(l) ~= "table" or type(l.codes) ~= "table" or #l.codes == 0 then return false, "label " .. k end
	end
	return true, nil
end

-- the parts only the command menu reads (the sheets / seqs / pieces are checked by now)
local function checkMenu(t)
	local f, ic = t.font, t.icons
	if type(f) ~= "table" or not has0(f.widths) then return false, "font widths" end
	if not cells(f.cell) or not tonumber(f.cols) or not tonumber(f.first) then return false, "font cell" end
	if type(ic) ~= "table" or type(ic.buttons) ~= "table" or not cells(ic.cell) or not tonumber(ic.cols) then
		return false, "icons buttons"
	end
	for _, k in ipairs(HudData.BUTTONS_H2) do
		if type(ic.buttons[k]) ~= "number" then return false, "icons buttons" end
	end
	return true, nil
end

-- 03system's ability rows by item id, once per bake (category 1, the Limits, has no name in the bake: core/abil.lua trinitylimit)
local abilMemo = setmetatable({}, { __mode = "k" })
function HudData.abil_rows(t)
	if type(t) ~= "table" then return {} end
	local by = abilMemo[t]
	if not by then
		by = {}
		for i, a in ipairs(type(t.abilities) == "table" and t.abilities or {}) do
			if type(a) == "table" and a.item and tonumber(a.ap) and not by[a.item] then
				by[a.item] = { ap = tonumber(a.ap), order = i, cat = a.cat_name or a.cat == 1 and "action" or nil, name = a.name, desc = a.desc }
			end
		end
		abilMemo[t] = by
	end
	return by
end
function HudData.abil(t, item) return HudData.abil_rows(t)[item] end

function HudData.abil_costs(t)
	local out = {}
	for item, r in pairs(HudData.abil_rows(t)) do out[item] = { ap = r.ap, order = r.order } end
	return out
end

local function checkAbil(t)
	for _, k in ipairs({ "row_ags", "head_ags" }) do
		local a = t.pieces.abil[k]
		for _, c in ipairs({ "action", "growth", "support", "weapons" }) do
			if type(a) ~= "table" or type(a[c]) ~= "number" then return false, "pieces abil." .. k end
		end
	end
	for _, n in ipairs(Abil.menu_names()) do
		for _, item in ipairs(Abil.DEFS[n].items or { Abil.item(n) }) do
			if not HudData.abil(t, item) then return false, "abil " .. item end
		end
	end
	return labelsOk(t, HudData.LABELS_H4)
end

local function sheetNamed(sh)
	return type(sh) == "table" and type(sh.mat) == "string" and tonumber(sh.tw) ~= nil and tonumber(sh.th) ~= nil
end

local function sheetSized(sh)
	return (tonumber(sh.scale) or 1) > 0 and tonumber(sh.tw) > 0 and tonumber(sh.th) > 0
		and (tonumber(sh.w) or 1) > 0 and (tonumber(sh.h) or 1) > 0
end

-- what sequence s lacks, or nil
local function seqLacks(t, s)
	local q = type(t.seqs) == "table" and t.seqs[s]
	if type(q) ~= "table" then return "sprites " .. s end
	for _, part in ipairs({ "sprites", "parts", "sgroups", "anims", "agroups" }) do
		if not has0(q[part]) then return part .. " " .. s end
	end
	if type(t.sheets[q.sheet]) ~= "table" then return "sheet " .. tostring(q.sheet) end
	return nil
end

function HudData.check_look(t, groups)
	if type(t) ~= "table" then return false, "not a table" end
	if t.v ~= HudData.VERSION then return false, "version " .. tostring(t.v) end
	local sh = type(t.sheets) == "table" and t.sheets.command
	if not sheetNamed(sh) or not sheetSized(sh) then return false, "sheet command" end
	local lacks = seqLacks(t, "command")
	if lacks then return false, lacks end
	local q = t.seqs.command
	if q.sheet ~= "command" then return false, "sheet " .. tostring(q.sheet) end
	for _, id in ipairs(groups) do
		if type(q.agroups[id]) ~= "table" then return false, "agroup " .. tostring(id) end
	end
	return true, nil
end

-- a world costume's portraits (gen/costume/<key>.lua: v, seqs, sheets): can `name` be drawn?
function HudData.check_face(t, name)
	if type(t) ~= "table" then return false, "not a table" end
	if t.v ~= HudData.VERSION then return false, "version " .. tostring(t.v) end
	if type(t.sheets) ~= "table" then return false, "sheets" end
	local lacks = seqLacks(t, name)
	if lacks then return false, lacks end
	local sh = t.sheets[t.seqs[name].sheet]
	if not sheetNamed(sh) or not sheetSized(sh) then return false, "sheet " .. name end
	return true, nil
end

function HudData.check(t, stage)
	local S = stage == 4 and "_H4" or stage == 2 and "_H2" or "_H1"
	local sheets, seqs, pieces, fieldsOf = HudData["REQUIRED" .. S], HudData["SEQS" .. S], HudData["PIECES" .. S],
		HudData["FIELDS" .. S]
	if type(t) ~= "table" then return false, "not a table" end
	if t.v ~= HudData.VERSION then return false, "version " .. tostring(t.v) end
	for _, kind in ipairs({ "sprite", "part", "sgroup", "anim", "agroup" }) do
		if not colsOk(t, kind) then return false, "cols " .. kind end
	end
	for _, s in ipairs(sheets) do
		if type(t.sheets) ~= "table" or not sheetNamed(t.sheets[s]) then return false, "sheet " .. s end
	end
	for _, s in ipairs(seqs) do
		local lacks = seqLacks(t, s)
		if lacks then return false, lacks end
	end
	for _, p in ipairs(pieces) do
		if type(t.pieces) ~= "table" or type(t.pieces[p]) ~= "table" then return false, "pieces " .. p end
	end
	-- every field cl_hud indexes (a stale build with v = 1 falls back instead of erroring in HUDPaint every frame)
	for p, fields in pairs(fieldsOf) do
		for k, n in pairs(fields) do
			local v = t.pieces[p][k]
			local ok
			if n == 0 then
				ok = type(v) == "number"
			else
				ok = type(v) == "table"
				for i = 1, n do ok = ok and type(v[i]) == "number" end
			end
			if not ok then return false, "pieces " .. p .. "." .. k end
		end
	end
	for _, s in ipairs(sheets) do
		if not sheetSized(t.sheets[s]) then return false, "sheet " .. s end
	end
	if stage == 2 or stage == 4 then
		local ok, why = checkMenu(t)
		if not ok then return ok, why end
		if stage == 4 then return checkAbil(t) end
		return labelsOk(t, HudData.LABELS_H2)
	end
	return true, nil
end

local function seqOf(t, seq)
	local q = type(t) == "table" and type(t.seqs) == "table" and t.seqs[seq]
	return type(q) == "table" and q or nil
end

local function at(arr, i)
	if type(arr) ~= "table" or type(i) ~= "number" or i < 0 then return nil end
	local r = arr[i]
	return type(r) == "table" and r or nil
end

function HudData.sprite(t, seq, id)
	local q = seqOf(t, seq)
	return q and at(q.sprites, id) or nil
end

-- memo of the static rows (the bake never changes once loaded): cache[t][kind][seq][id] = the array; weak per bake
local cache = setmetatable({}, { __mode = "k" })
local function memo(t, kind, seq, id)
	local a = cache[t]
	if not a then a = {}; cache[t] = a end
	local b = a[kind]
	if not b then b = {}; a[kind] = b end
	local c = b[seq]
	if not c then c = {}; b[seq] = c end
	return c, c[id]
end

-- the rows first .. first + count - 1 of arr (one sgroup / agroup); the same table on every call (do not edit it)
local function rows(t, kind, seq, id, groups, arr)
	local c, hit = memo(t, kind, seq, id)
	if hit ~= nil then return hit or nil end
	local g = at(groups, id)
	if not g then c[id] = false; return nil end
	local out = {}
	for i = g[1], g[1] + g[2] - 1 do
		local p = at(arr, i)
		if p then out[#out + 1] = p end
	end
	c[id] = out
	return out
end

function HudData.sgroup(t, seq, sg)
	local q = seqOf(t, seq)
	if not q or type(sg) ~= "number" then return nil end
	return rows(t, "sg", seq, sg, q.sgroups, q.parts)
end

function HudData.agroup(t, seq, ag)
	local q = seqOf(t, seq)
	return q and at(q.agroups, ag) or nil
end

function HudData.anims(t, seq, ag)
	local q = seqOf(t, seq)
	if not q or type(ag) ~= "number" then return nil end
	return rows(t, "ag", seq, ag, q.agroups, q.anims)
end

local A_SG, A_TY, A_SC0, A_SC1 = 2, 7, 19, 20 -- cols.anim
local LOW = 20 -- the letters stand this far below the middle at least (DATA: 30; the lights 0 and 4)
function HudData.split_prompt(t, seq, M, k)
	local q = seqOf(t, seq)
	if not q or at(q.agroups, M.push) then return false end
	local on, off = at(q.agroups, M.on), at(q.agroups, M.off)
	if not on or not off or off[2] ~= 2 then return false end
	local light, button = at(q.anims, off[1]), at(q.anims, off[1] + 1) -- what goes: the light and the button
	if not light or not button or light[A_SG] == button[A_SG] then return false end
	local rest, push, had = {}, {}, false
	for i = on[1], on[1] + on[2] - 1 do
		local a = at(q.anims, i)
		if not a then return false end
		if a[A_SG] == button[A_SG] then
			had = true
		elseif a[A_TY] >= LOW then
			local c = {}
			for j = 1, #a do c[j] = a[j] end
			c[A_SC0], c[A_SC1] = c[A_SC0] * k, c[A_SC1] * k
			push[#push + 1] = c
		else
			rest[#rest + 1] = a
		end
	end
	if not had or #push == 0 or #rest == 0 then return false end
	local function group(ag, like, list)
		local g = {}
		for j = 1, #like do g[j] = like[j] end
		g[1], g[2] = #q.anims + 1, #list
		for _, a in ipairs(list) do q.anims[#q.anims + 1] = a end
		q.agroups[ag] = g
	end
	group(M.push, on, push)
	group(M.on, on, rest)
	group(M.off, off, { light })
	return true
end

function HudData.piece(t, key)
	local p = type(t) == "table" and type(t.pieces) == "table" and t.pieces[key]
	return type(p) == "table" and p or nil
end

function HudData.anchor(t, key)
	local p = HudData.piece(t, key == "orb" and "hp" or key)
	if not p or type(p.x) ~= "number" or type(p.y) ~= "number" then return nil end
	return p.x, p.y
end

function HudData.sheet(t, seq)
	local q = seqOf(t, seq)
	local s = q and type(t.sheets) == "table" and t.sheets[q.sheet]
	return type(s) == "table" and s or nil
end

function HudData.has(t, seq, ags)
	for _, ag in ipairs(ags) do
		local rows, n = HudData.anims(t, seq, ag), 0
		for _, a in ipairs(rows or {}) do
			for _, p in ipairs(HudData.sgroup(t, seq, a[2]) or {}) do
				if not HudData.sprite(t, seq, p[5]) then return false, "ag " .. ag end
				n = n + 1
			end
		end
		if n == 0 then return false, "ag " .. ag end
	end
	return true, nil
end

return HudData
