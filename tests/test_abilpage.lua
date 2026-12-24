-- Tests for core/abilpage.lua (HUD H4 task 17): the page's cursor, popup, Keyblade list and what is drawn. Made-up rows.
local check = require("lib.check")
local Page = require("kh2sora.core.abilpage")
local fake = require("fixtures.hud_fake")
local Params = require("kh2sora.core.params")

local function row(name, cat, on, grey) return { name = name, cat = cat, on = on or false, grey = grey or false, cost = 2, label = { 0x2e }, desc = { 0x2f } } end
local function viewOf()
	local v = { used = 4, max = 10, rows = { row("a1", "action", true), row("a2", "action", false, true), row("a3", "action"), row("g1", "growth", true) }, kb = {} }
	for i = 1, 8 do v.rows[4 + i] = row("s" .. i, "support") end
	v.rows[13] = { cat = "weapons", on = true, fixed = true, label = "Keychain", desc = "x", set = "02" }
	for i = 1, 24 do v.kb[i] = { set = string.format("%02d", i), label = "K" .. i, desc = "d" .. i } end
	return v
end
local function go(p, v, ...) local o; for _, e in ipairs({ ... }) do o = Page.route(p, v, { [e] = true }) end; return o end

check.run("test_abilpage_move", function()
	local p, v = Page.new(), viewOf()
	local o = go(p, v, "down"); check.eq(p.cur, 2, "down"); check.eq(o.sound, "cursor", "sound")
	go(p, v, "up", "up"); check.eq(p.cur, 13, "wraps"); check.eq(p.top, 5, "nine rows seen"); go(p, v, "down"); check.eq(p.top, 1, "back")
	for _ = 1, 9 do go(p, v, "down") end
	check.eq(p.cur, 10, "tenth"); check.eq(p.top, 2, "scrolls by one")
	p.cur, p.top = 1, 1
	o = go(p, v, "next"); check.eq(p.cur, 4, "growth"); check.eq(o.sound, "page", "page sound"); go(p, v, "next"); check.eq(p.cur, 5, "support")
	go(p, v, "next", "next"); check.eq(p.cur, 1, "weapons, then round"); go(p, v, "prev"); check.eq(p.cur, 13, "back to the last group")
	go(p, v, "prev"); check.eq(p.cur, 5, "a group's first row")
end)

check.run("test_abilpage_popup", function()
	local p, v = Page.new(), viewOf()
	local o = go(p, v, "confirm"); check.eq(p.mode, "pop", "opens"); check.eq(p.pop, 1, "on: Don't Equip first"); check.eq(o.send, nil, "nothing yet")
	go(p, v, "down"); o = go(p, v, "confirm"); check.eq(o.send, nil, "Equip on an equipped one: nothing to do"); check.eq(p.mode, "list", "closed")
	go(p, v, "confirm"); o = go(p, v, "confirm"); check.eq(o.send.name, "a1", "its row"); check.eq(o.send.on, false, "off"); check.eq(o.sound, "decide", "sound")
	go(p, v, "confirm"); o = go(p, v, "cancel"); check.eq(p.mode, "list", "cancel closes the popup"); check.eq(o.close, false, "only that"); check.eq(o.sound, "cancel", "sound")
	check.eq(go(p, v, "cancel").close, true, "then the page")
	p.cur = 2; o = go(p, v, "confirm"); check.eq(o.sound, "error", "too dear"); check.eq(p.mode, "list", "no popup")
	p.cur = 3; o = go(p, v, "toggle"); check.eq(o.send.on, true, "Triangle: at once"); p.cur = 2; check.eq(go(p, v, "toggle").sound, "error", "too dear")
end)

check.run("test_abilpage_short", function() -- a press refused for want of AP says why in the help line, till he goes on
	local KH2Text = require("kh2sora.core.kh2text")
	local p, v = Page.new(), viewOf()
	local function help() return Page.nodes(p, v, fake, Params.campAbil.value).help.text end
	local want = table.concat(KH2Text.codes("This needs 9 Ability Points, 6 are free.\nSwitch another ability off first."), ",")
	v.rows[2].cost = 9
	for _, press in ipairs({ "confirm", "toggle" }) do
		p.cur = 2; Page.route(p, v, {}); check.eq(help(), v.rows[2].desc, "before the press")
		check.eq(Page.same(p, v, fake), false); check.eq(Page.same(p, v, fake), true)
		go(p, v, press); check.eq(table.concat(help(), ","), want, press); check.eq(Page.same(p, v, fake), false, "drawn anew")
		Page.route(p, v, {}); check.eq(table.concat(help(), ","), want, "it stays")
		go(p, v, "down"); check.eq(help(), v.rows[3].desc); go(p, v, "up"); check.eq(help(), v.rows[2].desc, "his own help again")
	end
	p.cur = 13; go(p, v, "toggle"); check.eq(help(), v.rows[13].desc, "the Keyblade's row: no matter of AP")
	check.eq(Page.short(3, 1):find("1 is free", 1, true) ~= nil, true); check.eq(Page.short(3, -4):find("0 are free", 1, true) ~= nil, true)
	local c = KH2Text.codes("Aa9 .,\n"); check.eq(table.concat(c, ","), "46,154,153,1,79,80,2"); check.eq(KH2Text.codes("\255")[1], 0x49)
end)

check.run("test_abilpage_apbar", function() -- EXE: the used AP solid, under it what the hovered row would make of it
	local p, v, C = Page.new(), viewOf(), Params.campAbil.value[1]
	local function bar() local o = {}; for _, k in ipairs(Page.nodes(p, v, fake, Params.campAbil.value).ap.kids) do o[#o + 1] = k.loop .. "=" .. k.wx end; return table.concat(o, " ") end
	check.eq(bar(), C.ap_down .. "=0.4 " .. C.ap_fill .. "=0.2", "on an equipped row: what comes back")
	p.cur = 3; check.eq(bar(), C.ap_up .. "=0.6 " .. C.ap_fill .. "=0.4", "off: what it would take")
	v.used = 9; check.eq(bar(), C.ap_up .. "=1 " .. C.ap_fill .. "=0.9", "never past the end"); v.used = 4
	p.mode, p.pop = "pop", 1; check.eq(bar(), C.ap_fill .. "=0.4", "popup on Don't Equip: no change"); p.pop = 2; check.eq(bar(), C.ap_up .. "=0.6 " .. C.ap_fill .. "=0.4", "on Equip")
	p.mode, p.cur = "list", 13; check.eq(bar(), C.ap_fill .. "=0.4", "the Keyblade's row"); p.mode = "kb"; check.eq(bar(), C.ap_fill .. "=0.4", "its list")
	p.mode, v.used = "list", 0; check.eq(bar(), "", "nothing used"); v.max = 0; p.cur = 1; check.eq(bar(), "", "AP max 0")
end)

check.run("test_abilpage_held_wait", function() -- a page that opens with a direction held
	local st = { wait = true }
	check.eq(Page.held(st, 1, 0.5), 0, "held"); check.eq(Page.held(st, -1, 0.5), 0, "turned round without letting go"); check.eq(Page.held(st, 0, 0.1), 0, "let go"); check.eq(Page.held(st, 1, 0.1), 1, "counts")
end)

check.run("test_abilpage_keyblades", function()
	local p, v = Page.new(), viewOf()
	p.cur = 13; local o = go(p, v, "toggle"); check.eq(o.send, nil, "fixed"); check.eq(o.sound, "error", "says so")
	go(p, v, "confirm"); check.eq(p.mode, "kb", "the list"); check.eq(p.kb, 2, "on the held one")
	o = go(p, v, "down", "confirm"); check.eq(o.kb, "03", "picked"); check.eq(p.mode, "list", "back")
	go(p, v, "confirm"); p.kb = 24; go(p, v, "down"); check.eq(p.kb, 1, "wraps"); check.eq(go(p, v, "cancel").close, false, "back to the abilities")
	v.kb_locked = true; go(p, v, "confirm"); o = go(p, v, "confirm"); check.eq(o.kb, nil, "locked by the server"); check.eq(o.sound, "error", "says so")
	v.kb = {}; go(p, v, "cancel"); check.eq(go(p, v, "confirm").sound, "error", "no list")
end)

check.run("test_abilpage_rows_change", function() -- rows vanish while it is open (a feature goes off)
	local p, v = Page.new(), viewOf()
	p.cur = 13; go(p, v, "confirm"); v.rows = { v.rows[1] }; Page.fix(p, v); check.eq(p.cur, 1, "cursor on a row"); check.eq(p.mode, "list", "its list is gone"); check.eq(p.top, 1, "top")
	v.rows = {}; Page.fix(p, v); check.eq(go(p, v, "confirm").sound, "error", "empty"); check.eq(go(p, v, "down").sound, nil, "no move"); Page.nodes(p, v, fake, Params.campAbil.value)
end)

check.run("test_abilpage_mouse", function()
	local p, v = Page.new(), viewOf()
	Page.route(p, v, { hover = 3 }); check.eq(p.cur, 3, "points at it"); local o = Page.route(p, v, { hover = 3, confirm = true }); check.eq(p.mode, "pop", "click")
	o = Page.route(p, v, { hover = 1, confirm = true }); check.eq(p.pop, 1, "popup row"); check.eq(o.send, nil, "off already")
	o = Page.route(p, v, { hover = 99 }); check.eq(p.cur, 3, "nothing there"); check.eq(Page.route(p, v, { wheel = -2 }).sound, "cursor", "wheel"); check.eq(p.cur, 5, "two down")
end)

check.run("test_abilpage_repeat", function() -- held: after 18 frames, every 6 (60 Hz)
	local r, n = {}, 0
	for _ = 1, 37 do if Page.held(r, 1, 1 / 60) ~= 0 then n = n + 1 end end
	check.eq(n, 5, "frame 1, 19, 25, 31, 37"); check.eq(Page.held(r, 0, 1), 0, "let go"); check.eq(Page.held(r, -1, 1 / 60), -1, "at once")
end)

check.run("test_abilpage_nodes", function()
	local p, v = Page.new(), viewOf()
	local C = Params.campAbil.value
	local n, G = Page.nodes(p, v, fake, C), C
	C = C[1]
	local rows, heads, cursor = 0, 0, 0
	local win = n.window
	for _, k in ipairs(win.kids) do
		if k.hit then rows = rows + 1 elseif k.hidden then cursor = k.y / C.row_step + 1 else heads = heads + 1 end
	end
	check.eq(rows, 9, "nine rows"); check.eq(heads, 3, "a header per group seen"); check.eq(cursor, 1, "on the first")
	check.eq(win.kids[1].kids[1].loop, C.name_on, "equipped: white"); check.eq(win.kids[3].kids[1].loop, C.name_off, "not: grey")
	check.eq(win.kids[4].kids[1].tint ~= nil, true, "off but affordable: lighter"); check.eq(win.kids[3].kids[1].tint, nil, "too dear: KH2's dark grey")
	check.eq(n.ap.text, "4/10", "AP"); check.eq(n.help.text, v.rows[1].desc, "help of the hovered row")
	check.eq(n.popup, nil, "no popup"); go(p, v, "confirm"); n = Page.nodes(p, v, fake, G)
	check.eq(#n.popup.kids, 3, "title + two rows"); check.eq(n.help.text, fake.labels.abil_help_dont_equip.codes, "its help")
	go(p, v, "cancel"); p.cur = 13; go(p, v, "confirm"); n = Page.nodes(p, v, fake, G)
	check.eq(n.window.kids[1].kids[1].text, "K1", "the Keyblades"); check.eq(n.help.text, "d2", "their help")
end)
