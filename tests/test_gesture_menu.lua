-- The gestures' page, pure half: core/gesturemenu.lua's rows, the page in core/cmenu.lua, its presses in core/cmenuinput.lua.
-- The glue: tests/test_cl_gesture.lua, tests/test_cl_cmenu.lua
local check = require("lib.check")
local LIST = {} -- five of the twelve: enough for three groups
for _, e in ipairs(require("kh2sora.core.gesture").LIST) do if ({ wave = 1, hi = 1, cheer = 1, think = 1, sit = 1 })[e.id] then LIST[#LIST + 1] = e end end
local GM, CMenu, In = require("kh2sora.core.gesturemenu"), require("kh2sora.core.cmenu"), require("kh2sora.core.cmenuinput")

local ALL = { wave = true, hi = true, cheer = true, think = true, sit = true }
local function ids(rows) local o = {} for i, r in ipairs(rows) do o[i] = r.id end return table.concat(o, " ") end
local function labels(rows) local o = {} for i, r in ipairs(rows) do o[i] = r.label end return table.concat(o, ", ") end
local function st(o)
	o = o or {}
	local s = { form = 0, drive_on = true, drive_rows = { { id = "valor" } }, gest_rows = GM.fill(GM.new(), LIST, o.built or ALL, o.why, o.last) }
	for k, v in pairs(o) do s[k] = v end
	return s
end
local LEFT, OK, KEY = { left = true }, { confirm = true }, { key_gest = true }
local function into(m, s) In.route(m, s, LEFT) m.cur = 3 return In.route(m, s, OK) end -- the second page, its third row (tests/test_cmenu_second.lua)

check.run("the first page: the groups in the list's order; the one used last on top; a group holds its own", function()
	local r = GM.fill(GM.new(), LIST, ALL, nil, nil)
	check.eq(labels(r), "Greetings, Feelings, Sit and rest"); check.eq(labels(r[1].rows), "Wave, Say hi"); check.eq(labels(r[3].rows), "Sit down")
	r = GM.fill(GM.new(), LIST, ALL, nil, "think")
	check.eq(labels(r), "Think, Greetings, Feelings, Sit and rest"); check.eq(r[1].rows, nil, "a gesture, no group"); check.eq(labels(r[3].rows), "Cheer, Think", "there too")
	check.eq(labels(GM.fill(GM.new(), LIST, ALL, nil, "dance")), "Greetings, Feelings, Sit and rest", "an unknown one")
end)

check.run("what the build lacks is not shown, a group without one neither; nothing built: no row", function()
	local r = GM.fill(GM.new(), LIST, { hi = true, cheer = true }, nil, "sit")
	check.eq(labels(r), "Greetings, Feelings"); check.eq(labels(r[1].rows), "Say hi")
	check.eq(#GM.fill(GM.new(), LIST, {}, nil, "sit"), 0)
	check.eq(GM.lacks(LIST, { hi = true, cheer = true }), "wave, think, sit"); check.eq(GM.lacks(LIST, ALL), nil)
end)

check.run("he cannot now: every gesture grey with the reason, the groups dim but they open", function()
	local r = GM.fill(GM.new(), LIST, ALL, "air", "wave")
	check.eq(r[1].state, 5); check.eq(r[1].why, "air"); check.eq(r[2].state, 1); check.eq(r[2].rows[1].state, 5); check.eq(r[2].rows[1].why, "air")
	r = GM.fill(GM.new(), LIST, ALL, nil, "wave"); check.eq(r[1].state, 0); check.eq(r[2].state, 0); check.eq(r[2].rows[1].state, 0)
end)

check.run("each reason is a line for the player in signs KH2's letters have; an unknown one: not right now", function()
	for k, t in pairs(GM.WHY) do check.eq(t:match("^%u[^;=_*@]+%.$") ~= nil, true, k); check.eq(GM.line(k), t) end
	check.eq(GM.line("something new"), GM.WHY.busy); check.eq(GM.line(nil), GM.WHY.busy)
end)

check.run("filled again: the same tables, new content (read ten times a second while the page is open)", function()
	local v = GM.new()
	local a = GM.fill(v, LIST, ALL, nil, "wave"); local g, w = a[2], a[2].rows[1]
	local b = GM.fill(v, LIST, ALL, "air", "wave")
	check.eq(a == b and b[2] == g and g.rows[1] == w, true); check.eq(w.state, 5)
	check.eq(#GM.fill(v, LIST, { sit = true }, nil, nil), 1, "shrinks"); check.eq(labels(GM.fill(v, LIST, ALL, nil, nil)), "Greetings, Feelings, Sit and rest")
end)

check.run("D-pad Left on the first page, then the row Gestures opens it, no swing; Left: closed, the cursor on its row", function()
	for cur = 1, 4 do
		local m, s = CMenu.new(), st(); m.cur = cur
		local o = into(m, s)
		check.eq(m.page, "gestures"); check.eq(o.sound, "submenu"); check.eq(o.log, "CMENU open gestures"); check.eq(o.attack, false)
		o = In.route(m, s, LEFT); check.eq(m.page .. m.cur, "top3"); check.eq(o.sound, "cancel")
	end
end)

check.run("host's switch off: Left does nothing on the first page and is back on the others, exactly as before", function()
	local m, s = CMenu.new(), st(); s.gest_rows = nil
	local o = In.route(m, s, LEFT)
	check.eq(o.action, nil); check.eq(o.sound, nil); check.eq(o.log, nil); check.eq(m.page, "top")
	o = In.route(m, s, KEY); check.eq(o.action, nil); check.eq(m.page, "top")
	m.cur = 4; In.route(m, s, OK); check.eq(m.page, "drive"); check.eq(In.route(m, s, LEFT).sound, "cancel"); check.eq(m.page, "top")
end)

check.run("Left on another page is back, also with gestures", function()
	local m, s = CMenu.new(), st(); m.cur = 4; In.route(m, s, OK); check.eq(m.page, "drive")
	In.route(m, s, LEFT); check.eq(m.page, "top")
end)

check.run("a group opens, back goes to its row, back again closes; the jump button of a back is eaten", function()
	local m, s = CMenu.new(), st()
	into(m, s); In.route(m, s, { down = true }); check.eq(m.sub, 2)
	local o = In.route(m, s, OK)
	check.eq(m.page, "gestgroup"); check.eq(o.sound, "submenu"); check.eq(o.attack, false); check.eq(ids(CMenu.page_rows(m, s)), "cheer think"); check.eq(m.sub, 1)
	In.route(m, s, { up = true }); check.eq(m.sub, 2, "goes round")
	o = In.route(m, s, { jump_key = true }); check.eq(m.page .. m.sub, "gestures2"); check.eq(o.jump_eaten, true)
	o = In.route(m, s, { cancel = true }); check.eq(m.page, "top"); check.eq(o.jump_eaten, true)
end)

check.run("a pick names the gesture, no swing; it closes only when it went through", function()
	local m, s = CMenu.new(), st({ last = "sit" })
	into(m, s)
	local o = In.route(m, s, { attack_key = true })
	check.eq(o.action.kind, "gesture"); check.eq(o.action.gesture, "sit"); check.eq(o.sound, "decide"); check.eq(o.attack, false); check.eq(m.page, "gestures")
	CMenu.picked(m); check.eq(m.page .. m.cur, "top1")
	In.route(m, s, KEY); In.route(m, s, { down = true }); In.route(m, s, OK); In.route(m, s, { down = true })
	check.eq(In.route(m, s, OK).action.gesture, "hi")
end)

check.run("a grey row: the error sound and why, the page stays; nothing built: an error, no empty page", function()
	local m, s = CMenu.new(), st({ last = "sit", why = "water" })
	into(m, s)
	local o = In.route(m, s, OK)
	check.eq(o.action.kind, "error"); check.eq(o.action.why, "water"); check.eq(o.sound, "error"); check.eq(m.page, "gestures"); check.eq(o.log, "CMENU pick sit ok=0 why=water")
	m, s = CMenu.new(), st({ built = {} })
	check.eq(In.route(m, s, LEFT).action, nil, "nothing there: Left does nothing")
	o = In.route(m, s, KEY); check.eq(o.action.why, "nobuild"); check.eq(o.sound, "error"); check.eq(m.page, "top")
end)

check.run("the game closes it whole, from inside a group too (a hit, death, a form)", function()
	local m, s = CMenu.new(), st()
	into(m, s); In.route(m, s, OK); check.eq(m.page, "gestgroup")
	check.eq(CMenu.reset(m), true); check.eq(m.page .. m.cur, "top1"); check.eq(CMenu.reset(m), false)
end)

check.run("kh2sora_gestures: opens over another page, closes its own, from a group too", function()
	local m, s = CMenu.new(), st(); m.cur = 4; In.route(m, s, OK)
	In.route(m, s, KEY); check.eq(m.page, "gestures"); In.route(m, s, KEY); check.eq(m.page, "top")
	In.route(m, s, KEY); In.route(m, s, OK); check.eq(m.page, "gestgroup"); check.eq(In.route(m, s, KEY).sound, "cancel"); check.eq(m.page, "top")
end)

check.run("not under L1's shortcuts, not on the skateboard, not while a boss has the menu", function()
	for _, o in ipairs({ { shortcut = true }, { board = "ground" }, { boss_top = { 104, 104, 672, 104 } } }) do
		for _, ev in ipairs({ LEFT, KEY }) do
			local m = CMenu.new()
			check.eq(In.route(m, st(o), ev).action, nil); check.eq(m.page, "top")
		end
	end
end)

check.run("the group he looks at goes away (another build list, all gone): no error, an empty confirm", function()
	local m, s = CMenu.new(), st()
	into(m, s); In.route(m, s, OK); s.gest_rows = GM.fill(GM.new(), LIST, { sit = true })
	check.eq(#CMenu.page_rows(m, s), 0); check.eq(In.route(m, s, OK).action.why, "norow"); In.route(m, s, { down = true })
	s.gest_rows = nil; check.eq(#CMenu.page_rows(m, s), 0); In.route(m, s, LEFT); In.route(m, s, LEFT); check.eq(m.page, "top")
end)

local M, HostSet = require("kh2sora.core.setmenu"), require("kh2sora.core.hostset")
local cv, env
local function fresh(o)
	cv = { kh2sora_feature_gestures = "1" }
	env = { str = function(n) return cv[n] or "0" end, def = function() return "0" end, may_switch = true, may_set = true, sora = true, gestures = LIST }
	for k, v in pairs(o or {}) do env[k] = v end
end
local rows, gest, at = M.rows(), nil, nil
for i, r in ipairs(rows) do if r.id == "gesture" then gest, at = r, i end end

check.run("the settings, page Sora, right after the skateboard: a list of the built ones; the one used last is shown; a pick plays it and the menu goes", function()
	fresh()
	check.eq(gest.cat, "sora"); check.eq(gest.head, "Gestures"); check.eq(rows[at - 1].id, "board_deck"); check.eq(M.why(gest, env), nil)
	local o = gest.options(env); check.eq(#o, 5); check.eq(o[5][1], "sit"); check.eq(o[5][2], "Sit down"); check.eq(o[5].hint, "Sit and rest")
	check.eq(M.entry(gest, gest.get(env), env), "Choose one"); env.gesture_last = "hi"; check.eq(M.entry(gest, gest.get(env), env), "Say hi")
	env.gesture_last = nil
	local s = M.new(); for i, r in ipairs(M.list(s, rows, env)) do if r == gest then s.cur = i end end
	local out = M.route(s, rows, env, { confirm = true }); check.eq(out.run, nil); check.eq(out.close, nil); check.eq(s.drop ~= nil, true, "the list")
	M.route(s, rows, env, { down = true })
	out = M.route(s, rows, env, { confirm = true })
	check.eq(table.concat(out.run[1], " "), "kh2sora_gesture hi"); check.eq(out.close, true); check.eq(out.set, nil, "no setting: nothing waits for a new value")
end)

check.run("the settings' other lists stay open after a choice", function()
	fresh({ roxas = true })
	local s = M.new(); for i, r in ipairs(M.list(s, rows, env)) do if r.id == "character" then s.cur = i end end
	M.route(s, rows, env, { confirm = true }); M.route(s, rows, env, { down = true })
	local out = M.route(s, rows, env, { confirm = true }); check.eq(out.run ~= nil, true); check.eq(out.close, nil); check.eq(out.set ~= nil, true)
end)

check.run("the settings' row: grey with the reason; without a build too; not there at all while the host has it off, the reset leaves it alone", function()
	fresh({ gesture_no = GM.WHY.form }); check.eq(M.why(gest, env), GM.WHY.form)
	fresh(); env.gestures = nil; check.eq(M.why(gest, env), GM.WHY.nobuild); check.eq(#gest.options(env), 0)
	fresh(); check.eq(M.there(gest, env), true); check.eq(#M.reset({ gest }, "sora", env), 0)
	cv.kh2sora_feature_gestures = "0"; check.eq(M.there(gest, env), false)
	local h = HostSet.get("gestures"); check.eq(h.switch, "kh2sora_feature_gestures"); check.eq(h.needs, nil)
end)

check.run("the host's switch: replicated, on", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local s = f:read("*a"); f:close()
	check.eq(s:find('CreateConVar("kh2sora_feature_gestures", "1", FCVAR_REPLICATED', 1, true) ~= nil, true)
end)

check.run("the player's guide names every gesture of the plan, both commands and the button", function()
	local f = assert(io.open("docs/PLAYER_GUIDE.md", "rb")); local s = f:read("*a"):gsub("\r", ""); f:close()
	local part = assert(s:match("\n### Gestures\n(.-)\n### "), "no section")
	for _, n in ipairs({ "Wave", "Say hi", "Cheer", "Victory", "Relax", "Cross arms", "Think", "Shrug", "Look far", "Catch breath", "Crouch", "Sit down" }) do check.eq(part:find(n, 1, true) ~= nil, true, n) end
	for _, id in ipairs({ "wave", "hi", "cheer", "victory", "relax", "arms", "think", "shrug", "look", "breath", "crouch", "sit" }) do check.eq(part:find("`" .. id .. "`", 1, true) ~= nil, true, id) end
	for _, n in ipairs({ "D-pad Left", "kh2sora_gestures", "kh2sora_gesture wave" }) do check.eq(part:find(n, 1, true) ~= nil, true, n) end
end)
