-- GMODHearts spawn-menu page (Utilities tab, Options category): a "Become Sora" checkbox.
--   Ticking runs `kh2sora_become 1`, unticking `kh2sora_become 0` (sh_player_class.lua). Each click logs one line
--   "kh2sora: MENU become <0|1>". The checkbox follows KH2Sora.IsSora(LocalPlayer()) every frame, so it stays in
--   sync when Sora is turned on / off by the console or a live file (setting the box from code does not log or send).
--   kh2sora_menu_become 0|1 runs the exact path a click runs (for tests/live/menu.live).
-- Also a Dodge Roll level slider 0..4 (kh2sora_menu_roll_level N runs a slider change; server kh2sora_set_roll_level, host / admin).
-- "Battle stance and lock-on from (metres)" (s10) -> kh2sora_menu_stance_range N -> kh2sora_set_stance_range, log "MENU stance range %d"; under Music
--   "Battle music from (metres)" = this player's own kh2sora_music_range.
-- Drive Forms (drive task 10; the settings of kh2sora_feature_drive, grey while the feature is off):
--   "Bars of the Drive gauge" -> kh2sora_menu_drive_max N -> server kh2sora_set_drive_max;
--   s10: the button "Fill the Drive gauge" (every Sora's) -> kh2sora_menu_drive_fill -> kh2sora_fill_drive, log "MENU drive fill"; the
--   checkbox "Drive gauge always full" -> kh2sora_menu_drive_always 0|1 -> kh2sora_set_drive_always, log "MENU drive always %d";
--   master task 1: per Forms.DEFS row (Valor today) with lvCvar a slider "<label>: level" (1-7) ->
--   kh2sora_menu_form_level <key> N -> kh2sora_set_form_level <key> N (Valor's drives High Jump); per kbCvar a list
--   "Second Keyblade" (gen/forms.lua's keyblades of that form, else its shared list, else core/forms.lua's) ->
--   kh2sora_menu_form_keyblade <key> <set> -> kh2sora_set_form_keyblade <key> <set>. Stage 1's
--   kh2sora_menu_valor_level / _valor_keyblade stay as aliases (their stage 1 logs "MENU valor level %d" /
--   "MENU valor keyblade %s"). All follow the replicated ConVars every frame
--   (kh2sora_drive_max, each lvCvar / kbCvar). Logs "kh2sora: MENU drive max %d", "MENU form level %s %d",
--   "MENU form keyblade %s %s". The server keeps the host / admin rule (sh_player_class.lua).
-- Magic / Limit (magic task 1): "Max MP (10-999; host / admin)" -> kh2sora_menu_mp_max N -> kh2sora_set_mp_max; log
--   "MENU mp max %d". Magic task 9: "Spell level (1-3; host / admin)" -> kh2sora_menu_magic_level N -> kh2sora_set_magic_level, log
--   "MENU magic level %d"; four lists "Shortcut 1 (Triangle / Y)" .. -> kh2sora_menu_shortcuts <s1> <s2> <s3> <s4> (fire | blizzard |
--   thunder | cure | none) -> this player's kh2sora_magic_shortcuts, log "MENU shortcuts %s".
-- Items (items task 5; kh2sora_feature_items): a button -> kh2sora_items_menu (cl_items.lua) and the slider of kh2sora_item_uses
--   (kh2sora_menu_item_uses N -> kh2sora_set_item_uses; log "MENU item uses %d").
-- Command Menu (menu looks plan task 6): the list of core/menustyle.lua's 28 looks of KH2's command menu -> client ConVar
--   kh2sora_cmd_style (cl_cmenu.lua; this player only, saved, never sent), changes at once; kh2sora_menu_cmd_style <key> runs
--   a click's path. Log "kh2sora: MENU command menu <key>". A look whose file this PC's build lacks is grey and cannot be
--   picked; the line under the list says when the chosen one is not what he sees. Under it KH2Sora.CMenuPreview's picture.
-- Keyblade choice (keyblades task 9; kh2sora_feature_keyblades, grey while the feature is off): a list "Keyblade" (the 24
--   names, KH2Sora.KbPickList) -> kh2sora_menu_keyblade <set> -> the archived kh2sora_my_keyblade + kh2sora_keyblade_pick <set>
--   (the pick only with the feature on and as Sora; else the server reads kh2sora_my_keyblade when he becomes Sora); "First
--   Keyblade" -> kh2sora_menu_server_keyblade <set> -> kh2sora_set_keyblade; checkbox "Everyone holds that Keyblade" ->
--   kh2sora_menu_keyblade_lock 0|1 -> kh2sora_set_keyblade_lock (host / admin). They follow the held Keyblade / the
--   replicated ConVars every frame. Logs "MENU keyblade %s", "MENU server keyblade %s", "MENU keyblade lock %d".
-- The page (decided, 2026-12-19): Become Sora, the button "Open GMODHearts settings" (kh2sora_settings menu: cl_setmenu.lua), Keyblade, abilities, items,
--   KH2 music and its volume, Fill the Drive gauge. Every other option named above stands only on that screen, which runs these same kh2sora_menu_*
--   commands. Features = core/hostset.lua's switches -> kh2sora_menu_feature <key> 0|1 -> server kh2sora_set_feature (sv_hostset.lua decides who
--   may). Log "MENU feature <key> <0|1>". A setting that does nothing now is grey, with the reason under it (watch()).
if not CLIENT then return end

local HostSet = include("kh2sora/core/hostset.lua")
local function isOn(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end
-- only what the page shows; the server decides. (GMod makes the host of a game a superadmin.)
local function maySwitch()
	local me = LocalPlayer()
	return game.SinglePlayer() or IsValid(me) and me:IsSuperAdmin()
end
local function maySet() -- levels, calling a boss and the like: an admin or the host of this game, as their server commands
	local me = LocalPlayer()
	return game.SinglePlayer() or IsValid(me) and (me:IsAdmin() or me.IsListenServerHost ~= nil and me:IsListenServerHost())
end
local function whyOff(key) return HostSet.why(key, isOn, maySwitch()) end
local function hostWhy(key) -- a host's setting
	if not maySet() then return "Only the host or an admin can change this." end
	return key and whyOff(key) or nil
end
local function menuFeature(key, v)
	KH2Sora.Log("MENU feature %s %d", key, v)
	RunConsoleCommand("kh2sora_set_feature", key, tostring(v))
end
concommand.Add("kh2sora_menu_feature", function(_, _, args)
	local row, v = HostSet.parse(args[1], args[2])
	if not row then return KH2Sora.Log("ERROR usage: kh2sora_menu_feature <key> 0|1") end
	menuFeature(row.key, v)
end)

-- Groups and grey settings. The page's own Think runs the watchers (a hidden panel does not think).
local watchers = {}
local function enable(w, on)
	-- only the control itself turns grey: GMod draws disabled words half see-through, unreadable on a dark window (g7, s9)
	if w.Button and w.Label then -- DCheckBoxLabel: no SetEnabled of its own; a click on its words ticks the box
		w.Button:SetEnabled(on)
		w.Label:SetMouseInputEnabled(on)
	else
		w:SetEnabled(on)
		if w.TextArea and w.Label then -- DNumSlider: its words and its number
			w.Label:SetEnabled(true)
			w.TextArea:SetEnabled(true)
			w.TextArea:SetMouseInputEnabled(on)
		end
	end
end
local function relayout(form, page)
	form:InvalidateLayout()
	local up = form:GetParent()
	if IsValid(up) then up:InvalidateLayout() end
	page:InvalidateLayout()
end
local function group(page, name)
	local f = vgui.Create("DForm", page)
	f:SetName(name)
	page:AddItem(f)
	f.kh2sora_page = page
	return f
end
-- why() -> nil (works) | the reason: the widgets of list are grey and the reason stands under them. but = { widget, fn }: that one
-- stays usable while fn()
local function watch(form, list, why, but)
	local help = form:Help("")
	local row, seen, free = help:GetParent(), false, nil
	watchers[#watchers + 1] = function()
		local t, f = why(), but ~= nil and but[2]()
		if t == seen and f == free then return end
		seen, free = t, f
		for _, w in ipairs(list) do enable(w, t == nil or f and w == but[1]) end
		help:SetText(t or "")
		if IsValid(row) then row:SetVisible(t ~= nil) end
		relayout(form, form.kh2sora_page)
	end
end

local function menuBecome(on)
	KH2Sora.Log("MENU become %d", on and 1 or 0)
	RunConsoleCommand("kh2sora_become", on and "1" or "0")
end

concommand.Add("kh2sora_menu_become", function(_, _, args)
	local v = tonumber(args[1] or "")
	if v ~= 0 and v ~= 1 then
		KH2Sora.Log("ERROR usage: kh2sora_menu_become 0|1")
		return
	end
	menuBecome(v == 1)
end)

-- Dodge Roll level slider (s8, user): 0..4, 0 = no roll. The ConVar is server side: the slider only asks
-- (kh2sora_set_roll_level, host / admin only); it follows the replicated value every frame.
local function menuRollLevel(n)
	KH2Sora.Log("MENU roll level %d", n)
	RunConsoleCommand("kh2sora_set_roll_level", tostring(n))
end

concommand.Add("kh2sora_menu_roll_level", function(_, _, args)
	local v = tonumber(args[1] or "")
	if not v or v < 0 or v > 4 then
		KH2Sora.Log("ERROR usage: kh2sora_menu_roll_level 0..4")
		return
	end
	menuRollLevel(math.floor(v))
end)

-- the skateboard: the settings screen's row (the server decides: sv_board.lua, core/board.lua WHY)
concommand.Add("kh2sora_menu_board", function(_, _, args)
	if args[1] ~= "0" and args[1] ~= "1" then return KH2Sora.Log("ERROR usage: kh2sora_menu_board 0|1") end
	KH2Sora.Log("MENU board %s", args[1])
	RunConsoleCommand("kh2sora_board", args[1])
end)

-- drive task 10: the Drive settings (the server commands of drive task 7 do the work and the admin check)
local function menuInt(what, setcmd, n)
	KH2Sora.Log("MENU %s %d", what, n)
	RunConsoleCommand(setcmd, tostring(n))
end
local function intCommand(cmd, what, setcmd, lo, hi)
	concommand.Add(cmd, function(_, _, args)
		local v = tonumber(args[1] or "")
		if not v or v < lo or v > hi then
			KH2Sora.Log("ERROR usage: %s %d..%d", cmd, lo, hi)
			return
		end
		menuInt(what, setcmd, math.floor(v))
	end)
end
intCommand("kh2sora_menu_drive_max", "drive max", "kh2sora_set_drive_max", 3, 9)
intCommand("kh2sora_menu_drive_always", "drive always", "kh2sora_set_drive_always", 0, 1) -- player feedback s10
intCommand("kh2sora_menu_stance_range", "stance range", "kh2sora_set_stance_range", 3, 50)
local function menuDriveFill()
	KH2Sora.Log("MENU drive fill")
	RunConsoleCommand("kh2sora_fill_drive")
end
concommand.Add("kh2sora_menu_drive_fill", menuDriveFill)
intCommand("kh2sora_menu_mp_max", "mp max", "kh2sora_set_mp_max", 10, 999) -- magic task 1
intCommand("kh2sora_menu_magic_level", "magic level", "kh2sora_set_magic_level", 1, 3) -- magic task 9
intCommand("kh2sora_menu_curaga_full", "curaga full", "kh2sora_set_curaga_full", 0, 1)
local Magic = include("kh2sora/core/magic.lua")
local function two() return GetConVar("kh2sora_feature_magic2"):GetBool() end -- magic 2: Magnet and Reflect too
local function shortcutList() return Magic.shortcuts(GetConVar("kh2sora_magic_shortcuts"):GetString(), two()) end
local function menuShortcuts(l)
	local str = table.concat({ l[1] or "none", l[2] or "none", l[3] or "none", l[4] or "none" }, ",")
	KH2Sora.Log("MENU shortcuts %s", str)
	RunConsoleCommand("kh2sora_magic_shortcuts", str)
end
concommand.Add("kh2sora_menu_shortcuts", function(_, _, args)
	local l = {}
	for i = 1, 4 do
		local s = string.lower(args[i] or "")
		if s ~= "none" and not Magic.direct(s, two()) then
			return KH2Sora.Log("ERROR usage: kh2sora_menu_shortcuts <s1> <s2> <s3> <s4> (fire|blizzard|thunder|cure" .. (two() and "|magnet|reflect" or "") .. "|none)")
		end
		l[i] = s ~= "none" and s or nil
	end
	menuShortcuts(l)
end)
intCommand("kh2sora_menu_hp_max", "hp max", "kh2sora_set_hp_max", 10, 999)
intCommand("kh2sora_menu_ap_max", "ap max", "kh2sora_set_ap_max", 0, 999) -- HUD H4
intCommand("kh2sora_menu_item_uses", "item uses", "kh2sora_set_item_uses", 1, 9) -- items task 5
-- plan 2 Task 7: the bosses' host settings (the settings screen's Gameplay page)
intCommand("kh2sora_menu_boss_admins", "boss admins only", "kh2sora_set_boss_admins", -1, 1)
intCommand("kh2sora_menu_boss_difficulty", "boss difficulty", "kh2sora_set_boss_difficulty", 0, 3)
intCommand("kh2sora_menu_boss_level", "boss level", "kh2sora_set_boss_level", 1, 99)
intCommand("kh2sora_menu_sora_level", "sora level", "kh2sora_set_sora_level", 1, 99)
intCommand("kh2sora_menu_sora_level_data", "data sora level", "kh2sora_set_sora_level_data", 1, 99)
intCommand("kh2sora_menu_power_boosts", "power boosts", "kh2sora_set_power_boosts", 0, 100)
intCommand("kh2sora_menu_boss_ring", "boss ring", "kh2sora_set_boss_ring", 200, 3000)
intCommand("kh2sora_menu_boss_max", "boss max", "kh2sora_set_boss_max", 1, 8)
-- Heartless and Nobodies (plan 2026-12-26 heartless-nobodies, T7, T21): the host's settings (sv_mobcall.lua)
intCommand("kh2sora_menu_enemy_level", "enemy level", "kh2sora_set_enemy_level", 1, 99)
intCommand("kh2sora_menu_enemy_difficulty", "enemy difficulty", "kh2sora_set_enemy_difficulty", 0, 3)
intCommand("kh2sora_menu_enemy_limit", "enemy limit", "kh2sora_set_enemy_limit", 1, 500)
intCommand("kh2sora_menu_enemy_admins", "enemy admins only", "kh2sora_set_enemy_admins", -1, 1)
intCommand("kh2sora_menu_town_day", "town day", "kh2sora_set_town_day", 0, 1) -- (sv_town.lua)

-- master task 1: per form row (Forms.DEFS lvCvar / kbCvar)
local FormsM = include("kh2sora/core/forms.lua")
local function formRow(key, field)
	local id = FormsM and FormsM.id_of(string.lower(key or ""))
	local d = id and FormsM.DEFS[id]
	return d and d[field] and d or nil
end
local function menuFormLevel(key, n)
	KH2Sora.Log("MENU form level %s %d", key, n)
	RunConsoleCommand("kh2sora_set_form_level", key, tostring(n))
end
local function menuKeyblade(key, set)
	KH2Sora.Log("MENU form keyblade %s %s", key, set)
	RunConsoleCommand("kh2sora_set_form_keyblade", key, set)
end
local function levelCmd(cmd, key, arg, usage)
	local d = formRow(key, "lvCvar")
	local v = tonumber(arg or "")
	if not d or not v or v < 1 or v > 7 then
		KH2Sora.Log("ERROR usage: %s", usage)
		return
	end
	menuFormLevel(d.key, math.floor(v))
end
local function keybladeCmd(key, arg, usage)
	local d = formRow(key, "kbCvar")
	local set = string.lower(arg or "")
	if not d or not FormsM.kb_ok(set, KH2Sora.KbOn and KH2Sora.KbOn()) then
		KH2Sora.Log("ERROR usage: %s", usage)
		return
	end
	menuKeyblade(d.key, set)
end
concommand.Add("kh2sora_menu_form_level", function(_, _, args)
	levelCmd("kh2sora_menu_form_level", args[1], args[2], "kh2sora_menu_form_level <form key> 1..7")
end)
concommand.Add("kh2sora_menu_form_keyblade", function(_, _, args)
	keybladeCmd(args[1], args[2], "kh2sora_menu_form_keyblade <form key> <set code: 10, 20, 30 .. r0; not 00>")
end)
-- stage 1 aliases, kept on their stage 1 path and logs ("MENU valor level %d", "MENU valor keyblade %s":
-- tests/live/drivemenu.live)
intCommand("kh2sora_menu_valor_level", "valor level", "kh2sora_set_valor_level", 1, 7)
concommand.Add("kh2sora_menu_valor_keyblade", function(_, _, args)
	local set = string.lower(args[1] or "")
	if not (FormsM and FormsM.kb_ok(set, KH2Sora.KbOn and KH2Sora.KbOn())) then
		KH2Sora.Log("ERROR usage: kh2sora_menu_valor_keyblade <set code: 10, 20, 30 .. r0; not 00>")
		return
	end
	KH2Sora.Log("MENU valor keyblade %s", set)
	RunConsoleCommand("kh2sora_set_valor_keyblade", set)
end)

-- the Keyblade rows of form `key`: gen/forms.lua's (sh_move.lua loads it as KH2Sora.FormsGen; the form's own list, else
-- the shared one), else core/forms.lua's (names only)
local function keybladeRows(key)
	local fg = KH2Sora.FormsGen
	local gen = fg and (type(fg[key]) == "table" and fg[key].keyblades or fg.keyblades)
	local rows = {}
	for _, r in ipairs(type(gen) == "table" and gen or (FormsM and FormsM.KEYBLADES or {})) do
		if FormsM and FormsM.kb_ok(r.set, KH2Sora.KbOn and KH2Sora.KbOn()) then rows[#rows + 1] = r end
	end
	return rows
end
KH2Sora.FormKeyblades = keybladeRows -- the settings screen

-- keyblades task 9
local function kbCommand(cmd, run)
	concommand.Add(cmd, function(_, _, args)
		local set = string.lower(args[1] or "")
		if not (FormsM and FormsM.kb_ok(set, true)) then
			KH2Sora.Log("ERROR usage: %s <set code: 00, 10, 20 .. r0>", cmd)
			return
		end
		run(set)
	end)
end
local function menuMyKeyblade(set)
	KH2Sora.Log("MENU keyblade %s", set)
	RunConsoleCommand("kh2sora_my_keyblade", set)
	if KH2Sora.KbOn() and KH2Sora.IsSora(LocalPlayer()) then RunConsoleCommand("kh2sora_keyblade_pick", set) end
end
local function menuServerKeyblade(set)
	KH2Sora.Log("MENU server keyblade %s", set)
	RunConsoleCommand("kh2sora_set_keyblade", set)
end
local function menuKeybladeLock(on)
	KH2Sora.Log("MENU keyblade lock %d", on and 1 or 0)
	RunConsoleCommand("kh2sora_set_keyblade_lock", on and "1" or "0")
end
kbCommand("kh2sora_menu_keyblade", menuMyKeyblade)
kbCommand("kh2sora_menu_server_keyblade", menuServerKeyblade)
concommand.Add("kh2sora_menu_keyblade_lock", function(_, _, args)
	local v = tonumber(args[1] or "")
	if v ~= 0 and v ~= 1 then
		KH2Sora.Log("ERROR usage: kh2sora_menu_keyblade_lock 0|1")
		return
	end
	menuKeybladeLock(v == 1)
end)

-- a list (choices = { { value, words } .. }) that follows now() every frame; on(value) when the player chooses
local function followBox(panel, label, choices, now, on)
	local cb = panel:ComboBox(label)
	if cb.SetSortItems then cb:SetSortItems(false) end -- KH2's order
	local idx, sync = {}, false
	for _, c in ipairs(choices) do idx[c[1]] = cb:AddChoice(c[2], c[1]) end
	local function follow()
		local _, cur = cb:GetSelected()
		local want = now()
		if cur == want or not idx[want] then return end
		sync = true
		cb:ChooseOptionID(idx[want])
		sync = false
	end
	follow()
	cb.OnSelect = function(_, _, _, set)
		if not sync and set then on(set) end
	end
	local th = cb.Think
	cb.Think = function(self, ...)
		if th then th(self, ...) end
		if not self:IsMenuOpen() then follow() end
	end
	return cb
end
local function keybladeBox(panel, label, now, on) -- the 24 Keyblades
	local l = {}
	for i, r in ipairs(KH2Sora.KbPickList()) do l[i] = { r.set, string.format("%s  (Strength %d, Magic %d)", r.name, r.str, r.mag) } end
	return followBox(panel, label, l, now, on)
end

local function serverSet() return string.lower(GetConVar("kh2sora_keyblade"):GetString()) end
local function myKeyblade(panel)
	local mine = GetConVar("kh2sora_my_keyblade")
	local cb = keybladeBox(panel, "Keyblade", function()
		local me = LocalPlayer()
		if KH2Sora.KbOn() and IsValid(me) and KH2Sora.IsSora(me) then return KH2Sora.HeldKeyblade(me) end
		local s = string.lower(mine:GetString())
		return s ~= "" and s or serverSet()
	end, menuMyKeyblade)
	watch(panel, { cb }, function()
		local why = whyOff("keyblades")
		if not why and isOn("kh2sora_keyblade_lock") then why = "The host gives everyone the same Keyblade." end
		return why
	end)
end
-- menu looks task 6: the look of KH2's command menu
local MenuStyle = include("kh2sora/core/menustyle.lua")
local function menuStyle(key)
	KH2Sora.Log("MENU command menu %s", key)
	RunConsoleCommand("kh2sora_cmd_style", key)
end
concommand.Add("kh2sora_menu_cmd_style", function(_, _, args)
	local key = string.lower(args[1] or "")
	if MenuStyle.get(key) then return menuStyle(key) end
	local keys = {}
	for i, d in ipairs(MenuStyle.DEFS) do keys[i] = d.key end
	KH2Sora.Log("ERROR usage: kh2sora_menu_cmd_style <key>: %s", table.concat(keys, " "))
end)

local function itemSettings(panel) -- items task 5
	local ib = panel:Button("Choose your items")
	ib.DoClick = function() RunConsoleCommand("kh2sora_items_menu") end
	watch(panel, { ib }, function() return whyOff("items") end)
end

-- plan 2 Task 7 (spec decision 9): the "Bosses" list. One Data entry per boss (with kh2sora_debug_tools 1 a Story one too) the SERVER's build has (it runs
-- the boss: Global2 "kh2sora_boss_list" = "name=Label;..." from sv_boss.lua); each runs kh2sora_boss_spawn <name> story|data
-- (the server decides who may; it tells us in Global2 "kh2sora_boss_who": grey for the others). The whole group is hidden while kh2sora_feature_bosses is 0; a new list builds the page again.
local BossPage = include("kh2sora/core/bosspage.lua") -- shared with the settings' page "Boss battles"
local function bossNames() return GetGlobal2String and GetGlobal2String("kh2sora_boss_list", "") or "" end
local function menuBossSpawn(name, mode)
	KH2Sora.Log("MENU boss spawn %s %s", name, mode)
	RunConsoleCommand(unpack(BossPage.command(name, mode)))
	if IsValid(g_SpawnMenu) then g_SpawnMenu:SetHangOpen(false); g_SpawnMenu:Close() end -- his start scene waits for no menu (cl_boss.lua)
end
-- the host's difficulty for every boss (the settings' row "Boss difficulty"; core/difficulty.lua)
local Difficulty = include("kh2sora/core/difficulty.lua")
local function bossDifficulty(f)
	local l, cv = {}, GetConVar("kh2sora_boss_difficulty")
	for i, d in ipairs(Difficulty.LIST) do l[i] = { tostring(i - 1), ("%s  (theirs %d %%, yours %d %%)"):format(d.label, d.taken, d.dealt) } end
	local cb = followBox(f, "Boss difficulty", l, function() return ("%d"):format(Difficulty.clean(cv:GetString())) end,
		function(v) menuInt("boss difficulty", "kh2sora_set_boss_difficulty", tonumber(v)) end)
	f:Help("How hard bosses hit, and how hard you hit them. A change counts from the next fight on.")
	watch(f, { cb }, function() return hostWhy("bosses") end)
end
local MUSIC = include("kh2sora/core/setmenu.lua").MUSIC
local buildPage
local function bossList(page, mine)
	local f = group(page, "Bosses")
	local seen, dev = bossNames(), isOn("kh2sora_debug_tools")
	local list = BossPage.fights(seen, dev)
	if #list == 0 then f:Help(BossPage.NONE) end
	local buttons = {}
	for i, b in ipairs(list) do
		local light = BossPage.warn(b.name, b.label) -- (over it: read before the click, which starts the fight at once)
		if light then f:Help(light) end
		buttons[i] = f:Button(b.label)
		buttons[i].DoClick = function() menuBossSpawn(b.name, b.mode) end
		local tip = BossPage.tip(b.name)
		if tip then f:Help(tip) end
	end
	if #buttons > 0 then
		watch(f, buttons, function()
			return BossPage.refused(GetGlobal2String("kh2sora_boss_who", ""), maySet())
		end)
		bossDifficulty(f)
	end
	f:Help("Fighters: every Sora or Roxas inside the ring when it forms. One fight per server.")
	local shown
	mine[#mine + 1] = function()
		local on = isOn("kh2sora_feature_bosses")
		if on ~= shown then
			shown = on
			f:SetVisible(on)
			relayout(f, page)
		end
		if on and (bossNames() ~= seen or isOn("kh2sora_debug_tools") ~= dev) then
			seen, dev = bossNames(), isOn("kh2sora_debug_tools")
			buildPage(page) -- the server's list changed (a build, the test boss): the page again
		end
	end
end

-- Heartless and Nobodies (plan 2026-12-26 heartless-nobodies, T7; core/mobpage.lua): a button with a picture for each kind the SERVER can call (Global2 "kh2sora_enemy_list", empty
-- while they are switched off or not in its build: then nothing of this is on the page), and "Remove all". One click = as many as the slider says; the menu stays open. The picture is GMod's own of the
-- model in this player's build; without it the name alone.
local MobPage = include("kh2sora/core/mobpage.lua")
local function mobNames() return GetGlobal2String and GetGlobal2String("kh2sora_enemy_list", "") or "" end
local many = 1 -- how many one click calls (decided, 2026-12-28); the settings screen has a number for each kind
local ICON = 64 -- px, as GMod's own small spawn icons
local function mobButton(form, kind)
	local b = form:Button(kind.label)
	local about = MobPage.about(kind.name)
	if about then b:SetTooltip(about) end
	b.DoClick = function()
		KH2Sora.Log("MENU enemy %s%s", kind.name, many > 1 and " " .. many or "")
		RunConsoleCommand(unpack(MobPage.command(kind.name, many)))
	end
	if KH2Sora.HasFile and KH2Sora.HasFile(kind.model) then
		b:SetTall(ICON)
		local icon = vgui.Create("SpawnIcon", b)
		icon:SetSize(ICON, ICON)
		icon:Dock(LEFT)
		icon:SetModel(kind.model)
		icon:SetMouseInputEnabled(false) -- (the whole button is one target)
	end
	return b
end
local function mobList(page, mine)
	local seen = mobNames()
	local groups = MobPage.groups(seen)
	if #groups > 0 then
		local f, buttons = group(page, MobPage.TITLE), {}
		f:Help(MobPage.HELP)
		local slider = f:NumSlider("How many per click", nil, 1, 20, 0)
		slider:SetValue(many)
		slider.OnValueChanged = function(_, v) many = MobPage.many(math.floor((tonumber(v) or 1) + 0.5)) end
		for _, g in ipairs(groups) do
			f:Help(g.label)
			for _, kind in ipairs(g.kinds) do buttons[#buttons + 1] = mobButton(f, kind) end
		end
		watch(f, buttons, function() return MobPage.refused(GetGlobal2String("kh2sora_enemy_who", ""), maySet()) end)
		f:Button("Remove all").DoClick = function()
			KH2Sora.Log("MENU enemy clear")
			RunConsoleCommand(unpack(MobPage.CLEAR))
		end
		f:Help("The host and admins send all of them away, everyone else those he called himself.")
	end
	mine[#mine + 1] = function()
		if mobNames() ~= seen then
			seen = mobNames()
			buildPage(page)
		end
	end
end

if surface and surface.CreateFont then surface.CreateFont("kh2sora_open", { font = "Tahoma", size = 20, weight = 700 }) end
function buildPage(page)
	page:ClearControls()
	local mine = {}
	watchers = mine -- what the rows below add (each page keeps its own: the Q menu's and the tests' window)
	local panel = group(page, "Sora")
	local cb = panel:CheckBox("Become Sora")
	local syncing = false
	local function set(v)
		syncing = true
		cb:SetChecked(v)
		syncing = false
	end
	set(KH2Sora.IsSora(LocalPlayer()))
	cb.OnChange = function(_, v)
		if not syncing then menuBecome(v) end
	end
	local oldThink = cb.Think
	cb.Think = function(self, ...)
		if oldThink then oldThink(self, ...) end
		local now = KH2Sora.IsSora(LocalPlayer())
		if now ~= self:GetChecked() then set(now) end
	end
	local open = panel:Button("Open GMODHearts settings")
	open:SetTall(44)
	if open.SetFont then open:SetFont("kh2sora_open") end
	open.DoClick = function() RunConsoleCommand("kh2sora_settings", "menu") end
	panel:Help("Every option, with a search. On a controller: " .. (KH2Sora.PAD_SETTINGS or "hold OPTIONS (Xbox: Menu)") .. ".")
	if KH2Sora.KbPickList then myKeyblade(panel) end -- keyblades task 9
	local ab = panel:Button("Choose your abilities") -- HUD H4
	ab.DoClick = function() RunConsoleCommand("kh2sora_abilities", "menu") end
	watch(panel, { ab }, function() return whyOff("hud") end)
	itemSettings(panel)
	-- (no CheckBox: GMod's writes 1 over any value but 0 as soon as it is drawn)
	local on = panel:ComboBox("KH2 music", "kh2sora_music")
	if on.SetSortItems then on:SetSortItems(false) end
	for _, o in ipairs(MUSIC) do on:AddChoice(o[2], tonumber(o[1])) end -- (a number: GMod can save 1 as 1.000000)
	local vol = panel:NumSlider("Music volume", "kh2sora_music_volume", 0, 1, 2)
	panel:Help("Videos and streams with this music can be claimed or muted. Switch it off when you record.")
	watch(panel, { on, vol }, function() return whyOff("music") end)
	local fill = panel:Button("Fill the Drive gauge")
	fill.DoClick = menuDriveFill
	panel:Help("For the host: fills it for every Sora.")
	watch(panel, { fill }, function() return hostWhy("drive") end)
	bossList(page, mine)
	mobList(page, mine)

	local base = page.kh2sora_think or page.Think -- GMod's own; the page can be built again
	page.kh2sora_think = base
	page.kh2sora_mine = mine
	page.Think = function(self, ...)
		if base then base(self, ...) end
		for _, f in ipairs(mine) do
			f()
			if self.kh2sora_mine ~= mine then return end -- one of them built the page again: the rest asks for panels that are gone
		end
	end
	for _, f in ipairs(mine) do f() end
end

hook.Add("PopulateToolMenu", "kh2sora_menu", function()
	spawnmenu.AddToolMenuOption("Utilities", "GMODHearts", "kh2sora_menu", "GMODHearts", "", "", buildPage)
end)

-- live tests (kh2sora_debug_tools 1): the same page in a window of its own, so a picture needs no Q menu and no mouse
-- (no MakePopup). kh2sora_dbg_menu_page 1 [scrolled down by this many pixels] | 0
local dbgPage
concommand.Add("kh2sora_dbg_menu_page", function(_, _, args)
	local cv = GetConVar("kh2sora_debug_tools")
	if not (cv and cv:GetBool()) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_menu_page refused: kh2sora_debug_tools is 0") end
	if IsValid(dbgPage) then dbgPage:Remove() end
	dbgPage = nil
	if args[1] ~= "1" then return end
	dbgPage = vgui.Create("DFrame")
	dbgPage:SetTitle("GMODHearts")
	dbgPage:SetSize(380, math.min(ScrH() - 20, 760))
	dbgPage:SetPos(ScrW() - 390, 10)
	local scroll = vgui.Create("DScrollPanel", dbgPage)
	scroll:Dock(FILL)
	scroll.Paint = function(_, w, h) draw.RoundedBox(0, 0, 0, w, h, Color(235, 235, 235)) end -- light, as the Q menu's page is
	local page = vgui.Create("ControlPanel", scroll)
	page:Dock(TOP)
	page:SetName("GMODHearts") -- as in the Q menu
	buildPage(page)
	local down = tonumber(args[2] or "")
	if down then timer.Simple(0.5, function() if IsValid(scroll) then scroll:GetVBar():SetScroll(down) end end) end -- laid out by then
	KH2Sora.Log("MENU page shown")
end)
-- TEST ONLY (menustyle_mp.live I6): 1 = every Lua HUD hidden on this client as a camera or an addon does it (HUDShouldDraw "CHudGMod": HUDPaint
-- is not called then; cl_drawhud 0 does not stop it, seen live). By a ConVar, so the live file's set_as reaches a client
CreateClientConVar("kh2sora_test_hidehud", "0", false, false, "TEST ONLY: 1 = no HUDPaint (needs kh2sora_debug_tools 1)")
cvars.AddChangeCallback("kh2sora_test_hidehud", function(_, _, new)
	local cv = GetConVar("kh2sora_debug_tools")
	local on = tonumber(new) == 1 and cv and cv:GetBool()
	if on then
		hook.Add("HUDShouldDraw", "kh2sora_test_hidehud", function(n) if n == "CHudGMod" then return false end end)
	else
		hook.Remove("HUDShouldDraw", "kh2sora_test_hidehud")
	end
	KH2Sora.Log("debug: hidehud %d", on and 1 or 0)
end, "kh2sora_menu")
-- this client's Lua memory before and after a full collection: what is left is really in use, the rest was garbage not yet
-- collected (the collection itself is one long frame)
concommand.Add("kh2sora_dbg_lua_mem", function()
	local cv = GetConVar("kh2sora_debug_tools")
	if not (cv and cv:GetBool()) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_lua_mem refused: kh2sora_debug_tools is 0") end
	local a = collectgarbage("count")
	collectgarbage("collect") collectgarbage("collect")
	KH2Sora.Log("debug: lua_mem before=%.1fMB used=%.1fMB", a / 1024, collectgarbage("count") / 1024)
end)
