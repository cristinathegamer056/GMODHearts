-- KH2's second page of the command menu (Trinity plan T5): Attack / empty / Gestures in Party's place / Limit. core/cmenu.lua, core/cmenuinput.lua, core/trinmenu.lua.
-- The gestures' own page: tests/test_gesture_menu.lua ; the glue: tests/test_cl_trinmenu.lua, tests/test_cl_cmenu.lua
local check = require("lib.check")
local CMenu, In, TM = require("kh2sora.core.cmenu"), require("kh2sora.core.cmenuinput"), require("kh2sora.core.trinmenu")

local LEFT, RIGHT, DOWN, UP, OK, LIMIT, GEST = { left = true }, { right = true }, { down = true }, { up = true }, { confirm = true }, { key_limit = true }, { key_gest = true }
local function gest(state) return { { id = "Greetings", label = "Greetings", state = state == 5 and 1 or 0, why = state == 5 and "duel" or nil, rows = { { id = "wave", label = "Wave", state = state or 0, why = state == 5 and "duel" or nil } } } } end
local function st(o)
	local s = { form = 0, drive_on = true, drive_rows = { { id = "valor" } }, gest_rows = gest() }
	s.trin_rows, s.trin_why = TM.fill(TM.new(), nil, false)
	for k, v in pairs(o or {}) do if v == "none" then s[k] = nil else s[k] = v end end
	return s
end
local function trin(why, below) local r, w = TM.fill(TM.new(), why, below) return { trin_rows = r or "none", trin_why = w } end
local function show(m, s) local o = {} for i, r in ipairs(CMenu.rows(m, s)) do o[i] = (r.label or r.id) .. r.state end return table.concat(o, " ") end
local FIRST = "attack0 magic5 items5 drive0"

check.run("D-pad Left turns to it and back, the cursor stays on its row, KH2's own sound; never a swing", function()
	for cur = 1, 4 do
		local m, s = CMenu.new(), st(); m.cur = cur
		check.eq(show(m, s), FIRST)
		local o = In.route(m, s, LEFT)
		check.eq(show(m, s), "attack0 ?5 Gestures0 Limit0"); check.eq(m.page .. m.cur, "top" .. cur); check.eq(o.sound, "page"); check.eq(o.log, "CMENU turn page=2"); check.eq(o.attack, false)
		o = In.route(m, s, LEFT); check.eq(show(m, s), FIRST); check.eq(m.page .. m.cur, "top" .. cur); check.eq(o.sound, "page"); check.eq(o.log, "CMENU turn page=1")
	end
end)

check.run("Attack is there too; up from it is Limit; the empty row is grey without a picture and an error; Cross stays the jump", function()
	local m, s = CMenu.new(), st(); In.route(m, s, LEFT)
	check.eq(In.route(m, s, { attack_key = true }).attack, true); check.eq(m.second, true, "it stays")
	In.route(m, s, UP); check.eq(m.cur, 4); In.route(m, s, DOWN); In.route(m, s, DOWN); check.eq(m.cur, 2)
	local r = CMenu.rows(m, s); check.eq(r[2].icon, nil); check.eq(r[1].icon ~= nil and r[3].icon ~= nil and r[4].icon ~= nil, true)
	local o = In.route(m, s, OK); check.eq(o.sound, "error"); check.eq(o.action.why, "empty"); check.eq(In.route(m, s, RIGHT).action, nil)
	o = In.route(m, s, { cancel = true, jump_key = true }); check.eq(o.jump_eaten, false); check.eq(m.second, true)
end)

check.run("Gestures opens the gestures' page, by confirm, the left mouse button and Right; Left goes one step back each time", function()
	for _, ev in ipairs({ OK, { attack_key = true }, { key_confirm = true }, RIGHT }) do
		local m, s = CMenu.new(), st(); In.route(m, s, LEFT); m.cur = 3
		local o = In.route(m, s, ev); check.eq(m.page, "gestures"); check.eq(o.sound, "submenu"); check.eq(o.attack, false)
		In.route(m, s, OK); check.eq(m.page, "gestgroup")
		In.route(m, s, LEFT); check.eq(m.page, "gestures")
		o = In.route(m, s, LEFT); check.eq(m.page .. m.cur, "top3", "on its row (EXE)"); check.eq(m.second, true); check.eq(o.sound, "cancel")
		In.route(m, s, LEFT); check.eq(show(m, s), FIRST)
	end
end)

check.run("the cancel button and Space close to Attack, on the second page; the jump is eaten", function()
	for _, ev in ipairs({ { cancel = true }, { jump_key = true }, { key_back = true } }) do
		local m, s = CMenu.new(), st(); In.route(m, s, LEFT); m.cur = 4; In.route(m, s, OK); check.eq(m.page, "limits")
		local o = In.route(m, s, ev); check.eq(m.page .. m.cur, "top1"); check.eq(m.second, true); check.eq(o.jump_eaten, not ev.key_back)
	end
end)

check.run("Limit opens a list of one row, Trinity; a pick is its own action and leaves the second page there, the cursor on Attack (FOOTAGE)", function()
	local m, s = CMenu.new(), st(); In.route(m, s, LEFT); m.cur = 4
	local o = In.route(m, s, OK); check.eq(o.log, "CMENU open limits"); check.eq(m.page, "limits")
	local r = CMenu.page_rows(m, s); check.eq(#r, 1); check.eq(r[1].label, "Trinity"); check.eq(r[1].state, 0)
	o = In.route(m, s, OK); check.eq(o.action.kind, "trinity"); check.eq(o.sound, "decide"); check.eq(o.attack, false); check.eq(m.page, "limits", "open until it went through")
	CMenu.picked(m); check.eq(m.page .. m.cur, "top1"); check.eq(m.second, true)
end)

check.run("a refusal: Limit is dim but opens, Trinity grey with its reason; too little MP: orange, usable", function()
	local m, s = CMenu.new(), st(trin("duel")); In.route(m, s, LEFT)
	check.eq(show(m, s), "attack0 ?5 Gestures0 Limit1"); m.cur = 4; In.route(m, s, OK); check.eq(m.page, "limits")
	local o = In.route(m, s, OK); check.eq(o.action.kind, "error"); check.eq(o.action.why, "duel"); check.eq(o.sound, "error"); check.eq(m.page, "limits")
	m, s = CMenu.new(), st(trin(nil, true)); In.route(m, s, LEFT); check.eq(CMenu.rows(m, s)[4].state, 0); m.cur = 4
	In.route(m, s, OK); check.eq(CMenu.page_rows(m, s)[1].state, 2); check.eq(In.route(m, s, OK).action.kind, "trinity")
end)

check.run("without the ability KH2's list is empty: Limit is grey, says why and does not open", function()
	local m, s = CMenu.new(), st(trin("ability")); In.route(m, s, LEFT); m.cur = 4
	check.eq(CMenu.rows(m, s)[4].state, 5); local o = In.route(m, s, OK); check.eq(o.action.why, "ability"); check.eq(m.page, "top"); check.eq(In.route(m, s, RIGHT).action, nil)
end)

check.run("all gestures grey: the row dim, it opens", function()
	local m, s = CMenu.new(), st({ gest_rows = gest(5) }); In.route(m, s, LEFT); check.eq(CMenu.rows(m, s)[3].state, 1)
	m.cur = 3; check.eq(In.route(m, s, RIGHT).action.kind, "open")
end)

check.run("only one of the two: the other's row is empty, its word is not there", function()
	local m, s = CMenu.new(), st({ trin_rows = "none" }); In.route(m, s, LEFT); check.eq(show(m, s), "attack0 ?5 Gestures0 ?5")
	for _, g in ipairs({ "none", {} }) do
		m, s = CMenu.new(), st({ gest_rows = g }); In.route(m, s, LEFT); check.eq(show(m, s), "attack0 ?5 ?5 Limit0")
	end
end)

check.run("neither, off or not built: Left does nothing, as in 2.1.0, and the first page is the same with all, one or none", function()
	for _, g in ipairs({ "none", {} }) do
		local m, s = CMenu.new(), st({ gest_rows = g, trin_rows = "none" })
		local o = In.route(m, s, LEFT)
		check.eq(o.action, nil); check.eq(o.sound, nil); check.eq(o.log, nil); check.eq(m.page, "top"); check.eq(show(m, s), FIRST)
		m.cur = 4; In.route(m, s, OK); check.eq(m.page, "drive"); check.eq(In.route(m, s, LEFT).sound, "cancel"); check.eq(m.page .. m.cur, "top1")
	end
	check.eq(show(CMenu.new(), st()), FIRST); check.eq(show(CMenu.new(), st({ trin_rows = "none" })), FIRST); check.eq(show(CMenu.new(), st({ gest_rows = "none" })), FIRST)
	local m, s = CMenu.new(), st(); m.cur = 4; In.route(m, s, OK); In.route(m, s, LEFT); check.eq(m.page .. m.cur, "top1", "the Drive page: as before"); check.eq(m.second, false)
end)

check.run("both are switched off while he is on it: the first page again; an open page without rows closes, KH2's rule (EXE)", function()
	for _, page in ipairs({ "gestures", "gestgroup", "limits" }) do
		local m, s = CMenu.new(), st(); In.route(m, s, LEFT); m.cur = page == "limits" and 4 or 3; In.route(m, s, OK); if page == "gestgroup" then In.route(m, s, OK) end
		check.eq(m.page, page); check.eq(CMenu.tidy(m, s), false)
		s.gest_rows, s.trin_rows = nil, nil
		check.eq(CMenu.tidy(m, s), true); check.eq(m.page .. m.cur, "top1"); check.eq(show(m, s), FIRST); check.eq(m.second, false); check.eq(CMenu.tidy(m, s), false)
	end
	local m, s = CMenu.new(), st({ items_rows = {} }); m.page = "items"; check.eq(CMenu.tidy(m, s), false, "the other pages: as they were")
end)

check.run("a hit closes the list, the second page stays (FOOTAGE)", function()
	local m, s = CMenu.new(), st(); In.route(m, s, LEFT); m.cur = 4; In.route(m, s, OK)
	check.eq(CMenu.reset(m), true); check.eq(m.page .. m.cur, "top1"); check.eq(m.second, true); check.eq(CMenu.reset(m), false)
	CMenu.first(m); check.eq(m.second, false)
end)

check.run("the commands: opened from the first page they come back to it; from the second they stay there; each closes its own", function()
	for _, c in ipairs({ { LIMIT, "limits" }, { GEST, "gestures" } }) do
		local m, s = CMenu.new(), st()
		In.route(m, s, c[1]); check.eq(m.page, c[2]); In.route(m, s, c[1]); check.eq(m.page .. m.cur, "top1"); check.eq(m.second, false)
		In.route(m, s, c[1]); CMenu.picked(m); check.eq(m.second, false, "after a pick")
		In.route(m, s, c[1]); In.route(m, s, { jump_key = true }); check.eq(m.second, false, "Space")
		In.route(m, s, LEFT); In.route(m, s, c[1]); In.route(m, s, c[1]); check.eq(m.page, "top"); check.eq(m.second, true)
	end
	local m, s = CMenu.new(), st(); In.route(m, s, GEST); In.route(m, s, LIMIT); check.eq(m.page, "limits"); In.route(m, s, LIMIT); check.eq(m.page, "top"); check.eq(m.second, false)
	m = CMenu.new(); m.cur = 4; In.route(m, s, OK); In.route(m, s, LIMIT); check.eq(m.page, "limits", "over the Drive page")
end)

check.run("kh2sora_limit when it cannot: off = nothing here (the glue tells), no ability = the error with why", function()
	local m, s = CMenu.new(), st({ trin_rows = "none" }); check.eq(In.route(m, s, LIMIT).action, nil); check.eq(m.page, "top"); check.eq(m.second, false)
	s = st(trin("ability")); local o = In.route(m, s, LIMIT); check.eq(o.action.id .. o.action.why, "limitsability"); check.eq(o.sound, "error"); check.eq(m.page, "top"); check.eq(m.second, false)
end)

check.run("the Drive key from the second page: the first page's Drive row; a refusal leaves him where he was", function()
	local m, s = CMenu.new(), st(); In.route(m, s, LEFT); In.route(m, s, { key_drive = true }); check.eq(m.page .. m.cur, "drive4"); check.eq(m.second, false)
	m, s = CMenu.new(), st({ drive_rows = {} }); In.route(m, s, LEFT); In.route(m, s, { key_drive = true }); check.eq(m.second, true); check.eq(m.cur, 1)
end)

check.run("not under L1, on the skateboard or while a boss has the menu; after his menu the second page is back", function()
	for _, o in ipairs({ { shortcut = true }, { board = "ground" }, { boss_top = { 104, 104, 672, 104 } } }) do
		for _, ev in ipairs({ LEFT, LIMIT }) do local m = CMenu.new(); check.eq(In.route(m, st(o), ev).action, nil); check.eq(m.page, "top"); check.eq(m.second, false) end
	end
	local m, s = CMenu.new(), st(); In.route(m, s, LEFT); s.boss_top = { 104, 104, 672, 104 }
	check.eq(CMenu.rows(m, s)[3].cmd, 672); In.route(m, s, LEFT); s.boss_top = nil; check.eq(CMenu.rows(m, s)[4].label, "Limit")
end)

check.run("in a Drive Form, in Limit Form too: the second page is the same, Limit Form's own Limit row stays on the first", function()
	local s = st(trin("form")); s.form, s.limit, s.drive_rows = 3, true, { { id = "sonic" }, { id = "revert" } }
	local m = CMenu.new(); check.eq(CMenu.rows(m, s)[2].id, "limit"); In.route(m, s, LEFT); check.eq(show(m, s), "attack0 ?5 Gestures0 Limit1")
	m.cur = 4; In.route(m, s, OK); check.eq(m.page, "limits"); check.eq(CMenu.page_rows(m, s)[1].why, "form")
end)

check.run("the same tables on every picture", function()
	local m, s = CMenu.new(), st(); In.route(m, s, LEFT); local a = CMenu.rows(m, s); local r = a[3]; local b = CMenu.rows(m, s); check.eq(a == b and b[3] == r, true)
	local v = TM.new(); local x = TM.fill(v, nil, false); local y = TM.fill(v, "duel", false); check.eq(x == y and y[1].state == 5, true)
end)

check.run("core/trinmenu.lua: which refusal is what; each reason a line in signs KH2's letters have", function()
	check.eq(TM.fill(TM.new(), "off"), nil); check.eq(TM.fill(TM.new(), "nodata"), nil)
	for _, w in ipairs({ "ability", "limit" }) do local r, why = TM.fill(TM.new(), w); check.eq(#r, 0, w); check.eq(why, w) end
	for _, w in ipairs({ "queue", "over", "duel", "form", "battle", "charge", "busy", "sora" }) do local r = TM.fill(TM.new(), w); check.eq(r[1].state, 5, w); check.eq(r[1].why, w); check.eq(TM.WHY[w] ~= nil, true, w) end
	for k, t in pairs(TM.WHY) do check.eq(t:match("^%u[^;=_*@]+%.$") ~= nil, true, k); check.eq(TM.line(k), t) end
	check.eq(TM.line("new"), TM.WHY.busy)
end)

check.run("every word core/trinity.lua says no with has a line (once that file is there)", function()
	local f = io.open("addon/kh2sora/lua/kh2sora/core/trinity.lua", "rb"); if not f then return check.eq(true, true) end
	local s = f:read("*a"); f:close()
	for w in assert(s:match("function Trinity%.can(.-)\nend")):gmatch('return nil, "(%a+)"') do check.eq(TM.WHY[w] ~= nil, true, w) end
end)
