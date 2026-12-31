-- The short GMODHearts page (cl_menu.lua) on small panel stubs: its options, and settings that do nothing now are grey and say why.
-- (Every other option: test_setmenu.lua, test_cl_setmenu.lua.) (test_cl_menu_look.lua: the Command menu's list; test_keyblade_menu.lua: the Keyblade lists.)
local check = require("lib.check")
local HostSet, Forms = require("kh2sora.core.hostset"), require("kh2sora.core.forms")
local cv, ran, logs, cmds, build = {}, {}, {}, {}, nil
local me = { admin = true, super = true }
function me:IsAdmin() return self.admin or self.super end
function me:IsSuperAdmin() return self.super end
_G.CLIENT, _G.SERVER = true, false
_G.GetConVar = function(n)
	return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetInt = function() return math.floor(tonumber(cv[n]) or 0) end,
		GetString = function() return tostring(cv[n] or "") end }
end
_G.hook = { Add = function(_, _, fn) build = fn end }
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.RunConsoleCommand = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.LocalPlayer = function() return me end
_G.game = { SinglePlayer = function() return false end }
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.spawnmenu = { AddToolMenuOption = function(...) build = select(7, ...) end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.CreateClientConVar, _G.RealTime = function() end, function() return 0 end
_G.cvars, _G.file = { AddChangeCallback = function() end }, { Exists = function() return false end }
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function() return false end,
	KbOn = function() return tonumber(cv.kh2sora_feature_keyblades) == 1 end,
	KbPickList = function() local o = {}; for i, r in ipairs(Forms.KEYBLADES) do o[i] = { set = r.set, name = r.name, str = r.str, mag = 1 } end return o end }

local shown, laid = 0, 0
local all -- every widget of the page, in order
local function widget(kind, label, form)
	local w = { kind = kind, label = label, text = label, form = form, on = true, data = {}, Choices = {}, v = 0 }
	local row = { vis = true, SetVisible = function(s, v) s.vis = v; shown = shown + 1 end, IsVisible = function(s) return s.vis end }
	function w:GetParent() return row end
	function w:SetText(t) self.text = t end
	function w:GetText() return self.text end
	function w:SetEnabled(v) assert(not self.Button, "DCheckBoxLabel has no SetEnabled") self.on = v end
	function w:SetValue(v) self.v = v end
	function w:GetValue() return self.v end
	function w:IsEditing() return false end
	function w:IsMenuOpen() return false end
	function w:SetSortItems() end
	function w:SetTall() end
	function w:Clear() self.data, self.sel, self.cleared = {}, nil, true end
	function w:SetMouseInputEnabled(v) self.mouse = v end
	if kind == "slider" then
		w.TextArea = { SetEnabled = function(_, v) w.number = v end, SetMouseInputEnabled = function(_, v) w.typing = v end }
		w.Label = { SetEnabled = function(_, v) w.words = v end, SetMouseInputEnabled = function() end }
		function w:SetEnabled(v) self.on, self.words, self.number = v, v, v end -- GMod's own greys all of it
	end
	function w:AddChoice(t, d) self.words_of = self.words_of or {}; self.words_of[#self.data + 1] = t; self.data[#self.data + 1] = d; return #self.data end
	function w:GetSelected() return "", self.data[self.sel] end
	function w:ChooseOptionID(i) self.sel = i; if self.OnSelect then self:OnSelect(i, "", self.data[i]) end end
	all[#all + 1] = w
	return w
end
local function form(page)
	local f = { page = page, InvalidateLayout = function() laid = laid + 1 end, AddItem = function() end, GetParent = function() return nil end }
	function f:SetName(n) self.name = n; all[#all + 1] = { kind = "group", label = n, text = n, form = self } end
	function f:SetVisible(v) self.vis = v end
	function f:Help(t) return widget("help", t, self) end
	function f:Button(t) return widget("button", t, self) end
	function f:NumSlider(t) return widget("slider", t, self) end
	function f:ComboBox(t, cvar) local w, n = widget("combo", t, self), widget("name", t .. " (name)", self); w.cvar = cvar; return w, n end
	function f:CheckBox(t)
		local w = widget("check", t, self)
		w.Button, w.Label = { SetEnabled = function(_, v) w.on = v end }, { SetEnabled = function(_, v) w.words = v end, SetMouseInputEnabled = function(_, v) w.clickwords = v end }
		function w:GetChecked() return self.v == true end
		function w:SetChecked(v) local was = self.v; self.v = v; if was ~= v and self.OnChange then self:OnChange(v) end end
		return w
	end
	return f
end
_G.vgui = { Create = function(k, parent)
	if k == "DForm" then return form(parent) end
	return setmetatable({}, { __index = function() return function() end end })
end }
dofile("addon/kh2sora/lua/kh2sora/cl_menu.lua")
build()
local slid = 0
local page
local function open()
	all, ran, logs = {}, {}, {}
	page = { ClearControls = function() end, InvalidateLayout = function() end, AddItem = function() end, Help = function(_, t) return widget("help", t, page) end, Think = function() slid = slid + 1 end }
	build(page)
	ran = {}
end
local function get(label)
	for i, w in ipairs(all) do if w.label == label then return w, i end end
	error("not on the page: " .. label)
end
-- the reason shown under a setting: the next help line that starts empty
local function reason(label)
	local _, i = get(label)
	for j = i + 1, #all do
		if all[j].kind == "help" and all[j].label == "" then return all[j]:GetParent().vis and all[j].text or nil end
	end
end
local ALL_ON = {}
for _, r in ipairs(HostSet.ROWS) do ALL_ON[r.switch] = "1" end
local function set(t)
	cv = { kh2sora_valor_level = 1, kh2sora_master_level = 1, kh2sora_drive_max = 9, kh2sora_roll_level = 3, kh2sora_ap_max = 68, kh2sora_hp_max = 100, kh2sora_item_uses = 1,
		kh2sora_valor_keyblade = "30", kh2sora_master_keyblade = "10", kh2sora_keyblade = "00", kh2sora_my_keyblade = "" }
	for k, v in pairs(t or {}) do cv[k] = v end
end

check.run("the short page: the everyday options and the big button", function()
	set(ALL_ON); open()
	local names = {}
	for _, w in ipairs(all) do if w.kind ~= "help" and not w.label:find("%(name%)") then names[#names + 1] = w.label end end
	check.eq(table.concat(names, " | "), "Sora | Become Sora | Open GMODHearts settings | Keyblade | Choose your abilities | Choose your items | KH2 music | Music volume | Fill the Drive gauge | Bosses")
	for _, w in ipairs(all) do check.eq(w.text:find("kh2sora_") or w.text:find("HUD") or w.text:find("ConVar"), nil, w.text) end
	for label, want in pairs({ ["Open GMODHearts settings"] = "kh2sora_settings menu", ["Choose your abilities"] = "kh2sora_abilities menu", ["Choose your items"] = "kh2sora_items_menu",
		["Fill the Drive gauge"] = "kh2sora_fill_drive" }) do get(label).DoClick(); check.eq(ran[#ran], want) end
	check.eq(logs[#logs]:find("MENU", 1, true) ~= nil, true)
end)
check.run("off: grey with the reason, for a guest and for the host; on: usable, no line; live", function()
	local USES = { { "Keyblade", "keyblades" }, { "Choose your abilities", "hud" }, { "Choose your items", "items", "kh2sora_feature_hud" }, { "KH2 music", "music" } }
	for _, u in ipairs(USES) do
		me.admin, me.super = false, false
		set(u[3] and { [u[3]] = "1" }); open()
		check.eq(get(u[1]).on, false, u[1]); check.eq(reason(u[1]), "The host has switched this off (" .. HostSet.get(u[2]).label .. ").")
		cv[HostSet.get(u[2]).switch] = "1"; page:Think()
		check.eq(get(u[1]).on, true, u[1]); check.eq(reason(u[1]), nil)
		me.admin, me.super = true, true
		set(); page:Think()
		check.eq(reason(u[1]), '"' .. HostSet.get(u[2]).label .. '" is off (Features on / off).')
	end
end)
check.run("KH2 music is a list, not a box: GMod's box writes 1 over any value but 0 as soon as the page opens (vgui/dcheckbox.lua SetValue)", function()
	set(ALL_ON); open()
	local w = get("KH2 music")
	check.eq(w.kind, "combo"); check.eq(w.cvar, "kh2sora_music"); check.eq(table.concat(w.data, " "), "-1 1 0"); check.eq(#ran, 0)
	local help = false
	for _, x in ipairs(all) do help = help or x.kind == "help" and x.text:find("claimed", 1, true) ~= nil end
	check.eq(help, true)
end)
check.run("a guest: only the host's button is grey", function()
	me.admin, me.super = false, false; set(ALL_ON); open()
	check.eq(get("Fill the Drive gauge").on, false); check.eq(reason("Fill the Drive gauge"), "Only the host or an admin can change this.")
	for _, l in ipairs({ "Become Sora", "Open GMODHearts settings", "Keyblade", "Choose your abilities", "KH2 music", "Music volume" }) do check.eq(get(l).on, true, l) end
	me.admin, me.super = true, true; page:Think(); check.eq(get("Fill the Drive gauge").on, true)
end)
check.run("the words and the number of a grey setting stay readable (GMod draws disabled words half see-through: live, g7)", function()
	set(); open(); check.eq(get("Keyblade (name)").on, true)
	local vol = get("Music volume"); check.eq(vol.on, false); check.eq(vol.words, true); check.eq(vol.number, true); check.eq(vol.typing, false, "not typed into")
	set(ALL_ON); page:Think(); check.eq(vol.typing, true)
end)
check.run("laid out once per change, not every frame", function()
	set(); open(); page:Think(); laid, shown = 0, 0
	for _ = 1, 5 do page:Think() end
	check.eq(laid, 0); check.eq(shown, 0)
	cv.kh2sora_feature_items = "1"; cv.kh2sora_feature_hud = "1"; page:Think(); local n = laid
	check.eq(n > 0, true); for _ = 1, 5 do page:Think() end; check.eq(laid, n)
end)
check.run("the host's one Keyblade for everyone: the player's own list is grey and says so", function()
	set({ kh2sora_feature_keyblades = "1", kh2sora_keyblade_lock = "1" }); open()
	check.eq(get("Keyblade").on, false); check.eq(reason("Keyblade"), "The host gives everyone the same Keyblade.")
end)
check.run("opening and following ask for nothing; GMod's own Think of the page still runs; two pages live side by side", function()
	set(); open(); slid = 0; page:Think(); check.eq(slid, 1); check.eq(#ran, 0)
	local a, first = page, get("Choose your abilities")
	open(); cv.kh2sora_feature_hud = "1"; a:Think(); check.eq(first.on, true, "the Q menu's page still follows")
	build(a); slid = 0; a:Think(); check.eq(slid, 1, "built again: not run twice")
end)
check.run("the menu commands (the settings screen and the live files use them) take the same path and the same words only", function()
	set(); open()
	cmds.kh2sora_menu_feature(nil, nil, { "sv_cheats", "1" }); check.eq(#ran, 0); check.eq(logs[1], "ERROR usage: kh2sora_menu_feature <key> 0|1")
	cmds.kh2sora_menu_feature(nil, nil, { "drive", "1" }); check.eq(ran[1], "kh2sora_set_feature drive 1"); check.eq(logs[#logs], "MENU feature drive 1")
	cmds.kh2sora_menu_drive_always(nil, nil, { "0" }); check.eq(ran[#ran], "kh2sora_set_drive_always 0"); check.eq(logs[#logs], "MENU drive always 0")
	cmds.kh2sora_menu_drive_fill(nil, nil, {}); check.eq(ran[#ran], "kh2sora_fill_drive"); check.eq(logs[#logs], "MENU drive fill")
	cmds.kh2sora_menu_stance_range(nil, nil, { "20" }); check.eq(ran[#ran], "kh2sora_set_stance_range 20"); check.eq(logs[#logs], "MENU stance range 20")
	cmds.kh2sora_menu_form_keyblade(nil, nil, { "master", "10" }); check.eq(ran[#ran], "kh2sora_set_form_keyblade master 10")
	cmds.kh2sora_menu_form_level(nil, nil, { "valor", "3" }); check.eq(ran[#ran], "kh2sora_set_form_level valor 3")
	local n = #ran; cmds.kh2sora_menu_stance_range(nil, nil, { "99" }); cmds.kh2sora_menu_form_level(nil, nil, { "valor", "8" }); check.eq(#ran, n, "out of range: nothing")
	check.eq(HostSet.get("aerialdodge").help:find("page Drive Forms", 1, true) ~= nil, true)
end)

-- plan 2 Task 7 (spec decision 9): the spawn menu's boss list, one entry per boss the server's build has, Story / Data
local g2 = {}
_G.GetGlobal2String = function(k, d) return g2[k] or d end
check.run("Bosses: hidden with kh2sora_feature_bosses 0; with 1 one Data entry per boss; the Story ones only for a developer", function()
	g2.kh2sora_boss_list = "test=Test boss;roxas=Roxas"
	set(); open()
	local grp = get("Bosses")
	check.eq(grp.form.vis, false, "hidden at 0")
	cv.kh2sora_feature_bosses = "1"; page:Think()
	check.eq(grp.form.vis, true, "shown at 1")
	local _, i = get("Bosses")
	local names = {}
	for j = i + 1, #all do if all[j].kind == "button" then names[#names + 1] = all[j].label end end
	check.eq(table.concat(names, " | "), "Data Test boss | Data Roxas")
	local menu = { open = true, hang = true, IsVisible = function() return true end, SetHangOpen = function(s, v) s.hang = v end, Close = function(s) if s.hang then s.hang = false return end s.open = false end }
	_G.g_SpawnMenu = menu
	get("Data Roxas").DoClick(); check.eq(menu.open, false, "the Q menu is out of the way of his start scene, also while a text field held it open"); _G.g_SpawnMenu = nil
	check.eq(ran[#ran], "kh2sora_boss_spawn roxas data"); check.eq(logs[#logs], "MENU boss spawn roxas data")
	cv.kh2sora_debug_tools = "1"; all = {}; page:Think()
	get("Story Roxas").DoClick(); check.eq(ran[#ran], "kh2sora_boss_spawn roxas story"); check.eq(get("Data Roxas").kind, "button")
	cv.kh2sora_debug_tools = "0"; all = {}; page:Think(); check.eq((pcall(get, "Story Roxas")), false, "gone again"); grp = get("Bosses")
	-- who may call him (sv_boss.lua says it: Global2 "kh2sora_boss_who")
	local btn, WHY = get("Data Roxas"), "Only admins can call a boss on this server."
	local function reason() for _, w in ipairs(all) do if w.kind == "help" and w.text == WHY then return true end end return false end
	check.eq(WHY, require("kh2sora.core.bossspawn").refuse_line("admins"), "the same words as the refusal in the chat")
	check.eq(btn.on ~= false, true); check.eq(reason(), false)
	g2.kh2sora_boss_who = "admins"; page:Think(); check.eq(btn.on ~= false, true, "an admin"); check.eq(reason(), false)
	me.admin, me.super = false, false; page:Think(); check.eq(btn.on, false, "grey"); check.eq(reason(), true)
	me.IsListenServerHost = function() return true end; page:Think(); check.eq(btn.on, true, "the host of this game, as the server has it"); me.IsListenServerHost = nil; page:Think(); check.eq(btn.on, false)
	g2.kh2sora_boss_who = "all"; page:Think(); check.eq(btn.on, true); check.eq(reason(), false)
	me.admin, me.super, g2.kh2sora_boss_who = true, true, nil
	cv.kh2sora_feature_bosses = "0"; page:Think(); check.eq(grp.form.vis, false, "hidden again")
end)
check.run("Bosses: two of them = two Data buttons; with the debug tools Roxas has a Story one too, Axel none", function()
	local function names() local o = {}; for _, w in ipairs(all) do if w.kind == "button" and (w.label:find("^Data ") or w.label:find("^Story ")) then o[#o + 1] = w.label end end return table.concat(o, " | ") end
	g2.kh2sora_boss_list = "roxas=Roxas;axel=Axel"
	set({ kh2sora_feature_bosses = "1" }); open()
	check.eq(names(), "Data Roxas | Data Axel")
	get("Data Axel").DoClick(); check.eq(ran[#ran], "kh2sora_boss_spawn axel data")
	set({ kh2sora_feature_bosses = "1", kh2sora_debug_tools = "1" }); open()
	check.eq(names(), "Data Roxas | Story Roxas | Data Axel")
	g2.kh2sora_boss_list = "roxas=Roxas"; set({ kh2sora_feature_bosses = "1" }); open(); check.eq(names(), "Data Roxas")
end)
check.run("Bosses: the host's difficulty for all of them under the buttons: KH2's four with the table's numbers; it follows the server, asks for nothing by itself and sends a choice", function()
	local D = require("kh2sora.core.difficulty")
	g2.kh2sora_boss_list = "roxas=Roxas;axel=Axel"
	set({ kh2sora_feature_bosses = "1", kh2sora_boss_difficulty = "1" }); open()
	local w, i = get("Boss difficulty"); local _, b = get("Data Axel")
	check.eq(w.kind, "combo"); check.eq(w.form.name, "Bosses"); check.eq(i > b, true); check.eq(w.cvar, nil, "a replicated setting: only the server's command sets it")
	check.eq(table.concat(w.data, " "), "0 1 2 3"); check.eq(select(2, w:GetSelected()), "1"); check.eq(#ran, 0)
	for k, d in ipairs(D.LIST) do check.eq(w.words_of[k], ("%s  (theirs %d %%, yours %d %%)"):format(d.label, d.taken, d.dealt)) end
	w:ChooseOptionID(4); check.eq(ran[1], "kh2sora_set_boss_difficulty 3"); check.eq(logs[#logs], "MENU boss difficulty 3")
	cv.kh2sora_boss_difficulty = "2"; w:Think(); check.eq(select(2, w:GetSelected()), "2", "another admin's"); check.eq(#ran, 1)
	local said = false; for _, x in ipairs(all) do said = said or x.kind == "help" and x.text:find("next fight on", 1, true) ~= nil end; check.eq(said, true)
	me.admin, me.super = false, false; page:Think(); check.eq(w.on, false); check.eq(reason("Boss difficulty"), "Only the host or an admin can change this."); check.eq(get("Data Axel").on, true)
	me.admin, me.super = true, true; page:Think(); check.eq(w.on, true); check.eq(reason("Boss difficulty"), nil)
end)
check.run("Bosses: none in the server's build = one plain line, no buttons; a new list rebuilds the page", function()
	g2.kh2sora_boss_list = nil
	set({ kh2sora_feature_bosses = "1" }); open()
	local _, i = get("Bosses")
	check.eq(all[i + 1].kind, "help"); check.eq(all[i + 1].text, "No boss is in the server's build yet."); check.eq((pcall(get, "Boss difficulty")), false)
	g2.kh2sora_boss_list = "test=Test boss"
	all = {}; page:Think()
	check.eq(get("Data Test boss").kind, "button", "rebuilt with the new list")
end)
check.run("Bosses: who has bright, flashing light is said right over his button, in the words of the settings; the others have no such line", function()
	local BossPage = require("kh2sora.core.bosspage")
	g2.kh2sora_boss_list = "roxas=Roxas;axel=Axel;sephiroth=Sephiroth"; set({ kh2sora_feature_bosses = "1" }); open()
	for _, n in ipairs({ { "axel", "Data Axel" }, { "sephiroth", "Sephiroth" } }) do
		local w, i = get(n[2]); check.eq(w.kind, "button"); check.eq(all[i - 1].kind, "help"); check.eq(all[i - 1].text, BossPage.warn(n[1], n[2]))
	end
	local _, i = get("Data Roxas"); check.eq(all[i - 1].kind, "group", "nothing over Roxas"); g2.kh2sora_boss_list = nil
end)
check.run("Bosses: Data Saix, Xaldin, Xigbar and Larxene: the light over each button, the tip under it; not in the server's list = not a word", function()
	local BossPage = require("kh2sora.core.bosspage")
	g2.kh2sora_boss_list = "roxas=Roxas;saix=Saix;xaldin=Xaldin;xigbar=Xigbar;larxene=Larxene"; set({ kh2sora_feature_bosses = "1" }); open()
	for _, n in ipairs({ { "saix", "Data Saix" }, { "xaldin", "Data Xaldin" }, { "xigbar", "Data Xigbar" }, { "larxene", "Data Larxene" } }) do
		local w, i = get(n[2]); check.eq(w.kind, "button"); check.eq(all[i - 1].text, BossPage.warn(n[1], n[2]) or "no warning"); check.eq(all[i + 1].text, BossPage.tip(n[1]) or "no tip")
	end
	g2.kh2sora_boss_list = "roxas=Roxas"; open()
	for _, w in ipairs(all) do for _, n in ipairs({ "Saix", "Xaldin", "Xigbar", "Larxene" }) do check.eq(tostring(w.text):find(n, 1, true), nil, n) end end
	g2.kh2sora_boss_list = nil
end)
