-- GMODHearts spawn-menu page (Utilities tab, Options category): a "Become Sora" checkbox.
--   Ticking runs `kh2sora_become 1`, unticking `kh2sora_become 0` (sh_player_class.lua). Each click logs one line
--   "kh2sora: MENU become <0|1>". The checkbox follows KH2Sora.IsSora(LocalPlayer()) every frame, so it stays in
--   sync when Sora is turned on / off by the console or a live file (setting the box from code does not log or send).
--   kh2sora_menu_become 0|1 runs the exact path a click runs (for tests/live/menu.live).
-- Also a Dodge Roll level slider 0..4 (kh2sora_menu_roll_level N runs a slider change; server kh2sora_set_roll_level, host / admin).
-- Drive Forms (drive task 10; the settings of kh2sora_feature_drive, grey while the feature is off):
--   "Bars of the Drive gauge" -> kh2sora_menu_drive_max N -> server kh2sora_set_drive_max;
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
-- The page (settings plan, 2026-12-15): groups "You", "Command menu", "Music", and for the host "Features", "Sora", "Drive Forms".
--   Features = core/hostset.lua's switches -> kh2sora_menu_feature <key> 0|1 -> server kh2sora_set_feature (sv_hostset.lua decides who
--   may). Log "MENU feature <key> <0|1>". Every setting that does nothing now is grey, with the reason under it (watch()).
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
local function maySet() -- levels and the like: an admin too, as their server commands
	local me = LocalPlayer()
	return game.SinglePlayer() or IsValid(me) and me:IsAdmin()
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
intCommand("kh2sora_menu_mp_max", "mp max", "kh2sora_set_mp_max", 10, 999) -- magic task 1
intCommand("kh2sora_menu_magic_level", "magic level", "kh2sora_set_magic_level", 1, 3) -- magic task 9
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

-- a NumSlider that asks setcmd and follows cvar (as the roll slider)
local function followSlider(panel, label, lo, hi, cvar, def, on)
	local sl = panel:NumSlider(label, nil, lo, hi, 0)
	sl.PerformLayout = function(self) self.Label:SetWide(self:GetWide() * 0.5) end -- GMod gives the words less
	local cv = GetConVar(cvar)
	local sync = false
	local function setv(v)
		sync = true
		sl:SetValue(v)
		sync = false
	end
	setv(cv and cv:GetInt() or def)
	sl.OnValueChanged = function(_, v)
		if not sync then on(math.Clamp(math.floor(v + 0.5), lo, hi)) end
	end
	local th = sl.Think
	sl.Think = function(self, ...)
		if th then th(self, ...) end
		local now = cv and cv:GetInt() or def
		if not self:IsEditing() and math.floor(self:GetValue() + 0.5) ~= now then setv(now) end
	end
	return sl
end

local function formKeybladeBox(panel, key, d)
	local def = d.kbDefault or "30"
	local cb = panel:ComboBox("Second Keyblade")
	local cv = GetConVar(d.kbCvar)
	local sync = false
	local idx, kb = {}, nil
	local function fill() -- the Kingdom Key is in it only while Keyblades is on
		kb, idx = KH2Sora.KbOn ~= nil and KH2Sora.KbOn(), {}
		for _, r in ipairs(keybladeRows(key)) do
			idx[r.set] = cb:AddChoice(r.name, r.set)
		end
	end
	fill()
	local function setv(set)
		local i = idx[set]
		if not i then return end
		sync = true
		cb:ChooseOptionID(i)
		sync = false
	end
	setv(cv and cv:GetString() or def)
	cb.OnSelect = function(_, _, _, set)
		if not sync and set then menuKeyblade(key, set) end
	end
	local th = cb.Think
	cb.Think = function(self, ...)
		if th then th(self, ...) end
		local now = cv and string.lower(cv:GetString()) or def
		local _, cur = self:GetSelected()
		if self:IsMenuOpen() then return end
		if kb ~= (KH2Sora.KbOn ~= nil and KH2Sora.KbOn()) then
			self:Clear()
			fill()
			cur = nil
		end
		if cur ~= now then setv(now) end
	end
	return cb
end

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

-- a list of the 24 Keyblades that follows now() every frame; on(set) when the player chooses
local function keybladeBox(panel, label, now, on)
	local cb = panel:ComboBox(label)
	if cb.SetSortItems then cb:SetSortItems(false) end -- KH2's order
	local idx, sync = {}, false
	for _, r in ipairs(KH2Sora.KbPickList()) do
		idx[r.set] = cb:AddChoice(string.format("%s  (Strength %d, Magic %d)", r.name, r.str, r.mag), r.set)
	end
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
local function serverKeyblade(panel)
	local lock = GetConVar("kh2sora_keyblade_lock")
	local list = keybladeBox(panel, "First Keyblade", serverSet, menuServerKeyblade)
	local cb = panel:CheckBox("Everyone holds that Keyblade")
	local sync = false
	local function set(v)
		sync = true
		cb:SetChecked(v)
		sync = false
	end
	set(lock:GetBool())
	cb.OnChange = function(_, v)
		if not sync then menuKeybladeLock(v) end
	end
	local th = cb.Think
	cb.Think = function(self, ...)
		if th then th(self, ...) end
		if lock:GetBool() ~= self:GetChecked() then set(lock:GetBool()) end
	end
	watch(panel, { list, cb }, function() return hostWhy("keyblades") end)
end

local function driveSettings(panel)
	local all = { followSlider(panel, "Bars of the Drive gauge", 3, 9, "kh2sora_drive_max", 9,
		function(n) menuInt("drive max", "kh2sora_set_drive_max", n) end) }
	watch(panel, all, function() return hostWhy("drive") end)
	for _, key in ipairs(FormsM.ORDER) do
		local id = FormsM.id_of(key)
		local d = id and FormsM.DEFS[id]
		local list = {}
		if d and d.lvCvar then
			list[1] = followSlider(panel, (d.label or key) .. ": level", 1, 7, d.lvCvar, 1, function(n) menuFormLevel(key, n) end)
		end
		if d and d.kbCvar then
			list[#list + 1] = formKeybladeBox(panel, key, d)
		end
		if #list > 0 then
			local sw = HostSet.by_switch(d.feature or "kh2sora_feature_drive")
			local grow = HostSet.get(d.growthAbility) -- his level also sets that ability of normal Sora (Master: Aerial Dodge)
			watch(panel, list, function() return hostWhy(sw and sw.key or "drive") end,
				d.lvCvar and grow and { list[1], function() return isOn(grow.switch) and maySet() end } or nil)
		end
	end
end

-- magic task 1 / 9: the host's numbers
local function magicServer(panel)
	watch(panel, { followSlider(panel, "Magic Points for each player", 10, 999, "kh2sora_mp_max", 100,
		function(n) menuInt("mp max", "kh2sora_set_mp_max", n) end) }, function() return hostWhy() end)
	watch(panel, { followSlider(panel, "Strength of the spells (1 = Fire, 2 = Fira, 3 = Firaga)", 1, 3, "kh2sora_magic_level", 1,
		function(n) menuInt("magic level", "kh2sora_set_magic_level", n) end) }, function() return hostWhy("magic") end)
end
-- each player's four shortcuts
local function magicShortcuts(panel)
	local list = {}
	for i, button in ipairs({ "Triangle / Y", "Square / X", "Cross / A", "Circle / B" }) do
		local cb = panel:ComboBox("Shortcut " .. i .. " (" .. button .. ")")
		local at, sync = {}, false
		local listed
		local function fill() -- again when kh2sora_feature_magic2 changes
			listed = two()
			cb:Clear()
			for _, s in ipairs(Magic.spells(listed)) do at[s] = cb:AddChoice(Magic.name(s, 1), s) end
			at.none = cb:AddChoice("none", "none")
		end
		fill()
		local function setv(s)
			sync = true
			if listed ~= two() then fill() end
			cb:ChooseOptionID(at[s])
			sync = false
		end
		setv(shortcutList()[i] or "none")
		list[#list + 1] = cb
		cb.OnSelect = function(_, _, _, s)
			if sync or not s then return end
			local l = shortcutList()
			l[i] = s ~= "none" and s or nil
			menuShortcuts(l)
		end
		local th = cb.Think
		cb.Think = function(self, ...)
			if th then th(self, ...) end
			local now = shortcutList()[i] or "none"
			local _, cur = self:GetSelected()
			if not self:IsMenuOpen() and (cur ~= now or listed ~= two()) then setv(now) end
		end
	end
	watch(panel, list, function() return whyOff("magic") end)
end

-- the switches (core/hostset.lua)
local function featureSettings(panel)
	local list = {}
	for _, r in ipairs(HostSet.ROWS) do
		local cb = panel:CheckBox(r.label)
		list[#list + 1] = cb
		local help = panel:Help(HostSet.help(r, isOn))
		local sync, text = false, nil
		local function follow()
			local on = isOn(r.switch)
			if cb:GetChecked() ~= on then
				sync = true
				cb:SetChecked(on)
				sync = false
			end
			local t = HostSet.help(r, isOn)
			if t ~= text then
				text = t
				help:SetText(t)
			end
		end
		follow()
		cb.OnChange = function(_, v)
			if not sync then menuFeature(r.key, v and 1 or 0) end -- the box follows the server's answer
		end
		watchers[#watchers + 1] = follow
	end
	watch(panel, list, function()
		return not maySwitch() and "Only the host or a superadmin can change these." or nil
	end)
	panel:Help("These switches count for everyone. What the host switches here is remembered.")
end

-- menu looks task 6: the look of KH2's command menu
local MenuStyle = include("kh2sora/core/menustyle.lua")
local function menuStyle(key)
	KH2Sora.Log("MENU command menu %s", key)
	RunConsoleCommand("kh2sora_cmd_style", key)
end
local function styleKey() -- the chosen look; an unknown value = Twilight Town (cl_cmenu.lua draws that too)
	local cv = GetConVar("kh2sora_cmd_style")
	local key = cv and string.lower(cv:GetString()) or ""
	return MenuStyle.get(key) and key or MenuStyle.DEFAULT
end
concommand.Add("kh2sora_menu_cmd_style", function(_, _, args)
	local key = string.lower(args[1] or "")
	if MenuStyle.get(key) then return menuStyle(key) end
	local keys = {}
	for i, d in ipairs(MenuStyle.DEFS) do keys[i] = d.key end
	KH2Sora.Log("ERROR usage: kh2sora_menu_cmd_style <key>: %s", table.concat(keys, " "))
end)

local function styleHelp(here)
	local cv = GetConVar("kh2sora_feature_hud")
	if not (cv and cv:GetBool()) then return "The look of the command menu. Only you see it." end -- the reason stands under the list
	local key = styleKey()
	local d = MenuStyle.get(key)
	local st = GetConVar("kh2sora_cmd_style")
	local raw = st and st:GetString() or ""
	if raw ~= "" and not MenuStyle.get(string.lower(raw)) then return "There is no look named " .. raw .. ", so you see Twilight Town." end
	if not here[key] then
		return d.label .. " is not in your build, so you see Twilight Town. Run Setup again to add it."
	end
	if KH2Sora.CMenuLook then
		local _, chosen, why = KH2Sora.CMenuLook()
		if why and chosen == key then
			return d.label .. " could not be read from your build, so you see Twilight Town. Run Setup again."
		end
	end
	return "The look of the command menu. Only you see it."
end

local function styleSettings(panel)
	local cb = panel:ComboBox("Look")
	cb:SetSortItems(false) -- the KH1 style, Twilight Town, then KH2's worlds
	local here, idx = {}, {}
	local function lookName(d) return here[d.key] and d.label or d.label .. " (not in your build)" end
	local function scan() -- which looks this build has now -> changed
		local ch = false
		for _, d in ipairs(MenuStyle.DEFS) do
			local rel = MenuStyle.rel(d.key)
			local has = rel == nil or file.Exists("lua/" .. rel, "GAME")
			if here[d.key] ~= has then here[d.key], ch = has, true end
		end
		return ch
	end
	scan()
	for i, d in ipairs(MenuStyle.DEFS) do
		idx[d.key] = i
		cb:AddChoice(lookName(d), d.key)
	end
	local sync = false
	local function setv(key)
		sync = true
		cb:ChooseOptionID(idx[key])
		sync = false
	end
	setv(styleKey())
	cb.OnSelect = function(_, _, _, key)
		if not sync and key and here[key] then menuStyle(key) end -- else Think puts the list back
	end
	cb.OnMenuOpened = function(_, menu) -- grey what this build lacks (the options are in our order)
		for i, opt in ipairs(menu:GetCanvas():GetChildren()) do
			local d = MenuStyle.DEFS[i]
			if d and not here[d.key] then opt:SetEnabled(false) end
		end
	end
	local th = cb.Think
	local seen = RealTime()
	cb.Think = function(self, ...)
		if th then th(self, ...) end
		local now, t = styleKey(), RealTime()
		-- GMod builds the page once and keeps it; a hidden panel does not think, so after a gap the page has just been opened again
		if t - seen > 0.5 and scan() then
			for i, d in ipairs(MenuStyle.DEFS) do self.Choices[i] = lookName(d) end
			setv(now)
		end
		seen = t
		local _, cur = self:GetSelected()
		if not self:IsMenuOpen() and cur ~= now then setv(now) end
	end
	watch(panel, { cb }, function() return whyOff("hud") end)
	local help = panel:Help(styleHelp(here))
	local hth = help.Think
	help.Think = function(self, ...)
		if hth then hth(self, ...) end
		local t = styleHelp(here)
		if self:GetText() ~= t then self:SetText(t) end
	end
	local pic = vgui.Create("DPanel")
	pic:SetTall(200)
	pic.Paint = function(_, w, h)
		draw.RoundedBox(4, 0, 0, w, h, Color(58, 66, 80))
		if not (KH2Sora.CMenuPreview and KH2Sora.CMenuPreview(w, h)) then
			draw.SimpleText("No picture: switched off, or not in your build", "DermaDefault", w / 2, h / 2, Color(220, 220, 220),
				TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	panel:AddItem(pic)
end

-- music plan task 4: this player's own settings (client ConVars, so the panel binds them itself). Grey while the host's switch is
-- 0, and nothing of the build is read until it is 1: then the list of worlds is filled, once
local function musicSettings(panel)
	local on = panel:CheckBox("KH2 music (field and battle)", "kh2sora_music")
	panel:Help("Videos and streams with this music can be claimed or muted. Leave it off when you record.")
	local vol = panel:NumSlider("KH2 music volume", "kh2sora_music_volume", 0, 1, 2)
	local from = panel:ComboBox("KH2 music from", "kh2sora_music_set")
	local field, battle = panel:ComboBox("Field song", "kh2sora_music_field"), panel:ComboBox("Battle song", "kh2sora_music_battle")
	panel:Help("Pick any song for walking around and any song for fights. The same song in both plays on through a fight.")
	watch(panel, { on, vol, from, field, battle }, function() return whyOff("music") end)
	local st = panel:Help("")
	local th, shown, filled = st.Think, nil, false
	st.Think = function(self, ...)
		if th then th(self, ...) end
		if not isOn("kh2sora_feature_music") then return end
		if not filled then
			filled = true
			local cv, name = GetConVar("kh2sora_music_set"), nil
			local want = cv and cv:GetString() or ""
			for i, s in ipairs(KH2Sora.MusicSets and KH2Sora.MusicSets() or {}) do
				from:AddChoice(s.name, s.id)
				if i == 1 or s.id == want then name = s.name end -- none picked = the first one
			end
			if name then from:SetValue(name) end
			for box, o in pairs({ [field] = { "kh2sora_music_field", { "field" } }, [battle] = { "kh2sora_music_battle", { "boss", "battle" } } }) do
				local c, songs = GetConVar(o[1]), KH2Sora.MusicSongs and KH2Sora.MusicSongs(o[2]) or {}
				local mine, show = c and c:GetString() or "", "The world's own song"
				if box.SetSortItems then box:SetSortItems(false) end
				box:AddChoice(show, "")
				for _, s in ipairs(songs) do
					box:AddChoice(s.name, s.id)
					if s.id == mine then show = s.name end
				end
				box:SetValue(show)
			end
		end
		local now = KH2Sora.MusicStatus and KH2Sora.MusicStatus() or ""
		if now ~= shown then
			shown = now
			self:SetText("KH2 music: " .. now)
		end
	end
end

local function itemSettings(panel) -- items task 5
	local ib = panel:Button("Choose your items")
	ib.DoClick = function() RunConsoleCommand("kh2sora_items_menu") end
	watch(panel, { ib }, function() return whyOff("items") end)
end

local function buildPage(page)
	page:ClearControls()
	local mine = {}
	watchers = mine -- what the rows below add (each page keeps its own: the Q menu's and the tests' window)
	local panel = group(page, "You")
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
	if KH2Sora.KbPickList then myKeyblade(panel) end -- keyblades task 9
	panel:CheckBox("Wear the crown", "kh2sora_crown") -- sh_crown.lua
	panel:CheckBox("Sora's face moves", "kh2sora_face") -- cl_face.lua
	local ab = panel:Button("Choose your abilities") -- HUD H4
	ab.DoClick = function() RunConsoleCommand("kh2sora_abilities", "menu") end
	watch(panel, { ab }, function() return whyOff("hud") end)
	itemSettings(panel)
	magicShortcuts(panel)

	styleSettings(group(page, "Command menu")) -- menu looks task 6

	musicSettings(group(page, "Music")) -- music plan task 4

	featureSettings(group(page, "For the host: features"))

	panel = group(page, "For the host: Sora")
	watch(panel, { followSlider(panel, "Dodge Roll level (0 = no roll)", 0, 4, "kh2sora_roll_level", 3, menuRollLevel) },
		function() return hostWhy() end)
	if KH2Sora.KbPickList then serverKeyblade(panel) end
	watch(panel, { followSlider(panel, "Health for each player (100 = normal)", 10, 999, "kh2sora_hp_max", 100,
		function(n) menuInt("hp max", "kh2sora_set_hp_max", n) end) }, function() return hostWhy() end)
	watch(panel, { followSlider(panel, "Ability Points for each player", 0, 999, "kh2sora_ap_max", 68,
		function(n) menuInt("ap max", "kh2sora_set_ap_max", n) end) }, function() return hostWhy("hud") end)
	watch(panel, { followSlider(panel, "Uses of an item slot per life", 1, 9, "kh2sora_item_uses", 1,
		function(n) menuInt("item uses", "kh2sora_set_item_uses", n) end) }, function() return hostWhy("items") end)
	magicServer(panel)

	driveSettings(group(page, "For the host: Drive Forms")) -- drive task 10
	page:Help("What the host sets in the last two groups is remembered too.")

	local base = page.kh2sora_think or page.Think -- GMod's own; the page can be built again
	page.kh2sora_think = base
	page.Think = function(self, ...)
		if base then base(self, ...) end
		for _, f in ipairs(mine) do f() end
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
