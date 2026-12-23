-- core/setmenu.lua: the settings screen's pages, search, reset, cursor and what each option sends.
local check = require("lib.check")
local M, HostSet, Forms, MenuStyle = require("kh2sora.core.setmenu"), require("kh2sora.core.hostset"), require("kh2sora.core.forms"), require("kh2sora.core.menustyle")
local START = { kh2sora_layout = "jp", kh2sora_magic_shortcuts = "fire,blizzard,thunder,cure", kh2sora_keyblade = "00", kh2sora_my_keyblade = "", kh2sora_cmd_style = MenuStyle.DEFAULT,
	kh2sora_roll_level = "4", kh2sora_stance_range = "12", kh2sora_hp_max = "100", kh2sora_mp_max = "300", kh2sora_ap_max = "68", kh2sora_item_uses = "1", kh2sora_magic_level = "3",
	kh2sora_drive_max = "9", kh2sora_music_range = "12", kh2sora_music_volume = "1", kh2sora_snd_gain = "1", kh2sora_fx_bright = "100", kh2sora_standin_model = "a.mdl", kh2sora_valor_keyblade = "30", kh2sora_boss_arena = "1",
	kh2sora_master_keyblade = "10", kh2sora_final_keyblade = "30", kh2sora_music_set = "", kh2sora_music_field = "", kh2sora_music_battle = "" }
for _, r in ipairs(HostSet.ROWS) do START[r.switch] = "1" end
for _, d in pairs(Forms.DEFS) do if d.lvCvar then START[d.lvCvar] = "7" end end
local cv, env, rows, st
local function fresh(t)
	cv = {}
	for k, v in pairs(START) do cv[k] = v end
	for k, v in pairs(t or {}) do cv[k] = v end
	env = { str = function(n) return cv[n] or "0" end, def = function(n) return START[n] or "0" end, may_switch = true, may_set = true, sora = true, kb_on = true, blades = Forms.KEYBLADES,
		looks = { { key = MenuStyle.DEFAULT, label = "Twilight Town", here = true }, { key = "x", label = "Other", here = false } },
		sets = { { id = "tt", name = "Twilight Town" } }, field = { { id = "052", name = "Song" } }, battle = {}, models = { { "a.mdl", "A" }, { "b.mdl", "B" } } }
	rows, st = M.rows(), M.new()
end
local function row(id)
	for _, r in ipairs(rows) do if r.id == id then return r end end
	error("no row " .. id)
end
local function go(id) -- the cursor on that row
	local r = row(id)
	st = M.new()
	for i, c in ipairs(M.CATS) do if c.key == r.cat then st.cat = i end end
	for i, x in ipairs(M.list(st, rows, env)) do if x == r then st.cur = i end end
	return r
end
local function ev(e)
	if e.to and not e.to_id then e.to_id = M.list(st, rows, env)[st.cur].id end -- the mouse holds the row the cursor is on
	return M.route(st, rows, env, e)
end
local function line(t) return table.concat(t, " ") end
local function cmd(out) return out.run and out.run[1] and line(out.run[1]) or nil end

check.run("his own song stays marked in the list after a restart (GMod saves 052 as 52)", function()
	fresh({ kh2sora_music_field = "52" })
	check.eq(row("field").get(env), "052")
	cv.kh2sora_music_field = ""; check.eq(row("field").get(env), "")
	cv.kh2sora_music_set = "tt"; check.eq(row("world").get(env), "tt")
end)

check.run("D-BOSS-32: the intro camera's row says what skips it", function()
	fresh()
	check.eq(M.say(row("bossintro").help, env):find("Any action button skips it", 1, true) ~= nil, true)
end)

check.run("every option of the old page and the six console ones has one place", function()
	fresh()
	local seen, ids = {}, {}
	for _, r in ipairs(rows) do
		check.eq(ids[r.id], nil, "twice: " .. r.id); ids[r.id] = true
		if r.cvar then seen[r.cvar] = true end
		check.eq(#r.label > 0 and #M.say(r.help, env) > 0, true, r.id .. " has words")
		check.eq((r.label .. M.say(r.help, env)):find("kh2sora_", 1, true), nil, r.id .. ": plain words")
		check.eq((r.label .. M.say(r.hint, env) .. (r.button or "") .. M.say(r.help, env)):find("[;=_*@]"), nil, r.id .. ": signs KH2's letters lack (PC or PS2 disc)")
	end
	for _, r in ipairs(HostSet.ROWS) do check.eq(seen[r.switch], true, r.switch) end
	for _, r in ipairs(HostSet.SETTINGS) do check.eq(seen[r.cvar], true, r.cvar) end
	for _, c in ipairs({ "my_keyblade", "crown", "float", "face", "gmod_effects", "cmd_style", "magic_shortcuts", "music", "music_volume", "music_range", "music_set", "music_field", "music_battle",
		"layout", "camera_auto", "boss_intro", "boss_arena", "snd_voice", "snd_gain", "fx_smooth", "fx_bright", "fast_code", "standin_model" }) do check.eq(seen["kh2sora_" .. c], true, c) end
	for _, id in ipairs({ "become", "abilities", "items", "fill" }) do check.eq(ids[id], true, id) end
	local n = 0
	for _, g in ipairs(M.GROUPS) do for i = 2, #g do n = n + 1; check.eq(HostSet.get(g[i]) ~= nil, true, g[i]) end end
	check.eq(n, #HostSet.ROWS, "each switch in one group")
end)

check.run("what is sent: the menu's own commands", function()
	fresh()
	for id, want in pairs({ become = "kh2sora_menu_become 0", crown = "kh2sora_crown 1", lock = "kh2sora_menu_keyblade_lock 1", always = "kh2sora_menu_drive_always 1",
		fill = "kh2sora_menu_drive_fill", feature_pvp = "kh2sora_menu_feature pvp 0", abilities = "kh2sora_abilities menu", items = "kh2sora_items_menu" }) do
		go(id); check.eq(cmd(ev({ confirm = true })), want, id)
	end
	for id, want in pairs({ stance = "kh2sora_menu_stance_range 13", hp = "kh2sora_menu_hp_max 101", valor_level = "kh2sora_menu_form_level valor 6", volume = "kh2sora_music_volume 0.95", fxbright = "kh2sora_fx_bright 95" }) do
		local r = go(id)
		local out = ev((id == "valor_level" or id == "volume" or id == "fxbright") and { left = true } or { right = true })
		check.eq(out.later, true, id .. " waits until it stands still"); check.eq(line(r.args(env, out.set[2])), want, id)
	end
	go("keyblade"); ev({ confirm = true }); ev({ down = true }); check.eq(cmd(ev({ confirm = true })), "kh2sora_menu_keyblade " .. Forms.KEYBLADES[2].set)
	go("shortcut2"); ev({ confirm = true }); ev({ up = true }); check.eq(cmd(ev({ confirm = true })), "kh2sora_menu_shortcuts fire fire thunder cure", "the other three stay")
	go("layout"); ev({ confirm = true }); ev({ down = true }); check.eq(cmd(ev({ confirm = true })), "kh2sora_layout west")
	go("master_blade"); ev({ confirm = true }); check.eq(st.drop.options[st.drop.cur][1], "10", "opens on the chosen one")
end)

check.run("sliders: limits, the bar, shown words", function()
	fresh()
	local hp, vol, stance = row("hp"), row("volume"), row("stance")
	check.eq(M.along(hp, 0), 10); check.eq(M.along(hp, 1), 999); check.eq(M.along(hp, 0.3) % 10, 0); check.near(M.along(vol, 0.5), 0.5, 1e-9)
	check.eq(M.shown(vol, 0.8), "80"); check.eq(M.shown(stance, 12), "12 m"); check.eq(M.shown(hp, 300), "300")
	go("roll"); check.eq(ev({ right = true }).set, nil, "at its end")
	go("hp"); check.eq(ev({ left = true, n = 1000 }).set[2], 10)
	go("hp"); local o = ev({ to = 250 }); check.eq(o.set[2], 250); check.eq(o.sound, nil, "dragging is quiet")
end)

check.run("a guest sees the host's pages grey, with the reason; off = the feature that is missing", function()
	fresh(); env.may_switch, env.may_set = false, false
	for _, r in ipairs(rows) do
		if r.host then
			check.eq(M.why(r, env) ~= nil, true, r.id); go(r.id)
			local o = ev({ confirm = true }); check.eq(o.run, nil, r.id); check.eq(o.sound, "error", r.id)
		end
	end
	check.eq(M.why(row("crown"), env), nil); check.eq(M.banner(5, env), M.WHY_SET); check.eq(M.banner(7, env), M.WHY_SWITCH); check.eq(M.banner(1, env), nil)
	env.may_set = true; check.eq(M.why(row("hp"), env), nil, "an admin"); check.eq(M.why(row("feature_hud"), env), M.WHY_SWITCH)
	fresh({ kh2sora_feature_hud = "0" }); check.eq(M.why(row("items"), env):find("Kingdom Hearts II's screen", 1, true) ~= nil, true); check.eq(M.why(row("look"), env) ~= nil, true)
	fresh(); env.sora = false; check.eq(M.why(row("abilities"), env), "Become Sora first."); check.eq(M.why(row("items"), env), "Become Sora first.")
	fresh(); env.dead = true; check.eq(M.why(row("abilities"), env) ~= nil, true); check.eq(M.why(row("items"), env), nil)
	fresh(); env.no_screen = "not here"; check.eq(M.why(row("abilities"), env), "not here")
	fresh(); check.eq(M.entry(row("world"), "tt", env), "Twilight Town"); env.sets = {}; check.eq(M.entry(row("world"), "tt", env), "None in your build"); check.eq(M.entry(row("field"), "", env), "The world's own song")
	fresh({ kh2sora_keyblade_lock = "1" }); check.eq(M.why(row("keyblade"), env), "The host gives everyone the same Keyblade.")
	fresh({ kh2sora_feature_master = "0" }); check.eq(M.why(row("master_level"), env), nil, "Aerial Dodge without the form uses it"); check.eq(M.why(row("master_blade"), env) ~= nil, true)
	cv.kh2sora_feature_aerialdodge = "0"; check.eq(M.why(row("master_level"), env) ~= nil, true)
end)

check.run("reset: one page, only what differs, only what may be changed", function()
	fresh()
	for _, c in ipairs(M.CATS) do check.eq(#M.reset(rows, c.key, env), 0, c.key .. " untouched") end
	cv.kh2sora_hp_max, cv.kh2sora_stance_range, cv.kh2sora_crown, cv.kh2sora_pvp = "500", "30", "1", "0"
	local o = M.reset(rows, "play", env); check.eq(#o, 2); check.eq(line(o[1]), "kh2sora_menu_stance_range 12"); check.eq(line(o[2]), "kh2sora_menu_hp_max 100")
	check.eq(line(M.reset(rows, "features", env)[1]), "kh2sora_menu_feature pvp 1")
	env.may_set = false; check.eq(#M.reset(rows, "play", env), 0, "a guest"); env.may_set = true
	cv.kh2sora_magic_shortcuts = "cure,cure,cure,cure"; o = M.reset(rows, "abil", env)
	check.eq(#o, 1, "the four lists are one setting"); check.eq(line(o[1]), "kh2sora_magic_shortcuts fire,blizzard,thunder,cure")
	cv.kh2sora_my_keyblade = "20"; o = M.reset(rows, "sora", env)
	check.eq(line(o[1]), "kh2sora_menu_keyblade 00"); check.eq(line(o[2]), "kh2sora_my_keyblade ", "no Keyblade of his own again")
	cv.kh2sora_music_volume = "1.0"; check.eq(#M.reset(rows, "music", env), 0, "the same number")
	st = M.new(); st.cat = 5; check.eq(ev({ reset = true }).run, nil, "asks first"); check.eq(#ev({ reset = true }).run, 2, "then does it")
	ev({ reset = true }); ev({ down = true }); check.eq(ev({ reset = true }).run, nil, "moving on takes it back")
end)

check.run("search: every word, also in the help; empty = the page again", function()
	fresh(); st.query = "lock-on"; check.eq(M.list(st, rows, env)[1].id, "stance")
	st.query = "VALOR level"; check.eq(M.list(st, rows, env)[1].id, "valor_level")
	st.query = "zzz"; check.eq(#M.list(st, rows, env), 0); check.eq(next(ev({ confirm = true, down = true })), nil); check.eq(select(2, M.window(st, {})), 0)
	st.query = "music"; check.eq(#M.list(st, rows, env) > 5, true)
	check.eq(ev({ cancel = true }).close, nil, "first clears the search"); check.eq(st.query, ""); check.eq(ev({ cancel = true }).close, true)
	for _, w in ipairs({ "roll", "health", "camera", "voice", "crown", "shortcut", "drive gauge", "second keyblade" }) do
		st = M.new(); st.query = w; check.eq(#M.list(st, rows, env) > 0, true, w)
	end
end)

check.run("Sora or Roxas: grey with the reason without him in the build", function()
	local r, had = row("character"), cv.kh2sora_character
	cv.kh2sora_character, env.roxas = "roxas", false
	check.eq(M.why(r, env), "Roxas is not in your build. Run Setup again to add him."); check.eq(r.options(env)[2].grey, true); check.eq(r.hint(env), "None in your build")
	env.roxas = true
	check.eq(M.why(r, env), nil); check.eq(r.options(env)[2].grey, false); check.eq(r.get(env), "roxas"); check.eq(table.concat(r.args(env, "sora"), " "), "kh2sora_character sora")
	cv.kh2sora_character = "somebody"; check.eq(r.get(env), "sora")
	cv.kh2sora_character, env.roxas = had, nil
end)

check.run("cursor, pages and scrolling: the cursor's row is always on the screen", function()
	fresh(); ev({ up = true }); check.eq(st.cur, 6, "round"); ev({ down = true }); check.eq(st.cur, 1)
	ev({ prev = true }); check.eq(st.cat, 7); ev({ next = true }); check.eq(st.cat, 1); ev({ cat = 5 }); check.eq(st.cat, 5)
	for c = 1, #M.CATS do
		st = M.new(); st.cat = c
		local list = M.list(st, rows, env)
		for _, dir in ipairs({ "down", "up" }) do
			for _ = 1, #list + 2 do
				ev({ [dir] = true })
				local it = M.items(st, list)
				local a, b = M.window(st, it)
				local h, there = 0, false
				for k = a, b do
					h = h + it[k].h
					if it[k].row and it[k].i == st.cur then there = true end
				end
				check.eq(there, true, "page " .. c .. " row " .. st.cur); check.eq(h <= M.H_PAGE, true, "fits")
			end
		end
	end
end)

check.run("an open list: grey entries cannot be picked, it stays on the screen", function()
	fresh(); go("look"); ev({ confirm = true }); ev({ down = true }); check.eq(ev({ confirm = true }).sound, "error", "not in the build")
	check.eq(st.drop ~= nil, true); ev({ cancel = true }); check.eq(st.drop, nil)
	go("keyblade"); ev({ confirm = true })
	for _ = 1, 30 do ev({ down = true }); check.eq(st.drop.cur >= st.drop.first and st.drop.cur < st.drop.first + M.DROP, true) end
	cv.kh2sora_keyblade_lock = "1"; ev({}); check.eq(st.drop, nil, "locked while it was open")
	go("battle"); ev({ confirm = true }); check.eq(#st.drop.options, 1, "the world's own song")
	fresh(); check.eq(M.say(row("look").help, env):find("Only you see it", 1, true) ~= nil, true); cv.kh2sora_cmd_style = "x"
	check.eq(M.say(row("look").help, env), "Other is not in your build, so you see Twilight Town. Run Setup again to add it.")
	cv.kh2sora_cmd_style = MenuStyle.DEFAULT; env.look_note = "damaged"; check.eq(M.say(row("look").help, env), "damaged")
	local function has00() go("valor_blade"); ev({ confirm = true }); for _, o in ipairs(st.drop.options) do if o[1] == "00" then return true end end return false end
	check.eq(has00(), true); env.kb_on = false; check.eq(has00(), false, "the Kingdom Key only while Keyblades is on")
end)

check.run("every row's texts are texts, whatever the build has", function()
	local had = env.roxas
	for _, there in ipairs({ true, false }) do
		env.roxas = there
		for _, r in ipairs(M.rows()) do
			for _, k in ipairs({ "hint", "help" }) do check.eq(type(M.say(r[k], env)), "string", r.id .. " " .. k) end
		end
	end
	env.roxas = had
end)

check.run("OPTIONS: a short press and a held one", function()
	local s = {}
	check.eq(M.hold(s, true, true, 0), nil); check.eq(M.hold(s, false, true, 0.3), nil); check.eq(M.hold(s, false, false, 0.4), "tap"); check.eq(M.hold(s, false, false, 0.5), nil)
	M.hold(s, true, true, 1); check.eq(M.hold(s, false, true, 1.5), "hold"); check.eq(M.hold(s, false, true, 3), nil, "once"); check.eq(M.hold(s, false, false, 3.1), nil, "letting go is no tap")
	check.eq(M.hold(s, true, false, 4), "tap", "shorter than a frame")
end)

check.run("the Story fight's two sliders: only for a developer, in the page and in the search", function()
	local rows, st = M.rows(), M.new()
	for i, c in ipairs(M.CATS) do if c.key == "play" then st.cat = i end end
	local function ids(env) local t = {}; for _, r in ipairs(M.list(st, rows, env)) do t[r.id] = true end return t end
	local function env(dev) return { dev = dev, str = function() return "1" end, def = function() return "1" end, on = function() return true end, may_set = true, may_switch = true } end
	local t = ids(env(false)); check.eq(t.boss_level or t.sora_level, nil); check.eq(t.sora_level_data and t.boss_ring, true)
	t = ids(env(true)); check.eq(t.boss_level and t.sora_level and t.sora_level_data, true)
	st.query = "story"; t = ids(env(false)); check.eq(t.boss_level or t.sora_level, nil, "not found either")
end)

check.run("who can call a boss: three words, sent as -1, 0 and 1", function()
	fresh({ kh2sora_boss_admins = "-1" })
	local r = row("boss_admins")
	check.eq(r.kind, "list"); check.eq(M.entry(r, r.get(env), env), "Automatic")
	for v, w in pairs({ ["-1"] = "Automatic", ["0"] = "Everyone", ["1"] = "Only admins" }) do
		cv.kh2sora_boss_admins = v
		check.eq(M.entry(r, r.get(env), env), w); check.eq(table.concat(r.args(env, r.get(env)), " "), "kh2sora_menu_boss_admins " .. v)
	end
end)

check.run("the boss arena: the player's own choice, two words; where nothing makes the setting it is grey and sends nothing (D-BOSS-97)", function()
	fresh()
	local r = row("bossarena")
	check.eq(r.label, "Boss arena"); check.eq(r.host, nil); check.eq(r.cat, "screen"); check.eq(r.head, row("bossintro").head, "beside the boss's other one of his own")
	env.may_set, env.may_switch = false, false; check.eq(M.why(r, env), nil, "a guest may")
	check.eq(M.entry(r, r.get(env), env), "Glass platform"); check.eq(line(r.args(env, "0")), "kh2sora_boss_arena 0")
	check.eq(#M.reset(rows, "screen", env), 0, "the start value")
	cv.kh2sora_boss_arena = "0"; check.eq(M.entry(r, r.get(env), env), "Normal map")
	local back = M.reset(rows, "screen", env); check.eq(#back, 1); check.eq(line(back[1]), "kh2sora_boss_arena 1")
	for _, w in ipairs({ "boss", "glass", "arena", "roxas map" }) do
		st = M.new(); st.query = w
		local hit = false; for _, x in ipairs(M.list(st, rows, env)) do hit = hit or x.id == "bossarena" end
		check.eq(hit, true, w)
	end
	-- cl_setmenu.lua's answers for a ConVar that is not there
	local str, def = env.str, env.def
	env.str = function(n) if n == "kh2sora_boss_arena" then return "" end return str(n) end
	env.def = function(n) if n == "kh2sora_boss_arena" then return nil end return def(n) end
	check.eq(M.entry(r, r.get(env), env), "Glass platform"); check.eq(type(M.why(r, env)), "string"); check.eq(#M.reset(rows, "screen", env), 0)
	go("bossarena"); check.eq(cmd(ev({ confirm = true })), nil); check.eq(st.drop, nil)
end)
