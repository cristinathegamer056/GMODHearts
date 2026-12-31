-- core/setmenu.lua: the settings screen's pages, search, reset, cursor and what each option sends.
local check = require("lib.check")
local M, HostSet, Forms, MenuStyle = require("kh2sora.core.setmenu"), require("kh2sora.core.hostset"), require("kh2sora.core.forms"), require("kh2sora.core.menustyle")
local START = { kh2sora_layout = "jp", kh2sora_magic_shortcuts = "fire,blizzard,thunder,cure", kh2sora_keyblade = "00", kh2sora_my_keyblade = "", kh2sora_cmd_style = MenuStyle.DEFAULT,
	kh2sora_roll_level = "4", kh2sora_stance_range = "12", kh2sora_hp_max = "100", kh2sora_mp_max = "300", kh2sora_ap_max = "68", kh2sora_item_uses = "1", kh2sora_magic_level = "3", kh2sora_curaga_full = "1",
	kh2sora_drive_max = "9", kh2sora_music_range = "12", kh2sora_music_volume = "1", kh2sora_snd_gain = "1", kh2sora_fx_bright = "100", kh2sora_standin_model = "a.mdl", kh2sora_valor_keyblade = "30", kh2sora_boss_arena = "1", kh2sora_boss_hints = "1", kh2sora_boss_dark = "1", kh2sora_boss_shadows = "1",
	kh2sora_master_keyblade = "10", kh2sora_final_keyblade = "30", kh2sora_music = "-1", kh2sora_town_music = "1", kh2sora_town_glow = "1", kh2sora_town_effects = "1", kh2sora_town_names = "1", kh2sora_town_shadows = "1", kh2sora_music_set = "", kh2sora_music_field = "", kh2sora_music_battle = "" }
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

check.run("KH2 music: only in boss fights (how it starts), always, off; what is saved is shown as it is", function()
	fresh()
	local r = row("music")
	check.eq(r.kind, "list"); check.eq(r.get(env), "-1")
	local o = {}; for i, c in ipairs(r.options(env)) do o[i] = c[1] .. "=" .. c[2] end
	check.eq(table.concat(o, " | "), "-1=Only in boss fights | 1=Always | 0=Off")
	for v, want in pairs({ ["0"] = "0", ["1"] = "1", ["1.000000"] = "1", ["-1.00"] = "-1", ["0.0"] = "0" }) do cv.kh2sora_music = v; check.eq(r.get(env), want, v) end
	check.eq(line(r.args(env, "0")), "kh2sora_music 0")
	check.eq(M.say(r.help, env):find("claimed", 1, true) ~= nil, true, "the warning stays")
	cv.kh2sora_music = "0"; local back = M.reset(rows, "music", env); check.eq(#back, 1); check.eq(line(back[1]), "kh2sora_music -1")
	cv.kh2sora_feature_music = "0"; check.eq(M.why(r, env) ~= nil, true, "grey while the host has it off")
end)

check.run("D-BOSS-32: the intro camera's row says what skips it", function()
	fresh()
	check.eq(M.say(row("bossintro").help, env):find("Any action button skips them", 1, true) ~= nil, true)
end)

check.run("every option of the old page and the six console ones has one place", function()
	fresh()
	local seen, ids = {}, {}
	for _, r in ipairs(rows) do
		check.eq(ids[r.id], nil, "twice: " .. r.id); ids[r.id] = true
		if r.cvar then seen[r.cvar] = true end
		check.eq(#r.label > 0 and #M.say(r.help, env) > 0, true, r.id .. " has words")
		check.eq(#M.say(r.help, env) <= 235, true, r.id .. ": its help fits the box (cl_setmenu.lua: three lines of about 84 letters; Power Boosts' last word was cut off)")
		check.eq((r.label .. M.say(r.help, env)):find("kh2sora_", 1, true), nil, r.id .. ": plain words")
		check.eq((r.label .. M.say(r.hint, env) .. M.say(r.button, env) .. M.say(r.help, env)):find("[;=_*@]"), nil, r.id .. ": signs KH2's letters lack (PC or PS2 disc)")
	end
	for _, r in ipairs(HostSet.ROWS) do check.eq(seen[r.switch], true, r.switch) end
	for _, r in ipairs(HostSet.SETTINGS) do check.eq(seen[r.cvar], true, r.cvar) end
	for _, c in ipairs({ "my_keyblade", "crown", "float", "face", "gmod_effects", "cmd_style", "magic_shortcuts", "music", "town_music", "music_volume", "music_range", "music_set", "music_field", "music_battle",
		"layout", "camera_auto", "boss_intro", "boss_arena", "boss_shadows", "town_shadows", "town_glow", "town_effects", "town_names", "boss_hints", "snd_voice", "snd_gain", "fx_smooth", "fx_bright", "fast_code", "draw_guard", "standin_model" }) do check.eq(seen["kh2sora_" .. c], true, c) end
	for _, id in ipairs({ "become", "abilities", "items", "fill" }) do check.eq(ids[id], true, id) end
	local n = 0
	for _, g in ipairs(M.GROUPS) do for i = 2, #g do n = n + 1; check.eq(HostSet.get(g[i]) ~= nil, true, g[i]) end end
	check.eq(n, #HostSet.ROWS, "each switch in one group")
end)

check.run("Names of places: the saved 2 and 3 are shown as such, each choice sends its number, anything odd counts as KH2's own", function()
	for v, want in pairs({ ["1"] = "KH2's own picture", ["2"] = "Our Japanese picture", ["3"] = "Plain English text", ["0"] = "Off", ["3.0"] = "Plain English text", ["9"] = "KH2's own picture", x = "KH2's own picture" }) do
		fresh({ kh2sora_town_names = v }); local r = row("townnames"); check.eq(M.entry(r, r.get(env), env), want, v)
	end
	for _, o in ipairs(row("townnames").options(env)) do check.eq(line(row("townnames").args(env, o[1])), "kh2sora_town_names " .. o[1]) end
end)

check.run("Feet on stairs and slopes: our softer way, exactly KH2, off; the console's 3 is shown only while it is chosen", function()
	for v, want in pairs({ ["1"] = "Our softer way", ["2"] = "Exactly as in Kingdom Hearts II", ["0"] = "Off", ["3"] = "Both feet when standing", ["9"] = "Our softer way", x = "Our softer way" }) do
		fresh({ kh2sora_feet = v }); local r = row("feet"); check.eq(M.entry(r, r.get(env), env), want, v); check.eq(#r.options(env), v == "3" and 4 or 3, v)
	end
	for _, o in ipairs(row("feet").options(env)) do check.eq(line(row("feet").args(env, o[1])), "kh2sora_feet " .. o[1]) end
end)

check.run("Name tags: grey with the host's switch off; between the command menu and the own portraits, with a picture of their own; reset; grey beside an older Spike", function()
	local ON = { kh2sora_feature_nametags = "1", kh2sora_feature_hud = "1", kh2sora_nametags = "0", kh2sora_nametag_look = "GLASS" }
	local function open(t)
		fresh(ON); for k, v in pairs(t or {}) do cv[k] = v end
		local d = env.def; env.def = function(n) return n == "kh2sora_nametags" and "1" or n == "kh2sora_nametag_look" and "plate" or d(n) end
	end
	local function sent() local o = {}; for _, c in ipairs(M.reset(rows, "screen", env)) do o[line(c)] = true end; return o end
	open()
	local at = {}
	for i, r in ipairs(rows) do at[r.id] = i end
	check.eq(at.nametags > at.chatup and at.nametag_look == at.nametags + 1 and at.ownface == at.nametag_look + 1, true); check.eq(row("nametags").head, "Name tags")
	check.eq(M.why(row("nametags"), env), nil); check.eq(M.say(row("nametags").hint, env), "in multiplayer")
	check.eq(line(row("nametags").args(env, 1)), "kh2sora_nametags 1"); check.eq(M.entry(row("nametag_look"), row("nametag_look").get(env), env), "Stained glass")
	check.eq(sent()["kh2sora_nametags 1"], true, "reset"); check.eq(sent()["kh2sora_nametag_look plate"], true, "reset")
	open({ kh2sora_nametags = "1", kh2sora_nametag_look = "plate" }); check.eq(sent()["kh2sora_nametags 1"], nil, "nothing to reset"); check.eq(sent()["kh2sora_nametag_look plate"], nil)
	open(); go("nametag_look"); ev({ confirm = true }); check.eq(#st.drop.options, 4); ev({ cancel = true })
	local pics = {}
	for _, it in ipairs(M.items(st, M.list(st, rows, env))) do if it.pic then pics[#pics + 1] = it.pic end end
	check.eq(table.concat(pics, " "), "cmenu nametag")
	open(); env.spike_tags = true
	for _, id in ipairs({ "nametags", "nametag_look" }) do check.eq(M.why(row(id), env), "Spike shows names already: type spike_nametags 0") end
	open(); env.other_mode = true
	for _, id in ipairs({ "nametags", "nametag_look" }) do check.eq(M.why(row(id), env), "Only in Sandbox and in modes made from it.") end
	open({ kh2sora_feature_nametags = "0" })
	st = M.new(); for i, c in ipairs(M.CATS) do if c.key == "screen" then st.cat = i end end
	for _, id in ipairs({ "nametags", "nametag_look" }) do
		check.eq(M.why(row(id), env):find("Names over players", 1, true) ~= nil, true, M.why(row(id), env)); local seen = false
		for _, x in ipairs(M.list(st, rows, env)) do seen = seen or x.id == id end; check.eq(seen, true, "still there: he reads why")
	end
	check.eq(sent()["kh2sora_nametags 1"], nil, "grey: his choice stays")
	local h = HostSet.by_switch("kh2sora_feature_nametags"); check.eq(h.label, "Names over players"); check.eq(HostSet.get("nametags"), h)
end)
check.run("Roxas's Drive Form clothes: a switch of his own, on; not for Sora, grey without them in the build, away with the host's switch", function()
	local function open(t, built)
		fresh({ kh2sora_feature_formclothes = "1", kh2sora_form_clothes = "1", kh2sora_character = "roxas" }); for k, v in pairs(t or {}) do cv[k] = v end
		local d = env.def; env.def = function(n) return n == "kh2sora_form_clothes" and "1" or n == "kh2sora_character" and "sora" or d(n) end
		env.roxas, env.form_clothes = true, built ~= false
	end
	open(); local r = go("form_clothes"); check.eq(r.get(env), 1); check.eq(M.why(r, env), nil)
	check.eq(cmd(ev({ confirm = true })), "kh2sora_form_clothes 0")
	open({ kh2sora_character = "sora" }); check.eq(M.why(row("form_clothes"), env), "Only for Roxas.")
	open(nil, false); check.eq(M.why(row("form_clothes"), env), "Not in your build. Run Setup again to add them.")
	local function sent() local o = {}; for _, c in ipairs(M.reset(rows, "sora", env)) do o[line(c)] = true end; return o end
	open({ kh2sora_form_clothes = "0", kh2sora_character = "sora" }); check.eq(sent()["kh2sora_form_clothes 1"], true, "reset")
	open({ kh2sora_feature_formclothes = "0" }); for _, x in ipairs(M.list(M.new(), rows, env)) do check.eq(x.id ~= "form_clothes", true) end
	check.eq(HostSet.by_switch("kh2sora_feature_formclothes").key, "formclothes")
end)
check.run("Anti Form in the Drive list: on the page of the abilities, off; grey when the host forbids it or the build has none", function()
	local function open(t, built)
		fresh({ kh2sora_feature_drive = "1", kh2sora_feature_anti = "1", kh2sora_feature_antipick = "1", kh2sora_anti_pick = "0" }); for k, v in pairs(t or {}) do cv[k] = v end
		local d = env.def; env.def = function(n) return n == "kh2sora_anti_pick" and "0" or d(n) end
		env.anti_form, env.may_switch = built ~= false, false
	end
	open(); local r = go("anti_pick"); check.eq(r.cat, "abil"); check.eq(r.head, "Drive list"); check.eq(r.get(env), 0); check.eq(M.why(r, env), nil)
	check.eq(cmd(ev({ confirm = true })), "kh2sora_anti_pick 1")
	open({ kh2sora_feature_antipick = "0" }); check.eq(M.why(row("anti_pick"), env), "The host has switched this off (Choosing Anti Form).")
	open({ kh2sora_feature_anti = "0" }); check.eq(M.why(row("anti_pick"), env), "The host has switched this off (Anti Form).")
	open(nil, false); check.eq(M.why(row("anti_pick"), env), "Not in your build. Run Setup again to add it.")
	open({ kh2sora_anti_pick = "1" }); local got = {}; for _, c in ipairs(M.reset(rows, "abil", env)) do got[line(c)] = true end; check.eq(got["kh2sora_anti_pick 0"], true, "reset")
	open(); local found = false; for _, x in ipairs(M.find(rows, "anti drive list", env)) do found = found or x.id == "anti_pick" end; check.eq(found, true)
end)
check.run("Costume: below Character, the worlds and the forms' clothes, grey what the build lacks, away with its switch off", function()
	local ON = { kh2sora_feature_costumes = "1", kh2sora_costume = "none", kh2sora_character = "sora" }
	local function open(t, built)
		fresh(ON); for k, v in pairs(t or {}) do cv[k] = v end
		local d = env.def; env.def = function(n) return n == "kh2sora_costume" and "none" or n == "kh2sora_character" and "sora" or d(n) end
		env.roxas, env.costumes, env.roxas_outfits = true, built or { nm = true, xm = true, tr = true, wi = true }, nil
	end
	open(); local r = go("costume")
	local list, at = M.list(st, rows, env), nil
	for i, x in ipairs(list) do if x == r then at = i end end
	check.eq(list[at - 1].id, "character"); check.eq(r.label, "Costume"); check.eq(M.why(r, env), nil); check.eq(M.entry(r, r.get(env), env), "Normal")
	ev({ confirm = true }); check.eq(#st.drop.options, 11); ev({ down = true }); check.eq(cmd(ev({ confirm = true })), "kh2sora_costume nm")
	open({ kh2sora_costume = "WI" }); check.eq(M.entry(row("costume"), row("costume").get(env), env), "Timeless River")
	open(nil, { nm = true, xm = false, tr = true, wi = true }); go("costume"); ev({ confirm = true }); ev({ down = true }); ev({ down = true })
	check.eq(st.drop.options[st.drop.cur][2], "Christmas Town"); check.eq(st.drop.options[st.drop.cur].grey, true); local out = ev({ confirm = true }); check.eq(out.sound, "error"); check.eq(out.run, nil)
	open(nil, { nm = false, xm = false, tr = false, wi = false }); check.eq(M.why(row("costume"), env), "Not in your build. Run Setup again to add them.")
	open({ kh2sora_character = "roxas" }); check.eq(M.why(row("costume"), env), "Not in your build. Run Setup again to add them.")
	local function sent() local o = {}; for _, c in ipairs(M.reset(rows, "sora", env)) do o[line(c)] = true end; return o end
	open({ kh2sora_costume = "tr" }); check.eq(sent()["kh2sora_costume none"], true, "reset")
	open({ kh2sora_costume = "tr", kh2sora_character = "roxas" }); local o = sent(); check.eq(o["kh2sora_costume none"], true, "reset while it is grey for Roxas"); check.eq(o["kh2sora_character sora"], true)
	open(); check.eq(sent()["kh2sora_costume none"], nil, "nothing to reset")
	open({ kh2sora_feature_costumes = "0", kh2sora_costume = "tr" })
	for _, x in ipairs(M.list(M.new(), rows, env)) do check.eq(x.id ~= "costume", true) end
	for _, x in ipairs(M.find(rows, "costume", env)) do check.eq(x.id ~= "costume", true) end
	check.eq(sent()["kh2sora_costume none"], nil, "the switch off: his choice stays")
end)

check.run("Costume: a Drive Form's clothes, Sora and Roxas each by what his build has", function()
	local SIX = { "valor", "wisdom", "limit", "master", "final", "anti" }
	local function open(t, his, rox)
		fresh({ kh2sora_feature_costumes = "1", kh2sora_costume = "none", kh2sora_character = "sora" }); for k, v in pairs(t or {}) do cv[k] = v end
		env.roxas, env.costumes, env.roxas_outfits = true, his or {}, rox or {}
	end
	local function set(v) local o = {}; for _, k in ipairs(SIX) do o[k] = v end; return o end
	local function grey() local o = {}; for i, x in ipairs(row("costume").options(env)) do o[i] = x.grey and "-" or "+" end; return table.concat(o) end
	open(nil, set(true)); check.eq(grey(), "+----++++++"); check.eq(M.why(row("costume"), env), nil)
	go("costume"); ev({ confirm = true }); ev({ up = true }); check.eq(st.drop.options[st.drop.cur][2], "Anti Form's clothes"); check.eq(cmd(ev({ confirm = true })), "kh2sora_costume anti")
	open({ kh2sora_costume = "Master" }, set(true)); check.eq(M.entry(row("costume"), row("costume").get(env), env), "Master Form's clothes")
	local all = set(true); for _, k in ipairs({ "nm", "xm", "tr", "wi" }) do all[k] = true end
	open({ kh2sora_character = "roxas" }, all, set(true)); check.eq(grey(), "+----++++++"); check.eq(M.why(row("costume"), env), nil); check.eq(row("costume").options(env)[2].grey, "only for Sora")
	open({ kh2sora_character = "roxas", kh2sora_costume = "nm" }, all, set(true)); check.eq(M.entry(row("costume"), row("costume").get(env), env), "Normal", "Roxas does not wear it")
	open({ kh2sora_character = "roxas" }, all, set(false)); check.eq(M.why(row("costume"), env), "Not in your build. Run Setup again to add them.")
	open(nil, { valor = true, nm = true }, {}); check.eq(grey(), "++---+-----")
	for _, q in ipairs({ "form clothes", "outfit", "valor", "anti form" }) do local hit = false; for _, x in ipairs(M.find(rows, q, env)) do hit = hit or x.id == "costume" end; check.eq(hit, true, q) end
end)

check.run("what is sent: the menu's own commands", function()
	fresh()
	for id, want in pairs({ become = "kh2sora_menu_become 0", crown = "kh2sora_crown 1", lock = "kh2sora_menu_keyblade_lock 1", curaga = "kh2sora_menu_curaga_full 0", always = "kh2sora_menu_drive_always 1",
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
	check.eq(row("layout").label, "Control scheme")
	check.eq(M.entry(row("layout"), "jp", env), "Japanese (Circle / B attacks)"); check.eq(M.entry(row("layout"), "west", env), "American (Cross / A attacks)")
	for _, w in ipairs({ "attack", "button", "layout", "japanese", "american", "western", "usa", "control scheme", "circle" }) do
		local got = false; for _, r in ipairs(M.find(rows, w, env)) do got = got or r.id == "layout" end; check.eq(got, true, "found by " .. w)
	end
	for i, r in ipairs(rows) do if r.id == "layout" then check.eq(rows[i - 1].head ~= r.head, true, "the first under its heading") end end
	START.kh2sora_layout_gmod = "west"; fresh(); env.layout = "kh2sora_layout_gmod" -- no controller module: a setting of its own (cl_pad.lua)
	check.eq(row("layout").get(env), "west"); check.eq(line(row("layout").args(env, "jp")), "kh2sora_layout_gmod jp")
	cv.kh2sora_layout_gmod = "jp"; cv.kh2sora_layout = "west"; check.eq(row("layout").get(env), "jp"); go("layout")
	local put = {}; ev({ reset = true }); for _, r in ipairs(ev({ reset = true }).run) do put[line(r)] = true end
	check.eq(put["kh2sora_layout_gmod west"], true, "reset = its own default"); check.eq(put["kh2sora_layout jp"], nil, "the other is not touched"); START.kh2sora_layout_gmod = nil; fresh()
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
	check.eq(M.why(row("crown"), env), nil); check.eq(M.banner(6, env), M.WHY_SET); check.eq(M.banner(8, env), M.WHY_SWITCH); check.eq(M.banner(1, env), nil)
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
	st = M.new(); st.cat = 6; check.eq(ev({ reset = true }).run, nil, "asks first"); check.eq(#ev({ reset = true }).run, 2, "then does it")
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
	fresh(); env.bosses = "roxas=Roxas;axel=Axel"; ev({ up = true }); check.eq(st.cur, 12, "round: the last of its rows, all switches on (12 with the gestures)"); ev({ down = true }); check.eq(st.cur, 1)
	ev({ prev = true }); check.eq(st.cat, 8); ev({ next = true }); check.eq(st.cat, 1); ev({ cat = 5 }); check.eq(st.cat, 5)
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
	local t = ids(env(false)); check.eq(t.boss_level or t.sora_level, nil); check.eq(t.sora_level_data and t.power_boosts and t.boss_ring, true)
	t = ids(env(true)); check.eq(t.boss_level and t.sora_level and t.sora_level_data, true)
	st.query = "story"; t = ids(env(false)); check.eq(t.boss_level or t.sora_level, nil, "not found either")
end)

check.run("the bosses' texts hold for every boss: Axel's ring is said, a level row names no single boss", function()
	fresh()
	check.eq(M.say(row("boss_ring").help, env):find("Data Axel's and Sephiroth's rings always have KH2's size.", 1, true) ~= nil, true)
	for _, id in ipairs({ "boss_level", "sora_level_data", "power_boosts", "boss_max", "boss_admins" }) do
		local t = M.say(row(id).help, env); check.eq(t:find("Roxas'", 1, true) or t:find("Data Roxas", 1, true) or t:find("Axel", 1, true), nil, id)
	end
	check.eq(HostSet.get("bosses").help:find("Roxas", 1, true), nil, "the switch is every boss's")
	check.eq(M.say(row("bossarena").help, { str = function() return "0" end }):find("Axel", 1, true) ~= nil, true, "both arenas are named")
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

check.run("shadows in the boss arena: the player's own, beside the arena; grey on the normal map and where nothing makes the setting (D-BOSS-200)", function()
	fresh()
	local r = row("bossshadows")
	check.eq(r.label, "Shadows in the boss arena"); check.eq(r.host, nil); check.eq(r.cat .. r.head, row("bossarena").cat .. row("bossarena").head)
	local at = {}; for i, x in ipairs(rows) do at[x.id] = i end; check.eq(at.bossshadows, at.bossarena + 2, "under it and the dark round the fire")
	env.may_set, env.may_switch = false, false; check.eq(M.why(r, env), nil, "a guest may")
	go("bossshadows"); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_shadows 0")
	check.eq(#M.reset(rows, "screen", env), 0, "the start value")
	cv.kh2sora_boss_shadows = "0"; go("bossshadows"); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_shadows 1")
	local back = M.reset(rows, "screen", env); check.eq(#back, 1); check.eq(line(back[1]), "kh2sora_boss_shadows 1")
	for _, w in ipairs({ "shadow", "boss", "slow" }) do
		st = M.new(); st.query = w
		local hit = false; for _, x in ipairs(M.list(st, rows, env)) do hit = hit or x.id == "bossshadows" end
		check.eq(hit, true, w)
	end
	cv.kh2sora_boss_arena = "0"; check.eq(type(M.why(r, env)), "string")
	env.town_here = true; check.eq(M.why(r, env), nil, "the hidden arena there is always the boss's own"); env.town_here = nil
	local sent = {}; for _, c in ipairs(M.reset(rows, "screen", env)) do sent[line(c)] = true end
	check.eq(sent["kh2sora_boss_shadows 1"] and sent["kh2sora_boss_arena 1"], true, "a reset takes them back also while the row is grey")
	cv.kh2sora_boss_arena = "1"
	local def = env.def
	env.def = function(n) if n == "kh2sora_boss_shadows" then return nil end return def(n) end
	check.eq(type(M.why(r, env)), "string"); check.eq(#M.reset(rows, "screen", env), 0, "no such setting: nothing to send")
end)

check.run("the dark round Data Axel's fire: the player's own, right under the arena; grey while the boss's own arena is chosen (D-BOSS-218)", function()
	fresh()
	local r = row("bossdark")
	check.eq(r.label, "Dark around Data Axel's fire"); check.eq(r.host, nil); check.eq(r.cat .. r.head, row("bossarena").cat .. row("bossarena").head)
	local at = {}; for i, x in ipairs(rows) do at[x.id] = i end; check.eq(at.bossdark, at.bossarena + 1, "right under it")
	env.may_set, env.may_switch = false, false
	check.eq(M.why(r, env):find("Normal map", 1, true) ~= nil, true, "the reason names the way out"); go("bossdark"); check.eq(cmd(ev({ confirm = true })), nil)
	cv.kh2sora_boss_arena = "0"; check.eq(M.why(r, env), nil, "a guest may")
	go("bossdark"); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_dark 0"); cv.kh2sora_boss_dark = "0"; go("bossdark"); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_dark 1")
	cv.kh2sora_boss_arena = "1"
	local back = M.reset(rows, "screen", env); check.eq(#back, 1); check.eq(line(back[1]), "kh2sora_boss_dark 1", "a reset takes it back also while the row is grey")
	for _, w in ipairs({ "axel", "fire", "dark", "flags" }) do
		st = M.new(); st.query = w
		local hit = false; for _, x in ipairs(M.list(st, rows, env)) do hit = hit or x.id == "bossdark" end
		check.eq(hit, true, w)
	end
	local def = env.def
	env.def = function(n) if n == "kh2sora_boss_dark" then return nil end return def(n) end
	check.eq(type(M.why(r, env)), "string"); check.eq(#M.reset(rows, "screen", env), 0, "no such setting: nothing to send")
end)

check.run("the boss arena: the player's own choice, two words; where nothing makes the setting it is grey and sends nothing (D-BOSS-97)", function()
	fresh()
	local r = row("bossarena")
	check.eq(r.label, "Boss arena"); check.eq(r.host, nil); check.eq(r.cat, "screen"); check.eq(r.head, row("bossintro").head, "beside the boss's other one of his own")
	env.may_set, env.may_switch = false, false; check.eq(M.why(r, env), nil, "a guest may")
	check.eq(M.say(r.help, env):find("a boss fight", 1, true) ~= nil, true, "not Roxas' alone: every boss has his own arena")
	check.eq(M.say(r.help, env):find("In the hidden arena you always see the boss's own arena.", 1, true) ~= nil, true)
	check.eq(M.entry(r, r.get(env), env), "Boss's own arena"); check.eq(line(r.args(env, "0")), "kh2sora_boss_arena 0")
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
	check.eq(M.entry(r, r.get(env), env), "Boss's own arena"); check.eq(type(M.why(r, env)), "string"); check.eq(#M.reset(rows, "screen", env), 0)
	go("bossarena"); check.eq(cmd(ev({ confirm = true })), nil); check.eq(st.drop, nil)
end)

check.run("Twilight Town plays its music: right under KH2 music, his own; grey with the reason while KH2 music is off or plays everywhere", function()
	fresh()
	local r = row("townmusic")
	check.eq(r.label, "Twilight Town plays its music"); check.eq(r.kind, "check"); check.eq(r.host, nil); check.eq(r.get(env), 1, "how it starts")
	local at = {}; for i, x in ipairs(rows) do at[x.id] = i end; check.eq(at.townmusic, at.music + 1)
	check.eq(M.say(r.help, env), "Only on the Twilight Town map and while you are Sora, also when KH2 music plays only in boss fights. Videos and streams with it can be claimed or muted.")
	env.may_set, env.may_switch = false, false; check.eq(M.why(r, env), nil, "a guest may")
	go("townmusic"); check.eq(cmd(ev({ confirm = true })), "kh2sora_town_music 0")
	for v, why in pairs({ ["0"] = "KH2 music is off.", ["0.0"] = "KH2 music is off.", ["1"] = "KH2 music plays everywhere.", ["1.000000"] = "KH2 music plays everywhere." }) do
		cv.kh2sora_music = v; check.eq(M.why(r, env), why, v); go("townmusic"); check.eq(ev({ confirm = true }).run, nil, v)
	end
	cv.kh2sora_music, cv.kh2sora_town_music = "0", "0"
	local sent = {}; for _, c in ipairs(M.reset(rows, "music", env)) do sent[line(c)] = true end
	check.eq(sent["kh2sora_music -1"] and sent["kh2sora_town_music 1"], true, "a reset takes both back, also while the row is grey")
	fresh({ kh2sora_feature_music = "0" }); check.eq(M.why(r, env) ~= nil, true, "the host's switch")
	fresh(); st.query = "twilight"; local hit; for _, x in ipairs(M.list(st, rows, env)) do hit = hit or x.id == "townmusic" end; check.eq(hit, true)
end)

check.run("the soft glow in Twilight Town: his own, beside its shadows, a guest may", function()
	fresh()
	local r = row("townglow")
	check.eq(r.label, "Soft glow in Twilight Town"); check.eq(r.host, nil); check.eq(r.cat, row("townshadows").cat); check.eq(r.get(env), 1)
	env.may_set, env.may_switch = false, false; check.eq(M.why(r, env), nil)
	go("townglow"); check.eq(cmd(ev({ confirm = true })), "kh2sora_town_glow 0")
	go("townfx"); check.eq(cmd(ev({ confirm = true })), "kh2sora_town_effects 0")
	cv.kh2sora_town_glow = "0"; go("townglow"); check.eq(cmd(ev({ confirm = true })), "kh2sora_town_glow 1")
end)

check.run("shadows in Twilight Town: his own, on the page Screen and controls, also away from the town", function()
	fresh()
	local r = row("townshadows")
	check.eq(r.label, "Shadows in Twilight Town"); check.eq(r.kind, "check"); check.eq(r.host, nil); check.eq(r.cat, row("bossshadows").cat); check.eq(r.get(env), 1)
	env.may_set, env.may_switch = false, false; check.eq(M.why(r, env), nil, "a guest may")
	go("townshadows"); check.eq(cmd(ev({ confirm = true })), "kh2sora_town_shadows 0")
	cv.kh2sora_town_shadows = "0"; go("townshadows"); check.eq(cmd(ev({ confirm = true })), "kh2sora_town_shadows 1")
	local back = M.reset(rows, "screen", env); check.eq(#back, 1); check.eq(line(back[1]), "kh2sora_town_shadows 1")
	fresh(); st.query = "twilight"; local hit; for _, x in ipairs(M.list(st, rows, env)) do hit = hit or x.id == "townshadows" end; check.eq(hit, true)
end)

check.run("docs/SETTINGS.md names every setting the menu has", function()
	fresh()
	local names = {} -- a table row's names; `_limit` after `kh2sora_feature_wisdom` = kh2sora_feature_limit
	for l in io.lines("docs/SETTINGS.md") do
		local first = nil
		for n in (l:match("^| ([^|]+) |") or ""):gmatch("`([%w_]+)`") do
			if n:sub(1, 8) == "kh2sora_" then first = n; names[#names + 1] = { n } else names[#names + 1] = { n, first } end
		end
	end
	local function has(cvar)
		for _, n in ipairs(names) do
			local head = cvar:sub(1, -#n[1] - 1)
			if n[1] == cvar or n[2] and cvar:sub(-#n[1]) == n[1] and n[2]:sub(1, #head + 1) == head .. "_" then return true end
		end
	end
	local miss, dev = {}, {} -- the developer rows (story fights) are not for players
	for _, r in ipairs(rows) do if r.dev and r.cvar then dev[r.cvar] = true end end
	for _, r in ipairs(rows) do if r.cvar and not dev[r.cvar] and not has(r.cvar) then miss[#miss + 1] = r.cvar end end
	for _, r in ipairs(HostSet.ROWS) do if not has(r.switch) then miss[#miss + 1] = r.switch end end
	for _, r in ipairs(HostSet.SETTINGS) do if not dev[r.cvar] and not has(r.cvar) then miss[#miss + 1] = r.cvar end end
	check.eq(#names > 60, true); check.eq(has("kh2sora_feature_nothing"), nil)
	check.eq(table.concat(miss, " "), "", "not in docs/SETTINGS.md")
end)

check.run("the Twilight Town map: a switch of the host's under Screen and music; the Sandlot's day comes and goes with it", function()
	fresh({ kh2sora_feature_town = "0" })
	local r = row("feature_town")
	check.eq(r.label, "Twilight Town map"); check.eq(r.head, "Screen and music"); check.eq(r.cat, "features"); check.eq(r.host, "switch"); check.eq(r.get(env), 0)
	check.eq(M.say(r.help, env), "Kingdom Hearts II's Twilight Town on its own map, built from each player's own game. Off: only a plain floor there. Other maps never change.")
	go("feature_town"); check.eq(cmd(ev({ confirm = true })), "kh2sora_menu_feature town 1")
	local function day() for _, x in ipairs(M.list({ cat = 6, query = "", cur = 1, first = 1 }, rows, env)) do if x.id == "town_day" then return true end end return false end
	check.eq(day(), false); cv.kh2sora_feature_town = "1"; check.eq(day(), true)
	env.may_switch = false; check.eq(M.why(r, env), M.WHY_SWITCH); env.may_switch = true
end)

check.run("the Sandlot's day: a host's list on the page Gameplay; grey where it cannot be changed, with the reason; not there while the town is switched off", function()
	fresh({ kh2sora_town_day = "0", kh2sora_feature_town = "1" })
	env.town_here, env.town_days = true, "0 1"
	local r = row("town_day")
	check.eq(r.label, "The Sandlot"); check.eq(r.cat, "play"); check.eq(r.host, true); check.eq(r.kind, "list")
	check.eq(M.say(r.help, env), "The day of the Struggle has the stage in the middle. For everyone on the server.")
	local o = {}; for i, c in ipairs(r.options(env)) do o[i] = c[1] .. "=" .. c[2] end
	check.eq(table.concat(o, " | "), "0=Normal day | 1=Day of the Struggle"); check.eq(r.get(env), "0"); check.eq(M.why(r, env), nil)
	go("town_day"); ev({ confirm = true }); ev({ down = true }); check.eq(cmd(ev({ confirm = true })), "kh2sora_menu_town_day 1")
	cv.kh2sora_town_day = "1"; check.eq(r.get(env), "1"); local sent = {}; for _, c in ipairs(M.reset(rows, "play", env)) do sent[line(c)] = true end; check.eq(sent["kh2sora_menu_town_day 0"], true, "a reset")
	local function grey(why) check.eq(M.why(r, env), why); go("town_day"); check.eq(ev({ confirm = true }).run, nil, why); for _, c in ipairs(M.reset(rows, "play", env)) do check.eq(line(c):find("town_day", 1, true), nil) end end
	env.boss_fight = true; grey("Not during a fight."); env.boss_fight = nil; env.duel = true; grey("Not during a fight."); env.duel = false; env.others_fight = true; grey("Not during a fight."); env.others_fight = false
	env.town_days = "0"; grey("Not in the server's build. Run Setup again."); env.town_days = "1"; grey("Not in the server's build. Run Setup again.")
	env.town_here = false; grey("Only on the Twilight Town map."); env.town_here, env.town_days = nil, nil; grey("Only on the Twilight Town map.")
	env.town_here, env.town_days, env.may_set = true, "0 1", false; grey(M.WHY_SET); env.may_set = true
	cv.kh2sora_feature_town = "0"; for _, x in ipairs(M.list({ cat = 6, query = "", cur = 1, first = 1 }, rows, env)) do check.eq(x.id == "town_day", false) end
end)

-- Sephiroth plan Task 19 (decided, 2026-12-26): three extras of ours, each off at the start, each with its own row
check.run("the extras of Sephiroth's fight: three rows beside the start scene's, off; not there while the host has no Sephiroth; the camera grey without the scene", function()
	local OFF = { kh2sora_boss_entrance = "kh2", kh2sora_boss_feathers = "0", kh2sora_boss_mood = "0", kh2sora_boss_intro = "1" }
	local function open(t) fresh(OFF); for k, v in pairs(t or {}) do cv[k] = v end; local d = env.def; env.def = function(n) return OFF[n] or d(n) end end
	open(); local at = {}; for i, r in ipairs(rows) do at[r.id] = i end
	check.eq(at.bossentrance, at.bossintro + 1); check.eq(at.bossfeathers, at.bossentrance + 1); check.eq(at.bossmood, at.bossfeathers + 1)
	for _, id in ipairs({ "bossentrance", "bossfeathers", "bossmood" }) do
		local r = row(id); check.eq(r.cat, "screen"); check.eq(r.host, nil); check.eq(r.head, row("bossintro").head); check.eq(M.why(r, env), nil)
		check.eq((r.label .. r.help):find("Sephiroth", 1, true) ~= nil, true); check.eq(r.help:find("Not from Kingdom Hearts II", 1, true) ~= nil, true, id); check.eq(r.help:find("Only on your own screen", 1, true) ~= nil, true, id)
		open({ kh2sora_feature_sephiroth = "0" }); local seen = false; for _, x in ipairs(M.list(go("bossintro") and st, rows, env)) do seen = seen or x.id == id end; check.eq(seen, false); open()
	end
	local e, f, m = row("bossentrance"), row("bossfeathers"), row("bossmood")
	check.eq(M.entry(e, e.get(env), env), "KH2's own"); check.eq(line(e.args(env, "own")), "kh2sora_boss_entrance own"); check.eq(f.get(env), 0); check.eq(line(f.args(env, 1)), "kh2sora_boss_feathers 1")
	local o = {}; for i, c in ipairs(m.options(env)) do o[i] = c[1] .. "=" .. c[2] end; check.eq(table.concat(o, " | "), "0=Off | 1=Song and room | 2=Only the song | 3=Only the room"); check.eq(line(m.args(env, "3")), "kh2sora_boss_mood 3")
	for v, want in pairs({ ["1.0"] = "1", ["9"] = "0", x = "0", ["2"] = "2" }) do cv.kh2sora_boss_mood = v; check.eq(m.get(env), want, v) end
	open({ kh2sora_boss_intro = "0" }); check.eq(type(M.why(row("bossentrance"), env)), "string"); check.eq(M.why(row("bossmood"), env), nil)
	open({ kh2sora_boss_entrance = "own", kh2sora_boss_feathers = "1", kh2sora_boss_mood = "2" }); local sent = {}; for _, c in ipairs(M.reset(rows, "screen", env)) do sent[line(c)] = true end
	check.eq(sent["kh2sora_boss_entrance kh2"] and sent["kh2sora_boss_feathers 0"] and sent["kh2sora_boss_mood 0"], true, "reset")
end)
