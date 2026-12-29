-- Heartless and Nobodies: calling them (plan 2026-12-26 heartless-nobodies, T7). core/mobpage.lua; the spawn menu's page (cl_menu.lua) on small panel stubs; the host's rows
-- (core/setmenu.lua); the server's commands (sv_mobcall.lua) on the real sv_mob.lua. No KH2 data.
local check = require("lib.check")
local P, Rows = require("kh2sora.core.mobpage"), require("kh2sora.core.mobrows")
local SetMenu, Cap = require("kh2sora.core.setmenu"), require("kh2sora.core.mobcap")
local function slurp(p) local f = assert(io.open(p, "rb")); local s = f:read("*a"); f:close(); return s end
local function every() local l = {}; for i, n in ipairs(Rows.LIST) do l[i] = n .. "=" .. Rows.ROWS[n].label end; return table.concat(l, ";") end

-- ------------------------------------------------------------------ pure
check.run("every kind of the server's list is on the page once, under its side, in the list's order, with its own model", function()
	local seen, n = {}, 0
	for _, g in ipairs(P.groups(every())) do
		local at = 0
		for _, k in ipairs(g.kinds) do
			local r, i = Rows.ROWS[k.name], nil
			for j, x in ipairs(Rows.LIST) do if x == k.name then i = j end end
			check.eq(seen[k.name], nil); seen[k.name], n = true, n + 1
			check.eq(k.label, r.label); check.eq(g.label, r.side == "nobody" and "Nobodies" or "Heartless"); check.eq(k.model, "models/kh2sora/boss/" .. k.name .. ".mdl")
			check.eq(i > at, true, "order"); at = i
		end
	end
	check.eq(n, #Rows.LIST)
end)
check.run("only what the server has; nothing = no group; a kind this PC does not know is still there; no kind's name stands in the page's code", function()
	check.eq(#P.groups(""), 0); check.eq(#P.groups("dusk=Dusk"), 1); check.eq(P.groups("dusk=Dusk")[1].label, "Nobodies")
	local g = P.groups("berserker=Big Creeper;shadow=Shadow")
	check.eq(#g, 2); check.eq(g[1].label, "Heartless"); check.eq(g[2].label, "Others"); check.eq(g[2].kinds[1].label, "Big Creeper")
	for _, f in ipairs({ "core/mobpage.lua", "cl_menu.lua", "sv_mobcall.lua" }) do
		local s = slurp("addon/kh2sora/lua/kh2sora/" .. f):gsub("%-%-[^\n]*", "")
		for _, n in ipairs(Rows.LIST) do check.eq(s:find('"' .. n, 1, true), nil, f .. " names " .. n) end
	end
	check.eq(table.concat(P.command("dusk"), " "), "kh2sora_enemy dusk")
end)
check.run("each refusal has its own plain sentence; full says whose limit and where to raise it, but not when the most of all is reached", function()
	local seen = {}
	for _, why in ipairs({ "off", "nobuild", "full", "ring", "place", "sky", "admins", "down" }) do
		local l = P.line(why, { limit = 50, n = 3 })
		check.eq(seen[l], nil, why); seen[l] = true
		check.eq(l:find("%.$") ~= nil and not l:find("kh2sora_") and #l < 170, true, l)
	end
	local kh2, raised = P.line("full", { limit = 50, n = 6 }), P.line("full", { limit = 200, n = 20 })
	check.eq(kh2:find("Kingdom Hearts II", 1, true) ~= nil, true, kh2); check.eq(raised:find("Kingdom Hearts II", 1, true), nil, raised)
	for _, l in ipairs({ kh2, raised }) do check.eq(l:find("page Gameplay", 1, true) ~= nil and l:find("How many at once", 1, true) ~= nil, true, l) end
	local most = P.line("full", { limit = 500, n = Cap.HEADS })
	check.eq(most:find(tostring(Cap.HEADS), 1, true) ~= nil, true, most); check.eq(most:find("Gameplay", 1, true), nil, "raising the limit would not help")
	check.eq(type(P.line("something new", {})), "string")
end)
check.run("the menu's own answer before a click: only for whoever may not", function()
	check.eq(P.refused("admins", false), P.line("admins")); check.eq(P.refused("admins", true), nil); check.eq(P.refused("all", false), nil); check.eq(P.refused("", false), nil)
end)
check.run("requests: one player at most every GAP seconds, each player by himself, a clock that went back holds nobody", function()
	local last = {}
	check.eq(P.ask(last, "a", 10), true); check.eq(P.ask(last, "a", 10), false); check.eq(P.ask(last, "b", 10), true)
	check.eq(P.ask(last, "a", 10 + P.GAP / 2), false); check.eq(P.ask(last, "a", 10 + P.GAP), true, "a dropped one does not push it further away")
	check.eq(P.ask(last, "a", 1), true)
end)
check.run("on a slope the box must not stand in the ground: lifted by what its lower corner would go in; flat: nothing", function()
	check.eq(P.lift(0, 0, 1), 0)
	local nx, nz = math.sin(math.rad(30)), math.cos(math.rad(30))
	check.near(P.lift(nx, 0, nz), P.HALF * math.tan(math.rad(30)), 1e-6); check.near(P.lift(-nx, 0, nz), P.HALF * math.tan(math.rad(30)), 1e-6)
	check.eq(P.stands(1), true); check.eq(P.stands(0.8), true); check.eq(P.stands(0), false); check.eq(P.stands(-1), false)
end)

-- what each one does: MobPage.ABOUT, the player's guide and SETTINGS.md
local function commands(row) -- the names of its commands, each once
	local l, seen = {}, {}
	for _, n in pairs(row.cmds) do if not seen[n] then seen[n] = true; l[#l + 1] = n end end
	return l
end
check.run("every kind says what it does and how to beat it: its own commands by their names, nobody else's; it fits the settings' three lines", function()
	local all, texts = {}, {}
	for _, n in ipairs(Rows.LIST) do for _, c in ipairs(commands(Rows.ROWS[n])) do all[c] = true end end
	for _, n in ipairs(Rows.LIST) do
		local t, own = P.about(n), {}
		check.eq(type(t), "string", n); check.eq(texts[t], nil, "one of its own"); texts[t] = true
		for _, c in ipairs(commands(Rows.ROWS[n])) do own[c] = true; check.eq(t:find(c, 1, true) ~= nil, true, n .. " lacks " .. c) end
		for c in pairs(all) do if not own[c] then check.eq(t:find(c, 1, true), nil, n .. " has no " .. c) end end
		check.eq(t:find("%.$") ~= nil and not t:find("kh2sora_"), true, t); check.eq(#P.help(n) <= 235, true, n .. " " .. #P.help(n))
		check.eq(P.help(n):sub(-#P.HELP), P.HELP, "and where it comes")
	end
	check.eq(P.about("berserker"), nil); check.eq(P.help("berserker"), P.PICK .. " " .. P.HELP, "one that this PC does not know: the plain line")
end)
check.run("the settings screen's row of each kind says it too", function()
	local n, st = 0, SetMenu.new()
	for i, c in ipairs(SetMenu.CATS) do if c.key == "bosses" then st.cat = i end end
	for _, r in ipairs(SetMenu.list(st, SetMenu.rows(), { enemies = every(), str = function() return "1" end })) do
		local name = r.id:match("^enemy_(%l+)$")
		if name and Rows.ROWS[name] then n = n + 1; check.eq(r.help, P.help(name)) end
	end
	check.eq(n, #Rows.LIST)
end)
-- the user, 2026-12-28: "when spawning enemies in the mod setting menu, we should keep the window open so that players can spawn multiple enemies at once"
check.run("the settings screen stays open when it calls an enemy or removes them: several presses, several enemies; a boss still closes it", function()
	local env = { enemies = every(), bosses = "roxas=Roxas", str = function() return "1" end, def = function() return "1" end, sora = true, may_set = true, may_switch = true }
	local rows, st = SetMenu.rows(), SetMenu.new()
	for i, c in ipairs(SetMenu.CATS) do if c.key == "bosses" then st.cat = i end end
	local function at(want)
		for i, r in ipairs(SetMenu.list(st, rows, env)) do if r.id:match(want) then st.cur = i return r end end
		error("no row " .. want)
	end
	local function press()
		SetMenu.route(st, rows, env, { now = 10 }) -- the button is up
		return SetMenu.route(st, rows, env, { confirm = true, hold = true, now = 10 })
	end
	at("^enemy_shadow$")
	for n = 1, 3 do
		local out = press()
		check.eq(out.run and table.concat(out.run[1], " "), "kh2sora_enemy shadow", "press " .. n); check.eq(out.close and true or false, false, "stays open"); check.eq(out.sound, "decide")
	end
	-- "pick the number of the specific heartless and nobodies" (decided, 2026-12-28)
	local limit = "50"; env.str = function(k) return k == "kh2sora_enemy_limit" and limit or "1" end
	local function side(d, n) return SetMenu.route(st, rows, env, { right = d > 0, left = d < 0, n = n, now = 10 }) end
	local r = at("^enemy_shadow$"); check.eq(SetMenu.say(r.button, env, SetMenu.count(st, r, env)), "Call one")
	check.eq(side(-1).sound, nil, "not under one"); check.eq(side(1).sound, "cursor"); side(1)
	check.eq(SetMenu.say(r.button, env, SetMenu.count(st, r, env)), "Call 3"); check.eq(table.concat(press().run[1], " "), "kh2sora_enemy shadow 3")
	side(1, 10); check.eq(SetMenu.count(st, r, env), 6, "KH2's limit: 6 x 8 of 50"); local o = side(1); check.eq(o.sound, nil); check.eq(o.note, P.atmost(6)); check.eq(o.run, nil)
	r = at("^enemy_samurai$"); check.eq(SetMenu.count(st, r, env), 1, "each kind has its own"); side(1); side(1); check.eq(SetMenu.count(st, r, env), 2)
	SetMenu.route(st, rows, env, { side = -1, now = 10 }); check.eq(SetMenu.count(st, r, env), 1, "the mouse on an arrow")
	r = at("^enemy_shadow$"); limit = "24"; check.eq(SetMenu.count(st, r, env), 3, "the host's limit went down"); limit = "500"; side(1, 10); side(1, 100); check.eq(SetMenu.count(st, r, env), Cap.HEADS)
	check.eq(SetMenu.count(st, at("^enemy_clear$"), env), nil); check.eq(side(1).note, nil)
	at("^enemy_clear$"); local out = press()
	check.eq(out.run and out.run[1][1], "kh2sora_enemy_clear"); check.eq(out.close and true or false, false, "Remove all: too")
	at("^boss_roxas"); check.eq(press().close, true, "a boss: his start scene waits for no menu")
end)

check.run("the player's guide has a line for each kind with its commands and how many of it KH2's limit lets in; SETTINGS.md every name for the console", function()
	local guide, set = slurp("docs/PLAYER_GUIDE.md"), slurp("docs/SETTINGS.md")
	for _, n in ipairs(Rows.LIST) do
		local r = Rows.ROWS[n]
		local line = guide:match("\n(| %*%*" .. r.label .. "%*%* |[^\n]*)")
		check.eq(line ~= nil, true, "no line for " .. r.label)
		for _, c in ipairs(commands(r)) do check.eq(line:find("**" .. c .. "**", 1, true) ~= nil, true, r.label .. " lacks " .. c) end
		if next(r.cmds) == nil then check.eq(line:find("| none |", 1, true) ~= nil, true, line) end
		check.eq(line:match("| (%d+) |%s*$"), tostring(math.floor(P.KH2 / r.cost)), r.label)
		check.eq(set:find("`" .. n .. "`", 1, true) ~= nil, true, "SETTINGS lacks " .. n)
	end
end)
check.run("the guide warns of flashing light before the table, with the two commands that turned the whole picture white in the tests' films; the Dancer is 'her' everywhere", function()
	local part = slurp("docs/PLAYER_GUIDE.md"):match("\n### Heartless and Nobodies(.-)\n### ")
	local warn, tab = part:find("**Flashing lights:**", 1, true), part:find("**Who does what**", 1, true)
	check.eq(warn ~= nil and warn < tab, true, "no warning")
	local box = part:sub(warn, tab)
	for _, w in ipairs({ "Rising Sun", "Bat Cry", "sensitive to flashing lights" }) do check.eq(box:find(w, 1, true) ~= nil, true, w) end
	check.eq(P.about("dancer"):find("[Hh]it her") ~= nil, true); check.eq(P.about("dancer"):find("%f[%a]it%f[%A]"), nil, "it")
end)

-- ------------------------------------------------------------------ the host's rows on the settings screen
do
	local cv, env
	local rows = SetMenu.rows()
	local function row(id) for _, r in ipairs(rows) do if r.id == id then return r end end error("no row " .. id) end
	local DEF = { kh2sora_enemy_level = "1", kh2sora_enemy_difficulty = "1", kh2sora_enemy_limit = "50", kh2sora_enemy_admins = "-1", kh2sora_enemy_effects = "24" }
	local function fresh(t)
		cv = { kh2sora_feature_enemies = "1" }
		for k, v in pairs(DEF) do cv[k] = v end
		for k, v in pairs(t or {}) do cv[k] = v end
		env = { str = function(n) return cv[n] or "0" end, def = function(n) return DEF[n] or "0" end, may_switch = true, may_set = true }
	end
	local HOST = { "enemy_level", "enemy_difficulty", "enemy_limit", "enemy_admins" }
	check.run("the four host rows: together on Gameplay under their own heading, each sends its command, a reset brings the start values", function()
		fresh()
		local at = {}
		for i, r in ipairs(rows) do at[r.id] = i end
		for i, id in ipairs(HOST) do
			local r = row(id)
			check.eq(r.cat, "play"); check.eq(r.head, "Heartless and Nobodies"); check.eq(r.host, true); check.eq(at[id], at[HOST[1]] + i - 1); check.eq(r.cvar, "kh2sora_" .. id)
			check.eq(table.concat(r.args(env, 3), " "), "kh2sora_menu_" .. id .. " 3")
		end
		check.eq(row("enemy_level").lo, 1); check.eq(row("enemy_level").hi, 99)
		check.eq(#SetMenu.reset(rows, "play", env), 0)
		cv.kh2sora_enemy_level, cv.kh2sora_enemy_limit, cv.kh2sora_enemy_admins, cv.kh2sora_enemy_difficulty = "40", "200", "1", "3"
		local l = {}; for _, c in ipairs(SetMenu.reset(rows, "play", env)) do l[#l + 1] = table.concat(c, " ") end
		check.eq(table.concat(l, " | "), "kh2sora_menu_enemy_level 1 | kh2sora_menu_enemy_difficulty 1 | kh2sora_menu_enemy_limit 50 | kh2sora_menu_enemy_admins -1")
	end)
	check.run("how many at once: like KH2, 100, 200; a number typed in the console is shown as it is; the words on 50 are what the costs say", function()
		fresh()
		local r, o = row("enemy_limit"), {}
		for i, c in ipairs(r.options(env)) do o[i] = c[1] .. "=" .. c[2] end
		check.eq(table.concat(o, " | "), "50=Like KH2 (50) | 100=100 | 200=200")
		cv.kh2sora_enemy_limit = "75"; check.eq(SetMenu.entry(r, r.get(env), env), "75")
		local least, most = 1e9, 0
		for _, x in pairs(Rows.ROWS) do local n = math.floor(50 / x.cost); least, most = math.min(least, n), math.max(most, n) end
		local h = SetMenu.say(r.help, env)
		check.eq(h:find(least .. " to " .. most, 1, true) ~= nil, true, h); check.eq(h:find(tostring(Cap.HEADS), 1, true) ~= nil, true, h)
	end)
	check.run("a guest sees the host's rows grey; with the feature off none of them is there, nor the player's own", function()
		fresh(); env.may_set, env.may_switch = false, false
		for _, id in ipairs(HOST) do check.eq(SetMenu.why(row(id), env), SetMenu.WHY_SET) end
		check.eq(SetMenu.why(row("enemy_effects"), env), nil, "his own")
		check.eq(SetMenu.why(row("feature_enemies"), env), SetMenu.WHY_SWITCH); check.eq(SetMenu.why(row("feature_town_enemies"), env), SetMenu.WHY_SWITCH)
		fresh({ kh2sora_feature_enemies = "0" })
		for _, id in ipairs(HOST) do check.eq(SetMenu.there(row(id), env), false, id) end
		check.eq(SetMenu.there(row("enemy_effects"), env), false); check.eq(SetMenu.there(row("feature_enemies"), env), true)
	end)
	check.run("the player's own: of how many the effects are drawn", function()
		fresh()
		local r = row("enemy_effects")
		check.eq(r.host, nil); check.eq(r.cat, "screen"); check.eq(r.lo, 0); check.eq(r.hi, 60); check.eq(table.concat(r.args(env, 10), " "), "kh2sora_enemy_effects 10")
	end)
end

-- ------------------------------------------------------------------ the spawn menu's page
do
	local all, ran, logs, cmds, page, build
	local me = { admin = true }
	function me:IsAdmin() return self.admin end
	function me:IsSuperAdmin() return self.admin end
	local g2, files, cv = {}, {}, {}
	local keep = {}
	for _, k in ipairs({ "CLIENT", "SERVER", "GetConVar", "hook", "concommand", "RunConsoleCommand", "IsValid", "LocalPlayer", "game", "spawnmenu", "include", "CreateClientConVar", "RealTime", "cvars", "file",
		"KH2Sora", "vgui", "GetGlobal2String", "g_SpawnMenu" }) do keep[k] = rawget(_G, k) or false end
	ran, logs, cmds, all = {}, {}, {}, {}
	_G.CLIENT, _G.SERVER = true, false
	_G.GetConVar = function(n) return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetInt = function() return tonumber(cv[n]) or 0 end, GetString = function() return cv[n] or "" end } end
	_G.hook = { Add = function(_, _, fn) build = fn end }
	_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
	_G.RunConsoleCommand = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end
	_G.IsValid = function(e) return e ~= nil and e ~= false end
	_G.LocalPlayer = function() return me end
	_G.game = { SinglePlayer = function() return false end }
	_G.spawnmenu = { AddToolMenuOption = function(...) build = select(7, ...) end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.CreateClientConVar, _G.RealTime = function() end, function() return 0 end
	_G.cvars, _G.file = { AddChangeCallback = function() end }, {}
	_G.GetGlobal2String = function(k, d) return g2[k] or d end
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function() return false end, KbOn = function() return false end, HasFile = function(p) return files[p] == true end }
	local function any(t) return setmetatable(t, { __index = function() return function() end end }) end
	local function widget(kind, label, form)
		local w = any({ kind = kind, label = label, text = label, form = form, on = true })
		local r = { vis = true, SetVisible = function(s, v) s.vis = v end }
		function w:GetParent() return r end
		function w:SetText(t) self.text = t end
		function w:SetEnabled(v) self.on = v end
		function w:SetTooltip(t) self.tip = t end
		function w:GetSelected() end
		w.Button, w.Label, w.TextArea, w.Think = false, false, false, false
		all[#all + 1] = w
		return w
	end
	_G.vgui = { Create = function(k, parent)
		if k == "SpawnIcon" then
			local i = any({ kind = "icon" }); parent.icon = i
			function i:SetModel(m) self.model = m end
			function i:SetMouseInputEnabled(v) self.mouse = v end
			return i
		end
		if k ~= "DForm" then return any({}) end
		local f = any({})
		function f:SetName(n) self.name = n; all[#all + 1] = { kind = "group", label = n, form = self } end
		for m, kind in pairs({ Help = "help", Button = "button", NumSlider = "slider", ComboBox = "combo", CheckBox = "check" }) do f[m] = function(s, t) return widget(kind, t, s) end end
		f.GetParent = function() return nil end
		return f
	end }
	dofile("addon/kh2sora/lua/kh2sora/cl_menu.lua")
	build()
	local function open()
		all, ran, logs = {}, {}, {}
		page = { ClearControls = function() all = {} end, InvalidateLayout = function() end, AddItem = function() end }
		build(page); ran = {}
	end
	local function mine() -- what stands in our group, in order
		local out, f = {}, nil
		for _, w in ipairs(all) do if w.kind == "group" and w.label == "Heartless and Nobodies" then f = w.form end end
		for _, w in ipairs(all) do if f and w.form == f and w.kind ~= "group" then out[#out + 1] = w end end
		return out
	end
	local function button(label) for _, w in ipairs(mine()) do if w.kind == "button" and w.label == label then return w end end error("no button " .. label) end
	local function says(t) for _, w in ipairs(mine()) do if w.kind == "help" and w.text == t then return true end end return false end

	check.run("Review Focus 4: a server without them (or with them off): no entry at all; they come: the page has every one, one button each, and Remove all", function()
		open(); check.eq(#mine(), 0)
		g2.kh2sora_enemy_list = every(); page:Think()
		local names, heads = {}, {}
		for _, w in ipairs(mine()) do if w.kind == "button" then names[#names + 1] = w.label elseif w.label == "Heartless" or w.label == "Nobodies" then heads[#heads + 1] = w.label end end
		check.eq(#names, #Rows.LIST + 1); for _, n in ipairs(Rows.LIST) do button(Rows.ROWS[n].label) end
		check.eq(names[#names], "Remove all"); check.eq(table.concat(heads, " "), "Heartless Nobodies")
		g2.kh2sora_enemy_list = ""; page:Think(); check.eq(#mine(), 0, "gone again")
	end)
	check.run("one click = one request; the picture is the player's own model and takes no click; without the model: the name alone", function()
		files["models/kh2sora/boss/shadow.mdl"] = true
		g2.kh2sora_enemy_list = every(); open()
		local b = button("Shadow")
		check.eq(rawget(b, "icon") and b.icon.model, "models/kh2sora/boss/shadow.mdl"); check.eq(b.icon.mouse, false); check.eq(rawget(button("Dusk"), "icon"), nil)
		local closed; _G.g_SpawnMenu = { Close = function() closed = true end, SetHangOpen = function() end }
		b.DoClick(); check.eq(table.concat(ran, "|"), "kh2sora_enemy shadow"); check.eq(logs[#logs], "MENU enemy shadow"); check.eq(closed, nil, "the menu stays: several clicks, several enemies")
		button("Remove all").DoClick(); check.eq(ran[2], "kh2sora_enemy_clear"); for _, w in ipairs(mine()) do if w.kind == "slider" then w.OnValueChanged(w, 4.6); b.DoClick(); check.eq(ran[3], "kh2sora_enemy shadow 5"); w.OnValueChanged(w, 1) end end; _G.g_SpawnMenu = nil
	end)
	check.run("the mouse over a button: what this one does", function()
		g2.kh2sora_enemy_list = every() .. ";berserker=Berserker"; open()
		for _, n in ipairs(Rows.LIST) do check.eq(rawget(button(Rows.ROWS[n].label), "tip"), P.about(n), n) end
		check.eq(rawget(button("Berserker"), "tip"), nil)
	end)
	check.run("only admins may: a guest's buttons are grey with the reason, his own can still be sent away; an admin's work", function()
		g2.kh2sora_enemy_list, g2.kh2sora_enemy_who = every(), "admins"
		me.admin = false; open()
		check.eq(button("Shadow").on, false); check.eq(says(P.line("admins")), true); check.eq(button("Remove all").on, true)
		me.admin = true; page:Think(); check.eq(button("Shadow").on, true); check.eq(says(P.line("admins")), false)
		me.admin = false; g2.kh2sora_enemy_who = "all"; page:Think(); check.eq(button("Shadow").on, true); me.admin = true
	end)
	check.run("the boss list and theirs change in one frame: one page is built, the old one's lines run no more", function()
		g2.kh2sora_enemy_list = "shadow=Shadow"; cv.kh2sora_feature_bosses = "1"; open()
		local old = mine()[1]; local fn = old.SetText; local late = 0
		for _, w in ipairs(mine()) do w.SetText = function(...) late = late + 1; return fn(...) end; w.SetEnabled = function() late = late + 1 end end
		me.admin = false; g2.kh2sora_enemy_who = "admins"
		g2.kh2sora_boss_list, g2.kh2sora_enemy_list = "test=Test", every(); page:Think()
		check.eq(late, 0, "a panel that is gone is not touched")
		local n = 0; for _, w in ipairs(all) do if w.kind == "group" and w.label == "Heartless and Nobodies" then n = n + 1 end end
		check.eq(n, 1); button("Dusk"); cv.kh2sora_feature_bosses, g2.kh2sora_boss_list, g2.kh2sora_enemy_who = nil, nil, nil; me.admin = true
	end)
	check.run("the settings screen's commands ask the server, inside their limits only", function()
		open()
		for id, v in pairs({ enemy_level = { 1, 99 }, enemy_difficulty = { 0, 3 }, enemy_limit = { 1, 500 }, enemy_admins = { -1, 1 } }) do
			local c = cmds["kh2sora_menu_" .. id]
			for i = 1, 2 do ran = {}; c(nil, nil, { tostring(v[i]) }); check.eq(ran[1], "kh2sora_set_" .. id .. " " .. v[i]) end
			ran = {}; c(nil, nil, { tostring(v[1] - 1) }); c(nil, nil, { tostring(v[2] + 1) }); c(nil, nil, {}); check.eq(#ran, 0, id)
		end
	end)
	for k, v in pairs(keep) do _G[k] = v or nil end
end

-- ------------------------------------------------------------------ the server
setfenv(1, require("lib.svboss_stub"))
for k, v in pairs({ kh2sora_feature_enemies = "1", kh2sora_enemy_level = "1", kh2sora_enemy_limit = "50", kh2sora_enemy_admins = "-1", kh2sora_enemy_difficulty = "1", kh2sora_debug_boss = "0" }) do cv[k] = v end
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.bit = require("bit")
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.hook.Run = function() return true end
local dedicated = false
_G.game.IsDedicated = function() return dedicated end
local had = { shadow = true, dusk = true }
_G.file = { Exists = function(p) local n = p:match("gen/boss_([%w_]+)%.lua$"); return n ~= nil and had[n] == true end }
local undone, cleaned, asked, kept = {}, {}, {}, {}
_G.undo = { Create = function(n) undone[#undone + 1] = { name = n } end, AddEntity = function(e) undone[#undone].ent = e end, SetPlayer = function(p) undone[#undone].ply = p end,
	SetCustomUndoText = function() end, Finish = function() undone[#undone].done = true end }
_G.cleanup = { Add = function(p, t, e) cleaned[#cleaned + 1] = { p, t, e } end }
_G.RunConsoleCommand = function(n, v) asked[#asked + 1] = n .. " " .. v; cv[n] = v end
KH2Sora.HostOrAdmin = function(p) return not IsValid(p) or p:IsAdmin() or p:IsListenServerHost() end
KH2Sora.HostKeep = function(_, n, v) kept[#kept + 1] = n .. " " .. v end
KH2Sora.AskLog = function(_, ...) KH2Sora.Log(...) end
local function human(p)
	p.IsFlagSet, p.GetObserverMode, p.InVehicle = function() return false end, function() return 0 end, function() return false end
	p.GetEyeTrace = function(s) return s.eye_at or { Hit = true, HitPos = Vector(0, 0, 0), HitNormal = Vector(0, 0, 1) } end
	return p
end
human(p1); human(p2)
local create = _G.ents.Create
_G.ents.Create = function(c)
	local e = create(c)
	e.SetHealth, e.SetMaxHealth, e.SetNoDraw = function() end, function() end, function() end
	return e
end
include("kh2sora/sv_ring.lua")
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mob.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mobhit.lua"))()
-- the kinds' tables are the player's own: here the hand-made enemy stands for each
for _, k in ipairs(Rows.LIST) do
	if had[k] then local d, row = require("kh2sora.core.bosstest").mob(); row.label, row.cost = Rows.ROWS[k].label, Rows.ROWS[k].cost; KH2Sora.MobRegister(k, d, row) end
end
local function loadcall() assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mobcall.lua"))() end
loadcall()
local function n() local k = 0; for _ in pairs(KH2Sora.Mobs()) do k = k + 1 end; return k end
local function call(p, kind) now = now + 5; chat, logs = {}, {}; cmds.kh2sora_enemy(p, nil, { kind }); return chat[1] end
local function look(p, x, y, z, nx, ny, nz, t)
	p.eye_at = { Hit = true, HitPos = Vector(x, y, z), HitNormal = Vector(nx or 0, ny or 0, nz or 1) }
	for k, v in pairs(t or {}) do p.eye_at[k] = v end
end
local function clear() for e in pairs(KH2Sora.Mobs()) do KH2Sora.MobRemove(e, "now") end; now = now + 5; chat, logs, undone, cleaned = {}, {}, {}, {} end
local function said(p, why, e) check.eq(chat[1], p.id .. ": " .. P.line(why, e)) end

check.run("server: a call puts one where he looks, with its face to him; undo and GMod's clean-up know it", function()
	look(p1, 300, 0, 0)
	check.eq(call(p1, "shadow"), nil, "no words when it worked"); check.eq(n(), 1)
	local e = next(KH2Sora.Mobs())
	check.near(e.pos.x, 300, 1e-6); check.near(e.pos.z, 0, 1e-6); check.near(math.abs(e.ang.y), 180, 1e-6, "he stands at 100, 0")
	check.eq(KH2Sora.MobFight(e).owner, p1)
	check.eq(undone[1].name, "Shadow"); check.eq(undone[1].ent, e); check.eq(undone[1].ply, p1); check.eq(undone[1].done, true)
	check.eq(cleaned[1][1], p1); check.eq(cleaned[1][3], e)
	e:Remove(); check.eq(n(), 0, "the undo, the remover: gone here too"); clear()
end)
check.run("server: without GMod's undo and clean-up (another game mode), or with an error in them, it still comes", function()
	local u, c = _G.undo, _G.cleanup
	_G.undo, _G.cleanup = nil, nil; call(p1, "shadow"); check.eq(n(), 1)
	_G.undo, _G.cleanup = u, { Add = function() error("another addon") end }; call(p1, "shadow"); check.eq(n(), 2); check.eq(count("^MOB ERROR"), 1)
	_G.cleanup = c; clear()
end)
check.run("server: the sky, or nothing: refused with a sentence; a kind the build lacks or nobody knows; a dead player", function()
	look(p1, 0, 0, 5000, 0, 0, -1, { HitSky = true }); call(p1, "shadow"); said(p1, "sky")
	p1.eye_at = { Hit = false, HitPos = Vector(9999, 0, 0), HitNormal = Vector(0, 0, 0) }; call(p1, "shadow"); said(p1, "sky")
	look(p1, 0, 0, 0)
	for _, k in ipairs({ "soldier", "dragon", "" }) do call(p1, k); said(p1, "nobuild"); check.eq(#logs, 0, "a client cannot fill the log") end
	call(p1); said(p1, "nobuild")
	p1.alive = false; call(p1, "shadow"); said(p1, "down"); p1.alive = true
	check.eq(n(), 0); check.eq(#undone, 0)
end)
check.run("server: a player or his crate stands there: no room; another enemy does not count, they push each other apart", function()
	clear()
	local was, there = _G.util.TraceHull, nil
	_G.MASK_SOLID = _G.MASK_SOLID or 3
	_G.util.TraceHull = function(t) if t.mask == _G.MASK_SOLID and there and (not t.filter or t.filter(there)) then return { StartSolid = true, Hit = true } end return was(t) end
	there = { IsPlayer = function() return true end }; look(p1, 0, 0, 0); call(p1, "shadow"); said(p1, "place"); check.eq(next(KH2Sora.Mobs()), nil)
	there = { kh2sora_mob = true }; call(p1, "shadow"); check.eq(chat[1], nil); check.eq(next(KH2Sora.Mobs()) ~= nil, true)
	_G.util.TraceHull = was
	clear()
end)

check.run("server: a wall or a ceiling: it stands on the floor in front of it; no floor below: no room", function()
	look(p1, 500, 0, 90, -1, 0, 0); call(p1, "shadow")
	local e = next(KH2Sora.Mobs()); check.eq(e ~= nil, true, chat[1])
	check.near(e.pos.z, 0, 1e-6); check.eq(e.pos.x <= 500 - P.HALF * math.sqrt(2) and e.pos.x > 460, true, "its box is out of the wall: " .. e.pos.x); clear()
	look(p1, 50, 0, 200, 0, 0, -1); call(p1, "shadow"); e = next(KH2Sora.Mobs()); check.near(e.pos.z, 0, 1e-6); clear()
	local was = KH2Sora.MapLine
	KH2Sora.MapLine = function(t) return { Hit = false, HitPos = t.endpos, HitNormal = Vector() } end
	look(p1, 500, 0, 90, -1, 0, 0); call(p1, "shadow"); said(p1, "place")
	KH2Sora.MapLine = was; check.eq(n(), 0)
end)
check.run("server: no room at the place: refused", function()
	local was = _G.util.TraceHull
	_G.util.TraceHull = function() return { StartSolid = true, Hit = true } end
	look(p1, 0, 0, 0); call(p1, "shadow"); _G.util.TraceHull = was
	said(p1, "place"); check.eq(n(), 0)
end)
check.run("server: inside a boss's ring: refused; outside of it: there", function()
	local S = KH2Sora.BossShare; local was = S.ring
	S.ring = function() return { x = 0, y = 0, z = 0, r = 500 } end
	look(p1, 100, 0, 0); call(p1, "shadow"); said(p1, "ring"); look(p1, 900, 0, 0); call(p1, "shadow"); check.eq(n(), 1)
	S.ring = was; clear()
end)
local function ticks(k) for _ = 1, k do hooks["Tick/kh2sora_mobcall"]() end end
local function several(p, kind, k) now = now + 5; chat, logs = {}, {}; cmds.kh2sora_enemy(p, nil, { kind, k }) end
check.run("server: several at once: one a tick around the place, none in another; one undo takes them all", function()
	cv.kh2sora_enemy_limit = "500"; look(p1, 300, 0, 0); several(p1, "shadow", "10")
	check.eq(n(), 1, "the first at once"); ticks(4); check.eq(n(), 5); check.eq(#undone, 0); ticks(20); check.eq(n(), 10); check.eq(#chat, 0)
	local l = {}; for e in pairs(KH2Sora.Mobs()) do l[#l + 1] = e; check.eq(KH2Sora.MobFight(e).owner, p1); check.near(e.pos.z, 0, 1e-6) end
	for i = 1, #l do for j = i + 1, #l do check.eq(math.sqrt((l[i].pos.x - l[j].pos.x) ^ 2 + (l[i].pos.y - l[j].pos.y) ^ 2) > 2 * P.HALF, true, "apart") end end
	check.eq(#undone, 1); check.eq(undone[1].name, "10 x Shadow"); check.eq(undone[1].done, true); check.eq(#cleaned, 10); clear()
	for _, bad in ipairs({ "0", "-3", "x", "nan", "1.9" }) do several(p1, "shadow", bad); ticks(5); check.eq(n(), 1, bad); clear() end
	several(p1, "shadow", "1e9"); ticks(200); check.eq(n(), Cap.HEADS, "never more"); check.eq(#chat, 0); clear()
end)
check.run("server: several, over the limit: as many as fit, then the sentence once; two kinds one after the other; sent away or dead: no more come", function()
	cv.kh2sora_enemy_limit = "50"; several(p1, "shadow", "10"); ticks(30); check.eq(n(), 6); said(p1, "full", { limit = 50, n = 6 }); check.eq(#chat, 1); check.eq(#undone, 1); clear()
	cv.kh2sora_enemy_limit = "500"; several(p1, "shadow", "5"); several(p1, "dusk", "4"); look(p2, 900, 0, 0); several(p2, "dusk", "3"); ticks(12); check.eq(n(), 12); check.eq(#undone, 3); clear()
	several(p1, "shadow", "9"); ticks(2); now = now + 5; cmds.kh2sora_enemy_clear(p1, nil, {}); local k = 0; ticks(10)
	for e in pairs(KH2Sora.Mobs()) do k = k + 1; check.eq(KH2Sora.MobFight(e).leaves ~= nil, true) end; check.eq(k <= 3, true); clear()
	several(p1, "shadow", "9"); ticks(2); p1.alive = false; ticks(10); check.eq(n(), 3); p1.alive = true; ticks(3); check.eq(n(), 3); check.eq(#undone, 1, "those that came can be undone"); clear()
end)
check.run("server: several in a narrow place: no seat behind a wall or over an edge; what finds none stands in the middle", function()
	local was = KH2Sora.MapLine
	KH2Sora.MapLine = function(t) if t.endpos.z == t.start.z then return { Hit = true, HitPos = t.start, HitNormal = Vector(1, 0, 0) } end return was(t) end
	look(p1, 300, 0, 0); several(p1, "shadow", "3"); ticks(60); check.eq(n(), 3); for e in pairs(KH2Sora.Mobs()) do check.near(e.pos.x, 300, 1e-6) end; clear()
	KH2Sora.MapLine = function(t) if t.endpos.z < t.start.z and t.start.x > 310 then return { Hit = false, HitPos = t.endpos, HitNormal = Vector() } end return was(t) end
	several(p1, "shadow", "8"); ticks(60); check.eq(n(), 8); for e in pairs(KH2Sora.Mobs()) do check.eq(e.pos.x <= 310, true, "not over the edge") end
	KH2Sora.MapLine = was; cv.kh2sora_enemy_limit = "50"; clear()
end)
check.run("server: full: the sentence names KH2's limit; the host raises it: at once one more", function()
	look(p1, 0, 0, 0)
	for _ = 1, 6 do check.eq(call(p1, "shadow"), nil) end
	call(p1, "shadow"); said(p1, "full", { limit = 50, n = 6 }); check.eq(n(), 6)
	cv.kh2sora_enemy_limit = "100"; check.eq(call(p1, "shadow"), nil); check.eq(n(), 7)
	cv.kh2sora_enemy_limit = "500"; for _ = 8, Cap.HEADS do call(p1, "shadow") end
	check.eq(n(), Cap.HEADS); call(p1, "shadow"); said(p1, "full", { limit = 500, n = Cap.HEADS })
	cv.kh2sora_enemy_limit = "50"; clear()
end)
check.run("server: the feature off: a sentence, nothing comes", function()
	cv.kh2sora_feature_enemies = "0"; call(p1, "shadow"); said(p1, "off"); cv.kh2sora_feature_enemies = "1"; check.eq(n(), 0)
end)
check.run("server: with 1, 4 and 8 players: each calls his own; one who hammers the key gets one, the others are not held up", function()
	cv.kh2sora_enemy_limit = "500"
	for _, many in ipairs({ 1, 4, 8 }) do
		while #players < many do human(mkply(#players + 1, 60 * #players, 0)) end
		while #players > many do table.remove(players) end
		clear()
		for _ = 1, 5 do for _, p in ipairs(players) do look(p, 200, 0, 0); cmds.kh2sora_enemy(p, nil, { "shadow" }) end end
		check.eq(n(), many, many .. " players"); check.eq(#chat, 0, "dropped without a word")
		local by = {}; for e in pairs(KH2Sora.Mobs()) do by[KH2Sora.MobFight(e).owner] = true end
		for _, p in ipairs(players) do check.eq(by[p], true) end
	end
	while #players > 0 do table.remove(players) end
	players[1], players[2] = p1, p2; cv.kh2sora_enemy_limit = "50"; clear()
end)
check.run("server: the same refusal again and again: one line a second", function()
	cv.kh2sora_feature_enemies = "0"; now = now + 5; chat = {}
	local t0 = now
	for _ = 1, 20 do now = now + P.GAP + 0.001; cmds.kh2sora_enemy(p1, nil, { "shadow" }) end
	check.eq(#chat <= math.ceil(now - t0) and #chat >= 2, true, #chat .. " lines in " .. now - t0 .. " s"); cv.kh2sora_feature_enemies = "1"
end)
check.run("server: a dedicated server: only admins, until the host says otherwise; the client decides nothing", function()
	dedicated = true; look(p2, 0, 0, 0)
	call(p2, "shadow"); said(p2, "admins"); check.eq(n(), 0)
	p2.admin = true; call(p2, "shadow"); check.eq(n(), 1); p2.admin = false
	cv.kh2sora_enemy_admins = "0"; call(p2, "shadow"); check.eq(n(), 2); cv.kh2sora_enemy_admins = "-1"; dedicated = false
	call(p2, "shadow"); check.eq(n(), 3, "a game somebody hosts: everybody"); clear()
end)
check.run("server: sending them away: the host all of them, also those nobody called; a guest only his own; they fade", function()
	look(p1, 0, 0, 0); look(p2, 200, 0, 0)
	call(p1, "shadow"); call(p2, "shadow"); KH2Sora.MobSpawn("shadow", Vector(400, 0, 0), 0)
	now = now + 5; chat = {}; cmds.kh2sora_enemy_clear(p2, nil, {})
	for e in pairs(KH2Sora.Mobs()) do check.eq(KH2Sora.MobFight(e).leaves ~= nil, KH2Sora.MobFight(e).owner == p2) end
	check.eq(#chat, 0)
	now = now + 5; cmds.kh2sora_enemy_clear(p1, nil, {})
	for e in pairs(KH2Sora.Mobs()) do check.eq(KH2Sora.MobFight(e).leaves ~= nil, true) end
	for _ = 1, 60 do now = now + 1 / 60; hooks["Think/kh2sora_mob"]() end
	check.eq(n(), 0)
	look(p1, 0, 0, 0); call(p1, "shadow"); now = now + 5; cmds.kh2sora_enemy_clear(NULL, nil, {}); check.eq(KH2Sora.MobFight(next(KH2Sora.Mobs())).leaves ~= nil, true, "the server's console"); clear()
	KH2Sora.MobSpawn("shadow", Vector(), 0, p1, { delay = 100 }); now = now + 5; cmds.kh2sora_enemy_clear(p1, nil, {}); check.eq(n(), 0, "one that is still on its way too")
end)
check.run("server: the console calls none: there is no place it looks at", function()
	logs = {}; cmds.kh2sora_enemy(NULL, nil, { "shadow" }); check.eq(n(), 0); check.eq(count("ERROR"), 1)
end)
check.run("server: the host's four settings: the host and an admin, inside the limits, remembered; a guest never", function()
	for id, v in pairs({ enemy_level = { 1, 99 }, enemy_difficulty = { 0, 3 }, enemy_limit = { 1, 500 }, enemy_admins = { -1, 1 } }) do
		local set = cmds["kh2sora_set_" .. id]
		for i = 1, 2 do asked, kept = {}, {}; set(p1, nil, { tostring(v[i]) }); check.eq(asked[1], "kh2sora_" .. id .. " " .. v[i]); check.eq(kept[1], asked[1]) end
		for _, x in ipairs({ tostring(v[1] - 1), tostring(v[2] + 1), "1.5", "x", "nan" }) do asked = {}; set(p1, nil, { x }); check.eq(#asked, 0, id .. " " .. x) end
		asked, kept = {}, {}; set(p1, nil, {}); set(p2, nil, { tostring(v[1]) }); check.eq(#asked + #kept, 0, "a guest")
	end
	for k, v in pairs({ kh2sora_enemy_level = "1", kh2sora_enemy_limit = "50", kh2sora_enemy_admins = "-1", kh2sora_enemy_difficulty = "1" }) do cv[k] = v end
end)
check.run("Review Focus 4, server: switched on without one of them in the build: one line in the log, once; with them, or off: none", function()
	logs = {}; loadcall(); check.eq(#logs, 0)
	had = {}; loadcall(); check.eq(count("^MOB .*build"), 1); cbs.kh2sora_feature_enemies(nil, nil, "1"); check.eq(count("^MOB .*build"), 1, "once")
	cv.kh2sora_feature_enemies = "0"; logs = {}; loadcall(); check.eq(count("build"), 0)
	cv.kh2sora_feature_enemies = "1"; cbs.kh2sora_feature_enemies(nil, nil, "1"); check.eq(count("^MOB .*build"), 1, "switched on later")
end)

check.run("server: a refused call says why at once, also behind the open spawn menu: the newest line of its kind, soon (core/ownlines.lua)", function()
	clear(); look(p1, 300, 0, 0)
	local was, got = KH2Sora.Say, {}
	KH2Sora.Say = function(p, line, about, mark) got[#got + 1] = { p, line, about, mark } end
	p1.alive = false; call(p1, "shadow"); p1.alive = true
	check.eq(#got, 1); check.eq(got[1][1], p1); check.eq(got[1][2], P.line("down")); check.eq(got[1][3], "enemy"); check.eq(got[1][4], 3)
	KH2Sora.Say = was
end)
