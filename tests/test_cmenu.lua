-- Tests for core/cmenu.lua (HUD H2 task 10): KH2's command menu as pure state.
local check = require("lib.check")
local CMenu = require("kh2sora.core.cmenu")
local Params = require("kh2sora.core.params")

check.run("test_cmenu_top_rows", function()
	local r = CMenu.rows(CMenu.new(), { form = 0, drive_on = true, drive_rows = {} })
	check.eq(r[1].id .. r[2].id .. r[3].id .. r[4].id, "attackmagicitemsdrive", "order")
	check.eq(#r, 4, "4 rows")
	check.eq(r[1].state, 0, "attack usable"); check.eq(r[4].state, 0, "drive usable")
	check.eq(r[2].state, 5, "magic grey"); check.eq(r[3].state, 5, "items grey")
	check.eq(r[1].icon, 37, "attack icon"); check.eq(r[4].icon, 44, "drive icon")
end)
check.run("test_cmenu_rows_reused", function() -- drawn every frame: no new tables
	local m = CMenu.new(); local st = { form = 0, drive_on = true, drive_rows = { { id = "valor", grey = false } } }
	local a, a1 = CMenu.rows(m, st), CMenu.rows(m, st)[4]
	st.form = 1
	local b = CMenu.rows(m, st)
	check.eq(a == b and a1 == b[4], true, "same tables"); check.eq(b[4].id, "revert", "new content")
	check.eq(CMenu.page_rows(m, st) == CMenu.page_rows(m, st), true, "page rows too")
	st.drive_rows = {}
	check.eq(#CMenu.page_rows(m, st), 0, "shrinks")
end)
check.run("test_cmenu_revert_in_form", function()
	local m = CMenu.new(); local st = { form = 1, drive_on = true, drive_rows = {} }
	check.eq(CMenu.rows(m, st)[4].id, "revert", "label"); CMenu.move(m, 3, st)
	check.eq(CMenu.confirm(m, st).kind, "revert", "no page"); check.eq(m.cur, 4, "refused so far: the cursor stays")
	CMenu.picked(m); check.eq(m.page, "top", "top"); check.eq(m.cur, 1, "cursor back on Attack")
end)
check.run("test_cmenu_drive_page", function()
	local m = CMenu.new(); local st = { form = 0, drive_on = true, drive_rows = { { id = "valor", grey = false } } }
	CMenu.move(m, -1, st); check.eq(m.cur, 4, "wrap up to Drive")
	check.eq(CMenu.confirm(m, st).kind, "open", "open"); check.eq(m.page, "drive", "page")
	local a = CMenu.confirm(m, st); check.eq(a.kind, "drive", "drive"); check.eq(a.form, "valor", "valor")
	check.eq(m.page, "drive", "M5: open until the pick went through"); CMenu.picked(m)
	check.eq(m.page, "top", "closed by the pick"); check.eq(m.cur, 1, "the next press attacks, it does not Revert")
end)
check.run("test_cmenu_page_moves", function()
	local m = CMenu.new()
	local st = { form = 0, drive_on = true, drive_rows = { { id = "valor" }, { id = "master", grey = true, why = "bars" } } }
	m.cur = 4; CMenu.confirm(m, st)
	CMenu.move(m, 1, st); check.eq(m.sub, 2, "sub moves"); check.eq(m.cur, 4, "top cursor stays")
	CMenu.move(m, 1, st); check.eq(m.sub, 1, "wraps")
	CMenu.move(m, -1, st); check.eq(CMenu.confirm(m, st).why, "bars", "2nd row"); check.eq(m.page, "drive", "stays open")
	st.drive_rows = { { id = "valor" } } -- master switched off while open
	check.eq(CMenu.confirm(m, st).form, "valor", "cursor clamped")
	m.cur = 4; CMenu.confirm(m, st); check.eq(m.sub, 1, "opens on the first row")
end)
check.run("test_cmenu_grey", function()
	local m = CMenu.new(); local st = { form = 0, drive_on = true, drive_rows = { { id = "valor", grey = true, why = "bars" } } }
	CMenu.move(m, 1, st); local a = CMenu.confirm(m, st); check.eq(a.kind .. a.why, "errorgrey", "magic"); check.eq(a.id, "magic", "which")
	CMenu.move(m, 2, st); CMenu.confirm(m, st); a = CMenu.confirm(m, st); check.eq(a.kind .. a.why, "errorbars", "valor grey")
	check.eq(CMenu.page_rows(m, st)[1].state, 5, "valor drawn grey"); check.eq(m.page, "drive", "a refused row leaves the page open")
end)
check.run("test_cmenu_no_dead_time", function() -- EXE set no timer: every press reaches the game
	local m = CMenu.new(); local st = { form = 0, drive_on = true, drive_rows = {} }
	for i = 1, 12 do check.eq(CMenu.confirm(m, st).kind, "attack", "press " .. i) end
end)
check.run("test_cmenu_wrap", function()
	local m = CMenu.new(); local st = { form = 0, drive_on = true, drive_rows = {} }
	CMenu.move(m, 10, st); check.eq(m.cur, 3, "10 down from 1 over 4 rows")
	CMenu.move(m, -10, st); check.eq(m.cur, 1, "and back")
end)
check.run("test_cmenu_back", function()
	local m = CMenu.new(); check.eq(CMenu.back(m), false, "top")
	m.page, m.cur = "drive", 4; check.eq(CMenu.back(m), true, "closes"); check.eq(m.page, "top", "top again")
	check.eq(m.cur, 1, "the cursor is on Attack (EXE)")
	m.cur = 3; CMenu.back(m); check.eq(m.cur, 3, "nothing to close: it stays")
end)
check.run("test_cmenu_close_on_reset", function()
	local m = CMenu.new(); m.page, m.cur, m.sub = "drive", 4, 2; check.eq(CMenu.reset(m), true, "was open")
	check.eq(m.page, "top", "closed"); check.eq(m.cur, 1, "the same close: Attack"); check.eq(CMenu.reset(m), false, "nothing to close")
end)
check.run("test_cmenu_go_drive", function() -- M4: kh2sora_drive_menu's way in, from any row
	local m = CMenu.new(); local st = { form = 0, drive_on = true, drive_rows = { { id = "valor" } } }
	m.cur = 2; check.eq(CMenu.go_drive(m, st).kind, "open", "opens"); check.eq(m.page, "drive", "page"); check.eq(m.cur, 4, "its row")
	m = CMenu.new(); st.form = 1
	check.eq(CMenu.go_drive(m, st).kind, "row", "in a form: no page"); check.eq(m.cur, 4, "the cursor on Revert"); check.eq(m.page, "top", "top")
	m = CMenu.new(); st.form, st.drive_on = 0, false
	check.eq(CMenu.go_drive(m, st).why, "grey", "feature off"); check.eq(m.cur, 1, "the cursor stays")
end)
check.run("test_cmenu_drive_off", function()
	local m = CMenu.new(); local st = { form = 0, drive_on = false, drive_rows = {} }
	check.eq(CMenu.rows(m, st)[4].state, 5, "grey"); m.cur = 4; check.eq(CMenu.confirm(m, st).why, "grey", "refused")
	st.drive_on = true
	check.eq(CMenu.confirm(m, st).why, "norow", "no form on this server: no empty page"); check.eq(m.page, "top", "closed")
end)
check.run("test_cmenu_params", function()
	for _, k in ipairs({ "cmenuIcons", "cmenuForms", "cmenuFont" }) do
		check.eq(Params[k].src:match("^EXE") ~= nil or Params[k].src:match("^DATA") ~= nil or Params[k].src:match("^GUESS") ~= nil, true, k)
	end
end)
check.run("test_cmenu_anti_revert_grey", function() -- anti task 4: KH2 greys Revert in Anti while in battle (EXE)
	local m = CMenu.new(); m.cur = 4
	local st = { form = 6, drive_on = true, drive_rows = { { id = "revert", grey = true, why = "anti" } } }
	check.eq(CMenu.rows(m, st)[4].state, 5, "grey"); local a = CMenu.confirm(m, st); check.eq(a.kind, "error"); check.eq(a.why, "anti")
	st.drive_rows = { { id = "revert", grey = false } }
	check.eq(CMenu.rows(m, st)[4].state, 0, "battle over"); check.eq(CMenu.confirm(m, st).kind, "revert")
	st.form, st.drive_rows = 0, { { id = "valor", grey = true, why = "bars" } }
	check.eq(CMenu.rows(m, st)[4].state, 1, "base: no form can be used: dim (D-HUD-65)"); check.eq(CMenu.confirm(m, st).kind, "open")
end)

-- items plan task 5: the Items page
local function ist(o)
	local s = { form = 0, drive_on = true, drive_rows = { { id = "valor" } }, items_rows = {
		{ id = 1, item = 1, label = "Potion", state = 0 }, { id = 3, item = 3, label = "Ether", state = 5, why = "nomp" } } }
	for k, v in pairs(o or {}) do s[k] = v end
	return s
end
check.run("test_cmenu_items", function()
	local m, st = CMenu.new(), ist()
	check.eq(CMenu.rows(m, st)[3].state, 0); m.cur = 3
	local a = CMenu.confirm(m, st); check.eq(a.kind, "open"); check.eq(a.id, "items"); check.eq(m.page, "items")
	local r = CMenu.page_rows(m, st); check.eq(#r, 2); check.eq(r[1].label, "Potion"); check.eq(r[2].state, 5)
	a = CMenu.confirm(m, st); check.eq(a.kind, "item"); check.eq(a.slot, 1); check.eq(m.page, "items", "open until picked")
	CMenu.move(m, 1, st); a = CMenu.confirm(m, st); check.eq(a.kind, "error"); check.eq(a.why, "nomp")
	CMenu.move(m, 1, st); check.eq(m.sub, 1, "wraps")
	check.eq(CMenu.back(m), true); check.eq(m.page, "top"); check.eq(m.cur, 1)
	m.cur = 4; CMenu.confirm(m, st); check.eq(m.page, "drive"); check.eq(CMenu.page_rows(m, st)[1].label, nil, "pool rows reused clean")
end)
check.run("test_cmenu_items_grey", function()
	local m = CMenu.new(); m.cur = 3
	local a = CMenu.confirm(m, { form = 0 }); check.eq(a.kind, "error"); check.eq(a.why, "grey", "feature off = main")
	a = CMenu.confirm(m, ist({ items_why = "empty" })); check.eq(a.why, "empty"); check.eq(m.page, "top")
	a = CMenu.confirm(m, ist({ items_why = "anti" })); check.eq(a.why, "anti")
	check.eq(CMenu.rows(m, ist({ form = 1 }))[3].state, 0, "items work in a form (not in Anti)")
	local s1 = ist({ items_dim = true }); check.eq(CMenu.rows(m, s1)[3].state, 1, "every row greyed")
	a = CMenu.confirm(m, s1); check.eq(a.kind, "open", "state 1 is confirmed (EXE)")
	s1.items_rows[1].state, s1.items_rows[1].why = 6, "empty"; a = CMenu.confirm(m, s1); check.eq(a.kind, "error"); check.eq(a.why, "empty", "a used-up row")
	CMenu.back(m); m.cur = 3
	a = CMenu.confirm(m, ist({ items_rows = {} })); check.eq(a.why, "norow")
end)

-- magic task 9: the Magic page
local function magic(o)
	local s = { form = 0, drive_on = true, drive_rows = { { id = "valor" } }, magic_rows = { { id = "fire", state = 0 }, { id = "blizzard", state = 2 },
		{ id = "thunder", state = 5, why = "charge" }, { id = "cure", state = 0 } } }
	for k, v in pairs(o or {}) do s[k] = v end
	return s
end
check.run("test_cmenu_magic_row", function()
	check.eq(CMenu.rows(CMenu.new(), magic())[2].state, 0, "usable"); check.eq(CMenu.rows(CMenu.new(), magic({ form = 1 }))[2].state, 5, "grey in a form")
	check.eq(CMenu.rows(CMenu.new(), { form = 0, drive_rows = {} })[2].state, 5, "feature off")
	check.eq(CMenu.rows(CMenu.new(), magic({ magic_charge = true }))[2].why, "charge", "grey while MP Charge runs")
	local m = CMenu.new(); m.cur = 2
	local a = CMenu.confirm(m, magic({ magic_rows = {} })); check.eq(a.kind .. a.why, "errornorow", "no spell at all")
end)
check.run("test_cmenu_magic_page", function()
	local m, st = CMenu.new(), magic()
	m.cur = 2
	local a = CMenu.confirm(m, st); check.eq(a.kind .. a.id, "openmagic", "opens"); check.eq(m.page, "magic", "page")
	local r = CMenu.page_rows(m, st)
	check.eq(#r, 4, "rows"); check.eq(r[2].id .. r[2].state .. r[3].state, "blizzard25", "states")
	a = CMenu.confirm(m, st); check.eq(a.kind .. a.spell, "magicfire", "fire"); check.eq(m.page, "magic", "open until picked")
	CMenu.move(m, 1, st); check.eq(CMenu.confirm(m, st).spell, "blizzard", "state 2 can be cast")
	CMenu.move(m, 1, st); a = CMenu.confirm(m, st); check.eq(a.kind .. a.why, "errorcharge", "MP Charge")
	CMenu.move(m, 2, st); check.eq(m.sub, 1, "wraps over its own rows"); check.eq(m.cur, 2, "top cursor stays")
	CMenu.picked(m); check.eq(m.page .. m.cur, "top1", "closed, on Attack")
	m.cur = 4; CMenu.confirm(m, st); check.eq(CMenu.page_rows(m, st)[1].id, "valor", "the Drive page is its own"); check.eq(#CMenu.page_rows(m, st), 1, "1")
	CMenu.back(m); check.eq(m.page, "top", "back")
end)

-- limit task 11: in Limit Form the Magic row is KH2's "Limit" (cmd 707) with the four commands; Revert stays the Drive row
local function lst(t)
	local rows = { { id = "sonic_rave", mp = 60 }, { id = "ars_arcanum", mp = 75, below = true }, { id = "strike_raid", grey = true, why = "charge" },
		{ id = "ragnarok", mp = 80 }, { id = "revert", grey = false } }
	local s = { form = 3, drive_on = true, drive_rows = rows, limit = true }
	for k, v in pairs(t or {}) do s[k] = v end
	return s
end
check.run("test_cmenu_limit_page", function()
	local m, st = CMenu.new(), lst()
	local r = CMenu.rows(m, st); check.eq(r[2].id .. r[2].state .. r[4].id .. r[4].state, "limit0revert0")
	check.eq(r[2].label, "Limit", "cmd 707 MessageId 0xCF0B, not the form's name"); check.eq(CMenu.rows(m, lst({ limit = false, form = 1 }))[2].label, nil); r = CMenu.rows(m, st)
	check.eq(r[2].icon, 40, "cmd 707 icon 7"); check.eq(CMenu.rows(CMenu.new(), lst({ limit = false, form = 1 }))[2].icon, 41)
	m.cur = 2; local a = CMenu.confirm(m, st); check.eq(a.kind .. a.id, "openlimit"); check.eq(m.page, "limit")
	local p = CMenu.page_rows(m, st); check.eq(#p, 4, "no Revert on it"); check.eq(p[1].state .. p[2].state .. p[3].state, "025")
	a = CMenu.confirm(m, st); check.eq(a.kind .. a.cmd, "limitsonic_rave"); CMenu.move(m, 1, st)
	a = CMenu.confirm(m, st); check.eq(a.kind .. a.cmd, "limitars_arcanum", "below cost: KH2 starts it"); CMenu.move(m, 1, st)
	check.eq(CMenu.confirm(m, st).why, "charge"); CMenu.move(m, 2, st); check.eq(m.sub, 1, "wraps over four")
	CMenu.picked(m); check.eq(m.page .. m.cur, "top1")
	m.cur = 4; check.eq(CMenu.confirm(m, st).kind, "revert")
end)
-- KH2's row state 1 (EXE: nothing usable inside) is grey. FOOTAGE (Limit Form, 61.0 .. 64.2 s): from the moment a Limit starts to its end, and in the air
check.run("test_cmenu_limit_grey", function()
	local m = CMenu.new()
	local function s(why, o) local r = lst(o); for _, e in ipairs(r.drive_rows) do if e.id ~= "revert" then e.grey, e.why = why ~= nil, why end end return CMenu.rows(m, r)[2].state end
	check.eq(s(nil), 0); check.eq(s("limit"), 1, "shots of the last one still fly"); check.eq(s("air"), 1); check.eq(s("nodata"), 1)
	check.eq(s("busy"), 0, "a swing: white (FOOTAGE)"); check.eq(s("busy", { limit_runs = true }), 1, "a Limit runs")
	check.eq(s("limit", { mp_charge = true }), 5)
	local r = lst(); r.drive_rows[1].grey, r.drive_rows[1].why = true, "air"; check.eq(CMenu.rows(m, r)[2].state, 0, "one of them is left")
end)

check.run("test_cmenu_limit_key", function() -- the Drive key opens the Limit list (project decision 2)
	local m, st = CMenu.new(), lst()
	check.eq(CMenu.go_drive(m, st).id, "limit"); check.eq(m.page .. m.cur, "limit2")
	m = CMenu.new(); st = lst({ mp_charge = true }); local a = CMenu.go_drive(m, st)
	check.eq(a.kind .. a.why, "errorcharge"); check.eq(m.page .. m.cur, "top1"); check.eq(CMenu.rows(m, st)[2].state, 5, "MP Charge greys the row")
	m = CMenu.new(); check.eq(CMenu.go_drive(m, lst({ limit = false, form = 1 })).kind, "row", "other forms as before")
end)
check.run("test_cmenu_limit_form_pick", function() -- user 2026-12-16: the Drive page's Limit Form was taken for the top row "Limit" (norow)
	local rows = {}
	for i, k in ipairs({ "valor", "wisdom", "limit", "master", "final" }) do rows[i] = { id = k } end
	local st = { form = 0, drive_on = true, drive_rows = rows, limit = false, magic_rows = { { id = "fire" } } }
	for i, e in ipairs(rows) do
		local m = CMenu.new(); m.cur = 4; check.eq(CMenu.confirm(m, st).kind, "open"); m.sub = i
		local a = CMenu.confirm(m, st); check.eq(a.kind .. tostring(a.form), "drive" .. e.id)
	end
	rows[3].grey, rows[3].why = true, "bars"
	local m = CMenu.new(); m.cur = 4; CMenu.confirm(m, st); m.sub = 3
	local a = CMenu.confirm(m, st); check.eq(a.kind .. a.why, "errorbars")
end)
check.run("test_cmenu_limit_grey_revert", function() -- (Anti's: the Revert row's own grey, wherever it stands)
	local st = lst(); st.drive_rows[5] = { id = "revert", grey = true, why = "anti" }
	local r = CMenu.rows(CMenu.new(), st)[4]; check.eq(r.state, 5); check.eq(r.why, "anti")
	local m = CMenu.new(); m.cur = 4; check.eq(CMenu.confirm(m, st).why, "anti")
	check.eq(CMenu.rows(m, { form = 0, drive_on = true, drive_rows = { { id = "valor", grey = true, why = "bars" } } })[4].state, 1)
end)

-- plan 3 Task 5: a boss's command_override_top (core/bosscmd.lua): the four rows are his commands (st.boss_top = ids,
-- st.boss_names = their texts); a confirm = { kind = "bosscmd", cmd, slot = the row }; without it the rows come back
check.run("test_cmenu_boss_override", function()
	local m = CMenu.new()
	local st = { form = 0, drive_on = true, drive_rows = {}, boss_top = { 104, 104, 672, 104 }, boss_names = { "?", "?", "The End", "?" } }
	local r = CMenu.rows(m, st)
	check.eq(#r, 4)
	check.eq(r[3].id .. ":" .. r[3].cmd .. ":" .. r[3].label .. ":" .. r[3].state, "bosscmd:672:The End:0")
	check.eq(r[1].label, "?")
	CMenu.move(m, 2, st)
	local a = CMenu.confirm(m, st)
	check.eq(a.kind .. ":" .. a.cmd .. ":" .. a.slot, "bosscmd:672:3")
	CMenu.move(m, -2, st)
	a = CMenu.confirm(m, st)
	check.eq(a.kind .. ":" .. a.cmd .. ":" .. a.slot, "bosscmd:104:1", "a '?' row sends too (the server decides)")
	st.boss_top, st.boss_names = nil, nil
	check.eq(CMenu.rows(m, st)[1].id, "attack", "the override over: Attack again")
	check.eq(CMenu.rows(m, st)[1].label, nil)
end)
check.run("test_cmenu_boss_override_closes_page", function()
	local m = CMenu.new()
	local st = { form = 0, drive_on = true, drive_rows = { { id = "valor" } } }
	CMenu.move(m, 3, st); CMenu.confirm(m, st)
	check.eq(m.page, "drive")
	st.boss_top, st.boss_names = { 104, 672, 104, 104 }, { "?", "The End", "?", "?" }
	CMenu.rows(m, st)
	check.eq(m.page, "top", "GUESS: an override shows the top page (KH2 overrides the top rows)")
end)

-- D-HUD-65: "Drive" is dim when no form in it can be used (EXE: every command of the page in state 4 or more -> 1), and from the moment
-- a fight is decided no form and no Limit can (EXE: the commands without flag 0x20), whoever won (PUBLIC DP 350.0, DC 91.3, 232.3, 275.1, 380.5, 521.4 s)
check.run("test_cmenu_drive_dim", function()
	local function row(o) local s = { form = 0, drive_on = true } for k, v in pairs(o) do s[k] = v end return CMenu.rows(CMenu.new(), s)[4] end
	local low = { { id = "valor", grey = true, why = "bars" }, { id = "master", grey = true, why = "bars" } }
	check.eq(row({ drive_rows = low }).state, 1, "the gauge is too low for every form (PUBLIC SN 82 s, gauge 1)")
	check.eq(row({ drive_rows = { low[1], { id = "limit" } } }).state, 0, "one will do")
	check.eq(row({ drive_rows = { { id = "valor", why = "busy" } } }).state, 0, "a motion that takes no command does not grey it")
	check.eq(row({ drive_rows = { { id = "valor" } }, over = true }).state, 1, "the fight is decided")
	local r = row({ form = 1, drive_rows = { { id = "revert" } }, over = true })
	check.eq(r.id .. r.state, "revert0", "Revert has the flag")
	local m, s = CMenu.new(), { form = 0, drive_on = true, drive_rows = low }
	CMenu.move(m, 3, s); check.eq(CMenu.confirm(m, s).kind, "open", "dim, not grey: the page still opens (state 1 < 4)")
end)

check.run("test_cmenu_limit_dim_when_decided", function() -- PUBLIC DC 521.4 s: "Limit" dim, Items and Revert white
	local rows = { { id = "sonic_rave", mp = 60 }, { id = "revert" } }
	local r = CMenu.rows(CMenu.new(), { form = 3, drive_on = true, limit = true, drive_rows = rows, over = true, items_rows = { { id = 1 } } })
	check.eq(r[2].id .. r[2].state .. r[3].state .. r[4].id .. r[4].state, "limit10revert0")
end)

check.run("test_cmenu_boss_rows_look", function() -- PUBLIC DP 294 s: the "?" (command 104, EXE: always 5) grey, his real command white, no icon
	local st = { form = 0, drive_on = true, drive_rows = {}, boss_top = { 104, 672, 104, 104 }, boss_names = { "?", "The End", "?", "?" } }
	local r = CMenu.rows(CMenu.new(), st)
	check.eq(r[1].state .. "," .. r[2].state .. "," .. r[3].state .. "," .. r[4].state, "5,0,5,5")
	for i = 1, 4 do check.eq(r[i].icon, nil) end
end)

-- org4 B3: a command in Attack's own row (KH2's command_override slot 0): st.boss_attack = { cmd, count, name }; its confirm says slot 5 (core/bosscmd.lua ATTACK)
check.run("test_cmenu_attack_row_taken", function()
	local m = CMenu.new()
	local st = { form = 0, drive_on = true, drive_rows = { { id = "valor" } }, magic_rows = { { id = "fire" } }, boss_attack = { 647, 9, "Jump" } }
	local r = CMenu.rows(m, st)
	check.eq(r[1].id .. ":" .. r[1].cmd .. ":" .. r[1].label .. ":" .. r[1].state .. ":" .. r[1].count, "bosscmd:647:Jump:0:9")
	check.eq(r[1].icon, nil, "DATA 03system cmd: no icon"); check.eq(r[1].cursor, true)
	check.eq(r[2].id .. r[3].id .. r[4].id, "magicitemsdrive", "the others are his own")
	local a = CMenu.confirm(m, st); check.eq(a.kind .. ":" .. a.cmd .. ":" .. a.slot, "bosscmd:647:5")
	st.boss_attack[2] = 1; check.eq(CMenu.rows(m, st)[1].count, nil, "one: no number (FOOTAGE)")
	CMenu.move(m, 1, st); check.eq(CMenu.confirm(m, st).kind, "open", "Magic opens as ever")
	check.eq(m.page, "magic"); CMenu.rows(m, st); check.eq(m.page, "magic", "and stays open"); CMenu.back(m)
	st.boss_top, st.boss_names = { 104, 672, 104, 104 }, { "?", "The End", "?", "?" }; check.eq(CMenu.rows(m, st)[1].cmd, 104, "all four taken: his")
	st.boss_top, st.boss_attack = nil, nil; r = CMenu.rows(m, st)[1]
	check.eq(r.id, "attack"); check.eq(r.label, nil); check.eq(r.count, nil); check.eq(r.cursor, nil); check.eq(r.icon ~= nil, true); check.eq(CMenu.confirm(m, st).kind, "attack")
end)

-- the join of org4 and the second page (GUESS on that page: the override is of Attack's place, which both pages have)
check.run("test_cmenu_attack_row_taken_on_the_second_page", function()
	local m = CMenu.new()
	local st = { form = 0, drive_on = true, drive_rows = { { id = "valor" } }, trin_rows = { { id = "trinity", label = "Trinity", state = 0 } }, boss_attack = { 647, 9, "Jump" } }
	CMenu.turn(m, st)
	local r = CMenu.rows(m, st)
	check.eq(r[1].id .. r[1].label .. r[1].count, "bosscmdJump9"); check.eq(r[1].icon, nil); check.eq(r[1].cursor, true); check.eq(r[4].id, "limits")
	local a = CMenu.confirm(m, st); check.eq(a.kind .. ":" .. a.cmd .. ":" .. a.slot, "bosscmd:647:5")
	st.boss_attack = nil; r = CMenu.rows(m, st)[1]
	check.eq(r.id, "attack"); check.eq(r.label, nil); check.eq(r.count, nil); check.eq(r.cursor, nil); check.eq(r.icon ~= nil, true); check.eq(CMenu.confirm(m, st).kind, "attack")
end)
