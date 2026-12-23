-- The GMODHearts settings screen: which option stands on which page, what it shows and sends, the search, the reset, the cursor.
-- Pure: no GMod globals (glue and drawing: cl_setmenu.lua; tests/test_setmenu.lua). Every row calls the menu commands that were
-- there before (kh2sora_menu_*) or sets the player's own ConVar, so saved choices stay what they are.
-- Plan and the user's answers: our notes.
--   SetMenu.CATS = { { key, label, host } .. }
--   SetMenu.rows() -> { row .. }     row = { id, cat, head, label, hint, help, kind, cvar, need, host, .. }
--     kind "check" (value 0 | 1), "slider" (lo, hi, step, drag, unit), "list" (options(env) -> { { value, label, grey } .. }), "button"
--     row.get(env) -> value           row.args(env, value) -> { command, arg .. }        row.hint / help = a text or fn(env)
--   env = { str(cvar), def(cvar), may_switch, may_set, sora, held (his Keyblade now | nil), kb_on, blades, looks = { { key, label, here } },
--           sets, field, battle = { { id, name } } (music), models = { { value, label } }, form_blades(key) | nil, look_note | nil }
--   SetMenu.why(row, env) -> nil | why it cannot be changed now
--   SetMenu.reset(rows, cat key, env) -> { { command, arg .. } .. }   what differs from the mod's start values and may be changed
--   SetMenu.find(rows, query, env) -> { row .. }      every word in the label, the hint, the help or the page's name
--   SetMenu.new() -> st;  SetMenu.list(st, rows, env) -> the rows shown;  SetMenu.items(st, list) -> { { head | row | pic, i, h } .. }
--   SetMenu.window(st, items) -> first, last          whole items only, the cursor's always among them
--   SetMenu.route(st, rows, env, ev) -> out           ev: up down left right prev next confirm cancel reset shut, wheel, hover (a row),
--     cat (a page's number), drop (an entry of the open list), n = steps at once, to = a slider's new value
--     out = { run = { command .. } | nil, sound, close, set = { row, value }, later = send it when it stands still }
--   SetMenu.hold(st, new, held, now) -> "tap" | "hold" | nil      one button with two meanings
local HostSet, Forms, MenuStyle, Magic, Character
if include then
	Character = include("kh2sora/core/character.lua")
	HostSet, Forms = include("kh2sora/core/hostset.lua"), include("kh2sora/core/forms.lua")
	MenuStyle, Magic = include("kh2sora/core/menustyle.lua"), include("kh2sora/core/magic.lua")
else
	Character = require("kh2sora.core.character")
	HostSet, Forms = require("kh2sora.core.hostset"), require("kh2sora.core.forms")
	MenuStyle, Magic = require("kh2sora.core.menustyle"), require("kh2sora.core.magic")
end

local SetMenu = {}

SetMenu.CATS = {
	{ key = "sora", label = "Sora" },
	{ key = "abil", label = "Abilities, items and magic" },
	{ key = "screen", label = "Screen and controls" },
	{ key = "music", label = "Music and sound" },
	{ key = "play", label = "Gameplay", host = true },
	{ key = "drive", label = "Drive Forms", host = true },
	{ key = "features", label = "Features on / off", host = true },
}
SetMenu.HOLD = 0.5 -- s OPTIONS is held for the settings (decided, 2026-12-19: about half a second)
SetMenu.H_ROW, SetMenu.H_HEAD, SetMenu.H_PIC, SetMenu.H_PAGE = 62, 44, 290, 640 -- heights on a 1080 screen
SetMenu.DROP = 10 -- entries of an open list on the screen at once

-- the host's switches under small headings; tests/test_setmenu.lua: every HostSet.ROWS key in exactly one group
SetMenu.GROUPS = {
	{ "Screen and music", "hud", "music" },
	{ "Drive Forms", "drive", "master", "wisdom", "limit", "final", "anti", "formroot" },
	{ "Moving and guarding", "aerialdodge", "ledge", "guardface" },
	{ "Keyblades and abilities", "keyblades", "abilities_a", "abilities_b", "abilities_c", "support" },
	{ "Magic and items", "magic", "magic2", "reflectrepel", "mpabil", "formmagic", "items" },
	{ "Players and weapons", "duel", "pvp", "weapons" },
	{ "Bosses", "bosses" }, -- plan 2 Task 7
	{ "Speed", "fastcode" },
}

local function num(env, cvar) return tonumber(env.str(cvar)) or 0 end
local function isOn(env) return function(cvar) return num(env, cvar) ~= 0 end end
local function text(n) return string.format("%.10g", n) end -- 0.8, not 0.80000001

local function blades(env)
	local o = {}
	for i, r in ipairs(env.blades or {}) do o[i] = { r.set, r.name, hint = string.format("Strength %d, Magic %d", r.str or 0, r.mag or 0) } end
	return o
end
local function serverSet(env) return string.lower(env.str("kh2sora_keyblade")) end
local function shortcuts(env) return Magic.shortcuts(env.str("kh2sora_magic_shortcuts"), isOn(env)("kh2sora_feature_magic2")) end

function SetMenu.rows()
	local R, cat, head = {}, nil, nil
	local function page(c, h) cat, head = c, h end
	local function add(kind, id, label, r)
		r.kind, r.id, r.label, r.cat, r.head = kind, id, label, cat, head
		R[#R + 1] = r
		return r
	end
	local function own(kind, id, label, cvar, r) -- one ConVar, set by itself or by the command r.cmd
		r.cvar = cvar
		r.get = kind == "check" and function(env) return num(env, cvar) ~= 0 and 1 or 0 end or function(env) return num(env, cvar) end
		r.args = function(_, v) return { r.cmd or cvar, text(v) } end
		return add(kind, id, label, r)
	end

	page("sora")
	add("check", "become", "Become Sora", { help = "Turns you into Sora, or back.",
		get = function(env) return env.sora and 1 or 0 end, args = function(_, v) return { "kh2sora_menu_become", text(v) } end })
	add("list", "character", "Character", { cvar = "kh2sora_character",
		hint = function(env) return not env.roxas and "None in your build" or nil end,
		help = "Who you look and sound like. Roxas has all of Sora's moves and Drive Forms. Only for you, and everyone sees it.",
		get = function(env) return Character.clean(env.str("kh2sora_character")) end,
		options = function(env)
			local o = {}
			for i, c in ipairs(Character.LIST) do o[i] = { c[1], c[2], grey = c[1] == "roxas" and not env.roxas } end
			return o
		end,
		args = function(_, v) return { "kh2sora_character", v } end,
		why = function(env) return not env.roxas and "Roxas is not in your build. Run Setup again to add him." or nil end })
	add("list", "keyblade", "Keyblade", { need = "keyblades", cvar = "kh2sora_my_keyblade", options = blades,
		help = "Your Keyblade, one of 24. Each has its own strength, reach, sounds and ability. Only for you.",
		get = function(env)
			if env.kb_on and env.sora and env.held then return env.held end
			local s = string.lower(env.str("kh2sora_my_keyblade"))
			return s ~= "" and s or serverSet(env)
		end,
		args = function(_, v) return { "kh2sora_menu_keyblade", v } end,
		why = function(env) return isOn(env)("kh2sora_keyblade_lock") and "The host gives everyone the same Keyblade." or nil end,
		back = function(env) return { { "kh2sora_menu_keyblade", serverSet(env) }, { "kh2sora_my_keyblade", "" } } end }) -- none of his own again
	own("check", "crown", "Wear the crown", "kh2sora_crown", { help = "The little crown on Sora's head." })
	own("check", "float", "Sora floats when beaten", "kh2sora_float", { help = "As on Kingdom Hearts II's Game Over screen. Off: he falls as a ragdoll. Only for you, and everyone sees it." })
	own("check", "face", "Sora's face moves", "kh2sora_face", { hint = "blinks and speaks", help = "Sora blinks, and his mouth moves when he speaks." })

	page("abil")
	add("button", "abilities", "Abilities", { need = "hud", button = "Open the ability screen", leaves = true,
		help = "Kingdom Hearts II's ability screen: choose which abilities Sora uses.", args = function() return { "kh2sora_abilities", "menu" } end,
		why = function(env) return not env.sora and "Become Sora first." or env.dead and "Not while Sora is down." or env.no_screen or nil end })
	add("button", "items", "Items", { need = "items", button = "Choose your items", leaves = true,
		help = "What is in your eight item slots. A change counts from your next respawn.", args = function() return { "kh2sora_items_menu" } end,
		why = function(env) return not env.sora and "Become Sora first." or nil end })
	head = "Magic shortcuts"
	for i, b in ipairs({ "Triangle / Y", "Square / X", "Cross / A", "Circle / B" }) do
		add("list", "shortcut" .. i, b, { need = "magic", cvar = "kh2sora_magic_shortcuts",
			help = "The spell this button casts while you hold L1 (Xbox: LB) or your shortcut key. Only for you.",
			get = function(env) return shortcuts(env)[i] or "none" end,
			options = function(env)
				local o = {}
				for k, s in ipairs(Magic.spells(isOn(env)("kh2sora_feature_magic2"))) do o[k] = { s, Magic.name(s, 1) } end
				o[#o + 1] = { "none", "none" }
				return o
			end,
			args = function(env, v)
				local l, a = shortcuts(env), { "kh2sora_menu_shortcuts" }
				for k = 1, 4 do a[k + 1] = k == i and v or l[k] or "none" end
				return a
			end,
			back = function(env) return i == 1 and { { "kh2sora_magic_shortcuts", env.def("kh2sora_magic_shortcuts") } } or {} end })
	end

	page("screen", "Command menu")
	add("list", "look", "Look", { need = "hud", cvar = "kh2sora_cmd_style", pic = true,
		hint = function(env) return #(env.looks or {}) .. " looks" end,
		help = function(env)
			local k = string.lower(env.str("kh2sora_cmd_style"))
			for _, l in ipairs(env.looks or {}) do
				if l.key == k and not l.here then return l.label .. " is not in your build, so you see Twilight Town. Run Setup again to add it." end
			end
			return env.look_note or "The look of the command menu. Only you see it. A grey look is not in your build: run Setup again to add it."
		end,
		get = function(env)
			local k = string.lower(env.str("kh2sora_cmd_style"))
			return MenuStyle.get(k) and k or MenuStyle.DEFAULT
		end,
		options = function(env)
			local o = {}
			for i, l in ipairs(env.looks or {}) do o[i] = { l.key, l.label, grey = not l.here } end
			return o
		end,
		args = function(_, v) return { "kh2sora_menu_cmd_style", v } end })
	own("check", "chatup", "Chat above the command menu", "kh2sora_chat_up",
		{ help = "Moves Garry's Mod's own chat box up while the Kingdom Hearts II HUD is shown, so the two do not cover each other." })
	head = "Own portraits"
	own("check", "ownface", "Use own portraits", "kh2sora_own_portraits", { need = "hud", hint = "if there are any in the folder",
		help = "Shows your own pictures of Sora and Roxas at the health bar. They go into a folder, and the readme there says how. Only on your own screen." })
	add("button", "ownreload", "Own portraits changed?", { need = "hud", button = "Reload own portraits", words = "Reload own portraits",
		help = "Reads the folder again after you have put in or changed a picture.", args = function() return { "kh2sora_portraits_reload" } end })
	add("button", "ownfolder", "The folder for them", { need = "hud", button = "Show where it is", words = "Show the portrait folder",
		help = "In Steam, right-click Garry's Mod, then Manage, then Browse local files. There open garrysmod, data, kh2sora, portrait. The button writes this into the chat.", args = function() return { "kh2sora_portraits_folder" } end })
	head = "Effects"
	own("check", "gmodfx", "Garry's Mod screen effects as Sora", "kh2sora_gmod_effects",
		{ help = "The red flash when hurt, colour fades, and everything from Garry's Mod's own effects menu. Kingdom Hearts II has none of them." })
	own("check", "smear", "Smeared picture as in KH2", "kh2sora_screen_smear",
		{ help = "At a Drive, a Quick Run and some of the fight's moves the picture smears for a moment. Turn it off if it makes you dizzy. Only on your own screen." })
	own("check", "limitdim", "Darker map during a Limit or Drive", "kh2sora_limit_dim",
		{ help = "Kingdom Hearts II darkens the place while one of Limit Form's attacks runs and while you change into a form. Only on your own screen." })
	own("check", "smooth", "Smoother KH2 effects", "kh2sora_fx_smooth",
		{ help = "Draws Kingdom Hearts II's effects between their own 30 steps a second. Off is how the game looks." })
	own("slider", "fxbright", "Brightness of the light effects", "kh2sora_fx_bright", { lo = 40, hi = 100, step = 5,
		help = "100 is as in Kingdom Hearts II. Lower it if bright maps blind you. Only on your own screen." })
	own("check", "fastcode", "More room for fast code", "kh2sora_fast_code",
		{ help = "Makes Kingdom Hearts II's effects run much faster. It counts for all your addons. Switch it off if another addon has trouble. Only for the 64-bit Garry's Mod." })
	add("list", "standin", "Model for Soras without a build", { cvar = "kh2sora_standin_model",
		help = "Without Kingdom Hearts II's files on this PC you see every Sora as this model.",
		get = function(env) return env.str("kh2sora_standin_model") end, options = function(env) return env.models or {} end,
		args = function(_, v) return { "kh2sora_standin_model", v } end })
	head = "Controls and camera"
	add("list", "layout", "Attack and confirm button", { cvar = "kh2sora_layout",
		help = "Circle attacks and Cross jumps, as in the Japanese game, or the other way round, as in the Western one. Xbox: B and A.",
		get = function(env) return string.lower(env.str("kh2sora_layout")) == "west" and "west" or "jp" end,
		options = function() return { { "jp", "Circle / B" }, { "west", "Cross / A" } } end,
		args = function(_, v) return { "kh2sora_layout", v } end })
	own("check", "camera", "Camera follows by itself", "kh2sora_camera_auto",
		{ help = "The camera turns behind Sora by itself while you run. Off: only you turn it." })
	head = "Boss fights" -- each player's own (the host's are on the page Gameplay)
	-- cl_arena.lua makes and reads the setting
	add("list", "bossarena", "Boss arena", { cvar = "kh2sora_boss_arena", words = "bosses floor stage",
		help = "Where you see the fight against Roxas: on Kingdom Hearts II's stained glass in the dark, or on the map you are on. It works at once, also in the middle of a fight. Only on your own screen.",
		why = function(env) return env.def("kh2sora_boss_arena") == nil and "This version has no glass platform." or nil end,
		get = function(env) return tonumber(env.str("kh2sora_boss_arena")) == 0 and "0" or "1" end,
		options = function() return { { "1", "Glass platform" }, { "0", "Normal map" } } end,
		args = function(_, v) return { "kh2sora_boss_arena", v } end })
	own("check", "bossintro", "Camera shot when a boss fight starts", "kh2sora_boss_intro",
		{ help = "A short look at the boss before he attacks. Any action button skips it. Only for you." })

	page("music", "Music")
	own("check", "music", "KH2 music", "kh2sora_music", { need = "music", hint = "can be claimed in videos",
		help = "Field and battle music from your own Kingdom Hearts II. Videos and streams with it can be claimed or muted: leave it off when you record." })
	own("slider", "volume", "Music volume", "kh2sora_music_volume", { need = "music", lo = 0, hi = 1, step = 0.05, percent = true,
		help = "100 is Kingdom Hearts II's own level." })
	own("slider", "musicrange", "Battle music from", "kh2sora_music_range", { need = "music", lo = 3, hi = 50, unit = " m",
		help = "How near an enemy must be for the battle music. 12 is Kingdom Hearts II's own distance. Only for you." })
	local function songs(id, label, cvar, list, first, help)
		add("list", id, label, { need = "music", cvar = cvar, help = help,
			get = function(env)
				local v = env.str(cvar):gsub("^%d%d?$", function(x) return ("%03d"):format(x) end) -- GMod saves 066 as 66
				return v == "" and not first and env[list] and env[list][1] and env[list][1].id or v
			end,
			options = function(env)
				local o = first and { { "", first } } or {}
				for _, s in ipairs(env[list] or {}) do o[#o + 1] = { s.id, s.name } end
				return o
			end,
			args = function(_, v) return { cvar, v } end })
	end
	songs("world", "World", "kh2sora_music_set", "sets", nil, "The world whose music you hear. Only the worlds in your build are listed.")
	songs("field", "Field song", "kh2sora_music_field", "field", "The world's own song", "Any song for walking around. The same song in both plays on through a fight.")
	songs("battle", "Battle song", "kh2sora_music_battle", "battle", "The world's own song", "Any song for fights. The same song in both plays on through a fight.")
	head = "Sound"
	own("check", "voice", "Sora's voice", "kh2sora_snd_voice", { help = "Sora's voice from your own Kingdom Hearts II." })
	own("slider", "gain", "Volume of Sora's sounds", "kh2sora_snd_gain", { lo = 0, hi = 1, step = 0.05, percent = true, help = "Steps, swings, hits and Sora's voice." })

	page("play", "Moving and fighting")
	own("slider", "stance", "Battle stance and lock-on from", "kh2sora_stance_range", { host = true, cmd = "kh2sora_menu_stance_range", lo = 3, hi = 50, unit = " m",
		help = "How near an enemy must be for Sora's fighting pose. 12 is Kingdom Hearts II's own distance. Above 12, Sora also locks on from that far. Drive Forms keep to 12." })
	own("slider", "roll", "Dodge Roll level", "kh2sora_roll_level", { host = true, cmd = "kh2sora_menu_roll_level", lo = 0, hi = 4, hint = "0: no roll",
		help = "How good the Dodge Roll is. 0 means no roll." })
	head = "For each player"
	own("slider", "hp", "Health", "kh2sora_hp_max", { host = true, cmd = "kh2sora_menu_hp_max", lo = 10, hi = 999, drag = 10, help = "Every Sora's full health. 100 is normal, 200 is twice as much. In a boss fight Sora has more: 100 then gives him exactly his Kingdom Hearts II health." })
	own("slider", "mp", "Magic Points", "kh2sora_mp_max", { host = true, cmd = "kh2sora_menu_mp_max", lo = 10, hi = 999, drag = 10,
		help = "How much magic a player can use before MP Charge. Limit Form uses them too." })
	own("slider", "ap", "Ability Points", "kh2sora_ap_max", { host = true, need = "hud", cmd = "kh2sora_menu_ap_max", lo = 0, hi = 999, drag = 5,
		help = "How many abilities a player can switch on at the ability screen." })
	own("slider", "uses", "Uses of an item slot per life", "kh2sora_item_uses", { host = true, need = "items", cmd = "kh2sora_menu_item_uses", lo = 1, hi = 9,
		help = "How often each item slot can be used before the player respawns." })
	own("slider", "spells", "Strength of the spells", "kh2sora_magic_level", { host = true, need = "magic", cmd = "kh2sora_menu_magic_level", lo = 1, hi = 3,
		hint = function(env) return ({ "Fire", "Fira", "Firaga" })[num(env, "kh2sora_magic_level")] or "" end, help = "1 is Fire, 2 is Fira, 3 is Firaga, and so on for the other spells." })
	head = "Keyblade"
	add("list", "firstblade", "First Keyblade", { host = true, need = "keyblades", cvar = "kh2sora_keyblade", options = blades, get = serverSet,
		help = "The Keyblade new Soras start with.", args = function(_, v) return { "kh2sora_menu_server_keyblade", v } end })
	own("check", "lock", "Everyone holds that Keyblade", "kh2sora_keyblade_lock", { host = true, need = "keyblades", cmd = "kh2sora_menu_keyblade_lock",
		help = "Nobody can pick a Keyblade of their own." })
	head = "Bosses" -- plan 2 Task 7 (sv_boss.lua reads them when a boss is spawned)
	add("list", "boss_admins", "Who can call a boss", { host = true, need = "bosses", cvar = "kh2sora_boss_admins", words = "admins spawn",
		get = function(env) return ("%d"):format(num(env, "kh2sora_boss_admins")) end,
		options = function() return { { "-1", "Automatic" }, { "0", "Everyone" }, { "1", "Only admins" } } end,
		args = function(_, v) return { "kh2sora_menu_boss_admins", v } end,
		help = "Automatic: everyone in a game that a player hosts, only admins on a dedicated server. Everyone in the ring can fight him, whoever called him." })
	own("slider", "boss_level", "Level of a Story boss", "kh2sora_boss_level", { host = true, dev = true, need = "bosses", cmd = "kh2sora_menu_boss_level", lo = 1, hi = 99,
		help = "49 is Roxas' own level in Kingdom Hearts II. Data bosses always stay at 99." })
	own("slider", "sora_level", "Sora's level in Story fights", "kh2sora_sora_level", { host = true, dev = true, need = "bosses", cmd = "kh2sora_menu_sora_level", lo = 1, hi = 99,
		help = "Sora's own Strength and Defense from Kingdom Hearts II for that level, only against Story bosses." })
	own("slider", "sora_level_data", "Sora's level in Data fights", "kh2sora_sora_level_data", { host = true, need = "bosses", cmd = "kh2sora_menu_sora_level_data", lo = 1, hi = 99,
		help = "Sora's own Strength, Defense and health from Kingdom Hearts II for that level. Data Roxas is too tough for a low level: 99 by default." })
	own("slider", "boss_ring", "Size of the boss ring", "kh2sora_boss_ring", { host = true, need = "bosses", cmd = "kh2sora_menu_boss_ring", lo = 200, hi = 3000, drag = 50,
		help = "The ring's radius. Fighters cannot leave it, and other players cannot come in." })
	own("slider", "boss_max", "Most fighters in one ring", "kh2sora_boss_max", { host = true, need = "bosses", cmd = "kh2sora_menu_boss_max", lo = 1, hi = 8,
		help = "The Sora and Roxas players nearest the boss when the ring forms. The others watch from outside." })

	page("drive", "Drive gauge")
	own("slider", "bars", "Bars of the Drive gauge", "kh2sora_drive_max", { host = true, need = "drive", cmd = "kh2sora_menu_drive_max", lo = 3, hi = 9, help = "How much Drive a player can save up." })
	add("button", "fill", "Every Sora's gauge", { host = true, need = "drive", button = "Fill it now", words = "Fill the Drive gauge", help = "Fills the Drive gauge of every Sora, once.",
		args = function() return { "kh2sora_menu_drive_fill" } end })
	own("check", "always", "Drive gauge always full", "kh2sora_drive_always", { host = true, need = "drive", cmd = "kh2sora_menu_drive_always",
		help = "Every Sora can change into a form at any time. The form itself still runs out." })
	for _, field in ipairs({ "lvCvar", "kbCvar" }) do
		head = field == "lvCvar" and "Level of the forms" or "Second Keyblade"
		for _, key in ipairs(Forms.ORDER) do
			local id = Forms.id_of(key)
			local d = id and Forms.DEFS[id]
			local cvar = d and d[field]
			local sw = d and HostSet.by_switch(d.feature or "kh2sora_feature_drive")
			local need = sw and sw.key or "drive"
			if cvar and field == "lvCvar" then
				local grow = d.growthAbility and HostSet.get(d.growthAbility) -- the level also sets that ability of normal Sora (Master: Aerial Dodge)
				add("slider", key .. "_level", d.label or key, { host = true, need = need, also = grow and grow.switch or nil, cvar = cvar, lo = 1, hi = 7, words = "level",
					help = "A higher level makes the form last longer, and makes the ability Sora learns from it better.",
					get = function(env) return num(env, cvar) end, args = function(_, v) return { "kh2sora_menu_form_level", key, text(v) } end })
			elseif cvar then
				add("list", key .. "_blade", d.label or key, { host = true, need = need, cvar = cvar, words = "second Keyblade",
					help = "The Keyblade in Sora's other hand while in this form.",
					get = function(env) return string.lower(env.str(cvar)) end,
					options = function(env)
						local o = {}
						for _, r in ipairs(env.form_blades and env.form_blades(key) or Forms.KEYBLADES) do
							if Forms.kb_ok(r.set, env.kb_on) then o[#o + 1] = { r.set, r.name } end -- the Kingdom Key only while Keyblades is on
						end
						return o
					end,
					args = function(_, v) return { "kh2sora_menu_form_keyblade", key, v } end })
			end
		end
	end

	for _, g in ipairs(SetMenu.GROUPS) do
		page("features", g[1])
		for i = 2, #g do
			local h = HostSet.get(g[i])
			add("check", "feature_" .. h.key, h.label, { host = "switch", cvar = h.switch,
				help = function(env) return HostSet.help(h, isOn(env)) end,
				get = function(env) return num(env, h.switch) ~= 0 and 1 or 0 end, args = function(_, v) return { "kh2sora_menu_feature", h.key, text(v) } end })
		end
	end
	return R
end

function SetMenu.say(v, env) -- a text or fn(env); none = ""
	if type(v) == "function" then v = v(env) end
	return v or ""
end

SetMenu.WHY_SWITCH = "Only the host or a superadmin can change these."
SetMenu.WHY_SET = "Only the host or an admin can change these."
function SetMenu.why(r, env)
	if r.host == "switch" then return not env.may_switch and SetMenu.WHY_SWITCH or nil end
	if r.host and not env.may_set then return SetMenu.WHY_SET end
	if r.also and isOn(env)(r.also) then return nil end
	return r.need and HostSet.why(r.need, isOn(env), env.may_switch) or r.why and r.why(env) or nil
end

-- the line over a host page for a player who cannot change it
function SetMenu.banner(cat, env)
	local c = SetMenu.CATS[cat]
	if not c or not c.host then return nil end
	if c.key == "features" then return not env.may_switch and SetMenu.WHY_SWITCH or nil end
	return not env.may_set and SetMenu.WHY_SET or nil
end

function SetMenu.reset(rows, cat, env, sent) -- sent: the option whose new value the server has not answered yet
	local out = {}
	for _, r in ipairs(rows) do
		if r.cat == cat and r.cvar and not SetMenu.why(r, env) then
			local d, now = env.def(r.cvar), env.str(r.cvar)
			local n = r.kind ~= "list" and tonumber(d) or nil
			if d ~= nil and (r.id == sent or now ~= d and not (n and n == tonumber(now))) then
				for _, c in ipairs(r.back and r.back(env) or { r.args(env, n or d) }) do out[#out + 1] = c end
			end
		end
	end
	return out
end

function SetMenu.cat_label(key)
	for _, c in ipairs(SetMenu.CATS) do if c.key == key then return c.label end end
	return ""
end

function SetMenu.find(rows, query, env)
	local out, words = {}, {}
	for w in string.lower(query):gmatch("%S+") do words[#words + 1] = w end
	for _, r in ipairs(rows) do if SetMenu.there(r, env) then
		local t = string.lower(table.concat({ r.label, SetMenu.say(r.hint, env), SetMenu.say(r.help, env), r.head or "", r.words or "", SetMenu.cat_label(r.cat) }, " "))
		local all = #words > 0
		for _, w in ipairs(words) do all = all and t:find(w, 1, true) ~= nil end
		if all then out[#out + 1] = r end
	end end
	return out
end

-- ---------------------------------------------------------------- the page
function SetMenu.new() return { cat = 1, cur = 1, first = 1, query = "" } end
function SetMenu.searching(st) return st.query:find("%S") ~= nil end

function SetMenu.there(r, env) return not r.dev or env.dev == true end -- dev: the story fight's, only with kh2sora_debug_tools 1 (D-BOSS-96)
function SetMenu.list(st, rows, env)
	if SetMenu.searching(st) then return SetMenu.find(rows, st.query, env) end
	local out, key = {}, SetMenu.CATS[st.cat].key
	for _, r in ipairs(rows) do if r.cat == key and SetMenu.there(r, env) then out[#out + 1] = r end end
	return out
end

function SetMenu.items(st, list)
	local out, head, search = {}, nil, SetMenu.searching(st)
	for i, r in ipairs(list) do
		if not search and r.head ~= head then
			head = r.head
			if head then out[#out + 1] = { head = head, h = SetMenu.H_HEAD, i = i } end
		end
		out[#out + 1] = { row = r, i = i, h = SetMenu.H_ROW }
		if r.pic and not search then out[#out + 1] = { pic = true, i = i, h = SetMenu.H_PIC } end
	end
	return out
end

function SetMenu.window(st, items, height)
	height = height or SetMenu.H_PAGE
	local n, at, to = #items, 1, 1
	if n == 0 then return 1, 0 end
	for k, it in ipairs(items) do
		if it.row and it.i == st.cur then
			at = items[k - 1] and items[k - 1].head and k - 1 or k
			to = items[k + 1] and items[k + 1].pic and k + 1 or k
		end
	end
	local function last(first)
		local h, k = 0, first - 1
		while k < n and h + items[k + 1].h <= height do
			k = k + 1
			h = h + items[k].h
		end
		return math.max(k, first)
	end
	local first = math.max(1, math.min(st.first, at, n))
	while last(first) < to and first < at do first = first + 1 end
	while first > 1 and last(first - 1) >= n do first = first - 1 end -- no empty space at the end
	st.first = first
	return first, last(first)
end

function SetMenu.value(st, r, env) -- what is shown: the player's new value until the ConVar has it
	local p = st.pend
	if p and p.id == r.id then return p.v end
	return r.get and r.get(env)
end

local function clamp(v, r)
	local step = r.step or 1
	v = math.floor((v - r.lo) / step + 0.5) * step + r.lo
	return math.max(r.lo, math.min(r.hi, v))
end
-- a place along the bar (0 .. 1) -> value; a wide range goes in steps of r.drag
function SetMenu.along(r, f)
	local v = r.lo + (r.hi - r.lo) * math.max(0, math.min(1, f))
	if r.drag and v > r.lo and v < r.hi then v = math.floor(v / r.drag + 0.5) * r.drag end
	return clamp(v, r)
end
function SetMenu.frac(r, v) return math.max(0, math.min(1, ((tonumber(v) or r.lo) - r.lo) / (r.hi - r.lo))) end
function SetMenu.shown(r, v)
	if r.percent then return tostring(math.floor((tonumber(v) or 0) * 100 + 0.5)) end
	return text(tonumber(v) or 0) .. (r.unit or "")
end
function SetMenu.chosen(r, v, env) -- a list's entry for v -> index, entry
	for i, o in ipairs(r.options(env)) do if o[1] == v then return i, o end end
end
function SetMenu.entry(r, v, env) -- the words of a list's value
	local _, o = SetMenu.chosen(r, v, env)
	return o and o[2] or #r.options(env) == 0 and "None in your build" or tostring(v)
end

local function fixDrop(d)
	local n = #d.options
	d.cur = math.max(1, math.min(d.cur, n))
	d.first = math.max(1, math.min(math.max(math.min(d.first, d.cur), d.cur - SetMenu.DROP + 1), math.max(1, n - SetMenu.DROP + 1)))
end

local function turn(st, n)
	st.cat, st.cur, st.first, st.query, st.drop, st.armed = n, 1, 1, "", nil, nil
end

local function routeDrop(st, d, r, env, ev)
	local out = {}
	if ev.drop and d.options[ev.drop] then d.cur = ev.drop end
	local was, n = d.cur, #d.options
	d.cur = (d.cur - 1 + (ev.down and 1 or 0) - (ev.up and 1 or 0)) % n + 1
	d.cur = math.max(1, math.min(n, d.cur - (ev.wheel or 0)))
	if d.cur ~= was then out.sound = "cursor" end
	fixDrop(d)
	if ev.cancel or ev.left then
		st.drop, out.sound = nil, "cancel"
	elseif ev.confirm then
		local o = d.options[d.cur]
		if o.grey then
			out.sound = "error"
		else
			st.drop, out.sound = nil, "decide"
			out.set, out.run = { r, o[1] }, { r.args(env, o[1]) }
		end
	end
	return out
end

function SetMenu.route(st, rows, env, ev)
	if ev.shut then return { close = true, sound = "cancel" } end
	local list = SetMenu.list(st, rows, env)
	st.cur = math.max(1, math.min(st.cur, #list))
	local r, d = list[st.cur], st.drop
	if d then
		if r and d.id == r.id and not SetMenu.why(r, env) then return routeDrop(st, d, r, env, ev) end
		st.drop = nil -- locked or switched off while it was open
	end
	if ev.cat and SetMenu.CATS[ev.cat] then
		turn(st, ev.cat)
		return { sound = "page" }
	end
	if ev.prev or ev.next then
		turn(st, (st.cat - 1 + (ev.next and 1 or -1)) % #SetMenu.CATS + 1)
		return { sound = "page" }
	end
	if ev.cancel then
		if st.query == "" then return { close = true, sound = "cancel" } end
		turn(st, st.cat)
		return { sound = "cancel" }
	end
	if ev.reset then
		if SetMenu.searching(st) then return { sound = "error" } end
		st.armed = not st.armed or nil
		if st.armed then return { sound = "cursor" } end -- asks first: the second press does it
		local key, p, sent = SetMenu.CATS[st.cat].key, st.pend, nil
		if p and p.row and p.row.cat == key then -- a slider's value that still waits is never sent
			sent = not p.later and p.id or nil
			st.pend = nil
		end
		return { run = SetMenu.reset(rows, key, env, sent), sound = "decide", reset = true }
	end
	local out = {}
	if not r then return out end
	local was = st.cur
	if ev.hover and list[ev.hover] then st.cur = ev.hover end
	local move = (ev.down and 1 or 0) - (ev.up and 1 or 0)
	if move ~= 0 then st.cur = (st.cur - 1 + move) % #list + 1 end
	if ev.wheel then st.cur = math.max(1, math.min(#list, st.cur - ev.wheel)) end
	if st.cur ~= was then out.sound, st.armed = "cursor", nil end
	r = list[st.cur]
	if ev.to and r.id ~= ev.to_id then ev.to = nil end -- the slider that is dragged, no other row
	local side = (ev.right and 1 or 0) - (ev.left and 1 or 0)
	if side == 0 and not ev.confirm and not ev.to then return out end
	st.armed = nil
	if SetMenu.why(r, env) then
		out.sound = "error"
		return out
	end
	local v = SetMenu.value(st, r, env)
	if r.kind == "button" then
		if ev.confirm then out.run, out.sound, out.close = { r.args(env) }, "decide", r.leaves end
	elseif r.kind == "check" then
		local to = side > 0 and 1 or side < 0 and 0 or v == 1 and 0 or 1
		if to ~= v then out.set, out.run, out.sound = { r, to }, { r.args(env, to) }, "decide" end
	elseif r.kind == "slider" then
		local to = ev.to or side ~= 0 and clamp(v + side * (r.step or 1) * (ev.n or 1), r) or v
		if math.abs(to - v) > 1e-6 then
			out.set, out.later = { r, to }, true
			if not ev.to then out.sound = "cursor" end
		end
	elseif ev.confirm or side > 0 then -- a list opens
		local o = r.options(env)
		if #o == 0 then
			out.sound = "error"
		else
			st.drop = { id = r.id, cur = SetMenu.chosen(r, v, env) or 1, first = 1, options = o }
			fixDrop(st.drop)
			out.sound = "decide"
		end
	end
	return out
end

-- OPTIONS: let go before SetMenu.HOLD = "tap", held that long = "hold" (once)
function SetMenu.hold(st, new, held, now)
	if new then
		if not held then return "tap" end -- pressed and let go between two frames
		st.t = now
	end
	if not st.t then return nil end
	if not held then
		st.t = nil
		return "tap"
	end
	if now - st.t < SetMenu.HOLD then return nil end
	st.t = nil
	return "hold"
end

return SetMenu
